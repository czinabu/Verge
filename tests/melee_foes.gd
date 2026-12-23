extends RefCounted
## The enemies that fight up close, each built the way its world builds it:
## for the animation bench (`--foes`), the films (`--foe-melee-only`) and the
## tests that go over all of them.

## Name -> [world, faction, kind (the bot's "kind" meta, "" for any)].
const ALL := {
	"vanguard": ["ashfront", "legion", "heavy"],
	"tide_brute": ["ashfront", "tide", "heavy"],
	"tide_runner": ["ashfront", "tide", "runner"],
	"scrap_brute": ["dunes", "", "brute"],
	"salvage_runner": ["dunes", "", "runner"],
	"slag_brute": ["rift", "", "brute"],
	"stalker": ["marsh", "stalker", ""],
	"shellback": ["marsh", "shellback", ""],
	"lurker": ["marsh", "lurker", ""],
	"keeper": ["marsh", "keeper", ""],
	"broodling": ["marsh", "broodling", ""],
	"bloater": ["marsh", "bloater", ""],
	"feral": ["frostline", "feral", ""],
	"hound": ["rift", "hound", ""],
	"crawler": ["rift", "", "crawler"],
	"burrower": ["dunes", "burrower", ""],
}
## The ones that are beasts, on the walking skeleton.
const BEASTS: Array[String] = ["stalker", "shellback", "lurker", "keeper", "broodling", "bloater", "feral", "hound",
	"crawler", "burrower"]


## `foe` (a key of `ALL`), not yet in the tree; a kind its world rolls is
## rolled until it comes.
static func build(foe: String) -> Actor:
	var row: Array = ALL[foe]
	var world := Worlds.get_world(row[0])
	for roll in 400:
		var bot := Actor.new()
		bot.faction = row[1]
		bot.set_meta("zone", 1)
		var rng := RandomNumberGenerator.new()
		rng.seed = roll
		world.equip_bot(bot, rng)
		if row[2] == "" or str(bot.get_meta("kind", "")) == row[2]:
			return bot
		bot.free()
	return null
