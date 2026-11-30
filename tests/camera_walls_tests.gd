extends RefCounted
## The third-person camera never ends inside anything solid (Caleb's
## playtest: near a wall it went into it, one frame fully black). Walked,
## strafed and flown along and into walls, under a lintel, in a corner and
## up a slope, the camera stays clear of the world and on the near side of
## it, pulls in at once and eases back out, fades the own body when a wall
## presses it close, and a wall never turns it into a first-person sight view.

## A ball this wide at the camera must touch nothing (the near plane's
## corners stand well inside it).
const NEAR_BALL := 0.08


static func run(t: Node) -> void:
	print("The third-person camera keeps out of walls")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 35, ["rifle_carbine", "blade_scrap"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	await t.frames(5)
	var p := raid.player
	p._draw_weapon(p.weapon_for_key(1))
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await t.frames(5)
	p.set_physics_process(false)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.THIRD
	controller.pitch = 0.0
	# A yard of walls high in the sky, clear of the map.
	var yard := Node3D.new()
	raid.add_child(yard)
	var base := Vector3(0, 300, 0)
	_box(yard, base + Vector3(0, -0.1, 0), Vector3(40, 0.2, 40))  # the floor
	_box(yard, base + Vector3(3, 2, 0), Vector3(0.4, 4, 12))  # a long wall on the right
	_box(yard, base + Vector3(-4, 2, 4), Vector3(0.6, 4, 8), 0.6)  # an angled wall
	# A gate: two posts and a lintel just over the eyes.
	_box(yard, base + Vector3(-1.2, 1.1, -6), Vector3(0.6, 2.2, 0.6))
	_box(yard, base + Vector3(1.2, 1.1, -6), Vector3(0.6, 2.2, 0.6))
	_box(yard, base + Vector3(0, 2.0 + p.eye_height - 1.6, -6), Vector3(3.0, 0.5, 1.2))
	# A corner.
	_box(yard, base + Vector3(-8, 2, -8), Vector3(6, 4, 0.4))
	_box(yard, base + Vector3(-11, 2, -5), Vector3(0.4, 4, 6))
	await t.frames(3)
	var space := p.get_world_3d().direct_space_state
	p.global_position = base
	controller.yaw = 0.0
	await t.frames(40)
	t.check(controller.is_third_person(), "the yard is seen in third person")
	var rest := controller.camera.global_position.distance_to(p.get_eye_position())

	# Walked along the wall, strafed into it, turned about: never inside.
	var bad := 0
	var worst := ""
	var path: Array = []
	for i in 60:  # forward past the wall, the right shoulder against it
		path.append([base + Vector3(2.75 - p.body_radius, 0, 5 - i * 0.18), PI * 0.5 * sin(i * 0.2), 0.0])
	for i in 40:  # strafing right into the wall and back, looking along it
		path.append([base + Vector3(1.0 + 1.5 * absf(sin(i * 0.15)), 0, 0), 0.0, -0.2])
	for i in 50:  # through the gate, under the lintel, looking round
		path.append([base + Vector3(0, 0, -3 - i * 0.12), 0.3 * sin(i * 0.3) + PI, 0.25 * sin(i * 0.2)])
	for i in 40:  # into the corner, swinging the view
		path.append([base + Vector3(-10.4 + p.body_radius, 0, -7.4 + p.body_radius), float(i) * 0.16, 0.3 * sin(i * 0.4)])
	for i in 40:  # along the angled wall, the view looking back into it
		var z := 1.0 + i * 0.15
		var x := -4.0 + (z - 4.0) * tan(0.6) + 0.3 / cos(0.6) + p.body_radius + 0.05
		path.append([base + Vector3(x, 0, z), -PI * 0.5 + 0.4 * sin(i * 0.25), -0.1])
	for i in 50:  # flown: high, low and laid out past the wall's top and face
		path.append([base + Vector3(2.75 - p.body_radius, 2.0 + 1.8 * sin(i * 0.12), 5 - i * 0.2), PI * 0.6, -0.4 * sin(i * 0.17)])
	for step: Array in path:
		p.global_position = step[0]
		controller.yaw = step[1]
		controller.pitch = step[2]
		p.cmd.yaw = controller.yaw
		p.cmd.pitch = controller.pitch
		await t.frames(1)
		var why := _inside(space, p, controller.camera.global_position)
		if why != "":
			bad += 1
			worst = "%s at %s" % [why, step[0] - base]
	t.check(bad == 0, "walking, strafing and flying along and into walls, the camera never ends inside one (%d frames, %s)" % [bad, worst])

	# Pressed right in by a wall the body fades, and comes back after.
	p.global_position = base + Vector3(2.75 - p.body_radius, 0, 0)
	controller.yaw = PI * 0.5  # back to the wall
	controller.pitch = 0.0
	await t.frames(20)
	var close := controller.camera.global_position.distance_to(p.get_eye_position())
	t.check(close < controller.close_fade_from and controller.close_alpha < 1.0,
			"a wall pressing the camera in close fades the own body (%.2f m, drawn %.2f)" % [close, controller.close_alpha])
	# Aiming there stays a third-person view: no snap onto the gun's sight.
	var gun := p.weapons[0] as Gun
	p.active_weapon_index = 0
	gun._aiming = true
	p.cmd.secondary = true
	await t.frames(40)
	t.check(not controller.sighted and controller.camera.global_position.distance_to(p.get_eye_position()) > 0.1,
			"aimed with a wall at the back, the camera is still third person, not the sight view")
	gun._aiming = false
	p.cmd.secondary = false
	controller.yaw = -PI * 0.5  # face the wall: open ground behind
	await t.frames(3)
	var easing := controller.camera.global_position.distance_to(p.get_eye_position())
	t.check(easing < rest - 0.3, "turned away, it eases back out rather than jumping (%.2f m of %.2f)" % [easing, rest])
	await t.frames(120)
	t.check(controller.close_alpha >= 1.0, "and the body is drawn again (%.2f)" % controller.close_alpha)
	t.check(absf(controller.camera.global_position.distance_to(p.get_eye_position()) - rest) < 0.15,
			"back out where it was")

	# A body sunk under a slab (the eyes inside it, as a lintel or a low
	# ceiling can leave them): the old sweep, starting inside, went straight
	# through to the far side.
	p.global_position = base + Vector3(0, 0, -6)
	controller.yaw = 0.0
	await t.frames(10)
	t.check(_inside(space, p, controller.camera.global_position) == "",
			"under a lintel the camera is not inside it or behind it (%s)" % _inside(space, p, controller.camera.global_position))
	# The captures' chase cameras use the same sweep.
	var from := base + Vector3(0, 1.4, 0)
	var spot := PlayerController.clear_spot(space, from, base + Vector3(6, 1.4, 0))
	t.check(spot.x < 3.0 - 0.2 - 0.15 + 0.02 and spot.x > 2.0, "a chase camera stops short of the wall (%.2f)" % spot.x)
	raid.queue_free()
	await t.frames(2)


static func _box(parent: Node3D, at: Vector3, size: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	parent.add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)


## Why the camera at `at` is wrong, or "" when it is fine: inside something,
## or on the far side of a wall from the eyes (no clear line from them).
static func _inside(space: PhysicsDirectSpaceState3D, p: Actor, at: Vector3) -> String:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = NEAR_BALL
	query.shape = ball
	query.collision_mask = Actor.LAYER_WORLD
	query.transform = Transform3D(Basis.IDENTITY, at)
	if not space.intersect_shape(query, 1).is_empty():
		return "inside a solid"
	var ray := PhysicsRayQueryParameters3D.create(p.get_eye_position(), at, Actor.LAYER_WORLD)
	ray.hit_from_inside = true
	if not space.intersect_ray(ray).is_empty():
		return "behind a wall"
	return ""
