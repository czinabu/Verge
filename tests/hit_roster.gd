extends RefCounted
## Every enemy of the launch worlds, built the way its world builds it
## (`WorldDef.equip_bot`, then `make_warlord` for a boss), for the hit zone
## checks (`hit_zone_tests.gd`) and their pictures (`--hitboxes-only`).
## Each row: [label, world, faction, look wanted, boss meta, warlord].

const ROWS := [
	["Legionnaire", "ashfront", "legion", "legionary", "", false],
	["Legion Vanguard", "ashfront", "legion", "vanguard", "", false],
	["Legion Marksman", "ashfront", "legion", "legion_marksman", "", false],
	["Tide Raider", "ashfront", "tide", "tide", "", false],
	["Tide Brute", "ashfront", "tide", "tide_brute", "", false],
	["Tide Runner", "ashfront", "tide", "tide_runner", "", false],
	["Exo Trooper", "ashfront", "legion", "exo", "", false],
	["Kiln Walker", "ashfront", "legion", "walker", "", false],
	["Warlord", "ashfront", "legion", "warlord", "", true],
	["Sand Raider", "dunes", "", "sand_raider", "", false],
	["Dune Marksman", "dunes", "", "dune_marksman", "", false],
	["Scrap Brute", "dunes", "", "scrap_brute", "", false],
	["Salvage Runner", "dunes", "", "salvage_runner", "", false],
	["Dune Burrower", "dunes", "burrower", "dune_burrower", "", false],
	["Wreck Baron", "dunes", "", "baron", "", true],
	["Marsh Stalker", "marsh", "stalker", "marsh_stalker", "", false],
	["Shellback", "marsh", "shellback", "shellback", "", false],
	["Bloater", "marsh", "bloater", "bloater", "", false],
	["Lurker", "marsh", "lurker", "lurker", "", false],
	["Brood Keeper", "marsh", "keeper", "brood_keeper", "", false],
	["Broodling", "marsh", "broodling", "broodling", "", false],
	["Grey Matriarch", "marsh", "stalker", "grey_matriarch", "matriarch", true],
	["Rootmother", "marsh", "keeper", "brood_mother", "rootmother", true],
	["Shellback Elder", "marsh", "shellback", "shellback_elder", "elder", true],
	["Drowned Lurker", "marsh", "lurker", "drowned_lurker", "drowned", true],
	["Warden", "frostline", "warden", "sentinel", "", false],
	["Feral Stalker", "frostline", "feral", "feral", "", false],
	["Engine Sentinel", "frostline", "warden", "colossus", "sentinel", true],
	["Heart Warden", "frostline", "warden", "core_colossus", "heart_warden", true],
	["Crown Zealot", "rift", "", "zealot", "", false],
	["Crown Sharpshooter", "rift", "", "sharpshooter", "", false],
	["Slag Brute", "rift", "", "slag_brute", "", false],
	["Magma Crawler", "rift", "", "magma_crawler", "", false],
	["Cinder Hound", "rift", "hound", "cinder_hound", "", false],
	["Lord of the Crown", "rift", "", "crown_lord", "", true],
	["Leviathan Engine Pod", "rift", "", "ship_part", "leviathan_pod", false],
	["Leviathan Spine Plate", "rift", "", "ship_part", "leviathan_spine", false],
	["Leviathan Turret", "rift", "", "ship_part", "leviathan_turret", false],
]


## A fresh actor built as `row` (not in the tree), or null when no seed
## rolls it.
static func build(row: Array) -> Actor:
	var world := Worlds.get_world(row[1])
	for i in 3000:
		var bot := Actor.new()
		bot.faction = row[2]
		bot.set_meta("zone", 2)
		if row[4] != "":
			bot.set_meta("boss", row[4])
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		world.equip_bot(bot, rng)
		if row[5]:
			world.make_warlord(bot)
		if str(bot.get_meta("look", "")) == row[3]:
			return bot
		bot.free()
	return null
