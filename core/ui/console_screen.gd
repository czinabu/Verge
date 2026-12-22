class_name ConsoleScreen
extends Control
## The one frame every screen you walk up to wears (Caleb's ask: every panel
## easy to navigate, simple to read, with a high-tech flair): where you are
## and what this console is at the top, with what you carry (scrip, a stash
## count) on chips at its right; the console's tabs down a rail on the left,
## numbered so 1 to 9 jump to them; the page in the middle, usually a list
## (`ConsoleList`) with the item card beside it and the one thing to do on a
## big amber button under the card (`ConsoleAction`, also E); and the keys
## along the foot, with the way out (Esc) at its right. The look is
## `TerminalStyle`'s, the glass its `Backdrop`.
##
## A host (the base's stations in `Hub`, the Concourse's terminals in
## `Main.ShopView`) makes one, sets `crumb` and `title`, adds its pages with
## `add_page` and picks which are on offer with `offer`. A page is any
## Control. It may answer, all optional:
## - `console_tabs() -> Array` of [tab id, name]: its own tabs, each a line
##   on the rail (the shops: Armory, Outfitter, ..., Sell). Without it the
##   page is one line, named as added.
## - `open_tab(tab_id)`: called when one of its tabs is picked.
## - `console_chips() -> Array` of [text, Color]: chips shown while it is up,
##   in place of the host's `chips`.
## - `console_hints() -> Array` of [key, words]: its keys, for the foot.
## - `console_action() -> ConsoleAction`: what E presses.
## - signal `console_changed`: its tabs, chips or hints changed; the frame
##   redraws them.
## A page with no layout of its own (a plain column) is added with
## `scroll` on, and scrolls inside the frame.
##
## A view only: it never decides anything. Esc is the host's to handle (the
## host already closes on it); the foot's Step away button emits `closed`.

const TerminalStyle := preload("res://core/ui/terminal_style.gd")

signal closed
## A rail line was picked: the page shown and its tab ("" for a page that has
## none).
signal page_changed(page: Control, tab: String)

const MARGIN := 28.0
const RAIL_WIDTH := 186.0
const RAIL_LINE := 50.0

## The small line over the title: where this console stands.
var crumb := "":
	set(value):
		crumb = value
		if _crumb:
			_crumb.text = value.to_upper()
## The console's name, big.
var title := "":
	set(value):
		title = value
		if _title:
			_title.text = value.to_upper()
## The host's chips, [text, Color] each, shown unless the page has its own.
var chips: Array = []:
	set(value):
		chips = value
		_redraw_chrome()

## The page shown, and its tab ("" when it has none).
var page: Control
var tab := ""

var _crumb: Label
var _title: Label
var _chips: HBoxContainer
var _rail: VBoxContainer
var _holder: Control
var _hints: HBoxContainer
## The foot's way out.
var step_away: Button
## Pages added: page -> {"name", "scroll" (the ScrollContainer round it or null), "group"}.
var _pages := {}
## The order pages were added in.
var _order: Array[Control] = []
## The pages on offer, in rail order.
var _offered: Array[Control] = []
## The rail's lines in order: [page, tab id].
var _lines: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = TerminalStyle.theme()
	add_child(TerminalStyle.Backdrop.new())
	var frame := VBoxContainer.new()
	frame.name = "Frame"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = MARGIN
	frame.offset_right = -MARGIN
	frame.offset_top = 18
	frame.offset_bottom = -12
	frame.add_theme_constant_override("separation", 12)
	add_child(frame)

	# Where you are, what this is, and what you carry.
	var head := HBoxContainer.new()
	head.name = "Head"
	frame.add_child(head)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 3)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	_crumb = _label(crumb.to_upper(), 15, TerminalStyle.CYAN)
	_crumb.add_theme_font_override("font", TerminalStyle.spaced_font(3))
	names.add_child(_crumb)
	_title = _label(title.to_upper(), 34, TerminalStyle.AMBER)
	_title.name = "Title"
	_title.add_theme_font_override("font", TerminalStyle.display_font())
	_title.set_meta("terminal_heading", true)
	names.add_child(_title)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 8)
	_chips.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_chips)
	frame.add_child(TerminalStyle.Rule.new())

	# The rail and the page.
	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	frame.add_child(body)
	_rail = VBoxContainer.new()
	_rail.name = "Rail"
	_rail.custom_minimum_size = Vector2(RAIL_WIDTH, 0)
	_rail.add_theme_constant_override("separation", 6)
	body.add_child(_rail)
	_holder = Control.new()
	_holder.name = "Page"
	_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(_holder)

	# The keys, and the way out.
	frame.add_child(TerminalStyle.Rule.new())
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.add_theme_constant_override("separation", 22)
	frame.add_child(foot)
	_hints = HBoxContainer.new()
	_hints.add_theme_constant_override("separation", 22)
	_hints.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_hints)
	step_away = Button.new()
	step_away.name = "StepAway"
	step_away.flat = true
	step_away.focus_mode = Control.FOCUS_NONE
	var way_out := TerminalStyle.key_hint("Esc", "Step away", TerminalStyle.AMBER)
	step_away.add_child(way_out)
	step_away.custom_minimum_size = way_out.get_combined_minimum_size() + Vector2(4, 0)
	# In the middle of the button, so it stands in line with the keys beside it.
	way_out.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	step_away.pressed.connect(func() -> void: closed.emit())
	foot.add_child(step_away)
	for added: Control in _order:
		_mount(added)
	_rebuild_rail()


## Adds a page under the name its rail line carries (when it has no tabs of
## its own). `scroll` wraps a plain column so it scrolls in the frame.
## `group` names the station it belongs to, shown over its lines when more
## than one station's pages are on offer.
func add_page(p_page: Control, page_name: String, scroll := false, group := "") -> void:
	if _pages.has(p_page):
		return
	_pages[p_page] = {"name": page_name, "scroll": null, "group": group, "want_scroll": scroll}
	_order.append(p_page)
	_offered.append(p_page)
	if p_page.has_signal("console_changed"):
		p_page.connect("console_changed", _on_page_changed.bind(p_page))
	if _holder:
		_mount(p_page)
		_rebuild_rail()


## Puts only `pages` (added ones, in this order) on the rail, and opens the
## first, keeping the page and tab on show if still offered.
func offer(pages: Array) -> void:
	_offered.clear()
	for p: Variant in pages:
		if p is Control and _pages.has(p):
			_offered.append(p)
	_rebuild_rail()
	if page != null and page in _offered and _has_line(page, tab):
		show_page(page, tab)
	elif not _lines.is_empty():
		show_page(_lines[0][0], _lines[0][1])
	else:
		show_page(null, "")


## The pages on offer, in rail order.
func offered() -> Array[Control]:
	return _offered.duplicate()


## The rail's lines: [page, tab id] each, in order.
func lines() -> Array:
	return _lines.duplicate()


## Shows `p_page` (on `p_tab`, one of its tabs, or its first).
func show_page(p_page: Control, p_tab := "") -> void:
	if p_page != null and p_tab == "":
		var tabs := _tabs_of(p_page)
		p_tab = str(tabs[0][0]) if not tabs.is_empty() else ""
	page = p_page
	tab = p_tab
	for p: Control in _pages:
		var outer: Control = _pages[p]["scroll"] if _pages[p]["scroll"] != null else p
		outer.visible = p == page
	if page != null and tab != "" and page.has_method("open_tab"):
		page.call("open_tab", tab)
	_light_rail()
	_redraw_chrome()
	page_changed.emit(page, tab)


## Opens the rail's line at `index` (0 first), as its number key does.
func open_line(index: int) -> void:
	if index >= 0 and index < _lines.size():
		show_page(_lines[index][0], _lines[index][1])


## Number keys pick a rail line, E presses the page's action. Esc is the
## host's.
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if key.keycode >= KEY_1 and key.keycode <= KEY_9 and key.keycode - KEY_1 < _lines.size():
		get_viewport().set_input_as_handled()
		open_line(key.keycode - KEY_1)
	elif key.keycode == KEY_E and page != null and page.has_method("console_action"):
		var action: Variant = page.call("console_action")
		if action is ConsoleAction and (action as ConsoleAction).is_visible_in_tree():
			get_viewport().set_input_as_handled()
			(action as ConsoleAction).press()


func _mount(p_page: Control) -> void:
	var entry: Dictionary = _pages[p_page]
	if p_page.get_parent() != null:
		p_page.get_parent().remove_child(p_page)
	if entry["want_scroll"]:
		var scroll := ScrollContainer.new()
		scroll.name = "%sScroll" % p_page.name
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		p_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(p_page)
		_holder.add_child(scroll)
		entry["scroll"] = scroll
		TerminalStyle.dress(scroll)
	else:
		p_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_holder.add_child(p_page)
	var outer: Control = entry["scroll"] if entry["scroll"] != null else p_page
	outer.visible = p_page == page


func _tabs_of(p_page: Control) -> Array:
	if p_page.has_method("console_tabs"):
		return p_page.call("console_tabs")
	return []


func _has_line(p_page: Control, p_tab: String) -> bool:
	for line: Array in _lines:
		if line[0] == p_page and (line[1] == p_tab or p_tab == ""):
			return true
	return false


func _rebuild_rail() -> void:
	if _rail == null:
		return
	for child in _rail.get_children():
		_rail.remove_child(child)
		child.queue_free()
	_lines.clear()
	var groups := {}
	for p: Control in _offered:
		groups[_pages[p]["group"]] = true
	var grouped := groups.size() > 1
	var group := "\n"
	for p: Control in _offered:
		var g: String = _pages[p]["group"]
		if grouped and g != group and g != "":
			var heading := _label(g.to_upper(), 14, TerminalStyle.CYAN)
			heading.add_theme_font_override("font", TerminalStyle.spaced_font(3))
			_rail.add_child(heading)
		group = g
		var tabs := _tabs_of(p)
		if tabs.is_empty():
			tabs = [["", _pages[p]["name"]]]
		for t: Array in tabs:
			_lines.append([p, str(t[0])])
			var button := TerminalStyle.RailTab.new()
			button.name = "Tab_%s" % (str(t[0]) if str(t[0]) != "" else str(_pages[p]["name"]).to_snake_case())
			button.number = _lines.size()
			button.text = str(t[1])
			button.custom_minimum_size = Vector2(RAIL_WIDTH, RAIL_LINE if not grouped else RAIL_LINE - 8)
			button.pressed.connect(show_page.bind(p, str(t[0])))
			_rail.add_child(button)
	_light_rail()


func _light_rail() -> void:
	if _rail == null:
		return
	var i := 0
	for child in _rail.get_children():
		if child is TerminalStyle.RailTab and not child.is_queued_for_deletion():
			var line: Array = _lines[i] if i < _lines.size() else [null, ""]
			(child as TerminalStyle.RailTab).lit = line[0] == page and line[1] == tab
			i += 1
	# One line is no choice: the rail steps aside and the page takes the room.
	_rail.visible = _lines.size() > 1


func _redraw_chrome() -> void:
	if _chips == null:
		return
	for child in _chips.get_children():
		_chips.remove_child(child)
		child.queue_free()
	var shown: Array = chips
	if page != null and page.has_method("console_chips"):
		var own: Array = page.call("console_chips")
		if not own.is_empty():
			shown = own
	for chip: Array in shown:
		_chips.add_child(TerminalStyle.chip(str(chip[0]), chip[1] if chip.size() > 1 else TerminalStyle.CYAN))
	for child in _hints.get_children():
		_hints.remove_child(child)
		child.queue_free()
	var hints: Array = []
	if page != null and page.has_method("console_hints"):
		hints = page.call("console_hints")
	if _lines.size() > 1:
		hints = hints + [["1-%d" % mini(_lines.size(), 9), "Tabs"]]
	for hint: Array in hints:
		_hints.add_child(TerminalStyle.key_hint(str(hint[0]), str(hint[1])))


func _on_page_changed(p_page: Control) -> void:
	if p_page in _offered:
		var keep := tab
		var was := _lines.map(func(line: Array) -> String: return str(line[1]))
		var now: Array = []
		for p: Control in _offered:
			var tabs := _tabs_of(p)
			now.append_array(tabs.map(func(t: Array) -> String: return str(t[0])) if not tabs.is_empty() else [""])
		if was != now:
			_rebuild_rail()
		if p_page == page and not _has_line(page, keep):
			tab = str(_tabs_of(page)[0][0]) if not _tabs_of(page).is_empty() else ""
		_light_rail()
		_redraw_chrome()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 0)
	return label
