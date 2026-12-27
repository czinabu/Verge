extends Node
## How each ship flies in space, in numbers (docs/systems/ships.md), and what
## a tick of it costs. That it flies as Kiru Gate does is held by
## tests/ship_flight_tests.gd.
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
	print("  throttle: 95%% of %.0f m/s in %.2f s" % [top, _until(f, cmd, func() -> bool: return f.velocity.length() > top * 0.95)])
	_until(f, cmd, func() -> bool: return f.throttle >= 1.0)
	cmd.sprint = true
	var boosted := _until(f, cmd, func() -> bool: return f.velocity.length() > top * f.boost_mult * 0.95)
	var fastest := f.velocity.length()
	var ran := _until(f, cmd, func() -> bool: return f.boost_locked)
	print("  boost: %.0f m/s in %.2f s, the cell lasts %.2f s" % [fastest, boosted, boosted + ran])
	cmd.sprint = false
	print("  boost refills in %.2f s" % _until(f, cmd, func() -> bool: return f.boost >= 100.0))
	cmd.move.y = 0.0
	print("  hands off: down to %.0f m/s in %.2f s" % [top * f.turn_best,
			_until(f, cmd, func() -> bool: return f.velocity.length() < top * f.turn_best + 1.0)])
	cmd.rig_special_pressed = true
	print("  brake: stopped from there in %.2f s" % _until(f, cmd, func() -> bool: return f.velocity.length() < 1.0))
	cmd.rig_special_pressed = false
	for share: float in [0.0, f.turn_best, 1.0]:
		print("  full circle held at %3d%% speed: %.2f s" % [int(share * 100.0), _turn_time(id, share, TAU)])
	_about_turn(id, false)
	_about_turn(id, true)
	f = _ship(id)
	f.assisted = false
	cmd.move.y = 1.0
	print("  Newtonian: top speed in %.2f s" % _until(f, cmd, func() -> bool: return f.velocity.length() >= top - 0.01))
	cmd.move.y = 0.0
	cmd.rig_special_pressed = true
	print("  Newtonian: brakes from it in %.2f s" % _until(f, cmd, func() -> bool: return f.velocity == Vector3.ZERO))


## Turning right round from top speed with the throttle held, plain or on the
## drift: how long until the path has come round too, and what it cost.
func _about_turn(id: String, drift: bool) -> void:
	var f := _ship(id)
	f.velocity = Vector3.FORWARD * f.top_speed
	f.throttle = 1.0
	var cmd := ActorCommand.new()
	cmd.move.y = 1.0
	var slowest := INF
	var widest := 0.0
	var turned := 0.0
	for i in LIMIT:
		var turning := turned < PI - 0.12
		cmd.dash = drift and turning
		cmd.aim_dir = f.aim_for(f.basis, Vector2.RIGHT) if turning else Vector3.ZERO
		var nose := -f.basis.z
		f.step(cmd, DT)
		turned += nose.angle_to(-f.basis.z)
		slowest = minf(slowest, f.velocity.length())
		widest = maxf(widest, (-f.basis.z).angle_to(f.velocity))
		if not turning and (-f.basis.z).angle_to(f.velocity) < 0.03:
			print("  about turn%s: %.2f s, path up to %.0f degrees off the nose, slowest %.0f m/s" % [" on the drift" if drift else "",
					(i + 1) * DT, rad_to_deg(widest), slowest])
			return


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
