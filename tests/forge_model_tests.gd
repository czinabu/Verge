extends RefCounted
## Ashfront's Forge as ChatGPT modelled it (`assets/buildings/ashfront/forge.glb`,
## its script `tools/blender/astra/forge.py`): inside the triangle budget
## its spec gave, drawn a level of detail at a time (`Look.authored_lods`),
## its collision guides dropped, and the map's solid sloped armour
## (`FORGE_BUTTRESSES`) the same boxes as the model's guides, so what you
## see is what stops you.

const MODEL := "res://assets/buildings/ashfront/forge.glb"
## The spec's budget for each level.
const BUDGET := {"Forge_LOD0": 40000, "Forge_LOD1": 14000, "Forge_LOD2": 4000}


static func run(t: Node) -> void:
	var scene := load(MODEL) as PackedScene
	t.check(scene != null, "the Forge's model loads")
	if scene == null:
		return
	var model := scene.instantiate() as Node3D
	for level: String in BUDGET:
		var found := model.find_children(level, "MeshInstance3D", true, false)
		t.check(found.size() == 1, "the model has its %s" % level)
		if found.size() == 1:
			var tris := _triangles((found[0] as MeshInstance3D).mesh)
			t.check(tris > 0 and tris <= int(BUDGET[level]), "%s keeps to %d triangles (%d)" % [level, BUDGET[level], tris])
	# Its buttress guides, as boxes in the Forge's own space.
	var guides: Array[AABB] = []
	for found in model.find_children("Forge_COL_buttress*", "MeshInstance3D", true, false):
		var shape := found as MeshInstance3D
		guides.append(shape.transform * shape.get_aabb())
	var map_script: GDScript = load("res://worlds/ashfront/map.gd")
	var consts := map_script.get_script_constant_map()
	var boxes: Array[AABB] = []
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		for b: Array in consts["FORGE_BUTTRESSES"]:
			for along: float in [-1.0, 1.0]:
				var size := Vector3(b[3], b[4], b[5]) if k % 2 == 0 else Vector3(b[5], b[4], b[3])
				var mid := turn * Vector3(b[0], b[1], along * b[2])
				boxes.append(AABB(mid - size * 0.5, size))
	var matched := 0
	for guide in guides:
		for box in boxes:
			if guide.position.distance_to(box.position) < 0.02 and guide.size.distance_to(box.size) < 0.02:
				matched += 1
				break
	t.check(guides.size() == boxes.size() and matched == guides.size(),
			"the map's sloped armour is the model's guides, box for box (%d of %d)" % [matched, guides.size()])
	Look.authored_lods(model, consts["FORGE_LOD_SWITCH"])
	t.check(model.find_children("*_COL*", "Node3D", true, false).filter(
			func(n: Node) -> bool: return not n.is_queued_for_deletion()).is_empty(),
			"its collision guides are not drawn")
	var near := model.find_children("Forge_LOD0", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
	var mid_level := model.find_children("Forge_LOD1", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
	var far := model.find_children("Forge_LOD2", "GeometryInstance3D", true, false)[0] as GeometryInstance3D
	t.check(is_equal_approx(near.visibility_range_end, mid_level.visibility_range_begin)
			and is_equal_approx(mid_level.visibility_range_end, far.visibility_range_begin)
			and near.visibility_range_begin == 0.0 and far.visibility_range_end == 0.0,
			"each level takes over where the one before stops, the last seen as far as the camera")
	t.check(near.has_meta(Look.OWN_LODS) and far.has_meta(Look.OWN_LODS),
			"and the detail setting's draw distances leave its levels alone")
	model.free()


static func _triangles(mesh: Mesh) -> int:
	var count := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var index: Variant = arrays[Mesh.ARRAY_INDEX]
		count += (index as PackedInt32Array).size() / 3 if index != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return count
