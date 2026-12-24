extends RefCounted
## The `shop_kit` checks: a fitted shop on Market Row (`worlds/plaza/
## shop_kit.gd`, the Armory first) stays cheap (a room is one mesh, its
## goods one draw a material however many copies), keeps to its shell, is
## solid where it looks it, and leaves the way to its counter and its
## keeper's spot clear. The test runner finds this file by itself.

const KIT := preload("res://worlds/plaza/shop_kit.gd")
const TRIANGLES := 16000


static func run(t: Node) -> void:
	print("Shop kit")
	var fit: KIT.Fit = KIT.fit("armory", Color(1.0, 0.42, 0.32))
	var mesh := fit.mesh()
	t.check(mesh.get_surface_count() == 1 and fit.index.size() / 3 < TRIANGLES,
			"the Armory's room is one mesh (%d triangles)" % (fit.index.size() / 3))
	t.check(fit.strips.size() <= KIT.MAX_STRIPS, "the shader has room for all its strip lights (%d)" % fit.strips.size())
	var box := mesh.get_aabb()
	t.check(box.position.x >= -8.01 and box.end.x <= 8.01 and box.position.z >= -11.0 and box.position.y >= -0.02,
			"it keeps inside its shell %s" % box)
	t.check(fit.goods.keys().all(func(id: String) -> bool: return ItemDB.has_item(id)), "everything on show is a real item")

	var was_on: bool = Look.enabled
	Look.enabled = true
	var map: Node3D = Worlds.social_world().create_map()
	t.add_child(map)
	await t.frames(6)
	var front: Dictionary = {}
	for each: Dictionary in map._fronts:
		if each.id == "armory":
			front = each
	var place := Transform3D(Basis(Vector3.UP, front.yaw), front.at)
	var space := map.get_world_3d().direct_space_state
	# Someone walks from the street to the counter without turning.
	var body := CapsuleShape3D.new()
	body.radius = 0.4
	body.height = 1.8
	var blocked: Array[Vector3] = []
	var spots: Array[Vector3] = []
	for k in 15:
		spots.append(Vector3(0, 1.05, 2.4 - k * 0.5))
	# Round the cases to either wall, and where the keeper stands.
	spots.append_array([Vector3(-6.2, 1.05, -4.0), Vector3(6.2, 1.05, -4.0), Vector3(-1.2, 1.05, -7.5)])
	for spot in spots:
		if _meets(space, body, place * spot):
			blocked.append(spot)
	t.check(blocked.is_empty(), "the way in, round the cases and behind the counter is clear %s" % [blocked])
	var ball := SphereShape3D.new()
	ball.radius = 0.05
	var solid := {"counter": Vector3(0, 0.6, -6.4), "case": Vector3(3.9, 0.6, -3.65), "window": Vector3(5.0, 2.0, 0),
			"shelves": Vector3(7.5, 1.5, -5.4), "bench": Vector3(0, 0.5, -10.4)}
	t.check(solid.values().all(func(at: Vector3) -> bool: return _meets(space, ball, place * at)),
			"its counter, cases, windows, shelves and bench are solid")
	var copies := 0
	var loose := 0
	for id: String in fit.goods:
		var stock := map.get_node_or_null("Stock_%s" % id)
		if stock == null:
			loose += 1
			continue
		for node: MultiMeshInstance3D in stock.find_children("*", "MultiMeshInstance3D", true, false):
			copies += 1
			loose += int(node.multimesh.instance_count != (fit.goods[id] as Array).size() or node.visibility_range_end <= 0.0)
		loose += stock.find_children("Still*", "MeshInstance3D", true, false).size()
	t.check(copies > 0 and copies <= fit.goods.size() * 4 and loose == 0,
			"its stock is drawn a kind at a time, only from the street (%d draws, %d astray)" % [copies, loose])
	map.queue_free()
	Look.enabled = was_on
	await t.frames(2)


static func _meets(space: PhysicsDirectSpaceState3D, shape: Shape3D, at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = Actor.LAYER_WORLD
	return not space.intersect_shape(q, 1).is_empty()
