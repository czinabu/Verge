extends RefCounted
## The content checker: every piece of game data is read by something.
## Item stats are copied onto objects by name (`Loadout._apply_stats`,
## `Vehicle.setup`, a mounted gun's seat), so a misspelt key used to be only
## a `push_warning` the first time someone equipped the item, and the value
## was silently lost. This group catches it in CI instead, for every item in
## `ItemDB`, every vehicle's seats and race profile, and every world's data
## (`WorldDef`): the item ids it names, its loot, its contracts and the bots
## it builds. Each check returns a list of problems, so a failure names the
## item and the key; the checks are also fed bad data on purpose, to prove
## they catch it. See docs/systems/content-lint.md.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const Contracts := preload("res://core/economy/contracts.gd")

## The tags that set an item up as an object, in the order they are tried,
## and the class whose properties its stats must name. An item with none of
## these tags is data read by name (`READ_ELSEWHERE`).
const TARGETS := [
	["vehicle", "vehicle"],
	["airship", "vehicle"],
	["mounted", "gun"],
	["firearm", "gun"],
	["melee", "melee"],
	["unarmed", "melee"],  # the bare hands, `Actor.fists`
	["flight_rig", "flight_rig"],
	["ability", "ability"],
	["artifact", "artifact"],
	["helmet", "visor"],
]
## Stat keys read by something other than the object the item's tag sets up,
## by the tag that brings them ("" for any item), and who reads them. A new
## key read this way is added here, next to its reader.
const READ_ELSEWHERE := {
	"": ["weight"],  # CarryLoad, what it weighs to carry
	"armor": ["armor", "heat_signature", "insulation"],  # Loadout.wear_frame, Raid._tick_cold
	"backpack": ["capacity", "pack_size"],  # Loadout.wear_pack, the pack's model
	"consumable": ["heal", "use_time", "walk_only", "body_heat", "insulation", "boost_time", "cold_guard",
			"stamina", "regen", "stamina_cost", "crash_regen", "crash_time"],  # Actor, using it; Boosts
	"attachment": ["model", "zoom", "mult", "lens", "sway", "quiet"],  # Gun.fit, the attachment's model
	"furniture": ["footprint", "color"],  # HomeBase, placing furniture
	"cosmetic": ["outfits", "paint", "trail"],  # ActorSkin and RigTrail, wearing it
	"helmet": ["model"],  # ActorSkin.helmet_design, a helmet modelled in Blender
	"ammo": ["ammo_kind", "stack"],  # Ammo, a stack's kind and size
}
## What a vehicle seat (`Vehicle.seats`) may hold.
## "part", "piece" and "turn" make the seat an airship's weak spot (`Raid`,
## `VehicleModel`).
const SEAT_KEYS := ["offset", "point", "grips", "pegs", "lean", "exit", "gun", "part", "piece", "turn", "arc", "shield", "swivel"]
## What a contract row may hold (`core/economy/contracts.gd`; a favor's
## "ask" is what Rook says, `PlazaLocals`), and must.
const CONTRACT_KEYS := ["title", "stat", "goal", "kind", "scrip", "items", "reward_tag", "ask", "alone"]
const CONTRACT_NEEDS := ["title", "stat", "goal", "kind", "scrip"]
const CONTRACT_KINDS := ["daily", "weekly", "favor"]
## A contract's "stat", whole or before the colon, that `Contracts.amount`
## works out from the result itself. The rest are the life's tally, counted
## by `Raid._count` (found in its source, `counted_stats`).
const RESULT_STATS := ["extracts", "loot_value", "carry", "item"]
## Loot sources the core asks every world for (`Raid`), besides the ones a
## world's own map names in its markers' "loot_source".
const CORE_SOURCES := ["cache", "bot", "crate", "vehicle", "airship_part", "airship_hold"]
## How many seeds each loot source and each bot is rolled with.
const ROLLS := 40


static func run(t: Node) -> void:
	print("Content checker: every stat, vehicle and world's data is read by something")
	var probes := _probes()
	_check_checker(t, probes)
	var item_problems: Array[String] = []
	for id: String in ItemDB.all_ids():
		item_problems.append_array(item_problems_of(id, ItemDB.get_item(id).tags, ItemDB.item_stats(id), probes))
	_report(t, item_problems, "every item's stats name a property of what equips it, or a key read elsewhere (%d items)"
			% ItemDB.all_ids().size())
	var vehicle_problems: Array[String] = []
	for id: String in ItemDB.all_ids():
		if ItemDB.has_tag(id, "vehicle") or ItemDB.has_tag(id, "airship"):
			vehicle_problems.append_array(vehicle_problems_of(id, ItemDB.item_stats(id), probes))
	_report(t, vehicle_problems, "every vehicle's seats, mounted guns and race profile are sound")
	var reads := meta_reads()
	t.check(reads.has("sight") and reads.has("look"), "the bot metas the code reads are found (%d)" % reads.size())
	var worlds: Array = Worlds._worlds.values()
	t.check(worlds.size() >= 2, "every world is checked, the dev ones too (%d)" % worlds.size())
	for world: WorldDef in worlds:
		_report(t, world_problems(world, reads), "%s: its item ids, loot, contracts and bots are sound" % world.id)
	_report(t, contract_problems("core", Contracts.JOBS), "the core contracts are sound")
	for probe: Variant in probes.values():
		if probe is Node:
			probe.free()



static func _report(t: Node, problems: Array[String], what: String) -> void:
	for problem in problems:
		print("        ", problem)
	t.check(problems.is_empty(), what + ("" if problems.is_empty() else " (%d problems above)" % problems.size()))


## One fresh object of each class item stats are copied onto.
static func _probes() -> Dictionary:
	return {"vehicle": VehicleScript.new(), "gun": Gun.new(), "melee": MeleeWeapon.new(),
			"flight_rig": FlightRig.new(), "ability": Ability.new(), "artifact": Artifact.new(), "visor": Visor.new()}


## What equips an item with these tags ("" for an item read only by name).
static func target_of(tags: Array) -> String:
	for entry: Array in TARGETS:
		if entry[0] in tags:
			return entry[1]
	return ""


## What is wrong with one item's stats: a key nothing reads, a value of the
## wrong type for its property, a recoil pattern the gun has no answer for,
## an attachment scaling a stat no gun has.
static func item_problems_of(id: String, tags: Array, stats: Dictionary, probes: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var kind := target_of(tags)
	var target: Object = probes.get(kind)
	for key: String in stats:
		var value: Variant = stats[key]
		if target != null and key in target:
			if not same_type(target.get(key), value):
				out.append("%s: '%s' is %s, but %s.%s is %s" % [id, key, type_string(typeof(value)), kind, key,
						type_string(typeof(target.get(key)))])
			continue
		if _read_elsewhere(key, tags):
			continue
		var near := nearest(key, target)
		out.append("%s: nothing reads stat '%s'%s%s" % [id, key, " on its " + kind if kind != "" else "",
				" (did you mean '%s'?)" % near if near != "" else ""])
	if kind == "gun" and stats.has("recoil_pattern") and not stats.recoil_pattern in Gun.PATTERNS:
		out.append("%s: recoil_pattern '%s' is not one of %s" % [id, stats.recoil_pattern, Gun.PATTERNS])
	if "attachment" in tags:
		var mult: Dictionary = stats.get("mult", {})
		for key: String in mult:
			if not key in probes.gun:
				out.append("%s: its 'mult' scales '%s', which no gun has" % [id, key])
			elif not (mult[key] is float or mult[key] is int):
				out.append("%s: its 'mult' for '%s' is not a number" % [id, key])
	return out


## What is wrong with a vehicle's seats and race profile.
static func vehicle_problems_of(id: String, stats: Dictionary, probes: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for seat: Variant in stats.get("seats", []):
		if not seat is Dictionary:
			out.append("%s: a seat is not a dictionary" % id)
			continue
		for key: String in seat:
			if not key in SEAT_KEYS:
				out.append("%s: nothing reads seat key '%s' (one of %s)" % [id, key, SEAT_KEYS])
		var gun := str(seat.get("gun", ""))
		if gun != "" and not (ItemDB.has_item(gun) and ItemDB.has_tag(gun, "mounted")):
			out.append("%s: a seat's gun '%s' is not an item tagged \"mounted\"" % [id, gun])
	var race: Dictionary = stats.get("race", {})
	for key: String in race:
		if key == "race" or not key in probes.vehicle:
			out.append("%s: its race profile sets '%s', which a vehicle does not have" % [id, key])
		elif not same_type(probes.vehicle.get(key), race[key]):
			out.append("%s: its race profile's '%s' is the wrong type" % [id, key])
	return out


## What is wrong with a world's data: item ids it names that `ItemDB` lacks,
## loot that rolls one, a contract row the board cannot read, a bot built
## with a meta nothing reads or a look `Look` lacks.
static func world_problems(world: WorldDef, reads: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var name := world.id
	for id in world.starter_loadout():
		if not ItemDB.has_item(id) and id != Loadout.BARE:
			out.append("%s: starter_loadout names '%s', which ItemDB lacks" % [name, id])
	for id in world.convoy_vehicles:
		if not (ItemDB.has_item(id) and ItemDB.has_tag(id, "vehicle")):
			out.append("%s: convoy_vehicles names '%s', which is not a vehicle" % [name, id])
	if world.airship_vehicle != "" and not (ItemDB.has_item(world.airship_vehicle) and ItemDB.has_tag(world.airship_vehicle, "airship")):
		out.append("%s: airship_vehicle '%s' is not an item tagged \"airship\"" % [name, world.airship_vehicle])
	var rng := RandomNumberGenerator.new()
	for source in loot_sources(world):
		var seen := {}
		for i in ROLLS:
			rng.seed = i + 1
			for id in world.roll_loot(source, rng):
				if not ItemDB.has_item(id) and not seen.has(id):
					seen[id] = true
					out.append("%s: roll_loot(\"%s\") gives '%s', which ItemDB lacks" % [name, source, id])
	var bad_kit := {}
	for i in ROLLS:
		rng.seed = i + 1
		for id in world.raider_kit(rng):
			if not ItemDB.has_item(id) and id != Loadout.BARE and not bad_kit.has(id):
				bad_kit[id] = true
				out.append("%s: raider_kit gives '%s', which ItemDB lacks" % [name, id])
	if world.contract_tag != "":
		out.append_array(contract_problems(name, world.contract_jobs()))
	out.append_array(bot_problems(world, reads))
	return out


## The loot sources a world is asked for: the core's, and every
## "loot_source" its own scripts give a marker.
static func loot_sources(world: WorldDef) -> Array[String]:
	var out: Array[String] = []
	out.assign(CORE_SOURCES)
	var folder := (world.get_script() as Script).resource_path.get_base_dir()
	var shape := RegEx.create_from_string("\"loot_source\",\\s*\"([a-z0-9_:]+)\"")
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".gd"):
			continue
		for found in shape.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
			# "vehicle:" + id is made up as the map is built.
			if not found.get_string(1) in out and not found.get_string(1).ends_with(":"):
				out.append(found.get_string(1))
	return out


## Every stat a contract can count: the result's own, and every one the
## raid counts into a life's tally (`Raid._count(state, "<stat>...")`).
static func counted_stats() -> Array[String]:
	var out: Array[String] = []
	out.assign(RESULT_STATS)
	var shape := RegEx.create_from_string("_count\\(\\w+,\\s*\"([a-z_]+)")
	for found in shape.search_all(FileAccess.get_file_as_string("res://core/raid/raid.gd")):
		if not found.get_string(1) in out:
			out.append(found.get_string(1))
	return out


## What is wrong with a table of contract rows.
static func contract_problems(owner: String, jobs: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for job: String in jobs:
		var row: Dictionary = jobs[job]
		for key: String in row:
			if not key in CONTRACT_KEYS:
				out.append("%s: contract '%s' has '%s', which the board never reads" % [owner, job, key])
		for key: String in CONTRACT_NEEDS:
			if not row.has(key):
				out.append("%s: contract '%s' lacks '%s'" % [owner, job, key])
		if row.has("kind") and not row.kind in CONTRACT_KINDS:
			out.append("%s: contract '%s' is of kind '%s' (one of %s)" % [owner, job, row.kind, CONTRACT_KINDS])
		if row.has("stat") and not str(row.stat).get_slice(":", 0) in counted_stats():
			out.append("%s: contract '%s' counts '%s', which nothing counts" % [owner, job, row.stat])
		for id: Variant in row.get("items", []):
			if not ItemDB.has_item(str(id)):
				out.append("%s: contract '%s' pays '%s', which ItemDB lacks" % [owner, job, id])
	return out


## Builds bots the way the world does (`equip_bot`), each faction its maps
## name and none, and checks every meta it sets is read by the game and its
## look is one of `Look.SKINS`.
static func bot_problems(world: WorldDef, reads: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var factions: Array[String] = [""]
	for faction in _map_factions(world):
		if not faction in factions:
			factions.append(faction)
	var rng := RandomNumberGenerator.new()
	var reported := {}
	for faction in factions:
		for i in ROLLS / 4:
			rng.seed = i + 1
			var bot := Actor.new()
			bot.faction = faction
			world.equip_bot(bot, rng)
			for meta: StringName in bot.get_meta_list():
				var key := str(meta)
				if not reads.has(key) and not reported.has(key):
					reported[key] = true
					out.append("%s: equip_bot sets meta '%s', which nothing reads" % [world.id, key])
			var look := str(bot.get_meta("look", ""))
			if look != "" and not Look.SKINS.has(look) and not reported.has("look:" + look):
				reported["look:" + look] = true
				out.append("%s: equip_bot dresses a bot in '%s', which is not one of Look.SKINS" % [world.id, look])
			for weapon in bot.weapons:
				weapon.free()
			bot.free()
	return out


## The factions a world's scripts put on its markers ("faction" metas).
static func _map_factions(world: WorldDef) -> Array[String]:
	var out: Array[String] = []
	var folder := (world.get_script() as Script).resource_path.get_base_dir()
	var shape := RegEx.create_from_string("\"faction\",\\s*\"([a-z0-9_]+)\"")
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			for found in shape.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
				if not found.get_string(1) in out:
					out.append(found.get_string(1))
	return out


## Every meta name the game's scripts read with `get_meta` or `has_meta`.
static func meta_reads() -> Dictionary:
	var out := {}
	var shape := RegEx.create_from_string("(?:get_meta|has_meta)\\(\\s*&?\"([A-Za-z0-9_]+)\"")
	for dir in ["res://core", "res://worlds"]:
		_scan(dir, shape, out)
	return out


static func _scan(dir: String, shape: RegEx, out: Dictionary) -> void:
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			for found in shape.search_all(FileAccess.get_file_as_string(dir.path_join(file))):
				out[found.get_string(1)] = true
	for sub in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(sub), shape, out)


## True if `value` can stand in for a property now holding `now`: the same
## type, a whole number for a float (or the other way), anything for an
## untyped property.
static func same_type(now: Variant, value: Variant) -> bool:
	if now == null:
		return true
	var a := typeof(now)
	var b := typeof(value)
	if a == b:
		return true
	var numbers := [TYPE_INT, TYPE_FLOAT]
	if a in numbers and b in numbers:
		return true
	var texts := [TYPE_STRING, TYPE_STRING_NAME]
	return a in texts and b in texts


static func _read_elsewhere(key: String, tags: Array) -> bool:
	if key in READ_ELSEWHERE[""]:
		return true
	for tag: String in READ_ELSEWHERE:
		if tag != "" and tag in tags and key in READ_ELSEWHERE[tag]:
			return true
	return false


## The property of `target` closest in spelling to `key`, if close enough to
## be what was meant.
static func nearest(key: String, target: Object) -> String:
	if target == null:
		return ""
	var best := ""
	var best_score := 0.0
	for prop in target.get_property_list():
		if not prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			continue
		var score := key.similarity(prop.name)
		if score > best_score:
			best = prop.name
			best_score = score
	return best if best_score >= 0.6 else ""


## Feeds the checks bad data, so a pass means something.
static func _check_checker(t: Node, probes: Dictionary) -> void:
	var gun_tags := ["weapon", "firearm", "rifle"]
	var typo := item_problems_of("probe_rifle", gun_tags, {"damge": 20.0}, probes)
	t.check(typo.size() == 1 and typo[0].contains("'damge'") and typo[0].contains("did you mean 'damage'"),
			"a misspelt gun stat is caught, with the property it meant (%s)" % [typo])
	t.check(item_problems_of("probe_rifle", gun_tags, {"damage": "lots"}, probes).size() == 1
			and item_problems_of("probe_rifle", gun_tags, {"mag_size": 30, "damage": 20}, probes).is_empty(),
			"a stat of the wrong type is caught; a whole number for a float is fine")
	t.check(item_problems_of("probe_rifle", gun_tags, {"recoil_pattern": "wobble"}, probes).size() == 1,
			"a recoil pattern the gun has no answer for is caught")
	t.check(item_problems_of("probe_bike", ["vehicle"], {"max_sped": 30.0}, probes).size() == 1
			and item_problems_of("probe_plate", ["armor"], {"armor": 30.0, "weight": 4.0}, probes).is_empty()
			and item_problems_of("probe_plate", ["armor"], {"armour": 30.0}, probes).size() == 1,
			"a vehicle's typo and an armor frame's are caught; keys read elsewhere pass")
	t.check(item_problems_of("probe_grip", ["attachment", "grip"], {"mult": {"spred_deg": 0.8}}, probes).size() == 1,
			"an attachment scaling a stat no gun has is caught")
	t.check(vehicle_problems_of("probe_rover", {"seats": [{"offset": Vector3.ZERO, "gunn": "x"}],
			"race": {"max_speed": 30.0, "grip_x": 1.0}}, probes).size() == 2,
			"a vehicle's misspelt seat key and race key are caught")
	t.check(contract_problems("probe", {"bad": {"title": "x", "stat": "kils", "goal": 1, "kind": "dayly",
			"scrip": 10, "items": ["no_such_item"], "scip": 5}}).size() == 4,
			"a contract's unknown key, kind, stat and item are caught")
