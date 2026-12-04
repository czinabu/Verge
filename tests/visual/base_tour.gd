extends RefCounted
## `--base-tour-only`, a mode `visual_check.gd` finds by itself.
## The finished base in its free plan (first styles, steel; the hall, or
## the shape after `--shape`): the hub from four sides, every room from its
## doorway and from inside, the range, and in a two-floor hub the deck and
## the stairs. Quick to run before and after an art pass on the base
## (`--tag before`, then `--tag after`).

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := ""
	var at := args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = "_" + args[at + 1]
	var gear := ["rifle_carbine", "smg_stinger", "dmr_longshot", "shotgun_breacher", "blade_arc",
			"pistol_machine", "optic_scope", "frame_trooper", "frame_bulwark", "helm_warden", "helm_seeker",
			"jetpack_mk2", "wings_glide", "chip_blink", "bike_raider", "medkit", "scrap_metal", "alloy_ingot"]
	var worn := {"primary": "dmr_longshot", "frame": "frame_bulwark", "helmet": "helm_warden", "vehicle": "bike_raider"}
	var shape := "hall"
	var shape_at := args.find("--shape")
	if shape_at >= 0 and shape_at + 1 < args.size():
		shape = args[shape_at + 1]
	var plan := BasePlan.clean(null)
	plan["shape"] = shape
	var base := HomeBase.new()
	base.show_gear(gear, worn, BaseUpgrades.full(), plan)
	v.add_child(base)
	var camera := Camera3D.new()
	camera.fov = 75.0
	base.add_child(camera)
	camera.make_current()
	base.player.global_position = Vector3(3, 0.1, 2)
	await v._settle(40)
	var half := base.room_size * 0.5
	var views := {
		"hub_from_door": [Vector3(0, 3.2, half.z - 1.2), Vector3(0, 1.2 + half.y * 0.3, -6)],
		"hub_from_back": [Vector3(0, 3.0, -half.z + 4.0), Vector3(0, 1.2, half.z)],
		"hub_left": [Vector3(5, 2.4, 0), Vector3(-half.x, 1.4, 0)],
		"hub_right": [Vector3(-5, 2.4, 0), Vector3(half.x, 1.4, 0)],
		"range": [Vector3(0.0, 2.2, -base.range_from() - 4.0), Vector3(0.0, 1.4, -base.range_from() - 30.0)],
	}
	if HomeBase.LOFTS.has(shape):
		var up: float = HomeBase.LOFTS[shape]["up"]
		views["atrium_balcony"] = [Vector3(-half.x + 1.5, up + 1.7, -3.0), Vector3(6, 0.5, 5)]
		views["atrium_stair"] = [Vector3(-3.0, 1.7, 6.0), Vector3(-8.5, up * 0.6, -6.0)]
		views["atrium_up"] = [Vector3(2.0, 1.6, 6.0), Vector3(0, half.y * 2.0, -2.0)]
	if shape == "cliff":
		views["cliff_out_left"] = [Vector3(-8.0, 1.8, 2.0), Vector3(-18.0, -1.0, 20.0)]
		views["cliff_out_right"] = [Vector3(9.0, 1.8, 1.0), Vector3(22.0, 0.5, 30.0)]
		views["cliff_gallery"] = [Vector3(20.0, 2.6, 6.5), Vector3(-20.0, 1.2, -6.0)]
	for room: String in BasePlan.ROOMS:
		var xf := base.room_transform(room)
		views["room_%s_door" % room] = [xf * Vector3(0.0, 2.2, 3.4), xf * Vector3(0.0, 1.2, -7.5)]
		views["room_%s_corner" % room] = [xf * Vector3(2.6, 2.6, -5.5), xf * Vector3(-1.5, 1.0, 1.5)]
	for file: String in views:
		camera.look_at_from_position(base.to_global(views[file][0]), base.to_global(views[file][1]))
		await v._settle(4)
		await v._shot(out_dir.path_join("%s_%s%s.png" % [shape, file, tag]))
		if file.begins_with("hub") or file.begins_with("atrium") or file.begins_with("cliff"):
			# What the view costs to draw, for the PR's budget numbers.
			print("DRAWN %s %s: %d draws, %d objects, %d primitives" % [shape, file,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	base.queue_free()
	await v._settle(2)
