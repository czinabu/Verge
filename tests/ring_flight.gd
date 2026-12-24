extends RefCounted
## Puts scripted pilots (`RingPilot`) on the Concourse's own ring courses in
## a running world, all of them at once, and says how each lap went: for the
## `ring_races` checks and for taping Wren's laps (`ring_record.gd`).
##
## Load with `const RingFlight := preload("res://tests/ring_flight.gd")`.

const RingPilot := preload("res://tests/ring_pilot.gd")


## A pilot and what became of their run.
class Flight:
	var course: RingCourse
	var actor: Actor
	var pilot: RingPilot
	## The judge's news of them, in order (`RingRaces.news`).
	var heard: Array[Dictionary] = []
	## The lap's time by the judge, or -1.
	var secs := -1.0
	var overheated := false
	## Called after every tick, with this.
	var each := Callable()


## The plaza running as a server runs it, with nobody in it.
static func open_plaza(t: Node) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	raid.mode = Raid.Mode.SERVER
	raid.start_server(Worlds.social_world(), 5)
	return raid


## Someone new, on everyone's first gear for `course` (and `worn` besides),
## set going at its start.
static func set_off(t: Node, raid: Raid, course: RingCourse, name: String, skill := true, worn: Array[String] = []) -> Flight:
	var gear: String = RingPilot.GEAR[course.kind]
	var kit: Array[String] = ["blade_scrap"]
	kit.append_array(worn)
	if course.kind != "bike":
		kit.append(gear)
	var flight := Flight.new()
	flight.course = course
	flight.actor = raid.add_player(kit, {}, name)
	# Side by side through the same rings, so nobody is in the way.
	flight.actor.collision_layer = 0
	flight.actor.collision_mask = 1
	await t.get_tree().physics_frame
	if course.kind == "bike":
		var way := course.ways[0]
		var bike := raid.spawn_vehicle(gear, course.centres[0] - way * 18.0, atan2(-way.x, -way.z))
		bike.mount(flight.actor)
	flight.pilot = RingPilot.new(flight.actor, course, skill)
	flight.pilot.set_off()
	raid.ring_races.news.connect(func(who: Actor, what: Dictionary) -> void:
		if who == flight.actor:
			flight.heard.append(what)
			if what.has("secs") and flight.secs < 0.0:
				flight.secs = what.secs)
	return flight


## Flies them all until each has closed a lap, was called off or `most`
## seconds are up.
static func fly(t: Node, flights: Array[Flight], most := 75.0) -> void:
	for i in int(most * Engine.physics_ticks_per_second):
		var busy := false
		for flight in flights:
			if flight.secs >= 0.0 or (not flight.heard.is_empty() and flight.heard[-1].has("over")):
				flight.actor.cmd = ActorCommand.new()
				continue
			busy = true
			flight.pilot.press()
		if not busy:
			return
		await t.get_tree().physics_frame
		for flight in flights:
			flight.overheated = flight.overheated or flight.actor.flight.overheated
			if flight.each.is_valid():
				flight.each.call(flight)
