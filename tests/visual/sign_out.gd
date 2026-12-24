extends RefCounted
## `-- <output_dir> --sign-out-only [--view third] [--air] [--home]`, a mode
## `visual_check.gd` finds by itself. A solo sign-out ending on the Test
## Range (`Main._leave_by_portal`): the portal that opens in front of you and
## the way through it, one picture every few drawn frames until the lane has
## the view (`out_NN.png`). `--air` signs out off the ground, `--home`
## through a portal home opened on the watch.

const Settings := preload("res://core/settings/game_settings.gd")


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var tree := vc.get_tree()
	var third := args.find("--view") >= 0 and args.find("--view") + 1 < args.size() and args[args.find("--view") + 1] == "third"
	Settings.persist = false
	Profile.tour_on_reset = false
	Profile.reset()
	Profile.home_server = ""
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.warm_server = false
	vc.add_child(main)
	for i in 30:
		await tree.process_frame
	main.start_raid("range")
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 90_000 and (main.raid == null or main.raid.player == null
			or main._travelling or main._veil != null or Look.is_dressing()):
		await tree.process_frame
	var raid: Raid = main.raid
	if raid == null or raid.player == null:
		print("sign out: no world")
		return
	# Long enough to look at: the lane, and no base built after it.
	main.quick_trip = 600.0
	if third:
		main.controller.toggle_view()
	for i in 30:
		await tree.process_frame
	if args.has("--home"):
		print("sign out: portal home ", raid.open_portal(raid.player, Portal.HOME))
	else:
		raid.begin_sign_out(raid.player)
	var state := raid.state_for(raid.player)
	if state.sign_out_left < 0.0:
		print("sign out: refused")
		return
	state.sign_out_left = 0.3
	if args.has("--air"):
		raid.player.global_position.y += 12.0
	var shot := 0
	for i in 240:
		await RenderingServer.frame_post_draw
		if i % 4 == 0 or main._veil != null:
			vc.get_viewport().get_texture().get_image().save_png(out_dir.path_join("out_%02d.png" % shot))
			shot += 1
		if main._travelling:
			break
	print("sign out: %d pictures, travelling %s" % [shot, main._travelling])
	main.queue_free()
