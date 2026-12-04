extends RefCounted
## `--joint-limits-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --joint-limits-only [guns=a,b] [moves=a,b] [views=a,b]`
## (run it with `--fixed-fps 60`) holds each gun on the Test Range through
## the ways of moving where the hooks bend a body most, and films each
## twice: with the joint limits only watching ("before", the pose as the
## clips and hooks leave it) and keeping the body in its range ("after",
## `JointLimits`). Saves a sheet per gun, `joint_limits/<gun>.png`: a row
## per move, each view before then after, and prints the worst clamp of
## each move. `guns=` picks the guns (default a rifle, a sidearm and a
## blade), `moves=` the moves by label with `_` for spaces, `views=` the
## views (`side`, three-quarters ahead on the gun side; `back`, behind on
## the off-hand side; `first`, from the eyes).

const GUNS := ["rifle_carbine", "pistol_service", "blade_scrap"]
const VIEWS := ["side", "first"]
## [label, velocity in walk speeds (x right, z back), sprint, trigger, aim, crouch]
const MOVES := [
	["stood", Vector3.ZERO, false, false, false, false],
	["walk", Vector3(0, 0, -0.4), false, false, false, false],
	["jog", Vector3(0, 0, -1), false, false, false, false],
	["strafe left", Vector3(-1, 0, 0), false, false, false, false],
	["backpedal", Vector3(0, 0, 1), false, false, false, false],
	["sprint", Vector3(0, 0, -1.6), true, false, false, false],
	["crouch walk", Vector3(0, 0, -0.5), false, false, false, true],
	["sights stood", Vector3.ZERO, false, false, true, false],
	["hip fire ahead", Vector3(0, 0, -1), false, true, false, false],
]
const SECONDS := 1.1
const CELL := Vector2i(360, 300)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var guns: Array = GUNS
	var moves: Array = MOVES
	var views: Array = VIEWS
	for arg in args:
		if arg.begins_with("guns="):
			guns = Array(arg.trim_prefix("guns=").split(","))
		elif arg.begins_with("moves="):
			var picked := Array(arg.trim_prefix("moves=").replace("_", " ").split(","))
			moves = MOVES.filter(func(m: Array) -> bool: return m[0] in picked)
		elif arg.begins_with("views="):
			views = Array(arg.trim_prefix("views=").split(","))
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("joint_limits"))
	for id: String in guns:
		var cells := {}
		for view: String in views:
			for kept: bool in [false, true]:
				await _film(v, id, view, kept, cells, moves)
		var columns: Array = []
		for view: String in views:
			columns.append_array(["%s before" % view, "%s after" % view])
		_sheet(cells, out_dir.path_join("joint_limits/%s.png" % id), moves, columns)
		print("saved joint_limits/%s.png" % id)


static func _film(v: Node, id: String, view: String, kept: bool, cells: Dictionary, moves: Array) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	var held: Weapon = null
	for i in p.weapons.size():
		if p.weapons[i].item_id == id:
			held = p.weapons[i]
			p.active_weapon_index = i
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await v._settle(40)
	p.set_physics_process(false)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
	controller.yaw = 1.57
	p.rotation.y = 1.57
	controller.pitch = -0.05
	p.cmd.pitch = controller.pitch
	p.cmd.yaw = controller.yaw
	var skin = p.get_node_or_null("Skin")
	var limits: JointLimits = skin.joint_limits if skin != null else null
	if limits != null:
		limits.clamp = kept
		limits.watch = true
	var cam := Camera3D.new()
	cam.fov = 45.0
	raid.add_child(cam)
	cam.current = view != "first"
	controller.camera.current = not cam.current
	var start := p.global_position
	for move: Array in moves:
		p.global_position = start
		var t := 0.0
		if limits != null:
			limits.reset_watch()
		while t < SECONDS:
			for i in p.weapons.size():
				if p.weapons[i] == held:
					p.active_weapon_index = i
			var speed := p.crouch_speed if move[5] else p.walk_speed
			p.velocity = p.global_basis * ((move[1] as Vector3) * speed)
			p.cmd.sprint = move[2]
			p.cmd.primary = move[3]
			p.cmd.secondary = move[4]
			p.cmd.crouch = move[5]
			p.crouched = move[5]
			p.crouch = move_toward(p.crouch, 1.0 if move[5] else 0.0, p.crouch_rate * v.get_process_delta_time())
			if held is Gun:
				(held as Gun)._aiming = move[4]
				if move[3]:
					(held as Gun).ammo_in_mag = maxi((held as Gun).ammo_in_mag, 5)
			var at := p.global_position + Vector3(0, 1.1 - 0.35 * p.crouch, 0)
			var from := Vector3(1.3, 0.15, -1.6) if view == "side" else Vector3(-1.4, 0.3, 1.3)
			cam.global_position = at + p.global_basis * from
			cam.look_at(at)
			await v.get_tree().process_frame
			var dt := v.get_process_delta_time()
			t += dt
			p.global_position += p.velocity * dt
			if t >= SECONDS:
				await RenderingServer.frame_post_draw
				cells["%s|%s %s" % [move[0], view, "after" if kept else "before"]] = v.get_viewport().get_texture().get_image()
		if limits != null and not kept:
			print("  %s, %s: worst clamp %s" % [id, move[0], str(limits.worst_of())])
	p.cmd.primary = false
	p.cmd.secondary = false
	controller.queue_free()
	raid.queue_free()
	await v._settle(3)


## One sheet: a row per move, a column per view (before, then after).
static func _sheet(cells: Dictionary, path: String, moves: Array, columns: Array) -> void:
	var sheet := Image.create(CELL.x * columns.size(), CELL.y * moves.size(), false, Image.FORMAT_RGB8)
	for r in moves.size():
		for c in columns.size():
			var key := "%s|%s" % [moves[r][0], columns[c]]
			if not cells.has(key):
				continue
			var img: Image = (cells[key] as Image).duplicate()
			img.convert(Image.FORMAT_RGB8)
			var want := float(CELL.x) / CELL.y
			var w := img.get_width()
			var h := img.get_height()
			var crop := Rect2i(0, 0, w, h)
			if float(w) / h > want:
				crop = Rect2i(int((w - h * want) / 2), 0, int(h * want), h)
			else:
				crop = Rect2i(0, int((h - w / want) / 2), w, int(w / want))
			var cut := img.get_region(crop)
			cut.resize(CELL.x, CELL.y)
			sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, CELL), Vector2i(c * CELL.x, r * CELL.y))
	sheet.save_png(path)
