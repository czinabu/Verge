extends RefCounted
## The ground dodge (Caleb's call): Alt on the ground is always a roll,
## whatever rig is worn; a roll out of a sprint keeps the sprint's pace;
## and the hit body goes as low as the tumbling model through the middle
## of it (`Actor.roll_low`, `HitBody.zones`). `-- --groups ground_roll`
## runs just these.


static func run(t: Node) -> void:
	print("Ground roll: one roll for everyone")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	await t.frames(3)
	var bot := raid._add_bot(raid._map_nodes("spawn_bot")[0])
	bot.get_node("Brain").set_physics_process(false)
	bot.cmd = ActorCommand.new()
	# Driven tick by tick from here, so never thinned (`Actor.ticks_now`).
	raid._detail_in = INF
	bot.thin(1)
	await t.frames(40)
	t.check(bot.is_on_floor(), "the body stands on the range's floor")

	Loadout.wear_rig(bot, "boots_thruster")
	t.check(bot.flight.enabled, "the boots go on")
	t.check(bot.dodge_style(true) == "roll", "in boots, the ground dodge is a roll")
	t.check(bot.dodge_style(false) == "jet_step", "in boots, the air dodge is the boots' own")
	Loadout.wear_rig(bot, "")
	t.check(bot.dodge_style(true) == "roll", "with no rig, a roll too")

	# A standing roll goes `roll_speed` for `roll_time`.
	var standing := await _roll(t, bot, false)
	var expect := bot.roll_speed * bot.roll_time
	t.check(standing > expect * 0.7 and standing < expect * 1.3, "a roll from a stand goes about %.1f m (%.1f m)" % [expect, standing])
	# A roll out of a sprint keeps the sprint's pace.
	var sprinting := await _roll(t, bot, true)
	t.check(sprinting >= standing - 0.05, "a roll from a sprint goes at least as far (%.1f m against %.1f m)" % [sprinting, standing])

	print("Ground roll: any way the move keys point")
	for way: Array in [[Vector2(-1, 0), PI / 2.0, "left"], [Vector2(1, 0), -PI / 2.0, "right"],
			[Vector2(-1, 1), PI * 0.25, "ahead and left"],
			[Vector2(0, -1), PI, "back"], [Vector2(-1, -1), PI * 0.75, "back and left"]]:
		var moved := await _roll_way(t, bot, way[0])
		var heading := bot.roll_heading()
		t.check(absf(angle_difference(heading, way[1])) < 0.15, "a roll %s turns the body %.0f deg (%.0f)" % [way[2], rad_to_deg(way[1]), rad_to_deg(heading)])
		var local := bot.global_basis.orthonormalized().inverse() * moved
		var want := Vector3(-sin(way[1]), 0.0, -cos(way[1]))
		t.check(local.normalized().dot(want) > 0.95 and local.length() > 2.0, "and goes %s (%.1f m)" % [way[2], local.length()])
		var back: bool = way[1] > bot.step_from
		t.check(bot.dodge_shown == ("backstep" if back else "roll"), "%s it is a %s" % [way[2], bot.dodge_shown])
		if back:
			t.check(is_zero_approx(bot.roll_low()), "and the hit body stays up")
	var stepped := await _roll_way(t, bot, Vector2.ZERO)
	t.check(bot.dodge_shown == "backstep" and (bot.global_basis.orthonormalized().inverse() * stepped).z > 1.5,
			"from a stand with no way held it steps back (%.1f m)" % stepped.length())

	print("Ground roll: the hit body tumbles low")
	t.check(is_zero_approx(bot.roll_low()), "standing, the hit body is up")
	var top_up := _top(bot)
	bot.stamina = bot.max_stamina
	bot.cmd.move = Vector2(0.0, 1.0)
	bot.cmd.dash = true
	await t.get_tree().physics_frame
	bot.cmd.dash = false
	bot.cmd.move = Vector2.ZERO
	var top_low := top_up
	for i in 30:
		await t.get_tree().physics_frame
		if bot.roll_low() >= 0.99:
			top_low = minf(top_low, _top(bot))
	t.check(top_low < top_up - 0.3, "mid-roll the hit body is low (top %.2f m against %.2f m)" % [top_low, top_up])
	await t.frames(30)
	t.check(is_zero_approx(bot.roll_low()), "after the roll it stands back up")
	raid.queue_free()
	await t.frames(2)
	await chains(t)
	await paces(t)
	await shown(t)


## Rolls `bot` forward, from a sprint or a stand, and returns how far the
## roll itself carried it.
static func _roll(t: Node, bot: Actor, sprint: bool) -> float:
	bot.stamina = bot.max_stamina
	await t.frames(60)
	if sprint:
		bot.cmd.move = Vector2(0.0, 1.0)
		bot.cmd.sprint = true
		await t.frames(60)
	var from := bot.global_position
	bot.cmd.move = Vector2(0.0, 1.0)
	bot.cmd.dash = true
	await t.get_tree().physics_frame
	bot.cmd.dash = false
	bot.cmd.sprint = false
	bot.cmd.move = Vector2.ZERO
	var start := Vector2(from.x, from.z)
	var ticks := 0
	while bot.dodge_left > 0.0 and ticks < 120:
		await t.get_tree().physics_frame
		ticks += 1
	var at := bot.global_position
	await t.frames(30)
	return Vector2(at.x, at.z).distance_to(start)


## Rolls `bot` with the move keys at `move`, letting go as it starts, and
## returns where the roll carried it (world, level).
static func _roll_way(t: Node, bot: Actor, move: Vector2) -> Vector3:
	bot.stamina = bot.max_stamina
	await t.frames(60)
	var from := bot.global_position
	bot.cmd.move = move
	bot.cmd.dash = true
	await t.get_tree().physics_frame
	bot.cmd.dash = false
	bot.cmd.move = Vector2.ZERO
	var ticks := 0
	while bot.dodge_left > 0.0 and ticks < 120:
		await t.get_tree().physics_frame
		ticks += 1
	var moved := bot.global_position - from
	await t.frames(60)
	return Vector3(moved.x, 0.0, moved.z)


## The highest point of the body's hit zones, above its feet.
static func _top(bot: Actor) -> float:
	var top := -INF
	for zone: Array in HitBody.zones(bot):
		top = maxf(top, maxf((zone[1] as Vector3).y, (zone[2] as Vector3).y) + float(zone[3]))
	return top - bot.global_position.y


## What a player holds at the end of a roll and presses during it: the burst
## and the pace it comes up at, a second roll asked for early, and a blow
## pressed on the way up.
static func chains(t: Node) -> void:
	print("Ground roll: chains")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	await t.frames(3)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p.max_stamina = 1000.0
	p.stamina = p.max_stamina
	p.global_position += Vector3(12.0, 0.0, 0.0)
	p._draw_weapon(Actor.FISTS)
	await t.frames(60)
	p.cmd.move = Vector2(0.0, 1.0)
	p.cmd.dash = true
	await t.get_tree().physics_frame
	p.cmd.dash = false
	await t.get_tree().physics_frame
	var off := Vector2(p.velocity.x, p.velocity.z).length()
	t.check(off > p.roll_speed * 1.15, "a roll bursts off the line (%.1f m/s)" % off)
	while p.dodge_left > 0.1:
		await t.get_tree().physics_frame
	p.cmd.primary_pressed = true
	await t.get_tree().physics_frame
	p.cmd.primary_pressed = false
	t.check(p.fists.swing_arc() < 0.0 and not p.fists.is_winding_up(), "a blow pressed in the roll waits for the feet")
	while p.dodge_left > 0.0:
		await t.get_tree().physics_frame
	var up := Vector2(p.velocity.x, p.velocity.z).length()
	t.check(up < off * 0.85, "it comes up at about a run (%.1f m/s)" % up)
	var threw := false
	for i in 8:
		await t.get_tree().physics_frame
		threw = threw or p.fists.is_winding_up()
	t.check(threw, "and the blow is thrown as the body comes up")
	await t.frames(60)
	# Asked for a moment before the last one has rested, the next still goes.
	p.cmd.dash = true
	await t.get_tree().physics_frame
	p.cmd.dash = false
	while p._dash_cd > 0.1:
		await t.get_tree().physics_frame
	p.cmd.dash = true
	await t.get_tree().physics_frame
	p.cmd.dash = false
	var again := false
	for i in 10:
		await t.get_tree().physics_frame
		again = again or p.dodge_left > 0.0
	t.check(again, "a second roll pressed a moment early goes as soon as it can")
	raid.queue_free()
	await t.frames(2)


## The roll follows the way in: further and flatter the faster the body runs,
## its path bent into the roll's own, pushed off the foot coming down.
static func paces(t: Node) -> void:
	print("Ground roll: the way in")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await t.frames(5)
	var p := raid.player
	p.protected_left = 0.0
	p.max_stamina = 1000.0
	var home := p.global_position + Vector3(12.0, 0.0, 8.0)
	var skin := p.get_node("Skin")
	var went: Array[float] = []
	var clips: Array[String] = []
	for way: Array in [[0.0, false], [1.0, false], [1.0, true]]:
		p.global_position = home
		p.stamina = p.max_stamina
		p.cmd.move = Vector2(0.0, way[0])
		p.cmd.sprint = way[1]
		await t.frames(60)
		p.cmd.move = Vector2(0.0, 1.0)
		var from := p.global_position
		p.cmd.dash = true
		await t.frames(1)
		p.cmd.dash = false
		await t.frames(1)
		clips.append(skin._anims[skin._current])
		while p.dodge_left > 0.0:
			await t.frames(1)
		went.append(from.distance_to(p.global_position))
		await t.frames(30)
	t.check(went[1] > went[0] + 0.5 and went[2] > went[1] + 0.5,
			"a stand, a run and a sprint each roll further (%.1f, %.1f, %.1f m)" % went)
	t.check(clips[0].begins_with("Roll") and clips[2].begins_with("Dive") and clips[1] != clips[0] and clips[1] != clips[2],
			"from a tuck to a long dive (%s)" % ", ".join(clips))
	# Running ahead, rolled to the left: the path bends round.
	p.global_position = home
	p.stamina = p.max_stamina
	p.cmd.sprint = false
	await t.frames(60)
	var last := Vector2(p.velocity.x, p.velocity.z)
	p.cmd.move = Vector2(-1.0, 0.0)
	p.cmd.dash = true
	var sharpest := 0.0
	for i in 12:
		await t.get_tree().physics_frame
		p.cmd.dash = false
		var now := Vector2(p.velocity.x, p.velocity.z)
		sharpest = maxf(sharpest, absf(rad_to_deg(last.angle_to(now))))
		last = now
	t.check(sharpest < 35.0, "a run bends into a roll to the side (%.0f deg a tick at most)" % sharpest)
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


## The model through each roll: a leap into it, then on the ground, over a shoulder and
## never on the crown of the head, and no bone thrown about on the way out.
static func shown(t: Node) -> void:
	print("Ground roll: the body")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await t.frames(5)
	var p := raid.player
	p.protected_left = 0.0
	p.max_stamina = 1000.0
	p.stamina = p.max_stamina
	var home := p.global_position + Vector3(12.0, 0.0, 4.0)
	var skin := p.get_node("Skin")
	var skeleton: Skeleton3D = skin._skeleton
	var at := {}
	skeleton.skeleton_updated.connect(func() -> void:
		for bone: String in ["Head", "Hips", "Foot.L", "Foot.R", "UpperArm.L", "UpperArm.R"]:
			at[bone] = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)))
	for way: Array in [[Vector2(0, 1), "ahead", ""], [Vector2(-1, 0), "left", ""], [Vector2(1, 0), "right", ""], [Vector2(0, -1), "back", "backstep"]]:
		p.global_position = home
		p.cmd.move = way[0]
		await t.frames(50)
		p.cmd.dash = true
		await t.frames(1)
		p.cmd.dash = false
		var key: String = skin._current
		t.check(key in skin.ROLLS and key.begins_with("backstep") == (way[2] == "backstep"), "rolling %s goes over the right way (%s)" % [way[1], key])
		var slid := 0.0
		var leapt := 0.0
		var high := 0.0
		var crown := -1.0
		var last := {}
		while p.dodge_left > 0.0:
			await t.frames(1)
			var floor_y := p.global_position.y
			var lowest := INF
			for bone: String in at:
				var pose: Transform3D = at[bone]
				lowest = minf(lowest, pose.origin.y - floor_y)
				if bone.begins_with("Foot") and last.has(bone) and pose.origin.y - floor_y < 0.13 \
						and (last[bone] as Transform3D).origin.y - floor_y < 0.13:
					var by := pose.origin - (last[bone] as Transform3D).origin
					slid += Vector2(by.x, by.z).length()
			if p.dodge_left > p.dodge_time * 0.52:
				leapt = maxf(leapt, lowest)
			else:
				high = maxf(high, lowest)
			var head: Transform3D = at["Head"]
			if head.origin.y - floor_y < 0.25:
				crown = maxf(crown, -head.basis.orthonormalized().y.y)
			last = at.duplicate()
		t.check(leapt > (0.4 if way[2] == "" else 0.13), "it is jumped into (its lowest joint %.2f m up)" % leapt)
		t.check(high < 0.32, "and tumbles along the ground (its lowest joint %.2f m up at most)" % high)
		t.check(crown < 0.9, "it goes over a shoulder, not the crown of the head (%.2f)" % crown)
		t.check(slid < 1.6, "planted feet slide little (%.2f m)" % slid)
		p.cmd.move = Vector2.ZERO
		await t.frames(50)
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
