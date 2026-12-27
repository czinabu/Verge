class_name ShipFlight
extends RefCounted
## How a ship flies in space (DESIGN.md section 16, docs/systems/ships.md):
## Kiru Gate's open-space flight (once Neon Trench; `js/openflight.js` and
## `js/update/flight.js` at f908446), ported number for number.
## One per ship (`Vehicle.space_flight`).
##
## Assisted, the ship goes where it points: the path swings round to the nose
## and brings most of its speed, a hard turn costs speed and easing the stick
## gives it back, and with the throttle let go the ship keeps a fighting
## speed, or that of a target ahead, and stops short of what is in its way.
## The brake stops it and holds it stopped. Newtonian flight has none of that.
##
## It reads only an `ActorCommand` and steps by the tick's `delta`, with no
## node, clock or randomness of its own, so a server and a predicting client
## given the same commands fly the same line.
##
## The stick: the nose turns toward `ActorCommand.aim_dir`, faster the further
## the aim is off it, up to the full rate at `stick_angle`. Holding the aim
## off the nose keeps it turning, all the way over in a loop, and a bot only
## aims where it wants to go.
##
## The keys, on the command as it stands (each is spent here, so the pilot's
## own body never answers them as well):
##   move.y throttle, move.x strafe, jump and descend up and down, sprint
##   boost, `weapon_ability_pressed` roll left and `free_look` roll right,
##   `rig_special_pressed` the brake, `dash` the drift, `visor_pressed`
##   cruise control and `kick_pressed` assisted or Newtonian flight. The roll
##   left, the brake and the drift are held keys sent as a press every tick
##   (`ShipView`).

## What is round the ship, looked up by whoever flies it (`Vehicle`), since
## the flight itself knows no world.
class Around:
	## Whether there is a target ahead to keep up with, how fast it is getting
	## away and its own speed (m/s), how far off it is, and the cosine it is
	## off the nose.
	var target := false
	var away := 0.0
	var pace := 0.0
	var distance := 0.0
	var facing := 1.0
	## It never shoots back: the ship may close right in and stop.
	var practice := false
	## A live enemy is about somewhere, ahead or not.
	var enemies := false
	## Metres of clear path before the ship hits something.
	var room := INF


# Tuning. A ship item's `ship` stats override these.
## Top speed (m/s), and how many times that (and the thrust) on boost.
var top_speed := 190.0
var boost_mult := 1.8
## How hard assisted flight swings the velocity toward the nose, and how
## hard Newtonian flight pushes (m/s²).
var assist_accel := 115.0
var thrust_accel := 80.0
## Strafe and lift in Newtonian flight, as a share of forward thrust.
var strafe_share := 0.65
## Assisted, the strafing thrusters are their own: their speed as a share of
## top speed, and their push (m/s²).
var side_share := 0.42
var side_accel := 170.0
## How fast the path swings round to the nose (per second) at the best turning
## speed or slower, and flat out, and the share of its speed it brings along.
var grip := 2.5
var grip_fast := 0.7
var turn_keep := 0.9
## A stick held right over brings the ship down to `hard_hold` times its best
## turning speed; `hard_curve` is how late in the stick's throw that bites.
var hard_hold := 1.15
var hard_curve := 1.6
## Held over (past `hard_stick`) longer than `tight_from` seconds the turn
## tightens, by `tight_full` down to `tight_floor` of the best turning speed.
## With no enemy about it goes on to the `lone_` pair, so a ship never circles
## a wreck for ever.
var hard_stick := 0.7
var tight_from := 1.4
var tight_full := 3.0
var tight_floor := 0.62
var lone_full := 6.0
var lone_floor := 0.2
## Turn rate (rad/s) at full stick, and what the speed makes of it: `turn_still`
## times it at a stop, `turn_best_mult` at `turn_best` of top speed, and
## 1 - `turn_loss` flat out.
var turn_rate := 1.85
var turn_still := 0.85
var turn_best := 0.5
var turn_best_mult := 1.15
var turn_loss := 0.3
## How fast the nose takes up a new turn (per second): the ship's weight.
var turn_ease := 9.0
var roll_rate := 2.1
## How far off the nose the aim is at full stick, in radians, each way.
var stick_angle := 0.42
## The throttle's change a second, and its reverse end.
var throttle_rate := 0.8
var reverse_share := 0.35
## Hands off, assisted: the throttle settles on the best turning speed, less
## `idle_ease` of it with the stick right over, changing this much a second,
## or `idle_brake` to stop short of something.
var idle_rate := 1.1
var idle_ease := 0.2
var idle_brake := 5.0
## Hands off with a target ahead, within `match_range` metres and `match_cone`
## (a cosine): as fast as it gets away, `match_gain` m/s more for each metre
## past `match_gap` and less inside it, never under `match_least` of its pace.
var match_range := 480.0
var match_cone := 0.55
var match_gap := 230.0
var match_gain := 0.35
var match_least := 0.65
## Throttle held: flat out until the target is near, then only fast enough to
## settle `close_gap` metres off (`close_practice` for one that never shoots).
## It counts from the first cosine off the nose and in full from the second.
var close_gap := 180.0
var close_practice := 80.0
var close_gain := 0.6
var close_from := 0.8
var close_full := 0.93
## Hands off, it stops this far from what is in its path, counting on this
## share of its thrust to do it.
var clear_gap := 24.0
var clear_brake := 0.55
## The drift: the nose swings free at `drift_turn` times its rate while the
## ship slides on. It takes `drift_min` m/s to start and drains the boost cell
## `drift_drain` a second. Let go, assisted, it kicks onto the new heading: the
## path swings `snap_rate` rad/s for up to `snap_time` seconds.
var drift_turn := 1.35
var drift_min := 45.0
var drift_drain := 24.0
var snap_time := 0.55
var snap_rate := 7.0
## The boost cell (100 full): drained and regained a second. Run dry it locks
## until it is back to `boost_unlock` with the key let go.
var boost_drain := 30.0
var boost_regen := 16.0
var boost_unlock := 25.0
## Past top speed (a boost spent) Newtonian flight bleeds back this fast (m/s²).
var overspeed_bleed := 70.0
## The sector's edge: pushed back in from this far inside it, this hard (m/s²).
var edge_width := 140.0
var edge_push := 240.0

# State: all of it follows from the commands.
var basis := Basis.IDENTITY
var velocity := Vector3.ZERO
var throttle := 0.0
var assisted := true
var cruise := false
var boost := 100.0
var boosting := false
var boost_locked := false
## The turn in progress (rad/s): x right, y up.
var turn := Vector2.ZERO
## The brake was the last thing asked for: it holds until speed is.
var braked := true
var drifting := false
## The throttle is keeping pace with the target ahead.
var matching := false
## The strafing thrusters' part of the velocity (m/s, right and up).
var _side := Vector2.ZERO
var _snap_left := 0.0
var _hard_time := 0.0


## Sets the tuning in `stats` (an item's `ship`). A key it has no use for is
## a mistake in the item (`tests/ship_flight_tests.gd` checks them all).
func tune(stats: Dictionary) -> void:
	for key: String in stats:
		if key in self:
			set(key, stats[key])
		else:
			push_warning("ShipFlight: no tuning '%s'" % key)


## The stick (x right, y up, -1 to 1 each) that `aim`, a world direction,
## asks of a ship pointing `frame`.
func stick_for(frame: Basis, aim: Vector3) -> Vector2:
	if aim.length_squared() < 0.0001:
		return Vector2.ZERO
	var local := (frame.inverse() * aim).normalized()
	return Vector2(clampf(atan2(local.x, -local.z) / stick_angle, -1.0, 1.0),
			clampf(asin(clampf(local.y, -1.0, 1.0)) / stick_angle, -1.0, 1.0))


## The aim that holds the stick at `stick`: `stick_for` the other way round.
func aim_for(frame: Basis, stick: Vector2) -> Vector3:
	return frame * (Basis(Vector3.UP, -stick.x * stick_angle) * Basis(Vector3.RIGHT, stick.y * stick_angle)
			* Vector3.FORWARD)


## One tick on the pilot's command. `at` is where the ship is in its sector
## and `edge` the sector's radius round the origin (0 for no edge); `around`
## is what it can see, or null for empty space.
func step(cmd: ActorCommand, delta: float, at := Vector3.ZERO, edge := 0.0, around: Around = null) -> void:
	if cmd.kick_pressed:
		assisted = not assisted
	if cmd.visor_pressed:
		set_cruise(not cruise)
	var brake := cmd.rig_special_pressed
	var stick := stick_for(basis, cmd.aim_dir)
	if assisted:
		stick = stick.limit_length(1.0)
	_slide(cmd.dash, delta)
	_turn(stick, (1.0 if cmd.weapon_ability_pressed else 0.0) - (1.0 if cmd.free_look else 0.0), delta)
	var push := clampf(cmd.move.y, -1.0, 1.0)
	if push != 0.0:
		throttle = clampf(throttle + throttle_rate * push * delta, -reverse_share, 1.0)
	elif assisted and not cruise:
		_settle(stick, around, delta)
	matching = matching and push == 0.0 and assisted and not cruise
	if assisted and not cruise and push > 0.0:
		_close_in(around, delta)
	if brake:
		throttle = 0.0
		cruise = false
		braked = true
		matching = false
	elif push != 0.0 or cruise or boosting:
		braked = false
	_burn(cmd.sprint, delta)
	var side := Vector2(clampf(cmd.move.x, -1.0, 1.0), (1.0 if cmd.jump else 0.0) - (1.0 if cmd.descend else 0.0))
	var mult := boost_mult if boosting else 1.0
	if drifting or not assisted:
		_side = Vector2.ZERO
		_hard_time = 0.0
	if drifting:
		pass
	elif assisted:
		_thrust(stick, side, mult, around != null and around.enemies, delta)
	elif cruise:
		var want := basis * Vector3(side.x * strafe_share, side.y * strafe_share, -throttle) * top_speed * mult
		velocity = velocity.move_toward(want, assist_accel * mult * delta)
	else:
		_push(push, side * strafe_share, brake, mult, delta)
	if edge > 0.0:
		_hold_in(at, edge, delta)


## Cruise control holds the speed the ship is making along its nose, in
## either kind of flight; the throttle keys then nudge it.
func set_cruise(on: bool) -> void:
	cruise = on
	if on:
		throttle = clampf(velocity.dot(-basis.z) / top_speed, -reverse_share, 1.0)


## The hull hit something and `velocity` is what is left: the strafing
## thrusters only answer for what still goes their way, or pushing against a
## wall would build up speed along it.
func bumped() -> void:
	var local := basis.inverse() * velocity
	_side = Vector2(clampf(_side.x, minf(local.x, 0.0), maxf(local.x, 0.0)),
			clampf(_side.y, minf(local.y, 0.0), maxf(local.y, 0.0)))
	_snap_left = 0.0


## Whether the ship looks where it is going this tick: only then is
## `Around.room` worth finding.
func feels_ahead(cmd: ActorCommand) -> bool:
	return assisted and not cruise and not braked and not boosting and clampf(cmd.move.y, -1.0, 1.0) == 0.0


## Stops the ship dead with its engines off (nobody at the stick).
func idle(delta: float) -> void:
	throttle = 0.0
	cruise = false
	boosting = false
	drifting = false
	matching = false
	braked = true
	_side = Vector2.ZERO
	_snap_left = 0.0
	_hard_time = 0.0
	turn = Vector2.ZERO
	velocity = velocity.move_toward(Vector3.ZERO, assist_accel * delta)


## The turn rate's multiplier at the ship's speed, best at `turn_best`.
func turn_at_speed() -> float:
	if drifting:
		return drift_turn
	var k := minf(1.0, velocity.length() / top_speed)
	if k < turn_best:
		return lerpf(turn_still, turn_best_mult, k / turn_best)
	return lerpf(turn_best_mult, 1.0 - turn_loss, (k - turn_best) / maxf(1.0 - turn_best, 0.001))


func _turn(stick: Vector2, roll: float, delta: float) -> void:
	turn += (stick * turn_rate * turn_at_speed() - turn) * (1.0 - exp(-turn_ease * delta))
	basis = (basis * Basis(Vector3.UP, -turn.x * delta) * Basis(Vector3.RIGHT, turn.y * delta)
			* Basis(Vector3.BACK, roll * roll_rate * delta)).orthonormalized()


func _burn(wanted: bool, delta: float) -> void:
	boosting = wanted and boost > 0.0 and not boost_locked and not drifting
	if boosting:
		boost = maxf(0.0, boost - boost_drain * delta)
		boost_locked = boost <= 0.0
		return
	if drifting:
		return
	boost = minf(100.0, boost + boost_regen * delta)
	if boost_locked and not wanted and boost > boost_unlock:
		boost_locked = false


## The drift, held: it runs while there is speed to slide on and boost to
## spend, and running the cell dry locks it as boosting does.
func _slide(wanted: bool, delta: float) -> void:
	var on := wanted and not boost_locked and boost > 0.0 and velocity.length() > drift_min
	if drifting and not on and assisted and velocity.length() > 1.0:
		_snap_left = snap_time
	drifting = on
	if on:
		boost = maxf(0.0, boost - drift_drain * delta)
		boost_locked = boost <= 0.0


## The least throttle the target's company allows: behind a slow one the ship
## may crawl, and behind one that never shoots it may stop.
func _least(around: Around) -> float:
	return 0.0 if around.practice else minf(1.0, match_least * around.pace / top_speed)


## The throttle with nobody asking for any.
func _settle(stick: Vector2, around: Around, delta: float) -> void:
	var to := turn_best * (1.0 - idle_ease * minf(stick.length_squared(), 1.0))
	var rate := idle_rate
	matching = false
	if braked:
		to = 0.0
		rate = idle_brake
	elif boosting:
		to = 1.0
	elif around != null:
		if around.target:
			to = clampf((around.away + (around.distance - match_gap) * match_gain) / top_speed, _least(around), 1.0)
			matching = true
		if is_finite(around.room):
			var safe := sqrt(2.0 * clear_brake * assist_accel * maxf(0.0, around.room - clear_gap)) / top_speed
			if safe < to:
				to = safe
				rate = idle_brake
	throttle = move_toward(throttle, to, rate * delta)


## The throttle held with a target close ahead: no faster than it takes to
## close in. Boost overrides it, and so does pointing somewhere else.
func _close_in(around: Around, delta: float) -> void:
	if around == null or not around.target or boosting:
		return
	var counts := clampf((around.facing - close_from) / (close_full - close_from), 0.0, 1.0)
	var gap := close_practice if around.practice else close_gap
	var fit := clampf((around.away + (around.distance - gap) * close_gain) / top_speed, _least(around), 1.0)
	var cap := 1.0 + (fit - 1.0) * counts
	if throttle > cap:
		throttle = maxf(cap, throttle - (idle_rate + throttle_rate) * delta)
		matching = true


## Assisted flight: the drive and the strafing thrusters.
func _thrust(stick: Vector2, side: Vector2, mult: float, enemies: bool, delta: float) -> void:
	var local := basis.inverse() * velocity
	var ahead := -local.z
	var across := Vector2(local.x, local.y)
	if _snap_left > 0.0:
		# Out of a drift: the whole path swings onto the nose, speed and all.
		_snap_left -= delta
		var wide := across.length()
		var pace := Vector2(ahead, wide).length()
		var off := atan2(wide, ahead)
		var to := maxf(0.0, off - snap_rate * delta)
		ahead = cos(to) * pace
		across *= sin(to) * pace / wide if wide > 0.0001 else 0.0
		if off < 0.02:
			_snap_left = 0.0
	# What the side thrusters added comes off first: the rest is the slide.
	across -= _side
	var reach := side_accel * delta
	_side += (side * top_speed * side_share - _side).clamp(Vector2(-reach, -reach), Vector2(reach, reach))
	# The slide fades at the hull's grip and gives its speed to the nose.
	var slip := across.length()
	var k := minf(1.0, absf(ahead) / top_speed)
	var hold := grip if k < turn_best else lerpf(grip, grip_fast, (k - turn_best) / maxf(1.0 - turn_best, 0.001))
	var left := maxf(0.0, slip * exp(-hold * delta) - assist_accel * delta) / slip if slip > 0.0001 else 0.0
	across *= left
	if ahead > 0.0:
		var most := maxf(ahead, top_speed * (boost_mult if boosting else 1.0))
		ahead = minf(most, ahead + (Vector2(ahead, slip).length() - Vector2(ahead, slip * left).length()) * turn_keep)
	# A hard turn costs speed; one held on and on tightens. Turning back the
	# other way starts it over.
	var over := minf(1.0, stick.length())
	var full := tight_full if enemies else lone_full
	if over > hard_stick:
		_hard_time = 0.0 if stick.dot(turn) < 0.0 else _hard_time + delta
	else:
		_hard_time -= 3.0 * delta
	_hard_time = clampf(_hard_time, 0.0, full)
	var tight := maxf(0.0, (_hard_time - tight_from) / (full - tight_from))
	var low := minf(throttle, turn_best * lerpf(hard_hold, tight_floor if enemies else lone_floor, tight))
	var want := throttle if boosting else throttle - (throttle - low) * pow(over, hard_curve)
	ahead = move_toward(ahead, want * top_speed * mult, assist_accel * mult * delta)
	velocity = basis * Vector3(across.x + _side.x, across.y + _side.y, -ahead)


## Newtonian flight: thrust adds to the velocity along the ship's axes and
## nothing takes it away, so the ship slides on while the nose turns.
func _push(push: float, side: Vector2, brake: bool, mult: float, delta: float) -> void:
	var fwd := push if push > 0.0 else push * 0.5
	var a := thrust_accel * mult * delta
	var before := velocity.length()
	if brake:
		velocity = velocity.move_toward(Vector3.ZERO, a * 1.3)
	else:
		velocity += basis * Vector3(side.x, side.y, -fwd) * a
	var cap := top_speed * mult
	var now := velocity.length()
	if now > cap:
		velocity *= maxf(cap, minf(now, before) - overspeed_bleed * delta) / now
	# The gauge shows the thrust being applied.
	throttle += (fwd - throttle) * minf(1.0, 6.0 * delta)


## The sector's soft edge: a push back in that grows toward it, and no way
## past it.
func _hold_in(at: Vector3, edge: float, delta: float) -> void:
	var out := at.length()
	if out <= edge - edge_width:
		return
	var away := at / out
	velocity -= away * (out - (edge - edge_width)) / edge_width * edge_push * delta
	if out > edge:
		velocity -= away * maxf(velocity.dot(away), 0.0) * 1.3
