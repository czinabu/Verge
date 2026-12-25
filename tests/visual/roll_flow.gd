extends RefCounted
## `--roll-flow-only`, a mode `visual_check.gd` finds by itself: the ground
## roll and what it chains out of and into, filmed on every frame of the game
## on the Test Range: from a stand and a sprint, each way, into another roll,
## a blow, a shot and a crouch.
##
##   godot --fixed-fps 60 --path . res://tests/visual_check.tscn -- <dir> --roll-flow-only \
##       [tag=before] [only=stand,sprint] [views=side,front,third,first] [size=480]
##
## Saves `<dir>/<tag>/<row>_<view>/NNN.jpg`. The side and front cameras travel
## with the body, never with its turn, so how far it goes shows on the floor.

const FootPlant := preload("res://tests/visual/foot_plant.gd")

## [row, item held ("" the fists), the stick held, sprinting before it,
## {frame: what is pressed}, the stick from the roll on, frames filmed]. The
## roll is always pressed on frame 6.
const ROWS := [
	["stand", "rifle_carbine", Vector2.ZERO, false, {}, Vector2(0, 1), 90],
	["neutral", "rifle_carbine", Vector2.ZERO, false, {}, Vector2.ZERO, 70],
	["neutral_blade", "blade_scrap", Vector2.ZERO, false, {30: "primary_pressed"}, Vector2.ZERO, 70],
	["jog", "rifle_carbine", Vector2(0, 1), false, {}, Vector2(0, 1), 90],
	["sprint", "rifle_carbine", Vector2(0, 1), true, {}, Vector2(0, 1), 90],
	["bare_sprint", "", Vector2(0, 1), true, {}, Vector2(0, 1), 90],
	["left", "rifle_carbine", Vector2(-1, 0), false, {}, Vector2(-1, 0), 90],
	["right", "rifle_carbine", Vector2(1, 0), false, {}, Vector2(1, 0), 90],
	["back", "rifle_carbine", Vector2(0, -1), false, {}, Vector2(0, -1), 90],
	["walk", "rifle_carbine", Vector2(0, 0.35), false, {}, Vector2(0, 0.35), 90],
	["diagonal", "rifle_carbine", Vector2(-0.7, 0.7), false, {}, Vector2(-0.7, 0.7), 90],
	["diagonal_back", "rifle_carbine", Vector2(0.7, -0.7), false, {}, Vector2(0.7, -0.7), 90],
	["cut_across", "rifle_carbine", Vector2(0, 1), true, {}, Vector2(-1, 0), 90],
	["twice", "", Vector2(0, 1), false, {70: "dash"}, Vector2(0, 1), 150],
	["into_punch", "", Vector2(0, 1), false, {50: "primary_pressed", 80: "primary_pressed"}, Vector2(0, 1), 110],
	["into_cut", "blade_scrap", Vector2(0, 1), false, {50: "primary_pressed", 84: "primary_pressed"}, Vector2(0, 1), 110],
	["out_of_cut", "blade_scrap", Vector2.ZERO, false, {-20: "primary_pressed"}, Vector2(-1, 0), 90],
	["into_shot", "rifle_carbine", Vector2(1, 0), false, {50: "aim"}, Vector2(1, 0), 100],
	["into_crouch", "rifle_carbine", Vector2(0, 1), false, {40: "crouch"}, Vector2.ZERO, 100],
]
const PRESS := 6


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var opts := {"tag": "now", "only": "", "views": "side", "size": "480"}
	for arg in args:
		var key := arg.get_slice("=", 0)
		if opts.has(key) and "=" in arg:
			opts[key] = arg.get_slice("=", 1)
	var only: PackedStringArray = opts["only"].split(",", false)
	for row: Array in ROWS:
		if only.is_empty() or String(row[0]) in only:
			await _film(v, row, opts["views"].split(",", false), out_dir.path_join(opts["tag"]), int(opts["size"]))


static func _film(v: Node, row: Array, views: PackedStringArray, dir: String, size: int) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [] if row[1] == "" else [row[1]])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p.max_stamina = 100000.0
	p._draw_weapon(Actor.FISTS if row[1] == "" else 0)
	var home := FootPlant._floor(raid, p.global_position + Vector3(0, 60, 0))
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	controller.set_physics_process(false)
	controller.set_process_input(false)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.fov = 36.0
	for view in views:
		var into := dir.path_join("%s_%s" % [row[0], view])
		DirAccess.make_dir_recursive_absolute(into)
		RenderingServer.render_loop_enabled = false
		p.global_position = home
		p.velocity = Vector3.ZERO
		p.stamina = p.max_stamina
		p.cmd.yaw = 0.0
		p.cmd.secondary = false
		p.cmd.crouch = false
		p.cmd.sprint = false
		p.cmd.move = Vector2.ZERO
		controller.view_mode = PlayerController.ViewMode.THIRD if view == "third" else PlayerController.ViewMode.FIRST
		await v._settle(60)
		p.cmd.move = row[2]
		p.cmd.sprint = row[3]
		cam.current = true
		var events: Dictionary = row[4]
		for i in range(-50, int(row[6])):
			if i == 0:
				RenderingServer.render_loop_enabled = true
			if i == PRESS:
				p.cmd.dash = true
				p.cmd.move = row[5]
			match String(events.get(i, "")):
				"":
					pass
				"aim":
					p.cmd.secondary = true
				"crouch":
					p.cmd.crouch = true
				var flag:
					p.cmd.set(flag, true)
			await v.get_tree().process_frame
			p.cmd.clear_one_shots()
			if i < 0:
				continue
			var body := p.global_position + Vector3(0, 0.8, 0)
			match view:
				"first", "third":
					# The player's own camera, as the game draws it.
					controller.camera.current = true
				"side":
					cam.look_at_from_position(body + Vector3(4.4, 0.1, 0), body)
				"back":
					cam.look_at_from_position(body + Vector3(1.6, 1.2, 4.2), body)
				_:
					cam.look_at_from_position(body + Vector3(2.0, 0.5, -4.0), body)
			await RenderingServer.frame_post_draw
			var shot := v.get_viewport().get_texture().get_image()
			var side := mini(shot.get_height(), shot.get_width())
			shot = shot.get_region(Rect2i((shot.get_width() - side) / 2, (shot.get_height() - side) / 2, side, side))
			if side != size:
				shot.resize(size, size)
			shot.save_jpg(into.path_join("%03d.jpg" % i), 0.9)
	RenderingServer.render_loop_enabled = true
	raid.queue_free()
	await v.get_tree().process_frame
	print("filmed %s" % row[0])
