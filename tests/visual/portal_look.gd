extends RefCounted
## `--portal-look-only [--shots base,frostline,ashfront]`: the watch portal's
## matched views for its redesign, the same place, heading and destination
## each run, so a later build shoots the same frames. On the "High" pick.
##
## `--shots opening` saves the cut opening instead (`opening_NN.png`, NN how
## far in percent) and prints what an open portal adds in draw calls.
##
## Saves `1_to_ashfront_first.png` and `2_to_frostline_third.png` (the home
## base), `3_to_home_first.png` (out in Frostline's snow) and
## `4_to_concourse_third.png` (under Ashfront's sky).

const GameSettings := preload("res://core/settings/game_settings.gd")
const RangeShots := preload("res://tests/visual/range.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	for place: String in RangeShots._arg(args, "--shots", "base,frostline,ashfront").split(","):
		if place == "opening":
			await _base(v, out_dir, true)
		elif place == "base":
			await _base(v, out_dir)
		elif place == "frostline":
			await _world(v, out_dir, place, Portal.HOME, "3_to_home_first", false, 0.35, -0.3)
		else:
			await _world(v, out_dir, place, Portal.PLAZA, "4_to_concourse_third", true, -0.5, 0.0)


static func _base(v: Node, out_dir: String, opening := false) -> void:
	Profile.tour_on_reset = false
	Profile.reset()
	Profile.home_server = ""
	Profile.welcome_granted = true
	Profile.onboarding = preload("res://core/progression/onboarding.gd").finished()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.warm_server = false
	main.passage_warm_after = 100000.0
	v.add_child(main)
	await v._settle(60)
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	var base: HomeBase = main.base
	var view: PlayerController = main.controller
	var spot := base.war_portal_spot()
	if opening:
		base.open_shared_portal("ashfront", spot)
		var ring := base.portal
		view.view_mode = PlayerController.ViewMode.FIRST
		_stand(base.player, view, ring, 3.0, 0.75, false)
		# Held part open, however slowly the frames come.
		ring.set_unfold(100000.0)
		for part: int in [15, 35, 60, 80, 100]:
			ring.age = ring.unfold_time * part / 100.0
			await v._settle(20)
			await v._shot(out_dir.path_join("opening_%02d.png" % part))
		var with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		ring.visible = false
		await v._settle(5)
		await RenderingServer.frame_post_draw
		print("draw calls: ", with, " with the portal, ",
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " without")
		main.queue_free()
		await v._settle(5)
		return
	for shot: Array in [["1_to_ashfront_first", "ashfront", false, 0.0], ["2_to_frostline_third", "frostline", true, 0.75, 3.0]]:
		base.open_shared_portal(shot[1], spot)
		view.view_mode = PlayerController.ViewMode.THIRD if shot[2] else PlayerController.ViewMode.FIRST
		_stand(base.player, view, base.portal, shot[4] if shot.size() > 4 else 3.2, shot[3], shot[2])
		await v._settle(45)
		await v._shot(out_dir.path_join("%s.png" % shot[0]))
	main.queue_free()
	await v._settle(5)


static func _world(v: Node, out_dir: String, world_id: String, to: String, name: String,
		third: bool, round_by: float, heading: float) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	var kit: Array[String] = ["rifle_carbine", "blade_scrap", "plate_light", "helm_seeker"]
	raid.start(Worlds.get_world(world_id), 42, kit)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	# The quiet mood, held: the war's sky and fog change with the fighting.
	raid.war.intensity = 0.0
	raid.war.set("scale", 0.0)
	var p := raid.player
	var view := PlayerController.new()
	view.setup(p)
	raid.add_child(view)
	var hud := Hud.new()
	hud.setup(raid, view)
	raid.add_child(hud)
	await v._settle(60)
	var forward := -Basis(Vector3.UP, heading).z
	var ring := Portal.new()
	ring.destination = to
	ring.opener_name = p.display_name
	ring.signs_out = true
	raid.add_child(ring)
	ring.global_transform = Portal.spot(p.get_world_3d().direct_space_state, p.get_eye_position(), forward, p.global_position.y)
	# Unfolded and waiting for you.
	ring.age = ring.unfold_time + 1.0
	ring.tick(0.0)
	view.view_mode = PlayerController.ViewMode.THIRD if third else PlayerController.ViewMode.FIRST
	view.camera.make_current()
	_stand(p, view, ring, 3.2, round_by, third)
	await v._settle(45)
	await v._shot(out_dir.path_join("%s.png" % name))
	raid.queue_free()
	await v._settle(5)


## `back` metres in front of the ring, `round_by` radians round from square
## on. From behind the body it looks a little aside, so the body does not
## stand in front of the ring.
static func _stand(p: Actor, view: PlayerController, ring: Portal, back: float, round_by: float, third: bool) -> void:
	var toward := ring.global_basis.z.rotated(Vector3.UP, round_by)
	p.global_position = ring.global_position + toward * back + Vector3.UP * 0.05
	view.yaw = atan2(toward.x, toward.z) + (0.24 if third else 0.0)
	p.cmd.yaw = view.yaw
	view.pitch = -0.04
	p.cmd.pitch = view.pitch
