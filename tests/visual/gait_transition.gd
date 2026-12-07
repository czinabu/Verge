extends RefCounted
## `--gait-transition-only`, found by `visual_check.gd`: records real-physics
## `stand -> jog -> sprint -> jog -> stand` transitions on the Test Range
## from a smooth tracking side camera.
##
##   visual_check.tscn -- <dir> --gait-transition-only [--tag v4]

const SIZE := Vector2i(480, 440)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := "v4"
	var at := args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = args[at + 1]
	var dir := out_dir.path_join("gait_transition").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	await v._settle(20)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 34.0
	await v._settle(30)

	# Phases in physics frames (60 Hz, captured every 2nd tick = 30 fps):
	# [phase_label, physics_frames, move, sprint]
	var schedule := [
		["STAND", 24, Vector2.ZERO, false],
		["STAND -> JOG", 64, Vector2(0, 1), false],
		["JOG -> SPRINT", 64, Vector2(0, 1), true],
		["SPRINT -> JOG", 64, Vector2(0, 1), false],
		["JOG -> STAND", 56, Vector2.ZERO, false],
	]
	var frame_idx := 0
	var meta := []
	for step: Array in schedule:
		var label: String = step[0]
		var ticks: int = step[1]
		p.cmd.move = step[2]
		p.cmd.sprint = step[3]
		for k in ticks:
			await v.get_tree().physics_frame
			if k % 2 != 0:
				continue
			await v.get_tree().process_frame
			var base := p.get_global_transform_interpolated().origin
			cam.global_position = base + p.global_basis.x * 4.7 + Vector3(0, 1.0, 0)
			cam.look_at(base + Vector3(0, 0.95, 0))
			await RenderingServer.frame_post_draw
			var frame := v.get_viewport().get_texture().get_image()
			var h := frame.get_height()
			var w := frame.get_width()
			var cut_w := SIZE.x * h / 720
			var cut_h := SIZE.y * h / 720
			var cut := frame.get_region(Rect2i(w / 2 - cut_w / 2, h / 2 - cut_h / 2, cut_w, cut_h))
			cut.resize(SIZE.x, SIZE.y)
			var fname := "trans_%03d.png" % frame_idx
			cut.save_png(dir.path_join(fname))
			var speed := Vector2(p.velocity.x, p.velocity.z).length()
			meta.append("%s|%s|%.1f" % [fname, label, speed])
			frame_idx += 1
	FileAccess.open(dir.path_join("frames.txt"), FileAccess.WRITE).store_string("\n".join(meta))
	print("gait transition frames (%d) in %s" % [frame_idx, dir])
	raid.queue_free()
	await v._settle(5)
