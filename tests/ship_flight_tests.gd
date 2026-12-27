extends RefCounted
## Ships in space (docs/systems/ships.md): `ShipFlight` ported from Kiru
## Gate, the dev-only prototype ship and the space sandbox it flies in, and
## the pilot's stick and camera (`ShipView`).

const ShipView := preload("res://core/player/ship_view.gd")
const Crafting := preload("res://core/progression/crafting.gd")
const DT := 1.0 / 60.0
const TRACKS := "res://tests/data/kiru_tracks.json"


static func run(t: Node) -> void:
	print("Ships: flight in space, the prototype ship and the sandbox")
	_check_kiru(t)
	_check_assisted(t)
	_check_newtonian(t)
	_check_cruise(t)
	_check_boost(t)
	_check_drift(t)
	_check_turning(t)
	_check_same_line(t)
	_check_item(t)
	await _check_atmosphere(t)
	await _check_sandbox(t)


## Steps `flight` for `seconds` on `cmd`, the presses only on the first tick.
static func _fly(flight: ShipFlight, cmd: ActorCommand, seconds: float) -> void:
	for i in roundi(seconds / DT):
		flight.step(cmd, DT)
		cmd.kick_pressed = false
		cmd.visor_pressed = false


## Our flight beside Kiru Gate's own code flying the same keys
## (`tools/ship_flight/kiru_tracks.js`): speed, place, slide and throttle every
## half second.
static func _check_kiru(t: Node) -> void:
	var tracks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TRACKS))
	var flown := kiru_moves()
	t.check(tracks.size() == flown.size() and tracks.size() > 10, "ship: every Kiru Gate manoeuvre is flown (%d)" % tracks.size())
	for name: String in flown:
		var rows: Array = tracks.get(name, [])
		var ours := fly_move(flown[name], rows.size())
		var worst := 0.0
		var at := ""
		for i in rows.size():
			var a: Array = rows[i]
			var b: Array = ours[i]
			var apart := maxf(absf(float(a[1]) - float(b[1])), Vector3(a[2], a[3], a[4]).distance_to(Vector3(b[2], b[3], b[4])))
			apart = maxf(apart, maxf(absf(float(a[5]) - float(b[5])) if float(a[1]) > 1.0 else 0.0, absf(float(a[6]) - float(b[6])) * 100.0))
			if apart > worst:
				worst = apart
				at = "%s against %s" % [b, a]
		t.check(not rows.is_empty() and worst < 1.0, "ship: %s flies as in Kiru Gate (at worst %.2f off, %s)" % [name, worst, at])


## The manoeuvres, by name: the start speed, whether Newtonian, the target
## ahead ([distance, its speed], or none), and the keys at a time and tick.
static func kiru_moves() -> Dictionary:
	return {
		"hands_off": [0.0, false, [], func(_c: ActorCommand, _t: float, _i: int) -> Vector2: return Vector2.ZERO],
		"full_turn": [190.0, false, [], func(c: ActorCommand, _t: float, _i: int) -> Vector2:
			c.move.y = 1.0
			return Vector2.RIGHT],
		"hard_turn_held": [190.0, false, [], func(c: ActorCommand, _t: float, _i: int) -> Vector2:
			c.move.y = 1.0
			return Vector2.RIGHT],
		"diagonal": [190.0, false, [], func(c: ActorCommand, _t: float, _i: int) -> Vector2:
			c.move.y = 1.0
			return Vector2.ONE],
		"ease_out": [190.0, false, [], func(c: ActorCommand, at: float, _i: int) -> Vector2:
			c.move.y = 1.0
			return Vector2(1.0 if at < 1.5 else 0.25 if at < 1.7 else 0.0, 0.0)],
		"strafe": [95.0, false, [], func(c: ActorCommand, at: float, _i: int) -> Vector2:
			c.move.x = 1.0 if at < 1.5 else 0.0
			c.jump = at < 1.5
			return Vector2.ZERO],
		"drift": [190.0, false, [], func(c: ActorCommand, at: float, _i: int) -> Vector2:
			c.move.y = 1.0
			c.dash = at < 1.1
			return Vector2.RIGHT if at < 1.1 else Vector2.ZERO],
		"boost": [0.0, false, [], func(c: ActorCommand, _t: float, _i: int) -> Vector2:
			c.move.y = 1.0
			c.sprint = true
			return Vector2.ZERO],
		"brake": [190.0, false, [], func(c: ActorCommand, at: float, _i: int) -> Vector2:
			c.rig_special_pressed = at < 0.1
			c.move.y = 1.0 if at > 3.0 else 0.0
			return Vector2.ZERO],
		"cruise_turn": [120.0, false, [], func(c: ActorCommand, at: float, i: int) -> Vector2:
			c.visor_pressed = i == 0
			return Vector2.RIGHT if at < 2.0 else Vector2.ZERO],
		"match": [190.0, false, [300.0, 60.0], func(_c: ActorCommand, _t: float, _i: int) -> Vector2: return Vector2.ZERO],
		"close_in": [190.0, false, [450.0, 60.0], func(c: ActorCommand, _t: float, _i: int) -> Vector2:
			c.move.y = 1.0
			return Vector2.ZERO],
		"newtonian": [100.0, true, [], func(c: ActorCommand, at: float, _i: int) -> Vector2:
			c.move = Vector2(1.0 if at >= 1.0 and at < 2.0 else 0.0, 1.0 if at < 1.0 else 0.0)
			c.rig_special_pressed = at > 3.0
			return Vector2(0.5 if at < 2.0 else 0.0, 0.0)],
	}


## Flies one of them for `count` half seconds, a row for each.
static func fly_move(move: Array, count: int) -> Array:
	var f := ShipFlight.new()
	f.velocity = Vector3.FORWARD * float(move[0])
	f.throttle = float(move[0]) / f.top_speed
	f.assisted = not move[1]
	f.braked = false
	var target: Array = move[2]
	var foe := Vector3.FORWARD * (float(target[0]) if not target.is_empty() else 0.0)
	var at := Vector3.ZERO
	var rows := []
	for i in count * 30:
		var cmd := ActorCommand.new()
		var stick: Vector2 = (move[3] as Callable).call(cmd, i * DT, i)
		cmd.aim_dir = f.aim_for(f.basis, stick)
		var around := ShipFlight.Around.new()
		if not target.is_empty():
			foe += Vector3.FORWARD * float(target[1]) * DT
			around.enemies = true
			around.distance = foe.distance_to(at)
			around.pace = target[1]
			around.away = target[1]
			around.target = around.distance < f.match_range
		f.step(cmd, DT, Vector3.ZERO, 0.0, around)
		at += f.velocity * DT
		if (i + 1) % 30 == 0:
			rows.append([(i + 1) * DT, f.velocity.length(), at.x, at.y, at.z,
					rad_to_deg((-f.basis.z).angle_to(f.velocity)) if f.velocity.length() > 0.01 else 0.0, f.throttle])
	return rows


static func _check_assisted(t: Node) -> void:
	var f := ShipFlight.new()
	var cmd := ActorCommand.new()
	_fly(f, cmd, 2.0)
	t.check(f.velocity == Vector3.ZERO, "ship: just boarded it waits, brake on, until asked for speed")
	cmd.move.y = 1.0
	_fly(f, cmd, 3.0)
	t.check(absf(f.velocity.length() - f.top_speed) < 0.5, "ship: full throttle settles at top speed (%.0f m/s)" % f.velocity.length())
	cmd.move.y = 0.0
	_fly(f, cmd, 4.0)
	t.check(absf(f.velocity.length() - f.top_speed * f.turn_best) < 1.0,
			"ship: hands off it keeps its best turning speed (%.0f m/s)" % f.velocity.length())
	cmd.rig_special_pressed = true
	_fly(f, cmd, 0.1)
	cmd.rig_special_pressed = false
	_fly(f, cmd, 4.0)
	t.check(f.velocity.length() < 0.5, "ship: a tap of the brake stops it, and it stays stopped")
	cmd.jump = true
	_fly(f, cmd, 1.5)
	t.check(absf(f.velocity.y - f.top_speed * f.side_share) < 1.0 and absf(f.velocity.z) < 0.5, "ship: braked, it still lifts and strafes")
	cmd.jump = false
	_fly(f, cmd, 2.0)
	# Something in its way, and a practice target that hangs still.
	f = ShipFlight.new()
	f.braked = false
	f.velocity = Vector3.FORWARD * 95.0
	var gone := 0.0
	for i in 600:
		var around := ShipFlight.Around.new()
		around.room = 260.0 - gone
		f.step(cmd, DT, Vector3.ZERO, 0.0, around)
		gone += f.velocity.length() * DT
	t.check(f.velocity.length() < 1.0 and gone < 260.0 - f.clear_gap + 4.0 and gone > 200.0,
			"ship: hands off it stops short of what is in its way (%.0f m short)" % (260.0 - gone))
	f = ShipFlight.new()
	cmd.move.y = 1.0
	gone = 0.0
	for i in 900:
		var around := ShipFlight.Around.new()
		around.target = true
		around.practice = true
		around.distance = 450.0 - gone
		f.step(cmd, DT, Vector3.ZERO, 0.0, around)
		gone += f.velocity.length() * DT
	t.check(absf(450.0 - gone - f.close_practice) < 10.0, "ship: throttle held it settles close behind a practice target (%.0f m)" % (450.0 - gone))
	# Leaning on a wall with the strafing thrusters builds no speed along it.
	f = ShipFlight.new()
	cmd.move = Vector2(1.0, 0.0)
	for i in 180:
		f.step(cmd, DT)
		f.velocity.x = 0.0
		f.bumped()
	t.check(f.velocity.length() < 1.0, "ship: strafing into a wall goes nowhere (%.1f m/s)" % f.velocity.length())


static func _check_newtonian(t: Node) -> void:
	var f := ShipFlight.new()
	var cmd := ActorCommand.new()
	cmd.kick_pressed = true
	cmd.move.y = 1.0
	_fly(f, cmd, 1.0)
	t.check(not f.assisted and absf(f.velocity.length() - f.thrust_accel) < 1.0,
			"ship: Newtonian, a second of thrust adds a second's worth of speed (%.0f m/s)" % f.velocity.length())
	cmd.move.y = 0.0
	var was := f.velocity
	f.basis = Basis(Vector3.UP, PI)
	_fly(f, cmd, 5.0)
	t.check(f.velocity.is_equal_approx(was), "ship: Newtonian, it drifts on however the nose turns")
	cmd.rig_special_pressed = true
	_fly(f, cmd, 1.5)
	t.check(f.velocity == Vector3.ZERO, "ship: the brake stops a drift")


static func _check_cruise(t: Node) -> void:
	for assisted: bool in [true, false]:
		var f := ShipFlight.new()
		f.assisted = assisted
		var cmd := ActorCommand.new()
		cmd.move.y = 1.0
		_fly(f, cmd, 1.0)
		cmd.move.y = 0.0
		cmd.visor_pressed = true
		var held := f.velocity.length()
		_fly(f, cmd, 5.0)
		t.check(f.cruise and held > 40.0 and absf(f.velocity.length() - held) < 1.0,
				"ship: cruise control holds %.0f m/s with the keys let go (%s)" % [held, "assisted" if assisted else "Newtonian"])
		cmd.rig_special_pressed = true
		_fly(f, cmd, 0.1)
		t.check(not f.cruise, "ship: the brake drops cruise control")


static func _check_boost(t: Node) -> void:
	var f := ShipFlight.new()
	var cmd := ActorCommand.new()
	cmd.move.y = 1.0
	cmd.sprint = true
	_fly(f, cmd, 3.2)
	t.check(f.boosting and f.velocity.length() > f.top_speed * f.boost_mult - 1.0,
			"ship: boost reaches %.0f m/s" % f.velocity.length())
	_fly(f, cmd, 0.3)
	t.check(f.boost_locked and not f.boosting, "ship: a full cell lasts about 3.3 s, then locks")
	_fly(f, cmd, 3.0)
	t.check(f.boost_locked and f.boost > f.boost_unlock, "ship: it stays locked while the key is held")
	cmd.sprint = false
	_fly(f, cmd, 0.1)
	cmd.sprint = true
	_fly(f, cmd, 0.1)
	t.check(f.boosting, "ship: let go and refilled past %d, it burns again" % int(f.boost_unlock))


## The drift: the nose swings free, the ship slides on, and let go it kicks
## onto the new heading.
static func _check_drift(t: Node) -> void:
	var f := ShipFlight.new()
	f.velocity = Vector3.FORWARD * 190.0
	f.throttle = 1.0
	var cmd := ActorCommand.new()
	cmd.move.y = 1.0
	cmd.dash = true
	for i in 60:
		cmd.aim_dir = f.aim_for(f.basis, Vector2.RIGHT)
		f.step(cmd, DT)
	t.check(f.drifting and f.velocity.normalized().dot(Vector3.FORWARD) > 0.999 and (-f.basis.z).angle_to(f.velocity) > 1.3
			and absf(f.boost - 76.0) < 1.0, "ship: drifting, it slides on while the nose comes round, on the boost cell")
	cmd.dash = false
	cmd.aim_dir = Vector3.ZERO
	_fly(f, cmd, 0.5)
	t.check((-f.basis.z).angle_to(f.velocity) < 0.1 and f.velocity.length() > 150.0, "ship: let go, it kicks onto the new heading (%.0f m/s)" % f.velocity.length())
	f.velocity = Vector3.FORWARD * 190.0
	cmd.dash = true
	_fly(f, cmd, 5.0)
	t.check(not f.drifting and f.boost_locked, "ship: a drift ends with the cell, which locks")


static func _check_turning(t: Node) -> void:
	var f := ShipFlight.new()
	var cmd := ActorCommand.new()
	var close := true
	for stick: Vector2 in [Vector2.ZERO, Vector2(0.4, -0.7), Vector2(-1.0, 1.0)]:
		var frame := Basis.from_euler(Vector3(0.9, 2.2, -1.4))
		close = close and f.stick_for(frame, f.aim_for(frame, stick)).distance_to(stick) < 0.001
	t.check(close, "ship: the aim carries the stick whole, whichever way the ship is turned")
	# Held off the nose the stick keeps turning it: over the top in a loop.
	var upside_down := false
	var turned := 0.0
	for i in 600:
		cmd.aim_dir = f.aim_for(f.basis, Vector2(0.0, 1.0))
		var nose := -f.basis.z
		f.step(cmd, DT)
		turned += nose.angle_to(-f.basis.z)
		upside_down = upside_down or f.basis.y.y < -0.9
		if turned >= TAU:
			break
	t.check(upside_down and turned >= TAU and absf(f.basis.x.x - 1.0) < 0.01, "ship: it loops all the way over, straight")
	# A fixed aim is turned to and held.
	f = ShipFlight.new()
	cmd.aim_dir = Vector3(1.0, 0.5, 1.0).normalized()
	_fly(f, cmd, 6.0)
	t.check((-f.basis.z).angle_to(cmd.aim_dir) < 0.03, "ship: aimed at a point behind it, it comes round and settles there")
	var at := {}
	for share: float in [0.0, 0.5, 1.0]:
		f.velocity = Vector3.FORWARD * f.top_speed * share
		at[share] = f.turn_at_speed()
	t.check(at[0.5] > at[0.0] and at[0.0] > at[1.0], "ship: it turns best at half speed, worst flat out")
	f = ShipFlight.new()
	cmd.aim_dir = Vector3.FORWARD
	cmd.weapon_ability_pressed = true
	_fly(f, cmd, 0.5)
	var left := f.basis.x.y
	cmd.weapon_ability_pressed = false
	cmd.free_look = true
	_fly(f, cmd, 1.0)
	t.check(left > 0.7 and f.basis.x.y < -0.7, "ship: it rolls left and right")


## Two ships on the same commands fly the same line, to the bit: what a
## client's prediction will rest on.
static func _check_same_line(t: Node) -> void:
	var a := ShipFlight.new()
	var b := ShipFlight.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var from := Vector3.ZERO
	var same := true
	for i in 900:
		var cmd := ActorCommand.new()
		cmd.move = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		cmd.sprint = rng.randf() < 0.5
		cmd.jump = rng.randf() < 0.3
		cmd.kick_pressed = rng.randf() < 0.02
		cmd.visor_pressed = rng.randf() < 0.02
		cmd.dash = rng.randf() < 0.2
		cmd.rig_special_pressed = rng.randf() < 0.05
		cmd.aim_dir = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var sent := ActorCommand.new()
		sent.apply_array(cmd.to_array())
		a.step(sent, DT, from, 600.0)
		b.step(sent, DT, from, 600.0)
		from += a.velocity * DT
		same = same and a.velocity == b.velocity and a.basis == b.basis and a.boost == b.boost
	t.check(same and a.velocity.is_finite(), "ship: the same commands fly the same line")


static func _check_item(t: Node) -> void:
	var ships := ItemDB.all_ids().filter(func(id: String) -> bool: return ItemDB.has_tag(id, "ship"))
	var flight := ShipFlight.new()
	var wrong: Array[String] = []
	for id: String in ships:
		if not (ItemDB.has_tag(id, "vehicle") and ItemDB.has_tag(id, "aircraft") and LaunchScope.held_item(id)):
			wrong.append(id)
		var stats: Dictionary = ItemDB.item_stats(id).get("ship", {})
		for key: String in stats:
			if not key in flight or typeof(flight.get(key)) != typeof(stats[key]):
				wrong.append("%s.%s" % [id, key])
	t.check(not ships.is_empty() and wrong.is_empty(), "ship: every ship is an aircraft the launch holds back, with stats its flight reads %s" % [wrong])
	t.check(not ItemDB.has_tag("ship_prototype", "vendor") and not Crafting.has_recipe("ship_prototype"),
			"ship: the prototype is not sold or crafted")
	var world := Worlds.get_world("space_range")
	t.check(world != null and world.space and world.dev_only and not Worlds.offered("space_range")
			and not "space_range" in Portal.destinations(), "ship: the sandbox is space, and no build offers it")
	t.check(Worlds.all().all(func(w: WorldDef) -> bool: return not w.space), "ship: no world players reach is space")


## Under a sky a ship is the jet: no `ShipFlight`, no hover.
static func _check_atmosphere(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(Worlds.get_world("range"), 7)
	await t.frames(3)
	var ship: Node3D = raid.spawn_vehicle("ship_prototype", Vector3(0.0, 40.0, 60.0), 0.0)
	ship.speed = 40.0
	ship.mount(raid.player)
	raid.player.cmd.move = Vector2(0.0, 1.0)
	await t.frames(40)
	t.check(not ship.in_space() and ship.space_flight.velocity == Vector3.ZERO and ship.speed > 38.0 and ship.speed <= 45.5
			and ship.global_basis.y.dot(Vector3.UP) > 0.999, "ship: in an atmosphere it flies as the jet does (%.0f m/s)" % ship.speed)
	await t._end_raid(raid)


static func _check_sandbox(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(Worlds.get_world("space_range"), 7)
	await t.frames(5)
	var me := raid.player
	t.check(raid.vehicles.size() == 1 and me != null and me.is_on_floor(), "sandbox: you stand on the dock with a ship on its pad")
	if raid.vehicles.is_empty():
		await t._end_raid(raid)
		return
	var ship: Node3D = raid.vehicles[0]
	t.check(ship.global_position.distance_to(Vector3(0.0, 0.0, -5.0)) < 0.35, "sandbox: nothing knocks the ship off its pad (%s)" % ship.global_position)
	ship.global_position.y = 0.5
	await t.frames(90)
	t.check(ship.in_space() and ship.velocity == Vector3.ZERO and absf(ship.global_position.y) < 0.05,
			"sandbox: with nobody aboard the ship settles on its pad and stays put (%.2f m)" % ship.global_position.y)
	t.check(ship.mount(me) and ship.rider == me, "sandbox: you take the stick")
	var controller := PlayerController.new()
	controller.setup(me)
	raid.add_child(controller)
	await t.frames(3)
	var flight: ShipFlight = ship.space_flight
	# Off the pad and away.
	Input.action_press("jump")
	await t.frames(40)
	Input.action_release("jump")
	t.check(ship.global_position.y > 10.0, "sandbox: Space lifts it off the pad (%.0f m)" % ship.global_position.y)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await t.frames(90)
	var wide: float = controller.camera.fov - controller.wanted_base_fov()
	t.check(wide > 8.0 and wide <= controller.ship_view.speed_fov + controller.ship_view.boost_fov + 0.01, "sandbox: boost widens the view, and only so far (%.0f degrees)" % wide)
	Input.action_release("sprint")
	t.check(ship.speed > 100.0, "sandbox: W flies it out (%.0f m/s)" % ship.speed)
	t.check(me.global_position.distance_to(ship.global_position + flight.basis * (ship.seat_offset as Vector3)) < 0.01,
			"sandbox: the pilot stays in the seat")
	# The mouse holds a stick: pulled up, the ship loops, past where a view
	# on foot stops.
	controller.pitch += controller.ship_view.stick_travel
	await t.frames(3)
	t.check(controller.ship_view.stick.distance_to(Vector2(0.0, 1.0)) < 0.05, "sandbox: the mouse's stick stays where it is put")
	var over := false
	for i in 200:
		await t.frames(1)
		over = over or flight.basis.y.y < -0.9
	t.check(over, "sandbox: held up, the ship goes over the top")
	controller.pitch -= controller.ship_view.stick_travel
	Input.action_release("move_forward")
	me.cmd.interact_pressed = true
	Input.action_press("interact")
	await t.frames(2)
	Input.action_release("interact")
	t.check(ship.rider == me, "sandbox: nobody gets off in the middle of nowhere")
	Input.action_press("kick")
	await t.frames(2)
	Input.action_release("kick")
	t.check(not flight.assisted and not me.cmd.kick_pressed, "sandbox: V lets the assist go, and the pilot does not kick")
	flight.assisted = true
	controller.free()
	_let_go(me.cmd)
	# The edge turns it back.
	ship.global_position = Vector3(0.0, 0.0, -2350.0)
	flight.basis = Basis.IDENTITY
	flight.velocity = Vector3.FORWARD * 190.0
	me.cmd.aim_dir = Vector3.FORWARD
	me.cmd.move.y = 1.0
	var furthest := 0.0
	for i in 240:
		await t.frames(1)
		furthest = maxf(furthest, ship.global_position.length())
	t.check(furthest < raid.world.space_radius + 60.0, "sandbox: flat out at the edge, it is held in (%.0f m)" % furthest)
	# There is no falling out of space: down is as good as up.
	flight.velocity = Vector3.ZERO
	ship.global_position = Vector3(0.0, -raid.world.space_radius + 200.0, 0.0)
	await t.frames(5)
	t.check(not me.is_dead and ship.rider == me, "sandbox: flown far below the dock, the pilot lives")
	# A rock is solid.
	var rock: Node3D = raid.map.get_children().filter(func(n: Node) -> bool: return n.is_in_group("space_rock"))[0]
	ship.global_position = rock.global_position + Vector3(0.0, 0.0, 110.0)
	flight.velocity = Vector3.FORWARD * 190.0
	var crashes: int = ship.crash_count
	await t.frames(60)
	t.check(ship.crash_count > crashes and ship.global_position.z > rock.global_position.z, "sandbox: a rock stops it at full speed")
	# Left to itself it stops short of one, and falls in behind a target.
	_let_go(me.cmd)
	ship.global_position = rock.global_position + Vector3(0.0, 0.0, 250.0)
	flight.basis = Basis.IDENTITY
	flight.velocity = Vector3.FORWARD * 95.0
	flight.braked = false
	crashes = ship.crash_count
	await t.frames(420)
	t.check(ship.rider == me and ship.crash_count == crashes and flight.velocity.length() < 1.0 and ship.global_position.z > rock.global_position.z,
			"sandbox: hands off, it stops short of a rock (%.0f m from its middle)" % ship.global_position.distance_to(rock.global_position))
	var drone: Node3D = raid.map.drones[0]
	flight.basis = Basis.looking_at(drone.get_meta("velocity"), Vector3.UP)
	ship.global_position = drone.global_position + flight.basis.z * 200.0
	flight.velocity = -flight.basis.z * 95.0
	await t.frames(20)
	t.check(flight.matching, "sandbox: hands off behind a target, it keeps pace with it")
	# Home over the dock, slow, and off.
	_let_go(me.cmd)
	ship.global_position = Vector3(0.0, 4.0, 0.0)
	flight.velocity = Vector3.ZERO
	flight.basis = Basis.from_euler(Vector3(0.3, 1.0, 0.2))
	await t.frames(2)
	me.cmd.interact_pressed = true
	await t.frames(20)
	t.check(ship.rider == null and me.vehicle == null and me.is_on_floor() and absf(me.global_position.y) < 0.2,
			"sandbox: slow over the dock, you step down onto it")
	me.global_position = Vector3(60.0, -30.0, 0.0)
	await t.frames(30)
	t.check(me.is_on_floor() and me.global_position.y > -0.5, "sandbox: fallen off the dock, you are put back on it")
	var was := drone.global_position
	await t.frames(30)
	t.check(drone.global_position.distance_to(was) > 5.0, "sandbox: the targets drift")
	await t._end_raid(raid)


static func _let_go(cmd: ActorCommand) -> void:
	cmd.clear_one_shots()
	cmd.move = Vector2.ZERO
	cmd.sprint = false
	cmd.jump = false
	cmd.free_look = false
	cmd.aim_dir = Vector3.ZERO
