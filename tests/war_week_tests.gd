extends RefCounted
## Checks for the war that remembers (DESIGN.md "The week's war"): the week's
## clock and arithmetic (`WarWeek`), its save file, and Ashfront scoring,
## crediting contractors, turning the week over and coming back from a save
## (`Raid._tick_week`). Called from the test runner (`-- --groups WarWeekTests`).

const WarWeek := preload("res://core/war/war_week.gd")
const WarSchedule := preload("res://core/war/war_schedule.gd")
const SafeFile := preload("res://core/account/safe_file.gd")
const PlazaLocals := preload("res://core/social/plaza_locals.gd")
const WarRoomPanel := preload("res://core/social/war_room_panel.gd")
const DIR := "user://test_war_week"
const HOUR := 3600
const DAY := 86400
## Monday 7 December 2026, midnight in US Eastern (05:00 UTC).
const MONDAY := 1796619600


static func run(t: Node) -> void:
	print("War week")
	_clock(t)
	_arithmetic(t)
	_file(t)
	_words(t)
	var frozen := WarSchedule.frozen_at
	WarSchedule.frozen_at = MONDAY + DAY
	await _raid(t)
	WarSchedule.frozen_at = frozen


static func _armies() -> Array[String]:
	return ["legion", "tide"] as Array[String]


static func _clock(t: Node) -> void:
	var n := WarWeek.week_of(MONDAY)
	t.check(WarWeek.week_of(MONDAY - 1) == n - 1 and WarWeek.week_of(MONDAY + 7 * DAY - 1) == n
			and WarWeek.week_of(MONDAY + 7 * DAY) == n + 1, "a week runs Monday to Sunday, Eastern time")
	t.check(WarWeek.ends_at(n) == MONDAY + 7 * DAY and WarWeek.ends_at(n - 1) == MONDAY, "and says when it ends")
	var night := WarSchedule.next_after(MONDAY - 6 * HOUR)
	t.check(int(night.at) < MONDAY and WarWeek.week_of(int(night.at)) == n - 1, "Sunday's War night is inside its week")
	# Every week's end is where the next one starts, over both clock changes.
	var whole := true
	for i in 60:
		var end := WarWeek.ends_at(n + i)
		whole = whole and WarWeek.week_of(end) == n + i + 1 and WarWeek.week_of(end - 1) == n + i
	t.check(whole, "for every week of a year, daylight saving or not")


static func _arithmetic(t: Node) -> void:
	var week := WarWeek.new(_armies())
	t.check(week.turn(MONDAY).is_empty() and week.scores() == {"legion": 0, "tide": 0}, "a first week starts at nothing")
	week.hold("legion", 150.0)
	week.hold("tide", 59.0)
	week.hold("", 500.0)
	week.hold("wardens", 500.0)
	t.check(week.scores() == {"legion": 2, "tide": 0}, "a landmark held for a minute is a point (%s)" % [week.scores()])
	t.check(week.turn(MONDAY + DAY).is_empty() and week.turn(MONDAY - 8 * DAY).is_empty() and week.scores().legion == 2,
			"the same week, or a clock set back, changes nothing")
	var ended := week.turn(MONDAY + 7 * DAY)
	t.check(ended.winner == "legion" and ended.points.legion == 2 and week.last == ended
			and week.scores() == {"legion": 0, "tide": 0}, "a week's end names the winner and starts over (%s)" % [ended])
	week.hold("legion", 60.0)
	week.hold("tide", 60.0)
	ended = week.turn(MONDAY + 14 * DAY)
	t.check(not ended.is_empty() and ended.winner == "" and week.summary().winner == "", "level points are a draw")
	week.hold("tide", 60.0)
	week.turn(MONDAY + 21 * DAY)
	t.check(week.last.winner == "tide" and week.turn(MONDAY + 28 * DAY).is_empty() and week.last.is_empty(),
			"a week nobody fought has no winner and no news")


static func _file(t: Node) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := WarWeek.path_in(DIR, "ashfront")
	DirAccess.remove_absolute(path)
	var week := WarWeek.new(_armies())
	week.open(path)
	week.turn(MONDAY)
	week.hold("tide", 600.0)
	week.turn(MONDAY + 7 * DAY)
	week.hold("legion", 90.0)
	week.note("Signal Hill", "faction:tide", "the Tide", false, "tide")
	week.note("Rustfall", "acct-a", "Ann", true, "legion")
	week.save(path)
	t.check(not week.dirty and FileAccess.file_exists(path), "the war is written to a file")
	var back := WarWeek.new(_armies())
	back.open(path)
	t.check(back.week == week.week and back.scores() == week.scores() and back.last == week.last
			and back.sites == week.sites, "and read back as it was (%s)" % [back.to_dict()])
	back.hold("legion", 30.0)
	t.check(back.scores().legion == 2, "part of a minute is kept too")
	var junk := WarWeek.new(_armies())
	junk.load_dict({"week": "x", "held": [1], "last": {"points": 3}, "sites": {"A": 4,
			"B": {"holder": "faction:gone"}, "C": {"holder": "acct-b", "player": true, "army": "gone"}}})
	t.check(junk.week == -1 and junk.last.is_empty() and junk.sites.keys() == ["C"] and junk.sites.C.army == "",
			"a broken save, or an army that is gone, is left out (%s)" % [junk.sites])
	SafeFile.write(path, "{ not json")
	var torn := WarWeek.new(_armies())
	torn.open(path)
	t.check(torn.week == -1 and torn.sites.is_empty(), "a file that does not parse starts a fresh war")
	DirAccess.remove_absolute(path)


static func _words(t: Node) -> void:
	var ash := Worlds.get_world("ashfront")
	var week := {"points": {"legion": 3, "tide": 8}, "ends": MONDAY + 3 * DAY, "winner": "legion"}
	t.check(WarRoom.week_line(ash, week, MONDAY) == "The Tide 8,  The Legion 3,  3 days left"
			and WarRoom.week_left(week, MONDAY + 2 * DAY + HOUR) == "23h left" and WarRoom.week_line(ash, {}, 0) == "",
			"the War Room says the score, the leader first (%s)" % WarRoom.week_line(ash, week, MONDAY))
	var status := {"ashfront": {"players": 1, "level": "Quiet", "week": week}}
	var news := "\n".join(WarRoomPanel.news_lines("ashfront", status))
	t.check("This week's war:" in news and "Last week's winner:  The Legion" in news, "so does its console")
	t.check("The Tide is ahead in this week's war, 8 to 3." in PlazaLocals.dispatch_lines(status), "and Marlo")
	t.check(PlazaLocals.dispatch_lines({"frostline": {"players": 0}}).all(func(l: String) -> bool:
		return not "week's war" in l), "a world that keeps no war has no score")
	t.check(WarRoom.last_winner(status) == ["ashfront", "legion"] and WarRoom.last_winner({}).is_empty()
			and WarRoom.last_winner({"ashfront": {"week": {"points": {}, "winner": "junk"}}}).is_empty(),
			"the last winner's banners hang, and nobody else's")
	t.check(ash.faction_emblem("legion") != ash.faction_emblem("tide"), "each army's banner has its own device")
	var clean := NetSession.clean_week({"points": {"legion": 5, "tide": "x", 4: 4}, "ends": "soon", "winner": 7})
	t.check(clean == {"points": {"legion": 5}, "ends": 0, "winner": "7"} and NetSession.clean_week([]).is_empty()
			and NetSession.clean_week({}).is_empty(), "a client checks the week it is sent (%s)" % [clean])


static func _start(t: Node, week: RefCounted) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.week = week
	raid.start_server(Worlds.get_world("ashfront"), 31)
	# Only the checks below move the war.
	raid.set_physics_process(false)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	return raid


static func _raid(t: Node) -> void:
	print("War week: in the world")
	t.check(Worlds.get_world("ashfront").war_week and not Worlds.get_world("frostline").war_week,
			"Ashfront keeps its war, Frostline has none")
	var raid := _start(t, WarWeek.new(_armies()))
	await t.frames(2)
	var feed: Array[String] = []
	raid.war_feed.connect(func(line: String) -> void: feed.append(line))
	var legion := raid.strongpoints.filter(func(p: Raid.Strongpoint) -> bool: return p.holder == "faction:legion").size()
	raid._tick_week(600.0)
	t.check(legion > 0 and raid.week.scores() == {"legion": 0, "tide": 0}, "nobody scores while no player is there")
	var ann := raid.add_player(["rifle_carbine"] as Array[String], {}, "Ann", "acct-ann", 0)
	await t.frames(1)
	raid._tick_week(60.0)
	t.check(raid.week.scores().legion == legion, "with one there, an army scores for each landmark (%s)" % [raid.week.scores()])

	# A player's landmark scores for nobody until they work for an army.
	var point: Raid.Strongpoint = raid.strongpoints[0]
	point.hold("acct-ann", "Ann", true)
	raid._on_strongpoint_taken(point, [ann] as Array[Actor], "", false)
	t.check(point.army == "", "a landmark a free player takes scores for nobody")
	t.check(raid.sign_on(ann, "tide"), "they sign on with the Tide")
	raid._count_holding(point, [ann] as Array[Actor], 0.1)
	t.check(point.army == "tide" and point.holder == "acct-ann", "standing in it now holds it for the Tide, still theirs")
	var site: Dictionary = raid.status().front[0]
	t.check(site.holder == "players" and site.army == "tide" and not str(raid.status()).contains("acct-ann"),
			"the War Room hears who it scores for, never whose key it is")
	var before: int = raid.week.scores().tide
	raid._tick_week(60.0)
	var tide := raid.strongpoints.filter(func(p: Raid.Strongpoint) -> bool: return p.army == "tide").size()
	t.check(raid.week.scores().tide == before + tide, "and it counts in the score")
	point.contested = true
	raid._tick_week(60.0)
	t.check(raid.week.scores().tide == before + tide * 2 - 1, "a contested one does not")
	point.contested = false
	raid.strongpoints[1].hold("faction:tide", "the Tide", false)
	raid._tick_week(0.0)

	# The server restarts: a new raid from the same save.
	var kept := WarWeek.new(_armies())
	kept.load_dict(JSON.parse_string(JSON.stringify(raid.week.to_dict())))
	var again := _start(t, kept)
	await t.frames(2)
	var same := true
	for i in raid.strongpoints.size():
		var a: Raid.Strongpoint = raid.strongpoints[i]
		var b: Raid.Strongpoint = again.strongpoints[i]
		same = same and a.holder == b.holder and a.army == b.army and a.holder_is_player == b.holder_is_player
	t.check(same and again.week.scores() == raid.week.scores(), "after a restart every landmark and the score are as they were")
	again.queue_free()

	raid.betray(ann)
	t.check(point.army == "" and point.holder == "acct-ann", "turning on the army stops it scoring for them")

	# The week ends, and the winner is handed the prize even from a player.
	var prize: Raid.Strongpoint = null
	for p: Raid.Strongpoint in raid.strongpoints:
		if p.week_prize:
			prize = p
	t.check(prize != null and prize.title == "The Foundry", "the Foundry is the week's prize")
	prize.hold("acct-ann", "Ann", true)
	feed.clear()
	raid.week.hold("tide", 60000.0)
	WarSchedule.frozen_at = MONDAY + 7 * DAY + 5
	raid._tick_week(0.1)
	t.check(feed.size() == 2 and feed[0].begins_with("The Tide won the week's war, 1"), "the winner is on the war feed (%s)" % [feed])
	t.check(raid.moments[0].kind == "week" and raid.status().week.winner == "tide" and raid.week.scores().tide == 0,
			"and in the plaza, and a new week begins")
	t.check(prize.holder == "faction:tide" and prize.army == "tide" and not prize.holder_is_player
			and feed[1] == "The Tide starts the week holding The Foundry", "the winner starts the week holding the Foundry")
	prize.hold("acct-ann", "Ann", true)
	raid._tick_week(0.1)
	t.check(feed.size() == 2 and prize.holder == "acct-ann", "once: it can be taken back")
	# A draw hands nobody anything.
	raid.week.held.clear()
	raid.week.hold("tide", 60.0)
	raid.week.hold("legion", 60.0)
	WarSchedule.frozen_at = MONDAY + 14 * DAY + 5
	raid._tick_week(0.0)
	t.check(feed.size() == 3 and "draw" in feed[2] and prize.holder == "acct-ann", "a draw leaves it as it was (%s)" % [feed])
	raid.queue_free()
	await t.frames(2)
