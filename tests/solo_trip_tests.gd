extends RefCounted
## A solo world goes up over frames under the lane between worlds
## (`Raid.raise`), its map a step a frame and where bots can walk worked out
## on another thread (`NavTiles.bake`). It is the very world the same seed
## starts at once, and yours only once it stands (`Main.start_raid`).
## `-- --groups solo_trip` runs just these.

const StashRules := preload("res://core/account/stash_rules.gd")
const ErrorSpam := preload("res://tests/error_spam_tests.gd")
const SEED := 77


static func run(t: Node) -> void:
	print("A solo world going up under the lane")
	for id: String in ["ashfront", "frostline"]:
		await _check_same_world(t, id)
	await _check_gone_meanwhile(t)
	await _check_trip(t)
	Look.spread_dressing = false


## In real time: with `--fixed-fps` a frame passes in none.
static func _until(t: Node, done: Callable) -> bool:
	var give_up := Time.get_ticks_msec() + 60000
	while not done.call() and Time.get_ticks_msec() < give_up:
		await t.get_tree().process_frame
	return done.call()


## What the maps of a world share for the session, as a dictionary to forget
## things in.
static func _shared(id: String) -> Dictionary:
	return load("res://worlds/%s/map.gd" % id)._shared


static func _check_same_world(t: Node, id: String) -> void:
	var world := Worlds.get_world(id)
	var made: Array[Dictionary] = []
	for spread: bool in [false, true]:
		_shared(id).erase("navmesh")
		Look.spread_dressing = spread
		var raid := world.new_raid()
		t.add_child(raid)
		var stands := [false]
		var up := func() -> void:
			await raid.raise(world, SEED)
			stands[0] = true
		var began := Engine.get_process_frames()
		up.call()
		var held := raid.is_physics_processing()
		if spread:
			t.check(not stands[0] and not held, "%s goes up over frames, and nothing in it ticks" % world.display_name)
			await _until(t, func() -> bool: return stands[0])
			t.check(stands[0] and Engine.get_process_frames() > began + 3 and raid.is_physics_processing(),
					"until it stands (%d frames)" % (Engine.get_process_frames() - began))
		else:
			t.check(stands[0] and held, "%s stands at once anywhere else" % world.display_name)
		raid.start(world, SEED, [], {}, "", 0)
		var census := _census(raid)
		var parked := raid.vehicles.size()
		await _until(t, func() -> bool: return not Look.is_dressing())
		if not raid._parking.is_empty():
			t.check(parked < raid.vehicles.size() if spread else parked == raid.vehicles.size(),
					"and its vehicles are put in %s (%d of %d)" % ["one at a time" if spread else "with everyone else", parked, raid.vehicles.size()])
		census["vehicles"] = raid._parking.map(func(spot: Dictionary) -> String:
			return "%s on %s" % [spot.vehicle.item_id if raid._at_spot(spot) else "nothing", spot.marker.global_position])
		Look.spread_dressing = false
		made.append(census)
		await t._end_raid(raid)
	for what: String in made[0]:
		t.check(made[0][what] == made[1][what], "the same %s either way" % what)
	t.check(not (made[0]["ground to walk on"][1] as Array).is_empty() and int(made[0]["tiles of it"]) > 50
			and (made[0]["people, each where they stood"] as Array).size() > 5, "a whole world of them")


static func _census(raid: Raid) -> Dictionary:
	var region: NavigationRegion3D = raid.map.get("nav_region")
	var mesh := region.navigation_mesh
	var polygons := []
	for i in mesh.get_polygon_count():
		polygons.append(mesh.get_polygon(i))
	var place := func(node: Node3D) -> String: return "%s %s" % [node.name, node.global_position.snappedf(0.001)]
	var under := func(group: String) -> Array:
		return raid.get_tree().get_nodes_in_group(group).filter(raid.is_ancestor_of).map(place)
	return {
		"ground to walk on": [mesh.vertices, polygons],
		"tiles of it": NavTiles.around(region.get_navigation_map(), Vector3.ZERO, Vector3.ZERO, 5000.0).size(),
		"people, each where they stood": under.call("actors"),
		"caches with the same in them": raid._caches.map(func(entry: Dictionary) -> String:
			return "%s %s" % [entry.container.global_position, entry.container.items]),
	}


## Left while it goes up: it stops, and its unfinished ground is not kept for
## the next visit, whose bots would have nowhere to walk.
static func _check_gone_meanwhile(t: Node) -> void:
	var world := Worlds.get_world("ashfront")
	var errors := ErrorSpam.watch()
	for stop: String in ["building", "baking"]:
		_shared("ashfront").erase("navmesh")
		Look.spread_dressing = true
		var raid := world.new_raid()
		t.add_child(raid)
		raid.raise(world, SEED)
		if stop == "baking":
			await _until(t, func() -> bool: return not Look.is_building(raid.map) and Look._off_frame > 0)
		await t.get_tree().process_frame
		var on := raid.going_up
		# As `Main` does it: out of the tree whole, freed a piece at a time.
		var map := raid.map
		t.remove_child(raid)
		raid.remove_child(map)
		raid.free()
		var pieces := map.find_children("*", "", true, false).size()
		await _until(t, func() -> bool: return Look._turns.is_empty() and Look._off_frame == 0)
		var after := map.find_children("*", "", true, false).size()
		map.free()
		t.check(on and pieces == after and not Look.is_dressing() and not _shared("ashfront").has("navmesh"),
				"left while %s it stops there, and nothing half done is kept" % stop)
		Look.spread_dressing = false
	OS.remove_logger(errors)
	t.check(errors.count == 0, "and it goes quietly (errors: %s)" % errors.said())


## The trip itself, from the base: your kit is in your stash and the lane
## over it all until the world stands.
static func _check_trip(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.warm_server = false
	t.add_child(main)
	await t.frames(3)
	Profile.stash.append("rifle_carbine")
	Profile.loadout = StashRules.starter_loadout()
	Profile.loadout["primary"] = "rifle_carbine"
	var had := Profile.stash.count("rifle_carbine")
	# Turned back first, with the world half up.
	main._lane_trip("Travelling...", Worlds.get_world("range"), main.start_raid.bind("range"))
	await _until(t, func() -> bool: return main._raising_world != null)
	var half: Raid = main._raising_world
	t.check(half != null and main.raid == null and main.base == null and main._cover.color.a >= 0.99,
			"a world going up is not yours yet, with the lane over it")
	t.check(Profile.stash.count("rifle_carbine") == had, "and your kit has not left the stash")
	main.start_raid("range")
	t.check(main._raising_world == half, "asked for again it is not put up twice")
	main.go_home()
	t.check(main._raising_world == null, "going home instead lets go of it")
	await _until(t, func() -> bool: return main.base != null and not Look.is_dressing())
	t.check(main.base != null and main.raid == null and not is_instance_valid(half)
			and Profile.stash.count("rifle_carbine") == had, "and you are home with everything you had")
	# And all the way.
	main._lane_trip("Travelling...", Worlds.get_world("range"), main.start_raid.bind("range"))
	var early := [false]
	await _until(t, func() -> bool:
		early[0] = early[0] or (main.raid != null and main.raid.player == null)
		return main.raid != null)
	t.check(main.raid != null and not early[0] and main.raid.player != null and main.controller.actor == main.raid.player
			and not main.hub.visible, "once it stands you are in it")
	t.check(main.raid.player.weapons.any(func(weapon: Weapon) -> bool: return weapon.item_id == "rifle_carbine"),
			"with your kit on you")
	await _until(t, func() -> bool: return not Look.is_dressing())
	main.queue_free()
	await t.frames(3)
	Look.enabled = was
