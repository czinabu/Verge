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
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(5)
	# Main sets the cap in its own _process: wait out a whole drawn frame,
	# since the physics ticks above can all fall inside the first one.
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(Engine.max_physics_steps_per_frame == main.solo_catch_up and main.solo_catch_up < main.ENGINE_CATCH_UP,
			"solo, a frame catches up on at most %d ticks" % Engine.max_physics_steps_per_frame)
	var session := NetSession.new()
	main.sessions.append(session)
	await t.frames(2)
	t.check(Engine.max_physics_steps_per_frame == main.ENGINE_CATCH_UP,
			"with a server's sessions, the engine's default (%d)" % Engine.max_physics_steps_per_frame)
	main.sessions.clear()
	session.free()
	await t.frames(2)
	t.check(Engine.max_physics_steps_per_frame == main.solo_catch_up, "and back to few once there are none")
	main.queue_free()
	await t.frames(5)
	Engine.max_physics_steps_per_frame = was
