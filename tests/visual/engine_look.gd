extends RefCounted
## `--engine-look-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --engine-look-only [--views hall,heart]` shows the
## Engine's inside, only the Engine and the ground it lies in built (no
## walls, no raid), so a view takes seconds on a cloud renderer. The ground
## is there because it dips under the Shaft, where it once hung across the
## way to the galleries unseen by this. Most are from a player's eyes. For
## the squad, the garrison and the keeper in it, use `--engine-only`.

const MapScript := preload("res://worlds/frostline/map.gd")
const EYE := 1.7


## The map with nothing but its Engine and its ground.
class EngineOnly extends MapScript:
	var dressed := false

	func _ready() -> void:
		planet = PlanetTypes.get_type("glacier")
		_seed_layout()
		_build_environment()
		nav_region = NavigationRegion3D.new()
		add_child(nav_region)
		_build_ground()
		_build_engine()
		var art := Look.dressing(self)
		await _dress_engine(art)
		await _dress_used(art)
		Look.dressed(art)
		dressed = true
		set_process(true)


## View -> where it stands and what it looks at, in the drum's own frame.
static func views() -> Dictionary:
	var f := MapScript.HALL_FLOOR
	var g := MapScript.GALLERY_FLOOR
	var d := MapScript.DESCENT_FLOOR
	var step := MapScript.DESCENT_DROP / 3.0
	var c := MapScript.HEART_Z
	return {
		"hatch": [Vector3(-27, f + EYE, -12), Vector3(0, f + 4.0, -11)],
		"hall": [Vector3(-2, f + EYE, -35), Vector3(1, f + 6.0, 0)],
		"hall_back": [Vector3(3, f + EYE, 3), Vector3(-2, f + 6.0, -36)],
		"hall_walk": [Vector3(-17.5, f + 8.0 + EYE, -34), Vector3(2, f + 5.0, 8)],
		"shaft": [Vector3(-4, f + 3.5, 3.5), Vector3(2, f - 20.0, 26)],
		"shaft_foot": [Vector3(-3, g + EYE, 0.5), Vector3(2, g + 8.0, 30)],
		"way_on": [Vector3(0, g + EYE, 20), Vector3(0, g + 3.0, 34)],
		"way_back": [Vector3(0, g + EYE, 46), Vector3(0, g + 3.0, 34)],
		"gallery": [Vector3(10, g + EYE, 40), Vector3(13, g + 3.0, 80)],
		"gallery_walk": [Vector3(18, g + 4.5 + EYE, 50), Vector3(11, g + 2.0, 90)],
		"coolant": [Vector3(-9, g + EYE, 40), Vector3(-14, g + 2.2, 80)],
		"alcove": [Vector3(15, g + EYE, 56), Vector3(25, g + 2.8, 56)],
		"cross": [Vector3(-9, g + EYE, 74), Vector3(6, g + 2.8, 74)],
		"way_down": [Vector3(0, g + EYE, 101), Vector3(0, g + 3.0, 114)],
		"descent": [Vector3(-3, g + 3.0, 116), Vector3(3, g - 18.0, 160)],
		"descent_foot": [Vector3(3, d + EYE, 152), Vector3(-1, d + 5.0, 176)],
		"descent_up": [Vector3(6, d + EYE, 170), Vector3(-3, d + 24.0, 135)],
		"way_heart": [Vector3(0, d + EYE, 164), Vector3(0, d + 3.0, 177)],
		"heart_door": [Vector3(0, d + EYE, c - 38), Vector3(0, d + 11.0, c)],
		"heart": [Vector3(-15, d + EYE, c - 24), Vector3(3, d + 13.0, c + 6)],
		"heart_balcony": [Vector3(-30, d + 9.0 + EYE, c - 12), Vector3(4, d + 8.0, c + 6)],
		"vault": [Vector3(5, d + EYE, c + 10), Vector3(0, d + 5.0, c + 33)],
	}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var all := views()
	var only: PackedStringArray = []
	var at := args.find("--views")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1].split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var map := EngineOnly.new()
	v.add_child(map)
	while not map.dressed:
		await v.get_tree().process_frame
	var frame := MapScript.engine_frame()
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 1500.0
	map.add_child(cam)
	cam.current = true
	for view: String in all:
		if not only.is_empty() and not view in only:
			continue
		var spot: Array = all[view]
		cam.look_at_from_position(frame * (spot[0] as Vector3), frame * (spot[1] as Vector3))
		if view.begins_with("vault"):
			map.set_meta("keepers", {MapScript.HEART_KEEPER: 0})
		# The air has had its time to close in (it eases over two seconds).
		await v._settle(2)
		var mood := map.get_node_or_null("WarMood") as Look.WarMood
		if mood != null:
			mood.close_shown = map.get_meta("close_here", 0.0)
		await v._settle(8)
		await v._shot(out_dir.path_join("engine_%s.png" % view))
		print("%s: %d draws, %d primitives" % [view,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	map.queue_free()
	await v._settle(4)
