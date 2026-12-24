extends RefCounted
## The `ring_races_online` checks: the Concourse's ring races (`RingRaces`)
## over a real connection. The server runs in this process, on boards it
## kept from before. One player flies the jetpack's course: the rings answer
## on their own machine at once, the server judges the lap, and everyone's
## boards change. Then it is stopped and started again on the same folder.

const RingBoards := preload("res://core/race/ring_boards.gd")
const RingPilot := preload("res://tests/ring_pilot.gd")
const DIR := "user://test_rings_server"
const PORT := 25351


static func run(t: Node) -> void:
	print("Ring races online")
	t._wipe_dir(DIR)
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := RingBoards.path_in(DIR, "plaza")
	var before := RingBoards.new()
	before.enter("jetpack", "acct-old", "Old Hand", "jetpack_mk1", 20.0)
	before.save(path)
	var server := _host(t, true)
	var rae: NetSession = await t._join("Rae", PORT)
	var sol: NetSession = await t._join("Sol", PORT)
	t.check(rae != null and sol != null, "two players walk into the Concourse")
	if rae != null and sol != null:
		await _race(t, server, rae, sol)
	await t._leave(rae)
	await t._leave(sol)
	var lap := server.raid.ring_races.boards.top("jetpack")[-1]
	server.queue_free()
	await t.frames(3)
	var again := _host(t, true)
	var kept := again.raid.ring_races.boards.top("jetpack")
	t.check(kept.size() == 2 and kept[0].name == "Old Hand" and kept[1].owner == lap.owner and is_equal_approx(kept[1].secs, lap.secs),
			"a server that stops keeps its boards for the next one")
	again.queue_free()
	await t.frames(3)
	DirAccess.remove_absolute(path)
	var quiet := _host(t, false)
	quiet.raid.ring_races.boards.enter("wings", "ann", "Ann", "wings_glide", 57.0)
	quiet.queue_free()
	await t.frames(3)
	t.check(not FileAccess.file_exists(path), "one that keeps no accounts keeps no laps")
	t._wipe_dir(DIR)


static func _host(t: Node, persist: bool) -> NetSession:
	var session := NetSession.new()
	session.name = "RingServer%d" % randi()
	session.isolated = true
	session.bot_count = 0
	session.stash.save_dir = DIR
	session.stash.persist = persist
	t.add_child(session)
	t.check(session.host("plaza", PORT, 4) == OK, "a server starts")
	return session


static func _race(t: Node, server: NetSession, rae: NetSession, sol: NetSession) -> void:
	var races := rae.raid.ring_races
	var course := races.course_for("jetpack")
	await t._wait_until(func() -> bool: return not races.board("jetpack").is_empty() and not sol.raid.ring_races.board("jetpack").is_empty(), 240)
	t.check(races.board("jetpack").get("top", []) == [["Old Hand", "Mk1", 20.0]] and races.standing("jetpack").is_empty(),
			"the club's boards are there as you arrive, and you are not on them")
	# To the start on the club's roof, without the walk.
	var body: Actor = null
	for state in server.raid.players:
		if state.actor.display_name == "Rae":
			body = state.actor
	var way := Vector3(course.ways[0].x, 0.0, course.ways[0].z).normalized()
	body.global_position = course.centres[0] - way * 12.0 - Vector3(0.0, 3.0, 0.0)
	body.velocity = Vector3.ZERO
	await t._wait_until(func() -> bool: return rae.raid.player.global_position.distance_to(body.global_position) < 0.5 and rae.raid.player.is_on_floor(), 240)
	t.check(races.mine() == null, "being put somewhere is no race")
	# What each side makes of it: the racer's own machine, the server, and the
	# other player's.
	var seen: Array[int] = []
	var said: Array[Dictionary] = []
	var laps: Array[Dictionary] = []
	var refused := [0]
	var others := [0]
	var clock := [0.0, 0.0]
	races.ring_passed.connect(func(_course: RingCourse, ring: int) -> void:
		seen.append(ring)
		if ring == 0:
			clock[0] = clock[1]
			clock[1] = races.mine().began)
	races.lap_closed.connect(func(_course: RingCourse, result: Dictionary) -> void: laps.append(result))
	races.run_over.connect(func() -> void: refused[0] += 1)
	sol.raid.ring_races.ring_passed.connect(func(_course: RingCourse, _ring: int) -> void: others[0] += 1)
	server.raid.ring_races.news.connect(func(_who: Actor, what: Dictionary) -> void: said.append(what))
	var pilot := RingPilot.new(rae.raid.player, course, true)
	pilot.here = pilot.line.size() - 12
	var first := [0, 0]
	for i in 45 * 60:
		if not laps.is_empty() or refused[0] > 0:
			break
		pilot.press()
		await t.frames(1)
		if seen.size() != said.size():
			first[0 if seen.size() > said.size() else 1] += 1
	rae.raid.player.cmd = ActorCommand.new()
	var every := range(course.size()) + [0]
	t.check(seen == every and refused[0] == 0, "the racer's own rings answer in order, and none is refused (%s)" % [seen])
	t.check(said.size() >= every.size() and said.slice(0, every.size()).map(func(what: Dictionary) -> int: return what.get("ring", -1)) == every,
			"the server saw them all go by")
	t.check(first[0] > 0 and first[1] == 0, "the racer never waits for its word (ahead of it for %d ticks, behind for %d)" % first)
	if laps.is_empty():
		t.check(false, "the lap closes")
		return
	var lap := laps[0]
	t.check(lap.best and lap.place == 2 and absf(lap.secs - (clock[1] - clock[0])) < 0.05,
			"the lap's time is the server's, and what the racer's own clock said (%.3f and %.3f s)" % [lap.secs, clock[1] - clock[0]])
	t.check(others[0] == 0 and sol.raid.ring_races.mine() == null, "nobody else hears of the race")
	await t._wait_until(func() -> bool: return sol.raid.ring_races.board("jetpack").top.size() == 2 and not races.standing("jetpack").is_empty(), 240)
	t.check(sol.raid.ring_races.board("jetpack").top[1][0] == "Rae" and sol.raid.ring_races.standing("jetpack").is_empty(),
			"but it goes up on their board")
	t.check(races.standing("jetpack")[0] == 2 and is_equal_approx(races.standing("jetpack")[1], lap.secs), "and yours says where you stand")
