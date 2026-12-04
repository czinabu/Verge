extends RefCounted
## `--roll-only`, a mode `visual_check.gd` finds by itself: the ground roll
## (Alt, `Actor.dodge_style` "roll") on the Test Range, frozen at five
## points through it, from the player's own first- and third-person camera
## and a camera side on to it. One body and one clip for every view.
##
##   visual_check.tscn -- <dir> --roll-only [--kit id,id,...] [--dirs f,l,r,b,bl,...]
##
## saves `<dir>/roll/<view>_<n>.png` and one sheet, `<dir>/roll/roll.png`,
## a row a view. With `--dirs` the roll goes each of those ways in turn
## (f, b, l, r and the diagonals fl, fr, bl, br, the move keys held as it
## starts), a row from behind and one from a fixed camera above for each.

const RangeStage := preload("res://tests/visual/range.gd")
const VIEWS := ["first", "third", "side"]
const KIT := ["rifle_carbine", "blade_scrap", "boots_thruster", "plate_light"]
const AT := [0.1, 0.3, 0.5, 0.7, 0.9]
const TILE := Vector2i(384, 216)
const DIRS := {"f": Vector2(0, 1), "b": Vector2(0, -1), "l": Vector2(-1, 0), "r": Vector2(1, 0),
	"fl": Vector2(-1, 1), "fr": Vector2(1, 1), "bl": Vector2(-1, -1), "br": Vector2(1, -1)}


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
	var runs: Array = []
	var dirs_at := args.find("--dirs")
	if dirs_at >= 0 and dirs_at + 1 < args.size():
		for d: String in args[dirs_at + 1].split(",", false):
			runs.append([d, "third"])
			runs.append([d, "above"])
	else:
		for view: String in VIEWS:
			runs.append(["", view])
	for run: Array in runs:
		var view: String = run[1]
		var move: Vector2 = DIRS.get(run[0], Vector2.ZERO)
		(staged.hud as CanvasLayer).visible = view == "first" or view == "third"
		if view == "side":
			# Side on to the roll's middle, about 2 m ahead of the start.
			var cam := RangeStage.rig_camera(staged, "side")
			if cam != null:
				cam.global_position = start + Vector3(7.0, 1.1, -2.0)
				cam.look_at(start + Vector3(0.0, 0.7, -2.0))
		elif view == "above":
			# Behind, to the right and above, the whole roll in frame.
			var cam := RangeStage.rig_camera(staged, "side")
			if cam != null:
				cam.fov = 55.0
				cam.global_position = start + Vector3(4.5, 4.0, 5.0)
				cam.look_at(start + Vector3(0.0, 0.4, 0.0))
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
		p.cmd.move = move
		p.cmd.dash = true
		for i in 4:
			await v.get_tree().physics_frame
			if p.dodge_left > 0.0:
				break
		p.cmd.dash = false
		p.cmd.move = Vector2.ZERO
		var row: Array = []
		for n in AT.size():
			var guard := 0
			while p.dodge_left > 0.0 and 1.0 - p.dodge_left / p.roll_time < AT[n] and guard < 2000:
				await v.get_tree().process_frame
				guard += 1
			var path := dir.path_join("%s%s_%d.png" % [run[0] + "_" if run[0] != "" else "", view, n])
			await v._shot(path)
			row.append(path)
		Engine.time_scale = 1.0
		p.set_physics_process(false)
		shots.append(row)
	var sheet := Image.create(TILE.x * AT.size(), TILE.y * shots.size(), false, Image.FORMAT_RGBA8)
	for r in shots.size():
		for c in (shots[r] as Array).size():
			var image := Image.load_from_file(shots[r][c])
			image.convert(Image.FORMAT_RGBA8)
			image.resize(TILE.x, TILE.y)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i(c * TILE.x, r * TILE.y))
	sheet.save_png(dir.path_join("roll.png"))
	print("saved ", dir.path_join("roll.png"))
	raid.queue_free()
