extends RefCounted
## Joints keep to a person's range (`JointLimits`, Caleb: "make sure all
## animations look clean", built "so it allows for a lot of new animations
## but only stays natural bending and flexibility wise"):
## - the limits themselves, on a bare body posed by hand: a knee bent
##   sideways or backward is set right with the foot where it was, a wrist
##   wrung past its range turns the forearm instead with the hand facing
##   the same way, a stretched bone is put back, and a pose inside every
##   range is left exactly as it was;
## - every clip a person plays (`Look.HUMAN_ANIMS`): the hinge step and the
##   wrist's turn fix what they fix without moving a hand or foot, and the
##   clamp after them (the safety net) does little: no more than
##   `JointLimits.HUMAN_SLACK` degrees, except the pack clips listed in
##   `CLIP_SLACK` with what they need today, which may only shrink. A new
##   clip that bends a body wrong fails here;
## - a body in play on the Test Range, through the ways it moves, aims and
##   fights with each kind of weapon: the hooks over the clips are kept the
##   same way (`GAME_SLACK`), the limits are the last thing that poses the
##   body, and they cost little.

## Pack clips that lean on the clamp today: clip -> [the most (degrees) any
## bone of it is clamped, the most (metres) a hand or foot is moved off
## where the clip puts it]. Remake a clip and lower (or drop) its entry; a
## clip not named here gets `JointLimits.HUMAN_SLACK` and `CLIP_MOVE`.
const CLIP_SLACK := {
	"Idle_Neutral": [11, 0.04],
	"Run": [5, 0.07],
	# The slow run's upper arm rolls a little past its range with the elbow
	# ahead, as the run's does; the hand stays where it is keyed.
	"Jog": [6, 0.0],
	"Death": [26, 0.03],
	"Run_Shoot": [29, 0.05],
	"Run_Left": [8, 0.04],
	"Run_Right": [8, 0.04],
	"SafetyVault": [28, 0.02],
	"ClimbUp_1m": [18, 0.04],
	"Kick_Right": [26, 0.23],
	"Slide_L": [38, 0.01],
	"Slide_Start_L": [30, 0.03],
	"Slide_Exit_L": [29, 0.01],
	"Jump": [18, 0.01],
	"Sword_Idle": [28, 0.01],
	"Hit_Knockback": [30, 0.01],
	"LayToIdle": [33, 0.01],
	"Hit_Chest": [3, 0.03],
	"Hit_Head": [3, 0.03],
	"Hit_Stomach": [20, 0.01],
	"Hit_Shoulder_R": [11, 0.01],
	"Bandage": [32, 0.01],
	"PickUp_Table": [10, 0.03],
	"PickUp_Kneeling": [38, 0.03],
	"Chest_Open": [24, 0.03],
	"Crouch_Idle": [7, 0.01],
	"Crouch_Fwd": [6, 0.01],
	"Crouch_Bwd": [18, 0.01],
	"Crouch_Left": [19, 0.01],
	"Crouch_Right": [20, 0.01],
	"Jump_Land": [21, 0.03],
	"Death02": [36, 0.03],
}
const CLIP_MOVE := 0.01
const WeaponArm := preload("res://core/visual/weapon_arm.gd")
## The most any bone is clamped in play, in degrees, by kind of weapon
## held and the way of moving.
const GAME_SLACK := {
	"rifle_carbine, stand hip": 9,
	"rifle_carbine, stand": 9,
	"rifle_carbine, stand aim": 10,
	"rifle_carbine, sprint": 9,
	"rifle_carbine, run and shoot": 16,
	"rifle_carbine, strafe in the sights": 18,
	"rifle_carbine, slide": 28,
	"rifle_carbine, crouch": 6,
	"rifle_carbine, crouch walk": 7,
	"rifle_carbine, crouch aim": 7,
	"pistol_service, stand": 9,
	"pistol_service, stand hip": 9,
	"pistol_service, stand aim": 9,
	"pistol_service, run and shoot": 19,
	"pistol_service, strafe in the sights": 22,
	"pistol_service, slide": 16,
	"pistol_service, crouch aim": 4,
	"blade_scrap, walk": 6,
	"blade_scrap, jog": 6,
	"blade_scrap, sprint": 17,
	"blade_scrap, run and shoot": 6,
	"blade_scrap, slide": 15,
}
## The most the limits may take a pose on average (microseconds, a CI
## machine, watching): a body posed every frame keeps them.
const COST_US := 250.0
## [name, local velocity as a share of walk speed (x right, z back), slide,
## crouch, shooting, aiming]
const MOVES := [
	["stand", Vector3.ZERO, false, false, false, false],
	["stand hip", Vector3.ZERO, false, false, true, false],
	["stand aim", Vector3.ZERO, false, false, false, true],
	["walk", Vector3(0, 0, -0.4), false, false, false, false],
	["jog", Vector3(0, 0, -1), false, false, false, false],
	["sprint", Vector3(0, 0, -1.6), false, false, false, false],
	["strafe left", Vector3(-1, 0, 0), false, false, false, false],
	["strafe right", Vector3(1, 0, 0), false, false, false, false],
	["backpedal", Vector3(0, 0, 1), false, false, false, false],
	["run and shoot", Vector3(0, 0, -1), false, false, true, false],
	["strafe in the sights", Vector3(-0.5, 0, 0), false, false, false, true],
	["slide", Vector3(0, 0, -1.8), true, false, false, false],
	["crouch", Vector3.ZERO, false, true, false, false],
	["crouch walk", Vector3(0, 0, -0.5), false, true, false, false],
	["crouch aim", Vector3.ZERO, false, true, false, true],
]


static func run(t: Node) -> void:
	print("Joints keep to a person's range")
	await _check_by_hand(t)
	await _check_clips(t)
	Look.enabled = true
	for id: String in ["rifle_carbine", "pistol_service", "blade_scrap"]:
		await _check_play(t, id)
	Look.enabled = false


## A bare body in the tree, its clip player stepped by hand, with a hook
## just before the limits (where a test sets a pose) and the limits last.
static func _bare(t: Node) -> Dictionary:
	var scene: PackedScene = load("res://assets/characters/humans/body_m.glb")
	var root: Node3D = scene.instantiate()
	t.add_child(root)
	var skeleton := root.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null:
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var hook := WeaponArm.Hook.new()
	skeleton.add_child(hook)
	var limits := JointLimits.new()
	limits.setup(skeleton)
	skeleton.add_child(limits)
	return {"root": root, "skeleton": skeleton, "player": player, "hook": hook, "limits": limits}


## Poses the bare body with `pose` (inside the hook) and returns each named
## bone's global pose as `pose` left it and as the limits left it.
static func _posed(t: Node, body: Dictionary, pose: Callable, bones: Array) -> Dictionary:
	var skeleton: Skeleton3D = body["skeleton"]
	var seen := {"before": {}, "after": {}}
	(body["hook"] as WeaponArm.Hook).run = func() -> void:
		pose.call(skeleton)
		for bone: String in bones:
			seen["before"][bone] = skeleton.get_bone_global_pose(skeleton.find_bone(bone))
	var catch := func() -> void:
		for bone: String in bones:
			seen["after"][bone] = skeleton.get_bone_global_pose(skeleton.find_bone(bone))
		seen["read"] = (body["limits"] as JointLimits).measure(skeleton)
	skeleton.skeleton_updated.connect(catch)
	await t.frames(2)
	skeleton.skeleton_updated.disconnect(catch)
	(body["hook"] as WeaponArm.Hook).run = Callable()
	return seen


static func _joint(limits: JointLimits, name: String) -> JointLimits.Joint:
	for joint in limits._trunk + limits._after:
		if joint.name == name:
			return joint
	for limb in limits._limbs:
		for joint: JointLimits.Joint in [limb.upper, limb.hinge, limb.end]:
			if joint.name == name:
				return joint
	return null


static func _check_by_hand(t: Node) -> void:
	var body := _bare(t)
	var limits: JointLimits = body["limits"]
	var skeleton: Skeleton3D = body["skeleton"]
	await t.frames(2)
	t.check(not limits._limbs.is_empty() and limits._limbs.size() == 4, "the human rig's limits fit a person's skeleton (4 limbs)")
	var knee := _joint(limits, "LowerLeg.L")
	var wrist := _joint(limits, "Wrist.L")
	var set_turn := func(sk: Skeleton3D, joint: JointLimits.Joint, flex: float, side: float, twist: float) -> void:
		sk.set_bone_pose_rotation(joint.bone, joint.rest * JointLimits._swing_of(joint, flex, side)
				* Quaternion(Vector3.UP, twist))
	# A knee bent 50 degrees and leaning 40 out of its plane: a hinge again,
	# the foot where it was.
	var seen := await _posed(t, body, func(sk: Skeleton3D) -> void: set_turn.call(sk, knee, 0.9, 0.7, 0.0),
			["Foot.L"])
	var read: Vector3 = seen["read"]["LowerLeg.L"]
	var moved: float = (seen["before"]["Foot.L"] as Transform3D).origin.distance_to((seen["after"]["Foot.L"] as Transform3D).origin)
	t.check(absf(read.y) <= rad_to_deg(limits.hinge_keep) + 0.5 and read.x > 0.0,
			"a knee bent sideways bends in its own plane again (%.1f deg out of it, %.1f folded)" % [read.y, read.x])
	t.check(moved < 0.002, "and the foot stays where it was (%.4f m)" % moved)
	# A knee bent 30 degrees backward: it bends forward, the foot kept.
	seen = await _posed(t, body, func(sk: Skeleton3D) -> void:
		set_turn.call(sk, knee, -0.5, 0.0, 0.0)
		var hip := _joint(limits, "UpperLeg.L")
		set_turn.call(sk, hip, 0.6, 0.0, 0.0), ["Foot.L"])
	read = seen["read"]["LowerLeg.L"]
	moved = (seen["before"]["Foot.L"] as Transform3D).origin.distance_to((seen["after"]["Foot.L"] as Transform3D).origin)
	t.check(read.x >= rad_to_deg(knee.flex.x) - 0.5, "a knee bent backward bends the right way (%.1f deg)" % read.x)
	t.check(moved < 0.002, "and the foot stays where it was (%.4f m)" % moved)
	# A wrist wrung 80 degrees about the forearm: the forearm turns instead,
	# the hand facing as it did.
	# Turned the way the forearm has room to take it (palm toward up).
	var forearm := _joint(limits, "LowerArm.L")
	var room := 1.0 if forearm.twist.y > -forearm.twist.x else -1.0
	seen = await _posed(t, body, func(sk: Skeleton3D) -> void:
		set_turn.call(sk, forearm, 0.6, 0.0, 0.0)
		set_turn.call(sk, wrist, 0.0, 0.0, 1.4 * room), ["Wrist.L"])
	read = seen["read"]["Wrist.L"]
	var before_hand: Basis = (seen["before"]["Wrist.L"] as Transform3D).basis.orthonormalized()
	var after_hand: Basis = (seen["after"]["Wrist.L"] as Transform3D).basis.orthonormalized()
	var turned := rad_to_deg(before_hand.get_rotation_quaternion().angle_to(after_hand.get_rotation_quaternion()))
	t.check(absf(read.z) <= rad_to_deg(wrist.twist.y) + 0.5, "a wrung wrist turns no further than a wrist does (%.1f deg)" % read.z)
	t.check(turned < 1.0, "and the hand faces the way it did (%.2f deg off)" % turned)
	# A foot pushed 5 cm off the end of its shin is put back.
	seen = await _posed(t, body, func(sk: Skeleton3D) -> void:
		var foot := sk.find_bone("Foot.L")
		sk.set_bone_pose_position(foot, sk.get_bone_rest(foot).origin + Vector3(0.05, 0.0, 0.0)), ["Foot.L", "LowerLeg.L"])
	var shin: Transform3D = seen["after"]["LowerLeg.L"]
	var gap := (shin * skeleton.get_bone_rest(skeleton.find_bone("Foot.L")).origin).distance_to((seen["after"]["Foot.L"] as Transform3D).origin)
	t.check(gap < 0.001, "a stretched shin is its own length again (%.4f m off)" % gap)
	# A pose inside every range is left exactly as it was.
	var inside := ["Chest", "Neck", "UpperArm.R", "LowerArm.R", "UpperLeg.R", "LowerLeg.R", "Foot.R"]
	seen = await _posed(t, body, func(sk: Skeleton3D) -> void:
		set_turn.call(sk, _joint(limits, "Chest"), 0.2, 0.1, 0.1)
		set_turn.call(sk, _joint(limits, "Neck"), -0.2, 0.0, 0.3)
		set_turn.call(sk, _joint(limits, "UpperArm.R"), 0.4, -0.8, 0.2)
		set_turn.call(sk, _joint(limits, "LowerArm.R"), 0.9, 0.0, 0.5)
		set_turn.call(sk, _joint(limits, "UpperLeg.R"), 0.5, 0.1, 0.1)
		set_turn.call(sk, _joint(limits, "LowerLeg.R"), 0.7, 0.0, 0.1)
		set_turn.call(sk, _joint(limits, "Foot.R"), 0.2, 0.1, 0.0), inside)
	var most := 0.0
	for bone: String in inside:
		most = maxf(most, (seen["before"][bone] as Transform3D).origin.distance_to((seen["after"][bone] as Transform3D).origin))
		most = maxf(most, (seen["before"][bone] as Transform3D).basis.get_rotation_quaternion().angle_to(
				(seen["after"][bone] as Transform3D).basis.get_rotation_quaternion()) * 0.1)
	t.check(most < 0.0005, "a pose inside every range is left as it was (%.5f)" % most)
	(body["root"] as Node).queue_free()
	await t.frames(1)


## Every clip a person plays, sampled through, kept by the limits.
static func _check_clips(t: Node) -> void:
	var body := _bare(t)
	var limits: JointLimits = body["limits"]
	var skeleton: Skeleton3D = body["skeleton"]
	var player: AnimationPlayer = body["player"]
	await t.frames(2)
	var ends := ["Wrist.L", "Wrist.R", "Foot.L", "Foot.R"]
	var before := {}
	(body["hook"] as WeaponArm.Hook).run = func() -> void:
		for bone: String in ends:
			before[bone] = skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
	var moved := [0.0]
	var catch := func() -> void:
		for bone: String in ends:
			if before.has(bone):
				moved[0] = maxf(moved[0], (before[bone] as Vector3).distance_to(
						skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin))
	skeleton.skeleton_updated.connect(catch)
	limits.watch = true
	var clips := {}
	for key: String in Look.HUMAN_ANIMS:
		clips[Look.HUMAN_ANIMS[key]] = true
	# The walk, the slow run and the rolls last, as the game plays them (`Look.use_gait`),
	# the rest as they come with the body.
	var own := ["Walk", "Walk_Gun", "Jog", "Jog_Gun", "Run_Back", "Run_Back_Gun", "Jog_Back", "Jog_Back_Gun",
			"Roll", "Roll_Right", "Dive", "Dive_Right", "Backstep", "Backstep_Right"]
	for clip: String in own:
		clips.erase(clip)
	for clip: String in clips.keys() + own:
		if clip == own[0]:
			Look.use_gait(body["root"], "m")
		var anim := player.get_animation(clip)
		if anim == null:
			t.check(false, "%s: the body has the clip" % clip)
			continue
		player.play(clip)
		limits.reset_watch()
		moved[0] = 0.0
		var at := 0.0
		while at <= anim.length:
			player.seek(at, true)
			limits.watch_tag = "%.2f s" % at
			await t.frames(1)
			at += 1.0 / 15.0
		var worst := limits.worst_of()
		var most: float = worst[1] if not worst.is_empty() and worst[2] != "stretch" else 0.0
		var slack: Array = CLIP_SLACK.get(clip, [JointLimits.HUMAN_SLACK, CLIP_MOVE])
		t.check(most <= float(slack[0]) + 0.5, "%s: kept with little clamping (%.1f deg, at most %.1f%s)"
				% [clip, most, float(slack[0]), "" if worst.is_empty() else ", %s at %s" % [worst[0], worst[3]]])
		t.check(moved[0] <= float(slack[1]) + 0.005, "%s: hands and feet stay where the clip puts them (%.3f m, at most %.3f)"
				% [clip, moved[0], float(slack[1])])
	skeleton.skeleton_updated.disconnect(catch)
	limits.watch = false
	(body["root"] as Node).queue_free()
	await t.frames(1)


static func _check_play(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "plate_light"])
	await t.frames(5)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i].item_id == id:
			p._draw_weapon(i)
	await t.frames(60)
	p.set_physics_process(false)
	var skin = p.get_node_or_null("Skin")
	var limits: JointLimits = skin.joint_limits if skin != null else null
	t.check(limits != null, "%s: a person's body keeps joint limits" % id)
	if limits == null:
		raid.queue_free()
		return
	var skeleton := limits.get_skeleton()
	var last: Node = null
	for child in skeleton.get_children():
		if child is SkeletonModifier3D:
			last = child
	t.check(last == limits, "%s: the limits are the last step of the pose (last is %s)" % [id, last.name if last else "none"])
	var gun := p.get_active_weapon() as Gun
	var spent := [0, 0]
	limits.watch = true
	for move: Array in MOVES:
		var name: String = move[0]
		var low: bool = move[3]
		limits.reset_watch()
		limits.watch_tag = name
		var waited := 0.0
		while waited < 1.5:
			p.velocity = p.global_basis * ((move[1] as Vector3) * p.walk_speed)
			p.slide_left = 0.5 if move[2] else 0.0
			p.slide_low = 1.0 if move[2] else 0.0
			p.cmd.crouch = low
			p.crouched = low
			p.crouch = 1.0 if low else 0.0
			p.cmd.primary = move[4]
			p.cmd.secondary = move[5]
			if gun != null:
				gun._aiming = move[5]
			if waited < 0.5:
				limits.reset_watch()
			await t.get_tree().process_frame
			waited += t.get_process_delta_time()
		var worst := limits.worst_of()
		var most: float = worst[1] if not worst.is_empty() and worst[2] != "stretch" else 0.0
		var key := "%s, %s" % [id, name]
		t.check(most <= float(GAME_SLACK.get(key, JointLimits.HUMAN_SLACK)) + 0.5,
				"%s: kept with little clamping (%.1f deg, at most %.1f%s)" % [key, most,
				float(GAME_SLACK.get(key, JointLimits.HUMAN_SLACK)), "" if worst.is_empty() else ", " + str(worst[0])])
		print("    %s: worst %s, limbs laid %d (swung round %d), %.1f us a pose" % [key, str(worst), limits.limbs_fixed,
				limits.limbs_flipped, float(limits.spent_usec) / maxf(1.0, limits.kept)])
		spent[0] += limits.spent_usec
		spent[1] += limits.kept
	limits.watch = false
	print("    %s: the limits took %.1f us a pose on average (watching)" % [id, float(spent[0]) / maxf(1.0, float(spent[1]))])
	# What they cost in play, nobody watching: running and shooting.
	limits.spent_usec = 0
	limits.kept = 0
	for i in 90:
		p.velocity = p.global_basis * (Vector3.FORWARD * p.walk_speed)
		p.cmd.primary = true
		await t.get_tree().process_frame
	p.cmd.primary = false
	var each := float(limits.spent_usec) / maxf(1.0, float(limits.kept))
	t.check(each < COST_US, "%s: the limits cost little (%.1f us a pose, under %.0f)" % [id, each, COST_US])
	raid.queue_free()
	await t.frames(2)
