extends RefCounted
## `--frost-walk-only`: the art slice's matched views, from the watch
## portal's exit at the river mouth to the Mouth Beacon (the first amber
## beacon), with the first heater hut on the east shelf as the landmark.
## Every view is fixed in world space so a later capture of new art can
## shoot the same frames. `--walk` adds the walk itself as numbered frames.

const FrostMap := preload("res://worlds/frostline/map.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 42)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.visible = false
	raid.player.visible = false
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 2500.0
	raid.add_child(camera)
	camera.make_current()
	var ground := func(p: Vector2) -> float: return float(raid.map.call("ground_height", p.x, p.y))
	var mid := func(z: float) -> float: return FrostMap.centre(z)
	var exit := Vector2(mid.call(273.0), 273.0)
	var beacon := Vector2(mid.call(232.0) - 22.0, 232.0)
	var hut := FrostMap.shelf_point(205.0, 1.0)
	var toward := (beacon - exit).normalized()
	var at3 := func(p: Vector2, up: float) -> Vector3: return Vector3(p.x, ground.call(p) + up, p.y)
	# Name, eye, eye height, aim, aim height.
	var views := [
		["01_portal_exit", exit, 1.7, beacon, 3.0],
		["02_camp", exit + toward * 16.0, 1.7, beacon, 3.0],
		["03_beacon_near", beacon - toward * 12.0, 1.7, beacon, 4.0],
		["04_beacon_to_hut", beacon + Vector2(3.0, 0.0), 1.7, hut, 2.0],
		["05_hut_front", hut + Vector2(-4.5, 2.5), 1.7, hut, 1.6],
		["05b_hut_from_floor", Vector2(mid.call(212.0) + 55.0, 212.0), 1.7, hut, 2.5],
		["05c_hut_side", hut + Vector2(-7.0, 9.0), 1.7, hut + Vector2(-2.0, 0.0), 3.4],
		["05d_foot_of_hut", hut + Vector2(-30.0, 14.0), 1.7, hut + Vector2(-9.0, 0.0), 5.0],
		["06_west_wall", beacon + Vector2(-4.0, 0.0), 1.7, Vector2(mid.call(225.0) - 90.0, 225.0), 6.0],
		["07_east_wall", beacon + Vector2(10.0, -6.0), 1.7, Vector2(mid.call(215.0) + 82.0, 210.0), 6.0],
		["08_back_to_exit", beacon + Vector2(2.0, -4.0), 1.7, exit, 1.5],
		["09_high", Vector2(mid.call(284.0) + 10.0, 284.0), 38.0, Vector2(mid.call(220.0), 220.0), 0.0],
	]
	# `--settle 8` waits fewer frames a view: enough for a draft.
	var settle := 40
	var at_settle := args.find("--settle")
	if at_settle >= 0 and at_settle + 1 < args.size():
		settle = int(args[at_settle + 1])
	var only := PackedStringArray()
	var at_views := args.find("--views")
	if at_views >= 0 and at_views + 1 < args.size():
		only = args[at_views + 1].split(",")
	for view: Array in views:
		if not only.is_empty() and not only.has(view[0]):
			continue
		camera.look_at_from_position(at3.call(view[1], view[2]), at3.call(view[3], view[4]))
		await v._settle(settle)
		await v._shot(out_dir.path_join("frost_%s.png" % view[0]))
	if not "--no-third" in args:
		await _third(v, raid, camera, at3, exit, beacon, toward, out_dir)
	if "--walk" in args:
		await _walk(v, camera, at3, exit, beacon, hut, toward, out_dir)
	raid.queue_free()


static func _third(v: Node, raid: Raid, camera: Camera3D, at3: Callable, exit: Vector2, beacon: Vector2, toward: Vector2, out_dir: String) -> void:
	# Third person: the body halfway along the walk, over its shoulder.
	var half := exit.lerp(beacon, 0.55)
	var feet: Vector3 = at3.call(half, 0.0)
	raid.player.global_position = feet + Vector3(0, 0.1, 0)
	raid.player.rotation.y = atan2(-toward.x, -toward.y)
	raid.player.visible = true
	var back := Vector3(-toward.x, 0.0, -toward.y)
	var side := Vector3(toward.y, 0.0, -toward.x) * -0.7
	camera.look_at_from_position(feet + back * 3.6 + side + Vector3(0, 2.2, 0),
			feet + Vector3(toward.x, 0, toward.y) * 20.0 + Vector3(0, 1.4, 0))
	await v._settle(40)
	await v._shot(out_dir.path_join("frost_10_third.png"))
	raid.player.visible = false


static func _walk(v: Node, camera: Camera3D, at3: Callable, exit: Vector2, beacon: Vector2, hut: Vector2, toward: Vector2, out_dir: String) -> void:
	# The walk at eye height, every 1.25 m, the eye's aim easing from
	# the beacon toward the hut on the last stretch.
	var steps := int(exit.distance_to(beacon) / 1.25)
	for i in steps + 1:
		var t := float(i) / steps
		var eye: Vector2 = exit.lerp(beacon - toward * 3.0, t)
		var bob := 0.04 * sin(i * PI)
		var aim: Vector3 = (at3.call(beacon, 3.0) as Vector3).lerp(at3.call(hut, 2.0), smoothstep(0.6, 1.0, t))
		camera.look_at_from_position(at3.call(eye, 1.7 + bob), aim)
		await v._settle(3)
		await v._shot(out_dir.path_join("walk_%03d.png" % i))
