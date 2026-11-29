extends RefCounted
## `--melee-hits-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --melee-hits-only` films a blade landing on a bot that
## holds one (the reactive melee pass: the shove, the hit stun's reel, the
## struck body's hitstop, a one-hander's heavy staggering), frame by frame.


## Saves every other tick of a three-cut combo and a heavy on a bot
## standing ready, as `melee_hits/<view>_NNN.png`: `view=side` (the
## default), `view=shoulder` or `view=eyes` (30 a second plays them at the
## game's speed; run with `--fixed-fps 60`).
## `weapon=hammer_breaker` swings another melee weapon, `guard` has the bot
## hold its guard up through it, to compare.
const Arsenal := preload("res://tests/melee_arsenal_tests.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var weapon := "blade_scrap"
	for arg in args:
		if arg.begins_with("weapon="):
			weapon = arg.substr(7)
	var guard := args.has("guard")
	var view := "side"
	for arg in args:
		if arg.begins_with("view="):
			view = arg.substr(5)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, [weapon, "frame_trooper"])
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	raid.zone_rules = false
	var p := raid.player
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i].item_id == weapon:
			p._draw_weapon(i)
	await v._settle(40)
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(400, 1, 400)
	floor.add_child(shape)
	var slab := MeshInstance3D.new()
	slab.mesh = BoxMesh.new()
	(slab.mesh as BoxMesh).size = Vector3(400, 1, 400)
	floor.add_child(slab)
	raid.add_child(floor)
	floor.global_position = p.global_position + Vector3(0, 300, 0)
	p.global_position = floor.global_position + Vector3(0, 0.6, 0)
	p.velocity = Vector3.ZERO
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	# An army bot, as the world made it, given a blade (its brain stays off;
	# the film drives it).
	var foe := raid.spawn_bot("Foe", p.global_position + Vector3(0, 0, -2.2), 300)
	await v._settle(3)
	var brain := foe.get_node_or_null("Brain")
	if brain:
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	foe.global_position = p.global_position + Vector3(0, 0, -2.2)
	foe.velocity = Vector3.ZERO
	foe.thin(1)
	for w in foe.weapons:
		if w.visual:
			w.visual.queue_free()
		w.queue_free()
	foe.weapons.clear()
	foe.equip_weapon(Arsenal._make("blade_scrap"))
	foe.active_weapon_index = 0
	await v._settle(2)
	foe.health.max_health = 2000.0
	foe.health.health = 2000.0
	foe.protected_left = 0.0
	p.protected_left = 0.0
	p.stamina = p.max_stamina
	foe.cmd.yaw = PI
	foe.cmd.aim_dir = Vector3.BACK
	foe.cmd.secondary = guard
	await v._settle(50)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	cam.fov = 45.0
	# From the eyes, the game's own first-person camera (its view kick and
	# all), driven by the film rather than the mouse.
	var controller: PlayerController = null
	if view == "eyes":
		controller = PlayerController.new()
		controller.setup(p)
		raid.add_child(controller)
		await v._settle(5)
		controller.set_physics_process(false)
		controller.view_mode = PlayerController.ViewMode.FIRST
		controller.camera.current = true
		controller.pitch = -0.1
		p.cmd.pitch = controller.pitch
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("melee_hits"))
	# The presses: [tick, "tap" or "hold"], about 0.6 s apart for the
	# combo, then a held heavy.
	var presses := {6: "tap", 42: "tap", 78: "tap", 130: "hold"}
	var held_until := -1
	var shot := 0
	for tick in 220:
		p.cmd.primary_pressed = false
		if presses.has(tick):
			p.cmd.primary_pressed = true
			p.cmd.primary = true
			held_until = tick + (2 if presses[tick] == "tap" else int(0.4 * 60.0))
		if tick == held_until:
			p.cmd.primary = false
		p.stamina = p.max_stamina
		var to := foe.global_position - p.global_position
		to.y = 0.0
		p.cmd.aim_dir = to.normalized()
		p.cmd.yaw = atan2(-to.x, -to.z)
		var mid := (p.global_position + foe.global_position) * 0.5 + Vector3(0, 1.0, 0)
		var right := p.global_basis.x
		var back := p.global_basis.z
		match view:
			"side":
				cam.look_at_from_position(mid + right * 3.4 + Vector3(0, 0.3, 0), mid)
			"shoulder":
				var from := p.global_position + back * 2.6 + right * 0.8 + Vector3(0, 1.9, 0)
				cam.look_at_from_position(from, foe.global_position + Vector3(0, 1.1, 0))
			_:
				controller.yaw = p.cmd.yaw
				p.cmd.pitch = controller.pitch
		# Run with --fixed-fps 60: one drawn frame is one tick.
		await RenderingServer.frame_post_draw
		if tick % 2 == 1:
			continue
		var frame := v.get_viewport().get_texture().get_image()
		frame.resize(640, 360)
		frame.save_png(out_dir.path_join("melee_hits/%s_%03d.png" % [view, shot]))
		shot += 1
	print("saved %d frames a view to melee_hits/" % shot)
	raid.queue_free()
