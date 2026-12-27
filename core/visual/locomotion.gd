extends Node
## Makes a model's legs agree with how its actor is really moving. Owned by
## the actor's skin, which asks `choose` each frame which clip to play.
##
## Every walk or run clip is measured once from its own feet: the speed and
## direction a planted foot slides along the ground is how fast, and which
## way, the clip carries the body. Playing it at actual speed divided by
## that speed keeps the feet planted, so strides match speed. The clip whose
## direction is nearest the way the actor is going is picked (forward,
## backward, left, right, or a forward clip played in reverse), and the
## lower body turns by whatever angle is left over, while the spine turns
## back so the chest and arms keep facing the aim.
##
## Faster than a relaxed run, the stride lengthens instead of the legs only
## spinning quicker: the leg swing is stretched about its average pose and the
## body leans in, which is the sprint. A slide (`Actor.slide_low`) bends the model
## into a slide pose over whatever clip is playing, and a crouch
## (`Actor.crouch`) sinks it onto bent knees the same way a landing squat
## does, over the stand or the walk, feet where the clip puts them.
##
## Standing still with a gun held low or raised, or a blade out, the legs and
## hips take their pose from a relaxed stand (`stand_legs`) instead of the
## clip's own wide stance, so the feet stay planted under the body while the
## arms keep the weapon.
##
## Everything is read from the actor's velocity, which is the same on every
## machine: the server's own, a predicted local player, or a remote player
## whose velocity arrives with each state. Nothing here feeds back into the
## simulation.

const WeaponArm := preload("res://core/visual/weapon_arm.gd")

## Clips used for each pace. A key missing from the skin is skipped.
const WALK_KEYS: Array[String] = ["walk", "walk_gun"]
## The slow run between the walk and the run (a gun aimed down its sights, a
## patrol) and its own backing up: they take the runs' place there, the side
## clips stay.
const JOG_KEYS: Array[String] = ["jog", "jog_gun", "jog_back", "jog_back_gun", "run_back", "run_left", "run_right"]
const RUN_KEYS: Array[String] = ["run", "run_back", "run_back_gun", "run_left", "run_right", "move_gun"]
## The clips with a gun up in the arms, and the empty-handed clip each
## stands in for.
const GUN_KEYS := {"walk_gun": "walk", "jog_gun": "jog", "move_gun": "run", "run_back_gun": "run_back",
	"jog_back_gun": "jog_back"}
## The pack's sprint, chosen over the forward run only when the skin asks
## for a sprint (`choose`'s `sprint`).
const SPRINT_KEYS: Array[String] = ["sprint"]
## The crouched walk, one clip a way, laid under the hips while
## crouched (`crouch_legs`); "crouch_idle" is the crouch standing still.
const CROUCH_KEYS: Array[String] = ["crouch_fwd", "crouch_back", "crouch_left", "crouch_right"]

var actor: Actor
var skeleton: Skeleton3D
## What every body of the same rig works out the same from its clips (the
## bones each clip moves, a foot's path through a gait, a gait's mean leg
## pose), kept once for all of them: worked out for each body, a crowd of
## people dressed a slice at a time was 10 ms and more a person.
static var _clip_facts := {}
## This skeleton's bone names and rest poses, which those facts hang on.
var _rig := 0

## Below this speed (m/s) the actor is standing.
var move_threshold := 0.4
## The walk clip is used up to this many times its own speed; above it, a
## run. With a slow run in the set each clip instead gives way to the next
## where both are as far off their own speed (`_pace_top`).
var walk_ceiling := 1.6
## Speeds used when a clip's feet cannot be measured, in m/s at playback 1.
var fallback_speed := {"walk": 2.5, "run": 7.0, "move_gun": 7.0}
## The playback speed range. Within it the feet stay planted.
var min_playback := 0.3
var max_playback := 2.6
## Playing a clip backwards costs this much (radians) when picking one, so a
## real clip for that direction wins when there is one.
var reverse_cost := 0.45
## The clip being played keeps playing unless another fits this much better
## (radians), so a heading on the border does not flicker between two.
var stickiness := 0.15
## A strafe keyed with its hips turned into the travel (`_legs_yaw`) has no
## turn left in the waist for going backward as well: it costs this much
## more there, so a backward diagonal takes the backpedal, its hips turned
## the other way.
var strafe_back_cost := 0.5
## And this much more for going forward as well, so a forward diagonal is
## always the run with its hips turned into the travel: as near to the strafe,
## it took whichever was playing before, and the strafe turned back that far
## ran with its hips square to the aim and its legs crossing under them.
var strafe_ahead_cost := 0.5
## The most the lower body turns from the aim, in radians.
var max_twist := deg_to_rad(80.0)
## How quickly the lower body turns, and how quickly the gun-holding upper
## body blends in and out (per second).
var twist_rate := 10.0
var overlay_rate := 8.0
## Aiming down sights on the move the spine, shoulders and head hold still:
## their turn follows the gait only over `aim_still_time` seconds, smoothing
## out the stride's swing (by how far the gun is up, `ActionPose.ads`). A
## shouldered gun's arm is near full stretch, and a swinging shoulder left
## the sight short and off the eye line on every back-swing.
var aim_still_time := 0.3
var aim_still_reach := 0.1
var _still := {}
var _still_delta := 0.0
## The head looks where its owner aims (the crosshair), the same in both
## views and for everyone watching, read from the command (`get_aim_dir`),
## so another player sees where you are looking. The neck takes `look_neck`
## of the turn and the head the rest; it turns no further than `look_reach`
## (radians) side to side from the way the chest faces, and tips back no
## further than `look_up` and down no further than `look_down` from it, so
## a body laid out in flight lifts its head the way a neck can rather than
## folding it back (playtest feedback). `look_follow` smooths the aim a
## little, mostly for remote players whose aim arrives in steps.
var look_reach := deg_to_rad(70.0)
var look_up := deg_to_rad(45.0)
var look_down := deg_to_rad(55.0)
var look_neck := 0.45
var look_follow := 30.0
var look_rate := 5.0
var look_weight := 0.0
## How far a ground roll has the body (0..1): the look and the stances over
## the legs, both made for a body on its feet, let go of it for the clip.
## Eased in `tumble_ease` seconds, and given back for the roll's last
## `tumble_out`.
var tumble := 0.0
var tumble_ease := 0.07
var tumble_out := 0.12
## True while a kick's clip has the legs (set by the skin), and how far a
## clip that owns them (a kick, a roll) has the stances over them faded:
## pinned to the stance's spot, the kicking foot was dragged back to the
## ground and the shin and foot flipped over.
var kicking := false
var legs_owned := 0.0
## The aim the head follows, in the actor's frame.
var _look_dir := Vector3.FORWARD
var _head := -1
## The way the model faces, in the skeleton's space, and the way the head
## and chest face in their own bones' space at rest.
var _model_ahead := Vector3.ZERO
var _head_ahead := Vector3.ZERO
var _chest_ahead := Vector3.ZERO
var _chest_up := Vector3.ZERO
## How quickly the velocity the legs follow catches up with the actor's. Online
## states land a few times a second; this hides the steps between them.
var velocity_follow := 14.0
## Above this playback speed a run lengthens its stride rather than spin the
## legs faster, up to `max_stride` times the clip's own stride.
var relaxed_cadence := 1.6
var max_stride := 1.7
## How much of the extra stride also lifts the feet higher.
var stride_lift := 0.6
## How far the body leans into the longest stride, in radians.
var sprint_lean := 0.25
## The body leans into a run (Caleb: the jog and run "doesnt lean forward
## at all"): from the hips over the planted feet (`_run_lean_pose`, as a
## crouch's lean is), `jog_lean` radians at the jog (`Actor.walk_speed`)
## and `run_sprint_lean` at the sprint, from nothing at `lean_from` m/s,
## only for the forward share of the travel (a backpedal or a strafe stays
## upright), eased at `run_lean_rate` a second. Aimed down the sights it
## keeps `run_lean_aimed` of it. The same body in every view.
var jog_lean := 0.18
var run_sprint_lean := 0.35
var lean_from := 2.0
var run_lean_rate := 4.0
var run_lean_aimed := 0.5
## Cutting at a sprint the body leans into the cut (Caleb: a subtle
## sideways lean): `cut_lean_gain` radians a m/s² of sideways change in
## the travel, at most `cut_lean_most`, only from the jog up to its whole
## at the sprint, eased at `cut_lean_rate` a second, rolled at the lower
## back with the run's lean (`_run_lean_pose`, before `JointLimits`).
var cut_lean_gain := 0.012
var cut_lean_most := 0.09
var cut_lean_rate := 6.0
var _cut_lean := 0.0
var _cut_velocity := Vector3.ZERO
var run_lean_body := 0.0
var run_lean_drop := 0.25
var run_lean_chest_back := 0.0
var _run_lean := 0.0
var _stride_lean_w := 1.0
var stride_rate := 3.0
## The run settled (Caleb: it looked hoppy, and what is on the back swung
## about). Over a run or sprint clip on the ground (`_settle_run`,
## `_settle_trunk`): the hips keep `settle_bounce` of their rise above the
## clip's average height (never raised, which would straighten the leg
## standing on the ground); both feet off the ground at once, the
## lower one comes `1 - settle_flight` of the way back down (its heel or
## toe, whichever is lower, past `settle_heel` m), the legs bent to reach;
## and the chest keeps `settle_trunk` of its turn about the clip's average
## lie, the whole trunk turned back from the bottom of the spine, which
## calms the arms, the head and whatever hangs on the back with it. The
## sprint (`_sprint_name`) has its own shares, since the pack's sprint is
## not calmed when the rig is built. Eased in at `settle_rate` a second.
var settle_bounce := 0.9
var settle_bounce_sprint := 0.5
var settle_flight := 0.3
var settle_flight_sprint := 0.3
var settle_heel := 0.01
## The most of its length a running leg reaches, and from how far it
## starts to ease toward that (`_soft_reach`): the knee keeps about a 20
## degree bend at full stretch and never locks straight. Real runners land
## and push off with the knee bent 15 to 45 degrees.
var settle_reach := 0.985
var settle_knee_from := 0.93
## How much of the lower foot's drop the hips come down with, so the legs
## can reach down without straightening.
var settle_hips_follow := 0.0
var settle_trunk := 0.55
var settle_trunk_sprint := 0.4
## The run (`_run_name`) is keyed with the shoulders turning well against the
## hips, as they do with the hands free. With something in the hands, or
## the watch held up to read, the chest keeps `run_chest_held` of that turn:
## all of it pulled a carried gun at the wrists and swung the watch about.
## Eased at `run_chest_rate` a second.
var run_chest_held := 0.4
var run_chest_rate := 5.0
var _run_chest := 1.0
var _run_name := ""
var settle_rate := 5.0
var settle_weight := 0.0
## The clips the settle works on, by name: the runs and the sprint.
var _settle_clips := {}
## Each foot's toe (its first child bone, -1 without), in `_feet`'s order:
## a foot's lowest point is its heel or its toe.
var _toes: Array[int] = []
## The slide pose: how far the hips drop (m) and the body leans back (radians),
## and where each leg points, in the actor's space along the slide (x right,
## y up, z back). The lead leg reaches out in front; the trailing one folds under.
## A landing squat (`squat`, 0..1, set by the skin): how far the hips drop
## (m) and the body tips forward (radians) at a full one. The feet stay put.
var squat_drop := 0.3
var squat_lean := 0.22
var squat := 0.0
## The crouch (`Actor.crouch`): how far the hips drop (m) at a full crouch
## and how far the chest leans forward from the hips (radians); together
## they bring the head down about the eyes' drop (`Actor.crouch_eye_drop`)
## while the knees stay a ready bend, never a kneel. `crouch_lean` tips the
## whole body a little over the knees.
var crouch_drop := 0.3
var crouch_spine_lean := 0.5
var crouch_lean := 0.05
## Crouched the heels come up (radians the foot rolls onto its ball), so the
## ankle never folds flat over the foot; `foot_reach` is how far ahead of the
## ankle bone (m) the ball of the foot is.
var crouch_heel := 0.45
## A fighting stance while a melee weapon is out on the ground (DESIGN.md
## "Melee technique"): the knees bend (the hips drop `fight_drop` m and tip
## `fight_lean` radians forward) and, standing still, the feet stagger,
## the lead foot `fight_stagger` m forward and the trailing one as far
## back, apart by `fight_width` more than they stand, so the body stands ready to move
## rather than at ease. `fight` is how far into it the body is (0..1),
## eased at `fight_rate` a second. View only, from the actor and the weapon
## in hand, so every view agrees.
var fight_drop := 0.05
## Which way a sunk knee bends (`_sink`): forward over the toes, and out by
## this share of that, as knees track the feet.
var knee_out := 0.2
var fight_lean := 0.07
var fight_stagger := 0.13
var fight_width := 0.03
var fight_rate := 4.0
var fight := 0.0
## The least the feet stay apart across the body in the fighting stance,
## on the move too (`_feet_apart`), metres.
var fight_feet_apart := 0.2
## Braced behind a gun too heavy for the shoulder (`ActionPose.shoulders_never`,
## the Storm Cannon), standing still the feet set the other way round from
## the gun clips' stance (Caleb's call): the left foot `brace_set` m ahead
## of the body and the right as far behind, wherever the clip had them, apart by
## `brace_width` more and the knees bent (`brace_drop`, with
## `brace_lean` on top of the heavy lean back). `brace` is how far into it the body is, eased
## at `fight_rate`. View only, so every view agrees.
var brace_set := 0.13
var brace_width := 0.04
var brace_drop := 0.04
var brace_lean := 0.0
var brace := 0.0
## Any other gun in hand, standing still (right-handed shooter): the left foot
## `gun_set` m ahead and the right as far behind, apart by `gun_width` more, no
## extra knee bend. `gun_stance` is how far into it the body is. View only.
var gun_set := 0.1
var gun_width := 0.03
var gun_stance := 0.0
## Any heavy weapon in hand (`ActionPose.heavy`, Caleb: heavy weapons must
## look heavy): the hips sink `heavy_drop` m onto bent knees and the body
## leans back from them `heavy_lean_back` radians against the weight held
## out in front, on foot and out of a sprint.
var heavy_drop := 0.035
var heavy_lean_back := 0.07
var foot_reach := 0.13
## Crouched, the walk's feet stay this much as far from their average spot
## (a short, careful step), so the bent legs reach them without splaying.
var crouch_step := 0.55
var slide_drop := 0.5
## With the slide's own clips (keyed at the speed they play,
## `tools/blender/clips/gait.py`): how fast the drop into it plays, how long
## it takes to blend from the run into the drop (s), how fast the rise into a
## run plays, and the last share of that rise that fades into the run.
var slide_in_rate := 1.0
var slide_in_blend := 0.08
var slide_out_rate := 1.0
var slide_out_fade := 0.45
## A slide that ends in a stand or a crouch has no run to rise into: it plays
## the same rise as far as `slide_settle_to` s (the body up over its left
## foot) and eases off into it, from `slide_settle_from` to `slide_settle` s.
var slide_settle_from := 0.08
var slide_settle_to := 0.2
var slide_settle := 0.42
## Which point of the stride a slide's rise comes out at, past the end of the
## left foot's time down (a share of the cycle), and how fast the run plays
## on average while it speeds up from the slide's end.
var slide_into_stride := 0.04
var slide_into_pace := 0.75
## Easing a keyed move on or off (`_lay_move`), a foot that has to go
## somewhere else steps there: lifted by this share of the way, at most
## `move_step_most` m.
var move_step_lift := 0.3
var move_step_most := 0.1
var slide_lean := 0.18
var slide_lead_thigh := Vector3(0.05, -0.45, -0.9)
var slide_lead_shin := Vector3(0.0, -0.3, -0.95)
var slide_trail_thigh := Vector3(-0.1, -0.85, -0.5)
var slide_trail_shin := Vector3(0.0, -0.4, 0.9)
## A skid on the feet (`skid`, the run-out of a fast flight landing, set
## by `ActorSkin`): the hips sink `skid_drop` m, the lead leg is braced out
## ahead nearly straight, the trailing leg bends under the body, and the
## feet stay planted instead of running. It stands in for the slide while
## it shows. Directions are along the travel, as for the slide.
var skid := false
var skid_weight := 0.0
var skid_rate := 9.0
var skid_drop := 0.2
var skid_lead_thigh := Vector3(-0.04, -0.62, -0.78)
var skid_lead_shin := Vector3(0.0, -0.86, -0.51)
var skid_trail_thigh := Vector3(0.06, -0.98, 0.05)
var skid_trail_shin := Vector3(0.0, -0.55, 0.84)
## The back straightens up out of the run against the skid, by this many
## radians at the base of the spine.
var skid_spine_lean := 0.35

## Riding a vehicle the body sits on it: hips on the seat, leaning forward,
## hands on the grips and feet on the pegs (the vehicle's `seat_point`,
## `grip_points` and `peg_points`). How high the hip bone sits above the
## seat, where the ankle and wrist sit from a peg and a grip (vehicle frame,
## x out to that side, y up, z back), which way knees and elbows point, how
## far the head tips up to look ahead (share of the lean), and how fast the
## pose comes and goes (per second).
var ride_hip_height := 0.1
var ride_ankle := Vector3(0.0, 0.09, 0.07)
var ride_wrist := Vector3(0.02, 0.02, 0.07)
var ride_knee := Vector3(0.35, 0.5, -1.0)
var ride_elbow := Vector3(1.0, -0.5, 0.6)
var ride_look_up := 0.75
var ride_rate := 5.0
## Hanging into a turn (the vehicle's `rider_hang`): how far the hips slide
## to the inside of the seat at a full radian of hang (m), and what share
## of the hang the head turns back toward level.
var ride_hang_hips := 0.3
## A crash throws the rider's back forward over the bars (or back) by this
## many radians on top of the lean, set by the skin (`ActorSkin.crash_lurch`).
var ride_lurch := 0.0
var ride_hang_level := 0.6

## How quickly the relaxed-stand legs blend in and out (per second).
var stand_legs_rate := 4.0
## The phone (`ActorCommand.phone`), in the right hand from the pocket to
## the reading hold and back (`phone_pose`, `ActionPose.phone`). It lies in
## the palm the way a phone does, the fingers round its left edge and the
## thumb up its right, and stays put in the hand the whole way. Places are
## in meters, the actor's way round (x right, y up, -z ahead).
##
## Read at chest height, held out to the right past the shoulder (Caleb's
## call: from behind, the back hid the phone and the light it throws), below
## the face and the same hold in every view, so the face, the mirror and the
## world ahead stay clear: where the phone's middle is from the neck, and the
## spot it faces, a little right of the eyes so the wrist is not folded back
## past its reach.
var phone_from_neck := Vector3(0.36, -0.19, -0.38)
var phone_eyes := Vector3(0.12, 0.14, -0.08)
var phone_elbow := Vector3(0.1, -1.0, 0.3)
## The pocket on the front of the right thigh, from the hip joint of a body
## standing straight: where the phone's middle is in it, which way the
## fingers and the palm go, and the elbow's way. It turns with the thigh, so
## it is right kneeling and in a saddle too.
var phone_pocket := Vector3(0.045, -0.1, -0.05)
var phone_pocket_fingers := Vector3(-0.1, -1.0, 0.05)
var phone_pocket_palm := Vector3(-0.8, 0.0, 0.6)
var phone_pocket_elbow := Vector3(0.6, -0.2, 1.0)
## On the way between them, the hand swings by here (the phone's middle from
## the neck) with the fingers and palm this way.
var phone_swing := Vector3(0.24, -0.42, -0.42)
var phone_swing_fingers := Vector3(-0.2, 0.0, -1.0)
var phone_swing_palm := Vector3(-0.75, 0.65, 0.0)
## The share of `ActionPose.phone` spent reaching for the pocket; the rest
## brings the phone up. It is up to be read from `phone_read_at` on.
const PHONE_REACH := 0.32
var phone_read_at := 0.85
## How the phone lies in the hand: its middle from the wrist along the
## fingers, toward the thumb and out of the palm (m, for a palm
## `phone_palm` long), and how far the fingers cross it (radians).
var phone_in_palm := Vector3(0.1, 0.025, 0.049)
var phone_palm := 0.117
var phone_cross := 0.74
## How far each finger's three joints have curled from straight by that
## joint (radians), and which way the thumb's point on the phone (x right,
## y up, z out of the screen).
const PHONE_FINGERS := {"Index": Vector3(0.15, 0.3, 0.45), "Middle": Vector3(0.1, 0.75, 1.75),
	"Ring": Vector3(0.45, 1.25, 1.75), "Pinky": Vector3(0.8, 1.5, 1.95)}
const PHONE_THUMB := [Vector3(0.7, 0.7, 0.45), Vector3(-0.05, 0.9, 0.45), Vector3(-0.85, 0.6, 0.15)]
## The left arm hangs by the side, out of the way of the screen.
var phone_rest := Vector3(-0.24, 0.92, -0.02)
var phone_rest_elbow := Vector3(-0.3, 0.0, 1.0)
## How far the head and chest bow to read it, how far the head turns aside to
## it (the eyes do the rest), and how far the shoulders dip toward the pocket
## as the hand is in it.
var phone_look_down := 0.3
var phone_look_aside := 0.55
var phone_ride_level := 0.7
var phone_chest := 0.06
var phone_dip := 0.07

## Clip key -> how the clip moves the body at playback speed 1, in the
## actor's space (x right, z back), m/s.
var gaits := {}
## The velocity the legs follow, in the actor's space.
var velocity := Vector3.ZERO
## How far the lower body is turned now and is turning to, in radians,
## positive toward the actor's left.
var twist := 0.0
var twist_target := 0.0
## Arms and head from the gun-holding run, for running any other way with a gun.
var overlay := false
var overlay_phase := 0.0
var overlay_weight := 0.0
## How much longer the stride is than the clip's own, now and wanted.
var stride := 1.0
var stride_target := 1.0
## The vehicle being ridden (null on foot), set by the skin each frame, and
## how far into the riding pose the body is. `ride_hands` is how much each
## hand (left, right) wants its grip; `ride_turn` turns the head, radians
## toward the left, so the rider looks where they aim.
var ride: Node3D
var ride_weight := 0.0
## How far the left foot is down on the ground, stopped on a bike (0..1,
## set by the skin), and where it goes: out from its peg (x, z) and its
## height (y) in the vehicle's frame.
var ride_foot_down := 0.0
var foot_down_at := Vector3(-0.22, 0.1, -0.05)
var ride_hands := Vector2.ONE
var ride_turn := 0.0
## Where the right wrist goes when it is off its grip holding a gun (skeleton
## space is worked out here; this is global), or null to leave the clip's arm.
var ride_gun_wrist: Variant = null
## The vehicle the pose is for, kept while the pose fades out after getting
## off, and how much each hand is on its grip now.
var _ride_on: Node3D
var _hands := Vector2.ZERO
## The clip playing now (its name in the model), whose average pose the
## stride is stretched about.
var current_anim := ""
## Whether the legs should take the relaxed stand now, and how far they have.
var stand_legs := false
## Whether the relaxed stand also sets the hips, or only the legs below
## them: a blade keeps its clip's hips, which the swings are tuned on.
var stand_legs_hips := true
## Off the ground on foot (`air_legs`, set by the skin): the jump's own poses
## (`tools/blender/clips/jump.py`), the hips and legs of them under a weapon
## and the whole body with nothing in the hands (`_advance_air`, `_air_pose`).
## They are laid by how far the body's rise and fall has got, not by a clock,
## so a hop, a full jump and a long drop all fit: `_air_at` runs from 0 (off
## the ground) through 0.5 (the top) to 1 (the feet meeting the ground), each
## `air_time` s of a full jump from the last, and never more than `air_catch`
## times as fast. Off a ledge it starts at the top, and a fall further than a
## jump's holds at `air_open` in the falling pose until the ground is near.
## `air_share` is how much of it a flight rig leaves (set by the skin).
var air_legs := false
var air_share := 1.0
var air_legs_weight := 0.0
var air_in := 0.09
var air_out := 0.1
var air_time := 0.7
var air_open := 0.72
var air_catch := 3.0
## Running faster than this (m/s, none of it to all of it) the way the legs
## can run, a jump is a leap from one foot onto the other instead: off
## whichever was pushing, so the other leads (`air_lead`, 0 the left, 1 the
## right) and is the one that lands.
var leap_from := Vector2(2.2, 4.4)
var leap_side := deg_to_rad(65.0)
var air_leap := 0.0
var air_lead := 0
## With a weapon up the chest stays under it, leaning only this far (radians)
## into a jump, a leap and a hard landing.
var air_lean := Vector3(0.10, 0.16, 0.55)
const AIR_CLIPS: Array[String] = ["jump_up", "jump_leap_l", "jump_leap_r", "jump_fall", "jump_land", "jump_land_hard"]
## Each of `AIR_CLIPS` as [clip, its hips' and legs' tracks, the rest].
var _air_clips := {}
var _air_at := 0.0
var _air_was := false
var _air_rise := 0.0
var _air_falling := 0.0
var _air_loop := 0.0
## How far the hands are empty, so the arms are the jump's (0 to 1).
var _air_bare := 0.0
var _air_query: PhysicsRayQueryParameters3D
## Room for worn armor: each upper arm swings out from the body so the
## elbow sits `arm_clear` m further out (a hanging hand about half again
## as much), past the plates and pouches a frame hangs at the sides. Set
## by whoever dresses the body in armor; 0 without it. The weapon arm's
## reach comes after, so a hand on a gun still finds its grip.
var arm_clear := 0.0
var stand_legs_weight := 0.0
## How far a hand-keyed clip has the legs (`MeleeClips`): its own footwork
## and stance, so the fight stance's step and sink give way to it.
var clip_legs := 0.0
## True while the phone is up; `phone_weight` is how far, read from the
## actor's shared `ActionPose.phone` so every view holds it the same way.
var phone_up := false
var phone_weight := 0.0
## Where the phone sits in the wrist bone's own frame (meters), once
## `phone_pose` has run; the skin hangs the phone there.
var phone_in_hand := Transform3D.IDENTITY
var _phone_bones := []

## A foot on the ground holds the spot it came down on ("PlantFeet",
## `_plant_feet`): the clips carry a foot evenly under the body only at the
## pace and heading they were made for, so on a strafe, setting off, pulling
## up or turning back the feet slid over the floor with the body. A foot is
## read by its ball. It is down within `plant_low` m of the ground and up
## past `plant_high`. Down, it stays put until the pose lifts it, or until
## the pose has gone `plant_most` m from it; with both down, the one further
## behind lets go at `plant_soft`. Let go, it steps to where the pose has it
## in `plant_step_time` s, lifted `plant_step_lift` m if the pose does not
## lift it itself, and comes down ahead of the pose by `plant_ahead` of how
## far behind it was left (at most `plant_ahead_most` m), so the next hold
## passes under the body rather than trailing it. Standing, a foot left over `plant_rest` m off
## its place steps in. View only, from the pose, so every machine agrees.
var plant_low := 0.022
var plant_high := 0.045
var plant_soft := 0.14
var plant_most := 0.38
## A foot coming down holds once the pose has it under this pace (m/s), or
## has kept it on the ground this long (s).
var plant_pace := 3.5
var plant_wait := 0.045
## Nor one going this many times faster than the body: it is swinging.
var plant_swung := 1.25
var plant_step_time := 0.15
var plant_step_lift := 0.07
var plant_ahead := 0.5
var plant_ahead_most := 0.2
var plant_rest := 0.04
## The most a heel comes up over a planted ball at the leg's full reach.
var plant_heel := 0.6
var plant_heel_rate := 7.0
## How hard a foot let go is drawn back to the pose (a second).
var plant_pull := 22.0
## False on a body posed less than every frame (`WeaponArm.fine`), where a
## foot is a few pixels.
var plant_fine := true
var _plant_delta := 0.0
var _plant_level := 0.0
var _plant_here := Vector3.ZERO
var _plant_stuck := 0.0
var _plants: Array[Plant] = [Plant.new(), Plant.new()]

## The feet stand on the ground there is ("FitFeet", `_fit_feet`): the clips
## are made on a flat floor at the height of the body's own place, so on a
## slope or a stair one foot hung in the air and the other stood inside the
## ground. Each foot goes as far up or down as the ground under it is from
## that floor, no further than `fit_most` m (past it, over a ledge, it stays
## as posed), lies along it, and the hips come down as far as the lower foot
## needs to reach (`fit_drop` m standing, `fit_drop_run` running, where the
## trailing heel comes up for the rest). View only, from the pose and the
## ground, so every machine agrees.
var fit_most := 0.42
## Running down a flight the foot behind passes steps this far up.
var fit_most_run := 0.62
var fit_drop := 0.32
var fit_drop_run := 0.15
## Steeper ground than this (radians) is a wall, not something to stand on.
var fit_steep := 0.9
## A foot this far off the floor (m) lies as posed; down to it, along the ground.
var fit_lifted := 0.16
## How fast (a second) the hips follow, a foot turns to the ground, and a
## step's edge passing under a foot is made up, coming up and going down.
var fit_hips_rate := 12.0
var fit_turn_rate := 18.0
var fit_up_rate := 28.0
var fit_down_rate := 14.0
var fit_climb := 1.2
## The same for a foot swung on past an edge, running: meters down a meter on.
var fit_descend := 0.6
## How fast the feet find the ground coming down onto it, and let go of it.
var fit_land_rate := 25.0
var fit_leave_rate := 8.0
## Off the ground no longer than this (s), the feet still clear what is under them.
var fit_hop := 0.6
## Off it longer than this (s) the body is falling, not stepping down, and
## the ground it left is let go of at `fit_let_go` a second.
var fit_step_air := 0.1
var fit_let_go := 60.0
## False on a body too far off, or out of frame, for its feet to be seen.
var fit_fine := true
var _fit_delta := 0.0
var _fit_weight := 0.0
var _fit_was_fine := false
var _fit_hips := 0.0
var _footings: Array[Footing] = [Footing.new(), Footing.new()]
var _fit_query: PhysicsRayQueryParameters3D

## Clip name -> which way its legs face, radians to the left of the body
## (`Look.use_gait`, "legs_yaw"): a strafe's hips and knees are turned into
## the travel. `_legs_face` is that for what plays now, eased.
var _legs_yaw := {}
var _legs_face := 0.0
## How much of the body is in such a strafe, eased: from one into the other
## `_legs_face` passes through straight ahead, this stays.
var _strafing := 0.0
## The shortest a slow strafe's stride gets, a share of the keyed one.
var strafe_stride_least := 0.6
## True when the strafes are keyed that way.
var turned_strafes := false

var _roots: Array[int] = []
var _spine: Array[int] = []
var _overlay_anim: Animation
## Every track of `_overlay_anim` by bone, to work out how the gun run
## turns the chest (`_square_chest`).
var _overlay_all := {}
## Bone -> rotation track in `_overlay_anim`.
var _overlay_tracks := {}
## Leg bones whose swing is stretched, and the feet moved with them.
var _legs: Array[int] = []
var _feet: Array[int] = []
## Clip name -> {bone: its average rotation (legs) or position (feet)}.
var _means := {}
## For the slide: [thigh, shin, foot] for the lead and trailing leg, and where
## each foot sits on its shin in the rest pose.
var _lead: Array[int] = []
var _trail: Array[int] = []
var _foot_on_shin := {}
## Upper arm, forearm and wrist, left then right, for the riding pose; the neck.
var _arms: Array = []
var _neck := -1
var _hip_name := ""
## The relaxed stand, and its tracks for the bones below the spine:
## [bone, track, type].
var _stand_anim: Animation
var _stand_tracks: Array = []
var _stand_time := 0.0
## The slide's own clips, where a body has them: the drop into it
## (`anims["slide_start"]`), the slide held (`anims["slide"]`, looped) and
## the rise out of it (`anims["slide_exit"]`), each [animation, tracks] with
## tracks [bone, track, type] for the hips, the legs and the spine up to the
## chest, laid over whatever plays in place of the bent pose. The shoulders,
## arms and head stay the clip's under it, so a gun keeps its hold. A body
## with only the held clip snaps into and out of it on `Actor.slide_low`.
var _slide_anim: Animation
var _slide_clips: Array = [[], [], []]
## Where the slide is: `SLIDE_NONE`, dropping in, held or rising out, and how
## far into that part (seconds of its clip).
var _slide_phase := 0
var _slide_time := 0.0
const SLIDE_NONE := 0
const SLIDE_IN := 1
const SLIDE_HOLD := 2
const SLIDE_OUT := 3
const SLIDE_SETTLE := 4
## Shivering in the cold (`Actor.shivering`): how far into it the body is
## (eased, so it comes on and goes off gently), the shoulders hunched in by
## `shiver_hunch` radians and the chest trembling by `shiver_shake` at
## `shiver_rate` a second. The neck takes the tremor back, so the head (and
## first person's eyes on it) barely moves. View only, the same body in
## every view, and remote players match from the state.
## A sprint plays the pack's own sprint ("sprint") when the travel is within
## `sprint_cone` radians of straight ahead; it leans in already, so the
## stride stretch adds no lean of its own over it.
var sprint_cone := deg_to_rad(50.0)
## How near the lowest a sprint's foot counts as down when the clip is
## measured (a share of the feet's whole rise): see `measure`.
var sprint_ground := 0.25
## The same for a sprint keyed with its feet flat on the floor while down
## (marked "grounded", `Look.use_gait`): a wider band took in the foot
## coming down and lifting, read it far slower than the planted foot goes
## and played the clip too quick (a cadence no sprinter has, and the free
## arm jerking with it).
var grounded_sprint_ground := 0.06
## Crouched on the ground (`crouch_legs`, set by the skin each frame), the
## hips and legs take the crouched walk or the crouched stand
## (`CROUCH_KEYS`, "crouch_idle"), eased in and out at `crouch_legs_rate` a
## second, under whatever the upper body plays (`_crouch_legs_clip`): the
## weapon keeps its hold. The clips are keyed at the game's own crouch, the
## hips `crouch_drop` under the stand, and at `Actor.crouch_speed`. The walk
## is picked and timed from velocity the way a run is; a change between its
## clips keeps the point in the step and crosses over in `crouch_cross` s.
var crouch_legs := false
var crouch_legs_weight := 0.0
var crouch_legs_rate := 6.0
var crouch_cross := 0.2
## The lower body's turn the crouched walk wants (radians); the skin takes
## it over the run's while crouched.
var crouch_twist := 0.0
## How each crouched walk clip carries the body at playback 1, measured from
## its feet like `gaits`.
var crouch_gaits := {}
var _crouch_clips := {}
var _crouch_key := ""
var _crouch_sign := 1.0
var _crouch_speed := 1.0
var _crouch_phase := 0.0
var _crouch_idle_time := 0.0
var _crouch_was := ""
var _crouch_was_sign := 1.0
var _crouch_mix := 1.0
## Which way each crouched walk's legs face (radians to the left, as
## `_legs_yaw`), by key.
var _crouch_yaw := {}
var _sprint_name := ""
## Dead, the whole body turns by `death_turn` (radians, toward the left;
## set by the skin) over the first `death_turn_time` s of the fall.
var death_turn := 0.0
## In a roll, the whole body turns by `roll_turn` (radians, toward the
## left; set by the skin each frame from `Actor.roll_heading`) so it rolls
## the way it goes, forward, sideways or back, whatever way it faces.
var roll_turn := 0.0
## In a vault or mantle, metres the whole body is drawn above the actor
## (down when negative; set by the skin each frame, `ActorSkin._show_vault`),
## so the in-place clip's hips go over the obstacle where the actor's own
## path does not follow them. View only: first person's eyes ride it too.
var vault_lift := 0.0
var death_turn_time := 0.3
var _dead_time := 0.0
## The landing (`landing`, 0..1 through it, -1 for none, and `land_depth`, how
## hard; set by the skin): see `_land_pose`. `_land_still` is how far the body
## is staying where it came down.
var landing := -1.0
var land_depth := 0.0
var land_ease := 0.3
var land_run_squat := 0.6
var _land_still := 1.0
## A landing this light (as `touch_down`'s hardness) is a step down, which
## only the knees give to; from the second on it has the landing's own pose.
var land_light := Vector2(0.1, 0.25)
var _land_share := 1.0
var shiver := 0.0
var shiver_ease := 0.8
var shiver_hunch := 0.09
var shiver_shake := 0.016
var shiver_rate := 13.0
var _shiver_time := 0.0
## Leaning into a storm's wind (`Raid.weather`, DESIGN.md "Frostline"
## whiteouts): on the ground in a storm the chest leans upwind by up to
## `wind_lean` radians, by how strong the storm is where the body stands,
## and is buffeted by `wind_buffet` as the gusts come and go
## (`WeatherView.gust_now`). The neck takes the buffet back, so the eyes
## stay steady. View only, the same body in every view: everyone works it
## out from the same storm cell and where the body stands.
var windward := 0.0
var wind_lean := 0.24
var wind_buffet := 0.05
var wind_ease := 0.6
var _wind_dir := Vector3.FORWARD
var _wind_gust := 0.0
var _wind_time := 0.0
var _raid: Raid
## Flinching from a hit (`Actor.hit_mark`): the pack's hit clips ("hit_chest",
## "hit_head", "hit_stomach", "hit_left", "hit_right", by where it landed)
## laid over the body from the hips up, as the turn each bone makes away
## from where the clip ends (standing again), so the legs keep their stride
## and the arms still reach for the weapon after. The clips are made for a
## hit from the front; one from anywhere else turns them round to come from
## there. `flinch_strength` scales them by how hard the hit was (its four
## steps), `flinch_zone` by where (the stomach clip doubles right over),
## `flinch_in` s eases the body into the clip's first frame, and an older
## flinch fades out over `flinch_out` s when a new one starts. Aimed down
## the sights the body is braced and flinches `flinch_braced` as far. None
## while knocked down (that has its own fall) or dead. View only, the same
## body in every view, and remote players match from the state.
var flinch_strength := [0.4, 0.6, 0.8, 1.0]
var flinch_zone := {Actor.HIT_CHEST: 1.0, Actor.HIT_HEAD: 1.0, Actor.HIT_STOMACH: 0.5,
	Actor.HIT_LEFT: 1.0, Actor.HIT_RIGHT: 1.0}
var flinch_in := 0.05
var flinch_out := 0.1
var flinch_braced := 0.5
const HIT_CLIPS := {Actor.HIT_CHEST: "hit_chest", Actor.HIT_HEAD: "hit_head", Actor.HIT_STOMACH: "hit_stomach",
	Actor.HIT_LEFT: "hit_left", Actor.HIT_RIGHT: "hit_right"}
## Per zone: [clip, [[bone posed, track, the bone the track turns, its end
## rotation inverted], ...]] from the hips up, parents first.
var _hit_clips := {}
## Flinches playing: [zone, seconds in, weight, way (radians), fade left
## (below 0 while not fading)].
var _flinches: Array = []
var _seen_mark := -1
## Bandaging while a heal is used (`Actor.heal_time_left`, the skin puts the
## weapon away meanwhile): both arms play the pack's "heal" clip (Bandage)
## over whatever the legs are doing, eased in and out at `heal_rate`.
var healing := false
var heal_weight := 0.0
var heal_rate := 5.0
var _heal_time := 0.0
var _heal_anim: Animation
var _heal_tracks := {}
## Reaching into a container (`Actor.reach_mark`): the pack's pickups,
## "pickup_high" (PickUp_Table) for one up at hand height, "pickup_crate"
## (Chest_Open) for a crate on the ground and "pickup_low"
## (PickUp_Kneeling) for a bag lying there, each played to `reach_ends` of
## its length (the crate's to the hand in it, before the clip lifts the
## lid up past the chest). All three reach with the left hand, the off hand: with a weapon
## in hand only it plays, the weapon hand keeping its hold; empty-handed
## both arms play. A bag from a stand (under `reach_still`
## m/s) kneels the whole body (the skin plays the clip, `kneeling`), sped by
## `reach_kneel_speed`; on the move the back bends `reach_bend` of the way
## instead. Eased in over `reach_in` s and out over `reach_out`.
var reach_in := 0.12
var reach_out := 0.2
var reach_kneel_speed := 1.6
var reach_still := 0.6
var reach_bend := 0.5
var reach_ends := {Actor.REACH_UP: 1.0, Actor.REACH_BAG: 1.0, Actor.REACH_CRATE: 0.45}
## [what (`Actor.REACH_UP`...), seconds in, kneels] while a reach plays,
## else empty.
var _reaching: Array = []
var _seen_reach := -1
var _reach_anims := {}
const REACH_CLIPS := {Actor.REACH_UP: "pickup_high", Actor.REACH_BAG: "pickup_low", Actor.REACH_CRATE: "pickup_crate"}
## Each side's shoulder and everything under it: [left, right].
var _arm_bones: Array = [[], []]


## See `_arms_follow`: how fast an arm's joint may turn (radians a second)
## and for how long after the arms are taken over; and what puts the weapon
## back in the hand after (set by the skin).
var arms_follow_rate := 30.0
var arms_follow_for := 0.45
var rehold := Callable()
var _arm_was: Array[Quaternion] = []
var _follow_left := 0.0
var _follow_dt := 0.0
var _follow_was := false
## A change of pace or heading, posed ("ChangePace", `_change_pose`): the
## game takes a body from a stand to a run, or back, in a tenth of a second,
## and with only a blend from one clip to the other the legs swung about under
## a trunk that never noticed. `_change` is how much of the change the body has
## still to show, m/s in the world: its velocity less the one it is settled
## at, which follows at `change_settle` a second. A body leans the way it is
## being pushed, so that is the way it leans, whichever way it goes or turns.
## Two key poses, each all on at `change_full` m/s and `change_most` times
## itself at most: [the whole body's lean over its feet, the trunk's own lean
## from the waist (radians, toward the push), how far the hips drop (m)].
## Driving off the trunk goes first; pulling up the hips sit back behind the
## feet while the trunk stays over them. Eased in at `change_rate` a second.
var change_drive := [0.10, 0.17, 0.045]
var change_brake := [0.14, -0.08, 0.08]
var change_full := 6.0
var change_most := 1.25
var change_settle := 5.0
var change_rate := 20.0
## Down the sights it keeps this much, so the eye stays on them.
var change_aimed := 0.4
## Pulling up, the foot in the air (or the one ahead) is set down this much
## further along the way the body was going, and the other this much further
## back (m); turning back at a run, `change_foot_turn` of that.
var change_foot_ahead := 0.32
var change_foot_back := 0.06
var change_foot_turn := 0.5
## See `choose_now`: how big a change (m/s) keeps the run playing through the
## slower paces, and whether the body has turned back and the smoothed
## `velocity` has yet to catch up with it.
var change_passing := 2.5
var _turned_back := false
var _change := Vector3.ZERO
var _change_settled := Vector3.ZERO
var _change_on := 0.0
## How long the body has stood still, 0 to 1 over a fifth of a second.
var _change_still := 0.0
## The foot braced ahead: 0 the lead one, 1 the trailing one, -1 none.
var _change_foot := -1
## The share of its stride each clip has a foot on the ground, from the left
## one's landing at its start (`down` in `tools/blender/clips/gait.py`):
## `matched_phase` meets one clip's step with another's by it.
const FOOT_DOWN := {"walk": 0.60, "walk_gun": 0.60, "jog": 0.33, "jog_gun": 0.33, "run": 0.25, "move_gun": 0.25,
	"sprint": 0.20, "run_back": 0.27, "run_back_gun": 0.27, "jog_back": 0.40, "jog_back_gun": 0.40}


## Turning on the spot (`_advance_step_round`), angles in radians: how far
## the body turns over planted feet before they step round, what is left
## unstepped once the turn has stopped for `step_round_settle` seconds, and
## the furthest a foot is ever left behind.
var step_round_from := deg_to_rad(42.0)
var step_round_rest := deg_to_rad(10.0)
var step_round_most := deg_to_rad(72.0)
var step_round_settle := 0.22
## One foot's step: how long, how high (m), how far its toes drop, and how
## far ahead of a turn still going it lands (seconds of the turn).
var step_round_time := 0.24
var step_round_lift := 0.075
var step_round_toe := 0.3
## Stepping round the hips sink this far onto the standing leg and move this
## far over it (m).
var step_round_sink := 0.03
var step_round_shift := 0.035
var step_round_lead := 0.1
## The hips' share of the feet's turn, and how fast it is given up walking
## off (a second) and the speed (m/s) that counts as walking.
var step_round_hips := 0.55
var step_round_leave := 14.0
var step_round_still := 0.4
## How far each foot (the lead one, the trailing one) stands turned from
## where the body's own pose has it, and how far through its step it is
## (-1 planted).
var foot_behind: Array[float] = [0.0, 0.0]
var _foot_step: Array[float] = [-1.0, -1.0]
var _foot_from: Array[float] = [0.0, 0.0]
var _facing_was := NAN
var _turn_rate := 0.0
var _turn_still := 0.0

## `def` is the skin's entry in `Look.SKINS`, `anims` maps keys to the clips
## found in the model. Works without a skeleton: clips then get the fallback
## speeds and nothing turns.
func setup(def: Dictionary, player: AnimationPlayer, anims: Dictionary) -> void:
	_rig = JointLimits.rig_key(skeleton)
	for key: String in WALK_KEYS + JOG_KEYS.slice(0, 4) + RUN_KEYS + SPRINT_KEYS:
		if not anims.has(key) or (player and not player.has_animation(anims[key])):
			continue
		var travel := Vector3.ZERO
		if skeleton and player:
			# A sprint's feet are down only a moment a step, too short for
			# the median of `measure`; it is read over each whole time down.
			# A clip keyed at the game's own pace says what that is
			# (`Look.use_gait`, "pace"): at 6 m/s a foot is flat on the
			# ground for two or three frames, mostly landing and pushing
			# off, and measured it read a third slow.
			var anim := player.get_animation(anims[key])
			if anim.has_meta("pace"):
				travel = Basis(Vector3.UP, float(anim.get_meta("heading", 0.0))) * Vector3(0.0, 0.0, -float(anim.get_meta("pace")))
				_legs_yaw[anims[key]] = float(anim.get_meta("legs_yaw", 0.0))
			else:
				travel = measure(anim, def.get("feet", ["Foot.L", "Foot.R"]),
						(grounded_sprint_ground if anim.has_meta("grounded") else sprint_ground) if key in SPRINT_KEYS else 0.0)
		if travel.length() < move_threshold and fallback_speed.has(key):
			travel = Vector3(0.0, 0.0, -fallback_speed[key])
		if travel.length() >= move_threshold:
			gaits[key] = travel
	turned_strafes = _legs_yaw.values().any(func(yaw: float) -> bool: return yaw != 0.0)
	if gaits.has("sprint"):
		_sprint_name = anims["sprint"]
	_run_name = anims.get("run", "")
	for key: String in JOG_KEYS.slice(0, 4) + RUN_KEYS + SPRINT_KEYS:
		if player and gaits.has(key) and anims.has(key) and player.has_animation(anims[key]):
			_settle_clips[anims[key]] = player.get_animation(anims[key])
	if skeleton == null:
		return
	for bone in skeleton.get_bone_count():
		if skeleton.get_bone_parent(bone) < 0:
			_roots.append(bone)
	for bone_name: String in def.get("spine", []):
		if skeleton.find_bone(bone_name) >= 0:
			_spine.append(skeleton.find_bone(bone_name))
	_lead = _bones(def.get("lead_leg", []))
	_trail = _bones(def.get("trail_leg", []))
	for leg in [_lead, _trail]:
		if leg.size() == 3:
			_legs.append_array(leg.slice(0, 2))
			_feet.append(leg[2])
			var toes := skeleton.get_bone_children(leg[2])
			_toes.append(toes[0] if toes.size() > 0 else -1)
			_foot_on_shin[leg[2]] = skeleton.get_bone_global_rest(leg[1]).affine_inverse() \
					* skeleton.get_bone_global_rest(leg[2])
	for chain_key: String in ["off_arm", "arm"]:
		var chain := _bones(def.get(chain_key, []))
		_arms.append(chain if chain.size() == 3 else ([] as Array[int]))
	_neck = skeleton.find_bone(def.get("neck", ""))
	_hip_name = def.get("hip_bone", "")
	if player:
		for key: String in gaits:
			if anims.has(key) and not _means.has(anims[key]):
				_means[anims[key]] = _average_pose(player.get_animation(anims[key]))
	if player and anims.has("move_gun") and not _spine.is_empty():
		_overlay_anim = player.get_animation(anims["move_gun"])
		_overlay_all = _tracks_by_bone(_overlay_anim)
		_overlay_tracks = _fact("overlay", _overlay_anim, _find_overlay_tracks)

	if player and anims.has("stand_legs") and not _spine.is_empty():
		_stand_anim = player.get_animation(anims["stand_legs"])
		_stand_tracks = _fact("stand", _stand_anim, _find_stand_tracks)

	if player and not _spine.is_empty() and skeleton.find_bone(_hip_name) >= 0:
		_learn_air(player, anims)

	if player and not _spine.is_empty() and skeleton.find_bone(_hip_name) >= 0:
		var hips := skeleton.find_bone(_hip_name)
		for key: String in CROUCH_KEYS + ["crouch_idle"]:
			if not anims.has(key) or not player.has_animation(anims[key]):
				continue
			var anim := player.get_animation(anims[key])
			var tracks: Array = _fact("crouch", anim, _find_leg_tracks.bind(hips))
			if tracks.is_empty():
				continue
			_crouch_clips[key] = [anim, tracks]
			if key != "crouch_idle":
				var travel := measure(anim, def.get("feet", ["Foot.L", "Foot.R"])) if not anim.has_meta("pace") \
						else Basis(Vector3.UP, float(anim.get_meta("heading", 0.0))) * Vector3(0.0, 0.0, -float(anim.get_meta("pace")))
				_crouch_yaw[key] = float(anim.get_meta("legs_yaw", 0.0))
				if travel.length() >= move_threshold * 0.25:
					crouch_gaits[key] = travel

	if player and anims.has("slide") and _spine.size() > 1:
		var keys := ["slide_start", "slide", "slide_exit"]
		for part in 3:
			if not anims.has(keys[part]) or not player.has_animation(anims[keys[part]]):
				continue
			var anim := player.get_animation(anims[keys[part]])
			_slide_clips[part] = [anim, _fact("slide", anim, _find_slide_tracks)]
		_slide_anim = _slide_clips[1][0] if not _slide_clips[1].is_empty() else null

	# First, so everything after works from the planted legs.
	var stand := WeaponArm.Hook.new()
	stand.name = "StandLegs"
	stand.run = _stand_legs
	skeleton.add_child(stand)
	var clear := WeaponArm.Hook.new()
	clear.name = "ArmsClearArmor"
	clear.run = _clear_arms
	skeleton.add_child(clear)
	# The arm's hooks are added after these, so it reaches from where the
	# turned body has put the shoulders.
	var upper := WeaponArm.Hook.new()
	upper.name = "GunUpperBody"
	upper.run = _overlay_upper
	skeleton.add_child(upper)
	# The chest calmed before the stride's lean, which it would undo; the
	# hips and feet after the stride's stretch, which lifts the feet.
	var trunk := WeaponArm.Hook.new()
	trunk.name = "RunTrunk"
	trunk.run = _settle_trunk
	skeleton.add_child(trunk)
	var stretch := WeaponArm.Hook.new()
	stretch.name = "SprintStride"
	stretch.run = _stretch_stride
	skeleton.add_child(stretch)
	var settle := WeaponArm.Hook.new()
	settle.name = "RunSettle"
	settle.run = _settle_run
	skeleton.add_child(settle)
	# Over the settled run, before the legs turn to the travel: the lean is
	# the body's, about the actor's own right.
	var leaning := WeaponArm.Hook.new()
	leaning.name = "RunLean"
	leaning.run = _run_lean_pose
	skeleton.add_child(leaning)
	var legs := WeaponArm.Hook.new()
	legs.name = "LegsToTravel"
	legs.run = _turn_lower
	skeleton.add_child(legs)
	var slide := WeaponArm.Hook.new()
	slide.name = "SlidePose"
	slide.run = _slide_pose
	skeleton.add_child(slide)
	var low := WeaponArm.Hook.new()
	low.name = "CrouchPose"
	low.run = _crouch_pose
	skeleton.add_child(low)
	var stance := WeaponArm.Hook.new()
	stance.name = "FightStance"
	stance.run = _fight_pose
	skeleton.add_child(stance)
	var cold := WeaponArm.Hook.new()
	cold.name = "Shiver"
	cold.run = _shiver_pose
	skeleton.add_child(cold)
	var windy := WeaponArm.Hook.new()
	windy.name = "WindLean"
	windy.run = _wind_pose
	skeleton.add_child(windy)
	var land := WeaponArm.Hook.new()
	land.name = "SquatPose"
	land.run = _squat_pose
	skeleton.add_child(land)
	# After the squat, whose legs reach for planted feet: a skid's feet go
	# where its legs point.
	var skidding := WeaponArm.Hook.new()
	skidding.name = "SkidPose"
	skidding.run = _skid_pose
	skeleton.add_child(skidding)
	var changing := WeaponArm.Hook.new()
	changing.name = "ChangePace"
	changing.run = _change_pose
	skeleton.add_child(changing)
	# Over the finished legs, before the arms: only turns them.
	var planted := WeaponArm.Hook.new()
	planted.name = "StepRound"
	planted.run = _step_round_pose
	skeleton.add_child(planted)
	var holding := WeaponArm.Hook.new()
	holding.name = "PlantFeet"
	holding.run = _plant_feet
	skeleton.add_child(holding)
	var fitting := WeaponArm.Hook.new()
	fitting.name = "FitFeet"
	fitting.run = _fit_feet
	skeleton.add_child(fitting)
	var seated := WeaponArm.Hook.new()
	seated.name = "RidePose"
	seated.run = _ride_pose
	skeleton.add_child(seated)
	# An emote's hips, legs and back, before the head looks round from them.
	var emoting := WeaponArm.Hook.new()
	emoting.name = "EmoteBody"
	emoting.run = _emote_body
	skeleton.add_child(emoting)
	_head = skeleton.find_bone(def.get("head", "Head"))
	var heading := WeaponArm.Hook.new()
	heading.name = "LookAtAim"
	heading.run = _look_pose
	skeleton.add_child(heading)
	# After the look, so a shot to the head snaps it off the aim a moment.
	if player:
		_learn_hits(player, anims)
	if not _hit_clips.is_empty():
		var flinching := WeaponArm.Hook.new()
		flinching.name = "HitFlinch"
		flinching.run = _flinch_pose
		skeleton.add_child(flinching)


func _bones(names: Array) -> Array[int]:
	var out: Array[int] = []
	for bone_name: String in names:
		if skeleton.find_bone(bone_name) < 0:
			return []
		out.append(skeleton.find_bone(bone_name))
	return out


## A fact about `anim` on this rig, `learn`ed from it by the first body to
## ask and shared from then on (`_clip_facts`): read it, never change it.
func _fact(kind: String, anim: Animation, learn: Callable) -> Variant:
	var key := _clip_key(kind, anim, _spine)
	var known: Variant = _clip_facts.get(key)
	if known == null:
		known = learn.call(anim)
		_clip_facts[key] = known
	return known


## `anim`'s tracks that place or turn a bone, as [bone, track, type].
func _bone_tracks(anim: Animation) -> Array:
	var out := []
	for track in anim.get_track_count():
		var type := anim.track_get_type(track)
		if type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]:
			continue
		var bone := skeleton.find_bone(String(anim.track_get_path(track)).get_slice(":", 1))
		if bone >= 0:
			out.append([bone, track, type])
	return out


## The gun clip's turns of the shoulders, arms and head, bone -> track: the
## spine stays the strafe clip's own, which keeps the chest facing forward
## over the hips.
func _find_overlay_tracks(anim: Animation) -> Dictionary:
	var out := {}
	for entry: Array in _bone_tracks(anim):
		if entry[2] == Animation.TYPE_ROTATION_3D and _is_under(entry[0], _spine[_spine.size() - 1]):
			out[entry[0]] = entry[1]
	return out


## Everything but the spine and what it carries.
func _find_stand_tracks(anim: Animation) -> Array:
	return _bone_tracks(anim).filter(func(entry: Array) -> bool:
		return entry[0] != _spine[0] and not _is_under(entry[0], _spine[0]))


## The hips and the legs, only the hips by place.
func _find_leg_tracks(anim: Animation, hips: int) -> Array:
	return _bone_tracks(anim).filter(func(entry: Array) -> bool:
		return _is_lower(entry[0], hips) and (entry[2] == Animation.TYPE_ROTATION_3D or entry[0] == hips))


## Everything the chest does not carry.
func _find_slide_tracks(anim: Animation) -> Array:
	return _bone_tracks(anim).filter(func(entry: Array) -> bool:
		return not _is_under(entry[0], _spine[_spine.size() - 1]))


## [the hips' and legs' tracks, the turns of everything else].
func _find_air_tracks(anim: Animation, hips: int) -> Array:
	var legs := []
	var rest := []
	for entry: Array in _bone_tracks(anim):
		if _is_lower(entry[0], hips):
			legs.append(entry)
		elif entry[2] == Animation.TYPE_ROTATION_3D:
			rest.append(entry)
	return [legs, rest]


## Whether `bone` is the hips or under them, but not of the spine.
func _is_lower(bone: int, hips: int) -> bool:
	return bone == hips or (_is_under(bone, hips) and bone != _spine[0] and not _is_under(bone, _spine[0]))


## The average rotation of each leg bone and position of each foot over a clip.
func _average_pose(anim: Animation) -> Dictionary:
	var out := {}
	if anim == null or anim.length <= 0.0:
		return out
	var key := _clip_key("mean", anim, [_legs, _feet])
	var known: Variant = _clip_facts.get(key)
	if known != null:
		return known
	var tracks := _tracks_by_bone(anim)
	var steps := 32
	for bone in _legs + _feet:
		var own: Dictionary = tracks.get(bone, {})
		if bone in _legs and own.has(Animation.TYPE_ROTATION_3D):
			var sum := Vector4.ZERO
			var first := Quaternion.IDENTITY
			for i in steps:
				var q: Quaternion = anim.rotation_track_interpolate(own[Animation.TYPE_ROTATION_3D], anim.length * i / steps)
				if i == 0:
					first = q
				elif q.dot(first) < 0.0:
					q = -q
				sum += Vector4(q.x, q.y, q.z, q.w)
			sum = sum.normalized()
			out[bone] = Quaternion(sum.x, sum.y, sum.z, sum.w)
		elif bone in _feet and own.has(Animation.TYPE_POSITION_3D):
			var at := Vector3.ZERO
			for i in steps:
				at += anim.position_track_interpolate(own[Animation.TYPE_POSITION_3D], anim.length * i / steps)
			out[bone] = at / steps
	_clip_facts[key] = out
	return out


## How a clip moves the body at playback speed 1, in the actor's space, read
## from its feet: whichever foot is on the ground slides back under the body
## as fast as the body goes. Zero if the feet can't be found or don't slide.
##
## With `ground_share` above 0, a foot counts as down while it is within that
## share of the feet's whole rise of the lowest, and the travel is how far
## the feet go back over all the time they are down: for a clip whose feet
## touch only a moment (a sprint), where single steps are mostly the
## landing and the push.
func measure(anim: Animation, feet: Array, ground_share := 0.0) -> Vector3:
	if anim == null or skeleton == null or anim.length <= 0.0:
		return Vector3.ZERO
	var foot_bones: Array[int] = []
	for foot: String in feet:
		if skeleton.find_bone(foot) >= 0:
			foot_bones.append(skeleton.find_bone(foot))
	if foot_bones.is_empty():
		return Vector3.ZERO
	var tracks := _tracks_by_bone(anim)
	# Skeleton space to the actor's: scale, the model's half turn, all of it.
	var to_actor := actor.global_basis.inverse() * skeleton.global_basis
	var steps := 64
	var dt := anim.length / steps
	var spots := []
	var low := INF
	var high := -INF
	for foot in foot_bones:
		var path: Array[Vector3] = []
		# The foot's path in skeleton space is the rig's and the clip's alone.
		var key := _clip_key("foot", anim, [foot, steps])
		var known: Variant = _clip_facts.get(key)
		var raw: PackedVector3Array
		if known != null:
			raw = known
		else:
			for i in steps + 1:
				raw.append(_bone_position(foot, anim, tracks, i * dt))
			_clip_facts[key] = raw
		for i in steps + 1:
			var at := to_actor * raw[i]
			path.append(at)
			low = minf(low, at.y)
			high = maxf(high, at.y)
		spots.append(path)
	if high - low < 0.0001:
		return Vector3.ZERO
	# A foot is on the ground while it is near the lowest any foot gets.
	var ground := low + (high - low) * (ground_share if ground_share > 0.0 else 0.1)
	if ground_share > 0.0:
		var moved := Vector3.ZERO
		var down := 0.0
		for path: Array[Vector3] in spots:
			for i in steps:
				if maxf(path[i].y, path[i + 1].y) <= ground:
					moved += path[i + 1] - path[i]
					down += dt
		return -Vector3(moved.x, 0.0, moved.z) / down if down > 0.0 else Vector3.ZERO
	var xs: Array[float] = []
	var zs: Array[float] = []
	for path: Array[Vector3] in spots:
		for i in steps:
			if maxf(path[i].y, path[i + 1].y) > ground:
				continue
			var slide := (path[i + 1] - path[i]) / dt
			xs.append(slide.x)
			zs.append(slide.z)
	if xs.is_empty():
		return Vector3.ZERO
	xs.sort()
	zs.sort()
	# The median ignores the moment a foot lands or lifts off.
	var mid := xs.size() >> 1
	return -Vector3(xs[mid], 0.0, zs[mid])


func _tracks_by_bone(anim: Animation) -> Dictionary:
	var key := _clip_key("tracks", anim)
	var known: Variant = _clip_facts.get(key)
	if known != null:
		return known
	var out := {}
	for track in anim.get_track_count():
		var type := anim.track_get_type(track)
		if type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var bone := skeleton.find_bone(String(anim.track_get_path(track)).get_slice(":", 1))
		if bone < 0:
			continue
		if not out.has(bone):
			out[bone] = {}
		out[bone][type] = track
	_clip_facts[key] = out
	return out


## The key for a fact about `anim` on this rig (`_clip_facts`).
func _clip_key(kind: String, anim: Animation, extra: Variant = null) -> int:
	if _rig == 0:
		_rig = JointLimits.rig_key(skeleton)
	return hash([kind, anim.get_instance_id(), anim.length, anim.get_track_count(), _rig, extra])


## Where a bone is in skeleton space at a time in a clip, from the clip's
## tracks and the rest pose for anything the clip leaves alone.
func _bone_position(bone: int, anim: Animation, tracks: Dictionary, time: float) -> Vector3:
	var at := Transform3D.IDENTITY
	var up := bone
	while up >= 0:
		var rest := skeleton.get_bone_rest(up)
		var own: Dictionary = tracks.get(up, {})
		var position: Vector3 = anim.position_track_interpolate(own[Animation.TYPE_POSITION_3D], time) \
				if own.has(Animation.TYPE_POSITION_3D) else rest.origin
		var rotation: Quaternion = anim.rotation_track_interpolate(own[Animation.TYPE_ROTATION_3D], time) \
				if own.has(Animation.TYPE_ROTATION_3D) else rest.basis.get_rotation_quaternion()
		var size: Vector3 = anim.scale_track_interpolate(own[Animation.TYPE_SCALE_3D], time) \
				if own.has(Animation.TYPE_SCALE_3D) else rest.basis.get_scale()
		at = Transform3D(Basis(rotation) * Basis.from_scale(size), position) * at
		up = skeleton.get_bone_parent(up)
	return at.origin


## Which clip to play for a velocity in the actor's space, or {} to stand.
## Returns {"key", "speed" (playback speed, negative to play it backwards),
## "twist" (radians to turn the lower body, positive toward the left)}.
## `armed` means a gun is up, which runs forward with the gun-holding clip.
## `current` and `current_sign` are what is playing now. `sprint` asks for
## the sprint clip, taken while the travel is near enough straight ahead
## and no gun is up. `target_speed` is the optional instantaneous horizontal
## speed used to skip a transient walk flash when accelerating past walk speed
## or decelerating to a stop.
func choose(local_velocity: Vector3, armed: bool, current := "", current_sign := 1.0, sprint := false, target_speed := -1.0) -> Dictionary:
	var flat := Vector3(local_velocity.x, 0.0, local_velocity.z)
	var speed := flat.length()
	if speed < move_threshold or gaits.is_empty():
		return {}
	var goal: float = speed if target_speed < 0.0 else target_speed
	var strolling := current in ["walk", "walk_gun"]
	var walk_cutoff := _pace_top("walk", "jog")
	if goal < move_threshold and speed < walk_cutoff * 0.6 and not strolling:
		return {}
	# From a stand, a pace the legs have not half caught up with is still
	# rising: a run's first steps would flash the walk on the way.
	if goal < walk_cutoff and speed < goal * 0.5 and not gaits.has(current):
		return {}
	var walking: bool = gaits.has("walk") and speed < (walk_cutoff * 1.08 if strolling else walk_cutoff) \
			and (strolling or goal < walk_cutoff) and goal >= move_threshold
	var was_jog := current in ["jog", "jog_gun", "jog_back", "jog_back_gun"]
	var jog_cutoff := _pace_top("jog", "run")
	# Sped up through its pace, or slowing to a stop, the run plays on: only
	# a body that means to go this slowly takes the slow run.
	var jogging := not walking and speed < (jog_cutoff * 1.08 if was_jog else jog_cutoff) \
			and (was_jog or (goal < jog_cutoff and goal >= move_threshold))
	var keys := WALK_KEYS if walking else (JOG_KEYS if jogging else RUN_KEYS)
	var candidates: Array[String] = []
	for key: String in keys:
		if not gaits.has(key):
			continue
		if key in GUN_KEYS and not armed:
			continue
		if armed and gaits.has(_with_gun(key)):
			continue
		if jogging and key == "run_back" and gaits.has("jog_back"):
			continue
		candidates.append(key)
	if candidates.is_empty():
		candidates.assign(gaits.keys().filter(func(k: String) -> bool: return (armed or k not in GUN_KEYS) and k not in SPRINT_KEYS))
		if candidates.is_empty():
			candidates.assign(gaits.keys())
	var want := heading(flat)
	var best := {}
	var best_cost := INF
	for key in candidates:
		for sign: float in [1.0, -1.0]:
			var travel: Vector3 = gaits[key] * sign
			var off := wrapf(want - heading(travel), -PI, PI)
			var cost := absf(off) + (reverse_cost if sign < 0.0 else 0.0)
			if sign > 0.0 and key in ["run_left", "run_right"] and turned_strafes:
				var past := off * signf(heading(travel)) / 0.4
				cost += (strafe_back_cost if past > 0.0 else strafe_ahead_cost) * minf(absf(past), 1.0)
			if key == current and sign == current_sign:
				cost -= stickiness
			if cost < best_cost:
				best_cost = cost
				best = {"key": key, "sign": sign, "off": off}
	if sprint and not walking and not armed and gaits.has("sprint"):
		var ahead := wrapf(want - heading(gaits["sprint"]), -PI, PI)
		if absf(ahead) < sprint_cone:
			best = {"key": "sprint", "sign": 1.0, "off": ahead}
	var native: float = gaits[best["key"]].length()
	# A run lengthens its stride past a relaxed cadence; a walk never does.
	var reach := 1.0 if walking or _means.is_empty() else clampf(speed / (native * relaxed_cadence), 1.0, max_stride)
	if turned_strafes and best["key"] in ["run_left", "run_right"] and speed < native:
		# Slower than it is keyed (aiming down the sights), a strafe takes
		# shorter steps as well as fewer: at its whole stride it bounded
		# along in slow motion.
		reach = maxf(sqrt(speed / native), strafe_stride_least)
	var playback := clampf(speed / (native * reach), min_playback, max_playback)
	return {"key": best["key"], "speed": playback * best["sign"], "stride": reach,
		"twist": clampf(best["off"], -max_twist, max_twist)}


## `choose` for the way the actor goes now. The smoothed velocity turns round
## through nothing, and going by it a body turning back flashed through the
## slow run, the walk and the stand in six frames, its legs snapping at each:
## a body already going the other way is taken at its word, and one whose pace
## is still changing (`change_passing`, m/s) is only passing through the
## slower paces, so the run plays on through them.
func choose_now(armed: bool, current := "", current_sign := 1.0, sprint := false) -> Dictionary:
	var now := actor.global_basis.orthonormalized().inverse() * actor.velocity
	now.y = 0.0
	var goal := now.length()
	if goal >= move_threshold and gaits.has(current) and current not in WALK_KEYS \
			and _change_now().length() > change_passing:
		goal = maxf(goal, _pace_top("jog", "run") if gaits.has("jog") else goal)
	return choose(now if _turned_back else velocity, armed, current, current_sign, sprint, goal)


## How far the actor's velocity is from the one the body is settled at.
func _change_now() -> Vector3:
	return Vector3(actor.velocity.x, 0.0, actor.velocity.z) - _change_settled


## The speed (m/s) up to which `key` plays before `next` takes over: the one
## as many times over `key`'s own as it is under `next`'s. Without a `next`
## a walk goes to `walk_ceiling`.
func _pace_top(key: String, next: String) -> float:
	if not gaits.has(key):
		return 0.0
	var own: float = (gaits[key] as Vector3).length()
	if gaits.has(next):
		return sqrt(own * (gaits[next] as Vector3).length())
	return own * walk_ceiling if key == "walk" else INF


## The clip that stands in for `key` with a gun up, or "".
static func _with_gun(key: String) -> String:
	match key:
		"walk": return "walk_gun"
		"jog": return "jog_gun"
		"run": return "move_gun"
		"run_back": return "run_back_gun"
		"jog_back": return "jog_back_gun"
	return ""


## The angle of a direction in the actor's space: 0 straight ahead, positive
## toward the left.
static func heading(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


## Each frame, before `choose`: follows the actor's velocity and eases the
## lower body and the gun-holding upper body toward what was last chosen.
func update(delta: float) -> void:
	if actor == null:
		return
	var local := actor.global_basis.orthonormalized().inverse() * actor.velocity
	velocity = velocity.lerp(local, 1.0 - exp(-velocity_follow * delta))
	_still_delta += delta
	_plant_delta += delta
	_fit_delta += delta
	_run_lean = lerpf(_run_lean, _run_lean_wanted(), 1.0 - exp(-run_lean_rate * 2.0 * delta))
	_stride_lean_w = move_toward(_stride_lean_w, 0.0 if _sprint_clip() else 1.0, 5.0 * delta)
	_cut_lean = lerpf(_cut_lean, _cut_lean_wanted(delta), 1.0 - exp(-cut_lean_rate * delta))
	_cut_velocity = Vector3(actor.velocity.x, 0.0, actor.velocity.z)
	_advance_change(delta)
	twist = move_toward(twist, twist_target, twist_rate * delta * maxf(absf(twist_target - twist), 0.15))
	_legs_face = move_toward(_legs_face, _crouch_yaw.get(_crouch_key, 0.0) if crouch_legs else _legs_yaw.get(current_anim, 0.0), twist_rate * delta)
	_strafing = move_toward(_strafing, 1.0 if not crouch_legs and _legs_yaw.get(current_anim, 0.0) != 0.0 else 0.0, twist_rate * delta)
	overlay_weight = move_toward(overlay_weight, 1.0 if overlay and not _overlay_tracks.is_empty() else 0.0,
			overlay_rate * delta)
	stride = move_toward(stride, stride_target, stride_rate * delta)
	var settling := _settle_clips.has(current_anim) and not actor.is_dead and actor.vehicle == null \
			and actor.airborne_time <= 0.0 and actor.slide_low <= 0.001 and not actor.crouched
	settle_weight = move_toward(settle_weight, 1.0 if settling else 0.0, settle_rate * delta)
	_run_chest = move_toward(_run_chest, _run_chest_wanted(), run_chest_rate * delta)
	# A roll takes the hips and legs at once: still held half to the stand
	# as the body passed upside down, the whole of it flipped over.
	var quick := 1.0 / maxf(tumble_ease, 0.001) if _tumbling() else 0.0
	stand_legs_weight = move_toward(stand_legs_weight, 1.0 if stand_legs and not _stand_tracks.is_empty() else 0.0,
			maxf(stand_legs_rate, quick) * delta)
	_advance_air(delta, quick)
	shiver = move_toward(shiver, 1.0 if actor.shivering and not actor.is_dead else 0.0, shiver_ease * delta)
	skid_weight = move_toward(skid_weight, 1.0 if skid and not actor.is_dead else 0.0, skid_rate * delta)
	_update_look(delta)
	_shiver_time += delta
	_update_wind(delta)
	var shared := ActionPose.of(actor)
	shared.advance(delta)
	phone_weight = shared.phone
	var fighting := actor.get_active_weapon() is MeleeWeapon and not actor.is_dead and actor.vehicle == null \
			and actor.airborne_time <= 0.0 and actor.slide_low <= 0.001 and not (actor.cmd != null and actor.cmd.phone)
	fight = move_toward(fight, 1.0 if fighting else 0.0, fight_rate * delta)
	var held := actor.get_active_weapon() as Gun
	var bracing := held != null and shared.shoulders_never(held) and not actor.is_dead and actor.vehicle == null \
			and actor.airborne_time <= 0.0 and actor.slide_low <= 0.001 and not (actor.cmd != null and actor.cmd.phone)
	brace = move_toward(brace, 1.0 if bracing else 0.0, fight_rate * delta)
	var gunning := held != null and not bracing and not actor.is_dead and actor.vehicle == null \
			and actor.airborne_time <= 0.0 and actor.slide_low <= 0.001 and not (actor.cmd != null and actor.cmd.phone)
	gun_stance = move_toward(gun_stance, 1.0 if gunning else 0.0, fight_rate * delta)
	if _stand_anim and _stand_anim.length > 0.0:
		_stand_time = fposmod(_stand_time + delta, _stand_anim.length)
	_dead_time = _dead_time + delta if actor.is_dead else 0.0
	_advance_slide(delta)
	_advance_crouch(delta)
	_advance_step_round(delta)
	_advance_flinch(delta)
	_advance_gestures(delta)
	_advance_arms_follow(delta)
	if ride != null and is_instance_valid(ride):
		_ride_on = ride
	if _ride_on != null and not is_instance_valid(_ride_on):
		_ride_on = null
	var riding := ride != null and _ride_on != null
	ride_weight = move_toward(ride_weight, 1.0 if riding else 0.0, ride_rate * delta)
	_hands = _hands.move_toward(ride_hands if riding else Vector2.ZERO, ride_rate * delta)
	if ride_weight <= 0.0:
		_ride_on = null


## Puts the hips and legs in the relaxed stand, under whatever the upper body
## is doing.
func _stand_legs() -> void:
	_slide_clip()
	_stand_legs_clip()
	_land_pose()
	_air_pose()
	_crouch_legs_clip()


func _stand_legs_clip() -> void:
	if stand_legs_weight <= 0.0 or _stand_anim == null:
		return
	var hips := -1 if stand_legs_hips else skeleton.find_bone(_hip_name)
	for entry: Array in _stand_tracks:
		var bone: int = entry[0]
		if bone == hips or (hips >= 0 and not _is_under(bone, hips)):
			continue
		if entry[2] == Animation.TYPE_ROTATION_3D:
			var q := _stand_anim.rotation_track_interpolate(entry[1], _stand_time)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(q, stand_legs_weight))
		else:
			var at := _stand_anim.position_track_interpolate(entry[1], _stand_time)
			skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone).lerp(at, stand_legs_weight))


## True for a body with the jump's own poses.
func knows_jump() -> bool:
	return _air_clips.size() == AIR_CLIPS.size()


func _learn_air(player: AnimationPlayer, anims: Dictionary) -> void:
	var hips := skeleton.find_bone(_hip_name)
	for key in AIR_CLIPS:
		if not anims.has(key) or not player.has_animation(anims[key]):
			continue
		var anim := player.get_animation(anims[key])
		var found: Array = _fact("air", anim, _find_air_tracks.bind(hips))
		_air_clips[key] = [anim, found[0], found[1]]


## Leaving the ground out of a stride at `phase` of its gait (-1 from a
## stand): the foot that is down, or was last, pushes off and the other leads.
func leave_ground(phase: float) -> void:
	air_lead = 1 if phase >= 0.0 and fposmod(phase + 0.06, 1.0) < 0.48 else 0


## How much of a leap the body's travel makes of a jump.
func _leap_now() -> float:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 0.1 or absf(heading(flat)) > leap_side:
		return 0.0
	return smoothstep(leap_from.x, leap_from.y, flat.length())


## Follows the body through the air: see `air_legs`.
func _advance_air(delta: float, quick: float) -> void:
	var up := air_legs and knows_jump()
	air_legs_weight = move_toward(air_legs_weight, 1.0 if up else 0.0, maxf(1.0 / maxf(air_in if up else air_out, 0.001), quick) * delta)
	if landing >= 0.0:
		_land_still = move_toward(_land_still, _staying(), delta / 0.12)
	var bare := 1.0 if actor.get_active_weapon() == null and _emote_now()[0] == "" else 0.0
	# A weapon drawn takes the arms at once: they settle on it from wherever
	# the frame before had them, and from the jump's it was a bent wrist.
	_air_bare = move_toward(_air_bare, 1.0, delta / 0.2) if bare > 0.0 and (up or landing >= 0.0 or air_legs_weight > 0.0) else bare
	if not up:
		_air_was = false
		return
	var vy := actor.velocity.y
	if not _air_was:
		_air_was = true
		_air_rise = maxf(vy, 0.0)
		_air_at = 0.0 if vy > 1.0 else 0.5
		_air_falling = 0.0
		_air_loop = 0.0
		air_leap = _leap_now()
	air_leap = move_toward(air_leap, _leap_now(), 3.0 * delta)
	_air_loop += delta
	_air_rise = maxf(_air_rise, vy)
	var want := 0.0
	if vy > 0.0:
		want = 0.5 * (1.0 - vy / maxf(_air_rise, 0.1))
		_air_falling = 0.0
	else:
		var fallen := -vy / maxf(actor.gravity, 0.1) / air_time
		want = 0.5 + minf(fallen, air_open - 0.5)
		if fallen > air_open - 0.5:
			_air_falling += delta
		want = maxf(want, 1.0 - _until_ground(-vy) / air_time)
	_air_at = move_toward(_air_at, clampf(want, 0.0, 1.0), air_catch * delta / air_time)


## Seconds until a body falling at `speed` meets the ground, as far ahead as
## the legs need to know; further off than that, INF. A body too far off to
## look for the ground is taken to come down where it went up.
func _until_ground(speed: float) -> float:
	var g := maxf(actor.gravity, 0.1)
	if not plant_fine:
		return maxf((_air_rise - speed) / g, 0.0) if _air_rise > 0.0 else INF
	var ahead := (1.0 - air_open) * air_time
	var reach := speed * ahead + 0.5 * g * ahead * ahead
	if _air_query == null:
		_air_query = PhysicsRayQueryParameters3D.new()
	_air_query.collision_mask = actor.collision_mask
	_air_query.exclude = [actor.get_rid()]
	_air_query.from = actor.global_position + Vector3(0.0, 0.3, 0.0)
	_air_query.to = actor.global_position - Vector3(0.0, reach, 0.0)
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(_air_query)
	if hit.is_empty():
		return INF
	var height := maxf(actor.global_position.y - (hit["position"] as Vector3).y, 0.0)
	return (sqrt(speed * speed + 2.0 * g * height) - speed) / g


## Has `lay` pose the hips and legs (their tracks `legs`) and keeps `weight`
## of it, the chest as it was over them but for `lean` radians forward; with
## the hands empty `upper` poses everything above the hips too.
func _lay_whole(lay: Callable, legs: Array, upper: Callable, weight: float, lean: float, stepping: float) -> void:
	var trunk := _trunk_turns()
	_lay_move(lay, legs, weight, stepping)
	_keep_trunk(trunk, weight)
	if _air_bare < 1.0:
		var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
		var right := (to_skeleton * Basis(Vector3.UP, twist) * Vector3.RIGHT).normalized()
		_turn_spine(Quaternion(right, -lean * weight * (1.0 - _air_bare)))
	if _air_bare > 0.0:
		upper.call(weight * smoothstep(0.0, 1.0, _air_bare))


func _lay_air(part: int, weight: float) -> void:
	var jump: Array = _air_clips["jump_up"]
	_lay_legs(jump[0], jump[part], _air_at * (jump[0] as Animation).length, weight)
	if air_leap > 0.001:
		var leap: Array = _air_clips["jump_leap_r" if air_lead == 1 else "jump_leap_l"]
		_lay_legs(leap[0], leap[part], _air_at * (leap[0] as Animation).length, weight * air_leap)
	var falling := _falling()
	if falling > 0.001:
		var fall: Array = _air_clips["jump_fall"]
		_lay_legs(fall[0], fall[part], fposmod(_air_loop, (fall[0] as Animation).length), weight * falling)


## How far a long drop has the body in the falling pose, let go as the legs
## reach for the ground.
func _falling() -> float:
	return smoothstep(0.0, 0.35, _air_falling) * (1.0 - smoothstep(air_open, 0.96, _air_at))


func _air_weight() -> float:
	return smoothstep(0.0, 1.0, air_legs_weight) * air_share * (1.0 - legs_owned) if knows_jump() else 0.0


## How much a stance (a fighter's, a gunner's) has of the legs: none of
## them in the air and coming down, or it set the feet a stride apart under
## the jump and drew them along the ground through the landing.
func _stance_share() -> float:
	return 1.0 - maxf(_air_weight(), _land_weight())


## The jump, the leap and the fall over whatever plays under them, and at the
## touchdown the pose the feet came down in, giving way to the landing or
## the stride.
func _air_pose() -> void:
	var weight := _air_weight()
	if weight <= 0.001 or _lead.size() != 3 or _trail.size() != 3:
		return
	_lay_whole(_lay_air.bind(1, 1.0), _air_clips["jump_up"][1], func(w: float) -> void: _lay_air(2, w), weight,
			lerpf(air_lean.x, air_lean.y, air_leap), 0.0)


## 1 for a body staying where it is, 0 for one on its way.
func _staying() -> float:
	return 1.0 if Vector2(velocity.x, velocity.z).length() < 1.2 and (actor.cmd == null or actor.cmd.move.length() < 0.1) else 0.0


## The feet meet the ground, `hardness` the speed down as a share of the
## hardest landing's.
func touch_down(hardness := 1.0) -> void:
	_land_still = _staying()
	_land_share = smoothstep(land_light.x, land_light.y, hardness)


## How far the landing's own pose is on. A body running on has none: it is
## already in its stride, whose knees give instead (`_squat_pose`).
func _land_weight() -> float:
	if landing < 0.0 or not knows_jump() or _lead.size() != 3 or _trail.size() != 3 or slide_shown() > 0.001 or skid_weight > 0.001:
		return 0.0
	return (1.0 - smoothstep(1.0 - land_ease, 1.0, landing)) * smoothstep(0.0, 1.0, _land_still) * _land_share * (1.0 - crouch_layer()) \
			* (1.0 - legs_owned)


## Lays the landing on the spot, from the pose the jump ends in: down over the
## feet and up again, between `LAND` and `LAND_HARD` by how hard it was.
func _land_pose() -> void:
	var weight := _land_weight()
	if weight <= 0.001:
		return
	_lay_whole(_lay_land.bind(1, 1.0), _air_clips["jump_land"][1], func(w: float) -> void: _lay_land(2, w), weight,
			air_lean.z * clampf(squat, 0.0, 1.0), 1.0)


func _lay_land(part: int, weight: float) -> void:
	var soft: Array = _air_clips["jump_land"]
	var hard: Array = _air_clips["jump_land_hard"]
	_lay_legs(soft[0], soft[part], landing * (soft[0] as Animation).length, weight)
	var deep := smoothstep(0.5, 1.0, land_depth)
	if deep <= 0.001:
		return
	if part == 1:
		_lay_move(_lay_legs.bind(hard[0], hard[1], landing * (hard[0] as Animation).length, 1.0), hard[1], deep, 0.0)
	else:
		_lay_legs(hard[0], hard[2], landing * (hard[0] as Animation).length, weight * deep)


## True while the clip playing is the pack's sprint.
func _sprint_clip() -> bool:
	return _sprint_name != "" and current_anim == _sprint_name


## Picks the crouched walk clip for the way the body goes (or the crouched
## stand) and steps it, crossing over from the last one.
func _advance_crouch(delta: float) -> void:
	crouch_legs_weight = move_toward(crouch_legs_weight, 1.0 if crouch_legs and not _crouch_clips.is_empty() else 0.0,
			maxf(crouch_legs_rate, 1.0 / maxf(tumble_ease, 0.001) if _tumbling() else 0.0) * delta)
	if crouch_legs and _slide_phase == SLIDE_SETTLE:
		crouch_legs_weight = clampf((_slide_time - slide_settle_from) / (slide_settle - slide_settle_from), 0.0, 1.0)
	crouch_twist = 0.0
	if crouch_legs_weight <= 0.0:
		_crouch_key = ""
		_crouch_mix = 1.0
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	var key := "crouch_idle"
	var sign := 1.0
	var playback := 1.0
	if speed >= move_threshold and not crouch_gaits.is_empty():
		var want := heading(flat)
		var best_cost := INF
		for k: String in crouch_gaits:
			for s: float in [1.0, -1.0]:
				var off := wrapf(want - heading(crouch_gaits[k] * s), -PI, PI)
				var cost := absf(off) + (reverse_cost if s < 0.0 else 0.0)
				if k == _crouch_key and s == _crouch_sign:
					cost -= stickiness
				if cost < best_cost:
					best_cost = cost
					key = k
					sign = s
					crouch_twist = clampf(off, -max_twist, max_twist)
		playback = clampf(speed / (crouch_gaits[key] as Vector3).length(), min_playback, max_playback)
	if not _crouch_clips.has(key):
		key = _crouch_key if _crouch_clips.has(_crouch_key) else (_crouch_clips.keys()[0] as String)
	if key != _crouch_key:
		_crouch_was = _crouch_key
		_crouch_mix = 0.0 if _crouch_clips.has(_crouch_was) else 1.0
		_crouch_key = key
	_crouch_sign = sign
	_crouch_speed = playback * sign
	_crouch_mix = move_toward(_crouch_mix, 1.0, delta / maxf(crouch_cross, 0.01))
	_crouch_idle_time += delta
	if key != "crouch_idle":
		var length := (_crouch_clips[key][0] as Animation).length
		_crouch_phase = fposmod(_crouch_phase + delta * _crouch_speed / maxf(length, 0.01), 1.0)


## How far the crouched walk's legs are laid on now (0..1).
func crouch_layer() -> float:
	return smoothstep(0.0, 1.0, crouch_legs_weight) if _crouch_clips.has(_crouch_key) else 0.0


## Lays the crouched walk's hips and legs on and keeps the upper body as it
## was over the stand, only carried down with the hips.
func _crouch_legs_clip() -> void:
	var weight := crouch_layer()
	if weight <= 0.001 or actor == null or _lead.size() != 3 or _trail.size() != 3:
		return
	var trunk := _trunk_turns()
	_lay_move(_lay_crouch_clips, _crouch_clips[_crouch_key][1], weight, 1.0)
	_keep_trunk(trunk, weight)


func _lay_crouch_clips() -> void:
	if _crouch_mix < 1.0 and _crouch_clips.has(_crouch_was):
		_lay_crouch(_crouch_was, 1.0)
		_lay_crouch(_crouch_key, smoothstep(0.0, 1.0, _crouch_mix))
	else:
		_lay_crouch(_crouch_key, 1.0)


## Has `lay` pose the hips and legs (the bones of `tracks`) and keeps
## `weight` of it. Part way between two poses the joints' turns alone swing
## the feet through the floor and off it again, so each foot goes straight
## from where it was to where the move has it, the leg reaching it, lifted
## over the ground on the way by `stepping` of a step.
func _lay_move(lay: Callable, tracks: Array, weight: float, stepping: float) -> void:
	if weight >= 0.999:
		lay.call()
		return
	var legs := [_lead, _trail]
	var were: Array[Transform3D] = [skeleton.get_bone_global_pose(_lead[2]), skeleton.get_bone_global_pose(_trail[2])]
	var turns: Array[Quaternion] = []
	var spots: Array[Vector3] = []
	for entry: Array in tracks:
		turns.append(skeleton.get_bone_pose_rotation(entry[0]))
		spots.append(skeleton.get_bone_pose_position(entry[0]))
	lay.call()
	var feet: Array[Transform3D] = [skeleton.get_bone_global_pose(_lead[2]), skeleton.get_bone_global_pose(_trail[2])]
	for i in tracks.size():
		var bone: int = tracks[i][0]
		if tracks[i][2] == Animation.TYPE_ROTATION_3D:
			skeleton.set_bone_pose_rotation(bone, turns[i].slerp(skeleton.get_bone_pose_rotation(bone), weight))
		else:
			skeleton.set_bone_pose_position(bone, spots[i].lerp(skeleton.get_bone_pose_position(bone), weight))
	var up := (skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized() * Vector3.UP).normalized()
	var most := move_step_most / skeleton.global_basis.get_scale().y
	for i in 2:
		var leg: Array[int] = legs[i]
		var foot := were[i].interpolate_with(feet[i], weight)
		if stepping > 0.0:
			var way := feet[i].origin - were[i].origin
			foot.origin += up * minf((way - up * way.dot(up)).length() * move_step_lift, most) * stepping * sin(PI * weight)
		_reach(leg, foot.origin)
		foot.origin = skeleton.get_bone_global_pose(leg[2]).origin
		skeleton.set_bone_global_pose(leg[2], foot)


## Puts the hips `height` (skeleton space, along `up`) and has each leg
## reach the foot the clip put down, which keeps its turn.
func _lift_hips(hips: int, height: float, up: Vector3) -> void:
	var feet: Array[Transform3D] = [skeleton.get_bone_global_pose(_lead[2]), skeleton.get_bone_global_pose(_trail[2])]
	var low := skeleton.get_bone_global_pose(hips)
	low.origin += up * (height - low.origin.dot(up))
	skeleton.set_bone_global_pose(hips, low)
	var legs := [_lead, _trail]
	for i in 2:
		var leg: Array[int] = legs[i]
		_reach(leg, feet[i].origin)
		skeleton.set_bone_global_pose(leg[2], feet[i])


## How each bone of the spine sits now (its turn in skeleton space).
func _trunk_turns() -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for bone in _spine:
		out.append(skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion())
	return out


## The share of a turn of the hips each bone of the spine has given back by
## then, from the bottom up: a crouched strafe turns them 50 degrees, too far
## for the waist alone.
const TRUNK_BACK: Array[float] = [0.38, 0.72, 1.0]


## Turns the spine back to how it sat in `trunk` (each bone's turn in
## skeleton space), so a clip laid on the hips does not tip or turn the chest.
func _keep_trunk(trunk: Array[Quaternion], weight: float) -> void:
	if trunk.is_empty():
		return
	var brought := skeleton.get_bone_global_pose(_spine[0]).basis.get_rotation_quaternion() * trunk[0].inverse()
	if brought.w < 0.0:
		brought = -brought
	for i in trunk.size():
		var now := skeleton.get_bone_global_pose(_spine[i])
		var back: float = TRUNK_BACK[i] if trunk.size() == TRUNK_BACK.size() else 1.0
		var turn := Quaternion.IDENTITY.slerp(brought, 1.0 - back * weight) * trunk[i]
		now.basis = Basis(turn).scaled_local(now.basis.get_scale())
		skeleton.set_bone_global_pose(_spine[i], now)


func _lay_crouch(key: String, weight: float) -> void:
	var anim: Animation = _crouch_clips[key][0]
	var time := fposmod(_crouch_idle_time, anim.length) if key == "crouch_idle" else _crouch_phase * anim.length
	_lay_legs(anim, _crouch_clips[key][1], time, weight)


## Lays a clip's hips and leg tracks (`tracks`: [bone, track, type]) on at
## `time`, by `weight`.
func _lay_legs(anim: Animation, tracks: Array, time: float, weight: float) -> void:
	for entry: Array in tracks:
		var bone: int = entry[0]
		if entry[2] == Animation.TYPE_ROTATION_3D:
			var q := anim.rotation_track_interpolate(entry[1], time)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(q, weight))
		else:
			var at := anim.position_track_interpolate(entry[1], time)
			skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone).lerp(at, weight))


## Swings each upper arm out from the body by `arm_clear` at the elbow:
## out along the line from the middle of the shoulders, across the arm.
func _clear_arms() -> void:
	if arm_clear <= 0.0 or _arms.size() < 2 or _arms[0].is_empty() or _arms[1].is_empty():
		return
	var meter := 1.0 / skeleton.global_basis.get_scale().y
	var middle := (skeleton.get_bone_global_pose(_arms[0][0]).origin + skeleton.get_bone_global_pose(_arms[1][0]).origin) * 0.5
	for arm: Array[int] in _arms:
		var pose := skeleton.get_bone_global_pose(arm[0])
		var along := skeleton.get_bone_global_pose(arm[1]).origin - pose.origin
		var length := along.length()
		var outward := pose.origin - middle
		outward -= along.normalized() * outward.dot(along.normalized())
		if length < 0.001 or outward.length() < 0.001:
			continue
		var axis := along.cross(outward).normalized()
		pose.basis = Basis(axis, atan(arm_clear * meter / length)) * pose.basis
		skeleton.set_bone_global_pose(arm[0], pose)


## Steps the slide through its clips: the drop into it as it starts, the
## held slide looped while it lasts, and the rise out once it ends (cut
## short by a jump out of it). A part the body has no clip for is skipped.
func _advance_slide(delta: float) -> void:
	if _slide_anim == null or actor == null:
		return
	var sliding := actor.is_sliding() and actor.vehicle == null
	if sliding and _slide_phase in [SLIDE_NONE, SLIDE_OUT, SLIDE_SETTLE]:
		_slide_phase = SLIDE_IN if not _slide_clips[0].is_empty() else SLIDE_HOLD
		_slide_time = 0.0
	elif not sliding and _slide_phase in [SLIDE_IN, SLIDE_HOLD]:
		# Off the ground the body has left the slide: no getting up.
		_slide_phase = SLIDE_NONE
		if actor.airborne_time <= 0.0:
			var runs_on := actor.cmd != null and actor.cmd.move.length() > 0.3 and not actor.crouched
			_slide_phase = SLIDE_OUT if runs_on and not _slide_clips[2].is_empty() else SLIDE_SETTLE
		_slide_time = 0.0
	match _slide_phase:
		SLIDE_IN:
			_slide_time += delta * slide_in_rate
			var length: float = (_slide_clips[0][0] as Animation).length
			if _slide_time >= length:
				_slide_phase = SLIDE_HOLD
				_slide_time = fposmod(_slide_time - length, maxf(_slide_anim.length, 0.001))
		SLIDE_HOLD:
			_slide_time = fposmod(_slide_time + delta, maxf(_slide_anim.length, 0.001))
		SLIDE_OUT:
			_slide_time += delta * slide_out_rate
			if _slide_time >= (_slide_clips[2][0] as Animation).length or actor.airborne_time > 0.0:
				_slide_phase = SLIDE_NONE
				_slide_time = 0.0
		SLIDE_SETTLE:
			_slide_time += delta
			if _slide_time >= slide_settle or actor.airborne_time > 0.0:
				_slide_phase = SLIDE_NONE
				_slide_time = 0.0


## How much of the slide's clips are laid over the body now: blended in
## from the run at the start of the drop, whole while held, faded into
## what comes next at the end of the rise. With only the held clip, the
## crouch into the slide (`Actor.slide_low`).
func slide_weight() -> float:
	if actor == null or _slide_anim == null:
		return 0.0
	if _slide_clips[0].is_empty() and _slide_clips[2].is_empty():
		return smoothstep(0.0, 1.0, actor.slide_low)
	match _slide_phase:
		SLIDE_IN:
			return smoothstep(0.0, slide_in_blend * slide_in_rate, _slide_time)
		SLIDE_HOLD:
			return 1.0
		SLIDE_OUT:
			var length: float = (_slide_clips[2][0] as Animation).length
			return 1.0 - smoothstep(length * (1.0 - slide_out_fade), length, _slide_time)
		SLIDE_SETTLE:
			return 1.0 - smoothstep(slide_settle_from, slide_settle, _slide_time)
	return 0.0


## Lays the slide's clips over the hips, legs and spine,
## before the legs turn to travel, so the slide goes the way the body moves.
func _slide_clip() -> void:
	var weight := slide_weight() * (1.0 - skid_weight)
	if weight <= 0.001:
		return
	var clip: Array = _slide_clips[1]
	if _slide_phase == SLIDE_IN:
		clip = _slide_clips[0]
	elif _slide_phase in [SLIDE_OUT, SLIDE_SETTLE] and not _slide_clips[2].is_empty():
		clip = _slide_clips[2]
	var anim: Animation = clip[0]
	var time := minf(_slide_time, slide_settle_to if _slide_phase == SLIDE_SETTLE else anim.length)
	if _slide_phase != SLIDE_SETTLE or not crouch_legs:
		_lay_move(_lay_legs.bind(anim, clip[1], time, 1.0), clip[1], weight, 1.0 if _slide_phase == SLIDE_SETTLE else 0.0)
		return
	# Into a crouch, whose own legs come in over these (`_advance_crouch`):
	# the hips and legs stay the slide's until then, or the stand showed
	# through between the two and the body bobbed up and down again. Only the
	# trunk eases off.
	var trunk := _trunk_turns()
	_lay_legs(anim, clip[1], time, 1.0)
	for i in _spine.size():
		var now := skeleton.get_bone_global_pose(_spine[i])
		now.basis = Basis(now.basis.get_rotation_quaternion().slerp(trunk[i], 1.0 - weight)).scaled_local(now.basis.get_scale())
		skeleton.set_bone_global_pose(_spine[i], now)


## What the settle needs from a run clip, in skeleton space along `up`:
## the hips' average height, the lowest either ankle gets, the ankles'
## average height and the chest's average lie. {} without the bones.
func _settle_facts(anim: Animation, up: Vector3) -> Dictionary:
	var hips := skeleton.find_bone(_hip_name)
	if anim == null or anim.length <= 0.0 or hips < 0 or _spine.is_empty() or _feet.size() != 2:
		return {}
	var chest: int = _spine[_spine.size() - 1]
	var key := _clip_key("settle", anim, [hips, chest, _feet, up.snapped(Vector3.ONE * 0.001)])
	var known: Variant = _clip_facts.get(key)
	if known != null:
		return known
	var tracks := _tracks_by_bone(anim)
	var steps := 32
	var hip_sum := 0.0
	var foot_sum := 0.0
	var ground := INF
	var turn := Vector4.ZERO
	var first := Quaternion.IDENTITY
	for i in steps:
		var time := anim.length * i / steps
		hip_sum += _bone_global(hips, anim, tracks, time).origin.dot(up)
		for side in _feet.size():
			var at := _bone_global(_feet[side], anim, tracks, time)
			var h := at.origin.dot(up)
			if _toes[side] >= 0:
				h = minf(h, (at * skeleton.get_bone_rest(_toes[side])).origin.dot(up))
			foot_sum += h
			ground = minf(ground, h)
		var q := _bone_global(chest, anim, tracks, time).basis.get_rotation_quaternion()
		if i == 0:
			first = q
		elif q.dot(first) < 0.0:
			q = -q
		turn += Vector4(q.x, q.y, q.z, q.w)
	turn = turn.normalized()
	var out := {"hips": hip_sum / steps, "feet": foot_sum / (steps * 2), "ground": ground,
			"chest": Quaternion(turn.x, turn.y, turn.z, turn.w)}
	_clip_facts[key] = out
	return out


## The skeleton's up and the facts for the clip playing, or {} when the
## settle has nothing to do.
func _settle_now() -> Dictionary:
	if settle_weight <= 0.0 or not _settle_clips.has(current_anim) or _lead.size() != 3 or _trail.size() != 3 \
			or _toes.size() != 2:
		return {}
	var anim: Animation = _settle_clips[current_anim]
	if anim == null:
		return {}
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var facts := _settle_facts(anim, up)
	if facts.is_empty():
		return {}
	return {"up": up, "facts": facts}


## How much of its bounce, flight or turn the clip playing keeps: `run` for
## a run, `sprint` for the sprint, and all of it for a clip keyed grounded
## already (the Blender run and sprint, which `Look.use_gait` marks
## "grounded"): the settle was made for the library's hopping clips.
func _settle_keep(run: float, sprint: float) -> float:
	var anim: Animation = _settle_clips.get(current_anim)
	if anim != null and anim.has_meta("grounded"):
		return 1.0
	return sprint if _sprint_clip() else run


## How much of the run's chest turn the body keeps now (`run_chest_held`).
func _run_chest_wanted() -> float:
	if actor == null:
		return 1.0
	var held := actor.get_active_weapon()
	var full := 1.0 if held != null and held != actor.fists else ActionPose.of(actor).watch
	return lerpf(1.0, run_chest_held, full)


## How far the body wants to lean into the run now (`jog_lean`).
func _run_lean_wanted() -> float:
	if actor == null or actor.is_dead or actor.vehicle != null or actor.airborne_time > 0.0:
		return 0.0
	var flat := Vector2(velocity.x, velocity.z)
	var speed := flat.length()
	if speed < lean_from:
		return 0.0
	var ahead := clampf(-velocity.z / speed, 0.0, 1.0)
	var jog := actor.walk_speed if "walk_speed" in actor else 6.0
	var sprint := actor.sprint_speed if "sprint_speed" in actor else 9.5
	var lean := jog_lean * smoothstep(lean_from, jog, speed) \
			+ (run_sprint_lean - jog_lean) * smoothstep(jog, sprint, speed)
	var aimed := ActionPose.of(actor).ads
	lean *= 1.0 - (1.0 - run_lean_aimed) * aimed
	return lean * ahead * (1.0 - smoothstep(0.0, 1.0, actor.crouch)) * (1.0 - slide_weight())


## How far the body wants to lean into a cut (`cut_lean_gain`), radians,
## positive to the right: from how the travel turned since last frame, in
## the world (a runner turning with the cut sees no change in its own
## frame), across the body.
func _cut_lean_wanted(delta: float) -> float:
	if delta <= 0.0 or actor == null or actor.is_dead or actor.vehicle != null or actor.airborne_time > 0.0:
		return 0.0
	var jog := actor.walk_speed if "walk_speed" in actor else 6.0
	var sprint := actor.sprint_speed if "sprint_speed" in actor else 9.5
	var speed := Vector2(velocity.x, velocity.z).length()
	var share := smoothstep(jog, sprint, speed) * (1.0 - smoothstep(0.0, 1.0, actor.crouch)) * (1.0 - slide_weight())
	if share <= 0.0:
		return 0.0
	var now := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
	var right := actor.global_basis.x
	right.y = 0.0
	var side := (now - _cut_velocity).dot(right.normalized()) / delta if right.length() > 0.001 else 0.0
	return clampf(side * cut_lean_gain, -cut_lean_most, cut_lean_most) * share


## Follows the changes of pace and heading the body has still to show
## (`_change`), from the velocity alone, so every machine agrees.
func _advance_change(delta: float) -> void:
	var now := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
	_change_settled = now + (_change_settled - now) * exp(-change_settle * delta)
	_change = _change.lerp(_change_now(), 1.0 - exp(-change_rate * delta))
	var free := not actor.is_dead and actor.vehicle == null and actor.airborne_time <= 0.0 and actor.slide_low <= 0.001 \
			and actor.knocked_left <= 0.0 and actor.dodge_left <= 0.0 and actor.vault_left <= 0.0 \
			and not (actor.flight.enabled and actor.flight.is_skating) and not _attacking()
	var smooth := actor.global_basis.orthonormalized() * Vector3(velocity.x, 0.0, velocity.z)
	if now.length() < move_threshold or smooth.length() > now.length() * 0.9 and smooth.dot(now) > 0.0:
		_turned_back = false
	elif smooth.dot(now) < 0.0:
		_turned_back = true
	# Only a body that has stopped sets the foot down: one turning back passes
	# through a standstill in a tick or two.
	_change_still = minf(_change_still + delta * 5.0, 1.0) if now.length() < 0.3 else 0.0
	_change_on = move_toward(_change_on, 1.0 if free else 0.0, 10.0 * delta)


## Leans the body into a change of pace or heading (`change_drive`) or back
## against one (`change_brake`), and braces a foot ahead pulling up.
func _change_pose() -> void:
	var size := _change.length()
	if size < 0.3 or _change_on <= 0.001 or actor == null or _spine.is_empty() or _lead.size() != 3 or _trail.size() != 3:
		_change_foot = -1
		return
	var push := _change / size
	# What it takes off the way the body was going, and what it adds to the
	# way it goes now: a turn is some of both.
	var off := maxf(-push.dot(_change_settled), 0.0)
	var on := maxf(push.dot(actor.velocity), 0.0)
	var share := off / maxf(off + on, 0.001)
	var w := minf(size / change_full, change_most)
	# From nothing without a corner: a steady stride's small changes show none.
	w = w * smoothstep(0.05, 0.5, w) * _change_on * (1.0 - legs_owned) * (1.0 - clip_legs) * (1.0 - skid_weight) \
			* (1.0 - 0.7 * smoothstep(0.0, 1.0, actor.crouch)) * lerpf(1.0, change_aimed, ActionPose.of(actor).ads)
	if w <= 0.001:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	var way := (to_skeleton * push).normalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var across := way.cross(up).normalized()
	var meter := 1.0 / skeleton.global_basis.get_scale().y
	var going := clampf(Vector2(actor.velocity.x, actor.velocity.z).length() / 2.0, 0.0, 1.0)
	var braced := w * share * lerpf(1.0, change_foot_turn, going)
	if braced > 0.001:
		var feet := [skeleton.get_bone_global_pose(_lead[2]), skeleton.get_bone_global_pose(_trail[2])]
		if _change_foot < 0:
			if _plants[0].down != _plants[1].down:
				_change_foot = 1 if _plants[0].down else 0
			else:
				_change_foot = 0 if feet[0].origin.dot(way) < feet[1].origin.dot(way) else 1
		for i in 2:
			var foot: Transform3D = feet[i]
			if i == _change_foot:
				# Down to the ground and flat: the run fading out under the
				# stand would leave it hanging in the air.
				var stood := skeleton.get_bone_global_rest(_lead[2] if i == 0 else _trail[2])
				var set_down := smoothstep(0.0, 0.5, w * share) * smoothstep(0.0, 1.0, _change_still)
				foot.origin += up * (stood.origin - foot.origin).dot(up) * set_down
				foot.basis = Basis(foot.basis.get_rotation_quaternion().slerp(stood.basis.get_rotation_quaternion(), set_down)) \
						* Basis.from_scale(foot.basis.get_scale())
			foot.origin -= way * (change_foot_ahead if i == _change_foot else -change_foot_back) * meter * braced
			skeleton.set_bone_global_pose(_lead[2] if i == 0 else _trail[2], foot)
	else:
		_change_foot = -1
	_sink(lerpf(change_drive[2], change_brake[2], share), lerpf(change_drive[0], change_brake[0], share), w, 0.0, across)
	_turn_spine(Quaternion(across, -lerpf(change_drive[1], change_brake[1], share) * w))


## Where in clip `to` a stride at `phase` of clip `from` goes on, so the foot
## on the ground stays the one on the ground, and where it is under the
## body: measured from the middle of the left foot's step, and run the other
## way where the two clips go opposite ways (a foot left behind by a run
## ahead is where a run back sets it down).
func matched_phase(from: String, to: String, phase: float) -> float:
	if not gaits.has(from) or not gaits.has(to):
		return phase
	var past := phase - float(FOOT_DOWN.get(from, 0.25)) * 0.5
	if (gaits[from] as Vector3).normalized().dot((gaits[to] as Vector3).normalized()) < -0.3:
		past = -past
	return fposmod(past + float(FOOT_DOWN.get(to, 0.25)) * 0.5, 1.0)


## Where in clip `to` a body sets off from a stand: one foot under it and
## pushing back, the other swinging through. The foot further back along the
## way it goes pushes. Out of a slide the rise (`SLIDE_OUT`) already carries
## the body over its left foot: the stride (`length` s long) is set off so
## that it gets to that foot's push as the rise fades into it.
## Out of a leap the foot that led is the one that lands, and the leap's last
## pose is the stride's at that moment.
func first_step(to: String, length := 0.0) -> float:
	if air_legs_weight > 0.3 and air_leap > 0.5:
		return 0.5 if air_lead == 1 else 0.0
	if _slide_phase == SLIDE_OUT and length > 0.0:
		var left: float = (_slide_clips[2][0] as Animation).length * (1.0 - slide_out_fade * 0.5) / slide_out_rate - _slide_time / slide_out_rate
		return fposmod(float(FOOT_DOWN.get(to, 0.25)) + slide_into_stride - left * slide_into_pace / length, 1.0)
	var middle := float(FOOT_DOWN.get(to, 0.25)) * 0.5
	if _lead.size() != 3 or _trail.size() != 3 or actor == null or _plants[0].was == Vector3.INF or _plants[1].was == Vector3.INF:
		return middle
	var ahead := (_plants[0].was + _plants[0].off - _plants[1].was - _plants[1].off).dot(actor.velocity.normalized())
	return middle if ahead < 0.03 else middle + 0.5


## Distributes a skeleton-space rotation across the spine chain
## (`Abdomen`, `Torso`, `Chest`) so bends do not hinge on one bone.
func _turn_spine(turn: Quaternion, weights := [0.45, 0.35, 0.20]) -> void:
	if _spine.is_empty():
		return
	if turn.w < 0.0:
		turn = -turn
	if turn.get_angle() < 0.0001:
		return
	var shares: Array = weights if _spine.size() >= 3 else ([0.45, 0.55] if _spine.size() == 2 else [1.0])
	for i in mini(_spine.size(), shares.size()):
		var bone: int = _spine[i]
		var part := Quaternion.IDENTITY.slerp(turn, float(shares[i]))
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(part) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)


## Leans the body into the run (`jog_lean`) and into a cut (`_cut_lean`).
func _run_lean_pose() -> void:
	if _spine.is_empty() or actor == null:
		return
	if absf(_cut_lean) > 0.001:
		var ahead := (skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized() * Vector3.FORWARD).normalized()
		_turn_spine(Quaternion(ahead, _cut_lean))
	# (A melee clip that has the legs has its own lean, `MeleeClips`.)
	var run_lean := _run_lean * (1.0 - clip_legs)
	if run_lean <= 0.001:
		return
	# From the lower back, so the legs keep the run's bend (tipped over the
	# feet from the ground, they reached out straight for them,
	# `tests/run_feel_tests.gd`).
	# `run_lean_body` of it is the whole body's over the feet, the hips
	# dropped `run_lean_drop` m a radian so the knees keep their bend.
	var body := run_lean * run_lean_body
	# (Not legs a melee clip has: `_sink` points the knees ahead whatever it
	# drops, and a lunge's front knee swung 25 degrees in a frame as the lean
	# came on.)
	if clip_legs <= 0.0:
		_sink(body * run_lean_drop, body, 1.0)
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	_turn_spine(Quaternion(right, -(run_lean - body)))
	# The chest itself turns `run_lean_chest_back` of it back up, so the
	# shoulders come forward with the lean while the armpits keep their lie
	# to the arms (tipped whole, the upper arms' plates sank into the
	# chest's sides, `--hold-clip-only`).
	if _spine.size() > 1 and run_lean_chest_back > 0.0:
		var chest: int = _spine[_spine.size() - 1]
		var top := skeleton.get_bone_global_pose(chest)
		top.basis = Basis(right, (run_lean - body) * run_lean_chest_back) * top.basis
		skeleton.set_bone_global_pose(chest, top)


## Turns the trunk back toward the run clip's average lie (`settle_trunk`).
func _settle_trunk() -> void:
	var now := _settle_now()
	if now.is_empty():
		return
	var keep := _settle_keep(settle_trunk, settle_trunk_sprint)
	if current_anim == _run_name and keep >= 1.0:
		keep = _run_chest
	var chest: int = _spine[_spine.size() - 1]
	var lie := skeleton.get_bone_global_pose(chest).basis.get_rotation_quaternion()
	var mean: Quaternion = now["facts"]["chest"]
	var fix := mean * lie.inverse()
	if fix.w < 0.0:
		fix = -fix
	# A blade or fists in hand own the trunk (the fighting stance, the
	# hand-keyed guards and cuts, `MeleeClips`): turned toward the run's
	# average it fought them and the guard jumped each stride.
	# Aimed down the sights over a strafe, the gun's chest is squared to
	# the gun run's (`_square_chest`): turned back toward the strafe's
	# average it lost 20 degrees of the aiming stance's blade and the
	# chest came round into the gun hand (`tests/hold_steady_tests.gd`).
	var aimed := overlay_weight * (ActionPose.of(actor).ads if actor != null else 0.0)
	fix = Quaternion.IDENTITY.slerp(fix.normalized(), (1.0 - keep) * settle_weight * (1.0 - fight) * (1.0 - aimed))
	_turn_spine(fix)


## Takes the hop out of the run (`settle_bounce`, `settle_flight`): the
## hips nearer their average height, the lower foot nearer the ground while
## both are up, the legs reaching for the feet.
func _settle_run() -> void:
	var now := _settle_now()
	if now.is_empty():
		return
	var hips := skeleton.find_bone(_hip_name)
	var up: Vector3 = now["up"]
	var facts: Dictionary = now["facts"]
	var w := settle_weight
	var meter := 1.0 / skeleton.global_basis.get_scale().y
	# The stride's stretch lifts the feet about their average height, so
	# the ground it reaches moves with it.
	var lift_scale := 1.0 + (stride - 1.0) * stride_lift if stride > 1.001 else 1.0
	var ground: float = facts["feet"] + (float(facts["ground"]) - float(facts["feet"])) * lift_scale
	var feet: Array[Transform3D] = [skeleton.get_bone_global_pose(_lead[2]), skeleton.get_bone_global_pose(_trail[2])]
	var low := INF
	for i in 2:
		low = minf(low, feet[i].origin.dot(up))
		if _toes[i] >= 0:
			low = minf(low, skeleton.get_bone_global_pose(_toes[i]).origin.dot(up))
	var off := maxf(0.0, low - ground - settle_heel * meter)
	var drop := off * (1.0 - _settle_keep(settle_flight, settle_flight_sprint)) * w
	var pose := skeleton.get_bone_global_pose(hips)
	var height := pose.origin.dot(up)
	var keep := _settle_keep(settle_bounce, settle_bounce_sprint)
	pose.origin -= up * ((height - float(facts["hips"])) * (1.0 - keep) * w + drop * settle_hips_follow)
	skeleton.set_bone_global_pose(hips, pose)
	var legs := [_lead, _trail]
	for i in 2:
		var leg: Array[int] = legs[i]
		var hip_at := skeleton.get_bone_global_pose(leg[0]).origin
		var want := feet[i].origin - up * drop
		# Past `settle_knee_from` of its length a leg reaches out ever more
		# slowly toward `settle_reach`: the knee keeps a bend and eases into
		# it, never snapping straight (the clips lock it at the push-off).
		var length := _leg_length(leg)
		var out := want.distance_to(hip_at) / length
		var soft := lerpf(out, _soft_reach(out), w)
		if soft < out:
			want = hip_at + (want - hip_at) * (soft / out)
		feet[i].origin = want
		_reach(leg, want)
		skeleton.set_bone_global_pose(leg[2], feet[i])


## A leg's reach (a share of its length) eased in past `settle_knee_from`
## so it comes up to `settle_reach` and never past.
func _soft_reach(out: float) -> float:
	var room := settle_reach - settle_knee_from
	if out <= settle_knee_from or room <= 0.0:
		return out
	return settle_knee_from + room * (1.0 - exp(-(out - settle_knee_from) / room))


## A leg's length from hip to ankle, straight ([thigh, shin, foot]).
func _leg_length(leg: Array[int]) -> float:
	var scale := skeleton.get_bone_global_pose(leg[0]).basis.get_scale().y
	return (skeleton.get_bone_rest(leg[1]).origin.length() + (_foot_on_shin[leg[2]] as Transform3D).origin.length()) * scale


## Where a bone is in skeleton space at a time in a clip (its whole
## transform), from the clip's tracks and the rest pose.
func _bone_global(bone: int, anim: Animation, tracks: Dictionary, time: float) -> Transform3D:
	var at := Transform3D.IDENTITY
	var up := bone
	while up >= 0:
		var rest := skeleton.get_bone_rest(up)
		var own: Dictionary = tracks.get(up, {})
		var position: Vector3 = anim.position_track_interpolate(own[Animation.TYPE_POSITION_3D], time) \
				if own.has(Animation.TYPE_POSITION_3D) else rest.origin
		var rotation: Quaternion = anim.rotation_track_interpolate(own[Animation.TYPE_ROTATION_3D], time) \
				if own.has(Animation.TYPE_ROTATION_3D) else rest.basis.get_rotation_quaternion()
		var size: Vector3 = anim.scale_track_interpolate(own[Animation.TYPE_SCALE_3D], time) \
				if own.has(Animation.TYPE_SCALE_3D) else rest.basis.get_scale()
		at = Transform3D(Basis(rotation) * Basis.from_scale(size), position) * at
		up = skeleton.get_bone_parent(up)
	return at


## Lengthens the stride: each leg bone swings further from its average pose
## in the clip, and each foot travels further from its average spot, so a
## planted foot slides back `stride` times as fast. The body leans in.
func _stretch_stride() -> void:
	if stride < 0.999 and _strafing > 0.0:
		_shorten_stride()
		return
	if stride <= 1.001 or not _means.has(current_anim):
		return
	var means: Dictionary = _means[current_anim]
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	for bone in _feet:
		if not means.has(bone):
			continue
		var parent := skeleton.get_bone_parent(bone)
		var local_up := up if parent < 0 else (skeleton.get_bone_global_pose(parent).basis.inverse() * up).normalized()
		var mean: Vector3 = means[bone]
		var off := skeleton.get_bone_pose_position(bone) - mean
		var lift := local_up * local_up.dot(off)
		skeleton.set_bone_pose_position(bone, mean + (off - lift) * stride + lift * (1.0 + (stride - 1.0) * stride_lift))
	# The legs reach for where the feet have gone.
	for leg in [_lead, _trail]:
		if leg.size() == 3:
			_reach(leg, skeleton.get_bone_global_pose(leg[2]).origin)
	if not _spine.is_empty() and _stride_lean_w > 0.001:
		var lean := sprint_lean * clampf((stride - 1.0) / maxf(max_stride - 1.0, 0.01), 0.0, 1.0) * _stride_lean_w
		var right := (to_skeleton * Basis(Vector3.UP, twist) * Vector3.RIGHT).normalized()
		var pose := skeleton.get_bone_global_pose(_spine[0])
		pose.basis = Basis(right, -lean) * pose.basis
		skeleton.set_bone_global_pose(_spine[0], pose)


## A slow strafe's shorter steps (`stride` under 1): each foot nearer the
## middle of the body along the travel, and not lifted as high.
func _shorten_stride() -> void:
	if _lead.size() != 3 or _trail.size() != 3:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var along := (to_skeleton * Vector3.RIGHT).normalized()
	var hips := (skeleton.get_bone_global_pose(_lead[0]).origin + skeleton.get_bone_global_pose(_trail[0]).origin) * 0.5
	var less := (1.0 - stride) * _strafing
	for leg: Array[int] in [_lead, _trail]:
		var foot := skeleton.get_bone_global_pose(leg[2])
		var lift := maxf((foot.origin - skeleton.get_bone_global_rest(leg[2]).origin).dot(up), 0.0)
		foot.origin -= along * along.dot(foot.origin - hips) * less + up * lift * less
		_reach(leg, foot.origin)
		skeleton.set_bone_global_pose(leg[2], foot)


## Bends the model into a slide as the actor crouches: the hips drop and lean
## back, the lead leg reaches forward along the slide, the trailing leg folds
## under, and each foot is put back on the end of its shin.
func _slide_pose() -> void:
	var weight := slide_shown() if actor else 0.0
	if weight <= 0.001 or _slide_anim != null:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var along := to_skeleton * Basis(Vector3.UP, twist)
	var up := (along * Vector3.UP).normalized()
	var right := (along * Vector3.RIGHT).normalized()
	var meter := 1.0 / skeleton.global_basis.get_scale().y
	var pivot := skeleton.global_transform.affine_inverse() * actor.global_position
	var drop := Transform3D(Basis.IDENTITY, pivot - up * slide_drop * meter * weight) \
			* Transform3D(Basis(right, slide_lean * weight), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)
	for bone in _roots:
		skeleton.set_bone_global_pose(bone, drop * skeleton.get_bone_global_pose(bone))
	for pair in [[_lead, slide_lead_thigh, slide_lead_shin], [_trail, slide_trail_thigh, slide_trail_shin]]:
		var leg: Array[int] = pair[0]
		if leg.size() != 3:
			continue
		_point_bone(leg[0], (along * pair[1]).normalized(), weight, skeleton.get_bone_rest(leg[1]).origin.normalized())
		_point_bone(leg[1], (along * pair[2]).normalized(), weight, (_foot_on_shin[leg[2]].origin as Vector3).normalized())
		var foot := skeleton.get_bone_global_pose(leg[2])
		var on_shin: Transform3D = skeleton.get_bone_global_pose(leg[1]) * _foot_on_shin[leg[2]]
		skeleton.set_bone_global_pose(leg[2], foot.interpolate_with(on_shin, weight))


## How far the slide shows: the actor's, less what a skid stands in for.
func slide_shown() -> float:
	return actor.slide_low * (1.0 - skid_weight) if actor != null else 0.0


## Braces the legs in a skid (`skid`): the hips sink, the lead leg reaches
## out ahead nearly straight, the trailing leg folds under, and each foot is
## put back on the end of its shin, so the feet plant instead of running.
func _skid_pose() -> void:
	var weight := smoothstep(0.0, 1.0, skid_weight)
	if weight <= 0.001 or actor == null:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var along := to_skeleton * Basis(Vector3.UP, twist)
	var up := (to_skeleton * Vector3.UP).normalized()
	var meter := 1.0 / skeleton.global_basis.get_scale().y
	var sink := Transform3D(Basis.IDENTITY, -up * skid_drop * meter * weight)
	for bone in _roots:
		skeleton.set_bone_global_pose(bone, sink * skeleton.get_bone_global_pose(bone))
	for pair in [[_lead, skid_lead_thigh, skid_lead_shin], [_trail, skid_trail_thigh, skid_trail_shin]]:
		var leg: Array[int] = pair[0]
		if leg.size() != 3:
			continue
		_point_bone(leg[0], (along * pair[1]).normalized(), weight, skeleton.get_bone_rest(leg[1]).origin.normalized())
		_point_bone(leg[1], (along * pair[2]).normalized(), weight, (_foot_on_shin[leg[2]].origin as Vector3).normalized())
		var foot := skeleton.get_bone_global_pose(leg[2])
		var on_shin: Transform3D = skeleton.get_bone_global_pose(leg[1]) * _foot_on_shin[leg[2]]
		skeleton.set_bone_global_pose(leg[2], foot.interpolate_with(on_shin, weight))
	if not _spine.is_empty():
		var right := (along * Vector3.RIGHT).normalized()
		var pose := skeleton.get_bone_global_pose(_spine[0])
		pose.basis = Basis(right, skid_spine_lean * weight) * pose.basis
		skeleton.set_bone_global_pose(_spine[0], pose)


## Cold: the chest hunches in and trembles, a fast uneven shake, and the neck
## takes the tremor back so the head stays steady.
func _shiver_pose() -> void:
	if shiver <= 0.001 or _spine.is_empty():
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var right := (to_skeleton * Basis(Vector3.UP, twist) * Vector3.RIGHT).normalized()
	var forward := (to_skeleton * Basis(Vector3.UP, twist) * Vector3.FORWARD).normalized()
	var t := _shiver_time * shiver_rate
	var shake := shiver_shake * shiver * (sin(t) * 0.6 + sin(t * 1.73 + 1.1) * 0.4)
	var sway := shiver_shake * shiver * 0.5 * sin(t * 1.31 + 2.0)
	var chest := _spine[_spine.size() - 1]
	var pose := skeleton.get_bone_global_pose(chest)
	var turn := Basis(right, -shiver_hunch * shiver + shake) * Basis(forward, sway)
	pose.basis = turn * pose.basis
	skeleton.set_bone_global_pose(chest, pose)
	if _neck >= 0 and _is_under(_neck, chest):
		var neck := skeleton.get_bone_global_pose(_neck)
		neck.basis = Basis(forward, -sway) * Basis(right, -shake) * neck.basis
		skeleton.set_bone_global_pose(_neck, neck)


## How far into a storm's wind the body stands, and which way it blows.
func _update_wind(delta: float) -> void:
	_wind_time += delta
	if _raid == null or not is_instance_valid(_raid):
		_raid = Raid.of(actor)
	var into := 0.0
	if _raid != null and _raid.weather != null and _raid.weather.kind != "" and not actor.is_dead \
			and actor.vehicle == null and actor.airborne_time <= 0.0:
		var weather := _raid.weather
		into = weather.strength_at(actor.global_position)
		if into > 0.0:
			var wind := Vector3(weather.velocity.x, 0.0, weather.velocity.z)
			if wind.length_squared() > 0.0001:
				_wind_dir = wind.normalized()
			_wind_gust = WeatherView.gust_now(weather, actor.global_position, _wind_time)
	windward = move_toward(windward, into, wind_ease * delta)
	if windward <= 0.0:
		_wind_gust = 0.0


func _wind_pose() -> void:
	if windward <= 0.001 or _spine.is_empty():
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	var upwind := (to_skeleton * -_wind_dir).normalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var axis := up.cross(upwind)
	if axis.length_squared() < 0.0001:
		return
	axis = axis.normalized()
	var buffet := wind_buffet * windward * _wind_gust * sin(_wind_time * 7.0) \
			+ wind_buffet * 0.5 * windward * sin(_wind_time * 2.1 + 0.6)
	var lean := wind_lean * windward * (0.75 + 0.25 * _wind_gust)
	# Bent from the bottom of the spine, more at each bone up, so the whole
	# upper body leans in rather than the chest alone.
	var chest := _spine[_spine.size() - 1]
	var shares := 0.0
	for i in _spine.size():
		shares += float(i + 1)
	for i in _spine.size():
		var bone: int = _spine[i]
		var pose := skeleton.get_bone_global_pose(bone)
		var share := float(i + 1) / shares
		pose.basis = Basis(axis, (lean + buffet) * share) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)
	if _neck >= 0 and _is_under(_neck, chest):
		# The head ducks into the wind a little, but keeps its line: the
		# neck takes back the buffet and some of the lean.
		var neck := skeleton.get_bone_global_pose(_neck)
		neck.basis = Basis(axis, -buffet - lean * 0.45) * neck.basis
		skeleton.set_bone_global_pose(_neck, neck)


## Follows the aim (in the actor's frame) for the head, and eases the look in
## or out: out while dead or reading the phone (which bends the neck itself).
func _update_look(delta: float) -> void:
	var wanted := 0.0 if actor.is_dead else 1.0 - phone_raised()
	# Head over heels the neck goes with the body, chin in: held on the aim
	# it whipped round as the body passed upside down.
	tumble = move_toward(tumble, 1.0 if _tumbling() else 0.0, delta / maxf(tumble_ease, 0.001))
	legs_owned = move_toward(legs_owned, 1.0 if kicking or _tumbling() else 0.0, delta / maxf(tumble_ease, 0.001))
	look_weight = minf(move_toward(look_weight, wanted, look_rate * delta), 1.0 - tumble)
	var aim := actor.global_basis.orthonormalized().inverse() * actor.get_aim_dir()
	if aim.length_squared() < 0.0001:
		return
	aim = aim.normalized()
	var follow := 1.0 - exp(-look_follow * delta)
	# Blended and normalized (not `slerp`, which errors on nearly parallel
	# directions): the steps are small.
	var blended := _look_dir.lerp(aim, follow)
	_look_dir = blended.normalized() if blended.length_squared() > 0.01 else aim


## True through the part of a ground roll that is over the ground.
func _tumbling() -> bool:
	return actor.dodge_left > actor.dodge_time * tumble_out and actor.dodge_shown in ["roll", "backstep"]


## The way `bone` faces now, in the skeleton's space, from the way it faces
## at rest in its own space (`ahead`).
func _facing(bone: int, ahead: Vector3) -> Vector3:
	return (skeleton.get_bone_global_pose(bone).basis.orthonormalized() * ahead).normalized()


## Turns the neck and head so the face looks along the aim, kept within
## `look_reach`, `look_up` and `look_down` of the chest. Works from wherever the body has been put
## (a crouch, a lean, a seat, flying), so the eyes end up on the aim.
func _look_pose() -> void:
	if look_weight <= 0.0 or _head < 0 or _neck < 0 or _spine.is_empty() or actor == null:
		return
	var chest := _spine[_spine.size() - 1]
	if _model_ahead == Vector3.ZERO:
		# The skin stands the model facing the actor's forward; the head and
		# chest face that way at rest.
		var skin := get_parent() as Node3D
		if skin == null:
			return
		var skeleton_in_skin := skin.global_basis.orthonormalized().inverse() * skeleton.global_basis.orthonormalized()
		_model_ahead = (skeleton_in_skin.inverse() * (skin.basis.orthonormalized().inverse() * Vector3.FORWARD)).normalized()
		_head_ahead = (skeleton.get_bone_global_rest(_head).basis.orthonormalized().inverse() * _model_ahead).normalized()
		_chest_ahead = (skeleton.get_bone_global_rest(chest).basis.orthonormalized().inverse() * _model_ahead).normalized()
		var model_up := (skeleton_in_skin.inverse() * (skin.basis.orthonormalized().inverse() * Vector3.UP)).normalized()
		_chest_up = (skeleton.get_bone_global_rest(chest).basis.orthonormalized().inverse() * model_up).normalized()
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var want := (to_skeleton * _look_dir).normalized()
	# The aim as a turn and a tip in the chest's own frame, each held to
	# what a neck can do.
	var chest_ahead := _facing(chest, _chest_ahead)
	var chest_up := _facing(chest, _chest_up)
	chest_up = (chest_up - chest_ahead * chest_up.dot(chest_ahead)).normalized()
	var chest_side := chest_ahead.cross(chest_up)
	var yaw := atan2(want.dot(chest_side), want.dot(chest_ahead))
	var tip := asin(clampf(want.dot(chest_up), -1.0, 1.0))
	var held_yaw := clampf(yaw, -look_reach, look_reach)
	var held_tip := clampf(tip, -look_down, look_up)
	if held_yaw != yaw or held_tip != tip:
		want = (chest_ahead * cos(held_yaw) + chest_side * sin(held_yaw)) * cos(held_tip) + chest_up * sin(held_tip)
	var w := smoothstep(0.0, 1.0, look_weight)
	var now := _facing(_head, _head_ahead)
	if now.dot(want) > 0.99999:
		return
	var neck := skeleton.get_bone_global_pose(_neck)
	var turn := Quaternion.IDENTITY.slerp(Quaternion(now, want), w * look_neck)
	neck.basis = Basis(turn) * neck.basis
	skeleton.set_bone_global_pose(_neck, neck)
	now = _facing(_head, _head_ahead)
	var head := skeleton.get_bone_global_pose(_head)
	head.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(now, want), w)) * head.basis
	skeleton.set_bone_global_pose(_head, head)


## The hook that lays the heal and the reach over the arms: last of all, so
## the hands go where the clips put them whatever held them before.
func add_gesture_hook(anims: Dictionary, player: AnimationPlayer) -> void:
	if skeleton == null or player == null:
		return
	for i in 2:
		if _arms[i].is_empty():
			continue
		var shoulder := skeleton.get_bone_parent(_arms[i][0])
		if shoulder < 0:
			continue
		for bone in skeleton.get_bone_count():
			if bone == shoulder or _is_under(bone, shoulder):
				_arm_bones[i].append(bone)
	if anims.has("heal") and player.has_animation(anims["heal"]):
		_heal_anim = player.get_animation(anims["heal"])
	for kind: int in REACH_CLIPS:
		var key: String = REACH_CLIPS[kind]
		if anims.has(key) and player.has_animation(anims[key]):
			var anim := player.get_animation(anims[key])
			_reach_anims[kind] = [anim, _tracks_by_bone(anim)]
	if _heal_anim != null or not _reach_anims.is_empty():
		var hands := WeaponArm.Hook.new()
		hands.name = "HealAndReach"
		hands.run = _gesture_pose
		skeleton.add_child(hands)
	var follow := WeaponArm.Hook.new()
	follow.name = "ArmsFollow"
	follow.run = _arms_follow
	skeleton.add_child(follow)


## Keeps the arms from jumping when something takes them over whole (a roll's
## clip off a gun's hold, a bandage taken out or put away): for
## `arms_follow_for` seconds round it no arm bone turns faster than
## `arms_follow_rate` in its joint. A weapon in the hand goes with it
## (`rehold`). Any other time the arms are only noted as they are.
func _arms_follow() -> void:
	var easing := _follow_left > 0.0 and _arm_was.size() == 6
	var most := arms_follow_rate * _follow_dt
	var moved := false
	var at := 0
	for limb: Array[int] in _arms:
		for bone in limb:
			var turn := skeleton.get_bone_pose_rotation(bone)
			if easing:
				var was: Quaternion = _arm_was[at]
				var by := was.angle_to(turn)
				if by > most:
					turn = was.slerp(turn, most / by)
					skeleton.set_bone_pose_rotation(bone, turn)
					moved = true
			if at < _arm_was.size():
				_arm_was[at] = turn
			else:
				_arm_was.append(turn)
			at += 1
	if moved and rehold.is_valid():
		rehold.call()


func _advance_arms_follow(delta: float) -> void:
	_follow_dt = delta
	var taken := _tumbling() or healing
	if taken != _follow_was or _tumbling():
		_follow_left = arms_follow_for
	else:
		_follow_left = maxf(_follow_left - delta, 0.0)
	_follow_was = taken


func _advance_gestures(delta: float) -> void:
	heal_weight = move_toward(heal_weight, 1.0 if healing and _heal_anim != null else 0.0, heal_rate * delta)
	_heal_time = _heal_time + delta if heal_weight > 0.0 else 0.0
	var mark := actor.reach_mark
	if _seen_reach < 0:
		_seen_reach = mark
	if mark != _seen_reach:
		_seen_reach = mark
		var kind := mark & 3
		if _reach_anims.has(kind) and not actor.is_dead:
			var still := velocity.length() < reach_still and actor.vehicle == null and actor.airborne_time <= 0.0
			_reaching = [kind, 0.0, kind == Actor.REACH_BAG and still]
	if _reaching.is_empty():
		return
	_reaching[1] += delta
	if _reaching[2] and velocity.length() > reach_still * 2.0:
		# Off before the kneel is done: the legs go back to the gait.
		_reaching[2] = false
	if actor.is_dead or _reaching[1] >= _reach_length():
		_reaching.clear()


## Seconds the reach playing lasts.
func _reach_length() -> float:
	var anim: Animation = _reach_anims[_reaching[0]][0]
	return anim.length * float(reach_ends.get(_reaching[0], 1.0)) \
			/ (reach_kneel_speed if _reaching[0] == Actor.REACH_BAG else 1.0)


## True while a low reach kneels the whole body (the skin then plays the
## "pickup_low" clip, at `reach_kneel_speed`).
func kneeling() -> bool:
	return not _reaching.is_empty() and _reaching[2]


## How far into the reach the arms are (0 to 1).
func reach_weight() -> float:
	if _reaching.is_empty():
		return 0.0
	var time: float = _reaching[1]
	return smoothstep(0.0, reach_in, time) * smoothstep(0.0, reach_out, _reach_length() - time)


func _gesture_pose() -> void:
	if actor == null or actor.is_dead:
		return
	if heal_weight > 0.0 and _heal_anim != null:
		var w := smoothstep(0.0, 1.0, heal_weight)
		var time := fposmod(_heal_time, _heal_anim.length)
		for side: Array in _arm_bones:
			for bone: int in side:
				_pose_from(_heal_anim, _heal_track(bone), bone, time, w)
	if _reaching.is_empty():
		return
	var share := reach_weight()
	if share <= 0.001:
		return
	var kind: int = _reaching[0]
	var anim: Animation = _reach_anims[kind][0]
	var tracks: Dictionary = _reach_anims[kind][1]
	var time := clampf(_reaching[1] * (reach_kneel_speed if kind == Actor.REACH_BAG else 1.0), 0.0, anim.length)
	var empty := actor.get_active_weapon() == null or heal_weight > 0.0
	for i in (2 if empty else 1):
		for bone: int in _arm_bones[i]:
			_pose_from(anim, _rotation_track(tracks, bone), bone, time, share)
	if not _reaching[2]:
		# Standing or walking, the back leans into the reach (kneeling, the
		# clip already bends it).
		var bend := share * (reach_bend if kind == Actor.REACH_BAG else 1.0)
		for bone: int in _spine:
			var track := _rotation_track(tracks, bone)
			if track < 0:
				continue
			var first: Quaternion = anim.rotation_track_interpolate(track, 0.0)
			var moved: Quaternion = first.inverse() * anim.rotation_track_interpolate(track, time)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone)
					* Quaternion.IDENTITY.slerp(moved, bend))


func _heal_track(bone: int) -> int:
	if _heal_tracks.is_empty():
		_heal_tracks = _tracks_by_bone(_heal_anim)
	return _rotation_track(_heal_tracks, bone)


static func _rotation_track(tracks: Dictionary, bone: int) -> int:
	if not tracks.has(bone) or not tracks[bone].has(Animation.TYPE_ROTATION_3D):
		return -1
	return tracks[bone][Animation.TYPE_ROTATION_3D]


## Turns `bone` `weight` of the way to where `track` of `anim` has it at
## `time`.
func _pose_from(anim: Animation, track: int, bone: int, time: float, weight: float) -> void:
	if track < 0:
		return
	var want: Quaternion = anim.rotation_track_interpolate(track, time)
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(want, weight))


## Reads the hit clips: for each, the bones from the hips up it turns, in
## order parents first. The hips' own turn goes onto the lowest spine bone,
## so the legs stay where the gait put them.
func _learn_hits(player: AnimationPlayer, anims: Dictionary) -> void:
	if _spine.is_empty():
		return
	var chest: int = _spine[_spine.size() - 1]
	var hips := skeleton.find_bone(_hip_name)
	var order: Array[int] = []
	if hips >= 0:
		order.append(hips)
	order.append_array(_spine)
	for bone in skeleton.get_bone_count():
		# The neck, the head and the shoulders.
		if bone != chest and (skeleton.get_bone_parent(bone) == chest or bone == _head):
			order.append(bone)
	for zone: int in HIT_CLIPS:
		var key: String = HIT_CLIPS[zone]
		if not anims.has(key) or not player.has_animation(anims[key]):
			continue
		var anim := player.get_animation(anims[key])
		var tracks := _tracks_by_bone(anim)
		var bones: Array = []
		for bone in order:
			if not tracks.has(bone) or not tracks[bone].has(Animation.TYPE_ROTATION_3D):
				continue
			var track: int = tracks[bone][Animation.TYPE_ROTATION_3D]
			var end: Quaternion = anim.rotation_track_interpolate(track, anim.length)
			bones.append([_spine[0] if bone == hips else bone, track, bone, end.inverse()])
		if not bones.is_empty():
			_hit_clips[zone] = [anim, bones]


## Starts a flinch when `Actor.hit_mark` changes, and plays the ones going.
func _advance_flinch(delta: float) -> void:
	var mark := actor.hit_mark
	if _seen_mark < 0:
		_seen_mark = mark
	if mark != _seen_mark:
		_seen_mark = mark
		var zone := Actor.hit_zone(mark)
		if _hit_clips.has(zone) and not actor.is_dead and actor.knocked_left <= 0.0:
			for going: Array in _flinches:
				if going[4] < 0.0:
					going[4] = flinch_out
			_flinches.append([zone, 0.0, float(flinch_strength[Actor.hit_strength(mark)]) * float(flinch_zone.get(zone, 1.0)),
					Actor.hit_way(mark), -1.0])
	for i in range(_flinches.size() - 1, -1, -1):
		var flinch: Array = _flinches[i]
		flinch[1] += delta
		if flinch[4] >= 0.0:
			flinch[4] -= delta
		var anim: Animation = _hit_clips[flinch[0]][0]
		if actor.is_dead or flinch[1] > flinch_in + anim.length or (flinch[4] >= 0.0 and flinch[4] <= 0.0):
			_flinches.remove_at(i)


## How far into a flinch the body is now (0 to 1, the strongest playing).
func flinch_weight() -> float:
	var most := 0.0
	for flinch: Array in _flinches:
		most = maxf(most, _flinch_share(flinch))
	return most


func _flinch_share(flinch: Array) -> float:
	var share: float = flinch[2] * smoothstep(0.0, flinch_in, flinch[1])
	if flinch[4] >= 0.0:
		share *= clampf(flinch[4] / flinch_out, 0.0, 1.0)
	return share


func _flinch_pose() -> void:
	if _flinches.is_empty() or actor.is_dead:
		return
	var braced := lerpf(1.0, flinch_braced, clampf(ActionPose.of(actor).ads, 0.0, 1.0))
	var up := (skeleton.global_basis.orthonormalized().inverse() * Vector3.UP).normalized()
	for flinch: Array in _flinches:
		var share := _flinch_share(flinch) * braced
		if share <= 0.001:
			continue
		var clip: Array = _hit_clips[flinch[0]]
		var anim: Animation = clip[0]
		var time := clampf(flinch[1] - flinch_in, 0.0, anim.length)
		# The clip's turns are made facing the hit; turned round about the
		# up axis to face where this one came from.
		var facing := Basis(up, -float(flinch[3]))
		for entry: Array in clip[1]:
			var moved: Quaternion = entry[3] * anim.rotation_track_interpolate(entry[1], time)
			if moved.is_equal_approx(Quaternion.IDENTITY):
				continue
			var frame := skeleton.get_bone_global_pose(entry[2]).basis.orthonormalized()
			var turn := (facing * frame * Basis(moved) * frame.inverse() * facing.inverse()).get_rotation_quaternion()
			var pose := skeleton.get_bone_global_pose(entry[0])
			pose.basis = Basis(Quaternion.IDENTITY.slerp(turn, share)) * pose.basis
			skeleton.set_bone_global_pose(entry[0], pose)


## The landing's give under a body the landing's own pose is not on (one that
## runs on, a skid, a machine): see `_sink`.
func _squat_pose() -> void:
	_sink(squat_drop, squat_lean, clampf(squat, 0.0, 1.0) * (1.0 - _land_weight()) * (lerpf(land_run_squat, 1.0, _land_still) if knows_jump() else 1.0))


## The crouch, over the stand or the walk: see `_sink`. Not while sliding,
## which has its own pose; the lean comes in as a slide's clips ease off
## into it.
func _crouch_pose() -> void:
	if actor == null or (_slide_anim == null and slide_shown() > 0.001) or skid_weight > 0.001:
		return
	var weight := smoothstep(0.0, 1.0, actor.crouch) * (1.0 - slide_weight())
	if weight <= 0.001:
		return
	# Under the crouched walk's own legs (`_crouch_legs_clip`, which has
	# already brought the hips down) only the lean is left to do.
	var bent := weight
	weight *= 1.0 - crouch_layer()
	if _means.has(current_anim) and weight > 0.001:
		# Shorter steps: each foot comes in toward its average spot.
		# Along the ground only: a foot's height stays the clip's.
		var means: Dictionary = _means[current_anim]
		var keep := lerpf(1.0, crouch_step, weight)
		var up := (skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized() * Vector3.UP).normalized()
		for bone in _feet:
			if not means.has(bone):
				continue
			var parent := skeleton.get_bone_parent(bone)
			var local_up := up if parent < 0 else (skeleton.get_bone_global_pose(parent).basis.inverse() * up).normalized()
			var mean: Vector3 = means[bone]
			var off := skeleton.get_bone_pose_position(bone) - mean
			var rise := local_up.dot(off)
			var lift := local_up * rise
			# A foot swinging through (above its average height) stays lower,
			# so the trailing foot never kicks up behind; a planted one stays put.
			skeleton.set_bone_pose_position(bone, mean + (off - lift) * keep + lift * (keep if rise > 0.0 else 1.0))
	_sink(crouch_drop, crouch_lean, weight, crouch_heel)
	if not _spine.is_empty():
		var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
		var right := (to_skeleton * Basis(Vector3.UP, twist) * Vector3.RIGHT).normalized()
		var pose := skeleton.get_bone_global_pose(_spine[0])
		pose.basis = Basis(right, -crouch_spine_lean * bent) * pose.basis
		skeleton.set_bone_global_pose(_spine[0], pose)


## The fighting stance (`fight`): feet staggered while standing still, the
## knees bent under the stand or the walk. Less of it in a crouch, which
## bends the knees already.
func _fight_pose() -> void:
	_brace_pose()
	var weight := smoothstep(0.0, 1.0, fight) * (1.0 - smoothstep(0.0, 1.0, actor.crouch)) * (1.0 - clip_legs) \
			* (1.0 - legs_owned) * _stance_share()
	if weight <= 0.001 or _lead.size() != 3 or _trail.size() != 3:
		return
	var still := _standing()
	if still > 0.001:
		var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
		var meter := 1.0 / skeleton.global_basis.get_scale().y
		var forward := (to_skeleton * Vector3.FORWARD).normalized() * meter
		var side := (to_skeleton * Vector3.RIGHT).normalized() * meter
		var amount := weight * still
		# Footwork (`ActionPose.footwork`): a step in moves the lead foot, a
		# step back the trailing one, so the stance opens or gathers.
		var step := ActionPose.of(actor).footwork
		for i in 2:
			var foot: int = _lead[2] if i == 0 else _trail[2]
			var pose := skeleton.get_bone_global_pose(foot)
			var way := 1.0 if i == 0 else -1.0
			# The lead (left) foot steps forward and a touch out to its side,
			# the trailing (right) one back and out to its own.
			pose.origin += (forward * fight_stagger * way - side * fight_width * way) * amount
			var moved := maxf(step, 0.0) if i == 0 else minf(step, 0.0)
			pose.origin += forward * moved * amount
			skeleton.set_bone_global_pose(foot, pose)
	_feet_apart(weight)
	# Driving in, the hips drop and the chest leans into it; stepping back,
	# it rocks back.
	var stepped := ActionPose.of(actor).footwork
	_sink(fight_drop + absf(stepped) * 0.15, fight_lean + stepped * 0.6, weight)


## A fighter's base stays wide on the move (Caleb: strafing while punching,
## the legs crossed): in the fighting stance the lead (left) foot is kept at
## least `fight_feet_apart` m to the left of the trailing one, each pushed
## out by half of what is missing. Left is the body's own, turned with the
## legs into a strafe (`_legs_face`): there the legs run along the travel
## and pass each other as a runner's do, kept as far apart. View only.
func _feet_apart(weight: float) -> void:
	if fight_feet_apart <= 0.0 or weight <= 0.001:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var meter := 1.0 / skeleton.global_basis.get_scale().y
	# Across the travel where the legs are turned after it.
	var across := signf(_legs_face) * PI / 2.0 * clampf(absf(_legs_face) / maxf(absf(_legs_yaw.get(current_anim, 0.0)), 0.5), 0.0, 1.0)
	var side := (to_skeleton * Basis(Vector3.UP, across) * Vector3.RIGHT).normalized()
	var lead := skeleton.get_bone_global_pose(_lead[2]).origin
	var trail := skeleton.get_bone_global_pose(_trail[2]).origin
	var gap := (trail - lead).dot(side) / meter
	if gap >= fight_feet_apart:
		return
	# Each leg swung out from its hip, so the whole leg goes with its foot.
	var half := (fight_feet_apart - gap) * 0.5 * meter * weight
	for i in 2:
		var leg: Array = _lead if i == 0 else _trail
		var hip := skeleton.get_bone_global_pose(leg[0])
		var foot := lead if i == 0 else trail
		var down := foot - hip.origin
		var reach := down.length()
		if reach < 0.0001:
			continue
		var way := -1.0 if i == 0 else 1.0
		var axis := down.cross(side).normalized()
		hip.basis = Basis(axis, way * half / reach) * hip.basis
		skeleton.set_bone_global_pose(leg[0], hip)


## How far a stance has the feet (0..1): standing, not running, nor turning
## back at a run, where the smoothed velocity only passes through nothing.
func _standing() -> float:
	return 0.0 if _turned_back else 1.0 - clampf(Vector2(velocity.x, velocity.z).length() / 1.5, 0.0, 1.0)


## The weight of a heavy weapon (`heavy_drop`, `heavy_lean_back`), then the
## braced stance (`brace`): standing still, the left (lead) foot steps
## forward and the right (trailing) one back and the knees bend. Less of it
## in a crouch.
func _brace_pose() -> void:
	var shared := ActionPose.of(actor)
	var loaded := smoothstep(0.0, 1.0, shared.heavy) * (1.0 - smoothstep(0.0, 1.0, actor.crouch)) \
			* (1.0 - shared.sprint) * (1.0 - legs_owned) * (0.0 if actor.is_dead or actor.vehicle != null or actor.airborne_time > 0.0 else 1.0)
	_sink(heavy_drop, -heavy_lean_back, loaded)
	var crouched := (1.0 - smoothstep(0.0, 1.0, actor.crouch)) * (1.0 - legs_owned) * _stance_share()
	var weight := smoothstep(0.0, 1.0, brace) * crouched
	var feet_w := maxf(weight, smoothstep(0.0, 1.0, gun_stance) * crouched)
	if feet_w <= 0.001 or _lead.size() != 3 or _trail.size() != 3:
		return
	var still := _standing()
	if still > 0.001:
		var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
		var meter := 1.0 / skeleton.global_basis.get_scale().y
		var ahead := (to_skeleton * Vector3.FORWARD).normalized()
		var side := (to_skeleton * Vector3.RIGHT).normalized() * meter
		var pivot := skeleton.global_transform.affine_inverse() * actor.global_position
		for i in 2:
			var foot: int = _lead[2] if i == 0 else _trail[2]
			var pose := skeleton.get_bone_global_pose(foot)
			var way := 1.0 if i == 0 else -1.0
			# To `brace_set` ahead of (or behind) the body, wherever the clip
			# had the foot.
			var now := (pose.origin - pivot).dot(ahead)
			var shift := lerpf(gun_set, brace_set, brace) * meter * way - now
			pose.origin += (ahead * shift - side * lerpf(gun_width, brace_width, brace) * way) * feet_w * still
			skeleton.set_bone_global_pose(foot, pose)
	# Re-solve the legs to the moved feet (a plain gun sinks nothing, only
	# bends the legs to reach).
	var braced := smoothstep(0.0, 1.0, brace)
	_sink(brace_drop * braced, brace_lean * braced, feet_w)


## Sinks the body onto bent knees, feet planted where they were: the hips
## drop `drop` meters and tip forward `lean` radians at a full `weight`, and
## each leg is bent to still reach its foot. Everything above the hips (the
## arms, the gun and its sights, a held blade) comes down with them.
## `heel` (radians) rolls each foot forward onto its ball, toes kept where
## they were, so a deep bend lifts the heels rather than folding the ankle.
## `across` (skeleton space) is what it tips about, the body's right unless given.
func _sink(drop_m: float, lean: float, weight: float, heel := 0.0, across := Vector3.ZERO) -> void:
	if weight <= 0.001 or actor == null or _lead.size() != 3 or _trail.size() != 3:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	var meter := 1.0 / skeleton.global_basis.get_scale().y
	var pivot := skeleton.global_transform.affine_inverse() * actor.global_position
	var feet: Array[Transform3D] = [skeleton.get_bone_global_pose(_lead[2]), skeleton.get_bone_global_pose(_trail[2])]
	# Which way each knee bends as keyed, for a strafe or a melee clip that is
	# taking the legs (below).
	var own := maxf(_strafing, clip_legs)
	var hips: Array[Vector3] = []
	var knees: Array[Vector3] = []
	if own > 0.0:
		for leg: Array[int] in [_lead, _trail]:
			hips.append(skeleton.get_bone_global_pose(leg[0]).origin)
			knees.append(skeleton.get_bone_global_pose(leg[1]).origin)
	var drop := Transform3D(Basis.IDENTITY, pivot - up * drop_m * meter * weight) \
			* Transform3D(Basis(right if across == Vector3.ZERO else across, -lean * weight), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)
	for bone in _roots:
		skeleton.set_bone_global_pose(bone, drop * skeleton.get_bone_global_pose(bone))
	var facing := to_skeleton * Basis(Vector3.UP, twist + _legs_face)
	var ahead := (facing * Vector3.FORWARD).normalized()
	var aside := (facing * Vector3.RIGHT).normalized()
	if heel > 0.0:
		var roll := Basis(aside, -heel * weight)
		for i in 2:
			var toe := feet[i].origin + ahead * foot_reach * meter
			feet[i] = Transform3D(roll * feet[i].basis, toe + roll * (feet[i].origin - toe))
	# The knees bend forward over the toes, a touch out (`knee_out`): bent
	# the way the stand's knee happened to point, a relaxed leg's knee
	# swung out sideways and the leg flared.
	var legs := [_lead, _trail]
	for i in 2:
		var leg: Array[int] = legs[i]
		var out := signf((feet[i].origin - pivot).dot(aside))
		var toward := ahead + aside * out * knee_out
		if own > 0.0:
			# Running sideways a leg says which way its knee bends all through
			# the stride, turning from one side to the other included; so does
			# one a clip has, or the knees swung round as it got all of them.
			var hip := hips[i]
			var line := (feet[i].origin - hip).normalized()
			var bow := knees[i] - hip
			bow = (bow - line * line.dot(bow)) / _leg_length(leg) + ahead * 0.05
			toward = toward.lerp(bow.normalized(), own)
		_reach(leg, feet[i].origin, toward)
		skeleton.set_bone_global_pose(leg[2], feet[i])


## Sits the body on the vehicle being ridden: the hips go onto the seat, the
## spine leans forward, the feet reach the pegs and the hands the grips, and
## the head comes up to look ahead. The skin has already turned the whole
## model to face along the vehicle and lean with it. Runs after the slide and
## before the weapon arm, so a held weapon still gets its hold and swings.
func _ride_pose() -> void:
	if ride_weight <= 0.0 or _ride_on == null or not is_instance_valid(_ride_on) or not _ride_on.is_inside_tree():
		return
	var w := smoothstep(0.0, 1.0, ride_weight)
	var model := _ride_on.get_node_or_null("Model") as Node3D
	var frame: Transform3D = model.global_transform if model else _ride_on.global_transform
	# From the vehicle's frame to the skeleton's (scale and all).
	var to_skeleton := skeleton.global_transform.affine_inverse() * frame
	var right := (to_skeleton.basis * Vector3.RIGHT).normalized()
	var up := (to_skeleton.basis * Vector3.UP).normalized()

	# Into a turn on a bike the rider hangs in past the bike's own lean: the
	# hips slide to the inside of the seat and the back rolls further over,
	# by the vehicle's `rider_hang` at full lock, once it is rolling.
	var hang := 0.0
	var hang_share: float = _ride_on.get("rider_hang") if "rider_hang" in _ride_on else 0.0
	if hang_share > 0.0:
		var rolling := clampf((absf(float(_ride_on.get("speed"))) - 1.0) / 3.0, 0.0, 1.0)
		hang = float(_ride_on.get("steer_seen")) * hang_share * rolling
	var hips := skeleton.find_bone(_hip_name)
	if hips >= 0:
		var seat: Vector3 = _ride_on.get("seat_point")
		var want := to_skeleton * (seat + Vector3(sin(hang) * ride_hang_hips, ride_hip_height, 0.0))
		var shift := (want - skeleton.get_bone_global_pose(hips).origin) * w
		for bone in _roots:
			var pose := skeleton.get_bone_global_pose(bone)
			pose.origin += shift
			skeleton.set_bone_global_pose(bone, pose)
		# Lying along a hull the hips tip forward with the back, or the back
		# would arch up off them.
		var tip: float = _ride_on.get("rider_hip_tip") if "rider_hip_tip" in _ride_on else 0.0
		if tip > 0.0:
			var pose := skeleton.get_bone_global_pose(hips)
			pose.basis = Basis(right, -tip * w) * pose.basis
			skeleton.set_bone_global_pose(hips, pose)
	# The lean is the whole back's, from the hips to the neck, whatever slouch
	# the clip had: the back is turned to lie at `rider_lean` from upright.
	var lean: float = float(_ride_on.get("rider_lean")) + ride_lurch
	if not _spine.is_empty() and _neck >= 0:
		var along := (to_skeleton.basis * Vector3.BACK).normalized()
		var want := Basis(along, -hang) * Basis(right, -lean) * up
		var start := skeleton.get_bone_global_pose(_neck).origin - skeleton.get_bone_global_pose(_spine[0]).origin
		var goal := start.normalized().slerp(want, w) if start.length_squared() > 0.000001 else want
		# Each bone turns about its own joint, so the chord from the bottom of
		# the back to the neck lags: a few passes settle it on the lean.
		for i in 3:
			var back := skeleton.get_bone_global_pose(_neck).origin - skeleton.get_bone_global_pose(_spine[0]).origin
			if back.length_squared() < 0.000001:
				break
			var share := Quaternion.IDENTITY.slerp(Quaternion(back.normalized(), goal), 1.0 / _spine.size())
			for bone in _spine:
				var pose := skeleton.get_bone_global_pose(bone)
				pose.basis = Basis(share) * pose.basis
				skeleton.set_bone_global_pose(bone, pose)

	var pegs: Array = _ride_on.get("peg_points")
	var level_feet: float = _ride_on.get("rider_foot_level") if "rider_foot_level" in _ride_on else 0.0
	for leg in [_lead, _trail]:
		if leg.size() != 3 or pegs.size() != 2:
			continue
		var side := _side_of(leg[0])
		var peg: Vector3 = pegs[0 if side < 0.0 else 1]
		var foot_at := peg + Vector3(ride_ankle.x * side, ride_ankle.y, ride_ankle.z)
		var knee_way := Vector3(ride_knee.x * side, ride_knee.y, ride_knee.z)
		if side < 0.0 and ride_foot_down > 0.0:
			# Stopped: the left foot off its peg and down on the ground.
			var down := smoothstep(0.0, 1.0, ride_foot_down)
			foot_at = foot_at.lerp(Vector3(peg.x + foot_down_at.x, foot_down_at.y, peg.z + foot_down_at.z), down)
			knee_way = knee_way.lerp(Vector3(-0.6, 0.4, -1.0), down)
		var ankle := to_skeleton * foot_at
		var knee := to_skeleton.basis * knee_way
		_bend(leg, _foot_on_shin[leg[2]].origin, ankle, knee, w)
		var foot := skeleton.get_bone_global_pose(leg[2])
		var on_shin: Transform3D = skeleton.get_bone_global_pose(leg[1]) * _foot_on_shin[leg[2]]
		if level_feet > 0.0:
			# The shin lies back: the toes come up toward level on the peg.
			var shin := to_skeleton.basis.inverse() * (skeleton.get_bone_global_pose(leg[1]).origin - on_shin.origin)
			on_shin.basis = Basis(right, atan2(-shin.z, shin.y) * level_feet) * on_shin.basis
		skeleton.set_bone_global_pose(leg[2], foot.interpolate_with(on_shin, w))

	# The bars (or wheel) turn with the steering, and the hands with them.
	var grips: Array = _ride_on.call("posed_grips") if _ride_on.has_method("posed_grips") else _ride_on.get("grip_points")
	for i in _arms.size():
		var arm: Array[int] = _arms[i]
		var hand := _hands.x if i == 0 else _hands.y
		var hold := w * hand
		var gun_hand := i == 1 and ride_gun_wrist != null
		if gun_hand:
			# A gun held out one-handed toward the aim, the other hand on the bar.
			hold = w
		if arm.size() != 3 or grips.size() != 2 or hold <= 0.001:
			continue
		var side := _side_of(arm[0])
		var grip: Vector3 = grips[0 if side < 0.0 else 1]
		var wrist := to_skeleton * (grip + Vector3(ride_wrist.x * side, ride_wrist.y, ride_wrist.z))
		if gun_hand:
			var aim: Vector3 = skeleton.global_transform.affine_inverse() * (ride_gun_wrist as Vector3)
			wrist = aim.lerp(wrist, hand)
		var elbow := to_skeleton.basis * Vector3(ride_elbow.x * side, ride_elbow.y, ride_elbow.z)
		_bend(arm, skeleton.get_bone_rest(arm[2]).origin, wrist, elbow, hold)

	if _neck >= 0:
		var pose := skeleton.get_bone_global_pose(_neck)
		# The head turns back toward level from the hang, as a rider keeps
		# the eyes on the road.
		var level := Basis((to_skeleton.basis * Vector3.BACK).normalized(), hang * ride_hang_level * w)
		pose.basis = level * Basis(up, ride_turn * w) * Basis(right, lean * ride_look_up * w) * pose.basis
		skeleton.set_bone_global_pose(_neck, pose)


## Adds the phone hold. Called by the skin after the weapon arm is set up,
## so it runs last and the right hand is the phone's, whatever was in it.
func add_phone_hook() -> void:
	if skeleton == null:
		return
	var hold := WeaponArm.Hook.new()
	hold.name = "PhonePose"
	hold.run = phone_pose
	skeleton.add_child(hold)


## How far the hand has got to the pocket (0..1), and from there how far the
## phone has come up to be read (0..1), eased.
func phone_reached() -> float:
	return smoothstep(0.0, PHONE_REACH, phone_weight)


func phone_raised() -> float:
	return smoothstep(PHONE_REACH, 1.0, phone_weight)


## True while the phone is out of the pocket and in the hand.
func phone_drawn() -> bool:
	return phone_weight >= PHONE_REACH


## The right hand goes to the thigh pocket, takes the phone out and brings
## it up out to the right, and the head turns and bows to look at it; the same
## backward puts it away. View only, from `phone_weight`.
func phone_pose() -> void:
	if phone_weight <= 0.0 or skeleton == null or actor == null:
		return
	var reached := phone_reached()
	var raised := phone_raised()
	var to_skeleton := skeleton.global_transform.affine_inverse() * actor.global_transform
	var turn := to_skeleton.basis.orthonormalized()
	var right := turn * Vector3.RIGHT
	# Measured from the neck before it bows, so the hold comes down with a
	# crouch or a seat and never chases the nod.
	var neck := skeleton.get_bone_global_pose(_neck).origin if _neck >= 0 \
			else to_skeleton * Vector3(0.0, actor.eye_height - 0.14, 0.0)
	if not _spine.is_empty():
		var chest := _spine[_spine.size() - 1]
		var pose := skeleton.get_bone_global_pose(chest)
		pose.basis = Basis(right, -phone_chest * raised) \
				* Basis(turn * Vector3.FORWARD, phone_dip * reached * (1.0 - raised)) * pose.basis
		skeleton.set_bone_global_pose(chest, pose)
	# Seated, the left hand stays on its grip.
	var seated := ride_weight > 0.0 and _ride_on != null and is_instance_valid(_ride_on)
	for arm: Array[int] in _arms:
		if arm.size() != 3:
			continue
		if _side_of(arm[0]) > 0.0:
			_phone_arm(arm, neck, to_skeleton, turn, reached, raised)
		elif not seated:
			_bend(arm, skeleton.get_bone_rest(arm[2]).origin, to_skeleton * phone_rest,
					to_skeleton.basis * phone_rest_elbow, smoothstep(0.0, 1.0, phone_weight))
	if _neck >= 0:
		var pose := skeleton.get_bone_global_pose(_neck)
		# Hunched over the bars, the head is most of the way down already.
		var bow := phone_look_down * (1.0 - phone_ride_level * smoothstep(0.0, 1.0, ride_weight))
		pose.basis = Basis(turn * Vector3.UP, -phone_look_aside * raised) \
				* Basis(right, -bow * lerpf(0.5 * reached, 1.0, raised)) * pose.basis
		skeleton.set_bone_global_pose(_neck, pose)


## The arm, wrist and fingers of the phone's hand.
func _phone_arm(arm: Array[int], neck: Vector3, to_skeleton: Transform3D, turn: Basis, reached: float, raised: float) -> void:
	if _phone_bones.is_empty():
		_phone_bones = [skeleton.find_bone("UpperLeg.R"), skeleton.find_bone("Middle1.R")]
	# Body meters to the skeleton's own.
	var unit := to_skeleton.basis.get_scale().y
	var rest := skeleton.get_bone_global_rest(arm[2])
	var hand := 1.0
	if _phone_bones[1] >= 0:
		hand = skeleton.get_bone_global_rest(_phone_bones[1]).origin.distance_to(rest.origin) / phone_palm
	# In the pocket, which rides the thigh.
	var hip := to_skeleton * Vector3(0.11, 0.95, 0.0)
	var thigh := turn
	if _phone_bones[0] >= 0:
		var leg := skeleton.get_bone_global_pose(_phone_bones[0])
		var straight := skeleton.get_bone_global_rest(_phone_bones[0]).basis.orthonormalized()
		hip = leg.origin
		thigh = leg.basis.orthonormalized() * straight.inverse() * Basis(Vector3.UP, PI)
	var in_pocket := _phone_grasp(thigh * phone_pocket_fingers, thigh * phone_pocket_palm)
	var swing := _phone_grasp(turn * phone_swing_fingers, turn * phone_swing_palm)
	# Up to be read: the screen square to the eyes, the fingers across it.
	var middle := neck + turn * phone_from_neck * unit
	var face := (neck + turn * phone_eyes * unit - middle).normalized()
	var across := turn.y.cross(face).normalized()
	var up := face.cross(across)
	var read := _phone_grasp(up * cos(phone_cross) - across * sin(phone_cross), face)
	# One smooth sweep from the pocket by the swing to the hold.
	var held := Basis(_sweep(in_pocket, swing, read, raised))
	var at := hip + thigh * phone_pocket * unit
	var by := neck + turn * phone_swing * unit
	at = at.lerp(by, raised).lerp(by.lerp(middle, raised), raised)
	var lies := Vector3(phone_in_palm.x * hand, phone_in_palm.z, phone_in_palm.y * hand)
	var wrist := at - held * lies * unit
	var elbow := (thigh * phone_pocket_elbow.normalized()).lerp(turn * phone_elbow.normalized(), raised)
	_bend(arm, skeleton.get_bone_rest(arm[2]).origin, wrist, elbow, reached)
	# The hand turned from its rest (fingers out to the side, palm down).
	var rested := Basis(Vector3.LEFT, Vector3.DOWN, Vector3.BACK)
	var pose := skeleton.get_bone_global_pose(arm[2])
	var want := held * rested.inverse() * rest.basis.orthonormalized()
	pose.basis = Basis(pose.basis.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), reached)) \
			* Basis.from_scale(pose.basis.get_scale())
	skeleton.set_bone_global_pose(arm[2], pose)
	# The phone in that hand, in the wrist bone's frame: its top off the
	# fingers toward the thumb, its screen out of the palm.
	var top := Vector3(cos(phone_cross), 0.0, sin(phone_cross))
	var lie := Basis(top.cross(Vector3.UP), top, Vector3.UP)
	var to_wrist := rest.basis.orthonormalized().inverse() * rested
	phone_in_hand = Transform3D(to_wrist * lie, to_wrist * lies)
	_phone_fingers(rested, to_wrist * lie, arm[2], smoothstep(0.5, 1.0, reached))


## The way a hand is turned with its fingers along `fingers` and its palm
## toward `palm`: x the fingers, y out of the palm, z the thumb.
func _phone_grasp(fingers: Vector3, palm: Vector3) -> Basis:
	var x := fingers.normalized()
	var y := (palm - x * x.dot(palm)).normalized()
	return Basis(x, y, x.cross(y))


func _sweep(a: Basis, b: Basis, c: Basis, t: float) -> Quaternion:
	var by := b.get_rotation_quaternion()
	return a.get_rotation_quaternion().slerp(by, t).slerp(by.slerp(c.get_rotation_quaternion(), t), t)


## Closes the fingers round the phone's far edge and lays the thumb up its
## near one. `rested` is how the resting hand lies and `lie` the phone's
## turn in the wrist's frame.
func _phone_fingers(rested: Basis, lie: Basis, wrist: int, weight: float) -> void:
	for finger: String in PHONE_FINGERS:
		var curl: Vector3 = PHONE_FINGERS[finger]
		for joint in 3:
			var bone := skeleton.find_bone("%s%d.R" % [finger, joint + 1])
			if bone < 0:
				continue
			var own := skeleton.get_bone_global_rest(bone).basis.orthonormalized()
			var by := curl[joint] - (curl[joint - 1] if joint > 0 else 0.0)
			var bent := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion() \
					* (own.inverse() * Basis(rested.z, by) * own).get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(bent, weight))
	var phone := skeleton.get_bone_global_pose(wrist).basis.orthonormalized() * lie
	for joint in 3:
		var bone := skeleton.find_bone("Thumb%d.R" % (joint + 1))
		var next := skeleton.find_bone("Thumb%d.R" % (joint + 2))
		if bone >= 0 and next >= 0:
			_point_bone(bone, (phone * (PHONE_THUMB[joint] as Vector3)).normalized(), weight,
					skeleton.get_bone_rest(next).origin.normalized())


# --- Emotes -------------------------------------------------------------------
# An emote (`Emotes`) is posed on the one body from `ActionPose.emote`, so
# every view and every machine shows it the same. The hips, legs and back go
# in `_emote_body` (before the head looks round), the arms in `emote_pose`,
# the last hook of all, so they take the hands whatever was in them. Places
# are in the actor's frame (metres: x right, y up, -z ahead, the feet at 0),
# with elbows given as the way each bows.

## Sitting on the ground: where the hips go, the ankles reach (out in front,
## knees up) and the hands rest behind, and how far the back leans.
var sit_hips := Vector3(0.0, 0.16, 0.06)
var sit_ankle := Vector3(0.15, 0.08, -0.42)
var sit_knee := Vector3(0.15, 1.0, -0.5)
var sit_hand := Vector3(0.24, 0.12, 0.24)
var sit_lean := 0.22
## How fast each beat runs (beats a second) for the emotes that move.
var wave_rate := 1.8
var cheer_rate := 2.2
var dance_rate := 1.05
var taunt_rate := 1.6


## Adds the emote's arms. Called by the skin after the phone hold.
func add_emote_hook() -> void:
	if skeleton == null:
		return
	var arms := WeaponArm.Hook.new()
	arms.name = "EmoteArms"
	arms.run = emote_pose
	skeleton.add_child(arms)


## The emote shown now and how far in it is ("" and 0 for none).
func _emote_now() -> Array:
	if skeleton == null or actor == null:
		return ["", 0.0, 0.0]
	var shared := ActionPose.of(actor)
	if shared.emote <= 0.001 or shared.emote_id == "":
		return ["", 0.0, 0.0]
	return [shared.emote_id, smoothstep(0.0, 1.0, shared.emote), shared.emote_clock]


func _emote_body() -> void:
	var now := _emote_now()
	var id: String = now[0]
	var w: float = now[1]
	var t: float = now[2]
	if id == "":
		return
	match id:
		"sit":
			_emote_sit(w)
		"lean":
			_emote_hips(Vector3(0.05, -0.02, 0.02), 0.06, -0.06, w)
		"dance":
			var beat := t * dance_rate * TAU
			_emote_hips(Vector3(0.07 * sin(beat), -0.05 * (0.5 - 0.5 * cos(beat * 2.0)), 0.0),
					-0.08 * sin(beat), 0.05, w)
			_emote_back(-0.04, 0.22 * sin(beat), w)
		"cheer":
			_emote_hips(Vector3(0.0, -0.04 * absf(sin(t * cheer_rate * PI)), 0.0), 0.0, 0.0, w)
			_emote_back(0.1, 0.0, w)
		"salute":
			_emote_back(0.05, 0.0, w)
		"taunt":
			_emote_back(0.12, 0.0, w)
		"point":
			_emote_back(-0.05, 0.0, w)


func emote_pose() -> void:
	var now := _emote_now()
	var id: String = now[0]
	var w: float = now[1]
	var t: float = now[2]
	if id == "":
		return
	match id:
		"wave":
			var swing := 0.09 * sin(t * wave_rate * TAU)
			_emote_arm(1.0, Vector3(0.36 + swing, 1.72, -0.12), Vector3(1.0, -0.6, 0.1), w)
		"salute":
			_emote_arm(1.0, Vector3(0.16, 1.63, -0.13), Vector3(1.0, -0.2, -0.2), w)
		"point":
			_emote_point(w)
		"cheer":
			var pump := 0.06 * sin(t * cheer_rate * TAU)
			_emote_arm(1.0, Vector3(0.27, 1.98 + pump, -0.08), Vector3(1.0, 0.0, 0.2), w)
			_emote_arm(-1.0, Vector3(-0.27, 1.98 - pump, -0.08), Vector3(-1.0, 0.0, 0.2), w)
		"sit":
			_emote_arm(1.0, sit_hand, Vector3(0.3, 0.0, 1.0), w)
			_emote_arm(-1.0, Vector3(-sit_hand.x, sit_hand.y, sit_hand.z), Vector3(-0.3, 0.0, 1.0), w)
		"lean":
			# Arms folded across the chest.
			_emote_arm(1.0, Vector3(-0.1, 1.2, -0.22), Vector3(1.0, -0.5, 0.2), w)
			_emote_arm(-1.0, Vector3(0.1, 1.25, -0.2), Vector3(-1.0, -0.5, 0.2), w)
		"dance":
			var beat := 0.5 + 0.5 * sin(t * dance_rate * TAU)
			_emote_arm(1.0, Vector3(0.26, 1.3 + 0.42 * beat, -0.24), Vector3(1.0, -0.6, 0.3), w)
			_emote_arm(-1.0, Vector3(-0.26, 1.3 + 0.42 * (1.0 - beat), -0.24), Vector3(-1.0, -0.6, 0.3), w)
		"taunt":
			# Come on: one hand beckons, the other on the hip.
			var pull := 0.5 + 0.5 * sin(t * taunt_rate * TAU)
			_emote_arm(1.0, Vector3(0.14, 1.24 + 0.06 * pull, -0.44 + 0.13 * pull), Vector3(0.6, -1.0, 0.2), w)
			_emote_arm(-1.0, Vector3(-0.21, 0.98, 0.0), Vector3(-1.0, 0.0, 0.3), w)


## Moves the hips by `offset` (actor frame) and tips them `roll` about the
## way ahead and `lean` about the right, the feet left planted where they
## were and the legs bent to reach them.
func _emote_hips(offset: Vector3, roll: float, lean: float, weight: float) -> void:
	if weight <= 0.001 or _lead.size() != 3 or _trail.size() != 3:
		return
	var to_skeleton := skeleton.global_transform.affine_inverse() * actor.global_transform
	var hips := skeleton.find_bone(_hip_name)
	var pivot := skeleton.get_bone_global_pose(hips).origin if hips >= 0 \
			else to_skeleton * Vector3(0.0, 0.9, 0.0)
	var right := (to_skeleton.basis * Vector3.RIGHT).normalized()
	var ahead := (to_skeleton.basis * Vector3.FORWARD).normalized()
	var feet: Array[Transform3D] = [skeleton.get_bone_global_pose(_lead[2]), skeleton.get_bone_global_pose(_trail[2])]
	var turn := Basis(ahead, roll * weight) * Basis(right, lean * weight)
	var move := Transform3D(Basis.IDENTITY, pivot + to_skeleton.basis * offset * weight) \
			* Transform3D(turn, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)
	for bone in _roots:
		skeleton.set_bone_global_pose(bone, move * skeleton.get_bone_global_pose(bone))
	var legs := [_lead, _trail]
	for i in 2:
		var leg: Array[int] = legs[i]
		_reach(leg, feet[i].origin)
		skeleton.set_bone_global_pose(leg[2], feet[i])


## Leans the back `back` radians (back is positive) and turns the chest
## `twist` about the up, shared down the spine.
func _emote_back(back: float, twist: float, weight: float) -> void:
	if weight <= 0.001 or _spine.is_empty():
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var share := weight / _spine.size()
	for bone in _spine:
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(up, twist * share) * Basis(right, back * share) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)


## Sits the body on the ground: hips down, knees up, feet out in front, the
## back leaning onto the hands behind it (`emote_pose`).
func _emote_sit(weight: float) -> void:
	var to_skeleton := skeleton.global_transform.affine_inverse() * actor.global_transform
	var hips := skeleton.find_bone(_hip_name)
	if hips >= 0:
		var want := to_skeleton * sit_hips
		var shift := (want - skeleton.get_bone_global_pose(hips).origin) * weight
		for bone in _roots:
			var pose := skeleton.get_bone_global_pose(bone)
			pose.origin += shift
			skeleton.set_bone_global_pose(bone, pose)
	_emote_back(sit_lean, 0.0, weight)
	for leg in [_lead, _trail]:
		if leg.size() != 3:
			continue
		var side := _side_of(leg[0])
		var ankle := to_skeleton * Vector3(sit_ankle.x * side, sit_ankle.y, sit_ankle.z)
		var knee := to_skeleton.basis * Vector3(sit_knee.x * side, sit_knee.y, sit_knee.z)
		_bend(leg, _foot_on_shin[leg[2]].origin, ankle, knee, weight)
		var foot := skeleton.get_bone_global_pose(leg[2])
		var on_shin: Transform3D = skeleton.get_bone_global_pose(leg[1]) * _foot_on_shin[leg[2]]
		skeleton.set_bone_global_pose(leg[2], foot.interpolate_with(on_shin, weight * 0.7))


## Points the right arm straight along the aim, where the head is looking.
func _emote_point(weight: float) -> void:
	for arm: Array[int] in _arms:
		if arm.size() != 3 or _side_of(arm[0]) < 0.0:
			continue
		var to_skeleton := skeleton.global_transform.affine_inverse() * actor.global_transform
		var to_actor := to_skeleton.affine_inverse()
		var shoulder := to_actor * skeleton.get_bone_global_pose(arm[0]).origin
		var elbow := to_actor * skeleton.get_bone_global_pose(arm[1]).origin
		var wrist := to_actor * skeleton.get_bone_global_pose(arm[2]).origin
		var reach := shoulder.distance_to(elbow) + elbow.distance_to(wrist)
		var aim := (actor.global_basis.orthonormalized().inverse() * actor.get_aim_dir()).normalized()
		# Never back through the body: at most out to the side.
		aim.z = minf(aim.z, -0.15)
		_emote_arm(1.0, shoulder + aim.normalized() * reach * 0.95, Vector3(0.4, -1.0, 0.3), weight)


## Reaches the arm on `side` (1 right, -1 left) to `wrist`, its elbow bowing
## toward `elbow`, both in the actor's frame.
func _emote_arm(side: float, wrist: Vector3, elbow: Vector3, weight: float) -> void:
	if weight <= 0.001:
		return
	var to_skeleton := skeleton.global_transform.affine_inverse() * actor.global_transform
	for arm: Array[int] in _arms:
		if arm.size() != 3 or signf(_side_of(arm[0])) != signf(side):
			continue
		_bend(arm, skeleton.get_bone_rest(arm[2]).origin, to_skeleton * wrist, to_skeleton.basis * elbow, weight)


## How far each hand (left, right) is round its grip now.
func grip_hold() -> Vector2:
	return _hands * smoothstep(0.0, 1.0, ride_weight)


## -1 for a bone on the left of the body (".L"), 1 otherwise.
func _side_of(bone: int) -> float:
	return -1.0 if skeleton.get_bone_name(bone).ends_with(".L") else 1.0


## Bends a [root, middle, end] limb so the end reaches `target` (skeleton
## space), the middle joint bowing toward `pole`. `end_at` is where the end
## sits in the middle bone's space, so this works for the human rig's feet,
## which are not children of the shin. Leaves the end bone itself alone.
func _bend(limb: Array[int], end_at: Vector3, target: Vector3, pole: Vector3, weight: float) -> void:
	var root := skeleton.get_bone_global_pose(limb[0]).origin
	var middle := skeleton.get_bone_global_pose(limb[1])
	var scale := middle.basis.get_scale().y
	var a := (middle.origin - root).length()
	var b := end_at.length() * scale
	var to := target - root
	if a < 0.0001 or b < 0.0001 or to.length() < 0.0001:
		return
	var d := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.001)
	var dir := to.normalized()
	var bow := pole - dir * dir.dot(pole)
	if bow.length() < 0.0001:
		return
	bow = bow.normalized()
	var cos_root := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var joint := root + dir * cos_root * a + bow * sqrt(1.0 - cos_root * cos_root) * a
	_point_bone(limb[0], (joint - root).normalized(), weight, skeleton.get_bone_rest(limb[1]).origin.normalized())
	var joint_now := skeleton.get_bone_global_pose(limb[1]).origin
	_point_bone(limb[1], (root + dir * d - joint_now).normalized(), weight, end_at.normalized())


## Bends a [thigh, shin, foot] leg so the ankle lands on `target` (skeleton
## space), keeping the knee bent the way it is now, or toward `knee_toward`
## (skeleton space) where given. The foot keeps its turn.
func _reach(leg: Array[int], target: Vector3, knee_toward := Vector3.ZERO) -> void:
	var foot := skeleton.get_bone_global_pose(leg[2])
	var hip := skeleton.get_bone_global_pose(leg[0]).origin
	var knee_now := skeleton.get_bone_global_pose(leg[1]).origin
	var thigh_axis := skeleton.get_bone_rest(leg[1]).origin
	var shin_axis: Vector3 = _foot_on_shin[leg[2]].origin
	var scale := skeleton.get_bone_global_pose(leg[0]).basis.get_scale().y
	var a := thigh_axis.length() * scale
	var b := shin_axis.length() * scale
	var to := target - hip
	var d := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.001)
	var dir := to.normalized()
	var bend := knee_now - hip if knee_toward == Vector3.ZERO else knee_toward
	var pole := (bend - dir * dir.dot(bend))
	if pole.length() < 0.0001:
		return
	pole = pole.normalized()
	var cos_hip := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var knee := hip + dir * cos_hip * a + pole * sqrt(1.0 - cos_hip * cos_hip) * a
	_point_bone(leg[0], (knee - hip).normalized(), 1.0, thigh_axis.normalized())
	_point_bone(leg[1], (hip + dir * d - knee).normalized(), 1.0, shin_axis.normalized())
	foot.origin = (skeleton.get_bone_global_pose(leg[1]) * _foot_on_shin[leg[2]]).origin
	skeleton.set_bone_global_pose(leg[2], foot)


## Turns a bone so the direction `axis` (in its own space; +Y, as glTF bones
## point, by default) points along `dir`.
func _point_bone(bone: int, dir: Vector3, weight: float, axis := Vector3.UP) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var now := (pose.basis * axis).normalized()
	if now.dot(dir) > 0.9999:
		return
	var turn := Quaternion.IDENTITY.slerp(Quaternion(now, dir), weight)
	pose.basis = Basis(turn) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)


## Holds the gun up while the legs run some other way: the spine and arms
## take their pose from the gun-holding run at the same point in the stride.
func _overlay_upper() -> void:
	if overlay_weight > 0.0 and _overlay_anim != null:
		var time := fposmod(overlay_phase, 1.0) * _overlay_anim.length
		for bone: int in _overlay_tracks:
			var pose: Quaternion = _overlay_anim.rotation_track_interpolate(_overlay_tracks[bone], time)
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(pose, overlay_weight))
		_square_chest(time)
	_hold_upper_still()


## With the gun up over a strafe or a backpedal, the spine turns the chest
## to sit the way it does in the gun run at the same point in the stride
## (the hips and legs stay the strafe's).
## The strafe clips swing the trunk toward the way they step (mirrored, the
## strafe right turned the chest away from the gun and the off hand lost the
## fore end by 14 cm, 30 on the Storm Cannon); the gun's hold needs the
## same chest whichever way the legs go.
func _square_chest(time: float) -> void:
	if _spine.is_empty():
		return
	var chest := _spine[_spine.size() - 1]
	var wanted := _bone_basis(chest, _overlay_anim, _overlay_all, time)
	var now := skeleton.get_bone_global_pose(chest).basis.orthonormalized()
	var turn := (wanted * now.inverse()).get_rotation_quaternion()
	if turn.w < 0.0:
		turn = -turn
	if turn.get_angle() < 0.001:
		return
	var step := Basis(Quaternion.IDENTITY.slerp(turn, overlay_weight / _spine.size()))
	for bone in _spine:
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = step * pose.basis
		skeleton.set_bone_global_pose(bone, pose)


## How a bone is turned in skeleton space at a time in a clip (see
## `_bone_position`).
func _bone_basis(bone: int, anim: Animation, tracks: Dictionary, time: float) -> Basis:
	var at := Basis.IDENTITY
	var up := bone
	while up >= 0:
		var own: Dictionary = tracks.get(up, {})
		var rotation: Quaternion = anim.rotation_track_interpolate(own[Animation.TYPE_ROTATION_3D], time) \
				if own.has(Animation.TYPE_ROTATION_3D) else skeleton.get_bone_rest(up).basis.get_rotation_quaternion()
		at = Basis(rotation) * at
		up = skeleton.get_bone_parent(up)
	return at.orthonormalized()


## While aimed, the upper body follows the gait with a lag (`aim_still_time`).
func _hold_upper_still() -> void:
	var delta := _still_delta
	_still_delta = 0.0
	var steady := ActionPose.of(actor).ads if actor != null else 0.0
	if steady <= 0.0:
		_still.clear()
		return
	var follow := 1.0 - exp(-delta / maxf(aim_still_time, 0.01))
	# The spine as it stands in the body, not on the hips: a strafe turns the
	# hips into the travel and the spine back over them, and a spine late on
	# its hips swung the chest round under the gun. Its way up is carried from
	# bone to bone, read from the skeleton once.
	var under := Quaternion.IDENTITY
	var last := -1
	for bone: int in _spine + _overlay_tracks.keys():
		var in_body := bone in _spine
		var now := skeleton.get_bone_pose_rotation(bone)
		if in_body:
			var parent := skeleton.get_bone_parent(bone)
			if parent < 0:
				under = Quaternion.IDENTITY
			elif parent != last:
				under = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
			now = under * now
		var kept: Quaternion = _still.get(bone, now)
		if kept.dot(now) < 0.0:
			kept = -kept
		kept = kept.slerp(now, follow)
		# Never trailing further than a stride's swing (`aim_still_reach`):
		# a whole crouch's lean held back unwound for a second after
		# standing, and the gun hand sat in the chest the while
		# (`tests/hold_steady_tests.gd`, crouched then aimed).
		var gap := kept.angle_to(now)
		if gap > aim_still_reach:
			kept = now.slerp(kept, aim_still_reach / gap)
		_still[bone] = kept
		var held := now.slerp(kept, steady)
		if in_body:
			skeleton.set_bone_pose_rotation(bone, (under.inverse() * held).normalized())
			under = held
			last = bone
		else:
			skeleton.set_bone_pose_rotation(bone, held)


## Turns the whole model about the actor's middle toward where it is going,
## then turns the spine back so the chest still faces the aim.
func _turn_lower() -> void:
	_turn_dead()
	if absf(twist) < 0.001 or actor == null:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var pivot := skeleton.global_transform.affine_inverse() * actor.global_position
	var turn := Transform3D(Basis(up, twist), Vector3.ZERO)
	var about := Transform3D(Basis.IDENTITY, pivot) * turn * Transform3D(Basis.IDENTITY, -pivot)
	for bone in _roots:
		skeleton.set_bone_global_pose(bone, about * skeleton.get_bone_global_pose(bone))
	if _spine.is_empty():
		return
	var back := Basis(up, -twist / _spine.size())
	for bone in _spine:
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = back * pose.basis
		skeleton.set_bone_global_pose(bone, pose)


## Standing on both feet, with nothing else moving them over the ground.
func _planted() -> bool:
	return not actor.is_dead and actor.vehicle == null and actor.airborne_time <= 0.0 and actor.slide_low <= 0.001 \
			and actor.knocked_left <= 0.0 and actor.dodge_left <= 0.0 and actor.vault_left <= 0.0 \
			and skid_weight <= 0.001 and absf(twist) < 0.05 and _emote_now()[0] == "" \
			and Vector2(actor.velocity.x, actor.velocity.z).length() < step_round_still


## Turning on the spot: the body faces the aim at once, but a planted foot
## stays where it stands on the ground. Past `step_round_from` (or once the
## turn stops, past `step_round_rest`) the feet step round one at a time,
## the one on the side turned to first.
func _advance_step_round(delta: float) -> void:
	var yaw := actor.global_rotation.y
	var turned := 0.0 if is_nan(_facing_was) else angle_difference(_facing_was, yaw)
	_facing_was = yaw
	if delta <= 0.0:
		return
	if not _planted() or absf(turned) > step_round_most * 2.0:
		# Walking off, the feet are lifted anyway: they come round with it.
		var keep := exp(-step_round_leave * delta)
		for i in 2:
			foot_behind[i] = foot_behind[i] * keep if absf(foot_behind[i]) > 0.002 else 0.0
			_foot_step[i] = -1.0
		_turn_still = 0.0
		return
	var rate := turned / delta
	_turn_rate = lerpf(_turn_rate, rate, 1.0 - exp(-12.0 * delta))
	_turn_still = _turn_still + delta if absf(rate) < 0.2 else 0.0
	var landed := -1
	for i in 2:
		if _foot_step[i] < 0.0:
			# Past what a hip can turn, a foot pivots on its ball.
			foot_behind[i] = clampf(foot_behind[i] - turned, -step_round_most, step_round_most)
			continue
		# A quick turn is stepped quicker.
		var time := step_round_time * clampf(1.0 - absf(_turn_rate) * 0.05, 0.6, 1.0)
		_foot_step[i] += delta / maxf(time, 0.01)
		# Down a little ahead of the body while it is still turning.
		var ahead := clampf(_turn_rate * step_round_lead, -0.4, 0.4)
		foot_behind[i] = lerpf(_foot_from[i], ahead, smoothstep(0.1, 0.9, _foot_step[i]))
		if _foot_step[i] >= 1.0:
			_foot_step[i] = -1.0
			landed = i
	if _foot_step[0] >= 0.0 or _foot_step[1] >= 0.0:
		return
	# After the first foot the other follows, unless it is all but there.
	var next := 1 - landed if landed >= 0 else -1
	if next < 0 or absf(foot_behind[next]) < step_round_rest:
		next = 0 if foot_behind[0] + foot_behind[1] < 0.0 else 1
		if absf(foot_behind[1 - next]) > absf(foot_behind[next]) + 0.2:
			next = 1 - next
		var from := step_round_from
		if _turn_still > step_round_settle or _attacking():
			from = step_round_rest
		if absf(foot_behind[next]) < from:
			return
	_foot_step[next] = 0.0
	_foot_from[next] = foot_behind[next]


## A blow being thrown squares the feet up under it.
func _attacking() -> bool:
	var melee := actor.get_active_weapon() as MeleeWeapon
	return melee != null and (melee.is_winding_up() or melee.swing_arc() >= 0.0)


## How high in its step round foot `i` is (0..1, less for a small step): off
## the ground and back onto it without a jerk.
func _step_arc(i: int) -> float:
	if _foot_step[i] < 0.0:
		return 0.0
	var up := sin(clampf(_foot_step[i], 0.0, 1.0) * PI)
	return pow(up, 1.5) * clampf(absf(_foot_from[i]) / 0.8, 0.35, 1.0)


## The feet left behind by a turn (`foot_behind`): each leg turned back to
## where its foot stands, the hips between the feet and the chest, and a
## stepping foot lifted. The chest, the arms and the aim do not move.
func _step_round_pose() -> void:
	if actor == null or _lead.size() != 3 or _trail.size() != 3 \
			or (foot_behind[0] == 0.0 and foot_behind[1] == 0.0 and _foot_step[0] < 0.0 and _foot_step[1] < 0.0):
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	var meter := 1.0 / skeleton.global_basis.get_scale().y
	var pivot := skeleton.global_transform.affine_inverse() * actor.global_position
	var to_pivot := Transform3D(Basis.IDENTITY, -pivot)
	var feet: Array[Transform3D] = [skeleton.get_bone_global_pose(_lead[2]), skeleton.get_bone_global_pose(_trail[2])]
	var hips := (foot_behind[0] + foot_behind[1]) * 0.5 * step_round_hips
	var about := Transform3D(Basis(up, hips), pivot) * to_pivot
	# Off the foot stepping, onto the one standing.
	about = about.translated((right * (_step_arc(0) - _step_arc(1)) * step_round_shift \
			- up * maxf(_step_arc(0), _step_arc(1)) * step_round_sink) * meter)
	for bone in _roots:
		skeleton.set_bone_global_pose(bone, about * skeleton.get_bone_global_pose(bone))
	for bone in _spine:
		var pose := skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(up, -hips / _spine.size()) * pose.basis
		skeleton.set_bone_global_pose(bone, pose)
	var legs := [_lead, _trail]
	for i in 2:
		var leg: Array[int] = legs[i]
		var goal := Transform3D(Basis(up, foot_behind[i]), pivot) * to_pivot * feet[i]
		if _foot_step[i] >= 0.0:
			var lift := _step_arc(i)
			goal.origin += up * step_round_lift * meter * lift
			goal.basis = Basis(Basis(up, foot_behind[i]) * right, -step_round_toe * lift) * goal.basis
		# The thigh turns out or in with its foot, so the knee points over
		# the toes and the shin is not wrung.
		var thigh := skeleton.get_bone_global_pose(leg[0])
		thigh.basis = Basis(up, (foot_behind[i] - hips) * 0.8) * thigh.basis
		skeleton.set_bone_global_pose(leg[0], thigh)
		# A standing leg is all but straight: which way its knee bends as the
		# foot comes up has to be said, or it swung round in one frame.
		var over := Basis(up, foot_behind[i] * 0.8 + hips * 0.2) * to_skeleton * Vector3.FORWARD
		var knee := skeleton.get_bone_global_pose(leg[1]).origin - thigh.origin
		var line := (goal.origin - thigh.origin).normalized()
		_reach(leg, goal.origin, knee - line * line.dot(knee) + over * _leg_length(leg) * lerpf(0.06, 0.15, smoothstep(0.0, 0.3, _step_arc(i))))
		skeleton.set_bone_global_pose(leg[2], goal)


## One foot's hold on the ground (`_plant_feet`).
class Plant extends RefCounted:
	var down := false
	## Where the ball of the foot stands, in the world.
	var at := Vector3.ZERO
	## How far the foot is shown from where the pose has it, along the ground.
	var off := Vector3.ZERO
	## How fast `off` changes (m/s): a foot let go carries on from standing
	## still, rather than being at the pose's speed at once.
	var pull := Vector3.ZERO
	## How far along the step back to the pose is (0..1), how far it had to
	## go, and how high it is lifted for it now.
	var step := 1.0
	var far := 0.0
	## How far ahead of the pose it lands, seconds of the travel.
	var lead := 0.0
	var lift := 0.0
	## How long the pose has had it on the ground, seconds.
	var low_for := 0.0
	## True while the pose only carries the foot along on the ground, so the
	## step has to be made for it.
	var dragged := false
	## How far the heel is up over the ball (radians, `_stand_on`), and
	## whether the leg is at the end of its reach.
	var heel := 0.0
	var spent := false
	## Where the pose had the ball last frame, in the world, and its pace.
	var was := Vector3.INF
	var pace := Vector3.ZERO

	func let_go(low: bool) -> void:
		down = false
		dragged = low
		far = off.length()
		# Where the hold hardly moved the foot, its clip lifts it as keyed.
		pull = -pace * clampf(far / 0.2, 0.0, 1.0)
		step = 0.0


func _can_plant() -> bool:
	return plant_fine and not actor.is_dead and actor.vehicle == null and actor.airborne_time <= 0.0 \
			and actor.slide_low <= 0.001 and actor.knocked_left <= 0.0 and actor.dodge_left <= 0.0 \
			and actor.vault_left <= 0.0 and skid_weight <= 0.001 and legs_owned <= 0.001 and clip_legs <= 0.001 \
			and not kneeling() and _emote_now()[0] == ""


## Holds each foot that is down where it came down (see `plant_low`).
func _plant_feet() -> void:
	var delta := _plant_delta
	_plant_delta = 0.0
	if actor == null or _lead.size() != 3 or _trail.size() != 3 or _toes.size() != 2 or _toes[0] < 0 or _toes[1] < 0:
		return
	# Shown running where it stands (its place held, or its states late), a
	# body goes nowhere for its feet to be left behind.
	var here := actor.global_position
	var speed := Vector2(actor.velocity.x, actor.velocity.z).length()
	var went := Vector2(here.x - _plant_here.x, here.z - _plant_here.z).length()
	if delta > 0.0:
		_plant_here = here
		_plant_stuck = _plant_stuck + delta if speed > move_threshold and went < speed * delta * 0.25 else 0.0
	var holds := _can_plant() and _plant_stuck < 0.1
	if not holds and _plants[0].off == Vector3.ZERO and _plants[1].off == Vector3.ZERO:
		for plant in _plants:
			plant.down = false
			plant.was = Vector3.INF
		return
	var to_world := skeleton.global_transform
	var legs := [_lead, _trail]
	var balls: Array[Vector3] = []
	var over: Array[float] = []
	for i in 2:
		balls.append(to_world * skeleton.get_bone_global_pose(_toes[i]).origin)
		# Its lowest point, heel or ball, over where that is standing flat.
		var heel: int = legs[i][2]
		over.append(minf(balls[i].y - (to_world * skeleton.get_bone_global_rest(_toes[i]).origin).y,
				(to_world * skeleton.get_bone_global_pose(heel).origin).y - (to_world * skeleton.get_bone_global_rest(heel).origin).y))
	# A stance whose feet stand a little over the floor (a gun's stand, on
	# the old bodies' wide legs) still stands on them.
	var still := Vector2(actor.velocity.x, actor.velocity.z).length() < 0.05
	if still and _plants[0].pace.length() < 0.05 and _plants[1].pace.length() < 0.05:
		# Eased: found all at once as a stop came to rest, it threw both feet.
		_plant_level = move_toward(_plant_level, clampf(minf(over[0], over[1]), 0.0, 0.06), 0.25 * delta)
	elif not still:
		_plant_level = move_toward(_plant_level, 0.0, 0.12 * delta)
	over[0] -= _plant_level
	over[1] -= _plant_level
	if delta > 0.0:
		var carried := actor.get_platform_velocity() * delta
		for i in 2:
			_advance_plant(i, balls[i], over[i], over[1 - i], carried, holds, delta)
	for i in 2:
		var plant := _plants[i]
		if plant.off == Vector3.ZERO and plant.lift <= 0.0 and plant.heel <= 0.0:
			continue
		var shift := to_world.basis.inverse() * (plant.off + Vector3.UP * maxf(plant.lift - maxf(over[i], 0.0), 0.0))
		_stand_on(legs[i], _toes[i], shift, plant, delta)


func _advance_plant(i: int, ball: Vector3, over: float, beside: float, carried: Vector3, holds: bool, delta: float) -> void:
	var plant := _plants[i]
	var other := _plants[1 - i]
	var moved := ball - plant.was if plant.was != Vector3.INF else Vector3.ZERO
	plant.was = ball
	if not holds or moved.length() > 1.0:
		# In the air, rolling, or put somewhere else: the pose has the feet.
		plant.down = false
		plant.step = 1.0
		plant.lift = 0.0
		plant.pull = Vector3.ZERO
		plant.off = plant.off * exp(-20.0 * delta) if moved.length() <= 1.0 and plant.off.length() > 0.004 else Vector3.ZERO
		return
	plant.pace = Vector3(moved.x, 0.0, moved.z) / delta
	plant.low_for = plant.low_for + delta if over < plant_low * 1.5 else 0.0
	if plant.down:
		plant.at += carried
		plant.off = Vector3(plant.at.x - ball.x, 0.0, plant.at.z - ball.z)
		var behind := plant.off.length()
		var spare := other.down and behind >= other.off.length()
		var lifting := over > plant_high or (over > plant_low and moved.y > 0.004 and (not other.down or over > beside + 0.01))
		if lifting or _foot_step[i] >= 0.0 or behind > plant_most or plant.spent \
				or (spare and behind > (plant_soft if plant.pace.length() > 0.05 else plant_rest)):
			plant.let_go(not lifting)
			var speed := Vector2(actor.velocity.x, actor.velocity.z).length()
			plant.lead = clampf((behind - plant_soft * 0.7) * plant_ahead, 0.0, plant_ahead_most) / speed if speed > 1.0 else 0.0
		else:
			plant.lift = 0.0
			return
	plant.step = minf(plant.step + delta / plant_step_time, 1.0)
	var going := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
	var goal := going * plant.lead
	# The body pulling up, the foot never swings back the way it came.
	var along := plant.pace.normalized()
	plant.pull += along * maxf(-plant.pace.length() - plant.pull.dot(along), 0.0)
	# A critically damped spring, stepped exactly so a long frame is safe.
	var gap := plant.off - goal
	var push := (plant.pull + gap * plant_pull) * delta
	var fade := exp(-plant_pull * delta)
	plant.off = goal + (gap + push) * fade
	plant.pull = (plant.pull - push * plant_pull) * fade
	plant.lift = sin(plant.step * PI) * plant_step_lift * clampf(plant.far / 0.2, 0.3, 1.0) if plant.dragged else 0.0
	# A foot its clip lifted is down as soon as the clip has it down.
	if plant.step >= (1.0 if plant.dragged else 0.6):
		plant.lift = 0.0
		# Brushing the ground on its way past the body (one run fading into
		# another) is not coming down: held, it was torn loose a frame later.
		var swung := plant.pace.length() > maxf(going.length() * plant_swung, plant_pace)
		if _foot_step[i] < 0.0 and not swung and (plant.low_for > plant_wait or (over < plant_low and (plant.dragged or plant.pace.length() < plant_pace))):
			plant.down = true
			plant.dragged = false
			plant.at = ball + plant.off


## Moves a [thigh, shin, foot] leg's foot by `shift` (skeleton space), the
## knee bending as it did. Further than the leg reaches (or than the pose had
## it), the heel comes up over the ball of the foot, as a trailing foot's does.
func _stand_on(leg: Array[int], toe: int, shift: Vector3, plant: Plant, delta: float) -> void:
	var foot := skeleton.get_bone_global_pose(leg[2])
	var hip := skeleton.get_bone_global_pose(leg[0]).origin
	var most := maxf(_leg_length(leg) * settle_reach, hip.distance_to(foot.origin))
	var ball := skeleton.get_bone_global_pose(toe).origin + shift
	foot.origin += shift
	var up := (skeleton.global_basis.inverse() * Vector3.UP).normalized()
	var sole := ball - foot.origin
	var ahead := (skeleton.global_basis.inverse() * actor.global_basis * Basis(Vector3.UP, twist + _legs_face) * Vector3.FORWARD).normalized()
	var side := up.cross(ahead).normalized()
	var want := _heel_up(hip, ball, sole, side, most)
	plant.spent = want > plant_heel * 0.9
	if want > 0.0 and not plant.down:
		# The step was already as long as the leg: no further ahead.
		plant.lead = 0.0
	plant.heel = move_toward(plant.heel, want, plant_heel_rate * delta)
	if plant.heel > 0.0:
		var roll := Basis(side, plant.heel)
		foot = Transform3D(roll * foot.basis, ball - roll * sole)
	if hip.distance_to(foot.origin) > most:
		foot.origin = hip + (foot.origin - hip).normalized() * most
	# A leg the pose has all but straight says little about which way its
	# knee bends: then it bends ahead, over the toes.
	var knee := skeleton.get_bone_global_pose(leg[1]).origin - hip
	var line := (skeleton.get_bone_global_pose(leg[2]).origin - hip).normalized()
	var bow := knee - line * line.dot(knee)
	bow += Basis(up, foot_behind[0 if leg == _lead else 1] * 0.8) * ahead * _leg_length(leg) * 0.12 * clampf(shift.length() * skeleton.global_basis.get_scale().y / 0.25, 0.0, 1.0)
	_reach(leg, foot.origin, bow)
	skeleton.set_bone_global_pose(leg[2], foot)


## How far (radians about `side`) the heel has to come up over the ball of the
## foot, standing at `ball`, for an ankle `sole` short of it to be within
## `most` of the hip.
func _heel_up(hip: Vector3, ball: Vector3, sole: Vector3, side: Vector3, most: float) -> float:
	if hip.distance_to(ball - sole) <= most:
		return 0.0
	var want := 0.0
	var low := 0.0
	var high := plant_heel
	for pass_ in 6:
		want = (low + high) * 0.5
		if hip.distance_to(ball - Basis(side, want) * sole) > most:
			low = want
		else:
			high = want
	return want


## The ground under one foot (`_fit_feet`), in the world.
class Footing extends RefCounted:
	## A point of it, and the way it faces.
	var at := Vector3.INF
	var up := Vector3.UP
	## The way the foot is shown lying, and how far above the ground: what is
	## left of the last step's edge that passed under it.
	var lies := Vector3.UP
	var over := 0.0
	## Where the ball of the foot was posed last.
	var ball := Vector3.ZERO

	func height(x: float, z: float) -> float:
		return at.y - (up.x * (x - at.x) + up.z * (z - at.z)) / up.y


## What a foot over `place` stands on: [point, way it faces], or the body's
## own floor (at `floor_y`) where there is nothing near it to stand on, up to
## `above` m over that floor.
func _ground_at(space: PhysicsDirectSpaceState3D, place: Vector3, floor_y: float, above: float) -> Array:
	if _fit_query == null:
		_fit_query = PhysicsRayQueryParameters3D.new()
		_fit_query.collision_mask = Actor.LAYER_WORLD
	_fit_query.from = Vector3(place.x, floor_y + above, place.z)
	_fit_query.to = Vector3(place.x, floor_y - fit_most, place.z)
	var hit := space.intersect_ray(_fit_query)
	if hit.is_empty() or (hit["normal"] as Vector3).y < cos(fit_steep):
		return [Vector3(place.x, floor_y, place.z), Vector3.UP]
	return [hit["position"], hit["normal"]]


## True while the feet are on the ground, whatever they do there, or no
## longer off it than `most_air` seconds.
func _can_fit(most_air := 0.0) -> bool:
	return not actor.is_dead and actor.vehicle == null and actor.airborne_time <= most_air and actor.slide_low <= 0.001 \
			and actor.knocked_left <= 0.0 and actor.dodge_left <= 0.0 and actor.vault_left <= 0.0 and legs_owned <= 0.5


## Stands the feet on the ground under them (see `fit_most`).
func _fit_feet() -> void:
	var delta := _fit_delta
	_fit_delta = 0.0
	if actor == null or _lead.size() != 3 or _trail.size() != 3 or _toes.size() != 2 or _toes[0] < 0 or _toes[1] < 0:
		return
	if not fit_fine:
		_fit_was_fine = false
		return
	var stands := _can_fit()
	# A jump lets go of the ground at once: held to it, the hips were drawn
	# down after the feet and the push-off never straightened the knees.
	var leapt := actor.airborne_time > 0.0 and actor.velocity.y > 1.0
	_fit_weight = move_toward(_fit_weight, 1.0 if stands else 0.0, (fit_land_rate if stands or leapt else fit_leave_rate) * delta)
	if not _fit_was_fine:
		# Come into view: as it stands, not easing into it.
		_fit_weight = 1.0 if stands else 0.0
	# Hopping down a flight or off a curb the feet only keep out of the ground.
	var hops := _can_fit(fit_hop) and not leapt
	if _fit_weight <= 0.0 and not hops:
		_fit_was_fine = false
		return
	var to_world := skeleton.global_transform
	var meter := to_world.basis.get_scale().y
	var floor_y := actor.global_position.y
	var running := clampf(Vector2(actor.velocity.x, actor.velocity.z).length() / 3.0, 0.0, 1.0)
	var above := lerpf(fit_most, fit_most_run, running)
	var space := actor.get_world_3d().direct_space_state
	var legs := [_lead, _trail]
	var goals: Array[Transform3D] = []
	var downs: Array[float] = []
	var drop := 0.0
	var moved := absf(_fit_hips) > 0.001
	for i in 2:
		var foot := to_world * skeleton.get_bone_global_pose(legs[i][2])
		var ball := to_world * skeleton.get_bone_global_pose(_toes[i]).origin
		var lifted := minf(ball.y - (to_world * skeleton.get_bone_global_rest(_toes[i]).origin).y,
				foot.origin.y - (to_world * skeleton.get_bone_global_rest(legs[i][2]).origin).y) - _plant_level
		# On the ball, or on the heel where that is on the higher step.
		var under := _ground_at(space, ball, floor_y, above)
		var place := ball
		var heel := _ground_at(space, foot.origin, floor_y, above)
		var footing := _footings[i]
		var fresh := footing.at == Vector3.INF or not _fit_was_fine
		var before := 0.0 if fresh else footing.height(ball.x, ball.z) + footing.over
		footing.at = under[0]
		footing.up = under[1]
		if (heel[0] as Vector3).y > footing.height(foot.origin.x, foot.origin.z) + 0.015:
			under = heel
			place = foot.origin
		footing.at = under[0]
		footing.up = under[1]
		if fresh:
			footing.over = 0.0
			footing.lies = footing.up
		else:
			# The ground stepped, not sloped, from under it: made up over a
			# moment, not at once.
			footing.over = clampf(before - footing.height(ball.x, ball.z), -fit_most * 2.0, fit_most * 2.0)
			footing.over *= exp(-(fit_up_rate if footing.over < 0.0 else fit_down_rate) * delta)
			if footing.over < 0.0:
				# A foot swung quickly over the edge goes up as steeply as on.
				footing.over = minf(footing.over + Vector2(ball.x - footing.ball.x, ball.z - footing.ball.z).length() * fit_climb, 0.0)
			elif running > 0.0:
				# And comes down as steeply past one, to be on the step when it lands.
				footing.over = maxf(footing.over - Vector2(ball.x - footing.ball.x, ball.z - footing.ball.z).length() * fit_descend, 0.0)
			if footing.over > 0.0 and actor.airborne_time > fit_step_air:
				# Falling, the ground did not step down: the body left it. Kept,
				# it drew the feet up under a body dropping off a ledge until the
				# knees were at the chest.
				footing.over *= exp(-fit_let_go * delta)
			if absf(footing.over) < 0.001:
				footing.over = 0.0
			footing.lies = footing.lies.lerp(footing.up, 1.0 - exp(-fit_turn_rate * delta)).normalized()
		footing.ball = ball
		var down := 1.0 - smoothstep(0.02, fit_lifted, lifted)
		var under_foot := footing.height(place.x, place.z) + footing.over - floor_y
		var by := (under_foot - _plant_level) * _fit_weight
		# (Off the ground with none found near, there is nothing to keep out
		# of: held to the body's own height, the toes could not reach down.)
		if hops and (actor.airborne_time <= 0.0 or not is_equal_approx((under[0] as Vector3).y, floor_y)):
			by = maxf(by, (under_foot - lifted - _plant_level) * (1.0 - smoothstep(fit_hop * 0.5, fit_hop, actor.airborne_time)))
		var turn := Quaternion.IDENTITY
		if footing.lies.y < 0.99999:
			turn = Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, footing.lies), down * _fit_weight)
		moved = moved or absf(by) > 0.001 or absf(turn.w) < 0.99999
		var about := Vector3(place.x, floor_y, place.z)
		foot = Transform3D(Basis(turn), about + Vector3.UP * by) * Transform3D(Basis.IDENTITY, -about) * foot
		goals.append(foot)
		downs.append(down)
	_fit_was_fine = true
	if not moved:
		return
	var reaches: Array[float] = []
	for i in 2:
		var hip := to_world * skeleton.get_bone_global_pose(legs[i][0]).origin
		var posed := to_world * skeleton.get_bone_global_pose(legs[i][2]).origin
		var most := maxf(_leg_length(legs[i]) * settle_reach * meter, hip.distance_to(posed))
		reaches.append(most)
		var gap := hip - goals[i].origin
		var flat := Vector2(gap.x, gap.z).length()
		drop = maxf(drop, (gap.y - sqrt(maxf(most * most - flat * flat, 0.0))) * downs[i])
	drop = clampf(drop, 0.0, lerpf(fit_drop, fit_drop_run, running))
	_fit_hips = lerpf(_fit_hips, drop, 1.0 - exp(-fit_hips_rate * delta))
	if drop == 0.0 and _fit_hips < 0.001:
		_fit_hips = 0.0
	var to_skeleton := to_world.affine_inverse()
	var up := (to_skeleton.basis * Vector3.UP).normalized()
	var ahead := (to_skeleton.basis * actor.global_basis * Basis(Vector3.UP, twist + _legs_face) * Vector3.FORWARD).normalized()
	var side := up.cross(ahead).normalized()
	for bone in _roots:
		var pose := skeleton.get_bone_global_pose(bone)
		pose.origin -= up * _fit_hips / meter
		skeleton.set_bone_global_pose(bone, pose)
	for i in 2:
		var leg: Array[int] = legs[i]
		var hip := skeleton.get_bone_global_pose(leg[0]).origin
		var most := reaches[i] / meter
		var foot := to_skeleton * goals[i]
		if hip.distance_to(foot.origin) > most:
			var now := skeleton.get_bone_global_pose(leg[2])
			var sole := foot.basis * (now.affine_inverse() * skeleton.get_bone_global_pose(_toes[i]).origin)
			var ball := foot.origin + sole
			# Only a foot left behind: one reaching down ahead lands on its heel.
			var heel := _heel_up(hip, ball, sole, side, most)
			if running > 0.0 and (goals[i].origin - to_world * hip).dot(actor.velocity) > 0.0:
				heel *= 1.0 - running
			var roll := Basis(side, heel)
			foot = Transform3D(roll * foot.basis, ball - roll * sole)
			if hip.distance_to(foot.origin) > most:
				foot.origin = hip + (foot.origin - hip).normalized() * most
		var knee := skeleton.get_bone_global_pose(leg[1]).origin - hip
		var line := (skeleton.get_bone_global_pose(leg[2]).origin - hip).normalized()
		# A foot left behind by a turn on the spot has its knee over it. Only
		# as far as the leg was moved: the body rests a millimetre over the
		# ground, and a stance's knees twitched 5 degrees as that came and went.
		var moved_by := (foot.origin - skeleton.get_bone_global_pose(leg[2]).origin).length() * meter
		var bow := knee - line * line.dot(knee) + Basis(up, foot_behind[i] * 0.8) * ahead * _leg_length(leg) * 0.06 * clampf(moved_by / 0.02, 0.0, 1.0)
		_reach(leg, foot.origin, bow)
		skeleton.set_bone_global_pose(leg[2], foot)


## Turns the whole falling body (`death_turn`, eased in over
## `death_turn_time`), spine and all, so it goes down away from the shot;
## alive, the rolling body by `roll_turn`, so it rolls the way it goes,
## and a vaulting one is lifted by `vault_lift`.
func _turn_dead() -> void:
	if actor == null:
		return
	if absf(vault_lift) > 0.0001:
		var raise := skeleton.global_transform.affine_inverse().basis * (Vector3.UP * vault_lift)
		for bone in _roots:
			var pose := skeleton.get_bone_global_pose(bone)
			pose.origin += raise
			skeleton.set_bone_global_pose(bone, pose)
	var turn := roll_turn
	if actor.is_dead:
		turn = death_turn * smoothstep(0.0, 1.0, _dead_time / maxf(death_turn_time, 0.01))
	if absf(turn) < 0.001:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * actor.global_basis.orthonormalized()
	var up := (to_skeleton * Vector3.UP).normalized()
	var pivot := skeleton.global_transform.affine_inverse() * actor.global_position
	var about := Transform3D(Basis.IDENTITY, pivot) * Transform3D(Basis(up, turn), Vector3.ZERO) \
			* Transform3D(Basis.IDENTITY, -pivot)
	for bone in _roots:
		skeleton.set_bone_global_pose(bone, about * skeleton.get_bone_global_pose(bone))


func _is_under(bone: int, ancestor: int) -> bool:
	var up := skeleton.get_bone_parent(bone)
	while up >= 0:
		if up == ancestor:
			return true
		up = skeleton.get_bone_parent(up)
	return false
