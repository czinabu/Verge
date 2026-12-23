extends RefCounted
## `--flight-body-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --flight-body-only [--move <name>] [--tag <tag>]` (run
## with `--fixed-fps 60`) flies each rig through a tour of its flight with
## the real controls, on the Test Range, and films the body up close from a
## chase camera beside and behind it (or square from the side, `side`), to
## judge the whole body's motion in flight: the spine's arch, the hands
## steering, the limbs' give, the banks and the hover's float. Saves every
## third tick to `flight_body/<tag>/<move>/NNN.png` at half size, for GIFs
## and before-and-after sheets.

const Flight := preload("res://tests/visual/flight.gd")

## Each tour: the rig, how high it starts, how many ticks it runs, and
## whose controls (`Flight._controls`, or this file's own `_tour`).
const MOVES := {
	"boots_tour": {"rig": "boots_thruster", "lift": 0.0, "ticks": 420},
	"jetpack_tour": {"rig": "jetpack_mk1", "lift": 0.0, "ticks": 480},
	"jetpack_cruise_side": {"rig": "jetpack_mk1", "lift": 0.0, "ticks": 300, "as": "jetpack_cruise", "side": true},
	"wings_swoop": {"rig": "wings_glide", "lift": 30.0, "ticks": 330, "as": "wings_swoop"},
	"wings_stoop": {"rig": "wings_glide", "lift": 32.0, "ticks": 360, "side": true},
	"wings_stoop_chase": {"rig": "wings_glide", "lift": 32.0, "ticks": 360, "as": "wings_stoop"},
	"wings_soar_side": {"rig": "wings_glide", "lift": 20.0, "ticks": 240, "as": "wings_soar", "side": true},
	"wings_launch_back": {"rig": "wings_glide", "lift": 0.0, "ticks": 150, "as": "wings_soar", "back": true},
	"wings_hover_side": {"rig": "wings_glide", "lift": 0.0, "ticks": 300, "as": "wings_hover", "side": true},
	"boots_skate_side": {"rig": "boots_thruster", "lift": 0.0, "ticks": 300, "as": "boots_skate", "side": true},
	"boots_flip": {"rig": "boots_thruster", "lift": 0.0, "ticks": 210, "side": true},
	"boots_skate_chase": {"rig": "boots_thruster", "lift": 0.0, "ticks": 300, "as": "boots_skate"},
}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var only := ""
	var at := args.find("--move")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1]
	var tag := "now"
	at = args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = args[at + 1]
	# `--skate-style <name>`: the boots' low travel stance to film
	# (`ActorSkin.skate_style`), for comparing the choices.
	at = args.find("--skate-style")
	if at >= 0 and at + 1 < args.size():
		_style[0] = args[at + 1]
	for move: String in MOVES:
		if only == "" or only == move:
			await _fly(v, out_dir.path_join("flight_body").path_join(tag), move)


static var _style := [""]
## The tick the wingover's window opened in `wings_stoop`.
static var _turn_at := 100000


static func _fly(v: Node, out_dir: String, move: String) -> void:
	var spec: Dictionary = MOVES[move]
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine", spec["rig"], "frame_trooper"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -300, 0)
	var p := raid.player
	p.protected_left = 0.0
	await v._settle(20)
	p.global_position += Vector3(0, float(spec["lift"]), 0)
	p.velocity = Vector3.ZERO
	p.cmd.yaw = p.rotation.y
	p.cmd.move = Vector2.ZERO
	var cam := Camera3D.new()
	cam.fov = 50.0
	raid.add_child(cam)
	cam.make_current()
	var dir := out_dir.path_join(move)
	DirAccess.make_dir_recursive_absolute(dir)
	var follow := p.global_position
	var yaw0 := p.cmd.yaw
	var as_move: String = spec.get("as", move)
	_turn_at = 100000
	for tick in int(spec["ticks"]):
		if p.wingover_open() and _turn_at == 100000:
			_turn_at = tick + 5
			print("%s: the wingover opens at t=%d" % [move, tick])
		if _style[0] != "":
			for child in p.get_children():
				if child.get("skate_style") != null:
					child.set("skate_style", _style[0])
		if as_move == "wings_stoop" or (MOVES.has(as_move) and not spec.has("as")):
			_tour(p.cmd, as_move, tick, yaw0)
		else:
			Flight._controls(p.cmd, as_move, tick)
			if as_move.ends_with("swoop") or as_move.ends_with("soar") or as_move.ends_with("cruise") or as_move.ends_with("skate"):
				if not spec.get("side", false):
					p.cmd.yaw = yaw0 - 0.6 * sin(float(tick - 150) / 90.0 * PI) * clampf((tick - 150) / 40.0, 0.0, 1.0)
		p.cmd.aim_dir = -p.global_basis.z
		if tick % 30 == 0:
			print("%s t=%d speed=%.1f h=%.1f hover=%s thrust=%s boost=%s glide=%s skate=%s" % [move, tick,
					Vector2(p.velocity.x, p.velocity.z).length(), p.height_above_ground(50.0),
					p.flight.is_hovering, p.flight.is_thrusting, p.flight.is_boosting, p.flight.is_gliding, p.flight.is_skating])
		# Only the ticks that are saved are drawn: far quicker without a card.
		RenderingServer.render_loop_enabled = tick % 3 == 0
		await v.get_tree().physics_frame
		await v.get_tree().process_frame
		if tick % 3 != 0:
			continue
		var flat := Vector3(p.velocity.x, 0.0, p.velocity.z)
		var ahead := flat.normalized() if flat.length() > 2.0 else -p.global_basis.z
		if spec.get("side", false) or spec.get("back", false):
			ahead = -Basis(Vector3.UP, yaw0).z
		var right := ahead.cross(Vector3.UP).normalized()
		var mid := p.global_position + Vector3(0, 0.9, 0)
		var want := mid - ahead * 2.6 + right * 1.6 + Vector3(0, 0.5, 0)
		if spec.get("side", false):
			want = mid + right * 3.4 + Vector3(0, 0.1, 0)
		elif spec.get("back", false):
			want = mid - ahead * 3.0 + Vector3(0, 0.6, 0)
		follow = want if tick == 0 else follow.lerp(want, 0.7)
		cam.global_position = PlayerController.clear_spot(p.get_world_3d().direct_space_state, mid, follow)
		cam.look_at(mid)
		await RenderingServer.frame_post_draw
		var frame := v.get_viewport().get_texture().get_image()
		if frame.get_width() > 1400:
			frame.resize(frame.get_width() / 2, frame.get_height() / 2)
		frame.save_png(dir.path_join("%03d.png" % (tick / 3)))
	RenderingServer.render_loop_enabled = true
	print("saved flight_body/", move)
	raid.queue_free()
	await v._settle(2)


## This file's own tours, `tick` at 60 a second.
static func _tour(cmd: ActorCommand, move: String, tick: int, yaw0: float) -> void:
	cmd.jump_pressed = false
	cmd.sprint_pressed = false
	cmd.jump = false
	cmd.sprint = false
	cmd.secondary = false
	cmd.descend = false
	cmd.rig_special_pressed = false
	cmd.move = Vector2.ZERO
	match move:
		"wings_stoop":
			# Off a height: a deep stoop, let go, a clean pull-out up into the
			# climb, and a wingover at the top as the view comes round.
			cmd.jump = tick >= 5
			if tick >= 70 and tick < 136:
				cmd.move.y = 1.0
			elif tick >= 146 and tick < _turn_at + 6:
				cmd.move.y = -1.0
			if tick >= _turn_at and tick < _turn_at + 6:
				cmd.move.x = 1.0
			cmd.yaw = yaw0 - PI * smoothstep(18.0, 53.0, float(tick - _turn_at))
		"boots_flip":
			# Into the skate, then a flip turn, S a moment before Alt, and on
			# the way it came as the view swings round.
			cmd.sprint = true
			cmd.jump_pressed = tick == 30
			cmd.dash = tick == 124
			cmd.move = Vector2(0, -1.0) if tick >= 120 and tick < 135 else Vector2(0, 1.0)
			cmd.yaw = yaw0 + PI * smoothstep(140.0, 175.0, float(tick))
		"boots_tour":
			# Up into the hover, a still float, a drift ahead and the stop,
			# a slide right, a turn of the view, then the lunge ahead.
			cmd.secondary = tick >= 10
			cmd.jump_pressed = tick == 10
			cmd.jump = tick >= 10 and tick < 45
			if tick >= 130 and tick < 200:
				cmd.move = Vector2(0, 1.0)
			elif tick >= 230 and tick < 280:
				cmd.move = Vector2(1.0, 0.0)
			if tick >= 290 and tick < 340:
				cmd.yaw = yaw0 + 0.9 * smoothstep(290.0, 340.0, float(tick))
			cmd.rig_special_pressed = tick == 360
			if tick >= 358 and tick < 362:
				cmd.move = Vector2(0, 1.0)
		"jetpack_tour":
			# Up, a still hover, a drift ahead and the stop, then the boost
			# with a carve left and right, and the flare back to a hover.
			cmd.secondary = tick >= 10
			cmd.jump_pressed = tick == 10
			cmd.jump = tick >= 10 and tick < 60
			if tick >= 130 and tick < 190:
				cmd.move = Vector2(0, 1.0)
			cmd.sprint = tick >= 240 and tick < 400
			cmd.sprint_pressed = tick == 240
			if cmd.sprint:
				cmd.move = Vector2(0, 1.0)
				cmd.yaw = yaw0 - 0.7 * sin(float(tick - 270) / 70.0 * PI) * clampf((tick - 270) / 30.0, 0.0, 1.0)
