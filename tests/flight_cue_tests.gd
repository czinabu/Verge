extends RefCounted
## Checks for the flight cue (DESIGN.md "Flight cue"): that the way ahead it
## reads is where the body goes, that each rig's timing window is seen coming
## about when it really opens, that a plain cruise shows none, and that the
## mark is small, brief, the same in both views and only a helmet's.
## Run from the main test runner. Nothing here starts a server.

const GameSettings := preload("res://core/settings/game_settings.gd")
const RigTests := preload("res://tests/rig_balance_tests.gd")
const Boots := preload("res://tests/boots_technique_tests.gd")
const Jet := preload("res://tests/jetpack_technique_tests.gd")
const Wings := preload("res://tests/wings_technique_tests.gd")
## How far off the guess may be this long before the window opens (s).
const CALLED_AT := 0.35
const CALLED_WITHIN := 0.13


static func run(t: Node) -> void:
	print("Flight cue")
	await _test_burn(t)
	await _test_kick(t)
	await _test_wings(t)
	await _test_walls(t)
	await _test_cruise(t)
	await _test_mark(t)


## Flies `p` on until `open` says its window is open, reading the way ahead
## each tick. Returns {path, opened, early (the longest warning, s), off (how
## wrong the guess was `CALLED_AT` s before), kinds}.
static func _watch(t: Node, p: Actor, open: Callable, most := 400) -> Dictionary:
	var path := FlightPath.new()
	var guesses := []
	var kinds := {}
	for i in most:
		path.read(p)
		kinds[path.kind] = true
		guesses.append(path.opens)
		if open.call():
			var early := 0.0
			for back in range(1, guesses.size()):
				if guesses[-1 - back] == INF:
					break
				early = back / 60.0
			var at := int(CALLED_AT * 60.0)
			var off: float = absf(guesses[-1 - at] - CALLED_AT) if guesses.size() > at else INF
			return {"path": path, "opened": path.is_open(), "early": early, "off": off, "kinds": kinds}
		await t.frames(1)
		p.cmd.jump_pressed = false
		p.cmd.sprint_pressed = false
	return {"path": path, "opened": false, "early": 0.0, "off": INF, "kinds": kinds}


static func _test_burn(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(0, 0, 29000), Vector3(80, 1, 1200))
	# Falling free, and in a dive burn.
	for dive: bool in [false, true]:
		var how := "a dive" if dive else "a fall"
		var p: Actor
		if dive:
			p = await Jet._cruise(t, arena, 36.0, 22.0)
			p.cmd.descend = true
		else:
			p = RigTests._actor(arena, ["jetpack_mk1"])
			await t.frames(3)
			p.position.y = 25.0
			p.velocity = Vector3(0, 0, -12)
			await t.frames(1)
		var seen := await _watch(t, p, p.late_burn_open)
		var path: FlightPath = seen.path
		t.check(seen.opened and path.kind == "burn", "%s: the late burn's cue lights as it opens" % how)
		t.check(seen.early > 0.4 and seen.off < CALLED_WITHIN,
				"seen coming %.2f s ahead, and %.2f s off with %.2f s to go" % [seen.early, seen.off, CALLED_AT])
		var ring := path.landing
		for i in 60:
			if p.is_on_floor():
				break
			await t.frames(1)
		t.check(ring.distance_to(p.global_position) < 2.0, "the landing was read where it came down (%.1f m off)" % ring.distance_to(p.global_position))
		p.queue_free()
	arena.queue_free()
	await t.frames(2)


static func _test_kick(t: Node) -> void:
	var heights := [20, 20, 20, 15, 10, 5, 5, 8, 11, 14, 14, 14, 14, 14]
	var arena := Boots._hills(t, Vector3(300, 0, 29000), heights, 20.0)
	var p := await Boots._skate(t, arena, 19.0, "boots_thruster", Vector3(0, 21.6, -5))
	var seen := await _watch(t, p, func() -> bool: return p.slope_kick_left > 0.0)
	t.check(seen.opened and (seen.path as FlightPath).kind == "kick", "the slope kick's cue lights as the downhill ends")
	t.check(seen.early > 0.4 and seen.off < CALLED_WITHIN + 0.05,
			"seen coming %.2f s ahead, and %.2f s off with %.2f s to go" % [seen.early, seen.off, CALLED_AT])
	arena.queue_free()
	await t.frames(2)


static func _test_wings(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(500, 0, 29000), Vector3(80, 1, 1200))
	var p := await Wings._glide(t, arena, 60.0)
	p.cmd.move.y = 1.0
	await t.frames(60)
	p.cmd.move.y = 0.0
	await t.frames(2)
	var path := FlightPath.new()
	path.read(p)
	t.check(path.kind == "pull" and path.opens > 0.0 and path.opens < p.flight.pull_until, "a dive let go of shows the pull-out coming")
	var seen := await _watch(t, p, p.pull_open, 30)
	t.check(seen.opened, "and lights as it opens")
	p.cmd.move.y = -1.0
	await t.frames(2)
	path.read(p)
	t.check(path.kind != "pull", "once pulled it is gone")
	p.queue_free()
	p = await Wings._glide(t, arena, 20.0, 28.0)
	p.cmd.move.y = -1.0
	seen = await _watch(t, p, p.wingover_open)
	t.check(seen.opened and (seen.path as FlightPath).kind == "turn" and seen.early > 0.1,
			"the wingover is seen coming up a climb (%.2f s ahead)" % seen.early)
	arena.queue_free()
	await t.frames(2)


static func _test_walls(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(700, 0, 29000), Vector3(80, 1, 400))
	Boots._box(arena, Vector3(1, 60, 200), Vector3(-2.5, 30, -90))
	Boots._box(arena, Vector3(1, 60, 200), Vector3(2.5, 30, -90))
	var p := RigTests._actor(arena, ["boots_thruster"])
	var chained := [0]
	p.flight.wall_chain_fired.connect(func() -> void: chained[0] += 1)
	await t.frames(3)
	p.position = Vector3(1.5, 8, 0)
	p.velocity = Vector3(0, 0, -15)
	p.cmd.move = Vector2(0, 1)
	p.cmd.sprint = true
	await t.frames(2)
	t.check(not p.wall_chain_open(), "a first wall is no chain, so no cue")
	p.cmd.jump_pressed = true
	await Boots._tick(t, p)
	p.cmd.move = Vector2(-1, 1).normalized()
	var seen := await _watch(t, p, p.wall_chain_open, 120)
	t.check(seen.opened and (seen.path as FlightPath).kind == "wall", "the next wall in reach lights the cue")
	p.cmd.jump_pressed = true
	await Boots._tick(t, p)
	t.check(chained[0] == 1, "and the kick off it says it was a chain")
	arena.queue_free()
	await t.frames(2)


## Only holding Shift never shows a window, and the way read is the way flown.
static func _test_cruise(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(900, 0, 29000), Vector3(300, 1, 1200))
	for rig: String in ["jetpack_mk1", "boots_thruster", "wings_glide"]:
		var p: Actor
		match rig:
			"jetpack_mk1":
				p = await Jet._cruise(t, arena, 20.0, 22.0)
			"boots_thruster":
				p = await Boots._skate(t, arena, 19.0)
			_:
				p = await Wings._glide(t, arena, 25.0)
				p.cmd.sprint = true
		var path := FlightPath.new()
		var kinds := {}
		for i in 90:
			# A steady turn, as a player looks round.
			p.cmd.yaw += 0.006
			path.read(p)
			kinds[path.kind] = true
			await t.frames(1)
		path.read(p)
		var end := path.points[-1]
		for i in int(FlightPath.AHEAD * 60.0):
			p.cmd.yaw += 0.006
			await t.frames(1)
		var off := end.distance_to(p.global_position)
		t.check(kinds.keys() == [""], "%s: a held cruise shows no window (%s)" % [rig, kinds.keys()])
		t.check(off < 4.5, "%s: turning, the way read ends where the body gets to (%.1f m off)" % [rig, off])
		p.queue_free()
	arena.queue_free()
	await t.frames(2)


static func _test_mark(t: Node) -> void:
	var arena := RigTests._arena(t, Vector3(1300, 0, 29000), Vector3(80, 1, 1200))
	var p := await Jet._cruise(t, arena, 30.0, 22.0)
	var controller := PlayerController.new()
	controller.setup(p)
	arena.add_child(controller)
	controller.set_physics_process(false)
	controller.set_process(false)
	t.check(not FlightCue.wanted(p, controller, false), "with no helmet there is no cue")
	Loadout.wear_helmet(p, "visor_scav")
	for view: int in [PlayerController.ViewMode.FIRST, PlayerController.ViewMode.THIRD]:
		controller.view_mode = view
		t.check(FlightCue.wanted(p, controller, false), "with one on there is, in either view")
	p.visor.stowed = true
	t.check(not FlightCue.wanted(p, controller, false), "taken off onto the hip, none again")
	p.visor.stowed = false
	t.check(not FlightCue.wanted(p, controller, true), "none behind the watch's card")
	controller.sighted = true
	t.check(not FlightCue.wanted(p, controller, false), "nor down the sights")
	controller.sighted = false
	var was := GameSettings.flight_cue
	GameSettings.flight_cue = false
	t.check(not FlightCue.wanted(p, controller, false), "nor with the phone's setting off")
	GameSettings.flight_cue = was
	var cue := FlightCue.new()
	arena.add_child(cue)
	for i in 30:
		await Jet._tick(t, p)
		cue.update(p, true, 1.0 / 60.0)
		if cue.visible:
			break
	t.check(not cue.visible, "nothing shows on a cruise")
	p.cmd.descend = true
	var shown := 0
	var widest := 0.0
	for i in 200:
		await Jet._tick(t, p)
		cue.update(p, true, 1.0 / 60.0)
		if p.late_burn_open():
			break
		if cue.visible:
			shown += 1
			widest = maxf(widest, cue.get_aabb().get_longest_axis_size())
	t.check(shown > 5 and shown <= int(cue.lead * 60.0) + 8, "it shows only in the last moment before a dive's burn (%.2f s)" % (shown / 60.0))
	t.check(widest / cue.ahead < 0.08, "and stays small (%.1f degrees across)" % rad_to_deg(widest / cue.ahead))
	t.check(cue.visible and cue.mesh.get_surface_count() == 1, "it is one draw")
	t.check(cue.flash == 0.0, "with no blink before the press")
	p.cmd.jump_pressed = true
	await Jet._tick(t, p)
	t.check(cue.flash == 1.0, "a hit blinks")
	cue.update(p, false, 1.0 / 60.0)
	t.check(not cue.visible and cue.flash == 0.0 and cue.path.kind == "", "landing, or the helmet coming off, puts it out")
	p.flight.late_burn_fired.emit()
	t.check(cue.flash == 0.0, "and with it out a hit says nothing")
	arena.queue_free()
	await t.frames(2)
