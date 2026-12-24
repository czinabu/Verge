extends RefCounted
## `--gait-draft-only`, a mode `visual_check.gd` finds by itself: the walk,
## the slow run, the jog, the sprint, the runs back and the diagonals on the Test Range, from the side, the front and the player's own
## eyes, empty-handed and with a weapon out, frame by frame for a review GIF
## of the run cycles (`tools/blender/clips/gait.py`,
## docs/systems/bodies-and-animation.md).
##
##   visual_check.tscn -- <dir> --gait-draft-only [--tag now]
##       [--kits bare,rifle,rifle_up,pistol,blade] [--gaits walk,slow,jog,sprint]
##       (also back, back_slow, back_walk, and ahead_left, ahead_right,
##       back_left and back_right, each with a _slow; ahead_left_cut and
##       ahead_right_cut come out of a strafe)
##       [--views side,front,quarter,first,third] [--frames 36]
##
## Add Godot's `--fixed-fps 60`: without it a busy machine skips poses between frames.
## "rifle_up" and "pistol_up" hold the gun raised, as in a fight; the rest
## carry it. Saves `<dir>/gait_draft/<tag>/<kit>_<gait>_<view>_<nn>.png`, a frame every
## other tick at 60 a second. The sprint's cycle is 14 of them, the jog's 18,
## the slow run's 22, the walk's 30.

const KITS := {"bare": [], "rifle": ["rifle_carbine"], "rifle_up": ["rifle_carbine"],
	"pistol": ["pistol_service"], "pistol_up": ["pistol_service"], "blade": ["blade_scrap"]}
## How fast each gait goes (m/s); the jog and the sprint are the player's own.
const PACES := {"walk": 1.5, "slow": 3.3, "back_walk": 1.5, "back_slow": 3.3,
	"ahead_left_slow": 3.3, "ahead_right_slow": 3.3, "back_left_slow": 3.3, "back_right_slow": 3.3}
## Which way a gait goes, in degrees to the left of the way the body faces;
## straight ahead when not named here.
const WAYS := {"back": 180.0, "back_slow": 180.0, "back_walk": 180.0,
	"ahead_left": 45.0, "ahead_right": -45.0, "ahead_left_cut": 45.0, "ahead_right_cut": -45.0, "back_left": 135.0, "back_right": -135.0,
	"ahead_left_slow": 45.0, "ahead_right_slow": -45.0, "back_left_slow": 135.0, "back_right_slow": -135.0}
## Gaits come into out of another way of going, without a stop: the heading before.
const FROM := {"ahead_left_cut": 90.0, "ahead_right_cut": -90.0}
const SIZE := Vector2i(400, 440)
## Where a camera beside the player stands: right, up, ahead (m).
const PLACES := {"side": Vector3(4.6, 1.0, 0.0), "front": Vector3(0.4, 1.0, 4.6), "quarter": Vector3(3.2, 1.3, 3.2)}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := _arg(args, "--tag", "now")
	var dir := out_dir.path_join("gait_draft").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	for kit: String in _arg(args, "--kits", "bare,rifle").split(",", false):
		await _shoot_kit(v, dir, kit, _arg(args, "--gaits", "jog,sprint").split(",", false),
				_arg(args, "--views", "side,front").split(",", false), int(_arg(args, "--frames", "36")))
	print("gait draft frames in ", dir)


static func _shoot_kit(v: Node, dir: String, kit: String, gaits: PackedStringArray, views: PackedStringArray, frames: int) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, KITS[kit])
	await v._settle(20)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	for i in p.weapons.size():
		if not (KITS[kit] as Array).is_empty() and p.weapons[i].item_id == KITS[kit][0]:
			p._draw_weapon(i)
	var controller: PlayerController = null
	if "first" in views or "third" in views:
		controller = PlayerController.new()
		controller.setup(p)
		raid.add_child(controller)
		controller.yaw = 0.0
		controller.set_physics_process(false)
	p.set_physics_process(false)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.fov = 34.0
	await v._settle(30)
	if kit.ends_with("_up"):
		# How long the skin keeps a gun raised after its last shot.
		p.get_node("Skin").set("_aim_left", 1000.0)
	for gait: String in gaits:
		if FROM.has(gait):
			RenderingServer.render_loop_enabled = false
			p.velocity = -p.global_basis.z.rotated(Vector3.UP, deg_to_rad(FROM[gait])) * p.walk_speed
			for i in 60:
				await v.get_tree().physics_frame
			RenderingServer.render_loop_enabled = true
		p.velocity = -p.global_basis.z.rotated(Vector3.UP, deg_to_rad(float(WAYS.get(gait, 0.0)))) * float(PACES.get(gait, p.sprint_speed if gait == "sprint" else p.walk_speed))
		for view: String in views:
			if PLACES.has(view):
				cam.make_current()
			else:
				controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
				controller.camera.make_current()
			# Nothing is drawn while the gait settles in, nor on the ticks
			# between the frames kept.
			RenderingServer.render_loop_enabled = false
			for i in 60:
				await v.get_tree().physics_frame
			for i in frames:
				RenderingServer.render_loop_enabled = false
				await v.get_tree().physics_frame
				RenderingServer.render_loop_enabled = true
				await v.get_tree().physics_frame
				if PLACES.has(view):
					var place: Vector3 = PLACES[view]
					cam.global_position = p.global_position + p.global_basis * Vector3(place.x, place.y, -place.z)
					cam.look_at(p.global_position + Vector3(0, 0.95, 0))
				await RenderingServer.frame_post_draw
				var frame: Image = v.get_viewport().get_texture().get_image()
				if PLACES.has(view):
					var h := frame.get_height()
					var w := frame.get_width()
					var cut_w := SIZE.x * h / 720
					frame = frame.get_region(Rect2i(w / 2 - cut_w / 2, h / 2 - SIZE.y * h / 1440, cut_w, SIZE.y * h / 720))
				frame.save_png(dir.path_join("%s_%s_%s_%02d.png" % [kit, gait, view, i]))
		p.velocity = Vector3.ZERO
		await v._settle(30)
	raid.queue_free()
	await v._settle(5)


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
