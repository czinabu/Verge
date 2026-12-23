extends RefCounted
## `--foe-melee-only`, a mode `visual_check.gd` finds by itself: films the
## blows of the enemies that fight up close (`tests/melee_foes.gd`), each
## built the way its world builds it, on the Test Range.
##
##   godot --fixed-fps 60 --path . res://tests/visual_check.tscn -- <dir> --foe-melee-only \
##       [foes=stalker,vanguard] [move=combo|light|chase|heavy|feint] [frames=130] [every=3] [from=side|front]
##
## Saves every third frame of each foe to `<dir>/<foe>_<move>_NNN.png` (20 a
## second for the game's speed). A row of them stands apart and is filmed one
## at a time; the camera keeps beside the body.

const MeleeFoes := preload("res://tests/melee_foes.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var foes := _arg(args, "foes", ",".join(MeleeFoes.ALL.keys())).split(",")
	var move := _arg(args, "move", "combo")
	var frames := int(_arg(args, "frames", "130"))
	var every := int(_arg(args, "every", "3"))
	var from := _arg(args, "from", "side")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	raid.far_detail_step = 1
	for bot: Variant in raid.bots:
		(bot as Actor).get_node("Brain").set_physics_process(false)
		(bot as Actor).global_position += Vector3(0, -200, 0)
	var home := raid.player.global_position
	raid.player.visible = false
	raid.player.global_position += Vector3(0, -200, 0)
	raid.player.set_physics_process(false)
	var cam := Camera3D.new()
	cam.fov = 36.0
	raid.add_child(cam)
	cam.current = true
	for foe: String in foes:
		var bot := MeleeFoes.build(foe)
		raid.add_child(bot)
		bot.global_position = home
		bot.protected_left = 0.0
		bot.max_stamina = 100000.0
		var tall := maxf(bot.stand_height, 1.3)
		RenderingServer.render_loop_enabled = false
		await v._settle(50)
		bot.cmd.secondary = false
		if move == "chase":
			bot.cmd.move = Vector2(0, 1)
			await v._settle(50)
		for i in frames:
			if i == 6 or (move in ["combo", "chase"] and i > 6 and (i - 6) % 45 == 0 and i < 110):
				match move:
					"heavy", "feint":
						bot.cmd.tertiary_pressed = true
					_:
						bot.cmd.primary_pressed = true
			if move == "feint":
				bot.cmd.secondary = i >= 14
			var at := bot.global_position + Vector3(0, tall * 0.5, -tall * 0.15)
			var away := Vector3(-1.0, 0.18, -0.25) if from == "side" else Vector3(-0.45, 0.2, -1.0)
			cam.look_at_from_position(at + away.normalized() * tall * 3.0, at)
			RenderingServer.render_loop_enabled = i % every == 0
			await v.get_tree().process_frame
			bot.cmd.clear_one_shots()
			if i % every == 0:
				await RenderingServer.frame_post_draw
				v.get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s_%03d.png" % [foe, move, i / every]))
		RenderingServer.render_loop_enabled = true
		bot.queue_free()
		await v._settle(2)
	raid.queue_free()


static func _arg(args: PackedStringArray, name: String, fallback: String) -> String:
	for arg in args:
		if arg.begins_with(name + "="):
			return arg.substr(name.length() + 1)
	return fallback
