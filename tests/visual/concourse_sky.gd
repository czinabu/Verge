extends RefCounted
## `--concourse-sky-only`: the sky over the Concourse, from where people see
## it: at the rail toward the last of the sunset and away from it, on the plaza,
## looking up, and as high as a flier gets. Fixed in world space so a later capture
## shoots the same frames. Drawn on "High". `--views a,b` shoots only those,
## `--settle 8` waits fewer frames.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.social_world(), 5)
	if is_instance_valid(raid.player):
		raid.player.visible = false
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = maxf(1500.0, float(raid.map.get_meta("view_far", 1500.0)))
	raid.add_child(camera)
	camera.make_current()
	# Toward where the sun went down.
	var dusk := Vector3(0.57, 0, 0.82)
	# Name, eye, aim.
	var views := [
		["01_rail_dusk", dusk * 236.0 + Vector3(0, 1.7, 0), dusk * 600.0 + Vector3(0, 110, 0)],
		["02_rail_away", dusk * -236.0 + Vector3(0, 1.7, 0), dusk * -600.0 + Vector3(0, 110, 0)],
		["03_plaza", Vector3(4.5, 1.7, -58), Vector3(-1, 34, -185)],
		["04_up", Vector3(-30, 1.7, -70), Vector3(-80, 110, -150)],
		["05_high", Vector3(0, 330, 0), Vector3(-300, 340, -260)],
		["06_high_dusk", Vector3(0, 330, 0), Vector3(300, 340, 260)],
	]
	var settle := 20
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
		camera.look_at_from_position(view[1], view[2])
		await v._settle(settle)
		await v._shot(out_dir.path_join("sky_%s.png" % view[0]))
	raid.queue_free()
	await v._settle(2)
