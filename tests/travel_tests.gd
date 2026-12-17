extends RefCounted
## Checks that you are the same player everywhere you go, and arrive where
## you expect: the loadout you leave your base with is the one you wear in
## the plaza, a world and the arena, and coming back through a doorway puts
## you in front of it. The trips through a real server are in
## `travel_online_tests.gd`. Called from the test runner (`-- --groups
## TravelTests` runs just these).

const Accounts := preload("res://core/account/stash_service.gd")
const StashRules := preload("res://core/account/stash_rules.gd")


static func run(t: Node) -> void:
	print("Travel: one player state, arrivals at the centre")
	_handoff(t)
	await _arrivals(t)
	await _base_to_arena(t)


## Your profile and your account on your own server are one player state,
## handed whole one way and the other.
static func _handoff(t: Node) -> void:
	Profile.reset()
	Profile.player_name = "Wren"
	Profile.welcome_granted = true
	Profile.add_to_stash(["dmr_longshot", "frame_bulwark", "rifle_carbine", "medkit"])
	Profile.equip("primary", "dmr_longshot")
	Profile.equip("frame", "frame_bulwark")
	Profile.scrip = 777
	var secret := Profile.secret_for("server:a-test")
	var key := Profile.identity_key
	var host_pass := Accounts.new_secret()
	var service := Accounts.new()
	service.persist = false
	service.host_profile = Profile.host_handoff(host_pass)
	t.check(key.length() >= 32 and key not in str(service.host_profile) and secret not in str(service.host_profile)
			and not service.host_profile.has("online_secret"),
			"the server is handed your profile and a pass to know you by, never the key or a secret")
	check_stranger(t, service)
	var signed := service.sign_in("Wren", secret, "", host_pass)
	var me := service.snapshot(str(signed.get("account_id", "")))
	t.check(signed.get("ok", false) and me.loadout == Profile.loadout and me.loadout.primary == "dmr_longshot"
			and me.loadout.frame == "frame_bulwark"
			and int(me.scrip) == 777 and "dmr_longshot" in me.stash and not "rifle_scrap" in me.stash,
			"on your own server your account is your profile: same loadout, stash and scrip")
	t.check(service.host_profile.is_empty(), "the hand-over happens once")
	service.equip(signed.account_id, "primary", "rifle_carbine")
	service.change_scrip(signed.account_id, 23)
	service.sign_in("Wren", secret, "", host_pass)
	me = service.snapshot(signed.account_id)
	t.check(me.loadout.primary == "rifle_carbine" and int(me.scrip) == 800,
			"signing in again (the next world on that server) keeps what you did there")
	Profile.adopt_account(me)
	t.check(Profile.equipped("primary") == "rifle_carbine" and Profile.equipped("frame") == "frame_bulwark"
			and Profile.scrip == 800 and Profile.player_name == "Wren" and Profile.identity_key == key,
			"and the profile takes it back, keeping who you are")
	t.check(StashRules.CARRIED.all(func(key: String) -> bool: return Profile.to_dict().has(key) and me.has(key)),
			"every carried key is in both the profile and the account snapshot")
	# A server started ahead in the background, or kept from the last trip
	# (Caleb's pick): you change your gear at home, and heading out hands it
	# the profile again (`Main._hand_over_profile`), taken as you sign in.
	Profile.equip("primary", "dmr_longshot")
	var handed := "user://test_host_profile.json"
	var file := FileAccess.open(handed, FileAccess.WRITE)
	file.store_string(JSON.stringify(Profile.host_handoff(host_pass)))
	file.close()
	service.host_profile_file = handed
	service.sign_in("Wren", secret, "", host_pass)
	me = service.snapshot(signed.account_id)
	t.check(me.loadout.primary == "dmr_longshot" and not FileAccess.file_exists(handed),
			"a server kept running takes the profile as it is when you head out again, once")
	service.equip(signed.account_id, "primary", "rifle_carbine")
	service.sign_in("Wren", secret, "", host_pass)
	t.check(service.snapshot(signed.account_id).loadout.primary == "rifle_carbine",
			"and the next sign-in on it (the next world) keeps what you did there")
	var spoof := FileAccess.open(handed, FileAccess.WRITE)
	spoof.store_string(JSON.stringify(Profile.host_handoff(Accounts.new_secret())))
	spoof.close()
	service.sign_in("Wren", secret, "", host_pass)
	t.check(service.snapshot(signed.account_id).loadout.primary == "rifle_carbine",
			"a hand-over that is not the host's own is never taken")
	DirAccess.remove_absolute(handed)
	Profile.reset()


## Someone else using the host's name never gets the host's profile.
static func check_stranger(t: Node, service: Accounts) -> void:
	var other := Accounts.new()
	other.persist = false
	other.host_profile = service.host_profile.duplicate(true)
	var stranger := other.sign_in("Wren", Accounts.new_secret())
	var theirs := other.snapshot(str(stranger.get("account_id", "")))
	t.check(stranger.get("ok", false) and theirs.loadout == StashRules.new_player_loadout()
			and not other.host_profile.is_empty(),
			"a stranger signing in with the host's name does not get the host's gear")


## Back in the plaza from anywhere (your base, the arena, a world), you
## arrive on the ring round the spire like everyone else (Caleb's call), and
## the lift home stands beside that ring, on open floor you can walk into.
static func _arrivals(t: Node) -> void:
	var plaza := Worlds.social_world()
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(plaza, 5)
	await t.frames(2)
	var pads := raid._map_nodes("spawn_player")
	var on_pad := func(actor: Actor) -> bool:
		return pads.any(func(p: Node3D) -> bool:
				return Vector2(p.global_position.x - actor.global_position.x,
						p.global_position.z - actor.global_position.z).length() < 0.5)
	var landed := 0
	for i in 4:
		if on_pad.call(raid.add_player([], {}, "You", "", 0, "")):
			landed += 1
	t.check(landed == 4, "whoever comes back to the plaza arrives on the arrival ring (%d of 4)" % landed)
	var lift: Node3D = null
	for node in t.get_tree().get_nodes_in_group("portal"):
		if raid.map.is_ancestor_of(node) and str(node.get_meta("destination", "")) == "home":
			lift = node
	var ring: Vector3 = raid.map.get("ARRIVAL")
	var from_ring := Vector2(lift.global_position.x - ring.x, lift.global_position.z - ring.z).length() if lift else INF
	t.check(lift != null and from_ring < 25.0, "the lift home stands beside the arrival well (%.1f m out)" % from_ring)
	if lift != null:
		# Walk from the ring to the lift's light: nothing in the way.
		var walker := raid.add_player([], {}, "You", "", 0, "")
		var to := lift.global_position - walker.global_position
		walker.cmd.yaw = atan2(-to.x, -to.z)
		walker.cmd.move = Vector2(0, 1)
		var reached := false
		for _i in 300:
			await t.frames(1)
			var off := lift.global_position - walker.global_position
			walker.cmd.yaw = atan2(-off.x, -off.z)
			if Vector2(off.x, off.z).length() < float(lift.get_meta("radius", 1.4)):
				reached = true
				break
		t.check(reached, "and you can walk from the ring into the lift's light")
	raid.queue_free()
	await t.frames(2)


## Base to arena: what the base puts on you is what you wear in the pit,
## and the arena takes nothing from the stash.
static func _base_to_arena(t: Node) -> void:
	Profile.reset()
	Profile.welcome_granted = true
	Profile.add_to_stash(["dmr_longshot", "frame_bulwark", "medkit"])
	Profile.equip("primary", "dmr_longshot")
	Profile.equip("frame", "frame_bulwark")
	var stash_before := Profile.stash.duplicate()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(20)
	var wearing: Array[String] = main.base.suit_kit()
	main.open_arena()
	await t.frames(5)
	var fighter: Actor = main.raid.player if main.raid != null else null
	t.check(fighter != null and main.raid is Arena, "the base's arena gate takes you to the arena")
	if fighter != null:
		var missing := wearing.filter(func(id: String) -> bool: return not id in fighter.gear_items)
		t.check(missing.is_empty() and "dmr_longshot" in fighter.gear_items and "frame_bulwark" in fighter.gear_items,
				"base to arena: you fight in exactly what your base put on you (missing %s)" % [missing])
	t.check(Profile.stash == stash_before, "and nothing left the stash")
	main.leave_arena()
	await t.frames(5)
	t.check(main.base != null and Profile.equipped("primary") == "dmr_longshot", "leaving the arena takes you home, loadout unchanged")
	main.queue_free()
	await t.frames(5)
	Profile.reset()
