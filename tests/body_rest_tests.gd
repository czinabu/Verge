extends RefCounted
## Standing still skips the physics move (`Actor.rest_skip`): a body at
## rest on plain ground keeps its last move's outcome, and anything that
## changes (a move, a jump, being moved from outside, the ground going)
## brings the real move straight back. `-- --groups body_rest` runs just
## these.


static func run(t: Node) -> void:
	print("Body rest: a standing body skips its physics move")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	await t.frames(3)
	var bot := raid._add_bot(raid._map_nodes("spawn_bot")[0])
	bot.get_node("Brain").set_physics_process(false)
	bot.cmd = ActorCommand.new()
	await t.frames(40)
	var stood := bot.global_position
	t.check(bot.is_on_floor(), "the body stands on the range's floor")
	var skipped := 0
	for i in 16:
		await t.get_tree().physics_frame
		if bot._rest_skipped > 0:
			skipped += 1
	t.check(skipped >= 10, "most of its standing ticks skip the move (%d of 16)" % skipped)
	t.check(bot.global_position == stood and bot.is_on_floor(), "and it stays where it stood, on the floor")
	t.check(absf(bot.velocity.y) < 0.5, "with no fall speed built up while it rests (%.2f)" % bot.velocity.y)

	print("Body rest: anything that changes brings the move back")
	bot.cmd.move = Vector2(0.0, 1.0)
	await t.frames(20)
	t.check(bot.global_position.distance_to(stood) > 1.0, "asked to walk, it walks off at once")
	bot.cmd.move = Vector2.ZERO
	await t.frames(40)
	var landed := bot.global_position
	# Nobody is near, so the raid thins the bot: hold the press until a
	# step takes it (`Actor.ticks_now`).
	var highest := landed.y
	for i in 30:
		bot.cmd.jump_pressed = true
		await t.get_tree().physics_frame
		highest = maxf(highest, bot.global_position.y)
		if bot.velocity.y > 0.5:
			break
	bot.cmd.jump_pressed = false
	for i in 10:
		await t.get_tree().physics_frame
		highest = maxf(highest, bot.global_position.y)
	t.check(highest > landed.y + 0.2, "asked to jump from rest, it leaves the floor")
	await t.frames(90)
	bot.global_position = bot.global_position + Vector3(0.0, 3.0, 0.0)
	await t.frames(90)
	t.check(bot.global_position.y < landed.y + 0.5 and bot.is_on_floor(), "lifted off the floor from outside, it falls back down")
	Actor.rest_skip = false
	await t.frames(10)
	t.check(bot._rest_skipped == 0, "switched off, every tick moves")
	Actor.rest_skip = true
	raid.queue_free()
	await t.frames(2)
