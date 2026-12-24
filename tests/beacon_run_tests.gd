extends RefCounted
## Checks for the beacon run (DESIGN.md "Frostline", "The beacon run"): push
## on from a beacon and the cold and the enemies press harder on you alone,
## until the leg's work is done and you stand at the next beacon up, which
## pays a parcel only you may open; the deepest run brought home is kept.

const MapScript := preload("res://worlds/frostline/map.gd")
const BeaconRun := preload("res://core/raid/beacon_run.gd")


static func run(t: Node) -> void:
	print("Beacon run")
	_record(t)
	var rules_were := Raid.zone_rules
	var enemies_were := Raid.enemies
	Raid.zone_rules = true
	Raid.enemies = false
	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(Worlds.get_world("frostline"), 4242)
	await t.frames(3)
	var me := raid.add_player([], {}, "You", "you")
	var pal := raid.add_player([], {}, "Pal", "pal")
	await t.frames(2)
	_order(t, raid)
	await _switch(t, raid, me)
	await _leg(t, raid, me, pal)
	await _onward(t, raid, me)
	await _over(t, raid, me)
	raid.queue_free()
	await t.frames(2)
	# A client builds the same switches, and reads what it is told.
	var far := Raid.new()
	t.add_child(far)
	far.start_client(Worlds.get_world("frostline"))
	await t.frames(2)
	t.check(_switches(far).size() == MapScript.BEACONS.size(), "a client has the switches too")
	var body := Actor.new()
	body.tally = {BeaconRun.AT: 1, BeaconRun.LEG: 1, BeaconRun.WORK: 1, BeaconRun.DEPTH: 0}
	t.check(far.beacon_run.line(body) == "leg 1, 1/2 kills or caches"
			and far.beacon_run.offer(far.beacons[0], body) == "stop",
			"and its prompts and watch read the counters the server sends (%s)" % far.beacon_run.line(body))
	body.free()
	far.queue_free()
	await t.frames(2)
	# Worlds without legs have no run.
	var plain := Worlds.get_world("ashfront")
	t.check(plain.run_legs.is_empty() and plain.run_paint == "", "Ashfront has no beacon run")
	Raid.zone_rules = rules_were
	Raid.enemies = enemies_were


static func _record(t: Node) -> void:
	var won := {"outcome": "left", "tally": {BeaconRun.DEPTH: 4}, "run_paint": "paint_lamplighter"}
	var out := BeaconRun.settle(2, won)
	t.check(out.deepest == 4 and out.items == ["paint_lamplighter"], "a whole run brought home is the record and pays its paint")
	t.check(BeaconRun.settle(4, won, ["paint_lamplighter"]).items.is_empty(), "the paint comes once")
	out = BeaconRun.settle(2, {"outcome": "died", "tally": {BeaconRun.DEPTH: 4}, "run_paint": "paint_lamplighter"})
	t.check(out.deepest == 2 and out.items.is_empty(), "dying on it keeps neither")
	t.check(BeaconRun.settle(3, {"outcome": "left", "tally": {BeaconRun.DEPTH: 1}}).deepest == 3, "a shorter run never lowers the record")
	t.check(BeaconRun.clean("x") == 0 and BeaconRun.clean(-3) == 0 and BeaconRun.clean(2.0) == 2, "a broken record reads as none")
	t.check(ArmorPaint.earned("lamplighter"), "its paint is earned, never sold")
	for leg: Dictionary in Worlds.get_world("frostline").run_legs:
		for id: String in leg.pay:
			t.check(ItemDB.has_item(id) and Loadout.slot_of(id) == "", "a leg pays parts, never gear (%s)" % id)


static func _switches(raid: Raid) -> Array:
	return raid.beacons.filter(func(b: Node3D) -> bool: return b.has_node("RunSwitch"))


static func _order(t: Node, raid: Raid) -> void:
	var up := true
	for i in range(1, raid.beacons.size()):
		up = up and BeaconRun.order(raid.beacons[i]) == BeaconRun.order(raid.beacons[i - 1]) + 1
	t.check(up and BeaconRun.order(raid.beacons[0]) == 1 and raid.world.run_legs.size() == raid.beacons.size() - 1,
			"the beacons are numbered up the valley to the Heart, a leg between each")
	t.check(_switches(raid).size() == raid.beacons.size() - 1, "every one but the last can be pushed on from")


static func _put(raid: Raid, actor: Actor, at: Vector3) -> void:
	actor.global_position = raid._stand(Vector3(at.x, raid.map.call("ground_height", at.x, at.z), at.z))
	actor.velocity = Vector3.ZERO


## Looking at the mast finds the switch, and the interact key works it.
static func _switch(t: Node, raid: Raid, me: Actor) -> void:
	var beacon: Node3D = raid.beacons[0]
	_put(raid, me, beacon.global_position + Vector3(2.0, 0, 0))
	await t.frames(2)
	var way := beacon.global_position + Vector3.UP * 1.4 - me.get_eye_position()
	me.cmd.yaw = atan2(-way.x, -way.z)
	me.cmd.pitch = atan2(way.y, Vector2(way.x, way.z).length())
	var seen := me.find_interactable()
	t.check(seen != null and seen.name == "RunSwitch", "looking at a beacon's mast finds its switch")
	if seen == null:
		return
	raid.player = me
	t.check(seen.get_prompt().begins_with("[F] Push on"), "which offers to push on (%s)" % seen.get_prompt())
	seen.interact(me)
	t.check(BeaconRun.leg_of(me) == 1 and seen.get_prompt().begins_with("[F] Call the run off"), "pushing on starts leg 1")
	seen.interact(me)
	t.check(BeaconRun.leg_of(me) == 0 and me.enemy_harm == 1.0, "used again there, it is called off")
	raid.player = null


static func _hit(me: Actor, source: Actor) -> float:
	var info := DamageInfo.new()
	info.amount = 10.0
	info.source = source
	me.modify_incoming(info)
	return info.amount


static func _leg(t: Node, raid: Raid, me: Actor, pal: Actor) -> void:
	var state := raid.state_for(me)
	var legs: Array = raid.world.run_legs
	_put(raid, pal, raid.beacons[0].global_position + Vector3(0, 0, 3))
	# What was done before pushing on does not count.
	raid._count(state, "kills", 5)
	raid.beacon_run.use(raid.beacons[0], me)
	var foe := Actor.new()
	foe.faction = "warden"
	t.check(is_equal_approx(_hit(me, foe), 10.0 * legs[0].harm) and is_equal_approx(_hit(me, null), 10.0),
			"enemies hit harder on a leg, a fall or the cold does not")
	t.check(is_equal_approx(_hit(pal, foe), 10.0) and raid.beacon_run.cold_of(pal) == 1.0
			and is_equal_approx(raid.beacon_run.cold_of(me), legs[0].cold), "and only on whoever pushed on")
	foe.free()
	# The cold itself, side by side in the open.
	var open := Vector3(MapScript.centre(120.0) + 25.0, 0, 120.0)
	_put(raid, me, open)
	_put(raid, pal, open + Vector3(3, 0, 0))
	me.body_heat = 80.0
	pal.body_heat = 80.0
	raid._tick_cold(1.0)
	t.check(is_equal_approx(80.0 - me.body_heat, (80.0 - pal.body_heat) * legs[0].cold) and pal.body_heat < 80.0,
			"the cold takes %.2f from them, %.2f from their friend" % [80.0 - me.body_heat, 80.0 - pal.body_heat])
	# The next beacon pays nothing until the work is done.
	_put(raid, me, raid.beacons[1].global_position + Vector3(2, 0, 0))
	raid.beacon_run.tick(1.0)
	t.check(BeaconRun.leg_of(me) == 1 and me.tally[BeaconRun.WORK] == 0, "flying past the fights pays nothing")
	raid._count(state, "kills")
	raid._count(state, "cache:cache")
	raid.beacon_run.tick(1.0)
	t.check(BeaconRun.leg_of(me) == 0 and me.tally[BeaconRun.DEPTH] == 1 and me.enemy_harm == 1.0
			and int(state.tally.get("run_legs", 0)) == 1, "a kill and a cache later the leg is done, and the weight is off")
	var parcels := _parcels(raid)
	t.check(parcels.size() == 1 and parcels[0].items == Array(legs[0].pay), "its parcel stands by the beacon")
	parcels[0].interact(pal)
	t.check(not parcels[0].items.is_empty(), "nobody else can open it")
	parcels[0].interact(me)
	await t.frames(2)
	t.check(me.inventory.has_item("cryo_core") and _parcels(raid).is_empty(), "its owner can, and the box is gone")


static func _parcels(raid: Raid) -> Array:
	return raid.get_children().filter(func(n: Node) -> bool:
		return n is LootContainer and (n as LootContainer).reserved == "you" and not n.is_queued_for_deletion())


static func _onward(t: Node, raid: Raid, me: Actor) -> void:
	var state := raid.state_for(me)
	_put(raid, me, raid.beacons[0].global_position + Vector3(2, 0, 0))
	raid.beacon_run.use(raid.beacons[0], me)
	t.check(BeaconRun.leg_of(me) == 0, "a beacon already passed starts nothing, so a leg is never run twice")
	raid.beacon_run.use(raid.beacons[1], me)
	t.check(BeaconRun.leg_of(me) == 0, "nor does one you are not standing at")
	_put(raid, me, raid.beacons[1].global_position + Vector3(2, 0, 0))
	raid.beacon_run.use(raid.beacons[1], me)
	t.check(BeaconRun.leg_of(me) == 2 and is_equal_approx(me.enemy_harm, raid.world.run_legs[1].harm), "leg 2 weighs more")
	t.check("leg 2" in raid.zone_label(me), "the watch says so (%s)" % raid.zone_label(me))
	# A beacon further up than the next will do, but it is one leg.
	raid._count(state, "kills", 3)
	_put(raid, me, raid.beacons[3].global_position + Vector3(2, 0, 0))
	raid.beacon_run.tick(1.0)
	t.check(me.tally[BeaconRun.DEPTH] == 2 and me.tally[BeaconRun.AT] == 4, "skipping a beacon is still one leg")
	await t.frames(1)


static func _over(t: Node, raid: Raid, me: Actor) -> void:
	raid.beacon_run.use(raid.beacons[3], me)
	t.check(BeaconRun.leg_of(me) == 3, "the last leg goes down to the Heart")
	var results := []
	raid.player_finished.connect(func(_a: Actor, result: Dictionary) -> void: results.append(result))
	raid.state_for(me).last_combat = -1000.0
	t.check(raid.begin_sign_out(me), "you can still go home in the middle of a leg")
	raid.state_for(me).sign_out_left = 0.05
	await t.frames(20)
	t.check(results.size() == 1 and results[0].outcome == "left" and int(results[0].tally[BeaconRun.DEPTH]) == 2
			and results[0].run_paint == "", "the result says how deep the run got, and a part run pays no paint")
	raid.beacon_run.tick(1.0)
	await t.frames(2)
	t.check(_parcels(raid).is_empty(), "an unopened parcel goes with its life")
