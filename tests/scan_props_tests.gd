extends RefCounted
## CC0 set pieces (`ScanProps`, Blender-built meshes in `assets/props/scans/`
## sharing `assets/textures/` PBR maps): drawn one MultiMesh a piece only
## within reach, plain boxes of the size given where a piece is missing, and
## every piece Ashfront stands about the field there with its material.
## The test runner finds this file by itself.

const AshfrontMap := preload("res://worlds/ashfront/map.gd")


static func run(t: Node) -> void:
	print("Scanned set pieces")
	var at := Transform3D(Basis.IDENTITY, Vector3(3, 0, 3))
	var placed := [["barrel_a", at], ["barrel_a", at.translated(Vector3(4, 0, 0))], ["no_such_scan", at],
			["barrel_a", at.translated(Vector3(ScanProps.CELL * 2.0, 0, 0))]]
	var drawn := ScanProps.draw(placed, Color.WHITE, 120.0, {"no_such_scan": Vector3(1, 2, 1)})
	var count := 0
	var reach := true
	var stand_in := false
	for node: MultiMeshInstance3D in drawn.get_children():
		count += node.multimesh.instance_count
		reach = reach and node.visibility_range_end > 120.0
		if node.multimesh.mesh is BoxMesh:
			stand_in = (node.multimesh.mesh as BoxMesh).size == Vector3(1, 2, 1)
	t.check(drawn.get_child_count() == 3 and count == 4 and reach and stand_in,
			"one draw a scan and square, each only from near, a missing scan a plain box its size")
	drawn.free()
	for name: String in AshfrontMap.SCRAP:
		if not ScanProps.has(name):
			continue
		var mesh := ScanProps.mesh(name)
		var size: Vector3 = AshfrontMap.SCRAP[name]
		var box := mesh.get_aabb()
		t.check(box.size.distance_to(size) < 0.2 and mesh.get_faces().size() / 3 <= 4000,
				"%s stands its scanned size %s (%s), its collision cut to it" % [name, size, box.size])
		var mat := GroundDress.scan_material(name, Color.WHITE, ScanProps.DIR)
		t.check(mat != null and mat.albedo_texture != null, "%s has its CC0 PBR texture material" % name)
