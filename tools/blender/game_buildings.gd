## Writes the buildings a world's map wants modelled in Blender, each with
## its archetype, file name and size in the game (the map's
## `building_models`), for `build_buildings.py`:
##   godot --headless --path . -s tools/blender/game_buildings.gd -- ashfront tools/blender/buildings/ashfront.json
extends SceneTree

var _map: Node3D
var _frames := 0
var _seen := -1
var _still := 0


func _process(_delta: float) -> bool:
	var args := OS.get_cmdline_user_args()
	var world: String = args[0] if args.size() > 0 else "ashfront"
	var path: String = args[1] if args.size() > 1 else "user://%s.json" % world
	if _map == null:
		var worlds: Node = root.get_node("Worlds")
		_map = worlds.get_world(world).create_map()
		root.add_child(_map)
		return false
	_frames += 1
	# The map builds a step at a time: wait until its list stops growing.
	var models: Array = _map.call("building_models")
	if models.size() == _seen and _seen > 0:
		_still += 1
	else:
		_still = 0
		_seen = models.size()
	if _still < 30 and _frames < 3000:
		return false
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(JSON.stringify({"world": world, "buildings": models}, "\t", false) + "\n")
	out.close()
	print("game_buildings: %d models to %s" % [models.size(), path])
	return true
