extends RefCounted
## The `ring_races` checks (`RingRaces`, DESIGN.md "Ring races and time
## trials"): what counts as going through a ring, the rules of a run, the
## boards and their file, a client's guesses against the server's word, and
## what the racer is shown. The Concourse's own courses are flown in
## `ring_courses`; the online half is `ring_races_online`.
## Nothing here starts a server.

const RingRaces := preload("res://core/race/ring_races.gd")
const RingBoards := preload("res://core/race/ring_boards.gd")
const RingView := preload("res://core/race/ring_view.gd")
const FILE := "user://test_rings.json"

## A little course over the Test Range: four rings, 40 m on a side.
const SQUARE := {"id": "square", "title": "SQUARE", "kind": "wings", "color": Color(0.25, 0.9, 1.0), "rings": [
	[Vector3(0, 20, 0), 3.0, Vector3.FORWARD], [Vector3(0, 20, -40), 3.0, Vector3.FORWARD],
	[Vector3(40, 20, -40), 3.0, Vector3.RIGHT], [Vector3(40, 20, 0), 3.0, Vector3.BACK]]}


static func run(t: Node) -> void:
	print("Ring races")
	_test_crossing(t)
	_test_boards(t)
	_test_boards_file(t)
	_test_boards_wire(t)
	var raid := Raid.new()
	t.add_child(raid)
	raid.mode = Raid.Mode.SERVER
	raid.start_server(Worlds.get_world("range"), 5)
	t.check(raid.ring_races.courses.is_empty() and raid.ring_races.line() == "", "a map without courses has no races")
	var kit: Array[String] = ["blade_scrap", "wings_glide"]
	var racer := raid.add_player(kit, {}, "Ada")
	var other := raid.add_player(kit, {}, "Bo")
	raid.player = racer
	for actor: Actor in [racer, other]:
		# Carried along by the test, not flown.
		actor.set_physics_process(false)
	raid.set_physics_process(false)
	_test_run(t, raid, racer)
	_test_rules(t, raid, racer, other)
	_test_client(t, raid, racer)
	await _test_view(t, raid, racer)
	raid.queue_free()
	await t.frames(2)


static func _test_crossing(t: Node) -> void:
	var course := RingCourse.from_data(SQUARE, Transform3D(Basis.IDENTITY, Vector3(100, 0, 0)))
	t.check(course.size() == 4 and is_equal_approx(course.length(), 160.0) and course.centres[1] == Vector3(100, 20, -40),
			"a course stands where its map does")
	var at := course.centres[0]
	t.check(is_equal_approx(course.crossed(0, at + Vector3(1, 0, 1), at + Vector3(1, 0, -3)), 0.25), "a step through a ring says where in it")
	t.check(course.crossed(0, at + Vector3(0, 0, -1), at + Vector3(0, 0, 1)) > 0.0, "either way through counts")
	t.check(course.crossed(0, at + Vector3(3.2, 0, 1), at + Vector3(3.2, 0, -1)) < 0.0, "past the outside does not")
	t.check(course.crossed(0, at + Vector3(3.2, 0, 1), at + Vector3(3.2, 0, -1), 0.5) > 0.0, "unless the judge's slack covers it")
	t.check(course.crossed(0, at + Vector3(0, 0, 3), at + Vector3(0, 0, 1)) < 0.0, "nor does stopping short")
	var bent := RingCourse.from_data({"id": "a", "title": "", "kind": "boots", "color": Color.WHITE,
			"rings": [[Vector3.ZERO, 2.0], [Vector3(10, 0, 0), 2.0], [Vector3(10, 0, 10), 2.0]]})
	t.check(bent.ways[1].is_equal_approx(Vector3(1, 0, 1).normalized()), "a ring with no way of its own faces along the line")


static func _test_boards(t: Node) -> void:
	var boards := RingBoards.new()
	var first := boards.enter("wings", "ann", "Ann", "wings_glide", 60.0)
	t.check(first.best and first.was < 0.0 and first.place == 1, "a first lap is your best, and first")
	var quicker := boards.enter("wings", "bo", "Bo", "wings_glide", 58.0)
	t.check(quicker.place == 1 and boards.place_of("wings", "ann") == 2, "a quicker one goes over it")
	var slower := boards.enter("wings", "ann", "Ann", "wings_glide", 61.0)
	t.check(not slower.best and is_equal_approx(slower.was, 60.0) and slower.place == 2 and is_equal_approx(boards.best_of("wings", "ann"), 60.0),
			"a slower lap changes nothing, and says what it was against")
	var better := boards.enter("wings", "ann", "Ann", "wings_glide", 57.5)
	t.check(better.best and better.place == 1 and (boards.laps["wings"] as Array).size() == 2, "a better one takes its own place")
	boards.enter("wings", "ann", "Ann", "bike_scrapper", 59.0)
	t.check((boards.laps["wings"] as Array).size() == 3 and boards.top("wings").size() == 2, "each item keeps its best, each player one line")
	var classes := boards.classes("wings")
	t.check(classes.size() == 2 and classes[0][0] == "Mk1" and classes[0][1].owner == "ann" and classes[1][0] == ItemDB.item_name("bike_scrapper"),
			"the fastest on each Mk or bike")
	for i in 6:
		boards.enter("wings", "p%d" % i, "P%d" % i, "wings_glide", 70.0 + i)
	t.check(boards.top("wings").size() == RingBoards.SHOWN and boards.place_of("wings", "p5") == 8 and boards.place_of("wings", "nobody") == 0,
			"a board shows its fastest few and knows where everyone stands")
	t.check(is_equal_approx(boards.mine("p5")["wings"][1], 75.0) and boards.mine("nobody").is_empty(), "yours is yours")
	boards.enter("wings", "bo", "Bo the Second", "wings_glide", 99.0)
	t.check(boards.top("wings")[1].name == "Bo the Second", "a new name goes up with the next lap")
	var serial := boards.serial
	boards.enter("wings", "bo", "Bo the Second", "wings_glide", 99.0)
	t.check(boards.serial == serial, "and a lap that changes nothing is not news")
	var full := range(RingBoards.MOST).map(func(i: int) -> Dictionary:
		return {"owner": "x%d" % i, "name": "X", "item": "boots_thruster", "secs": 30.0 + i * 0.01})
	boards.laps["boots"] = full
	boards.enter("boots", "ann", "Ann", "boots_thruster", 29.0)
	t.check(full.size() == RingBoards.MOST and boards.place_of("boots", "ann") == 1 and full[-1].owner == "x%d" % (RingBoards.MOST - 2),
			"a board keeps so many laps, and the slowest make way")


static func _test_boards_file(t: Node) -> void:
	var boards := RingBoards.new()
	boards.enter("wings", "ann", "Ann", "wings_glide", 57.25)
	boards.enter("bike", "bo", "Bo", "bike_scrapper", 44.5)
	for left: String in [FILE, FILE + ".tmp"]:
		DirAccess.remove_absolute(left)
	boards.save(FILE)
	t.check(not boards.dirty, "boards are written once")
	var back := RingBoards.new()
	back.open(FILE)
	t.check(back.to_dict() == boards.to_dict() and not back.dirty and back.place_of("bike", "bo") == 1, "and come back as they were")
	for broken: Variant in [null, [], {}, {"laps": 3}, {"laps": {"wings": 4, "boots": [1, {}, {"owner": "a", "secs": "x"},
			{"owner": "a", "secs": INF, "item": "wings_glide"}, {"owner": "", "secs": 40.0, "item": "wings_glide"},
			{"owner": "a", "secs": 40.0, "item": "no_such_item"}]}}]:
		back.load_dict(broken)
		t.check(back.laps.values().all(func(rows: Array) -> bool: return rows.is_empty()), "a broken file is an empty board (%s)" % str(broken).left(40))
	back.load_dict({"laps": {"wings": [{"owner": "b", "secs": 50, "item": "wings_glide"}, {"owner": "a", "secs": 40.0, "item": "wings_glide", "name": "A"}]}})
	t.check(back.top("wings")[0].owner == "a" and back.place_of("wings", "b") == 2, "and one out of order is put right")
	DirAccess.remove_absolute(FILE)


static func _test_boards_wire(t: Node) -> void:
	var boards := RingBoards.new()
	boards.enter("wings", "ann", "Ann", "wings_glide", 57.25)
	var sent := boards.shown()
	t.check(sent["wings"]["top"] == [["Ann", "Mk1", 57.25]] and sent["wings"]["classes"] == [["Mk1", "Ann", 57.25]], "a board goes out as names and times")
	t.check(not JSON.stringify(sent).contains("ann"), "and never as anyone's account")
	t.check(RingBoards.clean_shown(sent) == sent and RingBoards.clean_mine(boards.mine("ann")) == {"wings": [1, 57.25]}, "and arrives as it left")
	for bad: Variant in [null, 5, [], {"wings": 5}, {5: {}}, {"wings": {"top": [5, ["a"], ["a", "b", "c"], ["a", "b", NAN]], "classes": 5}}]:
		var clean := RingBoards.clean_shown(bad)
		t.check(clean.is_empty() or clean == {"wings": {"top": [], "classes": []}}, "a board that is none is left out (%s)" % str(bad).left(30))
	t.check(RingBoards.clean_mine({"wings": [0, 50.0], "boots": ["1", 50.0], "bike": [1], 3: [1, 50.0], "jetpack": [2, 50.0]}) == {"jetpack": [2, 50.0]},
			"nor a standing that is none")
	var row: Array = RingBoards.clean_shown({"w": {"top": [["n".repeat(500), "c".repeat(500), 50]]}})["w"]["top"][0]
	t.check(row[0].length() == 32 and row[1].length() == 32, "and a name too long is cut")


## Once round the square from its first ring and 5 m on through the finish.
const LAP: Array[Vector3] = [Vector3(0, 20, -45), Vector3(0, 20, -40), Vector3(45, 20, -40), Vector3(40, 20, -40), Vector3(40, 20, 5),
	Vector3(0, 20, 5), Vector3(0, 20, -5)]


## Carries `actor` along `path` at a steady `speed`, corners and all, a tick
## at a time with the judge looking on. `each` is called after every tick.
static func _carry(raid: Raid, actor: Actor, path: Array[Vector3], speed := 20.0, each := Callable()) -> void:
	var delta := 1.0 / 60.0
	var at := RingCourse.middle(actor)
	var corner := 0
	while corner < path.size():
		var step := speed * delta
		while corner < path.size() and step > 0.0:
			var left := at.distance_to(path[corner])
			at = at.move_toward(path[corner], step)
			step -= left
			if step >= 0.0:
				corner += 1
		actor.global_position = at - Vector3(0, RingCourse.MIDDLE, 0)
		raid.clock += delta
		raid.ring_races.tick(delta)
		if each.is_valid():
			each.call()


## Puts it there without its having flown there.
static func _put(raid: Raid, actor: Actor, at: Vector3) -> void:
	actor.global_position = at - Vector3(0, RingCourse.MIDDLE, 0)
	raid.ring_races._racers.erase(actor.get_instance_id())
	raid.ring_races.tick(0.0)


## Courses of its own for a raid whose map has none.
static func _lay(raid: Raid) -> RingRaces:
	var races := RingRaces.new()
	raid.ring_races = races
	races.build(raid)
	races.courses.append(RingCourse.from_data(SQUARE))
	raid.actor_removed.connect(races._on_actor_removed)
	return races


static func _test_run(t: Node, raid: Raid, racer: Actor) -> void:
	var races := _lay(raid)
	var heard: Array[Dictionary] = []
	races.news.connect(func(_who: Actor, what: Dictionary) -> void: heard.append(what))
	var changes := [0]
	races.boards_changed.connect(func() -> void: changes[0] += 1)
	t.check(races.mine() == null and races.next_ring() == null, "nobody is racing yet")
	# Not a whole number of ticks to the ring: the clock starts at the ring.
	_put(raid, racer, Vector3(0, 20, 6.1))
	_carry(raid, racer, [Vector3(0, 20, -0.9)])
	t.check(heard == [{"course": "square", "ring": 0}] and races.mine() != null and races.next_ring() == Vector3(0, 20, -40),
			"through the first ring and the clock is running")
	t.check(absf(races.run_time() - 0.9 / 20.0) < 0.001, "from the ring itself, not the tick after it (%.4f s)" % races.run_time())
	t.check(races.line().begins_with("Ring 1/4 · 0:00.0"), "the line says how far round and how long (%s)" % races.line())
	_carry(raid, racer, LAP)
	t.check(heard.size() == 5 and heard.map(func(what: Dictionary) -> int: return what.ring) == [0, 1, 2, 3, 0], "every ring is heard of, in order")
	var lap: Dictionary = heard[4]
	t.check(lap.get("best", false) and lap.get("place", 0) == 1 and absf(lap.secs - 190.0 / 20.0) < 0.001, "and the lap closes on the first one (%.3f s)" % lap.get("secs", -1.0))
	t.check(changes[0] == 1 and races.board("square")["top"][0][0] == "Ada" and races.standing("square")[0] == 1, "it is on the board")
	t.check(races.line() == "%s · your best · 1st here" % Race.format_time(lap.secs), "and on the line for a moment (%s)" % races.line())
	t.check(races.mine() != null and races.mine().next == 1 and races.run_time() < 0.3, "with the next lap already running")
	_carry(raid, racer, LAP, 19.0)
	t.check(not heard[-1].best and is_equal_approx(heard[-1].was, lap.secs) and races.line().contains(" · +0.5"),
			"a slower one is held against it (%s)" % races.line())
	_carry(raid, racer, LAP, 25.0)
	t.check(heard[-1].best and heard[-1].secs < 7.8 and races.boards.top("square").size() == 1, "and a quicker one is your best")
	races.chased = PackedFloat32Array([0.0, 1.0, 3.0, 5.0])
	raid.clock += races.result_time
	races.mine().passed_at = raid.clock
	t.check(not races.line().contains("−") and not races.line().contains("+"), "no gap is shown before the first ring")
	_carry(raid, racer, [Vector3(0, 20, -41)])
	t.check(races.line().contains("+"), "then the line says how far behind the ghost you are (%s)" % races.line())


static func _test_rules(t: Node, raid: Raid, racer: Actor, other: Actor) -> void:
	var races := _lay(raid)
	var heard: Array[Dictionary] = []
	races.news.connect(func(who: Actor, what: Dictionary) -> void:
		if who == racer:
			heard.append(what))
	var start := func() -> void:
		_put(raid, racer, Vector3(0, 20, 6))
		heard.clear()
		_carry(raid, racer, [Vector3(0, 20, -2)])
	start.call()
	_carry(raid, racer, [Vector3(20, 20, -20)])
	_carry(raid, racer, [Vector3(45, 20, -40)])
	t.check(heard.size() == 1 and races.mine().next == 1, "a ring out of turn does nothing")
	_carry(raid, racer, [Vector3(-3, 20, -44)])
	_carry(raid, racer, [Vector3(0, 20, -44)])
	_carry(raid, racer, [Vector3(0, 20, -36)])
	t.check(heard.size() == 2 and races.mine().next == 2, "and a missed one can be taken coming back")
	_carry(raid, racer, [Vector3(-6, 20, -20)])
	_carry(raid, racer, [Vector3(-6, 20, 4)])
	_carry(raid, racer, [Vector3(0, 20, 4)])
	_carry(raid, racer, [Vector3(0, 20, -2)])
	t.check(heard.size() == 3 and heard[-1] == {"course": "square", "ring": 0} and races.run_time() < 0.2, "back through the start is a fresh one, and no lap")

	start.call()
	racer.global_position += Vector3(0, 0, -38)
	raid.ring_races.tick(1.0 / 60.0)
	t.check(heard.size() == 2 and heard[-1] == {"course": "square", "over": true} and races.mine() == null, "a jump no flight makes ends the run, and goes through no ring")

	start.call()
	raid.clock += races.first_patience + 0.1
	raid.ring_races.tick(0.0)
	t.check(heard[-1].has("over"), "whoever only came through the gate is let go")
	start.call()
	_carry(raid, racer, [Vector3(0, 20, -42)])
	raid.clock += races.first_patience + 0.1
	raid.ring_races.tick(0.0)
	t.check(not heard[-1].has("over"), "past the first ring there is more time")
	raid.clock += races.patience
	raid.ring_races.tick(0.0)
	t.check(heard[-1].has("over"), "but not for ever")

	start.call()
	var worn := racer.flight.item_id
	racer.flight.item_id = "wings_glide_mk2"
	raid.ring_races.tick(1.0 / 60.0)
	t.check(heard[-1].has("over"), "changing rigs on the way ends it")
	racer.flight.item_id = worn
	racer.flight.enabled = false
	_put(raid, racer, Vector3(0, 20, 6))
	heard.clear()
	_carry(raid, racer, [Vector3(0, 20, -2)])
	t.check(heard.is_empty(), "with no rig on, a ring is only light")
	racer.flight.enabled = true

	start.call()
	var began: float = races.mine().began
	_put(raid, other, Vector3(1, 20, 6))
	_carry(raid, other, [Vector3(1, 20, -2)])
	t.check(heard.size() == 1 and races.mine().began == began and races._of(other) != null and races._of(other).course != null, "two can race at once, each on their own clock")
	raid.actor_removed.emit(other)
	t.check(races._of(other) == null, "and whoever leaves is forgotten")


## A client goes on ahead of the server and takes its word.
static func _test_client(t: Node, raid: Raid, racer: Actor) -> void:
	var races := _lay(raid)
	raid.mode = Raid.Mode.CLIENT
	var seen: Array[String] = []
	races.ring_passed.connect(func(_course: RingCourse, ring: int) -> void: seen.append(str(ring)))
	races.lap_closed.connect(func(_course: RingCourse, result: Dictionary) -> void: seen.append("lap %.2f" % result.secs))
	races.run_over.connect(func() -> void: seen.append("over"))
	racer.global_position = Vector3(0, 20 - RingCourse.MIDDLE, 6)
	races.tick(0.0)
	seen.clear()
	_carry(raid, racer, [Vector3(0, 20, -2)])
	t.check(seen == ["0"] and races.mine() != null, "a client's own ring answers at once")
	var began: float = races.mine().began
	races.heard({"course": "square", "ring": 0})
	t.check(seen == ["0"] and races.mine().began == began, "the server agreeing is no news")
	_carry(raid, racer, [Vector3(0, 20, -42)])
	raid.clock += races.confirm_in + 0.1
	races.tick(0.0)
	t.check(races.mine() != null and races.mine().next == 1 and races.mine().began == began, "a ring the server never saw is taken back")
	seen.clear()
	races.heard({"course": "square", "ring": 1})
	t.check(seen == ["1"] and races.mine().next == 2, "and one only the server saw is taken from it")
	# A start the server refuses, over a run it knows of.
	_carry(raid, racer, [Vector3(0, 20, 2)])
	t.check(races.mine().next == 1 and races.mine().began > began, "a guessed restart")
	raid.clock += races.confirm_in + 0.1
	races.tick(0.0)
	t.check(races.mine().next == 2 and races.mine().began == began, "refused, puts the old run and its clock back")
	seen.clear()
	races.heard({"course": "square", "over": true})
	t.check(seen == ["over"] and races.mine() == null, "called off, it is over here too")
	_carry(raid, racer, [Vector3(0, 20, -2)])
	seen.clear()
	raid.clock += races.confirm_in + 0.1
	races.tick(0.0)
	t.check(seen == ["over"] and races.mine() == null, "and a start the server never saw is no run")
	races.heard({"course": "square", "ring": 0, "secs": 31.5, "best": true, "was": -1.0, "place": 3})
	t.check(seen.has("lap 31.50") and races.line() == "0:31.50 · your best · 3rd here", "a lap's time is the server's (%s)" % races.line())
	seen.clear()
	for junk: Dictionary in [{}, {"course": "nowhere", "ring": 0}, {"course": 4}, {"course": "square", "ring": 400}, {"course": "square", "ring": 0, "secs": NAN}]:
		races.heard(junk)
	t.check(not seen.any(func(what: String) -> bool: return what.begins_with("lap")), "and what is no news does no harm")
	races.hear_boards({"square": {"top": [["Bo", "Mk1", 30.0]], "classes": []}}, {"square": [2, 31.5]})
	t.check(races.board("square")["top"][0][0] == "Bo" and races.standing("square") == [2, 31.5], "the boards are the server's too")
	raid.mode = Raid.Mode.SERVER


## What the racer is shown: the rings ahead, the run they chase and their
## best, kept on disk; and the boards' words.
static func _test_view(t: Node, raid: Raid, racer: Actor) -> void:
	var races := _lay(raid)
	var kept := RingView.save_path
	var persist := Profile.persist
	RingView.save_path = FILE
	Profile.persist = true
	DirAccess.remove_absolute(FILE)
	var view := RingView.new()
	view.setup(raid)
	t.add_child(view)
	view.set_process(false)
	view.set_physics_process(false)
	var board: Array = [Label3D.new(), Label3D.new()]
	for words: Label3D in board:
		words.font_size = 64
		words.pixel_size = view.words_tall / words.font_size
	view.boards["square"] = board
	view.write_boards()
	t.check(board[0].text.begins_with("No laps yet"), "an empty board says so")
	var fly := func(speed: float) -> void:
		_carry(raid, racer, LAP, speed, view._physics_process.bind(1.0 / 60.0))
	racer.global_position = Vector3(0, 20 - RingCourse.MIDDLE, 6)
	view._look_left = 0.0
	view._process(0.1)
	var lit := func() -> Array:
		return view._hoops.filter(func(hoop: RingView.Hoop) -> bool: return hoop.want > 0.0).map(func(hoop: RingView.Hoop) -> int: return hoop.ring)
	var ahead: Array = lit.call()
	ahead.sort()
	t.check(ahead == [0, 1], "by the start with a rig on, its first two rings are lit")
	races.tick(0.0)
	_carry(raid, racer, [Vector3(0, 20, -2)])
	view._process(0.4)
	view._process(0.4)
	ahead = lit.call()
	ahead.sort()
	t.check(ahead == [1, 2, 3], "racing, the next three are")
	var brightest: RingView.Hoop = view._hoops.filter(func(hoop: RingView.Hoop) -> bool: return hoop.ring == 1)[0]
	t.check(view._hoops.all(func(hoop: RingView.Hoop) -> bool: return hoop == brightest or hoop.want < brightest.want), "the next one brightest")
	t.check(brightest.global_position == Vector3(0, 20, -40) and brightest.global_basis.y.normalized().is_equal_approx(Vector3.FORWARD),
			"standing where it is, across the way through")
	t.check(races.chased.is_empty(), "with no coach and no best there is nobody to chase")
	fly.call(20.0)
	var best: RingView.Run = view.bests.get("square")
	t.check(best != null and best.splits.size() == 4 and absf(best.seconds() - races.standing("square")[1]) < 0.001, "a closed lap is kept, with its time at every ring")
	t.check(races.chased == best.splits and best.splits[1] > 1.8 and best.splits[1] < 2.2, "and is what you chase next")
	fly.call(16.0)
	t.check(view.bests["square"] == best, "a slower one is not")
	fly.call(24.0)
	t.check(view.bests["square"] != best and view.bests["square"].seconds() < best.seconds(), "a quicker one takes its place")
	best = view.bests["square"]
	races.ring_passed.emit(races.courses[0], 1)
	fly.call(28.0)
	t.check(view.bests["square"] != best and view.bests["square"].seconds() < best.seconds(), "also when a slow connection had a ring answer twice")
	best = view.bests["square"]
	t.check(board[0].text == "1  Ada\nYou  1st" and board[1].text == "Mk1  %s\n%s" % [Race.format_time(best.seconds()), Race.format_time(best.seconds())],
			"the board has your name and time (%s)" % board[0].text.replace("\n", " | "))
	races.boards.enter("square", "bo", "Bo", "wings_glide_mk2", 30.0)
	races.boards_changed.emit()
	t.check(board[0].text == "1  Ada\n2  Bo\nBY RIG\nMk1  Ada\nMk2  Bo\nYou  1st" and board[1].text.get_slice_count("\n") == 6
			and not board[1].text.contains("\n\n"), "and with a second rig on it, the fastest on each (%s)" % board[0].text.replace("\n", " | "))
	races.boards.enter("square", "cy", "W".repeat(20), "wings_glide", 9.0)
	races.boards_changed.emit()
	var long: String = board[0].text.get_slice("\n", 1)
	t.check(long.begins_with("2  WWWW") and long.ends_with("W...") and long.length() < 23 and board[0].text.contains("1  Ada\n"),
			"a name too long for its line is cut, and no other (%s)" % long)
	var next := RingView.new()
	next.setup(raid)
	t.add_child(next)
	next._unpack(races.courses[0])
	var back: RingView.Run = next.bests.get("square")
	t.check(back != null and absf(back.seconds() - best.seconds()) < 0.001 and back.splits.size() == 4 and absf(back.splits[2] - best.splits[2]) < 0.05,
			"your best is there next time")
	racer.global_position += Vector3(0, 0, 200)
	races.tick(0.0)
	view._process(0.4)
	view._process(0.4)
	t.check(view._run == null and races.chased.is_empty() and not view._hoops.any(func(hoop: RingView.Hoop) -> bool: return hoop.visible), "gone, the sky is empty again")
	for node: Node in [view, next, board[0], board[1]]:
		node.queue_free()
	DirAccess.remove_absolute(FILE)
	RingView.save_path = kept
	Profile.persist = persist
	await t.frames(1)
