extends RefCounted
## Checks for the whole body in flight (Caleb's ask: dynamic, smooth flight
## that uses the whole skeleton and is fun): the back arches lying out and
## cups in a dive, a hover floats and breathes, the wind buffets the limbs
## at speed, the arms brake, a forward boots flight banks, the wings open
## like a bird's and tuck in for a dive, a climb and a boost, and the arms
## reach out under them only to steer.
## Run from the main test runner. Nothing here starts a server.

const FlightBody := preload("res://core/visual/flight_body.gd")
const RigModel := preload("res://core/visual/rig_model.gd")
const Immersion := preload("res://tests/flight_immersion_tests.gd")
const WeaponArmScript := preload("res://core/visual/weapon_arm.gd")


static func run(t: Node) -> void:
	print("Flight body")
	_test_layer(t)
	_test_wing_fold(t)
	_test_jet_stance(t)
	await _test_arch(t)
	await _test_float(t)
	await _test_wing_arms(t)


## The layer on its own: the arch, the float, the wind and the brake.
static func _test_layer(t: Node) -> void:
	var fb := FlightBody.new(3.0)
	t.check(fb.arch(1.0, 0.0, 0.0, 0.0, 1.0) > 0.2, "lying out, the back arches (chest up)")
	t.check(fb.arch(1.0, 1.0, 0.0, 0.0, 1.0) < 0.0, "in a dive it cups the other way, streamlined")
	t.check(fb.arch(0.0, 0.0, 1.0, 0.0, 1.0) > 0.1, "flying forward on boots the chest lifts into the lean")
	t.check(absf(fb.arch(1.0, 0.0, 0.0, 0.0, 0.0)) < fb.arch(1.0, 0.0, 0.0, 0.0, 1.0) * 0.5,
			"aiming, the chest mostly stays on the gun")
	# Hanging still on the jets, the body eases into the float and moves.
	var bobs := PackedFloat32Array()
	var legs := PackedFloat32Array()
	for i in 240:
		fb.step(1.0 / 60.0, 1.0, Vector3.ZERO, true)
		bobs.append(fb.bob())
		legs.append(fb.leg_offset(0).z)
	t.check(fb.floating > 0.9, "a still hover settles into the float (%.2f)" % fb.floating)
	var bob_range := _range(bobs)
	t.check(bob_range > fb.float_bob and bob_range < fb.float_bob * 2.5,
			"it bobs a little, never a lot (%.3f m)" % bob_range)
	t.check(_range(legs) > fb.float_legs, "the legs paddle (%.3f)" % _range(legs))
	t.check(signf(fb.leg_offset(0).z) != signf(fb.leg_offset(1).z) or absf(fb.leg_offset(0).z) < 0.01,
			"one leg forward as the other goes back")
	t.check(fb.wind < 0.01 and fb.leg_offset(0).x == 0.0, "no wind still")
	# Drifting fast, the float fades; at speed the wind buffets.
	for i in 120:
		fb.step(1.0 / 60.0, 1.0, Vector3(0, 0, -26.0), true)
	t.check(fb.floating < 0.1, "moving fast, the float lets go (%.2f)" % fb.floating)
	t.check(fb.wind > 0.6, "at speed the wind buffets (%.2f)" % fb.wind)
	var shakes := PackedFloat32Array()
	for i in 30:
		fb.step(1.0 / 60.0, 1.0, Vector3(0, 0, -26.0), true)
		shakes.append(fb.arm_offset(1).z)
	t.check(_range(shakes) > 0.02 and _range(shakes) < 0.2, "the arms shake in the airstream, a little (%.3f)" % _range(shakes))
	# Stopping hard throws the arms out; a steady drift does not.
	var v := 14.0
	var peak := 0.0
	for i in 30:
		v = maxf(0.0, v - 14.0 / 60.0 * 2.0)
		fb.step(1.0 / 60.0, 1.0, Vector3(0, 0, -v), true)
		peak = maxf(peak, fb.brake)
	t.check(peak > 0.7, "stopping hard on the jets flares the arms out (%.2f)" % peak)
	for i in 240:
		fb.step(1.0 / 60.0, 1.0, Vector3(0, 0, -6.0), true)
	t.check(fb.brake < 0.05, "and they come back in on a steady drift (%.2f)" % fb.brake)
	# Two bodies are not in step.
	var other := FlightBody.new(11.0)
	t.check(absf(other.phase - FlightBody.new(3.0).phase) > 0.3, "each body floats on its own beat")


## A jetpack hangs planted, a bounty hunter's stance: one knee bent, the
## legs apart, the off arm out wide; the other rigs keep the straight hang.
static func _test_jet_stance(t: Node) -> void:
	var skin: Node = load("res://core/visual/actor_skin.gd").new()
	var legs: Array = skin.get("jet_hang_legs")
	var knee := (legs[2] as Vector3).angle_to(legs[3] as Vector3)
	t.check(knee > 0.5, "on a jetpack one knee is bent (%.2f rad)" % knee)
	t.check((legs[0] as Vector3).angle_to(legs[1] as Vector3) < 0.2, "and the other leg is near straight")
	t.check((legs[0] as Vector3).x > 0.08, "the legs are a little apart")
	var arm: Vector3 = skin.get("jet_off_arm")
	t.check(arm.normalized().angle_to(Vector3.DOWN) > 0.9, "the off arm is out wide for balance")
	skin.free()


## The wings open like a bird's: out of the slot swept back along the flank,
## then forward to their spread; and tuck back in for a dive or a climb.
static func _test_wing_fold(t: Node) -> void:
	var wings := RigModel.build_back("wings_glide")
	var tip := wings.get_node("WingR/Panel/TipLight") as Node3D
	RigModel.set_wing_spread(wings, 1.0)
	var spread := _in(wings, tip)
	RigModel.set_wing_spread(wings, 0.45)
	var opening := _in(wings, tip)
	t.check(opening.y < spread.y - 0.3 and opening.x < spread.x - 0.2,
			"half out, the wing is swept back along the flank, not slid straight out (%s against %s)" % [opening, spread])
	RigModel.set_wing_spread(wings, 1.0, 0.0, 0.0, 1.0)
	var tucked := _in(wings, tip)
	t.check(tucked.y < spread.y - 0.3 and tucked.x < spread.x - 0.3 and tucked.x > 0.25,
			"tucked for a dive, the wings sweep back in a V, still out of the pack (%s)" % tucked)
	RigModel.set_wing_spread(wings, 0.0)
	t.check(not (wings.get_node("WingR") as Node3D).visible, "folded away, they are inside the pack")
	wings.free()


## Lying out, the chest lifts off the line of the hips (the arch): the
## chest bone's up turns toward the body's back more than without it.
static func _test_arch(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var p := await Immersion._flyer(t, arena, "m", "jetpack_mk1")
	var skin: Node = p.get_node_or_null("ActorSkin")
	if skin == null:
		for child in p.get_children():
			if child.get("flight_body") != null:
				skin = child
	t.check(skin != null, "the flyer is dressed")
	if skin == null:
		arena.queue_free()
		Look.enabled = was
		return
	var skeleton: Skeleton3D = skin.get("_skeleton")
	var spine: Array = skin.get("_spine_bones")
	var chest: int = spine[spine.size() - 1]
	var hips := skeleton.get_bone_parent(spine[0])
	var lean := func() -> float:
		var c := skeleton.get_bone_global_pose(chest).basis.y.normalized()
		var h := skeleton.get_bone_global_pose(hips).basis.y.normalized() if hips >= 0 else Vector3.UP
		return c.angle_to(h)
	# A jetpack boost, held flat out.
	p.flight.is_boosting = true
	p.velocity = Vector3(0, 0, -16)
	await t.frames(40)
	var arched: float = (await _posed(t, skeleton, lean, 2))[1]
	var fb: RefCounted = skin.get("flight_body")
	fb.set("arch_flat", 0.0)
	fb.set("float_chest", 0.0)
	var straight: float = (await _posed(t, skeleton, lean, 2))[1]
	t.check(arched > straight + 0.15, "lying out, the chest arches up off the hips (%.2f rad against %.2f)" % [arched, straight])
	p.flight.is_boosting = false
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


## Hanging on the jets, the body is never frozen: the feet move.
static func _test_float(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var p := await Immersion._flyer(t, arena, "f", "jetpack_mk1")
	var skin: Node = null
	for child in p.get_children():
		if child.get("flight_body") != null:
			skin = child
	var skeleton: Skeleton3D = skin.get("_skeleton")
	var legs: Array = skin.get("_glide_legs")
	var foot: int = (legs[0] as Array)[2]
	p.flight.is_hovering = true
	p.flight.is_thrusting = true
	p.velocity = Vector3.ZERO
	await t.frames(90)
	var foot_z := func() -> float:
		return ((skin as Node3D).global_basis.inverse() * (skeleton.global_transform * skeleton.get_bone_global_pose(foot).origin
				- (skin as Node3D).global_position)).z
	var seen: Array = await _posed(t, skeleton, foot_z, 120)
	var low: float = seen[0]
	var high: float = seen[1]
	t.check(high - low > 0.03, "a hover floats: the feet paddle (%.3f m)" % (high - low))
	t.check(high - low < 0.3, "but never kick about (%.3f m)" % (high - low))
	p.flight.is_hovering = false
	p.flight.is_thrusting = false
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


## Gliding steady the arms rest under the chest; steering a turn they reach
## out under the wings.
static func _test_wing_arms(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var p := await Immersion._flyer(t, arena, "m", "wings_glide")
	var skin: Node = null
	for child in p.get_children():
		if child.get("flight_body") != null:
			skin = child
	var skeleton: Skeleton3D = skin.get("_skeleton")
	var arms: Array = skin.get("_glide_arms")
	var limb: Array = arms[1]
	var reach := func() -> float:
		var root := skeleton.global_transform * skeleton.get_bone_global_pose(limb[0]).origin
		var hand := skeleton.global_transform * skeleton.get_bone_global_pose(limb[2]).origin
		var right := p.global_basis.x
		return absf((hand - root).dot(right))
	p.flight.is_gliding = true
	p.velocity = Vector3(0, -2.0, -22.0)
	await t.frames(80)
	var resting: float = (await _posed(t, skeleton, reach, 2))[1]
	skin.set("_glide_steer", 1.0)
	skin.set("glide_steer_rate", 0.0)
	await t.frames(30)
	var steering: float = (await _posed(t, skeleton, reach, 2))[1]
	t.check(steering > resting + 0.15, "to steer, the arms reach out under the wings (%.2f m out against %.2f resting)" % [steering, resting])
	var worst: float = float(skin.call("rig_intrusion"))
	t.check(worst < 0.02, "and stay clear of them (%.3f m, %s)" % [worst, skin.get("rig_worst")])
	p.flight.is_gliding = false
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


## [lowest, highest] `read` gives over `count` frames, read inside the
## skeleton's pose pass after every flight pose (a pose read from outside
## it is the clip's, before the modifiers).
static func _posed(t: Node, skeleton: Skeleton3D, read: Callable, count: int) -> Array:
	var seen := [INF, -INF]
	var probe: SkeletonModifier3D = WeaponArmScript.Hook.new()
	probe.set("run", func() -> void:
		var v: float = read.call()
		seen[0] = minf(seen[0], v)
		seen[1] = maxf(seen[1], v))
	skeleton.add_child(probe)
	for i in count:
		await t.get_tree().process_frame
	probe.free()
	return seen


static func _range(values: PackedFloat32Array) -> float:
	var low := INF
	var high := -INF
	for v in values:
		low = minf(low, v)
		high = maxf(high, v)
	return high - low


## A node's position in `root`'s frame.
static func _in(root: Node3D, node: Node3D) -> Vector3:
	var xf := Transform3D.IDENTITY
	var at: Node = node
	while at != null and at != root:
		xf = (at as Node3D).transform * xf
		at = at.get_parent()
	return xf.origin
