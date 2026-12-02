extends RefCounted
## `--grips-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --grips-only` shoots the weapon hand close up on every
## melee model in the Test Range, held ready: the skin's one fist (as every
## handle was held before) beside the grip fitted to that handle
## (`Look.grip_clip`, `WeaponArm.use_grip`), from the thumb side, the
## fingers' side and the player's own eyes. One row a weapon (`grips.png`).

const BLADES := ["blade_scrap", "blade_arc", "knife_gutter", "axe_splitter", "hammer_breaker"]
const CELL := Vector2i(300, 300)


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["blade_scrap", "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	await v._settle(30)
	var p := raid.player
	p.set_physics_process(false)
	p.cmd.pitch = 0.0
	var arm = p.get_node("Skin").arm
	var build: String = arm.build
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.02
	raid.add_child(cam)
	cam.current = true
	var sheet := Image.create(6 * CELL.x, BLADES.size() * CELL.y, false, Image.FORMAT_RGBA8)
	for row in BLADES.size():
		var id: String = BLADES[row]
		Loadout.equip(p, [id, "plate_light"])
		var weapon: Weapon = null
		for i in p.weapons.size():
			if p.weapons[i] is MeleeWeapon:
				weapon = p.weapons[i]
				p.active_weapon_index = i
		await v._settle(70)
		for fitted in 2:
			# Before: the one fist on every handle; after: the fitted grip.
			arm.build = build if fitted == 1 else ""
			arm.use_grip("")
			arm._grip_model = 0
			await v._settle(6)
			for view in 3:
				var hand: Vector3 = (p.hand.get_meta("shown") as Transform3D).origin if p.hand.has_meta("shown") else p.hand.global_position
				var right := p.global_basis.x.normalized()
				var ahead := -p.global_basis.z.normalized()
				var seen: Variant = p.get_node("Skin").eye_point(p.global_basis)
				var eye: Vector3 = seen if seen != null else p.global_position + Vector3.UP * 1.7
				var at := hand
				match view:
					0:
						cam.fov = 22.0
						cam.global_position = hand + right * 0.55 + Vector3.UP * 0.1 + ahead * 0.15
					1:
						cam.fov = 22.0
						cam.global_position = hand - right * 0.2 + ahead * 0.5 + Vector3.UP * 0.05
					2:
						cam.fov = 60.0
						cam.global_position = eye
				cam.look_at(at)
				await v._settle(2)
				await RenderingServer.frame_post_draw
				var frame := v.get_viewport().get_texture().get_image()
				var h := frame.get_height()
				var w := frame.get_width()
				var cut := frame.get_region(Rect2i(w / 2 - h / 2, 0, h, h))
				cut.resize(CELL.x, CELL.y)
				cut.convert(Image.FORMAT_RGBA8)
				sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, CELL), Vector2i((fitted * 3 + view) * CELL.x, row * CELL.y))
		arm.build = build
	sheet.save_png(out_dir.path_join("grips.png"))
	print("saved grips.png")
	raid.queue_free()
