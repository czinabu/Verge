class_name FlightPath
extends RefCounted
## Where a flying body's momentum takes it over the next moment, and which of
## its rig's timing windows lies on the way (DESIGN.md "Techniques"): what the
## flight ribbon draws and its rising tone plays (`FlightRibbon`).
##
## View only, for the player's own body: it reads the actor, casts at most a
## dozen rays an update, and never changes a thing. It never decides
## a window either: each one's own rule stays in `Actor` (`late_burn_open`,
## `slope_kick_left`, `pull_open`, `wingover_open`, `wall_chain_open`); this
## only says about when it will hold.

## How far ahead it looks (s), and in how many steps.
const AHEAD := 1.2
const SAMPLES := 16

## How fast the read turn and climb follow the body's own (a second), and
## how soon each is taken to ease off ahead (s).
var follow := 12.0
var turn_eases := 0.8
var climb_eases := 0.5
## The most it is taken to turn (rad/s) and pull (m/s²).
var turn_most := 3.0
var climb_most := 40.0

## The body's origin (its feet) along the way, the first one now, `AHEAD` /
## `SAMPLES` s apart; cut short where it meets the ground.
var points := PackedVector3Array()
## The fall at each point (m/s, up positive).
var climbs := PackedFloat32Array()
## Where the way meets the ground (INF: it does not), and its normal.
var landing := Vector3.INF
var landing_normal := Vector3.UP
## Seconds until then.
var lands := INF
## The next window: "burn", "kick", "pull", "turn", "wall" or "" for none, and
## the seconds from now until it opens and closes.
var kind := ""
var opens := INF
var closes := INF

var _turn := 0.0
var _climb := 0.0
var _was := Vector3.INF
var _tick := -1


## Seconds a step of the way takes.
static func step() -> float:
	return AHEAD / SAMPLES


## True while the window is open now.
func is_open() -> bool:
	return kind != "" and opens <= 0.0


## How near the window is, 0 (none within `AHEAD`) to 1 (open).
func nearness() -> float:
	return clampf(1.0 - opens / AHEAD, 0.0, 1.0) if kind != "" else 0.0


func forget() -> void:
	_was = Vector3.INF
	_turn = 0.0
	_climb = 0.0
	_nothing()


func _nothing() -> void:
	points.clear()
	climbs.clear()
	landing = Vector3.INF
	lands = INF
	kind = ""
	opens = INF
	closes = INF


## Reads `p` and works out its way ahead. Call it every frame.
func read(p: Actor) -> void:
	_nothing()
	_feel(p)
	_fly(p)
	_find_window(p)


## The turn and the climb's pull, off the body's last ticks.
func _feel(p: Actor) -> void:
	var tick := Engine.get_physics_frames()
	if tick == _tick and _was != Vector3.INF:
		return
	var span := (tick - _tick) / float(Engine.physics_ticks_per_second)
	_tick = tick
	var now := p.velocity
	if _was == Vector3.INF or span > 0.25 or now.distance_to(_was) > 12.0:
		# The first look, or a kick or burn: nothing to read a turn off.
		_was = now
		_turn = 0.0
		_climb = 0.0
		return
	var a := Vector2(_was.x, _was.z)
	var b := Vector2(now.x, now.z)
	var turn := a.angle_to(b) / span if a.length() > 3.0 and b.length() > 3.0 else 0.0
	var blend := 1.0 - exp(-follow * span)
	_turn = lerpf(_turn, clampf(turn, -turn_most, turn_most), blend)
	_climb = lerpf(_climb, clampf((now.y - _was.y) / span, -climb_most, climb_most), blend)
	_was = now


func _fly(p: Actor) -> void:
	var f := p.flight
	var falling := not (f.is_gliding or f.is_hovering or f.is_thrusting or f.is_boosting or f.is_skating or f.is_skimming)
	var least := -INF
	if f.is_boosting and f.dive_sink > 0.0:
		least = -f.dive_sink
	elif f.is_gliding and f.stoop_fall > 0.0:
		least = -f.stoop_fall
	least = minf(least, p.velocity.y)
	var dt := step()
	var at := p.global_position
	var going := p.velocity
	points.append(at)
	climbs.append(going.y)
	var from := at
	for i in SAMPLES:
		var t := (i + 0.5) * dt
		var flat := Vector2(going.x, going.z).rotated(_turn * exp(-t / turn_eases) * dt)
		var pull := -p.gravity if falling else _climb * exp(-t / climb_eases)
		var y := maxf(going.y + pull * dt, least)
		going = Vector3(flat.x, y, flat.y)
		at += going * dt
		points.append(at)
		climbs.append(y)
		if f.is_skating or i % 4 != 3:
			continue
		var hit := _ray(p, from + Vector3.UP * 0.1, at)
		if not hit.is_empty():
			_land(hit, i + 1)
			return
		from = at
	if f.is_skating:
		_hug(p)


func _ray(p: Actor, from: Vector3, to: Vector3) -> Dictionary:
	return p.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, to, Actor.LAYER_WORLD))


## Cuts the way short where it meets `hit`, somewhere in the last four steps
## before point `last`.
func _land(hit: Dictionary, last: int) -> void:
	var there: Vector3 = hit["position"]
	var cut := last
	for i in range(maxi(last - 3, 1), last + 1):
		if points[i].distance_to(points[i - 1]) >= points[i - 1].distance_to(there):
			cut = i
			break
	var span := points[cut].distance_to(points[cut - 1])
	lands = (cut - 1 + clampf(points[cut - 1].distance_to(there) / maxf(span, 0.001), 0.0, 1.0)) * step()
	landing = there
	landing_normal = hit["normal"]
	points.resize(cut + 1)
	climbs.resize(cut + 1)
	points[cut] = there


## A skate rides the ground: every other point is set its height over what
## is under it, the ones between halfway.
func _hug(p: Actor) -> void:
	var over := 0.0
	for i in range(0, points.size(), 2):
		var under := Vector3(points[i].x, points[maxi(i - 2, 0)].y, points[i].z)
		var hit := _ray(p, under + Vector3.UP * 3.0, under + Vector3.DOWN * 8.0)
		if i == 0:
			over = p.global_position.y - (hit["position"] as Vector3).y if not hit.is_empty() else p.flight.skate_height
			continue
		# A skate is a little off its height where the ground bends: it is
		# back at it within a few steps.
		points[i].y = (hit["position"] as Vector3).y + lerpf(over, p.flight.skate_height, minf(i / 4.0, 1.0)) \
				if not hit.is_empty() else under.y
		points[i - 1].y = (points[i - 2].y + points[i].y) * 0.5


func _find_window(p: Actor) -> void:
	var f := p.flight
	if not f.working() or f.overheated:
		return
	if f.late_burn_rise > 0.0 and lands < INF:
		_find_burn(p)
	elif f.is_skating and f.slope_speed > 0.0:
		_find_kick(p)
	elif f.is_gliding:
		var pull := p.pull_window()
		if pull.y > 0.0:
			_mark("pull", pull.x, pull.y)
		else:
			_find_turn(p)
	elif p.wall_chain_open():
		_mark("wall", 0.0, 0.2)


func _mark(what: String, from: float, to: float) -> void:
	kind = what
	opens = maxf(from, 0.0)
	closes = maxf(to, opens)


## The late burn: from where the fall is that fast and that near the ground.
func _find_burn(p: Actor) -> void:
	if p.late_burn_open():
		_mark("burn", 0.0, lands)
		return
	for i in range(1, points.size()):
		var fall := -climbs[i]
		if fall >= p.flight.late_burn_min_fall and points[i].y - landing.y <= fall * p.flight.late_burn_window:
			# Between this step and the last: where the height left is the window's.
			var was := points[i - 1].y - landing.y + climbs[i - 1] * p.flight.late_burn_window
			var now := points[i].y - landing.y - fall * p.flight.late_burn_window
			var share := clampf(was / maxf(was - now, 0.001), 0.0, 1.0)
			_mark("burn", (i - 1 + share) * step(), lands)
			return


## The slope kick: from where the downhill under the skate ends.
func _find_kick(p: Actor) -> void:
	if p.slope_kick_left > 0.0:
		_mark("kick", 0.0, p.slope_kick_left)
		return
	if not p.is_downhill() or Vector2(p.velocity.x, p.velocity.z).length() <= p.flight.skate_speed:
		return
	for i in range(2, points.size(), 2):
		var along := Vector2(points[i].x - points[i - 2].x, points[i].z - points[i - 2].z).length()
		if along > 0.1 and (points[i].y - points[i - 2].y) / along > -p.flight.slope_least * 0.5:
			_mark("kick", (i - 1) * step(), (i - 1) * step() + p.flight.slope_kick_window)
			return


## The wingover: from where a pulled-up climb tops out.
func _find_turn(p: Actor) -> void:
	if p.wingover_open():
		_mark("turn", 0.0, p.wingover_left_open())
		return
	if not p.wingover_due():
		return
	for i in range(1, climbs.size()):
		if climbs[i] <= p.climb_top:
			_mark("turn", i * step(), i * step() + p.flight.wingover_top)
			return
