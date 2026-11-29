extends RefCounted
## How a crash feels (`Vehicle._feel_crash`, `PlayerController._feel_ride_crash`):
## read from the motion jumping, so it shows on every machine; driving and
## braking are never a crash, a wall is, and the rider's view is jolted.
## The sound and sparks are no-ops headless. `-- --groups crash_feel`.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")


static func run(t: Node) -> void:
	print("Vehicles: how a crash feels")
	var arena := Node3D.new()
	t.add_child(arena)
	arena.position = Vector3(-4200, 0, 4200)
	for spec: Array in [[Vector3(400, 1, 400), Vector3(0, -0.5, 0)], [Vector3(20, 4, 1), Vector3(0, 2, -80)]]:
		var body := StaticBody3D.new()
		body.collision_layer = Actor.LAYER_WORLD
		var col := CollisionShape3D.new()
		col.shape = BoxShape3D.new()
		col.shape.size = spec[0]
		body.add_child(col)
		arena.add_child(body)
		body.position = spec[1]
	var bike = VehicleScript.new()
	bike.setup("bike_scrapper")
	arena.add_child(bike)
	bike.position = Vector3(0, 0.3, 0)
	var rider := Actor.new()
	arena.add_child(rider)
	rider.position = Vector3(2, 0.1, 0)
	await t.frames(5)
	bike.mount(rider)
	var controller := PlayerController.new()
	controller.setup(rider)
	arena.add_child(controller)
	# The test drives the keys itself; the controller only shows the view.
	controller.set_physics_process(false)
	await t.frames(2)

	# Full throttle, then hard on the brakes: no crash.
	rider.cmd.move = Vector2(0, 1)
	await t.frames(80)
	rider.cmd.move = Vector2(0, -1)
	await t.frames(40)
	t.check(bike.crash_count == 0, "speeding up and braking hard are never a crash (%d)" % bike.crash_count)

	# Into the wall head on: one crash, a hard one, thrown back.
	rider.cmd.move = Vector2(0, 1)
	var jolted := false
	for i in 320:
		await t.frames(1)
		if bike.crash_count > 0:
			jolted = jolted or not controller._shake_speed.is_zero_approx() or not controller._shake.is_zero_approx()
		if bike.crash_count > 0 and i > 0 and bike.speed <= 0.0:
			rider.cmd.move = Vector2.ZERO
	t.check(bike.crash_count >= 1 and bike.crash_strength > 0.5,
			"driving into a wall is a crash, a hard one (%d, %.2f)" % [bike.crash_count, bike.crash_strength])
	t.check(bike.crash_dir.z > 0.5, "thrown back off the wall")
	t.check(jolted, "and the rider's view is jolted")
	controller.queue_free()
	bike.dismount()

	# A hoverbike thrown through a hard turn drifts; a drift is no crash.
	var hover = VehicleScript.new()
	hover.setup("bike_raider")
	arena.add_child(hover)
	hover.position = Vector3(-120, 0.6, 150)
	var pilot := Actor.new()
	arena.add_child(pilot)
	pilot.position = Vector3(-118, 0.1, 150)
	await t.frames(5)
	hover.mount(pilot)
	pilot.cmd.move = Vector2(0, 1)
	pilot.cmd.sprint = true
	await t.frames(90)
	pilot.cmd.move = Vector2(1, 1)
	pilot.cmd.jump = true
	await t.frames(60)
	pilot.cmd.jump = false
	pilot.cmd.move = Vector2(-1, 1)
	await t.frames(60)
	t.check(hover.crash_count == 0,
			"a hover sliding and drifting through hard turns never crashes (%d)" % hover.crash_count)
	hover.dismount()
	arena.queue_free()
	await t.frames(2)
