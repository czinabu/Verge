extends RefCounted
## The `shop_kit` checks: every fitted shop on Market Row (`worlds/plaza/
## shop_kit.gd`, `worlds/plaza/shops/`) stays cheap (a room is one mesh, its
## goods one draw a material however many copies, light copies of them from
## across the street), keeps to its shell, is solid where it looks it, and
## leaves the way to its counter and its keeper's spot clear. The test runner
## finds this file by itself.

const KIT := preload("res://worlds/plaza/shop_kit.gd")
const TRIANGLES := 34000
## What must be solid in each shop, in its own space.
const SOLID := {
	"armory": {"counter": Vector3(0, 0.6, -6.4), "case": Vector3(3.9, 0.6, -3.65), "window": Vector3(5.0, 2.0, 0),
			"shelves": Vector3(7.5, 1.5, -5.4), "bench": Vector3(0, 0.5, -10.4)},
	"outfitter": {"counter": Vector3(0, 0.6, -6.4), "dummy": Vector3(3.9, 1.2, -3.1), "window": Vector3(5.0, 2.0, 0),
			"helmets": Vector3(-7.4, 1.5, -5.6), "medicine": Vector3(7.5, 1.5, -7.3), "stage": Vector3(0, 0.4, -10.2)},
	"garage": {"counter": Vector3(4.4, 0.6, -7.6), "pier": Vector3(7.0, 2.0, 0), "bike": Vector3(-3.6, 0.6, -3.3),
			"lift": Vector3(-3.6, 1.0, -7.7), "engine": Vector3(4.3, 0.9, -3.5), "parts": Vector3(4.4, 1.5, -10.5)},
	"furnisher": {"counter": Vector3(0, 0.6, -6.4), "sofa": Vector3(-5.0, 0.3, -2.6), "window": Vector3(5.0, 2.0, 0),
			"bed": Vector3(4.9, 0.4, -2.0), "table": Vector3(-5.0, 0.6, -6.3), "shelves": Vector3(7.5, 1.5, -7.0)},
	"tailor": {"counter": Vector3(0, 0.6, -6.4), "dummy": Vector3(3.55, 1.2, -1.15), "window": Vector3(5.0, 2.0, 0),
			"mirrors": Vector3(-7.4, 1.5, -5.2), "coats": Vector3(7.4, 1.5, -5.0), "cloth": Vector3(0, 1.5, -10.4)},
}


static func run(t: Node) -> void:
	print("Shop kit")
	t.check(KIT.FITTED.size() == SOLID.size() and KIT.FITTED.all(func(id: String) -> bool: return SOLID.has(id)),
			"every fitted shop is checked here")
	var fits := {}
	for id: String in KIT.FITTED:
		var fit: KIT.Fit = KIT.fit(id, Color(1.0, 0.42, 0.32))
		fits[id] = fit
		var mesh := fit.mesh()
		t.check(mesh.get_surface_count() == 1 and fit.index.size() / 3 < TRIANGLES,
				"%s: the room is one mesh (%d triangles)" % [id, fit.index.size() / 3])
		t.check(fit.strips.size() <= KIT.MAX_STRIPS, "%s: the shader has room for its strip lights (%d)" % [id, fit.strips.size()])
		var box := mesh.get_aabb()
		t.check(box.position.x >= -8.01 and box.end.x <= 8.01 and box.position.z >= -11.0 and box.position.y >= -0.02,
				"%s: it keeps inside its shell %s" % [id, box])
		var shown: Array = fit.goods.keys()
		for ride: Array in fit.rides:
			shown.append(ride[0])
		for form: Array in fit.forms:
			for key: String in ["frame", "helmet", "pack", "rig"]:
				if form[0].has(key):
					shown.append(form[0][key])
		t.check(shown.all(func(item: String) -> bool: return ItemDB.has_item(item)), "%s: everything on show is a real item" % id)

	var was_on: bool = Look.enabled
	Look.enabled = true
	var map: Node3D = Worlds.social_world().create_map()
	t.add_child(map)
	await t.frames(6)
	for id: String in KIT.FITTED:
		_check_shop(t, map, id, fits[id])
	map.queue_free()
	await _check_spread(t)
	Look.enabled = was_on
	await t.frames(2)


## Dummies dressed while a place is built under the lane are worked out side
## by side on other threads, and what is made of them takes turns: one piece a
## frame where a frame has no room for more. So they do when the spreading
## ends before they are done.
static func _check_spread(t: Node) -> void:
	var slice := Look.dress_slice_ms
	Look.dress_slice_ms = 0.0
	Look.spread_dressing = true
	var shown: Array[Node3D] = []
	for k in 3:
		var display := Node3D.new()
		display.set_meta("display_item", "form")
		display.set_meta("form", {"look": {"build": "m", "body": "Field", "legs": "Field", "feet": "Field"}})
		display.set_meta("still", 45.0)
		display.set_meta("still_near", 13.0)
		var model := Node3D.new()
		model.name = "Model"
		display.add_child(model)
		t.add_child(display)
		shown.append(display)
	await t.frames(1)
	Look.spread_dressing = false
	var most := 0
	var before := 0
	# One goes while it waits: nothing may trip over it.
	shown[1].queue_free()
	# Worked out on another thread, so by the clock: a run without real-time
	# waits (`--fixed-fps`) goes through hundreds of frames meanwhile.
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until:
		await t.get_tree().process_frame
		var done := int(shown[0].has_node("Model/StillFar")) + int(shown[2].has_node("Model/StillFar"))
		most = maxi(most, done - before)
		before = done
		if done == 2:
			break
	Look.dress_slice_ms = slice
	t.check(before == 2 and most == 1, "dummies are finished in turn, none left out (%d done, %d in one frame)" % [before, most])
	for display: Variant in shown:
		if is_instance_valid(display):
			display.queue_free()


static func _check_shop(t: Node, map: Node3D, id: String, fit: KIT.Fit) -> void:
	var front: Dictionary = {}
	for each: Dictionary in map._fronts:
		if each.id == id:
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
	# Round what stands on the floor to either wall, and where the keeper
	# stands; the Garage's counter is off to one side.
	if id == "garage":
		spots.append_array([Vector3(1.6, 1.05, -5.6), Vector3(4.4, 1.05, -6.2), Vector3(3.2, 1.05, -8.7)])
	else:
		spots.append_array([Vector3(-6.2, 1.05, -4.0), Vector3(6.2, 1.05, -4.0), Vector3(-1.2, 1.05, -7.5)])
	for spot in spots:
		if _meets(space, body, place * spot):
			blocked.append(spot)
	t.check(blocked.is_empty(), "%s: the way in, round the floor and behind the counter is clear %s" % [id, blocked])
	var ball := SphereShape3D.new()
	ball.radius = 0.05
	var hollow: Array[String] = []
	for thing: String in SOLID[id]:
		if not _meets(space, ball, place * (SOLID[id][thing] as Vector3)):
			hollow.append(thing)
	t.check(hollow.is_empty(), "%s: what looks solid is %s" % [id, hollow])

	var draws := 0
	var loose: Array[String] = []
	var full := 0
	var far := 0
	var stocks := {}
	for item: String in fit.goods:
		stocks["Stock_%s" % item] = (fit.goods[item] as Array).size()
	for piece: String in fit.pieces:
		stocks["Piece_%s_%s" % [id, piece]] = (fit.pieces[piece] as Array).size()
	for k in fit.forms.size():
		stocks["Form_%s_%d" % [id, k]] = 1
	for called: String in stocks:
		var stock := map.get_node_or_null(called)
		if stock == null:
			loose.append(called)
			continue
		var near := {}
		var from := {}
		var own := 0
		for node: GeometryInstance3D in stock.find_children("*", "GeometryInstance3D", true, false):
			var mesh: Mesh = null
			if node is MultiMeshInstance3D:
				mesh = node.multimesh.mesh
				if node.multimesh.instance_count != stocks[called]:
					loose.append(called)
			elif node is MeshInstance3D:
				mesh = node.mesh
				if mesh != null and stocks[called] != 1:
					loose.append(called)
			if mesh == null or not node.visible:
				continue
			draws += int(node.visibility_range_begin <= 0.0)
			if node.visibility_range_end <= 0.0:
				loose.append(called)
			if node.visibility_range_begin > 0.0:
				from[node.visibility_range_begin] = true
				far += _triangles(mesh)
			else:
				near[node.visibility_range_end] = true
				own += _triangles(mesh)
		full += own if not from.is_empty() else 0
		# The full ones stop just where the light copy starts; what is light
		# already has none.
		if from.is_empty() and own < Look.FAR_STILL_LEAST:
			continue
		if from.size() != 1 or near.keys() != from.keys():
			loose.append(called)
	t.check(loose.is_empty(), "%s: its stock is drawn a kind at a time, light from across the street %s" % [id, loose])
	t.check(stocks.is_empty() or (draws <= stocks.size() * 12 and far * 3 <= full),
			"%s: %d kinds in %d draws, those with a light copy %d triangles close by and %d far off" % [id, stocks.size(), draws, full, far])


static func _triangles(mesh: Mesh) -> int:
	return mesh.get_faces().size() / 3


static func _meets(space: PhysicsDirectSpaceState3D, shape: Shape3D, at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, at)
	q.collision_mask = Actor.LAYER_WORLD
	return not space.intersect_shape(q, 1).is_empty()
