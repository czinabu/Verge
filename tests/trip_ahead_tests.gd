extends RefCounted
## The trip out of the base to a server of your own connects while you are
## carried through the door (`Main._reach_out`), and that server is known by
## the certificate it keeps on this computer (`ServerTrust.meet_own`): the
## trip takes over the connection already made, hands your profile over
## once, and starts afresh if anything changed at home meanwhile. The server
## stays up while you are home (`Main._keeps_server`). Starts one, so it
## runs in the online tier. `-- --groups trip_ahead` runs just these.

const PORT := 25241
const ServerTrust := preload("res://core/net/server_trust.gd")
const DevMode := preload("res://core/dev/dev_mode.gd")


static func run(t: Node) -> void:
	print("Trip ahead: connecting on the way out of the door")
	_own_certificate(t)
	Profile.reset()
	Profile.home_server = ""
	Profile.player_name = "Rook"
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.host_port = PORT
	main.host_args = PackedStringArray(["--accounts", t.NET_ACCOUNTS, "--bots", "0"])
	t.add_child(main)
	await t.frames(20)
	main._reach_out()
	t.check(main._ahead == null and main._server_pid <= 0, "with no server of your own up yet there is nothing to reach")
	main.warm_headless = true
	await t._wait_until(func() -> bool: return main._server_pid > 0 and not main.port_free(main._server_port), 3600)
	var pid: int = main._server_pid
	t.check(pid > 0 and main.net == null and main.base != null, "one starts by itself while you are home")

	main._reach_out()
	var ahead: NetSession = main._ahead
	t.check(ahead != null and main.net == null and main.base != null, "the door reaches your own server while you are still in the base")
	if ahead == null:
		main.queue_free()
		return
	await t._wait_until(func() -> bool: return not ahead.account.is_empty(), 1800)
	t.check(not ahead.account.is_empty() and ahead._join_mode == "met",
			"it signs in, sure of the server from its certificate on this computer (%s)" % ahead._join_mode)
	t.check(not FileAccess.file_exists(main.HOST_PROFILE), "the server has taken on the profile it was handed")
	main.base.leave_requested.emit()
	t.check(main.net == ahead and main._ahead == null and not ahead.ahead, "the trip goes on over the connection already made")
	t.check(not FileAccess.file_exists(main.HOST_PROFILE), "and leaves no copy of the profile for a later sign-in to take on")
	await t._wait_until(func() -> bool: return main.raid != null and main.raid.player != null, 3600)
	t.check(main.raid != null and main.raid.world.safe_zone, "it reaches the plaza")

	main.use_portal("leave")
	await t._wait_until(func() -> bool: return main.base != null and main.net == null, 1800)
	t.check(main.base != null and main.net == null, "home again")
	if main.base == null:
		main._stop_local_server()
		main.queue_free()
		return
	t.check(main._server_pid == pid and OS.is_process_running(pid) and not main.port_free(main._server_port),
			"and your server is still up for the next trip")
	Profile.home_server = "198.51.100.7"
	t.check(not main._keeps_server(), "it would not be, were your door to lead to somebody else's")
	Profile.home_server = ""
	var dev := DevMode.enabled
	DevMode.enabled = not DevMode.active()
	t.check(not main._keeps_server() or not DevMode.available(), "nor had dev mode changed, which a server is told as it starts")
	DevMode.enabled = dev
	main._reach_out()
	ahead = main._ahead
	t.check(ahead != null, "straight out again, the trip reaches it at once")
	await t._wait_until(func() -> bool: return not is_instance_valid(ahead) or not ahead.account.is_empty(), 1800)
	Profile.scrip += 321
	var scrip: int = Profile.scrip
	main.base.leave_requested.emit()
	t.check(main.net != null and main.net != ahead, "something changed at home meanwhile: the trip connects afresh")
	await t._wait_until(func() -> bool: return main.raid != null and main.raid.player != null, 3600)
	t.check(main.net != null and int(main.net.account.get("scrip", -1)) == scrip and Profile.scrip == scrip,
			"and the server has your profile as you left it (%s scrip, %d at home)" % [
			main.net.account.get("scrip", "no") if main.net != null else "no", scrip])
	t.check(not FileAccess.file_exists(main.HOST_PROFILE), "with no copy left lying for a later one")
	t.check(main._server_pid == pid, "the same server all along")
	main._stop_local_server()
	main.queue_free()
	await t.frames(30)
	Profile.reset()
	Profile.home_server = ""


## `ServerTrust.meet_own`.
static func _own_certificate(t: Node) -> void:
	var dir := "user://test_own_certificate"
	var ports := [PORT + 80, PORT + 81]
	ServerTrust.meet_own(dir, ports)
	t.check(ServerTrust.local_met("127.0.0.1", ports[0]) == "", "a server that keeps no certificate here is not known")
	var pair := ServerTrust.identity(dir)
	ServerTrust.meet_own(dir, ports)
	var shown := ServerTrust.pem_of(pair[1])
	var known := func(port: int) -> bool:
		var met := ServerTrust.local_met("127.0.0.1", port)
		return ServerTrust.realm_of(met) == ServerTrust.realm_of(shown) and ServerTrust.attempts_for("127.0.0.1", port) == ["met", "first"]
	t.check(ports.all(known), "one that does is known by it on each of its ports")
	for port: int in ports:
		ServerTrust.note_local("127.0.0.1", port, "")
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
