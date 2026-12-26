extends RefCounted
## The `arrival_dressing` checks: standing a world up is never one long
## frame. Its decoration (`Look.dressing`) is built a slice at a time while
## the lane between worlds covers the view (`Look.spread_dressing`,
## `Look.breathe`), and the lane runs on until it is done before it jumps
## and clears onto the place (`Main._still_dressing`). A safe zone's people
## count too (`PlazaLocals._populate`): each is a dressed body, so they stand
## up one slice at a time under the lane, never all in one frame.
## The test runner finds this file by itself.

const PlazaLocals := preload("res://core/social/plaza_locals.gd")


static func run(t: Node) -> void:
	print("Arrival dressing")
	# Off, a decoration loop never waits.
	Look.spread_dressing = false
	var map := Node3D.new()
	t.add_child(map)
	var art := Look.dressing(map)
	t.check(art.name == "Dressing" and art.get_parent() == map and Look.is_dressing(),
			"a map's decoration goes under its Dressing, counted as being dressed")
	var began := Engine.get_process_frames()
	for i in 200:
		await Look.breathe(art)
	t.check(Engine.get_process_frames() == began, "with nothing covering the view it is built at once")

	# On, a loop that has used up the frame's slice waits for the next.
	Look.spread_dressing = true
	var slice := Look.dress_slice_ms
	Look.dress_slice_ms = 0.0
	began = Engine.get_process_frames()
	var steps := 0
	for i in 3:
		if not await Look.breathe(art):
			break
		steps += 1
	t.check(steps == 3 and Engine.get_process_frames() >= began + 2, "under the lane it is built a slice a frame")
	Look.dressed(art)
	t.check(not Look.is_dressing(), "and once done it is no longer counted")

	# A map freed halfway stops its decoration and is forgotten.
	var gone := Look.dressing(map)
	var left := [true]
	var loop := func() -> void:
		for i in 10:
			if not await Look.breathe(gone):
				left[0] = false
				return
	loop.call()
	map.queue_free()
	await t.frames(3)
	t.check(not left[0] and not Look.is_dressing(), "a map freed while it is being dressed stops it, and is forgotten")

	# A safe zone's people: at once off the lane, a slice at a time on it,
	# and the same crowd either way.
	var plaza := Raid.new()
	t.add_child(plaza)
	plaza.start_server(Worlds.social_world(), 5)
	Look.spread_dressing = false
	var at_once := PlazaLocals.new()
	at_once.clock_override = 1000.0
	at_once.setup(plaza)
	plaza.add_child(at_once)
	var full := at_once.locals.size()
	t.check(full >= 20 and not Look.is_dressing(), "off the lane a safe zone's people stand up at once (%d)" % full)
	Look.spread_dressing = true
	var spread := PlazaLocals.new()
	spread.clock_override = 1000.0
	spread.setup(plaza)
	plaza.add_child(spread)
	await t.frames(2)
	t.check(spread.process_mode == Node.PROCESS_MODE_DISABLED,
			"while they stand up under the lane they hold still, so frames do not grow with the crowd")
	t.check(Look.is_dressing() and spread.locals.size() < full,
			"under the lane they come a few a frame (%d of %d so far), counted as the place being dressed" % [spread.locals.size(), full])
	var waited := 0
	var waking := false
	while Look.is_dressing() and waited < 400:
		await t.frames(1)
		waited += 1
		if spread.locals.size() == full and spread.process_mode == Node.PROCESS_MODE_INHERIT:
			var awake := spread.locals.filter(func(e: Dictionary) -> bool:
				return (e.actor as Node).process_mode != Node.PROCESS_MODE_DISABLED).size()
			waking = waking or (awake > 0 and awake < full)
	var same := spread.locals.size() == full and spread.talkers.size() == at_once.talkers.size()
	for i in mini(full, spread.locals.size()):
		var mine: Dictionary = spread.locals[i]
		var theirs: Dictionary = at_once.locals[i]
		same = same and is_equal_approx(float(mine.offset), float(theirs.offset)) \
				and mine.routine.sample(1000.0).pos.is_equal_approx(theirs.routine.sample(1000.0).pos)
	t.check(not Look.is_dressing() and same, "then all of them, the same crowd as at once (%d frames)" % waited)
	t.check(spread.process_mode == Node.PROCESS_MODE_INHERIT, "and once all are up they live their day")
	t.check(waking and spread.locals.all(func(e: Dictionary) -> bool:
			return (e.actor as Node).process_mode == Node.PROCESS_MODE_INHERIT),
			"woken a few a frame, never the whole crowd's first pose in one frame")
	Look.spread_dressing = false
	plaza.queue_free()
	await t.frames(2)

	# The Concourse arriving over the network (a client's copy, built from
	# the server's word): under the lane it is built a step a frame, the
	# lane held up until it stands (Caleb's 1.6 s frame, the whole place
	# built inside one message).
	var whole := Raid.new()
	t.add_child(whole)
	whole.start_client(Worlds.social_world())
	var portals_whole := whole.map.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.is_in_group("portal")).size()
	t.check(not Look.is_building(whole.map) and portals_whole > 0,
			"off the lane a client's Concourse is built at once (%d portals)" % portals_whole)
	whole.queue_free()
	await t.frames(2)
	Look.spread_dressing = true
	var stepped := Raid.new()
	t.add_child(stepped)
	stepped.start_client(Worlds.social_world())
	var ground := stepped.map.get_node_or_null("Geometry")
	t.check(Look.is_building(stepped.map) and Look.is_dressing() and ground != null and not stepped.is_physics_processing(),
			"under the lane it is built a step a frame, counted as the place being dressed, and the raid waits for it")
	# In real time: with `--fixed-fps` a frame passes in none, and the shapes
	# worked out on other threads take as long as they take.
	var frames := 0
	var give_up := Time.get_ticks_msec() + 20000
	while Look.is_building(stepped.map) and Time.get_ticks_msec() < give_up:
		await t.frames(1)
		frames += 1
	var portals := stepped.map.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.is_in_group("portal")).size()
	t.check(frames >= 5 and not Look.is_building(stepped.map) and portals == portals_whole,
			"then it stands, the same place as at once (%d frames, %d portals)" % [frames, portals])
	Look.spread_dressing = false
	stepped.queue_free()
	await t.frames(2)
	Look.dress_slice_ms = slice
	Look.spread_dressing = false

	# In the game: the lane holds until the place is dressed.
	Profile.reset()
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(20)
	var target: WorldDef = Worlds.raid_worlds()[0]
	main._show_travel("Travelling to %s..." % target.display_name, target)
	await t.frames(2)
	t.check(Look.spread_dressing, "stepping into the lane, any world built under it is dressed in slices")
	var view: Viewport = main.get_viewport()
	t.check(view.disable_3d, "and the view does not draw the place behind the lane")
	var holder := Node3D.new()
	t.add_child(holder)
	var dressing := Look.dressing(holder)
	main.go_home()
	await t.frames(30)
	var cover: ColorRect = main._cover
	t.check(main._travelling and not main._lane._jumping and cover.color.a >= 0.99,
			"the place stands but is still being dressed: the lane runs on")
	t.check(view.disable_3d, "and the half-built place is still not drawn")
	Look.dressed(dressing)
	await t.frames(3)
	t.check(main._lane._jumping and not Look.spread_dressing,
			"dressed, the lane jumps, and spreading ends with the decoration")
	t.check(not view.disable_3d and cover.color.a >= 0.99, "and the place is drawn before the lane clears")
	t.check(await t._wait_until(func() -> bool: return cover.color.a < 0.01,
			int((main.arrival_hold + main.arrival_fade) * 60.0) + 30), "then it clears onto the place")

	# A decoration that never finishes cannot keep you in the lane.
	main.dress_wait = 0.3
	main._show_travel("Going home...")
	await t.frames(2)
	var stuck := Look.dressing(holder)
	main.go_home()
	t.check(await t._wait_until(func() -> bool: return main._lane._jumping, 60) and not view.disable_3d,
			"past `dress_wait` the lane clears anyway, onto a place that is drawn")
	await t.frames(5)
	t.check(Look.spread_dressing, "and what is left goes on a slice a frame, never all in one frame")
	Look.dressed(stuck)
	await t.frames(3)
	t.check(not Look.spread_dressing, "once it is dressed, spreading ends")
	holder.queue_free()
	await t.frames(70)

	# A trip that comes to nothing once its people have left, and one the
	# game is closed in.
	main._leaving = true
	await t.frames(2)
	var hidden := view.disable_3d
	main._leaving = false
	await t.frames(2)
	t.check(hidden and not view.disable_3d and main.base != null, "a trip that comes to nothing draws the place you never left again")
	await t.frames(70)
	main._show_travel("Going home...")
	await t.frames(2)
	hidden = view.disable_3d
	main.queue_free()
	await t.frames(2)
	t.check(hidden and not view.disable_3d, "with the game gone in the lane, the view it drew into draws again")
	t.check(not Look.spread_dressing, "and nothing is left spreading")
