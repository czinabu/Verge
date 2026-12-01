extends RefCounted
## `--ads_armor-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --ads_armor-only [gun=<id>] [frame=<id>]` aims down the
## sights in first person in armor, standing and then walking, and saves
## every fourth frame under `ads_armor/`. It prints each frame's eye relief
## (how far the arms' reach pulled the gun back, `ActionPose.relief_now`),
## so a gun that jumps toward the eye, and the armor it shows, can be seen.


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var gun_id := "rifle_carbine"
	var frame_id := "frame_bulwark"
	for arg in args:
		if arg.begins_with("gun="):
			gun_id = arg.substr(4)
		elif arg.begins_with("frame="):
			frame_id = arg.substr(6)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, [gun_id, frame_id])
	for bot_now in raid.bots:
		bot_now.get_node("Brain").set_physics_process(false)
		bot_now.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	raid.zone_rules = false
	p.weapons_locked = false
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await v._settle(30)
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun:
			gun = p.weapons[i]
			p._draw_weapon(i)
			break
	if gun == null:
		push_error("ads_armor: no gun in the kit")
		raid.queue_free()
		return
	await v._settle(20)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST
	controller.camera.current = true
	controller.yaw = v.open_heading(p, 60.0) if v.has_method("open_heading") else controller.yaw
	controller.pitch = -0.03
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("ads_armor"))
	var pose := ActionPose.of(p)
	var shot := 0
	var reliefs: Array[float] = []
	for tick in 240:
		p.cmd.yaw = controller.yaw
		p.cmd.pitch = controller.pitch
		p.weapons_locked = false
		p.cmd.secondary = true
		gun._aiming = true
		gun._aim_in = 1.0
		p.cmd.move = Vector2(0.0, 1.0) if tick >= 120 else Vector2.ZERO
		await RenderingServer.frame_post_draw
		if tick < 40:
			continue
		reliefs.append(pose.relief_now)
		if tick % 4 == 0:
			var frame := v.get_viewport().get_texture().get_image()
			frame.resize(640, 360)
			frame.save_png(out_dir.path_join("ads_armor/%03d.png" % shot))
			shot += 1
	var least := 99.0
	var most := -99.0
	var jump := 0.0
	for k in reliefs.size():
		least = minf(least, reliefs[k])
		most = maxf(most, reliefs[k])
		if k > 0:
			jump = maxf(jump, absf(reliefs[k] - reliefs[k - 1]))
	print("ads_armor %s in %s: relief %.3f to %.3f m, largest frame-to-frame change %.3f m" % [gun_id, frame_id, least, most, jump])
	print("saved %d frames to ads_armor/" % shot)
	raid.queue_free()
