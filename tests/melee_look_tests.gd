extends RefCounted
## The melee feel pass (Caleb: the melee looked janky). Through a three-cut
## combo and a heavy, in armor: no arm locks out straight outside the cut
## itself (`WeaponArm._soft_reach`), the empty hand its clip swings neither
## folds into the shoulder nor locks out (`soft_most`), and the weapon hand
## never crosses right in front of the eyes (`_clear_of_face`). A body
## struck by a blade is knocked away from it and springs back
## (`WeaponArm.flinch`). The arms are measured inside `skeleton_updated`,
## where their reach holds.


static func run(t: Node) -> void:
	print("Melee look: bent arms, a free arm that swings, a clear face, a flinch")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["blade_scrap", "frame_trooper"])
	await t.frames(10)
	var p := raid.player
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	raid.zone_rules = false
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i] is MeleeWeapon:
			p._draw_weapon(i)
	var skin := p.get_node_or_null("Skin")
	var arm = skin.arm if skin != null else null
	t.check(arm != null and arm.has_method("flinch"), "the player's model has a weapon arm")
	if arm == null:
		Look.enabled = false
		raid.queue_free()
		return
	await t.frames(30)
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	var seen := {"main": 0.0, "off_most": 0.0, "off_least": 9.0, "face": 0, "frames": 0}
	var measure := func() -> void:
		var sk: Skeleton3D = arm.skeleton
		var main := _reach(sk, arm._upper, arm._forearm, arm._wrist)
		var off := _reach(sk, arm._off_upper, arm._off_forearm, arm._off_wrist)
		# Through the cut itself the arm drives out as far as the cut takes
		# it; everywhere else (ready, windup, follow-through) it stays bent.
		if arm._cutting < 0.05:
			seen["main"] = maxf(seen["main"], main)
		# (Hanging beside a blade only carried it is the stand's own arm.)
		if arm.clip_weight > 0.99:
			seen["off_most"] = maxf(seen["off_most"], off)
		seen["off_least"] = minf(seen["off_least"], off)
		seen["frames"] += 1
		# The weapon wrist in the eyes' frame: in the middle of the view,
		# just ahead and at eye height, is the forearm across the face.
		var wrist: Vector3 = sk.global_transform * sk.get_bone_global_pose(arm._wrist).origin
		var q := Basis(Vector3.RIGHT, p.cmd.pitch).inverse() \
				* (p.global_transform.affine_inverse() * wrist - Vector3(0.0, p.eye_height, 0.0))
		if q.y > -0.15 and q.y < 0.05 and q.x > -0.2 and q.x < 0.05 and q.z > -0.35 and q.z < -0.05:
			seen["face"] += 1
	arm.skeleton.skeleton_updated.connect(measure)
	var presses := {2: "tap", 38: "tap", 74: "tap", 120: "hold"}
	var held_until := -1
	for tick in 200:
		p.cmd.primary_pressed = false
		if presses.has(tick):
			p.cmd.primary_pressed = true
			p.cmd.primary = true
			held_until = tick + (2 if presses[tick] == "tap" else 24)
		if tick == held_until:
			p.cmd.primary = false
		p.stamina = p.max_stamina
		await t.frames(1)
	arm.skeleton.skeleton_updated.disconnect(measure)
	t.check(seen["frames"] > 100, "the arms were measured through the combo (%d frames)" % seen["frames"])
	t.check(seen["main"] <= arm.soft_most + 0.03,
			"out of the cut the weapon arm never locks out straight (at most %.2f of its length)" % seen["main"])
	t.check(seen["off_most"] <= arm.soft_most + 0.03 and seen["off_least"] >= 0.45,
			"the free arm swings without locking out straight or folding into the shoulder (%.2f to %.2f)"
			% [seen["off_least"], seen["off_most"]])
	t.check(seen["face"] == 0, "the weapon hand never crosses in front of the eyes (%d frames did)" % seen["face"])

	# A blow knocks the body away and it springs back.
	arm.flinch(Vector3.RIGHT, 2.0)
	await t.frames(6)
	var knocked: Vector3 = arm._flinch
	t.check(knocked.length() > 0.05 and knocked.y > 0.0, "a blow knocks the chest back (%.2f)" % knocked.length())
	await t.frames(60)
	t.check((arm._flinch as Vector3).length() < 0.01, "and it springs back to rest")
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


## How far out an arm is: shoulder to wrist over the arm's length (1 locked
## straight).
static func _reach(sk: Skeleton3D, upper: int, fore: int, wrist: int) -> float:
	if upper < 0 or fore < 0 or wrist < 0:
		return 0.0
	var s := sk.get_bone_global_pose(upper).origin
	var e := sk.get_bone_global_pose(fore).origin
	var w := sk.get_bone_global_pose(wrist).origin
	var length := s.distance_to(e) + e.distance_to(w)
	return s.distance_to(w) / length if length > 0.0001 else 0.0
