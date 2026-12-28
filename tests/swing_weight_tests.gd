extends RefCounted
## Speed follows weight (Caleb's call: "make sure the speed is reflective of
## its weight so you cant spam and the enemy ai isnt spammy", with momentum,
## air friction, wind-up and follow-through): `SwingWeight`, the pace of a
## mashed string, what a miss and a string's end cost, and enemies that
## breathe between swings and take turns in a crowd
## (`-- --groups swing_weight` runs just these).

const Turn := preload("res://tests/melee_turn_tests.gd")
const TICK := 1.0 / 60.0


static func run(t: Node) -> void:
	_physics(t)
	_items(t)
	_turns(t)
	await _mashed(t)
	await _breath(t)


static func _physics(t: Node) -> void:
	print("Swing weight: what a weight does")
	var light := SwingWeight.of(1.0, 0.3, 0.01, false)
	var heavy := SwingWeight.of(6.0, 0.3, 0.01, false)
	var long := SwingWeight.of(1.0, 0.8, 0.01, false)
	var broad := SwingWeight.of(1.0, 0.3, 0.2, false)
	var both := SwingWeight.of(6.0, 0.3, 0.01, true)
	t.check(heavy.draw > light.draw and heavy.carry > light.carry and heavy.speed < light.speed,
			"more weight takes longer to swing and longer to stop, and goes slower")
	t.check(heavy.momentum > light.momentum, "and carries more momentum")
	t.check(long.draw > light.draw and long.carry > light.carry, "so does the same weight further out")
	t.check(broad.speed < light.speed and broad.draw > light.draw and broad.carry < light.carry,
			"a broad face loses speed to the air, and is stopped sooner by it")
	t.check(both.draw < heavy.draw and both.carry < heavy.carry, "two hands drive and stop it faster than one")


static func _items(t: Node) -> void:
	print("Swing weight: every weapon")
	var light := []
	for id: String in ItemDB.all_ids():
		if not ItemDB.has_tag(id, "melee"):
			continue
		var blade := MeleeWeapon.new()
		Loadout._setup_weapon(blade, id, ItemDB.item_stats(id))
		var does := SwingWeight.of_item(id)
		print("  %-16s %4.1f kg: draws in %.2f s, runs on %.2f s, %.0f kg m/s" % [id, blade.kg, does.draw, does.carry, does.momentum])
		t.check(is_equal_approx(blade.kg, CarryLoad.weight_of(id)) and is_equal_approx(blade.carry_through, does.carry),
				"%s swings the weight its card says" % id)
		if blade.light_windup < does.draw * 0.95:
			light.append("%s %.2f under %.2f" % [id, blade.light_windup, does.draw])
		if blade.light_recover < does.carry:
			light.append("%s stops in %.2f, runs on %.2f" % [id, blade.light_recover, does.carry])
		blade.free()
	t.check(light.is_empty(), "no weapon winds up or recovers faster than its weight can (%s)" % [light])


static func _turns(t: Node) -> void:
	print("Swing weight: a crowd takes turns")
	var person := 990001
	t.check(SquadBoard.may_swing(person, 1, 100), "with nobody swinging, anyone may")
	SquadBoard.swing(person, 1, 100, 1.0)
	t.check(not SquadBoard.may_swing(person, 2, 130) and SquadBoard.may_swing(person, 1, 130),
			"while one swings the next waits, and its own string goes on")
	t.check(SquadBoard.may_swing(990002, 2, 130), "someone else may be swung at meanwhile")
	t.check(SquadBoard.may_swing(person, 2, 161), "once it is past the next may")
	SquadBoard.swing(person, 2, 161, 1.0)
	SquadBoard.stop_swing(person, 1)
	t.check(not SquadBoard.may_swing(person, 1, 170), "only its own swing can be called off")
	SquadBoard.stop_swing(person, 2)
	t.check(SquadBoard.may_swing(person, 1, 170), "and a swing cut off frees the turn")


## Weapons mashed at a foe who holds a blade, one who holds nothing and at
## the air.
static func _mashed(t: Node) -> void:
	print("Swing weight: mashed as fast as a hand can")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["blade_scrap"])
	await t.frames(10)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	var home := p.global_position + Vector3(12, 0.2, 14)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -1.6), 3, false, "blades", 1)
	await t.frames(5)
	Turn._mindless(foe)
	await Turn._arm(t, foe, "blade_scrap")
	var pace := {}
	for id: String in ["fists", "knife_gutter", "blade_scrap", "axe_splitter", "hammer_breaker"]:
		var w: MeleeWeapon = await Turn._arm(t, p, id)
		w.light_stamina = 0.0
		var armed: Array = await _string(t, p, foe, home, w, "blade")
		var bare: Array = await _string(t, p, foe, home, w, "bare")
		var air: Array = await _string(t, p, foe, home, w, "air")
		pace[id] = armed[0]
		print("  %-16s blows %.2f s apart, %.2f s after the third; unarmed foe %.2f; missing %.2f" % [id, armed[0], armed[2], bare[0], air[0]])
		t.check(absf(bare[0] - armed[0]) <= TICK * 1.5, "%s: mashed at someone without a blade it is no quicker" % id)
		t.check(armed[2] > armed[0] + 0.1 and bare[2] > w.light_recover * 1.6,
				"%s: a string's third blow is paid for before the next string" % id)
		t.check(air[0] >= armed[0] - 0.001, "%s: a miss never comes round sooner" % id)
		w.light_stamina = float(ItemDB.item_stats(id).get("light_stamina", 10.0))
	t.check(pace["fists"] < pace["knife_gutter"] and pace["knife_gutter"] < pace["blade_scrap"]
			and pace["blade_scrap"] < pace["axe_splitter"] and pace["axe_splitter"] < pace["hammer_breaker"],
			"the heavier the weapon, the slower its string: %s" % [pace])
	raid.queue_free()
	await t.frames(2)


## Seconds between the first four strikes.
static func _string(t: Node, p: Actor, foe: Actor, home: Vector3, w: MeleeWeapon, against: String) -> Array:
	foe.active_weapon_index = 0
	await Turn._ready_up(t, p, foe, home, 1.5)
	if against == "bare":
		foe.active_weapon_index = -1
	var at: Array[int] = []
	var tick := [0]
	var hear := func(kind: String) -> void:
		if kind == "light":
			at.append(tick[0])
	w.swung.connect(hear)
	for i in 300:
		tick[0] = i
		foe.global_position = p.global_position + Vector3(0, 0, -41.5 if against == "air" else -1.5)
		foe.stagger_left = 0.0
		Turn._face(p, foe)
		p.cmd.primary_pressed = i % 3 == 0
		p.cmd.primary = p.cmd.primary_pressed
		await t.frames(1)
		if at.size() >= 4:
			break
	w.swung.disconnect(hear)
	Turn._still(p)
	await t.frames(50)
	var out := []
	for i in range(1, at.size()):
		out.append((at[i] - at[i - 1]) * TICK)
	while out.size() < 3:
		out.append(0.0)
	return out


## Three enemies with blades round someone who only stands there.
static func _breath(t: Node) -> void:
	print("Swing weight: enemies breathe between swings")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 7, ["blade_scrap"])
	await t.frames(10)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	p.global_position += Vector3(12, 0.2, 14)
	p.protected_left = 0.0
	p.health.max_health = 1000000.0
	p.health.health = 1000000.0
	var at := []
	var tick := [0]
	for i in 3:
		var foe := raid.spawn_bot("Foe%d" % i, p.global_position + Vector3(i * 1.5 - 1.5, 0, -3.0), 5 + i, false, "blades", 1)
		foe.protected_left = 0.0
		foe.cmd.yaw = PI
		var brain := BotBrain.new()
		brain.name = "Brain"
		brain.seed_value = 5 + i
		foe.add_child(brain)
		for weapon: Weapon in foe.weapons:
			if weapon is MeleeWeapon:
				(weapon as MeleeWeapon).swung.connect(func(kind: String) -> void:
					if kind in ["light", "heavy"]:
						at.append([tick[0], i]))
	for i in 1500:
		tick[0] = i
		await t.frames(1)
	raid.queue_free()
	await t.frames(2)
	var close := []
	for i in range(1, at.size()):
		if at[i][1] != at[i - 1][1] and (at[i][0] - at[i - 1][0]) * TICK < 0.4:
			close.append((at[i][0] - at[i - 1][0]) * TICK)
	print("  %d swings in 25 s from three" % at.size())
	t.check(at.size() >= 8 and at.size() <= 32, "three blades still press, and do not flail (%d swings in 25 s)" % at.size())
	t.check(close.is_empty(), "one at a time, never two on top of each other (%s)" % [close])
