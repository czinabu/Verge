extends RefCounted
## `--run-feel-only`, a mode `visual_check.gd` finds by itself: the run and
## the sprint on the Test Range, with a rifle slung and a jetpack on, frame
## by frame from the side and from behind, to see the hop and what the back
## carries (`Locomotion` "settle", `tests/run_feel_tests.gd`).
##
##   visual_check.tscn -- <dir> --run-feel-only [--tag now] [--unsettled]
##
## saves `<dir>/run_feel/<tag>/<gait>_<view>_<nn>.png`, a frame every other
## tick at 60 a second. `--unsettled` keeps the clips' whole bounce, sway
## and flight (every settle share at 1), the look before the settle.

const KIT := ["rifle_carbine", "jetpack_mk1"]
const SIZE := Vector2i(360, 400)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := "now"
	var at := args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = args[at + 1]
	var dir := out_dir.path_join("run_feel").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, KIT)
	await v._settle(20)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	p.set_physics_process(false)
	var skin: Node = p.get_node("Skin")
	if "--unsettled" in args and skin.locomotion:
		var loco: Object = skin.locomotion
		for share in ["settle_bounce", "settle_bounce_sprint", "settle_flight", "settle_flight_sprint",
				"settle_trunk", "settle_trunk_sprint", "settle_reach", "settle_knee_from"]:
			loco.set(share, 1.0)
		loco.set("settle_hips_follow", 0.0)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 38.0
	await v._settle(30)
	for gait: String in ["jog", "sprint"]:
		p.velocity = -p.global_basis.z * (p.walk_speed if gait == "jog" else p.sprint_speed)
		await v._settle(60)
		print("run feel: ", gait)
		for view: String in ["side", "back"]:
			for i in 40:
				await v.get_tree().physics_frame
				await v.get_tree().physics_frame
				var base := p.global_position
				var offset := p.global_basis.x * 4.2 if view == "side" \
						else p.global_basis.z * 3.4 + p.global_basis.x * 1.6
				cam.global_position = base + offset + Vector3(0, 1.1, 0)
				cam.look_at(base + Vector3(0, 0.95, 0))
				await RenderingServer.frame_post_draw
				var frame := v.get_viewport().get_texture().get_image()
				var h := frame.get_height()
				var w := frame.get_width()
				var cut_w := SIZE.x * h / 720
				var cut_h := SIZE.y * h / 720
				var cut := frame.get_region(Rect2i(w / 2 - cut_w / 2, h / 2 - cut_h / 2, cut_w, cut_h))
				cut.resize(SIZE.x, SIZE.y)
				cut.save_png(dir.path_join("%s_%s_%02d.png" % [gait, view, i]))
		p.velocity = Vector3.ZERO
		await v._settle(30)
	print("run feel frames in ", dir)
	raid.queue_free()
