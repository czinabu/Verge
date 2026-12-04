extends RefCounted
## The shoulder girdle: each collarbone goes with its arm, so the arms swing
## and reach from shoulders that move with them instead of pivoting off a
## frozen collar (Caleb: the limbs did not look joined through one
## skeleton). The pack's clips never move a collarbone (the shoulder joint
## stays within about 1 cm of its spot on the chest through every gait), and
## every reach the code adds on top (a gun carried, a holster draw, the
## watch, a handlebar) swung the arm from the clip's shoulder.
##
## Set against real shoulders (scapulohumeral rhythm: past the first ~30
## degrees about a third of a raise comes from the shoulder blade and
## collarbone; the shoulder comes forward as the arm swings ahead and back
## as it swings behind, as a runner's does): `follow` turns the collarbone
## up by `raise_share` of how far the hand is raised past `raise_from`, and
## forward or back by `forth_share` of how far ahead or behind the trunk it
## is, each capped, eased over `follow_time`. The hand still lands on the
## arm's target (the turn is made before the arm's reach is solved); only
## the shoulder and elbow move. Under the flight poses the collarbones go
## back to the clip's (`release`). The arm's direction is the upper arm's (the
## elbow's), or the hand's goal as far as a reach has the arm. A free arm (no reach on it) swinging with a
## gait also bends at the elbow as it swings ahead (`swing_bend`, real
## runners close the elbow on the forward swing and open it behind) and is
## held no further out from the trunk than `flare_most` (plus what worn
## armor needs, `Locomotion.arm_clear`): the sprint clip flared the elbows
## 35 to 45 degrees out.
##
## One body for both views: this runs on the skeleton every view sees.
## Owned by `WeaponArm` (its hooks call `follow` for each arm just before
## that arm's reach), so every body with arms, player or bot, gets it.

## Collarbone raise per radian of the arm's raise past `raise_from`.
var raise_share := 0.2
var raise_from := deg_to_rad(30.0)
var raise_most := deg_to_rad(16.0)
## Collarbone turn forward (or back) per radian the arm points ahead of
## (or behind) the trunk.
var forth_share := 0.45
var forth_most := deg_to_rad(14.0)
var back_most := deg_to_rad(9.0)
## Seconds the collarbone takes to follow (an ease, never a snap).
var follow_time := 0.06
## A free arm on the move: extra elbow bend per radian of forward swing
## about the gait's middle, and how far it may stand out from the trunk.
var swing_bend := 0.35
var flare_most := deg_to_rad(22.0)

## Off leaves every collarbone as the clips have it (to compare).
var enabled := true
var arm: Node
## Per arm (0 the weapon arm, 1 the off arm): the eased (raise, forth).
var _now: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _dt: Array[float] = [0.0, 0.0]
## Per arm: the forward swing averaged over a few strides, the middle the
## elbow bend is set about.
var _swing_mid: Array[float] = [0.0, 0.0]
## Per arm: the (raise, forth) the collarbone was last turned by.
var _applied: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
## Per arm: the [up, ahead, outward] `follow` last turned it about.
var _axes: Array = [[], []]
## How far the flight poses held the arms when last posed (`release`): a
## free arm's gait shaping is left out under them.
var _flying := 0.0


func _init(owner: Node) -> void:
	arm = owner


## Time since the last pose (`WeaponArm.step`).
func step(delta: float) -> void:
	_dt[0] += delta
	_dt[1] += delta


## Turns arm `which`'s collarbone after where its hand is going, and shapes a
## free arm's swing. Call it from a hook just before that arm's reach.
func follow(which: int) -> void:
	var skeleton: Skeleton3D = arm.skeleton
	var actor: Actor = arm.actor
	_applied[which] = Vector2.ZERO
	if not enabled or skeleton == null or actor == null or not is_instance_valid(actor):
		return
	var upper: int = arm._upper if which == 0 else arm._off_upper
	var fore: int = arm._forearm if which == 0 else arm._off_forearm
	var wrist: int = arm._wrist if which == 0 else arm._off_wrist
	var chest: int = arm._chest
	if upper < 0 or fore < 0 or wrist < 0 or chest < 0:
		return
	var collar := skeleton.get_bone_parent(upper)
	# Only a real collarbone: a body whose arms hang straight off the chest
	# (a walker, a shell) has nothing to turn.
	if collar < 0 or collar == chest or (arm._spine as Array).has(collar):
		return
	var dt := minf(_dt[which], 0.1)
	_dt[which] = 0.0
	var chest_pose := skeleton.get_bone_global_pose(chest)
	var up := chest_pose.basis.y.normalized()
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	var ahead: Vector3 = to_skeleton * -actor.global_basis.z
	ahead = (ahead - up * ahead.dot(up)).normalized()
	if ahead.length_squared() < 0.5:
		return
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var outward := ahead.cross(up)
	if (shoulder - chest_pose.origin).dot(outward) < 0.0:
		outward = -outward
	var ik: SkeletonModifier3D = arm.reach_ik if which == 0 else arm.off_ik
	var target: Node3D = arm._target if which == 0 else arm._off_target
	var reach := clampf(ik.influence, 0.0, 1.0) if ik != null and ik.active else 0.0
	var free := 1.0 - reach
	var gait := 0.0
	if free > 0.0:
		gait = _shape_free(which, skeleton, actor, upper, fore, wrist, up, ahead, outward, free, dt)
	# Where the upper arm points (a free arm's elbow), or, as far as a reach
	# takes the arm over, toward the hand's goal (a reaching arm is near
	# straight, and its elbow is not placed yet).
	var along := (skeleton.get_bone_global_pose(fore).origin - shoulder).normalized()
	if reach > 0.0 and target != null:
		var goal := skeleton.global_transform.affine_inverse() * target.global_position
		along = along.lerp((goal - shoulder).normalized(), reach)
	# A free arm swinging with a gait takes the shoulder forward and back
	# about where it swings on average, never holding it forward the while
	# (a runner's shoulders keep their place, the blades sliding with each
	# swing).
	var want := _want(along, up, ahead, _swing_mid[which] * gait) * _weight(which, actor, reach) * (1.0 - _flying)
	_now[which] = _now[which].lerp(want, 1.0 - exp(-dt / maxf(follow_time, 0.001))) if dt > 0.0 else _now[which]
	_applied[which] = _now[which]
	_axes[which] = [up, ahead, outward]
	_turn(skeleton, collar, _now[which], up, ahead, outward)


## Under a pose laid over the arms once their reach is done (flight: a
## glide's swept arms, the hang under the jets, a takeoff), the collarbones
## go back toward the clip's by `weight`: those poses are set whole for
## each rig, and the rig on the back sits right behind the shoulder
## blades (a shoulder raised or drawn back with a glide's arms went into
## the wing pack, `tests/flight_immersion_tests.gd`). Undone about the axes
## `follow` turned it by, so it comes back exactly.
func release(weight: float) -> void:
	_flying = clampf(weight, 0.0, 1.0)
	if weight <= 0.001:
		return
	var skeleton: Skeleton3D = arm.skeleton
	if skeleton == null:
		return
	for which in 2:
		var upper: int = arm._upper if which == 0 else arm._off_upper
		if upper < 0 or _applied[which].length() < 0.0005 or _axes[which].is_empty():
			continue
		var collar := skeleton.get_bone_parent(upper)
		if collar < 0:
			continue
		var axes: Array = _axes[which]
		var to: Vector2 = _applied[which] * (1.0 - _flying)
		_turn(skeleton, collar, -_applied[which], axes[0], axes[1], axes[2], true)
		_turn(skeleton, collar, to, axes[0], axes[1], axes[2])
		_applied[which] = to


## The collarbone's (raise, forth) for an arm reaching along `d`; `mid` is
## the swing (radians ahead) the forth is measured about.
func _want(d: Vector3, up: Vector3, ahead: Vector3, mid := 0.0) -> Vector2:
	if d.length() < 0.0001:
		return Vector2.ZERO
	d = d.normalized()
	# An arm swung back (extended) tips the shoulder blade forward rather
	# than shrugging it: only how far it is raised out to the side counts.
	var lift := d
	if d.dot(ahead) < 0.0:
		lift = d - ahead * d.dot(ahead)
		if lift.length() < 0.0001:
			lift = -up
		lift = lift.normalized()
	var raise := clampf((acos(clampf(lift.dot(-up), -1.0, 1.0)) - raise_from) * raise_share, 0.0, raise_most)
	var forth := clampf((asin(clampf(d.dot(ahead), -1.0, 1.0)) - mid) * forth_share, -back_most, forth_most)
	return Vector2(raise, forth)


## Turns the collarbone by (raise, forth) about its root; `undo` turns it
## back the other way round (forth then raise).
func _turn(skeleton: Skeleton3D, collar: int, by: Vector2, up: Vector3, ahead: Vector3, outward: Vector3, undo := false) -> void:
	if by.length() < 0.0005:
		return
	var forth := Basis(outward.cross(ahead).normalized(), by.y)
	var raise := Basis(outward.cross(up).normalized(), by.x)
	var turn := raise * forth if undo else forth * raise
	var pose := skeleton.get_bone_global_pose(collar)
	skeleton.set_bone_global_pose(collar, Transform3D(turn * pose.basis, pose.origin))


## How much of the follow an arm takes: none while the weapon arm is in the
## sights (the stock's place on the shoulder is tuned there, `WeaponArm`'s
## sight reach) or while a melee weapon's arms are kept clear of the trunk
## (`WeaponArm._keep_clear` turns the collar itself), none on a dead body,
## and none for an arm whose hand is on a gun (`reach`): a gun's hold
## places its shoulders itself (the hold's own collar turns, the carry's
## clearance off the head), so only a gun's free arm follows.
func _weight(which: int, actor: Actor, reach := 0.0) -> float:
	if actor.is_dead:
		return 0.0
	if actor.get_active_weapon() is Gun:
		return 1.0 - reach
	if arm.keep_clear and actor.get_active_weapon() is MeleeWeapon:
		return 0.0
	if which == 0:
		return 1.0 - clampf(arm._ads, 0.0, 1.0)
	return 1.0


## A free arm swinging with a gait: bends at the elbow as it swings ahead,
## and is brought in toward the trunk past `flare_most`. Weighted by how
## free the arm is and how fast the body moves on foot, and left alone in a
## melee stance (its keyed guards own the arms). Returns that weight.
func _shape_free(which: int, skeleton: Skeleton3D, actor: Actor, upper: int, fore: int, wrist: int,
		up: Vector3, ahead: Vector3, outward: Vector3, free: float, dt: float) -> float:
	var flat := Vector2(actor.velocity.x, actor.velocity.z).length()
	var moving := clampf(flat / maxf(actor.walk_speed, 0.1), 0.0, 1.0)
	if actor.is_dead or actor.vehicle != null or actor.airborne_time > 0.0 or actor.get_active_weapon() is MeleeWeapon:
		moving = 0.0
	var weight := free * moving * (1.0 - _flying)
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var elbow := skeleton.get_bone_global_pose(fore).origin
	var d := (elbow - shoulder).normalized()
	var swing := atan2(d.dot(ahead), -d.dot(up))
	_swing_mid[which] = lerpf(_swing_mid[which], swing, 1.0 - exp(-dt / 0.8)) if dt > 0.0 else _swing_mid[which]
	if weight <= 0.001:
		return weight
	# Brought in toward the trunk, about the shoulder, past the flare allowed.
	var skin := actor.get_node_or_null("Skin")
	var loco: Node = skin.get("locomotion") if skin != null else null
	var clear: float = loco.get("arm_clear") if loco != null and loco.get("arm_clear") != null else 0.0
	var length := elbow.distance_to(shoulder)
	var most := flare_most + (atan(clear / skeleton.global_basis.get_scale().y / maxf(length, 0.05)) if clear > 0.0 else 0.0)
	var out := asin(clampf(d.dot(outward), -1.0, 1.0))
	if out > most:
		var axis := d.cross(outward).normalized()
		if axis.length_squared() > 0.5:
			var pose := skeleton.get_bone_global_pose(upper)
			pose.basis = Basis(axis, -(out - most) * weight) * pose.basis
			skeleton.set_bone_global_pose(upper, pose)
			elbow = skeleton.get_bone_global_pose(fore).origin
			d = (elbow - shoulder).normalized()
	# The elbow closes as the arm swings ahead of its middle and opens
	# behind it.
	var bend := (swing - _swing_mid[which]) * swing_bend * weight
	if absf(bend) < 0.001:
		return weight
	var hand := skeleton.get_bone_global_pose(wrist).origin
	var hinge := d.cross((hand - elbow).normalized())
	if hinge.length_squared() < 0.0001:
		return weight
	var fpose := skeleton.get_bone_global_pose(fore)
	fpose.basis = Basis(hinge.normalized(), bend) * fpose.basis
	skeleton.set_bone_global_pose(fore, fpose)
	return weight
