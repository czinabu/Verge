extends RefCounted
## The Comet (`bike_comet`), the road-racing motorbike: its data is all read,
## it wears its own body and fits its rider, it is the fastest ground machine
## on a road or a floor, loses that on rough ground (`Vehicle.rough_speed`,
## `WorldDef.on_road`), turns wide and cannot climb a steep bank, fits on the
## watch, and is found parked at Ashfront's strongpoints. The runner finds
## this file by itself.

const ID := "bike_comet"
const ContentLint := preload("res://tests/content_lint_tests.gd")
const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const VehicleModel := preload("res://core/vehicle/vehicle_model.gd")
const Economy := preload("res://core/economy/economy.gd")
const AshfrontMap := preload("res://worlds/ashfront/map.gd")


## A world whose open ground is all road, or has none.
class RoadWorld extends WorldDef:
	var road := false

	func on_road(_pos: Vector3) -> bool:
		return road


static func run(t: Node) -> void:
	print("Comet: the road bike")
	_check_data(t)
	_check_body(t)
	await _check_range(t)
	await _check_floor(t)
	await _check_rough(t)
	await _check_banks(t)
	await _check_ashfront(t)


static func _check_data(t: Node) -> void:
	t.check(ItemDB.has_item(ID) and ItemDB.has_tag(ID, "vehicle"), "ItemDB knows the Comet, as a vehicle")
	var probes := ContentLint._probes()
	var problems := ContentLint.item_problems_of(ID, ItemDB.get_item(ID).tags, ItemDB.item_stats(ID), probes)
	problems.append_array(ContentLint.vehicle_problems_of(ID, ItemDB.item_stats(ID), probes))
	t.check(problems.is_empty(), "every stat of it is read by something %s" % [problems])
	var was: bool = LaunchScope.on
	LaunchScope.on = true
	t.check(not LaunchScope.holds_item(ID), "the first release does not hold it back")
	LaunchScope.on = was
	var sold: Array[String] = []
	for shop: String in ["armory", "outfitter", "garage", Economy.BLACK_MARKET]:
		sold.append_array(Economy.stock(shop))
	t.check(ID not in sold, "no shop sells it: it is found, like the Raider")


static func _check_body(t: Node) -> void:
	var bike = VehicleScript.new()
	bike.setup(ID)
	t.check(bike.body == "racer", "it wears the racer body")
	var model: Node3D = bike.build_visual()
	if ResourceLoader.exists(VehicleModel.RACER):
		var steer := model.get_node_or_null("Steer") as Node3D
		t.check(steer != null and steer.get_node_or_null("WheelFront/Spin") != null
				and model.get_node_or_null("WheelBack/Spin") != null, "its front end steers and both wheels spin")
		t.check(bike.grip_points == VehicleModel.RACER_GRIPS, "the rider's hands go on its own bars")
	model.free()
	bike.free()
	var toy: Node3D = VehicleScript.toy_model(ID)
	t.check(toy != null and not toy.find_children("*", "MeshInstance3D", true, false).is_empty(),
			"it has a toy for the watch")
	if toy != null:
		toy.free()


static func _check_range(t: Node) -> void:
	var world := Worlds.get_world("range")
	var raid := world.new_raid()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(world, 7)
	await t.frames(5)
	var rides := raid.vehicles.filter(func(v: Node3D) -> bool: return v.get("item_id") == ID)
	t.check(rides.size() == 1, "it is parked in a bay of the range's vehicle row")
	if not rides.is_empty():
		var ride: Node3D = rides[0]
		var me := raid.player
		me.global_position = ride.global_position + Vector3(2, 0, 0)
		await t.frames(2)
		t.check(ride.call("mount", me) and ride.get("rider") == me, "it takes a rider")
		var from := ride.global_position
		me.cmd.move = Vector2(0, 1)
		var moved: bool = await t._wait_until(func() -> bool:
			return ride.global_position.distance_to(from) > 1.0, 240)
		me.cmd.move = Vector2.ZERO
		t.check(moved, "and drives (%.1f m)" % ride.global_position.distance_to(from))
		ride.call("dismount")
	await t._end_raid(raid)


## A ridden bike of `id` at `at` under `parent`.
static func _ridden(t: Node, parent: Node3D, id: String, at: Vector3) -> Node3D:
	var bike: Node3D = VehicleScript.new()
	bike.setup(id)
	parent.add_child(bike)
	bike.position = at
	var rider := Actor.new()
	parent.add_child(rider)
	rider.position = at + Vector3(2, 0, 0)
	await t.frames(10)
	bike.mount(rider)
	return bike


## The speed it holds after `ticks` of full throttle.
static func _run_up(t: Node, bike: Node3D, ticks := 240, boost := false) -> float:
	bike.rider.cmd.move = Vector2(0, 1)
	bike.rider.cmd.sprint = boost
	await t.frames(ticks)
	bike.rider.cmd.sprint = false
	return bike.speed


static func _check_floor(t: Node) -> void:
	var arena: Node3D = t._vehicle_arena()
	var speeds := {}
	var turned := {}
	var lane := -30.0
	for id: String in ["bike_scrapper", "bike_raider", ID]:
		var bike: Node3D = await _ridden(t, arena, id, Vector3(lane, 0.3, 180))
		lane += 15.0
		speeds[id] = await _run_up(t, bike)
		var heading: float = bike.heading
		bike.rider.cmd.move = Vector2(-1, 1)
		await t.frames(40)
		turned[id] = absf(bike.heading - heading)
		bike.rider.queue_free()
		bike.queue_free()
		await t.frames(2)
	t.check(speeds[ID] > speeds["bike_raider"] + 2.0 and speeds[ID] > speeds["bike_scrapper"] + 4.0,
			"on a smooth floor it is the fastest of the three bikes %s" % [speeds])
	t.check(turned[ID] < turned["bike_scrapper"] * 0.8, "and turns wider than the Scrapper %s" % [turned])
	arena.queue_free()
	await t.frames(2)


static func _check_rough(t: Node) -> void:
	var field := Terrain.new()
	field.side = 101
	field.shape(func(_x: float, _z: float) -> float: return 0.0)
	field.build_solid()
	t.add_child(field)
	field.position = Vector3(0, 0, 3000)
	var world := RoadWorld.new()
	var comet: Node3D = await _ridden(t, field, ID, Vector3(0, 0.3, 180))
	comet._world = world
	var rough: float = await _run_up(t, comet)
	world.road = true
	var road: float = await _run_up(t, comet, 150)
	var scrapper: Node3D = await _ridden(t, field, "bike_scrapper", Vector3(20, 0.3, 180))
	scrapper._world = world
	world.road = false
	var other: float = await _run_up(t, scrapper)
	t.check(road > comet.max_speed - 1.0, "on a road it keeps its speed (%.1f)" % road)
	t.check(rough < other - 1.0, "off the road the Scrapper is faster (%.1f against %.1f)" % [other, rough])
	field.queue_free()
	await t.frames(2)


static func _check_banks(t: Node) -> void:
	var arena: Node3D = t._vehicle_arena()
	var climbed := {}
	for row: Array in [[ID, 20.0], [ID, 30.0], ["bike_scrapper", 30.0]]:
		var angle := deg_to_rad(row[1])
		var bank := StaticBody3D.new()
		bank.collision_layer = Actor.LAYER_WORLD
		var shape := BoxShape3D.new()
		shape.size = Vector3(12, 0.4, 20)
		var col := CollisionShape3D.new()
		col.shape = shape
		bank.add_child(col)
		bank.position = Vector3(0, 10.0 * sin(angle) - 0.2 * cos(angle), -10.0 * cos(angle))
		bank.basis = Basis(Vector3.RIGHT, angle)
		arena.add_child(bank)
		var bike: Node3D = await _ridden(t, arena, row[0], Vector3(0, 0.3, 8))
		var highest := 0.0
		bike.rider.cmd.move = Vector2(0, 1)
		for i in 150:
			await t.frames(1)
			highest = maxf(highest, bike.position.y)
		climbed["%s at %d" % row] = snappedf(highest, 0.1)
		bike.rider.queue_free()
		bike.queue_free()
		bank.queue_free()
		await t.frames(2)
	t.check(climbed["bike_comet at 20"] > 4.0, "it climbs a gentle bank %s" % [climbed])
	t.check(climbed["bike_comet at 30"] < 2.0 and climbed["bike_scrapper at 30"] > 4.0,
			"a bank over 25 degrees stops it, and not the Scrapper")
	arena.queue_free()
	await t.frames(2)


static func _check_ashfront(t: Node) -> void:
	var world := Worlds.get_world("ashfront")
	var rolled := {}
	for row: Dictionary in world.get_script().get_script_constant_map()["VEHICLE_SITE_TABLE"]:
		rolled[row["id"]] = row["weight"]
	t.check(ID in rolled and rolled[ID] < rolled["bike_scrapper"], "Ashfront parks one at a strongpoint now and then")
	var raid := world.new_raid()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(world, 77)
	var field: Terrain = raid.map.get("terrain")
	var on := true
	var steepest := 0.0
	for road: Array in AshfrontMap.ROADS:
		for i in road.size() - 1:
			var from: Vector2 = road[i]
			var to: Vector2 = road[i + 1]
			var steps := int(from.distance_to(to) / 4.0)
			for s in steps:
				var a := from.lerp(to, float(s) / steps)
				var b := from.lerp(to, float(s + 1) / steps)
				on = on and world.on_road(Vector3(a.x, 0, a.y))
				var rise := absf(field.height_at(b.x, b.y) - field.height_at(a.x, a.y))
				steepest = maxf(steepest, rad_to_deg(atan2(rise, a.distance_to(b))))
	t.check(on and not world.on_road(Vector3(0, 0, 100)), "Ashfront's supply roads count as road, its open field does not")
	t.check(steepest < float(ItemDB.item_stats(ID)["max_slope"]),
			"and the Comet can climb every stretch of them (steepest %.1f degrees)" % steepest)
	await t._end_raid(raid)
