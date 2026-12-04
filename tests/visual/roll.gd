extends RefCounted
## `--roll-only`, a mode `visual_check.gd` finds by itself: the ground roll
## (Alt, `Actor.dodge_style` "roll") on the Test Range, frozen at five
## points through it, from the player's own first- and third-person camera
## and a camera side on to it. One body and one clip for every view.
##
##   visual_check.tscn -- <dir> --roll-only [--kit id,id,...]
##
## saves `<dir>/roll/<view>_<n>.png` and one sheet, `<dir>/roll/roll.png`,
## a row a view.

const RangeStage := preload("res://tests/visual/range.gd")
const VIEWS := ["first", "third", "side"]
const KIT := ["rifle_carbine", "blade_scrap", "boots_thruster", "plate_light"]
const AT := [0.1, 0.3, 0.5, 0.7, 0.9]
const TILE := Vector2i(384, 216)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var kit: Array = KIT.duplicate()
	var at := args.find("--kit")
	if at >= 0 and at + 1 < args.size():
		kit = Array(args[at + 1].split(",", false))
	var staged := await RangeStage.stage(v, kit)
	var raid: Raid = staged.raid
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	var dir := out_dir.path_join("roll")
	DirAccess.make_dir_recursive_absolute(dir)
	var start: Vector3 = raid.map.call("stage") + Vector3(0, 0.05, 0)
	var shots: Array = []
	for view: String in VIEWS:
		(staged.hud as CanvasLayer).visible = view != "side"
		if view == "side":
			# Side on to the roll's middle, about 2 m ahead of the start.
			var cam := RangeStage.rig_camera(staged, "side")
			if cam != null:
				cam.global_position = start + Vector3(7.0, 1.1, -2.0)
				cam.look_at(start + Vector3(0.0, 0.7, -2.0))
		else:
			controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
			controller.camera.make_current()
		p.global_position = start
		p.velocity = Vector3.ZERO
		p.stamina = p.max_stamina
		p.set_physics_process(true)
		await v._settle(40)
		# Slowed right down so each point is caught on its own frame.
		Engine.time_scale = 0.03
		p.cmd.dash = true
		for i in 4:
			await v.get_tree().physics_frame
			if p.dodge_left > 0.0:
				break
		p.cmd.dash = false
		var row: Array = []
		for n in AT.size():
			var guard := 0
			while p.dodge_left > 0.0 and 1.0 - p.dodge_left / p.roll_time < AT[n] and guard < 2000:
				await v.get_tree().process_frame
				guard += 1
			var path := dir.path_join("%s_%d.png" % [view, n])
			await v._shot(path)
			row.append(path)
		Engine.time_scale = 1.0
		p.set_physics_process(false)
		shots.append(row)
	var sheet := Image.create(TILE.x * AT.size(), TILE.y * VIEWS.size(), false, Image.FORMAT_RGBA8)
	for r in shots.size():
		for c in (shots[r] as Array).size():
			var image := Image.load_from_file(shots[r][c])
			image.convert(Image.FORMAT_RGBA8)
			image.resize(TILE.x, TILE.y)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i(c * TILE.x, r * TILE.y))
	sheet.save_png(dir.path_join("roll.png"))
	print("saved ", dir.path_join("roll.png"))
	raid.queue_free()
