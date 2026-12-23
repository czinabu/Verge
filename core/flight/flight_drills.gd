class_name FlightDrills
extends Node3D
## The flight drills in the base's flight hall (DESIGN.md "Flight drills"):
## one short run for each rig's signature move, with a ghost to chase. The
## lift by the start carries you up to the worn rig's height, the clock
## starts as you leave its edge and stops at the drill's finish, and a run
## counts when the move was hit cleanly on the way.
##
## A piece of the base like its flight course: `HomeBase._build_course` makes
## one, `HomeBase` ticks it and says who flies. It reads the actor and its
## rig's own signals and changes neither (the lift only carries whoever
## stands on it). Practice pays nothing: no mastery, no scrip. Best runs are
## the player's own, on their own disk (`save_path`).
##
## The ghost is the coach's run (`COACH`, recorded with
## `tests/flight_drill_record.tscn` on a Mk1) until yours beats it, and then
## your own best. It is one faint body, one draw, and only while you fly:
## Caleb found the first flight cues far too distracting, so keep it quiet.

const COACH := "res://core/flight/drill_coach.json"
## Each drill, by the rig's signature move:
##   high    how high the lift takes you (m)
##   signal  the rig's own word that the move was hit
const DRILLS := {
	"burn": {"title": "LATE BURN", "high": 24.0, "signal": "late_burn_fired"},
	"kick": {"title": "SLOPE KICK", "high": 9.0, "signal": "slope_kick_fired"},
	"pull": {"title": "CLEAN PULL-OUT", "high": 30.0, "signal": "clean_pull_fired"},
}
const INK := Color(0.6, 0.95, 1.0)
const FLASH := Color(1.0, 0.72, 0.22)

## Where best runs are kept (only while `Profile.persist`).
static var save_path := "user://flight_drills.json"

## The lane along the hall's left wall, local to the base's middle: its
## middle (x) and width, and from the start line the slope's deck, downhill
## and rise as [length, height at its end].
var lane_x := -10.7
var lane_wide := 6.0
var slope := [[8.0, 9.0], [30.0, 1.5], [6.0, 0.4], [6.0, 0.4], [9.0, 1.7]]
## The finish, this far past the start line.
var reach := 78.0
## The lift's plate, how fast it goes (m/s at its middle) and how long it
## waits empty before it comes down.
var plate := Vector3(4.4, 0.2, 3.2)
var lift_speed := 9.0
var lift_wait := 2.0
## A run is called off after this many seconds.
var longest := 20.0
## How long the ghost flares when its move is hit (s), how bright it is and
## how bright it flares.
var flare_time := 0.35
var ghost_strength := 0.5
var flare_strength := 1.4

var base: HomeBase
## The start line's z, local to the base.
var start_z := 0.0
## The drill being flown, or "".
var running := ""
var time := 0.0
var hit_at := -1.0
## The last run's result: {"kind", "clean", "secs", "best", "beat"}.
var last := {}
## Best clean runs: kind -> `FlightTape`.
var bests := {}
var lift: AnimatableBody3D
var boards: Array[Label3D] = []

var _coach := {}
var _want := 0.0
var _empty := 0.0
var _aboard := ""
var _tape: FlightTape
var _rig: FlightRig
var _skeleton: Skeleton3D
var _pose := []
var _ghost: FlightTape
var _ghost_body: Skeleton3D
var _ghost_size := Vector3.ONE
var _ghost_mat: ShaderMaterial
var _shown := ""


## The lift's panel: rides you up, or down again from the top.
class LiftPanel:
	extends Interactable

	var drills: FlightDrills

	func get_prompt() -> String:
		if drills.is_up():
			return "[F] Ride down"
		var kind := drills.kind_of(drills.base.player)
		if kind == "":
			return "Flight drills: put on a flight rig first"
		return "[F] Ride up: %s drill" % str(DRILLS[kind]["title"]).to_lower()

	func interact(actor: Actor) -> void:
		drills.call_lift(actor)


## Builds the lane into `p_base`, its start line at `p_start` (z).
func setup(p_base: HomeBase, p_start: float) -> void:
	base = p_base
	start_z = p_start
	name = "FlightDrills"
	base.add_child(self)
	_coach = _read((load(COACH) as JSON).data if ResourceLoader.exists(COACH) else {})
	if Profile.persist and FileAccess.file_exists(save_path):
		bests = _read(JSON.parse_string(FileAccess.get_file_as_string(save_path)))
	_build()
	_write()


static func _read(data: Variant) -> Dictionary:
	var out := {}
	if data is Dictionary:
		for kind: String in DRILLS:
			var tape := FlightTape.from_data(data.get(kind))
			if tape != null:
				out[kind] = tape
	return out


# --- What it is made of -------------------------------------------------------

func _build() -> void:
	var steel := base._shell("wall")
	var accent := Color(0.45, 0.85, 1.0)
	# The slope: slabs on posts, open under them like the course's ramp.
	var z := start_z
	var y := float(DRILLS["kick"]["high"])
	for piece: Array in slope:
		var from := Vector3(lane_x, y, z)
		z -= float(piece[0])
		y = float(piece[1])
		var to := Vector3(lane_x, y, z)
		var tilt := atan2(to.y - from.y, float(piece[0]))
		var normal := Vector3(0, cos(tilt), sin(tilt))
		var slab := base._box(Vector3(lane_wide, 0.4, from.distance_to(to) + 0.1), (from + to) * 0.5 - normal * 0.2, steel)
		slab.name = "DrillSlope"
		slab.rotation.x = tilt
		for side: float in [-1.0, 1.0]:
			var edge := _strip(Vector3(0.08, 0.03, from.distance_to(to)), (from + to) * 0.5 + normal * 0.02, accent)
			edge.position.x += side * (lane_wide * 0.5 - 0.1)
			edge.rotation.x = tilt
	for post: float in [7.0, 20.0]:
		var top := 8.6 if post < 8.0 else 5.6
		for side: float in [-1.0, 1.0]:
			base._box(Vector3(0.35, top, 0.35), Vector3(lane_x + side * (lane_wide * 0.5 - 0.4), top * 0.5, start_z - post), steel)
	_strip(Vector3(lane_wide, 0.03, 0.2), Vector3(lane_x, 0.03, start_z - reach), accent)
	# The lift's rails up the near wall, behind the plate.
	var high := 0.0
	for kind: String in DRILLS:
		high = maxf(high, DRILLS[kind]["high"])
	var middle := start_z + plate.z * 0.5 + 0.05
	for side: float in [-1.0, 1.0]:
		base.add_child(base._part(Vector3(0.12, high + 1.2, 0.12), Vector3(lane_x + side * (plate.x * 0.5 + 0.12), (high + 1.2) * 0.5, middle + plate.z * 0.5 - 0.2),
				Color(0.3, 0.31, 0.33)))
	lift = AnimatableBody3D.new()
	lift.name = "DrillLift"
	lift.collision_layer = Actor.LAYER_WORLD
	lift.collision_mask = 0
	lift.sync_to_physics = false
	lift.position = Vector3(lane_x, plate.y * 0.5, middle)
	var shape := BoxShape3D.new()
	shape.size = plate
	var col := CollisionShape3D.new()
	col.shape = shape
	lift.add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = plate
	box.material = steel
	mesh.mesh = box
	lift.add_child(mesh)
	lift.add_child(base._part(Vector3(plate.x, 0.02, 0.1), Vector3(0, plate.y * 0.5 + 0.01, -plate.z * 0.5 + 0.08), accent, true))
	add_child(lift)
	# Its panel, at the front corner by the wall, turned to whoever stands on it.
	var panel := LiftPanel.new()
	panel.name = "DrillPanel"
	panel.drills = self
	# Solid too, like anything you can see.
	panel.collision_layer = Actor.LAYER_WORLD | Actor.LAYER_INTERACT
	panel.position = Vector3(-plate.x * 0.5 + 0.75, plate.y * 0.5 + 1.3, -plate.z * 0.5 + 0.35)
	panel.rotation = Vector3(-0.25, 0.45, 0)
	lift.add_child(panel)
	var touch := BoxShape3D.new()
	touch.size = Vector3(1.3, 0.9, 0.15)
	var reachable := CollisionShape3D.new()
	reachable.shape = touch
	panel.add_child(reachable)
	panel.add_child(base._part(Vector3(1.3, 0.86, 0.06), Vector3(0, 0, -0.04), Color(0.1, 0.11, 0.12)))
	panel.add_child(base._part(Vector3(1.22, 0.78, 0.01), Vector3.ZERO, Color(0.02, 0.05, 0.07), true))
	panel.add_child(base._part(Vector3(0.08, 1.0, 0.08), Vector3(0, -0.85, -0.05), Color(0.3, 0.31, 0.33)))
	_board(panel, Vector3(0, 0, 0.012), 0.072)
	# And one on the end wall, to read as you pull up.
	var far := Node3D.new()
	far.name = "DrillBoard"
	far.position = Vector3(lane_x + 1.5, 3.2, start_z - (base.course_size.z - 4.0) + 0.2)
	base.add_child(far)
	far.add_child(base._part(Vector3(6.4, 3.4, 0.12), Vector3(0, 0, -0.08), Color(0.1, 0.11, 0.12)))
	far.add_child(base._part(Vector3(6.2, 3.2, 0.02), Vector3(0, 0, -0.01), Color(0.02, 0.05, 0.07), true))
	_board(far, Vector3(0, 0, 0.02), 0.27)
	var title := base._label("FLIGHT DRILLS", accent, 0.4)
	title.position = Vector3(-base.course_size.x * 0.5 + 0.06, 3.0, middle)
	title.rotation.y = PI / 2.0
	base.add_child(title)


func _strip(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var strip := base._part(size, at, color, true)
	base.add_child(strip)
	return strip


func _board(on: Node3D, at: Vector3, tall: float) -> void:
	var words := base._label("", INK, tall)
	words.name = "DrillText"
	words.outline_size = 0
	words.position = at
	on.add_child(words)
	boards.append(words)


# --- The lift -----------------------------------------------------------------

## The drill for what `actor` wears, or "" with no rig that has one.
func kind_of(actor: Actor) -> String:
	if actor == null or not is_instance_valid(actor) or actor.flight == null or not actor.flight.enabled:
		return ""
	var rig := actor.flight
	if rig.late_burn_rise > 0.0:
		return "burn"
	if rig.slope_speed > 0.0:
		return "kick"
	return "pull" if rig.stoop_fall > 0.0 else ""


func is_up() -> bool:
	return _want > 0.0


## The lift's plate over the floor (m).
func height() -> float:
	return lift.position.y - plate.y * 0.5


## Up to the worn rig's height, or down again if it is up.
func call_lift(actor: Actor) -> void:
	var kind := kind_of(actor)
	if running != "" or (kind == "" and not is_up()):
		return
	_want = 0.0 if is_up() else float(DRILLS[kind]["high"]) - plate.y
	_empty = 0.0


func _on_lift(at: Vector3) -> bool:
	var off := at - lift.position
	return absf(off.x) < plate.x * 0.5 + 0.3 and absf(off.z) < plate.z * 0.5 + 0.05 and off.y > -0.5 and off.y < 3.0


func _tick_lift(at: Vector3, delta: float) -> void:
	if _on_lift(at):
		_empty = 0.0
	elif is_up():
		# Left empty it comes home.
		_empty += delta
		if _empty > lift_wait:
			_want = 0.0
	var now := height()
	if is_equal_approx(now, _want):
		return
	# Never down onto someone.
	var under := at - lift.position
	if _want < now and under.y < 0.0 and absf(under.x) < plate.x * 0.5 + 0.5 and absf(under.z) < plate.z * 0.5 + 0.5:
		return
	# Slowing into its stops, so nobody is thrown off the top.
	var left := absf(_want - now)
	var speed := minf(lift_speed, 0.4 + left * 3.0)
	lift.position.y = move_toward(now, _want, speed * delta) + plate.y * 0.5


# --- A run --------------------------------------------------------------------

## Called every tick by the base with its player.
func tick(player: Actor, delta: float) -> void:
	var at := base.to_local(player.global_position)
	_tick_lift(at, delta)
	var kind := kind_of(player)
	if running == "":
		if _shown != kind:
			_write(kind)
		# Off the front edge of a lift that is up: go.
		if _aboard != "" and _aboard == kind and at.z < start_z and at.z > start_z - 4.0:
			_begin(player, kind, at)
		elif _aboard != "" and not _on_lift(at):
			_aboard = ""
		if is_up() and is_equal_approx(height(), _want) and _on_lift(at):
			_aboard = kind
		return
	time += delta
	_tape.record(time, at, player.cmd.yaw, _pose)
	if kind != running or time > longest or at.z > start_z + 0.5 or not base.in_course(at):
		_stop({})
	elif at.z < start_z - reach:
		_finish()


func _begin(player: Actor, kind: String, at: Vector3) -> void:
	_aboard = ""
	running = kind
	time = 0.0
	hit_at = -1.0
	_tape = FlightTape.new()
	_rig = player.flight
	_rig.connect(DRILLS[kind]["signal"], _on_hit)
	_watch(player)
	_tape.record(0.0, at, player.cmd.yaw, _pose)
	_ghost = chased(kind)
	_make_ghost(player)
	_write(kind)


func _on_hit() -> void:
	if running != "" and hit_at < 0.0:
		hit_at = time


## The run to chase: your own best once it beats the coach's.
func chased(kind: String) -> FlightTape:
	var coach: FlightTape = _coach.get(kind)
	var mine: FlightTape = bests.get(kind)
	if mine != null and (coach == null or mine.seconds() < coach.seconds()):
		return mine
	return coach


func _finish() -> void:
	var kind := running
	var result := {"kind": kind, "clean": hit_at >= 0.0, "secs": time, "best": false}
	var target := chased(kind)
	result["gap"] = time - target.seconds() if target != null else 0.0
	if result["clean"]:
		var was: FlightTape = bests.get(kind)
		if was == null or time < was.seconds():
			result["best"] = true
			_tape.path.lap_time = time
			_tape.hit_at = hit_at
			bests[kind] = _tape
			_save()
	_stop(result)


func _stop(result: Dictionary) -> void:
	var kind := running
	running = ""
	last = result
	if is_instance_valid(_rig) and _rig.is_connected(DRILLS[kind]["signal"], _on_hit):
		_rig.disconnect(DRILLS[kind]["signal"], _on_hit)
	_rig = null
	_unwatch()
	_clear_ghost()
	_write(kind)


func _save() -> void:
	if not Profile.persist:
		return
	var out := {}
	for kind: String in bests:
		out[kind] = (bests[kind] as FlightTape).to_data()
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(out))


# --- The words ----------------------------------------------------------------

static func _key(action: String) -> String:
	return Hud.PhoneScript.key_name(action)


## How each move is flown, in the player's own keys.
static func how(kind: String) -> String:
	match kind:
		"burn":
			return "%s + %s dives,\n%s just above the floor" % [_key("sprint"), _key("crouch"), _key("jump")]
		"kick":
			return "Jump, hold %s down the slope,\n%s as it turns up" % [_key("sprint"), _key("jump")]
		"pull":
			return "Jump, hold %s + %s to dive,\nlet go of %s, then %s" % [_key("jump"), _key("move_forward"), _key("move_forward"), _key("move_back")]
	return ""


func _write(kind := "") -> void:
	_shown = kind
	var text := "FLIGHT DRILLS\nPut on a flight rig"
	if kind != "":
		text = "%s\n%s\n" % [DRILLS[kind]["title"], how(kind)]
		var target := chased(kind)
		if running != "":
			text += "Go"
		elif last.get("kind", "") == kind:
			text += ("%.2f s, clean" if last["clean"] else "%.2f s, move missed") % last["secs"]
			text += "   NEW BEST" if last["best"] else "   %+.2f s" % last["gap"]
		var mine: FlightTape = bests.get(kind)
		if target != null and running == "":
			text += "\nGhost: %s %.2f s" % ["your best" if target == mine else "coach", target.seconds()]
	for board in boards:
		board.text = text


# --- The ghost (view only) ----------------------------------------------------

func _watch(player: Actor) -> void:
	_pose = []
	var skin := player.get_node_or_null("Skin")
	_skeleton = skin.find_child("Skeleton3D", true, false) as Skeleton3D if skin != null else null
	if _skeleton != null:
		_skeleton.skeleton_updated.connect(_note_pose)
		_note_pose()


func _note_pose() -> void:
	var player := base.player
	if is_instance_valid(player) and is_instance_valid(_skeleton):
		_pose = FlightTape.pose_of(_skeleton, player.global_position, player.cmd.yaw)


func _unwatch() -> void:
	if is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_note_pose):
		_skeleton.skeleton_updated.disconnect(_note_pose)
	_skeleton = null
	_pose = []


## The body you wear, on a skeleton of its own: one mesh, one draw.
func _make_ghost(player: Actor) -> void:
	_clear_ghost()
	if _ghost == null or not Look.enabled or _skeleton == null:
		return
	var source := player.get_node("Skin").call("shadow_copy") as MeshInstance3D
	if source == null:
		return
	_ghost_body = Skeleton3D.new()
	_ghost_body.name = "DrillGhost"
	for i in _skeleton.get_bone_count():
		_ghost_body.add_bone(_skeleton.get_bone_name(i))
	for i in _skeleton.get_bone_count():
		_ghost_body.set_bone_parent(i, _skeleton.get_bone_parent(i))
		_ghost_body.set_bone_rest(i, _skeleton.get_bone_rest(i))
	_ghost_body.reset_bone_poses()
	_ghost_size = _skeleton.global_basis.get_scale()
	var body := MeshInstance3D.new()
	body.mesh = source.mesh
	body.skin = source.skin
	body.transform = source.transform
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_mat = ShaderMaterial.new()
	_ghost_mat.shader = load("res://assets/shaders/flight_ghost.gdshader")
	_ghost_mat.set_shader_parameter("tint", INK)
	body.material_override = _ghost_mat
	_ghost_body.add_child(body)
	add_child(_ghost_body)
	body.skeleton = body.get_path_to(_ghost_body)
	_ghost.pose(_ghost_body, 0.0, _ghost_size)


func _clear_ghost() -> void:
	if is_instance_valid(_ghost_body):
		_ghost_body.queue_free()
	_ghost_body = null
	_ghost_mat = null


func _process(_delta: float) -> void:
	if not is_instance_valid(_ghost_body):
		return
	# Between ticks too, so it moves as smoothly as you do.
	var now := time + Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	_ghost_body.visible = now <= _ghost.seconds()
	_ghost.pose(_ghost_body, now, _ghost_size)
	var since := now - _ghost.hit_at
	var flare := 1.0 - since / flare_time if _ghost.hit_at >= 0.0 and since >= 0.0 and since < flare_time else 0.0
	_ghost_mat.set_shader_parameter("tint", INK.lerp(FLASH, flare))
	_ghost_mat.set_shader_parameter("strength", lerpf(ghost_strength, flare_strength, flare))
