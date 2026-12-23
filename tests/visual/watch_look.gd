extends RefCounted
## `--watch-look-only`: the watch redesign's matched views. The raised watch
## in Frostline's snow (bright) and under Ashfront's red sky (dark), from the
## eyes and from behind, on its three main pages: the carried weapons, the
## open map and the open pack. The body, place, heading and pack are the same
## each run, so a later build shoots the same frames. Drawn on the "High"
## graphics pick (a cloud machine starts on "Lowest").
##
##   visual_check.tscn -- <dir> --watch-look-only [--worlds frostline,ashfront]
##       [--views first,third] [--pages weapon,map,pack]
##
## saves `<world>_<first|third>_<weapon|map|pack>.png`.

const GameSettings := preload("res://core/settings/game_settings.gd")
const RangeShots := preload("res://tests/visual/range.gd")
const KIT := ["rifle_carbine", "blade_scrap", "pistol_service", "plate_light", "helm_seeker"]
const PACK := ["medkit", "scrap_metal", "frame_runner", "wings_glide", "rifle_scrap", "knife_gutter"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	for world_id: String in RangeShots._arg(args, "--worlds", "frostline,ashfront").split(","):
		var raid := Raid.new()
		v.add_child(raid)
		var kit: Array[String] = []
		kit.assign(KIT)
		raid.start(Worlds.get_world(world_id), 42, kit)
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
			bot.global_position += Vector3(0, -200, 0)
		# The quiet mood, held: the war's sky and fog change with the fighting.
		raid.war.intensity = 0.0
		raid.war.set("scale", 0.0)
		var p := raid.player
		for id: String in PACK:
			p.inventory.add_item(id)
		var controller := PlayerController.new()
		controller.setup(p)
		raid.add_child(controller)
		var hud := Hud.new()
		hud.setup(raid, controller)
		raid.add_child(hud)
		await v._settle(60)
		# After the first launch's own pick for this graphics card.
		GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
		GameSettings.render_scale = 0
		GameSettings.apply_graphics()
		# Turned so the palest sky down Frostline's canyon stands behind the
		# card, and with no frosted breath drifting over it.
		if world_id == "frostline":
			controller.yaw = -0.3
			p.cmd.yaw = -0.3
		for skin: Node in p.find_children("*", "", true, false):
			if "breath_range" in skin:
				skin.set("breath_range", 0.0)
		controller.pitch = -0.05
		p.cmd.pitch = -0.05
		controller.wrist_raised = true
		for view: String in RangeShots._arg(args, "--views", "first,third").split(","):
			controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" \
					else PlayerController.ViewMode.THIRD
			controller.camera.make_current()
			for page: String in RangeShots._arg(args, "--pages", "weapon,map,pack").split(","):
				controller.watch_tabs = false
				controller.watch_focus = Hud.Wrist.SLOTS.find(page)
				controller.watch_focus_moved = true
				controller.watch_open = page
				controller.weapon_pick = 0
				controller.map_pick = 2
				controller.pack_pick = 4
				await v._settle(12)
				await v._shot(out_dir.path_join("%s_%s_%s.png" % [world_id, view, page]))
		raid.queue_free()
		await v._settle(5)
