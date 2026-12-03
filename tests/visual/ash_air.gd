extends RefCounted
## `--ash-air-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --ash-air-only` shoots Ashfront's air as a player sees
## it, to compare its look before and after a change: the haze over the far
## city and the rim, the skyline standing on the far land, the smoke in the
## sky and the ash at the camera. Each view twice, quiet and in all-out war
## ("ash_air_<view>_quiet.png", "..._war.png"), on High graphics so the
## ground smoke is drawn. The "player" views stand the player in front of
## the camera, third person, so how dark a body reads against the haze shows.
## ASH_AIR_VIEWS=player_city,low shoots only those, ASH_AIR_STEPS=war only
## that step. ASH_AIR_HIDE=volumetric,glow,particles,skyfire,sunshafts turns those off
## (or any node whose script file has that name),
## to find what a pale patch in a shot comes from.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameSettings.persist = false
	GameSettings.set_value("graphics", GameSettings.GRAPHICS_HIGH)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	v._armed(raid)
	raid.war.cooling = 0.0
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 3000.0
	raid.add_child(camera)
	camera.make_current()
	var ground := func(x: float, z: float) -> float: return float(raid.map.call("ground_height", x, z))
	# Name, from, toward, eye height, whether the player stands in front.
	var views := [
		# Caleb's shots: toward the lit spire and the city past it, and
		# along the far wall, from behind the player.
		["player_city", Vector2(60, 20), Vector2(260, -120), 2.2, true],
		["player_wall", Vector2(-150, 30), Vector2(-330, -10), 2.2, true],
		# Low over the runway, as from the bike: the skyline over the rim.
		["low", Vector2(-205, 4.4), Vector2(-60, 2), 1.4, false],
		# Each wall from the field, and the field from high over a corner.
		["north", Vector2(20, -120), Vector2(40, -330), 2.0, false],
		["east", Vector2(150, 40), Vector2(330, 10), 2.0, false],
		["high", Vector2(-230, 230), Vector2(0, 0), 60.0, false],
	]
	var only := OS.get_environment("ASH_AIR_VIEWS")
	var mood := raid.map.get_node_or_null("WarMood")
	if mood != null:
		mood.set("follow", 100.0)
	var steps := OS.get_environment("ASH_AIR_STEPS")
	var hide := OS.get_environment("ASH_AIR_HIDE").split(",", false)
	for step: Array in [[0.0, "quiet"], [1.0, "war"]]:
		if steps != "" and str(step[1]) not in steps.split(","):
			continue
		raid.war.intensity = step[0]
		await v._settle(30)
		_hide(raid, hide)
		for view: Array in views:
			if only != "" and str(view[0]) not in only.split(","):
				continue
			var from: Vector2 = view[1]
			var to: Vector2 = view[2]
			var eye := Vector3(from.x, ground.call(from.x, from.y) + float(view[3]), from.y)
			var aim := Vector3(to.x, ground.call(to.x, to.y) + 12.0, to.y)
			var player := raid.player
			player.visible = bool(view[4])
			if view[4]:
				var flat := (to - from).normalized()
				var stand := from + flat * 3.4
				player.global_position = Vector3(stand.x, ground.call(stand.x, stand.y) + 0.1, stand.y)
				player.velocity = Vector3.ZERO
				player.cmd.move = Vector2.ZERO
				player.cmd.yaw = atan2(flat.x, flat.y) + PI
				aim = Vector3(to.x, eye.y + 4.0, to.y)
			camera.look_at_from_position(eye, aim)
			await v._settle(50)
			await v._shot(out_dir.path_join("ash_air_%s_%s.png" % [view[0], step[1]]))
		# Smoke in the sky: a piece of the moon coming down past the rim,
		# its trail of puffs hanging, seen from up where a jetpack flies.
		if only == "" or "sky" in only.split(","):
			var doom := raid.map.get_node_or_null("Doom")
			var eye := Vector3(-60, ground.call(-60.0, 120.0) + 32.0, 120)
			var toward := Vector3(0.32, 0.12, -0.86).normalized()
			raid.player.visible = false
			camera.look_at_from_position(eye, eye + toward * 100.0)
			if doom != null:
				doom.set("toward", toward)
				doom.call("_start_fall")
			await v._settle(200)
			await v._shot(out_dir.path_join("ash_air_sky_%s.png" % step[1]))
	raid.queue_free()


## Turns off what `ASH_AIR_HIDE` names, to see what a patch in a shot is.
static func _hide(raid: Node, hide: PackedStringArray) -> void:
	if hide.is_empty():
		return
	var env := (raid.get_tree().get_first_node_in_group(GameSettings.ATMOSPHERE_GROUP) as WorldEnvironment)
	if env != null:
		if "volumetric" in hide:
			env.environment.volumetric_fog_enabled = false
		if "glow" in hide:
			env.environment.glow_enabled = false
	for node: Node in raid.find_children("*", "", true, false):
		if "particles" in hide and node is GPUParticles3D:
			(node as GPUParticles3D).visible = false
		var script := node.get_script() as Script
		var file := script.resource_path.get_file().get_basename() if script != null else ""
		if file in hide and node is Node3D:
			(node as Node3D).visible = false
