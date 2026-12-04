class_name JointLimits
extends SkeletonModifier3D
## How far a person's joints may bend, twist and stretch, kept as the last
## step of every pose (`docs/systems/bodies-and-animation.md`, "Joint
## limits"). Caleb: build the skeleton to human rules, so it takes a lot of
## new animations but only ever bends the way a body bends.
##
## A body's pose is the clip it plays and then a long line of hooks over it
## (the run's settle and lean, the legs turned to travel, the crouch, the
## stance, the arm's reach for a grip, the off hand, the phone, a gesture).
## Each is right on its own, but together, or with a clip that was made
## for another rig, they can push a knee sideways, wring a wrist or pull a
## shin off its knee. This modifier runs after all of them (`ActorSkin`
## adds it last) and puts each limited bone back inside a human range.
##
## It does that in two steps, the second only a safety net:
## 1. Limbs (`HUMAN_LIMBS`: each arm and leg) keep their hand or foot where
##    the pose put it, and the elbow or knee is made a true hinge: the
##    upper bone turns about its own length (the hip or shoulder rotating)
##    until the joint bends in its own plane, toward its own side, and the
##    forearm or shin is laid in that plane. The knee or elbow stays where
##    it was (it moves only when it was bent backward, swung round the
##    line from hip to foot until it bends forward), so a planted foot, a
##    hand on a grip and the clip's own shape all stay; only how the leg
##    or arm is twisted changes, which is what made a knee look broken.
## 2. Every limited bone (`HUMAN`) is then clamped into its range, measured
##    from its rest (the rig's T-pose) relative to its parent, so it holds
##    however the body above it is turned: a cone that reaches further some
##    ways than others, a hinge folded one way in its own plane, and each
##    turned only so far about its own length (`HUMAN` says how). Every limited bone but the hips also keeps
##    its length: a bone moved off where its parent holds it (a foot pushed
##    off the end of the shin) is put back.
##
## Directions: "forward", "back", "up", "down", "left", "right" are the
## body's, as it stands at rest; "out" and "in" are away from and toward
## the middle for a bone named ".L" or ".R".
##
## The clamp is a safety net, not the animation: a pose that leans on it
## reads stiff. `tests/joint_limit_tests.gd` plays every clip a person uses
## and the states the hooks put a body in with `watch` on, and fails when a
## bone needed more than a little clamping (`HUMAN_SLACK`), so a new clip or
## hook that bends a body wrong is caught before anyone sees it.

## The limits for the human rig (`Human`, Quaternius' Universal Base
## Characters), in the order they are kept (parents first). Ranges are a
## fit adult's active range of motion, a little generous where the rig has
## fewer bones than a person (three for the whole back, none for the
## shoulder blade, so `Shoulder` stands in for it), all in degrees from
## the rig's T-pose.
##
## Most joints swing within a cone that reaches further some ways than
## others: `reach` gives how far the bone may swing toward each direction
## named ("forward", or two words such as "forward in" for between them),
## and between those it is eased round, so a hip that lifts the knee 140
## degrees ahead still crosses it only 30 degrees over the other leg.
## `twist` is how far it turns about its own length, each way, or [least,
## most] with `turns` naming the way it turns from and to when it turns
## the positive way (a forearm from palm down toward palm forward).
##
## A hinge (`"hinge": true`, the elbows and knees) folds only one way, in
## one plane: `flex` is how far it folds toward `toward` (the first number
## the most it bends the wrong way, as a negative), `side` how far it may
## lean out of that plane, toward `across`.
const HUMAN := {
	# The back, in three: together about 130 degrees forward (a hunch over
	# bent knees), 75 back, 75 to each side and 90 of turn.
	"Abdomen": {"reach": {"forward": 40.0, "back": 25.0, "left": 25.0, "right": 25.0}, "twist": 30.0},
	"Torso": {"reach": {"forward": 45.0, "back": 25.0, "left": 25.0, "right": 25.0}, "twist": 30.0},
	"Chest": {"reach": {"forward": 45.0, "back": 25.0, "left": 25.0, "right": 25.0}, "twist": 30.0},
	# The neck and head: together 90 degrees forward (chin to chest), 90
	# back, 55 to the side and 90 of turn each way.
	"Neck": {"reach": {"forward": 55.0, "back": 55.0, "left": 35.0, "right": 35.0}, "twist": 60.0},
	"Head": {"reach": {"forward": 35.0, "back": 35.0, "left": 20.0, "right": 20.0}, "twist": 30.0},
	# The collarbone and shoulder blade: shrugged up, dropped, rolled
	# forward and pinched back.
	"Shoulder.L": {"reach": {"forward": 35.0, "back": 30.0, "up": 40.0, "down": 20.0}, "twist": 25.0},
	"Shoulder.R": {"reach": {"forward": 35.0, "back": 30.0, "up": 40.0, "down": 20.0}, "twist": 25.0},
	# The upper arm from the T-pose: forward across the chest, back behind
	# the body (less when also lowered: a hand behind the back), up over
	# the head with the shoulder's help, down to the side.
	"UpperArm.L": {"reach": {"forward": 140.0, "forward up": 130.0, "up": 95.0, "back up": 70.0, "back": 70.0,
			"back down": 75.0, "down": 105.0, "forward down": 130.0}, "twist": 100.0},
	"UpperArm.R": {"reach": {"forward": 140.0, "forward up": 130.0, "up": 95.0, "back up": 70.0, "back": 70.0,
			"back down": 75.0, "down": 105.0, "forward down": 130.0}, "twist": 100.0},
	# The elbow: a hinge that folds the forearm forward from the T-pose and
	# no further back than straight. The forearm turns about its length
	# from the T-pose's palm down a little further over, or all the way
	# round to palm up (the palm turning forward first).
	"LowerArm.L": {"hinge": true, "toward": "forward", "flex": [-8.0, 150.0], "across": "up", "side": [-10.0, 10.0],
			"twist": [-25.0, 175.0], "turns": ["down", "forward"]},
	"LowerArm.R": {"hinge": true, "toward": "forward", "flex": [-8.0, 150.0], "across": "up", "side": [-10.0, 10.0],
			"twist": [-25.0, 175.0], "turns": ["down", "forward"]},
	# The wrist: palm down at rest, it bends toward the palm and back, a
	# little toward the thumb (forward) and more to the little finger; its
	# turn is the forearm's (`HUMAN_LIMBS` passes it there).
	"Wrist.L": {"reach": {"down": 80.0, "up": 75.0, "forward": 25.0, "back": 40.0}, "twist": 25.0},
	"Wrist.R": {"reach": {"down": 80.0, "up": 75.0, "forward": 25.0, "back": 40.0}, "twist": 25.0},
	# The hip: the thigh forward (to the chest in a deep crouch), across
	# the other leg more when lifted, out wide, back behind the body.
	"UpperLeg.L": {"reach": {"forward": 140.0, "forward out": 120.0, "out": 65.0, "back out": 40.0, "back": 35.0,
			"back in": 25.0, "in": 30.0, "forward in": 110.0}, "twist": 50.0},
	"UpperLeg.R": {"reach": {"forward": 140.0, "forward out": 120.0, "out": 65.0, "back out": 40.0, "back": 35.0,
			"back in": 25.0, "in": 30.0, "forward in": 110.0}, "twist": 50.0},
	# The knee: a hinge that folds the shin back, never forward past
	# straight, with a little turn while bent.
	"LowerLeg.L": {"hinge": true, "toward": "back", "flex": [-8.0, 155.0], "across": "out", "side": [-10.0, 10.0], "twist": 35.0},
	"LowerLeg.R": {"hinge": true, "toward": "back", "flex": [-8.0, 155.0], "across": "out", "side": [-10.0, 10.0], "twist": 35.0},
	# The ankle: toes down a long way, up as far as a deep squat on flat
	# feet takes, a little in and out, and the foot rolled (its turn).
	"Foot.L": {"reach": {"down": 75.0, "up": 50.0, "out": 30.0, "in": 30.0}, "twist": 35.0},
	"Foot.R": {"reach": {"down": 75.0, "up": 50.0, "out": 30.0, "in": 30.0}, "twist": 35.0},
	# The ball of the foot: the toes bend up a long way, down a little.
	"Toe.L": {"reach": {"up": 70.0, "down": 35.0, "out": 20.0, "in": 20.0}, "twist": 15.0},
	"Toe.R": {"reach": {"up": 70.0, "down": 35.0, "out": 20.0, "in": 20.0}, "twist": 15.0},
}
## Each limb: its upper bone, its hinge (the elbow or knee) and its end
## (the hand or foot), all in `HUMAN`.
## A fourth entry true passes the end's turn past its range down into the
## hinge bone, keeping the end as it faced: a hand turned palm up is the
## forearm turning, not the wrist wrung (the pack's clips turn the hand at
## the wrist, which has no such range).
const HUMAN_LIMBS := [
	["UpperArm.L", "LowerArm.L", "Wrist.L", true], ["UpperArm.R", "LowerArm.R", "Wrist.R", true],
	["UpperLeg.L", "LowerLeg.L", "Foot.L"], ["UpperLeg.R", "LowerLeg.R", "Foot.R"],
]
## Bones the body's own frame is read from at rest: up from the first to
## the second of `up`, forward from the first to the second of `forward`.
## The first of `up` is the body's root, which may move and turn freely.
const HUMAN_FRAME := {"up": ["Hips", "Head"], "forward": ["Foot.L", "ToeEnd.L"]}
## How far past its range (degrees) the tests let a bone be clamped.
const HUMAN_SLACK := 3.0
## Rigs a skin may name with "joint_limits" (`Look.SKINS`, "" for none); a
## skin that names none is limited by the first whose bones its skeleton
## has.
const RIGS := {"human": [HUMAN, HUMAN_LIMBS, HUMAN_FRAME]}


## One limited bone, worked out once a rig.
class Joint:
	var bone := 0
	var name := ""
	## Rest rotation and position, relative to the parent.
	var rest := Quaternion.IDENTITY
	var at := Vector3.ZERO
	## Unit directions across the bone (its rest frame): toward which it
	## flexes, and toward which it swings to the side; `axis` is what it
	## turns about to flex.
	var toward := Vector3.FORWARD
	var across := Vector3.RIGHT
	var axis := Vector3.RIGHT
	## A hinge's ranges in radians, (least, most).
	var flex := Vector2.ZERO
	var side := Vector2.ZERO
	## Any other joint's cone: the directions (radians round the bone,
	## from `toward` toward `across`, rising) and how far (radians) it may
	## swing each way.
	var reach_at := PackedFloat32Array()
	var reach := PackedFloat32Array()
	var twist := Vector2.ZERO
	## A turn smaller than this (radians) is inside every range.
	var least := 0.0
	## Whether its length is kept (every bone but the root of the body).
	var keeps_length := true
	## A hinge (an elbow, a knee) reads its flex as the angle in its own
	## plane and its side as how far out of that plane it is; any other
	## joint reads both as parts of one swing (`_read`).
	var hinge := false


## One limb: its three joints and the bone it hangs from.
class Limb:
	var upper: Joint
	var hinge: Joint
	var end: Joint
	var parent := -1
	var passes_twist := false


## How far (in the skeleton's units) a bone may sit off where its parent
## holds it before it is put back.
var stretch_slack := 0.002
## A limb whose hinge is off its plane by less than this (radians) is left.
var hinge_slack := deg_to_rad(4.0)
## How far off its plane (radians) a hinge is left when it is set right:
## the least turn of the hip or shoulder that does it, inside the hinge's
## side range.
var hinge_keep := deg_to_rad(6.0)
## A limb bent less than this (radians) has no plane worth keeping.
var hinge_from := deg_to_rad(12.0)
## Off, nothing is changed: with `watch` it only measures, for the tests
## and the before-and-after views.
var clamp := true
## On, each bone's worst excess (degrees past its range, or metres of
## stretch) since `reset_watch` is kept in `worst`, with `watch_tag`. Off
## in play: it costs a little.
var watch := false
var watch_tag := ""
## Bone name -> [worst excess, what ("swing", "twist" or "stretch"), tag].
var worst := {}
## How many limbs were turned into their hinge's plane, and how many of
## those had to swing a backward knee or elbow round, since `reset_watch`.
var limbs_fixed := 0
var limbs_flipped := 0

var _trunk: Array[Joint] = []
var _limbs: Array[Limb] = []
var _after: Array[Joint] = []
## Rig key -> [trunk, limbs, after], shared by every body of that rig.
static var _rigs := {}


## Works out the limits for `skeleton` from `rig` (a key of `RIGS`, or ""
## for the first that fits). False when no rig fits its bones.
func setup(skeleton: Skeleton3D, rig := "") -> bool:
	var chosen: Array = []
	if rig != "":
		chosen = RIGS.get(rig, [])
	else:
		for key: String in RIGS:
			if fits(skeleton, key):
				chosen = RIGS[key]
				break
	if chosen.is_empty() or not _fits(skeleton, chosen[0]):
		return false
	var key := _rig_key(skeleton)
	if not _rigs.has(key):
		_rigs[key] = _build(skeleton, chosen[0], chosen[1], chosen[2])
	var built: Array = _rigs[key]
	_trunk = built[0]
	_limbs = built[1]
	_after = built[2]
	return true


## Whether `skeleton` has every bone `rig` limits.
static func fits(skeleton: Skeleton3D, rig: String) -> bool:
	return RIGS.has(rig) and _fits(skeleton, RIGS[rig][0])


static func _fits(skeleton: Skeleton3D, limits: Dictionary) -> bool:
	for bone: String in limits:
		if skeleton.find_bone(bone) < 0:
			return false
	return true


static func _rig_key(skeleton: Skeleton3D) -> String:
	var key := ""
	for i in skeleton.get_bone_count():
		var rest := skeleton.get_bone_rest(i)
		key += "%s%s%s|" % [skeleton.get_bone_name(i), rest.origin.snapped(Vector3.ONE * 0.0001),
				rest.basis.get_rotation_quaternion()]
	return str(key.hash())


static func _build(skeleton: Skeleton3D, limits: Dictionary, limbs: Array, frame: Dictionary) -> Array:
	var up := _between(skeleton, frame["up"])
	var forward := _between(skeleton, frame["forward"])
	forward = (forward - up * up.dot(forward)).normalized()
	var left := up.cross(forward).normalized()
	var joints := {}
	for bone_name: String in limits:
		var limit: Dictionary = limits[bone_name]
		var joint := Joint.new()
		joint.bone = skeleton.find_bone(bone_name)
		joint.name = bone_name
		var rest := skeleton.get_bone_rest(joint.bone)
		joint.rest = rest.basis.get_rotation_quaternion()
		joint.at = rest.origin
		var to_bone := skeleton.get_bone_global_rest(joint.bone).basis.orthonormalized().inverse()
		var side := 1.0 if bone_name.ends_with(".L") else (-1.0 if bone_name.ends_with(".R") else 0.0)
		joint.hinge = bool(limit.get("hinge", false))
		var twist: Variant = limit.get("twist", 0.0)
		joint.twist = _radians(twist if twist is Array else [-float(twist), float(twist)])
		if limit.has("turns"):
			# A turn about the bone's +Y that takes the first way toward
			# the second is the positive one; the other way, the range is
			# read the other way round.
			var from := _flat(to_bone * _direction(str(limit["turns"][0]), up, forward, left, side))
			var to := _flat(to_bone * _direction(str(limit["turns"][1]), up, forward, left, side))
			if from.cross(to).y < 0.0:
				joint.twist = Vector2(-joint.twist.y, -joint.twist.x)
		var least := minf(-joint.twist.x, joint.twist.y)
		if joint.hinge:
			joint.toward = _flat(to_bone * _direction(str(limit["toward"]), up, forward, left, side))
			var across := _flat(to_bone * _direction(str(limit["across"]), up, forward, left, side))
			joint.across = _flat(across - joint.toward * joint.toward.dot(across))
			joint.flex = _radians(limit["flex"])
			joint.side = _radians(limit["side"])
			for r: Vector2 in [joint.flex, joint.side]:
				least = minf(least, minf(-r.x, r.y))
		else:
			var reach: Dictionary = limit["reach"]
			var ways: Array = []
			for way: String in reach:
				var at := Vector3.ZERO
				for word in way.split(" ", false):
					at += _direction(word, up, forward, left, side)
				ways.append([_flat(to_bone * at.normalized()), deg_to_rad(float(reach[way]))])
			joint.toward = ways[0][0]
			joint.across = Vector3.UP.cross(joint.toward).normalized()
			var around: Array = []
			for way: Array in ways:
				var at: Vector3 = way[0]
				around.append([atan2(at.dot(joint.across), at.dot(joint.toward)), way[1]])
				least = minf(least, float(way[1]))
			around.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			for way: Array in around:
				joint.reach_at.append(way[0])
				joint.reach.append(way[1])
		joint.axis = Vector3.UP.cross(joint.toward).normalized()
		joint.least = maxf(least, 0.0)
		joint.keeps_length = skeleton.get_bone_parent(joint.bone) >= 0 and bone_name != str(frame["up"][0])
		joints[bone_name] = joint
	var in_limbs := {}
	var built_limbs: Array[Limb] = []
	for names: Array in limbs:
		var limb := Limb.new()
		limb.upper = joints[names[0]]
		limb.hinge = joints[names[1]]
		limb.end = joints[names[2]]
		limb.parent = skeleton.get_bone_parent(limb.upper.bone)
		limb.passes_twist = names.size() > 3 and bool(names[3])
		built_limbs.append(limb)
		for n: String in names.slice(0, 3):
			in_limbs[n] = true
	var trunk: Array[Joint] = []
	var after: Array[Joint] = []
	for bone_name: String in joints:
		if in_limbs.has(bone_name):
			continue
		# A bone below a limb (the toes) is kept after the limbs.
		var below_limb := false
		var parent := skeleton.get_bone_parent((joints[bone_name] as Joint).bone)
		while parent >= 0:
			if in_limbs.has(skeleton.get_bone_name(parent)):
				below_limb = true
				break
			parent = skeleton.get_bone_parent(parent)
		if below_limb:
			after.append(joints[bone_name])
		else:
			trunk.append(joints[bone_name])
	return [trunk, built_limbs, after]


static func _between(skeleton: Skeleton3D, pair: Array) -> Vector3:
	var a := skeleton.get_bone_global_rest(skeleton.find_bone(str(pair[0]))).origin
	var b := skeleton.get_bone_global_rest(skeleton.find_bone(str(pair[1]))).origin
	return (b - a).normalized()


static func _direction(word: String, up: Vector3, forward: Vector3, left: Vector3, side: float) -> Vector3:
	match word:
		"forward": return forward
		"back": return -forward
		"up": return up
		"down": return -up
		"left": return left
		"right": return -left
		"out": return left * side
		"in": return -left * side
	push_error("JointLimits: no direction \"%s\"" % word)
	return forward


## Across the bone's length (its +Y), unit length.
static func _flat(v: Vector3) -> Vector3:
	v.y = 0.0
	return v.normalized() if v.length_squared() > 1e-8 else Vector3.RIGHT


static func _radians(pair: Array) -> Vector2:
	return Vector2(deg_to_rad(float(pair[0])), deg_to_rad(float(pair[1])))


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	keep(skeleton)


## Keeps the whole body in its limits: the trunk, then each limb (made a
## hinge, then clamped), then what hangs below the limbs.
func keep(skeleton: Skeleton3D) -> void:
	for joint in _trunk:
		_limit(skeleton, joint)
	for limb in _limbs:
		_hinge(skeleton, limb)
		if limb.passes_twist:
			_pass_twist(skeleton, limb)
		_limit(skeleton, limb.upper)
		_limit(skeleton, limb.hinge)
		_limit(skeleton, limb.end)
	for joint in _after:
		_limit(skeleton, joint)


## A bone's turn from its rest, split into flex, side (radians) and twist:
## Vector3(flex, side, twist). The twist is the turn about the bone's own
## length; the swing of the length is read two ways. A hinge reads flex as
## the angle it is folded in its plane (toward `toward`) and side as how
## far out of that plane it leans (toward `across`). Any other joint reads
## the swing as one turn, split toward `toward` and `across`, which has no
## seam anywhere it can reach.
static func _read(joint: Joint, rotation: Quaternion) -> Vector3:
	var turn := joint.rest.inverse() * rotation
	if turn.w < 0.0:
		turn = -turn
	var twist := Quaternion(0.0, turn.y, 0.0, turn.w).normalized()
	var length := (turn * twist.inverse()) * Vector3.UP
	var twist_angle := wrapf(2.0 * atan2(twist.y, twist.w), -PI, PI)
	if joint.hinge:
		var out := clampf(length.dot(joint.across), -1.0, 1.0)
		return Vector3(atan2(length.dot(joint.toward), length.y), asin(out), twist_angle)
	var angle := acos(clampf(length.y, -1.0, 1.0))
	var flat := Vector3(length.x, 0.0, length.z)
	var f := 0.0
	var s := 0.0
	if flat.length_squared() > 1e-12:
		flat = flat.normalized() * angle
		f = flat.dot(joint.toward)
		s = flat.dot(joint.across)
	return Vector3(f, s, twist_angle)


## The swing `_read` gave as flex and side, back as a turn of the length.
static func _swing_of(joint: Joint, f: float, s: float) -> Quaternion:
	var to := Vector3.UP
	if joint.hinge:
		to = joint.across * sin(s) + (Vector3.UP * cos(f) + joint.toward * sin(f)) * cos(s)
	else:
		var direction := joint.toward * f + joint.across * s
		var reach := direction.length()
		if reach < 1e-6:
			return Quaternion.IDENTITY
		to = Vector3.UP * cos(reach) + direction / reach * sin(reach)
	if to.dot(Vector3.UP) < -0.9999:
		return Quaternion(joint.axis, PI)
	return Quaternion(Vector3.UP, to.normalized())


## Makes a limb's elbow or knee a true hinge, keeping its hand or foot.
func _hinge(skeleton: Skeleton3D, limb: Limb) -> void:
	var hinge := limb.hinge
	var read := _read(hinge, skeleton.get_bone_pose_rotation(hinge.bone))
	var bend := acos(clampf(cos(read.x) * cos(read.y), -1.0, 1.0))
	if bend < hinge_from or (absf(read.y) <= hinge_slack and read.x >= hinge.flex.x):
		return
	var upper_pose := skeleton.get_bone_global_pose(limb.upper.bone)
	var hinge_pose := skeleton.get_bone_global_pose(hinge.bone)
	var end_pose := skeleton.get_bone_global_pose(limb.end.bone)
	var hip := upper_pose.origin
	var knee := hinge_pose.origin
	var foot := end_pose.origin
	var upper_basis := upper_pose.basis.orthonormalized()
	var hinge_rest := Basis(hinge.rest)
	if watch:
		limbs_fixed += 1
	# The upper bone turned about its length so the hinge's axis is square
	# to the lower bone, bending it toward its own side.
	var turned_upper := Basis.IDENTITY
	var found := _plane_turn(upper_basis, hinge_rest, hinge, hip, knee, foot, hinge_keep)
	var placed := Basis((knee - hip).normalized(), float(found[0])) * upper_basis if not found.is_empty() \
			else Basis.IDENTITY
	if not found.is_empty() and _upper_allows(skeleton, limb, placed):
		turned_upper = placed
	else:
		# Bent backward (or the turn that would set it right is past what
		# the hip or shoulder turns): swing the knee round the line from
		# the hip to the foot, the least way that bends it forward.
		var line := foot - hip
		if line.length_squared() < 1e-8:
			return
		line = line.normalized()
		var best: Array = []
		for step in range(1, 7):
			for sign_of: float in [1.0, -1.0]:
				var swing := Basis(line, sign_of * step * PI / 6.0)
				var moved_knee := hip + swing * (knee - hip)
				var moved_basis := swing * upper_basis
				var answer := _plane_turn(moved_basis, hinge_rest, hinge, hip, moved_knee, foot, hinge_keep)
				if answer.is_empty():
					continue
				var moved := Basis((moved_knee - hip).normalized(), float(answer[0])) * moved_basis
				if _upper_allows(skeleton, limb, moved):
					best = [moved, moved_knee]
					break
			if not best.is_empty():
				break
		if best.is_empty():
			return
		if watch:
			limbs_flipped += 1
		turned_upper = best[0]
		knee = best[1]
	if not clamp:
		return
	var parent_basis := skeleton.get_bone_global_pose(limb.parent).basis.orthonormalized() if limb.parent >= 0 \
			else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(limb.upper.bone, (parent_basis.inverse() * turned_upper).get_rotation_quaternion())
	# The lower bone in the hinge's plane, with the twist it had (that turn
	# is the forearm's, or the shin's), pointing at the hand or foot.
	var toward_end := (hinge_rest.inverse() * (turned_upper.inverse() * (foot - knee))).normalized()
	var twist := Quaternion(Vector3.UP, clampf(read.z, hinge.twist.x, hinge.twist.y))
	var lower := hinge.rest * Quaternion(Vector3.UP, toward_end) * twist
	skeleton.set_bone_pose_rotation(hinge.bone, lower)
	# The hand or foot keeps the way it faced.
	var lower_basis := turned_upper * Basis(lower)
	skeleton.set_bone_pose_rotation(limb.end.bone,
			(lower_basis.inverse() * end_pose.basis.orthonormalized()).get_rotation_quaternion())


## Moves the end's turn past its range into the hinge bone (the forearm
## turning about its length), so the hand faces the same way.
func _pass_twist(skeleton: Skeleton3D, limb: Limb) -> void:
	var end := limb.end
	var end_rotation := skeleton.get_bone_pose_rotation(end.bone)
	var twist := _read(end, end_rotation).z
	var over := twist - clampf(twist, end.twist.x, end.twist.y)
	if absf(over) < 0.001:
		return
	var hinge := limb.hinge
	var hinge_twist := _read(hinge, skeleton.get_bone_pose_rotation(hinge.bone)).z
	# No further than the forearm itself turns.
	over = clampf(hinge_twist + over, hinge.twist.x, hinge.twist.y) - hinge_twist
	if absf(over) < 0.001 or not clamp:
		return
	var turn := Quaternion(Vector3.UP, over)
	skeleton.set_bone_pose_rotation(hinge.bone, skeleton.get_bone_pose_rotation(hinge.bone) * turn)
	skeleton.set_bone_pose_rotation(end.bone, turn.inverse() * end_rotation)


## The least turn of the upper bone about its own length (radians) that
## brings the lower bone within `keep` (radians) of the hinge's plane,
## bending toward its own side: [turn], or [] when there is none.
static func _plane_turn(upper_basis: Basis, hinge_rest: Basis, hinge: Joint, hip: Vector3, knee: Vector3,
		foot: Vector3, keep: float) -> Array:
	var length := knee - hip
	var lower := foot - knee
	if length.length_squared() < 1e-10 or lower.length_squared() < 1e-10:
		return []
	length = length.normalized()
	lower = lower.normalized()
	var axis := upper_basis * (hinge_rest * hinge.axis)
	var along := axis.dot(length)
	var square := axis - length * along
	# The axis turned by t about the length, dotted with the lower bone:
	# c + a cos t + b sin t, the sine of how far off the plane it is,
	# brought to `keep` at most (on the side it was).
	var c := along * length.dot(lower)
	var a := square.dot(lower)
	var b := length.cross(square).dot(lower)
	var r := sqrt(a * a + b * b)
	if r < 1e-6:
		return []
	var off := clampf(c + a, -sin(keep), sin(keep))
	var phase := atan2(b, a)
	var spread := acos(clampf((off - c) / r, -1.0, 1.0))
	var best := []
	for turn: float in [phase + spread, phase - spread]:
		turn = wrapf(turn, -PI, PI)
		var turned := Basis(length, turn) * upper_basis
		var zero := turned * (hinge_rest * Vector3.UP)
		var flexes := turned * (hinge_rest * hinge.toward)
		var bent := atan2(lower.dot(flexes), lower.dot(zero))
		if bent < hinge.flex.x:
			continue
		if best.is_empty() or absf(turn) < absf(float(best[0])):
			best = [turn]
	return best


## Whether the upper bone, turned to `placed` (its basis in the skeleton's
## space), turns about its length no further than it may (its swing is
## the pose's, kept by the clamp after).
func _upper_allows(skeleton: Skeleton3D, limb: Limb, placed: Basis) -> bool:
	var parent_basis := skeleton.get_bone_global_pose(limb.parent).basis.orthonormalized() if limb.parent >= 0 \
			else Basis.IDENTITY
	var read := _read(limb.upper, (parent_basis.inverse() * placed).get_rotation_quaternion())
	return read.z >= limb.upper.twist.x and read.z <= limb.upper.twist.y


## How far (radians) a cone joint may swing toward `way` (radians round
## the bone), eased between the directions its limits name.
static func _reach(joint: Joint, way: float) -> float:
	var count := joint.reach_at.size()
	if count == 0:
		return PI
	for i in count:
		if way < joint.reach_at[i]:
			var before := joint.reach_at[i - 1] - (TAU if i == 0 else 0.0)
			var span := joint.reach_at[i] - before
			var t := (way - before) / span if span > 1e-6 else 0.0
			return lerpf(joint.reach[i - 1 if i > 0 else count - 1], joint.reach[i], t)
	var last := joint.reach_at[count - 1]
	var span := joint.reach_at[0] + TAU - last
	return lerpf(joint.reach[count - 1], joint.reach[0], (way - last) / span if span > 1e-6 else 0.0)


## Keeps one bone in its ranges and its length.
func _limit(skeleton: Skeleton3D, joint: Joint) -> void:
	var bone := joint.bone
	if joint.keeps_length:
		var off := skeleton.get_bone_pose_position(bone).distance_to(joint.at)
		if off > stretch_slack:
			if watch:
				_note(joint, off, "stretch")
			if clamp:
				skeleton.set_bone_pose_position(bone, joint.at)
	var pose := skeleton.get_bone_pose_rotation(bone)
	var turn := joint.rest.inverse() * pose
	# Inside every range at once: nothing to do (most bones, most frames).
	if 2.0 * acos(clampf(absf(turn.w), 0.0, 1.0)) <= joint.least:
		return
	var read := _read(joint, pose)
	var aim := Vector2(read.x, read.y)
	if joint.hinge:
		# Folded and leaning each kept in its own range.
		aim = Vector2(clampf(aim.x, joint.flex.x, joint.flex.y), clampf(aim.y, joint.side.x, joint.side.y))
	else:
		# Kept within its reach that way round.
		var swung_by := aim.length()
		if swung_by > joint.least:
			var most := _reach(joint, atan2(aim.y, aim.x))
			if swung_by > most:
				aim *= most / swung_by
	var swung := not aim.is_equal_approx(Vector2(read.x, read.y))
	var turned := read.z < joint.twist.x or read.z > joint.twist.y
	if not swung and not turned:
		return
	if watch:
		if swung:
			_note(joint, (Vector2(read.x, read.y) - aim).length(), "swing")
		if turned:
			_note(joint, maxf(joint.twist.x - read.z, read.z - joint.twist.y), "twist")
	if not clamp:
		return
	var twist := Quaternion(Vector3.UP, clampf(read.z, joint.twist.x, joint.twist.y))
	skeleton.set_bone_pose_rotation(bone, joint.rest * _swing_of(joint, aim.x, aim.y) * twist)


func _note(joint: Joint, excess: float, what: String) -> void:
	var shown := excess if what == "stretch" else rad_to_deg(excess)
	if not worst.has(joint.name) or float(worst[joint.name][0]) < shown:
		worst[joint.name] = [shown, what, watch_tag]


func reset_watch() -> void:
	worst.clear()
	limbs_fixed = 0
	limbs_flipped = 0


## The worst excess over every bone since `reset_watch`, of `what` (or
## any): [bone, degrees or metres, what, tag], or [] when none.
func worst_of(what := "") -> Array:
	var found: Array = []
	for bone: String in worst:
		var entry: Array = worst[bone]
		if what != "" and entry[1] != what:
			continue
		if found.is_empty() or float(entry[0]) > float(found[1]):
			found = [bone, entry[0], entry[1], entry[2]]
	return found


## Each limited bone's flex, side and twist now (degrees: x, y and z), as
## the limits read them: for tuning and checks.
func measure(skeleton: Skeleton3D) -> Dictionary:
	var out := {}
	for joint in _trunk:
		out[joint.name] = _read(joint, skeleton.get_bone_pose_rotation(joint.bone)) * (180.0 / PI)
	for limb in _limbs:
		for joint: Joint in [limb.upper, limb.hinge, limb.end]:
			out[joint.name] = _read(joint, skeleton.get_bone_pose_rotation(joint.bone)) * (180.0 / PI)
	for joint in _after:
		out[joint.name] = _read(joint, skeleton.get_bone_pose_rotation(joint.bone)) * (180.0 / PI)
	return out
