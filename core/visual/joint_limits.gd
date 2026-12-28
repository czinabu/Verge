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
## Arms free of a gun (`free_arms`) and legs are laid by a search instead
## (`_seek_bend`): the elbow or knee goes where the whole limb is one a person
## could hold, the least way from the pose and from the last frame, and eased.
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
	# The collarbone and shoulder blade: shrugged up, dropped, pinched back
	# and rolled forward round the ribs (the T-pose holds them pinched back,
	# so forward reaches the furthest, as reaching across to a gun's
	# fore grip takes).
	"Shoulder.L": {"reach": {"forward": 60.0, "back": 30.0, "up": 45.0, "down": 20.0}, "twist": 25.0},
	"Shoulder.R": {"reach": {"forward": 60.0, "back": 30.0, "up": 45.0, "down": 20.0}, "twist": 25.0},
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
	"LowerLeg.L": {"hinge": true, "toward": "back", "flex": [-8.0, 155.0], "across": "out", "side": [-10.0, 10.0], "twist": 45.0},
	"LowerLeg.R": {"hinge": true, "toward": "back", "flex": [-8.0, 155.0], "across": "out", "side": [-10.0, 10.0], "twist": 45.0},
	# The ankle: toes down a long way, up as far as a deep squat on flat
	# feet takes, a little in and out, and the foot rolled (its turn).
	"Foot.L": {"reach": {"down": 75.0, "up": 50.0, "out": 30.0, "in": 30.0}, "twist": 35.0},
	"Foot.R": {"reach": {"down": 75.0, "up": 50.0, "out": 30.0, "in": 30.0}, "twist": 35.0},
	# The ball of the foot: the toes bend up a long way, down a little.
	"Toe.L": {"reach": {"up": 70.0, "down": 35.0, "out": 20.0, "in": 20.0}, "twist": 15.0},
	"Toe.R": {"reach": {"up": 70.0, "down": 35.0, "out": 20.0, "in": 20.0}, "twist": 15.0},
}
## Each limb: its upper bone, its hinge (the elbow or knee) and its end
## (the hand or foot), all in `HUMAN`. `passes_twist` passes the end's turn
## past its range down into the hinge bone, the end facing as it did: a
## hand turned palm up is the forearm turning, not the wrist wrung (the
## pack's clips turn the hand at the wrist, which has no such range).
## `holds` marks an end that grips things (a gun, a blade, a handlebar):
## once its limb is laid as well as it can be, an arm still past its range
## is left as it is (and reported, with `watch`), since clamping it would
## take the hand off what it holds or turn that off its aim. A leg is
## clamped back into its range.
const HUMAN_LIMBS := [
	{"bones": ["UpperArm.L", "LowerArm.L", "Wrist.L"], "passes_twist": true, "holds": true},
	{"bones": ["UpperArm.R", "LowerArm.R", "Wrist.R"], "passes_twist": true, "holds": true},
	{"bones": ["UpperLeg.L", "LowerLeg.L", "Foot.L"]},
	{"bones": ["UpperLeg.R", "LowerLeg.R", "Foot.R"]},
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
	var rest := Quaternion.IDENTITY:
		set(value):
			rest = value
			to_rest = value.inverse()
	var to_rest := Quaternion.IDENTITY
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
	## 1 when a turn about the bone's length goes round from `toward` toward
	## `across`, -1 the other way.
	var round_sign := 1.0
	var twist := Vector2.ZERO
	## The rest's turn applied to the bone's own axes (in its parent's
	## space): its flex axis, its length and its flex direction.
	var rest_axis := Vector3.RIGHT
	var rest_up := Vector3.UP
	var rest_toward := Vector3.FORWARD
	## A turn smaller than this (radians) is inside every range; the cosine
	## of half of it, to compare with a turn's quaternion.
	var least := 0.0
	var cos_least := 1.0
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
	var holds := false
	## Whether it hangs from the trunk's limited bones (an arm from the
	## shoulder), so keeping the trunk moves its root.
	var under_trunk := false
	## An arm's own shape at rest (`_solve_arm`): the elbow's bend and length
	## as the upper arm has them, and the body's left, up and forward as the
	## bone the collar hangs from has them.
	var bends := Basis.IDENTITY
	var body := Basis.IDENTITY
	## Which way the upper bone's own frame has the hinge fold.
	var folds := Vector3.FORWARD
	## 1 for the left arm, -1 for the right.
	var out := 1.0
	## The bones from below the body's root down to `parent`, to work out
	## where the limb hangs from without asking the skeleton (which would
	## pose every bone again after each change).
	var chain: Array[int] = []


## Where an arm's elbow was last meant to be (`_solve_arm`): which way it is
## out from the line from shoulder to hand (in the body's frame), how fast it
## goes round that line (radians a second), and how much of a leap round it is
## still held back.
class Elbow:
	var meant := Vector3.ZERO
	var speed := 0.0
	var left := 0.0
	## The forearm's roll as shown (radians), its speed and what is held back.
	var over := 0.0
	var over_speed := 0.0
	var over_left := 0.0


## How one long bone was last turned about its length (`_steady_roll`): as
## shown, how fast (radians a second), and how much is still held back.
class Roll:
	var shown := Quaternion.IDENTITY
	var speed := 0.0
	var left := 0.0


## How a hand was last turned (`_steady_hand`): as shown, how fast (its turn
## vector a second), and the turn still held back.
class HandTurn:
	var shown := Quaternion.IDENTITY
	var speed := Vector3.ZERO
	var left := Quaternion.IDENTITY


## How far (in the skeleton's units) a bone may sit off where its parent
## holds it before it is put back.
var stretch_slack := 0.002
## A limb whose hinge is off its plane by less than this (radians) is left:
## the hinge's own side range, so a limb inside its ranges costs nothing
## (the solve is most of what the limits cost).
var hinge_slack := deg_to_rad(10.0)
## How far off its plane (radians) a hinge is left when it is set right:
## the least turn of the hip or shoulder that does it, well inside the
## hinge's side range (a looser keep lets a swinging arm turn over between
## frames, `hold_steady`).
var hinge_keep := deg_to_rad(6.0)
## Swings of an elbow or knee round its limb's line (radians) tried, in
## turn, when it cannot bend its own way where the pose put it.
const SWIVELS: Array[float] = [0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.57, -1.57, 2.1, -2.1, 2.6, -2.6, PI]
## What a radian of swing round costs against a radian of the hip or
## shoulder, hand or foot out of range, choosing among those swings.
var swivel_cost := 0.15
## A limb bent less than this (radians) has no plane worth keeping.
var hinge_from := deg_to_rad(12.0)
## Whether the limits are kept (near bodies only); the helper bones are
## placed at every distance (`apply_helper_bones`).
var limit_enabled := true
## Off, nothing is changed: with `watch` it only measures, for the tests
## and the before-and-after views.
var clamp := true
## On, each bone's worst excess (degrees past its range, or metres of
## stretch) since `reset_watch` is kept in `worst`, with `watch_tag`. Off
## in play: it costs a little.
var watch := false
var watch_tag := ""
## Bone name -> [worst excess, what ("swing", "twist" or "stretch"), tag,
## the bone's flex, side and twist then (degrees)].
var worst := {}
## How many limbs were laid again, and how many of those had to swing a
## backward knee or elbow round, since `reset_watch`.
var limbs_fixed := 0
var limbs_flipped := 0
## With `watch`: microseconds spent keeping poses, and how many were kept.
var spent_usec := 0
var kept := 0

var _trunk: Array[Joint] = []
var _limbs: Array[Limb] = []
var _after: Array[Joint] = []
var _helpers: Array[Helper] = []
var _root := -1
## The root's pose this keep, read once before anything changes.
var _root_pose := Transform3D.IDENTITY
var _root_turn := Quaternion.IDENTITY
## The snaps taken out of a limb's turn about its length (`_steady_turn`):
## a change of its speed in one frame past `turn_leap` (radians a second)
## is a snap; `turn_carry` is the most speed carried on over one, and
## `turn_settle` how long what was left out takes to come back (seconds).
var turn_leap := 26.0
var turn_carry := 12.0
var turn_settle := 0.05
## The fastest (radians a second) what was left out is given back. It is
## measured apart from the pose's own turn: taken together, giving back a
## big leap was itself a leap, so it was put off again every frame and the
## limb went on spinning about its length for as long as the pose held.
var turn_give := 18.0
## The same for a hand's whole turn (`_steady_hand`), which a fast blow
## turns harder than any arm, and which hands may be eased, set by the skin
## (by limb: left, right, and the legs' unused).
var hand_leap := 42.0
var hand_carry := 14.0
var hand_settle := 0.05
var hand_give := 22.0
var eased_hands: Array[bool] = [false, false, false, false]
## Called after a pose that eased a hand, to put what it holds back in it.
var on_hand_eased := Callable()
var hand_eased := false
var _hands: Array[HandTurn] = []
var _elbows: Array[Elbow] = []
var _wrists: Array[HandTurn] = []
## How an arm is laid (`_solve_arm`). How far (radians) the upper arm turns
## about its length from a forearm that folds straight ahead: inward (a hand
## to the belly), more with the arm raised ahead, and outward (a hand up beside
## the head), more with it raised to the side.
var arm_in := deg_to_rad(80.0)
var arm_in_ahead := deg_to_rad(45.0)
var arm_out := deg_to_rad(75.0)
var arm_out_raised := deg_to_rad(20.0)
## Against a radian of the shoulder past its range: a radian of the wrist past
## its own, a radian the elbow goes round from where the pose had it, and the
## elbow or forearm right in the middle of the trunk.
var arm_wrist_cost := 0.7
var arm_swing_cost := 0.12
## (A centimetre in the trunk against a radian past a joint's range.)
var arm_trunk_cost := 20.0
## How deep (skeleton units) an arm may press in before that costs, and it costs
## less then: two hands on one handle bring the arms against the chest, and arms
## that only hang brush the ribs as they swing.
var trunk_slack := 0.0
var arm_stay_cost := 0.12
## An elbow further round than this (radians) from where it was is on the other
## side of poses no arm can take: it goes there only for that much better a one,
## or it swings through them all and, a moment later, back.
var arm_far := 1.6
var arm_far_cost := 1.0
## An elbow no better than this (radians) where it was is looked for all round.
var arm_look := 0.25
var leg_ankle_cost := 0.7
## How much of the way a knee goes is where its thigh faces (a share of the
## thigh's length): all there is to go by with the leg near straight.
var knee_faces := 0.06
## A pose this good (radians) is left as it is.
var arm_good := 0.03
## An elbow going round faster than it was by more than this (metres a second)
## leapt; what that leaves out comes back over `elbow_settle` seconds.
var elbow_leap := 1.8
var elbow_least := 0.12
var elbow_give := 13.0
var elbow_settle := 0.07
## Which hands (left, right) are turned back into a wrist's range for good and
## not only reported: any but one on a gun or on a weapon in both hands.
var wrists_give: Array[bool] = [true, true, false, false]
## How far past its range (radians) each may stay: a fist round a handle lets
## the handle lean in it, which bends the wrist less than it looks.
var wrist_past: Array[float] = [0.0, 0.0, 0.0, 0.0]
## With a weapon for both hands: answers which way its handle runs in the
## skeleton's space (ZERO with none), and where the off fist's middle is in
## its hand's frame. Each fist closes on the handle whatever way round suits
## its arm (`_round_haft`); the off one only while it is on it (`haft_both`).
var haft_way := Callable()
var haft_both := false
var haft_fist := Vector3.ZERO
## A place on that handle as it was held before the limits (`haft_way` sets it).
var haft_at := Vector3.ZERO
var haft_most := deg_to_rad(110.0)
var haft_cost := 0.05
## And what leaving the way it was turned a frame ago costs, a radian.
var haft_stay := 0.15
## Which way the handle runs through the weapon hand's fist (its frame), and how
## far that may lean from the way it runs (a cosine).
var haft_axis := Vector3.UP
var haft_lean := 0.8
## How far past its range the wrist may stay to keep to that (radians).
var haft_wrung := 0.4
var _haft := Vector3.ZERO
var haft_settle := 0.04
## The most of the arm's length the off hand reaches along a handle.
var haft_reach := 0.985
## The off hand's and the weapon hand's: where on the handle each fist's middle
## goes and where that is in its hand's frame, and how far round the handle it
## is turned (radians) and how fast.
var _fists_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _haft_fists := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _haft_rolls := PackedFloat64Array([0.0, 0.0])
var _haft_speeds := PackedFloat64Array([0.0, 0.0])
## How much a forearm at one end of its range stays there (a share of the way
## to the other).
var roll_stays := 0.3
var roll_leap := 13.0
var wrist_leap := 16.0
## The furthest past its range (radians) a wrist may lag while it comes round.
var wrist_wrung := 0.42
## Whether the arms go where a person's would (`_solve_arm`): with a blade or
## nothing in the hands. A gun's stay as its hold placed them, clear of the
## armor and the gun, and are only set right (`_solve_limb`).
var free_arms := false
## Answers how deep an arm (shoulder, elbow, wrist in the skeleton's space, and
## the way into the chest's) is in the trunk and what is worn on it, 0 or less clear of it.
var trunk_depth := Callable()
## The same for a flight rig on the back while one is near (`rig_near`), or an
## elbow laid another way goes back into the pack the flight's pose was kept
## clear of. On its way there it goes round it too (`_past_rig`).
var rig_depth := Callable()
var rig_near := false
## Which hands are empty and swing loose, set by the skin; how a forearm like
## that is rolled, and how much of a clip's own turn of it is kept (radians).
var loose: Array[bool] = [false, false, false, false]
var loose_at := deg_to_rad(15.0)
var loose_by := deg_to_rad(40.0)
## Seconds since the last pose, set by the skin; below 0 nothing is steadied.
var step := -1.0
var _rolls: Array[Roll] = []
## How far each limb's forearm was last turned for its hand (`_lay`).
var _passed: Array[float] = []
## Rig key -> [trunk, limbs, after, root, helpers], shared by every body of
## that rig.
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
	if chosen.is_empty() or rig != "" and not _fits(skeleton, chosen[0]):
		return false
	var key := rig_key(skeleton)
	if not _rigs.has(key):
		_rigs[key] = _build(skeleton, chosen[0], chosen[1], chosen[2])
	var built: Array = _rigs[key]
	_trunk = built[0]
	_limbs = built[1]
	_after = built[2]
	_root = built[3]
	_helpers = built[4]
	_passed.resize(_limbs.size())
	_passed.fill(0.0)
	_rolls.clear()
	_hands.clear()
	_elbows.clear()
	_wrists.clear()
	for i in _limbs.size():
		_hands.append(HandTurn.new())
		_elbows.append(Elbow.new())
		_wrists.append(HandTurn.new())
	for i in _limbs.size() * 2:
		_rolls.append(Roll.new())
	return true


## Whether `skeleton` has every bone `rig` limits.
static func fits(skeleton: Skeleton3D, rig: String) -> bool:
	return RIGS.has(rig) and _fits(skeleton, RIGS[rig][0])


static func _fits(skeleton: Skeleton3D, limits: Dictionary) -> bool:
	for bone: String in limits:
		if skeleton.find_bone(bone) < 0:
			return false
	return true


## Bone names, parents and rest poses: two skeletons with the same key are
## the same rig, limited alike and reading a clip the same way.
static func rig_key(skeleton: Skeleton3D) -> int:
	if skeleton == null:
		return 0
	var parts := [skeleton.get_bone_count()]
	for bone in skeleton.get_bone_count():
		parts.append(skeleton.get_bone_name(bone))
		parts.append(skeleton.get_bone_parent(bone))
		parts.append(skeleton.get_bone_rest(bone))
	return hash(parts)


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
		joint.round_sign = signf(Vector3.UP.cross(joint.toward).dot(joint.across))
		joint.axis = Vector3.UP.cross(joint.toward).normalized()
		joint.rest_axis = joint.rest * joint.axis
		joint.rest_up = joint.rest * Vector3.UP
		joint.rest_toward = joint.rest * joint.toward
		joint.least = maxf(least, 0.0)
		joint.cos_least = cos(joint.least * 0.5)
		joint.keeps_length = skeleton.get_bone_parent(joint.bone) >= 0 and bone_name != str(frame["up"][0])
		joints[bone_name] = joint
	var in_limbs := {}
	var built_limbs: Array[Limb] = []
	for entry: Dictionary in limbs:
		var names: Array = entry["bones"]
		var limb := Limb.new()
		limb.upper = joints[names[0]]
		limb.hinge = joints[names[1]]
		limb.end = joints[names[2]]
		limb.parent = skeleton.get_bone_parent(limb.upper.bone)
		limb.passes_twist = bool(entry.get("passes_twist", false))
		limb.holds = bool(entry.get("holds", false))
		built_limbs.append(limb)
		for n: String in names:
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
	var root := skeleton.find_bone(str(frame["up"][0]))
	for limb in built_limbs:
		var parent := limb.parent
		while parent >= 0 and parent != root:
			limb.chain.push_front(parent)
			for joint in trunk:
				if joint.bone == parent:
					limb.under_trunk = true
			parent = skeleton.get_bone_parent(parent)
		if limb.hinge.hinge:
			var fold := _flat(limb.hinge.rest_toward)
			limb.folds = fold
			limb.bends = Basis(Vector3.UP.cross(fold), Vector3.UP, fold).inverse()
			var hangs := skeleton.get_bone_parent(limb.parent) if limb.holds else limb.parent
			limb.body = skeleton.get_bone_global_rest(hangs).basis.orthonormalized().inverse() \
					* Basis(left, up, forward)
			limb.out = 1.0 if limb.upper.name.ends_with(".L") else -1.0
	return [trunk, built_limbs, after, root, _build_helpers(skeleton, built_limbs)]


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
	if limit_enabled:
		var from := Time.get_ticks_usec()
		keep(skeleton)
		spent_usec += Time.get_ticks_usec() - from
		kept += 1
	apply_helper_bones(skeleton)
	if hand_eased:
		hand_eased = false
		if on_hand_eased.is_valid():
			on_hand_eased.call()


## Places the helper bones the limbs' skin follows (`tools/human_rig/
## limb_weights.py` says which skin follows which), from where the pose left
## each limb. Runs after the limits, at every view distance.
##
## A limb's bone turns from its rest by a swing (its length pointed another
## way) and a twist (about its length). Its "Half" bone, at the joint, makes
## half the swing and none of the twist, so skin over a bent elbow or knee
## goes round it instead of caving in. Its "Twist" bones each make the whole
## swing and a share of the twist, none of it at the top of the arm or
## thigh, so the shoulder and hip are never wrung.
func apply_helper_bones(skeleton: Skeleton3D) -> void:
	for helper: Helper in _helpers:
		var pose := skeleton.get_bone_pose_rotation(helper.bone)
		var turn := helper.to_rest * pose
		var twist := helper.mid + wrapf(2.0 * atan2(turn.y, turn.w) - helper.mid, -PI, PI)
		var swing := turn * Quaternion(Vector3.UP, -twist)
		if swing.w < 0.0:
			swing = -swing
		# Half way to `swing` from no turn at all.
		skeleton.set_bone_pose_rotation(helper.half,
				helper.rest * Quaternion(swing.x, swing.y, swing.z, swing.w + 1.0).normalized())
		skeleton.set_bone_pose_position(helper.half, skeleton.get_bone_pose_position(helper.bone))
		var most := twist
		if helper.end >= 0:
			most += helper.end_share * _twist_y(helper.end_to_rest * skeleton.get_bone_pose_rotation(helper.end))
		for i in helper.twists.size():
			skeleton.set_bone_pose_rotation(helper.twists[i], Quaternion(Vector3.UP, most * helper.shares[i] - twist))


## The turn of `q` about +Y (a bone's length), in radians.
static func _twist_y(q: Quaternion) -> float:
	var sq := q.y * q.y + q.w * q.w
	if sq < 1e-8:
		return 0.0
	return wrapf(2.0 * atan2(q.y, q.w), -PI, PI)


## [bone, its half bone, its twist bones from the near end to the far one
## and the share of the twist each makes, the bone at its end whose twist the
## far ones also take, and how much of it]. Skin at the far end of an arm,
## thigh or shin follows the bone itself.
const HELPERS := [
	["UpperArm", "UpperArmHalf", ["UpperArmTwist", "UpperArmTwistMid"], [0.0, 0.5], "", 0.0],
	["LowerArm", "LowerArmHalf", ["LowerArmTwistA", "LowerArmTwistB", "LowerArmTwistC", "LowerArmTwist"],
			[0.0, 0.3333, 0.6667, 1.0], "Wrist", 0.8],
	["UpperLeg", "UpperLegHalf", ["UpperLegTwist"], [0.0], "", 0.0],
	["LowerLeg", "LowerLegHalf", ["LowerLegTwist"], [0.0], "", 0.0],
]


## The bone the clips turn that a helper bone's skin belongs to ("LowerArm.L"
## for "LowerArmTwistB.L" and "LowerArmHalf.L"); any other bone is its own.
static func limb_bone(bone: String) -> String:
	for mark: String in ["Twist", "Half"]:
		var at := bone.find(mark)
		if at > 0:
			return bone.left(at) + "." + bone.get_extension()
	return bone


## The helper bones of one limb bone, worked out once a rig.
class Helper:
	var bone := -1
	var half := -1
	var rest := Quaternion.IDENTITY
	var to_rest := Quaternion.IDENTITY
	## The middle of the bone's twist range (radians). Its twist is read
	## within half a turn of this, not of 0: a forearm turns up to 175
	## degrees one way, where a reading that flips over would flip the skin.
	var mid := 0.0
	var twists := PackedInt32Array()
	var shares := PackedFloat32Array()
	var end := -1
	var end_share := 0.0
	var end_to_rest := Quaternion.IDENTITY


static func _build_helpers(skeleton: Skeleton3D, limbs: Array[Limb]) -> Array[Helper]:
	var out: Array[Helper] = []
	for side: String in [".L", ".R"]:
		for spec: Array in HELPERS:
			var helper := Helper.new()
			helper.bone = skeleton.find_bone(spec[0] + side)
			helper.half = skeleton.find_bone(spec[1] + side)
			for twist_name: String in spec[2]:
				helper.twists.append(skeleton.find_bone(twist_name + side))
			if helper.bone < 0 or helper.half < 0 or helper.twists.has(-1):
				continue
			helper.shares = PackedFloat32Array(spec[3])
			helper.rest = skeleton.get_bone_rest(helper.bone).basis.get_rotation_quaternion()
			helper.to_rest = helper.rest.inverse()
			for limb in limbs:
				for joint: Joint in [limb.upper, limb.hinge]:
					if joint.bone == helper.bone:
						helper.mid = (joint.twist.x + joint.twist.y) * 0.5
			if spec[4] != "":
				helper.end = skeleton.find_bone(spec[4] + side)
				helper.end_share = spec[5]
				helper.end_to_rest = skeleton.get_bone_rest(helper.end).basis.get_rotation_quaternion().inverse()
			out.append(helper)
	return out


## Keeps the whole body in its limits: the trunk, then each limb (solved
## to keep its hand or foot where the pose had it, then clamped), then
## what hangs below the limbs.
func keep(skeleton: Skeleton3D) -> void:
	# Where each hand and foot was meant to be, before the trunk is kept:
	# a shoulder brought back into range must not take the hand off a grip.
	_root_pose = skeleton.get_bone_global_pose(_root) if _root >= 0 else Transform3D.IDENTITY
	_root_turn = _root_pose.basis.get_rotation_quaternion()
	var targets: Array = []
	for limb in _limbs:
		targets.append([skeleton.get_bone_global_pose(limb.end.bone), skeleton.get_bone_global_pose(limb.hinge.bone).origin])
	var haft := Vector3.ZERO
	if free_arms and haft_way.is_valid():
		haft = haft_way.call()
		_haft = haft
	var trunk_moved := false
	for joint in _trunk:
		if _limit(skeleton, joint):
			trunk_moved = true
	if haft != Vector3.ZERO:
		# The weapon hand's fist is where the weapon is held; the other's right
		# on the handle, wherever the reach before this left it.
		_haft_fists[1] = (targets[1][0] as Transform3D).affine_inverse() * haft_at
		_haft_fists[0] = haft_fist
		if haft_both:
			var off: Vector3 = (targets[0][0] as Transform3D) * haft_fist - haft_at
			targets[0][0] = (targets[0][0] as Transform3D).translated(haft * off.dot(haft) - off)
	for turn in _limbs.size():
		# (The weapon hand first: where its arm is too short for the way it
		# turned, the weapon comes with it, and the off hand follows.)
		var i := 1 - turn if haft != Vector3.ZERO and turn < 2 else turn
		var limb := _limbs[i]
		var along := haft if i == 1 or haft_both else Vector3.ZERO
		if limb.holds:
			if free_arms:
				_solve_arm(skeleton, limb, i, targets[i], along)
			else:
				_elbows[i].meant = Vector3.ZERO
				_solve_limb(skeleton, limb, i, targets[i], trunk_moved and limb.under_trunk)
		else:
			_solve_leg(skeleton, limb, i, targets[i])
		_limit(skeleton, limb.upper, false)
		_limit(skeleton, limb.hinge, false)
		_limit(skeleton, limb.end, not limb.holds)
		if clamp:
			var above := _steady_turn(skeleton, limb, i)
			if limb.holds:
				_steady_hand(skeleton, limb, i, above)
				if wrists_give[i]:
					_give_wrist(skeleton, limb, i, along != Vector3.ZERO)
				if along != Vector3.ZERO:
					_hold_fist(skeleton, limb, i)
					# (Laid again, the forearm may leave the wrist as wrung as it was.)
					for again in 2:
						if _excess(limb.end, _read(limb.end, skeleton.get_bone_pose_rotation(limb.end.bone))) <= wrist_wrung:
							break
						_unwring(skeleton, limb.end)
						_hold_fist(skeleton, limb, i)
				if along != Vector3.ZERO and i == 1 and haft_both:
					var short := skeleton.get_bone_global_pose(limb.end.bone) * _haft_fists[1] - haft_at
					targets[0][0] = (targets[0][0] as Transform3D).translated(short)
	for joint in _after:
		_limit(skeleton, joint)


## Takes the snaps out of how a limb's two long bones are turned about their
## own lengths. A limb at the edge of what it may do is set right one frame
## and let be the next, and a reach near straight has no plane of its own:
## the elbow, knee, hand and foot all stay where they are, but the skin
## between them spun half round and back. A turn that leaps on from the last
## frame's (`turn_leap`) is carried on as it was going, and what that leaves
## out is given back over a few frames (`turn_settle`). Each bone's share is
## made up in the one below it, so only the skin is steadied: no joint, hand
## or foot moves. Answers how the hinge's bone is turned after it, in the
## skeleton's space (asked of the skeleton again, that works out every bone
## above it anew).
func _steady_turn(skeleton: Skeleton3D, limb: Limb, index: int) -> Quaternion:
	var parent := skeleton.get_bone_global_pose(limb.parent).basis.get_rotation_quaternion()
	var upper := skeleton.get_bone_pose_rotation(limb.upper.bone)
	var hinge := skeleton.get_bone_pose_rotation(limb.hinge.bone)
	var upper_now := parent * upper
	var hinge_now := upper_now * hinge
	# (Laid with a true hinge, an arm or a leg is turned by where its elbow or
	# knee is, which glides (`_seek_bend`): turned apart from it, it bent
	# sideways.)
	if not limb.holds or free_arms:
		return hinge_now
	var by_upper := _steady_roll(index * 2, upper_now)
	var by_hinge := _steady_roll(index * 2 + 1, hinge_now)
	if absf(by_upper) < 0.001 and absf(by_hinge) < 0.001:
		return hinge_now
	var turn_upper := Quaternion(Vector3.UP, by_upper)
	var turn_hinge := Quaternion(Vector3.UP, by_hinge)
	var end := limb.end.bone
	skeleton.set_bone_pose_rotation(limb.upper.bone, upper * turn_upper)
	skeleton.set_bone_pose_rotation(limb.hinge.bone, turn_upper.inverse() * hinge * turn_hinge)
	skeleton.set_bone_pose_position(limb.hinge.bone, turn_upper.inverse() * skeleton.get_bone_pose_position(limb.hinge.bone))
	skeleton.set_bone_pose_rotation(end, turn_hinge.inverse() * skeleton.get_bone_pose_rotation(end))
	skeleton.set_bone_pose_position(end, turn_hinge.inverse() * skeleton.get_bone_pose_position(end))
	return hinge_now * turn_hinge


## A hand whose whole turn leaps on from the last frame's (`hand_leap`: a
## grip let go of, a clip's hold taken up) comes round over `hand_settle`
## instead. Only a hand free to (`eased_hands`): one on a gun stays on it.
## `above` is the forearm's turn (`_steady_turn`).
func _steady_hand(skeleton: Skeleton3D, limb: Limb, index: int, above: Quaternion) -> void:
	var hand := _hands[index]
	var own := skeleton.get_bone_pose_rotation(limb.end.bone)
	var turn := (above * own).normalized()
	if step < 0.0 or step > 0.1:
		hand.shown = turn
		hand.speed = Vector3.ZERO
		hand.left = Quaternion.IDENTITY
		return
	var frame := maxf(step, 0.001)
	# Not to be eased now, what an earlier leap left is still given back,
	# only quicker.
	var free := eased_hands[index]
	var left := hand.left
	# The pose's own turn since the last frame, apart from what an earlier
	# leap still has to give back (`turn_give` says why).
	var goes := _turn_vector((turn * (left.inverse() * hand.shown).inverse()).normalized())
	if free and (goes - hand.speed * frame).length() > hand_leap * frame:
		goes = hand.speed.limit_length(hand_carry) * frame
		var carried := hand.shown
		if goes.length() > 0.0001:
			carried = Quaternion(goes.normalized(), goes.length()) * carried
		left = (carried * turn.inverse()).normalized()
	hand.speed = goes / frame
	var owed := _turn_vector(left).length()
	if owed > 0.004:
		var give := minf(1.0 - exp(-frame / maxf(hand_settle * (1.0 if free else 0.12), 0.001)),
				hand_give * (1.0 if free else 8.0) * frame / owed)
		left = left.slerp(Quaternion.IDENTITY, give)
	else:
		left = Quaternion.IDENTITY
	hand.left = left
	hand.shown = (left * turn).normalized()
	if absf(left.w) > 0.99999:
		return
	skeleton.set_bone_pose_rotation(limb.end.bone, (above.inverse() * hand.shown).normalized())
	hand_eased = true


static func _turn_vector(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var axis := Vector3(q.x, q.y, q.z)
	return axis.normalized() * 2.0 * acos(clampf(q.w, -1.0, 1.0)) if axis.length_squared() > 1e-10 else Vector3.ZERO


## How far to turn the bone `at` (kept in `_rolls`), posed as `turn` in the
## skeleton's space, about its own length.
func _steady_roll(at: int, turn: Quaternion) -> float:
	var roll := _rolls[at]
	var along := turn * Vector3.UP
	var was := roll.shown * Vector3.UP
	if step < 0.0 or step > 0.1 or along.dot(was) < -0.5:
		roll.shown = turn
		roll.speed = 0.0
		roll.left = 0.0
		return 0.0
	var frame := maxf(step, 0.001)
	var swung := (Quaternion(was, along) if was.dot(along) < 0.99999 else Quaternion.IDENTITY) * roll.shown
	# How far the pose itself turned since the last frame: what is shown
	# still has `left` to come back from, which is none of the pose's doing.
	var by := wrapf(_twist_y(swung.inverse() * turn) + roll.left, -PI, PI)
	var left := roll.left
	if absf(by - roll.speed * frame) > turn_leap * frame:
		var carried := clampf(roll.speed, -turn_carry, turn_carry) * frame
		left = wrapf(left + carried - by, -PI, PI)
		roll.speed = carried / frame
	else:
		roll.speed = by / frame
	left -= clampf(left * (1.0 - exp(-frame / maxf(turn_settle, 0.001))), -turn_give * frame, turn_give * frame)
	roll.left = left
	roll.shown = turn * Quaternion(Vector3.UP, left)
	return left


## A bone's turn from its rest, split into flex, side (radians) and twist:
## Vector3(flex, side, twist). The twist is the turn about the bone's own
## length; the swing of the length is read two ways. A hinge reads flex as
## the angle it is folded in its plane (toward `toward`) and side as how
## far out of that plane it leans (toward `across`). Any other joint reads
## the swing as one turn, split toward `toward` and `across`, which has no
## seam anywhere it can reach.
static func _read(joint: Joint, rotation: Quaternion) -> Vector3:
	var turn := joint.to_rest * rotation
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


## Lays a limb so its hand or foot is where the pose put it (as it faced),
## never stretched past its reach, the elbow or knee a true hinge bent its
## own way. The elbow or knee stays where the pose had it (the arm's own
## reach keeps an elbow clear of the trunk, and a frame-to-frame swing of
## it would show); only when the hinge cannot bend its own way there (bent
## backward) does it swing round the line from shoulder to hand (or hip to
## foot), the least way that works (`SWIVELS`).
func _solve_limb(skeleton: Skeleton3D, limb: Limb, index: int, target: Array, root_moved: bool) -> void:
	var hinge := limb.hinge
	var end := limb.end
	var hinge_read := _read(hinge, skeleton.get_bone_pose_rotation(hinge.bone))
	var bend := acos(clampf(cos(hinge_read.x) * cos(hinge_read.y), -1.0, 1.0))
	var hinge_off := bend >= hinge_from and (absf(hinge_read.y) > hinge_slack or hinge_read.x < hinge.flex.x)
	var twist_off := limb.passes_twist and _excess_twist(end, _read(end, skeleton.get_bone_pose_rotation(end.bone)).z) > 0.0
	if not root_moved and not hinge_off and not twist_off:
		_passed[index] = 0.0
		return
	if not root_moved and not hinge_off:
		# Only the hand twisted past the wrist: the forearm takes the
		# excess, turned about its own length, and the hand is turned back
		# as much, so it keeps where and how it held (no limb to lay).
		_pass_twist(skeleton, limb, index, hinge_read.z)
		return
	var end_pose: Transform3D = target[0]
	var parent_pose := _root_pose
	var parent_turn := _root_turn
	for bone in limb.chain:
		parent_pose = parent_pose * skeleton.get_bone_pose(bone)
		parent_turn = parent_turn * skeleton.get_bone_pose_rotation(bone)
	var hip := parent_pose * skeleton.get_bone_pose_position(limb.upper.bone)
	var upper_turn := parent_turn * skeleton.get_bone_pose_rotation(limb.upper.bone)
	# The two bones reach the hand or foot, never stretched past it.
	var long := hinge.at.length()
	var short := end.at.length()
	var line := end_pose.origin - hip
	var reach := line.length()
	if reach < 1e-5:
		return
	var along := line / reach
	reach = clampf(reach, absf(long - short) + 0.001, long + short - 0.001)
	var foot := hip + along * reach
	var out := (long * long - short * short + reach * reach) / (2.0 * reach)
	var radius := sqrt(maxf(long * long - out * out, 0.0))
	var centre := hip + along * out
	var hint: Vector3 = target[1] - centre
	hint -= along * along.dot(hint)
	if hint.length_squared() < 1e-10:
		hint = upper_turn * Vector3.FORWARD
		hint -= along * along.dot(hint)
	var knee := centre + hint.normalized() * radius
	# The upper bone pointed at that knee, turned the least way from where
	# the pose had it.
	var pointing := upper_turn * hinge.at.normalized()
	var to_knee := (knee - hip).normalized()
	var placed := upper_turn
	if pointing.dot(to_knee) < 0.99999:
		placed = Quaternion(pointing, to_knee) * upper_turn
	# Nearly straight, a hinge's plane means little: how far off it the
	# pose was is kept, eased toward `hinge_keep` as the limb bends, so
	# nothing jumps as it straightens.
	var settle := clampf((bend - hinge_from) / maxf(hinge_from, 0.001), 0.0, 1.0)
	var keep := lerpf(maxf(absf(hinge_read.y), hinge_keep), hinge_keep, settle)
	var hinge_twist := clampf(hinge_read.z, hinge.twist.x, hinge.twist.y)
	var end_turn := end_pose.basis.get_rotation_quaternion()
	var best := _lay(limb, parent_turn, hip, knee, foot, placed, end_turn, along, 0.0, hinge_twist, keep, _passed[index], false)
	if best.is_empty():
		for swivel: float in SWIVELS:
			var answer := _lay(limb, parent_turn, hip, knee, foot, placed, end_turn, along, swivel, hinge_twist, keep,
					_passed[index])
			if not answer.is_empty() and (best.is_empty() or float(answer[0]) < float(best[0])):
				best = answer
				if float(best[0]) <= absf(swivel) * swivel_cost + 1e-5:
					break
		if not best.is_empty() and watch:
			limbs_flipped += 1
	if best.is_empty():
		return
	if watch:
		limbs_fixed += 1
	_passed[index] = best[5]
	if not clamp:
		return
	skeleton.set_bone_pose_rotation(limb.upper.bone, best[1])
	skeleton.set_bone_pose_rotation(hinge.bone, best[2])
	skeleton.set_bone_pose_rotation(end.bone, best[3])


## An elbow still easing to its place, brought on until it is out of the rig.
func _past_rig(arm: ArmLay, elbow: Elbow, way: Vector3) -> Vector3:
	if elbow.left == 0.0 or not rig_near:
		return way
	var meant := arm.body * elbow.meant
	for i in 8:
		if rig_depth.call(arm.hip, arm.centre + way * arm.radius, arm.hand) < 0.005:
			break
		elbow.left *= 0.7
		way = meant.rotated(arm.along, elbow.left)
	return way


## Lays an arm so its hand is where the pose put it, the elbow a true hinge in
## the one way a person's bends. From shoulder to hand the elbow can only go
## round in a circle, and where it is on it says everything else: how far the
## upper arm is turned in its socket, how far the forearm is rolled over and
## what that leaves the wrist. So the poses' own place for it is weighed
## (`_lay_cost`), and where a person could not hold it there it goes the least
## way round to where one could. (A hinge set right only where the pose had the
## elbow had no answer for many of them and left the arm broken: the elbow bent
## sideways or right over, the hand wrung round.) An elbow that leaps round the
## circle comes round over a few frames.
func _solve_arm(skeleton: Skeleton3D, limb: Limb, index: int, target: Array, haft: Vector3) -> void:
	var hinge := limb.hinge
	var end := limb.end
	var parent_pose := _root_pose
	var parent_turn := _root_turn
	var trunk_pose := _root_pose
	var trunk_turn := _root_turn
	for bone in limb.chain:
		trunk_pose = parent_pose
		trunk_turn = parent_turn
		parent_pose = parent_pose * skeleton.get_bone_pose(bone)
		parent_turn = parent_turn * skeleton.get_bone_pose_rotation(bone)
	var arm := _arm
	arm.limb = limb
	arm.hip = parent_pose * skeleton.get_bone_pose_position(limb.upper.bone)
	arm.to_parent = (limb.upper.to_rest * parent_turn.inverse()).normalized()
	arm.body = Basis(trunk_turn) * limb.body
	arm.chest = trunk_pose.affine_inverse()
	arm.to_body = arm.body.inverse()
	var end_pose: Transform3D = target[0]
	if haft != Vector3.ZERO:
		if index == 0:
			end_pose = _within_reach(arm, end_pose, haft)
		end_pose = _round_haft(arm, index, end_pose, target[1], haft)
		_fists_at[index] = end_pose * _haft_fists[index]
	else:
		_haft_rolls[index] = 0.0
	if not arm.reach_for(end_pose):
		return
	var along := arm.along
	var hint := arm.hangs(target[1])
	var elbow := _elbows[index]
	var way := _past_rig(arm, elbow, _seek_bend(arm, elbow, hint))
	if not clamp:
		return
	# (Laid that way already, most often: the clip's own.)
	if not way.is_equal_approx(arm.out):
		_lay_cost(arm, way)
	skeleton.set_bone_pose_rotation(limb.upper.bone, (parent_turn.inverse() * arm.upper).normalized())
	var over := _nearest_roll(hinge, arm.twist, elbow.over)
	if loose[index]:
		# (Nothing in it to keep turned any way: near how a forearm hangs,
		# however the clip has the hand. A sine has no seam half round.)
		over = loose_at + loose_by * sin(arm.twist - loose_at)
	over = clampf(_ease_roll(elbow, over), hinge.twist.x, hinge.twist.y)
	var roll := Quaternion(Vector3.UP, over)
	skeleton.set_bone_pose_rotation(hinge.bone, (arm.upper.inverse() * arm.lower * roll).normalized())
	var wrist := ((arm.lower * roll).inverse() * arm.end_turn).normalized()
	if loose[index]:
		wrist = _loosely(end, wrist)
	skeleton.set_bone_pose_rotation(end.bone, wrist)


## Which way out from the line to its end a limb's elbow or knee goes: where the
## pose has it (`hint`), or where that is past what a person can do the least
## way round to where it is not (`_lay_cost`), eased where it leaps.
func _seek_bend(arm: ArmLay, elbow: Elbow, hint: Vector3) -> Vector3:
	var along := arm.along
	var found := 0.0
	# Where the elbow was a frame ago: of two places as good it stays by that.
	var last := 0.0
	var stays := 0.0
	if elbow.meant != Vector3.ZERO and step >= 0.0 and step <= 0.1:
		var before := arm.body * elbow.meant
		before -= along * along.dot(before)
		if before.length_squared() > 0.04:
			last = hint.signed_angle_to(before, along)
			stays = arm_stay_cost
	var least := _lay_cost(arm, hint)
	if least > arm_good:
		if watch:
			limbs_fixed += 1
		least += absf(last) * stays
		if stays > 0.0:
			var there := _lay_cost(arm, hint.rotated(along, last), least) + absf(last) * arm_swing_cost
			if there < least:
				least = there
				found = last
		# (All the way round only where the last frame's place has gone bad.)
		for i in range(1, 12 if stays <= 0.0 or least > arm_look else 1):
			var swing := TAU * float(i) / 12.0
			swing = wrapf(swing, -PI, PI)
			var off := absf(wrapf(swing - last, -PI, PI))
			var cost := absf(swing) * arm_swing_cost + off * stays
			if stays > 0.0 and off > arm_far:
				cost += arm_far_cost
			if cost >= least:
				continue
			cost += _lay_cost(arm, hint.rotated(along, swing), least - cost)
			if cost < least:
				least = cost
				found = swing
		var step_by := TAU / 24.0
		while step_by > 0.03:
			for way: float in [-step_by, step_by]:
				var cost := absf(wrapf(found + way, -PI, PI)) * arm_swing_cost + absf(wrapf(found + way - last, -PI, PI)) * stays
				if cost >= least:
					continue
				cost += _lay_cost(arm, hint.rotated(along, found + way), least - cost)
				if cost < least:
					least = cost
					found = wrapf(found + way, -PI, PI)
					break
			step_by *= 0.5
	var meant := hint.rotated(along, found)
	if step < 0.0 or step > 0.1 or elbow.meant == Vector3.ZERO:
		elbow.speed = 0.0
		elbow.left = 0.0
	else:
		var frame := maxf(step, 0.001)
		var was := arm.body * elbow.meant
		was -= along * along.dot(was)
		var by := was.signed_angle_to(meant, along) if was.length_squared() > 1e-4 else 0.0
		var most := elbow_leap / maxf(arm.radius, elbow_least) * frame
		var goes := clampf(by, elbow.speed * frame - most, elbow.speed * frame + most)
		elbow.left = wrapf(elbow.left + goes - by, -PI, PI)
		elbow.speed = goes / frame
		elbow.left -= clampf(elbow.left * (1.0 - exp(-frame / elbow_settle)), -elbow_give * frame, elbow_give * frame)
	elbow.meant = arm.to_body * meant
	return meant.rotated(along, elbow.left)


## Lays a leg as `_solve_arm` does an arm: the foot stays where it is planted and
## the knee is a true hinge, out to where neither the hip nor the ankle is past
## its range. (Its thigh turned back into range on its own took the foot along:
## a planted foot jumped 15 cm the frame its hip got there, and back.)
func _solve_leg(skeleton: Skeleton3D, limb: Limb, index: int, target: Array) -> void:
	var hinge := limb.hinge
	var end := limb.end
	var parent_pose := _root_pose
	var parent_turn := _root_turn
	for bone in limb.chain:
		parent_pose = parent_pose * skeleton.get_bone_pose(bone)
		parent_turn = parent_turn * skeleton.get_bone_pose_rotation(bone)
	var leg := _arm
	leg.limb = limb
	leg.hip = parent_pose * skeleton.get_bone_pose_position(limb.upper.bone)
	leg.to_parent = (limb.upper.to_rest * parent_turn.inverse()).normalized()
	leg.body = Basis(parent_turn) * limb.body
	leg.to_body = leg.body.inverse()
	if not leg.reach_for(target[0]):
		return
	# Where the pose has the knee; near straight, where its thigh faces.
	var faces := (parent_turn * skeleton.get_bone_pose_rotation(limb.upper.bone)) * -limb.folds
	var hint: Vector3 = target[1] - leg.centre + faces * limb.hinge.at.length() * knee_faces
	hint -= leg.along * leg.along.dot(hint)
	if hint.length_squared() < 1e-8:
		return
	leg.rolls = clampf(_read(hinge, skeleton.get_bone_pose_rotation(hinge.bone)).z, hinge.twist.x, hinge.twist.y)
	var way := _seek_bend(leg, _elbows[index], hint.normalized())
	if not clamp:
		return
	if not way.is_equal_approx(leg.out):
		_lay_cost(leg, way)
	skeleton.set_bone_pose_rotation(limb.upper.bone, (parent_turn.inverse() * leg.upper).normalized())
	var roll := Quaternion(Vector3.UP, clampf(leg.twist, hinge.twist.x, hinge.twist.y))
	skeleton.set_bone_pose_rotation(hinge.bone, (leg.upper.inverse() * leg.lower * roll).normalized())
	skeleton.set_bone_pose_rotation(end.bone, ((leg.lower * roll).inverse() * leg.end_turn).normalized())


## The roll nearest `twist` a forearm can have (radians). Half a turn of it is
## out of reach, so what is asked for past one end of its range stays at that
## end until the other is clearly the nearer: a forearm goes back through all of
## its range to get there, never on round.
func _nearest_roll(hinge: Joint, twist: float, was: float) -> float:
	var kept := clampf(twist, hinge.twist.x, hinge.twist.y)
	if twist == kept:
		return kept
	var least := INF
	for round: float in [-TAU, 0.0, TAU]:
		var at := clampf(twist + round, hinge.twist.x, hinge.twist.y)
		var cost := absf(twist + round - at) + absf(at - was) * roll_stays
		if cost < least:
			least = cost
			kept = at
	return kept


## A forearm whose roll leaps on from the last frame's comes round over a few.
func _ease_roll(elbow: Elbow, over: float) -> float:
	if step < 0.0 or step > 0.1:
		elbow.over = over
		elbow.over_speed = 0.0
		elbow.over_left = 0.0
		return over
	var frame := maxf(step, 0.001)
	var by := over + elbow.over_left - elbow.over
	by = clampf(by, (elbow.over_speed - roll_leap) * frame, (elbow.over_speed + roll_leap) * frame)
	elbow.over_left = elbow.over + by - over
	elbow.over_speed = by / frame
	elbow.over_left -= clampf(elbow.over_left * (1.0 - exp(-frame / turn_settle)), -elbow_give * frame, elbow_give * frame)
	elbow.over = over + elbow.over_left
	return elbow.over


## An off hand a turned weapon has taken its handle out of reach of slides along
## it to where the arm still gets.
func _within_reach(arm: ArmLay, end: Transform3D, haft: Vector3) -> Transform3D:
	var most := (arm.limb.hinge.at.length() + arm.limb.end.at.length()) * haft_reach
	var from := end.origin - arm.hip
	if from.length() <= most:
		return end
	var by := from.dot(haft)
	var gap := by * by - from.length_squared() + most * most
	# (Where the handle comes nearest, with none of it in reach.)
	var slide := -by + (signf(by) * sqrt(gap) if gap > 0.0 else 0.0)
	return Transform3D(end.basis, end.origin + haft * slide)


## The off arm laid again with its hand turned as the wrist lets it be
## (`_give_wrist`): the hand turns about the wrist, which took the fist off the
## handle by as much as the hand is long.
func _hold_fist(skeleton: Skeleton3D, limb: Limb, index: int) -> void:
	var arm := _arm
	var hinge := limb.hinge
	var fore := skeleton.get_bone_pose_rotation(hinge.bone)
	var turn := (arm.upper * fore * skeleton.get_bone_pose_rotation(limb.end.bone)).normalized()
	# (The elbow out the same way as before, not where it was: a hand turned
	# far back moves further than the arm is bent.)
	var way := arm.out
	if not arm.reach_for(Transform3D(Basis(turn), _fists_at[index] - turn * _haft_fists[index])):
		return
	var over := _read(hinge, fore).z
	way = (way - arm.along * arm.along.dot(way)).normalized()
	_lay_cost(arm, way)
	var roll := Quaternion(Vector3.UP, over)
	skeleton.set_bone_pose_rotation(limb.upper.bone, (limb.upper.rest * arm.to_parent * arm.upper).normalized())
	skeleton.set_bone_pose_rotation(hinge.bone, (arm.upper.inverse() * arm.lower * roll).normalized())
	skeleton.set_bone_pose_rotation(limb.end.bone, ((arm.lower * roll).inverse() * turn).normalized())


## The off hand's place on a handle running along `haft`, its fist turned round
## it as far as suits the arm: posed as the clip had it, a pull of the chest or
## a blend between two blows left it closed on the handle from a side no wrist
## reaches round to.
func _round_haft(arm: ArmLay, index: int, end: Transform3D, elbow: Vector3, haft: Vector3) -> Transform3D:
	var fist := end * _haft_fists[index]
	var last := _haft_rolls[index]
	var stays := haft_stay if step >= 0.0 and step <= 0.1 else 0.0
	var best := 0.0
	var least := INF
	# The clip's own way first, and only that while it does; then as the hand
	# was a frame ago, and every other way from there on only if it is better by
	# more than the way to it costs (or two as good would have it swap about).
	for tries in range(-1, 13):
		var at := last if tries == 0 else 0.0
		if tries > 0:
			at = 0.3 * float((tries + 1) / 2) * (1.0 if tries % 2 == 1 else -1.0)
		var way_there := absf(at) * haft_cost + absf(at - last) * stays
		if absf(at) > haft_most or way_there >= least:
			continue
		var turn := Basis(haft, at)
		if not arm.reach_for(Transform3D(turn * end.basis, fist + turn * (end.origin - fist))):
			continue
		var hint := arm.hangs(elbow)
		for swing: float in [0.0, 0.6, -0.6]:
			var cost := way_there + absf(swing) * arm_swing_cost
			if cost < least:
				cost += _lay_cost(arm, hint.rotated(arm.along, swing), least - cost)
			if cost < least:
				least = cost
				best = at
		if tries < 0 and least < arm_good and absf(last) < 0.01:
			_haft_rolls[index] = 0.0
			_haft_speeds[index] = 0.0
			return end
	if step < 0.0 or step > 0.1:
		_haft_rolls[index] = best
		_haft_speeds[index] = 0.0
	else:
		# (A damped spring's own answer, so no long frame throws it off.)
		var pull := 1.0 / haft_settle
		var off := _haft_rolls[index] - best
		var going := _haft_speeds[index] + pull * off
		var fade := exp(-pull * step)
		_haft_rolls[index] = best + (off + going * step) * fade
		_haft_speeds[index] = (_haft_speeds[index] - pull * going * step) * fade
	var turn := Basis(haft, _haft_rolls[index])
	return Transform3D(turn * end.basis, fist + turn * (end.origin - fist))


## An empty hand's wrist: bent as the pose has it but never near as far as it
## goes, and not wrung.
func _loosely(end: Joint, wrist: Quaternion) -> Quaternion:
	var read := _read(end, wrist)
	var swung := Vector2(read.x, read.y)
	var far := swung.length()
	if far > 1e-4:
		swung *= 0.6 * sin(minf(far, PI)) / far
	return end.rest * _swing_of(end, swung.x, swung.y)


## The last thing done to a hand free to give (`wrists_give`): turned back
## into what a wrist does.
func _give_wrist(skeleton: Skeleton3D, limb: Limb, index: int, on_haft: bool) -> void:
	var end := limb.end
	var past := wrist_past[index]
	var wrist := skeleton.get_bone_pose_rotation(end.bone)
	var read := _read(end, wrist)
	var swung := Vector2(read.x, read.y)
	var most := _reach(end, atan2(read.y, read.x)) + past
	if swung.length() > most:
		swung *= most / swung.length()
	var turned := clampf(read.z, end.twist.x - past, end.twist.y + past)
	var given := wrist
	if swung.x != read.x or swung.y != read.y or turned != read.z:
		given = (end.rest * _swing_of(end, swung.x, swung.y) * Quaternion(Vector3.UP, turned)).normalized()
	given = _ease_wrist(_wrists[index], given, end)
	if on_haft and index == 1:
		given = _leaning(skeleton, limb, wrist, given)
	if absf(given.dot(wrist)) < 0.999999:
		skeleton.set_bone_pose_rotation(end.bone, given)
		# (A weapon in both hands stays where the clip swings it, and the hands
		# turn on it: carried off by a wrist, a spear's thrust left pointing up.)
		hand_eased = hand_eased or not on_haft


## Turns the hand back to `wrist_wrung` past what its wrist does.
func _unwring(skeleton: Skeleton3D, end: Joint) -> void:
	var read := _read(end, skeleton.get_bone_pose_rotation(end.bone))
	var swung := Vector2(read.x, read.y).limit_length(_reach(end, atan2(read.y, read.x)) + wrist_wrung * 0.5)
	var turned := clampf(read.z, end.twist.x - wrist_wrung * 0.5, end.twist.y + wrist_wrung * 0.5)
	skeleton.set_bone_pose_rotation(end.bone,
			(end.rest * _swing_of(end, swung.x, swung.y) * Quaternion(Vector3.UP, turned)).normalized())


## The weapon hand's wrist turned from `wrist` toward `given`, no further than
## its fist can lean on the handle it is closed on.
func _leaning(skeleton: Skeleton3D, limb: Limb, wrist: Quaternion, given: Quaternion) -> Quaternion:
	var above := skeleton.get_bone_global_pose(limb.hinge.bone).basis.get_rotation_quaternion()
	var along := above.inverse() * _haft
	var least := minf((wrist * haft_axis).dot(along), haft_lean)
	# (But never a wrung wrist for it: that shows more than a fist at a slant.)
	var share := 1.0
	var best := given
	for i in 5:
		var turn := wrist.slerp(given, share)
		if i > 0 and _excess(limb.end, _read(limb.end, turn)) > haft_wrung:
			break
		best = turn
		if (turn * haft_axis).dot(along) >= least - 0.001:
			break
		share -= 0.2
	return best


## A wrist whose turn on its forearm leaps comes round over a few frames, as an
## elbow does (`_solve_arm`).
func _ease_wrist(hand: HandTurn, turn: Quaternion, end: Joint) -> Quaternion:
	if step < 0.0 or step > 0.1:
		hand.shown = turn
		hand.speed = Vector3.ZERO
		hand.left = Quaternion.IDENTITY
		return turn
	var frame := maxf(step, 0.001)
	var goes := _turn_vector((turn * (hand.left.inverse() * hand.shown).inverse()).normalized())
	var limited := hand.speed * frame + (goes - hand.speed * frame).limit_length(wrist_leap * frame)
	hand.speed = limited / frame
	if limited.length_squared() > 1e-10:
		hand.left = (Quaternion(limited.normalized(), limited.length()) * hand.shown * turn.inverse()).normalized()
	else:
		hand.left = (hand.shown * turn.inverse()).normalized()
	var owed := _turn_vector(hand.left).length()
	if owed > 0.001:
		hand.left = hand.left.slerp(Quaternion.IDENTITY, minf(1.0 - exp(-frame / turn_settle), elbow_give * frame / owed))
	hand.shown = (hand.left * turn).normalized()
	# (Coming round late never leaves it wrung: what it lags by is given up as
	# far as that takes, as a blade is lifted right over the head.)
	var tries := 0
	while tries < 8 and _excess(end, _read(end, hand.shown)) > wrist_wrung:
		hand.left = hand.left.slerp(Quaternion.IDENTITY, 0.4)
		hand.shown = (hand.left * turn).normalized()
		tries += 1
	return hand.shown


## What `_lay_cost` weighs, and how it last laid the arm.
class ArmLay:
	var limb: Limb
	var hip := Vector3.ZERO
	var hand := Vector3.ZERO
	var centre := Vector3.ZERO
	var radius := 0.0
	var to_parent := Quaternion.IDENTITY
	var body := Basis.IDENTITY
	var to_body := Basis.IDENTITY
	var end_turn := Quaternion.IDENTITY
	## Into the frame of the bone its collar hangs from.
	var chest := Transform3D.IDENTITY
	var along := Vector3.DOWN
	## Which way its elbow is out from that line, as last laid.
	var out := Vector3.ZERO
	## How the pose has a shin turned about its length (radians).
	var rolls := 0.0

	## Sets the line from the shoulder to where a hand posed `end` is, and the
	## circle the elbow goes round. False with the hand in the shoulder.
	func reach_for(end: Transform3D) -> bool:
		var long := limb.hinge.at.length()
		var short := limb.end.at.length()
		var line := end.origin - hip
		var reach := line.length()
		if reach < 1e-5:
			return false
		along = line / reach
		reach = clampf(reach, absf(long - short) + 0.001, (long + short) * 0.9985)
		var out := (long * long - short * short + reach * reach) / (2.0 * reach)
		hand = hip + along * reach
		centre = hip + along * out
		radius = sqrt(maxf(long * long - out * out, 0.0))
		end_turn = end.basis.get_rotation_quaternion()
		return true

	## Which way from that line an elbow at `elbow` is (down and back for one
	## right on it).
	func hangs(elbow: Vector3) -> Vector3:
		var way := elbow - centre
		way -= along * along.dot(way)
		if way.length_squared() < 1e-6:
			way = -body.y - body.z * 0.4
			way -= along * along.dot(way)
		return way.normalized()

	## The upper arm's and the forearm's turns, the forearm not yet rolled,
	## and how far the hand asks it to be (radians).
	var upper := Quaternion.IDENTITY
	var lower := Quaternion.IDENTITY
	var twist := 0.0


var _arm := ArmLay.new()


## Lays `arm` with its elbow out toward `way` from the line to the hand, and
## answers how far past what a person can do that is (radians, 0 inside). Once
## that is past `enough` the rest isn't worked out: only a lower one is wanted.
func _lay_cost(arm: ArmLay, way: Vector3, enough := INF) -> float:
	var limb := arm.limb
	var elbow := arm.centre + way * arm.radius
	var upper := (elbow - arm.hip).normalized()
	var fore := (arm.hand - elbow).normalized()
	var fold := -(way - upper * upper.dot(way)).normalized()
	arm.upper = Quaternion((Basis(upper.cross(fold), upper, fold) * limb.bends).orthonormalized())
	arm.out = way
	var flat := (arm.upper * limb.hinge.rest).normalized()
	arm.lower = (Quaternion(flat * Vector3.UP, fore) * flat).normalized()
	if not limb.holds:
		return _leg_cost(arm)
	# How the upper arm is turned in its socket, from a forearm that folds
	# straight ahead with the arm hanging, the arm lifted the shortest way from
	# there to where it points.
	var at := arm.to_body * upper
	var fold_at := arm.to_body * fold
	var ahead := Vector3.BACK
	if at.y < 0.9999:
		ahead = Quaternion(Vector3.DOWN, at) * Vector3.BACK if at.y > -0.9999 else Vector3.BACK
	var inward := ahead.signed_angle_to(fold_at, at) * -limb.out
	# (Straight up there is no telling which way that is.)
	var loose := smoothstep(0.5, 0.95, at.y) * 1.6
	var cost := maxf(inward - arm_in - arm_in_ahead * maxf(at.z, 0.0) - loose, 0.0)
	cost += maxf(-inward - arm_out - arm_out_raised * maxf(1.0 - absf(at.y), 0.0) - loose, 0.0)
	cost += _excess(limb.upper, _read(limb.upper, limb.upper.rest * arm.to_parent * arm.upper)) * 0.5
	if cost > enough:
		arm.out = Vector3.ZERO
		return cost
	# What is left for the forearm's roll and the wrist.
	var end := limb.end
	var hand := _read(end, (arm.lower.inverse() * arm.end_turn).normalized())
	var middle := (limb.hinge.twist.x + limb.hinge.twist.y) * 0.5
	arm.twist = middle + wrapf(hand.z - middle, -PI, PI)
	var rolled := clampf(arm.twist, limb.hinge.twist.x, limb.hinge.twist.y)
	var wrung := maxf(absf(arm.twist - rolled) - end.twist.y, 0.0)
	var bent := Vector2(hand.x, hand.y).length()
	if bent > end.least:
		# (The forearm rolled under the hand, the hand bends another way of
		# it: `_read`'s ways go round from "toward" to "across".)
		var round_by := atan2(hand.y, hand.x)
		wrung += maxf(bent - _reach(end, wrapf(round_by - rolled * end.round_sign, -PI, PI)), 0.0)
	cost += wrung * arm_wrist_cost
	if trunk_depth.is_valid() and cost <= enough:
		var deep: float = trunk_depth.call(arm.hip, elbow, arm.hand, arm.chest)
		cost += maxf(deep - trunk_slack, 0.0) * (arm_trunk_cost if trunk_slack <= 0.0 else arm_trunk_cost * 0.4)
	if rig_near and cost <= enough:
		cost += rig_depth.call(arm.hip, elbow, arm.hand) * arm_trunk_cost
	return cost


## The same of a leg just laid: its hip, and its ankle once the shin has turned
## as far as a knee lets it.
func _leg_cost(leg: ArmLay) -> float:
	var limb := leg.limb
	var end := limb.end
	var cost := _excess(limb.upper, _read(limb.upper, limb.upper.rest * leg.to_parent * leg.upper))
	var shin := leg.lower * Quaternion(Vector3.UP, leg.rolls)
	var foot := _read(end, (shin.inverse() * leg.end_turn).normalized())
	leg.twist = leg.rolls + foot.z - clampf(foot.z, end.twist.x, end.twist.y)
	cost += maxf(absf(leg.twist) - limb.hinge.twist.y, 0.0) * leg_ankle_cost
	var bent := Vector2(foot.x, foot.y).length()
	if bent > end.least:
		cost += maxf(bent - _reach(end, atan2(foot.y, foot.x)), 0.0) * leg_ankle_cost
	return cost


## How far (radians) the forearm takes of a hand twisted `twist` past
## the wrist (its own twist now `hinge_twist`): the way round nearest
## `last_pass`, so the forearm never flips over between frames.
static func _twist_over(hinge: Joint, end: Joint, twist: float, hinge_twist: float, last_pass: float) -> float:
	var chosen := INF
	var passed := 0.0
	for way: float in [twist, twist - TAU, twist + TAU]:
		var over := way - clampf(way, end.twist.x, end.twist.y)
		over = clampf(hinge_twist + over, hinge.twist.x, hinge.twist.y) - hinge_twist
		var score := _excess_twist(end, way - over) + absf(over - last_pass) * 0.25
		if score < chosen:
			chosen = score
			passed = over
	return passed


## The forearm turned about its length by what the hand is twisted past
## the wrist, the hand turned back by as much (`_twist_over`).
func _pass_twist(skeleton: Skeleton3D, limb: Limb, index: int, hinge_twist: float) -> void:
	var end := limb.end
	var end_rotation := skeleton.get_bone_pose_rotation(end.bone)
	var over := _twist_over(limb.hinge, end, _read(end, end_rotation).z, hinge_twist, _passed[index])
	_passed[index] = over
	if watch:
		limbs_fixed += 1
	if not clamp or absf(over) < 0.0001:
		return
	var turn := Quaternion(Vector3.UP, over)
	var back := turn.inverse()
	skeleton.set_bone_pose_rotation(limb.hinge.bone, skeleton.get_bone_pose_rotation(limb.hinge.bone) * turn)
	skeleton.set_bone_pose_rotation(end.bone, back * end_rotation)
	skeleton.set_bone_pose_position(end.bone, back * skeleton.get_bone_pose_position(end.bone))


## The limb laid with its elbow or knee swung `swivel` round the line from
## its root to its end (turns are the skeleton's, `parent` the bone it
## hangs from): [cost, upper, hinge and end rotations, swivel, how far the
## forearm was turned for the hand], or [] when the hinge cannot bend its
## own way there or the hip or shoulder would turn past its range. The cost
## is how far (radians) the upper bone and the end are out of range, and a
## little for each radian of swing; where there is nothing to weigh it
## against, `weighed` false leaves it out (0). Last comes the end as `_read`
## has it.
func _lay(limb: Limb, parent: Quaternion, hip: Vector3, knee: Vector3, foot: Vector3, placed: Quaternion,
		end_turn: Quaternion, along: Vector3, swivel: float, hinge_twist: float, keep: float, last_pass: float,
		weighed := true) -> Array:
	var hinge := limb.hinge
	var end := limb.end
	if absf(swivel) > 1e-5:
		var round_line := Quaternion(along, swivel)
		knee = hip + round_line * (knee - hip)
		placed = round_line * placed
	var length := (knee - hip).normalized()
	var found := _plane_turn(placed, hinge, length, (foot - knee).normalized(), keep)
	if is_nan(found):
		return []
	var upper_global := Quaternion(length, found) * placed
	var upper := (parent.inverse() * upper_global).normalized()
	var cost := 0.0
	if weighed or absf(found) > 0.001:
		var upper_read := _read(limb.upper, upper)
		# The hip or shoulder turned past what it turns: not a way to lay it.
		if absf(found) > 0.001 and _excess_twist(limb.upper, upper_read.z) > 0.0:
			return []
		if weighed:
			cost = _excess(limb.upper, upper_read)
	var toward_end := ((upper_global * hinge.rest).inverse() * (foot - knee)).normalized()
	var lower := hinge.rest * Quaternion(Vector3.UP, toward_end) * Quaternion(Vector3.UP, hinge_twist)
	var end_rotation := ((upper_global * lower).inverse() * end_turn).normalized()
	var end_read := _read(end, end_rotation)
	var passed := 0.0
	if limb.passes_twist:
		# The hand's turn past its range is the forearm's to make. A hand
		# turned near half round could be either way round the forearm:
		# the way nearest last frame's is kept, so the forearm never
		# flips over between frames.
		var twist := end_read.z
		passed = _twist_over(hinge, end, twist, hinge_twist, last_pass)
		if absf(passed) > 0.0001:
			var turn := Quaternion(Vector3.UP, passed)
			lower = lower * turn
			end_rotation = turn.inverse() * end_rotation
			end_read = _read(end, end_rotation)
	if weighed:
		cost += _excess(end, end_read) + absf(swivel) * swivel_cost
	return [cost, upper, lower, end_rotation, swivel, passed, end_read]


## How far (radians) a turn about a joint's length is past its range.
static func _excess_twist(joint: Joint, twist: float) -> float:
	return maxf(maxf(joint.twist.x - twist, twist - joint.twist.y), 0.0)


## How far (radians) a joint read by `_read` is out of its ranges: 0 inside.
static func _excess(joint: Joint, read: Vector3) -> float:
	var out := maxf(joint.twist.x - read.z, read.z - joint.twist.y)
	out = maxf(out, 0.0)
	if joint.hinge:
		out += maxf(maxf(joint.flex.x - read.x, read.x - joint.flex.y), 0.0)
		out += maxf(maxf(joint.side.x - read.y, read.y - joint.side.y), 0.0)
	else:
		var swung := Vector2(read.x, read.y).length()
		if swung > joint.least:
			out += maxf(swung - _reach(joint, atan2(read.y, read.x)), 0.0)
	return out


## How far (radians) a cone joint read by `_read` is swung past its reach
## that way round: below 0, the room it still has.
static func past_reach(joint: Joint, read: Vector3) -> float:
	return Vector2(read.x, read.y).length() - _reach(joint, atan2(read.y, read.x))


## The least turn of the upper bone (placed at `placed`, its length along
## `length`) about its own length, in radians, that brings the lower bone
## (along `lower`) within `keep` radians of the hinge's plane, bending
## toward its own side: NAN when there is none.
static func _plane_turn(placed: Quaternion, hinge: Joint, length: Vector3, lower: Vector3, keep: float) -> float:
	var axis := placed * hinge.rest_axis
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
		return NAN
	var off := clampf(c + a, -sin(keep), sin(keep))
	var phase := atan2(b, a)
	var spread := acos(clampf((off - c) / r, -1.0, 1.0))
	var zero := placed * hinge.rest_up
	var flexes := placed * hinge.rest_toward
	# The smaller of the two turns first: it is the one wherever it bends
	# the right way.
	var turn := wrapf(phase + spread, -PI, PI)
	var other := wrapf(phase - spread, -PI, PI)
	if absf(other) < absf(turn):
		var less := other
		other = turn
		turn = less
	for way in 2:
		if atan2(lower.dot(flexes.rotated(length, turn)), lower.dot(zero.rotated(length, turn))) >= hinge.flex.x:
			return turn
		turn = other
	return NAN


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


## Keeps one bone in its ranges and its length: whether it moved it. With
## `turns` false a bone past its range is only reported.
func _limit(skeleton: Skeleton3D, joint: Joint, turns := true) -> bool:
	var bone := joint.bone
	var moved := false
	if joint.keeps_length:
		var off := skeleton.get_bone_pose_position(bone).distance_to(joint.at)
		if off > stretch_slack:
			if watch:
				_note(joint, off, "stretch", Vector3.ZERO)
			if clamp:
				skeleton.set_bone_pose_position(bone, joint.at)
				moved = true
	# Only reported, and nobody is watching: nothing more to do.
	if not turns and not watch:
		return moved
	var pose := skeleton.get_bone_pose_rotation(bone)
	# Inside every range at once: nothing to do (most bones, most frames).
	# The turn from rest is rest⁻¹·pose, whose w is the two's dot.
	if absf(joint.rest.dot(pose)) >= joint.cos_least:
		return moved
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
		return moved
	if watch:
		if swung:
			_note(joint, (Vector2(read.x, read.y) - aim).length(), "swing", read)
		if turned:
			_note(joint, maxf(joint.twist.x - read.z, read.z - joint.twist.y), "twist", read)
	if not clamp or not turns:
		return moved
	var twist := Quaternion(Vector3.UP, clampf(read.z, joint.twist.x, joint.twist.y))
	skeleton.set_bone_pose_rotation(bone, joint.rest * _swing_of(joint, aim.x, aim.y) * twist)
	return true


func _note(joint: Joint, excess: float, what: String, read: Vector3) -> void:
	var shown := excess if what == "stretch" else rad_to_deg(excess)
	if not worst.has(joint.name) or float(worst[joint.name][0]) < shown:
		worst[joint.name] = [shown, what, watch_tag, (read * (180.0 / PI)).snapped(Vector3.ONE)]


func reset_watch() -> void:
	worst.clear()
	limbs_fixed = 0
	limbs_flipped = 0
	spent_usec = 0
	kept = 0


## The worst excess over every bone since `reset_watch`, of `what` (or
## any): [bone, degrees or metres, what, tag], or [] when none.
func worst_of(what := "") -> Array:
	var found: Array = []
	for bone: String in worst:
		var entry: Array = worst[bone]
		if what != "" and entry[1] != what:
			continue
		if found.is_empty() or float(entry[0]) > float(found[1]):
			found = [bone, entry[0], entry[1], entry[2], entry[3]]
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
