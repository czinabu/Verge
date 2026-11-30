extends SceneTree
## Brings free Megascans (Fab, Standard License: any engine, sold games, no
## credit) into the game: each FBX downloaded at Medium quality is read
## with `FBXDocument`, the piece the table names is baked to one mesh,
## laid on its flattest side where asked, set on y = 0 and scaled to a
## metre across (a set piece keeps its size in metres), thinned to the table's triangle budget (Godot's own
## levels of detail, as `tools/rocks/rock_lods.gd`) and written as a
## mesh-only GLB, with its maps shrunk beside it (`_Color`, `_NormalGL`,
## `_Rough`, and `_Metal` for metal) so the repository stays small.
##
## The downloads stay out of the repository. Run once after adding a row:
## `godot --headless --path . -s tools/megascans/ms_import.gd -- <downloads dir> [names]`
## (`<downloads dir>` holds one folder a download, as Fab unzips it).

## Each row: the name in the game, the download's folder, which piece of
## it (-1 the biggest; a pack holds several), the triangle budget, whether
## to lay it on its flattest side, where it goes, and whether it is metal
## (its metalness map is kept).
const KIT := [
	# Debris (`GroundDress`): loose pieces lying on the ground.
	{"name": "chunk_concrete_a", "src": "concrete_rubble_rhlxz_mid", "piece": 2, "tris": 260, "lay": true, "to": "debris"},
	{"name": "chunk_concrete_b", "src": "concrete_rubble_rhlxz_mid", "piece": 3, "tris": 260, "lay": true, "to": "debris"},
	{"name": "chunk_cinder", "src": "broken_cinder_blocks_rieq0_mid", "piece": 0, "tris": 260, "lay": true, "to": "debris"},
	{"name": "slab_concrete", "src": "concrete_debris_vlsscck_mid", "piece": -1, "tris": 240, "lay": true, "to": "debris"},
	{"name": "slab_asphalt", "src": "asphalt_debris_pack_tlhjacuva_mid", "piece": 2, "tris": 240, "lay": true, "to": "debris"},
	{"name": "plate_sheet", "src": "urban_shanty_town_sheet_metal_corrugated_02_xmoobai_mid", "piece": -1, "tris": 360, "lay": true, "to": "debris", "metal": true},
	{"name": "plate_scrap", "src": "industrial_abandonedfactory_debris_scrap_metal_rusted_xjijfel_mid", "piece": -1, "tris": 360, "lay": true, "to": "debris", "metal": true},
	{"name": "rod_bar", "src": "industrial_dock_scrap_bar_metal_rusty_01_ydpfdjn_mid", "piece": -1, "tris": 300, "lay": true, "to": "debris"},
	{"name": "rod_beam", "src": "military_trenches_ground_beam_metal_rocky_ydzncev_mid", "piece": -1, "tris": 400, "lay": true, "to": "debris", "metal": true},
	{"name": "pile_bricks", "src": "bricks_rubble_rirxx_mid", "piece": -1, "tris": 1400, "lay": false, "to": "debris"},
	{"name": "pile_construction", "src": "construction_rubble_rimag_mid", "piece": -1, "tris": 1400, "lay": false, "to": "debris"},
	{"name": "pile_concrete", "src": "urban_ruin_rubble_pile_concrete_m_xjiiee3_mid", "piece": -1, "tris": 1400, "lay": false, "to": "debris"},
	{"name": "pile_ruin", "src": "urban_ruin_rubble_pile_concrete_l_xjiocea_mid", "piece": -1, "tris": 1400, "lay": false, "to": "debris"},
	{"name": "pile_spill", "src": "concrete_rubble_pile_ujriaadga_mid", "piece": -1, "tris": 1400, "lay": false, "to": "debris"},
	{"name": "pile_brick_spill", "src": "industrial_abandonedfactory_rubble_pile_brick_l_xeznehd_mid", "piece": -1, "tris": 1400, "lay": false, "to": "debris"},
	{"name": "litter_ammo", "src": "military_ammo_can_uephdgehw_mid", "piece": -1, "tris": 300, "lay": false, "to": "debris", "metal": true},
	{"name": "litter_box", "src": "military_trenches_storage_box_metal_rusted_vlqjdbr_mid", "piece": -1, "tris": 300, "lay": true, "to": "debris", "metal": true},
	{"name": "litter_crate", "src": "military_wooden_box_ud4nfhofa_mid", "piece": 0, "tris": 300, "lay": false, "to": "debris"},
	{"name": "litter_crate_long", "src": "wooden_ammo_crate_ue1jcibfa_mid", "piece": -1, "tris": 400, "lay": false, "to": "debris"},
	{"name": "litter_wheel", "src": "rusty_wheel_vj2meecs_mid", "piece": -1, "tris": 400, "lay": true, "to": "debris", "metal": true},
	{"name": "litter_tank", "src": "rusty_metal_tank_wcvodhd_mid", "piece": -1, "tris": 300, "lay": true, "to": "debris", "metal": true},
	# Set pieces (`ScanProps`): kept at their real size, standing as scanned;
	# the map gives each its collision.
	{"name": "cover_barrier", "src": "old_concrete_barrier_vkurdfd_mid", "piece": -1, "tris": 1600, "lay": false, "to": "scans"},
	{"name": "cover_sandbag_a", "src": "military_trenches_wall_extrusion_metal_corrugated_02_ydxkaf0_mid", "piece": -1, "tris": 2000, "lay": false, "to": "scans", "metal": true},
	{"name": "cover_sandbag_b", "src": "military_trenches_wall_mixed_ydxlegi_mid", "piece": -1, "tris": 2000, "lay": false, "to": "scans", "metal": true},
	{"name": "cover_sheet_a", "src": "military_trenches_wall_metal_corrugated_09_ydxmbed_mid", "piece": -1, "tris": 1200, "lay": false, "to": "scans", "metal": true},
	{"name": "cover_sheet_b", "src": "military_trenches_wall_metal_corrugated_12_ydxkbamga_mid", "piece": -1, "tris": 1200, "lay": false, "to": "scans", "metal": true},
	{"name": "barrel_a", "src": "rusty_metal_barrel_tewscfuda_mid", "piece": -1, "tris": 700, "lay": false, "to": "scans", "metal": true},
	{"name": "barrel_b", "src": "rusty_metal_barrel_ui1maewga_mid", "piece": -1, "tris": 700, "lay": false, "to": "scans", "metal": true},
	{"name": "scrap_generator", "src": "industrial_junkyard_scrap_generator_rusty_xgziege_mid", "piece": -1, "tris": 1500, "lay": false, "to": "scans", "metal": true},
	{"name": "scrap_fuel_tank", "src": "industrial_sawmill_fuel_tank_metal_rusty_01_ybzhaix_mid", "piece": -1, "tris": 1500, "lay": false, "to": "scans", "metal": true},
	{"name": "scrap_drum", "src": "urban_gas_station_barrel_metal_rusty_yhejbjh_mid", "piece": -1, "tris": 800, "lay": false, "to": "scans", "metal": true},
	{"name": "ruin_pipe", "src": "concrete_pipe_vilidio_mid", "piece": -1, "tris": 800, "lay": false, "to": "scans"},
	{"name": "ruin_beam_a", "src": "urban_ruin_beam_piece_concrete_s_01_wmklbf1_mid", "piece": -1, "tris": 700, "lay": false, "to": "scans"},
	{"name": "ruin_beam_b", "src": "urban_ruin_beam_piece_concrete_s_02_wmklbcq_mid", "piece": -1, "tris": 700, "lay": false, "to": "scans"},
	{"name": "ruin_frame", "src": "urban_ruin_building_structure_concrete_m_02_wmklbaq_mid", "piece": -1, "tris": 1200, "lay": false, "to": "scans"},
	{"name": "ruin_wall_a", "src": "broken_wall_slunl_mid", "piece": -1, "tris": 1200, "lay": false, "to": "scans"},
	{"name": "ruin_wall_b", "src": "broken_wall_taqgh_mid", "piece": -1, "tris": 2000, "lay": false, "to": "scans"},
	{"name": "tree_burnt_a", "src": "military_trenches_tree_burnt_01_ydytdb3_mid", "piece": -1, "tris": 1800, "lay": false, "to": "scans"},
	{"name": "tree_burnt_b", "src": "military_trenches_tree_burnt_03_ydytdbi_mid", "piece": -1, "tris": 1200, "lay": false, "to": "scans"},
	{"name": "tree_burnt_c", "src": "military_trenches_tree_burnt_04_ydytcjk_mid", "piece": -1, "tris": 1200, "lay": false, "to": "scans"},
	# Cliffs (`PlanetProps`, the "outcrop" kind): stand past the map's edge.
	{"name": "cliff_sharp", "src": "sharp_cliff_rcygn_mid", "piece": -1, "tris": 5000, "lay": false, "to": "rocks"},
	{"name": "cliff_quarry", "src": "quarry_cliff_ubotbfjda_mid", "piece": -1, "tris": 5000, "lay": false, "to": "rocks"},
	{"name": "cliff_coast", "src": "huge_nordic_coastal_cliff_venrdcgga_mid", "piece": -1, "tris": 5000, "lay": false, "to": "rocks"},
]

const OUT := {"debris": "res://assets/props/debris/", "rocks": "res://assets/props/rocks/", "scans": "res://assets/props/scans/"}
## Map sizes: the colour and the normal sharp, the rest coarse.
## How tall a piece of debris may be against its size across.
const DEBRIS_TALL := 0.45
const COLOR_SIZE := 1024
const NORMAL_SIZE := 1024
const DETAIL_SIZE := 512


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <downloads dir> [names]")
		quit(1)
		return
	var src_root: String = args[0]
	var only := args.slice(1)
	for row: Dictionary in KIT:
		if only.is_empty() or only.has(row["name"]):
			_bring(src_root, row)
	quit()


func _bring(src_root: String, row: Dictionary) -> void:
	var dir := src_root.path_join(row["src"])
	var fbx := ""
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".fbx"):
			fbx = dir.path_join(f)
	if fbx == "":
		push_error("no FBX in " + dir)
		return
	var doc := FBXDocument.new()
	var state := FBXState.new()
	if doc.append_from_file(fbx, state) != OK:
		push_error("cannot read " + fbx)
		return
	var scene := doc.generate_scene(state)
	var pieces: Array = []
	_gather(scene, Transform3D.IDENTITY, pieces)
	if pieces.is_empty():
		push_error("no mesh in " + fbx)
		scene.free()
		return
	var pick: int = row["piece"]
	if pick < 0 or pick >= pieces.size():
		# The biggest piece: a pile's pack carries its loose stones apart.
		pick = 0
		for i in pieces.size():
			if _tris(pieces[i]) > _tris(pieces[pick]):
				pick = i
	var arrays := _baked(pieces[pick])
	scene.free()
	arrays = _stood(arrays) if row["to"] == "scans" else _set_down(arrays, bool(row["lay"]))
	if row["to"] == "debris":
		arrays = _kept_low(arrays)
	arrays = _thinned(arrays, int(row["tris"]))
	var out_dir: String = OUT[row["to"]]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	_write_glb(arrays, row["name"], out_dir + row["name"] + ".glb")
	_write_maps(dir, row, out_dir)
	var box := AABB()
	for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		box = box.expand(p)
	print("%s: %d tris, %.2f tall, %.2f across" % [row["name"], (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, box.size.y, maxf(box.size.x, box.size.z)])


func _gather(n: Node, parent: Transform3D, out: Array) -> void:
	var here := parent
	if n is Node3D:
		here = parent * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append([(n as MeshInstance3D).mesh, here])
	for c in n.get_children():
		_gather(c, here, out)


func _tris(piece: Array) -> int:
	var m: Mesh = piece[0]
	var t := 0
	for s in m.get_surface_count():
		t += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	return t


## The piece's surfaces as one surface, in its own place in the file.
func _baked(piece: Array) -> Array:
	var m: Mesh = piece[0]
	var xf: Transform3D = piece[1]
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var base := pos.size()
		for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
			pos.append(xf * p)
		for q: Vector3 in a[Mesh.ARRAY_NORMAL]:
			nrm.append((xf.basis * q).normalized())
		uv.append_array(a[Mesh.ARRAY_TEX_UV])
		var tris: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		# A mirrored node turns its triangles inside out: wind them back.
		var flip := xf.basis.determinant() < 0.0
		for t in range(0, tris.size(), 3):
			idx.append(base + tris[t])
			idx.append(base + tris[t + 2 if flip else t + 1])
			idx.append(base + tris[t + 1 if flip else t + 2])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = pos
	out[Mesh.ARRAY_NORMAL] = nrm
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_INDEX] = idx
	return out


## Laid on its flattest side (a loose piece), stood on y = 0, centred and
## scaled to a metre across.
func _set_down(arrays: Array, lay: bool) -> Array:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var box := _box(pos)
	var turn := Basis.IDENTITY
	if lay:
		var s := box.size
		if s.x < s.y and s.x <= s.z:
			turn = Basis(Vector3.BACK, PI * 0.5)
		elif s.z < s.y and s.z < s.x:
			turn = Basis(Vector3.RIGHT, PI * 0.5)
	for i in pos.size():
		pos[i] = turn * pos[i]
		nrm[i] = turn * nrm[i]
	box = _box(pos)
	var across := maxf(box.size.x, box.size.z)
	var mid := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	for i in pos.size():
		pos[i] = (pos[i] - mid) / across
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nrm
	return arrays


## A set piece as scanned, in metres: centred over the origin, its foot
## on y = 0.
func _stood(arrays: Array) -> Array:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := _box(pos)
	var mid := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	for i in pos.size():
		pos[i] -= mid
	arrays[Mesh.ARRAY_VERTEX] = pos
	return arrays


## A piece of debris is at most `DEBRIS_TALL` of its size tall (as
## `GroundDress` asks), shrunk whole if not, never squashed.
func _kept_low(arrays: Array) -> Array:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tall := _box(pos).size.y
	if tall <= DEBRIS_TALL:
		return arrays
	for i in pos.size():
		pos[i] *= DEBRIS_TALL / tall
	arrays[Mesh.ARRAY_VERTEX] = pos
	return arrays


func _box(pos: PackedVector3Array) -> AABB:
	var box := AABB(pos[0], Vector3.ZERO)
	for p in pos:
		box = box.expand(p)
	return box


## The first of Godot's levels of detail under `budget`, its unused
## vertices dropped.
func _thinned(arrays: Array, budget: int) -> Array:
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var picked := idx
	if idx.size() / 3 > budget:
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
		im.generate_lods(25.0, 60.0, [])
		for l in im.get_surface_lod_count(0):
			picked = im.get_surface_lod_indices(0, l)
			if picked.size() / 3 <= budget:
				break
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
	return out


func _write_glb(arrays: Array, name: String, path: String) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var root := Node3D.new()
	root.name = name
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_scene(root, state)
	doc.write_to_filesystem(state, ProjectSettings.globalize_path(path))
	root.free()


func _write_maps(dir: String, row: Dictionary, out_dir: String) -> void:
	var maps := {"BaseColor": ["_Color", COLOR_SIZE], "Normal": ["_NormalGL", NORMAL_SIZE]}
	if row["to"] != "rocks":
		maps["Roughness"] = ["_Rough", DETAIL_SIZE]
		if row.get("metal", false):
			maps["Metalness"] = ["_Metal", DETAIL_SIZE]
	for f in DirAccess.get_files_at(dir):
		for key: String in maps:
			if not f.ends_with("_2K_%s.jpg" % key):
				continue
			var img := Image.load_from_file(dir.path_join(f))
			var size: int = maps[key][1]
			img.resize(size, size, Image.INTERPOLATE_LANCZOS)
			img.save_jpg(ProjectSettings.globalize_path(out_dir + row["name"] + maps[key][0] + ".jpg"), 0.88)
