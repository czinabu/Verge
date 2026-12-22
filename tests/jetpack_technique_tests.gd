extends RefCounted
## Checks for the jetpack's flying techniques (DESIGN.md "Techniques"):
## earned speed that lasts, the dive burn and the late burn, and that flying
## them well beats only holding Shift by about 15 to 25%.
## Run from the main test runner. Nothing here starts a server.

const RigTests := preload("res://tests/rig_balance_tests.gd")
const CROSS := 550.0
## How much sooner the techniques must cross than a held cruise, and the
## most they may win by.
const SKILL_LEAST := 0.15
const SKILL_MOST := 0.27


static func run(t: Node) -> void:
	print("Jetpack techniques")
	await _test_earned_speed(t)
	await _test_dive(t)
	await _test_late_burn(t)
	await _test_skill_pays(t)


static func _flat(p: Actor) -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()


static func _tick(t: Node, p: Actor) -> void:
	await t.frames(1)
	p.cmd.jump_pressed = false
	p.cmd.sprint_pressed = false


## A jetpack in the air at `y`, cruising ahead at `speed`.
static func _cruise(t: Node, arena: Node3D, y: float, speed: float, rig := "jetpack_mk1") -> Actor:
	var p := RigTests._actor(arena, [rig])
	await t.frames(3)
	p.position.y = y
	p.velocity = Vector3(0, 0, -speed)
	p.cmd.move = Vector2(0, 1)
	p.cmd.sprint = true
	p.cmd.sprint_pressed = true
	await _tick(t, p)
	return p


static func _test_earned_speed(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(0, 0, 21000), Vector3(80, 1, 1200))
	var p := await _cruise(t, arena, 20.0, 28.0)
	for i in 60:
		await _tick(t, p)
	t.check(_flat(p) > 24.5 and _flat(p) < 26.5, "earned speed fades slowly in a cruise (28 to %.1f m/s in 1 s)" % _flat(p))
	for i in 120:
		await _tick(t, p)
	t.check(absf(_flat(p) - 22.0) < 0.1, "and settles at the cruise's own 22 m/s (%.1f)" % _flat(p))
	p.velocity = Vector3(0, 0, -40)
	for i in 60:
		await _tick(t, p)
	t.check(_flat(p) <= 28.0, "speed past the dive's is braked as before (%.1f m/s)" % _flat(p))
	var boots := await _cruise(t, arena, 20.0, 28.0, "boots_thruster")
	for i in 60:
		await _tick(t, boots)
	t.check(absf(_flat(boots) - 19.0) < 0.1, "the boots' cruise is unchanged (%.1f m/s)" % _flat(boots))
	arena.queue_free()
	await t.frames(2)


static func _test_dive(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(0, 0, 21000), Vector3(80, 1, 1200))
	var p := await _cruise(t, arena, 39.0, 22.0)
	p.cmd.descend = true
	var least := 0.0
	for i in 100:
		await _tick(t, p)
		least = minf(least, p.velocity.y)
	t.check(_flat(p) > 26.0 and _flat(p) <= 28.01, "a dive builds speed past the cruise (%.1f m/s)" % _flat(p))
	t.check(least < -17.0 and least >= -18.01, "and sinks at up to 18 m/s (%.1f)" % -least)
	p.cmd.descend = false
	var fast := _flat(p)
	for i in 30:
		await _tick(t, p)
	t.check(_flat(p) > fast - 2.0, "levelled out, the speed is kept (%.1f m/s)" % _flat(p))
	arena.queue_free()
	await t.frames(2)


## Falls from `y`; presses Space with `at` seconds left before the ground.
## Returns {rise, high, fall, burned}.
static func _drop(t: Node, arena: Node3D, y: float, at: float, moving: bool) -> Dictionary:
	var p := RigTests._actor(arena, ["jetpack_mk1"])
	await t.frames(3)
	p.position.y = y
	p.velocity = Vector3.ZERO
	p.cmd.move = Vector2(0, 1) if moving else Vector2.ZERO
	var burned := [false]
	p.flight.late_burn_fired.connect(func() -> void: burned[0] = true)
	for i in 400:
		await _tick(t, p)
		if p.velocity.y < -1.0 and p.position.y / -p.velocity.y <= at:
			break
	var fall := -p.velocity.y
	p.cmd.jump_pressed = true
	p.cmd.jump = true
	await _tick(t, p)
	var out := {"rise": p.velocity.y, "fall": fall, "burned": burned[0], "heat": p.flight.heat, "ahead": _flat(p)}
	var high := 0.0
	var hard := [0.0]
	p.landed.connect(func(speed: float) -> void: hard[0] = maxf(hard[0], speed))
	for i in 150:
		await _tick(t, p)
		high = maxf(high, p.position.y)
		# A finger is on the key for a moment, not one tick.
		p.cmd.jump = i < 8
		if p.is_on_floor():
			break
	out["high"] = high
	out["landed"] = hard[0]
	p.queue_free()
	return out


static func _test_late_burn(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(0, 0, 21000), Vector3(80, 1, 1200))
	var on := await _drop(t, arena, 14.0, 0.2, true)
	t.check(on.burned and on.rise > 12.0, "a late burn on the move throws you back up (%.0f down, %.0f up)" % [on.fall, on.rise])
	t.check(on.high < 14.0, "never higher than you fell from (%.1f of 14 m)" % on.high)
	t.check(on.heat <= 4.1, "for a sliver of heat (%.1f)" % on.heat)
	var down := await _drop(t, arena, 30.0, 0.2, false)
	t.check(down.burned and down.landed < 6.0, "with no move key it sets you down softly (%.0f m/s fall, lands at %.1f)" % [down.fall, down.landed])
	var early := await _drop(t, arena, 30.0, 0.8, true)
	t.check(not early.burned, "pressed too early it is no late burn")
	var slow := await _drop(t, arena, 2.0, 0.2, true)
	t.check(not slow.burned, "nor out of a short drop")
	arena.queue_free()
	await t.frames(2)


## Crosses `CROSS` m from 25 m up, only holding Shift or skipping along on
## dives and late burns; returns the seconds and the heat it ended with.
static func _cross(t: Node, arena: Node3D, skill: bool) -> Dictionary:
	var p := await _cruise(t, arena, 25.0, 15.0)
	var secs := 0.0
	var burns := [0]
	p.flight.late_burn_fired.connect(func() -> void: burns[0] += 1)
	while -p.position.z < CROSS and secs < 60.0:
		if skill:
			p.cmd.descend = p.velocity.y < 2.0
			if p.late_burn_open() and p.position.y / maxf(-p.velocity.y, 0.1) < 0.25:
				p.cmd.jump_pressed = true
		await _tick(t, p)
		secs += 1.0 / Engine.physics_ticks_per_second
	var out := {"secs": secs, "heat": p.flight.heat, "burns": burns[0], "health": p.health.health}
	p.queue_free()
	return out


static func _test_skill_pays(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(0, 0, 21000), Vector3(80, 1, 1200))
	var plain := await _cross(t, arena, false)
	var skilled := await _cross(t, arena, true)
	var gain: float = 1.0 - skilled.secs / plain.secs
	t.check(gain >= SKILL_LEAST and gain <= SKILL_MOST,
			"dives and late burns cross 550 m in %.1f s against %.1f held (%.0f%% sooner, %d burns, %.0f heat against %.0f)"
			% [skilled.secs, plain.secs, gain * 100.0, skilled.burns, skilled.heat, plain.heat])
	arena.queue_free()
	await t.frames(2)
