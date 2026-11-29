extends RefCounted
## `--melee-duel-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --melee-duel-only` films an enemy melee bot fighting a
## bot that plays like a person, both brains on (their footwork, guards,
## answers), frame by frame, and writes where each stood every tick.


## Saves every third tick for `seconds` (default 10) as
## `melee_duel/<view>_NNN.png`, `view=side` (the default) or `view=top`
## (straight down, to read the footwork), and `melee_duel/paths.csv`
## (tick, then each fighter's x, z, stagger and what its blade is doing),
## every tick. Play the frames at 20 a second for the game's speed.
## `weapon=axe_splitter` arms both with another melee weapon, `seed=` picks
## the fight.
const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const DuelBench := preload("res://tests/duel_bench.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var weapon := "blade_scrap"
	var view := "side"
	var seconds := 10.0
	var fight_seed := 7
	for arg in args:
		if arg.begins_with("weapon="):
			weapon = arg.substr(7)
		elif arg.begins_with("view="):
			view = arg.substr(5)
		elif arg.begins_with("seconds="):
			seconds = float(arg.substr(8))
		elif arg.begins_with("seed="):
			fight_seed = int(arg.substr(5))
	# The duel bench's open field (no navmesh to keep to, no armies), as a
	# server raid: nobody but the two of them.
	var field = DuelBench.Field.new()
	field.source = Worlds.get_world("ashfront")
	field.rows = 1
	var raid := Raid.new()
	v.add_child(raid)
	raid.far_detail_step = 1
	raid.start_server(field, fight_seed)
	await v._settle(5)
	var slab := MeshInstance3D.new()
	slab.mesh = PlaneMesh.new()
	(slab.mesh as PlaneMesh).size = Vector2(200, 200)
	raid.add_child(slab)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.shadow_enabled = true
	raid.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.5, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	raid.add_child(env)
	var centre := Vector3(40, 0.1, 40)
	slab.global_position = Vector3(centre.x, 0.0, centre.z)
	var fighters: Array[Actor] = []
	for side in 2:
		# The first fights like a person (`uses_kit`), the second is an
		# enemy blade: the one whose footwork is filmed.
		var bot := raid.spawn_bot("Duelist%d" % side, centre + Vector3(0, 0, -3.0 if side == 0 else 3.0),
				fight_seed + side, false, ["ref", "tide"][side])
		var brain := BotBrain.new()
		brain.name = "Brain"
		brain.seed_value = fight_seed + side
		brain.skill_range = Vector2(0.5, 0.5)
		brain.uses_kit = side == 0
		brain.patrol_radius = 2.0
		bot.add_child(brain)
		var to := -bot.global_position + centre
		bot.cmd.yaw = atan2(-to.x, -to.z)
		await v._settle(2)
		for w in bot.weapons:
			if w.visual:
				w.visual.queue_free()
			w.queue_free()
		bot.weapons.clear()
		bot.equip_weapon(Arsenal._make(weapon))
		bot.active_weapon_index = 0
		bot.health.max_health = 600.0
		bot.health.health = 600.0
		bot.protected_left = 0.0
		bot.thin(1)
		fighters.append(bot)
	await v._settle(5)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 50.0
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("melee_duel"))
	var csv := FileAccess.open(out_dir.path_join("melee_duel/paths.csv"), FileAccess.WRITE)
	csv.store_line("tick,ax,az,a_stagger,a_blade,bx,bz,b_stagger,b_blade")
	var shot := 0
	for tick in int(seconds * 60.0):
		for f in fighters:
			f.thin(1)
		var a := fighters[0]
		var b := fighters[1]
		var row := [str(tick)]
		for f in fighters:
			var blade := f.get_active_weapon() as MeleeWeapon
			var doing := "dead" if f.is_dead else ("guard" if blade != null and blade.is_blocking() else
					("windup_" + blade._windup_kind if blade != null and blade.is_winding_up() else "free"))
			row.append_array(["%.2f" % (f.global_position.x - centre.x), "%.2f" % (f.global_position.z - centre.z),
					"%.2f" % f.stagger_left, doing])
		csv.store_line(",".join(row))
		var mid := (a.global_position + b.global_position) * 0.5 + Vector3(0, 1.0, 0)
		if view == "top":
			cam.look_at_from_position(mid + Vector3(0, 9.0, 0.01), mid)
		else:
			cam.look_at_from_position(mid + Vector3(6.5, 1.2, 0.0), mid)
		await RenderingServer.frame_post_draw
		if tick % 3 != 0:
			continue
		var frame := v.get_viewport().get_texture().get_image()
		frame.resize(640, 360)
		frame.save_png(out_dir.path_join("melee_duel/%s_%03d.png" % [view, shot]))
		shot += 1
	csv.close()
	print("saved %d frames to melee_duel/" % shot)
	raid.queue_free()
