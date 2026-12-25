extends RefCounted
## `--melee-flow-only`, a mode `visual_check.gd` finds by itself: a string of
## blows thrown on the Test Range, filmed on every frame of the game over a
## floor ruled in half metre squares, so an arm that whirls between blows or a
## foot that slides under one shows.
##
##   godot --fixed-fps 60 --path . res://tests/visual_check.tscn -- <dir> --melee-flow-only \
##       [tag=before] [held=fists,blade_scrap] [only=combo,combo_jog] [views=side,front,first,third] [body=f] [size=480] [beat=14]
##   (size is how high a picture is; `--resolution 1280x720` for the player's own views;
##   beat the ticks from press to press in a string, more for a slow weapon: 42 for the hammer)
##
## Saves `<dir>/<tag>/<held>_<row>_<view>/NNN.jpg`. The camera travels with the
## body, never with its turn. `tests/anim_bench.gd` puts numbers on the same.

const FootPlant := preload("res://tests/visual/foot_plant.gd")

## [row, the stick held, ticks the light is pressed on, tick the button is
## held from (-1 never, -2 the weapon's ability at the start), how long for, tick the guard comes up (-1 never),
## frames filmed, tick a blow is parried on (none if left out), or "blocked" on,
## the side it comes to (`MeleeWeapon.guard_dir`)]
const ROWS := [
	["combo", Vector2.ZERO, [0, 14, 28], -1, 0, -1, 80],
	["combo_jog", Vector2(0, 1), [0, 14, 28], -1, 0, -1, 80],
	["combo_strafe", Vector2(1, 0), [0, 14, 28], -1, 0, -1, 80],
	["combo_back", Vector2(0, -1), [0, 14, 28], -1, 0, -1, 80],
	["combo_diagonal", Vector2(0.7, 0.7), [0, 14, 28], -1, 0, -1, 80],
	["combo_strafe_left", Vector2(-1, 0), [0, 14, 28], -1, 0, -1, 80],
	["single", Vector2.ZERO, [0], -1, 0, -1, 50],
	["heavy", Vector2.ZERO, [], 0, 40, -1, 90],
	["finish", Vector2.ZERO, [0, 14], 28, 30, -1, 110],
	["guard", Vector2.ZERO, [0], -1, 0, 16, 60],
	["parry", Vector2.ZERO, [], -1, 0, 4, 50, 10],
	["parry_right", Vector2.ZERO, [], -1, 0, 4, 50, 14, "parried", MeleeWeapon.Dir.RIGHT],
	["parry_left", Vector2.ZERO, [], -1, 0, 4, 50, 14, "parried", MeleeWeapon.Dir.LEFT],
	["block", Vector2.ZERO, [], -1, 0, 4, 50, 14, "blocked", MeleeWeapon.Dir.OVERHEAD],
	["block_right", Vector2.ZERO, [], -1, 0, 4, 50, 14, "blocked", MeleeWeapon.Dir.RIGHT],
	["block_left", Vector2.ZERO, [], -1, 0, 4, 50, 14, "blocked", MeleeWeapon.Dir.LEFT],
	["guard_right", Vector2(1, 0), [], -1, 0, 4, 60],
	["guard_left", Vector2(-1, 0), [], -1, 0, 4, 60],
	["guard_back", Vector2(0, -1), [], -1, 0, 4, 60],
	["guard_in", Vector2(0, 1), [], -1, 0, 4, 60],
	["riposte", Vector2.ZERO, [26], -1, 0, 4, 70, 14, "parried", MeleeWeapon.Dir.OVERHEAD],
	["ability", Vector2.ZERO, [], -2, 0, -1, 80],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var opts := {"tag": "now", "held": "fists,blade_scrap", "only": "", "views": "side,front", "body": "", "size": "480", "beat": "14"}
	for arg in args:
		var key := arg.get_slice("=", 0)
		if opts.has(key) and "=" in arg:
			opts[key] = arg.get_slice("=", 1)
	for held: String in opts["held"].split(",", false):
		await _film(v, held, opts["only"].split(",", false), opts["views"].split(",", false), out_dir.path_join(opts["tag"]), opts["body"], int(opts["size"]), int(opts["beat"]))


static func _film(v: Node, held: String, only: PackedStringArray, views: PackedStringArray, dir: String, build: String, size: int, beat: int) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [] if held == "fists" else [held])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	if build != "":
		Look.set_appearance(p, {"build": build})
		await v._settle(5)
	p.protected_left = 0.0
	p.weapons_locked = false
	p.max_stamina = 100000.0
	p._draw_weapon(Actor.FISTS if held == "fists" else 0)
	var home := FootPlant._floor(raid, p.global_position + Vector3(0, 60, 0))
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	controller.set_physics_process(false)
	controller.set_process_input(false)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.fov = 36.0
	controller.view_mode = PlayerController.ViewMode.FIRST
	for row: Array in ROWS:
		if not only.is_empty() and not String(row[0]) in only:
			continue
		for view in views:
			var into := dir.path_join("%s_%s_%s" % [held, row[0], view])
			DirAccess.make_dir_recursive_absolute(into)
			RenderingServer.render_loop_enabled = false
			p.global_position = home
			p.velocity = Vector3.ZERO
			p.stamina = p.max_stamina
			p.cmd.yaw = 0.0
			p.cmd.secondary = false
			p.cmd.primary = false
			p.cmd.move = Vector2.ZERO
			controller.view_mode = PlayerController.ViewMode.THIRD if view == "third" else PlayerController.ViewMode.FIRST
			await v._settle(60)
			p.cmd.move = row[1]
			await v._settle(50 if row[1] != Vector2.ZERO else 5)
			cam.current = true
			RenderingServer.render_loop_enabled = true
			# The rows are written for a string pressed every 14 ticks.
			var string: bool = not (row[2] as Array).is_empty() and int(row[5]) < 0
			var presses: Array = (row[2] as Array).map(func(at: int) -> int: return at * beat / 14 if string else at)
			var from := int(row[3]) * beat / 14 if string and int(row[3]) > 0 else int(row[3])
			for i in int(row[6]) + ((beat - 14) * 3 if string else 0):
				if i in presses:
					p.cmd.primary_pressed = true
				p.cmd.weapon_ability_pressed = from == -2 and i == 0
				var holding := from >= 0 and i >= from and i < from + int(row[4])
				if holding and i == from:
					p.cmd.primary_pressed = true
					# (A finish is earned by lights that connect, and nobody is here.)
					var blade := p.get_active_weapon() as MeleeWeapon
					blade.string_hits = blade.combo_step
				p.cmd.primary = holding
				p.cmd.secondary = int(row[5]) >= 0 and i >= int(row[5]) and (row[0] != "riposte" or i < 24)
				if row.size() > 7 and i == int(row[7]):
					# (As the attacker's body tells it in play, `ActorSkin`.)
					if row.size() > 9:
						(p.get_active_weapon() as MeleeWeapon).guard_dir = row[9]
					p.get_node("Skin").clips.call(row[8] if row.size() > 8 else "parried")
				await v.get_tree().process_frame
				p.cmd.clear_one_shots()
				var body := p.global_position + Vector3(0, 0.95, 0)
				match view:
					"first", "third":
						# The player's own camera, as the game draws it.
						controller.camera.current = true
					"side":
						cam.look_at_from_position(body + Vector3(3.6, 0.1, -0.3), body + Vector3(0, 0, -0.3))
					"left":
						cam.look_at_from_position(body + Vector3(-3.6, 0.1, -0.3), body + Vector3(0, 0, -0.3))
					"top":
						cam.look_at_from_position(body + Vector3(0.0, 3.6, 0.6), body)
					_:
						cam.look_at_from_position(body + Vector3(1.5, 0.3, -3.3), body)
				await RenderingServer.frame_post_draw
				var shot := v.get_viewport().get_texture().get_image()
				# The player's own camera keeps the window's shape, or a blade
				# out to the side would look lost.
				var side := shot.get_width() if view in ["first", "third"] else mini(shot.get_height(), shot.get_width())
				shot = shot.get_region(Rect2i((shot.get_width() - side) / 2, 0, side, shot.get_height()))
				shot.resize(roundi(size * float(side) / shot.get_height()), size)
				shot.save_jpg(into.path_join("%03d.jpg" % i), 0.9)
	RenderingServer.render_loop_enabled = true
	raid.queue_free()
	await v.get_tree().process_frame
	print("filmed %s" % held)
