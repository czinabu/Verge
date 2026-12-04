extends RefCounted
## The `gate_muster` checks: finding a squad at the gates
## (docs/solo-and-community.md 2.3, and 2.8's "blocked never grouped").
## Using an open gate's console in the Concourse lists you as heading to its
## world; two to four listed at one gate are offered one squad, a press
## each, and the gate lands that squad together. Players who blocked each
## other are never offered a squad together. Also the console's screen and
## prompt, and the phone's "Heading out now" with its Join.

const SocialService := preload("res://core/social/social_service.gd")
const PlazaView := preload("res://core/social/plaza_view.gd")
const PhoneScript := preload("res://core/phone/phone.gd")


static func run(t: Node) -> void:
	_listing(t)
	_squad_up(t)
	_rings(t)
	_blocked(t)
	_requests(t)
	_view(t)
	await _console(t)
	_phone(t)


static func _service(ids: Array) -> SocialService:
	var social := SocialService.new()
	social.persist = false
	for id: String in ids:
		social.player_online(id, id.capitalize(), "hub", "plaza")
	return social


## Two worlds with gates, whatever this build offers.
static func _gates() -> Array[String]:
	var out: Array[String] = []
	for world in Worlds.raid_worlds():
		out.append(world.id)
	return out


static func _listing(t: Node) -> void:
	print("Gate muster: listing")
	var gates := _gates()
	if gates.size() < 2:
		t.check(false, "at least two gates to muster at")
		return
	var social := _service(["ana", "ben"])
	social.player_online("cy", "Cy", "lobby", "base")
	t.check(not social.muster_join("ana", "nowhere", 100.0).ok and not social.muster_join("ana", Worlds.social_world().id, 100.0).ok,
			"only an open gate to a world has a muster")
	t.check(not social.muster_join("cy", gates[0], 100.0).ok, "you list yourself only from the Concourse")
	t.check(social.muster_join("ana", gates[0], 100.0).ok and social.muster_world("ana", 100.0) == gates[0],
			"using a gate's console lists you as heading to its world")
	var seen: Array = social.snapshot("ben", 100.0).heading_out
	t.check(seen.size() == 1 and seen[0].world == gates[0] and seen[0].people[0].name == "Ana",
			"everyone's phone shows who is heading out where")
	t.check(social.muster_offer("ana", 100.0).is_empty(), "alone at a gate there is no squad on offer")
	t.check(social.muster_join("ana", gates[1], 101.0).ok and social.muster_listed(gates[0], 101.0).is_empty()
			and social.muster_world("ana", 101.0) == gates[1], "listing at another gate moves you there")
	social.set_where("ana", "raid", "plaza")
	t.check(social.muster_world("ana", 102.0) == "", "leaving the Concourse takes your name off")
	social.set_where("ana", "hub", "plaza")
	social.muster_join("ana", gates[0], 200.0)
	t.check(social.muster_world("ana", 200.0 + SocialService.MUSTER_SECONDS + 1.0) == "", "a listing runs out")
	social.muster_join("ana", gates[0], 1000.0)
	social.player_offline("ana", "plaza")
	t.check(social.muster_listed(gates[0], 1000.0).is_empty(), "and goes with you when you go offline")


static func _squad_up(t: Node) -> void:
	print("Gate muster: squad up")
	var gate := _gates()[0]
	var social := _service(["ana", "ben", "cy"])
	social.muster_join("ana", gate, 10.0)
	social.muster_join("ben", gate, 11.0)
	var offer := social.muster_offer("ana", 12.0)
	t.check(offer.get("world", "") == gate and (offer.members as Array).size() == 2 and not offer.ready,
			"two at one gate are each offered one squad")
	t.check(social.muster_take("ana", 12.0).ok and social.squad_of("ana") == "",
			"one press takes it; nobody is squadded alone")
	t.check(social.muster_offer("ana", 12.0).ready and not social.muster_offer("ben", 12.0).ready,
			"the offer shows who has taken it")
	var made := social.muster_take("ben", 13.0)
	t.check(made.ok and social.squad_of("ana") != "" and social.squad_of("ana") == social.squad_of("ben")
			and (made.joined as Array).size() == 2, "a second press makes the squad")
	t.check(social.muster_offer("ana", 13.0).is_empty(), "a ring that is one squad offers nothing more")
	social.muster_join("cy", gate, 14.0)
	var three := social.muster_offer("cy", 14.0)
	t.check((three.members as Array).size() == 3 and three.members.filter(func(m: Dictionary) -> bool: return m.ready).size() == 2,
			"someone new at the gate is offered the squad already there")
	social.muster_take("cy", 15.0)
	t.check(social.squad_members("ana").size() == 3 and social.squad_of("cy") == social.squad_of("ana"),
			"and joins it with one press")


static func _rings(t: Node) -> void:
	print("Gate muster: rings")
	var gate := _gates()[0]
	var ids := ["p1", "p2", "p3", "p4", "p5"]
	var social := _service(ids)
	for i in ids.size():
		social.muster_join(ids[i], gate, 10.0 + i)
	var rings := social.muster_rings(gate, 20.0)
	t.check(rings.size() == 2 and rings[0].size() == SocialService.MAX_SQUAD and rings[1] == ["p5"],
			"a squad on offer holds four at most; the fifth waits for the next")
	t.check(social.muster_offer("p5", 20.0).is_empty() and (social.muster_offer("p1", 20.0).members as Array).size() == 4,
			"so the fifth is offered nothing yet")
	# Two squads already made are never merged; a squad counts all its members.
	var squads := _service(["a1", "a2", "b1", "b2", "c1"])
	squads.join_squad("a2", "a1")
	squads.join_squad("b2", "b1")
	squads.muster_join("a1", gate, 10.0)
	squads.muster_join("b1", gate, 11.0)
	squads.muster_join("c1", gate, 12.0)
	var offer := squads.muster_offer("a1", 13.0)
	t.check((offer.members as Array).size() == 3 and offer.members.any(func(m: Dictionary) -> bool: return m.id == "a2")
			and squads.muster_offer("b1", 13.0).get("members", []).size() == 0,
			"a squad brings its members and never meets another squad in one offer")
	squads.muster_take("c1", 14.0)
	squads.muster_take("a1", 14.0)
	t.check(squads.squad_of("c1") == squads.squad_of("a1") and squads.squad_members("a1")[0] == "a1",
			"a lone player joins the squad already in the ring, its leader still leading")


static func _blocked(t: Node) -> void:
	print("Gate muster: blocked players never grouped")
	var gate := _gates()[0]
	var social := _service(["dee", "eve", "fay"])
	social.block("eve", "dee")
	social.muster_join("dee", gate, 10.0)
	social.muster_join("eve", gate, 11.0)
	t.check(social.muster_offer("dee", 12.0).is_empty() and social.muster_offer("eve", 12.0).is_empty(),
			"two players where one blocked the other are never offered a squad together")
	t.check(not social.muster_take("dee", 12.0).ok, "and cannot take one")
	var dee_sees: Array = social.snapshot("dee", 12.0).heading_out
	t.check(dee_sees.size() == 1 and dee_sees[0].people.size() == 1 and dee_sees[0].people[0].id == "dee",
			"nor see each other heading out")
	social.muster_join("fay", gate, 13.0)
	var with_fay: Array = social.muster_offer("fay", 14.0).get("members", [])
	t.check(with_fay.size() == 2 and with_fay[0].id == "dee" and social.muster_offer("eve", 14.0).is_empty(),
			"someone else fills the first ring they fit")
	# A block made inside a squad still keeps the rest out.
	var squad := _service(["gil", "hal", "ivy"])
	squad.join_squad("hal", "gil")
	squad.block("ivy", "hal")
	squad.muster_join("gil", gate, 10.0)
	squad.muster_join("ivy", gate, 11.0)
	t.check(squad.muster_offer("ivy", 12.0).is_empty(), "nor one whose squad holds someone they blocked")


static func _requests(t: Node) -> void:
	print("Gate muster: requests")
	var gate := _gates()[0]
	var social := _service(["ana", "ben"])
	var joined := social.run("muster", "ana", ["join", gate])
	t.check(joined.ok and SocialService.EVERYONE in joined.tell, "listing tells every phone")
	var second := social.run("muster", "ben", ["join", gate])
	t.check(second.ok and (second.notices.get("ana", []) as Array).size() == 1, "whoever was waiting hears that someone came")
	social.run("muster", "ana", ["take", ""])
	var made := social.run("muster", "ben", ["take", ""])
	t.check(made.ok and made.notices.has("ana") and made.notices.has("ben"), "both hear the squad is made")
	t.check(social.snapshot("ana").squad.members.size() == 2 and social.snapshot("ana").muster.world == gate,
			"the phone shows the squad and the gate")
	t.check(social.run("muster", "ana", ["leave", ""]).ok and not social.run("muster", "ana", ["leave", ""]).ok,
			"taking your name off works once")
	t.check(not social.run("muster", "ana", ["nonsense", ""]).ok and not social.run("muster", "ana", [1, 2]).ok,
			"anything else is turned down")


static func _view(t: Node) -> void:
	print("Gate muster: console words")
	var gate := _gates()[0]
	var world := Worlds.get_world(gate)
	t.check(PlazaView.muster_action(gate, {}) == "join" and PlazaView.muster_prompt(gate, {}).contains(world.display_name),
			"an unlisted player's console lists them")
	var listed := {"muster": {"world": gate, "offer": {}}}
	t.check(PlazaView.muster_action(gate, listed) == "leave" and PlazaView.muster_action(_gates()[1], listed) == "join",
			"a listed player's console takes their name off; another gate's moves them")
	var offered := {"muster": {"world": gate, "offer": {"ready": false, "members": [{"name": "Ana"}, {"name": "Ben"}]}}}
	t.check(PlazaView.muster_action(gate, offered) == "take" and PlazaView.muster_prompt(gate, offered).contains("squad of 2"),
			"with a squad on offer the console takes it")
	var people := [{"id": "ana", "name": "Ana"}, {"id": "ben", "name": "Ben"}]
	var text := PlazaView.muster_text(world, people, offered.muster)
	t.check(text.contains("HEADING OUT") and text.contains("Ana") and text.contains("Take the squad"),
			"the screen lists who is heading out and what [F] does")
	var many: Array = []
	for i in PlazaView.MUSTER_NAMES + 3:
		many.append({"id": "p%d" % i, "name": "P%d" % i})
	t.check(PlazaView.muster_text(world, many, {}).contains("and 3 more"), "a long list is cut short")


static func _console(t: Node) -> void:
	print("Gate muster: the consoles")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(Worlds.social_world(), 5)
	await t.frames(2)
	var in_map := func(n: Node) -> bool: return raid.map.is_ancestor_of(n)
	var screens: Array = raid.get_tree().get_nodes_in_group("gate_muster").filter(in_map)
	var consoles: Array = raid.get_tree().get_nodes_in_group("gate_console").filter(in_map)
	t.check(screens.size() == Worlds.raid_worlds().size() and screens.size() == consoles.size(),
			"every open gate's console has a muster screen (%d)" % screens.size())
	var near := true
	for node: Node in screens:
		var id := str(node.get_meta("world_id", ""))
		var label := node.get_node_or_null("Muster") as Label3D
		var console: Node3D = null
		for c: Node3D in consoles:
			if str(c.get_meta("world_id", "")) == id:
				console = c
		near = near and label != null and label.text.contains("Nobody yet") and console != null \
				and (node as Node3D).global_position.distance_to(console.global_position) < 3.0 \
				and NetSession.muster_console_near(raid, id, console.global_position + Vector3(0.85, -1.1, 1.0)) \
				and not NetSession.muster_console_near(raid, id, console.global_position + Vector3(0, 0, 12.0))
	t.check(near, "each screen stands beside its write-up, and only someone at the desk may list there")
	var gate := _gates()[0]
	var view: CanvasLayer = PlazaView.new()
	view.setup(raid, {}, {})
	view.set_social({"heading_out": [{"world": gate, "people": [{"id": "ana", "name": "Ana"}]}],
			"muster": {"world": "", "offer": {}}, "squad": {}})
	var shows := false
	for node: Node in screens:
		if str(node.get_meta("world_id", "")) == gate:
			shows = (node.get_node("Muster") as Label3D).text.contains("Ana")
	t.check(shows, "the screen follows the phone's snapshot")
	view.free()
	raid.queue_free()
	await t.frames(2)


static func _phone(t: Node) -> void:
	print("Gate muster: the phone")
	var gate := _gates()[0]
	var phone = PhoneScript.new()
	var net := NetSession.new()
	phone.net = net
	t.add_child(net)
	t.add_child(phone)
	net.social_state = {"account_id": "ben", "messages": [], "invites": [], "squad": {}, "muted": [], "contacts": [],
		"muster": {"world": "", "offer": {}},
		"heading_out": [{"world": gate, "people": [{"id": "ana", "name": "Ana"}]}]}
	phone.open("contacts")
	var asked: Array[String] = []
	phone.muster_walk_requested.connect(func(id: String) -> void: asked.append(id))
	var join: Button = null
	var stack: Array[Node] = [phone]
	var heading := false
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Label and (node as Label).text == "Heading out now":
			heading = true
		if node is Button and (node as Button).text == "Join":
			join = node
		stack.append_array(node.get_children())
	t.check(heading and join != null, "Contacts has Heading out now, with a Join")
	if join != null:
		join.pressed.emit()
	t.check(asked == [gate], "Join walks you to that gate's console")
	phone.close()
	phone.free()
	net.free()
