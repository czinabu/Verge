extends Node
## How each ship flies in space, in numbers (docs/systems/ships.md), beside
## what Neon Trench's own formulas give the same hull, and what a tick of it
## costs.
##
##   godot --headless --fixed-fps 60 --path . res://tests/ship_bench.tscn

const DT := 1.0 / 60.0
const LIMIT := 1200


func _ready() -> void:
	for id: String in ItemDB.all_ids():
		if ItemDB.has_tag(id, "ship"):
			_profile(id)
	_cost()
	get_tree().quit(0)


func _ship(id: String) -> ShipFlight:
	var flight := ShipFlight.new()
	flight.tune(ItemDB.item_stats(id).get("ship", {}))
	return flight


## Seconds on `cmd` until `done`, or -1.
func _until(flight: ShipFlight, cmd: ActorCommand, done: Callable) -> float:
	for i in LIMIT:
		if done.call():
			return i * DT
		flight.step(cmd, DT)
		cmd.kick_pressed = false
		cmd.visor_pressed = false
	return -1.0


## The seconds a full-stick turn through `angle` takes at `share` of top speed.
func _turn_time(id: String, share: float, angle: float) -> float:
	var flight := _ship(id)
	var cmd := ActorCommand.new()
	var turned := 0.0
	for i in LIMIT:
		if turned >= angle:
			return i * DT
		flight.velocity = -flight.basis.z * flight.top_speed * share
		cmd.aim_dir = flight.aim_for(flight.basis, Vector2.RIGHT)
		var nose := -flight.basis.z
		flight.step(cmd, DT)
		turned += nose.angle_to(-flight.basis.z)
	return -1.0


func _profile(id: String) -> void:
	print("%s" % ItemDB.item_name(id))
	var f := _ship(id)
	var cmd := ActorCommand.new()
	cmd.move.y = 1.0
	var top := f.top_speed
	var up := _until(f, cmd, func() -> bool: return f.velocity.length() > top * 0.95)
	# Neon Trench: the throttle ramps 0.8 a second and thrust follows it at 115.
	print("  assisted: 95%% of %.0f m/s in %.2f s (Neon Trench %.2f s)" % [top, up,
			maxf(0.95 / f.throttle_rate, 0.95 * top / f.assist_accel)])
	_until(f, cmd, func() -> bool: return f.throttle >= 1.0)
	cmd.sprint = true
	var boosted := _until(f, cmd, func() -> bool: return f.velocity.length() > top * f.boost_mult * 0.95)
	var fastest := f.velocity.length()
	var ran := _until(f, cmd, func() -> bool: return f.boost_locked)
	print("  boost: %.0f m/s in %.2f s, the cell lasts %.2f s (Neon Trench 3.33 s)" % [fastest, boosted, boosted + ran])
	cmd.sprint = false
	print("  boost refills in %.2f s (Neon Trench 6.25 s)" % _until(f, cmd, func() -> bool: return f.boost >= 100.0))
	cmd.move.y = 0.0
	print("  hands off: stops in %.2f s" % _until(f, cmd, func() -> bool: return f.velocity.length() < 1.0))
	for share: float in [0.0, 0.5, 1.0]:
		var rate := f.turn_rate * (lerpf(f.turn_still, f.turn_best_mult, share / f.turn_best) if share <= f.turn_best \
				else 1.0 - f.turn_loss)
		print("  full circle at %3d%% speed: %.2f s (Neon Trench %.2f s)" % [int(share * 100.0),
				_turn_time(id, share, TAU), TAU / rate + 1.0 / f.turn_ease])
	f = _ship(id)
	f.assisted = false
	cmd.move.y = 1.0
	print("  Newtonian: top speed in %.2f s (Neon Trench %.2f s)" % [
			_until(f, cmd, func() -> bool: return f.velocity.length() >= top - 0.01), top / f.thrust_accel])
	cmd.move.y = 0.0
	cmd.rig_special_pressed = true
	print("  Newtonian: brakes from it in %.2f s" % _until(f, cmd, func() -> bool: return f.velocity == Vector3.ZERO))


## What the flight model costs a tick, on its own.
func _cost() -> void:
	var f := ShipFlight.new()
	var cmd := ActorCommand.new()
	cmd.move.y = 1.0
	cmd.aim_dir = Vector3(0.3, 0.2, -1.0).normalized()
	var from := Time.get_ticks_usec()
	for i in 20000:
		f.step(cmd, DT, Vector3.ZERO, 2400.0)
	print("one ship's flight: %.1f µs a tick" % ((Time.get_ticks_usec() - from) / 20000.0))
