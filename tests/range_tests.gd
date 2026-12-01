extends RefCounted
## The Test Range (`worlds/range/`, docs/systems/test-range.md): a dev-only
## world that no build offers, which starts quickly and holds what renders
## and tests need: the stage and its camera rig, dummies that only stand,
## gunners and blades on demand, a bay for every vehicle, racks of rigs, a
## ledge, a rooftop and a roofed hall. Nothing found here comes home.

## How long starting the range may take, in milliseconds. It is a few
## hundred on a laptop; the margin is for a slow CI machine.
const START_BUDGET_MS := 4000


static func run(t: Node) -> void:
	print("Test Range: a dev-only world for renders and tests")
	var world := Worlds.get_world("range")
	t.check(world != null and world.dev_only, "range: the registry knows it, marked dev-only")
	if world == null:
		return
	_check_hidden(t, world)
	var started := Time.get_ticks_msec()
	var raid := world.new_raid()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(world, 7)
	var took := Time.get_ticks_msec() - started
	print("  range started in %d ms" % took)
	t.check(took < START_BUDGET_MS, "range: it starts in %d ms (under %d)" % [took, START_BUDGET_MS])
	await t.frames(5)
	var me := raid.player
	var stage: Vector3 = raid.map.call("stage")
	t.check(me != null and not me.is_dead and me.global_position.distance_to(stage) < 4.0
			and absf(me.global_position.y) < 0.5, "range: you arrive on the stage, on the floor")
	t.check(raid.war.scale == 0.0 and raid.event.is_empty() and not raid.weather.active(),
			"range: no war, events or storms")
	_check_dummies(t, raid)
	_check_bots(t, raid, world)
	_check_places(t, raid, world)
	await _check_dummy_falls(t, raid, world)
	await _check_nothing_comes_home(t, raid)
	await t._end_raid(raid)


## No build lists it: not the dev build, not the playtest build.
static func _check_hidden(t: Node, world: WorldDef) -> void:
	var was := Worlds.playtest
	var hidden := true
	for as_playtest: bool in [false, true]:
		Worlds.choose_offered(as_playtest)
		hidden = hidden and not Worlds.offered(world.id) and not world in Worlds.all() \
				and not world.id in Portal.destinations() and Worlds.social_world() != world
	Worlds.choose_offered(was)
	t.check(hidden, "range: no build offers it, and no portal leads there")
	var real := true
	var rng := RandomNumberGenerator.new()
	for source: String in world.RACKS.keys() + ["cache", "bot"]:
		real = real and world.roll_loot(source, rng).all(func(id: String) -> bool: return ItemDB.has_item(id))
	t.check(real and world.starter_loadout().all(func(id: String) -> bool: return ItemDB.has_item(id)),
			"range: its racks and its starting kit are real items")


static func _check_dummies(t: Node, raid: Raid) -> void:
	var dummies := raid.bots.filter(func(b: Actor) -> bool: return b.faction == "dummy")
	t.check(dummies.size() == raid._map_nodes("spawn_guard").size() and dummies.size() >= 6,
			"range: a dummy stands at every dummy spot (%d)" % dummies.size())
	t.check(dummies.all(func(b: Actor) -> bool: return b.weapons.is_empty() and b.walk_speed == 0.0),
			"range: the dummies are unarmed and rooted")


static func _check_bots(t: Node, raid: Raid, world: WorldDef) -> void:
	t.check(raid.bots.all(func(b: Actor) -> bool: return b.faction == "dummy"),
			"range: no army comes by itself")
	var pens := {}
	for marker in raid._map_nodes("spawn_bot"):
		pens[str(marker.get_meta("faction", ""))] = marker
	t.check(pens.has("gunners") and pens.has("blades"), "range: the map has a pen of gunners and one of blades")
	if not (pens.has("gunners") and pens.has("blades")):
		return
	var gunner := raid._add_bot(pens["gunners"])
	var blade := raid._add_bot(pens["blades"])
	t.check(gunner.get_active_weapon() is Gun or gunner.weapons.any(func(w: Weapon) -> bool: return w is Gun),
			"range: a gunner carries a gun")
	t.check(blade.weapons.any(func(w: Weapon) -> bool: return w is MeleeWeapon), "range: a blade carries a blade")
	t.check(gunner.faction != raid.player.faction and blade.faction != raid.player.faction
			and gunner.get_meta("kind") == "gunners" and blade.get_meta("kind") == "blades",
			"range: both kinds are hostile and named by their faction")
	raid._remove_actor(gunner)
	raid._remove_actor(blade)
	t.check(world.bot_count == 0, "range: it keeps no army alive")


static func _check_places(t: Node, raid: Raid, world: WorldDef) -> void:
	var vehicle_ids := ItemDB.all_ids().filter(func(id: String) -> bool: return ItemDB.has_tag(id, "vehicle"))
	t.check(raid.vehicles.size() == vehicle_ids.size(), "range: a bay for every vehicle (%d)" % vehicle_ids.size())
	var rigs := []
	for entry: Dictionary in raid._caches:
		if entry.source == "rigs":
			rigs = (entry.container as Node).get("items")
	t.check(rigs is Array and world.RACKS["rigs"].all(func(id: String) -> bool: return id in rigs),
			"range: the rig rack holds every flight rig")
	var hall: Vector3 = raid._map_nodes("range_hall")[0].global_position
	var space := raid.get_world_3d().direct_space_state
	var up := PhysicsRayQueryParameters3D.create(hall + Vector3(0, 1, 0), hall + Vector3(0, 20, 0), Actor.LAYER_WORLD)
	var roof := space.intersect_ray(up)
	t.check(raid.indoors_at(hall + Vector3(0, 1, 0)) != null and not roof.is_empty()
			and float(roof.position.y) > 6.0, "range: the hall is indoors, roofed high enough to fly under")
	var heights := true
	for group: String in ["range_ledge", "range_roof"]:
		var top: Vector3 = raid._map_nodes(group)[0].global_position
		var down := PhysicsRayQueryParameters3D.create(top + Vector3(0, 2, 0), top + Vector3(0, -1, 0), Actor.LAYER_WORLD)
		var hit := space.intersect_ray(down)
		heights = heights and not hit.is_empty() and absf(float(hit.position.y) - top.y) < 0.1 and top.y >= 3.0
	t.check(heights, "range: the ledge and the rooftop stand where their markers say")
	var rig := true
	for spot: Array in raid.map.RIG:
		rig = rig and not (raid.map.call("rig_spot", spot[0]) as Dictionary).is_empty()
	t.check(rig, "range: every camera rig spot is on the map")


## A dummy that falls stands again soon (`guard_respawn_time`).
static func _check_dummy_falls(t: Node, raid: Raid, world: WorldDef) -> void:
	var dummy: Actor = null
	for bot: Actor in raid.bots:
		if bot.faction == "dummy":
			dummy = bot
			break
	var info := DamageInfo.new()
	info.amount = 10000.0
	info.source = raid.player
	Combat.deal(dummy, info)
	t.check(dummy.is_dead, "range: a dummy falls to damage through Combat.deal")
	var count := raid._map_nodes("spawn_guard").size()
	var stood: bool = await t._wait_until(func() -> bool:
		return raid.bots.filter(func(b: Actor) -> bool:
			return is_instance_valid(b) and b.faction == "dummy" and not b.is_dead).size() == count,
			int((world.guard_respawn_time + 1.0) * 60.0 * 3.0))
	t.check(stood, "range: the dummy stands again")


## A sign-out takes nothing home: nothing left the stash.
static func _check_nothing_comes_home(t: Node, raid: Raid) -> void:
	var me := raid.player
	me.inventory.add_item("medkit")
	var results := []
	raid.player_finished.connect(func(_who: Actor, result: Dictionary) -> void: results.append(result))
	raid.begin_sign_out(me)
	var state := raid.state_for(me)
	if state != null:
		state.sign_out_left = 0.05
	await t.frames(10)
	t.check(results.size() == 1 and results[0].get("outcome", "") == "left"
			and (results[0].get("brought_home", []) as Array).is_empty(),
			"range: a sign-out works and brings nothing home")
