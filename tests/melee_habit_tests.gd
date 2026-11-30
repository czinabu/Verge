extends RefCounted
## A melee bot learns its foe's habits (`BotBrain.habit_share`,
## `habit_gain`): the same swing over and over is read and parried more
## often, a mixed attack falls back to the bot's own skill, and a new foe
## starts fresh. Called from the test runner (`-- --groups melee_habit`
## runs just these).


static func run(t: Node) -> void:
	print("Melee habits: a bot reads the swing you keep throwing")
	var brain := BotBrain.new()
	t.check(is_zero_approx(brain.habit_share("heavy")), "nothing is a habit before the foe has swung")
	for i in brain.habit_memory:
		brain._note_swing("heavy")
	t.check(is_equal_approx(brain.habit_share("heavy"), 1.0), "heavy after heavy is a habit")
	t.check(is_zero_approx(brain.habit_share("light")), "and a light then is a surprise")
	brain._note_swing("light")
	brain._note_swing("light")
	t.check(is_zero_approx(brain.habit_share("heavy")) and is_zero_approx(brain.habit_share("light")),
			"mixing lights and heavies leaves no habit to read")
	brain._note_swing("light")
	t.check(brain.habit_share("light") > 0.0 and brain.habit_share("light") < 1.0,
			"three lights in four is half a habit")
	t.check(brain._foe_swings.size() == brain.habit_memory, "only the last few swings are kept")
	brain._note_swing("")
	t.check(brain._foe_swings.size() == brain.habit_memory, "a swing of no kind is not noted")

	# Read in a fight: a bot of low skill reads a habitual heavy far more often.
	var raid: Raid = await t._new_raid(61, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	var bot := foe.get_node("Brain") as BotBrain
	var foe_blade := foe.get_active_weapon() as MeleeWeapon
	var blade := p.get_active_weapon() as MeleeWeapon
	if blade == null or foe_blade == null:
		var Arsenal := preload("res://tests/melee_arsenal_tests.gd")
		blade = await Arsenal._arm(t, p, "blade_scrap")
	bot.target = p
	bot.guard_skill = 0.2
	bot.parry_share = 0.0
	bot.melee_dodge_chance = 0.0
	var reads := [0, 0]
	for habit in 2:
		bot._foe_swings.clear()
		var read := 0
		for i in 200:
			if habit == 1:
				bot._foe_swings.assign(["heavy", "heavy", "heavy", "heavy"])
			else:
				bot._foe_swings.assign(["light", "heavy", "light", "kick"])
			blade._windup_left = 0.5
			blade._windup_total = 0.5
			blade._windup_kind = "heavy"
			bot._threat_seen = false
			var cmd := ActorCommand.new()
			bot._guard_against(cmd, foe_blade, blade, 1.5, 0.0)
			if bot._read_left >= 0.0:
				read += 1
		reads[habit] = read
	blade._windup_left = 0.0
	t.check(reads[1] > reads[0] + 40, "a habitual heavy is read far more often (%d against %d of 200)" % [reads[1], reads[0]])
	bot.target = null
	await t._end_raid(raid)
	brain.free()
