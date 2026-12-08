extends RefCounted
## Checks for vaulting and mantling (`Actor._try_vault`): jump pressed while
## running into a waist-high wall vaults it, into a chest-high block mantles
## onto it, and nothing too tall, too low, under a low roof or not pushed
## into does either. All driven by `ActorCommand` alone, as a server would,
## and the same twice over, so a client predicts it.
## Run from the main test runner. Nothing here starts a server.


static func run(t: Node) -> void:
	print("Vault")
	await _test_vault(t)
	await _test_mantle(t)
	await _test_refusals(t)
	await _test_same_twice(t)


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


## A floor whose top is at y 0, an obstacle `size` whose near face stands
## 1.6 m ahead (north, -Z) of an actor on it, and a roof over the obstacle
## at `roof` (none when 0). Returns [arena, actor].
static func _course(t: Node, size: Vector3, roof := 0.0) -> Array:
	var arena := Node3D.new()
	t.add_child(arena)
	_box(arena, Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	_box(arena, size, Vector3(0, size.y * 0.5, -1.6 - size.z * 0.5))
	if roof > 0.0:
		_box(arena, Vector3(6, 0.3, 6), Vector3(0, roof + 0.15, -1.6))
	var actor := Actor.new()
	arena.add_child(actor)
	Loadout.equip(actor, ["pistol_service", "frame_trooper"])
	actor.position = Vector3(0, 0.05, 0)
	actor.ground_map = arena
	for i in 20:
		await t.get_tree().physics_frame
	actor.velocity = Vector3.ZERO
	return [arena, actor]


## Runs north (sprinting with `sprint`), presses jump once the wall is
## within `press_at` of the body's middle, and runs on for 90 ticks. Returns
## {kind, end, out, speed, ticks, track}: what it did, where the run
## ended, where the move let go and its speed then and how many ticks the move took.
static func _run_at(t: Node, actor: Actor, push := true, sprint := true, press_at := 0.75) -> Dictionary:
	var kind := ""
	var ticks := 0
	var pressed := false
	var speed_out := 0.0
	var track: Array[Vector3] = []
	var out_at := Vector3.INF
	for i in 120:
		actor.cmd.move = Vector2(0, 1) if push else Vector2.ZERO
		actor.cmd.sprint = sprint
		var press := not pressed and actor.global_position.z <= -1.6 + press_at
		if not push:
			press = not pressed and i == 30
		actor.cmd.jump_pressed = press
		actor.cmd.jump = press
		if press:
			pressed = true
		if not push and i < 30:
			# Placed at the wall: nothing pushes it there.
			actor.global_position.z = -1.6 + press_at
		var was := actor.vault_left > 0.0
		await t.get_tree().physics_frame
		track.append(actor.global_position)
		if actor.vault_left > 0.0 or (was and actor.vault_kind != ""):
			kind = actor.vault_kind if actor.vault_kind != "" else kind
			ticks += 1
		elif was:
			ticks += 1
			speed_out = Vector2(actor.velocity.x, actor.velocity.z).length()
			out_at = actor.global_position
		if pressed and kind == "" and i > 60:
			break
	return {"kind": kind, "end": actor.global_position, "out": out_at, "speed": speed_out, "ticks": ticks,
		"track": track}


static func _test_vault(t: Node) -> void:
	var made := await _course(t, Vector3(4, 1.0, 0.4))
	var actor: Actor = made[1]
	var run := await _run_at(t, actor)
	var end: Vector3 = run["end"]
	t.check(run["kind"] == "vault", "jump while running into a 1 m wall vaults it (%s)" % run["kind"])
	t.check(end.z < -2.0 - Actor.BODY_RADIUS and absf(end.y) < 0.15,
			"the vault lands on the far side, on the ground (z %.2f, y %.2f)" % [end.z, end.y])
	var expect := int(actor.vault_time * Engine.physics_ticks_per_second)
	t.check(absi(int(run["ticks"]) - expect) <= 2, "it takes vault_time (%d ticks, %d expected)" % [run["ticks"], expect])
	t.check(float(run["speed"]) >= actor.sprint_speed * actor.carry_speed * 0.8,
			"the sprint's speed comes out of it (%.1f m/s)" % run["speed"])
	var through := false
	for p: Vector3 in run["track"]:
		if p.z < -1.6 + Actor.BODY_RADIUS and p.z > -2.0 - Actor.BODY_RADIUS and p.y < 0.95:
			through = true
	t.check(not through, "the body never passes through the wall")
	made[0].queue_free()


static func _test_mantle(t: Node) -> void:
	var made := await _course(t, Vector3(4, 1.3, 14))
	var actor: Actor = made[1]
	var run := await _run_at(t, actor, true, false)
	var end: Vector3 = run["out"]
	t.check(run["kind"] == "mantle", "jump while walking into a 1.3 m block mantles onto it (%s)" % run["kind"])
	t.check(absf(end.y - 1.3) < 0.15 and end.z < -1.6, "the mantle ends standing on its top (y %.2f, z %.2f)" % [end.y, end.z])
	t.check(actor.is_on_floor() and absf(actor.global_position.y - 1.3) < 0.15, "and walks on along the top")
	made[0].queue_free()
	# A thin wall with a drop no lower than its top beyond is mantled too.
	made = await _course(t, Vector3(4, 1.0, 0.4))
	_box(made[0], Vector3(4, 1.0, 4), Vector3(0, 0.5, -4.0))
	run = await _run_at(t, made[1])
	t.check(run["kind"] == "mantle", "a wall with a floor level with its top beyond is mantled (%s)" % run["kind"])
	made[0].queue_free()


static func _test_refusals(t: Node) -> void:
	for case: Array in [
			[Vector3(4, 2.2, 0.4), 0.0, true, "a 2.2 m wall"],
			[Vector3(4, 0.4, 0.4), 0.0, true, "a 0.4 m kerb"],
			[Vector3(4, 1.0, 0.4), 1.9, true, "a 1 m wall under a roof at 1.9 m"],
			[Vector3(4, 1.0, 0.4), 0.0, false, "a 1 m wall not pushed into"]]:
		var made := await _course(t, case[0], case[1])
		var run := await _run_at(t, made[1], case[2])
		t.check(run["kind"] == "", "%s is not vaulted or mantled (%s)" % [case[3], run["kind"]])
		made[0].queue_free()


## Prediction: the same commands give the same vault, tick for tick.
static func _test_same_twice(t: Node) -> void:
	var tracks: Array = []
	for n in 2:
		var made := await _course(t, Vector3(4, 1.0, 0.4))
		var run := await _run_at(t, made[1])
		tracks.append(run["track"])
		made[0].queue_free()
	var worst := 0.0
	var a: Array = tracks[0]
	var b: Array = tracks[1]
	for i in mini(a.size(), b.size()):
		worst = maxf(worst, (a[i] as Vector3).distance_to(b[i]))
	t.check(a.size() == b.size() and worst < 0.001, "the same commands vault the same way twice (%.4f m apart)" % worst)
