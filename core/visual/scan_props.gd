class_name ScanProps
extends RefCounted
## CC0 set pieces (Blender-built, `tools/blender/props/build_props.py`,
## shaded from shared CC0 maps in `assets/textures/`): barricade walls,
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


## The scan's mesh as its file has it: whoever draws it puts its maps on
## (`GroundDress.scan_material`) over it. A copy of it with them on would
## read it back from the graphics card and wait for that.
static func mesh(name: String) -> ArrayMesh:
	if not _meshes.has(name):
		var scene: Node = (load(DIR + name + ".glb") as PackedScene).instantiate()
		var found := scene.find_children("*", "MeshInstance3D", true, false)
		_meshes[name] = (found[0] as MeshInstance3D).mesh as ArrayMesh
		scene.free()
	return _meshes[name]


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
		var maps: Material = null
		if has(name):
			mm.mesh = mesh(name)
			maps = GroundDress.scan_material(name, tint, DIR)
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
		node.material_override = maps
		node.visibility_range_end = reach + CELL * 0.7
		root.add_child(node)
	return root
