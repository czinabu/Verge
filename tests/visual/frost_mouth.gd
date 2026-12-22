extends RefCounted
## `--frost-mouth-only`: the river mouth looked at from inside the valley, the
## way the ground there meets the planet's far land (nothing may hang in the
## sky past the pack ice). `--views a,b` picks some of them.


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 42)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.visible = false
	raid.player.visible = false
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 3000.0
	raid.add_child(camera)
	camera.make_current()
	# Name, eye (x, z), eye height, compass bearing, pitch, both in degrees.
	var views := [
		["01_south", Vector2(30.0, 262.0), 2.2, 161.0, 14.0],
		["02_south_west", Vector2(-45.0, 262.0), 2.2, 228.0, 14.0],
		["03_south_east", Vector2(0.0, 250.0), 2.2, 135.0, 10.0],
		["04_from_the_air", Vector2(0.0, 240.0), 60.0, 180.0, -5.0],
		["05_high_corner", Vector2(-60.0, 200.0), 130.0, 215.0, -15.0],
		["06_head", Vector2(0.0, -170.0), 2.2, 0.0, 12.0],
	]
	var only := PackedStringArray()
	var at_views := args.find("--views")
	if at_views >= 0 and at_views + 1 < args.size():
		only = args[at_views + 1].split(",")
	for view: Array in views:
		if not only.is_empty() and not only.has(view[0]):
			continue
		var at: Vector2 = view[1]
		camera.position = Vector3(at.x, float(raid.map.call("ground_height", at.x, at.y)) + float(view[2]), at.y)
		camera.rotation = Vector3(deg_to_rad(float(view[4])), -deg_to_rad(float(view[3])), 0.0)
		await v._settle(20)
		await v._shot(out_dir.path_join("mouth_%s.png" % view[0]))
	raid.queue_free()
