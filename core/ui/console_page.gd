class_name ConsolePage
extends HBoxContainer
## The page most consoles show (`ConsoleScreen`), built once so every
## station reads the same way: a short line on what this page is for, the
## filter chips (All, Guns, Blades, ...) when the page uses them, the list
## (`ConsoleList`), and on the right the item card (`ItemCard`) with a line
## for what just happened and the one big button (`ConsoleAction`, E) under
## it. A click picks a row and never spends; the button or a double click
## acts.
##
## A page extends this and answers:
## - `_fill()`: adds its rows to `list` (headings too). A row for an item
##   asks `shows(id)` first, so the filter chips can count and hide it.
## - `_picked(key)`: shows the picked row on `card` and sets `action`.
## - `_act(key)`: what the button does with the picked row.
## and calls `refresh()` whenever what it shows has changed. View only: the
## page decides what to ask for, the host (`Hub`) or the profile decides.

const TerminalStyle := preload("res://core/ui/terminal_style.gd")
const ItemCard := preload("res://core/ui/item_card.gd")

## The rail's lines, chips or hints changed (`ConsoleScreen`).
signal console_changed

## The card column's width: the card and its plate.
const CARD_COLUMN := ItemCard.WIDTH + 30.0
## The filter chips a page can offer, in order: [id, name].
const KINDS := [["all", "All"], ["guns", "Guns"], ["blades", "Blades"], ["gear", "Gear"], ["mods", "Mods"],
		["supplies", "Supplies"], ["loot", "Loot"]]

## The line over the list.
var blurb: Label
## The line over the list's own row: the blurb and any small buttons a page
## adds beside it (`add_side_button`).
var top: HBoxContainer
var list: ConsoleList
var card: ItemCard
## What the last thing done came to ("Crafted ...", or why not).
var message: Label
## The big button under the card.
var action: ConsoleAction
## The filter chip lit ("all" shows every row).
var filter := "all"
## The verb E stands for, for the foot's keys.
var verb := ""

var _chips: HBoxContainer
var _chip_buttons := {}
var _counts := {}


func _init() -> void:
	add_theme_constant_override("separation", 18)
	var left := VBoxContainer.new()
	left.name = "ListColumn"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	top = HBoxContainer.new()
	top.name = "Top"
	top.add_theme_constant_override("separation", 10)
	left.add_child(top)
	blurb = _label("", 15, Color(0.6, 0.66, 0.7), true)
	blurb.name = "Blurb"
	blurb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(blurb)
	_chips = HBoxContainer.new()
	_chips.name = "Filters"
	_chips.add_theme_constant_override("separation", 6)
	_chips.visible = false
	left.add_child(_chips)
	list = ConsoleList.new()
	list.picked.connect(func(key: String) -> void:
		_picked(key)
		console_changed.emit())
	list.activated.connect(func(_key: String) -> void: action.press())
	left.add_child(list)

	var right := VBoxContainer.new()
	right.name = "CardColumn"
	right.custom_minimum_size = Vector2(CARD_COLUMN, 0)
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	var card_scroll := ScrollContainer.new()
	card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(card_scroll)
	TerminalStyle.hold_wheel(card_scroll)
	card = ItemCard.new()
	card.empty_text = "Pick something in the list to see it here."
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_scroll.add_child(card)
	message = _label("", 15, Color(1.0, 0.8, 0.4), true)
	message.name = "Message"
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.visible = false
	right.add_child(message)
	action = ConsoleAction.new()
	action.pressed.connect(func() -> void:
		if list.selected != "":
			_act(list.selected))
	right.add_child(action)
	action.set_action("")


## Puts filter chips over the list: `kinds` are ids from `KINDS` ("all"
## comes first by itself). A chip with nothing under it hides.
func use_filters(kinds: Array) -> void:
	for child in _chips.get_children():
		_chips.remove_child(child)
		child.queue_free()
	_chip_buttons.clear()
	for kind: Array in KINDS:
		if kind[0] != "all" and kind[0] not in kinds:
			continue
		var chip := Button.new()
		chip.name = "Filter_%s" % kind[0]
		chip.toggle_mode = true
		chip.focus_mode = Control.FOCUS_NONE
		chip.custom_minimum_size = Vector2(0, 30)
		chip.add_theme_font_size_override("font_size", 14)
		chip.add_theme_stylebox_override("normal", _chip_plate(false))
		chip.add_theme_stylebox_override("hover", _chip_plate(false, true))
		chip.add_theme_stylebox_override("pressed", _chip_plate(true))
		chip.add_theme_stylebox_override("hover_pressed", _chip_plate(true))
		chip.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		chip.add_theme_color_override("font_color", Color(0.62, 0.68, 0.72))
		chip.add_theme_color_override("font_hover_color", TerminalStyle.INK)
		chip.add_theme_color_override("font_pressed_color", TerminalStyle.AMBER)
		chip.add_theme_color_override("font_hover_pressed_color", TerminalStyle.AMBER)
		chip.pressed.connect(set_filter.bind(str(kind[0])))
		_chips.add_child(chip)
		_chip_buttons[kind[0]] = chip
	_chips.visible = not _chip_buttons.is_empty()


## Lights one filter chip and shows only its rows.
func set_filter(kind: String) -> void:
	filter = kind if _chip_buttons.has(kind) else "all"
	refresh()


## What a filter chip calls an item: a gun, a blade, gear you wear or ride,
## a mod for the primary, supplies (ammo, heals, throwables) or loot.
static func kind_of(id: String) -> String:
	if ItemDB.has_tag(id, "melee"):
		return "blades"
	if ItemDB.has_tag(id, "attachment"):
		return "mods"
	if ItemDB.has_tag(id, "firearm") or ItemDB.has_tag(id, "sidearm") or ItemDB.has_tag(id, "power"):
		return "guns"
	if Loadout.slot_of(id) != "":
		return "gear"
	if ItemDB.has_tag(id, "ammo") or ItemDB.has_tag(id, "consumable"):
		return "supplies"
	return "loot"


## Counts `id` for its filter chip and says whether the lit filter shows it.
## A page asks this before it adds an item's row.
func shows(id: String) -> bool:
	return shows_kind(kind_of(id))


## As `shows`, for a row whose kind the page names itself.
func shows_kind(kind: String) -> bool:
	_counts[kind] = int(_counts.get(kind, 0)) + 1
	_counts["all"] = int(_counts.get("all", 0)) + 1
	return filter == "all" or filter == kind


## Builds the list again, keeping the pick where its row still is.
func refresh() -> void:
	var keep := list.selected
	_counts.clear()
	list.clear()
	_fill()
	for kind: String in _chip_buttons:
		var chip: Button = _chip_buttons[kind]
		var count := int(_counts.get(kind, 0))
		var name_of: String = KINDS.filter(func(k: Array) -> bool: return k[0] == kind)[0][1]
		chip.text = "%s  %d" % [name_of.to_upper(), count]
		chip.button_pressed = kind == filter
		chip.visible = kind == "all" or count > 0 or kind == filter
	list.settle(keep)
	console_changed.emit()


## The key of the row picked, or "".
func picked() -> String:
	return list.selected


## Picks the row for `key`, as a click on it does.
func pick(key: String) -> void:
	list.select(key)


func show_message(text: String) -> void:
	message.text = text
	message.visible = text != ""


## A small plain button beside the blurb (Sell all, Reroll).
func add_side_button(button_name: String, text: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 34)
	button.pressed.connect(pressed)
	top.add_child(button)
	return button


func console_action() -> ConsoleAction:
	return action


func console_hints() -> Array:
	var out: Array = [["Click", "Pick"], ["↑↓", "Move"]]
	if action.visible and verb != "":
		out.append(["E", verb])
	return out


## Overridden: add the rows.
func _fill() -> void:
	pass


## Overridden: show the picked row. By default the key is an item id.
func _picked(key: String) -> void:
	card.show_item(key)


## Overridden: the button was pressed with `key` picked.
func _act(_key: String) -> void:
	pass


## Sets the big button, and the verb the foot's E shows.
func _set_action(p_verb: String, value := "", note := "", enabled := true) -> void:
	verb = p_verb
	action.set_action(p_verb, value, note, enabled)


func _chip_plate(lit: bool, hover := false) -> StyleBoxFlat:
	var edge := TerminalStyle.AMBER if lit else (Color(0.4, 0.45, 0.5) if hover else TerminalStyle.EDGE)
	var box := TerminalStyle.plate(TerminalStyle.PLATE_LIT if lit else TerminalStyle.PLATE, edge, 1, 2 if lit else 1)
	box.content_margin_left = 12
	box.content_margin_right = 12
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	return box


static func _label(text: String, font_size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
