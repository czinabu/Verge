extends RefCounted
## Checks for ammo as loot (DESIGN.md "Ammo and energy cells", `Ammo`): each
## gun's kind, reloading from the pack, loose rounds, what is dropped, the
## scrap kit's free rounds, energy batteries and cells, and where rounds
## come from. `-- --only ammo` runs just these.

const Crafting := preload("res://core/progression/crafting.gd")
const SafetyNets := preload("res://core/economy/safety_nets.gd")


static func run(t: Node) -> void:
	print("Ammo")
	_kinds(t)
	_reload_from_pack(t)
	_battery(t)
	_sources(t)
	_watch_line(t)
	await _cans(t)


static func _kinds(t: Node) -> void:
	t.check(Ammo.kind_of("pistol_service") == "light" and Ammo.kind_of("smg_stinger") == "light"
			and Ammo.kind_of("pistol_machine") == "light", "pistols, machine pistols and SMGs load light rounds")
	t.check(Ammo.kind_of("rifle_carbine") == "rifle" and Ammo.kind_of("dmr_longshot") == "rifle"
			and Ammo.kind_of("pistol_hand_cannon") == "rifle" and Ammo.kind_of("rifle_scrap") == "rifle",
			"rifles, marksman guns and the hand cannon load rifle rounds")
	t.check(Ammo.kind_of("shotgun_breacher") == "shell" and Ammo.kind_of("shotgun_breacher_mk2") == "shell",
			"shotguns, every Mk, load shells")
	t.check(Ammo.kind_of("power_rail_lance") == "" and Ammo.kind_of("power_helion") == "",
			"heavy weapons keep their own shots")
	t.check(Ammo.kind_of("blade_scrap") == "" and Ammo.kind_of("mount_roof_gun") == "",
			"blades and mounted guns load nothing")
	for kind: String in Ammo.STACKS:
		var id := Ammo.stack_item(kind)
		t.check(ItemDB.has_tag(id, "ammo") and Ammo.kind_of_stack(id) == kind and Loadout.slot_of(id) == "",
				"%s is a pack item holding %s" % [id, kind])
	t.check(Ammo.stack_size("light") == 120 and Ammo.stack_size("rifle") == 90 and Ammo.stack_size("shell") == 24
			and Ammo.stack_size("cell") == 4 and Ammo.stack_size("grenade") == 6, "stacks are Caleb's sizes")
	t.check(is_equal_approx(CarryLoad.weight_of("ammo_rifle"), 1.5) and is_equal_approx(CarryLoad.weight_of("ammo_cells"), 2.4),
			"a stack weighs what the design says")


static func _armed(t: Node, kit: Array, from_pack: bool) -> Actor:
	var actor := Actor.new()
	t.add_child(actor)
	Loadout.equip(actor, kit)
	actor.ammo_from_pack = from_pack
	return actor


static func _reload_from_pack(t: Node) -> void:
	var actor := _armed(t, ["rifle_carbine", "ammo_rifle", "ammo_rifle"], true)
	var gun := actor.weapons[0] as Gun
	t.check(gun.ammo_kind == "rifle" and gun.reserve_ammo == 180, "a carbine's spare rounds are the pack's rifle rounds")
	gun.reserve_ammo = 9999
	t.check(gun.reserve_ammo == 180, "setting a pack-fed gun's reserve changes nothing")
	gun.ammo_in_mag = 0
	gun.start_reload()
	for i in 200:
		gun.tick(0.05)
	t.check(gun.ammo_in_mag == gun.mag_size, "a reload fills the mag from the pack")
	t.check(actor.inventory.items.count("ammo_rifle") == 1 and int(actor.ammo_loose.get("rifle", 0)) == 90 - gun.mag_size,
			"it opened one stack and keeps the rest loose")
	t.check(gun.reserve_ammo == 180 - gun.mag_size, "loose and packed rounds both count as spare")
	var drops := actor.get_drop_items()
	t.check(drops.count("ammo_rifle") == 1, "a part stack is not dropped or carried home as a whole one")
	# The scrap kit's free rounds are spent first and never turn into a stack.
	var bare := _armed(t, ["pistol_service"], true)
	Ammo.give_free(bare)
	t.check(Ammo.count(bare, "light") == 120, "a gun with no rounds of its kind gets a free stack's worth")
	t.check(bare.get_drop_items().count("ammo_light") == 0, "free rounds never go home or into a bag")
	Ammo.give_free(bare)
	t.check(Ammo.count(bare, "light") == 120, "only once: it is a safety net, not a refill")
	# A body that does not reload from the pack keeps the gun's own reserve.
	var bot := _armed(t, ["rifle_carbine"], false)
	var bot_gun := bot.weapons[0] as Gun
	var own := bot_gun.reserve_ammo
	bot_gun.ammo_in_mag = 0
	bot_gun.start_reload()
	for i in 200:
		bot_gun.tick(0.05)
	t.check(own > 0 and bot_gun.reserve_ammo == own - bot_gun.mag_size, "a bot's gun reloads from its own reserve")
	for a in [actor, bare, bot]:
		a.queue_free()


static func _battery(t: Node) -> void:
	var actor := _armed(t, ["rifle_carbine", "ammo_cells"], true)
	var gun := actor.weapons[0] as Gun
	# No energy gun is in the item list yet: make the carbine one.
	gun.ammo_kind = "cell"
	gun.battery = true
	gun.ammo_in_mag = 0
	gun.set("_since_fire", 0.0)  # As if it had just fired its last.
	gun.tick(1.0)
	t.check(gun.ammo_in_mag == 0, "a battery waits a moment after firing before it refills")
	for i in 31:
		gun.tick(1.0)
	t.check(gun.ammo_in_mag == gun.mag_size, "a battery refills from empty on its own in about 30 s")
	t.check(Ammo.count(actor, "cell") == 4, "recharging spends no cells")
	gun.ammo_in_mag = 1
	gun.start_reload()
	for i in 100:
		gun.tick(0.05)
	t.check(gun.ammo_in_mag == gun.mag_size and Ammo.count(actor, "cell") == 3, "loading a cell fills the battery and uses one cell")
	var plain := _armed(t, ["rifle_carbine"], false)
	var plain_gun := plain.weapons[0] as Gun
	plain_gun.ammo_in_mag = 0
	for i in 60:
		plain_gun.tick(1.0)
	t.check(plain_gun.ammo_in_mag == 0, "a bullet gun never refills on its own")
	actor.queue_free()
	plain.queue_free()


static func _sources(t: Node) -> void:
	var raid := Raid.new()
	raid.world = Worlds.get_world("ashfront")
	t.check(raid.pack_ammo(), "guns reload from the pack where gear is at stake")
	raid.world = Worlds.get_world("range")
	t.check(not raid.pack_ammo(), "the range keeps each gun's own rounds")
	raid.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var kinds := {}
	for i in 200:
		var got := Ammo.roll_can(rng)
		t.check(got.size() == 1 and ItemDB.has_tag(got[0], "ammo"), "an ammo can holds one stack")
		kinds[got[0]] = true
	t.check(kinds.size() == Ammo.STACKS.size(), "cans turn up every kind of ammo (%d)" % kinds.size())
	for id: String in ["ammo_light", "ammo_rifle", "ammo_shells", "ammo_cells", "ammo_grenades"]:
		t.check(Crafting.has_recipe(id) and Crafting.is_known(id, []), "%s is made at the fabricator with no blueprint" % id)
		t.check(not SafetyNets.salvages(id), "losing %s pays no salvage" % id)
	var stash: Array[String] = ["scrap_metal"]
	var made := Crafting.craft(stash, [], 100, "ammo_rifle")
	t.check(made.ok and stash == ["ammo_rifle"] and int(made.scrip) == 70, "a stack of rifle rounds costs one scrap and 30 scrip")
	t.check(ItemDB.has_tag("ammo_rifle", "vendor") and not ItemDB.has_tag("ammo_grenades", "vendor"),
			"the market sells rounds and shells, not grenades")


static func _watch_line(t: Node) -> void:
	var actor := _armed(t, ["rifle_carbine", "ammo_rifle"], true)
	Ammo.set_loose(actor, "light", 30)
	var line := Hud.pack_text(actor)
	t.check(line.contains("90 rifle rounds") and line.contains("30 light rounds"),
			"the watch's pack line counts every kind carried, opened stacks too: %s" % line)
	actor.ammo_from_pack = false
	t.check(not Hud.pack_text(actor).contains("rounds"), "where guns keep their own rounds, the line leaves them out")
	actor.queue_free()


## An ammo can stands beside every cache in a world where rounds are loot,
## and fills again once emptied.
static func _cans(t: Node) -> void:
	var raid: Raid = await t._kit_raid(11, [])
	var cans: Array = raid.get("_cans")
	var caches: Array = (raid.get("_caches") as Array).filter(func(c: Dictionary) -> bool: return c.source == "cache")
	t.check(not cans.is_empty() and cans.size() == caches.size(), "a can beside every cache (%d cans, %d caches)"
			% [cans.size(), caches.size()])
	var can: LootContainer = cans[0].container
	t.check(can.label == LootContainer.AMMO_LABEL and can.items.size() == 1 and ItemDB.has_tag(can.items[0], "ammo"),
			"a can holds one stack of ammo")
	t.check(can.collision_layer & Actor.LAYER_WORLD == 0, "a can is stepped over and never blocks a vehicle unpacking")
	can.set_items([])
	var refill := raid.world.cache_refill_time
	raid.world.cache_refill_time = 0.1  # The world is shared: put back below.
	await t.frames(20)
	raid.world.cache_refill_time = refill
	t.check(can.items.size() == 1, "an emptied can fills again")
	await t._end_raid(raid)
