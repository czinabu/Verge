extends RefCounted
## `--ashfront-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --ashfront-only` shoots Ashfront's look from fixed
## spots: a gate looking in, the open field, the middle ring, the core's
## edge and from high over a corner, to compare the dressing before and after,
## and toward the shattered moon with the planet's doom going on ("doom"),
## shells of the big guns landing on a battle shelf ("blasts"),
## and rubble against a building from a few steps off ("rubble"), a
## barricade from behind ("cover") and a heap of scrap in the field
## ("scrap").


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	raid.player.visible = false
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 1500.0
	raid.add_child(camera)
	camera.make_current()
	var ground := func(x: float, z: float) -> float: return raid.map.call("ground_height", x, z)
	# From, toward, eye height above the ground at each.
	var views := [
		["gate", Vector2(-125, -150), Vector2(0, 0), 2.0],
		["field", Vector2(-150, 30), Vector2(0, 0), 2.0],
		["middle", Vector2(80, 150), Vector2(0, 0), 2.0],
		["core_edge", Vector2(30, 80), Vector2(0, 0), 3.0],
		["rustfall", Vector2(210, -40), Vector2(158, -106), 4.0],
		["high", Vector2(-230, 230), Vector2(0, 0), 60.0],
		["skyline", Vector2(60, 20), Vector2(260, -120), 2.0],
		["tide_push", Vector2(140, 22), Vector2(70, -4), 4.0],
		["air_assault", Vector2(-190, -60), Vector2(-90, -12), 6.0],
		["breach_striders", Vector2(-50, 175), Vector2(-100, 125), 4.0],
		# Driving: down the Legion's runway, along the east road through
		# the tank column, and up the road to Signal Hill.
		["runway", Vector2(-205, 4.4), Vector2(-60, 2), 2.5],
		["east_road", Vector2(150, -9), Vector2(60, -2), 2.0],
		["hill_road", Vector2(-198, -24), Vector2(-150, -118), 2.5],
		# The Works: up its street from the mouth, from the first gantry,
		# over it from the air, along the cross street, and from the field.
		["works_mouth", Vector2(2, 214), Vector2(0, 0), 1.8],
		["works_gantry", Vector2(0, 187), Vector2(0, 0), 7.6],
		["works_air", Vector2(70, 236), Vector2(0, 150), 45.0],
		["works_cross", Vector2(46, 158), Vector2(-20, 152), 1.8],
		["works_field", Vector2(-95, 205), Vector2(0, 150), 2.0],
		# The buildings Blender models, up close: a hall's street front
		# across the street, and the Foundry's tallest block.
		["works_front", Vector2(6, 168), Vector2(-9, 140), 1.8],
		["foundry_block", Vector2(36, 32), Vector2(15, -2), 2.5],
		["carrier", Vector2(176, 168), Vector2(134, 132), 3.0],
		# The Foundry's blown-out top corners, from a rooftop's height.
		["foundry_damage", Vector2(-34, 12), Vector2(-15, -11), 22.0],
		["foundry_damage2", Vector2(30, 10), Vector2(13, -15), 18.0],
		# A block's walls and windows from across the street, close enough to
		# see the scans' grain and the rooms behind the glass.
		["block_close", Vector2(26, 12), Vector2(14, -4), 1.7],
	]
	# ASH_VIEWS=field,runway shoots only those, and skips the map and war
	# shots after them.
	var only := OS.get_environment("ASH_VIEWS")
	for view: Array in views:
		if only != "" and str(view[0]) not in only.split(","):
			continue
		var from: Vector2 = view[1]
		var to: Vector2 = view[2]
		var eye := Vector3(from.x, ground.call(from.x, from.y) + float(view[3]), from.y)
		var aim := Vector3(to.x, ground.call(to.x, to.y) + 8.0, to.y)
		camera.look_at_from_position(eye, aim)
		await v._settle(40)
		await v._shot(out_dir.path_join("ashfront_%s.png" % view[0]))
		# What the view costs to draw, to compare a change's before and after.
		print("ashfront_%s: %d draws, %d objects, %d primitives" % [view[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	# The planet's doom (`doom.gd`): toward the shattered moon from the
	# middle, with a piece of it coming down and lightning in the cloud.
	if only == "" or "doom" in only.split(","):
		var doom := raid.map.get_node_or_null("Doom")
		var eye := Vector3(80, ground.call(80.0, 150.0) + 2.0, 150)
		var to_moon := Vector3(0.32, 0.25, -0.86).normalized()
		camera.look_at_from_position(eye, eye + to_moon * 100.0)
		if doom != null:
			doom.set("toward", to_moon)
			doom.call("_strike")
			doom.call("_start_fall")
		await v._settle(8)
		await v._shot(out_dir.path_join("ashfront_doom.png"))
	# The big guns past the rim (`barrage.gd`): from the middle toward the
	# east battle shelf, three shells landed a moment apart, and the thick
	# air (ash flakes, sparks) at the camera.
	if only == "" or "blasts" in only.split(","):
		var barrage := raid.map.get_node_or_null("Barrage")
		var eye := Vector3(80, ground.call(80.0, 150.0) + 2.0, 150)
		camera.look_at_from_position(eye, Vector3(480, 75, 175))
		if barrage != null:
			barrage.set_process(false)
			var high := func(x: float, z: float) -> Vector3: return Vector3(x, raid.map.call("scenery_height", x, z), z)
			barrage.call("land", high.call(450.0, 140.0))
			for i in 50:
				barrage.call("_step", 1.0 / 60.0)
				await v.get_tree().process_frame
			barrage.call("land", high.call(530.0, 230.0))
			for i in 12:
				barrage.call("_step", 1.0 / 60.0)
				await v.get_tree().process_frame
			barrage.call("land", high.call(520.0, 110.0))
			for i in 3:
				barrage.call("_step", 1.0 / 60.0)
				await v.get_tree().process_frame
		await v._shot(out_dir.path_join("ashfront_blasts.png"))
	# Rubble close up (`GroundDress`, scanned where the Megascans are in):
	# heaps and pieces spilled against a building, from a few steps off.
	if only == "" or "rubble" in only.split(","):
		# The plain building farthest out, seen from the open field side.
		var buildings: Array = raid.map.get("_buildings")
		var pick: Dictionary = {}
		for b: Dictionary in buildings:
			if b.has("landmark") or b.has("works") or b.has("wreck"):
				continue
			if pick.is_empty() or Vector2(b["center"].x, b["center"].z).length() > Vector2(pick["center"].x, pick["center"].z).length():
				pick = b
		var c: Vector3 = pick["center"]
		var half: Vector3 = pick["size"] * 0.5
		var out := Vector2(c.x, c.z).normalized()
		var wall := Vector2(c.x, c.z) + out * (maxf(half.x, half.z) + 1.0)
		var stand := wall + out * 9.0 + out.orthogonal() * 4.0
		var eye := Vector3(stand.x, ground.call(stand.x, stand.y) + 1.7, stand.y)
		camera.look_at_from_position(eye, Vector3(wall.x, ground.call(wall.x, wall.y) + 0.3, wall.y))
		await v._settle(30)
		await v._shot(out_dir.path_join("ashfront_rubble.png"))
	# A barricade from behind, as someone holding it sees it: the lot
	# nearest the field's west side with a jersey barrier in it.
	if only == "" or "cover" in only.split(","):
		var pieces: Array = raid.map.get("_cover_pieces")
		var pick: Node3D = null
		for p: Node3D in pieces:
			if p.get_meta("cover", "") == "jersey" and (pick == null or p.position.distance_to(Vector3(-150, 0, 30)) < pick.position.distance_to(Vector3(-150, 0, 30))):
				pick = p
		if pick != null:
			var out := Vector2(pick.position.x, pick.position.z).normalized()
			var stand := Vector2(pick.position.x, pick.position.z) + out * 6.0 + out.orthogonal() * 3.0
			var eye := Vector3(stand.x, ground.call(stand.x, stand.y) + 1.7, stand.y)
			camera.look_at_from_position(eye, pick.position + Vector3(0, 0.3, 0))
			await v._settle(30)
			await v._shot(out_dir.path_join("ashfront_cover.png"))
	# The scanned heap of scrap nearest the field view, from a few steps off.
	if only == "" or "scrap" in only.split(","):
		var scrap: Array = raid.map.get("_scrap")
		var near := Vector3(-150, 0, 30)
		var best: Array = []
		for entry: Array in scrap:
			var at: Vector3 = (entry[1] as Transform3D).origin
			if str(entry[0]) == "scrap_fuel_tank" and (best.is_empty() or at.distance_to(near) < (best[1] as Transform3D).origin.distance_to(near)):
				best = entry
		if not best.is_empty():
			var at: Vector3 = (best[1] as Transform3D).origin
			var eye := at + Vector3(6.0, 2.0, 5.0)
			eye.y = ground.call(eye.x, eye.z) + 1.8
			camera.look_at_from_position(eye, at + Vector3(0, 0.6, 0))
			await v._settle(30)
			await v._shot(out_dir.path_join("ashfront_scrap.png"))
	if only != "":
		raid.queue_free()
		return
	# Straight down over the whole field, north up, with the haze off: the
	# layout as a map. 1.5 px a metre at 1600x900, the middle at the centre.
	var envs := raid.map.find_children("*", "WorldEnvironment", true, false)
	for env_node in envs:
		(env_node as WorldEnvironment).environment.fog_enabled = false
		(env_node as WorldEnvironment).environment.volumetric_fog_enabled = false
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 600.0
	camera.look_at_from_position(Vector3(0, 700, 0), Vector3.ZERO, Vector3(0, 0, -1))
	await v._settle(20)
	await v._shot(out_dir.path_join("ashfront_map.png"))
	for env_node in envs:
		(env_node as WorldEnvironment).environment.fog_enabled = true
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	# The same view from the field toward the Forge, quiet, in a battle and
	# in all-out war, with the fighting just ahead.
	raid.war.cooling = 0.0
	var mood := raid.map.get_node("WarMood")
	var from := Vector2(-150, 30)
	var eye := Vector3(from.x, ground.call(from.x, from.y) + 2.0, from.y)
	camera.look_at_from_position(eye, Vector3(0, ground.call(0.0, 0.0) + 20.0, 0))
	for step: Array in [[0.0, "quiet"], [0.55, "battle"], [1.0, "all_out"]]:
		raid.war.intensity = step[0]
		raid.war.centre = Vector3(-80, 0, 15)
		mood.follow = 100.0
		await v._settle(200 if step[0] > 0.0 else 60)
		await v._shot(out_dir.path_join("ashfront_war_%s.png" % step[1]))
	raid.queue_free()
