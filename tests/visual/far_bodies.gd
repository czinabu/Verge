extends RefCounted
## `--far-bodies-only`, a mode `visual_check.gd` finds by itself: real bots
## far off against their baked copies (`FarBodies`, `PoseBaker`), on the
## Test Range.
##
##   visual_check.tscn -- <dir> --far-bodies-only [--at 80]
##
## stands gunners and blades in a row `--at` metres (default 80) from a
## fixed camera, some still, some running on the spot, some aiming, and
## saves `far_bodies/far_real.png` (every body real, `far_range` out of
## reach) and `far_bodies/far_copies.png` (the same bodies as copies), and
## `far_bodies/far_real_vs_copies.png`: the row cut out of each and blown
## up six times, real above, copies below. The same again close up
## (`close_*`, the copies forced there) shows what was baked.

const RangeShots := preload("res://tests/visual/range.gd")
const BLOW_UP := 6


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var at := float(RangeShots._arg(args, "--at", "80"))
	var staged: Dictionary = await RangeShots.stage(v, ["rifle_carbine"])
	var raid: Raid = staged.raid
	(staged.hud as CanvasLayer).visible = false
	# The player out of the shot.
	(staged.player as Actor).global_position += Vector3(40, 0, 0)
	var pens := {}
	for marker in raid._map_nodes("spawn_bot"):
		pens[str(marker.get_meta("faction", ""))] = marker
	var stage: Vector3 = raid.map.call("stage")
	var eye := stage + Vector3(0, 1.7, 30)
	var row: Array[Actor] = []
	for i in 6:
		var bot := raid._add_bot(pens["gunners" if i % 2 == 0 else "blades"])
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position = raid._stand(Vector3(stage.x - 7.5 + i * 3.0, 0, eye.z - at))
		bot.cmd.yaw = PI * 0.15 * (i - 2)
		bot.set_meta("far_spot", bot.global_position)
		row.append(bot)
	var cam := Camera3D.new()
	cam.fov = 70.0
	raid.add_child(cam)
	cam.global_position = eye
	cam.look_at(row[2].global_position.lerp(row[3].global_position, 0.5) + Vector3.UP)
	cam.make_current()
	var bodies := FarBodies.of(raid)
	var dir := out_dir.path_join("far_bodies")
	DirAccess.make_dir_recursive_absolute(dir)
	# Bake every look in the row first.
	for i in 3000:
		await v._settle(1)
		_hold_row(row)
		if row.all(func(bot: Actor) -> bool: return bot.get_node("Skin").far):
			break
	for k in PoseBaker.baked:
		print("far bodies: baked ", k)
	print("far bodies: %d of %d drawn as copies" % [row.filter(func(bot: Actor) -> bool: return bot.get_node("Skin").far).size(), row.size()])
	var pairs: Array[Image] = []
	# From where they are drawn as copies, then close up (the copies forced
	# there), to see what was baked.
	for close in [false, true]:
		if close:
			cam.global_position = row[2].global_position.lerp(row[3].global_position, 0.5) + Vector3(0, 1.6, 14)
			cam.look_at(row[2].global_position.lerp(row[3].global_position, 0.5) + Vector3.UP)
		var name := "close" if close else "far"
		for copies in [false, true]:
			bodies.far_range = (0.0 if close else ViewBudget.RANGES[1]) if copies else INF
			bodies.near_margin = 0.0 if close and copies else 6.0
			for i in 40:
				await v._settle(1)
				_hold_row(row)
			var path := dir.path_join("%s_%s.png" % [name, "copies" if copies else "real"])
			await v._shot(path)
			pairs.append(v.get_viewport().get_texture().get_image())
		var sheet := _sheet(cam, row, pairs[-2], pairs[-1], 1 if close else BLOW_UP)
		sheet.save_png(dir.path_join("%s_real_vs_copies.png" % name))
		print("saved ", dir.path_join("%s_real_vs_copies.png" % name))
	raid.queue_free()


## Keeps the row where it stands: the odd ones running on the spot (moving,
## so their run is drawn, but put back each frame).
static func _hold_row(row: Array[Actor]) -> void:
	for i in row.size():
		var bot := row[i]
		bot.cmd.move = Vector2(0, 1) if i % 3 == 1 else Vector2.ZERO
		bot.cmd.secondary = i % 3 == 2
		var spot: Vector3 = bot.get_meta("far_spot")
		bot.global_position = Vector3(spot.x, bot.global_position.y, spot.z)


## The row cut out of both shots and blown up, real above, copies below.
static func _sheet(cam: Camera3D, row: Array[Actor], real: Image, copies: Image, blow_up: int) -> Image:
	var box := Rect2(cam.unproject_position(row[0].global_position), Vector2.ZERO)
	for bot in row:
		box = box.expand(cam.unproject_position(bot.global_position))
		box = box.expand(cam.unproject_position(bot.global_position + Vector3.UP * 2.2))
	box = box.grow(12.0)
	var cut := Rect2i(box).intersection(Rect2i(Vector2i.ZERO, real.get_size()))
	var top := real.get_region(cut)
	var bottom := copies.get_region(cut)
	var size := cut.size * blow_up
	top.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	bottom.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	var sheet := Image.create(size.x, size.y * 2 + 4, false, top.get_format())
	sheet.fill(Color.BLACK)
	sheet.blit_rect(top, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	sheet.blit_rect(bottom, Rect2i(Vector2i.ZERO, size), Vector2i(0, size.y + 4))
	return sheet
