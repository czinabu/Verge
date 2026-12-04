extends RefCounted
## The gunplay polish: a round leaves the barrel, so a wall in the barrel's
## way takes it even when the eyes see past (`Gun.barrel_stop`) and the
## crosshair says so ("blocked"); what a round on a body is seen to hit
## (`Gun.struck_kind`).

const Crosshair := preload("res://core/ui/crosshair.gd")


static func run(t: Node) -> void:
	print("Gun feel: barrel check, struck kinds")
	await _check_barrel(t)
	_check_struck(t)
	_check_crosshair(t)
	_check_punch(t)


static func _check_barrel(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	await t.frames(3)
	var p := raid.player
	p.global_position = raid.map.call("stage") + Vector3(0, 0.05, 0)
	await t.frames(2)
	var eyes := p.get_eye_position()
	var ahead := Vector3.FORWARD
	# A wall 1.5 m ahead whose top is between the barrel at the hip and the
	# eyes: the eyes see over it, the barrel is behind it.
	var wall := StaticBody3D.new()
	wall.collision_layer = Actor.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 1.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	raid.add_child(wall)
	var top := eyes.y - 0.08
	wall.global_position = Vector3(eyes.x, top - 0.5, eyes.z - 1.5)
	await t.frames(2)
	var far := eyes + ahead * 30.0
	var stop := Gun.barrel_stop(p, eyes, ahead, far, false)
	t.check(not stop.is_empty(), "eyes over a wall with the barrel behind it: the wall takes the round")
	if not stop.is_empty():
		t.check(absf((stop.position as Vector3).z - (eyes.z - 1.4)) < 0.2, "the round stops at the wall's face")
	# Lowered under the barrel's line, the way is clear.
	wall.global_position = Vector3(eyes.x, eyes.y - 0.45 - 0.5, eyes.z - 1.5)
	await t.frames(2)
	t.check(Gun.barrel_stop(p, eyes, ahead, far, false).is_empty(), "a wall under the barrel's line lets the round past")
	# Aimed, the barrel is up at the eye: a wall just under the eyes no longer blocks.
	wall.global_position = Vector3(eyes.x, eyes.y - 0.12 - 0.5, eyes.z - 1.5)
	await t.frames(2)
	t.check(not Gun.barrel_stop(p, eyes, ahead, far, false).is_empty(), "from the hip a wall just under the eyes blocks")
	t.check(Gun.barrel_stop(p, eyes, ahead, far, true).is_empty(), "aimed, the barrel clears a wall just under the eyes")
	# A target nearer than the wall is the eyes' business.
	t.check(Gun.barrel_stop(p, eyes, ahead, eyes + ahead * 1.0, false).is_empty(),
			"nothing is checked past what the eyes' ray lands on")
	raid.queue_free()
	await t.frames(2)


static func _check_struck(t: Node) -> void:
	var body := Actor.new()
	t.check(Gun.struck_kind(null, "body") == "", "a round on the world is no body hit")
	t.check(Gun.struck_kind(body, "head") == "head", "a head zone reads as a head")
	body.health.armor = 20.0
	t.check(Gun.struck_kind(body, "body") == "plate", "armor holding reads as plates")
	body.health.armor = 0.0
	t.check(Gun.struck_kind(body, "limb") == "flesh", "no armor left reads as flesh")
	body.free()


static func _check_crosshair(t: Node) -> void:
	var gun := Gun.new()
	gun.ammo_in_mag = 10
	t.check(Crosshair.state_for(gun, 10.0, false, false, true) == "blocked", "a blocked barrel shows on the crosshair")
	t.check(Crosshair.state_for(gun, 10.0, true, false, false) == "hostile", "a clear barrel leaves it as it was")
	gun.ammo_in_mag = 0
	t.check(Crosshair.state_for(gun, 10.0, false, false, true) == "empty", "an empty gun says so before the barrel")
	gun.free()


static func _check_punch(t: Node) -> void:
	var controller := PlayerController.new()
	controller._punch_speed = Vector2(deg_to_rad(controller.shot_roll_deg), controller.shot_push) * 60.0
	var most := Vector2.ZERO
	for i in 30:
		controller._update_punch(1.0 / 60.0)
		most = most.max(controller._punch.abs())
	t.check(most.x > deg_to_rad(0.1) and most.x < deg_to_rad(1.5), "a shot rolls the view a little (%.2f deg)" % rad_to_deg(most.x))
	t.check(most.y > 0.003 and most.y < 0.04, "and pushes the eyes back a little (%.3f m)" % most.y)
	t.check(controller._punch.is_zero_approx(), "and it is gone within half a second")
	controller._update_punch(0.5)
	t.check(controller._punch.is_zero_approx(), "a long frame never throws it off")
	controller.free()
