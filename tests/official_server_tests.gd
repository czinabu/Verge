extends RefCounted
## Checks for what an official server needs beyond the account service
## itself (docs/launch-checklist.md, "An official server"):
##
## - One sign-in an account across worlds: a sign-in on one world's program
##   lets go of the same account's connection on another, unless it is the
##   same game travelling (`AccountService._one_sign_in`,
##   `NetSession._on_signed_in_elsewhere`).
## - A crashed world's unsent results are kept: an `AccountLink` writes its
##   sure requests to a file and the next start of that server sends them
##   first, before the lives that were being played are handed back.
## - Backups are copied to a second folder (`StashService.backup_copy_to`).
## - An official host's certificate is built into the game
##   (`ServerTrust.official_certs`): checked from the first join, never
##   remembered, and another server at that address is refused.
##
## First in this process, then with the service and two game servers as
## programs of their own. Starts servers, so it runs in the online tier.
## `-- --groups official_server` runs just these.

const AccountService := preload("res://core/account/account_service.gd")
const AccountLink := preload("res://core/account/account_link.gd")
const Accounts := preload("res://core/account/stash_service.gd")
const SafeFile := preload("res://core/account/safe_file.gd")
const ServerTrust := preload("res://core/net/server_trust.gd")

const PORT := 25480          # the in-process service
const SERVICE_PORT := 25481  # the service as its own program
const GAME_PORT := 25483     # two game servers, here and 2 above
const KEY := "0123456789abcdef0123456789abcdef"


static func run(t: Node) -> void:
	print("An official server: one sign-in an account, results kept across a crash, backups copied away")
	_backup_copies(t)
	await _one_sign_in(t)
	await _kept_results(t)
	await _for_real(t)


static func _dir(tag: String) -> String:
	return "user://test_official_%s_%d" % [tag, Time.get_ticks_usec()]


## Waits on `condition` in real time: sockets need the clock, not frames.
static func _until(t: Node, condition: Callable, seconds := 5.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		OS.delay_msec(2)
		await t.frames(1)
	return condition.call()


static func _service(t: Node, dir: String) -> AccountService:
	var service := AccountService.new()
	service.stash.save_dir = dir
	service.stash.backup_every = 0.0
	service.key = KEY
	t.add_child(service)
	var err := service.start(PORT)
	t.check(err == OK, "the account service starts (%s)" % error_string(err))
	return service


static func _link(t: Node, server_id: String, save_dir := "") -> AccountLink:
	var link := AccountLink.new()
	link.url = "ws://127.0.0.1:%d" % PORT
	link.key = KEY
	link.server_id = server_id
	link.persist = save_dir != ""
	if save_dir != "":
		link.save_dir = save_dir
	link.retry_every = 0.2
	t.add_child(link)
	return link


static func _stop(t: Node, service: AccountService) -> void:
	service.stop()
	service.queue_free()
	await t.frames(2)


## Every backup also lands in a second folder, which keeps its own count.
static func _backup_copies(t: Node) -> void:
	var dir := _dir("backup")
	var away := dir + "_away"
	var stash := Accounts.new()
	stash.save_dir = dir
	stash.backup_copy_to = away
	stash.backup_copies_kept = 2
	stash.backup_every = 0.001
	var ada: String = stash.sign_in("Ada Vane", Accounts.new_secret()).account_id
	var made: Array[String] = []
	for i in 3:
		stash._last_backup = -1.0
		made.append(stash.backup_if_due())
	var copies := SafeFile.backups_in(away)
	t.check(made.all(func(folder: String) -> bool: return folder != "") and copies.size() == 2
			and copies[1] == made[2].get_file(),
			"each backup is copied to the second folder, which keeps its newest two (%s)" % ", ".join(copies))
	var copy := away.path_join(copies[1] if copies.size() == 2 else "")
	var files := DirAccess.get_files_at(copy) if DirAccess.dir_exists_absolute(copy) else PackedStringArray()
	var again := Accounts.new()
	again.save_dir = copy
	again.backup_every = 0.0
	t.check(not files.is_empty() and again.load_account(ada) != null and again.name_of(ada) == "Ada Vane"
			and "service_key" not in files and not DirAccess.dir_exists_absolute(copy.path_join("server_identity")),
			"the copy holds the accounts whole, and no key or certificate")
	again.close()
	stash.backup_copy_to = dir.path_join("accounts.sqlite").path_join("not-a-folder")
	stash._last_backup = -1.0
	t.check(stash.backup_if_due() != "", "a second folder that cannot be written does not stop the backup itself")
	stash.close()
	for folder: String in [dir, away, dir + "_backups"]:
		t._wipe_dir(folder)


## A sign-in on one server tells every other server that has the account.
static func _one_sign_in(t: Node) -> void:
	var dir := _dir("signin")
	var service := _service(t, dir)
	var a := _link(t, "world-a")
	var b := _link(t, "world-b")
	await _until(t, func() -> bool: return a.is_up() and b.is_up())
	var told_a: Array[String] = []
	var told_b: Array[String] = []
	a.signed_in_elsewhere.connect(func(id: String) -> void: told_a.append(id))
	b.signed_in_elsewhere.connect(func(id: String) -> void: told_b.append(id))

	var secret := Accounts.new_secret()
	var signed: Dictionary = await a.sign_in_with({"method": "secret", "name": "Ada Vane", "secret": secret})
	var ada: String = signed.get("account_id", "")
	var bo: String = (await b.sign_in_with({"method": "secret", "name": "Bodil", "secret": Accounts.new_secret()})).get("account_id", "")
	await t.frames(5)
	t.check(ada != "" and bo != "" and told_a.is_empty() and told_b.is_empty(),
			"a sign-in nobody else holds pushes nobody out")
	# The same game on its way to the next world is in both for a moment.
	var ahead: Dictionary = await b.sign_in_with({"method": "token", "token": signed.get("token", ""), "ahead": true})
	await _until(t, func() -> bool: return not told_a.is_empty(), 0.5)
	t.check(ahead.get("ok", false) and told_a.is_empty() and a.snapshot(ada).get("ok", false),
			"a game travelling ahead signs in to the next world without losing the one it is in")
	# Another game with the same account: the first is let go.
	b.release(ada)
	await _until(t, func() -> bool: return b.queued() == 0)
	await a.social("online", ada, ["Ada Vane", "lobby", "plaza"])
	var other: Dictionary = await b.sign_in_with({"method": "secret", "name": "Ada Vane", "secret": secret})
	await t.frames(10)
	t.check(other.get("ok", false) and told_a.is_empty(), "nobody is let go before the new seat is online on the phone")
	await b.social("online", ada, ["Ada Vane", "lobby", "ashfront"])
	await _until(t, func() -> bool: return not told_a.is_empty(), 2.0)
	t.check(service.social.is_online(ada), "so the player is never offline in between, and keeps their squad")
	t.check(told_a == [ada] and told_b.is_empty(),
			"a new sign-in on another world's program lets go of the account's connection here, and only that one")
	# The server that let them go no longer holds the account, so it is not told twice.
	a.release(ada)
	await _until(t, func() -> bool: return a.queued() == 0)
	told_a.clear()
	await b.sign_in_with({"method": "secret", "name": "Ada Vane", "secret": secret})
	await b.social("online", ada, ["Ada Vane", "lobby", "ashfront"])
	await t.frames(10)
	t.check(told_a.is_empty(), "a server that no longer has the player is not told again")

	a.queue_free()
	b.queue_free()
	await _stop(t, service)
	t._wipe_dir(dir)


## What a world could not send before it stopped is sent when it starts again.
static func _kept_results(t: Node) -> void:
	var dir := _dir("kept")
	var world_dir := dir + "_world"
	var service := _service(t, dir)
	var ashfront := Worlds.get_world("ashfront")
	var a := _link(t, "world-a", world_dir)
	await _until(t, a.is_up)
	var kept_file := a._kept_path()

	var ada: String = (await a.sign_in_with({"method": "secret", "name": "Ada Vane", "secret": Accounts.new_secret()})).get("account_id", "")
	var bo: String = (await a.sign_in_with({"method": "secret", "name": "Bodil", "secret": Accounts.new_secret()})).get("account_id", "")
	for id: String in [ada, bo]:
		await a.equip(id, "primary", "rifle_carbine")
		t.check((await a.deploy(id, ashfront)).get("ok", false), "%s deploys" % id)
	var banked: Dictionary = await a.bank(ada, ["alloy_ingot"])
	await _until(t, func() -> bool: return not SafeFile.exists(kept_file))
	t.check(banked.get("ok", false) and a.queued() == 0 and not SafeFile.exists(kept_file),
			"a result the service answered leaves nothing kept on disk")

	# The service goes away; Ada's life ends and Bodil hands in loot.
	await _stop(t, service)
	await _until(t, func() -> bool: return not a.is_up(), 3.0)
	var late: Dictionary = await a.settle(ada, {"outcome": "left", "brought_home": ["rifle_carbine", "circuit_board"]})
	await a.bank(bo, ["scrap_metal", "scrap_metal"])
	a.change_scrip(bo, 40)
	# The link writes them down on its next `_process`. Two physics ticks can
	# both come before one after a slow frame, so wait for the file itself.
	await _until(t, func() -> bool: return SafeFile.exists(kept_file))
	t.check(late.get("unanswered", false) and a.queued() == 3 and SafeFile.exists(kept_file),
			"with the service away, results are queued and written to the server's own folder")

	# The world's program stops there (a crash: nothing is sent, nothing said).
	a.set_process(false)
	a.free()
	t.check(SafeFile.exists(kept_file), "what it could not send outlives the program")

	# The service is back first, then the world starts again.
	service = _service(t, dir)
	var bo_scrip := service.stash.scrip_of(bo)
	t.check(service.stash.is_deployed(ada) and service.stash.is_deployed(bo), "the service still holds both lives")
	var again := _link(t, "world-a", world_dir)
	await _until(t, func() -> bool: return again.is_up() and again.queued() == 0)
	await t.frames(2)
	t.check(again.queued() == 0 and not service.stash.is_deployed(ada)
			and service.stash.count_of(ada, "circuit_board") == 1 and service.stash.count_of(ada, "alloy_ingot") == 1
			and int(service.stash.snapshot(ada).raids_extracted) == 1,
			"the life that ended before the crash is settled when the world starts again")
	t.check(service.stash.count_of(bo, "scrap_metal") == 2 and service.stash.scrip_of(bo) == bo_scrip + 40,
			"loot handed in and scrip paid before the crash arrive too")
	t.check(not service.stash.is_deployed(bo) and service.stash.count_of(bo, "rifle_carbine") == 1,
			"and only then is the life still being played handed back, gear and all")
	t.check(not SafeFile.exists(kept_file), "once answered, nothing is kept on disk")

	# Sent again by a third start (as if the answers had been lost): done once.
	var rows := [{"id": "world-a:old:7", "what": "change_scrip", "args": [bo, 5]}]
	again.set_process(false)
	again.free()
	for i in 2:
		SafeFile.write(kept_file, Marshalls.variant_to_base64(rows))
		var once := _link(t, "world-a", world_dir)
		await _until(t, func() -> bool: return once.is_up() and once.queued() == 0)
		once.set_process(false)
		once.free()
	t.check(service.stash.scrip_of(bo) == bo_scrip + 45, "a kept result sent by two starts is done once (%d)"
			% (service.stash.scrip_of(bo) - bo_scrip))

	# A file that cannot be read is left alone and the server starts as new.
	t.check((await _fresh_deploy(t, service, bo, ashfront, world_dir, kept_file)),
			"a kept file that cannot be read does not stop the server, which gets its lives handed back as before")

	await _stop(t, service)
	t._wipe_dir(dir)
	t._wipe_dir(world_dir)


static func _fresh_deploy(t: Node, service: AccountService, bo: String, world: WorldDef, world_dir: String,
		kept_file: String) -> bool:
	var link := _link(t, "world-a", world_dir)
	await _until(t, link.is_up)
	await link.sign_in_with({"method": "secret", "name": "Cato", "secret": Accounts.new_secret()})
	service.stash.touched.clear()
	var held: Dictionary = service.stash.deploy(bo, world, "world-a", "world-a:test:deploy")
	await t.frames(1)
	link.set_process(false)
	link.free()
	SafeFile.write(kept_file, "not a kept file")
	var next := _link(t, "world-a", world_dir)
	await _until(t, next.is_up)
	await t.frames(5)
	var ok: bool = held.get("ok", false) and next.is_up() and not service.stash.is_deployed(bo)
	ok = ok and not FileAccess.file_exists(kept_file) and FileAccess.file_exists(kept_file + ".unreadable")
	next.queue_free()
	DirAccess.remove_absolute(kept_file + ".unreadable")
	return ok


## An official host's certificate is built into the game: the game server
## on GAME_PORT is reached as "localhost" with its own certificate built in,
## then with another one.
static func _built_in_certificate(t: Node, server_dir: String) -> void:
	var was_path := ServerTrust.known_path
	ServerTrust.known_path = "user://test_official_known_%d.cfg" % Time.get_ticks_usec()
	var pem := FileAccess.get_file_as_string(server_dir.path_join("server_identity").path_join(ServerTrust.CERT_FILE))
	ServerTrust.official_hosts = ["localhost"]
	ServerTrust.official_certs = {"localhost": pem}
	t.check(pem != "" and ServerTrust.attempts_for("localhost") == ["official"] and ServerTrust.is_official("localhost")
			and ServerTrust.attempts_for("127.0.0.1") == ["first"],
			"an official host is only ever tried against its built-in certificate")
	var state := {"failed": ""}
	var game: NetSession = t._new_client("Gil")
	game.failed.connect(func(reason: String) -> void: state.failed = reason)
	game.join("localhost", GAME_PORT)
	await t._wait_until(func() -> bool: return state.failed != "" or not game.account.is_empty(), 600)
	t.check(not game.account.is_empty() and ServerTrust.known("localhost") == "",
			"a game joins an official server on the certificate built into it, and remembers nothing (%s)" % state.failed)
	await t._leave(game)
	# Someone else's server at that address shows another certificate.
	var other: X509Certificate = ServerTrust.identity("user://test_official_other_identity", false)[1]
	ServerTrust.official_certs = {"localhost": ServerTrust.pem_of(other)}
	state.failed = ""
	var fooled: NetSession = t._new_client("Gil")
	fooled.failed.connect(func(reason: String) -> void: state.failed = reason)
	fooled.join("localhost", GAME_PORT)
	await t._wait_until(func() -> bool: return state.failed != "" or not fooled.account.is_empty(), 900)
	t.check(fooled.account.is_empty() and state.failed != "" and fooled.identity_changed.is_empty(),
			"a server that shows any other certificate is refused outright, with no offer to trust it (%s)" % state.failed)
	await t._leave(fooled)
	ServerTrust.official_hosts = ServerTrust.OFFICIAL_HOSTS.duplicate()
	ServerTrust.official_certs = ServerTrust.OFFICIAL_CERTS.duplicate()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ServerTrust.known_path))
	ServerTrust.known_path = was_path


## The service and two worlds as programs of their own: a second game
## signing in to the same account pushes the first one out of the other
## world, and a game travelling ahead does not.
static func _for_real(t: Node) -> void:
	var dir := _dir("real")
	var godot := OS.get_executable_path()
	var project := ProjectSettings.globalize_path("res://")
	var pids: Array[int] = [OS.create_process(godot, PackedStringArray(["--headless", "--path", project, "--",
			"--account-service", "--port", str(SERVICE_PORT), "--accounts", dir]))]
	var key_file := dir.path_join(AccountService.KEY_FILE)
	await _until(t, func() -> bool: return FileAccess.file_exists(key_file), 30.0)
	for i in 2:
		pids.append(OS.create_process(godot, PackedStringArray(["--headless", "--path", project, "--",
				"--server", "--world", "ashfront", "--no-plaza", "--no-arena", "--no-zone-rules", "--bots", "0",
				"--port", str(GAME_PORT + i * 2), "--accounts", dir + "_server%d" % i,
				"--account-url", "ws://127.0.0.1:%d" % SERVICE_PORT, "--service-key", ProjectSettings.globalize_path(key_file),
				"--server-id", "official-world-%d" % i])))

	var first: NetSession = await t._sign_in("Fen", GAME_PORT)
	t.check(first != null, "a game signs in on the first world")
	if first == null:
		for pid in pids:
			OS.kill(pid)
		return
	await _built_in_certificate(t, dir + "_server0")
	var gone := {"first": false, "second": false}
	first.disconnected.connect(func() -> void: gone.first = true)

	# The same game travelling: signed in ahead on the second world as well.
	var ahead: NetSession = t._new_client("Fen")
	ahead.ticket = first.ticket
	ahead.ahead = true
	ahead.join("127.0.0.1", GAME_PORT + 2)
	await t._wait_until(func() -> bool: return not ahead.account.is_empty(), 600)
	await _until(t, func() -> bool: return gone.first, 1.5)
	t.check(not ahead.account.is_empty() and not gone.first and not first.replaced and first.is_live(),
			"a game that signs in ahead on the next world keeps its connection to the one it is in")
	await t._leave(ahead)

	# Another game signs in to the account on the second world.
	var second: NetSession = null
	for attempt in 3:
		second = t._new_client("Fen")
		second.join("127.0.0.1", GAME_PORT + 2)
		await t._wait_until(func() -> bool: return not second.account.is_empty(), 600)
		if not second.account.is_empty():
			break
		await t._leave(second)
	second.disconnected.connect(func() -> void: gone.second = true)
	await _until(t, func() -> bool: return gone.first, 5.0)
	t.check(not second.account.is_empty() and gone.first and first.replaced,
			"a second game signing in on another world's program pushes the first out, and tells it why")
	await _until(t, func() -> bool: return gone.second, 1.5)
	t.check(not gone.second and not second.replaced and second.is_live(), "the newer sign-in stays")

	await t._leave(first)
	await t._leave(second)
	for pid in pids:
		OS.kill(pid)
	await t.frames(30)
	for folder: String in [dir, dir + "_server0", dir + "_server1", dir + "_backups"]:
		t._wipe_dir(folder)
