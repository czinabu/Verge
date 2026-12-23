extends RefCounted
## Checks for the wings' flying techniques (DESIGN.md "Techniques"): the deep
## stoop, the clean pull-out, skimming and the wingover, that a chain of
## swoops comes down in the end, and that flying them well beats only holding
## Shift by about 15 to 25%.
## Run from the main test runner. Nothing here starts a server.

const RigTests := preload("res://tests/rig_balance_tests.gd")
const CROSS := 550.0
## How much sooner the techniques must cross than a held cruise, and the
## most they may win by.
const SKILL_LEAST := 0.15
const SKILL_MOST := 0.27
## How far dives and swoops alone may carry on no stamina (m): ordinary
## ones, and with every pull-out clean.
const ROUGH_REACH := 1300.0
const CLEAN_REACH := 4000.0


static func run(t: Node) -> void:
	print("Wings techniques")
	await _test_stoop(t)
	await _test_pull_out(t)
	await _test_skim(t)
	await _test_wingover(t)
	await _test_skill_pays(t)


static func _flat(p: Actor) -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()


## Wings gliding ahead (-Z) at `height` m and `speed` m/s.
static func _glide(t: Node, arena: Node3D, height: float, speed := 20.0, rig := "wings_glide") -> Actor:
	var p := RigTests._actor(arena, [rig])
	await t.frames(2)
	p.position = Vector3(0, height, 0)
	p.velocity = Vector3(0, -1, -speed)
	p.cmd.jump = true
	await t.frames(2)
	return p


static func _test_stoop(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(900, 0, 25000), Vector3(80, 1, 1200))
	var p := await _glide(t, arena, 80.0)
	p.cmd.move.y = 1.0
	await t.frames(26)
	var short := -p.velocity.y
	var top := 0.0
	var steepest := 0.0
	for i in 90:
		await t.frames(1)
		top = maxf(top, p.velocity.length())
		steepest = maxf(steepest, rad_to_deg(atan2(-p.velocity.y, _flat(p))))
	t.check(short < 10.1, "a short dive sinks no faster than it did (%.1f m/s)" % short)
	t.check(steepest > 40.0 and steepest < 50.0, "forward held, the dive steepens to about 45 degrees (%.0f)" % steepest)
	t.check(top > 31.0 and top < 34.6, "at up to about 34 m/s along its line (%.1f)" % top)
	arena.queue_free()
	await t.frames(2)


## Out of the same deep dive: back pressed `wait` ticks after letting forward
## go (below 0: never). Returns the speed it levels out with and how much
## of the dive's height the swoop gives back.
static func _pull(t: Node, arena: Node3D, wait: int) -> Dictionary:
	# Under the ceiling, which would cut a swoop short.
	var p := await _glide(t, arena, 33.0)
	var clean := [0]
	p.flight.clean_pull_fired.connect(func() -> void: clean[0] += 1)
	await t.frames(30)
	var from := p.position.y
	p.cmd.move.y = 1.0
	await t.frames(68)
	p.cmd.move.y = 0.0
	if wait == 0:
		p.cmd.move.y = -1.0
	var out := {"speed": 0.0, "told": false}
	var low := INF
	var peak := -INF
	for i in 420:
		if wait > 0 and i == wait:
			out.told = Hud.rig_text(p).contains("PULL NOW")
			p.cmd.move.y = -1.0
		await t.frames(1)
		out.speed = maxf(out.speed, _flat(p))
		if p.position.y < low:
			low = p.position.y
			peak = low
		peak = maxf(peak, p.position.y)
	out.clean = clean[0]
	out.back = (peak - low) / (from - low)
	p.queue_free()
	return out


static func _test_pull_out(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(1100, 0, 25000), Vector3(80, 1, 1200))
	var yank := await _pull(t, arena, 0)
	var clean := await _pull(t, arena, 14)
	var late := await _pull(t, arena, 40)
	var never := await _pull(t, arena, -1)
	t.check(clean.clean == 1 and clean.told, "back pressed as the wings open is a clean pull-out, and the visor says when")
	t.check(yank.clean == 0 and late.clean == 0, "yanked or late it is the ordinary one")
	t.check(clean.speed > 31.0 and clean.speed < 34.0, "clean, it keeps nearly all the dive's speed (%.1f m/s)" % clean.speed)
	t.check(yank.speed > 28.0 and clean.speed > yank.speed + 2.5,
			"an ordinary one about 15%% less (%.1f m/s)" % yank.speed)
	t.check(absf(late.speed - yank.speed) < 0.5 and absf(never.speed - yank.speed) < 0.5, "a missed window costs nothing more")
	t.check(clean.back > 0.88 and clean.back < 0.97, "a clean swoop gives back nearly all its height (%.0f%%)" % (clean.back * 100.0))
	t.check(yank.back > 0.74 and yank.back < 0.86, "an ordinary one about four fifths (%.0f%%)" % (yank.back * 100.0))
	arena.queue_free()
	await t.frames(2)


static func _test_skim(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(1300, 0, 25000), Vector3(80, 1, 1600))
	var seen := {}
	for low: bool in [true, false]:
		# Out of a clean dive, level at 2.5 m or at 40 m.
		var p := await _glide(t, arena, 40.0)
		p._begin_pull()
		p._pull_clock = -1.0
		p.position.y = 2.5 if low else 40.0
		p.velocity = Vector3(0, -0.4, -32)
		p.flight.fuel = 0.5
		var from := p.position.y
		await t.frames(120)
		seen[low] = {"speed": _flat(p), "sunk": from - p.position.y, "fuel": p.flight.fuel, "hug": p.flight.is_hugging}
		p.queue_free()
	var low: Dictionary = seen[true]
	var high: Dictionary = seen[false]
	t.check(low.hug and not high.hug, "close over the ground the wings skim")
	t.check(low.speed > high.speed + 1.0, "a dive's speed lasts longer there (%.1f m/s against %.1f after 2 s)" % [low.speed, high.speed])
	t.check(low.sunk < high.sunk * 0.6, "they sink slower (%.1f m against %.1f)" % [low.sunk, high.sunk])
	t.check(low.fuel > high.fuel + 0.1, "and the boost tank fills faster (%.2f against %.2f)" % [low.fuel, high.fuel])
	# Boosts alone, skimming for good, never hold a speed over a bike's.
	for rig: String in ["wings_glide", "wings_glide_mk3"]:
		var p := await _glide(t, arena, 3.0, 20.0, rig)
		p.flight.heat_free = true
		var far := 0.0
		for i in 1500:
			p.cmd.sprint = p.flight.fuel > 0.2 or p.cmd.sprint and p.flight.fuel > 0.05
			p.cmd.move.y = -1.0 if p.position.y < 1.5 else 0.0
			var was := p.position.z
			await t.frames(1)
			far += was - p.position.z if i >= 300 else 0.0
		t.check(p.flight.is_gliding and far / 20.0 < 24.0, "%s: skimming on boosts alone stays under a bike's cruise (%.1f m/s)" % [rig, far / 20.0])
		p.queue_free()
	# A wall beside counts too.
	var wall := StaticBody3D.new()
	wall.collision_layer = Actor.LAYER_WORLD
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1, 80, 400)
	col.shape = shape
	wall.add_child(col)
	arena.add_child(wall)
	wall.position = Vector3(3.5, 40, -100)
	var by := await _glide(t, arena, 40.0, 24.0)
	await t.frames(5)
	t.check(by.flight.is_hugging, "a wall close beside is skimmed as well")
	arena.queue_free()
	await t.frames(2)


static func _test_wingover(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(1500, 0, 25000), Vector3(400, 1, 1200))
	for side: float in [-1.0, 1.0]:
		var p := await _glide(t, arena, 10.0, 27.0)
		var turns := [0]
		p.flight.wingover_fired.connect(func() -> void: turns[0] += 1)
		p.cmd.move = Vector2(0, -1)
		await t.frames(6)
		p.cmd.move.x = side
		await t.frames(3)
		p.cmd.move.x = 0.0
		t.check(turns[0] == 0, "a tap with speed to spare is an ordinary turn")
		var opened := false
		for i in 240:
			await t.frames(1)
			if p.wingover_open():
				opened = true
				break
		t.check(opened and Hud.rig_text(p).contains("TURN NOW"), "pulled up and nearly out of speed, the visor says when")
		p.cmd.move.x = side
		await t.frames(6)
		p.cmd.move = Vector2.ZERO
		await t.frames(8)
		var way := signf(p.velocity.x)
		await t.frames(26)
		t.check(turns[0] == 1 and way == side and p.velocity.z > 15.0 and not p.glide_stalled(),
				"a tap then swings them round that way to fly back, not stalled (%.1f m/s)" % p.velocity.z)
		var least := INF
		for i in 60:
			p.cmd.yaw = PI * minf(i / 30.0, 1.0)
			await t.frames(1)
			least = minf(least, p.velocity.z)
		t.check(least > 14.0, "and the heading holds as the view comes round (never under %.1f m/s)" % least)
		p.queue_free()
	arena.queue_free()
	await t.frames(2)


## Flies ahead from a 30 m perch until landing or `reach` m: only holding
## Shift ("hold"), diving and yanking up ("rough"), or with every pull-out
## timed ("clean"). Swoops until slow, then dives again.
static func _fly(t: Node, arena: Node3D, how: String, rig: String, reach: float) -> Dictionary:
	var p := await _glide(t, arena, 30.0, 20.0, rig)
	var phase := "dive"
	var since := 0
	var ticks := 0
	var climbed := false
	var hot := false
	while -p.position.z < reach and ticks < 60 * 200:
		var fall := maxf(-p.velocity.y, 0.0)
		since += 1
		if phase == "dive" and p.position.y < fall * 0.15 + fall * fall / 60.0 + 1.2:
			phase = "open"
			since = 0
		elif phase == "open" and since >= (9 if how == "clean" else 1):
			phase = "pull"
			climbed = false
		elif phase == "pull":
			climbed = climbed or p.velocity.y > 1.0
			if climbed and (p.velocity.y < 0.3 or _flat(p) < 24.0):
				phase = "dive"
		p.cmd.sprint = how == "hold" and not p.flight.overheated
		p.cmd.move.y = 0.0 if how == "hold" else float({"dive": 1.0, "open": 0.0, "pull": -1.0}[phase])
		await t.frames(1)
		ticks += 1
		hot = hot or p.flight.overheated
		if p.is_on_floor():
			break
	var out := {"secs": ticks / 60.0, "far": -p.position.z, "heat": p.flight.heat, "hot": hot}
	p.queue_free()
	return out


## Every tier: skill pays, a Mk1 flown well beats a Mk3 that only holds
## Shift, and nobody swoops forever.
static func _test_skill_pays(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(1900, 0, 25000), Vector3(80, 1, 5000))
	var held := []
	var well := []
	for rig: String in ["wings_glide", "wings_glide_mk2", "wings_glide_mk3"]:
		var hold := await _fly(t, arena, "hold", rig, CROSS)
		var rough := await _fly(t, arena, "rough", rig, CROSS)
		var clean := await _fly(t, arena, "clean", rig, CROSS)
		held.append(hold.secs)
		well.append(clean.secs)
		var gain: float = 1.0 - clean.secs / hold.secs
		t.check(clean.far >= CROSS and gain >= SKILL_LEAST and gain <= SKILL_MOST,
				"%s flown well: 550 m takes %.1f s against %.1f held (%.0f%% sooner)" % [rig, clean.secs, hold.secs, gain * 100.0])
		t.check(rough.secs > clean.secs + 1.0 and rough.secs < hold.secs, "yanking every pull-out is in between (%.1f s)" % rough.secs)
		t.check(clean.heat < 0.5, "on no glide stamina")
	t.check(well[0] < held[2] * 0.9, "a Mk1 flown well beats a Mk3 held on Shift (%.1f s against %.1f)" % [well[0], held[2]])
	t.check(well[0] - well[2] < 1.0, "and a tier makes flying well no faster to speak of (%.1f s against %.1f)" % [well[0], well[2]])
	var rough := await _fly(t, arena, "rough", "wings_glide", 4900.0)
	var clean := await _fly(t, arena, "clean", "wings_glide", 4900.0)
	t.check(rough.far < ROUGH_REACH, "ordinary swoops alone come down (after %.0f m)" % rough.far)
	t.check(clean.far > rough.far * 2.0 and clean.far < CLEAN_REACH, "clean ones carry far further, but come down too (after %.0f m)" % clean.far)
	arena.queue_free()
	await t.frames(2)
