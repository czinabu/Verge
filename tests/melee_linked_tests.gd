extends RefCounted
## Linked blows (Caleb's pick, "Link the blows"): against a blade the first
## light of a string shows its whole tell and a follow-up half of it, a blow
## that lands slows the shown swing and never stops it, and a string thrown
## strafing goes from side to side instead of repeating one cut
## (`-- --groups melee_linked` runs just these).

const Turn := preload("res://tests/melee_turn_tests.gd")


static func run(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["blade_scrap"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await t.frames(10)
	var p := raid.player
	var home := p.global_position + Vector3(12, 0.2, 14)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -1.6), 3, false, "blades", 1)
	# (Stands for a person, so blows never break its guard.)
	foe.set_meta("raider_kit", true)
	await t.frames(5)
	Turn._mindless(foe)
	await _sides(t, p)
	for id: String in Turn.ARMS:
		await _gaps(t, p, foe, home, id)
	await _still_told(t, p, foe, home)
	await _slowed(t, p, foe, home)
	raid.queue_free()
	await t.frames(2)


static func _sides(t: Node, p: Actor) -> void:
	print("Linked blows: a strafed string alternates")
	var D := MeleeWeapon.Dir
	var blade: MeleeWeapon = await Turn._arm(t, p, "blade_scrap")
	for way: Array in [["left", -1.0, D.LEFT, D.RIGHT], ["right", 1.0, D.RIGHT, D.LEFT]]:
		blade.combo_step = 0
		var went := []
		for i in 6:
			went.append(blade.next_stance(way[1]))
			_throw(p, blade, way[1])
		t.check(went == [way[2], way[3], way[2], way[3], way[2], way[3]],
				"strafing %s, six lights start that way and go from side to side (%s)" % [way[0], went])
		blade._pause = blade.late_after
		t.check(blade.next_stance(way[1]) == way[2], "after a pause the strafe picks the side again")
	blade.combo_step = 0
	_throw(p, blade, 0.0)
	t.check(blade.next_stance(1.0) == D.RIGHT, "one begun standing goes on to the other side whichever way you move")
	_throw(p, blade, 1.0)
	t.check(blade.next_stance(1.0) == D.OVERHEAD, "and ends over the top")

	# A swing the server never began is taken back whole: its side too.
	blade.combo_step = 0
	for i in 3:
		_throw(p, blade, 1.0)
	var before := blade.next_stance(1.0)
	_throw(p, blade, 1.0)
	blade._windup_kind = "light"
	blade._windup_left = 0.1
	blade.hold_swing()
	t.check(blade.next_stance(1.0) == before, "a swing taken back is thrown from the same side again")
	Turn._still(p)
	p.cmd.move = Vector2.ZERO
	await t.frames(90)


static func _throw(p: Actor, blade: MeleeWeapon, strafe: float) -> void:
	p.cmd.move = Vector2(strafe, 0.0)
	blade._pause = 0.0
	blade.stance = blade.next_stance(strafe) as MeleeWeapon.Dir
	blade._light_attack(0.0)
	blade._windup_left = 0.0
	blade._windup_kind = ""


## Lights mashed at a foe with a blade: how long from hit to hit.
static func _gaps(t: Node, p: Actor, foe: Actor, home: Vector3, id: String) -> void:
	var w: MeleeWeapon = await Turn._arm(t, p, id)
	await Turn._arm(t, foe, "blade_scrap")
	await Turn._ready_up(t, p, foe, home, 1.5)
	var hits := [0]
	var count := func(_info: DamageInfo) -> void: hits[0] += 1
	foe.health.damaged.connect(count)
	var tells := []
	var at := []
	var was := 0.0
	for i in 260:
		Turn._face(p, foe)
		p.cmd.primary_pressed = i % 5 == 0
		p.cmd.primary = p.cmd.primary_pressed
		var n: int = hits[0]
		await t.frames(1)
		if w._windup_left > was:
			tells.append(w._tell)
		was = w._windup_left
		if hits[0] > n:
			at.append(i)
		if at.size() == 4:
			break
	foe.health.damaged.disconnect(count)
	Turn._still(p)
	var name := ItemDB.item_name(id)
	if at.size() < 4:
		t.check(false, "%s: four lights land (%s)" % [name, at])
		return
	var half := w.light_tell * w.chain_tell
	t.check(is_equal_approx(tells[0], w.light_tell) and is_equal_approx(tells[1], half) and is_equal_approx(tells[2], half)
			and is_equal_approx(tells[3], w.light_tell), "%s: a string's first light tells in full, its follow-ups half (%s)" % [name, tells])
	var gap: float = (at[1] - at[0]) / 60.0
	t.check(gap > w.parry_window and at[3] - at[2] > at[1] - at[0],
			"%s: a follow-up lands %.2f s after the last hit, longer than a parry's window, and the next string gives a beat more" % [name, gap])


static func _still_told(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	print("Linked blows: what keeps its whole tell")
	var w: MeleeWeapon = await Turn._arm(t, p, "blade_scrap")
	var theirs: MeleeWeapon = await Turn._arm(t, foe, "blade_scrap")
	await Turn._ready_up(t, p, foe, home, 1.5)
	w.combo_step = 1
	t.check(is_equal_approx(w.next_tell(true), w.light_tell), "a late cut, thrown to catch a guard, keeps it")
	p.riposte_left = 1.0
	t.check(is_zero_approx(w.next_tell()), "a riposte has none, mid-string or not")
	p.riposte_left = 0.0
	w.combo_step = 0

	# An enemy's follow-up still rings and glints, and a bot knows how much
	# less warning it gets.
	var told := []
	var hear := func(seconds: float, kind: String) -> void: told.append([seconds, kind])
	foe.telegraphed.connect(hear)
	theirs.combo_step = 1
	theirs._light_attack(0.0)
	t.check(told.size() == 1 and told[0][1] == Actor.TELL_LIGHT, "an enemy's follow-up still tells its coming (%s)" % [told])
	t.check(is_equal_approx(theirs.tell_cut(), theirs.light_tell * (1.0 - theirs.chain_tell)), "and says how much sooner it lands")
	foe.telegraphed.disconnect(hear)
	await t.frames(60)

	# A guard raised a moment after one hit parries the next.
	await Turn._ready_up(t, p, foe, home, 1.5)
	var parried := [false]
	var met := func(info: DamageInfo) -> void: parried[0] = parried[0] or info.parried
	theirs.parried_hit.connect(met)
	var struck := -1
	var hp: float = foe.health.health
	for i in 80:
		Turn._face(p, foe)
		p.cmd.primary_pressed = i % 5 == 0
		p.cmd.primary = p.cmd.primary_pressed
		foe.cmd.secondary = struck >= 0 and i >= struck + 13
		await t.frames(1)
		if struck < 0 and foe.health.health < hp:
			struck = i
		if parried[0]:
			break
	t.check(parried[0], "a guard raised 0.22 s after a sword's hit parries the follow-up")
	theirs.parried_hit.disconnect(met)
	Turn._still(p)
	Turn._still(foe)
	foe.cmd.secondary = false
	await t.frames(90)


static func _slowed(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	print("Linked blows: a hit slows the blade")
	for id: String in ["blade_scrap", "spear_lancer"]:
		for guarded: bool in [false, true]:
			var w: MeleeWeapon = await Turn._arm(t, p, id)
			await Turn._arm(t, foe, "blade_scrap")
			await Turn._ready_up(t, p, foe, home, 1.5)
			foe.cmd.secondary = guarded
			await t.frames(40)
			var least := INF
			var most := 0.0
			var held := 0
			var arc := -1.0
			for i in 60:
				Turn._face(p, foe)
				p.cmd.primary_pressed = i == 0
				p.cmd.primary = i == 0
				await t.frames(1)
				if w.is_held_by_hit() and arc >= 0.5 and w.swing_arc() < 1.0:
					held += 1
					least = minf(least, w.swing_arc() - arc)
					most = maxf(most, w.shown_pace())
				arc = w.swing_arc()
			var what := "%s into %s" % [ItemDB.item_name(id), "a guard" if guarded else "a body"]
			t.check(held > 1 and least > 0.0005, "%s: the swing goes on every tick of the hold (%d ticks, %.4f of its arc at least)" % [what, held, least])
			t.check(most < 1.0, "%s: but slower than it was swung (%.2f of its pace at most)" % [what, most])
			foe.cmd.secondary = false
			Turn._still(p)
			await t.frames(60)
