extends RefCounted
## Checks for "combos with choices" (rank 5 of the melee duel review): a
## heavy after one light knocks a held guard open, one after two does the
## weapon's own finish, and a light after a pause bites a guard raised too
## early; a parry answers all of them (`-- --groups melee_endings` runs just
## these).

const Turn := preload("res://tests/melee_turn_tests.gd")
## What each melee type's finish is.
const FINISHES := {"blade_scrap": "shove", "blade_arc": "sweep", "knife_gutter": "slip", "axe_splitter": "drag",
		"hammer_breaker": "down", "spear_lancer": "spring", "blade_hook": "reel", "fists": "wind"}


static func run(t: Node) -> void:
	print("Melee strings: how one ends is a choice")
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
	for id: String in Turn.ARMS:
		await _by_the_button(t, p, foe, home, id)
	await _earned(t, p, foe, home)
	await _opener(t, p, foe, home)
	await _finishes(t, p, foe, home)
	await _late_cut(t, p, foe, home)
	await _parry_pays_once(t, p, foe, home)
	await _taken_back(t, p, foe, home)
	raid.queue_free()
	await t.frames(2)
	await _shown(t)


## Presses `p`'s one button: `taps` lights as fast as they chain, then a hold;
## the endings of the blows that struck, in order. With `foe_turns` false the
## foe stays facing as it is and `p` turns only as the game turns it.
static func _string(t: Node, p: Actor, foe: Actor, taps: int, hold: bool, foe_turns := true) -> Array[String]:
	var mine := p.get_active_weapon() as MeleeWeapon
	var struck: Array[String] = []
	var on_swing := func(kind: String) -> void:
		if kind in ["light", "heavy"]:
			struck.append(kind + ":" + mine.ending)
	mine.swung.connect(on_swing)
	for blow in taps + (1 if hold else 0):
		var heavy := blow == taps
		var count := struck.size()
		for i in 130:
			if foe_turns:
				Turn._face(p, foe)
			elif not is_nan(p.turn_request):
				p.cmd.yaw = p.turn_request
				p.cmd.aim_dir = Basis(Vector3.UP, p.cmd.yaw) * Vector3.FORWARD
				p.turn_request = NAN
			p.stamina = p.max_stamina
			# Tapped until it takes: a slow recovery outlasts a kept press.
			p.cmd.primary_pressed = i == 0 if heavy else (i % 6 == 0 and mine._windup_left <= 0.0)
			p.cmd.primary = heavy or p.cmd.primary_pressed
			await t.frames(1)
			if struck.size() > count:
				break
		p.cmd.primary = false
	mine.swung.disconnect(on_swing)
	return struck


static func _by_the_button(t: Node, p: Actor, foe: Actor, home: Vector3, id: String) -> void:
	var mine := await Turn._arm(t, p, id)
	await Turn._arm(t, foe, "blade_scrap")
	var made := []
	for taps in 4:
		await Turn._ready_up(t, p, foe, home, minf(1.6, mine.reach * 0.7))
		mine.combo_step = 0
		foe.health.max_health = 1000.0
		foe.health.health = 1000.0
		made.append((await _string(t, p, foe, taps, true))[-1])
	foe.health.max_health = 100.0
	t.check(made == ["heavy:", "heavy:opener", "heavy:finish", "heavy:"],
			"%s: a heavy after one light opens, after two finishes, else is plain (%s)" % [ItemDB.item_name(id), made])
	t.check(mine.finish == FINISHES[id] and MeleeWeapon.FINISH_NAMES.has(mine.finish),
			"%s: its finish is its own (%s)" % [ItemDB.item_name(id), mine.finish])


## A finish is earned by two lights that connect (Caleb's call): struck or
## blocked they count, a miss does not, and a parry stops the string.
static func _earned(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	for id: String in ["blade_arc", "blade_scrap"]:
		var mine := await Turn._arm(t, p, id)
		await Turn._arm(t, foe, "blade_scrap")
		var made := {}
		# Which lights find the foe in reach, and what a heavy after them is.
		for reached: Array in [[false, false], [true, false], [true, true], [false, true, true], [true, true, true]]:
			await Turn._ready_up(t, p, foe, home, 1.6)
			mine.combo_step = 0
			foe.health.max_health = 1000.0
			foe.health.health = 1000.0
			var near := foe.global_position
			for hit: bool in reached:
				foe.global_position = near + (Vector3.ZERO if hit else Vector3(0, 0, -9))
				await _string(t, p, foe, 1, false)
				foe.global_position = near
			made[reached] = mine.next_ending()
		t.check(made.values() == ["", "", "finish", "finish", ""],
				"%s: a finish is earned by two lights that connect (%s)" % [ItemDB.item_name(id), made])
		await Turn._ready_up(t, p, foe, home, 1.6)
		mine.combo_step = 0
		_guard(foe, 1.0)
		foe.cmd.secondary = true
		for i in 40:
			foe.stamina = foe.max_stamina
			await t.frames(1)
		await _string(t, p, foe, 2, false)
		t.check(mine.next_ending() == "finish", "%s: blocked ones count" % ItemDB.item_name(id))
		foe.cmd.secondary = false
		await Turn._ready_up(t, p, foe, home, 1.6)
		mine.combo_step = 0
		await _string(t, p, foe, 1, false)
		_guard(foe, 0.0)
		mine._begin_windup("light", mine.light_damage, 0.3)
		mine._windup_left = 0.0
		mine._windup_kind = ""
		mine._strike(mine._windup_damage, "light")
		await t.frames(2)
		t.check(p.stagger_left > 0.0 and mine.combo_step == 0 and mine.next_ending() == "",
				"%s: a parry stops the string" % ItemDB.item_name(id))
	foe.health.max_health = 100.0


## Lands `p`'s blow with `ending` on `foe`, whose guard has been up for
## `guard` seconds (below zero for none).
static func _land(t: Node, p: Actor, foe: Actor, home: Vector3, ending: String, guard: float) -> void:
	var mine := p.get_active_weapon() as MeleeWeapon
	await Turn._ready_up(t, p, foe, home, minf(1.6, mine.reach * 0.7))
	_guard(foe, guard)
	var heavy := ending != "late"
	var amount := (mine.heavy_damage if heavy else mine.light_damage) * (mine.opener_mult if ending == "opener" else 1.0)
	mine._begin_windup("heavy" if heavy else "light", amount, 0.3)
	mine.ending = ending
	mine._windup_left = 0.0
	mine._windup_kind = ""
	mine._cooldown = mine.heavy_recover if heavy else mine.light_recover
	mine._strike(mine._windup_damage, "heavy" if heavy else "light")


static func _guard(foe: Actor, age: float) -> void:
	var theirs := foe.get_active_weapon() as MeleeWeapon
	theirs._blocking = age >= 0.0
	theirs._parry_ready = true
	theirs._guard_behind = 0.0
	theirs._block_time = maxf(age, 0.0)


static func _opener(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	for id: String in Turn.ARMS:
		var mine := await Turn._arm(t, p, id)
		await Turn._arm(t, foe, "blade_scrap")
		await _land(t, p, foe, home, "opener", 1.0)
		t.check(foe.stagger_left >= mine.opener_stagger.x and foe.health.health >= foe.health.max_health,
				"%s: the opener knocks a held guard open and does no damage through it" % ItemDB.item_name(id))
	var sword := await Turn._arm(t, p, "blade_scrap")
	await _land(t, p, foe, home, "opener", 0.3)
	t.check(foe.stagger_left <= 0.0, "a timed block holds against the opener")
	await _land(t, p, foe, home, "opener", 0.1)
	t.check(p.stagger_left > 0.0 and foe.stagger_left <= 0.0, "and a parry turns it")
	await _land(t, p, foe, home, "", 1.0)
	t.check(foe.stagger_left <= 0.0, "a plain heavy leaves a held guard up")
	# Thrown by hand: the light is blocked, the opener opens, the next light lands.
	await Turn._ready_up(t, p, foe, home, 1.6)
	_guard(foe, 1.0)
	foe.cmd.secondary = true
	for i in 40:
		foe.stamina = foe.max_stamina
		await t.frames(1)
	var made := await _string(t, p, foe, 1, true)
	var whole := foe.health.health
	made.append_array(await _string(t, p, foe, 1, false))
	await t.frames(2)
	t.check(foe.health.health < whole and whole >= foe.health.max_health,
			"tap, hold, tap against a held guard: the last one lands clean (%s, %.0f)" % [made, whole - foe.health.health])
	foe.cmd.secondary = false
	t.check(sword.opener_mult < 1.0, "the opener is lighter than a plain heavy")


static func _finishes(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	# Shove and reel: where the foe ends up.
	var gone := {}
	for id: String in ["blade_scrap", "blade_hook"]:
		await Turn._arm(t, p, id)
		await Turn._arm(t, foe, "blade_scrap")
		for ends: String in ["", "finish"]:
			await _land(t, p, foe, home, ends, -1.0)
			var from := _gap(p, foe)
			await t.frames(30)
			gone[id + ends] = _gap(p, foe) - from
	t.check(gone["blade_scrapfinish"] > gone["blade_scrap"] + 0.8,
			"the sword's finish drives them off (%.1f m, a plain heavy %.1f)" % [gone["blade_scrapfinish"], gone["blade_scrap"]])
	t.check(gone["blade_hookfinish"] < -0.2, "the hook blade's hauls them in (%.1f m)" % gone["blade_hookfinish"])

	await Turn._arm(t, p, "axe_splitter")
	await _land(t, p, foe, home, "finish", 0.3)
	t.check(foe.stagger_left > 0.5, "the axe's drags even a timed guard down")
	await _land(t, p, foe, home, "finish", 0.1)
	t.check(foe.stagger_left <= 0.0 and p.stagger_left > 0.0, "but never a parry")

	# The hammer's: down, and up again before its next blow can land.
	var hammer := await Turn._arm(t, p, "hammer_breaker")
	await _land(t, p, foe, home, "finish", -1.0)
	t.check(foe.knocked_left > 0.0, "the hammer's knocks them down")
	t.check(maxf(foe.stagger_left, foe.knocked_left) + 0.05 < hammer._cooldown + hammer.light_windup + hammer.light_tell,
			"and they are up in time to meet its next blow")
	var tall := foe.stand_height
	foe.stand_height = Actor.BODY_HEIGHT * 2.0
	hammer._finish_on(foe, "down")
	foe.knocked_left = 0.0
	hammer._finish_on(foe, "down")
	t.check(foe.knocked_left <= 0.0, "a body far bigger than a person keeps its feet")
	foe.stand_height = tall

	await Turn._arm(t, p, "fists")
	await Turn._ready_up(t, p, foe, home, 1.3)
	await _land(t, p, foe, home, "finish", -1.0)
	t.check(foe.stamina <= foe.max_stamina - 30.0, "the fists' knocks the breath out (%.0f stamina left)" % foe.stamina)

	# The katana's cuts behind too, a plain heavy does not.
	await Turn._arm(t, p, "blade_arc")
	for ends: String in ["", "finish"]:
		await Turn._ready_up(t, p, foe, home, 1.6)
		var blade := p.get_active_weapon() as MeleeWeapon
		p.cmd.yaw += deg_to_rad(100.0)
		p.cmd.aim_dir = Basis(Vector3.UP, p.cmd.yaw) * Vector3.FORWARD
		blade.ending = ends
		blade._strike(20.0, "heavy")
		t.check((foe.health.health < foe.health.max_health) == (ends == "finish"),
				"a foe well off to the side is %s" % ("cut by the katana's finish" if ends != "" else "missed by its plain heavy"))

	# Thrown by hand: the spear ends further off, the knife round the side.
	await Turn._arm(t, p, "spear_lancer")
	await Turn._ready_up(t, p, foe, home, 2.4)
	await _string(t, p, foe, 2, true)
	var close := p.global_position
	await t.frames(20)
	t.check(p.global_position.distance_to(close) > 1.2, "the spear's springs back out (%.1f m)" % p.global_position.distance_to(close))

	await Turn._arm(t, p, "knife_gutter")
	await Turn._ready_up(t, p, foe, home, 1.4)
	foe.cmd.secondary = true
	for i in 40:
		foe.stamina = foe.max_stamina
		await t.frames(1)
	await _string(t, p, foe, 2, false)
	var guarded := foe.health.health
	var line := p.global_position - foe.global_position
	p.turn_request = NAN
	await _string(t, p, foe, 0, true, false)
	var facing := rad_to_deg(p.get_aim_dir().angle_to((foe.global_position - p.global_position).normalized()))
	var now := p.global_position - foe.global_position
	var round_by := rad_to_deg(Vector2(line.x, line.z).angle_to(Vector2(now.x, now.z)))
	await t.frames(1)
	foe.cmd.secondary = false
	t.check(absf(round_by) > 65.0, "the knife's slips round to the side (%.0f degrees)" % absf(round_by))
	t.check(facing < 20.0, "with the view kept on them (%.0f degrees off)" % facing)
	t.check(foe.health.health < guarded, "past a guard that did not turn with it")
	p.turn_request = NAN


static func _gap(a: Actor, b: Actor) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


static func _late_cut(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	for id: String in Turn.ARMS:
		var mine := await Turn._arm(t, p, id)
		await Turn._arm(t, foe, "blade_scrap")
		await Turn._ready_up(t, p, foe, home, minf(1.6, mine.reach * 0.7))
		mine.combo_step = 0
		foe.health.max_health = 1000.0
		foe.health.health = 1000.0
		await _string(t, p, foe, 1, false)
		for i in 120:
			if not mine.is_busy():
				break
			await t.frames(1)
		await t.frames(int(mine.late_after * 60.0) + 2)
		var late := (await _string(t, p, foe, 1, false))[-1]
		foe.health.max_health = 100.0
		t.check(late == "light:late" and mine.combo_step == 2,
				"%s: tap, wait, tap is a late cut and the string goes on (%s, blow %d)" % [ItemDB.item_name(id), late, mine.combo_step])
	var sword := await Turn._arm(t, p, "blade_scrap")
	await Turn._ready_up(t, p, foe, home, 1.6)
	sword.combo_step = 0
	t.check(await _string(t, p, foe, 2, false) == ["light:", "light:"], "two quick taps are plain cuts")
	var lost := {}
	for age: float in [-1.0, 0.1, 0.3, 1.0]:
		await _land(t, p, foe, home, "late", age)
		lost[age] = [foe.health.max_health - foe.health.health, foe.max_stamina - foe.stamina]
	t.check(lost[0.1][0] <= 0.0 and lost[0.3][0] > 0.0 and lost[1.0][0] > 0.0 and lost[0.3][0] < lost[-1.0][0],
			"it bites a guard raised early or held, and a parry stops it (%s)" % lost)
	t.check(lost[0.3][1] > 10.0, "with no timed block's discount (%.0f stamina)" % lost[0.3][1])


## A parry, then a light and a hold as fast as they go, into a foe holding
## the guard key: never a whole life.
static func _parry_pays_once(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	for id: String in Turn.ARMS:
		for taps in [1, 2]:
			var mine := await Turn._arm(t, p, id)
			await Turn._arm(t, foe, "blade_scrap")
			await Turn._ready_up(t, p, foe, home, minf(1.6, mine.reach * 0.7))
			mine._blocking = true
			mine._parry_ready = true
			mine._block_time = 0.0
			mine._guard_behind = 0.0
			mine.combo_step = 2
			var cut := DamageInfo.make(28.0, foe, "melee", p.global_position)
			cut.direction = MeleeWeapon.Dir.OVERHEAD
			Combat.deal(p, cut)
			foe.cmd.secondary = true
			var before := foe.health.health
			await _string(t, p, foe, taps, true)
			await t.frames(2)
			var dealt := before - foe.health.health
			foe.cmd.secondary = false
			t.check(dealt < 100.0 and not foe.is_dead, "%s: a parry, %d light(s) and a heavy deal %.0f, never a whole life"
					% [ItemDB.item_name(id), taps, dealt])


## A client's ending the server never began is taken back whole.
static func _taken_back(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	var mine := await Turn._arm(t, p, "blade_scrap")
	await Turn._ready_up(t, p, foe, home, 1.6)
	mine.combo_step = 1
	mine._combo_timer = 1.0
	mine._heavy_attack()
	t.check(mine.ending == "opener", "a heavy begun in a string is its opener")
	mine.hold_swing()
	t.check(mine.combo_step == 1 and mine.ending == "", "taken back, the string stands where it was")
	mine._queued = false


## The two endings are shown by motions of their own.
static func _shown(t: Node) -> void:
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 5, ["blade_scrap"])
	var p := raid.player
	await t.frames(20)
	p.weapons_locked = false
	p._draw_weapon(0)
	await t.frames(30)
	var blade := p.get_active_weapon() as MeleeWeapon
	var skin: Node = p.get_node_or_null("Skin")
	var clips: Node = skin.get("clips") if skin != null else null
	t.check(blade != null and clips != null, "the player is dressed and armed")
	if blade != null and clips != null:
		for step: Array in [[1, "Verge_Sword_Opener"], [2, "Verge_Sword_Finish"], [0, "Verge_Sword_Heavy"]]:
			blade.combo_step = step[0]
			blade.string_hits = step[0]
			blade._combo_timer = 2.0
			p.stamina = p.max_stamina
			var seen := {}
			for i in 80:
				p.cmd.primary_pressed = i == 0
				p.cmd.primary = i < 20
				await t.frames(1)
				if blade.swing_arc() >= 0.0:
					seen[clips.clip] = true
			t.check(seen.keys() == [step[1]], "a heavy after %d lights is shown as %s (%s)" % [step[0], step[1], seen.keys()])
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
