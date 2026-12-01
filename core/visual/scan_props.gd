class_name ScanProps
extends RefCounted
## Scanned set pieces (free Megascans, `tools/megascans`, kept out of the
## public repository): barricade walls, barrels, scrap, broken concrete and
## burnt trees, each kept at its size in metres, standing on y = 0 and
## centred over the origin. View only: a map places their collision in its
## gameplay pass from the sizes it knows, and draws them here, so a
## checkout without the scans plays the same and shows plain boxes.
##
## `draw` makes one MultiMesh a scan and `CELL` square, drawn only within
## `reach` of it (a MultiMesh is culled by its whole box, so one spread
## over the map would be judged from its middle), so a field of them costs
## a few draws a kind.

const DIR := "res://assets/props/scans/"
## Metres a side of the squares a field of scans is cut into.
const CELL := 96.0

static var _meshes := {}


## Whether the scan `name` is there.
static func has(name: String) -> bool:
	return ResourceLoader.exists(DIR + name + ".glb")


## The scan's mesh, its own maps on it, worn in `tint`.
static func mesh(name: String, tint := Color.WHITE) -> ArrayMesh:
	var key := "%s:%s" % [name, tint.to_html()]
	if not _meshes.has(key):
		var scene: Node = (load(DIR + name + ".glb") as PackedScene).instantiate()
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		var m := ((found[0] as MeshInstance3D).mesh as ArrayMesh).duplicate() as ArrayMesh
		scene.free()
		m.surface_set_material(0, GroundDress.scan_material(name, tint, DIR))
		_meshes[key] = m
	return _meshes[key]


## `placed` as scans: each entry `[name, Transform3D]`, one MultiMesh a
## name and square, each drawn within `reach` of its square. A name whose scan is missing is drawn as boxes the size
## `sizes[name]` (Vector3) gives, in `plain`, so nothing solid goes unseen.
static func draw(placed: Array, tint: Color, reach: float, sizes := {}, plain: Material = null) -> Node3D:
	var root := Node3D.new()
	root.name = "Scans"
	var groups := {}
	for entry: Array in placed:
		var at: Vector3 = (entry[1] as Transform3D).origin
		var key := [entry[0], Vector2i(floori(at.x / CELL), floori(at.z / CELL))]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(entry[1])
	for key: Array in groups:
		var name: String = key[0]
		var list: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var lift := Transform3D.IDENTITY
		if has(name):
			mm.mesh = mesh(name, tint)
		elif sizes.has(name):
			var box := BoxMesh.new()
			box.size = sizes[name]
			box.material = plain
			mm.mesh = box
			lift = Transform3D(Basis.IDENTITY, Vector3(0, box.size.y * 0.5, 0))
		else:
			continue
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, (list[i] as Transform3D) * lift)
		var node := MultiMeshInstance3D.new()
		node.name = "Scan_%s_%d_%d" % [name, key[1].x, key[1].y]
		node.multimesh = mm
		node.visibility_range_end = reach + CELL * 0.7
		root.add_child(node)
	return root
