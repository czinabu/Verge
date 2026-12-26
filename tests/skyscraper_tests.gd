extends RefCounted
## The Concourse's believable towers (`worlds/plaza/skyscraper.gd`): the size
## asked for, light enough to stand a ring of them, and no face turned inside
## out (it would be a hole you see through).

const SKYSCRAPER := preload("res://worlds/plaza/skyscraper.gd")


static func run(t: Node) -> void:
	print("Skyscrapers")
	for i in SKYSCRAPER.DESIGNS.size():
		var look: Dictionary = SKYSCRAPER.DESIGNS[i]
		var started := Time.get_ticks_usec()
		var tower := MeshArrays.mesh_of(SKYSCRAPER.new().build(look))
		var took := (Time.get_ticks_usec() - started) / 1000.0
		var far := MeshArrays.mesh_of(SKYSCRAPER.new().build(look, true))
		t.check(_tris(tower) < 12000 and _tris(far) < 5000 and tower.get_surface_count() == 1,
				"design %d is one draw of few triangles (%d, far off %d, built in %.0f ms)" % [i, _tris(tower), _tris(far), took])
		var box := tower.get_aabb()
		var size: Vector2 = look.size
		t.check(box.size.x < size.x + 5.0 and box.size.z < size.y + 5.0 and box.position.y < -900.0 and box.end.y > 10.0,
				"it keeps to its plot, from under the canyon floor to its crown (%s)" % box)
		t.check(_inside_out(tower) + _inside_out(far) == 0, "none of its faces is inside out")
	var rail := MeshArrays.mesh_of(SKYSCRAPER.new().rail(300.0, 46.0, -420.0))
	t.check(_tris(rail) < 4000 and _inside_out(rail) == 0, "the monorail is one light, whole mesh (%d)" % _tris(rail))
	var bridge := MeshArrays.mesh_of(SKYSCRAPER.new().bridge(200.0))
	t.check(_tris(bridge) < 4000 and _inside_out(bridge) == 0,
			"a skyway 200 m long is as light and as whole (%d)" % _tris(bridge))


static func _tris(mesh: ArrayMesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


## Triangles wound against the way their normal says they face.
static func _inside_out(mesh: ArrayMesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var wrong := 0
	for i in range(0, points.size(), 3):
		# Godot's front faces are wound clockwise.
		var face := (points[i + 2] - points[i]).cross(points[i + 1] - points[i])
		if face.length() > 0.0001 and face.dot(normals[i]) <= 0.0:
			wrong += 1
	return wrong
