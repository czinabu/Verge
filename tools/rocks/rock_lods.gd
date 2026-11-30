extends SceneTree
## Thins the scanned rocks in `assets/props/rocks` to a game's budget:
## each GLB's mesh is given Godot's own levels of detail (`ImporterMesh`),
## the first level under `--tris` (default 2500) is kept, its unused
## vertices dropped, and the GLB written back. Run once after adding a rock:
## `godot --headless --path . -s tools/rocks/rock_lods.gd -- --tris 2500 <name> ...`

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var budget := 2500
	var names: Array[String] = []
	var i := 0
	while i < args.size():
		if args[i] == "--tris":
			budget = int(args[i + 1])
			i += 2
			continue
		names.append(args[i])
		i += 1
	for n in names:
		_thin(n, budget)
	quit()


func _thin(name: String, budget: int) -> void:
	var path := "res://assets/props/rocks/%s.glb" % name
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
		push_error("cannot read " + path)
		return
	var src: ImporterMesh = state.get_meshes()[0].mesh
	var arrays := src.get_surface_arrays(0)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	im.generate_lods(25.0, 60.0, [])
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var picked := idx
	for l in im.get_surface_lod_count(0):
		var cand := im.get_surface_lod_indices(0, l)
		picked = cand
		if cand.size() / 3 <= budget:
			break
	# Keep only the vertices the picked level uses.
	var remap := {}
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var src_pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var src_nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var src_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var out_idx := PackedInt32Array()
	for v in picked:
		if not remap.has(v):
			remap[v] = pos.size()
			pos.append(src_pos[v])
			nrm.append(src_nrm[v])
			uv.append(src_uv[v])
		out_idx.append(remap[v])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = pos
	out[Mesh.ARRAY_NORMAL] = nrm
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_INDEX] = out_idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var root := Node3D.new()
	root.name = name
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	var wdoc := GLTFDocument.new()
	var wstate := GLTFState.new()
	wdoc.append_from_scene(root, wstate)
	wdoc.write_to_filesystem(wstate, ProjectSettings.globalize_path(path))
	print("%s: %d -> %d tris, %d vertices" % [name, idx.size() / 3, out_idx.size() / 3, pos.size()])
	root.free()
