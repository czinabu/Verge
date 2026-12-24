extends ConsolePage
## The fabricator's page on the gunsmith bench, a console page
## (`ConsolePage`): every recipe in a list, what it takes against what the
## stash holds on the card, and the big Craft button under it. Recipes whose
## blueprint is not known yet are listed dim, so there is something to hunt
## for.
##
## Solo it crafts with the local `Profile`. Online, set `account` to the
## server's snapshot: the panel then only asks (`craft_requested`) and shows
## whatever the server sends back.
##
## Load with `const CraftPanel := preload("res://core/progression/craft_panel.gd")`.

const Crafting := preload("res://core/progression/crafting.gd")
const ShopPanel := preload("res://core/economy/shop_panel.gd")

const SCRIP_COLOR := Color(1.0, 0.85, 0.4)

## Online: the server decides, so nothing changes until `account` is updated.
signal craft_requested(item_id: String)
## Solo: the local profile's stash or scrip changed.
signal changed

## Online: the server's account snapshot. Null means the local profile.
var account: Variant = null


func _ready() -> void:
	card.notes = notes_for
	card.worn = worn
	card.empty_text = "No recipes."
	list.empty_text = "No recipes."
	use_filters(["guns", "blades", "gear", "mods", "supplies"])
	refresh()


func scrip() -> int:
	return int(account.get("scrip", 0)) if account != null else Profile.scrip


## What you wear (slot -> item id), for the rows' and the card's marks.
func worn() -> Dictionary:
	return account.get("loadout", {}) if account != null else Profile.loadout


func stash_items() -> Array:
	return account.get("stash", []) if account != null else Profile.stash


## The blueprints known: the server's account's, or the profile's.
func blueprints() -> Array:
	return account.get("blueprints", []) if account != null else Profile.blueprints


## Why `item_id` cannot be crafted right now, or "".
func blocked(item_id: String) -> String:
	return Crafting.blocked(stash_items(), blueprints(), scrip(), item_id)


## What a craft costs, with what the stash holds of each part:
## "3 Upgrade Data (have 1), 2 Power Cell (have 4), 400 scrip".
func cost_text(item_id: String) -> String:
	var parts: Array[String] = []
	var need := Crafting.needs(item_id)
	for part: String in need:
		parts.append("%d %s (have %d)" % [need[part], ItemDB.item_name(part), stash_items().count(part)])
	parts.append("%d scrip" % Crafting.fee(item_id))
	return ", ".join(parts)


## Crafts one item: asks the server online, crafts with the profile solo.
func craft(item_id: String) -> void:
	if account != null:
		craft_requested.emit(item_id)
		return
	var result := Profile.craft(item_id)
	show_message("Crafted %s. It is in your stash." % ItemDB.item_name(item_id) if result.ok
			else str(result.get("error", "")))
	refresh()
	if result.ok:
		changed.emit()


func _fill() -> void:
	blurb.text = "Blueprints known: %d of %d.   Upgrade data: %d.   A craft takes parts from your stash and a fee." % [
			blueprints().size(), Crafting.blueprints().size(), stash_items().count(Crafting.UPGRADE_DATA)]
	var known_ids: Array[String] = []
	var unknown_ids: Array[String] = []
	for id in Crafting.ids():
		if shows(id):
			(known_ids if Crafting.is_known(id, blueprints()) else unknown_ids).append(id)
	for group: Array in [["Known blueprints", known_ids], ["Not found yet", unknown_ids]]:
		if (group[1] as Array).is_empty():
			continue
		list.add_heading(group[0])
		for id: String in group[1]:
			var known: bool = Crafting.is_known(id, blueprints())
			var row := list.add_item(id, id, status_text(id),
					ShopPanel._grouped(Crafting.fee(id)) if known else "",
					blocked(id) != "", worn())
			row.name = "Recipe_%s" % id


func _picked(id: String) -> void:
	card.show_item(id)
	if id == "":
		_set_action("")
		return
	var fee := Crafting.fee(id)
	var why := blocked(id)
	if not Crafting.is_known(id, blueprints()):
		_set_action("Craft", "", "Find its blueprint out in the war first", false)
	elif why != "":
		_set_action("Craft", "◈ %s" % ShopPanel._grouped(fee), why, false)
	else:
		_set_action("Craft", "◈ %s" % ShopPanel._grouped(fee),
				"%s scrip left after this · it goes to your stash" % ShopPanel._grouped(scrip() - fee))


func _act(id: String) -> void:
	craft(id)


## The short line on a recipe's row: ready, what is short, or not known.
func status_text(item_id: String) -> String:
	if not Crafting.is_known(item_id, blueprints()):
		return "Blueprint not found"
	var why := blocked(item_id)
	return "Ready" if why == "" else why


## What the card says about a recipe: the blueprint, each part against what
## the stash holds, the fee, and where to find a missing blueprint.
func notes_for(item_id: String) -> Array:
	var out: Array = []
	var blueprint := Crafting.blueprint_of(item_id)
	if not Crafting.is_known(item_id, blueprints()):
		out.append(["Needs the %s, not found yet. %s" % [ItemDB.item_name(blueprint),
				"Expedition blueprints turn up out in the cold." if ItemDB.has_tag(blueprint, "expedition")
				else "Blueprints turn up out in the war."], ItemCard.WARN])
		return out
	if blueprint != "":
		out.append(["Blueprint known: %s" % ItemDB.item_name(blueprint), ItemCard.GOOD])
	var need := Crafting.needs(item_id)
	for part: String in need:
		var have := stash_items().count(part)
		out.append(["%d %s: you have %d" % [need[part], ItemDB.item_name(part), have],
				ItemCard.GOOD if have >= int(need[part]) else ItemCard.WARN])
	var fee := Crafting.fee(item_id)
	out.append(["Fee: %d scrip" % fee, ItemCard.GOOD if scrip() >= fee else ItemCard.WARN])
	return out

