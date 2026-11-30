extends RefCounted
## Settings › Input's key list and the News app's roadmap (Caleb: "refine
## and organize our keybinds menu so its easy to read and adjust", and News
## "kinda serves as like a roadmap"). The test runner finds this file by
## itself and calls `run(t)`.

const PhoneScript := preload("res://core/phone/phone.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
const InputSetup := preload("res://core/input_setup.gd")
const SocialService := preload("res://core/social/social_service.gd")


static func run(t: Node) -> void:
	GameSettings.persist = false
	GameSettings.reset_bindings()
	_groups(t)
	var phone: CanvasLayer = PhoneScript.new()
	t.add_child(phone)
	await t.frames(1)
	await _key_list(t, phone)
	await _news(t, phone)
	GameSettings.reset_bindings()
	phone.queue_free()
	await t.frames(1)


## Every action sits in exactly one group, once.
static func _groups(t: Node) -> void:
	var seen := {}
	var twice: Array[String] = []
	for group: Array in PhoneScript.KEY_GROUPS:
		for row: Array in group[1]:
			if seen.has(row[0]):
				twice.append(row[0])
			seen[row[0]] = true
	var missing: Array[String] = []
	for action: String in InputSetup.actions():
		if not seen.has(action):
			missing.append(action)
	var unknown: Array[String] = []
	for action: String in seen:
		if action not in InputSetup.actions():
			unknown.append(action)
	t.check(missing.is_empty() and twice.is_empty() and unknown.is_empty(),
			"every key is in the list once, in a group (missing %s, twice %s, unknown %s)" % [missing, twice, unknown])


static func _key_list(t: Node, phone: CanvasLayer) -> void:
	phone.open()
	phone.open_settings_tab("input")
	await _drawn(t)
	var caps := 0
	for action: String in InputSetup.actions():
		caps += phone._body.find_children("Key_" + action, "Button", true, false).size()
	t.check(caps == InputSetup.actions().size(), "each key has one cap to click (%d for %d)" % [caps, InputSetup.actions().size()])
	var cap := phone._body.find_child("Key_crouch", true, false) as Button
	var row := cap.get_parent() if cap != null else null
	t.check(row is HBoxContainer and (row.get_child(0) as Label).text == "Crouch or slide",
			"a key sits on the same line as its name")
	var reset := phone._body.find_child("Reset_crouch", true, false) as Button
	t.check(reset != null and reset.disabled and reset.modulate.a == 0.0
			and phone._body.find_child("ResetAllKeys", true, false) == null,
			"nothing to put back while every key is as it came")
	var guide := phone._body.find_child("Guide_MELEE", true, false) as Button
	var before: int = phone._body.get_child_count()
	t.check(guide != null, "the how-to-play list sits under the keys, a section to a line")
	# Rebind crouch onto V, the kick's key: the two swap and it says so.
	phone._start_rebind("crouch")
	var press := InputEventKey.new()
	press.physical_keycode = KEY_V
	press.pressed = true
	phone._capture_rebind(press)
	await _drawn(t)
	t.check(PhoneScript.key_name("crouch") == "V" and PhoneScript.key_name("kick") == "C",
			"a key already used swaps over")
	var note := phone._body.find_child("SwapNote", true, false) as Label
	t.check(note != null and note.text.contains("Crouch or slide is now on V") and note.text.contains("Kick moved to C"),
			"the swap is said at the top: %s" % (note.text if note != null else "none"))
	reset = phone._body.find_child("Reset_crouch", true, false) as Button
	t.check(reset != null and not reset.disabled and reset.modulate.a > 0.9
			and phone._body.find_child("ResetAllKeys", true, false) != null,
			"a changed key has its own reset, and every key can go back at once")
	reset.pressed.emit()
	await _drawn(t)
	t.check(PhoneScript.key_name("crouch") == "C" and PhoneScript.key_name("kick") == "V"
			and not GameSettings.bindings_changed(), "its reset puts it back, and the other key with it")
	# The guide opens a section at a time.
	guide = phone._body.find_child("Guide_MELEE", true, false) as Button
	guide.pressed.emit()
	await _drawn(t)
	t.check(phone._body.get_child_count() > before and phone.guide_open.has("MELEE"),
			"tapping a section of the guide opens it")


static func _news(t: Node, phone: CanvasLayer) -> void:
	phone.open_app("news")
	await _drawn(t)
	t.check(phone._tabs.visible and phone._tabs.find_child("NewsTab_roadmap", true, false) != null,
			"News has an Updates tab and a Roadmap tab")
	var updates := _texts(phone)
	t.check(updates.contains(str(SocialService.GAME_NEWS[0].title)), "it opens on the updates")
	phone.open_news_tab("roadmap")
	await _drawn(t)
	var road := _texts(phone)
	var all_there := true
	for stage: Dictionary in SocialService.GAME_ROADMAP:
		all_there = all_there and road.contains(str(stage.stage))
		for item: Dictionary in stage.items:
			all_there = all_there and road.contains(str(item.title))
	t.check(all_there and not road.contains(str(SocialService.GAME_NEWS[0].title)),
			"the roadmap shows each stage and what is in it")
	phone.close()


static func _texts(phone: CanvasLayer) -> String:
	var out := ""
	for label: Node in phone._body.find_children("*", "Label", true, false):
		out += (label as Label).text + "\\n"
	return out


static func _drawn(t: Node) -> void:
	for i in 3:
		await t.get_tree().process_frame
