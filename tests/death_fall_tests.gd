extends RefCounted
## Bodies falling the way the killing shot pushed them: the killing hit's
## `Actor.hit_mark` kept on the dead body (`HIT_NONE` for a death with no
## place), and `ActorSkin._death_fall` picking the pack's backward or
## forward death and turning the body away from the shot
## (`Locomotion.death_turn`).


static func run(t: Node) -> void:
	print("Death falls")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine", "blade_scrap", "frame_trooper"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	raid.zone_rules = false
	# A floor high above the map, out of the void and away from everything.
	var at := raid.player.global_position + Vector3(0, 300, 0)
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(200, 1, 200)
	floor.add_child(shape)
	raid.add_child(floor)
	floor.global_position = at
	await t.frames(10)
	# [name, where the shot comes from (the body's frame), the clip, the turn]
	var cases := [
		["front", Vector3(0, 0, -1), "death", 0.0],
		["behind", Vector3(0, 0, 1), "death_forward", 0.0],
		["left", Vector3(-1, 0, 0), "death", 0.0],
		["right", Vector3(1, 0, 0), "death", 0.0],
		["ahead_right", Vector3(0.7, 0, -0.7), "death", -PI / 4.0],
		["behind_left", Vector3(-0.7, 0, 0.7), "death_forward", -PI / 4.0],
		["storm", Vector3.ZERO, "death", 0.0],
	]
	var most := deg_to_rad(75.0)
	for k in cases.size():
		var c: Array = cases[k]
		var bot := raid.spawn_bot("Fall%d" % k, at + Vector3(k * 6.0, 0.6, 0), 500 + k, false, "", -2,
				["rifle_carbine", "frame_trooper"])
		bot.thin(1)
		var brain := bot.get_node_or_null("Brain")
		if brain:
			brain.process_mode = Node.PROCESS_MODE_DISABLED
		await t.frames(10)
		bot.protected_left = 0.0
		bot.health.health = 10.0
		var from: Vector3 = c[1]
		if from == Vector3.ZERO:
			Combat.deal(bot, DamageInfo.make(50.0, null, "storm"))
		else:
			var shooter := Node3D.new()
			raid.add_child(shooter)
			shooter.global_position = bot.global_position + bot.global_basis * (from * 8.0)
			Combat.deal(bot, DamageInfo.make(50.0, shooter, "bullet",
					bot.global_position + bot.global_basis * Vector3(0.0, 0.72 * bot.eye_height, 0.0)))
			shooter.free()
		t.check(bot.is_dead, "%s: the shot kills" % c[0])
		var none := Actor.hit_zone(bot.hit_mark) == Actor.HIT_NONE
		t.check(none == (from == Vector3.ZERO), "%s: the body keeps the killing mark%s" % [c[0],
				" (a death with no place)" if none else ""])
		await t.frames(20)
		var skin: Node = bot.get_node_or_null("Skin")
		if skin == null or skin.locomotion == null:
			t.check(false, "%s: the body has a skin" % c[0])
			continue
		t.check(skin._death_key == c[2], "%s: it plays %s (%s)" % [c[0], c[2], skin._death_key])
		var turn: float = skin.locomotion.death_turn
		var want: float = c[3]
		if c[0] in ["left", "right"]:
			want = most * (1.0 if c[0] == "left" else -1.0)
		t.check(absf(turn - want) < 0.05, "%s: it turns %.0f° to go down away from the shot (%.0f°)"
				% [c[0], rad_to_deg(want), rad_to_deg(turn)])
	# A client takes the mark from the state and kills the body after it:
	# with no authority, a placeless kill leaves the mark it was given.
	var bot := raid.spawn_bot("FallClient", at + Vector3(0, 0.6, 12), 600, false, "", -2, ["rifle_carbine", "frame_trooper"])
	var brain := bot.get_node_or_null("Brain")
	if brain:
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	await t.frames(10)
	var mark := (5 << 10) | (Actor.HIT_CHEST << 5) | 16
	bot.hit_mark = mark
	Combat.authoritative = false
	bot.kill("bullet")
	Combat.authoritative = true
	t.check(bot.hit_mark == mark, "a client's body keeps the server's killing mark")
	await t.frames(20)
	var skin: Node = bot.get_node_or_null("Skin")
	t.check(skin != null and skin._death_key == "death_forward", "and falls the same way the server's did")
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
