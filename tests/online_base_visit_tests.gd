extends RefCounted
## The `online_base_visit` checks: shared home bases (DESIGN.md "Home base",
## docs/systems/home-base.md "Shared visits"). The owner and a friend who
## accepted their base invite are in one room on the server, see who is
## there, and hear where each other stands; someone never invited cannot
## join, and the owner's changes reach their visitor. The test runner finds
## this file by itself and calls `run(t)`.

const NET_ACCOUNTS := "user://test_accounts_net"


static func run(t: Node) -> void:
	print("Online: friends in one home base")
	t._wipe_dir(NET_ACCOUNTS)
	var port := 24931
	var pid: int = t._start_server(port, ["--bots", "0"])
	var ana: NetSession = await t._sign_in("Ana", port)
	var ben: NetSession = await t._sign_in("Ben", port)
	var cy: NetSession = await t._sign_in("Cass", port)
	t.check(ana != null and ben != null and cy != null, "three players sign in")
	if ana == null or ben == null or cy == null:
		for session: NetSession in [ana, ben, cy]:
			await t._leave(session)
		OS.kill(pid)
		return

	# Ana is in her own base: a room of one.
	ana.open_base_room(false)
	await t._wait_until(func() -> bool: return ana.base_room.size() == 1, 240)
	t.check(ana.base_room.size() == 1 and ana.base_room[0].owner and ana.base_room[0].name == "Ana",
			"the owner is alone in their base's room")

	# Cy was never invited: asking to visit gets nothing.
	cy.open_base_room(true)
	await t.frames(40)
	t.check(cy.base_room.is_empty() and ana.base_room.size() == 1, "nobody joins a base uninvited")

	# Ben accepts her base invite and walks in.
	var visits: Array = []
	ben.base_visit_requested.connect(func(owner: String, _s: Array, _l: Dictionary, _u: Array, _p: Dictionary) -> void:
		visits.append(owner))
	ana.send_invite("ben", "base")
	await t._wait_until(func() -> bool: return not ben.social_state.get("invites", []).is_empty(), 240)
	var invites: Array = ben.social_state.get("invites", [])
	if not invites.is_empty():
		ben.answer_invite(int(invites[0].id), true)
	await t._wait_until(func() -> bool: return not visits.is_empty(), 240)
	ben.open_base_room(true)
	await t._wait_until(func() -> bool: return ana.base_room.size() == 2 and ben.base_room.size() == 2, 240)
	t.check(ana.base_room.size() == 2 and ben.base_room.size() == 2, "a friend who accepted the invite joins the room")
	var names := ben.base_room.map(func(m: Dictionary) -> String: return "%s%s" % [m.name, "*" if m.owner else ""])
	t.check("Ana*" in names and "Ben" in names, "both see who is there and whose base it is")

	# Where each stands reaches the other, checked on the way.
	var heard := {}
	ben.base_presence_received.connect(func(id: String, data: Array) -> void: heard["ben"] = [id, data])
	ana.base_presence_received.connect(func(id: String, data: Array) -> void: heard["ana"] = [id, data])
	var cmd := ActorCommand.new()
	cmd.crouch = true
	cmd.primary = true
	cmd.primary_pressed = true
	cmd.yaw = 1.25
	for i in 60:
		ana.send_base_presence([Vector3(1.5, 0.1, 2.0), Vector3(0.5, 0, 0), cmd.to_array()])
		ben.send_base_presence([Vector3(900.0, 0.1, -3.0), Vector3(0, 0, 500.0), ActorCommand.new().to_array()])
		await t.frames(3)
		if heard.has("ben") and heard.has("ana"):
			break
	var at_ben: Array = heard.get("ben", ["", []])
	var at_ana: Array = heard.get("ana", ["", []])
	t.check(at_ben[0] == "ana" and at_ben[1].size() == 3 and at_ben[1][0] == Vector3(1.5, 0.1, 2.0),
			"the visitor hears where the owner stands")
	var played := ActorCommand.new()
	if at_ben[1].size() == 3:
		played.apply_array(at_ben[1][2])
	t.check(played.crouch and is_equal_approx(played.yaw, 1.25) and not played.primary and not played.primary_pressed,
			"what they are doing comes along, with nothing pressed (no shots in someone else's game)")
	t.check(at_ana[0] == "ben" and at_ana[1].size() == 3 and absf(at_ana[1][0].x) <= HomeBase.GUEST_REACH
			and at_ana[1][1].length() <= HomeBase.GUEST_TOP_SPEED + 0.01,
			"a position far outside the base or a wild speed is held to the base")
	t.check(not cy.base_room.size(), "someone outside the room hears nothing")

	# The owner changes her kit: her visitor sees the base and her body as they now are.
	var gear: Array = []
	ben.base_gear_changed.connect(func(_s: Array, loadout: Dictionary, _u: Array, _p: Dictionary) -> void:
		gear.append(loadout))
	ana.equip("primary", "rifle_carbine")
	await t._wait_until(func() -> bool: return not gear.is_empty(), 240)
	t.check(not gear.is_empty() and gear[-1].get("primary", "") == "rifle_carbine", "the owner's changes reach the visitor")
	await t._wait_until(func() -> bool:
		return ben.base_room.any(func(m: Dictionary) -> bool: return m.owner and m.loadout.get("primary", "") == "rifle_carbine"), 240)
	t.check(ben.base_room.any(func(m: Dictionary) -> bool: return m.owner and m.loadout.get("primary", "") == "rifle_carbine"),
			"and what she wears")

	# Her squad portal opens for Ben too, where she put it; only the owner opens one.
	var portals: Array = []
	ben.base_portal_opened.connect(func(destination: String, at: Transform3D) -> void: portals.append([destination, at]))
	var ana_portals: Array = []
	ana.base_portal_opened.connect(func(destination: String, _at: Transform3D) -> void: ana_portals.append(destination))
	var spot := Transform3D(Basis(Vector3.UP, 0.5), Vector3(1.0, 0.0, 3.0))
	ana.share_base_portal("ashfront", spot)
	ben.share_base_portal("ashfront", spot)
	await t._wait_until(func() -> bool: return not portals.is_empty(), 240)
	await t.frames(20)
	t.check(portals.size() == 1 and portals[0][0] == "ashfront" and portals[0][1].origin.is_equal_approx(spot.origin),
			"the owner's portal opens for the visitor where she put it")
	t.check(ana_portals.is_empty(), "a visitor cannot open the room's portal")

	# Leaving, or dropping off, takes you out of the room.
	ben.close_base_room()
	await t._wait_until(func() -> bool: return ana.base_room.size() == 1, 240)
	t.check(ana.base_room.size() == 1, "a visitor who leaves is gone from the room")
	ben.open_base_room(true)
	await t._wait_until(func() -> bool: return ana.base_room.size() == 2, 240)
	await t._leave(ben)
	await t._wait_until(func() -> bool: return ana.base_room.size() == 1, 300)
	t.check(ana.base_room.size() == 1, "a visitor whose connection drops is gone from the room")

	# A squadmate drops in without an invite; someone outside the squad cannot.
	var cy_errors: Array[String] = []
	cy.social_error.connect(func(reason: String) -> void: cy_errors.append(reason))
	var cy_visits: Array = []
	cy.base_visit_requested.connect(func(owner: String, _s: Array, _l: Dictionary, _u: Array, _p: Dictionary) -> void:
		cy_visits.append(owner))
	cy.visit_base("ana")
	await t._wait_until(func() -> bool: return not cy_errors.is_empty(), 240)
	t.check(not cy_errors.is_empty() and cy_visits.is_empty(), "someone outside your squad cannot drop in")
	ana.send_invite("cass", "squad")
	await t._wait_until(func() -> bool: return not cy.social_state.get("invites", []).is_empty(), 240)
	var squad_invites: Array = cy.social_state.get("invites", [])
	if not squad_invites.is_empty():
		cy.answer_invite(int(squad_invites[0].id), true)
	await t._wait_until(func() -> bool:
		return cy.social_state.get("contacts", []).any(func(c: Dictionary) -> bool: return c.id == "ana" and c.get("squad", false)), 240)
	cy.visit_base("ana")
	await t._wait_until(func() -> bool: return not cy_visits.is_empty(), 240)
	t.check(cy_visits == ["Ana"], "a squadmate drops in on your base without an invite")
	cy.open_base_room(true)
	await t._wait_until(func() -> bool: return ana.base_room.size() == 2, 240)
	t.check(ana.base_room.size() == 2, "and joins you there")

	await t._leave(cy)
	await t._leave(ana)
	OS.kill(pid)
	await t.frames(30)
