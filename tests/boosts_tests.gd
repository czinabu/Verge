extends RefCounted
## The `boosts` checks: carried boosts (`Boosts`, docs/systems/boosts.md),
## the warmers and warming drinks for the cold and the stamina drinks with
## their crash. The rules on their own first, then used from the pack on
## the Test Range, made cold for the test. The test runner finds this file
## by itself.


static func run(t: Node) -> void:
	_items(t)
	_warmth_rules(t)
	_stim_rules(t)
	_wire(t)
	await _in_a_world(t)


static func _items(t: Node) -> void:
	print("Boosts: the items")
	for id: String in ["frost_ember_core", "frost_amber_flask", "ashfront_soot_draught", "frost_ember_ration",
			"ashfront_trench_ampoule"]:
		t.check(ItemDB.has_item(id) and Boosts.usable(id), "%s is a boost the pack can use" % id)
		t.check(not Boosts.describe(id).is_empty(), "%s says on its card what it does" % id)
	t.check(not Boosts.usable("medkit") and not Boosts.usable("rifle_carbine"), "a medkit or a gun is no boost")
	t.check(ItemDB.has_tag("frost_ember_ration", "heal") and ItemDB.has_tag("ashfront_trench_ampoule", "heal"),
			"the ration and the ampoule are still heals, with a boost in them")
	t.check(Boosts.use_time("frost_ember_core", 3.0) == 1.5 and Boosts.use_time("frost_amber_flask", 3.0) == 3.0
			and Boosts.use_time("ashfront_soot_draught", 3.0) == 2.5 and Boosts.use_time("medkit", 3.0) == 3.0,
			"a warmer takes 1.5 s, a warming drink 3 s, a stim 2.5 s, a heal as it always did")


static func _warmth_rules(t: Node) -> void:
	print("Boosts: warmth")
	var body := Actor.new()
	var boosts := body.boosts
	t.check(boosts.take("frost_ember_core", body) and is_equal_approx(boosts.insulation(), 0.15),
			"a warmer keeps out 15% of the cold")
	boosts.take("frost_ember_core", body)
	t.check(boosts.warmers.size() == 2 and is_equal_approx(boosts.insulation(), Boosts.WARMERS_CAP),
			"two warmers keep out no more than 25% together")
	boosts.tick(100.0)
	boosts.take("frost_ember_core", body)
	t.check(boosts.warmers.size() == 2 and boosts.warmers.max() == 180.0 and boosts.warmers.min() < 81.0,
			"a third refreshes the one nearest out, never a third burning")
	body.body_heat = 40.0
	boosts.take("frost_amber_flask", body)
	t.check(is_equal_approx(body.body_heat, 70.0) and boosts.guarded() and is_equal_approx(boosts.insulation(), 0.5),
			"a warming drink warms you by 30, guards you from the cold and keeps out 25% more")
	boosts.tick(16.0)
	t.check(not boosts.guarded() and boosts.drink_left > 0.0, "its guard is over after 15 s, its warmth goes on")
	boosts.take("frost_amber_flask", body)
	t.check(is_equal_approx(boosts.drink_left, 60.0) and is_equal_approx(boosts.insulation(), 0.5),
			"another drink refreshes it, never stacks")
	# With the best cold frame the sum is capped.
	body.frame_id = "frame_beacon_warden"
	t.check(is_equal_approx(Raid.insulation_of(body), Boosts.INSULATION_CAP),
			"a frame and boosts together keep out no more than 85%")
	boosts.tick(200.0)
	t.check(not boosts.warm() and is_equal_approx(Raid.insulation_of(body), 0.55),
			"all burnt out, the frame keeps out its own share")
	body.frame_id = ""
	t.check(is_equal_approx(Raid.insulation_of(body), 0.0), "no frame, no boosts: nothing is kept out")
	body.free()


static func _stim_rules(t: Node) -> void:
	print("Boosts: stamina drinks")
	var body := Actor.new()
	var boosts := body.boosts
	body.stamina = 30.0
	boosts.take("ashfront_soot_draught", body)
	t.check(is_equal_approx(body.stamina, 70.0) and is_equal_approx(boosts.regen_mult(), 1.5)
			and is_equal_approx(boosts.cost_mult(), 0.75),
			"a stim gives back 40 stamina, regen half as fast again and costs a quarter less")
	boosts.tick(46.0)
	t.check(boosts.stim_left == 0.0 and not boosts.crashing() and is_equal_approx(boosts.regen_mult(), 1.0),
			"one dose wears off with no crash")
	boosts.take("ashfront_soot_draught", body)
	boosts.tick(10.0)
	boosts.take("ashfront_soot_draught", body)
	t.check(is_equal_approx(boosts.stim_left, 45.0) and boosts.stim_doses == 1,
			"another before it wears off restarts it and stacks a dose")
	boosts.take("ashfront_soot_draught", body)
	boosts.tick(46.0)
	t.check(boosts.crashing() and is_equal_approx(boosts.crash_left, 40.0) and is_equal_approx(boosts.regen_mult(), 0.7),
			"when it wears off, the crash: 30%% slower regen, 20 s a stacked dose (%.0f s)" % boosts.crash_left)
	boosts.take("ashfront_soot_draught", body)
	t.check(boosts.stim_doses == 1 and is_equal_approx(boosts.regen_mult(), 1.5 * 0.7),
			"a dose in the crash helps, but stacks another crash")
	boosts.clear()
	t.check(not boosts.crashing() and boosts.stim_left == 0.0 and not boosts.warm(), "clear takes them all")
	# The spend: a dash costs less under a stim.
	body.stamina = 100.0
	boosts.take("ashfront_soot_draught", body)
	body.spend_stamina(20.0)
	t.check(is_equal_approx(body.stamina, 85.0), "a 20 stamina dash costs 15 under a stim (%.1f left)" % body.stamina)
	body.free()


## What crosses the wire: the owner's whole timers, and the bits on the body.
static func _wire(t: Node) -> void:
	print("Boosts: online")
	var body := Actor.new()
	body.boosts.take("frost_ember_core", body)
	body.boosts.take("frost_amber_flask", body)
	body.boosts.take("ashfront_soot_draught", body)
	body.boosts.take("ashfront_soot_draught", body)
	var copy := Boosts.new()
	copy.unpack(body.boosts.pack())
	t.check(copy.pack() == body.boosts.pack(), "the owner's game gets every timer as the server has it")
	copy.unpack(["junk"])
	t.check(copy.pack() == body.boosts.pack(), "a broken message changes nothing")
	var bits := body.boosts.state_bits()
	t.check(bits & ActorCommand.STATE_WARMED != 0 and bits & ActorCommand.STATE_STEAMING != 0
			and bits & ActorCommand.STATE_STIMMED != 0 and bits & ActorCommand.STATE_CRASHED == 0,
			"the state carries the warmth, the steam and the stim")
	var all := ActorCommand.STATE_WARMED | ActorCommand.STATE_STEAMING | ActorCommand.STATE_STIMMED \
			| ActorCommand.STATE_CRASHED
	t.check(all & (ActorCommand.HELD_MASK | ActorCommand.ONE_SHOT_MASK | ActorCommand.STATE_HOVERING
			| ActorCommand.STATE_SHELTERED | ActorCommand.STATE_SIGN_OUT_BEACON | ActorCommand.STATE_CHILLED
			| ActorCommand.STATE_KNOCKED_DOWN | ActorCommand.STATE_HEALING) == 0,
			"those bits are no input and no other state")
	var cmd := ActorCommand.new()
	var sent := cmd.to_array()
	sent[ActorCommand.FLAGS_INDEX] = float(int(sent[ActorCommand.FLAGS_INDEX]) | bits)
	var seen := Boosts.new()
	seen.show_bits(int(ActorCommand._number(sent[ActorCommand.FLAGS_INDEX])))
	t.check(seen.looks_warm() and seen.looks_steaming() and seen.looks_stimmed() and not seen.looks_crashed()
			and seen.stim_left == 0.0, "someone else's body shows them from the bits alone, as numbers do not travel")
	body.free()


static func _in_a_world(t: Node) -> void:
	print("Boosts: used from the pack")
	var world := Worlds.get_world("range")
	var raid := world.new_raid()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(world, 11)
	await t.frames(3)
	var me := raid.player
	var cold_was := world.cold
	var zone_rules_was := Raid.zone_rules
	for id: String in ["frost_ember_core", "frost_amber_flask", "ashfront_soot_draught"]:
		me.inventory.add_item(id)
	t.check(raid.summon(me, "frost_ember_core") == "Nothing is cold here" and me.heal_time_left == 0.0,
			"warmth is refused where nothing is cold, and not wasted")
	world.cold = 1.0
	Raid.zone_rules = true
	t.check(raid.summon(me, "frost_ember_core") == "" and is_equal_approx(me.heal_time_left, 1.5)
			and me.inventory.has_item("frost_ember_core"), "in the cold the warmer is used, the pack's click starting it")
	t.check(raid.summon(me, "frost_amber_flask") == "Already using something", "one thing at a time")
	await t.frames(100)
	t.check(not me.inventory.has_item("frost_ember_core") and me.boosts.warm() and me.heal_time_left <= 0.0,
			"once used it is gone from the pack and burning")
	t.check(raid.summon_wait(me) <= 0.0, "using it never rests the watch")
	# The drink: hit while drinking, it is kept.
	raid.summon(me, "frost_amber_flask")
	await t.frames(5)
	var hit := DamageInfo.new()
	hit.amount = 5.0
	hit.kind = "bullet"
	me.protected_left = 0.0
	Combat.deal(me, hit)
	t.check(me.heal_time_left == 0.0 and me.inventory.has_item("frost_amber_flask") and not me.boosts.guarded(),
			"a hit cuts the drink off, the flask kept")
	# Drinking is a walk.
	raid.summon(me, "frost_amber_flask")
	me.cmd.sprint = true
	me.cmd.move = Vector2(0, 1)
	await t.frames(30)
	var pace := Vector2(me.velocity.x, me.velocity.z).length()
	t.check(me.use_walk_only and pace <= me.walk_speed * 1.05, "drinking it you only walk (%.1f m/s)" % pace)
	me.cmd.sprint = false
	me.cmd.move = Vector2.ZERO
	await t.frames(170)
	t.check(me.boosts.guarded() and not me.inventory.has_item("frost_amber_flask") and not me.use_walk_only,
			"drunk, the cold is held off")
	me.body_heat = 50.0
	await t.frames(60)
	t.check(me.body_heat >= 50.0, "the cold takes nothing while the drink guards you (%.2f)" % me.body_heat)
	me.boosts.guard_left = 0.0
	me.body_heat = 50.0
	await t.frames(60)
	var lost := 50.0 - me.body_heat
	t.check(lost > 0.3 and lost < 0.8,
			"after the guard the drink and the warmer keep out half the cold (%.2f lost in a second)" % lost)
	# The stim, used from the pack, refills stamina and speeds its regen.
	me.stamina = 10.0
	raid.summon(me, "ashfront_soot_draught")
	await t.frames(160)
	t.check(me.boosts.stim_left > 0.0 and me.stamina > 50.0, "the stim is drunk and stamina comes back fast")
	world.cold = cold_was
	Raid.zone_rules = zone_rules_was
	await t._end_raid(raid)
