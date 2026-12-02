extends RefCounted
## The bare hands (DESIGN.md "Unarmed", Caleb's picks): every actor has
## fists it never carries, raised by a pull of the trigger with nothing left
## to draw, by Z Z or the watch's Fists entry, never where weapons are
## locked; quick, short, weak punches in a jab, cross, hook string, a guard
## that parries in time but stops no round, and plates that soak a punch.

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const Feel := preload("res://tests/melee_feel_tests.gd")
const StashRules := preload("res://core/account/stash_rules.gd")
const MasteryDB := preload("res://core/progression/mastery_db.gd")


static func run(t: Node) -> void:
	_data(t)
	await _in_raid(t)


static func _data(t: Node) -> void:
	print("Unarmed: the fists item")
	t.check(ItemDB.has_item("fists") and ItemDB.has_tag("fists", "unarmed"), "the bare hands are an item, tagged unarmed")
	t.check(not ItemDB.has_tag("fists", "weapon") and not ItemDB.has_tag("fists", "melee"),
			"nothing that lists weapons or melee items (slots, shops, loot, benches) lists them")
	t.check(not StashRules.storable("fists") and Loadout.slot_of("fists") == "",
			"they never go in the stash or a slot")
	t.check(MasteryDB.track_for_item("fists") == "", "and earn no mastery (Caleb's call)")
	var fists := Arsenal._make("fists")
	var blade := Arsenal._make("blade_scrap")
	t.check(fists.light_damage < blade.light_damage * 0.5 and fists.heavy_damage < blade.heavy_damage * 0.5,
			"a punch does well under half a blade's cut")
	t.check(fists.light_windup + fists.light_tell < blade.light_windup + blade.light_tell
			and fists.light_recover < blade.light_recover, "but starts and recovers quicker")
	t.check(fists.light_windup >= 0.08, "and keeps a windup you can see, so it can be parried")
	t.check(fists.reach < blade.reach and fists.armor_pierce == 0.0 and not fists.stops_round("rifle_scrap"),
			"shorter, blunt against plates, and the forearms stop no round")
	t.check(fists.swing_style == "box", "they fight in their own technique, box")
	t.check(fists.is_blunt() and not blade.is_blunt(), "a punch is blunt: it thuds and leaves no cut")
	fists.free()
	blade.free()
	var cmd := ActorCommand.new()
	cmd.switch_weapon = ActorCommand.FISTS
	var back := ActorCommand.new()
	back.apply_array(cmd.to_array())
	t.check(back.switch_weapon == ActorCommand.FISTS, "raising the fists travels in the command")


static func _in_raid(t: Node) -> void:
	print("Unarmed: fists in a fight")
	var raid: Raid = await t._new_raid(71, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	foe.health.max_health = 900.0
	p.protected_left = 0.0
	foe.protected_left = 0.0
	t.check(p.fists != null and foe.fists != null and not p.weapons.has(p.fists),
			"every actor has fists, outside its weapons")

	# With a blade worn, a pull draws the blade, never the fists.
	var blade := await Arsenal._arm(t, p, "")
	p.active_weapon_index = -1
	p.last_drawn = 0
	await Feel._tap(t, p, 1)
	t.check(p.get_active_weapon() == blade, "with a weapon worn, a pull draws it")

	# Raised by choice and put away again, the holster key still draws the blade.
	p.cmd.switch_weapon = ActorCommand.FISTS
	await t.frames(2)
	p.cmd.switch_weapon = -1
	t.check(p.fists_up() and p.get_active_weapon() == p.fists, "Z Z or the watch's entry raises the fists")
	p.cmd.switch_weapon = ActorCommand.HOLSTER
	await t.frames(2)
	p.cmd.switch_weapon = -1
	t.check(p.active_weapon_index == -1 and p.last_drawn == 0, "Z puts them down, and the blade stays the one Z draws")

	# Nothing left to draw: the pull raises the fists and punches.
	for w in p.weapons:
		if w.visual:
			w.visual.queue_free()
		w.queue_free()
	p.weapons.clear()
	p.active_weapon_index = -1
	await t.frames(2)
	await t.frames(60)
	Arsenal._reset(foe)
	Arsenal._place(p, foe, 1.4)
	foe.cmd.secondary = false
	await t.frames(10)
	var before := foe.health.health
	p.cmd.primary = true
	p.cmd.primary_pressed = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	t.check(p.fists_up(), "with nothing to draw, a pull of the trigger raises the fists")
	await t.frames(1)
	p.cmd.primary = false
	await t.frames(30)
	var jab := before - foe.health.health
	t.check(jab > 5.0 and jab < 15.0, "and the same pull throws a punch (%.0f damage)" % jab)

	# The string: jab, cross, then a harder hook.
	await t.frames(60)
	p.fists.combo_step = 0
	var hits: Array[float] = []
	for i in 3:
		Arsenal._reset(foe)
		Arsenal._place(p, foe, 1.4)
		var was := foe.health.health
		await Feel._tap(t, p, 1)
		await t.frames(int((p.fists.light_windup + p.fists.light_tell + p.fists.light_recover) * 60.0) + 4)
		hits.append(was - foe.health.health)
	t.check(hits[0] > 0.0 and hits[1] > 0.0 and hits[2] > hits[1] * 1.3,
			"three taps are jab, cross and a harder hook (%s)" % [hits])

	# Plates soak a punch.
	await t.frames(60)
	Arsenal._reset(foe)
	Arsenal._place(p, foe, 1.4)
	foe.health.armor = 100.0
	var hp := foe.health.health
	var plates := foe.health.armor
	p.fists.combo_step = 0
	await Feel._tap(t, p, 1)
	await t.frames(30)
	t.check(foe.health.armor < plates and hp - foe.health.health < jab,
			"plates soak a punch (%.0f through, %.0f off the plates)" % [hp - foe.health.health, plates - foe.health.armor])

	# The guard: fists parry a blade in time, and let some of a held block through.
	var foe_blade := await Arsenal._arm(t, foe, "")
	foe.active_weapon_index = 0
	p.cmd.switch_weapon = ActorCommand.FISTS
	await t.frames(2)
	p.cmd.switch_weapon = -1
	for want: String in ["parry", "block"]:
		await t.frames(90)
		Arsenal._reset(foe)
		Arsenal._reset(p)
		p.health.max_health = 900.0
		p.health.health = 900.0
		Arsenal._place(foe, p, 1.4)
		foe.cmd.yaw = 0.0
		foe.cmd.aim_dir = Vector3.FORWARD
		p.cmd.secondary = want == "block"
		await t.frames(30)
		var got := {"outcome": ""}
		var note := func(_target: Actor, info: DamageInfo, _lethal: bool) -> void:
			if got.outcome == "":
				got.outcome = "parry" if info.parried else ("block" if info.blocked else "hit")
		foe.hit_confirmed.connect(note)
		var hp_was := p.health.health
		await Feel._tap(t, foe, 1)
		if want == "parry":
			var waited := 0
			while foe_blade._windup_left > 0.1 and waited < 60:
				await t.frames(1)
				waited += 1
			p.cmd.secondary = true
		await t.frames(40)
		p.cmd.secondary = false
		foe.hit_confirmed.disconnect(note)
		t.check(got.outcome == want, "the fists' guard: %s (want %s)" % [got.outcome, want])
		if want == "block":
			t.check(p.health.health < hp_was, "bare forearms let some of a blocked cut through (%.0f)" % (hp_was - p.health.health))

	# Where weapons are locked, so are the fists.
	p.cmd.switch_weapon = ActorCommand.FISTS
	await t.frames(2)
	p.cmd.switch_weapon = -1
	p.weapons_locked = true
	await t.frames(2)
	t.check(p.active_weapon_index == -1, "a locked zone puts the fists down")
	p.cmd.switch_weapon = ActorCommand.FISTS
	await t.frames(2)
	p.cmd.switch_weapon = -1
	p.cmd.primary = true
	await t.frames(2)
	p.cmd.primary = false
	t.check(not p.fists_up(), "and neither Z Z nor a pull raises them there")
	p.weapons_locked = false
	raid.queue_free()
	await t.frames(2)
