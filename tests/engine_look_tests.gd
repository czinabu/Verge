extends RefCounted
## Checks for how the Stilled Engine looks inside (`worlds/frostline/
## engine_art.gd`, docs/systems/frostline.md "Frozen furnace"): its models are
## cut to the rooms the map builds, the camera is always shown the level it is
## in and the ones beside it, the valley's haze stays outside, and every warm
## pocket is lit.

const MapScript := preload("res://worlds/frostline/map.gd")
const EngineArt := preload("res://worlds/frostline/engine_art.gd")
const CUT_TO := "res://assets/props/ice/engine/cut_to.json"


static func run(t: Node) -> void:
	print("Engine: the look inside")
	_models(t)
	_levels(t)
	_lamps(t)
	await t.frames(1)


## The models match the map: every size `engine_kit.py` read out of map.gd is
## still what map.gd says.
static func _models(t: Node) -> void:
	var cut: Variant = JSON.parse_string(FileAccess.get_file_as_string(CUT_TO))
	var known: Dictionary = (MapScript as GDScript).get_script_constant_map()
	var stale: Array[String] = []
	if cut is Dictionary:
		for key: String in cut:
			if not known.has(key) or not _same(cut[key], known[key]):
				stale.append(key)
	t.check(cut is Dictionary and (cut as Dictionary).size() > 30 and stale.is_empty(),
			"the Engine's models are cut to the map's rooms%s"
			% ("" if stale.is_empty() else " (run tools/blender/ice/engine_kit.py again: %s)" % ", ".join(stale)))
	var missing := 0
	for level: Array in EngineArt.LEVELS:
		for file: String in level:
			if not FileAccess.file_exists(EngineArt.DIR % file) and not ResourceLoader.exists(EngineArt.DIR % file):
				missing += 1
	t.check(missing == 0, "every level has its model")


## Whether a value from the models' record is the map's.
static func _same(was: Variant, now: Variant) -> bool:
	match typeof(now):
		TYPE_VECTOR2:
			return was is Array and was.size() == 2 and _same(was[0], now.x) and _same(was[1], now.y)
		TYPE_VECTOR3:
			return was is Array and was.size() == 3 and _same(was[0], now.x) and _same(was[1], now.y) and _same(was[2], now.z)
		TYPE_ARRAY:
			if not was is Array or was.size() != now.size():
				return false
			for i in was.size():
				if not _same(was[i], now[i]):
					return false
			return true
		TYPE_INT, TYPE_FLOAT:
			return (was is float or was is int) and absf(float(was) - float(now)) < 0.001
	return was == now


## Which level the camera is in, what it is shown and the air round it.
static func _levels(t: Node) -> void:
	var frame := MapScript.engine_frame()
	var g := MapScript.GALLERY_FLOOR
	var d := MapScript.DESCENT_FLOOR
	var spots := [Vector3(0, MapScript.HALL_FLOOR + 2.0, 0), Vector3(12, g + 2.0, 74), Vector3(0, d + 2.0, 170), Vector3(0, d + 2.0, MapScript.HEART_Z)]
	var map: Node3D = MapScript.new()
	var holders: Array[Node3D] = []
	for i in EngineArt.LEVELS.size():
		holders.append(Node3D.new())
	map._engine_levels = holders
	var wrong := 0
	var hazy := 0
	for i in spots.size():
		map._show_engine(frame * (spots[i] as Vector3))
		if not holders[i].visible or (i > 0 and not holders[i - 1].visible) or (i < spots.size() - 1 and not holders[i + 1].visible):
			wrong += 1
		if float(map.get_meta("close_here")) < 0.99:
			hazy += 1
	t.check(wrong == 0, "inside, the camera is shown its own level and the ones next to it")
	t.check(hazy == 0 and float(EngineArt.AIR["fog_height_density"]) == 0.0, "the valley's ground haze is shut out on every level")
	map._show_engine(frame * Vector3(-MapScript.ENGINE_RADIUS - 40.0, MapScript.HALL_FLOOR + 2.0, MapScript.HATCH_Z))
	t.check(holders[0].visible and not holders[1].visible and not holders[2].visible and not holders[3].visible
			and float(map.get_meta("close_here")) == 0.0,
			"from the valley only the hall is drawn, in the valley's own air")
	for holder in holders:
		holder.free()
	map.free()


## The lamps stand in the rooms they light, and each warm pocket has a warm
## one: warmth you can find by eye.
static func _lamps(t: Node) -> void:
	var frame := MapScript.engine_frame()
	var lamps := MapScript.engine_lamps()
	var astray := 0
	var count := 0
	for level in lamps.size():
		for lamp: Array in lamps[level]:
			count += 1
			if not MapScript.inside_engine(frame * (lamp[0] as Vector3)):
				astray += 1
	t.check(lamps.size() == EngineArt.LEVELS.size() and astray == 0, "all %d lamps hang inside the Engine (%d astray)" % [count, astray])
	var g := MapScript.GALLERY_FLOOR
	var d := MapScript.DESCENT_FLOOR
	var pockets := [[0, Vector3(-6.0, MapScript.HALL_FLOOR, -34.0)], [0, Vector3(4.0, g, MapScript.SHAFT_TO_Z - MapScript.SHAFT_LANDING)],
		[1, Vector3(0, g, 74.0)], [2, Vector3(5.0, d, 172.0)], [3, Vector3(0, d, MapScript.DESCENT_TO_Z + 3.0)]]
	var dark := 0
	for pocket: Array in pockets:
		var lit := false
		for lamp: Array in lamps[pocket[0]]:
			var color: Color = lamp[1]
			lit = lit or (color.r > color.b and (lamp[0] as Vector3).distance_to(pocket[1]) < 3.0)
		if not lit:
			dark += 1
	t.check(dark == 0, "every warm pocket has a warm lamp over it")
