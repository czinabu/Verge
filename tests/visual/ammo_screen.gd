extends RefCounted
## `--ammo_screen-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --ammo_screen-only` holds each gun and shoots its ammo
## screen (`Hud.AmmoScreen`) four ways: first person looking down at it,
## from the hip, aimed (the screen must be gone from the sight picture) and
## third person. Saves `ammo_screen.png` (a row per gun) and the full frames under
## `ammo_screen/`.

const GUNS := ["rifle_carbine", "rifle_scrap", "smg_stinger", "dmr_longshot", "shotgun_breacher", "pistol_service"]


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var crop := Vector2i(640, 360)
	var shots := ["down", "hip", "aimed", "third"]
	var sheet := Image.create(shots.size() * crop.x, GUNS.size() * crop.y, false, Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("ammo_screen"))
	for row in GUNS.size():
		var id: String = GUNS[row]
		var raid := Raid.new()
		v.add_child(raid)
		raid.start(Worlds.get_world("ashfront"), 42, [id, "frame_trooper"])
		for bot_now in raid.bots:
			bot_now.get_node("Brain").set_physics_process(false)
			bot_now.global_position += Vector3(0, -500, 0)
		var p := raid.player
		var controller := PlayerController.new()
		controller.setup(p)
		raid.add_child(controller)
		var hud := Hud.new()
		hud.setup(raid, controller)
		raid.add_child(hud)
		await v._settle(30)
		p.set_physics_process(false)
		var gun: Gun = null
		for i in p.weapons.size():
			if p.weapons[i] is Gun:
				gun = p.weapons[i]
				p._draw_weapon(i)
				break
		await v._settle(20)
		if gun == null:
			push_error("ammo_screen: no gun for %s" % id)
			raid.queue_free()
			continue
		controller.yaw = v.open_heading(p, 60.0) if v.has_method("open_heading") else controller.yaw
		controller.pitch = -0.1
		gun.ammo_in_mag = maxi(1, gun.mag_size / 6)
		for col in shots.size():
			var shot: String = shots[col]
			controller.view_mode = PlayerController.ViewMode.THIRD if shot == "third" else PlayerController.ViewMode.FIRST
			# Looking down at the gun in hand, from the eyes.
			controller.pitch = -0.75 if shot == "down" else -0.1
			for k in 30:
				var aim := shot == "aimed"
				p.cmd.secondary = aim
				gun._aiming = aim
				gun._aim_in = 1.0 if aim else 0.0
				await v.get_tree().process_frame
			await RenderingServer.frame_post_draw
			var frame := v.get_viewport().get_texture().get_image()
			frame.save_png(out_dir.path_join("ammo_screen/%s_%s.png" % [id, shot]))
			var mid := Vector2i(frame.get_width(), frame.get_height()) / 2
			var cut := frame.get_region(Rect2i(mid - crop / 2 + Vector2i(0, frame.get_height() / 4 if shot != "down" else 0), crop))
			cut.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, crop), Vector2i(col * crop.x, row * crop.y))
		var screen := gun.visual.get_node_or_null(Hud.AMMO_COUNTER)
		print("ammo_screen %s: at %s, %s" % [id, screen.position if screen else "none", screen.digits.text if screen else ""])
		raid.queue_free()
		await v._settle(5)
	sheet.save_png(out_dir.path_join("ammo_screen.png"))
	print("saved ammo_screen.png")
