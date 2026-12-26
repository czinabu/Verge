class_name PoseBaker
extends Node
## Far copies of a body, baked (view only): a stand-in actor dressed by
## `dress` is posed off in a world of its own (eight frames of its run
## cycle, standing, aiming, kneeling and fallen), and each pose is merged
## into one plain mesh coloured per vertex and simplified to about
## `triangles`. Drawn as instances of these, a far body costs no posing and
## one draw per pose for all the bodies that look alike: Ashfront's scenery
## army (`worlds/ashfront/battle.gd`) and the real bots past
## `FarBodies.far_range` (`FarBodies`).
##
## Bakes run a few at a time, for the whole game (`request`), and what they
## made is kept for the rest of the run (`baked`). Where the renderer has no
## skeleton to pose from (a headless run), each skinned part is taken as it
## stands in its rest pose instead, so the meshes and everything that draws
## them still work in tests and headless benches.

const LongJobs := preload("res://core/visual/long_jobs.gd")

## The poses: `RUN_FRAMES` frames of the run cycle, then standing, aiming,
## kneeling and fallen.
const RUN_FRAMES := 8
const STAND := RUN_FRAMES
const AIM := RUN_FRAMES + 1
const KNEEL := RUN_FRAMES + 2
const DEAD := RUN_FRAMES + 3
const POSES := RUN_FRAMES + 4
## With `marks` on, a baked vertex's alpha says what it is, so a copy can
## be drawn in another body's colours (`far_body.gdshader` reads them): the
## undersuit on the legs' part, the undersuit anywhere else, bare skin
## (its red then the texture's own brightness, not a colour), or 0 for the
## rest, kept as baked.
const LEGS_MARK := 1.0
const SUIT_MARK := 2.0 / 3.0
const SKIN_MARK := 1.0 / 3.0
## Triangles a far copy keeps unless asked for another number (a full body
## has over ten thousand; Ashfront's scenery army, hundreds of metres off,
## keeps this many).
const FAR_TRIANGLES := 900

## What each key was baked to: {"meshes": Array of `POSES` meshes, "cycle":
## metres the run covers in one cycle}, or {} where it could not be baked.
static var baked := {}
## Keys asked for and not yet baked, in order: [key, host, dress, done,
## triangles, marks].
static var _queue: Array = []
## Bakes running now, at most `AT_ONCE`.
static var _running: Array = []
const AT_ONCE := 3
## The worlds stand-ins are posed in, waiting for the next bake: a new
## `SubViewport` waits for the frame being drawn.
static var _rooms: Array[SubViewport] = []

signal finished(result: Dictionary)

## Dresses the stand-in: called with the `Actor` and whether it is in its
## world yet, once before it is added (a name, a side, its metas) and once
## after (its gear), as `Raid.spawn_bot` does a bot.
var dress := Callable()
var triangles := FAR_TRIANGLES
## Whether vertices are marked as suit or skin (`SKIN_MARK`); off, every
## vertex carries its own colour, ready to draw as it is.
var marks := false
## How much darker full metal is coloured: a copy drawn with one plain
## material has no sheen to show for it (`Look._far_still`).
var metal_dark := 0.0
var key := ""
var _room: SubViewport
var _actor: Actor
var _skin: Node
var _player: AnimationPlayer
var _meshes: Array = []
var _want := -1
var _run_anim := ""
## Each texture's small image, by the texture's id: [WeakRef, Image]. Kept
## for every baker, since reading an image back waits on the renderer.
static var _images := {}
## Held while `_images` is read or changed: a worker may be colouring.
static var _images_lock := Mutex.new()
var _colour_cache := {}
## The frame (`Engine.get_process_frames`) in which some baker last caught a
## pose: catching one (`snapshot`) still costs a little on the main thread, so bakers
## running side by side take turns, one merge a frame.
static var _merged_frame := -1
var _wraps: Array[Vector3] = []
## Poses caught (their simplifying may still be running) and the jobs
## simplifying them: pose to [job, result].
var _taken := {}
var _tasks := {}
var _last_phase := -1.0


## Asks for `key`'s poses: `done` is called with the result once they are
## baked (at once if they already are), the stand-in dressed by `dress`,
## each pose kept to about `most` triangles, its vertices marked if
## `p_marks` (`marks`).
## The baker runs under `host`; a host freed first drops its request.
## `done` and `dress` should be bound to a node, never a lambda holding one,
## since a bake outlives frames.
static func request(host: Node, p_key: String, p_dress: Callable, done: Callable, most := FAR_TRIANGLES,
		p_marks := false) -> void:
	if baked.has(p_key):
		if done.is_valid():
			done.call(baked[p_key])
		return
	for job: Array in _queue:
		if job[0] == p_key:
			job[3].append(done)
			return
	for baker: Variant in _running:
		if is_instance_valid(baker) and baker.key == p_key:
			baker.finished.connect(func(result: Dictionary) -> void:
				if done.is_valid():
					done.call(result))
			return
	_queue.append([p_key, weakref(host), p_dress, [done], most, p_marks])
	_next()


## Whether `p_key` is baked or waiting to be.
static func asked(p_key: String) -> bool:
	if baked.has(p_key):
		return true
	for baker: Variant in _running:
		if is_instance_valid(baker) and baker.key == p_key:
			return true
	for job: Array in _queue:
		if job[0] == p_key:
			return true
	return false


static func _next() -> void:
	_running = _running.filter(func(baker: Variant) -> bool: return is_instance_valid(baker) and not baker.is_queued_for_deletion())
	while _running.size() < AT_ONCE and not _queue.is_empty():
		var job: Array = _queue.pop_front()
		var host: Node = (job[1] as WeakRef).get_ref()
		if host == null or not host.is_inside_tree():
			continue
		var baker := PoseBaker.new()
		baker.key = job[0]
		baker.dress = job[2]
		baker.triangles = job[4]
		baker.marks = job[5]
		for done: Callable in job[3]:
			baker.finished.connect(func(result: Dictionary) -> void:
				if done.is_valid():
					done.call(result))
		_running.append(baker)
		host.add_child(baker)


func _ready() -> void:
	name = "PoseBaker"
	_meshes.resize(POSES)
	_room = _new_room() if _rooms.is_empty() else _rooms.pop_back()
	_room.own_world_3d = true
	add_child(_room)
	_actor = Actor.new()
	_actor.name = "Extra"
	if dress.is_valid():
		dress.call(_actor, false)
	_room.add_child(_actor)
	_actor.remove_from_group("actors")
	_actor.collision_layer = 0
	_actor.collision_mask = Actor.LAYER_WORLD
	_actor.global_position = Vector3(0, 0.1, -3000)
	if dress.is_valid():
		dress.call(_actor, true)
	_run()


## A world with nothing in it but ground to stand on, never drawn.
static func _new_room() -> SubViewport:
	var room := SubViewport.new()
	room.name = "Room"
	room.render_target_update_mode = SubViewport.UPDATE_DISABLED
	room.size = Vector2i(2, 2)
	var ground := StaticBody3D.new()
	ground.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 2, 600)
	shape.shape = box
	ground.add_child(shape)
	room.add_child(ground)
	# Far off, so nothing a stand-in sounds (a footstep, its fall) is heard.
	ground.position = Vector3(0, -1, -3000)
	return room


## Lets go of the worlds kept for the next bake, at quit.
static func let_go() -> void:
	for room in _rooms:
		room.free()
	_rooms.clear()


## A baker goes with the place it works under. That may be kept a while out of
## the tree, taken apart a little at a time (`Main._take_down`), and going on
## there it would keep a body with no poses for the rest of the session.
func _exit_tree() -> void:
	# Nobody waits for the poses still being worked out: seeing them through
	# here held the frame a world is left in for up to 200 ms.
	for task: Array in _tasks.values():
		LongJobs.drop(task[0])
	_tasks.clear()
	_running.erase(self)
	queue_free()
	PoseBaker._next.call_deferred()


func _finish(result: Dictionary) -> void:
	baked[key] = result
	_running.erase(self)
	finished.emit(result)
	# The room is kept for the next bake, empty and with no world for the
	# physics to step meanwhile.
	remove_child(_room)
	_room.remove_child(_actor)
	_room.own_world_3d = false
	_rooms.append(_room)
	_actor.queue_free()
	queue_free()
	PoseBaker._next.call_deferred()


func _run() -> void:
	var tree := get_tree()
	for i in 12:
		await tree.process_frame
	_skin = _actor.get_node_or_null("Skin")
	var skeleton: Skeleton3D = _actor.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skin == null or skeleton == null:
		_finish({})
		return
	_skin.set("detail_ranges", [INF, INF, INF] as Array[float])
	_skin.set("far_poses_per_frame", 1 << 20)
	# Its armor may still be on a worker.
	while _skin.awaits_gear():
		await tree.process_frame
	_player = _skin.get("_player") as AnimationPlayer
	skeleton.skeleton_updated.connect(_grab)
	# The run: forward, until each frame of a steady cycle is caught.
	_actor.cmd.yaw = 0.0
	_actor.cmd.move = Vector2(0, 1)
	for i in 24:
		await tree.process_frame
	_run_anim = _player.current_animation if _player else ""
	_want = 0
	for i in 600:
		await tree.process_frame
		if _ready_count(RUN_FRAMES) >= RUN_FRAMES and _wraps.size() >= 2:
			break
	_want = -1
	_actor.cmd.move = Vector2.ZERO
	for i in 36:
		await tree.process_frame
	await _take(STAND)
	_actor.cmd.secondary = true
	for i in 36:
		await tree.process_frame
	await _take(AIM)
	_actor.cmd.crouch = true
	for i in 36:
		await tree.process_frame
	await _take(KNEEL)
	_actor.cmd.crouch = false
	_actor.cmd.secondary = false
	_actor.kill("shell")
	for i in 150:
		await tree.process_frame
	await _take(DEAD)
	while not _tasks.is_empty():
		await tree.process_frame
	if _meshes.any(func(m: Variant) -> bool: return m == null):
		_finish({})
		return
	var cycle := 2.6
	if _wraps.size() >= 2:
		var gap := _wraps[-1] - _wraps[-2]
		gap.y = 0.0
		if gap.length() > 0.3:
			cycle = gap.length()
	_finish({"meshes": _meshes, "cycle": cycle, "scale": float(_skin.get("_body_scale"))})


func _ready_count(upto: int) -> int:
	var n := 0
	for p in upto:
		if _taken.has(p):
			n += 1
	return n


func _process(_delta: float) -> void:
	_collect()


## The poses simplified since last asked.
func _collect() -> void:
	for pose: int in _tasks.keys():
		var task: Array = _tasks[pose]
		if not LongJobs.is_done(task[0]):
			continue
		_tasks.erase(pose)
		var out: Array = task[1]
		if not out.is_empty():
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[0])
			_meshes[pose] = mesh


func _take(pose: int) -> void:
	_want = pose
	for i in 10:
		await get_tree().process_frame
		if _taken.has(pose):
			break
	_want = -1


func _grab() -> void:
	if _want < 0:
		return
	var pose := _want
	if _want < RUN_FRAMES:
		if _player == null or _player.current_animation != _run_anim or _player.current_animation_length <= 0.0:
			return
		var share := _player.current_animation_position / _player.current_animation_length
		if share < _last_phase:
			# Where the body was as the cycle came round: two of these give
			# how far one cycle carries it.
			_wraps.append(_actor.global_position)
		_last_phase = share
		var phase := share * RUN_FRAMES
		if absf(phase - round(phase)) > 0.3:
			return
		pose = int(round(phase)) % RUN_FRAMES
	if _taken.has(pose):
		return
	var frame := Engine.get_process_frames()
	if _merged_frame == frame:
		return
	_merged_frame = frame
	var parts := snapshot(_actor)
	if not parts.is_empty():
		# Posed, merged and simplified on another thread: only the bones'
		# transforms are read here, the rest takes tens of milliseconds.
		_taken[pose] = true
		var out := []
		_tasks[pose] = [LongJobs.start(_simplify.bind(parts, triangles, out)), out]


## A caught pose worked into a far copy's mesh, into `out`. Static, so the job
## holds nothing of a baker that goes before it ends.
static func _simplify(parts: Array, most: int, out: Array) -> void:
	var merged := build(parts)
	out.append(simplified(merged, most) if (merged[Mesh.ARRAY_INDEX] as PackedInt32Array).size() >= 3 else [])


## Every visible mesh on `body`, posed, as one mesh coloured per vertex, in
## the body's own frame (`snapshot` then `build`, on this thread). Called
## outside `skeleton_updated`, the bones are without their modifiers' work.
func merge(body: Node3D) -> Array:
	return build(snapshot(body))


## What `build` needs to merge `body` as it is posed now, read on the main
## thread: each surface's arrays (read from the renderer once a mesh,
## `MeshArrays`), each skinned part's bind transforms worked out from its
## skeleton (`_bind_transforms`, nothing read back), where the part sits in the body's frame and its colours. Nothing in it is shared
## with the scene, so `build` can run on any thread.
func snapshot(body: Node3D) -> Array:
	var parts: Array = []
	var inv := body.global_transform.affine_inverse()
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		# A shadow-only copy of the body is not drawn, so it is not baked.
		if mi.mesh == null or not mi.is_visible_in_tree() \
				or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var mesh: Mesh = mi.mesh
		# A skinned part is posed by its skeleton's bones, as the renderer
		# is handed them and `MeshInstance3D.bake_mesh_from_current_skeleton_pose`
		# reads them back. With no skeleton on the renderer (not yet bound, or a
		# headless run) it is taken in its rest pose instead.
		var bones: Variant = null
		if mi.skin != null:
			var ref := mi.get_skin_reference()
			if ref != null and ref.get_skeleton().is_valid():
				bones = _bind_transforms(mi)
				if bones == null:
					continue
		var xf := inv * mi.global_transform
		for s in mesh.get_surface_count():
			if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arrays := MeshArrays.of(mesh, s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if v.is_empty():
				continue
			if bones != null and not (arrays[Mesh.ARRAY_BONES] is PackedInt32Array \
					and arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array):
				# A skinned surface with no weights is left out of a bake.
				continue
			# The same part's colours in every pose: worked out once.
			var material := mi.get_active_material(s)
			var known := "%d:%d:%d:%d" % [mi.get_instance_id(), s, material.get_instance_id() if material else 0, v.size()]
			if not _colour_cache.has(known):
				_colour_cache[known] = _colours(material, arrays, LEGS_MARK if mi.name == &"PartLegs" else SUIT_MARK)
			parts.append([arrays, bones, xf, _colour_cache[known]])
	return parts


## What the renderer is handed for each of `mi`'s skin binds, worked out
## from its `Skeleton3D` as `Skeleton3D` itself works it out (each bind's
## bone's global pose times the bind pose), never read back from the
## renderer, which would wait on it. Null when there is no skeleton.
## Read it in the skeleton's `skeleton_updated` (as `_grab` is): only then
## do its bones hold the modifiers' work (`WeaponArm.Hook`), which the
## skeleton puts back once the renderer has them.
static func _bind_transforms(mi: MeshInstance3D) -> Variant:
	var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skeleton == null:
		return null
	var count := mi.skin.get_bind_count()
	var list: Array[Transform3D] = []
	list.resize(count)
	for i in count:
		var bind_name := mi.skin.get_bind_name(i)
		var bone := skeleton.find_bone(bind_name) if bind_name != &"" else mi.skin.get_bind_bone(i)
		if bone < 0 or bone >= skeleton.get_bone_count():
			bone = 0
		list[i] = skeleton.get_bone_global_pose(bone) * mi.skin.get_bind_pose(i)
	return list


## Merges a `snapshot` into one mesh's arrays: each skinned surface posed
## by its bones exactly as `bake_mesh_from_current_skeleton_pose` poses it,
## moved into the body's frame. Touches nothing but its argument, so it
## runs on any thread.
static func build(parts: Array) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var pieces: Array = []
	for part: Array in parts:
		var arrays: Array = part[0]
		var xf: Transform3D = part[2]
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: Variant = arrays[Mesh.ARRAY_NORMAL]
		var has_normals := n is PackedVector3Array and (n as PackedVector3Array).size() == v.size()
		var nn: PackedVector3Array = n if has_normals else PackedVector3Array()
		if part[1] != null:
			var posed := _skinned(v, nn, arrays[Mesh.ARRAY_BONES], arrays[Mesh.ARRAY_WEIGHTS], part[1])
			v = posed[0]
			nn = posed[1]
		var turn := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		var base := verts.size()
		verts.append_array(xf * v)
		if has_normals:
			normals.append_array(turn * nn)
		else:
			var up := PackedVector3Array()
			up.resize(v.size())
			up.fill(Vector3.UP)
			normals.append_array(up)
		colours.append_array(part[3])
		# A part placed mirrored (a left-hand piece made from a right one)
		# has its triangles wound the other way round: turned back, so
		# the copy's faces all face out.
		pieces.append([arrays[Mesh.ARRAY_INDEX], v.size(), base, xf.basis.determinant() < 0.0])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_INDEX] = _merged_indices(pieces)
	return out


## A surface posed by `bones` (the renderer's transform for each of the
## skin's binds), weight by weight as Godot's own bake does: [vertices,
## normals].
static func _skinned(v: PackedVector3Array, n: PackedVector3Array, bone_ids: PackedInt32Array,
		weights: PackedFloat32Array, bones: Array[Transform3D]) -> Array:
	var count := v.size()
	var per := bone_ids.size() / maxi(count, 1)
	var out_v := v.duplicate()
	var out_n := n.duplicate()
	var use_n := n.size() == count
	var bases: Array[Basis] = []
	bases.resize(bones.size())
	for b in bones.size():
		bases[b] = bones[b].basis.orthonormalized()
	for i in count:
		var src := v[i]
		var moved := Vector3.ZERO
		var src_n := n[i] if use_n else Vector3.ZERO
		var turned := Vector3.ZERO
		for k in per:
			var w := weights[i * per + k]
			if w < 1.1920929e-07:
				continue
			var b := bone_ids[i * per + k]
			if b < 0 or b >= bones.size():
				continue
			moved += (bones[b] * src - src) * w
			if use_n:
				turned += (bases[b] * src_n - src_n) * w
		out_v[i] = src + moved
		if use_n:
			out_n[i] = (src_n + turned).normalized()
	return [out_v, out_n]


## The merged body's triangle list from each surface's [index list,
## vertex count, first vertex, mirrored].
static func _merged_indices(parts: Array) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for part: Array in parts:
		var idx: Variant = part[0]
		var list: PackedInt32Array = idx if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty() \
				else PackedInt32Array(range(int(part[1])))
		var base: int = part[2]
		var mirrored: bool = part[3]
		var from := indices.size()
		indices.resize(from + list.size())
		for i in list.size():
			var j := i
			if mirrored and i % 3 != 0:
				# The second and third corners swapped.
				j = i + 1 if i % 3 == 1 else i - 1
			indices[from + i] = base + list[j]
	return indices


## A surface's colour at each vertex (sRGB), worked out as its material
## draws it: a plain material's colour times its texture where the
## vertex's UV falls; a person's (`character.gdshader`) recoloured, dressed
## in the side's tint and covered by the undersuit as the shader does, in
## linear light; gear's (`gear.gdshader`) its base colour. With `marks`
## on, alpha says what the vertex is (`SKIN_MARK`), `mark` being the
## suit's on this part.
func _colours(material: Material, arrays: Array, mark := SUIT_MARK) -> PackedColorArray:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var out := PackedColorArray()
	out.resize(v.size())
	var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	var uv_list: PackedVector2Array = uvs if uvs is PackedVector2Array and (uvs as PackedVector2Array).size() == v.size() \
			else PackedVector2Array()
	if material is BaseMaterial3D:
		var colour := (material as BaseMaterial3D).albedo_color.darkened((material as BaseMaterial3D).metallic * metal_dark)
		colour.a = 0.0 if marks else 1.0
		out.fill(colour)
		var image := _image((material as BaseMaterial3D).albedo_texture)
		if image != null and not uv_list.is_empty():
			for i in v.size():
				out[i] = colour * _texel(image, uv_list[i])
		return out
	if not material is ShaderMaterial:
		out.fill(Color(0.5, 0.5, 0.5, 0.0 if marks else 1.0))
		return out
	var sm := material as ShaderMaterial
	var base := _param_colour(sm, "base_color", Color.WHITE)
	var image := _image(sm.get_shader_parameter("base_tex") as Texture2D)
	if sm.resource_name == "Paint" and arrays[Mesh.ARRAY_COLOR] != null:
		# One of our own guns (`Look.gun_surface`): painted in its vertices.
		out = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
		for i in out.size():
			out[i].a = 0.0 if marks else 1.0
		return out
	if sm.resource_name == "WornGear" and arrays[Mesh.ARRAY_COLOR] != null:
		# Armor, a helmet or a pack (`GearShapes.surface`): the paint in its
		# vertices, darker where it is metal.
		out = (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
		var about: Variant = arrays[Mesh.ARRAY_CUSTOM1]
		for i in out.size():
			if metal_dark > 0.0 and about != null:
				out[i] = out[i].darkened((about as PackedByteArray)[i * 4 + 3] / 255.0 * metal_dark)
			out[i].a = 0.0 if marks else 1.0
		return out
	if sm.get_shader_parameter("has_rest") == null and sm.get_shader_parameter("recolor") == null:
		# Not a person's material: its colour and tint over its texture.
		var colour := base * _param_colour(sm, "tint", Color.WHITE)
		colour.a = 0.0 if marks else 1.0
		out.fill(colour)
		if image != null and not uv_list.is_empty():
			for i in v.size():
				out[i] = colour * _texel(image, uv_list[i])
		if _param_float(sm, "vertex_paint", 0.0) > 0.5 and arrays[Mesh.ARRAY_COLOR] != null:
			# Painted in its vertices (`RigModel`).
			var painted: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for i in v.size():
				out[i] = Color(colour * painted[i], colour.a)
		return out
	# A person's: the shader's own steps, in linear light.
	var base_l := base.srgb_to_linear()
	var recolor := _param_colour(sm, "recolor", Color.WHITE).srgb_to_linear()
	var recolor_amount := _param_float(sm, "recolor_amount", 0.0)
	var recolor_shading := _param_float(sm, "recolor_shading", 0.0)
	var tint := _param_colour(sm, "tint", Color.WHITE).srgb_to_linear()
	var saturation := _param_float(sm, "saturation", 0.35)
	var brightness := _param_float(sm, "brightness", 0.8)
	var kind := int(_param_float(sm, "surface_kind", 0.0))
	var person := _param_float(sm, "has_rest", 0.0) > 0.5
	var suit := _param_float(sm, "suit", 0.0)
	var bare_skin := 0.0
	if person:
		bare_skin = 1.0 if kind == 1 else (1.0 - suit if kind == 2 else 0.0)
	var suited := suit if person and kind == 2 else 0.0
	var suit_colour := _param_colour(sm, "suit_color", Color(0.075, 0.08, 0.09)).srgb_to_linear()
	for i in v.size():
		var c := base_l
		if image != null and not uv_list.is_empty():
			c = _texel(image, uv_list[i]).srgb_to_linear() * base_l
		var own := c.get_luminance()
		if marks and bare_skin > 0.5 and suited <= 0.5:
			# Bare skin: only how light the texture is here; the copy's own
			# skin tone is laid over it when drawn.
			out[i] = Color(own, own, own, SKIN_MARK)
			continue
		c = c.lerp(recolor * lerpf(1.0, 0.45 + 1.1 * own, recolor_shading), recolor_amount)
		var l := c.get_luminance()
		var grey := Color(l, l, l)
		var dressed := grey.lerp(c, saturation) * tint * brightness
		var skin := grey.lerp(c, 0.85) * 0.82
		c = dressed.lerp(skin, bare_skin)
		if suited > 0.0:
			c = c.lerp(suit_colour, suited)
		c = c.linear_to_srgb()
		c.a = mark if marks and suited > 0.5 else (0.0 if marks else 1.0)
		out[i] = c
	return out


static func _param_colour(sm: ShaderMaterial, param: String, fallback: Color) -> Color:
	var value: Variant = sm.get_shader_parameter(param)
	if value is Color:
		return value
	if value is Vector3:
		return Color(value.x, value.y, value.z)
	return fallback


static func _param_float(sm: ShaderMaterial, param: String, fallback: float) -> float:
	var value: Variant = sm.get_shader_parameter(param)
	return float(value) if value is float or value is int else fallback


## A texture's image, small, to read colours from (null for none). Any thread.
static func _image(texture: Texture2D) -> Image:
	if texture == null:
		return null
	var id := texture.get_instance_id()
	_images_lock.lock()
	var known: Variant = _images.get(id)
	_images_lock.unlock()
	if known != null and (known[0] as WeakRef).get_ref() == texture:
		return known[1]
	var image := _image_in_file(texture)
	if image == null:
		image = texture.get_image()
		if image == null:
			return null
		# A copy: headless, this is the texture's own stored image, and unpacked
		# in place the texture itself stays unpacked and shrunk.
		image = image.duplicate() as Image
	if image.is_compressed():
		image.decompress()
	if image.get_width() > SMALL:
		image.resize(SMALL, maxi(1, image.get_height() * SMALL / image.get_width()))
	_images_lock.lock()
	_images[id] = [weakref(texture), image]
	_images_lock.unlock()
	return image


## How wide an image colours are read from is kept, at most.
const SMALL := 128
## Bytes each square of 4 by 4 pixels takes in the packed formats colours are
## imported in.
const PACKED := {Image.FORMAT_DXT1: 8, Image.FORMAT_DXT5: 16, Image.FORMAT_BPTC_RGBA: 16}


## `texture`'s image as its imported file has it, in the first size no wider
## than `SMALL`: such a file keeps every smaller size after the full one, so
## 16 KB are read and unpacked where `Texture2D.get_image` waits for the
## graphics card to hand back all 5 MB of a person's skin and unpacks them (a
## tenth of a second a skin, on the frame that asked). Null for a texture
## with no such file, or one not written as this engine writes them.
static func _image_in_file(texture: Texture2D) -> Image:
	var held := texture as CompressedTexture2D
	var file := FileAccess.open(held.load_path, FileAccess.READ) if held != null and held.load_path != "" else null
	if file == null or file.get_length() < 56 or file.get_buffer(4) != "GST2".to_ascii_buffer() or file.get_32() != 1:
		return null
	file.seek(36)
	var kind := file.get_32()
	var size := Vector2i(file.get_16(), file.get_16())
	var smaller := file.get_32()
	var format := file.get_32()
	for step in smaller + 1:
		var bytes := 0
		var at := Vector2i(maxi(size.x >> step, 1), maxi(size.y >> step, 1))
		if kind == 0 and PACKED.has(format):
			bytes = ((at.x + 3) / 4) * ((at.y + 3) / 4) * int(PACKED[format])
		elif kind == 1 or kind == 2:
			bytes = file.get_32()
		if bytes <= 0 or file.get_position() + bytes > file.get_length():
			return null
		if at.x > SMALL and step < smaller:
			file.seek(file.get_position() + bytes)
			continue
		var data := file.get_buffer(bytes)
		if kind == 0:
			return Image.create_from_data(at.x, at.y, false, format as Image.Format, data)
		var image := Image.new()
		var read := image.load_png_from_buffer(data) if kind == 1 else image.load_webp_from_buffer(data)
		return image if read == OK else null
	return null


static func _texel(image: Image, uv: Vector2) -> Color:
	var texel := image.get_pixel(int(fposmod(uv.x, 1.0) * (image.get_width() - 1)),
			int(fposmod(uv.y, 1.0) * (image.get_height() - 1)))
	texel.a = 1.0
	return texel


## The far copy: the merged body's arrays simplified to about `most`
## triangles. Touches nothing but its arguments, so it runs on any thread.
static func simplified(arrays: Array, most: int) -> Array:
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(25.0, 60.0, [])
	var out_arrays := importer.get_surface_arrays(0)
	for l in importer.get_surface_lod_count(0):
		var idx := importer.get_surface_lod_indices(0, l)
		if idx.size() / 3 <= most:
			out_arrays[Mesh.ARRAY_INDEX] = idx
			break
	return out_arrays
