extends RefCounted
## `--builds-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --builds-only [m,f,rm,rf]` shoots each build (the
## Regular man and woman by default) in an armor frame with a rifle up:
## from the eyes, from the third-person camera and from the front, into
## `builds/<build>_<view>.png` and one sheet, `builds.png`, a row a build.
## `BUILDS_FRAME=<item id>` picks the frame (`frame_trooper`).


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var builds: Array = ["rm", "rf"]
	var at := args.find("--builds-only")
	if at >= 0 and at + 1 < args.size() and not args[at + 1].begins_with("--"):
		builds = Array(args[at + 1].split(","))
	var frame := OS.get_environment("BUILDS_FRAME") if OS.has_environment("BUILDS_FRAME") else "frame_trooper"
	var size := Vector2i(400, 300)
	var sheet := Image.create(3 * size.x, builds.size() * size.y, false, Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("builds"))
	for row in builds.size():
		var build: String = builds[row]
		var raid := Raid.new()
		v.add_child(raid)
		raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine", frame])
		v._armed(raid)
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
			bot.global_position += Vector3(0, -500, 0)
		var p := raid.player
		Look.set_appearance(p, {"build": build, "head": Look.Human.STARTER[build][0], "body": Look.Human.STARTER[build][0],
				"legs": Look.Human.STARTER[build][0], "feet": Look.Human.STARTER[build][0], "skin": 2, "hair": 2,
				"style": "parted" if build in ["m", "rm"] else "bob"})
		var controller := PlayerController.new()
		controller.setup(p)
		raid.add_child(controller)
		await v._settle(30)
		p.set_physics_process(false)
		controller.set_physics_process(false)
		controller.pitch = -0.05
		p.cmd.pitch = controller.pitch
		p.cmd.yaw = controller.yaw
		var skin: Node = p.get_node("Skin")
		for i in p.weapons.size():
			if p.weapons[i] is Gun:
				p.active_weapon_index = i
				break
		var outside := Camera3D.new()
		outside.fov = 40.0
		raid.add_child(outside)
		for col in 3:
			controller.view_mode = PlayerController.ViewMode.FIRST if col == 0 else PlayerController.ViewMode.THIRD
			outside.current = col == 2
			controller.camera.current = col != 2
			if col == 2:
				var foot := p.global_position
				outside.global_position = foot + p.global_basis * Vector3(0.9, 1.4, -2.3)
				outside.look_at(foot + Vector3(0, 1.1, 0))
			for k in 45:
				skin._aim_left = 1.0
				await v.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var shot := v.get_viewport().get_texture().get_image()
			shot.save_png(out_dir.path_join("builds/%s_%s.png" % [build, ["first", "third", "front"][col]]))
			var cut_h := shot.get_height()
			var cut_w := cut_h * size.x / size.y
			var cut := shot.get_region(Rect2i((shot.get_width() - cut_w) / 2, 0, cut_w, cut_h))
			cut.resize(size.x, size.y)
			cut.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, size), Vector2i(col * size.x, row * size.y))
		print("shot build %s" % build)
		raid.queue_free()
		await v._settle(3)
	sheet.save_png(out_dir.path_join("builds.png"))
	print("saved builds.png")
