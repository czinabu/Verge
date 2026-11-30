extends RefCounted
## Checks that a flyer holds the body (Caleb: flight felt ragdolly, not like
## a suit or jetpack hero flying): the limbs' secondary motion settles
## without swinging back, hanging on the jets the legs stay together and
## straight, and on thrust the limbs take only part of the lead.
## Run from the main test runner. Nothing here starts a server.

const ActorSkinScript := preload("res://core/visual/actor_skin.gd")


static func run(t: Node) -> void:
	print("Flight poise")
	var skin: Node = ActorSkinScript.new()
	# The sway spring is damped at least critically: stepped as
	# `_update_sway` steps it, a sudden pull is followed without overshoot.
	var sway := 0.0
	var speed := 0.0
	var peak := 0.0
	for i in 240:
		var step := 1.0 / 120.0
		speed += ((1.0 - sway) * skin.sway_stiffness - speed * skin.sway_damping) * step
		sway += speed * step
		peak = maxf(peak, sway)
	t.check(peak <= 1.01, "the limbs' sway settles on a pull without swinging past it (peak %.3f)" % peak)
	t.check(absf(sway - 1.0) < 0.02, "and does settle (%.3f)" % sway)
	t.check(skin.sway_legs < skin.sway_arms and skin.sway_arms <= 0.25,
			"the limbs give only a little to the pull, the legs least")
	# Hanging on the jets: both legs nearly straight down and together.
	var legs: Array = skin.hang_legs
	for i in legs.size():
		var dir: Vector3 = (legs[i] as Vector3).normalized()
		t.check(dir.angle_to(Vector3.DOWN) < 0.16, "hanging, leg part %d points nearly straight down" % i)
	var lead_thigh: Vector3 = (legs[0] as Vector3).normalized()
	var other_thigh: Vector3 = (legs[2] as Vector3).normalized()
	t.check(lead_thigh.angle_to(other_thigh) < 0.1, "hanging, the thighs are held together")
	# The arms on the jets are held off the sides, not hanging slack.
	var arm: Vector3 = skin.hover_arm.normalized()
	t.check(arm.x > 0.3 and arm.angle_to(Vector3.DOWN) < 0.6, "on the jets the free arms are held a little out")
	t.check(skin.lead_powered > 0.0 and skin.lead_powered < 0.5, "on thrust the limbs take only part of the lead")
	skin.free()
