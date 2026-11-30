extends RefCounted
## Checks for army contracts (DESIGN.md "Army contracts"): signing on with
## one of Ashfront's armies for a life at a gate outpost's recruiter, that
## army holding fire, the other hunting you, the jobs and their pay, handing
## loot in, betrayal, and what the watch and the owner are told. Called from
## the test runner (`-- --groups army_contract`).

const KIT: Array[String] = ["rifle_scrap", "blade_scrap"]
const Economy := preload("res://core/economy/economy.gd")
const ArmyStanding := preload("res://core/economy/army_standing.gd")
const Accounts := preload("res://core/account/stash_service.gd")


static func run(t: Node) -> void:
	_standing_rules(t)
	_watch_line(t)
	await _contracts(t)


static func _standing_rules(t: Node) -> void:
	print("Army contracts: standing")
	t.check(ArmyStanding.rank_of(0) == 0 and ArmyStanding.rank_of(4) == 1 and ArmyStanding.rank_of(25) == ArmyStanding.CHAMPION,
			"ranks come from the points")
	t.check(ArmyStanding.pay(200, 2) == 240, "a higher rank pays more for each job")
	t.check(ArmyStanding.clean({"legion": 5, "tide": -3, 7: 2, "x": "bad"}) == {"legion": 5}, "a saved standing is cleaned")
	var standing := {"legion": 3}
	var out := ArmyStanding.settle(standing, {"outcome": "died", "standing": {"legion": 2}})
	t.check(standing.legion == 3 and out.ranked.is_empty(), "a death earns no standing")
	out = ArmyStanding.settle(standing, {"outcome": "left", "standing": {"legion": 2}})
	t.check(standing.legion == 5 and out.ranked == [["legion", 1]], "a sign-out keeps it, and says when a rank is reached")
	ArmyStanding.settle(standing, {"outcome": "died", "standing": {"legion": -ArmyStanding.BETRAYAL}})
	t.check(not standing.has("legion"), "a betrayal costs standing however the life ends")
	standing = {"tide": 24}
	out = ArmyStanding.settle(standing, {"outcome": "left", "standing": {"tide": 1},
			"standing_paints": {"tide": "paint_tide"}})
	t.check(out.items == ["paint_tide"], "the top rank earns the army's paint")
	out = ArmyStanding.settle(standing, {"outcome": "left", "standing": {"tide": 1},
			"standing_paints": {"tide": "paint_tide"}}, ["paint_tide"])
	t.check(out.items.is_empty(), "only once")
	# The account keeps it: a server's settle and the local profile alike.
	var account := Accounts.Account.new()
	account.army_standing = {"legion": 11}
	var copy := Accounts.Account.new()
	copy.load_dict(account.to_dict())
	t.check(copy.army_standing == {"legion": 11}, "an account saves its standing")


static func _watch_line(t: Node) -> void:
	print("Army contracts: the watch")
	var p := Actor.new()
	var held: Array[Dictionary] = [{"id": "cull", "title": "Kill 8 enemies", "stat": "kills", "goal": 8, "have": 0}]
	t.check(Hud.with_field_job(held, p).size() == 1, "no army job, the held jobs as they are")
	p.allegiance = "legion"
	p.field_job = {"title": "Kill 6 of the Tide's soldiers", "stat": "kills:tide", "have": 2, "goal": 6}
	var jobs := Hud.with_field_job(held, p)
	t.check(jobs.size() == 2 and str(jobs[0].stat) == "field" and int(jobs[0].have) == 2,
			"an army job comes first, counting its own progress")
	var slot := Hud.contract_slot(jobs, {"kills:tide": 5})
	t.check(str(slot.detail).contains("2/6") and not str(slot.detail).contains("+"),
			"and the tally adds nothing to it on the watch")
	var view := Raid.contract_view(p)
	t.check(int(view.have) == 2 and not view.has("scrip"), "the owner is told the job, not the rewards")
	p.free()


static func _contracts(t: Node) -> void:
	print("Army contracts: signing on, jobs and betrayal")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(Worlds.get_world("ashfront"), 81)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
		bot.global_position = Vector3(600, 0, 600)
	t.check(raid.posts.size() == raid.outposts.size() * 2 and raid.outposts.size() > 0,
			"every gate outpost has a recruiter for each army")
	var armies := {}
	for post in raid.posts:
		armies[post.get("army")] = true
		var outpost_near := raid.outposts.any(func(o: Node3D) -> bool:
			return o.global_position.distance_to(post.global_position) < 13.0)
		t.check(outpost_near, "a recruiter stands inside its outpost's walls")
	t.check(armies.has("legion") and armies.has("tide"), "both armies recruit")

	var me := raid.add_player(KIT, {}, "Hired", "hired")
	await t.frames(3)
	me.protected_left = 0.0
	var spot := raid._stand(Vector3(-150, 0, 40))
	me.global_position = spot
	var legion := _soldier(raid, "Ally", spot + Vector3(10, 0, 0), 21, "legion")
	var tide := _soldier(raid, "Foe", spot + Vector3(-10, 0, 0), 22, "tide")
	var legion_brain := legion.get_node("Brain") as BotBrain
	var tide_brain := tide.get_node("Brain") as BotBrain
	t.check(not legion_brain.friendly(me) and not tide_brain.friendly(me), "before signing, both armies fight you")

	var post: Node3D = raid.posts.filter(func(p: Node3D) -> bool: return p.get("army") == "legion")[0]
	raid.player = me
	t.check(post.call("get_prompt") == "[F] Sign on with the Legion · Hired hand", "the recruiter offers to sign you on")
	post.call("interact", me)
	t.check(me.allegiance == "legion", "using it signs you on with its army")
	t.check(not me.field_job.is_empty() and str(me.field_job.army) == "legion", "with a first job")
	t.check(legion_brain.friendly(me) and not tide_brain.friendly(me), "the Legion counts you as its own, the Tide not")
	var health := me.health.health
	t.check(not Combat.deal(me, DamageInfo.make(30.0, legion, "bullet")) and me.health.health == health,
			"the Legion's rounds never hurt you")
	t.check(Combat.deal(me, DamageInfo.make(5.0, tide, "bullet")), "the Tide's still do")
	var other: Node3D = raid.posts.filter(func(p: Node3D) -> bool: return p.get("army") == "tide")[0]
	other.call("interact", me)
	t.check(me.allegiance == "legion", "you cannot sign with the other army as well")
	t.check(str(other.call("get_prompt")).contains("you work for the Legion"), "its recruiter says so")

	raid._grudge_in = 0.0
	raid._tick_grudges(0.1)
	t.check(float(raid.grudges[me].get("tide", 0.0)) >= raid.world.rival_grudge and me.hunted_by == "tide",
			"the other army hunts a contractor")
	t.check(not raid.grudges[me].has("legion"), "and your own army holds no grudge")

	# A kill job counts as it goes and pays into what you carry.
	me.field_job = {"id": "test_cull", "army": "legion", "title": "Kill 2", "stat": "kills:tide", "goal": 2,
			"have": 0, "scrip": 220, "items": ["upgrade_data"]}
	var scrip := me.scrip
	Combat.deal(tide, DamageInfo.make(99999.0, me, "bullet"))
	t.check(int(me.field_job.get("have", 0)) == 1, "a kill of the other army counts")
	var tide2 := _soldier(raid, "Foe2", spot + Vector3(-12, 0, 4), 23, "tide")
	Combat.deal(tide2, DamageInfo.make(99999.0, me, "bullet"))
	t.check(me.field_job.is_empty() and me.scrip == scrip + 220 + 2 * Economy.KILL_BOUNTY and me.inventory.has_item("upgrade_data"),
			"finished, it pays its scrip and items into what you carry")
	t.check(str(post.call("get_prompt")) == "[F] Take a job from the Legion · Hired hand", "and the recruiter has more work")
	post.call("interact", me)
	t.check(not me.field_job.is_empty() and str(me.field_job.id) != "test_cull", "a new job, not the same one")

	# An officer hunt marks one of the other army's soldiers and rings it on the watch.
	for bot in raid.bots:
		if is_instance_valid(bot) and bot.faction == "tide":
			bot.global_position = spot + Vector3(-120, 0, 30)
	var officer_job: Dictionary = raid.world.army_jobs().filter(func(j: Dictionary) -> bool:
		return j.get("officer", false))[0]
	me.field_job = {"id": "x", "army": "legion", "title": "x", "stat": "officer", "goal": 1, "have": 0,
			"scrip": 380, "items": []}
	t.check(raid._mark_officer(me), "an officer of the other army is marked")
	var officer := instance_from_id(int(me.field_job.officer)) as Actor
	t.check(officer != null and officer.faction == "tide" and officer.get_meta("officer", false)
			and not raid.warlords.has(officer), "a Tide soldier, never a warlord")
	var near: Vector3 = me.field_job.near
	t.check(near.distance_to(officer.global_position) <= Raid.OFFICER_RING and float(me.field_job.ring) == Raid.OFFICER_RING,
			"the ring is near the officer, not on them")
	t.check(Hud.map_marks(raid, me).has("hunt") and Hud.map_targets(raid, me).any(
			func(m: Dictionary) -> bool: return m.title == "Your officer hunt"), "the watch map shows where to look")
	officer.global_position = me.global_position + Vector3(20, 0, 0)
	raid._officer_in = 0.0
	raid._tick_officers(0.1)
	t.check((me.field_job.near as Vector3).distance_to(officer.global_position) < 0.1 and float(me.field_job.ring) < 10.0,
			"close in and the ring closes on the officer")
	t.check(Raid.contract_view(me).has("near"), "the owner is told where to look")
	# Someone else takes the officer down: the hunt moves to a new one.
	officer.health.apply_damage(DamageInfo.make(99999.0, null, "bullet"))
	raid._officer_in = 0.0
	raid._tick_officers(0.1)
	var next := instance_from_id(int(me.field_job.get("officer", 0))) as Actor
	t.check(next != null and next != officer and next.get_meta("officer", false), "a fallen mark is replaced")
	scrip = me.scrip
	Combat.deal(next, DamageInfo.make(99999.0, me, "bullet"))
	t.check(me.field_job.is_empty() and me.scrip >= scrip + 380 and me.inventory.items.count("upgrade_data") >= 1,
			"killing your officer finishes the job")
	t.check(str(officer_job.title).contains("{rival}"), "the job names the other army")

	# A hand-in job takes what it needs out of the pack at a post.
	me.field_job = {"id": "test_cells", "army": "legion", "title": "Hand in 2", "stat": "hand:power_cell",
			"goal": 2, "have": 0, "scrip": 340, "items": []}
	for i in 3:
		me.inventory.add_item("power_cell")
	t.check(str(post.call("get_prompt")).begins_with("[F] Hand in Power Cell ×2"), "the recruiter asks for them")
	scrip = me.scrip
	post.call("interact", me)
	t.check(me.inventory.items.count("power_cell") == 1 and me.field_job.is_empty() and me.scrip == scrip + 340,
			"handing in takes only what the job needs, and pays")

	# Betrayal: a stray round is forgiven, more turns the army on you.
	Combat.deal(legion, DamageInfo.make(10.0, me, "bullet"))
	t.check(me.allegiance == "legion", "one stray round is forgiven")
	Combat.deal(legion, DamageInfo.make(raid.world.betrayal_damage, me, "bullet"))
	t.check(me.allegiance == "" and me.field_job.is_empty(), "past the line it is a betrayal: the contract is torn up")
	t.check(not legion_brain.friendly(me) and is_equal_approx(float(raid.grudges[me]["legion"]), raid.world.grudge_cap),
			"and the Legion fights you with its whole grudge")
	post.call("interact", me)
	t.check(me.allegiance == "", "it will not take you back this life")

	t.check(int(raid.state_for(me).standing_delta.get("legion", 0)) < 0, "a betrayal costs standing")
	var finished := {}
	raid.player_finished.connect(func(_a: Actor, result: Dictionary) -> void: finished.merge(result))

	# A new life starts free of any army.
	Combat.deal(me, DamageInfo.make(99999.0, tide2 if is_instance_valid(tide2) else legion, "bullet"))
	await t.frames(2)
	var again := raid.add_player(KIT, {}, "Hired", "hired")
	await t.frames(2)
	t.check(again.allegiance == "" and again.field_job.is_empty(), "a new life has no army")
	t.check(finished.has("standing") and (finished.standing_paints as Dictionary).get("legion") == "paint_legion",
			"the life's standing travels in the result, with the army's paint")
	t.check(raid.sign_on(again, "legion"), "and may sign on with the army it betrayed last life")
	# Harder jobs wait for a rank; a rank pays more.
	var seen := {}
	for i in 30:
		again.field_job = {}
		raid.give_field_job(again)
		seen[str(again.field_job.id)] = true
	t.check(not seen.has("army_warlord") and not seen.has("army_officer"), "a hired hand gets no warlord or officer job")
	raid.set_standing(again, {"legion": 12})
	raid.player = again
	again.field_job = {}
	t.check(str(raid.posts.filter(func(p: Node3D) -> bool: return p.get("army") == "legion")[0].call("get_prompt")).contains("Veteran"),
			"a recruiter knows your rank")
	t.check(int(again.army_standing.legion) == 12, "the owner's view holds the standing")
	seen.clear()
	for i in 40:
		again.field_job = {}
		raid.give_field_job(again)
		seen[str(again.field_job.id)] = true
		if str(again.field_job.id) == "army_cull":
			t.check(int(again.field_job.scrip) == ArmyStanding.pay(220, 2), "a Veteran is paid more")
	t.check(seen.has("army_warlord"), "a Veteran may be sent after a warlord")
	raid.queue_free()
	await t.frames(2)


## An army soldier wired as the map's own are (`Raid._add_bot`), its brain
## and body still.
static func _soldier(raid: Raid, bot_name: String, at: Vector3, seed_value: int, faction: String) -> Actor:
	var bot := raid.spawn_bot(bot_name, raid._stand(at), seed_value, false, faction, 1)
	if not bot.has_node("Brain"):
		var brain := BotBrain.new()
		brain.name = "Brain"
		brain.seed_value = seed_value
		bot.add_child(brain)
	(bot.get_node("Brain") as BotBrain).set_physics_process(false)
	bot.set_physics_process(false)
	if not bot.health.damaged.is_connected(raid._on_army_hurt):
		bot.health.damaged.connect(raid._on_army_hurt.bind(bot))
	if not bot.died.is_connected(raid._on_actor_died):
		bot.died.connect(raid._on_actor_died)
	return bot
