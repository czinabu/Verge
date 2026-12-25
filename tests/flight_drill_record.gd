extends Node
## Records the coach's runs of the flight drills (`FlightDrills.COACH`) with
## the tests' pilot, each on a Mk1:
##
##   godot --headless --fixed-fps 60 --path . res://tests/flight_drill_record.tscn
##
## Run it again when a rig's flight, the drills' lane or the body's flying
## poses change; `flight_drills` fails when the coach no longer flies what
## the game does.

const Pilot := preload("res://tests/flight_drill_pilot.gd")


func _ready() -> void:
	Profile.persist = false
	# The body dressed and posed, so its poses are kept.
	Look.enabled = true
	# All at once, each in a base of its own well apart.
	var out := {}
	var left := [Pilot.RIGS.size()]
	for kind: String in Pilot.RIGS:
		_record(kind, Vector3(400.0 * Pilot.RIGS.keys().find(kind), 0, 0), out, left)
	while left[0] > 0:
		await get_tree().physics_frame
	if out.size() < Pilot.RIGS.size():
		print("Not saved: a run missed its move.")
		get_tree().quit(1)
		return
	var file := FileAccess.open(FlightDrills.COACH, FileAccess.WRITE)
	file.store_string(JSON.stringify(out, "\t") + "\n")
	file.close()
	print("Saved %s" % FlightDrills.COACH)
	get_tree().quit()


func _record(kind: String, at: Vector3, out: Dictionary, left: Array) -> void:
	var base: HomeBase = await Pilot.ready_up(self, Pilot.RIGS[kind], at, {}, kind)
	var run: Dictionary = await Pilot.fly(base, kind, true)
	print("%s: %s" % [kind, run])
	if run.get("clean", false):
		out[kind] = (base.drills.bests[kind] as FlightTape).to_data()
	base.queue_free()
	left[0] -= 1
