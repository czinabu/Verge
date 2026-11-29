extends RefCounted
## An AI racer spun into a wall and stopped backs off it, turning toward the
## line, and races on (`RaceDriver._unstick`), now that bumps throw machines
## about. `-- --groups race_unstuck`.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")


static func run(t: Node) -> void:
	print("Races: an AI racer gets itself unstuck")
	var world := Worlds.get_world("meridian")
	var map: Node3D = world.create_map()
	t.add_child(map)
	var track: RaceTrack = map.call("race_track")
	var i := 40
	var at := track.points[i]
	var fwd := track.forward(i)
	var side := track.side(i)
	# Turned side-on to the road, nose against a wall.
	var bike = VehicleScript.new()
	bike.setup("bike_scrapper")
	if not bike.race.is_empty():
		bike.apply_race_profile()
	map.add_child(bike)
	bike.global_position = at + Vector3.UP * 0.4
	bike.heading = atan2(-side.x, -side.z)
	bike.rotation.y = bike.heading
	var wall := StaticBody3D.new()
	wall.collision_layer = Actor.LAYER_WORLD
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(1, 3, 6)
	wall.add_child(col)
	map.add_child(wall)
	wall.global_position = at + side * 1.8 + Vector3.UP * 1.5
	wall.global_rotation.y = bike.heading + PI / 2.0
	var rider := Actor.new()
	map.add_child(rider)
	rider.global_position = at + fwd * 2.0 + Vector3.UP * 0.3
	await t.frames(5)
	bike.mount(rider)
	var driver := RaceDriver.make(0.7, 3)
	var start := track.locate(bike.global_position)
	var delta := 1.0 / Engine.physics_ticks_per_second
	for k in 8 * Engine.physics_ticks_per_second:
		driver.drive(rider, bike, track, true, [], delta)
		if k % 20 == 0: print("DBG ", k, " ", (bike.global_position - at).dot(side), " ", (bike.global_position - at).dot(fwd), " spd ", bike.speed, " cmd ", rider.cmd.move)
		await t.frames(1)
	var gone: float = (bike.global_position - at).dot(fwd)
	t.check(gone > 25.0 and float(bike.speed) > 8.0,
			"turned into a wall, it gets off it and races on down the track (%.0f m on, %.1f m/s)" % [gone, bike.speed])

	# Wedged so it cannot move at all (held still here): after a moment it
	# backs off, steering against the way it would drive on, then tries again.
	bike.set_physics_process(false)
	bike.speed = 0.0
	var forward_steer := RaceDriver.steer(bike, track, track.locate(bike.global_position), driver.pace)
	var first_back := -1
	var back_steer := 0.0
	var ticks := 0
	for k in 4 * Engine.physics_ticks_per_second:
		driver.drive(rider, bike, track, true, [], delta)
		if rider.cmd.move.y < -0.5 and first_back < 0:
			first_back = k
			back_steer = rider.cmd.move.x
		if rider.cmd.move.y < -0.5:
			ticks += 1
	var waited := first_back * delta
	t.check(first_back >= 0 and waited >= RaceDriver.STUCK_TIME - 0.1 and waited <= RaceDriver.STUCK_TIME + 0.2,
			"held still, it backs off after %.1f s" % waited)
	t.check(is_equal_approx(back_steer, -forward_steer.x), "steering against the way it would drive on")
	t.check(ticks > 0 and ticks < 4 * Engine.physics_ticks_per_second - first_back,
			"for a moment, then it tries forward again")
	bike.set_physics_process(true)
	bike.dismount()
	map.queue_free()
	await t.frames(2)
