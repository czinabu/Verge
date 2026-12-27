extends WorldDef
## The space sandbox: an empty stretch of space for development only
## (`dev_only`), to fly the prototype ship in (docs/systems/ships.md): a dock
## to board from, rocks to steer round and targets that drift. Never offered
## to players; a dev run's Console opens it from home (`space`), and a test
## starts it by id (`Worlds.get_world("space_range")`). Not the Reach: that is
## a world of its own, later.

const MapScript := preload("map.gd")

## A pad's marker names the ship on it: "vehicle:<item id>".
const PAD := "vehicle:"


func _init() -> void:
	id = "space_range"
	display_name = "Space Sandbox"
	description = "Empty space for flying the prototype ship. Never offered to players."
	dev_only = true
	planet = ""
	space = true
	space_radius = 2400.0
	# A ship flies as far down as up: whoever falls off the dock, the map puts back.
	void_y = -2.0 * space_radius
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
	vehicle_respawn_time = 20.0
	bag_lifetime = 30.0


func create_map() -> Node3D:
	return MapScript.new()


func starter_loadout() -> Array[String]:
	return ["pistol_service", "plate_light"] as Array[String]


func roll_loot(source: String, _rng: RandomNumberGenerator) -> Array[String]:
	return [source.trim_prefix(PAD)] as Array[String] if source.begins_with(PAD) else [] as Array[String]
