extends RefCounted
## `--range-only`, a mode `visual_check.gd` finds by itself: before-and-after
## renders on the Test Range (docs/systems/test-range.md), which loads in a
## moment where Ashfront takes a long while.
##
##   visual_check.tscn -- <dir> --range-only [--tag before] [--kit id,id,...]
##       [--views first,third,front,side,back,high,wide] [--against <tag>]
##
## stands the player on the stage facing the dummy lane, armed, and saves
## each view to `<dir>/range/<tag>/<view>.png`: "first" and "third" are the
## player's own camera in each mode, the rest the map's fixed camera rig
## ("camera_rig" markers), so two runs frame the same shot exactly. Run it
## on main with `--tag before`, then on your branch with `--tag after
## --against before`: the second run also saves
## `<dir>/range/before_vs_after.png`, each view's pair side by side, one
## row a view. The tag defaults to "now".
##
## Another mode can use the same stage: `stage(v, kit)` starts the range
## and returns {raid, player, controller, hud}, `rig_camera(staged, name)` puts a
## camera on a rig spot, and `shoot_views(v, staged, dir, views)` saves the
## views.

const VIEWS := ["first", "third", "front", "side", "back", "high", "wide"]
const KIT := ["rifle_carbine", "blade_scrap", "pistol_service", "jetpack_mk1", "plate_light"]
## Each view's tile on the compare sheet.
const TILE := Vector2i(480, 270)


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := _arg(args, "--tag", "now")
	var kit: Array = KIT.duplicate()
	if _arg(args, "--kit", "") != "":
		kit = Array(_arg(args, "--kit", "").split(",", false))
	var views: Array = VIEWS.duplicate()
	if _arg(args, "--views", "") != "":
		views = Array(_arg(args, "--views", "").split(",", false))
	var staged := await stage(v, kit)
	var dir := out_dir.path_join("range").path_join(tag)
	await shoot_views(v, staged, dir, views)
	(staged.raid as Node).queue_free()
	var against := _arg(args, "--against", "")
	if against != "":
		compare(out_dir.path_join("range"), against, tag, views)


## Starts the range with `kit`, the player on the stage facing north (the
## dummy lane), drawn weapon in hand, with its own camera and HUD, and
## everything held still: {raid, player, controller, hud}.
static func stage(v: Node, kit: Array = KIT) -> Dictionary:
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, kit)
	v._armed(raid)
	var p := raid.player
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	hud.name = "RangeHud"
	p.global_position = raid.map.call("stage") + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	controller.yaw = 0.0
	controller.pitch = -0.05
	p.cmd.yaw = 0.0
	p.cmd.pitch = controller.pitch
	p.rotation.y = 0.0
	await v._settle(30)
	for bot: Variant in raid.bots:
		if is_instance_valid(bot):
			var brain := (bot as Actor).get_node_or_null("Brain")
			if brain != null:
				brain.set_physics_process(false)
	p.set_physics_process(false)
	controller.set_physics_process(false)
	return {"raid": raid, "player": p, "controller": controller, "hud": hud}


## A camera on the map's rig spot `rig_name`, made current (null if the
## map has no such spot).
static func rig_camera(staged: Dictionary, rig_name: String) -> Camera3D:
	var raid: Raid = staged.raid
	var spot: Dictionary = raid.map.call("rig_spot", rig_name)
	if spot.is_empty():
		return null
	var cam := raid.get_node_or_null("RigCamera") as Camera3D
	if cam == null:
		cam = Camera3D.new()
		cam.name = "RigCamera"
		cam.fov = 40.0
		raid.add_child(cam)
	cam.global_position = spot["at"]
	cam.look_at(spot["look"])
	cam.make_current()
	return cam


## Saves each of `views` ("first", "third" or a rig spot's name) to
## `<dir>/<view>.png`. Returns the files written.
static func shoot_views(v: Node, staged: Dictionary, dir: String, views: Array) -> Array[String]:
	DirAccess.make_dir_recursive_absolute(dir)
	var controller: PlayerController = staged.controller
	var written: Array[String] = []
	for view: String in views:
		# The HUD is the player's: shown from their own camera only.
		(staged.hud as CanvasLayer).visible = view == "first" or view == "third"
		if view == "first" or view == "third":
			controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
			controller.camera.make_current()
		elif rig_camera(staged, view) == null:
			print("range: no rig spot '%s'" % view)
			continue
		await v._settle(30)
		var path := dir.path_join(view + ".png")
		await v._shot(path)
		written.append(path)
	return written


## One sheet of `views` from two runs side by side (`before` left, `after`
## right), one row a view, saved as `<range_dir>/<before>_vs_<after>.png`.
static func compare(range_dir: String, before: String, after: String, views: Array) -> String:
	var rows: Array[String] = []
	for view: String in views:
		if FileAccess.file_exists(range_dir.path_join(before).path_join(view + ".png")) \
				and FileAccess.file_exists(range_dir.path_join(after).path_join(view + ".png")):
			rows.append(view)
	if rows.is_empty():
		print("range: nothing to compare between '%s' and '%s'" % [before, after])
		return ""
	var sheet := Image.create(TILE.x * 2, TILE.y * rows.size(), false, Image.FORMAT_RGBA8)
	for row in rows.size():
		for col in 2:
			var image := Image.load_from_file(range_dir.path_join([before, after][col]).path_join(rows[row] + ".png"))
			image.convert(Image.FORMAT_RGBA8)
			image.resize(TILE.x, TILE.y)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i(col * TILE.x, row * TILE.y))
	var path := range_dir.path_join("%s_vs_%s.png" % [before, after])
	sheet.save_png(path)
	print("saved ", path)
	return path


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
