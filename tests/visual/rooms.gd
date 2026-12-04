extends RefCounted
## `--rooms-only`, a mode `visual_check.gd` finds by itself.
## The base's rooms close up, in a well-stocked base (every upgrade, a full
## stash): each room from its doorway, from each back corner and up close
## at its walls, with one display aimed at so its lit corners and card show.
## `--room <id>` for one room, `--style <id>` to lay it out in another style,
## `--tag <t>` for before and after. Prints each view's draws.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
const BaseHudScript := preload("res://core/ui/base_hud.gd")

const STASH := ["rifle_carbine", "rifle_scrap", "smg_stinger", "dmr_longshot", "shotgun_breacher", "pistol_machine",
	"pistol_scrap", "blade_arc", "power_rail_lance", "power_helion", "frame_trooper", "frame_bulwark", "helm_warden",
	"helm_seeker", "visor_scav", "jetpack_mk2", "wings_glide", "chip_blink", "bike_raider", "medkit", "scrap_metal",
	"alloy_ingot", "lattice_shard", "rover_warden", "bike_scrapper"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := ""
	var at := args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = "_" + args[at + 1]
	var only := ""
	at = args.find("--room")
	if at >= 0 and at + 1 < args.size():
		only = args[at + 1]
	var plan := BasePlan.clean(null)
	at = args.find("--style")
	if at >= 0 and at + 1 < args.size() and only != "":
		plan["styles"][only] = args[at + 1]
	var stash: Array[String] = []
	for id: String in STASH:
		if ItemDB.has_item(id):
			stash.append(id)
	var base := HomeBase.new()
	base.show_gear(stash, {"primary": "dmr_longshot", "sidearm": "pistol_machine", "melee": "blade_arc",
			"frame": "frame_trooper", "rig": "jetpack_mk2", "ability": "chip_blink"},
			BaseUpgrades.full(), plan)
	v.add_child(base)
	var hud = BaseHudScript.new()
	hud.setup(base)
	base.add_child(hud)
	# Its aim is set by hand below.
	hud.set_process(false)
	var camera := Camera3D.new()
	camera.fov = 75.0
	base.add_child(camera)
	camera.make_current()
	await v._settle(40)
	for room: String in BasePlan.ROOMS:
		if only != "" and room != only:
			continue
		var xf := base.room_transform(room)
		var views := {
			"door": [Vector3(0.0, 1.8, -0.6), Vector3(0.0, 1.3, -8.0)],
			"left": [Vector3(3.2, 1.8, -1.2), Vector3(-4.5, 1.4, -5.5)],
			"right": [Vector3(-3.2, 1.8, -1.2), Vector3(4.5, 1.4, -5.5)],
			"back": [Vector3(0.5, 1.8, -4.0), Vector3(-0.5, 1.6, -9.75)],
			"from_back": [Vector3(-2.5, 2.2, -8.8), Vector3(1.5, 1.0, -1.0)],
			"corner": [Vector3(3.6, 2.4, -0.5), Vector3(-2.0, 0.4, -4.0)],
		}
		for file: String in views:
			camera.look_at_from_position(base.to_global(xf * views[file][0]), base.to_global(xf * views[file][1]))
			await v._settle(4)
			await v._shot(out_dir.path_join("room_%s_%s%s.png" % [room, file, tag]))
			print("DRAWN %s %s: %d draws, %d objects, %d primitives" % [room, file,
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
					RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		# Aimed at: the player stands before the room's first display and
		# looks at it, so its corners and card show.
		var aimed: HomeBase.Display = null
		for display: Variant in base.displays:
			if is_instance_valid(display) and HomeBase.KIND_ROOMS.get(display.kind, "") == room:
				aimed = display
				break
		if aimed != null:
			var target := aimed.global_position + aimed.global_basis * Vector3(0, float(aimed.get_meta("hit_at", Vector3.ZERO).y), 0)
			var stand := target + aimed.global_basis.z * 2.2
			stand.y = target.y + 0.2
			base.player.global_position = Vector3(stand.x, base.player.global_position.y, stand.z)
			base.focus(aimed)
			hud._show_tag(aimed, hud.describe(aimed)[1])
			# Over the player's shoulder, to the side, so the body never
			# stands between the camera and what it aims at.
			camera.look_at_from_position(stand + aimed.global_basis.x * 0.5 + Vector3(0, 0.1, 0), target)
			await v._settle(4)
			await v._shot(out_dir.path_join("room_%s_aim%s.png" % [room, tag]))
			base.focus(null)
	base.queue_free()
	await v._settle(2)
