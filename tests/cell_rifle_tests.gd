extends RefCounted
## The cell rifle (`rifle_cell`, DESIGN.md "Gun roles"): its bolts strip
## armor and do less to flesh, every other gun's damage is as it was, its
## battery refills by itself and one cell fills it, the cell is swapped at
## the cage in front of the left hand, and it is found on Ashfront's roofs
## and on raiders. Its kill times are in `gun_role_tests.gd`.

const ContentLint := preload("res://tests/content_lint_tests.gd")
const Cues := preload("res://core/combat/reload_cues.gd")
const ShotFxScript := preload("res://core/fx/shot_fx.gd")
const ID := "rifle_cell"
const TICK := 1.0 / 60.0


static func run(t: Node) -> void:
	print("Cell rifle")
	_check_item(t)
	_check_armor_rule(t)
	_check_battery(t)
	_check_model(t)
	_check_loot(t)
	await _check_range(t)
	await _check_bot(t)


static func _check_item(t: Node) -> void:
	var problems := ContentLint.item_problems_of(ID, ItemDB.get_item(ID).tags, ItemDB.item_stats(ID), ContentLint._probes())
	t.check(problems.is_empty(), "every stat is read by something %s" % [problems])
	t.check(Loadout.is_primary(ID) and Ammo.kind_of(ID) == "cell", "it is a primary that loads energy cells")
	t.check(not LaunchScope.held_item(ID), "it is in the first release")
	t.check(ShotFxScript.FAMILIES.has(str(ItemDB.item_stats(ID)["fx"])), "its shots have an effect family of their own")


## A hit on 50 armor, as health and armor left.
static func _hit(armor: float, armor_mult: float, flesh_mult: float) -> Vector2:
	var health := HealthComponent.new()
	health.set_armor(armor)
	var info := DamageInfo.make(20.0, null, "bullet")
	info.armor_mult = armor_mult
	info.flesh_mult = flesh_mult
	health.apply_damage(info)
	var left := Vector2(health.health, health.armor)
	health.free()
	return left


static func _check_armor_rule(t: Node) -> void:
	t.check(_hit(50.0, 1.0, 1.0).is_equal_approx(Vector2(92.0, 38.0)), "a plain round is soaked as it always was")
	t.check(_hit(50.0, 2.0, 1.0).is_equal_approx(Vector2(92.0, 26.0)), "a stripping round wears twice the armor, the body takes the same")
	t.check(_hit(0.0, 2.0, 0.85).is_equal_approx(Vector2(83.0, 0.0)), "and it does less to a bare body")
	t.check(_hit(6.0, 2.0, 1.0).is_equal_approx(Vector2(83.0, 0.0)), "the last plate stops only what is left of it")


static func _check_battery(t: Node) -> void:
	var actor := Actor.new()
	t.add_child(actor)
	Loadout.equip(actor, [ID, "ammo_cells"])
	actor.ammo_from_pack = true
	var gun := actor.weapons[0] as Gun
	t.check(gun.battery and is_equal_approx(gun.armor_mult, 2.0) and is_equal_approx(gun.flesh_mult, 0.85),
			"equipping it sets the battery and both damage shares")
	gun.ammo_in_mag = 0
	gun.set("_since_fire", 0.0)
	for i in 32:
		gun.tick(1.0)
	t.check(gun.ammo_in_mag == gun.mag_size and Ammo.count(actor, "cell") == 4, "the battery fills by itself and spends no cell")
	var heard: Array[String] = []
	gun.reload_step.connect(func(step: String) -> void: heard.append(step))
	gun.ammo_in_mag = 0
	gun.start_reload()
	var time := 0.0
	while gun.is_reloading() and time < 5.0:
		gun.tick(TICK)
		time += TICK
	t.check(gun.ammo_in_mag == gun.mag_size and Ammo.count(actor, "cell") == 3, "one cell fills it at once")
	t.check(absf(time - gun.reload_time) <= TICK * 1.5, "in its own %.1f s (%.2f s)" % [gun.reload_time, time])
	var want: Array[String] = []
	for step: Array in Cues.steps(Cues.kind_of(gun.fx), false, gun.mag_size):
		want.append(step[1])
	t.check(Cues.kind_of(gun.fx) == "cell" and heard == want, "heard as a cell out and a cell in, with nothing racked (%s)" % [heard])
	t.check(gun.full_reserve() == 4, "where rounds are free it carries four cells")
	actor.queue_free()


## The cell is a part of the model on its own, so the hand can take it out of
## the cage, which stands ahead of the left hand's hold.
static func _check_model(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var gun := Gun.new()
	gun.item_id = ID
	gun.fx = "cell"
	var holder := Look.weapon_model(gun)
	t.check(holder != null and str(holder.get_meta("gun_file", "")) == "Verge_CellRifle.glb", "it wears its own model")
	if holder != null:
		var cells := holder.find_children("Magazine*", "Node3D", true, false)
		t.check(not cells.is_empty(), "its cell comes out on its own")
		t.check(holder.find_child("Mag", true, false) == null, "it has no well for a box magazine")
		var cage := holder.find_child("MagWell", true, false) as Node3D
		var hold := holder.find_child("ForeGrip", true, false) as Node3D
		var grip := holder.find_child("Grip", true, false) as Node3D
		t.check(cage != null and hold != null and grip != null, "its cage and holds are marked")
		if cage != null and hold != null and grip != null:
			var ahead := func(a: Node3D, b: Node3D) -> float:
				return _place(holder, a).distance_to(_place(holder, b))
			t.check(ahead.call(cage, grip) > ahead.call(hold, grip) + 0.03, "the cage is in front of the left hand")
		holder.free()
	gun.free()
	Look.enabled = was


static func _place(root: Node3D, node: Node3D) -> Vector3:
	var at := node.transform
	var up := node.get_parent() as Node3D
	while up != null and up != root:
		at = up.transform * at
		up = up.get_parent() as Node3D
	return at.origin


static func _check_loot(t: Node) -> void:
	var world := Worlds.get_world("ashfront")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var carried := 0
	for i in 400:
		if ID in world.raider_kit(rng):
			carried += 1
	t.check(carried > 15 and carried < 80, "about one raider in ten carries it (%d of 400)" % carried)
	var on_roofs: bool = world.ROOFTOP_TABLE.any(func(row: Dictionary) -> bool: return row["id"] == ID)
	t.check(on_roofs, "it turns up in the rooftop caches")


## On the Test Range: it equips, fires and strips a dummy's plates.
static func _check_range(t: Node) -> void:
	var world := Worlds.get_world("range")
	var raid := world.new_raid()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start(world, 7, [ID])
	await t.frames(5)
	var me := raid.player
	var gun := me.weapons[0] as Gun
	var dummy: Actor = null
	for bot: Actor in raid.bots:
		if bot.faction == "dummy" and not bot.is_dead and (dummy == null
				or bot.global_position.distance_to(me.global_position) < dummy.global_position.distance_to(me.global_position)):
			dummy = bot
	t.check(gun.item_id == ID and dummy != null, "it is carried on the range, in front of a dummy")
	if dummy != null:
		dummy.health.set_armor(50.0)
		var before := Vector2(dummy.health.health, dummy.health.armor)
		var from := dummy.global_position + Vector3(0, 1.2, 4)
		gun._trace_shot(from, Vector3(0, 0, -1))
		var lost := before - Vector2(dummy.health.health, dummy.health.armor)
		t.check(lost.y > lost.x * 1.5 and lost.x > 0.0, "a bolt takes more off the plates than the body (%.1f and %.1f)" % [lost.y, lost.x])
	await t._end_raid(raid)


## A bot on patrol lets a battery refill by itself and spends a cell only
## when it is low.
static func _check_bot(t: Node) -> void:
	var raid: Raid = await t._new_raid(5152, false)
	var bot := raid.spawn_raider()
	var brain := bot.get_node("Brain") as BotBrain
	# Its kit is rolled, so whichever primary it brought runs on a battery here.
	bot.active_weapon_index = brain._primary_index()
	var gun := bot.weapons[bot.active_weapon_index] as Gun
	gun.battery = true
	gun.reserve_ammo = 4
	bot.health.health = bot.health.max_health
	brain.state = BotBrain.State.PATROL
	var asks := func(rounds: int) -> bool:
		gun.ammo_in_mag = rounds
		var cmd := ActorCommand.new()
		brain._tend_kit(cmd)
		return cmd.reload_pressed
	t.check(not asks.call(gun.mag_size - 4), "a raider between fights lets a part-used battery refill by itself")
	t.check(asks.call(3), "and swaps the cell when it is nearly flat")
	await t._end_raid(raid)
