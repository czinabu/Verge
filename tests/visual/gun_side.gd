extends RefCounted
## `--gun-side-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --gun-side-only` (run with `--fixed-fps 60`) shoots how a
## drawn gun is held flying and riding: lowered at the side in one hand out
## of a fight (`ActorSkin.side_hold`), raised when aiming. One sheet a gun
## (`gun_side_<gun>.png`), a row a state, from the side, behind and in first
## person.

const GUNS := ["rifle_carbine", "pistol_service"]
## Each state: a label, the rig (or a vehicle), how many ticks the controls
## run, and whether aim is held at the end.
const STATES := [
	["jets up", "jetpack_mk1", "up", false],
	["hover, aiming", "jetpack_mk1", "hover", true],
	["jet cruise", "jetpack_mk1", "cruise", false],
	["boots flight", "boots_thruster", "boots", false],
	["wings glide", "wings_glide", "glide", false],
	["riding", "bike_raider", "ride", false],
	["riding, aiming", "bike_raider", "ride", true],
	["pillion", "bike_raider", "pillion", false],
]
const CELL := Vector2i(360, 400)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var only := ""
	var at := args.find("--gun")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1]
	for gun: String in GUNS:
		if only != "" and only != gun:
			continue
		if not ItemDB.has_item(gun):
			print("no item ", gun)
			continue
		var sheet := Image.create(3 * CELL.x, STATES.size() * CELL.y, false, Image.FORMAT_RGBA8)
		for row in STATES.size():
			await _state(v, sheet, row, gun)
		sheet.save_png(out_dir.path_join("gun_side_%s.png" % gun))
		print("saved gun_side_%s.png" % gun)


static func _state(v: Node, sheet: Image, row: int, gun: String) -> void:
	var spec: Array = STATES[row]
	var rig: String = spec[1]
	var riding := ItemDB.has_tag(rig, "vehicle")
	var kit := [gun, "frame_trooper"]
	if not riding:
		kit.append(rig)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, kit)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -300, 0)
	var p := raid.player
	p.protected_left = 0.0
	# The game's own camera, for the first-person column; the test flies.
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await v._settle(30)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST
	controller.ride_view = PlayerController.ViewMode.FIRST
	# A gate outpost locks weapons away (the drop-in can be inside one;
	# it locks only on the way in, so once is enough).
	p.weapons_locked = false
	# Drawn by hand, as the ride sheet does: the kit starts holstered.
	for i in p.weapons.size():
		if p.weapons[i] is Gun:
			p.active_weapon_index = i
			break
	p._refresh_weapon_visuals()
	await v._settle(40)
	p.global_position += Vector3(0, 30.0, 0)
	var deck: StaticBody3D = null
	if riding or spec[2] == "boots":
		deck = _deck(raid, p.global_position)
	p.velocity = Vector3.ZERO
	p.cmd.yaw = p.rotation.y
	p.cmd.pitch = 0.0
	var aim: bool = spec[3]
	if riding:
		var bike: Node3D = raid.spawn_vehicle(rig, p.global_position + Vector3(0, 0.3, 0), p.rotation.y)
		await v._settle(10)
		if spec[2] == "pillion":
			var rider: Actor = raid.spawn_bot("Rider", p.global_position + Vector3(-2, 0.3, 0), 7, false, "tide", 0)
			if rider.has_node("Brain"):
				rider.get_node("Brain").set_physics_process(false)
			await v._settle(5)
			bike.mount(rider)
			rider.set_physics_process(false)
			bike.mount(p, true, 0)
		else:
			bike.mount(p)
		p.cmd.yaw = bike.global_rotation.y
		for tick in 90:
			p.cmd.secondary = aim and tick > 30
			p.cmd.primary = false
			await v.get_tree().physics_frame
			await v.get_tree().process_frame
	else:
		for tick in 150:
			_controls(p.cmd, spec[2], tick)
			p.cmd.secondary = p.cmd.secondary or (aim and tick > 60)
			p.cmd.aim_dir = -p.global_basis.z
			await v.get_tree().physics_frame
			await v.get_tree().process_frame
	var cam := Camera3D.new()
	cam.fov = 45.0
	raid.add_child(cam)
	var skin: Node3D = p.get_node("Skin")
	for c in 3:
		var mid := p.global_position + p.global_basis.y * 1.0
		if c < 2:
			cam.make_current()
		if c == 0:
			cam.cull_mask = 0xFFFFF
			cam.fov = 40.0
			cam.global_position = mid + p.global_basis.x * 4.2 + Vector3(0, 0.4, 0)
			cam.look_at(mid)
		elif c == 1:
			cam.global_position = mid + (p.global_basis.z * 3.6 - p.global_basis.x * 1.6) + Vector3(0, 1.0, 0)
			cam.look_at(mid)
		else:
			# First person: the game's own camera, looking a little down.
			controller.yaw = p.cmd.yaw
			controller.pitch = -0.35
			p.cmd.pitch = -0.35
			controller.camera.make_current()
		await v.get_tree().process_frame
		await v.get_tree().process_frame
		await RenderingServer.frame_post_draw
		var frame := v.get_viewport().get_texture().get_image()
		var w := frame.get_width()
		var h := frame.get_height()
		var ch := h
		var cw := ch * CELL.x / CELL.y
		var cut := frame.get_region(Rect2i(w / 2 - cw / 2, 0, cw, ch))
		cut.resize(CELL.x, CELL.y)
		cut.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, CELL), Vector2i(c * CELL.x, row * CELL.y))
		if c == 0:
			var held: Weapon = p.get_active_weapon()
			print("%s %s: drawn %s, side hold %.2f" % [gun, spec[0], held != null and held.visual != null and held.visual.visible,
					float(skin.call("side_hold")) if skin.has_method("side_hold") else -1.0])
	cam.queue_free()
	raid.queue_free()
	await v._settle(2)


static func _deck(raid: Raid, at: Vector3) -> StaticBody3D:
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(400, 1, 400)
	deck.add_child(shape)
	raid.add_child(deck)
	deck.global_position = at - Vector3(0, 0.5, 0)
	return deck


static func _controls(cmd: ActorCommand, kind: String, tick: int) -> void:
	cmd.jump_pressed = false
	cmd.sprint_pressed = false
	cmd.jump = false
	cmd.sprint = false
	cmd.secondary = false
	cmd.primary = false
	cmd.move = Vector2.ZERO
	match kind:
		"up":
			cmd.jump_pressed = tick == 10
			cmd.jump = tick >= 10
		"hover":
			cmd.secondary = tick >= 10
			cmd.jump_pressed = tick == 10
			cmd.jump = tick >= 10 and tick < 60
		"cruise":
			cmd.jump_pressed = tick == 10
			cmd.jump = tick >= 10 and tick < 60
			cmd.sprint = tick >= 60
			cmd.sprint_pressed = tick == 60
			if cmd.sprint:
				cmd.move = Vector2(0, 1.0)
		"boots":
			cmd.sprint = tick >= 5
			cmd.move = Vector2(0, 1.0)
			cmd.jump_pressed = tick == 40
			cmd.jump = cmd.jump_pressed
		"glide":
			cmd.jump = tick >= 15
