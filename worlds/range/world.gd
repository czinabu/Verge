extends WorldDef
## The Test Range: a small, flat world for development only (`dev_only`), so
## renders and tests load in a moment instead of waiting on Ashfront. Never
## offered to players (`Worlds` leaves it out of every list, the portal and
## the plaza); a test or a visual check starts it by id
## (`Worlds.get_world("range")`), and in a dev run the phone's Console app
## opens it from home (`range`). See docs/systems/test-range.md.
##
## Nothing happens here by itself: no war, no events, no storms, no army.
## Its bots are spawned on purpose, of a kind named by their faction
## (`KINDS`): the map's pens, the console's `bots <n> gunners | blades`, or a
## test's `raid._add_bot(marker, false, "gunners")`. The target dummies are
## guards of the "dummy" faction that never see, move or fight back, and
## stand again soon after they fall. Nothing leaves the range: gear is never
## at risk and nothing found here comes home (`gear_at_risk` off).

const MapScript := preload("map.gd")

## Each kind of bot the range can field, by faction. A bot of any other
## faction is a gunner. Gunners and blades are different factions, so with
## both out they fight each other too (a bot-on-bot check).
const KINDS := {
	"gunners": {"name": "Range Gunner", "look": "raider", "health": 100.0, "armor": 0.0,
			"walk": 4.6, "sprint": 7.2, "weapon": "gun", "damage": 10.0, "spread": 3.0, "interval": 0.16},
	"blades": {"name": "Range Blade", "look": "scavenger", "health": 120.0, "armor": 0.0,
			"walk": 5.0, "sprint": 8.2, "weapon": "blade", "damage": 24.0, "windup": 0.5, "reach": 2.4},
	"dummy": {"name": "Target Dummy", "look": "scavenger", "health": 200.0, "armor": 0.0,
			"walk": 0.0, "sprint": 0.0, "weapon": ""},
}
## Each cache's stock (the map's "spawn_cache" markers, meta "loot_source").
const RACKS := {
	"rigs": ["jetpack_mk1", "boots_thruster", "wings_glide"],
	"guns": ["rifle_scrap", "rifle_carbine", "rifle_cell", "pistol_service"],
	"kit": ["medkit", "medkit", "plate_light", "power_cell"],
	# New weapons made by `tools/new_item` (it adds each one here), so a new
	# gun or blade is in hand on the range at once.
	"new": [],
}
## A vehicle bay's marker names the vehicle it holds: "vehicle:<item id>".
const BAY := "vehicle:"
## Further than anywhere on the map, so the dummies' pocket is always awake.
const HALF_REACH := 400.0


func _init() -> void:
	id = "range"
	display_name = "Test Range"
	description = "A flat dev range for renders and tests. Never offered to players."
	dev_only = true
	planet = ""
	bot_count = 0
	max_players = 8
	war_scale = 0.0
	power_weapon_rate = 0.0
	event_interval = 0.0
	warlord_artifact_chance = 0.0
	pod_artifact_chance = 0.0
	gear_at_risk = false
	keep_gear_on_death = true
	spawn_protection = 0.0
	sign_out_time = 3.0
	sign_out_air_time = 3.0
	outpost_sign_out_time = 1.0
	redeploy_delay = 1.0
	bot_respawn_time = 5.0
	guard_respawn_time = 4.0
	# The dummies are guards (a world with no army fields its guards only as
	# encounter pockets), awake wherever anyone is on the range.
	pocket_wake = HALF_REACH
	cache_refill_time = 20.0
	vehicle_respawn_time = 20.0
	bag_lifetime = 30.0


func create_map() -> Node3D:
	return MapScript.new()


## You arrive in what you wear; the racks hold the rest.
func starter_loadout() -> Array[String]:
	return ["rifle_carbine", "blade_scrap", "pistol_service", "jetpack_mk1", "plate_light"] as Array[String]


func roll_loot(source: String, _rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	if source.begins_with(BAY):
		out.append(source.trim_prefix(BAY))
	elif RACKS.has(source):
		for item: String in RACKS[source]:
			if ItemDB.has_item(item):
				out.append(item)
	return out


## A bot of the kind its faction names (`KINDS`). Free of randomness, so a
## client builds the same bot.
func equip_bot(bot: Actor, _rng: RandomNumberGenerator) -> void:
	if bot.faction == "":
		bot.faction = "gunners"
	var row: Dictionary = KINDS.get(bot.faction, KINDS["gunners"])
	bot.set_meta("kind", bot.faction if KINDS.has(bot.faction) else "gunners")
	bot.display_name = row["name"]
	bot.set_meta("look", row["look"])
	bot.walk_speed = row["walk"]
	bot.sprint_speed = row["sprint"]
	bot.health.max_health = row["health"]
	bot.health.health = bot.health.max_health
	bot.health.set_armor(row["armor"])
	match str(row["weapon"]):
		"gun":
			var gun := Gun.new()
			gun.display_name = "Range Rifle"
			gun.damage = row["damage"]
			gun.spread_deg = row["spread"]
			gun.fire_interval = row["interval"]
			gun.reserve_ammo = 600
			gun.headshot_mult = 1.0
			bot.equip_weapon(gun)
		"blade":
			var blade := MeleeWeapon.new()
			blade.display_name = "Range Blade"
			blade.light_damage = row["damage"]
			blade.light_windup = row["windup"]
			blade.heavy_damage = float(row["damage"]) * 1.6
			blade.light_stamina = 0.0
			blade.reach = row["reach"]
			bot.equip_weapon(blade)
		_:
			# A dummy: blind and rooted, so it only stands and takes hits.
			bot.set_meta("sight", 0.0)
			bot.set_meta("fov", 0.0)
