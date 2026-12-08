extends RefCounted
## Checks for the body's momentum (`Actor`, "The body's momentum"): a push
## (a shove, an air dash) is taken back off exactly, a slide's speed carries
## through a jump and into a rig's flight, a fast landing is run off with
## the keys held and stopped with them let go, the keys add no speed in the
## air, a dodge's burst is never carried on, and a rig's cruise eases in.
## All driven by `ActorCommand` alone, as a server would.
## Run from the main test runner. Nothing here starts a server.

const AHEAD := Vector3(0, 0, -1)


static func run(t: Node) -> void:
	print("Momentum")
	await _test_push_against(t)
	await _test_push_into_wall(t)
	await _test_set_from_outside(t)
	await _test_slide_jump(t)
	await _test_landing(t)
	await _test_air_keys(t)
	await _test_dash_not_carried(t)
	await _test_into_glide(t)
	await _test_rig_bite(t)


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


## A floor 300 m long whose top is at y 0, and an actor at `height` over
## its near end, facing down it (-Z).
static func _ground(t: Node, kit: Array, height := 0.05) -> Array:
	var arena := Node3D.new()
	t.add_child(arena)
	arena.position = Vector3(0, 3000, 0)
	_box(arena, Vector3(60, 1, 300), Vector3(0, -0.5, -120))
	var actor := Actor.new()
	arena.add_child(actor)
	Loadout.equip(actor, kit)
	actor.position = Vector3(0, height, 0)
	actor.ground_map = arena
	return [arena, actor]


static func _tick(t: Node, n := 1) -> void:
	for i in n:
		await t.get_tree().physics_frame


static func _flat(actor: Actor) -> Vector3:
	return Vector3(actor.velocity.x, 0.0, actor.velocity.z)


## Clears the one-tick presses, as the controller does every tick.
static func _clear(actor: Actor) -> void:
	actor.cmd.jump_pressed = false
	actor.cmd.slide = false
	actor.cmd.dash = false
	actor.cmd.sprint_pressed = false


## Sprints ahead until at speed.
static func _run_up(t: Node, actor: Actor) -> void:
	await _tick(t, 20)
	actor.cmd.move = Vector2(0, 1)
	actor.cmd.sprint = true
	await _tick(t, 30)


## Sprints, slides and jumps out of the slide on its next tick. Returns the
## flat speed the jump left the ground with.
static func _slide_jump(t: Node, actor: Actor) -> float:
	await _run_up(t, actor)
	actor.cmd.slide = true
	await _tick(t)
	_clear(actor)
	await _tick(t)
	actor.cmd.jump_pressed = true
	actor.cmd.jump = true
	await _tick(t)
	_clear(actor)
	return _flat(actor).length()


## A shove against the way a body flies costs it nothing once it is over
## (it used to take the shove's whole speed off for good).
static func _test_push_against(t: Node) -> void:
	var made := _ground(t, ["pistol_service", "frame_trooper"], 40.0)
	var actor: Actor = made[1]
	await _tick(t, 2)
	actor.velocity = AHEAD * 8.0
	await _tick(t)
	actor.shove(-AHEAD * 6.0, 0.3)
	await _tick(t, 3)
	var during := _flat(actor).dot(AHEAD)
	await _tick(t, 30)
	var after := _flat(actor).dot(AHEAD)
	t.check(during < 4.5, "a shove against a falling body slows it while it lasts (%.1f m/s)" % during)
	t.check(absf(after - 8.0) < 0.05, "and costs it nothing once it is over (%.2f of 8 m/s)" % after)
	# And one along it leaves nothing behind.
	actor.shove(AHEAD * 6.0, 0.3)
	await _tick(t, 30)
	after = _flat(actor).dot(AHEAD)
	t.check(absf(after - 8.0) < 0.05, "a shove along it leaves nothing behind (%.2f of 8 m/s)" % after)
	made[0].queue_free()


## A push into a wall is stopped by it and leaves no speed either way.
static func _test_push_into_wall(t: Node) -> void:
	var made := _ground(t, ["pistol_service", "frame_trooper"])
	var actor: Actor = made[1]
	_box(made[0], Vector3(20, 6, 1), Vector3(0, 3, -1.2))
	await _tick(t, 20)
	var at := actor.global_position
	actor.shove(AHEAD * 8.0, 0.3)
	await _tick(t, 30)
	t.check(actor.global_position.distance_to(at) < 0.5 and _flat(actor).length() < 0.05,
			"a shove into a wall is stopped and leaves no speed (%.2f m/s, %.2f m)"
			% [_flat(actor).length(), actor.global_position.distance_to(at)])
	made[0].queue_free()


## A velocity set from outside in the middle of a push (the netcode, a
## teleport's stop) is never turned round by taking the push off it.
static func _test_set_from_outside(t: Node) -> void:
	var made := _ground(t, ["pistol_service", "frame_trooper"], 40.0)
	var actor: Actor = made[1]
	await _tick(t, 2)
	actor.shove(AHEAD * 6.0, 0.4)
	await _tick(t, 3)
	actor.velocity = Vector3.ZERO
	await _tick(t, 40)
	t.check(_flat(actor).length() < 0.05,
			"stopped from outside in a shove, the body stays stopped after it (%.2f m/s)" % _flat(actor).length())
	made[0].queue_free()


## Sprint, slide, jump: the slide's speed carries through the air with the
## key held (it used to be braked back to a sprint).
static func _test_slide_jump(t: Node) -> void:
	var made := _ground(t, ["pistol_service", "frame_trooper"])
	var actor: Actor = made[1]
	var off := await _slide_jump(t, actor)
	t.check(off > actor.sprint_speed + 0.5, "a jump out of a slide leaves faster than a sprint (%.1f m/s)" % off)
	await _tick(t, 20)
	var air := _flat(actor).length()
	t.check(not actor.is_on_floor() and air > actor.sprint_speed + 0.3 and air <= off + 0.01,
			"and carries it through the air with the key held (%.1f of %.1f m/s)" % [air, off])
	made[0].queue_free()


## Landing fast: held along it the speed is run off, let go the feet plant.
static func _test_landing(t: Node) -> void:
	var took := {}
	var runner := _ground(t, ["pistol_service", "frame_trooper"])
	await _run_up(t, runner[1])
	var legs := _flat(runner[1]).length()
	runner[0].queue_free()
	for held: bool in [true, false]:
		var made := _ground(t, ["pistol_service", "frame_trooper"], 3.0)
		var actor: Actor = made[1]
		await _tick(t, 2)
		actor.velocity = AHEAD * 16.0
		actor.cmd.move = Vector2(0, 1)
		actor.cmd.sprint = true
		while not actor.is_on_floor():
			await _tick(t)
		if not held:
			actor.cmd.move = Vector2.ZERO
		var goal := legs if held else 0.0
		var ticks := 0
		while _flat(actor).length() > goal + 0.05 and ticks < 300:
			await _tick(t)
			ticks += 1
		took[held] = ticks / 60.0
		if held:
			await _tick(t, 30)
			t.check(absf(_flat(actor).length() - legs) < 0.1,
					"run off, it settles at a sprint (%.1f m/s)" % _flat(actor).length())
		made[0].queue_free()
	t.check(took[true] > 0.2 and took[true] < 0.6, "a fast landing is run off with the key held (%.2f s)" % took[true])
	t.check(took[false] < 0.35, "and stopped as ever with the keys let go (%.2f s)" % took[false])


## Keys in the air turn the momentum and never add to it.
static func _test_air_keys(t: Node) -> void:
	var made := _ground(t, ["pistol_service", "frame_trooper"], 30.0)
	var actor: Actor = made[1]
	await _tick(t, 2)
	actor.velocity = AHEAD * 9.0
	actor.cmd.sprint = true
	var most := 0.0
	for i in 80:
		# Weaving, as a strafe-jumper would.
		actor.cmd.move = Vector2(1.0 if (i / 6) % 2 == 0 else -1.0, 1.0)
		await _tick(t)
		most = maxf(most, _flat(actor).length())
	t.check(most <= actor.sprint_speed + 0.01, "weaving in the air adds no speed over a sprint (%.2f m/s)" % most)
	actor.cmd.move = Vector2(0, -1)
	await _tick(t, 60)
	t.check(_flat(actor).dot(AHEAD) < 0.0, "pulling back still brakes and turns it")
	made[0].queue_free()


## A dodge's burst in the air comes back down, keys held or not (let go,
## it used to drift on at the dash's speed for the whole fall).
static func _test_dash_not_carried(t: Node) -> void:
	for held: bool in [true, false]:
		var made := _ground(t, ["pistol_service", "frame_trooper"], 60.0)
		var actor: Actor = made[1]
		await _tick(t, 2)
		actor.velocity = AHEAD * 5.0
		actor.cmd.move = Vector2(0, 1)
		actor.cmd.dash = true
		await _tick(t)
		_clear(actor)
		await _tick(t, 4)
		var burst := _flat(actor).length()
		if not held:
			actor.cmd.move = Vector2.ZERO
		await _tick(t, 60)
		var after := _flat(actor).length()
		t.check(burst > 15.0 and after < actor.walk_speed + 0.5,
				"an air dash's burst is not carried on, keys %s (%.1f then %.1f m/s)"
				% ["held" if held else "let go", burst, after])
		made[0].queue_free()


## A slide's speed goes on into the wings' glide, which never brakes it.
static func _test_into_glide(t: Node) -> void:
	var made := _ground(t, ["pistol_service", "frame_trooper", "wings_glide"])
	var actor: Actor = made[1]
	var off := await _slide_jump(t, actor)
	var spread := 0.0
	var least := INF
	for i in 90:
		await _tick(t)
		if actor.is_on_floor():
			break
		if actor.flight.is_gliding and spread == 0.0:
			spread = _flat(actor).length()
		if spread > 0.0:
			least = minf(least, _flat(actor).length())
	t.check(spread > off - 0.3, "a slide's jump reaches the wings with its speed (%.1f of %.1f m/s)" % [spread, off])
	t.check(least >= spread - 0.01, "and the glide takes it on, never braking it (least %.1f m/s)" % least)
	made[0].queue_free()


## A jetpack lit from a fall at speed takes hold over a moment.
static func _test_rig_bite(t: Node) -> void:
	var kept := {}
	for blend: float in [0.15, 0.0]:
		var made := _ground(t, ["pistol_service", "frame_trooper", "jetpack_mk1"], 80.0)
		var actor: Actor = made[1]
		actor.flight_blend = blend
		await _tick(t, 2)
		actor.velocity = AHEAD * 18.0 + Vector3.DOWN * 10.0
		await _tick(t)
		actor.cmd.secondary = true
		await _tick(t, 6)
		kept[blend] = _flat(actor).length()
		await _tick(t, 120)
		t.check(actor.flight.is_hovering and absf(actor.velocity.y) < 0.5 and _flat(actor).length() < 0.5,
				"lit with no key held, the jets still bring it to a stop (blend %.2f)" % blend)
		made[0].queue_free()
	t.check(kept[0.15] > kept[0.0] + 0.3,
			"a hover lit at speed bites over a moment (%.1f against %.1f m/s kept)" % [kept[0.15], kept[0.0]])
	# Inside the rig's own speed the jets answer in full at once.
	var stop := {}
	for blend: float in [0.15, 0.0]:
		var made := _ground(t, ["pistol_service", "frame_trooper", "jetpack_mk1"], 80.0)
		var actor: Actor = made[1]
		actor.flight_blend = blend
		await _tick(t, 2)
		actor.velocity = AHEAD * 6.0
		await _tick(t)
		actor.cmd.secondary = true
		await _tick(t, 6)
		stop[blend] = _flat(actor).length()
		made[0].queue_free()
	t.check(is_equal_approx(stop[0.15], stop[0.0]), "inside its own speed a tap of the jets brakes in full at once (%.2f m/s)" % stop[0.15])
