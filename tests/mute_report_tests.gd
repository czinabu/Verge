extends RefCounted
## Checks for muting and reporting players (docs/solo-and-community.md 2.8):
## a muted player's messages and squad lines stop showing and raise no
## notice, the mute is saved, and a report is kept by the server with the
## last few lines the reported player sent the reporter. Also the phone's
## Mute and Report buttons on a contact's card.

const SocialService := preload("res://core/social/social_service.gd")
const PhoneScript := preload("res://core/phone/phone.gd")


static func run(t: Node) -> void:
	_mute(t)
	_mute_squad(t)
	_report(t)
	_saved(t)
	await _phone(t)


static func _service() -> SocialService:
	var social := SocialService.new()
	social.persist = false
	for id in ["ana", "ben", "cy"]:
		social.player_online(id, id.capitalize(), "hub", "plaza")
	return social


static func _mute(t: Node) -> void:
	print("Mute: direct messages")
	var social := _service()
	social.send_message("ana", "ben", "before", 100.0)
	var muted := social.run("contact", "ben", ["mute", "ana"])
	t.check(muted.ok and social.has_muted("ben", "ana") and not social.has_blocked("ben", "ana"),
			"a player can be muted without being blocked")
	var view := social.snapshot("ben")
	t.check(view.messages.is_empty() and "ana" in view.muted, "a muted player's earlier lines are hidden too")
	t.check(view.contacts.any(func(c: Dictionary) -> bool: return c.id == "ana" and c.muted and not c.blocked),
			"the phone lists them as muted")
	var said := social.run("message", "ana", ["ben", "still there?"])
	t.check(said.ok, "the muted player is not told: their message goes through for them")
	t.check(not said.notices.has("ben") and "ben" not in said.tell, "but it raises no notice for whoever muted them")
	t.check(social.snapshot("ben").messages.is_empty(), "and never shows on their phone")
	t.check(social.snapshot("ana").messages.size() == 2, "the sender still sees what they sent")
	t.check(social.run("invite", "ana", ["ben", "squad", "plaza"]).ok, "a mute is not a block: invites still reach you")
	t.check(not social.mute("ben", "ben").ok, "you cannot mute yourself")
	social.run("contact", "ben", ["unmute", "ana"])
	t.check(not social.has_muted("ben", "ana") and social.snapshot("ben").messages.size() == 1,
			"unmuting shows their lines again, but not the ones sent while muted")
	var again := social.run("message", "ana", ["ben", "hi"])
	t.check(again.notices.has("ben") and social.snapshot("ben").messages.size() == 2, "and new ones come through")


static func _mute_squad(t: Node) -> void:
	print("Mute: squad lines")
	var social := _service()
	for id in ["ben", "cy"]:
		var asked := social.run("invite", "ana", [id, "squad", "plaza"])
		social.run("answer", id, [int(asked.invite.id), true])
	social.mute("ben", "cy")
	var said := social.run("message", "cy", [SocialService.SQUAD_CHAT, "go left"])
	t.check(said.ok and said.notices.has("ana") and not said.notices.has("ben"),
			"a squad line from someone you muted raises no notice for you")
	var ben_lines: Array = social.snapshot("ben").messages
	var ana_lines: Array = social.snapshot("ana").messages
	t.check(ben_lines.is_empty() and ana_lines.size() == 1, "and shows to the rest of the squad only")


static func _report(t: Node) -> void:
	print("Report: kept with their last lines")
	var social := _service()
	for i in 7:
		social.send_message("ana", "ben", "line %d" % i, 100.0 + i * 5.0)
	social.send_message("cy", "ben", "not ana", 200.0)
	t.check(not social.report("ben", "ana", "made_up", 300.0).ok, "a report needs a known reason")
	t.check(not social.report("ben", "ben", "abuse", 300.0).ok, "you cannot report yourself")
	t.check(not social.report("ben", "nobody", "abuse", 300.0).ok, "only someone met on this server")
	var made := social.run("report", "ben", ["ana", "abuse"])
	t.check(made.ok and made.notices.has("ben") and social.reports.size() == 1, "a report is kept by the server")
	social = _service()
	for i in 7:
		social.send_message("ana", "ben", "line %d" % i, 100.0 + i * 5.0)
	social.send_message("cy", "ben", "not ana", 200.0)
	social.report("ben", "ana", "abuse", 300.0)
	var kept: Dictionary = social.reports[0]
	t.check(kept.reporter == "ben" and kept.reported == "ana" and kept.reported_name == "Ana" and kept.reason == "abuse",
			"it says who reported whom, and why")
	var lines: Array = kept.lines
	t.check(lines.size() == SocialService.REPORT_LINES and lines[0].text == "line 2" and lines[-1].text == "line 6",
			"it carries the reported player's last few lines, oldest first")
	t.check(not lines.any(func(l: Dictionary) -> bool: return l.text == "not ana"), "and only theirs")
	t.check(not social.report("ben", "ana", "cheating", 310.0).ok and social.report("ben", "ana", "cheating",
			310.0 + SocialService.REPORT_AGAIN).ok, "the same player is reported again only after a while")
	social.mute("ben", "ana")
	social.send_message("ana", "ben", "muted line", 2000.0)
	var after := social.report("ben", "ana", "harassment", 2000.0 + SocialService.REPORT_AGAIN * 2.0)
	t.check(after.ok and after.report.lines[-1].text == "muted line", "lines sent while muted still go in a report")
	var burst := _service()
	var ok := 0
	for i in SocialService.REPORT_LIMIT + 2:
		var id := "p%d" % i
		burst.player_online(id, id, "hub", "plaza")
		if burst.report("ben", id, "other", 50.0 + i).ok:
			ok += 1
	t.check(ok == SocialService.REPORT_LIMIT, "at most REPORT_LIMIT reports an hour")
	t.check(burst.report("ben", "p6", "other", 50.0 + SocialService.REPORT_WINDOW + 10.0).ok, "and more after the hour")


static func _saved(t: Node) -> void:
	print("Mute and report: saved")
	var dir := "user://test_mute_report"
	var saving := SocialService.new()
	saving.save_dir = dir.path_join("social")
	saving.player_online("ana", "Ana", "hub", "plaza")
	saving.player_online("ben", "Ben", "hub", "plaza")
	saving.mute("ben", "ana")
	saving.send_message("ana", "ben", "hey", 100.0)
	var made := saving.report("ben", "ana", "name", 200.0)
	var reloaded := SocialService.new()
	reloaded.save_dir = dir.path_join("social")
	t.check(reloaded.has_muted("ben", "ana") and reloaded.snapshot("ben").messages.is_empty(), "a mute is saved")
	var path := dir.path_join("reports").path_join("%s.json" % made.report.id)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	t.check(typeof(data) == TYPE_DICTIONARY and data.reported == "ana" and (data.lines as Array).size() == 1,
			"a report is written to the reports folder beside the social records")
	_remove(dir)


static func _remove(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove(path.path_join(sub))
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(path)


static func _phone(t: Node) -> void:
	print("Mute and report: the phone")
	var phone = PhoneScript.new()
	var net := NetSession.new()
	phone.net = net
	t.add_child(net)
	t.add_child(phone)
	net.social_state = {"account_id": "ben", "messages": [], "invites": [], "squad": {}, "muted": ["ana"],
		"contacts": [{"id": "ana", "name": "Ana", "online": true, "where": "hub", "world": "", "friend": false,
			"squad": false, "saved": false, "blocked": false, "muted": true}]}
	t.check(net.has_muted("ana") and not net.has_muted("cy"), "a client can ask whether it muted someone")
	phone.open("contacts")
	phone.open_person("ana")
	await t.frames(1)
	var texts := _buttons(phone)
	t.check("Unmute" in texts and "Report" in texts and "Block" in texts, "a contact's open row has Mute and Report beside Block")
	phone.start_report("ana")
	texts = _buttons(phone)
	t.check(phone.reporting == "ana" and SocialService.REPORT_REASONS.values().all(func(r: String) -> bool: return r in texts),
			"Report shows the reasons on the card")
	phone.report_player("ana", "abuse")
	t.check(phone.reporting == "" and not "Cancel" in _buttons(phone), "picking one closes them again")
	phone.close()
	phone.free()
	net.free()


static func _buttons(phone: Node) -> Array[String]:
	var out: Array[String] = []
	var stack: Array[Node] = [phone]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Button:
			out.append((node as Button).text)
		stack.append_array(node.get_children())
	return out
