extends RefCounted
## A body walking, sprinting, crouching or backing down a flight of stairs
## stays on its steps (`Actor._step_down`): never in the air, no landings, no
## speed lost. A ledge higher than a step is still a fall, and a jump on the
## stairs is still a jump. `-- --groups stairs_down` runs these.

const STEPS := 14

## [rise, tread] of a flight (m): a house's, a steep one, and the highest a step goes.
const FLIGHTS := [[0.17, 0.32], [0.25, 0.3], [0.33, 0.6]]
## [name, move command, yaw, sprint, crouch]
const WAYS := [
	["walking", Vector2(0, 1), PI, false, false],
	["sprinting", Vector2(0, 1), PI, true, false],
	["crouching", Vector2(0, 1), PI, false, true],
	["backing", Vector2(0, -1), 0.0, false, false],
	["walking across", Vector2(0.35, 0.93), PI, false, false],
]


static func run(t: Node) -> void:
	print("Stairs down: a run down a flight stays on its steps")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	await t.frames(3)
	var p := raid.player
	for flight: Array in FLIGHTS:
		var stairs := _stairs(raid, p.global_position + Vector3(0, 60, 0), flight[0], flight[1], STEPS)
		for way: Array in WAYS:
			var went := await _down(t, p, stairs, flight, way)
			var what := "%s down %.2f m steps" % [way[0], flight[0]]
			t.check(went["air"] == 0 and went["landed"] == 0, "%s never leaves them (%d of %d ticks in the air, %d landings)" \
					% [what, went["air"], went["ticks"], went["landed"]])
			t.check(went["end"] < 0.05, "%s reaches the bottom (%.2f m over it)" % [what, went["end"]])
			t.check(went["slowest"] > went["pace"] * 0.97, "%s keeps its pace (%.1f of %.1f m/s at the slowest)" \
					% [what, went["slowest"], went["pace"]])
		await _jump(t, p, stairs, flight)
		p.global_position += Vector3(0, 30, 0)
		stairs.queue_free()
		await t.frames(1)
	var ledge := _stairs(raid, p.global_position + Vector3(0, 60, 0), 0.6, 20.0, 1)
	var fell := await _down(t, p, ledge, [0.6, 20.0], WAYS[0])
	t.check(fell["air"] > 5 and fell["landed"] == 1, "walking off a 0.6 m ledge is still a fall (%d ticks in the air)" % fell["air"])
	raid.queue_free()
	await t.frames(2)


## A flight climbing toward -z from z 0, `count` steps, on a wide floor.
static func _stairs(raid: Raid, at: Vector3, rise: float, tread: float, count: int) -> Node3D:
	var stairs := Node3D.new()
	raid.add_child(stairs)
	stairs.global_position = at
	_box(stairs, Vector3(80, 1, 80), Vector3(0, -0.5, 0))
	for i in count:
		_box(stairs, Vector3(16, rise * (i + 1), 20), Vector3(0, rise * (i + 1) * 0.5, -10.0 - tread * i))
	return stairs


static func _box(under: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	under.add_child(body)


## Stands the body at the top, up to speed by the first edge.
static func _stand(t: Node, p: Actor, stairs: Node3D, flight: Array, yaw: float) -> void:
	# Every child but the floor is a step.
	var top := stairs.get_child_count() - 1
	p.cmd.move = Vector2.ZERO
	p.cmd.sprint = false
	p.cmd.crouch = false
	p.cmd.yaw = yaw
	p.velocity = Vector3.ZERO
	p.global_position = stairs.global_position + Vector3(0, top * float(flight[0]) + 0.05, -(top - 1) * float(flight[1]) - 4.0)
	await t.frames(20)


static func _down(t: Node, p: Actor, stairs: Node3D, flight: Array, way: Array) -> Dictionary:
	await _stand(t, p, stairs, flight, way[2])
	var landings := [0]
	var count := func(_speed: float) -> void: landings[0] += 1
	p.landed.connect(count)
	p.stamina = p.max_stamina
	p.cmd.move = way[1]
	p.cmd.sprint = way[3]
	p.cmd.crouch = way[4]
	var base := stairs.global_position
	var first := base.z - (stairs.get_child_count() - 2) * float(flight[1])
	var went := {"air": 0, "ticks": 0, "slowest": INF, "pace": 0.0}
	for i in 600:
		if p.global_position.z > base.z + 1.5:
			break
		await t.get_tree().physics_frame
		var pace := Vector2(p.velocity.x, p.velocity.z).length()
		if p.global_position.z < first:
			went["pace"] = pace
			continue
		went["ticks"] += 1
		went["air"] += int(not p.is_on_floor())
		went["slowest"] = minf(went["slowest"], pace)
	p.cmd.move = Vector2.ZERO
	p.cmd.sprint = false
	p.cmd.crouch = false
	p.landed.disconnect(count)
	went["landed"] = landings[0]
	went["end"] = p.global_position.y - base.y
	return went


static func _jump(t: Node, p: Actor, stairs: Node3D, flight: Array) -> void:
	await _stand(t, p, stairs, flight, PI)
	p.cmd.move = Vector2(0, 1)
	var first := stairs.global_position.z - (stairs.get_child_count() - 2) * float(flight[1])
	for i in 200:
		if p.global_position.z > first + 0.8:
			break
		await t.get_tree().physics_frame
	var from := p.global_position.y
	p.cmd.jump_pressed = true
	var high := 0.0
	for i in 20:
		await t.get_tree().physics_frame
		p.cmd.jump_pressed = false
		high = maxf(high, p.global_position.y - from)
	p.cmd.move = Vector2.ZERO
	t.check(high > 0.5, "a jump on %.2f m steps still leaves them (%.2f m up)" % [flight[0], high])
