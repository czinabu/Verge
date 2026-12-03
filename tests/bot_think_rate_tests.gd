extends RefCounted
## A bot nobody is near (its body thinned past `Raid.half_detail_range`)
## searches for targets less often (`BotBrain.far_think_every`) than one a
## player is near (`BotBrain.THINK_EVERY`).


static func run(t: Node) -> void:
	print("Bot thinking: far bots search less often")
	var raid: Raid = await t._new_raid(57, true)
	var bots: Array = raid.bots.filter(func(b: Actor) -> bool: return b.has_node("Brain"))
	t.check(bots.size() >= 2, "a world with bots")
	if bots.size() < 2:
		await t._end_raid(raid)
		return
	var brain := (bots[0] as Actor).get_node("Brain") as BotBrain
	# Everyone near: every bot runs every tick.
	raid.full_detail_range = 1.0e6
	raid.half_detail_range = 1.0e6
	raid._detail_in = 0.0
	await t.frames(2)
	brain._think_left = 0.0
	await t.frames(3)
	t.check((bots[0] as Actor).tick_every == 1 and brain._think_left > 0.0 and brain._think_left <= BotBrain.THINK_EVERY,
			"a bot a player is near searches every %.1f s (%.2f s left)" % [BotBrain.THINK_EVERY, brain._think_left])
	# Nobody near: every bot is thinned to the far step.
	raid.full_detail_range = 0.0
	raid.half_detail_range = 0.0
	raid._detail_in = 0.0
	await t.frames(2)
	brain._think_left = 0.0
	await t.frames(raid.far_detail_step * 2 + 2)
	t.check((bots[0] as Actor).tick_every > 2 and brain._think_left > BotBrain.THINK_EVERY
			and brain._think_left <= brain.far_think_every,
			"a bot nobody is near searches every %.1f s (%.2f s left)" % [brain.far_think_every, brain._think_left])
	await t._end_raid(raid)
