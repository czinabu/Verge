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
			[Vector2(0, -1), PI, "back"], [Vector2(-1, -1), PI * 0.75, "back and left"]]:
		var moved := await _roll_way(t, bot, way[0])
		var heading := bot.roll_heading()
		t.check(absf(angle_difference(heading, way[1])) < 0.15, "a roll %s turns the body %.0f deg (%.0f)" % [way[2], rad_to_deg(way[1]), rad_to_deg(heading)])
		var local := bot.global_basis.orthonormalized().inverse() * moved
		var want := Vector3(-sin(way[1]), 0.0, -cos(way[1]))
		t.check(local.normalized().dot(want) > 0.95 and local.length() > 2.0, "and goes %s (%.1f m)" % [way[2], local.length()])

	print("Ground roll: the hit body tumbles low")
	t.check(is_zero_approx(bot.roll_low()), "standing, the hit body is up")
	var top_up := _top(bot)
	bot.stamina = bot.max_stamina
	bot.cmd.dash = true
	await t.get_tree().physics_frame
	bot.cmd.dash = false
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
