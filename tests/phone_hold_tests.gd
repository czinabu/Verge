extends RefCounted
## Taking the phone out, holding it and putting it away
## (`Locomotion.phone_pose`, `ActionPose.phone`): out of the thigh pocket,
## in the palm with the fingers round it, held out to the right, and back.
## `-- --groups phone_hold` runs just these; by eye,
## `visual_check.tscn -- <dir> --phone-hold-only`.

const Handheld := preload("res://core/phone/handheld.gd")
const Locomotion := preload("res://core/visual/locomotion.gd")
const SkinScript := preload("res://core/visual/actor_skin.gd")


static func run(t: Node) -> void:
	print("Phone: out of the pocket and into the palm")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine", "blade_scrap"])
	for bot: Variant in raid.bots:
		if is_instance_valid(bot) and (bot as Actor).has_node("Brain"):
			(bot as Actor).get_node("Brain").set_physics_process(false)
	var p := raid.player
	p._draw_weapon(p.weapon_for_key(1))
	await t.frames(60)
	var skin := p.get_node_or_null("Skin") as SkinScript
	t.check(skin != null and skin.locomotion != null, "the player has a body to hold it with")
	if skin != null and skin.locomotion != null:
		await _hold(t, p, skin)
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


static func _hold(t: Node, p: Actor, skin: SkinScript) -> void:
	var skeleton: Skeleton3D = (skin.locomotion as Locomotion).skeleton
	var pose := ActionPose.of(p)
	# The bones as shown: only final inside the skeleton's update.
	var bones := {}
	skeleton.skeleton_updated.connect(func() -> void:
		for bone: String in ["Wrist.R", "Middle3.R", "Middle4.R", "Ring3.R", "Ring4.R", "Pinky3.R", "Pinky4.R", "Thumb4.R", "Index4.R"]:
			bones[bone] = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin)
	var limits: JointLimits = skin.joint_limits
	limits.watch = true
	limits.reset_watch()
	var gun := p.get_active_weapon()
	t.check(skin._in_hand == gun, "a gun in hand to begin with")
	p.cmd.phone = true
	var taken_at := Vector3.INF
	var with_gun := false
	var read_early := false
	var near := INF
	var far := 0.0
	var leap := 0.0
	var last := Vector3.INF
	var shown_at := 0
	for i in 90:
		await t.get_tree().process_frame
		var prop: Node3D = skin._phone_prop
		if prop == null or not prop.visible:
			continue
		var hand: Vector3 = bones["Wrist.R"]
		if taken_at == Vector3.INF:
			limits.reset_watch()
			taken_at = p.global_transform.affine_inverse() * hand
			with_gun = skin._in_hand != null
			read_early = skin.handheld() != null
			shown_at = i
			continue
		if i < shown_at + 3:
			continue
		var at := prop.global_position
		near = minf(near, at.distance_to(hand))
		far = maxf(far, at.distance_to(hand))
		if last != Vector3.INF:
			leap = maxf(leap, at.distance_to(last))
		last = at
	t.check(taken_at != Vector3.INF and taken_at.y < 1.05 and taken_at.x > 0.1,
			"the phone leaves the thigh pocket, the hand down at it (%s)" % taken_at)
	t.check(not with_gun, "and only once the gun is put away")
	t.check(not read_early, "on its way up it is not yet a screen to zoom in on")
	t.check(far - near < 0.01, "it stays put in the hand all the way up (%.3f to %.3f m from the wrist)" % [near, far])
	t.check(leap < 0.12, "and comes up in a sweep, never a jump (%.3f m in a frame at most)" % leap)
	limits.watch = false
	var worst := limits.worst_of()
	t.check(worst.is_empty() or worst[2] == "stretch" or float(worst[1]) < 12.0, "no joint is bent past a person's reach on the way (%s)" % str(worst))
	t.check(pose.phone == 1.0 and skin.handheld() != null, "then it is up to be read")
	var phone: Node3D = skin.handheld()
	if phone == null:
		return
	var eyes: Vector3 = p.get_eye_position()
	var middle := phone.global_position
	t.check(middle.y < eyes.y - 0.12 and middle.y > p.global_position.y + 1.1, "held at chest height, below the face")
	var from_body := p.global_transform.affine_inverse() * middle
	t.check(from_body.x > 0.28 and from_body.z < -0.2,
			"out to the right past the shoulder, so the back never hides it from behind (%s)" % from_body)
	var facing := phone.global_basis.z.normalized().dot((eyes - middle).normalized())
	t.check(facing > 0.94, "its screen turned to the eyes (%.2f)" % facing)
	t.check(phone.global_basis.y.normalized().dot(Vector3.UP) > 0.5, "the right way up")
	t.check(absf(phone.global_basis.get_scale().y - 1.0) < 0.02, "at its own size")
	# The hand is round it: the fingers past its left edge, the thumb at its
	# right, and no fingertip standing over the middle of the screen.
	var half := Handheld.body_size() * 0.5
	var to_phone := phone.global_transform.affine_inverse()
	for finger: String in ["Middle", "Ring", "Pinky"]:
		var knuckle := to_phone * (bones[finger + "3.R"] as Vector3)
		var tip := to_phone * (bones[finger + "4.R"] as Vector3)
		t.check(knuckle.x < -half.x + 0.004 and tip.x < -half.x + 0.02,
				"the %s finger goes round the far edge (%s, tip %s)" % [finger.to_lower(), knuckle, tip])
	var thumb := to_phone * (bones["Thumb4.R"] as Vector3)
	t.check(thumb.x > half.x - 0.025 and absf(thumb.y) < half.y, "the thumb lies up the near edge (%s)" % thumb)
	var index := to_phone * (bones["Index4.R"] as Vector3)
	t.check(index.z < 0.0, "the forefinger is behind it (%s)" % index)
	# Back in the pocket, and only then the gun.
	p.cmd.phone = false
	var both := false
	for i in 90:
		await t.get_tree().process_frame
		both = both or (skin._phone_prop.visible and skin._in_hand != null)
	t.check(not skin._phone_prop.visible and skin.handheld() == null and pose.phone == 0.0, "put away, it is gone from the hand")
	t.check(not both and skin._in_hand == gun, "and the gun is drawn again by the empty hand")
	# Called for in a fight, the hand is quicker.
	p.cmd.phone = true
	await t.frames(90)
	p.cmd.phone = false
	p.cmd.secondary = true
	await t.frames(14)
	t.check(pose.phone <= 0.01, "with a weapon called for it is away at once (%.2f)" % pose.phone)
	p.cmd.secondary = false
