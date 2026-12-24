extends RefCounted
## Checks that a server keeps its war (DESIGN.md "The week's war"): a real
## `NetSession` stopped and started again on the same folder has the same
## landmarks and score, and one that saves nothing writes nothing.
## Called from the test runner (`-- --groups war_week_server`).

const WarWeek := preload("res://core/war/war_week.gd")
const DIR := "user://test_war_week_server"
const PORT := 24931


static func run(t: Node) -> void:
	print("War week: the server's save")
	# `_host` runs without an army, which the session writes on the shared world.
	var world := Worlds.get_world("ashfront")
	var usual := world.bot_count
	var path := WarWeek.path_in(DIR, "ashfront")
	for left: String in [path, path + ".tmp"]:
		DirAccess.remove_absolute(left)
	var first := _host(t, true)
	await t.frames(3)
	var point: Raid.Strongpoint = first.raid.strongpoints[1]
	point.hold("acct-ann", "Ann", true)
	point.army = "tide"
	first.raid.week.hold("tide", 300.0)
	var scores: Dictionary = first.raid.week.scores()
	await t.frames(3)
	first.queue_free()
	await t.frames(3)
	t.check(FileAccess.file_exists(path), "a server that stops saves its war beside the accounts")
	var second := _host(t, true)
	var back: Raid.Strongpoint = second.raid.strongpoints[1]
	t.check(back.holder == "acct-ann" and back.holder_is_player and back.army == "tide"
			and second.raid.week.scores() == scores and int(scores.tide) >= 5,
			"started again, the landmark and the score are as they were (%s)" % [second.raid.week.scores()])
	second.queue_free()
	await t.frames(3)
	DirAccess.remove_absolute(path)
	var quiet := _host(t, false)
	quiet.raid.week.hold("tide", 300.0)
	quiet.queue_free()
	await t.frames(3)
	t.check(not FileAccess.file_exists(path), "a server that keeps no accounts keeps no war")
	world.bot_count = usual


static func _host(t: Node, persist: bool) -> NetSession:
	var session := NetSession.new()
	session.name = "WarWeekServer%d" % randi()
	session.isolated = true
	session.bot_count = 0
	session.stash.save_dir = DIR
	session.stash.persist = persist
	t.add_child(session)
	t.check(session.host("ashfront", PORT, 2) == OK, "a server starts")
	return session
