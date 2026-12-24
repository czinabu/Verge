extends RefCounted
## Flies the Concourse's ring courses (`RingCourse`) as a player would, on
## the keys alone, for the `ring_races` checks, Wren's runs
## (`ring_record.gd`) and the renders (`--rings-only`). It follows a smooth
## line through the rings; with `skill` it uses the rig's own techniques on
## the way (dives and late burns, slope kicks and dashes, stoops and clean
## pull-outs), and without it holds Shift and only climbs or sinks to the
## next ring.
##
## Load with `const RingPilot := preload("res://tests/ring_pilot.gd")`.

## What each course is flown on: everyone's first rig of its kind.
const GEAR := {"wings": "wings_glide", "jetpack": "jetpack_mk1", "boots": "boots_thruster", "bike": "bike_scrapper"}

var actor: Actor
var course: RingCourse
var skill := true
## The ring it flies at.
var next := 0
## Smooth line through the rings, a point about every metre, and where along
## it each ring stands.
var line := PackedVector3Array()
var marks := PackedInt32Array()
## The point of the line it is beside.
var here := 0

var _was := Vector3.INF
var _phase := "level"
var _since := 0
var _rest := 0.0


func _init(p_actor: Actor, p_course: RingCourse, p_skill := true) -> void:
	actor = p_actor
	course = p_course
	skill = p_skill
	for k in course.size():
		var from := course.centres[k]
		var to := course.centres[(k + 1) % course.size()]
		var far := from.distance_to(to)
		var out := course.ways[k] * far
		var into := course.ways[(k + 1) % course.size()] * far
		marks.append(line.size())
		var steps := maxi(ceili(far), 1)
		for i in steps:
			var t := float(i) / steps
			var t2 := t * t
			var t3 := t2 * t
			line.append(from * (2.0 * t3 - 3.0 * t2 + 1.0) + out * (t3 - 2.0 * t2 + t) \
					+ to * (3.0 * t2 - 2.0 * t3) + into * (t3 - t2))


## Behind the start ring and level with it, already moving: `back` metres.
func set_off(back := 18.0, speed := 20.0) -> void:
	var way := Vector3(course.ways[0].x, 0.0, course.ways[0].z).normalized()
	var at := course.centres[0] - way * back
	if actor.vehicle != null:
		at.y = 0.3
		actor.vehicle.global_position = at
		actor.vehicle.set("heading", atan2(-way.x, -way.z))
	else:
		actor.global_position = at - Vector3(0.0, RingCourse.MIDDLE, 0.0)
		actor.velocity = way * speed
	next = 0
	here = line.size() - int(back)
	_was = Vector3.INF
	_phase = "level"


## Metres along the line to the next ring.
func left() -> float:
	return posmod(marks[next] - here, line.size())


## One tick's keys. Call it before every physics tick.
func press(delta := 1.0 / 60.0) -> void:
	var at := RingCourse.middle(actor)
	if _was != Vector3.INF and course.crossed(next, _was, at) >= 0.0:
		next = (next + 1) % course.size()
	_was = at
	_find_place(at)
	var cmd := actor.cmd
	cmd.jump_pressed = false
	cmd.sprint_pressed = false
	cmd.dash = false
	cmd.descend = false
	cmd.jump = false
	cmd.move = Vector2(0.0, 1.0)
	_since += 1
	_rest += delta
	match course.kind:
		"jetpack":
			_steer(at, 0.55)
			_press_jetpack(at)
		"boots":
			_steer(at, 0.3)
			_press_boots(at)
		"wings":
			_steer(at, 0.5)
			_press_wings(at)
		"bike":
			_press_bike(at)


func _find_place(at: Vector3) -> void:
	var best := INF
	var found := here
	for i in 40:
		var k := (here + i) % line.size()
		var off := line[k] - at
		var far := off.x * off.x + off.z * off.z + off.y * off.y * 0.1
		if far < best:
			best = far
			found = k
	here = found


func _flat() -> float:
	return Vector2(actor.velocity.x, actor.velocity.z).length()


## Turns the view onto the line `secs` seconds ahead.
func _steer(at: Vector3, secs: float) -> void:
	var ahead := line[(here + maxi(int(_flat() * secs), 4)) % line.size()] - at
	actor.cmd.yaw = atan2(-ahead.x, -ahead.z)


func _press_jetpack(at: Vector3) -> void:
	var cmd := actor.cmd
	var p := actor
	cmd.sprint = true
	cmd.sprint_pressed = not p.flight.is_boosting
	if p.is_on_floor():
		cmd.jump_pressed = true
		cmd.jump = true
		return
	var goal := course.centres[next].y
	var time := left() / maxf(_flat(), 8.0)
	var over := at.y - goal
	var up := p.velocity.y
	var peak := at.y + (up * up / (2.0 * p.gravity) if up > 0.0 else 0.0)
	if not skill:
		if over < -0.6:
			cmd.jump = true
		elif over > 2.5 and time < _fall_time(over, 40.0) + 0.3:
			# Lets go and falls to it, which cools the pack too.
			cmd.sprint = false
			cmd.sprint_pressed = false
		return
	var ground := p.height_above_ground(14.0)
	if over < -2.0 and up < -8.0:
		# Through a low ring and still falling: on down, and a late burn
		# throws it up at the next.
		if p.late_burn_open() and ground / -up < 0.2:
			cmd.jump_pressed = true
		else:
			cmd.descend = ground < 12.0
	elif over > 1.0 and time < _fall_time(over, 18.0) + 0.15:
		cmd.descend = true
	elif peak < goal - 1.5 and up < p.flight.max_rise_speed + 1.0:
		cmd.jump = true


## Seconds a dive from level takes to fall `far` metres, at up to `most` m/s.
func _fall_time(far: float, most: float) -> float:
	var ramp := most * most / (2.0 * actor.gravity)
	return sqrt(2.0 * far / actor.gravity) if far < ramp else most / actor.gravity + (far - ramp) / most


func _press_boots(at: Vector3) -> void:
	var cmd := actor.cmd
	var p := actor
	cmd.sprint = true
	cmd.sprint_pressed = true
	if p.is_on_floor():
		cmd.jump_pressed = _since % 6 == 0
		return
	var goal := course.centres[next].y
	var time := left() / maxf(_flat(), 8.0)
	var need := goal - at.y
	if need > 1.2 and time < need / 7.0 + 0.6:
		# Up: kicks while there are charges, the heel jets when not.
		if p.velocity.y < 3.0 and p.flight.charges > 0 and need > 2.0:
			cmd.jump_pressed = true
		elif p.velocity.y < 7.0:
			cmd.jump = true
		return
	if at.y - goal > 3.0 and p.height_above_ground(6.0) > 4.0:
		cmd.descend = true
	if not skill:
		return
	if p.slope_kick_left > 0.0 and p.slope_kick_left < 0.25:
		cmd.jump_pressed = true
		_rest = 1.25
	elif _rest >= 1.25 and p.flight.charges > 1 and p.slope_kick_left <= 0.0 and absf(need) < 1.5 and _straight(14):
		cmd.dash = true
		_rest = 0.0


## True where the line runs straight for `metres` ahead.
func _straight(metres: int) -> bool:
	var a := line[(here + 2) % line.size()] - line[here]
	var b := line[(here + metres) % line.size()] - line[(here + metres - 2) % line.size()]
	return Vector2(a.x, a.z).normalized().dot(Vector2(b.x, b.z).normalized()) > 0.97


func _press_wings(at: Vector3) -> void:
	var cmd := actor.cmd
	var p := actor
	cmd.jump = true
	if p.is_on_floor():
		cmd.jump_pressed = _since % 4 == 0
		cmd.sprint = true
		return
	if not p.flight.is_gliding and p.velocity.y > 0.0:
		return
	var goal := course.centres[next].y
	var time := left() / maxf(_flat(), 8.0)
	var fall := maxf(-p.velocity.y, 0.0)
	# How much further a dive let go now still falls.
	var carry := fall * 0.12 + fall * fall / 75.0
	# And how high a climb let go now still goes: the nose takes a moment to
	# come level.
	var up := maxf(p.velocity.y, 0.0)
	var peak := at.y + up * 0.3 + up * up / (2.0 * p.gravity)
	match _phase:
		"dive":
			var under := maxf(goal if goal < at.y else 0.0, RingCourse.MIDDLE + 1.2)
			if at.y - carry < under:
				_phase = "open"
				_since = 0
		"open":
			if _since >= (9 if skill else 1):
				_phase = "pull"
				_since = 0
		"pull":
			if p.velocity.y > 1.0 or (_since > 20 and at.y > goal - 1.0):
				_phase = "climb"
		"climb":
			if peak > goal + 0.5:
				_phase = "level"
		"level":
			# Down as soon as the next ring is a low one, to skim to it on
			# the dive's speed; without skill, no sooner than it must.
			if at.y > goal + 2.0 and (skill or time < (at.y - goal) / 12.5 + 0.5):
				_phase = "dive"
			elif peak < goal - 1.0:
				_phase = "climb"
	cmd.move.y = {"dive": 1.0, "open": 0.0, "pull": -1.0, "climb": -1.0, "level": 0.0}[_phase]
	# Shift thrusts while the tank lasts, then soars; with the nose up it
	# only helps once the swoop has spent its speed.
	cmd.sprint = _phase in ["open", "level"] or (_phase == "climb" and _flat() < 21.5)


func _press_bike(at: Vector3) -> void:
	var cmd := actor.cmd
	var bike := actor.vehicle
	if bike == null:
		return
	var speed := absf(float(bike.get("speed")))
	var target := line[(here + 5 + int(speed * 0.35)) % line.size()]
	var facing := Basis(Vector3.UP, float(bike.get("heading")) + float(bike.get("slip"))) * Vector3.FORWARD
	var want := Vector3(target.x - at.x, 0.0, target.z - at.z).normalized()
	cmd.move = Vector2(clampf(-facing.signed_angle_to(want, Vector3.UP) * 3.0, -1.0, 1.0), 1.0)
	cmd.yaw = float(bike.get("heading"))
	cmd.sprint = true
	# Brakes for the bend ahead that is tighter than the bike turns.
	var brake := maxf(float(bike.get("brake_decel")), 1.0)
	var rate := float(bike.get("turn_rate")) * (0.95 if skill else 0.7)
	for far in range(4, int(speed * speed / (2.0 * brake)) + 24, 4):
		var i := here + far
		var a := line[i % line.size()] - line[(i - 6 + line.size()) % line.size()]
		var b := line[(i + 6) % line.size()] - line[i % line.size()]
		var bend := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
		var allowed := 6.0 / maxf(bend, 0.001) * rate
		if speed * speed - allowed * allowed > 2.0 * brake * maxf(far - 4.0, 0.0):
			cmd.move.y = -1.0
			cmd.sprint = false
			break
