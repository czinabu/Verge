class_name ViewBudget
extends RefCounted

## One shared budget for the view's own upkeep: the work that keeps what you
## see up to date but need not run every frame (the visor's scan of who is
## around, the watch card's slots while the watch is down, a far vehicle's
## lean and wheels, race control's boards). View only: nothing here ever
## changes the simulation, so a job that runs a few frames late shows
## something a few frames old and nothing else.
##
## A system keeps one `Job` per piece of work and asks it, in its own
## `_process`, whether to run this frame:
##
##     if _job.ready(ViewBudget.step_at(self, VEHICLE_STEPS), delta):
##         _pose(_job.elapsed)
##         _job.done()
##
## `ready(step)` says yes when the job has waited `step` frames and the
## frame's shared cap (`frame_cap_ms`, measured, not counted) still has room
## for what the job usually costs. A job due over the cap waits for the next
## frame, but never past twice its step, so nothing is left standing. A job
## asked with step 1 (close by, or something you are looking at) runs every
## frame and is never held back; its time still counts toward the cap, so
## the far work gives way to it. `elapsed` is the time since the job last
## ran (the frames' own `delta`s added up, so a fixed-step bench stays the
## same run to run), for anything stepped by time. `done()` closes the job's run and adds
## its time to the frame's and to its name's totals (`stats`).
##
## How many frames apart a thing in the world is shown comes from how far it
## is from the camera, scaled by the camera's zoom so a scope brings detail
## back, and whether the camera frames it (`step_at`): the same distance
## tiers the bodies use (`ActorSkin.detail_ranges`). With no camera (a
## headless server, most tests) everything is every frame.

## The distances (metres, at `FOV`) that split the tiers: closer than the
## first is tier 0, past the last is the last tier.
const RANGES: Array[float] = [30.0, 60.0, 120.0, 200.0]
## The field of view the ranges are for. A narrower view counts as closer.
const FOV := 80.0

## Milliseconds a frame all jobs together may take before a due job that is
## not every frame waits for the next one. Jobs run every frame count toward
## it but are never held back.
static var frame_cap_ms := 1.0
## Off, every job runs every frame (for before-and-after comparisons and
## tests that want the old behaviour).
static var enabled := true

static var _frame := -1
static var _spent_usec := 0
## name -> [runs, times held back by the cap, microseconds spent]
static var _stats := {}


## One piece of the view's upkeep. Keep it on the node that owns the work.
class Job:
	extends RefCounted
	## The name its time is counted under (`ViewBudget.stats`).
	var name := ""
	## Seconds since the job last ran, as of the `ready` that said yes.
	var elapsed := 0.0
	## Frames waited since it last ran.
	var waited := 0
	## What one run usually costs (microseconds, smoothed).
	var cost_usec := 0.0
	var _pending := 0.0
	var _ran := false
	var _started := 0
	var _running := false
	var _phased := false

	func _init(p_name: String) -> void:
		name = p_name

	## Whether to run this frame, for work wanted every `step` frames.
	## Counts the frame as waited when it says no.
	## `delta` is this frame's, added up into `elapsed`.
	func ready(step: int, delta := 0.0) -> bool:
		_pending += delta
		waited += 1
		if ViewBudget.enabled and step > 1 and _ran:
			if not _phased:
				# Jobs made together would all fall due together: the
				# first time one runs less than every frame it is put off
				# by a share of its step of its own, spreading them out.
				_phased = true
				waited -= int(get_instance_id() % step)
			if waited < step:
				return false
			if waited < step * 2 and not ViewBudget._room_for(cost_usec):
				ViewBudget._count(name, 1, 0, 0)
				return false
		elapsed = _pending
		_pending = 0.0
		waited = 0
		_ran = true
		_running = true
		_started = Time.get_ticks_usec()
		return true

	## Ends a run `ready` started; its time joins the frame's.
	func done() -> void:
		if not _running:
			return
		_running = false
		var took := Time.get_ticks_usec() - _started
		cost_usec = float(took) if cost_usec <= 0.0 else lerpf(cost_usec, float(took), 0.2)
		ViewBudget._spend(took)
		ViewBudget._count(name, 0, 1, took)

	## Runs at the next `ready`, whatever its step (something it shows has
	## just changed, or it has just come into frame).
	func poke() -> void:
		waited = 1 << 20


## A job counted under `name`.
static func job(p_name: String) -> Job:
	return Job.new(p_name)


## How many frames apart `node` is shown, from `steps` (one per tier,
## `RANGES` plus one past the last) and `offscreen` (frames apart while the
## camera does not frame it past the first range; 0 uses the last tier).
## `radius` is how far round its origin it reaches, for the framing.
## Every frame with no 3D camera, or a node outside the tree.
static func step_at(node: Node3D, steps: Array[int], offscreen := 0, radius := 2.0) -> int:
	if node == null or not node.is_inside_tree() or steps.is_empty():
		return 1
	var camera := node.get_viewport().get_camera_3d()
	if camera == null or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return 1
	var at := node.global_position
	var seen := seen_distance(camera, at)
	var tier := tier_of(seen)
	if tier > 0 and not framed(camera, at, radius):
		return offscreen if offscreen > 0 else steps[-1]
	return steps[mini(tier, steps.size() - 1)]


## How far `at` is from `camera`, scaled to the field of view the ranges
## are for: zoomed in, things count as closer.
static func seen_distance(camera: Camera3D, at: Vector3) -> float:
	return camera.global_position.distance_to(at) \
			* tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(FOV) * 0.5)


## Which distance tier `seen` metres falls in: 0 closest.
static func tier_of(seen: float) -> int:
	for i in RANGES.size():
		if seen < RANGES[i]:
			return i
	return RANGES.size()


## Whether a ball of `radius` round `at` is inside `camera`'s view.
static func framed(camera: Camera3D, at: Vector3, radius: float) -> bool:
	for plane: Plane in camera.get_frustum():
		if plane.distance_to(at) > radius:
			return false
	return true


## What each job's name has cost and how often it ran, since the last
## `reset_stats`: name -> {"runs", "held", "ms"}.
static func stats() -> Dictionary:
	var out := {}
	for key: String in _stats:
		var row: Array = _stats[key]
		out[key] = {"runs": row[0], "held": row[1], "ms": row[2] / 1000.0}
	return out


static func reset_stats() -> void:
	_stats.clear()


## Milliseconds the jobs have taken so far this frame.
static func spent_ms() -> float:
	_roll()
	return _spent_usec / 1000.0


static func _roll() -> void:
	var frame := Engine.get_process_frames()
	if frame != _frame:
		_frame = frame
		_spent_usec = 0


static func _room_for(cost_usec: float) -> bool:
	_roll()
	return _spent_usec + cost_usec <= frame_cap_ms * 1000.0


static func _spend(usec: int) -> void:
	_roll()
	_spent_usec += usec


static func _count(p_name: String, held: int, runs: int, usec: int) -> void:
	var row: Array = _stats.get(p_name, [0, 0, 0])
	row[0] += runs
	row[1] += held
	row[2] += usec
	_stats[p_name] = row
