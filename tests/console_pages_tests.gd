extends RefCounted
## Checks for the base stations' console pages (`ConsolePage`): the locker,
## the records board's stash and contracts, mastery, the fabricator and
## insurance each a list with the card and one big button, and the filter
## chips. The test runner finds this file by itself (`-- --only console_pages`).

const Contracts := preload("res://core/economy/contracts.gd")


static func run(t: Node) -> void:
	print("Console pages: the base's stations as lists with one button")
	Profile.reset()
	Profile.welcome_granted = true
	Profile.scrip = 2000
	Profile.add_to_stash(["rifle_carbine", "dmr_longshot", "blade_arc", "optic_scope", "frame_trooper", "power_cell",
			"medkit"])
	var hub := Hub.new()
	t.add_child(hub)
	await t.frames(2)

	# The locker: every slot's gear in one list, picked rows spend nothing.
	var locker := hub._locker
	t.check(locker is ConsolePage and locker.list.row("primary:dmr_longshot") != null
			and locker.list.row("melee:blade_arc") != null and locker.list.row("optic:optic_scope") != null,
			"the locker lists each slot's gear in one list")
	t.check(not hub._sections["loadout"].find_children("*", "OptionButton", true, false).size() > 0,
			"the locker has no drop-down pickers left")
	locker.set_filter("blades")
	t.check(locker.list.keys().all(func(key: String) -> bool: return key.begins_with("melee:"))
			and locker.list.row("melee:blade_arc") != null, "the Blades chip leaves only blades")
	locker.set_filter("all")
	locker.pick("primary:dmr_longshot")
	t.check(Profile.equipped("primary") != "dmr_longshot" and locker.action.verb() == "EQUIP"
			and locker.card.item_id == "dmr_longshot", "a pick shows the item and offers Equip, equipping nothing")
	locker.action.press()
	t.check(Profile.equipped("primary") == "dmr_longshot" and locker.list.row("primary:dmr_longshot").value() == "WORN",
			"Equip wears it, and its row says so")

	# The stash: what you own, filtered by kind, Equip for gear not worn.
	var stash := hub._stash_page
	t.check(stash.list.row("power_cell") != null and stash.list.row("blade_arc") != null, "the stash lists what is stashed")
	stash.set_filter("loot")
	t.check(stash.list.keys() == (["power_cell"] as Array[String]), "the Loot chip leaves only loot")
	stash.set_filter("supplies")
	t.check(stash.list.keys() == (["medkit"] as Array[String]), "the Supplies chip leaves only supplies")
	stash.set_filter("all")
	stash.pick("power_cell")
	t.check(not stash.action.visible, "loot has nothing to press")
	stash.pick("blade_arc")
	t.check(stash.action.verb() == "EQUIP", "gear you do not wear can be equipped from the stash")
	stash.action.press()
	t.check(Profile.equipped("melee") == "blade_arc", "and it goes in its slot")
	t.check(stash.console_chips().size() >= 2, "the stash page shows its scrip and the stash's value on chips")

	# Contracts: take a job with the button, drop it the same way.
	var jobs := hub._jobs
	var offer := ""
	for key: String in jobs.list.keys():
		if key.begins_with("take:") and not jobs.list.row(key).dim:
			offer = key
			break
	jobs.pick(offer)
	t.check(offer != "" and jobs.action.verb() == "TAKE" and not jobs.action.button.disabled,
			"an offer on the board can be taken")
	jobs.action.press()
	await t.frames(1)
	var id := offer.get_slice(":", 1)
	t.check(Contracts.held(Profile.contracts_state()).any(func(e: Dictionary) -> bool: return e.id == id)
			and jobs.list.row("drop:%s" % id) != null, "taking it holds it, and it shows under Held")
	jobs.pick("drop:%s" % id)
	t.check(jobs.action.verb() == "DROP" and jobs.card.item_id == "", "a held job shows on the card with Drop")

	# Mastery: a variant is used with the button once unlocked.
	var mastery := hub._mastery
	var track: String = mastery.loadout_tracks()[0]
	Profile.mastery.add_xp(track, 100000)
	mastery.refresh()
	var variant := ""
	for key: String in mastery.list.keys():
		if key.begins_with(track + ":") and key != track + ":":
			variant = key
			break
	mastery.pick(variant)
	t.check(variant != "" and mastery.action.verb() == "USE" and not mastery.action.button.disabled,
			"an unlocked variant can be put to use")
	mastery.action.press()
	t.check(Profile.mastery.picked(track) == variant.get_slice(":", 1), "Use picks it")

	# No page keeps a heading that repeats the console's title.
	for page_id: String in ["loadout", "records", "jobs", "mastery", "craft", "insure"]:
		var page: Control = hub._sections[page_id]
		var heads := page.find_children("*", "Label", true, false).filter(func(label: Label) -> bool:
			return label.text in ["LOADOUT", "STASH", "MASTERY", "BLUEPRINTS", "INSURANCE", "CONTRACT BOARD"])
		t.check(page is ConsolePage and heads.is_empty(), "the %s page is a console page with no repeated heading" % page_id)
	hub.queue_free()
	await t.frames(1)
	Profile.reset()
