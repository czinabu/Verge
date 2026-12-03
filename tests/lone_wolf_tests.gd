extends RefCounted
## Checks for lone-wolf jobs (docs/solo-and-community.md 1.4): one daily a
## day that counts only a life lived with no squad, and the raid telling a
## life lived alone from one with a squadmate in the world. Called from the
## test runner (`-- --groups lone_wolf`).

const Contracts := preload("res://core/economy/contracts.gd")
const PlazaLocals := preload("res://core/social/plaza_locals.gd")
const Onboarding := preload("res://core/progression/onboarding.gd")
const KIT: Array[String] = ["rifle_scrap", "blade_scrap"]
## A Wednesday, like the contract tests'.
const DAY := 20404


static func run(t: Node) -> void:
	_board(t)
	_advice(t)
	await _raid(t)


## A player going alone is told how (docs/solo-and-community.md 1.2): by
## Marlo at the gates, Dusk's rumours and the tour's last message.
static func _advice(t: Node) -> void:
	print("Lone wolf: advice for going alone")
	t.check(PlazaLocals.dispatch_lines({}).any(func(line: String) -> bool: return line.begins_with("Going in alone?")),
			"Marlo says where to start alone")
	t.check(PlazaLocals.rumours({}).any(func(line: String) -> bool: return line.contains("lone ones")),
			"Dusk has a word for the lone ones")
	var done := Onboarding.fill(Onboarding.DONE_MESSAGE, Onboarding.names())
	t.check(done.contains("going in alone") and not done.contains("{"), "the tour ends with a way in alone (%s)" % done)


static func _board(t: Node) -> void:
	print("Lone wolf: the board")
	var lone := Contracts.ids("daily", "", true)
	t.check(lone.size() >= 3 and lone.all(func(id: String) -> bool: return Contracts.job(id).kind == "daily"),
			"there are lone-wolf dailies (%s)" % ", ".join(lone))
	t.check(not Contracts.ids("daily").any(func(id: String) -> bool: return id in lone),
			"they stay out of the plain dailies")
	var offers := Contracts.offers_for(DAY)
	var on_board := offers.filter(func(id: String) -> bool: return id in lone)
	t.check(on_board.size() == Contracts.LONE_OFFERS, "the board offers one a day")
	t.check(Contracts.job("lone_haul").scrip > Contracts.job("haul").scrip,
			"a lone-wolf job pays more than the plain daily like it")

	var state := Contracts.clean(null, DAY)
	state.offers = ["lone_cull", "cull"]
	Contracts.take(state, "lone_cull", DAY)
	Contracts.take(state, "cull", DAY)
	Contracts.settle(state, {"outcome": "left", "tally": {"kills": 4}, "alone": false}, DAY)
	var lone_have: int = state.active.filter(func(e: Dictionary) -> bool: return e.id == "lone_cull")[0].have
	var plain_have: int = state.active.filter(func(e: Dictionary) -> bool: return e.id == "cull")[0].have
	t.check(lone_have == 0 and plain_have == 4, "a life with a squad counts toward the plain job only")
	var done := Contracts.settle(state, {"outcome": "left", "tally": {"kills": 6}, "alone": true}, DAY)
	t.check(done.scrip >= Contracts.job("lone_cull").scrip and "lone_cull" in state.done,
			"a life alone finishes the lone-wolf job")
	Contracts.reroll(state, DAY)
	t.check(state.offers.filter(func(id: String) -> bool: return id in lone).size() == Contracts.LONE_OFFERS,
			"a reroll keeps one on the board")


static func _raid(t: Node) -> void:
	print("Lone wolf: alone or squadded in the raid")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(Worlds.get_world("ashfront"), 81)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	var results := {}
	raid.player_finished.connect(func(a: Actor, r: Dictionary) -> void: results[a] = r)
	var ana := raid.add_player(KIT, {}, "Ana", "ana")
	var ben := raid.add_player(KIT, {}, "Ben", "ben")
	var cy := raid.add_player(KIT, {}, "Cy", "cy")
	var dee := raid.add_player(KIT, {}, "Dee", "dee")
	await t.frames(3)
	raid.set_squad("ana", "party:7")
	t.check(not raid.state_for(ana).squadded, "a squad of one in the world is still alone")
	raid.set_squad("ben", "party:7")
	t.check(raid.state_for(ana).squadded and raid.state_for(ben).squadded,
			"a squadmate in the same world makes both squadded")
	raid.set_squad("cy", "clan_9")
	raid.set_squad("dee", "clan_9")
	t.check(not raid.state_for(cy).squadded and not raid.state_for(dee).squadded,
			"a shared clan is not a squad")
	raid.set_squad("ben", "")
	t.check(raid.state_for(ana).squadded, "leaving the squad later does not make a life alone again")
	raid.abandon(ana)
	raid.abandon(cy)
	await t.frames(3)
	t.check(results.has(ana) and not bool(results[ana].get("alone", true)), "the result says the life was not alone")
	t.check(results.has(cy) and bool(results[cy].get("alone", false)), "and says when it was")
	var eve := raid.add_player(KIT, {}, "Eve", "eve")
	raid.set_squad("eve", "party:7")
	raid.set_squad("ben", "party:7")
	await t.frames(2)
	t.check(raid.state_for(eve).squadded, "joining a squadmate already here counts")
	raid.queue_free()
	await t.frames(2)
