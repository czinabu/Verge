extends RefCounted
## The art's own threads (`LongJobs`): jobs go in the order they are asked
## for, one that everything waits for ahead of the rest, one nobody wants any
## more not at all, and none of them on the engine's worker threads, which
## physics hands its work to and waits for every tick.
## `-- --groups long_jobs` runs just these.

const LongJobs := preload("res://core/visual/long_jobs.gd")


static func run(t: Node) -> void:
	print("The art's own threads")
	t.check(LongJobs.most >= 1 and LongJobs.most < maxi(OS.get_processor_count(), 2),
			"they leave a core for the game (%d on %d)" % [LongJobs.most, OS.get_processor_count()])
	await _idle(t)
	await _check_order(t)
	await _check_engine_free(t)
	await _check_quit(t)


## In real time: with `--fixed-fps` a frame passes in none.
static func _until(t: Node, done: Callable) -> bool:
	var give_up := Time.get_ticks_msec() + 20000
	while not done.call() and Time.get_ticks_msec() < give_up:
		await t.get_tree().process_frame
	return done.call()


## Whatever an earlier group left them with is done.
static func _idle(t: Node) -> void:
	await _until(t, func() -> bool: return LongJobs._begun == 0 and LongJobs._waiting.is_empty())


## Puts every thread on a job that waits for `gate`.
static func _hold(t: Node, gate: Semaphore) -> Array[LongJobs.Job]:
	var holding: Array[LongJobs.Job] = []
	for i in LongJobs.most:
		holding.append(LongJobs.start(gate.wait))
	await _until(t, func() -> bool: return LongJobs._begun == LongJobs.most)
	return holding


static func _check_order(t: Node) -> void:
	var gate := Semaphore.new()
	t.check(LongJobs.has_room(), "with nothing to do there is room")
	var holding := await _hold(t, gate)
	t.check(not LongJobs.has_room(), "with every thread at work there is none")
	var done := []
	var job := func(what: String) -> LongJobs.Job:
		return LongJobs.start(func() -> void: done.append([what, OS.get_thread_caller_id()]), what.begins_with("first"))
	var second: LongJobs.Job = job.call("second")
	var unwanted: LongJobs.Job = job.call("unwanted")
	var hurried: LongJobs.Job = job.call("hurried")
	var last: LongJobs.Job = job.call("last")
	job.call("first")
	job.call("first too")
	t.check(LongJobs.drop(unwanted), "one no thread has got to is let go of for good")
	LongJobs.finish(hurried)
	t.check(done == [["hurried", OS.get_main_thread_id()]] and LongJobs.is_done(hurried) and not LongJobs.is_done(second),
			"one that cannot wait for a thread is done there and then")
	# One thread let go works through the rest, one after another.
	gate.post()
	await _until(t, func() -> bool: return LongJobs.is_done(last))
	t.check(done.map(func(each: Array) -> String: return each[0]) == ["hurried", "first", "first too", "second", "last"],
			"the rest go in the order asked for, the first ones ahead of them and the dropped one never (%s)"
			% ", ".join(done.map(func(each: Array) -> String: return each[0])))
	t.check(done.slice(1).all(func(each: Array) -> bool: return each[1] != OS.get_main_thread_id()), "on another thread")
	# Dropped while a thread is at it: it ends with nobody waiting.
	var began := Time.get_ticks_msec()
	var unbegun := LongJobs.drop(holding[-1])
	t.check(not unbegun and Time.get_ticks_msec() - began < 100, "dropping one that has begun waits for nothing, and says so")
	gate.post(LongJobs.most)
	await _idle(t)
	t.check(holding.all(LongJobs.is_done), "and its thread ends it")


## The engine's workers, all of them, are there for physics with every one of
## these at work.
static func _check_engine_free(t: Node) -> void:
	var gate := Semaphore.new()
	await _hold(t, gate)
	for i in OS.get_processor_count():
		LongJobs.start(gate.wait)
	var cores := OS.get_processor_count()
	var ran := [0]
	var lock := Mutex.new()
	var task := WorkerThreadPool.add_group_task(func(_i: int) -> void:
		lock.lock()
		ran[0] += 1
		lock.unlock(), cores, cores, true)
	var free := await _until(t, func() -> bool: return WorkerThreadPool.is_group_task_completed(task))
	var ticks := Engine.get_physics_frames()
	await t.frames(3)
	t.check(free and ran[0] == cores and Engine.get_physics_frames() >= ticks + 3,
			"with more long jobs than cores the engine's own workers are free, and the game ticks on")
	gate.post(cores + LongJobs.most)
	WorkerThreadPool.wait_for_group_task_completion(task)
	await _idle(t)


## At quit what has not begun is let go, the rest is seen through, and
## nothing is left running (`Look._exit_tree`).
static func _check_quit(t: Node) -> void:
	var gate := Semaphore.new()
	var holding := await _hold(t, gate)
	var ran := []
	var waiting := LongJobs.start(func() -> void: ran.append(true))
	# The running ones go on once the waiting one is let go: it stands waiting
	# for them, so somebody else has to see to that.
	var opener := Thread.new()
	opener.start(func() -> void:
		while not LongJobs._closing:
			OS.delay_msec(1)
		gate.post(LongJobs.most))
	LongJobs.release()
	opener.wait_to_finish()
	t.check(LongJobs._threads.is_empty() and holding.all(LongJobs.is_done) and LongJobs.is_done(waiting) and ran.is_empty(),
			"at quit the running ones end and the waiting one never begins")
	var again := LongJobs.start(func() -> void: ran.append(true))
	t.check(await _until(t, func() -> bool: return LongJobs.is_done(again)) and ran.size() == 1, "asked again, they start again")
