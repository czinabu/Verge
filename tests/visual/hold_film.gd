extends RefCounted
## `--hold-film-only`, a mode `visual_check.gd` finds by itself: films each
## weapon held through the moves `tests/hold_steady_tests.gd` checks, close
## on the upper body from three-quarters ahead, as numbered frames under
## `hold_film/<weapon>_<move>/` to make a GIF of (every other frame at 60 a
## second, so a jump between two frames shows as one).
##
##   godot --path . res://tests/visual_check.tscn -- <dir> --hold-film-only \
##       [weapons=a,b] [moves=jog,sprint] [frames=40]

const MOVES := [
	["stand", Vector3.ZERO, false, false],
	["walk", Vector3(0, 0, -0.4), false, false],
	["jog", Vector3(0, 0, -1), false, false],
	["sprint", Vector3(0, 0, -1.6), false, false],
	["strafe", Vector3(-1, 0, 0), false, false],
	["crouch", Vector3(0, 0, -0.5), true, false],
	["aim", Vector3.ZERO, false, true],
	["aim_strafe", Vector3(0.5, 0, 0), false, true],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var weapons: Array = ["rifle_carbine"]
	var moves: Array = []
	var count := 40
	for arg in args:
		if arg.begins_with("weapons="):
			weapons = Array(arg.substr(8).split(","))
		elif arg.begins_with("moves="):
			moves = Array(arg.substr(6).split(","))
		elif arg.begins_with("frames="):
			count = int(arg.substr(7))
	for id: String in weapons:
		var raid := Raid.new()
		v.add_child(raid)
		var power := ItemDB.has_tag(id, "power")
		raid.start(Worlds.get_world("range"), 42, ["rifle_carbine" if power else id, "plate_light"])
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
			bot.global_position += Vector3(0, -500, 0)
		var p := raid.player
		p.protected_left = 0.0
		p.weapons_locked = false
		if power:
			Loadout.set_power(p, id)
		for i in p.weapons.size():
			if p.weapons[i].item_id == id:
				p._draw_weapon(i)
		p.set_physics_process(false)
		await v._settle(40)
		var weapon: Weapon = p.get_active_weapon()
		var cam := Camera3D.new()
		raid.add_child(cam)
		cam.current = true
		cam.fov = 40.0
		for move: Array in MOVES:
			if not moves.is_empty() and not moves.has(move[0]):
				continue
			var hold := func() -> void:
				p.velocity = p.global_basis * ((move[1] as Vector3) * p.walk_speed)
				p.cmd.crouch = move[2]
				p.crouched = move[2]
				p.crouch = 1.0 if move[2] else 0.0
				p.cmd.secondary = move[3]
				if weapon is Gun:
					(weapon as Gun)._aiming = move[3]
			for i in 40:
				hold.call()
				await v.get_tree().process_frame
			var dir := out_dir.path_join("hold_film/%s_%s" % [id, move[0]])
			DirAccess.make_dir_recursive_absolute(dir)
			for i in count:
				hold.call()
				var chest := p.global_position + Vector3.UP * (1.0 if move[2] else 1.25)
				var ahead := -p.global_basis.z
				var right := p.global_basis.x
				cam.look_at_from_position(chest + ahead * 1.6 + right * 0.9 + Vector3.UP * 0.15, chest)
				await v.get_tree().process_frame
				hold.call()
				await RenderingServer.frame_post_draw
				var img := v.get_viewport().get_texture().get_image()
				img.resize(480, 270)
				img.save_png(dir.path_join("%03d.png" % i))
		p.velocity = Vector3.ZERO
		raid.queue_free()
		await v._settle(3)
