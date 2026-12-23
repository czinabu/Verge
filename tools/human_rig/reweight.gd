extends Node
## Moves the skin weights of the meshes saved apart from the bodies (the
## suits and the modelled clothes) onto the skeleton's helper bones, the way
## `upgrade_rig.py` does the bodies' (`limb_weights.py`). Only the weights
## change: shapes, levels of detail and everything else are left as they were
## baked, so nothing has to be shaped or sewn again. Safe to run again.
## Needs a display or xvfb (a headless run keeps no mesh data):
##
##   python3 tools/human_rig/upgrade_rig.py            # the bodies first
##   godot --headless --path . --import
##   godot --path . res://tools/human_rig/reweight.tscn -- dump <dir>
##   python3 tools/human_rig/upgrade_rig.py --meshes <dir>
##   godot --path . res://tools/human_rig/reweight.tscn -- apply <dir>

const Human := preload("res://core/visual/human.gd")
const FOLDERS := ["res://assets/characters/humans/", "res://assets/characters/clothes/"]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["dump", "apply"]:
		printerr("usage: -- dump|apply <dir>")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(args[1])
	for folder: String in FOLDERS:
		for file in ResourceLoader.list_directory(folder):
			# suit_<build>_<part>.res, <outfit>_<build>_<part>[_<fit>].res
			# (an outfit's name may hold a "_" itself).
			var named := file.get_slice("_Part", 0)
			var build := named.get_slice("_", named.get_slice_count("_") - 1)
			if not file.ends_with(".res") or not file.contains("_Part") or build not in Human.BUILDS:
				continue
			if args[0] == "dump":
				_dump(folder + file, build, args[1])
			else:
				_apply(folder + file, args[1])
	get_tree().quit()


func _dump(path: String, build: String, dir: String) -> void:
	var rig: Node3D = (load(Human.rig_path(build)) as PackedScene).instantiate()
	var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	var skin := (skeleton.get_node("PartBody") as MeshInstance3D).skin
	var names := []
	var binds := []
	for i in skin.get_bind_count():
		var bind_name := String(skin.get_bind_name(i))
		names.append(bind_name if bind_name != "" else skeleton.get_bone_name(skin.get_bind_bone(i)))
		var at := skin.get_bind_pose(i)
		binds.append([at.basis.x.x, at.basis.x.y, at.basis.x.z, 0.0, at.basis.y.x, at.basis.y.y, at.basis.y.z, 0.0,
				at.basis.z.x, at.basis.z.y, at.basis.z.z, 0.0, at.origin.x, at.origin.y, at.origin.z, 1.0])
	rig.free()
	var mesh := load(path) as ArrayMesh
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var points := []
		for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			points.append([p.x, p.y, p.z])
		var bones := []
		var weights := []
		for v in points.size():
			bones.append(Array((arrays[Mesh.ARRAY_BONES] as PackedInt32Array).slice(v * 4, v * 4 + 4)))
			weights.append(Array((arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).slice(v * 4, v * 4 + 4)))
		var file := FileAccess.open(_file(dir, path, s, ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify({"names": names, "binds": binds, "points": points, "bones": bones, "weights": weights}))


func _apply(path: String, dir: String) -> void:
	var mesh := load(path) as ArrayMesh
	var surfaces: Array = mesh.get("_surfaces")
	for s in surfaces.size():
		var surface: Dictionary = surfaces[s]
		var moved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_file(dir, path, s, ".out.json")))
		var points: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var data: PackedByteArray = surface["skin_data"]
		# Four bones, then four weights, two bytes each.
		assert(data.size() == points.size() * 16 and (moved["bones"] as Array).size() == points.size())
		# What each bone moves, in the mesh's own space: what the renderer
		# culls a skinned mesh by.
		var boxes := []
		for v in points.size():
			var left := 65535
			for k in 4:
				var bone := int(moved["bones"][v][k])
				var weight := roundi(float(moved["weights"][v][k]) * 65535.0)
				left -= weight
				data.encode_u16(v * 16 + k * 2, bone)
				data.encode_u16(v * 16 + 8 + k * 2, weight)
				while boxes.size() <= bone:
					boxes.append(AABB(Vector3.ZERO, -Vector3.ONE))
				if weight > 0:
					var box: AABB = boxes[bone]
					boxes[bone] = AABB(points[v], Vector3.ZERO) if box.size.x < 0.0 else box.expand(points[v])
			# What rounding lost, on the bone with the most.
			data.encode_u16(v * 16 + 8, data.decode_u16(v * 16 + 8) + left)
		surface["skin_data"] = data
		surface["bone_aabbs"] = boxes
		surfaces[s] = surface
	var out := ArrayMesh.new()
	out.resource_name = mesh.resource_name
	out.set("_surfaces", surfaces)
	for meta in mesh.get_meta_list():
		out.set_meta(meta, mesh.get_meta(meta))
	var packed := FileAccess.get_file_as_bytes(path).slice(0, 4).get_string_from_ascii() == "RSCC"
	var err := ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS if packed else ResourceSaver.FLAG_NONE)
	print("reweighted ", path, " ", error_string(err))


static func _file(dir: String, path: String, surface: int, ending: String) -> String:
	return dir.path_join("%s.%d%s" % [path.get_file().get_basename(), surface, ending])
