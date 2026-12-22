extends RefCounted
## `--rig-close-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --rig-close-only [--rigs a,b] [--frame frame_trooper] [--film]`
## shoots each flight rig close up on a worn body on the Test Range, so its
## plates, lit seams and thrusters can be judged, every tier by default so
## the Mk1, Mk2 and Mk3 looks can be compared side by side:
## `rig_close/<rig>_<view>.png`. Each is shot from behind, the back quarter
## and whole, burning, and boots round the foot; wings are shot spread too
## (`spread_back`, `spread_quarter`), and with `--film` unfolding (`fold00`..).

const RigModel := preload("res://core/visual/rig_model.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var rigs := ["jetpack_mk1", "jetpack_mk2", "jetpack_mk3", "wings_glide", "wings_glide_mk2", "wings_glide_mk3",
			"boots_thruster", "boots_thruster_mk2", "boots_thruster_mk3"]
	var at_arg := args.find("--rigs")
	if at_arg >= 0 and at_arg + 1 < args.size():
		rigs = Array(args[at_arg + 1].split(","))
	var frame := "frame_trooper"
	at_arg = args.find("--frame")
	if at_arg >= 0 and at_arg + 1 < args.size():
		frame = args[at_arg + 1]
	var dir := out_dir.path_join("rig_close")
	DirAccess.make_dir_recursive_absolute(dir)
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
		Loadout.equip(p, [frame, id])
		await v._settle(8)
		p.set_physics_process(false)
		p.global_position = spot
		p.rotation = Vector3.ZERO
		await v._settle(6)
		var at := spot + Vector3(0, 1.3, 0)
		var low := spot + Vector3(0, 0.17, 0)
		key.look_at_from_position(at + Vector3(-2.5, 2.2, 3.2), at)
		var views := {"back": [Vector3(0, 0.1, 1.55), at], "quarter": [Vector3(1.0, 0.35, 1.25), at],
				"body": [Vector3(1.5, 0.65, 3.2), at - Vector3(0, 0.35, 0)]}
		if id.begins_with("boots"):
			views["foot_back"] = [Vector3(0.35, 0.2, 1.1), low]
			views["foot_front"] = [Vector3(0.55, 0.2, -0.95), low]
			views["foot_side"] = [Vector3(1.05, 0.15, 0.35), low]
		for view: String in views:
			await _take(v, camera, views[view][1], views[view][0], dir.path_join("%s_%s.png" % [id, view]))
		p.flight.is_thrusting = true
		await v._settle(6)
		await _take(v, camera, low if id.begins_with("boots") else at - Vector3(0, 0.25, 0), Vector3(0.8, 0.25, 1.5), dir.path_join(id + "_burn.png"))
		p.flight.is_thrusting = false
		if id.begins_with("wings"):
			if "--film" in args:
				var skin := p.get_node("Skin")
				skin.set_process(false)
				for k in 19:
					RigModel.set_wing_spread(skin.get("_rig_back"), k / 18.0)
					await _take(v, camera, at, Vector3(2.2, 0.9, 2.3), dir.path_join("%s_fold%02d.png" % [id, k]))
				RigModel.set_wing_spread(skin.get("_rig_back"), 0.0)
				skin.set_process(true)
			# Spread, as in a glide: the skin opens them while the rig says
			# it glides (nothing else steps it, physics being off here).
			p.flight.is_gliding = true
			await v._settle(40)
			await _take(v, camera, at, Vector3(0, 1.0, 4.0), dir.path_join(id + "_spread_back.png"))
			await _take(v, camera, at + Vector3(0.2, 0, 0), Vector3(1.9, 1.3, 2.6), dir.path_join(id + "_spread_quarter.png"))
		p.queue_free()
		await v._settle(2)
	raid.queue_free()
	await v._settle(3)


static func _take(v: Node, camera: Camera3D, at: Vector3, off: Vector3, file: String) -> void:
	camera.look_at_from_position(at + off, at)
	await v._settle(2)
	await v._shot(file)
