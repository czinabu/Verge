extends RefCounted
## The inspect key: whatever is in the hand (a gun, a blade, a toy vehicle)
## is brought in closer, turned so each side shows, and put back to the
## ready hold. It is a held flag on the command (`ActorCommand.inspect`), so
## everyone who sees the player sees it, and the one body is posed by
## `ActionPose` and `WeaponArm`, so first and third person match.

const Cues := preload("res://core/combat/reload_cues.gd")


static func run(t: Node) -> void:
	print("Inspecting what is in the hand")
	_check_command(t)
	_check_key(t)
	_check_looks(t)
	await _check_controller(t)
	await _check_pose(t)


## The flag travels with the held keys, both ways.
static func _check_command(t: Node) -> void:
	var cmd := ActorCommand.new()
	cmd.inspect = true
	var copy := ActorCommand.new()
	copy.apply_array(cmd.to_array())
	t.check(copy.inspect, "looking over the item in hand survives the command's network form")
	var packed: Array = NetSession.unpack_inputs(NetSession.pack_inputs([[1, cmd.to_array(), 0]]))[0][1]
	copy.apply_array(packed)
	t.check(copy.inspect and int(packed[ActorCommand.FLAGS_INDEX]) & ActorCommand.HELD_MASK & ActorCommand.FLAG_INSPECT != 0,
			"and it is a held key, so the server passes it on and others see it")
	t.check(ActorCommand.FLAG_INSPECT & ActorCommand.ONE_SHOT_MASK == 0
			and ActorCommand.FLAG_INSPECT & (ActorCommand.STATE_HOVERING | ActorCommand.STATE_SHELTERED) == 0,
			"its bit is its own (not a press, not a state bit the server sets)")
	cmd.clear_one_shots()
	t.check(cmd.inspect, "it is not cleared with the one-tick presses")


## I is free, bound to nothing else.
static func _check_key(t: Node) -> void:
	var setup: GDScript = preload("res://core/input_setup.gd")
	var keys: Dictionary = setup.KEY_ACTIONS
	t.check(keys.get("inspect", 0) == KEY_I, "the inspect key is I")
	var sharing: Array[String] = []
	for action: String in keys:
		if action != "inspect" and keys[action] == keys.get("inspect", 0):
			sharing.append(action)
	t.check(sharing.is_empty(), "no other action shares the inspect key (%s)" % ", ".join(sharing))


## Every kind of item has a look: one side to the eyes, then the other, no
## jump on the way, and a gun is back in one piece before it is rolled over.
static func _check_looks(t: Node) -> void:
	for kind: String in ActionPose.LOOKS:
		var length := ActionPose.look_seconds(kind)
		var jolt := 0.0
		var last: Array = ActionPose.look_at_time(kind, 0.0)
		for i in range(1, 401):
			var now: Array = ActionPose.look_at_time(kind, i * length / 400.0)
			jolt = maxf(jolt, ((now[0] as Vector3) - (last[0] as Vector3)).length())
			last = now
		t.check(length > 2.0 and length < 6.0 and jolt < 0.08,
				"%s: looked over in %.1f s, easing from pose to pose (largest step %.3f rad)" % [kind, length, jolt])
	for kind: String in ActionPose.CHECKS:
		var keys: Array = ActionPose.LOOKS[kind]
		var sides: Array = ActionPose.LOOK_SIDES[kind]
		# How squarely a gun's sides face the eyes (1 is flat on).
		var left := (Basis.from_euler(keys[sides[0]][1]) * Vector3.LEFT).dot(-(keys[sides[0]][2] as Vector3).normalized())
		var right := (Basis.from_euler(keys[sides[1]][1]) * Vector3.RIGHT).dot(-(keys[sides[1]][2] as Vector3).normalized())
		t.check(left > 0.75 and right > 0.6, "%s: its left side is turned to the eyes, then its right (%.2f, %.2f)" % [kind, left, right])
		t.check(float(ActionPose.CHECKS[kind][1]) <= float(keys[2][0]), "%s: the check is over before it is rolled to its other side" % kind)
	t.check(Cues.check_rack(1.0) == 0.0 and Cues.check_rack(0.85) > 0.3 and Cues.check_rack(0.85) < 1.0,
			"the action is eased back in a check, not far enough to throw the round")


static func _check_controller(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 51, ["rifle_carbine", "blade_scrap", "pistol_service"])
	await t.frames(5)
	var p := raid.player
	p._draw_weapon(p.weapon_for_key(1))  # players arrive unarmed
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await t.frames(2)
	controller.start_inspect()
	await t.frames(2)
	t.check(p.cmd.inspect and controller.inspect_left > 0.0, "the inspect key sends the look over with the held keys")
	await t.frames(int(ActionPose.look_seconds("long") * Engine.physics_ticks_per_second) + 4)
	t.check(not p.cmd.inspect, "a look over ends on its own once the turns are done")
	await _check_held(t, p, controller)
	controller.start_inspect()
	await t.frames(2)
	controller._pending_switch = 1
	await t.frames(2)
	t.check(not p.cmd.inspect, "switching weapon stops it")
	controller.start_inspect()
	await t.frames(2)
	controller.wrist_raised = true
	await t.frames(2)
	t.check(not p.cmd.inspect, "raising the watch stops it")
	controller.start_inspect()
	await t.frames(2)
	t.check(not p.cmd.inspect, "and it will not start with the watch up")
	controller.wrist_raised = false
	controller.phone_out = true
	controller.start_inspect()
	await t.frames(2)
	t.check(not p.cmd.inspect, "nor with the phone out")
	controller.phone_out = false
	p.active_weapon_index = -1
	controller.start_inspect()
	await t.frames(2)
	t.check(not p.cmd.inspect, "with nothing in hand there is nothing to look over")
	raid.state_for(p).stowed.append("bike_scrapper")
	controller.held_toy = "bike_scrapper"
	controller.start_inspect()
	await t.frames(2)
	t.check(p.cmd.inspect, "a toy vehicle in the hand can be looked over")
	controller.held_toy = ""
	raid.queue_free()
	await t.frames(2)


## The key held keeps the item up and gives the mouse to it, not the view.
static func _check_held(t: Node, p: Actor, controller: PlayerController) -> void:
	var pose := ActionPose.of(p)
	Input.action_press("inspect")
	await t.frames(int((controller.inspect_hold + 0.2) * Engine.physics_ticks_per_second))
	t.check(controller.inspect_turning and pose.inspect_held, "the inspect key held down hands the item to the mouse")
	controller.inspect_left = 0.05
	await t.frames(12)
	t.check(p.cmd.inspect, "and keeps it up for as long as it is held")
	var before: Vector3 = pose._look_now()[0]
	controller.turn_inspected(Vector2(5000.0, 0.0))
	var after: Vector3 = pose._look_now()[0]
	t.check(pose.inspect_turn_by.x == 1.0 and before.distance_to(after) > 0.5, "the mouse turns it to its other side, and no further")
	t.check(pose.inspect_check(p.get_active_weapon() as Gun) < 0.0, "nothing is taken out of a gun turned by hand")
	Input.action_release("inspect")
	await t.frames(3)
	t.check(not p.cmd.inspect and not pose.inspect_held, "letting go puts it back")
	Input.action_press("inspect")
	await t.frames(3)
	Input.action_release("inspect")
	await t.frames(int(0.5 * Engine.physics_ticks_per_second))
	t.check(p.cmd.inspect, "a tap shows it all round by itself")
	Input.action_press("inspect")
	await t.frames(3)
	Input.action_release("inspect")
	await t.frames(3)
	t.check(not p.cmd.inspect, "and another tap puts it back")


## The one body brings each item in and turns it, and puts it back.
static func _check_pose(t: Node) -> void:
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 52, ["rifle_carbine", "blade_scrap", "pistol_service"])
	# Bots held where they stand: one that wandered up and fired made the
	# player flinch, moving the ready hold being measured, whenever a change
	# to Ashfront's loot dice put one in range (PR 666).
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	await t.frames(10)
	var p := raid.player
	var skin := p.get_node_or_null("Skin")
	if skin == null or skin.arm == null:
		t.check(false, "the player has a posed body to check")
		Look.enabled = false
		raid.queue_free()
		return
	p.set_physics_process(false)
	var pose := ActionPose.of(p)
	for i in p.weapons.size():
		var weapon: Weapon = p.weapons[i]
		var kind := "sidearm" if weapon is Gun and weapon.is_sidearm else ("gun" if weapon is Gun else "blade")
		p.active_weapon_index = i
		p.cmd.inspect = false
		await _drawn_frames(t, 70)
		var eye := p.get_eye_position()
		var ahead := -p.global_basis.z
		var ready_at := weapon.visual.global_position
		var ready_state := _state(p, pose, skin)
		var ready_turn := weapon.visual.global_basis.orthonormalized()
		p.cmd.inspect = true
		await t.frames(20)
		pose.inspect_clock = 1.0
		await t.frames(1)
		var in_at := weapon.visual.global_position
		var in_turn := weapon.visual.global_basis.orthonormalized()
		var turned := rad_to_deg(Quaternion(ready_turn).angle_to(Quaternion(in_turn)))
		t.check(pose.inspecting() != "", "%s: looked over from the command alone, so anyone who gets it sees the same" % kind)
		var side := p.global_basis.x
		if weapon is Gun:
			# A gun is held up by its middle, however long it is.
			var box := weapon.visual.global_transform * ActionPose.model_box(weapon as Gun).get_center()
			t.check(absf((box - eye).dot(side)) < 0.12, "%s: its middle is in front of the eyes (%.2f m off)" % [kind, (box - eye).dot(side)])
		# A long gun's low ready may already be near the middle: then it
		# stays there.
		t.check(weapon is Gun or (in_at - eye).dot(side) < (ready_at - eye).dot(side) - 0.04 or absf((in_at - eye).dot(side)) < 0.06,
				"%s: brought in toward the middle of the body (%.2f m in)" % [kind, (ready_at - in_at).dot(side)])
		t.check((in_at - eye).dot(ahead) > 0.1, "%s: still in front of the eyes, where first person sees it" % kind)
		t.check(turned > 25.0, "%s: turned in the hand to show a side (%.0f degrees)" % [kind, turned])
		if weapon is Gun:
			await _check_magazine(t, kind, weapon as Gun, pose)
		# A body posed every few frames (someone further off) keeps the item
		# in the hand between poses, not back on the clip's hand.
		var shown_at := weapon.visual.global_position
		p.hand.position = Actor.HAND_REST
		skin._detail_every = 3
		skin._detail_wait = 0
		skin._process(1.0 / 60.0)
		t.check(weapon.visual.global_position.distance_to(shown_at) < 0.01,
				"%s: posed every few frames, it stays in the hand between poses" % kind)
		skin._detail_every = 1
		p.cmd.inspect = false
		await _drawn_frames(t, 60)
		var back := rad_to_deg(Quaternion(ready_turn).angle_to(Quaternion(weapon.visual.global_basis.orthonormalized())))
		var off := weapon.visual.global_position - ready_at
		t.check(off.length() < 0.05 and back < 6.0 and pose.inspect <= 0.0,
				"%s: back to the ready hold once done (%.2f m, %.0f degrees off)" % [kind, off.length(), back])
		if off.length() >= 0.05:
			# What the pose and the arm were doing either side, and whether
			# it is still on its way back, to tell a hold that moved from one
			# still settling.
			print("    ready: %s" % ready_state)
			print("    after: %s inspect %.2f; off in the body %s" % [_state(p, pose, skin), pose.inspect,
					p.global_basis.inverse() * off])
			for k in 6:
				await t.frames(30)
				print("    +%d ticks: off %.3f m; %s" % [(k + 1) * 30, weapon.visual.global_position.distance_to(ready_at),
						_state(p, pose, skin)])
	# A toy vehicle held up off the watch (`Actor.toy_in_hand`, which
	# everyone sees): brought in and turned the same way.
	p.active_weapon_index = -1
	p.cmd.inspect = false
	p.toy_in_hand = "bike_scrapper"
	await t.frames(70)
	var toy: Node3D = skin.toy_prop()
	t.check(toy != null, "toy: held up in the hand")
	if toy != null:
		var toy_ready := toy.global_position
		var toy_turn := toy.global_basis.orthonormalized()
		p.cmd.inspect = true
		await t.frames(20)
		pose.inspect_clock = 1.0
		await t.frames(1)
		var turned := rad_to_deg(Quaternion(toy_turn).angle_to(Quaternion(toy.global_basis.orthonormalized())))
		t.check(pose.inspecting() == "hand" and turned > 25.0 and toy.global_position.distance_to(toy_ready) > 0.05,
				"toy: brought in and turned to show a side (%.0f degrees)" % turned)
		p.cmd.inspect = false
		await t.frames(60)
		var back := rad_to_deg(Quaternion(toy_turn).angle_to(Quaternion(toy.global_basis.orthonormalized())))
		t.check(toy.global_position.distance_to(toy_ready) < 0.05 and back < 6.0, "toy: back to the hold once done")
	p.toy_in_hand = ""
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


static func _state(p: Actor, pose: ActionPose, skin: Node) -> String:
	var body := p.global_basis.inverse()
	var arm = skin.arm
	var fist := Vector3.INF
	if arm != null and arm._wrist >= 0:
		var sk: Skeleton3D = arm.skeleton
		fist = body * ((sk.global_transform * sk.get_bone_global_pose(arm._wrist).origin) - p.global_position)
	var target: Vector3 = body * ((arm._target as Node3D).global_position - p.global_position) if arm != null else Vector3.INF
	return "low %.2f carry %.2f sprint %.2f side %.2f sway %s lean %s hand %s fist %s target %s fine %s detail %d" % [
			pose.low, pose.carry, pose.sprint, pose.side, pose.sway, pose.lean_offset(), p.hand.position, fist, target,
			arm.fine if arm != null else false, skin._detail_every]


## The off hand draws the magazine to look at it, and seats it again.
static func _check_magazine(t: Node, kind: String, gun: Gun, pose: ActionPose) -> void:
	var magazine := gun.visual.find_child("Magazine", true, false) as Node3D
	if magazine == null:
		t.check(false, "%s: has a magazine to check" % kind)
		return
	var span: Array = ActionPose.CHECKS[pose.look_kind()]
	pose.inspect_clock = float(span[0]) - 0.1
	await _drawn_frames(t, 2)
	var seated := magazine.transform
	var rounds := [gun.ammo_in_mag, gun.reserve_ammo]
	if gun.is_sidearm:
		await _check_hand_up(t, kind, pose, float(span[0]) - 0.05)
	pose.inspect_clock = lerpf(span[0], span[1], 0.02)
	await _drawn_frames(t, 2)
	pose.inspect_clock = lerpf(span[0], span[1], 0.4)
	await _drawn_frames(t, 2)
	var out := magazine.position.distance_to(seated.origin)
	t.check(out > 0.05, "%s: the magazine is drawn out and held up (%.2f m)" % [kind, out])
	pose.inspect_clock = span[1]
	await _drawn_frames(t, 3)
	t.check(magazine.transform.is_equal_approx(seated) and magazine.visible and rounds == [gun.ammo_in_mag, gun.reserve_ammo],
			"%s: and seated again, with the same rounds in it" % kind)
	pose.inspect_clock = 1.0
	await _drawn_frames(t, 2)


## The off hand, hung free beside a sidearm, comes up to its magazine from
## below: it was flung past it and across the eyes for a frame or two.
## (It stays 12 cm under them; flung, it was 13 cm over.)
static func _check_hand_up(t: Node, kind: String, pose: ActionPose, from: float) -> void:
	var arm: Object = pose.actor.get_node("Skin").arm
	var seen := {"high": -INF, "times": 0}
	# Bones are the drawn pose's only while the skeleton is updated.
	var look := func() -> void:
		# Only on its way to the magazine, however few frames that is.
		if pose.inspect_clock > from + 0.5:
			return
		var at: Vector3 = arm.skeleton.global_transform * arm.skeleton.get_bone_global_pose(arm._off_wrist).origin
		seen["high"] = maxf(seen["high"], at.y - pose.actor.get_eye_position().y)
		seen["times"] += 1
	arm.skeleton.skeleton_updated.connect(look)
	pose.inspect_clock = from
	while pose.inspect_clock <= from + 0.5 and pose.inspecting() != "":
		await _drawn_frames(t, 1)
	arm.skeleton.skeleton_updated.disconnect(look)
	t.check(seen["times"] > 1 and seen["high"] < -0.05,
			"%s: the off hand comes up to the magazine, never across the eyes (highest %.2f m from them)" % [kind, seen["high"]])


## Waits `count` drawn frames, each of which poses the body. A busy machine
## can run several physics ticks a drawn frame, so physics ticks alone may
## leave the body posed only a few times and the gun still on its way.
static func _drawn_frames(t: Node, count: int) -> void:
	for i in count:
		await t.get_tree().process_frame
