extends RefCounted
## The launch worlds' models made by ChatGPT (the Astra pilot, scripts in
## `tools/blender/astra/`): Ashfront's Forge, the Concourse's gate arch and
## Frostline's warm beacon. Each keeps to the triangle budget its spec gave,
## is drawn a level of detail at a time (`Look.authored_lods`) with its
## collision guides dropped, and the solids its map builds are the same
## boxes as the model's guides, so what you see is what stops you.


static func run(t: Node) -> void:
	_forge(t)
	_gate(t)
	_beacon(t)


static func _forge(t: Node) -> void:
	var consts := (load("res://worlds/ashfront/map.gd") as GDScript).get_script_constant_map()
	var model := _model(t, "res://assets/buildings/ashfront/forge.glb",
			{"Forge_LOD0": 40000, "Forge_LOD1": 14000, "Forge_LOD2": 4000})
	if model == null:
		return
	var boxes: Array[AABB] = []
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		for b: Array in consts["FORGE_BUTTRESSES"]:
			for along: float in [-1.0, 1.0]:
				var size := Vector3(b[3], b[4], b[5]) if k % 2 == 0 else Vector3(b[5], b[4], b[3])
				var mid := turn * Vector3(b[0], b[1], along * b[2])
				boxes.append(AABB(mid - size * 0.5, size))
	_same_boxes(t, "the Forge's sloped armour", _guides(model, "Forge_COL_buttress*"), boxes)
	_levels(t, model, "Forge", consts["FORGE_LOD_SWITCH"])


static func _gate(t: Node) -> void:
	var consts := (load("res://worlds/plaza/map.gd") as GDScript).get_script_constant_map()
	var model := _model(t, consts["GATE_MODEL"], {"Gate_LOD0": 12000, "Gate_LOD1": 5000, "Gate_LOD2": 1500})
	if model == null:
		return
	var boxes: Array[AABB] = []
	for solid: Array in consts["GATE_SOLIDS"]:
		boxes.append(AABB((solid[0] as Vector3) - (solid[1] as Vector3) * 0.5, solid[1]))
	_same_boxes(t, "the gate arch's solids", _guides(model, "Gate_COL_*"), boxes)
	var opening := AABB(Vector3(-4.2, 0.1, -1.0), Vector3(8.4, 11.8, 2.0))
	var clear := true
	for box in boxes:
		clear = clear and not box.grow(-0.01).intersects(opening)
	t.check(clear, "and the arch's opening is clear to walk through")
	_levels(t, model, "Gate", consts["GATE_LOD_SWITCH"])


static func _beacon(t: Node) -> void:
	var consts := (load("res://worlds/frostline/map.gd") as GDScript).get_script_constant_map()
	var model := _model(t, consts["BEACON_MODEL"], {"Beacon_LOD0": 4000, "Beacon_LOD1": 1500, "Beacon_LOD2": 300})
	if model == null:
		return
	var boxes: Array[AABB] = []
	boxes.append(AABB(Vector3(-0.25, 0.0, -0.25), Vector3(0.5, 5.0, 0.5)))
	for part: Array in [consts["BEACON_FOOT"], consts["BEACON_HEAD"]]:
		var size: Vector3 = part[0]
		boxes.append(AABB(Vector3(0, float(part[1]), 0) - size * 0.5, size))
	_same_boxes(t, "the warm beacon's mast, foot and head", _guides(model, "Beacon_COL_*"), boxes)
	_levels(t, model, "Beacon", consts["BEACON_LOD_SWITCH"])


## The model at `path`, each of `budget`'s levels checked against it.
static func _model(t: Node, path: String, budget: Dictionary) -> Node3D:
	var scene := load(path) as PackedScene
	t.check(scene != null, "%s loads" % path.get_file())
	if scene == null:
		return null
	var model := scene.instantiate() as Node3D
	for level: String in budget:
		var found := model.find_children(level, "MeshInstance3D", true, false)
		var tris := _triangles((found[0] as MeshInstance3D).mesh) if found.size() == 1 else 0
		t.check(tris > 0 and tris <= int(budget[level]), "%s keeps to %d triangles (%d)" % [level, budget[level], tris])
	return model


static func _guides(model: Node3D, pattern: String) -> Array[AABB]:
	var out: Array[AABB] = []
	for found in model.find_children(pattern, "MeshInstance3D", true, false):
		var shape := found as MeshInstance3D
		out.append(shape.transform * shape.get_aabb())
	return out


static func _same_boxes(t: Node, what: String, guides: Array[AABB], boxes: Array[AABB]) -> void:
	var matched := 0
	for guide in guides:
		for box in boxes:
			if guide.position.distance_to(box.position) < 0.02 and guide.size.distance_to(box.size) < 0.02:
				matched += 1
				break
	t.check(not guides.is_empty() and guides.size() == boxes.size() and matched == guides.size(),
			"%s are the model's collision guides, box for box (%d of %d)" % [what, matched, guides.size()])


## The levels drawn one after another with no gap, the guides gone, and the
## detail setting's draw distances leaving them alone.
static func _levels(t: Node, model: Node3D, name: String, switch: Array) -> void:
	Look.authored_lods(model, switch)
	t.check(model.find_children(name + "_COL*", "Node3D", true, false).is_empty(),
			"%s's collision guides are not drawn" % name)
	var near := model.find_children(name + "_LOD0", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
	var mid := model.find_children(name + "_LOD1", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
	var far := model.find_children(name + "_LOD2", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
	t.check(is_equal_approx(near.visibility_range_end, mid.visibility_range_begin)
			and is_equal_approx(mid.visibility_range_end, far.visibility_range_begin)
			and near.visibility_range_begin == 0.0 and far.visibility_range_end == 0.0
			and near.has_meta(Look.OWN_LODS) and far.has_meta(Look.OWN_LODS),
			"%s's levels each take over where the one before stops, the last as far as the camera sees" % name)
	# A view that first looks from near a switch must find a level drawn: a
	# margin would leave neither (the gates' missing frames, 34 to 46 m).
	t.check([near, mid, far].all(func(level: GeometryInstance3D) -> bool:
			return level.visibility_range_begin_margin == 0.0 and level.visibility_range_end_margin == 0.0),
			"and with no margin round a switch where a first look would draw neither")
	model.free()


static func _triangles(mesh: Mesh) -> int:
	var count := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		count += (index as PackedInt32Array).size() / 3 if index != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return count
