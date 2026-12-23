extends RefCounted
## Ships in space (docs/systems/ships.md): `ShipFlight` ported from Neon
## Trench, the dev-only prototype ship and the space sandbox it flies in, and
## the pilot's stick and camera (`ShipView`).

const ShipView := preload("res://core/player/ship_view.gd")
const Crafting := preload("res://core/progression/crafting.gd")
const DT := 1.0 / 60.0


static func run(t: Node) -> void:
	print("Ships: flight in space, the prototype ship and the sandbox")
	_check_assisted(t)
	_check_newtonian(t)
	_check_cruise(t)
	_check_boost(t)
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


static func _check_assisted(t: Node) -> void:
	var f := ShipFlight.new()
	var cmd := ActorCommand.new()
	cmd.move.y = 1.0
	_fly(f, cmd, 4.0)
	t.check(absf(f.velocity.length() - f.top_speed) < 0.5 and f.velocity.normalized().dot(Vector3.FORWARD) > 0.999,
			"ship: full throttle settles at top speed along the nose (%.0f m/s)" % f.velocity.length())
	f.basis = Basis(Vector3.UP, PI * 0.5)
	_fly(f, cmd, 3.0)
	t.check(f.velocity.normalized().dot(Vector3.LEFT) > 0.999, "ship: assisted, the velocity swings round to the new nose")
	cmd.move.y = 0.0
	_fly(f, cmd, 4.0)
	t.check(f.velocity.length() < 0.5, "ship: assisted, hands off coasts to a stop")
	cmd.move = Vector2(1.0, 0.0)
	cmd.jump = true
	_fly(f, cmd, 3.0)
	var local := f.basis.inverse() * f.velocity
	t.check(absf(local.x - f.top_speed * f.strafe_share) < 1.0 and absf(local.y - local.x) < 1.0 and absf(local.z) < 1.0,
			"ship: it strafes and lifts at %.0f%% of top speed" % (f.strafe_share * 100.0))
	cmd.move = Vector2(0.0, -1.0)
	cmd.jump = false
	_fly(f, cmd, 4.0)
	t.check(absf((f.basis.inverse() * f.velocity).z - f.top_speed * f.reverse_share) < 0.5, "ship: it backs up slower")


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
	t.check(wide > 8.0 and wide <= controller.ship_view.boost_fov + 0.01, "sandbox: boost widens the view, and only so far (%.0f degrees)" % wide)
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
	# A rock is solid.
	var rock: Node3D = raid.map.get_children().filter(func(n: Node) -> bool: return n.is_in_group("space_rock"))[0]
	ship.global_position = rock.global_position + Vector3(0.0, 0.0, 110.0)
	flight.velocity = Vector3.FORWARD * 190.0
	var crashes: int = ship.crash_count
	await t.frames(60)
	t.check(ship.crash_count > crashes and ship.global_position.z > rock.global_position.z, "sandbox: a rock stops it at full speed")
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
	var drone: Node3D = raid.map.drones[0]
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
