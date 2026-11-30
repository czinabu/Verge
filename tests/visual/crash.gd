extends RefCounted
## `--crash-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --crash-only` drives a vehicle flat out into a wall with
## the real controls and shoots the moment of the crash, frame by frame, in
## first and third person (`CRASH_VEHICLE=<item id>`, default the Scrapper),
## then drops it from a height onto open ground. Each run is a sheet:
## crash_first.png, crash_third.png, crash_drop.png.

const FRAMES := 20
## Past the first few frames of the crash, one frame in this many is kept.
const STEP_AFTER := 6
const CELL := Vector2i(360, 200)


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var id := OS.get_environment("CRASH_VEHICLE")
	if id == "" or not ItemDB.has_tag(id, "vehicle"):
		id = "bike_scrapper"
	for view in [PlayerController.ViewMode.FIRST, PlayerController.ViewMode.THIRD]:
		await _run(v, out_dir, id, view, false)
	await _run(v, out_dir, id, PlayerController.ViewMode.THIRD, true)


static func _run(v: Node, out_dir: String, id: String, view: int, drop: bool) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	for bot in raid.bots:
		bot.queue_free()
	raid.bots.clear()
	var player := raid.player
	player.health.max_health = 100000.0
	player.health.health = 100000.0
	await v._settle(10)
	# A long flat deck well above the map, a wall across its far end.
	var at := player.global_position + Vector3(0, 60, 0)
	_block(raid, Vector3(60, 1, 400), at - Vector3(0, 0.5, 0))
	if not drop:
		_block(raid, Vector3(30, 6, 2), at + Vector3(0, 3, -150))
	var spawn := at + Vector3(0, 0.3, 40) if not drop else at + Vector3(0, 60.0, 0)
	var ride: Node3D = raid.spawn_vehicle(id, spawn, 0.0)
	await v._settle(20)
	player.global_position = ride.global_position + Vector3(-2, 0, 0)
	await v._settle(2)
	ride.mount(player)
	var controller := PlayerController.new()
	controller.setup(player)
	raid.add_child(controller)
	controller.yaw = ride.heading
	controller.pitch = -0.08
	controller.ride_view = view
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# One physics tick a drawn frame, however slow the drawing: the crash
	# is caught frame by frame, in slow motion, never skipped over.
	var steps := Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 1
	await v._settle(30)
	var count: int = ride.crash_count
	var frames: Array[Image] = []
	var tail := FRAMES
	if not drop:
		Input.action_press("move_forward")
		Input.action_press("sprint")
	var waited := 0
	var since := 0
	# Keep the last few frames before the crash, then the ones after it.
	while tail > 0 and waited < 1200:
		waited += 1
		await RenderingServer.frame_post_draw
		var crashed: bool = ride.crash_count != count
		if crashed:
			since += 1
		# After the crash, every few frames, to see the second or two after.
		if crashed and since > 6 and since % STEP_AFTER != 0:
			continue
		var frame := v.get_viewport().get_texture().get_image()
		frame.resize(CELL.x, CELL.y)
		frames.append(frame)
		if crashed:
			tail -= 1
		elif frames.size() > 4:
			frames.pop_front()
	Input.action_release("move_forward")
	Input.action_release("sprint")
	print("crash: %s %s speed now %.1f, strength %.2f, health %.0f/%.0f, crashes %d" % [id,
			"drop" if drop else ("first" if view == PlayerController.ViewMode.FIRST else "third"),
			ride.speed, ride.crash_strength, ride.health, ride.max_health, ride.crash_count - count])
	var sheet := Image.create(CELL.x * 6, CELL.y * ceili(frames.size() / 6.0), false, Image.FORMAT_RGBA8)
	for i in frames.size():
		frames[i].convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frames[i], Rect2i(Vector2i.ZERO, CELL), Vector2i(i % 6 * CELL.x, i / 6 * CELL.y))
	var name := "crash_drop.png" if drop else ("crash_first.png" if view == PlayerController.ViewMode.FIRST else "crash_third.png")
	sheet.save_png(out_dir.path_join(name))
	print("saved ", name)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.max_physics_steps_per_frame = steps
	raid.queue_free()
	await v._settle(5)


static func _block(raid: Node, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	body.add_child(mesh)
	raid.add_child(body)
	body.global_position = at
