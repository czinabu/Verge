extends RefCounted
## The `arrival_dressing` checks: standing a world up is never one long
## frame. Its decoration (`Look.dressing`) is built a slice at a time while
## the lane between worlds covers the view (`Look.spread_dressing`,
## `Look.breathe`), and the lane runs on until it is done before it jumps
## and clears onto the place (`Main._still_dressing`).
## The test runner finds this file by itself.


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
	var holder := Node3D.new()
	t.add_child(holder)
	var dressing := Look.dressing(holder)
	main.go_home()
	await t.frames(30)
	var cover: ColorRect = main._cover
	t.check(main._travelling and not main._lane._jumping and cover.color.a >= 0.99,
			"the place stands but is still being dressed: the lane runs on")
	Look.dressed(dressing)
	await t.frames(3)
	t.check(main._lane._jumping and not Look.spread_dressing,
			"dressed, the lane jumps, and anything still to build is built at once")
	t.check(await t._wait_until(func() -> bool: return cover.color.a < 0.01,
			int((main.arrival_hold + main.arrival_fade) * 60.0) + 30), "then it clears onto the place")

	# A decoration that never finishes cannot keep you in the lane.
	main.dress_wait = 0.3
	main._show_travel("Going home...")
	await t.frames(2)
	var stuck := Look.dressing(holder)
	main.go_home()
	t.check(await t._wait_until(func() -> bool: return main._lane._jumping, 60),
			"past `dress_wait` the lane clears anyway")
	Look.dressed(stuck)
	holder.queue_free()
	await t.frames(70)
	main.queue_free()
	await t.frames(2)
	t.check(not Look.spread_dressing, "with the game gone nothing is left spreading")
