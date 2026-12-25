class_name Hub
extends Control
## The screens behind the stations of your home base, and the travel screen
## between places. The game never opens on this: it opens in your home base,
## and each station there (`STATIONS`) shows one part of it on its own screen
## in the room (`Main` puts this in a viewport shown on a `WorldScreen`):
## the locker your loadout, the mastery bench your variants, the records
## board your stash and last life, and the trader the shops. The wardrobe is
## a mirror, not a screen: it opens the phone's Mirror app, which scrolls
## through `character` (kept here, never shown). Going online is the
## phone's Servers app, not a station. There is no deploy screen: you
## leave for a world through a squad portal opened from the watch.
##
## It also keeps what is on show: the local profile, or the account a server
## keeps for you while you are in its lobby (`enter_lobby`).

## In a server's lobby: change the loadout or a mastery pick there.
signal online_equip_requested(slot: String, item_id: String)
signal online_pick_requested(track: String, variant_id: String)
## In a server's lobby: buy from a hub shop, or sell stash items ("" sells all loot).
signal online_buy_requested(shop_id: String, item_id: String)
signal online_sell_requested(item_id: String, count: int)
## In a server's lobby: craft one item at the gunsmith bench.
signal online_craft_requested(item_id: String)
## In a server's lobby: "insure" a stash item or "cancel" the policy.
signal online_insure_requested(action: String, item_id: String)
## In a server's lobby: "take" or "drop" a contract, or "reroll" the offers.
signal online_contract_requested(action: String, job_id: String)
## The line on going online changed (`set_online_status`). The phone's
## Servers app shows it too.
signal online_status_changed(text: String)
## A station screen was put away (Esc or the button).
signal closed
## The player changed how their character looks.
signal look_changed(appearance: Dictionary)

const StashRules := preload("res://core/account/stash_rules.gd")
const MasteryPanel := preload("res://core/progression/mastery_panel.gd")
const CharacterPanel := preload("res://core/ui/character_panel.gd")
const MasteryBook := preload("res://core/progression/mastery_book.gd")
const RenownLedger := preload("res://core/progression/renown_ledger.gd")
const OfflineRecord := preload("res://core/progression/offline_record.gd")
const ShopPanel := preload("res://core/economy/shop_panel.gd")
const Economy := preload("res://core/economy/economy.gd")
const BeaconRun := preload("res://core/raid/beacon_run.gd")
const CraftPanel := preload("res://core/progression/craft_panel.gd")
const InsurePanel := preload("res://core/economy/insure_panel.gd")
const ContractPanel := preload("res://core/economy/contract_panel.gd")
const ItemCard := preload("res://core/ui/item_card.gd")
const TerminalStyle := preload("res://core/ui/terminal_style.gd")
const SafetyNets := preload("res://core/economy/safety_nets.gd")

## How wide a station's screen is laid out: the list and the item card.
const SCREEN_WIDTH := 1180.0

## Which sections of this screen each home base station shows. The stations
## themselves, with their titles, are `HomeBase.STATIONS`.
const STATIONS := {
	"locker": {"sections": ["loadout"]},
	"mastery": {"sections": ["mastery"]},
	# The records board also carries a contract board: the solo profile's
	# jobs solo (`Profile.contract`), the server's in its lobby.
	"records": {"sections": ["records", "jobs"]},
	"trader": {"sections": ["shop"]},
	# The fabricator on the gunsmith bench (`HomeBase.CraftConsole`).
	# Insurance is taken out there too, beside the crafting (`InsurePanel`).
	"craft": {"sections": ["craft", "insure"], "title": "Fabricator", "prompt": "Craft from your blueprints"},
}

## The console rail's name for each section a station shows.
const SECTION_NAMES := {
	"records": "Record & stash",
	"jobs": "Contracts",
	"loadout": "Loadout",
	"mastery": "Mastery",
	"craft": "Fabricate",
	"insure": "Insurance",
}

## Your account on the server you are connected to (see
## `StashService.snapshot`). Empty when not in a lobby: the hub then shows
## the local profile.
var account := {}

## How the last life ended (on the records board, over the stash).
var _result: Label
## The record's line: drops, kills, rank (over the stash).
var _stash: Label
## The locker's page: every slot's gear in one list, the big Equip button.
var _locker: LockerPage
var _locker_card: ItemCard
## The records board's stash page and its card.
var _stash_page: StashPage
var _stash_card: ItemCard
var _mastery: MasteryPanel
var _shop: ShopPanel
var _craft: CraftPanel
var _insure: InsurePanel
var _jobs: ContractPanel
var character: CharacterPanel
var _online_status: Label
## What the base's door says while in a server's lobby (`set_leave_text`).
var _leave_text := "Leave the server"
## The station whose screen is open, or "".
var station := ""
var _sections := {}
var _title: Label
var _backdrop: TextureRect
var _travel: Control
var _kept: Control
var _close_button: Button
## The frame a station's screen wears: its rail, its pages, its way out.
var console: ConsoleScreen
## True while the station pages are out of date: a refresh that comes with
## no station open (stepping into a portal, the account a server sends as
## you sign in) is not built then, where nobody sees it and its thousands of
## nodes froze the passage for half a second, but the next time a station
## opens. A headless game, which draws nothing, builds them at once.
var pages_stale := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Travel: a full-screen backdrop. At a station: the screen's dark glass.
	_backdrop = TextureRect.new()
	_backdrop.texture = Look.backdrop()
	_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	theme = TerminalStyle.theme()

	# Travelling: the title and a line on what is happening, centered.
	_travel = CenterContainer.new()
	_travel.name = "Travel"
	_travel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_travel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(SCREEN_WIDTH, 0)
	box.add_theme_constant_override("separation", 10)
	_travel.add_child(box)

	# At a station: the console frame every screen you walk up to wears.
	console = ConsoleScreen.new()
	console.name = "Console"
	console.closed.connect(close)
	add_child(console)
	# Kept for the phone's Mirror app, never shown on a station.
	_kept = Control.new()
	_kept.name = "Kept"
	_kept.visible = false
	add_child(_kept)

	_title = _text("VERGE", 40, Color(1.0, 0.55, 0.25))
	box.add_child(_title)

	_stash_page = StashPage.new()
	_stash_page.hub = self
	_stash_card = _stash_page.card
	_result = _stash_page.result
	_stash = _stash_page.blurb
	_page("records", _stash_page)

	_locker = LockerPage.new()
	_locker.hub = self
	_locker_card = _locker.card
	_page("loadout", _locker)

	_mastery = MasteryPanel.new()
	_mastery.pick_requested.connect(func(track: String, variant_id: String) -> void:
		online_pick_requested.emit(track, variant_id))
	_page("mastery", _mastery)

	character = CharacterPanel.new()
	character.appearance = Profile.appearance
	character.saved = Profile.saved_looks.duplicate(true)
	character.changed.connect(func(appearance: Dictionary) -> void: look_changed.emit(appearance))
	_section(box, "character").add_child(character)

	_shop = ShopPanel.new()
	_shop.buy_requested.connect(func(shop_id: String, item_id: String) -> void:
		online_buy_requested.emit(shop_id, item_id))
	_shop.sell_requested.connect(func(item_id: String, count: int) -> void:
		online_sell_requested.emit(item_id, count))
	_shop.changed.connect(_refresh_gear)
	_shop.name = "Shop"
	_sections["shop"] = _shop
	console.add_page(_shop, "Trader", false, _station_of("shop"))

	_craft = CraftPanel.new()
	_craft.craft_requested.connect(func(item_id: String) -> void: online_craft_requested.emit(item_id))
	_craft.changed.connect(_refresh_gear)
	_page("craft", _craft)

	_insure = InsurePanel.new()
	_insure.insure_requested.connect(func(action: String, item_id: String) -> void:
		online_insure_requested.emit(action, item_id))
	_insure.changed.connect(_refresh_gear)
	_page("insure", _insure)

	_jobs = ContractPanel.new()
	_jobs.asked.connect(_on_job_asked)
	_page("jobs", _jobs)

	_online_status = _text("", 14, Color(1.0, 0.8, 0.4))
	var status := VBoxContainer.new()
	status.name = "Status"
	box.add_child(status)
	_sections["status"] = status
	status.add_child(_online_status)

	_close_button = console.step_away
	refresh({})
	TerminalStyle.dress(self)
	close()


## A page a station shows (a `ConsolePage`): a line on the console's rail
## (`SECTION_NAMES`).
func _page(id: String, page: Control) -> void:
	page.name = id.capitalize()
	_sections[id] = page
	console.add_page(page, SECTION_NAMES[id], false, _station_of(id))


## A part of the screen kept off the console: the character's (the phone's
## Mirror app shows it).
func _section(_box: VBoxContainer, id: String) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.name = id.capitalize()
	section.add_theme_constant_override("separation", 10)
	_sections[id] = section
	_kept.add_child(section)
	return section


## The title of the station a section belongs to, for the rail's headings
## when one console shows several stations.
func _station_of(section_id: String) -> String:
	for id: String in STATIONS:
		if section_id in STATIONS[id]["sections"]:
			return str(HomeBase.STATIONS[id]["title"]) if HomeBase.STATIONS.has(id) \
					else str(STATIONS[id].get("title", id))
	return ""


## The sections the open station's console offers, in rail order.
func shown_sections() -> Array[String]:
	var out: Array[String] = []
	if station == "":
		return out
	var pages := console.offered()
	for id: String in _sections:
		if _sections[id] in pages:
			out.append(id)
	return out


## Opens what a station in the home base offers (a key of `STATIONS`) on
## this screen. Esc or the button steps away again.
## `also` names other stations whose sections this console shows as well (a
## starter base's shared consoles, see `HomeBase.also_shows`).
func open_station(id: String, also: Array = []) -> void:
	if not STATIONS.has(id):
		return
	station = id
	_craft.show_message("")
	_insure.show_message("")
	var sections: Array = STATIONS[id]["sections"].duplicate()
	var names: Array[String] = [str(HomeBase.STATIONS[id]["title"]) if HomeBase.STATIONS.has(id)
			else str(STATIONS[id].get("title", id))]
	for other: Variant in also:
		if not STATIONS.has(other):
			continue
		names.append(str(HomeBase.STATIONS[other]["title"]) if HomeBase.STATIONS.has(other) else str(other))
		for section: String in STATIONS[other]["sections"]:
			if section not in sections:
				sections.append(section)
	if pages_stale:
		_refresh_pages()
	console.offer(sections.map(func(section: String) -> Control: return _sections[section]))
	console.title = names[0]
	var prompt := str(HomeBase.STATIONS.get(id, STATIONS[id]).get("prompt", STATIONS[id].get("prompt", "")))
	console.crumb = "Home base  //  %s" % (" · ".join(names) if names.size() > 1 else prompt)
	console.chips = [["◈ %s SCRIP" % ShopPanel._grouped(scrip()), ShopPanel.SCRIP_COLOR]]
	console.visible = true
	_travel.visible = false
	_backdrop.visible = false
	visible = true


## The screen between places (connecting, travelling): the backdrop and a
## line on what is happening. Set the line with `set_online_status`.
func show_travel() -> void:
	station = ""
	_title.text = "VERGE"
	console.visible = false
	_travel.visible = true
	_backdrop.visible = true
	visible = true


## Puts the screen away: back to the world.
func close() -> void:
	var was := station
	station = ""
	visible = false
	if was != "":
		closed.emit()


func is_open() -> bool:
	return visible


func _unhandled_input(event: InputEvent) -> void:
	if station != "" and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


## How the last life ended, in a line or two. "" when there is nothing to say.
func result_text() -> String:
	return _result.text if _result else ""


func refresh(last_result: Dictionary) -> void:
	match last_result.get("outcome", ""):
		"left":
			var kept: Array = last_result.get("kept_gear", [])
			var left: Array = last_result.get("lost", [])
			_result.text = "Left alive with %s (worth %d). Kills: %d.%s%s" % [
				ItemDB.summarize(last_result.loot), last_result.loot_value, last_result.kills,
				"\nGear brought home: %s." % ItemDB.summarize(kept) if not kept.is_empty() else "",
				"\nLeft behind: %s." % ItemDB.summarize(left) if not left.is_empty() else ""]
			_result.modulate = Color(0.45, 1.0, 0.6)
		"died":
			var by: String = last_result.get("killed_by", "")
			var how := "%s killed you" % by if by != "" else "You died"
			var saved: Array = last_result.get("kept_gear", [])
			_result.text = "%s and you lost %s.%s" % [how, ItemDB.summarize(last_result.lost),
				"\nYour equipped gear came home: %s." % ItemDB.summarize(saved) if not saved.is_empty() else ""]
			_result.modulate = Color(1.0, 0.45, 0.4)
		_:
			_result.text = ""
	var bounty := Economy.payout(last_result)
	if bounty > 0:
		_result.text += "\nScrip brought home: +%d scrip." % bounty
	_mastery.show_result(last_result)
	_refresh_gear()


## Redraws the loadout and stash, keeping the last raid's result on screen.
func refresh_gear() -> void:
	_refresh_gear()


## The loadout on show: slot -> item id. The server's while in a lobby.
func current_loadout() -> Dictionary:
	return account.get("loadout", {}) if in_lobby() else Profile.loadout


func _refresh_gear() -> void:
	if not in_lobby():
		Profile.validate_loadout()
	# With no station open the pages wait for the next one that is.
	if station == "" and (Look.enabled or (visible and _travel.visible)):
		pages_stale = true
	else:
		_refresh_pages()
	# Clothing in the stash unlocks its outfits in the customizer.
	character.owned = Economy.unlocked_outfits(stash_items())
	character.set_appearance(Profile.appearance)
	character.saved = Profile.saved_looks.duplicate(true)


## Builds the pages that wait, if any do: under the lane on the way home, a
## page a step, so the first station opened there opens at once.
func freshen() -> void:
	await Look.breathe(self)
	if pages_stale:
		_refresh_pages()


## Rebuilds every station page from the stash and account on show: at once,
## except under the lane (`Look.breathe`).
func _refresh_pages() -> void:
	pages_stale = false
	_locker.refresh()
	await Look.breathe(self)
	_mastery.refresh()
	await Look.breathe(self)
	var record: Variant = account if in_lobby() else Profile
	var lifetime := int(record.get("renown")) if record.get("renown") != null else 0
	var offline_line := ""
	if in_lobby():
		# Offline play counts here only for the title and the record (`OfflineRecord`).
		lifetime = OfflineRecord.title_renown(account)
		offline_line = offline_text(account.get("offline"))
	_stash_page.record_line = "Drops %d   Left alive %d   Kills %d   %s%s" % [
		record.get("raids_played"), record.get("raids_extracted"), record.get("kills"),
		renown_text(lifetime) + BeaconRun.record_text(int(record.get("deepest_run") if record.get("deepest_run") != null else 0)), offline_line]
	_stash_page.refresh()
	await Look.breathe(self)
	_shop.refresh()
	await Look.breathe(self)
	_craft.refresh()
	await Look.breathe(self)
	_insure.refresh()
	await Look.breathe(self)
	_refresh_jobs()


## The records board's contract board: the server's jobs in its lobby, the
## solo profile's otherwise.
func _refresh_jobs() -> void:
	if _jobs == null:
		return
	_jobs.account = account if in_lobby() else {"contracts": Profile.contracts_state()}
	_jobs.note = "Jobs held on this server. The full board is in the Concourse." if in_lobby() \
			else "Offline jobs: kept in your solo profile on this computer."
	_jobs.refresh()


func _on_job_asked(action: String, job_id: String) -> void:
	if in_lobby():
		online_contract_requested.emit(action, job_id)
		return
	var result := Profile.contract(action, job_id)
	_refresh_jobs()
	if not result.get("ok", false):
		_jobs.show_message(str(result.get("error", "")))


## Rank and lifetime renown, as shown under the stash.
static func renown_text(lifetime: int) -> String:
	var rank := RenownLedger.rank_name(RenownLedger.rank_for(lifetime))
	var more := RenownLedger.to_next_rank(lifetime)
	if more <= 0:
		return "Rank %s   Renown %d" % [rank, lifetime]
	return "Rank %s   Renown %d   (%d to %s)" % [rank, lifetime, more,
			RenownLedger.rank_name(RenownLedger.rank_for(lifetime) + 1)]


## The offline record on an online account's records board, or "" if
## there is none: a line of its own, "Offline: drops 12, left alive 5, ...".
static func offline_text(record: Variant) -> String:
	var kept := OfflineRecord.clean(record)
	if int(kept.lives) == 0 and int(kept.kills) == 0 and int(kept.renown) == 0:
		return ""
	return "\nOffline: drops %d, left alive %d, kills %d, renown %d" % [kept.lives, kept.signed_out, kept.kills, kept.renown]


## Item ids in the stash that fit a slot, best first, without duplicates.
func options_for(slot: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in StashRules.equippable(stash_items()):
		if Loadout.fits(slot, id) and id not in out:
			out.append(id)
	out.sort_custom(func(a: String, b: String) -> bool: return ItemDB.item_value(a) > ItemDB.item_value(b))
	return out


## What the locker's card says about an item: whether you wear it, how many
## you have, and what it risks.
func _locker_notes(id: String) -> Array:
	var out: Array = []
	var slot := Loadout.slot_of(id)
	if slot != "" and equipped(slot) == id:
		out.append(["Equipped. It goes with you on your next deploy.", ItemCard.GOOD])
	else:
		out.append(["Equip it to take it on your next deploy.", ItemCard.MUTED])
	if StashRules.is_free(id):
		out.append(["Free scrap kit: you always have one.", ItemCard.MUTED])
	else:
		out.append(["In your stash: %d" % stash_items().count(id), ItemCard.GOOD])
		if str(_insured_item()) == id:
			out.append(["Insured: it comes home if you die with it.", ItemCard.GOOD])
		else:
			out.append(["Die with it and it drops in your bag.", ItemCard.WARN])
	return out


## The item your insurance covers, or "".
func _insured_item() -> String:
	var held: Dictionary = SafetyNets.clean(account.get("insurance", {})) if in_lobby() else Profile.insurance_policy()
	return str(held.get("item", ""))


## The stash, one entry an item kind with its count, rarest first.
func stash_counts() -> Dictionary:
	var counts := {}
	for id: Variant in stash_items():
		if typeof(id) == TYPE_STRING:
			counts[id] = int(counts.get(id, 0)) + 1
	return counts


## What the records board's card says about a stashed item.
func _stash_notes(id: String) -> Array:
	var have := stash_items().count(id)
	var out: Array = [["In your stash: %d, worth %d scrip." % [have, ItemDB.item_value(id) * have], ItemCard.GOOD]]
	var slot := Loadout.slot_of(id)
	if slot != "" and equipped(slot) == id:
		out.append(["Equipped in your loadout.", ItemCard.GOOD])
	return out


## Puts `id` in `slot` ("" leaves the slot empty): asks the server in a
## lobby, the profile solo.
func equip(slot: String, id: String) -> void:
	if in_lobby():
		# The server decides. The hub redraws when the account comes back.
		online_equip_requested.emit(slot, id)
		return
	if id == "":
		Profile.unequip(slot)
	else:
		Profile.equip(slot, id)
	_refresh_gear()


func _text(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## What the base's door says in a server's lobby: it leads back to the plaza
## when the server has one.
func set_leave_text(text: String) -> void:
	_leave_text = text


func leave_text() -> String:
	return _leave_text


func in_lobby() -> bool:
	return not account.is_empty()


## Switches the hub to the account a server keeps for you. `world` is the
## world that server runs.
func enter_lobby(p_account: Dictionary, _world: WorldDef) -> void:
	update_account(p_account)


## Shows a fresh copy of the server's account.
func update_account(p_account: Dictionary) -> void:
	account = p_account
	var book := MasteryBook.new()
	book.load_dict(account.get("mastery", {}))
	_mastery.book = book
	_mastery.loadout = account.get("loadout", {})
	_shop.account = account
	_craft.account = account
	_insure.account = account
	_refresh_gear()


## Back to the local profile.
func leave_lobby() -> void:
	account = {}
	_mastery.book = null
	_mastery.loadout = null
	_shop.account = null
	_craft.account = null
	_insure.account = null
	_refresh_gear()


func stash_items() -> Array:
	return account.get("stash", []) if in_lobby() else Profile.stash


## The home base upgrades on show: the server's account's, or the profile's.
func base_upgrades() -> Array:
	return account.get("base_upgrades", []) if in_lobby() else Profile.base_upgrades


## Which room stands in which socket of the base (`BasePlan`): the server's
## account in a lobby, the profile otherwise.
func base_plan() -> Dictionary:
	return account.get("base_plan", {}) if in_lobby() else Profile.base_plan


## The blueprints known: the server's account's, or the profile's.
func blueprints() -> Array:
	return account.get("blueprints", []) if in_lobby() else Profile.blueprints


## The scrip on show: the server's account's, or the profile's.
func scrip() -> int:
	return int(account.get("scrip", 0)) if in_lobby() else Profile.scrip


func equipped(slot: String) -> String:
	return account.get("loadout", {}).get(slot, "") if in_lobby() else Profile.equipped(slot)


## The line `set_online_status` last set.
func online_status() -> String:
	return _online_status.text if _online_status else ""


func set_online_status(text: String) -> void:
	if _online_status:
		_online_status.text = text
	online_status_changed.emit(text)


## The locker's page: every slot's gear in one list under the slot's
## heading (what you wear first, marked), the picked piece on the card, and
## the big button under it that equips it, or takes off what you wear.
## Filter chips cut the list to guns, blades, gear or mods.
class LockerPage:
	extends ConsolePage

	var hub: Hub

	func _ready() -> void:
		card.notes = hub._locker_notes
		card.worn = hub.current_loadout
		blurb.text = "Gear you equip goes with you and is lost if you die; sign out alive and it comes home. Scrap gear is free."
		use_filters(["guns", "blades", "gear", "mods"])
		refresh()

	## Which filter chip a slot's rows count under.
	static func slot_kind(slot: String) -> String:
		if slot in Loadout.ATTACHMENT_SLOTS:
			return "mods"
		match slot:
			"primary", "sidearm", "power":
				return "guns"
			"melee":
				return "blades"
		return "gear"

	func _fill() -> void:
		if hub == null:
			return
		for slot: String in Loadout.SLOTS:
			var kind := slot_kind(slot)
			var worn := hub.equipped(slot)
			var ids: Array[String] = []
			if worn != "":
				ids.append(worn)
			for id in hub.options_for(slot):
				if id != worn:
					ids.append(id)
			var shown := ids.filter(func(_id: String) -> bool: return shows_kind(kind))
			if ids.is_empty() and shows_kind(kind):
				list.add_heading(Loadout.SLOT_NAMES[slot])
				list.add_row("%s:" % slot, "Nothing to wear", "Buy one at the trader", "", Color(0.55, 0.6, 0.64), true)
				continue
			if shown.is_empty():
				continue
			list.add_heading(Loadout.SLOT_NAMES[slot])
			for id: String in shown:
				var have := "Free scrap" if StashRules.is_free(id) else "x%d in stash" % hub.stash_items().count(id)
				var row := list.add_item("%s:%s" % [slot, id], id, have, "WORN" if id == worn else "",
						false, hub.current_loadout())
				row.name = "Slot_%s_%s" % [slot, id]

	func _picked(key: String) -> void:
		var slot := key.get_slice(":", 0)
		var id := key.get_slice(":", 1)
		card.empty_text = "Nothing in your stash fits the %s. Buy one at the trader or bring one home." % str(
				Loadout.SLOT_NAMES.get(slot, "slot")).to_lower() if key != "" else "Pick something in the list."
		card.show_item(id)
		if id == "":
			_set_action("")
			return
		var worn := hub.equipped(slot)
		if worn == id:
			_set_action("Take off", "", "The %s goes empty: you deploy without one" % str(Loadout.SLOT_NAMES[slot]).to_lower())
		else:
			_set_action("Equip", "", "Replaces your %s" % ItemDB.item_name(worn) if worn != ""
					else "Fills the empty %s" % str(Loadout.SLOT_NAMES[slot]).to_lower())

	func _act(key: String) -> void:
		var slot := key.get_slice(":", 0)
		var id := key.get_slice(":", 1)
		if id == "":
			return
		hub.equip(slot, "" if hub.equipped(slot) == id else id)


## The records board's stash page: how the last life ended and your record
## over the list, everything stashed in it (rarest first), the picked item
## on the card, and an Equip button for gear you do not wear yet. Filter
## chips cut the list by kind.
class StashPage:
	extends ConsolePage

	var hub: Hub
	## How the last life ended.
	var result: Label
	## Drops, kills, rank: the blurb's text.
	var record_line := ""

	func _init() -> void:
		super()
		result = _label("", 17, Color.WHITE, true)
		result.name = "Result"
		top.get_parent().add_child(result)
		top.get_parent().move_child(result, 0)

	func _ready() -> void:
		card.notes = hub._stash_notes
		card.worn = hub.current_loadout
		card.empty_text = "Your stash is empty. Bring loot home to fill it."
		list.empty_text = "Nothing stashed yet. Bring loot home, or bank it at a depot."
		use_filters(["guns", "blades", "gear", "mods", "supplies", "loot"])
		refresh()

	func console_chips() -> Array:
		if hub == null:
			return []
		var out: Array = [["◈ %s SCRIP" % ShopPanel._grouped(hub.scrip()), ShopPanel.SCRIP_COLOR],
				["STASH VALUE %s" % ShopPanel._grouped(ItemDB.total_value(hub.stash_items())), TerminalStyle.CYAN]]
		if hub.in_lobby():
			out.append(["ON THIS SERVER", TerminalStyle.CYAN])
		return out

	func _fill() -> void:
		if hub == null:
			return
		blurb.text = record_line
		result.visible = result.text != ""
		var counts := hub.stash_counts()
		var ids: Array = counts.keys()
		ids.sort_custom(func(a: String, b: String) -> bool:
			if ItemDB.item_rarity(a) != ItemDB.item_rarity(b):
				return ItemDB.item_rarity(a) > ItemDB.item_rarity(b)
			return ItemDB.item_value(a) > ItemDB.item_value(b) if ItemDB.item_value(a) != ItemDB.item_value(b) else a < b)
		for id: String in ids:
			if not shows(id):
				continue
			var row := list.add_item(id, id, "x%d · %s" % [counts[id], ItemCard.short_kind(id)],
					ShopPanel._grouped(ItemDB.item_value(id) * int(counts[id])), false, hub.current_loadout())
			row.name = "Stash_%s" % id

	func _picked(id: String) -> void:
		card.show_item(id)
		var slot := Loadout.slot_of(id) if id != "" else ""
		if slot == "" or id not in StashRules.equippable(hub.stash_items()):
			_set_action("")
			return
		var worn := hub.equipped(slot)
		if worn == id:
			_set_action("Equip", "", "Already in your %s" % str(Loadout.SLOT_NAMES[slot]).to_lower(), false)
		else:
			_set_action("Equip", "", "Into the %s slot%s" % [str(Loadout.SLOT_NAMES[slot]).to_lower(),
					", replacing your %s" % ItemDB.item_name(worn) if worn != "" else ""])

	func _act(id: String) -> void:
		var slot := Loadout.slot_of(id)
		if slot != "":
			hub.equip(slot, id)
