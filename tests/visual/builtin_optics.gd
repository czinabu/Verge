extends RefCounted
## `--builtin_optics-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --builtin_optics-only` shoots the hero guns that carry an
## optic of their own (the Ashfront Carbine's sight window, the Longshot
## DMR's scope: `Look.GUN_MOUNTS` "scope") with no optic fitted, a reflex
## sight and the 4x scope, aimed in each: from the side in third person, in third
## person, and aimed in first person. A fitted optic shows no model of its
## own on them; it works through the gun's own sight.
## Saves `builtin_optics.png` and each shot under `builtin_optics/`.


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("builtin_optics"))
	var size := Vector2i(400, 300)
	var rows := []
	for gun_id: String in ["rifle_carbine", "dmr_longshot"]:
		for optic: String in ["", "optic_reflex", "optic_scope"]:
			rows.append([gun_id, optic])
	var sheet := Image.create(3 * size.x, rows.size() * size.y, false, Image.FORMAT_RGBA8)
	for row in rows.size():
		var gun_id: String = rows[row][0]
		var optic: String = rows[row][1]
		var kit := [gun_id, "frame_trooper"]
		if optic != "":
			kit.append(optic)
		var raid := Raid.new()
		v.add_child(raid)
		raid.start(Worlds.get_world("ashfront"), 42, kit)
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
			bot.global_position += Vector3(0, -500, 0)
		var p := raid.player
		p.protected_left = 0.0
		var controller := PlayerController.new()
		controller.setup(p)
		raid.add_child(controller)
		await v._settle(30)
		# Out of the spawn's safe zone onto open ground ahead.
		var ahead := p.global_position - p.global_basis.z * 45.0
		var ray := PhysicsRayQueryParameters3D.create(ahead + Vector3(0, 200, 0), ahead + Vector3(0, -200, 0))
		ray.exclude = [p.get_rid()]
		var hit := p.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			p.global_position = hit["position"] + Vector3(0, 0.05, 0)
		await v._settle(20)
		p.set_physics_process(false)
		controller.set_physics_process(false)
		controller.pitch = -0.02
		p.cmd.pitch = controller.pitch
		p.cmd.yaw = controller.yaw
		p.cmd.aim_dir = -p.global_basis.z
		var gun: Gun = null
		for i in p.weapons.size():
			if p.weapons[i] is Gun and not (p.weapons[i] as Gun).is_sidearm:
				gun = p.weapons[i]
		if gun == null:
			push_error("builtin_optics: no primary in the kit")
			raid.queue_free()
			continue
		var outside := Camera3D.new()
		outside.fov = 30.0
		raid.add_child(outside)
		for k in 40:
			await v.get_tree().process_frame
		var tag := "%s_%s" % [gun_id, optic if optic != "" else "none"]
		for col in 3:
			controller.view_mode = PlayerController.ViewMode.FIRST if col == 2 else PlayerController.ViewMode.THIRD
			outside.current = col == 0
			controller.camera.current = col != 0
			# Each shot lowers the gun and brings it up afresh, so no shot
			# inherits the last one's pose.
			for k in 80:
				p.active_weapon_index = p.weapons.find(gun)
				# Aimed in every shot, so the side view sees the gun up.
				p.cmd.secondary = k >= 20
				gun._aiming = k >= 20
				if col == 0:
					var at := p.global_position + Vector3(0, 1.45, 0)
					outside.global_position = at + p.global_basis * Vector3(-1.4, 0.15, -0.3)
					outside.look_at(at + p.global_basis * Vector3(0.0, 0.0, -0.3))
				await v.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var frame := v.get_viewport().get_texture().get_image()
			frame.save_png(out_dir.path_join("builtin_optics/%s_%s.png" % [tag, ["side", "third_aim", "first_aim"][col]]))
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
	sheet.save_png(out_dir.path_join("builtin_optics.png"))
	print("saved builtin_optics.png")
