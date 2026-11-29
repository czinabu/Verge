extends RefCounted
## `--watch-map-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --watch-map-only [world ...]` shoots the maps a player
## reads in the field, from the eyes with a helmet on: the visor's minimap
## top left with the watch down (`map_<world>_visor.png`), the watch raised
## on its Map icon (`_card.png`) and the map opened with a target picked
## (`_open.png`). Frostline and Ashfront unless worlds are named.


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var worlds: Array[String] = []
	var after := args.find("--watch-map-only")
	for i in range(after + 1, args.size()):
		if not args[i].begins_with("--"):
			worlds.append(args[i])
	if worlds.is_empty():
		worlds = ["frostline", "ashfront"]
	for world_id in worlds:
		var raid := Raid.new()
		v.add_child(raid)
		var kit: Array[String] = ["pistol_service", "rifle_scrap", "helm_warden"]
		raid.start(Worlds.get_world(world_id), 42, kit)
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
		var p := raid.player
		var controller := PlayerController.new()
		controller.setup(p)
		raid.add_child(controller)
		var hud := Hud.new()
		hud.setup(raid, controller)
		raid.add_child(hud)
		await v._settle(90)
		p.cmd.pitch = -0.05
		await v._shot(out_dir.path_join("map_%s_visor.png" % world_id))
		controller.wrist_raised = true
		controller.watch_tabs = false
		controller.watch_focus = Hud.Wrist.SLOTS.find("map")
		controller.watch_focus_moved = true
		await v._settle(40)
		await v._shot(out_dir.path_join("map_%s_card.png" % world_id))
		controller.watch_open = "map"
		controller.map_pick = 1
		await v._settle(40)
		await v._shot(out_dir.path_join("map_%s_open.png" % world_id))
		raid.queue_free()
		await v._settle(5)
