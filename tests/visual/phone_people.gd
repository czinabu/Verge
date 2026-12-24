extends RefCounted
## `--phone-people-only`, a mode `visual_check.gd` finds by itself: the
## phone's home screen, Contacts, Messages, Invites and News with a made-up
## server full of people, no world needed.
##
##   visual_check.tscn -- <dir> --phone-people-only [--tag before]
##
## saves `<dir>/<tag>_<page>.png`, each the phone's own screen.

const GameSettings := preload("res://core/settings/game_settings.gd")
const SocialService := preload("res://core/social/social_service.gd")
const RangeShots := preload("res://tests/visual/range.gd")
const Human := preload("res://core/visual/human.gd")

## [id, name, online, where, world, friend, squad, saved, blocked, muted].
const PEOPLE := [
	["a", "Vex", true, "raid", "ashfront", true, true, true, false, false],
	["b", "Marrow", true, "raid", "frostline", true, false, true, false, false],
	["c", "Ilse Tarn", true, "hub", "", false, false, false, false, false],
	["d", "Quill", true, "base", "", false, false, false, false, true],
	["e", "Old Sable", false, "", "", true, false, true, false, false],
	["f", "Dregs", false, "", "", false, false, false, true, false],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	GameSettings.persist = false
	var tag := RangeShots._arg(args, "--tag", "after")
	var phone: CanvasLayer = load("res://core/phone/phone.gd").new()
	v.add_child(phone)
	await v._settle(3)
	phone.open()
	await _save(v, phone, out_dir, tag + "_home_solo")
	phone.open_app("servers")
	await _save(v, phone, out_dir, tag + "_servers")
	phone.net = server()
	if phone.has_method("remember_face"):
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for person: Array in PEOPLE:
			# One of them was never seen: initials.
			if person[0] != "d":
				var look: Dictionary = Human.random(rng)
				look.erase("drawn")
				phone.call("remember_face", person[0], look)
	phone.go_home()
	# The first face loads the bodies' files.
	await v._settle(150)
	await _save(v, phone, out_dir, tag + "_home")
	phone.open_app("contacts")
	await _save(v, phone, out_dir, tag + "_contacts")
	phone._scroll.scroll_vertical = 100000
	await _save(v, phone, out_dir, tag + "_contacts_end")
	if phone.has_method("open_person"):
		phone._scroll.scroll_vertical = 0
		phone.call("open_person", "b")
		await _save(v, phone, out_dir, tag + "_contacts_open")
	phone.open_contacts_tab("recent")
	await _save(v, phone, out_dir, tag + "_recent")
	phone.open_app("messages")
	await _save(v, phone, out_dir, tag + "_messages")
	phone.open_chat("b")
	await _save(v, phone, out_dir, tag + "_chat")
	for app: String in ["invites", "news"]:
		phone.open_app(app)
		await _save(v, phone, out_dir, "%s_%s" % [tag, app])
	var net: NetSession = phone.net
	phone.net = null
	net.free()
	phone.queue_free()


static func _save(v: Node, phone: CanvasLayer, out_dir: String, name: String) -> void:
	await v._settle(40)
	await RenderingServer.frame_post_draw
	phone._screen.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


static func server() -> NetSession:
	var net := NetSession.new()
	var now := Time.get_unix_time_from_system()
	net.account = {"name": "Tester"}
	var contacts: Array = []
	for p: Array in PEOPLE:
		contacts.append({"id": p[0], "name": p[1], "online": p[2], "where": p[3], "world": p[4], "friend": p[5],
				"squad": p[6], "saved": p[7], "blocked": p[8], "muted": p[9]})
	net.social_state = {"account_id": "me", "contacts": contacts, "muted": ["d"], "news": SocialService.GAME_NEWS,
		"messages": [
			{"id": 1, "from": "a", "from_name": "Vex", "to": "me", "to_name": "Tester", "text": "Meet at the north depot?", "time": now - 900},
			{"id": 2, "from": "b", "from_name": "Marrow", "to": "me", "to_name": "Tester", "text": "Frostline is quiet tonight.", "time": now - 300},
			{"id": 3, "from": "me", "from_name": "Tester", "to": "b", "to_name": "Marrow", "text": "On my way.", "time": now - 240},
			{"id": 4, "from": "b", "from_name": "Marrow", "to": "me", "to_name": "Tester", "text": "Bring a warmer, the ridge is bad.", "time": now - 60}],
		"invites": [{"id": 7, "from": "b", "from_name": "Marrow", "kind": "world", "world_id": "frostline", "expires": now + 90},
			{"id": 8, "from": "c", "from_name": "Ilse Tarn", "kind": "squad", "expires": now + 60}],
		"squad": {"id": "s1", "members": [
			{"id": "me", "name": "Tester", "online": true, "where": "hub", "world": "", "leader": true},
			{"id": "a", "name": "Vex", "online": true, "where": "raid", "world": "ashfront", "leader": false}]},
		"heading_out": [{"world": "ashfront", "people": [{"id": "c", "name": "Ilse Tarn"}]}],
		"recent": [
			{"id": "c", "name": "Ilse Tarn", "how": ["fought", "helped"], "time": now, "online": true, "where": "hub",
				"world": "", "saved": false, "friend": false, "squad": false, "muted": false},
			{"id": "f2", "name": "Brack", "how": ["killed_by"], "time": now, "online": false, "where": "",
				"world": "", "saved": false, "friend": false, "squad": false, "muted": false}]}
	return net
