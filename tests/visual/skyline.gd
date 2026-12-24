extends RefCounted
## `--skyline-only`: the Concourse's background towers, judged where they are
## looked at from: across the rail at the pilot tower, up from its foot, close
## in as a flier would pass it, and small on the skyline. Every view is fixed
## in world space so a later capture shoots the same frames. Drawn on "High".
## `--views a,b` shoots only those, `--settle 8` waits fewer frames.

const GameSettings := preload("res://core/settings/game_settings.gd")
const MEGACITY := preload("res://worlds/plaza/megacity.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	GameSettings._use_graphics(GameSettings.GRAPHICS_HIGH)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.social_world(), 5)
	if is_instance_valid(raid.player):
		raid.player.visible = false
	var camera := Camera3D.new()
	camera.fov = 75.0
	camera.far = maxf(1500.0, float(raid.map.get_meta("view_far", 1500.0)))
	raid.add_child(camera)
	camera.make_current()
	# Out along the pilot's bearing, and to its right as you look at it.
	var out := MEGACITY._at(1.0, 22.5)
	var right := Vector3(-out.z, 0, out.x)
	var foot := out * MEGACITY.TIE_RADIUS
	var neon := MEGACITY._at(1.0, 67.5)
	var neon_right := Vector3(-neon.z, 0, neon.x)
	var neon_foot := neon * MEGACITY.TIE_RADIUS
	# Name, eye, aim.
	var views := [
		["01_from_rail", out * 236.0 + right * 24.0 + Vector3(0, 1.7, 0), foot + Vector3(0, 48, 0)],
		["02_look_up", out * 236.0 + right * 24.0 + Vector3(0, 1.7, 0), foot + Vector3(0, 170, 0)],
		["03_flying_past", foot - out * 66.0 + right * 40.0 + Vector3(0, 98, 0), foot + Vector3(0, 104, 0)],
		["04_at_the_glass", foot - out * 42.0 + right * 10.0 + Vector3(0, 90, 0), foot - right * 6.0 + Vector3(0, 92, 0)],
		["05_top", foot - out * 130.0 + right * 60.0 + Vector3(0, 330, 0), foot + Vector3(0, 380, 0)],
		["06_from_plaza", Vector3(4.5, 1.7, -58), foot + Vector3(0, 120, 0)],
		# The neon tie tower next round the ring: from the rail, in close, its top.
		["07_neon_rail", neon * 236.0 + neon_right * 20.0 + Vector3(0, 1.7, 0), neon_foot + Vector3(0, 70, 0)],
		["08_neon_glass", neon_foot - neon * 48.0 + neon_right * 16.0 + Vector3(0, 78, 0), neon_foot - neon_right * 2.0 + Vector3(0, 84, 0)],
		["09_neon_top", neon_foot - neon * 120.0 + neon_right * 70.0 + Vector3(0, 330, 0), neon_foot + Vector3(0, 330, 0)],
	]
	var settle := 20
	var at_settle := args.find("--settle")
	if at_settle >= 0 and at_settle + 1 < args.size():
		settle = int(args[at_settle + 1])
	var only := PackedStringArray()
	var at_views := args.find("--views")
	if at_views >= 0 and at_views + 1 < args.size():
		only = args[at_views + 1].split(",")
	for view: Array in views:
		if not only.is_empty() and not only.has(view[0]):
			continue
		camera.look_at_from_position(view[1], view[2])
		await v._settle(settle)
		await v._shot(out_dir.path_join("skyline_%s.png" % view[0]))
		print("  %s: %d draw calls, %d primitives" % [view[0],
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	raid.queue_free()
	await v._settle(2)
