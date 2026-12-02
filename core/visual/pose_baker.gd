class_name PoseBaker
extends SubViewport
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

## The poses: `RUN_FRAMES` frames of the run cycle, then standing, aiming,
## kneeling and fallen.
const RUN_FRAMES := 8
const STAND := RUN_FRAMES
const AIM := RUN_FRAMES + 1
const KNEEL := RUN_FRAMES + 2
const DEAD := RUN_FRAMES + 3
const POSES := RUN_FRAMES + 4
## Triangles a far copy keeps (a full body has over ten thousand).
const FAR_TRIANGLES := 900

## What each key was baked to: {"meshes": Array of `POSES` meshes, "cycle":
## metres the run covers in one cycle}, or {} where it could not be baked.
static var baked := {}
## Keys asked for and not yet baked, in order: [key, host, dress, done].
static var _queue: Array = []
## Bakes running now, at most `AT_ONCE`.
static var _running: Array = []
const AT_ONCE := 3

signal finished(result: Dictionary)

## Dresses the stand-in: called with the `Actor` and whether it is in its
## world yet, once before it is added (a name, a side, its metas) and once
## after (its gear), as `Raid.spawn_bot` does a bot.
var dress := Callable()
var triangles := FAR_TRIANGLES
var key := ""
var _actor: Actor
var _skin: Node
var _player: AnimationPlayer
var _meshes: Array = []
var _want := -1
var _run_anim := ""
var _images := {}
var _wraps: Array[Vector3] = []
## Poses caught (their simplifying may still be running) and the threads
## simplifying them: pose to [task id, result].
var _taken := {}
var _tasks := {}
var _last_phase := -1.0


## Asks for `key`'s poses: `done` is called with the result once they are
## baked (at once if they already are), the stand-in dressed by `dress`.
## The baker runs under `host`; a host freed first drops its request.
## `done` and `dress` should be bound to a node, never a lambda holding one,
## since a bake outlives frames.
static func request(host: Node, p_key: String, p_dress: Callable, done: Callable) -> void:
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
	_queue.append([p_key, weakref(host), p_dress, [done]])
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
		for done: Callable in job[3]:
			baker.finished.connect(func(result: Dictionary) -> void:
				if done.is_valid():
					done.call(result))
		_running.append(baker)
		host.add_child(baker)


func _ready() -> void:
	name = "PoseBaker"
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	size = Vector2i(2, 2)
	_meshes.resize(POSES)
	var ground := StaticBody3D.new()
	ground.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 2, 600)
	shape.shape = box
	ground.add_child(shape)
	add_child(ground)
	# Far off, so nothing it sounds (a footstep, its fall) is heard.
	ground.position = Vector3(0, -1, -3000)
	_actor = Actor.new()
	_actor.name = "Extra"
	if dress.is_valid():
		dress.call(_actor, false)
	add_child(_actor)
	_actor.remove_from_group("actors")
	_actor.collision_layer = 0
	_actor.collision_mask = Actor.LAYER_WORLD
	_actor.global_position = Vector3(0, 0.1, -3000)
	if dress.is_valid():
		dress.call(_actor, true)
	_run()


func _exit_tree() -> void:
	_collect(true)
	_running.erase(self)
	PoseBaker._next.call_deferred()


func _finish(result: Dictionary) -> void:
	baked[key] = result
	_running.erase(self)
	finished.emit(result)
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
	_collect(false)


## The poses simplified since last asked (all of them, waiting, if `wait`).
func _collect(wait: bool) -> void:
	for pose: int in _tasks.keys():
		var task: Array = _tasks[pose]
		if not wait and not WorkerThreadPool.is_task_completed(task[0]):
			continue
		WorkerThreadPool.wait_for_task_completion(task[0])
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
	var merged := merge(_actor)
	if merged.size() > Mesh.ARRAY_INDEX and (merged[Mesh.ARRAY_INDEX] as PackedInt32Array).size() >= 3:
		# Simplified on another thread: it takes tens of milliseconds a pose.
		_taken[pose] = true
		var out := []
		var most := triangles
		_tasks[pose] = [WorkerThreadPool.add_task(func() -> void: out.append(simplified(merged, most))), out]


## Every visible mesh on `body`, posed, as one mesh coloured per vertex, in
## the body's own frame.
func merge(body: Node3D) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var inv := body.global_transform.affine_inverse()
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		# A shadow-only copy of the body is not drawn, so it is not baked.
		if mi.mesh == null or not mi.is_visible_in_tree() \
				or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var mesh: Mesh = mi.mesh
		if mi.skin != null:
			# A skinned part with no skeleton on the renderer (not yet bound,
			# or a headless run) cannot be baked, and asking logs an error:
			# it is taken in its rest pose instead.
			var ref := mi.get_skin_reference()
			if ref != null and ref.get_skeleton().is_valid():
				mesh = mi.bake_mesh_from_current_skeleton_pose()
		if mesh == null:
			continue
		var xf := inv * mi.global_transform
		var turn := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		for s in mesh.get_surface_count():
			if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arrays := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if v.is_empty():
				continue
			var base := verts.size()
			verts.append_array(xf * v)
			var n: Variant = arrays[Mesh.ARRAY_NORMAL]
			if n is PackedVector3Array and (n as PackedVector3Array).size() == v.size():
				normals.append_array(turn * (n as PackedVector3Array))
			else:
				var up := PackedVector3Array()
				up.resize(v.size())
				up.fill(Vector3.UP)
				normals.append_array(up)
			colours.append_array(_colours(mi.get_active_material(s), arrays))
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
				for i: int in idx:
					indices.append(base + i)
			else:
				for i in v.size():
					indices.append(base + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_INDEX] = indices
	return out


## A surface's colour at each vertex: its material's colour times its
## texture where the vertex's UV falls.
func _colours(material: Material, arrays: Array) -> PackedColorArray:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colour := Color(0.5, 0.5, 0.5)
	var texture: Texture2D = null
	if material is ShaderMaterial:
		var sm := material as ShaderMaterial
		var base: Variant = sm.get_shader_parameter("base_color")
		if base is Color:
			colour = base
		elif base is Vector3:
			colour = Color(base.x, base.y, base.z)
		else:
			colour = Color.WHITE
		var tint: Variant = sm.get_shader_parameter("tint")
		if tint is Color:
			colour *= tint
		var tex: Variant = sm.get_shader_parameter("base_tex")
		if tex is Texture2D:
			texture = tex
	elif material is BaseMaterial3D:
		colour = (material as BaseMaterial3D).albedo_color
		texture = (material as BaseMaterial3D).albedo_texture
	colour.a = 1.0
	var out := PackedColorArray()
	out.resize(v.size())
	out.fill(colour)
	var uvs: Variant = arrays[Mesh.ARRAY_TEX_UV]
	if texture == null or not uvs is PackedVector2Array or (uvs as PackedVector2Array).size() != v.size():
		return out
	var image: Image = _images.get(texture)
	if image == null:
		image = texture.get_image()
		if image == null:
			return out
		if image.is_compressed():
			image.decompress()
		if image.get_width() > 128:
			image.resize(128, maxi(1, image.get_height() * 128 / image.get_width()))
		_images[texture] = image
	var w := image.get_width() - 1
	var h := image.get_height() - 1
	var uv_list: PackedVector2Array = uvs
	for i in v.size():
		var uv := uv_list[i]
		var texel := image.get_pixel(int(fposmod(uv.x, 1.0) * w), int(fposmod(uv.y, 1.0) * h))
		out[i] = Color(colour.r * texel.r, colour.g * texel.g, colour.b * texel.b, 1.0)
	return out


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
