extends Node
## One player of a two-player online playtest against an official-layout
## server (`tools/online_playtest/README.md`). Runs the real game (`Main`)
## with a save of its own, treats the server as official the way a shipped
## build does (its certificate built in), and plays a script: sign in at
## the plaza, squad up, travel to a world together, fight each other, sign
## out with their gear and check the stash, then travel to a second world.
##
## godot --headless --path . res://tools/online_playtest/player.tscn -- \
##     --name Ana --peer Ben --role attacker --host 192.0.2.2 \
##     --cert <servers>/server_identity/server.crt --sync /tmp/pt/sync
##
## Each step prints "STEP <name> PASS|FAIL <detail>" and is written to
## `<sync>/<name>.json`, which the other player reads to keep in step.

const ServerTrust := preload("res://core/net/server_trust.gd")

var me := "Ana"
var peer := "Ben"
var role := "attacker"
var host := "127.0.0.1"
var port := 24565
var world := "ashfront"
var second_world := "frostline"
var sync_dir := "/tmp/pt/sync"
var main: Node
var results: Array = []
var state := {}

## Combat: what this player aims at and whether it holds the trigger. Set by
## the script; applied every physics tick after the controller has built
## its command (priority -9, the controller is -10) and before the actor
## runs it.
var aim_at: Actor = null
var firing := false
## Walking: the heading to walk on (NAN stands still).
var walk_yaw := NAN


func _ready() -> void:
	process_physics_priority = -9
	var args := OS.get_cmdline_user_args()
	me = _arg(args, "--name", me)
	peer = _arg(args, "--peer", peer)
	role = _arg(args, "--role", role)
	host = _arg(args, "--host", host)
	port = int(_arg(args, "--port", str(port)))
	world = _arg(args, "--world", world)
	second_world = _arg(args, "--second-world", second_world)
	sync_dir = _arg(args, "--sync", sync_dir)
	DirAccess.make_dir_recursive_absolute(sync_dir)
	var pem := FileAccess.get_file_as_string(_arg(args, "--cert", ""))
	# What a shipped build has built in for an official host.
	ServerTrust.official_hosts = [host] as Array[String]
	ServerTrust.official_certs = {host: pem}
	# Each player is a computer of its own: start it with its own
	# XDG_DATA_HOME (the README's run script does), so its save, its key and
	# the servers it has met are its own, as on two machines.
	if Profile.player_name != me:
		Profile.reset()
		Profile.player_name = me
	Profile.welcome_granted = true
	Profile.home_server = ""
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	if main == null or main.controller == null or main.raid == null or main.raid.player == null:
		return
	var body: Actor = main.raid.player
	if not is_instance_valid(body) or body.is_dead:
		return
	if aim_at != null and is_instance_valid(aim_at):
		var eye := body.global_position + Vector3(0, 1.55, 0)
		var to := aim_at.global_position + Vector3(0, 1.2, 0) - eye
		var flat := Vector2(to.x, to.z).length()
		main.controller.yaw = atan2(-to.x, -to.z)
		main.controller.pitch = atan2(to.y, flat)
		body.cmd.yaw = main.controller.yaw
		body.cmd.pitch = main.controller.pitch
	if not is_nan(walk_yaw):
		main.controller.yaw = walk_yaw
		body.cmd.yaw = walk_yaw
		body.cmd.move = Vector2(0, 1)
	if firing and body.get_active_weapon() == null:
		body.cmd.switch_weapon = 0
	elif firing:
		body.cmd.primary = true
		body.cmd.primary_pressed = Engine.get_physics_frames() % 6 == 0


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _frames(20)

	# 1. Sign in at the plaza, as an official server.
	main.hub.online_status_changed.connect(func(text: String) -> void:
		if text != "":
			print("PLAYTEST %s status: %s" % [me, text]))
	# One goes in as a new player does, by the base's door, and one by the
	# phone's button: both lead to the official server with no address typed.
	if port != NetSession.DEFAULT_PORT:
		main.join_online("%s:%d" % [host, port], false)
	elif role == "attacker":
		main.head_out()
	else:
		main.phone.join_official()
	_watch_session.call_deferred()
	var in_plaza := await _until(func() -> bool: return _in_world("plaza"), 90.0)
	_step("sign_in", in_plaza and main.net.realm == ServerTrust.REALM_OFFICIAL and main.net.ticket != "",
			"realm=%s ticket=%s world=%s" % [main.net.realm if main.net else "-", main.net.ticket != "" if main.net else false, _where()])
	if not in_plaza:
		await _finish()
		return
	var account: Dictionary = main.net.account
	state.first_stash = _stash_counts(account)
	_step("stash_seen", not account.is_empty(), "stash %s, loadout %s" % [str(state.first_stash), str(account.get("loadout", {}))])
	_step("routes", main.net.routes.has(world) and main.net.routes.has(second_world), str(main.net.routes))

	# Kit up from the stash (a new account wears nothing).
	for id: String in state.first_stash:
		var slot := Loadout.slot_of(id)
		if slot != "" and not (main.net.account.get("loadout", {}) as Dictionary).has(slot):
			main.net.equip(slot, id)
	var kitted := await _until(func() -> bool:
		return (main.net.account.get("loadout", {}) as Dictionary).values().has("rifle_carbine"), 15.0)
	_step("equip", kitted, str(main.net.account.get("loadout", {})))

	# 2. Squad up in the plaza (attacker invites, the other accepts).
	await _until(func() -> bool: return _peer_reached("sign_in"), 120.0)
	if role == "attacker":
		main.net.send_invite(peer.to_lower(), "squad")
	else:
		await _until(func() -> bool: return not main.net.social_state.get("invites", []).is_empty(), 30.0)
		var invites: Array = main.net.social_state.get("invites", [])
		if not invites.is_empty():
			main.net.answer_invite(int(invites[0].id), true)
	var squadded := await _until(func() -> bool:
		return not (main.net.social_state.get("squad", {}) as Dictionary).is_empty(), 30.0)
	_step("squad", squadded, str(main.net.social_state.get("squad", {})))
	await _until(func() -> bool: return _peer_reached("squad"), 60.0)

	# 3. Through the gate to the world, together.
	var began := Time.get_ticks_msec()
	main.use_portal("world:" + world, true)
	var arrived := await _until(func() -> bool: return _in_world(world), 120.0)
	_step("travel_to_world", arrived, "%s in %.1f s" % [_where(), (Time.get_ticks_msec() - began) / 1000.0])
	if not arrived:
		await _finish()
		return
	state.kit = _kit()
	_step("kit", true, str(state.kit))

	# 4. Find each other and fight.
	await _until(func() -> bool: return _peer_reached("travel_to_world"), 120.0)
	await _until(func() -> bool: return _find(peer) != null, 30.0)
	var other: Actor = _find(peer)
	var gap: float = main.raid.player.global_position.distance_to(other.global_position) if other != null else -1.0
	_step("see_peer", other != null, "%s at %.1f m; me at %s; players here: %s" % [peer, gap,
			str(main.raid.player.global_position), str(_players())])
	if other == null:
		await _finish()
		return
	# A squad through the gate lands at its outpost, where weapons are
	# locked: both walk out of it the same way.
	var gate: Node3D = main.raid.outpost_at(main.raid.player.global_position)
	if gate != null:
		# Both the same way, towards the middle of the map, so the one who
		# walks on stays in the other's sight.
		var out: Vector3 = -gate.global_position
		walk_yaw = atan2(-out.x, -out.z)
		var free := await _until(func() -> bool: return not main.raid.player.weapons_locked, 40.0)
		await _seconds(4.0 if role == "attacker" else 7.0)
		walk_yaw = NAN
		_step("leave_outpost", free, "out at %.1f m from the outpost" % main.raid.player.global_position.distance_to(gate.global_position))
	await _until(func() -> bool: return _peer_reached("leave_outpost"), 60.0)
	if role == "attacker":
		# Past the target's drop-in protection.
		await _seconds(float(Worlds.get_world(world).spawn_protection) + 1.0)
		# Close in: walk at them until near and out of any outpost.
		var near := await _until(func() -> bool:
			var to: Vector3 = other.global_position - main.raid.player.global_position
			var close: bool = Vector2(to.x, to.z).length() < 8.0 and not main.raid.player.weapons_locked
			walk_yaw = NAN if close else atan2(-to.x, -to.z)
			return close, 40.0)
		walk_yaw = NAN
		var eye: Vector3 = main.raid.player.global_position + Vector3(0, 1.55, 0)
		var ray := PhysicsRayQueryParameters3D.create(eye, other.global_position + Vector3(0, 1.2, 0))
		ray.exclude = [main.raid.player.get_rid()]
		var hit: Dictionary = main.raid.player.get_world_3d().direct_space_state.intersect_ray(ray)
		print("PLAYTEST %s opens fire at %.1f m (closed in: %s), line of sight hits %s" % [me,
				main.raid.player.global_position.distance_to(other.global_position), near, hit.get("collider")])
		aim_at = other
		firing = true
		await _until(func() -> bool: return _ammo() >= 0, 5.0)
		var shots_from: int = _ammo()
		var killed := await _until(func() -> bool:
			return not is_instance_valid(other) or other.is_dead, 45.0)
		firing = false
		aim_at = null
		_step("kill_peer", killed, "ammo %d -> %d (reserve %d), peer dead=%s" % [shots_from, _ammo(), _reserve(),
				str(not is_instance_valid(other) or other.is_dead)])
	else:
		var hp_from: float = main.raid.player.health.health if main.raid.player else 0.0
		var died: bool = await _until(func() -> bool:
			if Engine.get_process_frames() % 120 == 0 and main.raid.player:
				print("PLAYTEST %s health %.0f armor %.0f prot %.1f" % [me, main.raid.player.health.health, main.raid.player.health.armor, main.raid.player.protected_left])
			return _peer_reached("kill_peer") or _dead(), 120.0)
		await _seconds(1.0)
		_step("was_killed", _dead() or state.get("died", false),
				"health from %.0f, dead=%s, finished=%s" % [hp_from, str(_dead()), str(state.get("finished", {}))])
		if not died:
			await _finish()
			return

	if role == "attacker":
		# 5. Loot the bag they left, then sign out with it.
		var stash_before: Dictionary = _stash_counts(main.net.account)
		var carried_before := _carried()
		var bag := await _loot_bag()
		_step("find_bag", bag, "carried %d -> %d" % [carried_before, _carried()])
		# A fight cancels a sign-out: wait it out first.
		await _seconds(float(Worlds.get_world(world).combat_time) + 1.0)
		main._on_sign_out_requested()
		var home := await _until(func() -> bool: return _in_world("plaza"), 90.0)
		var stash_after: Dictionary = _stash_counts(main.net.account)
		_step("sign_out_home", home and _grew(stash_before, stash_after),
				"%s; stash %s -> %s" % [_where(), str(stash_before), str(stash_after)])
	else:
		# 5. Dead: the gear stays in the bag. Drop back into the same world
		# (the endless warzone: a new life, same raid), then sign out.
		await _seconds(float(Worlds.get_world(world).redeploy_delay) + 0.5)
		print("PLAYTEST %s redeploying: down=%s" % [me, main._is_down()])
		main._on_redeploy_requested()
		var again := await _until(func() -> bool: return _in_world(world), 60.0)
		_step("redeploy", again, "%s; kit %s; stash %s" % [_where(), str(_kit() if again else {}),
				str(_stash_counts(main.net.account))])
		if again:
			await _seconds(float(Worlds.get_world(world).spawn_protection) + 1.0)
			main._on_sign_out_requested()
		var home := await _until(func() -> bool: return _in_world("plaza"), 90.0)
		_step("after_death_home", home, "%s; stash %s" % [_where(), str(_stash_counts(main.net.account))])

	# 6. On to the second world and back, alone.
	await _until(func() -> bool: return _in_world("plaza"), 60.0)
	if role == "attacker":
		began = Time.get_ticks_msec()
		main.use_portal("world:" + second_world, true)
		var there := await _until(func() -> bool: return _in_world(second_world), 120.0)
		_step("travel_second_world", there, "%s in %.1f s" % [_where(), (Time.get_ticks_msec() - began) / 1000.0])
		if there:
			await _seconds(float(Worlds.get_world(second_world).spawn_protection) + 1.0)
			# Frostline's sign-out only starts at a warm beacon: Abandon
			# (a death) is the way out from where they landed.
			main._on_abandon_requested()
			var back := await _until(func() -> bool: return _in_world("plaza"), 90.0)
			_step("back_to_plaza", back, _where())
	_finish()


## Finds the bag the other player dropped. Emptying it is not scripted yet.
func _loot_bag() -> bool:
	await _until(func() -> bool: return _nearest_bag() != null, 10.0)
	var bag: Node3D = _nearest_bag()
	if bag == null:
		return false
	print("PLAYTEST %s bag at %.1f m" % [me, main.raid.player.global_position.distance_to(bag.global_position)])
	return true


## Prints every failure, lobby error and status line the game shows, and
## follows the game onto each new session (every trip makes one).
func _watch_session() -> void:
	var seen := {}
	while is_inside_tree():
		var session: NetSession = main.net
		if session != null and is_instance_valid(session) and not seen.has(session.get_instance_id()):
			seen[session.get_instance_id()] = true
			session.failed.connect(func(reason: String) -> void: print("PLAYTEST %s failed: %s" % [me, reason]))
			session.lobby_error.connect(func(reason: String) -> void: print("PLAYTEST %s lobby error: %s" % [me, reason]))
			session.disconnected.connect(func() -> void: print("PLAYTEST %s disconnected" % me))
			session.run_finished.connect(func(r: Dictionary) -> void:
				state.finished = {"outcome": r.get("outcome", ""), "items": (r.get("items", []) as Array).size()}
				print("PLAYTEST %s run finished: %s" % [me, str(state.finished)]))
		await get_tree().create_timer(0.25).timeout


func _nearest_bag() -> Node3D:
	var best: Node3D = null
	for c: Variant in main.net.containers():
		if is_instance_valid(c) and c is Node3D and (best == null or (c as Node3D).global_position.distance_to(
				main.raid.player.global_position) < best.global_position.distance_to(main.raid.player.global_position)):
			best = c
	return best


func _step(name: String, ok: bool, detail: String) -> void:
	var line := "STEP %s %s %s %s" % [me, name, "PASS" if ok else "FAIL", detail]
	print(line)
	results.append({"step": name, "ok": ok, "detail": detail})
	state[name] = ok
	_save()


func _save() -> void:
	var f := FileAccess.open(sync_dir.path_join(me.to_lower() + ".json"), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"results": results, "state": state.keys()}))


func _peer_reached(step: String) -> bool:
	var text := FileAccess.get_file_as_string(sync_dir.path_join(peer.to_lower() + ".json"))
	if text == "":
		return false
	var data: Variant = JSON.parse_string(text)
	return data is Dictionary and step in (data.get("state", []) as Array)


func _finish() -> void:
	state.done = true
	_save()
	await _seconds(3.0)
	var failed := results.filter(func(r: Dictionary) -> bool: return not r.ok).size()
	print("PLAYTEST %s done: %d steps, %d failed" % [me, results.size(), failed])
	get_tree().quit(1 if failed > 0 else 0)


func _in_world(id: String) -> bool:
	return main.raid != null and is_instance_valid(main.raid) and main.raid.player != null \
			and is_instance_valid(main.raid.player) and main.raid.world.id == id and not _dead()


func _dead() -> bool:
	return main.raid != null and is_instance_valid(main.raid) and main.raid.player != null \
			and is_instance_valid(main.raid.player) and main.raid.player.is_dead


func _where() -> String:
	if main.raid == null or not is_instance_valid(main.raid):
		return "nowhere"
	return "%s (%s)" % [main.raid.world.id, "dead" if _dead() else "alive"]


func _find(name: String) -> Actor:
	for a: Variant in main.raid.get_tree().get_nodes_in_group("actors"):
		if is_instance_valid(a) and a is Actor and a != main.raid.player and str(a.display_name) == name:
			return a
	return null


func _players() -> Array:
	var out := []
	for a: Variant in main.raid.get_tree().get_nodes_in_group("actors"):
		if is_instance_valid(a) and a is Actor and (a.faction == "raider" or a.global_position.distance_to(main.raid.player.global_position) < 10.0):
			out.append("%s/%s/%s@%s" % [a.name, a.display_name, a.faction, str(a.global_position.round())])
	out.append("total %d, session ids %d, raid players %d" % [main.raid.get_tree().get_nodes_in_group("actors").size(),
			main.net._actors.size(), main.raid.players.size()])
	return out


func _kit() -> Dictionary:
	var body: Actor = main.raid.player
	return {"weapons": body.weapons.map(func(w: Weapon) -> String: return w.item_id), "pack": body.inventory.items.duplicate()}


func _ammo() -> int:
	var body: Actor = main.raid.player if main.raid else null
	if body == null or not is_instance_valid(body):
		return -1
	var gun := body.get_active_weapon() as Gun
	return gun.ammo_in_mag if gun != null else -1


func _reserve() -> int:
	var gun := main.raid.player.get_active_weapon() as Gun if main.raid and main.raid.player else null
	return gun.reserve_ammo if gun != null else -1


func _carried() -> int:
	var body: Actor = main.raid.player if main.raid else null
	if body == null or not is_instance_valid(body):
		return -1
	return body.inventory.items.size()


func _stash_counts(account: Dictionary) -> Dictionary:
	var counts := {}
	for entry: Variant in account.get("stash", []):
		var id := str(entry.get("id", entry)) if entry is Dictionary else str(entry)
		counts[id] = int(counts.get(id, 0)) + 1
	return counts


func _grew(before: Dictionary, after: Dictionary) -> bool:
	var a := 0
	var b := 0
	for k: String in before:
		a += int(before[k])
	for k: String in after:
		b += int(after[k])
	return b > a


func _until(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()


func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _arg(args: PackedStringArray, flag: String, fallback: String) -> String:
	var at := args.find(flag)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else fallback
