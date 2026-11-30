extends RefCounted
## Vehicles take damage (DESIGN.md section 8, the roster's weaknesses):
## shots strike the hull (`Vehicle.hull_hit`, `Combat.vehicle_hit`) and go
## through `Combat.deal` like any hit; small arms barely scratch a rover
## while a heavy weapon does it all, a rover's wheels can be shot out and
## then drag it to that side, a mech's back takes extra, bursts and crashes
## wear it, and at no health it is a wreck: everyone aboard thrown off, no
## riding or packing, and the `Raid` clears it. A safe zone, a rider's
## drop-in protection and your own ride refuse it. `-- --groups vehicle_damage`.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")


static func _box(parent: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = size
	body.add_child(col)
	parent.add_child(body)
	body.position = at


static func _person(t: Node, parent: Node3D, at: Vector3) -> Actor:
	var actor := Actor.new()
	parent.add_child(actor)
	actor.global_position = at
	await t.frames(2)
	actor.protected_left = 0.0
	return actor


static func _shot(amount: float, source: Node, hit: Dictionary, kind := "bullet", weapon := "") -> DamageInfo:
	var info := DamageInfo.make(amount, source, kind, hit.get("position", Vector3.ZERO))
	info.zone = str(hit.get("zone", ""))
	info.part = int(hit.get("part", -1))
	info.weapon_id = weapon
	return info


static func run(t: Node) -> void:
	print("Vehicles: damage and wrecks")
	var raid: Raid = await t._new_raid(84, false)
	var arena := Node3D.new()
	raid.add_child(arena)
	arena.position = Vector3(0, 3000, 0)
	_box(arena, Vector3(600, 1, 600), Vector3(0, -0.5, 0))
	var base := arena.global_position
	var shooter := await _person(t, arena, base + Vector3(0, 0.1, 30))

	# A rover parked at the origin, nose to -z.
	var rover: Node3D = raid.spawn_vehicle("rover_warden", base + Vector3(0, 0.3, 0), 0.0)
	await t.frames(30)
	t.check(is_equal_approx(rover.health, rover.max_health) and rover.max_health > 0.0,
			"a vehicle starts at full health (%.0f)" % rover.health)

	# A shot at its flank strikes the hull, not the ground behind it.
	var eye := rover.global_position + Vector3(12, 0.6, 0)
	var hit := Combat.sweep(shooter, eye, rover.global_position + Vector3(-12, 0.6, 0), shooter)
	t.check(hit.get("collider") == rover and hit.get("zone") == "hull",
			"a round strikes the hull (%s, %s)" % [hit.get("collider"), hit.get("zone")])
	# Small arms barely scratch it; a heavy weapon does it all.
	var was: float = rover.health
	Combat.deal(rover, _shot(100.0, shooter, hit))
	var small: float = was - rover.health
	t.check(is_equal_approx(small, 100.0 * rover.small_arms_share), "small arms do a share of their damage (%.0f of 100)" % small)
	was = rover.health
	Combat.deal(rover, _shot(100.0, shooter, hit, "bullet", "power_storm_cannon"))
	t.check(is_equal_approx(was - rover.health, 100.0), "a heavy weapon does all of it (%.0f)" % (was - rover.health))
	was = rover.health
	Combat.deal(rover, _shot(100.0, shooter, hit, "plasma"))
	t.check(is_equal_approx(was - rover.health, 100.0), "so does a burst")

	# A wheel is a zone of its own; shot out, it drags the rover to that side.
	var hub: Vector3 = rover.global_transform * rover.wheel_point(0)
	var at_wheel := Combat.sweep(shooter, hub + Vector3(-10, 0, 0), hub, shooter)
	t.check(at_wheel.get("collider") == rover and at_wheel.get("zone") == "wheel" and at_wheel.get("part") == 0,
			"a round at the front left wheel strikes it (%s %s)" % [at_wheel.get("zone"), at_wheel.get("part")])
	var hull_before: float = rover.health
	for i in 10:
		Combat.deal(rover, _shot(24.0, shooter, at_wheel))
	t.check(rover.wheels_left[0] <= 0.0 and is_equal_approx(rover.health, hull_before),
			"small arms shoot a wheel out (the hull untouched)")
	t.check(rover.wheel_share() < 1.0 and rover.wheel_drag() < 0.0, "a wheel out slows it and pulls it to that side")
	var driver := await _person(t, arena, rover.global_position + Vector3(-3, 0.1, 0))
	rover.mount(driver)
	var heading_was: float = rover.heading
	driver.cmd.move = Vector2(0, 1)
	await t.frames(90)
	driver.cmd.move = Vector2.ZERO
	var top: float = rover.speed
	t.check(rover.heading > heading_was + 0.05, "driven straight on, it pulls left (%.2f rad)" % (rover.heading - heading_was))
	t.check(top < rover.max_speed * rover.wheel_share() + 0.1, "and runs slower (%.1f m/s)" % top)

	# The driver's chest shows over the open hull; their legs do not.
	await t.frames(60)
	var chest := driver.global_position + Vector3(0, 1.3, 0)
	var at_chest := Combat.sweep(shooter, chest + Vector3(15, 0, 0), chest, shooter)
	t.check(at_chest.get("collider") == driver, "the crew show over a rover's sides")
	var legs := rover.global_position + Vector3(0, 0.5, 0)
	var at_legs := Combat.sweep(shooter, legs + Vector3(15, 0, 0), legs, shooter)
	t.check(at_legs.get("collider") == rover, "and the hull covers them below")
	# Their own shots pass out through their own ride.
	var out_hit := Combat.sweep(driver, driver.get_eye_position(), driver.get_eye_position() + Vector3(0, -1.5, -0.5), driver)
	t.check(out_hit.get("collider") != rover, "a rider's own shots never strike their own ride")
	# Drop-in protection on anyone aboard shields the vehicle.
	driver.protected_left = 5.0
	was = rover.health
	Combat.deal(rover, _shot(100.0, shooter, hit, "plasma"))
	t.check(is_equal_approx(was, rover.health), "a protected rider shields their ride")
	driver.protected_left = 0.0
	# Nobody hurts their own ride.
	Combat.deal(rover, _shot(100.0, driver, hit, "plasma"))
	t.check(is_equal_approx(was, rover.health), "a rider's own burst does not hurt their ride")

	# Out of health: a wreck, everyone thrown off, no riding or packing.
	Combat.deal(rover, _shot(5000.0, shooter, hit, "plasma"))
	t.check(rover.wrecked and rover.health <= 0.0, "out of health it is a wreck")
	t.check(driver.vehicle == null and rover.rider == null, "everyone aboard is thrown off")
	t.check(not rover.mount(driver) and "wrecked" in rover.get_prompt(), "and a wreck cannot be ridden")
	was = rover.health
	t.check(not Combat.deal(rover, _shot(100.0, shooter, hit, "plasma")), "nor hurt again")
	# Its state round trips to a client.
	var copy: Node3D = VehicleScript.new()
	copy.setup("rover_warden")
	arena.add_child(copy)
	copy.position = Vector3(40, 0.3, 40)
	copy.set_damage_state(rover.damage_state())
	t.check(copy.wrecked and copy.wheels_left[0] <= 0.0 and is_equal_approx(copy.health, 0.0),
			"a client takes the server's health, wheels and wreck")
	copy.queue_free()
	# The Raid clears the wreck.
	rover.wreck_clear = 0.5
	await t.frames(60)
	t.check(not is_instance_valid(rover) or rover not in raid.vehicles, "the wreck is cleared")

	# A mech's back takes extra.
	var mech: Node3D = raid.spawn_vehicle("mech_bulwark", base + Vector3(30, 0.3, 0), 0.0)
	await t.frames(30)
	var back_at := mech.global_position + Vector3(0, 2.4, 0)
	var at_back := Combat.sweep(shooter, back_at + Vector3(0, 0, 12), back_at, shooter)
	var at_front := Combat.sweep(shooter, back_at + Vector3(0, 0, -12), back_at, shooter)
	t.check(at_back.get("zone") == "weak" and at_front.get("zone") == "hull",
			"a mech's back is its weak spot (%s / %s)" % [at_back.get("zone"), at_front.get("zone")])
	was = mech.health
	Combat.deal(mech, _shot(100.0, shooter, at_back, "plasma"))
	t.check(is_equal_approx(was - mech.health, 100.0 * mech.weak_mult), "and takes %.1f times the damage" % mech.weak_mult)

	# A burst nearby reaches a parked bike.
	var bike: Node3D = raid.spawn_vehicle("bike_scrapper", base + Vector3(-30, 0.3, 0), 0.0)
	await t.frames(30)
	Gun.splash(shooter, bike.global_position + Vector3(1.5, 0.5, 0), 5.0, 100.0, "plasma", shooter)
	t.check(bike.health < bike.max_health, "a burst nearby hurts a vehicle (%.0f left)" % bike.health)

	# Its own crash wears it.
	_box(arena, Vector3(20, 4, 1), Vector3(-30, 2, -80))
	var rider := await _person(t, arena, bike.global_position + Vector3(2, 0, 0))
	rider.health.max_health = 10000.0
	rider.health.health = 10000.0
	bike.mount(rider)
	var before_crash: float = bike.health
	rider.cmd.move = Vector2(0, 1)
	for i in 330:
		await t.frames(1)
		if bike.speed < 0.0:
			rider.cmd.move = Vector2.ZERO
	rider.cmd.move = Vector2.ZERO
	t.check(bike.health < before_crash, "a hard crash wears the vehicle (%.0f to %.0f)" % [before_crash, bike.health])
	bike.dismount_all()

	# A safe zone refuses it all.
	raid.world.safe_zone = true
	was = bike.health
	Combat.deal(bike, _shot(100.0, shooter, {}, "plasma"))
	t.check(is_equal_approx(was, bike.health), "a safe zone refuses damage to vehicles")
	raid.world.safe_zone = false

	await t._end_raid(raid)
