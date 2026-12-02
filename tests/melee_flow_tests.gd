extends RefCounted
## How melee flows, in numbers (DESIGN.md "Unarmed", "Flow: how punches,
## combos and guards feel"): from a press to the strike moving, from a press
## to it landing, how long a strike keeps you from guarding, a whole
## three-hit string, and from a parry to the riposte landing. Measured for
## the fists and a blade, against a foe with nothing drawn (no tell). The
## targets are the doc's: motion on the press's tick, a guard up within
## 0.12 s of the hit, a string in under a second (fists), and a riposte
## thrown at once and quicker than a plain light.

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const Feel := preload("res://tests/melee_feel_tests.gd")
const TICK := 1.0 / 60.0


static func run(t: Node) -> void:
	print("Melee flow: press to motion, hit to guard, strings and ripostes")
	var raid: Raid = await t._new_raid(73, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	foe.health.max_health = 5000.0
	p.health.max_health = 5000.0
	p.protected_left = 0.0
	foe.protected_left = 0.0
	# The foe stands with nothing drawn, so no tell is added (`facing_blade`).
	foe.active_weapon_index = -1
	for kind: String in ["fists", "blade"]:
		var w: MeleeWeapon
		if kind == "fists":
			await Arsenal._arm(t, p, "")
			for old in p.weapons:
				if old.visual:
					old.visual.queue_free()
				old.queue_free()
			p.weapons.clear()
			p.cmd.switch_weapon = ActorCommand.FISTS
			await t.frames(2)
			p.cmd.switch_weapon = -1
			w = p.fists
		else:
			w = await Arsenal._arm(t, p, "blade_scrap")
		w.light_stamina = 0.0
		w.heavy_stamina = 0.0
		var name := "fists" if kind == "fists" else "blade"
		var swings := {"n": 0, "at": -1}
		var frame := {"n": 0}
		var on_swing := func(_k: String) -> void:
			swings.n += 1
			swings.at = frame.n
		w.swung.connect(on_swing)

		# Press to motion and press to hit.
		await _settle(t, p, foe, w)
		frame.n = 0
		swings.n = 0
		p.cmd.primary = true
		p.cmd.primary_pressed = true
		await t.frames(1)
		# The arm starts drawing back on the press (`ActionPose.charge_amount`),
		# before a tap is known from a hold.
		var moving_at := 0 if w.is_winding_up() or w._charge >= 0.0 else -1
		p.cmd.primary_pressed = false
		await t.frames(1)
		p.cmd.primary = false
		for i in 40:
			if swings.n > 0:
				break
			frame.n += 1
			await t.frames(1)
		var to_hit: float = (swings.at + 1) * TICK
		print("  %s: motion on the press's tick %s, press to hit %.2f s" % [name, moving_at == 0, to_hit])
		t.check(moving_at == 0, "%s: the strike starts moving on the tick it is pressed" % name)

		# From the hit to a guard that counts, guard held from the hit on.
		p.cmd.secondary = true
		var guard_at := -1
		for i in 40:
			await t.frames(1)
			if w._blocking:
				guard_at = i + 1
				break
		p.cmd.secondary = false
		var to_guard := guard_at * TICK
		print("  %s: from the hit to the guard up %.2f s" % [name, to_guard])
		t.check(guard_at > 0 and to_guard <= 0.12 + 0.001,
				"%s: a guard is up within 0.12 s of a strike landing (%.2f s)" % [name, to_guard])

		# A whole string, mashed in rhythm: presses buffered, none lost.
		await _settle(t, p, foe, w)
		w.combo_step = 0
		frame.n = 0
		swings.n = 0
		for i in 60:
			if i % 8 == 0 and swings.n < 3:
				p.cmd.primary = true
				p.cmd.primary_pressed = true
			else:
				p.cmd.primary_pressed = false
				p.cmd.primary = false
			await t.frames(1)
			frame.n += 1
			if swings.n >= 3:
				break
		p.cmd.primary = false
		var string_time: float = frame.n * TICK
		print("  %s: three hits mashed in %.2f s (%d landed)" % [name, string_time, swings.n])
		t.check(swings.n == 3, "%s: three presses mashed in rhythm throw three hits" % name)
		if kind == "fists":
			t.check(string_time < 1.0, "fists: a whole string lands in under a second (%.2f s)" % string_time)

		# A parry and the riposte: the foe cuts, p parries, then answers.
		await _settle(t, p, foe, w)
		var foe_blade := await Arsenal._arm(t, foe, "")
		foe_blade.light_windup = 0.3
		foe_blade.light_tell = 0.0
		foe_blade.light_stamina = 0.0
		Arsenal._place(foe, p, 1.4)
		foe.cmd.yaw = 0.0
		foe.cmd.aim_dir = Vector3.FORWARD
		await t.frames(10)
		var parried := {"at": -1}
		var on_parry := func(_info: DamageInfo) -> void:
			parried.at = frame.n
		w.parried_hit.connect(on_parry)
		frame.n = 0
		swings.n = 0
		await Feel._tap(t, foe, 1)
		var raised := false
		var riposte_from := -1
		var hp_before := foe.health.health
		for i in 90:
			frame.n += 1
			if not raised and foe_blade._windup_left <= 0.1:
				p.cmd.secondary = true
				raised = true
			if parried.at >= 0 and riposte_from < 0:
				# Answer the parry at once.
				p.cmd.secondary = false
				p.cmd.primary = true
				p.cmd.primary_pressed = true
				riposte_from = frame.n
			elif riposte_from >= 0:
				p.cmd.primary_pressed = false
				p.cmd.primary = false
			await t.frames(1)
			if swings.n > 0:
				break
		p.cmd.secondary = false
		p.cmd.primary = false
		w.parried_hit.disconnect(on_parry)
		var riposte_time: float = (swings.at - parried.at) * TICK if parried.at >= 0 and swings.n > 0 else -1.0
		var dealt := hp_before - foe.health.health
		print("  %s: parry to riposte landing %.2f s, %.0f damage (a plain light %.0f)" % [name, riposte_time,
				dealt, w.light_damage])
		t.check(parried.at >= 0, "%s: the guard parries the cut" % name)
		t.check(riposte_time > 0.0 and riposte_time <= to_hit + 0.02,
				"%s: the riposte comes no slower than a plain light (%.2f s, a light %.2f s)" % [name, riposte_time, to_hit])
		t.check(dealt > w.light_damage * 1.2, "%s: and lands harder (%.0f)" % [name, dealt])
		foe.active_weapon_index = -1
		w.swung.disconnect(on_swing)
	raid.queue_free()
	await t.frames(2)


## Lets everything wear off and puts the two face to face, 1.4 m apart.
static func _settle(t: Node, p: Actor, foe: Actor, w: MeleeWeapon) -> void:
	p.cmd.primary = false
	p.cmd.secondary = false
	await t.frames(80)
	Arsenal._reset(foe)
	p.stamina = p.max_stamina
	p.stagger_left = 0.0
	p.riposte_left = 0.0
	foe.riposte_left = 0.0
	Arsenal._place(p, foe, 1.4)
	w.combo_step = 0
	await t.frames(4)
