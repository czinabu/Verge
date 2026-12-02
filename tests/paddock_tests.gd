extends RefCounted
## The `paddock` checks. The test runner finds this file by itself and calls
## `run(t)`.
##
## Meridian's paddock (Caleb's call: walk in to the event): you arrive in the
## fans' car park west of race control, facing it, and walk a clear line
## through the arch and the street to the desks; back within the return
## window, you land inside the arch.

const Paddock := preload("res://worlds/meridian/paddock.gd")


static func run(t: Node) -> void:
	print("Meridian: the paddock, the walk in and the way back")
	Raid.forget_visits()
	var world := Worlds.get_world("meridian")
	var race: Race = world.new_raid()
	t.add_child(race)
	race.start(world, 23, [Loadout.BARE] as Array[String])
	await t.frames(5)
	var me := race.player
	var at := me.global_position
	t.check(at.x > Paddock.PARK_X.x and at.x < Paddock.PARK_X.y and at.z > Paddock.PARK_Z.x and at.z < Paddock.PARK_Z.y,
			"you arrive in the paddock's car park")
	t.check(is_equal_approx(me.cmd.yaw, Paddock.FACING), "facing race control")
	var space := race.map.get_world_3d().direct_space_state
	var line := PhysicsRayQueryParameters3D.create(Vector3(at.x, 1.0, at.z), Vector3(Paddock.DESKS.x - 12.0, 1.0, at.z),
			Actor.LAYER_WORLD)
	t.check(space.intersect_ray(line).is_empty(), "the walk from the car park through the arch is clear")
	var to_desks := Vector2(Paddock.DESKS.x - at.x, Paddock.DESKS.z - at.z).length()
	var seconds := to_desks / me.walk_speed
	t.check(seconds > 10.0 and seconds < 20.0, "the walk to race control's desks takes 10 to 20 seconds (%.1f s)" % seconds)
	var desks := race._map_nodes("race_desk").filter(func(d: Node3D) -> bool:
		return d.global_position.distance_to(Paddock.DESKS) < 20.0)
	t.check(not desks.is_empty(), "race control's desks are at the end of the walk")
	var boards := race._map_nodes("race_board").filter(func(b: Node3D) -> bool: return b.name == "PaddockBoard")
	t.check(boards.size() == 1 or not Look.enabled, "the street's league wall shows the board's times")
	for p: Vector3 in [Vector3(Paddock.ARCH_X - 4.0, 0, -28), Vector3(Paddock.ARCH_X + 6.0, 0, -28), Paddock.ARRIVAL]:
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 30, 0), p + Vector3(0, -1, 0),
				Actor.LAYER_WORLD))
		t.check(not down.is_empty() and down.position.y < 0.2, "nothing stands on the way in at %s" % p)
	var near_road := INF
	for rt: RaceTrack in race.circuits:
		for q: Vector3 in rt.points:
			if q.y < 3.0:
				near_road = minf(near_road, Vector2(q.x, q.z).distance_to(Vector2(-235, -28)))
	t.check(near_road > 30.0, "the paddock keeps clear of every road on the ground (%.0f m)" % near_road)
	race.queue_free()
	await t.frames(2)
	t.check(Raid.is_returning(world, "solo"), "leaving Meridian is remembered")
	var again: Race = world.new_raid()
	t.add_child(again)
	again.start(world, 23, [Loadout.BARE] as Array[String])
	await t.frames(5)
	t.check(again.player.global_position.distance_to(Paddock.RETURN_AT) < 4.0,
			"back within the window: in at the arch")
	again.queue_free()
	Raid.forget_visits()
	await t.frames(2)
