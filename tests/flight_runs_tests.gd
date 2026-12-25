extends RefCounted
## The `flight_runs` checks (`FlightRuns`, DESIGN.md "Flight practice runs"):
## each kind of rig can fly its rings and reach its pads, landings are scored
## by how near the middle they are, only shots from the air count, guns fire
## in the hall only while the drones are up, and bests are kept.
## Nothing here starts a server.

const RingPilot := preload("res://tests/ring_pilot.gd")
const RIGS := {"jetpack": "jetpack_mk1", "boots": "boots_thruster", "wings": "wings_glide"}


static func run(t: Node) -> void:
	print("Flight practice runs")
	var kept := FlightRuns.save_path
	var persist := Profile.persist
	FlightRuns.save_path = "user://test_flight_runs.json"
	Profile.persist = false
	# Side by side, each rig in a base of its own.
	var left := [RIGS.size()]
	for kind: String in RIGS:
		_rig(t, kind, Vector3(400.0 * RIGS.keys().find(kind), 0, -22000), left)
	while left[0] > 0:
		await t.get_tree().physics_frame
	await _test_targets(t)
	await _test_rules(t)
	_test_save(t)
	FlightRuns.save_path = kept
	Profile.persist = persist


static func _base(t: Node, rig: String, at: Vector3) -> HomeBase:
	var base := HomeBase.new()
	base.show_gear([], {"rig": rig} if rig != "" else {})
	base.position = at
	t.add_child(base)
	await t.frames(5)
	return base


static func _rig(t: Node, kind: String, at: Vector3, left: Array) -> void:
	var base := await _base(t, RIGS[kind], at)
	await _test_rings(t, base, kind)
	await _test_landings(t, base, kind)
	base.queue_free()
	left[0] -= 1


## Flown from the floor by the start line, on the keys alone.
static func _test_rings(t: Node, base: HomeBase, kind: String) -> void:
	var runs := base.runs
	var p := base.player
	p.global_position = base.to_global(Vector3(0, 0.1, runs.start_z + 1.0))
	p.velocity = Vector3.ZERO
	runs.begin("rings", p)
	t.check(runs.running == "rings" and runs.kind == kind, "%s: its panel starts the ring run" % kind)
	var pilot := RingPilot.new(p, _world(base, runs.course_of(kind)))
	pilot.here = pilot.line.size() - 14
	for i in 60 * 40:
		pilot.press()
		await t.get_tree().physics_frame
		if OS.get_environment("DRILL_DEBUG") != "" and i % 10 == 0:
			var lp := base.to_local(p.global_position)
			print("  %s %d z=%.1f y=%.1f x=%.1f" % [kind, runs.done, lp.z - runs.start_z, lp.y, lp.x])
		if runs.running == "":
			break
	p.cmd = ActorCommand.new()
	t.check(runs.bests.has("rings:" + kind), "%s: the rings can be flown clean (%s)" % [kind, runs.last if runs.running == "" else "stuck at ring %d" % runs.done])
	t.check(base.course_stage == -1 and base.course_best.is_empty(), "%s: a ring run is not a run of the course" % kind)
	runs.stop("")


static func _world(base: HomeBase, course: RingCourse) -> RingCourse:
	for k in course.size():
		course.centres[k] = base.to_global(course.centres[k])
	return course


## Stood on each pad in turn: what counts and what it costs.
static func _test_landings(t: Node, base: HomeBase, kind: String) -> void:
	var runs := base.runs
	var p := base.player
	runs.begin("landings", p)
	var pads := runs.total()
	var high := INF
	var falls := true
	for i in pads:
		var top := runs.pad(i)
		falls = falls and (kind != "wings" or top.y <= high + 0.01)
		high = top.y
		p.velocity = Vector3.ZERO
		p.global_position = base.to_global(top + Vector3(1.0, 0.1, 0))
		await t.frames(8)
		if i == 0:
			t.check(runs.done == 1, "%s: standing on the lit pad counts" % kind)
			await t.frames(20)
			t.check(runs.done == 1, "%s: and only once" % kind)
	t.check(falls, "%s: no pad is out of the rig's reach" % kind)
	t.check(runs.running == "" and runs.last.contains("1.0 m off the middle"), "%s: every pad landed on, the board says how near (%s)" % [kind, runs.last])
	var want: float = runs.time + pads * runs.off_costs
	t.check(absf(float(runs.bests.get("landings:" + kind, 0.0)) - want) < 0.1, "%s: and each metre off costs time" % kind)


static func _test_targets(t: Node) -> void:
	var base := await _base(t, "jetpack_mk1", Vector3(0, 0, -22000))
	var runs := base.runs
	var p := base.player
	var inside := base.to_global(Vector3(0, 0.1, runs.start_z - 6.0))
	p.global_position = inside
	await t.frames(5)
	t.check(p.fire_safe, "guns stay safe in the flight hall")
	runs.begin("targets", p)
	await t.frames(3)
	t.check(not p.fire_safe, "but not while the drones are up")
	var up := runs.drones.filter(func(d: HomeBase.RangeTarget) -> bool: return d.visible)
	t.check(up.size() == runs.at_once, "a few drones at a time (%d)" % up.size())
	runs.shot(p, runs.drones[0].global_position)
	t.check(runs.done == 0 and runs.shots == 0, "a hit from the floor does not count")
	p.global_position = inside + Vector3(0, 6, 0)
	await t.frames(3)
	runs.shot(p, runs.drones[0].global_position + Vector3(0, 5, 0))
	t.check(runs.done == 0 and runs.shots == 1, "a miss from the air is a shot")
	var ended := 0
	for i in runs.perches.size() * 3:
		for drone in runs.drones:
			if drone.visible and runs.running != "":
				p.global_position = inside + Vector3(0, 6, 0)
				p.velocity = Vector3.ZERO
				await t.frames(2)
				runs.shot(p, drone.global_position)
				ended += 1
				break
	t.check(runs.running == "" and ended == runs.perches.size(), "every drone comes, and the last ends the run (%d)" % ended)
	t.check(runs.bests.has("targets:jetpack") and runs.last.contains("92%"), "with how many shots hit (%s)" % runs.last)
	await t.frames(2)
	t.check(p.fire_safe, "and the guns are safe again")
	# Nothing solid where a drone flies.
	var space := base.get_world_3d().direct_space_state
	var clear := true
	for perch in runs.perches:
		var ball := SphereShape3D.new()
		ball.radius = 3.5
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.transform.origin = base.to_global(perch + Vector3(0, 0, runs.start_z))
		q.collision_mask = Actor.LAYER_WORLD
		if not space.intersect_shape(q).is_empty():
			clear = false
			print("  blocked: %s" % perch)
	t.check(clear, "the drones hover clear of the hall")
	base.queue_free()
	await t.frames(2)


static func _test_rules(t: Node) -> void:
	var base := await _base(t, "", Vector3(0, 0, -22000))
	var runs := base.runs
	runs.begin("rings", base.player)
	t.check(runs.running == "", "with no rig on there is no run")
	base.show_gear([], {"rig": "jetpack_mk1"})
	await t.frames(5)
	runs = base.runs
	var p := base.player
	p.global_position = base.to_global(Vector3(0, 0.1, runs.start_z - 4.0))
	runs.begin("rings", p)
	await t.frames(3)
	p.global_position = base.to_global(base.spawn_point)
	await t.frames(3)
	t.check(runs.running == "", "leaving the hall stops a run")
	p.global_position = base.to_global(Vector3(0, 0.1, runs.start_z - 4.0))
	runs.begin("rings", p)
	runs.begin("landings", p)
	t.check(runs.running == "landings", "another panel starts its own instead")
	runs._idle = runs.patience
	await t.frames(2)
	t.check(runs.running == "" and runs.bests.is_empty(), "a run left alone ends by itself, with no time")
	# Every route stands clear of what the hall is built of.
	var space := base.get_world_3d().direct_space_state
	var blocked: Array[String] = []
	for kind: String in runs.routes:
		var course := runs.course_of(kind)
		for k in course.size():
			var ball := SphereShape3D.new()
			ball.radius = course.radii[k] * 0.95
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = ball
			q.transform.origin = base.to_global(course.centres[k])
			q.collision_mask = Actor.LAYER_WORLD
			if not space.intersect_shape(q).is_empty():
				blocked.append("%s %d" % [kind, k])
	t.check(blocked.is_empty(), "no ring cuts into the hall %s" % [blocked])
	base.queue_free()
	await t.frames(2)


static func _test_save(t: Node) -> void:
	var runs := FlightRuns.new()
	runs.bests = {"rings:wings": 9.25}
	Profile.persist = true
	runs._save()
	Profile.persist = false
	var back := FlightRuns._read(JSON.parse_string(FileAccess.get_file_as_string(FlightRuns.save_path)))
	DirAccess.remove_absolute(FlightRuns.save_path)
	t.check(back == runs.bests, "best runs come back from disk")
	t.check(FlightRuns._read({"rings:wings": "x", "junk": 2.0, "rings:boots": -1.0}).is_empty(), "a broken file is no best at all")
	runs.free()
