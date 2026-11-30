extends RefCounted
## Scanned debris (`GroundDress.SCANS`, free Megascans converted by
## `tools/megascans`, kept out of the public repository): a field stays
## under a step whatever it is scaled to, is cut into squares drawn only
## near, and stands in its made pieces where the scans are missing.
## The test runner finds this file by itself.


static func run(t: Node) -> void:
	print("Scanned debris")
	var near := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 3.0), Vector3(5, 0, 5))
	var far := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 3.0), Vector3(5 + GroundDress.DEBRIS_CELL * 2.0, 0, 5))
	var pieces := [["pile", near], ["pile", far], ["chunk", near]]
	var field := GroundDress.debris(pieces, {"chunk": StandardMaterial3D.new()})
	var tallest := 0.0
	var reach_set := true
	var draws := 0
	for node: MultiMeshInstance3D in field.get_children():
		draws += 1
		reach_set = reach_set and node.visibility_range_end > 0.0
		var mesh_tall := node.multimesh.mesh.get_aabb().size.y
		for i in node.multimesh.instance_count:
			tallest = maxf(tallest, mesh_tall * node.multimesh.get_instance_transform(i).basis.get_scale().y)
	t.check(tallest <= GroundDress.DEBRIS_TALL + 0.01,
			"a heap scaled three times over still stands under a step (%.2f m)" % tallest)
	t.check(draws == 3 and reach_set, "pieces far apart are drawn apart, each square only from near")
	field.free()
	for kind: String in GroundDress.SCANS:
		var scans := GroundDress.scans_of(kind)
		var mesh := GroundDress.debris_mesh(kind, 0)
		var heavy := 0
		for v in maxi(scans.size(), 1):
			var m := GroundDress.debris_mesh(kind, v)
			heavy = maxi(heavy, m.get_faces().size() / 3)
		var budget := 1700 if kind in ["pile", "spill"] else 450
		t.check(mesh != null and mesh.get_aabb().size.y <= 0.46 and heavy <= budget,
				"%s: %d scans there, none taller than 0.45 of its size or heavier than %d triangles (%d)" % [kind, scans.size(), budget, heavy])
		for name: String in scans:
			for map: String in ["_Color.jpg", "_NormalGL.jpg", "_Rough.jpg"]:
				t.check(ResourceLoader.exists(GroundDress.DEBRIS_DIR + name + map), "%s has its %s" % [name, map])
