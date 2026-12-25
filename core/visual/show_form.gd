extends RefCounted
## A shop's dummy: a person's body standing still, faceless and one plain
## colour where skin would show, wearing real clothes, armor, a helmet, a
## storage rig or a flight rig, each where a player wears it. Nothing in it
## moves: the body is posed once on the processor (the breathing stand's
## first frame) and its skinned parts are turned into plain meshes, so it
## costs no skeleton, no animation and no script. View only.
##
## `spec`: {"look": an appearance (`Human.sanitize`), "frame", "helmet",
## "pack", "rig": item ids, any left out, "paint": an armor paint,
## "tone": the dummy's own colour}. It faces +Z, its soles at the origin.
##
## Load with `const ShowForm := preload("res://core/visual/show_form.gd")`.

const Human := preload("res://core/visual/human.gd")
const ArmorModel := preload("res://core/visual/armor_model.gd")
const PackModel := preload("res://core/visual/pack_model.gd")
const RigModel := preload("res://core/visual/rig_model.gd")

const STAND := "Idle_Stand"
const TONE := Color(0.5, 0.49, 0.47)
## Where a helmet, a back rig sit off their bones (`ActorSkin`).
const HELMET_AT := Vector3(0.0, 0.1, 0.0)
const HELMET_SIZE := Vector3(0.215, 0.258, 0.258)
const BACK_AT := Vector3(0.0, -0.02, 0.13)


## The dummy `spec` asks for, to stand on `art`. With `spread` it is never one
## long frame: workers build what it wears and pose its parts (`Look.gear_ready`,
## `Look.off_thread`), and what is made of that waits its turn between steps.
## Without, it is all done at once. Null if `art` went meanwhile, or there is
## no body to dress.
static func build(look: Node, spec: Dictionary, art: Node3D, spread := false) -> Node3D:
	var skin: GDScript = load("res://core/visual/actor_skin.gd")
	if not await look.gear_ready(art, recipes(spec), spread):
		return null
	var made: Dictionary = look.character(look.DEFAULT_SKIN, _appearance(spec))
	if made.is_empty():
		return null
	var model: Node3D = made["model"]
	var build_name: String = made["chosen"]["build"]
	# Kept until the others like it are made (`let_go`).
	_held.append(model)
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	pose(model, skeleton)
	if not await look.rest(art, spread):
		return null
	var frame: String = spec.get("frame", "")
	var pack: String = spec.get("pack", "")
	var rig: String = spec.get("rig", "")
	var paint: String = spec.get("paint", "")
	var style: Dictionary = skin.frame_style(frame, paint) if frame != "" else {}
	Human.Clothes.fit(skeleton, frame != "", pack != "" or rig != "")
	_paint(made["materials"], style, spec.get("tone", TONE), rig != "" or pack != "")
	var plain := StandardMaterial3D.new()
	plain.albedo_color = spec.get("tone", TONE)
	plain.roughness = 0.55
	# The rig's own space, front +Z as this is.
	var to_root := _place(skeleton, model)
	var stills := []
	for node in skeleton.find_children("*", "MeshInstance3D", true, false):
		_plan_stills(stills, node as MeshInstance3D, skeleton, plain, spec.has("helmet"))
	var posed: Variant = await look.off_thread(art, _pose_stills.bind(stills, to_root), spread)
	if posed == null:
		return null
	var root := Node3D.new()
	root.name = "ShowForm"
	_put_stills(root, stills, posed)
	var worn := Worn.new(root, skeleton, to_root)
	if frame != "":
		worn.on(skin.build_frame(frame, paint, build_name, _frame_mags(pack)), "Chest")
		worn.on(skin.build_belt(frame, paint, build_name), "Hips")
		for out: float in [-1.0, 1.0]:
			if not await look.rest(art, spread):
				root.free()
				return null
			worn.limb(skin.build_pad(frame, out, paint, build_name), "UpperArm", "LowerArm", out)
			worn.limb(skin.build_bracer(frame, out, paint, build_name), "LowerArm", "Wrist", out)
			worn.limb(skin.build_tasset(frame, out, paint, build_name), "UpperLeg", "LowerLeg", out)
			worn.limb(skin.build_shin(frame, out, paint, build_name), "LowerLeg", "Foot", out)
	if not await look.rest(art, spread):
		root.free()
		return null
	if pack != "":
		var pieces := PackModel.build(int(ItemDB.item_stats(pack).get("pack_size", 1)), skin.frame_weight(frame) if frame != "" else "",
				_pack_style(style), build_name)
		for where: String in pieces:
			if where == "thigh":
				worn.limb(pieces[where], "UpperLeg", "LowerLeg", -1.0)
			else:
				worn.on(pieces[where], "Chest" if where == "chest" else "Hips")
	var helmet: String = spec.get("helmet", "")
	if helmet != "":
		worn.on(helmet_model(helmet, HELMET_SIZE, style), "Head", HELMET_AT)
	if rig != "":
		var back := RigModel.build_back(rig)
		if back != null:
			look._weather_model(back, 0.5, 0.6)
			if back.has_node("WingL"):
				RigModel.set_wing_spread(back, float(spec.get("spread", 0.0)))
			worn.on(back, "Chest", BACK_AT)
		for out: float in [-1.0, 1.0]:
			var boot := RigModel.build_boot(rig, out)
			if boot != null:
				look._weather_model(boot, 0.5, 0.6)
				worn.on(boot, "LowerLeg." + ("L" if out < 0.0 else "R"), worn.between("LowerLeg", "Foot", out))
	return root


## How everything a dummy wears is made, [key, what builds it] each, for the
## workers to do ahead of it (`Look.gear_ready`).
static func recipes(spec: Dictionary) -> Array:
	var skin: GDScript = load("res://core/visual/actor_skin.gd")
	var build_name: String = _appearance(spec)["build"]
	var frame: String = spec.get("frame", "")
	var pack: String = spec.get("pack", "")
	var style: Dictionary = skin.frame_style(frame, spec.get("paint", "")) if frame != "" else {}
	var out := []
	if frame != "":
		out.append_array(skin.frame_recipes(frame, spec.get("paint", ""), build_name, _frame_mags(pack)))
	if pack != "":
		out.append_array(PackModel.recipes(int(ItemDB.item_stats(pack).get("pack_size", 1)), skin.frame_weight(frame) if frame != "" else "",
				_pack_style(style), build_name).values())
	if spec.get("helmet", "") != "":
		out.append(helmet_recipe(spec["helmet"], HELMET_SIZE, style))
	return out


## The body a dummy is: nothing on its head but what `spec` asks for.
static func _appearance(spec: Dictionary) -> Dictionary:
	return Human.sanitize({"style": "shaved", "facial": "none"}.merged(spec.get("look", {}), true))


## Whether the frame shows its own row of mags: not under a storage rig that
## brings some.
static func _frame_mags(pack: String) -> bool:
	return pack == "" or not PackModel.has_chest(int(ItemDB.item_stats(pack).get("pack_size", 0)))


static func _pack_style(style: Dictionary) -> Dictionary:
	return style if not style.is_empty() else (load("res://core/visual/actor_skin.gd") as GDScript).FRAME_STYLES["trooper"]


## The bodies the last dummies were made from. While one is kept its model
## stays loaded and the next of its kind takes a tenth of the time.
static var _held: Array[Node3D] = []


## Frees them: call it once a row of dummies is made.
static func let_go() -> void:
	for model in _held:
		model.free()
	_held.clear()


## A helmet by its item id, as a body wears it (front -Z), its shell in the
## worn frame's `style` if one is given.
static func helmet_model(id: String, size: Vector3, style := {}) -> Node3D:
	return (load("res://core/visual/actor_skin.gd") as GDScript).callv("build_helmet", _helmet_look(id, size, style))


## How `helmet_model` makes one, for a worker (`Look.gear_ready`).
static func helmet_recipe(id: String, size: Vector3, style := {}) -> Array:
	return (load("res://core/visual/actor_skin.gd") as GDScript).callv("helmet_recipe", _helmet_look(id, size, style))


static func _helmet_look(id: String, size: Vector3, style: Dictionary) -> Array:
	var skin: GDScript = load("res://core/visual/actor_skin.gd")
	var stats := ItemDB.item_stats(id)
	var colors := {}
	for key: String in ["plate", "plate2", "fabric"]:
		if style.has(key):
			colors[key] = style[key]
	return [skin.helmet_design(id, str(stats.get("mode", ""))), stats.get("glass_color", Color.WHITE),
			size, Color(0.22, 0.23, 0.25), int(stats.get("tier", 1)), colors]


## Stands the skeleton in the first frame of the stand, read straight from
## the clip: nothing has to be in the tree or to play.
static func pose(model: Node3D, skeleton: Skeleton3D) -> void:
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation(STAND):
		return
	var anim := player.get_animation(STAND)
	for track in anim.get_track_count():
		var bone := skeleton.find_bone(String(anim.track_get_path(track)).get_slice(":", 1))
		if bone < 0:
			continue
		match anim.track_get_type(track):
			Animation.TYPE_POSITION_3D:
				skeleton.set_bone_pose_position(bone, anim.position_track_interpolate(track, 0.0))
			Animation.TYPE_ROTATION_3D:
				skeleton.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(track, 0.0))


## The clothes' colours under a frame (as `ActorSkin._wear_undersuit` sets
## them), and the dummy's `tone` for skin.
static func _paint(materials: Array, style: Dictionary, tone: Color, backed: bool) -> void:
	for mat: ShaderMaterial in materials:
		mat.set_shader_parameter("recolor", tone)
		mat.set_shader_parameter("recolor_amount", 1.0)
		mat.set_shader_parameter("recolor_shading", 0.0)
		if not mat.has_meta("own_suit"):
			continue
		mat.set_shader_parameter("suit_gear_on", Vector4(1.0, 0.0 if backed else 1.0, 1.0, 1.0) if style.is_empty()
				else Vector4(0.0, 0.0, 0.0, 1.0))
		if style.is_empty():
			continue
		var feet: bool = mat.get_meta("suit_slot", "") == "feet"
		mat.set_shader_parameter("suit_color", (style["suit"] as Color).darkened(0.4) if feet else style["suit"])
		mat.set_shader_parameter("suit_trim", style["accent"])
		mat.set_shader_parameter("suit_under", 0.0 if feet else 1.0)
		if not feet:
			mat.set_shader_parameter("suit_second", (style["fabric"] as Color).darkened(0.25))


## Where `node` stands in `root`'s space.
static func _place(node: Node3D, root: Node3D) -> Transform3D:
	var at := Transform3D.IDENTITY
	var walk: Node = node
	while walk != root and walk is Node3D:
		at = (walk as Node3D).transform * at
		walk = walk.get_parent()
	return root.transform * at


## One surface of a skinned part, to be made a plain mesh as it stands posed,
## with everything else its shader reads.
class Still:
	var name := ""
	var arrays: Array
	var bones: Array[Transform3D]
	var material: Material
	## Its own channels (`Mesh.ARRAY_CUSTOM0` on), as the mesh had them.
	var customs := 0
	## The head is the dummy's: one plain colour, nothing in its vertices.
	var plain := false


## Notes `part`'s surfaces in `stills`. The head has no eyes, and a helmet
## hides it.
static func _plan_stills(stills: Array, part: MeshInstance3D, skeleton: Skeleton3D, plain: Material, helmeted: bool) -> void:
	var head: bool = part.get_meta("slot", "") == "head"
	if part.mesh == null or part.skin == null or (head and helmeted):
		return
	var bones: Array[Transform3D] = []
	for i in part.skin.get_bind_count():
		var named := part.skin.get_bind_name(i)
		var bone := skeleton.find_bone(named) if named != &"" else part.skin.get_bind_bone(i)
		bones.append(skeleton.get_bone_global_pose(maxi(bone, 0)) * part.skin.get_bind_pose(i))
	for s in part.mesh.get_surface_count():
		var own := part.mesh.surface_get_material(s)
		if head and own != null and not Human.is_skin(own.resource_name) and not own.resource_name.begins_with("MI_Eye"):
			continue
		var still := Still.new()
		still.name = "%s%d" % [part.name, s]
		still.arrays = MeshArrays.of(part.mesh, s)
		still.bones = bones
		still.material = plain if head else part.get_surface_override_material(s)
		still.plain = head
		if not head:
			for c in 4:
				var shift: int = Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + c * Mesh.ARRAY_FORMAT_CUSTOM_BITS
				still.customs |= (part.mesh as ArrayMesh).surface_get_format(s) & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift)
		stills.append(still)


## Each still's arrays as it stands posed, in the dummy's own space. Any
## thread.
static func _pose_stills(stills: Array, to_root: Transform3D) -> Array:
	var turn := Transform3D(to_root.basis.orthonormalized(), Vector3.ZERO)
	var out := []
	for still: Still in stills:
		var arrays := still.arrays.duplicate()
		var posed := PoseBaker._skinned(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL], arrays[Mesh.ARRAY_BONES],
				arrays[Mesh.ARRAY_WEIGHTS], still.bones)
		arrays[Mesh.ARRAY_VERTEX] = to_root * (posed[0] as PackedVector3Array)
		arrays[Mesh.ARRAY_NORMAL] = turn * (posed[1] as PackedVector3Array)
		var gone := [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]
		if still.plain:
			gone += [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]
		for channel: int in gone:
			arrays[channel] = null
		out.append(arrays)
	return out


static func _put_stills(root: Node3D, stills: Array, posed: Array) -> void:
	for i in stills.size():
		var still: Still = stills[i]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, posed[i], [], {}, still.customs)
		mesh.surface_set_material(0, still.material)
		MeshArrays.keep(mesh, 0, posed[i])
		var piece := MeshInstance3D.new()
		piece.name = still.name
		piece.mesh = mesh
		root.add_child(piece)


## Hangs gear on the posed body: each piece is built for the body at rest
## facing -Z (`ActorSkin._hang`), and is carried by its bone from there to
## where the bone stands now.
class Worn:
	var root: Node3D
	var skeleton: Skeleton3D
	var to_root: Transform3D
	const TURN := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)

	func _init(p_root: Node3D, p_skeleton: Skeleton3D, p_to_root: Transform3D) -> void:
		root = p_root
		skeleton = p_skeleton
		to_root = p_to_root

	## Where a bone is at rest, front -Z.
	func rest(bone_name: String) -> Vector3:
		return TURN * (to_root * skeleton.get_bone_global_rest(maxi(skeleton.find_bone(bone_name), 0)).origin)

	func between(from: String, to: String, out: float) -> Vector3:
		var side := ".L" if out < 0.0 else ".R"
		return rest(to + side) - rest(from + side)

	func on(piece: Node3D, bone_name: String, offset := Vector3.ZERO) -> void:
		_carry(piece, bone_name, Transform3D(piece.transform.basis, rest(bone_name) + offset))

	func limb(piece: Node3D, bone_name: String, child: String, out: float) -> void:
		var side := ".L" if out < 0.0 else ".R"
		var at := rest(bone_name + side)
		var up := (at - rest(child + side)).normalized()
		var front := (Vector3.FORWARD - up * up.dot(Vector3.FORWARD)).normalized()
		var turned := bone_name + side
		if bone_name == "LowerArm" and skeleton.find_bone("LowerArmTwistC" + side) >= 0:
			turned = "LowerArmTwistC" + side
			at = rest(turned)
		_carry(piece, turned, Transform3D(Basis(up.cross(-front).normalized(), up, -front), at))

	func _carry(piece: Node3D, bone_name: String, at: Transform3D) -> void:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			piece.free()
			return
		var moved := to_root * skeleton.get_bone_global_pose(bone) * (to_root * skeleton.get_bone_global_rest(bone)).affine_inverse()
		piece.transform = moved * TURN * at
		root.add_child(piece)
