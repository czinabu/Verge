extends RefCounted
## Official servers by default (DESIGN.md section 14, "Smooth for the
## player"): with one built into the game, the base's door and the phone's
## Servers app lead there with no address to type, and a server of your own
## is a choice. Also what a game does beside a playtest server on the same
## computer (`tools/host/host_playtest.bat`): it is not the game's own
## server, so its stash never becomes your solo one.
## Starts no server. `-- --groups official_door` runs just these.

const ServerTrust := preload("res://core/net/server_trust.gd")
const DevMode := preload("res://core/dev/dev_mode.gd")
## Official for this test: nothing listens there.
const HOST := "127.0.0.9"
const OWN_PORT := 25711


static func run(t: Node) -> void:
	print("Official door: the official server with no address to type")
	var dev_was := DevMode.enabled
	DevMode.enabled = false
	Profile.reset()
	Profile.home_server = ""
	_where_the_door_leads(t)
	await _in_the_game(t)
	ServerTrust.official_hosts = ServerTrust.OFFICIAL_HOSTS.duplicate()
	Profile.reset()
	Profile.home_server = ""
	DevMode.enabled = dev_was


static func _where_the_door_leads(t: Node) -> void:
	ServerTrust.official_hosts = [] as Array[String]
	t.check(Profile.door_server() == "", "with no official server the door starts one of your own")
	Profile.use_own_server()
	t.check(Profile.home_server == "", "and hosting then is not kept as a choice against one that comes later")
	ServerTrust.official_hosts = [HOST] as Array[String]
	t.check(Profile.door_server() == HOST, "with one, the door leads there by itself")
	Profile.home_server = "10.0.0.7:4000"
	t.check(Profile.door_server() == "10.0.0.7:4000", "a friend's server you joined still comes first")
	Profile.use_own_server()
	t.check(Profile.door_server() == "", "and so does a server of your own, once you ask for it")
	var saved: Dictionary = Profile.to_dict()
	Profile.home_server = ""
	Profile.load_dict(saved)
	t.check(Profile.door_server() == "", "a choice the save keeps")
	Profile.home_server = ""
	DevMode.enabled = true
	t.check(Profile.door_server() == "", "dev mode's door stays on a server of your own")
	DevMode.enabled = false


static func _in_the_game(t: Node) -> void:
	Profile.player_name = "Wren"
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(10)
	var phone: CanvasLayer = main.phone
	phone.open("servers")
	await t.frames(1)
	var join: Button = phone._body.find_child("JoinOfficial", true, false)
	t.check(join != null, "the Servers app offers the official server")
	t.check(_says(phone, "Your base's door leads to the official server."), "and says the door leads there")
	phone.forget_home_server()
	await t.frames(1)
	t.check(not _says(phone, "Your base's door leads to the official server."), "until you ask for your own")
	var typed: String = Profile.last_server
	phone.join_official()
	t.check(main.net != null and main._join_address == HOST and phone.link_where == "the official server",
			"its button heads there, called by its name and not its address (%s)" % phone.link_where)
	t.check(Profile.last_server == typed, "and leaves the friend's address you typed alone")
	main._leave_from_phone()
	await t.frames(5)

	Profile.home_server = ""
	t.check(main.base != null and main.net == null, "home again")
	if main.base != null:
		main.base.leave_requested.emit()
		t.check(main.net != null and main._join_address == HOST and main._server_pid <= 0,
				"the base's door leads to the official server")
		main._leave_from_phone()
		await t.frames(5)

	# A playtest server on this computer, beside the server the game started
	# ahead for itself (`_warm_server`). No real program: only its numbers.
	var stash: Array = Profile.stash.duplicate()
	var theirs := {"ok": true, "stash": ["blade_arc"], "scrip": 7}
	main._server_pid = OS.get_process_id()
	main._server_port = OWN_PORT
	main._hosted_save = Profile.save_path
	main._join_address = "127.0.0.1"
	main._join_port = NetSession.DEFAULT_PORT
	main._keep_profile_in_step(theirs)
	t.check(Profile.stash == stash and Profile.scrip != 7,
			"a playtest server on your own computer never writes its stash over your solo one")
	main._join_port = OWN_PORT + 1
	main._keep_profile_in_step(theirs)
	t.check(Profile.scrip == 7, "the server the game started for you still does, in every world of it")
	main._server_pid = -1
	main._server_port = -1
	main.queue_free()
	await t.frames(5)


static func _says(phone: CanvasLayer, text: String) -> bool:
	return phone._body.find_children("*", "Label", true, false).any(
			func(label: Label) -> bool: return label.text == text)
