extends RefCounted
## Keeps the wrists of the hands on a gun inside what a wrist bends
## (`docs/systems/bodies-and-animation.md`, "Wrists on a gun"). The reach
## puts a hand on its grip and the grip says how the hand is turned, so
## when the body crouches, slides or blades, the forearm comes in at an
## angle no wrist follows. `JointLimits` can only report that: clamped, the
## hand would leave the gun. So, as a person does:
## 1. the elbow comes up or down, swung round the line from the shoulder to
##    the wrist (the hand stays put), the least swing that eases the wrist
##    without taking the arm into the trunk;
## 2. what is left, the hand turns a little on what it holds (`give`), its
##    fist staying on the same spot.
## Runs after both arms have reached and been swung clear of the trunk
## (`WeaponArm._swivel_clear`), only on bodies whose joint limits are kept.

const WeaponArm := preload("res://core/visual/weapon_arm.gd")

## Off leaves both arms as the reach has them (to compare).
var enabled := true
## How far inside its range (radians) a wrist is eased to.
var margin := deg_to_rad(4.0)
## The furthest an elbow is swung for its wrist (radians), how finely the
## swings are tried, and what a radian of swing costs against a radian of
## wrist past its range.
var swing_most := 0.9
var swing_step := 0.1
var swing_cost := 0.12
## What an elbow raised over where the reach has it costs, per share of the
## arm's length it comes up: a winged elbow reads stiff, and aiming down
## sights the gun arm's comes up into the view, so there it costs a lot.
var raise_cost := 0.3
var raise_cost_sights := 6.0
## A swing the other side of the present one is taken only when it is this
## much (radians) better, so an elbow between two ways does not dither.
var swing_switch := 0.12
## Every how many poses a better swing is looked for (one arm at a time: the
## swing is eased, so it need not be every pose), and the whole range tried
## (a multiple of it); between, only the swings next to the present one.
var look_every := 4
var wide_every := 8
## The quickest an elbow swings (radians a second), and how fast it gets
## there and stops (a second squared).
var swing_rate := 5.0
var swing_accel := 50.0
## The most a hand turns on what it holds (radians): the gun hand, whose
## finger is on the trigger, and the off hand.
var give_most: Array[float] = [0.35, 0.7]
## How far of that (radians) the gun hand may lean off the rake of the
## pistol grip; the rest it only turns round the grip, still lying along it.
## At a sprint, the gun carried at port and nothing to shoot, it holds the
## grip looser (up to `give_most`).
var lean_most := 0.17
## How much of what a wrist is still past its range the hand gives a second,
## and how fast (radians a second) it goes back once there is room.
var give_gain := 10.0
var give_back := 1.0

var _arm: WeaponArm
var _swing: Array[float] = [0.0, 0.0]
var _speed: Array[float] = [0.0, 0.0]
var _goal: Array[float] = [0.0, 0.0]
var _poses := 0
## How each hand is turned on its hold, in the gun's own frame.
var _give: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]


func _init(arm: WeaponArm) -> void:
	_arm = arm


## `turn` (a hand's, in the skeleton's space) with what the hand gives on
## `gun` put in.
func given(which: int, gun_turn: Basis, turn: Basis) -> Basis:
	var give := _give[which]
	if absf(give.w) > 0.999999:
		return turn
	return gun_turn * Basis(give) * gun_turn.inverse() * turn


## Eases both wrists for this pose. `limits` is the body's joint limits, or
## null when they are not kept.
func ease_wrists(limits: JointLimits, delta: float) -> void:
	_poses += 1
	for which in 2:
		_ease(which, limits, delta)


func _ease(which: int, limits: JointLimits, delta: float) -> void:
	var gun := _arm.actor.get_active_weapon() as Gun if _arm.actor != null else null
	var limb := _limb(limits, which) if enabled and gun != null and gun.visual != null and not _arm.actor.is_dead \
			and (which == 0 or _arm.off_hand_on_gun()) else null
	if limb == null:
		_goal[which] = 0.0
		_give[which] = _toward_none(_give[which], give_back * delta)
		_swing_on(which, delta)
		if absf(_swing[which]) > 0.0001:
			_turn_arm(which, _swing[which])
		return
	var sk := _arm.skeleton
	var parent := sk.get_bone_global_pose(limb.parent).basis.get_rotation_quaternion()
	var upper := sk.get_bone_global_pose(limb.upper.bone)
	var fore := sk.get_bone_global_pose(limb.hinge.bone)
	var hand := sk.get_bone_global_pose(limb.end.bone)
	var hinge_twist := JointLimits._read(limb.hinge, sk.get_bone_pose_rotation(limb.hinge.bone)).z
	var laid := [limits, limb, parent, upper, fore, hand, hinge_twist, which]
	if (_poses + which * look_every / 2) % look_every == 0:
		_find_goal(which, laid)
	_swing_on(which, delta)
	if absf(_swing[which]) > 0.0001:
		_turn_arm(which, _swing[which])
	_find_give(which, laid, gun, delta)


func _limb(limits: JointLimits, which: int) -> JointLimits.Limb:
	if limits == null:
		return null
	var wrist := _arm._wrist if which == 0 else _arm._off_wrist
	for limb in limits._limbs:
		if limb.end.bone == wrist:
			return limb
	return null


## The swing that costs least: every one in reach now and then, the ones
## next to the present goal between.
func _find_goal(which: int, laid: Array) -> void:
	var now := _goal[which]
	var here := _cost(laid, now)
	# At rest with room to spare, the usual case: nothing to look for.
	if now == 0.0 and here <= 0.0:
		return
	var best := now
	var least := here
	for near: float in [now - swing_step, now + swing_step]:
		if absf(near) > swing_most + 0.001:
			continue
		# (Straight through none, never a hair either side of it.)
		if absf(near) < swing_step * 0.5:
			near = 0.0
		# (It costs at least its swing.)
		if absf(near) * swing_cost >= least:
			continue
		var cost := _cost(laid, near)
		if cost < least - 0.0001:
			least = cost
			best = near
	if (_poses + which * look_every / 2) % wide_every == 0:
		var most := roundi(swing_most / swing_step)
		for k in range(-most, most + 1, 2):
			if absf(k * swing_step) * swing_cost >= least:
				continue
			var cost := _cost(laid, k * swing_step)
			if cost < least - swing_switch:
				least = cost
				best = k * swing_step
	_goal[which] = best


## What a swing costs: the wrist (and shoulder) past its range less the
## margin, the swing itself, and any way into the trunk.
func _cost(laid: Array, swing: float) -> float:
	var limits: JointLimits = laid[0]
	var limb: JointLimits.Limb = laid[1]
	var upper: Transform3D = laid[3]
	var fore: Transform3D = laid[4]
	var hand: Transform3D = laid[5]
	var line := hand.origin - upper.origin
	if line.length_squared() < 1e-8:
		return INF
	line = line.normalized()
	var way := limits._lay(limb, laid[2], upper.origin, fore.origin, hand.origin, upper.basis.get_rotation_quaternion(),
			hand.basis.get_rotation_quaternion(), line, swing, laid[6], limits.hinge_keep, 0.0)
	if way.is_empty():
		return PI + absf(swing)
	var wrist: Vector3 = way[6]
	var past := maxf(JointLimits.past_reach(limb.end, wrist) + margin, 0.0)
	var cost := past + absf(swing) * swing_cost + float(way[0]) - absf(swing) * limits.swivel_cost \
			- JointLimits._excess(limb.end, wrist)
	if swing == 0.0:
		return cost
	var elbow := upper.origin + (fore.origin - upper.origin).rotated(line, swing)
	var up := (_arm.skeleton.global_basis.inverse() * _arm.actor.global_basis.y).normalized()
	var raised := maxf((elbow - fore.origin).dot(up), 0.0) / maxf(fore.origin.distance_to(upper.origin), 0.0001)
	cost += raised * (lerpf(raise_cost, raise_cost_sights, _arm._ads) if int(laid[7]) == 0 else raise_cost)
	if not _arm._trunk.is_empty() and _arm._chest >= 0:
		var chest := _arm.skeleton.get_bone_global_pose(_arm._chest).affine_inverse()
		if _arm._posed_depth(upper.origin, elbow, hand.origin, chest) > 0.0:
			cost += PI
	return cost


## Moves the swing on toward its goal, speeding up and slowing down.
func _swing_on(which: int, delta: float) -> void:
	var dt := clampf(delta, 1.0 / 240.0, 0.05)
	var gap := _goal[which] - _swing[which]
	var wish := signf(gap) * minf(swing_rate, sqrt(swing_accel * absf(gap)))
	_speed[which] = move_toward(_speed[which], wish, swing_accel * dt)
	if absf(_speed[which] * dt) >= absf(gap):
		_swing[which] = _goal[which]
		_speed[which] = 0.0
	else:
		_swing[which] += _speed[which] * dt


## The elbow swung round the line from shoulder to wrist, the hand kept.
func _turn_arm(which: int, swing: float) -> void:
	var upper := _arm._upper if which == 0 else _arm._off_upper
	var wrist := _arm._wrist if which == 0 else _arm._off_wrist
	if upper < 0 or wrist < 0:
		return
	var sk := _arm.skeleton
	var arm := sk.get_bone_global_pose(upper)
	var hand := sk.get_bone_global_pose(wrist)
	var line := hand.origin - arm.origin
	if line.length_squared() < 1e-8:
		return
	sk.set_bone_global_pose(upper, Transform3D(Basis(line.normalized(), swing) * arm.basis, arm.origin))
	sk.set_bone_global_pose(wrist, hand)


## What the wrist is still past its range with the elbow as it now is, the
## hand turns on its hold, for the next pose (`given`).
func _find_give(which: int, laid: Array, gun: Gun, delta: float) -> void:
	var limits: JointLimits = laid[0]
	var limb: JointLimits.Limb = laid[1]
	var upper: Transform3D = laid[3]
	var fore: Transform3D = laid[4]
	var hand: Transform3D = laid[5]
	var turn := hand.basis.get_rotation_quaternion()
	var way := limits._lay(limb, laid[2], upper.origin, fore.origin, hand.origin, upper.basis.get_rotation_quaternion(),
			turn, (hand.origin - upper.origin).normalized(), _swing[which], laid[6], limits.hinge_keep, 0.0, false)
	var past := 0.0
	var read := Vector3.ZERO
	if not way.is_empty():
		read = way[6]
		past = JointLimits.past_reach(limb.end, read) + margin
	if past <= 0.0:
		# Back no further than the room there is.
		_give[which] = _toward_none(_give[which], minf(give_back * delta, -past * minf(give_gain * delta, 1.0)))
		return
	var bent := Vector2(read.x, read.y)
	bent *= maxf(bent.length() - past * minf(give_gain * delta, 1.0), 0.0) / bent.length()
	var eased := limb.end.rest * JointLimits._swing_of(limb.end, bent.x, bent.y) * Quaternion(Vector3.UP, read.z)
	# How far that turns the hand, in the skeleton's space, then the gun's.
	var above := turn * (way[3] as Quaternion).inverse()
	var by := above * eased * turn.inverse()
	var to_gun := (_arm.skeleton.global_basis.orthonormalized().inverse() * gun.visual.global_basis.orthonormalized()) \
			.get_rotation_quaternion()
	var give := (to_gun.inverse() * by * to_gun * _give[which]).normalized()
	if give.w < 0.0:
		give = -give
	var hold: Variant = ActionPose.hold_local(gun) if which == 0 else null
	if hold != null:
		give = _lean_kept(give, (hold as Transform3D).basis.y.normalized(),
				lerpf(lean_most, give_most[which], _arm._pose().sprint))
	var angle := give.get_angle()
	if angle > give_most[which]:
		give = Quaternion.IDENTITY.slerp(give, give_most[which] / angle)
	_give[which] = give


## `turn` with what it leans `along` (a unit direction) kept to `most`.
static func _lean_kept(turn: Quaternion, along: Vector3, most: float) -> Quaternion:
	var leans := Quaternion(along, turn * along)
	var lean := leans.get_angle()
	if lean <= most:
		return turn
	var give := (Quaternion.IDENTITY.slerp(leans, most / lean) * leans.inverse() * turn).normalized()
	return -give if give.w < 0.0 else give


static func _toward_none(turn: Quaternion, by: float) -> Quaternion:
	var angle := turn.get_angle()
	if angle > PI:
		angle = TAU - angle
	return Quaternion.IDENTITY if angle <= maxf(by, 0.0001) else turn.slerp(Quaternion.IDENTITY, by / angle)
