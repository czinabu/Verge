extends Node
## Tapes Wren's laps of the Concourse's ring courses (the map's
## `ring_coach()`) with the tests' pilot, each on everyone's first gear:
##
##   godot --headless --fixed-fps 60 --path . res://tests/ring_record.tscn
##
## Run it again when a ring moves (`worlds/plaza/ring_courses.gd`), a rig's
## flight changes or the body's flying poses do; `ring_courses` fails when
## Wren's laps are no longer what the game flies.

const RingFlight := preload("res://tests/ring_flight.gd")
const RingView := preload("res://core/race/ring_view.gd")


func _ready() -> void:
	Profile.persist = false
	# The bodies dressed and posed, so their poses are kept.
	Look.enabled = true
	var raid := RingFlight.open_plaza(self)
	var flights: Array[RingFlight.Flight] = []
	var ghosts := {}
	for course in raid.ring_races.courses:
		var flight := await RingFlight.set_off(self, raid, course, "Wren")
		var run := RingView.Run.new()
		run.course = course
		run.item = RingFlight.RingPilot.GEAR[course.kind]
		var held := FlightGhost.new()
		add_child(held)
		if course.kind != "bike":
			held.watch(flight.actor)
		ghosts[course.id] = [run, held]
		flight.each = _tape.bind(raid, run, held)
		flights.append(flight)
	await RingFlight.fly(self, flights)
	var out := {}
	for flight in flights:
		print("%s: %.3f s%s, %d rings" % [flight.course.id, flight.secs, " (overheated)" if flight.overheated else "", flight.heard.size() - 1])
		if flight.secs < 0.0 or flight.overheated:
			print("Not saved: that lap is no example.")
			get_tree().quit(1)
			return
		var run: RingView.Run = ghosts[flight.course.id][0]
		run.tape.path.lap_time = flight.secs
		out[flight.course.id] = run.to_data()
	var path := str(raid.map.ring_coach()["runs"])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(out, "\t") + "\n")
	file.close()
	print("Saved %s" % path)
	get_tree().quit()


func _tape(flight: RingFlight.Flight, raid: Raid, run: RingView.Run, held: FlightGhost) -> void:
	if flight.heard.is_empty() or flight.secs >= 0.0:
		return
	var racer: Object = raid.ring_races._of(flight.actor)
	var body: Node3D = flight.actor.vehicle if flight.actor.vehicle != null else flight.actor
	var yaw := body.global_rotation.y if flight.actor.vehicle != null else flight.actor.cmd.yaw
	run.tape.record(raid.clock - racer.began, raid.map.to_local(body.global_position), yaw, held.held)
