extends RefCounted
## Checks for bouts in the base's sparring ring (docs/systems/home-base.md
## "The ring"): the card's rules (`SparBout`), a bout with the partner at
## each level, and two people's games playing one bout with each other over a
## slow, lossy wire, with the server's card between them
## (`-- --groups base_spar_bout`). On a real server: `online_spar_tests.gd`.

const SparRoom := preload("res://core/base/spar_room.gd")
const SparBout := SparRoom.SparBout
const SparBrain := SparRoom.SparBrain
const SparFight := SparRoom.SparFight
const Sparring := SparRoom.Sparring
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const KIT := {"primary": "rifle_carbine", "melee": "blade_scrap"}


static func run(t: Node) -> void:
	print("Home base: bouts in the sparring ring")
	_card(t)
	_wire(t)
	await _partner(t)
	await _two(t)


static func _card(t: Node) -> void:
	var bout := SparBout.new()
	t.check(bout.take("ana", "Ana", 0) and not bout.is_on() and not bout.take("ben", "Ben", 0), "a corner is held by one")
	t.check(bout.take("ana", "Ana", 1) and bout.fighters == (["", "ana"] as Array[String]), "who changes corner leaves the first")
	t.check(bout.set_goal(1) and not bout.set_goal(4) and bout.set_goal(3), "a bout is to 1, 3 or 5")
	t.check(bout.take("ben", "Ben", 0) and bout.is_on() and bout.round_now == 1, "both corners held starts it")
	t.check(not bout.set_goal(5) and not bout.take("cy", "Cy", 0), "nothing about it changes once it is on")
	t.check(bout.beaten("ana", 1) and bout.score == ([1, 0] as Array[int]) and bout.round_now == 2, "beaten gives the other the round")
	t.check(not bout.beaten("ben", 1) and not bout.beaten("cy", 2), "a round is scored once, and only by a fighter")
	bout.beaten("ana", 2)
	bout.beaten("ana", 3)
	t.check(not bout.is_on() and bout.last["winner"] == 0 and bout.last["score"] == [3, 0] and bout.corner_of("ana") < 0,
			"three rounds win it, and the ring is free")
	bout.take("ana", "Ana", 0)
	bout.take("ben", "Ben", 1)
	t.check(bout.leave("ana") and bout.last["left"] and bout.last["winner"] == 1, "who walks out loses it")
	t.check(SparRoom.result_words(bout.last) == "Ben won  0 : 0\nAna left the ring", "and the board says so")


static func _wire(t: Node) -> void:
	var bout := SparBout.new()
	bout.take("ana", "Ana", 0)
	t.check(SparBout.clean(bout.view()) == bout.view(), "a card comes off the wire as it went on")
	for bad: Variant in [null, 4, {"fighters": 3, "round": "x", "score": [1], "goal": 99, "last": {"names": 2}}, {"round": 5}]:
		var card := SparBout.clean(bad)
		t.check(card["round"] == 0 and card["goal"] == 3 and card["last"].is_empty(), "a malformed card is an empty ring (%s)" % [bad])
	var inputs := [[7, ActorCommand.new().to_array(), 0]]
	var state := [Vector3(1e6, 0, 0), Vector3(0, 0, 1e5), 50.0, INF, -4.0, 0.0, "blade_scrap", 7]
	var clean := SparFight.clean_report(NetSession.pack_inputs(inputs), state)
	t.check(clean.size() == 2 and clean[1][0].x == HomeBase.GUEST_REACH and clean[1][1].length() <= HomeBase.GUEST_TOP_SPEED + 0.01
			and clean[1][3] == 0.0 and clean[1][4] == 0.0, "a report is held to what a body can do")
	t.check(SparFight.clean_report(PackedByteArray([1, 2]), state).is_empty() and SparFight.clean_report(NetSession.pack_inputs(inputs), [1]).is_empty()
			and SparFight.clean_hit([1, 2]).is_empty(), "a malformed one is dropped")
	var echo := SparFight.Echo.new()
	var press := ActorCommand.new()
	press.primary_pressed = true
	press.ability_pressed = true
	var sent := []
	for i in 6:
		sent.append([i, (press if i == 2 else ActorCommand.new()).to_array(), 0])
	echo.take(sent.slice(0, 4), state)
	echo.take(sent, state)
	var pressed := 0
	var used := 0
	var cmd := ActorCommand.new()
	for i in 12:
		echo.step(cmd)
		pressed += int(cmd.primary_pressed)
		used += int(cmd.ability_pressed)
	t.check(pressed == 1 and used == 0, "an input repeated for safety is played once, and only the fight is played")
	sent.clear()
	for i in range(6, 40):
		sent.append([i, (press if i == 9 else ActorCommand.new()).to_array(), 0])
	echo.take(sent, state)
	echo.step(cmd)
	t.check(cmd.primary_pressed and echo.queue.size() <= echo.most, "a late bunch is caught up with, and no press in it is lost")


static func _base(t: Node, at := Vector3.ZERO) -> HomeBase:
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine", "blade_scrap"], KIT, BaseUpgrades.full())
	base.position = at
	t.add_child(base)
	await t.frames(4)
	return base


static func _plate(room: SparRoom, called: String) -> SparRoom.Plate:
	return room.plates.filter(func(p: SparRoom.Plate) -> bool: return p.name == "SparPlate_" + called)[0]


static func _partner(t: Node) -> void:
	var base := await _base(t)
	var room := base.spar
	var me := base.player
	me.global_position = base.to_global(base.spar_middle() + Vector3(-2.0, 0.1, 0))
	await t.frames(3)
	_plate(room, "goal_1").interact(me)
	_plate(room, "master").interact(me)
	t.check(room.goal == 1 and room.level == "master", "the plates pick the level and what it is fought to")
	_plate(room, "bout").interact(me)
	await t.frames(3)
	t.check(room.fight.is_on() and room._has_partner() and room.in_bout(me) and me.blades_only
			and not room.fight.live, "a bout calls the partner in, and waits for the count")
	Combat.deal(me, DamageInfo.make(20.0, room.partner, "melee", me.global_position))
	t.check(me.health.health == me.health.max_health, "nobody is hurt during the count")
	t.check(room.caller.text == "3", "which hangs over its head (%s)" % room.caller.text)
	await t._wait_until(func() -> bool: return room.fight.live, 300)
	t.check(room.fight.live and me.get_active_weapon() is MeleeWeapon and room.partner.get_active_weapon() is MeleeWeapon,
			"then both have a blade out and it is on")
	var guest := base.add_guest("g1", "Bo", ["blade_scrap"] as Array[String])
	t.check(not Combat.deal(guest, DamageInfo.make(30.0, room.partner, "melee", guest.global_position))
			and not Combat.deal(guest, DamageInfo.make(30.0, me, "melee", guest.global_position)), "a guest at the ringside is never hurt")
	base.remove_guest("g1")
	# Standing there, it comes and beats you.
	await t._wait_until(func() -> bool: return not room.fight.is_on(), 60 * 40)
	t.check(not room.fight.is_on() and not me.is_dead and room.board.text.begins_with("The partner won"),
			"it fights: left standing you lose the round and the bout, and live (%s)" % room.board.text)
	await t.frames(3)
	t.check(me.health.health == me.health.max_health and me.health.min_health == 0.0 and not me.blades_only, "and are whole again")
	# Rounds: the score is kept, and winning is yours too.
	_plate(room, "goal_3").interact(me)
	_plate(room, "rookie").interact(me)
	_plate(room, "bout").interact(me)
	for i in 3:
		await t._wait_until(func() -> bool: return room.fight.live, 60 * 8)
		Combat.deal(room.partner, DamageInfo.make(9999.0, me, "melee", room.partner.global_position))
		await t.frames(2)
		if i == 0:
			t.check(room.fight.is_on() and room.fight.card["score"] == [1, 0] and room.partner.knocked_left > 0.0 and not room.partner.is_dead,
					"a round won puts it down, not dead, and the next follows (%s)" % [room.fight.card["score"]])
	t.check(not room.fight.is_on() and room.board.text.begins_with("You won  3 : 0"), "three win the bout (%s)" % room.board.text)
	_plate(room, "bout").interact(me)
	await t.frames(5)
	me.global_position = base.to_global(base.spawn_point)
	await t.frames(4)
	t.check(not room.fight.is_on() and room.partner == null and not me.blades_only, "walking out gives it up, and the partner goes")
	t.check(room.posts[0].get_prompt().contains("online"), "alone, a corner says how to spar a friend")
	base.queue_free()
	await t.frames(2)


## Two games side by side, each with a base of its own, its own player and
## the other as a guest, joined by a wire that is late and loses packets.
class Wire:
	extends RefCounted

	var bases := {}
	var bout := SparBout.new()
	var late := 5
	var lose := 0.0
	var tick := 0
	var mail: Array = []
	var hits: Array = []
	var rng := RandomNumberGenerator.new()

	func join(id: String, base: HomeBase) -> void:
		bases[id] = base
		base.my_id = id
		base.spar_online = true
		base.spar_asked.connect(func(op: String, value: int) -> void:
			var changed := false
			match op:
				"take": changed = bout.take(id, id.capitalize(), value)
				"leave": changed = bout.leave(id)
				"goal": changed = bout.set_goal(value)
				"beaten": changed = bout.beaten(id, value)
			if changed:
				for other: String in bases:
					send(other, "card", [bout.view()]))
		base.spar_reported.connect(func(packet: PackedByteArray, state: Array) -> void:
			for other: String in bases:
				if other != id and rng.randf() >= lose:
					send(other, "report", [id, packet, state]))
		base.spar_struck.connect(func(hit: Array) -> void:
			hits.append([id, hit])
			for other: String in bases:
				if other != id:
					send(other, "hit", [hit]))

	func send(to: String, what: String, data: Array) -> void:
		mail.append([tick + late, to, what, data])

	func step() -> void:
		tick += 1
		while not mail.is_empty() and int(mail[0][0]) <= tick:
			var letter: Array = mail.pop_front()
			var base: HomeBase = bases[letter[1]]
			match letter[2]:
				"card": base.take_spar_card(letter[3][0])
				"report": base.spar.fight.callv("take_report", letter[3])
				"hit": base.spar.fight.callv("take_hit", letter[3])


static func _two(t: Node) -> void:
	var a := await _base(t)
	var b := await _base(t, Vector3(0, 0, 600))
	b.read_only = true
	b.wear = KIT
	var kit := HomeBase.worn_kit(KIT)
	var wire := Wire.new()
	wire.rng.seed = 4
	wire.lose = 0.15
	wire.join("ana", a)
	wire.join("ben", b)
	var ben_in_a := a.add_guest("ben", "Ben", kit)
	var ana_in_b := b.add_guest("ana", "Ana", kit)
	var ana := a.player
	var ben := b.player
	ana.global_position = a.to_global(a.spar.corner_at(0) + Vector3(1.0, 0.1, -1.0))
	ben.global_position = b.to_global(b.spar.corner_at(1) + Vector3(-1.0, 0.1, 1.0))
	ben_in_a.position = b.to_local(ben.global_position)
	ana_in_b.position = a.to_local(ana.global_position)
	await t.frames(3)
	a.spar.posts[0].interact(ana)
	await _run(t, wire, 12)
	t.check(b.spar_waiting() == "Ana" and b.spar.board.text.begins_with("Ana wants a bout")
			and b.spar.posts[0].word.text == "ANA", "one takes a corner, and the other's game says so")
	t.check(not a.spar.fight.is_on(), "nothing starts until both are held")
	a.spar.start_bout()
	t.check(a.spar.partner == null, "the partner stays out of a ring that is taken")
	b.spar.posts[1].interact(ben)
	await _run(t, wire, 12)
	t.check(a.spar.fight.is_on() and b.spar.fight.is_on() and a.spar.fight.foe() == ben_in_a and b.spar.fight.foe() == ana_in_b,
			"the other corner starts the bout in both games, for a visitor too")
	for i in 400:
		if a.spar.fight.live and b.spar.fight.live:
			break
		await _run(t, wire, 1)
	t.check(a.spar.fight.live and b.spar.fight.live, "both count down to it")
	# Face to face, each sees the other where they stand, blade in hand.
	ana.global_position = a.to_global(a.spar_middle() + Vector3(-0.8, 0.05, 0))
	ben.global_position = b.to_global(b.spar_middle() + Vector3(0.8, 0.05, 0))
	ana.cmd.yaw = -PI / 2.0
	ben.cmd.yaw = PI / 2.0
	await _run(t, wire, 60)
	t.check(ben_in_a.position.distance_to(b.to_local(ben.global_position)) < 0.35 and ben_in_a.get_active_weapon() is MeleeWeapon
			and (ben_in_a.get_active_weapon() as MeleeWeapon).item_id == "blade_scrap", "each game shows the other where they are, their own blade out")
	# Ana's light meets Ben, who does nothing: his game says what it cost.
	var marks := []
	ana.hit_confirmed.connect(func(target: Actor, info: DamageInfo, _l: bool) -> void: marks.append([target, info.amount, info.parried]))
	var full := ben.health.health + ben.health.armor
	await _light(t, wire, ana)
	var cost := full - ben.health.health - ben.health.armor
	t.check(cost > 5.0 and marks.size() == 1 and marks[0][0] == ben_in_a and marks[0][1] > 0.0,
			"a cut lands once, on the one it met, and is marked for who struck it (%.1f, %d)" % [cost, marks.size()])
	t.check(absf(ben_in_a.health.health + ben_in_a.health.armor - ben.health.health - ben.health.armor) < 1.0, "and both games agree what is left")
	t.check(ana.health.health == ana.health.max_health, "it costs nobody else anything")
	# Ben raises his guard as he sees it come: a parry, by what he saw.
	await _apart(t, wire, a, b)
	marks.clear()
	var before := ben.health.health + ben.health.armor
	var blade := ana_in_b.get_active_weapon() as MeleeWeapon
	ana.cmd.primary_pressed = true
	ana.cmd.primary = true
	await _run(t, wire, 1)
	ana.cmd.primary_pressed = false
	ana.cmd.primary = false
	var staggered := 0.0
	for i in 90:
		ben.cmd.secondary = blade.is_winding_up() and blade.windup_left() < 0.1 or (ben.cmd.secondary and blade.is_winding_up())
		await _run(t, wire, 1)
		staggered = maxf(staggered, ana.stagger_left)
	ben.cmd.secondary = false
	t.check(marks.size() == 1 and marks[0][2] and staggered > 0.3 and ben.health.health + ben.health.armor == before,
			"a guard raised as he saw the cut come is a parry, and it staggers her in her own game (%s, %.2f)" % [marks, staggered])
	# Beaten: down in both games, the round scored once, and both whole for the next.
	Combat.deal(ben, DamageInfo.make(9999.0, ana_in_b, "melee", ben.global_position))
	await _run(t, wire, 14)
	t.check(wire.bout.score == ([1, 0] as Array[int]) and not ben.is_dead and ben.knocked_left > 0.0 and ben_in_a.knocked_left > 0.0,
			"beaten, he goes down in both games and she has the round (%s, %.2f, %.2f, %.0f)" % [wire.bout.score, ben.knocked_left, ben_in_a.knocked_left, ben_in_a.health.health])
	for i in 600:
		if a.spar.fight.live and b.spar.fight.live:
			break
		await _run(t, wire, 1)
	t.check(wire.bout.round_now == 2 and ben.health.health == ben.health.max_health, "round two starts with both whole again")
	# Walking out hands her the bout, and nothing of it is left behind.
	ben.global_position = b.to_global(b.spawn_point)
	await _run(t, wire, 20)
	t.check(not a.spar.fight.is_on() and not b.spar.fight.is_on() and wire.bout.last["left"]
			and a.spar.board.text.begins_with("Ana won"), "walking out gives her the bout (%s)" % a.spar.board.text)
	t.check(ben_in_a.weapons_locked and not ana.blades_only and ana.health.min_health == 0.0
			and not Combat.deal(ana, DamageInfo.make(30.0, ben_in_a, "melee", ana.global_position)), "and nobody can hurt anybody any more")
	a.queue_free()
	b.queue_free()
	await t.frames(2)


static func _run(t: Node, wire: Wire, ticks: int) -> void:
	for i in ticks:
		wire.step()
		await t.frames(1)


static func _light(t: Node, wire: Wire, who: Actor) -> void:
	who.cmd.primary_pressed = true
	who.cmd.primary = true
	await _run(t, wire, 1)
	who.cmd.primary_pressed = false
	who.cmd.primary = false
	await _run(t, wire, 70)


static func _apart(t: Node, wire: Wire, a: HomeBase, b: HomeBase) -> void:
	await _run(t, wire, 60)
	a.player.global_position = a.to_global(a.spar_middle() + Vector3(-0.8, 0.05, 0))
	b.player.global_position = b.to_global(b.spar_middle() + Vector3(0.8, 0.05, 0))
	await _run(t, wire, 40)
