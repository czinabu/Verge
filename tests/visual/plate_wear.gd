extends RefCounted
## `-- <output_dir> --plate-wear-only`: armor whole, half gone and broken,
## front and close, a frame a row, into `plate_wear.png`, and the moment of
## the break, step by step, into `plate_break.png`. `ARMOR_FRAMES=<ids>`
## picks the frames.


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
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 30.0
	var frames := ["plate_light", "frame_trooper", "frame_bulwark", "frame_ronin"]
	if OS.get_environment("ARMOR_FRAMES") != "":
		frames = Array(OS.get_environment("ARMOR_FRAMES").split(","))
	var size := 480
	var f := -p.global_basis.z
	var r := p.global_basis.x
	var place := func(dist: float, height: float) -> void:
		var mid := p.global_position + Vector3(0, height, 0)
		cam.global_position = mid + (f + r * 0.45).normalized() * dist + Vector3(0, 0.15, 0)
		cam.look_at(mid)
	var take := func() -> Image:
		await RenderingServer.frame_post_draw
		var shot: Image = v.get_viewport().get_texture().get_image()
		var h := shot.get_height()
		var cut := shot.get_region(Rect2i((shot.get_width() - h) / 2, 0, h, h))
		cut.resize(size, size, Image.INTERPOLATE_LANCZOS)
		cut.convert(Image.FORMAT_RGBA8)
		return cut
	var pose := func(count: int) -> void:
		for k in count:
			skin._process(1.0 / 60.0)
			await v.get_tree().process_frame
	# Each hit: its place on the body (right, up, share of the eyes' height).
	var hits := [Vector2(-0.07, 0.8), Vector2(0.1, 0.72), Vector2(0.04, 0.86), Vector2(-0.09, 0.42)]
	var sheet := Image.create(4 * size, frames.size() * size, false, Image.FORMAT_RGBA8)
	for row in frames.size():
		Loadout.wear_frame(p, frames[row])
		p.health.set_armor(100.0)
		for k in 200:
			await pose.call(1)
			if skin._lay_jobs.is_empty() and k > 10:
				break
		place.call(2.0, 1.25)
		sheet.blit_rect(await take.call(), Rect2i(0, 0, size, size), Vector2i(0, row * size))
		for k in hits.size():
			var at: Vector3 = p.global_position + r * hits[k].x + Vector3.UP * p.eye_height * hits[k].y + f * 0.15
			if k == 3 and row == 0:
				# The last one breaks it: seen a few moments apart.
				var film := Image.create(4 * size, size, false, Image.FORMAT_RGBA8)
				place.call(3.2, 1.1)
				_hit(p, at, f, p.health.armor + 1.0)
				for step in 4:
					await pose.call([2, 3, 6, 14][step])
					film.blit_rect(await take.call(), Rect2i(0, 0, size, size), Vector2i(step * size, 0))
				film.save_png(out_dir.path_join("plate_break.png"))
				print("saved plate_break.png")
			else:
				_hit(p, at, f, 30.0 if k < 3 else p.health.armor + 1.0)
			await pose.call(2)
			if k == 2:
				place.call(2.0, 1.25)
				await pose.call(8)
				sheet.blit_rect(await take.call(), Rect2i(0, 0, size, size), Vector2i(size, row * size))
		await pose.call(4)
		skin.plate_wear._dying = 0.0
		await pose.call(3)
		place.call(2.0, 1.25)
		sheet.blit_rect(await take.call(), Rect2i(0, 0, size, size), Vector2i(2 * size, row * size))
		place.call(4.2, 0.95)
		sheet.blit_rect(await take.call(), Rect2i(0, 0, size, size), Vector2i(3 * size, row * size))
	sheet.save_png(out_dir.path_join("plate_wear.png"))
	print("saved plate_wear.png")
	raid.queue_free()


static func _hit(p: Actor, at: Vector3, from: Vector3, amount: float) -> void:
	var kind := ShotFx.struck_on(p, "plate", at, -from)
	ShotFx.impact(p.get_parent(), "rifle", at, from, true, Color(1.0, 0.85, 0.4), kind, -from)
	# A break is the last sliver of armor going, not a blow that kills.
	if amount > p.health.armor:
		p.health.armor = 1.0
		amount = 10.0
	p.health.health = p.health.max_health
	p.health.apply_damage(DamageInfo.make(amount, null, "bullet", at))
