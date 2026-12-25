extends RefCounted
## The `flight_drills` checks (`FlightDrills`, DESIGN.md "Flight drills"):
## the lift carries you up, each rig's drill times a run and knows a clean
## move from a missed one, the coach's run is one the rigs still fly, the
## ghost is the coach until you beat it, and best runs are kept.
## Nothing here starts a server.

const Pilot := preload("res://tests/flight_drill_pilot.gd")


static func run(t: Node) -> void:
	print("Flight drills")
	var kept := FlightDrills.save_path
	var persist := Profile.persist
	FlightDrills.save_path = "user://test_flight_drills.json"
	Profile.persist = false
	# Side by side, each drill in a base of its own.
	var left := [Pilot.RIGS.size()]
	for kind: String in Pilot.RIGS:
		_drill(t, kind, Vector3(400.0 * Pilot.RIGS.keys().find(kind), 0, -18000), left)
	while left[0] > 0:
		await t.get_tree().physics_frame
	await _test_lift(t)
	await _test_picking(t)
	_test_save(t)
	FlightDrills.save_path = kept
	Profile.persist = persist


static func _drill(t: Node, kind: String, at: Vector3, left: Array) -> void:
	var base: HomeBase = await Pilot.ready_up(t, Pilot.RIGS[kind], at, {}, kind)
	var drills := base.drills
	var p := base.player
	var high := float(FlightDrills.DRILLS[kind]["high"])
	t.check(drills.kind_of(p) == kind and kind in FlightDrills.drills_of(p), "%s: the drill is the worn rig's own" % kind)
	t.check(p.is_on_floor() and absf(base.to_local(p.global_position).y - high) < 0.1,
			"%s: the lift carries you to %.0f m and you stand on it (%.2f)" % [kind, high, base.to_local(p.global_position).y])
	var coach := drills.chased(kind)
	t.check(coach != null and coach.hit_at > 0.0 and coach._poses.size() > 0, "%s: there is a coach to chase, posed, its move marked" % kind)
	if coach == null:
		left[0] -= 1
		return
	var missed: Dictionary = await Pilot.fly(base, kind, false)
	t.check(not missed.get("clean", false) and not drills.bests.has(kind), "%s: flown without its move, the run does not count" % kind)
	# The wall chain's alley and the wings' turn are not got through without it.
	if missed.has("secs") or kind not in ["chain", "over"]:
		t.check(missed.get("secs", 0.0) > coach.seconds() + 0.15, "%s: and the move is worth having (%.2f s against the coach's %.2f)" % [kind, missed.get("secs", 0.0), coach.seconds()])
	t.check(base.course_stage == -1 and base.course_best.is_empty(), "%s: a drill is not a run of the course" % kind)
	await Pilot.ride_up(base)
	var clean: Dictionary = await Pilot.fly(base, kind, true)
	t.check(clean.get("clean", false) and clean.get("best", false), "%s: flown well it is clean, and your best" % kind)
	t.check(absf(clean.get("secs", 0.0) - coach.seconds()) < 0.1,
			"%s: the coach flies what the game does (%.2f s now, %.2f recorded; record again with flight_drill_record.tscn)" % [kind, clean.get("secs", 0.0), coach.seconds()])
	t.check(drills.boards[0].text.contains("clean"), "%s: the board says how it went" % kind)
	# Yours once it is quicker, and only then.
	var mine: FlightTape = drills.bests.get(kind)
	if mine != null:
		mine.path.lap_time = coach.seconds() - 0.5
		t.check(drills.chased(kind) == mine, "%s: a best that beats the coach is the next ghost" % kind)
		mine.path.lap_time = coach.seconds() + 0.5
		t.check(drills.chased(kind) != mine, "%s: a slower one is not" % kind)
	base.queue_free()
	left[0] -= 1


static func _test_lift(t: Node) -> void:
	var base: HomeBase = await Pilot.ready_up(t, "jetpack_mk1", Vector3(0, 0, -18000))
	var drills := base.drills
	var p := base.player
	# Someone under it is never pressed into the floor.
	p.global_position = base.to_global(Vector3(drills.lift.position.x, 0.05, drills.lift.position.z))
	for i in 420:
		await t.get_tree().physics_frame
	t.check(drills.height() > 2.0, "the lift waits for whoever stands under it (%.1f m up)" % drills.height())
	p.global_position = base.to_global(base.spawn_point)
	for i in 300:
		await t.get_tree().physics_frame
	t.check(drills.height() < 0.05, "left empty it comes down by itself")
	base.show_gear([], {})
	for i in 5:
		await t.get_tree().physics_frame
	t.check(drills.kind_of(base.player) == "", "with no rig on there is no drill")
	drills.call_lift(base.player)
	t.check(not drills.is_up(), "and the lift stays down")
	base.queue_free()
	await t.frames(2)


static func _test_picking(t: Node) -> void:
	var base: HomeBase = await Pilot.ready_up(t, "boots_thruster", Vector3(0, 0, -18000))
	var drills := base.drills
	var p := base.player
	var seen: Array[String] = []
	for i in FlightDrills.drills_of(p).size():
		seen.append(drills.kind_of(p))
		drills.pick_next(p)
	t.check(seen == ["kick", "flip", "chain"] and drills.kind_of(p) == "kick", "the plate goes round the rig's drills (%s)" % [seen])
	drills.pick(p, "flip")
	for i in 120:
		await t.get_tree().physics_frame
	t.check(absf(drills.height() - (float(FlightDrills.DRILLS["flip"]["high"]) - drills.plate.y)) < 0.05 and drills._on_lift(base.to_local(p.global_position)),
			"and a lift that is up goes to the next one's height with you on it (%.1f m)" % drills.height())
	t.check(drills.boards[0].text.contains("FLIP TURN"), "with its name on the boards")
	base.queue_free()
	await t.frames(2)


static func _test_save(t: Node) -> void:
	var coach: Dictionary = FlightDrills._read((load(FlightDrills.COACH) as JSON).data)
	t.check(coach.size() == FlightDrills.DRILLS.size(), "every drill has a coach's run")
	var drills := FlightDrills.new()
	drills.bests = coach
	Profile.persist = true
	drills._save()
	Profile.persist = false
	var back := FlightDrills._read(JSON.parse_string(FileAccess.get_file_as_string(FlightDrills.save_path)))
	DirAccess.remove_absolute(FlightDrills.save_path)
	var same := back.size() == coach.size()
	for kind: String in back:
		var was: FlightTape = coach[kind]
		var now: FlightTape = back[kind]
		same = same and now._poses == was._poses and absf(now.seconds() - was.seconds()) < 0.002 \
				and now.path.sample(1.0).origin.distance_to(was.path.sample(1.0).origin) < 0.02
	t.check(same, "best runs come back from disk as they were flown")
	t.check(FlightDrills._read({"burn": {"secs": 2.0, "path": "junk"}, "kick": 3}).is_empty(), "a broken file is no run at all")
	drills.free()
