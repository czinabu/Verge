extends RefCounted
## `--scope_sway-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --scope_sway-only` aims an 8x scope in first person and
## third person and shoots the breath gauge at rest, held and winded.
## Saves `scope_sway.png` (the middle of each frame) and the full frames
## under `scope_sway/`.


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, ["dmr_longshot", "optic_longscope", "frame_trooper"])
	for bot_now in raid.bots:
		bot_now.get_node("Brain").set_physics_process(false)
		bot_now.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	await v._settle(30)
	p._draw_weapon(p.weapon_for_key(1))
	await v._settle(20)
	p.set_physics_process(false)
	controller.yaw = v.open_heading(p, 60.0) if v.has_method("open_heading") else controller.yaw
	controller.pitch = -0.03
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun:
			gun = p.weapons[i]
			if p.active_weapon_index != i:
				p._draw_weapon(i)
			break
	if gun == null:
		push_error("scope_sway: no gun in the kit")
		raid.queue_free()
		return
	print("scope_sway: %s sway %.2f" % [gun.item_id, gun.sway_deg])
	var states := ["rest", "held", "winded"]
	var crop := Vector2i(420, 300)
	var sheet := Image.create(states.size() * crop.x, 2 * crop.y, false, Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("scope_sway"))
	for row in 2:
		controller.view_mode = PlayerController.ViewMode.FIRST if row == 0 else PlayerController.ViewMode.THIRD
		for col in states.size():
			var state: String = states[col]
			controller.breath = 1.0
			controller.winded_left = 0.0
			controller.breath_hold = 4.0
			for k in 30:
				p.cmd.secondary = true
				gun._aiming = true
				gun._aim_in = 1.0
				match state:
					"held":
						controller.breath_hold = 1000.0
						controller.breath = 0.6
						Input.action_press("sprint")
					"winded":
						controller.winded_left = 1.0
						controller.breath = 0.2
				await v.get_tree().process_frame
			await RenderingServer.frame_post_draw
			Input.action_release("sprint")
			var frame := v.get_viewport().get_texture().get_image()
			var name := "%s_%s" % [["first", "third"][row], state]
			frame.save_png(out_dir.path_join("scope_sway/%s.png" % name))
			var mid := Vector2i(frame.get_width(), frame.get_height()) / 2
			var cut := frame.get_region(Rect2i(mid - crop / 2 + Vector2i(0, 40), crop))
			cut.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, crop), Vector2i(col * crop.x, row * crop.y))
			print("scope_sway %s: breath %.2f holding %s winded %.2f sway %.3f deg" % [name, controller.breath,
					controller.holding_breath, controller.winded_left, rad_to_deg(controller.sway_offset().length())])
	sheet.save_png(out_dir.path_join("scope_sway.png"))
	print("saved scope_sway.png")
	raid.queue_free()
