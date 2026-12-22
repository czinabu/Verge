extends Node
## Step 1 of modelling clothes (`tools/clothes/README.md`): writes each
## build's suited body, as the game wears it (`Human.build`), and its
## skeleton to `<dir>/<build>.json` and `<build>.bin` for `make.py`.
## Needs a display or xvfb (a headless run keeps no mesh data):
##
##   godot --path . res://tools/clothes/dump.tscn -- <dir> [build...]

const Human := preload("res://core/visual/human.gd")
const SuitShape := preload("res://core/visual/suit_shape.gd")
const BootShape := preload("res://core/visual/boot_shape.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0]
	var builds := args.slice(1) if args.size() > 1 else PackedStringArray(Human.BUILDS)
	for build in builds:
		var rig: Node3D = (load(Human.rig_path(build)) as PackedScene).instantiate()
		SuitShape.apply(rig, build)
		BootShape.apply(rig, build)
		var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
		var bin := FileAccess.open(dir.path_join(build + ".bin"), FileAccess.WRITE)
		var info := {"parts": {}, "bones": [], "marks": {}}
		var marks := Human.body_marks(build)
		for mark: String in marks:
			var at: Vector4 = marks[mark]
			info["marks"][mark] = [at.x, at.y, at.z, at.w]
		for i in skeleton.get_bone_count():
			info["bones"].append([skeleton.get_bone_name(i), skeleton.get_bone_parent(i), _flat(skeleton.get_bone_global_rest(i))])
		for part: String in Human.SLOT_NODES.values():
			var node := skeleton.find_child(part, false, false) as MeshInstance3D
			var binds := []
			for b in node.skin.get_bind_count():
				var bind := String(node.skin.get_bind_name(b))
				binds.append([bind if bind != "" else skeleton.get_bone_name(node.skin.get_bind_bone(b)), _flat(node.skin.get_bind_pose(b))])
			var surfaces := []
			for s in node.mesh.get_surface_count():
				var arrays := node.mesh.surface_get_arrays(s)
				var entry := {"material": node.mesh.surface_get_material(s).resource_name}
				for pair: Array in [["v", Mesh.ARRAY_VERTEX], ["n", Mesh.ARRAY_NORMAL], ["uv", Mesh.ARRAY_TEX_UV],
						["rest", Mesh.ARRAY_CUSTOM0], ["bones", Mesh.ARRAY_BONES], ["weights", Mesh.ARRAY_WEIGHTS],
						["index", Mesh.ARRAY_INDEX], ["tangent", Mesh.ARRAY_TANGENT]]:
					var list: Variant = arrays[pair[1]]
					if list == null:
						continue
					var bytes: PackedByteArray = list.to_byte_array()
					entry[pair[0]] = [bin.get_position(), bytes.size(), list is PackedInt32Array]
					bin.store_buffer(bytes)
				surfaces.append(entry)
			info["parts"][part] = {"binds": binds, "surfaces": surfaces}
		FileAccess.open(dir.path_join(build + ".json"), FileAccess.WRITE).store_string(JSON.stringify(info))
		print("dumped ", build)
		rig.free()
	get_tree().quit()


func _flat(t: Transform3D) -> Array:
	return [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
			t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z]
