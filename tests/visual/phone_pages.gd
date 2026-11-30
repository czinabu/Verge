extends RefCounted
## `--phone_pages-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --phone_pages-only` saves the phone's screen, page by
## page down its length, for the Input tab's keys and the News app (its
## updates and its roadmap), and one shot of the phone held up on Input.


const GameSettings := preload("res://core/settings/game_settings.gd")


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	GameSettings.persist = false
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	var controller := PlayerController.new()
	controller.setup(raid.player)
	raid.add_child(controller)
	var phone: CanvasLayer = load("res://core/phone/phone.gd").new()
	v.add_child(phone)
	await v._settle(30)
	for bot in raid.bots:
		bot.process_mode = Node.PROCESS_MODE_DISABLED
	phone.open()
	controller.input_blocked = true
	controller.phone_out = true
	phone.set_holder(raid.player)
	phone.open_settings_tab("input")
	await v._settle(20)
	await v._shot(out_dir.path_join("phone_input_held.png"))
	await _pages(v, phone, out_dir, "input")
	# A key swapped: the note at the top and the resets beside both keys.
	var press := InputEventKey.new()
	press.physical_keycode = KEY_V
	press.pressed = true
	phone._start_rebind("crouch")
	phone._capture_rebind(press)
	phone.guide_open["MELEE"] = true
	phone.refresh()
	await v._settle(6)
	phone._scroll.scroll_vertical = 140
	await v._settle(4)
	await RenderingServer.frame_post_draw
	phone._screen.get_texture().get_image().save_png(out_dir.path_join("input_swapped.png"))
	phone._scroll.scroll_vertical = 100000
	await v._settle(4)
	await RenderingServer.frame_post_draw
	phone._screen.get_texture().get_image().save_png(out_dir.path_join("input_guide_open.png"))
	GameSettings.reset_bindings()
	phone.guide_open.clear()
	phone.open_app("news")
	await v._settle(10)
	await _pages(v, phone, out_dir, "news")
	if phone.has_method("open_news_tab"):
		phone.call("open_news_tab", "roadmap")
		await v._settle(10)
		await _pages(v, phone, out_dir, "roadmap")


## The screen saved a page at a time down the whole page (at most eight).
static func _pages(v: Node, phone: CanvasLayer, out_dir: String, name: String) -> void:
	var scroll: ScrollContainer = phone._scroll
	var page := 0
	scroll.scroll_vertical = 0
	while page < 8:
		await v._settle(4)
		await RenderingServer.frame_post_draw
		phone._screen.get_texture().get_image().save_png(out_dir.path_join("%s_%d.png" % [name, page]))
		var bar := scroll.get_v_scroll_bar()
		if scroll.scroll_vertical >= int(bar.max_value - bar.page) - 1:
			break
		scroll.scroll_vertical += int(bar.page * 0.9)
		page += 1
