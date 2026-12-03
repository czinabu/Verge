extends RefCounted
## `--gun-stances-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --gun-stances-only [guns=a,b] [moves=a,b] [views=a,b] [gif]`
## (run it with `--fixed-fps 60` for smooth frames) holds each gun
## through every way of moving on foot (stood, a jog every way, a sprint,
## crouched, in the sights stood and on the move, shooting from the hip on
## the move) and saves a sheet per gun, `gun_stances/<gun>.png`: a row per
## move, from outside at three-quarters ahead on the gun side, from behind
## the way the third-person camera sees it, and from the eyes. With `gif`
## every other frame is saved too, under `gun_stances/<gun>/<view>/`.
## `guns=` picks the guns (default: a rifle, a sidearm, a marksman rifle,
## the Storm Cannon and the Helion), `moves=` the moves by label with `_`
## for spaces (`moves=strafe_left,sights_strafe`), `views=` the views
## (`front`, square in front on the chest, is there too, not by default),
## `world=` the world (default Ashfront; `world=range` loads in a moment).

const GUNS := ["rifle_carbine", "pistol_service", "dmr_longshot", "power_storm_cannon", "power_helion"]
const VIEWS := ["side", "third", "first"]
## [label, velocity in walk speeds (x right, z back), sprint, trigger, aim, crouch]
const MOVES := [
	["stood", Vector3.ZERO, false, false, false, false],
	["jog ahead", Vector3(0, 0, -1), false, false, false, false],
	["strafe left", Vector3(-1, 0, 0), false, false, false, false],
	["strafe right", Vector3(1, 0, 0), false, false, false, false],
	["backpedal", Vector3(0, 0, 1), false, false, false, false],
	["ahead left", Vector3(-0.7, 0, -0.7), false, false, false, false],
	["sprint", Vector3(0, 0, -1.6), true, false, false, false],
	["crouch walk", Vector3(0, 0, -0.5), false, false, false, true],
	["sights stood", Vector3.ZERO, false, false, true, false],
	["sights ahead", Vector3(0, 0, -0.55), false, false, true, false],
	["sights strafe", Vector3(0.55, 0, 0), false, false, true, false],
	["sights back", Vector3(0, 0, 0.55), false, false, true, false],
	["hip fire left", Vector3(-1, 0, 0), false, true, false, false],
	["hip fire back", Vector3(0, 0, 1), false, true, false, false],
]
const SECONDS := 1.1
const CELL := Vector2i(400, 300)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var guns: Array = GUNS
	var gif := false
	var moves: Array = MOVES
	var views: Array = VIEWS
	var world := "ashfront"
	for arg in args:
		if arg.begins_with("guns="):
			guns = Array(arg.trim_prefix("guns=").split(","))
		elif arg.begins_with("moves="):
			var picked := Array(arg.trim_prefix("moves=").replace("_", " ").split(","))
			moves = MOVES.filter(func(m: Array) -> bool: return m[0] in picked)
		elif arg.begins_with("views="):
			views = Array(arg.trim_prefix("views=").split(","))
		elif arg.begins_with("world="):
			world = arg.trim_prefix("world=")
		elif arg == "gif":
			gif = true
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("gun_stances"))
	for id: String in guns:
		var cells := {}
		for view: String in views:
			await _film(v, out_dir, id, view, gif, cells, moves, world)
		_sheet(cells, out_dir.path_join("gun_stances/%s.png" % id), moves, views)
		print("saved gun_stances/%s.png" % id)


static func _film(v: Node, out_dir: String, id: String, view: String, gif: bool, cells: Dictionary, moves: Array,
		world: String) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world(world), 42, [id, "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun and p.weapons[i].item_id == id:
			gun = p.weapons[i]
			p.active_weapon_index = i
	if gun == null:
		push_warning("gun_stances: no %s" % id)
		raid.queue_free()
		return
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await v._settle(40)
	p.set_physics_process(false)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
	# Along open ground (as `camera_tests.gd` runs).
	controller.yaw = 1.57
	p.rotation.y = 1.57
	controller.pitch = -0.05
	p.cmd.pitch = controller.pitch
	p.cmd.yaw = controller.yaw
	var cam := Camera3D.new()
	cam.fov = 45.0
	raid.add_child(cam)
	cam.current = view in ["side", "front"]
	controller.camera.current = not cam.current
	var frames_dir := out_dir.path_join("gun_stances/%s/%s" % [id, view])
	if gif:
		DirAccess.make_dir_recursive_absolute(frames_dir)
	var frame := 0
	var tick := 0
	var start := p.global_position
	for move: Array in moves:
		# Each move from the same spot, on open flat ground.
		p.global_position = start
		var t := 0.0
		while t < SECONDS:
			for i in p.weapons.size():
				if p.weapons[i] == gun:
					p.active_weapon_index = i
			var speed := p.crouch_speed if move[5] else p.walk_speed
			p.velocity = p.global_basis * ((move[1] as Vector3) * speed)
			p.cmd.sprint = move[2]
			p.cmd.primary = move[3]
			p.cmd.secondary = move[4]
			p.cmd.crouch = move[5]
			p.crouched = move[5]
			p.crouch = move_toward(p.crouch, 1.0 if move[5] else 0.0, p.crouch_rate * v.get_process_delta_time())
			gun._aiming = move[4]
			if move[3]:
				gun.ammo_in_mag = maxi(gun.ammo_in_mag, 5)
			var at := p.global_position + Vector3(0, 1.2 - 0.35 * p.crouch, 0)
			# From three-quarters ahead on the gun side, or square in front
			# and close on the chest ("front", not in the default sheet).
			cam.global_position = at + p.global_basis * (Vector3(0.0, 0.1, -1.5) if view == "front" else Vector3(1.3, 0.15, -1.6))
			cam.look_at(at)
			await v.get_tree().process_frame
			var dt := v.get_process_delta_time()
			t += dt
			# Moved by hand while physics is off, so the stride runs.
			p.global_position += p.velocity * dt
			tick += 1
			var last := t >= SECONDS
			if (gif and tick % 2 == 0) or last:
				await RenderingServer.frame_post_draw
				var img := v.get_viewport().get_texture().get_image()
				if gif and tick % 2 == 0:
					var small := img.duplicate() as Image
					small.resize(img.get_width() / 2, img.get_height() / 2)
					small.save_png(frames_dir.path_join("%04d.png" % frame))
					frame += 1
				if last:
					cells["%s|%s" % [move[0], view]] = img
	p.cmd.primary = false
	p.cmd.secondary = false
	controller.queue_free()
	raid.queue_free()
	await v._settle(3)


## One sheet: a row per move, a column per view.
static func _sheet(cells: Dictionary, path: String, moves: Array, views: Array) -> void:
	var sheet := Image.create(CELL.x * views.size(), CELL.y * moves.size(), false, Image.FORMAT_RGB8)
	for r in moves.size():
		for c in views.size():
			var key := "%s|%s" % [moves[r][0], views[c]]
			if not cells.has(key):
				continue
			var img: Image = (cells[key] as Image).duplicate()
			img.convert(Image.FORMAT_RGB8)
			# Cropped to the cell's shape about the middle, then scaled.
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
