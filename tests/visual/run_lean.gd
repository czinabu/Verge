extends RefCounted
## `--run-lean-only`, a mode `visual_check.gd` finds by itself: the body
## side on at a stand, a jog and a sprint (four frames over a stride each),
## on the Test Range with a carbine in plate armor, as one sheet
## `run_lean.png`. `nolean` turns the run's lean off (`Locomotion.jog_lean`)
## for a before shot; `weapon=<id>` and `frame=<armor id>` change the kit.


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var weapon := "rifle_carbine"
	var armor := "plate_light"
	for arg in args:
		if arg.begins_with("weapon="):
			weapon = arg.substr(7)
		elif arg.begins_with("frame="):
			armor = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [weapon, armor])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i].item_id == weapon:
			p._draw_weapon(i)
	p.set_physics_process(false)
	await v._settle(40)
	var skin: Node = p.get_node("Skin")
	if args.has("nolean"):
		skin.locomotion.jog_lean = 0.0
		skin.locomotion.run_sprint_lean = 0.0
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 30.0
	var size := Vector2i(360, 480)
	var moves := [["stand", 0.0], ["jog", p.walk_speed], ["sprint", p.sprint_speed]]
	var sheet := Image.create(size.x * 4, size.y * moves.size(), false, Image.FORMAT_RGBA8)
	for row in moves.size():
		var speed: float = moves[row][1]
		for i in 50:
			p.velocity = p.global_basis * Vector3(0, 0, -speed)
			await v.get_tree().process_frame
		for col in 4:
			for i in 4:
				p.velocity = p.global_basis * Vector3(0, 0, -speed)
				await v.get_tree().process_frame
			var mid := p.global_position + Vector3.UP * 1.0
			cam.look_at_from_position(mid + p.global_basis.x * 5.0, mid)
			RenderingServer.render_loop_enabled = true
			await v.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := v.get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			var w := img.get_width()
			var h := img.get_height()
			var crop := img.get_region(Rect2i(w / 2 - h * 3 / 8, 0, h * 3 / 4, h))
			crop.resize(size.x, size.y)
			sheet.blit_rect(crop, Rect2i(Vector2i.ZERO, size), Vector2i(col * size.x, row * size.y))
	p.velocity = Vector3.ZERO
	sheet.save_png(out_dir.path_join("run_lean.png"))
	print("run lean: ", out_dir.path_join("run_lean.png"))
	raid.queue_free()
	await v._settle(2)
