extends RefCounted
## `--body-seams-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --body-seams-only [build...]` shoots where a body's
## parts meet on the Test Range: a white top over dark legs in lit pressure
## boots, blue hair, one column a build, from the front, the waist, the
## back, the collar, the face and the boots, into `body_seams.png`. Prints
## what the bodies' textures take in video memory.

const Human := preload("res://core/visual/human.gd")
const CELL := Vector2i(480, 480)
## [from (the body's own space), how far, how high, field of view]
const VIEWS := [[Vector3(0.35, 0, -1), 3.3, 0.92, 36.0], [Vector3(0.3, 0.1, -1), 1.2, 1.02, 30.0],
		[Vector3(-0.4, 0.1, 1), 1.2, 1.02, 30.0], [Vector3(0.4, 0, -1), 0.9, 1.5, 24.0],
		[Vector3(0.1, 0, -1), 0.8, 1.66, 22.0], [Vector3(0.7, 0.5, -1), 1.0, 0.08, 30.0]]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [Loadout.BARE])
	for bot in raid.bots:
		bot.queue_free()
	raid.bots.clear()
	raid.set_physics_process(false)
	var player := raid.player
	player.set_physics_process(false)
	player.active_weapon_index = -1
	player.global_position += Vector3(0, 40, 0)
	await v._settle(10)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.43, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment = env
	var sun := DirectionalLight3D.new()
	raid.add_child(sun)
	sun.rotation_degrees = Vector3(-35, 30, 0)
	var builds := Human.BUILDS.duplicate()
	var asked := builds.filter(func(build: String) -> bool: return args.has(build))
	builds = asked if not asked.is_empty() else builds
	var sheet := Image.create(builds.size() * CELL.x, VIEWS.size() * CELL.y, false, Image.FORMAT_RGB8)
	for col in builds.size():
		var woman: bool = String(builds[col]).ends_with("f")
		var space := "SciFi" if woman else "Spacesuit"
		Look.set_appearance(player, {"build": builds[col], "body": space, "legs": "Soldier" if woman else "Swat",
				"feet": space, "skin": 1, "hair": 7})
		await v._settle(4)
		var skin: Node = player.get_node("Skin")
		for k in 20:
			skin._process(1.0 / 60.0)
		for row in VIEWS.size():
			var view: Array = VIEWS[row]
			var at := player.global_position + Vector3(0, view[2], 0)
			cam.fov = view[3]
			cam.global_position = at + player.global_basis * (view[0] as Vector3).normalized() * view[1]
			cam.look_at(at)
			await v._settle(2)
			await RenderingServer.frame_post_draw
			var frame: Image = v.get_viewport().get_texture().get_image()
			var side := frame.get_height()
			var cut := frame.get_region(Rect2i((frame.get_width() - side) / 2, 0, side, side))
			cut.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
			cut.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, CELL), Vector2i(col * CELL.x, row * CELL.y))
	sheet.save_png(out_dir.path_join("body_seams.png"))
	print("saved body_seams.png")
	var bytes := {}
	for build: String in Human.BUILDS:
		for path in ResourceLoader.get_dependencies(Human.rig_path(build)):
			var texture := load(path.get_slice("::", path.get_slice_count("::") - 1)) as Texture2D
			if texture != null:
				bytes[texture.resource_path] = texture.get_image().get_data_size()
	print("body textures: %d files, %.0f MB" % [bytes.size(), bytes.values().reduce(func(a: int, b: int) -> int: return a + b, 0) / 1048576.0])
