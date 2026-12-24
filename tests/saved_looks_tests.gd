extends RefCounted
## Checks for the Mirror app's saved looks, locked rows and trying on
## clothes from the Tailor (`CharacterPanel`, docs/systems/ui-phone-watch.md).

const Human := preload("res://core/visual/human.gd")
const CharacterPanel := preload("res://core/ui/character_panel.gd")


static func run(t: Node) -> void:
	print("Saved looks and try-ons")
	_try_ons(t)
	_locks(t)
	_saves(t)
	_profile(t)
	await _in_game(t)


static func _panel(t: Node, owned: Array = []) -> CharacterPanel:
	var panel := CharacterPanel.new()
	panel.owned = owned
	panel.appearance = {"build": "m", "skin": 2, "paints": {}}
	t.add_child(panel)
	return panel


static func _offers(panel: CharacterPanel, key: String, value: Variant) -> bool:
	return panel.options_for(key).any(func(option: Array) -> bool: return option[0] == value)


static func _try_ons(t: Node) -> void:
	var panel := _panel(t)
	var kept := []
	var tried := [0]
	panel.changed.connect(func(look: Dictionary) -> void: kept.append(look))
	panel.tried.connect(func() -> void: tried[0] += 1)
	var plain: String = panel.appearance["body"]
	t.check(not _offers(panel, "body", "Swat"), "clothes you don't own are not offered until you ask")
	panel.set_try_ons(true)
	t.check(_offers(panel, "body", "Swat") and _offers(panel, "body", plain), "trying on offers what the Tailor sells beside your own")
	t.check(not _offers(panel, "body", "King"), "clothes nothing hands out are not offered")
	panel.choose("body", "Swat")
	t.check(panel.trying() and panel.appearance["body"] == "Swat" and panel.worn()["body"] == plain and kept.is_empty()
			and tried[0] == 1, "trying something on shows it and keeps nothing")
	t.check("Trooper Outfit" in panel.pick_source("body") and "400" in panel.pick_source("body"), "it says what to buy and for how much")
	t.check(not panel.save_look() and panel.saved.is_empty(), "a look with something tried on can't be saved")
	panel.choose("skin", 4)
	t.check(kept.size() == 1 and kept[0]["skin"] == 4 and kept[0]["body"] == plain and panel.appearance["body"] == "Swat",
			"a colour picked meanwhile is kept, the clothes tried on are not")
	panel.set_appearance(kept[0])
	t.check(panel.appearance["body"] == "Swat" and panel.worn() == kept[0], "the kept look coming back leaves it on")
	panel.choose("build", "rm")
	t.check(panel.appearance["body"] == "Swat" and kept[-1]["build"] == "rm" and kept[-1]["body"] == plain,
			"a body of the same cut keeps it on")
	panel.choose("legs", "Punk")
	panel.choose("body", "Farmer")
	t.check(kept[-1]["body"] == "Farmer" and kept[-1]["legs"] in Human.STARTER["m"] and panel.appearance["legs"] == "Punk",
			"your own clothes can be picked beside it")
	panel.choose("build", "f")
	t.check(Human.player_look(kept[-1]) == kept[-1] and kept[-1]["build"] == "f", "changing to another cut keeps only clothes you own")
	panel.set_try_ons(false)
	panel.set_try_ons(true)
	panel.choose("body", "Punk")
	var count := kept.size()
	panel.set_try_ons(false)
	t.check(not panel.trying() and panel.appearance == kept[-1] and kept.size() == count and not _offers(panel, "body", "Punk"),
			"stopping takes it off and changes nothing kept")
	panel.set_try_ons(true)
	panel.choose("body", "Punk")
	panel.owned = [Human.outfit_id("f", "Punk")]
	panel.choose("skin", 1)
	t.check(not panel.trying() or panel.worn()["body"] != "Punk", "owning it is needed to keep it")
	panel.choose("body", "Worker")
	panel.choose("body", "Punk")
	t.check(not panel.trying() and kept[-1]["body"] == "Punk", "once bought, picking it keeps it")
	panel.queue_free()


static func _locks(t: Node) -> void:
	var panel := _panel(t, [Human.outfit_id("m", "Punk")])
	panel.set_appearance(Human.player_look({"build": "m", "body": "Punk", "hair": 5, "paints": {"trooper": "ashen"}},
			["m_Punk", "paint:ashen"]))
	panel.owned = ["m_Punk", "paint:ashen"]
	panel.set_appearance({"build": "m", "body": "Punk", "hair": 5, "paints": {"trooper": "ashen"}})
	panel.toggle_lock("body")
	panel.toggle_lock("hair")
	panel.toggle_lock("nonsense")
	t.check(panel.locked == ["body", "hair"], "only rows can be locked")
	var held := true
	var moved := {}
	for i in 30:
		panel.randomize_look()
		held = held and panel.appearance["body"] == "Punk" and panel.appearance["hair"] == 5 \
				and panel.appearance["build"] == "m" and panel.appearance.get("paints", {}) == {"trooper": "ashen"}
		moved[panel.appearance["skin"]] = true
	t.check(held, "Surprise me leaves locked rows, the body they are cut for and the armor paint alone")
	t.check(moved.size() > 1, "and still changes the rest")
	panel.toggle_lock("body")
	var bodies := {}
	for i in 60:
		panel.randomize_look()
		bodies[panel.appearance["build"]] = true
	t.check(bodies.size() > 1 and panel.appearance["hair"] == 5, "with the clothes let go, the body changes again")
	panel.queue_free()


static func _saves(t: Node) -> void:
	var panel := _panel(t, ["m_Punk", "paint:ashen"])
	var lists := []
	panel.saves_changed.connect(func(looks: Array) -> void: lists.append(looks))
	panel.set_appearance({"build": "m", "body": "Punk", "hair": 3, "paints": {"trooper": "ashen"}})
	t.check(panel.saved_at() == -1 and panel.save_look() and panel.saved_at() == 0 and lists.size() == 1, "the look worn can be saved")
	t.check(not panel.save_look() and panel.saved.size() == 1, "the same look is not saved twice")
	t.check(not panel.saved[0].has("paints"), "armor paint is not part of a saved look")
	panel.choose("body", "Farmer")
	panel.choose("hair", 1)
	t.check(panel.saved_at() == -1 and panel.wear_saved(0) == 0 and panel.appearance["body"] == "Punk"
			and panel.appearance["hair"] == 3 and panel.appearance.get("paints", {}) == {"trooper": "ashen"},
			"a saved look goes back on whole, over the paint worn now")
	panel.owned = []
	panel.choose("body", "Farmer")
	t.check(panel.wear_saved(0) == 1 and panel.appearance["body"] in Human.STARTER["m"] and panel.saved[0]["body"] == "Punk",
			"clothes no longer owned stay off, and the saved look keeps them")
	for i in 10:
		panel.choose("skin", i % Human.SKIN_TONES.size())
		panel.choose("eyes", i % Human.EYE_COLORS.size())
		panel.save_look()
	t.check(panel.saved.size() == Human.SAVED_MAX, "there is room for six")
	panel.remove_saved(0)
	panel.remove_saved(99)
	t.check(panel.saved.size() == Human.SAVED_MAX - 1 and lists[-1].size() == Human.SAVED_MAX - 1, "one can be removed")
	t.check(panel.wear_saved(-1) == 0 and panel.wear_saved(50) == 0, "a place with no look does nothing")
	panel.queue_free()


static func _profile(t: Node) -> void:
	var look := Human.mirror_look({"build": "f", "body": "Punk", "skin": 3})
	t.check(Human.saved_looks("junk").is_empty() and Human.saved_looks([7, look, look, null]) == [look]
			and Human.saved_looks(range(20).map(func(i: int) -> Dictionary: return {"skin": i % 6, "eyes": i / 6})).size() == Human.SAVED_MAX,
			"a broken save gives only valid looks, none twice, six at most")
	var was: Dictionary = Profile.to_dict()
	Profile.set_saved_looks([look])
	var data: Dictionary = JSON.parse_string(JSON.stringify(Profile.to_dict()))
	Profile.saved_looks = []
	Profile.load_dict(data)
	t.check(Profile.saved_looks == [look], "saved looks survive the save file, owned or not")
	data.erase("saved_looks")
	Profile.load_dict(data)
	t.check(Profile.saved_looks.is_empty(), "a save from before them has none")
	t.check("saved_looks" in Profile.WHO, "a fresh start keeps them, as it keeps your look")
	Profile.load_dict(was)


## At home with the phone's Mirror app.
static func _in_game(t: Node) -> void:
	var was: Dictionary = Profile.to_dict()
	Profile.reset()
	Profile.saved_looks = []
	Profile.set_appearance({"build": "m"})
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(5)
	var panel: CharacterPanel = main.hub.character
	var phone: Node = main.phone
	var me: Actor = main.base.player
	phone.open("mirror")
	await t.frames(3)
	var plain: String = Profile.appearance["body"]
	phone.mirror_try_ons()
	panel.choose("body", "Swat")
	await t.frames(2)
	t.check(me.get_meta("appearance")["body"] == "Swat" and Profile.appearance["body"] == plain,
			"what you try on is on your body and not in your save")
	Look.set_appearance(me, Profile.appearance)
	await t.frames(3)
	t.check(me.get_meta("appearance")["body"] == "Swat", "the server's word on your look does not take it off")
	var skin := me.get_node_or_null("Skin")
	await t.frames(5)
	t.check(me.get_node_or_null("Skin") == skin, "and the body is not dressed over and over")
	var strip: Node = phone._body.find_child("SavedLooks", true, false)
	t.check(strip != null and strip.get_child_count() == Human.SAVED_MAX
			and strip.get_children().all(func(card: Control) -> bool: return not card.adds), "nothing can be saved while trying something on")
	phone.close()
	await t.frames(2)
	t.check(me.get_meta("appearance")["body"] == plain and not panel.trying() and not panel.try_ons,
			"putting the phone away takes it off")
	phone.open("mirror")
	await t.frames(3)
	strip = phone._body.find_child("SavedLooks", true, false)
	t.check(strip.get_child(0).adds, "the first place offers to keep the look worn")
	strip.get_child(0).tapped.emit()
	await t.frames(2)
	t.check(Profile.saved_looks.size() == 1 and panel.saved_at() == 0, "a tap keeps it in the save")
	var worn := Profile.appearance.duplicate()
	panel.choose("skin", 5)
	await t.frames(2)
	phone._body.find_child("SavedLooks", true, false).get_child(0).tapped.emit()
	await t.frames(2)
	t.check(Profile.appearance == worn and me.get_meta("appearance") == worn, "a tap on it puts it back on")
	phone.mirror_remove()
	t.check(Profile.saved_looks.size() == 1, "removing it asks once more")
	phone.mirror_remove()
	await t.frames(2)
	t.check(Profile.saved_looks.is_empty(), "and then it is gone")
	var locks: Array = phone._body.find_children("Lock", "Button", true, false)
	t.check(locks.size() >= 1, "rows have padlocks")
	if not locks.is_empty():
		locks[0].pressed.emit()
		t.check(panel.locked == [panel.pick_keys()[0]], "a padlock locks its row")
	phone.close()
	main.queue_free()
	await t.frames(3)
	Profile.load_dict(was)
