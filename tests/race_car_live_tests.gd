extends RefCounted
## Live car races on Dynamo (DESIGN.md section 9, "Circuit class"): asking
## to race in a car fills the grid with AI in cars, never bikes, on their
## race profiles; they drive off, pass each other with room for a car's
## width (`RaceDriver.pass_width`, `pass_offset`, `edge_room`), drive clean
## laps and all get home; and with someone in the world Dynamo has an AI
## race of its own like the other tracks. `-- --groups race_car_live`.


static func run(t: Node) -> void:
	print("Race: live car races on Dynamo")
	await _check_room(t)
	await _check_live(t)
	await _check_ambient(t)


## The driver's room for a car: two cars beside each other block, a pass
## goes wide enough to clear one, and a car keeps off the edge, while a
## bike keeps the room it had.
static func _check_room(t: Node) -> void:
	var kestrel = preload("res://core/vehicle/vehicle.gd").new()
	kestrel.setup("car_kestrel")
	var bastion = preload("res://core/vehicle/vehicle.gd").new()
	bastion.setup("car_bastion")
	var bike = preload("res://core/vehicle/vehicle.gd").new()
	bike.setup("bike_scrapper")
	var cars := RaceDriver.pass_width(kestrel, bastion)
	t.check(cars >= (kestrel.body_size.x + bastion.body_size.x) * 0.5 + 0.5,
			"two cars side by side are in each other's way within %.1f m" % cars)
	t.check(RaceDriver.edge_room(bastion) > bastion.body_size.x * 0.5 and RaceDriver.pass_look(bastion) > RaceDriver.PASS_LOOK,
			"a car keeps more than half its width off the edge and looks further ahead to pass")
	t.check(is_equal_approx(RaceDriver.pass_width(bike, bike), RaceDriver.PASS_WIDTH)
			and is_equal_approx(RaceDriver.edge_room(bike), RaceDriver.EDGE_ROOM)
			and is_equal_approx(RaceDriver.pass_look(bike), RaceDriver.PASS_LOOK), "a bike races as it did")
	for v: Node in [kestrel, bastion, bike]:
		v.free()


static func _check_live(t: Node) -> void:
	var was_ambient := Race.ambient_races
	Race.ambient_races = false
	var world := Worlds.get_world("meridian")
	var race: Race = world.new_raid()
	t.add_child(race)
	race.start(world, 31, [Loadout.BARE] as Array[String])
	await t.frames(5)
	var track := race.track_by_id("dynamo")
	var me := race.player
	var car: Node3D = null
	for v: Node3D in race.vehicles:
		if v.get("item_id") == "car_bastion" and v.get("rider") == null and race.track_near(v.global_position) == track:
			car = v
			break
	if track == null or car == null:
		t.check(false, "a Bastion waits in Dynamo's bays")
		race.queue_free()
		Race.ambient_races = was_ambient
		return
	me.global_position = car.global_position + Vector3(3.0, 0.2, 0.0)
	await t.frames(2)
	car.call("mount", me)
	await t.frames(2)
	race.ask("race")
	await t.frames(2)
	(race.heats[track.id] as Race.Heat).starts_at = race.clock
	await t.frames(3)
	var heat: Race.Heat = race.heats.get(track.id)
	t.check(heat != null and heat.phase == "racing" and heat.runs.size() == Race.GRID_SIZE,
			"asking to race in a car fills Dynamo's grid (%d racers)" % (heat.runs.size() if heat != null else 0))
	if heat == null:
		race.queue_free()
		Race.ambient_races = was_ambient
		return
	var ai := heat.runs.filter(func(r: Race.Run) -> bool: return r.ai)
	var stock := ai.all(func(r: Race.Run) -> bool:
		var profile: Dictionary = ItemDB.RACE_KESTREL if r.machine == "car_kestrel" else ItemDB.RACE_BASTION
		return ItemDB.has_tag(r.machine, "car") and is_equal_approx(float(r.vehicle.get("max_speed")), float(profile.max_speed)))
	t.check(stock and ai.any(func(r: Race.Run) -> bool: return r.machine == "car_kestrel")
			and ai.any(func(r: Race.Run) -> bool: return r.machine == "car_bastion"),
			"the AI race Kestrels and Bastions on their race profiles, never bikes")
	await t.frames(int(Race.LIGHTS * Race.LIGHT_STEP * Engine.physics_ticks_per_second) + 5)
	var laps := track.laps
	track.laps = 2
	var start_place := {}
	for r: Race.Run in ai:
		start_place[r] = r.slot
	var ai_laps := []
	race.lap_finished.connect(func(a: Actor, time: float, counted: bool) -> void:
		if race.is_ai_racer(a):
			ai_laps.append([time, counted]))
	var passes := 0
	var last_order := {}
	await t.frames(4 * Engine.physics_ticks_per_second)
	var moving := ai.filter(func(r: Race.Run) -> bool: return absf(float(r.vehicle.get("speed"))) > 8.0)
	t.check(moving.size() == ai.size(), "the AI cars drive off on their own (%d of %d)" % [moving.size(), ai.size()])
	for k in 200 * Engine.physics_ticks_per_second:
		if heat.phase != "racing":
			break
		await t.frames(1)
		if k % 30 == 0:
			for r: Race.Run in ai:
				if last_order.has(r) and r.place < int(last_order[r]):
					passes += 1
				last_order[r] = r.place
	track.laps = laps
	t.check(heat.phase == "done", "the race ends")
	var home := heat.results.filter(func(row: Dictionary) -> bool: return bool(row.ai) and float(row.time) > 0.0)
	t.check(home.size() == ai.size(), "every AI car gets home (%d of %d)" % [home.size(), ai.size()])
	var clean := ai_laps.filter(func(l: Array) -> bool: return l[1])
	t.check(ai_laps.size() >= ai.size() * 2 - 1 and clean.size() >= ai_laps.size() - 1,
			"they drive clean laps round Dynamo (%d of %d clean)" % [clean.size(), ai_laps.size()])
	t.check(passes > 0, "and pass each other on the way (%d places won)" % passes)
	race.queue_free()
	await t.frames(2)
	Race.ambient_races = was_ambient


## With someone in the world, every track has an AI race, Dynamo's in cars.
static func _check_ambient(t: Node) -> void:
	var was_ambient := Race.ambient_races
	Race.ambient_races = true
	var world := Worlds.get_world("meridian")
	var race: Race = world.new_raid()
	t.add_child(race)
	race.start(world, 33, [Loadout.BARE] as Array[String])
	await t.frames(int((Race.AMBIENT_FIRST + 1.0) * Engine.physics_ticks_per_second))
	await t.frames(3)
	var heat: Race.Heat = race.heats.get("dynamo")
	t.check(heat != null and heat.ambient and heat.phase == "racing"
			and heat.runs.all(func(r: Race.Run) -> bool: return ItemDB.has_tag(r.machine, "car")),
			"Dynamo has an AI race of its own, in cars")
	race.queue_free()
	await t.frames(2)
	Race.ambient_races = was_ambient
