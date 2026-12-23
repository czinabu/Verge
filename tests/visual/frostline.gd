extends RefCounted
## `--frostline-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --frostline-only` shoots Frostline's look from fixed
## spots in its everyday weather: the river mouth up the valley, the foot
## of a wall, along the shelf, across the lake, the Engine and from high
## over the valley, a heater hut's front, the river close up, the lake
## from its shore and a body in third person on the shelf, to compare
## the dressing before and after. The camera
## is placed by hand (no player), and the weather held calm.

const FrostMap := preload("res://worlds/frostline/map.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	# `--views river,lake_edge` shoots only those (the extra shots after
	# the views are skipped then).
	var only := PackedStringArray()
	var at := args.find("--views")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1].split(",")
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 42)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	raid.player.visible = false
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 2500.0
	raid.add_child(camera)
	camera.make_current()
	var ground := func(x: float, z: float) -> float: return raid.map.call("ground_height", x, z)
	var mid := func(z: float) -> float: return FrostMap.centre(z)
	# From, toward, eye height above the ground at each.
	var views := [
		["mouth", Vector2(mid.call(270.0), 270.0), Vector2(mid.call(120.0), 120.0), 1.8],
		["wall_foot", Vector2(mid.call(110.0) + 22.0, 110.0), Vector2(mid.call(80.0) + 40.0, 80.0), 1.8],
		["shelf", Vector2(mid.call(20.0) - 40.0, 20.0), Vector2(mid.call(-60.0) - 30.0, -60.0), 1.8],
		["lake", Vector2(mid.call(-40.0), -40.0), Vector2(mid.call(-140.0), -140.0), 1.8],
		["engine", Vector2(mid.call(-160.0) + 10.0, -160.0), Vector2(mid.call(-235.0), -235.0), 2.0],
		["rim_close", Vector2(mid.call(200.0) - 50.0, 200.0), Vector2(mid.call(200.0) - 90.0, 186.0), 1.8],
		["high", Vector2(mid.call(240.0) + 60.0, 240.0), Vector2(mid.call(40.0), 40.0), 50.0],
		# The east wall's foot away from any ramp, close: its clad faces.
		["cliff", Vector2(mid.call(40.0) + 8.0, 40.0), Vector2(mid.call(18.0) + FrostMap.half_width(18.0) + 4.0, 18.0), 1.8],
		# A heater hut's open front from the valley side of its shelf.
		["hut", FrostMap.shelf_point(20.0, 1.0) - Vector2(8.0, -3.0), FrostMap.shelf_point(20.0, 1.0), 2.6],
		# The same hut's side wall, and the strongpoints' taller huts: the
		# Drift Post's from its yard and from behind, the Echo Post's.
		["hut_side", FrostMap.shelf_point(20.0, 1.0) + Vector2(-8.0, 8.0), FrostMap.shelf_point(20.0, 1.0), 1.7],
		["post_drift", Vector2(mid.call(-142.0) + 10.0, -143.0), Vector2(mid.call(-142.0), -148.0), 1.7],
		["post_drift_back", Vector2(mid.call(-142.0) - 9.0, -155.0), Vector2(mid.call(-142.0), -148.0), 1.7],
		["post_echo", FrostMap.shelf_point(150.0, -1.0) + Vector2(5.0, -3.5), FrostMap.shelf_point(150.0, -1.0) + Vector2(-3.0, 0.0), 1.7],
		# The frozen river close up, and the lake from its south shore.
		["river", Vector2(mid.call(180.0) + 9.0, 180.0), Vector2(mid.call(160.0), 160.0), 1.6],
		["lake_shore", Vector2(mid.call(FrostMap.LAKE_Z + 50.0) + 20.0, FrostMap.LAKE_Z + 50.0),
				Vector2(mid.call(FrostMap.LAKE_Z), FrostMap.LAKE_Z), 1.8],
		# Out on the lake's safe ice by the ridges, looking over the thin
		# ice's edge, and the lake from over its east shelf.
		["lake_edge", Vector2(mid.call(FrostMap.LAKE_Z + 36.0) + 6.0, FrostMap.LAKE_Z + 36.0),
				Vector2(mid.call(FrostMap.LAKE_Z - 10.0), FrostMap.LAKE_Z - 10.0), 1.7],
		["lake_high", Vector2(mid.call(FrostMap.LAKE_Z + 30.0) + 70.0, FrostMap.LAKE_Z + 30.0),
				Vector2(mid.call(FrostMap.LAKE_Z), FrostMap.LAKE_Z), 30.0],
		# The Narrows beacon (`FrostMap.BEACONS`) close, from the valley's
		# middle, and from 60 m down the valley.
		["beacon", Vector2(mid.call(-2.0) + 17.0, 4.0), Vector2(mid.call(-2.0) + 24.0, -2.0), 1.7],
		["beacon_far", Vector2(mid.call(55.0) + 5.0, 55.0), Vector2(mid.call(-2.0) + 24.0, -2.0), 1.8],
	]
	for view: Array in views:
		if not only.is_empty() and not only.has(view[0]):
			continue
		var from: Vector2 = view[1]
		var to: Vector2 = view[2]
		var eye := Vector3(from.x, ground.call(from.x, from.y) + float(view[3]), from.y)
		var aim := Vector3(to.x, ground.call(to.x, to.y) + 3.0, to.y)
		camera.look_at_from_position(eye, aim)
		await v._settle(40)
		await v._shot(out_dir.path_join("frostline_%s.png" % view[0]))
	if not only.is_empty():
		raid.queue_free()
		return
	# An icefall close, from the valley floor in front of it.
	var falls := raid.map.find_children("Icefall*", "MultiMeshInstance3D", true, false)
	if not falls.is_empty():
		var fall := (falls[0] as MultiMeshInstance3D).multimesh.get_instance_transform(0)
		var out := -fall.basis.z
		out.y = 0.0
		out = out.normalized()
		var stand_at := fall.origin + out * 20.0
		var eye := Vector3(stand_at.x, ground.call(stand_at.x, stand_at.z) + 1.8, stand_at.z)
		camera.look_at_from_position(eye, fall.origin + Vector3(0, 6.0, 0) + out * 1.5)
		await v._settle(40)
		await v._shot(out_dir.path_join("frostline_icefall.png"))
	# Third person on the west shelf: the body stood on the snow, the
	# camera over its shoulder looking down the valley.
	var stand := FrostMap.shelf_point(40.0, -1.0)
	var feet := Vector3(stand.x, ground.call(stand.x, stand.y), stand.y)
	raid.player.global_position = feet + Vector3(0, 0.1, 0)
	raid.player.rotation.y = 0.0
	raid.player.visible = true
	camera.look_at_from_position(feet + Vector3(0.7, 2.2, 3.6), feet + Vector3(0.4, 1.4, -20.0))
	await v._settle(40)
	await v._shot(out_dir.path_join("frostline_third_shelf.png"))
	raid.queue_free()
