extends RefCounted
## Checks that a full enemy budget (`Raid.enemy_budget`, docs/systems/bots.md)
## still leaves places for rival raiders and world events: the army keeps the
## raiders' places free, soldiers nobody would miss stand down for a warlord,
## and a scheduled war event waits for room instead of being lost.
## The other groups run with no budget, so only this one sees it bind.

const WarSchedule := preload("res://core/war/war_schedule.gd")
## Wednesday 2 December 2026, 8 pm Eastern: War night.
const NIGHT := 1796230800 + 8 * 3600


static func run(t: Node) -> void:
	var frozen := WarSchedule.frozen_at
	var cap := Raid.enemy_cap
	Raid.enemy_cap = 8
	await _shares(t)
	await _war_night(t)
	await _nobody_free(t)
	Raid.enemy_cap = cap
	WarSchedule.frozen_at = frozen


static func _raid(t: Node, seed_value: int) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(Worlds.get_world("ashfront"), seed_value)
	_still(raid)
	return raid


static func _still(raid: Raid) -> void:
	raid.set_physics_process(false)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)


static func _shares(t: Node) -> void:
	print("Enemy budget: raiders get their places")
	var raid := _raid(t, 91)
	await t.frames(2)
	var world := raid.world
	var cap := raid.enemy_budget()
	t.check(raid.enemy_room() == world.raider_count, "the army leaves the raiders their %d places (%d free)" % [world.raider_count, raid.enemy_room()])
	raid.war.intensity = 1.0
	for i in 400:
		raid._tick_bots(1.0)
	t.check(raid.enemy_room() == world.raider_count, "and does not take them in a hot war (%d free)" % raid.enemy_room())
	for i in 400:
		raid._tick_raiders(1.0)
	_still(raid)
	t.check(raid.raiders.size() == world.raider_count and raid.bots.size() == cap,
			"every raider drops in, up to the budget (%d of %d)" % [raid.bots.size(), cap])
	# A raider and the core boss fall: the army leaves both places alone.
	raid._remove_actor(raid.raiders[0].bot)
	raid._remove_actor(raid._bosses[0].bot)
	for i in 100:
		raid._tick_bots(1.0)
	t.check(raid.enemy_room() == 2, "a fallen raider's and boss's places wait for them (%d free)" % raid.enemy_room())
	raid.queue_free()
	await t.frames(2)


static func _war_night(t: Node) -> void:
	print("Enemy budget: War night starts in a full world")
	var raid := _raid(t, 92)
	var world := raid.world
	while raid.raiders.size() < world.raider_count and raid.spawn_raider() != null:
		pass
	_still(raid)
	await t.frames(2)
	var cap := raid.enemy_budget()
	t.check(raid.enemy_room() == 0, "the world is full (%d of %d)" % [raid.bots.size(), cap])
	var army := raid._standing_bots()
	WarSchedule.frozen_at = NIGHT - 30
	raid._tick_schedule(0.1)
	WarSchedule.frozen_at = NIGHT + 1
	raid._tick_schedule(0.1)
	_still(raid)
	t.check(raid.event.get("title", "") == "War night" and raid._event_bots.size() == 1 + world.warlord_escort,
			"the warlord and escort arrive at 8 pm (%s)" % [raid.event])
	t.check(raid.bots.size() <= cap and raid._standing_bots() == army - 3 and raid.raiders.size() == world.raider_count,
			"three soldiers stood down for them, and no raider (%d of %d)" % [raid.bots.size(), cap])
	raid.end_event()
	for i in 200:
		raid._tick_bots(1.0)
	t.check(raid._standing_bots() == army, "the army fills up again afterwards (%d of %d)" % [raid._standing_bots(), army])
	raid.queue_free()
	await t.frames(2)


static func _nobody_free(t: Node) -> void:
	print("Enemy budget: an event waits when nobody can leave unseen")
	var raid := _raid(t, 93)
	var world := raid.world
	while raid.raiders.size() < world.raider_count and raid.spawn_raider() != null:
		pass
	var actor: Actor = raid.add_player([], {}, "Watcher", "watcher")
	_still(raid)
	await t.frames(2)
	# The whole army stands round the player: none may vanish.
	for k in raid.bots.size():
		raid.bots[k].global_position = actor.global_position + Vector3(20.0 + k, 0.0, 0.0)
	var before := raid.bots.size()
	WarSchedule.frozen_at = NIGHT - 30
	raid._tick_schedule(0.1)
	WarSchedule.frozen_at = NIGHT + 1
	raid._tick_schedule(0.1)
	t.check(raid.event.is_empty() and raid.bots.size() == before, "nobody vanishes in front of a player")
	# Three soldiers fall: the army holds their places for the event.
	var soldiers := raid.bots.filter(func(b: Actor) -> bool: return not raid._is_extra(b))
	for i in 3:
		raid._remove_actor(soldiers[i])
	for i in 60:
		raid._tick_bots(1.0)
	t.check(raid.enemy_room() == 3, "the army sends nobody new while War night waits (%d free)" % raid.enemy_room())
	raid._tick_schedule(1.1)
	t.check(raid.event.get("title", "") == "War night" and raid._slot_waiting.is_empty(), "War night starts once there is room")
	raid.queue_free()
	await t.frames(2)
