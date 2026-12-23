extends RefCounted
## `--limb-shape-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --limb-shape-only [build=m] [top=<outfit>]` shoots a dressed
## body close up in the poses that bend and turn its joints furthest (`POSES`),
## one picture a pose, into `limb_shape.png`: whether the shoulders, elbows,
## forearms, hips and knees keep their thickness and nothing is wrung. Run it
## on two checkouts to compare them.

const CELL := Vector2i(480, 480)
## [clip set ("" the body's own clips), clip, seconds in, the bone looked at,
## from where (the body's own space, ahead is +Z, its right is -X), how far]
const POSES := [
	["fists", "Verge_Fists_Cross", 0.33, "UpperArm.R", Vector3(-0.6, 0.5, 1.0), 0.9],
	["", "Hit_Knockback", 0.07, "UpperArm.L", Vector3(0.6, 0.6, 1.0), 0.9],
	["sword", "Verge_Sword_Overhead", 0.13, "LowerArm.R", Vector3(-1.0, 0.2, 0.5), 0.8],
	["", "Run_Shoot", 0.53, "UpperArm.R", Vector3(-0.7, 0.3, 1.0), 0.9],
	["", "Kick_Right", 1.13, "UpperLeg.R", Vector3(-1.0, 0.1, 0.5), 1.2],
	["", "Slide_L", 0.73, "LowerLeg.R", Vector3(-0.7, 0.6, 1.0), 1.1],
	["", "Crouch_Left", 1.47, "LowerLeg.L", Vector3(1.0, 0.2, 0.5), 1.1],
	["", "Roll", 0.47, "UpperArm.L", Vector3(1.0, 0.4, 0.4), 1.2],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var build := "m"
	var top := "Spacesuit"
	for arg in args:
		if arg.begins_with("build="):
			build = arg.trim_prefix("build=")
		elif arg.begins_with("top="):
			top = arg.trim_prefix("top=")
	var stage := Node3D.new()
	v.add_child(stage)
	var cam := Camera3D.new()
	cam.fov = 40.0
	stage.add_child(cam)
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.43, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	stage.add_child(sun)
	var worn := {"build": build, "head": top, "body": top, "legs": top, "feet": top, "skin": 1}
	var body: Node3D = Look.character("raider", worn)["model"]
	stage.add_child(body)
	var skeleton := body.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var limits := JointLimits.new()
	limits.setup(skeleton)
	skeleton.add_child(limits)
	var across := 4
	var down := ceili(float(POSES.size()) / across)
	var sheet := Image.create(across * CELL.x, down * CELL.y, false, Image.FORMAT_RGB8)
	for i in POSES.size():
		var pose: Array = POSES[i]
		if pose[0] != "" and not player.has_animation(pose[1]):
			player.get_animation_library("").add_animation(pose[1], Look.melee_clips(pose[0], build)["anims"][pose[1]])
		player.play(pose[1])
		player.seek(pose[2], true)
		var seen := [Vector3.ZERO]
		var catch := func() -> void: seen[0] = skeleton.get_bone_global_pose(skeleton.find_bone(pose[3])).origin
		skeleton.skeleton_updated.connect(catch)
		await v._settle(3)
		skeleton.skeleton_updated.disconnect(catch)
		var at: Vector3 = skeleton.global_transform * (seen[0] as Vector3)
		cam.global_position = at + (pose[4] as Vector3).normalized() * float(pose[5])
		cam.look_at(at)
		await v._settle(2)
		await RenderingServer.frame_post_draw
		var frame: Image = v.get_viewport().get_texture().get_image()
		var side := frame.get_height()
		var cut := frame.get_region(Rect2i((frame.get_width() - side) / 2, 0, side, side))
		cut.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		cut.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % across * CELL.x, i / across * CELL.y))
	sheet.save_png(out_dir.path_join("limb_shape.png"))
	print("saved limb_shape.png")
	stage.queue_free()
