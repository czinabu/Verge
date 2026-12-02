extends RefCounted
## The `arena_forecourt` checks. The test runner finds this file by itself and
## calls `run(t)`.
##
## The Pit's forecourt (Caleb's call: walk in to the event): everyone arrives
## in the car park outside, walks a clear line past the ticket windows and
## the fan square to the turnstiles, and up a ramp through the rim to the
## top tier. Anyone back within the return window lands at the turnstiles.

const Forecourt := preload("res://core/arena/forecourt.gd")


static func run(t: Node) -> void:
	print("Arena: the forecourt, the walk in and the way back")
	Raid.forget_visits()
	var V := Arena.ArenaVenue
	var arena: Arena = await t._quick_arena(["ana"])
	var map := arena.map
	var me: Actor = arena.players[0].actor
	t.check(me.global_position.z > Forecourt.PARK_Z.x and me.global_position.z < Forecourt.PARK_Z.y
			and not V.in_bounds(me.global_position) and is_zero_approx(me.cmd.yaw),
			"you arrive in the car park outside, facing the bowl")
	var space := map.get_world_3d().direct_space_state
	var walk := PhysicsRayQueryParameters3D.create(Vector3(0, 1.0, Forecourt.ARRIVAL_Z),
			Vector3(0, 1.0, Forecourt.RAMP_FOOT_Z + 0.5), Actor.LAYER_WORLD)
	t.check(space.intersect_ray(walk).is_empty(), "the walk from the car park to the ramp is clear")
	var metres := Forecourt.ARRIVAL_Z - Forecourt.RAMP_FOOT_Z + Vector2(Forecourt.RAMP_FOOT_Z - V.OUTER_RADIUS, 6.8).length()
	var seconds := metres / me.walk_speed
	t.check(seconds > 10.0 and seconds < 20.0, "the walk in takes 10 to 20 seconds (%.1f s)" % seconds)
	var top_y: float = V.WALL_HEIGHT - 0.6 + (V.STAND_TIERS - 1) * V.TIER_RISE
	var landed := true
	for k in 9:
		var z := lerpf(Forecourt.RAMP_FOOT_Z - 0.5, V.OUTER_RADIUS - 0.4, k / 8.0)
		var want := top_y * (Forecourt.RAMP_FOOT_Z - z) / (Forecourt.RAMP_FOOT_Z - (V.OUTER_RADIUS - 0.2))
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 20, z), Vector3(0, -2, z),
				Actor.LAYER_WORLD))
		if down.is_empty() or absf(down.position.y - want) > 0.35:
			landed = false
	t.check(landed, "a ramp climbs from the turnstiles to the top tier")
	var through := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, top_y + 1.5, V.OUTER_RADIUS + 3.0),
			Vector3(0, top_y + 1.5, V.OUTER_RADIUS - 4.0), Actor.LAYER_WORLD))
	t.check(through.is_empty(), "the rim is open where the ramp comes in")
	var tier := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 20, V.OUTER_RADIUS - 2.0),
			Vector3(0, -2, V.OUTER_RADIUS - 2.0), Actor.LAYER_WORLD))
	t.check(not tier.is_empty() and absf(tier.position.y - top_y) < 0.1, "the ramp lands on the top tier's floor")

	var windows := arena._map_nodes("arena_booth")
	var kinds := {}
	for w in windows:
		kinds[str(w.get_meta("kind", ""))] = int(kinds.get(str(w.get_meta("kind", "")), 0)) + 1
	t.check(int(kinds.get("tickets", 0)) >= 2 and int(kinds.get("bets", 0)) >= 2
			and int(kinds.get("", 0)) == V.BOOTHS, "ticket and betting windows outside, and the bookmakers stay in the stands")
	var outside := windows.filter(func(w: Node3D) -> bool: return str(w.get_meta("kind", "")) != "")
	var placed := not outside.is_empty()
	for w: Node3D in outside:
		if w.get_node_or_null("Screen") == null or V.in_bounds(w.global_position) or w.global_position.y > 0.5:
			placed = false
	t.check(placed, "every window outside has a screen and stands on the forecourt")
	var faces := arena._map_nodes("arena_board")
	t.check(faces.size() == V.BOARD_FACES + 1, "the big screen over the gate shows the board too")
	t.check(arena._map_nodes("spawn_return").size() >= 2 and arena._map_nodes("arena_seat").size() >= 8,
			"the map has return spots by the turnstiles and seats in the stands")

	# The way back: a player who was here a moment ago lands by the gate.
	t.check(not Raid.is_returning(arena.world, "zed"), "someone new is not coming back")
	var first := arena.add_player(["blade_scrap"], {}, "ana", "ana")
	t.check(not Raid.is_returning(arena.world, "ana"), "a first visit is not a return")
	arena._remove_actor(first)
	t.check(Raid.is_returning(arena.world, "ana"), "leaving is remembered")
	var again := arena.add_player(["blade_scrap"], {}, "ana", "ana")
	t.check(again.global_position.z < Forecourt.RETURN_Z + 5.0 and again.global_position.z > Forecourt.RETURN_Z - 5.0,
			"back within the window: in at the turnstiles, not the car park")
	var other := arena.add_player(["blade_scrap"], {}, "zed", "zed")
	t.check(other.global_position.z > Forecourt.PARK_Z.x, "a first visit still starts in the car park")
	var short := Arena.ArenaVenue.new()
	short.return_window = 0.0
	t.check(not Raid.is_returning(short, "ana"), "a world with no return window never takes a short cut")
	other.global_position = Vector3(0, -30, 400)
	await t.frames(2)
	t.check(other.global_position.y > -1.0, "anyone who falls off the edge is put back in the car park")
	arena.queue_free()
	Raid.forget_visits()
	await t.frames(2)
