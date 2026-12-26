extends RefCounted
## `--shots-only`, a mode `visual_check.gd` finds by itself: every gun
## family firing on the Test Range, caught the frame after the shot, in the
## first person, the third person and from the side, so a change to the
## firing effects (`ShotFx`) can be checked by eye before and after.
##
##   visual_check.tscn -- <dir> --shots-only [--tag before] [--guns id,id]
##       [--views first,third,side] [--against <tag>] [--after 1]
##
## saves `<dir>/shots/<tag>/<gun>_<view>.png`, with `--against` a sheet
## `<dir>/shots/<before>_vs_<after>.png` (one row a gun and view). `--after`
## is how many frames after the trigger the picture is taken (1 catches the
## muzzle flash; 6 or so the smoke, the casing and the tracer on its way).

const RangeShots := preload("res://tests/visual/range.gd")

## One gun of each effect family (`ShotFx.FAMILIES`).
const GUNS := ["rifle_carbine", "smg_stinger", "dmr_longshot", "shotgun_breacher", "launcher_flak", "pistol_hand_cannon",
		"power_rail_lance", "power_helion", "power_arc_mortar", "power_storm_cannon"]
const VIEWS := ["first", "third", "side"]
const TILE := Vector2i(480, 270)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	var guns: Array = GUNS.duplicate()
	if RangeShots._arg(args, "--guns", "") != "":
		guns = Array(RangeShots._arg(args, "--guns", "").split(",", false))
	var views: Array = VIEWS.duplicate()
	if RangeShots._arg(args, "--views", "") != "":
		views = Array(RangeShots._arg(args, "--views", "").split(",", false))
	var after := int(RangeShots._arg(args, "--after", "1"))
	var dir := out_dir.path_join("shots").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	for id: String in guns:
		var power := ItemDB.has_tag(id, "power")
		var staged: Dictionary = await RangeShots.stage(v, ["rifle_carbine"] if power else [id])
		var p: Actor = staged.player
		if power:
			# Power weapons come off a rack, never from a kit.
			Loadout.set_power(p, id)
			await v._settle(30)
		var controller: PlayerController = staged.controller
		(staged.hud as CanvasLayer).visible = false
		var gun := p.get_active_weapon() as Gun
		if gun == null:
			print("shots: %s drew no gun" % id)
			(staged.raid as Node).queue_free()
			await v._settle(2)
			continue
		for view: String in views:
			if view == "first" or view == "third":
				controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
				controller.camera.make_current()
			else:
				var cam := RangeShots.rig_camera(staged, view)
				if cam == null:
					continue
				# Closer in than the rig's side spot, on the shooter.
				var at := p.global_position
				cam.global_position = at + Vector3(4.2, 1.5, -1.6)
				cam.look_at(at + Vector3(0.0, 1.3, -2.2))
			await v._settle(20)
			gun.ammo_in_mag = maxi(gun.ammo_in_mag, 1)
			gun._fire()
			await v._settle(after)
			await v._shot(dir.path_join("%s_%s.png" % [id, view]))
			# Let everything the shot left fade before the next view.
			await v._settle(90)
		(staged.raid as Node).queue_free()
		await v._settle(2)
	var against := RangeShots._arg(args, "--against", "")
	if against != "":
		compare(out_dir.path_join("shots"), against, tag, guns, views)


static func compare(shots_dir: String, before: String, after: String, guns: Array, views: Array) -> void:
	var rows: Array[String] = []
	for id: String in guns:
		for view: String in views:
			var name := "%s_%s.png" % [id, view]
			if FileAccess.file_exists(shots_dir.path_join(before).path_join(name)) \
					and FileAccess.file_exists(shots_dir.path_join(after).path_join(name)):
				rows.append(name)
	if rows.is_empty():
		return
	var sheet := Image.create(TILE.x * 2, TILE.y * rows.size(), false, Image.FORMAT_RGBA8)
	for row in rows.size():
		for col in 2:
			var image := Image.load_from_file(shots_dir.path_join([before, after][col]).path_join(rows[row]))
			image.convert(Image.FORMAT_RGBA8)
			image.resize(TILE.x, TILE.y)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i(col * TILE.x, row * TILE.y))
	var path := shots_dir.path_join("%s_vs_%s.png" % [before, after])
	sheet.save_png(path)
	print("saved ", path)
