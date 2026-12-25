extends RefCounted
## The `online_spar` checks: a bout in the sparring ring of a shared base,
## on a real server (docs/systems/home-base.md "The ring"). The server keeps
## the card, passes a fighter's presses and blows to the others in the room
## and nobody else, and gives up the corner of someone whose connection goes.
## How two games play a bout is `base_spar_bout_tests.gd`.

const NET_ACCOUNTS := "user://test_accounts_net"
const SparFight := preload("res://core/base/spar_fight.gd")


static func run(t: Node) -> void:
	print("Online: a bout in a shared base")
	t._wipe_dir(NET_ACCOUNTS)
	var port := 24947
	var pid: int = t._start_server(port, ["--bots", "0"])
	var ana: NetSession = await t._sign_in("Ana", port)
	var ben: NetSession = await t._sign_in("Ben", port)
	t.check(ana != null and ben != null, "two players sign in")
	if ana == null or ben == null:
		for session: NetSession in [ana, ben]:
			await t._leave(session)
		OS.kill(pid)
		return
	var cards := {}
	ana.spar_card_changed.connect(func(card: Dictionary) -> void: cards["ana"] = card)
	ben.spar_card_changed.connect(func(card: Dictionary) -> void: cards["ben"] = card)
	ben.spar("take", 1)
	ana.open_base_room(false)
	await t._wait_until(func() -> bool: return cards.has("ana"), 240)
	t.check(cards.has("ana") and cards["ana"]["fighters"] == ["", ""] and not cards.has("ben"),
			"the ring's card comes with the base, empty, and nobody outside it takes a corner")
	var visits: Array = []
	ben.base_visit_requested.connect(func(owner: String, _s: Array, _l: Dictionary, _u: Array, _p: Dictionary) -> void:
		visits.append(owner))
	ana.send_invite("ben", "base")
	await t._wait_until(func() -> bool: return not ben.social_state.get("invites", []).is_empty(), 240)
	var invites: Array = ben.social_state.get("invites", [])
	if not invites.is_empty():
		ben.answer_invite(int(invites[0].id), true)
	await t._wait_until(func() -> bool: return not visits.is_empty(), 240)
	ana.spar("goal", 1)
	ana.spar("take", 0)
	ben.open_base_room(true)
	await t._wait_until(func() -> bool: return cards.has("ben") and cards["ben"]["fighters"][0] == "ana", 240)
	t.check(cards.has("ben") and cards["ben"]["names"][0] == "Ana" and cards["ben"]["goal"] == 1,
			"someone who walks in sees who is waiting in a corner")

	# Before the bout nothing of a fight is passed on.
	var got := {"reports": [], "hits": []}
	ben.spar_report_received.connect(func(id: String, packet: PackedByteArray, state: Array) -> void:
		got["reports"].append([id, packet, state]))
	ana.spar_hit_received.connect(func(hit: Array) -> void: got["hits"].append(hit))
	var press := ActorCommand.new()
	press.primary_pressed = true
	var packet := NetSession.pack_inputs([[1, press.to_array(), 0]])
	var state := [Vector3(900, 0.1, 2), Vector3.ZERO, 80.0, 25.0, 100.0, 0.0, "blade_scrap", 1]
	ana.send_spar_report(packet, state)
	ben.send_spar_hit([12.0, "melee", false, false, 0.0])
	await t.frames(30)
	t.check(got["reports"].is_empty() and got["hits"].is_empty(), "no blow is passed on before the bout")

	ben.spar("take", 1)
	await t._wait_until(func() -> bool: return cards["ana"]["round"] == 1 and cards["ben"]["round"] == 1, 240)
	t.check(cards["ana"]["round"] == 1 and cards["ana"]["names"] == ["Ana", "Ben"], "the second corner starts it for both")
	for i in 20:
		ana.send_spar_report(packet, state)
		await t.frames(3)
		if not got["reports"].is_empty():
			break
	ben.send_spar_hit([12.0, "melee", true, false, 9.0])
	await t._wait_until(func() -> bool: return not got["hits"].is_empty(), 240)
	var played := ActorCommand.new()
	if not got["reports"].is_empty():
		played.apply_array(NetSession.unpack_inputs(got["reports"][0][1])[0][1])
	t.check(not got["reports"].is_empty() and got["reports"][0][0] == "ana" and played.primary_pressed
			and got["reports"][0][2][0].x == HomeBase.GUEST_REACH, "her presses reach him, held to the base")
	t.check(not got["hits"].is_empty() and got["hits"][0][2] and got["hits"][0][4] <= 1.5, "what came of her blow reaches her")
	var before := got["reports"].size() as int
	ana.send_spar_report(PackedByteArray([1, 2, 3]), state)
	ana.send_spar_report(packet, [1, 2])
	await t.frames(30)
	t.check(got["reports"].size() == before, "a malformed report goes nowhere")

	ben.spar("beaten", 1)
	await t._wait_until(func() -> bool: return not (cards["ana"]["last"] as Dictionary).is_empty(), 240)
	t.check(cards["ana"]["round"] == 0 and cards["ana"]["last"].get("winner", -1) == 0 and cards["ana"]["last"]["score"] == [1, 0],
			"beaten in the round it is fought to, he loses the bout and the ring is free")

	# A connection that goes gives up the corner.
	ana.spar("take", 0)
	ben.spar("take", 1)
	await t._wait_until(func() -> bool: return cards["ana"]["round"] == 1, 240)
	await t._leave(ben)
	await t._wait_until(func() -> bool: return cards["ana"]["round"] == 0, 300)
	t.check(cards["ana"]["round"] == 0 and cards["ana"]["last"]["left"] and cards["ana"]["last"]["winner"] == 0,
			"someone whose connection drops gives up the bout")
	await t._leave(ana)
	OS.kill(pid)
	await t.frames(30)
