extends Node3D
## The model an actor wears. Added by `Look` as a child of the Actor; the
## Actor itself never knows about it. It reads the actor's state each frame
## and plays the matching animation, swaps greybox weapon parts for models,
## and plays the effects for shots and hits.

const GameSettings := preload("res://core/settings/game_settings.gd")
const PlazaLocals := preload("res://core/social/plaza_locals.gd")
const MirrorScript := preload("res://core/visual/mirror.gd")
const Vfx := preload("res://core/visual/vfx.gd")
const WeaponArm := preload("res://core/visual/weapon_arm.gd")
const RigModel := preload("res://core/visual/rig_model.gd")
const FlightBody := preload("res://core/visual/flight_body.gd")
const HelmetModel := preload("res://core/visual/helmet_model.gd")
const ArmorModel := preload("res://core/visual/armor_model.gd")
const PlateWear := preload("res://core/visual/plate_wear.gd")
const FrameDrawIn := preload("res://core/visual/frame_draw_in.gd")
const StrikeTell := preload("res://core/visual/strike_tell.gd")
const BladeTrail := preload("res://core/visual/blade_trail.gd")
const WornFit := preload("res://core/visual/worn_fit.gd")
const PackModel := preload("res://core/visual/pack_model.gd")
const BodyFit := preload("res://core/visual/body_fit.gd")
const Human := preload("res://core/visual/human.gd")
const MeleeClips := preload("res://core/visual/melee_clips.gd")
const BeastAttack := preload("res://core/visual/beast_attack.gd")
const Locomotion := preload("res://core/visual/locomotion.gd")
const CreatureModel := preload("res://core/visual/creature_model.gd")
const Handheld := preload("res://core/phone/handheld.gd")
const UiTheme := preload("res://core/visual/ui_theme.gd")
const LongJobs := preload("res://core/visual/long_jobs.gd")
const VehicleScript := preload("res://core/vehicle/vehicle.gd")
## Clips that loop and are cut between in step, keeping the stride's phase.
const GAITS: Array[String] = ["walk", "walk_gun", "jog", "jog_gun", "run", "run_back", "run_back_gun", "jog_back", "jog_back_gun", "run_left", "run_right", "move_gun", "sprint"]
## Standing clips. Cuts into and out of them blend for longer, so stopping
## settles into the stand instead of snapping.
const STANDS: Array[String] = ["idle", "idle_gun", "aim_gun", "idle_melee"]
## Stands whose own legs are swapped for the relaxed stand's
## (`Locomotion.stand_legs`): the old gun and sword clips stand wide and
## bow-legged on the new bodies (Caleb: hunched and splay-legged). The
## blade's ready stance is then the fighting pose's own stagger. A gun
## raised to shoot takes them too (its clip stands right foot forward; the
## left-forward feet are laid on top, `Locomotion.gun_stance`).
const LEGS_FROM_STAND: Array[String] = ["idle_gun", "aim_gun", "idle_melee"]

## Drawn cloaked now (see `_update_cloak`), and the shared shimmer material.
## How long a soldier's gun must have been down before raising it barks.
var bark_calm := 4.0
var _calm_for := 0.0
var _cloaked := false
## A cloaked body's haze flickers as it moves faster than `cloak_flicker_speed.x`
## (most at `.y`, m/s) and for `cloak_hit_flicker` seconds after a hit.
var cloak_flicker_speed := Vector2(5.0, 11.0)
var cloak_hit_flicker := 0.35
var _cloak_hit := 0.0
var _cloak_health := 0.0
var _flicker_shown := 0.0
## The weapon model being drawn as it materializes (a watch summon), if any.
var _materializing: Node3D
var _materialize_mat: ShaderMaterial
## The toy vehicle shown in the hand (`Actor.toy_in_hand`), how far it has
## digitized in (0 to 1), and the light it digitizes under.
var _toy_prop: Node3D
var _toy_in := 0.0
var _toy_mat: ShaderMaterial
## Seconds a toy takes to digitize into the hand off the watch.
var toy_summon_time := 0.35
## How the toy sits on the hand: a little ahead of the palm, upright and
## facing the way the actor faces, as it flies off.
var toy_on_palm := Vector3(0.0, 0.05, -0.06)
var _toy_released := false
static var _materialize_shader: Shader
static var _cloak_mat: Material

## How long a gun stays raised after the last shot, in seconds, standing or
## on the move; after that, moving, it goes back to its carry.
var aim_hold := 1.5
## How long it stays raised after aiming is let go without a shot: a tap of
## aim is not a fight, so the gun goes back to its carry almost at once
## rather than being held up at the hip, half raised, for `aim_hold`
## (Caleb's in-between wobble).
var aim_release_hold := 0.25
## Faster than this share of the actor's own walking pace (its walk speed
## with the gun's and rig's speed scaling), moving forward, the gun goes into
## its sprint carry, fully by the second.
var sprint_from := Vector2(1.08, 1.35)
## Blend times, in seconds: between two gaits, into a stand, out of one into a
## gait (`Locomotion.first_step` says where in it), else.
var gait_blend := 0.26
var stand_blend := 0.35
var start_blend := 0.2
## How fast the stand's clip plays: from the pace of the run it stopped up to
## its own as the run fades out (`_play`).
var _stand_pace := 1.0
var cut_blend := 0.15
## A knockdown (`_show_knocked_down`): the most the fall to the ground and
## the rise back up at the end take, in seconds (a short knockdown splits its
## time between them), and how far into the death clip a body with no fall
## and rise of its own goes down. `knock_rise_from` and `knock_rise_to` are
## the part of the rise clip played: where the lying starts to move and where
## the stand is reached.
var knock_fall_time := 0.6
## The most a dying body turns to fall away from the shot (`_death_fall`).
var death_turn_most := deg_to_rad(75.0)
## How tall an obstacle the vault clip ("SafetyVault") clears, in metres,
## and the share of the mantle clip ("ClimbUp_1m") over which the body
## rises onto the top (see `_show_vault`).
var vault_clip_height := 1.0
var mantle_rise := Vector2(0.15, 0.7)
## The ground roll (`_show_roll`). The share of it over which the body turns to
## its way, as it goes down, and the share from which it turns back to the
## aim, on its feet again.
var roll_turn_in := 0.3
var roll_turn_out := 0.62
## Into a roll the blend is over before the body is on its back: still
## blending from upright then, the whole body flipped the other way round.
var roll_blend := 0.08
## Out of it the clip runs on for two low steps while the run (or the
## stand) fades in over this long, its stride begun this long before the
## clip's own next foot lands.
var roll_out_blend := 0.2
var roll_step_in := 0.05
## A step back turns the body only this share of the way it goes off straight back.
var step_turn := 0.5
## How fast the body goes into a roll (m/s) for the short one out of a stand
## and for the long dive out of a sprint; between them, a mix.
var roll_dive := Vector2(1.5, 8.5)
const ROLLS: Array[String] = ["roll", "roll_right", "backstep", "backstep_right"]
var _roll_turn_was := 0.0
var _roll_key := ""
var _roll_left_was := 0.0
var _death_key := ""
var knock_rise_time := 0.7
var knock_depth := 1.0
var knock_rise_from := 0.15
var knock_rise_to := 1.35

## How far behind the back bone a back-worn rig sits, and how far the boots
## sit above and behind the ankle bone, in meters.
var back_gap := 0.11
var back_drop := -0.02
var boot_offset := Vector3(0, 0.0, 0.0)
## How fast wings spread and fold, in full swings per second.
var wing_speed := 1.8
## How long nozzles burn after an air jump, in seconds.
var burst_burn := 0.3
## Gliding, the body lies out flat, head first: how far it tips forward
## (radians), the height it tips about, and how fast it goes in and out of
## the pose (full changes per second). On wings a steady glide rests the
## arms hanging under the chest, a little ahead (`glide_arm`); to steer,
## they reach out under the wings' leading edge, a little ahead of the
## shoulders and below the wings, guiding them like the Falcon's
## (`glide_steer_arm`, eased in and out at `glide_steer_rate` a second;
## Caleb's ask: out to steer, not all the time). A jetpack's boost keeps
## them at the sides (`boost_arm`), and the legs stay straight together. Directions are in the actor's frame before the tip: x right,
## y up, z back.
var glide_pitch := 1.4
var glide_pivot := 1.0
var glide_blend := 3.0
## Gliding down onto the ground, the body flares for the landing: from
## `flare_height` meters over what is below it pitches up toward
## `flare_pitch` (radians from upright), the legs swing down under it and
## the wings tip up to brake, all the way at `flare_full` meters. It eases
## in and out at `flare_rate` a second. View only, read from the actor.
var flare_height := 3.5
var flare_full := 0.8
var flare_pitch := 0.45
var flare_rate := 5.0
var glide_arm := Vector3(0.28, 0.35, -1.0)
var glide_steer_arm := Vector3(1.0, 0.22, -0.14)
var glide_steer_rate := 2.5
var glide_leg := Vector3(0.06, -1.0, -0.06)
## How far the head tips back to look ahead while flying flat, and how far
## the feet point, in radians. The head comes up only a little over the
## body's line (Caleb: the head and neck "snaps back so much in prone
## pose"), shared between the neck and the head (`head_share`) so it bends
## rather than hinging at one joint, and the back's arch already lifts it.
var glide_look := 0.38
var glide_toes := 1.0
## Lying out on boots, how far the head comes up per radian the body is
## tipped forward, and at most.
var boot_look := 0.35
var boot_look_max := 0.4
## Of a head turn up or down, the share the head bone takes (the rest the
## neck).
var head_share := 0.55
## Free look behind in a glide (a backstroke, see `_look_roll`): lying on
## the back, the arms open out wide to the sides and a little up for
## balance, the legs part a little, and the head comes up off the pack to
## look back down the body past the feet (a negative look tips the chin in).
## Same frame as `glide_arm`. Blended in as the body rolls over.
var backstroke_arm := Vector3(0.95, -0.35, -0.3)
var backstroke_leg := Vector3(0.08, -1.0, -0.08)
var backstroke_look := -0.7
## Off the ground the legs stop running. `air_grace` seconds after leaving
## it (so steps and kerbs do not flicker) they go to an air pose, blended in
## at `air_blend` full changes a second. Each pose is a thigh and a shin
## direction per leg in the actor's frame (x right, y up, z back), the lead
## leg first. Leaping: lead knee up, the other leg trailing. Falling: both
## knees a little up and apart, ready to land. Hanging (jets lit or
## thrusting): held, not dangling (Caleb: flight felt ragdolly), legs
## straight and together under the body, toes pointed, the second leg a
## touch behind the first. The arms are held too while the hands are free
## (`hover_arm`): a little out from the sides and back, steadying the body
## like a suit flier's palms, never hanging loose.
var air_grace := 0.12
## Rising faster than this (m/s) is a jump, shown at once instead of after
## `air_grace`.
var leapt_from := 3.0
var air_blend := 6.0
var air_toes := 0.9
var leap_legs := [Vector3(0.05, -1.0, -0.75), Vector3(0.0, -1.0, 0.7), Vector3(0.05, -1.0, 0.3), Vector3(0.0, -1.0, 0.55)]
var fall_legs := [Vector3(0.22, -1.0, -0.45), Vector3(0.0, -1.0, 0.5), Vector3(0.2, -1.0, -0.15), Vector3(0.0, -1.0, 0.6)]
var hang_legs := [Vector3(0.05, -1.0, -0.03), Vector3(0.0, -1.0, 0.08), Vector3(0.05, -1.0, 0.03), Vector3(0.0, -1.0, 0.13)]
## A jetpack hangs planted under its rockets, a bounty hunter's stance
## (Caleb's references): the legs a little apart, the second knee bent
## forward and its foot back, and the free off arm out wide for balance
## (`jet_off_arm`, body frame as `hover_arm`). Same frame as `hang_legs`.
var jet_hang_legs := [Vector3(0.12, -1.0, 0.02), Vector3(0.04, -1.0, 0.1), Vector3(0.1, -1.0, -0.38), Vector3(0.0, -1.0, 0.42)]
var jet_off_arm := Vector3(0.9, -0.6, 0.05)
## Taking off, the legs first push straight down off the ground, toes
## pointed, for `takeoff_time` seconds before they tuck into the leap. A
## running takeoff also leans into the jump, by up to `leap_lean` radians at
## `leap_lean_speed` m/s, and rights itself as the fall begins.
var push_legs := [Vector3(0.04, -1.0, 0.06), Vector3(0.0, -1.0, 0.12), Vector3(0.04, -1.0, 0.2), Vector3(0.0, -1.0, 0.3)]
var push_toes := 0.9
var takeoff_time := 0.22
var leap_lean := 0.32
var leap_lean_speed := 8.0
## Landing, the knees take it: a squat that deepens with how hard you came
## down (full at `land_full_speed` m/s, never less than `land_min` for a
## touchdown worth showing), let out over `land_time` seconds.
var land_full_speed := 14.0
var land_min := 0.3
## A step down takes `land_light_time`, a jump on the spot `land_time` and the
## hardest `land_hard_time`.
var land_light_time := 0.4
var land_time := 0.5
var land_hard_time := 0.85
## Touching down out of a glide (or a boost) at speed is a run-out, not a
## crash: the body leans back against the skid by up to `run_out_lean`
## radians while it is still going faster than `run_out_speed` m/s, and the
## squat is kept to `run_out_squat` so it never folds up flat on the ground.
## The skid lasts at most `run_out_time` seconds, and ends at once when the
## player runs on (moving with the stick at running speed or slower), so
## the legs never freeze in it while the body runs.
var run_out_lean := 0.3
var run_out_speed := 7.0
var run_out_time := 0.9
var run_out_squat := 0.4
## Vertical speed at which a jump counts as fully rising or fully falling.
var air_rise_speed := 4.0
## A jetpack boost flies the same way with the arms held down along the
## sides, a little off the body (Caleb's call: never reaching out ahead).
var boost_arm := Vector3(0.3, -1.0, 0.08)
## In a boost the legs ride a little under the body, toward its front, so
## the jets' flames run clear behind them (Caleb: no thruster touches a
## leg), and the back arches only `boost_arch` of a glide's: the pack rides
## on it, and its nozzles would tip into the legs.
var boost_leg := Vector3(0.05, -1.0, -0.26)
var boost_arch := 0.25
var hover_arm := Vector3(0.42, -1.0, 0.2)
## Flying with a gun drawn but not in use (Caleb's call: no shooting or
## aiming, no reload), the gun is held lowered at the side in the gun hand,
## the off arm free for the flight pose; shooting or aiming raises it.
## Riding it is the same, lowered beside the seat. The upper arm and the
## forearm point along these (body frame, x out to the gun side, y up, z
## back) and the gun turns this way from straight ahead (pitch up, yaw
## toward the off side, roll toward the off side, radians), its grip in the
## fist (`WeaponArm.hold_side`). In flat flight the body frame lies with
## the body, so the gun runs back along the side toward the feet.
var side_upper := Vector3(0.2, -1.0, 0.05)
var side_fore := Vector3(0.12, -0.75, -0.6)
var side_turn := Vector3(-1.05, -0.12, 0.0)
## Skating (the boots' cruise) the gun is held at the side too, and the off
## arm, which no flight pose holds there, rides out along this for balance.
var skate_off_arm := Vector3(0.45, -0.9, -0.15)
var ride_side_upper := Vector3(0.35, -1.0, 0.1)
var ride_side_fore := Vector3(0.3, -0.85, -0.35)
var ride_side_turn := Vector3(-1.2, -0.3, 0.0)
## How fast a rider's gun goes down to the side out of a fight, and comes
## back up for one (per second).
var side_in_rate := 3.5
var side_out_rate := 9.0
## How fast the body follows a change of attitude, and the most it banks into
## a turn, in radians. The bank is the real one for the turn: tan = v * w / g.
var attitude_follow := 8.0
var max_bank := 1.1
var bank_follow := 5.0
## Hovering on a jetpack, the body leans the way it flies: radians at full
## fly speed, and how far the legs trail.
var hover_lean := 0.45
## How far a jetpack boost leans the body in as it sets off (radians from
## upright); it lies flat once at full boost speed.
var boost_start_lean := 0.5
## How fast the body goes in and out of a boost's prone pose (a share a
## second, eased at both ends): out of a boost into a hover it rises from
## flat to the hover's lean over about half a second, never in a snap.
var boost_ease := 2.2
## A sideways air dash while flat rolls the body once round its own length;
## after it, the body rights itself at this many radians a second.
var twist_speed := 7.0
## Thruster boots fly by thrust, and the body shows it. The boots must push
## against gravity, against the air (`boot_drag` m/s² for every m/s of
## speed) and toward wherever the flight is speeding up, so the body leans
## into that push (up to `boot_max_lean` radians), the legs point the
## nozzles away from it and the flames swivel up to `boot_gimbal` radians to
## fire straight back along it. Speeding up is read from velocity, smoothed
## at `boot_accel_rate` a second, so remote players match.
## Flying forward the body lies out (`boot_hero_pitch` from upright at
## cruise, `boot_hero_max` at dash speed), streamlined against the air the
## way a skydiver tracks, while the legs drop from the hips so the heel
## thrusters fire down and back: down holds you up, back drives you on.
## Never quite flat, or nothing would hold you up. One knee bends
## (`boot_knee`). The arms ride down by the sides, a little out and ahead
## (`boot_arm`, body frame as `glide_arm`), weapon in hand; shooting or
## aiming brings them up to it and lifts the chest by `boot_aim_ease` of the
## pitch so they have room. The flames stretch with the thrust,
## from `boot_flame_min` to `boot_flame_max` times their length.
## Skating (the boots' cruise, `FlightRig.is_skating`): a skater's stance,
## not the flying pose. The body leans `skate_lean` radians into the way it
## goes and into a turn as a skater carves (up to `skate_bank` radians, read
## from how fast the heading swings, so remote players match), the lead leg
## reaches ahead with its knee bent and the other trails (`skate_legs`:
## thigh and shin of each, body frame as `leap_legs`); the gun is held at
## the side out of a fight as in flight (`side_upper`, `skate_off_arm`),
## both arms on it when shooting or aiming. The heel flames fire down under
## the feet.
var skate_lean := 0.42
var skate_bank := 0.55
## The boots' low travel stance (Caleb's pick over the skater's): "lean",
## a low jet skim with the legs straight and together trailing a little
## behind, the body leaned well forward and the off arm swept back, with
## no strides; "skate" keeps the skater above. A style is [lean, thigh,
## shin, lead leg's thigh, lead leg's shin, off arm] (`SKATE_STYLES`).
var skate_style := "lean"
const SKATE_STYLES := {
	"lean": [0.75, Vector3(0.05, -1.0, 0.28), Vector3(0.04, -1.0, 0.42), Vector3(0.07, -1.0, 0.2), Vector3(0.05, -1.0, 0.34),
			Vector3(0.22, -0.85, 0.55)],
}
var skate_legs: Array[Vector3] = [Vector3(0.1, -0.88, -0.42), Vector3(0.04, -0.9, 0.3),
		Vector3(0.12, -0.86, 0.48), Vector3(0.06, -0.72, 0.68)]
var boot_drag := 0.85
var boot_accel_rate := 6.0
var boot_max_lean := 0.8
var boot_hero_pitch := 1.2
var boot_hero_max := 1.38
var boot_knee := 0.9
var boot_arm := Vector3(0.35, -1.0, -0.2)
var boot_aim_ease := 0.3
var boot_gimbal := 0.6
## How far the feet point while boots fire: flat, so each heel nozzle fires
## down its shin.
var boot_toes := 0.0
var boot_flame_min := 0.8
var boot_flame_max := 2.0
## The speed (m/s) a boot flight counts as cruising from, for the hero pose.
var boot_cruise_ref := 12.0
## The style pass (Caleb's call: each rig flies its own way). All view only,
## read from the simulated actor, so remote players match and both views
## show the same body.
## Jetpack, a heavy gunship: the flames stretch with the throttle (from
## `jet_flame_min` to `jet_flame_max` of their length, flickering by
## `jet_flicker`) and the nozzles swivel up to `jet_gimbal` radians to push
## the way the pack is working. Hovering, the body tips into that push like
## a helicopter, by up to `hover_lean`: into a drift as it sets off, back as
## it stops (a steady drift pushes `jet_drag` per m/s against the air). A
## boost lighting kicks the flames to `jet_kick` times for `jet_kick_time`.
var jet_flame_min := 0.55
var jet_flame_max := 1.7
var jet_flicker := 0.08
var jet_gimbal := 0.35
var jet_drag := 0.45
var jet_kick := 1.6
var jet_kick_time := 0.3
## Wings, a bird of prey: past the glide's speed the arms tuck in
## (`dive_arm`, full at the dive's top speed) and the wings sweep back;
## loaded in a hard turn or a pull the tips bend up; stalled, the wings
## shudder by `stall_shudder` radians and the arms reach out for balance
## (`stall_arm`). Same frame as `glide_arm`.
var dive_arm := Vector3(0.14, -1.0, 0.08)
## The tuck for a dive or a climb, by how steep the flight path is: none
## up to `x` degrees off level, full from `y` (Caleb: only flying straight,
## or very nearly straight, down or up; an ordinary dive or climb keeps the
## wings out), and only past `wing_tuck_speed` m/s, so a stall's drop or a
## slow sink never folds them. Then how fast the wings and arms go into and
## out of a tuck (a share a second).
var wing_tuck_steep := Vector2(62.0, 78.0)
var wing_tuck_speed := 4.0
var wing_tuck_rate := 4.0
## How far a deep stoop (`Actor.stoop`) tucks the wings, and how much quieter
## their rush gets for it (dB): the hush before they crack open.
var stoop_tuck := 0.85
var stoop_hush := -11.0
## Skimming close over the ground: a puff of dust every so many seconds.
var skim_dust_every := 0.3
var _skim_dust := 0.0
var stall_arm := Vector3(0.9, -0.55, 0.05)
var stall_shudder := 0.07
## Wingtip vapor: a thin streak off each tip that fades over `vapor_life`
## seconds and is never longer than `vapor_length` m, drawn while the glide
## is faster than `vapor_speed` m/s or pulling more than `vapor_g`; never on
## the Low and Lowest graphics. It tapers to nothing at its tail, and fades
## out within `vapor_clear` m of the camera so a chase view behind the
## flyer sees wisps, not bars running past the lens.
var vapor_speed := 26.0
var vapor_g := 1.5
var vapor_life := 0.6
var vapor_length := 6.0
var vapor_width := 0.03
var vapor_alpha := 0.35
var vapor_clear := 4.0
## Boots, a skater and free-runner: the skate pumps in strides
## (`skate_stride` strides a second at the skate's speed, each leg pushing
## out and back by `skate_push`), a kick while skating spins the body once
## round over `kick_spin_time` seconds (not while aiming), and an air dash
## pulls the knees up into a tuck (`dash_tuck` radians).
var skate_stride := 1.3
var skate_push := 0.35
var kick_spin_time := 0.5
var dash_tuck := 0.7
## Set by the first-person view each frame (`PlayerController`): this is
## your own body and the camera is in its head. The rig's voice is then
## heard whole and steady, panned only `worn_pan` and at a fixed level
## `worn_db` under its full voice, never louder for being at the ear nor
## swinging side to side as the head turns (Caleb: the rigs sounded wrong
## in first person); boot pops likewise. View only.
var worn_view := false
var worn_pan := 0.15
var worn_db := -5.0
## Shows this body's blows on their way; built with the first one.
var strike_tell: StrikeTell
var blade_trail: BladeTrail
## The limbs are kept clear of the rig worn while flying (Caleb: no limb may
## clip through any flight rig): after every flight pose, any part of an arm
## or leg that would sink into the pack, a spread wing or the other foot's
## boot thruster is turned out of it at the shoulder or hip. How far each
## limb stays off a rig's surface (metres: the arm's and leg's thickness
## with a little air), the most it is turned in one go (radians), and
## whether it is done at all (the tests turn it off to see what it saves).
var rig_clear_arm := 0.055
var rig_clear_leg := 0.075
var rig_clear_turn := 1.2
var rig_clear_on := true
## The rig's parts as the pose before the joint limits was kept clear of them,
## empty on the ground.
var _rig_kept := []
## Each rig's takeoff (Caleb's ask): a pose of its own for the first
## `rig_takeoff_time` seconds of a flight from the ground, laid over the
## flight pose and the same in both views. Directions are in the body's
## frame like `glide_arm` (x out to the side, y up the body, z back), as
## [arm, thigh, shin] with a lean (radians forward) and how far the toes
## point, and how long it lasts ("time", else `rig_takeoff_time`). The
## jetpack lifts: knees giving as the jets catch, arms pressed down and
## back, then the legs hang straight under the thrust. The boots hop: they
## only lift you a little way, so a short one (Caleb thought a high knee
## and arms thrown up too much for it), one knee up a little, the other leg
## pushing off, the arms out a touch for balance. The wings launch: arms swept back along the wings, the body
## pitched into the dive, legs together.
var rig_takeoff_time := 0.75
var takeoff_poses := {
	"jetpack": {"arm": Vector3(0.4, -1.0, 0.35), "thigh": [Vector3(0.06, -1.0, -0.45), Vector3(0.06, -1.0, -0.3)],
			"shin": [Vector3(0.0, -1.0, 0.55), Vector3(0.0, -1.0, 0.45)], "lean": 0.12, "toes": 0.7, "head": -0.25},
	"boots": {"arm": Vector3(0.35, -0.85, -0.25), "thigh": [Vector3(0.05, -1.0, -0.4), Vector3(0.05, -1.0, 0.15)],
			"shin": [Vector3(0.0, -1.0, 0.35), Vector3(0.0, -1.0, 0.3)], "lean": 0.06, "toes": 0.6, "head": -0.05, "time": 0.4},
	"wings": {"arm": Vector3(0.3, -0.45, 0.9), "thigh": [Vector3(0.04, -1.0, 0.12), Vector3(0.04, -1.0, 0.12)],
			"shin": [Vector3(0.0, -1.0, 0.2), Vector3(0.0, -1.0, 0.2)], "lean": 0.45, "toes": 1.0, "head": -0.35},
}
## Secondary motion in flight (Caleb's ask: the body moves with every turn
## and change of speed, never holding one stiff pose; and later: it must not
## feel ragdolly, the flyer holds the body). The limbs give a little as the
## body speeds up, slows, climbs or turns: the pull is the acceleration
## turned round, in g, on a spring damped so it settles without swinging
## back (`sway_stiffness`, `sway_damping`). The arms give `sway_arms` of it
## and the legs `sway_legs`, the shins with the thighs, so a leg never
## whips; while the arms are free of a weapon the chest leads a turn by up
## to `sway_twist` radians (full at `sway_turn_full` radians a second) and
## sits back or forward against a change of speed by `sway_pitch` a g. View
## only, read from velocity, so remote players match.
var sway_stiffness := 60.0
var sway_damping := 15.5
var sway_arms := 0.2
var sway_legs := 0.12
var sway_twist := 0.3
var sway_turn_full := 2.0
var sway_pitch := 0.12
## The flyer leads the rig (Caleb's ask: the pilot steers, the rig answers,
## not the other way round). What the player asks for (the stick, a climb or
## a descent, the view swinging round, and in a glide the view against the
## way it flies and the trim) is read from `Actor.cmd`, which remote players
## have too, and eased in quickly (`lead_rate`, faster than the body's own
## attitude follows the velocity), so the body moves first and the flight
## answers. The body leans into the stick (`lead_lean`) and banks into a
## turn in a glide (`lead_bank`, radians); the head looks into the turn
## (`lead_head`) and the climb (`lead_head_pitch`); the chest turns
## (`lead_twist`), bends (`lead_roll`) and leans with the stick or the trim
## (`lead_crunch`); the arms drop on the inside of a turn and lift outside
## (`lead_arm_roll`), reach where the stick points and press down to climb
## (`lead_reach`), and sweep back for a dive or forward to pull up
## (`lead_sweep`); the hands tip like ailerons into the turn (`lead_hand`)
## and flex with the climb (`lead_hand_flex`); the legs swing the other way
## to balance (`lead_legs`). A glide turns `lead_turn_angle` radians of
## view off the flight path into a full turn, anything else
## `lead_turn_rate` radians a second of view turning. Arms and chest only
## while they are free of a weapon being aimed, and only `lead_armed` of
## the arms' lead with one in hand. The legs take only `lead_powered` of
## theirs, held together in every flight, and on thrust (a jetpack or
## boots, not a glide) so do the arms: the
## flyer steers with the core and small moves of the hands, like a suit
## flier, the limbs held rather than flung (Caleb: it felt ragdolly). A
## glide keeps it all, a bird of prey working its wings. View only.
var lead_rate := 14.0
var lead_armed := 0.4
var lead_lean := 0.16
var lead_bank := 0.3
var lead_head := 0.45
var lead_head_pitch := 0.25
var lead_twist := 0.3
var lead_roll := 0.14
var lead_crunch := 0.2
var lead_arm_roll := 0.45
var lead_reach := 0.5
var lead_sweep := 0.4
var lead_hand := 0.5
var lead_hand_flex := 0.35
var lead_legs := 0.2
var lead_turn_angle := 0.6
var lead_turn_rate := 2.5
var lead_powered := 0.35

## Riding, the head turns at most this far (radians) toward the aim; the
## body stays facing along the vehicle.
var ride_head_turn := 1.1
## Where the wrist sits behind the resting hand spot when a rider holds a gun
## out, in the actor's frame along the aim.
var ride_gun_wrist := Vector3(0.0, -0.02, 0.1)
## Stopped on a bike (slower than this, m/s) the rider puts the left foot
## down, eased in and out at this rate a second.
var foot_down_speed := 0.6
## A crash pitches a rider's back forward by up to this (radians, at a
## smash), over `crash_lurch_time` s, and back.
var crash_lurch := 0.55
var crash_lurch_time := 0.5
var _lurch_count := -1
var _lurch_size := 0.0
var _lurch_left := 0.0
var foot_down_rate := 3.0
## Riding, a weapon slung on the back rides this much higher up the back, so
## its lower end clears the seat and the bike's tail. Bent further forward
## than `x` radians it needs less, and none from `y`: the weapon lies along
## the back, clear of the seat, and lifted would reach past the head.
var ride_sling_lift := 0.28
var ride_sling_flat := Vector2(0.8, 1.05)
## Lying along a back bent that far, its lower end tips in by `x` radians to
## follow the curve, about a point `y` metres up it from its middle (where it
## rests on the shoulders). One strapped over a backpack stays on the pack.
var ride_sling_tip := Vector2(0.38, 0.22)

## Holstered weapons are worn on the body instead of vanishing: a gun is
## slung across the back, muzzle up over the right shoulder, and over the
## outside of a back rig (a jetpack or wings) when one is worn. A two-handed
## melee weapon crosses the back the other way; a one-handed blade hangs from
## the left hip, and then the gun leans over the left shoulder instead, its
## stock down by the right hip, clear of the blade and behind the holster. Distances in meters, in the actor's frame (x right, y up, z back).
var sling_tilt := deg_to_rad(35.0)
var sling_height := -0.2
## Where the back is behind the back bone with nothing worn, and how far the
## middle of a slung weapon sits out from the back or the rig's outer face:
## where it starts from, before `_fit_worn` moves it snug over whatever is
## really worn there (as it does every holster, the rig and a backpack).
var back_surface := 0.13
var sling_clearance := 0.04
## Over a rig with weapon rails down its sides (a jetpack or wing pack,
## whose back holds its heat gauge), a long weapon is clamped to the rail on its side instead,
## so it never hides the screen: its middle this far up the rail from the
## rail's middle, and this far out from the clamp faces.
var mount_rise := 0.02
var mount_clearance := 0.003
## How far up and down from its middle the rail's clamps hold a weapon.
var mount_band := 0.12
## A worn helmet carries its readouts on the back of the head, for third
## person and for anyone behind you: a health strip that drains and turns red,
## and a light for the helmet's own system. Placed over the "Head" bone.
var vitals_offset := Vector3(0.0, 0.05, 0.172)
## A worn helmet is a shell over the whole head (the head itself is hidden
## under it), with a faceplate in its glass colour and a fitting for what it
## does. Its middle sits this far from the "Head" bone, and the shell is this
## wide, tall and deep. The one model is worn in every view: first person
## leaves it out with the head (`hide_head`), never a copy of its own.
var helmet_offset := Vector3(0.0, 0.1, 0.0)
var helmet_size := Vector3(0.215, 0.258, 0.258)
var helmet_shell_color := Color(0.22, 0.23, 0.25)
## A helmet taken off (`Actor.helmet_stow`) is clipped to the belt at the
## back of the left hip, behind a sheathed blade (`hip_offset`), its face
## turned back and a little out and its crown tipped out, so its narrow
## side is against the hip and it stands clear of the body: its middle this
## far from the "Hips" bone (actor frame), turned by `helmet_clip_turn`
## (yaw, then the tip out, radians). Both hands lift it off the head, the
## weapon hand letting go on the way down (`ActionPose.helmet_both`), and
## the off hand takes it there and back (`ActionPose.helmet_hand`), holding it by its side (`helmet_grip_out`
## out from its middle, `helmet_grip_drop` under it) and lifting it ahead
## and out round the body on the way (`helmet_swing_ahead`, `helmet_swing`).
## One model in every view, as on the head.
var helmet_clip := Vector3(-0.26, 0.06, 0.19)
var helmet_clip_turn := Vector2(PI * 0.85, 0.25)
var helmet_grip_out := 0.13
## How far below the helmet's middle the wrist goes, so the fingers close
## round its side rather than reaching over it.
var helmet_grip_drop := 0.09
var helmet_swing := 0.08
var helmet_swing_ahead := 0.4
## Where a hand hangs before it reaches for the helmet (actor frame, the
## off hand's side; scaled with the body's height), and how far ahead the
## reach bows out on its way up.
var helmet_hand_rest := Vector3(0.21, 1.06, -0.06)
var helmet_reach_ahead := 0.18
## The lamp on a worn helmet (`Actor.lamp_lit`, its own key): a small barrel
## on the right of the brow, `lamp_at` from the helmet's middle (its frame,
## front toward -Z), on the one model, so it rides to the hip with it. Lit,
## its lens glows and a beam shines from it along the aim: `lamp_range`
## metres, `lamp_angle` degrees out from its middle, fading out for viewers
## past `lamp_fade` metres. One model in every view; first person leaves the
## barrel out with the head, never the beam.
var lamp_at := Vector3(0.138, 0.05, -0.06)
var lamp_color := Color(1.0, 0.95, 0.84)
var lamp_energy := 4.0
var lamp_range := 30.0
var lamp_angle := 22.0
var lamp_fade := 60.0
## A worn armor frame is plates over the chest (on the "Chest" bone, front
## toward -Z), and from medium up a belly plate and shoulder pads (on the
## upper arm bones); heavy adds a collar. One model in every view.
var frame_offset := Vector3(0.0, 0.0, 0.0)
## How much `Look` sized the body from its own model (`Look.stand_model`):
## armor is fitted in the model's metres (`body_fit.gd`) and scaled by it.
var _body_scale := 1.0
var pad_offset := Vector3(0.0, 0.0, 0.0)
var vitals_width := 0.106
var vitals_low := 0.35
var hip_offset := Vector3(-0.2, 0.08, 0.02)
## How far a sheathed blade tips from pointing straight up, toward the back.
var sheath_angle := deg_to_rad(138.0)
## A sidearm rides muzzle down in a holster on the right hip.
var holster_offset := Vector3(0.21, -0.02, 0.0)
## Switching weapons is shown, not instant: the hand reaches to the holster
## and puts the old weapon away, moves on to the next one's holster and draws
## it. Seconds for each move. Only the view waits; the actor switched the
## moment it was told.
var reach_time := 0.22
## How long a blade takes to slide out of its hilt when drawn, or back in
## when put away (`Look.set_extend`).
var fold_time := 0.18
var between_time := 0.14
var return_time := 0.2
## Far from the camera a body is posed less often: past each of these
## distances (metres, scaled by the camera's zoom so a scope brings detail
## back) its animation, legs and arm take one longer step every
## `detail_steps` frames instead of one each frame. View only. A person
## 60 m off is about 20 pixels tall on a 1080p screen, 120 m off about 10
## and 200 m off about 6, so a pose a few frames old there never shows,
## and those far bodies are most of a big battle's (posing one costs about
## 0.6 ms of processor time with its arm and legs, measured with 120 bots).
var detail_ranges: Array[float] = [30.0, 60.0, 120.0, 200.0]
var detail_steps: Array[int] = [1, 2, 4, 8, 12]
## The field of view the ranges are for. A narrower view counts as closer.
var detail_fov := 80.0
## A body the camera does not frame, past the first range, is posed this
## many frames apart. It is posed at once when it comes into frame. View
## only.
var offscreen_step := 12
## A body the camera does not frame inside the first range, where its
## shadow may well be in view, is posed this many frames apart: often
## enough that its shadow never looks stiff, and no longer every frame,
## since in a big fight the bodies behind the camera were a third of all
## the posing (measured with 120 bots).
var offscreen_near_step := 3
## How many bodies posed less than every frame (`detail_steps` past the
## first, or out of frame) may take their step in one frame, shared by
## every body (`_budget_left`), so a crowd of distant bodies costs a fixed
## amount however many there are, as `BotBrain.PATHS_PER_TICK` does for
## paths. A body due over this waits for the next frame, but never past
## twice its own step, so none is left standing. Bodies posed every frame,
## and one coming into frame, are never held back. View only.
var far_poses_per_frame := 8
## Someone else standing about in a safe zone (`Actor.at_rest`, stepped
## less often for it, `WorldDef.rest_thin`) is posed at most every
## `rest_pose_steps[i]` frames within `rest_pose_ranges[i]` seen metres (the
## camera's zoom counted, as `detail_ranges`), the last step past the last
## range. Each pose moves every bone and the gear hung on it (some 470
## nodes), so the crowd standing at the Concourse's arrival well, posed as
## often as people walking, was most of its frame (performance.md). Up
## close the idle breath keeps a smooth beat; past 15 m it moves less than
## a pixel a pose. Moving, they are posed by distance again at their next
## pose. View only, the same in both views.
var rest_pose_ranges: Array[float] = [6.0, 15.0]
var rest_pose_steps: Array[int] = [2, 6, 24]
## Drawn as a baked copy now (`FarBodies`): out of sight and not posed.
var far := false
## Times this body has been posed, so a look is known before it is baked.
var _poses_done := 0
## Back from being a baked copy: posed on the next frame whatever the budget.
var _returning := false
static var _budget_frame := -1
static var _budget_left := 0

var look: Node
var actor: Actor

var _player: AnimationPlayer
## Seconds left holding still for a blow landing (`hold_impact`), and how
## much of its pace the body keeps meanwhile.
var _impact_hold := 0.0
var impact_slow := 0.1
var _anims := {}
var _current := ""
var _current_sign := 1.0
var _weapons_seen := 0
var _wired := {}
var _flash_left := 0.0
var _materials: Array[ShaderMaterial] = []
var _skeleton: Skeleton3D
var _head_bone := -2
## Breath in the cold (`_update_breath`): a puff of fog from the mouth every
## `breath_every` seconds, quicker shivering or out of breath; only within
## `breath_range` metres of the camera.
var breath_every := 2.8
var breath_hard_every := 1.3
var breath_range := 35.0
var _breath: CPUParticles3D
var _breath_in := 0.0
## The head bone where the last skeleton update left it, all poses applied
## (`_note_head`), in the skeleton's frame.
var _posed_head := Vector3.INF
## The eyes, from the head bone (`eye_point`): metres up, and ahead along the
## view.
var eye_up := 0.08
var eye_ahead := 0.12
## The eyes (where first person looks from, and what an aimed gun is
## brought up to) are steadied on the move: the stride's bob of the head is
## smoothed away over `aim_steady_time` seconds, as a person's eyes stay level
## while they run. Fully while aimed (`ActionPose.ads`), so the gun holds still
## and the body bobs under it, and `eye_steady` of it otherwise, so a run
## still reads in the view without throwing it about (playtest feedback: the
## head bobbed several centimetres a stride).
var aim_steady_time := 0.3
var eye_steady := 0.9
## The most the steadied eyes may trail the head (metres): enough to take
## out a stride's bob, never so much that a big move of the head (a hard
## landing's squat, a dive pulled out of, a flight pose) leaves the eyes
## behind inside the neck, the collar or the chest (Caleb's first-person
## clipping: the camera saw the inside of the armor's gorget).
var eye_steady_reach := 0.05
var _steady_head := Vector3.INF
## The raised watch's glow on the left wrist, and how far it is up (0..1).
var _watch_glow: Node3D
## Carried boosts on the body (`Boosts`, `_update_boosts`), for everyone,
## first person included: warmers glow faint orange at both hands, a
## warming drink's guard puffs steam off the collar (thick for its first
## `steam_thick_time`), and a stim quickens the breathing you hear while its
## crash makes it slow and heavy. Only within `boost_range` of the camera.
var boost_range := 30.0
var boost_breath_range := 9.0
var steam_every := 1.4
var steam_thick_every := 0.35
var steam_thick_time := 3.0
var stim_breath_every := 0.55
var crash_breath_every := 1.6
const HAND_WARM := Color(1.0, 0.5, 0.15)
var _hand_glows: Array[Node3D] = []
var _steam: CPUParticles3D
var _steam_in := 0.0
var _steam_for := 0.0
var _boost_breath_in := 0.0
var _boost_breath_out := true
## A fighter worn out (`ActionPose.worn`): past `worn_heard` the breathing is
## heard from `worn_breath_range` metres, quicker and louder the more worn
## (`worn_breath_every`, seconds between one sound and the next, just heard
## and spent), and the blade's edge gutters within `worn_edge_range`.
var worn_heard := 0.45
var worn_breath_range := 14.0
var worn_breath_every := Vector2(1.0, 0.55)
var worn_edge_range := 30.0
var _worn_breath_in := 0.0
var _worn_breath_out := false
## The blade whose edge gutters now and how much, so it is set only when it
## changes, and set back when the blade leaves the hand.
var _gutter_model: Node3D
var _gutter := 0.0
var _watch_up := 0.0
const WATCH_GLOW := Color(0.35, 0.95, 1.0)
var _def := {}
## The flight rig being worn: its item id, the nodes holding its parts, its
## back part (or null), and a flame per nozzle.
var _rig_id := ""
var _rig_holders: Array[Node3D] = []
var _rig_back: Node3D
var _vitals: Node3D
## The helmet: `_helmet` is what holds it on the head, `_helmet_clip` on the
## hip, `_helmet_carry` in the hand between, and `_helmet_model` the one
## model, moved between them (`_place_helmet`).
var _helmet: Node3D
var _helmet_clip: Node3D
var _helmet_carry: Node3D
var _helmet_model: Node3D
var _helmet_at := ""
## The body's sun shadow, drawn in one piece (`_update_shadow_body`), and
## what it was made from.
var _shadow_body: MeshInstance3D
var _shadow_parts := 0
var _frame_parts: Array[Node3D] = []
## The frame's pieces as drawn, laid on the body (`_lay_on_body`), and its
## yoke (`_lay_yoke`), skinned on the skeleton.
var _frame_laid: Array = []
## What being shot has done to the frame (`PlateWear`).
var plate_wear: PlateWear
## A frame put on coming together on the body (`FrameDrawIn`).
var frame_draw_in: FrameDrawIn
## The storage rig worn for the pack (`_update_pack`): its lumbar pack low
## on the back (null on the smaller tiers), moved clear of what is behind
## it by `_fit_worn`; its other pieces (belt pouches, chest rig, thigh rig),
## built over the frame; and the key they were built for ("" for none).
var _pack_part: Node3D
var _pack_extra: Array[Node3D] = []
var _pack_key := ""
## The frame `_frame_parts` were built for; "" for none.
var _frame_id := ""
## The person this body is dressed as (empty for a skin that is not a person).
var _appearance := {}
## Which of the suit's collar, hood and cuffs show (`_update_suit_gear`).
var _suit_gear_on := Vector4(-1.0, -1.0, -1.0, -1.0)
## The helmet `_helmet` was built for; "" while bare-headed.
var _helmet_id := ""
## The helmet lamp's lens (on the model, its own material to light) and its
## beam, kept apart from the skeleton so first person never leaves it out.
var _lamp_lens: MeshInstance3D
var _lamp_beam: SpotLight3D
var _lamp_shown := false
## A walker's tracking beam (`_update_beam`) and how long it has held its aim.
var _beam: MeshInstance3D
var _beam_mat: StandardMaterial3D
var _beam_held := 0.0
var _flames: Array[Node3D] = []
var _burst_left := 0.0
## Jetpack: the push the jets make (actor space, m/s²) and the throttle, in
## g; how long a boost's kick has left, and whether it boosted last frame.
var _jet_push := Vector3(0, 9.8, 0)
var _jet_throttle := 1.0
var _jet_kick_left := 0.0
var _was_boosting := false
## Wings: how far past the glide's speed (0..1), how stalled (0..1) and how
## loaded (0..1) the glide is, and the wingtip vapor (`_Vapor`).
var _wing_fast := 0.0
var _wing_stall := 0.0
var _wing_load := 0.0
## Wings: how far they and the arms are tucked in (0..1), for a dive or a
## climb near straight down or up (`wing_tuck_steep`) or a boost.
var _wing_tuck := 0.0
## Wings: how far the arms reach out to steer them (0 resting, 1 spread).
var _glide_steer := 0.0
var _vapor: _Vapor
## The worn rig's voice, heard by everyone near (`_update_rig_voice`), and
## whether an air dash was running last frame (a boots' dash pops).
var _rig_voice: AudioStreamPlayer3D
var _was_dashing := false
## Boots: the skate's stride (radians round), a kick's spin left (s) and its
## way round, and how far into a dash's tuck the legs are.
var _stride := 0.0
var _spin_left := 0.0
var _spin_dir := 1.0
var _tuck := 0.0
## Secondary motion (`sway_stiffness`): the limbs' pull, actor frame, in g,
## and how fast it is moving; how fast the way the body flies is swinging
## (radians a second, positive turning left); the spine's bones.
var _sway := Vector3.ZERO
var _sway_v := Vector3.ZERO
var _turn_rate := 0.0
## The pilot's intent (`lead_rate`): how hard a turn is asked for (-1..1,
## positive left), the reach (heading frame: the stick's way level, up for a
## climb or a pull), and how far the lead is on at all.
var _lead_turn := 0.0
var _lead_reach := Vector3.ZERO
var _lead_w := 0.0
var _sway_heading := NAN
var _spine_bones: Array[int] = []
var _spread := 0.0
## 0 standing, 1 flying flat.
var _glide := 0.0
## Wings: how far the body has flared out of the glide for a landing, 0 to 1
## (see `flare_height`).
var _flare := 0.0
## Bones the glide pose moves: [from, to] pairs to aim, per side.
var _glide_arms: Array = []
var _glide_legs: Array = []
var _glide_neck := -1
## 0 on the ground, 1 in the air pose; and within it, 0 leaping .. 1 falling
## and 0 ballistic .. 1 hanging from the jets.
var _air := 0.0
## Seconds the weapon stays out in flat flight after shooting or aiming, and
## how far the arms have come off the sides to hold it (0 sides, 1 holding).
var _flight_draw_left := 0.0
var _flight_hold := 0.0
## Riding: how far the gun is down at the side (0 up toward the aim, 1
## lowered); and how far the gun hand holds it lowered at the side this
## frame, flying or riding (`side_hold`).
var _ride_side := 0.0
var _skate_w := 0.0
var _side_w := 0.0
var _air_fall := 0.0
var _air_hang := 0.0
## Boots (see `boot_drag`): the velocity lagging behind the real one (world
## space), how far into the thrust pose the body is (0..1) and how far into
## the forward flying pose, which way the exhaust blows (actor space, level,
## unit) and how hard, in g. `_body_turn` is the body's attitude this frame.
var _vel_lag := Vector3.ZERO
var _boot_w := 0.0
var _boot_hero := 0.0
var _exhaust := Vector3.DOWN
var _thrust_g := 1.0
var _body_turn := Basis.IDENTITY
## 1 at the moment of takeoff, running down to 0 over `takeoff_time`.
var _air_push := 0.0
var _was_airborne := false
## Off the ground by a jump (or a throw), not a step down or a ledge: shown at
## once instead of after `air_grace`.
var _leapt := false
## How deep the landing squat was, and how much of it is left (1..0).
var _land_depth := 0.0
var _land_left := 0.0
## 0 arms trailing wide (wings), 1 arms in at the sides (boost).
var _boost := 0.0
## Which way the body tips (the actor's space, level) times how far, radians.
var _tilt := Vector3.ZERO
## Roll about the body's length: banking into a turn (positive in a left
## turn), and from a sideways air dash (positive to the right).
var _bank := 0.0
var _twist := 0.0
## How far the model is turned to face the way it flies, radians.
var _face := 0.0
var _last_heading := 0.0
## Skating: the heading last frame, and the carve's lean now.
var _skate_heading := NAN
var _run_out := false
var _run_out_left := 0.0
var _skate_carve := 0.0
var _has_heading := false
## The actor's yaw last frame: while the body lies flat in flight its
## attitude is held in the world, not on the view (see `_update_glide`).
var _last_yaw := 0.0
## Free look in a glide: how far the body has rolled to face the view, about
## its own length (PI: on its back, a backstroke, looking behind).
var _look_roll := 0.0
## Free look in a glide: the body starts to roll toward the view once it is
## this far off the way it flies, and lies on its back by `look_roll_full`.
var look_roll_start := 0.6
var look_roll_full := 2.6
var _attack_left := 0.0
var _aim_left := 0.0
## Weapon -> the copy of it worn while holstered (null if it has no model),
## and what they were placed for: the rig, and `_stow_flags`.
var _stowed := {}
var _stowed_rig := ""
var _stowed_flags := 0
## Weapon -> the model node inside its worn copy, which lines up with the
## "Model" node under the weapon's own visual.
var _stowed_models := {}
## The weapon shown in the hand, the weapons the hand visits in turn while
## switching (putting `_in_hand` away first), the active weapon that plan is
## for, and how far into it the hand is.
var _in_hand: Weapon
## Melee weapon -> how far its held model is out (1) or folded away (0).
var _extend := {}
var _plan: Array[Weapon] = []
var _plan_for: Weapon
var _plan_t := 0.0
## The weapon moving between hand and holster now, and how far it has gone
## from the hand (0) to the holster (1).
var _moving: Weapon
var _moving_weight := 0.0
## Makes the model hold its weapon, or null for skins without the bones.
var arm: Node
## The head's parts while first person leaves them out (`hide_head`), and
## the bones that count as the head (the neck and everything above it).
var _head_hidden: Array[VisualInstance3D] = []
var _head_bones := {}
## The phone in the hand, built the first time.
var _phone_prop: Node3D
## What the phone's face shows (`set_phone_screen`); null for lit glass.
var phone_screen: Material
## Matches the legs to the actor's speed and direction.
var locomotion: Node
## A person's hand-keyed melee clips (`MeleeClips`), null for any other body.
var clips: Node
## A beast's own blows (`BeastAttack`), null for any other body.
var beast_attack: Node
## Keeps every joint in a person's range, the last step of each pose
## (`JointLimits`); null for a body whose rig it has no limits for.
var joint_limits: JointLimits
## Bodies posed this many frames apart or closer, and nearer the camera
## than `joint_limit_range` metres (scaled by its zoom, as `detail_ranges`
## are), keep their joint limits; further off a joint past its range is
## too small to see, and the limits cost about 0.1 ms a body.
var joint_limit_step := 1
var joint_limit_range := 8.0
## How far the camera saw this body at its last pose (metres, scaled by
## its zoom; 0 without a camera).
var _seen := 0.0
## Frames between poses now (see `detail_ranges`), frames since the last one
## and the time they add up to.
var _detail_every := 1
var _detail_wait := 0
var _detail_delta := 0.0
## Out of the camera's frame when last posed (`detail_step`).
var _offscreen := false
var _safe_bystander := false
## Posed less than every frame for standing still near the camera
## (`rest_pose_steps`), not for distance: outside `far_poses_per_frame`,
## and posed at once when it moves.
var _rest_paced := false
## Weapon meshes whose shadows are off while the body is far (`_gear_shadows`).
var _unshadowed: Array[GeometryInstance3D] = []
## How the animation and skeleton ran on their own, to go back to.
var _own_modes: Array[int] = [AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE]

func _ready() -> void:
	var skin_name: String = actor.get_meta("look", look.DEFAULT_SKIN)
	var def: Dictionary = look.SKINS.get(skin_name, look.SKINS[look.DEFAULT_SKIN])
	var built: Dictionary = look.character(skin_name, actor.get_meta("appearance", {}), String(actor.name),
			actor.get_meta("uniform", {}))
	if built.is_empty():
		return
	if look.on_workers():
		# Putting a body up is a step by itself: nobody dresses in this frame.
		_wear_frame = Engine.get_process_frames()
	var model: Node3D = built["model"]
	_materials = built["materials"]
	_suit_gear_on = Vector4(-1.0, -1.0, -1.0, -1.0)
	_appearance = built.get("chosen", {})
	add_child(model)
	basis = STANDING

	_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player:
		_take_clips(skin_name, def.get("anims", {}))
		# Sized in the relaxed stand: an idle that bends the knees or
		# spreads the feet (a person's) would otherwise size the body up.
		var sized_in := "stand_legs" if _anims.has("stand_legs") else "idle"
		if _anims.has(sized_in):
			_player.play(_anims[sized_in])
			_player.advance(0.0)
		_play("idle")
	look.stand_model(self, model, def["height"])
	_body_scale = model.scale.y
	if _player:
		_player.advance(0.0)
	_def = def
	_lurk_model = model
	_lurk_base = model.position.y
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	_skeleton = skeleton
	var hung_from := skeleton.get_child_count() if skeleton else 0
	if def.get("chassis", "") == "walker":
		_build_walker()
	if def.get("creature", "") != "":
		_build_creature(str(def["creature"]))
	if def.get("chassis", "") == "android":
		_build_android(def.get("heavy_chassis", false), def.get("core_chassis", false))
	_fold_hung_shadows(hung_from)
	if skeleton and def.get("suit", false):
		_suit_due = true
		if look.on_workers():
			_order("suit", "", [])
		else:
			_put_suit_on()
	if def.get("regalia", "") != "":
		_build_regalia(str(def["regalia"]))
	if def.get("gear", "") != "":
		_build_gear(str(def["gear"]))
	# Before the arm, so the arm's hooks run after the legs have turned.
	locomotion = Locomotion.new()
	locomotion.name = "Locomotion"
	locomotion.actor = actor
	locomotion.skeleton = skeleton
	add_child(locomotion)
	locomotion.setup(def, _player, _anims)
	if skeleton and def.has("grip_bone"):
		arm = WeaponArm.new()
		arm.name = "WeaponArm"
		arm.actor = actor
		arm.skeleton = skeleton
		arm.look = look
		add_child(arm)
		var fist: String = _anims.get("fist", _anims.get("idle_melee", ""))
		# A person's body closes its hand with the grip fitted to each melee
		# model (`Look.grip_clip`); any other body keeps its one fist.
		arm.build = body_build() if _appearance.has("build") else ""
		arm.setup(def, _player.get_animation(fist) if _player and fist != "" else null)
		_teach_arm.call_deferred()
		if _player:
			arm.calibrate(_player.get_animation(_anims["aim_gun"]) if _anims.has("aim_gun") else null,
					_player.get_animation(_anims["idle_melee"]) if _anims.has("idle_melee") else null)
		# After the arm has put the hand on the model's hand.
		skeleton.skeleton_updated.connect(_carry_moving)
		if _appearance.has("build"):
			var keyed := MeleeClips.new()
			keyed.name = "MeleeClips"
			keyed.actor = actor
			keyed.skeleton = skeleton
			keyed.arm = arm
			keyed.locomotion = locomotion
			add_child(keyed)
			if keyed.setup(body_build(), look):
				clips = keyed
			else:
				keyed.queue_free()
	if skeleton:
		# Last, so the phone has the right hand whatever the arm was doing.
		locomotion.add_phone_hook()
		# The emote's arms after it, so a wave takes the hand it needs.
		locomotion.add_emote_hook()
		# The heal's and a reach's hands over everything else.
		locomotion.add_gesture_hook(_anims, _player)
		locomotion.rehold = func() -> void:
			if arm != null:
				arm.hold_weapon()
	if skeleton and def.get("chassis", "") == "android":
		# The gun arm comes up along the aim, after the clip and the legs.
		var aim := WeaponArm.Hook.new()
		aim.name = "ArmAim"
		aim.run = _aim_arm
		skeleton.add_child(aim)
	if skeleton and def.has("attack_set"):
		var attack := BeastAttack.new()
		attack.name = "BeastAttack"
		attack.actor = actor
		attack.skeleton = skeleton
		add_child(attack)
		if attack.setup(str(def["attack_set"])):
			beast_attack = attack
		else:
			attack.queue_free()
	if skeleton:
		_setup_glide_pose(skeleton, def)
		# Last of every hook: whatever the clips and hooks did, no joint
		# shows past a person's range (`JointLimits`).
		_add_joint_limits(skeleton, def)
		skeleton.skeleton_updated.connect(_note_head)

	take_plain(actor)
	actor.health.damaged.connect(_on_damaged)
	plate_wear = PlateWear.new(actor)
	frame_draw_in = FrameDrawIn.new(actor)
	actor.hit_confirmed.connect(_on_hit_confirmed)
	actor.telegraphed.connect(_on_telegraphed)
	actor.flight.burst_fired.connect(_on_burst)
	actor.flight.special_fired.connect(_on_special)
	actor.special_landed.connect(_on_special_landed)
	actor.flight.late_burn_fired.connect(_on_late_burn)
	actor.flight.slope_kick_fired.connect(_on_slope_kick)
	actor.flight.clean_pull_fired.connect(_on_clean_pull)
	for hit: Signal in [actor.flight.late_burn_fired, actor.flight.slope_kick_fired, actor.flight.wall_chain_fired]:
		hit.connect(_burn_clean)
	actor.flight.wingover_fired.connect(_on_wingover)
	actor.landed.connect(_on_landed)
	_mark_storm()
	# A bot far off is drawn as a baked copy (`FarBodies`).
	_enlist_far.call_deferred()


## Stops `actor`'s plain greybox shape being drawn: the capsule stays as its
## body node, whose place and `visible` its skin goes by.
static func take_plain(actor: Actor) -> void:
	if actor.body_mesh == null:
		return
	actor.body_mesh.mesh = null
	for child in actor.body_mesh.get_children():
		if child is MeshInstance3D:
			child.visible = false


## A body is several skinned parts (head, body, legs, feet), each of a few
## materials, and every part's every surface used to cost a draw in every
## sun shadow split. The shadow is drawn instead by one shadow-only copy
## of the parts showing, merged into a single surface on the same skeleton
## and bones, so it has exactly the body's shape and pose; the parts
## themselves cast none. Rebuilt whenever a part comes or goes (a helmet
## hides the head), a few frames later (`Look.shadow_body` merges on another
## thread): until then a new body's parts cast their own, and one that
## changed keeps the shadow it had. A part that is not skinned, or is drawn
## on another layer, keeps its own shadow. View only.
func _update_shadow_body() -> void:
	# Its parts cast their own until all it is to wear is on.
	if _skeleton == null or awaits_gear():
		return
	# Looked at again only when a part came, went or was shown or hidden,
	# and every `SHADOW_RECHECK` frames for anything else (a mesh swapped).
	if _shadow_watch != _skeleton:
		_watch_shadow_parts()
	var frame := Engine.get_process_frames()
	if not _shadow_dirty and frame < _shadow_check_at:
		return
	_shadow_dirty = false
	_shadow_check_at = frame + SHADOW_RECHECK
	var parts: Array[MeshInstance3D] = []
	var key := 17
	for node in _skeleton.get_children():
		var part := node as MeshInstance3D
		if part == null or part == _shadow_body or part.skin == null or part.mesh == null:
			continue
		var shown := part.visible
		if shown and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON or part.has_meta("shadow_merged"):
			# Run every frame: plain integer mixing, no array to hash.
			key = (key * 1000003) ^ part.get_instance_id()
			key = (key * 1000003) ^ (part.mesh.get_instance_id() * 2 + int(shown))
			if shown:
				parts.append(part)
	if key == _shadow_parts and (_shadow_body == null or is_instance_valid(_shadow_body)):
		return
	_shadow_parts = key
	_cast_as_one(parts, key)


## Hangs the merged shadow of `parts`, once it is made.
func _cast_as_one(parts: Array[MeshInstance3D], key: int) -> void:
	var skeleton := _skeleton
	var shaped: Array = await look.shadow_body(parts) if not parts.is_empty() else []
	# Changed again or dressed anew meanwhile: that asks for one of its own.
	if key != _shadow_parts or skeleton != _skeleton or not is_instance_valid(skeleton):
		return
	if parts.any(func(part: Variant) -> bool: return not is_instance_valid(part)):
		_shadow_parts = 0
		return
	if _shadow_body != null and is_instance_valid(_shadow_body):
		_shadow_body.queue_free()
	_shadow_body = null
	for part in parts:
		if part.has_meta("shadow_merged") and (shaped.is_empty() or not (shaped[2] as Array).has(part)):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			part.remove_meta("shadow_merged")
	if shaped.is_empty():
		return
	var body := MeshInstance3D.new()
	body.name = "ShadowBody"
	body.mesh = shaped[0]
	body.skin = shaped[1]
	body.transform = (shaped[2][0] as MeshInstance3D).transform
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_skeleton.add_child(body)
	body.skeleton = body.get_path_to(_skeleton)
	_shadow_body = body
	for part: MeshInstance3D in shaped[2]:
		part.set_meta("shadow_merged", true)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A walker's hull, an exo suit's frame and an android's shell are dozens
## of still pieces hung on bones, and each cast its own shadow in every sun
## shadow split (about 40 draws a body, a split). They cast one instead:
## a shadow-only skinned copy on the same bones (`Look.hung_shadow`), the
## pieces themselves none. Only what the chassis builders hung (from
## skeleton child `from` on) is folded, never a piece that moves on its
## own (the walker's cannon pitches with the aim). View only.
func _fold_hung_shadows(from: int) -> void:
	if _skeleton == null or look == null:
		return
	var attaches: Array = []
	for i in range(from, _skeleton.get_child_count()):
		var attach := _skeleton.get_child(i) as BoneAttachment3D
		if attach == null:
			continue
		attaches.append(attach)
	if attaches.is_empty():
		return
	var shaped: Array = look.hung_shadow(_skeleton, attaches, [_cannon] if _cannon != null else [])
	if shaped.is_empty():
		return
	var shadow := MeshInstance3D.new()
	shadow.name = "HungShadow"
	shadow.mesh = shaped[0]
	shadow.skin = shaped[1]
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_skeleton.add_child(shadow)
	shadow.skeleton = shadow.get_path_to(_skeleton)
	_hung_pieces = shaped[2]
	for piece: MeshInstance3D in shaped[2]:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The pieces folded into the hung shadow, in its order (for checks).
var _hung_pieces: Array[MeshInstance3D] = []


## The shadow of the pieces hung on the bones (for checks), or null.
func hung_shadow() -> MeshInstance3D:
	return _skeleton.get_node_or_null("HungShadow") as MeshInstance3D if _skeleton else null


## How many frames the shadow body goes without a look when nothing it
## watches has changed (`_update_shadow_body`).
const SHADOW_RECHECK := 30
var _shadow_dirty := true
var _shadow_check_at := 0
var _shadow_watch: Skeleton3D


func _watch_shadow_parts() -> void:
	_shadow_watch = _skeleton
	_shadow_dirty = true
	_skeleton.child_entered_tree.connect(_on_skeleton_child)
	_skeleton.child_exiting_tree.connect(_on_skeleton_child)
	for node in _skeleton.get_children():
		_on_skeleton_child(node)


func _on_skeleton_child(node: Node) -> void:
	_shadow_dirty = true
	if node is MeshInstance3D and not node.visibility_changed.is_connected(_mark_shadow):
		node.visibility_changed.connect(_mark_shadow)


func _mark_shadow() -> void:
	_shadow_dirty = true


## The body's one-piece shadow (for checks), or null.
func shadow_body() -> MeshInstance3D:
	return _shadow_body if _shadow_body != null and is_instance_valid(_shadow_body) else null


## Faction rim and a lighter fog on this body, its gear and its weapons.
func _mark_storm() -> void:
	if actor == null or look == null:
		return
	look.mark_storm_readable(actor, look.storm_accent(actor.body_color))


## Clips a body asks its library for besides the ones its skin names: the
## long dives a roll is mixed with (`_show_roll`).
const MIXED_IN: Array[String] = ["Dive", "Dive_Right"]


## Finds the clips `anims` names (key -> short name, "Run" for "Human|Run") and
## has the body play from a library of only those, shared by every body in
## the skin `skin_name` and kept with the library they came in. Godot goes
## through every clip a body could play when it first plays one: 2.5 ms a
## body for the pack's 292 clips, half a millisecond for the 60 or so a
## person has a use for.
func _take_clips(skin_name: String, anims: Dictionary) -> void:
	var whole := _player.get_animation_library("") if _player.has_animation_library("") else null
	if whole == null:
		return
	var by_skin: Dictionary = whole.get_meta("clips_by_skin", {})
	if not by_skin.has(skin_name):
		by_skin[skin_name] = _clips_of(whole, anims)
		whole.set_meta("clips_by_skin", by_skin)
	_anims.assign(by_skin[skin_name][1])
	_player.remove_animation_library("")
	_player.add_animation_library("", by_skin[skin_name][0])


## The clips of `whole` that `anims` names: [a library of only those, key ->
## clip], the first of each short name.
static func _clips_of(whole: AnimationLibrary, anims: Dictionary) -> Array:
	var named := {}
	for clip in whole.get_animation_list():
		var short := String(clip).get_slice("|", String(clip).get_slice_count("|") - 1)
		if not named.has(short):
			named[short] = clip
	var few := AnimationLibrary.new()
	var found := {}
	for pose: String in anims:
		if not named.has(anims[pose]):
			continue
		var clip: StringName = named[anims[pose]]
		found[pose] = String(clip)
		var anim := whole.get_animation(clip)
		if not few.has_animation(clip):
			few.add_animation(clip, anim)
		if pose not in ["death", "death_forward", "attack", "roll", "roll_right", "backstep", "backstep_right", "kick", "fist", "knock_fall", "knock_rise",
				"vault", "mantle"] \
				and not pose.begins_with("hit_") and not pose.begins_with("pickup_") and not pose.begins_with("jump_"):
			# Only where it does not loop yet: the clips are shared, and
			# setting one, even to what it was, has every body playing
			# from them go through all its clips again.
			if anim.loop_mode != Animation.LOOP_LINEAR:
				anim.loop_mode = Animation.LOOP_LINEAR
	for clip in MIXED_IN:
		if whole.has_animation(clip) and not few.has_animation(clip):
			few.add_animation(clip, whole.get_animation(clip))
	return [few, found]


## Dead: the body falls the way the killing hit pushed it, read once from
## its mark (`Actor.hit_mark`, which the authority leaves on the killing
## hit and sends in the state, so every view drops it the same way). Shot
## from the front half it falls back ("death"), from behind forward
## ("death_forward", where the body has one), and the whole body turns, by
## up to `death_turn_most` radians, so it goes down away from the shot
## (`Locomotion.death_turn`). A death with no place (`Actor.HIT_NONE`)
## falls back, unturned.
func _death_fall() -> void:
	if _death_key == "":
		_death_key = "death"
		var turn := 0.0
		if Actor.hit_zone(actor.hit_mark) != Actor.HIT_NONE and _anims.has("death"):
			var way := wrapf(Actor.hit_way(actor.hit_mark), -PI, PI)
			# A shot square from the side (the mark's steps land on it
			# exactly) still falls back, turned.
			if absf(way) > PI * 0.5 + 0.01 and _anims.has("death_forward"):
				_death_key = "death_forward"
				way = wrapf(way + PI, -PI, PI)
			# Turned to face the shot (`hit_way` counts toward the right,
			# a turn toward the left): the back clip then falls away from it.
			turn = clampf(-way, -death_turn_most, death_turn_most)
		locomotion.death_turn = turn
	_play(_death_key)


## Knocked off the feet (`Actor.knock_down`). A body with its own clips
## (`knock_fall`, `knock_rise`: a person's) is thrown back onto the ground,
## lies there and pushes itself up, the fall and the rise sped to fit the
## knockdown. Any other body plays the death clip's fall, holds it and plays
## it back up. Timed by what is left of the knockdown, so every view shows
## the same moment.
func _show_knocked_down() -> void:
	var total := maxf(actor.knocked_time, 0.01)
	var since := total - actor.knocked_left
	if _anims.has("knock_fall") and _anims.has("knock_rise"):
		var rise := minf(knock_rise_time, total * 0.5)
		var fall := minf(knock_fall_time, total - rise)
		if actor.knocked_left > rise:
			# Played at the speed it runs, not held still: a still player
			# never finishes the blend in from the stand.
			var length := _player.get_animation(_anims["knock_fall"]).length
			_play("knock_fall", length / maxf(fall, 0.01))
			_player.seek(length * clampf(since / maxf(fall, 0.01), 0.0, 1.0), true)
		else:
			var length := _player.get_animation(_anims["knock_rise"]).length
			var to := minf(knock_rise_to, length)
			var from := minf(knock_rise_from, to)
			var t := 1.0 - clampf(actor.knocked_left / maxf(rise, 0.01), 0.0, 1.0)
			_play("knock_rise", (to - from) / maxf(rise, 0.01))
			_player.seek(from + (to - from) * t, true)
		return
	_play("death", 0.0)
	var length := _player.current_animation_length
	var t := minf(clampf(since / maxf(knock_fall_time, 0.01), 0.0, 1.0),
			clampf(actor.knocked_left / maxf(knock_rise_time, 0.01), 0.0, 1.0))
	_player.seek(length * knock_depth * (1.0 - (1.0 - t) * (1.0 - t)), true)


## Plays a clip at a speed, negative to play it backwards. Moving from one
## walk or run clip to another keeps the point in the stride. `blend_in`
## sets the blend's length, in seconds, over the usual one for the change.
func _play(key: String, speed := 1.0, blend_in := -1.0) -> void:
	if _player == null or not _anims.has(key):
		return
	var was := _player.speed_scale
	_player.speed_scale = speed
	if key in STANDS:
		# The run fading out under a stand keeps the pace it had come down to:
		# sped up again to the stand's, its legs kicked on through the stop.
		if _current in GAITS:
			_stand_pace = absf(was)
		elif _current in ROLLS:
			_stand_pace = 1.0
		_player.speed_scale = _stand_pace
	_current_sign = signf(speed) if speed != 0.0 else 1.0
	if _current == key:
		return
	var phase := -1.0
	if _current in GAITS and key in GAITS and _player.current_animation_length > 0.0:
		phase = _player.current_animation_position / _player.current_animation_length
	var previous := _current
	_current = key
	if locomotion:
		locomotion.current_anim = _anims[key]
	var blend := gait_blend if phase >= 0.0 else cut_blend
	if key in STANDS or previous in STANDS:
		blend = start_blend if key in GAITS else stand_blend
	if previous in ROLLS:
		blend = roll_out_blend
	if blend_in >= 0.0:
		blend = blend_in
	_player.play(_anims[key], blend)
	if phase >= 0.0:
		_player.seek((locomotion.matched_phase(previous, key, phase) if locomotion else phase) * _player.current_animation_length)
	elif key in GAITS and previous in ROLLS:
		# The run goes on from the foot the roll is stepping onto.
		var length := _player.current_animation_length
		_player.seek(fposmod((0.0 if previous in ["roll", "backstep"] else 0.5) * length - roll_step_in * absf(speed), length))
	elif key in GAITS and previous in STANDS and locomotion:
		_player.seek(locomotion.first_step(key, _player.current_animation_length) * _player.current_animation_length)


## The ground dodge, the way the move keys sent it: a roll, a short one out of
## a stand and a long dive out of a sprint (`roll_dive`), pushed off the foot
## that is coming down, or going back a step off the front foot
## (`Actor._steps_back`). As it leaves the ground the whole body turns to its way
## (`Locomotion.roll_turn`) and it turns back to the aim once it is on its feet.
func _show_roll() -> void:
	var heading := actor.roll_heading()
	if not _current in ROLLS or actor.dodge_left > _roll_left_was:
		var left := _foot_ahead(heading) > 0.0
		if actor.dodge_shown == "backstep":
			_roll_key = "backstep" if left else "backstep_right"
		else:
			_roll_key = "roll" if left else "roll_right"
			var library := _player.get_animation_library("")
			var clip := "Roll" if left else "Roll_Right"
			if library != null and library.has_animation(clip):
				_anims[_roll_key] = Look.mixed_clip(library, clip, "Dive" if left else "Dive_Right",
						inverse_lerp(roll_dive.x, roll_dive.y, actor.dodge_entry))
		if not _anims.has(_roll_key):
			_roll_key = "roll"
		# Straight out of another roll the same clip starts over.
		_current = "" if _current == _roll_key else _current
		_play(_roll_key, 1.0, roll_blend)
		_player.seek(0.0, true)
		_roll_turn_was = _roll_turn(heading)
	_roll_left_was = actor.dodge_left
	# Kept on the side it began, so it never flips round the other way as the
	# aim wavers.
	var turn := _roll_turn_was + angle_difference(_roll_turn_was, _roll_turn(heading))
	_roll_turn_was = turn
	var done := 1.0 - actor.dodge_left / maxf(actor.dodge_time, 0.001)
	locomotion.roll_turn = turn * smoothstep(0.0, roll_turn_in, done) * (1.0 - smoothstep(roll_turn_out, 1.0, done))


## How far a dodge toward `heading` (radians, positive to the left) turns the body.
func _roll_turn(heading: float) -> float:
	return heading if actor.dodge_shown != "backstep" else wrapf(heading - PI, -PI, PI) * step_turn


## Which foot a dodge toward `heading` pushes off, 1 the left and -1 the right:
## the one further along its way, about to come down under the body (stepping
## back, the front one). From a stand, a roll to a side goes over that shoulder.
func _foot_ahead(heading: float) -> float:
	var back := actor.dodge_shown == "backstep"
	if _skeleton == null or (not back and actor.dodge_entry < actor.turn_in_from and absf(heading) > 0.35):
		return 1.0 if heading >= 0.0 else -1.0
	var left := _skeleton.find_bone("Foot.L")
	var right := _skeleton.find_bone("Foot.R")
	if left < 0 or right < 0:
		return 1.0
	# (The model faces its own +Z, its left at +X.)
	var way := Vector3.BACK if back else Vector3(sin(heading), 0.0, cos(heading))
	var by := _skeleton.get_bone_global_pose(left).origin - _skeleton.get_bone_global_pose(right).origin
	return 1.0 if by.dot(way) >= 0.0 else -1.0


func _process(delta: float) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var held := _impact_hold > 0.0
	if held:
		# A blow landing on this body holds it for a moment with the
		# striker's blade (`hold_impact`): its pose barely moves.
		_impact_hold -= delta
		delta *= impact_slow
	_steady_eyes(delta)
	# A body whose gun holds a lock before it fires shows the beam it holds.
	if _def.get("beam", false) or float(actor.get_meta("lock_time", 0.0)) > 0.0:
		_update_beam(delta)
		_aim_cannon()
	_stand_pace = move_toward(_stand_pace, 1.0, delta / stand_blend * 0.5)
	_detail_delta += delta
	_detail_wait += 1
	# One posed rarely for standing still is posed at once when it moves.
	var arrived := _returning or (_offscreen and _comes_into_frame()) or (_rest_paced and not actor.at_rest())
	_returning = false
	if not arrived and (_detail_wait < _detail_every or (_detail_every > 1 and not _rest_paced and not _take_pose_budget())):
		# Stowed gear rides the bones, not the hidden weapon holder. Preserve
		# the hand during draws, toy throws and any visible held action.
		if _safe_bystander and actor.weapons_locked and actor.active_weapon_index == -1 \
				and _in_hand == null and _plan.is_empty() and _toy_prop == null and actor.toy_in_hand == "":
			return
		# The actor puts its hand back every tick; keep the weapon on the
		# model's hand as it was last posed. The bones read back here are
		# the clip's, not where the arm reached (an aimed gun, a look over),
		# so the hand goes where it was last shown, carried with the actor.
		if arm != null and _skeleton != null:
			arm.hold_shown()
		return
	var step := _detail_delta
	_detail_delta = 0.0
	_detail_wait = 0
	_set_detail(detail_step())
	if arrived and _detail_every > 1:
		# Bodies a turn of the view brings in all come in on one frame;
		# spread their next poses out again, as `_set_detail` does.
		_detail_wait = int(get_instance_id() % _detail_every)
	if arm != null:
		# The arm's finer work (steering a swinging arm clear of the trunk)
		# only shows on a body posed every frame.
		arm.fine = _detail_every == 1
	if locomotion:
		locomotion.plant_fine = _detail_every == 1
		# Out of frame close by as well, or the feet would jump to the
		# ground as the view turns to them.
		locomotion.fit_fine = _detail_every <= maxi(detail_steps[1], offscreen_near_step)
	if joint_limits != null:
		var keeps := _detail_every <= joint_limit_step and _seen < joint_limit_range
		joint_limits.step = step if joint_limits.limit_enabled else -1.0
		joint_limits.limit_enabled = keeps
		# A gun is placed by its aim, and a weapon in both hands by both: the
		# hand on either keeps its hold. Any other hand may ease round.
		var held_now := actor.get_active_weapon()
		var one_hand: bool = held_now is MeleeWeapon and not (held_now as MeleeWeapon).is_two_handed()
		joint_limits.eased_hands[0] = arm == null or not (arm.off_hand_on_gun() if held_now is Gun else arm.off_hand_on_handle())
		# Never through a cut: the edge leads it (`WeaponArm.clip_hands`).
		joint_limits.eased_hands[1] = held_now == null or (one_hand and not arm.cutting() \
				and (not (held_now as MeleeWeapon).is_busy() or (clips != null and clips.covers(held_now))))
		var blade := held_now == null or held_now is MeleeWeapon
		joint_limits.wrists_give[0] = blade or joint_limits.eased_hands[0]
		joint_limits.wrists_give[1] = blade
		joint_limits.free_arms = blade and not actor.is_dead
		joint_limits.trunk_depth = arm.trunk_depth if arm != null else Callable()
		joint_limits.wrist_past[0] = 0.0 if held_now == null or one_hand else 0.25
		joint_limits.wrist_past[1] = 0.0 if held_now == null else 0.25
		joint_limits.trunk_slack = 0.0 if one_hand else (0.05 if held_now == null else 0.02)
		joint_limits.loose[0] = one_hand and arm != null and arm.swings_free()
		if not joint_limits.active:
			joint_limits.active = true
	_update(step)
	if held and _player:
		_player.speed_scale *= impact_slow
	if _detail_every > 1:
		if _player:
			_player.advance(step)
		if _skeleton:
			_skeleton.advance(step)
	if arm != null:
		arm.step(step)
	if clips != null:
		clips.step(step)
	if beast_attack != null:
		beast_attack.step(step)


## How deep an arm posed shoulder, elbow, wrist is in the rig worn, while the
## flight's poses are kept clear of it (`_keep_clear_of_rig`).
func _rig_depth(shoulder: Vector3, elbow: Vector3, hand: Vector3) -> float:
	var deep := 0.0
	var frame := _skeleton.global_transform
	var root := frame * shoulder
	for at: Vector3 in [shoulder.lerp(elbow, 0.75), elbow, elbow.lerp(hand, 0.5)]:
		for shape: Dictionary in _rig_kept:
			if shape.own < 0:
				deep = maxf(deep, rig_push(shape, frame * at, rig_clear_arm - 0.01, root).length())
	return deep


## Which way the handle of a weapon for both hands runs, in the skeleton's
## space, for the hands' turn on it (`JointLimits._round_haft`).
func _haft_way() -> Vector3:
	if arm == null:
		return Vector3.ZERO
	joint_limits.haft_both = arm.haft_both()
	if joint_limits.haft_both:
		joint_limits.haft_fist = arm._off_hold_point
	var way: Vector3 = arm.haft_way()
	joint_limits.haft_at = arm.haft_at()
	joint_limits.haft_axis = arm.handle_axis()
	return way


## The hand eased round (`JointLimits._steady_hand`): a blade in it goes with
## it.
func _rehold() -> void:
	if arm != null and actor.get_active_weapon() is MeleeWeapon:
		arm.hold_weapon()


## A body posed less than every frame, due now: whether this frame's share
## of such poses (`far_poses_per_frame`) still has room for it, or it has
## waited twice its step already.
func _take_pose_budget() -> bool:
	var frame := Engine.get_process_frames()
	if frame != _budget_frame:
		_budget_frame = frame
		_budget_left = far_poses_per_frame
	if _budget_left <= 0 and _detail_wait < _detail_every * 2:
		return false
	_budget_left -= 1
	return true


## How many frames apart this body is posed, from how far it is from the
## camera, how far the camera is zoomed in and whether it frames the body at
## all. Every frame without a camera.
func detail_step() -> int:
	_offscreen = false
	_safe_bystander = false
	_rest_paced = false
	_seen = 0.0
	if not is_inside_tree():
		return 1
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return 1
	var seen := camera.global_position.distance_to(global_position) \
			* tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(detail_fov) * 0.5)
	_seen = seen
	# Use the same zoom-adjusted ranges for visitors as for the locals.
	# Check here because dressing can precede assignment of the local player.
	var raid := Raid.of(actor)
	_safe_bystander = raid != null and raid.world != null and raid.world.safe_zone and raid.player != actor
	var ranges := PlazaLocals.DETAIL_RANGES if _safe_bystander else detail_ranges
	if not framed_by(camera):
		_offscreen = true
		if _safe_bystander and seen >= PlazaLocals.FAR_RANGE:
			return offscreen_step * 2
		return offscreen_near_step if seen < ranges[0] else offscreen_step
	# Someone standing about in a safe zone, stepped every few ticks for it
	# (`WorldDef.rest_thin`), is posed by `rest_pose_steps` however near.
	var least := rest_pose_step(seen) if _safe_bystander and actor.tick_every > 1 and actor.at_rest() else 1
	for i in ranges.size():
		if seen < ranges[i]:
			var step: int = detail_steps[mini(i, detail_steps.size() - 1)]
			# Paced for resting, not for distance: it keeps to its own beat
			# and leaves the far poses' share to bodies far off.
			_rest_paced = least > step
			return maxi(step, least)
	_rest_paced = least > detail_steps[-1]
	return maxi(detail_steps[-1], least)


## How many frames apart someone standing about in a safe zone is posed
## at the most, `seen` metres off (`rest_pose_ranges`).
func rest_pose_step(seen: float) -> int:
	for i in mini(rest_pose_ranges.size(), rest_pose_steps.size()):
		if seen < rest_pose_ranges[i]:
			return maxi(rest_pose_steps[i], 1)
	return maxi(rest_pose_steps[-1], 1) if not rest_pose_steps.is_empty() else 1


## Whether any of the body is inside `camera`'s view: a ball round it as
## tall as it stands, with room for what it holds or wears.
func framed_by(camera: Camera3D) -> bool:
	var height := actor.body_height() if actor != null and is_instance_valid(actor) else 1.8
	var centre := global_position + Vector3.UP * height * 0.5
	var radius := height * 0.5 + 1.0
	for plane in camera.get_frustum():
		if plane.distance_to(centre) > radius:
			return false
	return true


## A body posed less often for being out of frame, now in it: posed at once,
## so a turn of the view never finds it standing still.
func _comes_into_frame() -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and framed_by(camera)


## Posed every frame, the model's animation and skeleton run on their own as
## usual; posed less often, `_process` steps them by hand.
func _set_detail(every: int) -> void:
	every = maxi(every, 1)
	if (every > 1) == (_detail_every > 1):
		_detail_every = every
		return
	_detail_every = every
	if _player:
		if every > 1:
			_own_modes[0] = _player.callback_mode_process
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if every > 1 \
				else _own_modes[0]
	if _skeleton:
		if every > 1:
			_own_modes[1] = _skeleton.modifier_callback_mode_process
		_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if every > 1 \
				else _own_modes[1]
	if every > 1:
		# Spread the bodies out, so they do not all take their step together.
		_detail_wait = int(get_instance_id() % every)
	_gear_shadows(every == 1)


func _enlist_far() -> void:
	FarBodies.enlist(self)


## Whether this body can be drawn as a baked copy now (`FarBodies`): only
## what the copy's poses show (on foot, standing, running, aiming, kneeling
## or fallen), and nothing worn or held that a copy would leave out.
func can_go_far() -> bool:
	if worn_view or _impact_hold > 0.0 or actor.vehicle != null or actor.is_cloaked() or awaits_gear():
		return false
	if chip_view != null and chip_view.busy():
		return false
	if relic_view != null and relic_view.busy():
		return false
	if actor.is_dead:
		return true
	return actor.knocked_left <= 0.0 and actor.dodge_left <= 0.0 and actor.vault_left <= 0.0 \
			and actor.materialize_left <= 0.0 \
			and not phone_busy() and not toy_up() and not healing()


## A vault or mantle (`Actor.vault_kind`): its clip timed to it, the body
## the clip's own (arms, legs and weapon riding the hand, as in a roll), in
## first and third person alike. The clips are in place: the vault's hips
## rise over an obstacle about `vault_clip_height` tall while the feet stay
## down, and the mantle's arms push up while the body stays where it is.
## So the body is drawn (`Locomotion.vault_lift`) on a floor of its own
## rather than on the actor's path: a vault's stays down, lifted by how
## much taller than the clip's the obstacle is and eased onto the landing
## at the end; a mantle's rises from the start to the top over
## `mantle_rise` of the clip.
func _show_vault() -> void:
	var kind := actor.vault_kind
	if _current != kind:
		var length := _player.get_animation(_anims[kind]).length
		_play(kind, length / maxf(actor.vault_length, 0.05))
		_player.seek(0.0, true)
	# Where it is this frame: the body is shown between its last two ticks
	# (`ShownMotion`), so the floor is taken at the same moment.
	var tick := 1.0 / float(Engine.physics_ticks_per_second)
	var behind := (1.0 - Engine.get_physics_interpolation_fraction()) * tick if actor.tick_every <= 1 else 0.0
	var done := clampf(actor.vault_done() - behind / maxf(actor.vault_length, 0.05), 0.0, 1.0)
	var start := actor.vault_from.y
	var floor_y := start
	if kind == "vault":
		var over := (actor.vault_top - start) - vault_clip_height
		var bump := smoothstep(0.0, 0.35, done) * (1.0 - smoothstep(0.6, 0.95, done))
		floor_y += over * bump + (actor.vault_to.y - start) * smoothstep(0.55, 1.0, done)
	else:
		floor_y += (actor.vault_top - start) * smoothstep(mantle_rise.x, mantle_rise.y, done)
	locomotion.vault_lift = floor_y - actor.global_position.y


## What this body looks like from far off, for its baked copy
## (`FarBodies`): its skin, colours, worn gear and the weapon in its hands.
## Bodies alike in all of these share their poses, whatever their build and
## height (a copy is scaled to the body's height; at 20 pixels tall a build
## does not show). "" before it has been dressed and posed.
func far_key() -> String:
	if _poses_done == 0 or _def.is_empty():
		return ""
	var weapon := actor.get_active_weapon()
	var held := ""
	if weapon != null:
		held = "%d:%s:%s" % [actor.active_weapon_index, weapon.item_id, weapon.display_name]
	return "%s|%d|%s|%s|%s|%s|%s" % [actor.get_meta("look", ""), str(actor.get_meta("uniform", {})).hash(),
			actor.body_color.to_html(), _helmet_id, _frame_id, _pack_key.get_slice("|", 0), held]


## This body's own colours for a baked copy drawn in them (`FarBodies`,
## `far_body.gdshader`): its undersuit's top, its legs' and its skin tone,
## each sRGB packed as 1 + r * 65536 + g * 256 + b (0 to 255 each), which a
## 32-bit float holds exactly; 0 for one it does not have (the copy keeps
## the baked one). Alpha 1.
func far_colours() -> Color:
	var top := _part_suit("PartBody")
	var legs := _part_suit("PartLegs")
	if legs.a <= 0.0:
		legs = top
	var skin := Color(0, 0, 0, 0)
	for mat in _materials:
		if int(mat.get_shader_parameter("surface_kind") if mat.get_shader_parameter("surface_kind") != null else 0) == 1:
			var tone: Variant = mat.get_shader_parameter("recolor")
			if tone is Color:
				skin = Color(tone.r, tone.g, tone.b, 1.0)
				break
	return Color(_packed(top), _packed(legs), _packed(skin), 1.0)


static func _packed(colour: Color) -> float:
	return 1.0 + colour.r8 * 65536 + colour.g8 * 256 + colour.b8 if colour.a > 0.0 else 0.0


func _part_suit(part: String) -> Color:
	var mi := find_child(part, true, false) as MeshInstance3D
	if mi == null or mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return Color(0, 0, 0, 0)
	var mat := mi.get_active_material(0) as ShaderMaterial
	if mat == null:
		return Color(0, 0, 0, 0)
	var suit: Variant = mat.get_shader_parameter("suit")
	var colour: Variant = mat.get_shader_parameter("suit_color")
	if not (suit is float or suit is int) or float(suit) <= 0.0 or not colour is Color:
		return Color(0, 0, 0, 0)
	return Color(colour.r, colour.g, colour.b, 1.0)


## Put out of sight and left unposed while a baked copy stands in for it
## (`FarBodies`): its animation, skeleton, arm and shown motion all stop.
func go_far() -> void:
	if far:
		return
	far = true
	_set_detail(maxi(offscreen_step, 2))
	set_process(false)
	visible = false
	actor.hand.visible = false
	var shown := ShownMotion.of(actor)
	if shown != null:
		shown.restore()
		shown.set_process(false)


## A real body again, posed at once.
func come_near() -> void:
	if not far:
		return
	far = false
	set_process(true)
	visible = actor.body_mesh.visible if actor.body_mesh else true
	actor.hand.visible = not actor.is_dead
	var shown := ShownMotion.of(actor)
	if shown != null:
		shown.set_process(true)
	# Posed on its next frame, by however long it has been far, at most a
	# moment (its springs need no long step).
	_detail_wait = 1 << 20
	_detail_delta = minf(_detail_delta, 0.1)
	_returning = true


## Weapons, a helmet and armor plates cast shadows only on a body posed
## every frame (close by): further out their shadow is a few pixels inside
## the body's own, but each costs a draw in every shadow split. Only what
## cast a shadow before is switched back on.
func _gear_shadows(on: bool) -> void:
	if on:
		for node in _unshadowed:
			if is_instance_valid(node):
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_unshadowed.clear()
		return
	var holders: Array[Node] = []
	for weapon in actor.weapons:
		if weapon.visual:
			holders.append(weapon.visual)
	for worn: Variant in _stowed.values():
		if worn != null and is_instance_valid(worn):
			holders.append(worn)
	for held: Node3D in [_helmet, _helmet_clip, _helmet_carry]:
		if held != null and is_instance_valid(held):
			holders.append(held)
	for part: Variant in _frame_parts:
		if part != null and is_instance_valid(part):
			holders.append(part)
	for part: Variant in _pack_extra + [_pack_part]:
		if part != null and is_instance_valid(part):
			holders.append(part)
	for holder in holders:
		for node in holder.find_children("*", "GeometryInstance3D", true, false):
			var geometry := node as GeometryInstance3D
			if geometry.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
				geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_unshadowed.append(geometry)


func _update(delta: float) -> void:
	_poses_done += 1
	_finish_laying()
	if actor.body_mesh:
		visible = actor.body_mesh.visible
	if actor.weapons.size() != _weapons_seen or _has_bare_weapon():
		_dress_weapons()
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_set_flash(0.0)
	# A reload needs both hands on the gun, as shooting and aiming do.
	var reloading := actor.get_active_weapon() is Gun and (actor.get_active_weapon() as Gun).is_reloading()
	_flight_draw_left = aim_hold if actor.cmd.primary or actor.cmd.secondary or reloading \
			else maxf(_flight_draw_left - delta, 0.0)
	_flight_hold = move_toward(_flight_hold, 1.0 if _flight_draw_left > 0.0 else 0.0, glide_blend * delta)
	_update_side_hold(delta)
	_update_boot_thrust(delta)
	_update_sway(delta)
	_update_rig(delta)
	_update_glide(delta)
	flight_body.step(delta, smoothstep(0.0, 1.0, _air_hang) * smoothstep(0.0, 1.0, _air) * (1.0 - smoothstep(0.0, 1.0, _limb_glide())),
			actor.velocity, is_airborne() and not actor.is_dead and actor.vehicle == null)
	_update_stowed()
	_update_switch(delta)
	if _suit_due:
		_put_suit_on()
	_update_helmet()
	_update_lamp()
	_update_shadow_body()
	_update_frame()
	frame_draw_in.step(delta, _frame_parts, _frame_laid, plate_wear, not _cloaked)
	if not _cloaked:
		plate_wear.step(delta)
	_update_pack()
	_update_suit_gear()
	_fit_worn()
	_update_vitals()
	_update_phone()
	_update_watch_glow(delta)
	_update_chip(delta)
	_update_relic(delta)
	_update_cloak(delta)
	_update_breath(delta)
	_update_boosts(delta)
	_update_worn(delta)
	_update_materialize()
	_update_weapon_hum()
	_update_barrels(delta)
	_update_toy(delta)
	_update_bark(delta)
	_update_lurk(delta)
	_aim_left = maxf(_aim_left - delta, 0.0)
	var weapon := actor.get_active_weapon()
	if phone_busy() or toy_up() or healing():
		# Hands on the phone, a toy or a bandage: stand as if empty-handed.
		weapon = null
	var melee := weapon as MeleeWeapon
	if weapon is Gun:
		_hold_up(actor.cmd.primary, actor.cmd.secondary)
	if not _android_parts.is_empty():
		_update_arm_weapon()
		var raised := weapon is Gun and not actor.is_dead and (_aim_left > 0.0 or actor.cmd.secondary)
		_arm_raise = move_toward(_arm_raise, 1.0 if raised else 0.0, arm_raise_rate * delta)
	if locomotion == null:
		return
	_update_ride()
	locomotion.healing = healing()
	locomotion.kicking = _current == "kick"
	locomotion.update(delta)
	locomotion.twist_target = 0.0
	locomotion.roll_turn = 0.0
	locomotion.vault_lift = 0.0
	locomotion.stride_target = 1.0
	locomotion.overlay = false
	locomotion.stand_legs = false
	locomotion.stand_legs_hips = true
	locomotion.air_legs = false
	locomotion.crouch_legs = false
	ActionPose.of(actor).carry_wanted = false
	if actor.is_dead:
		_death_fall()
		return
	_death_key = ""
	locomotion.death_turn = 0.0
	if actor.knocked_left > 0.0 and _anims.has("death"):
		_show_knocked_down()
		return
	if actor.dodge_left > 0.0 and actor.dodge_shown in ["roll", "backstep"] and _anims.has("roll"):
		_show_roll()
		return
	if actor.vault_left > 0.0 and _anims.has(actor.vault_kind):
		_show_vault()
		return
	if locomotion.kneeling() and _anims.has("pickup_low"):
		# Down on a knee for a bag on the ground: the clip has the whole
		# body, and the arms reach from it (`Locomotion._gesture_pose`).
		if _current != "pickup_low":
			_play("pickup_low", locomotion.reach_kneel_speed)
			_player.seek(0.0, true)
		return
	var kicker := actor.kicking_weapon() if weapon != null else null
	if kicker and not kicker.slide_kicking and _current != "kick" and _anims.has("kick"):
		# The kick is the body's: the clip has the legs, timed to land with it.
		# A gun in hand kicks too (`Gun._kick`); a slide kick is the slide's
		# own lead leg, so no clip plays over it.
		var kick_time := kicker.kick_time()
		_attack_left = kick_time
		_current = ""
		_play("kick", _player.get_animation(_anims["kick"]).length / maxf(kick_time, 0.05))
		_player.seek(0.0, true)
	if actor.airborne_time <= 0.0:
		_leapt = false
	elif actor.velocity.y > leapt_from:
		_leapt = true
	var airborne := is_airborne()
	if airborne and not _was_airborne:
		locomotion.leave_ground(_player.current_animation_position / _player.current_animation_length \
				if _current in GAITS and _player.current_animation_length > 0.0 else -1.0)
	var moving_horiz := Vector2(actor.velocity.x, actor.velocity.z).length()
	var standing_lunge := melee != null and melee.is_lunging() and melee.lunge_walk < 0.6
	var moving_attack := not standing_lunge and moving_horiz > 0.6
	if _current == "attack" and (melee == null or actor.stagger_left > 0.0 or actor.knocked_left > 0.0 \
			or (not melee.is_winding_up() and melee.swing_arc() < 0.0 and melee.recover_progress() < 0.0) \
			or actor.crouched or actor.is_sliding() or airborne):
		_attack_left = 0.0
		_current = ""
	# A person's sword/fist cuts are the hand-keyed clips' (`MeleeClips`).
	# Other melee weapons (katana, axe, hammer, knife, spears) only use the
	# full-body legacy swing clip while standing still on foot; on the move,
	# crouched, sliding or airborne, gait drives the legs cleanly underneath.
	# Played again as it runs out, not a frame later: that frame's gait
	# threw the trunk round and back between two blows of a string.
	if melee and melee.is_winding_up() and not melee.is_kicking() and _attack_left - delta <= 0.0 \
			and (clips == null or not clips.covers(melee)) and beast_attack == null \
			and not moving_attack and not actor.crouched and not actor.is_sliding() and not airborne:
		_attack_left = 0.6
		_current = ""
		_play("attack", 1.3)
	_attack_left -= delta
	if _current == "attack" and melee != null and melee.swing_arc() >= 0.0:
		# Never let go of in the middle of the blow, for the same reason.
		_attack_left = maxf(_attack_left, 0.001)
	if _attack_left > 0.0:
		# The swing's clip is the old body's, its legs set wide: a blade
		# swings over the relaxed stand's legs, and its footwork and stance
		# (`Locomotion._fight_pose`) step them. The kick keeps its own legs.
		if _current == "attack":
			locomotion.stand_legs = true
			locomotion.stand_legs_hips = false
		return
	# In a fight (shooting, aiming, reloading, or just after) the gun stays up
	# on the move, pointing where it shoots; out of one it is carried.
	var armed := weapon != null and melee == null and _anims.has("move_gun") and in_fight(weapon)
	# Read from velocity alone, so a remote player, whose velocity comes with
	# each state from the server, moves its legs the same as a local one.
	# Fighting on the move, the body shuffles in its stance instead, on steps
	# of its own (`MeleeClips.shuffles`).
	var gait: Dictionary = {} if actor.vehicle != null or _glide > 0.0 or (clips != null and clips.shuffles()) else \
			locomotion.choose_now(armed, _current, _current_sign, _sprinting(weapon))
	# Crouched on the ground, the hips and legs take the pack's crouch
	# under whatever the arms are doing (`Locomotion._crouch_legs_clip`).
	locomotion.crouch_legs = actor.crouched and not airborne and not actor.is_sliding() \
			and actor.vehicle == null and _glide <= 0.0
	_update_air(delta, airborne)
	if actor.vehicle != null:
		# Seated by the locomotion's riding pose over the clip of an empty,
		# armed or blade-holding stand, which still decides the weapon arm.
		_play("idle_melee" if melee and _anims.has("idle_melee") else stand_key(weapon))
	elif _glide > 0.0:
		# Under the glide pose, the square stand: the pack's idle leans and
		# turns the chest, which would tip the wings hung on it.
		_play("stand_legs" if _anims.has("stand_legs") else "idle")
	elif airborne:
		# No ground under the feet: never a run cycle. A stand plays under
		# the air pose, so the arms keep their hold on the weapon.
		_play("idle_melee" if melee and _anims.has("idle_melee") else stand_key(weapon))
		# (Not the stand's legs under the jump's own: they were still fading
		# out as the body came down into its stride.)
		locomotion.stand_legs = _current in LEGS_FROM_STAND and not (locomotion.knows_jump() and _rig_share() < 0.01)
		locomotion.air_legs = true
		if locomotion.air_leap > 0.0:
			locomotion.twist_target = clampf(Locomotion.heading(locomotion.velocity), -locomotion.leap_side, locomotion.leap_side) * locomotion.air_leap
	elif actor.is_sliding():
		# The slide pose bends whatever plays under it; the arms keep their
		# hold: a gun carried, or raised to shoot out of the slide.
		_play("idle_melee" if melee and _anims.has("idle_melee") else stand_key(weapon))
		locomotion.twist_target = clampf(Locomotion.heading(locomotion.velocity), -locomotion.max_twist, locomotion.max_twist)
	elif not gait.is_empty():
		_play(gait["key"], gait["speed"])
		locomotion.twist_target = locomotion.crouch_twist if locomotion.crouch_legs else gait["twist"]
		locomotion.stride_target = gait["stride"]
		locomotion.overlay = armed and gait["key"] not in Locomotion.GUN_KEYS
		if _player and _player.current_animation_length > 0.0:
			locomotion.overlay_phase = _player.current_animation_position / _player.current_animation_length
	elif melee and _anims.has("idle_melee"):
		_play("idle_melee")
		locomotion.stand_legs = true
		locomotion.stand_legs_hips = false
	else:
		_play(stand_key(weapon))
		locomotion.stand_legs = _current in LEGS_FROM_STAND
	_update_carry(weapon, gait, airborne)


## True while the body runs flat out on foot: past `sprint_from`'s start of
## the pace a jog keeps (the gun's and the load's), going ahead, the pace
## the sprint carry starts at. A sprint already under way keeps on down to
## the jog itself, so the legs never flicker between the two. View only,
## from velocity, so remote players match.
func _sprinting(weapon: Weapon) -> bool:
	if actor.crouched or actor.is_sliding() or actor.vehicle != null:
		return false
	var flat := Vector3(locomotion.velocity.x, 0.0, locomotion.velocity.z)
	if flat.length() < locomotion.move_threshold:
		return false
	var gun := weapon as Gun
	var pace := actor.walk_speed * gun.move_speed_mult() if gun != null else actor.walk_speed
	if actor.flight.enabled:
		pace *= actor.flight.ground_speed_mult
	pace *= actor.carry_speed
	var ahead := -flat.z / flat.length()
	return ahead > 0.6 and flat.length() / maxf(pace, 0.1) > (1.04 if _current == "sprint" else sprint_from.x)


## True while `weapon` (a gun) is in a fight: shooting or aiming now or in
## the last `aim_hold`, or reloading. Read from the command and the gun, so
## a remote player's gun comes up when they shoot too.
func in_fight(weapon: Weapon) -> bool:
	var gun := weapon as Gun
	if gun == null:
		return false
	return _aim_left > 0.0 or gun.is_aiming() or gun.is_reloading()


## Tells the shared pose how the gun in hand is carried on the move: out of
## a fight, moving on foot (or sliding, or in a running jump), a gun goes to
## its carry, the low ready at a jog (and crouched, even standing still,
## so the gun never hangs between the knees) and the sprint carry at a sprint, and
## bobs with the stride. View only, from velocity, so remote players match.
func _update_carry(weapon: Weapon, gait: Dictionary, airborne: bool) -> void:
	var pose := ActionPose.of(actor)
	var gun := weapon as Gun
	var flat := Vector3(locomotion.velocity.x, 0.0, locomotion.velocity.z)
	var moving: bool = flat.length() > locomotion.move_threshold
	var on_foot := actor.vehicle == null and _glide <= 0.0 and not actor.is_dead and not phone_busy()
	pose.carry_wanted = gun != null and gun.visual != null and on_foot and not in_fight(gun) \
			and (actor.is_sliding() or (actor.crouched and not airborne) or (moving and (airborne or not gait.is_empty())))
	var pace := actor.walk_speed * gun.move_speed_mult() if gun != null else actor.walk_speed
	if actor.flight.enabled:
		pace *= actor.flight.ground_speed_mult
	pace *= actor.carry_speed
	var ratio := flat.length() / maxf(pace, 0.1)
	# Forward only: a strafe or a backpedal keeps the low ready.
	var ahead := clampf(-flat.z / maxf(flat.length(), 0.001), 0.0, 1.0)
	var sprinting := not airborne and not actor.is_sliding() and not gait.is_empty()
	if sprinting:
		pose.sprint_wanted = smoothstep(sprint_from.x, sprint_from.y, ratio) * smoothstep(0.6, 0.9, ahead)
	elif not (airborne and moving and pose.carry_wanted and _rig_share() < 0.01):
		# A leap out of a sprint keeps the carry it took off with, or the gun
		# came up to the low ready and back down in every jump.
		pose.sprint_wanted = 0.0
	if not gait.is_empty() and _player and _player.current_animation_length > 0.0:
		pose.stride_phase = _player.current_animation_position / _player.current_animation_length
		pose.stride_amount = clampf(ratio / sprint_from.y, 0.0, 1.0)
	else:
		pose.stride_amount = 0.0


## How far the gun hand holds the gun lowered at its side this frame (0..1):
## flying with the flight pose on the arms, or riding, with a gun drawn and
## no shooting, aiming or reloading (`side_upper`). View only, from the
## command and the gun, so a remote body holds it the same; both views
## show this one body.
func side_hold() -> float:
	return _side_w


func _update_side_hold(delta: float) -> void:
	var skating := actor.flight.enabled and actor.flight.is_skating and not actor.is_dead and actor.vehicle == null
	_skate_w = move_toward(_skate_w, 1.0 if skating else 0.0, air_blend * delta)
	var gun := actor.get_active_weapon() as Gun
	var drawn := gun != null and gun.visual != null and not actor.is_dead and not phone_busy() \
			and not toy_up() and not healing()
	# A gunner's seat's gun is the seat's, worked from the seat.
	var riding := drawn and actor.vehicle != null and not ItemDB.has_tag(gun.item_id, "mounted")
	var lowered := riding and not in_fight(gun) and not actor.cmd.primary and not actor.cmd.secondary
	_ride_side = move_toward(_ride_side, 1.0 if lowered else 0.0, (side_in_rate if lowered else side_out_rate) * delta)
	if not riding:
		_ride_side = 0.0
	var w := 0.0
	if riding and locomotion != null:
		w = smoothstep(0.0, 1.0, _ride_side) * smoothstep(0.0, 1.0, locomotion.ride_weight)
	elif drawn and actor.vehicle == null:
		w = _flight_arm_share() * (1.0 - smoothstep(0.0, 1.0, _flight_hold))
	_side_w = w
	ActionPose.of(actor).side = w


## How much the flight poses hold the arms (0..1): hanging on the jets, the
## boots' forward flight, or lying flat in a glide or a boost.
func _flight_arm_share() -> float:
	var hero := smoothstep(0.0, 1.0, _boot_w) * _boot_hero
	var air := smoothstep(0.0, 1.0, _air) * (1.0 - smoothstep(0.0, 1.0, _limb_glide())) \
			* maxf(hero, smoothstep(0.0, 1.0, _air_hang))
	return maxf(maxf(air, smoothstep(0.0, 1.0, _limb_glide())), _skate_share())


## How far into a skate the body is (the boots' cruise): its own stance,
## not a flight pose, so the side hold poses the free off arm too.
func _skate_share() -> float:
	return smoothstep(0.0, 1.0, _skate_w)


## First person looks out from inside the head, so the head and whatever
## is worn on it go on `Mirror.HEAD_LAYER`, which that camera leaves out
## (everyone else's camera, the mirror's and the shadows still see it). The
## rest of the body is drawn as it is in third person: the view is the only
## difference (Caleb's rule). Called every frame by the controller.
func hide_head(on: bool) -> void:
	var bit := 1 << (MirrorScript.HEAD_LAYER - 1)
	if not on:
		for node in _head_hidden:
			if is_instance_valid(node) and node.layers == bit:
				node.layers = node.get_meta("layers_before", 1)
		_head_hidden.clear()
		return
	if _skeleton == null:
		return
	if _head_bones.is_empty():
		var neck := _skeleton.find_bone("Neck")
		if neck < 0:
			neck = _skeleton.find_bone("Head")
		var stack: Array[int] = []
		if neck >= 0:
			stack.append(neck)
		while not stack.is_empty():
			var bone: int = stack.pop_back()
			_head_bones[_skeleton.get_bone_name(bone)] = true
			for child in _skeleton.get_bone_children(bone):
				stack.append(child)
	for node in _skeleton.get_children():
		var parts: Array[Node] = []
		if node is MeshInstance3D and node.get_meta("slot", "") == "head":
			parts.append(node)
		elif node is BoneAttachment3D and _head_bones.has((node as BoneAttachment3D).bone_name):
			parts.append_array(node.find_children("*", "VisualInstance3D", true, false))
		for part: Node in parts:
			var visual := part as VisualInstance3D
			if visual.layers != bit:
				visual.set_meta("layers_before", visual.layers)
				visual.layers = bit
				if not _head_hidden.has(visual):
					_head_hidden.append(visual)


## Emitted each time the skeleton is posed, with how far (world) the eyes
## (`eye_point`, steadied) moved with the head since it was last posed. The first-person camera was placed from the
## head as last posed, before this frame's pose, so it follows by as much
## (`PlayerController._on_head_posed`): a quick move of the head (a landing's
## squat and spring) otherwise left the eyes a frame behind, in the neck.
signal head_posed(by: Vector3)


## Keeps the head bone as posed, which is only final inside the skeleton's
## update (see `eye_point`).
func _note_head() -> void:
	if not is_inside_tree():
		return
	if _head_bone == -2:
		_head_bone = _skeleton.find_bone("Head") if _skeleton else -1
	if _head_bone >= 0:
		var before := _posed_head
		_posed_head = _skeleton.get_bone_global_pose(_head_bone).origin
		if before.is_finite():
			# The eyes as `eye_point` places them, steadied, before and after.
			var moved := _posed_head - before
			if _steady_head.is_finite():
				moved += _steady_offset(_posed_head) - _steady_offset(before)
			head_posed.emit(_skeleton.global_basis * moved)


## Where the model's eyes are, for a first-person camera: in front of the
## head bone along the view (`look`), so the camera looks out of the face
## rather than from inside the skull or the collar, and moves with the head
## as the body leans. Null without a head bone.
func eye_point(look: Basis) -> Variant:
	if _skeleton == null:
		return null
	if _head_bone == -2:
		_head_bone = _skeleton.find_bone("Head")
	if _head_bone < 0:
		return null
	var local := _head_local()
	if _steady_head.is_finite():
		local += _steady_offset(local)
	var head: Vector3 = _skeleton.global_transform * local
	var face := Vector3.UP * eye_up + look * Vector3(0.0, 0.0, -eye_ahead)
	# Down on a long gun's stock in the sights (`WeaponArm.cheek_eye`).
	if arm != null and arm.cheek_eye != Vector3.ZERO:
		face += actor.global_basis.orthonormalized() * arm.cheek_eye
	return head + face


## `eye_point` for the pose being made now, from inside the skeleton's
## update: `eye_point` there still answers with the head as last shown.
func eye_point_posed(look: Basis) -> Variant:
	var seen: Variant = eye_point(look)
	if seen == null:
		return null
	return (seen as Vector3) + _skeleton.global_basis * (_skeleton.get_bone_global_pose(_head_bone).origin - _head_local())


## How far, in the world, the eyes are moved off the head as it is posed
## now by their steadying (`eye_steady`): what takes the stride's bob out
## of the view. `WeaponArm.carry_frame` moves a carried gun by it too, from
## inside the skeleton's update, so the arms hold the gun steady in front
## of the steadied eyes.
func eye_steadying() -> Vector3:
	if _skeleton == null or _head_bone < 0 or not _steady_head.is_finite():
		return Vector3.ZERO
	var head := _skeleton.get_bone_global_pose(_head_bone).origin
	return _skeleton.global_basis * _steady_offset(head)


## How far the steadied eyes stand off `head` (skeleton space): the share of
## the lag the view takes (`eye_steady`, all of it while aimed), never more
## than `eye_steady_reach`, so the eyes stay in the drawn head.
func _steady_offset(head: Vector3) -> Vector3:
	var steady := lerpf(eye_steady, 1.0, ActionPose.of(actor).ads)
	# Up and down and side to side only (the bob): trailing fore and aft,
	# the eyes fell behind the head as it came forward out of a crouch,
	# and the gun held up to them was drawn back into the chest
	# (`tests/hold_steady_tests.gd`, crouched then aimed).
	var off := (_steady_head - head) * steady
	off.z = 0.0
	return off.limit_length(eye_steady_reach)


## Follows the head (`_head_local`) with a lag of `aim_steady_time`, which
## smooths the stride's bob out of it while keeping crouches and the like.
func _steady_eyes(delta: float) -> void:
	if _skeleton == null or _head_bone < 0:
		return
	# The head as it was last shown (`_note_head`): with the shoulders' aim
	# stance and every other turn in. Read outside the skeleton's update the
	# bone is only the clip's, and the arm (which reaches inside it) and the
	# camera would follow two different heads.
	var local := _head_local()
	if not _steady_head.is_finite() or _steady_head.distance_to(local) > 0.5:
		# First frame, or a jump (a teleport, getting on a bike): no lag.
		_steady_head = local
		return
	_steady_head = _steady_head.lerp(local, 1.0 - exp(-delta / maxf(aim_steady_time, 0.01)))


## The head, in the skeleton's space, as the body is posed: as it was last
## drawn (`_note_head`). Outside the skeleton's update the bone is only the
## clip's, and much of what moves the head happens only in the posed
## skeleton (riding, crouching, sliding, a landing's squat, the air and
## flight poses, the head on the aim), so eyes on the clip's head stood in
## the body's neck or collar whenever those moved it.
func _head_local() -> Vector3:
	if _posed_head.is_finite():
		return _posed_head
	return _skeleton.get_bone_global_pose(_head_bone).origin


## True while the actor holds their phone up (`ActorCommand.phone`, which
## travels with the held keys, so remote players show it too). The weapon is
## worn meanwhile and drawn again when the phone goes away. Riding too: the
## right hand leaves its grip for it and the left keeps the bar.
func phone_up() -> bool:
	return actor.cmd.phone and not actor.is_dead


## True while the actor is using a heal (`Actor.heal_time_left`; a remote
## player's comes in the state): the weapon is worn and both hands bandage
## (`Locomotion.healing`). Not in a seat, where the hands keep the bars.
func healing() -> bool:
	return actor.heal_time_left > 0.0 and not actor.is_dead and actor.vehicle == null


## True while the right hand is the phone's: held up, or not back in the
## pocket yet, so a weapon is drawn only by an empty hand.
func phone_busy() -> bool:
	return phone_up() or (not actor.is_dead and locomotion != null and ActionPose.of(actor).phone > Locomotion.PHONE_REACH)


## Keeps the phone in the palm of the right hand (`Locomotion.phone_pose`)
## from the moment it leaves the pocket until it is back in it. On the
## wrist's own bone, so it is where the hand is once every limit is kept.
func _update_phone() -> void:
	if locomotion == null:
		return
	locomotion.phone_up = phone_up()
	if not locomotion.phone_drawn() or actor.is_dead:
		if _phone_prop:
			_phone_prop.visible = false
		return
	if _phone_prop == null:
		if _skeleton == null or _skeleton.find_bone("Wrist.R") < 0:
			return
		_phone_prop = _build_phone_prop()
		var hand := BoneAttachment3D.new()
		hand.name = "PhoneHand"
		hand.bone_name = "Wrist.R"
		_skeleton.add_child(hand)
		hand.add_child(_phone_prop)
	_phone_prop.visible = true
	# Its own size, whatever size the body is drawn.
	var size := (_phone_prop.get_parent() as Node3D).global_basis.get_scale().y
	var lies: Transform3D = locomotion.phone_in_hand
	_phone_prop.transform = Transform3D(lies.basis * (1.0 / maxf(size, 0.001)), lies.origin)
	# Its light comes up with it rather than out of the pocket.
	(_phone_prop.get_node("Glow") as OmniLight3D).light_energy = 0.3 * locomotion.phone_raised()


## The phone in the hand: the handheld (`core/phone/handheld.gd`), the one
## model every view shows, with a faint light from its screen so a player on
## their phone reads from afar. Its face shows `phone_screen` when set (your
## own phone's screen), else lit glass.
func _build_phone_prop() -> Node3D:
	var root := Handheld.build(phone_screen)
	root.name = "PhoneProp"
	_phone_prop = root
	_dress_phone_screen()
	var glow := OmniLight3D.new()
	glow.light_color = UiTheme.ACCENT.lerp(Color.WHITE, 0.4)
	glow.name = "Glow"
	glow.light_energy = 0.3
	glow.omni_range = 0.6
	glow.position = Vector3(0.0, 0.0, 0.08)
	glow.shadow_enabled = false
	root.add_child(glow)
	return root


## The phone once it is up to be read, or null while it is put away or on
## its way (the view zooms in on it and its hologram rises only then).
func handheld() -> Node3D:
	return _phone_prop if _phone_prop != null and _phone_prop.visible \
			and locomotion.phone_weight >= locomotion.phone_read_at else null


## Sets what the phone shows on its face: your own phone's screen, or null
## for lit glass.
func set_phone_screen(screen: Material) -> void:
	phone_screen = screen
	_dress_phone_screen()


func _dress_phone_screen() -> void:
	var face := Handheld.face_of(_phone_prop)
	if face != null:
		face.set_surface_override_material(0, phone_screen if phone_screen != null else Handheld.glass_material())


## True once the actor has been off the ground long enough to show it.
## Read from the actor's own timer, which a client keeps for remote players
## too (it simulates them from their commands).
func is_airborne() -> bool:
	return not actor.is_dead and actor.vehicle == null and actor.airborne_time > (0.0 if _leapt else air_grace)


## A touchdown: starts the landing squat. Called for remote players too,
## whose landing this game simulates from their commands.
## This body's blow is on its way (`Actor.telegraph`): shown on its weapon,
## hand or foot (`StrikeTell`). View only.
func _on_telegraphed(seconds: float, kind: String) -> void:
	if strike_tell == null:
		strike_tell = StrikeTell.new()
		add_child(strike_tell)
		strike_tell.setup(actor, _skeleton)
	strike_tell.tell(seconds, kind)


## A swing starts to move: its edge leaves a trail (`BladeTrail`).
func _on_swing_shown(blade: MeleeWeapon) -> void:
	if blade.visual == null or _skeleton == null or not is_inside_tree() or actor.is_cloaked() \
			or DisplayServer.get_name() == "headless":
		return
	if blade_trail == null:
		blade_trail = BladeTrail.new()
		add_child(blade_trail)
		blade_trail.setup(actor, _skeleton)
	blade_trail.swing(blade)


## A strike from this body met a guard: both blades are drawn meeting at
## one point between the two (`ActionPose.bind`), chest high and out on the
## side the swing comes from, and the spark is struck there. View only.
func _on_blade_contact(target: Actor, outcome: String, _at: Vector3, blade: MeleeWeapon) -> void:
	if target == null or not is_instance_valid(target) or not is_instance_valid(actor):
		return
	if outcome == "hit":
		# The body struck holds with the blade's hitstop, so the blow lands
		# on it (your own body never, so your view stays yours).
		var skin := target.get_node_or_null("Skin")
		if skin != null and skin.has_method("hold_impact") and not target.is_player:
			skin.call("hold_impact", blade.hitstop * (1.0 + blade.contact_weight))
		# And it is knocked away from the blow, chest and head (never a body
		# seen from inside it).
		if skin != null and not skin.get("worn_view") and skin.get("arm") != null and skin.arm.has_method("flinch"):
			skin.arm.flinch(blade.cut_along(), 1.0 + blade.contact_weight)
		return
	if outcome == "parry":
		# The defender's blade beats the strike aside (`MeleeClips.parried`).
		var guarded := target.get_node_or_null("Skin")
		if guarded != null and guarded.get("clips") != null:
			guarded.clips.parried()
	elif outcome == "block":
		var guarded := target.get_node_or_null("Skin")
		if guarded != null and guarded.get("clips") != null:
			guarded.clips.blocked()
	var at := bind_point(actor, target, blade.attack_dir)
	ActionPose.of(actor).bind(at)
	ActionPose.of(target).bind(at)
	if actor.is_inside_tree():
		# Sparks off the two blades, thrown back at the striker: blue on a
		# block or a clash, gold and bigger on a parry.
		var back := actor.global_position - target.global_position
		back.y = 0.0
		Fx.slash(actor.get_parent(), at, blade.cut_along(), back,
				Color(1.0, 0.85, 0.4) if outcome == "parry" else Color(0.55, 0.75, 1.0),
				0.0 if outcome == "parry" else -0.5)


## How far in front of a defender its guard meets a strike, at most.
const GUARD_OUT := 0.75


## Where two fighters' blades meet for a strike from `dir`: at the
## defender's guard (half way between them when closer than `GUARD_OUT`
## twice over), chest high, out to the side the swing comes from (higher
## for one over the top), so every guarded strike meets in the same place.

static func bind_point(attacker: Actor, defender: Actor, dir: int) -> Vector3:
	var a := attacker.global_position
	var b := defender.global_position
	var across := b - a
	across.y = 0.0
	var right := across.normalized().cross(Vector3.UP) if across.length() > 0.01 else attacker.global_basis.x
	var height := minf(attacker.body_height(), defender.body_height()) * 0.72
	var side := -MeleeWeapon._side(dir) * 0.22
	var lift := 0.22 if dir == MeleeWeapon.Dir.OVERHEAD else 0.0
	# Where the guard is held: in front of the defender, never further out
	# than half way (two fighters far apart meet at the guard, not in the
	# air between them, so a stopped swing is seen to reach it).
	var out := minf(across.length() * 0.5, GUARD_OUT)
	var meet := b - across.normalized() * out if across.length() > 0.01 else (a + b) * 0.5
	return meet + right * side + Vector3(0.0, height + lift, 0.0)


func _on_landed(impact_speed: float) -> void:
	if impact_speed < 1.0 or actor.is_dead or actor.vehicle != null:
		return
	_land_depth = clampf(impact_speed / land_full_speed, land_min, 1.0)
	_land_left = 1.0
	var flat := Vector2(actor.velocity.x, actor.velocity.z).length()
	_run_out = (_glide > 0.05 or _boost > 0.05) and flat > run_out_speed
	_run_out_left = run_out_time
	if _run_out:
		_land_depth = minf(_land_depth, run_out_squat)
	if locomotion != null:
		locomotion.touch_down(impact_speed / land_full_speed)


## Seconds the landing being played out takes, by its depth.
func _land_length() -> float:
	return lerpf(lerpf(land_light_time, land_time, smoothstep(land_min, 0.5, _land_depth)), land_hard_time, smoothstep(0.5, 1.0, _land_depth))


## Eases the air pose in and out and between its shapes, and plays out the
## takeoff push and the landing squat.
func _update_air(delta: float, airborne: bool) -> void:
	_air = move_toward(_air, 1.0 if airborne else 0.0, air_blend * delta)
	if airborne and not _was_airborne:
		# Going up is a takeoff; walking off a ledge is not. It shows at
		# full on this pose and fades from the next, so a long frame (or a
		# body posed only every few frames) never swallows it.
		_air_push = 1.0 if actor.velocity.y > 1.0 else 0.0
		_land_left = 0.0
	else:
		_air_push = move_toward(_air_push, 0.0, delta / takeoff_time)
	_was_airborne = airborne
	_update_takeoff(delta)
	_land_left = move_toward(_land_left, 0.0, delta / _land_length())
	if locomotion:
		# Down fast, up slow: sin over the squat's life, peaking early.
		var life := 1.0 - _land_left
		var squatting := _land_left > 0.0 and not actor.is_sliding() and actor.vehicle == null
		locomotion.squat = _land_depth * sin(PI * pow(life, 0.55)) if squatting else 0.0
		# The landing's own pose instead of the squat, but not a glide's
		# run-out skid.
		locomotion.land_depth = _land_depth
		locomotion.landing = life if squatting and not _run_out and not airborne else -1.0
	if not airborne:
		if _air <= 0.0:
			_air_hang = 0.0
		return
	var follow := 1.0 - exp(-attitude_follow * delta)
	var jets := actor.flight.is_hovering or actor.flight.is_thrusting or actor.flight.is_skimming
	_air_hang = lerpf(_air_hang, 1.0 if jets else 0.0, follow)
	_air_fall = lerpf(_air_fall, clampf(0.5 - actor.velocity.y / (2.0 * air_rise_speed), 0.0, 1.0), follow)


## The clip for standing still out of a fight: hands empty, a gun held low,
## or a gun raised while the actor shoots or aims and for `aim_hold` after.
## Skins without the gun clips fall back to plain `idle`.
func stand_key(weapon: Weapon) -> String:
	if phone_busy():
		# Reading the phone or in the Mirror's stand: the weapon worn.
		return "idle"
	if weapon == null or weapon is MeleeWeapon or weapon.visual == null:
		return "idle"
	_hold_up(actor.cmd.primary, actor.cmd.secondary)
	if _aim_left > 0.0 and _anims.has("aim_gun"):
		return "aim_gun"
	return "idle_gun" if _anims.has("idle_gun") else "idle"


## Keeps a gun raised: `aim_hold` from the trigger, only `aim_release_hold`
## past letting go of aim.
func _hold_up(trigger: bool, aiming: bool) -> void:
	if trigger:
		_aim_left = aim_hold
	elif aiming:
		_aim_left = maxf(_aim_left, aim_release_hold)


## True when a weapon was swapped in without the count changing.
func _has_bare_weapon() -> bool:
	for weapon in actor.weapons:
		if weapon.visual and not weapon.visual.has_meta("dressed"):
			return true
	return false


## Swaps greybox gun parts for a model and wires up shot effects. Runs again
## whenever the actor's weapon list changes.
func _dress_weapons() -> void:
	_weapons_seen = actor.weapons.size()
	for weapon in actor.weapons:
		if weapon.visual == null:
			continue
		# Shot effects belong to this skin, so a skin that replaces an earlier
		# one wires them up again even though the models are already on.
		var gun := weapon as Gun
		if gun and not _wired.has(gun):
			_wired[gun] = true
			gun.fired.connect(_on_fired.bind(gun))
		var blade := weapon as MeleeWeapon
		if blade and not _wired.has(blade):
			_wired[blade] = true
			blade.contact.connect(_on_blade_contact.bind(blade))
			blade.swing_shown.connect(_on_swing_shown.bind(blade))
		if weapon.visual.has_meta("dressed"):
			continue
		weapon.visual.set_meta("dressed", true)
		# A beast's weapon is its own body: nothing is shown in its "hand".
		if _def.get("bare", false):
			for child in weapon.visual.get_children():
				if child is Node3D:
					child.visible = false
			continue
		# A machine's is built into its forearm (`Look.arm_weapon_model`).
		if _def.get("arm_weapons", false):
			for child in weapon.visual.get_children():
				if child is MeshInstance3D:
					child.visible = false
			weapon.visual.add_child(look.arm_weapon_model(weapon, float(_def.get("height", 2.2)) / 2.2))
			continue
		var model: Node3D = look.weapon_model(weapon)
		if model:
			for child in weapon.visual.get_children():
				if child is MeshInstance3D:
					child.visible = false
			weapon.visual.add_child(model)
			look.mount_attachments(weapon.visual)
		elif weapon is MeleeWeapon:
			look.restyle_melee(weapon.visual)
	_mark_storm()
	if _detail_every > 1:
		_gear_shadows(false)


## Shows every holstered weapon where it is worn, and hides the one in hand.
func _update_stowed() -> void:
	if _skeleton == null:
		return
	var flags := _stow_flags()
	if _stowed_rig != _rig_id or _stowed_flags != flags:
		_stowed_rig = _rig_id
		_stowed_flags = flags
		_clear_stowed()
	for weapon: Variant in _stowed.keys():
		if not is_instance_valid(weapon) or not weapon in actor.weapons:
			if _stowed[weapon]:
				_stowed[weapon].queue_free()
			_stowed.erase(weapon)
			_stowed_models.erase(weapon)
			_extend.erase(weapon)
	for weapon in actor.weapons:
		# Every weapon gets its worn copy, the one in hand too, so a draw
		# can start from it.
		if weapon.visual != null and not actor.is_dead and not _stowed.has(weapon):
			_stowed[weapon] = _stow(weapon)
			_mark_storm()
	# Riding, what is slung on the back moves up it, clear of the seat.
	var lift := ride_sling_lift * (smoothstep(0.0, 1.0, locomotion.ride_weight) if locomotion else 0.0)
	var tip := 0.0
	if lift > 0.0 and actor.vehicle != null:
		var bent := clampf(inverse_lerp(ride_sling_flat.x, ride_sling_flat.y,
				float(actor.vehicle.call("ride_anchor", actor).get("rider_lean"))), 0.0, 1.0)
		tip = ride_sling_tip.x * bent * lift / ride_sling_lift
		lift *= 1.0 - bent
	for weapon: Variant in _stowed:
		var root: Node3D = _stowed[weapon]
		if root == null or not root.get_meta("slung", false):
			continue
		var holder := root.get_node_or_null("Part") as Node3D
		if holder != null and holder.has_meta("rest"):
			var rest: Transform3D = holder.get_meta("rest")
			var slung := Transform3D(rest.basis, rest.origin + _fit_offset(holder) + (holder.get_meta("up") as Vector3) * lift)
			if tip > 0.0 and str(root.get("bone_name")) != str(_def.get("hip_bone", "")):
				var from_bone := (holder.get_meta("bone_at") as Transform3D).basis.inverse()
				var pivot := slung.origin + from_bone * (Vector3.UP * ride_sling_tip.y)
				var turn := Basis((from_bone * Vector3.RIGHT).normalized(), tip)
				slung = Transform3D(turn * slung.basis, pivot + turn * (slung.origin - pivot))
			if holder.transform != slung:
				holder.transform = slung


## Plays a weapon switch: the hand reaches to each holster in `_plan` in turn,
## a weapon put away goes onto the body as the hand arrives, and one drawn
## leaves the body and comes back with the hand. Then shows each weapon in
## its place: the one in hand on the hand, the rest where they are worn.
func _update_switch(delta: float) -> void:
	var active := actor.get_active_weapon()
	if phone_busy() or toy_up() or healing():
		active = null
	# A freed weapon compares equal to null, so `_in_hand != null` cannot
	# guard this: a heavy banked from the saddle was freed in the hand and the
	# riding pose then cast it (Caleb's crash depositing on the Dune Sea).
	# The bare fists are held too, though they are not in `actor.weapons`:
	# dropping them here restarted the switch every frame, so a weapon drawn
	# before the fists came up never left the hand.
	if not _still_held(_in_hand):
		_in_hand = null
	if not _still_held(_plan_for):
		_plan_for = null
	for i in range(_plan.size() - 1, -1, -1):
		if not _still_held(_plan[i]):
			_plan.remove_at(i)
	_moving = null
	_moving_weight = 0.0
	var instant := arm == null or actor.is_dead or _skeleton == null
	if instant or (_plan.is_empty() and _in_hand == active):
		_in_hand = active
		_plan_for = active
		_plan.clear()
	elif _plan_for != active or _plan.is_empty():
		# A new switch, or a change of mind halfway: go from what is in hand.
		_plan.clear()
		for weapon in [_in_hand, active]:
			if weapon != null and _stowed_models.get(weapon) != null and not weapon in _plan:
				_plan.append(weapon)
		_plan_for = active
		_plan_t = 0.0
		if _plan.is_empty():
			_in_hand = active
		# The draw is heard as the hand takes it (a summon has its own sound).
		if active != null and actor.materialize_left <= 0.0:
			Sfx.play("draw_gun" if active is Gun else "draw_blade", actor.global_position + Vector3.UP * 1.2,
					-8.0 if actor.is_player else -12.0, 18.0)
	if not _plan.is_empty():
		_plan_t += delta
		_play_plan()
	if arm:
		arm.override_weight = _moving_weight if _moving else 0.0
		if _moving:
			arm.override_point = _hand_at_holster(_moving)
	var pose := ActionPose.of(actor)
	pose.low_wanted = _current == "idle_gun"
	pose.drawing = _moving != null and _moving_weight > 0.001
	# A toy comes up only once the weapon is put away.
	pose.toy_hand_free = _in_hand == null
	for weapon in actor.weapons:
		if weapon.visual:
			weapon.visual.visible = weapon == _in_hand
		var worn: Node3D = _stowed.get(weapon)
		if worn:
			worn.visible = weapon != _in_hand and weapon.visual != null and not actor.is_dead
	_update_fold(delta)


## True while `weapon` is still one the actor can hold: one of its weapons,
## or its bare fists. Typed Variant, since it can be a freed weapon.
func _still_held(weapon: Variant) -> bool:
	return is_instance_valid(weapon) and (weapon in actor.weapons or weapon == actor.fists)


## A blade slides out of its hilt once it is in hand and back in as the hand
## takes it to put it away, so it is worn folded (see `_stow`). A weapon
## already in hand when first seen starts out.
func _update_fold(delta: float) -> void:
	for weapon in actor.weapons:
		if not weapon is MeleeWeapon or weapon.visual == null:
			continue
		var held: Node3D = weapon.visual.get_node_or_null("Model")
		if held == null:
			continue
		var target := 1.0 if weapon == _in_hand and (_plan.is_empty() or weapon == _plan_for) else 0.0
		var now: float = _extend.get(weapon, -1.0)
		var next := target if now < 0.0 else move_toward(now, target, delta / fold_time)
		if next != now:
			look.set_extend(held, next)
			_extend[weapon] = next


## Where the plan has got to at `_plan_t`: which weapon the hand is with,
## how far toward its holster, and what has changed hands on the way.
func _play_plan() -> void:
	var arrive: Array[float] = []
	for i in _plan.size():
		arrive.append(reach_time + between_time * i)
	var last := arrive[arrive.size() - 1]
	for i in _plan.size():
		if _plan_t >= arrive[i]:
			var weapon := _plan[i]
			# Arriving at a holster: put the weapon away, or take it out.
			if weapon == _in_hand and weapon != _plan_for:
				_in_hand = null
			elif weapon == _plan_for:
				_in_hand = weapon
	if _plan_t >= last + return_time:
		_plan.clear()
		_in_hand = _plan_for
		return
	if _plan_t < arrive[0]:
		_moving = _plan[0]
		_moving_weight = smoothstep(0.0, reach_time, _plan_t)
	elif _plan_t < last:
		var i := int((_plan_t - reach_time) / between_time)
		var u := (_plan_t - arrive[i]) / between_time
		# Between two holsters the hand carries nothing it has not put away.
		_moving = _plan[i + 1] if u > 0.5 else _plan[i]
		_moving_weight = 1.0
	else:
		_moving = _plan[_plan.size() - 1]
		_moving_weight = 1.0 - smoothstep(last, last + return_time, _plan_t)


## Where the weapon hand goes to take a weapon from its holster: the spot its
## hand point has in the worn copy, in the actor's frame.
func _hand_at_holster(weapon: Weapon) -> Vector3:
	var model: Node3D = _stowed_models.get(weapon)
	var held: Node3D = weapon.visual.get_node_or_null("Model") if weapon.visual else null
	if model == null or held == null or not model.is_inside_tree():
		return Actor.HAND_REST
	var hand: Transform3D = model.global_transform * held.transform.affine_inverse()
	return actor.global_transform.affine_inverse() * hand.origin


## After the hand is placed each frame: the weapon moving between hand and
## holster is turned and carried from how it is held toward how it is worn,
## so it lands exactly in place when the hand gets there.
func _carry_moving() -> void:
	for weapon in actor.weapons:
		var held: Node3D = weapon.visual.get_node_or_null("Model") if weapon.visual else null
		if held == null:
			continue
		if not held.has_meta("held_at"):
			held.set_meta("held_at", held.transform)
		var base: Transform3D = held.get_meta("held_at")
		var worn: Node3D = _stowed_models.get(weapon)
		if weapon != _moving or worn == null or _moving_weight <= 0.0 or not worn.is_inside_tree():
			if held.transform != base:
				held.transform = base
			continue
		var from := weapon.visual.global_transform * base
		held.global_transform = from.interpolate_with(worn.global_transform, _moving_weight)


func _clear_stowed() -> void:
	for weapon: Variant in _stowed:
		if _stowed[weapon]:
			_stowed[weapon].queue_free()
	_stowed.clear()
	_stowed_models.clear()


## Where a holstered weapon is worn: {"bone", "at" (from the bone, actor
## frame), "basis" (turns the model from how it is held), "centre" (true to
## hang it by its middle rather than its grip)}.
func stow_place(weapon: Weapon) -> Dictionary:
	var back_bone: String = _def.get("back_bone", "")
	var out := Vector3(0.0, sling_height, back_surface + sling_clearance)
	if _rig_back:
		var box: AABB = look.model_bounds(_rig_back)
		out.z = back_gap + box.end.z + sling_clearance
	if weapon is MeleeWeapon and not look.is_two_handed(weapon):
		# Blades stand along +Y with the grip at the origin: tip it down and
		# back from the hip, grip up by the belt.
		return {"bone": _def.get("hip_bone", ""), "at": hip_offset, "basis": Basis(Vector3.RIGHT, sheath_angle),
			"centre": false}
	if is_sidearm(weapon):
		# Muzzle down, grip to the rear, its side to the world.
		return {"bone": _def.get("hip_bone", ""), "at": holster_offset, "basis": Basis(Vector3.RIGHT, -PI / 2.0),
			"centre": false}
	var side := 1.0 if weapon is Gun else -1.0
	# Guns point along -Z in the hand, top up: roll it onto its side so its
	# profile shows, and stand it muzzle up. Long blades already stand up.
	var upright := Basis.IDENTITY if weapon is MeleeWeapon \
			else Basis(Vector3.RIGHT, PI / 2.0) * Basis(Vector3.BACK, PI / 2.0)
	var mount := _rig_back.get_node_or_null("MountR" if side > 0.0 else "MountL") as Marker3D if _rig_back else null
	if mount:
		# Clamped to the rail on the pack's side (gun right, long blade left),
		# leaning out with it. `_stow` moves it out by its own half width.
		return {"bone": back_bone, "at": Vector3(0, back_drop, back_gap) + mount.position + mount.basis.y * mount_rise,
			"basis": mount.basis * upright, "centre": true, "out": mount.basis.x * side, "upright": upright, "side": side}
	if weapon is MeleeWeapon:
		# Head up over the left shoulder, crossing a slung gun.
		return {"bone": back_bone, "at": out + Vector3(0, 0, sling_clearance), "basis": Basis(Vector3.BACK, sling_tilt),
			"centre": true}
	# A gun leans over the right shoulder, or the left when a blade hangs
	# on the left hip, where its stock would come down.
	var lean := sling_tilt if _hip_blade() else -sling_tilt
	return {"bone": back_bone, "at": out, "basis": Basis(Vector3.BACK, lean) * upright, "centre": true}


## Besides the rig, what the weapons put away were placed for: whether a
## pack is worn on the back (1, a storage rig's lumbar pack) and whether a blade hangs on the hip (2). They are
## placed again when it changes.
func _stow_flags() -> int:
	return (1 if _wears_pack() else 0) | (2 if _hip_blade() else 0)


func _wears_pack() -> bool:
	return _pack_size() > 0 and PackModel.has_lumbar(_pack_size())


## The worn pack's "pack_size" (1 to 3), 0 with none.
func _pack_size() -> int:
	if actor.pack_id == "" or not ItemDB.has_item(actor.pack_id):
		return 0
	return int(ItemDB.item_stats(actor.pack_id).get("pack_size", 1))


## Whether a one-handed blade is carried, so hangs on the left hip when
## put away.
func _hip_blade() -> bool:
	for w: Variant in actor.weapons:
		if is_instance_valid(w) and w is MeleeWeapon and not look.is_two_handed(w):
			return true
	return false


## What the light on a helmet's back says: "" (a plain visor has none),
## "running" (zoomed, scanning, sensing, thermal on), "ready" or "charging".
static func helmet_light(v: Visor) -> String:
	if not v.enabled or v.mode == "":
		return ""
	if v.is_zoomed() or v.is_sensing() or v.thermal_on:
		return "running"
	match v.mode:
		"scan", "threat":
			return "ready" if v.cooldown_left <= 0.0 else "charging"
		"thermal":
			return "ready" if v.charge_fraction() >= 0.25 else "charging"
	return "ready"


## Puts the worn helmet on the head, rebuilt when another goes on, and hides
## the head under it. Bare-headed, the head shows again, and so it does with
## the helmet taken off and clipped to the hip (`_place_helmet`).
func _update_helmet() -> void:
	var id := actor.visor.item_id if actor.visor.enabled else ""
	# A skin that comes with its own helmet (an exo trooper's) wears it when
	# no helmet is worn: lit in the body's colour, the side it fights for.
	var own: String = _def.get("helmet", "") if id == "" else ""
	if own != "":
		id = "skin:" + own
	# The frame (and its paint) is part of the key: a helmet wears its colours.
	if id != "" and actor.frame_id != "":
		id += "|" + actor.frame_id + "|" + frame_paint(actor.frame_id)
	if id == _helmet_id and (id == "" or is_instance_valid(_helmet)):
		_drop_order("helmet")
		_place_helmet(own == "")
		return
	# A skin's own "scrap" helmet is the Junker's bucket (mode "").
	var mode := helmet_design(actor.visor.item_id, actor.visor.mode) if own == "" else ("" if own == "scrap" else own)
	var glass := actor.visor.glass_color if own == "" else actor.body_color.lightened(0.2)
	var tier := actor.visor.tier if own == "" else 1
	var own_frame: String = _def.get("frame", "")
	var colors := helmet_colors(mode, actor.frame_id if own == "" else ("skin:" + own_frame if own_frame != "" else ""))
	if not _ready_to_wear("helmet", id, func() -> Array: return [] if id == "" \
			else [helmet_recipe(mode, glass, helmet_size, helmet_shell_color, tier, colors)]):
		_place_helmet(not _helmet_id.begins_with("skin:"))
		return
	_helmet_id = id
	for held: Node3D in [_helmet, _helmet_clip, _helmet_carry]:
		if held != null and is_instance_valid(held):
			held.queue_free()
	_helmet = null
	_helmet_clip = null
	_helmet_carry = null
	_helmet_model = null
	_lamp_lens = null
	_lamp_shown = false
	_helmet_at = ""
	_show_head(id == "")
	if id == "":
		return
	var bone: String = "Head" if _skeleton and _skeleton.find_bone("Head") >= 0 else _def.get("neck", "")
	_helmet = _hang(build_helmet(mode, glass, helmet_size, helmet_shell_color, tier, colors),
			"Helmet", bone, helmet_offset, Vector3(0.0, _def.get("height", 1.8) * 0.93, 0.0) + helmet_offset, true)
	_helmet_model = _helmet.find_child("HelmetModel", true, false) as Node3D
	if _helmet_model == null:
		_helmet_model = _helmet.get_child(0).get_child(0) as Node3D if _helmet is BoneAttachment3D \
				else _helmet.get_child(0) as Node3D
	_helmet_at = "head"
	if own == "":
		_lamp_lens = _build_lamp(_helmet_model)
		_lamp_shown = false
		# Somewhere to clip it and something to carry it in, made with it.
		var clip := Node3D.new()
		clip.name = "Clip"
		_helmet_clip = _hang(clip, "HelmetClip", _def.get("hip_bone", ""), helmet_clip,
				Vector3(0.0, _def.get("height", 1.8) * 0.5, 0.0) + helmet_clip)
		var holder := _held_part(_helmet_clip)
		holder.transform = holder.transform * Transform3D(Basis(Vector3.UP, helmet_clip_turn.x)
				* Basis(Vector3.BACK, -helmet_clip_turn.y), Vector3.ZERO)
		holder.set_meta("rest", holder.transform)
		_helmet_carry = Node3D.new()
		_helmet_carry.name = "HelmetCarry"
		add_child(_helmet_carry)
		_helmet_carry.top_level = true
		_place_helmet(true)
	if _detail_every > 1:
		_gear_shadows(false)


## Puts the lamp on a helmet `model` (`lamp_at`): a dark barrel, its front
## a lens that `_update_lamp` lights. Returns the lens. Added after the
## model's pieces are merged, as two pieces of its own.
func _build_lamp(model: Node3D) -> MeshInstance3D:
	var lamp := Node3D.new()
	lamp.name = "Lamp"
	lamp.position = lamp_at
	model.add_child(lamp)
	var barrel := CylinderMesh.new()
	barrel.radial_segments = 10
	barrel.rings = 1
	var housing := _piece(lamp, "Barrel", barrel, _solid(Color(0.13, 0.13, 0.14), 0.0), Vector3.ZERO,
			Vector3(0.03, 0.052, 0.03))
	housing.rotation.x = PI * 0.5
	# The beam starts at the lens: the lamp must not shade its own light.
	housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lens_mat := _solid(lamp_color, 0.0)
	lens_mat.emission_enabled = true
	lens_mat.emission = lamp_color
	lens_mat.emission_energy_multiplier = 0.0
	var lens := _piece(lamp, "Lens", barrel, lens_mat, Vector3(0.0, 0.0, -0.027), Vector3(0.024, 0.006, 0.024))
	lens.rotation.x = PI * 0.5
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return lens


## Lights the helmet lamp while `Actor.lamp_lit` says so: the lens glows
## and the beam shines from it along the aim, so everyone sees where the
## wearer looks. Dark with the helmet off the head. View only.
func _update_lamp() -> void:
	var lit := actor.lamp_lit() and _lamp_lens != null and is_instance_valid(_lamp_lens)
	if lit != _lamp_shown:
		_lamp_shown = lit
		if _lamp_lens != null and is_instance_valid(_lamp_lens):
			((_lamp_lens.mesh as PrimitiveMesh).material as StandardMaterial3D).emission_energy_multiplier = 6.0 if lit else 0.0
	if not lit:
		if _lamp_beam != null:
			_lamp_beam.visible = false
		return
	if _lamp_beam == null:
		_lamp_beam = SpotLight3D.new()
		_lamp_beam.name = "LampBeam"
		_lamp_beam.top_level = true
		_lamp_beam.light_color = lamp_color
		_lamp_beam.light_energy = lamp_energy
		_lamp_beam.spot_range = lamp_range
		_lamp_beam.spot_angle = lamp_angle
		_lamp_beam.spot_attenuation = 0.8
		_lamp_beam.spot_angle_attenuation = 1.6
		_lamp_beam.shadow_enabled = true
		_lamp_beam.distance_fade_enabled = true
		_lamp_beam.distance_fade_begin = lamp_fade
		_lamp_beam.distance_fade_shadow = lamp_fade * 0.5
		_lamp_beam.distance_fade_length = 10.0
		add_child(_lamp_beam)
	_lamp_beam.visible = true
	var aim := actor.get_aim_dir()
	# Just ahead of the lens, clear of the helmet's own shell.
	var from := _lamp_lens.global_position + aim * 0.05
	var up := Vector3.UP if absf(aim.y) < 0.98 else Vector3.BACK
	_lamp_beam.global_transform = Transform3D(Basis.looking_at(aim, up), from)


## Shows the head's own meshes (the face, the hair), or hides them under a
## helmet.
func _show_head(on: bool) -> void:
	if _skeleton == null:
		return
	for node in _skeleton.get_children():
		if node is MeshInstance3D and node.get_meta("slot", "") == "head":
			(node as MeshInstance3D).visible = on


## The node a `_hang` holder keeps its part in (moved and turned with it).
func _held_part(hung: Node3D) -> Node3D:
	return hung.get_child(0) as Node3D if hung is BoneAttachment3D else hung


## Moves the helmet to where `Actor.helmet_stow` has it as shown
## (`ActionPose.helmet`): on the head, in the off hand on its way, or on its
## hip clip, and shows the face while it is off the head. In the hand it is
## carried from the head's place to the clip's along a swing out round the
## body, and the hand follows it (`helmet_grip`). View only.
func _place_helmet(may_stow: bool) -> void:
	if _helmet_model == null or not is_instance_valid(_helmet_model):
		return
	var stow := ActionPose.of(actor).helmet if may_stow and _helmet_clip != null else 0.0
	var at := ActionPose.helmet_place(stow)
	if at != _helmet_at:
		var parent: Node3D = _held_part(_helmet) if at == "head" \
				else (_held_part(_helmet_clip) if at == "hip" else _helmet_carry)
		_helmet_model.reparent(parent, false)
		_helmet_model.transform = Transform3D.IDENTITY
		if at != "head":
			# Off the head it is no longer left out of first person with it.
			_unhide(_helmet_model)
		_show_head(at != "head")
		_helmet_at = at
	if at == "hand":
		_helmet_carry.global_transform = helmet_carried(ActionPose.helmet_carry(stow))


## Where the helmet is carried at `carry` (0 at the head, 1 on the clip), in
## the world: between the two places as the body has them now, swung out
## ahead and to the left on the way, so it comes forward off the face and
## passes round the shoulder, not through it.
func helmet_carried(carry: float) -> Transform3D:
	var head := _held_part(_helmet).global_transform
	var clip := _held_part(_helmet_clip).global_transform
	var out := head.interpolate_with(clip, carry)
	var left := -actor.global_basis.x.normalized()
	var ahead := -actor.global_basis.z.normalized()
	# Lifted forward off the face first, so it passes low through the view.
	out.origin += (left * helmet_swing + ahead * helmet_swing_ahead) * sin(PI * carry)
	return out


## Where a hand holds the helmet, in the world, or null with none to hold:
## by its left side (`side` -1, the off hand) or its right (1, the weapon
## hand), wherever it is (`WeaponArm` reaches for it).
func helmet_grip(side := -1.0) -> Variant:
	if _helmet_model == null or not is_instance_valid(_helmet_model) or _helmet_clip == null:
		return null
	var stow := ActionPose.of(actor).helmet
	var place := ActionPose.helmet_place(stow)
	var middle: Vector3
	if place == "hand":
		middle = helmet_carried(ActionPose.helmet_carry(stow)).origin
	else:
		middle = _held_part(_helmet if place == "head" else _helmet_clip).global_position
	return middle + actor.global_basis.x.normalized() * helmet_grip_out * side - actor.global_basis.y.normalized() * helmet_grip_drop


## Where a hand reaches on its way to the helmet, in the world: `u` 0 is
## the hand hanging at its side (`helmet_hand_rest`), 1 on its grip
## (`helmet_grip`). The way bows out ahead, so the arm comes up in front
## of the body as a person's does, never out to the side.
func helmet_reach(side: float, u: float) -> Variant:
	var grip: Variant = helmet_grip(side)
	if grip == null:
		return null
	var scale := float(_def.get("height", 1.8)) / 1.8
	var rest := actor.global_transform * (Vector3(helmet_hand_rest.x * side, helmet_hand_rest.y * scale, helmet_hand_rest.z))
	var ahead := -actor.global_basis.z.normalized()
	var t := smoothstep(0.0, 1.0, u)
	return rest.lerp(grip as Vector3, t) + ahead * helmet_reach_ahead * sin(PI * t)


## Puts what `hide_head` moved to the head's layer back on its own.
func _unhide(root: Node) -> void:
	var bit := 1 << (MirrorScript.HEAD_LAYER - 1)
	for node in root.find_children("*", "VisualInstance3D", true, false):
		var visual := node as VisualInstance3D
		if visual.layers == bit:
			visual.layers = visual.get_meta("layers_before", 1)
		_head_hidden.erase(visual)


## Which helmet model the helmet item `id` is worn as: its "model" stat (a
## design modelled in Blender, `HelmetModel.MODELS`), else its visor `mode`.
static func helmet_design(id: String, mode: String) -> String:
	if id == "" or not ItemDB.has_item(id):
		return mode
	return str(ItemDB.item_stats(id).get("model", mode))


## The helmet model for a visor `mode` (see `Visor`): a shell of `size` round
## the head, front toward -Z, glass lit in `glass` and the mode's fitting,
## each design its own (`helmet_model.gd`). `tier` 2 adds the Mk2 trim.
static func build_helmet(mode: String, glass: Color, size: Vector3, shell_color: Color, tier := 1,
		colors := {}) -> Node3D:
	var recipe := helmet_recipe(mode, glass, size, shell_color, tier, colors)
	var helmet: Node3D = HelmetModel.G.cached(recipe[0], recipe[1])
	helmet.set_meta("vitals", HelmetModel.VITALS.get(mode, HelmetModel.VITALS[""]))
	return helmet


## How `build_helmet` makes one: [key, what builds it], which a worker can be
## given ahead (`GearShapes.prepare`).
static func helmet_recipe(mode: String, glass: Color, size: Vector3, shell_color: Color, tier := 1, colors := {}) -> Array:
	var tint := ""
	for key: String in ["plate", "plate2", "fabric"]:
		if colors.has(key):
			tint += (colors[key] as Color).to_html()
	return ["helmet:%s:%s:%s:%s:%d:%s" % [mode, glass.to_html(), size, shell_color.to_html(), tier, tint],
			HelmetModel.build.bind(mode, glass, size, shell_color, tier, colors, HelmetModel.parts_of(mode))]


## The colours a helmet of `mode` takes from the armor frame `frame_id`
## (in its paint), so helmet and plates read as one kit: its "plate",
## "plate2" and "fabric". {} with no frame, and always for the scrap visor
## (a patched pot of its own) and an exo's closed helm.
func helmet_colors(mode: String, frame_id: String) -> Dictionary:
	if frame_id == "" or mode == "" or mode == "slit" or not (frame_id.begins_with("skin:") or ItemDB.has_item(frame_id)):
		return {}
	var style := frame_style(frame_id, frame_paint(frame_id))
	var out := {}
	for key: String in ["plate", "plate2", "fabric"]:
		if style.get(key) is Color:
			out[key] = style[key]
	return out


## An exo trooper's cooling pack, front toward -Z (against the back): a
## squat housing, two finned radiator stacks standing proud of it and a
## coolant strip down the middle lit in `lit` (the side it fights for).
static func build_cooler(color: Color, lit: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "CoolerModel"
	var shell := _solid(color.darkened(0.15), 0.0)
	var dark := _solid(color.darkened(0.5), 0.0)
	_piece(root, "Housing", BoxMesh.new(), shell, Vector3(0, 0, 0.02), Vector3(0.34, 0.4, 0.13))
	_piece(root, "Lid", BoxMesh.new(), shell, Vector3(0, 0.22, 0.0), Vector3(0.3, 0.05, 0.16))
	for side: float in [-1.0, 1.0]:
		var stack := CylinderMesh.new()
		stack.top_radius = 0.5
		stack.bottom_radius = 0.5
		stack.height = 1.0
		_piece(root, "Stack", stack, dark, Vector3(side * 0.12, 0.05, 0.12), Vector3(0.09, 0.44, 0.09))
		for i in 5:
			_piece(root, "Fin", stack, shell, Vector3(side * 0.12, -0.12 + i * 0.075, 0.12),
					Vector3(0.12, 0.012, 0.12))
	_piece(root, "Coolant", BoxMesh.new(), _solid(lit.lightened(0.25), 1.2), Vector3(0, 0.0, 0.09),
			Vector3(0.035, 0.28, 0.01))
	return root


## Hangs `part` on `bone` so that, at rest, it sits at `at` (actor space).
func _hang_at(part: Node3D, holder_name: String, bone_name: String, at: Vector3) -> Node3D:
	var bone := _skeleton.find_bone(bone_name) if _skeleton else -1
	var offset := at
	if bone >= 0:
		offset = at - _rest_at(bone_name)
	return _hang(part, holder_name, bone_name if bone >= 0 else "", offset, at, true)


## Hangs a beast's forelimb on a bone of its own at `shoulder` (the actor's
## space), so its blows swing it (`BeastAttack`); the walking skeleton has no
## arms, so the bone is added under the chest, square to the beast.
func _hang_forelimb(part: Node3D, holder_name: String, shoulder: Vector3) -> void:
	var at := _skeleton_at().affine_inverse() * shoulder
	var bone_name := "Fore.L" if at.x > 0.0 else "Fore.R"
	if _skeleton.find_bone(bone_name) < 0:
		var chest := _skeleton.get_bone_global_rest(_skeleton.find_bone("Chest"))
		CreatureModel.add_bone(_skeleton, bone_name, "Chest", chest.affine_inverse() * Transform3D(Basis.IDENTITY, at))
	_hang_at(part, holder_name, bone_name, Vector3.ZERO)


## Where a bone sits at rest, as the actor sees it.
func _rest_at(bone_name: String) -> Vector3:
	var bone := _skeleton.find_bone(bone_name)
	return (_skeleton_at() * _skeleton.get_bone_global_rest(bone)).origin


## The skeleton's place in the actor's frame while this body stands in it. What
## a body wears is fitted to it standing, and in play it goes on once the
## workers are done, by when the body may lean, or lie flat in flight. Never by
## way of the world, whose rounding would make every body's fit its own.
func _skeleton_at() -> Transform3D:
	var at := Transform3D.IDENTITY
	var walk: Node3D = _skeleton
	while walk != self:
		at = walk.transform * at
		walk = walk.get_parent_node_3d()
	return Transform3D(STANDING, Vector3.ZERO) * at


## How a standing body is turned in its actor: pack models face +Z, actors -Z.
const STANDING := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0))


## The Kiln Walker's own body (Caleb's call: not a stock model), built round
## the walking skeleton of the skin's scene, whose own mesh is hidden: a low,
## wide armored hull carried level between two heavy legs, the cannon built
## into its glacis at the height of the walker's eyes (where the tracking
## beam starts), the heat vent let into the rear armor (the weak spot: hits
## from behind or above), hip drums, armored thighs, pistons down the shins
## and broad splayed feet. Gunmetal, with panels and a lit sensor slit in
## the army's colour. Faceted low-poly blocks, like the rest of the game.
## Everything hangs on the bone it moves with, so the walk clip drives it.
func _build_walker() -> void:
	if _skeleton == null:
		return
	var metal := _solid(Color(0.36, 0.37, 0.39), 0.0)
	var dark := _solid(Color(0.13, 0.13, 0.14), 0.0)
	var piston := _solid(Color(0.6, 0.61, 0.62), 0.0)
	var paint := _solid(actor.body_color.darkened(0.3), 0.0)
	var lit := _solid(actor.body_color.lightened(0.2), 2.4)
	var hip := _rest_at("UpperLeg.L")
	var hull_bone := "Body"
	var eye := actor.eye_height
	var top := minf(eye + 0.22, actor.stand_height - 0.02)
	var low := hip.y - 0.16
	var mid := hip.y + 0.18
	var deck := eye - 0.2
	var hull := Node3D.new()
	hull.name = "WalkerHull"
	# Low and wide: the belly flares out to the hull's widest line over the
	# hips, the casemate slopes in to a deck with a long glacis, and the gun
	# house on the deck carries the cannon. Each is [left, right, front, back].
	var belly_lo := [-0.72, 0.72, -0.72, 0.76]
	var waist := [-0.88, 0.88, -1.05, 0.98]
	var shoulder := [-0.82, 0.82, -0.5, 0.88]
	var roof := [-0.62, 0.62, -0.28, 0.7]
	_block(hull, "Belly", dark, low, belly_lo, mid, waist)
	_block(hull, "Casemate", metal, mid, waist, deck, shoulder)
	_block(hull, "GunHouse", metal, deck, shoulder, top, roof)
	# Where a face is at a height, front or back, on the block it is on.
	var front_at := func(y: float) -> float:
		if y < deck:
			return lerpf(waist[2], shoulder[2], (y - mid) / (deck - mid))
		return lerpf(shoulder[2], roof[2], (y - deck) / (top - deck))
	var rake := atan2(shoulder[2] - waist[2], deck - mid)
	var house_rake := atan2(roof[2] - shoulder[2], top - deck)
	# A rim round the waist, armored sponsons over the hips and a chin
	# plate, in the army's colour.
	_block(hull, "Rim", dark, mid - 0.05, [-0.9, 0.9, -1.07, 1.0], mid + 0.02, [-0.9, 0.9, -1.07, 1.0])
	for side: float in [-1.0, 1.0]:
		_block(hull, "Sponson", paint, mid - 0.02, [side * 0.7 - 0.2, side * 0.7 + 0.2, -0.7, 0.75], mid + 0.24,
				[side * 0.66 - 0.16, side * 0.66 + 0.16, -0.5, 0.62])
	# Bolt-on armor tiles in rows down the glacis, and side plates down the
	# casemate's flanks, so its big faces read as armor.
	var tile := _solid(Color(0.31, 0.32, 0.34), 0.0)
	for row in 2:
		var tile_y := lerpf(mid, deck, 0.3 + row * 0.4)
		var count := 4 - row
		for i in count:
			var x := (i - (count - 1) * 0.5) * 0.38
			var block := _piece(hull, "Tile", BoxMesh.new(), tile,
					Vector3(x, tile_y, front_at.call(tile_y) - 0.035), Vector3(0.34, 0.2, 0.07))
			block.rotation.x = rake
	for side: float in [-1.0, 1.0]:
		var flank := _piece(hull, "FlankPlate", BoxMesh.new(), tile,
				Vector3(side * lerpf(waist[1], shoulder[1], 0.5) + side * 0.02, lerpf(mid, deck, 0.5), 0.15),
				Vector3(0.05, 0.36, 1.1))
		flank.rotation.z = side * atan2(waist[1] - shoulder[1], deck - mid)
		_piece(hull, "FlankStripe", BoxMesh.new(), paint,
				Vector3(side * (lerpf(waist[1], shoulder[1], 0.5) + 0.05), lerpf(mid, deck, 0.5), -0.55),
				Vector3(0.03, 0.36, 0.18)).rotation.z = side * atan2(waist[1] - shoulder[1], deck - mid)
	# A sensor slit across the gun house over the cannon, lit in the army's
	# colour, and a hatch and a stripe of paint on the roof.
	var slit_y := top - 0.07
	var slit := _piece(hull, "Slit", BoxMesh.new(), lit, Vector3(0, slit_y, front_at.call(slit_y) - 0.012),
			Vector3(0.66, 0.045, 0.03))
	slit.rotation.x = house_rake
	_piece(hull, "Hatch", BoxMesh.new(), dark, Vector3(0, top + 0.02, 0.22), Vector3(0.44, 0.05, 0.42))
	_piece(hull, "RoofStripe", BoxMesh.new(), paint, Vector3(0, top + 0.005, -0.12), Vector3(0.96, 0.02, 0.18))
	# The heat vent, set into the rear armor: an armored frame round a grille
	# of glowing slats in the Foundry's molten orange, louvers over it, and
	# two short stacks either side.
	var vent_y := lerpf(mid, deck, 0.5)
	var vent_z := lerpf(waist[3], shoulder[3], 0.5)
	var lean := atan2(shoulder[3] - waist[3], deck - mid)
	var vent := Node3D.new()
	vent.name = "Vent"
	vent.position = Vector3(0, vent_y, vent_z)
	vent.rotation.x = lean
	hull.add_child(vent)
	_piece(vent, "VentFrame", BoxMesh.new(), metal, Vector3(0, 0, 0.01), Vector3(0.96, 0.5, 0.07))
	_piece(vent, "Grille", BoxMesh.new(), dark, Vector3(0, 0, 0.03), Vector3(0.78, 0.38, 0.05))
	var glow := _solid(VENT_GLOW, 3.0)
	for i in 5:
		_piece(vent, "Slat", BoxMesh.new(), glow, Vector3(0, -0.15 + i * 0.075, 0.06),
				Vector3(0.7, 0.032, 0.02))
	_piece(vent, "Louver", BoxMesh.new(), paint, Vector3(0, 0.27, 0.08), Vector3(1.0, 0.06, 0.14))
	var light := OmniLight3D.new()
	light.light_color = VENT_GLOW
	light.light_energy = 1.6
	light.omni_range = 2.0
	light.shadow_enabled = false
	light.position = Vector3(0, 0, 0.35)
	vent.add_child(light)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.5
	tube.height = 1.0
	tube.radial_segments = 8
	for side: float in [-1.0, 1.0]:
		var stack := _piece(hull, "Stack", tube, dark, Vector3(side * 0.6, deck + 0.1, shoulder[3] - 0.08),
				Vector3(0.14, 0.34, 0.14))
		stack.rotation.x = 0.3
		_piece(hull, "StackCap", tube, glow, Vector3(side * 0.6, deck + 0.26, shoulder[3] - 0.03),
				Vector3(0.11, 0.02, 0.11)).rotation.x = 0.3
	# The cannon, through the glacis on the line of the walker's eyes: a
	# mantlet let into the armor, a sleeve, the long barrel and a muzzle
	# brake. It pitches with the aim (`_aim_cannon`).
	var gun := Node3D.new()
	gun.name = "Cannon"
	gun.position = Vector3(0, eye, front_at.call(eye))
	hull.add_child(gun)
	var mantlet := _piece(gun, "Mantlet", BoxMesh.new(), metal, Vector3(0, 0, 0.04), Vector3(0.5, 0.36, 0.34))
	mantlet.rotation.x = house_rake * 0.5
	_piece(gun, "MantletPaint", BoxMesh.new(), paint, Vector3(0, 0.0, -0.13), Vector3(0.36, 0.26, 0.04))
	var sleeve := _piece(gun, "Sleeve", tube, dark, Vector3(0, 0, -0.38), Vector3(0.24, 0.46, 0.24))
	sleeve.rotation.x = PI * 0.5
	var barrel := _piece(gun, "Barrel", tube, metal, Vector3(0, 0, -1.0), Vector3(0.17, 1.1, 0.17))
	barrel.rotation.x = PI * 0.5
	_piece(gun, "Brake", BoxMesh.new(), dark, Vector3(0, 0, -1.6), Vector3(0.3, 0.2, 0.24))
	var bore := _piece(gun, "Bore", tube, glow, Vector3(0, 0, -1.725), Vector3(0.09, 0.01, 0.09))
	bore.rotation.x = PI * 0.5
	_cannon = gun
	# Hip drums on the hull's flanks, where the legs hang.
	var drum := CylinderMesh.new()
	drum.top_radius = 0.5
	drum.bottom_radius = 0.5
	drum.height = 1.0
	drum.radial_segments = 10
	for side: float in [-1.0, 1.0]:
		var x := absf(hip.x) * side
		var hub := _piece(hull, "HipDrum", drum, dark, Vector3(x + side * 0.14, hip.y, hip.z), Vector3(0.5, 0.3, 0.5))
		hub.rotation.z = PI * 0.5
		var cap := _piece(hull, "HipCap", drum, metal, Vector3(x + side * 0.3, hip.y, hip.z), Vector3(0.36, 0.04, 0.36))
		cap.rotation.z = PI * 0.5
	_hang_at(hull, "WalkerHull", hull_bone, Vector3.ZERO)
	# The legs: an armored thigh, a knee drum, a shin with a ram down its
	# front, a hock drum, a shank and a broad foot with splayed toes.
	for side: String in ["L", "R"]:
		var out := Vector3(signf(_rest_at("UpperLeg." + side).x), 0.0, 0.0)
		_limb("UpperLeg." + side, "MidLeg." + side, Vector3.ZERO, Vector2(0.26, 0.36), metal, 0.0, 1.0)
		_limb("UpperLeg." + side, "MidLeg." + side, out * 0.15, Vector2(0.06, 0.4), paint, 0.12, 0.85)
		_limb("MidLeg." + side, "LowerLeg." + side, Vector3.ZERO, Vector2(0.22, 0.26), metal, 0.05, 0.95)
		_limb("MidLeg." + side, "LowerLeg." + side, Vector3.ZERO, Vector2(0.07, 0.07), piston, 0.1, 0.9, true,
				Vector3(0, 0, -0.17))
		_limb("LowerLeg." + side, "FootBack." + side, Vector3.ZERO, Vector2(0.18, 0.2), dark, 0.0, 0.9)
		_limb("LowerLeg." + side, "FootBack." + side, out * 0.12, Vector2(0.05, 0.05), piston, 0.1, 0.8, true)
		var knee := _rest_at("MidLeg." + side)
		var knee_hub := Node3D.new()
		_piece(knee_hub, "KneeDrum", drum, dark, Vector3.ZERO, Vector3(0.36, 0.34, 0.36)).rotation.z = PI * 0.5
		_piece(knee_hub, "KneePlate", BoxMesh.new(), paint, Vector3(0, 0.04, -0.17), Vector3(0.26, 0.24, 0.06))
		_hang_at(knee_hub, "Knee" + side, "MidLeg." + side, knee)
		var hock := Node3D.new()
		_piece(hock, "HockDrum", drum, dark, Vector3.ZERO, Vector3(0.26, 0.28, 0.26)).rotation.z = PI * 0.5
		_hang_at(hock, "Hock" + side, "LowerLeg." + side, _rest_at("LowerLeg." + side))
		var ankle := _rest_at("FootBack." + side)
		var foot := Node3D.new()
		_piece(foot, "Sole", BoxMesh.new(), dark, Vector3(0, 0.05, 0.0), Vector3(0.46, 0.1, 0.62))
		_piece(foot, "Ankle", BoxMesh.new(), metal, Vector3(0, 0.17, 0.04), Vector3(0.26, 0.18, 0.26))
		for toe: float in [-1.0, 0.0, 1.0]:
			var claw := _piece(foot, "Toe", BoxMesh.new(), metal, Vector3(toe * 0.16, 0.06, -0.38),
					Vector3(0.13, 0.11, 0.28))
			claw.rotation.y = -toe * 0.3
		_piece(foot, "Heel", BoxMesh.new(), metal, Vector3(0, 0.06, 0.36), Vector3(0.18, 0.1, 0.2))
		_hang_at(foot, "Foot" + side, "FootBack." + side, Vector3(ankle.x, 0.0, ankle.z))


## The lit parts of a marsh beast: the planet's fungal glow.
const CREATURE_GLOW := Color(0.5, 1.0, 0.65)
## The lit parts of a beast of the ice: the cold's blue.
const FROST_GLOW := Color(0.45, 0.85, 1.0)
## The lit parts of the rift's lava beasts: the lava's own orange.
const LAVA_GLOW := Color(1.0, 0.42, 0.1)
## The lit eyes of a beast of the sand: a dim amber.
const DUNE_GLOW := Color(1.0, 0.72, 0.3)
## A shellback's soft rear: pale, fleshy hide lit faintly from inside.
const SOFT_REAR := Color(0.95, 0.66, 0.55)


## The walker's cannon, raised and lowered with the aim (view only).
var _cannon: Node3D
## A skin that "lurks" (metres, the marsh's lurkers) sinks that far while
## its body lies low (`Actor.crouch`, held by an ambusher's brain at its
## post), so it waits under the black water with only its lit eyes at the
## surface, and rises as it comes up to strike. View only.
var _lurk_model: Node3D
var _lurk_base := 0.0
var _lurk_sink := 0.0
const LURK_RATE := 2.5


func _update_lurk(delta: float) -> void:
	var depth := float(_def.get("lurks", 0.0))
	if depth <= 0.0 or _lurk_model == null:
		return
	var want := depth * actor.crouch if not actor.is_dead else 0.0
	_lurk_sink = move_toward(_lurk_sink, want, LURK_RATE * delta)
	_lurk_model.position.y = _lurk_base - _lurk_sink


## A marsh beast's own body (DESIGN.md "Spore Marsh"), built round the
## walking skeleton of the skin's scene, whose own mesh is hidden: "stalker",
## "shellback" or "bloater". Rounded shapes, unlike the machines' blocks,
## each hung on the bone it moves with so the walk clip drives it. Lit parts
## are the planet's own glow: eyes, gills, the shellback's soft rear and the
## bloater's pustules. View only.
func _build_creature(kind: String) -> void:
	if _skeleton == null:
		return
	var lit: float = CREATURE_FRECKLES.get(kind, 0.05)
	# A beast of the ice is dry fur, lit in the cold's blue.
	var frost := kind == "feral"
	# The rift's lava beasts are dry basalt lit in the lava's orange; a
	# beast of the sand is dry hide with amber eyes.
	var lava := kind in ["hound", "crawler"]
	var sand := kind == "burrower"
	var dry := frost or lava or sand
	var lit_color := FROST_GLOW if frost else (LAVA_GLOW if lava else (DUNE_GLOW if sand else CREATURE_GLOW))
	var hide := _creature_hide(actor.body_color, lit, 0.15 if dry else 0.6)
	var dark := _creature_hide(actor.body_color.darkened(0.45), lit * 0.5, 0.1 if dry else 0.4)
	for mat: ShaderMaterial in [hide, dark]:
		mat.set_shader_parameter("glow", lit_color)
	var bone := _solid(Color(0.78, 0.74, 0.62), 0.0)
	bone.metallic = 0.0
	var glow := _solid(lit_color, 2.6)
	# Egg sacs, gill fans and spore vents glow softly from inside, never as
	# bright as the eyes.
	var soft_glow := _solid(CREATURE_GLOW.lerp(Color(0.85, 0.95, 0.7), 0.4), 0.8)
	soft_glow.roughness = 0.35
	var fan := _creature_hide(actor.body_color.lerp(Color(0.55, 0.4, 0.5), 0.5), 0.5, 0.8)
	fan.set_shader_parameter("rim", 0.3)
	# A beast sculpted in Blender (`CreatureModel`, the skin's "model") wears
	# that instead of the pieces below, in the same lit colours.
	if CreatureModel.has_model(str(_def.get("model", ""))):
		# Ice on a frost beast; on another a crystal in its world's glow, dim
		# enough for its facets to show.
		var ice := _solid(lit_color, 1.4 if frost else 0.45)
		ice.roughness = 0.15
		# Locks of fur are flat blades, seen from both sides.
		var coat := _solid(actor.body_color.lerp(Color(0.78, 0.8, 0.84), 0.45), 0.0)
		coat.roughness = 0.9
		coat.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Horn and claw are old ivory, duller than the built beasts' bone:
		# a sculpted horn is big enough to glare.
		var ivory := _solid(Color(0.5, 0.46, 0.37), 0.0)
		ivory.metallic = 0.0
		ivory.roughness = 0.55
		var plain := {"Bone": ivory, "Glow": glow, "Soft": _solid(SOFT_REAR, 0.9), "Fin": fan,
				"Moss": _creature_hide(Color(0.2, 0.24, 0.12), 0.0, 0.2), "Cap": _creature_hide(Color(0.42, 0.3, 0.36), 0.25, 0.5),
				"Ice": ice, "Fur": coat, "Weak": soft_glow}
		var worn := CreatureModel.wear(_skeleton, str(_def["model"]), plain, lit_color,
				float(_def.get("detail_tiles", 28.0)), str(_def.get("detail", "scales")))
		if not worn.is_empty():
			_materials.append_array(worn)
			return
	var body := _rest_at("Body")
	var chest := _rest_at("Chest")
	var ball := SphereMesh.new()
	ball.radial_segments = 16
	ball.rings = 8
	ball.radius = 0.5
	ball.height = 1.0
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.5
	tube.height = 1.0
	tube.radial_segments = 8
	var horn := CylinderMesh.new()
	horn.top_radius = 0.0
	horn.bottom_radius = 0.5
	horn.height = 1.0
	horn.radial_segments = 6
	var h := actor.stand_height
	match kind:
		"stalker", "broodling", "feral", "hound":
			var low := body.y * 0.95
			var trunk := Node3D.new()
			_piece(trunk, "Torso", ball, hide, Vector3(0, low, 0.0), Vector3(0.46, 0.42, 1.15) * h / 1.6)
			_piece(trunk, "Belly", ball, dark, Vector3(0, low - 0.08 * h, -0.05), Vector3(0.38, 0.3, 0.9) * h / 1.6)
			for i in 6:
				var spine := _piece(trunk, "Spine", horn, bone, Vector3(0, low + 0.2 * h / 1.6, -0.35 + i * 0.14) * Vector3(1, 1, h / 1.6),
						Vector3(0.05, 0.16, 0.05) * h / 1.6)
				spine.rotation.x = 0.5
			# The tail, tapering out behind.
			for i in 4:
				_piece(trunk, "Tail", ball, hide, Vector3(0, low + 0.02 * i, (0.6 + i * 0.26) * h / 1.6),
						Vector3(0.22 - i * 0.04, 0.2 - i * 0.035, 0.42) * h / 1.6)
			_hang_at(trunk, "CreatureTrunk", "Torso", trunk.position)
			# The head and long jaw, carried forward and low.
			var skull := Node3D.new()
			var at := Vector3(0, low + 0.12 * h, -0.72 * h / 1.6)
			_piece(skull, "Skull", ball, hide, at, Vector3(0.28, 0.26, 0.42) * h / 1.6)
			_piece(skull, "Jaw", ball, dark, at + Vector3(0, -0.08, -0.22) * h / 1.6, Vector3(0.2, 0.12, 0.42) * h / 1.6)
			for side: float in [-1.0, 1.0]:
				_piece(skull, "Eye", ball, glow, at + Vector3(side * 0.1, 0.06, -0.12) * h / 1.6,
						Vector3(0.05, 0.04, 0.05) * h / 1.6)
				for t in 3:
					var tooth := _piece(skull, "Tooth", horn, bone, at + Vector3(side * 0.07, -0.13, -0.28 - t * 0.07) * h / 1.6,
							Vector3(0.025, 0.07, 0.025) * h / 1.6)
					tooth.rotation.x = PI
			_hang_at(skull, "CreatureHead", "Head", Vector3.ZERO)
			# Hooked foreclaws, held up in front of the chest.
			for side: float in [-1.0, 1.0]:
				var arm := Node3D.new()
				var shoulder := Vector3(side * 0.18 * h / 1.6, low - 0.02, -0.38 * h / 1.6)
				var reach := _piece(arm, "Foreleg", tube, hide, shoulder + Vector3(0, -0.12, -0.08) * h / 1.6,
						Vector3(0.07, 0.3, 0.07) * h / 1.6)
				reach.rotation.x = 0.6
				for c in 3:
					var claw := _piece(arm, "Claw", horn, bone,
							shoulder + Vector3((c - 1) * 0.03, -0.28, -0.24) * h / 1.6, Vector3(0.025, 0.16, 0.025) * h / 1.6)
					claw.rotation.x = -2.2
				_hang_forelimb(arm, "Foreclaw" + ("L" if side < 0.0 else "R"), shoulder)
			# Gill fans flared behind the skull, lit along their ribs, and a
			# row of short spines down the tail.
			var frill := Node3D.new()
			for side: float in ([] if frost or lava else [-1.0, 1.0]):
				for f in 3:
					var vane := _piece(frill, "Gill", ball, fan, at + Vector3(side * (0.15 + f * 0.02), 0.04 + f * 0.05, 0.12 + f * 0.05) * h / 1.6,
							Vector3(0.02, 0.2 - f * 0.03, 0.14) * h / 1.6)
					vane.rotation = Vector3(-0.3 - f * 0.25, 0.0, side * (0.5 + f * 0.15))
			_hang_at(frill, "CreatureGills", "Head", Vector3.ZERO)
			for i in 4:
				var barb := _piece(trunk, "TailSpine", horn, bone, Vector3(0, low + 0.12 * h / 1.6 - 0.025 * i * h / 1.6, (0.62 + i * 0.26) * h / 1.6),
						Vector3(0.035, 0.11 - i * 0.015, 0.035) * h / 1.6)
				barb.rotation.x = 0.9
			if frost:
				_feral(trunk, at, low, h / 1.6, ball, horn, hide, dark)
			if kind == "hound":
				_cinder_hound(at, low, h / 1.6, ball, horn)
			if kind == "broodling":
				# Fresh from the egg: shards of shell still stuck to its back
				# and eyes too big for its head.
				var shell := _solid(Color(0.82, 0.86, 0.72), 0.25)
				shell.metallic = 0.0
				var shards := Node3D.new()
				var rng := RandomNumberGenerator.new()
				rng.seed = 31
				for i in 5:
					var shard := _piece(shards, "Shard", ball, shell, Vector3(rng.randf_range(-0.14, 0.14), low + 0.2 * h / 1.6,
							rng.randf_range(-0.3, 0.4)) * Vector3(h / 1.6, 1.0, h / 1.6), Vector3(0.16, 0.03, 0.12) * h / 1.6)
					shard.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))
				_hang_at(shards, "CreatureShards", "Torso", Vector3.ZERO)
				var big := Node3D.new()
				for side: float in [-1.0, 1.0]:
					_piece(big, "Eye", ball, glow, at + Vector3(side * 0.12, 0.08, -0.1) * h / 1.6, Vector3(0.09, 0.08, 0.09) * h / 1.6)
				_hang_at(big, "CreatureEyes", "Head", Vector3.ZERO)
			_creature_legs(hide, Vector2(0.11, 0.13), bone)
		"shellback", "elder", "crawler":
			var dome := Node3D.new()
			var mid := body.y * 0.82
			_piece(dome, "Shell", ball, hide, Vector3(0, mid + 0.1 * h, 0), Vector3(1.5, 0.95, 1.9) * h / 1.6)
			_piece(dome, "Skirt", ball, dark, Vector3(0, mid - 0.05 * h, 0), Vector3(1.6, 0.4, 2.0) * h / 1.6)
			# Plates in rows down the dome.
			for row in 3:
				for i in 3:
					# On the dome's curve: an ellipsoid's surface over the
					# plate's spot across and along it.
					var px := (i - 1) * 0.42
					var pz := -0.5 + row * 0.5
					var up := 0.475 * sqrt(maxf(0.0, 1.0 - pow(px / 0.75, 2.0) - pow(pz / 0.95, 2.0)))
					var plate := _piece(dome, "Plate", ball, dark,
							Vector3(px * h / 1.6, mid + 0.1 * h + up * h / 1.6, pz * h / 1.6), Vector3(0.38, 0.09, 0.42) * h / 1.6)
					plate.rotation = Vector3(-pz * 0.9, 0, -px * 1.2)
			# The soft rear: pale hide between the back plates, lit from inside.
			var soft := _solid(Color(1.0, 0.78, 0.45), 2.4) if lava else _solid(SOFT_REAR, 0.9)
			soft.metallic = 0.0
			_piece(dome, "SoftRear", ball, soft, Vector3(0, mid + 0.05 * h, 0.86 * h / 1.6), Vector3(0.7, 0.5, 0.3) * h / 1.6)
			_hang_at(dome, "CreatureShell", "Torso", Vector3.ZERO)
			var face := Node3D.new()
			var at := Vector3(0, mid - 0.02 * h, -1.0 * h / 1.6)
			_piece(face, "Head", ball, dark, at, Vector3(0.6, 0.42, 0.5) * h / 1.6)
			_piece(face, "Brow", ball, hide, at + Vector3(0, 0.13, -0.04) * h / 1.6, Vector3(0.64, 0.16, 0.42) * h / 1.6)
			for side: float in [-1.0, 1.0]:
				_piece(face, "Eye", ball, glow, at + Vector3(side * 0.18, 0.06, -0.22) * h / 1.6,
						Vector3(0.06, 0.05, 0.05) * h / 1.6)
				var tusk := _piece(face, "Tusk", horn, bone, at + Vector3(side * 0.2, -0.08, -0.3) * h / 1.6,
						Vector3(0.06, 0.26, 0.06) * h / 1.6)
				tusk.rotation.x = -1.9
			# A hooked beak under the brow.
			var beak := _piece(face, "Beak", horn, bone, at + Vector3(0, -0.06, -0.3) * h / 1.6, Vector3(0.16, 0.24, 0.14) * h / 1.6)
			beak.rotation.x = -2.0
			_hang_at(face, "CreatureHead", "Head", Vector3.ZERO)
			if kind == "crawler":
				_magma_crawler(mid, h / 1.6, ball, horn, tube)
				_creature_legs(dark, Vector2(0.24, 0.26), bone)
				return
			# What grows on an old shell: tufts of moss in the seams and a few
			# small fungal caps, lit underneath.
			var growth := Node3D.new()
			var moss := _creature_hide(Color(0.2, 0.24, 0.12), 0.0, 0.2)
			var cap_mat := _creature_hide(Color(0.42, 0.3, 0.36), 0.25, 0.5)
			var grow_rng := RandomNumberGenerator.new()
			grow_rng.seed = 17
			for i in 10:
				var px := grow_rng.randf_range(-0.6, 0.6)
				var pz := grow_rng.randf_range(-0.75, 0.7)
				var up := 0.475 * sqrt(maxf(0.0, 1.0 - pow(px / 0.75, 2.0) - pow(pz / 0.95, 2.0)))
				var spot := Vector3(px * h / 1.6, mid + 0.1 * h + up * h / 1.6, pz * h / 1.6)
				if i < 6:
					_piece(growth, "Moss", ball, moss, spot, Vector3(0.22, 0.07, 0.2) * h / 1.6)
					continue
				var tall := grow_rng.randf_range(0.12, 0.22) * h / 1.6
				_strand(growth, "CapStem", tube, bone, spot, spot + Vector3(0, tall, 0), 0.025 * h / 1.6)
				_piece(growth, "Cap", ball, cap_mat, spot + Vector3(0, tall, 0), Vector3(0.16, 0.05, 0.16) * h / 1.6)
				_piece(growth, "CapGills", ball, soft_glow, spot + Vector3(0, tall - 0.012 * h, 0), Vector3(0.13, 0.02, 0.13) * h / 1.6)
			_hang_at(growth, "CreatureGrowth", "Torso", Vector3.ZERO)
			if kind == "elder":
				_shellback_elder(at, mid, h / 1.6, ball, tube, horn, hide, dark, bone, soft_glow)
			_creature_legs(dark, Vector2(0.24, 0.26), bone)
		"lurker", "drowned", "burrower":
			# Long and flat, made to lie in the water: a broad, low trunk, a
			# wide flat skull with a jaw half its length, a lit lure hung
			# over the snout on a stalk and a heavy tail.
			var k := h / 1.4
			var low := body.y * 0.7
			var trunk := Node3D.new()
			_piece(trunk, "Torso", ball, hide, Vector3(0, low, 0.1 * k), Vector3(0.8, 0.34, 1.7) * k)
			_piece(trunk, "Belly", ball, dark, Vector3(0, low - 0.1 * k, 0.1 * k), Vector3(0.7, 0.2, 1.5) * k)
			for i in 7:
				var scute := _piece(trunk, "Scute", ball, dark, Vector3(0, low + 0.15 * k, (-0.55 + i * 0.2) * k),
						Vector3(0.22, 0.08, 0.16) * k)
				scute.rotation.x = 0.2
			for i in 4:
				_piece(trunk, "Tail", ball, hide, Vector3(0, low - 0.02 * i, (1.0 + i * 0.32) * k),
						Vector3(0.36 - i * 0.07, 0.22 - i * 0.04, 0.5) * k)
			# Fins along its flanks, which ripple the water as it lies there.
			for side: float in ([] if sand else [-1.0, 1.0]):
				for i in 4:
					var fin := _piece(trunk, "Fin", ball, fan, Vector3(side * 0.4, low, (-0.4 + i * 0.34)) * k,
							Vector3(0.3, 0.02, 0.2) * k)
					fin.rotation = Vector3(0, side * 0.3, -side * 0.25)
			_hang_at(trunk, "CreatureTrunk", "Torso", Vector3.ZERO)
			var skull := Node3D.new()
			var at := Vector3(0, low + 0.06 * k, -0.95 * k)
			_piece(skull, "Skull", ball, hide, at, Vector3(0.62, 0.22, 0.62) * k)
			_piece(skull, "Jaw", ball, dark, at + Vector3(0, -0.09, -0.12) * k, Vector3(0.58, 0.12, 0.7) * k)
			for side: float in [-1.0, 1.0]:
				_piece(skull, "Eye", ball, glow, at + Vector3(side * 0.2, 0.11, 0.05) * k, Vector3(0.07, 0.05, 0.07) * k)
				for t in 4:
					var fang := _piece(skull, "Tooth", horn, bone, at + Vector3(side * (0.24 - t * 0.03), -0.06, -0.12 - t * 0.09) * k,
							Vector3(0.03, 0.09, 0.03) * k)
					fang.rotation.x = PI
			if sand:
				# No lure and no barbels: a burrower feels for its prey.
				_hang_at(skull, "CreatureHead", "Head", Vector3.ZERO)
				_dune_burrower(at, low, k, ball, horn, dark, bone)
				_creature_legs(dark, Vector2(0.15, 0.17), bone)
				return
			var stalk := _piece(skull, "LureStalk", tube, dark, at + Vector3(0, 0.3, -0.2) * k, Vector3(0.03, 0.42, 0.03) * k)
			stalk.rotation.x = -0.7
			_piece(skull, "Lure", ball, glow, at + Vector3(0, 0.44, -0.4) * k, Vector3(0.09, 0.09, 0.09) * k)
			# Barbels hanging off the jaw, feeling the water.
			for b in 4:
				var root_at := at + Vector3((b - 1.5) * 0.12, -0.12, -0.3 + absf(b - 1.5) * 0.08) * k
				_strand(skull, "Barbel", tube, dark, root_at, root_at + Vector3((b - 1.5) * 0.05, -0.13, -0.08) * k, 0.016 * k)
			_hang_at(skull, "CreatureHead", "Head", Vector3.ZERO)
			if kind == "drowned":
				_drowned_lurker(at, low, k, ball, tube, horn, hide, dark, bone, glow, soft_glow)
			_creature_legs(dark, Vector2(0.15, 0.17), bone)
		"keeper", "brood_mother":
			# The brood's keeper: a hunched giant of the stalkers' kind,
			# its back heaped with lit egg sacs, long arms ending in hooks.
			var k := h / 2.4
			var trunk := Node3D.new()
			var mid := body.y * 0.95
			_piece(trunk, "Torso", ball, hide, Vector3(0, mid, 0), Vector3(0.95, 0.85, 1.25) * k)
			_piece(trunk, "Belly", ball, dark, Vector3(0, mid - 0.18 * k, -0.08 * k), Vector3(0.8, 0.6, 1.0) * k)
			var rng := RandomNumberGenerator.new()
			rng.seed = 23
			for i in 9:
				var spot := Vector3(rng.randf_range(-0.32, 0.32), 0.36 + rng.randf() * 0.12, rng.randf_range(-0.2, 0.5)) * k
				_piece(trunk, "EggSac", ball, soft_glow, Vector3(0, mid, 0) + spot, Vector3.ONE * rng.randf_range(0.18, 0.28) * k)
			# A skin of hide drawn over the heap, the eggs showing through.
			_piece(trunk, "Membrane", ball, fan, Vector3(0, mid + 0.36 * k, 0.15 * k), Vector3(0.8, 0.22, 0.85) * k)
			# Feeding tendrils trailing from under the belly.
			for i in 6:
				var from := Vector3(cos(i * 1.05) * 0.3, mid - 0.4, -0.1 + sin(i * 1.05) * 0.3) * Vector3(k, 1.0, k)
				_strand(trunk, "Tendril", tube, dark, from, from + Vector3(cos(i * 2.3) * 0.08, -0.5, 0.1) * k, 0.03 * k)
			for i in 5:
				var spine := _piece(trunk, "Spine", horn, bone, Vector3((i - 2) * 0.16 * k, mid + 0.4 * k, -0.35 * k),
						Vector3(0.06, 0.26, 0.06) * k)
				spine.rotation.x = -0.4
			_hang_at(trunk, "CreatureTrunk", "Torso", Vector3.ZERO)
			var skull := Node3D.new()
			var at := Vector3(0, mid + 0.06 * k, -0.78 * k)
			_piece(skull, "Skull", ball, hide, at, Vector3(0.42, 0.36, 0.48) * k)
			_piece(skull, "Jaw", ball, dark, at + Vector3(0, -0.13, -0.16) * k, Vector3(0.34, 0.16, 0.44) * k)
			for side: float in [-1.0, 1.0]:
				for e in 2:
					_piece(skull, "Eye", ball, glow, at + Vector3(side * (0.11 + e * 0.07), 0.08 + e * 0.05, -0.17) * k,
							Vector3(0.045, 0.04, 0.045) * k)
			_hang_at(skull, "CreatureHead", "Head", Vector3.ZERO)
			for side: float in [-1.0, 1.0]:
				var arm := Node3D.new()
				var shoulder := Vector3(side * 0.42 * k, mid + 0.1 * k, -0.45 * k)
				var upper := _piece(arm, "Arm", tube, hide, shoulder + Vector3(side * 0.06, -0.3, -0.1) * k,
						Vector3(0.12, 0.7, 0.12) * k)
				upper.rotation.x = 0.35
				for c in 3:
					var hook := _piece(arm, "Claw", horn, bone,
							shoulder + Vector3(side * 0.08 + (c - 1) * 0.05, -0.72, -0.3) * k, Vector3(0.04, 0.26, 0.04) * k)
					hook.rotation.x = -2.0
				_hang_forelimb(arm, "Foreclaw" + ("L" if side < 0.0 else "R"), shoulder)
			if kind == "brood_mother":
				_brood_mother(trunk, skull, mid, k, ball, tube, horn, hide, fan, soft_glow, bone)
			_creature_legs(hide, Vector2(0.2, 0.22), bone)
		"bloater":
			var sac := Node3D.new()
			var at := Vector3(0, (chest.y + body.y) * 0.5, 0)
			_piece(sac, "Sac", ball, hide, at, Vector3(1.3, 1.4, 1.3) * h / 2.1)
			_piece(sac, "Belly", ball, dark, at + Vector3(0, -0.42, 0) * h / 2.1, Vector3(1.0, 0.6, 1.0) * h / 2.1)
			var rng := RandomNumberGenerator.new()
			rng.seed = 11
			for i in 12:
				var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
				_piece(sac, "Pustule", ball, glow, at + dir * 0.66 * h / 2.1, Vector3.ONE * rng.randf_range(0.1, 0.18) * h / 2.1)
			for i in 5:
				var tendril := _piece(sac, "Tendril", tube, dark,
						at + Vector3(cos(i * 1.3) * 0.35, -0.75, sin(i * 1.3) * 0.35) * h / 2.1, Vector3(0.04, 0.5, 0.04) * h / 2.1)
				tendril.rotation.z = cos(i * 2.1) * 0.25
			# Spore vents round its crown, lit inside, and veins of glow
			# running down the sac.
			for i in 4:
				var a := i * TAU / 4.0 + 0.4
				var foot := at + Vector3(cos(a) * 0.3, 0.6, sin(a) * 0.3) * h / 2.1
				var tip := foot + Vector3(cos(a) * 0.08, 0.2, sin(a) * 0.08) * h / 2.1
				_strand(sac, "Vent", tube, dark, foot, tip, 0.06 * h / 2.1)
				_piece(sac, "VentGlow", ball, soft_glow, tip, Vector3(0.09, 0.04, 0.09) * h / 2.1)
			for i in 7:
				var a := i * TAU / 7.0
				for seg in 3:
					var t0 := 0.3 + seg * 0.4
					var p0 := at + Vector3(cos(a + seg * 0.2) * sin(t0), cos(t0), sin(a + seg * 0.2) * sin(t0)) * 0.66 * h / 2.1
					var p1 := at + Vector3(cos(a + seg * 0.2 + 0.2) * sin(t0 + 0.4), cos(t0 + 0.4), sin(a + seg * 0.2 + 0.2) * sin(t0 + 0.4)) * 0.66 * h / 2.1
					_strand(sac, "Vein", tube, soft_glow, p0, p1, 0.014 * h / 2.1)
			_hang_at(sac, "CreatureSac", "Chest", Vector3.ZERO)
			var face := Node3D.new()
			var mouth := at + Vector3(0, -0.25, -0.62) * h / 2.1
			_piece(face, "Mouth", ball, dark, mouth, Vector3(0.36, 0.22, 0.2) * h / 2.1)
			for side: float in [-1.0, 1.0]:
				_piece(face, "Eye", ball, glow, mouth + Vector3(side * 0.12, 0.16, -0.06) * h / 2.1,
						Vector3(0.06, 0.06, 0.05) * h / 2.1)
			_hang_at(face, "CreatureHead", "Head", Vector3.ZERO)
			_creature_legs(dark, Vector2(0.14, 0.16), bone)


## A Feral Stalker (the look "feral"): the stalker's body furred against the
## cold. A shaggy ruff round the neck and shoulders, tufts down the flanks, a
## mane of ice spines lit from inside down the back, frost on the brow, and
## long hooked blades of ice-blue horn over the foreclaws (its weapon). Built
## on the stalker's own pieces (`k` its scale, `at` its skull, `low` the line
## of its back).
func _feral(trunk: Node3D, at: Vector3, low: float, k: float, ball: SphereMesh, horn: CylinderMesh,
		hide: Material, dark: Material) -> void:
	var ice := _solid(FROST_GLOW, 1.4)
	ice.roughness = 0.15
	var pale := _creature_hide(actor.body_color.lerp(Color(0.82, 0.86, 0.9), 0.55), 0.0, 0.05)
	pale.set_shader_parameter("glow", FROST_GLOW)
	# The ruff: overlapping tufts of pale fur round the neck and shoulders.
	for i in 7:
		var a := (i - 3) * 0.42
		var tuft := _piece(trunk, "Ruff", ball, pale, Vector3(sin(a) * 0.24, low + 0.1 + cos(a) * 0.05, -0.42) * Vector3(k, 1.0, k),
				Vector3(0.2, 0.26, 0.24) * k)
		tuft.rotation = Vector3(0.4, 0.0, -a * 0.6)
	# Tufts down the flanks, the fur hanging long under the belly.
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var tuft := _piece(trunk, "Fur", horn, dark, Vector3(side * 0.2, low - 0.12, -0.25 + i * 0.2) * Vector3(k, 1.0, k),
					Vector3(0.07, 0.2, 0.07) * k)
			tuft.rotation = Vector3(PI, 0.0, side * 0.35)
	# The mane: a double row of ice spines down the back, tallest at the
	# shoulders.
	for i in 7:
		var tall := (0.26 - i * 0.025) * k
		for side: float in [-1.0, 1.0]:
			var spike := _piece(trunk, "IceSpine", horn, ice, Vector3(side * 0.06 * k, low + 0.2 * k + tall * 0.4, (-0.4 + i * 0.13) * k),
					Vector3(0.05 * k, tall, 0.05 * k))
			spike.rotation = Vector3(0.55, 0.0, side * 0.3)
	# Frost on the brow and a pair of swept horns.
	var crown := Node3D.new()
	_piece(crown, "Brow", ball, pale, at + Vector3(0, 0.1, -0.04) * k, Vector3(0.3, 0.1, 0.3) * k)
	for side: float in [-1.0, 1.0]:
		var horn_piece := _piece(crown, "Horn", horn, ice, at + Vector3(side * 0.1, 0.16, 0.12) * k, Vector3(0.04, 0.24, 0.04) * k)
		horn_piece.rotation = Vector3(1.1, 0.0, side * 0.35)
	_hang_at(crown, "FeralBrow", "Head", Vector3.ZERO)
	# Its blades: a long hooked spur of ice horn along each foreleg.
	for side: float in [-1.0, 1.0]:
		var spur := Node3D.new()
		var shoulder := Vector3(side * 0.18 * k, low - 0.02, -0.38 * k)
		var blade := _piece(spur, "Spur", horn, ice, shoulder + Vector3(side * 0.05, -0.2, -0.26) * k, Vector3(0.04, 0.42, 0.06) * k)
		blade.rotation = Vector3(-2.3, 0.0, 0.0)
		_hang_at(spur, "FeralSpur" + ("L" if side < 0.0 else "R"), "Chest", Vector3.ZERO)


## A Cinder Hound (the look "cinder_hound"): the stalker's lean body under
## basalt, lava glowing in the cracks between the plates down its back, a
## burning maw, a ruff of basalt shards round the neck and a tail that ends
## in an ember. Built on the stalker's own pieces (`k` its scale, `at` its
## skull, `low` the line of its back).
func _cinder_hound(at: Vector3, low: float, k: float, ball: SphereMesh, horn: CylinderMesh) -> void:
	var basalt := _creature_hide(Color(0.09, 0.08, 0.08), 0.0, 0.05)
	basalt.set_shader_parameter("glow", LAVA_GLOW)
	var molten := _solid(LAVA_GLOW, 2.4)
	var back := Node3D.new()
	# The lava under the back, showing between the plates laid over it.
	_piece(back, "Seam", ball, molten, Vector3(0, low + 0.16 * k, 0.0), Vector3(0.24, 0.06, 0.95) * k)
	for i in 6:
		for side: float in [-1.0, 1.0]:
			var plate := _piece(back, "Plate", ball, basalt, Vector3(side * 0.07, low + 0.2, -0.38 + i * 0.15) * Vector3(k, 1.0, k),
					Vector3(0.18, 0.07, 0.14) * k)
			plate.rotation = Vector3(0.15, 0.0, -side * 0.35)
	# A ruff of basalt shards round the neck.
	for i in 7:
		var a := (i - 3) * 0.42
		var shard := _piece(back, "Shard", horn, basalt, Vector3(sin(a) * 0.2, low + 0.12 + cos(a) * 0.05, -0.44) * Vector3(k, 1.0, k),
				Vector3(0.06, 0.24, 0.06) * k)
		shard.rotation = Vector3(0.9, 0.0, -a * 0.8)
	# The ember at the tail's end.
	_piece(back, "Ember", ball, molten, Vector3(0, low - 0.04, 1.6 * k), Vector3(0.1, 0.1, 0.14) * k)
	_hang_at(back, "HoundBack", "Torso", Vector3.ZERO)
	# The maw burns inside, and the brow is a basalt ridge.
	var face := Node3D.new()
	_piece(face, "Maw", ball, molten, at + Vector3(0, -0.04, -0.2) * k, Vector3(0.14, 0.05, 0.34) * k)
	_piece(face, "Brow", ball, basalt, at + Vector3(0, 0.1, -0.06) * k, Vector3(0.3, 0.08, 0.3) * k)
	for side: float in [-1.0, 1.0]:
		var spike := _piece(face, "BrowSpike", horn, basalt, at + Vector3(side * 0.1, 0.14, 0.12) * k, Vector3(0.04, 0.2, 0.04) * k)
		spike.rotation = Vector3(1.2, 0.0, side * 0.3)
	_hang_at(face, "HoundFace", "Head", Vector3.ZERO)


## A Magma Crawler (the look "magma_crawler"): a shellback's body whose dome
## is cooling basalt, lava running in the seams between its plates and out
## of three chimneys on its back, dripping from under its skirt where it
## burns the ground it walks on. Built on the shellback's own pieces
## (`mid` the line of its middle, `k` its scale).
func _magma_crawler(mid: float, k: float, ball: SphereMesh, horn: CylinderMesh, tube: CylinderMesh) -> void:
	var molten := _solid(LAVA_GLOW, 2.4)
	var basalt := _creature_hide(Color(0.1, 0.09, 0.085), 0.0, 0.05)
	basalt.set_shader_parameter("glow", LAVA_GLOW)
	var shell := Node3D.new()
	var top := mid + 0.16 * k
	# The dome's surface over a spot across (`px`) and along (`pz`) it.
	var surface := func(px: float, pz: float) -> Vector3:
		var up := 0.475 * sqrt(maxf(0.0, 1.0 - pow(px / 0.75, 2.0) - pow(pz / 0.95, 2.0)))
		return Vector3(px * k, top + up * 1.03 * k, pz * k)
	# Seams across the dome between the rows of plates, and down it between
	# the columns, each a chain of short glowing tubes on its curve.
	for pz: float in [-0.25, 0.25]:
		for i in 8:
			var a: Vector3 = surface.call(-0.7 + i * 0.175, pz)
			var b: Vector3 = surface.call(-0.7 + (i + 1) * 0.175, pz)
			_strand(shell, "Seam", tube, molten, a, b, 0.035 * k)
	for px: float in [-0.21, 0.21]:
		for i in 8:
			var a: Vector3 = surface.call(px, -0.88 + i * 0.22)
			var b: Vector3 = surface.call(px, -0.88 + (i + 1) * 0.22)
			_strand(shell, "Seam", tube, molten, a, b, 0.035 * k)
	# Chimneys of basalt, lava welling at their mouths.
	for i in 3:
		var foot: Vector3 = surface.call((i - 1) * 0.32, -0.05 + absf(i - 1) * 0.3)
		_strand(shell, "Chimney", tube, basalt, foot, foot + Vector3(0, 0.22, 0.04) * k, 0.07 * k)
		_piece(shell, "Vent", ball, molten, foot + Vector3(0, 0.23, 0.04) * k, Vector3(0.1, 0.05, 0.1) * k)
	# Drips under the skirt.
	for i in 6:
		var a := i * TAU / 6.0 + 0.3
		var drip := _piece(shell, "Drip", horn, molten, Vector3(cos(a) * 0.62, 0.0, sin(a) * 0.78) * k + Vector3(0, mid - 0.32 * k, 0),
				Vector3(0.05, 0.14, 0.05) * k)
		drip.rotation.x = PI
	_hang_at(shell, "CrawlerMagma", "Torso", Vector3.ZERO)


## A Dune Burrower (the look "dune_burrower"): a lurker's long, flat body in
## a sand hide, with a shovel of horn for a snout, a ridge of digging spades
## down its back and broad spade claws to dig with. Built on the lurker's
## own pieces (`k` its scale, `at` its skull, `low` the line of its back).
func _dune_burrower(at: Vector3, low: float, k: float, ball: SphereMesh, horn: CylinderMesh, dark: Material,
		bone: Material) -> void:
	var head := Node3D.new()
	var shovel := _piece(head, "Shovel", ball, bone, at + Vector3(0, 0.02, -0.42) * k, Vector3(0.52, 0.06, 0.36) * k)
	shovel.rotation.x = 0.15
	_piece(head, "Crest", ball, dark, at + Vector3(0, 0.12, 0.05) * k, Vector3(0.3, 0.1, 0.4) * k)
	for side: float in [-1.0, 1.0]:
		var horn_piece := _piece(head, "Horn", horn, bone, at + Vector3(side * 0.22, 0.1, 0.18) * k, Vector3(0.05, 0.26, 0.05) * k)
		horn_piece.rotation = Vector3(1.3, 0.0, side * 0.5)
	_hang_at(head, "BurrowerHead", "Head", Vector3.ZERO)
	var back := Node3D.new()
	for i in 6:
		var spade := _piece(back, "Spade", ball, bone, Vector3(0, low + 0.2 * k, (-0.5 + i * 0.24) * k),
				Vector3(0.03, 0.2 - absf(i - 2.5) * 0.02, 0.18) * k)
		spade.rotation.x = 0.4
	_hang_at(back, "BurrowerBack", "Torso", Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		var claw := _piece(arm, "Spade", ball, bone, Vector3(side * 0.44, low - 0.12, -0.55) * Vector3(k, 1.0, k), Vector3(0.2, 0.04, 0.24) * k)
		claw.rotation = Vector3(0.2, side * 0.4, -side * 0.3)
		_hang_forelimb(arm, "BurrowerClaw" + ("L" if side < 0.0 else "R"), Vector3(side * 0.24, low, -0.45) * Vector3(k, 1.0, k))


## A brood mother (a keeper's body grown old and huge, `Look.SKINS`
## A lurker grown old in the deep (the look "drowned_lurker", creature
## "drowned"): a crown of three more lures on stalks over its skull, a
## ridge of jagged bony plates down its back, weed hanging in beards from
## its jaw and flanks, glowcaps grown on it like barnacles, and old roots it
## dragged down with it still stuck through its back. Built on the lurker's
## own pieces (`k` its scale).
func _drowned_lurker(at: Vector3, low: float, k: float, ball: SphereMesh, tube: CylinderMesh,
		horn: CylinderMesh, _hide: Material, dark: Material, bone: Material, glow: Material, soft_glow: Material) -> void:
	var head := Node3D.new()
	var back := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 67
	var weed := _creature_hide(Color(0.1, 0.16, 0.1), 0.0, 0.2)
	var wood := _creature_hide(Color(0.24, 0.18, 0.15), 0.02, 0.25)
	# A crown of lures: three stalks fanned over the skull.
	for i in 3:
		var side := float(i - 1)
		var root_at := at + Vector3(side * 0.18, 0.1, 0.12) * k
		var tip := root_at + Vector3(side * 0.28, 0.42 - absf(side) * 0.1, -0.3) * k
		_strand(head, "Crown", tube, dark, root_at, tip, 0.03 * k)
		_piece(head, "CrownLure", ball, glow, tip, Vector3.ONE * 0.08 * k)
	# Weed in beards from the jaw.
	for i in 6:
		var from := at + Vector3(rng.randf_range(-0.28, 0.28), -0.14, rng.randf_range(-0.35, 0.1)) * k
		_strand(head, "Weed", tube, weed, from, from + Vector3(rng.randf_range(-0.05, 0.05), -rng.randf_range(0.2, 0.4), 0.05) * k, 0.025 * k)
	# Bony plates down the back, glowcap barnacles and weed on the flanks.
	for i in 8:
		var z := (-0.6 + i * 0.22) * k
		var plate := _piece(back, "BackPlate", horn, bone, Vector3(0, low + 0.2 * k, z), Vector3(0.1, 0.22 - absf(i - 3.5) * 0.02, 0.1) * k)
		plate.rotation.x = 0.4
	for i in 10:
		var spot := Vector3(rng.randf_range(-0.32, 0.32), low + 0.14 * k, rng.randf_range(-0.6, 0.9) * k)
		spot.x *= k
		_piece(back, "Barnacle", ball, soft_glow, spot, Vector3(0.09, 0.05, 0.09) * k)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			var from := Vector3(side * 0.4 * k, low - 0.02 * k, (-0.5 + i * 0.4) * k)
			_strand(back, "FlankWeed", tube, weed, from, from + Vector3(side * 0.05, -0.25, 0.08) * k, 0.03 * k)
	# Old roots dragged down with it, stuck through its back.
	for i in 3:
		var from := Vector3(rng.randf_range(-0.2, 0.2) * k, low, rng.randf_range(-0.3, 0.7) * k)
		var to := from + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.5, 0.8), rng.randf_range(0.1, 0.4)) * k
		_strand(back, "StuckRoot", tube, wood, from, to, 0.06 * k)
		_piece(back, "RootEnd", ball, wood, to, Vector3.ONE * 0.08 * k)
	_hang_at(head, "DrownedCrown", "Head", Vector3.ZERO)
	_hang_at(back, "DrownedBack", "Torso", Vector3.ZERO)


## What an old shellback grows into (the look "shellback_elder", creature
## "elder"): a ram of horn over its brow, two great horns swept forward, a
## ridge of jagged plates down the dome, a garden of fungus and hanging moss
## on its back and pale scars on its front. Built on the shellback's own
## pieces (`k` its scale), so its soft rear still shows.
func _shellback_elder(at: Vector3, mid: float, k: float, ball: SphereMesh,
		tube: CylinderMesh, horn: CylinderMesh, hide: Material, dark: Material, bone: Material, soft_glow: Material) -> void:
	var face := Node3D.new()
	var dome := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 53
	var old_bone := _solid(Color(0.66, 0.6, 0.48), 0.0)
	old_bone.metallic = 0.0
	old_bone.roughness = 0.9
	# The ram: a thick shield of horn over the brow, scarred pale.
	_piece(face, "Ram", ball, old_bone, at + Vector3(0, 0.2, -0.12) * k, Vector3(0.82, 0.34, 0.5) * k)
	for i in 5:
		var scar := _piece(face, "Scar", ball, bone, at + Vector3(rng.randf_range(-0.3, 0.3), 0.3, -0.34) * k,
				Vector3(0.05, 0.03, 0.18) * k)
		scar.rotation = Vector3(0.3, rng.randf_range(-0.6, 0.6), rng.randf_range(-0.4, 0.4))
	# Two great horns, out from the ram and swept forward, in segments.
	for side: float in [-1.0, 1.0]:
		var points: Array[Vector3] = []
		for seg in 6:
			var t := seg / 5.0
			points.append(at + Vector3(side * (0.32 + 0.38 * t), 0.24 + 0.32 * sin(t * 2.4), -0.1 - 0.62 * t) * k)
		for seg in 5:
			_strand(face, "Horn", horn if seg == 4 else tube, old_bone, points[seg], points[seg + 1],
					(0.11 - seg * 0.018) * k)
	# A ridge of jagged plates down the dome's spine.
	for i in 6:
		var pz := -0.65 + i * 0.26
		var up := 0.475 * sqrt(maxf(0.0, 1.0 - pow(pz / 0.95, 2.0)))
		var spike := _piece(dome, "Ridge", horn, dark, Vector3(0, mid + 0.1 * 1.6 * k + (up + 0.08) * k, pz * k),
				Vector3(0.16, 0.3 - absf(pz) * 0.12, 0.12) * k)
		spike.rotation.x = 0.35
	# A garden on its back: fungus stalks with lit gills, and moss hanging
	# in beards from the skirt.
	var moss := _creature_hide(Color(0.22, 0.27, 0.13), 0.0, 0.2)
	var cap_mat := _creature_hide(Color(0.5, 0.36, 0.3), 0.25, 0.5)
	for i in 7:
		var px := rng.randf_range(-0.55, 0.55)
		var pz := rng.randf_range(-0.3, 0.6)
		var up := 0.475 * sqrt(maxf(0.0, 1.0 - pow(px / 0.75, 2.0) - pow(pz / 0.95, 2.0)))
		var spot := Vector3(px, 0.1 * 1.6 + up, pz) * k + Vector3(0, mid, 0)
		var tall := rng.randf_range(0.25, 0.5) * k
		_strand(dome, "GardenStem", tube, bone, spot, spot + Vector3(rng.randf_range(-0.05, 0.05) * k, tall, 0), 0.04 * k)
		var wide := rng.randf_range(0.2, 0.34) * k
		_piece(dome, "GardenCap", ball, cap_mat, spot + Vector3(0, tall, 0), Vector3(wide, wide * 0.3, wide))
		_piece(dome, "GardenGills", ball, soft_glow, spot + Vector3(0, tall - 0.02 * k, 0), Vector3(wide, wide * 0.12, wide) * 0.85)
	for i in 14:
		var a := rng.randf() * TAU
		if absf(sin(a)) < 0.25 and cos(a) > 0.0:
			continue
		var rim := Vector3(sin(a) * 0.78, -0.02, cos(a) * 0.98) * k + Vector3(0, mid - 0.05 * 1.6 * k, 0)
		var hang := rng.randf_range(0.15, 0.35) * k
		_strand(dome, "Beard", tube, moss, rim, rim + Vector3(0, -hang, 0), 0.05 * k)
	_piece(dome, "Hide", ball, hide, Vector3(0, mid - 0.1 * k, 0), Vector3(1.3, 0.3, 1.7) * k)
	_hang_at(face, "ElderRam", "Head", Vector3.ZERO)
	_hang_at(dome, "ElderBack", "Torso", Vector3.ZERO)


## "brood_mother"): a swollen abdomen dragging behind, studded with lit eggs
## and veined with glow, woody roots grown out of her back and arching down
## to the ground behind her, and a crown of root horns swept back from the
## skull. Pieces hang on the keeper's own trunk and skull.
func _brood_mother(trunk: Node3D, skull: Node3D, mid: float, k: float, ball: SphereMesh, tube: CylinderMesh,
		horn: CylinderMesh, hide: Material, membrane: Material, soft_glow: Material, bone: Material) -> void:
	var wood := _creature_hide(Color(0.24, 0.18, 0.15), 0.02, 0.25)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var belly := Vector3(0, mid - 0.05 * k, 1.05 * k)
	var size := Vector3(1.05, 0.95, 1.6) * k
	_piece(trunk, "Abdomen", ball, membrane, belly, size)
	_piece(trunk, "AbdomenUnder", ball, hide, belly + Vector3(0, -0.12, 0.05) * k, size * Vector3(0.9, 0.7, 0.95))
	# Eggs bulging through the abdomen's skin, and veins of glow over it.
	for i in 16:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1), rng.randf_range(-0.6, 1)).normalized()
		_piece(trunk, "Egg", ball, soft_glow, belly + dir * size * 0.47, Vector3.ONE * rng.randf_range(0.14, 0.24) * k)
	for i in 6:
		var a := -0.9 + i * 0.36
		var points: Array[Vector3] = []
		for seg in 5:
			var t := -0.9 + seg * 0.45
			points.append(belly + Vector3(sin(a) * cos(t), sin(t) * 0.8 + 0.25, cos(a) * cos(t) * 0.9).normalized() * size * 0.5)
		for seg in 4:
			_strand(trunk, "Vein", tube, soft_glow, points[seg], points[seg + 1], 0.02 * k)
	# Roots grown out of her back, arching up and down to the ground.
	for i in 6:
		var side := -1.0 if i % 2 == 0 else 1.0
		var spread := 0.25 + float(i >> 1) * 0.3
		var from := Vector3(side * 0.18 * k, mid + 0.4 * k, (0.1 + float(i >> 1) * 0.35) * k)
		var peak := from + Vector3(side * spread * 0.6, 0.55 + rng.randf() * 0.25, 0.3) * k
		var foot := Vector3(side * (0.7 + spread) * k, 0.05, (0.6 + float(i >> 1) * 0.55) * k)
		var points: Array[Vector3] = []
		for seg in 7:
			var t := seg / 6.0
			points.append(from.lerp(peak, t).lerp(peak.lerp(foot, t), t))
		for seg in 6:
			_strand(trunk, "Root", tube, wood, points[seg], points[seg + 1], lerpf(0.09, 0.04, seg / 6.0) * k)
	# A crown of root horns swept back from the skull.
	var at := Vector3(0, mid + 0.06 * k, -0.78 * k)
	for i in 5:
		var x := (i - 2) * 0.09
		var base := at + Vector3(x, 0.2, 0.05) * k
		var tip := base + Vector3(x * 1.5, 0.3 - absf(x) * 0.6, 0.45) * k
		_strand(skull, "Crown", tube, wood, base, base.lerp(tip, 0.6), 0.045 * k)
		var point := _piece(skull, "CrownTip", horn, bone, base.lerp(tip, 0.8), Vector3(0.05, 0.22, 0.05) * k)
		point.rotation.x = 1.2


## A beast's two legs down the skeleton's own (thigh, shank and foot), with
## claws on the foot.
func _creature_legs(mat: Material, size: Vector2, claw: Material) -> void:
	var horn := CylinderMesh.new()
	horn.top_radius = 0.0
	horn.bottom_radius = 0.5
	horn.height = 1.0
	horn.radial_segments = 6
	for side: String in ["L", "R"]:
		# A heavy haunch at the hip and a thigh tapering into the shank, so
		# the legs carry the body rather than stilts.
		var hip := Node3D.new()
		var haunch := SphereMesh.new()
		haunch.radial_segments = 12
		haunch.rings = 6
		_piece(hip, "Haunch", haunch, mat, Vector3.ZERO, Vector3(size.x * 2.6, size.y * 3.0, size.x * 3.0))
		_hang_at(hip, "Haunch" + side, "UpperLeg." + side, _rest_at("UpperLeg." + side).lerp(_rest_at("MidLeg." + side), 0.2))
		_limb("UpperLeg." + side, "MidLeg." + side, Vector3.ZERO, size * 2.0, mat, 0.0, 1.0, true)
		_limb("MidLeg." + side, "LowerLeg." + side, Vector3.ZERO, size * 1.5, mat, 0.0, 1.0, true)
		_limb("LowerLeg." + side, "FootBack." + side, Vector3.ZERO, size * 0.75, mat, 0.0, 1.0, true)
		# A calf bulging at the top of the shank.
		var calf := Node3D.new()
		_piece(calf, "Calf", haunch, mat, Vector3.ZERO, Vector3(size.x * 1.9, size.y * 3.2, size.x * 2.0))
		_hang_at(calf, "Calf" + side, "MidLeg." + side, _rest_at("MidLeg." + side).lerp(_rest_at("LowerLeg." + side), 0.3))
		var ankle := _rest_at("FootBack." + side)
		var foot := Node3D.new()
		var pad := SphereMesh.new()
		pad.radial_segments = 10
		pad.rings = 5
		_piece(foot, "Pad", pad, mat, Vector3(0, size.x * 0.3, -size.x * 0.4), Vector3(size.x * 1.6, size.x * 0.7, size.x * 2.4))
		for toe: float in [-1.0, 0.0, 1.0]:
			var nail := _piece(foot, "Claw", horn, claw, Vector3(toe * size.x * 0.6, size.x * 0.2, -size.x * 1.5),
					Vector3(size.x * 0.35, size.x * 1.3, size.x * 0.35))
			nail.rotation = Vector3(-1.5, -toe * 0.3, 0)
		_hang_at(foot, "Foot" + side, "FootBack." + side, Vector3(ankle.x, 0.0, ankle.z))


## How many of a beast's hide cells carry a lit freckle, by kind.
const CREATURE_FRECKLES := {
	"feral": 0.03, "stalker": 0.08, "broodling": 0.04, "shellback": 0.03, "elder": 0.03, "drowned": 0.16, "lurker": 0.14, "keeper": 0.1, "bloater": 0.35,
	"brood_mother": 0.12, "hound": 0.1, "crawler": 0.12, "burrower": 0.0,
}


## A beast's hide (`creature.gdshader`): its colour mottled darker, a paler
## belly, lit freckles in the planet's glow and a wet sheen.
static func _creature_hide(color: Color, freckles: float, wet: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/creature.gdshader") as Shader
	mat.set_shader_parameter("hide", color)
	mat.set_shader_parameter("mottle", Color.from_hsv(fposmod(color.h - 0.04, 1.0), minf(color.s * 1.2 + 0.05, 1.0), color.v * 0.6))
	mat.set_shader_parameter("under", color.lerp(Color(0.78, 0.72, 0.62), 0.4))
	mat.set_shader_parameter("glow", CREATURE_GLOW)
	mat.set_shader_parameter("freckles", freckles)
	mat.set_shader_parameter("wet", wet)
	return mat


## A tube from one point to another, `width` across: a tendril, a stem, a vein.
static func _strand(root: Node3D, piece_name: String, tube: PrimitiveMesh, mat: Material, from: Vector3, to: Vector3,
		width: float) -> MeshInstance3D:
	var along := to - from
	var part := _piece(root, piece_name, tube, mat, (from + to) * 0.5, Vector3.ONE)
	var y := along.normalized() if along.length() > 0.0001 else Vector3.UP
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	part.basis = Basis(x * width, y * along.length(), z * width)
	return part


## Pitches the walker's cannon in its mantlet toward where it aims.
func _aim_cannon() -> void:
	if _cannon == null or actor.is_dead:
		return
	var dir := actor.get_aim_dir()
	_cannon.rotation.x = clampf(asin(clampf(dir.y, -1.0, 1.0)), -0.25, 0.35)


## A faceted block, flat shaded: a bottom face at `y0` and a top face at
## `y1`, each [left, right, front, back] (actor space, front toward -Z).
static func _block(root: Node3D, block_name: String, mat: Material, y0: float, lower: Array, y1: float,
		upper: Array) -> MeshInstance3D:
	var corners := func(y: float, r: Array) -> Array[Vector3]:
		return [Vector3(r[0], y, r[2]), Vector3(r[1], y, r[2]), Vector3(r[1], y, r[3]), Vector3(r[0], y, r[3])]
	var b: Array[Vector3] = corners.call(y0, lower)
	var t: Array[Vector3] = corners.call(y1, upper)
	var faces := [[b[0], b[1], b[2], b[3]], [t[3], t[2], t[1], t[0]]]
	for i in 4:
		var j := (i + 1) % 4
		faces.append([b[i], t[i], t[j], b[j]])
	var centre := Vector3.ZERO
	for p in b + t:
		centre += p / 8.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in faces:
		var a: Vector3 = face[0]
		var b1: Vector3 = face[1]
		var c: Vector3 = face[2]
		var d: Vector3 = face[3]
		var normal := (b1 - a).cross(c - a)
		if normal.length_squared() < 0.000001:
			normal = (c - a).cross(d - a)
		var outward := (a + b1 + c + d) * 0.25 - centre
		var order := [0, 1, 2, 0, 2, 3]
		# Godot draws clockwise faces as the front.
		if normal.dot(outward) > 0.0:
			order = [0, 2, 1, 0, 3, 2]
		normal = normal.normalized() * signf(normal.dot(outward))
		for k: int in order:
			st.set_normal(normal)
			st.add_vertex(face[k])
	var mesh := MeshArrays.commit(st)
	mesh.surface_set_material(0, mat)
	var part := MeshInstance3D.new()
	part.name = block_name
	part.mesh = mesh
	root.add_child(part)
	return part


## A limb segment along a bone, from `from` of the way to its `child` up to
## `to`, set off by `aside` (actor space, at rest), `size` across (x) and
## deep (along the leg's swing). A `round` one is a piston, pushed `ahead`.
func _limb(bone: String, child: String, aside: Vector3, size: Vector2, mat: Material, from: float, to: float,
		round := false, ahead := Vector3.ZERO) -> void:
	if _skeleton.find_bone(bone) < 0 or _skeleton.find_bone(child) < 0:
		return
	var a := _rest_at(bone)
	var b := _rest_at(child)
	var along := b - a
	var length := along.length() * (to - from)
	if length < 0.01:
		return
	var y := along.normalized()
	var x := Vector3.RIGHT
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	var root := Node3D.new()
	var mesh: PrimitiveMesh = BoxMesh.new()
	if round:
		var tube := CylinderMesh.new()
		tube.top_radius = 0.5
		tube.bottom_radius = 0.5
		tube.height = 1.0
		tube.radial_segments = 8
		mesh = tube
	var bar := _piece(root, "Limb", mesh, mat, Vector3.ZERO, Vector3.ONE)
	bar.basis = Basis(x, y, z) * Basis.from_scale(Vector3(size.x, length, size.y))
	# `ahead` is in the limb's own frame: toward -z is the leg's front.
	_hang_at(root, "Limb", bone, a + along * ((from + to) * 0.5) + aside + Basis(x, y, z) * ahead)


## An exo trooper's suit, round a person of ordinary size: a gunmetal frame
## down the outside of each arm and leg with a joint at hip, knee, shoulder
## and elbow, actuators along the front of the thighs and forearms, boot
## braces, a spine and a shoulder yoke with a roll cage up over the head,
## and a power pack on the back. Everything hangs on the bone it moves with.
func _build_exo_suit() -> void:
	if _skeleton == null:
		return
	var frame := _solid(Color(0.28, 0.29, 0.31), 0.0)
	var joint := _solid(Color(0.12, 0.12, 0.13), 0.0)
	var piston := _solid(Color(0.62, 0.63, 0.64), 0.0)
	var paint := _solid(actor.body_color.darkened(0.3), 0.0)
	for side: String in ["L", "R"]:
		var hip := _rest_at("UpperLeg." + side)
		var out := Vector3(signf(hip.x), 0.0, 0.0)
		var knee := _rest_at("LowerLeg." + side)
		var foot := _rest_at("Foot." + side)
		# Legs: heavy thigh and shin bars on the outside, a hip drum, a knee
		# drum under an actuator housing, a ram down the front of the thigh
		# and shin, and an armored boot.
		_strut("UpperLeg." + side, "LowerLeg." + side, out * 0.14, 0.1, frame, 0.05, 0.95)
		_strut("LowerLeg." + side, "Foot." + side, out * 0.13, 0.09, frame, 0.05, 0.88)
		_strut("UpperLeg." + side, "LowerLeg." + side, Vector3(0, 0, -0.12), 0.05, piston, 0.2, 0.85, true)
		_strut("LowerLeg." + side, "Foot." + side, Vector3(0, 0, -0.1), 0.045, piston, 0.12, 0.7, true)
		_disc("UpperLeg." + side, hip + out * 0.16, 0.1, joint)
		_disc("LowerLeg." + side, knee + out * 0.15, 0.09, joint)
		var housing := Node3D.new()
		_piece(housing, "KneeHousing", BoxMesh.new(), frame, Vector3.ZERO, Vector3(0.16, 0.16, 0.12))
		_piece(housing, "KneeCap", BoxMesh.new(), paint, Vector3(0, 0.02, -0.065), Vector3(0.12, 0.1, 0.02))
		_hang_at(housing, "Knee" + side, "LowerLeg." + side, knee + Vector3(0, 0.02, -0.1))
		var boot := Node3D.new()
		_piece(boot, "Boot", BoxMesh.new(), frame, Vector3.ZERO, Vector3(0.19, 0.15, 0.34))
		_piece(boot, "Toe", BoxMesh.new(), joint, Vector3(0, -0.03, -0.18), Vector3(0.17, 0.09, 0.06))
		_piece(boot, "Brace", BoxMesh.new(), frame, Vector3(out.x * 0.11, 0.1, 0.02), Vector3(0.05, 0.22, 0.18))
		_hang_at(boot, "Boot" + side, "Foot." + side, foot + Vector3(0, 0.06, -0.04))
		# Arms: heavy bars on the upper arm and forearm, shoulder and elbow
		# drums, an elbow housing, a ram along the forearm, and a guard over
		# the shoulder in the army's colour.
		var shoulder := _rest_at("UpperArm." + side)
		var elbow := _rest_at("LowerArm." + side)
		var arm_out := Vector3(signf(shoulder.x), 0.0, 0.0)
		_strut("UpperArm." + side, "LowerArm." + side, arm_out * 0.11, 0.08, frame, 0.05, 0.95)
		_strut("LowerArm." + side, "Wrist." + side, arm_out * 0.1, 0.075, frame, 0.05, 0.92)
		_strut("LowerArm." + side, "Wrist." + side, Vector3(0, 0.0, -0.08), 0.04, piston, 0.15, 0.85, true)
		_disc("LowerArm." + side, elbow + arm_out * 0.12, 0.075, joint)
		_disc("UpperArm." + side, shoulder + arm_out * 0.13, 0.1, joint)
		var elbow_box := Node3D.new()
		_piece(elbow_box, "ElbowHousing", BoxMesh.new(), frame, Vector3.ZERO, Vector3(0.12, 0.12, 0.14))
		_hang_at(elbow_box, "Elbow" + side, "LowerArm." + side, elbow + Vector3(0, 0, 0.07))
		var guard := Node3D.new()
		_piece(guard, "Guard", BoxMesh.new(), paint, Vector3.ZERO, Vector3(0.22, 0.08, 0.26))
		_piece(guard, "Lip", BoxMesh.new(), frame, Vector3(arm_out.x * 0.1, -0.07, 0), Vector3(0.04, 0.14, 0.26))
		_hang_at(guard, "Guard" + side, "UpperArm." + side, shoulder + arm_out * 0.1 + Vector3(0, 0.12, 0))
	# The back: a spine from the hips to a yoke over the shoulders, a roll
	# cage standing over the head, and the power pack between.
	var hips := _rest_at("Hips")
	var chest := _rest_at("Chest")
	var head := _rest_at("Head")
	var back := Vector3(0, 0, 0.17)
	var spine := Node3D.new()
	_piece(spine, "Spine", BoxMesh.new(), frame, Vector3.ZERO, Vector3(0.11, chest.y - hips.y + 0.1, 0.08))
	_hang_at(spine, "Spine", "Abdomen", Vector3(0, (hips.y + chest.y) * 0.5, hips.z + back.z))
	var yoke := Node3D.new()
	var top := head.y + 0.32 - (chest.y + 0.12)
	_piece(yoke, "Yoke", BoxMesh.new(), frame, Vector3.ZERO, Vector3(0.62, 0.1, 0.12))
	for x: float in [-0.19, 0.19]:
		_piece(yoke, "CagePost", BoxMesh.new(), frame, Vector3(x, top * 0.5, 0.0), Vector3(0.07, top, 0.07))
	_piece(yoke, "CageBar", BoxMesh.new(), paint, Vector3(0, top, -0.06), Vector3(0.45, 0.07, 0.2))
	_piece(yoke, "Belt", BoxMesh.new(), frame, Vector3(0, -(chest.y - hips.y) - 0.06, -0.02), Vector3(0.48, 0.1, 0.3))
	_hang_at(yoke, "Yoke", "Chest", Vector3(0, chest.y + 0.12, chest.z + back.z))
	var pack := build_cooler(Color(0.3, 0.31, 0.33), actor.body_color)
	pack.scale = Vector3(1.5, 1.25, 1.5)
	_hang_at(pack, "PowerPack", "Chest", Vector3(0, chest.y - 0.1, chest.z + back.z + 0.14))


## Whether an exo trooper is still without the suit.
var _suit_due := false


## The suit goes on: with the body, or in play and under the lane a step after
## it (`_ready_to_wear`), since it is half the work of the whole trooper.
func _put_suit_on() -> void:
	if not _ready_to_wear("suit", "", func() -> Array: return []):
		return
	_suit_due = false
	var from := _skeleton.get_child_count()
	_build_exo_suit()
	_fold_hung_shadows(from)
	_mark_storm()


## The station automata's own body (Caleb's call: sleeker, more advanced
## machines, with the weapon built into the arm), round the scene's walking
## skeleton, whose own mesh is hidden: pale ceramic shells over a graphite
## frame, a tapered carapace with a lit core in the chest, a segmented
## waist, a narrow helm with a lit visor and a crest, shoulder shells with
## a lit edge, armored thighs, knee guards and shin plates, and lit seams in
## the body's colour. The right forearm is the weapon (`_update_arm_weapon`);
## the left ends in a three-clawed hand. A colossus (`heavy`) is broader,
## with layered shoulders, a reactor on its back and a missile pod over the
## left shoulder. A core colossus (`core`, the deepest guard) is a heavy
## one in dark plate instead of pale: its core bared in the chest, a large
## lit sphere in a cage of ribs, a crown of lit vents fanned up behind its
## head, a third layer on each shoulder, swept horns on its helm and
## pectoral slabs, so it reads as a different machine from any distance.
## Everything hangs on the bone it moves with.
func _build_android(heavy: bool, core := false) -> void:
	if _skeleton == null:
		return
	var k := float(_def.get("height", 2.2)) / 2.2
	var bulk := 1.25 if heavy else 1.0
	var shell := _solid(Color(0.8, 0.82, 0.85) if not core else Color(0.2, 0.23, 0.28), 0.0)
	shell.metallic = 0.2
	shell.roughness = 0.32
	var frame := _solid(Color(0.1, 0.105, 0.12), 0.0)
	frame.metallic = 0.6
	frame.roughness = 0.45
	var joint := _solid(Color(0.32, 0.33, 0.36), 0.0)
	joint.metallic = 0.75
	var paint := _solid(actor.body_color.darkened(0.35), 0.0)
	var lit := _solid(actor.body_color.lightened(0.35), 3.0)
	_android_parts = {"shell": shell, "frame": frame, "joint": joint, "lit": lit, "k": k, "bulk": bulk, "heavy": heavy}
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.5
	tube.height = 1.0
	tube.radial_segments = 10
	var hips := _rest_at("Body")
	var chest := _rest_at("Chest")
	var neck := _rest_at("Neck")
	var head := _rest_at("Head")
	var w := k * bulk
	# The pelvis: a graphite block with ceramic plates over the hips and a
	# lit seam across the front.
	var pelvis := Node3D.new()
	_block(pelvis, "Pelvis", frame, hips.y - 0.13 * k, [-0.17 * w, 0.17 * w, -0.12 * w, 0.12 * w],
			hips.y + 0.07 * k, [-0.19 * w, 0.19 * w, -0.13 * w, 0.13 * w])
	_block(pelvis, "Fauld", shell, hips.y - 0.08 * k, [-0.1 * w, 0.1 * w, -0.16 * w, -0.12 * w],
			hips.y + 0.06 * k, [-0.13 * w, 0.13 * w, -0.15 * w, -0.12 * w])
	for side: float in [-1.0, 1.0]:
		var plate := _piece(pelvis, "HipPlate", BoxMesh.new(), shell, Vector3(side * 0.2 * w, hips.y - 0.04 * k, 0),
				Vector3(0.05, 0.2, 0.22) * w)
		plate.rotation.z = side * 0.18
	_piece(pelvis, "Seam", BoxMesh.new(), lit, Vector3(0, hips.y + 0.04 * k, -0.135 * w), Vector3(0.22, 0.015, 0.01) * w)
	_hang_at(pelvis, "AndroidPelvis", "Body", Vector3.ZERO)
	# The waist: graphite rings stacked up to the chest, a spine behind.
	var waist := Node3D.new()
	var waist_lo := hips.y + 0.07 * k
	var waist_hi := chest.y - 0.12 * k
	for i in 3:
		var y := lerpf(waist_lo, waist_hi, (i + 0.5) / 3.0)
		_piece(waist, "Ring", tube, frame if i != 1 else joint, Vector3(0, y, 0),
				Vector3(0.27 - i * 0.015, (waist_hi - waist_lo) / 3.4, 0.2) * w)
	_piece(waist, "Spine", BoxMesh.new(), joint, Vector3(0, (waist_lo + waist_hi) * 0.5, 0.11 * w),
			Vector3(0.06 * w, waist_hi - waist_lo, 0.05 * w))
	_hang_at(waist, "AndroidWaist", "Torso", Vector3.ZERO)
	# The carapace: a ceramic shell tapering from broad shoulders to the
	# waist, a graphite inset down its front with the lit core in it, lit
	# seams down its sides, a collar, and a pack on its back.
	var torso := Node3D.new()
	var lo := chest.y - 0.16 * k
	var hi := neck.y + 0.02 * k
	# Broad enough at the top to meet the shoulder joints.
	var span := maxf(0.27 * w, absf(_rest_at("UpperArm.L").x) - 0.05 * w)
	_block(torso, "Carapace", shell, lo, [-0.18 * w, 0.18 * w, -0.15 * w, 0.13 * w],
			hi, [-span, span, -0.16 * w, 0.15 * w])
	_block(torso, "Inset", frame, lo + 0.04 * k, [-0.08 * w, 0.08 * w, -0.153 * w, -0.1 * w],
			hi - 0.06 * k, [-0.12 * w, 0.12 * w, -0.163 * w, -0.1 * w])
	var core_y := lerpf(lo, hi, 0.6)
	if core:
		_build_bared_core(torso, Vector3(0, core_y, -0.16 * w), w, joint, lit)
	else:
		var heart := _piece(torso, "Core", tube, lit, Vector3(0, core_y, -0.17 * w), Vector3(0.09, 0.02, 0.09) * w)
		heart.rotation.x = PI * 0.5
		var rim := _piece(torso, "CoreRim", tube, joint, Vector3(0, core_y, -0.163 * w), Vector3(0.13, 0.02, 0.13) * w)
		rim.rotation.x = PI * 0.5
	for side: float in [-1.0, 1.0]:
		var seam := _piece(torso, "Seam", BoxMesh.new(), lit, Vector3(side * 0.2 * w, lerpf(lo, hi, 0.5), -0.135 * w),
				Vector3(0.012 * w, (hi - lo) * 0.8, 0.012 * w))
		seam.rotation.z = -side * 0.22
		_piece(torso, "ChestPlate", BoxMesh.new(), paint, Vector3(side * 0.17 * w, hi - 0.06 * k, -0.15 * w),
				Vector3(0.1, 0.05, 0.02) * w)
	_piece(torso, "Collar", tube, frame, Vector3(0, hi + 0.015 * k, 0), Vector3(0.24, 0.05, 0.2) * w)
	_block(torso, "BackPack", frame, lo + 0.05 * k, [-0.13 * w, 0.13 * w, 0.12 * w, 0.2 * w],
			hi - 0.03 * k, [-0.15 * w, 0.15 * w, 0.13 * w, 0.22 * w])
	for side: float in [-1.0, 1.0]:
		_piece(torso, "Vent", BoxMesh.new(), lit, Vector3(side * 0.07 * w, lerpf(lo, hi, 0.45), 0.215 * w),
				Vector3(0.04, (hi - lo) * 0.45, 0.01) * w)
	if core:
		# Pectoral slabs angled over the upper chest, either side of the core.
		for side: float in [-1.0, 1.0]:
			var slab := _piece(torso, "Pectoral", BoxMesh.new(), shell, Vector3(side * 0.13 * w, hi - 0.1 * k, -0.175 * w),
					Vector3(0.14, 0.1, 0.03) * w)
			slab.rotation = Vector3(-0.25, side * 0.3, side * 0.15)
			_piece(torso, "PectoralEdge", BoxMesh.new(), lit, Vector3(side * 0.13 * w, hi - 0.155 * k, -0.19 * w),
					Vector3(0.12, 0.01, 0.012) * w).rotation = Vector3(-0.25, side * 0.3, side * 0.15)
		_build_vent_crown(torso, hi, w, k, frame, joint, lit)
	if heavy:
		# A reactor drum on the back, lit through its grille, and a pod of
		# missiles over the left shoulder (a core colossus's crown stands
		# there instead).
		var drum := _piece(torso, "Reactor", tube, joint, Vector3(0, lerpf(lo, hi, 0.55), 0.3 * w), Vector3(0.26, 0.3, 0.26) * w)
		drum.rotation.x = PI * 0.5
		_piece(torso, "ReactorGlow", tube, lit, Vector3(0, lerpf(lo, hi, 0.55), 0.45 * w), Vector3(0.18, 0.01, 0.18) * w).rotation.x = PI * 0.5
	if heavy and not core:
		var pod_side := signf(_rest_at("UpperArm.L").x)
		var pod_at := Vector3(pod_side * 0.2 * w, hi + 0.12 * k, 0.06 * w)
		_piece(torso, "Pod", BoxMesh.new(), shell, pod_at, Vector3(0.2, 0.15, 0.24) * w)
		_piece(torso, "PodFace", BoxMesh.new(), frame, pod_at + Vector3(0, 0, -0.121 * w), Vector3(0.17, 0.12, 0.01) * w)
		for i in 4:
			_piece(torso, "PodTube", tube, lit, pod_at + Vector3((i % 2 - 0.5) * 0.07 * w, (floorf(i / 2.0) - 0.5) * 0.055 * w, -0.125 * w),
					Vector3(0.035, 0.008, 0.035) * w).rotation.x = PI * 0.5
	_hang_at(torso, "AndroidTorso", "Chest", Vector3.ZERO)
	# The helm: narrow and long, tapered to the brow, a lit visor across the
	# front, a dark faceplate under it, a crest and lit sensors either side.
	var helm := Node3D.new()
	var h0 := head.y - 0.04 * k
	var h1 := head.y + 0.24 * k
	_piece(helm, "Neck", tube, joint, Vector3(0, (hi + h0) * 0.5, 0.01 * k), Vector3(0.1, maxf(h0 - hi, 0.04 * k) + 0.04 * k, 0.1) * k)
	_block(helm, "Helm", shell, h0, [-0.125 * k, 0.125 * k, -0.15 * k, 0.15 * k], h1, [-0.09 * k, 0.09 * k, -0.1 * k, 0.14 * k])
	_block(helm, "Face", frame, h0 + 0.005 * k, [-0.1 * k, 0.1 * k, -0.165 * k, -0.07 * k],
			h0 + 0.12 * k, [-0.095 * k, 0.095 * k, -0.15 * k, -0.07 * k])
	_piece(helm, "Visor", BoxMesh.new(), lit, Vector3(0, h0 + 0.16 * k, -0.135 * k), Vector3(0.19, 0.035, 0.03) * k)
	if core:
		# Two horns swept back from the brow in place of the crest.
		for side: float in [-1.0, 1.0]:
			_strand(helm, "Horn", tube, joint, Vector3(side * 0.08 * k, h1 - 0.02 * k, -0.04 * k),
					Vector3(side * 0.17 * k, h1 + 0.14 * k, 0.16 * k), 0.035 * k)
			_piece(helm, "HornTip", tube, lit, Vector3(side * 0.17 * k, h1 + 0.14 * k, 0.16 * k), Vector3(0.03, 0.03, 0.03) * k)
	else:
		_piece(helm, "Crest", BoxMesh.new(), paint, Vector3(0, h1 + 0.02 * k, 0.03 * k), Vector3(0.03, 0.06, 0.24) * k)
	for side: float in [-1.0, 1.0]:
		var ear := _piece(helm, "Ear", tube, joint, Vector3(side * 0.12 * k, h0 + 0.12 * k, 0.02 * k), Vector3(0.08, 0.035, 0.08) * k)
		ear.rotation.z = PI * 0.5
		var eye := _piece(helm, "Sensor", tube, lit, Vector3(side * 0.14 * k, h0 + 0.12 * k, 0.02 * k), Vector3(0.04, 0.01, 0.04) * k)
		eye.rotation.z = PI * 0.5
	_hang_at(helm, "AndroidHelm", "Head", Vector3.ZERO)
	# Arms and legs.
	for side: String in ["L", "R"]:
		var shoulder := _rest_at("UpperArm." + side)
		var elbow := _rest_at("LowerArm." + side)
		var out := Vector3(signf(shoulder.x), 0.0, 0.0)
		_disc("UpperArm." + side, shoulder, 0.1 * w, joint)
		var guard := Node3D.new()
		var size := Vector3(0.22, 0.1, 0.26) * w * (1.25 if heavy else 1.0)
		var cap := _piece(guard, "Shoulder", BoxMesh.new(), shell, Vector3.ZERO, size)
		cap.rotation.z = out.x * -0.3
		var edge := _piece(guard, "ShoulderEdge", BoxMesh.new(), lit, Vector3(out.x * size.x * 0.45, -size.y * 0.55, 0),
				Vector3(0.012 * w, 0.012 * w, size.z * 0.9))
		edge.rotation.z = out.x * -0.3
		_piece(guard, "ShoulderStripe", BoxMesh.new(), paint, Vector3(0, size.y * 0.52, 0), Vector3(size.x * 0.6, 0.01 * w, size.z * 0.3))
		if heavy:
			var under := _piece(guard, "ShoulderLower", BoxMesh.new(), shell, Vector3(out.x * 0.05 * w, -0.1 * w, 0),
					Vector3(0.2, 0.08, 0.24) * w)
			under.rotation.z = out.x * -0.55
		if core:
			var third := _piece(guard, "ShoulderLowest", BoxMesh.new(), shell, Vector3(out.x * 0.09 * w, -0.18 * w, 0),
					Vector3(0.17, 0.07, 0.22) * w)
			third.rotation.z = out.x * -0.8
			var spike := _piece(guard, "ShoulderSpike", BoxMesh.new(), joint, Vector3(0, size.y * 0.6, 0.03 * w),
					Vector3(0.04, 0.12, 0.14) * w)
			spike.rotation.x = -0.3
		_hang_at(guard, "AndroidShoulder" + side, "UpperArm." + side, shoulder + out * 0.04 * w + Vector3(0, 0.08 * w, 0))
		_limb("UpperArm." + side, "LowerArm." + side, Vector3.ZERO, Vector2(0.08, 0.08) * w, frame, 0.0, 1.0, true)
		_limb("UpperArm." + side, "LowerArm." + side, Vector3.ZERO, Vector2(0.15, 0.15) * w, shell, 0.15, 0.8)
		_disc("LowerArm." + side, elbow, 0.075 * w, joint)
		var hand_bone := "PalmI." + side
		_limb("LowerArm." + side, hand_bone, Vector3.ZERO, Vector2(0.075, 0.075) * w, frame, 0.0, 1.0, true)
		if side == "L":
			_limb("LowerArm." + side, hand_bone, Vector3.ZERO, Vector2(0.16, 0.16) * w, shell, 0.12, 0.88)
			# Three claws and a thumb at the wrist.
			var wrist := _rest_at(hand_bone)
			var along := (wrist - elbow).normalized()
			var hand := Node3D.new()
			_piece(hand, "Palm", BoxMesh.new(), frame, wrist + along * 0.03 * w, Vector3(0.09, 0.09, 0.09) * w)
			for c in 3:
				var tip := wrist + along * 0.12 * w + Vector3(0, 0, (c - 1) * 0.03 * w)
				_strand(hand, "Claw", tube, joint, wrist + along * 0.06 * w + Vector3(0, 0, (c - 1) * 0.03 * w), tip, 0.022 * w)
			_hang_at(hand, "AndroidHand" + side, hand_bone, Vector3.ZERO)
		var hip := _rest_at("UpperLeg." + side)
		var knee := _rest_at("LowerLeg." + side)
		var foot := _rest_at("Foot." + side)
		var leg_out := Vector3(signf(hip.x), 0.0, 0.0)
		_disc("UpperLeg." + side, hip + leg_out * 0.06 * w, 0.1 * w, joint)
		_limb("UpperLeg." + side, "LowerLeg." + side, Vector3.ZERO, Vector2(0.13, 0.13) * w, frame, 0.0, 1.0, true)
		_limb("UpperLeg." + side, "LowerLeg." + side, Vector3.ZERO, Vector2(0.19, 0.17) * w, shell, 0.08, 0.82)
		_limb("UpperLeg." + side, "LowerLeg." + side, leg_out * 0.097 * w, Vector2(0.012, 0.012) * w, lit, 0.2, 0.72)
		var knee_guard := Node3D.new()
		_piece(knee_guard, "KneeGuard", BoxMesh.new(), shell, Vector3.ZERO, Vector3(0.14, 0.14, 0.06) * w)
		_piece(knee_guard, "KneeLight", BoxMesh.new(), lit, Vector3(0, 0.02 * w, -0.032 * w), Vector3(0.05, 0.015, 0.01) * w)
		_hang_at(knee_guard, "AndroidKnee" + side, "LowerLeg." + side, knee + Vector3(0, 0, -0.08 * w))
		_limb("LowerLeg." + side, "Foot." + side, Vector3.ZERO, Vector2(0.11, 0.11) * w, frame, 0.0, 0.92, true)
		_limb("LowerLeg." + side, "Foot." + side, Vector3.ZERO, Vector2(0.16, 0.14) * w, shell, 0.1, 0.72, false,
				Vector3(0, 0, -0.015 * w))
		var boot := Node3D.new()
		_block(boot, "Boot", frame, foot.y, [-0.075 * w, 0.075 * w, -0.2 * w, 0.08 * w],
				foot.y + 0.09 * k, [-0.065 * w, 0.065 * w, -0.08 * w, 0.07 * w])
		_piece(boot, "Toe", BoxMesh.new(), shell, Vector3(0, foot.y + 0.035 * k, -0.16 * w), Vector3(0.13, 0.06, 0.1) * w)
		var heel_side := Vector3(foot.x, 0.0, foot.z)
		for piece in boot.get_children():
			(piece as Node3D).position += heel_side
		_hang_at(boot, "AndroidBoot" + side, "Foot." + side, Vector3.ZERO)


## A core colossus's bared core at `at` on its chest: a lit sphere set
## into the carapace, a dark socket round it and ribs caging it.
func _build_bared_core(torso: Node3D, at: Vector3, w: float, joint: Material, lit: Material) -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 16
	ball.rings = 8
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.5
	ring.rings = 16
	ring.ring_segments = 6
	_piece(torso, "CoreSocket", ring, joint, at + Vector3(0, 0, 0.005 * w), Vector3(0.3, 0.3, 0.3) * w).rotation.x = PI * 0.5
	_piece(torso, "Core", ball, lit, at, Vector3(0.2, 0.2, 0.16) * w)
	var bar := CylinderMesh.new()
	bar.top_radius = 0.5
	bar.bottom_radius = 0.5
	bar.height = 1.0
	bar.radial_segments = 6
	for i in 6:
		var a := TAU * i / 6.0 + PI / 6.0
		var rim := at + Vector3(cos(a), sin(a), 0) * 0.14 * w
		var over := at + Vector3(cos(a) * 0.05, sin(a) * 0.05, -0.12) * w
		_strand(torso, "CoreRib", bar, joint, rim, over, 0.022 * w)


## A core colossus's crown: lit vents fanned up behind its head from the
## top of the carapace, the middle one tallest, on a graphite collar.
func _build_vent_crown(torso: Node3D, hi: float, w: float, k: float, frame: Material, joint: Material,
		lit: Material) -> void:
	_block(torso, "CrownBase", frame, hi - 0.02 * k, [-0.2 * w, 0.2 * w, 0.06 * w, 0.2 * w],
			hi + 0.06 * k, [-0.17 * w, 0.17 * w, 0.08 * w, 0.18 * w])
	for i in 5:
		var spread := (i - 2) / 2.0
		var tall := (0.5 - absf(spread) * 0.12) * k
		# Each vent's pieces are laid in its own tilted frame but hung
		# straight on the carapace, so they merge with it (`Look.merge_pieces`).
		var vent := Transform3D(Basis.from_euler(Vector3(0.22, 0.0, -spread * 0.5)),
				Vector3(spread * 0.17 * w, hi + 0.04 * k, 0.14 * w))
		for piece: Array in [["Vent", joint, Vector3(0, tall * 0.5, 0), Vector3(0.05 * w, tall, 0.07 * w)],
				["VentGlow", lit, Vector3(0, tall * 0.55, -0.036 * w), Vector3(0.022 * w, tall * 0.75, 0.006 * w)],
				["VentTip", lit, Vector3(0, tall + 0.01 * k, 0), Vector3(0.055 * w, 0.02 * k, 0.075 * w)]]:
			var part := _piece(torso, piece[0], BoxMesh.new(), piece[1], Vector3.ZERO, Vector3.ONE)
			part.transform = vent * Transform3D(Basis.from_scale(piece[3]), piece[2])


## The parts the android was built of, for its arm weapon.
var _android_parts := {}
## The weapon its arm is built as, and the node that holds it.
var _arm_weapon_of: Weapon
var _arm_weapon_node: Node3D
## The end of the barrel of an arm gun (`_on_fired` flashes there).
var _arm_muzzle: Node3D
## How far the gun arm is raised along the aim (0 to 1), and how fast.
var _arm_raise := 0.0
var arm_raise_rate := 5.0


## Builds the android's right forearm as the weapon in its hand: a gun is
## an armored housing over the forearm with a barrel out past the wrist,
## lit coils round it and a lit muzzle (a colossus's lance is longer, with
## more coils and prongs at its end); a blade is a guard over the wrist and
## a long blade out of it, lit along the edge. Rebuilt when the weapon
## changes. View only: what the weapon does is its own stats.
func _update_arm_weapon() -> void:
	var weapon := actor.get_active_weapon()
	if weapon == null and not actor.weapons.is_empty():
		weapon = actor.weapons[0]
	if weapon == _arm_weapon_of and (weapon == null or is_instance_valid(_arm_weapon_node)):
		return
	_arm_weapon_of = weapon
	if is_instance_valid(_arm_weapon_node):
		_arm_weapon_node.queue_free()
	_arm_weapon_node = null
	_arm_muzzle = null
	if weapon == null or _android_parts.is_empty():
		return
	var k: float = _android_parts["k"]
	var w: float = k * float(_android_parts["bulk"])
	var heavy: bool = _android_parts["heavy"]
	var shell: Material = _android_parts["shell"]
	var frame: Material = _android_parts["frame"]
	var joint: Material = _android_parts["joint"]
	var lit: Material = _android_parts["lit"]
	var elbow := _rest_at("LowerArm.R")
	var wrist := _rest_at("PalmI.R")
	var y := (wrist - elbow).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.UP).normalized()
	var z := x.cross(y).normalized()
	# The weapon's own frame: +y out along the forearm, origin at the wrist.
	var at := Transform3D(Basis(x, y, z), wrist)
	var root := Node3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.5
	tube.height = 1.0
	tube.radial_segments = 10
	var put := func(piece_name: String, mesh: PrimitiveMesh, mat: Material, local: Vector3, size: Vector3) -> void:
		var part := _piece(root, piece_name, mesh, mat, Vector3.ZERO, Vector3.ONE)
		part.transform = at * Transform3D(Basis.from_scale(size), local)
	var forearm := (wrist - elbow).length()
	if weapon is Gun:
		var reach := (0.75 if heavy else 0.36) * w
		put.call("Housing", BoxMesh.new(), shell, Vector3(0, -forearm * 0.4, 0), Vector3(0.17 * w, forearm * 0.9, 0.17 * w))
		put.call("Breech", BoxMesh.new(), frame, Vector3(0, 0.03 * w, 0), Vector3(0.14 * w, 0.12 * w, 0.14 * w))
		put.call("Rail", BoxMesh.new(), frame, Vector3(0, -forearm * 0.35, -0.095 * w), Vector3(0.05 * w, forearm * 0.7, 0.03 * w))
		put.call("Seam", BoxMesh.new(), lit, Vector3(0.087 * w, -forearm * 0.4, 0), Vector3(0.01 * w, forearm * 0.7, 0.01 * w))
		put.call("Barrel", tube, joint, Vector3(0, 0.09 * w + reach * 0.5, 0), Vector3(0.06 * w, reach, 0.06 * w))
		var coils := 4 if heavy else 2
		for i in coils:
			put.call("Coil", tube, lit, Vector3(0, 0.12 * w + reach * (i + 0.5) / float(coils + 1), 0), Vector3(0.09 * w, 0.02 * w, 0.09 * w))
		put.call("Muzzle", tube, frame, Vector3(0, 0.09 * w + reach, 0), Vector3(0.1 * w, 0.05 * w, 0.1 * w))
		put.call("Bore", tube, lit, Vector3(0, 0.09 * w + reach + 0.026 * w, 0), Vector3(0.05 * w, 0.005 * w, 0.05 * w))
		if heavy:
			for side: float in [-1.0, 1.0]:
				put.call("Prong", BoxMesh.new(), shell, Vector3(side * 0.07 * w, 0.09 * w + reach * 0.85, 0),
						Vector3(0.025 * w, reach * 0.35, 0.05 * w))
		_arm_muzzle = Node3D.new()
		_arm_muzzle.name = "ArmMuzzle"
		_arm_muzzle.transform = at * Transform3D(Basis.IDENTITY, Vector3(0, 0.12 * w + reach, 0))
		root.add_child(_arm_muzzle)
		# Tracers, beams and the flash leave the arm (`Gun.muzzle_point`).
		if weapon.visual:
			weapon.visual.set_meta("drawn_muzzle", _arm_muzzle)
	else:
		var blade := (1.2 if heavy else 0.8) * w
		put.call("Guard", BoxMesh.new(), shell, Vector3(0, -forearm * 0.3, 0), Vector3(0.16 * w, forearm * 0.75, 0.16 * w))
		put.call("Hilt", BoxMesh.new(), frame, Vector3(0, 0.04 * w, 0), Vector3(0.12 * w, 0.1 * w, 0.18 * w))
		put.call("Blade", BoxMesh.new(), joint, Vector3(0, 0.08 * w + blade * 0.5, 0.02 * w), Vector3(0.03 * w, blade, 0.13 * w))
		put.call("Edge", BoxMesh.new(), lit, Vector3(0, 0.08 * w + blade * 0.5, -0.05 * w), Vector3(0.034 * w, blade * 0.95, 0.015 * w))
	_arm_weapon_node = _hang_at(root, "ArmWeapon", "LowerArm.R", Vector3.ZERO)
	if _detail_every > 1:
		_gear_shadows(false)


## Raises an android's gun arm along the aim while it fights: the elbow
## straightened and the arm swung from the shoulder so the barrel in the
## forearm points where it shoots. Blended in and out (`_arm_raise`). A
## hook in the skeleton's modifier order, after the clip; view only.
func _aim_arm() -> void:
	if _arm_raise <= 0.0 or _skeleton == null or actor == null:
		return
	var upper := _skeleton.find_bone("UpperArm.R")
	var lower := _skeleton.find_bone("LowerArm.R")
	var hand := _skeleton.find_bone("PalmI.R")
	if upper < 0 or lower < 0 or hand < 0:
		return
	var wgt := smoothstep(0.0, 1.0, _arm_raise)
	var dir := actor.cmd.aim_dir if actor.cmd.aim_dir.length() > 0.5 \
			else Basis.from_euler(Vector3(actor.cmd.pitch, actor.cmd.yaw, 0.0)) * Vector3.FORWARD
	var want := (_skeleton.global_transform.affine_inverse().basis * dir).normalized()
	# Each bone in turn swung so the next joint lies along the aim, from
	# the bones' own offsets (the poses below are not refreshed mid-hook).
	var upper_pose := _skeleton.get_bone_global_pose(upper)
	upper_pose.basis = _swung(upper_pose.basis, upper_pose.basis * _skeleton.get_bone_pose_position(lower), want, wgt)
	_skeleton.set_bone_global_pose(upper, upper_pose)
	var local := Transform3D(Basis(_skeleton.get_bone_pose_rotation(lower)).scaled(_skeleton.get_bone_pose_scale(lower)),
			_skeleton.get_bone_pose_position(lower))
	var lower_pose := upper_pose * local
	lower_pose.basis = _swung(lower_pose.basis, lower_pose.basis * _skeleton.get_bone_pose_position(hand), want, wgt)
	_skeleton.set_bone_global_pose(lower, lower_pose)


## `basis` turned by `weight` of the arc that takes `along` onto `want`.
static func _swung(basis: Basis, along: Vector3, want: Vector3, weight: float) -> Basis:
	if along.length() < 0.0001:
		return basis
	var turn := Quaternion(along.normalized(), want)
	return Basis(Quaternion.IDENTITY.slerp(turn, weight)) * basis


## A boss's regalia (a skin's "regalia"), over its own plate, so a boss
## reads as the one person on the field who leads: a cloak from the
## shoulders and what it carries on its back or brow. "warlord" (Ashfront):
## a long black cloak hemmed in gold and a banner on a pole over its
## shoulders in its army's colour. "baron" (the Dune Sea): a sand-torn cloak
## in strips and a salvaged engine block on its back, two exhaust stacks
## glowing over its shoulders. "crown" (the Basalt Rift): a crown of basalt
## spikes lit with lava, and a black cloak with a burning hem. The cloak is
## in two panels, the upper on the chest and the lower on the hips, so it
## follows the body as it moves. View only.
func _build_regalia(kind: String) -> void:
	if _skeleton == null or _skeleton.find_bone("Chest") < 0:
		return
	var s := float(_def.get("height", 1.8)) / 1.8
	var chest := _rest_at("Chest")
	var hips := _rest_at("Hips")
	var head := _rest_at("Head")
	var knee := _rest_at("LowerLeg.L")
	var cloth_color := Color(0.09, 0.085, 0.08)
	var trim_color := Color(0.75, 0.58, 0.25)
	var trim_glow := 0.0
	match kind:
		"baron":
			cloth_color = Color(0.46, 0.38, 0.27)
			trim_color = Color(0.3, 0.24, 0.17)
		"crown":
			cloth_color = Color(0.07, 0.06, 0.06)
			trim_color = Color(1.0, 0.42, 0.1)
			trim_glow = 2.2
	var cloth := _solid(cloth_color, 0.0)
	cloth.metallic = 0.0
	cloth.roughness = 0.95
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim := _solid(trim_color, trim_glow)
	if trim_glow <= 0.0:
		trim.metallic = 0.7
		trim.roughness = 0.35
	var back := 0.17 * s
	var top := chest.y + 0.16 * s
	var mid := hips.y + 0.02 * s
	var hem := knee.y - (0.05 if kind == "baron" else 0.12) * s
	# The upper cloak, from the shoulders to the waist, flaring a little.
	var upper := Node3D.new()
	var panel := _piece(upper, "Cloak", BoxMesh.new(), cloth, Vector3(0, (top + mid) * 0.5, chest.z + back),
			Vector3(0.5 * s, top - mid, 0.02 * s))
	panel.rotation.x = 0.08
	for side: float in [-1.0, 1.0]:
		_piece(upper, "Clasp", BoxMesh.new(), trim, Vector3(side * 0.17 * s, top - 0.02 * s, chest.z - 0.05 * s),
				Vector3(0.07, 0.07, 0.03) * s)
		var drape := _piece(upper, "Drape", BoxMesh.new(), cloth, Vector3(side * 0.2 * s, top - 0.03 * s, chest.z + 0.04 * s),
				Vector3(0.16 * s, 0.05 * s, 0.26 * s))
		drape.rotation.z = side * -0.35
	_hang_at(upper, "CloakUpper", "Chest", Vector3.ZERO)
	# The lower cloak, from the waist to below the knee, wider at its hem.
	var lower := Node3D.new()
	if kind == "baron":
		# Torn into strips of different lengths.
		for i in 6:
			var x := (i - 2.5) * 0.095 * s
			var drop := (mid - hem) * (0.75 + 0.25 * sin(i * 2.7))
			var strip := _piece(lower, "CloakStrip", BoxMesh.new(), cloth, Vector3(x, mid - drop * 0.5, chest.z + back + 0.03 * s),
					Vector3(0.09 * s, drop, 0.02 * s))
			strip.rotation = Vector3(0.12, 0.0, x * 0.25)
	else:
		var skirt := _piece(lower, "Cloak", BoxMesh.new(), cloth, Vector3(0, (mid + hem) * 0.5, chest.z + back + 0.04 * s),
				Vector3(0.6 * s, mid - hem, 0.02 * s))
		skirt.rotation.x = 0.14
		var band := _piece(lower, "Hem", BoxMesh.new(), trim, Vector3(0, hem + 0.025 * s, chest.z + back + 0.04 * s + (mid - hem) * 0.5 * sin(0.14)),
				Vector3(0.61 * s, 0.045 * s, 0.025 * s))
		band.rotation.x = 0.14
	_hang_at(lower, "CloakLower", "Hips", Vector3.ZERO)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.5
	tube.bottom_radius = 0.5
	tube.height = 1.0
	tube.radial_segments = 8
	var horn := CylinderMesh.new()
	horn.top_radius = 0.0
	horn.bottom_radius = 0.5
	horn.height = 1.0
	horn.radial_segments = 6
	match kind:
		"warlord":
			# A banner pole over the right shoulder, a crossbar and the
			# army's colour hanging from it, a gold finial on top.
			var flag := Node3D.new()
			var pole_x := 0.14 * s
			var pole_z := chest.z + back + 0.06 * s
			var foot := chest.y - 0.2 * s
			var tip := head.y + 0.75 * s
			_strand(flag, "Pole", tube, _solid(Color(0.16, 0.14, 0.12), 0.0), Vector3(pole_x, foot, pole_z), Vector3(pole_x, tip, pole_z), 0.025 * s)
			_piece(flag, "Finial", horn, trim, Vector3(pole_x, tip + 0.06 * s, pole_z), Vector3(0.05, 0.12, 0.05) * s)
			_piece(flag, "Crossbar", BoxMesh.new(), trim, Vector3(pole_x - 0.12 * s, tip - 0.04 * s, pole_z), Vector3(0.28, 0.025, 0.025) * s)
			var banner := _solid(actor.body_color.darkened(0.15), 0.0)
			banner.metallic = 0.0
			banner.roughness = 0.9
			banner.cull_mode = BaseMaterial3D.CULL_DISABLED
			_piece(flag, "Banner", BoxMesh.new(), banner, Vector3(pole_x - 0.12 * s, tip - 0.28 * s, pole_z), Vector3(0.26, 0.44, 0.012) * s)
			_piece(flag, "BannerMark", BoxMesh.new(), trim, Vector3(pole_x - 0.12 * s, tip - 0.24 * s, pole_z - 0.008 * s), Vector3(0.1, 0.1, 0.01) * s)
			_hang_at(flag, "Banner", "Chest", Vector3.ZERO)
		"baron":
			# An engine block strapped to the back, two exhaust stacks up
			# over the shoulders, their mouths glowing.
			var engine := Node3D.new()
			var block_z := chest.z + back + 0.1 * s
			_piece(engine, "Block", BoxMesh.new(), _solid(Color(0.3, 0.27, 0.24), 0.0), Vector3(0, chest.y - 0.02 * s, block_z),
					Vector3(0.34, 0.3, 0.18) * s)
			_piece(engine, "Stripe", BoxMesh.new(), _solid(Color(0.75, 0.6, 0.15), 0.0), Vector3(0, chest.y + 0.08 * s, block_z + 0.092 * s),
					Vector3(0.3, 0.05, 0.01) * s)
			var heat := _solid(Color(1.0, 0.5, 0.15), 2.4)
			for side: float in [-1.0, 1.0]:
				var from := Vector3(side * 0.12 * s, chest.y + 0.1 * s, block_z)
				var to := from + Vector3(side * 0.05, 0.5, 0.05) * s
				_strand(engine, "Stack", tube, _solid(Color(0.22, 0.2, 0.19), 0.0), from, to, 0.055 * s)
				_piece(engine, "StackGlow", tube, heat, to + Vector3(0, 0.005 * s, 0), Vector3(0.045, 0.01, 0.045) * s)
			_hang_at(engine, "Engine", "Chest", Vector3.ZERO)
		"crown":
			# A ring of basalt spikes over the brow, lit at their tips.
			var crown := Node3D.new()
			var basalt := _solid(Color(0.12, 0.11, 0.11), 0.0)
			var lava := _solid(Color(1.0, 0.42, 0.1), 2.8)
			var ring_y := head.y + 0.07 * s
			for i in 7:
				var a := (i - 3) * 0.42
				var at := Vector3(sin(a) * 0.12 * s, ring_y, head.z - cos(a) * 0.1 * s + 0.02 * s)
				var tall := (0.26 - absf(i - 3) * 0.04) * s
				var spike := _piece(crown, "CrownSpike", horn, basalt, at + Vector3(0, tall * 0.5, 0), Vector3(0.04 * s, tall, 0.04 * s))
				spike.rotation = Vector3(-0.2, 0.0, -sin(a) * 0.35)
				_piece(crown, "CrownGlow", BoxMesh.new(), lava, at + Vector3(0, tall * 0.25, -0.02 * s), Vector3(0.012, tall * 0.4 / s, 0.01) * s)
			_piece(crown, "CrownBand", tube, basalt, Vector3(0, ring_y, head.z + 0.02 * s), Vector3(0.26, 0.04, 0.24) * s)
			_hang_at(crown, "Crown", "Head", Vector3.ZERO)


## A plain fighter's own touches (a skin's "gear"), so a marksman or a
## runner reads apart from the rifleman whose clothes it shares. "hood": a
## marksman's hood framing the face and a short cape over the shoulders,
## in its army's colour, darkened. "scarf": a runner's scarf wound round
## the neck, its tails flying behind. "nomad": a desert raider's wrap round
## the head, a gaiter pulled up over the mouth and nose, goggles on a strap
## and a sash across the chest. "duster": the nomad's gaiter and goggles
## under a hood, a cape and a long coat open at the front, for the
## marksman. Rounded pieces fitted round the head (the "Head" bone's rest,
## its middle about 0.1 above it) and hung on the head, chest and hips.
## View only.
func _build_gear(kind: String) -> void:
	if _skeleton == null or _skeleton.find_bone("Chest") < 0 or _skeleton.find_bone("Head") < 0:
		return
	var s := float(_def.get("height", 1.8)) / 1.8
	var chest := _rest_at("Chest")
	var hips := _rest_at("Hips")
	var head := _rest_at("Head")
	var knee := _rest_at("LowerLeg.L") if _skeleton.find_bone("LowerLeg.L") >= 0 else hips - Vector3(0, 0.45 * s, 0)
	var army := actor.body_color if actor != null else Color(0.5, 0.5, 0.5)
	var cloth_color := army.darkened(0.45)
	var accent_color := army.darkened(0.2)
	if kind == "nomad" or kind == "duster":
		cloth_color = Color(0.7, 0.6, 0.44)
		accent_color = Color(0.45, 0.22, 0.17)
	var cloth := _cloth(cloth_color)
	var accent := _cloth(accent_color)
	var drum := CylinderMesh.new()
	drum.top_radius = 0.5
	drum.bottom_radius = 0.5
	drum.height = 1.0
	drum.radial_segments = 16
	drum.rings = 1
	var flare := drum.duplicate() as CylinderMesh
	flare.top_radius = 0.28
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 16
	ball.rings = 8
	var hooded := kind == "hood" or kind == "duster"
	var wrapped := kind == "nomad" or kind == "duster"
	var h := head.y
	var mid := Vector3(0, h + 0.1 * s, head.z)
	var face := Node3D.new()
	if hooded:
		# Set back from the face so the face shows inside its rim, and a
		# cowl under the chin.
		var hood := cloth if kind == "hood" else _cloth(cloth_color.darkened(0.42))
		_piece(face, "Hood", ball, hood, mid + Vector3(0, 0.02, 0.055) * s, Vector3(0.225, 0.26, 0.27) * s)
		_piece(face, "Cowl", flare, hood, Vector3(0, h - 0.035 * s, head.z + 0.03 * s), Vector3(0.24, 0.07, 0.22) * s)
	elif wrapped:
		# A wrap wound drum the crown, its tail hanging behind.
		var band := TorusMesh.new()
		band.inner_radius = 0.085
		band.outer_radius = 0.118
		band.rings = 16
		band.ring_segments = 8
		_piece(face, "Wrap", band, cloth, mid + Vector3(0, 0.07, 0.005) * s, Vector3(1.0, 1.4, 1.08) * s)
		var cap := _piece(face, "Wrap", ball, cloth, mid + Vector3(0, 0.085, 0.01) * s, Vector3(0.19, 0.1, 0.215) * s)
		cap.rotation.x = 0.1
		var tail := _piece(face, "WrapTail", BoxMesh.new(), cloth, mid + Vector3(0.03, -0.03, 0.12) * s, Vector3(0.05, 0.16, 0.012) * s)
		tail.rotation = Vector3(0.25, 0.0, 0.12)
	if wrapped:
		# A gaiter pulled up over the mouth and nose.
		_piece(face, "Mask", drum, accent, mid + Vector3(0, -0.06, -0.003) * s, Vector3(0.185, 0.075, 0.215) * s)
		_piece(face, "Mask", flare, accent, Vector3(0, h - 0.025 * s, head.z + 0.01 * s), Vector3(0.21, 0.06, 0.21) * s)
		# Goggles on a strap drum the head, their lenses at the eyes.
		var rim := _solid(Color(0.16, 0.14, 0.12), 0.0)
		rim.roughness = 0.6
		var glass := _solid(Color(0.3, 0.5, 0.5), 0.0)
		glass.metallic = 0.7
		glass.roughness = 0.1
		var strap := TorusMesh.new()
		strap.inner_radius = 0.098
		strap.outer_radius = 0.106
		strap.rings = 16
		strap.ring_segments = 4
		_piece(face, "GoggleStrap", strap, rim, mid + Vector3(0, 0.025, 0.005) * s, Vector3(1.0, 1.0, 1.08) * s)
		for side: float in [-1.0, 1.0]:
			var lens := _piece(face, "Goggle", drum, rim, mid + Vector3(side * 0.036, 0.025, -0.097) * s, Vector3(0.05, 0.025, 0.045) * s)
			lens.rotation.x = PI * 0.5
			var pane := _piece(face, "GoggleGlass", drum, glass, mid + Vector3(side * 0.036, 0.025, -0.11) * s, Vector3(0.04, 0.004, 0.036) * s)
			pane.rotation.x = PI * 0.5
	if face.get_child_count() > 0:
		_hang_at(face, "GearHead", "Head", Vector3.ZERO)
	else:
		face.free()
	var upper := Node3D.new()
	var lower := Node3D.new()
	var neck := h - 0.03 * s
	match kind:
		"hood", "duster":
			# A short cape over the shoulders, a cone open at the neck.
			var cape_color := cloth_color.darkened(0.42) if kind == "duster" else cloth_color
			_piece(upper, "Cape", flare, _cloth(cape_color), Vector3(0, neck - 0.1 * s, chest.z + 0.04 * s), Vector3(0.46, 0.16, 0.27) * s)
		"scarf":
			# Wound drum the neck, knotted at the side, its tails flying.
			var wind := TorusMesh.new()
			wind.inner_radius = 0.045
			wind.outer_radius = 0.1
			wind.rings = 16
			wind.ring_segments = 8
			for i in 2:
				var loop := _piece(upper, "Scarf", wind, accent, Vector3(0, neck - (0.005 + i * 0.04) * s, chest.z + 0.005 * s),
						Vector3(1.0 - i * 0.04, 1.15, 1.0) * s)
				loop.rotation = Vector3(0.12 + i * 0.12, 0.0, 0.1 - i * 0.2)
			_piece(upper, "ScarfKnot", ball, accent, Vector3(0.06, neck - 0.05 * s, chest.z - 0.07 * s), Vector3(0.05, 0.045, 0.045) * s)
			for i in 2:
				var tail := _piece(upper, "ScarfTail", BoxMesh.new(), accent,
						Vector3((0.02 - i * 0.05) * s, neck - 0.08 * s, chest.z + (0.15 + i * 0.03) * s), Vector3(0.045, 0.2 - i * 0.04, 0.01) * s)
				tail.rotation = Vector3(0.7 + i * 0.2, 0.0, 0.08 - i * 0.2)
	if wrapped:
		# A sash from the right shoulder to the left hip, front and back.
		for z: float in [-0.115, 0.125]:
			var sash := _piece(upper, "Sash", BoxMesh.new(), accent, Vector3(0, chest.y - 0.05 * s, chest.z + z * s), Vector3(0.055, 0.52, 0.012) * s)
			sash.rotation.z = 0.62 if z < 0.0 else -0.62
	if kind == "duster":
		# A long coat open at the front: a back panel and two side panels
		# from the shoulders, flaring from the waist to the knees.
		var coat := _cloth(cloth_color.darkened(0.42))
		_piece(upper, "Coat", BoxMesh.new(), coat, Vector3(0, chest.y - 0.06 * s, chest.z + 0.115 * s), Vector3(0.34, 0.42, 0.012) * s)
		var waist := hips.y + 0.06 * s
		var hem := knee.y - 0.1 * s
		var back := _piece(lower, "Coat", BoxMesh.new(), coat, Vector3(0, (waist + hem) * 0.5, hips.z + 0.13 * s),
				Vector3(0.36 * s, waist - hem, 0.012 * s))
		back.rotation.x = 0.1
		for side: float in [-1.0, 1.0]:
			var panel := _piece(lower, "Coat", BoxMesh.new(), coat, Vector3(side * 0.16 * s, (waist + hem) * 0.5, hips.z + 0.04 * s),
					Vector3(0.012 * s, waist - hem, 0.17 * s))
			panel.rotation = Vector3(0.0, 0.0, side * 0.08)
	if upper.get_child_count() > 0:
		_hang_at(upper, "GearUpper", "Chest", Vector3.ZERO)
	else:
		upper.free()
	if lower.get_child_count() > 0 and _skeleton.find_bone("Hips") >= 0:
		_hang_at(lower, "GearLower", "Hips", Vector3.ZERO)
	else:
		lower.free()


## Matte cloth in `color`, seen from both sides.
func _cloth(color: Color) -> StandardMaterial3D:
	var mat := _solid(color, 0.0)
	mat.metallic = 0.0
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## A bar along a bone, from the bone at `from` of the way to its `child` up
## to `to`, set off by `aside` (actor space, at rest) and `thick` across. A
## `round` one is a piston.
func _strut(bone: String, child: String, aside: Vector3, thick: float, mat: Material, from: float, to: float,
		round := false) -> void:
	if _skeleton.find_bone(bone) < 0 or _skeleton.find_bone(child) < 0:
		return
	var a := _rest_at(bone)
	var b := _rest_at(child)
	var along := b - a
	var length := along.length() * (to - from)
	if length < 0.01:
		return
	var y := along.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.UP).normalized()
	var root := Node3D.new()
	var mesh: PrimitiveMesh = BoxMesh.new()
	if round:
		var tube := CylinderMesh.new()
		tube.top_radius = 0.5
		tube.bottom_radius = 0.5
		tube.height = 1.0
		tube.radial_segments = 8
		mesh = tube
	var bar := _piece(root, "Strut", mesh, mat, Vector3.ZERO, Vector3(thick, length, thick * 1.2))
	bar.basis = Basis(x, y, x.cross(y)).orthonormalized() * Basis.from_scale(Vector3(thick, length, thick * 1.2))
	_hang_at(root, "Strut", bone, a + along * ((from + to) * 0.5) + aside)


## A joint: a short drum turned across the body, at `at` on `bone`.
func _disc(bone: String, at: Vector3, radius: float, mat: Material) -> void:
	if _skeleton.find_bone(bone) < 0:
		return
	var drum := CylinderMesh.new()
	drum.top_radius = 0.5
	drum.bottom_radius = 0.5
	drum.height = 1.0
	drum.radial_segments = 10
	var root := Node3D.new()
	var piece := _piece(root, "Joint", drum, mat, Vector3.ZERO, Vector3(radius * 2.0, 0.045, radius * 2.0))
	piece.rotation.z = PI * 0.5
	_hang_at(root, "Joint", bone, at)


## The glow of a walker's heat vent, the weak spot on its back: the Foundry's
## molten orange.
const VENT_GLOW := Color(1.0, 0.36, 0.08)


## A walker's tracking beam, seen by everyone: while its aim is up (the
## command's held aim) a thin line runs from its cannon along the aim to
## whatever it meets, faint at first and hot and wide once it has held
## `lock_time` (the actor's meta, the same the brain waits for), when the
## cannon fires. Breaking the line of sight drops the aim and the beam.
func _update_beam(delta: float) -> void:
	var on := actor.cmd.secondary and not actor.is_dead
	_beam_held = _beam_held + delta if on else 0.0
	if _beam == null:
		_beam = MeshInstance3D.new()
		_beam.name = "TrackingBeam"
		var tube := CylinderMesh.new()
		tube.top_radius = 0.5
		tube.bottom_radius = 0.5
		tube.height = 1.0
		tube.radial_segments = 6
		tube.rings = 1
		_beam.mesh = tube
		_beam_mat = StandardMaterial3D.new()
		_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_beam.material_override = _beam_mat
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam.top_level = true
		add_child(_beam)
	_beam.visible = on
	if not on:
		return
	var lock: float = actor.get_meta("lock_time", 1.0)
	var held := clampf(_beam_held / maxf(lock, 0.01), 0.0, 1.0)
	var from := actor.get_eye_position()
	var dir := actor.cmd.aim_dir if actor.cmd.aim_dir.length() > 0.5 \
			else Basis.from_euler(Vector3(actor.cmd.pitch, actor.cmd.yaw, 0.0)) * Vector3.FORWARD
	var reach := beam_reach
	var drawn_from := from
	if is_instance_valid(_arm_muzzle) and _arm_muzzle.is_inside_tree():
		# An android's beam leaves its gun arm; what it meets is still
		# judged along the aim from the eyes.
		drawn_from = _arm_muzzle.global_position
	if is_inside_tree():
		var hit := Combat.sweep(actor, from, from + dir * reach, actor)
		if not hit.is_empty():
			reach = from.distance_to(hit.position)
	var width := lerpf(0.012, 0.035, held)
	var hot: Color = _def.get("beam_color", Color(1.0, 0.5, 0.12))
	var color := (hot * Color(0.9, 0.25, 0.3)).lerp(hot, held)
	color.a = lerpf(0.25, 0.85, held)
	if held >= 1.0:
		# Locked: it flickers as the cannon fires down it.
		color.a *= 0.75 + 0.25 * sin(_beam_held * 40.0)
	_beam_mat.albedo_color = color
	var end := from + dir * reach
	var line := end - drawn_from
	if line.length() < 0.01:
		return
	var mid := drawn_from + line * 0.5
	var along := line.normalized()
	var basis := Basis.looking_at(along, Vector3.UP if absf(along.y) < 0.99 else Vector3.RIGHT)
	# The tube stands along Y: lay it along the aim (-Z of `looking_at`).
	basis = basis * Basis(Vector3.RIGHT, PI * 0.5)
	_beam.global_transform = Transform3D(basis.scaled_local(Vector3(width, line.length(), width)), mid)


## How far a tracking beam reaches when it meets nothing.
var beam_reach := 90.0


## How much a frame covers, from its weight (Caleb's tactical pass): light
## is a slim carrier, caps, bracers and knee pads; medium the full kit with
## a cummerbund, pouches, an upper arm plate and a tasset; heavy layered
## plate with abdominal lames, a gorget, faulds and greaves. "pads" is how
## many lames hang under each shoulder dome. The shapes are
## `armor_model.gd`'s; a frame's tag picks the row, so a frame moved to
## another weight tier changes bulk with it.
const FRAME_BULK := {
	"light": {"pads": 1, "tassets": 1, "collar": false, "greaves": false},
	"medium": {"pads": 2, "tassets": 1, "collar": false, "greaves": false},
	"heavy": {"pads": 3, "tassets": 2, "collar": true, "greaves": true},
}

## Each frame's own look on top of its weight: plate, second plate, carrier
## fabric, straps, the undersuit ("suit"), the lit accent and bare metal,
## with the details that say what it does. Scrap is rusted plate on a
## crooked carrier with patches bolted over it; the Runner slate plate with
## a cool lit back panel (it runs cool, dim on thermal); the Trooper an
## olive carrier with a radio, admin and hydration pouches; the Thermal a
## white shell over a quilted liner with heat coils and a heater pack
## (bright on thermal); the Bulwark dark gunmetal with glowing back vents
## (it runs hot) and hazard chevrons. "cut" gives each its own silhouette
## (`ArmorModel.Kit.cut_of`), so no two read alike from across a field:
## Scrap one oversized pad on the left and a bare strapped right arm, the
## Runner a narrow chest plate with slim armbands and no thigh plates, the
## Trooper padded cloth shoulders and thighs, the Thermal quilted sleeves,
## the Bulwark a ridge standing up along each pauldron. "wear" is how worn it
## is (`GearShapes.WEAR_USUAL` without one): the scrap plate battered, the
## lacquer and ceramic sets looked after.
const FRAME_STYLES := {
	"scrap": {"plate": Color(0.45, 0.28, 0.17), "plate2": Color(0.3, 0.2, 0.14), "fabric": Color(0.3, 0.27, 0.22),
			"strap": Color(0.14, 0.12, 0.1), "suit": Color(0.11, 0.1, 0.09), "accent": Color(0.85, 0.55, 0.25),
			"metal": Color(0.45, 0.44, 0.42), "rough": 0.9, "wear": 0.75, "glow": 0.8, "details": ["patches"],
			"cut": {"pad_L": "big", "pad_R": "strap", "tasset_R": "none"}},
	"runner": {"plate": Color(0.48, 0.52, 0.58), "plate2": Color(0.26, 0.29, 0.33), "fabric": Color(0.3, 0.32, 0.35),
			"strap": Color(0.14, 0.15, 0.17), "suit": Color(0.13, 0.14, 0.16), "accent": Color(0.3, 0.85, 1.0),
			"metal": Color(0.5, 0.53, 0.56), "details": ["spine"],
			"cut": {"pad": "band", "tasset": "none", "chest_w": 0.7}},
	"trooper": {"plate": Color(0.36, 0.37, 0.27), "plate2": Color(0.24, 0.25, 0.19), "fabric": Color(0.46, 0.42, 0.31),
			"strap": Color(0.19, 0.13, 0.085), "suit": Color(0.07, 0.07, 0.065), "accent": Color(1.0, 0.7, 0.28),
			"metal": Color(0.48, 0.48, 0.46), "details": ["stripe"], "cut": {}},
	"thermal": {"plate": Color(0.54, 0.55, 0.54), "plate2": Color(0.36, 0.38, 0.4), "fabric": Color(0.4, 0.42, 0.45),
			"strap": Color(0.24, 0.25, 0.27), "suit": Color(0.2, 0.21, 0.23), "accent": Color(1.0, 0.45, 0.12),
			"metal": Color(0.6, 0.62, 0.64), "rough": 0.78, "details": ["quilt", "coils", "heater"],
			"cut": {"pad": "soft", "puffs": {"UpperArm": [0.4, 0.53, 0.66, 0.79]}}},
	"bulwark": {"plate": Color(0.31, 0.32, 0.345), "plate2": Color(0.2, 0.207, 0.225), "fabric": Color(0.19, 0.19, 0.2),
			"strap": Color(0.08, 0.08, 0.085), "suit": Color(0.045, 0.045, 0.05), "accent": Color(1.0, 0.42, 0.12),
			"metal": Color(0.62, 0.6, 0.56), "metal_finish": 0.35, "details": ["vents", "chevrons"],
			"cut": {"ridge": true}},
	# The sets of their own vibe (`ArmorModel` "sets"): black
	# lacquer edged in gold, crimson lames and indigo cloth, and thin white
	# shells with one racing-orange stripe over a slate suit. Both are
	# "sleek": bare lacquer and ceramic, not chipped paint, until hit.
	"ronin": {"plate": Color(0.46, 0.07, 0.06), "plate2": Color(0.05, 0.05, 0.06), "fabric": Color(0.11, 0.12, 0.22),
			"strap": Color(0.07, 0.07, 0.12), "suit": Color(0.04, 0.04, 0.05), "accent": Color(1.0, 0.68, 0.25),
			"metal": Color(0.78, 0.62, 0.34), "rough": 0.32, "wear": 0.35, "metal_finish": 0.1, "glow": 2.2, "sleek": true, "details": [], "cut": {"set": "ronin", "yoke_neck": -0.02, "yoke_dip": 0.03, "strap_half": 0.03}},
	"apex": {"plate": Color(0.8, 0.81, 0.8), "plate2": Color(0.78, 0.3, 0.08), "fabric": Color(0.26, 0.27, 0.29),
			"strap": Color(0.06, 0.06, 0.065), "suit": Color(0.2, 0.21, 0.23), "accent": Color(1.0, 0.36, 0.1),
			"metal": Color(0.95, 0.42, 0.08), "rough": 0.3, "wear": 0.35, "metal_finish": 0.05, "sleek": true, "details": [], "cut": {"set": "apex", "yoke_neck": -0.01, "yoke_dip": 0.03}},
	# The launch worlds' own frames: blue enamel riveted plate with no
	# thigh plates; soot-dark crucible weave with lit vents and
	# a ridge; a dark quilted parka with puffed sleeves and slim bands; and
	# pale ceramic veined with amber heat coils.
	"rivet": {"plate": Color(0.16, 0.24, 0.42), "plate2": Color(0.1, 0.14, 0.24), "fabric": Color(0.22, 0.24, 0.28),
			"strap": Color(0.1, 0.1, 0.12), "suit": Color(0.07, 0.07, 0.08), "accent": Color(0.45, 0.72, 1.0),
			"metal": Color(0.55, 0.56, 0.58), "rough": 0.6, "details": ["admin"],
			"cut": {"tasset": "none"}},
	"slag_guard": {"plate": Color(0.22, 0.18, 0.15), "plate2": Color(0.12, 0.1, 0.09), "fabric": Color(0.25, 0.2, 0.16),
			"strap": Color(0.09, 0.08, 0.07), "suit": Color(0.05, 0.045, 0.04), "accent": Color(1.0, 0.5, 0.1),
			"metal": Color(0.5, 0.44, 0.38), "rough": 0.85, "wear": 0.5, "glow": 1.4, "details": ["vents", "patches"],
			"cut": {"ridge": true}},
	"parka": {"plate": Color(0.2, 0.21, 0.23), "plate2": Color(0.13, 0.14, 0.15), "fabric": Color(0.28, 0.3, 0.32),
			"strap": Color(0.12, 0.12, 0.13), "suit": Color(0.16, 0.17, 0.18), "accent": Color(1.0, 0.62, 0.2),
			"metal": Color(0.45, 0.46, 0.47), "rough": 0.9, "details": ["quilt"],
			"cut": {"pad": "band", "tasset": "none", "puffs": {"UpperArm": [0.4, 0.6]}}},
	"beacon_warden": {"plate": Color(0.72, 0.7, 0.66), "plate2": Color(0.4, 0.38, 0.36), "fabric": Color(0.32, 0.33, 0.35),
			"strap": Color(0.18, 0.18, 0.19), "suit": Color(0.14, 0.15, 0.16), "accent": Color(1.0, 0.6, 0.15),
			"metal": Color(0.62, 0.6, 0.56), "rough": 0.5, "glow": 1.6, "details": ["coils", "heater"], "cut": {}},
}

## Which look each frame wears; a frame not listed wears its weight's.
const FRAME_LOOKS := {"plate_light": "scrap", "frame_runner": "runner", "frame_trooper": "trooper",
		"frame_thermal": "thermal", "frame_bulwark": "bulwark", "frame_ronin": "ronin", "frame_apex": "apex",
		"frame_rivet": "rivet", "frame_slag_guard": "slag_guard", "frame_parka": "parka", "frame_beacon_warden": "beacon_warden"}
## How far out armor of each weight holds the arms (`Locomotion.arm_clear`,
## metres at the elbow).
const ARM_CLEAR := {"light": 0.025, "medium": 0.035, "heavy": 0.05}
## How much thicker arm armor makes an upper arm and a forearm, for keeping
## it out of the trunk (`_teach_arm`).
const ARM_THICK := {"light": Vector2(0.02, 0.012), "medium": Vector2(0.03, 0.02), "heavy": Vector2(0.045, 0.03)}
const WEIGHT_LOOKS := {"light": "runner", "medium": "trooper", "heavy": "bulwark"}



## How heavy a frame looks: "light", "medium" or "heavy", from its tags. A
## weight itself ("heavy") or a skin's own plates ("skin:light") answer as is.
static func frame_weight(id: String) -> String:
	var bare := id.trim_prefix("skin:").get_slice(":", 0)
	if FRAME_BULK.has(bare):
		return bare
	if ItemDB.has_tag(id, "frame_heavy"):
		return "heavy"
	return "medium" if ItemDB.has_tag(id, "frame_medium") else "light"


## The look a frame wears (a `FRAME_STYLES` key).
static func frame_look(id: String) -> String:
	# A skin's own plates may name their look: "skin:<weight>:<look>".
	if id.begins_with("skin:") and FRAME_STYLES.has(id.get_slice(":", 2)):
		return id.get_slice(":", 2)
	return FRAME_LOOKS.get(id, WEIGHT_LOOKS[frame_weight(id)])


## The colours and details a frame is built in: its look's `FRAME_STYLES`
## row, worn in the armor paint `paint` (`ArmorPaint.paint_style`; "" for
## the look's own colours).
static func frame_style(id: String, paint := "") -> Dictionary:
	return ArmorPaint.paint_style(FRAME_STYLES[frame_look(id)], paint)


## The armor paint this body wears on the frame `id`: the one its
## appearance picked for the frame's look ("" for none). A skin's own
## plates wear the skin's "paint".
func frame_paint(id: String) -> String:
	if id.begins_with("skin:"):
		return str(_def.get("paint", ""))
	if id == "":
		return ""
	var paints: Variant = _appearance.get("paints", {})
	if typeof(paints) != TYPE_DICTIONARY or paints.is_empty():
		return ""
	return str(paints.get(frame_look(id), ""))


## The build of this body (`Human.BUILDS`) its armor is fitted to: a
## person's own, "m" for any other skin.
func body_build() -> String:
	return str(_appearance.get("build", "m"))


## What this body is about to put on, by where it goes ("helmet", "frame",
## "pack", "suit"): [its key, the recipes the workers are still building].
var _on_order := {}
## The frame in which a body last had something made or put on
## (`_wears_now`).
static var _wear_frame := -1


## Whether what `key` names can be put on in `slot` now. In play and under the
## lane (`Look.on_workers`) the workers build what nobody has worn yet
## (`GearShapes.prepare`), and the body keeps what it had on until every
## piece is there: a soldier's kit made in the frame he came into view was a
## frame of up to a second, for every look in an army. Then its meshes are
## made and it goes on, a step a frame. `recipes` gives the pieces, asked once
## a key.
func _ready_to_wear(slot: String, key: String, recipes: Callable) -> bool:
	if not look.on_workers():
		_drop_order(slot)
		return true
	var order: Array = _on_order.get(slot, [])
	if order.is_empty() or order[0] != key:
		order = _order(slot, key, recipes.call())
	order[1] = (order[1] as Array).filter(func(recipe: Array) -> bool:
			if not ArmorModel.G.prepare(recipe[0], recipe[1]):
				return true
			if not ArmorModel.G.is_made(recipe[0]) and _wears_now():
				ArmorModel.G.take_in(recipe[0])
			return not ArmorModel.G.is_made(recipe[0]))
	if not (order[1] as Array).is_empty() or not _wears_now():
		return false
	_drop_order(slot)
	return true


## Notes that `key` is to go on in `slot` once `recipes` are built: until it
## has, the body is not done (`awaits_gear`).
func _order(slot: String, key: String, recipes: Array) -> Array:
	var order := [key, recipes]
	_on_order[slot] = order
	look.building(self)
	return order


## One step of what bodies put on is done a frame, and more while the frame
## has room: whether this one may be.
func _wears_now() -> bool:
	var frame := Engine.get_process_frames()
	if _wear_frame == frame and not look.has_room():
		return false
	_wear_frame = frame
	return true


## Nothing is waited for in `slot` any more: it is on, or no longer wanted.
func _drop_order(slot: String) -> void:
	if _on_order.erase(slot) and _on_order.is_empty():
		look.built(self)


## Whether this body still waits for something it is to wear.
func awaits_gear() -> bool:
	return not _on_order.is_empty()


## The armor this body is drawn in: the frame it wears, or with none the
## plates its skin comes in ("skin:<weight>", an exo trooper's); "" for none.
func frame_shown() -> String:
	if actor.frame_id != "":
		return actor.frame_id
	var own: String = _def.get("frame", "")
	return "skin:" + own if own != "" else ""


## Puts the worn armor frame on the body, rebuilt when another goes on: the
## carrier on the chest, the belt on the hips and a piece on each upper arm,
## forearm, thigh and shin, every one hung on the bone it moves with, over
## the undersuit.
func _update_frame() -> void:
	var id := frame_shown()
	var paint := frame_paint(id)
	# A storage rig's chest rig carries the mags in place of the frame's row.
	var size := _pack_size()
	var mags := size == 0 or not PackModel.has_chest(size)
	var key := id + ("|" + paint if paint != "" else "") + ("" if mags else "|nomags")
	if key == _frame_id and (id == "" or (not _frame_parts.is_empty() and is_instance_valid(_frame_parts[0]))):
		_drop_order("frame")
		return
	if not _ready_to_wear("frame", key, func() -> Array: return [] if id == "" or _skeleton == null \
			else frame_recipes(id, paint, body_build(), mags)):
		return
	_frame_id = key
	_wear_undersuit(frame_style(id, paint) if id != "" else {})
	_fit_clothes()
	# Armor holds the arms out from the body, so a hanging hand clears the
	# belt and thigh plates (`tools/armor_fit/clip_check.tscn -- --arms`).
	if locomotion and "arm_clear" in locomotion:
		locomotion.set("arm_clear", ARM_CLEAR.get(frame_weight(id), 0.0) if id != "" else 0.0)
	for part in _frame_parts:
		if is_instance_valid(part):
			part.queue_free()
	_frame_parts.clear()
	for laid: Variant in _frame_laid:
		if is_instance_valid(laid):
			(laid as Node).queue_free()
	_frame_laid.clear()
	_lay_jobs.clear()
	_teach_arm.call_deferred()
	if id == "" or _skeleton == null:
		plate_wear.learn([], [])
		return
	var height: float = _def.get("height", 1.8)
	var build := body_build()
	var frame := build_frame(id, paint, build, mags)
	frame.scale = Vector3.ONE * _body_scale
	_frame_parts.append(_hang(frame, "Frame", _def.get("back_bone", ""), frame_offset,
			Vector3(0.0, height * 0.72, 0.0) + frame_offset, true))
	var lay := [[_frame_parts[-1], "PartBody", ["Abdomen", "Torso", "Chest", "Neck"]]]
	var hips: String = _def.get("hip_bone", "")
	if hips != "" and _skeleton.find_bone(hips) >= 0:
		var belt := build_belt(id, paint, build)
		belt.scale = Vector3.ONE * _body_scale
		_frame_parts.append(_hang(belt, "Belt", hips, Vector3.ZERO, Vector3.ZERO, true))
		lay.append([_frame_parts[-1], "PartLegs", ["Hips", "Abdomen", "Torso"]])
	for side: String in ["L", "R"]:
		var out := -1.0 if side == "L" else 1.0
		# Turned as the middle of the forearm is, which the skin under it follows.
		var bracer_bone := "LowerArmTwistC." + side if _skeleton.find_bone("LowerArmTwistC." + side) >= 0 else "LowerArm." + side
		for limb: Array in [["UpperArm." + side, "LowerArm." + side, build_pad(id, out, paint, build), Vector3(pad_offset.x * out, pad_offset.y, pad_offset.z)],
				[bracer_bone, "Wrist." + side, build_bracer(id, out, paint, build), Vector3.ZERO],
				["UpperLeg." + side, "LowerLeg." + side, build_tasset(id, out, paint, build), Vector3.ZERO],
				["LowerLeg." + side, "Foot." + side, build_shin(id, out, paint, build), Vector3.ZERO]]:
			var piece: Node3D = limb[2]
			var held := _hang_limb(piece, limb[0], limb[1], limb[3])
			if held == null:
				piece.free()
			else:
				# A limb's pieces stay on their bone: a limb is one bone between
				# its joints, and skinned, the lapped lames of a pad slid
				# through each other.
				_frame_parts.append(held)
	for each: Array in lay:
		_lay_on_body(each[0], each[1], each[2])
	_lay_yoke(id, paint, build)
	plate_wear.learn(_frame_parts, _frame_laid)
	_finish_laying()
	if _detail_every > 1:
		_gear_shadows(false)


## Draws a hung armor piece skinned to the body part under it
## (`ArmorModel.conform`, on that part's skin, weighted by the skin of
## `bones`), so it moves with the body instead of riding one bone stiffly,
## and hides the hung one, which stays for what measures the armor (the
## worn fit, the weapon arm). Left hung if the body has no such part.
func _lay_on_body(held: Node3D, part_name: String, bones: Array) -> void:
	var body := _skeleton.find_child(part_name, true, false) as MeshInstance3D
	var attach := held as BoneAttachment3D
	if body == null or body.skin == null or body.mesh == null or attach == null:
		return
	var bone := _skeleton.find_bone(attach.bone_name)
	var holder := attach.get_child(0) as Node3D
	if bone < 0 or holder == null:
		return
	var keep := PackedInt32Array()
	for i in body.skin.get_bind_count():
		var name := str(body.skin.get_bind_name(i))
		if name == "" and body.skin.get_bind_bone(i) >= 0:
			name = _skeleton.get_bone_name(body.skin.get_bind_bone(i))
		if name in bones:
			keep.append(i)
	var at_rest := _skeleton.get_bone_global_rest(bone) * holder.transform
	for node in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var local := Transform3D.IDENTITY
		var walk: Node = mi
		while walk != holder:
			local = (walk as Node3D).transform * local
			walk = walk.get_parent()
		var job := ArmorModel.conform_job(mi.mesh, at_rest * local, body.mesh, keep)
		if job.has("done") and job["done"] == null:
			continue
		_lay_jobs.append([job, mi.get_instance_id(), body.get_instance_id(), "Laid" + str(held.name), at_rest * local])


## Pieces waiting to be laid on the body (`_lay_on_body`): [job, the hung
## mesh's instance id, the body part's, the name, where the hung one lies at
## rest], and the worker on them.
var _lay_jobs: Array = []
var _lay_task: LongJobs.Job


## Lays the pieces whose weights are worked out: each drawn skinned to the
## body part in place of the hung one. A piece not laid before is worked out
## on a worker thread first (a few hundred milliseconds a frame look), the
## hung one shown till then. Run each frame while any wait.
func _finish_laying() -> void:
	if _lay_jobs.is_empty():
		return
	if _lay_task != null:
		if not LongJobs.is_done(_lay_task):
			return
		_lay_task = null
	var waiting := _lay_jobs.filter(func(each: Array) -> bool:
			return not (each[0] as Dictionary).has("done") and not (each[0] as Dictionary).has("ran"))
	if not waiting.is_empty():
		if LongJobs.has_room():
			_lay_task = LongJobs.start(_lay_run.bind(waiting))
		return
	# Making a big piece's mesh takes a few milliseconds.
	while not _lay_jobs.is_empty() and (not look.on_workers() or _wears_now()):
		_put_laid(_lay_jobs.pop_front())
	if _lay_jobs.is_empty():
		plate_wear.learn(_frame_parts, _frame_laid)


## Draws a piece whose weights are worked out (`_lay_jobs`) in place of the
## hung one.
func _put_laid(each: Array) -> void:
	var body := instance_from_id(each[2]) as MeshInstance3D
	if body == null or not is_instance_valid(body) or _skeleton == null:
		return
	if (each[0] as Dictionary).has("yoke_job"):
		var shape := ArmorModel.yoke_finish(each[0])
		if shape == null:
			return
		var yoke := MeshInstance3D.new()
		yoke.name = each[3]
		yoke.mesh = shape
		_skeleton.add_child(yoke)
		yoke.skeleton = yoke.get_path_to(_skeleton)
		yoke.skin = body.skin
		_frame_laid.append(yoke)
		return
	var mi := instance_from_id(each[1]) as MeshInstance3D
	if mi == null or not is_instance_valid(mi):
		return
	var mesh := ArmorModel.conform_finish(each[0])
	if mesh == null:
		return
	var laid := MeshInstance3D.new()
	laid.name = each[3]
	laid.mesh = mesh
	laid.material_override = mi.material_override
	laid.cast_shadow = mi.cast_shadow
	for k in mi.get_surface_override_material_count():
		laid.set_surface_override_material(k, mi.get_surface_override_material(k))
	_skeleton.add_child(laid)
	laid.skeleton = laid.get_path_to(_skeleton)
	laid.skin = body.skin
	mi.visible = false
	mi.set_meta(WornFit.LAID, true)
	# Which hung piece it stands in for, and where that lies on it
	# (`PlateWear`).
	laid.set_meta("of", mi.get_instance_id())
	laid.set_meta("to_body", each[4])
	_frame_laid.append(laid)


## Works out the waiting pieces, on the worker. Static, so the task holds
## nothing of a skin that is freed before it ends.
static func _lay_run(waiting: Array) -> void:
	for each: Array in waiting:
		if (each[0] as Dictionary).has("yoke_job"):
			ArmorModel.yoke_run(each[0])
		else:
			ArmorModel.conform_run(each[0])
		(each[0] as Dictionary)["ran"] = true


## A skin leaving the tree lets go of what it had asked for. Waiting for the
## armor being laid on it held up the frame a place is left in by 200 ms.
func _exit_tree() -> void:
	for slot: String in _on_order.keys():
		_drop_order(slot)
	# Back in the tree it waits for one a thread is already at, and asks anew
	# for one that never began.
	if _lay_task != null and LongJobs.drop(_lay_task):
		_lay_task = null


## The frame's yoke over the shoulders and collarbone (`ArmorModel.yoke`),
## laid on the torso's own skin and drawn with its skin, so it rests there
## and moves as the skin does in every pose.
func _lay_yoke(id: String, paint: String, build: String) -> void:
	var body := _skeleton.find_child("PartBody", true, false) as MeshInstance3D
	if body == null or body.skin == null or body.mesh == null:
		return
	var job := ArmorModel.yoke_job(frame_weight(id), frame_style(id, paint), build, body.mesh)
	if job.has("done") and job["done"] == null:
		return
	# Cut on a worker thread like the pieces laid on the body
	# (`_finish_laying`), with no hung piece to hide.
	job["yoke_job"] = true
	_lay_jobs.append([job, 0, body.get_instance_id(), "FrameYoke"])


## Shows the weapon arm the trunk and what is hung on it, so it keeps
## the arms outside both through a swing (`WeaponArm.learn_trunk`). Arm
## armor makes the arm itself thicker. In play a kit nobody wore before is
## measured on a worker first.
func _teach_arm() -> void:
	if arm == null or not is_instance_valid(arm) or not arm.has_method("learn_trunk"):
		return
	if look.on_workers():
		var pieces: Array = arm.unlearned(_frame_parts + _pack_extra)
		if not pieces.is_empty():
			var outlines: Variant = await look.off_thread(self, WeaponArm.learn_worn.bind(pieces), true)
			if outlines == null or not is_instance_valid(arm):
				return
			WeaponArm.keep_worn(pieces, outlines)
			# It has something else on by now, which asks for itself.
			if not arm.unlearned(_frame_parts + _pack_extra).is_empty():
				return
	var weight := frame_weight(_frame_id.get_slice("|", 0)) if _frame_id != "" else ""
	var trunk: Array = _frame_parts + _pack_extra
	arm.learn_trunk(trunk.filter(func(p: Variant) -> bool: return is_instance_valid(p)),
			ARM_THICK.get(weight, Vector2.ZERO))


## Puts the storage rig for the worn pack (`Actor.pack_id`) on the body
## (Caleb's pick, DESIGN.md "Backpacks": the back belongs to flight rigs):
## each tier adds a piece in a new place (`PackModel.layout`), each hung on
## the bone it moves with and laid over the frame worn, in its colours.
## Rebuilt when the pack or the frame changes. The same model in both
## views. None for the field pack.
func _update_pack() -> void:
	var size := _pack_size()
	var key := "%s|%s|%s|%.3f" % [actor.pack_id, _frame_id, body_build(), _body_scale] if size > 0 else ""
	if key == _pack_key and (size == 0 or _pack_extra.all(func(p: Variant) -> bool: return is_instance_valid(p))):
		_drop_order("pack")
		return
	var frame := _frame_id.get_slice("|", 0)
	var weight := frame_weight(frame) if frame != "" else ""
	var style: Dictionary = frame_style(frame, frame_paint(frame)) if frame != "" else FRAME_STYLES["trooper"]
	if not _ready_to_wear("pack", key, func() -> Array: return [] if size == 0 or _skeleton == null \
			else PackModel.recipes(size, weight, style, body_build()).values()):
		return
	_pack_key = key
	if _pack_part != null and is_instance_valid(_pack_part):
		_pack_part.queue_free()
	_pack_part = null
	for part: Variant in _pack_extra:
		if is_instance_valid(part):
			(part as Node).queue_free()
	_pack_extra.clear()
	_teach_arm.call_deferred()
	if size == 0 or _skeleton == null:
		return
	var hips: String = _def.get("hip_bone", "")
	var chest: String = _def.get("back_bone", "")
	var height: float = _def.get("height", 1.8)
	var pieces := PackModel.build(size, weight, style, body_build())
	for where: String in pieces:
		var piece: Node3D = pieces[where]
		if where == "thigh":
			var held := _hang_limb(piece, "UpperLeg.L", "LowerLeg.L", Vector3.ZERO)
			if held:
				_pack_extra.append(held)
			else:
				piece.free()
			continue
		piece.scale = Vector3.ONE * _body_scale
		var bone := chest if where == "chest" else hips
		var hung := _hang(piece, "Pack" + where.capitalize(), bone if bone != "" and _skeleton.find_bone(bone) >= 0 else "",
				frame_offset if where == "chest" else Vector3.ZERO,
				Vector3(0.0, height * (0.72 if where == "chest" else 0.55), 0.0), true)
		hung.set_meta("pack_piece", where)
		if where == "lumbar":
			_pack_part = hung
		else:
			_pack_extra.append(hung)
	if _detail_every > 1:
		_gear_shadows(false)


## Keeps everything worn clear of the body and of each other (`worn_fit.gd`):
## once anything worn changes, the rig is moved back until it sits snug over
## the back or the armor, its shoulder straps laid over them, then a
## backpack, the weapons slung on the back and those on the hips are each
## moved back or out to their side to sit snug over what is already there,
## in that order. Worked out from the body at rest, once per kit and build
## (`_fits`); the gear then moves with its bones as before. View only.
func _fit_worn() -> void:
	# Only a person's body is measured (`body_fit.gd`), and only in all it is
	# to wear.
	if _skeleton == null or _appearance.is_empty() or awaits_gear():
		return
	# Run every frame: what the fit depends on, mixed as integers first, so
	# an unchanged kit costs no string building (`_fit_key` below).
	var quick := _frame_id.hash() ^ (_rig_id.hash() * 31) ^ (_pack_key.hash() * 961) ^ int(_body_scale * 1000.0)
	for weapon in actor.weapons:
		var root: Node3D = _stowed.get(weapon)
		if root != null and is_instance_valid(root) and root.has_meta("fit"):
			quick = (quick * 1000003) ^ root.get_instance_id()
	var clip: Node3D = _helmet_clip if _helmet_clip != null and is_instance_valid(_helmet_clip) \
			and _helmet_model != null and is_instance_valid(_helmet_model) else null
	quick = (quick * 1000003) ^ (clip.get_instance_id() if clip else 0)
	quick = (quick * 1000003) ^ (_rig_back.get_instance_id() if _rig_back else 0)
	quick = (quick * 1000003) ^ (_pack_part.get_instance_id() if _pack_part else 0)
	quick = (quick * 1000003) ^ str(_appearance.get("build", "m")).hash() ^ (_helmet_id.hash() if clip else 0)
	if quick == _fit_quick and _fit_key != "":
		return
	_fit_quick = quick
	var key := "%s|%.3f|%s|%s|%s|%s" % [body_build(), _body_scale, _frame_id, _rig_id, _pack_key, _helmet_id if clip else ""]
	var nodes := str(_rig_back.get_instance_id() if _rig_back else 0) + str(_pack_part.get_instance_id() if _pack_part else 0) \
			+ str(clip.get_instance_id() if clip else 0)
	# Allocate the fitting list only when something in the kit changed.
	var stowed := []
	for weapon in actor.weapons:
		var root: Node3D = _stowed.get(weapon)
		if is_instance_valid(root) and root.has_meta("fit"):
			stowed.append([weapon.item_id, root])
			key += "|" + weapon.item_id
			nodes += "|" + str(root.get_instance_id())
	if key + nodes == _fit_key:
		return
	_fit_key = key + nodes
	if _rig_holders.is_empty() and _pack_part == null and stowed.is_empty() and clip == null:
		return
	if not _fits.has(key):
		# A new kit is worked out once for every body that wears it, on
		# another thread, and hangs unfitted the few frames that takes. At
		# most one is asked for a frame, so a crowd arriving at once never
		# stalls one.
		var frame := Engine.get_process_frames()
		if _fit_frame != frame and not _fits_due.has(key):
			_fit_frame = frame
			_work_out_fit(look, key, _ask_fit(stowed, clip))
		if not _fits.has(key):
			_fit_key = ""
			return
	var fit: Dictionary = _fits[key]
	var rig_holder := _rig_holder()
	if rig_holder:
		_set_fit(rig_holder, fit["rig"])
		_lay_straps(fit["straps"])
	var k := 0
	for held in _rig_holders:
		if is_instance_valid(held) and held != rig_holder and k < (fit["widen"] as Array).size():
			var grow: Array = fit["widen"][k]
			var holder := _held_part(held)
			var hung: Transform3D = (holder.get_meta("bone_at") as Transform3D) * (holder.get_meta("rest") as Transform3D)
			# The rings are in the actor's frame; the boot hangs turned
			# with its foot, so it is stood back upright on the leg.
			for part: Node3D in holder.get_children():
				part.basis = hung.basis.orthonormalized().inverse()
				RigModel.fit_shell(part, -1.0 if str(part.name).ends_with("L") else 1.0, grow[0], grow[1])
			k += 1
	if _pack_part != null and is_instance_valid(_pack_part):
		_set_fit(_pack_part, fit["pack"])
	for i in stowed.size():
		_set_fit(stowed[i][1], (fit["stowed"] as Array)[i])
	if clip:
		_set_fit(clip, fit["clip"])


## How far from the middle between the feet a boot's shell stops, metres.
var boot_parting := 0.003
## Worked-out fits (`WornFit.work_out`), by kit and build.
static var _fits := {}
## Those being worked out (`_work_out_fit`).
static var _fits_due := {}
static var _fit_frame := -1
var _fit_key := ""
## `_fit_key`'s inputs mixed as integers, checked first.
var _fit_quick := 0


## Reads what `_fit_worn` works out from off this body, for `WornFit.work_out`:
## what is worn, where each piece hangs and how far it stands off.
func _ask_fit(stowed: Array, clip: Node3D) -> WornFit.Kit:
	var kit := WornFit.Kit.new()
	kit.build = body_build()
	# The frame's shape, with or without its own mag row (a chest rig in its place).
	kit.frame = _frame_id.get_slice("|", 0) + ("|nomags" if _frame_id.ends_with("|nomags") else "")
	kit.scale = _body_scale
	kit.shift = _fit_shift()
	if not WornFit.knows(kit.build, kit.frame):
		kit.armor = _read_armor()
	for part in _pack_extra:
		if is_instance_valid(part):
			(kit.chest if part.get_meta("pack_piece", "") == "chest" else kit.low).append_array(_read_hung(part, [], true))
	if _pack_part != null and is_instance_valid(_pack_part):
		kit.pack = _read_hung(_pack_part, [], true)
	var rig_holder := _rig_holder()
	if rig_holder:
		kit.has_rig = true
		kit.rig = _read_hung(rig_holder, ["Straps", "FitStraps", "JetpackShadow"], true)
		kit.rig_at = _hangs_at(rig_holder).origin
		kit.docked = _frame_id.get_slice("|", 0) != ""
	for held in _rig_holders:
		if is_instance_valid(held) and held != rig_holder:
			kit.boots.append(_hangs_at(held).origin)
	for entry: Array in stowed:
		var kind: String = (entry[1] as Node).get_meta("fit")
		# What is clamped to the rig's rails is only added over it: its boxes do.
		kit.stowed.append([kind, _read_hung(entry[1], [], kind != "rail")])
	if clip:
		kit.clip = [WornFit.read(_helmet_model, _hangs_at(clip), [], true)]
	kit.worn_clear = worn_clear
	kit.rig_clear = rig_clear
	kit.hip_clear = hip_clear
	kit.strap_clear = strap_clear
	kit.strap_over_x = strap_over_x
	kit.strap_dock_drop = strap_dock_drop
	kit.boot_parting = boot_parting
	return kit


## Works out `kit`'s fit off the frame and keeps it as `key` for every body
## that wears it. Belongs to no body (`owner` runs it): the one that asked
## may be gone before it is done.
static func _work_out_fit(owner: Node, key: String, kit: WornFit.Kit) -> void:
	_fits_due[key] = true
	var fit: Variant = await owner.off_thread(owner, WornFit.work_out.bind(kit), owner.on_workers())
	_fits_due.erase(key)
	if fit != null:
		_fits[key] = fit


## Where this body stands against its measurements (`body_fit.gd`,
## scaled by `_body_scale`), actor frame.
func _fit_shift() -> Vector3:
	var hips: String = _def.get("hip_bone", "")
	if hips == "" or _skeleton.find_bone(hips) < 0:
		return Vector3.ZERO
	return _rest_at(hips) - BodyFit.bone(body_build(), "Hips") * _body_scale


## The worn frame's plates, read for a fit.
func _read_armor() -> Array[WornFit.Hung]:
	var out: Array[WornFit.Hung] = []
	for part in _frame_parts:
		if is_instance_valid(part):
			out.append_array(_read_hung(part, [], true))
	return out


## The worn frame's points over its faces, actor frame.
func _armor_points() -> PackedVector3Array:
	return WornFit.points_of(_read_armor())


## The rig's part on the back, or null.
func _rig_holder() -> Node3D:
	if _rig_back == null or not is_instance_valid(_rig_back):
		return null
	for held in _rig_holders:
		if is_instance_valid(held) and _held_part(held).is_ancestor_of(_rig_back):
			return held
	return null


## Where `hung` (see `_hang`) hangs at rest with no fit, actor frame.
func _hangs_at(hung: Node3D) -> Transform3D:
	var holder := _held_part(hung)
	return (holder.get_meta("bone_at") as Transform3D) * (holder.get_meta("rest") as Transform3D)


## What `hung` holds as it hangs at rest with no fit, read for
## `WornFit.work_out`: over its faces when `faces`, else over the boxes round
## its meshes.
func _read_hung(hung: Node3D, skip: Array = [], faces := false) -> Array[WornFit.Hung]:
	var at := _hangs_at(hung)
	var out: Array[WornFit.Hung] = []
	for child in _held_part(hung).get_children():
		if child is Node3D:
			out.append(WornFit.read(child, at * (child as Node3D).transform, skip, faces))
	return out


## Moves what `hung` holds by `move` (actor frame) from where it hangs.
func _set_fit(hung: Node3D, move: Vector3) -> void:
	var holder := _held_part(hung)
	if not holder.has_meta("rest"):
		return
	var local := (holder.get_meta("bone_at") as Transform3D).basis.inverse() * move
	holder.set_meta("fit", local)
	var rest: Transform3D = holder.get_meta("rest")
	holder.transform = Transform3D(rest.basis, rest.origin + local)


## The fit move of a holder, in its parent's frame.
func _fit_offset(holder: Node3D) -> Vector3:
	return holder.get_meta("fit", Vector3.ZERO)


## How far worn gear stands off what is under it.
var worn_clear := 0.006
## How much more a back rig does: its flat harness spans what is only
## sampled under it.
var rig_clear := 0.007
## The same for what hangs on a hip, more since the thigh under it swings
## out a little as the body moves from its rest pose.
var hip_clear := 0.018
## How far a rig's shoulder strap stands off the skin or armor, and how
## thick and wide it is.
var strap_clear := 0.005
var strap_thick := 0.007
## How far out from the spine the straps cross the top of the shoulder,
## on a body with no armor (over armor they dock, `strap_dock_drop`): in
## from the deltoid, which a raised arm lifts through a strap laid on it.
var strap_over_x := 0.115
## How far under the neck a strap docked to an armor's back plate ends.
var strap_dock_drop := 0.07
## How much of a strap's top rides the shoulder bone rather than the chest.
var strap_shoulder_share := 0.5
## How much of a strap's lower chest end rides the bone below the chest.
var strap_low_share := 0.4


## Lays the fitted straps on the body, in place of the rig's own. They are
## skinned to the skeleton, not hung stiff on the rig's bone (Caleb saw them
## stretched and floating off the body once the chest and shoulders moved
## in a flight pose): up the back and down the chest they ride the bone
## the rig hangs on, and over the top of the shoulder they blend onto that
## side's shoulder bone, so they bend with the body in every pose.
func _lay_straps(paths: Array) -> void:
	_drop_fit_straps()
	var own := _rig_back.get_node_or_null("Straps") as Node3D if _rig_back != null else null
	if paths.is_empty() or own == null or _skeleton == null:
		return
	own.visible = false
	var chest := _skeleton.find_bone(_def.get("back_bone", ""))
	if chest < 0:
		return
	# The fit is worked out in the actor's frame at rest: into the
	# skeleton's own space, where a skinned mesh is made.
	var to_skeleton := _skeleton_at().affine_inverse()
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for path: Array in paths:
		var points: PackedVector3Array = path[0]
		var outs: PackedVector3Array = path[1]
		if points.size() < 2:
			continue
		var local := PackedVector3Array()
		var dirs := PackedVector3Array()
		for i in points.size():
			local.append(to_skeleton * points[i])
			dirs.append((to_skeleton.basis * outs[i]).normalized())
		# The shoulder bone on this strap's side: the nearer one at rest.
		var shoulder := -1
		var near := INF
		var top := local[0]
		for q in local:
			if q.y > top.y:
				top = q
		for bone_name: String in ["Shoulder.L", "Shoulder.R"]:
			var bone := _skeleton.find_bone(bone_name)
			if bone >= 0:
				var d := _skeleton.get_bone_global_rest(bone).origin.distance_to(top)
				if d < near:
					near = d
					shoulder = bone
		# What each point rides: the chest, blended over the top of the
		# shoulder onto that side's shoulder bone, and down the front onto
		# the bone below the chest, which a hover's or a glide's hunch moves
		# off it (the strap stood off the belly as a twisted flap there).
		if path.size() > 2 and not path[2]:
			shoulder = -1
		var below := _skeleton.get_bone_parent(chest)
		var chest_y := _skeleton.get_bone_global_rest(chest).origin.y
		var bones := []
		var weights := []
		for i in local.size():
			var q := local[i]
			var lift := clampf((q.y - (top.y - 0.07)) / 0.07, 0.0, 1.0) * strap_shoulder_share if shoulder >= 0 else 0.0
			var low := clampf((chest_y - q.y) / 0.15, 0.0, 1.0) * strap_low_share if below >= 0 and outs[i].z < -0.5 else 0.0
			bones.append(PackedInt32Array([chest, shoulder if shoulder >= 0 else 0, below if below >= 0 else 0, 0]))
			weights.append(PackedFloat32Array([1.0 - lift - low, lift, low, 0.0]))
		_skinned_ribbon(st, local, dirs, bones, weights, RigModel.STRAP_WIDTH, strap_thick)
		# A buckle where it ends: on the chest, or clipped to the armor's
		# back plate.
		var over: bool = path.size() < 3 or path[2]
		var end := local[local.size() - 1] + dirs[dirs.size() - 1] * (strap_thick + 0.003) + to_skeleton.basis * Vector3(0, 0.02 if over else -0.01, 0)
		_skinned_box(st, end, dirs[dirs.size() - 1], to_skeleton.basis * Vector3.UP,
				Vector3(RigModel.STRAP_WIDTH * 0.8, 0.03, 0.008), chest)
	st.generate_normals()
	var strap_mat := StandardMaterial3D.new()
	strap_mat.albedo_color = RigModel.STRAP
	strap_mat.roughness = 0.9
	strap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.name = "FitStraps"
	node.mesh = MeshArrays.commit(st)
	node.material_override = strap_mat
	# Thin enough that its shadow is nothing; left out of the merged shadow body.
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skeleton.add_child(node)
	node.skeleton = node.get_path_to(_skeleton)
	node.skin = _skeleton.create_skin_from_rest_transforms()
	_fit_straps = node
	look._weather_model(node, 0.5, 0.6)


## The fitted straps, skinned to the skeleton (`_lay_straps`).
var _fit_straps: MeshInstance3D


func _drop_fit_straps() -> void:
	if _fit_straps != null and is_instance_valid(_fit_straps):
		_fit_straps.free()
	_fit_straps = null


## A flat strap along `points` (skeleton space), its back on them and its
## face toward `outs`, each point riding its own `bones` by its `weights`.
static func _skinned_ribbon(st: SurfaceTool, points: PackedVector3Array, outs: PackedVector3Array,
		bones: Array, weights: Array, width: float, thick: float) -> void:
	var rings := []
	for i in points.size():
		var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		var up := outs[i].normalized()
		var across := along.cross(up).normalized() * width * 0.5
		var face := up * thick
		rings.append([points[i] - across, points[i] + across, points[i] + across + face, points[i] - across + face])
	var quads := []
	for i in rings.size() - 1:
		for k in 4:
			var k1 := (k + 1) % 4
			quads.append([[rings[i][k], i], [rings[i + 1][k], i + 1], [rings[i + 1][k1], i + 1],
					[rings[i][k], i], [rings[i + 1][k1], i + 1], [rings[i][k1], i]])
	var last := rings.size() - 1
	quads.append([[rings[0][0], 0], [rings[0][1], 0], [rings[0][2], 0], [rings[0][0], 0], [rings[0][2], 0], [rings[0][3], 0]])
	quads.append([[rings[last][0], last], [rings[last][1], last], [rings[last][2], last],
			[rings[last][0], last], [rings[last][2], last], [rings[last][3], last]])
	for quad: Array in quads:
		for corner: Array in quad:
			st.set_bones(bones[corner[1]])
			st.set_weights(weights[corner[1]])
			st.add_vertex(corner[0])


## A small box (a buckle) at `at`, facing `out` with `up` up its height,
## riding `bone`.
static func _skinned_box(st: SurfaceTool, at: Vector3, out: Vector3, up: Vector3, size: Vector3, bone: int) -> void:
	var z := out.normalized()
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	var basis := Basis(x * size.x * 0.5, y * size.y * 0.5, z * size.z * 0.5)
	var c := []
	for k in 8:
		c.append(at + basis * Vector3(1.0 if k & 1 else -1.0, 1.0 if k & 2 else -1.0, 1.0 if k & 4 else -1.0))
	var faces := [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]
	for f: Array in faces:
		for idx: int in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.set_bones(PackedInt32Array([bone, 0, 0, 0]))
			st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
			st.add_vertex(c[idx])


## Hangs a limb piece, built standing up its limb (Y from the far joint
## toward this one, front -Z, +X out on the right) with its origin at the
## joint, on `bone`, turned along the limb as it stands at rest. Null where
## the skeleton lacks either bone.
func _hang_limb(part: Node3D, bone: String, child: String, offset: Vector3) -> Node3D:
	if _skeleton.find_bone(bone) < 0 or _skeleton.find_bone(child) < 0:
		return null
	var at := _rest_at(bone)
	var up := (at - _rest_at(child)).normalized()
	var front := Vector3.FORWARD - up * up.dot(Vector3.FORWARD)
	front = front.normalized() if front.length() > 0.1 else Vector3.FORWARD
	var held := _hang(part, part.name, bone, offset, at, true)
	part.basis = Basis(up.cross(-front).normalized(), up, -front).scaled(Vector3.ONE * _body_scale)
	return held


## Everyone wears the tactical suit (`Human.suit_for`); under a frame it
## takes the frame look's colours, the cuffs lit in its accent and its
## second colour the carrier's fabric, and keeps
## its style (cut and cloth). `style`
## empty gives each part its own suit back. View only; the appearance is
## untouched.
func _wear_undersuit(style: Dictionary) -> void:
	for mat in _materials:
		if not mat.has_meta("own_suit"):
			continue
		var own: Dictionary = mat.get_meta("own_suit")
		var feet: bool = mat.get_meta("suit_slot", "") == "feet"
		var cloth: Color = style["suit"] if not style.is_empty() else own["color"]
		if not style.is_empty() and feet:
			cloth = cloth.darkened(0.4)
		mat.set_shader_parameter("suit_color", cloth)
		mat.set_shader_parameter("suit_trim", style["accent"] if not style.is_empty() else own["trim"])
		mat.set_shader_parameter("suit_under", 0.0 if style.is_empty() or feet else 1.0)
		# The style stays; its second colour follows the paint. Under a
		# frame it is the carrier's fabric: a style's own second shade of
		# the dark undersuit can be near white (the pressure suit's side
		# panels), and read as a shirt through the plates' armholes.
		mat.set_shader_parameter("suit_second", style["fabric"].darkened(0.25) if not style.is_empty() and not feet
				else Human.second_shade(cloth, own.get("contrast", -0.5)))


## Fits modelled clothes to what is worn over them (`Clothes.fit`): close
## under an armor frame, flat across the back under a pack or a flight rig.
func _fit_clothes() -> void:
	if _skeleton != null and not _appearance.is_empty():
		# (A storage rig alone leaves a key with no frame in it.)
		Human.Clothes.fit(_skeleton, _frame_id.get_slice("|", 0) != "", _backed())


## Whether something is worn on the back: a flight rig or a pack.
func _backed() -> bool:
	return (actor.flight.enabled and actor.flight.item_id != "") or _wears_pack()


## Turns the top style's collar, hood and cuffs (`Human.SUIT_GEAR`) off
## where something is worn over them, so none pokes through it: a frame's
## carrier, collar and bracers cover all three, a helmet the collar, and a
## flight rig or a pack the hood. Set only when what is worn changes.
func _update_suit_gear() -> void:
	var framed := _frame_id != ""
	var helmeted := _helmet_at == "head"
	var backed := _backed()
	var on := Vector4(0.0 if framed or helmeted else 1.0, 0.0 if framed or backed or helmeted else 1.0,
			0.0 if framed else 1.0, 1.0)
	if on == _suit_gear_on:
		return
	_suit_gear_on = on
	_fit_clothes()
	for mat in _materials:
		if mat.has_meta("own_suit"):
			mat.set_shader_parameter("suit_gear_on", on)


## A frame's carrier and plates, front toward -Z, built round the chest
## bone (`armor_model.gd`): its weight sets the bulk and coverage, its look
## (`FRAME_STYLES`, in its armor paint, `frame_style`) the colours and the
## details. `id` is a frame's item id, a weight or "skin:<weight>". One mesh per material; the named plates are
## in its "parts" meta (`GearShapes.has_part`).
static func build_frame(id: String, paint := "", build := "m", mags := true) -> Node3D:
	return _armor("torso" if mags else "torso_nomags", id, 0.0, paint, build)


## The frame's battle belt, built round the hips bone.
static func build_belt(id: String, paint := "", build := "m") -> Node3D:
	return _armor("belt", id, 0.0, paint, build)


## A shoulder pad for the side `out` (-1 left, 1 right): a dome over the
## shoulder and `FRAME_BULK` "pads" lames down the arm, built standing up
## the upper arm from the shoulder joint.
static func build_pad(id: String, out: float, paint := "", build := "m") -> Node3D:
	return _armor("pauldron", id, out, paint, build)


## An elbow pad and bracer for the side `out`, built down the forearm.
static func build_bracer(id: String, out: float, paint := "", build := "m") -> Node3D:
	return _armor("forearm", id, out, paint, build)


## A thigh plate (tassets) for the side `out`, built down the thigh from
## the hip; the right one carries a drop-leg pouch.
static func build_tasset(id: String, out: float, paint := "", build := "m") -> Node3D:
	return _armor("thigh", id, out, paint, build)


## A knee pad and shin guard (a greave on heavy), built down the shin.
static func build_shin(id: String, out: float, paint := "", build := "m") -> Node3D:
	return _armor("shin", id, out, paint, build)


## A frame's `piece` ("torso", "belt", "pauldron", "forearm", "thigh",
## "shin") for the side `out`, fitted to the body `build` (`Human.BUILDS`,
## `body_fit.gd`), built once per weight, look, side and build and shared
## after (`GearShapes.cached`). `paint` is an armor paint (`ArmorPaint`) or
## "" for the look's own colours. Built in the body's own metres: hung on a
## body, it is scaled by the body's size (`_body_scale`).
static func _armor(piece: String, id: String, out := 0.0, paint := "", build := "m") -> Node3D:
	var recipe := _armor_recipe(piece, id, out, paint, build)
	return ArmorModel.G.cached(recipe[0], recipe[1])


## How `_armor` makes one: [key, what builds it].
static func _armor_recipe(piece: String, id: String, out: float, paint: String, build: String) -> Array:
	var weight := frame_weight(id)
	if not ArmorPaint.PAINTS.has(paint):
		paint = ""
	build = ArmorModel.BodyFit.build_of(build)
	var style := frame_style(id, paint)
	return ["%s:%s:%s:%s:%s:%s" % [piece, weight, frame_look(id), out, paint, build], func() -> Node3D:
		match piece:
			"torso":
				return ArmorModel.torso(weight, style, build)
			"torso_nomags":
				return ArmorModel.torso(weight, style, build, false)
			"belt":
				return ArmorModel.belt(weight, style, build)
			"pauldron":
				return ArmorModel.pauldron(weight, style, out, build)
			"forearm":
				return ArmorModel.forearm(weight, style, out, build)
			"thigh":
				return ArmorModel.thigh(weight, style, out, build)
		return ArmorModel.shin(weight, style, out, build)]


## How every piece of a frame is made, [key, what builds it] each, which the
## workers can be given ahead of it being put on (`GearShapes.prepare`).
static func frame_recipes(id: String, paint := "", build := "m", mags := true) -> Array:
	var out := [_armor_recipe("torso" if mags else "torso_nomags", id, 0.0, paint, build), _armor_recipe("belt", id, 0.0, paint, build)]
	for piece: String in ["pauldron", "forearm", "thigh", "shin"]:
		for side: float in [-1.0, 1.0]:
			out.append(_armor_recipe(piece, id, side, paint, build))
	return out


static func _solid(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.35) if energy > 0.0 else color
	mat.roughness = 0.2 if energy > 0.0 else 0.6
	mat.metallic = 0.0 if energy > 0.0 else 0.35
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = color.darkened(0.2)
		mat.emission_energy_multiplier = energy
	return mat


static func _piece(root: Node3D, piece_name: String, mesh: PrimitiveMesh, mat: Material, at: Vector3,
		size: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = piece_name
	var own := mesh.duplicate() as PrimitiveMesh
	own.material = mat
	part.mesh = own
	part.position = at
	part.scale = size
	root.add_child(part)
	return part


func _update_vitals() -> void:
	var worn := actor.visor.working() and not actor.is_dead
	if not worn:
		if is_instance_valid(_vitals):
			_vitals.visible = false
		return
	if not is_instance_valid(_vitals):
		_build_vitals()
	_vitals.visible = true
	var share := clampf(actor.health.health / maxf(actor.health.max_health, 1.0), 0.0, 1.0)
	var ink := actor.visor.glass_color
	var low := share < vitals_low
	var color := Color(1.0, 0.25, 0.15) if low else ink
	var fill := _vitals.find_child("Fill", true, false) as MeshInstance3D
	var width := maxf(0.001, share)
	var offset := -vitals_width * 0.5 + vitals_width * share * 0.5
	if not is_equal_approx(fill.scale.x, width):
		fill.scale.x = width
	if not is_equal_approx(fill.position.x, offset):
		fill.position.x = offset
	var beat := 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.009) if low else 1.0
	_glow(fill, color, 1.8 * beat)
	var light := _vitals.find_child("Light", true, false) as MeshInstance3D
	var state := helmet_light(actor.visor)
	light.visible = state != ""
	match state:
		"running":
			_glow(light, ink, 1.5 + 1.2 * sin(Time.get_ticks_msec() * 0.012))
		"ready":
			_glow(light, ink, 2.2)
		"charging":
			_glow(light, ink.darkened(0.6), 0.3)


## Under a Phase Cloak (`Artifact`) everything the actor wears or holds is
## drawn as a faint shimmer at its edges instead of solid, casting no shadow.
## It is the same body in every view, so first person sees its own arms and
## gun go too. Each piece's own material and shadow come back afterwards.
## In a cold world (`WorldDef.cold`) breath shows: a small puff of fog out
## of the mouth, quicker when shivering or short of stamina. Everyone sees
## it, first person included (it drifts out ahead of the eyes), but never
## from a cloaked or dead body.
func _update_breath(delta: float) -> void:
	_breath_in -= delta
	if _breath_in > 0.0:
		return
	var hard := actor.shivering or actor.stamina_share() < 0.5 \
			or actor.boosts.looks_stimmed() or actor.boosts.looks_crashed()
	_breath_in = (breath_hard_every if hard else breath_every) * randf_range(0.85, 1.15)
	# Asked once a breath, not once: a body is dressed before it has a raid.
	if not Hud.feels_cold(actor) or actor.is_dead or actor.is_cloaked() or _skeleton == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_to(global_position) > breath_range:
		return
	var look := Basis.from_euler(Vector3(actor.cmd.pitch, actor.cmd.yaw, 0.0))
	var eyes: Variant = eye_point(look)
	if eyes == null:
		return
	if _breath == null:
		_breath = _breath_puffs()
		_breath.set_meta("uncloaked", true)
		add_child(_breath)
	var ahead := look * Vector3.FORWARD
	_breath.global_position = (eyes as Vector3) + Vector3.DOWN * 0.1 + ahead * 0.12
	_breath.direction = (ahead + Vector3.DOWN * 0.3).normalized()
	_breath.restart()


## The fog of one breath: a few soft puffs out of the mouth that spread and
## fade within a second and a half.
static func _breath_puffs() -> CPUParticles3D:
	var puffs := CPUParticles3D.new()
	puffs.name = "Breath"
	puffs.one_shot = true
	puffs.emitting = false
	puffs.amount = 6
	puffs.lifetime = 1.4
	puffs.explosiveness = 0.7
	puffs.local_coords = false
	puffs.spread = 18.0
	puffs.gravity = Vector3(0.0, 0.15, 0.0)
	puffs.initial_velocity_min = 0.35
	puffs.initial_velocity_max = 0.7
	puffs.damping_min = 0.3
	puffs.damping_max = 0.5
	puffs.scale_amount_min = 0.5
	puffs.scale_amount_max = 0.8
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(1.0, 1.0))
	puffs.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.15, Color(0.92, 0.95, 1.0, 0.4))
	puffs.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.3)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = Look._soft_dot()
	quad.material = mat
	puffs.mesh = quad
	puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return puffs


## Carried boosts on the body: see `boost_range`. View only; nothing here
## runs on a headless server (no camera).
func _update_boosts(delta: float) -> void:
	var boosts := actor.boosts
	# Most bodies have none (bots never do): nothing to ask of the view.
	if not boosts.looks_warm() and not boosts.looks_steaming() and not boosts.looks_stimmed() \
			and not boosts.looks_crashed():
		for glow in _hand_glows:
			if is_instance_valid(glow) and glow.visible:
				glow.visible = false
		_steam_for = 0.0
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var near := camera != null and not actor.is_dead and not actor.is_cloaked() and _skeleton != null \
			and camera.global_position.distance_squared_to(global_position) < boost_range * boost_range
	# The hands: a faint orange glow that breathes a little, like embers.
	var warm := near and boosts.looks_warm()
	if warm and _hand_glows.is_empty():
		for bone: String in ["Wrist.L", "Wrist.R"]:
			if _skeleton.find_bone(bone) >= 0:
				_hand_glows.append(_hand_glow(bone))
	for glow in _hand_glows:
		if is_instance_valid(glow):
			glow.visible = warm
	if warm:
		var flicker := 1.2 + 0.35 * sin(Time.get_ticks_msec() * 0.004 + get_instance_id() % 7)
		for glow in _hand_glows:
			if is_instance_valid(glow):
				_glow(glow.get_node("Spark") as MeshInstance3D, HAND_WARM, flicker)
	# The collar: steam while a warming drink holds the cold off.
	if near and boosts.looks_steaming():
		_steam_for += delta
		_steam_in -= delta
		if _steam_in <= 0.0:
			_steam_in = (steam_thick_every if _steam_for < steam_thick_time else steam_every) * randf_range(0.85, 1.15)
			_puff_steam()
	else:
		_steam_for = 0.0
	# Breathing you hear: quick on a stim, slow and heavy in the crash.
	var stim := boosts.looks_stimmed()
	var crash := boosts.looks_crashed()
	if (stim or crash) and near \
			and camera.global_position.distance_squared_to(global_position) < boost_breath_range * boost_breath_range:
		_boost_breath_in -= delta
		if _boost_breath_in <= 0.0:
			_boost_breath_in = (crash_breath_every if crash else stim_breath_every) * randf_range(0.9, 1.1)
			_boost_breath_out = not _boost_breath_out
			Sfx.play("breath_out" if _boost_breath_out else "breath_in", global_position + Vector3.UP * 1.5,
					-8.0 if crash else -12.0, 12.0, 9.0, 0.8 if crash else 1.15)


## How tired a fighter is, on the blade and in the breath (the arms and the
## chest show it by themselves, `ActionPose.worn`). View only.
func _update_worn(delta: float) -> void:
	var worn := ActionPose.of(actor).worn if not actor.is_dead and not actor.is_cloaked() else 0.0
	var far := INF
	if worn > 0.0:
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		far = camera.global_position.distance_to(global_position) if camera != null else INF
	var blade := actor.get_active_weapon() as MeleeWeapon
	var held: Node3D = blade.visual.get_node_or_null("Model") if blade != null and blade.visual != null else null
	_set_gutter(held, snappedf(worn, 0.05) if far < worn_edge_range else 0.0)
	# A stim and its crash have a breath of their own (`_update_boosts`).
	if worn < worn_heard or far > worn_breath_range or actor.boosts.looks_stimmed() or actor.boosts.looks_crashed():
		_worn_breath_in = 0.0
		return
	_worn_breath_in -= delta
	if _worn_breath_in > 0.0:
		return
	var hard := inverse_lerp(worn_heard, 1.0, worn)
	_worn_breath_in = lerpf(worn_breath_every.x, worn_breath_every.y, hard) * randf_range(0.92, 1.08)
	_worn_breath_out = not _worn_breath_out
	Sfx.play("breath_out" if _worn_breath_out else "breath_in", global_position + Vector3.UP * 1.5,
			lerpf(-14.0, -5.0, hard), worn_breath_range, 6.0, 0.95)


## Sets how far the edge of the blade in hand gutters (`melee.gdshader`).
func _set_gutter(model: Node3D, amount: float) -> void:
	if model != _gutter_model:
		if is_instance_valid(_gutter_model) and _gutter > 0.0:
			_lay_gutter(_gutter_model, 0.0)
		_gutter_model = model
		_gutter = 0.0
	if model == null or amount == _gutter:
		return
	_gutter = amount
	_lay_gutter(model, amount)


static func _lay_gutter(model: Node3D, amount: float) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).set_instance_shader_parameter("gutter", amount)


## A faint glow on one hand, on its bone.
func _hand_glow(bone: String) -> Node3D:
	var attach := BoneAttachment3D.new()
	attach.name = "Warm" + bone.replace(".", "")
	attach.bone_name = bone
	attach.set_meta("uncloaked", true)
	_skeleton.add_child(attach)
	var spark := MeshInstance3D.new()
	spark.name = "Spark"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.13, 0.13)
	spark.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = HAND_WARM
	var dot := GradientTexture2D.new()
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.55))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	dot.gradient = fade
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	dot.width = 32
	dot.height = 32
	mat.albedo_texture = dot
	spark.material_override = mat
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attach.add_child(spark)
	# Undo the model's import scale so the glow keeps its size.
	var s := _skeleton.global_basis.get_scale()
	spark.scale = Vector3(1.0 / maxf(s.x, 0.001), 1.0 / maxf(s.y, 0.001), 1.0 / maxf(s.z, 0.001))
	return attach


## One puff of steam off the collar: under the eyes and a little ahead, so
## first person sees it rise past the view as third person sees it rise off
## the shoulders.
func _puff_steam() -> void:
	var look := Basis.from_euler(Vector3(0.0, actor.cmd.yaw, 0.0))
	var eyes: Variant = eye_point(look)
	if eyes == null:
		return
	if _steam == null:
		_steam = _breath_puffs()
		_steam.name = "Steam"
		_steam.amount = 8
		_steam.lifetime = 1.8
		_steam.spread = 30.0
		_steam.gravity = Vector3(0.0, 0.5, 0.0)
		_steam.scale_amount_min = 0.7
		_steam.scale_amount_max = 1.1
		_steam.set_meta("uncloaked", true)
		add_child(_steam)
	var ahead := look * Vector3.FORWARD
	_steam.global_position = (eyes as Vector3) + Vector3.DOWN * 0.28 + ahead * 0.16
	_steam.direction = (Vector3.UP + ahead * 0.3).normalized()
	_steam.restart()


func _update_cloak(delta: float) -> void:
	var on := actor.is_cloaked() and not actor.is_dead
	if not on and not _cloaked:
		return
	var flicker := _cloak_flicker(delta) if on else 0.0
	if on and not _cloaked:
		plate_wear.rest()
	_cloaked = on
	for node in actor.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		# An airborne sign-out's beacon stays solid: a cloak never hides it.
		if geometry.has_meta("uncloaked"):
			continue
		var dressed := geometry.has_meta("cloak_saved")
		if on and not dressed and not _own_display(geometry):
			geometry.set_meta("cloak_saved", [geometry.material_override, geometry.cast_shadow, geometry.visible])
			if geometry.material_override != null or _has_own_surfaces(geometry):
				# A piece that runs its own material (a gauge, a counter, a
				# glow, a relic's lit parts) keeps it and is put out of sight
				# instead.
				geometry.visible = false
			else:
				geometry.material_override = cloak_material()
				geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if on and geometry.material_override == cloak_material() and absf(flicker - _flicker_shown) > 0.02:
			geometry.set_instance_shader_parameter("flicker", flicker)
		elif not on and dressed:
			var saved: Array = geometry.get_meta("cloak_saved")
			if saved[0] == null:
				geometry.material_override = null
				geometry.cast_shadow = saved[1]
			else:
				geometry.visible = saved[2]
			geometry.remove_meta("cloak_saved")
	if absf(flicker - _flicker_shown) > 0.02:
		_flicker_shown = flicker


## How much a cloaked body's haze flickers now (0 steady, 1 most): when it
## moves fast (`cloak_flicker_speed`) and for a moment when it is hit.
func _cloak_flicker(delta: float) -> float:
	var health := actor.health.health
	if health < _cloak_health - 0.5:
		_cloak_hit = 1.0
	_cloak_health = health
	_cloak_hit = maxf(0.0, _cloak_hit - delta / maxf(cloak_hit_flicker, 0.01))
	var speed := Vector2(actor.velocity.x, actor.velocity.z).length()
	var fast := clampf((speed - cloak_flicker_speed.x) / maxf(cloak_flicker_speed.y - cloak_flicker_speed.x, 0.01), 0.0, 1.0)
	return clampf(maxf(fast * 0.6, _cloak_hit), 0.0, 1.0)


## A piece with surface materials of its own lit by something else (a
## relic's lit parts): a cloak hides it rather than recolour it.
func _has_own_surfaces(geometry: GeometryInstance3D) -> bool:
	var mesh := geometry as MeshInstance3D
	if mesh == null or mesh.mesh == null:
		return false
	for i in mesh.get_surface_override_material_count():
		if mesh.get_surface_override_material(i) != null:
			return true
	return false


## True for what only the player reads, held to their own wrist: the
## watch's card (`Hud.Wrist`). A cloak leaves it as it is.
func _own_display(node: Node) -> bool:
	while node != null and node != actor:
		if node.name == "Wrist":
			return true
		node = node.get_parent()
	return false


## True while the body is drawn cloaked (for checks).
func is_drawn_cloaked() -> bool:
	return _cloaked


## The heat haze a cloaked body is drawn with (Phase Cloak): what is behind
## it seen through it, bent a little and wavering, with a thin cold glow
## where its edges turn away, so a sharp eye can still spot it. It flickers
## (`flicker`, per piece, from `_cloak_flicker`) as the body moves fast or is
## hit: bent harder, its glow breaking up in bands.
static func cloak_material() -> Material:
	if _cloak_mat == null:
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_back, fog_disabled;
uniform sampler2D behind : hint_screen_texture, filter_linear_mipmap;
uniform vec3 rim : source_color = vec3(0.55, 0.75, 1.0);
uniform float strength = 0.5;
instance uniform float flicker = 0.0;
void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float wave = sin(TIME * 7.0 + FRAGCOORD.y * 0.11 + FRAGCOORD.x * 0.03);
	vec2 wob = vec2(wave, cos(TIME * 6.1 + FRAGCOORD.x * 0.09 - FRAGCOORD.y * 0.02));
	vec2 bend = (NORMAL.xy * 0.012 + wob * 0.003) * (0.5 + edge) * (1.0 + flicker * 2.5);
	vec3 seen = textureLod(behind, SCREEN_UV - bend, 0.0).rgb;
	float ripple = 0.7 + 0.3 * sin(TIME * 9.0 + FRAGCOORD.y * 0.08);
	float bands = step(0.55, fract(TIME * 17.0 + FRAGCOORD.y * 0.04)) * flicker;
	ALBEDO = seen + rim * (edge * strength * ripple + bands * 0.35 + edge * flicker * 0.4);
}
"""
		var mat := ShaderMaterial.new()
		mat.shader = shader
		_cloak_mat = mat
	return _cloak_mat


## A weapon summoned from the watch (`Loadout.swap_weapon`) digitizes into
## the hand: its model fades in from nothing under a shimmer of light while
## `Actor.materialize_left` runs down, and one stored back fades out the same
## way as `Actor.dematerialize_left` runs down. It is the one weapon in the one hand,
## so both views and everyone around see the same thing.
## A charging rail's whine and a rotary gun's barrels spinning, heard by
## everyone near, from the gun's own state (simulated from the command, so a
## remote player's charge is heard too). One player each, made on first use.
var _hum: AudioStreamPlayer3D
var _hum_sound := ""


func _update_weapon_hum() -> void:
	var gun := actor.get_active_weapon() as Gun
	var want := ""
	var level := 0.0
	if gun != null and not actor.is_dead:
		if gun.charge_time > 0.0 and gun.charge_fraction() > 0.0:
			want = "rail_charge"
			level = 1.0
		elif gun.spin_fraction() > 0.0:
			want = "storm_spin"
			level = gun.spin_fraction()
	if want != _hum_sound:
		_hum_sound = want
		if _hum != null:
			_hum.stop()
		var stream := Sfx.get_stream(want) if want != "" else null
		if stream != null:
			if _hum == null:
				_hum = AudioStreamPlayer3D.new()
				_hum.name = "WeaponHum"
				_hum.position = Vector3(0.0, 1.3, 0.0)
				_hum.max_distance = 60.0
				add_child(_hum)
			_hum.stream = stream
			_hum.pitch_scale = 1.0
			_hum.play()
	if _hum != null and want == "storm_spin":
		# The whirr climbs with the barrels.
		_hum.pitch_scale = 0.5 + 0.6 * level
		_hum.volume_db = linear_to_db(0.2 + 0.8 * level) - 4.0
	elif _hum != null:
		_hum.volume_db = -2.0


## A rotary gun's barrels ("Barrels" on its model, `Look._minigun`) turn
## with its spin-up, read from the gun's own state like the whirr, so
## everyone near sees them wind up before it fires and run down after,
## in both views. They coast down slower than the gun's spin drops
## (`barrel_coast`, the top speed's share lost a second), as heavy barrels
## do. `barrel_top_speed` is in radians a second: under 30 degrees a frame
## at 60, so six barrels never seem to turn backwards.
var barrel_top_speed := 26.0
var barrel_coast := 0.8
var _barrel_speed := 0.0


func _update_barrels(delta: float) -> void:
	var gun := actor.get_active_weapon() as Gun
	if gun == null or gun.spin_up <= 0.0 or gun.visual == null:
		_barrel_speed = 0.0
		return
	var barrels := gun.visual.get_node_or_null("Model/Barrels") as Node3D
	if barrels == null:
		return
	var want := barrel_top_speed * (0.0 if actor.is_dead else gun.spin_fraction())
	_barrel_speed = want if want > _barrel_speed else maxf(want, _barrel_speed - barrel_top_speed * barrel_coast * delta)
	if _barrel_speed > 0.0:
		barrels.rotation.z = wrapf(barrels.rotation.z + _barrel_speed * delta, 0.0, TAU)


func _update_materialize() -> void:
	var weapon := actor.get_active_weapon()
	# Stored back through the watch, it runs the other way: the solid model
	# breaks up into the same light and fades out of the hand.
	var storing := actor.storing_weapon()
	var fading := storing != null and storing == weapon
	var model: Node3D = weapon.visual if weapon != null and (actor.materialize_left > 0.0 or fading) \
			and weapon.visual != null and is_instance_valid(weapon.visual) else null
	if model != null and model != _materializing:
		# The watch's sound as it starts, heard by everyone near: up out of
		# the watch, or back down into it.
		Sfx.play("store" if fading else "summon", actor.global_position, -4.0)
	if _materializing != null and (model != _materializing or not is_instance_valid(_materializing)):
		if is_instance_valid(_materializing):
			_set_materialize(_materializing, 1.0)
			# Measured as it came together, its bounds go with its parts
			# still flying in: measured again as it now stands.
			_materializing.remove_meta("model_box")
		_materializing = null
	if model == null:
		return
	_materializing = model
	if fading:
		_set_materialize(model, actor.dematerialize_left / maxf(actor.dematerialize_time, 0.01))
	else:
		_set_materialize(model, 1.0 - actor.materialize_left / maxf(actor.materialize_time, 0.01))


## Draws `model` as `done` (0 to 1) materialized: 1 is the plain model.
func _set_materialize(model: Node3D, done: float) -> void:
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		geometry.transparency = clampf(1.0 - done, 0.0, 1.0) * 0.9
		geometry.material_overlay = materialize_material() if done < 1.0 else null
	if _materialize_mat != null:
		_materialize_mat.set_shader_parameter("done", done)


## How far the weapon in hand has materialized, 0 to 1 (for checks).
func materialized() -> float:
	if _materializing != null and actor.storing_weapon() != null:
		return clampf(actor.dematerialize_left / maxf(actor.dematerialize_time, 0.01), 0.0, 1.0)
	if _materializing == null or actor.materialize_time <= 0.0:
		return 1.0
	return clampf(1.0 - actor.materialize_left / actor.materialize_time, 0.0, 1.0)


## The light a materializing weapon is drawn under: fine scanlines that
## thin out as it becomes solid. One material per body, since each is at
## its own point in the fade.
func materialize_material() -> Material:
	if _materialize_mat == null:
		_materialize_mat = ShaderMaterial.new()
		_materialize_mat.shader = materialize_shader()
	return _materialize_mat


## The shader of that light, shared by everything that digitizes in.
static func materialize_shader() -> Shader:
	if _materialize_shader == null:
		_materialize_shader = Shader.new()
		_materialize_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec3 glow : source_color = vec3(0.35, 0.95, 1.0);
uniform float done = 0.0;
void fragment() {
	float lines = 0.5 + 0.5 * sin(FRAGCOORD.y * 0.9 - TIME * 30.0);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float left = 1.0 - done;
	ALBEDO = glow * (0.35 + lines * 0.9 + edge) * left;
	ALPHA = clamp((0.25 + lines * 0.5 + edge * 0.5) * left, 0.0, 1.0);
}
"""
	return _materialize_shader


## True while the right hand is on a toy vehicle (held up or mid-throw):
## the weapon is put away meanwhile and drawn again after.
func toy_up() -> bool:
	return ActionPose.of(actor).toy_busy()


## A toy vehicle off the watch (`Actor.toy_in_hand`) digitizes into the
## right hand like a summoned weapon, is held up and thrown overarm
## (`ActionPose.toy_hand_point`), and leaves the hand at the release, where
## the toy the world flies takes over. It is the one toy in the one hand,
## facing the way the actor faces, so both views and everyone around see the
## same thing.
func _update_toy(delta: float) -> void:
	var pose := ActionPose.of(actor)
	pose.advance(delta)
	var id := pose.toy_shown()
	var shown: String = _toy_prop.get_meta("display_item", "") if _toy_prop != null else ""
	if shown != id and _toy_prop != null:
		_toy_prop.queue_free()
		_toy_prop = null
	# The whoosh of the throw, once, as it leaves the hand.
	var released := pose.toy_throw_t >= pose.toy_release
	if released and not _toy_released and pose.toy_throw_t < pose.toy_throw_time:
		Sfx.play("swing", actor.hand.global_position, -4.0)
	_toy_released = released
	if id == "":
		_toy_in = 0.0
		return
	if _toy_prop == null:
		_toy_prop = VehicleScript.toy_model(id)
		_toy_prop.name = "Toy"
		actor.hand.add_child(_toy_prop)
		_toy_in = 0.0
		Sfx.play("loot", actor.hand.global_position, -10.0)
	# It digitizes in once the hand is up for it.
	if pose.toy >= 0.5 or pose.toy_throw_t >= 0.0:
		_toy_in = move_toward(_toy_in, 1.0, delta / maxf(toy_summon_time, 0.01))
	var grown := ease(_toy_in, 0.5)
	var size := Vector3.ONE * VehicleScript.TOY_SCALE * lerpf(0.4, 1.0, grown)
	# Kept in the hand's own frame, so it moves with the hand wherever the
	# hand is put this frame, turned to face the way the actor faces.
	# Looked over (the inspect key), it turns with the wrist.
	var facing := actor.global_basis.orthonormalized()
	if pose.inspecting() == "hand":
		facing = facing * pose.inspect_basis()
	var turn := actor.hand.global_basis.orthonormalized().inverse() * facing
	_toy_prop.transform = Transform3D(turn * Basis.from_scale(size), turn * toy_on_palm)
	_set_toy_digitized(grown if _toy_in < 1.0 else 1.0)


## How far the toy in the hand has digitized in, 0 to 1 (for checks).
func toy_digitized() -> float:
	return _toy_in if _toy_prop != null else 0.0


## The toy in the hand, or null (for checks).
func toy_prop() -> Node3D:
	return _toy_prop


func _set_toy_digitized(done: float) -> void:
	if _toy_mat == null:
		materialize_material()
		_toy_mat = ShaderMaterial.new()
		_toy_mat.shader = _materialize_shader
	for node in _toy_prop.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		geometry.transparency = clampf(1.0 - done, 0.0, 1.0) * 0.9
		geometry.material_overlay = _toy_mat if done < 1.0 else null
	_toy_mat.set_shader_parameter("done", done)


## The ability chip as it is seen (`ChipView`): its port on the left
## forearm and what it does when it fires, made once a chip is worn.
var chip_view: ChipView


func _update_chip(delta: float) -> void:
	if chip_view == null:
		if not actor.ability.enabled:
			return
		chip_view = ChipView.new()
		chip_view.name = "ChipView"
		add_child(chip_view)
		chip_view.setup(actor, self)
	chip_view.step(delta)


## The artifact as it is seen (`RelicView`): its relic on the left hip,
## raised in the left hand to use it, and what it does when it goes off,
## made once an artifact is attuned.
var relic_view: RelicView


func _update_relic(delta: float) -> void:
	if relic_view == null:
		if not actor.artifact.enabled:
			return
		relic_view = RelicView.new()
		relic_view.name = "RelicView"
		add_child(relic_view)
		relic_view.setup(actor, self)
	relic_view.step(delta)


## The worn rig's flames (`Vfx.nozzle_flame`), for `RelicView`'s overclock.
func rig_flames() -> Array:
	return _flames


## The nodes the worn rig's parts hang from, for `RelicView`'s overclock.
func rig_holders() -> Array:
	return _rig_holders


## The body's one-piece shadow copy (`_update_shadow_body`), or null: a
## skinned mesh of everything the body shows, which `ChipView` draws as
## Phase Step's afterimage.
func shadow_copy() -> MeshInstance3D:
	if _shadow_body != null and is_instance_valid(_shadow_body):
		return _shadow_body
	return null


## A raised watch (`ActorCommand.watch_up`) glows on the left wrist, so
## anyone can see who is looking at their watch: a small lit spark over the
## wrist and a soft light on the arm. Only that it is up shows, never what is
## on it. Fades in and out with the raise.
func _update_watch_glow(delta: float) -> void:
	var goal := 1.0 if actor.cmd.watch_up and not actor.is_dead else 0.0
	_watch_up = move_toward(_watch_up, goal, delta / 0.18)
	if _watch_up <= 0.0:
		if _watch_glow != null and is_instance_valid(_watch_glow):
			_watch_glow.visible = false
		return
	if _watch_glow == null or not is_instance_valid(_watch_glow):
		if _skeleton == null or _skeleton.find_bone("Wrist.L") < 0:
			return
		var attach := BoneAttachment3D.new()
		attach.name = "WatchGlow"
		attach.bone_name = "Wrist.L"
		_skeleton.add_child(attach)
		var spark := MeshInstance3D.new()
		spark.name = "Spark"
		var quad := QuadMesh.new()
		quad.size = Vector2(0.03, 0.02)
		spark.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = WATCH_GLOW
		spark.material_override = mat
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		attach.add_child(spark)
		var light := OmniLight3D.new()
		light.name = "Light"
		light.light_color = WATCH_GLOW
		light.omni_range = 0.6
		attach.add_child(light)
		# Undo the model's import scale so the glow keeps its size.
		var s := _skeleton.global_basis.get_scale()
		for child: Node3D in [spark, light]:
			child.scale = Vector3(1.0 / maxf(s.x, 0.001), 1.0 / maxf(s.y, 0.001), 1.0 / maxf(s.z, 0.001))
		_watch_glow = attach
	_watch_glow.visible = true
	var spark_node := _watch_glow.get_node("Spark") as MeshInstance3D
	# On the watch face, out of the back of the wrist (`Hud.Wrist.FACE_AXIS`).
	spark_node.position = Hud.Wrist.FACE_AXIS * 0.02 / maxf(_skeleton.global_basis.get_scale().x, 0.001)
	if actor.body_mesh:
		spark_node.layers = actor.body_mesh.layers
	(spark_node.material_override as StandardMaterial3D).albedo_color = Color(WATCH_GLOW, 0.85 * _watch_up)
	(_watch_glow.get_node("Light") as OmniLight3D).light_energy = 0.6 * _watch_up


func _build_vitals() -> void:
	var root := Node3D.new()
	root.name = "Vitals"
	# The strip and the light beside it lie in one dark window.
	var light_side := 0.014
	var gap := 0.005
	var across := (light_side + gap) * 0.5
	var back := _quad(Vector2(vitals_width + light_side + gap + 0.006, 0.021), Color(0.02, 0.025, 0.03), 0.0)
	back.position.x = across
	root.add_child(back)
	var fill := _quad(Vector2(vitals_width, light_side), Color.WHITE, 1.8)
	fill.name = "Fill"
	fill.position.z = 0.001
	root.add_child(fill)
	var light := _quad(Vector2(light_side, light_side), Color.WHITE, 2.0)
	light.name = "Light"
	light.position = Vector3(vitals_width * 0.5 + gap + light_side * 0.5, 0.0, 0.001)
	root.add_child(light)
	# In the frame the helmet's model has for it.
	if _helmet_model != null and is_instance_valid(_helmet_model):
		_vitals = root
		_helmet_model.add_child(root)
		root.position = _helmet_model.get_meta("vitals", Vector3(0.0, -0.08, 0.17)) - Vector3(across, 0.0, 0.0)
		return
	var bone: String = "Head" if _skeleton and _skeleton.find_bone("Head") >= 0 else _def.get("neck", "")
	_vitals = _hang(root, "Vitals", bone, vitals_offset,
			Vector3(0.0, _def.get("height", 1.8) * 0.93, 0.0) + vitals_offset)


static func _quad(size: Vector2, color: Color, energy: float) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	quad.mesh = mesh
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material_override = mat
	_glow(quad, color, energy)
	return quad


static func _glow(quad: MeshInstance3D, color: Color, energy: float) -> void:
	var mat := quad.material_override as StandardMaterial3D
	if mat.albedo_color != color:
		mat.albedo_color = color
	if mat.emission_enabled != (energy > 0.0):
		mat.emission_enabled = energy > 0.0
	if mat.emission != color:
		mat.emission = color
	if not is_equal_approx(mat.emission_energy_multiplier, energy):
		mat.emission_energy_multiplier = energy


## A small gun worn in a hip holster rather than slung (`Weapon.is_sidearm`).
static func is_sidearm(weapon: Weapon) -> bool:
	return weapon is Gun and (weapon.is_sidearm or (weapon.item_id != "" and ItemDB.has_tag(weapon.item_id, "sidearm")))


## Builds the worn copy of a holstered weapon. Purely a view: the weapon's own
## node stays on the actor's hand, hidden.
func _stow(weapon: Weapon) -> Node3D:
	# A beast's or a machine's weapons are its body: nothing is worn.
	if _def.get("bare", false) or _def.get("arm_weapons", false):
		return null
	var model: Node3D = look.weapon_model(weapon)
	if model == null:
		return null
	# Built from the item alone: every body wearing it draws the same
	# meshes and materials, so a crowd's are drawn together.
	if weapon.item_id != "":
		look.share_alike(model, "worn/%s/%s" % [weapon.item_id, weapon.get_class()])
	# Worn folded away, so a blade does not stick out from the hip, and a
	# gun of ours with its flip-up iron sights down, so a rail's clamps
	# hold its top and not the tip of its rear sight.
	look.set_extend(model, 0.0)
	for node in model.find_children("Iron*", "MeshInstance3D", true, false):
		(node as Node3D).visible = false
	var place := stow_place(weapon)
	var pivot := Node3D.new()
	pivot.add_child(model)
	if place["centre"]:
		model.position -= look.folded_bounds(model).get_center()
	pivot.basis = place["basis"]
	var at: Vector3 = place["at"]
	if place.has("out"):
		# Clamped: its near side rests on the clamp faces.
		at += (place["out"] as Vector3) * (_near_side(model, place["upright"], place["side"]) + mount_clearance)
	var fallback: Vector3 = Vector3(0.0, _def.get("height", 1.8) * 0.7, 0.0) + at
	var bone: String = place["bone"]
	var hips: String = _def.get("hip_bone", "")
	if place["centre"] and not place.has("out") and _wears_pack() and bone != "" and hips != "" \
			and _skeleton.find_bone(bone) >= 0 and _skeleton.find_bone(hips) >= 0:
		# Slung over a backpack, strapped to it: on the hips with it, so the
		# two keep apart however the back bends.
		at += _rest_at(bone) - _rest_at(hips)
		bone = hips
	var root := _hang(pivot, "Stowed" + str(actor.weapons.find(weapon)), bone, at, fallback)
	# Riding lifts what is slung on the back clear of the seat; a weapon
	# clamped to a rail stays in its clamps (it rides beside the seat).
	root.set_meta("slung", place["centre"] and not place.has("out"))
	# How `_fit_worn` keeps it clear of what is under it: clamped to a rail
	# it moves with the rig; slung, it is pushed back off the back; on a
	# hip, out to that side.
	root.set_meta("fit", "rail" if place.has("out") else ("back" if place["centre"] else
			("right" if (place["at"] as Vector3).x > 0.0 else "left")))
	_stowed_models[weapon] = model
	# Worn put away it never moves within itself: one mesh per material,
	# shared by every body wearing it (a crowd's holsters were most of its
	# draws, `performance.md`).
	look.bake_worn(model)
	return root


## How far a centred, stood-up weapon reaches toward the pack (-X for a
## weapon on the right, `side` 1; +X on the left) where the
## rail's clamps hold it, so a spear head or a magazine further along does
## not hold the part in the clamps off the rail. Measured from the meshes,
## unfolded; falls back to half the folded width.
func _near_side(model: Node3D, upright: Basis, side: float) -> float:
	var stood: AABB = Transform3D(upright, Vector3.ZERO) * look.folded_bounds(model)
	var band := mount_band
	var near := -INF
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null or not mesh_node.visible:
			continue
		var xform := mesh_node.transform
		var up := mesh_node.get_parent()
		while up != null and up != model.get_parent():
			if up is Node3D:
				xform = (up as Node3D).transform * xform
			up = up.get_parent()
		xform = Transform3D(upright, Vector3.ZERO) * xform
		for i in mesh_node.mesh.get_surface_count():
			var verts: PackedVector3Array = MeshArrays.of(mesh_node.mesh, i)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var p := xform * v
				if absf(p.y + mount_rise) <= band:
					near = maxf(near, -side * p.x)
	if near == -INF:
		return stood.size.x * 0.5
	return near


## The shot's flash, tracer and strike are drawn by `ShotFx`, from
## `Gun._fire`; the body only feels it.
func _on_fired(_from: Vector3, _to: Vector3, gun: Gun) -> void:
	_aim_left = aim_hold
	ActionPose.of(actor).kick(gun)


func _on_hit_confirmed(target: Actor, info: DamageInfo, _lethal: bool) -> void:
	# A blade's sparks are struck where it lands (`Fx.slash`), once.
	if target == null or not is_instance_valid(target) or info.kind in ["bullet", "melee"]:
		return
	var parent := actor.get_parent()
	if parent:
		var at := target.global_position + Vector3(0, 1.1, 0)
		Vfx.impact(parent, at, (actor.global_position - target.global_position).normalized(), info.blocked or info.parried)


## Holds this body's pose nearly still for `time` s: a blade's hitstop
## landing on it (`impact_slow` of its pace). View only.
func hold_impact(time: float) -> void:
	_impact_hold = maxf(_impact_hold, time)


func _on_damaged(_info: DamageInfo) -> void:
	# Seen from inside (first person, `worn_view`) your own arms and knees
	# are right under the eyes: flashed white they read as jagged white and
	# black shards across the view (playtest round 2, a crash in the saddle).
	# The HUD already tells you you were hit.
	if worn_view:
		return
	_flash_left = 0.07
	_set_flash(0.8)


func _set_flash(amount: float) -> void:
	for mat in _materials:
		mat.set_shader_parameter("flash", amount)


## Keeps the worn flight rig in step with the actor: puts on the model of
## whatever rig is equipped, burns the nozzles while it thrusts or just after
## an air jump, and spreads the wings while gliding.
func _update_rig(delta: float) -> void:
	var id := actor.flight.item_id if actor.flight.enabled else ""
	if id != _rig_id:
		_wear_rig(id)
	if _rig_holders.is_empty():
		return
	_burst_left = maxf(0.0, _burst_left - delta)
	# Wings hover with the wings folded away, on the pack's launch jet
	# alone (Caleb: "retract the wings and just use the jetpack portion").
	var wing_jet := actor.flight.flap_hover and actor.flight.is_hovering and not actor.is_dead
	# Shift held in a glide flies on the same jet: hard while the boost tank
	# lasts, then low for as long as the soar holds you level.
	var wing_boost := wing_boosting()
	var soaring := actor.flight.is_gliding and actor.flight.is_soaring
	var burning := not actor.is_dead and (actor.flight.is_thrusting or wing_jet or wing_boost or soaring
			or actor.flight.is_skimming
			or actor.flight.is_skating or _burst_left > 0.0
			or (actor.special_kind == "burn" and actor.special_left > 0.0))
	var jets := actor.flight.is_jetpack()
	var winged := RigModel.kind_for(_rig_id) == "wings"
	if winged:
		_update_wing_flame(wing_boost, soaring, delta)
	for i in _flames.size():
		var flame := _flames[i]
		flame.visible = burning
		if burning and actor.flight.is_boots():
			_aim_flame(flame, _rig_back != null and _rig_back.is_ancestor_of(flame))
		elif burning and jets:
			_aim_jet_flame(flame, i)
		elif burning and winged:
			_stretch_wing_flame(flame)
	_update_clean_flame(delta)
	_update_rig_voice(burning)
	if actor.flight.is_skating:
		var going := Vector2(actor.velocity.x, actor.velocity.z).length() / maxf(actor.flight.skate_speed, 1.0)
		_stride = wrapf(_stride + TAU * skate_stride * clampf(going, 0.3, 1.2) * delta, 0.0, TAU)
	if _rig_back and _rig_back.has_node("WingL"):
		var gliding := actor.flight.is_gliding and not actor.is_dead
		# Folded for a power dive, from its windup on.
		var diving := actor.special_kind == "dive" and (actor.special_windup_left > 0.0 or actor.special_left > 0.0)
		var want := 1.0 if gliding and not diving else 0.0
		var was := _spread
		_spread = move_toward(_spread, want, wing_speed * delta)
		_update_wing_air(gliding, delta)
		_update_skim_dust(delta)
		if _spread != was or _spread > 0.0:
			# Flaring for a landing, the wings tip up to brake.
			var trim := lerpf(actor.glide_trim(), -1.0, smoothstep(0.0, 1.0, _flare))
			var flutter := _wing_stall * stall_shudder * sin(Time.get_ticks_msec() * 0.06)
			RigModel.set_wing_spread(_rig_back, _spread, clampf(-_bank / max_bank, -1.0, 1.0), trim,
					smoothstep(0.0, 1.0, _wing_tuck), _wing_load, flutter)


## The rig's voice, heard by everyone near as far as it carries (its
## `noise_range`): a jetpack roars with its throttle and higher in a boost,
## the wings' rush builds with the airspeed, boots hum on a skate and pop on
## a kick or a dash. View only: a server has no voice.
func _update_rig_voice(burning: bool) -> void:
	var f := actor.flight
	var dashing := f.is_boots() and (actor.air_dash_left > 0.0 or actor.special_left > 0.0)
	if dashing and not _was_dashing and not actor.is_dead:
		# A lunge's afterburner is the louder pop.
		_boot_pop(0.0 if actor.special_left > 0.0 else -4.0)
	_was_dashing = dashing
	if _rig_voice == null:
		return
	# Worn in first person, the rig is on your own back and feet: heard
	# whole and steady from inside it, not as a sound beside the ear that
	# swings side to side as the head turns and the body tips.
	_rig_voice.panning_strength = worn_pan if worn_view else 1.0
	_rig_voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED if worn_view \
			else AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	var air := actor.velocity.length()
	var on := false
	var volume := -80.0
	var pitch := 1.0
	if f.is_jetpack():
		on = burning and f.is_thrusting
		volume = lerpf(-14.0, -1.0, clampf(_jet_throttle / 1.6, 0.0, 1.0))
		pitch = 0.75 + 0.2 * clampf(_jet_throttle, 0.0, 2.0) + (0.12 if f.is_boosting else 0.0)
	elif f.can_glide() or f.glide_fall_speed > 0.0:
		# The wings' hover runs on the pack's jet: a smaller roar. A boost
		# opens it up.
		var boost := wing_boosting()
		var jet := burning and (boost or (f.flap_hover and f.is_hovering))
		_voice_stream("jet_roar" if jet else "wing_rush")
		on = (f.is_gliding or jet) and not actor.is_dead
		var share := clampf((air - 8.0) / 24.0, 0.0, 1.0)
		volume = wing_jet_db if jet else lerpf(-22.0, -3.0, share) + stoop_hush * smoothstep(0.0, 1.0, actor.stoop)
		pitch = (1.05 + (0.1 if actor.cmd.jump else 0.0)) if jet else 0.8 + 0.5 * share
		if boost:
			volume = wing_boost_db
			pitch = 1.2
	else:
		on = (f.is_skating or f.is_thrusting) and not actor.is_dead
		volume = -12.0
		pitch = 0.9 + 0.2 * clampf(air / maxf(f.skate_speed, 1.0), 0.0, 1.0)
		if f.slope_speed > f.skate_speed and f.is_skating:
			# A slope paying is heard: the hum climbs with the speed earned.
			var flat_speed := Vector2(actor.velocity.x, actor.velocity.z).length()
			pitch += slope_hum * clampf((flat_speed - f.skate_speed) / (f.slope_speed - f.skate_speed), 0.0, 1.0)
	if on and not _rig_voice.playing:
		_rig_voice.play()
	elif not on and _rig_voice.playing:
		_rig_voice.stop()
	_rig_voice.volume_db = volume + (worn_db if worn_view else 0.0)
	_rig_voice.pitch_scale = pitch


## How much higher the boots hum at the most speed a slope gives.
var slope_hum := 0.35
## How loud the wings' jet hover is (dB), under a jetpack's roar.
var wing_jet_db := -9.0
## And how loud a wing boost is (dB).
var wing_boost_db := -5.0
## How long the wings' jet flame is drawn, times its own length: in a boost,
## and in a soar with the boost tank dry (a hover or launch burns at 1). A
## boost lighting kicks it as a jetpack's does (`jet_kick`).
var wing_boost_flame := 1.5
var wing_soar_flame := 0.6
## How fast the flame grows and shrinks between those (a second).
var wing_flame_rate := 6.0
var _wing_flame := 1.0
var _was_wing_boosting := false


## The wings burning their boost tank (Shift held in a glide). A dry tank
## burns the first drop it regains, for one tick: that never counts.
func wing_boosting() -> bool:
	var f := actor.flight
	return f.is_gliding and f.is_boosting_fuel and f.fuel > 0.0 and not actor.is_dead


## Eases the wings' flame to what the jet is doing, and kicks it as a boost
## lights.
func _update_wing_flame(boosting: bool, soaring: bool, delta: float) -> void:
	_jet_kick_left = maxf(0.0, _jet_kick_left - delta)
	if boosting and not _was_wing_boosting:
		_jet_kick_left = jet_kick_time
	_was_wing_boosting = boosting
	var want := wing_boost_flame if boosting else (wing_soar_flame if soaring else 1.0)
	_wing_flame = move_toward(_wing_flame, want, wing_flame_rate * delta)


func _stretch_wing_flame(flame: Node3D) -> void:
	var kick := lerpf(1.0, jet_kick, _jet_kick_left / maxf(jet_kick_time, 0.01))
	var stretch := _wing_flame * kick * (1.0 + jet_flicker * sin(Time.get_ticks_msec() * 0.045))
	var wide := lerpf(1.0, sqrt(stretch), 0.5)
	flame.basis = Basis.from_scale(Vector3(wide, stretch, wide))


## Puts `voice` on the rig's player if it is not already its sound.
func _voice_stream(voice: String) -> void:
	if _rig_voice == null or _rig_voice.get_meta("voice", "") == voice:
		return
	var stream := Sfx.get_stream(voice)
	if stream == null:
		return
	var was := _rig_voice.playing
	_rig_voice.stream = stream
	_rig_voice.set_meta("voice", voice)
	if was:
		_rig_voice.play()


## How the air is treating the wings, for their pose and the arms': how far
## past the glide's speed, how stalled and how loaded the glide is, and the
## wingtip vapor that shows the fast and hard parts.
func _update_wing_air(gliding: bool, delta: float) -> void:
	var f := actor.flight
	var air := Vector2(actor.velocity.x, actor.velocity.z).length()
	var top := f.glide_speed * (1.0 + f.glide_dive_gain)
	var fast := clampf((air - f.glide_speed) / maxf(top - f.glide_speed, 0.1), 0.0, 1.0) if gliding else 0.0
	var stalled := 1.0 if gliding and actor.glide_stalled() else 0.0
	# Load in g: a banked turn's, and a pull-up with speed to spare.
	var pull := maxf(0.0, -actor.glide_trim()) if gliding else 0.0
	var spare := clampf((air - f.glide_speed * f.glide_stall) / maxf(f.glide_speed * 0.5, 0.1), 0.0, 1.0)
	var g := 1.0 / cos(minf(absf(_bank), 1.2)) + pull * spare if gliding else 1.0
	var follow := 1.0 - exp(-bank_follow * delta)
	_wing_fast = lerpf(_wing_fast, fast, follow)
	_wing_stall = lerpf(_wing_stall, stalled, follow)
	_wing_load = lerpf(_wing_load, clampf(g - 1.0, 0.0, 1.0), follow)
	# Flying near straight down or straight up tucks them in (Caleb's ask,
	# the Falcon's: in for speed diving or climbing), eased in by how steep.
	var v := actor.velocity
	var level := Vector2(v.x, v.z).length()
	var steep := 0.0
	if gliding and v.length() > wing_tuck_speed:
		steep = smoothstep(wing_tuck_steep.x, wing_tuck_steep.y, rad_to_deg(atan2(absf(v.y), level)))
	# A boost sweeps them back in a V while its thrust lasts.
	var boost := 1.0 if gliding and actor.air_dash_left > 0.0 else 0.0
	# A hard turn spreads them again to carry its load: fast through a
	# banked turn, the wings stay out and the body banks on them.
	var carry := 1.0 - smoothstep(0.0, 0.4, _wing_load)
	# A deep stoop draws them in as it steepens, and they snap open out of it.
	_wing_tuck = lerpf(_wing_tuck, maxf(maxf(steep * carry, boost), stoop_tuck * actor.stoop), 1.0 - exp(-wing_tuck_rate * delta))
	# The arms reach out under the wings only to steer them (Caleb: the
	# Falcon does not hold them out all the time): into a turn, a pull, a
	# flare or a stall; a steady glide rests them.
	var steer := clampf(maxf(maxf(absf(_lead_turn) * 1.5, absf(_bank) / maxf(max_bank, 0.1) * 2.0),
			maxf(pull * 1.5, maxf(_flare, stalled))), 0.0, 1.0) if gliding else 0.0
	_glide_steer = move_toward(_glide_steer, steer, glide_steer_rate * delta)
	var streaming := gliding and (air > vapor_speed or g > vapor_g)
	if _vapor == null and streaming and _vapor_allowed():
		_vapor = _Vapor.new()
		_vapor.top_level = true
		add_child(_vapor)
	if _vapor != null:
		var tips: Array[Vector3] = []
		for side: float in [-1.0, 1.0]:
			var tip := RigModel.wing_tip(_rig_back, side)
			if tip != null:
				tips.append(tip.global_position)
		if not streaming:
			tips.clear()
		_vapor.step(tips, delta, vapor_life, vapor_length, vapor_width, vapor_alpha, vapor_clear)


## For the first-person camera's flight motion (`PlayerController`): the
## wings' bank (radians, positive in a left turn, while the glide pose is
## on), the skate's carve (the same way round), the skate's stride (radians
## round, NAN when not skating) and how hard a jetpack boost is pushing
## (0..1, more as it lights).
func flight_bank() -> float:
	var lead := lead_bank * _lead_turn * _lead_w
	return (_bank + lead) * smoothstep(0.0, 1.0, _glide) * (1.0 - smoothstep(0.0, 1.0, _boost))


## The skeleton the body is posed on (the flight hologram draws from it,
## `FlightHolo`), or null.
func bones() -> Skeleton3D:
	return _skeleton


## What the flight hologram copies besides the body's one-piece mesh: the
## nodes holding the rig's parts and the helmet.
func holo_pieces() -> Array:
	var pieces: Array = _rig_holders.duplicate()
	if _helmet_model != null and is_instance_valid(_helmet_model):
		pieces.append(_helmet_model)
	return pieces


## The lit flames for the flight hologram (`FlightHolo`), world points: each
## from its nozzle along its blast.
func rig_marks() -> Array:
	var marks := []
	for flame: Node3D in _flames:
		if is_instance_valid(flame) and flame.is_visible_in_tree():
			var blast := flame.global_basis * Vector3.DOWN * 0.35
			marks.append([flame.global_position, flame.global_position + blast])
	return marks


## For the first-person camera's lean in turns: how far the upright flying
## body (a hover, the boots' flight or a skate, not a glide) leans to the
## left (radians, negative to the right), with the turn the pilot is asking
## for on top (`_lead_turn`), so the view leans into a turn as the body does.
func flight_lean() -> float:
	var upright := 1.0 - smoothstep(0.0, 1.0, maxf(_glide, _boost))
	return (-_tilt.x + lead_lean * _lead_turn * _lead_w) * upright


func skate_carve() -> float:
	return _skate_carve if actor.flight.is_skating else 0.0


func stride_phase() -> float:
	return _stride if actor.flight.is_skating else NAN


func boost_push() -> float:
	if not actor.flight.is_boosting:
		return 0.0
	return clampf(0.5 + 0.5 * _jet_kick_left / maxf(jet_kick_time, 0.01), 0.0, 1.0)


## Wingtip vapor is a nicety: off on the Low and Lowest graphics.
static func _vapor_allowed() -> bool:
	var pick: Variant = GameSettings.value_of("graphics")
	return pick == null or (int(pick) != GameSettings.GRAPHICS_LOW and int(pick) != GameSettings.GRAPHICS_LOWEST)


## A fading streak behind each wingtip: the tips' last places, drawn as
## one ribbon mesh a frame facing the camera (one draw for both). View only.
class _Vapor extends MeshInstance3D:
	var _trails: Array = []
	var _mesh := ImmediateMesh.new()

	func _init() -> void:
		name = "WingVapor"
		mesh = _mesh
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		material_override = mat

	## Adds this frame's tip places (none while not streaming), ages the
	## rest out over `life` seconds, cuts each trail to `length` m and
	## redraws: `width` at the tip tapering to nothing, `alpha` at most,
	## fading by age, along the trail and within `clear` m of the camera.
	func step(tips: Array[Vector3], delta: float, life: float, length: float, width: float, alpha: float, clear: float) -> void:
		while _trails.size() < tips.size():
			_trails.append([])
		for trail: Array in _trails:
			for point: Array in trail:
				point[1] += delta
			while not trail.is_empty() and float(trail[0][1]) > life:
				trail.pop_front()
		for i in tips.size():
			(_trails[i] as Array).append([tips[i], 0.0])
		for trail: Array in _trails:
			var run := 0.0
			var j := trail.size() - 1
			while j > 0:
				run += (trail[j][0] as Vector3).distance_to(trail[j - 1][0])
				if run > length:
					break
				j -= 1
			for _cut in j:
				trail.pop_front()
		_mesh.clear_surfaces()
		var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
		var eye := camera.global_position if camera != null else Vector3.ZERO
		var drawn := false
		var last := Vector3.ZERO
		for trail: Array in _trails:
			if trail.size() < 2:
				continue
			if not drawn:
				_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
				drawn = true
			else:
				# A break between the two ribbons: degenerate corners from
				# the last one's end to this one's start, drawn clear.
				_mesh.surface_set_color(Color(1, 1, 1, 0))
				_mesh.surface_add_vertex(last)
				_mesh.surface_set_color(Color(1, 1, 1, 0))
				_mesh.surface_add_vertex(trail[0][0])
			var count := trail.size()
			for j in count:
				var at: Vector3 = trail[j][0]
				var next: Vector3 = trail[mini(j + 1, count - 1)][0]
				var prev: Vector3 = trail[maxi(j - 1, 0)][0]
				var along := (next - prev).normalized()
				# 0 at the tail, 1 at the tip.
				var share := float(j) / float(count - 1)
				var side := along.cross(eye - at).normalized() * width * share
				var age := 1.0 - float(trail[j][1]) / life
				var near := smoothstep(clear * 0.5, clear, at.distance_to(eye)) if camera != null else 1.0
				var shade := Color(1, 1, 1, alpha * age * age * share * near)
				_mesh.surface_set_color(shade)
				_mesh.surface_add_vertex(at - side)
				_mesh.surface_set_color(shade)
				_mesh.surface_add_vertex(at + side)
				last = at + side
		if drawn:
			_mesh.surface_end()


## Sets the whole model's attitude in the air, about the actor's middle.
## Gliding or boosting it lies flat along the way it flies (nose down in a
## dive, up in a climb), turned to face that way and banked into the turn.
## Hovering it leans the way it drifts. A sideways air dash barrel rolls it.
## All of it is read from velocity and the simulated actor, so remote
## players match.
## The arms and legs are posed by `_pose_glide`, last in the skeleton's order.
func _update_glide(delta: float) -> void:
	var alive := not actor.is_dead and actor.vehicle == null
	# A power dive lies along its line, head first, as a glide does.
	var diving := actor.special_kind == "dive" and actor.special_left > 0.0
	var flat := alive and (actor.flight.is_gliding or actor.flight.is_boosting or diving)
	_glide = move_toward(_glide, 1.0 if flat else 0.0, glide_blend * delta)
	_boost = move_toward(_boost, 1.0 if alive and actor.flight.is_boosting else 0.0, boost_ease * delta)
	# Out of a boost the body keeps flying the prone attitude, eased back to
	# upright by `_boost`, so the hover's lean takes over without a snap.
	var prone := alive and not actor.flight.is_gliding and _boost > 0.0
	var prone_w := smoothstep(0.0, 1.0, _boost)
	var flare := 0.0
	if alive and actor.flight.is_gliding and actor.velocity.y < 0.0:
		flare = 1.0 - smoothstep(flare_full, flare_height, actor.height_above_ground(flare_height + 0.5))
	elif not actor.flight.is_gliding and _glide > 0.0 and actor.is_on_floor():
		# Touched down: stay flared while the glide pose lets go.
		flare = _flare
	_flare = move_toward(_flare, flare, flare_rate * delta)

	var local := actor.global_basis.inverse() * actor.velocity
	var level := Vector3(local.x, 0.0, local.z)
	var speed := level.length()
	var dir := level / speed if speed > 0.5 else Vector3.FORWARD
	var tilt := Vector3.ZERO
	var face := 0.0
	var bank := 0.0
	if flat or prone:
		var path := atan2(actor.velocity.y, maxf(speed, 0.5)) if actor.velocity.length() > 1.0 else 0.0
		var lie := lerpf(glide_pitch, flare_pitch, smoothstep(0.0, 1.0, _flare))
		if not actor.flight.is_gliding:
			# A jetpack boost speeds you up into a prone, head-first pose:
			# leaning in as it sets off, flat out at full boost speed.
			var gained := clampf(speed / maxf(actor.flight.boost_speed, 1.0), 0.0, 1.0)
			lie = lerpf(boost_start_lean, PI / 2.0, smoothstep(0.0, 1.0, gained))
		if speed <= 0.5:
			dir = Vector3.FORWARD
		tilt = dir * clampf(lie - path, 0.0, PI * 0.95)
		face = Locomotion.heading(dir)
		bank = _turn_bank(speed, delta)
		if not actor.flight.is_gliding:
			# A boost: between the hover's lean (or none) and flat out.
			var upright := Vector3.ZERO
			if actor.flight.is_hovering and not actor.flight.is_boosting and not actor.flight.is_boots():
				upright = _jet_lean()
			tilt = upright.lerp(tilt, prone_w)
			face *= prone_w
			bank *= prone_w
	else:
		# Flying forward on boots, the whole body banks into the turn too.
		var hero := smoothstep(0.0, 1.0, _boot_w) * _boot_hero if alive and is_airborne() and not actor.flight.is_skating else 0.0
		if hero > 0.01:
			bank = _turn_bank(speed, delta) * flight_body.hero_bank * hero
		else:
			_has_heading = false
		if alive and actor.flight.is_hovering and not actor.flight.is_boots():
			tilt = _jet_lean()
		elif alive and actor.flight.is_skating:
			tilt = _skate_tilt(speed, delta)
		elif _run_out:
			# Down out of a glide at speed: lean back against the skid.
			tilt = -dir * run_out_lean * clampf((speed - run_out_speed) / run_out_speed, 0.0, 1.0)
		elif alive and _boot_w > 0.0 and is_airborne():
			tilt = _boot_tilt() * smoothstep(0.0, 1.0, _boot_w)
		elif alive and _air > 0.0 and is_airborne():
			# A running jump leans into it, and rights itself for the landing.
			# (A person's leap has its lean in its pose, `Locomotion._air_pose`.)
			tilt = Vector3.ZERO if locomotion != null and locomotion.knows_jump() else dir * leap_lean * clampf(speed / leap_lean_speed, 0.0, 1.0) * (1.0 - _air_fall)
	_run_out_left = maxf(0.0, _run_out_left - delta)
	var running_on := actor.cmd.move.length() > 0.1 and speed <= actor.sprint_speed + 0.5
	_run_out = _run_out and alive and speed > run_out_speed * 0.5 and actor.is_on_floor() \
			and _run_out_left > 0.0 and not running_on
	if locomotion != null:
		locomotion.skid = _run_out
	# The actor turns with the view, and this model is its child. While the
	# body is laid out in flight, a look round must not drag it round with
	# the camera and then let it swing back: undo the view's turn first, so
	# the attitude eases only toward the way the body really flies.
	var yaw := actor.global_rotation.y
	_update_lead(flat, face, wrapf(yaw - _last_yaw, -PI, PI), delta)
	if _glide > 0.0 or _boost > 0.0:
		var turned := wrapf(yaw - _last_yaw, -PI, PI)
		_face -= turned
		_tilt = _tilt.rotated(Vector3.UP, -turned)
	_last_yaw = yaw
	var follow := 1.0 - exp(-attitude_follow * delta)
	_tilt = _tilt.lerp(tilt, follow)
	_face = lerp_angle(wrapf(_face, -PI, PI), face, follow)
	_bank = lerpf(_bank, bank, 1.0 - exp(-bank_follow * delta))
	var lead_tilt := Vector3.ZERO
	var lead_banked := 0.0
	if _lead_w > 0.0:
		var level_reach := Vector3(_lead_reach.x, 0.0, _lead_reach.z)
		var flat_w := smoothstep(0.0, 1.0, maxf(_glide, _boost))
		lead_tilt = (level_reach * lead_lean * (1.0 - flat_w)
				+ Vector3.LEFT * _lead_turn * lead_lean * (1.0 if actor.flight.is_skating else 0.0)) * _lead_w
		lead_banked = lead_bank * _lead_turn * _lead_w * flat_w
	# Free look in a glide: the body twists round its own length to face the
	# view, so looking behind lays it on its back (a backstroke) while the
	# wings fly on, and a sidearm aims back past the feet.
	var look_roll := 0.0
	if flat and actor.flight.is_gliding and actor.cmd.free_look:
		var off := wrapf(face, -PI, PI)
		look_roll = -signf(off) * smoothstep(look_roll_start, look_roll_full, absf(off)) * PI
	_look_roll = lerp_angle(_look_roll, look_roll, 1.0 - exp(-bank_follow * delta))
	# A sideways air dash: one full roll over the dash; then the body rights
	# itself the short way round.
	if flat and actor.air_dash_left > 0.0 and absf(actor.air_dash_side) > 0.5:
		_twist += signf(actor.air_dash_side) * TAU / maxf(actor.flight.air_dash_time, 0.05) * delta
	else:
		_twist = wrapf(_twist, -PI, PI)
		_twist = move_toward(_twist, 0.0, twist_speed * delta)

	# A kick off a skate spins the body once round, eased at both ends.
	var spin := 0.0
	if _spin_left > 0.0:
		_spin_left = maxf(0.0, _spin_left - delta)
		spin = _spin_dir * TAU * smoothstep(0.0, 1.0, 1.0 - _spin_left / maxf(kick_spin_time, 0.01))
	var shown := _tilt + lead_tilt
	var angle := shown.length()
	var tip := Basis(Vector3.UP.cross(shown / angle).normalized(), angle) if angle > 0.001 else Basis.IDENTITY
	# A positive bank or twist rolls to the right: right side down.
	var turn := tip * Basis(Vector3.UP, _face - _bank - lead_banked + _twist + _look_roll + spin)
	_body_turn = turn
	var pivot := Vector3(0, glide_pivot, 0)
	var attitude := Transform3D(turn * Basis(Vector3.UP, PI), pivot - turn * pivot + Vector3(0.0, flight_body.bob(), 0.0))
	var seated: Variant = ride_frame()
	if seated != null and locomotion != null and locomotion.ride_weight > 0.0:
		attitude = attitude.interpolate_with(seated, smoothstep(0.0, 1.0, locomotion.ride_weight))
	# Setting the root dirties every piece of gear, even at rest.
	if transform != attitude:
		transform = attitude
	_update_boarding(delta)


## The bank (radians, positive in a left turn) for the turn being flown at
## `speed`: the real one, tan = v * w / g, from how fast the heading swings.
func _turn_bank(speed: float, delta: float) -> float:
	var heading := atan2(-actor.velocity.x, -actor.velocity.z)
	var bank := 0.0
	if _has_heading and speed > 2.0 and delta > 0.0:
		var rate := wrapf(heading - _last_heading, -PI, PI) / delta
		bank = clampf(atan(speed * rate / 9.8), -max_bank, max_bank)
	_last_heading = heading
	_has_heading = speed > 2.0
	return bank


## The back arches with the flight (`FlightBody.arch`), spread over the
## spine's bones so it bends rather than hinging, before anything is aimed
## from it: the limbs are laid in the body's frame after, so they keep their
## lines while the chest lifts.
func _pose_arch() -> void:
	if _spine_bones.is_empty() or actor.is_dead or actor.vehicle != null:
		return
	var flat := smoothstep(0.0, 1.0, _limb_glide()) * lerpf(1.0, boost_arch, smoothstep(0.0, 1.0, _boost))
	var diving := 1.0 if actor.special_kind == "dive" and actor.special_left > 0.0 else 0.0
	var dive := maxf(smoothstep(0.0, 1.0, _wing_fast), diving)
	var hero := smoothstep(0.0, 1.0, _boot_w) * _boot_hero
	var hang := smoothstep(0.0, 1.0, _air_hang) * smoothstep(0.0, 1.0, _air)
	var free := 1.0 - smoothstep(0.0, 1.0, _flight_hold)
	var bend := flight_body.arch(flat, dive, hero, hang, free)
	if absf(bend) < 0.0005:
		return
	var to_skeleton := _skeleton.basis.orthonormalized().inverse() * _model_basis_inverse() * Basis(Vector3.UP, PI)
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	var share := bend / _spine_bones.size()
	for bone in _spine_bones:
		var pose := _skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(right, share) * pose.basis
		_skeleton.set_bone_global_pose(bone, pose)


## Getting on and off (view only). The actor is put on its seat, or off
## beside the vehicle, at once; the body follows over `board_time` (on) or
## `unboard_time` (off): it starts where the actor just was and moves across
## with a hop over the seat (`board_hop`), while the riding pose eases in or
## out at the same pace, so a leg swings over. The same body every view
## sees: first person rides on the posed head. Only at a walk
## (`board_max_speed`) and over a short step: a bail-out off a fast bike, or
## a seat taken far off (a teleport, a reclaimed body), is left instant.
## `boarding` is the share of it left (1 to 0, 0 when not), for sound.
var board_time := 0.42
var unboard_time := 0.32
var board_hop := 0.28
var board_max_speed := 4.0
var board_max_step := 4.0
var boarding := 0.0
var _board_on: Node3D
var _board_from := Vector3.ZERO
var _board_mounting := false
var _board_left := 0.0
var _board_total := 0.0
var _board_was: Node3D
var _board_last := Vector3.INF
var _board_rate := 0.0


func _update_boarding(delta: float) -> void:
	var on: Node3D = actor.vehicle if not actor.is_dead else null
	if on != null and not is_instance_valid(on):
		on = null
	var was: Node3D = _board_was if _board_was != null and is_instance_valid(_board_was) else null
	if on != was:
		_board_left = 0.0
		var by: Node3D = on if on != null else was
		var slow := by != null and absf(float(by.get("speed"))) < board_max_speed
		var near := _board_last != Vector3.INF and _board_last.distance_to(actor.global_position) < board_max_step
		if slow and near and (on == null) != (was == null) and not actor.is_dead:
			_board_on = by
			_board_mounting = on != null
			# Getting on, the start is kept on the vehicle (it may roll);
			# getting off, in the world.
			_board_from = by.global_transform.affine_inverse() * _board_last if _board_mounting else _board_last
			_board_total = board_time if _board_mounting else unboard_time
			_board_left = _board_total
			if locomotion != null:
				if _board_rate == 0.0:
					_board_rate = locomotion.ride_rate
				locomotion.ride_rate = 1.0 / _board_total
	_board_was = on
	_board_last = actor.global_position
	if _board_left <= 0.0 or _board_on == null or not is_instance_valid(_board_on):
		_board_left = 0.0
		boarding = 0.0
		if _board_rate > 0.0 and locomotion != null:
			locomotion.ride_rate = _board_rate
		return
	_board_left = maxf(0.0, _board_left - delta)
	var left := _board_left / maxf(_board_total, 0.01)
	boarding = left
	var from: Vector3 = _board_on.global_transform * _board_from if _board_mounting else _board_from
	var offset := (from - actor.global_position) * smoothstep(0.0, 1.0, left) + Vector3.UP * board_hop * sin(PI * left)
	var parent := get_parent() as Node3D
	if parent != null:
		transform.origin += parent.global_basis.inverse() * offset


## Tells the legs' riding pose what is being ridden and what the hands may do:
## the left hand always takes its grip, the right one only while nothing is
## in it (holster with Z to ride with both hands). The head turns to the aim.
func _update_ride() -> void:
	var vehicle: Node3D = actor.vehicle if not actor.is_dead else null
	# A passenger's pose is fitted to the pillion seat, the rider's to the vehicle.
	locomotion.ride = vehicle.call("ride_anchor", actor) if vehicle != null else null
	if arm:
		arm.ride_grip = locomotion.grip_hold()
	if vehicle == null:
		_lurch_count = -1
		_lurch_left = 0.0
		locomotion.ride_lurch = 0.0
		return
	# A crash pitches the body the way it threw them: on over the bars from
	# a head-on hit, then back upright.
	var crashes := int(vehicle.get("crash_count"))
	if crashes != _lurch_count:
		var first := _lurch_count < 0
		_lurch_count = crashes
		if not first:
			var ahead := -(vehicle as Node3D).global_basis.z
			var thrown := -(vehicle.get("crash_dir") as Vector3).dot(ahead)
			_lurch_size = crash_lurch * float(vehicle.get("crash_strength")) * clampf(thrown + 0.3, -0.5, 1.0)
			_lurch_left = crash_lurch_time
	_lurch_left = maxf(0.0, _lurch_left - get_process_delta_time())
	locomotion.ride_lurch = _lurch_size * sin(PI * (1.0 - _lurch_left / crash_lurch_time)) if _lurch_left > 0.0 else 0.0
	# Stopped on a bike, the rider puts a foot down (not a passenger).
	var stopped: bool = absf(float(vehicle.get("speed"))) < foot_down_speed and str(vehicle.get("model")) in ["bike", "hoverbike"] \
			and locomotion.ride == vehicle and float(vehicle.get("airborne_time")) <= 0.0
	locomotion.ride_foot_down = move_toward(locomotion.ride_foot_down, 1.0 if stopped else 0.0,
			foot_down_rate * get_process_delta_time())
	# A gun on its own mount is held by its bars, like handlebars.
	var on_mount := _in_hand != null and _in_hand.visual == null and _in_hand.has_meta("mounted")
	var free := (_in_hand == null or on_mount) and _plan.is_empty() and not phone_busy()
	locomotion.ride_hands = Vector2(1.0, 1.0 if free else 0.0)
	# A gun in hand is held out toward the aim, where it would be on foot.
	var gun := _in_hand as Gun if not on_mount else null
	locomotion.ride_gun_wrist = null
	if gun != null and _plan.is_empty():
		var aim := Basis(Vector3.RIGHT, actor.cmd.pitch)
		locomotion.ride_gun_wrist = actor.global_transform * (Actor.HAND_REST + aim * ride_gun_wrist)
	locomotion.ride_turn = clampf(wrapf(actor.global_rotation.y - vehicle.global_rotation.y
			- float(vehicle.call("seat_turn", actor)), -PI, PI), -ride_head_turn, ride_head_turn)


## Where the model goes while riding, in the actor's frame: facing along the
## vehicle rather than the aim, and tipped with the bike's lean and pitch
## about its wheels. Null on foot. The vehicle carries the actor at its
## `seat_offset`, so that is where the model's feet start from.
func ride_frame() -> Variant:
	# A vehicle packed or freed just after the ride can still be the one the
	# pose is easing off: checked before it reaches a typed variable.
	var ride_on: Variant = locomotion.get("_ride_on") if locomotion else null
	if ride_on == null or not is_instance_valid(ride_on) or not (ride_on as Node3D).is_inside_tree():
		return null
	var vehicle := ride_on as Node3D
	var model := vehicle.get_node_or_null("Model") as Node3D
	var frame: Transform3D = model.global_transform if model else vehicle.global_transform
	var offset: Vector3 = vehicle.get("seat_offset")
	return actor.global_transform.affine_inverse() * frame * Transform3D(Basis(Vector3.UP, PI), offset)


func _setup_glide_pose(skeleton: Skeleton3D, def: Dictionary) -> void:
	var arm_bones := {"L": ["UpperArm.L", "LowerArm.L", "Wrist.L"], "R": ["UpperArm.R", "LowerArm.R", "Wrist.R"]}
	for side: String in ["L", "R"]:
		var chain: Array = def.get("off_arm" if side == "L" else "arm", arm_bones[side])
		_glide_arms.append(_bone_chain(skeleton, chain, -1.0 if side == "L" else 1.0))
	var feet: Array = def.get("feet", [])
	for i in feet.size():
		var foot := String(feet[i])
		var suffix := foot.get_slice(".", 1)
		_glide_legs.append(_bone_chain(skeleton, ["UpperLeg." + suffix, "LowerLeg." + suffix, foot], -1.0 if i == 0 else 1.0))
	_glide_neck = skeleton.find_bone(def.get("neck", ""))
	for bone_name: String in def.get("spine", []):
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			_spine_bones.append(bone)
	var hook := WeaponArm.Hook.new()
	hook.name = "GlidePose"
	hook.run = _pose_glide
	skeleton.add_child(hook)


## Adds the joint limits after every other hook, for a rig `JointLimits`
## knows (a skin may name one with "joint_limits", or "" for none).
func _add_joint_limits(skeleton: Skeleton3D, def: Dictionary) -> void:
	var rig: String = def.get("joint_limits", "auto")
	if rig == "":
		return
	var limits := JointLimits.new()
	limits.name = "JointLimits"
	if not limits.setup(skeleton, "" if rig == "auto" else rig):
		limits.free()
		return
	skeleton.add_child(limits)
	joint_limits = limits
	limits.on_hand_eased = _rehold
	limits.haft_way = _haft_way
	limits.rig_depth = _rig_depth


## [bones..., side] for a limb, or [] if the skeleton lacks any of them.
func _bone_chain(skeleton: Skeleton3D, names: Array, side: float) -> Array:
	var out := []
	for bone_name: String in names:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			return []
		out.append(bone)
	out.append(side)
	return out


## Straightens the limbs into the flying pose, blended by how far into it
## the body is. Runs after the animation, the legs and the weapon arm.
func _pose_glide() -> void:
	if _skeleton == null:
		return
	_pose_arch()
	_pose_spine()
	_pose_air()
	_pose_flat()
	# Before the lead and the takeoff, which swing the gun arm too (by
	# `lead_armed`), so it still leads a turn holding the gun.
	_pose_side_hold()
	_pose_lead_arms()
	_pose_takeoff()
	# The flight's arm poses are set whole, clear of the rig on the back:
	# the collarbones go back to the clip's under them, before the limbs
	# are kept clear of the rig.
	if arm != null and arm.get("girdle") != null:
		arm.girdle.release(_flight_arm_share())
	if rig_clear_on:
		_keep_clear_of_rig()
	else:
		_keep_rig([])
	if _side_w > 0.001 and arm != null:
		# The arm has gone where the flight or the seat put it: the gun
		# goes with the hand, never left where the arm's own hold was.
		arm.hold_weapon()


## The gun hand holds the gun lowered at its side (`side_hold`): the arm
## down along the body, the forearm a little forward, the gun's muzzle down
## and ahead, gripped in the fist. After the flight's own arm poses, so it
## is the same however the flight or the seat set the arms; the lead into a
## turn and a takeoff still swing it a little after.
func _pose_side_hold() -> void:
	if _side_w <= 0.001 or arm == null or _glide_arms.size() < 2 or (_glide_arms[1] as Array).is_empty():
		return
	var limb: Array = _glide_arms[1]
	var side: float = limb[3]
	var riding := actor.vehicle != null
	var upper := ride_side_upper if riding else side_upper
	var fore := ride_side_fore if riding else side_fore
	var to_skeleton := _skeleton.basis.orthonormalized().inverse() * _model_basis_inverse() * Basis(Vector3.UP, PI)
	_aim_bone(limb[0], limb[1], to_skeleton * Vector3(upper.x * side, upper.y, upper.z), _side_w)
	_aim_bone(limb[1], limb[2], to_skeleton * Vector3(fore.x * side, fore.y, fore.z), _side_w)
	# Skating no flight pose holds the off arm: it rides out for balance.
	var off: Array = _glide_arms[0]
	var skate := _side_w * _skate_share() if not riding else 0.0
	if skate > 0.001 and not off.is_empty():
		var held: Vector3 = SKATE_STYLES[skate_style][5] if SKATE_STYLES.has(skate_style) else skate_off_arm
		var out := Vector3(held.x * float(off[3]), held.y, held.z)
		_aim_bone(off[0], off[1], to_skeleton * out, skate)
		_aim_bone(off[1], off[2], to_skeleton * out, skate)
	var turn := ride_side_turn if riding else side_turn
	# The body's frame in the world: the skin faces half round from it.
	var body := global_basis.orthonormalized() * Basis(Vector3.UP, PI)
	arm.hold_side(body * ActionPose.turn_basis(turn), _side_w)


## The flat flying pose of `_pose_glide`, while the glide or a boost has it.
func _pose_flat() -> void:
	if _glide <= 0.0:
		return
	var w := smoothstep(0.0, 1.0, _limb_glide())

	# From the body's own frame (before the tip) to the skeleton's.
	# The skin faces the model's way, turned half round from the actor.
	var to_skeleton := _skeleton.basis.orthonormalized().inverse() * _model_basis_inverse() * Basis(Vector3.UP, PI)
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	# How far over onto the back free look has rolled the body.
	var back := smoothstep(0.35, 0.9, absf(_look_roll) / PI)
	# A power dive folds the arms in with the wings.
	var diving := 1.0 if actor.special_kind == "dive" and actor.special_left > 0.0 else 0.0
	for k in _glide_arms.size():
		var limb: Array = _glide_arms[k]
		if limb.is_empty():
			continue
		var arm_dir := glide_arm.lerp(glide_steer_arm, smoothstep(0.0, 1.0, _glide_steer)).lerp(dive_arm, smoothstep(0.0, 1.0, maxf(_wing_tuck, diving))).lerp(stall_arm, _wing_stall) \
				.lerp(boost_arm, smoothstep(0.0, 1.0, _boost)).lerp(backstroke_arm, back)
		var wanted := to_skeleton * (Vector3(arm_dir.x * limb[3], arm_dir.y, arm_dir.z) + _limb_sway(sway_arms) + flight_body.arm_offset(k))
		# Shooting or aiming, the arms keep their hold on the weapon.
		var arm_w := w * (1.0 - smoothstep(0.0, 1.0, _flight_hold))
		_aim_bone(limb[0], limb[1], wanted, arm_w)
		_aim_bone(limb[1], limb[2], wanted, arm_w)
	for k in _glide_legs.size():
		var limb: Array = _glide_legs[k]
		if not limb.is_empty():
			var leg := glide_leg.lerp(boost_leg, smoothstep(0.0, 1.0, _boost)).lerp(backstroke_leg, back)
			_pose_leg(limb, to_skeleton * (Vector3(leg.x * limb[3], leg.y, leg.z) + _limb_sway(sway_legs) + _leg_lead()
					+ flight_body.leg_offset(k)), right, w)
	_tip_head((to_skeleton * Vector3.RIGHT).normalized(), lerpf(glide_look, backstroke_look, back) * w)


## What the pilot is asking for (`lead_rate`), read from the command so a
## remote player's body leads the same way. `face` is where the flight path
## points from the view (radians, positive left), `turned` how far the view
## swung this frame.
func _update_lead(flat: bool, face: float, turned: float, delta: float) -> void:
	var f := actor.flight
	var alive := not actor.is_dead and actor.vehicle == null
	var flying := alive and f.enabled and is_airborne() \
			and (flat or f.is_hovering or f.is_skating or _boot_w > 0.0)
	var turn := 0.0
	var reach := Vector3.ZERO
	if flying:
		var cmd := actor.cmd
		if f.is_gliding:
			# A glide steers by the view: the body leads toward where it looks.
			if not cmd.free_look:
				turn = clampf(-wrapf(face, -PI, PI) / maxf(lead_turn_angle, 0.01), -1.0, 1.0)
			reach.y = clampf(-actor.glide_trim(), -1.0, 1.0)
		else:
			var rate := turned / delta if delta > 0.0 else 0.0
			var carve := cmd.move.x * 0.7 if f.is_skating else 0.0
			turn = clampf(rate / maxf(lead_turn_rate, 0.01) - carve, -1.0, 1.0)
			var climb := (1.0 if cmd.jump else 0.0) - (1.0 if cmd.descend else 0.0)
			reach = Vector3(cmd.move.x, climb, -cmd.move.y).limit_length(1.0)
	var follow := 1.0 - exp(-lead_rate * delta)
	_lead_turn = lerpf(_lead_turn, turn, follow)
	_lead_reach = _lead_reach.lerp(reach, follow)
	_lead_w = move_toward(_lead_w, 1.0 if flying else 0.0, air_blend * delta)


## A vector in the flight's heading frame (level, facing the way the body
## flies: x right, y up, z back), turned into the body's own frame before
## the tip, as limb directions are given.
func _heading_to_body(v: Vector3) -> Vector3:
	return _body_turn.inverse() * (Basis(Vector3.UP, _face) * v)


## The arms and hands lead (`lead_arm_roll`): laid over whatever pose the
## arms have, the inside arm drops and the outside one lifts into a turn,
## the arms reach where the stick points (pressing down to climb), a glide's
## sweep back to dive and forward to pull up, and the hands tip like
## ailerons and flex with the climb.
func _pose_lead_arms() -> void:
	var w := smoothstep(0.0, 1.0, _lead_w) * (1.0 - smoothstep(0.0, 1.0, _flight_hold)) * _limb_lead()
	# A weapon in hand keeps the arms closer to its hold.
	if _in_hand != null:
		w *= lead_armed
	if w <= 0.001:
		return
	var to_skeleton := _skeleton.basis.orthonormalized().inverse() * _model_basis_inverse() * Basis(Vector3.UP, PI)
	var g := smoothstep(0.0, 1.0, _limb_glide())
	var level := Vector3(_lead_reach.x, 0.0, _lead_reach.z)
	for limb: Array in _glide_arms:
		if limb.is_empty():
			continue
		var side: float = limb[3]
		var off := Vector3(0.0, lead_arm_roll * _lead_turn * side, 0.0)
		off += (level - Vector3(0.0, _lead_reach.y, 0.0)) * lead_reach * (1.0 - g)
		off += Vector3(0.0, 0.0, -_lead_reach.y * lead_sweep * g)
		var push := to_skeleton * _heading_to_body(off)
		var upper := _skeleton.get_bone_global_pose(limb[0]).origin
		var elbow := _skeleton.get_bone_global_pose(limb[1]).origin
		_aim_bone(limb[0], limb[1], (elbow - upper).normalized() + push, w)
		elbow = _skeleton.get_bone_global_pose(limb[1]).origin
		var hand := _skeleton.get_bone_global_pose(limb[2])
		_aim_bone(limb[1], limb[2], (hand.origin - elbow).normalized() + push, w)
		hand = _skeleton.get_bone_global_pose(limb[2])
		var fore := (hand.origin - _skeleton.get_bone_global_pose(limb[1]).origin)
		if fore.length_squared() < 0.000001:
			continue
		var bend_axis := (to_skeleton * _heading_to_body(Vector3.RIGHT)).normalized()
		hand.basis = Basis(fore.normalized(), lead_hand * _lead_turn * side * w) \
				* Basis(bend_axis, lead_hand_flex * _lead_reach.y * w) * hand.basis
		_skeleton.set_bone_global_pose(limb[2], hand)


## The legs swing against the arms' reach to balance (`lead_legs`), body
## frame as `_limb_sway`.
func _leg_lead() -> Vector3:
	if _lead_w <= 0.0:
		return Vector3.ZERO
	return _heading_to_body(-Vector3(_lead_reach.x, 0.0, _lead_reach.z) * lead_legs * _lead_w * lead_powered)


## How much of the lead the limbs take: all of it in a glide, `lead_powered`
## of it on thrust.
func _limb_lead() -> float:
	return lerpf(lead_powered, 1.0, smoothstep(0.0, 1.0, _limb_glide()) * (1.0 - smoothstep(0.0, 1.0, _boost)))


# --- Limbs clear of the rig ------------------------------------------------------

## What each rig part a limb must stay out of is: the pack on the back as a
## box, each spread wing as a thin plate of its own outline, and a boot's
## heel thruster as a box only the other leg is kept out of, and only in
## the air off a skate (`_boots_clear`): on the ground a stride swings each
## leg past the other's heel, and pushing it off every step knocked the
## boots off each other (Caleb's report). World frame,
## posed as the skeleton is this frame (read inside the pose pass, before
## anything hung on a bone has followed it).
var _rig_boxes := {}
## The takeoff running (1 at liftoff down to 0, `rig_takeoff_time`), and
## which rig's.
var _takeoff := 0.0
var _takeoff_kind := ""
var _flew_last := false
## The whole body in flight: the arch, the float, the wind and the brake
## (`FlightBody`), each body on its own beat.
var flight_body := FlightBody.new(float(get_instance_id() % 997))


func _rig_shapes() -> Array:
	var out := []
	if _skeleton == null:
		return out
	var frame := _skeleton.global_transform
	for holder in _rig_holders:
		var attach := holder as BoneAttachment3D
		if attach == null or not is_instance_valid(attach):
			continue
		var bone := attach.get_bone_idx()
		if bone < 0:
			continue
		var posed := frame * _skeleton.get_bone_global_pose(bone) * attach.global_transform.affine_inverse()
		var part := _rig_part_in(attach)
		if part == null:
			continue
		var leg := -1
		if part.name.begins_with("Boot"):
			leg = 0 if part.name == "BootL" else 1
			var heel := part.get_node_or_null("Heel") as Node3D
			if heel != null and _boots_clear():
				out.append({"kind": "box", "xf": posed * heel.global_transform, "box": _rig_box(heel), "own": leg})
			continue
		out.append({"kind": "box", "xf": posed * part.global_transform, "box": _rig_box(part), "own": -1})
		for wing_name: String in ["WingL", "WingR"]:
			var hinge := part.get_node_or_null(wing_name) as Node3D
			if hinge != null and hinge.visible:
				for arm: Array in RigModel.wing_spans(hinge):
					out.append({"kind": "wing", "xf": posed * (arm[0] as Node3D).global_transform, "side": -1.0 if wing_name == "WingL" else 1.0,
							"own": -1, "from": arm[1], "to": arm[2], "lead": arm[3], "trail": Vector2(arm[4], arm[5])})
	return out


## Whether the legs are kept clear of each other's heel thrusters now: in
## the air, not skating or running on the ground.
func _boots_clear() -> bool:
	return not actor.is_on_floor() and not actor.flight.is_skating and not actor.flight.is_skimming


func _rig_part_in(attach: Node3D) -> Node3D:
	var holder := attach.get_node_or_null("Part")
	if holder == null or holder.get_child_count() == 0:
		return null
	return holder.get_child(0) as Node3D


## The box round a rig part's own pieces (its frame), leaving out what
## moves or is laid elsewhere: the wings, the generic straps and anything
## hung on a weapon rail. Worked out once per part.
func _rig_box(part: Node3D) -> AABB:
	var key := part.get_instance_id()
	if _rig_boxes.has(key):
		return _rig_boxes[key]
	var box := AABB()
	var first := true
	var to_part := part.global_transform.affine_inverse()
	for node in part.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var skip := false
		var up: Node = mesh
		while up != null and up != part:
			# Flames and screens hang off markers: they are light, not the rig.
			if String(up.name) in ["WingL", "WingR", "DoorL", "DoorR", "Straps"] or up is Marker3D:
				skip = true
				break
			up = up.get_parent()
		if skip or mesh.mesh == null:
			continue
		var seen := (to_part * mesh.global_transform) * mesh.get_aabb()
		box = seen if first else box.merge(seen)
		first = false
	_rig_boxes[key] = box
	return box


## How far (world, metres) the point `at` must move to stand `clear` off
## the rig part `shape`, or zero if it already does. `root` is where the
## limb starts, and a plate is left toward its side.
static func rig_push(shape: Dictionary, at: Vector3, clear: float, root: Vector3) -> Vector3:
	var xf: Transform3D = shape.xf
	var local := xf.affine_inverse() * at
	if shape.kind == "box":
		var box: AABB = (shape.box as AABB).grow(clear)
		if not box.has_point(local):
			return Vector3.ZERO
		var best := Vector3.ZERO
		var least := INF
		for axis in 3:
			var low := local[axis] - box.position[axis]
			var high := box.end[axis] - local[axis]
			if low < least:
				least = low
				best = Vector3.ZERO
				best[axis] = -low
			if high < least:
				least = high
				best = Vector3.ZERO
				best[axis] = high
		return xf.basis * best
	# One arm of a wing as it is now (`RigModel.wing_spans`): out along its
	# side, with its blades behind it.
	var out := local.x * float(shape.side)
	if out < shape.from or out > shape.to:
		return Vector3.ZERO
	var trail: Vector2 = shape.trail
	if local.z < float(shape.lead) - clear or local.z > remap(out, shape.from, shape.to, trail.x, trail.y) + clear:
		return Vector3.ZERO
	var half := RigModel.WING_THICK * 0.5 + clear
	if absf(local.y) >= half:
		return Vector3.ZERO
	var toward := signf((xf.affine_inverse() * root).y)
	if toward == 0.0:
		toward = 1.0
	return xf.basis * Vector3(0.0, toward * half - local.y, 0.0)


## The points along a limb that are kept clear: [point, root], world.
func _limb_samples(limb: Array, arm: bool) -> PackedVector3Array:
	var frame := _skeleton.global_transform
	var root := frame * _skeleton.get_bone_global_pose(limb[0]).origin
	var elbow := frame * _skeleton.get_bone_global_pose(limb[1]).origin
	var hand := frame * _skeleton.get_bone_global_pose(limb[2]).origin
	var out := PackedVector3Array()
	for t: float in [0.5, 0.75, 1.0]:
		out.append(root.lerp(elbow, t))
	for t: float in [0.33, 0.66, 1.0]:
		out.append(elbow.lerp(hand, t))
	if arm and elbow.distance_squared_to(hand) > 0.0001:
		var along := (hand - elbow).normalized()
		out.append(hand + along * 0.08)
		out.append(hand + along * 0.16)
	return out


## The deepest any limb sinks into the rig this frame (metres), read
## after the pose. 0 when clear.
func rig_intrusion() -> float:
	if _skeleton == null:
		return 0.0
	var shapes := _rig_shapes()
	var worst := 0.0
	for limbs: Array in [_glide_arms, _glide_legs]:
		var arm := limbs == _glide_arms
		for i in limbs.size():
			var limb: Array = limbs[i]
			if limb.is_empty():
				continue
			var root := _skeleton.global_transform * _skeleton.get_bone_global_pose(limb[0]).origin
			var samples := _limb_samples(limb, arm)
			for k in samples.size():
				for shape: Dictionary in shapes:
					if shape.own >= 0 and (arm or shape.own == i):
						continue
					# What the limb's own thickness covers, less the air kept.
					var push := rig_push(shape, samples[k], (rig_clear_arm if arm else rig_clear_leg) - 0.02, root)
					if push.length() > worst:
						worst = push.length()
						rig_worst = "%s %d point %d in the %s" % ["arm" if arm else "leg", i, k, shape.kind]
	return worst


## Where `rig_intrusion` found the deepest, for a test to name.
var rig_worst := ""


func _keep_rig(shapes: Array) -> void:
	_rig_kept = shapes
	if joint_limits != null:
		joint_limits.rig_near = not shapes.is_empty()


## Turns any limb sunk into the rig out of it at its shoulder or hip, a
## few times over so a limb pushed off one part does not stay in another.
func _keep_clear_of_rig() -> void:
	_keep_rig([])
	if _rig_holders.is_empty() or not (is_airborne() or _lead_w > 0.0 or _glide > 0.0):
		return
	var shapes := _rig_shapes()
	_keep_rig(shapes)
	if shapes.is_empty():
		return
	var to_skeleton := _skeleton.global_transform.basis.inverse()
	for limbs: Array in [_glide_arms, _glide_legs]:
		var arm := limbs == _glide_arms
		var clear := rig_clear_arm if arm else rig_clear_leg
		for i in limbs.size():
			var limb: Array = limbs[i]
			if limb.is_empty():
				continue
			for pass_i in 4:
				var root := _skeleton.global_transform * _skeleton.get_bone_global_pose(limb[0]).origin
				var deepest := Vector3.ZERO
				var from := Vector3.ZERO
				for at in _limb_samples(limb, arm):
					if at.distance_to(root) < 0.1:
						continue
					for shape: Dictionary in shapes:
						if shape.own >= 0 and (arm or shape.own == i):
							continue
						var push := rig_push(shape, at, clear, root)
						if push.length_squared() > deepest.length_squared():
							deepest = push
							from = at
				if deepest == Vector3.ZERO:
					break
				var was := to_skeleton * (from - root)
				var now := to_skeleton * (from + deepest * 1.25 - root)
				if was.length_squared() < 0.000001 or now.length_squared() < 0.000001:
					break
				var axis := was.cross(now)
				if axis.length_squared() < 1e-12:
					break
				var angle := minf(was.angle_to(now), rig_clear_turn)
				var pose := _skeleton.get_bone_global_pose(limb[0])
				pose.basis = Basis(axis.normalized(), angle) * pose.basis
				_skeleton.set_bone_global_pose(limb[0], pose)


## Starts a rig's takeoff when its flight lights up off the ground (the
## jets or the boots firing, or the wings' launch) and runs it down.
func _update_takeoff(delta: float) -> void:
	var f := actor.flight
	var flying := f.enabled and not actor.is_dead and actor.vehicle == null \
			and (f.is_thrusting or f.is_hovering or f.is_gliding or f.is_boosting or f.is_skimming)
	var kind := RigModel.kind_for(_rig_id) if _rig_id != "" else ""
	if flying and not _flew_last and kind != "" and actor.airborne_time < (1.5 if kind == "wings" else 0.6):
		_takeoff = 1.0
		_takeoff_kind = kind
	elif delta > 0.0:
		var lasts: float = takeoff_poses.get(_takeoff_kind, {}).get("time", rig_takeoff_time)
		_takeoff = move_toward(_takeoff, 0.0, delta / maxf(lasts, 0.05))
	_flew_last = flying


## How far into its takeoff pose the body is: in fast, held, out as the
## flight pose takes over.
func takeoff_weight() -> float:
	if _takeoff <= 0.0:
		return 0.0
	var t := 1.0 - _takeoff
	return smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.55, 1.0, t))


## The rig's own takeoff pose (`takeoff_poses`), laid over the flight pose
## while `_takeoff` runs. The arms keep their hold on a weapon being aimed.
func _pose_takeoff() -> void:
	var w := takeoff_weight()
	if w <= 0.001 or not takeoff_poses.has(_takeoff_kind):
		return
	var pose: Dictionary = takeoff_poses[_takeoff_kind]
	var to_skeleton := _skeleton.basis.orthonormalized().inverse() * _model_basis_inverse() * Basis(Vector3.UP, PI)
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	# The first part of it gives at the knees, then the legs drive out.
	var drive := smoothstep(0.15, 0.5, 1.0 - _takeoff)
	var lean: float = pose.lean
	for bone in _spine_bones:
		var b := _skeleton.get_bone_global_pose(bone)
		b.basis = Basis(right, -lean * w / maxf(_spine_bones.size(), 1)) * b.basis
		_skeleton.set_bone_global_pose(bone, b)
	if _glide_neck >= 0:
		var n := _skeleton.get_bone_global_pose(_glide_neck)
		n.basis = Basis(right, float(pose.head) * w) * n.basis
		_skeleton.set_bone_global_pose(_glide_neck, n)
	for i in _glide_legs.size():
		var limb: Array = _glide_legs[i]
		if limb.is_empty():
			continue
		var at := mini(i, 1)
		var thigh: Vector3 = (pose.thigh as Array)[at]
		var shin: Vector3 = (pose.shin as Array)[at]
		# Driving out, a bent knee straightens toward the thigh's line.
		shin = shin.lerp(thigh, drive * 0.6)
		_pose_leg(limb, to_skeleton * Vector3(thigh.x * limb[3], thigh.y, thigh.z), right, w,
				to_skeleton * Vector3(shin.x * limb[3], shin.y, shin.z), float(pose.toes))
	var arm_w := w * (1.0 - smoothstep(0.0, 1.0, _flight_hold))
	if _in_hand != null:
		arm_w *= lead_armed
	if arm_w <= 0.001:
		return
	var arm: Vector3 = pose.arm
	for limb: Array in _glide_arms:
		if limb.is_empty():
			continue
		var wanted := to_skeleton * Vector3(arm.x * limb[3], arm.y, arm.z)
		_aim_bone(limb[0], limb[1], wanted, arm_w)
		_aim_bone(limb[1], limb[2], wanted, arm_w)


## The limbs' secondary motion (`sway_stiffness`): the pull of the body's
## changes of speed and heading on a spring, stepped in short slices so a
## long frame cannot throw it off.
func _update_sway(delta: float) -> void:
	var flying := is_airborne() and not actor.is_dead and actor.vehicle == null
	var want := Vector3.ZERO
	var rate := 0.0
	if flying and delta > 0.0:
		var accel := actor.global_basis.inverse() * ((actor.velocity - _vel_lag) * boot_accel_rate)
		want = (-accel / 9.8).limit_length(1.2)
		var flat := Vector2(actor.velocity.x, actor.velocity.z)
		var heading := atan2(-actor.velocity.x, -actor.velocity.z)
		if flat.length() > 2.0 and not is_nan(_sway_heading):
			rate = wrapf(heading - _sway_heading, -PI, PI) / delta
		_sway_heading = heading if flat.length() > 2.0 else NAN
	else:
		_sway_heading = NAN
	_turn_rate = lerpf(_turn_rate, rate, 1.0 - exp(-bank_follow * delta))
	var left := minf(delta, 0.25)
	while left > 0.0:
		var step := minf(left, 1.0 / 120.0)
		_sway_v += ((want - _sway) * sway_stiffness - _sway_v * sway_damping) * step
		_sway += _sway_v * step
		left -= step


## The limbs' swing this frame, in the body's own frame before the tip
## (as limb directions are given), `share` of the pull.
func _limb_sway(share: float) -> Vector3:
	return (_body_turn.inverse() * _sway) * share


## While the arms are free of a weapon in flat flight, the chest leads the
## turn being flown and sits back or forward against a change of speed.
## Runs first, so the limbs are aimed from where the chest has gone.
func _pose_spine() -> void:
	if _spine_bones.is_empty():
		return
	var free := 1.0 - smoothstep(0.0, 1.0, _flight_hold)
	var lead := smoothstep(0.0, 1.0, _lead_w)
	var w := maxf(maxf(smoothstep(0.0, 1.0, _limb_glide()), smoothstep(0.0, 1.0, _boot_w) * _boot_hero), lead) * free
	if w <= 0.001:
		return
	var to_skeleton := _skeleton.basis.orthonormalized().inverse() * _model_basis_inverse() * Basis(Vector3.UP, PI)
	var up := (to_skeleton * Vector3.UP).normalized()
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	var forward := (to_skeleton * Vector3.FORWARD).normalized()
	var g := smoothstep(0.0, 1.0, _limb_glide())
	# The chest leads: it turns into the turn asked for before the flight
	# swings round, bends into it, and leans with the stick or the trim.
	var twist := sway_twist * clampf(_turn_rate / maxf(sway_turn_full, 0.1), -1.0, 1.0) + lead_twist * _lead_turn * lead
	var pitch := sway_pitch * clampf((_body_turn.inverse() * _sway).z, -1.0, 1.0) \
			+ lead_crunch * (_lead_reach.z * (1.0 - g) + _lead_reach.y * g) * lead
	var roll := -lead_roll * _lead_turn * lead
	var share := w / _spine_bones.size()
	for bone in _spine_bones:
		var pose := _skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(up, twist * share) * Basis(right, pitch * share) * Basis(forward, roll * share) * pose.basis
		_skeleton.set_bone_global_pose(bone, pose)
	if _glide_neck >= 0 and lead > 0.001:
		# The head leads most: it looks into the turn and the climb first.
		var pose := _skeleton.get_bone_global_pose(_glide_neck)
		pose.basis = Basis(up, lead_head * _lead_turn * lead * free) \
				* Basis(right, lead_head_pitch * _lead_reach.y * lead * free) * pose.basis
		_skeleton.set_bone_global_pose(_glide_neck, pose)


## How far the arms and legs are in the flat flying pose: a flare for the
## landing gives them back to the air pose, legs down under the body.
func _limb_glide() -> float:
	return _glide * (1.0 - 0.85 * smoothstep(0.0, 1.0, _flare))


## How much of the body in the air a flight rig has (0 to 1): hanging on its
## jets, on boots, or lying out in a glide.
func _rig_share() -> float:
	return 1.0 - (1.0 - smoothstep(0.0, 1.0, _air_hang)) * (1.0 - smoothstep(0.0, 1.0, _boot_w)) \
			* (1.0 - smoothstep(0.0, 1.0, _limb_glide()))


## Bends the legs into the air pose. The flat flying pose, applied after,
## takes over as the body lies out.
func _pose_air() -> void:
	var w := smoothstep(0.0, 1.0, _air) * (1.0 - smoothstep(0.0, 1.0, _limb_glide()))
	if locomotion != null:
		locomotion.air_share = 1.0 - _rig_share()
	if w <= 0.0:
		return
	# A person's own jump and fall are `Locomotion`'s: only what a rig
	# does with the legs is posed here.
	var legs_w := w * (_rig_share() if locomotion != null and locomotion.knows_jump() else 1.0)
	var to_skeleton := _skeleton.basis.orthonormalized().inverse() * _model_basis_inverse() * Basis(Vector3.UP, PI)
	var right := (to_skeleton * Vector3.RIGHT).normalized()
	for i in _glide_legs.size():
		var limb: Array = _glide_legs[i]
		if limb.is_empty():
			continue
		var at := mini(i, 1) * 2
		var push := smoothstep(0.0, 1.0, _air_push)
		var hang: Array = jet_hang_legs if actor.flight.is_jetpack() else hang_legs
		var thigh: Vector3 = (leap_legs[at] as Vector3).lerp(fall_legs[at], _air_fall).lerp(hang[at], _air_hang) \
				.lerp(push_legs[at], push)
		var shin: Vector3 = (leap_legs[at + 1] as Vector3).lerp(fall_legs[at + 1], _air_fall).lerp(hang[at + 1], _air_hang) \
				.lerp(push_legs[at + 1], push)
		var toes := lerpf(air_toes, push_toes, push)
		if _boot_w > 0.0:
			# Boots firing: the legs point the nozzles down the exhaust.
			var bw := smoothstep(0.0, 1.0, _boot_w)
			var legs := _skate_leg(i) if actor.flight.is_skating else _boot_legs(i, float(limb[3]))
			thigh = thigh.lerp(legs[0], bw)
			shin = shin.lerp(legs[1], bw)
			toes = lerpf(toes, boot_toes, bw)
		var swing := _limb_sway(sway_legs) + _leg_lead() + flight_body.leg_offset(i)
		_pose_leg(limb, to_skeleton * (Vector3(thigh.x * limb[3], thigh.y, thigh.z) + swing), right, legs_w,
				to_skeleton * (Vector3(shin.x * limb[3], shin.y, shin.z) + swing), toes)
	var hero := smoothstep(0.0, 1.0, _boot_w) * _boot_hero
	var arm_w := w * maxf(hero, smoothstep(0.0, 1.0, _air_hang)) * (1.0 - smoothstep(0.0, 1.0, _flight_hold))
	if arm_w > 0.001:
		# Held on the jets, or lying out, the arms ride by the sides until
		# there is aiming to do.
		var arm := hover_arm.lerp(boot_arm, hero).lerp(flight_body.brake_arm, smoothstep(0.0, 1.0, flight_body.brake))
		for k in _glide_arms.size():
			var limb: Array = _glide_arms[k]
			if limb.is_empty():
				continue
			var dir := arm
			if k == 0 and actor.flight.is_jetpack():
				dir = jet_off_arm.lerp(flight_body.brake_arm, smoothstep(0.0, 1.0, flight_body.brake))
			var wanted := to_skeleton * (Vector3(dir.x * limb[3], dir.y, dir.z) + _limb_sway(sway_arms) + flight_body.arm_offset(k))
			_aim_bone(limb[0], limb[1], wanted, arm_w)
			_aim_bone(limb[1], limb[2], wanted, arm_w)
	if _boot_w > 0.0:
		# Lying out, the head comes up a little to look where it flies.
		_tip_head(right, minf(maxf(-_tilt.z, 0.0) * boot_look, boot_look_max) * smoothstep(0.0, 1.0, _boot_w) * w)


## Tips the head up (positive) or down about `right` by `angle` radians,
## shared between the neck and the head bone (`head_share`) so the neck
## curves instead of folding at one joint.
func _tip_head(right: Vector3, angle: float) -> void:
	if _glide_neck < 0 or absf(angle) < 0.0001:
		return
	var head := _skeleton.find_bone("Head")
	var on_neck := angle if head < 0 or head == _glide_neck else angle * (1.0 - head_share)
	var pose := _skeleton.get_bone_global_pose(_glide_neck)
	pose.basis = Basis(right, on_neck) * pose.basis
	_skeleton.set_bone_global_pose(_glide_neck, pose)
	if head >= 0 and head != _glide_neck:
		var top := _skeleton.get_bone_global_pose(head)
		top.basis = Basis(right, angle - on_neck) * top.basis
		_skeleton.set_bone_global_pose(head, top)


## Lays a leg along `dir`, or bends it: the thigh along `dir` and the shin
## along `shin_dir` when one is given. The human rig's foot is an IK handle
## under the root, not a child of the shin, so it is carried to the end of
## the shin by hand, turned with it and pointed by `toes` radians.
func _pose_leg(limb: Array, dir: Vector3, right: Vector3, w: float, shin_dir := Vector3.ZERO, toes := -1.0) -> void:
	if shin_dir == Vector3.ZERO:
		shin_dir = dir
	if toes < 0.0:
		toes = glide_toes
	var shin := _skeleton.get_bone_global_pose(limb[1])
	var foot := _skeleton.get_bone_global_pose(limb[2])
	var reach := foot.origin - shin.origin
	# The shin's line to the foot, held in the shin's own frame.
	var along := shin.basis.inverse() * reach
	_aim_bone(limb[0], limb[1], dir, w)
	shin = _skeleton.get_bone_global_pose(limb[1])
	var now := shin.basis * along
	if now.length_squared() < 0.000001:
		return
	var turn := Quaternion.IDENTITY.slerp(Quaternion(now.normalized(), shin_dir.normalized()), w)
	shin.basis = Basis(turn) * shin.basis
	_skeleton.set_bone_global_pose(limb[1], shin)
	# Turn the foot as the shin turned in all, then point the toes.
	var whole := Quaternion(reach.normalized(), (Basis(turn) * now).normalized())
	foot.origin = shin.origin + Basis(turn) * now
	# Pointed: the toes turn down away from the shin's front (Caleb saw
	# them cranked up toward the shin, the turn the wrong way round).
	foot.basis = Basis(right, -toes * w) * Basis(whole) * foot.basis
	_skeleton.set_bone_global_pose(limb[2], foot)


## From this skin's space to the skeleton's parent, turns only.
func _model_basis_inverse() -> Basis:
	var up := _skeleton.get_parent()
	var basis := Basis.IDENTITY
	while up != null and up != self:
		if up is Node3D:
			basis = (up as Node3D).basis.orthonormalized() * basis
		up = up.get_parent()
	return basis.inverse()


## Turns `bone` (in the skeleton's space) so its child lies along `dir`.
func _aim_bone(bone: int, child: int, dir: Vector3, weight: float) -> void:
	var pose := _skeleton.get_bone_global_pose(bone)
	var now := _skeleton.get_bone_global_pose(child).origin - pose.origin
	if now.length_squared() < 0.000001:
		return
	var turn := Quaternion(now.normalized(), dir.normalized())
	pose.basis = Basis(Quaternion.IDENTITY.slerp(turn, weight)) * pose.basis
	_skeleton.set_bone_global_pose(bone, pose)


## Reads what thruster boots are doing from the actor's velocity: how hard
## they push and which way (see `boot_drag`), and eases the body into or out
## of the thrust pose and the forward flying pose.
func _update_boot_thrust(delta: float) -> void:
	var v := actor.velocity
	_vel_lag = _vel_lag.lerp(v, 1.0 - exp(-boot_accel_rate * delta)) if delta > 0.0 else v
	var boots := actor.flight.enabled and actor.flight.is_boots()
	if actor.flight.enabled and actor.flight.is_jetpack():
		_update_jet_thrust(delta)
	# A dash, and a lunge from its crouch on, pull the knees up.
	var tucked := actor.air_dash_left > 0.0 or actor.special_windup_left > 0.0 or actor.special_left > 0.0
	_tuck = move_toward(_tuck, 1.0 if boots and tucked else 0.0, air_blend * 1.5 * delta)
	var burning := boots and not actor.is_dead and actor.vehicle == null \
			and (is_airborne() or actor.special_left > 0.0) \
			and (actor.flight.is_skimming or actor.flight.is_skating or actor.flight.is_thrusting or actor.flight.is_hovering
				or actor.air_dash_left > 0.0 or actor.special_left > 0.0 or _burst_left > 0.0)
	_boot_w = move_toward(_boot_w, 1.0 if burning else 0.0, air_blend * delta)
	if not boots:
		_boot_hero = 0.0
		return
	var to_local := actor.global_basis.inverse()
	var local := to_local * v
	var accel := to_local * ((v - _vel_lag) * boot_accel_rate)
	var level := Vector3(local.x, 0.0, local.z)
	var push := accel + level * boot_drag + Vector3(0.0, 9.8, 0.0)
	# Boots only push: never down, however fast a sink is caught.
	push.y = maxf(push.y, 2.0)
	var follow := 1.0 - exp(-attitude_follow * delta)
	_exhaust = _exhaust.lerp(-push.normalized(), follow).normalized()
	_thrust_g = lerpf(_thrust_g, push.length() / 9.8, follow)
	# Forward flying: how much of the speed is ahead, at cruise speed or more.
	var ahead := -local.z
	var cruise := boot_cruise_ref
	var lined := clampf(ahead / maxf(level.length(), 0.1), 0.0, 1.0)
	# Skating keeps the skater's stance (`skate_legs`), never the flying one.
	var hero := smoothstep(0.45, 0.9, ahead / cruise) * lined * lined if burning and not actor.flight.is_skating else 0.0
	_boot_hero = lerpf(_boot_hero, hero, follow)


## Reads what a jetpack's jets are doing from the actor's velocity: the push
## they make (holding you up, speeding you up or slowing you, and a steady
## drift against the air, `jet_drag`), the throttle, and a boost lighting.
func _update_jet_thrust(delta: float) -> void:
	var to_local := actor.global_basis.inverse()
	var local := to_local * actor.velocity
	var accel := to_local * ((actor.velocity - _vel_lag) * boot_accel_rate)
	var push := accel + Vector3(local.x, 0.0, local.z) * jet_drag + Vector3(0.0, 9.8, 0.0)
	push.y = maxf(push.y, 1.0)
	var follow := 1.0 - exp(-attitude_follow * delta)
	_jet_push = _jet_push.lerp(push, follow)
	_jet_throttle = lerpf(_jet_throttle, _jet_push.length() / 9.8, follow)
	_jet_kick_left = maxf(0.0, _jet_kick_left - delta)
	var boosting := actor.flight.is_boosting and not actor.is_dead
	if boosting and not _was_boosting:
		_jet_kick_left = jet_kick_time
	_was_boosting = boosting


## Hovering on a jetpack, the body tips into the jets' push, up to
## `hover_lean`: a helicopter's lean, not the drift's.
func _jet_lean() -> Vector3:
	var level := Vector3(_jet_push.x, 0.0, _jet_push.z)
	if level.length() < 0.001:
		return Vector3.ZERO
	return level.normalized() * minf(atan2(level.length(), maxf(_jet_push.y, 0.1)), hover_lean)


## Swivels a jetpack flame toward the jets' exhaust, as far as its nozzle
## turns (`jet_gimbal`), and stretches it with the throttle, a boost's kick
## and a flicker.
func _aim_jet_flame(flame: Node3D, i: int) -> void:
	var nozzle := flame.get_parent() as Node3D
	if nozzle == null:
		return
	var exhaust := -_jet_push.normalized() if _jet_push.length() > 0.01 else Vector3.DOWN
	var want := _off_the_legs((nozzle.global_basis.orthonormalized().inverse() * (actor.global_basis.orthonormalized() * exhaust)).normalized())
	var angle := Vector3.DOWN.angle_to(want)
	var dir := Vector3.DOWN.slerp(want, minf(1.0, jet_gimbal / angle)) if angle > 0.001 else Vector3.DOWN
	var kick := lerpf(1.0, jet_kick, _jet_kick_left / maxf(jet_kick_time, 0.01))
	var flicker := 1.0 + jet_flicker * sin(Time.get_ticks_msec() * 0.045 + i * 1.7)
	var stretch := clampf(_jet_throttle, jet_flame_min, jet_flame_max) * kick * flicker
	var swivel := Basis(Quaternion(Vector3.DOWN, dir.normalized())) if angle > 0.001 else Basis.IDENTITY
	flame.basis = swivel * Basis.from_scale(Vector3(lerpf(1.0, sqrt(stretch), 0.5), stretch, lerpf(1.0, sqrt(stretch), 0.5)))


## A back nozzle's swivel (its own frame: down its bell, +Z the body's back)
## kept from swinging toward the body's front, where the legs are: lying
## out in a cruise the push holding you up would swing the flames down
## onto the legs (Caleb: no thruster may touch a leg). It may swing back or
## to the side, never in.
func _off_the_legs(want: Vector3) -> Vector3:
	if want.z >= 0.0:
		return want
	var kept := Vector3(want.x, want.y, 0.0)
	return kept.normalized() if kept.length_squared() > 1e-6 else Vector3.DOWN


## The body's lean while skating, as `_update_glide` takes it: forward
## with the speed, and over into the turn being carved.
func _skate_tilt(speed: float, delta: float) -> Vector3:
	var heading := atan2(-actor.velocity.x, -actor.velocity.z)
	var carve := 0.0
	if actor.flip_left > 0.0:
		# A flip turn: the feet swing ahead and the body lies back the way it
		# is going to go, not a carve round.
		_skate_heading = NAN
		_skate_carve = lerpf(_skate_carve, 0.0, 1.0 - exp(-bank_follow * delta))
		return actor.global_basis.inverse() * actor.flip_way() * flip_lean
	if not is_nan(_skate_heading) and speed > 2.0 and delta > 0.0:
		var rate := wrapf(heading - _skate_heading, -PI, PI) / delta
		carve = clampf(atan(speed * rate / 9.8), -skate_bank, skate_bank)
	_skate_heading = heading if speed > 2.0 else NAN
	_skate_carve = lerpf(_skate_carve, carve, 1.0 - exp(-bank_follow * delta))
	var going := clampf(speed / maxf(actor.flight.skate_speed, 1.0), 0.0, 1.0)
	# Turning left (heading growing) leans left: toward -X in the body frame.
	var lean: float = SKATE_STYLES[skate_style][0] if SKATE_STYLES.has(skate_style) else skate_lean
	return Vector3.FORWARD * lean * going + Vector3.LEFT * _skate_carve


## How far a flip turn lays the body over the way it is turning back (rad).
var flip_lean := 0.9


## The body's lean while boots fire, as `_update_glide` takes it: into the
## push, and lying out ahead in forward flight.
func _boot_tilt() -> Vector3:
	var push := Vector3(-_exhaust.x, 0.0, -_exhaust.z)
	var lean := Vector3.ZERO
	if push.length() > 0.001:
		lean = push.normalized() * minf(atan2(push.length(), -_exhaust.y), boot_max_lean)
	var ahead := -(actor.global_basis.inverse() * actor.velocity).z
	var cruise := boot_cruise_ref
	var pitch := lerpf(boot_hero_pitch, boot_hero_max,
			clampf((ahead - cruise) / maxf(actor.flight.air_dash_speed, 1.0), 0.0, 1.0))
	pitch *= 1.0 - boot_aim_ease * smoothstep(0.0, 1.0, _flight_hold)
	return lean.lerp(Vector3.FORWARD * pitch, _boot_hero)


## Thigh and shin of leg `i` in the skater's stance (`skate_legs`), mirrored
## for its side as `_pose_air` does.
func _skate_leg(i: int) -> Array:
	var at := mini(i, 1) * 2
	if SKATE_STYLES.has(skate_style):
		var style: Array = SKATE_STYLES[skate_style]
		var k := 1 if i == 0 else 3
		return [(style[k] as Vector3).normalized(), (style[k + 1] as Vector3).normalized()]
	# Pumping: each leg in turn pushes out to its side and back.
	var push := maxf(0.0, sin(_stride + PI * i)) * skate_push
	var thigh: Vector3 = skate_legs[at] + Vector3(push, 0.0, push * 0.5)
	var shin: Vector3 = skate_legs[at + 1] + Vector3(push * 1.2, 0.0, push * 0.4)
	return [thigh.normalized(), shin.normalized()]


## Thigh and shin directions for leg `i` while boots fire, in the body's own
## frame before the tip and mirrored for `side` (as `_pose_air` reads them):
## both legs follow the exhaust, a little apart; the second leg's knee bends,
## more in forward flight.
func _boot_legs(i: int, side: float) -> Array:
	var along := _body_turn.inverse() * _exhaust
	along = Vector3(along.x * side, along.y, along.z)
	var thigh := (along + Vector3(0.06, 0.0, 0.0)).normalized()
	# A dash pulls both knees up into a tuck.
	var tuck := dash_tuck * smoothstep(0.0, 1.0, _tuck)
	if i == 0:
		return [Basis(Vector3.RIGHT, tuck * 0.8) * thigh, Basis(Vector3.RIGHT, -tuck * 0.6) * thigh]
	var bend := 0.2 + boot_knee * _boot_hero + tuck
	return [Basis(Vector3.RIGHT, bend * 0.3) * thigh, Basis(Vector3.RIGHT, -bend * 0.7) * thigh]


## Swivels a boot flame to blow along the exhaust, as far as its nozzle can
## turn (`boot_gimbal`), and stretches it with the thrust.
func _aim_flame(flame: Node3D, on_back := false) -> void:
	var nozzle := flame.get_parent() as Node3D
	if nozzle == null:
		return
	var want := (nozzle.global_basis.orthonormalized().inverse() * (actor.global_basis * _exhaust)).normalized()
	if on_back:
		want = _off_the_legs(want)
	var angle := Vector3.DOWN.angle_to(want)
	var dir := Vector3.DOWN.slerp(want, minf(1.0, boot_gimbal / angle)) if angle > 0.001 else Vector3.DOWN
	var stretch := clampf(_thrust_g, boot_flame_min, boot_flame_max)
	var swivel := Basis(Quaternion(Vector3.DOWN, dir.normalized())) if angle > 0.001 else Basis.IDENTITY
	flame.basis = swivel * Basis.from_scale(Vector3(sqrt(stretch), stretch, sqrt(stretch)))


## The rig's special set off: its tell, a soft spool of the boots before
## the lunge springs, heard by whoever is near (the crouch is the other).
func _on_special() -> void:
	if actor.is_dead:
		return
	if actor.flight.is_boots():
		_boot_pop(-10.0)
	elif actor.flight.special == "dive":
		# The wings fold with a shriek: the dive's tell, heard far.
		_rig_sound("shell_whistle", -2.0, 45.0)
	elif actor.flight.special == "burn":
		# The hard burn's roar and flare give it away.
		_rig_sound("plasma_burst", 0.0, 60.0)
		_jet_kick_left = jet_kick_time * 2.0


## A power dive struck the ground.
func _on_special_landed() -> void:
	_rig_sound("slam", 0.0, 40.0)


## A jetpack's late burn catches a fall: the flames kick, a hard thump, and
## the ground under it blows dust.
func _on_late_burn() -> void:
	if actor.is_dead:
		return
	_burst_left = burst_burn
	_jet_kick_left = jet_kick_time
	_rig_sound("slam", -3.0, 50.0)
	var height := actor.height_above_ground(late_burn_dust_reach)
	if height < late_burn_dust_reach and actor.get_parent() != null:
		Fx.dust(actor.get_parent(), actor.global_position + Vector3.DOWN * height, 2.2, Color(0.55, 0.5, 0.44, 0.6))


## Boots kicked off as the ground turned up: a harder pop, longer flames and
## dust off the ground.
func _on_slope_kick() -> void:
	if actor.is_dead:
		return
	_burst_left = burst_burn * 2.0
	_boot_pop(2.0)
	var height := actor.height_above_ground(late_burn_dust_reach)
	if height < late_burn_dust_reach and actor.get_parent() != null:
		Fx.dust(actor.get_parent(), actor.global_position + Vector3.DOWN * height, 1.6, Color(0.55, 0.5, 0.44, 0.6))


## Wings eased out of a dive on time: they crack open, and vapor streams.
func _on_clean_pull() -> void:
	if actor.is_dead:
		return
	_rig_sound("slam", -9.0, 30.0)
	_rig_sound("dash", 1.0, 30.0)


## A wingover: the wings cut the air as they swing round.
func _on_wingover() -> void:
	if not actor.is_dead:
		_rig_sound("dash", 0.0, 30.0)


## A burn or kick timed right shows on the rig, for everyone: for
## `clean_flame_time` s its flames draw out into a tight blue-white cone.
var clean_flame_time := 0.45
## How much longer and how much narrower the cone is.
var clean_flame_long := 1.2
var clean_flame_tight := 0.7
var _clean_flame_left := 0.0
static var _clean_flame: StandardMaterial3D


func _burn_clean() -> void:
	if not actor.is_dead:
		_clean_flame_left = clean_flame_time


## Dresses the flames for a clean burn, and undresses them after it. An
## overclock's blue flames (`RelicView`) are left as they are.
func _update_clean_flame(delta: float) -> void:
	if _clean_flame_left <= 0.0:
		return
	_clean_flame_left = maxf(0.0, _clean_flame_left - delta)
	if _clean_flame == null:
		_clean_flame = StandardMaterial3D.new()
		_clean_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_clean_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_clean_flame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_clean_flame.cull_mode = BaseMaterial3D.CULL_DISABLED
		_clean_flame.albedo_color = Color(0.05, 0.75, 2.2, 0.8)
	var share := smoothstep(0.0, 0.4, _clean_flame_left / maxf(clean_flame_time, 0.01))
	var shape := Vector3(lerpf(1.0, clean_flame_tight, share), lerpf(1.0, clean_flame_long, share), lerpf(1.0, clean_flame_tight, share))
	for flame: Node3D in _flames:
		# Only a flame aimed afresh this frame, or the shape would build up.
		if flame.visible and (actor.flight.is_boots() or actor.flight.is_jetpack()):
			flame.basis = flame.basis * Basis.from_scale(shape)
		for i in flame.get_child_count():
			var cone := flame.get_child(i) as MeshInstance3D
			if cone != null and (cone.material_override == null or cone.material_override == _clean_flame):
				cone.material_override = _clean_flame if _clean_flame_left > 0.0 else null


## Skimming fast over the ground blows dust off it behind the wings.
func _update_skim_dust(delta: float) -> void:
	_skim_dust = maxf(0.0, _skim_dust - delta)
	if _skim_dust > 0.0 or not actor.flight.is_hugging or actor.is_dead or actor.get_parent() == null:
		return
	_skim_dust = skim_dust_every
	var reach := actor.flight.hug_reach
	var height := actor.height_above_ground(reach)
	if height < reach:
		Fx.dust(actor.get_parent(), actor.global_position + Vector3.DOWN * height, 1.0, Color(0.55, 0.5, 0.44, 0.35))


## How far under the feet a late burn still blows dust off the ground (m).
var late_burn_dust_reach := 12.0


## A rig sound from this body, whole and flat when it is your own.
func _rig_sound(sound: String, volume_db: float, reach: float) -> void:
	if worn_view:
		Sfx.play(sound, null, volume_db + worn_db)
		return
	Sfx.play(sound, global_position + Vector3(0, 0.8, 0), volume_db, reach, reach / 6.0)


func _on_burst() -> void:
	_burst_left = burst_burn
	if actor.flight.is_boots() and not actor.is_dead:
		_boot_pop(-2.0)
	if _rig_id != "" and actor.airborne_time < 0.6 and not actor.flight.is_skating and not actor.is_dead:
		# A kick or launch straight off the ground is the rig's takeoff.
		_takeoff = 1.0
		_takeoff_kind = RigModel.kind_for(_rig_id)
	if actor.flight.is_skating and _flight_hold < 0.5 and not actor.is_dead:
		# A kick off a skate: a spin, the way the strafe key or the carve leans.
		var side := actor.cmd.move.x if absf(actor.cmd.move.x) > 0.1 else -_skate_carve
		_spin_dir = -1.0 if side < 0.0 else 1.0
		_spin_left = kick_spin_time


## A boots' kick or dash pop: from the feet for everyone else, and whole
## for the wearer in first person (`worn_view`).
func _boot_pop(volume_db: float) -> void:
	if worn_view:
		Sfx.play("boot_pop", null, volume_db + worn_db)
		return
	var reach := maxf(actor.flight.noise_range, 8.0)
	Sfx.play("boot_pop", global_position + Vector3(0, 0.3, 0), volume_db, reach, reach / 6.0)


## Swaps the rig model for the one `id` needs ("" takes it off).
func _wear_rig(id: String) -> void:
	_rig_id = id
	for holder in _rig_holders:
		holder.queue_free()
	_rig_holders.clear()
	_flames.clear()
	if _rig_voice != null:
		_rig_voice.queue_free()
		_rig_voice = null
	_rig_back = null
	# The fitted straps hang on the skeleton, not the rig: they go with it.
	_drop_fit_straps()
	_spread = 0.0
	if id == "":
		return
	var back := RigModel.build_back(id)
	if back:
		_rig_back = back
		_wear_part(back, _def.get("back_bone", ""), Vector3(0, back_drop, back_gap), Vector3(0, _def.get("height", 1.8) * 0.74, back_gap + 0.06))
		var raid := Raid.of(actor)
		if back.name == "Jetpack" and raid != null and raid.world != null and raid.world.safe_zone and raid.player != actor:
			look.combine_jetpack_shadow(back, id)
	var feet: Array = _def.get("feet", [])
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var boot := RigModel.build_boot(id, side)
		if boot == null:
			continue
		var bone: String = feet[i] if feet.size() == 2 else ""
		# Hung on the shin it wraps, at the ankle, so it keeps its fit
		# round the leg (`_fit_worn`) however the foot turns.
		var foot := _skeleton.find_bone(bone) if _skeleton and bone != "" else -1
		var shin := _skeleton.get_bone_parent(foot) if foot >= 0 else -1
		var offset := boot_offset
		if shin >= 0:
			offset += _rest_at(bone) - _rest_at(_skeleton.get_bone_name(shin))
			bone = _skeleton.get_bone_name(shin)
		_wear_part(boot, bone, offset, Vector3(side * 0.12, 0.1, 0.0))
	var lit := false
	var trail := rig_trail()
	for holder in _rig_holders:
		for nozzle in RigModel.nozzles(holder):
			var size: Vector2 = nozzle.get_meta("flame", Vector2(0.05, 0.5))
			var flame := Vfx.nozzle_flame(size.x, size.y, not lit, trail)
			lit = true
			flame.visible = false
			nozzle.add_child(flame)
			_flames.append(flame)
	var voice: String = {"jetpack": "jet_roar", "wings": "wing_rush", "boots": "skate_hum"}.get(RigModel.kind_for(id), "")
	var stream := Sfx.get_stream(voice) if voice != "" else null
	if stream != null:
		_rig_voice = AudioStreamPlayer3D.new()
		_rig_voice.name = "RigVoice"
		_rig_voice.stream = stream
		_rig_voice.set_meta("voice", voice)
		var reach := maxf(float(ItemDB.item_stats(id).get("noise_range", 20.0)), 8.0)
		_rig_voice.max_distance = reach
		_rig_voice.unit_size = reach / 6.0
		_rig_voice.position = Vector3(0, 1.1, 0)
		add_child(_rig_voice)
	_mark_storm()


## The thruster trail this body's rig burns in (`RigTrail`): the one its
## appearance names, "" for the factory flame.
func rig_trail() -> String:
	return RigTrail.clean(_appearance.get("trail"))


## Hangs a rig part on a bone so it moves with the body (see `_hang`).
func _wear_part(part: Node3D, bone_name: String, offset: Vector3, fallback: Vector3) -> void:
	look._weather_model(part, 0.5, 0.6)
	# Built from the rig's item alone: every wearer draws the same meshes.
	look.share_alike(part, "rig/%s/%s/%s" % [_rig_id, part.name, bone_name])
	_rig_holders.append(_hang(part, "Rig" + part.name, bone_name, offset, fallback))


## Hangs a part on a bone so it moves with the body, and returns the node to
## free to take it off. Parts are built in meters for a wearer facing the
## actor's way; this undoes the model's scale and turn so they come out that
## way. `offset` is from the bone, in the actor's frame. Skins without the
## bone get the part at `fallback` (actor frame), fixed to the body.
func _hang(part: Node3D, holder_name: String, bone_name: String, offset: Vector3, fallback: Vector3,
		merge := false) -> Node3D:
	if merge:
		# Plates, a helmet and armor parts are built from many still pieces:
		# drawn as one mesh per material they cost a few draws, not dozens.
		look.merge_pieces(part)
	var bone := _skeleton.find_bone(bone_name) if _skeleton and bone_name != "" else -1
	var holder := Node3D.new()
	holder.name = holder_name
	holder.add_child(part)
	if bone < 0:
		add_child(holder)
		holder.transform = Transform3D(STANDING.inverse(), Vector3.ZERO) * Transform3D(Basis.IDENTITY, fallback)
		holder.set_meta("rest", holder.transform)
		holder.set_meta("bone_at", Transform3D(STANDING, Vector3.ZERO))
		return holder
	var attach := BoneAttachment3D.new()
	attach.name = holder_name
	attach.bone_name = bone_name
	_skeleton.add_child(attach)
	attach.add_child(holder)
	holder.name = "Part"
	# Where the bone sits at rest, as the actor sees it, and where the part goes.
	var bone_at := _skeleton_at() * _skeleton.get_bone_global_rest(bone)
	var want := Transform3D(Basis.IDENTITY, bone_at.origin + offset)
	holder.transform = bone_at.affine_inverse() * want
	# What moving the part up the body (actor frame) is, in the holder's parent.
	holder.set_meta("rest", holder.transform)
	holder.set_meta("bone_at", bone_at)
	holder.set_meta("up", bone_at.basis.inverse() * Vector3.UP)
	return attach


## A soldier who brings a gun up after a quiet spell calls it out: the tell
## that comes before its first shot (`BotBrain` raises the aim halfway
## through its reaction). Read from the command, so every view hears it;
## only bots (they carry a "zone") bark. View only.
func _update_bark(delta: float) -> void:
	if not actor.has_meta("zone") or actor.is_dead:
		return
	if not actor.cmd.secondary:
		_calm_for += delta
		return
	if _calm_for >= bark_calm and actor.get_active_weapon() is Gun:
		Sfx.play("alert", actor.get_eye_position(), -2.0, 45.0)
	_calm_for = 0.0
