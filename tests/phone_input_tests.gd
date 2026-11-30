extends RefCounted
## Mouse on the phone and the terminals (Caleb: "my mouse doesnt stick with
## the sliders", and two scroll bars on one screen fought): a previewing
## slider's knob stays under the cursor, motion reaches a screen in its own
## pixels, and a list inside a scrolling screen keeps the wheel to itself.
## The test runner finds this file by itself and calls `run(t)`.

const PhoneScript := preload("res://core/phone/phone.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const TerminalStyle := preload("res://core/ui/terminal_style.gd")


static func run(t: Node) -> void:
	GameSettings.persist = false
	await _preview_follows(t)
	await _wheel_stays(t)


## A view setting's slider previews while dragged; the knob keeps under the
## cursor however far it is dragged.
static func _preview_follows(t: Node) -> void:
	var phone: CanvasLayer = PhoneScript.new()
	t.add_child(phone)
	await t.frames(1)
	phone.open()
	phone.open_settings_tab("view")
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	var slider: HSlider = null
	for node: Node in phone._body.find_children("*", "HSlider", true, false):
		if (node as HSlider).drag_started.get_connections().size() > 0:
			slider = node as HSlider
			break
	t.check(slider != null, "the View tab has a slider that previews")
	if slider == null:
		phone.queue_free()
		return
	var scale: float = phone.screen_scale(phone._flat.get_global_rect().get_center())
	t.check(scale > 0.0, "a pixel of the game's screen over the phone measures in the phone's pixels")
	slider.value = slider.min_value
	phone._start_preview(slider)
	var start := slider.value
	var at: Vector2 = phone._flat.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.relative = Vector2(40.0, 0.0)
	phone._input(motion)
	var expected := 40.0 * scale * (slider.max_value - slider.min_value) / slider.size.x
	t.check(absf((slider.value - start) - expected) <= slider.step + 0.001,
			"dragging 40 px moves the knob 40 px of the phone's screen, keeping it under the cursor (%.2f, wanted %.2f)"
			% [slider.value - start, expected])
	phone._end_preview()
	phone.close()
	phone.queue_free()
	await t.frames(1)


## A list inside a screen that scrolls: the wheel over it moves only the
## list, and once the list is at its end the screen round it stays put.
static func _wheel_stays(t: Node) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(300, 300)
	t.add_child(view)
	var page := ScrollContainer.new()
	page.size = Vector2(300, 300)
	view.add_child(page)
	var column := VBoxContainer.new()
	page.add_child(column)
	var above := Control.new()
	above.custom_minimum_size = Vector2(280, 100)
	column.add_child(above)
	var list := ScrollContainer.new()
	list.custom_minimum_size = Vector2(280, 120)
	column.add_child(list)
	var rows := Control.new()
	rows.custom_minimum_size = Vector2(260, 600)
	list.add_child(rows)
	var below := Control.new()
	below.custom_minimum_size = Vector2(280, 500)
	column.add_child(below)
	TerminalStyle.hold_wheel(list)
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	for i in 120:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = i % 2 == 0
		wheel.factor = 1.0
		wheel.position = list.get_global_rect().get_center()
		wheel.global_position = wheel.position
		view.push_input(wheel, true)
	await t.get_tree().process_frame
	var bar := list.get_v_scroll_bar()
	t.check(list.scroll_vertical > 0 and list.scroll_vertical >= int(bar.max_value - bar.page) - 1,
			"the wheel over the list scrolls the list to its end")
	t.check(page.scroll_vertical == 0, "and never the screen round it, even at the list's end")
	var empty := InputEventMouseButton.new()
	empty.button_index = MOUSE_BUTTON_WHEEL_DOWN
	empty.pressed = true
	empty.factor = 1.0
	empty.position = Vector2(150, 40)
	empty.global_position = empty.position
	view.push_input(empty, true)
	await t.get_tree().process_frame
	t.check(page.scroll_vertical > 0, "off the list, the wheel scrolls the screen")
	view.queue_free()
	await t.frames(1)
