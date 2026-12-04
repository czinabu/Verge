extends RefCounted
## `--stations-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --stations-only` shoots every page of the base's
## stations (the locker, the records board's stash and contracts, mastery,
## the fabricator and insurance) flat, as their console shows them, for a
## before-and-after sheet (`--tag`).


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := ""
	var at := args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = "_" + args[at + 1]
	Profile.persist = false
	Profile.reset()
	Profile.welcome_granted = true
	Profile.scrip = 1200
	Profile.add_to_stash(["rifle_carbine", "dmr_longshot", "frame_trooper", "helm_seeker", "boots_thruster",
			"bike_scrapper", "optic_scope", "chip_blink", "bp_jetpack", "bp_dmr_longshot", "upgrade_data",
			"upgrade_data", "upgrade_data", "power_cell", "power_cell", "alloy_ingot", "scrap_metal", "scrap_metal",
			"medkit", "reactor_core", "artifact_cloak", "blade_arc"])
	Profile.blueprints = ["bp_jetpack", "bp_dmr_longshot"]
	Profile.equip("primary", "rifle_carbine")
	Profile.equip("frame", "frame_trooper")
	Profile.mastery.add_xp("rifle", 900)
	Profile.contract("take", str(Profile.contracts_state().get("offers", [""])[0]))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	v.add_child(main)
	await v._settle(30)
	var hub: Hub = main.hub
	hub.refresh({"outcome": "left", "loot": ["power_cell", "alloy_ingot"], "loot_value": 340, "kills": 4,
			"kept_gear": ["rifle_carbine"], "lost": []})
	var shots := [["locker", "loadout"], ["records", "records"], ["records", "jobs"], ["mastery", "mastery"],
			[HomeBase.CRAFT_ID, "craft"], [HomeBase.CRAFT_ID, "insure"]]
	for shot: Array in shots:
		hub.open_station(shot[0])
		hub.console.show_page(hub._sections[shot[1]])
		await v._settle(20)
		var name := "station_%s%s.png" % [shot[1], tag]
		main.hub_screen.get_texture().get_image().save_png(out_dir.path_join(name))
		print("saved ", name)
		hub.close()
		await v._settle(4)
	main.queue_free()
	await v._settle(2)
