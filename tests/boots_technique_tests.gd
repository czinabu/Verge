extends RefCounted
## Checks for the boots' flying techniques (DESIGN.md "Techniques"): the
## slope skate and its kick, the wall chain, the flip turn and the rhythm of
## dashes, and that flying them well beats only holding Shift by about 15 to
## 25% where mashing does not.
## Run from the main test runner. Nothing here starts a server.

const RigTests := preload("res://tests/rig_balance_tests.gd")
const CROSS := 550.0
## How much sooner the techniques must cross than a held cruise, the most
## they may win by, and the most of that gain hammering the keys may give.
const SKILL_LEAST := 0.13
const SKILL_MOST := 0.27
const MASH_SHARE := 0.72


static func run(t: Node) -> void:
	print("Boots techniques")
	await _test_slope(t)
	await _test_wall_chain(t)
	await _test_flip(t)
	await _test_skill_pays(t)


static func _flat(p: Actor) -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()


static func _tick(t: Node, p: Actor) -> void:
	await t.frames(1)
	p.cmd.jump_pressed = false
	p.cmd.sprint_pressed = false
	p.cmd.dash = false


static func _box(arena: Node3D, size: Vector3, at: Vector3, tilt := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	arena.add_child(body)
	body.transform = Transform3D(Basis(Vector3.RIGHT, tilt), at)


## Rolling ground along -Z: `heights` every `step` m, joined by slopes.
static func _hills(t: Node, at: Vector3, heights: Array, step: float) -> Node3D:
	var arena := Node3D.new()
	t.add_child(arena)
	arena.position = at
	for i in heights.size() - 1:
		var from := Vector3(0, float(heights[i]), -step * i)
		var to := Vector3(0, float(heights[i + 1]), -step * (i + 1))
		var tilt := atan2(to.y - from.y, step)
		var normal := Vector3(0, cos(tilt), sin(tilt))
		_box(arena, Vector3(60, 2, from.distance_to(to) + 0.6), (from + to) * 0.5 - normal, tilt)
	return arena


## Boots skating ahead at `speed`.
static func _skate(t: Node, arena: Node3D, speed: float, rig := "boots_thruster", at := Vector3(0, 1.6, -2)) -> Actor:
	var p := RigTests._actor(arena, [rig])
	p.position = at
	await t.frames(1)
	p.position = at
	p.velocity = Vector3(0, 0, -speed)
	p.cmd.move = Vector2(0, 1)
	p.cmd.sprint = true
	await _tick(t, p)
	return p


static func _test_slope(t: Node) -> void:
	# 40 m flat, 60 m down a 1 in 4, then 60 m up a 1 in 6 and flat again.
	var heights := [20, 20, 20, 15, 10, 5, 5, 8, 11, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14]
	var arena := _hills(t, Vector3(900, 0, 21000), heights, 20.0)
	var runs := {}
	for how: String in ["hold", "kick", "early"]:
		var p := await _skate(t, arena, 19.0, "boots_thruster", Vector3(0, 21.6, -5))
		var top := 0.0
		var bottom := 0.0
		var kicked := [0]
		var off := 0.0
		p.flight.slope_kick_fired.connect(func() -> void: kicked[0] += 1)
		var pressed := false
		var spent := 0
		for i in 400:
			if not pressed and ((how == "kick" and p.slope_kick_left > 0.0 and p.slope_kick_left < 0.25)
					or (how == "early" and p.position.z < -70.0)):
				p.cmd.jump_pressed = true
				pressed = true
			var was := p.flight.charges
			await _tick(t, p)
			spent += maxi(0, was - p.flight.charges)
			top = maxf(top, _flat(p))
			if p.position.z > -100.0:
				bottom = _flat(p)
			off = maxf(off, absf(p.height_above_ground(6.0) - 1.6)) if how == "hold" else 0.0
			if p.position.z < -125.0:
				break
		runs[how] = {"top": top, "bottom": bottom, "end": _flat(p), "kicked": kicked[0], "spent": spent, "off": off}
		p.queue_free()
	var hold: Dictionary = runs["hold"]
	t.check(hold.bottom > 23.5 and hold.top <= 25.05, "a downhill builds a skate's speed (19 to %.1f m/s, never past 25)" % hold.bottom)
	t.check(hold.off < 1.6, "hugging the slope all the way (at most %.1f m off its height)" % hold.off)
	t.check(hold.end >= 18.9, "and a climb never takes the skate under its own speed (%.1f m/s)" % hold.end)
	var kick: Dictionary = runs["kick"]
	t.check(kick.kicked == 1 and kick.spent == 0, "kicked as the ground turns up, it is a free slope kick")
	t.check(kick.end > hold.end + 2.0, "and carries the speed over the rise (%.1f m/s against %.1f)" % [kick.end, hold.end])
	var early: Dictionary = runs["early"]
	t.check(early.kicked == 0 and early.spent == 1, "kicked too early it is the ordinary kick, for a charge")
	arena.queue_free()
	await t.frames(2)


static func _test_wall_chain(t: Node) -> void:
	# A lane between two walls, 4 m apart.
	var arena := RigTests._arena(t, Vector3(1100, 0, 21000), Vector3(80, 1, 400))
	_box(arena, Vector3(1, 60, 200), Vector3(-2.5, 30, -90))
	_box(arena, Vector3(1, 60, 200), Vector3(2.5, 30, -90))
	var p := RigTests._actor(arena, ["boots_thruster"])
	await t.frames(3)
	p.position = Vector3(1.5, 3, 0)
	p.velocity = Vector3(0, 0, -15)
	p.cmd.move = Vector2(0, 1)
	p.cmd.sprint = true
	await t.frames(2)
	var charges := p.flight.charges
	var kicks := 0
	var speeds := []
	var side := 1.0
	for i in 240:
		# Steering across to the next wall, as a player does.
		p.cmd.move = Vector2(side, 1).normalized()
		if p.wall_beside(Actor.BODY_RADIUS + Actor.WALL_KICK_REACH).x * side < -0.5 and kicks < 4:
			var up := p.velocity.y
			p.cmd.jump_pressed = true
			await _tick(t, p)
			if p.velocity.y > up + 1.0 and p.velocity.x * side < -5.0:
				kicks += 1
				speeds.append(snappedf(_flat(p), 0.1))
			side = -side
		else:
			await _tick(t, p)
	t.check(kicks == 4 and p.flight.charges == charges, "wall to wall, each new wall kicks again for free (%d kicks, %s m/s)" % [kicks, speeds])
	t.check(speeds.size() == 4 and speeds[3] > speeds[0] + 2.0 and speeds[3] <= 25.1, "each a little faster, never past 25 m/s")
	# The same wall twice is one free kick and then an ordinary one.
	p.position = Vector3(1.5, 3, 0)
	p.velocity = Vector3.ZERO
	p.cmd.move = Vector2.ZERO
	await _tick(t, p)
	p._wall_kicked = Vector3.ZERO
	p.cmd.jump_pressed = true
	await _tick(t, p)
	var after := p.flight.charges
	p.position = Vector3(1.5, 3, 0)
	p.velocity = Vector3.ZERO
	p.cmd.jump_pressed = true
	await _tick(t, p)
	t.check(p.flight.charges == after - 1, "the same wall again is an ordinary kick on a charge")
	arena.queue_free()
	await t.frames(2)


static func _test_flip(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(1300, 0, 21000), Vector3(80, 1, 800))
	for high: bool in [false, true]:
		var where := "a high cruise" if high else "a skate"
		var p := await _skate(t, arena, 19.0, "boots_thruster", Vector3(0, 20.0 if high else 1.6, -300))
		p.cmd.sprint_pressed = true
		await _tick(t, p)
		for i in 20:
			await _tick(t, p)
		t.check(p.flight.is_boosting if high else p.flight.is_skating, "the boots are in %s" % where)
		var charges := p.flight.charges
		# S a moment before Alt, as a hand presses them; the view stays.
		p.cmd.move = Vector2(0, -1)
		for i in 4:
			await _tick(t, p)
		p.cmd.dash = true
		await _tick(t, p)
		var turned := INF
		for i in 30:
			await _tick(t, p)
			if p.velocity.z > 14.0 and turned == INF:
				turned = (i + 2) / 60.0
		t.check(turned < 0.4 and p.flight.charges == charges - 1,
				"Alt + S in %s sends you back the way you came in %.2f s for a charge" % [where, turned])
		# The keys go back to W and the view swings round over half a second.
		p.cmd.move = Vector2(0, 1)
		var least := INF
		for i in 60:
			p.cmd.yaw = PI * minf(i / 30.0, 1.0)
			await _tick(t, p)
			least = minf(least, p.velocity.z)
		t.check(least > 14.0 and (p.flight.is_boosting or p.flight.is_skating),
				"and it flies on that way as the view comes round (never under %.1f m/s)" % least)
		p.queue_free()
	var slow := await _skate(t, arena, 5.0, "boots_thruster", Vector3(0, 1.6, -300))
	var flips := [0]
	slow.flight.flip_fired.connect(func() -> void: flips[0] += 1)
	slow.cmd.move = Vector2(0, -1)
	slow.cmd.dash = true
	await _tick(t, slow)
	t.check(flips[0] == 0 and slow.air_dash_left > 0.0, "too slow for a flip, Alt + S is the ordinary dash back")
	arena.queue_free()
	await t.frames(2)


## Crosses `CROSS` m from a skate, only holding Shift ("hold"), hammering the
## dash ("mash") or the kick ("hop") 20 times a second, or flying well
## ("skill"): slope kicks where the ground turns up and a dash every 1.25 s.
## "slopes" is the slope kicks alone.
static func _cross(t: Node, arena: Node3D, how: String, rig: String, y: float) -> Dictionary:
	var p := await _skate(t, arena, 19.0, rig, Vector3(0, y + 1.6, -2))
	var hot := false
	var ticks := 0
	var rest := 0.0
	var kicks := [0]
	p.flight.slope_kick_fired.connect(func() -> void: kicks[0] += 1)
	while -p.position.z < CROSS and ticks < 3600:
		rest += 1.0 / 60.0
		match how:
			"mash":
				p.cmd.dash = ticks % 3 == 0
			"hop":
				p.cmd.jump_pressed = ticks % 3 == 0
			"skill", "slopes":
				if p.slope_kick_left > 0.0 and p.slope_kick_left < 0.25:
					p.cmd.jump_pressed = true
					rest = 1.25  # A slope kick leaves the boots rested.
				elif how == "skill" and rest >= 1.25 and p.flight.charges > 0 and p.slope_kick_left <= 0.0:
					p.cmd.dash = true
					rest = 0.0
		await _tick(t, p)
		hot = hot or p.flight.overheated
		ticks += 1
	var out := {"secs": ticks / 60.0, "heat": p.flight.heat, "hot": hot, "kicks": kicks[0]}
	p.queue_free()
	return out


## Every tier, on flat and on rolling ground: skill pays, mashing pays far
## less, and a Mk1 flown well beats a Mk3 that only holds Shift.
static func _test_skill_pays(t: Node) -> void:
	var flat := RigTests._arena(t, Vector3(1500, 0, 21000), Vector3(80, 1, 1200))
	var waves := []
	for i in 40:
		waves.append(6.0 + 5.0 * cos(TAU * i * 16.0 / 128.0))
	var hills := _hills(t, Vector3(1700, 0, 21000), waves, 16.0)
	for ground: String in ["flat", "hills"]:
		var arena := flat if ground == "flat" else hills
		var y := 0.0 if ground == "flat" else 11.0
		var held := []
		var well := []
		for rig: String in ["boots_thruster", "boots_thruster_mk2", "boots_thruster_mk3"]:
			var out := {}
			for how: String in ["hold", "mash", "hop", "skill"]:
				out[how] = await _cross(t, arena, how, rig, y)
			var hold: float = out["hold"].secs
			var gain: float = 1.0 - out["skill"].secs / hold
			var mashed: float = 1.0 - minf(out["mash"].secs, out["hop"].secs) / hold
			held.append(hold)
			well.append(out["skill"].secs)
			t.check(gain >= SKILL_LEAST and gain <= SKILL_MOST,
					"%s over %s ground: flown well 550 m takes %.1f s against %.1f held (%.0f%% sooner, %d slope kicks)"
					% [rig, ground, out["skill"].secs, hold, gain * 100.0, out["skill"].kicks])
			t.check(mashed <= gain * MASH_SHARE, "and hammering the keys gains far less (%.0f%%)" % (mashed * 100.0))
			t.check(not out["skill"].hot and out["skill"].heat <= out["hold"].heat, "on no more heat (%.0f against %.0f)" % [out["skill"].heat, out["hold"].heat])
			if rig == "boots_thruster" and ground == "hills":
				var slopes := await _cross(t, arena, "slopes", rig, y)
				t.check(slopes.kicks >= 3 and slopes.secs < hold - 0.6, "slope kicks alone are worth it (%.1f s)" % slopes.secs)
		t.check(well[0] < held[2] * 0.9, "over %s ground a Mk1 flown well beats a Mk3 held on Shift (%.1f s against %.1f)" % [ground, well[0], held[2]])
	flat.queue_free()
	hills.queue_free()
	await t.frames(2)
