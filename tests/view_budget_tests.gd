extends RefCounted
## The view's shared update budget (`ViewBudget`, docs/systems/camera-and-views.md
## "The view's update budget"): a job asked every `step` frames runs that
## often, a frame's cap holds back the far work but never past twice its
## step, work wanted every frame always runs, the time between runs is the
## frames' own deltas added up, and how often something in the world is
## brought up to date follows its distance from the camera, the zoom and
## whether the camera frames it. Then the users: a far vehicle is posed
## less often than a near one, the watch card is worked out every frame
## only while it can be seen, and the visor's marks still follow the bodies
## they mark every frame.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const STEPS: Array[int] = [1, 2, 4, 8, 12]


static func run(t: Node) -> void:
	print("View budget: the view's shared upkeep")
	var was_cap := ViewBudget.frame_cap_ms
	var was_on := ViewBudget.enabled
	ViewBudget.enabled = true
	_check_steps(t)
	_check_cap(t)
	_check_off(t)
	ViewBudget.frame_cap_ms = was_cap
	await _check_tiers(t)
	await _check_vehicles(t)
	await _check_watch(t)
	ViewBudget.frame_cap_ms = was_cap
	ViewBudget.enabled = was_on


## Runs of a job asked `asks` times with `step`, each ask a frame of `delta`.
static func _runs(job: ViewBudget.Job, step: int, asks: int, delta := 0.0) -> int:
	var runs := 0
	for i in asks:
		if job.ready(step, delta):
			runs += 1
			job.done()
	return runs


static func _check_steps(t: Node) -> void:
	ViewBudget.frame_cap_ms = 1000.0
	var job := ViewBudget.job("test")
	var first := job.ready(4, 0.0)
	job.done()
	t.check(first, "view budget: a job runs the first time it is asked, whatever its step")
	var runs := _runs(job, 4, 400)
	t.check(runs >= 98 and runs <= 100, "view budget: asked every 4 frames it runs every 4th (%d of 400)" % runs)
	t.check(_runs(ViewBudget.job("test"), 1, 50) == 50, "view budget: asked every frame it runs every frame")
	# Time stepped work gets the frames' own deltas added up.
	var timed := ViewBudget.job("test")
	timed.ready(3, 0.0)
	timed.done()
	var got := -1.0
	for i in 12:
		if timed.ready(3, 0.01):
			got = timed.elapsed
			timed.done()
			break
	var frames_worth := got / 0.01
	t.check(got >= 0.0099 and absf(frames_worth - roundf(frames_worth)) < 0.01,
			"view budget: a run is handed the frames' time since the last (%.3f s)" % got)
	var poked := ViewBudget.job("test")
	poked.ready(12, 0.0)
	poked.done()
	poked.poke()
	var at_once := poked.ready(12, 0.0)
	poked.done()
	t.check(at_once, "view budget: a poked job runs at the next ask, whatever its step")
	var a := ViewBudget.job("test")
	var b := ViewBudget.job("test")
	a.ready(1, 0.0)
	a.done()
	b.ready(1, 0.0)
	b.done()
	var spread := false
	for i in 8:
		var ra := a.ready(4, 0.0)
		if ra:
			a.done()
		var rb := b.ready(4, 0.0)
		if rb:
			b.done()
		spread = spread or ra != rb
	t.check(spread or a.get_instance_id() % 4 == b.get_instance_id() % 4,
			"view budget: jobs made together are spread over their step, not all due on one frame")


static func _check_cap(t: Node) -> void:
	# A cap of nothing: anything less than every frame waits, but never
	# past twice its step; anything every frame still runs.
	ViewBudget.frame_cap_ms = 0.0
	var far := ViewBudget.job("test")
	far.ready(3, 0.0)
	# Give it a cost, so the empty cap has no room for it.
	OS.delay_usec(200)
	far.done()
	ViewBudget.reset_stats()
	var runs := _runs(far, 3, 60)
	t.check(runs >= 9 and runs <= 12, "view budget: over the cap a job waits, but never past twice its step (%d of 60)" % runs)
	t.check(int(ViewBudget.stats().get("test", {}).get("held", 0)) > 0, "view budget: and the times it waited are counted")
	t.check(_runs(ViewBudget.job("test"), 1, 30) == 30, "view budget: work wanted every frame is never held back")
	ViewBudget.frame_cap_ms = 1000.0
	ViewBudget.reset_stats()
	var spent := ViewBudget.job("test")
	spent.ready(1, 0.0)
	OS.delay_usec(300)
	spent.done()
	t.check(ViewBudget.spent_ms() >= 0.25 and float(ViewBudget.stats()["test"].ms) >= 0.25,
			"view budget: a run's time joins the frame's and its name's (%.2f ms)" % ViewBudget.spent_ms())


static func _check_off(t: Node) -> void:
	ViewBudget.enabled = false
	t.check(_runs(ViewBudget.job("test"), 12, 40) == 40, "view budget: switched off, every job runs every frame")
	ViewBudget.enabled = true


static func _check_tiers(t: Node) -> void:
	var stage := Node3D.new()
	stage.name = "ViewBudgetStage"
	t.add_child(stage)
	stage.position = Vector3(0, 0, -3000)
	var thing := Node3D.new()
	t.check(ViewBudget.step_at(thing, STEPS, 12) == 1, "view budget: a thing outside the world is every frame")
	stage.add_child(thing)
	var camera := Camera3D.new()
	camera.fov = 80.0
	stage.add_child(camera)
	camera.make_current()
	await t.frames(1)
	thing.position = Vector3(0, 0, -10)
	var near := ViewBudget.step_at(thing, STEPS, 12)
	thing.position = Vector3(0, 0, -100)
	var mid := ViewBudget.step_at(thing, STEPS, 12)
	thing.position = Vector3(0, 0, -500)
	var far := ViewBudget.step_at(thing, STEPS, 12)
	thing.position = Vector3(0, 0, 100)
	var behind := ViewBudget.step_at(thing, STEPS, 7)
	thing.position = Vector3(0, 0, 10)
	var behind_near := ViewBudget.step_at(thing, STEPS, 7)
	t.check(near == 1 and mid == 4 and far == 12, "view budget: 10 m off every frame, 100 m every 4th, 500 m every 12th (%d, %d, %d)"
			% [near, mid, far])
	t.check(behind == 7 and behind_near == 1, "view budget: out of frame it is the out-of-frame step, but never close by (%d, %d)"
			% [behind, behind_near])
	thing.position = Vector3(0, 0, -100)
	camera.fov = 10.0
	var zoomed := ViewBudget.step_at(thing, STEPS, 12)
	t.check(zoomed == 1, "view budget: a scope brings detail back (100 m through a 10 degree view: every %d)" % zoomed)
	camera.clear_current()
	stage.queue_free()
	await t.frames(1)


static func _check_vehicles(t: Node) -> void:
	var stage := Node3D.new()
	stage.name = "ViewBudgetVehicles"
	t.add_child(stage)
	stage.position = Vector3(0, 0, -4000)
	var ground := StaticBody3D.new()
	ground.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(800, 1, 800)
	ground.add_child(shape)
	ground.position.y = -0.5
	stage.add_child(ground)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(0, 2, 0)
	camera.make_current()
	var near = VehicleScript.new()
	near.setup("bike_scrapper")
	stage.add_child(near)
	near.position = Vector3(0, 0.3, -12)
	var far = VehicleScript.new()
	far.setup("bike_scrapper")
	stage.add_child(far)
	far.position = Vector3(0, 0.3, -300)
	await t.frames(3)
	# Both rolling, so neither rests.
	near.speed = 6.0
	far.speed = 6.0
	var near_job: ViewBudget.Job = near.get("_view_job")
	var far_job: ViewBudget.Job = far.get("_view_job")
	var near_runs := 0
	var far_runs := 0
	for i in 60:
		near.speed = 6.0
		far.speed = 6.0
		await t.frames(1)
		near_runs += 1 if near_job.waited == 0 else 0
		far_runs += 1 if far_job.waited == 0 else 0
	t.check(near_runs >= 58, "view budget: a vehicle 12 m off is posed every frame (%d of 60)" % near_runs)
	t.check(far_runs >= 4 and far_runs <= 12, "view budget: one 300 m off far less often (%d of 60)" % far_runs)
	camera.clear_current()
	stage.queue_free()
	await t.frames(1)


static func _check_watch(t: Node) -> void:
	var raid: Raid = await t._kit_raid(91, ["rifle_carbine"])
	var p := raid.player
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	await t.frames(30)
	var job: ViewBudget.Job = hud.get("_card_job")
	var down_runs := 0
	for i in 60:
		await t.frames(1)
		down_runs += 1 if job.waited == 0 else 0
	t.check(down_runs >= 6 and down_runs <= 12,
			"view budget: with the watch down its card is worked out every %d frames (%d of 60)" % [hud.watch_down_step, down_runs])
	controller.wrist_raised = true
	await t.frames(1)
	var raised_at_once := job.waited == 0
	var up_runs := 0
	for i in 30:
		await t.frames(1)
		up_runs += 1 if job.waited == 0 else 0
	t.check(raised_at_once and up_runs == 30, "view budget: raised, the card is worked out at once and every frame (%d of 30)" % up_runs)
	t.check(not hud.wrist.card.slots.is_empty() and hud.wrist.text().contains("Pack "),
			"view budget: and it carries its icons")
	controller.wrist_raised = false
	# A waypoint set with the watch down is on the card at once.
	hud.set_waypoint({"at": p.global_position + Vector3(40, 0, 0), "title": "Here"})
	await t.frames(1)
	t.check(job.waited == 0, "view budget: a new waypoint has the card worked out at once")
	hud.set_waypoint({})
	await t._end_raid(raid)
