extends RefCounted
## Checks the passage between places holds until the new place draws
## smoothly, and never sooner: `Main._smooth` reads a run of frame times as
## settled (all quick, or all alike on a slower computer), a hitch keeps it
## waiting, and headless the lane never waits on drawing. Also that the
## passage's look is drawn once ahead only where something is drawn
## (`Main._warm_passage`). Called from the test runner (`-- --groups
## PassageSmoothTests` runs just these).


static func run(t: Node) -> void:
	print("Passage: held until the new place draws smoothly")
	Profile.reset()
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(10)
	var quick: Array[float] = [16.0, 17.0, 16.5, 16.8]
	t.check(main._smooth(quick), "four quick frames in a row are smooth")
	var hitch: Array[float] = [16.0, 17.0, 240.0, 16.8]
	t.check(not main._smooth(hitch), "a shader compile's long frame among them is not")
	var slow: Array[float] = [52.0, 55.0, 50.0, 54.0]
	t.check(main._smooth(slow), "a slower computer's steady frames are smooth too")
	var few: Array[float] = [16.0, 16.0]
	t.check(not main._smooth(few), "too few frames are not yet a run")
	t.check(main._settled(1.0 / 60.0) == not Look.enabled or Look.enabled,
			"headless there is nothing drawn to wait on")
	if not Look.enabled:
		t.check(main._settled(1.0 / 60.0), "headless the lane clears as soon as the place is dressed")
		for i in 90:
			main._warm_passage(1.0 / 60.0)
		t.check(main._passage_warm_view == null and not main._passage_warmed,
				"and nothing is drawn ahead headless")
	t.check(main.dress_wait >= 20.0, "the lane holds for a long build, not a fixed few seconds")
	main.queue_free()
	await t.frames(3)
