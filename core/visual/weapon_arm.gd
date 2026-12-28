extends Node
## Makes a skinned model hold its weapon. Owned by the actor's skin, and only
## built for skins that name the bones (`grip_bone`, `arm`, ...).
##
## The game decides where a blade points: the weapon's own greybox poses show
## the side of a windup, swing or guard, and they are what a player reads to
## parry. This script makes the body agree with the blade instead of the other
## way round. It reaches the weapon arm to where the pose puts the handle,
## turns the wrist to the blade, closes the fingers, twists the shoulders into
## the attack, and brings the off hand in for two-handed weapons.
##
## Nothing here feeds back into the simulation. The actor resets its hand node
## every physics tick and no gameplay code reads it.

## Runs a callback at its place in the skeleton's modifier order.
class Hook extends SkeletonModifier3D:
	var run: Callable

	func _process_modification() -> void:
		if run.is_valid():
			run.call()


## Where an arm is about to be, for the search that steers it clear of the
## trunk (`_clear_search`), in the skeleton's space: its joints as asked for,
## the ways its hand moves out and its shoulder comes forward round `root`,
## the lengths of its two bones, the chest (inverse) and a metre.
class Reckoned:
	var shoulder := Vector3.ZERO
	var root := Vector3.ZERO
	var hand := Vector3.ZERO
	var pole := Vector3.ZERO
	var out := Vector3.ZERO
	var up := Vector3.UP
	var forth := 0.0
	var upper := 0.0
	var fore := 0.0
	var chest := Transform3D.IDENTITY
	var unit := 1.0


var actor: Actor
var skeleton: Skeleton3D
var look: Node
## False while the body is posed less than every frame (far off or out of
## frame, `ActorSkin.detail_step`): the searches that steer a swinging arm
## clear of the trunk (`_keep_clear`, `_swivel_clear`) then keep what they
## last found, which is never seen at that size, and the arm only eases.
var fine := true

## From the grip bone to where the weapon's handle sits, in the hand's space.
var grip_offset := Vector3.ZERO
## The melee hand offsets and shoulder turns live in `ActionPose`. Both
## views look at this same arm, so they swing the same way.
## Where the elbows point, in the actor's space.
var elbow := Vector3(0.8, 0.8, 0.3)
var off_elbow := Vector3(-0.8, 0.8, 0.3)
## Where the gun hand's elbow points with a gun in hand (actor frame): out
## to the side, not down into the ribs, so the arm is flared off the body
## and its armor the way a shooter holds a rifle (Caleb's stance pass: the
## elbows were scrunched into the trunk).
var gun_elbow := Vector3(1.0, 1.2, 0.2)
## How much sooner than its reach a hand's hold on the helmet is full: the
## hand is moved up its reach (`ActorSkin.helmet_reach`), not blended there.
const HELMET_TAKE_UP := 4.0
const ShoulderGirdle := preload("res://core/visual/shoulder_girdle.gd")
## Each collarbone goes with its arm (`shoulder_girdle.gd`), turned just
## before that arm's reach.
var girdle := ShoulderGirdle.new(self)
const ReloadMotion := preload("res://core/visual/reload_motion.gd")
const GunAction := preload("res://core/visual/gun_action.gd")
## The off hand's part in a reload (`reload_motion.gd`): strips the
## magazine, fetches a fresh one and racks the handle.
var reload_motion := ReloadMotion.new(self)
## The gun's own moving parts: its slide or bolt, pump, cylinder and trigger.
var gun_action := GunAction.new()
const WristEase := preload("res://core/visual/wrist_ease.gd")
## Swings the elbows, and turns the hands a little on the gun, so the wrists
## stay in a person's range (`wrist_ease.gd`).
var wrist_ease := WristEase.new(self)
## Taking the helmet off or putting it on (`ActionPose.helmet_hand`): where
## the off elbow points with the hand up at the head, and down at the hip
## clip (actor frame).
var helmet_elbow_up := Vector3(-0.9, 1.3, -0.3)
var helmet_elbow_down := Vector3(-0.9, 0.6, 0.4)
## Raising the watch (`ActionPose.watch`): where the left wrist comes up to,
## from the eyes along the aim (metres right, up and ahead, pitch clamped to
## `watch_pitch`), so it comes up into the line of sight in both views, and
## where that elbow points, in the actor's frame. Held like checking a watch
## (Caleb's ask): the wrist close in, a little under the eyes and just left
## of centre, the elbow out to the side at shoulder height, so the forearm
## lies across in front of the face, the back of the wrist (the watch) turned
## up to the eyes and the relaxed hand pointing across to the right.
var watch_from_eyes := Vector3(-0.02, -0.08, -0.15)
var watch_pitch := Vector2(-0.7, 0.5)
var watch_elbow := Vector3(-1.5, 1.55, -0.2)
## How far the fingers of the hand wearing the watch curl while it is read:
## a relaxed hand, not a flat one held up.
var watch_curl := 0.35
## An artifact's relic raised to use it (`ActionPose.relic`, `RelicView`):
## the same reach as the watch's but further out and lower, the forearm
## rolled the other way so the palm (and the relic on it) faces the eyes,
## the elbow lower, the fingers curled round the relic.
var relic_from_eyes := Vector3(-0.05, -0.13, -0.3)
var relic_elbow := Vector3(-1.2, 0.7, -0.1)
var relic_curl := 0.6
## A gun carried on the move rides the chest, but the arms take up this
## share of the run's bounce, as a person's do: the gun is moved with the
## eyes as they are steadied (`ActorSkin.eye_steadying`), and the chest's
## rocking with each stride is followed with a lag of `carry_steady_time`,
## so the gun stays put in front of the eyes rather than bouncing with
## every stride (playtest feedback: it bobbed all over the view). A crouch,
## a slide or a sprint's lean still comes through, just eased in.
var carry_steady := 0.9
var carry_steady_time := 0.25
## A gun held up at the hip on the move (in a fight, `ActorSkin.in_fight`,
## out of the carry and the sights) is held in the same steadied frame, at
## where the run-and-shoot clip has the wrist on average over one stride, so
## the clip's arm swing with each step never reaches the gun (Caleb's
## in-between wobble: it swung a hand's width every stride). It takes over
## as a stride's worth of the hold has been seen (`_hip_weight`), so a gun
## raised to shoot comes up at once and settles after.
var _hip_samples: Array = []
var _hip_seen := 0.0
var _hip_weight := 0.0
var _hip_dt := 0.0
## The clip's wrist this frame, and where the hip hold puts it (global).
var _hip_raw := Vector3.ZERO
var _hip_wrist := Vector3.ZERO
var _body_frame := Transform3D.IDENTITY
var _steady_lean := INF
var _steady_dt := 0.0
## With the watch up the forearm rolls so the back of the wrist, where the
## watch face is (`Hud.Wrist.FACE_AXIS` in the wrist bone), looks at the
## eyes, and the hand stays straight on from the forearm.
## How far the chest comes down (m: a stride's bounce, a stance) before the
## elbows' ways come down with it (`_lower_elbows`).
var elbow_drop_from := 0.06
## And how far in toward the body (a share of the way to its middle) and
## further down (m) they come at a full crouch: tucked over the knees.
var elbow_crouch_in := 0.45
var elbow_crouch_down := 0.25
## The most the wrist bends to line the grip up with the blade, in radians.
var wrist_limit := 1.3
## The most the forearm rolls the fist round toward the blade before the
## wrist bends, in radians (a forearm turns about a half turn end to end).
var forearm_roll_limit := 2.8
## How near a half turn the roll the fist needs may be before it keeps the
## way it last rolled (radians), so it does not flip side to side.
var roll_keep := 0.7
var _last_roll := 0.0
## Which way the fist lay round the forearm before last frame's roll, in the
## actor's frame.
var _last_flat := Vector3.ZERO
## The fastest the forearm rolls with a weapon that turns over in the fist,
## outside a cut and through one (radians a second).
var roll_rate := 20.0
var cut_roll_rate := 60.0
## The same for any other weapon, all through.
var swing_roll_rate := 24.0
## How long the wrist takes to come round between a weapon held upright and
## one held reversed (`ActionPose.ready_reversed`, a knife), in seconds. Round
## at once, it threw itself after the blade in a frame.
var turn_over_time := 0.12
## Whether the weapon is held reversed now, how far the wrist has followed the
## last change, and the way the fist's grip pointed then and points now (the
## actor's frame).
var _reversed := false
var _turns_over := false
var _followed := 1.0
var _fist_from := Vector3.ZERO
var _fist_way := Vector3.ZERO
## The most the wrist bends from the aim clip's hold to lie along a gun's
## own pistol grip, in radians.
var grip_bend_limit := 0.6
## Where the off hand holds a two-handed weapon, along its handle from the
## grip, where the model does not say (`Look._fit_hands`).
var off_hand_at := -0.16
## A two-handed weapon at rest is carried across the body: where the weapon
## hand's wrist goes (actor frame) and which way the haft runs up from it,
## so the off hand reaches it too.
var carry_point := Vector3(0.14, 1.1, -0.3)
var carry_up := Vector3(-0.6, 0.75, -0.3)
## How far (radians) a passenger's carried gun is turned up, muzzle toward
## the sky, so a long gun does not reach into the rider in front of them.
var pillion_carry_raise := 2.2
## And how far its wrist comes in from the carry (actor's frame).
var pillion_carry_back := Vector3(0.0, 0.0, 0.15)
## How far into that carry the arms are.
var _carry := 0.0
## Where the off fist should close on a two-handed blade's handle this
## frame (INF when it holds none), and what its reach was left short last
## frame, in the actor's frame.
var _off_spot := Vector3.INF
var _off_fix := Vector3.ZERO
## How much of a miss is made up, and of a hand laid another way taken on, in
## one pose: the hand turns with the forearm as the reach moves it, so taken
## whole each answer overshot the last.
var off_fix_gain := 0.2
var off_laid_gain := 0.25
## From the off wrist to its fist's middle, as last laid on a handle (the
## weapon's own frame); INF with none.
var _off_laid := Vector3.INF
## The hand node as the pose before the joint limits has it, and where the
## weapon's own middle is in the wrist's frame then (`haft_way`); null once shown.
var _kept: Variant = null
var _kept_fist := Vector3.ZERO
## Where the off fist should be in a reload, and the same made up for there
## (`_settle_reload_hand`): the arm's reach turns the hand, so the fist's
## middle is not where it was reckoned from the pose before.
var _reload_spot := Vector3.INF
var _reload_fix := Vector3.ZERO
## How far (m) the off hand sits back along a gun from its fore end, held:
## it goes back at once when the arm cannot reach, and forward again only
## slowly (`off_slide_return`, m/s), so through a stride the hand stays put
## on the gun instead of sliding up and down it with each step (Caleb: the
## hands "stroked" the gun on the move). `_off_slide_dt` is the time since
## the last pose.
var _off_slide := 0.0
var _off_slide_dt := 0.0
var off_slide_return := 0.03
## And up at the eye, where the sights hold the gun steady: brought up out of a
## crouched walk the hand had slid back, and crept forward for a second or more.
var off_slide_return_ads := 0.15
## How far the off arm reaches for a gun's fore end, as a share of its
## length (bent, not locked), and how many `clear_forth_step`s its
## shoulder may come forward for it (`_keep_clear`): 23 degrees, about what
## a real shoulder does (at 57 it stood out in front of the chest and filled
## the first-person view, Caleb's report). Past that the gun comes in.
var off_gun_reach := 0.9
var gun_off_forth_steps := 4
## Off the sights, a gun out of the off hand's reach is pulled in before the hand slides back along it.
var pull_before_slide := true
var gun_off_on_handle := true
## How far a gun's hand may reach, as a share of the arm's length, off
## the sights (`_keep_clear`).
var gun_hand_reach := 0.95
## How much of the run's lean the carried gun follows (`_lean_carry`).
var carry_lean_share := 1.0
## The gun arm's upper arm and forearm as the aim clip holds them (local
## turns, `calibrate`): carried, the arm reaches from these
## (`_steady_carry_twist`), not from the gait clip's swinging arm.
var _aim_arm_turns := {}
## Where the off arm cannot reach a gun's fore end held up at the hip or
## carried (a stride puts the shoulder back, a strafe swings it), the gun
## comes toward the off shoulder instead (actor frame, m), so both hands
## stay put on it; `reach_pull_gain` of the way a pose, and eased back at
## `reach_pull_return` (m/s) once there is room. How far is worked out from
## where the hold asked for the gun hand before any pull (`_unpulled`,
## global), never from where the hand ended up: the trunk's keep-clear
## pushes a gun pulled in back out, and a pull that answered that push wound
## up against it, so the gun came to rest in a different place each time.
var _reach_pull := Vector3.ZERO
var _unpulled := Vector3.ZERO
## The gun arm's shoulder (global) and length (m) as `_unpulled` was noted:
## a hand asked for past its reach is held in short of it.
var _unpulled_from := Vector3.ZERO
var _unpulled_len := 0.0
var reach_pull_gain := 0.6
var reach_pull_return := 0.2
## The gain sprinting, where the chest's swing asks for a pull every stride:
## taken at `reach_pull_gain` the gun and both arms hitched each time
## (`tests/hold_steady_tests.gd`, the shotgun).
var reach_pull_gain_sprint := 0.3
var reach_pull_limit := 0.26
## How far the pull may lift a long gun (a heavy weapon, held low at the
## hips, and a sidearm, with no stock, may come up the whole way).
var reach_pull_lift := 0.05
## A carried long gun keeps off the head (the playtest found a rifle's
## stock in the jaw jogging, strafing and crouched, as the head bobs ahead
## of the shoulders): where its model comes inside a ball over the head bone
## (`head_clear_up` up it, `head_clear_radius` round, face and jaw inside),
## the carry moves straight away from the head's middle by the overlap it
## has without that move (actor frame, m), `head_clear_gain` of the way a
## pose, and eases back at `head_clear_return` (m/s) once clear, or while the gun
## is looked over (`ActionPose.inspect`), which shows it close on purpose.
var _head_clear := Vector3.ZERO
var _head_clear_dt := 0.0
var _head_bone := -2
var head_clear_up := 0.09
var head_clear_radius := 0.17
var head_clear_gain := 0.7
var head_clear_return := 0.25
var head_clear_limit := 0.15

var grip_bone := -1
## How far the hand-keyed clips have the body (`MeleeClips`, set by the
## skin each pose): they lay their own arms over the reach and put the
## weapon back in their hand (`hold_weapon`), and the shoulder turn here
## gives way to the turn keyed into their spine.
var clip_weight := 0.0
## Set with it: the empty hand beside this weapon is its clips' own in a fight
## and the gait's out of one, never a fist held at the chest (`off_guard`).
var free_hand := false
## How a clip's fist holds a blade, as the clips were keyed in Blender
## (`tools/blender/vb.py` `grip_frame`, `GRIP_TILT`): the handle runs out of
## the thumb side tilted this far from across the knuckles toward the way
## they face, the edge facing the knuckles.
const CLIP_GRIP_TILT := deg_to_rad(40.0)
var _clip_fist: Array[int] = []
## Which way round the clip's fist holds the blade: 1 its striking face
## toward the knuckles, -1 away (a backhand, a set's "backhands" in `MeleeClips.SETS`).
var clip_edge := 1.0
## Whether the clip shown drives the point straight out (a set's "thrusts"):
## no edge leads it, so the forearm is left as keyed. Turned to the little
## the tip strays sideways, the wrist rolled to and fro all through it.
var clip_thrust := false
## Through a cut the forearm rolls the striking face onto the way the tip
## travels (radians at most), for a clip whose keyed roll leaves it off.
var clip_lead_most := 1.5
## The clip's wrist turns (skeleton space) for each arm, and the off arm's
## wrist and pole, kept from before the reach for after it.
var _clip_turns: Array = [null, null]
var _clip_off := [Vector3.INF, Vector3.INF]
## Where the blade's tip was last pose, in the actor's frame.
var _clip_tip := Vector3.INF
## How fast that roll may change (radians a second), and the tip speeds
## (m/s) over which it comes in: worked out afresh each frame it threw the
## wrist half round and back again inside one cut.
var clip_lead_rate := 40.0
var clip_lead_pace := Vector2(0.5, 2.5)
## How much of the tip's way goes across the blade rather than along it (a
## share) before the edge starts to turn to it, and turns all the way.
var clip_lead_across := Vector2(0.45, 0.75)
var _clip_lead := 0.0
## Of a weapon a clip holds in both hands: where along it the off hand is
## (metres from the weapon hand, up the weapon; `MeleeClips`), the wrists as
## they were turned to hold it (skeleton space, `_hold_both`), and how far it
## is rolled in the two fists so its face leads the cut.
var clip_slide := 0.0
## How far (m) a two-hander's clip may bring both hands in for the off arm
## to reach its place on the handle (`_off_arm_short`).
var off_pull_most := 0.25
var _both_turns: Array = [null, null]
var _both_spin := 0.0
## How the hand node sits in the weapon wrist's own frame, kept from when the
## off hand reached for the handle (`_hold_both`). Read off the fingers again
## once they had closed into the grip fitted to the handle (`use_grip`), it
## came out 5 degrees round and took the handle out of the off fist: 2 cm at
## a hammer's foot, 4 in a wide guard.
var _both_hold: Variant = null
## Set by the skin while drawing or putting a weapon away: a point in the
## actor's frame the weapon hand reaches for, and how far it gives in to it.
var override_point := Vector3.ZERO
var override_weight := 0.0
## Set by the skin while riding: how closed each hand (left, right) is round
## a handlebar grip.
var ride_grip := Vector2.ZERO
## The gun held lowered at the side in one hand (`ActorSkin.side_hold`),
## set late each frame by `hold_side`: how far, and how the gun turns (world).
var side_weight := 0.0
var side_turn := Basis.IDENTITY
var reach_ik: TwoBoneIK3D
var off_ik: TwoBoneIK3D

var _wrist := -1
var _forearm := -1
var _upper := -1
var _off_wrist := -1
var _off_upper := -1
var _off_forearm := -1
## The wrist's turn in the skeleton's space while a gun is raised to aim
## (the `aim_gun` clip), and the forearm's while a blade is held ready
## (`idle_melee`). Where the arm hangs differently, the weapon turns with it
## by the difference, so a gun held low points down with the hand instead of
## staying level with the aim. Null when the clips are missing.
var _aim_wrist: Variant = null
## The off wrist's turn in the same clip, where it holds the fore end: the
## off hand takes it, turned with the aim, while aiming down sights.
var _aim_off_wrist: Variant = null
## How far in front of the eyes the sight goes this frame: the gun's relief
## (`ActionPose.relief_for`), drawn in to what the arm can reach.
var _relief_now := 0.0
## The shoulder turn and lean of the aiming stance (`ActionPose.ads_stance`),
## eased by `_ads`, on top of any melee turn.
var _ads_turn := Vector2.ZERO
## How far the gun arm may reach while aiming, as a share of its length,
## so it never locks out straight.
var ads_reach := 0.97
## How far ahead of the gun hand's wrist the off wrist comes to wrap round
## a sidearm's grip, for working out whether the off arm can reach it.
var sidearm_wrap := 0.02
## And how far ahead of it the off hand holds a long gun at the nearest
## (the fore end, slid back toward the grip as far as it goes), likewise.
var long_wrap := 0.12
var _ready_forearm: Variant = null
var _spine: Array[int] = []
var _neck := -1
## The head's tip onto a long gun's stock in the sights, eased with them
## (`ActionPose.cheek_long`): x toward the gun side, y forward, in radians.
var cheek := Vector2.ZERO
## How far the eyes move onto the stock with it, in the body's frame
## (`ActionPose.cheek_eye`).
var cheek_eye := Vector3.ZERO
## Finger bone -> closed rotation, for each hand.
var _fist := {}
var _off_fist := {}
## The line through a closed fist that a handle lies along, in wrist space.
var _grip_axis := Vector3.ZERO
## Where a handle runs through the closed fist, in wrist space: the middle
## of the curled fingers, level with the first finger (what goes on a gun's
## trigger), and the same for the off hand (the middle of its fist).
var _hold_point: Variant = null
var _off_hold_point: Variant = null
## The middle of the weapon hand's closed fist, where a blade's handle runs.
var _ring_point: Variant = null
## The body's build (`Human.BUILDS`) when it is a person's, for the grip
## fitted to each melee model (`Look.grip_clip`); "" keeps the one fist.
var build := ""
## The weapon hand's fist learnt from the skin's fist clip, kept to go back
## to: [fist, grip axis, ring point, hold point]. A fitted grip changes the
## first three; a gun's hold point stays the own fist's.
var _own_grip: Array = []
## The fitted grip in use (`Look.grip_clip` name), "" for the own fist, and
## the model it was picked for.
var _grip_clip := ""
var _grip_model := 0
## The same handle fitted as the hand-keyed clips hold it, leaning across the
## palm (`CLIP_GRIP_TILT`, `Look.LEAN_GRIP`): [fist, axis, ring point], [] when
## the model has none. Held in a stance for as long as a fight lasts, fingers
## closed round a handle square to the hand sank a centimetre into it.
var _lean_grip: Array = []
## Whether the clip shown is of a set made whole, held so (`MeleeClips`).
var clip_lean := false
## Fitted grips worked out once each: clip name -> [fist, axis, ring].
var _fitted := {}
## The off hand's own axes in its wrist's space: from the wrist out along
## the fingers, and out of the palm. Null when the rig lacks the joints.
var _off_fingers: Variant = null
var _off_palm: Variant = null
## How far the off hand is on a gun: fully while aiming down sights or with
## the gun raised (`ActionPose.low` down), off while it hangs low or reloads.
var _support := 0.0
var _target := Node3D.new()
var _pole := Node3D.new()
var _off_target := Node3D.new()
var _off_pole := Node3D.new()
var _weight := 0.0
var _grip_weight := 0.0
## How far the empty hand is up as a guard behind a knife held ready (0..1).
var _guard := 0.0
## How far the off hand is on the handle under the weapon hand, for a
## one-handed blade held ready in both hands (the katana), 0..1.
var _hilt := 0.0
var _off_weight := 0.0
## Where a blade looked over rests on the off hand: this share of the way to
## its point, no further than `blade_rest_most`, the middle of the hand this
## far under it (above it: the flat lies on the open palm).
var blade_rest_share := 0.62
var blade_rest_most := 0.42
var blade_rest_under := -0.015
## The hand is open under it, palm up, its fingers this way (actor frame).
var blade_rest_fingers := Vector3(0.35, 0.1, -1.0)
var _blade_rest := 0.0
## How far the off hand on a haft is eased short of it, for a blow
## (`_hand_on_haft`), and how fast that comes and goes (a second).
var _haft_ease := 0.0
var haft_ease_rate := 20.0
var haft_ease_back := 5.0
## Which side of the arm the off elbow of a weapon in both hands is on (the
## actor's frame), how fast it may come round (radians a second), and how far
## off the arm's line (a share, none to all) the pole must lie to say which.
var _off_bend := Vector3.INF
var off_bend_rate := 12.0
var off_bend_sure := Vector2(0.15, 0.5)
var _gun_weight := 0.0
## How closed the gun hand is round the grip: shut whenever a gun is in hand.
var _gun_fist := 0.0
var _watch := 0.0
## The raised relic's share of `_watch` (0 the watch, 1 the relic).
var _relic := 0.0
var _relic_curl := 0.0
## How far the off hand is on the helmet, taking it off or putting it on.
var _helm := 0.0
## How far a gun is up at the eye (`ActionPose.ads`), while it is shown.
var _ads := 0.0
## What the arm's reach left between the sight and its target last frame,
## in the actor's frame, added to the next reach so the sight settles on
## the eye line (the hand turns a little as the arm reaches).
var _ads_fix := Vector3.ZERO
## How much of that miss is taken back each frame.
## (More does not keep up with a stride any better: the walk itself is held
## still while aimed, `Locomotion.aim_still_time`.)
var ads_fix_gain := 0.5
## Where the off hand holds a long gun with no fore grip marker, and the
## off elbow's pole while aiming down sights (actor frame).
var ads_fore := Vector3(0.0, -0.07, -0.3)
var ads_off_elbow := Vector3(-0.9, 0.95, -0.15)
var _reach := Vector3.ZERO
var _turn := Vector2.ZERO
## How far a gun is in its carry on the move (`ActionPose.carry`), where
## the carry puts the gun hand's wrist this frame and how it turns the gun
## (both in the world, worked out from the chest once the body is posed).
var _gun_carry := 0.0
var _carry_wrist := Vector3.ZERO
var _carry_basis := Basis.IDENTITY
## What the wall check wants `ActionPose.blocked` to ease to, and a count of
## pose steps so it casts every other one.
var _wall_want := 0.0
var _wall_steps := 0
## The actor's shared pose: what both views show the weapon hand doing.
var pose: ActionPose

## Keeping the arms out of the body and the armor on it (Caleb's call: no
## arm through the armor in any swing, held naturally; `--swing-clip-only`
## measures the real meshes). The trunk is learned as an outline
## (`learn_trunk`): in the chest bone's own frame, cut into `clear_band`
## slices up it from `clear_low` to `clear_high`, each slice the furthest
## the body or its armor reaches at `clear_bins` turns round it. An arm is
## a few points down it, each as thick as `upper_radius`, `fore_radius` or
## `hand_radius` plus a pad or bracer worn on it; one closer to the chest's
## middle than the outline there is in it. With a melee weapon out, before
## each arm reaches (`_keep_clear`) its hand rides the chest (`_ride`,
## `_ride_off`) and is held out by the armor's thickness (`_bulk`), then
## it takes a step a frame toward the least that clears it (`_clear_cost`):
## the elbow's pole turned, the hand out, the shoulder forward round its
## collarbone; once both have reached, an elbow still in is swung round
## its shoulder-to-wrist line (`_swivel_clear`). All eased in and out
## (`clear_turn_rate`, `clear_push_rate`, `clear_forth_rate`,
## `clear_swivel_rate`), so nothing pops. `keep_clear` off leaves the arms
## alone, to compare.
var keep_clear := true
## Armor whose upper front stands off the chest further than
## `ads_front_from` (skeleton units; the trooper frame and light plates stay
## under it) would show at the bottom of the sights' view: the eyes come
## forward over it on the stock, `ads_front_ahead` times the excess
## (`_front_off`).
var ads_front_from := 0.088
var ads_front_ahead := 6.0
## How far a hand reaches before it is eased in (or 0.12 short of the most,
## if that is less), and the most it reaches, as shares of the arm's length
## (`_soft_reach`): the weapon hand at a
## full cut keeps a little bend in the elbow, a free off hand held up as a
## guard keeps a fighter's bent arm.
var soft_from := 0.78
## The zone in front of the eyes a weapon hand is kept out of
## (`_clear_of_face`), in the eyes' frame: from `face_clear_below` under
## them up to `face_clear_above` over them, `face_clear_side` across (off
## side, weapon side) and out to `face_clear_ahead` in front, metres.
var face_clear_below := 0.3
var face_clear_above := 0.12
var face_clear_side := Vector2(-0.3, 0.15)
var face_clear_ahead := 0.45
## How near the eyes a clip's elbow may come before it is bent out and
## down, and how far out in front of them a fist up by the face is held
## (`_eye_clear`), metres; 0 turns either off.
var elbow_clear := 0.42
var fist_ahead := 0.17
## How far ahead of the eyes a clip may bring a shoulder before the chest
## is turned back (`_shoulders_back`), metres (below 0, behind them);
## `shoulders_back` false turns it off.
var shoulders_back := true
var shoulder_ahead_most := -0.04
var shoulder_turn_most := 0.5
var shoulder_turn_rate := 14.0
var _shoulder_turn := 0.0
var soft_most := 0.93
var soft_most_off := 0.74
## How far an empty off hand held up as a guard closes into a fist (0 open,
## 1 a tight fist): a fighter's loose fist, never a flat open palm. A clip
## closes its own hand (its spec's "loose_fist").
var guard_curl := 0.85
var clear_bins := 24
var clear_band := 0.06
var clear_low := -0.62
var clear_high := 0.3
var upper_radius := 0.045
var fore_radius := 0.045
var hand_radius := 0.05
var clear_turn_rate := 10.0
var clear_hold_turn_rate := 4.0
var clear_push_rate := 1.6
var clear_forth_rate := 3.0
## Held, not cutting, the hand moves out and the shoulder comes forward
## slower too: at the cut's pace a jogging guard's hand was seen thrown
## out and back a push step in two frames (`tests/hold_steady_tests.gd`).
var clear_hold_push_rate := 0.5
var clear_hold_forth_rate := 1.2
## The steps the arm is moved in, and how many there are at most: the
## elbow's pole turned (radians either way), the hand out (m), the
## shoulder forward round the collar bone (radians).
var clear_turn_step := 0.2
var clear_push_step := 0.05
var clear_forth_step := 0.1
const CLEAR_TURN_STEPS := 8
const CLEAR_PUSH_STEPS := 6
const CLEAR_FORTH_STEPS := 4
## Steps taken a frame at most.
const CLEAR_ROUNDS := 2
## How many steps either way the elbow is turned to find where a gun rests.
const SETTLE_TURNS := 6
## Where down the upper arm its depth is taken (its top is in the shoulder).
const ARM_UPPER_AT: Array[float] = [0.75, 1.0]
## And for the elbow's swing (`_swivel_clear`), which leaves the wrist
## where it is: from a little over halfway, so an upper arm tucked into the
## side of the chest on the move swings out. (Not for the hand's search:
## there it moved the gun into the head on a strafe; nor from halfway,
## where it flicked the forearm on a jog, `tests/hold_steady_tests.gd`.)
const POSED_UPPER_AT: Array[float] = [0.55, 0.75, 1.0]
## And down the forearm, for both.
const FORE_AT: Array[float] = [0.35, 0.7]
const CLEAR_STEPS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1)]
## The outline: `clear_bins` radii per slice, 0 where nothing reaches.
var _trunk := PackedFloat32Array()
## What `_depth` reads of it: each bin with the wider of its neighbours, and
## the widest bin of each slice (`_learn_reach`).
var _trunk_reach := PackedFloat32Array()
var _slice_reach := PackedFloat32Array()
var _chest := -1
## What a worn pad and bracer add to the upper arm's and forearm's thickness.
var _arm_extra := Vector2.ZERO
## Fists are held close up in front of the chest, where a few centimetres
## decide whether an elbow hangs or wings out level with the shoulder, so a
## bare-handed arm is reckoned finer (`_close`): the outline read between the
## middles of its bins (`_between`), not from the widest of three, and the
## upper arm as thick as this body's own (`_slim`, m, under `upper_radius`,
## at most `slim_most`) with its pad counted at the elbow only: no frame has
## one on the side by the chest. Reckoned like a weapon's arm, the smaller
## builds' were 3 to 6 cm inside a chest they did not touch, in every armor
## (measured on the real meshes).
var slim_most := 0.015
var _slim := 0.0
var _close := false
## Used again by every search (`Reckoned`).
var _reckon := Reckoned.new()
## The gun in hand through the arm's part of a pose (`_keep_for_pose`),
## where it is held and how the wrist sits on it, once asked for.
var _kept_gun: Gun
var _kept_hold: Variant = null
var _kept_hold_found := false
var _kept_wrist: Variant = null
## Per arm (weapon, off): the steps it is going toward and where it is
## eased to (turn, out, forward), and how long the last pose step was.
var _clear_want: Array[Vector3i] = [Vector3i.ZERO, Vector3i.ZERO]
var _clear_now: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _clear_dt := 0.0
## The search steps to the nearest pose that clears the trunk, and there can
## be several, so where a gun came to rest hung on how it got there. Once its
## hand has been still (slower than `gun_still_speed`, m/s; a breath is) for
## `gun_settle_after` seconds, its resting place is found afresh
## (`_settle_gun`), eased to at `gun_settle_rate` (m/s) and held. A turn of
## the elbow counts as `settle_turn_cost` steps out, and a breath may bring
## the arm `settle_slack` (m) in before the place is looked for again.
var gun_settle_after := 0.25
var gun_still_speed := 0.04
var gun_settle_rate := 0.25
var _gun_was := Vector3.ZERO
var _gun_still := 0.0
var _gun_settled := false
var settle_turn_cost := 0.1
var settle_slack := 0.02
var _gun_rest := Vector3.ZERO
var _settle_turn := -SETTLE_TURNS
var _settle_best := INF
## How far the clear has taken each arm over from its clip (`_keep_clear`),
## and how fast it takes it and gives it back, a second.
var _clear_take: Array[float] = [0.0, 0.0]
var clear_take_rate := 8.0
## The least a held hand is folded in to, and where that starts easing,
## as shares of the arm (`_soft_reach`).
var fold_least := 0.58
var fold_from := 0.68
## How fast a held arm's elbow way follows (`_steady_off_pole`), a second.
var pole_hold_rate := 12.0
var pole_cut_rate := 60.0
var _pole_eased: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _clear_reach := 0.0
## How far (m) the armor worn stands off the chest (`learn_trunk`).
var _bulk := 0.0
## How far the armor stands off the upper chest at the front, at most
## (skeleton units; see `ads_front_from`).
var _front_off := 0.0
## Per arm: the elbow's swing round its shoulder-to-wrist line
## (`_swivel_clear`), radians.
var _swivel: Array[float] = [0.0, 0.0]
var _swivel_speed: Array[float] = [0.0, 0.0]
var clear_swivel_step := 0.15
var clear_swivel_max := 1.5
var clear_swivel_rate := 25.0
## The same, held (no cut under way): slow enough that a hold resting
## against the trunk never jumps more than this a second.
var clear_swivel_hold_rate := 5.0
## How quickly a held arm's swing round speeds up or slows (rad/s²).
var clear_swivel_accel := 200.0
## Back toward no swing only once the arm would stay this far clear
## (metres), and at this rate (radians a second); and a swing only for a
## gain of `clear_swivel_gain` metres. Without them an arm resting against
## the trunk swung out one frame and back the next, a twitch of the
## elbow every frame or two (`tests/hold_steady_tests.gd`).
var clear_swivel_margin := 0.01
## How far clear of the outline the arm's search keeps it (`_clear_cost`), m.
var clear_margin := 0.01
var clear_swivel_back_rate := 3.0
var clear_swivel_gain := 0.004
## A two-hander's clip (`_clip_swivel`): how deep (m) a sleeve may press into
## the shirt, the most its elbows are swung (radians) and how fast (a second).
var clip_swivel_slack := 0.025
var clip_swivel_most := 0.75
var clip_swivel_rate := 8.0
## Held, only once it has been clear this long, seconds: longer than half a
## stride, or an arm swinging with the run let go on the clear half and was
## in the chest's side again for a frame on the other.
var clear_swivel_wait := 0.4
## The hand holding a gun lets go sooner: its wrist is turned by the grip, so
## an elbow held out after the carry came across the chest (into a sprint)
## and let in late bent the wrist up to 20 degrees past its range.
var clear_swivel_wait_gun := 0.05
var _swivel_free: Array[float] = [0.0, 0.0]
## How fast a weapon in both hands takes up (and lets go of) the chest's
## lean through a kick (`_keep_clear`), per second.
var kick_ride_rate := 6.0
var _kick_ride := 0.0
## Where the chest stands at the ready, for `_ride`.
var _ride_base := Transform3D.IDENTITY
var _ride_set := false


## `def` is the skin's entry in `Look.SKINS`. `fist_animation` is one where
## the weapon hand is closed around a handle; its finger pose is borrowed.
func setup(def: Dictionary, fist_animation: Animation) -> void:
	grip_bone = skeleton.find_bone(def.get("grip_bone", ""))
	if grip_bone < 0:
		return
	skeleton.skeleton_updated.connect(_hold_shown)
	var arm: Array = def.get("arm", [])
	if arm.size() != 3 or arm.any(func(bone: String) -> bool: return skeleton.find_bone(bone) < 0):
		return
	_wrist = skeleton.find_bone(arm[2])
	var side := String(arm[2]).get_slice(".", 1)
	_clip_fist = [skeleton.find_bone("Index1." + side), skeleton.find_bone("Pinky1." + side),
			skeleton.find_bone("Middle2." + side)]
	if _clip_fist.has(-1):
		_clip_fist = []
	_forearm = skeleton.find_bone(arm[1])
	_upper = skeleton.find_bone(arm[0])
	for bone: String in def.get("spine", []):
		if skeleton.find_bone(bone) >= 0:
			_spine.append(skeleton.find_bone(bone))
	_neck = skeleton.find_bone(def.get("neck", ""))
	var spine: Array = def.get("spine", [])
	_chest = skeleton.find_bone(spine[-1]) if not spine.is_empty() else -1
	for node: Node3D in [_target, _pole, _off_target, _off_pole]:
		add_child(node)
		node.top_level = true

	var turn := Hook.new()
	turn.name = "BodyTurn"
	turn.run = _turn_body
	skeleton.add_child(turn)
	var gun_reach := Hook.new()
	gun_reach.name = "GunReach"
	gun_reach.run = _reach_gun
	skeleton.add_child(gun_reach)
	var girdle_hook := Hook.new()
	girdle_hook.name = "ShoulderGirdle"
	girdle_hook.run = girdle.follow.bind(0)
	skeleton.add_child(girdle_hook)
	var clear := Hook.new()
	clear.name = "ClearReach"
	clear.run = _keep_clear.bind(0)
	skeleton.add_child(clear)
	reach_ik = _two_bone("ArmReach", arm, _target, _pole)
	var place := Hook.new()
	place.name = "PlaceWeapon"
	place.run = _place_weapon
	skeleton.add_child(place)
	var off_arm: Array = def.get("off_arm", [])
	if off_arm.size() == 3 and off_arm.all(func(bone: String) -> bool: return skeleton.find_bone(bone) >= 0):
		var girdle_off := Hook.new()
		girdle_off.name = "OffShoulderGirdle"
		girdle_off.run = girdle.follow.bind(1)
		skeleton.add_child(girdle_off)
		var clear_off := Hook.new()
		clear_off.name = "ClearOffReach"
		clear_off.run = _keep_clear.bind(1)
		skeleton.add_child(clear_off)
		off_ik = _two_bone("OffArmReach", off_arm, _off_target, _off_pole)
		_off_forearm = skeleton.find_bone(off_arm[1])
		_off_wrist = skeleton.find_bone(off_arm[2])
		_off_upper = skeleton.find_bone(off_arm[0])
		var steady := Hook.new()
		steady.name = "SteadyHand"
		steady.run = _turn_off_hand
		skeleton.add_child(steady)
		var face := Hook.new()
		face.name = "WatchFace"
		face.run = _face_watch
		skeleton.add_child(face)
	# Once both arms have reached: each elbow swung round its shoulder-to-
	# wrist line out of the trunk, wherever the reach (or the clip) left it.
	var swivel := Hook.new()
	swivel.name = "ClearSwivel"
	swivel.run = _swivel_clear
	skeleton.add_child(swivel)
	var wrists := Hook.new()
	wrists.name = "EaseWrists"
	wrists.run = _ease_wrists
	skeleton.add_child(wrists)
	var grip := Hook.new()
	grip.name = "Grip"
	grip.run = _close_grip
	skeleton.add_child(grip)
	_learn_fist(fist_animation, arm[2], def.get("off_arm", ["", "", ""])[2])


func _two_bone(ik_name: String, bones: Array, target: Node3D, pole: Node3D) -> TwoBoneIK3D:
	var ik := TwoBoneIK3D.new()
	ik.name = ik_name
	ik.setting_count = 1
	ik.set_root_bone_name(0, bones[0])
	ik.set_middle_bone_name(0, bones[1])
	ik.set_end_bone_name(0, bones[2])
	ik.influence = 0.0
	skeleton.add_child(ik)
	ik.set_target_node(0, ik.get_path_to(target))
	ik.set_pole_node(0, ik.get_path_to(pole))
	return ik


## Learns how the arm is turned when a weapon is held the way its model is
## built to be held: a gun aimed (`aim`), a blade ready (`ready`).
func calibrate(aim: Animation, ready: Animation) -> void:
	if _wrist >= 0 and aim != null:
		_aim_wrist = clip_basis(skeleton, aim, _wrist)
	if _off_wrist >= 0 and aim != null:
		_aim_off_wrist = clip_basis(skeleton, aim, _off_wrist)
	if _forearm >= 0 and ready != null:
		_ready_forearm = clip_basis(skeleton, ready, _forearm)
	_aim_arm_turns.clear()
	if aim != null:
		for track in aim.get_track_count():
			if aim.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var found := skeleton.find_bone(String(aim.track_get_path(track)).get_slice(":", 1))
			if found >= 0 and found in [_upper, _forearm]:
				_aim_arm_turns[found] = aim.rotation_track_interpolate(track, 0.0)


## A bone's turn in skeleton space at the start of `clip`, from its rotation
## tracks (rest where a bone has none).
static func clip_basis(skel: Skeleton3D, clip: Animation, bone: int) -> Basis:
	var turns := {}
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var found := skel.find_bone(String(clip.track_get_path(track)).get_slice(":", 1))
		if found >= 0:
			turns[found] = clip.rotation_track_interpolate(track, 0.0)
	var out := Basis.IDENTITY
	var up := bone
	while up >= 0:
		var local: Basis = Basis(turns[up]) if turns.has(up) else skel.get_bone_rest(up).basis.orthonormalized()
		out = local * out
		up = skel.get_bone_parent(up)
	return out


## The weapon hand's turn in the world when it follows `bone` from how the
## bone sits in `calibrated` (where the weapon faces straight ahead).
func _follow_turn(bone: int, calibrated: Basis) -> Basis:
	var to_world := skeleton.global_basis.orthonormalized()
	var now := skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var ahead := actor.global_basis.orthonormalized()
	return (to_world * now * calibrated.inverse() * to_world.inverse() * ahead).orthonormalized()


## Reads the closed-hand finger pose out of an animation, mirrors it for the
## off hand, and works out which way a handle runs through the fist.
func _learn_fist(animation: Animation, wrist_name: String, off_wrist_name: String) -> void:
	if animation == null:
		return
	var off_wrist := skeleton.find_bone(off_wrist_name)
	for track in animation.get_track_count():
		if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone_name := String(animation.track_get_path(track)).get_slice(":", 1)
		var bone := skeleton.find_bone(bone_name)
		if bone < 0 or not _is_under(bone, _wrist):
			continue
		var closed: Quaternion = animation.rotation_track_interpolate(track, 0.0)
		_fist[bone] = closed
		# The rig is mirrored left to right, so the same curl on the other
		# hand is the same rotation reflected across the body's middle.
		var twin := skeleton.find_bone(bone_name.trim_suffix(".R") + ".L") if bone_name.ends_with(".R") \
				else skeleton.find_bone(bone_name.trim_suffix(".L") + ".R")
		if twin >= 0 and off_wrist >= 0 and _is_under(twin, off_wrist):
			_off_fist[twin] = Quaternion(closed.x, -closed.y, -closed.z, closed.w)
	# A handle lies across the closed fingers, from the little finger's
	# knuckle to the first finger's, with the blade coming out past the thumb.
	var first := _fist_point(["Index2", "Index3"])
	var little := _fist_point(["Pinky2", "Pinky3"])
	if first != Vector3.INF and little != Vector3.INF and first.distance_to(little) > 0.0001:
		_grip_axis = (first - little).normalized()
	var ring := _fist_ring(_fist, _wrist)
	if ring != Vector3.INF:
		_ring_point = ring
	if ring != Vector3.INF and _grip_axis != Vector3.ZERO:
		var index := _fist_point(["Index2", "Index1"])
		_hold_point = ring + _grip_axis * (index - ring).dot(_grip_axis) if index != Vector3.INF else ring
	_own_grip = [_fist, _grip_axis, _ring_point, _hold_point]
	if off_wrist >= 0:
		var off_ring := _fist_ring(_off_fist, off_wrist)
		if off_ring != Vector3.INF:
			_off_hold_point = off_ring
			var knuckle := _fist_point(["Middle1"], _off_fist, off_wrist)
			if knuckle != Vector3.INF and knuckle.length() > 0.001:
				var fingers := knuckle.normalized()
				var palm := (off_ring - knuckle) - fingers * (off_ring - knuckle).dot(fingers)
				if palm.length() > 0.001:
					_off_fingers = fingers
					_off_palm = palm.normalized()


## Closes the weapon hand with the grip fitted to the melee model in it
## (`Look.grip_clip`), or the skin's own fist for anything else. Only the
## weapon hand changes; the off hand keeps its fist. Asked each pose, but
## works only when the model in hand changes.
func _pick_grip() -> void:
	if build == "" or _own_grip.is_empty():
		return
	var melee := actor.get_active_weapon() as MeleeWeapon
	var model: Node = melee.visual.get_node_or_null("Model") if melee != null and melee.visual != null else null
	var id := model.get_instance_id() if model != null else 0
	if id == _grip_model:
		return
	_grip_model = id
	use_grip(str(model.get_meta("grip_clip", "")) if model != null else "")


## Puts the weapon hand's fist to the fitted grip `clip` ("" or one this
## body has none of: the skin's own fist). The handle then runs where it
## was fitted (`Look.grip_line`), not through the own fist's middle.
func use_grip(clip: String) -> void:
	if _own_grip.is_empty():
		return
	_lean_grip = []
	if clip != "" and look != null:
		var lean: String = clip + look.LEAN_GRIP
		if not _fitted.has(lean):
			_fitted[lean] = _learn_grip(look.grip_clip(build, lean), look.grip_line(build, lean))
		_lean_grip = _fitted[lean]
	if clip != "" and not _fitted.has(clip):
		_fitted[clip] = _learn_grip(look.grip_clip(build, clip), look.grip_line(build, clip)) if look != null else []
	var fitted: Array = _fitted.get(clip, [])
	if clip == "" or fitted.is_empty():
		_grip_clip = ""
		_fist = _own_grip[0]
		_grip_axis = _own_grip[1]
		_ring_point = _own_grip[2]
		_hold_point = _own_grip[3]
		return
	_grip_clip = clip
	_fist = fitted[0]
	_grip_axis = fitted[1]
	_ring_point = fitted[2]
	_hold_point = _own_grip[3]


## How far the hand has closed round its handle leaning (`_lean_grip`).
func _leaning() -> float:
	return smoothstep(0.0, 1.0, clip_weight) if clip_lean and not _lean_grip.is_empty() else 0.0


## Which way the handle runs through the weapon hand, out of the thumb's side,
## and where its middle is, in wrist space.
func handle_axis() -> Vector3:
	var lean := _leaning()
	return _grip_axis if lean <= 0.0 else _grip_axis.slerp(_lean_grip[1], lean).normalized()


func handle_middle() -> Variant:
	var lean := _leaning()
	return _ring_point if lean <= 0.0 or _ring_point == null else (_ring_point as Vector3).lerp(_lean_grip[2], lean)


## The fitted grip in use, "" for the skin's own fist.
func grip_in_use() -> String:
	return _grip_clip


## A fitted grip's [fist, axis, ring] in the weapon wrist's space, or []
## when the clip is missing or does not close this hand. Where the handle
## runs comes with the clip (`Look.grip_line`), in a frame built from the
## fitted joints, so it lands the same here as where it was fitted.
func _learn_grip(animation: Animation, line: Array) -> Array:
	if animation == null or line.size() != 2:
		return []
	var fist := {}
	for track in animation.get_track_count():
		if animation.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := skeleton.find_bone(String(animation.track_get_path(track)).get_slice(":", 1))
		if bone >= 0 and _is_under(bone, _wrist):
			fist[bone] = animation.rotation_track_interpolate(track, 0.0)
	var frame := _hand_frame(fist)
	if frame.is_empty():
		return []
	var width: float = frame[1]
	var axes := Basis(frame[2], frame[3], frame[4])
	var middle: Vector3 = frame[0] + axes * (line[0] as Vector3) * width
	var along := (axes * (line[1] as Vector3)).normalized()
	return [fist, along, middle]


## The hand's frame a fitted grip's handle line is kept in
## (`tools/blender/make_grips.py` `hand_frame`), in the weapon wrist's space:
## [origin, hand width, x, y, z]. Origin the middle finger's knuckle, x from
## the little finger's knuckle to the first finger's, y out along the middle
## finger (closed as `fist` has it), z across them; [] without the joints.
func _hand_frame(fist: Dictionary) -> Array:
	var knuckle := _fist_point(["Middle1"], fist, _wrist)
	var first := _fist_point(["Index1"], fist, _wrist)
	var little := _fist_point(["Pinky1"], fist, _wrist)
	var out := _fist_point(["Middle2"], fist, _wrist)
	if Vector3.INF in [knuckle, first, little, out]:
		return []
	var width := first.distance_to(little)
	if width < 0.0001:
		return []
	var x := (first - little) / width
	var y := (out - knuckle) - x * (out - knuckle).dot(x)
	if y.length() < 0.0001:
		return []
	y = y.normalized()
	return [knuckle, width, x, y, x.cross(y)]


## The middle of a closed fist's ring of fingers, in wrist space: the
## middle finger's three joints, closed.
func _fist_ring(fist: Dictionary, wrist: int) -> Vector3:
	var sum := Vector3.ZERO
	var found := 0
	for joint: String in ["Middle1", "Middle2", "Middle3"]:
		var at := _fist_point([joint], fist, wrist)
		if at != Vector3.INF:
			sum += at
			found += 1
	return sum / found if found == 3 else Vector3.INF


func _is_under(bone: int, ancestor: int) -> bool:
	var up := skeleton.get_bone_parent(bone)
	while up >= 0:
		if up == ancestor:
			return true
		up = skeleton.get_bone_parent(up)
	return false


## Where a finger joint sits in wrist space when the fist is closed. Tries
## each name in turn, since not every rig has every joint.
func _fist_point(names: Array, fist: Dictionary = {}, wrist := -1) -> Vector3:
	if fist.is_empty():
		fist = _fist
		wrist = _wrist
	for bone: int in fist:
		var bone_name := skeleton.get_bone_name(bone)
		if not names.any(func(n: String) -> bool: return bone_name.begins_with(n)):
			continue
		var at := Transform3D.IDENTITY
		var up := bone
		while up >= 0 and up != wrist:
			var local := skeleton.get_bone_rest(up)
			if fist.has(up):
				local.basis = Basis(fist[up]).scaled(local.basis.get_scale())
			at = local * at
			up = skeleton.get_bone_parent(up)
		return at.origin
	return Vector3.INF


## The hand offset the current melee state asks for, or null when the
## animation should have the arm. The same offset moves the first-person hand.
func arm_reach(melee: MeleeWeapon) -> Variant:
	return _pose().arm_reach(melee)


## The shoulder turn and lean that go with `arm_reach`.
func body_turn(melee: MeleeWeapon) -> Vector2:
	return _pose().body_turn(melee)


## True while the clip has the whole body and the arms are left to it: dead,
## or rolling (`ActionPose.rolling`).
func _let_go() -> bool:
	return actor.is_dead or _pose().rolling()


func _pose() -> ActionPose:
	if pose == null or not is_instance_valid(pose):
		pose = ActionPose.of(actor)
	return pose


## Places the reach targets and eases the holds for a pose `delta` after the
## last one. Only the body's skin steps the arm, with each of its poses (a
## far body is posed every few frames, `ActorSkin.detail_step`), so the holds
## ease by the time since the last pose and nothing is placed for a frame
## the skeleton is not posed in.
func step(delta: float) -> void:
	if reach_ik == null or actor == null or not is_instance_valid(actor):
		return
	var shared := _pose()
	shared.advance(delta)
	side_weight = 0.0
	_steady_dt += delta
	_clear_dt = delta
	if clip_weight <= 0.0:
		_shoulder_turn = 0.0
	girdle.step(delta)
	_step_flinch(delta)
	var swinging := actor.get_active_weapon() as MeleeWeapon
	var arc := swinging.swing_arc() if swinging != null else -1.0
	# 1 through the cut (the swing's lead in to well past the hit), easing
	# off either side.
	_cutting = smoothstep(0.0, 0.15, arc) * (1.0 - smoothstep(0.8, 0.95, arc)) if arc >= 0.0 else 0.0
	# In a fight (an attack wound up, swung or recovered from, and a
	# moment after) the arm keeps clear at the cut's quick pace; only held
	# at rest does it take the slower held rates (`_quick`).
	var busy := swinging != null and (swinging.is_busy() or arc >= 0.0)
	var blow := swinging != null and (swinging.is_winding_up() or arc >= 0.0)
	_haft_ease = move_toward(_haft_ease, 1.0 if blow else 0.0, delta * (haft_ease_rate if blow else haft_ease_back))
	_fight_left = fight_linger if busy else maxf(_fight_left - delta, 0.0)
	_hip_dt += delta
	_off_slide_dt += delta
	_head_clear_dt += delta
	var melee := actor.get_active_weapon() as MeleeWeapon
	var holding := melee != null and melee.visual != null and not _let_go()
	var reaching := holding and shared.reach_weight > 0.0
	if not holding:
		_turns_over = false
	var reversed := holding and shared.ready_reversed(melee)
	if reversed != _reversed:
		_turns_over = true
		_reversed = reversed
		_followed = 0.0
		_fist_from = _fist_way
	_followed = move_toward(_followed, 1.0, delta / maxf(turn_over_time, 0.001))
	_weight = shared.reach_weight if holding else move_toward(_weight, 0.0, delta * 9.0)
	_grip_weight = move_toward(_grip_weight, 1.0 if holding else 0.0, delta * 8.0)
	# A katana's two hands are its hilt grip below, not the carry.
	var two_handed: bool = holding and look.is_carried(melee)
	_off_weight = move_toward(_off_weight, 1.0 if two_handed else 0.0, delta * 8.0)
	var off_hold := shared.ready_off(melee) if holding else ""
	# An empty off hand stays up as a guard through attacks and guards too,
	# as a fighter's does (it used to drop to the side on every swing).
	_guard = move_toward(_guard, 1.0 if off_hold == "guard" and not free_hand else 0.0, delta * 8.0)
	# A katana's cuts keep the off hand on the handle all the way through
	# (`ActionPose.cut_grip`); held ready it is there too.
	var hilt_to := maxf(shared.held_ready if off_hold == "hilt" else 0.0, shared.cut_grip if holding else 0.0)
	# A two-handed katana never lets go: the off hand stays on the hilt.
	if holding and look.is_two_handed(melee):
		hilt_to = 1.0
	_hilt = hilt_to if not two_handed else move_toward(_hilt, 0.0, delta * 8.0)
	_carry = move_toward(_carry, 1.0 if two_handed else 0.0, delta * 6.0)
	if reaching:
		# The technique says exactly where the hand goes (`ActionPose.techniques`);
		# the blade's own greybox shift is taken back out in `hold_weapon`.
		_reach = shared.reach
	_turn = shared.turn if holding else _turn.lerp(Vector2.ZERO, 1.0 - exp(-26.0 * delta))
	if shared.toy_throw_t >= 0.0:
		_turn = shared.toy_turn()
	var gun := actor.get_active_weapon() as Gun
	_check_wall(gun, shared, delta)
	reload_motion.check = shared.inspect_check(gun) if not _let_go() else -1.0
	gun_action.check = reload_motion.check
	reload_motion.step(gun if not _let_go() else null, delta)
	if reload_motion.check >= 0.0:
		# Broken off, the hand lets go as the gun goes back.
		reload_motion.weight *= shared.inspect
	gun_action.step(gun if not _let_go() else null, ReloadMotion.progress(gun), delta)
	_gun_weight = maxf(shared.reload, shared.inspect_for("gun")) if gun != null and gun.visual != null \
			and gun.visual.visible and not _let_go() else 0.0
	# The watch takes the left hand off any two-handed hold while it is up.
	_watch = shared.watch if not _let_go() else 0.0
	var relic := shared.relic if not _let_go() else 0.0
	_relic = 1.0 if relic > _watch else (relic / _watch if _watch > 0.0 else 0.0)
	_relic_curl = relic
	_watch = maxf(_watch, relic)
	_helm = ActionPose.helmet_hand(shared.helmet) if not _let_go() else 0.0
	_ads = shared.ads if gun != null and gun.visual != null and gun.visual.visible \
			and not _let_go() and override_weight <= 0.001 else 0.0
	if _ads <= 0.0:
		_ads_fix = Vector3.ZERO
	var raised := 0.0
	_gun_carry = 0.0
	if gun != null and gun.visual != null and gun.visual.visible and not _let_go() and override_weight <= 0.001:
		# Lowered out of a fight (standing at ease), it is held at the low
		# ready in both hands as on the move, not hung from one hand by the
		# clip (which ran the gun through the arm).
		_gun_carry = maxf(shared.carry, shared.low) if _weight <= 0.001 else 0.0
		# Only what is lowered and not carried hangs from one hand. Coming up
		# from the carry both fade at once, and taken apart they let the off
		# hand roll off its hold half way (the thumb sank into the pump).
		raised = (1.0 - maxf(shared.low - _gun_carry, 0.0)) * (1.0 - shared.reload)
		raised = lerpf(raised, shared.carry_support(gun), _gun_carry)
		# Looked over, the off hand is on it as the look says.
		raised = lerpf(raised, shared.inspect_off_hand(), shared.inspect_for("gun"))
	# Held lowered at the side, the gun is in the gun hand alone.
	_support = maxf(_ads, raised) * (1.0 - shared.side)
	var in_hand := gun != null and gun.visual != null and gun.visual.visible and not _let_go()
	_gun_fist = move_toward(_gun_fist, 1.0 if in_hand else 0.0, delta * 8.0)
	# Held up at the hip the body blades part way into the aiming stance, so
	# the off shoulder comes forward and the off hand reaches the fore end.
	var hip_up := 0.0
	if gun != null and gun.visual != null and gun.visual.visible and not _let_go() and override_weight <= 0.001 \
			and _weight <= 0.001:
		hip_up = (1.0 - shared.low) * (1.0 - shared.reload) * (1.0 - shared.inspect_for("gun")) * (1.0 - _gun_carry) \
				* (1.0 - shared.side)
	# Carried at a low ready in both hands it blades a little too; at port in
	# a sprint the gun is across the chest and the shoulders stay square.
	var carried_low := 0.0
	if gun != null and not gun.is_sidearm:
		# On the move only: stood at ease the body stays square.
		carried_low = minf(_gun_carry, shared.carry) * (1.0 - shared.sprint) * shared.carry_stance_share
	var stance := maxf(maxf(_ads, hip_up * shared.hip_stance_share), carried_low)
	_ads_turn = shared.ads_stance(gun) * stance if stance > 0.0 else Vector2.ZERO
	var weld := _ads if _ads > 0.0 and shared.cheeks(gun) else 0.0
	cheek = shared.cheek_long * weld
	cheek_eye = shared.cheek_eye * weld
	# The head bends to what is looked over.
	if weld <= 0.0:
		cheek = Vector2(0.0, shared.inspect_nod * shared.inspect)
	# Bulky armor stands proud of the upper chest: the eyes come forward over
	# it on the stock, so its plates stay under the sights' view.
	cheek_eye += Vector3(0.0, 0.0, -ads_forward()) * _ads

	reach_ik.influence = _weight
	var aim := Basis(Vector3.RIGHT, actor.cmd.pitch)
	_target.global_position = actor.global_transform * _clear_of_face(Actor.HAND_REST + aim * _reach, aim)
	# At rest a two-handed weapon is carried across the body; an attack or
	# guard takes the hand from there.
	var carried := _carry * (1.0 - _weight)
	if carried > 0.0:
		var carry := actor.global_transform * (carry_point + shared.sag_offset())
		_target.global_position = carry if _weight <= 0.0 else _target.global_position.lerp(carry, carried)
		reach_ik.influence = minf(_weight + carried, 1.0)
	if override_weight > 0.001:
		# Reaching for a holster takes the hand over from any hold or guard.
		var holster := actor.global_transform * override_point
		var held_by := reach_ik.influence
		_target.global_position = holster if held_by <= 0.0 else _target.global_position.lerp(holster, override_weight)
		reach_ik.influence = maxf(held_by, override_weight)
	# Cocked for a windup the elbow rides high; thrown through, it drops.
	var rest_elbow := elbow.lerp(gun_elbow, _gun_fist) if gun != null else elbow
	_pole.global_position = actor.global_transform * (elbow.lerp(shared.elbow_pole(), _weight) if holding else rest_elbow)
	if shared.toy > 0.0 and not _let_go():
		# A toy vehicle held up or thrown: the hand follows the shared throw,
		# taking over from any hold, and the elbow rides up as it cocks.
		var toy_spot := actor.global_transform * shared.toy_hand_point()
		var held_by := reach_ik.influence
		_target.global_position = toy_spot if held_by <= 0.0 else _target.global_position.lerp(toy_spot, shared.toy)
		reach_ik.influence = maxf(held_by, shared.toy)
		_pole.global_position = _pole.global_position.lerp(actor.global_transform * shared.toy_elbow, shared.toy_elbow_raise())
	# Looking over a toy vehicle held up: the hand brings it in front of
	# the chest, and the wrist turns it (`_inspect_wrist`).
	var hand_look := shared.inspect_for("hand")
	if hand_look > 0.0 and _weight <= 0.001 and override_weight <= 0.001:
		_target.global_position = _target.global_position.lerp(shared.inspect_point(), hand_look)
		reach_ik.influence = maxf(reach_ik.influence, hand_look)
	# Both hands lift the helmet off the head (and set it back on): with
	# nothing in it, the weapon hand comes up to its right side too and lets
	# go as the helmet comes down (`ActionPose.helmet_both`).
	var both := ActionPose.helmet_both(shared.helmet) if actor.get_active_weapon() == null \
			and actor.vehicle == null and not _let_go() and shared.toy <= 0.0 else 0.0
	if both > 0.0:
		var skin := get_parent()
		var grip: Variant = skin.helmet_reach(1.0, both) if skin != null and skin.has_method("helmet_reach") else null
		if grip != null:
			# The hand follows its reach up (`ActorSkin.helmet_reach`) under
			# a quickly full hold, so the arm never swings out sideways as a
			# half-blended pose would.
			var on := minf(both * HELMET_TAKE_UP, 1.0)
			var held_by := reach_ik.influence
			_target.global_position = grip if held_by <= 0.0 else _target.global_position.lerp(grip as Vector3, on)
			reach_ik.influence = maxf(held_by, on)
			var up := Vector3(-helmet_elbow_up.x, helmet_elbow_up.y, helmet_elbow_up.z)
			_pole.global_position = _pole.global_position.lerp(actor.global_transform * up, both)
	if off_ik:
		var held := maxf(maxf(maxf(maxf(maxf(_off_weight, _support), _guard), _hilt), reload_motion.weight) * (1.0 - _watch), _watch)
		var helm_on := minf(_helm * HELMET_TAKE_UP, 1.0)
		off_ik.influence = maxf(held * (1.0 - helm_on), helm_on)
		var off_pole := off_elbow.lerp(ads_off_elbow, _support) if _off_weight <= 0.0 else off_elbow
		off_pole = off_pole.lerp(watch_elbow.lerp(relic_elbow, _relic), _watch)
		if _helm > 0.0:
			var down := ActionPose.helmet_carry(shared.helmet)
			off_pole = off_pole.lerp(helmet_elbow_up.lerp(helmet_elbow_down, down), _helm)
		_off_pole.global_position = actor.global_transform * off_pole
		if _watch > 0.0 or _helm > 0.0:
			_off_target.global_position = _off_goal(watch_point() if _watch > 0.0 else _off_target.global_position)


## Where the raised watch's wrist goes, in the world: below and ahead of
## the model's eyes (`ActorSkin.eye_point`, steadied on the move, down with
## a crouch, ahead with a run's lean) along the aim, so you look straight
## at it however the body is carried.
func watch_point() -> Vector3:
	var pitch := clampf(actor.cmd.pitch, watch_pitch.x, watch_pitch.y)
	var aim := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, pitch)
	var skin := get_parent()
	var eye: Variant = skin.eye_point(aim) if skin != null and skin.has_method("eye_point") else null
	if eye == null:
		eye = actor.get_eye_position()
	return (eye as Vector3) + aim * watch_from_eyes.lerp(relic_from_eyes, _relic)


## Where the off hand goes, given where it would go otherwise (`at`):
## taking the helmet off or putting it on, it goes to the helmet's side
## (`ActorSkin.helmet_grip`) instead, as far as it is on it.
func _off_goal(at: Vector3) -> Vector3:
	if _helm <= 0.0:
		return at
	var skin := get_parent()
	var grip: Variant = skin.helmet_reach(-1.0, _helm) if skin != null and skin.has_method("helmet_reach") else null
	return at if grip == null else at.lerp(grip as Vector3, minf(_helm * HELMET_TAKE_UP, 1.0))


## Once the off arm has reached for the watch: roll the forearm so the watch
## face looks back at the eyes, and keep the hand straight on from it. The
## pose is only shown; nothing reads it back.
func _face_watch() -> void:
	if _watch <= 0.0 or _off_forearm < 0 or _off_wrist < 0:
		return
	var to_skeleton := skeleton.global_transform.affine_inverse()
	var eye := to_skeleton * actor.get_eye_position()
	var fore := skeleton.get_bone_global_pose(_off_forearm)
	var wrist := skeleton.get_bone_global_pose(_off_wrist)
	var along := (wrist.origin - fore.origin).normalized()
	if along == Vector3.ZERO:
		return
	# The hand as it sits straight on from the forearm (its rest turn).
	var rest := skeleton.get_bone_rest(_off_wrist).basis.orthonormalized()
	# The forearm rolls about its own length to turn the face to the eyes.
	# The watch's face, or for a relic the palm, the other side.
	var face_axis := Hud.Wrist.FACE_AXIS * (-1.0 if _relic > 0.5 else 1.0)
	var face_now := (fore.basis.orthonormalized() * rest * face_axis).normalized()
	var to_eye := eye - wrist.origin
	to_eye -= along * to_eye.dot(along)
	face_now -= along * face_now.dot(along)
	if to_eye.length() > 0.001 and face_now.length() > 0.001:
		var roll := face_now.signed_angle_to(to_eye, along) * _watch
		fore.basis = Basis(along, roll) * fore.basis
		skeleton.set_bone_global_pose(_off_forearm, fore)
	var straight := fore.basis.orthonormalized() * rest
	var hand := wrist.basis.orthonormalized().slerp(straight, _watch)
	skeleton.set_bone_global_pose(_off_wrist, Transform3D(hand, skeleton.get_bone_global_pose(_off_wrist).origin))


## The elbows' ways (`gun_elbow`, `ads_off_elbow`) are set for a body stood
## up. Crouched or sliding, the shoulders come down past them, and an arm on
## a gun reached toward a spot over its shoulder with the elbow winged out
## and up (Caleb did not like how it looked): the ways come down with the
## chest, so the elbows hang under the gun as they do standing.
func _lower_elbows() -> void:
	if _chest < 0 or not actor.get_active_weapon() is Gun:
		return
	var up := actor.global_basis.y.normalized()
	var rest := (skeleton.global_transform * skeleton.get_bone_global_rest(_chest).origin - actor.global_position).dot(up)
	var now := (skeleton.global_transform * skeleton.get_bone_global_pose(_chest).origin - actor.global_position).dot(up)
	# (Not up at the eye, where the arms are the aim's own.)
	var drop := maxf(rest - now - elbow_drop_from, 0.0) * (1.0 - _ads)
	var tuck := actor.crouch * (1.0 - _ads)
	drop += elbow_crouch_down * tuck
	var side := actor.global_basis.x.normalized()
	for pole: Node3D in [_pole, _off_pole]:
		if pole == _off_pole and (_watch > 0.0 or _helm > 0.0):
			continue
		var out := (pole.global_position - actor.global_position).dot(side)
		pole.global_position -= up * drop + side * out * elbow_crouch_in * tuck


## Before the arm reaches: during a reload, move the gun hand from where the
## animation holds it by the shared reload offset; aiming down sights, move
## it so the gun's sight comes up onto the line of the eyes.
func _reach_gun() -> void:
	_lower_elbows()
	var gun := actor.get_active_weapon() as Gun
	var in_hand := gun != null and gun.visual != null and gun.visual.visible and not _let_go() and _wrist >= 0
	if in_hand:
		_hold_at_hip()
	else:
		_hip_samples.clear()
		_hip_seen = 0.0
		_hip_weight = 0.0
	if _gun_carry > 0.0 and _wrist >= 0 and _weight <= 0.001:
		_reach_carry()
		_steady_carry_twist()
	if _ads > 0.0 and _wrist >= 0 and _weight <= 0.001:
		_reach_sight()
		return
	if _gun_carry > 0.0 and _wrist >= 0 and _weight <= 0.001:
		# Blending out of carry into a reload: follow the reload target so
		# releasing carry never snaps the hand to reload_point in one frame.
		if pose.reload > 0.0:
			_target.global_position = _target.global_position.lerp(pose.reload_point(), pose.reload)
		# Coming out of the carry into a look over.
		if pose.inspect_for("gun") > 0.0:
			_target.global_position = _target.global_position.lerp(pose.inspect_point(), pose.inspect_for("gun"))
		return
	if _wrist < 0 or override_weight > 0.001 or _weight > 0.001:
		return
	if _gun_weight <= 0.0:
		# Held up at the hip: the clip's hold with the stride taken out.
		if in_hand and _hip_weight > 0.0:
			_target.global_position = _hip_wrist
			reach_ik.influence = 1.0
		return
	var wrist := _hip_wrist
	var aim := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch)
	_target.global_position = wrist + aim * pose.gun_offset().origin
	if pose.reload > 0.0:
		_target.global_position = _target.global_position.lerp(pose.reload_point(), pose.reload)
	var looking := pose.inspect_for("gun")
	if looking > 0.0:
		_target.global_position = _target.global_position.lerp(pose.inspect_point(), looking)
	reach_ik.influence = 1.0


## Carrying a gun on the move: the wrist goes where the carry puts it
## (`ActionPose.carry_point`, from the chest), eased in by `_gun_carry`, and
## the gun's turn for this frame is worked out for `hold_weapon`.
func _reach_carry() -> void:
	var gun := actor.get_active_weapon() as Gun
	if gun == null:
		return
	var frame := _body_frame
	# Placed in the upright body's frame: the head stays up through a run's
	# lean, so the gun keeps its place in the view (leaned with the chest,
	# "under the eyes" swung back toward the hips).
	var upright := actor.global_basis.orthonormalized()
	_carry_wrist = _hip_wrist.lerp(_carry_anchor(upright) + upright * (_pose().carry_point(gun) + _reach_pull + _head_clear), _gun_carry)
	_carry_basis = (frame.basis * ActionPose.turn_basis(_pose().carry_turn(gun))).orthonormalized()
	_lean_carry(upright, gun)
	if _behind_someone():
		# A passenger carries it muzzle up, clear of the rider in front.
		_carry_basis = (Basis(upright.x, pillion_carry_raise) * _carry_basis).orthonormalized()
		_carry_wrist += upright * pillion_carry_back * _gun_carry
	_target.global_position = _carry_wrist
	reach_ik.influence = 1.0


## Turns the carry with the run's lean (`Locomotion.jog_lean`) about the
## lower back, `carry_lean_share` of it, so the arms keep their lie to the
## leaning chest (carried upright, the shoulders came forward over the
## hands and the upper arms' plates sank into the chest's sides,
## `--hold-clip-only`). The same in every view.
func _lean_carry(upright: Basis, gun: Gun) -> void:
	var skin := get_parent()
	var loco: Node = skin.get("locomotion") if skin != null else null
	var lean: float = loco.get("_run_lean") if loco != null else 0.0
	if lean <= 0.001 or carry_lean_share <= 0.0 or loco.get("_spine").is_empty():
		return
	var base: int = loco.get("_spine")[0]
	var pivot := skeleton.global_transform * skeleton.get_bone_global_pose(base).origin
	# A sidearm or a heavy weapon follows only a jog's lean: tipped a
	# sprint's whole way, held in one hand or low at the hips, it left the
	# first-person frame. A long gun follows it all, or the upper arms'
	# plates come back into the chest's sides.
	if gun.is_sidearm or _pose().is_heavy_gun(gun):
		lean = minf(lean, loco.get("jog_lean"))
	var turn := Basis(upright.x.normalized(), -lean * carry_lean_share * _gun_carry)
	_carry_wrist = pivot + turn * (_carry_wrist - pivot)
	_carry_basis = (turn * _carry_basis).orthonormalized()


## Before the carry's reach: the gun arm starts from the aim clip's arm,
## `_gun_carry` of the way. The reach sets where the elbow goes but keeps
## the roll the bones came in with, so reached from the gait clip's arm
## swing the forearm turned over and back each stride (a shotgun's 0.3
## rad a frame in a strafe, `hold_steady_tests.gd`).
func _steady_carry_twist() -> void:
	for bone: int in _aim_arm_turns:
		var held: Quaternion = _aim_arm_turns[bone]
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(held, _gun_carry))


## True for a passenger on a seat of their own (not a gunner's seat, whose
## gun is the seat's): someone may sit in front of them.
func _behind_someone() -> bool:
	var ride: Node3D = actor.vehicle
	if ride == null or not ride.has_method("seat_of"):
		return false
	var seat: int = ride.call("seat_of", actor)
	var seats: Array = ride.get("seats")
	return seat >= 0 and seat < seats.size() and not (seats[seat] as Dictionary).has("gun")


## The frame a carried gun is placed in: the actor's, riding the chest. Its
## origin moves with the chest (the run's bounce, a sprint's lean, a slide's
## drop) and it tips forward and back with `ActionPose.carry_body_follow` of
## the chest's lean, so a point given in the actor's frame at chest height
## stays at the same place on the body. The chest's twist with each stride is
## left out: a gun held in both hands stays steady on the line of the run;
## and the arms take up most of its bounce (`carry_steady`).
func carry_frame() -> Transform3D:
	var body := actor.global_transform.orthonormalized()
	if _spine.is_empty():
		return body
	var chest := _spine[_spine.size() - 1]
	var to_world := skeleton.global_transform
	var now := skeleton.get_bone_global_pose(chest)
	var rest := skeleton.get_bone_global_rest(chest)
	var to_actor := body.basis.inverse() * to_world.basis.orthonormalized()
	var up_skeleton := (to_actor.inverse() * Vector3.UP).normalized()
	var bone_up := rest.basis.orthonormalized().inverse() * up_skeleton
	var up := (to_actor * (now.basis.orthonormalized() * bone_up)).normalized()
	var lean := atan2(-up.z, maxf(up.y, 0.05))
	# The chest rocks fore and aft with each stride as well as bouncing;
	# the gun takes the steadied lean, or its muzzle would nod every step.
	if not is_finite(_steady_lean) or absf(_steady_lean - lean) > 1.0:
		_steady_lean = lean
	else:
		_steady_lean = lerpf(_steady_lean, lean, 1.0 - exp(-_steady_dt / maxf(carry_steady_time, 0.01)))
	_steady_dt = 0.0
	lean = lerpf(lean, _steady_lean, carry_steady)
	var basis := body.basis * Basis(Vector3.RIGHT, -lean * _pose().carry_body_follow)
	var chest_rest := body.affine_inverse() * (to_world * rest.origin)
	var skin := get_parent()
	var steadied: Vector3 = skin.eye_steadying() if skin != null and skin.has_method("eye_steadying") else Vector3.ZERO
	return Transform3D(basis, to_world * now.origin - basis * chest_rest + steadied * carry_steady)


## Where a gun held up at the hip has its wrist this frame (`_hip_wrist`).
## The gun is the anchor and the hands follow it, as in true first-person
## shooters: the wrist goes to a spot set from the eyes along the aim
## (`ActionPose.hip_from_eyes`), so the gun is up in the lower part of the
## view, pointed where it shoots, close enough in for the off hand to reach
## its fore end, and the stride's swing never reaches it (the eyes are
## steadied). The new body's arms are shorter than the clip's reach, so the
## clip's own hold left the off hand short of the gun (Caleb's gun handling
## pass). A gun braced at the hip (`ActionPose.shoulders_never`) is held the
## same way, lower (`ActionPose.hip_from_eyes_braced`). A gun held on a
## vehicle keeps the clip's hold, averaged over the last stride.
func _hold_at_hip() -> void:
	_body_frame = carry_frame()
	_hip_raw = skeleton.global_transform * skeleton.get_bone_global_pose(_wrist).origin
	var dt := _hip_dt
	_hip_dt = 0.0
	var gun := actor.get_active_weapon() as Gun
	var shared := _pose()
	if gun != null and actor.vehicle == null:
		_hip_samples.clear()
		_hip_seen = 0.0
		_hip_weight = (1.0 - shared.low) if _weight <= 0.001 else 0.0
		_hip_wrist = _hip_raw.lerp(hip_point(gun), _hip_weight) if _hip_weight > 0.0 else _hip_raw
		return
	_average_clip_wrist(dt)


## Whether a wall stands in front of the muzzle of a gun held up at the hip,
## eased into `ActionPose.blocked`. One ray from the eyes along the aim, as
## long as the eyes' reach to the muzzle, every other pose step, and only
## while a gun is up out of the sights; the world only, never bodies.
func _check_wall(gun: Gun, shared: ActionPose, delta: float) -> void:
	var up := gun != null and gun.visual != null and gun.visual.visible and not _let_go() \
			and shared.low < 0.5 and shared.carry < 0.5 and shared.ads < 0.5 and is_inside_tree()
	_wall_steps += 1
	if not up:
		_wall_want = 0.0
	elif _wall_steps % 2 == 0:
		var box := ActionPose.model_box(gun)
		var reach := shared.hip_from_eyes(gun).length() + box.size.z * 0.9
		var from := actor.get_eye_position()
		var aim := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch) * Vector3.FORWARD
		var query := PhysicsRayQueryParameters3D.create(from, from + aim * reach, Actor.LAYER_WORLD)
		query.exclude = [actor.get_rid()]
		var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
		_wall_want = 0.0 if hit.is_empty() else clampf((reach - from.distance_to(hit.position)) / maxf(box.size.z * 0.6, 0.1), 0.0, 1.0)
	shared.blocked = move_toward(shared.blocked, _wall_want, delta * shared.wall_rate)


## Where the gun hand's wrist goes to hold `gun` up at the hip (global): from
## the model's eyes along the aim, its pitch clamped to `ActionPose.hip_pitch`
## so a look straight up or down does not throw the arm out of reach.
func hip_point(gun: Gun) -> Vector3:
	var shared := _pose()
	var pitch := clampf(actor.cmd.pitch, shared.hip_pitch.x, shared.hip_pitch.y)
	var aim := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, pitch)
	var body := actor.global_basis.orthonormalized()
	var drawn_in := Vector3(0.0, shared.wall_raise, shared.wall_back) * shared.blocked
	var moving := shared.lean_offset() * shared.hip_lean_share + shared.carry_bob() * shared.hip_bob_share
	return _eyes_now(aim) + aim * (shared.hip_from_eyes(gun) + drawn_in) + body * (shared.sway + moving + _reach_pull)


## The stride's bob of a gun in the sights (`ActionPose.ads_bob_share`), in
## the world: the hand carries the sight off its spot by this much, and the
## first-person eye rides the sight, so the view bobs gently, not the sights.
func _ads_bob() -> Vector3:
	var shared := _pose()
	return actor.global_basis.orthonormalized() * (shared.carry_bob() * shared.ads_bob_share)


## The clip's wrist in the steadied frame the carry rides (`carry_frame`,
## kept in `_body_frame`), averaged over the last stride, so the body's
## turns, crouches and leans come through and a stride's swing does not.
## Standing, carried or on a vehicle, the clip's own hold is left alone.
func _average_clip_wrist(dt: float) -> void:
	var flat := Vector2(actor.velocity.x, actor.velocity.z).length()
	var holding := flat > 0.6 and actor.vehicle == null and _gun_carry < 0.5 and _weight <= 0.001
	if not holding:
		_hip_samples.clear()
		_hip_seen = 0.0
	elif dt > 0.0:
		_hip_samples.append([_body_frame.affine_inverse() * _hip_raw, dt])
		_hip_seen += dt
		var stride := _stride_time()
		while _hip_samples.size() > 1 and _hip_seen - float(_hip_samples[0][1]) >= stride:
			_hip_seen -= float(_hip_samples[0][1])
			_hip_samples.pop_front()
	var want := smoothstep(0.0, 1.0, clampf(_hip_seen / _stride_time(), 0.0, 1.0)) if holding else 0.0
	_hip_weight = move_toward(_hip_weight, want, dt * 4.0) if want < _hip_weight else want
	if _hip_samples.is_empty() or _hip_weight <= 0.0:
		_hip_wrist = _hip_raw
		return
	var sum := Vector3.ZERO
	var time := 0.0
	for sample: Array in _hip_samples:
		sum += (sample[0] as Vector3) * float(sample[1])
		time += float(sample[1])
	_hip_wrist = _hip_raw.lerp(_body_frame * (sum / maxf(time, 0.0001)), _hip_weight)


## The model's eyes as posed now (`ActorSkin.eye_point`, steadied on the
## move), looking along `look`; the actor's eye spot without a head.
func _eyes_now(look: Basis) -> Vector3:
	var skin := get_parent()
	var eye: Variant = skin.eye_point(look) if skin != null and skin.has_method("eye_point") else null
	return actor.get_eye_position() if eye == null else eye as Vector3


## Where a carry is placed from: level with the eyes, so the gun keeps its
## height in the view, but back in line with the shoulders, which the arms
## reach from (a run's lean and a crouch put the head well ahead of them).
func _carry_anchor(upright: Basis) -> Vector3:
	var eye := _eyes_now(upright)
	if _upper < 0 or _off_upper < 0:
		return eye
	var shoulders := skeleton.global_transform * ((skeleton.get_bone_global_pose(_upper).origin
			+ skeleton.get_bone_global_pose(_off_upper).origin) * 0.5)
	var back := upright.z.normalized()
	return eye + back * (shoulders - eye).dot(back)


## How long one stride of the clip playing takes, in seconds.
func _stride_time() -> float:
	var skin := get_parent()
	var player: AnimationPlayer = skin.get("_player") if skin != null else null
	if player == null or player.current_animation_length <= 0.0:
		return 0.5
	return clampf(player.current_animation_length / maxf(absf(player.get_playing_speed()), 0.1), 0.25, 1.5)


## Aiming down sights: where the hand would put the sight this frame (from
## the animation's grip and the way `hold_weapon` hangs the gun from it), and
## the hand moved by the difference to `sight_target`, eased by `_ads`.
func _reach_sight() -> void:
	var gun := actor.get_active_weapon() as Gun
	if gun == null or gun.visual == null or grip_bone < 0:
		return
	var aimed := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch)
	var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(_wrist).origin
	var grip := skeleton.global_transform * skeleton.get_bone_global_pose(grip_bone).origin
	var sight_now := grip + aimed * (grip_offset + gun.visual.transform * ActionPose.sight_local(gun))
	var hold: Variant = _hold_of(gun)
	if hold != null and _hold_point != null and _aim_wrist != null:
		# The fist on the grip, with the wrist as it will be turned to the
		# aim once the arm has reached.
		var held := _held_wrist(gun)
		var now := skeleton.get_bone_global_pose(_wrist)
		var turned := Basis((now.basis.orthonormalized() * _aim_wrist.orthonormalized().inverse() * held).get_rotation_quaternion() \
				.slerp(_aim_basis(held).get_rotation_quaternion(), _ads))
		var fist := skeleton.global_transform * (Transform3D(turned * Basis.from_scale(now.basis.get_scale()), now.origin) * (_hold_point as Vector3))
		sight_now = fist + aimed * (gun.visual.transform * ActionPose.sight_local(gun) - gun.visual.transform * (hold as Transform3D).origin)
	var fix := actor.global_basis.orthonormalized() * _ads_fix
	_relief_now = _pose().relief_for(gun)
	var reach := wrist + sight_target(gun, aimed) - sight_now + fix + _ads_bob()
	# Out of the arm's reach (a sidearm held well out), the gun comes back
	# toward the eye along the sight line until the arm can hold it.
	if _upper >= 0:
		var shoulder := skeleton.global_transform * skeleton.get_bone_global_pose(_upper).origin
		var elbow := skeleton.global_transform * skeleton.get_bone_global_pose(_forearm).origin
		var length := (shoulder.distance_to(elbow) + elbow.distance_to(wrist)) * ads_reach
		var ahead := -aimed.z
		var d := reach - shoulder
		if d.length() > length:
			var along := d.dot(ahead)
			var back := along - sqrt(maxf(along * along - (d.length_squared() - length * length), 0.0))
			back = clampf(back, 0.0, _relief_now)
			_relief_now -= back
			reach -= ahead * back
	# Both hands hold it: the off arm has to reach round the gun hand on a
	# sidearm, or the fore end of a long gun, so the gun comes back until it
	# can.
	if _off_upper >= 0 and _off_forearm >= 0 and _off_wrist >= 0:
		var shoulder := skeleton.global_transform * skeleton.get_bone_global_pose(_off_upper).origin
		var elbow := skeleton.global_transform * skeleton.get_bone_global_pose(_off_forearm).origin
		var off_wrist := skeleton.global_transform * skeleton.get_bone_global_pose(_off_wrist).origin
		var length := (shoulder.distance_to(elbow) + elbow.distance_to(off_wrist)) * ads_reach
		var ahead := -aimed.z
		var d := reach + ahead * (sidearm_wrap if gun.is_sidearm else long_wrap) - shoulder
		if d.length() > length:
			var along := d.dot(ahead)
			var back := along - sqrt(maxf(along * along - (d.length_squared() - length * length), 0.0))
			back = clampf(back, 0.0, _relief_now)
			_relief_now -= back
			reach -= ahead * back
	_pose().relief_now = _relief_now
	# Out of a carry the gun comes up from where it was carried, and from
	# the hip as steadied as it was held there.
	var from := _carry_wrist if _gun_carry > 0.0 else _hip_wrist
	_target.global_position = from + (reach - from) * _ads
	reach_ik.influence = 1.0


## Where the sight of `gun` goes when it is fully up: on the line out of
## the model's eyes, `_relief_now` in front of them.
func sight_target(gun: Gun, aimed: Basis) -> Vector3:
	var skin := get_parent()
	var eye: Variant = skin.eye_point(aimed) if skin != null and skin.has_method("eye_point") else null
	if eye == null:
		eye = actor.get_eye_position()
	return (eye as Vector3) + aimed * (Vector3(0.0, 0.0, -_relief_now) + _pose().sight_aside(gun))


## Turns the spine toward the attack before the arms reach, so they reach
## from where the shoulders have gone. The neck turns back to keep the eyes
## on the target.
## A blow landing on this body (`flinch`): the chest and head are knocked
## away from it and spring back, so a hit reads on the body struck, not only
## as a flash. View only, the same in every view but never on a body seen
## from inside it (your own view stays yours). `_flinch` is (twist, back,
## tip) in radians, `_flinch_v` its speed.
var flinch_stiffness := 260.0
var flinch_damping := 20.0
## The kick a blow of `strength` 1 gives (twist, back, tip), radians a
## second, and the head's share on top of the chest's.
var flinch_kick := Vector3(4.5, 6.0, 3.0)
var flinch_head := 1.6
var _flinch := Vector3.ZERO
## How far the weapon arm is through a cut (`step`), when it is not eased
## in (`_soft_reach`).
var _cutting := 0.0
## How long the arm stays on the fight's quick pace after an attack ends.
var fight_linger := 0.3
var _fight_left := 0.0


## Whether a gun is held the way this pass brings guns up (kept clear of
## the trunk, the off shoulder forward to the fore end): every gun but the
## power weapons, which keep their earlier hold until their own pass
## (`tests/hold_steady_tests.gd`, `LATER_TAGS`).
func _held_this_pass(gun: Gun) -> bool:
	return gun != null and not ItemDB.has_tag(gun.item_id, "power")


## Whether the arm keeps clear at the quick pace of a fight.
func _quick() -> bool:
	return _cutting > 0.0 or _fight_left > 0.0
var _flinch_v := Vector3.ZERO


## Knocks the body away from a blow travelling `along` (world), harder by
## `strength` (1 a light, about 2 a heavy).
func flinch(along: Vector3, strength: float) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var local := actor.global_basis.orthonormalized().inverse() * along
	var side := signf(local.x) if absf(local.x) > 0.2 else 0.0
	var down := clampf(-local.y, 0.0, 1.0)
	_flinch_v += Vector3(-side * flinch_kick.x, flinch_kick.y * (1.0 - down * 0.5), side * flinch_kick.z + down) * strength


## Steps the flinch's spring in short slices, so a long frame cannot throw
## it off.
func _step_flinch(delta: float) -> void:
	if _flinch == Vector3.ZERO and _flinch_v == Vector3.ZERO:
		return
	var left := minf(delta, 0.25)
	while left > 0.0:
		var dt := minf(left, 1.0 / 120.0)
		left -= dt
		_flinch_v += (-flinch_stiffness * _flinch - flinch_damping * _flinch_v) * dt
		_flinch += _flinch_v * dt
	if _flinch.length() < 0.001 and _flinch_v.length() < 0.01:
		_flinch = Vector3.ZERO
		_flinch_v = Vector3.ZERO


func _turn_body() -> void:
	_keep_for_pose(actor.get_active_weapon() as Gun if actor != null else null)
	var turn := (_turn + _ads_turn) * (1.0 - clip_weight)
	# Out of breath, the chest slumps and heaves (`ActionPose.pant`) under
	# whatever the arms are doing; the head stays up on the foe.
	var pant := _pose().pant() if _grip_weight > 0.0 or _pose().worn > 0.0 else 0.0
	if pant != 0.0 and not _spine.is_empty():
		var frame := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
		for bone in _spine:
			_rotate_bone(bone, Basis(frame * Vector3.RIGHT, pant / _spine.size()))
		if _neck >= 0:
			_rotate_bone(_neck, Basis(frame * Vector3.RIGHT, -pant * 0.8))
	if _flinch != Vector3.ZERO and not _spine.is_empty():
		var into := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
		var each := 1.0 / _spine.size()
		var knock := Basis(into * Vector3.UP, _flinch.x * each) * Basis(into * Vector3.RIGHT, _flinch.y * each) \
				* Basis(into * Vector3.BACK, _flinch.z * each)
		for bone in _spine:
			_rotate_bone(bone, knock)
		if _neck >= 0:
			_rotate_bone(_neck, Basis(into * Vector3.UP, _flinch.x * (flinch_head - 1.0) * 0.5) \
					* Basis(into * Vector3.RIGHT, _flinch.y * (flinch_head - 1.0)))
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	if _neck >= 0 and cheek != Vector2.ZERO:
		var tip := cheek_basis()
		_rotate_bone(_neck, to_skeleton * tip * to_skeleton.inverse())
	if _spine.is_empty() or turn.length_squared() < 0.000001:
		return
	var share := 1.0 / _spine.size()
	var step := Basis(to_skeleton * Vector3.UP, turn.x * share) * Basis(to_skeleton * Vector3.RIGHT, turn.y * share)
	for bone in _spine:
		_rotate_bone(bone, step)
	if _neck >= 0:
		_rotate_bone(_neck, Basis(to_skeleton * Vector3.UP, -turn.x * 0.7) * Basis(to_skeleton * Vector3.RIGHT, -turn.y * 0.5))


## The cheek weld's tip of the head (`cheek`), in the actor's frame: toward
## the gun side, then forward.
func cheek_basis() -> Basis:
	return Basis(Vector3.BACK, -cheek.x) * Basis(Vector3.RIGHT, -cheek.y)


## Rotates a bone in place, in the skeleton's space.
func _rotate_bone(bone: int, by: Basis) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = by * pose.basis
	skeleton.set_bone_global_pose(bone, pose)


## Once the weapon arm has reached: bend the wrist so the grip lines up with
## the blade, put the weapon in the hand, and tell the off hand where the
## handle now is. The actor parks the hand node at its resting spot every
## physics tick, so the weapon has to be placed here, before the off arm
## reaches for it.
func _place_weapon() -> void:
	_pick_grip()
	_off_spot = Vector3.INF
	if _off_weight <= 0.0 and _hilt <= 0.0 and _blade_rest <= 0.0:
		_off_fix = Vector3.ZERO
		_off_laid = Vector3.INF
	_blade_rest = 0.0
	_inspect_wrist()
	_bend_to_grip()
	_turn_to_carry()
	if _support > 0.0:
		_steady_gun()
	_reload_spot = Vector3.INF
	if reload_motion.weight > 0.0:
		_reload_hand()
	else:
		_reload_fix = Vector3.ZERO
	if _grip_weight <= 0.0:
		return
	var melee := actor.get_active_weapon() as MeleeWeapon
	if melee == null or melee.visual == null:
		return
	if _grip_axis != Vector3.ZERO:
		var pose := skeleton.get_bone_global_pose(_wrist)
		var now := (pose.basis.orthonormalized() * _grip_axis).normalized()
		# Toward where the blade is about to be turned (the hand node itself
		# may still be where a physics tick parked it).
		var aimed := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch)
		var turn := _blade_turn(aimed) * melee.visual.transform.basis.orthonormalized()
		var blade := (skeleton.global_basis.orthonormalized().inverse() * turn.y).normalized()
		# A reverse grip: the blade leaves the fist on the little-finger side.
		if _reversed:
			blade = -blade
		var to_actor := actor.global_basis.orthonormalized().inverse() * skeleton.global_basis.orthonormalized()
		if _followed < 1.0 and _fist_from != Vector3.ZERO:
			# Turning over in the fingers: the fist comes round to the new
			# hold from how it was.
			var from := to_actor.inverse() * _fist_from
			blade = Basis(Quaternion.IDENTITY.slerp(Quaternion(from, blade), smoothstep(0.0, 1.0, _followed))) * from
		_fist_way = to_actor * blade
		# First the forearm rolls the fist round toward the blade (it turns
		# far more freely than the wrist bends), then the wrist bends the
		# rest of the way, so a backhand still holds the blade out the way
		# the swing has it rather than wherever the wrist ran out.
		if _forearm >= 0:
			var elbow := skeleton.get_bone_global_pose(_forearm).origin
			var along := pose.origin - elbow
			if along.length() > 0.01:
				along = along.normalized()
				var now_flat := now - along * now.dot(along)
				var want_flat := blade - along * blade.dot(along)
				if now_flat.length() > 0.05 and want_flat.length() > 0.05:
					var wanted := now_flat.normalized().signed_angle_to(want_flat.normalized(), along)
					# Near a half turn either way is as far: keep rolling the
					# way it rolled last frame, or it flips each step.
					if absf(wanted) > PI - roll_keep and signf(wanted) != signf(_last_roll) and _last_roll != 0.0:
						wanted -= signf(wanted) * TAU
					# With the blade nearly along the forearm the roll it asks
					# for is barely defined and can swing half a turn in a
					# frame, throwing the hand across: there the forearm keeps
					# most of the roll it had.
					wanted = lerpf(_last_roll, wanted, smoothstep(0.1, 0.4, want_flat.length()))
					if _turns_over or clip_weight <= 0.0:
						# Turning over in the fist, it never spins round in a frame.
						# Counted from the roll that leaves the fist as it lay: the
						# arm's own turn under it (a run's stride turns the wrist
						# near half round) is answered in full, or the blade swings
						# with it.
						# (A blade that does not turn over is held to it as well:
						# a hammer's head passing the forearm's line at the hit
						# asked for the roll the other way round, and the wrist
						# went over 120 degrees in one frame.)
						var most := (lerpf(roll_rate, cut_roll_rate, _cutting) if _turns_over else swing_roll_rate) * _clear_dt
						var still := _last_roll
						var last_flat := to_actor.inverse() * _last_flat
						last_flat -= along * last_flat.dot(along)
						if last_flat.length() > 0.05:
							still += now_flat.signed_angle_to(last_flat, along)
						wanted = still + clampf(angle_difference(still, wanted), -most, most)
						if absf(wanted) > PI + roll_keep:
							wanted -= signf(wanted) * TAU
					_last_roll = wanted
					_last_flat = to_actor * now_flat
					var roll := clampf(wanted, -forearm_roll_limit, forearm_roll_limit) * _grip_weight
					if absf(roll) > 0.001:
						pose.basis = Basis(along, roll) * pose.basis
						skeleton.set_bone_global_pose(_wrist, pose)
						now = (pose.basis.orthonormalized() * _grip_axis).normalized()
		var bend := Quaternion(now, blade)
		var angle := minf(bend.get_angle(), wrist_limit) * _grip_weight
		if angle > 0.001:
			pose.basis = Basis(bend.get_axis().normalized(), angle) * pose.basis
			skeleton.set_bone_global_pose(_wrist, pose)
	_hold_both(melee)
	hold_weapon()
	# Each model says where on its handle the off hand closes (`Look._fit_hands`);
	# the off arm reaches its wrist so the fist's middle is there.
	var model := melee.visual.get_node_or_null("Model")
	var along: float = model.get_meta("off_grip", off_hand_at) if model != null else off_hand_at
	if _hilt > 0.0 and _off_weight <= 0.0:
		# Held ready in both hands: the off fist under the weapon hand, by the
		# foot of a hilt long enough for both.
		along = along if along < 0.0 else -Look.HAND_WIDTH
	if _clip_both(melee):
		along = lerpf(along, clip_slide, smoothstep(0.0, 1.0, clip_weight))
	var handle := melee.visual.global_transform * Vector3(0.0, along, 0.0)
	# Out of the off arm's reach (a long haft hanging at the side), the hand
	# slides up the handle toward the weapon hand until it can hold it.
	if _off_upper >= 0 and _off_forearm >= 0 and absf(along) > Look.HAND_WIDTH * 0.8:
		var shoulder := skeleton.global_transform * skeleton.get_bone_global_pose(_off_upper).origin
		var elbow := skeleton.global_transform * skeleton.get_bone_global_pose(_off_forearm).origin
		var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(_off_wrist).origin
		var length := (shoulder.distance_to(elbow) + elbow.distance_to(wrist)) * ads_reach
		# Toward the weapon hand, along the handle.
		var up := melee.visual.global_basis.y.normalized() * -signf(along)
		var d := handle - shoulder
		if d.length() > length:
			var toward := d.dot(up)
			var slide := -toward - sqrt(maxf(toward * toward - (d.length_squared() - length * length), 0.0))
			handle += up * clampf(slide, 0.0, absf(along) - Look.HAND_WIDTH * 0.8)
	_off_spot = handle
	if _off_hold_point != null and _off_wrist >= 0:
		# From the wrist as it was last laid on this handle. The walk's own arm,
		# swinging under the hold, has the hand turned another way every pose,
		# and followed through that the fist shook to and fro along the grip.
		var fist := skeleton.global_basis * (skeleton.get_bone_global_pose(_off_wrist).basis * (_off_hold_point as Vector3))
		if _off_laid != Vector3.INF:
			fist = melee.visual.global_basis.orthonormalized() * _off_laid
		handle -= fist
		handle += actor.global_basis.orthonormalized() * _off_fix
	if _guard > 0.0:
		handle = handle.lerp(actor.global_transform * _pose().off_guard, _guard)
	handle = _under_blade(melee, handle)
	_off_target.global_position = _off_goal(handle.lerp(watch_point(), _watch))


## A blade looked over is laid along the off hand (`ActionPose.LOOKS`): where
## its wrist goes for the fingers to be under the flat, given where it would
## go otherwise (`at`). A weapon carried by its haft in both hands is not.
func _under_blade(melee: MeleeWeapon, at: Vector3) -> Vector3:
	var shared := _pose()
	_blade_rest = shared.inspect_for("melee") * shared.inspect_off_hand() * (1.0 - _watch) \
			if _off_weight <= 0.0 and _off_wrist >= 0 and _off_fingers != null else 0.0
	if _blade_rest <= 0.0:
		return at
	var along := minf(_blade_end(melee) * blade_rest_share, blade_rest_most)
	var spot := melee.visual.global_transform * Vector3(0.0, along, 0.0) - actor.global_basis.y.normalized() * blade_rest_under
	_off_spot = _off_spot.lerp(spot, _blade_rest) if _off_spot != Vector3.INF else spot
	if _off_hold_point != null:
		spot -= skeleton.global_basis * (_palm_up() * (_off_hold_point as Vector3))
		spot += actor.global_basis.orthonormalized() * _off_fix
	return at.lerp(spot, _blade_rest)


## The off wrist's turn, in the skeleton's space, with the open hand palm up
## under a blade.
func _palm_up() -> Basis:
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	return _off_hand_turn(to_skeleton * blade_rest_fingers, to_skeleton * Vector3.UP)


## How far the blade's point is from the hand, along it (metres).
func _blade_end(melee: MeleeWeapon) -> float:
	if melee.visual.has_meta("blade_end"):
		return melee.visual.get_meta("blade_end")
	var end := 0.0
	var to_visual := melee.visual.global_transform.affine_inverse()
	for node in melee.visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh != null and mesh.visible:
			end = maxf(end, ((to_visual * mesh.global_transform) * mesh.get_aabb()).end.y)
	if melee.visual.has_node("Model"):
		melee.visual.set_meta("blade_end", end)
	return end


## True while a clip holds `melee` in both hands.
func _clip_both(melee: MeleeWeapon) -> bool:
	return clip_weight > 0.0 and melee != null and melee.is_two_handed() and _clip_turns[0] != null and _clip_turns[1] != null


## Turns the wrists the way the clip has them before the weapon is laid in the
## hand and the off hand reaches for its place on it (`clip_hands` would turn
## them after, which moved the handle out of the off fist).
func _hold_both(melee: MeleeWeapon) -> void:
	_both_turns = [null, null]
	_both_hold = null
	if not _clip_both(melee):
		_both_spin = 0.0
		return
	var weight := smoothstep(0.0, 1.0, clip_weight)
	_turn_wrist(_wrist, _clip_turns[0], weight)
	_droop_clip(weight)
	_turn_wrist(_off_wrist, _clip_turns[1], weight)
	for which in 2:
		_both_turns[which] = skeleton.get_bone_global_pose([_wrist, _off_wrist][which]).basis.orthonormalized()
	var hold: Variant = _clip_hold(melee)
	if hold != null:
		_both_hold = _wrist_turn().inverse() * (hold as Basis)


## Which way the weapon wrist is turned, in the world.
func _wrist_turn() -> Basis:
	return skeleton.global_basis.orthonormalized() * skeleton.get_bone_global_pose(_wrist).basis.orthonormalized()


func _turn_wrist(bone: int, to: Basis, weight: float) -> void:
	if bone < 0:
		return
	var pose := skeleton.get_bone_global_pose(bone)
	var scale := pose.basis.get_scale()
	var now := pose.basis.orthonormalized().get_rotation_quaternion()
	pose.basis = Basis(now.slerp(to.get_rotation_quaternion(), weight)).scaled_local(scale)
	skeleton.set_bone_global_pose(bone, pose)


## Through a reload the off hand works the magazine (`reload_motion.gd`):
## its fist goes where the reload's keys say, eased in by its weight.
func _reload_hand() -> void:
	var gun := actor.get_active_weapon() as Gun
	if gun == null or gun.visual == null or off_ik == null or _off_wrist < 0:
		return
	# The gun where the gun hand has it this pose, so the magazine and the
	# hand's keys are read off the gun as it is shown.
	if _support <= 0.0:
		hold_weapon()
	var hold_off := Vector3.ZERO
	if _off_hold_point != null:
		hold_off = skeleton.global_basis * (skeleton.get_bone_global_pose(_off_wrist).basis * (_off_hold_point as Vector3))
	var fore_at := _fore_spot(gun)
	var body := actor.global_basis.orthonormalized()
	var eyes := actor.get_eye_position()
	var at: Variant = reload_motion.hand_point(fore_at, body, eyes)
	if at == null:
		return
	var wrist := (at as Vector3) - hold_off + body * _reload_fix
	var from := _off_target.global_position
	_reload_spot = at
	if reload_motion.check >= 0.0 and _support < 1.0:
		# From a hand hung free (a sidearm looked over) it goes up from where
		# the clip has it, under a quickly full hold, so the arm never swings
		# out as a half-blended pose would. What the reach is measured against
		# is where it should be by now: against the magazine itself, the way
		# still to go was taken for a miss and flung the hand past it.
		var hung := skeleton.global_transform * skeleton.get_bone_global_pose(_off_wrist).origin
		from = hung.lerp(from, _support)
		off_ik.influence = maxf(off_ik.influence, minf(reload_motion.weight * HELMET_TAKE_UP, 1.0) * (1.0 - _watch))
		_reload_spot = (from + hold_off).lerp(at, reload_motion.weight)
		# The hand still hangs in the clip, its fist under the wrist: taken
		# from that, the wrist would go over the magazine, not to it.
		wrist += hold_off * (1.0 - _support)
	_off_target.global_position = from.lerp(wrist, reload_motion.weight)


## Where the off fist holds `gun` as it is drawn now: its fore end, or on a
## sidearm wrapped round the gun hand's fingers from the off side.
func _fore_spot(gun: Gun) -> Vector3:
	var hold: Variant = _hold_of(gun)
	if gun.is_sidearm and hold != null:
		return gun.visual.global_transform * ((hold as Transform3D).origin + _pose().ads_cup)
	if gun.is_sidearm:
		return actor.hand.global_position + actor.hand.global_basis * _pose().ads_cup
	var fore := gun.visual.get_node_or_null("ForeGrip") as Node3D
	if fore == null:
		fore = gun.visual.get_node_or_null("Model/ForeGrip") as Node3D
	if fore != null:
		return fore.global_position
	return gun.visual.global_transform * (ActionPose.sight_local(gun) + ads_fore)


## What the reach left between the off fist and where the reload wants it
## goes onto the next pose's reach, so the hand is on the magazine, the
## shells and the handle it is seen working.
func _settle_reload_hand() -> void:
	if _reload_spot == Vector3.INF or _off_hold_point == null or _off_wrist < 0 or _watch > 0.0:
		return
	var fist := skeleton.global_transform * (skeleton.get_bone_global_pose(_off_wrist) * (_off_hold_point as Vector3))
	var miss := actor.global_basis.orthonormalized().inverse() * (_reload_spot - fist)
	_reload_fix = (_reload_fix + miss * 0.5 * reload_motion.weight).limit_length(0.25)


## Looking over what is in the hand (`ActionPose.inspect`): once the arm
## has reached, the wrist turns the way the item is turned, so the hand
## turns it rather than the item turning in a still hand. A gun's fist stays
## round its grip as it does aimed (`_held_wrist`); a blade's wrist is laid to
## the blade with every other hold.
func _inspect_wrist() -> void:
	var shared := _pose()
	var what := shared.inspecting() if _wrist >= 0 else ""
	if what == "" or what == "melee":
		return
	var aimed := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch)
	var gun := actor.get_active_weapon() as Gun
	if what == "gun" and _aim_wrist != null and gun != null and gun.visual != null:
		_turn_wrist(_wrist, _turned_basis(aimed * shared.inspect_basis(), _held_wrist(gun)), shared.inspect)
		return
	var world := aimed * shared.inspect_basis() * aimed.inverse()
	var to_skeleton := skeleton.global_basis.orthonormalized()
	_rotate_bone(_wrist, (to_skeleton.inverse() * world * to_skeleton).orthonormalized())


## Aiming down sights the off hand comes onto the gun: the fore grip of a
## long gun, cupped under the grip of a sidearm.
func _steady_gun() -> void:
	var gun := actor.get_active_weapon() as Gun
	if gun == null or gun.visual == null or off_ik == null:
		return
	# The hand turns with the gun as it is held in the aim clip, so a wrist
	# never twists round the grip.
	# Held up at the hip on the move it is turned the same, so a stride's
	# roll of the forearm never nods the muzzle (`_hold_at_hip`).
	var turned := maxf(_ads, _hip_weight * (1.0 - _gun_carry))
	if _aim_wrist != null and turned > 0.0:
		_turn_to_aim(_wrist, _held_wrist(gun), turned)
	hold_weapon()
	_keep_off_head(gun)
	if _ads > 0.99:
		var aimed := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch)
		var miss := sight_target(gun, aimed) + _ads_bob() - actor.hand.global_transform * (gun.visual.transform * ActionPose.sight_local(gun))
		_ads_fix = (_ads_fix + actor.global_basis.orthonormalized().inverse() * miss * ads_fix_gain).limit_length(0.1)
	var hold: Variant = _hold_of(gun)
	var at := _fore_spot(gun)
	# The off arm reaches its wrist; the fist's middle goes on the spot.
	var cupped: Variant = _support_turn(gun)
	if _off_hold_point != null and cupped != null:
		at -= skeleton.global_basis * ((cupped as Basis) * (_off_hold_point as Vector3))
	# Out of the off arm's reach, the hand slides back along the gun toward
	# the grip until it can hold it (a short arm takes the fore end nearer).
	if _off_upper >= 0 and _off_forearm >= 0:
		var shoulder := skeleton.global_transform * skeleton.get_bone_global_pose(_off_upper).origin
		var elbow := skeleton.global_transform * skeleton.get_bone_global_pose(_off_forearm).origin
		var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(_off_wrist).origin
		var length := (shoulder.distance_to(elbow) + elbow.distance_to(wrist)) * ads_reach
		var back := -gun.visual.global_basis.z.normalized()
		var grip_at: Vector3 = gun.visual.global_transform * (hold as Transform3D).origin if hold != null else actor.hand.global_position
		var room := maxf((at - grip_at).dot(back) - 0.06, 0.0)
		# Reckoned from the shoulder as far forward as it may come for it
		# (`gun_off_forth_steps`, `_keep_clear`).
		# (The power weapons keep their earlier hold until their own pass:
		# `_held_this_pass`.)
		var staged := _held_this_pass(gun)
		var collar := skeleton.get_bone_parent(_off_upper)
		var reach_from := shoulder
		if collar >= 0 and staged:
			var root := skeleton.global_transform * skeleton.get_bone_global_pose(collar).origin
			var upw := actor.global_basis.y.normalized()
			var forth := signf(upw.cross(shoulder - root).dot(-actor.global_basis.z))
			reach_from = root + (shoulder - root).rotated(upw, forth * gun_off_forth_steps * clear_forth_step)
		var fore_at := at
		var d := at - reach_from
		var slide := 0.0
		if d.length() > length:
			var along := d.dot(back)
			slide = along - sqrt(maxf(along * along - (d.length_squared() - length * length), 0.0))
		slide = clampf(slide, 0.0, room)
		# Off the sights the gun is pulled in first (below); the hand slides
		# back only once that pull is spent.
		if staged and pull_before_slide and _ads < 0.5 and _reach_pull.length() < reach_pull_limit - 0.005:
			slide = 0.0
		var dt := _off_slide_dt
		_off_slide = maxf(slide, _off_slide - lerpf(off_slide_return, off_slide_return_ads, _ads) * dt)
		_off_slide_dt = 0.0
		at -= back * minf(_off_slide, room)
		# Still out of reach: the gun comes toward the off shoulder for
		# the next pose (not in the sights, which back off along the eye);
		# a rifle in and across but hardly up (`reach_pull_lift`), which ran
		# its long stock into the face.
		# (Pulled in until the arm holds it bent, `off_gun_reach`.)
		if _ads < 0.5:
			var hand_at := skeleton.global_transform * skeleton.get_bone_global_pose(_wrist).origin
			var to_body := actor.global_basis.orthonormalized().inverse()
			var lift := reach_pull_limit if gun.is_sidearm or _pose().is_heavy_gun(gun) else reach_pull_lift
			# (A power weapon's off hand slides back first, as far as it can.)
			var spot := fore_at if staged else fore_at - back * room
			var goal := _pull_goal(gun, to_body * (spot - hand_at), to_body * reach_from, to_body * shoulder,
					length * (off_gun_reach / ads_reach if staged else 1.0), lift)
			_reach_pull = _ease_shift(_reach_pull, goal, lerpf(reach_pull_gain, reach_pull_gain_sprint, _pose().sprint),
					reach_pull_return * dt)
	_off_target.global_position = _off_goal(at.lerp(watch_point(), _watch))


## Where the gun hand is asked for without the pull (`_reach_pull`): as the
## clip and the reach have it before the trunk's keep-clear moves it.
func _note_unpulled() -> void:
	var gun := actor.get_active_weapon() as Gun if actor != null else null
	if gun == null or reach_ik == null or _wrist < 0:
		return
	var shared := _pose()
	var clip_hand := skeleton.global_transform * skeleton.get_bone_global_pose(_wrist).origin
	# As much of it as the hip hold, the carry, a reload or a look over let in.
	var share := lerpf(_hip_weight, 1.0, _gun_carry) * (1.0 - shared.reload) * (1.0 - shared.inspect_for("gun"))
	var pull := actor.global_basis.orthonormalized() * _reach_pull * share
	_unpulled = clip_hand.lerp(_target.global_position - pull, reach_ik.influence)
	_unpulled_from = skeleton.global_transform * skeleton.get_bone_global_pose(_upper).origin
	_unpulled_len = upper_len_now(_upper, _forearm, _wrist) / _unit()


## The pull (actor's frame) that brings the off hand's spot, `ahead` of the
## gun hand, within `length` of `from`, toward the off `shoulder` and up no
## more than `lift`, the gun hand kept in its own arm's reach.
func _pull_goal(gun: Gun, ahead: Vector3, from: Vector3, shoulder: Vector3, length: float, lift: float) -> Vector3:
	var to_body := actor.global_basis.orthonormalized().inverse()
	var hand := to_body * _unpulled
	var own := to_body * _unpulled_from
	var goal := Vector3.ZERO
	for i in 8:
		var held := _short_of_straight(hand + goal, own, _unpulled_len, gun_hand_reach) if _held_this_pass(gun) \
				else _soft_reach(hand + goal, own, _unpulled_len, 0)
		var at := held + ahead
		var short := from.distance_to(at) - length
		if short <= 0.0005:
			break
		goal = (goal + (shoulder - at).normalized() * short).limit_length(reach_pull_limit)
		goal.y = minf(goal.y, lift)
	return goal


## A hold's shift taken quickly out to its goal and let back in slowly.
func _ease_shift(now: Vector3, goal: Vector3, gain: float, back: float) -> Vector3:
	return now.lerp(goal, gain) if goal.length() > now.length() else now.move_toward(goal, back)


## A carried long gun's model kept out of the head ball for the next pose
## (`_head_clear`). Not a heavy weapon (carried at the hips) or a sidearm.
func _keep_off_head(gun: Gun) -> void:
	var dt := _head_clear_dt
	_head_clear_dt = 0.0
	if _head_bone == -2:
		_head_bone = skeleton.find_bone("Head")
	# Not while it is looked over: shown up close to the eyes on purpose.
	if _head_bone < 0 or gun.is_sidearm or _pose().is_heavy_gun(gun) or _gun_carry <= 0.0 or _pose().inspect > 0.0:
		_head_clear = _head_clear.move_toward(Vector3.ZERO, head_clear_return * dt)
		return
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(_head_bone)
	var middle := head.origin + head.basis.y.normalized() * head_clear_up
	var body := actor.global_basis.orthonormalized()
	# Judged where the gun would be without the move, so it has one answer.
	var placed := gun.visual.global_transform
	placed.origin -= body * _head_clear * _gun_carry
	var box := ActionPose.model_box(gun)
	var away := placed * (placed.affine_inverse() * middle).clamp(box.position, box.end) - middle
	var depth := head_clear_radius - away.length()
	var goal := Vector3.ZERO
	if depth > 0.0 and away.length() > 0.001:
		goal = (body.inverse() * away.normalized() * depth).limit_length(head_clear_limit)
	_head_clear = _ease_shift(_head_clear, goal, head_clear_gain, head_clear_return * dt)


## After the off arm has reached: its hand turns as the aim clip holds the
## fore end, turned with the aim, so it supports the gun rather than
## twisting across it.
func _turn_off_hand() -> void:
	if _both_turns[1] != null and _off_wrist >= 0:
		_turn_wrist(_off_wrist, _both_turns[1], 1.0)
	# A two-handed blade: what the reach left between the off fist and its
	# spot on the handle goes onto the next frame's reach, so it settles on.
	if _off_spot != Vector3.INF and _off_hold_point != null and _off_wrist >= 0 and _watch <= 0.0:
		var fist := skeleton.global_transform * (skeleton.get_bone_global_pose(_off_wrist) * (_off_hold_point as Vector3))
		_off_fix = (_off_fix + actor.global_basis.orthonormalized().inverse() * (_off_spot - fist) * off_fix_gain).limit_length(0.15)
		var held := actor.get_active_weapon() as MeleeWeapon
		if held != null and held.visual != null:
			var laid := held.visual.global_basis.orthonormalized().inverse() \
					* (fist - skeleton.global_transform * skeleton.get_bone_global_pose(_off_wrist).origin)
			_off_laid = laid if _off_laid == Vector3.INF or _both_turns[1] != null else _off_laid.lerp(laid, off_laid_gain)
	if _blade_rest > 0.0 and _off_wrist >= 0:
		_turn_wrist(_off_wrist, _palm_up(), _blade_rest)
	var gun := actor.get_active_weapon() as Gun
	var cupped: Variant = _support_turn(gun) if _support > 0.0 else null
	if cupped == null or _off_wrist < 0:
		return
	var weight := _support * (1.0 - _watch)
	var pose := skeleton.get_bone_global_pose(_off_wrist)
	var now := pose.basis.orthonormalized()
	pose.basis = Basis(now.get_rotation_quaternion().slerp((cupped as Basis).get_rotation_quaternion(), weight)) \
			* Basis.from_scale(pose.basis.get_scale())
	skeleton.set_bone_global_pose(_off_wrist, pose)


## How the off hand turns to hold `gun`, in the skeleton's space, or null:
## under a long gun's fore end palm up, the fingers across beneath it and
## curling up its far side, the thumb along the near side toward the
## muzzle; as its "ForeGrip" marker says where it has "fingers" and "palm"
## (a carry handle held from above); on a sidearm palm in against the gun hand, the fingers wrapped
## down round its fingers, the thumb along the frame.
func _support_turn(gun: Gun) -> Variant:
	if gun == null or gun.visual == null or _off_fingers == null:
		return null
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	var turn := gun.visual.global_basis.orthonormalized()
	var fingers: Vector3
	var palm: Vector3
	var fore := gun.visual.get_node_or_null("Model/ForeGrip") as Node3D
	if fore != null and fore.has_meta("fingers"):
		# A handle the model says how to hold (the Storm Cannon's carry
		# handle, held from above).
		fingers = turn * (fore.get_meta("fingers") as Vector3)
		palm = turn * (fore.get_meta("palm", Vector3.UP) as Vector3)
	elif gun.is_sidearm:
		# Wrapped round the gun hand from the side, thumb forward along the
		# frame: the hand points ahead and a little up from a wrist kept in
		# line with the forearm, palm in against the grip.
		fingers = turn * Vector3(0.2, 0.3, -1.0)
		palm = turn * Vector3(1.0, 0.0, 0.0)
	else:
		fingers = turn * Vector3(1.0, 0.35, -0.15)
		palm = turn * Vector3(0.0, 1.0, 0.0)
	return wrist_ease.given(1, to_skeleton * turn, _off_hand_turn(to_skeleton * fingers, to_skeleton * palm)).orthonormalized()


## The off wrist's turn with the hand's fingers and palm these ways, all in
## the skeleton's space.
func _off_hand_turn(fingers: Vector3, palm: Vector3) -> Basis:
	fingers = fingers.normalized()
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	var local_fingers: Vector3 = _off_fingers
	var local_palm: Vector3 = _off_palm
	var wanted := Basis(fingers, palm, fingers.cross(palm))
	var own := Basis(local_fingers, local_palm, local_fingers.cross(local_palm))
	return (wanted * own.inverse()).orthonormalized()


## Carrying, the wrist turns with the carried gun, so the fist stays round
## its grip however the gun is carried (low, across the chest, tucked).
func _turn_to_carry() -> void:
	if _gun_carry <= 0.0 or _aim_wrist == null or _wrist < 0:
		return
	var gun := actor.get_active_weapon() as Gun
	if gun == null or gun.visual == null:
		return
	var weight := _gun_carry * (1.0 - _ads)
	if weight <= 0.0:
		return
	var wanted := _turned_basis(_carry_basis, _held_wrist(gun))
	var pose := skeleton.get_bone_global_pose(_wrist)
	var now := pose.basis.orthonormalized()
	pose.basis = Basis(now.get_rotation_quaternion().slerp(wanted.get_rotation_quaternion(), weight)) \
			* Basis.from_scale(pose.basis.get_scale())
	skeleton.set_bone_global_pose(_wrist, pose)


## Sets `bone` (a wrist) to how it sits in `calibrated` (the aim clip, gun
## straight ahead), turned to the current aim, by `weight`: the inverse of
## `_follow_turn`.
func _turn_to_aim(bone: int, calibrated: Basis, weight: float) -> void:
	if weight <= 0.0:
		return
	var wanted := _aim_basis(calibrated)
	var pose := skeleton.get_bone_global_pose(bone)
	var now := pose.basis.orthonormalized()
	pose.basis = Basis(now.get_rotation_quaternion().slerp(wanted.get_rotation_quaternion(), weight)) \
			* Basis.from_scale(pose.basis.get_scale())
	skeleton.set_bone_global_pose(bone, pose)


## A wrist's turn in the skeleton's space as it sits in `calibrated` (the
## aim clip, gun straight ahead), turned to the current aim.
## Moving, the gun cants toward the way the body goes (`ActionPose.lean_cant`),
## less in the sights; the cant turns about the aim line, so the gun still
## points where it shoots.
func _aim_basis(calibrated: Basis) -> Basis:
	var shared := _pose()
	var cant := shared.lean_cant(lerpf(shared.hip_lean_share, shared.ads_lean_share, _ads))
	return _turned_basis(actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch) * cant, calibrated)


## A wrist's turn in the skeleton's space as it sits in `calibrated` (the
## aim clip, gun straight ahead), with the gun turned to `gun_turn` (world).
func _turned_basis(gun_turn: Basis, calibrated: Basis) -> Basis:
	var to_world := skeleton.global_basis.orthonormalized()
	var ahead := actor.global_basis.orthonormalized()
	return (to_world.inverse() * gun_turn * ahead.inverse() * to_world * calibrated.orthonormalized()).orthonormalized()


## How the gun hand's wrist sits holding `gun` aimed straight ahead: the
## aim clip's wrist, bent so the closed fist lies along this gun's own
## pistol grip (`ActionPose.hold_local`), within `grip_bend_limit`. Each gun
## model rakes its grip its own way, so each is held a little differently.
func _held_wrist(gun: Gun) -> Basis:
	if _kept_wrist != null and gun == _kept_gun:
		return _kept_wrist
	var held := _find_held_wrist(gun)
	if gun == _kept_gun:
		_kept_wrist = held
	return held


func _find_held_wrist(gun: Gun) -> Basis:
	var calibrated: Basis = (_aim_wrist as Basis).orthonormalized() if _aim_wrist != null else Basis.IDENTITY
	var hold: Variant = _hold_of(gun)
	if hold == null or _aim_wrist == null or _grip_axis == Vector3.ZERO or gun.visual == null:
		return calibrated
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var up := (to_skeleton * gun.visual.transform.basis.orthonormalized() * (hold as Transform3D).basis.y).normalized()
	var fist := (calibrated * _grip_axis).normalized()
	var bend := Quaternion(fist, up)
	if bend.get_angle() > grip_bend_limit:
		bend = Quaternion(bend.get_axis().normalized(), grip_bend_limit)
	# (Aimed straight ahead, the gun sits in the actor's frame as its model does.)
	return wrist_ease.given(0, to_skeleton * gun.visual.transform.basis.orthonormalized(), Basis(bend) * calibrated)


## Where the gun hand holds `gun` (`ActionPose.hold_local`), found once for
## the arm's part of a pose.
func _hold_of(gun: Gun) -> Variant:
	if gun == null or gun != _kept_gun:
		return ActionPose.hold_local(gun)
	if not _kept_hold_found:
		_kept_hold = ActionPose.hold_local(gun)
		_kept_hold_found = true
	return _kept_hold


## Starts (or, with null, ends) the arm's part of a pose: what is asked of
## the gun in hand several times through it is worked out once.
func _keep_for_pose(gun: Gun) -> void:
	_kept_gun = gun
	_kept_hold_found = false
	_kept_wrist = null


## Holds the gun lowered at the side (`ActorSkin.side_hold`), by `weight`:
## turns the gun hand's wrist so the fist holds the gun's grip with the gun
## turned to `turn` (world), and keeps both for `hold_weapon`, which the
## skin calls once the arms are posed. Runs after the arm's own hook, so
## it is reset each `step`.
func hold_side(turn: Basis, weight: float) -> void:
	var gun := actor.get_active_weapon() as Gun
	if gun == null or gun.visual == null or _wrist < 0 or weight <= 0.0:
		return
	side_turn = turn.orthonormalized()
	side_weight = clampf(weight, 0.0, 1.0)
	if _aim_wrist == null:
		return
	var wanted := _turned_basis(side_turn, _held_wrist(gun))
	var pose := skeleton.get_bone_global_pose(_wrist)
	var now := pose.basis.orthonormalized()
	pose.basis = Basis(now.get_rotation_quaternion().slerp(wanted.get_rotation_quaternion(), side_weight)) \
			* Basis.from_scale(pose.basis.get_scale())
	skeleton.set_bone_global_pose(_wrist, pose)


## Before the gun is placed: bend the gun hand's wrist from how the clip
## holds it to how it holds this gun's grip (`_held_wrist`). The gun itself
## still points where the clip and the aim say; only the hand turns on it.
func _bend_to_grip() -> void:
	var gun := actor.get_active_weapon() as Gun
	if gun == null or gun.visual == null or not gun.visual.visible or _let_go() or _aim_wrist == null or _wrist < 0:
		return
	var weight := 1.0 - override_weight
	if weight <= 0.0:
		return
	var calibrated: Basis = (_aim_wrist as Basis).orthonormalized()
	var bend := calibrated.inverse() * _held_wrist(gun)
	var pose := skeleton.get_bone_global_pose(_wrist)
	var now := pose.basis.orthonormalized()
	var bent := now * bend
	pose.basis = Basis(now.get_rotation_quaternion().slerp(bent.get_rotation_quaternion(), weight)) * Basis.from_scale(pose.basis.get_scale())
	skeleton.set_bone_global_pose(_wrist, pose)


## Last of all, close the fingers round the handle.
func _close_grip() -> void:
	_settle_reload_hand()
	_curl(_fist, maxf(maxf(_grip_weight, _gun_fist), ride_grip.y))
	if _leaning() > 0.0:
		_curl(_lean_grip[0], _leaning())
	_curl(_off_fist, maxf(maxf(maxf(maxf(maxf(_off_weight, _support * (1.0 - _watch)), ride_grip.x),
			maxf(watch_curl * _watch * (1.0 - _relic), relic_curl * _relic_curl)),
			guard_curl * _guard * (1.0 - _watch) * (1.0 - _blade_rest) * (1.0 - _clip_carries())),
			reload_motion.grip_curl() * reload_motion.weight * (1.0 - _watch)))


func _curl(fist: Dictionary, weight: float) -> void:
	if weight <= 0.0:
		return
	for bone: int in fist:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(fist[bone], weight))


## How a blade's hand node turns before it settles into the fist: at rest
## where the forearm takes it (a walk swings it, a run carries it), or for
## a two-handed weapon carried across the body, the haft up and over to the
## left; an attack or guard takes it back to the aim.
func _blade_turn(aimed: Basis) -> Basis:
	var hang := clampf(1.0 - _pose().reach_weight, 0.0, 1.0)
	var turn := aimed.slerp(_follow_turn(_forearm, _ready_forearm), hang) if _ready_forearm != null else aimed
	# Held ready, the weapon stands in the fist the way its hold says.
	var shared := _pose()
	var melee := actor.get_active_weapon() as MeleeWeapon
	# An attack or guard turns the blade the way its technique has it,
	# whatever the weapon's own greybox pose is doing (that is taken back out).
	var cut: Variant = shared.technique_blade(melee) if melee != null and melee.visual != null else null
	if cut != null:
		turn = turn.slerp(aimed * (cut as Basis) * melee.visual.transform.basis.orthonormalized().inverse(),
				clampf(shared.reach_weight, 0.0, 1.0))
	if shared.held_ready > 0.0:
		var stood: Variant = shared.ready_turn(melee)
		if stood != null:
			turn = turn.slerp(aimed * (stood as Basis), shared.held_ready)
	if _carry > 0.0:
		var body := actor.global_basis.orthonormalized()
		var up := (body * carry_up).normalized()
		up = shared.sag_turn(up, Vector3.DOWN) * up
		var side := up.cross(body.z).normalized()
		var across := Basis(side, up, side.cross(up).normalized())
		turn = turn.slerp(across, _carry * hang)
	if shared.inspecting() == "melee":
		turn = turn.orthonormalized().slerp((aimed * shared.inspect_blade(melee)).orthonormalized(), shared.inspect)
	if _kick_ride > 0.0 and _ride_set and skeleton != null:
		# Held out with the chest through a kick (`_keep_clear`): the
		# weapon turns with it too, so the off hand keeps its place.
		var moved := (skeleton.get_bone_global_pose(_chest) * _ride_base.affine_inverse()).basis
		var to_world := skeleton.global_basis.orthonormalized()
		var leaned := (to_world * moved.orthonormalized() * to_world.inverse()) * turn
		turn = turn.orthonormalized().slerp(leaned.orthonormalized(), smoothstep(0.0, 1.0, _kick_ride))
	return turn


## Through a swing or guard, rolls the weapon about its own length so its
## striking face (`ActionPose.cut_edge`) turns as near the way the
## technique has it as it can. The fist settle above puts the blade where
## the wrist could turn it, which alone can leave an axe's bit or a
## hammer's face pointing off to the side when the wrist runs out of bend;
## a handle turning in the fist is free, so the face still leads. `hand` is
## how the hand node is turned (world); answers how it is after.
func _face_strike(melee: MeleeWeapon, aimed: Basis, hand: Basis) -> Basis:
	var cut: Variant = pose.technique_blade(melee)
	var weight := clampf(pose.reach_weight, 0.0, 1.0)
	if cut == null or weight <= 0.0:
		return hand
	var own := melee.visual.transform.basis.orthonormalized()
	var held := hand.orthonormalized() * own
	var along := held.y.normalized()
	var face := held * pose.cut_edge
	var wanted := aimed * (cut as Basis) * pose.cut_edge
	face -= along * face.dot(along)
	wanted -= along * wanted.dot(along)
	if face.length() < 0.05 or wanted.length() < 0.05:
		return hand
	var angle := face.normalized().signed_angle_to(wanted.normalized(), along) * weight
	return Basis(along, angle) * hand.orthonormalized() if absf(angle) > 0.001 else hand


## The hand-keyed clips (`MeleeClips`) have laid both arms: the reach takes
## the clip's weapon wrist and elbow as its target and pole, `weight` of
## the way, so the reach's keeping clear of the trunk and its soft reach
## still work on them; the off arm's are kept for `clip_reach_off`.
##
## `places` (from `MeleeClips`, the clip's own wrists and elbows in the
## skeleton's space as the whole clip, its hips and legs too, puts them:
## weapon wrist, elbow, off wrist, elbow) pull the reach toward them
## `places_weight` of the way. On the move the gait has the hips and legs,
## so the arms laid on the gait's trunk come up short or wide; the places
## keep each blow landing where the clip lands it, whatever the feet do.
func clip_reach(weight: float, places: Array = [], places_weight := 0.0) -> void:
	if reach_ik == null or _upper < 0 or _forearm < 0 or _wrist < 0:
		return
	var to_world := skeleton.global_transform
	# The bare hands' guard is the one held up by the face; a blade's
	# clips keep their own keyed trunk and wrists.
	var melee := actor.get_active_weapon() as MeleeWeapon
	var box := melee != null and melee.swing_style == "box"
	if box:
		_shoulders_back(to_world)
	var arms := [[_upper, _forearm, _wrist], [_off_upper, _off_forearm, _off_wrist]]
	# Worn, the clip's guard sinks as the techniques' does.
	var sunk := to_world.affine_inverse().basis * (actor.global_basis.orthonormalized()
			* Basis(Vector3.RIGHT, actor.cmd.pitch) * _pose().sag_offset())
	var drawn_in := _off_arm_short(melee, places, places_weight)
	for which in 2:
		var bones: Array = arms[which]
		if bones.has(-1):
			_clip_turns[which] = null
			continue
		var shoulder := skeleton.get_bone_global_pose(bones[0]).origin
		var elbow := skeleton.get_bone_global_pose(bones[1]).origin
		var wrist := skeleton.get_bone_global_pose(bones[2])
		_clip_turns[which] = wrist.basis.orthonormalized()
		if places.size() == 4 and places_weight > 0.0:
			wrist.origin = wrist.origin.lerp(places[which * 2], places_weight)
			elbow = elbow.lerp(places[which * 2 + 1], places_weight)
		wrist.origin += drawn_in
		elbow += drawn_in * 0.5
		# (A blade's empty hand is only a balance: the bare hands sink both.)
		if which == 0 or box:
			wrist.origin += sunk
			elbow += sunk * 0.5
		if box:
			wrist.origin = _eye_clear(wrist.origin, to_world, true)
			elbow = _eye_clear(elbow, to_world, false)
		var bent := elbow - Geometry3D.get_closest_point_to_segment_uncapped(elbow, shoulder, wrist.origin)
		var pole := elbow + (bent.normalized() * 0.3 / maxf(skeleton.global_basis.get_scale().y, 0.001) if bent.length() > 0.0001 else Vector3.ZERO)
		if which == 0:
			# Never across the eyes (`_clear_of_face`), as any other reach.
			var aim := Basis(Vector3.RIGHT, actor.cmd.pitch)
			# (A fist by the chin has its own rule, `_eye_clear`: pushed down
			# with a weapon's hand, the guard sat on the chest.)
			var at := to_world * wrist.origin
			# Sunk after it is clear, or a guard held just under the eyes hid
			# all of a tired fighter's sinking in the room it was given.
			if not box:
				var tired := to_world.basis * sunk
				at = actor.global_transform * _clear_of_face(actor.global_transform.affine_inverse() * (at - tired), aim, _clip_both(melee)) + tired
			_target.global_position = _target.global_position.lerp(at, weight)
			_pole.global_position = _pole.global_position.lerp(to_world * pole, weight)
			reach_ik.influence = lerpf(reach_ik.influence, 1.0, weight)
		else:
			_clip_off = [to_world * wrist.origin, to_world * pole]


## How far (skeleton space) both hands of a two-hander's clip come in so the
## off arm still reaches its place on the handle. A clip's own frames always
## let it, but halfway from one clip to the next the weapon arm can swing the
## handle out wider than the other arm is long, and the off hand came away.
func _off_arm_short(melee: MeleeWeapon, places: Array, places_weight: float) -> Vector3:
	if melee == null or not melee.is_two_handed() or clip_weight <= 0.0 or _ring_point == null \
			or _off_hold_point == null or _off_upper < 0 or _off_forearm < 0 or _off_wrist < 0:
		return Vector3.ZERO
	var main := skeleton.get_bone_global_pose(_wrist)
	var off := skeleton.get_bone_global_pose(_off_wrist)
	var elbow := skeleton.get_bone_global_pose(_off_forearm).origin
	var shoulder := skeleton.get_bone_global_pose(_off_upper).origin
	var length := (shoulder.distance_to(elbow) + elbow.distance_to(off.origin)) * ads_reach
	if places.size() == 4 and places_weight > 0.0:
		main.origin = main.origin.lerp(places[0], places_weight)
	var blade := (main.basis.orthonormalized() * handle_axis()).normalized() * (-1.0 if _reversed else 1.0)
	var spot := main * (handle_middle() as Vector3) + blade * clip_slide / maxf(skeleton.global_basis.get_scale().y, 0.001)
	var way := spot - off.basis * (_off_hold_point as Vector3) - shoulder
	var over := way.length() - length
	return -way.normalized() * minf(over, off_pull_most) if over > 0.0 else Vector3.ZERO


## The off arm's share of `clip_reach`, once the weapon is placed (which
## sets the off hand's own target).
func clip_reach_off(weight: float) -> void:
	if off_ik == null or _clip_off[0] == Vector3.INF:
		return
	# (On a weapon in both hands it goes where the weapon is, `_place_weapon`.)
	# (A free hand has no place on the weapon to come from: pulled toward one as
	# the clip let go, it swam in to the hilt and back on its way to the side.)
	var own := maxf(weight, 1.0 - _watch) if free_hand else weight
	if _both_turns[1] == null:
		_off_target.global_position = _off_target.global_position.lerp(_clip_off[0], own)
	_off_pole.global_position = _off_pole.global_position.lerp(_clip_off[1], own)
	off_ik.influence = lerpf(off_ik.influence, 1.0, weight)


## After the reach: each wrist turned as the clip had it, `weight` of the
## way, and through a cut the weapon forearm rolled so the blade's striking
## face leads the way its tip goes (`clip_lead_most`).
func clip_hands(weight: float) -> void:
	var wrists := [_wrist, _off_wrist]
	for which in 2:
		if wrists[which] < 0 or _clip_turns[which] == null:
			continue
		if _both_turns[which] != null:
			_turn_wrist(wrists[which], _both_turns[which], 1.0)
		else:
			_turn_wrist(wrists[which], _clip_turns[which], weight)
	if _both_turns[0] == null:
		_droop_clip(weight)
	var melee := actor.get_active_weapon() as MeleeWeapon
	var frame: Array = _clip_frame()
	# Bare hands carry no edge to lead with: the fist lands as keyed.
	if melee == null or melee.swing_style == "box" or frame.is_empty():
		_clip_tip = Vector3.INF
		_clip_lead = 0.0
		return
	var up: Vector3 = frame[0]
	var face: Vector3 = (frame[1] as Vector3) * clip_edge
	var grip: Vector3 = frame[2]
	var tip := actor.global_transform.affine_inverse() * (grip + up * Look.blade_reach(melee))
	var last := _clip_tip
	_clip_tip = tip
	var wanted := 0.0
	if last != Vector3.INF and _cutting > 0.0 and _clear_dt > 0.0 and not clip_thrust:
		var way := actor.global_basis.orthonormalized() * (tip - last)
		var gone := way.length()
		way -= up * way.dot(up)
		# A slow tip has no way of its own and turns nothing; an edge facing
		# nearly dead away keeps to the side it was turned to.
		var pace := smoothstep(clip_lead_pace.x, clip_lead_pace.y, way.length() / _clear_dt)
		# A thrust goes along its own blade: no edge leads it, and turned to
		# the little it strays sideways the wrist wobbled to and fro.
		pace *= smoothstep(clip_lead_across.x, clip_lead_across.y, way.length() / maxf(gone, 0.0001))
		if pace > 0.0:
			var off := face.signed_angle_to(way.normalized(), up)
			if absf(off) > 2.0 and absf(_clip_lead) > 0.05 and signf(off) != signf(_clip_lead):
				off = -off
			wanted = clampf(off, -clip_lead_most, clip_lead_most) * _cutting * pace
	_clip_lead = move_toward(_clip_lead, wanted, clip_lead_rate * _clear_dt)
	var angle := _clip_lead * weight
	if _both_turns[0] != null:
		# Rolled in the fists that hold it: neither hand moves on the handle.
		_both_spin = angle
		return
	if absf(angle) < 0.001:
		return
	var axis := (skeleton.global_basis.orthonormalized().inverse() * up).normalized()
	var pose := skeleton.get_bone_global_pose(_wrist)
	pose.basis = Basis(axis, angle) * pose.basis
	skeleton.set_bone_global_pose(_wrist, pose)


## Worn, the point of a blade a clip holds droops too (`ActionPose.sag_turn`).
func _droop_clip(weight: float) -> void:
	var melee := actor.get_active_weapon() as MeleeWeapon
	if _pose().sag <= 0.0 or melee == null or melee.swing_style == "box":
		return
	var held: Array = _clip_frame()
	if held.is_empty():
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	var turn := _pose().sag_turn((to_skeleton * (held[0] as Vector3)).normalized(), (to_skeleton * Vector3.DOWN).normalized())
	_rotate_bone(_wrist, Basis.IDENTITY.slerp(turn, weight))


## The clips' fist (`CLIP_GRIP_TILT`) in the world: [the handle's line, out
## of the thumb's side or, held reversed, the little finger's, the way the
## knuckles face, the middle of the fist], or [] without the finger bones.
func _clip_frame() -> Array:
	if _clip_fist.is_empty() or _wrist < 0:
		return []
	var to_world := skeleton.global_transform
	var index := to_world * skeleton.get_bone_global_pose(_clip_fist[0]).origin
	var pinky := to_world * skeleton.get_bone_global_pose(_clip_fist[1]).origin
	var middle := to_world * skeleton.get_bone_global_pose(_clip_fist[2]).origin
	var wrist := to_world * skeleton.get_bone_global_pose(_wrist).origin
	var across := (index - pinky).normalized()
	var palm := (middle - wrist).normalized()
	var side := palm.cross(across).normalized()
	var knuckles := across.cross(side).normalized()
	var up := (across * cos(CLIP_GRIP_TILT) + knuckles * sin(CLIP_GRIP_TILT)).normalized()
	if _leaning() > 0.0:
		# As fitted, whatever the fingers do on the way there.
		up = up.slerp((_wrist_turn() * (_lean_grip[1] as Vector3)).normalized(), _leaning()).normalized()
		side = (side - up * side.dot(up)).normalized()
	var face := up.cross(side).normalized()
	if not up.is_finite() or not face.is_finite() or up.length() < 0.5 or face.length() < 0.5:
		return []
	return [-up if _reversed else up, face, ((index + pinky) * 0.5).lerp(middle, 0.6)]


## How the hand node turns to hold `melee` the way the clips' fist does
## (`CLIP_GRIP_TILT`): the blade out of the thumb side, its strike face
## (`ActionPose.cut_edge`) toward the knuckles, so the edge the clip rolled
## onto the cut leads it. Null without the finger bones.
func _clip_hold(melee: MeleeWeapon) -> Variant:
	if _both_hold != null and _clip_both(melee):
		return (_wrist_turn() * (_both_hold as Basis)).orthonormalized()
	var frame: Array = _clip_frame()
	if frame.is_empty():
		return null
	var up: Vector3 = frame[0]
	var face: Vector3 = (frame[1] as Vector3) * clip_edge
	# The held weapon's own frame: its blade along +Y and `cut_edge` (its
	# strike face) toward the knuckles.
	var edge := _pose().cut_edge
	edge = (edge - Vector3.UP * edge.y).normalized()
	var own := Basis(Vector3.UP.cross(edge), Vector3.UP, edge)
	var held := Basis(up.cross(face), up, face)
	return (held * own.inverse() * melee.visual.transform.basis.orthonormalized().inverse()).orthonormalized()


## Between poses of a body posed every few frames (`ActorSkin.detail_step`):
## the hand node back where `hold_weapon` last showed it, in the actor's
## frame, since the skeleton's bones only hold what the arm reached inside
## its update.
func hold_shown() -> void:
	if actor.is_dead or not actor.hand.has_meta("shown_local"):
		hold_weapon()
		return
	actor.hand.global_transform = actor.global_transform * (actor.hand.get_meta("shown_local") as Transform3D)


## True from the start of a blow's swing until it has landed.
func cutting() -> bool:
	var melee := actor.get_active_weapon() as MeleeWeapon
	return melee != null and melee.swing_arc() >= 0.0 and melee.swing_arc() < 0.6


## True while the off hand holds the gun up.
func off_hand_on_gun() -> bool:
	return _support > 0.05


## Whether the off hand holds a two-handed weapon's handle.
func off_hand_on_handle() -> bool:
	return _off_weight > 0.5 or _clip_both(actor.get_active_weapon() as MeleeWeapon)


## Which way the handle of a weapon for both hands runs as it is held now, in
## the skeleton's space; ZERO for any other.
func haft_way() -> Vector3:
	var melee := actor.get_active_weapon() as MeleeWeapon
	if melee == null or melee.visual == null or not melee.is_two_handed() or _wrist < 0:
		return Vector3.ZERO
	hold_weapon()
	_kept = actor.hand.global_transform
	_kept_fist = (skeleton.global_transform * skeleton.get_bone_global_pose(_wrist)).affine_inverse() * melee.visual.global_position
	return (skeleton.global_basis.orthonormalized().inverse() * melee.visual.global_basis.y).normalized()


## The weapon as the finished pose has it. One for both hands stays the way the
## clip swings it whatever the joint limits did to the hand on it, which turns
## on the handle instead (`haft_way`): carried off by a wrist brought back into
## its range, a spear's thrust left with the point up.
func _hold_shown() -> void:
	var kept: Variant = _kept
	_kept = null
	if kept == null or actor.is_dead or not skeleton.is_inside_tree():
		hold_weapon()
		return
	var melee := actor.get_active_weapon() as MeleeWeapon
	if melee == null or melee.visual == null:
		hold_weapon()
		return
	var shown := kept as Transform3D
	var fist := skeleton.global_transform * (skeleton.get_bone_global_pose(_wrist) * _kept_fist)
	shown.origin += fist - shown * (melee.visual.transform.origin)
	_show_hand(shown)


## Whether a clip has both hands on it.
func haft_both() -> bool:
	return _both_hold != null and _off_hold_point != null and _clip_both(actor.get_active_weapon() as MeleeWeapon)


## Where that weapon is held, in the skeleton's space.
func haft_at() -> Vector3:
	var melee := actor.get_active_weapon() as MeleeWeapon
	if melee == null or melee.visual == null:
		return Vector3.ZERO
	return skeleton.global_transform.affine_inverse() * melee.visual.global_position


## How deep an arm posed shoulder, elbow, wrist is in the trunk as it is now
## (`_posed_depth`), 0 with no outline of it learned.
func trunk_depth(shoulder: Vector3, elbow: Vector3, hand: Vector3, chest: Transform3D) -> float:
	return 0.0 if _trunk.is_empty() else _posed_depth(shoulder, elbow, hand, chest)


## Whether the empty hand is the one its clip swings, with nothing to hold.
func swings_free() -> bool:
	return free_hand and clip_weight > 0.5 and _watch < 0.05 and _helm < 0.05


## Puts the actor's hand node, which carries the weapon, on the model's hand.
## A body taken out of the world is updated once more on its way out
## (`Main._take_down`), with nowhere to stand by then.
func hold_weapon() -> void:
	if grip_bone < 0 or actor.is_dead or not skeleton.is_inside_tree():
		return
	var grip: Vector3 = skeleton.global_transform * skeleton.get_bone_global_pose(grip_bone).origin
	var gun := actor.get_active_weapon() as Gun
	var melee := actor.get_active_weapon() as MeleeWeapon
	var aimed := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch)
	var shared := pose != null and is_instance_valid(pose)
	# Worked out here and set once: every setting of the hand moves all the
	# weapon's parts.
	var hand := actor.hand
	var turned := hand.global_basis
	if gun != null and shared:
		# Held low, the gun hangs with the hand; raised, it points where it
		# shoots. It turns in the hand through a reload.
		# Moving, it cants toward the way the body goes, about its aim line.
		var turn := aimed * pose.lean_cant(lerpf(pose.hip_lean_share, pose.ads_lean_share, _ads))
		if _aim_wrist != null and pose.low > 0.0:
			turn = aimed.slerp(_follow_turn(_wrist, _held_wrist(gun)), pose.low)
		# A shot tips the muzzle up and it settles back (`ActionPose.tip`);
		# in the sights the view takes the recoil instead.
		var tipped := (pose.tip + pose.blocked * pose.wall_tip) * (1.0 - _ads) * (1.0 - pose.low)
		if absf(tipped) > 0.0001:
			turn = turn.orthonormalized() * Basis(Vector3.RIGHT, tipped)
		# Braced at the hip, a rotary gun angles in across the body toward
		# what it shoots at (`ActionPose.braced_toe_in`), so its barrels
		# run out into the view rather than hiding behind it.
		if pose.shoulders_never(gun):
			turn = turn.orthonormalized() * Basis(Vector3.UP, pose.braced_toe_in * (1.0 - pose.low))
		# Carried on the move, it turns the way the carry holds it, giving way
		# cleanly as reload or inspect takes over.
		if _gun_carry > 0.0:
			var carry_w := _gun_carry * (1.0 - maxf(pose.reload, pose.inspect_for("gun")))
			if carry_w > 0.0:
				turn = turn.orthonormalized().slerp(_carry_basis, carry_w)
		# Lowered at the side in one hand, it turns with the fist that holds
		# it (`hold_side` turned the wrist to the hold; the flight's lead
		# may have swung the arm on since).
		if side_weight > 0.0:
			var fist := _follow_turn(_wrist, _held_wrist(gun)) if _aim_wrist != null and _wrist >= 0 else side_turn
			turn = turn.orthonormalized().slerp(fist, side_weight)
		turned = turn * pose.gun_offset().basis
	elif melee != null and shared and _ready_forearm != null:
		turned = _blade_turn(aimed)
	if melee != null and melee.visual != null and _grip_axis != Vector3.ZERO and _wrist >= 0 and _grip_weight > 0.0:
		# The blade lies along the closed fist, wherever the wrist could
		# actually turn: the hand carries it, it never turns past the hand.
		var fist := (skeleton.global_basis.orthonormalized() * skeleton.get_bone_global_pose(_wrist).basis.orthonormalized()
				* _grip_axis).normalized()
		if _reversed:
			fist = -fist
		var blade := (turned.orthonormalized() * melee.visual.transform.basis.orthonormalized() * Vector3.UP).normalized()
		var settle := Quaternion(blade, fist)
		turned = _face_strike(melee, aimed, Basis(Quaternion.IDENTITY.slerp(settle, _grip_weight)) * turned.orthonormalized())
		if clip_weight > 0.0:
			var held_by: Variant = _clip_hold(melee)
			if held_by != null and _both_spin != 0.0:
				var line: Vector3 = ((held_by as Basis) * melee.visual.transform.basis.orthonormalized() * Vector3.UP).normalized()
				held_by = Basis(line, _both_spin) * (held_by as Basis)
			if held_by != null:
				turned = turned.orthonormalized().slerp(held_by as Basis, smoothstep(0.0, 1.0, clip_weight))
		if shared and pose.bind_turn > 0.0:
			# In a bind the blade turns in the fist to point at the meeting
			# spot, so both blades cross there (`ActionPose.bind`).
			var to_bind := pose.bind_at - grip
			if to_bind.length() > 0.05:
				var along := (turned.orthonormalized() * melee.visual.transform.basis.orthonormalized() * Vector3.UP).normalized()
				var meet := Quaternion(along, to_bind.normalized())
				turned = Basis(Quaternion.IDENTITY.slerp(meet, pose.bind_turn)) * turned.orthonormalized()
	var held := grip_offset
	# A blade's guard and windup poses shift it off the hand node. The arm
	# reaches for that spot instead, so take the shift back out here.
	if melee and melee.visual:
		held -= melee.visual.position
		# Its handle runs through the middle of the closed fist.
		if _ring_point != null and _wrist >= 0:
			grip = skeleton.global_transform * (skeleton.get_bone_global_pose(_wrist) * (handle_middle() as Vector3))
	var at := grip + turned * held
	# A gun with a known grip sits with that grip in the closed fist, the
	# first finger level with the trigger: every gun model sits in the hand
	# by its own grip, not by one spot shared by all.
	var hold: Variant = _hold_of(gun) if gun != null and gun.visual != null else null
	if hold != null and _hold_point != null and _wrist >= 0:
		var fist := skeleton.global_transform * (skeleton.get_bone_global_pose(_wrist) * (_hold_point as Vector3))
		at = fist - turned * (gun.visual.transform * (hold as Transform3D).origin)
	_show_hand(Transform3D(turned, at))


func _show_hand(to: Transform3D) -> void:
	var hand := actor.hand
	hand.global_transform = to
	var shown := hand.global_transform
	hand.set_meta("shown", shown)
	# The same, kept from the actor, for a view that follows it the next
	# frame after the actor has moved on (`ActionPose.sight_shown`).
	hand.set_meta("shown_local", actor.global_transform.affine_inverse() * shown)


## Learns the trunk's outline (see `clear_bins`): the body's own skin on the
## trunk's bones, and every worn piece in `parts` hung on a bone that is
## not an arm's, taken as they sit at rest. `arm_extra` is how much thicker
## a pad makes the upper arm and a bracer the forearm. Called by the skin
## whenever what is worn changes.
func learn_trunk(parts: Array, arm_extra := Vector2.ZERO) -> void:
	_arm_extra = arm_extra
	_trunk = PackedFloat32Array()
	if skeleton == null or _chest < 0:
		return
	_trunk.resize(_trunk_slices() * clear_bins)
	_trunk.fill(0.0)
	var chest_rest := skeleton.get_bone_global_rest(_chest).affine_inverse()
	_learn_skin(chest_rest)
	var bare := _trunk.duplicate()
	for piece: Array in _on_trunk(parts):
		if not _worn_learned.has(piece[0]):
			_worn_learned[piece[0]] = _outline_of(piece)
		var reach: PackedFloat32Array = _worn_learned[piece[0]]
		for i in _trunk.size():
			_trunk[i] = maxf(_trunk[i], reach[i])
	# How much the armor stands off the body round the chest, on average
	# where it covers it: the hands are held that much further out.
	var added := 0.0
	var covered := 0
	for i in _trunk.size():
		var slice := clear_low + (i / clear_bins + 0.5) * clear_band
		if slice > -0.3 and slice < 0.1 and bare[i] > 0.0 and _trunk[i] > bare[i]:
			added += _trunk[i] - bare[i]
			covered += 1
	_bulk = added / covered / _unit() if covered > 0 else 0.0
	# The upper chest's front half (the skeleton faces +Z): what stands
	# proudest there shows under the sights.
	_front_off = 0.0
	for i in _trunk.size():
		var slice := clear_low + (i / clear_bins + 0.5) * clear_band
		if slice > -0.12 and i % clear_bins >= clear_bins / 2 and bare[i] > 0.0:
			_front_off = maxf(_front_off, _trunk[i] - bare[i])
	# Round the shoulders the arms at rest are clear: what the outline took
	# in from a shoulder's own bulk (an armpit, a collar's edge) is no
	# body for the arm beside it to keep out of.
	var unit := _unit()
	for bones: Array in [[_upper, _forearm, _wrist], [_off_upper, _off_forearm, _off_wrist]]:
		if bones.has(-1):
			continue
		var at: Array[Vector3] = []
		for b: int in bones:
			at.append(chest_rest * skeleton.get_bone_global_rest(b).origin)
		for t: float in [0.4, 0.55, 0.7, 0.85, 1.0]:
			_carve(at[0].lerp(at[1], t), (upper_radius + _arm_extra.x) * unit)
		for t: float in [0.35, 0.7, 1.0]:
			_carve(at[1].lerp(at[2], t), (fore_radius + _arm_extra.y) * unit)
	_learn_reach()


## The outlines of worn pieces, by the piece and where it sits (`_on_trunk`):
## the same on every body it is worn on.
static var _worn_learned := {}


## Each mesh of `parts` hung on a bone that is not an arm's, for
## `_outline_of`: [its key in `_worn_learned`, its corners, where it sits in
## the chest's rest frame with its bone at rest, the outline's floor, slices
## and bins].
func _on_trunk(parts: Array) -> Array:
	var out := []
	if skeleton == null or _chest < 0:
		return out
	var chest_rest := skeleton.get_bone_global_rest(_chest).affine_inverse()
	for part: Variant in parts:
		if not is_instance_valid(part) or not part is BoneAttachment3D:
			continue
		var bone := skeleton.find_bone((part as BoneAttachment3D).bone_name)
		if bone < 0 or _is_arm_bone(skeleton.get_bone_name(bone)):
			continue
		for node in (part as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null or not mi.is_inside_tree():
				continue
			# Where it sits on its bone: the body's own place in the world
			# would leave its rounding in the key.
			var at := Transform3D.IDENTITY
			var walk: Node = mi
			while walk != part:
				if walk is Node3D:
					at = (walk as Node3D).transform * at
				walk = walk.get_parent()
			at = chest_rest * skeleton.get_bone_global_rest(bone) * at
			var corners := range(mi.mesh.get_surface_count()).map(func(surface: int) -> PackedVector3Array:
				return MeshArrays.of(mi.mesh, surface)[Mesh.ARRAY_VERTEX])
			out.append([hash([mi.mesh.get_instance_id(), at, clear_low, clear_high, clear_band, clear_bins]), corners, at,
					clear_low, clear_band, _trunk_slices(), clear_bins])
	return out


## The pieces of `parts` whose outline is not known yet, for `learn_worn`.
func unlearned(parts: Array) -> Array:
	return _on_trunk(parts).filter(func(piece: Array) -> bool: return not _worn_learned.has(piece[0]))


## The outlines of `pieces` (`unlearned`), in their order: a walk over every
## corner, 20 ms for a heavy frame. Any thread; `keep_worn` then keeps them.
static func learn_worn(pieces: Array) -> Array:
	return pieces.map(_outline_of)


static func keep_worn(pieces: Array, outlines: Array) -> void:
	for i in pieces.size():
		_worn_learned[pieces[i][0]] = outlines[i]


static func _outline_of(piece: Array) -> PackedFloat32Array:
	var at: Transform3D = piece[2]
	var out := PackedFloat32Array()
	out.resize(int(piece[5]) * int(piece[6]))
	for corners: PackedVector3Array in piece[1]:
		for v in corners:
			_reach_out(out, at * v, piece[3], piece[4], piece[6])
	return out


func _trunk_slices() -> int:
	return int(ceil((clear_high - clear_low) / clear_band))


## What the body's own skin makes of the outline, and how slim its upper arms
## are (`_slim`), by the parts it is made of, their rig and its size: a walk
## over every corner of the body, so every body alike shares the first one's.
static var _skins_learned := {}


## Takes the body's own skin into the outline (`learn_trunk`).
func _learn_skin(chest_rest: Transform3D) -> void:
	var skins := []
	var key := [chest_rest, snappedf(_unit(), 0.0001), clear_low, clear_high, clear_band, clear_bins, upper_radius, slim_most]
	for bone: int in [_upper, _forearm, _off_upper, _off_forearm]:
		key.append(skeleton.get_bone_global_rest(bone) if bone >= 0 else null)
	for node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or mi.mesh == null or not String(mi.name) in ["PartBody", "PartLegs"]:
			continue
		var at := mi.transform if mi.get_parent() == skeleton \
				else skeleton.global_transform.affine_inverse() * mi.global_transform
		skins.append([mi, at])
		key.append_array([mi.mesh.get_instance_id(), mi.skin.get_instance_id(), at])
	var known: Variant = _skins_learned.get(hash(key))
	if known != null:
		_trunk = (known[0] as PackedFloat32Array).duplicate()
		_slim = known[1]
		return
	var trunk_bones := ["Chest", "Torso", "Abdomen", "Hips", "Neck"]
	var thick := 0.0
	var around := 0
	for found: Array in skins:
		var mi: MeshInstance3D = found[0]
		var at: Transform3D = found[1]
		# Whose each bind is: 1 the trunk's, 2 an upper arm's.
		var owners := PackedByteArray()
		owners.resize(mi.skin.get_bind_count())
		for i in mi.skin.get_bind_count():
			var bone := skeleton.find_bone(mi.skin.get_bind_name(i)) if mi.skin.get_bind_name(i) != "" else mi.skin.get_bind_bone(i)
			var owner := skeleton.get_bone_name(bone) if bone >= 0 else ""
			owners[i] = 1 if owner in trunk_bones else (2 if owner.begins_with("UpperArm") else 0)
		for surface in mi.mesh.get_surface_count():
			var arr := MeshArrays.of(mi.mesh, surface)
			if arr[Mesh.ARRAY_BONES] == null:
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / maxi(1, verts.size())
			for k in verts.size():
				var trunk_w := 0.0
				var arm_w := 0.0
				for j in per:
					var owner := owners[bones[k * per + j]]
					if owner == 1:
						trunk_w += weights[k * per + j]
					elif owner == 2:
						arm_w += weights[k * per + j]
				if trunk_w > 0.5:
					_widen(chest_rest * (at * verts[k]))
				elif arm_w > 0.5:
					var off := _off_upper_arm(at * verts[k])
					if off >= 0.0:
						thick += off
						around += 1
	_slim = clampf(upper_radius - thick / around / _unit(), 0.0, slim_most) if around > 0 else 0.0
	_skins_learned[hash(key)] = [_trunk.duplicate(), _slim]


## Works out `_trunk_reach` and `_slice_reach` once the outline is learned,
## so asking how deep a point is (many times a pose) reads one bin.
func _learn_reach() -> void:
	_trunk_reach.resize(_trunk.size())
	_slice_reach.resize(_trunk.size() / clear_bins)
	for slice in _slice_reach.size():
		var most := 0.0
		for b in clear_bins:
			var reach := 0.0
			for k in [-1, 0, 1]:
				reach = maxf(reach, _trunk[slice * clear_bins + posmod(b + k, clear_bins)])
			_trunk_reach[slice * clear_bins + b] = reach
			most = maxf(most, reach)
		_slice_reach[slice] = most


## Pulls the outline in so `at` (the chest's rest frame), `radius` thick,
## is just clear of it.
func _carve(at: Vector3, radius: float) -> void:
	var slice := int(floor((at.y - clear_low) / clear_band))
	if slice < 0 or slice * clear_bins >= _trunk.size():
		return
	var b := _bin(at)
	var room := maxf(Vector2(at.x, at.z).length() - radius - 0.002, 0.0)
	for k in [-1, 0, 1]:
		var i := slice * clear_bins + posmod(b + k, clear_bins)
		_trunk[i] = minf(_trunk[i], room)


func _is_arm_bone(bone: String) -> bool:
	for arm: String in ["Shoulder", "UpperArm", "LowerArm", "Wrist", "Thumb", "Index", "Middle", "Ring", "Pinky"]:
		if bone.begins_with(arm):
			return true
	return false


## How far forward (metres) the eyes come over the armor in the sights,
## fully aimed.
func ads_forward() -> float:
	return maxf(0.0, _front_off - ads_front_from) * ads_front_ahead * _unit()


## Takes a point (the chest's rest frame) into the outline.
func _widen(at: Vector3) -> void:
	_reach_out(_trunk, at, clear_low, clear_band, clear_bins)


## Takes a point into `outline`, `bins` round each slice, `band` high, from
## `low` up.
static func _reach_out(outline: PackedFloat32Array, at: Vector3, low: float, band: float, bins: int) -> void:
	var slice := int(floor((at.y - low) / band))
	if slice < 0 or slice * bins >= outline.size():
		return
	var i := slice * bins + _bin_of(at, bins)
	outline[i] = maxf(outline[i], Vector2(at.x, at.z).length())


func _bin(at: Vector3) -> int:
	return _bin_of(at, clear_bins)


static func _bin_of(at: Vector3, bins: int) -> int:
	return posmod(int(floor((atan2(at.z, at.x) + PI) / TAU * bins)), bins)


## How far `at` (the skeleton's space, at rest) is from the bone of the upper
## arm it is on, over that arm's lower half; -1 anywhere else.
func _off_upper_arm(at: Vector3) -> float:
	for bones: Array in [[_upper, _forearm], [_off_upper, _off_forearm]]:
		if bones.has(-1):
			continue
		var from := skeleton.get_bone_global_rest(bones[0]).origin
		var bone := skeleton.get_bone_global_rest(bones[1]).origin - from
		var along := (at - from).dot(bone) / bone.length_squared()
		if along > 0.5 and along < 0.95:
			return (at - from - bone * along).length()
	return -1.0


## How far the outline reaches at `c` (the chest's rest frame), eased from
## the middle of one bin to the next; an empty bin leaves it to the other.
func _between(c: Vector3, slice: int) -> float:
	var turn := (atan2(c.z, c.x) + PI) / TAU * clear_bins - 0.5
	var bin := floori(turn)
	var a := _trunk[slice * clear_bins + posmod(bin, clear_bins)]
	var b := _trunk[slice * clear_bins + posmod(bin + 1, clear_bins)]
	return lerpf(a, b, turn - bin) if a > 0.0 and b > 0.0 else maxf(a, b)


## How far `at` (the skeleton's space) is inside the trunk's outline, with
## `radius` of its own; 0 or less is clear. Where the outline is empty (a
## bin carved to nothing by the armpit, or above or below it all) it gives
## `empty`: 0, just touching, for the elbow's swing (`_swivel_clear` holds
## its turn there rather than easing back into the chest's side on a
## strafe, `tests/hold_steady_tests.gd`), and -INF, clear by any distance,
## for the search (`_clear_cost`: read as touching, `clear_margin` turned a
## resting knife arm's elbow out to dodge empty space, and the turn unwound
## through the overhead cut and bent it, `tests/melee_orientation_tests.gd`).
func _depth(at: Vector3, radius: float, chest: Transform3D, empty := 0.0) -> float:
	return _deeper(-INF, at, radius, chest, empty)


## The deeper of `worst` and how deep `at` is (`_depth`). A point too far
## out to be deeper than `worst` anywhere round its slice is known without
## finding its bin: most are, and these are asked for on every pose.
func _deeper(worst: float, at: Vector3, radius: float, chest: Transform3D, empty: float) -> float:
	var c := chest * at
	var slice := int(floor((c.y - clear_low) / clear_band))
	if slice < 0 or slice >= _slice_reach.size():
		return maxf(worst, empty)
	var out := Vector2(c.x, c.z).length()
	if empty <= worst and _slice_reach[slice] + radius - out <= worst:
		return worst
	var reach := _between(c, slice) if _close else _trunk_reach[slice * clear_bins + _bin(c)]
	return maxf(worst, empty if reach <= 0.0 else reach + radius - out)


## The deepest any point down the arm goes into the trunk, with the elbow
## where a two-bone reach from `shoulder` to `hand` bent toward `pole` puts
## it. The top of the upper arm is in the shoulder, so it starts halfway.
## `empty` is what a point over empty outline gives (`_depth`), `unit` a
## metre (`_unit`) where the caller has it.
func _arm_depth(shoulder: Vector3, hand: Vector3, pole: Vector3, upper: float, fore: float, chest: Transform3D, empty := 0.0,
		unit := 0.0) -> float:
	var elbow := _elbow(shoulder, hand, pole, upper, fore)
	if unit <= 0.0:
		unit = _unit()
	var worst := _deeper(-INF, hand, hand_radius * unit, chest, empty)
	var radius := (upper_radius + _arm_extra.x) * unit
	var above := (upper_radius - _slim) * unit if _close else radius
	for t: float in ARM_UPPER_AT:
		worst = _deeper(worst, shoulder.lerp(elbow, t), above if t < 1.0 else radius, chest, empty)
	radius = (fore_radius + _arm_extra.y) * unit
	for t: float in FORE_AT:
		worst = _deeper(worst, elbow.lerp(hand, t), radius, chest, empty)
	return worst


## The deepest any point of an arm posed shoulder, elbow, wrist goes in.
func _posed_depth(shoulder: Vector3, elbow: Vector3, hand: Vector3, chest: Transform3D) -> float:
	var worst := -INF
	var unit := _unit()
	var radius := (upper_radius + _arm_extra.x) * unit
	var above := (upper_radius - _slim) * unit if _close else radius
	for t: float in POSED_UPPER_AT:
		worst = _deeper(worst, shoulder.lerp(elbow, t), above if t < 1.0 else radius, chest, 0.0)
	radius = (fore_radius + _arm_extra.y) * unit
	for t: float in FORE_AT:
		worst = _deeper(worst, elbow.lerp(hand, t), radius, chest, 0.0)
	return worst


## After both arms have reached (`_keep_clear` steers them as they do, from
## where it reckons they will be): any arm still in the trunk has its elbow
## swung round the line from its shoulder to its wrist, the fewest degrees
## that clear it (`clear_swivel_step` at a time, to `clear_swivel_max`),
## eased (`clear_swivel_rate`, quick: the arm can sweep into the trunk in a
## few frames). The wrist keeps its place and its turn, so
## the weapon stays where it was put and the hand where it holds.
func _swivel_clear() -> void:
	_close = _boxing()
	var dt := maxf(_clear_dt, 1.0 / 240.0)
	var on := keep_clear and not _trunk.is_empty() and _chest >= 0 and actor != null \
			and (actor.get_active_weapon() is MeleeWeapon or actor.get_active_weapon() is Gun) and not actor.is_dead
	var chest := skeleton.get_bone_global_pose(_chest).affine_inverse() if on else Transform3D.IDENTITY
	var clip_both := actor != null and _clip_both(actor.get_active_weapon() as MeleeWeapon)
	for which in 2:
		var upper := _upper if which == 0 else _off_upper
		var fore := _forearm if which == 0 else _off_forearm
		var wrist := _wrist if which == 0 else _off_wrist
		var want := 0.0
		var still_in := false
		if on and upper >= 0 and fore >= 0 and wrist >= 0:
			var s := skeleton.get_bone_global_pose(upper).origin
			var e := skeleton.get_bone_global_pose(fore).origin
			var w := skeleton.get_bone_global_pose(wrist).origin
			var line := (w - s).normalized() if w.distance_to(s) > 0.001 else Vector3.DOWN
			var now: float = _swivel[which]
			var turned := s + (e - s).rotated(line, now)
			want = now
			var here := _posed_depth(s, turned, w, chest) if fine else 0.0
			still_in = here > 0.0
			if still_in:
				_swivel_free[which] = 0.0
			if not fine:
				pass
			elif clip_both:
				# Keyed with the whole body round it: only what is well in
				# (another body's, or armor) is swung out, the least that
				# does, from where the clip has the elbow. Swung on from the
				# last turn, both elbows winged out through a long windup.
				want = _clip_swivel(s, e, w, line, chest)
			elif here > 0.0:
				# The nearest turn from where it is that clears it, the way
				# it turned last first, as far as it can swing in a frame;
				# else the clearest of those. In a fight all the way round:
				# a swing wound up at the start of a cut held the arm in the
				# armor on the way out of it, the clear side out of reach.
				# (From rest it tries out from the body first: the right elbow
				# swung in across the chest's side before it came back out.)
				var side := signf(now) if now != 0.0 else (-1.0 if which == 0 else 1.0)
				var best := here
				var reach := mini(ceili(clear_swivel_rate * dt / clear_swivel_step), 10)
				if _quick():
					reach = ceili((clear_swivel_max + absf(now)) / clear_swivel_step)
				for k in range(1, reach + 1):
					var found := false
					for sign: float in [side, -side]:
						var turn := clampf(now + sign * k * clear_swivel_step, -clear_swivel_max, clear_swivel_max)
						var depth := _posed_depth(s, s + (e - s).rotated(line, turn), w, chest)
						if depth < best - clear_swivel_gain or (depth <= 0.0 and depth < best):
							best = depth
							want = turn
						if depth <= 0.0:
							found = true
							break
					if found:
						break
			elif now != 0.0:
				# Clear: back toward none a step at a time while it stays so.
				var back := move_toward(now, 0.0, clear_swivel_step)
				_swivel_free[which] += dt
				var wait := clear_swivel_wait_gun if which == 0 and actor.get_active_weapon() is Gun else clear_swivel_wait
				if not _quick() and _swivel_free[which] < wait:
					pass
				elif _posed_depth(s, s + (e - s).rotated(line, back), w, chest) <= -clear_swivel_margin * _unit():
					want = back
				else:
					_swivel_free[which] = 0.0
		# Back toward none slowly once clear; but while still in the trunk
		# and turning back is what clears it (an elbow left raised from a
		# crouch, then stood up to aim), at the clearing pace.
		var easing_back := absf(want) < absf(_swivel[which]) and signf(want) == signf(_swivel[which]) and not still_in
		var rate := clear_swivel_back_rate if easing_back \
				else (clear_swivel_rate if _quick() else clear_swivel_hold_rate)
		if clip_both:
			rate = clip_swivel_rate
		var eased := move_toward(_swivel[which], want, rate * dt)
		if not _quick():
			# Held (not cutting), the swing round speeds up and slows down
			# again (`clear_swivel_accel`): at a set pace from rest it
			# jerked a sprinting free arm's elbow out the frame it began.
			var a := clear_swivel_accel * dt * dt
			var gap := want - _swivel[which]
			var wish := signf(gap) * minf(rate * dt, sqrt(2.0 * a * absf(gap)))
			var v := move_toward(_swivel_speed[which], wish, a)
			if absf(v) > absf(gap):
				v = gap
			_swivel_speed[which] = v
			eased = _swivel[which] + v
		else:
			_swivel_speed[which] = eased - _swivel[which]
		_swivel[which] = eased
		if absf(eased) < 0.0001 or upper < 0 or wrist < 0:
			continue
		var s := skeleton.get_bone_global_pose(upper).origin
		var keep := skeleton.get_bone_global_pose(wrist)
		var line := (keep.origin - s).normalized() if keep.origin.distance_to(s) > 0.001 else Vector3.DOWN
		var turn := Basis(line, eased)
		var arm := skeleton.get_bone_global_pose(upper)
		skeleton.set_bone_global_pose(upper, Transform3D(turn * arm.basis, arm.origin))
		skeleton.set_bone_global_pose(wrist, keep)


## The least turn of a two-hander's clip elbow that leaves its arm no more
## than `clip_swivel_slack` in the trunk, up to `clip_swivel_most`.
func _clip_swivel(s: Vector3, e: Vector3, w: Vector3, line: Vector3, chest: Transform3D) -> float:
	var slack := clip_swivel_slack * _unit()
	var best := _posed_depth(s, e, w, chest)
	var turn := 0.0
	var steps := ceili(clip_swivel_most / clear_swivel_step)
	for k in range(1, steps + 1):
		if best <= slack:
			break
		for sign: float in [1.0, -1.0]:
			var depth := _posed_depth(s, s + (e - s).rotated(line, sign * k * clear_swivel_step), w, chest)
			if depth < best:
				best = depth
				turn = sign * k * clear_swivel_step
	return turn


## Both wrists eased into range on a body whose joint limits are kept.
func _ease_wrists() -> void:
	_keep_for_pose(null)
	var skin := get_parent()
	var limits: JointLimits = skin.joint_limits if skin != null and "joint_limits" in skin else null
	if limits != null and not limits.limit_enabled:
		limits = null
	wrist_ease.ease_wrists(limits, _clear_dt)


static func _elbow(shoulder: Vector3, hand: Vector3, pole: Vector3, upper: float, fore: float) -> Vector3:
	var line := hand - shoulder
	var d := clampf(line.length(), 0.001, upper + fore - 0.001)
	var n := line.normalized() if line.length() > 0.0001 else Vector3.DOWN
	var along := (upper * upper - fore * fore + d * d) / (2.0 * d)
	var out := sqrt(maxf(upper * upper - along * along, 0.0))
	var bend := (pole - shoulder) - n * n.dot(pole - shoulder)
	bend = bend.normalized() if bend.length() > 0.0001 else n.cross(Vector3.RIGHT).normalized()
	return shoulder + n * along + bend * out


## Before arm `which` (0 the weapon arm, 1 the off arm) reaches: steers its
## elbow, and if need be its hand, out of the trunk (see `clear_bins`).
func _keep_clear(which: int) -> void:
	if which == 1:
		_carry_off_elbow()
	_keep_clear_now(which)
	_steady_off_pole(which)


## The off elbow of a weapon in both hands: it comes round to its pole's
## side of the arm at no more than `off_bend_rate`, and not at all while the
## arm points nearly straight away from the pole, where which side that is
## means nothing. Taken as it came, a hammer's windup carried the hand
## across that line and the elbow flipped right over in one frame.
func _carry_off_elbow() -> void:
	if actor == null or skeleton == null or _off_upper < 0 or _off_spot == Vector3.INF or _off_weight <= 0.05 \
			or _watch > 0.05 or _helm > 0.05:
		_off_bend = Vector3.INF
		return
	var to_actor := actor.global_transform.affine_inverse()
	var shoulder := to_actor * (skeleton.global_transform * skeleton.get_bone_global_pose(_off_upper).origin)
	var line := to_actor * _off_target.global_position - shoulder
	var to_pole := to_actor * _off_pole.global_position - shoulder
	if line.length() < 0.01 or to_pole.length() < 0.01:
		return
	var along := line.normalized()
	var side := to_pole - along * to_pole.dot(along)
	var bend := side.normalized()
	if _off_bend != Vector3.INF:
		var kept := (_off_bend - along * _off_bend.dot(along)).normalized()
		if kept != Vector3.ZERO:
			var sure := smoothstep(off_bend_sure.x, off_bend_sure.y, side.length() / to_pole.length())
			var most := off_bend_rate * maxf(_clear_dt, 1.0 / 240.0) * sure
			var turn := kept.signed_angle_to(bend, along) if bend != Vector3.ZERO else 0.0
			bend = kept.rotated(along, clampf(turn, -most, most))
	if bend == Vector3.ZERO:
		return
	_off_bend = bend
	var at := shoulder + line * 0.5 + bend * to_pole.length()
	_off_pole.global_position = _off_pole.global_position.lerp(actor.global_transform * at, _off_weight)


## An arm holding still has its elbow's way eased in the actor's frame
## (`pole_hold_rate`, a second): the clip's elbow and the clear's turns
## moved it a third of a radian in a frame through a jog's stride
## (`tests/hold_steady_tests.gd`). Through a cut it follows at
## `pole_cut_rate`, all but at once; an off hand reaching for anything but
## a handle or a gun (a crate, the watch, the helmet) is left alone.
func _steady_off_pole(which: int) -> void:
	if actor == null:
		return
	var pole := _pole if which == 0 else _off_pole
	var holding := true
	if which == 1:
		holding = ((_off_spot != Vector3.INF and maxf(_off_weight, _hilt) > 0.05) \
				or (actor.get_active_weapon() is Gun and _support > 0.5)) and _watch < 0.05 and _helm < 0.05
	var local := actor.global_transform.affine_inverse() * pole.global_position
	var was: Vector3 = _pole_eased[which]
	if holding and was != Vector3.INF:
		var dt := maxf(_clear_dt, 1.0 / 240.0)
		var rate := pole_cut_rate if _quick() else pole_hold_rate
		local = was.lerp(local, 1.0 - exp(-rate * dt))
		pole.global_position = actor.global_transform * local
	_pole_eased[which] = local


func _keep_clear_now(which: int) -> void:
	_close = _boxing()
	if which == 0:
		_note_unpulled()
	var ik := reach_ik if which == 0 else off_ik
	var target := _target if which == 0 else _off_target
	var pole_node := _pole if which == 0 else _off_pole
	var upper := _upper if which == 0 else _off_upper
	var fore := _forearm if which == 0 else _off_forearm
	var wrist := _wrist if which == 0 else _off_wrist
	var collar := skeleton.get_bone_parent(upper) if skeleton != null and upper >= 0 else -1
	# A gun is kept clear the same way (a carry across the chest, the
	# forearms on the plate, `--hold-clip-only`), but its hands stay on it:
	# the weapon hand moves it out (the gun is placed from that hand, the
	# off hand follows it), never while it is up at the eye.
	var gun := actor != null and actor.get_active_weapon() is Gun and _held_this_pass(actor.get_active_weapon() as Gun)
	if which == 0 and not gun and ik != null and upper >= 0 and fore >= 0 and wrist >= 0 and actor != null \
			and actor.get_active_weapon() is Gun and not actor.is_dead and ik.influence > 0.0:
		# A power weapon's hand is kept from locking straight: reached out
		# to the full length of the arm the elbow's way was lost and it
		# flipped over in a frame.
		_clear_want[which] = Vector3i.ZERO
		_clear_now[which] = Vector3.ZERO
		_clear_take[which] = 0.0
		var at := skeleton.global_transform.affine_inverse() * target.global_position
		var from := skeleton.get_bone_global_pose(upper).origin
		target.global_position = skeleton.global_transform * _soft_reach(at, from, upper_len_now(upper, fore, wrist), which)
		return
	var armed := ik != null and upper >= 0 and fore >= 0 and wrist >= 0 \
			and collar >= 0 and actor != null and (actor.get_active_weapon() is MeleeWeapon or gun) and not actor.is_dead
	var on := keep_clear and armed and not _trunk.is_empty()
	# A gun's free off arm (a sidearm at a sprint) swings as the run keyed
	# it, clear of the trunk: taken over to be cleared it flicked between
	# the clip and the reach (`tests/hold_steady_tests.gd`).
	var off_free := gun and which == 1 and not (gun_off_on_handle and _support > 0.5)
	if armed and off_free:
		_clear_want[which] = Vector3i.ZERO
		_clear_now[which] = Vector3.ZERO
		_clear_take[which] = 0.0
		return
	# Up at the eye the weapon hand goes where the sights need it: taken
	# over by the reach (the hand blended from the clip's and held out),
	# the sight sat 12 cm ahead of the eye and off to the side, the aim's
	# correction wound up to its limit.
	# (Kept clear by its elbow and shoulder alone: `sighted`.)
	var sighted := armed and gun and which == 0 and _ads > 0.05
	if armed and not on:
		# Nothing to keep clear of (no outline learned yet, or `keep_clear`
		# off): the arms are still kept bent and the free off hand still
		# rides the chest.
		_bent_only(which, ik, target, upper, fore, wrist)
		return
	var want: Vector3i = _clear_want[which]
	if not on:
		want = Vector3i.ZERO
	var held := ik.influence if ik != null else 0.0
	# The empty hand beside a carried weapon swings as the gait keyed it, clear
	# of the trunk, as a gun's does: taken over to be cleared at the back of
	# each stride, its elbow leapt 45 degrees in a frame.
	var hangs := which == 1 and free_hand and not gun and held <= 0.0
	var dt := maxf(_clear_dt, 1.0 / 240.0)
	var to_skeleton := skeleton.global_transform.affine_inverse()
	var shoulder := Vector3.ZERO
	var hand := Vector3.ZERO
	var pole := Vector3.ZERO
	var out := Vector3.ZERO
	var up := Vector3.UP
	var forth := 0.0
	var ride := Vector3.ZERO
	var bulk := Vector3.ZERO
	# This frame's placing of the weapon put the off hand on its handle.
	var in_both := actor != null and _clip_both(actor.get_active_weapon() as MeleeWeapon)
	var on_handle := which == 1 and ((_off_spot != Vector3.INF and (in_both or maxf(_off_weight, _hilt) > 0.05)) \
			or (gun and gun_off_on_handle and _support > 0.5 and _watch < 0.5 and _helm < 0.5))
	var unit := _unit()
	if on:
		shoulder = skeleton.get_bone_global_pose(upper).origin
		# Where the arm will be: the clip's arm, taken toward the reach as
		# far as the reach holds it (an arm the clip alone moves, the off
		# arm beside a one-handed weapon, is kept clear the same way).
		var clip_elbow := skeleton.get_bone_global_pose(fore).origin
		var clip_hand := skeleton.get_bone_global_pose(wrist).origin
		var bent := clip_elbow - Geometry3D.get_closest_point_to_segment_uncapped(clip_elbow, shoulder, clip_hand)
		var clip_pole := clip_elbow + bent.normalized() * 0.3 if bent.length() > 0.001 else to_skeleton * pole_node.global_position
		var reach_to := to_skeleton * target.global_position
		# (Not a weapon in both hands: its head's path is the cut, and a
		# heavy head carried along the lunge would lead flat on.)
		var two_hands: bool = look != null and look.is_two_handed(actor.get_active_weapon())
		if which == 0 and gun:
			pass
		elif which == 0 and not two_hands:
			ride = _ride(held)
			reach_to += ride
		elif which == 0:
			_ride(0.0)
			# Through a kick the body leans hard over its leg: a weapon
			# carried in both hands is held out with the chest, turn and
			# all (the off hand follows it on the handle), eased in and
			# out. (A katana held ready keeps its hold: ridden, its off
			# arm folded into the chest instead.)
			var kicking: bool = (actor.get_active_weapon() as MeleeWeapon).is_kicking() and _carry > 0.5
			_kick_ride = move_toward(_kick_ride, 1.0 if kicking else 0.0, dt * kick_ride_rate)
			if _kick_ride > 0.0:
				reach_to = reach_to.lerp(_ride_off(reach_to, held), smoothstep(0.0, 1.0, _kick_ride))
		elif not on_handle:
			reach_to = _ride_off(reach_to, held)
		hand = clip_hand.lerp(reach_to, held)
		# Armor stands off the chest: a hand in front of it is held out as
		# much further (not a weapon in both hands: the off hand could not
		# follow it).
		var chest_now := skeleton.get_bone_global_pose(_chest)
		var flat := chest_now.affine_inverse() * hand
		var from_middle := chest_now.basis * Vector3(flat.x, 0.0, flat.z)
		var both: bool = gun or two_hands
		if not both and _bulk > 0.0 and from_middle.length() > 0.0001:
			bulk = from_middle.normalized() * _bulk * unit * held
		pole = clip_pole.lerp(to_skeleton * pole_node.global_position, held)
		var upper_len := clip_elbow.distance_to(shoulder)
		var fore_len := clip_hand.distance_to(clip_elbow)
		var chest_pose := chest_now
		var chest := chest_pose.affine_inverse()
		_clear_reach = (upper_len + fore_len) * 0.97
		# Out of the trunk for a hand: ahead of the chest (which leans and
		# turns through a swing) and away from its middle.
		var ahead := (chest_pose.basis * skeleton.get_bone_global_rest(_chest).basis.inverse() \
				* (to_skeleton.basis * -actor.global_basis.z)).normalized()
		var c := chest * hand
		var away := chest_pose.basis * Vector3(c.x, 0.0, c.z)
		out = (ahead + (away.normalized() if away.length() > 0.0001 else ahead)).normalized()
		# The shoulder comes forward round the collar bone (the body's up).
		up = (to_skeleton.basis * actor.global_basis.y).normalized()
		var root := skeleton.get_bone_global_pose(collar).origin
		forth = signf(up.cross(shoulder - root).dot(ahead))
		# Both hands on the handle stay where they hold it (the off hand
		# could not follow the weapon hand further out); a free off hand
		# moves out only a little.
		var pushes := 0 if on_handle else (CLEAR_PUSH_STEPS if which == 0 else CLEAR_PUSH_STEPS / 2)
		if which == 0 and both and not gun:
			pushes = 0
		# (Not up at the eye, nor drawn in off a wall: pushed out, its
		# muzzle went back into the wall, `tests/gun_hold_tests.gd`.)
		if gun and (_ads > 0.05 or _pose().blocked > 0.05):
			pushes = 0
		# Both hands on a handle round the shoulders further forward.
		var forths := CLEAR_FORTH_STEPS * 3 / 2 if both else CLEAR_FORTH_STEPS
		# A step a frame toward the least that clears it (`_clear_cost`):
		# the elbow turned, the hand moved out, the shoulder brought forward,
		# each eased back off once it is not needed.
		# Up at the eye the weapon shoulder comes forward into the stock
		# (where else the search, starting from wherever the last move
		# left it, could settle on a winged elbow instead).
		if sighted:
			want.z = maxi(want.z, forths)
		# (Reckoned with the armor's stand-off in, where the reach will
		# put the hand: without, it settled the shoulder back on a hand
		# nearer the chest than any it holds, and an attack from there
		# swung the arm into the plate, `tests/arm_clear_tests.gd`.)
		var arm := _reckon
		arm.shoulder = shoulder
		arm.root = root
		arm.hand = hand + bulk
		arm.pole = pole
		arm.out = out
		arm.up = up
		arm.forth = forth
		arm.upper = upper_len
		arm.fore = fore_len
		arm.chest = chest
		arm.unit = unit
		if which == 0:
			# (Only lowered: raised in a fight it stays quick to answer.)
			_time_gun_still(hand, dt, gun and pushes > 0 and _gun_carry > 0.99)
			if fine:
				_settle_gun(arm, pushes, forths)
			if _gun_settled:
				want = Vector3i(roundi(_gun_rest.x), roundi(_gun_rest.y), roundi(_gun_rest.z))
		# (What is no longer allowed is let go: a wall takes the push away.)
		if which == 0 and gun:
			want.y = mini(want.y, pushes)
		# (And a shoulder that came further forward for the fore end than
		# the search may take it, or the search, which only steps within
		# its limits, could never let it back: one stretch for the gun left
		# the off shoulder 57 degrees forward for good.)
		if which == 1 and gun:
			forths = mini(forths, gun_off_forth_steps)
			want.z = mini(want.z, forths)
		if hangs:
			want = Vector3i.ZERO
		elif fine and not (which == 0 and _gun_settled):
			want = _clear_search(want, arm, pushes, forths)
		if gun and on_handle:
			# The off shoulder comes forward round its collar bone until
			# the hand holds the fore end with the elbow bent (a bladed
			# stance), rather than the hand sliding back toward the trigger.
			# (A two-handed handle keeps its keyed reach: brought forward
			# and held short, the off fist left the katana's handle mid-cut,
			# `tests/view_match_tests.gd`.)
			var goal_len := (upper_len + fore_len) * off_gun_reach
			var need := want.z
			while need < gun_off_forth_steps \
					and (root + (shoulder - root).rotated(up, forth * need * clear_forth_step)).distance_to(hand) > goal_len:
				need += 1
			want.z = maxi(want.z, need)
		_clear_want[which] = want
	var eased: Vector3 = _clear_now[which]
	var goal := Vector3(want.x * clear_turn_step, want.y * clear_push_step, want.z * clear_forth_step)
	if which == 0 and _gun_settled:
		goal = _gun_rest * Vector3(clear_turn_step, clear_push_step, clear_forth_step)
	# (Held, not cutting, the elbow turns slower: at the cut's pace a held
	# gun's elbow was seen swinging round its arm, `clear_hold_turn_rate`.)
	var turn_rate := clear_turn_rate if _quick() else clear_hold_turn_rate
	# (A gun's clear keeps the quick pace: its off shoulder comes forward
	# to reach the fore end, and slower the hand fell short of it.)
	var slow := not _quick() and not gun and not on_handle
	var push_rate := clear_hold_push_rate if slow else clear_push_rate
	# (Its weapon hand's push does not: with the stride at the edge of
	# needing it, the gun went 5 cm out or back in two frames and threw the
	# off arm's elbow, `tests/hold_steady_tests.gd`.)
	if which == 0 and gun and not _quick():
		push_rate = clear_hold_push_rate
	if which == 0 and gun and _gun_settled and not _quick():
		push_rate = gun_settle_rate
	var forth_rate := clear_hold_forth_rate if slow else clear_forth_rate
	eased = Vector3(move_toward(eased.x, goal.x, turn_rate * dt), move_toward(eased.y, goal.y, push_rate * dt),
			move_toward(eased.z, goal.z, forth_rate * dt))
	_clear_now[which] = eased
	if not on:
		return
	if eased.is_zero_approx():
		# Nothing in the way, but the arm is still kept from locking out
		# straight (`soft_reach`), and a free off hand rides the chest it
		# guards: held in the actor's frame, it was left behind as the
		# chest leaned into a cut, and folded up into the shoulder.
		var free_off := which == 1 and not on_handle
		# (The weapon hand with its ride, as the eased reach below takes
		# it: without, the hand jumped the ride's length each time the
		# reach came in or let go on a jog.)
		var at: Vector3 = hand + bulk if free_off else to_skeleton * target.global_position + ride
		# An arm the clip was moving (a sprint's swing) that the reach took
		# over to clear it is let go to the clip again gradually, from
		# where it would have been, so the elbow never snaps back.
		var taken := move_toward(_clear_take[which], 0.0, dt * clear_take_rate)
		_clear_take[which] = taken
		if taken > held and not on_handle and not sighted:
			ik.influence = taken
			at = hand + bulk if free_off else hand
		# (A katana carried with both hands on its hilt too: held in like a free
		# hand it was 10 cm short, but not while there was anything to clear.)
		if on_handle and not gun and (in_both or maxf(_off_weight, _hilt) > 0.5):
			target.global_position = skeleton.global_transform * _hand_on_haft(at, shoulder, upper_len_now(upper, fore, wrist))
			return
		if gun and on_handle:
			target.global_position = skeleton.global_transform * _short_of_straight(at, shoulder, upper_len_now(upper, fore, wrist))
			return
		# A gun hand holds the gun where its hold put it, steadied with
		# the eyes, only kept short of the arm's full length (eased in
		# short of it as the stride swung the shoulder, the carried gun
		# bobbed 4 cm in the view, `tests/camera_tests.gd`).
		if gun and which == 0:
			if not sighted:
				target.global_position = skeleton.global_transform * _short_of_straight(at, shoulder, upper_len_now(upper, fore, wrist), gun_hand_reach)
			return
		target.global_position = skeleton.global_transform * _soft_reach(at, shoulder, upper_len_now(upper, fore, wrist), which)
		return
	# The reach takes the whole arm over, from where it would have been.
	if eased.z > 0.0:
		var collar_pose := skeleton.get_bone_global_pose(collar)
		var turn := Basis(up, forth * eased.z)
		skeleton.set_bone_global_pose(collar, Transform3D(turn * collar_pose.basis, collar_pose.origin))
		shoulder = collar_pose.origin + turn * (shoulder - collar_pose.origin)
	# The armor's stand-off comes in with the reach that clears it, as
	# far as it has eased in: taken in whole the hand jumped it the frame
	# the reach began (`tests/hold_steady_tests.gd`, a jogging guard).
	var share := clampf(maxf(maxf(absf(eased.x) / clear_turn_step, eased.y / clear_push_step), eased.z / clear_forth_step), 0.0, 1.0)
	var to_hand: Vector3 = hand + bulk * share + out * eased.y * unit
	if to_hand.distance_to(shoulder) > _clear_reach:
		to_hand = shoulder + (to_hand - shoulder).normalized() * _clear_reach
	# (A gun's hand only short of straight, as above.)
	if gun and which == 0:
		to_hand = _short_of_straight(to_hand, shoulder, _clear_reach / 0.97, gun_hand_reach)
	else:
		to_hand = _soft_reach(to_hand, shoulder, _clear_reach / 0.97, which)
	var line := (to_hand - shoulder).normalized() if to_hand.distance_to(shoulder) > 0.0001 else Vector3.DOWN
	var from := skeleton.global_transform
	pole_node.global_position = from * (shoulder + (pole - shoulder).rotated(line, eased.x))
	if sighted:
		# The hand stays on the sights; only the elbow and shoulder moved.
		_clear_take[which] = held
		return
	if not on_handle:
		target.global_position = from * to_hand
	elif gun:
		target.global_position = from * _short_of_straight(to_skeleton * target.global_position, shoulder, _clear_reach / 0.97)
	elif in_both or maxf(_off_weight, _hilt) > 0.5:
		# As with nothing in the way (above): left out here, the hand jumped
		# and the elbow with it each time the clear came in or let go.
		target.global_position = from * _hand_on_haft(to_skeleton * target.global_position, shoulder, _clear_reach / 0.97)
	# Taken over from the clip gradually too (`clear_take_rate`).
	# (Not through a cut: the swing carries the arm into the armor in a
	# few frames, and eased in it was through before the reach had it,
	# `tests/arm_clear_tests.gd`.)
	if hangs:
		_clear_take[which] = move_toward(_clear_take[which], 0.0, dt * clear_take_rate)
		ik.influence = _clear_take[which]
		return
	_clear_take[which] = 1.0 if _quick() else maxf(move_toward(_clear_take[which], 1.0, dt * clear_take_rate), held)
	ik.influence = _clear_take[which]


## An off hand on a gun or a handle stays on it, but never quite at the arm's full
## length (`ads_reach` of it), where the elbow's way is lost and it flips
## over in a frame (`tests/hold_steady_tests.gd`); `length` in the
## skeleton's space.
func _short_of_straight(at: Vector3, shoulder: Vector3, length: float, share := -1.0) -> Vector3:
	var most := length * (ads_reach if share < 0.0 else share)
	return at if at.distance_to(shoulder) <= most else shoulder + (at - shoulder).normalized() * most


## The off hand of a weapon in both hands: held or on guard it stays right
## on the haft (eased in short of straight like a free hand, it sat 5 cm off
## a hammer's, `tests/grip_tests.gd`); through a blow it is eased in short,
## so the elbow keeps its bend as the haft whips round (`_haft_ease`).
func _hand_on_haft(at: Vector3, shoulder: Vector3, length: float) -> Vector3:
	var held := _short_of_straight(at, shoulder, length)
	# (A clip that holds it in both keys both arms, and brings the hands in
	# itself where one is short, `_off_arm_short`: eased in, the fist left it.)
	return held.lerp(_soft_reach(at, shoulder, length, 1), _haft_ease * (1.0 - smoothstep(0.0, 1.0, clip_weight)))


## `_keep_clear` with nothing to keep clear of: the free off hand rides the
## chest and both hands are kept from locking straight (`_soft_reach`).
func _bent_only(which: int, ik: SkeletonModifier3D, target: Node3D, upper: int, fore: int, wrist: int) -> void:
	var to_skeleton := skeleton.global_transform.affine_inverse()
	var at := to_skeleton * target.global_position
	var in_both := which == 1 and actor != null and _clip_both(actor.get_active_weapon() as MeleeWeapon)
	var free_off := which == 1 and not (_off_spot != Vector3.INF and (in_both or maxf(_off_weight, _hilt) > 0.05))
	if free_off:
		at = _ride_off(at, ik.influence)
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	if in_both and not free_off:
		target.global_position = skeleton.global_transform * _hand_on_haft(at, shoulder, upper_len_now(upper, fore, wrist))
		return
	target.global_position = skeleton.global_transform * _soft_reach(at, shoulder, upper_len_now(upper, fore, wrist), which)


## The length of an arm (shoulder to elbow to wrist) as the clip holds it,
## in the skeleton's space.
func upper_len_now(upper: int, fore: int, wrist: int) -> float:
	var s := skeleton.get_bone_global_pose(upper).origin
	var e := skeleton.get_bone_global_pose(fore).origin
	var w := skeleton.get_bone_global_pose(wrist).origin
	return s.distance_to(e) + e.distance_to(w)


## A weapon hand asked for right in front of the face (a backhand's windup
## drawn across the chin) is taken down under it, so the forearm passes in
## front of the chest and never fills the eyes' view; the same pose in every
## view. `at` is in the actor's frame, `aim` the view's pitch; the zone is
## the eyes' own, turned with the pitch, and eased at every edge so a hand
## moving through it never jumps. With `both` hands on a two-hander's clip
## the zone ends at the eyes and lets a cut through: taken down from over the
## forehead, an overhead's windup sat in front of the mouth, and the cut
## began at the chest.
func _clear_of_face(at: Vector3, aim: Basis, both := false) -> Vector3:
	var eye := Vector3(0.0, actor.eye_height, 0.0)
	var q := aim.inverse() * (at - eye)
	var below := -face_clear_below
	if q.y <= below:
		return at
	var across := (1.0 - smoothstep(face_clear_side.y, face_clear_side.y + 0.1, q.x)) \
			* smoothstep(face_clear_side.x - 0.1, face_clear_side.x, q.x)
	var ahead := smoothstep(-face_clear_ahead - 0.15, -face_clear_ahead, q.z) * (1.0 - smoothstep(-0.05, 0.1, q.z))
	var under_top := 1.0 - smoothstep(face_clear_above - 0.1, face_clear_above + 0.1, q.y)
	var share := across * ahead * under_top
	if both:
		share = across * ahead * (1.0 - smoothstep(-0.12, 0.02, q.y)) * (1.0 - _cutting)
	if share <= 0.0:
		return at
	q.y -= (q.y - below) * share
	return eye + aim * q


## The chest turned back square when a clip rolls a shoulder out in front of
## the eyes (a jab's lead shoulder, more so backing up as the gait leans the
## trunk), until it is no more than `shoulder_ahead_most` metres ahead of
## them (below 0: that far behind) or `shoulder_turn_most` is used: the
## shoulder stays under the chin instead of filling the bottom of the
## first-person view. The one pose for every view. Skeleton space.
## Turned about the body's upright line, which leaves the head where it is,
## and measured from the head as this pass has it: tipped back from where
## the eyes were last frame, the head went back further than the shoulders,
## each frame undid the last and the whole chest shook through every punch.
func _shoulders_back(to_world: Transform3D) -> void:
	if not shoulders_back or _chest < 0 or _upper < 0 or _off_upper < 0:
		return
	var aim := Basis(Vector3.RIGHT, actor.cmd.pitch)
	var skin := get_parent()
	var seen: Variant = skin.eye_point_posed(actor.global_basis.orthonormalized() * aim) \
			if skin != null and skin.has_method("eye_point_posed") else null
	if seen == null:
		return
	var to_actor := actor.global_transform.affine_inverse()
	var eye: Vector3 = to_actor * (seen as Vector3)
	var from := to_actor * (to_world * skeleton.get_bone_global_pose(_chest).origin)
	var turn := 0.0
	for bone: int in [_upper, _off_upper]:
		var at := to_actor * (to_world * skeleton.get_bone_global_pose(bone).origin)
		var q := aim.inverse() * (at - eye)
		var out := at.x - from.x
		if absf(q.x) > 0.25 or q.y < -0.35 or absf(out) < 0.05:
			continue
		var ahead := maxf(-q.z - shoulder_ahead_most, 0.0) * smoothstep(-0.35, -0.25, q.y) \
				* (1.0 - smoothstep(0.18, 0.25, absf(q.x)))
		var back := -signf(out) * atan2(ahead, absf(out))
		if absf(back) > absf(turn):
			turn = back
	turn = clampf(turn, -shoulder_turn_most, shoulder_turn_most)
	turn = lerpf(_shoulder_turn, turn, 1.0 - exp(-shoulder_turn_rate * _clear_dt))
	_shoulder_turn = turn
	if absf(turn) < 0.001:
		return
	var up := (to_world.basis.inverse() * actor.global_basis.y).normalized()
	var chest := skeleton.get_bone_global_pose(_chest)
	chest.basis = Basis(up, turn) * chest.basis
	skeleton.set_bone_global_pose(_chest, chest)


## A clip's fist or elbow kept off the eyes, so the arms frame the
## first-person view instead of filling its bottom (a guard backing up, a
## jab's windup): a fist up by the face is held at least `fist_ahead`
## metres out in front of them, and an elbow nearer than `elbow_clear` is
## bent out and down. The one pose for every view (Caleb: clearance, never
## a first-person offset). Skeleton space in and out.
func _eye_clear(at: Vector3, to_world: Transform3D, fist: bool) -> Vector3:
	var aim := Basis(Vector3.RIGHT, actor.cmd.pitch)
	var skin := get_parent()
	var seen: Variant = skin.eye_point(actor.global_basis.orthonormalized() * aim) \
			if skin != null and skin.has_method("eye_point") else null
	var eye := Vector3(0.0, actor.eye_height, 0.0) if seen == null \
			else actor.global_transform.affine_inverse() * (seen as Vector3)
	var from_actor := actor.global_transform.affine_inverse() * to_world
	var q := aim.inverse() * (from_actor * at - eye)
	if fist:
		# Low by the chin it is under the view already; eased between, so a
		# fist coming home never jumps.
		var near := smoothstep(-0.27, -0.17, q.y) * (1.0 - smoothstep(0.22, 0.32, absf(q.x)))
		if fist_ahead <= 0.0 or q.z < -fist_ahead or near <= 0.0:
			return at
		q.z = lerpf(q.z, -fist_ahead, near)
	else:
		var gap := q.length()
		if elbow_clear <= 0.0 or gap >= elbow_clear or q.z > 0.15:
			return at
		var need := elbow_clear - gap
		q.y -= need * 0.8
		q.x += (1.0 if q.x >= 0.0 else -1.0) * need * 0.6
	return from_actor.affine_inverse() * (eye + aim * q)


## A hand asked for further than `soft_from` of the arm's length from its
## shoulder is eased in toward `soft_most` (the weapon hand) or
## `soft_most_off` (a free off hand), never past it: an arm at full stretch
## locks straight and pops as the reach comes and goes, the stiff arm of a
## puppet. Skeleton space in and out.
func _soft_reach(at: Vector3, shoulder: Vector3, length: float, which: int) -> Vector3:
	# Bare hands punch with both: the off fist goes out as far as the other.
	var striker := which == 0 or _boxing()
	# (A clip that swings the free arm has it as far out as it is keyed: held in
	# to `soft_most_off` it kept one bend however it was thrown.)
	var most := soft_most if striker else lerpf(soft_most_off, soft_most, _clip_carries())
	var knee := minf(soft_from, most - 0.12) * length
	var top := most * length
	var d := at.distance_to(shoulder)
	if d < 0.0001:
		return at
	# Folded in tight (a guard drawn in to the chest on a jog), the elbow
	# swings wide for every centimetre the hand moves: a held hand is eased
	# out to at least `fold_least` of the arm, from `fold_from` in.
	# (Not a gun: its hand goes where the sights need it, and held out it
	# left the sight short of the eye, the aim's correction winding up.)
	var lo := fold_least * length
	var lo_knee := fold_from * length
	var folds: bool = actor != null and actor.get_active_weapon() is MeleeWeapon and not (look != null and look.is_two_handed(actor.get_active_weapon()))
	if folds and d < lo_knee and lo_knee > lo:
		var out := lo + (lo_knee - lo) * exp((d - lo_knee) / (lo_knee - lo))
		out = lerpf(out, d, _cutting) if striker else out
		return shoulder + (at - shoulder) * (out / d)
	if d <= knee or top <= knee:
		return at
	var eased := knee + (top - knee) * (1.0 - exp(-(d - knee) / (top - knee)))
	# Through the cut itself the weapon arm drives out as far as the cut
	# takes it: eased there, its path would bend off the way the edge leads.
	if striker:
		eased = lerpf(eased, d, _cutting)
	return shoulder + (at - shoulder) * (eased / d)


## Whether the bare hands' clips have the arms: both hands are fists then.
func _boxing() -> bool:
	if clip_weight <= 0.0 or actor == null:
		return false
	var melee := actor.get_active_weapon() as MeleeWeapon
	return melee != null and melee.swing_style == "box"


## How long a gun's hand has been asked for in one place (`hand`, skeleton
## space); it settles once each time it comes to rest (`gun_settle_after`).
func _time_gun_still(hand: Vector3, dt: float, held: bool) -> void:
	var moved := hand.distance_to(_gun_was) / _unit()
	_gun_was = hand
	_gun_still = _gun_still + dt if held and moved < gun_still_speed * dt else 0.0
	if _gun_still <= 0.0:
		_gun_settled = false
		_settle_turn = -SETTLE_TURNS


## Finds where a gun come to rest stays (`_gun_rest`, in steps): for each
## turn of the elbow, one a pose, the least the hand must move out to clear
## the trunk coming in from all the way out; the least of those wins. That
## least changes smoothly with the hold, so a breath cannot tip it from one
## step to another. Rested, it is held until it moves or is no longer clear.
func _settle_gun(arm: Reckoned, pushes: int, forths: int) -> void:
	if _gun_settled:
		if _settle_depth(_gun_rest.x, _gun_rest.y, forths, arm) > settle_slack:
			_gun_settled = false
			_gun_still = 0.0
			_settle_turn = -SETTLE_TURNS
		return
	if _gun_still < gun_settle_after or _settle_turn > SETTLE_TURNS:
		return
	if _settle_turn == -SETTLE_TURNS:
		_settle_best = INF
	var out := float(pushes)
	if _settle_depth(_settle_turn, out, forths, arm) <= 0.0:
		var blocked := -1.0
		while out > 0.0:
			var next := maxf(out - 0.5, 0.0)
			if _settle_depth(_settle_turn, next, forths, arm) > 0.0:
				blocked = next
				break
			out = next
		if blocked >= 0.0:
			for i in 4:
				var middle := (out + blocked) * 0.5
				if _settle_depth(_settle_turn, middle, forths, arm) > 0.0:
					blocked = middle
				else:
					out = middle
		var cost := out + absi(_settle_turn) * settle_turn_cost
		if cost < _settle_best:
			_settle_best = cost
			_gun_rest = Vector3(_settle_turn, out, forths)
	_settle_turn += 1
	# (Clear nowhere, it stays with the step by step search.)
	_gun_settled = _settle_turn > SETTLE_TURNS and _settle_best < INF


## How deep in the trunk (m, within `clear_margin` of it counts) the arm is
## with its elbow turned `turn` steps, its hand `out` steps out and its
## shoulder `forth` steps forward.
func _settle_depth(turn: float, out: float, forth: int, arm: Reckoned) -> float:
	var at := Vector3i(roundi(turn), 0, forth)
	return (_clear_cost(at, arm, arm.out * out * clear_push_step * arm.unit) - _clear_quiet(at)) / 10.0


## Up to `CLEAR_ROUNDS` steps from `want`, each the one that lowers the cost most.
func _clear_search(want: Vector3i, arm: Reckoned, pushes: int, forths: int) -> Vector3i:
	var best := _clear_cost(want, arm)
	for round in CLEAR_ROUNDS:
		if best <= _clear_quiet(want) and want == Vector3i.ZERO:
			break
		var from_want := want
		for step: Vector3i in CLEAR_STEPS:
			var next := from_want + step
			if absi(next.x) > CLEAR_TURN_STEPS or next.y < 0 or next.y > pushes or next.z < 0 or next.z > forths:
				continue
			# (It costs at least its moving, however clear it is.)
			if _clear_quiet(next) >= best - 0.0001:
				continue
			var cost := _clear_cost(next, arm)
			if cost < best - 0.0001:
				best = cost
				want = next
		if want == from_want:
			break
	return want


## What arm pose `want` (steps of pole turn, hand out, shoulder forward)
## costs, its hand `moved` from where it was asked for: mostly how deep it
## is in the trunk, then how far it is from the arm as it was asked for, so
## it eases back once it is clear.
func _clear_cost(want: Vector3i, arm: Reckoned, moved := Vector3.ZERO) -> float:
	var shoulder := arm.shoulder
	var unit := arm.unit
	if want.z > 0:
		shoulder = arm.root + (shoulder - arm.root).rotated(arm.up, arm.forth * want.z * clear_forth_step)
	var to := arm.hand + moved + arm.out * want.y * clear_push_step * unit
	if to.distance_to(shoulder) > _clear_reach:
		to = shoulder + (to - shoulder).normalized() * _clear_reach
	var turned := arm.pole
	if want.x != 0:
		var line := (to - shoulder).normalized() if to.distance_to(shoulder) > 0.0001 else Vector3.DOWN
		turned = shoulder + (arm.pole - shoulder).rotated(line, want.x * clear_turn_step)
	var depth := _arm_depth(shoulder, to, turned, arm.upper, arm.fore, arm.chest, -INF, unit) / unit
	# Clear by `clear_margin`, so an arm resting against the outline is not
	# stepped out and back in on alternate frames.
	return maxf(depth + clear_margin, 0.0) * 10.0 + _clear_quiet(want)


## What `want` costs for moving the arm at all.
func _clear_quiet(want: Vector3i) -> float:
	return absi(want.x) * clear_turn_step * 0.01 + want.y * clear_push_step * 0.1 + want.z * clear_forth_step * 0.02


## How far (the skeleton's space) the chest has gone from where it stands
## at the ready: a step in drops the hips and leans the chest into the cut
## (`Locomotion._sink`), and a hand reached for in the actor's frame would
## be left behind in it. The weapon hand rides it while it reaches.
func _ride(held: float) -> Vector3:
	var now := skeleton.get_bone_global_pose(_chest)
	var dt := maxf(_clear_dt, 1.0 / 240.0)
	var ready := _weight <= 0.05 and absf(_pose().footwork) < 0.01 and _kick_ride <= 0.0
	if not _ride_set:
		_ride_base = now
		_ride_set = true
	elif ready:
		_ride_base = _ride_base.interpolate_with(now, 1.0 - exp(-8.0 * dt))
	return (now.origin - _ride_base.origin) * held * (1.0 - _clip_carries())


## A free off hand (its guard) rides the chest whole, turn and all, from
## the weapon hand's reckoning this frame: `at` carried with it.
func _ride_off(at: Vector3, held: float) -> Vector3:
	if not _ride_set:
		return at
	var moved := skeleton.get_bone_global_pose(_chest) * _ride_base.affine_inverse()
	return at.lerp(moved * at, held * (1.0 - _clip_carries()))


## How far the hand-keyed clips have both arms: keyed on the chest they
## move, they are where they belong already. Carried along with it a second
## time, the fists sank to the belly in the stance, the off arm was flung
## out behind the body as a punch turned the chest, and a sword's cut was
## dragged out to a locked arm all the way through its follow-through.
func _clip_carries() -> float:
	return smoothstep(0.0, 1.0, clip_weight)


## Metres in the skeleton's own space (the model is scaled to the body).
func _unit() -> float:
	var scale := skeleton.global_basis.get_scale().y if skeleton != null else 1.0
	return 1.0 / scale if scale > 0.0001 else 1.0
