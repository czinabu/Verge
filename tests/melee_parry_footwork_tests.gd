extends RefCounted
## Checks for ranks 3 and 4 of the melee duel review ("parries that need
## timing and pay fairly", "footwork that matters"): a guard raised at the
## start of a light only blocks it, one parry earns one strong answer and
## never a kill, backing away is slower while two blades face each other, a
## heavy follows a foe who walks straight back, and a miss leaves the guard
## down a moment (`-- --groups melee_parry_footwork` runs just these).

const Turn := preload("res://tests/melee_turn_tests.gd")


static func run(t: Node) -> void:
	print("Melee parries and footwork")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 5, ["blade_scrap"])
	await t.frames(20)
	var p := raid.player
	var home := p.global_position + Vector3(12, 0.2, 14)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -2), 3, false, "blades", 1)
	# Stands in for a person: an enemy bot's guard would break under all this
	# and be finished (`tests/melee_pressure_tests.gd`).
	foe.set_meta("raider_kit", [])
	await t.frames(5)
	Turn._mindless(foe)
	await t.frames(2)
	await _when_it_parries(t, p, foe, home)
	await _seen_late(t, p, foe, home)
	for id: String in Turn.ARMS:
		await _one_answer(t, p, foe, home, id, false)
		await _one_answer(t, p, foe, home, id, true)
	await _walks(t, p, foe, home)
	await _heavy_follows(t, p, foe, home)
	await _misses(t, p, foe, home)
	await _bot_rolls(t, raid, p, foe, home)
	raid.queue_free()
	await t.frames(2)


## Throws `foe`'s light or heavy at `p`, who raises the guard `at` ticks after
## the press; what the guard made of it: "parry", "timed", "block" or "hit".
static func _guard_at(t: Node, p: Actor, foe: Actor, home: Vector3, at: int, heavy := false) -> String:
	await Turn._ready_up(t, p, foe, home, 1.6)
	var mine := p.get_active_weapon() as MeleeWeapon
	var got := {"is": "hit"}
	var on_parry := func(_i: DamageInfo) -> void: got["is"] = "parry"
	var on_block := func(i: DamageInfo) -> void: got["is"] = "timed" if i.timed else "block"
	mine.parried_hit.connect(on_parry)
	mine.blocked_hit.connect(on_block)
	for i in 60:
		Turn._face(p, foe)
		foe.cmd.primary_pressed = i == 0
		foe.cmd.primary = i < (20 if heavy else 1)
		p.cmd.secondary = i >= at
		await t.frames(1)
	mine.parried_hit.disconnect(on_parry)
	mine.blocked_hit.disconnect(on_block)
	Turn._still(p)
	Turn._still(foe)
	return got["is"]


static func _when_it_parries(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	await Turn._arm(t, p, "blade_scrap")
	await Turn._arm(t, foe, "blade_scrap")
	var made: Array[String] = []
	for at: int in [0, 3, 10, 17]:
		made.append(await _guard_at(t, p, foe, home, at))
	t.check(made == ["timed", "timed", "parry", "parry"],
			"a guard with the light's start blocks it cheaply, one on seeing it (0.17 to 0.28 s) parries (%s)" % [made])
	made.clear()
	for at: int in [0, 20, 32]:
		made.append(await _guard_at(t, p, foe, home, at, true))
	t.check(made == ["block", "timed", "parry"], "a heavy: held, then timed, then parried (%s)" % [made])


## Online the owner's view trails the server: a guard too early on their
## screen is too early on the server too.
static func _seen_late(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	await Turn._ready_up(t, p, foe, home, 1.6)
	var mine := p.get_active_weapon() as MeleeWeapon
	mine._blocking = true
	mine._parry_ready = true
	mine._block_time = 0.15
	mine._guard_behind = 0.0
	t.check(mine.in_parry_window("melee"), "a guard 0.15 s old parries")
	mine._guard_behind = 0.1
	t.check(not mine.in_parry_window("melee") and mine.in_timed_window(),
			"seen 0.1 s late it was raised 0.25 s early: a timed block")
	mine._guard_behind = 0.0
	mine._blocking = false


## `p` parries, then presses as fast as possible while the parried foe holds
## the guard key: the answer lands, and never a full health bar's worth.
static func _one_answer(t: Node, p: Actor, foe: Actor, home: Vector3, id: String, heavy: bool) -> void:
	var mine := await Turn._arm(t, p, id)
	await Turn._arm(t, foe, "blade_scrap")
	await Turn._ready_up(t, p, foe, home, minf(1.6, mine.reach * 0.7))
	# The worst case: parried half way through a combo of the parrier's own.
	mine.combo_step = 2
	mine._combo_timer = 5.0
	mine._blocking = true
	mine._parry_ready = true
	mine._block_time = 0.0
	mine._guard_behind = 0.0
	Combat.deal(p, _cut(foe, p))
	t.check(p.riposte_left > 0.0 and foe.stagger_left > 0.0, "%s: parried" % ItemDB.item_name(id))
	var before := foe.health.health
	var blows := 0
	var last := before
	# (The parry's answer: mashed on for longer, an axe breaks the guard anyway.)
	for i in 100:
		Turn._face(p, foe)
		foe.cmd.secondary = true
		if heavy:
			p.cmd.primary = i < 20
			p.cmd.primary_pressed = i == 0
		else:
			p.cmd.primary = i % 4 == 0
			p.cmd.primary_pressed = p.cmd.primary
		await t.frames(1)
		if foe.health.health < last:
			blows += 1
			last = foe.health.health
	Turn._still(p)
	Turn._still(foe)
	var dealt := before - last
	t.check(blows >= 1 and dealt < 100.0, "%s: a parry pays %.0f damage in %d blow(s) with %s, never a whole life"
			% [ItemDB.item_name(id), dealt, blows, "a heavy" if heavy else "lights"])


static func _cut(from: Actor, to: Actor) -> DamageInfo:
	var info := DamageInfo.make(28.0, from, "melee", to.global_position)
	info.direction = MeleeWeapon.Dir.OVERHEAD
	info.armor_pierce = 1.0
	return info


static func _pace(t: Node, who: Actor, move: Vector2) -> float:
	who.cmd.move = move
	await t.frames(20)
	var out := Vector2(who.velocity.x, who.velocity.z).length()
	who.cmd.move = Vector2.ZERO
	await t.frames(15)
	return out


static func _walks(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	var mine := await Turn._arm(t, p, "blade_scrap")
	await Turn._arm(t, foe, "blade_scrap")
	var pace := {}
	for way: Array in [["ahead", Vector2(0, 1)], ["back", Vector2(0, -1)], ["side", Vector2(1, 0)]]:
		await Turn._ready_up(t, p, foe, home, 3.0)
		pace[way[0]] = await _pace(t, p, way[1])
	t.check(absf(pace.back / pace.ahead - mine.back_speed) < 0.03 and absf(pace.side / pace.ahead - mine.side_speed) < 0.03,
			"facing a blade: ahead %.1f, sideways %.1f, back %.1f m/s" % [pace.ahead, pace.side, pace.back])
	await Turn._ready_up(t, p, foe, home, 3.0)
	foe.active_weapon_index = -1
	t.check(absf(await _pace(t, p, Vector2(0, -1)) - pace.ahead) < 0.1, "with no blade in front, backing up is a full walk")
	foe.active_weapon_index = 0
	await Turn._ready_up(t, p, foe, home, 3.0)
	p.cmd.yaw += PI
	t.check(absf(await _pace(t, p, Vector2(0, -1)) - pace.ahead) < 0.1, "nor toward a foe behind")
	await Turn._ready_up(t, p, foe, home, 9.0)
	t.check(absf(await _pace(t, p, Vector2(0, -1)) - pace.ahead) < 0.1, "nor out of a duel's range")


## `p` holds a heavy at a foe `apart` metres off who from `react` ticks after
## the press does `move`; true when it lands.
static func _heavy_lands(t: Node, p: Actor, foe: Actor, home: Vector3, apart: float, move: Vector2, react := 15,
		roll := false, armed := true) -> bool:
	await Turn._ready_up(t, p, foe, home, apart)
	if not armed:
		foe.active_weapon_index = -1
	var before := foe.health.health
	for i in 60:
		Turn._face(p, foe)
		p.cmd.primary_pressed = i == 0
		p.cmd.primary = i < 20
		foe.cmd.move = move if i >= react else Vector2.ZERO
		foe.cmd.dash = roll and i == react
		await t.frames(1)
	Turn._still(p)
	Turn._still(foe)
	foe.cmd.move = Vector2.ZERO
	foe.cmd.dash = false
	return foe.health.health < before


static func _heavy_follows(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	await Turn._arm(t, foe, "blade_scrap")
	var back := Vector2(0, -1)
	for id: String in ["hammer_breaker", "axe_splitter", "knife_gutter", "blade_scrap"]:
		await Turn._arm(t, p, id)
		var near := []
		for apart: float in [1.4, 2.6, 3.4]:
			near.append(await _heavy_lands(t, p, foe, home, apart, back))
		t.check(near == [true, true, true], "%s: a heavy catches a foe who only walks back (%s)" % [ItemDB.item_name(id), near])
	t.check(not await _heavy_lands(t, p, foe, home, 5.6, back), "but not one who kept their distance")
	t.check(not await _heavy_lands(t, p, foe, home, 2.0, back, 21, true), "nor one who rolls back in time")
	t.check(not await _heavy_lands(t, p, foe, home, 2.6, back, 15, false, false), "and a foe with no blade out backs off as before")
	foe.active_weapon_index = 0


static func _misses(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	var mine := await Turn._arm(t, p, "blade_scrap")
	await Turn._arm(t, foe, "blade_scrap")
	for case: Array in [[4.5, "a miss", 0.18, 0.26], [1.6, "a hit", 0.0, 0.07]]:
		await Turn._ready_up(t, p, foe, home, case[0])
		mine._recover_total = mine.light_recover
		mine._cooldown = mine.light_recover
		mine._strike(mine.light_damage, "light")
		p.cmd.secondary = true
		var up := 0
		while not mine.is_blocking() and up < 60:
			await t.frames(1)
			up += 1
		var after := up / 60.0
		t.check(after >= case[2] and after <= case[3], "after %s the guard is up in %.2f s" % [case[1], after])
		t.check(mine.in_timed_window() == (case[1] == "a hit"),
				"%s" % ("and it is timed" if case[1] == "a hit" else "and held through the miss it is no parry"))
		if case[1] == "a miss":
			p.cmd.secondary = false
			await t.frames(26)
			p.cmd.secondary = true
			await t.frames(2)
			t.check(mine.in_parry_window("melee"), "let go and raised again, it parries")
		p.cmd.secondary = false
		await t.frames(5)
	# Swinging at air with nobody dueling costs nothing.
	await Turn._ready_up(t, p, foe, home, 4.5)
	foe.active_weapon_index = -1
	mine._strike(mine.light_damage, "light")
	t.check(mine._miss_left <= 0.0, "a miss with no blade in front leaves the guard free")
	foe.active_weapon_index = 0


## A bot that reads a heavy and steps out of it rolls, and the heavy finds
## nobody; one of the outer ring, which never dodges, only walks and is caught.
static func _bot_rolls(t: Node, raid: Raid, p: Actor, foe: Actor, home: Vector3) -> void:
	foe.global_position = home + Vector3(0, 0, 40)
	var out := {}
	for may: float in [0.15, 0.0]:
		var bot := raid.spawn_bot("Reader", home + Vector3(0, 0, -2.4), 3, false, "blades", 1)
		var brain := BotBrain.new()
		brain.name = "Brain"
		brain.seed_value = 7
		bot.add_child(brain)
		await t.frames(5)
		await Turn._arm(t, bot, "blade_scrap")
		await Turn._ready_up(t, p, bot, home, 2.4)
		var slipped := 0
		for turn in 4:
			brain.step_out_chance = 1.0
			brain.guard_skill = 0.0
			brain.melee_dodge_chance = may
			brain._melee_wait = 5.0
			brain._struck = ""
			await Turn._ready_up(t, p, bot, home, 2.4)
			var before := bot.health.health
			for i in 60:
				brain._melee_wait = 5.0
				var to := bot.global_position - p.global_position
				p.cmd.yaw = atan2(-to.x, -to.z)
				p.cmd.aim_dir = Vector3(to.x, 0.0, to.z).normalized()
				p.cmd.primary_pressed = i == 0
				p.cmd.primary = i < 20
				await t.frames(1)
			slipped += 1 if bot.health.health >= before else 0
		Turn._still(p)
		out[may] = slipped
		raid.bots.erase(bot)
		bot.queue_free()
		await t.frames(5)
	t.check(out[0.15] >= 3 and out[0.0] <= 1, "a bot rolls out of a heavy it reads, an outer ring one is caught walking (%s of 4)" % [out])
