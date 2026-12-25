extends RefCounted
## Threads of the art's own for its long jobs: armor built and laid on a body,
## how worn gear sits, a map's pieces. Not the engine's worker threads
## (`WorkerThreadPool`), which the physics step hands its work to and waits
## for every tick: with each of those on a piece of armor, a tick took as long
## as the piece, over 100 ms. Files loading and other odd jobs stay there.
##
## Asked and answered on the game's own thread. A server dresses nothing, so
## it never has them.

class Job:
	var work: Callable
	var done := false


## How many jobs are worked on side by side: on half the cores, and on a small
## computer all but one.
static var most := maxi(OS.get_processor_count() / 2, clampi(OS.get_processor_count() - 1, 1, 3))
static var _threads: Array[Thread] = []
static var _waiting: Array[Job] = []
static var _begun := 0
static var _closing := false
## Held while anything above is read or changed, and by a job as it ends, so
## what it made is there for whoever sees it done.
static var _lock := Mutex.new()
static var _wake := Semaphore.new()


## Has `work` done, after those already waiting, or before them if `first`.
static func start(work: Callable, first := false) -> Job:
	var job := Job.new()
	job.work = work
	_lock.lock()
	if first:
		_waiting.push_front(job)
	else:
		_waiting.push_back(job)
	var short := _threads.size() < most and _begun + _waiting.size() > _threads.size()
	_lock.unlock()
	if short:
		_closing = false
		var thread := Thread.new()
		thread.start(_run, Thread.PRIORITY_LOW)
		_threads.append(thread)
	_wake.post()
	return job


## Whether one started now would be worked on at once. What can wait asks
## again next frame, so it never stands in the way of what cannot.
static func has_room() -> bool:
	_lock.lock()
	var room := _begun + _waiting.size() < most
	_lock.unlock()
	return room


static func is_done(job: Job) -> bool:
	_lock.lock()
	var done := job.done
	_lock.unlock()
	return done


## Lets go of a `job` nobody wants any more: never begun if no thread has got
## to it, and otherwise its thread ends it with nobody waiting.
static func drop(job: Job) -> void:
	_lock.lock()
	_waiting.erase(job)
	_lock.unlock()


## Sees `job` through: done here if no thread has got to it, or waited for.
static func finish(job: Job) -> void:
	_lock.lock()
	var ours := job in _waiting
	_waiting.erase(job)
	_lock.unlock()
	if ours:
		job.work.call()
		job.done = true
	while not is_done(job):
		OS.delay_msec(1)


## At quit: lets go of what has not begun, and waits for the rest.
static func release() -> void:
	_lock.lock()
	for job in _waiting:
		job.done = true
	_waiting.clear()
	_closing = true
	_lock.unlock()
	for thread in _threads:
		_wake.post()
	for thread in _threads:
		thread.wait_to_finish()
	_threads.clear()


static func _run() -> void:
	while true:
		_wake.wait()
		_lock.lock()
		var job: Job = null if _waiting.is_empty() else _waiting.pop_front()
		var over := _closing and job == null
		if job != null:
			_begun += 1
		_lock.unlock()
		if over:
			return
		if job == null:
			continue
		job.work.call()
		_lock.lock()
		job.work = Callable()
		job.done = true
		_begun -= 1
		_lock.unlock()
