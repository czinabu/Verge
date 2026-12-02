extends RefCounted
## Guests in a home base (shared visits, docs/systems/home-base.md): a body
## for each friend in the base with you, placed and posed by what their game
## reports, never firing, and standing on a ready pad like you do. Called
## from the test runner (`-- --only base_guest`).


static func run(t: Node) -> void:
	print("Base guests")
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine", "frame_trooper"], {"primary": "rifle_carbine", "frame": "frame_trooper"})
	t.add_child(base)
	await t.frames(4)
	var kit := HomeBase.worn_kit({"primary": "rifle_carbine", "frame": "frame_trooper", "vehicle": "bike_raider"})
	t.check("rifle_carbine" in kit and "frame_trooper" in kit and "bike_raider" not in kit, "a guest wears their kit, vehicles parked")
	var guest := base.add_guest("bo", "Bo", kit)
	await t.frames(2)
	t.check(guest.get_parent() == base and guest.display_name == "Bo" and guest.frame_name != "", "a guest stands in the base, dressed")
	var spot: Vector3 = base.ready_pad_spots()[2]
	var cmd := ActorCommand.new()
	cmd.crouch = true
	cmd.primary = true
	cmd.primary_pressed = true
	base.guest_moved("bo", spot + Vector3(0, 0.1, 0), Vector3.ZERO, cmd.to_array())
	await t.frames(4)
	t.check(guest.position.distance_to(spot) < 0.6, "a guest is put where their game says")
	t.check(guest.cmd.crouch and not guest.cmd.primary and not guest.cmd.primary_pressed and guest.weapons_locked,
			"they do what they are doing, but never fire here")
	var card := base.ready_pads[2].get_node("Card") as Label3D
	t.check(base.pad_of(guest) == 2 and card.visible and card.text.begins_with("Bo"), "a guest on a pad lights it with their name")
	t.check(base.pad_of(base.player) == -1, "and it is not yours")
	# Moving a little eases them over; a long way puts them there.
	base.guest_moved("bo", spot + Vector3(0.8, 0.1, 0), Vector3.ZERO, ActorCommand.new().to_array())
	await t.frames(2)
	t.check(guest.position.x > spot.x + 0.05 and guest.position.x < spot.x + 0.8, "a small drift is eased, not snapped")
	var far := spot + Vector3(0, 0.1, -base.guest_snap - 2.0)
	base.guest_moved("bo", far, Vector3.ZERO, ActorCommand.new().to_array())
	await t.frames(3)
	t.check(guest.position.distance_to(far) < 0.6 and base.pad_of(guest) == -1, "a long way is put right at once, and the pad goes out")
	# Bad reports never reach a body: the server holds them to the base.
	var clean := HomeBase.clean_presence([Vector3(1e6, -50, 3), Vector3(0, 0, 1e4), cmd.to_array()])
	t.check(clean.size() == 3 and clean[0].x == HomeBase.GUEST_REACH and clean[0].y == -10.0
			and clean[1].length() <= HomeBase.GUEST_TOP_SPEED + 0.01, "the server holds a report to the base")
	var played := ActorCommand.new()
	if clean.size() == 3:
		played.apply_array(clean[2])
	t.check(played.crouch and not played.primary_pressed, "and strips what was pressed")
	t.check(HomeBase.clean_presence([Vector3.ZERO, "x", []]).is_empty(), "a malformed report is dropped")
	base.remove_guest("bo")
	await t.frames(2)
	t.check(not is_instance_valid(guest) and base.guests.is_empty(), "a guest who leaves is gone")
	# A visitor wears their own loadout in the base they visit.
	var visit := HomeBase.new()
	visit.read_only = true
	visit.owner_name = "Bo"
	visit.wear = {"primary": "rifle_carbine", "frame": "frame_trooper"}
	visit.show_gear(["dmr_longshot"], {"primary": "dmr_longshot"})
	t.add_child(visit)
	await t.frames(4)
	t.check(visit.suited and visit.player.frame_name != "" and visit.suited_kit.has("rifle_carbine"),
			"a visitor wears their own gear in a friend's base")
	# The owner's portal opens in the base you visit, where they put it.
	var at := Transform3D(Basis(Vector3.UP, 0.4), Vector3(1.0, 0.0, 2.0))
	t.check(visit.open_shared_portal("ashfront", at) and visit.portal != null
			and visit.portal.position.is_equal_approx(at.origin), "the owner's portal opens for a visitor")
	t.check(not visit.open_shared_portal("nowhere", at), "only to a place a base's portal goes")
	# The guest locker: online, a visitor may use the locker by the door for
	# their own loadout, and nothing else; offline, not even that.
	var used: Array[String] = []
	visit.station_requested.connect(func(id: String) -> void: used.append(id))
	var locker: Node = visit.station("locker")
	t.check(locker != null, "a visited base has its locker by the door")
	if locker != null:
		locker.interact(visit.player)
		t.check(used.is_empty() and "not yours" in locker.get_prompt(), "without the guest locker a visitor cannot use it")
		visit.guest_locker = true
		locker.interact(visit.player)
		t.check(used == ["locker"] and "your own loadout" in locker.get_prompt(), "with it, the locker is theirs to use")
	t.check(not visit.guest_may_use("trader") and not visit.guest_may_use("records"), "and nothing else in the base")
	visit.wear = {"primary": "dmr_longshot", "frame": "frame_trooper"}
	visit.suit_up()
	await t.frames(2)
	t.check(visit.suited_kit.has("dmr_longshot") and not visit.suited_kit.has("rifle_carbine"),
			"what they pick at the locker they wear at once")
	visit.queue_free()
	base.queue_free()
	await t.frames(2)
