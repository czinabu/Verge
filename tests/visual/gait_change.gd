extends RefCounted
## `--gait-change-only`, a mode `visual_check.gd` finds by itself: setting
## off, pulling up, cutting and turning round, crouching, sliding, jumping and dropping, from real commands on the Test
## Range, frame by frame for a before and after film
## (docs/systems/bodies-and-animation.md, "Setting off, pulling up and turning").
##
##   visual_check.tscn -- <dir> --gait-change-only [--tag now]
##       [--kits bare,rifle,rifle_up,blade] [--moves start_jog,stop_sprint,...]
##       [--views side,front,quarter,first]
##
## Add Godot's `--fixed-fps 60`. The camera keeps the way the body first faced
## and follows it, so the floor shows what the feet do. Saves
## `<dir>/gait_change/<tag>/<kit>_<move>_<view>_<nn>.png`, a frame every other
## tick at 60 a second, from `LEAD` ticks before the change.

const KITS := {"bare": [], "rifle": ["rifle_carbine"], "rifle_up": ["rifle_carbine"], "blade": ["blade_scrap"]}
## Name: [the command before, the command after, ticks watched after]. A
## command: {move, sprint, crouch, slide (pressed until it starts), turn (radians
## a second), for (ticks of turning), jump (ticks the key is held), drop (the
## ground gives way under the body, this high over the floor)}.
const MOVES := {
	"start_jog": [{}, {"move": Vector2(0, 1)}, 48],
	"start_sprint": [{}, {"move": Vector2(0, 1), "sprint": true}, 48],
	"stop_jog": [{"move": Vector2(0, 1)}, {}, 48],
	"stop_sprint": [{"move": Vector2(0, 1), "sprint": true}, {}, 60],
	"stop_strafe": [{"move": Vector2(1, 0)}, {}, 48],
	"stop_back": [{"move": Vector2(0, -1)}, {}, 48],
	"start_back": [{}, {"move": Vector2(0, -1)}, 48],
	"start_strafe": [{}, {"move": Vector2(1, 0)}, 48],
	"reverse": [{"move": Vector2(0, 1)}, {"move": Vector2(0, -1)}, 48],
	"strafe_swap": [{"move": Vector2(-1, 0)}, {"move": Vector2(1, 0)}, 48],
	"cut": [{"move": Vector2(0, 1), "sprint": true}, {"move": Vector2(0, 1), "sprint": true, "turn": -9.0, "for": 10}, 48],
	"turn_back": [{"move": Vector2(0, 1), "sprint": true}, {"move": Vector2(0, 1), "sprint": true, "turn": -14.0, "for": 13}, 54],
	"spin": [{}, {"turn": 5.0, "for": 38}, 60],
	"crouch_down": [{}, {"crouch": true}, 48],
	"crouch_up": [{"crouch": true}, {}, 48],
	"crouch_walk": [{"crouch": true}, {"crouch": true, "move": Vector2(0, 1)}, 84],
	"crouch_back": [{"crouch": true}, {"crouch": true, "move": Vector2(0, -1)}, 84],
	"crouch_left": [{"crouch": true}, {"crouch": true, "move": Vector2(-1, 0)}, 84],
	"crouch_right": [{"crouch": true}, {"crouch": true, "move": Vector2(1, 0)}, 84],
	"crouch_stop": [{"crouch": true, "move": Vector2(0, 1)}, {"crouch": true}, 48],
	"crouch_still": [{"crouch": true}, {"crouch": true}, 84],
	"slide": [{"move": Vector2(0, 1), "sprint": true}, {"move": Vector2(0, 1), "sprint": true, "slide": true}, 96],
	"slide_stop": [{"move": Vector2(0, 1), "sprint": true}, {"slide": true}, 96],
	"slide_crouch": [{"move": Vector2(0, 1), "sprint": true}, {"slide": true, "crouch": true}, 96],
	"jump": [{}, {"jump": 30}, 84],
	"hop": [{}, {"jump": 4}, 66],
	"jump_jog": [{"move": Vector2(0, 1)}, {"move": Vector2(0, 1), "jump": 30}, 78],
	"jump_sprint": [{"move": Vector2(0, 1), "sprint": true}, {"move": Vector2(0, 1), "sprint": true, "jump": 30}, 78],
	"jump_stop": [{"move": Vector2(0, 1)}, {"jump": 30}, 90],
	"jump_strafe": [{"move": Vector2(1, 0)}, {"move": Vector2(1, 0), "jump": 30}, 78],
	"jump_back": [{"move": Vector2(0, -1)}, {"move": Vector2(0, -1), "jump": 30}, 78],
	"drop": [{}, {"drop": 4.0}, 90],
	"drop_run": [{"move": Vector2(0, 1)}, {"move": Vector2(0, 1), "drop": 4.0}, 90],
}
const LEAD := 12
const SIZE := Vector2i(480, 440)
## Where the camera stands from the body: right, up, ahead (m).
const PLACES := {"side": Vector3(4.8, 1.0, 0.0), "front": Vector3(0.4, 1.0, 4.8), "quarter": Vector3(3.4, 1.3, 3.4)}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var dir := out_dir.path_join("gait_change").path_join(_arg(args, "--tag", "now"))
	DirAccess.make_dir_recursive_absolute(dir)
	for kit: String in _arg(args, "--kits", "bare").split(",", false):
		await _shoot_kit(v, dir, kit, _arg(args, "--moves", ",".join(MOVES.keys())).split(",", false),
				_arg(args, "--views", "side").split(",", false))
	print("gait change frames in ", dir)


static func _shoot_kit(v: Node, dir: String, kit: String, moves: PackedStringArray, views: PackedStringArray) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, KITS[kit])
	await v._settle(20)
	for bot: Variant in raid.bots:
		(bot as Actor).get_node("Brain").set_physics_process(false)
		(bot as Actor).global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1 if (KITS[kit] as Array).is_empty() else 0)
	p.max_stamina = 100000.0
	# On the legs alone: a rig's jets would take over a held jump.
	p.flight.enabled = false
	var home := _floor(raid, p.global_position + Vector3(0, 300, 0))
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	controller.set_physics_process(false)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.fov = 34.0
	if kit.ends_with("_up"):
		p.get_node("Skin").set("_aim_left", 1000.0)
	_floor(raid, home + Vector3(0, 300, 0))
	var ledge := raid.get_child(raid.get_child_count() - 1) as Node3D
	for move: String in moves:
		var row: Array = MOVES[move]
		for view: String in views:
			RenderingServer.render_loop_enabled = false
			var drop := float(row[1].get("drop", 0.0))
			ledge.global_position.y = home.y - 0.52 + (drop if drop > 0.0 else 300.0)
			p.global_position = home + Vector3(0, drop, 0)
			p.velocity = Vector3.ZERO
			p.stamina = p.max_stamina
			p.cmd.yaw = 0.0
			_command(p, {})
			for i in 60:
				await v.get_tree().physics_frame
			_command(p, row[0])
			for i in 60:
				await v.get_tree().physics_frame
			# Every take changes at the same point of the stride.
			var skin: Node = p.get_node("Skin")
			var anim: AnimationPlayer = skin._player
			for i in 60:
				if (row[0] as Dictionary).is_empty() or anim.current_animation_position / maxf(anim.current_animation_length, 0.01) < 0.06:
					break
				await v.get_tree().physics_frame
			var facing := p.global_basis
			if view == "first":
				controller.view_mode = PlayerController.ViewMode.FIRST
				controller.camera.make_current()
			else:
				cam.make_current()
			for i in LEAD + int(row[2]):
				if i == LEAD:
					_command(p, row[1])
					p.cmd.jump_pressed = p.cmd.jump
					ledge.global_position.y = home.y + 300.0
				elif i > LEAD and p.is_sliding():
					p.cmd.slide = false
				if i > LEAD:
					p.cmd.jump_pressed = p.cmd.jump_pressed and p.airborne_time <= 0.0
					p.cmd.jump = i - LEAD < int(row[1].get("jump", 0))
				if i >= LEAD and i - LEAD < int(row[1].get("for", 0)):
					p.cmd.yaw += float(row[1]["turn"]) / 60.0
					controller.yaw = p.cmd.yaw
				if i % 2 == 1:
					RenderingServer.render_loop_enabled = true
				await v.get_tree().physics_frame
				if i % 2 == 0:
					continue
				var here := p.get_global_transform_interpolated().origin
				# Off the ground the camera goes only part of the way up with it,
				# so the height shows.
				here.y = home.y + (here.y - home.y) * 0.6
				if view != "first":
					var place: Vector3 = PLACES[view]
					if move.contains("jump") or move.contains("drop") or move == "hop":
						place *= Vector3(1.35, 1.0, 1.35)
					cam.global_position = here + facing * Vector3(place.x, place.y, -place.z)
					cam.look_at(here + Vector3(0, 0.95, 0))
				await RenderingServer.frame_post_draw
				var frame: Image = v.get_viewport().get_texture().get_image()
				if view != "first":
					var h := frame.get_height()
					var w := SIZE.x * h / 720
					frame = frame.get_region(Rect2i((frame.get_width() - w) / 2, (h - SIZE.y * h / 720) / 2, w, SIZE.y * h / 720))
				frame.save_png(dir.path_join("%s_%s_%s_%02d.png" % [kit, move, view, i / 2]))
				RenderingServer.render_loop_enabled = false
	RenderingServer.render_loop_enabled = true
	raid.queue_free()
	await v._settle(5)


## A floor of its own high over the range, marked every metre, with nobody in
## the way and nothing to run into.
static func _floor(raid: Raid, at: Vector3) -> Vector3:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	body.add_child(shape)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var shader := Shader.new()
	shader.code = "shader_type spatial; varying vec3 w; void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }" \
			+ " void fragment() { vec2 g = abs(fract(w.xz) - 0.5); float l = step(0.485, max(g.x, g.y));" \
			+ " ALBEDO = mix(vec3(0.23, 0.25, 0.27), vec3(0.62, 0.55, 0.25), l); ROUGHNESS = 1.0; }"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	ground.material_override = mat
	ground.position.y = 0.501
	body.add_child(ground)
	raid.add_child(body)
	body.global_position = at
	return at + Vector3(0, 0.52, 0)


static func _command(p: Actor, c: Dictionary) -> void:
	p.cmd.move = c.get("move", Vector2.ZERO)
	p.cmd.sprint = c.get("sprint", false)
	p.cmd.crouch = c.get("crouch", false)
	p.cmd.slide = c.get("slide", false)
	p.cmd.jump = int(c.get("jump", 0)) > 0


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
