extends RefCounted
## A hard crash (playtest round 2): a bike flat out into a wall comes off
## it at a crawl instead of springing back, throws its rider off over the
## front and down (Caleb's call: bikes and hoverbikes only, a rover's crew
## stay inside), a fall from a height lands as a crash, and a world that
## refuses crash damage (a safe zone) throws nobody. `-- --groups crash_throw`.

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


static func _ride(t: Node, arena: Node3D, id: String, at: Vector3) -> Array:
	var ride = VehicleScript.new()
	ride.setup(id)
	arena.add_child(ride)
	ride.position = at
	var rider := Actor.new()
	arena.add_child(rider)
	rider.position = at + Vector3(3, 0, 0)
	await t.frames(5)
	rider.protected_left = 0.0
	rider.health.max_health = 5000.0
	rider.health.health = 5000.0
	ride.mount(rider)
	return [ride, rider]


## Flat out (boosting) at the wall `ahead` m in front: returns the slowest
## (most backward) speed seen after the hit.
static func _smash(t: Node, ride: Node3D, rider: Actor, ahead_z: float) -> float:
	rider.cmd.move = Vector2(0, 1)
	rider.cmd.sprint = true
	ride.speed = ride.boost_speed
	var back := INF
	var hit := false
	for i in 240:
		await t.frames(1)
		if not hit and ride.position.z > ahead_z + 1.5 and ride.speed < ride.boost_speed * 0.5:
			hit = true
			rider.cmd.move = Vector2.ZERO
			rider.cmd.sprint = false
		if hit:
			back = minf(back, ride.speed)
		if hit and i > 0 and absf(ride.speed) < 0.1:
			break
	rider.cmd.move = Vector2.ZERO
	rider.cmd.sprint = false
	return back


static func run(t: Node) -> void:
	print("Vehicles: hard crashes")
	var raid: Raid = await t._new_raid(85, false)
	var arena := Node3D.new()
	raid.add_child(arena)
	arena.position = Vector3(0, 3000, 0)
	_box(arena, Vector3(600, 1, 600), Vector3(0, -0.5, 0))
	_box(arena, Vector3(20, 4, 1), Vector3(0, 2, -60))
	_box(arena, Vector3(20, 4, 1), Vector3(80, 2, -60))
	_box(arena, Vector3(20, 4, 1), Vector3(160, 2, -60))

	# A bike flat out into a wall: it hardly springs back, and its rider is
	# thrown off over the front, hurt and knocked down.
	var ride: Array = await _ride(t, arena, "bike_scrapper", Vector3(0, 0.3, 0))
	var bike = ride[0]
	var rider: Actor = ride[1]
	var thrown: Array = []
	bike.thrown_off.connect(func(who: Actor) -> void: thrown.append(who))
	var crashes: int = bike.crash_count
	var back: float = await _smash(t, bike, rider, -60.0)
	t.check(back > -bike.boost_speed * 0.15, "a smash at %.0f m/s barely bounces (%.1f m/s back)" % [bike.boost_speed, back])
	t.check(thrown == [rider] and rider.vehicle == null and bike.rider == null,
			"and throws the rider off the bike")
	t.check(rider.knocked_left > 0.0 and rider.health.health < rider.health.max_health,
			"down and hurt (%.0f of %.0f)" % [rider.health.health, rider.health.max_health])
	t.check(bike.crash_count > crashes, "felt as a crash")
	await t.frames(60)
	t.check(rider.global_position.z < bike.global_position.z + 0.5 and rider.global_position.y < arena.global_position.y + 1.5,
			"they land on the ground ahead of it, not inside it")

	# A rover's crew stay inside at the same speed.
	var rov: Array = await _ride(t, arena, "rover_warden", Vector3(80, 0.3, 0))
	var rover = rov[0]
	var driver: Actor = rov[1]
	rover.boost_speed = bike.boost_speed
	await _smash(t, rover, driver, -60.0)
	t.check(driver.vehicle == rover and rover.rider == driver, "a rover's driver stays aboard a smash")
	rover.dismount_all()

	# A safe zone refuses crash damage, and with it the throw.
	raid.world.safe_zone = true
	var safe: Array = await _ride(t, arena, "bike_scrapper", Vector3(160, 0.3, 0))
	await _smash(t, safe[0], safe[1], -60.0)
	t.check((safe[1] as Actor).vehicle == safe[0], "where a crash cannot hurt, nobody is thrown")
	safe[0].dismount_all()
	raid.world.safe_zone = false

	# Off a height onto open ground: a crash, felt and hurting.
	var drop: Array = await _ride(t, arena, "bike_scrapper", Vector3(-100, 0.3, 0))
	var dropped = drop[0]
	var faller: Actor = drop[1]
	var before: float = faller.health.health
	var count_was: int = dropped.crash_count
	dropped.position = Vector3(-100, 50, 0)
	for i in 300:
		await t.frames(1)
		if dropped.is_on_floor() and dropped.crash_count > count_was:
			break
	await t.frames(5)
	t.check(dropped.crash_count > count_was and dropped.crash_strength > 0.5,
			"a fall from 50 m lands as a crash (%.2f)" % dropped.crash_strength)
	t.check(faller.health.health < before, "and hurts the rider (%.0f to %.0f)" % [before, faller.health.health])
	dropped.dismount_all()
	await t._end_raid(raid)
