class_name ActionPose
extends Node
## One actor's animation state for the weapon hand, which the body is posed
## from. First and third person differ only in where the camera is (Caleb's
## rule): both look at the same body, so `WeaponArm` and `ActorSkin` reaching
## the model's arm from this state is all there is to it. Nothing here feeds
## back into the simulation: it is read from the actor and its command, and
## only views read it. It is a child of the actor named `NODE_NAME`, made by
## the first view that asks (`ActionPose.of`), so a headless server never has
## one.
##
## Offsets are in the aim frame: the actor's facing turned by its pitch, with
## x to the actor's right, y up and z back, applied from the model's hand (or
## `Actor.HAND_REST` for melee).

const NODE_NAME := "ActionPose"

## Holding a one-handed weapon ready (standing, moving, between attacks) the
## hand is out in front, low on the right of the view, with the weapon
## standing in the fist (Caleb's references). Each model picks its hold
## (`Look.ready_hold`, the last field of `Look.MELEE_MODELS`): where the hand
## goes (an offset from `Actor.HAND_REST`, aim frame), which way the blade
## points (aim frame: x right, y up, z back), what the off hand does
## (`ready_off`) and whether the blade comes out of the little-finger side
## of the fist (a reverse grip, `ready_reversed`). A swing starts from the
## hold and eases back to it. Two-handed weapons are carried across the body instead, all but
## the katana (`Look.is_carried`)
## (`WeaponArm.carry_point`).
var ready_holds := {
	# A straight sword (or an axe): the elbow bent and the fist low in front
	# of the right hip, the point up and forward toward the foe's face and
	# leaning in a little, the empty hand up as a guard (the old upright
	# hold had the arm locked out at shoulder height, as if showing it off).
	"upright": [Vector3(-0.04, -0.03, 0.06), Vector3(-0.15, 0.8, -0.6), "guard", false],
	# A katana in both hands, the off hand under the weapon hand: the hilt
	# in front of the body's middle (as far right as the off hand can still
	# close on it), the point forward and leaning in toward the middle of
	# the view.
	"katana": [Vector3(-0.34, -0.03, -0.2), Vector3(-0.38, 1.0, -0.35), "hilt", false],
	# A knife in a reverse grip: lying flat, the point out to the right and
	# ahead, the pommel over the thumb, the empty hand up low as a guard.
	"knife": [Vector3(-0.1, 0.18, -0.2), Vector3(0.85, -0.1, -0.5), "guard", true],
}
## Where the empty hand is held as a guard beside a one-handed weapon
## (`ready_holds`): up in front of the chest, left of the middle, the elbow
## bent and down, in the actor's frame.
var off_guard := Vector3(-0.12, 1.3, -0.3)
## The weapon shoulder, in the actor's frame like `Actor.HAND_REST`: a
## thrown toy's arc turns about it.
var shoulder := Vector3(0.2, 1.45, -0.05)
## How far the weapon is in its ready hold (0..1), eased.
var held_ready := 0.0
## Where the weapon elbow points (a pole, actor frame) with the arm cocked
## for a windup and with it thrown through at the end of a swing. Both views
## blend between them by `elbow_raise`.
var elbow_cocked := Vector3(0.9, 1.6, 0.35)
var elbow_thrown := Vector3(0.6, 0.5, 0.2)
## How long the follow-through is held after the swing lands, in seconds;
## a two-hander holds it `two_hand_follow` times as long, its weight carried
## through.
var follow_hold := 0.2
var two_hand_follow := 2.0
## A two-hander's recovery keeps the follow-through for this share of it
## before hauling the weapon back up, so a heavy swing ends in its weight.
const TWO_HAND_RECOVER_HOLD := 0.35
## A one-hander keeps its follow-through for this share of the recovery,
## so a light flows back to the guard instead of snapping to it.
const ONE_HAND_RECOVER_HOLD := 0.05
## A windup keeps drawing back as it goes on, by up to this share of its
## reach and turn (`MeleeWeapon.windup_coil`), so it never freezes.
var windup_coil := 0.18
## A two-handed weapon turns the shoulders this much further: its weight
## comes from the body, not the wrist.
var two_hand_turn := 1.3
## The back strike: the hand drops back past the hip and thrusts behind,
## the shoulders turning to look back.
var arm_back := Vector3(0.12, -0.3, 0.38)
var turn_back := Vector2(-0.7, 0.1)
## A dash-strike leans the body forward (radians) as it closes in.
var dash_lean := 0.35
## The fighting stance is never still (Caleb: the stances looked stiff):
## at ready the shoulders sway side to side (`stance_sway.x`, radians of
## turn) and the chest rises and settles with the breath (`.y`), slowly
## (`stance_sway_hz`), and behind a guard half as much. View only, the same
## body in both views.
var stance_sway := Vector2(0.05, 0.02)
var stance_sway_hz := 0.45
## How fast (a second) the arm and shoulders settle back into the ready
## hold once a cut is over (a windup, a guard or a swing follow faster).
var settle_rate := 9.0
var _last_cut := Basis.IDENTITY
var _cut_hold := 0.0
var guard_sway_share := 0.5
## Who is winning a duel is read off the body, never off a bar (DESIGN.md
## "A broken guard is shown on the body"): `worn` is how tired a fighter
## looks with a melee weapon or the fists up, 0 while more than `worn_from`
## of the stamina is left and 1 at `worn_full` (`Actor.stamina_share`),
## eased at `worn_rate` a second so each guarded blow is seen to land on it.
## Worn, the hands holding the guard sink by `sag_drop` (aim frame) and the
## blade's point droops by `sag_tip` (radians; `sag_tip_two` of it in two
## hands, so the off hand keeps the haft). A one-handed blade also goes
## `sag_aside` out to its own side, or a high guard would sink right in
## front of the eyes. Between blows, `sag_ready` of
## that; through a blow, none, so every windup looks as it always does. The
## chest slumps and heaves (`pant`: radians held forward, radians of each
## breath), quicker the more worn (`pant_hz`, breaths a second fresh and
## spent). View only: a sagging guard stops exactly what a high one does.
var worn_from := 0.85
var worn_full := 0.1
var worn_rate := 3.0
var sag_drop := Vector3(0.0, -0.15, 0.03)
var sag_tip := 0.45
var sag_tip_two := 0.45
var sag_aside := 0.12
var sag_ready := 0.6
var sag_rate := 9.0
var sag_clear_rate := 30.0
var pant_amount := Vector2(0.07, 0.05)
var pant_hz := Vector2(0.5, 1.1)
var worn := 0.0
## How far the hands are sunk now (`worn`, by what they are doing), eased.
var sag := 0.0
var _pant_phase := 0.0
## Thrown off balance (`Actor.stagger_left`: a parried swing, a broken
## guard, an interrupt): the weapon hand is knocked out wide and back
## (`reel_reach`, in the arm's offset frame) and the chest twists away and
## rocks back (`reel_turn`), opening the body for the riposte. It comes in
## at `reel_in` a second and eases out over the stagger's last `reel_ease`
## seconds. View only, the same body in both views.
var reel_reach := Vector3(0.38, 0.24, 0.42)
var reel_turn := Vector2(0.45, 0.4)
var reel_in := 14.0
var reel_ease := 0.2
## How far into the reel the body is shown (0 to 1).
var reel := 0.0
## Footwork (Caleb's ask: melee with good footwork): how far the feet move
## the body along its facing, in metres, under the fighting stance
## (`Locomotion._fight_pose`): the weight settles back through a windup
## (`step_windup`), the lead foot drives in with the strike (`step_light`,
## `step_heavy`, held into the recovery and eased back), a guard sits back
## a little (`step_guard`) and a reel steps the trailing foot back
## (`step_reel`). Followed on a spring (`step_rate`). View only.
var step_windup := -0.06
var step_light := 0.16
var step_heavy := 0.24
var step_guard := -0.04
var step_reel := -0.22
var step_rate := 16.0
## Each technique's footwork (Caleb's ask: each weapon moves the body its
## own way), [windup, strike, rate] as multiples of the steps above: a
## knife's steps are short and quick, a one-handed axe settles back further
## to chop, a hammer hauls the weight right back and drives a long step in
## slowly, a spear lunges the furthest, a katana steps in a touch more than
## a sword. View only.
var technique_steps := {
	"slash": [1.0, 1.0, 1.0],
	"chop": [1.3, 1.15, 0.9],
	"knife": [0.5, 0.7, 1.4],
	"stab": [0.8, 1.1, 1.3],
	"chop2": [1.8, 1.3, 0.7],
	"thrust2": [1.0, 1.5, 1.0],
	"cut": [1.1, 1.15, 1.0],
}
var footwork := 0.0
## Blades meet at one point (Caleb's call, so a guarded strike reads
## clean): a strike met by a guard sets `bind` on both fighters, and for
## `BIND_TIME` each blade turns in the fist to point at `bind_at`
## (`bind_turn`, `WeaponArm.hold_weapon`) and the arm is pulled so the point
## `bind_share` up it lands there, then lets go. View only.
const BIND_TIME := 0.16
var bind_share := 0.7
var bind_at := Vector3.ZERO
var bind_left := 0.0
## How far the blade is turned onto `bind_at`: in fast, out slower.
var bind_turn := 0.0
var bind_turn_in := 30.0
var bind_turn_out := 7.0
var _bind_fix := Vector3.ZERO
## Each weapon fights its own way (Caleb's call: every attack and guard
## matches how the weapon is really used). A technique (`technique`, picked
## from the swing style, the hold and whether it is two-handed) is a table
## of keys in the aim frame, for each side a swing comes from
## (`MeleeWeapon.Dir`) and, where it has one, "heavy" (the heavy from the
## middle stance):
##   "swings"  three keys each, the windup, the moment of contact and the
##             end of the follow-through, each [hand, blade]: the weapon
##             hand as an offset from `Actor.HAND_REST` and the way the
##             blade (or head, or point) goes from the fist. The hand passes
##             through the contact key on a curve and the blade turns
##             through it, its edge leading the way it turns, so a cut
##             sweeps out in front of the body, in view from the eyes.
##   "turns"   the shoulder turn and lean (x toward the actor's left, y
##             backward) at the windup and at the end, the hips driving it.
##             A technique may give a string's ending a swing of its own,
##             "opener" or "finish" (`MeleeWeapon.ending`); without one the
##             opener is a side heavy and the finish the middle one.
##   "guards"  for each side a guard covers, [hand, blade, edge]: the
##             weapon held across that side in front of the body, where
##             the eyes see it.
##   "both"    true when both hands stay on the handle (the katana's cuts;
##             a two-handed weapon's off hand follows its haft anyway).
## The techniques:
##   "slash"   a one-handed sword: diagonal forehand and backhand cuts from
##             the shoulder through the line to the far hip, a vertical cut
##             from over the head, and a heavy lunging thrust.
##   "chop"    a one-handed axe: raised high behind the shoulder and brought
##             down through a steep diagonal, the head leading.
##   "knife"   a knife in a reverse grip, the point out of the little
##             finger's side: a hook with the blade hung under the fist, a
##             backhand stab, a stab down, and a lunging one for the heavy.
##   "stab"    any other one-handed thrust: straight in from the hip.
##   "chop2"   a two-handed hammer: hauled up over the shoulder with both
##             hands and brought down through the body.
##   "thrust2" a spear: rear hand at the hip driving the point straight
##             out along the aim, the front hand guiding the shaft.
##   "cut"     the katana's kenjutsu cuts in both hands (the off hand under
##             the weapon hand: the left hand drives, the right steers):
##             RIGHT kesa-giri from hasso by the right shoulder down to the
##             left hip, LEFT gyaku-kesa, the mirror, OVERHEAD shomen from
##             jodan down the middle, stopped at the chest, and "heavy" a
##             tsuki from the middle stance.
const D_OVERHEAD := MeleeWeapon.Dir.OVERHEAD
const D_LEFT := MeleeWeapon.Dir.LEFT
const D_RIGHT := MeleeWeapon.Dir.RIGHT
var techniques := {
	"slash": {
		"swings": {
			D_RIGHT: [
				[Vector3(0.0, 0.38, 0.22), Vector3(0.35, 0.65, 0.68)],
				[Vector3(-0.27, 0.06, -0.3), Vector3(-0.6, 0.2, -0.78)],
				[Vector3(-0.5, -0.24, -0.02), Vector3(-0.75, -0.5, 0.42)],
			],
			D_LEFT: [
				[Vector3(-0.42, 0.3, 0.12), Vector3(-0.45, 0.6, 0.66)],
				[Vector3(-0.17, 0.06, -0.3), Vector3(0.6, 0.2, -0.78)],
				[Vector3(0.12, -0.2, -0.05), Vector3(0.8, -0.45, 0.4)],
			],
			D_OVERHEAD: [
				[Vector3(-0.12, 0.55, 0.15), Vector3(0.05, 0.45, 0.89)],
				[Vector3(-0.2, 0.16, -0.34), Vector3(0.0, 0.3, -0.95)],
				[Vector3(-0.22, -0.2, -0.22), Vector3(0.0, -0.55, -0.83)],
			],
			"heavy": [
				[Vector3(0.02, -0.02, 0.24), Vector3(-0.08, 0.12, -0.99)],
				[Vector3(-0.2, 0.14, -0.4), Vector3(-0.02, 0.04, -1.0)],
				[Vector3(-0.22, 0.14, -0.44), Vector3(0.0, 0.0, -1.0)],
			],
		},
		"turns": {
			D_RIGHT: [Vector2(-0.55, 0.05), Vector2(0.6, -0.16)],
			D_LEFT: [Vector2(0.55, 0.05), Vector2(-0.6, -0.16)],
			D_OVERHEAD: [Vector2(-0.1, 0.2), Vector2(0.05, -0.36)],
			"heavy": [Vector2(-0.35, 0.05), Vector2(0.15, -0.35)],
		},
		"guards": {
			D_RIGHT: [Vector3(-0.1, 0.16, -0.16), Vector3(0.12, 1.0, -0.2), Vector3.RIGHT],
			D_LEFT: [Vector3(-0.46, 0.16, -0.12), Vector3(-0.25, 1.0, -0.15), Vector3.LEFT],
			D_OVERHEAD: [Vector3(-0.02, 0.48, -0.08), Vector3(-1.0, 0.18, -0.25), Vector3.UP],
		},
	},
	"chop": {
		"swings": {
			D_RIGHT: [
				[Vector3(0.04, 0.48, 0.2), Vector3(0.3, 0.55, 0.78)],
				[Vector3(-0.25, 0.06, -0.33), Vector3(-0.45, 0.35, -0.82)],
				[Vector3(-0.45, -0.3, -0.05), Vector3(-0.55, -0.7, 0.45)],
			],
			D_LEFT: [
				[Vector3(-0.4, 0.42, 0.15), Vector3(-0.35, 0.55, 0.76)],
				[Vector3(-0.16, 0.06, -0.33), Vector3(0.45, 0.35, -0.82)],
				[Vector3(0.12, -0.28, -0.05), Vector3(0.55, -0.7, 0.45)],
			],
			D_OVERHEAD: [
				[Vector3(-0.08, 0.6, 0.2), Vector3(0.05, 0.35, 0.94)],
				[Vector3(-0.2, 0.12, -0.36), Vector3(0.0, 0.4, -0.92)],
				[Vector3(-0.22, -0.3, -0.18), Vector3(0.0, -0.75, -0.66)],
			],
			# Brought down over the guard and hauled back in on the beard.
			"finish": [
				[Vector3(-0.06, 0.62, 0.22), Vector3(0.08, 0.35, 0.93)],
				[Vector3(-0.2, 0.2, -0.42), Vector3(0.0, 0.3, -0.95)],
				[Vector3(-0.12, -0.22, 0.04), Vector3(-0.05, -0.1, -0.99)],
			],
		},
		"turns": {
			D_RIGHT: [Vector2(-0.55, 0.2), Vector2(0.55, -0.32)],
			D_LEFT: [Vector2(0.5, 0.2), Vector2(-0.55, -0.32)],
			D_OVERHEAD: [Vector2(-0.1, 0.3), Vector2(0.05, -0.48)],
			"finish": [Vector2(-0.15, 0.3), Vector2(-0.4, -0.1)],
		},
		"guards": {
			D_RIGHT: [Vector3(-0.1, 0.16, -0.16), Vector3(0.1, 1.0, -0.2), Vector3.RIGHT],
			D_LEFT: [Vector3(-0.46, 0.16, -0.12), Vector3(-0.2, 1.0, -0.2), Vector3.LEFT],
			D_OVERHEAD: [Vector3(-0.02, 0.48, -0.08), Vector3(-1.0, 0.15, -0.2), Vector3.UP],
		},
	},
	"knife": {
		"swings": {
			D_RIGHT: [
				[Vector3(0.0, 0.26, 0.08), Vector3(0.5, -0.8, -0.3)],
				[Vector3(-0.24, 0.12, -0.32), Vector3(0.25, -0.9, -0.35)],
				[Vector3(-0.44, -0.04, -0.14), Vector3(0.3, -0.8, -0.5)],
			],
			D_LEFT: [
				[Vector3(-0.4, 0.24, 0.02), Vector3(0.35, -0.3, -0.9)],
				[Vector3(-0.16, 0.12, -0.34), Vector3(0.8, -0.25, -0.55)],
				[Vector3(0.08, -0.02, -0.16), Vector3(0.9, -0.3, 0.3)],
			],
			D_OVERHEAD: [
				[Vector3(-0.1, 0.4, 0.06), Vector3(0.05, -0.2, -0.98)],
				[Vector3(-0.12, 0.14, -0.36), Vector3(0.0, -0.85, -0.5)],
				[Vector3(-0.12, -0.06, -0.26), Vector3(0.0, -1.0, -0.05)],
			],
			"heavy": [
				[Vector3(0.0, 0.3, 0.12), Vector3(0.1, -0.2, -0.97)],
				[Vector3(-0.18, 0.2, -0.4), Vector3(0.0, -0.7, -0.7)],
				[Vector3(-0.2, 0.02, -0.44), Vector3(0.0, -0.95, -0.3)],
			],
		},
		"turns": {
			D_RIGHT: [Vector2(-0.4, 0.0), Vector2(0.45, -0.14)],
			D_LEFT: [Vector2(0.4, 0.0), Vector2(-0.45, -0.14)],
			D_OVERHEAD: [Vector2(-0.15, 0.12), Vector2(0.1, -0.34)],
			"heavy": [Vector2(-0.6, 0.08), Vector2(0.5, -0.24)],
		},
		"guards": {
			# Short: the forearm stood up on that side in front of the face
			# with the blade hung before it, to catch and turn a blow.
			D_RIGHT: [Vector3(-0.12, 0.3, -0.22), Vector3(0.3, -0.85, -0.4), Vector3.RIGHT],
			D_LEFT: [Vector3(-0.44, 0.3, -0.2), Vector3(-0.1, -0.85, -0.5), Vector3.LEFT],
			D_OVERHEAD: [Vector3(-0.18, 0.48, -0.18), Vector3(0.85, -0.2, -0.45), Vector3.UP],
		},
	},
	"stab": {
		# Driven straight in at the ribs from the hip, a short lunge.
		"swings": {
			D_RIGHT: [
				[Vector3(0.04, -0.04, 0.2), Vector3(-0.15, 0.05, -0.99)],
				[Vector3(-0.18, 0.08, -0.4), Vector3(-0.1, 0.05, -0.99)],
				[Vector3(-0.2, 0.08, -0.44), Vector3(-0.08, 0.04, -1.0)],
			],
			D_LEFT: [
				[Vector3(-0.1, -0.04, 0.18), Vector3(0.1, 0.05, -0.99)],
				[Vector3(-0.22, 0.08, -0.4), Vector3(0.05, 0.05, -0.99)],
				[Vector3(-0.24, 0.08, -0.44), Vector3(0.04, 0.04, -1.0)],
			],
			D_OVERHEAD: [
				[Vector3(0.0, -0.04, 0.2), Vector3(-0.05, 0.1, -0.99)],
				[Vector3(-0.2, 0.1, -0.4), Vector3(0.0, 0.05, -1.0)],
				[Vector3(-0.22, 0.1, -0.44), Vector3(0.0, 0.03, -1.0)],
			],
		},
		"turns": {
			D_RIGHT: [Vector2(-0.4, 0.05), Vector2(0.35, -0.38)],
			D_LEFT: [Vector2(-0.25, 0.05), Vector2(0.4, -0.38)],
			D_OVERHEAD: [Vector2(-0.35, 0.05), Vector2(0.3, -0.38)],
		},
	},
	"chop2": {
		"swings": {
			D_RIGHT: [
				[Vector3(-0.04, 0.42, -0.02), Vector3(0.3, 0.6, 0.74)],
				[Vector3(-0.34, 0.04, -0.3), Vector3(-0.35, 0.3, -0.89)],
				[Vector3(-0.42, -0.32, -0.24), Vector3(-0.5, -0.75, -0.43)],
			],
			D_LEFT: [
				[Vector3(-0.5, 0.38, -0.02), Vector3(-0.4, 0.6, 0.69)],
				[Vector3(-0.3, 0.04, -0.3), Vector3(0.35, 0.3, -0.89)],
				[Vector3(-0.06, -0.32, -0.24), Vector3(0.5, -0.75, -0.43)],
			],
			D_OVERHEAD: [
				[Vector3(-0.26, 0.6, -0.04), Vector3(0.0, 0.35, 0.94)],
				[Vector3(-0.32, 0.1, -0.36), Vector3(0.0, 0.3, -0.95)],
				[Vector3(-0.3, -0.34, -0.3), Vector3(0.0, -0.8, -0.6)],
			],
		},
		"turns": {
			D_RIGHT: [Vector2(-0.5, 0.2), Vector2(0.45, -0.32)],
			D_LEFT: [Vector2(0.45, 0.2), Vector2(-0.5, -0.32)],
			D_OVERHEAD: [Vector2(-0.05, 0.38), Vector2(0.0, -0.55)],
		},
		"guards": {
			# The haft held up across the side, both hands on it.
			D_RIGHT: [Vector3(-0.14, 0.12, -0.18), Vector3(0.18, 1.0, -0.12), Vector3.RIGHT],
			D_LEFT: [Vector3(-0.42, 0.12, -0.12), Vector3(-0.25, 1.0, -0.1), Vector3.LEFT],
			D_OVERHEAD: [Vector3(-0.08, 0.4, -0.22), Vector3(-1.0, 0.12, -0.15), Vector3.UP],
		},
	},
	"thrust2": {
		"swings": {
			D_RIGHT: [
				[Vector3(0.06, -0.06, 0.26), Vector3(-0.28, 0.12, -0.95)],
				[Vector3(-0.14, 0.04, -0.3), Vector3(-0.15, 0.05, -0.99)],
				[Vector3(-0.18, 0.04, -0.4), Vector3(-0.1, 0.02, -0.99)],
			],
			D_LEFT: [
				[Vector3(-0.18, -0.06, 0.22), Vector3(0.28, 0.12, -0.95)],
				[Vector3(-0.24, 0.04, -0.3), Vector3(0.12, 0.05, -0.99)],
				[Vector3(-0.27, 0.04, -0.4), Vector3(0.08, 0.02, -0.99)],
			],
			D_OVERHEAD: [
				[Vector3(-0.04, 0.32, 0.22), Vector3(0.0, -0.12, -0.99)],
				[Vector3(-0.18, 0.28, -0.3), Vector3(0.0, -0.18, -0.98)],
				[Vector3(-0.2, 0.24, -0.42), Vector3(0.0, -0.2, -0.98)],
			],
			"heavy": [
				[Vector3(0.06, -0.1, 0.34), Vector3(-0.05, 0.1, -0.99)],
				[Vector3(-0.18, 0.04, -0.44), Vector3(0.0, 0.03, -1.0)],
				[Vector3(-0.2, 0.04, -0.5), Vector3(0.0, 0.0, -1.0)],
			],
		},
		"turns": {
			D_RIGHT: [Vector2(-0.4, 0.05), Vector2(0.35, -0.2)],
			D_LEFT: [Vector2(-0.2, 0.05), Vector2(0.42, -0.2)],
			D_OVERHEAD: [Vector2(-0.3, 0.1), Vector2(0.28, -0.26)],
			"heavy": [Vector2(-0.5, 0.1), Vector2(0.45, -0.42)],
		},
		"guards": {
			# The shaft held across the threatened side.
			D_RIGHT: [Vector3(-0.02, 0.0, -0.12), Vector3(0.4, 0.85, -0.35), Vector3.RIGHT],
			D_LEFT: [Vector3(-0.36, 0.0, -0.08), Vector3(-0.45, 0.82, -0.35), Vector3.LEFT],
			D_OVERHEAD: [Vector3(-0.08, 0.34, -0.22), Vector3(-0.95, 0.2, -0.22), Vector3.UP],
		},
	},
	"cut": {
		"both": true,
		"swings": {
			D_RIGHT: [
				[Vector3(-0.16, 0.37, 0.2), Vector3(0.25, 0.8, 0.55)],
				[Vector3(-0.28, 0.07, -0.33), Vector3(-0.55, 0.3, -0.8)],
				[Vector3(-0.44, -0.2, -0.26), Vector3(-0.8, -0.35, 0.3)],
			],
			D_LEFT: [
				[Vector3(-0.6, 0.37, 0.2), Vector3(-0.25, 0.8, 0.55)],
				[Vector3(-0.26, 0.05, -0.33), Vector3(0.55, 0.3, -0.8)],
				[Vector3(0.0, -0.2, -0.22), Vector3(0.8, -0.35, 0.3)],
			],
			D_OVERHEAD: [
				[Vector3(-0.26, 0.6, 0.2), Vector3(0.0, 0.55, 0.85)],
				[Vector3(-0.26, 0.25, -0.35), Vector3(0.0, 0.3, -0.95)],
				[Vector3(-0.26, -0.08, -0.36), Vector3(0.0, -0.35, -0.95)],
			],
			"heavy": [
				[Vector3(-0.22, -0.06, -0.1), Vector3(-0.05, 0.15, -1.0)],
				[Vector3(-0.26, 0.05, -0.42), Vector3(0.0, 0.05, -1.0)],
				[Vector3(-0.26, 0.05, -0.46), Vector3(0.0, 0.0, -1.0)],
			],
			# A level cut all the way round, from behind the right shoulder.
			"finish": [
				[Vector3(-0.08, 0.2, 0.2), Vector3(0.75, 0.3, 0.6)],
				[Vector3(-0.27, 0.08, -0.36), Vector3(-0.35, 0.1, -0.93)],
				[Vector3(-0.5, 0.02, -0.16), Vector3(-0.85, 0.05, 0.52)],
			],
		},
		"turns": {
			D_RIGHT: [Vector2(-0.42, 0.06), Vector2(0.5, -0.2)],
			D_LEFT: [Vector2(0.42, 0.06), Vector2(-0.5, -0.2)],
			D_OVERHEAD: [Vector2(0.0, 0.22), Vector2(0.0, -0.38)],
			"heavy": [Vector2(-0.25, 0.05), Vector2(0.08, -0.42)],
			"finish": [Vector2(-0.75, 0.04), Vector2(0.85, -0.12)],
		},
		"guards": {
			# Both hands on the handle: the blade up across that side, or
			# over the head edge up.
			D_RIGHT: [Vector3(-0.1, 0.15, -0.18), Vector3(0.15, 1.0, -0.2), Vector3.FORWARD],
			D_LEFT: [Vector3(-0.32, 0.15, -0.1), Vector3(-0.3, 1.0, -0.15), Vector3.FORWARD],
			D_OVERHEAD: [Vector3(-0.3, 0.42, -0.2), Vector3(1.0, 0.15, -0.2), Vector3.UP],
		},
	},
}
## A heavy from a side is raised higher and further back, and the hips
## coil more.
var cut_heavy_raise := Vector3(0.0, 0.06, 0.06)
var cut_heavy_coil := 1.25
## Where the weapon elbow points through a two-handed technique (actor
## frame), cocked and thrown: down and out, never winged up, since both
## hands share the handle.
var cut_elbow_cocked := Vector3(0.75, 1.25, 0.2)
var cut_elbow_thrown := Vector3(0.55, 0.7, 0.0)
## The middle of the swings (a hand offset, aim frame): in front of the
## chest, where the contact keys are. A small weapon's swing is drawn in
## toward it.
var swing_centre := Vector3(-0.22, 0.08, -0.32)
## How far a guard turns the guarded side's shoulder forward (radians).
var guard_turn := 0.15
## Which way the blade's edge faces in the weapon's own frame (the blade
## runs along +Y): a cut leads with it.
var cut_edge := Vector3(0.0, 0.0, -1.0)
## How far the current weapon is held in both hands for its technique
## (0..1, `techniques` "both").
var cut_grip := 0.0
var _two_hands := 0.0
## A reload: at its deepest the gun is brought in toward the middle of the
## chest, where the off hand works the magazine and the eyes can see it
## (`reload_reach`; it used to drop out of view from the eyes), and tipped
## (`reload_tilt`: pitch, yaw, roll in radians, roll positive to the left)
## to bring the magazine well round.
## `reload_ease` is the share of the reload spent going in and coming out.
var reload_reach := Vector3(-0.12, 0.02, -0.02)
## Where the gun wrist comes to at the deepest of a reload, from the eyes
## along the aim (metres right, up, back), whatever the clip held it at, so
## the reload is worked in front of the chest in view of the eyes.
var reload_from_eyes := Vector3(0.08, -0.17, -0.34)
var reload_tilt := Vector3(0.15, 0.25, -0.8)
var reload_ease := 0.22
## Standing still out of a fight a gun is held low (the `idle_gun` clip):
## how fast it is raised and lowered, per second.
var raise_rate := 9.0
var lower_rate := 2.5
## Seconds the phone takes from the pocket to the reading hold, the reach
## for it included, and back; quicker still when a weapon is called for.
var phone_out_time := 0.46
var phone_away_time := 0.42
var phone_drop_time := 0.2
## A toy vehicle off the watch (`Actor.toy_in_hand`) is held up in the right
## hand, and thrown overarm: the hand draws back over the shoulder, whips
## forward and lets go at `toy_release` (the `Raid` lets it fly after the
## same wait, `Raid.toy_windup`), and follows through down across the body.
## Points are in the actor's frame (x right, y up, z back) and turn with the
## aim's pitch by `toy_pitch_share` about the shoulder.
var toy_hold := Vector3(0.24, 1.3, -0.46)
var toy_cocked := Vector3(0.3, 1.62, 0.12)
var toy_let_go := Vector3(0.18, 1.56, -0.5)
var toy_follow := Vector3(0.04, 1.05, -0.36)
var toy_pitch_share := 0.5
## The throw's timing, in seconds from its start: drawn back by
## `toy_cocked_at`, let go at `toy_release`, followed through by
## `toy_follow_at`, and handed back to the usual hold by `toy_throw_time`.
var toy_cocked_at := 0.2
var toy_release := 0.3
var toy_follow_at := 0.42
var toy_throw_time := 0.62
## How fast the hand comes up to hold a toy and goes back (per second).
var toy_rate := 6.0
## The shoulders' turn and lean (as `turn`) drawn back and thrown through.
var toy_turn_cocked := Vector2(-0.45, 0.06)
var toy_turn_thrown := Vector2(0.3, -0.12)
## Where the throwing elbow points, cocked (actor frame).
var toy_elbow := Vector3(0.9, 1.75, 0.3)
## Aiming down sights: the gun is brought up until its sight line runs
## through the eyes, the stock in the shoulder and the off hand on the fore
## end, the same body in both views. `ads_rate` is how fast it comes up and
## goes down (per second; `PlayerController` moves an optic's eye to the
## camera at the same pace). A sidearm is held out with its sight
## `sidearm_relief` in front of the eyes. A long gun is shouldered: the eye
## sits `stock_ahead` forward of the butt (a cheek on the stock), so its
## plain sights come `relief_for` in front of it, at least `min_relief`.
## An optic's eye point is its own relief.
var ads_rate := 7.0
var sidearm_relief := 0.5
var stock_ahead := 0.17
var min_relief := 0.06
## Guns with any of these tags are braced at the hip, never shouldered
## (a spinning cannon or a grenade drum is too big and heavy to bring to
## the eye).
var ads_hip_tags: Array[String] = ["minigun", "grenade_launcher"]
## Guns with any of these tags are aimed on the shoulder, not at the cheek:
## a launcher's tube rests on top of the gun shoulder, beside the head, and
## the eye looks along its side. `shoulder_fired` is where its sight sits
## from the eyes (metres right, up and ahead, along the aim) in place of
## the sight line running through them.
var shoulder_fired_tags: Array[String] = ["launcher", "railgun"]
var shoulder_fired := Vector3(0.17, -0.02, -0.1)
## Where the off hand's fist closes round a sidearm's grip, wrapped over
## the gun hand's fingers from the off side: from the grip spot
## (`hold_local`), in the gun's space.
var ads_cup := Vector3(-0.03, -0.035, -0.01)
## The stance that goes with aiming down sights, as a shoulder turn and lean
## (like `turn`: x toward the actor's left, y backward): a long gun blades
## the body a little so the off shoulder comes forward to the fore end (on top
## of hips already turned for the gun stance: any more stood it side-on, which
## Caleb circled) and leans it in, a sidearm
## leans in so the arms reach out, its chest staying over the hips' left-forward blade (no turn of its own).
var ads_stance_long := Vector2(-0.18, -0.15)
var ads_stance_sidearm := Vector2(0.0, -0.06)
## A long gun's cheek weld in the sights: the eyes come down onto the stock
## and over to the gun side (metres right, up and ahead, in the body's
## frame), so the butt meets the shoulder instead of the neck, and the head
## tips toward the gun side (x) and forward (y), in radians at the neck, to
## go with them. The sights stay on the eyes (`ActorSkin.eye_point`).
var cheek_eye := Vector3(0.13, -0.1, 0.02)
var cheek_long := Vector2(0.25, 0.25)
## Held up at the hip (in a fight, out of the sights and the carry): where
## the gun hand's wrist goes, from the eyes along the aim (metres right, up
## and ahead), a long gun's stock tucked under the shoulder and a sidearm
## pushed out lower, so the gun shows in the lower part of the view and
## both hands reach it on the new body (`WeaponArm.hip_point`). The aim's
## pitch is clamped to `hip_pitch` for the place (the gun still turns to the
## full aim), and the body blades `hip_stance_share` of the way into its
## aiming stance (`ads_stance`).
var hip_from_eyes_long := Vector3(0.1, -0.32, -0.12)
## (Raised from -0.23: a pistol that low sat under the first-person view, so
## drawing it was barely seen. The pose is the same in both views.)
var hip_from_eyes_sidearm := Vector3(0.0, -0.14, -0.17)
## A gun too heavy for the shoulder (`shoulders_never`, a spinning cannon)
## is braced low at the hips instead, the way a heavy gunner hangs it from
## a sling: the gun hand on its rear grip at the side of the hip, close in,
## the off hand over the carry handle on top.
var hip_from_eyes_braced := Vector3(0.32, -0.44, -0.05)
## How far a braced gun angles in across the body (radians, toward the
## middle). None: angled in, its barrels hid behind the torso from the
## third-person camera (the PC playtest); held out at the side of the hip
## they show in both views instead.
var braced_toe_in := 0.0
var hip_pitch := Vector2(-0.8, 0.7)
var hip_stance_share := 1.0
## The share of the aiming stance a long gun carried at a low ready blades
## the body by, so the off hand reaches the fore end.
var carry_stance_share := 0.15
## Inspecting what is in the hand (`ActorCommand.inspect`, the inspect key):
## the item is held up in front of the eyes and shown one side after the
## other, the way its kind is looked over (`LOOKS`). The same body in both
## views, and everyone sees it, since the flag travels with the held keys.
## `inspect_pitch` clamps how far up and down it follows the aim;
## `inspect_rate` is how fast it comes up and goes back (per second).
var inspect_pitch := Vector2(-0.8, 0.5)
var inspect_rate := 2.8
## The looks, by what is in hand (`look_kind`). Each is a list of
## [seconds in, turn, middle, off hand]:
## - the turn as Vector3(pitch, yaw, roll) in radians, in the aim frame (yaw
##   positive to the left, roll about the item's own length, positive
##   leaning its top to the left). A gun points ahead unturned, a blade
##   stands straight up;
## - where the item is held, in metres right, up and ahead of the eyes along
##   the aim: a gun's middle, or the wrist of a hand holding anything else;
## - how much the off hand is on it: a long gun's fore end, a blade's flat.
##
## A gun is held across the chest to show its left side while its magazine
## and action are checked (`CHECKS`), then stood up and rolled over by the
## forearm to show its right side. A look is over at its last key.
const LOOKS := {
	"long": [
		[0.0, Vector3(0.12, 1.15, -0.1), Vector3(0.0, -0.17, -0.5), 1.0],
		[0.8, Vector3(0.18, 1.28, -0.45), Vector3(0.0, -0.08, -0.48), 1.0],
		[3.7, Vector3(0.14, 1.2, -0.38), Vector3(0.0, -0.09, -0.49), 1.0],
		[4.4, Vector3(0.8, 0.62, 1.2), Vector3(0.0, -0.15, -0.5), 0.0],
		[5.5, Vector3(0.72, 0.5, 1.35), Vector3(0.01, -0.15, -0.48), 0.0],
	],
	"sidearm": [
		[0.0, Vector3(0.25, 1.05, -0.2), Vector3(0.0, -0.1, -0.36), 0.0],
		[0.7, Vector3(0.3, 1.15, -0.35), Vector3(0.0, -0.09, -0.34), 0.0],
		[3.1, Vector3(0.25, 1.1, -0.25), Vector3(0.0, -0.1, -0.35), 0.0],
		[3.7, Vector3(0.88, 0.6, 1.15), Vector3(0.02, -0.09, -0.36), 0.0],
		[4.7, Vector3(0.85, 0.47, 1.3), Vector3(0.03, -0.09, -0.34), 0.0],
	],
	"heavy": [
		[0.0, Vector3(0.1, 0.45, -0.1), Vector3(0.0, -0.3, -0.6), 1.0],
		[1.4, Vector3(0.18, 0.55, -0.25), Vector3(0.0, -0.28, -0.6), 1.0],
		[2.2, Vector3(0.45, 0.45, 0.35), Vector3(0.0, -0.3, -0.55), 1.0],
		[3.4, Vector3(0.5, 0.35, 0.45), Vector3(0.0, -0.3, -0.55), 1.0],
	],
	# Its handle is on top: the off arm would lie across the eyes.
	"slung": [
		[0.0, Vector3(0.2, 0.45, -0.1), Vector3(0.05, -0.36, -0.62), 0.0],
		[1.4, Vector3(0.28, 0.6, -0.25), Vector3(0.05, -0.34, -0.62), 0.0],
		[2.2, Vector3(0.5, 0.3, 0.35), Vector3(0.05, -0.34, -0.6), 0.0],
		[3.4, Vector3(0.55, 0.1, 0.45), Vector3(0.05, -0.34, -0.6), 0.0],
	],
	"melee": [
		[0.0, Vector3(-0.15, 0.0, 0.35), Vector3(0.12, -0.3, -0.42), 0.0],
		[0.9, Vector3(-0.1, 0.25, 0.5), Vector3(0.12, -0.28, -0.4), 0.0],
		[1.6, Vector3(-0.1, 0.0, 1.35), Vector3(0.2, -0.12, -0.38), 1.0],
		[2.8, Vector3(-0.1, 0.1, 1.45), Vector3(0.2, -0.11, -0.36), 1.0],
		[3.5, Vector3(-1.2, 0.12, 0.0), Vector3(0.06, -0.13, -0.32), 0.0],
		[4.4, Vector3(-1.3, 0.05, 0.0), Vector3(0.05, -0.11, -0.32), 0.0],
	],
	"hand": [
		[0.0, Vector3(0.2, 0.9, 0.0), Vector3(0.05, -0.2, -0.42), 0.0],
		[1.2, Vector3(0.25, 1.5, 0.0), Vector3(0.05, -0.2, -0.42), 0.0],
		[2.4, Vector3(0.35, -0.6, 0.0), Vector3(0.05, -0.2, -0.42), 0.0],
		[3.4, Vector3(0.5, -1.1, 0.0), Vector3(0.05, -0.2, -0.42), 0.0],
	],
}
## The two poses of each look that the mouse goes between while the key is
## held (`inspect_turn_by`): the key numbers of one side and the other.
const LOOK_SIDES := {"long": [1, 4], "sidearm": [1, 4], "heavy": [1, 3], "slung": [1, 3], "melee": [1, 3], "hand": [1, 3]}
## From when to when (seconds into the look) the off hand checks a gun's
## magazine and its action (`ReloadCues.CHECK`).
const CHECKS := {"long": [0.7, 3.7], "sidearm": [0.6, 3.1]}
## Turned by hand (the key held down), how far the mouse tips the item up
## and down (radians), and how quickly the item follows it (per second).
var inspect_tip := 0.6
var inspect_free_rate := 5.0
## The player's own hand on the item while the key is held (view only, set
## by `PlayerController`): whether it is, how far from the first side to the
## other (0 to 1) and how far tipped (-1 to 1). Anyone else sees the look go
## round again for as long as it lasts.
var inspect_held := false
var inspect_turn_by := Vector2.ZERO
var _inspect_free := 0.0
## How far the head bends to what is looked over (radians).
var inspect_nod := 0.22

## Carrying a gun on the move (Caleb's "running with a weapon" pass). Out of
## a fight a gun is carried, not pointed: jogging it sits at a low ready
## (stock in under the shoulder, muzzle down ahead of the feet, both hands
## on it), sprinting a long gun goes across the chest at port (muzzle up and
## to the off side, the off hand on the fore end) and a sidearm is tucked in
## to the chest muzzle down in one hand while the other arm pumps. Shooting,
## aiming or reloading takes it straight back up (`carry_out_rate` is quick,
## the way a sprint-to-fire is). Each pose is where the gun hand's wrist goes
## (x right, y up, z back, in the upright body's frame) from level with the
## eyes and in line with the shoulders (`WeaponArm._carry_anchor`), and how
## the gun turns from straight ahead (pitch up, yaw toward the off side,
## roll toward the off side, radians). Set from the eyes, not the chest, so
## the gun keeps its place in the first-person view whatever body wears it
## (on the new body the chest-set carries hung half a metre under the eyes
## and out of view), and from the shoulders, so both arms reach it however
## far a run or a crouch puts the head forward.
## A long gun's carry is a low ready in front of the chest: the stock's end
## before the gun shoulder, the muzzle down and part way over to the off
## side, both hands on it and the elbows hanging. Turned further across the
## chest, the stock ran back through the gun arm (Caleb circled it;
## `tests/gun_fit_tests.gd`).
var carry_low_long := Vector3(0.05, -0.38, -0.42)
var carry_low_long_turn := Vector3(-0.2, 0.6, 0.12)
## Crouched, the head comes forward and down over the shoulders (where the
## carry is set from) and the chest leans over the knees. A gun carried
## across the chest there sat over the throat with both elbows winged out
## (Caleb did not like how the arms looked): at a full crouch it comes down
## and turns ahead instead, a ready crouch with the stock against the chest
## inside the gun arm, the muzzle a little down and the elbows under it. How much the
## carry moves by and turns by.
var carry_crouch_long := Vector3(-0.12, -0.09, 0.05)
var carry_crouch_long_turn := Vector3(-0.05, -0.45, -0.12)
## And walking crouched, out further with the muzzle up: the lean takes the shoulders a hand's
## length further behind the eyes, which hid the gun under the first-person view.
var carry_creep_long := Vector3(0.05, -0.03, 0.04)
var carry_creep_long_turn := Vector3(0.3, 0.2, 0.0)
var carry_crouch_sidearm := Vector3(0.09, -0.02, -0.08)
var carry_crouch_sidearm_turn := Vector3(0.1, -0.3, -0.15)
var carry_port_long := Vector3(0.06, -0.5, -0.36)
var carry_port_long_turn := Vector3(0.6, 1.25, 0.6)
var carry_low_sidearm := Vector3(0.0, -0.36, -0.4)
var carry_low_sidearm_turn := Vector3(-0.45, 0.4, 0.2)
var carry_port_sidearm := Vector3(0.15, -0.25, -0.41)
var carry_port_sidearm_turn := Vector3(-0.6, 0.15, 0.1)
## A heavy weapon (`heavy_tags`) is too heavy to throw across the chest at
## port: carried level across the hips in both hands, the muzzle a little to
## the off side, and in a sprint only dropped a little lower and turned in.
var heavy_tags: Array[String] = ["power"]
## Standing at ease out of a fight the gun is held at the low ready too,
## in both hands (`WeaponArm`), this much lower and further tipped down
## than on the move (`at_ease`), out of the view and off the body.
var carry_rest := Vector3(-0.14, -0.12, -0.02)
var carry_rest_turn := Vector3(-0.1, -0.2, -0.15)
var carry_low_heavy := Vector3(0.12, -0.36, -0.24)
var carry_low_heavy_turn := Vector3(0.0, 0.1, 0.05)
## A gun braced at the hips (`shoulders_never`) is carried there too.
var carry_low_braced := Vector3(0.22, -0.48, 0.0)
var carry_port_heavy := Vector3(0.1, -0.35, -0.2)
var carry_port_heavy_turn := Vector3(-0.15, 0.2, 0.1)
## How much the off hand holds the gun in each carry: both hands at a low
## ready, a long gun at port; a sprinting sidearm leaves the off arm free.
var carry_support_low := 1.0
var carry_support_port_long := 1.0
var carry_support_port_sidearm := 0.0
## How fast the gun goes into its carry and comes back up out of it, and
## how fast it moves between the low ready and the sprint carry (per second).
var carry_in_rate := 3.5
var carry_out_rate := 9.0
var sprint_rate := 4.0
## The share of the chest's lean (a sprint's, a slide's) the carried gun
## follows: most, so it rides the body, but it stays steadier than the chest.
var carry_body_follow := 0.25
## The bob of a carried gun with each stride: the run's footfalls drop it
## twice a cycle and it swings side to side once, metres at a jog and at a
## sprint, and a little tip of the muzzle with the drop (radians).
var bob_drop := Vector2(0.009, 0.014)
var bob_swing := Vector2(0.008, 0.016)
var bob_tip := 0.012
## With each stride the gun also rolls a little with the swing (radians at
## a full stride), the way a gun held in two hands rocks with the shoulders.
var bob_roll := 0.025
## A gun carried at a jog, out of a fight, swings and rolls this many times
## as far with the stride: over running legs it hung in the air as if bolted
## there. Its drop stays (more, and it bounced up and down in the player's
## view, `tests/camera_tests.gd`), and so does a gun held up.
var bob_carried := 2.0
## The stride's bob reaches a gun held up at the hip by `hip_bob_share` of
## the carry's, and one in the sights by `ads_bob_share` (the eye rides the
## sight there, so in first person the view bobs a little, not the sights).
var hip_bob_share := 0.7
var ads_bob_share := 0.25
## Moving any way (Caleb's stance pass: every gun natural to hold running
## any way, or aiming on the move). The gun answers the way the body moves,
## not only its changes of speed (`sway`): strafing it trails a little to
## the far side and cants toward the way you go, backpedalling it comes up
## and in toward the chest, going ahead it rides a touch low and out. Read
## from the actor's velocity in its own frame, in walk speeds, eased at
## `lean_rate`, so a remote player's gun leans the same. `lean_shift` is
## metres at a full walk speed (x the trail, y the drop, z in or out),
## `lean_roll` the cant (radians) and `lean_yaw` how far the muzzle turns
## the way you go. Held up at the hip it takes `hip_lean_share`; in the
## sights only the cant, by `ads_lean_share`, so the sight stays on the eye.
var lean_shift := Vector3(0.022, 0.008, 0.02)
var lean_roll := 0.09
var lean_yaw := 0.05
var lean_rate := 7.0
var hip_lean_share := 0.7
var ads_lean_share := 0.3
## A heavy weapon (`heavy_tags`) has the mass to swing less: its lean is
## this share of a rifle's.
var heavy_lean_share := 0.5
var _lean_scale := 1.0
## Weight in the hands of a heavy weapon (Caleb: heavy weapons must look
## heavy). Its inertia is a softer, slower spring that lets it lag further
## behind a start, a stop, a turn or a look up and wallow before it settles
## (`heavy_sway`: the gain and the most it lags, `heavy_stiffness` and
## `heavy_damping` scale the spring), each footfall drops it harder
## (`heavy_bob`), it comes up out of a carry or a lowered hold slower
## (`heavy_raise`, a share of the rates), and held still it heaves with the
## breath of someone holding it up (`heavy_heave` metres at `heavy_heave_hz`).
## `heavy` is 1 with one in hand, eased.
var heavy_sway := 2.2
var heavy_stiffness := 0.4
var heavy_damping := 0.55
var heavy_bob := 1.8
var heavy_raise := 0.45
var heavy_heave := 0.006
var heavy_heave_hz := 0.35
var heavy := 0.0
var _heave_time := 0.0
## Where in the stance's sway this body starts, radians: each its own
## (`stance_breath`).
var stance_beat := 0.0
## The body's velocity in its own frame in walk speeds, eased (x right,
## z back), as the gun leans with it.
var lean := Vector3.ZERO
## Inertia: a carried gun lags behind the body as it speeds up, stops or
## turns, on a damped spring. `sway_gain` is metres per m/s² of the body's
## change of speed, `sway_turn` metres per radian a second of turning,
## `sway_limit` the most it lags, and the spring's stiffness and damping.
var sway_gain := 0.004
var sway_turn := 0.012
var sway_limit := 0.05
var sway_stiffness := 120.0
var sway_damping := 18.0
## Weight in the hands (Caleb's gun handling pass, after how shooters sell
## a gun's mass): the same spring takes the view's pitch (`sway_pitch`,
## metres per radian a second: looking up leaves the gun low), the body's
## rise and fall at `sway_vertical` of the side-to-side gain (a landing dips
## the gun, a fall floats it), and each shot (`kick`): the gun is driven
## back into the shoulder and its muzzle up (`tip`, its own spring), scaled
## by the gun's model kick. It moves the gun held up at the hip and carried;
## the sights stay on the eye (the view has its own recoil).
var sway_pitch := 0.01
var sway_vertical := 0.6
var kick_push := 1.2
var kick_rise := 6.0
## A landing (the fall stopped by more than `land_from` m/s in a frame)
## throws the gun down at `land_dip` of the speed lost.
var land_from := 2.0
var land_dip := 0.06
var tip_stiffness := 260.0
var tip_damping := 24.0
var tip_limit := 0.35
var tip := 0.0
var _tip_speed := 0.0
## A gun held up at the hip with a wall in front of its muzzle is drawn in
## and tipped up rather than pushed through the wall (`WeaponArm` casts for
## it): `blocked` is how far (0 clear, 1 as far as it goes, eased), and at
## its most the wrist comes `wall_back` metres back and `wall_raise` up and
## the muzzle tips up `wall_tip` radians. `wall_rate` is how fast it eases.
var blocked := 0.0
var wall_back := 0.2
var wall_raise := 0.05
var wall_tip := 0.9
var wall_rate := 6.0
var _last_pitch := 0.0

var actor: Actor

## Set by the skin: true while it holds the gun low (the `idle_gun` stand).
var low_wanted := false
## How long a gun just drawn is held up at the ready (seconds) before it
## goes low at ease (`low_wanted`).
var draw_present := 0.0
## The same for a sidearm, whose hold is low in the view: seen coming up.
var draw_present_sidearm := 0.45
var _drawn_left := 0.0
var _shown_weapon: Variant = null
## How far the watch is raised to read (0 lowered, 1 up), eased, from the
## actor's command (`ActorCommand.watch_up`), so remote players raise it too.
var watch := 0.0
## Seconds the watch takes to come up or go down (as `Hud.Wrist.raise_time`).
var watch_time := 0.18
var _watch_raise := 0.0
## An ability chip charging (`Ability.windup`) flicks the wrist up this far
## (a share of the watch's raise), the port on the forearm turned to the
## eyes, in this long, and lets it fall back in `chip_flick_fall` once it
## fires: the tell others read, the same body in both views.
var chip_flick := 0.9
var chip_flick_rise := 0.08
var chip_flick_fall := 0.22
var _chip_flick := 0.0
## An artifact's relic raised in the left hand to use it (0 down, 1 up),
## eased: up in `relic_rise` while the artifact winds up (`Artifact.windup`),
## held open for `relic_hold` once it has gone off, then lowered in
## `relic_fall` (`WeaponArm` reaches for it like the watch, the palm up).
var relic := 0.0
var relic_rise := 0.16
var relic_hold := 0.4
var relic_fall := 0.25
var _relic_raise := 0.0
var _relic_hold_left := 0.0
## How far the phone is up in the right hand (0..1), from the actor's
## command (`ActorCommand.phone`), so everyone who sees them agrees.
var phone := 0.0
## The helmet coming off onto the hip or going back on, as shown: the
## simulated `Actor.helmet_stow` (0 on the head, 1 on the hip) followed
## smoothly between ticks. `helmet_hand`, `helmet_carry` and `helmet_place`
## read the off hand's reach, the helmet's way down and where it hangs.
var helmet := 0.0
## How far the hand is up holding a toy or throwing it (0..1), eased.
var toy := 0.0
## Seconds into the toy throw being shown, or below zero when none is.
var toy_throw_t := -1.0
## Set by the skin: false while the hand is still putting a weapon away, so
## the toy or the phone comes up only into an empty hand. True with no skin (checks).
var toy_hand_free := true
## Set by the skin: true while the hand is reaching to a holster to draw or
## put a weapon away (`_update_holster`), so ADS waits until the gun is out.
var drawing := false
var _toy_throws_seen := -1
var _toy_thrown := ""
## How far the item in hand is brought in to be looked over (0..1, eased),
## and how long this look has been going (seconds), from
## `ActorCommand.inspect`.
var inspect := 0.0
var inspect_clock := 0.0
## The emote shown (`ActorCommand.emote`, `Emotes`): which one, how far it
## has come in (0 to 1, eased) and seconds since this view saw it start, so
## a remote player's wave is timed from when it was seen, like the inspect.
## The last one stays named while it eases out.
var emote := 0.0
var emote_id := ""
var emote_clock := 0.0
## How fast an emote comes in and goes out (a share a second).
var emote_rate := 3.0
var _emote_raise := 0.0
var _inspect_raise := 0.0
var _inspect_was := false

## The melee hand offset, smoothed, and how much it has the arm (0..1).
var reach := Vector3.ZERO
var reach_weight := 0.0
## The shoulder turn and lean that go with `reach`, smoothed.
var turn := Vector2.ZERO
## How cocked the weapon elbow is (1 wound up, 0 thrown through), smoothed.
var elbow_raise := 0.0
## How deep into its reload motion the gun is (0..1), and how low it is held.
var reload := 0.0
var low := 0.0
## How far the gun is up at the eye (0 at the hold, 1 sighted), eased.
var ads := 0.0
## How far in front of the eyes the sight sits now (`relief_for`, drawn in
## to what the model's arm reaches). Set by the skin's arm; a view puts its
## eye this far behind the sight.
var relief_now := -1.0
var _ads_raise := 0.0

## Set by the skin each frame: whether the gun in hand should be carried
## (moving out of a fight), how much of a sprint it is (0..1), and where the
## stride is (`stride_phase`, 0..1 through the gait clip) and how hard the
## body is moving (`stride_amount`, 0 standing to 1 at a sprint).
var carry_wanted := false
## How far the gun is held lowered at the side in the gun hand alone (0..1),
## flying or riding out of a fight: set by the skin each frame
## (`ActorSkin.side_hold`); the off hand lets go of it.
var side := 0.0
var sprint_wanted := 0.0
var stride_phase := 0.0
var stride_amount := 0.0
## How far into its carry the gun is (0 raised, 1 carried), and how far the
## carry is from the low ready toward the sprint carry, eased.
var carry := 0.0
var sprint := 0.0
## How far the carried gun lags behind the body, in the actor's frame, and
## the spring's speed.
var sway := Vector3.ZERO
var _sway_speed := Vector3.ZERO
var _last_velocity := Vector3.ZERO
var _last_yaw := 0.0
var _sway_primed := false

var _follow_left := 0.0
var _follow_dir := MeleeWeapon.Dir.OVERHEAD
var _frame := -1


## The pose node of `actor`, made on first use.
static func of(p_actor: Actor) -> ActionPose:
	var pose := p_actor.get_node_or_null(NODE_NAME) as ActionPose
	if pose == null:
		pose = ActionPose.new()
		pose.name = NODE_NAME
		pose.actor = p_actor
		pose.stance_beat = float(p_actor.get_instance_id() % 97) * 0.37
		p_actor.add_child(pose)
	return pose


func _ready() -> void:
	set_process(false)


## Moves the pose on to this frame. Every reader calls it before reading;
## only the first call in a frame does anything.
func advance(delta: float) -> void:
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return
	_frame = frame
	if actor == null or not is_instance_valid(actor):
		return
	var inspect_wanted := actor.cmd != null and actor.cmd.inspect and not actor.is_dead \
			and actor.vehicle == null and not actor.cmd.phone
	if inspect_wanted and not _inspect_was:
		inspect_clock = 0.0
	_inspect_was = inspect_wanted
	_inspect_free = move_toward(_inspect_free, 1.0 if inspect_held and inspect_wanted else 0.0, inspect_free_rate * delta)
	if not inspect_wanted and _inspect_raise <= 0.0:
		inspect_clock = 0.0
	elif not inspect_held:
		inspect_clock += delta
		# Still going: whoever it is holds the key and turns it themselves.
		if inspect_wanted and inspect_clock > look_seconds(look_kind()) + 0.25:
			inspect_clock = 0.0
	_inspect_raise = move_toward(_inspect_raise, 1.0 if inspect_wanted else 0.0, inspect_rate * delta)
	inspect = smoothstep(0.0, 1.0, _inspect_raise)
	advance_emote(delta)

	var weapon := actor.get_active_weapon()
	var melee := weapon as MeleeWeapon
	var holding := melee != null and melee.visual != null and not actor.is_dead
	var reel_wanted := clampf(actor.stagger_left / maxf(reel_ease, 0.01), 0.0, 1.0) if not actor.is_dead else 0.0
	reel = move_toward(reel, reel_wanted, delta * reel_in) if reel_wanted > reel else reel_wanted
	if holding and melee._swing_left > 0.0 and not melee.is_winding_up():
		_follow_left = follow_hold * (two_hand_follow if melee.is_two_handed() else 1.0)
		_follow_dir = melee.attack_dir
	elif _follow_left > 0.0:
		_follow_left -= delta
		if not holding or melee.is_winding_up() or melee.is_guard_shown():
			_follow_left = 0.0

	_update_worn(melee if holding or (melee != null and melee.is_blunt() and not actor.is_dead) else null, delta)
	var steps: Array = _steps_of(melee) if holding else [1.0, 1.0, 1.0]
	footwork = lerpf(footwork, footwork_wanted(melee) if holding else 0.0, 1.0 - exp(-step_rate * float(steps[2]) * delta))
	var wanted: Variant = arm_reach(melee) if holding else null
	_update_bind(melee if holding else null, delta)
	if wanted != null:
		wanted += _bind_fix
	reach_weight = move_toward(reach_weight, 0.0 if wanted == null else 1.0, delta * 9.0)
	# A swing is over in a few frames, so it is followed much more tightly.
	var tight := holding and (melee.swing_arc() >= 0.0 or bind_left > 0.0)
	# Back to the ready hold the arm and shoulders settle more slowly, so
	# the end of a cut flows into the stance rather than snapping to it.
	var calm := holding and not tight and not melee.is_winding_up() and not melee.is_guard_shown() \
			and charge_amount(melee) < 0.0 and reel <= 0.0 and not melee.is_kicking()
	var follow := 1.0 - exp(-(70.0 if tight else (settle_rate if calm else 26.0)) * delta)
	if wanted != null:
		reach = wanted if reach_weight < 0.15 else reach.lerp(wanted, follow)
	turn = turn.lerp(body_turn(melee) if holding else Vector2.ZERO, follow)
	var cut_now: Variant = _technique_blade(melee) if holding else null
	if cut_now != null:
		_last_cut = cut_now
		_cut_hold = 1.0
	else:
		_cut_hold *= exp(-settle_rate * delta) if holding else 0.0
	held_ready = lerpf(held_ready, ready_amount(melee) if holding else 0.0, follow)
	elbow_raise = lerpf(elbow_raise, elbow_wanted(melee) if holding else 0.0, follow)
	var both := holding and both_hands(melee) and not melee.showing_back_strike()
	cut_grip = move_toward(cut_grip, 1.0 if both else 0.0, delta * 8.0)
	_two_hands = move_toward(_two_hands, 1.0 if holding and Look.is_carried(melee) else 0.0, delta * 8.0)

	var watch_wanted := actor.cmd != null and actor.cmd.watch_up and not actor.is_dead
	_watch_raise = move_toward(_watch_raise, 1.0 if watch_wanted else 0.0, delta / maxf(watch_time, 0.001))
	watch = ease(_watch_raise, -2.0)
	var flick_wanted := actor.ability.is_winding() and not actor.is_dead
	_chip_flick = move_toward(_chip_flick, chip_flick if flick_wanted else 0.0,
			delta * chip_flick / maxf(chip_flick_rise if flick_wanted else chip_flick_fall, 0.001))
	watch = maxf(watch, ease(_chip_flick, -2.0))
	var raising := actor.artifact.is_winding() and not actor.is_dead
	if raising:
		_relic_hold_left = relic_hold
	else:
		_relic_hold_left = maxf(0.0, _relic_hold_left - delta) if not actor.is_dead else 0.0
	var relic_wanted := raising or _relic_hold_left > 0.0
	_relic_raise = move_toward(_relic_raise, 1.0 if relic_wanted else 0.0,
			delta / maxf(relic_rise if relic_wanted else relic_fall, 0.001))
	relic = ease(_relic_raise, -2.0)
	# Riding too: the rider takes a hand off the bar for it (`Locomotion.phone_pose`).
	# The Mirror's stand (the held "mirror" pose, `Emotes.POSES`) puts the
	# phone away out of the hand: you stand as you are to be looked at.
	var phone_wanted := actor.cmd != null and actor.cmd.phone and not actor.is_dead \
			and not mirror_stand(actor)
	if phone_wanted:
		# Once the hand has put the weapon away.
		if toy_hand_free or phone > 0.0:
			phone = minf(phone + delta / phone_out_time, 1.0)
	else:
		var hurry := actor.is_dead or (actor.cmd != null and (actor.cmd.primary or actor.cmd.secondary))
		phone = maxf(phone - delta / (phone_drop_time if hurry else phone_away_time), 0.0)
	if actor.visor.enabled:
		helmet = move_toward(helmet, actor.helmet_stow, 1.5 * delta / maxf(actor.helmet_stow_time, 0.01))
	else:
		helmet = 0.0
	advance_toy(delta)

	var gun := weapon as Gun
	heavy = move_toward(heavy, 1.0 if is_heavy_gun(gun) else 0.0, delta * 4.0)
	_heave_time = fmod(_heave_time + delta, 1000.0)
	var lift := lerpf(1.0, heavy_raise, heavy)
	reload = reload_depth(gun) if gun != null and not actor.is_dead else 0.0
	# A gun just drawn comes up from low into the ready before it is
	# lowered again at ease, so the draw is seen, from the eyes too.
	if weapon != _shown_weapon:
		_shown_weapon = weapon
		_drawn_left = (draw_present_sidearm if gun != null and gun.is_sidearm else draw_present) if gun != null else 0.0
	_drawn_left = maxf(_drawn_left - delta, 0.0)
	var lowered := low_wanted and gun != null and not gun.is_aiming() and reload <= 0.0 \
			and inspecting() != "gun" and _drawn_left <= 0.0
	low = move_toward(low, 1.0 if lowered else 0.0, delta * (lower_rate if lowered else raise_rate * lift))
	_ads_raise = move_toward(_ads_raise, 1.0 if ads_wanted(gun) else 0.0, delta * ads_rate)
	ads = ease(_ads_raise, -2.0)
	var carried := carry_wanted and gun != null and not actor.is_dead and reload <= 0.0 and not gun.is_aiming() \
			and inspecting() != "gun"
	carry = move_toward(carry, 1.0 if carried else 0.0, delta * (carry_in_rate if carried else carry_out_rate * lift))
	sprint = move_toward(sprint, clampf(sprint_wanted, 0.0, 1.0), delta * sprint_rate)
	_update_sway(delta)
	_update_lean(delta)


## Eases `lean` toward the body's velocity in its own frame, in walk speeds.
func _update_lean(delta: float) -> void:
	var local := Vector3.ZERO
	if not actor.is_dead and actor.vehicle == null:
		local = actor.global_basis.orthonormalized().inverse() * actor.velocity / maxf(actor.walk_speed, 0.1)
		local.y = 0.0
		local = local.clamp(Vector3(-1.5, 0.0, -1.5), Vector3(1.5, 0.0, 1.5))
	lean = lean.lerp(local, 1.0 - exp(-lean_rate * maxf(delta, 0.0)))
	var gun := actor.get_active_weapon() as Gun
	_lean_scale = heavy_lean_share if is_heavy_gun(gun) else 1.0


## Where moving puts the gun (`lean`), in the actor's frame: trailing a
## strafe, low and out going ahead, up and in going back. Less in a sprint,
## where the carry at port has its own place.
func lean_offset() -> Vector3:
	var side := clampf(lean.x, -1.0, 1.0)
	var ahead := clampf(-lean.z, 0.0, 1.0)
	var back := clampf(lean.z, 0.0, 1.0)
	var shift := Vector3(-side * lean_shift.x,
			-(absf(side) * 0.5 + ahead) * lean_shift.y + back * lean_shift.y,
			-ahead * lean_shift.z * 0.5 + back * lean_shift.z)
	return shift * (1.0 - 0.6 * sprint) * _lean_scale


## How moving turns the gun (`lean`), as pitch, yaw and roll like
## `carry_turn`: canted toward a strafe (the top toward the way you go),
## the muzzle turned a little that way, tipped up a touch going back.
func lean_turn() -> Vector3:
	var side := clampf(lean.x, -1.0, 1.0)
	var back := clampf(lean.z, 0.0, 1.0)
	return Vector3(back * lean_yaw * 0.6, -side * lean_yaw, -side * lean_roll) * (1.0 - 0.6 * sprint) * _lean_scale


## The cant of a gun held up at the hip or in the sights from moving
## (`lean_turn`'s roll), by `share`, as a turn about the aim line.
func lean_cant(share: float) -> Basis:
	return Basis(Vector3.BACK, lean_turn().z * share)


## Eases how tired the body looks and how far its hands sink for it
## (`worn`, `sag`), and draws its next breath.
func _update_worn(melee: MeleeWeapon, delta: float) -> void:
	var tired := clampf((worn_from - actor.stamina_share()) / maxf(worn_from - worn_full, 0.01), 0.0, 1.0) \
			if melee != null else 0.0
	worn = move_toward(worn, tired, worn_rate * delta)
	var share := 0.0
	if melee != null and not fighting_now(melee):
		share = 1.0 if melee.is_guard_shown() else sag_ready
	var want := worn * share
	sag = lerpf(sag, want, 1.0 - exp(-(sag_rate if share > 0.0 else sag_clear_rate) * delta))
	if want <= 0.0 and sag < 0.001:
		sag = 0.0
	_pant_phase = fmod(_pant_phase + delta * TAU * lerpf(pant_hz.x, pant_hz.y, worn), TAU)


## True while a blow of any kind, a reel or a roll has the arms: nothing of
## `worn` shows in them then.
func fighting_now(melee: MeleeWeapon) -> bool:
	return reel > 0.0 or bind_left > 0.0 or melee.is_kicking() or melee._slamming or melee.showing_back_strike() \
			or melee.swing_arc() >= 0.0 or melee.is_winding_up() or melee.is_charging() or rolling()


## How far the hands sink for being worn, in the aim frame.
func sag_offset() -> Vector3:
	var melee := actor.get_active_weapon() as MeleeWeapon
	var aside := sag_aside if melee != null and not melee.is_blunt() and not melee.is_two_handed() else 0.0
	return (sag_drop + Vector3.RIGHT * aside + Vector3.UP * (sin(_pant_phase) * 0.012)) * sag


## The turn that droops a blade pointing `along` (any frame whose `down` is
## given) toward the ground by the sag, never past straight down.
func sag_turn(along: Vector3, down: Vector3) -> Basis:
	var angle := along.angle_to(down)
	var axis := along.cross(down)
	if sag <= 0.0 or angle < 0.05 or axis.length_squared() < 0.0001:
		return Basis.IDENTITY
	var melee := actor.get_active_weapon() as MeleeWeapon
	var most := sag_tip * (sag_tip_two if melee != null and melee.is_two_handed() else 1.0)
	return Basis(axis.normalized(), minf(most * sag, angle - 0.04))


## The chest's slump and heave (radians forward), whatever holds the arms.
func pant() -> float:
	if worn <= 0.0:
		return 0.0
	return -worn * (pant_amount.x + pant_amount.y * sin(_pant_phase))


## Where the feet want the body this frame (see `footwork`).
func footwork_wanted(melee: MeleeWeapon) -> float:
	if melee.is_kicking():
		return 0.0
	if reel > 0.0:
		return step_reel * reel
	if melee.is_guard_shown():
		return step_guard
	var steps := _steps_of(melee)
	var strike := (step_heavy if melee._shown_kind in ["heavy", "pound"] or melee._dashing else step_light) * float(steps[1])
	var windup := step_windup * float(steps[0])
	if melee.is_winding_up():
		var heavy := melee._windup_kind in ["heavy", "pound"]
		return windup * (1.6 if heavy else 1.0)
	var arc := melee.swing_arc()
	if arc >= 0.0:
		return strike * smoothstep(0.0, 0.6, arc)
	if _follow_left > 0.0:
		return strike
	var back := recover_left(melee)
	if back > 0.0:
		return strike * back
	var charge := charge_amount(melee)
	if charge > 0.0:
		return windup * charge
	return 0.0


## The footwork multiples for `melee`'s technique (`technique_steps`).
func _steps_of(melee: MeleeWeapon) -> Array:
	return technique_steps.get(technique(melee), [1.0, 1.0, 1.0])


## True while the body rolls (`Actor.dodge_style` "roll") or vaults
## (`Actor.vault_kind`): the clip has the arms, the weapon rides the hand.
func rolling() -> bool:
	return (actor.dodge_left > 0.0 and actor.dodge_shown == "roll") or actor.vault_left > 0.0


## Starts a bind: this fighter's blade meets the other's at `at` (world).
func bind(at: Vector3) -> void:
	bind_at = at
	bind_left = BIND_TIME


## Pulls the hand so the blade's bind point closes on `bind_at` while a
## bind lasts (an offset in the aim frame, like `arm_reach`), and eases it
## off after.
func _update_bind(melee: MeleeWeapon, delta: float) -> void:
	var binding := melee != null and bind_left > 0.0
	bind_turn = move_toward(bind_turn, 1.0 if binding else 0.0, delta * (bind_turn_in if binding else bind_turn_out))
	if not binding:
		bind_left = 0.0
		_bind_fix = _bind_fix.lerp(Vector3.ZERO, 1.0 - exp(-10.0 * delta))
		return
	bind_left -= delta
	var point: Variant = blade_point(melee, bind_share)
	if point == null:
		return
	var aim := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch)
	var miss: Vector3 = aim.inverse() * (bind_at - (point as Vector3))
	_bind_fix = (_bind_fix + miss * clampf(delta * 30.0, 0.0, 1.0)).limit_length(0.45)


## The point `share` of the way up `melee`'s model from the grip, as it is
## drawn, or null before it is dressed.
static func blade_point(melee: MeleeWeapon, share: float) -> Variant:
	if melee == null or melee.visual == null or not melee.visual.is_inside_tree():
		return null
	if not melee.visual.has_meta("blade_top"):
		var top := 0.0
		for node in melee.visual.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := node as MeshInstance3D
			if mesh_node.mesh == null:
				continue
			var to_visual := melee.visual.global_transform.affine_inverse() * mesh_node.global_transform
			var box := to_visual * mesh_node.mesh.get_aabb()
			top = maxf(top, box.end.y)
		if top <= 0.0:
			return null
		melee.visual.set_meta("blade_top", top)
	# As drawn, never where a physics tick parked the hand (`shown_global`).
	var point := melee.visual.global_transform * Vector3(0.0, float(melee.visual.get_meta("blade_top")) * share, 0.0)
	return shown_global(melee, Transform3D(Basis.IDENTITY, point)).origin


## The carried gun's lag behind the body: a damped spring pulled by how the
## body's speed and heading change, so it trails a start, swings on through
## a stop and lags round a turn. View only, read from the actor's velocity
## and facing, so a remote player's gun sways the same.
func _update_sway(delta: float) -> void:
	var basis := actor.global_basis.orthonormalized()
	var local := basis.inverse() * actor.velocity
	var yaw := actor.global_rotation.y
	var pitch := actor.cmd.pitch if actor.cmd != null else 0.0
	if not _sway_primed or delta <= 0.0:
		_sway_primed = true
		_last_velocity = local
		_last_yaw = yaw
		_last_pitch = pitch
		return
	var accel := (local - _last_velocity) / delta
	accel.y *= sway_vertical
	var stopped := local.y - _last_velocity.y
	if stopped > land_from:
		_sway_speed.y -= stopped * land_dip
	var turning := wrapf(yaw - _last_yaw, -PI, PI) / delta
	var pitching := (pitch - _last_pitch) / delta
	_last_velocity = local
	_last_yaw = yaw
	_last_pitch = pitch
	# A start pulls the gun back, a stop throws it on, a turn left leaves it
	# out to the right, a look up leaves it low, a landing dips it.
	var mass := lerpf(1.0, heavy_sway, heavy)
	var limit := sway_limit * mass
	var pull := (-accel * sway_gain + Vector3(turning * sway_turn, -pitching * sway_pitch, 0.0)) * mass
	pull = pull.limit_length(limit * 2.0)
	var stiffness := sway_stiffness * lerpf(1.0, heavy_stiffness, heavy)
	var damping := sway_damping * lerpf(1.0, heavy_damping, heavy)
	var step := minf(delta, 1.0 / 30.0)
	var steps := ceili(delta / step)
	for i in steps:
		var force := (pull - sway) * stiffness - _sway_speed * damping
		_sway_speed += force * step
		sway += _sway_speed * step
		_tip_speed += (-tip * tip_stiffness - _tip_speed * tip_damping) * step
		tip += _tip_speed * step
	sway = sway.limit_length(limit)
	tip = clampf(tip, -tip_limit, tip_limit)


## A shot from `gun`: the gun is driven back and its muzzle up, on the
## springs `_update_sway` steps, by the gun's own model kick.
func kick(gun: Gun) -> void:
	if gun == null:
		return
	var by := gun.model_kick() / Gun.MODEL_KICK
	_sway_speed.z += kick_push * by.x
	_tip_speed += kick_rise * by.y


## Where the gun hand's wrist goes in the carry now, from the chest, and how
## the gun turns from straight ahead (pitch, yaw, roll), for `gun`: the low
## ready blended toward the sprint carry, plus the stride's bob and the sway.
func carry_point(gun: Gun) -> Vector3:
	var side := gun != null and gun.is_sidearm
	var heavy := is_heavy_gun(gun)
	var low_at := carry_low_sidearm if side else (carry_low_heavy if heavy else carry_low_long)
	if gun != null and shoulders_never(gun):
		low_at = carry_low_braced
	# A gun whose model asks for it (a hero gun, `Look.GUN_MOUNTS` "carry")
	# is carried a little higher and nearer at the low ready.
	var model := gun.visual.get_node_or_null("Model") if gun != null and gun.visual != null else null
	if model != null:
		low_at += model.get_meta("carry_lift", Vector3.ZERO) as Vector3
	var port_at := carry_port_sidearm if side else (carry_port_heavy if heavy else carry_port_long)
	var crouched := (carry_crouch_sidearm if side else carry_crouch_long + carry_creep_long * carry) * actor.crouch if actor != null and not heavy else Vector3.ZERO
	return low_at.lerp(port_at, sprint) + crouched + carry_rest * at_ease() + carry_bob() + sway + lean_offset()


## How far the gun is held at ease: lowered out of a fight and standing
## (`low` without the move's `carry`).
func at_ease() -> float:
	return clampf(low - carry, 0.0, 1.0)


func carry_turn(gun: Gun) -> Vector3:
	var side := gun != null and gun.is_sidearm
	var heavy := is_heavy_gun(gun)
	var low_turn := carry_low_sidearm_turn if side else (carry_low_heavy_turn if heavy else carry_low_long_turn)
	var port_turn := carry_port_sidearm_turn if side else (carry_port_heavy_turn if heavy else carry_port_long_turn)
	var drop := cos(TAU * 2.0 * stride_phase) * stride_amount
	var rock := sin(TAU * stride_phase) * stride_amount * _carried_ride()
	var crouched := (carry_crouch_sidearm_turn if side else carry_crouch_long_turn + carry_creep_long_turn * carry) * actor.crouch * (1.0 - sprint) \
			if actor != null and not heavy else Vector3.ZERO
	return low_turn.lerp(port_turn, sprint) + crouched + carry_rest_turn * at_ease() \
			+ Vector3(-bob_tip * drop, 0.0, bob_roll * rock) + lean_turn()


## A turn given as pitch (up), yaw (toward the off side) and roll (top
## toward the off side), in radians, from straight ahead.
static func turn_basis(turn: Vector3) -> Basis:
	return Basis(Vector3.UP, turn.y) * Basis(Vector3.RIGHT, turn.x) * Basis(Vector3.BACK, turn.z)


## True for a heavy weapon (`heavy_tags`: the power weapons), carried
## its own way (`carry_low_heavy`).
func is_heavy_gun(gun: Gun) -> bool:
	if gun == null:
		return false
	for tag in heavy_tags:
		if ItemDB.has_tag(gun.item_id, tag):
			return true
	return false


## How much the off hand holds the carried gun (0..1).
func carry_support(gun: Gun) -> float:
	var side := gun != null and gun.is_sidearm
	return lerpf(carry_support_low, carry_support_port_sidearm if side else carry_support_port_long, sprint)


## How many times its usual swing the gun rides the stride with (`bob_carried`):
## only carried, and less as it goes into the sprint's carry.
func _carried_ride() -> float:
	return lerpf(1.0, bob_carried, carry * (1.0 - sprint))


## The stride's bob of a carried gun, in the actor's frame: down at each
## footfall, side to side once a cycle, bigger the harder the body moves.
func carry_bob() -> Vector3:
	# A heavy weapon held up heaves with the breath, most when still.
	var heave := Vector3(0.0, heavy_heave * heavy * sin(TAU * heavy_heave_hz * _heave_time) * (1.0 - stride_amount * 0.5), 0.0)
	if stride_amount <= 0.0:
		return heave
	var drop := lerpf(bob_drop.x, bob_drop.y, sprint) * stride_amount * lerpf(1.0, heavy_bob, heavy)
	var swing := lerpf(bob_swing.x, bob_swing.y, sprint) * stride_amount * _carried_ride()
	return heave + Vector3(swing * sin(TAU * stride_phase), -drop * cos(TAU * 2.0 * stride_phase), 0.0)


## True while the actor takes the Mirror's stand: phone out (the menu is
## up, the weapon stays worn) but none in the hand, arms easy at the sides.
static func mirror_stand(who: Actor) -> bool:
	return who != null and who.cmd != null and who.cmd.phone and not who.is_dead \
			and Emotes.id_of(who.cmd.emote) == "mirror"


## Moves the toy hold and throw on by `delta` seconds. A throw starts when
## `Actor.toy_throws` goes up (not for the count first seen: a body that
## comes into view mid-game does not replay an old throw).
## Eases the emote in and out from the held `ActorCommand.emote`. None
## shows while down, riding, in the air or with the phone out, whatever the
## command says, so a late packet never sits a body on a bike.
func advance_emote(delta: float) -> void:
	var wanted := Emotes.id_of(actor.cmd.emote) if actor.cmd != null else ""
	if wanted in Emotes.POSES:
		wanted = ""
	if actor.is_dead or actor.vehicle != null or actor.airborne_time > 0.15 or (actor.cmd != null and actor.cmd.phone):
		wanted = ""
	if wanted != "" and wanted != emote_id:
		# A new one: it starts again from its first beat (from the last
		# one's pose, which it blends out of as it comes in).
		emote_id = wanted
		emote_clock = 0.0
		_emote_raise = minf(_emote_raise, 0.5)
	if emote_id != "":
		emote_clock += delta
	_emote_raise = move_toward(_emote_raise, 1.0 if wanted != "" else 0.0, emote_rate * delta)
	emote = smoothstep(0.0, 1.0, _emote_raise)
	if emote <= 0.0 and wanted == "":
		emote_id = ""
		emote_clock = 0.0


func advance_toy(delta: float) -> void:
	if _toy_throws_seen < 0:
		_toy_throws_seen = actor.toy_throws
	if actor.toy_throws != _toy_throws_seen:
		_toy_throws_seen = actor.toy_throws
		toy_throw_t = 0.0 if not actor.is_dead else -1.0
		_toy_thrown = actor.toy_in_hand
	elif toy_throw_t >= 0.0:
		toy_throw_t += delta
		if toy_throw_t >= toy_throw_time or actor.is_dead:
			toy_throw_t = -1.0
	# The toy thrown may stay in the hand's record a moment after it has
	# flown (online, until the server says so): it is gone all the same.
	if actor.toy_in_hand != _toy_thrown:
		_toy_thrown = ""
	var holding := held_toy() != "" and toy_hand_free
	if toy_throw_t >= 0.0:
		# A throw takes the hand at once and hands it back as it ends.
		var going := smoothstep(toy_follow_at, toy_throw_time, toy_throw_t) if not holding else 0.0
		toy = minf(maxf(toy, smoothstep(0.0, 0.08, toy_throw_t)), 1.0 - going)
	else:
		toy = move_toward(toy, 1.0 if holding else 0.0, toy_rate * delta)


## The toy held up in the hand (not one already thrown), or "".
func held_toy() -> String:
	if actor.is_dead or actor.vehicle != null or actor.toy_in_hand == _toy_thrown:
		return ""
	return actor.toy_in_hand


## The toy the hand shows: held, or thrown and not yet let go. "" for none.
func toy_shown() -> String:
	if actor.is_dead or actor.vehicle != null:
		return ""
	if toy_throw_t >= 0.0:
		return _toy_thrown if toy_throw_t < toy_release else ""
	return held_toy()


## True while the hand is busy with a toy (held up or mid-throw): the weapon
## stays put away.
func toy_busy() -> bool:
	return toy > 0.0 or toy_throw_t >= 0.0 or held_toy() != ""


## Where the throwing hand goes now, in the actor's frame: up holding the toy,
## or along the throw (back over the shoulder, through the release, down
## across the body).
func toy_hand_point() -> Vector3:
	var at := toy_hold
	var t := toy_throw_t
	if t >= 0.0:
		if t < toy_cocked_at:
			at = toy_hold.lerp(toy_cocked, smoothstep(0.0, toy_cocked_at, t))
		elif t < toy_release:
			# The whip: slow out of the cock, fastest at the release.
			var u := (t - toy_cocked_at) / maxf(toy_release - toy_cocked_at, 0.001)
			at = _toy_arc(toy_cocked, toy_let_go, u * u)
		else:
			var u := clampf((t - toy_release) / maxf(toy_follow_at - toy_release, 0.001), 0.0, 1.0)
			at = toy_let_go.lerp(toy_follow, 1.0 - (1.0 - u) * (1.0 - u))
	var pitch := clampf(actor.cmd.pitch if actor.cmd != null else 0.0, -1.2, 1.2) * toy_pitch_share
	return shoulder + Basis(Vector3.RIGHT, pitch) * (at - shoulder)


## From `from` to `to` over the top of the shoulder, not straight through it.
func _toy_arc(from: Vector3, to: Vector3, u: float) -> Vector3:
	return from.lerp(to, u) + Vector3(0.0, 0.12, 0.0) * sin(u * PI)


## The shoulder turn and lean of the throw (as `turn`), 0 outside one.
func toy_turn() -> Vector2:
	var t := toy_throw_t
	if t < 0.0:
		return Vector2.ZERO
	if t < toy_cocked_at:
		return toy_turn_cocked * smoothstep(0.0, toy_cocked_at, t)
	if t < toy_release:
		return toy_turn_cocked.lerp(toy_turn_thrown, smoothstep(toy_cocked_at, toy_release, t))
	return toy_turn_thrown * (1.0 - smoothstep(toy_release, toy_throw_time, t))


## How cocked the throwing elbow is (0 to 1): up and back through the draw,
## dropping as the arm comes through.
func toy_elbow_raise() -> float:
	var t := toy_throw_t
	if t < 0.0:
		return 0.0
	return smoothstep(0.0, toy_cocked_at, t) * (1.0 - smoothstep(toy_cocked_at, toy_follow_at, t))


## True while `gun` should be up at the eye: aimed, in hand, shown, not
## mid-reload, on foot or riding, and not one that is braced at the hip.
func ads_wanted(gun: Gun) -> bool:
	if gun == null or actor.is_dead or not gun.is_aiming() or reload > 0.0 or drawing:
		return false
	if gun.visual == null or not gun.visual.visible:
		return false
	return not shoulders_never(gun)


## Where the wrist holds `gun` up at the hip, from the eyes along the aim
## (see `hip_from_eyes_long`).
func hip_from_eyes(gun: Gun) -> Vector3:
	if gun != null and shoulders_never(gun):
		return hip_from_eyes_braced
	return hip_from_eyes_sidearm if gun != null and gun.is_sidearm else hip_from_eyes_long


## The aiming stance for `gun` (see `ads_stance_long`).
func ads_stance(gun: Gun) -> Vector2:
	if gun == null:
		return Vector2.ZERO
	return ads_stance_sidearm if gun.is_sidearm else ads_stance_long


## True for a gun that takes a cheek weld in the sights (`cheek_eye`): not
## a sidearm held out or a gun braced at the hip.
func cheeks(gun: Gun) -> bool:
	return gun != null and not gun.is_sidearm and not shoulders_never(gun) and not on_shoulder(gun)


## True for a gun aimed with its tube on the shoulder (`shoulder_fired_tags`).
func on_shoulder(gun: Gun) -> bool:
	# A carried launcher with a stock (the flak launcher) is shouldered like
	# a rifle; only a heavy's tube rides on top of the shoulder.
	if gun == null or not ItemDB.has_tag(gun.item_id, "power"):
		return false
	for tag in shoulder_fired_tags:
		if ItemDB.has_tag(gun.item_id, tag):
			return true
	return false


## Where the sight of `gun` sits from the eyes when sighted, besides its
## relief straight ahead: beside the head for a gun on the shoulder
## (`shoulder_fired`), nothing for any other.
func sight_aside(gun: Gun) -> Vector3:
	return shoulder_fired if on_shoulder(gun) else Vector3.ZERO


## True for a gun that is aimed from the hip (`ads_hip_tags`).
func shoulders_never(gun: Gun) -> bool:
	for tag in ads_hip_tags:
		if ItemDB.has_tag(gun.item_id, tag):
			return true
	return false


## How far in front of the eyes the sight of `gun` sits when sighted.
## An optic's "Sight" marker is already its eye point, so it needs none.
func relief_for(gun: Gun) -> float:
	if optic_sight(gun) != null or on_shoulder(gun):
		return 0.0
	if gun.is_sidearm or ItemDB.has_tag(gun.item_id, "sidearm"):
		return sidearm_relief
	var box := model_box(gun)
	if box.size == Vector3.ZERO:
		return min_relief
	return maxf(box.end.z - stock_ahead - sight_local(gun).z, min_relief)


## The bounds of the gun as drawn, in the space of its visual (worked out
## once it has a model, and kept). Empty with nothing drawn.
static func model_box(gun: Gun) -> AABB:
	if gun.visual.has_meta("model_box"):
		return gun.visual.get_meta("model_box")
	var box := AABB()
	var first := true
	var to_visual := gun.visual.global_transform.affine_inverse()
	# On its way between the hand and its holster the model is turned toward
	# how it is worn (`ActorSkin._carry_moving`): measured as it is held, or
	# the bounds kept would be of a gun lying askew, by as much as it happened
	# to be turned the frame it was first asked for.
	var model := gun.visual.get_node_or_null("Model") as Node3D
	var to_held := to_visual
	if model != null:
		to_held = (model.get_meta("held_at", model.transform) as Transform3D) * model.global_transform.affine_inverse()
	for node in gun.visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		# Readouts hung on the gun (its ammo screen) are not the gun.
		if mesh.mesh == null or not mesh.visible or mesh.has_meta("readout"):
			continue
		var on_model := model != null and model.is_ancestor_of(mesh)
		var part: AABB = ((to_held if on_model else to_visual) * mesh.global_transform) * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	if not first and gun.visual.has_node("Model"):
		gun.visual.set_meta("model_box", box)
	return box


## The fitted optic's eye point (or a closed built-in scope's), or null
## for plain sights.
static func optic_sight(gun: Gun) -> Node3D:
	if gun == null or gun.visual == null:
		return null
	var sight := gun.visual.get_node_or_null("Attachments/optic/Sight") as Node3D
	if sight == null:
		# A closed scope built into the gun's model is looked through like
		# a fitted one, with nothing fitted (`Look._builtin_scope`).
		sight = gun.visual.get_node_or_null("ScopeSight") as Node3D
	return sight


## Where you look along `gun` from, in the space of its visual: an optic's
## eye point, else the rear of the plain sights (or a model's own
## "IronSight"), the top of the model a
## little way in from its back end (worked out once and kept).
static func sight_local(gun: Gun) -> Vector3:
	var optic := optic_sight(gun)
	if optic != null:
		return gun.visual.global_transform.affine_inverse() * optic.global_position
	var iron := gun.visual.get_node_or_null("IronSight") as Node3D
	if iron != null:
		return iron.position
	# A model of ours with its own sight line (a power weapon's "IronSight").
	var own := gun.visual.get_node_or_null("Model/IronSight") as Node3D
	if own != null:
		var model := own.get_parent_node_3d()
		return (model.get_meta("held_at", model.transform) as Transform3D) * own.position
	var box := model_box(gun)
	if box.size == Vector3.ZERO:
		return Vector3(0.0, 0.08, 0.0)
	return Vector3(box.get_center().x, box.end.y, box.end.z - box.size.z * 0.25)


## Where the gun hand holds `gun`, in the space of its visual: the origin
## where the fist closes on the pistol grip, level with the trigger, and
## the basis's y up along the grip (the "Grip" marker that `Look` finds on
## the model, see `Look._measure_hold`). Null on a model without one.
static func hold_local(gun: Gun) -> Variant:
	if gun == null or gun.visual == null:
		return null
	var mark := gun.visual.get_node_or_null("Grip") as Node3D
	if mark == null:
		mark = gun.visual.get_node_or_null("Model/Grip") as Node3D
	if mark == null:
		return null
	# Read through how the model sits in the hand, not where a draw or
	# holster is carrying it this frame (`ActorSkin._carry_moving`).
	var at := mark.transform
	var up_node := mark.get_parent_node_3d()
	while up_node != null and up_node != gun.visual:
		at = (up_node.get_meta("held_at", up_node.transform) as Transform3D) * at
		up_node = up_node.get_parent_node_3d()
	var up := (at.basis * (mark.get_meta("up", Vector3.UP) as Vector3)).normalized()
	var side := Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD
	var back := side.cross(up).normalized()
	return Transform3D(Basis(up.cross(back).normalized(), up, back), at.origin)


## Where the sight of `gun` is drawn, wherever the physics tick left the
## hand node: the hand as the skin last showed it, kept from the actor
## ("shown_local", set by `WeaponArm.hold_weapon`) and carried along to
## where the actor is now, the way the eyes are. A view that follows the
## sight then never sees the tick's resting hand or a frame's lag behind the
## body (both showed as a stutter while aiming).
static func sight_shown(gun: Gun) -> Vector3:
	return shown_global(gun, Transform3D(Basis.IDENTITY, gun.visual.global_transform * sight_local(gun))).origin


## Where something carried on `gun` (given by its global transform as the
## node stands) is drawn this frame, read the same way as the sight: from
## the hand as it was posed, never where a physics tick parked it.
static func shown_global(gun: Weapon, global: Transform3D) -> Transform3D:
	var hand := gun.visual.get_parent() as Node3D
	if hand == null or not hand.has_meta("shown_local"):
		return global
	var holder := hand.get_parent() as Node3D
	var shown: Transform3D = holder.global_transform * (hand.get_meta("shown_local") as Transform3D)
	return shown * (hand.global_transform.affine_inverse() * global)


## The hand offset the current melee state asks for, or null when the
## animation should have the hand.
func arm_reach(melee: MeleeWeapon) -> Variant:
	if melee == null or actor.is_dead or rolling():
		return null
	var normal: Variant = _arm_reach(melee)
	if normal != null and sag > 0.0:
		normal += sag_offset()
	if reel <= 0.0:
		return normal
	var from: Vector3 = normal if normal != null else Vector3.ZERO
	return from.lerp(reel_reach, ease(reel, -1.8))


func _arm_reach(melee: MeleeWeapon) -> Variant:
	if melee.is_kicking():
		# A kick keeps the weapon held ready while the leg works.
		return ready_reach(melee)
	if melee._slamming:
		return windup_reach(melee, MeleeWeapon.Dir.OVERHEAD)
	if melee.showing_back_strike():
		return arm_back * (0.4 + 0.6 * maxf(melee.swing_arc(), 0.0))
	var arc := melee.swing_arc()
	if arc >= 0.0:
		return keyed_reach(melee, melee.attack_dir, arc)
	if melee.is_winding_up():
		return windup_reach(melee, melee.attack_dir) * (1.0 + windup_coil * melee.windup_coil())
	if _follow_left > 0.0:
		return follow_reach(melee, _follow_dir)
	if melee.is_guard_shown():
		return guard_keys(melee, melee.guard_dir)[0]
	var hold: Variant = ready_reach(melee)
	var rest: Vector3 = hold if hold != null else Vector3.ZERO
	var charge := charge_amount(melee)
	if charge > 0.0:
		return rest.lerp(windup_reach(melee, MeleeWeapon.swing_from(melee.stance)), charge)
	var back := recover_left(melee)
	if back > 0.0:
		return rest.lerp(follow_reach(melee, melee.attack_dir), back)
	if inspect_for("melee") > 0.0:
		# The resting hand's offset (from `Actor.HAND_REST`, in the aim
		# frame) that puts it on the inspect point, eased from the hold.
		var aim := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, actor.cmd.pitch)
		var at := actor.global_transform * Actor.HAND_REST
		return rest.lerp(aim.inverse() * (inspect_point() - at), inspect)
	return hold


## The ready hold `melee` is held in at rest (an entry of `ready_holds`), or
## an empty array for a two-handed weapon, which is carried instead.
func ready_hold(melee: MeleeWeapon) -> Array:
	if melee == null or Look.is_carried(melee):
		return []
	return ready_holds.get(Look.ready_hold(melee), [])


## Where the hand is held ready (`ready_holds`), or null.
func ready_reach(melee: MeleeWeapon) -> Variant:
	var hold := ready_hold(melee)
	return hold[0] if not hold.is_empty() else null


## How the weapon stands in the hand held ready, in the aim frame, as the
## turn of the hand node (the weapon's own rest pitch taken back out), or
## null when it has no ready hold.
func ready_turn(melee: MeleeWeapon) -> Variant:
	var hold := ready_hold(melee)
	if hold.is_empty():
		return null
	var points := (hold[1] as Vector3).normalized()
	points = sag_turn(points, Vector3.DOWN) * points
	return Basis(Quaternion(Vector3.UP, points)) * Basis(Vector3.RIGHT, -MeleeWeapon.REST_POSE)


## True for a blade held reversed in the fist (`ready_holds`), whatever is
## done with it: a knife is never turned over in the hand.
func ready_reversed(melee: MeleeWeapon) -> bool:
	var hold := ready_hold(melee)
	return not hold.is_empty() and hold[3]


## What the off hand does in the ready hold: "guard" (up empty, low in
## front), "hilt" (on the handle under the weapon hand) or "" (nothing).
func ready_off(melee: MeleeWeapon) -> String:
	var hold := ready_hold(melee)
	return hold[2] if not hold.is_empty() else ""


## How much the ready hold has the weapon (0..1): all of it at rest, none
## through an attack or guard, and part of it while drawing back for a heavy
## or easing back after a strike.
func ready_amount(melee: MeleeWeapon) -> float:
	if melee == null or actor.is_dead or ready_hold(melee).is_empty():
		return 0.0
	if melee._slamming or melee.showing_back_strike() or melee.swing_arc() >= 0.0:
		return 0.0
	if melee.is_kicking():
		return 1.0
	if melee.is_winding_up() or _follow_left > 0.0 or melee.is_guard_shown():
		return 0.0
	var charge := charge_amount(melee)
	if charge > 0.0:
		return 1.0 - charge
	# Looked over, the weapon turns in the hand as the inspect says.
	return (1.0 - recover_left(melee)) * (1.0 - inspect_for("melee")) * (1.0 - reel)


## The shoulder turn and lean that go with `arm_reach`: heavier for a
## two-hander, leaning in through a dash-strike.
func body_turn(melee: MeleeWeapon) -> Vector2:
	if melee == null or actor.is_dead:
		return Vector2.ZERO
	var turned := _body_turn(melee)
	if melee.is_two_handed():
		turned *= two_hand_turn
	if reel > 0.0:
		turned = turned.lerp(reel_turn, ease(reel, -1.8))
	if melee._dashing and melee.is_lunging():
		turned.y -= dash_lean
	return turned + stance_breath(melee)


## The fighting stance's slow sway and breath (`stance_sway`), full at
## ready, less behind a guard, none through a swing, a windup, a charge or
## a reel.
func stance_breath(melee: MeleeWeapon) -> Vector2:
	if reel > 0.0 or melee.is_kicking() or melee.swing_arc() >= 0.0 or melee.is_winding_up() \
			or melee.is_charging() or _follow_left > 0.0:
		return Vector2.ZERO
	var share := 1.0 - recover_left(melee)
	if melee.is_guard_shown():
		share *= guard_sway_share
	var phase := _heave_time * TAU * stance_sway_hz + stance_beat
	return Vector2(sin(phase) * stance_sway.x, sin(phase * 2.0 + 0.7) * stance_sway.y) * share


func _body_turn(melee: MeleeWeapon) -> Vector2:
	if melee.is_kicking():
		return Vector2.ZERO
	if melee._slamming:
		return windup_turn(melee, MeleeWeapon.Dir.OVERHEAD)
	if melee.showing_back_strike():
		return turn_back
	var arc := melee.swing_arc()
	if arc >= 0.0:
		return windup_turn(melee, melee.attack_dir).lerp(follow_turn(melee, melee.attack_dir), arc)
	if melee.is_winding_up():
		return windup_turn(melee, melee.attack_dir) * (1.0 + windup_coil * melee.windup_coil())
	if _follow_left > 0.0:
		return follow_turn(melee, _follow_dir)
	if melee.is_guard_shown():
		# Squared up behind the guard, the guarded side's shoulder a little
		# forward.
		return Vector2(-MeleeWeapon._side(melee.guard_dir) * guard_turn, -0.04)
	var charge := charge_amount(melee)
	if charge > 0.0:
		return windup_turn(melee, MeleeWeapon.swing_from(melee.stance)) * charge
	var back := recover_left(melee)
	if back > 0.0:
		return follow_turn(melee, melee.attack_dir) * back
	return Vector2.ZERO


## Where the hand is cocked for a swing from `dir`, by the weapon's
## technique, scaled by its `swing_scale` (a knife's swings are small)
## about `swing_centre`, so a small swing still crosses the middle of the
## view.
func windup_reach(melee: MeleeWeapon, dir: int) -> Vector3:
	var key: Variant = technique_key(melee, dir)
	var at: Vector3 = _swing_keys(melee, key)[0][0]
	if key is int and is_heavy(melee):
		at += cut_heavy_raise
	return _scaled(at, melee)


## Where the hand ends a swing from `dir`.
func follow_reach(melee: MeleeWeapon, dir: int) -> Vector3:
	return _scaled(_swing_keys(melee, technique_key(melee, dir))[2][0], melee)


## `at` (a hand offset) drawn in toward `swing_centre` by `swing_scale`.
func _scaled(at: Vector3, melee: MeleeWeapon) -> Vector3:
	return swing_centre + (at - swing_centre) * melee.swing_scale


## The shoulder turn and lean for a windup from `dir`.
func windup_turn(melee: MeleeWeapon, dir: int) -> Vector2:
	var key: Variant = technique_key(melee, dir)
	var turned: Vector2 = _turn_keys(melee, key)[0]
	return turned * (cut_heavy_coil if key is int and is_heavy(melee) else 1.0)


## The shoulder turn and lean at the end of a swing from `dir`.
func follow_turn(melee: MeleeWeapon, dir: int) -> Vector2:
	return _turn_keys(melee, technique_key(melee, dir))[1]


## How cocked the elbow should be for the current melee state (0..1).
func elbow_wanted(melee: MeleeWeapon) -> float:
	if melee == null or actor.is_dead:
		return 0.0
	var arc := melee.swing_arc()
	if arc >= 0.0:
		return 1.0 - arc
	if melee._slamming or melee.is_winding_up():
		return 1.0
	if melee.is_guard_shown():
		return 0.6
	return maxf(charge_amount(melee), 0.0)


## The weapon elbow's pole in the actor's frame, between cocked and thrown
## (lower through a two-handed technique).
func elbow_pole() -> Vector3:
	var pole := elbow_thrown.lerp(elbow_cocked, elbow_raise)
	var low := maxf(cut_grip, _two_hands)
	return pole.lerp(cut_elbow_thrown.lerp(cut_elbow_cocked, elbow_raise), low)


## Which technique `melee` fights with now (a key of `techniques`): its
## swing style, a knife's own (a reverse grip), and two-handed where it is.
func technique(melee: MeleeWeapon) -> String:
	var style := melee.style_now()
	if style == "cut":
		return "cut"
	if Look.ready_hold(melee) == "knife":
		return "knife"
	if melee.is_two_handed():
		return "thrust2" if style == "thrust" else "chop2"
	if style == "thrust":
		return "stab"
	return style if techniques.has(style) else "slash"


## The technique's table for `melee` (an entry of `techniques`).
func _technique_of(melee: MeleeWeapon) -> Dictionary:
	return techniques[technique(melee)]


## Which swing `melee` shows from `dir` (a key of its technique's
## "swings"): the side's own, or "heavy" for a heavy from the middle stance
## where the technique has one (the dive slam is still the overhead).
func technique_key(melee: MeleeWeapon, dir: int) -> Variant:
	var ends := shown_ending(melee)
	if ends != "" and (_technique_of(melee)["swings"] as Dictionary).has(ends):
		return ends
	if dir == MeleeWeapon.Dir.OVERHEAD and not melee._slamming and is_heavy(melee) \
			and (_technique_of(melee)["swings"] as Dictionary).has("heavy"):
		return "heavy"
	return dir


## The string's ending `melee` is showing or drawing back for ("opener" or
## "finish"), "" for any other blow (`MeleeWeapon.ending`).
static func shown_ending(melee: MeleeWeapon) -> String:
	if melee._slamming or not is_heavy(melee):
		return ""
	return melee.next_ending() if charge_amount(melee) > 0.0 and not melee.is_winding_up() else melee.ending


func _swing_keys(melee: MeleeWeapon, key: Variant) -> Array:
	return _technique_of(melee)["swings"][key]


func _turn_keys(melee: MeleeWeapon, key: Variant) -> Array:
	return _technique_of(melee)["turns"][key]


## The guard of `melee` over side `dir`: [hand, blade, edge] (a technique
## without guards of its own, a knife's stab, uses the knife's).
func guard_keys(melee: MeleeWeapon, dir: int) -> Array:
	var tech := _technique_of(melee)
	if not tech.has("guards"):
		tech = techniques["knife"]
	return tech["guards"][dir]


## True while both hands stay on the handle through the technique.
func both_hands(melee: MeleeWeapon) -> bool:
	return _technique_of(melee).get("both", false)


## True while `melee` is showing, winding up or drawing back toward a heavy.
static func is_heavy(melee: MeleeWeapon) -> bool:
	if melee.is_winding_up():
		return melee._windup_kind in ["heavy", "pound"]
	if charge_amount(melee) > 0.0:
		return true
	return melee._shown_kind in ["heavy", "pound"]


## The hand offset `done` (0..1) of the way through the swing from `dir`:
## on a curve from the windup through the contact key (at the hit, half
## way) to the end of the follow-through.
func keyed_reach(melee: MeleeWeapon, dir: int, done: float) -> Vector3:
	var from := windup_reach(melee, dir)
	var to := follow_reach(melee, dir)
	var hit := _scaled(_swing_keys(melee, technique_key(melee, dir))[1][0], melee)
	var bend := hit * 2.0 - (from + to) * 0.5
	var t := clampf(done, 0.0, 1.0)
	return from * (1.0 - t) * (1.0 - t) + bend * 2.0 * t * (1.0 - t) + to * t * t


## How the technique has the blade this frame, in the aim frame (the
## weapon's own frame turned so its blade runs the way the keys say and its
## edge leads), or null when none has it (at rest the ready hold does, a
## back strike its own). Both views turn the weapon hand by it
## (`WeaponArm._blade_turn`).
func technique_blade(melee: MeleeWeapon) -> Variant:
	var raw: Variant = _technique_blade(melee)
	if raw != null or _cut_hold <= 0.01 or melee == null or actor.is_dead:
		return raw
	# Back at ready the blade settles from where the cut left it into the
	# hold, rather than snapping round in the fist (`settle_rate`).
	var hold := ready_hold(melee)
	var rest := Basis(Quaternion(Vector3.UP, (hold[1] as Vector3).normalized())) if not hold.is_empty() else Basis.IDENTITY
	return _blend(rest, _last_cut, _cut_hold)


func _technique_blade(melee: MeleeWeapon) -> Variant:
	if melee == null or actor.is_dead or melee.showing_back_strike() or melee.is_kicking() or rolling():
		return null
	if melee._slamming:
		return _blade_at(melee, technique_key(melee, MeleeWeapon.Dir.OVERHEAD), 0.0)
	var arc := melee.swing_arc()
	if arc >= 0.0:
		return _blade_at(melee, technique_key(melee, melee.attack_dir), arc)
	if melee.is_winding_up():
		return _blade_at(melee, technique_key(melee, melee.attack_dir), 0.0)
	if _follow_left > 0.0:
		return _blade_at(melee, technique_key(melee, _follow_dir), 1.0)
	if melee.is_guard_shown():
		var guard := guard_keys(melee, melee.guard_dir)
		var droop := sag_turn((guard[1] as Vector3).normalized(), Vector3.DOWN)
		return droop * blade_basis(guard[1], guard[2])
	var hold := ready_hold(melee)
	var rest := Basis(Quaternion(Vector3.UP, (hold[1] as Vector3).normalized())) if not hold.is_empty() else Basis.IDENTITY
	var charge := charge_amount(melee)
	if charge > 0.0:
		return _blend(rest, _blade_at(melee, technique_key(melee, MeleeWeapon.swing_from(melee.stance)), 0.0), charge)
	var back := recover_left(melee)
	if back > 0.0:
		return _blend(rest, _blade_at(melee, technique_key(melee, melee.attack_dir), 1.0), back)
	return null


## The blade `done` of the way through the swing `key` of `melee`'s
## technique: turned from the windup through the contact key to the
## follow-through, the edge leading the way its tip actually goes, the
## hand's path and the blade's turn together (a short knife's tip goes
## mostly where the hand takes it), or the way the blade turns where the tip
## runs along the blade (down, for a thrust straight out, where it barely
## turns).
func _blade_at(melee: MeleeWeapon, key: Variant, done: float) -> Basis:
	var t := clampf(done, 0.0, 1.0)
	var dir := _blade_dir(melee, key, t)
	var keys := _swing_keys(melee, key)
	var lead: Vector3 = (keys[1][1] as Vector3).normalized() - (keys[0][1] as Vector3).normalized() if t < 0.5 \
			else (keys[2][1] as Vector3).normalized() - (keys[1][1] as Vector3).normalized()
	if lead.length() < 0.25:
		lead = Vector3.DOWN
	if key is int:
		var step := 0.04
		var from := clampf(t - step, 0.0, 1.0)
		var to := clampf(t + step, 0.0, 1.0)
		var reach := Look.blade_reach(melee)
		var tip_way := (keyed_reach(melee, key, to) + _blade_dir(melee, key, to) * reach) \
				- (keyed_reach(melee, key, from) + _blade_dir(melee, key, from) * reach)
		var across := tip_way - dir * tip_way.dot(dir)
		if tip_way.length() > 0.001 and across.length() > tip_way.length() * 0.3:
			lead = across
	return blade_basis(dir, lead)


## Which way the blade points `t` (0..1) of the way through the swing `key`.
func _blade_dir(melee: MeleeWeapon, key: Variant, t: float) -> Vector3:
	var keys := _swing_keys(melee, key)
	var a := (keys[0][1] as Vector3).normalized()
	var b := (keys[1][1] as Vector3).normalized()
	var c := (keys[2][1] as Vector3).normalized()
	return a.slerp(b, t * 2.0) if t < 0.5 else b.slerp(c, t * 2.0 - 1.0)


## The weapon's frame with its blade along `dir` and its edge (`cut_edge`)
## turned as near `edge` as it can face, both in the aim frame.
func blade_basis(dir: Vector3, edge: Vector3) -> Basis:
	var up := dir.normalized()
	var face := edge - up * edge.dot(up)
	if face.length() < 0.05:
		face = Vector3.DOWN - up * up.y
		if face.length() < 0.05:
			face = Vector3.FORWARD
	face = face.normalized()
	var own_face := (cut_edge - Vector3.UP * cut_edge.y).normalized()
	var wanted := Basis(up, face, up.cross(face))
	var own := Basis(Vector3.UP, own_face, Vector3.UP.cross(own_face))
	return (wanted * own.inverse()).orthonormalized()


static func _blend(from: Basis, to: Basis, weight: float) -> Basis:
	return Basis(from.get_rotation_quaternion().slerp(to.get_rotation_quaternion(), clampf(weight, 0.0, 1.0)))


## How far the arm is drawn back while the button is held toward a heavy
## (0..1), toward the side the swing will come from, or -1 when not.
static func charge_amount(melee: MeleeWeapon) -> float:
	var held := -1.0
	if melee._charge >= 0.0:
		held = melee._charge
	elif melee._queued and melee._queued_held >= 0.0:
		held = melee._queued_held
	if held < 0.0:
		return -1.0
	return clampf(held / maxf(melee.hold_time, 0.01), 0.0, 1.0)


## How much of the follow-through the arm still holds while the blade
## recovers after a strike (1 just after, easing to 0 once ready), so the
## wait before the next attack shows in both views.
static func recover_left(melee: MeleeWeapon) -> float:
	var done := melee.recover_progress()
	if done < 0.0:
		return 0.0
	# The next cut already asked for: the arm stays where this one ended and
	# flows straight into its windup, rather than going back to the guard.
	if melee._queued:
		return 1.0
	var hold := TWO_HAND_RECOVER_HOLD if melee.is_two_handed() else ONE_HAND_RECOVER_HOLD
	return 1.0 - smoothstep(hold, 1.0, done)


## How far through the shown swing (0 to 1), or 0 when none is showing.
static func swing_progress(melee: MeleeWeapon) -> float:
	return maxf(melee.swing_arc(), 0.0)


## How deep into the reload motion `gun` is: 0 outside a reload, easing to 1
## over the first `reload_ease` of it, held, and back to 0 as it ends.
func reload_depth(gun: Gun) -> float:
	if gun == null or not gun.is_reloading() or gun.reload_time <= 0.0:
		return 0.0
	var done := 1.0 - clampf(gun.reload_left() / gun.reload_time, 0.0, 1.0)
	var ease_in := smoothstep(0.0, reload_ease, done)
	var ease_out := 1.0 - smoothstep(1.0 - reload_ease, 1.0, done)
	return minf(ease_in, ease_out)


## The gun's offset from its usual hold, in the aim frame: the reload
## motion, and the gun brought in and turned while it is looked over.
func gun_offset() -> Transform3D:
	var reloading := Transform3D(Basis.from_euler(reload_tilt * reload), reload_reach * reload)
	if inspecting() != "gun":
		return reloading
	return Transform3D(inspect_basis(), Vector3.ZERO) * reloading


## Where the wrist goes to look the item in hand over, in the world: in
## front of the eyes along the aim, where the look has it (`LOOKS`). A gun is
## held so its middle is there, however long it is.
func inspect_point() -> Vector3:
	var pitch := clampf(actor.cmd.pitch, inspect_pitch.x, inspect_pitch.y)
	var aim := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, pitch)
	var at: Vector3 = _look_now()[1]
	if inspecting() == "gun":
		var gun := actor.get_active_weapon() as Gun
		var grip: Variant = hold_local(gun)
		var from: Vector3 = (grip as Transform3D).origin if grip != null else Vector3.ZERO
		at -= inspect_basis() * (gun.visual.transform.basis.orthonormalized() * (model_box(gun).get_center() - from))
	return actor.get_eye_position() + aim * at


## Which look (`LOOKS`) what is in hand gets.
func look_kind() -> String:
	return look_kind_of(null if toy_busy() else actor.get_active_weapon())


static func look_kind_of(weapon: Weapon) -> String:
	if weapon is Gun:
		if (weapon as Gun).is_power():
			return "slung" if ItemDB.has_tag(weapon.item_id, "minigun") else "heavy"
		return "sidearm" if (weapon as Gun).is_sidearm else "long"
	return "melee" if weapon is MeleeWeapon else "hand"


## How long a look lasts (`PlayerController.inspect_left`).
static func look_seconds(kind: String) -> float:
	var keys: Array = LOOKS[kind]
	return keys[keys.size() - 1][0]


## A look `seconds` in, eased between its keys: [turn, middle, off hand].
static func look_at_time(kind: String, seconds: float) -> Array:
	var keys: Array = LOOKS[kind]
	var i := 0
	while i < keys.size() - 1 and seconds >= float(keys[i + 1][0]):
		i += 1
	if i >= keys.size() - 1:
		return (keys[i] as Array).slice(1)
	var from := float(keys[i][0])
	return _between(keys[i], keys[i + 1], smoothstep(0.0, 1.0, (seconds - from) / (float(keys[i + 1][0]) - from)))


static func _between(a: Array, b: Array, share: float) -> Array:
	return [(a[1] as Vector3).lerp(b[1], share), (a[2] as Vector3).lerp(b[2], share), lerpf(a[3], b[3], share)]


## The look as it is now, the player's own turning of it in.
func _look_now() -> Array:
	var kind := look_kind()
	var now := look_at_time(kind, inspect_clock)
	if _inspect_free <= 0.0:
		return now
	var sides: Array = LOOK_SIDES[kind]
	var turned := _between(LOOKS[kind][sides[0]], LOOKS[kind][sides[1]], clampf(inspect_turn_by.x, 0.0, 1.0))
	turned[0] += Vector3(inspect_turn_by.y * inspect_tip, 0.0, 0.0)
	now.push_front(0.0)
	turned.push_front(0.0)
	return _between(now, turned, smoothstep(0.0, 1.0, _inspect_free))


## How much the off hand is on what is looked over (0 to 1).
func inspect_off_hand() -> float:
	return float(_look_now()[2]) if inspecting() != "" else 0.0


## How far through the check of `gun`'s magazine and action the look is
## (0 to 1), or -1 outside it.
func inspect_check(gun: Gun) -> float:
	var kind := look_kind()
	if gun == null or gun.is_reloading() or inspecting() != "gun" or not CHECKS.has(kind) or _inspect_free > 0.0:
		return -1.0
	var span: Array = CHECKS[kind]
	var u := inverse_lerp(span[0], span[1], inspect_clock)
	return u if u >= 0.0 and u < 1.0 else -1.0


## Where the gun wrist is brought for a reload, in the world: in front of
## the chest, under the eyes along the aim (`reload_from_eyes`).
func reload_point() -> Vector3:
	var pitch := clampf(actor.cmd.pitch, inspect_pitch.x, inspect_pitch.y)
	var aim := actor.global_basis.orthonormalized() * Basis(Vector3.RIGHT, pitch)
	return actor.get_eye_position() + aim * reload_from_eyes


## What is being looked over: "gun", "melee", "hand" (a toy vehicle held
## up, `Actor.toy_in_hand`), or "" when nothing is.
func inspecting() -> String:
	if inspect <= 0.0 or actor == null or actor.is_dead:
		return ""
	if toy_busy():
		return "hand"
	var weapon := actor.get_active_weapon()
	if weapon == null or weapon.visual == null or not weapon.visual.visible:
		return "hand"
	if weapon is Gun:
		return "gun"
	if weapon is MeleeWeapon:
		return "melee"
	return "hand"


## How much of the hand's (or gun's) own reach and turn the look over has,
## for what `inspecting` says is in hand: 0 when something else is.
func inspect_for(what: String) -> float:
	return inspect if inspecting() == what else 0.0


## How the item in hand is turned now while looked over, in the aim frame
## (identity when it is not).
func inspect_basis() -> Basis:
	if inspect <= 0.0:
		return Basis.IDENTITY
	return Basis.from_euler((_look_now()[0] as Vector3) * inspect)


## How a looked over blade stands in the hand, in the aim frame: the turn of
## the hand node (the weapon's own rest pose taken back out). Its flat faces
## the eyes.
func inspect_blade(melee: MeleeWeapon) -> Basis:
	return Basis.from_euler(_look_now()[0]) * Basis(Vector3.UP, PI * 0.5) * melee.visual.transform.basis.orthonormalized().inverse()


## How far the off hand is on the helmet at `stow` (see `helmet`): it comes
## up to the head before the helmet leaves it (`Actor.HELMET_LIFTED`), stays
## on it all the way down and lets go once it is clipped on, and the same
## backwards to put it on.
static func helmet_hand(stow: float) -> float:
	return smoothstep(0.0, Actor.HELMET_LIFTED - 0.05, stow) * (1.0 - smoothstep(0.8, 1.0, stow))


## How far the weapon hand is on the helmet at `stow`: both hands lift it
## off the head (and set it on), and the weapon hand lets go a little way
## down, leaving the off hand to clip it on. Only with nothing in that hand
## (`PlayerController.toggle_helmet` puts a drawn weapon away first).
static func helmet_both(stow: float) -> float:
	return smoothstep(0.08, Actor.HELMET_LIFTED - 0.03, stow) * (1.0 - smoothstep(0.42, 0.58, stow))


## How far the helmet is on its way from the head (0) to the hip clip (1).
static func helmet_carry(stow: float) -> float:
	return smoothstep(Actor.HELMET_LIFTED, HELMET_CLIPPED, stow)


## Where the helmet hangs at `stow`: "head", "hand" (carried between) or "hip".
static func helmet_place(stow: float) -> String:
	if stow < Actor.HELMET_LIFTED:
		return "head"
	return "hand" if stow < HELMET_CLIPPED else "hip"


## How far into the take off the helmet is on its clip.
const HELMET_CLIPPED := 0.78
