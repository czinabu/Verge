extends RefCounted
## `--forecourt-only`, a mode `visual_check.gd` finds by itself.
##
## The Pit's forecourt: arriving in the car park, the walk in past the ticket
## windows and the fan square, a ticket window and a betting window in use,
## the top of the ramp looking into the bowl, and the whole of it from above.

const Forecourt := preload("res://core/arena/forecourt.gd")


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var arena := Arena.new()
	v.add_child(arena)
	arena.exhibition_delay = 0.2
	arena.start_solo(["rifle_carbine", "blade_scrap", "plate_light"])
	var controller := PlayerController.new()
	controller.setup(arena.player)
	arena.add_child(controller)
	var hud := Hud.new()
	hud.setup(arena, controller)
	arena.add_child(hud)
	var overlay: CanvasLayer = preload("res://core/arena/arena_hud.gd").new()
	overlay.setup(arena)
	arena.add_child(overlay)
	var me := arena.player
	controller.pitch = 0.08
	await v._settle(90)
	await v._shot(out_dir.path_join("forecourt_arrival.png"))
	controller.view_mode = PlayerController.ViewMode.THIRD
	await v._settle(20)
	await v._shot(out_dir.path_join("forecourt_arrival_third.png"))
	controller.view_mode = PlayerController.ViewMode.FIRST
	for stop: Array in [["forecourt_tickets", Vector3(0, 0.1, Forecourt.TICKETS_Z + 8.0), 0.0, 0.05],
			["forecourt_square", Vector3(0, 0.1, 84.0), 0.0, 0.12],
			["forecourt_bookmakers", Vector3(8, 0.1, 74.0), -1.0, 0.02],
			["forecourt_champions", Vector3(-8, 0.1, 74.0), 1.0, 0.02],
			["forecourt_gate", Vector3(0, 0.1, Forecourt.TURNSTILE_Z + 6.0), 0.0, 0.25],
			["forecourt_ramp_top", Vector3(0, 7.0, Arena.ArenaVenue.OUTER_RADIUS - 1.0), 0.0, -0.3]]:
		me.global_position = stop[1]
		me.velocity = Vector3.ZERO
		controller.yaw = stop[2]
		controller.pitch = stop[3]
		await v._settle(30)
		await v._shot(out_dir.path_join("%s.png" % stop[0]))
	# A ticket window and a betting window in use.
	for kind: String in ["tickets", "bets"]:
		var window: Node3D = arena._map_nodes("arena_booth").filter(func(b: Node) -> bool:
			return str(b.get_meta("kind", "")) == kind)[0]
		me.global_position = window.global_position + Vector3(0, 0.1, 0)
		var to_screen: Vector3 = (window.get_node("Screen") as Node3D).global_position - window.global_position
		controller.yaw = atan2(-to_screen.x, -to_screen.z)
		controller.pitch = 0.0
		await v._settle(20)
		await v._shot(out_dir.path_join("forecourt_window_%s.png" % kind))
		overlay.open_booth(window)
		hud.visible = false
		await v._settle(30)
		await v._shot(out_dir.path_join("forecourt_window_%s_open.png" % kind))
		overlay.close_booth()
		hud.visible = true
	var camera := Camera3D.new()
	camera.fov = 60.0
	camera.far = 1200.0
	arena.add_child(camera)
	camera.make_current()
	hud.visible = false
	overlay.visible = false
	for view: Array in [["forecourt_overview", Vector3(70, 95, 170), Vector3(0, 0, 60)],
			["forecourt_from_park", Vector3(0, 14, 150), Vector3(0, 8, 40)]]:
		camera.look_at_from_position(view[1], view[2])
		await v._settle(10)
		await v._shot(out_dir.path_join("%s.png" % view[0]))
		print("%s: %d draw calls, %d objects" % [view[0],
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	camera.queue_free()
	arena.queue_free()
