extends RefCounted
## `-- <output_dir> --portal-ring-only [--view third] [--to <world id>|plaza]`,
## a mode `visual_check.gd` finds by itself. Walking into a squad portal in
## the home base (`Main.walk_through_portal`): the ring standing open, then
## one picture a drawn frame from the step in until the lane has the view
## (`ring_in_NN.png`), and the base's door from a few steps back
## (`ring_door.png`).

const Settings := preload("res://core/settings/game_settings.gd")

static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var tree := vc.get_tree()
	var third := args.find("--view") >= 0 and args.find("--view") + 1 < args.size() and args[args.find("--view") + 1] == "third"
	var to := args[args.find("--to") + 1] if args.find("--to") >= 0 and args.find("--to") + 1 < args.size() else "ashfront"
	Settings.persist = false
	Settings.set_value("graphics", Settings.GRAPHICS_HIGH)
	Profile.tour_on_reset = false
	Profile.reset()
	Profile.home_server = ""
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.warm_server = false
	# Long enough to look at: the lane, and no world built after it.
	main.quick_trip = 600.0
	vc.add_child(main)
	for i in 60:
		await tree.process_frame
	var base: HomeBase = main.base
	var view: PlayerController = main.controller
	if third:
		view.toggle_view()
	var stand := func(foot: Vector3, toward: Vector3, back: float) -> void:
		base.player.global_position = foot + toward * back + Vector3.UP * 0.05
		base.player.cmd.yaw = atan2(toward.x, toward.z)
		view.yaw = base.player.cmd.yaw
		view.pitch = 0.0
	var door := base.door
	stand.call(Vector3(door.global_position.x, base.global_position.y, door.global_position.z), door.global_basis.z, 3.4)
	for i in 30:
		await tree.process_frame
	await _shot(vc, out_dir, "ring_door")
	base.open_shared_portal(to, base.war_portal_spot())
	var foot := base.portal.global_position
	var toward := base.portal.global_basis.z
	stand.call(foot, toward, 1.6)
	for i in 40:
		await tree.process_frame
	await _shot(vc, out_dir, "ring_in_00")
	stand.call(foot, toward, 0.5)
	for i in range(1, 40):
		await _shot(vc, out_dir, "ring_in_%02d" % i)
		if main._travelling:
			break
	main.queue_free()


static func _shot(vc: Node, out_dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	vc.get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
