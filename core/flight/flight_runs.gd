class_name FlightRuns
extends Node3D
## The practice runs in the base's flight hall (DESIGN.md "Flight practice
## runs"), for any rig: rings to steer through, pads to land on and drones to
## shoot down from the air. Each is started at a panel of its own inside the
## hall's door, the clock runs from the first ring, pad or drone to the last,
## and how it went is written on the boards, never on the screen.
##
## A piece of the base like its flight drills (`FlightDrills`):
## `HomeBase._build_course` makes one and `HomeBase` ticks it. It reads the
## actor and never changes it, nothing in it is real damage, and it pays
## nothing. Best runs are the player's own, on their own disk (`save_path`).

const HOOP := preload("res://assets/shaders/ring_course.gdshader")
const TITLES := {"rings": "RING RUN", "landings": "LANDINGS", "targets": "AIR TARGETS"}
const INK := Color(0.6, 0.95, 1.0)

## Where best runs are kept (only while `Profile.persist`).
static var save_path := "user://flight_runs.json"

## The rings each kind of rig flies (`RingCourse.kind_of`), from the hall's
## start line: [middle, radius], z back into the hall. Each asks for what
## its rig does: climbs and dives, low skating and kicks, wide sweeps.
var routes := {
	"jetpack": [[Vector3(0, 3.2, -18), 2.8], [Vector3(7, 9, -42), 2.8], [Vector3(-1, 6, -62), 2.8], [Vector3(10, 11, -84), 2.8],
		[Vector3(7, 6, -108), 2.8], [Vector3(-1, 10, -132), 2.8]],
	"boots": [[Vector3(0, 3.2, -18), 2.8], [Vector3(7, 7, -38), 2.8], [Vector3(-1, 3.2, -58), 2.8], [Vector3(10, 7, -78), 2.8],
		[Vector3(7, 3.2, -98), 2.8], [Vector3(-3, 7, -116), 2.8], [Vector3(3, 3.2, -134), 2.8]],
	"wings": [[Vector3(0, 7, -20), 3.4], [Vector3(6, 9, -42), 3.4], [Vector3(-2, 6, -63), 3.4], [Vector3(8, 8, -86), 3.4],
		[Vector3(8, 6, -107), 3.4], [Vector3(2, 5, -129), 3.4]],
}
## The pillars to land on past the course's towers: [x, how high, z], and
## how wide they are. The last pad is on the floor (height 0).
var pillars := [Vector3(6, 11, -62), Vector3(16, 5, -88), Vector3(2, 9, -101), Vector3(14, 3, -114), Vector3(2, 0, -132)]
var pillar_wide := 4.0
## The pads each kind of rig lands on, in order: 0 and 1 are the course's
## towers, the rest `pillars`. Wings cannot climb, so theirs only go down.
var landings := {"jetpack": [0, 1, 2, 3, 4, 5, 6], "boots": [0, 1, 2, 3, 4, 5, 6], "wings": [0, 1, 3, 5, 6]}
## Standing on a pad counts under this speed (m/s), and every metre off its
## middle adds this many seconds.
var settled := 2.5
var off_costs := 0.5
## Where the drones hover, in the order they come, and how many are up at
## once.
var perches: Array[Vector3] = [Vector3(4, 9, -30), Vector3(-2, 14, -44), Vector3(12, 18, -46), Vector3(-1, 7, -58), Vector3(14, 11, -70),
	Vector3(2, 19, -76), Vector3(-3, 10, -86), Vector3(9, 15, -96), Vector3(17, 8, -102), Vector3(-5, 16, -112), Vector3(8, 9, -124), Vector3(0, 13, -120)]
var at_once := 3
## A run is over after this many seconds with nothing hit.
var patience := 45.0
## How brightly the next mark and the two after it are lit: quiet, as the
## ring races' are (`RingView`).
var ahead: Array[float] = [1.0, 0.4, 0.15]

var base: HomeBase
var start_z := 0.0
## The run being flown, or "", and the kind of rig it is flown on.
var running := ""
var kind := ""
## Rings, pads or drones done so far, and the clock (it runs from the first).
var done := 0
var time := 0.0
## Metres off the pads' middles so far, and shots fired from the air and hits.
var drift := 0.0
var shots := 0
var hits := 0
## What the boards say of the last run.
var last := ""
## Best runs in seconds: "rings:jetpack" and so on.
var bests := {}
var boards: Array[Label3D] = []
var panels := {}
var drones: Array[HomeBase.RangeTarget] = []

var _course: RingCourse
var _idle := 0.0
var _clock := 0.0
var _was := Vector3.INF
var _hoops: Array[MeshInstance3D] = []


## One run's panel: starts it, or stops the one being flown.
class RunPanel:
	extends Interactable

	var runs: FlightRuns
	var run := ""

	func get_prompt() -> String:
		var title := str(TITLES[run]).to_lower()
		if runs.running == run:
			return "[F] Stop the %s" % title
		if RingCourse.kind_of(runs.base.player) == "":
			return "%s: put on a flight rig first" % title.capitalize()
		return "[F] Start the %s" % title

	func interact(actor: Actor) -> void:
		if runs.running == run:
			runs.stop("")
		else:
			runs.begin(run, actor)


## Builds the runs into `p_base`, the hall's start line at `p_start` (z).
func setup(p_base: HomeBase, p_start: float) -> void:
	base = p_base
	start_z = p_start
	name = "FlightRuns"
	base.add_child(self)
	if Profile.persist and FileAccess.file_exists(save_path):
		bests = _read(JSON.parse_string(FileAccess.get_file_as_string(save_path)))
	_build()
	_write()


## Best runs out of a file, whatever is in it.
static func _read(data: Variant) -> Dictionary:
	var out := {}
	if data is Dictionary:
		for key: Variant in data:
			var secs: Variant = data[key]
			if key is String and TITLES.has(key.get_slice(":", 0)) and secs is float and is_finite(secs) and secs > 0.0:
				out[key] = secs
	return out


# --- What it is made of -------------------------------------------------------

func _build() -> void:
	var steel := base._shell("wall")
	for pillar: Vector3 in pillars:
		var top := Vector3(pillar.x, pillar.y, start_z + pillar.z)
		if pillar.y > 0.0:
			base._box(Vector3(pillar_wide, pillar.y, pillar_wide), top - Vector3(0, pillar.y * 0.5, 0), steel).name = "LandingPillar"
		rim(base, top, pillar_wide)
	for at: String in ["tower_a", "tower_b"]:
		rim(base, Vector3(base._tower_x(), base.course_tower.y, base.course_marks()[at]), base.course_tower.x)
	# The panels, side by side right of the way in, their board over them.
	var stand := Node3D.new()
	stand.name = "RunStand"
	stand.position = Vector3(3.6, 0, start_z - 1.0)
	base.add_child(stand)
	var names: Array = TITLES.keys()
	for i in names.size():
		var panel := RunPanel.new()
		panel.name = "RunPanel_%s" % names[i]
		panel.runs = self
		panel.run = names[i]
		# Solid too, like anything you can see.
		panel.collision_layer = Actor.LAYER_WORLD | Actor.LAYER_INTERACT
		panel.position = Vector3((i - 1) * 1.6, 1.2, 0)
		stand.add_child(panel)
		var touch := BoxShape3D.new()
		touch.size = Vector3(1.4, 0.5, 0.14)
		var reachable := CollisionShape3D.new()
		reachable.shape = touch
		panel.add_child(reachable)
		panel.add_child(base._part(Vector3(1.4, 0.5, 0.08), Vector3(0, 0, -0.02), Color(0.1, 0.11, 0.12)))
		var word := base._label(TITLES[names[i]], INK, 0.13)
		word.outline_size = 0
		word.position.z = 0.03
		panel.add_child(word)
		panels[names[i]] = word
	for x: float in [-2.5, 2.5]:
		stand.add_child(base._part(Vector3(0.08, 3.4, 0.08), Vector3(x, 1.7, -0.06), Color(0.3, 0.31, 0.33)))
	_board(stand, Vector3(0, 2.6, 0), Vector2(5.0, 1.6), 0.18)
	# And one on the end wall, where most runs finish.
	var far := Node3D.new()
	far.name = "RunBoard"
	far.position = Vector3(2, 5.0, base._course_z() - base.course_size.z + 0.35)
	base.add_child(far)
	_board(far, Vector3.ZERO, Vector2(12.0, 4.0), 0.48)
	for i in at_once:
		var drone := base._make_target("drone", Vector3.ZERO, i * 2.1, 2.0)
		drone.name = "AirDrone"
		add_child(drone)
		drones.append(drone)
		_hide(drone)
	if not Look.enabled:
		return
	var shape := TorusMesh.new()
	shape.inner_radius = 0.98
	shape.outer_radius = 1.02
	shape.rings = 64
	shape.ring_segments = 6
	var light := ShaderMaterial.new()
	light.shader = HOOP
	shape.material = light
	for i in ahead.size():
		var hoop := MeshInstance3D.new()
		hoop.mesh = shape
		hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hoop.visible = false
		add_child(hoop)
		_hoops.append(hoop)


## A lit edge round a pad's top, `wide` across.
static func rim(base: HomeBase, top: Vector3, wide: float) -> void:
	for side: float in [-1.0, 1.0]:
		var off := side * (wide * 0.5 - 0.08)
		base.add_child(base._part(Vector3(wide, 0.03, 0.1), top + Vector3(0, 0.02, off), Color(0.45, 0.85, 1.0), true))
		base.add_child(base._part(Vector3(0.1, 0.03, wide - 0.3), top + Vector3(off, 0.02, 0), Color(0.45, 0.85, 1.0), true))


func _board(on: Node3D, at: Vector3, size: Vector2, tall: float) -> void:
	on.add_child(base._part(Vector3(size.x, size.y, 0.12), at + Vector3(0, 0, -0.08), Color(0.1, 0.11, 0.12)))
	on.add_child(base._part(Vector3(size.x - 0.2, size.y - 0.2, 0.02), at + Vector3(0, 0, -0.01), Color(0.02, 0.05, 0.07), true))
	var words := base._label("", INK, tall)
	words.name = "RunText"
	words.outline_size = 0
	words.position = at + Vector3(0, 0, 0.02)
	on.add_child(words)
	boards.append(words)


# --- A run --------------------------------------------------------------------

## Sets `run` going for `actor`; its clock starts at the first mark.
func begin(run: String, actor: Actor) -> void:
	var rig := RingCourse.kind_of(actor)
	if not routes.has(rig) or not TITLES.has(run) or base.drills.running != "":
		return
	stop("")
	running = run
	kind = rig
	done = 0
	time = 0.0
	drift = 0.0
	shots = 0
	hits = 0
	_idle = 0.0
	_was = Vector3.INF
	if run == "rings":
		_course = course_of(kind)
	elif run == "targets":
		for i in drones.size():
			_send(drones[i], i)
	_light()
	_write()


## The rings `rig` flies, in the base's own space.
func course_of(rig: String) -> RingCourse:
	# One way, not a lap: the first and last face straight down the hall.
	var rings: Array = (routes[rig] as Array).duplicate()
	for k: int in [0, rings.size() - 1]:
		rings[k] = rings[k] + [Vector3.FORWARD]
	return RingCourse.from_data({"id": rig, "title": TITLES["rings"], "kind": rig, "color": INK, "rings": rings},
			Transform3D(Basis.IDENTITY, Vector3(0, 0, start_z)))


## How many rings, pads or drones the run has.
func total() -> int:
	match running:
		"rings":
			return _course.size()
		"landings":
			return (landings[kind] as Array).size()
		"targets":
			return perches.size()
	return 0


## The top of the `i`th pad of this run, in the base's own space.
func pad(i: int) -> Vector3:
	var which: int = landings[kind][i]
	if which < 2:
		return Vector3(base._tower_x(), base.course_tower.y, base.course_marks()["tower_a" if which == 0 else "tower_b"])
	var pillar: Vector3 = pillars[which - 2]
	return Vector3(pillar.x, pillar.y, start_z + pillar.z)


## Calls the run off, saying `why` on the boards.
func stop(why: String) -> void:
	running = ""
	if why != "":
		last = why
	for drone in drones:
		_hide(drone)
	_light()
	_write()


## True while the player's guns fire in the hall: only for the drones.
func guns_free(at: Vector3) -> bool:
	return running == "targets" and base.in_course(at)


## Called every tick by the base with its player.
func tick(player: Actor, delta: float) -> void:
	if running == "":
		return
	_clock += delta
	for drone in drones:
		if drone.visible:
			drone.place(_clock)
			drone.cool(delta)
	var at := base.to_local(player.global_position)
	var middle := at + Vector3(0, RingCourse.MIDDLE, 0)
	var from := _was
	_was = middle
	_idle += delta
	if done > 0:
		time += delta
	if RingCourse.kind_of(player) != kind:
		stop("Run stopped: the rig changed.")
	elif base.drills.running != "":
		stop("Run stopped for a drill.")
	elif not base.in_course(at) and at.z > start_z:
		stop("Run stopped: you left the hall.")
	elif _idle > patience:
		stop("Run stopped. Start it again when you are ready.")
	elif running == "rings" and from != Vector3.INF:
		var share := _course.crossed(done, from, middle)
		if share >= 0.0:
			# Finer than a tick: only what was left of it once through.
			var rest := (1.0 - share) * delta
			if done == 0:
				time = rest
			elif done == total() - 1:
				time -= rest
			_mark()
	elif running == "landings" and player.is_on_floor():
		var top := pad(done)
		var off := Vector2(at.x - top.x, at.z - top.z)
		var half := (base.course_tower.x if landings[kind][done] < 2 else pillar_wide) * 0.5
		if absf(off.x) <= half and absf(off.y) <= half and absf(at.y - top.y) < 0.4 \
				and Vector2(player.velocity.x, player.velocity.z).length() < settled:
			drift += off.length()
			_mark()


## A shot from the player's gun, fired in the hall and stopped at `to`
## (global). Only one from the air counts.
func shot(player: Actor, to: Vector3) -> void:
	if running != "targets":
		return
	var flying := not player.is_on_floor()
	if flying:
		shots += 1
	for drone in drones:
		if drone.visible and drone.took(to):
			drone.flash()
			base.target_hit.emit()
			if flying:
				hits += 1
				_hide(drone)
				var next := done + at_once
				_mark()
				if running != "" and next < perches.size():
					_send(drone, next)
			return


## One more ring, pad or drone.
func _mark() -> void:
	done += 1
	_idle = 0.0
	if done >= total():
		_finish()
		return
	Sfx.play("ring_start" if done == 1 else "ring_pass", null, -9.0)
	_light()
	_write()


func _finish() -> void:
	var key := "%s:%s" % [running, kind]
	var secs := time
	var how := ""
	match running:
		"landings":
			secs += drift * off_costs
			how = "%.1f m off the middle on average, +%.1f s" % [drift / total(), drift * off_costs]
		"targets":
			how = "%d%% of shots from the air hit" % int(round(100.0 * hits / maxi(shots, 1)))
	var best: bool = secs < float(bests.get(key, INF))
	if best:
		bests[key] = secs
		_save()
	last = "%s: %.2f s%s" % [TITLES[running], secs, "   NEW BEST" if best else ""]
	if how != "":
		last += "\n" + how
	Sfx.play("ring_best" if best else "ring_lap", null, -9.0)
	stop("")


func _save() -> void:
	if not Profile.persist:
		return
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(bests))


func _send(drone: HomeBase.RangeTarget, i: int) -> void:
	drone.home = perches[i] + Vector3(0, 0, start_z)
	drone.place(_clock)
	drone.visible = true
	drone.collision_layer = Actor.LAYER_WORLD


func _hide(drone: HomeBase.RangeTarget) -> void:
	drone.visible = false
	drone.collision_layer = 0


# --- What it shows ------------------------------------------------------------

## Lights the next rings or pads.
func _light() -> void:
	for i in _hoops.size():
		var hoop := _hoops[i]
		var k := done + i
		hoop.visible = running in ["rings", "landings"] and k < total()
		if not hoop.visible:
			continue
		var way := Vector3.UP
		var at := Vector3.ZERO
		var wide := 1.4
		if running == "rings":
			way = _course.ways[k]
			at = _course.centres[k]
			wide = _course.radii[k]
		else:
			at = pad(k) + Vector3(0, 0.1, 0)
		var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		# The torus lies across its own y.
		hoop.transform = Transform3D(Basis(side, way, side.cross(way)).scaled(Vector3.ONE * wide), at)
		hoop.set_instance_shader_parameter("tint", INK)
		hoop.set_instance_shader_parameter("lit", ahead[i])


func _write() -> void:
	for run: String in panels:
		# The one being flown is lit.
		(panels[run] as Label3D).modulate = Color.WHITE if run == running else INK.darkened(0.35 if running != "" else 0.0)
	var text := "FLIGHT PRACTICE\n"
	if running != "":
		text = "%s   %d of %d\n" % [TITLES[running], done, total()]
		text += {"rings": "Fly through the lit ring.", "landings": "Land on the lit pad, as near its middle as you can.",
				"targets": "Draw a gun. Only shots from the air count."}[running]
		if done == 0:
			text += "\nThe clock starts at the first."
	else:
		text += last if last != "" else "Pick a run, on any flight rig. Nothing here is lost."
		var mine: Array[String] = []
		var rig := RingCourse.kind_of(base.player)
		for run: String in TITLES:
			if bests.has("%s:%s" % [run, rig]):
				mine.append("%s %.1f s" % [str(TITLES[run]).to_lower(), bests["%s:%s" % [run, rig]]])
		if not mine.is_empty():
			text += "\nBest: " + "   ".join(mine)
	for board in boards:
		board.text = text
