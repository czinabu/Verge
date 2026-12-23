extends RefCounted
## `--foundry-only`: one of the Foundry's modelled blocks up close, the
## tall one with its corner shot off, from fixed spots round it: across the
## street, at a corner, at its foot, along a wall, up at its roofline and
## from mid-field. Every view is fixed to the building, so a later capture
## shoots the same frames.
## Drawn on the "High" graphics pick, the one players get.
## `--building <file>` picks another model, `--views a,b` some views,
## `--settle 10` waits fewer frames a view, `--tag after` names the files.

const GameSettings := preload("res://core/settings/game_settings.gd")
const PILOT := "block_91x160x106_nes"


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.visible = false
	raid.player.visible = false
	# The quiet mood, held: the war's sky and fog change with the fighting.
	raid.war.intensity = 0.0
	raid.war.set("scale", 0.0)
	raid.map.get_node("WarMood").follow = 100.0
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 1500.0
	raid.add_child(camera)
	camera.make_current()
	var file := _arg(args, "--building", PILOT)
	var tag := _arg(args, "--tag", "")
	var settle := int(_arg(args, "--settle", "40"))
	var only := _arg(args, "--views", "")
	var pick: Dictionary = {}
	for b: Dictionary in raid.map.get("_buildings"):
		if b.get("model", {}).get("file", "") == file and pick.is_empty():
			pick = b
	var c: Vector3 = pick["center"]
	var half: Vector3 = (pick["size"] as Vector3) * 0.5
	var top := half.y * 2.0
	# Name, eye and aim as offsets from the building's foot, in metres past
	# its walls (x, z) and over its foot (y).
	var views := [
		["street", Vector3(-half.x - 8.0, 1.7, half.z + 11.0), Vector3(0, top * 0.45, 0)],
		["corner", Vector3(half.x + 3.5, 1.7, half.z + 4.0), Vector3(half.x - 0.5, 3.6, half.z - 0.5)],
		["foot", Vector3(-1.5, 1.6, half.z + 3.2), Vector3(1.5, 0.7, half.z)],
		["wall", Vector3(-half.x - 2.2, 1.7, half.z + 1.0), Vector3(-half.x, 3.6, -half.z)],
		["roofline", Vector3(half.x + 0.5, top + 2.0, half.z + 9.0), Vector3(0, top - 2.0, 0)],
		["back", Vector3(-half.x - 9.0, 1.7, -half.z - 12.0), Vector3(0, top * 0.45, 0)],
		["field", Vector3(-half.x - 36.0, 2.0, half.z + 14.0), Vector3(0, top * 0.5, 0)],
	]
	for view: Array in views:
		if only != "" and not str(view[0]) in only.split(","):
			continue
		var eye: Vector3 = c + (view[1] as Vector3)
		eye.y = float(raid.map.call("ground_height", eye.x, eye.z)) + (view[1] as Vector3).y
		camera.look_at_from_position(eye, c + (view[2] as Vector3))
		await v._settle(settle)
		await v._shot(out_dir.path_join("foundry_%s%s.png" % [view[0], "_" + tag if tag != "" else ""]))
		print("foundry_%s: %d draws, %d primitives" % [view[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	raid.queue_free()


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
