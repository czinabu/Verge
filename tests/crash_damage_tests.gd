extends RefCounted
## Crashes hurt (`Vehicle._hurt_aboard`, `_run_down`), through `Combat.deal`:
## a hard crash into a wall hurts the rider, a scrape does not, a vehicle
## run into someone on foot hurts them in its rider's name and knocks them
## down, and a race world (no weapons) or a safe zone refuses it all.
## `-- --groups crash_damage`.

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


static func _ride(t: Node, arena: Node3D, at: Vector3) -> Array:
	var bike = VehicleScript.new()
	bike.setup("bike_scrapper")
	arena.add_child(bike)
	bike.position = at
	var rider := Actor.new()
	arena.add_child(rider)
	rider.position = at + Vector3(2, 0, 0)
	await t.frames(5)
	rider.protected_left = 0.0
	bike.mount(rider)
	return [bike, rider]


static func run(t: Node) -> void:
	print("Vehicles: crashes hurt")
	var raid: Raid = await t._new_raid(83, false)
	var arena := Node3D.new()
	raid.add_child(arena)
	arena.position = Vector3(0, 3000, 0)
	_box(arena, Vector3(400, 1, 400), Vector3(0, -0.5, 0))
	_box(arena, Vector3(20, 4, 1), Vector3(0, 2, -80))

	# Full tilt into a wall: the rider is hurt.
	var ride: Array = await _ride(t, arena, Vector3(0, 0.3, 0))
	var bike = ride[0]
	var rider: Actor = ride[1]
	var hurt_by: Array = []
	rider.health.damaged.connect(func(info: DamageInfo) -> void: hurt_by.append(info.kind))
	rider.cmd.move = Vector2(0, 1)
	for i in 330:
		await t.frames(1)
		if bike.speed < 0.0:
			rider.cmd.move = Vector2.ZERO
	t.check("crash" in hurt_by and rider.health.health < rider.health.max_health and not rider.is_dead,
			"a hard crash into a wall hurts the rider (%.0f left)" % rider.health.health)
	var after_crash: float = rider.health.health

	# A slow roll into it does not.
	bike.position = Vector3(0, 0.3, -70)
	bike.speed = 0.0
	rider.cmd.move = Vector2(0, 0.3)
	await t.frames(120)
	rider.cmd.move = Vector2.ZERO
	t.check(is_equal_approx(rider.health.health, after_crash), "a slow bump does not")

	# Someone standing in the way at speed: hurt, in the rider's name, and knocked down.
	bike.position = Vector3(60, 0.3, 0)
	bike.heading = 0.0
	bike.rotation.y = 0.0
	bike.speed = 0.0
	var walker := Actor.new()
	arena.add_child(walker)
	walker.position = Vector3(bike.position.x, 0.1, -40)
	await t.frames(3)
	walker.protected_left = 0.0
	var hits: Array = []
	walker.health.damaged.connect(func(info: DamageInfo) -> void: hits.append(info))
	rider.cmd.move = Vector2(0, 1)
	for i in 150:
		await t.frames(1)
		if not hits.is_empty():
			break
	rider.cmd.move = Vector2.ZERO
	var by_rider: bool = not hits.is_empty() and hits[0].source == rider and hits[0].kind == "rammed"
	t.check(by_rider and walker.health.health < walker.health.max_health,
			"running someone down hurts them, in the rider's name (%.0f left)" % walker.health.health)
	t.check(walker.knocked_left > 0.0 or walker.is_dead, "and knocks them down")
	await t.frames(40)
	t.check(hits.size() == 1, "once, not every tick of the contact (%d)" % hits.size())

	# A race world (no weapons) refuses a crash's hurt, and so does a safe zone.
	var probe := DamageInfo.make(10.0, null, "crash")
	t.check(not Worlds.get_world("meridian").can_damage(null, rider, probe), "a race world refuses crash damage")
	raid.world.safe_zone = true
	var before: float = rider.health.health
	bike.position = Vector3(0, 0.3, 0)
	bike.heading = 0.0
	bike.rotation.y = 0.0
	bike.speed = 0.0
	rider.cmd.move = Vector2(0, 1)
	for i in 330:
		await t.frames(1)
		if bike.speed < 0.0:
			rider.cmd.move = Vector2.ZERO
	raid.world.safe_zone = false
	t.check(is_equal_approx(rider.health.health, before), "a safe zone refuses it")
	bike.dismount()
	await t._end_raid(raid)
