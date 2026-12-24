extends RefCounted
## Ring races (DESIGN.md "Ring races and time trials"): courses of rings
## through a safe zone's sky, one for each kind of rig and one for bikes,
## flown against the clock. Nobody signs up: going through a course's first
## ring on what the course is for starts the clock, the rings are taken in
## order, and that first ring again is the finish and the start of the next
## lap. Leaving off costs nothing.
##
## The courses are the map's (`ring_courses()`, see the map contract in
## `WorldDef`). The authority judges everyone (`_judge`): it steps each
## body's way through the rings between one tick and the next, so a time is
## exact to well under a tick, and it keeps the boards (`RingBoards`). What
## it decides goes to the racer alone through `news`. A client judges only
## its own player, as a guess, so a ring answers at once (`_guess`), and the
## server's word always wins (`heard`).
##
## Load with `const RingRaces := preload("res://core/race/ring_races.gd")`.

const RingBoards := preload("res://core/race/ring_boards.gd")

## Authority: what happened to `actor`'s run, as plain data for a message:
##   {"course", "ring"}                 went through a ring (0: off the start)
##   ... with "secs", "best", "was", "place"  when ring 0 closed a lap
##   {"course", "over": true}           the run was called off
signal news(actor: Actor, what: Dictionary)
## The boards changed: a new best somewhere, or the server sent them.
signal boards_changed
## The local player went through a ring, closed a lap (`RingBoards.enter`'s
## answer, on the authority's word) or stopped racing: for the view.
signal ring_passed(course: RingCourse, ring: int)
signal lap_closed(course: RingCourse, result: Dictionary)
signal run_over

## A step longer than this in one tick (m) was no flight: a portal, an
## Abandon, a correction. It ends a run and never goes through a ring.
var longest_step := 6.0
## A run is called off after this many seconds without a ring, or sooner
## before its first one: most people through the gate are only passing.
var patience := 25.0
var first_patience := 8.0
## The authority's rings are this much wider (m) than the ones a client
## judges by, so a ring you saw yourself go through is not refused for the
## little the two disagree by.
var slack := 0.5
## Seconds a client's guess may wait for the server's word before it is
## taken back.
var confirm_in := 1.5
## How long a closed lap's time is shown (s).
var result_time := 5.0

## Untyped: the raid preloads this file.
var raid: Node
var courses: Array[RingCourse] = []
## The authority's boards.
var boards := RingBoards.new()
## What a client was last sent of them (`RingBoards.shown` and `mine`).
var sent_boards := {}
var sent_mine := {}
## The times at which the run the local player is chasing went through each
## ring, set by the view, for the gap in `line`. Empty: no gap.
var chased := PackedFloat32Array()

## Instance id of an actor -> their `Racer` (authority), and the local
## player's own on a client.
var _racers := {}
var _mine := Racer.new()
var _mine_id := 0
## Client: the run as the server last told it, and the guesses since that it
## has not answered, [course, ring, when], oldest first. `_mine` is the one
## with the other on top.
var _told := Racer.new()
var _ahead: Array[Array] = []


## Someone's run: the course they are on (null for none), the ring they go
## through next, and when they went off the start and through the last ring.
class Racer:
	var at := Vector3.INF
	var course: RingCourse
	var item := ""
	var next := 0
	var began := 0.0
	var passed_at := 0.0
	## The last closed lap, and when it closed.
	var result := {}
	var closed_at := -INF

	func follow(other: Racer) -> void:
		course = other.course
		next = other.next
		began = other.began
		passed_at = other.passed_at


## Takes the courses out of the map: on every machine, once it stands.
func build(p_raid: Node) -> void:
	raid = p_raid
	courses.clear()
	if raid.map == null or not raid.map.has_method("ring_courses"):
		return
	for data: Dictionary in raid.map.call("ring_courses"):
		courses.append(RingCourse.from_data(data, raid.map.global_transform))
	raid.actor_removed.connect(_on_actor_removed)


func _on_actor_removed(actor: Actor) -> void:
	_racers.erase(actor.get_instance_id())


func course_by_id(id: String) -> RingCourse:
	for course in courses:
		if course.id == id:
			return course
	return null


## The course for a kind of rig, or null.
func course_for(kind: String) -> RingCourse:
	for course in courses:
		if course.kind == kind:
			return course
	return null


## Every tick, on every machine.
func tick(delta: float) -> void:
	if courses.is_empty():
		return
	if raid.mode == raid.Mode.CLIENT:
		_guess(delta)
		return
	for state: Object in raid.players:
		var actor: Variant = state.actor
		if is_instance_valid(actor) and not state.finished:
			_judge(actor, str(state.owner), delta)


## The local player's run, or null while they are on none.
func mine() -> Racer:
	var racer := _of(raid.player) if raid != null else null
	return racer if racer != null and racer.course != null else null


func _of(actor: Variant) -> Racer:
	if actor == null or not is_instance_valid(actor):
		return null
	return _mine if raid.mode == raid.Mode.CLIENT else _racers.get(actor.get_instance_id())


# --- The authority --------------------------------------------------------------

func _judge(actor: Actor, owner: String, delta: float) -> void:
	var id := actor.get_instance_id()
	var racer: Racer = _racers.get(id)
	if racer == null:
		racer = Racer.new()
		_racers[id] = racer
	var from := racer.at
	var at := RingCourse.middle(actor)
	racer.at = at
	if from == Vector3.INF:
		return
	var kind := RingCourse.kind_of(actor)
	var jumped := from.distance_squared_to(at) > longest_step * longest_step
	if racer.course != null and (jumped or kind != racer.course.kind or RingCourse.item_of(actor) != racer.item
			or raid.clock - racer.passed_at > (patience if racer.next != 1 else first_patience)):
		_tell(actor, {"course": racer.course.id, "over": true})
		racer.course = null
	if jumped or kind == "":
		return
	var hit := _crossing(racer, kind, from, at, slack)
	if hit.is_empty():
		return
	var course: RingCourse = hit[0]
	var ring: int = hit[1]
	var when: float = raid.clock - delta * (1.0 - float(hit[2]))
	var closed := racer.course == course and racer.next == 0
	var secs := when - racer.began
	var serial := boards.serial
	_go_through(racer, course, ring, when)
	var what := {"course": course.id, "ring": ring}
	if closed:
		what.merge(boards.enter(course.id, owner, actor.display_name, racer.item, secs))
		racer.result = what
		racer.closed_at = raid.clock
	racer.item = RingCourse.item_of(actor)
	_tell(actor, what)
	if boards.serial != serial:
		boards_changed.emit()


## The ring a step goes through, as [course, ring, share of the step], or []:
## the next one of the run, or the start again, or the start of the course
## for `kind`.
func _crossing(racer: Racer, kind: String, from: Vector3, at: Vector3, wider: float) -> Array:
	var course := racer.course if racer.course != null else course_for(kind)
	if course == null or course.kind != kind:
		return []
	if racer.course != null:
		var share := course.crossed(racer.next, from, at, wider)
		if share >= 0.0:
			return [course, racer.next, share]
	var again := course.crossed(0, from, at, wider)
	return [course, 0, again] if again >= 0.0 else []


## `racer` has just gone through `ring`: on to the next one, the clock set
## going again at the start.
func _go_through(racer: Racer, course: RingCourse, ring: int, when: float) -> void:
	racer.course = course
	racer.next = (ring + 1) % course.size()
	racer.passed_at = when
	if ring == 0:
		racer.began = when


func _tell(actor: Actor, what: Dictionary) -> void:
	news.emit(actor, what)
	if actor == raid.player:
		_show(what)


## The local player's own news, for the view.
func _show(what: Dictionary) -> void:
	if what.has("over"):
		run_over.emit()
		return
	var course := course_by_id(what.course)
	ring_passed.emit(course, what.ring)
	if what.has("secs"):
		lap_closed.emit(course, what)


# --- A client -------------------------------------------------------------------

## Goes on ahead of the server through the rings, so they answer at once.
func _guess(delta: float) -> void:
	var actor: Actor = raid.player
	if actor == null or not is_instance_valid(actor):
		return
	if actor.get_instance_id() != _mine_id:
		# A new body: whatever the last one was racing is over.
		_mine_id = actor.get_instance_id()
		_mine = Racer.new()
		_told = Racer.new()
		_ahead.clear()
		run_over.emit()
	var from := _mine.at
	var at := RingCourse.middle(actor)
	_mine.at = at
	if not _ahead.is_empty() and raid.clock - float(_ahead[0][2]) > confirm_in:
		# The server never saw that one: back to the run it knows of.
		_ahead.clear()
		_mine.follow(_told)
		if _mine.course == null:
			run_over.emit()
	if from == Vector3.INF or from.distance_squared_to(at) > longest_step * longest_step:
		return
	var kind := RingCourse.kind_of(actor)
	var hit := _crossing(_mine, kind, from, at, 0.0) if kind != "" else []
	if hit.is_empty():
		return
	var when: float = raid.clock - delta * (1.0 - float(hit[2]))
	_go_through(_mine, hit[0], hit[1], when)
	_ahead.append([hit[0], hit[1], when])
	ring_passed.emit(hit[0], hit[1])


## Client: the server's word on this player's own run (`news`).
func heard(raw: Dictionary) -> void:
	var course := course_by_id(str(raw.get("course", "")))
	if course == null or raid == null or raid.mode != raid.Mode.CLIENT:
		return
	if raw.has("over"):
		_told.course = null
		# A new start of ours may be on its way there already.
		if _ahead.is_empty():
			_mine.course = null
			run_over.emit()
		return
	var ring := clampi(int(raw.get("ring", 0)), 0, course.size() - 1)
	if not _ahead.is_empty() and _ahead[0][0] == course and _ahead[0][1] == ring:
		_go_through(_told, course, ring, _ahead.pop_front()[2])
	else:
		# It saw what we did not.
		_ahead.clear()
		_go_through(_told, course, ring, raid.clock)
		_mine.follow(_told)
		ring_passed.emit(course, ring)
	if RingBoards.is_lap(raw.get("secs")):
		_mine.result = {"course": course.id, "secs": float(raw.secs), "best": bool(raw.get("best", false)),
				"was": float(raw.get("was", -1.0)), "place": int(raw.get("place", 0))}
		_mine.closed_at = raid.clock
		lap_closed.emit(course, _mine.result)


## Client: the boards, and where this player stands on them.
func hear_boards(shown: Variant, own: Variant) -> void:
	sent_boards = RingBoards.clean_shown(shown)
	sent_mine = RingBoards.clean_mine(own)
	boards_changed.emit()


# --- What is read of it -----------------------------------------------------------

## A course's board as it is shown (`RingBoards.shown`), {} while empty.
func board(id: String) -> Dictionary:
	return (sent_boards if raid.mode == raid.Mode.CLIENT else boards.shown()).get(id, {})


## Where the local player stands on it: [place, secs], or [].
func standing(id: String) -> Array:
	if raid.mode == raid.Mode.CLIENT:
		return sent_mine.get(id, [])
	var state: Object = raid.state_for(raid.player) if raid.player != null else null
	return boards.standings(id).get(state.owner, []) if state != null else []


## Seconds since the local player went off the start.
func run_time() -> float:
	var racer := mine()
	return raid.clock - racer.began if racer != null else 0.0


## Where the ring the local player goes through next stands, or null while
## they are not racing.
func next_ring() -> Variant:
	var racer := mine()
	return racer.course.centres[racer.next] if racer != null else null


## The line the visor and the watch show the local player ("" while they
## are not racing): the lap just closed for a moment, else how far round
## they are, the clock and the gap to what they chase.
func line() -> String:
	var racer := _of(raid.player) if raid != null and not courses.is_empty() else null
	if racer == null:
		return ""
	if not racer.result.is_empty() and raid.clock - racer.closed_at < result_time:
		var lap := racer.result
		var text := Race.format_time(lap.secs)
		if lap.best:
			text += " · your best"
		elif lap.was > 0.0:
			text += " · " + Race.format_delta(lap.secs - lap.was)
		return text + (" · %s here" % ordinal(lap.place) if lap.place > 0 else "")
	if racer.course == null:
		return ""
	var size := racer.course.size()
	var text := "Ring %d/%d · %s" % [racer.next if racer.next > 0 else size, size, Race.format_time(run_time())]
	var last := posmod(racer.next - 1, size)
	if last > 0 and chased.size() == size:
		text += " · " + Race.format_delta(racer.passed_at - racer.began - chased[last])
	return text


## 1st, 2nd, 3rd, 4th.
static func ordinal(n: int) -> String:
	var teen := n % 100 >= 11 and n % 100 <= 13
	return "%d%s" % [n, "th" if teen else {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")]
