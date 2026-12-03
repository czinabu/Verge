extends RefCounted
## Every weapon held naturally (Caleb: "100% sure there is no clipping on
## any weapon holding or twitching of the arms or elbows"): each weapon in
## `ItemDB` (one of each model; a tier shares its base's) is drawn on the
## Test Range in light armor and held standing, walking, jogging,
## sprinting, strafing, crouched and aimed (a gun in its sights, a blade
## or fists on guard). Read on the posed bones (inside `skeleton_updated`),
## in the chest's frame so the stride's turn and bob are left out:
##  - no arm goes into the trunk or the armor on it, measured against the
##    outline the arms keep out of the way the arm does
##    (`WeaponArm._arm_depth`, as `arm_clear_tests.gd` does);
##  - no upper arm, forearm or hand turns more than `TWITCH` in a frame
##    (a held pose swings with the stride but never jumps).
## The hand against the weapon's own model (fingers into a handle) is the
## weapon models' checks (`tools/gun_fit`, `make_grips`).

const ArmScript := preload("res://core/visual/weapon_arm.gd")

## [name, local velocity as a share of walk speed (x right, z back), crouch, aim]
const MOVES := [
	["stand", Vector3.ZERO, false, false],
	["walk", Vector3(0, 0, -0.4), false, false],
	["jog", Vector3(0, 0, -1), false, false],
	["sprint", Vector3(0, 0, -1.6), false, false],
	["strafe", Vector3(-1, 0, 0), false, false],
	["crouch walk", Vector3(0, 0, -0.5), true, false],
	["aim", Vector3.ZERO, false, true],
	["aim and strafe", Vector3(0.5, 0, 0), false, true],
]
## The most an arm bone may turn in a frame at 60 a second, in radians.
const TWITCH := 0.45
## The most an arm bone's swing may grow from one frame to the next: an
## elbow flipping or a flicker leaps out of the motion, a sprint's arm pump
## (up to `TWITCH` a frame) does not.
const LEAP := 0.12
## The most an arm bone may roll about its own line in a frame (a forearm
## turning with the hand), radians.
const ROLL := 0.3
## How deep into the trunk an arm may graze, in the arm's units (as
## `arm_clear_tests.gd`), and for how many frames of a move.
const DEPTH := 0.1
const DEEP_FRAMES := 3
## How deep an upper arm may sit in the side of the chest a little over
## halfway down it (`_deepest_posed`): an elbow tucked in on the move went
## 0.08 in before the elbow's swing saw it.
const SIDE_DEPTH := 0.025
## How far along a long gun the off hand may sit from its fore end, m.
const FORE_SHORT := 0.025


## The holds are brought up a kind of weapon at a time (Caleb's call:
## guns and one-handed blades first): weapons held in both hands and the
## power weapons keep their earlier holds until their own pass, and join
## these checks with it (`HOLD_ALL=1` runs them now).
const LATER_TAGS := ["two_handed", "power"]


static func run(t: Node) -> void:
	print("Every weapon held without clipping or twitching")
	Look.enabled = true
	for id: String in ItemDB.all_ids():
		var later := false
		for tag: String in LATER_TAGS:
			later = later or (ItemDB.has_tag(id, tag) and OS.get_environment("HOLD_ALL") == "")
		if later or not ItemDB.has_tag(id, "weapon") or id.contains("_mk") or (OS.get_environment("HOLD_ONLY") != "" and not id in OS.get_environment("HOLD_ONLY").split(",")) \
				or (OS.get_environment("HOLD_TAG") != "" and not ItemDB.has_tag(id, OS.get_environment("HOLD_TAG"))):
			continue
		await _check_weapon(t, id)
	Look.enabled = false


static func _check_weapon(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	var power := ItemDB.has_tag(id, "power")
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine" if power else id, "plate_light"])
	await t.frames(5)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	if power:
		Loadout.set_power(p, id)
	for i in p.weapons.size():
		if p.weapons[i].item_id == id:
			p._draw_weapon(i)
	p.set_physics_process(false)
	await t.frames(60)
	var weapon: Weapon = p.get_active_weapon()
	var skin = p.get_node_or_null("Skin")
	var arm = skin.arm if skin != null else null
	if weapon == null or weapon.item_id != id or arm == null:
		t.check(false, "%s: drawn and held by a posed arm" % id)
		raid.queue_free()
		await t.frames(2)
		return
	var sk: Skeleton3D = arm.skeleton
	if OS.get_environment("HOLD_ORDER") != "":
		print("    ORDER ", sk.get_children().filter(func(n): return n is SkeletonModifier3D).map(func(n): return n.name))
	if OS.get_environment("HOLD_SOFT") != "":
		arm.soft_most = float(OS.get_environment("HOLD_SOFT"))
		arm.soft_from = minf(arm.soft_from, arm.soft_most - 0.1)
	if OS.get_environment("HOLD_FORTH") != "":
		arm.gun_off_forth_steps = int(OS.get_environment("HOLD_FORTH"))
	if OS.get_environment("HOLD_CARRY") != "":
		var c := OS.get_environment("HOLD_CARRY").split_floats(",")
		arm._pose().carry_low_long = Vector3(c[0], c[1], c[2])
	if OS.get_environment("HOLD_FREE") != "":
		arm.gun_off_on_handle = false
	if OS.get_environment("HOLD_CROUCH") != "":
		var c := OS.get_environment("HOLD_CROUCH").split_floats(",")
		arm._pose().carry_crouch_long = Vector3(c[0], c[1], c[2])
	if OS.get_environment("HOLD_STOCK") != "":
		arm._pose().stock_ahead = float(OS.get_environment("HOLD_STOCK"))
	if OS.get_environment("HOLD_PULL") != "":
		arm.reach_pull_limit = float(OS.get_environment("HOLD_PULL"))
	if OS.get_environment("HOLD_SLIDE") != "":
		arm.pull_before_slide = false
	if OS.get_environment("HOLD_NOCLEAR") != "":
		arm.keep_clear = false
	var bones: Array = []
	for name: String in ["UpperArm.R", "LowerArm.R", "Wrist.R", "UpperArm.L", "LowerArm.L", "Wrist.L"]:
		bones.append(sk.find_bone(name))
	var chest := sk.find_bone("Chest")
	var stages := {}
	var data_on := [false]
	if OS.get_environment("HOLD_STAGES") != "":
		for after: String in ["ClipBody", "ArmsClearArmor", "GunUpperBody", "RunTrunk", "SprintStride", "RunSettle", "GunReach", "ClearReach", "ArmReach", "PlaceWeapon", "ClipOffReach", "ClearOffReach", "OffArmReach", "SteadyHand", "ClearSwivel", "Grip", "HealAndReach"]:
			var at_node := sk.get_node_or_null(after)
			if at_node == null:
				continue
			var probe: SkeletonModifier3D = ArmScript.Hook.new()
			probe.name = "Probe_" + after
			var tag := after
			probe.run = func() -> void:
				var a := sk.get_bone_global_pose(bones[0]).origin
				var e := sk.get_bone_global_pose(bones[1]).origin
				var w := sk.get_bone_global_pose(bones[2]).origin
				var tgt: Vector3 = sk.global_transform.affine_inverse() * (arm._target as Node3D).global_position
				var la := sk.get_bone_global_pose(bones[3]).origin
				var le := sk.get_bone_global_pose(bones[4]).origin
				var lw := sk.get_bone_global_pose(bones[5]).origin
				var ltg: Vector3 = sk.global_transform.affine_inverse() * (arm._off_target as Node3D).global_position
				var cf := sk.get_bone_global_pose(sk.find_bone("Chest")).affine_inverse()
				var wq := (cf.basis.orthonormalized() * sk.get_bone_global_pose(bones[2]).basis.orthonormalized()).get_rotation_quaternion()
				var was_q: Quaternion = stages.get(tag + "_q", wq)
				stages[tag + "_d"] = "%s w%.2f" % [tag, (wq * Vector3.UP).angle_to(was_q * Vector3.UP)]
				stages[tag + "_q"] = wq
				if OS.get_environment("HOLD_YAW") != "" and data_on[0] and Engine.get_process_frames() % 30 == 0:
					print("      yaw %s chest %s hips %s" % [tag, (sk.get_bone_global_pose(chest).basis.get_euler() * 57.3).snappedf(0.1), (sk.get_bone_global_pose(sk.find_bone("Hips")).basis.get_euler() * 57.3).snappedf(0.1)])
				stages[tag] = "%s %.0f/%.3f t%.3f e%s | L %.0f/%.3f t%.3f" % [tag, rad_to_deg((e - a).angle_to(w - e)), a.distance_to(w), a.distance_to(tgt), (cf * e - cf * a).snappedf(0.01),
						rad_to_deg((le - la).angle_to(lw - le)), la.distance_to(lw), la.distance_to(ltg)]
			sk.add_child(probe)
			sk.move_child(probe, at_node.get_index() + 1)
	var data := {"leap": 0.0, "leap_at": "", "swings": [], "roll": 0.0, "roll_at": "", "fore": 0.0, "last": [], "twitch": 0.0, "twitch_at": "", "deep": -INF, "deep_frames": 0, "side": -INF, "on": false}
	# A long gun's off hand on its fore end (the "ForeGrip" marker): the
	# middle finger's root no further along the gun from it than
	# `FORE_SHORT` (Caleb: the off hand sat under the trigger).
	var fore: Node3D = null
	if weapon is Gun and not (weapon as Gun).is_sidearm and weapon.visual != null:
		fore = weapon.visual.get_node_or_null("ForeGrip") as Node3D
		if fore == null:
			fore = weapon.visual.get_node_or_null("Model/ForeGrip") as Node3D
	var middle := sk.find_bone("Middle1.L")
	var catch := func() -> void:
		if not data["on"]:
			return
		var to_chest := sk.get_bone_global_pose(chest).basis.orthonormalized().inverse()
		if OS.get_environment("HOLD_CHEST") != "" and Engine.get_process_frames() % 20 == 0:
			var hb := sk.find_bone("Head")
			var hips := sk.find_bone("Hips")
			print("      chest %s hips %s head %s chest_at %s" % [sk.get_bone_global_pose(chest).basis.get_euler() * 57.3, sk.get_bone_global_pose(hips).basis.get_euler() * 57.3,
					sk.get_bone_global_pose(hb).basis.get_euler() * 57.3, sk.get_bone_global_pose(chest).origin])
		var now: Array = []
		for b: int in bones:
			now.append((to_chest * sk.get_bone_global_pose(b).basis.orthonormalized()).get_rotation_quaternion())
		var last: Array = data["last"]
		if last.size() == now.size():
			for i in now.size():
				# Split into the swing of the bone's line (an elbow or a
				# hand thrown) and the roll about it (a forearm turning).
				var axis_now := (now[i] as Quaternion) * Vector3.UP
				var axis_last := (last[i] as Quaternion) * Vector3.UP
				var swing := axis_now.angle_to(axis_last)
				var turn := (now[i] as Quaternion).angle_to(last[i] as Quaternion)
				var roll := maxf(turn - swing, 0.0)
				if roll > data["roll"]:
					data["roll"] = roll
					data["roll_at"] = sk.get_bone_name(bones[i])
				turn = swing
				# A twitch is a jump out of the motion, not a fast one: how
				# much more this frame's swing is than the last frame's
				# (a sprint's arm pumps quickly but smoothly; a flip or a
				# flicker leaps from almost nothing).
				var was_swing: float = (data["swings"] as Array)[i] if (data["swings"] as Array).size() == now.size() else swing
				var leap := swing - was_swing
				if leap > data["leap"]:
					data["leap"] = leap
					data["leap_at"] = sk.get_bone_name(bones[i])
				if OS.get_environment("HOLD_DUMP") != "" and turn > float(OS.get_environment("HOLD_DUMP")):
					var tc := sk.get_bone_global_pose(chest).affine_inverse()
					var sh := tc * sk.get_bone_global_pose(bones[0]).origin
					var el := tc * sk.get_bone_global_pose(bones[1]).origin
					var wr := tc * sk.get_bone_global_pose(bones[2]).origin
					print("      f%d %s %.2f hand %s elbow %s bend %.0f" % [Engine.get_process_frames(), sk.get_bone_name(bones[i]), turn,
							wr - sh, el - sh, rad_to_deg((el - sh).angle_to(wr - el))])
					if not stages.is_empty():
						var ds: Array = []
						for k: String in stages:
							if k.ends_with("_d"):
								ds.append(stages[k])
						print("        ", ds)
				if turn > data["twitch"]:
					data["twitch"] = turn
					data["twitch_at"] = sk.get_bone_name(bones[i])
		data["last"] = now
		var swings: Array = []
		if last.size() == now.size():
			for i in now.size():
				swings.append(((now[i] as Quaternion) * Vector3.UP).angle_to((last[i] as Quaternion) * Vector3.UP))
		data["swings"] = swings
		if fore != null and middle >= 0:
			var off_at := sk.global_transform * sk.get_bone_global_pose(middle).origin
			var in_gun := weapon.visual.global_transform.affine_inverse()
			var short := absf((in_gun * off_at).z - (in_gun * fore.global_position).z)
			data["fore"] = maxf(data["fore"], short)
			if OS.get_environment("HOLD_FORE") != "" and Engine.get_process_frames() % 30 == 0:
				var tgt: Vector3 = (arm._off_target as Node3D).global_position
				var wr := sk.global_transform * sk.get_bone_global_pose(bones[5]).origin
				print("      fore: middle %.3f target %.3f wrist->target %.3f  (gun z: middle %.3f target %.3f marker %.3f) ads %.2f" % [short,
						absf((in_gun * tgt).z - (in_gun * fore.global_position).z), wr.distance_to(tgt), (in_gun * off_at).z,
						(in_gun * tgt).z, (in_gun * fore.global_position).z, arm._ads], " slide %.3f pull %s clear_now %s carry %.2f hip %.2f" % [arm._off_slide, arm._reach_pull, arm._clear_now[1], arm._gun_carry, arm._hip_weight])
				var pts: Array = []
				for b: int in bones:
					pts.append(sk.global_transform * sk.get_bone_global_pose(b).origin)
				var to_actor := p.global_transform.affine_inverse()
				print("        R share %.2f L share %.2f  grip(actor) %s fore(actor) %s Lsh %s Rsh %s" % [
						(pts[0] as Vector3).distance_to(pts[2]) / ((pts[0] as Vector3).distance_to(pts[1]) + (pts[1] as Vector3).distance_to(pts[2])),
						(pts[3] as Vector3).distance_to(fore.global_position) / ((pts[3] as Vector3).distance_to(pts[4]) + (pts[4] as Vector3).distance_to(pts[5])),
						to_actor * (pts[2] as Vector3), to_actor * fore.global_position, to_actor * (pts[3] as Vector3), to_actor * (pts[0] as Vector3)])
		var d := _deepest(arm, sk)
		data["deep"] = maxf(data["deep"], d)
		data["side"] = maxf(data["side"], _deepest_posed(arm, sk))
		if d > 0.02:
			data["deep_frames"] += 1
	sk.skeleton_updated.connect(catch)
	for move: Array in MOVES:
		var name: String = move[0]
		if OS.get_environment("HOLD_MOVES") != "" and not name in OS.get_environment("HOLD_MOVES").split(","):
			continue
		var low: bool = move[2]
		var aim: bool = move[3]
		var hold := func() -> void:
			p.velocity = p.global_basis * ((move[1] as Vector3) * p.walk_speed)
			p.cmd.crouch = low
			p.crouched = low
			p.crouch = 1.0 if low else 0.0
			p.cmd.secondary = aim
			if weapon is Gun:
				(weapon as Gun)._aiming = aim
		data["on"] = false
		for i in 40:
			hold.call()
			await t.frames(1)
		data["last"] = []
		data["twitch"] = 0.0
		data["roll"] = 0.0
		data["leap"] = 0.0
		data["swings"] = []
		data["deep"] = -INF
		data["deep_frames"] = 0
		data["side"] = -INF
		data["fore"] = 0.0
		data["on"] = true
		data_on[0] = true
		for i in 60:
			hold.call()
			await t.frames(1)
		data["on"] = false
		print("    %s, %s: leaps %.2f (%s), swings %.2f rad a frame at most (%s), rolls %.2f (%s), %.3f deep, %d frames in, %.3f posed" % [id, name, data["leap"], data["leap_at"], data["twitch"],
				data["twitch_at"], data["roll"], data["roll_at"], data["deep"], data["deep_frames"], data["side"]])
		t.check(data["roll"] <= ROLL, "%s, %s: no arm bone rolls over between frames (%.2f rad at most, %s)" % [id, name,
				data["roll"], data["roll_at"]])
		if fore != null:
			print("    %s, %s: off hand %.3f m along the gun from its fore end at most" % [id, name, data["fore"]])
			t.check(data["fore"] <= FORE_SHORT, "%s, %s: the off hand holds the fore end (%.3f m off at most)" % [id, name,
					data["fore"]])
		t.check(data["leap"] <= LEAP and data["twitch"] <= TWITCH, "%s, %s: no arm bone jumps between frames (%.2f rad more than the frame before at most, %s; %.2f a frame at most, %s)" % [id, name,
				data["leap"], data["leap_at"], data["twitch"], data["twitch_at"]])
		t.check(data["deep"] <= DEPTH and data["deep_frames"] <= DEEP_FRAMES,
				"%s, %s: the arms stay out of the trunk (%.3f at the deepest, %d frames in)" % [id, name, data["deep"],
				data["deep_frames"]])
		t.check(data["side"] <= SIDE_DEPTH, "%s, %s: the upper arms stay out of the chest's side (%.3f at the deepest)" % [id, name,
				data["side"]])
	sk.skeleton_updated.disconnect(catch)
	p.velocity = Vector3.ZERO
	p.cmd.secondary = false
	raid.queue_free()
	await t.frames(2)


## How deep the arms reach into the trunk's outline as posed, down the
## upper arm from a little over halfway (`WeaponArm.POSED_UPPER_AT`): an
## elbow tucked into the side of the chest on the move.
static func _deepest_posed(arm: Node, sk: Skeleton3D) -> float:
	var chest: Transform3D = sk.get_bone_global_pose(arm._chest).affine_inverse()
	var worst := -INF
	for bones: Array in [[arm._upper, arm._forearm, arm._wrist], [arm._off_upper, arm._off_forearm, arm._off_wrist]]:
		if bones.has(-1):
			continue
		var at: Array[Vector3] = []
		for b: int in bones:
			at.append(sk.get_bone_global_pose(b).origin)
		var u: float = arm._unit()
		worst = maxf(worst, arm._depth(at[0].lerp(at[1], 0.55), (arm.upper_radius + arm._arm_extra.x) * u, chest))
	return worst / arm._unit()


## How deep the arms reach into the trunk's outline, as the arm measures it
## (`arm_clear_tests.gd`).
static func _deepest(arm: Node, sk: Skeleton3D) -> float:
	var chest: Transform3D = sk.get_bone_global_pose(arm._chest).affine_inverse()
	var worst := -INF
	for bones: Array in [[arm._upper, arm._forearm, arm._wrist], [arm._off_upper, arm._off_forearm, arm._off_wrist]]:
		if bones.has(-1):
			continue
		var at: Array[Vector3] = []
		for b: int in bones:
			at.append(sk.get_bone_global_pose(b).origin)
		var elbow_on := at[0].distance_to(at[1])
		var hand_on := at[1].distance_to(at[2])
		var pole: Vector3 = at[1] + (at[1] - Geometry3D.get_closest_point_to_segment_uncapped(at[1], at[0], at[2]))
		var d: float = arm._arm_depth(at[0], at[2], pole, elbow_on, hand_on, chest)
		if OS.get_environment("HOLD_SIDE") != "" and d / arm._unit() > float(OS.get_environment("HOLD_SIDE")) and Engine.get_process_frames() % int(OS.get_environment("HOLD_EVERY") if OS.get_environment("HOLD_EVERY") != "" else "20") == 0:
			var c := chest
			var u: float = arm._unit()
			var ds := []
			for tt: float in [0.75, 1.0]:
				ds.append(snappedf(arm._depth(at[0].lerp(at[1], tt), (arm.upper_radius + arm._arm_extra.x) * u, chest) / u, 0.001))
			for tt: float in [0.35, 0.7]:
				ds.append(snappedf(arm._depth(at[1].lerp(at[2], tt), (arm.fore_radius + arm._arm_extra.y) * u, chest) / u, 0.001))
			ds.append(snappedf(arm._depth(at[2], arm.hand_radius * u, chest) / u, 0.001))
			print("      parts ", ds)
			print("      side %s %.3f sh %s el %s wr %s skw %s eyelag %s head %s" % [sk.get_bone_name(bones[0]), d / arm._unit(), c * at[0], c * at[1], c * at[2], at[2], arm.actor.get_node("Skin")._steady_head - arm.actor.get_node("Skin")._head_local(), arm.actor.get_node("Skin")._head_local()])
		worst = maxf(worst, d)
	return worst / arm._unit()
