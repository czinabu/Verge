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
	await _test_wing_tuck_steep(t)
	await _test_wing_jet_hover(t)
	await _test_boots_skim(t)
	await _test_fit_after_laying(t)
	await _test_flames_clear(t)
	await _test_toes(t)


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


## The wings open joint by joint: the arm swings out of the pack's side
## first, the elbow still shut, then snaps straight, and the blades fan last;
## and they tuck back in for a dive or a climb.
static func _test_wing_fold(t: Node) -> void:
	var wings := RigModel.build_back("wings_glide")
	var tip := RigModel.wing_tip(wings, 1.0)
	var elbow := wings.get_node("WingR/Panel/Fore") as Node3D
	RigModel.set_wing_spread(wings, 1.0)
	var spread := _in(wings, tip)
	RigModel.set_wing_spread(wings, 0.2)
	var swinging := _in(wings, elbow)
	RigModel.set_wing_spread(wings, 0.4)
	var arm_out := _in(wings, elbow)
	var shut := _in(wings, tip)
	t.check(swinging.y < arm_out.y - 0.1 and arm_out.x > 0.35 and shut.x < arm_out.x,
			"the arm swings up and out of the pack with its elbow shut (elbow %s, then %s, tip %s)" % [swinging, arm_out, shut])
	RigModel.set_wing_spread(wings, 0.6)
	var straight := _in(wings, tip)
	t.check(straight.x > shut.x + 0.3 and straight.x < spread.x - 0.05,
			"then the elbow opens, and the tip runs out last (%s, then %s)" % [straight, spread])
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
	var p := await Immersion._flyer(t, arena, "m", "wings_glide")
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
	# A glide, held flat out.
	p.flight.is_gliding = true
	p.velocity = Vector3(0, -2, -20)
	await t.frames(40)
	var arched: float = (await _posed(t, skeleton, lean, 2))[1]
	var fb: RefCounted = skin.get("flight_body")
	fb.set("arch_flat", 0.0)
	fb.set("float_chest", 0.0)
	var straight: float = (await _posed(t, skeleton, lean, 2))[1]
	t.check(arched > straight + 0.15, "lying out, the chest arches up off the hips (%.2f rad against %.2f)" % [arched, straight])
	p.flight.is_gliding = false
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


## The wings fold in only flying near straight down or up (Caleb: "like
## straight down or straight up", "or very close"): a level glide, a
## steep-ish dive and an ordinary climb keep them out.
static func _test_wing_tuck_steep(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var p := await Immersion._flyer(t, arena, "m", "wings_glide")
	var skin: Node = null
	for child in p.get_children():
		if child.get("flight_body") != null:
			skin = child
	p.flight.is_gliding = true
	var tucks := {}
	for case: Array in [["level", Vector3(0, -2, -22)], ["dive 45", Vector3(0, -16, -16)], ["climb 30", Vector3(0, 7, -12)],
			["straight down", Vector3(0, -26, -2)], ["near straight up", Vector3(0, 14, -2.5)]]:
		for i in 60:
			p.velocity = case[1]
			await t.get_tree().process_frame
		tucks[case[0]] = float(skin.get("_wing_tuck"))
	print("  wing tuck by path: %s" % [tucks])
	t.check(tucks["level"] < 0.05 and tucks["dive 45"] < 0.05 and tucks["climb 30"] < 0.05,
			"a level glide, a 45 degree dive and a 30 degree climb keep the wings out (%.2f, %.2f, %.2f)" % [tucks["level"], tucks["dive 45"], tucks["climb 30"]])
	t.check(tucks["straight down"] > 0.8 and tucks["near straight up"] > 0.8,
			"straight down and near straight up fold them in (%.2f, %.2f)" % [tucks["straight down"], tucks["near straight up"]])
	p.flight.is_gliding = false
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


## The wings' hover runs on the pack's launch jet with the wings folded
## away (Caleb: "retract the wings and just use the jetpack portion").
static func _test_wing_jet_hover(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var p := await Immersion._flyer(t, arena, "m", "wings_glide")
	var skin: Node = null
	for child in p.get_children():
		if child.get("flight_body") != null:
			skin = child
	p.flight.is_hovering = true
	p.velocity = Vector3.ZERO
	await t.frames(60)
	var lit := 0
	for flame: Variant in skin.get("_flames"):
		if is_instance_valid(flame) and (flame as Node3D).visible:
			lit += 1
	t.check(float(skin.get("_spread")) < 0.01, "hovering, the wings stay folded in the pack (%.2f spread)" % float(skin.get("_spread")))
	t.check(lit > 0, "and the pack's jet burns to hold it (%d flame lit)" % lit)
	p.flight.is_hovering = false
	await t.frames(60)
	lit = 0
	for flame: Variant in skin.get("_flames"):
		if is_instance_valid(flame) and (flame as Node3D).visible:
			lit += 1
	t.check(lit == 0, "the jet goes out with the hover")
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


## The boots' low travel is a jet skim, not a skater (Caleb's pick): the
## legs straight and together, trailing behind the hips, and the body
## leaned well forward.
static func _test_boots_skim(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var p := await Immersion._flyer(t, arena, "m", "boots_thruster")
	var skin: Node = null
	for child in p.get_children():
		if child.get("flight_body") != null:
			skin = child
	var skeleton: Skeleton3D = skin.get("_skeleton")
	var legs: Array = skin.get("_glide_legs")
	p.flight.is_skating = true
	var forward := -p.global_basis.z
	for i in 60:
		p.velocity = forward * 18.0
		await t.get_tree().process_frame
	var apart := [0.0]
	var behind := [INF]
	var bent := [0.0]
	var probe: SkeletonModifier3D = WeaponArmScript.Hook.new()
	probe.set("run", func() -> void:
		var ankles := []
		for limb: Array in legs:
			var hip := skeleton.global_transform * skeleton.get_bone_global_pose(limb[0]).origin
			var knee := skeleton.global_transform * skeleton.get_bone_global_pose(limb[1]).origin
			var ankle := skeleton.global_transform * skeleton.get_bone_global_pose(limb[2]).origin
			ankles.append(ankle)
			behind[0] = minf(behind[0], (hip - ankle).dot(forward))
			bent[0] = maxf(bent[0], rad_to_deg((knee - hip).angle_to(ankle - knee)))
		apart[0] = maxf(apart[0], (ankles[0] as Vector3).distance_to(ankles[1])))
	skeleton.add_child(probe)
	for i in 20:
		p.velocity = forward * 18.0
		await t.get_tree().process_frame
	probe.free()
	var up := (skin as Node3D).global_basis.y
	var lean := rad_to_deg(up.angle_to(Vector3.UP))
	print("  boots skim: ankles %.2f m apart, %.2f m behind the hips, knees bent %.0f deg, body leaned %.0f deg" % [apart[0], behind[0], bent[0], lean])
	t.check(apart[0] < 0.35 and bent[0] < 25.0, "skimming low on boots, the legs stay straight and together (%.2f m, %.0f deg)" % [apart[0], bent[0]])
	t.check(behind[0] > 0.1, "trailing behind the hips (%.2f m)" % behind[0])
	t.check(lean > 30.0, "with the body leaned well forward (%.0f deg)" % lean)
	p.flight.is_skating = false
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


## The armor a rig is fitted over measures the same once its plates are
## drawn skinned to the body and the hung ones hidden: the first body to
## wear a frame decides the fit for all, and one measured after the laying
## sank every later rig 5 cm into the back plate.
static func _test_fit_after_laying(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var p := await Immersion._flyer(t, arena, "m", "wings_glide")
	var skin: Node = null
	for child in p.get_children():
		if child.get("flight_body") != null:
			skin = child
	# The plates are laid by a worker thread, so by the clock, not in frames.
	var until := Time.get_ticks_msec() + 20000
	while not (skin.get("_lay_jobs") as Array).is_empty() and Time.get_ticks_msec() < until:
		await t.frames(1)
	var hidden: Array[MeshInstance3D] = []
	for part: Node3D in skin.get("_frame_parts"):
		for node in part.find_children("*", "MeshInstance3D", true, false):
			if not (node as MeshInstance3D).visible:
				hidden.append(node)
	var laid: PackedVector3Array = skin.call("_armor_points")
	for mi in hidden:
		mi.visible = true
	var hung: PackedVector3Array = skin.call("_armor_points")
	t.check(not hidden.is_empty() and laid.size() == hung.size() and laid.size() > 0,
			"armor laid on the body still counts when a rig is fitted over it (%d points of %d)" % [laid.size(), hung.size()])
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


## No rocket flame or nozzle touches a leg (Caleb's ask): a jetpack's two
## flames, and the boots' stabilizers', in every pose of their flight: a
## still hover (the planted stance), a drift, a climb, the prone cruise. The
## flame is its cone from the nozzle to its tip, as long as it is drawn this
## frame (stretched with the throttle), and a leg is the line through hip,
## knee and ankle with its thickness.
static func _test_flames_clear(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var worst := INF
	var where := ""
	for build: String in ["m", "f"]:
		for rig: String in ["jetpack_mk1", "jetpack_mk3", "boots_thruster", "wings_glide"]:
			var p := await Immersion._flyer(t, arena, build, rig)
			var skin: Node = null
			for child in p.get_children():
				if child.get("flight_body") != null:
					skin = child
			var skeleton: Skeleton3D = skin.get("_skeleton")
			var legs: Array = skin.get("_glide_legs")
			var flames: Array = skin.get("_flames")
			var back: Node3D = skin.get("_rig_back")
			var poses := [{"name": "hover", "hover": true}, {"name": "drift", "hover": true, "speed": 7.0},
					{"name": "climb", "thrust": true, "rise": 6.0}, {"name": "cruise", "boost": true, "speed": 16.0}]
			if rig == "wings_glide":
				poses.append({"name": "wing boost", "glide": true, "speed": 26.0})
			for pose: Dictionary in poses:
				var f := p.flight
				f.is_hovering = pose.get("hover", false)
				f.is_thrusting = pose.get("hover", false) or pose.get("thrust", false) or pose.get("boost", false)
				f.is_boosting = pose.get("boost", false)
				f.is_gliding = pose.get("glide", false)
				f.is_boosting_fuel = f.is_gliding
				var forward := -p.global_basis.z
				var gap := [INF]
				var probe: SkeletonModifier3D = WeaponArmScript.Hook.new()
				probe.set("run", func() -> void:
					for limb: Array in legs:
						if limb.is_empty():
							continue
						var hip := skeleton.global_transform * skeleton.get_bone_global_pose(limb[0]).origin
						var knee := skeleton.global_transform * skeleton.get_bone_global_pose(limb[1]).origin
						var ankle := skeleton.global_transform * skeleton.get_bone_global_pose(limb[2]).origin
						for flame: Variant in flames:
							if not is_instance_valid(flame) or not (flame as Node3D).visible or not back.is_ancestor_of(flame):
								continue
							var fl := flame as Node3D
							var nozzle := fl.get_parent() as Node3D
							var size: Vector2 = nozzle.get_meta("flame", Vector2(0.05, 0.5))
							var from := fl.global_position
							var tip := fl.global_transform * Vector3(0, -size.y, 0)
							for k in 9:
								# Along the cone, its radius narrowing to the tip.
								var share := k / 8.0
								var at := from.lerp(tip, share)
								# A slot's flame is flat: as wide as it is toward the leg.
								for bone: Array in [[hip, knee], [knee, ankle]]:
									var way := (Geometry3D.get_closest_point_to_segment(at, bone[0], bone[1]) - at)
									var toward := way.normalized()
									var radius := size.x * (1.0 - share) * Vector2(toward.dot(fl.global_basis.x), toward.dot(fl.global_basis.z)).length()
									gap[0] = minf(gap[0], way.length() - radius - leg_radius))
				skeleton.add_child(probe)
				for i in 50:
					p.velocity = forward * float(pose.get("speed", 0.0)) + Vector3.UP * float(pose.get("rise", 0.0))
					await t.get_tree().process_frame
				probe.free()
				if gap[0] < worst:
					worst = gap[0]
					where = "%s body, %s, %s" % [build, rig, pose.name]
			p.flight.is_hovering = false
			p.flight.is_thrusting = false
			p.flight.is_boosting = false
			p.flight.is_gliding = false
			p.flight.is_boosting_fuel = false
			p.queue_free()
			await t.frames(2)
	print("  rocket flames to the legs: %.3f m at the closest (%s)" % [worst, where])
	t.check(worst > 0.0 and worst < INF, "no back thruster's flame or nozzle touches a leg in any pose (%.3f m clear at the closest: %s)" % [worst, where])
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


## Toes point down in flight on the jetpack and the wings (Caleb: "our toes
## should be pointed downward instead of upward", "besides jet boots which
## are a special case"): heel to toe runs within 50 degrees of the shin's
## line, where a standing foot is near square to it. Boots keep the foot flat
## under the sole, as they stand on their jets.
static func _test_toes(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var arena := Immersion._arena(t)
	var angles := {}
	for rig: String in ["jetpack_mk1", "wings_glide", "boots_thruster"]:
		var p := await Immersion._flyer(t, arena, "m", rig)
		var skin: Node = null
		for child in p.get_children():
			if child.get("flight_body") != null:
				skin = child
		var skeleton: Skeleton3D = skin.get("_skeleton")
		var legs: Array = skin.get("_glide_legs")
		var limb: Array = legs[0]
		p.flight.is_hovering = true
		p.flight.is_thrusting = true
		var toe := -1
		for b in skeleton.get_bone_count():
			if skeleton.get_bone_parent(b) == limb[2]:
				toe = b
		# Settled into the hover first, then read.
		await t.frames(40)
		var seen := await _posed(t, skeleton, func() -> float:
			var knee := skeleton.get_bone_global_pose(limb[1]).origin
			var foot := skeleton.get_bone_global_pose(limb[2]).origin
			var tip := skeleton.get_bone_global_pose(toe).origin
			return rad_to_deg((foot - knee).angle_to(tip - foot)), 10)
		angles[rig] = seen[1]
		p.flight.is_hovering = false
		p.flight.is_thrusting = false
		p.queue_free()
		await t.frames(2)
	print("  foot to shin line: %s" % [angles])
	t.check(angles.jetpack_mk1 < 50.0, "a jetpack's toes point down, along the shin (%.0f deg off its line)" % angles.jetpack_mk1)
	t.check(angles.wings_glide < 50.0, "the wings' toes point down, along the shin (%.0f deg off its line)" % angles.wings_glide)
	t.check(angles.boots_thruster > angles.jetpack_mk1 + 20.0, "jet boots keep the foot flat under the sole (%.0f deg)" % angles.boots_thruster)
	arena.queue_free()
	Look.enabled = was
	await t.frames(2)


## How thick a leg is taken to be round its bone line (metres), suit and
## armor included.
const leg_radius := 0.075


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
