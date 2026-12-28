extends RefCounted
## `--melee-linked-only`, a mode `visual_check.gd` finds by itself: lights
## mashed at a foe who holds a blade, standing and circling both ways, on every
## frame of the game, for how one blow runs into the next and what a hit does
## to the blade. `melee_flow.gd` films the same strings with nobody there.
##
##   godot --fixed-fps 60 --path . res://tests/visual_check.tscn -- <dir> --melee-linked-only \
##       [tag=before] [held=blade_scrap,fists] [only=stand,right,left] [views=side,third] [size=540] [frames=130]
##
## Saves `<dir>/<tag>/<held>_<row>_<view>/NNN.jpg`.

const Turn := preload("res://tests/melee_turn_tests.gd")
const ROWS := {"stand": 0.0, "right": 1.0, "left": -1.0}


## What the helpers of `melee_turn_tests.gd` ask of the test runner.
class Clock extends Node:
	func frames(count: int) -> void:
		for i in count:
			await get_tree().physics_frame


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var opts := {"tag": "now", "held": "blade_scrap,fists", "only": "stand,right", "views": "side,third", "size": "540", "frames": "130"}
	for arg in args:
		var key := arg.get_slice("=", 0)
		if opts.has(key) and "=" in arg:
			opts[key] = arg.get_slice("=", 1)
	var clock := Clock.new()
	v.add_child(clock)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["blade_scrap"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await v._settle(5)
	var p := raid.player
	var home := p.global_position + Vector3(12, 0.2, 14)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -1.6), 3, false, "blades", 1)
	foe.set_meta("raider_kit", true)
	await v._settle(5)
	Turn._mindless(foe)
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	controller.set_physics_process(false)
	controller.set_process_input(false)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.fov = 40.0
	for held: String in opts["held"].split(",", false):
		await Turn._arm(clock, p, held)
		await Turn._arm(clock, foe, "blade_scrap")
		for row: String in opts["only"].split(",", false):
			for view: String in opts["views"].split(",", false):
				var into: String = out_dir.path_join(opts["tag"]).path_join("%s_%s_%s" % [held, row, view])
				DirAccess.make_dir_recursive_absolute(into)
				controller.view_mode = PlayerController.ViewMode.THIRD if view == "third" else PlayerController.ViewMode.FIRST
				await _film(v, clock, p, foe, home, ROWS[row], view, controller, cam, into, int(opts["size"]), int(opts["frames"]))
	RenderingServer.render_loop_enabled = true
	raid.queue_free()
	clock.queue_free()
	await v.get_tree().process_frame


static func _film(v: Node, clock: Clock, p: Actor, foe: Actor, home: Vector3, strafe: float, view: String,
		controller: PlayerController, cam: Camera3D, into: String, size: int, frames: int) -> void:
	RenderingServer.render_loop_enabled = false
	await Turn._ready_up(clock, p, foe, home, 1.5)
	p.cmd.move = Vector2.ZERO
	await v._settle(60)
	p.global_position = home
	foe.global_position = home + Vector3(0, 0, -1.5)
	await v._settle(5)
	RenderingServer.render_loop_enabled = true
	for i in frames:
		Turn._face(p, foe)
		controller.yaw = p.cmd.yaw
		p.cmd.primary_pressed = i % 7 == 0 and i < frames - 25
		p.cmd.primary = p.cmd.primary_pressed
		p.cmd.move = Vector2(strafe, 0)
		await v.get_tree().process_frame
		if view in ["first", "third"]:
			controller.camera.current = true
		else:
			# Across the line between the two, however far they have circled.
			var middle := p.global_position.lerp(foe.global_position, 0.4) + Vector3(0, 0.95, 0)
			var along := foe.global_position - p.global_position
			along.y = 0.0
			cam.current = true
			cam.look_at_from_position(middle + along.normalized().cross(Vector3.UP) * 4.2 + Vector3(0, 0.25, 0), middle)
		await RenderingServer.frame_post_draw
		var shot := v.get_viewport().get_texture().get_image()
		shot.resize(roundi(size * float(shot.get_width()) / shot.get_height()), size)
		shot.save_jpg(into.path_join("%03d.jpg" % i), 0.9)
	Turn._still(p)
	p.cmd.move = Vector2.ZERO
