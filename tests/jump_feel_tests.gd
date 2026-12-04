extends RefCounted
## Checks for the jump's feel (`Actor`): coyote time off a ledge, the jump
## buffer before a landing, the short hop on a released key and walking up
## a curb. All driven by `ActorCommand` alone, as a server would.
## Run from the main test runner. Nothing here starts a server.


static func run(t: Node) -> void:
	print("Jump feel")
	await _test_short_hop(t)
	await _test_coyote(t)
	await _test_buffer(t)
	await _test_step_up(t)


static func _box(parent: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.position = at
	parent.add_child(body)


## A floor 40 m wide whose top is at y 0, and an actor standing on it.
static func _ground(t: Node) -> Array:
	var arena := Node3D.new()
	t.add_child(arena)
	_box(arena, Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	var actor := Actor.new()
	arena.add_child(actor)
	Loadout.equip(actor, ["pistol_service", "frame_trooper"])
	actor.position = Vector3(0, 0.05, 0)
	actor.ground_map = arena
	return [arena, actor]


static func _settle(t: Node, actor: Actor) -> void:
	for i in 20:
		await t.get_tree().physics_frame
	actor.velocity = Vector3.ZERO


static func _tick(t: Node) -> void:
	await t.get_tree().physics_frame


## Peak height of a jump whose key is held `hold` ticks (`bot`: a press
## with the key never held, as a bot's brain sends).
static func _peak(t: Node, hold: int, bot := false) -> float:
	var made := _ground(t)
	var actor: Actor = made[1]
	await _settle(t, actor)
	var start := actor.global_position.y
	var top := start
	for i in 90:
		actor.cmd.jump_pressed = i == 0
		actor.cmd.jump = not bot and i < hold
		await _tick(t)
		top = maxf(top, actor.global_position.y)
	made[0].queue_free()
	return top - start


static func _test_short_hop(t: Node) -> void:
	var full := await _peak(t, 90)
	var tap := await _peak(t, 3)
	var bot := await _peak(t, 0, true)
	t.check(full > 1.0, "a held jump rises over a meter (%.2f m)" % full)
	t.check(tap < full * 0.7, "a tapped jump is a short hop (%.2f against %.2f m)" % [tap, full])
	t.check(absf(bot - full) < 0.05, "a press with the key never held jumps in full (%.2f m)" % bot)


## Walks off a ledge, then presses jump `after` seconds later; returns
## whether it rose.
static func _ledge_jump(t: Node, after: float) -> bool:
	var arena := Node3D.new()
	t.add_child(arena)
	# A ledge 3 m up that ends at z = -2, open air (and far ground) past it.
	_box(arena, Vector3(6, 1, 6), Vector3(0, 2.5, 1))
	_box(arena, Vector3(40, 1, 40), Vector3(0, -10.5, 0))
	var actor := Actor.new()
	arena.add_child(actor)
	Loadout.equip(actor, ["pistol_service", "frame_trooper"])
	actor.position = Vector3(0, 3.05, 0)
	actor.ground_map = arena
	await _settle(t, actor)
	var off := -1.0
	var rose := false
	for i in 120:
		actor.cmd.move = Vector2(0, 1)
		var pressing := off >= 0.0 and off >= after and not rose and actor.cmd.jump == false
		actor.cmd.jump_pressed = pressing
		actor.cmd.jump = pressing
		await _tick(t)
		if pressing:
			rose = actor.velocity.y > 1.0
			break
		if off >= 0.0:
			off += 1.0 / Engine.physics_ticks_per_second
		elif not actor.is_on_floor():
			off = 0.0
	arena.queue_free()
	return rose


static func _test_coyote(t: Node) -> void:
	t.check(await _ledge_jump(t, 0.05), "a jump just off a ledge still jumps (coyote time)")
	t.check(not await _ledge_jump(t, 0.3), "a jump long after leaving a ledge does not")


static func _test_buffer(t: Node) -> void:
	var made := _ground(t)
	var actor: Actor = made[1]
	await _settle(t, actor)
	# Dropped from 1.5 m: about 0.39 s down. Press 0.05 s before landing.
	actor.global_position.y = 1.5
	var land_at := sqrt(2.0 * 1.5 / actor.gravity)
	var press_tick := int((land_at - 0.05) * Engine.physics_ticks_per_second)
	var jumped := false
	for i in 60:
		actor.cmd.jump_pressed = i == press_tick
		actor.cmd.jump = i >= press_tick
		await _tick(t)
		if i > press_tick and actor.velocity.y > actor.jump_velocity * 0.5:
			jumped = true
			break
	t.check(jumped, "a press just before landing jumps on landing (jump buffer)")
	made[0].queue_free()


## Walks into a ledge `high` meters tall; returns how high the actor ends.
static func _walk_into(t: Node, high: float) -> float:
	var made := _ground(t)
	var arena: Node3D = made[0]
	var actor: Actor = made[1]
	_box(arena, Vector3(6, high, 20), Vector3(0, high * 0.5, -12))
	await _settle(t, actor)
	for i in 90:
		actor.cmd.move = Vector2(0, 1)
		await _tick(t)
	var y := actor.global_position.y
	arena.queue_free()
	return y


static func _test_step_up(t: Node) -> void:
	var curb := await _walk_into(t, 0.3)
	t.check(curb > 0.25, "walking into a 0.3 m curb steps up onto it (%.2f m)" % curb)
	var wall := await _walk_into(t, 0.6)
	t.check(wall < 0.1, "a 0.6 m ledge still stops a walk (%.2f m)" % wall)
