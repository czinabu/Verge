extends RefCounted
## `--holo-text-only`, a mode `visual_check.gd` finds by itself: the floating
## world text (`HoloText`) on the Test Range, a sample of each kind of label
## the game makes (a portal sign, a local's name tag, the arena's title, a
## wall sign, a board of rows, a coloured stall sign), in rows for each
## style, from near and far, in daylight.
##
##   visual_check.tscn -- <dir> --holo-text-only
##
## saves `<dir>/holo_text/<style>_<near|far>.png` for "plain" (as built,
## undressed), "words" (the hologram words alone) and "plate" (as `Look`
## dresses them in the game: a plate and its faint projection behind the
## words that float), and `<dir>/holo_text/sheet.png`, every shot in
## one sheet: one row a style.

const RangeShots := preload("res://tests/visual/range.gd")
const STYLES := ["plain", "words", "plate"]
const TILE := Vector2i(640, 360)


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var staged := await RangeShots.stage(v, ["rifle_carbine"])
	var raid: Raid = staged.raid
	(staged.hud as CanvasLayer).visible = false
	(staged.player as Node3D).visible = false
	var dir := out_dir.path_join("holo_text")
	DirAccess.make_dir_recursive_absolute(dir)
	var origin: Vector3 = raid.map.call("stage") + Vector3(0, 0, -14)
	var cam := Camera3D.new()
	cam.fov = 55.0
	raid.add_child(cam)
	cam.make_current()
	var shots: Array[String] = []
	for style: String in STYLES:
		var set := _samples(origin, style)
		# As built, the words alone, or as `Look` dresses them in the game.
		for label: Variant in set.find_children("*", "Label3D", true, false):
			if style == "plain":
				(label as Label3D).set_meta("holo", false)
			elif style == "words":
				(label as Label3D).set_meta("holo_plate", false)
		raid.add_child(set)
		await v._settle(4)
		for spot: Array in [["near", Vector3(0, 2.6, 7.5)], ["far", Vector3(4, 4.0, 28.0)]]:
			cam.global_position = origin + (spot[1] as Vector3)
			cam.look_at(origin + Vector3(0, 2.6, 0))
			await v._settle(20)
			var path := dir.path_join("%s_%s.png" % [style, spot[0]])
			await v._shot(path)
			shots.append(path)
		set.queue_free()
		await v._settle(2)
	var sheet := Image.create(TILE.x * 2, TILE.y * STYLES.size(), false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var image := Image.load_from_file(shots[i])
		image.convert(Image.FORMAT_RGBA8)
		image.resize(TILE.x, TILE.y)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, TILE), Vector2i((i % 2) * TILE.x, (i / 2) * TILE.y))
	sheet.save_png(dir.path_join("sheet.png"))
	print("saved ", dir.path_join("sheet.png"))
	raid.queue_free()


## One of each kind of label, as the game builds it today.
static func _samples(origin: Vector3, style: String) -> Node3D:
	var set := Node3D.new()
	set.name = "HoloSamples_" + style
	set.position = origin
	# A portal's sign (core/world/portal.gd), over a ring 2 m up.
	var portal := _label("ASHFRONT", 64, 0.0035, Color(1.0, 0.55, 0.2).lightened(0.3), Vector3(-6.5, 3.4, 0))
	portal.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	portal.outline_size = 10
	set.add_child(portal)
	# A local's name tag (core/social/plaza_locals.gd), over a head.
	var tag := _label("Mara Voss\nArms dealer", 40, 0.0035, Color(0.92, 0.97, 1.0, 0.92), Vector3(-3.0, 2.05, 2.5))
	tag.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	set.add_child(tag)
	# The arena's title (core/arena/arena_venue.gd), big and high.
	var title := _label("THE PIT", 128, 0.012, Color(1.0, 0.7, 0.25), Vector3(0, 6.2, -4))
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	set.add_child(title)
	# A wall sign (worlds/meridian/map.gd's race control), facing the camera.
	var race := _label("RACE CONTROL · COILRUN\nTake a machine from a bay to start a time trial", 72, 0.005, Color(0.3, 0.85, 1.0), Vector3(3.8, 4.4, -1))
	if style == "plate":
		race.set_meta("holo_plate", true)
	set.add_child(race)
	# A board of rows (a leaderboard).
	var rows := _label("1  KESTREL   1:12.40\n2  BASTION   1:15.02\n3  RAIDER    1:19.77", 48, 0.005, Color(0.6, 0.9, 1.0), Vector3(3.8, 2.2, -1))
	rows.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	set.add_child(rows)
	# A stall sign (worlds/plaza/plaza_dress.gd), coloured, outlined.
	var stall := _label("SCRAP & SPARES", 64, 0.0085, Color(0.4, 0.9, 0.45).lightened(0.35), Vector3(-6.0, 1.4, -2))
	stall.outline_size = 6
	set.add_child(stall)
	# A plain white prompt.
	set.add_child(_label("Hold E to buy", 36, 0.004, Color.WHITE, Vector3(0.5, 1.4, 4.0)))
	return set


static func _label(text: String, size: int, pixel: float, colour: Color, at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = pixel
	label.modulate = colour
	label.position = at
	return label
