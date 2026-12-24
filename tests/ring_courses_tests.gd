extends RefCounted
## The `ring_courses` checks: the Concourse's own ring courses
## (`worlds/plaza/ring_courses.gd`). Every ring and the way between them is
## clear of the city and of the doors that would whisk a racer off, the
## tests' pilot flies each on everyone's first gear with the server's judge
## watching, flying well beats holding Shift, and Wren still flies what the
## game does. The rules themselves are in `ring_races`.
## Nothing here starts a server.

const RingFlight := preload("res://tests/ring_flight.gd")
const RingView := preload("res://core/race/ring_view.gd")
const PlazaView := preload("res://core/social/plaza_view.gd")


static func run(t: Node) -> void:
	print("Ring courses")
	var raid := RingFlight.open_plaza(t)
	var races := raid.ring_races
	await t.frames(3)
	_test_map(t, raid)
	_test_clear(t, raid)
	var flights: Array[RingFlight.Flight] = []
	for skill: bool in [true, false]:
		for course in races.courses:
			flights.append(await RingFlight.set_off(t, raid, course, "%s %s" % [course.title.to_pascal_case(), "Ace" if skill else "Novice"], skill))
	await RingFlight.fly(t, flights)
	for flight in flights:
		var course := flight.course
		# What they heard up to the end of the lap.
		var rings: Array = flight.heard.slice(0, course.size() + 1).map(func(what: Dictionary) -> int: return what.get("ring", -1))
		t.check(flight.secs > 0.0 and rings == range(course.size()) + [0],
				"%s: %s goes through all %d rings in order (%.2f s)" % [course.id, flight.actor.display_name, course.size(), flight.secs])
	var coach := _coach(races)
	for i in races.courses.size():
		var course := races.courses[i]
		var ace := flights[i]
		var novice := flights[i + races.courses.size()]
		t.check(not ace.overheated, "%s: flown well, everyone's first gear lasts the lap" % course.id)
		if course.kind == "bike":
			t.check(ace.secs <= novice.secs + 0.1, "bike: late braking is no slower")
		else:
			t.check(ace.secs < novice.secs - 1.0, "%s: technique beats holding Shift (%.2f s against %.2f)" % [course.id, ace.secs, novice.secs])
		t.check(races.boards.place_of(course.id, raid.state_for(ace.actor).owner) == 1 and races.boards.top(course.id).size() == 2,
				"%s: both laps are on its board" % course.id)
		var wren: RingView.Run = coach.get(course.id)
		t.check(wren != null and wren.splits.size() == course.size(), "%s: Wren's taped lap goes through every ring" % course.id)
		if wren != null:
			t.check(absf(wren.seconds() - ace.secs) < 0.4, "%s: and is what the game still flies (%.2f s taped, %.2f now; tape again with ring_record.tscn)" % [
					course.id, wren.seconds(), ace.secs])
			t.check(course.kind == "bike" or not wren.tape._poses.is_empty(), "%s: with the body as it was held" % course.id)
	raid.queue_free()
	await t.frames(2)


static func _coach(races: RefCounted) -> Dictionary:
	var out := {}
	var raw: Dictionary = (load(races.raid.map.ring_coach()["runs"]) as JSON).data
	for course: RingCourse in races.courses:
		var run := RingView.Run.from_data(course, raw.get(course.id))
		if run != null:
			run.time_rings(races.raid.map.global_transform)
			out[course.id] = run
	return out


static func _test_map(t: Node, raid: Raid) -> void:
	var courses := raid.ring_races.courses
	t.check(courses.map(func(course: RingCourse) -> String: return course.kind) == RingCourse.KINDS, "a course for each kind of rig, and one for bikes")
	var gate: Array = raid.map._club_ring()
	t.check(courses.all(func(course: RingCourse) -> bool:
		return course.kind == "bike" or (course.centres[0].distance_to(gate[0]) < 0.1 and absf(course.radii[0] - float(gate[2])) < 0.1)),
			"every rig starts at the ring of light on the flight club's roof")
	var boards := raid._map_nodes("ring_board").map(func(node: Node3D) -> String: return node.get_meta("course"))
	boards.sort()
	var ids := courses.map(func(course: RingCourse) -> String: return course.id)
	ids.sort()
	t.check(boards == ids, "each course has its board at the club")


## Nothing solid stands in a ring or on the line through them, and the line
## passes through no door that would take a racer somewhere else.
static func _test_clear(t: Node, raid: Raid) -> void:
	var space := raid.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	for course in raid.ring_races.courses:
		var blocked := PackedStringArray()
		ball.radius = 0.3
		for k in course.size():
			var side := course.ways[k].cross(Vector3.UP).normalized()
			var up := side.cross(course.ways[k]).normalized()
			var bad := 0
			for a in 16:
				for out: float in [0.5, 0.95]:
					var at := course.centres[k] + (side * cos(TAU * a / 16.0) + up * sin(TAU * a / 16.0)) * course.radii[k] * out
					query.transform = Transform3D(Basis.IDENTITY, at)
					if at.y > 0.35 and not space.intersect_shape(query, 1).is_empty():
						bad += 1
			# Its rim may touch a roof or a rail.
			if bad > 2:
				blocked.append("ring %d (%d of 32 points)" % [k, bad])
		ball.radius = 1.0 if course.kind == "bike" else 1.4
		var pilot := RingFlight.RingPilot.new(null, course)
		var doors := {}
		for i in pilot.line.size():
			var at := pilot.line[i]
			at.y = maxf(at.y, ball.radius + 0.15)
			query.transform = Transform3D(Basis.IDENTITY, at)
			if not space.intersect_shape(query, 1).is_empty():
				blocked.append("the line at %s" % at.snapped(Vector3.ONE))
			var door := PlazaView.portal_at(raid, pilot.line[i] - Vector3(0, RingCourse.MIDDLE, 0))
			if door != null and door.has_meta("walk_box"):
				doors[door.get_meta("destination", "")] = true
		t.check(blocked.is_empty(), "%s: nothing solid stands in its way %s" % [course.id, ", ".join(blocked)])
		t.check(doors.is_empty(), "%s: and no door takes you off it %s" % [course.id, doors.keys()])
