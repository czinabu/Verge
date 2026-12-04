class_name ConsoleAction
extends VBoxContainer
## The one thing a console's page does with what is picked, on a big amber
## button under its card: the verb on the left ("BUY"), what it costs or
## pays on the right ("◈ 420"), its key (E), and a line under it on what
## follows ("780 scrip left after this"). Greyed with the reason in that
## line when it cannot be done. Always in the same spot, so every console
## reads the same way (`ConsoleScreen`). View only: it emits `pressed`, the
## page acts.

const TerminalStyle := preload("res://core/ui/terminal_style.gd")

signal pressed

const HEIGHT := 56.0

## The big button (its text is the verb, for tests and readers).
var button: Button
var _value: Label
var _note: Label


func _init() -> void:
	add_theme_constant_override("separation", 6)
	button = Button.new()
	button.name = "Action"
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, HEIGHT)
	button.add_theme_font_override("font", TerminalStyle.display_font())
	button.add_theme_font_size_override("font_size", 22)
	var dark := Color(0.09, 0.05, 0.01)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_focus_color"]:
		button.add_theme_color_override(state, dark)
	button.add_theme_color_override("font_disabled_color", Color(0.42, 0.44, 0.46))
	button.add_theme_stylebox_override("normal", _plate(TerminalStyle.AMBER))
	button.add_theme_stylebox_override("focus", _plate(TerminalStyle.AMBER))
	button.add_theme_stylebox_override("hover", _plate(TerminalStyle.AMBER.lightened(0.18), 0.45))
	button.add_theme_stylebox_override("pressed", _plate(TerminalStyle.AMBER.darkened(0.15), 0.5))
	button.add_theme_stylebox_override("hover_pressed", _plate(TerminalStyle.AMBER.darkened(0.1), 0.5))
	button.add_theme_stylebox_override("disabled", TerminalStyle.plate(Color(0.07, 0.08, 0.09, 0.95),
			Color(0.2, 0.22, 0.24), 1, 1))
	button.pressed.connect(func() -> void: pressed.emit())
	add_child(button)
	_value = Label.new()
	_value.name = "Value"
	_value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_value.offset_right = -20
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_value.add_theme_font_override("font", TerminalStyle.display_font())
	_value.add_theme_font_size_override("font_size", 22)
	_value.add_theme_constant_override("outline_size", 0)
	_value.set_meta("terminal_heading", true)
	button.add_child(_value)
	_note = Label.new()
	_note.name = "Note"
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", 14)
	_note.add_theme_color_override("font_color", Color(0.55, 0.6, 0.64))
	_note.add_theme_constant_override("outline_size", 0)
	add_child(_note)


## Sets what the button says and whether it can be pressed. `value` is shown
## on its right ("" for none), `note` under it: what follows, or why not.
func set_action(verb: String, value := "", note := "", enabled := true) -> void:
	visible = verb != ""
	button.text = "   " + verb.to_upper()
	button.disabled = not enabled
	_value.text = ("%s  [E]" % value) if value != "" else "[E]"
	_value.add_theme_color_override("font_color", Color(0.09, 0.05, 0.01) if enabled else Color(0.42, 0.44, 0.46))
	_note.text = note
	_note.visible = note != ""
	_note.add_theme_color_override("font_color", Color(0.55, 0.6, 0.64) if enabled else Color(1.0, 0.62, 0.4))


## The verb on show, as set.
func verb() -> String:
	return button.text.strip_edges()


## The line under the button.
func note() -> String:
	return _note.text


## Presses it, as E does: nothing when it cannot be done.
func press() -> void:
	if visible and not button.disabled:
		pressed.emit()


func _plate(fill: Color, glow := 0.3) -> StyleBoxFlat:
	var box := TerminalStyle.plate(fill, fill.lightened(0.25), 1, 3, glow)
	box.border_color = fill.lightened(0.25)
	box.border_width_bottom = 3
	box.corner_radius_top_left = 12
	box.corner_radius_bottom_right = 12
	box.content_margin_left = 6
	return box
