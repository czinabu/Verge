extends Node
## Step 3 of modelling clothes (`tools/clothes/README.md`): turns what
## `make.py` wrote into the meshes the game loads (`Clothes.mesh_path`), with
## their levels of detail. Needs a display or xvfb:
##
##   godot --path . res://tools/clothes/bake.tscn -- <dir> [--outfit Field] [build...]

const Clothes := preload("res://core/visual/clothes.gd")
const LOD_MERGE_ANGLE := 25.0

var _outfit := "Field"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--outfit")
	if at >= 0:
		_outfit = args[at + 1]
		args.remove_at(at + 1)
		args.remove_at(at)
	var builds: Array = Array(args.slice(1)) if args.size() > 1 else Clothes.MODELLED[_outfit]
	for build: String in builds:
		var stem := args[0].path_join("%s_%s" % [build, _outfit.to_lower()])
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(stem + ".json"))
		var raw := FileAccess.get_file_as_bytes(stem + ".bin")
		for part: String in info:
			for variant: String in ["", "framed", "strapped"]:
				if variant == "" or info[part].has("v_" + variant):
					_bake(info[part], raw, build, part, variant)
	get_tree().quit()


func _bake(entry: Dictionary, raw: PackedByteArray, build: String, part: String, variant: String) -> void:
	var suffix := "_" + variant if variant != "" else ""
	var floats := func(key: String) -> PackedFloat32Array:
		return raw.slice(int(entry[key][0]), int(entry[key][0]) + int(entry[key][1])).to_float32_array()
	var ints := func(key: String) -> PackedInt32Array:
		return raw.slice(int(entry[key][0]), int(entry[key][0]) + int(entry[key][1])).to_int32_array()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vectors(floats.call("v" + suffix))
	arrays[Mesh.ARRAY_NORMAL] = _vectors(floats.call("n" + suffix))
	arrays[Mesh.ARRAY_TANGENT] = floats.call("tangent")
	arrays[Mesh.ARRAY_CUSTOM0] = floats.call("rest")
	arrays[Mesh.ARRAY_BONES] = ints.call("bones")
	arrays[Mesh.ARRAY_WEIGHTS] = floats.call("weights")
	arrays[Mesh.ARRAY_INDEX] = ints.call("index")
	var uv: PackedFloat32Array = floats.call("uv")
	var uvs := PackedVector2Array()
	for i in uv.size() / 2:
		uvs.append(Vector2(uv[i * 2], uv[i * 2 + 1]))
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var paint: PackedFloat32Array = floats.call("color")
	var colours := PackedColorArray()
	for i in paint.size() / 4:
		colours.append(Color(paint[i * 4], paint[i * 4 + 1], paint[i * 4 + 2], paint[i * 4 + 3]))
	arrays[Mesh.ARRAY_COLOR] = colours
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "cloth",
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	made.generate_lods(LOD_MERGE_ANGLE, 0.0, [])
	var path: String = Clothes.mesh_path(_outfit, build, part, variant)
	var err := ResourceSaver.save(made.get_mesh(), path, ResourceSaver.FLAG_COMPRESS)
	print("baked %s: %d triangles, %d levels, %s" % [path, arrays[Mesh.ARRAY_INDEX].size() / 3,
			made.get_surface_lod_count(0), error_string(err)])


static func _vectors(list: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in list.size() / 3:
		out.append(Vector3(list[i * 3], list[i * 3 + 1], list[i * 3 + 2]))
	return out
