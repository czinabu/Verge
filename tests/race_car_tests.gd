extends RefCounted
## The Circuit class's cars (DESIGN.md section 9, Caleb's go-ahead): the
## Kestrel, a light open-wheeler that wins in the corners, and the Bastion,
## a heavy grand tourer that wins on the straights and holds fast bends on
## its downforce. They drive, never roll, keep their driver in a smash, and
## belong to the track: nobody stores or buys one. `-- --groups race_car`.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const StashRules := preload("res://core/account/stash_rules.gd")
const ShopDB := preload("res://core/economy/shop_db.gd")


static func _box(parent: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	col.shape.size = size
	body.add_child(col)
	parent.add_child(body)
	body.position = at


static func _car(t: Node, arena: Node3D, id: String, at: Vector3) -> Array:
	var car = VehicleScript.new()
	car.setup(id)
	arena.add_child(car)
	car.position = at
	var driver := Actor.new()
	arena.add_child(driver)
	driver.position = at + Vector3(3, 0, 0)
	await t.frames(5)
	driver.protected_left = 0.0
	driver.health.max_health = 5000.0
	driver.health.health = 5000.0
	car.mount(driver)
	return [car, driver]


## Flat out from a standstill for `ticks`: the seconds to `mark` m/s (INF if
## never) and the top speed seen.
static func _run(t: Node, car: Node3D, driver: Actor, ticks: int, mark: float) -> Array:
	driver.cmd.move = Vector2(0, 1)
	driver.cmd.sprint = true
	var reached := INF
	var top := 0.0
	for i in ticks:
		await t.frames(1)
		top = maxf(top, car.speed)
		if reached == INF and car.speed >= mark:
			reached = i / float(Engine.physics_ticks_per_second)
	driver.cmd.move = Vector2.ZERO
	driver.cmd.sprint = false
	return [reached, top]


static func run(t: Node) -> void:
	print("Vehicles: Circuit cars")
	# They are the track's: never stored, sold or offered at launch.
	for id: String in ["car_kestrel", "car_bastion"]:
		t.check(ItemDB.has_tag(id, "vehicle") and ItemDB.has_tag(id, "car") and not StashRules.storable(id)
				and not ItemDB.has_tag(id, "vendor") and "car" in LaunchScope.HELD_TAGS,
				"%s is a track's car: never stored, sold or offered at launch" % id)

	# Each wears its own body: four wheels on the ground, the front pair
	# steering, and a wheel the driver's hands are on.
	for pair: Array in [["car_kestrel", "dart"], ["car_bastion", "tourer"]]:
		var shown = VehicleScript.new()
		shown.setup(pair[0])
		var model: Node3D = shown.build_visual()
		var wheels := model.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Wheel"))
		var steering := wheels.filter(func(n: Node) -> bool: return bool(n.get_meta("steers", false)))
		var turner := model.get_node_or_null("SteerWheel")
		var low := wheels.all(func(n: Node) -> bool:
			return absf((n as Node3D).position.y - float(n.get_meta("radius", 0.0))) < 0.01)
		t.check(str(model.get_meta("body", "")) == pair[1] and wheels.size() == 4 and steering.size() == 2 and low
				and turner != null and bool(turner.get_meta("grips", false)),
				"%s is a %s on four wheels, two steering, the driver's hands on its wheel" % [pair[0], pair[1]])
		model.free()
		shown.free()

	var raid: Raid = await t._new_raid(86, false)
	var arena := Node3D.new()
	raid.add_child(arena)
	arena.position = Vector3(0, 3200, 0)
	_box(arena, Vector3(1400, 1, 1400), Vector3(0, -0.5, 0))

	# Flat out: the Kestrel gets going sooner, the Bastion goes faster.
	var k: Array = await _car(t, arena, "car_kestrel", Vector3(-20, 0.3, 600))
	var b: Array = await _car(t, arena, "car_bastion", Vector3(20, 0.3, 600))
	var kestrel = k[0]
	var bastion = b[0]
	var kr: Array = await _run(t, kestrel, k[1], 60 * 9, 25.0)
	var br: Array = await _run(t, bastion, b[1], 60 * 9, 25.0)
	t.check(kr[0] < br[0], "the Kestrel reaches 25 m/s first (%.1f s against %.1f s)" % [kr[0], br[0]])
	t.check(br[1] > kr[1] + 1.5 and br[1] > 40.0,
			"the Bastion is quicker flat out (%.1f m/s against %.1f m/s)" % [br[1], kr[1]])

	# In the corners: the Kestrel turns tighter slow, and the Bastion's
	# downforce gives it back turn as the speed rises.
	t.check(kestrel.turn_rate_at(10.0) > bastion.turn_rate_at(10.0)
			and bastion.turn_rate_at(bastion.boost_speed) > bastion.turn_rate_at(10.0) * 1.08
			and is_equal_approx(kestrel.turn_rate_at(kestrel.boost_speed), kestrel.turn_rate_at(10.0)),
			"downforce turns the Bastion harder the faster it goes (%.2f to %.2f rad/s); the Kestrel has none"
			% [bastion.turn_rate_at(10.0), bastion.turn_rate_at(bastion.boost_speed)])
	var fast_bend := RaceDriver.corner_speed(bastion, 60.0, 1.0)
	t.check(fast_bend > 60.0 * bastion.turn_rate and absf(fast_bend - 60.0 * bastion.turn_rate_at(fast_bend)) < 0.05,
			"the AI's corner speed counts the downforce (%.1f m/s round a 60 m bend)" % fast_bend)

	# Full lock at speed: it slews round, never rolls over.
	var worst_roll := 0.0
	var turned := 0.0
	var start_heading: float = bastion.heading
	bastion.speed = bastion.max_speed
	b[1].cmd.move = Vector2(1, 1)
	for i in 120:
		await t.frames(1)
		worst_roll = maxf(worst_roll, absf(bastion.lean))
	turned = absf(bastion.heading - start_heading)
	b[1].cmd.move = Vector2.ZERO
	t.check(turned > 2.0 and worst_roll < 0.08,
			"full lock at speed turns it (%.1f rad) and it stays flat (%.2f rad of roll)" % [turned, worst_roll])
	kestrel.dismount_all()
	bastion.dismount_all()

	# Into a wall at speed: a crash, felt and hurting, but a car keeps its
	# driver in the seat.
	_box(arena, Vector3(20, 4, 1), Vector3(200, 2, -60))
	var smash: Array = await _car(t, arena, "car_kestrel", Vector3(200, 0.3, 0))
	var car = smash[0]
	var driver: Actor = smash[1]
	await t.frames(20)
	driver.cmd.move = Vector2(0, 1)
	driver.cmd.sprint = true
	car.speed = car.boost_speed
	await t.frames(3)
	var crashes: int = car.crash_count
	var before := driver.health.health
	for i in 180:
		await t.frames(1)
		if car.position.z < -50.0 and absf(car.speed) < 6.0:
			break
	driver.cmd.move = Vector2.ZERO
	driver.cmd.sprint = false
	await t.frames(5)
	t.check(car.crash_count > crashes and driver.health.health < before,
			"a car into a wall at %.0f m/s crashes and hurts its driver (%.0f to %.0f)" % [car.boost_speed, before, driver.health.health])
	t.check(driver.vehicle == car and car.rider == driver, "and the driver stays in the seat")
	car.dismount_all()
	await t._end_raid(raid)
