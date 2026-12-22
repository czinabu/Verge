extends RefCounted
## Checks for the flight rigs' angular models: how they are put together,
## that the wings unfold without passing through the pack, a holstered
## weapon or each other, and that a boot's shell fits the leg it is laid on.
## Called from the test runner.

const RigModel := preload("res://core/visual/rig_model.gd")
const Tiers := preload("res://tests/rig_tier_tests.gd")
## The ways the inside test looks: directions no face lies along, two so
## that a ray grazing an edge never counts.
const LOOKS: Array[Vector3] = [Vector3(0.3095, 0.8686, 0.3894), Vector3(-0.7312, -0.2214, 0.6452)]


static func run(t: Node) -> void:
	print("Flight rig remodel")
	_test_build(t)
	_test_unfold(t)
	_test_shell(t)


## Each piece that moves is one mesh, all in the one paint, copies share
## them, and a higher tier is lit up more.
static func _test_build(t: Node) -> void:
	for family: String in Tiers.FAMILIES:
		var before := 0.0
		for id: String in Tiers.FAMILIES[family]:
			var parts: Array[Node3D] = [RigModel.build_back(id)]
			if family == "boots":
				parts.append(RigModel.build_boot(id, -1.0))
				parts.append(RigModel.build_boot(id, 1.0))
			var lit := 0.0
			var odd := PackedStringArray()
			for part in parts:
				for mesh in _meshes(part):
					var alone := mesh.get_parent().find_children("*", "MeshInstance3D", false, false).size()
					if mesh.mesh.get_surface_count() != 1 or mesh.mesh.surface_get_material(0) != RigModel.paint() \
							or (alone > 1 and mesh.get_parent() != part):
						odd.append(str(part.get_path_to(mesh)))
					if mesh.name != "Folded":
						lit += _lit_area(mesh.mesh)
			t.check(odd.is_empty(), "%s is one mesh a moving piece, in the one paint %s" % [id, odd])
			t.check(lit > before * 1.15, "%s is lit up more than the tier below (%.4f m2 against %.4f)" % [id, lit, before])
			before = lit
			var again := RigModel.build_back(id)
			t.check(_meshes(again)[0].mesh == _meshes(parts[0])[0].mesh, "a second %s shares the first one's meshes" % id)
			again.free()
			for part in parts:
				part.free()


## As the wings open, no piece of one passes through the pack, the shoulder
## plates, the other wing or its own upper arm, or reaches back to where a
## weapon is clamped.
static func _test_unfold(t: Node) -> void:
	for id: String in ["wings_glide", "wings_glide_mk3"]:
		var back := RigModel.build_back(id)
		var mount := back.get_node("MountR") as Node3D
		var solids := {}
		for mesh in _meshes(back):
			if mesh.name != "Folded" and mesh.get_parent().name != "Straps":
				solids[mesh] = mesh.mesh.get_faces()
		var found := {}
		var steps := 24
		for k in steps + 1:
			var amount := maxf(float(k) / steps, 0.002)
			RigModel.set_wing_spread(back, amount)
			var right := back.get_node("WingR")
			var elbow := _in(back, back.get_node("WingR/Panel/Fore") as Node3D).origin
			for mesh: MeshInstance3D in solids:
				if not right.is_ancestor_of(mesh):
					# A shoulder plate shrugs aside in its own plane.
					if mesh.get_parent().name == "DoorR":
						for v: Vector3 in solids[mesh]:
							if (_in(back, mesh) * v).z > mount.position.z + 0.002:
								found["a shoulder plate reaches a clamped weapon"] = amount
					continue
				var at := _in(back, mesh)
				var points := PackedVector3Array()
				for p in _spread_over(solids[mesh]):
					points.append(at * p)
				var piece := str(mesh.get_parent().name)
				for other: MeshInstance3D in solids:
					if other == mesh:
						continue
					var beside: bool = right.is_ancestor_of(other)
					if beside and (str(other.get_parent().name) != "Panel" or piece not in ["Fore", "Tip", "Blade3", "Blade4", "Blade5", "Blade6"]):
						continue
					var into := _in(back, other).affine_inverse()
					var box := other.mesh.get_aabb().grow(-0.0005)
					var hits := 0
					for p in points:
						# The two arms share the elbow joint.
						if beside and p.distance_to(elbow) < 0.055:
							continue
						var local := into * p
						if box.has_point(local) and _inside(local, solids[other]):
							hits += 1
					if hits > 0:
						found["%s in %s" % [piece, back.get_path_to(other)]] = "%.2f open, %d points" % [amount, hits]
		t.check(found.is_empty(), "%s: the wings unfold through nothing %s" % [id, found])
		RigModel.set_wing_spread(back, 0.0)
		var folded := (back.get_node("Folded") as MeshInstance3D).get_aabb()
		var shell := (back.get_node("Body") as MeshInstance3D).get_aabb()
		t.check((back.get_node("Folded") as Node3D).visible and not (back.get_node("WingL") as Node3D).visible
				and shell.grow(0.006).encloses(folded), "%s: folded, both wings are one still mesh inside the pack (%s in %s)" % [id, folded, shell])
		back.free()


## A boot's shell stands off the leg on every side by a few millimetres and
## no more, and stops at the middle between the feet.
static func _test_shell(t: Node) -> void:
	for side: float in [-1.0, 1.0]:
		var boot := RigModel.build_boot("boots_thruster_mk3", side)
		var rings := []
		for up in RigModel.SHELL_UP:
			# A leg deeper than wide, thicker toward the calf.
			var ring := PackedFloat32Array()
			for i in RigModel.FACETS:
				var a := TAU * i / RigModel.FACETS
				ring.append(Vector2(sin(a) * 0.04, cos(a) * 0.055).length() + up * 0.1)
			rings.append(ring)
		var limit := 0.052
		RigModel.fit_shell(boot, side, rings, limit)
		var near := INF
		var far := 0.0
		var past := -INF
		for v in (boot.get_node("Shell") as MeshInstance3D).mesh.get_faces():
			past = maxf(past, -side * v.x)
			var share := clampf((v.y - RigModel.SHELL_UP[0]) / (RigModel.SHELL_UP[-1] - RigModel.SHELL_UP[0]), 0.0, 1.0)
			var gap := -INF
			for i in RigModel.FACETS:
				var a := TAU * i / RigModel.FACETS
				gap = maxf(gap, Vector2(v.x, v.z).dot(Vector2(sin(a), -cos(a))) - RigModel._reach(rings, share, i))
			if -side * v.x < limit - 0.001:
				near = minf(near, gap)
				far = maxf(far, gap)
		t.check(near > 0.0015 and far < 0.0145, "a boot's shell lies close on the leg all round (%.1f to %.1f mm off it)" % [near * 1000.0, far * 1000.0])
		t.check(past <= limit + 0.0001, "and stops short of the other leg (%.3f of %.3f m)" % [past, limit])
		boot.free()


static func _meshes(root: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	return out


static func _in(root: Node3D, node: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	var up: Node = node
	while up != root:
		out = (up as Node3D).transform * out
		up = up.get_parent()
	return out


static func _lit_area(mesh: Mesh) -> float:
	var arrays := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var area := 0.0
	for i in range(0, v.size(), 3):
		if colours[i].a < 0.5:
			area += (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).length() * 0.5
	return area


## Points over a mesh's faces: each one's corner, edges and middle.
static func _spread_over(faces: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		for w: Vector3 in [Vector3(1, 0, 0), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.34, 0.33, 0.33)]:
			out.append(faces[i] * w.x + faces[i + 1] * w.y + faces[i + 2] * w.z)
	return out


## Whether `p` is inside any of the closed pieces `faces` is made of, even
## where they overlap: the faces met going out are more than those going in.
static func _inside(p: Vector3, faces: PackedVector3Array) -> bool:
	for look in LOOKS:
		var depth := 0
		for i in range(0, faces.size(), 3):
			if Geometry3D.ray_intersects_triangle(p, look, faces[i], faces[i + 1], faces[i + 2]) != null:
				depth += 1 if (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).dot(look) > 0.0 else -1
		if depth <= 0:
			return false
	return true
