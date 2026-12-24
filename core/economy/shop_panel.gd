extends HBoxContainer
## The shop screen, a page of a console (`ConsoleScreen`): a rail line for
## every hub shop and one for selling, the shop's goods in a list
## (`ConsoleList`), the picked one on the item card beside it, and the one
## big button under the card that buys or sells it (E does too). Picking a
## row never spends anything. Self-contained, so the base's trader and any
## storefront in the Concourse show it.
##
## Solo it trades with the local `Profile`. Online, set `account` to the
## server's snapshot: the panel then only asks (`buy_requested`,
## `sell_requested`) and shows whatever the server sends back.
##
## Load with `const ShopPanel := preload("res://core/economy/shop_panel.gd")`.

const TerminalStyle := preload("res://core/ui/terminal_style.gd")
const Economy := preload("res://core/economy/economy.gd")
const ShopDB := preload("res://core/economy/shop_db.gd")
const ItemCard := preload("res://core/ui/item_card.gd")

const SELL_TAB := "sell"
const SCRIP_COLOR := Color(1.0, 0.85, 0.4)
## The card column's width: the card and its plate.
const CARD_COLUMN := ItemCard.WIDTH + 30.0

## Online: the server decides, so nothing changes until `account` is updated.
signal buy_requested(shop_id: String, item_id: String)
## An empty `item_id` asks to sell all loot.
signal sell_requested(item_id: String, count: int)
## Solo: the local profile's stash or scrip changed.
signal changed
## The rail's lines or the chips changed (`ConsoleScreen`).
signal console_changed

## Online: the server's account snapshot. Null means the local profile.
var account: Variant = null
## Show only this shop (for a vendor stall). Empty shows every shop.
var shop_filter := "":
	set(value):
		var was := shop_filter
		shop_filter = value
		if was != value:
			console_changed.emit()
## The tab being shown: a shop id, or SELL_TAB.
var current := ""

var _blurb: Label
var _list: ConsoleList
## The list's rows (one a thing for sale or to sell).
var _rows: VBoxContainer
var _message: Label
var _sell_all: Button
## The big button under the card: buy or sell the picked item.
var action: ConsoleAction
## The card beside the list: the picked item, its model and what it does.
var card: ItemCard


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	# The list on the left: what this shop is about, then its goods.
	var left := VBoxContainer.new()
	left.name = "Goods"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	left.add_child(top)
	_blurb = _label("", 15, Color(0.6, 0.66, 0.7), true)
	_blurb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_blurb)
	_sell_all = Button.new()
	_sell_all.name = "SellAllLoot"
	_sell_all.tooltip_text = "Sells materials and other loot. Never sells gear or furniture."
	_sell_all.custom_minimum_size = Vector2(0, 34)
	_sell_all.pressed.connect(sell.bind("", 1))
	top.add_child(_sell_all)
	_list = ConsoleList.new()
	_list.picked.connect(_on_picked)
	_list.activated.connect(func(_key: String) -> void: action.press())
	left.add_child(_list)
	_rows = _list.rows

	# The card on the right, and the one thing to do under it.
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
	card.notes = notes_for
	card.worn = worn
	card.empty_text = "Pick something in the list to see it here."
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_scroll.add_child(card)
	_message = _label("", 15, Color(1.0, 0.8, 0.4), true)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.visible = false
	right.add_child(_message)
	action = ConsoleAction.new()
	action.pressed.connect(_act)
	right.add_child(action)
	refresh()


func scrip() -> int:
	return int(account.get("scrip", 0)) if account != null else Profile.scrip


## What you wear (slot -> item id), for the rows' and the card's marks.
func worn() -> Dictionary:
	return account.get("loadout", {}) if account != null else Profile.loadout


func stash_items() -> Array:
	return account.get("stash", []) if account != null else Profile.stash


## The tabs on show: the shops (or just the filtered one), then selling.
## A stall (the back room) is only dealt with at its own counter.
func tabs() -> Array[String]:
	var out: Array[String] = []
	for shop_id in ShopDB.ids():
		if shop_filter == shop_id or (shop_filter == "" and not ShopDB.shop(shop_id).get("stall", false)):
			out.append(shop_id)
	out.append(SELL_TAB)
	return out


## The console's rail: a line a shop, then Sell.
func console_tabs() -> Array:
	return tabs().map(func(tab: String) -> Array:
		return [tab, "Sell" if tab == SELL_TAB else ShopDB.shop_name(tab)])


func console_chips() -> Array:
	return [["◈ %s SCRIP" % _grouped(scrip()), SCRIP_COLOR], ["STASH %d" % stash_items().size(), TerminalStyle.CYAN]]


func console_hints() -> Array:
	return [["Click", "Pick"], ["↑↓", "Move"], ["E", "Sell" if current == SELL_TAB else "Buy"]]


func console_action() -> ConsoleAction:
	return action


func open_tab(tab: String) -> void:
	if tab == current and _list != null and not _list.keys().is_empty():
		return
	current = tab
	show_message("")
	refresh()


## Item ids in the stash that can be sold, most valuable first, no duplicates.
func sellable() -> Array[String]:
	var out: Array[String] = []
	for id: Variant in stash_items():
		if typeof(id) == TYPE_STRING and id not in out and Economy.sell_price(id) > 0:
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool:
		return Economy.sell_price(a) > Economy.sell_price(b) if Economy.sell_price(a) != Economy.sell_price(b) else a < b)
	return out


## Buys one item: asks the server online, trades with the profile solo.
func buy(shop_id: String, item_id: String) -> void:
	if account != null:
		buy_requested.emit(shop_id, item_id)
		return
	_done(Profile.buy(shop_id, item_id), "Bought %s." % ItemDB.item_name(item_id))


## Sells `count` of an item, or all loot when `item_id` is empty.
func sell(item_id: String, count: int = 1) -> void:
	if account != null:
		sell_requested.emit(item_id, count)
		return
	var result: Dictionary = Profile.sell_loot() if item_id == "" else Profile.sell(item_id, count)
	_done(result, "Sold for %d scrip." % result.get("earned", 0))


func show_message(text: String) -> void:
	if _message:
		_message.text = text
		_message.visible = text != ""


## The item picked in the list, or "".
func picked() -> String:
	return _list.selected if _list else ""


## Picks `item_id` in the list, as a click on its row does.
func pick(item_id: String) -> void:
	if _list:
		_list.select(item_id)


func refresh() -> void:
	if _list == null:
		return
	if current not in tabs():
		current = tabs()[0]
	var keep := _list.selected
	_list.clear()
	if current == SELL_TAB:
		_fill_sell()
	else:
		_fill_shop(current)
	_list.settle(keep)
	console_changed.emit()


## What the card says about an item on this tab: how many you have, and
## what stands in the way. The price is on the button under it.
func notes_for(id: String) -> Array:
	var out: Array = []
	var owned := stash_items().count(id)
	if current == SELL_TAB:
		out.append(["You have %d. Sells for %d scrip each." % [owned, Economy.sell_price(id)], ItemCard.GOOD])
		if not Economy.is_trade_good(id):
			out.append(["Gear sells back for %d%% of what it is worth." % int(Economy.SELL_BACK_RATE * 100),
					ItemCard.MUTED])
		return out
	var price := Economy.price_in(current, id)
	if scrip() < price:
		out.append(["You need %d more scrip." % (price - scrip()), ItemCard.WARN])
	if owned > 0:
		out.append(["You own %d." % owned, ItemCard.GOOD])
	return out


func _fill_shop(shop_id: String) -> void:
	_blurb.text = ShopDB.shop(shop_id).get("blurb", "")
	_sell_all.visible = false
	_list.empty_text = "Nothing for sale today. Come back tomorrow."
	for id in Economy.stock(shop_id):
		var price := Economy.price_in(shop_id, id)
		var owned := stash_items().count(id)
		_list.add_item(id, id, "%s%s" % [ItemCard.short_kind(id),
				" · own %d" % owned if owned > 0 else ""], _grouped(price),
				scrip() < price, worn())


func _fill_sell() -> void:
	_blurb.text = "Loot sells for its full value. Gear and furniture sell back for %d%% of theirs." % int(
			Economy.SELL_BACK_RATE * 100)
	var loot := Economy.loot_value(stash_items())
	_sell_all.text = "Sell all loot  +%s" % _grouped(loot)
	_sell_all.visible = true
	_sell_all.disabled = loot <= 0
	_list.empty_text = "Nothing in your stash sells. Bring loot home to sell it here."
	for id in sellable():
		var count := stash_items().count(id)
		var kind := "Loot" if Economy.is_trade_good(id) else "Gear"
		_list.add_item(id, id, "%s · x%d" % [kind, count], "+" + _grouped(Economy.sell_price(id)), false, worn())


## A row was picked: show it on the card and say what the button does.
func _on_picked(id: String) -> void:
	card.show_item(id)
	if id == "":
		action.set_action("")
		return
	if current == SELL_TAB:
		var each := Economy.sell_price(id)
		action.set_action("Sell", "+%s" % _grouped(each), "%d left after this" % (stash_items().count(id) - 1))
		return
	var price := Economy.price_in(current, id)
	var short := price - scrip()
	if short > 0:
		action.set_action("Buy", "◈ %s" % _grouped(price), "You need %s more scrip" % _grouped(short), false)
	else:
		action.set_action("Buy", "◈ %s" % _grouped(price),
				"%s scrip left after this · lost if you die with it" % _grouped(scrip() - price))


## The big button: buy or sell one of the picked item.
func _act() -> void:
	var id := picked()
	if id == "":
		return
	if current == SELL_TAB:
		sell(id, 1)
	else:
		buy(current, id)


func _done(result: Dictionary, success: String) -> void:
	show_message(success if result.ok else result.get("error", ""))
	refresh()
	if result.ok:
		changed.emit()


## 1200 as "1,200".
static func _grouped(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out


func _label(text: String, font_size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
