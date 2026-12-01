extends RefCounted
## A drawn gun not in use is held lowered at the side in one hand while
## flying and riding (Caleb's call), and comes up when aiming
## (`ActorSkin.side_hold`, `WeaponArm.hold_side`). Posed on a dressed body
## (`Look.enabled`), so it runs headless too. Check by eye with
## `visual_check.tscn -- <dir> --gun-side-only`.

const VehicleScript := preload("res://core/vehicle/vehicle.gd")


static func run(t: Node) -> void:
	print("Guns held at the side flying and riding")
	await _check_flight(t)
	await _check_ride(t)


static func _check_flight(t: Node) -> void:
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 33, ["rifle_carbine", "jetpack_mk1", "frame_trooper"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -300, 0)
	await t.frames(20)
	var p := raid.player
	var skin := p.get_node_or_null("Skin")
	if skin == null or skin.arm == null:
		t.check(false, "the player wears a model with a weapon arm")
		Look.enabled = false
		raid.queue_free()
		return
	p.protected_left = 0.0
	# A gate outpost locks weapons away (the drop-in can be inside one).
	p.weapons_locked = false
	if p.get_active_weapon() == null:
		p._draw_weapon(p.weapon_for_key(1))
	await t.frames(30)
	var gun := p.get_active_weapon() as Gun
	t.check(gun != null and gun.visual != null, "a gun is drawn")
	if gun == null:
		Look.enabled = false
		raid.queue_free()
		return
	t.check(skin.side_hold() < 0.01, "on foot the gun is not held at the side")
	# Up on the jets with nothing to shoot.
	p.global_position += Vector3(0, 30, 0)
	p.velocity = Vector3.ZERO
	p.cmd.jump_pressed = true
	p.cmd.jump = true
	await t.frames(2)
	p.cmd.jump_pressed = false
	await t.frames(70)
	t.check(skin.side_hold() > 0.9, "on the jets, not shooting, the gun is held at the side (%.2f)" % skin.side_hold())
	t.check(gun.visual.visible, "and it stays in the hand, not put away")
	t.check(ActionPose.of(p).side > 0.9, "the off hand lets go of it")
	_check_low(t, p, skin, "on the jets")
	# Aiming raises it.
	p.cmd.secondary = true
	await t.frames(50)
	t.check(skin.side_hold() < 0.1, "aiming on the jets raises it (%.2f)" % skin.side_hold())
	var muzzle := -(p.hand.global_basis.z.normalized())
	t.check(muzzle.y > -0.4, "raised, it points out where it shoots (%.2f down)" % -muzzle.y)
	p.cmd.secondary = false
	# Flat out in a boost it stays in the hand too.
	p.flight.is_boosting = true
	p.velocity = -p.global_basis.z * 20.0
	await t.frames(180)
	t.check(gun.visual.visible and skin.side_hold() > 0.9,
			"boosting flat, the gun stays in the hand at the side (%.2f)" % skin.side_hold())
	p.flight.is_boosting = false
	p.cmd.jump = false
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


static func _check_ride(t: Node) -> void:
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 34, ["rifle_carbine", "frame_trooper"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -300, 0)
	await t.frames(20)
	var p := raid.player
	var skin := p.get_node_or_null("Skin")
	if skin == null or skin.arm == null:
		Look.enabled = false
		raid.queue_free()
		return
	p.protected_left = 0.0
	# A gate outpost locks weapons away (the drop-in can be inside one).
	p.weapons_locked = false
	if p.get_active_weapon() == null:
		p._draw_weapon(p.weapon_for_key(1))
	await t.frames(30)
	var bike: Node3D = raid.spawn_vehicle("bike_raider", p.global_position + Vector3(2, 0.3, 0), p.rotation.y)
	await t.frames(10)
	t.check(bike.mount(p), "the rider gets on")
	await t.frames(80)
	t.check(skin.side_hold() > 0.9, "riding, not shooting, the gun is lowered at the side (%.2f)" % skin.side_hold())
	_check_low(t, p, skin, "riding")
	p.cmd.secondary = true
	await t.frames(40)
	t.check(skin.side_hold() < 0.05, "aiming from the seat raises it (%.2f)" % skin.side_hold())
	p.cmd.secondary = false
	await t.frames(150)
	t.check(skin.side_hold() > 0.9, "and it goes back down after (%.2f)" % skin.side_hold())
	bike.dismount()
	await t.frames(40)
	t.check(skin.side_hold() < 0.05, "off the vehicle it is held as on foot")
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


## Held at the side: the muzzle down, the hand low beside the body. (Where
## the fist closes is checked by eye: the bones read outside the skeleton's
## update are the clip's, not the posed ones.)
static func _check_low(t: Node, p: Actor, skin: Node, what: String) -> void:
	var muzzle := -(p.hand.global_basis.z.normalized())
	var body := (skin as Node3D).global_basis.orthonormalized() * Basis(Vector3.UP, PI)
	var local := body.inverse() * muzzle
	t.check(local.y < -0.6, "%s the muzzle points down (%.2f)" % [what, local.y])
	var eyes := p.get_eye_position()
	var at := body.inverse() * (p.hand.global_position - eyes)
	t.check(at.y < -0.5 and at.x > 0.05, "%s the hand is low at the gun side (%s)" % [what, at])
