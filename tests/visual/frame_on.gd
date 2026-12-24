extends RefCounted
## `-- <output_dir> --frame-on-only`: an armor frame going on, step by step, a
## frame a row, into `frame_on.png`. `ARMOR_FRAMES=<ids>` picks the frames.


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [Loadout.BARE])
	v._armed(raid)
	var p := raid.player
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	p.set_physics_process(false)
	p.velocity = Vector3.ZERO
	Loadout.arrive_unarmed(p)
	p.cmd.yaw = p.rotation.y
	p.cmd.pitch = 0.0
	p.cmd.aim_dir = -p.global_basis.z
	await v._settle(10)
	var skin: Node = p.get_node("Skin")
	skin.set_process(false)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 30.0
	var mid := p.global_position + Vector3(0, 0.95, 0)
	cam.global_position = mid + (-p.global_basis.z + p.global_basis.x * 0.45).normalized() * 4.2 + Vector3(0, 0.15, 0)
	cam.look_at(mid)
	var frames := ["frame_trooper", "frame_bulwark"]
	if OS.get_environment("ARMOR_FRAMES") != "":
		frames = Array(OS.get_environment("ARMOR_FRAMES").split(","))
	var size := 480
	# Seconds between one picture and the next.
	var steps := [0.0, 0.1, 0.14, 0.14, 0.14, 0.3]
	var sheet := Image.create(steps.size() * size, frames.size() * size, false, Image.FORMAT_RGBA8)
	for row in frames.size():
		skin.frame_draw_in._age = 5.0
		Loadout.wear_frame(p, frames[row])
		for col in steps.size():
			skin._process(0.001)
			skin._process(steps[col])
			await v.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var shot: Image = v.get_viewport().get_texture().get_image()
			var h := shot.get_height()
			var cut := shot.get_region(Rect2i((shot.get_width() - h) / 2, 0, h, h))
			cut.resize(size, size, Image.INTERPOLATE_LANCZOS)
			cut.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(cut, Rect2i(0, 0, size, size), Vector2i(col * size, row * size))
	sheet.save_png(out_dir.path_join("frame_on.png"))
	print("saved frame_on.png")
	raid.queue_free()
