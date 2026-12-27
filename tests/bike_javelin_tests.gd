extends RefCounted
## The Javelin (`bike_javelin`), the solo hoverbike: its data is all read, it
## wears its own body, floats and fits a rider who lies along it. On open
## ground with no road it is the fastest machine; it turns far wider than the
## Raider and no vehicle is easier to wreck. It is found parked at Ashfront's
## strongpoints. The runner finds this file by itself.

const ID := "bike_javelin"
const ContentLint := preload("res://tests/content_lint_tests.gd")
const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const VehicleModel := preload("res://core/vehicle/vehicle_model.gd")
const Economy := preload("res://core/economy/economy.gd")
const BIKES: Array[String] = ["bike_scrapper", "bike_raider", "bike_comet", "bike_outrider", "bike_husky", ID]


static func run(t: Node) -> void:
	print("Javelin: the solo hoverbike")
	_check_data(t)
	await _check_body(t)
	await _check_range(t)
	await _check_open_ground(t)
	await _check_length(t)
	_check_ashfront(t)


static func _check_data(t: Node) -> void:
	t.check(ItemDB.has_item(ID) and ItemDB.has_tag(ID, "vehicle") and ItemDB.has_tag(ID, "hover"),
			"ItemDB knows the Javelin, as a hover vehicle")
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
	t.check(ID not in sold, "no shop sells it: it is found")
	var health := {}
	for id in ItemDB.all_ids():
		var most := float(ItemDB.item_stats(id).get("max_health", 0.0)) if ItemDB.has_tag(id, "vehicle") else 0.0
		if most > 0.0:
			health[id] = most
	t.check(health.keys().all(func(id: String) -> bool: return id == ID or health[id] > health[ID]),
			"no vehicle is easier to wreck (%d health)" % health[ID])


static func _check_body(t: Node) -> void:
	var arena: Node3D = t._vehicle_arena()
	var ride: Node3D = await _ridden(t, arena, ID, Vector3(0, 0.3, 100))
	var model: Node3D = ride.get_node("Model")
	t.check(ride.body == "needle" and ride.seats.is_empty() and ride.cargo_points.is_empty(),
			"it wears the needle body, with no second seat and no crate")
	if ResourceLoader.exists(VehicleModel.NEEDLE):
		t.check(ride.grip_points == VehicleModel.NEEDLE_GRIPS and ride.grip_points == ItemDB.item_stats(ID).grip_points,
				"the rider's hands go on its own bars")
		var low: float = t._lowest_point(model) - ride.global_position.y
		t.check(low > 0.15 and low < 0.4, "it floats with daylight under its pads (%.2f m)" % low)
		ride.set_physics_process(false)
		for i in 30:
			ride.speed = 10.0
			ride.heading -= 0.02
			ride.rotation.y = ride.heading
			await t.frames(1)
		var bars := (model.get_node("Steer") as Node3D).basis.get_euler().y
		var turned := [model.get_node("Fin0"), model.get_node("Fin1")].map(
				func(fin: Node3D) -> float: return fin.basis.get_euler().y)
		t.check(bars < -0.05 and turned.all(func(a: float) -> bool: return a < -0.05),
				"turning right turns its bars and both its vanes that way (%.2f, %s)" % [bars, turned])
	arena.queue_free()
	await t.frames(2)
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


## Every bike side by side on open ground (`Terrain`) with no road and no
## snow: the speed each holds, flat out and boosting, then how far it turns
## in a second.
static func _check_open_ground(t: Node) -> void:
	var field := Terrain.new()
	field.side = 201
	field.shape(func(_x: float, _z: float) -> float: return 0.0)
	field.build_solid()
	t.add_child(field)
	field.position = Vector3(0, 0, 3000)
	var world := WorldDef.new()
	var bikes := {}
	for i in BIKES.size():
		var bike: Node3D = await _ridden(t, field, BIKES[i], Vector3(-60.0 + i * 24.0, 0.3, 190))
		bike._world = world
		bike.rider.cmd.move = Vector2(0, 1)
		bikes[BIKES[i]] = bike
	await t.frames(200)
	var cruise := {}
	var boost := {}
	var turned := {}
	for id: String in bikes:
		cruise[id] = snappedf(bikes[id].speed, 0.1)
		bikes[id].rider.cmd.sprint = true
	await t.frames(100)
	for id: String in bikes:
		boost[id] = snappedf(bikes[id].speed, 0.1)
		bikes[id].rider.cmd.sprint = false
		bikes[id].rider.cmd.move = Vector2(-1, 1)
		turned[id] = bikes[id].heading
	await t.frames(60)
	for id: String in bikes:
		turned[id] = snappedf(absf(bikes[id].heading - turned[id]), 0.01)
	print("  cruise %s\n  boost %s\n  turned %s" % [cruise, boost, turned])
	t.check(cruise[ID] > 27.5 and boost[ID] > 37.0, "it cruises at 28 m/s and boosts to 38 (%.1f, %.1f)" % [cruise[ID], boost[ID]])
	t.check(BIKES.all(func(id: String) -> bool: return id == ID or (cruise[id] < cruise[ID] - 1.5 and boost[id] < boost[ID] - 2.0)),
			"on open ground with no road nothing keeps up with it")
	t.check(turned[ID] < turned["bike_raider"] * 0.7, "and it turns far wider than the Raider (%.2f against %.2f rad)" % [
			turned[ID], turned["bike_raider"]])
	field.queue_free()
	await t.frames(2)


## Its cushion is as long as the machine, so its nose stops short of a wall;
## and a shot strikes the thin hull, not the air beside it.
static func _check_length(t: Node) -> void:
	var arena: Node3D = t._vehicle_arena()
	var ride: Node3D = await _ridden(t, arena, ID, Vector3(0, 0.3, 100))
	var cushion: CapsuleShape3D = null
	for node in ride.get_children():
		if node is CollisionShape3D and (node as CollisionShape3D).shape is CapsuleShape3D:
			cushion = (node as CollisionShape3D).shape
	t.check(cushion != null and is_equal_approx(cushion.height, ride.body_size.z) and ride.body_size.z > 2.5,
			"its cushion runs the length of the hull (%.1f m)" % (cushion.height if cushion else 0.0))
	var struck := func(at: Vector3) -> bool:
		var from: Vector3 = ride.to_global(at + Vector3(0, 0, -6))
		return not ride.hull_hit(from, ride.to_global(at + Vector3(0, 0, 6))).is_empty()
	t.check(struck.call(Vector3(0, 0.7, 0)) and struck.call(Vector3(0.19, 1.0, 0)) and not struck.call(Vector3(0.3, 0.7, 0)),
			"from ahead a shot strikes its hull and its engine, and passes beside them")
	arena.queue_free()
	await t.frames(2)


static func _check_ashfront(t: Node) -> void:
	var world := Worlds.get_world("ashfront")
	var rolled := {}
	for row: Dictionary in world.get_script().get_script_constant_map()["VEHICLE_SITE_TABLE"]:
		rolled[row["id"]] = row["weight"]
	t.check(ID in rolled and rolled[ID] < rolled["bike_raider"], "Ashfront parks one at a strongpoint now and then")
