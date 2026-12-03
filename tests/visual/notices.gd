extends RefCounted
## `--notices-only`, a mode `visual_check.gd` finds by itself: the phone's
## pop-up hologram (`Phone.NoticeHolo`) on the Test Range, the way war news
## and messages reach you while the phone is away.
##
##   visual_check.tscn -- <dir> --notices-only [--tag now]
##
## saves `<dir>/notices/<tag>/first.png` and `third.png` with a kill line
## up, a second news line arriving, and `arrive.png`: the third-person view
## cropped round the hologram at a few moments of its arrival, left to
## right. Run it with `--fixed-fps 30` so the moments land the same each run.

const RangeShots := preload("res://tests/visual/range.gd")
const LINE := "Legion Exo Trooper killed Talon"
const LONGER := "A supply pod came down north of Cinder Gate"
## Frames after the pop-up is sent at which the arrival strip is taken.
const ARRIVAL := [2, 5, 9, 14, 24]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := RangeShots._arg(args, "--tag", "now")
	var dir := out_dir.path_join("notices").path_join(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	var staged := await RangeShots.stage(v)
	var phone: CanvasLayer = load("res://core/phone/phone.gd").new()
	v.add_child(phone)
	phone.set_holder(staged.player)
	var controller: PlayerController = staged.controller
	for view: String in ["first", "third"]:
		controller.view_mode = PlayerController.ViewMode.FIRST if view == "first" else PlayerController.ViewMode.THIRD
		controller.camera.make_current()
		await v._settle(20)
		phone.show_notice(LINE, 30.0)
		await v._settle(40)
		await v._shot(dir.path_join(view + ".png"))
		phone.drop_notice("")
		phone._notice_left = 0.0
		phone._notice_panel.visible = false
		await v._settle(10)
	phone.show_notice(LONGER, 30.0)
	await v._settle(40)
	await v._shot(dir.path_join("third_long.png"))
	phone._notice_left = 0.0
	phone._notice_panel.visible = false
	await v._settle(10)
	# The arrival: the same pop-up a few frames apart, cropped round where
	# it stands, left to right.
	var frames: Array[Image] = []
	phone.show_notice(LINE, 30.0)
	var waited := 0
	for at: int in ARRIVAL:
		await v._settle(at - waited)
		waited = at
		await RenderingServer.frame_post_draw
		frames.append(v.get_viewport().get_texture().get_image())
	# And its leaving: the last moments of its time.
	phone._notice_left = 0.5
	for i in 2:
		await v._settle(6)
		await RenderingServer.frame_post_draw
		frames.append(v.get_viewport().get_texture().get_image())
	var full := frames[0].get_size()
	var crop := Rect2i(int(full.x * 0.4), int(full.y * 0.12), int(full.x * 0.5), int(full.y * 0.4))
	var sheet := Image.create(crop.size.x * frames.size(), crop.size.y, false, Image.FORMAT_RGBA8)
	for i in frames.size():
		var image := frames[i]
		image.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(image, crop, Vector2i(i * crop.size.x, 0))
	sheet.save_png(dir.path_join("arrive.png"))
	print("saved ", dir.path_join("arrive.png"))
	phone.queue_free()
	(staged.raid as Node).queue_free()
