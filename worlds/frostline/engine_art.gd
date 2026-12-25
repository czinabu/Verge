extends RefCounted
## How the Stilled Engine looks inside ("frozen furnace", Caleb's pick): dark
## iron, copper windings, ice broken in and the last amber warmth behind the
## plates, warmer the deeper you go. View only: every solid is `map.gd`'s.
##
## Each level is a model (`tools/blender/ice/engine_kit.py`) with its lamps,
## under a holder of its own, and only the levels that can be seen from where
## the camera stands are shown (`SEEN_FROM`): the rock between them hides the
## rest, which the renderer cannot know.

const DIR := "res://assets/props/ice/engine/engine_%s.glb"
## The models each holder carries, from the hatch down (`map.gd`'s
## `engine_depth` gives the holder the camera is in).
const LEVELS := [["hall", "shaft"], ["galleries"], ["descent"], ["heart"]]
## Camera's level -> the levels drawn; the last is for a camera outside.
const SEEN_FROM := [[0, 1], [0, 1, 2], [1, 2, 3], [2, 3], [0]]

const EMBER := Color(1.0, 0.56, 0.2)
const DAY := Color(0.66, 0.82, 1.0)
const GRID := Color(0.2, 1.0, 0.85)
const WARM := Color(1.0, 0.68, 0.36)

## The air inside (`Look.atmosphere`'s `close`), which replaces the valley's:
## its ground haze fills everything under the valley floor.
const AIR := {
	"fog_color": Color(0.05, 0.07, 0.1), "fog_density": 0.6,
	"fog_depth_begin": 14.0, "fog_depth_end": 170.0, "fog_depth_curve": 1.0,
	"fog_height": 0.0, "fog_height_density": 0.0,
	"ambient_color": Color(0.5, 0.56, 0.66), "ambient_energy": 1.7, "sky_fill": 0.0,
	"exposure": 1.1, "saturation": 0.95, "contrast": 1.08, "glow": 0.9,
}

static var _surfaces := {}


## Whether the models are here to be worn (never on a server).
static func ready() -> bool:
	return Look.enabled and ResourceLoader.exists(DIR % "hall")


## The inside's materials by the names the models give their faces, and the
## map's own floors, walls and roofs.
static func surface(kind: String) -> Material:
	if _surfaces.has(kind):
		return _surfaces[kind]
	var mat: Material
	match kind:
		"deck":
			mat = Look.surface("panels", {"tint": Color(0.4, 0.4, 0.42), "metal": 0.15, "scale": 0.24, "grime": 0.0, "snow": 0.2, "snow_patchy": 1.0})
		"wall":
			mat = Look.surface("metal", {"tint": Color(0.5, 0.5, 0.54), "metal": 0.15, "scale": 0.16, "grime": 0.0})
		"roof":
			mat = Look.surface("metal", {"tint": Color(0.36, 0.37, 0.4), "metal": 0.1, "scale": 0.16, "grime": 0.0})
		"grate":
			mat = Look.surface("cladding", {"tint": Color(0.5, 0.5, 0.53), "metal": 0.2, "scale": 1.4, "grime": 0.0, "snow": 0.15, "snow_patchy": 1.0})
		"iron":
			mat = Look.surface("metal", {"tint": Color(0.74, 0.71, 0.7), "metal": 0.2, "scale": 0.33, "grime": 0.12, "snow": 0.35, "snow_patchy": 0.6})
		"steel":
			mat = Look.surface("metal", {"tint": Color(0.9, 0.92, 0.96), "metal": 0.35, "scale": 0.4, "grime": 0.08, "snow": 0.4, "snow_patchy": 0.6})
		"dark":
			mat = Look.surface("metal", {"tint": Color(0.4, 0.39, 0.41), "metal": 0.2, "scale": 0.4, "grime": 0.0, "snow": 0.3, "snow_patchy": 0.7})
		"copper":
			mat = Look.surface("metal", {"tint": Color(1.0, 0.62, 0.42), "metal": 0.35, "scale": 0.5, "grime": 0.0, "saturation": 1.0, "rough_mult": 0.8, "snow": 0.2, "snow_patchy": 1.0})
		"brass":
			mat = Look.surface("metal", {"tint": Color(1.0, 0.8, 0.5), "metal": 0.35, "scale": 0.5, "grime": 0.0, "saturation": 1.0, "rough_mult": 0.85})
		"rust":
			mat = Look.surface("steel_rust", {"tint": Color(0.85, 0.74, 0.66), "metal": 0.1, "grime": 0.0})
		"ice":
			mat = Look.surface("ice", {"tint": Color(0.62, 0.7, 0.78), "saturation": 0.45, "wear": 0.7, "scale": 0.1, "rough_mult": 0.6, "grime": 0.0})
		"frost":
			mat = Look.surface("concrete", {"tint": Color(0.7, 0.76, 0.84), "wear": 0.25, "grime": 0.0, "snow": 0.55})
		"stripe":
			mat = Look.surface("metal", {"tint": Color(0.95, 0.62, 0.12), "metal": 0.1, "scale": 0.5, "grime": 0.0, "saturation": 1.0})
		"ember":
			mat = _lit(EMBER, 1.7)
		"cold":
			mat = _lit(Color(0.35, 0.8, 1.0), 1.5)
		"grid":
			mat = _lit(GRID, 2.6)
		_:
			# The solids a model is worn over, seen only without it.
			mat = Look.surface("metal", {"tint": Color(0.24, 0.26, 0.3), "grime": 0.0, "scale": 0.11})
	_surfaces[kind] = mat
	return mat


static func _lit(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## The Engine's levels, dressed and lit, in the drum's `frame` under `art`:
## one holder a level. `lamps` is `map.gd`'s (`engine_lamps`).
static func dress(art: Node3D, frame: Transform3D, lamps: Array) -> Array[Node3D]:
	var holders: Array[Node3D] = []
	for level in LEVELS.size():
		var holder := Node3D.new()
		holder.name = "EngineLevel%d" % level
		holder.transform = frame
		art.add_child(holder)
		holders.append(holder)
		for file: String in LEVELS[level]:
			if not ready():
				break
			var looks := {}
			for kind: String in ["iron", "steel", "dark", "copper", "brass", "rust", "ice", "frost", "ember", "cold", "grid", "stripe"]:
				looks[kind] = surface(kind)
			var model := Look.building_model(DIR % file, looks)
			if model != null:
				holder.add_child(model)
		for lamp: Array in lamps[level]:
			var light := Look.lamp(lamp[1], lamp[2], lamp[3])
			light.position = lamp[0]
			holder.add_child(light)
		if not await Look.breathe(art):
			return holders
	return holders


## Shows the levels seen from `level` (0 to 3, or 4 for outside).
static func show_from(holders: Array[Node3D], level: int) -> void:
	for i in holders.size():
		if is_instance_valid(holders[i]):
			holders[i].visible = i in SEEN_FROM[level]
