extends RefCounted
## The phone's people (docs/systems/ui-phone-watch.md): a row a person with a
## portrait and one button, the rest behind a tap; the faces it remembers;
## and a home screen that puts what is waiting first. The test runner finds
## this file by itself and calls `run(t)`.

const PhoneScript := preload("res://core/phone/phone.gd")
const Human := preload("res://core/visual/human.gd")
const Samples := preload("res://tests/visual/phone_people.gd")
const FACES := "user://test_phone_faces.json"


static func run(t: Node) -> void:
	var phone: CanvasLayer = PhoneScript.new()
	t.add_child(phone)
	var net := Samples.server()
	phone.net = net
	await _home(t, phone, net)
	await _rows(t, phone, net)
	await _chats(t, phone, net)
	_faces(t, phone, net)
	phone.close()
	phone.net = null
	net.free()
	phone.queue_free()
	await t.frames(1)


static func _home(t: Node, phone: CanvasLayer, net: NetSession) -> void:
	print("Phone people: the home screen")
	phone.open()
	var link: Control = phone._readouts["link"]
	var top: Control = phone._readouts["news"]
	t.check(link.value.text == "4 players here" and link.people.get_child_count() == 2,
			"home says how many are here and shows the faces of friends and squad")
	t.check(top.heading.text == "INVITE" and top.value.text == "Marrow", "an invite comes before a message")
	var invites: Array = net.social_state.invites
	net.social_state.invites = []
	phone.refresh()
	t.check(top.heading.text == "MESSAGE" and top.value.text == "Marrow", "then the newest unread message")
	top.tapped.emit()
	await t.frames(1)
	t.check(phone.app == "messages" and phone.chat_with == "b", "and a tap opens that chat")
	phone.open_chat("a")
	phone.go_home()
	t.check(top.heading.text == "NEWS", "then the news")
	net.social_state.invites = invites
	link.people.get_child(0).gui_input.emit(_click())
	await t.frames(2)
	t.check(phone.app == "contacts" and phone.person_open == "a", "a face on the home screen opens that person")


static func _rows(t: Node, phone: CanvasLayer, net: NetSession) -> void:
	print("Phone people: contacts")
	phone.open_app("contacts")
	await t.frames(1)
	var many: Array[String] = []
	for row: Node in phone._body.find_children("Person_*", "", false, false):
		if _buttons(row).size() != 1 or row.find_children("Portrait", "", true, false).size() != 1:
			many.append(str(row.name))
	t.check(many.is_empty() and phone._body.find_children("Person_*", "", false, false).size() == Samples.PEOPLE.size(),
			"everyone is one row with a portrait and one button (%s)" % ", ".join(many))
	t.check(_buttons(_row(phone, "b")) == ["Join"] and _buttons(_row(phone, "c")) == ["Message"]
			and _buttons(_row(phone, "f")) == ["Unblock"],
			"the button is Join for a friend out in a world, Message for others, Unblock for someone blocked")
	phone.open_person("b")
	await t.frames(1)
	var open := _buttons(_row(phone, "b"))
	t.check(["Message", "Invite to squad", "Invite to raid", "Remove contact", "Mute", "Block", "Report"].all(
			func(act: String) -> bool: return act in open), "a tap opens the row on everything else")
	t.check(_buttons(_row(phone, "c")).size() == 1, "and only that row")
	phone.start_report("c")
	t.check(phone.person_open == "c" and "Cancel" in _buttons(_row(phone, "c")), "a report opens its person's row")
	phone.open_person("c")
	await t.frames(1)
	t.check(phone.person_open == "" and phone.reporting == "" and _buttons(_row(phone, "c")).size() == 1,
			"another tap shuts it")
	var world := str(net.social_state.contacts[1].world)
	var asked: Array[String] = []
	phone.join_world_requested.connect(func(id: String) -> void: asked.append(id))
	(_row(phone, "b").find_children("*", "Button", true, false)[0] as Button).pressed.emit()
	t.check(asked == [world], "Join goes to their world")


static func _chats(t: Node, phone: CanvasLayer, _net: NetSession) -> void:
	print("Phone people: messages")
	phone.open()
	phone.open_app("messages")
	await t.frames(1)
	var row := phone._body.find_child("Chat_b", false, false) as Control
	t.check(row != null and phone._body.find_child("Chat_squad", false, false) != null, "each chat is a row, the squad's too")
	row.tapped.emit()
	for i in 4:
		await t.get_tree().process_frame
	var bar: VScrollBar = phone._scroll.get_v_scroll_bar()
	t.check(phone.chat_with == "b" and phone._scroll.scroll_vertical >= int(bar.max_value - bar.page) - 1,
			"a chat opens at its newest line")
	phone.open_app("news")
	phone.news_open = ""
	phone.refresh()
	var shut: int = phone._body.find_children("*", "Label", true, false).size()
	phone._body.get_child(1).tapped.emit()
	await t.frames(1)
	t.check(phone._body.find_children("*", "Label", true, false).size() == shut + 1, "a headline opens its story")


static func _faces(t: Node, phone: CanvasLayer, net: NetSession) -> void:
	print("Phone people: faces")
	var look: Dictionary = Human.sanitize({"style": "mohawk"})
	var raid := Raid.new()
	var state := Raid.PlayerState.new()
	state.actor = Actor.new()
	state.actor.set_meta("account", "c")
	state.actor.set_meta("appearance", look)
	raid.players.append(state)
	net.raid = raid
	phone._on_social_changed({})
	t.check(phone.faces.of("c") == look, "the phone remembers the face of a player in this world")
	net.raid = null
	state.actor.free()
	raid.free()
	t.check(FacePictures.id_of(look) == FacePictures.id_of(look.merged({"paints": {"plate_light": "sand"}}))
			and FacePictures.id_of(look) != FacePictures.id_of(Human.sanitize({"style": "bob"})),
			"one portrait a look, whatever its armor paint")
	t.check(FacePictures.initials_of("Ilse Tarn") == "IT" and FacePictures.initials_of("Vex") == "V",
			"someone never seen has their initials")
	var kept := PhoneScript.Faces.new()
	kept.path = FACES
	kept.remember("c", look)
	kept.remember("x", "not a look")
	kept.save()
	var again := PhoneScript.Faces.new()
	again.path = FACES
	t.check(again.of("c") == look and again.of("x").is_empty(), "faces are kept for the next time the game runs")
	for i in PhoneScript.Faces.KEPT:
		again.remember("n%d" % i, look)
	t.check(again.of("c").is_empty() and not again.of("n0").is_empty(), "past its limit the oldest goes")
	DirAccess.remove_absolute(FACES)


static func _click() -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	return click


static func _row(phone: CanvasLayer, id: String) -> Node:
	return phone._body.find_child("Person_" + id, false, false)


static func _buttons(row: Node) -> Array[String]:
	var out: Array[String] = []
	for node in row.find_children("*", "Button", true, false):
		out.append((node as Button).text)
	return out
