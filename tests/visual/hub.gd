extends RefCounted
## `--hub-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --arena-only` shoots just the arena.
## `-- <output_dir> --hub-only` walks round the Concourse from fixed spots
## and prints what a frame of it costs to draw.


## The Concourse from the spots people stand: arriving, facing the stages, at the gates, down
## Market Row, in the civic square and the residences, from a rim lookout,
## and from high above. Prints the draw calls
## and objects of each view, the frame cost that grows with the map.
static func shoot(vc: Node, out_dir: String, _args: PackedStringArray) -> void:
	var plaza := Worlds.social_world()
	var raid := Raid.new()
	vc.add_child(raid)
	raid.start(plaza, 5)
	var map: Node3D = raid.map
	var camera := Camera3D.new()
	camera.far = maxf(1500.0, float(map.get_meta("view_far", 1500.0)))
	camera.fov = 75.0
	vc.add_child(camera)
	camera.make_current()
	# The normal Raid harness omits PlazaView. Opt into the game's actual
	# locals for a populated comparison without changing the empty baseline.
	var locals: Node
	if OS.get_environment("HUB_LOCALS") == "1":
		locals = preload("res://core/social/plaza_locals.gd").new()
		locals.setup(raid)
		vc.add_child(locals)
	var arrival: Vector3 = map.get("ARRIVAL") if map.get("ARRIVAL") != null else Vector3.ZERO
	var views := [
		["arrival", arrival + Vector3(0, 1.7, 6), Vector3(0, 12, -10)],
		["plaza", Vector3(9, 1.7, 22), Vector3(-2, 2.5, -8)],
		["stages", Vector3(0, 1.8, 8), Vector3(0, 3.5, 40)],
		["gates", Vector3(0, 2.2, -150), Vector3(0, 6, -190)],
		["market", Vector3(0, 1.8, 64), Vector3(0, 3, 140)],
		["market_walk", Vector3(2.5, 1.7, 73), Vector3(-2, 1.8, 89)],
		["promenade", Vector3(-4, 1.7, 34), Vector3(0, 5, 0)],
		["civic", Vector3(108, 2.0, 4), Vector3(160, 4, 0)],
		["contracts", Vector3(136, 1.7, 26), Vector3(136, 4.6, 38)],
		["contracts_far", Vector3(128, 1.7, 16), Vector3(136, 4.6, 38)],
		["residences", Vector3(-108, 2.0, -4), Vector3(-160, 4, 0)],
		["lookout", Vector3(161, 1.7, -161), Vector3(0, 8, 0)],
		["skyline", Vector3(0, 1.7, 40), Vector3(-40, 60, -200)],
		["look_up", Vector3(60, 1.7, -60), Vector3(300, 380, -500)],
		["rail", Vector3(-200, 1.7, 120), Vector3(-420, -120, 260)],
		["monorail", Vector3(150, 1.7, 150), Vector3(260, 60, 250)],
		["tower_foot", Vector3(37, 1.7, -93), Vector3(46, 9, -111)],
		["overview", Vector3(260, 220, 260), Vector3(0, 0, 0)],
		# The district buildings up close (Blender's, `building_models`).
		["clan_hall", Vector3(158, 1.7, -10), Vector3(185, 7, 0)],
		["quarters", Vector3(-158, 1.7, 10), Vector3(-185, 7, 0)],
		["apartments", Vector3(-118, 1.7, -4), Vector3(-150, 22, -24)],
		["arena_gate", Vector3(98, 1.7, 116), Vector3(126, 5, 126)],
		["stadium", Vector3(95, 25, 150), Vector3(138, 10, 138)],
		["transit", Vector3(10, 1.7, 182), Vector3(0, 5, 210)],
		["terminal", Vector3(-30, 20, 170), Vector3(0, 9, 215)],
		["home_lift", Vector3(-5, 1.7, -5), Vector3(-16, 2.0, -16)],
		["spire", Vector3(34, 1.7, 26), Vector3(0, 120, 0)],
		["spire_foot", Vector3(16, 1.7, 12), Vector3(0, 8, 0)],
		["spire_crown", Vector3(50, 230, 70), Vector3(0, 262, 0)],
		["flight_club", Vector3(-150, 1.7, 16), Vector3(-185, 8, -2)],
		["club_roof", Vector3(-158, 28, 24), Vector3(-187, 13, -8)],
		# Market Row's shopfronts and their blocks over the canopy, and the
		# near towers from a skybridge (`tower.py`, `shopfront.py`).
		["shopfronts", Vector3(34, 26, 52), Vector3(0, 9, 104)],
		["shop_alley", Vector3(14, 1.7, 90), Vector3(14, 8, 100)],
		["towers", Vector3(70, 30, -40), Vector3(110, 90, -110)],
	]
	# HUB_VIEWS=contracts,civic shoots only those.
	var only := OS.get_environment("HUB_VIEWS")
	for v: Array in views:
		if only != "" and str(v[0]) not in only.split(","):
			continue
		camera.look_at_from_position(v[1], v[2])
		await vc._settle(20)
		await vc._shot(out_dir.path_join("hub_%s.png" % v[0]))
		print("  %s: %d draw calls, %d objects" % [v[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	if locals != null:
		locals.queue_free()
	camera.queue_free()
	raid.queue_free()
	await vc._settle(2)
