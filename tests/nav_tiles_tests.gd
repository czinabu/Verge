extends RefCounted
## A world's baked navmesh is cut into tiles (`NavTiles`), and a bot's path
## searches only the tiles round its two ends (`BotBrain._find_path`): the
## paths end where a search of the whole map ends them, and the nearest
## walkable point is the one the whole map gives (`docs/systems/bots.md`).


static func run(t: Node) -> void:
	print("Navigation tiles: paths and lookups searched near their ends only")
	var raid: Raid = await t._new_raid(17, false)
	var map := raid.get_world_3d().navigation_map
	t.check(NavTiles.has_tiles(map), "Ashfront's baked navmesh is cut into tiles")
	var baked: Array = raid.map.find_children("*", "NavigationRegion3D", true, false).filter(
			func(n: Node) -> bool: return not n.has_meta("nav_tile"))
	var tiles: Array = raid.map.find_children("NavTile_*", "NavigationRegion3D", true, false)
	t.check(not baked.is_empty() and not (baked[0] as NavigationRegion3D).enabled and tiles.size() > 20,
			"the baked region is switched off and its tiles stand in (%d tiles)" % tiles.size())
	# The tiles reach the navigation server a few ticks after they are made:
	# on threads of its own, so what counts is time, not frames.
	var give_up := Time.get_ticks_msec() + 30000
	while not NavTiles.landed(map) and Time.get_ticks_msec() < give_up:
		await t.frames(1)
	t.check(NavTiles.landed(map), "every tile reaches the navigation server")
	await t.frames(10)
	# On a slow runner the map's first sync can still be pending: wait until
	# the server answers a path query at all (it was 0 of 60 on a busy CI job).
	var probe := NavigationPathQueryParameters3D.new()
	probe.map = map
	var probe_result := NavigationPathQueryResult3D.new()
	for i in 1200:
		var pa := NavigationServer3D.map_get_random_point(map, 1, false)
		probe.start_position = pa
		probe.target_position = pa + Vector3(6, 0, 0)
		probe.included_regions = []
		NavigationServer3D.query_path(probe, probe_result)
		var whole_ok := not probe_result.path.is_empty()
		probe.included_regions = NavTiles.around(map, pa, probe.target_position, BotBrain.PATH_MARGIN)
		NavigationServer3D.query_path(probe, probe_result)
		if whole_ok and not probe_result.path.is_empty():
			break
		# --fixed-fps frames run faster than the navigation server's own
		# thread, so give it real time too.
		OS.delay_msec(5)
		await t.frames(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var query := NavigationPathQueryParameters3D.new()
	query.map = map
	var result := NavigationPathQueryResult3D.new()
	var same := 0
	var tries := 60
	for i in tries:
		var a := NavigationServer3D.map_get_random_point(map, 1, false)
		var b := NavigationServer3D.map_get_random_point(map, 1, false)
		b = a + (b - a).limit_length(rng.randf_range(10.0, 80.0))
		query.start_position = a
		query.target_position = b
		query.included_regions = []
		NavigationServer3D.query_path(query, result)
		var whole := result.path
		query.included_regions = NavTiles.around(map, a, b, BotBrain.PATH_MARGIN)
		query.path_search_max_polygons = 0
		NavigationServer3D.query_path(query, result)
		query.path_search_max_polygons = 4096
		var near := result.path
		if whole.is_empty() == near.is_empty() and (whole.is_empty() or whole[whole.size() - 1].distance_to(near[near.size() - 1]) < 0.5):
			same += 1
	t.check(same >= tries - 2, "paths searched near their ends end where whole-map paths end (%d of %d)" % [same, tries])
	var close := 0
	for i in tries:
		var p := NavigationServer3D.map_get_random_point(map, 1, false) + Vector3(rng.randf_range(-3, 3), rng.randf_range(-1, 2), rng.randf_range(-3, 3))
		if NavTiles.closest_point(map, p).distance_to(NavigationServer3D.map_get_closest_point(map, p)) < 0.3:
			close += 1
	t.check(close >= tries - 2, "the nearest walkable point from the tiles round it is the whole map's (%d of %d)" % [close, tries])
	# A bot's own search: a reachable goal is reached, and the path is whole.
	var bot: Actor = raid.bots[0]
	var brain: BotBrain = bot.get_node("Brain")
	var goal := NavigationServer3D.map_get_closest_point(map, bot.global_position + Vector3(12, 0, 9))
	brain._find_path(goal, BotBrain.PATH_MARGIN)
	t.check(not brain._path.is_empty() and brain._path[brain._path.size() - 1].distance_to(goal) < 1.0 and not brain._path_partial,
			"a bot's path to a goal near it reaches the goal")
	# Switched off, a map is left whole and a bot searches all of it.
	NavTiles.enabled = false
	var region := NavigationRegion3D.new()
	raid.add_child(region)
	NavTiles.split(region)
	t.check(region.get_child_count() == 0, "with tiles off a region is left whole")
	NavTiles.enabled = true
	region.queue_free()
	await t._end_raid(raid)
	t.check(not NavTiles.has_tiles(map), "a freed map's tiles are forgotten")
