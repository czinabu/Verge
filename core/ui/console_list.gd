class_name ConsoleList
extends ScrollContainer
## A console's list (`ConsoleScreen`): one row a thing, each with a strip
## of its colour (an item's rarity) down its left, its name in that colour,
## a short line on what it is, and its number (a price, a count) on the
## right. A row for an item (`add_item`) has the item's picture before its
## name (`ItemPictures`), the short line under it, and beside its number a
## mark for better or worse than what you wear (`ItemCard.Mark`). A click picks a row (lit amber, with a pointer toward the card
## beside the list); the page then shows it on its card and its action
## button acts on it. Nothing is bought or sold by a click on a row, so
## browsing never costs anything. A double click or E acts, as the button
## does. Up and Down move the pick. The wheel stays on the list
## (`TerminalStyle.hold_wheel`). View only.

const TerminalStyle := preload("res://core/ui/terminal_style.gd")

## A row was picked (a click, a key, or `select`).
signal picked(key: String)
## A row was double-clicked: do its action.
signal activated(key: String)

const ItemCard := preload("res://core/ui/item_card.gd")

const ROW_HEIGHT := 44.0
## A row with an item's picture: its name with the short line under it.
const ITEM_HEIGHT := 54.0
const DETAIL_WIDTH := 200.0
const VALUE_WIDTH := 96.0
const PICKED := Color(1.0, 0.62, 0.22)

## The key of the picked row, or "".
var selected := ""
## Shown when the list has no rows.
var empty_text := "Nothing here."

var rows: VBoxContainer
var _empty: Label
var _by_key := {}


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows = VBoxContainer.new()
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 0)
	add_child(rows)
	_empty = Label.new()
	_empty.add_theme_font_size_override("font_size", 16)
	_empty.add_theme_color_override("font_color", Color(0.5, 0.55, 0.58))
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.visible = false
	rows.add_child(_empty)


func _ready() -> void:
	TerminalStyle.hold_wheel(self)


## Takes every row away.
func clear() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	_by_key.clear()
	# A new list starts at its top; the pick scrolls it from there.
	scroll_vertical = 0
	_empty = Label.new()
	_empty.add_theme_font_size_override("font_size", 16)
	_empty.add_theme_color_override("font_color", Color(0.5, 0.55, 0.58))
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.text = empty_text
	rows.add_child(_empty)


## A small capital line over the rows after it.
func add_heading(text: String) -> void:
	_empty.visible = false
	var label := Label.new()
	label.text = text.to_upper()
	label.add_theme_font_override("font", TerminalStyle.spaced_font(3))
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", TerminalStyle.CYAN.darkened(0.15))
	label.add_theme_constant_override("outline_size", 0)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 4)
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_child(label)
	rows.add_child(pad)


## Adds a row under `key` and returns it. `tint` colours its strip and name,
## `dim` greys it (something you cannot have yet; still pickable, so the card
## says why).
func add_row(key: String, title: String, detail := "", value := "", tint := Color(0.85, 0.85, 0.85),
		dim := false) -> Row:
	_empty.visible = false
	var row := Row.new()
	row.name = "Row_%s" % key
	row.key = key
	row.tint = tint
	row.dim = dim
	row.list = self
	rows.add_child(row)
	row.set_text(title, detail, value)
	_by_key[key] = row
	return row


## Adds a row for item `id` under `key`: its picture, its name in its
## rarity's colour, and how it compares with `loadout` (slot -> item id),
## what you wear. Leave `loadout` out for a list where that says nothing.
func add_item(key: String, id: String, detail := "", value := "", dim := false, loadout: Variant = null) -> Row:
	var row := add_row(key, ItemDB.item_name(id), detail, value, ItemDB.RARITY_COLORS[ItemDB.item_rarity(id)], dim)
	row.show_item(id, ItemCard.versus(id, loadout) if loadout != null else "")
	return row


## The keys of the rows, in order.
func keys() -> Array[String]:
	var out: Array[String] = []
	for child in rows.get_children():
		if child is Row and not child.is_queued_for_deletion():
			out.append((child as Row).key)
	return out


## The row for `key`, or null.
func row(key: String) -> Row:
	return _by_key.get(key)


## Picks the row for `key` ("" for none), scrolled into view.
func select(key: String, tell := true) -> void:
	selected = key if _by_key.has(key) else ""
	for child in rows.get_children():
		if child is Row:
			(child as Row).queue_redraw()
	var lit: Row = _by_key.get(selected)
	# The first row is at the top already: only a pick further down scrolls.
	if lit != null and is_inside_tree() and keys().find(selected) > 0:
		_reveal.call_deferred(lit)
	if tell:
		picked.emit(selected)


## Scrolls a picked row into view, if the list still holds it (a list
## rebuilt in the same frame has let it go).
func _reveal(lit: Variant) -> void:
	if is_instance_valid(lit) and not (lit as Node).is_queued_for_deletion() and is_ancestor_of(lit) \
			and is_visible_in_tree():
		ensure_control_visible(lit)


## Keeps the pick on `prefer` if a row has it, else picks the first row.
func settle(prefer := "") -> void:
	var all := keys()
	_empty.visible = all.is_empty()
	_empty.text = empty_text
	select(prefer if prefer in all else (all[0] if not all.is_empty() else ""))


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not is_visible_in_tree():
		return
	if key.keycode != KEY_UP and key.keycode != KEY_DOWN:
		return
	var all := keys()
	if all.is_empty():
		return
	get_viewport().set_input_as_handled()
	var at := all.find(selected)
	at = clampi(at + (1 if key.keycode == KEY_DOWN else -1), 0, all.size() - 1) if at >= 0 else 0
	select(all[at])


## One row of the list. Draws its own strip, its pick and its rule; its
## labels ignore the mouse, so a click anywhere on it picks it.
class Row:
	extends HBoxContainer

	const VALUE := Color(1.0, 0.83, 0.42)
	const DETAIL := Color(0.58, 0.64, 0.68)
	## Brighter on a row you cannot have yet: it says what is missing.
	const DETAIL_DIM := Color(0.7, 0.75, 0.79)

	var key := ""
	var tint := Color.WHITE
	var dim := false
	var list: ConsoleList
	var _title: Label
	var _detail: Label
	var _value: Label
	var _words: BoxContainer
	## The item's picture and mark, on a row for an item.
	var _picture: ItemPictures.Thumb
	var _mark: ItemCard.Mark
	var _hover := false

	func _init() -> void:
		custom_minimum_size = Vector2(0, ROW_HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_theme_constant_override("separation", 12)
		var pad := Control.new()
		pad.custom_minimum_size = Vector2(8, 0)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pad)
		_title = _label(19)
		_title.name = "Name"
		_words = BoxContainer.new()
		_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_words.alignment = BoxContainer.ALIGNMENT_CENTER
		_words.add_theme_constant_override("separation", 12)
		_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_words)
		_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_title.clip_text = true
		_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_words.add_child(_title)
		_detail = _label(15)
		_detail.name = "Detail"
		_detail.custom_minimum_size = Vector2(DETAIL_WIDTH, 0)
		_detail.clip_text = true
		_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_words.add_child(_detail)
		_value = _label(19)
		_value.name = "Value"
		_value.custom_minimum_size = Vector2(VALUE_WIDTH, 0)
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(_value)
		var end := Control.new()
		end.custom_minimum_size = Vector2(14, 0)
		end.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(end)
		mouse_entered.connect(func() -> void:
			_hover = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			_hover = false
			queue_redraw())

	## Makes this an item's row: its picture first, its words one over the
	## other beside it, and `p_verdict` (`ItemCard.versus`) by its number.
	func show_item(id: String, p_verdict: String) -> void:
		custom_minimum_size.y = ITEM_HEIGHT
		_picture = ItemPictures.Thumb.new(id)
		_picture.modulate = Color(1, 1, 1, 0.6) if dim else Color.WHITE
		add_child(_picture)
		move_child(_picture, _words.get_index())
		_words.vertical = true
		_words.add_theme_constant_override("separation", -2)
		_mark = ItemCard.Mark.new()
		_mark.verdict = p_verdict
		add_child(_mark)
		move_child(_mark, _value.get_index())

	## The item pictured, or "".
	func item() -> String:
		return _picture.item_id if _picture != null else ""

	## "up", "down", "same", "empty" or "": how it compares with what you wear.
	func verdict() -> String:
		return _mark.verdict if _mark != null else ""

	func set_text(title: String, detail: String, value: String) -> void:
		_title.text = title
		_detail.text = detail
		_detail.visible = detail != ""
		_value.text = value
		# A row you cannot have yet is greyed, never faded: its name, its
		# price and what it still needs are what you came to read.
		_title.add_theme_color_override("font_color", dimmed(tint) if dim else tint)
		_detail.add_theme_color_override("font_color", DETAIL_DIM if dim else DETAIL)
		_value.add_theme_color_override("font_color", dimmed(VALUE) if dim else VALUE)

	## `color` as a row you cannot have yet wears it.
	static func dimmed(color: Color) -> Color:
		return color.lerp(Color(0.56, 0.6, 0.64), 0.6)

	## The name shown.
	func title() -> String:
		return _title.text

	func value() -> String:
		return _value.text

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
			return
		accept_event()
		if list == null:
			return
		list.select(key)
		if click.double_click:
			list.activated.emit(key)

	func _draw() -> void:
		var h := size.y
		var lit := list != null and list.selected == key
		if lit:
			var near := Color(PICKED, 0.23)
			var far := Color(PICKED, 0.06)
			draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, h)]),
					PackedColorArray([near, far, far, near]))
			# A pointer toward the card beside the list.
			var x := size.x - 10
			draw_colored_polygon(PackedVector2Array([Vector2(x, h * 0.5 - 7), Vector2(x + 8, h * 0.5),
					Vector2(x, h * 0.5 + 7)]), PICKED)
		elif _hover:
			draw_rect(Rect2(0, 0, size.x, h), Color(1, 1, 1, 0.035))
		draw_rect(Rect2(0, 0, 4, h), Color(tint, 1.0 if lit else (0.35 if dim else 0.7)))
		draw_line(Vector2(0, h - 0.5), Vector2(size.x, h - 0.5), Color(1, 1, 1, 0.05))

	func _label(font_size: int) -> Label:
		var label := Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_constant_override("outline_size", 0)
		return label
