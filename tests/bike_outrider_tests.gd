extends RefCounted
## The Outrider (`bike_outrider`), the sidecar motorbike: its data is all
## read, it wears its own body on three wheels, it is slower than the other
## bikes, wide and flat in turns, and whoever sits in the tub fires a gun
## that the machine carries: turned with their aim, stopped short of the
## driver's side ("arc"), behind a shield that turns with it. The runner
## finds this file by itself.

const ID := "bike_outrider"
const GUN := "mount_sidecar_gun"
const ContentLint := preload("res://tests/content_lint_tests.gd")
const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const VehicleModel := preload("res://core/vehicle/vehicle_model.gd")
const Economy := preload("res://core/economy/economy.gd")


static func run(t: Node) -> void:
	print("Outrider: the sidecar bike")
	_check_data(t)
	_check_body(t)
	await _check_range(t)
	await _check_driving(t)
	await _check_gunner(t)
	await _check_cover(t)
	_check_ashfront(t)


static func _check_data(t: Node) -> void:
	t.check(ItemDB.has_item(ID) and ItemDB.has_tag(ID, "vehicle"), "ItemDB knows the Outrider, as a vehicle")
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
	t.check(ID not in sold and GUN not in sold, "no shop sells it or its gun: it is found")
	var gun := ItemDB.item_stats(GUN)
	var roof := ItemDB.item_stats("mount_roof_gun")
	t.check(gun.damage / gun.fire_interval < roof.damage / roof.fire_interval, "its gun is weaker than the rover's roof gun")


static func _check_body(t: Node) -> void:
	var bike = VehicleScript.new()
	bike.setup(ID)
	var model: Node3D = bike.build_visual()
	t.check(model.get_node_or_null("WheelSide") != null, "it has a third wheel")
	if ResourceLoader.exists(VehicleModel.OUTRIDER):
		t.check(model.get_node_or_null("Steer/WheelFront/Spin") != null and model.get_node_or_null("WheelBack/Spin") != null
				and model.get_node_or_null("WheelSide/Spin") != null, "its front end steers and all three wheels spin")
		t.check(model.get_node_or_null("GunMount/Gun/Muzzle") != null, "its gun tips on a mount of its own")
		t.check(bike.grip_points == VehicleModel.OUTRIDER_GRIPS, "the driver's hands go on its own bars")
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
		me.global_position = ride.global_position + Vector3(-2, 0, 0)
		await t.frames(2)
		t.check(ride.call("mount", me) and ride.get("rider") == me, "it takes a driver")
		t.check("Man the gun" in str(ride.call("get_prompt")), "and offers the next one its gun")
		var from := ride.global_position
		me.cmd.move = Vector2(0, 1)
		var moved: bool = await t._wait_until(func() -> bool:
			return ride.global_position.distance_to(from) > 1.0, 240)
		me.cmd.move = Vector2.ZERO
		t.check(moved, "and drives (%.1f m)" % ride.global_position.distance_to(from))
		ride.call("dismount")
	await t._end_raid(raid)


## A bike of `id` at `at` under `parent`, with a driver, and with `crew` two
## a gunner.
static func _crewed(t: Node, parent: Node3D, id: String, at: Vector3, crew := 1) -> Node3D:
	var bike: Node3D = VehicleScript.new()
	bike.setup(id)
	parent.add_child(bike)
	bike.position = at
	var people: Array[Actor] = []
	for i in crew:
		var actor := Actor.new()
		parent.add_child(actor)
		actor.position = at + Vector3(-2.5 if i == 0 else 2.5, 0, 0)
		people.append(actor)
	await t.frames(10)
	bike.mount(people[0])
	if crew > 1:
		bike.mount(people[1], true)
	await t.frames(2)
	return bike


static func _check_driving(t: Node) -> void:
	var arena: Node3D = t._vehicle_arena()
	var speeds := {}
	var leans := {}
	var lane := -30.0
	for id: String in ["bike_scrapper", ID]:
		var bike: Node3D = await _crewed(t, arena, id, Vector3(lane, 0.3, 180))
		lane += 15.0
		bike.rider.cmd.move = Vector2(0, 1)
		await t.frames(240)
		speeds[id] = bike.speed
		bike.rider.cmd.move = Vector2(-1, 1)
		await t.frames(40)
		leans[id] = absf(bike.lean)
		bike.rider.queue_free()
		bike.queue_free()
		await t.frames(2)
	t.check(speeds[ID] < speeds["bike_scrapper"] - 1.0, "it is slower than the Scrapper %s" % [speeds])
	t.check(leans[ID] < 0.08 and leans["bike_scrapper"] > leans[ID] * 3.0, "and stays flat in a turn %s" % [leans])
	arena.queue_free()
	await t.frames(2)


## Turns `gunner` to aim `right` degrees off straight ahead of a machine
## heading -Z, trigger held for `ticks`.
static func _fire(t: Node, gunner: Actor, right: float, ticks := 30) -> void:
	gunner.cmd.yaw = -deg_to_rad(right)
	gunner.cmd.pitch = 0.0
	await t.frames(3)
	gunner.cmd.primary_pressed = true
	gunner.cmd.primary = true
	await t.frames(1)
	gunner.cmd.primary_pressed = false
	await t.frames(ticks)
	gunner.cmd.primary = false
	await t.frames(2)


static func _check_gunner(t: Node) -> void:
	var arena: Node3D = t._vehicle_arena()
	var bike: Node3D = await _crewed(t, arena, ID, Vector3(0, 0.3, 100), 2)
	var gunner: Actor = bike.passengers[0]
	var gun := gunner.get_active_weapon() as Gun
	t.check(gun != null and gun.item_id == GUN, "whoever climbs into the tub has its gun")
	if gun == null:
		return
	t.check(gun.visual == null, "the machine draws it, not their hands")
	var side: Vector3 = Basis(Vector3.UP, bike.heading).inverse() * (gunner.global_position - bike.global_position)
	t.check(side.x > 0.2 and (bike.rider as Actor).global_position.x < bike.global_position.x - 0.2,
			"the gunner sits right of the driver")
	var shots := {}
	for right: float in [0.0, 85.0, -15.0, -45.0, -90.0, 180.0]:
		var had := gun.ammo_in_mag
		await _fire(t, gunner, right)
		shots[right] = had - gun.ammo_in_mag
	t.check(shots[0.0] > 2 and shots[85.0] > 2 and shots[-15.0] > 2, "it fires ahead and to the right %s" % [shots])
	t.check(shots[-45.0] == 0 and shots[-90.0] == 0 and shots[180.0] == 0, "never to the left or behind")
	t.check(absf(rad_to_deg(bike.mount_turn(0))) <= 90.01, "and its mount stops at the end of its rail")
	var said: Array[String] = []
	gunner.notice.connect(func(text: String) -> void: said.append(text))
	await _fire(t, gunner, -60.0, 4)
	t.check(not said.is_empty(), "the gunner is told why it holds its fire")
	var target := Actor.new()
	arena.add_child(target)
	target.position = Vector3(20.0, 0.05, 100.55)
	await t.frames(5)
	var health: float = target.health.health
	await _fire(t, gunner, 90.0, 60)
	t.check(target.health.health < health, "its shots pass its own shield and hurt whoever stands to its right (%.0f to %.0f)" % [health, target.health.health])
	if DisplayServer.get_name() == "headless":
		bike._pose_mount(1.0)
	var mount := bike.find_child("GunMount", true, false) as Node3D
	if mount != null:
		t.check(absf(mount.rotation.y + PI * 0.5) < 0.05, "the drawn gun turns with the aim (%.2f)" % mount.rotation.y)
		var barrel := mount.get_node("Gun/Muzzle") as Node3D
		t.check(gun.muzzle_point(Vector3.ZERO).distance_to(barrel.global_position) < 0.02, "and its shots are drawn leaving the barrel")
		var anchor: Node3D = bike.ride_anchor(gunner)
		var hands: Array = anchor.call("posed_grips")
		var behind := mount.to_local(anchor.to_global(hands[0]))
		t.check(behind.z < -0.1 and behind.z > -0.5, "the gunner's hands follow its bars round %s" % behind)
	bike.dismount_passenger()
	await t.frames(2)
	t.check(not gunner.weapons.any(func(w: Weapon) -> bool: return w.item_id == GUN), "getting off leaves the gun on the machine")
	arena.queue_free()
	await t.frames(2)


static func _check_cover(t: Node) -> void:
	var arena: Node3D = t._vehicle_arena()
	var bike: Node3D = await _crewed(t, arena, ID, Vector3(0, 0.3, 100), 2)
	var gunner: Actor = bike.passengers[0]
	gunner.cmd.yaw = 0.0
	await t.frames(3)
	var chest := gunner.global_position + Vector3(0, 1.0, 0)
	chest.y = bike.global_position.y + 1.05
	var head := Vector3(chest.x, gunner.get_eye_position().y, chest.z)
	var struck := func(from: Vector3, at: Vector3) -> Object:
		return Combat.sweep(arena, from, at + (at - from).normalized() * 2.0).get("collider")
	t.check(struck.call(chest + Vector3(0.15, 0, -15), chest + Vector3(0.15, 0, 0)) == bike, "the shield stops a shot at the gunner's chest from ahead")
	t.check(struck.call(head + Vector3(0, 0, -15), head) == gunner, "their head shows over it")
	t.check(struck.call(chest + Vector3(0, 0.4, 15), chest) == gunner, "and from behind nothing covers them")
	var legs := Vector3(chest.x, bike.global_position.y + 0.5, chest.z)
	t.check(struck.call(legs + Vector3(15, 0, 0), legs) == bike, "the tub stops shots at their legs")
	gunner.cmd.yaw = -PI * 0.5
	await t.frames(3)
	t.check(struck.call(chest + Vector3(15, 0, 0.15), chest + Vector3(0, 0, 0.15)) == bike, "turned right, the shield covers them from the right")
	t.check(struck.call(chest + Vector3(0.15, 0, -15), chest + Vector3(0.15, 0, 0)) == gunner, "and no longer from ahead")
	arena.queue_free()
	await t.frames(2)


static func _check_ashfront(t: Node) -> void:
	var world := Worlds.get_world("ashfront")
	var rolled := {}
	for row: Dictionary in world.get_script().get_script_constant_map()["VEHICLE_SITE_TABLE"]:
		rolled[row["id"]] = row["weight"]
	t.check(ID in rolled and rolled[ID] < rolled["bike_scrapper"], "Ashfront parks one at a strongpoint now and then")
