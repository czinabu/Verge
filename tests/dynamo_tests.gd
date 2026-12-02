extends RefCounted
## Dynamo, Meridian's Circuit track for the cars (DESIGN.md section 9,
## `worlds/meridian/dynamo.gd`): a 20 m road clear of the other two, its
## pits of Kestrels and Bastions, its desks at race control, a lap in a car
## judged on its own gates and board, and its lamps and signs placed the
## same on every machine, solid and off every road. `-- --groups dynamo`.

const DynamoScript := preload("res://worlds/meridian/dynamo.gd")


static func run(t: Node) -> void:
	print("Meridian: Dynamo, the cars' circuit")
	var was_ambient := Race.ambient_races
	Race.ambient_races = false
	var world := Worlds.get_world("meridian")
	var race: Race = world.new_raid()
	t.add_child(race)
	race.start(world, 23, [Loadout.BARE] as Array[String])
	await t.frames(5)
	var dyn: RaceTrack = race.track_by_id("dynamo")
	t.check(dyn != null and dyn.width >= 20.0 and dyn.gates.size() == 4 and dyn.laps == 3 and dyn.race_class == "circuit",
			"Meridian lays out Dynamo: 20 m wide, the line and three checkpoints, three laps")
	if dyn == null:
		race.queue_free()
		Race.ambient_races = was_ambient
		return
	t.check(dyn.length() > 1000.0 and dyn.length() < 1600.0, "Dynamo runs %.0f m a lap" % dyn.length())
	t.check(world.feed_tracks().any(func(rt: RaceTrack) -> bool: return rt.id == "dynamo"),
			"the War Room's track cam shows it too")
	# Clear of the other roads, edge to edge.
	var gap := INF
	for other in race.circuits:
		if other == dyn:
			continue
		for i in range(0, dyn.points.size(), 2):
			var p := dyn.points[i]
			gap = minf(gap, other.offset(p, other.locate(p)) - other.width * 0.5 - dyn.width * 0.5)
	t.check(gap > 8.0, "its road keeps %.0f m clear of Coilrun's and Skyhook's" % gap)
	# Bays: four of each car, and nothing else races here.
	var bays: Array = race.vehicles.filter(func(v: Node3D) -> bool:
		return v.get("rider") == null and race.track_near(v.global_position) == dyn)
	t.check(bays.filter(func(v: Node3D) -> bool: return v.get("item_id") == "car_kestrel").size() == 4
			and bays.filter(func(v: Node3D) -> bool: return v.get("item_id") == "car_bastion").size() == 4
			and race.call("_class_machines", dyn) == ["car_bastion", "car_kestrel"],
			"Dynamo's pits hold four Kestrels and four Bastions, and only cars race it")
	var desks := {}
	var benches := {}
	for node: Node in race.map.find_children("*", "", true, false):
		if node.is_in_group("race_desk") and node.get_meta("track") == "dynamo":
			desks[node.get_meta("machine")] = node
		if node.is_in_group("race_tune") and node.get_meta("track") == "dynamo":
			benches[node.get_meta("machine")] = node
	t.check(desks.has("car_kestrel") and desks.has("car_bastion") and desks.has("")
			and str((desks["car_kestrel"] as Node).get_node("Status").text).contains("KESTREL"),
			"race control has a desk for each car and one to watch Dynamo from")
	t.check(benches.has("car_kestrel") and benches.has("car_bastion"), "and its pits a tuning bench for each car")
	# A lap in a Kestrel from its bays, on its own grid, gates and board.
	var me := race.player
	var car: Node3D = null
	for v: Node3D in bays:
		if v.get("item_id") == "car_kestrel":
			car = v
			break
	me.global_position = car.global_position + Vector3(3.0, 0.2, 0.0)
	await t.frames(2)
	car.call("mount", me)
	await t.frames(2)
	var view := race.view_run()
	t.check(view.get("track") == "dynamo" and view.get("gates") == 4, "a car from Dynamo's bays races Dynamo")
	t.check(car.global_position.distance_to(dyn.gates[0].at) < 40.0, "on Dynamo's own grid")
	var laps := []
	race.lap_finished.connect(func(_a: Actor, time: float, counted: bool) -> void: laps.append([time, counted]))
	var hint := -1
	for k in 120 * Engine.physics_ticks_per_second:
		hint = dyn.locate(car.global_position, hint)
		var drive := RaceDriver.steer(car, dyn, hint, RaceDriver.PACE_BEST, 0.0, false)
		me.cmd.move = drive
		me.cmd.sprint = true
		await t.frames(1)
		if not laps.is_empty():
			break
	me.cmd.move = Vector2.ZERO
	me.cmd.sprint = false
	t.check(laps.size() == 1 and laps[0][1] and float(laps[0][0]) < 60.0,
			"a clean lap of Dynamo in a Kestrel counts (%s)" % (Race.format_time(laps[0][0]) if not laps.is_empty() else "none"))
	t.check(race.board_for("dynamo").size() == 1 and race.board_for("coilrun").is_empty()
			and race.board_for("skyhook").is_empty(), "and goes on Dynamo's board alone")
	race.queue_free()
	await t.frames(2)
	Race.ambient_races = was_ambient
	await _check_street(t)


## Its road lamps and signs: the same on every machine, solid, and off
## every road.
static func _check_street(t: Node) -> void:
	var world: WorldDef = Worlds.get_world("meridian")
	var map: Node3D = world.create_map()
	t.add_child(map)
	var again: Node3D = world.create_map()
	t.add_child(again)
	var dynamo: RefCounted = map.get("_dynamo")
	var lamps: Array = dynamo.call("lamp_spots")
	var signs: Array = dynamo.call("sign_spots")
	t.check(lamps.size() >= 12, "Dynamo is lined with road lamps (%d)" % lamps.size())
	t.check(signs.size() >= 10, "and lit signs and boards stand back from it (%d)" % signs.size())
	var twin: RefCounted = again.get("_dynamo")
	t.check(lamps == twin.call("lamp_spots") and str(signs) == str(twin.call("sign_spots")),
			"every machine stands them in the same places")
	var clear := true
	var where := Vector3.ZERO
	for rt: RaceTrack in map.call("race_tracks"):
		for spot: Transform3D in lamps:
			if rt.offset(spot.origin, rt.locate(spot.origin)) < rt.width * 0.5 + 1.0:
				clear = false
				where = spot.origin
		for sign: Dictionary in signs:
			var basis := Basis(Vector3.UP, float(sign.yaw))
			for x: float in sign.posts:
				var foot: Vector3 = (sign.at as Vector3) + basis * Vector3(x, 0, 0.3)
				if rt.offset(foot, rt.locate(foot)) < rt.width * 0.5 + 3.0:
					clear = false
					where = foot
	t.check(clear, "no lamp or sign post stands on any road (one at %s)" % where.round())
	await t.frames(3)
	var space := map.get_world_3d().direct_space_state
	var solid := true
	for spot: Transform3D in lamps:
		var query := PhysicsPointQueryParameters3D.new()
		query.position = spot.origin + spot.basis * Vector3(0, 2.0, -0.087 * 10.0)
		query.collision_mask = Actor.LAYER_WORLD
		solid = solid and not space.intersect_point(query, 1).is_empty()
	t.check(solid, "every road lamp's pole is solid")
	var floods: Array = dynamo.call("flood_spots")
	var flood_clear := true
	for rt: RaceTrack in map.call("race_tracks"):
		for mast: Transform3D in floods:
			flood_clear = flood_clear and rt.offset(mast.origin, rt.locate(mast.origin)) > rt.width * 0.5 + 8.0
	var lit := true
	for mast: Transform3D in floods:
		var aim: Vector3 = mast.origin - mast.basis.z * (dyn_width(map) * 0.5 + 14.0)
		lit = lit and (map.call("race_tracks")[2] as RaceTrack).offset(aim, (map.call("race_tracks")[2] as RaceTrack).locate(aim)) < 4.0
	t.check(floods.size() >= 8 and flood_clear and lit,
			"%d floodlight masts stand back from every road, each aimed at Dynamo's" % floods.size())
	var mast_solid := true
	for mast: Transform3D in floods:
		var query := PhysicsPointQueryParameters3D.new()
		query.position = mast.origin + Vector3(0, 5.0, 0)
		query.collision_mask = Actor.LAYER_WORLD
		mast_solid = mast_solid and not space.intersect_point(query, 1).is_empty()
	t.check(mast_solid, "and every mast is solid, on the server too")
	map.queue_free()
	again.queue_free()
	await t.frames(2)


static func dyn_width(map: Node3D) -> float:
	return (map.call("race_tracks")[2] as RaceTrack).width
