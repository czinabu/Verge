extends RefCounted
## What makes a carried blade worth drawing in a crowd of guns (DESIGN.md
## "Melee against guns"): a kill gives stamina back, and a heavy started at a
## sprint turns small-arms rounds from the front aside until it strikes.

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")


static func run(t: Node) -> void:
	print("Melee in a crowd: stamina for a kill, a rush that turns rounds")
	var raid: Raid = await t._new_raid(71, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	p.protected_left = 0.0
	foe.protected_left = 0.0
	p.health.max_health = 900.0
	foe.health.max_health = 900.0
	await _rush(t, p, foe)
	await _kills(t, p, foe, raid)
	raid.queue_free()
	await t.frames(2)


static func _rush(t: Node, p: Actor, foe: Actor) -> void:
	# [weapon, sprinting, gun, metres ahead (behind below 0), turned aside]
	for case: Array in [
			["blade_scrap", true, "rifle_scrap", 9.0, true],
			["blade_scrap", true, "", 9.0, true],
			["hammer_breaker", true, "smg_stinger", 9.0, true],
			["blade_scrap", false, "rifle_scrap", 9.0, false],
			["blade_scrap", true, "rifle_scrap", -9.0, false],
			["blade_scrap", true, "dmr_longshot", 9.0, false],
			["blade_scrap", true, "power_storm_cannon", 9.0, false],
			["", true, "rifle_scrap", 9.0, false]]:
		var blade := await _ready_to_rush(t, p, foe, case[0], case[3])
		blade._sprinting = case[1]
		blade._heavy_attack()
		var hit := _shoot(foe, p, case[2])
		t.check(hit.parried == case[4] and (hit.amount == 0.0) == case[4] and (case[4] or hit.amount == 20.0),
				"%s heavy with %s, a round from %s %s m away: %s" % ["a sprinting" if case[1] else "a standing",
				case[0] if case[0] != "" else "an army's blade", case[2] if case[2] != "" else "an army rifle",
				case[3], "turned aside" if case[4] else "lands whole"])

	# Each round costs stamina, and a spent body turns none.
	var blade := await _ready_to_rush(t, p, foe, "blade_scrap", 9.0)
	blade._sprinting = true
	blade._heavy_attack()
	var before := p.stamina
	_shoot(foe, p, "rifle_scrap")
	t.check(is_equal_approx(before - p.stamina, blade.deflect_stamina), "a round turned aside costs stamina")
	p.stamina = blade.deflect_stamina * 0.5
	var through := _shoot(foe, p, "rifle_scrap")
	t.check(not through.parried and through.amount == 20.0 and blade.is_rushing(),
			"too spent to turn it, the round lands whole and the rush goes on")

	# It ends with the strike.
	await t.frames(int(blade.heavy_windup * 60.0) + 4)
	p.stamina = p.max_stamina
	t.check(not blade.is_rushing() and not _shoot(foe, p, "rifle_scrap").parried, "once it has struck, rounds land again")

	# The Legion's marksmen fire marksman rounds, though their rifle is no item.
	var rifle := Gun.new()
	rifle.rounds_as = "dmr_longshot"
	t.check(not blade.stops_round(rifle.rounds_as), "a marksman bot's rounds are never turned aside")
	rifle.free()


static func _kills(t: Node, p: Actor, foe: Actor, raid: Raid) -> void:
	var blade := await _ready_to_rush(t, p, foe, "blade_scrap", 2.0)
	p.stamina = 20.0
	blade._strike(blade.light_damage, "light")
	t.check(is_equal_approx(p.stamina, 20.0), "a cut that does not kill gives nothing back")
	foe.health.health = 1.0
	blade._strike(blade.light_damage, "light")
	t.check(foe.is_dead and is_equal_approx(p.stamina, 20.0 + blade.kill_stamina), "a kill gives stamina back")
	blade._strike(blade.light_damage, "light")
	t.check(is_equal_approx(p.stamina, 20.0 + blade.kill_stamina), "a body already dead gives nothing")

	var next: Actor = raid.bots[2]
	next.protected_left = 0.0
	blade = await _ready_to_rush(t, p, next, "", 2.0)
	p.stamina = 20.0
	next.health.health = 1.0
	blade._strike(blade.light_damage, "light")
	t.check(next.is_dead and is_equal_approx(p.stamina, 20.0), "an army's own blade gets nothing for a kill")
	p.stamina = p.max_stamina - 5.0
	p.gain_stamina(blade.kill_stamina)
	t.check(is_equal_approx(p.stamina, p.max_stamina), "never past full")


## `p` rested and holding `id`, facing `foe` `dist` metres ahead.
static func _ready_to_rush(t: Node, p: Actor, foe: Actor, id: String, dist: float) -> MeleeWeapon:
	var blade := await Arsenal._arm(t, p, id)
	Arsenal._reset(foe)
	p.velocity = Vector3.ZERO
	p.health.health = p.health.max_health
	p.health.armor = 0.0
	Arsenal._place(p, foe, dist)
	await t.frames(1)
	Arsenal._place(p, foe, dist)
	p.stamina = p.max_stamina
	return blade


static func _shoot(from: Actor, at: Actor, gun: String) -> DamageInfo:
	var info := DamageInfo.make(20.0, from, "bullet", at.global_position)
	info.weapon_id = gun
	Combat.deal(at, info)
	return info
