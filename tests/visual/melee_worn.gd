extends RefCounted
## How tired a fighter looks (`ActionPose.worn`): the guard and the ready
## stance at a few levels of stamina, side by side on one sheet a weapon, on
## the Test Range, from the eyes of the one facing them and from the side.
##   visual_check.tscn -- <dir> --melee-worn-only [weapons=<id>,...|fists]
##       [levels=100,55,10] [film]      (run with --fixed-fps 60)
## Saves `<dir>/worn_<weapon>_<view>.png`, a row each for the guard and the
## stance; with `film`, `<dir>/film/<weapon>_<frame>.png`, the foe's guard
## struck again and again by you until it breaks.

const RangeShots := preload("res://tests/visual/range.gd")
const CELL := Vector2i(480, 560)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var weapons: PackedStringArray = ["blade_scrap", "hammer_breaker", "fists"]
	var levels: PackedStringArray = ["100", "55", "10"]
	for arg in args:
		if arg.begins_with("weapons="):
			weapons = arg.trim_prefix("weapons=").split(",")
		elif arg.begins_with("levels="):
			levels = arg.trim_prefix("levels=").split(",")
	var s: Dictionary = await RangeShots.stage(v, ["blade_scrap"])
	var p: Actor = s.player
	var controller: PlayerController = s.controller
	(s.hud as CanvasLayer).visible = false
	controller.set_physics_process(false)
	p.set_physics_process(true)
	p.active_weapon_index = 0
	var at := p.global_position
	var foe: Actor = (s.raid as Raid).spawn_bot("Foe", at + Vector3(0, 0, -2.0), 3, false, "blades", 1)
	await v._settle(3)
	var brain := foe.get_node_or_null("Brain")
	if brain != null:
		brain.queue_free()
	for who: Actor in [p, foe]:
		who.protected_left = 0.0
		who.health.max_health = 9999.0
		who.health.health = 9999.0
	foe.cmd.yaw = PI
	foe.cmd.aim_dir = Vector3.BACK
	var side := Camera3D.new()
	side.fov = 34.0
	(s.raid as Raid).add_child(side)
	side.global_position = at + Vector3(3.6, 1.35, -1.2)
	side.look_at(at + Vector3(0, 0.98, -2.0))
	var front := Camera3D.new()
	front.fov = 50.0
	(s.raid as Raid).add_child(front)
	front.global_position = at + Vector3(0.0, 1.62, 0.2)
	front.look_at(at + Vector3(0, 1.0, -2.0))
	DirAccess.make_dir_recursive_absolute(out_dir)
	for weapon in weapons:
		_arm(foe, weapon)
		if "film" in args:
			_arm(p, weapon)
			await _film(v, p, foe, at, weapon, out_dir.path_join("film"), side)
			continue
		p.global_position = at + Vector3(0, 0, 6)
		for view: String in ["front", "side", "eyes"]:
			var sheet := Image.create(CELL.x * levels.size(), CELL.y * 2, false, Image.FORMAT_RGB8)
			var who := foe
			if view == "eyes":
				_arm(p, weapon)
				who = p
				controller.view_mode = PlayerController.ViewMode.FIRST
				controller.camera.make_current()
				foe.global_position = at + Vector3(0, 0, -12)
				p.global_position = at
			else:
				(front if view == "front" else side).make_current()
				foe.global_position = at + Vector3(0, 0, -2.0)
			for row in 2:
				for col in levels.size():
					who.cmd.secondary = row == 0
					for tick in 60:
						who.thin(1)
						who.stamina = who.max_stamina * float(levels[col]) / 100.0
						RenderingServer.render_loop_enabled = tick >= 58
						await v.get_tree().physics_frame
					await RenderingServer.frame_post_draw
					sheet.blit_rect(_cell(v.get_viewport().get_texture().get_image()), Rect2i(Vector2i.ZERO, CELL),
							Vector2i(CELL.x * col, CELL.y * row))
			who.cmd.secondary = false
			sheet.save_png(out_dir.path_join("worn_%s_%s.png" % [weapon, view]))
			print("worn sheet: %s %s" % [weapon, view])
	RenderingServer.render_loop_enabled = true


static func _arm(who: Actor, weapon: String) -> void:
	if weapon == "fists":
		who.active_weapon_index = Actor.FISTS
		return
	Loadout.refit(who, [weapon])
	who.active_weapon_index = 0


## The middle of the picture, as tall as it is, scaled to a cell.
static func _cell(shot: Image) -> Image:
	shot.convert(Image.FORMAT_RGB8)
	var wide := int(shot.get_height() * float(CELL.x) / CELL.y)
	var cut := shot.get_region(Rect2i((shot.get_width() - wide) / 2, 0, wide, shot.get_height()))
	cut.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
	return cut


## Light after light on a held guard, side on, until it breaks.
static func _film(v: Node, p: Actor, foe: Actor, at: Vector3, weapon: String, dir: String, side: Camera3D) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	side.global_position = at + Vector3(4.6, 1.5, -1.5)
	side.look_at(at + Vector3(0, 0.98, -1.5))
	side.make_current()
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	p.global_position = at + Vector3(0, 0, -0.4)
	foe.global_position = at + Vector3(0, 0, -2.0)
	foe.cmd.secondary = true
	foe.stamina = foe.max_stamina
	RenderingServer.render_loop_enabled = false
	await v._settle(40)
	var frame := 0
	var after := 0
	for tick in 900:
		p.stamina = p.max_stamina
		p.thin(1)
		foe.thin(1)
		p.cmd.primary_pressed = tick % 50 == 0 and after == 0
		p.cmd.primary = p.cmd.primary_pressed
		var draw := tick % 3 == 0
		RenderingServer.render_loop_enabled = draw
		if draw:
			await RenderingServer.frame_post_draw
			v.get_viewport().get_texture().get_image().save_jpg(dir.path_join("%s_%03d.jpg" % [weapon, frame]), 0.9)
			frame += 1
		await v.get_tree().physics_frame
		if foe.stagger_left > 0.3 or after > 0:
			after += 1
			if after > 50:
				break
	foe.cmd.secondary = false
	print("film: %s, %d frames" % [weapon, frame])
