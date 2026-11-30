extends RefCounted
## Melee bots mix their blade fight by kind and army (docs/systems/bots.md,
## melee.md): a world's "melee_style" scales the ring's guard, parry,
## heavy, feint, kick and dodge chances, and two blades left to fight it
## out guard, parry and swing heavies instead of only trading lights.
## Called from the test runner (`-- --only melee_bot_style` runs just these).

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const DuelBench := preload("res://tests/duel_bench.gd")
const Ashfront := preload("res://worlds/ashfront/world.gd")


static func run(t: Node) -> void:
	print("Melee bot style: guards, parries and heavies by kind and doctrine")
	_check_styles(t)
	await _check_duel(t)


## The style is data: multiplied key by key, read by the brain on top of
## its ring, and the two Ashfront armies fight their blades differently.
static func _check_styles(t: Node) -> void:
	var both := BotBrain.melee_style_of({"guard": 1.5, "heavy": 2.0}, {"heavy": 0.5, "feint": 2.0})
	t.check(is_equal_approx(float(both.get("guard", 0.0)), 1.5) and is_equal_approx(float(both.get("feint", 0.0)), 2.0),
			"a doctrine's and a kind's styles multiply key by key")
	t.check(not both.has("heavy"), "a key that comes out at 1 is left out (%s)" % [both])

	var plain := _brain_with({})
	var styled := _brain_with({"guard": 1.5, "parry": 2.0, "heavy": 2.0, "feint": 2.0, "kick": 2.0, "dodge": 2.0})
	t.check(styled.guard_skill > plain.guard_skill and styled.parry_share > plain.parry_share,
			"a style raises how often a bot guards and parries (%.2f / %.2f)" % [styled.guard_skill, styled.parry_share])
	t.check(styled.heavy_share > plain.heavy_share and styled.heavy_vs_guard > plain.heavy_vs_guard,
			"and how often it holds a heavy")
	t.check(styled.feint_chance > plain.feint_chance and styled.heavy_feint_chance > plain.heavy_feint_chance
			and styled.kick_chance > plain.kick_chance and styled.melee_dodge_chance > plain.melee_dodge_chance,
			"and its feints, kicks and dodges")
	t.check(styled.guard_skill <= 0.9, "a bot never reads every swing")
	for brain: BotBrain in [plain, styled]:
		brain.get_parent().free()
	var outer := BotBrain.new()
	outer.feint_chance = BotBrain.RING_FEINT[0]
	outer._take_melee_style({"feint": 3.0})
	t.check(outer.feint_chance == 0.0, "a style never makes the outer ring feint, which the design keeps for further in")
	outer.free()

	var legion: Dictionary = Ashfront.DOCTRINE["legion"]["melee"]
	var tide: Dictionary = Ashfront.DOCTRINE["tide"]["melee"]
	t.check(float(legion["guard"]) > float(tide["guard"]) and float(legion["parry"]) > float(tide["parry"]),
			"the Legion's blades guard and parry more than the Tide's")
	t.check(float(tide["heavy"]) > float(legion["heavy"]) and float(tide["feint"]) > float(legion["feint"]),
			"the Tide's swing heavies and feint more")
	var heavy: Dictionary = Ashfront.MELEE_KIND_STYLE["heavy"]
	var runner: Dictionary = Ashfront.MELEE_KIND_STYLE["runner"]
	t.check(float(heavy["heavy"]) > 1.0 and float(runner["feint"]) > 1.0 and float(runner["heavy"]) < 1.0,
			"a heavy leans on heavies, a runner on feints")

	# Ashfront's bots carry it: a Tide heavy gets both its army's and its kind's.
	var world := Worlds.get_world("ashfront")
	var found := false
	for i in 400:
		var bot := Actor.new()
		bot.faction = "tide"
		bot.set_meta("zone", 2)
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		world.equip_bot(bot, rng)
		if str(bot.get_meta("kind", "")) == "heavy":
			var style: Dictionary = bot.get_meta("melee_style", {})
			found = true
			t.check(is_equal_approx(float(style.get("heavy", 0.0)), float(tide["heavy"]) * float(heavy["heavy"])),
					"a Tide heavy's style is its army's times its kind's (%s)" % [style])
			bot.free()
			break
		bot.free()
	t.check(found, "a Tide heavy was rolled to check")


static func _brain_with(style: Dictionary) -> BotBrain:
	var bot := Actor.new()
	bot.set_meta("zone", 1)
	if not style.is_empty():
		bot.set_meta("melee_style", style)
	var brain := BotBrain.new()
	bot.add_child(brain)
	brain.actor = bot
	# Only what `_ready` reads off the metas, without a tree.
	var ring := 1
	brain.heavy_share = BotBrain.RING_HEAVY[ring]
	brain.feint_chance = BotBrain.RING_FEINT[ring]
	brain.kick_chance = BotBrain.RING_KICK[ring]
	brain.heavy_feint_chance = BotBrain.RING_HEAVY_FEINT[ring]
	brain.melee_dodge_chance = BotBrain.RING_DODGE[ring]
	brain._take_melee_style(style)
	return brain


## Two blades fight it out on open ground, as `--melee-duel-only` films
## them: an enemy of the Tide against a bot that plays like a person. Both
## guard, there are parries, and heavies are held, not only lights.
static func _check_duel(t: Node) -> void:
	var field = DuelBench.Field.new()
	field.source = Worlds.get_world("ashfront")
	field.rows = 1
	var raid := Raid.new()
	t.add_child(raid)
	raid.far_detail_step = 1
	raid.start_server(field, 7)
	await t.frames(5)
	var centre := Vector3(40, 0.1, 40)
	var fighters: Array[Actor] = []
	var tally: Array[Dictionary] = []
	for side in 2:
		# Both from the middle ring, where heavies, feints and kicks start.
		var bot := raid.spawn_bot("Duelist%d" % side, centre + Vector3(0, 0, -3.0 if side == 0 else 3.0),
				7 + side, false, ["ref", "tide"][side], 1)
		var brain := BotBrain.new()
		brain.name = "Brain"
		brain.seed_value = 7 + side
		brain.skill_range = Vector2(0.5, 0.5)
		brain.uses_kit = side == 0
		brain.patrol_radius = 2.0
		bot.add_child(brain)
		var to := centre - bot.global_position
		bot.cmd.yaw = atan2(-to.x, -to.z)
		await t.frames(2)
		for w in bot.weapons:
			if w.visual:
				w.visual.queue_free()
			w.queue_free()
		bot.weapons.clear()
		bot.equip_weapon(Arsenal._make("blade_scrap"))
		bot.active_weapon_index = 0
		bot.health.max_health = 5000.0
		bot.health.health = 5000.0
		bot.protected_left = 0.0
		fighters.append(bot)
		var counts := {"guard": 0, "heavy": 0, "light": 0, "parry": 0}
		tally.append(counts)
		var held := bot.get_active_weapon() as MeleeWeapon
		held.parried_hit.connect(func(info: DamageInfo) -> void:
			if info.kind == "melee":
				counts["parry"] += 1)
	var last := ["", ""]
	for tick in 60 * 40:
		for i in 2:
			var f := fighters[i]
			f.thin(1)
			var blade := f.get_active_weapon() as MeleeWeapon
			var doing := ""
			if blade.is_blocking():
				doing = "guard"
			elif blade.is_winding_up() and blade._windup_kind in ["light", "heavy"]:
				doing = blade._windup_kind
			# Count each guard and swing once, as it starts.
			if doing != "" and doing != last[i]:
				tally[i][doing] += 1
			last[i] = doing
		await t.frames(1)
	print("  duel over 40 s: person-like %s, Tide blade %s" % [tally[0], tally[1]])
	for i in 2:
		var who: String = ["the person-like bot", "the Tide's blade"][i]
		t.check(tally[i]["guard"] >= 2, "%s raises its guard to meet swings (%d)" % [who, tally[i]["guard"]])
		t.check(tally[i]["heavy"] >= 1, "%s holds a heavy now and then (%d)" % [who, tally[i]["heavy"]])
	t.check(tally[0]["light"] + tally[1]["light"] > tally[0]["heavy"] + tally[1]["heavy"],
			"lights are still the most of the swings")
	t.check(tally[0]["parry"] + tally[1]["parry"] >= 1, "a swing is parried (%d)" % (tally[0]["parry"] + tally[1]["parry"]))
	raid.queue_free()
	await t.frames(2)
