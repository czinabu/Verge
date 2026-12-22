extends RefCounted
## SCRATCH `--rig-pick-only --style now|a|b [--rigs a,b]`.
const RigModel := preload("res://core/visual/rig_model.gd")
const Concept := preload("res://core/visual/rig_concept.gd")

static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var style := args[args.find("--style") + 1]
	var rigs := ["jetpack_mk2", "wings_glide_mk2", "boots_thruster_mk2"]
	if args.find("--rigs") >= 0:
		rigs = Array(args[args.find("--rigs") + 1].split(","))
	if style != "now":
		var maker := Concept.new()
		maker.style = "b"
		maker.dark_paint = style == "c"
		RigModel.concept = maker
		RigModel.hard_cuffs = true
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	var spot: Vector3 = raid.map.call("stage") + Vector3(0, 60, 0)
	var camera := Camera3D.new()
	camera.fov = 32.0
	raid.add_child(camera)
	camera.make_current()
	var key := SpotLight3D.new()
	key.light_energy = 5.0
	key.spot_range = 12.0
	key.spot_angle = 40.0
	raid.add_child(key)
	for id: String in rigs:
		var p := Actor.new()
		raid.add_child(p)
		Loadout.equip(p, ["frame_trooper", id])
		await v._settle(8)
		p.set_physics_process(false)
		p.global_position = spot
		p.rotation = Vector3.ZERO
		await v._settle(6)
		var at := spot + Vector3(0, 1.3, 0)
		key.look_at_from_position(at + Vector3(-2.5, 2.2, 3.2), at)
		var views := {"back": [at + Vector3(0, 0.1, 1.55), at], "quarter": [at + Vector3(1.0, 0.35, 1.25), at], "body": [at + Vector3(1.5, 0.3, 3.2), at - Vector3(0, 0.35, 0)]}
		if id.begins_with("boots"):
			var low := spot + Vector3(0, 0.17, 0)
			views["foot_back"] = [low + Vector3(0.35, 0.2, 1.1), low]
			views["foot_front"] = [low + Vector3(0.55, 0.2, -0.95), low]
			views["foot_side"] = [low + Vector3(1.05, 0.15, 0.35), low]
		for view: String in views:
			camera.look_at_from_position(views[view][0], views[view][1])
			await v._settle(2)
			await v._shot(out_dir.path_join("%s_%s_%s.png" % [style, id, view]))
		if not id.begins_with("wings"):
			# Burning, to see the flame's shape.
			p.flight.is_thrusting = true
			await v._settle(6)
			var aim: Vector3 = spot + Vector3(0, 0.1, 0) if id.begins_with("boots") else at - Vector3(0, 0.25, 0)
			camera.look_at_from_position(aim + Vector3(0.8, 0.25, 1.5), aim)
			await v._settle(2)
			await v._shot(out_dir.path_join("%s_%s_burn.png" % [style, id]))
		if id.begins_with("wings"):
			var skin := p.get_node("Skin")
			var back: Node3D = skin.get("_rig_back")
			for film: Array in [["fold", Vector3(0.4, 0.4, 3.5)], ["foldq", Vector3(2.2, 0.9, 2.3)]]:
				camera.look_at_from_position(at + film[1], at + Vector3(0, -0.05, 0))
				for k in 19:
					skin.set_process(false)
					RigModel.set_wing_spread(back, k / 18.0)
					await v._settle(1)
					await v._shot(out_dir.path_join("%s_%s_%s%02d.png" % [style, id, film[0], k]))
			skin.set_process(true)
			p.flight.is_gliding = true
			await v._settle(40)
			camera.look_at_from_position(at + Vector3(0.0, 1.0, 4.0), at)
			await v._settle(2)
			await v._shot(out_dir.path_join("%s_%s_spread.png" % [style, id]))
			camera.look_at_from_position(at + Vector3(1.9, 1.3, 2.6), at + Vector3(0.2, 0, 0))
			await v._settle(2)
			await v._shot(out_dir.path_join("%s_%s_spreadq.png" % [style, id]))
		p.queue_free()
		await v._settle(2)
	raid.queue_free()
	await v._settle(2)
