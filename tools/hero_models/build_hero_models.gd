extends SceneTree
## Builds the hero models in `assets/hero` (see its README.md) from the Fab
## downloads, laid out as they unpack:
##   godot --headless --path . -s tools/hero_models/build_hero_models.gd -- <downloads> [name]
## <downloads> holds `pistolmodern_1.glb` and its `textures/` zip unpacked,
## `sci-fi-gun/`, `park/` (the sniper pack) and `sk_rsg_bike_reskin_fbx/`.
## [name] (pistol, rifle, sniper or bike) builds just that one.
##
## Each model gets real PBR materials from its maps (shrunk to `cap`), is
## turned so a gun points along +X with Y up (the gun packs' way) and the
## bike faces -Z, has every node's transform baked into its vertices (so
## `Look.model_bounds` measures it truly), and is written as one GLB with
## its maps inside. The bike is scaled to the game's 1.5 m wheelbase and
## stood on y = 0, its wheels centred on their axles, and its steering front
## end cut out of the body as "Fork" (`in_fork`).
var src := ""
var rot := {  # name -> Basis applied to the whole model
	"pistol": Basis(Vector3.UP, PI / 2.0),
	"bike": Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.8215),
	"sniper": Basis(Vector3.BACK, PI) * Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)),
}

var cap := 2048
var shift := {"bike": Vector3(0, 0.024, 0.14)}

func _tex(f: String) -> Texture2D:
	var img := Image.load_from_file(src.path_join(f))
	if img.get_width() > cap:
		img.resize(cap, cap, Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _mat(name: String, base: String, normal: String, metal: String, rough: String, ao := "", orm := "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.albedo_texture = _tex(base)
	if normal != "":
		m.normal_enabled = true
		m.normal_texture = _tex(normal)
	if orm != "":
		var t := _tex(orm)
		m.metallic = 1.0; m.metallic_texture = t; m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.roughness = 1.0; m.roughness_texture = t; m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.ao_enabled = true; m.ao_texture = t; m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	else:
		if metal != "":
			m.metallic = 1.0; m.metallic_texture = _tex(metal); m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		else:
			m.metallic = 0.6
		if rough != "":
			m.roughness = 1.0; m.roughness_texture = _tex(rough); m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		else:
			m.roughness = 0.5
		if ao != "":
			m.ao_enabled = true; m.ao_texture = _tex(ao); m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return m

const OUT := {"pistol": "Hero_Pistol.glb", "rifle": "Hero_Rifle.glb", "sniper": "Hero_Marksman.glb", "bike": "Enduro.glb"}

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <downloads> [pistol|rifle|sniper|bike]")
		quit(1)
		return
	src = args[0]
	var only := args[1] if args.size() > 1 else ""
	var p := "textures/Textures/Textures/PBR/Textures 2K/LP-Sci-fi pistol_Material-main_"
	var pistol := _mat("Pistol", p+"BaseColor.png", p+"Normal.png", p+"Metallic.png", p+"Roughness.png", p+"AO.png")
	# The rifle's six maps sets are numbered; matched to its materials by
	# their baked AO sheets (Blue.png and the like).
	var rifle := {}
	var sets := ["steel", "blue", "grey", "metal", "bolt", "glass"]
	for i in sets.size():
		var k: String = sets[i]
		cap = 2048 if k == "steel" else 1024
		var r := "sci-fi-gun/textures/Sci-Fi_Gun_100%d_" % (i + 1)
		rifle[k] = _mat("Rifle_" + k, r+"BaseColor.jpg", r+"Normal.jpg", r+"Metallic.jpg",
				r+"Roughness.jpg" if FileAccess.file_exists(src.path_join(r+"Roughness.jpg")) else "")
	var sn := {}
	var parts := {"body": "1_M1_1", "bolt": "2_M2", "m3": "3_M3", "mag": "4_M4", "trigger": "6_M6"}
	for k: String in parts:
		cap = 2048 if k == "body" else 512
		var r := "park/Texture/SM_Weapon_Sniper_%s_" % parts[k]
		sn[k] = _mat("Sniper_" + k, r+"BaseColor.jpg", r+"Normal.jpg", "", "", "", r+"OcclusionRoughnessMetallic.jpg")
	cap = 2048
	var bk := {}
	for k in ["01", "02"]:
		var r := "sk_rsg_bike_reskin_fbx/Dirty/SK_RSG_Bike_Body_%s_Dirty_" % k
		bk[k] = _mat("Bike_" + k, r+"BC.png", r+"N.png", r+"M.png", r+"R.png", r+"AO.png")
	var jobs := {
		"pistol": ["pistolmodern_1.glb", func(_n: String, _m: String): return pistol],
		"rifle": ["sci-fi-gun/source/Sci-Fi_Gun_sketchfab.fbx", func(_n: String, m: String): return rifle[{"White": "steel", "blue": "blue", "Grey": "grey", "Metal": "metal", "Bolt": "bolt", "glass": "glass"}[m]]],
		"sniper": ["park/Mesh/SK_Weapon_Sniper.fbx", func(_n: String, m: String): return sn[{"M1_1": "body", "M2": "bolt", "M3": "m3", "M4": "mag", "M6": "trigger"}[m]]],
		"bike": ["sk_rsg_bike_reskin_fbx/SK_RSG_Bike.fbx", func(_n: String, m: String): return bk["02" if m == "body_2" else "01"]],
	}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/hero"))
	for name: String in jobs:
		if only != "" and name != only:
			continue
		var file: String = src.path_join(jobs[name][0])
		var doc_in: GLTFDocument = FBXDocument.new() if file.ends_with(".fbx") else GLTFDocument.new()
		var state_in: GLTFState = FBXState.new() if file.ends_with(".fbx") else GLTFState.new()
		if doc_in.append_from_file(file, state_in) != OK:
			push_error("could not read " + file)
			continue
		var model := doc_in.generate_scene(state_in) as Node3D
		var root := Node3D.new()
		root.name = name.capitalize()
		_collect(model, model, root, jobs[name][1], rot.get(name, Basis.IDENTITY), shift.get(name, Vector3.ZERO))
		model.free()
		if name == "bike":
			_split_fork(root)
		var doc := GLTFDocument.new()
		doc.image_format = "JPEG"
		doc.lossy_quality = 0.9
		var state := GLTFState.new()
		var err := doc.append_from_scene(root, state)
		if err == OK:
			err = doc.write_to_filesystem(state, ProjectSettings.globalize_path("res://assets/hero/" + OUT[name]))
		print("%s -> %s: %s" % [name, OUT[name], error_string(err)])
		root.free()
	quit()

# Copies every mesh, baked to its place in the model (skeletons in rest pose),
# into `root` as a flat list of MeshInstance3D, with the new materials.
func _collect(n: Node, top: Node3D, root: Node3D, pick: Callable, turn: Basis, move := Vector3.ZERO) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var mi := n as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var up: Node = mi
		while up != null and up != top:
			if up is Node3D:
				xf = (up as Node3D).transform * xf
			up = up.get_parent()
		var copy := MeshInstance3D.new()
		xf = Transform3D(turn, move) * xf
		var nb := xf.basis.inverse().transposed()
		var mesh := ArrayMesh.new()
		for i in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(i)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for k in v.size():
				v[k] = xf * v[k]
			arr[Mesh.ARRAY_VERTEX] = v
			if arr[Mesh.ARRAY_NORMAL] != null:
				var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for k in nn.size():
					nn[k] = (nb * nn[k]).normalized()
				arr[Mesh.ARRAY_NORMAL] = nn
			if arr[Mesh.ARRAY_TANGENT] != null:
				var tg: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
				for k in range(0, tg.size(), 4):
					var t3 := (xf.basis * Vector3(tg[k], tg[k + 1], tg[k + 2])).normalized()
					tg[k] = t3.x; tg[k + 1] = t3.y; tg[k + 2] = t3.z
				arr[Mesh.ARRAY_TANGENT] = tg
			arr[Mesh.ARRAY_BONES] = null
			arr[Mesh.ARRAY_WEIGHTS] = null
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var old := mi.mesh.surface_get_material(i)
			mesh.surface_set_material(i, pick.call(mi.name, old.resource_name if old else ""))
		copy.mesh = mesh
		if "_Front" in String(mi.name) or "_Back" in String(mi.name):
			var c := mesh.get_aabb().get_center()
			mesh = ArrayMesh.new()
			for i in copy.mesh.get_surface_count():
				var arr: Array = copy.mesh.surface_get_arrays(i)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for k in v.size():
					v[k] -= c
				arr[Mesh.ARRAY_VERTEX] = v
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				mesh.surface_set_material(i, copy.mesh.surface_get_material(i))
			copy.mesh = mesh
			copy.position = c
		copy.name = String(mi.name).validate_node_name()
		if not copy.name.is_valid_ascii_identifier():
			copy.name = "Part%d" % root.get_child_count()
		root.add_child(copy)
	for c in n.get_children():
		_collect(c, top, root, pick, turn, move)


# The bike's front end turns with the steering, so it is cut out of the body
# into "Fork": every triangle ahead of a line along the steering axis (just
# behind the fork tubes), the bars and grips above the tank, and the front
# hub ("rudder"). In the model's frame (facing -Z).
const AXLE := Vector2(-0.75, 0.36)  # (z, y)
const HEAD := Vector2(-0.43, 1.06)
const CUT_BEHIND := 0.07

static func in_fork(p: Vector3) -> bool:
	var axis := (HEAD - AXLE).normalized()
	var rel := Vector2(p.z, p.y) - AXLE
	var ahead := axis.x * rel.y - axis.y * rel.x  # > 0 ahead (towards -Z) of the axis
	if ahead > -CUT_BEHIND and p.y > 0.55:
		return true
	return p.y > 1.16 and p.z < -0.12 and p.z > -0.5

func _split_fork(root: Node3D) -> void:
	var body: MeshInstance3D
	var hub: MeshInstance3D
	for c in root.get_children():
		if c.name.ends_with("bike_01"):
			body = c
		elif c.name.ends_with("rudder_01"):
			hub = c
	var keep := ArrayMesh.new()
	var fork := ArrayMesh.new()
	for i in body.mesh.get_surface_count():
		var arr: Array = body.mesh.surface_get_arrays(i)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var a := PackedInt32Array()
		var b := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var c := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
			var dst := b if in_fork(c) else a
			dst.append(idx[t]); dst.append(idx[t + 1]); dst.append(idx[t + 2])
		for pair in [[keep, a], [fork, b]]:
			if (pair[1] as PackedInt32Array).is_empty():
				continue
			var copy := arr.duplicate()
			copy[Mesh.ARRAY_INDEX] = pair[1]
			(pair[0] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, copy)
			(pair[0] as ArrayMesh).surface_set_material((pair[0] as ArrayMesh).get_surface_count() - 1, body.mesh.surface_get_material(i))
	body.mesh = keep
	body.name = "Body"
	var front := MeshInstance3D.new()
	front.name = "Fork"
	front.mesh = fork
	root.add_child(front)
	hub.name = "ForkHub"
