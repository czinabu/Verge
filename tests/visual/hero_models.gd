extends RefCounted
## `--hero_models-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --hero_models-only` shoots the bought-in hero models
## (`tools/hero_models`) as they play: the Ashfront Carbine, the Longshot
## DMR and the Service Pistol in hand, and the Scrapper's enduro parked.


## One row a gun: from the eyes at the hip and aiming, over the shoulder,
## and from the right. Then the Scrapper parked, from the front quarter,
## the side and the back quarter. Saves `hero_models.png` and each shot full
## size under `hero_models/`.
static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("hero_models"))
	var size := Vector2i(400, 300)
	var rows := [["rifle_carbine", false], ["dmr_longshot", false], ["rifle_carbine", true], ["bike", false]]
	# `HERO_ROWS=0,3` shoots only those rows.
	if OS.has_environment("HERO_ROWS"):
		var picked := []
		for i in OS.get_environment("HERO_ROWS").split(","):
			picked.append(rows[int(i)])
		rows = picked
	var sheet := Image.create(4 * size.x, rows.size() * size.y, false, Image.FORMAT_RGBA8)
	for row in rows.size():
		var primary: String = rows[row][0]
		var pistol: bool = rows[row][1]
		var raid := Raid.new()
		v.add_child(raid)
		raid.start(Worlds.get_world("ashfront"), 42, [primary if primary != "bike" else "rifle_carbine", "pistol_service"])
		v._armed(raid)
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
			bot.global_position += Vector3(0, -500, 0)
		var p := raid.player
		var controller := PlayerController.new()
		controller.setup(p)
		raid.add_child(controller)
		await v._settle(30)
		# Out of the spawn's safe zone (which lowers guns and puts its banner
		# in frame), onto open ground ahead, turned to face the sun.
		var ahead := p.global_position - p.global_basis.z * 45.0
		var ray := PhysicsRayQueryParameters3D.create(ahead + Vector3(0, 200, 0), ahead + Vector3(0, -200, 0))
		ray.exclude = [p.get_rid()]
		var hit := p.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			p.global_position = hit["position"] + Vector3(0, 0.05, 0)
		await v._settle(20)
		p.set_physics_process(false)
		controller.set_physics_process(false)
		controller.pitch = -0.04
		p.cmd.pitch = controller.pitch
		p.cmd.yaw = controller.yaw
		p.cmd.aim_dir = -p.global_basis.z
		var gun: Gun = null
		for i in p.weapons.size():
			if p.weapons[i] is Gun and (p.weapons[i] as Gun).is_sidearm == pistol:
				gun = p.weapons[i]
		var outside := Camera3D.new()
		outside.fov = 40.0
		raid.add_child(outside)
		var bike: Node3D = null
		if primary == "bike":
			bike = load("res://core/vehicle/vehicle.gd").new()
			bike.setup("bike_scrapper")
			raid.add_child(bike)
			bike.global_position = p.global_position + p.global_basis * Vector3(0, 0.3, -5.0)
			bike.global_rotation.y = p.global_rotation.y + 1.2
		for k in 40:
			await v.get_tree().process_frame
		var tag := "pistol" if pistol else primary
		for col in 4:
			var cam := col
			if bike != null:
				outside.current = true
				var c := bike.global_position + Vector3(0, 0.7, 0)
				var side: Vector3 = [Vector3(-2.2, 0.9, -2.6), Vector3(-3.4, 0.6, 0.0), Vector3(-2.2, 1.0, 2.6), Vector3(0.0, 2.6, -2.2)][col]
				outside.global_position = c + bike.global_basis * side
				outside.look_at(c)
				await v._settle(6)
			else:
				controller.view_mode = PlayerController.ViewMode.FIRST if cam < 2 else PlayerController.ViewMode.THIRD
				outside.current = cam == 3
				controller.camera.current = cam != 3
				# Aimed in every shot but the first, as in a fight.
				p.cmd.secondary = cam != 0
				if cam == 3:
					var at := p.global_position + Vector3(0, 1.35, 0)
					outside.global_position = at + p.global_basis * Vector3(1.0, 0.15, -1.4)
					outside.look_at(at + p.global_basis * Vector3(0.1, 0, -0.3))
				for k in 40:
					# Kept in hand: the start sits in a safe zone, which would holster it.
					p.active_weapon_index = p.weapons.find(gun)
					gun._aiming = cam != 0
					await v.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var frame := v.get_viewport().get_texture().get_image()
			frame.save_png(out_dir.path_join("hero_models/%s_%s.png" % [tag, ["first", "aim", "third", "right"][col] if bike == null else str(col)]))
			var w := frame.get_width()
			var h := frame.get_height()
			var cut_w := h * size.x / size.y
			var cut := frame.get_region(Rect2i((w - cut_w) / 2, 0, cut_w, h))
			cut.resize(size.x, size.y)
			cut.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, size), Vector2i(col * size.x, row * size.y))
		print("shot %s" % tag)
		raid.queue_free()
		await v._settle(5)
	sheet.save_png(out_dir.path_join("hero_models%s.png" % OS.get_environment("HERO_ROWS").replace(",", "")))
	print("saved hero_models.png")
