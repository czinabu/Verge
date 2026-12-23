extends RefCounted
## `--concourse-walk-only`: the Concourse art slice's matched views, from the
## arrival ring at the spire's foot, up the north boulevard past the fountain,
## to the world gates. Every view is fixed in world space so a later capture
## of new art can shoot the same frames. No locals: the views are the place.
## Drawn on the "High" graphics pick, the one players get (a cloud machine's
## software renderer would start on "Lowest": no fog, bloom or bounce light).
## `--views a,b` shoots only those, `--settle 8` waits fewer frames a view.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	# `--launch` shows the release build's gates (`LaunchScope`).
	if "--launch" in args:
		Worlds.choose_offered(true)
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
	# Name, eye, aim.
	var views := [
		["01_arrival", Vector3(0, 1.7, -11.5), Vector3(0, 6, -185)],
		["02_spire_plaza", Vector3(-7, 1.7, -38), Vector3(0, 7, 0)],
		["03_boulevard", Vector3(4.5, 1.7, -58), Vector3(-1, 6, -185)],
		["04_fountain", Vector3(-9, 1.7, -84), Vector3(3, 4, -110)],
		["05_gates", Vector3(0, 1.7, -140), Vector3(0, 6, -185)],
		["06_gate_near", Vector3(-3, 1.7, -166), Vector3(-11, 5.5, -185)],
		["07_seat_podium", Vector3(-13, 1.7, -25), Vector3(-5, 1.2, -12)],
		["08_back_to_spire", Vector3(3, 1.7, -160), Vector3(0, 22, 0)],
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
		# From 40 m back first, as someone walking up would come: a model's
		# levels of detail hand over with some slack, and a camera set down
		# inside it from far off can find neither drawn.
		var eye: Vector3 = view[1]
		camera.look_at_from_position(eye + (eye - (view[2] as Vector3)).normalized() * 40.0, view[2])
		await v._settle(3)
		camera.look_at_from_position(view[1], view[2])
		await v._settle(settle)
		await v._shot(out_dir.path_join("concourse_%s.png" % view[0]))
		print("  %s: %d draw calls, %d primitives" % [view[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	raid.queue_free()
	await v._settle(2)
	if "--launch" in args:
		Worlds.choose_offered(false)
