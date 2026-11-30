extends RefCounted
## `--rig-close-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --rig-close-only [--rigs a,b]` shoots each flight rig close up on a
## worn body, from behind and from the back quarter, so its panel lines,
## lit accents, vents and thruster detail can be judged:
## `rig_close/<rig>_<view>.png`. Wings are shot folded and again spread
## (`spread_back`, `spread_quarter`), and every tier is shot by default so
## the Mk1, Mk2 and Mk3 looks can be compared side by side.


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var rigs := ["jetpack_mk1", "jetpack_mk2", "jetpack_mk3", "wings_glide", "wings_glide_mk2", "wings_glide_mk3",
			"boots_thruster", "boots_thruster_mk2", "boots_thruster_mk3"]
	var at_arg := args.find("--rigs")
	if at_arg >= 0 and at_arg + 1 < args.size():
		rigs = Array(args[at_arg + 1].split(","))
	DirAccess.make_dir_recursive_absolute(out_dir.path_join("rig_close"))
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	raid.player.global_position += Vector3(0, -200, 0)
	var camera := Camera3D.new()
	camera.fov = 35.0
	raid.add_child(camera)
	camera.make_current()
	await v._settle(20)
	for id: String in rigs:
		var p := Actor.new()
		raid.add_child(p)
		Loadout.equip(p, ["frame_trooper", id])
		await v._settle(10)
		p.set_physics_process(false)
		p.global_position = raid.player.global_position + Vector3(0, 208, 0)
		await v._settle(5)
		var fwd := -p.global_basis.z
		var side := p.global_basis.x
		var boots := id.begins_with("boots")
		var at := p.global_position + Vector3(0, 0.15 if boots else 1.35, 0)
		var views := {"back": at - fwd * (1.0 if boots else 1.3) + Vector3(0, 0.1, 0),
				"quarter": at - fwd * 0.9 + side * 0.8 + Vector3(0, 0.25, 0)}
		if boots:
			views["side"] = at + side * 1.0 + Vector3(0, 0.05, 0)
			views["front"] = at + fwd * 1.0 + Vector3(0, 0.15, 0)
		for view: String in views:
			camera.look_at_from_position(views[view], at)
			await v._settle(3)
			await v._shot(out_dir.path_join("rig_close/%s_%s.png" % [id, view]))
		if id.begins_with("wings"):
			# Spread, as in a glide: the skin opens them while the rig says
			# it glides (nothing else steps it, physics being off here).
			p.flight.is_gliding = true
			await v._settle(40)
			var wide := {"spread_back": at - fwd * 3.2 + Vector3(0, 0.6, 0),
					"spread_quarter": at - fwd * 2.4 + side * 1.9 + Vector3(0, 0.9, 0)}
			for view: String in wide:
				camera.look_at_from_position(wide[view], at)
				await v._settle(3)
				await v._shot(out_dir.path_join("rig_close/%s_%s.png" % [id, view]))
		p.queue_free()
		await v._settle(3)
	raid.queue_free()
	await v._settle(3)
