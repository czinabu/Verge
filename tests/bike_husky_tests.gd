extends RefCounted
## The Husky (`bike_husky`), the snow bike: its data is all read, it wears its
## own body on a ski and a track, and fits its rider. On snow and ice it keeps
## its grip and its speed (`Vehicle.snow_grip`, `WorldDef.on_snow`) where the
## Scrapper slides; on dry ground it is the slowest bike (`Vehicle.dry_speed`).
## Frostline parks one in three places. The runner finds this file by itself.

const ID := "bike_husky"
const ContentLint := preload("res://tests/content_lint_tests.gd")
const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const VehicleModel := preload("res://core/vehicle/vehicle_model.gd")
const Economy := preload("res://core/economy/economy.gd")
const FrostMap := preload("res://worlds/frostline/map.gd")


## A world of one surface: dry, or snow of some grip.
class SnowWorld extends WorldDef:
	func _init(grip := 1.0, snow := false) -> void:
		planet_grip = grip
		planet_snow = snow


static func run(t: Node) -> void:
	print("Husky: the snow bike")
	_check_data(t)
	_check_worlds(t)
	await _check_body(t)
	await _check_range(t)
	await _check_ground(t)
	await _check_frostline(t)


static func _check_data(t: Node) -> void:
	t.check(ItemDB.has_item(ID) and ItemDB.has_tag(ID, "vehicle"), "ItemDB knows the Husky, as a vehicle")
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


## Which worlds count as snow.
static func _check_worlds(t: Node) -> void:
	var frost := Worlds.get_world("frostline")
	var hall := FrostMap.engine_frame() * Vector3(0.0, FrostMap.HALL_FLOOR + 1.0, 0.0)
	t.check(frost.on_snow(Vector3(FrostMap.centre(100.0) + 20.0, FrostMap.floor_at(100.0), 100.0))
			and frost.on_snow(Vector3(FrostMap.centre(FrostMap.LAKE_Z), FrostMap.floor_at(FrostMap.LAKE_Z), FrostMap.LAKE_Z)),
			"Frostline's valley and its frozen lake are snow and ice")
	t.check(not frost.on_snow(hall), "the Engine's floor inside is not")
	var dry := true
	for id: String in ["ashfront", "dunes", "marsh", "rift", "meridian", "range"]:
		var world := Worlds.get_world(id)
		dry = dry and (world == null or not world.on_snow(Vector3.ZERO))
	t.check(dry, "no other world's ground is")


static func _check_body(t: Node) -> void:
	var bike = VehicleScript.new()
	bike.setup(ID)
	t.check(bike.body == "sled", "it wears the sled body")
	bike.free()
	if ResourceLoader.exists(VehicleModel.SLED):
		var arena: Node3D = t._vehicle_arena()
		var ride: Node3D = await _ridden(t, arena, ID, Vector3(0, 0.3, 100))
		var model: Node3D = ride.get_node("Model")
		t.check(ride.grip_points == VehicleModel.SLED_GRIPS, "the rider's hands go on its own bars")
		t.check(model.get_node_or_null("Steer/ForkFront") != null and model.get_node_or_null("Steer/WheelFront") == null,
				"its ski turns with the bars, and it has no front wheel")
		var lugs := model.get_node("Belt").get_children()
		var seen := {}
		ride.set_physics_process(false)
		ride.speed = 1.0
		for i in 20:
			await t.frames(1)
			var shown := lugs.filter(func(n: Node3D) -> bool: return n.visible)
			seen["%d shown" % shown.size() if shown.size() != 1 else str(shown[0].name)] = true
		t.check(lugs.size() == 4 and seen.size() == 4 and not seen.keys().any(func(k: String) -> bool: return k.ends_with("shown")),
				"its track runs: each set of lugs is shown in turn, one at a time %s" % [seen.keys()])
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


## A ridden bike of `id` at `at` under `parent`, on `world`'s ground.
static func _ridden(t: Node, parent: Node3D, id: String, at: Vector3, world: WorldDef = null) -> Node3D:
	var bike: Node3D = VehicleScript.new()
	bike.setup(id)
	parent.add_child(bike)
	bike.position = at
	bike._world = world
	var rider := Actor.new()
	parent.add_child(rider)
	rider.position = at + Vector3(2, 0, 0)
	await t.frames(10)
	bike.mount(rider)
	return bike


## How `id` drives on `world`'s ground: the speed it holds, flat out and
## boosting, and in a hard turn the widest it slides.
static func _drive(t: Node, arena: Node3D, id: String, lane: float, world: WorldDef) -> Dictionary:
	var bike: Node3D = await _ridden(t, arena, id, Vector3(lane, 0.3, 190), world)
	bike.rider.cmd.move = Vector2(0, 1)
	await t.frames(240)
	var out := {"speed": snappedf(bike.speed, 0.1), "slide": 0.0}
	bike.rider.cmd.sprint = true
	await t.frames(150)
	out["boost"] = snappedf(bike.speed, 0.1)
	bike.rider.cmd.sprint = false
	bike.rider.cmd.move = Vector2(-1, 1)
	for i in 40:
		await t.frames(1)
		out["slide"] = maxf(out["slide"], snappedf(rad_to_deg(absf(bike.slip)), 0.1))
	bike.rider.queue_free()
	bike.queue_free()
	await t.frames(2)
	return out


static func _check_ground(t: Node) -> void:
	var arena: Node3D = t._vehicle_arena()
	var dry := SnowWorld.new()
	var snow := SnowWorld.new(0.75, true)
	var ice := SnowWorld.new(0.35, true)
	var sand := SnowWorld.new(0.75, false)
	var husky := {}
	var scrapper := {}
	for row: Array in [["dry", dry], ["snow", snow], ["ice", ice], ["sand", sand]]:
		husky[row[0]] = await _drive(t, arena, ID, -30.0, row[1])
		scrapper[row[0]] = await _drive(t, arena, "bike_scrapper", 30.0, row[1])
	print("  Husky %s\n  Scrapper %s" % [husky, scrapper])
	t.check(husky.snow.speed > 24.5 and husky.snow.boost > 32.0 and husky.ice.speed > 24.5,
			"on snow and ice it runs at its full 25 m/s, 33 boosting")
	t.check(absf(husky.dry.speed - 19.0) < 0.3 and absf(husky.dry.boost - 25.0) < 0.5 and husky.sand.speed < 19.5,
			"on dry ground and sand it is held to 19 m/s, 25 boosting")
	t.check(husky.snow.speed > scrapper.snow.speed and husky.dry.speed < scrapper.dry.speed - 4.0,
			"so it beats the Scrapper on snow and loses to it on dry ground")
	t.check(husky.ice.slide < 2.0 and scrapper.ice.slide > husky.ice.slide * 4.0,
			"on ice it holds its line through a hard turn where the Scrapper slides (%.1f against %.1f degrees)" % [
			husky.ice.slide, scrapper.ice.slide])
	arena.queue_free()
	await t.frames(2)


static func _check_frostline(t: Node) -> void:
	var world := Worlds.get_world("frostline")
	var raid := world.new_raid()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(world, 77)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	await t.frames(5)
	var found: Array = raid.vehicles.duplicate()
	t.check(found.size() == FrostMap.SLEDS.size() and found.all(func(v: Node3D) -> bool: return v.get("item_id") == ID),
			"Frostline parks a Husky at each of its %d places (%d)" % [FrostMap.SLEDS.size(), found.size()])
	await t.frames(60)
	for ride: Node3D in found:
		var at := ride.global_position
		var ground := float(raid.map.call("ground_height", at.x, at.z))
		# Clear ground to drive off over: nothing solid 6 m up the valley.
		var query := PhysicsShapeQueryParameters3D.new()
		var room := BoxShape3D.new()
		room.size = Vector3(1.6, 1.0, 9.0)
		query.shape = room
		query.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, ground + 1.6, at.z - 2.0))
		query.collision_mask = Actor.LAYER_WORLD
		var hits := ride.get_world_3d().direct_space_state.intersect_shape(query).filter(
				func(hit: Dictionary) -> bool: return not hit.collider is Terrain)
		t.check(absf(at.y - ground) < 0.4 and hits.is_empty() and world.on_snow(at) and world.surface_grip(at) > 0.5,
				"the one at z %d stands on snow with clear ground ahead (%.2f m up, %d in the way)" % [
				roundi(at.z), at.y - ground, hits.size()])
	if not found.is_empty():
		var ride: Node3D = found[0]
		var me := raid.player
		me.global_position = ride.global_position + Vector3(2, 0.2, 0)
		await t.frames(2)
		ride.call("mount", me)
		me.cmd.move = Vector2(0, 1)
		await t.frames(180)
		t.check(ride.get("speed") > 20.0, "and drives off up the valley (%.1f m/s)" % ride.get("speed"))
		me.cmd.move = Vector2.ZERO
	await t._end_raid(raid)
