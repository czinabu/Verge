extends Node3D
## What a ring race looks and sounds like to whoever flies it (DESIGN.md
## "Ring races and time trials"): the rings ahead of them, the flier they
## chase, and the boards the best laps are written on. View only, made by
## `PlazaView` only where `Look` is on: it reads `Raid.ring_races`, and the
## one thing it hands back is the chased run's times, for the gap beside the
## clock (`RingRaces.chased`).
##
## The rings are lit for the racer alone, the next one bright and two more
## fainter behind it, so the sky stays empty for everyone else. Standing by
## a course's start on what it is for shows its first two, so you see which
## way it goes.
##
## The flier is the coach's run (the map's `ring_coach()`, recorded with
## `tests/ring_record.tscn` on everyone's first gear) until yours beats it,
## and then your own best (`FlightGhost`, or a bike of light). Your best runs
## are kept on your own disk (`save_path`), apart from the boards, which are
## the server's.
##
## Load with `const RingView := preload("res://core/race/ring_view.gd")`.

const RingRaces := preload("res://core/race/ring_races.gd")
const HOOP := preload("res://assets/shaders/ring_course.gdshader")
## Notes the rings climb through, in semitones over the first, so a lap is a
## tune and a missed ring is a gap in it.
const TUNE: Array[int] = [0, 2, 4, 7, 9]

## Where your own best runs are kept (only while `Profile.persist`).
static var save_path := "user://ring_runs.json"

## How brightly the next ring and those after it are lit.
var ahead: Array[float] = [1.0, 0.4, 0.15]
## Brightness gained or lost a second, and how long (s), how brightly and how
## far open a ring bursts as you go through it.
var ease_rate := 4.0
var burst_time := 0.35
var burst_lit := 1.8
var burst_open := 1.25
## Within this many metres of a course's start it is shown to you, this much
## as brightly, and how often (s) that is looked at.
var start_near := 45.0
var start_lit := 0.6
var look_every := 0.25
## The rings' chime (dB): quiet, it sounds a few times a minute.
var chime_db := -9.0
## A board's words: their height (m), how much closer their lines stand than
## the letters ask (a share of that), the room they have, and how far off
## they are drawn.
var words_tall := 0.17
var words_close := 0.12
var words_wide := 3.1
var words_reach := 60.0

var raid: Raid
var races: RingRaces
var ghost := FlightGhost.new()
## A bike's ghost, and the item it is a copy of.
var bike_ghost: Node3D
var _bike_item := ""
## Course id -> `Run`: the coach's, and the player's own best, unpacked from
## the files (`_coach_file`, `_bests_file`) the first time each is wanted.
var coach := {}
var bests := {}
## Who the coach is, on the boards.
var coach_name := ""
## Course id -> [names, times], the two labels on its board.
var boards := {}

var _hoops: Array[Hoop] = []
## Goes up with every ring gone through: the ring `i` ahead is drawn by hoop
## (_turn + i) % size, so a ring keeps its hoop as it comes nearer.
var _turn := 0
## The course begun near its start, before the clock runs.
var _near: RingCourse
var _look_left := 0.0
## The lap being flown, the one just closed (until the server gives its
## time), and the run being chased.
var _run: Run
var _closed: Run
var _chased: Run
var _coach_file := {}
var _bests_file := {}
var _bests_read := false


## A lap on tape: what it was flown on, the flight itself in the map's space,
## and when it went through each ring.
class Run:
	var course: RingCourse
	var item := ""
	var tape := FlightTape.new()
	var splits := PackedFloat32Array()
	## Rings that have answered since the start: one can do so twice, if the
	## server's word on it came so late that the guess was taken back.
	var taken := 0
	## It packed for the file, once it has been.
	var data := {}

	func seconds() -> float:
		return tape.seconds()

	func to_data() -> Dictionary:
		if data.is_empty():
			data = {"item": item, "tape": tape.to_data()}
		return data

	## Works out when it went through each ring, `frame` putting the map's
	## space in the world's. Left empty if it missed one: the course has
	## moved since, and there is no gap to show.
	func time_rings(frame: Transform3D) -> void:
		splits = PackedFloat32Array([0.0])
		var step := RaceGhost.STEP
		var up := Vector3(0.0, RingCourse.MIDDLE, 0.0)
		var from := frame * tape.path.sample(0.0).origin + up
		var i := 0
		while splits.size() < course.size() and i * step < seconds():
			i += 1
			var to := frame * tape.path.sample(i * step).origin + up
			var share := course.crossed(splits.size(), from, to, 0.5)
			if share >= 0.0:
				splits.append((i - 1 + share) * step)
			from = to
		if splits.size() < course.size():
			splits.clear()

	static func from_data(p_course: RingCourse, raw: Variant) -> Run:
		var flown := FlightTape.from_data(raw.get("tape")) if raw is Dictionary else null
		if flown == null or not ItemDB.has_item(str(raw.get("item", ""))):
			return null
		var run := Run.new()
		run.course = p_course
		run.item = str(raw["item"])
		run.tape = flown
		run.data = raw
		return run


## One ring of light. It keeps its place while its brightness eases to what
## is asked of it (`want`), and flies open when it is gone through.
class Hoop:
	extends MeshInstance3D

	var course: RingCourse
	var ring := -1
	var want := 0.0
	var lit := 0.0
	var burst := 0.0

	func stand(p_course: RingCourse, p_ring: int) -> void:
		if course == p_course and ring == p_ring and burst <= 0.0:
			return
		course = p_course
		ring = p_ring
		lit = 0.0
		burst = 0.0
		var way := course.ways[ring]
		var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		# The torus lies across its own y.
		global_transform = Transform3D(Basis(side, way, side.cross(way)).scaled(Vector3.ONE * course.radii[ring]),
				course.centres[ring])
		set_instance_shader_parameter("tint", course.color)

	func step(delta: float, view: Node) -> void:
		if burst > 0.0:
			burst = maxf(burst - delta / view.burst_time, 0.0)
			lit = view.burst_lit * burst * burst
			var open := lerpf(view.burst_open, 1.0, burst)
			global_basis = global_basis.orthonormalized().scaled(Vector3.ONE * course.radii[ring] * open)
			if burst <= 0.0:
				ring = -1
		else:
			lit = move_toward(lit, want, view.ease_rate * delta)
		visible = lit > 0.001
		if visible:
			set_instance_shader_parameter("lit", lit)


func setup(p_raid: Raid) -> void:
	raid = p_raid
	races = raid.ring_races


func _ready() -> void:
	if races == null or races.courses.is_empty():
		set_process(false)
		set_physics_process(false)
		return
	global_transform = raid.map.global_transform
	add_child(ghost)
	var shape := TorusMesh.new()
	shape.inner_radius = 0.98
	shape.outer_radius = 1.02
	shape.rings = 64
	shape.ring_segments = 6
	var light := ShaderMaterial.new()
	light.shader = HOOP
	shape.material = light
	for i in ahead.size() + 1:
		var hoop := Hoop.new()
		hoop.mesh = shape
		hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hoop.visible = false
		hoop.top_level = true
		add_child(hoop)
		_hoops.append(hoop)
	if raid.map.has_method("ring_coach"):
		var who: Dictionary = raid.map.call("ring_coach")
		coach_name = who["name"]
		if ResourceLoader.exists(who["runs"]):
			_coach_file = (load(who["runs"]) as JSON).data
	_hang_boards()
	races.ring_passed.connect(_on_ring_passed)
	races.lap_closed.connect(_on_lap_closed)
	races.boards_changed.connect(write_boards)
	write_boards()


# --- The rings and the run ------------------------------------------------------

func _on_ring_passed(course: RingCourse, ring: int) -> void:
	var hoop := _hoops[_turn % _hoops.size()]
	hoop.stand(course, ring)
	hoop.burst = 1.0
	_turn += 1
	Sfx.play("ring_pass" if ring > 0 else "ring_start", null, chime_db, 90.0, Sfx.UNIT_SIZE,
			pow(2.0, TUNE[ring % TUNE.size()] / 12.0))
	if ring > 0:
		if _run != null:
			_run.taken += 1
		return
	_closed = _run if _run != null and _run.course == course and _run.taken >= course.size() - 1 else null
	_run = Run.new()
	_run.course = course
	_run.item = RingCourse.item_of(raid.player)
	_chase(course)


func _on_lap_closed(course: RingCourse, result: Dictionary) -> void:
	Sfx.play("ring_best" if result.best else "ring_lap", null, chime_db)
	var run := _closed
	_closed = null
	if run == null or run.course != course:
		return
	run.tape.path.lap_time = result.secs
	var best: Run = bests.get(course.id)
	if best != null and best.seconds() <= run.seconds():
		return
	bests[course.id] = run
	run.time_rings(global_transform)
	_save()
	if _run != null and _run.course == course:
		_chase(course)


## Sends the coach out ahead, or your own best once it is the quicker.
func _chase(course: RingCourse) -> void:
	_unpack(course)
	var to_beat: Run = coach.get(course.id)
	var best: Run = bests.get(course.id)
	if best != null and (to_beat == null or best.seconds() < to_beat.seconds()):
		to_beat = best
	_clear_ghost()
	_chased = to_beat
	races.chased = to_beat.splits if to_beat != null else PackedFloat32Array()
	if course.kind != "bike":
		ghost.watch(raid.player)
		ghost.fly(to_beat.tape if to_beat != null else null)
	elif to_beat != null and to_beat.item != _bike_item:
		if bike_ghost != null:
			bike_ghost.queue_free()
		_bike_item = to_beat.item
		bike_ghost = RaceView.build_ghost(_bike_item, FlightGhost.light())
		add_child(bike_ghost)


func _clear_ghost() -> void:
	ghost.unwatch()
	ghost.clear()
	if bike_ghost != null:
		bike_ghost.visible = false
	_chased = null


func _physics_process(_delta: float) -> void:
	var racer := races.mine()
	if _run == null or racer == null or racer.course != _run.course:
		return
	var body: Node3D = raid.player.vehicle if raid.player.vehicle != null else raid.player
	var yaw: float = body.global_rotation.y if raid.player.vehicle != null else raid.player.cmd.yaw
	_run.tape.record(races.run_time(), to_local(body.global_position), yaw, ghost.held)


func _process(delta: float) -> void:
	var racer := races.mine()
	if racer == null and _run != null:
		_run = null
		_closed = null
		races.chased = PackedFloat32Array()
		_clear_ghost()
	_look_left -= delta
	if racer != null:
		_near = null
	elif _look_left <= 0.0:
		_look_left = look_every
		_near = _course_here()
	var course := racer.course if racer != null else _near
	var next := racer.next if racer != null else 0
	for i in _hoops.size():
		var hoop := _hoops[(_turn + i) % _hoops.size()]
		if hoop.burst <= 0.0:
			hoop.want = 0.0
			if course != null and i < (ahead.size() if racer != null else 2):
				hoop.stand(course, (next + i) % course.size())
				hoop.want = ahead[i] * (1.0 if racer != null else start_lit)
		hoop.step(delta, self)
	if _chased != null:
		# Between ticks too, so it moves as smoothly as you do.
		var time := races.run_time() + Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
		if _chased.course.kind == "bike":
			bike_ghost.visible = time <= _chased.seconds()
			bike_ghost.transform = _chased.tape.path.sample(time)
		else:
			ghost.show_at(time)


## The course whose start the player stands by on what flies it, or null.
func _course_here() -> RingCourse:
	var player := raid.player
	if player == null or not is_instance_valid(player) or player.is_dead:
		return null
	var kind := RingCourse.kind_of(player)
	var course := races.course_for(kind) if kind != "" else null
	if course == null or course.centres[0].distance_squared_to(player.global_position) > start_near * start_near:
		return null
	# Now, while they are not racing yet.
	_unpack(course)
	return course


# --- Runs on disk ---------------------------------------------------------------

func _unpack(course: RingCourse) -> void:
	if not _bests_read:
		_bests_read = true
		var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path)) \
				if Profile.persist and FileAccess.file_exists(save_path) else null
		_bests_file = kept if kept is Dictionary else {}
	for pair: Array in [[coach, _coach_file], [bests, _bests_file]]:
		var runs: Dictionary = pair[0]
		if not runs.has(course.id):
			var run := Run.from_data(course, pair[1].get(course.id))
			if run != null:
				run.time_rings(global_transform)
			runs[course.id] = run


func _save() -> void:
	if not Profile.persist:
		return
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write %s" % save_path)
		return
	for id: String in bests:
		if bests[id] != null:
			_bests_file[id] = (bests[id] as Run).to_data()
	file.store_string(JSON.stringify(_bests_file))


# --- The boards -----------------------------------------------------------------

func _hang_boards() -> void:
	for marker in raid._map_nodes("ring_board"):
		var course := races.course_by_id(str(marker.get_meta("course", "")))
		if course == null:
			continue
		var pair: Array[Label3D] = []
		for side: float in [-1.0, 1.0]:
			var words := Label3D.new()
			# Written on a board, so no plate of light behind them.
			words.set_meta("holo_plate", false)
			words.font_size = 64
			words.pixel_size = words_tall / words.font_size
			words.line_spacing = -words_close * words.font_size
			words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side < 0.0 else HORIZONTAL_ALIGNMENT_RIGHT
			words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			words.modulate = course.color.lerp(Color.WHITE, 0.6)
			words.visibility_range_end = words_reach
			words.position = Vector3(side * words_wide * 0.5, 0.66, 0.0)
			marker.add_child(words)
			pair.append(words)
		boards[course.id] = pair


## Writes every board again, a name cut short where it would run into the
## time beside it (it can be 20 letters). Label3D ignores words it already
## shows.
func write_boards() -> void:
	for id: String in boards:
		var lines := board_lines(id)
		var words: Label3D = boards[id][0]
		var font := words.font if words.font != null else ThemeDB.fallback_font
		for i in lines[0].size():
			var taken := font.get_string_size(lines[1][i] + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, words.font_size).x
			lines[0][i] = Hud.cut_to(font, lines[0][i], words_wide / words.pixel_size - taken, words.font_size)
		words.text = "\n".join(lines[0])
		(boards[id][1] as Label3D).text = "\n".join(lines[1])


## What a course's board says, as [names, times], a line for each: the
## fastest players, the fastest on each Mk (or bike), and you, or the coach
## until you have a lap. Both have words on every line: a label leaves an
## empty one out, and the two would no longer stand level.
func board_lines(id: String) -> Array[PackedStringArray]:
	var names := PackedStringArray()
	var times := PackedStringArray()
	var board := races.board(id)
	var top: Array = board.get("top", [])
	for i in top.size():
		names.append("%d  %s" % [i + 1, top[i][0]])
		times.append("%s  %s" % [_short(top[i][1]), Race.format_time(top[i][2])])
	if top.is_empty():
		names.append("No laps yet")
		times.append("-:--.--")
	var classes: Array = board.get("classes", [])
	if classes.size() > 1:
		names.append("BY BIKE" if races.course_by_id(id).kind == "bike" else "BY RIG")
		times.append("FASTEST")
		for row: Array in classes:
			names.append("%s  %s" % [_short(row[0]), row[1]])
			times.append(Race.format_time(row[2]))
	var standing := races.standing(id)
	if not standing.is_empty():
		names.append("You  %s" % RingRaces.ordinal(standing[0]))
		times.append(Race.format_time(standing[1]))
	elif _coach_file.has(id):
		names.append("%s, to beat" % coach_name)
		times.append(Race.format_time(float(_coach_file[id]["tape"]["secs"])))
	return [names, times]


## A bike by its first name, so a line has room for the rider's.
func _short(of: String) -> String:
	return of.get_slice(" ", 0)
