extends RefCounted
## `--wrists-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --wrists-only [guns=a,b] [moves=a,b]` (run it with
## `--fixed-fps 60`) holds each gun on the Test Range through the moves
## that bent a wrist past its range, twice: with the wrists left as the
## reach has them ("before") and eased (`WristEase`, "after"). Saves a
## sheet per gun, `wrists/<gun>.png`: a row per move; the body from ahead
## of the gun, the off hand from its side and the view from the eyes, each
## before then after. Prints how far each wrist was past its range.

const GUNS := ["rifle_carbine", "pistol_service"]
const VIEWS := ["front", "close", "first"]
## [label, velocity in walk speeds (x right, z back), aim, crouch, slide]
const MOVES := [
	["slide", Vector3(0, 0, -1.8), false, false, true],
	["crouch", Vector3.ZERO, false, true, false],
	["crouch walk", Vector3(0, 0, -0.5), false, true, false],
	["strafe left", Vector3(-1, 0, 0), false, false, false],
	["sprint", Vector3(0, 0, -1.6), false, false, false],
	["sights", Vector3.ZERO, true, false, false],
	["sights strafe", Vector3(-0.5, 0, 0), true, false, false],
]
const SECONDS := 1.2
const CELL := Vector2i(400, 340)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var guns: Array = GUNS
	var moves: Array = MOVES
	for arg in args:
		if arg.begins_with("guns="):
			guns = Array(arg.trim_prefix("guns=").split(","))
		elif arg.begins_with("moves="):
			var picked := Array(arg.trim_prefix("moves=").replace("_", " ").split(","))
			moves = MOVES.filter(func(m: Array) -> bool: return m[0] in picked)
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("wrists"))
	for id: String in guns:
		var sheet := Image.create(CELL.x * VIEWS.size() * 2, CELL.y * moves.size(), false, Image.FORMAT_RGB8)
		for eased: bool in [false, true]:
			await _film(v, id, eased, moves, sheet)
		sheet.save_png(out_dir.path_join("wrists/%s.png" % id))
		print("saved wrists/%s.png" % id)


static func _film(v: Node, id: String, eased: bool, moves: Array, sheet: Image) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	for i in p.weapons.size():
		if p.weapons[i].item_id == id:
			p.active_weapon_index = i
	var gun := p.get_active_weapon() as Gun
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await v._settle(40)
	p.set_physics_process(false)
	controller.set_physics_process(false)
	controller.pitch = -0.05
	p.cmd.pitch = controller.pitch
	controller.yaw = p.rotation.y
	p.cmd.yaw = controller.yaw
	var skin = p.get_node("Skin")
	var limits: JointLimits = skin.joint_limits
	limits.watch = true
	skin.arm.wrist_ease.enabled = eased
	var cam := Camera3D.new()
	raid.add_child(cam)
	for r in moves.size():
		var move: Array = moves[r]
		for c in VIEWS.size():
			var view: String = VIEWS[c]
			controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
			cam.current = view != "first"
			controller.camera.current = view == "first"
			cam.fov = 34.0
			var frames := int(SECONDS * 60.0) if c == 0 else 30
			for f in frames:
				# Only the last frame is looked at.
				RenderingServer.render_loop_enabled = f == frames - 1
				p.velocity = p.global_basis * ((move[1] as Vector3) * p.walk_speed)
				p.cmd.secondary = move[2]
				gun._aiming = move[2]
				p.cmd.crouch = move[3]
				p.crouched = move[3]
				p.crouch = 1.0 if move[3] else 0.0
				p.slide_left = 0.5 if move[4] else 0.0
				p.slide_low = 1.0 if move[4] else 0.0
				limits.reset_watch()
				var at: Vector3 = p.global_position + Vector3(0, 0.7 if move[3] or move[4] else 1.1, 0)
				if view == "close":
					at = p.hand.global_position + p.global_basis * Vector3(-0.08, 0.0, -0.1)
				if view == "front":
					cam.global_position = at + p.global_basis * Vector3(0.35, 0.3, -2.2)
				else:
					cam.global_position = at + p.global_basis * Vector3(-1.7, 0.45, -1.2)
				cam.look_at(at)
				await v.get_tree().process_frame
			await RenderingServer.frame_post_draw
			_cell(sheet, v.get_viewport().get_texture().get_image(), Vector2i(c * 2 + int(eased), r))
		print("  %s, %s, %s: left %s, right %s" % [id, move[0], "after" if eased else "before",
				limits.worst.get("Wrist.L", "in range"), limits.worst.get("Wrist.R", "in range")])
	controller.queue_free()
	raid.queue_free()
	await v._settle(3)


static func _cell(sheet: Image, img: Image, at: Vector2i) -> void:
	img.convert(Image.FORMAT_RGB8)
	var want := float(CELL.x) / CELL.y
	var w := img.get_width()
	var h := img.get_height()
	var crop := Rect2i(int((w - h * want) / 2), 0, int(h * want), h)
	var cut := img.get_region(crop)
	cut.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, CELL), at * CELL)
