extends RefCounted
## `--approach-only`, a mode `visual_check.gd` finds by itself. Ashfront's
## approach cover (`map.gd` `_add_approach_cover`): a smoke screen from
## behind a crouching body's height, looking along a sap, and the field
## from where a player drops in, toward the middle, with the wrecks and
## barricades dropped into the open ground.


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.visible = false
	raid.player.visible = false
	var map: Node3D = raid.map
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 3000.0
	raid.add_child(camera)
	camera.make_current()
	var ground := func(at: Vector2) -> float: return float(map.call("ground_height", at.x, at.y))
	var screens: Array = map.get("_screens")
	for k in mini(2, screens.size()):
		var foot: Vector3 = screens[k][0]
		var flat := Vector2(foot.x, foot.z)
		var from := flat - flat.normalized() * 22.0
		camera.look_at_from_position(Vector3(from.x, ground.call(from) + 1.2, from.y), foot + Vector3(0, 2.0, 0))
		await v._settle(90)
		await v._shot(out_dir.path_join("approach_smoke_%d.png" % k))
	var saps: Array = map.get("_saps")
	if not saps.is_empty():
		var line: PackedVector2Array = saps[0]
		var a := line[0]
		var b := line[1]
		var from := a - (b - a).normalized() * 3.0
		camera.look_at_from_position(Vector3(from.x, ground.call(from) + 1.7, from.y),
				Vector3(b.x, ground.call(b) + 0.5, b.y))
		await v._settle(40)
		await v._shot(out_dir.path_join("approach_sap.png"))
	for k in 3:
		var dir := Vector2.from_angle(TAU * (k * 4 + 0.5) / 12.0)
		var from := dir * 230.0
		var to := dir * 120.0
		camera.look_at_from_position(Vector3(from.x, ground.call(from) + 1.7, from.y),
				Vector3(to.x, ground.call(to) + 1.0, to.y))
		await v._settle(40)
		await v._shot(out_dir.path_join("approach_field_%d.png" % k))
	var high := Vector2(-60, -200)
	camera.look_at_from_position(Vector3(high.x, ground.call(high) + 45.0, high.y), Vector3(0, 0, -80))
	await v._settle(40)
	await v._shot(out_dir.path_join("approach_high.png"))
	raid.queue_free()
