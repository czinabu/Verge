extends WorldDef
## The Concourse: the shared social hub. A safe zone where players meet, show
## off what they have earned, and walk through a gate to deploy. Nothing here
## can hurt anyone and nothing carried here is at risk.

const MapScript := preload("res://worlds/plaza/map.gd")
const PlazaLocals := preload("res://core/social/plaza_locals.gd")


func _init() -> void:
	id = "plaza"
	display_name = "The Concourse"
	portal_view = "res://assets/portal_views/plaza.jpg"
	portal_color = Color(0.6, 0.45, 1.0)
	description = "The safe zone between worlds. Meet people, show off your gear, and step through a gate to deploy."
	safe_zone = true
	music = "plaza"
	bot_count = 0
	# Nothing to protect and nothing to wait for.
	sign_out_time = 1.0
	sign_out_air_time = 1.0
	spawn_protection = 0.0
	# Other players are stepped as the locals are (nothing here is aimed at),
	# and one standing about every fourth tick however near: the crowd at the
	# arrival well cost more than Ashfront's army (performance.md).
	thin_ranges.assign([PlazaLocals.FULL_RANGE, PlazaLocals.THIN_RANGE, PlazaLocals.FAR_RANGE])
	thin_steps.assign([1, 2, 4, PlazaLocals.FAR_STEP])
	rest_thin = 4


func create_map() -> Node3D:
	return MapScript.new()


func prepare_map() -> void:
	MapScript.prepare_shared()


## Arriving with an empty loadout still gives you something to stand in.
func starter_loadout() -> Array[String]:
	var worlds := Worlds.raid_worlds()
	if worlds.is_empty():
		return []
	return worlds[0].starter_loadout()


func can_damage(_attacker: Node, _target: Node, _info: DamageInfo) -> bool:
	return false
