extends ConsolePage
## The insurance page on the fabricator (DESIGN.md section 10, "Safety
## nets"), a console page (`ConsolePage`): the policy you hold over the
## list, every item you own that can be insured in it with its premium, and
## the big button under the card that insures the picked one (or cancels the
## policy on the one insured). One policy at a time.
##
## Solo it insures with the local `Profile`. Online, set `account` to the
## server's snapshot: the panel then only asks (`insure_requested`) and shows
## whatever the server sends back.
##
## Load with `const InsurePanel := preload("res://core/economy/insure_panel.gd")`.

const SafetyNets := preload("res://core/economy/safety_nets.gd")
const ShopPanel := preload("res://core/economy/shop_panel.gd")

## Online: the server decides, so nothing changes until `account` is updated.
## `action` is "insure" or "cancel".
signal insure_requested(action: String, item_id: String)
## Solo: the local profile's scrip or policy changed.
signal changed

## Online: the server's account snapshot. Null means the local profile.
var account: Variant = null


func _ready() -> void:
	card.notes = notes_for
	card.empty_text = "Nothing you own can be insured yet."
	list.empty_text = "Nothing you own can be insured yet. Gear you bring home or buy shows here."
	use_filters(["guns", "blades", "gear", "mods"])
	refresh()


func scrip() -> int:
	return int(account.get("scrip", 0)) if account != null else Profile.scrip


func stash_items() -> Array:
	return account.get("stash", []) if account != null else Profile.stash


## The policy: the server's account's, or the profile's.
func policy() -> Dictionary:
	if account != null:
		return SafetyNets.clean(account.get("insurance", {}))
	return Profile.insurance_policy()


func now() -> float:
	return Time.get_unix_time_from_system()


## The items that could be insured, each once, dearest first.
func choices() -> Array[String]:
	var out: Array[String] = []
	for id: Variant in stash_items():
		if typeof(id) == TYPE_STRING and id not in out and SafetyNets.insurable(id):
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool:
		var va := ItemDB.item_value(a)
		var vb := ItemDB.item_value(b)
		return va > vb if va != vb else a < b)
	return out


## Why `item_id` cannot be insured right now, or "".
func blocked(item_id: String) -> String:
	return SafetyNets.blocked(policy(), stash_items(), scrip(), item_id, now())


func insure(item_id: String) -> void:
	if account != null:
		insure_requested.emit("insure", item_id)
		return
	var result := Profile.insure(item_id)
	show_message("%s is insured." % ItemDB.item_name(item_id) if result.ok else str(result.get("error", "")))
	refresh()
	if result.ok:
		changed.emit()


func cancel() -> void:
	if account != null:
		insure_requested.emit("cancel", "")
		return
	var result := Profile.cancel_insurance()
	show_message("Policy cancelled." if result.ok else str(result.get("error", "")))
	refresh()
	if result.ok:
		changed.emit()


## What the policy line says.
func policy_text() -> String:
	var held := policy()
	var item := str(held.get("item", ""))
	if item != "":
		return "Insured: %s." % ItemDB.item_name(item)
	var wait := SafetyNets.wait_left(held, now())
	if wait > 0.0:
		return "No policy. A new one is ready in %s." % SafetyNets.wait_text(wait)
	return "No policy held."


func _fill() -> void:
	blurb.text = "%s Insure one item: die with it on you and it is recalled home instead of dropping in your bag." % policy_text()
	var held := str(policy().get("item", ""))
	for id in choices():
		if not shows(id):
			continue
		var why := blocked(id)
		var row := list.add_row(id, ItemDB.item_name(id), "Insured" if held == id else ItemCard.short_kind(id),
				"" if held == id else ShopPanel._grouped(SafetyNets.premium(id)),
				ItemDB.RARITY_COLORS[ItemDB.item_rarity(id)], why != "" and held != id)
		row.name = "Insure_%s" % id


func _picked(id: String) -> void:
	card.show_item(id)
	if id == "":
		_set_action("")
		return
	if str(policy().get("item", "")) == id:
		_set_action("Cancel policy", "", "It drops in your bag again if you die with it", true)
		return
	var premium := SafetyNets.premium(id)
	var why := blocked(id)
	if why != "":
		_set_action("Insure", "◈ %s" % ShopPanel._grouped(premium), why, false)
	else:
		_set_action("Insure", "◈ %s" % ShopPanel._grouped(premium),
				"%s scrip left after this · a claim ends the policy" % ShopPanel._grouped(scrip() - premium))


func _act(id: String) -> void:
	if str(policy().get("item", "")) == id:
		cancel()
	else:
		insure(id)


## What the card says about insuring an item: the premium and the cover.
func notes_for(item_id: String) -> Array:
	var out: Array = []
	if str(policy().get("item", "")) == item_id:
		out.append(["Insured. Die with it on you and it is recalled home.", ItemCard.GOOD])
		return out
	var premium := SafetyNets.premium(item_id)
	out.append(["Premium: %d scrip" % premium, ItemCard.GOOD if scrip() >= premium else ItemCard.WARN])
	out.append(["If you die with it on you, it comes home instead of dropping in your bag.", ItemCard.MUTED])
	var why := blocked(item_id)
	if why != "":
		out.append([why, ItemCard.WARN])
	out.append(["A claim ends the policy and the next one waits %d hours. Crafted gear lost uninsured still pays back %d%% of its parts."
			% [roundi(SafetyNets.COOLDOWN / 3600.0), roundi(SafetyNets.SALVAGE_SHARE * 100.0)], ItemCard.MUTED])
	return out

