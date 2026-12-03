extends RefCounted
## Checks for gun tiers (Caleb's call, 2 December 2026; DESIGN.md "Weapon Mk
## cap"): a gun with a blueprint comes as Mk1, Mk2 and Mk3, and a higher Mk
## handles better only (magazine, reload, kick, reach), about +10% at Mk3,
## never hitting harder or firing faster. Mk2 and Mk3 are crafted from the
## gun's own blueprint with upgrade data, never dropped or sold, and a Mk3
## never trades. Run from the main test runner. Nothing here starts a server.

const Crafting := preload("res://core/progression/crafting.gd")
const Economy := preload("res://core/economy/economy.gd")
const Market := preload("res://core/economy/market.gd")
const ASHFRONT := preload("res://worlds/ashfront/world.gd")
const FROSTLINE := preload("res://worlds/frostline/world.gd")

## Each tiered gun's line, Mk1 first, with its blueprint.
const FAMILIES := {
	"bp_dmr_longshot": ["dmr_longshot", "dmr_longshot_mk2", "dmr_longshot_mk3"],
	"bp_shotgun_breacher": ["shotgun_breacher", "shotgun_breacher_mk2", "shotgun_breacher_mk3"],
}
## What a Mk never changes.
const NEVER := ["damage", "fire_interval", "spread_deg", "pellets", "headshot_mult", "armor_pierce", "semi_auto"]


static func run(t: Node) -> void:
	print("Gun tiers")
	_items(t)
	_crafting(t)
	_never_found(t)


static func _gun(id: String) -> Gun:
	var gun := Gun.new()
	Loadout._apply_stats(gun, ItemDB.item_stats(id))
	return gun


## Up a tier the handling improves and nothing else does.
static func _items(t: Node) -> void:
	for blueprint: String in FAMILIES:
		var ids: Array = FAMILIES[blueprint]
		var base := _gun(ids[0])
		var last := base
		for i in ids.size():
			var id: String = ids[i]
			var gun := _gun(id)
			t.check(ItemDB.has_tag(id, "firearm") and gun.tier == i + 1, "%s is a Mk%d gun" % [id, i + 1])
			if i > 0:
				t.check(ItemDB.item_name(id).begins_with("Mk%d " % (i + 1)), "%s says its tier in its name" % id)
				var changed := NEVER.filter(func(stat: String) -> bool: return str(gun.get(stat)) != str(base.get(stat)))
				t.check(changed.is_empty(), "%s hits no harder and fires no faster (changed: %s)" % [id, changed])
				t.check(gun.reload_time < last.reload_time and gun.recoil_kick_deg < last.recoil_kick_deg
						and gun.max_range > last.max_range and gun.mag_size >= last.mag_size,
						"%s reloads quicker, kicks less, reaches further and holds as much as the Mk below" % id)
				t.check(ItemDB.has_tag(id, ItemDB.get_item(ids[0]).tags[2]) and not ItemDB.has_tag(id, "vendor"),
						"%s trains the same mastery track and is never sold" % id)
			if i == 2:
				t.check(absf(base.reload_time / gun.reload_time - 1.1) < 0.02
						and absf(gun.max_range / base.max_range - 1.1) < 0.02 and gun.mag_size > base.mag_size,
						"%s handles about 10%% better than the Mk1, with at least one more round" % id)
			if last != base:
				last.free()
			last = gun
		if last != base:
			last.free()
		base.free()


## The gun's own blueprint makes its Mk2 and Mk3, with upgrade data and the
## same parts as a rig's.
static func _crafting(t: Node) -> void:
	for blueprint: String in FAMILIES:
		var ids: Array = FAMILIES[blueprint]
		t.check(Crafting.made_from(blueprint) == ids, "%s makes %s" % [blueprint, ", ".join(ids)])
		t.check(Crafting.needs(ids[1]).get(Crafting.UPGRADE_DATA, 0) == Crafting.TIER_DATA[2]
				and Crafting.needs(ids[2]).get(Crafting.UPGRADE_DATA, 0) == Crafting.TIER_DATA[3]
				and Crafting.needs(ids[2]).has("engine_coil"),
				"%s's Mk2 and Mk3 cost upgrade data and the valley's parts" % ids[0])
	var stash: Array[String] = ["upgrade_data", "upgrade_data", "upgrade_data", "power_cell", "power_cell",
			"alloy_ingot", "cryo_core"]
	t.check(not Crafting.craft(stash.duplicate(), [], 9999, "dmr_longshot_mk2").ok,
			"a Mk2 needs its blueprint known")
	var made := Crafting.craft(stash, ["bp_dmr_longshot"], 400, "dmr_longshot_mk2")
	t.check(made.ok and stash == ["dmr_longshot_mk2"] and Loadout.fits("primary", "dmr_longshot_mk2"),
			"with the blueprint known, a Mk2 Longshot is crafted and goes in the primary slot")


## Crafted only: never in a loot table or a shop, and a Mk3 never trades.
static func _never_found(t: Node) -> void:
	var found: Array = []
	for world: Script in [ASHFRONT, FROSTLINE]:
		for value: Variant in world.get_script_constant_map().values():
			if value is Array:
				for entry: Variant in value:
					if entry is Dictionary and (entry as Dictionary).has("id"):
						found.append(entry["id"])
	t.check(not found.is_empty(), "the worlds' loot tables can be read")
	for blueprint: String in FAMILIES:
		for id: String in FAMILIES[blueprint].slice(1):
			t.check(id not in found and not Economy.is_shop_item(id), "%s is never found or sold" % id)
		t.check(not Market.tradeable(FAMILIES[blueprint][2]), "%s never goes on the Exchange" % FAMILIES[blueprint][2])
