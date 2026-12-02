extends RefCounted
## Picking up scrip (`ScripCoins`, `Hud.ScripHolo`, DESIGN.md "Scrip
## piles"): a fresh pile bursts out and settles hovering, draws towards a
## player walking up, streams into whoever takes it with a chime that
## climbs over a streak, sinks away when nobody does, and the watch counts
## the total up. On the Test Range, the chits stepped by hand.

const STEP := 1.0 / 60.0


static func run(t: Node) -> void:
	print("Scrip coins: the burst, the hover, the pull and the stream")
	var world := Worlds.get_world("range")
	var raid := world.new_raid()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(world, 7)
	await t.frames(5)
	var me := raid.player
	_check_counts(t)
	await _check_life(t, raid, me)
	await _check_fade(t, raid, me)
	_check_watch_count(t)
	await t._end_raid(raid)


static func _check_counts(t: Node) -> void:
	var coins := ScripCoins.new()
	t.check(coins.count_for(400, false) > coins.count_for(20, false)
			and coins.count_for(400, true) > coins.count_for(400, false)
			and coins.count_for(1000000, false) == coins.max_count,
			"scrip coins: a bigger pile shows more chits, a bounty more still, up to a cap")
	coins.free()


static func _pile(raid: Raid, at: Vector3, scrip: int) -> LootContainer:
	return raid.spawn_container([], true, "Test's scrip", at, scrip, 0)


static func _steps(coins: ScripCoins, seconds: float) -> void:
	for i in int(seconds / STEP):
		if not is_instance_valid(coins) or coins.is_queued_for_deletion():
			return
		coins.step(STEP)


static func _middle(coins: ScripCoins) -> Vector3:
	var sum := Vector3.ZERO
	for p in coins.positions():
		sum += p
	return sum / maxf(coins.chit_count(), 1.0)


static func _check_life(t: Node, raid: Raid, me: Actor) -> void:
	var spot := me.global_position + Vector3(8.0, 0.0, 0.0)
	var pile := _pile(raid, spot, 400)
	var coins := ScripCoins.make(pile, raid, true)
	coins.set_process(false)
	_steps(coins, 0.25)
	var up: int = Array(coins.positions()).filter(func(p: Vector3) -> bool: return p.y > spot.y + 0.3).size()
	var out: int = Array(coins.positions()).filter(func(p: Vector3) -> bool:
		return Vector2(p.x - spot.x, p.z - spot.z).length() > 0.3).size()
	t.check(coins.phase == ScripCoins.Phase.BURST and up > coins.chit_count() / 2 and out > coins.chit_count() / 2,
			"scrip coins: a fresh pile bursts its chits up and out")
	_steps(coins, 2.0)
	var hovering: bool = Array(coins.positions()).all(func(p: Vector3) -> bool:
		var flat := Vector2(p.x - spot.x, p.z - spot.z).length()
		return flat <= coins.hover_radius.y + 0.05 and p.y > spot.y + coins.hover_height.x - 0.1 \
				and p.y < spot.y + coins.hover_height.y + 0.1)
	t.check(coins.phase == ScripCoins.Phase.HOVER and hovering,
			"scrip coins: then they settle, hovering in a ring over the pile")
	# Walking up draws the swarm towards you.
	var before := _middle(coins)
	me.global_position = spot + Vector3(-2.0, 0.0, 0.0)
	await t.frames(2)
	_steps(coins, 1.0)
	var lean := _middle(coins) - before
	t.check(lean.x < -0.12, "scrip coins: a player walking up draws the swarm towards them (%.2f m)" % -lean.x)
	# Stepping on it takes the scrip (the range pays none, nothing found
	# there comes home: the pile emptying is what counts), and the chits
	# stream into you.
	var pile_id := pile.get_instance_id()
	me.global_position = spot
	var taken: bool = await t._wait_until(func() -> bool: return _emptied(pile_id), 30)
	t.check(taken, "scrip coins: running over the pile takes its scrip")
	await t.frames(1)
	coins.step(STEP)
	t.check(coins.phase == ScripCoins.Phase.STREAM and coins.taker == me,
			"scrip coins: the chits stream into whoever took it")
	var chest := me.global_position + Vector3(0.0, 1.15, 0.0)
	var mid := 0.0
	var mid_step := int(0.25 / STEP)
	for i in mid_step:
		coins.step(STEP)
	for p in coins.positions():
		mid = maxf(mid, Vector2(p.x - chest.x, p.z - chest.z).length())
	t.check(mid > 0.2, "scrip coins: they swirl round on the way in, not in a straight line")
	var count := coins.chit_count()
	_steps(coins, 3.0)
	print("  landed %d of %d, %d chimes" % [coins.landed, count, coins.chimes])
	t.check(coins.landed == count and coins.chimes > 1 and coins.is_queued_for_deletion(),
			"scrip coins: every chit lands, chiming %d times, and the swarm is gone" % coins.chimes)
	# A second pile soon after climbs on up the scale.
	var next := _pile(raid, spot + Vector3(0.0, 0.0, 6.0), 100)
	var more := ScripCoins.make(next, raid, false)
	more.set_process(false)
	me.global_position = next.global_position
	var next_id := next.get_instance_id()
	await t._wait_until(func() -> bool: return _emptied(next_id), 30)
	await t.frames(1)
	more.step(STEP)
	t.check(more.phase == ScripCoins.Phase.STREAM and more.first_note > 0,
			"scrip coins: a pile taken soon after starts higher up the scale (a streak)")
	_steps(more, 3.0)


static func _emptied(id: int) -> bool:
	var pile := instance_from_id(id) as LootContainer
	return pile == null or pile.is_queued_for_deletion() or pile.scrip <= 0


static func _check_fade(t: Node, raid: Raid, me: Actor) -> void:
	var spot := me.global_position + Vector3(0.0, 0.0, -30.0)
	var pile := _pile(raid, spot, 80)
	var coins := ScripCoins.make(pile, raid, false)
	coins.set_process(false)
	coins.step(STEP)
	t.check(coins.phase == ScripCoins.Phase.HOVER, "scrip coins: a pile there on arrival is already hovering")
	pile.queue_free()
	await t.frames(1)
	coins.step(STEP)
	t.check(coins.phase == ScripCoins.Phase.FADE, "scrip coins: a pile gone with nobody near sinks away")
	_steps(coins, coins.fade_time + 0.2)
	t.check(coins.is_queued_for_deletion(), "scrip coins: and is gone once it has")


static func _check_watch_count(t: Node) -> void:
	var holo := Hud.ScripHolo.new()
	holo.track(250, STEP)
	t.check(holo.count == 250.0 and holo.shown == 0.0, "scrip watch: what you carry at the start is not counted up")
	holo.track(650, STEP)
	var waited := 0.0
	while holo.count < 650.0 and waited < 3.0:
		holo.track(650, STEP)
		waited += STEP
	t.check(holo.gain == 400 and holo.count == 650.0 and holo.shown > 0.0
			and waited <= holo.lag + holo.tick_time + 0.1,
			"scrip watch: a pickup counts the total up on the watch, +%d, in %.2f s" % [holo.gain, waited])
	t.check(holo.glow() > 0.0, "scrip watch: the face glows gold while it counts")
	for i in int((holo.hold_time + holo.fade_time + 0.2) / STEP):
		holo.track(650, STEP)
	t.check(holo.shown == 0.0, "scrip watch: it holds a moment and fades")
	holo.track(0, STEP)
	t.check(holo.count == 0.0 and holo.shown == 0.0, "scrip watch: banking or dying drops the count quietly")
	holo.free()
