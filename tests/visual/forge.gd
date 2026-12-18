extends RefCounted
## `--forge-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --forge-only [--tag before]` shoots Ashfront's Forge
## (`FORGE_MODEL`) from its foot, a pour face, 70 m off and from across the
## field (its farthest level of detail), each saved as
## `forge_<view>_<tag>.png`, to compare the model with the clad boxes it
## replaced (move the model's file aside for the "before").


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := "now"
	var at := args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = args[at + 1]
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.visible = false
	raid.player.visible = false
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 1500.0
	raid.add_child(camera)
	camera.make_current()
	var ground := func(x: float, z: float) -> float: return raid.map.call("ground_height", x, z)
	# From, toward (the Forge's middle), eye height, height looked at.
	var views := [
		["foot", Vector2(2, 24), 1.7, 9.0],
		["pour", Vector2(34, 10), 1.7, 14.0],
		["mid", Vector2(55, 45), 2.0, 34.0],
		["far", Vector2(-200, 190), 2.0, 40.0],
	]
	for view: Array in views:
		var from: Vector2 = view[1]
		var eye := Vector3(from.x, ground.call(from.x, from.y) + float(view[2]), from.y)
		var aim := Vector3(2, ground.call(2.0, -2.0) + float(view[3]), -2)
		camera.look_at_from_position(eye, aim)
		await v._settle(40)
		await v._shot(out_dir.path_join("forge_%s_%s.png" % [view[0], tag]))
		print("forge_%s: %d draws, %d objects, %d primitives" % [view[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
