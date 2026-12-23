extends RefCounted
## Wildlife sculpted in Blender (`tools/blender/creatures`, DESIGN.md "The
## Spore Marsh", docs/systems/marsh-and-ashfront.md): one skinned mesh a look
## (`assets/characters/creatures/<file>.glb`), sculpted on the same walking
## skeleton the beast's skin already plays (`Leela.glb`), and hung on that
## skeleton as it is, so every clip drives it as it drove the old pieces.
## Its surfaces are named for what the game dresses them in: "Hide" and
## "Shell" are baked (`creature_baked.gdshader`), the rest ("Bone", "Glow",
## "Soft", "Moss", "Cap", "Fin", "Ice") take the materials the skin hands
## over, so a world's glow still lights them. View only, and nothing is
## loaded on a headless server.

const DIR := "res://assets/characters/creatures/"
const SHADER := "res://assets/shaders/creature_baked.gdshader"
## The fine detail laid over a baked hide, by the skin's "detail": scales,
## or hair for a furred beast.
const DETAILS := {"scales": "res://assets/characters/creatures/scales_normal.png",
		"fur": "res://assets/characters/creatures/fur_normal.png"}

## The forelimbs' bones, shoulder before elbow (a model has them or not).
const LIMBS: Array[String] = ["Fore.L", "Claw.L", "Fore.R", "Claw.R"]

## file -> {"mesh": Mesh, "binds": [[bone name, Transform3D]], "hides": {surface: BaseMaterial3D},
## "limbs": [[bone, parent, rest]]}; an empty Dictionary for a file that could not be read.
static var _prepared := {}
## file -> the Skin made for the walking skeleton (every body that plays it
## has the same rest, so one Skin serves them all).
static var _skins := {}


static func has_model(file: String) -> bool:
	return file != "" and ResourceLoader.exists(DIR + file + ".glb")


## Hangs `file`'s mesh on `skeleton`. `plain` maps a surface's name to the
## material it is drawn in; `glow` is the world's glow for the baked hide's
## freckles and rim; `detail_tiles` how many times the fine detail
## (`detail_kind`, a key of `DETAILS`) repeats across the hide's texture. Returns the hide materials made for this body
## (for its hit flash), or an empty array when the model could not be worn.
static func wear(skeleton: Skeleton3D, file: String, plain: Dictionary, glow: Color, detail_tiles := 28.0,
		detail_kind := "scales") -> Array[ShaderMaterial]:
	var made: Array[ShaderMaterial] = []
	var prep := _prepare(file)
	if prep.is_empty():
		return made
	_add_bones(skeleton, prep["limbs"])
	var skin := _skin_for(skeleton, file, prep)
	if skin == null:
		return made
	var mesh: Mesh = prep["mesh"]
	var body := MeshInstance3D.new()
	body.name = "CreatureModel"
	body.mesh = mesh
	body.skin = skin
	skeleton.add_child(body)
	body.skeleton = body.get_path_to(skeleton)
	var detail := load(DETAILS.get(detail_kind, DETAILS["scales"])) as Texture2D
	var shader := load(SHADER) as Shader
	for i in mesh.get_surface_count():
		var source := mesh.surface_get_material(i)
		var surface := String(source.resource_name) if source else ""
		var baked := (prep["hides"] as Dictionary).get(surface) as BaseMaterial3D
		if baked != null:
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("base_tex", baked.albedo_texture)
			mat.set_shader_parameter("normal_tex", baked.normal_texture)
			mat.set_shader_parameter("rough_tex", baked.roughness_texture)
			mat.set_shader_parameter("glow_tex", baked.emission_texture)
			mat.set_shader_parameter("detail_tex", detail)
			mat.set_shader_parameter("detail_tiles", detail_tiles)
			mat.set_shader_parameter("glow", glow)
			body.set_surface_override_material(i, mat)
			made.append(mat)
		elif plain.has(surface):
			body.set_surface_override_material(i, plain[surface])
	return made


## Gives `skeleton` the bones `file`'s model has and it lacks: the forelimbs
## (`tools/blender/creatures/forelimbs.py`), which only a beast's attack
## turns (`BeastAttack`), so they lie at rest under every other clip.
static func _add_bones(skeleton: Skeleton3D, bones: Array) -> void:
	for bone: Array in bones:
		if skeleton.find_bone(bone[0]) < 0:
			add_bone(skeleton, bone[0], bone[1], bone[2])


## A bone named `bone_name` under `parent`, at rest at `rest` in its frame.
static func add_bone(skeleton: Skeleton3D, bone_name: String, parent: String, rest: Transform3D) -> void:
	var bone := skeleton.add_bone(bone_name)
	skeleton.set_bone_parent(bone, skeleton.find_bone(parent))
	skeleton.set_bone_rest(bone, rest)
	skeleton.reset_bone_pose(bone)


static func _prepare(file: String) -> Dictionary:
	if _prepared.has(file):
		return _prepared[file]
	_prepared[file] = {}
	var scene := load(DIR + file + ".glb") as PackedScene
	if scene == null:
		return {}
	var root := scene.instantiate() as Node3D
	var source: MeshInstance3D = null
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).skin != null:
			source = node
			break
	var skeleton := root.find_child("*", true, false) as Skeleton3D
	for node in root.find_children("*", "Skeleton3D", true, false):
		skeleton = node
	if source == null or skeleton == null:
		root.free()
		return {}
	# Where the mesh's vertices sit in its skeleton's frame: the bind poses
	# are rebuilt from that for whichever skeleton wears it.
	var to_skeleton := _in_root(skeleton, root).affine_inverse() * _in_root(source, root)
	var binds: Array = []
	for i in source.skin.get_bind_count():
		var bind_name := source.skin.get_bind_name(i)
		if bind_name == &"":
			bind_name = skeleton.get_bone_name(source.skin.get_bind_bone(i))
		binds.append([String(bind_name), to_skeleton])
	var hides := {}
	var mesh: Mesh = source.mesh
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as BaseMaterial3D
		if mat != null and String(mat.resource_name) in ["Hide", "Shell"]:
			hides[String(mat.resource_name)] = mat
	var limbs: Array = []
	for limb in LIMBS:
		var bone := skeleton.find_bone(limb)
		if bone >= 0:
			limbs.append([limb, skeleton.get_bone_name(skeleton.get_bone_parent(bone)), skeleton.get_bone_rest(bone)])
	_prepared[file] = {"mesh": mesh, "binds": binds, "hides": hides, "limbs": limbs}
	root.free()
	return _prepared[file]


static func _skin_for(skeleton: Skeleton3D, file: String, prep: Dictionary) -> Skin:
	if _skins.has(file):
		return _skins[file]
	var skin := Skin.new()
	for bind: Array in prep["binds"]:
		var bone := skeleton.find_bone(bind[0])
		if bone < 0:
			push_warning("CreatureModel: %s has no bone %s" % [file, bind[0]])
			return null
		skin.add_named_bind(bind[0], skeleton.get_bone_global_rest(bone).affine_inverse() * (bind[1] as Transform3D))
	_skins[file] = skin
	return skin


static func _in_root(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != root:
		if at is Node3D:
			xf = (at as Node3D).transform * xf
		at = at.get_parent()
	return xf


## The wildlife's attacks (`tools/blender/creatures/attacks.py`): clips on
## the walking skeleton, each with its marks (frames at `fps`: "lead" ends
## the windup, "hit" the blow, "follow_end" the follow-through, "ready" back
## at rest; "arms" the forelimbs' turns a frame). `BeastAttack` plays them.
const ATTACKS := "res://assets/characters/creatures/creature_attacks.glb"
const ATTACK_MARKS := "res://assets/characters/creatures/creature_attacks.marks.json"
## {"anims": {name: Animation}, "marks": {name: Dictionary}, "fps": float},
## empty when the file could not be read.
static var _attacks := {}


static func attack(clip: String) -> Dictionary:
	if _attacks.is_empty():
		_attacks = {"anims": {}, "marks": {}, "fps": 30.0}
		var scene := load(ATTACKS) as PackedScene if ResourceLoader.exists(ATTACKS) else null
		var text := FileAccess.get_file_as_string(ATTACK_MARKS)
		var parsed: Variant = JSON.parse_string(text) if text != "" else null
		if scene != null and parsed is Dictionary:
			var root := scene.instantiate()
			var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if player:
				for anim_name: StringName in player.get_animation_list():
					_attacks["anims"][String(anim_name)] = player.get_animation(anim_name)
			root.free()
			_attacks["marks"] = (parsed as Dictionary).get("clips", {})
			_attacks["fps"] = float((parsed as Dictionary).get("fps", 30.0))
	if not (_attacks["anims"] as Dictionary).has(clip) or not (_attacks["marks"] as Dictionary).has(clip):
		return {}
	return {"anim": _attacks["anims"][clip], "marks": _attacks["marks"][clip], "fps": _attacks["fps"]}
