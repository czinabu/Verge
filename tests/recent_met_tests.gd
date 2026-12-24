extends RefCounted
## Checks for the phone's Recent tab (docs/solo-and-community.md 2.4): the
## world's server sees players fight beside, help, squad with and kill each
## other (`Raid.players_met`), the social service keeps who you met in your
## last few lives, and the phone lists them with Add friend, Invite to
## squad, Block and Report.

const SocialService := preload("res://core/social/social_service.gd")
const PhoneScript := preload("res://core/phone/phone.gd")


static func run(t: Node) -> void:
	_service(t)
	_squad(t)
	_saved(t)
	await _raid(t)
	await _phone(t)


static func _online() -> SocialService:
	var social := SocialService.new()
	social.persist = false
	for id in ["ana", "ben", "cy"]:
		social.player_online(id, id.capitalize(), "raid", "range")
	return social


static func _ids(list: Array) -> Array:
	return list.map(func(e: Dictionary) -> String: return e.id)


static func _service(t: Node) -> void:
	print("Recent: who you met")
	var social := _online()
	social.run("life", "ana", [])
	var first := social.run("met", "ana", ["ben", "fought"])
	t.check(first.ok and "ana" in first.tell, "a meeting refreshes the phone of whoever met them")
	var again := social.run("met", "ana", ["ben", "fought"])
	t.check(again.ok and again.tell.is_empty(), "the same meeting twice in a life is no news")
	t.check(not social.met("ana", "ana", "fought") and not social.met("ana", "ben", "hugged"),
			"never yourself, and only a known way of meeting")
	social.run("met", "ana", ["cy", "killed_by"])
	social.run("met", "ana", ["ben", "helped"])
	var recent: Array = social.snapshot("ana").recent
	t.check(_ids(recent) == ["ben", "cy"], "newest first, one entry a person")
	t.check(recent[0].how == ["fought", "helped"] and recent[0].name == "Ben" and recent[0].online,
			"each with every way you met this life, their name and whether they are on")
	t.check(social.snapshot("ben").recent.is_empty(), "only the one who met them has them listed")
	for i in SocialService.RECENT_LIVES - 1:
		social.run("life", "ana", [])
	t.check(_ids(social.snapshot("ana").recent) == ["ben", "cy"], "they stay for your next few lives")
	social.run("met", "ana", ["cy", "fought"])
	social.run("life", "ana", [])
	recent = social.snapshot("ana").recent
	t.check(_ids(recent) == ["cy"] and recent[0].how == ["fought"],
			"then go, unless you met them again since (a new life starts a fresh list of ways)")
	social.block("ana", "cy")
	t.check(social.snapshot("ana").recent.is_empty(), "someone you blocked leaves the tab")
	for i in SocialService.RECENT_KEPT + 5:
		social.met("ben", "p%d" % i, "fought")
	t.check(social.snapshot("ben").recent.size() == SocialService.RECENT_KEPT, "the list is kept short")


static func _squad(t: Node) -> void:
	print("Recent: squadmates")
	var social := _online()
	for id in ["ben", "cy"]:
		var asked := social.run("invite", "ana", [id, "squad", "range"])
		social.run("answer", id, [int(asked.invite.id), true])
	t.check(_ids(social.snapshot("cy").recent).has("ana") and _ids(social.snapshot("cy").recent).has("ben"),
			"joining a squad puts everyone in it on your Recent tab")
	var ben: Array = social.snapshot("ana").recent.filter(func(e: Dictionary) -> bool: return e.id == "ben")
	t.check(not ben.is_empty() and "squad" in ben[0].how and ben[0].squad, "marked as squadmates")
	var added := social.run("contact", "ana", ["add", "ben"])
	social.run("contact", "ben", ["add", "ana"])
	ben = social.snapshot("ana").recent.filter(func(e: Dictionary) -> bool: return e.id == "ben")
	t.check(added.ok and ben[0].saved and ben[0].friend, "Add friend from there saves them, a friend once both have")


static func _saved(t: Node) -> void:
	print("Recent: kept with the account")
	var social := _online()
	social.run("life", "ana", [])
	social.met("ana", "ben", "killed_by", 500.0)
	var record := SocialService.Record.new()
	record.load_dict(JSON.parse_string(JSON.stringify(social._record("ana").to_dict())))
	t.check(record.lives == 1 and record.recent.size() == 1 and str(record.recent[0].id) == "ben",
			"the Recent list and the life count survive a save")
	var later := _online()
	later._records["ana"] = record
	social.player_offline("ben", "range")
	later.player_offline("ben", "range")
	var listed: Array = later.snapshot("ana").recent
	t.check(listed.size() == 1 and listed[0].name == "Ben" and not listed[0].online,
			"someone offline keeps the name they had")
	t.check(later.add_contact("ana", "ben").ok, "and can still be added as a friend")


static func _raid(t: Node) -> void:
	print("Recent: the world sees who met")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(Worlds.get_world("range"), 7)
	var heard: Array = []
	raid.players_met.connect(func(owner: String, other: String, how: String) -> void:
		heard.append([owner, other, how]))
	var ana := raid.add_player(["rifle_carbine"], {}, "Ana", "ana")
	var ben := raid.add_player(["rifle_carbine"], {}, "Ben", "ben")
	var cy := raid.add_player(["rifle_carbine"], {}, "Cy", "cy")
	await t.frames(2)
	for actor in [ana, ben, cy]:
		actor.protected_left = 0.0
	var at := ana.global_position
	ben.global_position = at + Vector3(5, 0, 0)
	cy.global_position = at + Vector3(500, 0, 0)
	for actor in [ana, ben, cy]:
		raid.state_for(actor).last_combat = raid.clock
	raid._met_wait = 0.0
	raid._tick_met(0.1)
	t.check(["ana", "ben", "fought"] in heard and ["ben", "ana", "fought"] in heard,
			"two players fighting close by fought beside each other")
	t.check(not heard.any(func(h: Array) -> bool: return "cy" in h), "one fighting far away did not")
	var count := heard.size()
	raid._met_wait = 0.0
	raid._tick_met(0.1)
	t.check(heard.size() == count, "each meeting is told once a life, not every few seconds")
	# One who hurt the other this life never fought beside them.
	cy.global_position = at + Vector3(0, 0, 5)
	raid.state_for(cy).last_combat = raid.clock
	Combat.deal(ana, DamageInfo.make(1.0, cy, "bullet"))
	raid._met_wait = 0.0
	raid._tick_met(0.1)
	t.check(["ben", "cy", "fought"] in heard and not ["ana", "cy", "fought"] in heard,
			"someone who shot you is not someone you fought beside")
	# Ben kills what was hurting Ana: Ana was helped. Then Cy kills Ana.
	raid.state_for(ana).last_hit_by = cy.get_instance_id()
	raid.state_for(ana).last_hit_at = raid.clock
	Combat.deal(cy, DamageInfo.make(9999.0, ben, "bullet"))
	t.check(cy.is_dead and ["ana", "ben", "helped"] in heard and ["cy", "ben", "killed_by"] in heard,
			"killing what hurt a player helped them, and whoever died was killed by the killer")
	raid.queue_free()
	await t.frames(1)


static func _phone(t: Node) -> void:
	print("Recent: the phone")
	var phone = PhoneScript.new()
	var net := NetSession.new()
	phone.net = net
	t.add_child(net)
	t.add_child(phone)
	net.social_state = {"account_id": "ana", "messages": [], "invites": [], "squad": {}, "muted": [],
		"contacts": [], "recent": [{"id": "ben", "name": "Ben", "how": ["fought", "helped"], "time": 0,
			"online": true, "where": "raid", "saved": false, "friend": false, "squad": false, "muted": false}]}
	phone.open("contacts")
	t.check(phone.contacts_tab == "people", "Contacts opens on everyone")
	phone.open_contacts_tab("recent")
	phone.open_person("ben")
	await t.frames(1)
	var texts := _buttons(phone)
	t.check("RECENT" in texts and "PEOPLE" in texts, "with a Recent tab beside People")
	t.check("Add friend" in texts and "Invite to squad" in texts and "Block" in texts and "Report" in texts,
			"a person met has Add friend, Invite to squad, Block and Report")
	t.check(_labels(phone).has("Fought beside you · Helped you"), "and says how you met")
	phone.start_report("ben")
	t.check(SocialService.REPORT_REASONS.values().all(func(r: String) -> bool: return r in _buttons(phone)),
			"Report shows the reasons on the card")
	phone.close()
	phone.free()
	net.free()


static func _buttons(phone: Node) -> Array[String]:
	var out: Array[String] = []
	for node in _all(phone):
		if node is Button:
			out.append((node as Button).text)
	return out


static func _labels(phone: Node) -> Array[String]:
	var out: Array[String] = []
	for node in _all(phone):
		if node is Label:
			out.append((node as Label).text)
	return out


static func _all(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		out.append(node)
		stack.append_array(node.get_children())
	return out
