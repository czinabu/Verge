extends RefCounted
## `--duel-strafe-only`, a mode `visual_check.gd` finds by itself: a body
## strafing round a foe that stands still, turned to face it all the while,
## with no blow thrown, filmed on every frame of the game on the Test Range.
##
##   godot --fixed-fps 60 --path . res://tests/visual_check.tscn -- <dir> --duel-strafe-only \
##       [tag=before] [held=blade_arc] [only=weave,round] [views=front,side,third,first] [size=480]
##
## Saves `<dir>/<tag>/<held>_<row>_<view>/NNN.jpg`.
## `tests/duel_strafe_tests.gd` puts numbers on the same moves.

const FootPlant := preload("res://tests/visual/foot_plant.gd")

## [row, [[the stick, for how many ticks], ...]]
const ROWS := [
	["round", [[Vector2(1, 0), 90]]],
	["round_left", [[Vector2(-1, 0), 90]]],
	["weave", [[Vector2(1, 0), 26], [Vector2(-1, 0), 30], [Vector2(1, 0), 18], [Vector2(-1, 0), 18], [Vector2(1, 0), 26], [Vector2.ZERO, 30]]],
	["taps", [[Vector2(1, 0), 10], [Vector2.ZERO, 14], [Vector2(1, 0), 10], [Vector2.ZERO, 14], [Vector2(-1, 0), 10], [Vector2.ZERO, 26]]],
	["in_and_out", [[Vector2(1, 0), 20], [Vector2(0.7, 0.7), 16], [Vector2(0.7, -0.7), 24], [Vector2(-1, 0), 24], [Vector2.ZERO, 26]]],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var opts := {"tag": "now", "held": "blade_scrap", "only": "", "views": "front", "size": "480"}
	for arg in args:
		var key := arg.get_slice("=", 0)
		if opts.has(key) and "=" in arg:
			opts[key] = arg.get_slice("=", 1)
	for held: String in opts["held"].split(",", false):
		await _film(v, held, opts["only"].split(",", false), opts["views"].split(",", false), out_dir.path_join(opts["tag"]), int(opts["size"]))


static func _film(v: Node, held: String, only: PackedStringArray, views: PackedStringArray, dir: String, size: int) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [] if held == "fists" else [held])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(Actor.FISTS if held == "fists" else 0)
	var home := FootPlant._floor(raid, p.global_position + Vector3(0, 60, 0))
	# (One with a blade out: that is what makes it a duel, `MeleeWeapon.squared_up`.)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -3.5), 7, false, "blades", -2, ["blade_scrap"])
	foe.weapons_locked = false
	foe._draw_weapon(0)
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	controller.set_physics_process(false)
	controller.set_process_input(false)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.fov = 36.0
	for row: Array in ROWS:
		if not only.is_empty() and not String(row[0]) in only:
			continue
		for view in views:
			var into := dir.path_join("%s_%s_%s" % [held, row[0], view])
			DirAccess.make_dir_recursive_absolute(into)
			RenderingServer.render_loop_enabled = false
			p.global_position = home
			p.velocity = Vector3.ZERO
			foe.global_position = home + Vector3(0, 0, -3.5)
			foe.velocity = Vector3.ZERO
			p.cmd.move = Vector2.ZERO
			p.cmd.yaw = 0.0
			controller.view_mode = PlayerController.ViewMode.THIRD if view == "third" else PlayerController.ViewMode.FIRST
			await v._settle(60)
			RenderingServer.render_loop_enabled = true
			var n := 0
			for part: Array in row[1]:
				for i in int(part[1]):
					p.cmd.move = part[0]
					p.cmd.yaw = facing(p, foe)
					controller.yaw = p.cmd.yaw
					await v.get_tree().process_frame
					var body := p.global_position + Vector3(0, 0.95, 0)
					var turn := Basis(Vector3.UP, p.cmd.yaw)
					match view:
						"first", "third":
							controller.camera.current = true
						"side":
							cam.current = true
							cam.look_at_from_position(body + turn * Vector3(3.6, 0.1, -0.3), body)
						_:
							cam.current = true
							cam.look_at_from_position(body + turn * Vector3(1.2, 0.2, -3.3), body)
					foe.visible = view in ["first", "third"]
					await RenderingServer.frame_post_draw
					var shot := v.get_viewport().get_texture().get_image()
					var side := shot.get_width() if view in ["first", "third"] else mini(shot.get_height(), shot.get_width())
					shot = shot.get_region(Rect2i((shot.get_width() - side) / 2, 0, side, shot.get_height()))
					shot.resize(roundi(size * float(side) / shot.get_height()), size)
					shot.save_jpg(into.path_join("%03d.jpg" % n), 0.9)
					n += 1
	RenderingServer.render_loop_enabled = true
	raid.queue_free()
	await v.get_tree().process_frame
	print("filmed %s" % held)


## The yaw that turns `p` to face `foe`.
static func facing(p: Actor, foe: Actor) -> float:
	var to := foe.global_position - p.global_position
	return atan2(-to.x, -to.z)
