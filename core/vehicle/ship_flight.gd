class_name ShipFlight
extends RefCounted
## How a ship flies in space (DESIGN.md section 16, docs/systems/ships.md):
## Neon Trench's open-space flight (`js/update/flight.js`), ported number for
## number as the starting tune. One per ship (`Vehicle.space_flight`).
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
##   `rig_special_pressed` the brake, `visor_pressed` cruise control and
##   `kick_pressed` assisted or Newtonian flight. The roll left and the brake
##   are held keys sent as a press every tick (`ShipView`).

# Tuning. A ship item's `ship` stats override these.
## Top speed (m/s), and how many times that (and the thrust) on boost.
var top_speed := 190.0
var boost_mult := 1.8
## How hard assisted flight swings the velocity toward the nose, and how
## hard Newtonian flight pushes (m/s²).
var assist_accel := 115.0
var thrust_accel := 80.0
## Strafe and lift, as a share of forward thrust.
var strafe_share := 0.65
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
var roll_rate := 1.9
## How far off the nose the aim is at full stick, in radians, each way.
var stick_angle := 0.42
## The throttle's change a second, its reverse end, and how fast it falls
## back with the keys let go in assisted flight (per second).
var throttle_rate := 0.8
var reverse_share := 0.35
var throttle_fall := 5.0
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
## and `edge` the sector's radius round the origin (0 for no edge).
func step(cmd: ActorCommand, delta: float, at := Vector3.ZERO, edge := 0.0) -> void:
	if cmd.kick_pressed:
		assisted = not assisted
	if cmd.visor_pressed:
		set_cruise(not cruise)
	var brake := cmd.rig_special_pressed
	_turn(stick_for(basis, cmd.aim_dir), (1.0 if cmd.weapon_ability_pressed else 0.0) - (1.0 if cmd.free_look else 0.0), delta)
	var push := clampf(cmd.move.y, -1.0, 1.0)
	if push != 0.0:
		throttle = clampf(throttle + throttle_rate * push * delta, -reverse_share, 1.0)
	elif assisted and not cruise:
		throttle *= exp(-throttle_fall * delta)
	if brake:
		throttle = 0.0
		cruise = false
	_burn(cmd.sprint, delta)
	var side := Vector2(clampf(cmd.move.x, -1.0, 1.0), (1.0 if cmd.jump else 0.0) - (1.0 if cmd.descend else 0.0)) * strafe_share
	var mult := boost_mult if boosting else 1.0
	if assisted or cruise:
		var want := basis * Vector3(side.x, side.y, -throttle) * top_speed * mult
		velocity = velocity.move_toward(want, assist_accel * mult * delta)
	else:
		_drift(push, side, brake, mult, delta)
	if edge > 0.0:
		_hold_in(at, edge, delta)


## Cruise control holds the speed the ship is making along its nose, in
## either kind of flight; the throttle keys then nudge it.
func set_cruise(on: bool) -> void:
	cruise = on
	if on:
		throttle = clampf(velocity.dot(-basis.z) / top_speed, -reverse_share, 1.0)


## Stops the ship dead with its engines off (nobody at the stick).
func idle(delta: float) -> void:
	throttle = 0.0
	cruise = false
	boosting = false
	turn = Vector2.ZERO
	velocity = velocity.move_toward(Vector3.ZERO, assist_accel * delta)


## The turn rate's multiplier at the ship's speed, best at `turn_best`.
func turn_at_speed() -> float:
	var k := minf(1.0, velocity.length() / top_speed)
	if k < turn_best:
		return lerpf(turn_still, turn_best_mult, k / turn_best)
	return lerpf(turn_best_mult, 1.0 - turn_loss, (k - turn_best) / maxf(1.0 - turn_best, 0.001))


func _turn(stick: Vector2, roll: float, delta: float) -> void:
	turn += (stick * turn_rate * turn_at_speed() - turn) * (1.0 - exp(-turn_ease * delta))
	basis = (basis * Basis(Vector3.UP, -turn.x * delta) * Basis(Vector3.RIGHT, turn.y * delta)
			* Basis(Vector3.BACK, roll * roll_rate * delta)).orthonormalized()


func _burn(wanted: bool, delta: float) -> void:
	boosting = wanted and boost > 0.0 and not boost_locked
	if boosting:
		boost = maxf(0.0, boost - boost_drain * delta)
		boost_locked = boost <= 0.0
		return
	boost = minf(100.0, boost + boost_regen * delta)
	if boost_locked and not wanted and boost > boost_unlock:
		boost_locked = false


## Newtonian flight: thrust adds to the velocity along the ship's axes and
## nothing takes it away, so the ship slides on while the nose turns.
func _drift(push: float, side: Vector2, brake: bool, mult: float, delta: float) -> void:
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
