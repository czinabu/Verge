extends RefCounted
## `--gait-draft-only`, a mode `visual_check.gd` finds by itself: the jog and
## the sprint on the Test Range, side on and from the front, empty-handed
## and with a rifle carried, frame by frame for a review GIF of the run
## cycles (`tools/blender/clips/gait.py`, docs/systems/bodies-and-animation.md).
##
##   visual_check.tscn -- <dir> --gait-draft-only [--tag now] [--kit bare|rifle|both]
##
## saves `<dir>/gait_draft/<tag>/<kit>_<gait>_<view>_<nn>.png`, a frame every
## other tick at 60 a second, about two cycles of each gait.

const KITS := {"bare": [], "rifle": ["rifle_carbine"]}
const SIZE := Vector2i(400, 440)
const FRAMES := 36


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := "now"
	var at := args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = args[at + 1]
	var kits: Array = ["bare", "rifle"]
	at = args.find("--kit")
	if at >= 0 and at + 1 < args.size() and args[at + 1] != "both":
		kits = [args[at + 1]]
	var dir := out_dir.path_join("gait_draft").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	for kit: String in kits:
		await _shoot_kit(v, dir, kit)
	print("gait draft frames in ", dir)


static func _shoot_kit(v: Node, dir: String, kit: String) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, KITS[kit])
	await v._settle(20)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	p.set_physics_process(false)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 34.0
	await v._settle(30)
	for gait: String in ["jog", "sprint"]:
		p.velocity = -p.global_basis.z * (p.walk_speed if gait == "jog" else p.sprint_speed)
		await v._settle(60)
		for view: String in ["side", "front"]:
			for i in FRAMES:
				await v.get_tree().physics_frame
				await v.get_tree().physics_frame
				var base := p.global_position
				var offset := p.global_basis.x * 4.6 if view == "side" \
						else -p.global_basis.z * 4.6 + p.global_basis.x * 0.4
				cam.global_position = base + offset + Vector3(0, 1.0, 0)
				cam.look_at(base + Vector3(0, 0.95, 0))
				await RenderingServer.frame_post_draw
				var frame := v.get_viewport().get_texture().get_image()
				var h := frame.get_height()
				var w := frame.get_width()
				var cut_w := SIZE.x * h / 720
				var cut_h := SIZE.y * h / 720
				var cut := frame.get_region(Rect2i(w / 2 - cut_w / 2, h / 2 - cut_h / 2, cut_w, cut_h))
				cut.resize(SIZE.x, SIZE.y)
				cut.save_png(dir.path_join("%s_%s_%s_%02d.png" % [kit, gait, view, i]))
		p.velocity = Vector3.ZERO
		await v._settle(30)
	raid.queue_free()
	await v._settle(5)
