extends RefCounted
## The `world_finish` checks: the launch worlds' finishing dressing (Caleb's
## playtest found Ashfront's ground one flat brown, Frostline a sunny ski
## slope with polished cliffs, the Concourse's planters glowing sticks).
## Ground marks drape over the ground and stay flat, debris never stands
## taller than a step, Frostline's day is overcast and its rock matte, and
## the Concourse's planters grow leaves.
## The test runner finds this file by itself.

const PlazaDress := preload("res://worlds/plaza/plaza_dress.gd")


static func run(t: Node) -> void:
	print("World finish")
	_marks(t)
	_debris(t)
	_frostline(t)
	_plaza(t)


static func _marks(t: Node) -> void:
	var hill := func(x: float, z: float) -> float: return 0.05 * x + sin(z * 0.2)
	var node := GroundDress.marks([
		{"at": Vector2(0, 0), "radius": 6.0, "color": Color(0.1, 0.1, 0.1), "kind": GroundDress.BURNT},
		{"at": Vector2(20, 5), "radius": 4.0, "color": Color(0.5, 0.5, 0.5), "stretch": Vector2(2.0, 1.0), "turn": 0.4, "lift": 0.05},
	], hill)
	var mesh := node.mesh as ArrayMesh
	t.check(mesh != null and mesh.get_surface_count() == 1, "every mark on a map is one mesh, one draw")
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var worst := 0.0
	var lowest := INF
	for v in verts:
		var above: float = v.y - float(hill.call(v.x, v.z))
		worst = maxf(worst, above)
		lowest = minf(lowest, above)
	t.check(lowest > 0.0 and worst <= GroundDress.MARK_LIFT + 0.001,
			"a mark lies on the ground it covers, just over it (%.3f to %.3f m)" % [lowest, worst])
	var normals: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var up := true
	for n in normals:
		up = up and n.y > 0.5
	t.check(up and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and node.has_meta("walk_through"),
			"it faces up with the ground, casts no shadow and blocks nobody")
	node.free()


static func _debris(t: Node) -> void:
	var pieces := []
	for kind: String in ["chunk", "slab", "plate", "rod", "brick"]:
		pieces.append([kind, Transform3D(Basis.IDENTITY.scaled(Vector3(0.8, 0.8, 0.8)), Vector3.ZERO)])
	var looks := {"chunk": StandardMaterial3D.new()}
	var field := GroundDress.debris(pieces, looks)
	t.check(field.get_child_count() == 5 and field.has_meta("walk_through"), "debris is one MultiMesh a kind, walked over")
	var tallest := 0.0
	for kind: String in ["chunk", "slab", "plate", "rod", "brick"]:
		tallest = maxf(tallest, GroundDress.debris_mesh(kind).get_aabb().size.y)
	t.check(tallest <= 0.46, "a piece is at most 0.45 of its size tall (%.2f), so scaled to the step limit it never blocks" % tallest)
	field.free()


static func _frostline(t: Node) -> void:
	var glacier := PlanetTypes.get_type("glacier")
	t.check(float(glacier.sky["cloud_cover"]) >= 0.6 and float(glacier.calm["sun_energy"]) <= 1.2,
			"Frostline's everyday sky is overcast, its sun pale")
	t.check(float(glacier.ground["rock_rough"]) >= 0.9, "its rock is matte, not polished")
	t.check(float(glacier.ground.get("slope_noise", 0.0)) > 0.2,
			"its snow meets the rock along a ragged line, not the ground grid's teeth")
	t.check(float(glacier.storm["fog_depth_end"]) <= 60.0, "and the whiteout is as thick as it was")


static func _plaza(t: Node) -> void:
	var mesh := PlazaDress.clump_mesh()
	var box := mesh.get_aabb()
	t.check(box.size.y > 0.8 and box.size.x > 1.2 and box.position.y >= -0.01,
			"a planter grows a clump of leaves from its soil (%.1f m tall, %.1f m across)" % [box.size.y, box.size.x])
	var planters := [[Vector3.ZERO, 0.0, Color.CYAN], [Vector3(5, 0, 0), 1.0, Color.MAGENTA]]
	var green := PlazaDress.greenery(planters)
	t.check(green.multimesh.instance_count == 2, "every planter's greenery is one MultiMesh")
	green.free()
