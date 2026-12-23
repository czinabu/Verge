extends RefCounted
## `--flight-ribbon-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --flight-ribbon-only [--moves burn,kick,...] [--views
## first,third] [--film]` (run with `--fixed-fps 60`) flies each rig into its
## timing window on the Test Range, the HUD up, and saves
## `flight_ribbon/<move>_<view>_<when>.png`: "rest" a while before the
## window, "near" just before it, "open" in it and "hit" just after the press.
## `--film` saves every second tick to `flight_ribbon/<move>_<view>/` instead.

const RangeShots := preload("res://tests/visual/range.gd")
## The rig, how high over the stage it starts (m) and how fast (m/s, 20).
const MOVES := {
	"burn": {"rig": "jetpack_mk1", "high": 38.0},
	"kick": {"rig": "boots_thruster", "high": 13.7},
	"pull": {"rig": "wings_glide", "high": 45.0},
	"turn": {"rig": "wings_glide", "high": 14.0, "speed": 30.0},
}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var moves: Array = MOVES.keys()
	var views := ["first", "third"]
	var at := args.find("--moves")
	if at >= 0:
		moves = Array(args[at + 1].split(","))
	at = args.find("--views")
	if at >= 0:
		views = Array(args[at + 1].split(","))
	for move: String in moves:
		for view: String in views:
			await _fly(v, out_dir.path_join("flight_ribbon"), move, view, "--film" in args)


## A hill for the skate, north of the stage: level, 1 in 4 down, then up again.
static func _hill(raid: Raid, at: Vector3) -> void:
	var z := 0.0
	var y := 12.0
	for piece: Array in [[24.0, 0.0], [48.0, -12.0], [40.0, 7.0]]:
		var from := at + Vector3(0, y, z)
		z -= piece[0]
		y += piece[1]
		var to := at + Vector3(0, y, z)
		var body := StaticBody3D.new()
		body.collision_layer = Actor.LAYER_WORLD
		var tilt := atan2(to.y - from.y, piece[0])
		var size := Vector3(40, 2, from.distance_to(to) + 0.5)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		box.mesh = mesh
		body.add_child(box)
		raid.add_child(body)
		body.global_transform = Transform3D(Basis(Vector3.RIGHT, tilt), (from + to) * 0.5 - Vector3(0, cos(tilt), sin(tilt)))


static func _fly(v: Node, dir: String, move: String, view: String, film: bool) -> void:
	var spec: Dictionary = MOVES[move]
	var staged := await RangeShots.stage(v, ["rifle_carbine", spec["rig"], "frame_trooper", "visor_scav"])
	var raid: Raid = staged.raid
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	var hud: Hud = staged.hud
	controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
	var stage: Vector3 = raid.map.call("stage")
	if move == "kick":
		_hill(raid, stage + Vector3(0, 0, 4))
	p.global_position = stage + Vector3(0, float(spec["high"]), 0)
	p.velocity = Vector3(0, 0, -float(spec.get("speed", 20.0)))
	p.protected_left = 0.0
	p.set_physics_process(true)
	DirAccess.make_dir_recursive_absolute(dir.path_join("%s_%s" % [move, view]) if film else dir)
	var pressed := -1
	var open_for := 0
	var shots := {}
	for tick in 300:
		_controls(p, move, tick, open_for)
		if pressed < 0 and open_for == 8:
			pressed = tick
			_press(p, move)
		p.cmd.pitch = -0.12
		p.cmd.yaw = 0.0
		controller.yaw = 0.0
		controller.pitch = p.cmd.pitch
		p.cmd.aim_dir = Vector3.FORWARD.rotated(Vector3.RIGHT, p.cmd.pitch)
		await v.get_tree().physics_frame
		RenderingServer.render_loop_enabled = false
		var ribbon: FlightRibbon = hud.wrist._flight_ribbon
		var path := ribbon.path if ribbon != null else null
		var when := ""
		if path != null:
			if path.is_open():
				open_for += 1
			if pressed >= 0:
				when = "hit" if tick >= pressed + 6 else ""
			elif open_for == 6:
				when = "open"
			elif path.kind != "" and not path.is_open() and path.opens < 0.3:
				when = "near"
			elif tick == 25:
				when = "rest"
		var keep: bool = tick % 2 == 0 if film else (when != "" and not shots.has(when))
		RenderingServer.render_loop_enabled = keep
		await v.get_tree().process_frame
		if keep:
			await RenderingServer.frame_post_draw
			var image := v.get_viewport().get_texture().get_image()
			if film:
				image.resize(image.get_width() / 2, image.get_height() / 2)
				image.save_jpg(dir.path_join("%s_%s" % [move, view]).path_join("%03d.jpg" % (tick / 2)), 0.9)
			else:
				shots[when] = true
				image.save_png(dir.path_join("%s_%s_%s.png" % [move, view, when]))
		if pressed >= 0 and tick > pressed + (40 if film else 8):
			break
	RenderingServer.render_loop_enabled = true
	print("saved flight_ribbon/%s_%s %s" % [move, view, shots.keys()])
	raid.queue_free()
	await v._settle(2)


static func _controls(p: Actor, move: String, tick: int, open_for: int) -> void:
	p.cmd.jump_pressed = false
	p.cmd.sprint_pressed = tick == 6
	p.cmd.move = Vector2(0, 1)
	match move:
		"burn":
			p.cmd.sprint = true
			p.cmd.descend = tick > 20
		"kick":
			p.cmd.sprint = true
		"pull":
			p.cmd.sprint_pressed = false
			p.cmd.jump = true
			p.cmd.move.y = 1.0 if tick < 75 else (-1.0 if open_for >= 8 else 0.0)
		"turn":
			p.cmd.sprint_pressed = false
			p.cmd.jump = true
			p.cmd.move.y = -1.0 if tick > 20 else 0.0


static func _press(p: Actor, move: String) -> void:
	match move:
		"burn", "kick":
			p.cmd.jump_pressed = true
		"turn":
			p.cmd.move.x = 1.0
