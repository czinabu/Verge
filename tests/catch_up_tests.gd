extends RefCounted
## How many game ticks a drawn frame may catch up on (`Main.solo_catch_up`):
## few with no server involved, so a heavy fight slows a little instead of
## snowballing into many ticks a frame; the engine's default online, where
## the server plays one input a tick. `-- --groups catch_up`.


static func run(t: Node) -> void:
	print("Catch-up: game ticks a frame")
	var was := Engine.max_physics_steps_per_frame
	Profile.reset()
	Profile.welcome_granted = true
	Engine.max_physics_steps_per_frame = 8
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await _drawn(t, 3)
	t.check(Engine.max_physics_steps_per_frame == main.solo_catch_up and main.solo_catch_up < main.ENGINE_CATCH_UP,
			"solo, a frame catches up on at most %d ticks" % Engine.max_physics_steps_per_frame)
	var session := NetSession.new()
	main.sessions.append(session)
	await _drawn(t, 2)
	t.check(Engine.max_physics_steps_per_frame == main.ENGINE_CATCH_UP,
			"with a server's sessions, the engine's default (%d)" % Engine.max_physics_steps_per_frame)
	main.sessions.clear()
	session.free()
	await _drawn(t, 2)
	t.check(Engine.max_physics_steps_per_frame == main.solo_catch_up, "and back to few once there are none")
	main.queue_free()
	await t.frames(5)
	t.check(Engine.max_physics_steps_per_frame == 8, "and the engine's default (8) again once the game is gone")
	Engine.max_physics_steps_per_frame = was


## Waits `count` drawn frames: Main sets the cap in `_process`, and in real
## time one slow drawn frame (the base being built) can hold several
## physics frames, so `t.frames` alone may pass before it runs.
static func _drawn(t: Node, count: int) -> void:
	for i in count:
		await t.get_tree().process_frame
