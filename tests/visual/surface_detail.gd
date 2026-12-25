extends RefCounted
## `--surface-detail-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --surface-detail-only [--place base|frostline|ashfront] [--views a,b]`
## shows what `SurfaceDetail` and the ground's finer scans add, on High: each
## view is shot twice in one run, with them off ("_off") and on ("_on"), so
## nothing else differs.

const GameSettings := preload("res://core/settings/game_settings.gd")
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
const FrostMap := preload("res://worlds/frostline/map.gd")
const AshMap := preload("res://worlds/ashfront/map.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var place := "base"
	var at := args.find("--place")
	if at >= 0 and at + 1 < args.size():
		place = args[at + 1]
	var only := PackedStringArray()
	at = args.find("--views")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1].split(",")
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = 1500.0
	var views := {}
	var stage: Node3D
	if place == "base":
		var base := HomeBase.new()
		base.show_gear(["rifle_carbine", "smg_stinger", "dmr_longshot", "frame_trooper", "frame_bulwark", "helm_warden",
				"jetpack_mk2", "bike_raider"], {"primary": "dmr_longshot", "frame": "frame_bulwark", "vehicle": "bike_raider"},
				BaseUpgrades.full(), BasePlan.clean(null))
		v.add_child(base)
		base.player.global_position = Vector3(3, 0.1, 2)
		stage = base
		views["hub"] = [Vector3(5, 2.4, 0), Vector3(-11.0, 1.0, 0)]
		views["range"] = [Vector3(0.0, 2.2, -base.range_from() - 4.0), Vector3(0.0, 1.4, -base.range_from() - 30.0)]
		for room: String in ["garage", "armory", "gear"]:
			var xf := base.room_transform(room)
			views[room] = [xf * Vector3(0.0, 2.0, -0.6), xf * Vector3(0.0, 0.4, -7.0)]
	else:
		var raid := Raid.new()
		v.add_child(raid)
		raid.start(Worlds.get_world(place), 42)
		v._armed(raid)
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
			bot.visible = false
		raid.player.visible = false
		stage = raid
		var up := func(p: Vector2, high: float) -> Vector3: return Vector3(p.x, float(raid.map.call("ground_height", p.x, p.y)) + high, p.y)
		if place == "frostline":
			var frame := FrostMap.engine_frame()
			var hut := FrostMap.shelf_point(205.0, 1.0)
			var floor_at := Vector2(FrostMap.centre(250.0), 250.0)
			views["snow"] = [up.call(floor_at, 1.7), up.call(floor_at + Vector2(-6, -40), 1.0)]
			views["snow_high"] = [up.call(floor_at, 14.0), up.call(floor_at + Vector2(-6, -30), 0.0)]
			views["hut"] = [up.call(hut + Vector2(-4.5, 2.5), 1.7), up.call(hut, 1.4)]
			views["hall"] = [frame * Vector3(0, FrostMap.HALL_FLOOR + 1.7, -34), frame * Vector3(0, FrostMap.HALL_FLOOR + 1.0, 0)]
			views["gallery"] = [frame * Vector3(9, FrostMap.GALLERY_FLOOR + 1.7, 42), frame * Vector3(18, FrostMap.GALLERY_FLOOR + 3.0, 75)]
			raid.map.set_process(true)
		else:
			raid.war.intensity = 0.0
			raid.war.set("scale", 0.0)
			raid.map.get_node("WarMood").follow = 100.0
			var out := Vector2.from_angle(TAU * 2.5 / AshMap.PLAYER_SPAWNS)
			var gate := out * AshMap.SPAWN_RING
			var mouth := Vector2(0.0, AshMap.WORKS_FROM)
			views["yard"] = [up.call(gate + out * 3.0 - out.orthogonal() * 3.5, 1.7), up.call(gate - out * 13.6, 3.0)]
			views["field"] = [up.call(gate - out * 34.0, 1.7), up.call((mouth + AshMap.FORGE_AT) * 0.5, 6.0)]
			views["field_high"] = [up.call(gate - out * 40.0, 16.0), up.call(gate - out * 75.0, 0.0)]
			views["street"] = [up.call(mouth + Vector2(3.0, -6.0), 1.7), up.call(Vector2(-1, 160), 1.5)]
			views["street_back"] = [up.call(Vector2(-3, 128), 1.7), up.call(Vector2(2, 175), 2.5)]
	stage.add_child(camera)
	camera.make_current()
	await v._settle(20)
	# Some stains from close by, wherever the seed laid them.
	var stains := v.get_tree().get_nodes_in_group(SurfaceDetail.STAIN_GROUP)
	print("%s: %d stains, %d rooms" % [place, stains.size(), v.get_tree().get_nodes_in_group(SurfaceDetail.ROOM_GROUP).size()])
	for kind: String in ["rust", "soot", "scorch", "oil"] if place == "ashfront" else []:
		for stain: Decal in stains:
			if str(stain.name).trim_prefix("@").begins_with("Stain_" + kind) and (kind == "oil" or absf(stain.global_basis.y.y) < 0.5) \
					and (kind != "oil" or absf(stain.global_position.x) < 9.0):
				var off := stain.global_basis.y * 9.0 if kind != "oil" else Vector3(1.0, 1.7, 7.0)
				views[kind] = [stain.global_position + off + Vector3(3.0, 0, 0) * absf(stain.global_basis.y.z), stain.global_position]
				break
	for view: String in views:
		if not only.is_empty() and not only.has(view):
			continue
		camera.look_at_from_position(views[view][0], views[view][1])
		for on: bool in [false, true]:
			GameSettings.surface_detail = on
			GameSettings.bounce_light = true
			SurfaceDetail.fit(v.get_tree())
			for probe: Node in v.get_tree().get_nodes_in_group(SurfaceDetail.ROOM_GROUP):
				(probe as Node3D).visible = on
			for mat: Material in Planet._grounds.values():
				if mat is ShaderMaterial:
					(mat as ShaderMaterial).set_shader_parameter("mottle", null if on else 0.0)
			# A room's reflections come a face a frame once it is in view.
			await v._settle((90 if place == "base" else 40) if on else 6)
			await v._shot(out_dir.path_join("%s_%s_%s.png" % [place, view, "on" if on else "off"]))
	stage.queue_free()
