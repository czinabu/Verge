extends RefCounted
## `--clothes-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --clothes-only [m] [f] [rm] [rf] [--outfit Field] [worn] [move] [eyes] [drawn]` shoots the modelled
## clothes (`Clothes`) on the Test Range. A build's sheet, `clothes_<outfit>_<build>.png` (no outfit for the field kit),
## has the drawn outfit on the top row and the modelled one below, from
## the front, the back, the chest, the side and the boots. "worn" puts each
## armor frame over it (`clothes_worn_<build>.png`), and "move" runs,
## crouches and aims in it, wears packs and flight rigs and looks out of its
## eyes (`clothes_move_<build>.png`).

const Human := preload("res://core/visual/human.gd")
const MirrorScript := preload("res://core/visual/mirror.gd")
## What "move" shows: [worn besides the carbine, what the body does, from
## where (the body's own space; none is the view from the eyes)].
const MOVES := [["", "run", Vector3(1, 0.1, -0.4)], ["", "sprint", Vector3(-0.8, 0.1, -0.8)],
		["", "crouch", Vector3(0.9, 0.15, -0.6)], ["", "aim", Vector3(-0.8, 0.2, -0.7)],
		["", "look_down", Vector3.ZERO], ["pack_rucksack", "stand", Vector3(0.5, 0.2, 1)],
		["pack_mule", "run", Vector3(-0.8, 0.2, 0.7)], ["jetpack_mk1", "stand", Vector3(-0.5, 0.2, 1)],
		["wings_glide", "stand", Vector3(0.6, 0.2, 1)], ["boots_thruster", "crouch", Vector3(0.8, 0.2, -0.7)]]
const CELL := Vector2i(400, 600)
## [from (the body's own space), how far, how high, field of view]
const VIEWS := [[Vector3(0.35, 0.02, -1), 3.5, 0.92, 36.0], [Vector3(-0.45, 0.05, 1), 3.5, 0.92, 36.0],
		[Vector3(0.3, 0.12, -1), 1.5, 1.28, 34.0], [Vector3(1, 0.1, -0.25), 1.7, 1.1, 34.0],
		[Vector3(0.6, 0.4, -1), 1.2, 0.2, 32.0]]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var builds: Array = Human.BUILDS.filter(func(b: String) -> bool: return args.has(b))
	if builds.is_empty():
		builds = ["m", "f"]
	if args.has("move"):
		for build: String in builds:
			await _move(v, build, out_dir)
		return
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [Loadout.BARE])
	for bot in raid.bots:
		bot.queue_free()
	raid.bots.clear()
	raid.set_physics_process(false)
	var player := raid.player
	player.set_physics_process(false)
	player.active_weapon_index = -1
	player.global_position += Vector3(0, 40, 0)
	await v._settle(10)
	var cam := Camera3D.new()
	raid.add_child(cam)
	cam.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.43, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.77, 0.82)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment = env
	var sun := DirectionalLight3D.new()
	raid.add_child(sun)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-38, 215, 0)
	for build: String in builds:
		if args.has("worn"):
			await _worn(v, cam, player, build, out_dir)
		else:
			var sheet := Image.create(VIEWS.size() * CELL.x, 2 * CELL.y, false, Image.FORMAT_RGB8)
			for row in 2:
				Human.Clothes.enabled = row == 1
				Look.set_appearance(player, look_in(build))
				await _pose(v, player)
				for col in VIEWS.size():
					await _frame(v, cam, player, VIEWS[col])
					_blit(v, sheet, col, row)
					if col == 0:
						print("build %s %s: %d draws, %d triangles in the frame" % [build, "modelled" if row == 1 else "drawn",
								RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
								RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
			sheet.save_png(out_dir.path_join("clothes_%s.png" % (_tag() + build)))
			print("saved clothes_%s.png" % (_tag() + build))


static func look_in(build: String) -> Dictionary:
	var outfit := _outfit()
	return {"build": build, "head": outfit, "body": outfit, "legs": outfit, "feet": outfit, "skin": 2,
			"style": "parted" if build.ends_with("m") else "bob", "hair": 2}


## The outfit asked for (`--outfit Casual_Hoodie`), the field kit by default.
static func _outfit() -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--outfit")
	return args[at + 1] if at >= 0 else "Field"


## What a sheet's file name says of the outfit: nothing for the field kit.
static func _tag() -> String:
	return "" if _outfit() == "Field" else _outfit().to_lower() + "_"


## Under each armor frame, front and back.
static func _worn(v: Node, cam: Camera3D, player: Actor, build: String, out_dir: String) -> void:
	var frames := ["plate_light", "frame_runner", "frame_trooper", "frame_bulwark"]
	Look.set_appearance(player, look_in(build))
	var sheet := Image.create(frames.size() * CELL.x, 2 * CELL.y, false, Image.FORMAT_RGB8)
	for col in frames.size():
		Loadout.wear_frame(player, frames[col])
		await _pose(v, player)
		for row in 2:
			await _frame(v, cam, player, [VIEWS[row][0], 3.0, 0.95, 36.0])
			_blit(v, sheet, col, row)
	Loadout.wear_frame(player, "")
	sheet.save_png(out_dir.path_join("clothes_worn_%s.png" % (_tag() + build)))
	print("saved clothes_worn_%s.png" % (_tag() + build))


## Alive on the Test Range: moving, aiming, with packs and flight rigs.
static func _move(v: Node, build: String, out_dir: String) -> void:
	var sheet := Image.create(5 * CELL.x, 2 * CELL.y, false, Image.FORMAT_RGB8)
	# `drawn` shoots the drawn suit instead, `eyes` only the view from the
	# eyes, whole (`clothes_eyes_<build>.png`).
	Human.Clothes.enabled = not OS.get_cmdline_user_args().has("drawn")
	var eyes := OS.get_cmdline_user_args().has("eyes")
	for i in MOVES.size():
		if eyes and MOVES[i][2] != Vector3.ZERO:
			continue
		var kit: Array[String] = ["rifle_carbine"]
		if MOVES[i][0] != "":
			kit.append(MOVES[i][0])
		var raid := Raid.new()
		v.add_child(raid)
		# Only the frame that is kept is drawn.
		RenderingServer.render_loop_enabled = false
		raid.start(Worlds.get_world("range"), 42, kit)
		v._armed(raid)
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
			bot.global_position += Vector3(0, -300, 0)
		var player := raid.player
		Look.set_appearance(player, look_in(build))
		var controller := PlayerController.new()
		controller.setup(player)
		raid.add_child(controller)
		controller.set_physics_process(false)
		var from: Vector3 = MOVES[i][2]
		controller.view_mode = PlayerController.ViewMode.FIRST if from == Vector3.ZERO else PlayerController.ViewMode.THIRD
		await v._settle(10)
		# Turned to open ground, so a run is a run.
		player.cmd.yaw = player.rotation.y + PI
		for tick in 50:
			var does: String = MOVES[i][1]
			player.cmd.move = Vector2(0, -1) if does in ["run", "sprint"] else Vector2.ZERO
			player.cmd.sprint = does == "sprint"
			player.cmd.crouch = does == "crouch"
			player.cmd.secondary = does == "aim"
			player.cmd.pitch = -1.1 if does == "look_down" else 0.0
			controller.yaw = player.cmd.yaw
			controller.pitch = player.cmd.pitch
			player.cmd.aim_dir = -player.global_basis.z.rotated(player.global_basis.x, player.cmd.pitch)
			await v.get_tree().physics_frame
			await v.get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		player.set_physics_process(false)
		if from == Vector3.ZERO:
			await RenderingServer.frame_post_draw
		else:
			var cam := Camera3D.new()
			raid.add_child(cam)
			cam.make_current()
			await _frame(v, cam, player, [from, 3.0, 0.95, 36.0])
		if eyes:
			v.get_viewport().get_texture().get_image().save_png(out_dir.path_join("clothes_eyes_%s%s.png" % [_tag() + build,
					"" if Human.Clothes.enabled else "_drawn"]))
			raid.queue_free()
			return
		print("move: ", MOVES[i])
		_blit(v, sheet, i % 5, i / 5)
		raid.queue_free()
		await v.get_tree().process_frame
	sheet.save_png(out_dir.path_join("clothes_move_%s.png" % (_tag() + build)))
	print("saved clothes_move_%s.png" % (_tag() + build))


static func _pose(v: Node, player: Node) -> void:
	await v._settle(4)
	var skin: Node = player.get_node("Skin")
	for k in 40:
		skin._process(1.0 / 60.0)
		if k % 4 == 0:
			await v.get_tree().process_frame


static func _frame(v: Node, cam: Camera3D, player: Node3D, view: Array) -> void:
	var at := player.global_position + Vector3(0, view[2], 0)
	cam.fov = view[3]
	cam.global_position = at + player.global_basis * (view[0] as Vector3).normalized() * view[1]
	cam.look_at(at)
	await v._settle(2)
	await RenderingServer.frame_post_draw


static func _blit(v: Node, sheet: Image, col: int, row: int) -> void:
	var frame: Image = v.get_viewport().get_texture().get_image()
	var high := frame.get_height()
	var wide := high * CELL.x / CELL.y
	var cut := frame.get_region(Rect2i((frame.get_width() - wide) / 2, 0, wide, high))
	cut.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	cut.convert(Image.FORMAT_RGB8)
	sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, CELL), Vector2i(col * CELL.x, row * CELL.y))
