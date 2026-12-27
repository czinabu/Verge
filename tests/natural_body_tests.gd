extends RefCounted
## A body that fights moves as a person's does (Caleb: "the arm and elbow are
## twitchy and bending like they are dislocated", "making sure the whole body
## only does natural movement"): every melee weapon through a string on the
## move, a held heavy and a raised guard, read a tick at a time off the body as
## it is shown (`JointLimits`, bodies-and-animation.md "Joint limits"):
## - no elbow bent off its hinge, no wrist wrung, no upper arm turned in its
##   socket past what a shoulder does for more than a tick or two;
## - no arm that shakes while its weapon is only carried;
## - both hands stay on a weapon held in both.

const HELD := ["fists", "blade_scrap", "knife_gutter", "axe_splitter", "blade_arc", "hammer_breaker", "spear_lancer"]
## Degrees past its range: an elbow, a wrist and an upper arm in its socket.
const ELBOW := 10.0
const WRIST := 30.0
const SOCKET := 20.0
## Ticks a socket may be past `SOCKET`, over the three moves together.
const SOCKET_TICKS := 4
## A bone that turns this far (degrees) one tick and back the next shakes.
const SHAKE := 7.0
const SHAKES := 4
## How far (m) the off hand's grip may be from the handle's middle line.
const HANDLE := 0.03
const ARM := ["Shoulder", "UpperArm", "LowerArm", "Wrist"]


static func run(t: Node) -> void:
	print("A fighting body moves naturally")
	Look.enabled = true
	for item: String in HELD:
		await _weapon(t, item)
	Look.enabled = false


static func _weapon(t: Node, item: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [] if item == "fists" else [item])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await t.frames(10)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p.max_stamina = 100000.0
	p.stamina = p.max_stamina
	p._draw_weapon(Actor.FISTS if item == "fists" else 0)
	await t.frames(90)
	var clips: Node = p.get_node("Skin").clips
	var seen := Seen.new(p, clips)
	clips.skeleton.skeleton_updated.connect(seen.note)
	# A jog, then three taps on it; a held heavy; a guard held up.
	await _place(t, p, Vector2(0, 1), 50)
	seen.carried = true
	await _play(t, p, 60, [], -1, false)
	seen.carried = false
	await _play(t, p, 110, [0, 28, 56], -1, false)
	await _place(t, p, Vector2.ZERO, 0)
	await _play(t, p, 90, [], 0, false)
	await _place(t, p, Vector2.ZERO, 0)
	await _play(t, p, 50, [], -1, true)
	clips.skeleton.skeleton_updated.disconnect(seen.note)
	t.check(seen.elbow <= ELBOW, "%s: no elbow bends off its hinge (%.1f degrees past at most, %s)" % [item, seen.elbow, seen.elbow_at])
	t.check(seen.wrist <= WRIST, "%s: no wrist is wrung (%.1f degrees past at most, %s)" % [item, seen.wrist, seen.wrist_at])
	t.check(seen.sockets <= SOCKET_TICKS, "%s: no upper arm is turned past its socket (%d ticks, %.0f degrees at most, %s)"
			% [item, seen.sockets, seen.socket, seen.socket_at])
	t.check(seen.shakes <= SHAKES, "%s: carried on a jog, no arm shakes (%d times back and forth)" % [item, seen.shakes])
	if seen.held:
		t.check(seen.handle <= HANDLE, "%s: the off hand keeps to the handle (%.3f m off at most, %s)" % [item, seen.handle, seen.handle_at])
	raid.queue_free()
	await t.frames(2)


## Clear of the Test Range's dummies, which pull a swing's step.
static func _place(t: Node, p: Actor, move: Vector2, settle: int) -> void:
	p.cmd.move = Vector2.ZERO
	p.global_position = Vector3(12, p.global_position.y, 28)
	await t.frames(60)
	p.cmd.move = move
	await t.frames(settle)


static func _play(t: Node, p: Actor, ticks: int, taps: Array, heavy: int, guard: bool) -> void:
	for tick in ticks:
		p.stamina = p.max_stamina
		p.cmd.primary_pressed = tick in taps or tick == heavy
		p.cmd.primary = heavy >= 0 and tick >= heavy and tick < heavy + 40
		p.cmd.secondary = guard
		await t.frames(1)
	p.cmd.primary_pressed = false
	p.cmd.primary = false
	p.cmd.secondary = false


## What the body showed: the worst of each, and where.
class Seen:
	var elbow := 0.0
	var elbow_at := ""
	var wrist := 0.0
	var wrist_at := ""
	var socket := 0.0
	var socket_at := ""
	var sockets := 0
	var shakes := 0
	var held := false
	var handle := 0.0
	var handle_at := ""
	## Only carried: nothing asks the arms for a quick move.
	var carried := false
	var _actor: Actor
	var _clips: Node
	var _bones: Skeleton3D
	var _joints := {}
	var _was := {}
	var _turned := {}

	func _init(actor: Actor, clips: Node) -> void:
		_actor = actor
		_clips = clips
		_bones = clips.skeleton
		for child in _bones.get_children():
			if child is JointLimits:
				for limb: JointLimits.Limb in (child as JointLimits)._limbs:
					for joint: JointLimits.Joint in [limb.upper, limb.hinge, limb.end]:
						_joints[joint.name] = joint

	func note() -> void:
		var at := "%s %.1f" % [_clips.clip, _clips.frame]
		var chest := _bones.find_bone("Chest")
		var body := _bones.get_bone_global_pose(chest).basis.orthonormalized() \
				* _bones.get_bone_global_rest(chest).basis.orthonormalized().inverse()
		for side: String in ["L", "R"]:
			var bent := _past("LowerArm." + side)
			if bent > elbow:
				elbow = bent
				elbow_at = at
			var wrung := _past("Wrist." + side)
			if wrung > wrist:
				wrist = wrung
				wrist_at = at
			var over := _socket(body, side)
			sockets += int(over > SOCKET)
			if over > socket:
				socket = over
				socket_at = at
			for part: String in ARM:
				_shake("%s.%s" % [part, side])
		_grip(at)

	func _past(bone: String) -> float:
		var joint: JointLimits.Joint = _joints[bone]
		return rad_to_deg(JointLimits._excess(joint, JointLimits._read(joint, _bones.get_bone_pose_rotation(joint.bone))))

	## How far past a shoulder's range the upper arm is turned about its length,
	## told by the way the elbow folds: from a forearm that folds straight ahead
	## with the arm hanging, lifted the shortest way to where it points. (Worked
	## out here on its own, not as `JointLimits` does.)
	func _socket(body: Basis, side: String) -> float:
		var into := body.inverse()
		var shoulder := _bones.get_bone_global_pose(_bones.find_bone("UpperArm." + side)).origin
		var joint := _bones.get_bone_global_pose(_bones.find_bone("LowerArm." + side)).origin
		var hand := _bones.get_bone_global_pose(_bones.find_bone("Wrist." + side)).origin
		var upper := (into * (joint - shoulder)).normalized()
		var fore := (into * (hand - joint)).normalized()
		# (Near straight the fold says nothing, nor does it straight up.)
		if upper.dot(fore) > 0.95 or upper.y > 0.6:
			return 0.0
		var ahead := Quaternion(Vector3.DOWN, upper) * Vector3.BACK if upper.y > -0.9999 else Vector3.BACK
		var inward := rad_to_deg(ahead.signed_angle_to(fore - upper * upper.dot(fore), upper))
		if side == "L":
			inward = -inward
		return maxf(inward - 85.0 - 45.0 * maxf(upper.z, 0.0), -inward - 80.0 - 15.0 * (1.0 - absf(upper.y)))

	func _shake(bone: String) -> void:
		var now := _bones.get_bone_global_pose(_bones.find_bone(bone)).basis.get_rotation_quaternion()
		if not carried:
			_was.clear()
			_turned.clear()
			return
		if _was.has(bone):
			var by := now * (_was[bone] as Quaternion).inverse()
			by = by if by.w >= 0.0 else -by
			var turn := by.get_axis() * rad_to_deg(by.get_angle()) if by.w < 0.9999999 else Vector3.ZERO
			var last: Vector3 = _turned.get(bone, Vector3.ZERO)
			if minf(turn.length(), last.length()) > SHAKE and turn.dot(last) < -0.3 * turn.length() * last.length():
				shakes += 1
			_turned[bone] = turn
		_was[bone] = now

	func _grip(at: String) -> void:
		var blade := _actor.get_active_weapon() as MeleeWeapon
		var arm: Node = _clips.arm
		if blade == null or blade.visual == null or not blade.is_two_handed() or _clips.weight < 0.99 or arm._off_hold_point == null:
			return
		held = true
		var line := blade.visual.global_basis.y.normalized()
		var hand: Vector3 = _bones.global_transform * (_bones.get_bone_global_pose(arm._off_wrist) * (arm._off_hold_point as Vector3))
		var from := hand - blade.visual.global_position
		var off := (from - line * from.dot(line)).length()
		if off > handle:
			handle = off
			handle_at = at
