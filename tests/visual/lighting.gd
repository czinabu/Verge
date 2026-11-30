extends RefCounted
## `--lighting-only [world ...]`, a mode `visual_check.gd` finds by itself.
## Each world from the same spots three ways, to compare the lighting:
## "flat" (the old flat ambient fill, no bounce light), "sky" (the shade
## filled from the sky picture, `Look.sky_fill`, with bounce light,
## `GameSettings.bounce_light`) and "sky_agx" (the same with the AgX tone
## curve instead of ACES). Saves `<world>_<spot>_<variant>.png` and a
## side-by-side `<world>_<spot>_sheet.png`. With no world named: Ashfront,
## Frostline and the Concourse.

const GameSettings := preload("res://core/settings/game_settings.gd")
const VARIANTS := ["flat", "sky", "sky_agx"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var ids: Array[String] = []
	for a in args:
		if not a.begins_with("--") and Worlds.get_world(a) != null:
			ids.append(a)
	if ids.is_empty():
		ids.assign(["ashfront", "frostline", "plaza"])
	GameSettings.set_value("graphics", GameSettings.GRAPHICS_HIGH)
	for id in ids:
		await _world(v, out_dir, Worlds.get_world(id))


static func _world(v: Node, out_dir: String, world: WorldDef) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(world, 42)
	v._armed(raid)
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 1500.0
	raid.add_child(camera)
	camera.make_current()
	var p := raid.player.global_position
	var toward := -Vector3(p.x, 0, p.z).normalized()
	var side := toward.cross(Vector3.UP)
	# A few people a few metres ahead, as in the world shots.
	var lineup: Array[Actor] = []
	lineup.assign(raid.bots.slice(0, 3))
	if world.safe_zone:
		for k in 2:
			lineup.append(raid.add_player(["rifle_carbine", "frame_trooper"], {}, ["Vex", "Juno"][k]))
	for i in lineup.size():
		var bot := lineup[i]
		for child in bot.get_children():
			if child is BotBrain:
				child.set_physics_process(false)
		bot.global_position = p + toward * 5.0 + side * (i * 2.0 - 2.0) + Vector3(0, 0.2, 0)
		bot.cmd.move = Vector2.ZERO
		bot.cmd.primary = false
		bot.cmd.yaw = atan2(toward.x, toward.z) + PI
	raid.player.visible = false
	var spots := [
		["people", p - toward * 1.5 + side * 1.0 + Vector3(0, 1.8, 0), p + toward * 5.0 + Vector3(0, 1.1, 0)],
		["street", p + Vector3(0, 1.7, 0) - toward, Vector3(0, 7, 0)],
		["overview", p * 0.45 + Vector3(0, 30, 0), Vector3(0, 2, 0)],
	]
	# The mood would put the sky fill back each frame: hold it still.
	for mood in raid.map.find_children("WarMood", "", true, false):
		mood.set_process(false)
	await v._settle(30)
	for spot: Array in spots:
		camera.look_at_from_position(spot[1], spot[2])
		var paths: Array[String] = []
		for variant: String in VARIANTS:
			_light(raid, variant)
			await v._settle(12)
			var path := out_dir.path_join("%s_%s_%s.png" % [world.id, spot[0], variant])
			await v._shot(path)
			paths.append(path)
		_sheet(paths, out_dir.path_join("%s_%s_sheet.png" % [world.id, spot[0]]))
	raid.queue_free()
	await v._settle(2)


static func _light(raid: Raid, variant: String) -> void:
	for node in raid.find_children("*", "WorldEnvironment", true, false):
		var env := (node as WorldEnvironment).environment
		var flat := variant == "flat"
		env.ambient_light_sky_contribution = 0.0 if flat else Look.sky_fill
		env.ssil_enabled = not flat
		env.tonemap_mode = Environment.TONE_MAPPER_AGX if variant == "sky_agx" else Look.tonemapper


## The variants side by side at half size, in `VARIANTS` order.
static func _sheet(paths: Array[String], out: String) -> void:
	var images: Array[Image] = []
	for path in paths:
		var image := Image.load_from_file(path)
		image.resize(image.get_width() / 2, image.get_height() / 2)
		images.append(image)
	var w := images[0].get_width()
	var h := images[0].get_height()
	var sheet := Image.create(w * images.size(), h, false, images[0].get_format())
	for i in images.size():
		sheet.blit_rect(images[i], Rect2i(0, 0, w, h), Vector2i(w * i, 0))
	sheet.save_png(out)
