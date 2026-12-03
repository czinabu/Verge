extends RefCounted
## `--body-motion-only`, a mode `visual_check.gd` finds by itself: the whole
## body through every way of moving on foot, on the Test Range, bare handed
## and with each kind of weapon, to see that the trunk, the shoulders and
## both arms move as one body (docs/systems/bodies-and-animation.md, "One
## body moving together").
##
##   visual_check.tscn -- <dir> --body-motion-only [--tag now]
##       [--kits bare,rifle,pistol,blade] [--views side,front,back34]
##       [--moves jog,sprint] [noclear]
##
## saves `<dir>/body_motion/<tag>/<kit>_<view>.png`: one row a move (stand,
## jog, sprint, strafe left and right, a diagonal, a backpedal), six frames
## across, five ticks apart. The body holds still while the skin is fed a
## velocity, so the camera keeps it framed. `noclear` leaves the arms to
## go through the armor (no `Locomotion.arm_clear`, no `WeaponArm.keep_clear`).

const KITS := {
	"bare": [],
	"rifle": ["rifle_carbine"],
	"pistol": ["pistol_service"],
	"blade": ["blade_scrap"],
}
const TILE := Vector2i(240, 300)
const FRAMES := 6
const STEP := 5


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := _arg(args, "--tag", "now")
	var kits := _arg(args, "--kits", "bare,rifle,pistol,blade").split(",")
	var views := _arg(args, "--views", "side,front,back34").split(",")
	var dir := out_dir.path_join("body_motion").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	for kit_name in kits:
		var range_mode: GDScript = load("res://tests/visual/range.gd")
		var staged: Dictionary = await range_mode.stage(v, KITS.get(kit_name, []))
		var raid: Raid = staged.raid
		var p: Actor = staged.player
		var hud: Node = staged.hud
		if hud != null:
			hud.visible = false
		for bot: Variant in raid.bots:
			if is_instance_valid(bot):
				(bot as Node3D).global_position += Vector3(0, -200, 0)
		if KITS.get(kit_name, []).is_empty():
			p.active_weapon_index = -1
			p._refresh_weapon_visuals()
		else:
			for i in p.weapons.size():
				p._draw_weapon(i)
				break
		await v._settle(20)
		var skin := p.get_node_or_null("Skin")
		if args.has("noclear") and skin != null:
			if skin.arm != null:
				skin.arm.keep_clear = false
			if skin.locomotion != null:
				skin.locomotion.arm_clear = 0.0
		var cam := Camera3D.new()
		raid.add_child(cam)
		cam.current = true
		cam.fov = 32.0
		var moves := [
			["stand", Vector3.ZERO],
			["jog", Vector3(0, 0, -p.walk_speed)],
			["sprint", Vector3(0, 0, -p.sprint_speed)],
			["strafe_l", Vector3(-p.walk_speed, 0, 0)],
			["strafe_r", Vector3(p.walk_speed, 0, 0)],
			["diagonal", Vector3(-4.2, 0, -4.2)],
			["back", Vector3(0, 0, p.walk_speed)],
		]
		var only := _arg(args, "--moves", "")
		if only != "":
			moves = moves.filter(func(m: Array) -> bool: return String(m[0]) in only.split(","))
		for view in views:
			var sheet := Image.create(FRAMES * TILE.x, moves.size() * TILE.y, false, Image.FORMAT_RGBA8)
			for row in moves.size():
				var move: Array = moves[row]
				p.velocity = p.global_basis * (move[1] as Vector3)
				p.cmd.sprint = move[0] == "sprint"
				p.cmd.move = Vector2(-(move[1] as Vector3).x, -(move[1] as Vector3).z).normalized()
				for k in 40:
					await v.get_tree().process_frame
				for i in FRAMES:
					for k in STEP:
						await v.get_tree().process_frame
					_frame(cam, p, view)
					await RenderingServer.frame_post_draw
					var frame := v.get_viewport().get_texture().get_image()
					var h := frame.get_height()
					var w := frame.get_width()
					var cw := TILE.x * h / 600
					var ch := TILE.y * h / 600
					var cut := frame.get_region(Rect2i(w / 2 - cw / 2, h / 2 - ch / 2, cw, ch))
					cut.resize(TILE.x, TILE.y)
					cut.convert(Image.FORMAT_RGBA8)
					sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, TILE), Vector2i(i * TILE.x, row * TILE.y))
			var path := dir.path_join("%s_%s.png" % [kit_name, view])
			sheet.save_png(path)
			print("saved ", path)
		raid.queue_free()
		await v._settle(5)


static func _frame(cam: Camera3D, p: Actor, view: String) -> void:
	var at := p.global_position + Vector3(0, 1.0, 0)
	var dir := p.global_basis.x
	match view:
		"front":
			dir = -p.global_basis.z
		"back34":
			dir = (p.global_basis.z + p.global_basis.x * 0.8).normalized()
	cam.global_position = at + dir * 6.0 + Vector3(0, 0.3, 0)
	cam.look_at(at)


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback
