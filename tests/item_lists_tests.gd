extends RefCounted
## Checks for items in the console lists: each row pictures its item, its
## mark says whether it beats what you wear (`ItemCard.versus`), and the
## card shows the differences. The runner finds this file by itself
## (`-- --groups item_lists`).

const ItemCard := preload("res://core/ui/item_card.gd")
const ShopPanel := preload("res://core/economy/shop_panel.gd")
const CraftPanel := preload("res://core/progression/craft_panel.gd")
const InsurePanel := preload("res://core/economy/insure_panel.gd")
const MarketPanel := preload("res://core/economy/market_panel.gd")


static func run(t: Node) -> void:
	print("Item lists: pictures and better-or-worse marks")
	var wearing := {"primary": "rifle_carbine", "frame": "frame_trooper", "melee": ""}
	t.check(ItemCard.versus("dmr_longshot", wearing) == "up" and ItemCard.versus("rifle_scrap", wearing) == "down"
			and ItemCard.versus("rifle_carbine", wearing) == "same", "gear is held against the same slot's")
	t.check(ItemCard.versus("blade_arc", wearing) == "empty" and ItemCard.versus("medkit", wearing) == ""
			and ItemCard.versus("pistol_service", wearing) == "empty",
			"an empty slot is told apart, a sidearm is not held against the primary, and a heal has no mark")
	t.check(ItemCard.versus_text("dmr_longshot", "rifle_carbine") == "Rarer than your Ashfront Carbine"
			and ItemCard.versus_text("blade_arc", "") == "Your melee weapon slot is empty", "the mark says why")
	var gaps := ItemCard.differences("dmr_longshot", "rifle_carbine")
	t.check(gaps["Damage:"] == [["+36", true]] and gaps["Fire rate:"] == [["-457", false]]
			and gaps["Magazine:"] == [["-18", false]], "the numbers are held apart, better or worse")
	t.check(ItemCard.differences("rifle_carbine", "rifle_carbine").is_empty(), "an item has no difference from itself")
	_every_line_found(t)

	Profile.reset()
	Profile.welcome_granted = true
	Profile.scrip = 5000
	Profile.add_to_stash(["rifle_carbine", "dmr_longshot", "power_cell"])
	Profile.equip("primary", "rifle_carbine")
	var shop: ShopPanel = ShopPanel.new()
	shop.shop_filter = "armory"
	t.add_child(shop)
	var row := shop._list.row("rifle_carbine")
	t.check(row.item() == "rifle_carbine" and row.verdict() == "same" and row.title() == "Ashfront Carbine",
			"a shop row pictures its item and marks the one you wear as level")
	shop.open_tab("sell")
	shop.pick("dmr_longshot")
	t.check(shop._list.row("dmr_longshot").verdict() == "up" and shop._list.row("power_cell").verdict() == ""
			and shop._list.row("power_cell").item() == "power_cell", "Sell marks an upgrade, and pictures loot unmarked")
	t.check(shop.card.against_text() == "Rarer than your Ashfront Carbine" and "+36" in shop.card.differences_shown(),
			"the card says why and shows the differences")
	shop.pick("power_cell")
	t.check(shop.card.against_text() == "" and shop.card.differences_shown().is_empty(), "loot is held against nothing")
	# Online, what you wear is the server's word, not the local profile's.
	shop.account = {"scrip": 10, "stash": ["dmr_longshot", "rifle_carbine"], "loadout": {"primary": "dmr_longshot"}}
	shop.refresh()
	t.check(shop._list.row("rifle_carbine").verdict() == "down", "online the marks follow the account's loadout")
	shop.queue_free()

	var hub := Hub.new()
	t.add_child(hub)
	t.check(hub._locker.list.row("primary:dmr_longshot").verdict() == "up"
			and hub._stash_page.list.row("dmr_longshot").verdict() == "up", "the locker and the stash mark an upgrade")
	hub.equip("primary", "dmr_longshot")
	t.check(hub._locker.list.row("primary:rifle_carbine").verdict() == "down"
			and hub._craft.list.keys().all(func(key: String) -> bool: return hub._craft.list.row(key).item() == key),
			"a new loadout turns the marks round, and every recipe is pictured")
	t.check(hub._insure.list.row("dmr_longshot").item() == "dmr_longshot"
			and hub._insure.list.row("dmr_longshot").verdict() == "", "insurance pictures what you own, unmarked")
	t.check(hub._jobs.list.keys().all(func(key: String) -> bool: return hub._jobs.list.row(key).item() == ""),
			"a contract has no picture")
	hub.queue_free()

	var market := MarketPanel.new()
	market.account = {"stash": ["rifle_carbine"], "scrip": 900, "loadout": {"primary": "rifle_carbine"}}
	market.state = {"trades_left": 3, "listings": [{"id": 1, "item": "dmr_longshot", "count": 1, "price": 900,
			"mine": false, "seller": "Ada"}]}
	t.add_child(market)
	var marks := market._rows.find_children("Mark", "", true, false)
	t.check(marks.size() == 1 and marks[0].verdict == "up"
			and market._rows.find_children("Picture", "", true, false).size() == 1, "the market pictures and marks a listing")
	market.queue_free()
	t.check(Look.weapon_files("dmr_longshot").size() == 2 and Look.weapon_files("blade_arc").size() == 1
			and Look.weapon_files("medkit").is_empty(), "a weapon names the files its picture loads ahead")
	t.check(ItemPictures.shared(t.get_tree()) == null, "headless there is no picture sheet")
	await t.frames(1)
	Profile.reset()


## Every number held apart belongs to a line the card really shows, so a
## reworded fact cannot quietly lose its difference.
static func _every_line_found(t: Node) -> void:
	var lost: Array[String] = []
	for id: String in ItemDB.all_ids():
		if Loadout.slot_of(id) == "":
			continue
		var lines := ItemCard.facts(id)
		var numbers := ItemCard._numbers(id)
		for start: String in numbers:
			# A zero is not worth a line of its own.
			if float(numbers[start][0][0]) == 0.0 or (start == "Headshots:" and float(numbers[start][0][0]) <= 1.0):
				continue
			if not lines.any(func(line: String) -> bool: return line.begins_with(start)):
				lost.append("%s %s" % [id, start])
	t.check(lost.is_empty(), "every compared number has its line on the card (%s)" % ", ".join(lost))
