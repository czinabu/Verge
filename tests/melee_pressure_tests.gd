extends RefCounted
## Checks for "pressure and finishing blows" (Caleb's pick from the Sifu
## comparison): a parry wears whoever was parried, a person's clean blows
## wear enemy bots, a guard worn out breaks, and the next press finishes it;
## never a person, a boss or a giant (`-- --groups melee_pressure`).

const Turn := preload("res://tests/melee_turn_tests.gd")


static func run(t: Node) -> void:
	print("Melee pressure: blows and parries wear a guard until it breaks")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 5, ["blade_scrap"])
	await t.frames(20)
	var p := raid.player
	var home := p.global_position + Vector3(12, 0.2, 14)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -2), 3, false, "blades", 1)
	await t.frames(5)
	Turn._mindless(foe)
	await t.frames(2)
	await _parries(t, p, foe, home)
	for id: String in Turn.ARMS:
		await _worn_and_finished(t, p, foe, home, id)
	await _tough(t, p, foe, home)
	await _gets_up(t, p, foe, home)
	await _never(t, raid, p, foe, home)
	await _seen_online(t, p, foe, home)
	await _held_turns(t, raid, p, home)
	raid.queue_free()
	await t.frames(2)


static func _full(foe: Actor, health := 120.0) -> void:
	foe.mend_guard()
	foe.stagger_left = 0.0
	foe.stamina = foe.max_stamina
	foe.health.max_health = health
	foe.health.health = health


## `who` meets a light of `by`'s with a fresh guard.
static func _parry(who: Actor, by: Actor) -> DamageInfo:
	var mine := who.get_active_weapon() as MeleeWeapon
	mine._blocking = true
	mine._parry_ready = true
	mine._block_time = 0.0
	mine._guard_behind = 0.0
	var info := DamageInfo.make(28.0, by, "melee", who.global_position)
	Combat.deal(who, info)
	mine._blocking = false
	return info


## Presses once and waits the blow out.
static func _press(t: Node, p: Actor, foe: Actor, hold := 1) -> void:
	for i in 80:
		if is_instance_valid(foe) and not foe.is_dead:
			Turn._face(p, foe)
		p.cmd.primary_pressed = i == 0
		p.cmd.primary = i < hold
		await t.frames(1)
	Turn._still(p)


static func _parries(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	var mine := await Turn._arm(t, p, "blade_scrap")
	await Turn._arm(t, foe, "blade_scrap")
	await Turn._ready_up(t, p, foe, home, 1.6)
	_full(foe)
	var info := _parry(p, foe)
	t.check(info.parried and is_equal_approx(foe.stamina, foe.max_stamina - mine.parry_wear),
			"a parried bot pays for it in stamina (%.0f left)" % foe.stamina)
	t.check(not foe.guard_broken(), "one parry does not break a fresh guard")
	await Turn._ready_up(t, p, foe, home, 1.6)
	p.stamina = 100.0
	_parry(foe, p)
	t.check(is_equal_approx(p.stamina, 100.0 - mine.parry_wear), "so does a parried person (%.0f left)" % p.stamina)
	await Turn._ready_up(t, p, foe, home, 1.6)
	p.stamina = 5.0
	_parry(foe, p)
	t.check(p.stamina <= 0.0 and p.broken_left <= 0.0 and p.stagger_left <= mine.parry_stagger_most,
			"a person run dry by it is held no longer than by any parry")
	await Turn._ready_up(t, p, foe, home, 1.6)
	_full(foe)
	foe.stamina = 20.0
	_parry(p, foe)
	t.check(foe.guard_broken(), "a parry breaks a bot that has nothing left")


## With each weapon: clean blows alone break a guard, and one press ends it.
static func _worn_and_finished(t: Node, p: Actor, foe: Actor, home: Vector3, id: String) -> void:
	var title := ItemDB.item_name(id)
	var mine := await Turn._arm(t, p, id)
	await Turn._arm(t, foe, "blade_scrap")
	await Turn._ready_up(t, p, foe, home, minf(1.6, mine.reach * 0.7))
	_full(foe, 5000.0)
	mine._land(foe, DamageInfo.make(mine.light_damage, p, "melee", foe.global_position), "light", Vector3.FORWARD, 0.0, false)
	t.check(is_equal_approx(foe.stamina, foe.max_stamina - mine.light_damage * mine.pressure),
			"%s: a clean light wears its share (%.1f left)" % [title, foe.stamina])
	foe.stamina = 1.0
	mine._land(foe, DamageInfo.make(mine.light_damage, p, "melee", foe.global_position), "light", Vector3.FORWARD, 0.0, false)
	t.check(foe.guard_broken() and foe.stagger_left >= mine.finisher_windup() + 0.5,
			"%s: worn out, it breaks and stays open long enough (%.2f s)" % [title, foe.stagger_left])
	_full(foe, 120.0)
	foe.health.set_armor(40.0)
	foe.break_guard(mine.open_for())
	var kinds: Array[String] = []
	var hear := func(kind: String) -> void: kinds.append(kind + ":" + mine.ending)
	mine.swung.connect(hear)
	var struck := []
	var on_hit := func(_who: Actor, info: DamageInfo, lethal: bool) -> void: struck.append([info.finisher, lethal])
	p.hit_confirmed.connect(on_hit)
	# Kept alive, so one body serves every weapon.
	foe.health.min_health = 1.0
	await _press(t, p, foe)
	mine.swung.disconnect(hear)
	p.hit_confirmed.disconnect(on_hit)
	foe.health.min_health = 0.0
	foe.health.set_armor(0.0)
	t.check(kinds == ["heavy:finish"] and struck.size() == 1 and struck[0][0] and foe.health.health <= 1.0,
			"%s: one press throws its own finish and takes an ordinary soldier's whole life (%s, %.0f left)"
			% [title, kinds, foe.health.health])


## A heavy loses half its health, gets its guard back and dies to the second.
static func _tough(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	var mine := await Turn._arm(t, p, "blade_scrap")
	await Turn._ready_up(t, p, foe, home, 1.6)
	_full(foe, 260.0)
	foe.break_guard(mine.open_for())
	await _press(t, p, foe, 30)
	t.check(absf(foe.health.health - 130.0) < 0.5, "a heavy loses half its health to it (%.0f of 260)" % foe.health.health)
	t.check(foe.broken_left <= 0.0 and foe.stamina > 50.0, "and has its guard back (%.0f)" % foe.stamina)


## Left alone, it gets up with some of its guard.
static func _gets_up(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	await Turn._ready_up(t, p, foe, home, 1.6)
	_full(foe)
	foe.break_guard(1.0)
	await t.frames(30)
	t.check(foe.stamina <= 0.0 and foe.guard_broken(), "a broken guard stays down")
	await t.frames(33)
	t.check(not foe.guard_broken() and foe.stamina >= foe.max_stamina * foe.guard_back, "then it gets up")


static func _never(t: Node, raid: Raid, p: Actor, foe: Actor, home: Vector3) -> void:
	var mine := p.get_active_weapon() as MeleeWeapon
	t.check(mine.can_finish(foe), "an enemy soldier can be finished")
	t.check(not MeleeWeapon.can_be_finished(p), "a person never can")
	foe.set_meta("boss", "keeper")
	t.check(not mine.can_finish(foe), "nor a boss")
	foe.remove_meta("boss")
	var tall := foe.stand_height
	foe.stand_height = Actor.BODY_HEIGHT * 2.0
	t.check(not mine.can_finish(foe), "nor a giant")
	foe.stand_height = tall
	var raider := raid.spawn_bot("Rival", home + Vector3(6, 0, 0), 9, false, "raider:Vex", 1, ["blade_scrap"])
	await t.frames(3)
	t.check(not mine.can_finish(raider), "nor a rival raider")
	raider.stamina = raider.max_stamina
	mine._land(raider, DamageInfo.make(20.0, p, "melee", raider.global_position), "light", Vector3.FORWARD, 0.0, false)
	t.check(is_equal_approx(raider.stamina, raider.max_stamina), "whose guard a clean blow does not wear")
	var other := raid.spawn_bot("Other", home + Vector3(9, 0, 0), 4, false, "gunners", 1)
	await t.frames(3)
	var theirs := foe.get_active_weapon() as MeleeWeapon
	t.check(not theirs.can_finish(other), "and one army's bot does not wear another's")
	raid._remove_actor(raider)
	raid._remove_actor(other)
	# With no broken guard near, a press is the light it always was.
	await Turn._ready_up(t, p, foe, home, 1.6)
	_full(foe, 1000.0)
	await _press(t, p, foe)
	t.check(is_equal_approx(foe.health.health, 1000.0 - mine.light_damage), "an unbroken foe takes a plain light")


## A client works out a broken guard from the state it is already sent.
static func _seen_online(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	await Turn._ready_up(t, p, foe, home, 1.6)
	_full(foe)
	var net := NetSession.new()
	net.raid = p.get_parent() as Raid
	net._actors[7] = foe
	foe.break_guard(1.5)
	var entry := net._state_entry(7, 0)
	_full(foe)
	t.check(not foe.guard_broken(), "whole again before the word comes")
	net._apply_state(foe, entry, false)
	t.check(foe.guard_broken() and foe.broken_left <= 0.0, "the state alone shows a client the broken guard")
	foe.stamina_seen = -1.0
	foe.stagger_left = 0.0
	net.free()


## Bots near hold their turn through a finishing blow.
static func _held_turns(t: Node, raid: Raid, p: Actor, home: Vector3) -> void:
	var near := raid.spawn_bot("Near", home + Vector3(1.5, 0, 0), 6, false, "blades", 1)
	var brain := BotBrain.new()
	brain.name = "Brain"
	near.add_child(brain)
	brain.set_physics_process(false)
	await t.frames(2)
	brain.target = p
	var mine := p.get_active_weapon() as MeleeWeapon
	t.check(brain._may_attack(1.0), "a bot at arm's length may swing")
	mine._begin_windup("heavy", 1.0, 1.0)
	mine._finish_foe = near
	t.check(not brain._may_attack(1.0), "but not into a finishing blow")
	near.break_guard(1.0)
	brain._physics_process(1.0 / 60.0)
	t.check(near.cmd.crouch and near.cmd.move == Vector2.ZERO, "a bot whose guard broke sinks down where it stands")
	mine._windup_left = 0.0
