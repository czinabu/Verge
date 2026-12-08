extends RefCounted
## `--vault-only`, a mode `visual_check.gd` finds by itself: a vault over
## the Test Range's waist-high wall and a mantle onto its chest-high block
## (`Actor._try_vault`), frozen at five points through each, from the
## player's own first- and third-person camera and a camera side on. One
## body and one clip for every view.
##
##   visual_check.tscn -- <dir> --vault-only [--kit id,id,...]
##
## saves `<dir>/vault/<move>_<view>_<n>.png` and one sheet,
## `<dir>/vault/vault.png`, a row a move and view.

const RangeStage := preload("res://tests/visual/range.gd")
const VIEWS := ["first", "third", "side"]
const KIT := ["rifle_carbine", "blade_scrap", "plate_light"]
const AT := [0.1, 0.3, 0.5, 0.7, 0.9]
const TILE := Vector2i(384, 216)
## Each move: where the run starts and where the face it runs at stands
## (world, from `worlds/range/map.gd`'s WALLS), running north.
const MOVES := {
	"vault": [Vector3(-22.0, 0.05, 17.0), 14.25],
	"mantle": [Vector3(-22.0, 0.05, 1.2), -2.5],
}


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var kit: Array = KIT.duplicate()
	var at := args.find("--kit")
	if at >= 0 and at + 1 < args.size():
		kit = Array(args[at + 1].split(",", false))
	var staged := await RangeStage.stage(v, kit)
	var raid: Raid = staged.raid
	var p: Actor = staged.player
	var controller: PlayerController = staged.controller
	var dir := out_dir.path_join("vault")
	DirAccess.make_dir_recursive_absolute(dir)
	var shots: Array = []
	for move: String in MOVES:
		var start: Vector3 = MOVES[move][0]
		var face: float = MOVES[move][1]
		for view: String in VIEWS:
			(staged.hud as CanvasLayer).visible = view == "first" or view == "third"
			if view == "side":
				var cam := RangeStage.rig_camera(staged, "side")
				if cam != null:
					cam.fov = 50.0
					cam.global_position = Vector3(start.x + 6.5, 1.3, face - 0.4)
					cam.look_at(Vector3(start.x, 0.8, face - 0.4))
			else:
				controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
				controller.camera.make_current()
			p.global_position = start
			p.velocity = Vector3.ZERO
			p.cmd.yaw = 0.0
			p.set_physics_process(true)
			await v._settle(30)
			# Run at it, jump near the face.
			p.cmd.move = Vector2(0, 1)
			p.cmd.sprint = move == "vault"
			var guard := 0
			while p.vault_left <= 0.0 and guard < 600:
				var press := p.global_position.z < face + 0.75
				p.cmd.jump_pressed = press
				p.cmd.jump = press
				await v.get_tree().physics_frame
				guard += 1
			p.cmd.jump_pressed = false
			p.cmd.jump = false
			if p.vault_left <= 0.0:
				print("vault: no %s started" % move)
			Engine.time_scale = 0.03
			var row: Array = []
			for n in AT.size():
				var wait := 0
				while p.vault_left > 0.0 and p.vault_done() < AT[n] and wait < 4000:
					await v.get_tree().process_frame
					wait += 1
				var path := dir.path_join("%s_%s_%d.png" % [move, view, n])
				await v._shot(path)
				row.append(path)
			Engine.time_scale = 1.0
			p.cmd.move = Vector2.ZERO
			p.cmd.sprint = false
			await v._settle(20)
			p.set_physics_process(false)
			shots.append(row)
	var sheet := Image.create(TILE.x * AT.size(), TILE.y * shots.size(), false, Image.FORMAT_RGBA8)
	for r in shots.size():
		for c in (shots[r] as Array).size():
			var image := Image.load_from_file(shots[r][c])
			image.convert(Image.FORMAT_RGBA8)
			image.resize(TILE.x, TILE.y)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i(c * TILE.x, r * TILE.y))
	sheet.save_png(dir.path_join("vault.png"))
	print("saved ", dir.path_join("vault.png"))
	raid.queue_free()
