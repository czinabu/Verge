# Bodies and animation

Rules for legs, gait, crouch, slide, carries, holsters, and people built from parts. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- Legs follow the actor's velocity, never its input (`core/visual/locomotion.gd`):
  walk and run clips are measured from their feet and played at actual speed
  over clip speed, the clip nearest the direction of travel is picked, and the
  lower body turns the rest of the way while the spine keeps the chest on the
  aim. Remote players work the same way from their replicated velocity.
  What a clip gives on a rig (the bones it moves, a foot's path, a gait's
  mean leg pose) is worked out once for every body of that rig
  (`Locomotion._clip_facts`, keyed by the clip and `rig_key`, the bone
  names and rests); only the turn into the body's own space (its scale) is
  each body's. Worked out per body, it was 10 ms and more a person dressed.
  Past a relaxed cadence a run lengthens its stride (feet stretched about
  their average spot, legs solved to reach them) rather than only spinning
  faster. Running flat out (`ActorSkin._sprinting`: past `sprint_from`'s
  start of the jog's pace, going ahead, no gun up) the legs play the
  sprint ("Sprint", `HUMAN_ANIMS["sprint"]`: the game's own, below), picked by
  `Locomotion.choose`'s `sprint` within `sprint_cone` of straight ahead
  and measured over the whole time its feet are down (`measure`'s
  `ground_share`, `sprint_ground`: they touch only a moment a step; the
  game's own sprint, its feet laid flat while down, is read over a
  tighter band, `grounded_sprint_ground`, or the foot coming down and
  lifting was taken for the planted foot, read slow, and the clip played
  at a cadence no sprinter has); it
  leans in already, so the stride stretch adds no lean over it. That is
  the sprint. The run and the sprint are settled as they play (Caleb: the
  run looked hoppy, what is on the back swung about, and then the knees
  snapped; `Locomotion`'s `_settle_run` and `_settle_trunk`,
  `tests/run_feel_tests.gd`, by eye with `--run-feel-only`): on the
  ground the hips keep `settle_bounce` (`settle_bounce_sprint`) of their
  rise and fall about the clip's average height; while both feet are off
  the ground the lower one, heel or toe, comes back down to all but
  `settle_flight` (`settle_flight_sprint`) of its lift, the hips coming
  down `settle_hips_follow` of that with it; each leg's reach is eased
  past `settle_knee_from` of its length up to `settle_reach`
  (`_soft_reach`), so a knee keeps about a 20 degree bend and never locks
  straight (the clips lock it at the push-off, and pulling the feet down
  locked it most of the stride); and the trunk is turned back from the
  bottom of the spine toward the clip's average lie of the chest, keeping
  `settle_trunk` (`settle_trunk_sprint`) of its swing, so the arms, the
  head and everything worn on the chest (the slung weapons, a jetpack or
  wing pack) swing with it the less, but not while a blade or fists are
  in hand (`Locomotion.fight`), whose stance and keyed guards own the
  trunk: turned toward the run's average it fought a held guard and the
  blade jumped each stride (`tests/melee_guard_move_tests.gd`). Set against real running: the body
  rises and falls about 7 cm at the jog and 6 cm flat out (real runners
  6 to 9 cm at a jog, about 6 cm faster; Caleb wanted that bounce kept), the chest turns about 9 and 13 degrees either side of its
  average (real thoraxes 15 to 25 degrees end to end). The clips keep a
  foot down only about 30% of a jog (real joggers 70 to 80%); bringing
  the feet down further straightens the legs, so that needs a retimed
  clip. The clip's facts (average hips, ground, average chest) are worked
  out once a rig (`_settle_facts`). It is one body for both views, so
  the first person view bobs the less too. Running leans forward with
  speed (Caleb: the jog and run did not lean at all;
  `Locomotion._run_lean_pose`, the "RunLean" hook, before the legs turn
  to travel): the trunk tips from the bottom of the spine (`_spine[0]`) by
  `jog_lean` at a jog's pace (from `lean_from` m/s) up to
  `run_sprint_lean` flat out, on the smoothed forward share of the body's
  own velocity, eased exponentially by `run_lean_rate`, `run_lean_aimed`
  of it in the sights, none crouched, sliding, airborne, riding or dead
  (`_run_lean_wanted`). Only the spine leans from `_spine[0]`: the whole
  body pitched from the hips straightened the knees and pushed ankles into
  clamping. Legs a melee clip has (`clip_legs`) are left as keyed. Switching
  between gaits blends over `ActorSkin.gait_blend`
  (0.26 s) while preserving stride phase, uses a `1.04` hysteresis floor
  in `_sprinting`, eases any residual stride-stretch lean
  (`_stride_lean_w`), and skips transient walk flashes during
  `stand <-> jog/sprint` acceleration or braking. Running hands take a
  relaxed, mirrored loose fist (`mirror_fist` in `tools/blender/keyer.py`)
  so gloved fingers stay naturally curled.
  The carried gun turns with it about the same bone
  (`WeaponArm._lean_carry`, `carry_lean_share`), or the shoulders came
  forward over the hands and the upper arms' plates sank into the
  chest's sides; a sidearm or a heavy weapon follows only up to
  `jog_lean`, tipped further it left the first-person frame
  (`gun_hold_tests.gd`; a sidearm at a sprint is carried at
  `ActionPose.carry_port_sidearm`, high enough to stay in the frame the
  whole stride). Cutting at a sprint the body also leans into the cut
  (Caleb: a subtle sideways lean): `_cut_lean_wanted` takes the travel's
  change across the body in the world (so a runner turning with the cut
  leans too), `cut_lean_gain` radians a m/s², at most `cut_lean_most`
  (about 0.09), from the jog's pace up to all of it at the sprint, eased at
  `cut_lean_rate`, rolled at the bottom of the spine in the same "RunLean"
  hook (before `JointLimits`), and measured by `tests/cut_lean_tests.gd`.
  `tests/run_lean_tests.gd` measures the hips to
  neck line (stand, jog, sprint), `--run-lean-only` renders it side on
  (`nolean` for without). One body, so both views lean alike.
  Carried, the gun arm reaches from the aim clip's upper arm and forearm
  (`WeaponArm._steady_carry_twist`, learnt in `calibrate`), not from the
  gait clip's swinging arm: the reach places the elbow but keeps the roll
  the bones bring, so the forearm turned over and back each stride (a
  shotgun strafing, 0.3 rad a frame; 0.06 now), and the steadier roll
  also halved the plates' clipping on the move (`--hold-clip-only`). A slide (`Actor.slide_left`, `Actor.slide_low`)
  is simulated from `ActorCommand.slide` like a dash, so it predicts and
  replicates; the skin lays our own hip slide ("Slide_L",
  `HUMAN_ANIMS["slide"]`; see "The crouch's and the slide's key poses" below)
  over the hips, legs and spine up to the chest
  (`Locomotion._slide_clip`, before the legs turn to travel, so it slides
  the way the body moves); the shoulders, arms and head stay the stand's,
  so a weapon keeps its hold. It plays through a drop into it
  ("Slide_Start_L") blended in from the run (`slide_in_blend`), the held
  slide looped while `slide_left` lasts, then a way out (`_advance_slide`,
  `slide_weight`). Still moving, that is a pop-up into the run
  ("Slide_Exit_L"), its last `slide_out_fade` fading into the stride, which
  is set off (`first_step`) so that it reaches the left foot's push just
  then. Stopping or crouching, there is no run to come out into: it plays
  the same rise only as far as `slide_settle_to` and eases off into the
  stand or the crouch (`SLIDE_SETTLE`). Leaving the ground cuts it short. A
  body without a slide clip is bent into a slide pose instead
  (`_slide_pose`). Off the ground on foot and
  touching down, a person takes the jump's own poses (`Locomotion._air_pose`,
  `_land_pose`; see "The jump's and the landing's key poses" below). Only what
  a flight rig does with the legs is still posed by the skin
  (`ActorSkin._rig_share`). A skid (`Locomotion.skid`, a
  flight landing's run-out) stands in for the slide while it shows
  (`slide_shown`) and braces the legs on the feet.
  The crouch key (C) slides from a sprint and otherwise toggles the crouch
  (`PlayerController.crouch_key`), sent as the held `ActorCommand.crouch` so
  it predicts and every view sees it. `Actor.crouched` follows it but stays
  down while `room_to_stand` finds no headroom (a slide that ends under
  something low ends crouched); crouched you walk at `crouch_speed`, the
  eyes drop `crouch_eye_drop`, guns spread less (`aim_steadiness`) and bots
  sense you behind them only closer in (`crouch_sense_mult`). The body is
  `Actor.body_height()` tall (`CROUCH_HEIGHT` crouched or sliding): the
  collision capsule, `Combat.capsule_entry` and anything aiming at a chest
  use it, so low cover hides a crouched body. Where a shot lands (head,
  body, limbs) follows the crouch too, through the baked crouched pose
  (`HitBody`, `docs/systems/hit-zones.md`). The skin sinks the
  model onto bent knees from `Actor.crouch` (`Locomotion._crouch_pose`, the
  landing squat's `_sink`, heels up onto the balls of the feet, a short step,
  the chest leant in) under the stand or walk, so gun carries, ADS and
  melee holds come down with the chest, in both views. A person's body
  (one whose clips include a crouch) instead lays its own
  crouched walk under the hips while crouched on the ground
  (`Locomotion.crouch_legs`, set by the skin; `_crouch_legs_clip`): a
  clip each way ("Crouch_Fwd", "Crouch_Bwd", "Crouch_Left",
  "Crouch_Right", `CROUCH_KEYS`) picked and timed from velocity the way a
  run is (`_advance_crouch`, `crouch_gaits`, its own lower-body turn
  `crouch_twist`), crossing over in `crouch_cross`, and the crouched
  stand ("Crouch_Idle") standing still. The clips are keyed at the
  game's own crouch, the hips `crouch_drop` below the stand, and the spine
  gives the hips' turn back a share a bone (`_keep_trunk`, `TRUNK_BACK`) so
  the chest and whatever it holds only
  come down with the hips; `_crouch_pose` then adds only the lean. The
  head comes down with the eyes as before, so the baked crouched hit
  zones still fit.
  Standing still is a relaxed stand (`idle`); a gun is held low (`idle_gun`)
  over the relaxed stand's legs and raised (`aim_gun`) only while shooting
  or aiming and briefly after.
  On the move a gun is carried, not pointed (Caleb's running pass, after
  real carries and well-liked shooters): out of a fight (`ActorSkin.in_fight`:
  shooting, aiming or reloading now, or within `aim_hold`) it sits at a
  compressed low ready at a jog, strafe or slide, both hands on a rifle,
  goes across the chest at port in a sprint (a pistol tucked muzzle down in
  one hand while the other arm pumps), bobs with the stride and lags on a
  spring as the body speeds up, stops or turns (`ActionPose.carry`,
  `sprint`, `carry_point`, `carry_turn`, `sway`; placed by
  `WeaponArm._reach_carry` from level with the eyes and in line with the
  shoulders, `_carry_anchor`, in the upright body's frame, so the gun
  keeps its place in the first-person view and both arms reach it on any
  body), and the legs run the plain run. The arms take up the run's bounce (playtest feedback: the gun
  bobbed all over the first-person view): the carry moves with the eyes
  as they are steadied (`ActorSkin.eye_steadying`, `carry_steady`) and
  follows the chest's rocking with a lag, so every carry pose must keep
  the wrist inside the arm's reach through a stride, or the gun bounces
  with the shoulder; `camera_tests.gd` (`_check_steady_on_the_run`)
  measures it. In a fight the run-and-shoot arms come back and the gun points where
  it shoots; a shot, aim or reload takes it out of the carry at once
  (`carry_out_rate`). A tap of aim is not a fight: let go without a shot,
  the gun goes back to its carry after `ActorSkin.aim_release_hold`, not
  `aim_hold` (Caleb's in-between wobble). Held up at the hip, standing or
  on the move, the gun is the anchor and the hands follow it, as in true
  first-person shooters: the wrist goes to a spot set from the steadied
  eyes along the aim (`ActionPose.hip_from_eyes`, `WeaponArm.hip_point`),
  the body blades part way into its aiming stance (`hip_stance_share`;
  a long gun's low ready by `carry_stance_share`), so the off hand reaches
  the fore end, the gun shows low in the view and the clip's arm swing
  never reaches it (the clips' own hold put the gun out past the new
  body's reach). A gun braced at the hip (`shoulders_never`, the Storm
  Cannon and the Arc Mortar) is held the same way, low at the hips the way a heavy gunner
  hangs one from a sling (`hip_from_eyes_braced`): the gun hand close in
  at the side of the hip on its rear spade grip, the off hand over the
  carry handle on top (its near, left end), held out at the side of the right hip so it reads beside the body from the third-person camera behind (`braced_toe_in` can angle it in across the body; 0 now, since that tucked the barrels behind the torso), and carried low there too (`carry_low_braced`). Standing still behind one the feet stand left foot forward, as every gun's do (`Locomotion.gun_stance`, `gun_set`: a right-handed shooter's bladed stance, set over the clips' own right-foot-forward legs; Caleb's call): the left foot forward and the right back (`Locomotion.brace`, `brace_set`), the knees bent and the chest leaning into the gun. A
  "ForeGrip" marker with "fingers" and "palm" metas (in the gun's space)
  turns the off hand to hold it that way (`WeaponArm._support_turn`), as
  the Storm Cannon's carry handle does (held from above); a heavy weapon (`heavy_tags`, the power weapons) is carried level
  across the hips and never thrown up to port (`carry_low_heavy`,
  `carry_port_heavy`). A gun held up on a vehicle keeps the clip's wrist
  averaged over a stride; out of a fight on a vehicle or in flight it is
  held lowered at the side in one hand instead (`ActorSkin.side_hold`,
  `docs/systems/gear.md` and `vehicles.md`). Out of a fight (moving or stood, not aiming or
  shooting) a long gun is carried at a relaxed low ready in front of the
  chest: the stock's end before the gun shoulder, the muzzle down and part
  way to the off side, both hands on it, elbows hanging (`carry_low_long`,
  `carry_low_long_turn`, its pitch, yaw and roll). It is not turned right
  across the chest: there the stock ran back through the gun arm, standing
  and crouched (Caleb circled it). `tests/gun_fit_tests.gd` holds three long
  guns and measures the arm against each gun's real mesh; look at any gun,
  hold and build with `visual_check.tscn -- <dir> --gun-fit-only`
  (`tests/visual/gun_fit.gd`, run with `--fixed-fps 60`);
  a sidearm is held low in both hands (`carry_low_sidearm`). The carry
  sits far enough out and up that some of the gun still shows at the
  foot of the first-person view (`gun_hold_tests.gd`). The arms stay off
  the body: with a gun out the elbows are pushed out and down
  (`WeaponArm.gun_elbow`, `ads_off_elbow`) and the trunk keep-clear
  turns the arms out of the chest (`_swivel_clear`). The hands stay put
  on the gun in every direction of travel: where the off hand cannot
  reach the fore end, it slides back along the gun only as far as it
  must and holds that spot, easing back slowly (`_off_slide`,
  `off_slide_return`, faster in the sights, `off_slide_return_ads`) (and it keeps its turn on the hold all the way from the carry up to the eye: `_support` never dips between two two-handed holds, `hand_clear_tests.gd`), and when even the slide is not enough the gun is
  drawn in toward the off shoulder (`_reach_pull`, `reach_pull_gain`,
  `reach_pull_limit`) instead of the hand stroking along it, and let go
  at `reach_pull_return` (0.2 m/s) once there is room (at 0.05 the pull a
  sprint left lingered seconds into the next strafe, bending the off
  wrist past its range, `tests/joint_limit_tests.gd`); a long gun
  is drawn in and across but hardly up (`reach_pull_lift`), since lifting
  it ran its long stock into the jaw (the playtest's rifle in the face
  jogging, strafing and sprinting). A gun held ready has one resting
  place, however it got there (`tests/gun_rest_tests.gd`): `_reach_pull`
  and `_head_clear` are worked out from where the hold would be without
  them (`_unpulled`, `_pull_goal`), never from where the hand ended up
  (answering the trunk's keep-clear, which pushed the gun back out, the
  pull wound up against it), and a lowered gun whose hand has been still
  for `gun_settle_after` finds its place afresh, once (`_settle_gun`: the
  least the hand must move out, found exactly, not in the search's 5 cm
  steps), and holds it until it moves. A new correction to a hold must
  have one answer the same way. Caleb: no arm through the armor and
  no twitch of an arm or elbow in any hold, and the off hand on the front
  of the gun, not under the trigger. So with a gun out the arms are kept
  out of the trunk as with a blade (`_keep_clear`), and a long gun's off hand holds its fore end
  ("ForeGrip") with the elbow bent: its shoulder comes forward round the
  collarbone until it reaches (`off_gun_reach`, up to
  `gun_off_forth_steps`, 23 degrees, as far as a real one does: let go to
  57 it stood out in front of the chest and filled the first-person view,
  Caleb's report, so `gun_fit_tests.gd` holds it under 26; a carry must
  put the fore end where the off hand reaches it from there, by coming in
  or turning further to the off side) before the gun is drawn in or the hand slides
  (`pull_before_slide`), never at the arm's full length
  (`_short_of_straight`, which flipped the elbow over), its pole eased in
  the actor's frame (`_steady_off_pole`). In the sights the weapon hand
  stays where the sights put it (`sighted`: taken over by the reach, the
  sight sat 12 cm ahead of the eye and the aim's correction wound up to
  its limit), kept clear by its elbow and its shoulder alone, which rolls
  forward into the stock. Aimed over a strafe the chest keeps the aiming
  stance's blade (`Locomotion._settle_trunk` leaves the gun's squared
  chest alone; turned back toward the strafe's average it came round
  into the gun hand). The steadied eyes and the aimed spine never trail
  more than a stride's bob (`ActorSkin.eye_steady_reach`, fore and aft
  not at all; `Locomotion.aim_still_reach`): left a crouch behind, the
  gun held up to them sat in the chest for a second after standing. A free
  off hand beside a sidearm is left to the clip (`off_free`), which the
  keep-clear had taken and flicked. `tests/hold_steady_tests.gd` holds
  every gun and one-handed blade standing, walking, jogging, sprinting,
  strafing, crouch-walking, aiming and aiming on the move, and checks no
  arm bone jumps (`LEAP`, a swing that grows faster than a smooth motion
  does) or rolls over (`ROLL`) between frames, the arms stay out of the
  trunk's outline, and a long gun's off hand stays on its fore end
  (`FORE_SHORT`); `visual_check.tscn -- <dir> --hold-clip-only` measures
  the same holds on the real meshes and armor (counting the armpit's
  fold apart), and `--hold-film-only` films them close up. Still open:
  the two-handed weapons and the heavy weapons (they keep the earlier
  holds), and in a sprint the upper arm's pad still brushes the side of
  the chest. The search that places the hand samples the upper arm from
  three quarters of the way down (`ARM_UPPER_AT`: sampled higher, it
  pushed the gun toward the head on a strafe and flicked the forearm on a
  jog); the elbow's swing after it (`_swivel_clear`, which leaves the
  wrist and the weapon where they are) samples it from just over halfway
  down too (`POSED_UPPER_AT`), so an elbow tucked into the side of the
  chest on the move swings out of it.
  A carried long gun keeps off the head:
  where its model comes inside a ball over the head bone (`head_clear_up`,
  `head_clear_radius`) as the head bobs ahead of the shoulders, the carry
  moves straight away from it (`WeaponArm._keep_off_head`, `_head_clear`;
  not while the gun is looked over, which shows it close on purpose).
  Crouched, the carry comes down and turns ahead, the stock against the
  chest inside the gun arm and the muzzle a little down (`carry_crouch_long`,
  `carry_crouch_sidearm` and their turns), and walking crouched it goes a
  little further out with the muzzle up (`carry_creep_long`), or the lean
  hides it under the first-person view; still off the
  face; and the spots the elbows reach toward come down with the chest and
  in over the knees (`WeaponArm._lower_elbows`, also in a slide). Set at
  standing height they winged both elbows out level with the shoulders. `gun_hold_tests.gd` keeps a carried rifle and
  sidearm off the head in every move (not yet in a slide, or for the
  heavy weapons, whose bulky boxes the check cannot judge).
  `_check_hip_after_aim_tap` measures the steadiness, and
  `gun_hold_tests.gd` the off hand on the gun, the gun on the aim and the
  gun in the first-person frame through every way of moving.
  The gun answers the way the body moves, not only its changes of speed
  (Caleb's stance pass: every gun natural to hold running any way and
  aiming on the move). `ActionPose.lean` is the body's velocity in its
  own frame in walk speeds, eased (`lean_rate`); strafing, the gun trails
  a little to the far side and cants its top toward the way you go,
  backpedalling it comes up and in toward the chest, going ahead it rides
  a touch low (`lean_offset`, `lean_turn`, sized by `lean_shift`,
  `lean_roll`, `lean_yaw`, less in a sprint). Carried it takes all of it;
  held up at the hip `hip_lean_share`; in the sights only the cant, by
  `ads_lean_share`, about the aim line (`lean_cant`, put on in
  `WeaponArm.hold_weapon` and `_aim_basis`), so the gun always points
  where it shoots and the sight stays on the eye. The stride's bob
  (`carry_bob`, with a small `bob_roll` of the carried gun) reaches the
  gun held up at the hip by `hip_bob_share` and the gun in the sights by
  `ads_bob_share` (`WeaponArm._ads_bob`, also taken out of the sights'
  correction `_ads_fix` so it is not fought): the first-person eye rides
  the sight, so in the sights the view bobs gently, not the sights.
  `tests/gun_lean_tests.gd` keeps it, and `gun_hold_tests.gd` holds the
  off hand and the aim through strafes and backpedals at the hip, in the
  sights and carried. See it with `--gun-stances-only` (every gun's
  sheet of moves from outside, behind and the eyes; `gif` for frames).
  The gun has weight in the hands, all view only and the same body in both
  views: the carry's sway spring (`ActionPose._update_sway`) also takes
  the view's pitch (`sway_pitch`) and the body's rise and fall
  (`sway_vertical`, a landing throws it down by `land_dip`), and moves the
  gun held up at the hip as well as carried; a shot (`ActorSkin._on_fired`
  calls `ActionPose.kick`) drives it back and tips the muzzle up on its own
  spring (`tip`), scaled by `Gun.model_kick`, never in the sights, where
  the view has its own recoil. A wall in front of the muzzle of a gun up
  at the hip draws it in and tips it up instead of letting it through
  (`WeaponArm._check_wall`, one ray against the world every other pose
  step, only for a body being posed with its gun up; `ActionPose.blocked`,
  `wall_back`, `wall_tip`). A heavy weapon (`heavy_tags`) must look heavy
  (Caleb's call): with one in hand (`ActionPose.heavy`) the sway spring is
  softer and slower and lags further (`heavy_sway`, `heavy_stiffness`,
  `heavy_damping`), footfalls drop it harder (`heavy_bob`), it comes up out
  of a carry or a lowered hold slower (`heavy_raise`), held still it heaves
  with the breath (`heavy_heave`), and on foot out of a sprint the hips
  sink and the body leans back against it (`Locomotion.heavy_drop`,
  `heavy_lean_back`); `tests/heavy_weight_tests.gd` sets each against a
  rifle, and `visual_check -- --heavy-weight-only` films a jog, a stop, a
  turn and standing still for a rifle beside two heavies. Skins exist only where `Look` runs, so none of
  it costs a server anything. All of it is read from velocity and the command, so
  remote players match, and it is the same body in both views.
  Keeping guns out of the body: the long guns' grip sits about half a
  metre ahead of the butt, more than the body's whole arm, so the hold
  moves the body to the gun. In the sights a long gun takes a cheek weld:
  the eyes come down and over onto the stock (`ActionPose.cheek_eye`; the body blades only a little on top of the gun stance, `ads_stance_long`, with the chest under 45 degrees off the aim and the head nearly upright, `gun_fit_tests.gd`: more stood it side-on with the head tipped over, which Caleb circled,
  added in `ActorSkin.eye_point`, so the sights and the first-person
  camera stay on them) and the head tips with them at the neck
  (`cheek_long`, `WeaponArm.cheek`), so the butt meets the shoulder
  instead of the neck; far enough over (`cheek_eye.x`) that the butt
  sits in the shoulder pocket outside the collar. Armor whose upper front
  stands proud of the chest further than light kit (the Bulwark's chest
  plate) would show at the bottom of the sights' view, so in the sights the
  eyes come forward over it on the stock (`WeaponArm.ads_forward`, from
  `_front_off` measured with the trunk's outline, `ads_front_from`,
  `ads_front_ahead`); the trooper frame and plates keep the eyes where they
  are. It is the eye point, so both views share it, and the first-person
  camera still hides only the head (`tests/ads_armor_tests.gd`, filmed by
  `--ads_armor-only gun=<id> frame=<id>`). A launcher
  (`shoulder_fired_tags`, the Helion and the Rail Lance) takes no cheek weld: its tube rests
  on top of the gun shoulder beside the head, its sight
  `ActionPose.shoulder_fired` from the eyes (`sight_aside`, used by
  `WeaponArm.sight_target` and the first-person camera alike), and the
  eye looks along its side. Stood at ease out of a fight a gun is held at the
  low ready in both hands (`WeaponArm` takes `low` as a carry), lower and
  tipped further down than on the move (`carry_rest`, `ActionPose.at_ease`),
  never hung from one hand by the clip, which ran it through the arm.
  `tests/visual/clip.gd` (`--clip-only`) shoots the upper body close up
  with each hold (`CLIP_AIM_ONLY` closer on the shoulder in the sights,
  `CLIP_WIDE` the whole body), and `tests/visual/gun_moves.gd` (`--gun-moves-only`)
  films a gun through the holds as frames for a GIF, from outside and
  from the eyes. A summoned weapon's bounds (`ActionPose.model_box`) are
  measured again once it has come together (`ActorSkin._update_materialize`):
  measured while its parts flew in, every aim after a summon was off the eye.
  Check leg changes by eye: `visual_check.tscn -- <dir> --gait-only`, the
  stand with `--idle-only`, and a rifle and a pistol carried on the move
  with `--carry-only`. One-shot moves with a blade out (the slide, each
  cut, the heavy, the kick, the guard) frame by frame with `--moves-only`
  (run it with `--fixed-fps 60`; `frames` saves every other tick from
  three sides, to string into a clip).
  Holstered weapons are worn, not hidden (`ActorSkin.stow_place`): a primary
  gun or two-handed weapon slung across the back, outside a worn back rig
  (on a jetpack or wing pack, clamped to the flush mag-lock rail on the
  pack's back corner instead, gun right and long blade left, turned back
  behind the shoulder blade so it never covers the arm (Caleb's call:
  mounts smooth and out of the way), leaning out in a slight V, so the
  heat gauge on its back stays in view; the rail is a flush
  lock strip on the pack's own back face: the rig model's "MountL/R" markers, and
  the skin rests the weapon's near side on the rail; an empty rail has
  nothing sticking out), a
  sidearm muzzle down on the right hip, and a one-handed blade on the left
  hip (with one there, a slung gun leans over the left shoulder instead,
  its stock by the right hip, so the two never meet; over a backpack a
  slung weapon hangs on the hips with the pack, so they keep apart however
  the back bends), each moved to sit snug over the body, armor and other gear under it
  (`ActorSkin._fit_worn`, see gear.md). These are view-only copies; the weapon's own node stays on the hand.
  The skin compares the final seated or flying transform before writing
  its root. An identical write dirties every descendant. The sling and
  the held model also keep their transforms while settled. Always compare
  against the actual node so a draw, dismount or displaced grip resets
  correctly. `idle_gear` counts child transform notifications.
  A switch is shown as the hand putting one away and drawing the next
  (`ActorSkin._update_switch`, reaching through `WeaponArm.override_point`),
  but only the view waits: the actor switches at once. The holster key (Z)
  sends `switch_weapon = ActorCommand.HOLSTER` and draws `Actor.last_drawn`
  again; it is an index, never a toggle, so it replicates safely. Check with
  `--holster-only`. A weapon can be freed while it is in the hand or part
  of a switch (a heavy banked at a depot from a vehicle's seat): every
  frame `_update_switch` drops what is no longer valid or worn from
  `_in_hand`, `_plan_for` and `_plan` with `is_instance_valid`, never a
  `!= null` test, since a freed weapon compares equal to null. Checked by
  `tests/bank_ride_tests.gd` (its skin half under a display).
- A gun's bounds (`ActionPose.model_box`) are kept once measured, so they
  are measured as the gun is held (`held_at`), whatever frame first asks:
  on its way out of a holster its model is turned toward how it is worn,
  and bounds taken then kept the carried gun jumping off the head
  (`tests/gun_box_tests.gd`).
- A reload is worked by hand (`core/visual/reload_motion.gd`, owned by
  `WeaponArm.reload_motion`). Keyed off the gun's reload clock, so it never
  changes how long a reload takes: the off hand strips the magazine, the old
  one drops and lies on the ground a few seconds (at most six at once), the
  hand takes a fresh one from the chest pouch, seats it and, from empty,
  racks the charging handle (`TACTICAL`, `EMPTY`). The gun's own
  "Magazine*" parts (or a fitted "magazine" node) leave the gun and ride in
  the hand, in the gun model's space so they never drift. The gun hand
  brings the gun in and cants its well toward the off hand
  (`ActionPose.reload_from_eyes`, `reload_tilt`). One body for both views,
  bots too. A pump shotgun is fed instead: shells come from the pouch two at
  a time and go up into the tube one after the other, then the fore end is
  pumped from empty. A revolver's cylinder swings out, its cases fall and a
  ring of rounds goes in from behind. The off fist is on what it works, not
  beside it: what the arm's reach left between them goes onto the next pose
  (`WeaponArm._settle_reload_hand`). A newly drawn weapon is held up at the ready for `draw_present` (a sidearm
  `draw_present_sidearm`, 0.45 s) before it goes low, and a sidearm's hip hold sits at `hip_from_eyes_sidearm`
  (-0.14 m below the eyes) so a pistol swap shows in first person too, from
  the same pose as third. Checked by `tests/reload_motion_tests.gd`
  and `view_match_tests.gd`.
- Setting off, pulling up and changing heading are posed over the clips
  (`Locomotion`, "ChangePace", `_change_pose`), because the body really gets
  up to speed or stops in about a tenth of a second and no clip can play in
  that time. `_change` is how far the velocity is from where it settles
  (`change_settle`), so it is nothing in a steady stride. It is worn as two
  key poses of [whole-body lean, trunk lean, hip drop]: `change_drive`
  leaning into the push, and `change_brake` sitting back against it with one
  foot `change_foot_ahead` of the other. A turn is some of both. The braced
  foot is set down only once the body has stood still a moment
  (`_change_still`), or turning straight back flicked it to the ground and
  up again. Less of it when aiming (`change_aimed`) and in a crouch, none in
  the air, in a slide, dodge, vault, blow or vehicle.
  The clips meet with the same foot down: `matched_phase` carries the stride
  from one gait to the next (run the other way for opposite directions, from
  `FOOT_DOWN`, each clip's share of the cycle with a foot on the ground: a
  new clip needs its entry), and `first_step` starts a gait from a stand
  with the back foot pushing. `choose_now` picks the clip from the velocity
  as it is, not smoothed, when a body turns straight back, which used to
  flash jog, walk and stand on the way. `start_blend` fades a gait in from a
  stand, and a run fading out under a stand keeps its pace (`_stand_pace`).
  Checked by `tests/gait_change_tests.gd`; measure over every point of the
  stride with `anim_bench.tscn -- --phases 8` (one run of a stop says little,
  the foot it stops on decides it) and film with
  `visual_check.tscn -- <dir> --gait-change-only`.
- Turning on the spot steps the feet round (`Locomotion`, "StepRound"):
  standing still, the feet stay where they are planted while the body
  turns over them, and past `step_round_from` (42 deg) they come round one
  at a time, each lifted `step_round_lift` and laid
  a little past square (`step_round_lead`); left turned less than that they
  square up after a moment's rest. The hips take `step_round_hips` of the
  turn between. As a foot lifts they sink `step_round_sink` and move
  `step_round_shift` over the standing leg, and the knee is told which way to
  bend: a standing leg is all but straight, and it swung round in one frame. A blow squares them up under it, and setting off,
  a roll, a jump or a crouch lets go of the plant. View only: the actor turns at once, as it always did.
- A foot on the ground holds the spot it came down on (`Locomotion`,
  "PlantFeet", `_plant_feet`, after every other pose of the legs): the clips
  only carry a foot evenly at the pace and heading they were made for, so on
  a strafe, setting off, pulling up or turning back the feet slid over the
  floor with the body. Down (its heel or ball within `plant_low` of the
  floor) a foot stays put, its heel rising over the ball at the leg's full
  reach, until the pose lifts it or leaves it `plant_most` behind; then it
  steps to the pose, lifted `plant_step_lift` if the pose does not lift it,
  and lands a share of what it trailed ahead (`plant_ahead`), so the next
  hold passes under the body. Of two feet down only one lets go at a time.
  It lets the feet be in the air, a roll, a kick, a slide, a ride, a keyed
  blow's own footwork, on a body posed less than every frame, and on one
  shown running where it stands (`_plant_stuck`: a test that holds the actor
  in place measures the clip alone). A steady run is left as keyed. View
  only. Checked by `tests/foot_plant_tests.gd`; `anim_bench.tscn -- --feet`
  prints each foot frame by frame, and `visual_check.tscn -- <dir>
  --foot-plant-only` films it over a ruled floor.
- The feet stand on the ground there is (`Locomotion`, "FitFeet",
  `_fit_feet`, right after "PlantFeet"): the clips are made on a flat floor at
  the height of the body's own place, so on a slope or a stair one foot hung
  in the air and the other was inside the ground. Two rays a foot (its ball
  and its heel, whichever is on the higher step) find the ground; the foot
  goes to its height and lies along it, no further up or down than `fit_most`
  (over a ledge it stays as posed), its knee pointed ahead only as far as
  the leg was moved (the body rests a hair over the ground, and a fighting
  stance's knees twitched as that came and went), and the hips come down as far as the
  lower leg needs (`fit_drop`, less running, where the trailing heel comes up
  for the rest). A step's edge passing under a foot is made up over a moment,
  and as steeply as the foot swings on (`fit_climb`, `fit_descend`). Hopping down a flight (`fit_hop`) the
  feet only keep out of the ground. A gun's stance, whose feet the clips left
  3 cm up, stands down the same way. On bodies posed at least every third
  frame; view only: hit zones stay those of a flat stand. A new pose of the
  legs on the ground goes before it and is made for a flat floor. Checked by
  `tests/ground_fit_tests.gd`; `visual_check.tscn -- <dir> --ground-fit-only
  [film]` shows it on a slope, a curb and stairs.
- A person is sized from the floor to the head (`Look.stand_model`): the
  rig's "Root" bone lies on the floor between the soles. Sized like a pack
  body, whose lowest bone is an ankle, everyone was 7% short and hung 10 cm
  in the air. A model with a floor bone of another name needs the same.
- Nothing jumps from one pose to the next. The rule for a change of pose is
  the one Gears of War's animators call inertialization: go to the new pose
  at once and let the leftover of the old one die away, never wait on a
  cross-fade (the move answers just as fast) and never cut.
  - `JointLimits` keeps it for a limb's roll about its own length
    (`_steady_turn`) and for the hands (`_steady_hand`): a turn of more than
    `turn_leap` or `hand_leap` radians a second faster than the frame before
    is carried as an offset and settled. Joints and hands stay where the
    pose put them; a hand on a gun's foregrip, or cutting with a blade, is
    never eased (`eased_hands`).
  - `MeleeClips` keeps it for a change of clip (`_leave`; melee.md, "A blow
    flows into the next pose"): the new blow runs from its first frame and
    only the old pose's difference from it fades.
  - When a gesture lets an arm go (a kick, a roll, a heal over), "ArmsFollow"
    has the arm follow on to its hold instead of appearing there.
  - The layers a dodge roll or a kick owns the legs through (the look, the
    fight stance, the brace, a heavy blow's sink) fade over `tumble_ease`.
  - A pose hook never reads back what the last frame's pose came out as and
    corrects from it: two hooks that did shook the chest by up to 39 deg a
    frame through punches (`WeaponArm._shoulders_back`, now measured from
    this pass's own head, `ActorSkin.eye_point_posed`).
- `tests/anim_bench.tscn` measures all of this: about 40 moves with each kind
  of weapon, the hardest snap (and the bone and frame), how far planted feet
  slid, and the frame the body first answered. Run it before and after any
  change to a pose, with the same moves both times;
  `--trace <bones>` prints a bone frame by frame and `--off <hook>` leaves a
  hook out to find which one a snap comes from. `tests/body_flow_tests.gd`
  holds the worst of it; `visual_check.tscn -- <dir> --body-flow-only` films it.
- One body moving together (Caleb: the limbs did not look joined through one
  skeleton). The pack's clips never move a collarbone (the shoulder joint
  stays within about 1 cm of its spot on the chest in every gait, armed or
  not), so every arm swung and reached off a frozen shoulder. The shoulder
  girdle (`core/visual/shoulder_girdle.gd`, owned by `WeaponArm` as
  `girdle`, its hooks "ShoulderGirdle" and "OffShoulderGirdle" just before
  each arm's reach) turns each collarbone after its arm, set against real
  shoulders (scapulohumeral rhythm): up by `raise_share` of the upper arm's
  raise past `raise_from` (ahead or out to the side; an arm swung back
  tips the blade rather than shrugging it), forward or back by
  `forth_share` (0.45; the mocap run's steadier arms left the
  collarbones short of real running at 0.3) of how far it points ahead or behind (a free arm swinging
  with a gait about its average swing, so a runner's shoulders keep their
  place on average), each capped and eased over `follow_time`. The
  arm's direction is the elbow's, or the hand's goal as far as a reach has
  the arm, and the reach is solved after it, so a hand still lands where it
  is sent. Under a pose laid over the arms after their reach (flight: a glide's
  swept arms, the hang under the jets, a takeoff) the collarbones go back
  to the clip's (`release`, by `ActorSkin._flight_arm_share`, before the
  limbs are kept clear of the rig): those poses are set whole per rig, and
  a shoulder raised or drawn back with a glide's arms went into the wing
  pack (`tests/flight_immersion_tests.gd`). A free arm swinging with a gait (no reach on it, on
  foot, no melee stance) also closes its elbow as it swings ahead of its
  average and opens it behind (`swing_bend`; real runners bend through 30
  to 50 degrees, the pack's clips about 15, the keyed run about 33) and is brought in past `flare_most`
  out from the trunk (plus what `Locomotion.arm_clear` gives armor; the
  sprint clip flared the elbows 33 to 45 degrees). Left out, because their
  own holds place the shoulders: the weapon arm in the sights, an arm whose
  hand is on a gun (its free arm still follows, the pistol sprint's
  pumping arm), and both arms while a melee weapon's arms are kept clear
  of the trunk (`WeaponArm._keep_clear` turns the collar itself). It runs
  on the one skeleton every view sees, for players and bots alike. Measured
  against real running by `tests/body_unison_tests.gd` (each free arm
  still swings against the leg on its side as much as the clip has it,
  its elbow bends with the swing, its
  shoulder travels with it, its elbow stays in, and the shoulders' average
  spot stays the clip's; `girdle.enabled = false` gives the clips' own to
  compare); see it with `visual_check.tscn -- <dir> --body-motion-only`
  (every move bare and with each kind of weapon, `noclear` for no armor
  clearance).
- A hit makes the body flinch (Caleb's pick from the pack: the Universal
  Animation Library's hit clips, `Look.HUMAN_ANIMS` "hit_chest",
  "hit_head", "hit_stomach", "hit_left", "hit_right"). The authority marks
  each hit on the body it lands on (`Actor.hit_mark`, packed by
  `Actor._mark_hit`): where it landed (a headshot is the head, under
  `HIT_STOMACH_SHARE` of the eyes' height the stomach, high and off the
  middle a shoulder, else the chest; a melee blow by the side it is swung
  from, melee.md), which way it came from (the
  shooter, else the hit's place) and how hard (a share of full health, in
  four steps), under a count that changes with every hit. A hit with no
  place (the cold, a storm) or one a guard took marks nothing, and a
  client never marks one: the mark rides in every state entry
  (`NetSession._state_entry`, `WIRE_ACTOR_STATE`), so every view sees the
  same flinch. `Locomotion` (the "HitFlinch" hook, after the look, so a
  headshot snaps the head off the aim a moment) plays the clip as the turn
  each bone from the hips up makes away from the clip's last frame
  (standing again), the hips' share put on the lowest spine bone so the
  legs keep their stride, and the arms reach for the weapon after it as
  ever. The clips are made for a hit from the front; one from anywhere
  else turns them round about the up axis to come from there (a shot from
  behind throws the head forward). Scaled by the step
  (`flinch_strength`) and the place (`flinch_zone`: the stomach clip
  doubles right over, so half), eased in over `flinch_in`, an older one
  faded out over `flinch_out` when a new one starts; braced to
  `flinch_braced` aimed down the sights; none while knocked down (that
  has its own fall) or dead. First person's eyes ride the head, so a hit
  jolts the view by a few centimetres, never the aim: shots leave from the
  actor's eyes. Checked in `tests/hit_flinch_tests.gd`; see it with
  `--flinch-only` (`frames` for clips).
- Deaths (Caleb's pick after the footwork): a body falls the way the
  killing shot pushed it. The killing hit's mark stays on the dead body
  (`Actor._on_health_died`; a death with no place, such as the cold, a
  storm, Abandon or a blow a guard took, marks `Actor.HIT_NONE` instead
  of leaving an older hit), and a client takes it from the state before
  it kills the body (`NetSession._apply_state`), so every view drops it
  the same way. `ActorSkin._death_fall` reads it once: shot from the front
  half the body falls back (the pack's "Death"), from behind forward
  ("Death02", `death_forward`), and the whole body turns by up to
  `death_turn_most` (75°) so it goes down away from the shot; a shot
  square from the side falls back, turned. `Locomotion._turn_dead` turns
  the root bones about the actor's feet, eased in over `death_turn_time`,
  spine and all. A death with no place falls back, unturned. Checked in
  `tests/death_fall_tests.gd`; see it with `--deaths-only` (`frames` for
  clips).
- The hands at work (Caleb's second pick from the pack): a heal and a reach
  into a container show on the body, so a player healing or looting reads
  from across a fight. A heal under way (`Actor.heal_time_left`) puts the
  weapon away like the phone (`ActorSkin.healing`) and both arms play the
  pack's "heal" clip (Bandage) over whatever the legs do
  (`Locomotion.healing`); someone else's heal reaches a client in the
  state (`ActorCommand.STATE_HEALING`, since their pack is not on that
  machine), your own runs from your press. Looting a container (not a
  scrip pile) marks the body (`Actor.reach_mark`, carried in every state
  entry): a bag on the ground (`REACH_BAG`), a crate there (`REACH_CRATE`)
  or one up at hand height (`REACH_UP`), by `REACH_LOW`. `Locomotion`
  plays "pickup_low" (PickUp_Kneeling), "pickup_crate" (Chest_Open, cut at
  `reach_ends` so the lid is not lifted past the chest) or "pickup_high"
  (PickUp_Table) on the arms. Every one of them reaches with the left
  hand, so with a weapon in hand only the off hand plays and the weapon
  hand keeps its hold; empty-handed both do. A bag from a stand kneels the
  whole body (`Locomotion.kneeling`: the skin plays the clip, the rifle
  still in the right hand); on the move the back bends instead and the
  legs keep their gait. All of it is the "HealAndReach" hook, the last on
  the skeleton. Checked in `tests/heal_reach_pose_tests.gd`; see it with
  `--reach-only` (`frames` for clips).
- People are built from parts (`core/visual/human.gd`): an "appearance" names
  a build, four parts and colours. It is cosmetic only and never trusted:
  always pass one through `Look.clean_appearance` / `Look.set_appearance`,
  which is safe on a headless server. Every person is one of four
  detailed bodies (`Human.BUILDS`), `body_m.glb` and `body_f.glb` (the
  Superhero man and woman of Quaternius's Universal Base Characters,
  "Build A" and "Build B") and `body_rm.glb` and `body_rf.glb` (the
  pack's leaner Regular man and woman from the Source tier,
  `ubc_source/Regular_*_FullBody.gltf`, "Build C" and "Build D", built with
  the same Standard-tier hairstyles so every style and beard works on all
  four, and `--old` the old body of the same sex). A Regular build is in
  the `FAMILY` of its Superhero pair: it wears the same outfits and
  starter clothes and owns under the same outfit ids (`Human.outfit_id`),
  so an outfit bought on one body is worn on the other, and a world's
  crowd pool named for "m" or "f" is drawn on both bodies of the pair
  (`Human.random`). Every body is free to every player from the start
  (Caleb's call): a body is who the player is, not gear, and all four
  stand on the same capsule and hitbox, so `Human.player_look` never
  takes a build away; what is earned is what goes on it (outfits, armor
  paints, thruster trails). A new build needs its body built, its suit baked
  (`tools/suit_shape`), its body measured (`tools/body_fit`) and a line in
  `Human.BUILDS`, `BUILD_NAMES`, `OUTFITS`, `STARTER` and `HAIR`. All
  four are built offline by `tools/human_rig` (see the top of
  `build_rig.gd` for the command): the body cut into the four parts
  (`PartHead`, `PartBody`, `PartLegs`, `PartFeet`) on the game's bone
  names, the pack's hairstyles on the same skeleton, each vertex's rest
  place and hand share in CUSTOM0 (so `character.gdshader` draws patterns
  that stay on the body as it moves), and the clips. Never edit the
  `.glb` by hand: change the tool and build again. The clips come from the
  Universal Animation Library packs where they fit (`build_rig.gd`
  `CLIPS`; both libraries are the bought Source tiers: UAL1 with the
  8-way jog, crouch and crawl sets, UAL2 with the 8-way walk, the sword
  light and heavy combos, aerial sword, unarmed combos, vaults, wall runs,
  double jumps and the thrown-in-the-air set; every clip is in the bodies
  under its own name, ready for later passes). The empty-handed stand stands straight up (Caleb's call:
  every pack idle is a fighting stance with the feet staggered), so the tool
  builds it, "Idle_Stand" (`_stand`): the pack's A-pose, straight legs and
  feet under the hips, with the arms let down to the sides, the hands
  half closed. The game does not play that stand still: it plays the
  same pose with a breath laid on it (`tools/blender/clips/stance.py`,
  exported per build as `verge_stance_<build>.glb` and put in place of
  "Idle_Stand" by `Look.use_gait`, `STANCE_CLIPS`). Each breath (4 s)
  leans the chest back a little and lifts the collarbones, the neck and
  head take the lift back so the eyes stay level, the trunk drifts a hair
  to the side over the 8 s loop and the upper arms swing a centimetre
  or so out of step; the hips, legs and feet are the stand's, untouched.
  Its first frame is exactly the stand, so the body is sized, its hit
  zones baked and its armor fitted on the same pose as before. Caleb
  turned down a weight-shifted, re-keyed stand and the pack's idles
  (Dec 2026): keep the pose, add only life (`tests/stance_clips_tests.gd`).
  The body files' own "Run_Back" is
  the pack's jog (`JOGS`, which still builds it, the run and the strafes; the
  Blender ones below replace them all in the game), calmed for the
  first-person view (`_calm`): the hips keep `JOG_BOUNCE` of their rise
  and fall (from 24 cm to 8 cm, about the gun run's) with the legs bent
  again to reach where the clip put the feet, the trunk keeps `JOG_SWAY`
  of its roll about the cycle's average (the hips' shift side to side
  too: the view swayed with it), and the cycle is slowed by
  `JOG_STRETCH` so a sprint lengthens the stride (the jog covers twice
  the ground a step of the old trot did). It is narrowed too (Caleb found
  it too wide): each foot lands `JOG_NARROW` nearer the middle (15 cm
  apart, not 23) and the arms swing `JOG_ARMS_IN` closer to the sides.
  The forward run and the sprint the game plays are not the pack's: they
  are keyed in Blender (`tools/blender/clips/gait.py`, exported per build
  as `verge_gait_<build>.glb` beside the melee clips) and put in place of
  "Run" and "Sprint" in each body's library as it is built
  (`Look.use_gait`, `GAIT_CLIPS`). The walk, the slow run, the run, the runs back and the sprint are posed from
  scratch (see "The walk's and the slow run's key poses", "The run's key poses", "Running backward and on the diagonals" and "The sprint's key poses" below).
  The run came from motion capture before that and the strafes still do
  (CMU's free database, `assets/LICENSES.md`): Caleb wanted it symmetrical,
  with the limbs swinging as a real runner's and never a speed walk, which
  hand-keyed curves did not give. `tools/blender/mocap/gait_cycle.py`
  cuts every stride out of the capture files, averages them, mirrors the
  left half onto the right half a cycle later (so both sides swing exactly
  alike) and keeps only the first few harmonics (a seamless loop, no
  jitter), and writes a small table of where the ankles and hips go and
  which way the upper arms and forearms point against the trunk
  (`tools/blender/clips/mocap/cmu_jog.json`, `cmu_run.json`). `gait.py`
  turns that into keys (`_from_mocap`, with a lean, the arms brought a
  little ahead, `ARM_AHEAD`, and the forearms a little less across), and
  the keyer lays them on each body with its own IK: `absolute_legs` (the
  feet and hips where the runner had them, scaled to the leg, knees
  pointing where the hips do), `hands_from_shoulder` (the fists hung off
  each body's shoulders), `keyed_elbows` (the elbow poles from the
  capture, on both sides alike) and a `pelvis` key (the hips turn and drop
  against the chest). Both feet are off the ground a real part of each
  stride (`tests/run_form_tests.gd` asks at least 15% on the jog and 25%
  on the sprint), and each joint's swing (thigh, knee, upper arm, elbow)
  must reach a runner's range, match its other side within 4 degrees and
  run half a cycle behind it. The capture's smoothed feet dip through the
  time they are down; `gait.py`'s `_plant` lays each flat on the floor and
  sends it back at an even pace (`PLANT`, `PLANT_EASE`), so the feet stay
  put. Every cycle is keyed at the speed the game plays it (Caleb: the jog
  and run looked completely off). A body's shape changes with its speed,
  not only its tempo: the first cycles were a jogger at 3.4 m/s and a
  runner at 4.2, played 1.6 and 1.7 times faster with the stride
  stretched up to 1.7 times to cover `Actor.walk_speed` (6 m/s) and
  `sprint_speed` (9.5), which read as a jogger in a hurry. The strafes come
  from the faster capture (`cmu_run.json`; `cmu_jog.json` is kept for a
  slower pace, should the game get one) and `_from_mocap`'s `pace` keys
  it for its own speed: the cycle's length is a runner's at that speed
  (16 frames for a strafe), `_table`'s `stance` bends the capture's time
  so a foot is down only as long as it is at that speed (`_retime`, the
  same bend every half cycle so both feet, the hips and the arms stay in
  step), the planted foot goes back under the hips at exactly `pace`,
  the foot trails only `trail` of the capture's way once it has left the
  ground (further and the leg dragged out straight behind), the heel
  comes up as the foot passes behind the hips and the foot then turns
  with the shin (`_shin_lean`, `ANKLE_FOLD`, `HEEL_UP_BEHIND`: left flat
  or capped, the ankle folded past its range and `JointLimits` clamped
  it up to 19 degrees a stride), and the lean, heel lift, knee drive and
  arm swing are a faster runner's. The clip says what pace it is keyed
  at (its marks' "pace", which `Look.use_gait` puts on the clip and
  `Locomotion.setup` plays it by: read off the feet, the two or three
  frames a foot is flat at this speed are mostly its landing and push,
  and it read a third slow). So each plays at its own speed and its own
  stride (`tests/gait_pace_tests.gd`: played between 0.9 and 1.15 of as
  keyed, stride 1.0, a runner's cadence), and `SprintStride` has nothing
  to stretch. A new movement clip is keyed at the speed it will play at,
  never retimed in the game. The run and the
  sprint are marked
  "grounded", and `Locomotion`'s settle (made for the pack's hopping
  clips) leaves them whole (`_settle_keep`). The fists swing on an arc
  eased in short of the arm's reach (`soft_reach`) and bend off the
  forearm eased toward the wrist's limit (`soft_wrist`): clamped hard,
  the pumping arm stopped dead at either and then snapped on, which
  `tests/hold_steady_tests.gd` caught as a twitch at a sprint. Change them
  in `gait.py` (or a new capture through `gait_cycle.py`) and export
  again; `tests/run_feel_tests.gd` and `tests/run_form_tests.gd` measure
  them, and `visual_check.tscn -- <dir> --gait-draft-only` films them
  from the side and the front, bare and with a rifle (`--kits`, `--gaits`,
  `--views`, `--frames` pick which; add Godot's `--rendering-method
  gl_compatibility` on a machine with no graphics card, about ten times
  faster).
  The run's key poses. The run is written the same way as the sprint
  (below), at 6 m/s: 3.3 steps a second, each foot down a quarter of the
  stride. The one before it (a 4.2 m/s runner's capture bent to 6) ran
  sitting down: the thigh pushed only 13 degrees back and the knee was held
  over 30 through the whole step. In the game (`tests/run_form_tests.gd`) the
  thigh drives to about 56 degrees and pushes 26 back, the knee folds to
  120, and the trunk leans about 15 degrees with `jog_lean`, less than the
  sprint. The first version of it still looked like the old jog to Caleb
  beside the new sprint: it ran low, the knee bent about 50 degrees under the
  body, the chest square, and the hands stayed up in front of it. Now the
  hips ride 1 to 2 cm higher, each foot lands nearer under them and is down a
  little less, the heel comes up behind, the arms swing about 82 degrees from
  the hip pocket to the chest (the sprint's 94), and the shoulders turn 11
  degrees each way against the hips' 8. The thigh is held up late and comes
  down as the foot lands: left to drop early, the foot skimmed in low over
  the ground and slid on the first step off (`tests/foot_plant_tests.gd`).
  The knee folds no sooner after the push off than it does, or the foot
  flicks up in a frame (`tests/jump_land_tests.gd`).
  The arm's joints keep their own time, on the run and the sprint. Keyed to
  turn round together, the elbow opened all the way to the back of the swing
  and the arm went like a stiff paddle. In the captured runners
  (`cmu_run.json`, 4.2 m/s) it is straightest as the hand passes the hip going
  back, about a quarter of a stride before the arm is furthest back, and bends
  again behind the body: 96 degrees, then 110. So the "elbow" keys have their
  low there, not at the back (an elbow that only follows the shoulder late is
  wrong for a run), and `cycle`'s `hand_trail` turns the hand to where the
  forearm pointed that share of a stride ago, so a loose wrist trails by 7 to
  10 degrees each way. In the game the elbow goes 90 to 95 on the run and 80 to
  89 on the sprint, which opens it further by choice: there is no capture at
  that speed. All of this is seen on a free arm only. `tests/arm_timing_tests.gd`
  holds it, and also that the head stays steady in every gait and that every
  gait clip joins its own start without a jump.
  That shoulder turn is for free hands. With something in them, or the watch
  raised, `Locomotion.run_chest_held` keeps 0.4 of it: with 7 degrees or more
  a carried shotgun's fore end slid in the off hand and the pistol's wrist
  bent past its range going into a sprint (`tests/hold_steady_tests.gd`,
  `tests/joint_limit_tests.gd`). A gun carried at a jog swings and rolls twice
  as far with the stride instead (`ActionPose.bob_carried`), but drops no
  further, or it bounces in the player's view (`tests/camera_tests.gd`).
  With a gun up the body plays `Verge_Run_Gun` (in place of "Run_Shoot"): the
  same legs, with the library gun run's chest, arms and head laid on them
  (`keyer.py`, a spec's "upper_from"), keeping its average hold and a quarter
  (`sway`) of its swing. The library's was keyed at 2.8 m/s, played over
  twice as fast with its stride stretched, and swung the chest 27 degrees each
  way under the gun. Both start with the left foot landing, so the strafes,
  which borrow its arms (`Locomotion.overlay_phase`), match its step.
  `keyposes.py`'s `LEG` is the leg as the rig has it, measured; pose new
  cycles for it. The sprint keeps `SPRINT_LEG`, the older guess it was
  approved with, whose hip joints sit 8 cm too low: its clip's legs come out
  straighter than its poses say and the settle bends them back in the game.
  The walk's and the slow run's key poses. Between about 1.5 and 6 m/s there
  was no clip: a gun aimed down its sights (3.3 m/s), a crate in the arms
  and most patrols played the 6 m/s run in slow motion, and a stroll the
  library's walk, keyed under 1 m/s, its knees bent all the way through. Now
  `Verge_Walk` (1.5 m/s) and `Verge_Jog` (3.3 m/s) are keyed the same way as
  the run, each with a twin for a gun up (`Verge_Walk_Gun`, `Verge_Jog_Gun`:
  the same legs under the gun run's hold). In the game
  (`tests/run_form_tests.gd`) the walk always has a foot down, lands on its
  heel with the toes up (`cycle`'s `heel` below 0) and the knee nearly
  straight, and the arms hang and swing; the slow run's thigh drives to
  about 38 degrees, its knee folds to 93, and it leaves the ground each step.
  `Locomotion.choose` picks by speed: a clip gives way to the next where both
  are as far off their own speed (`_pace_top`, about 2.2 and 4.4 m/s), so none
  plays further than 1.5 times off it (`tests/gait_pace_tests.gd`). The slow
  run stands in for the run going ahead, `Verge_Back_Slow` for it going back;
  the side clips stay.
  Speeding up to a run or stopping from one never passes through the slower
  clips. A gun up takes the twin clip, never the overlay
  (`_overlay_upper`), which costs every body it is laid on. A new pace needs
  its key in `JOG_KEYS` or `WALK_KEYS`, its twin in `GUN_KEYS`, and both in
  `Look.HUMAN_ANIMS`, `Look.GAIT_CLIPS` and `ActorSkin.GAITS`.
  Sprinting, a long gun's pull toward the off shoulder
  (`WeaponArm._reach_pull`) is taken up softer (`reach_pull_gain_sprint`):
  at the full gain the gun and both arms hitched once a stride.
  The crouch's and the slide's key poses (`tools/blender/clips/crouch.py`,
  exported as `verge_crouch_<build>.glb`, put in place of the library's by
  `Look.CROUCH_CLIPS`). The library's crouched walk was a creep with the hips
  half way to the floor, lifted and played over twice as fast: short
  scuttling steps. Ours is keyed at `Actor.crouch_speed` (3 m/s) at the
  height the game crouches: long low steps on a level pelvis, the heel coming
  up early because no ankle folds flat under a knee that bent. Sideways it is
  the same walk with the hips turned 50 degrees into the travel, as the
  running strafes are. The library's slide lay flat on its back, the head at
  knee height and well under the player's own eyes. Ours sits on the right
  hip, that leg folded with its knee out, the left reaching ahead on its
  heel and the chest curled forward, so the head is where the eyes are
  (`slide_eye_drop`). The pelvis rolls onto the hip it sits on: without that
  the folded thigh turned out 110 degrees, past what `JointLimits` lets a hip
  do (50), and the game bent it back. The arms in these clips are never used.
  Easing any of them on or off, each foot goes straight from where it was to
  where the clip has it, stepping over the ground (`_lay_move`): blended by
  the joints' turns alone, the feet swung through the floor. A slide into a
  crouch keeps the slide's legs until the crouch's are all the way in, or the
  taller stand showed through between them and the body bobbed.
  `tests/crouch_slide_tests.gd` holds all this; `visual_check.tscn -- <dir>
  --gait-change-only --moves crouch_walk,slide,slide_stop,slide_crouch,...`
  films it.
  The jump's and the landing's key poses (`tools/blender/clips/jump.py`,
  exported as `verge_jump_<build>.glb`, put in place of the library's by
  `Look.JUMP_CLIPS`). The library's jump gave the legs one split pose, held
  from the push to the ground, under a stand's upper body. Ours are a jump on
  the spot, a running leap off either foot, a long fall, and a soft and a
  hard landing. None plays on a clock: `_advance_air` lays each at the point
  the body's own rise and fall has got to (0 the foot leaving, 0.5 the top, 1
  the ground, found by a ray while falling near a viewer), so the same poses
  fit a hop, a full jump and a drop. A jump shows at once
  (`ActorSkin.leapt_from`); a step down still waits `air_grace`.
  A leap (`leap_from`, and its travel no further than `leap_side` off the
  nose) leads with the leg that did not push off (`leave_ground`), reaches
  for the ground with it and hands it to the run: `first_step` starts the
  cycle at that foot's landing. The lean is in the pose (`air_lean`), so the
  skin does not tilt a person too. Running on, a landing is only a dip in the
  stride (`land_run_squat`); stopping, the knees take it, deeper and for
  longer the harder it was (`land_depth`, `land_time` to `land_hard_time`);
  a step down has no landing pose, only a little give (`land_light`).
  With empty hands the whole body is laid; with a weapon only the hips, the
  legs and the lean, the arms keeping its hold and a sprint's carry. A gun's
  or a fighter's stance gives way meanwhile (`_stance_share`). "FitFeet" lets
  go of the ground at once in a jump and as it is left behind in a fall
  (`fit_let_go`), or it held the feet down at the push and pulled the knees
  to the chest in a long drop. `tests/jump_land_tests.gd` holds all this;
  `visual_check.tscn -- <dir> --gait-change-only --moves
  jump,jump_jog,jump_sprint,jump_stop,drop,drop_run,...` films it.
  Running backward and on the diagonals. The library's run back was keyed at
  3.9 m/s and played at 6: bolt upright, the legs split wide fore and aft.
  `Verge_Back` (6 m/s) and `Verge_Back_Slow` (3.3 m/s, a gun aimed down its
  sights) are posed like the run (`cycle` with `pace` below 0), each with a
  twin for a gun up. Running backward is not a run in reverse: steps are
  quicker and shorter (3.7 and 3 a second), the body sits a little and leans
  over its toes, the foot lands behind on its ball with the knee bent, comes
  down flat and pushes off out in front, and the thigh goes 42 degrees ahead
  and only 18 behind (`tests/run_form_tests.gd`). Slow, the feet only skim the
  floor, so an aimed gun stays level. Under about 2.2 m/s the walk plays in
  reverse, which is what backing up at a stroll is. `run_lean` adds no lean
  going back: the clip has all of it. A diagonal has no clip of its own: it is
  the run or the run back with the hips turned 45 degrees into the travel and
  the chest kept on the aim (`twist`). A strafe turned that far ran with its
  hips square and its legs crossing, and a forward diagonal used to take
  whichever was playing before, so a strafe costs more both ways off its own
  heading (`strafe_ahead_cost`, `strafe_back_cost`;
  `tests/gait_pace_tests.gd`). `--gait-draft-only`'s `--gaits` films them
  (`back`, `ahead_left`, `back_right_slow` and so on); run it with Godot's
  `--fixed-fps 60`, or a busy machine skips poses between frames.
  The sprint's key poses. Caleb asked to strip the old sprint and make our
  own so it looks normal: it was the run's capture (a 4.2 m/s runner) bent
  to 9.5 m/s, hunched 23 degrees over, its elbows never ahead of the body
  and its knees hardly lifted. The new one is written in
  `tools/blender/clips/keyposes.py` (`cycle`), as a handful of poses of one
  leg and one arm in joint angles, so each can be held up against a real
  sprinter's; the other side is the same half a cycle later. The foot on
  the ground is not posed: its ball goes back at exactly `pace` and the leg
  is solved to it, and one closed smooth curve a joint carries the leg in
  and out of that. In the game (bare, `tests/run_form_tests.gd`) the thigh
  is driven up to about 62 degrees and pushes 32 back, the knee keeps 20 to
  115, the hand pumps from the hip pocket to the shoulder, each foot is
  down about a tenth of a second at 4.3 steps a second, and the trunk leans
  about 17 degrees with `run_sprint_lean` (real sprinters run nearer
  upright; Caleb wants the lean seen). The knees lift the feet higher than
  a run's, which `tests/run_feel_tests.gd`'s "flight" allows for the
  sprint; the hips themselves ride only about 5 cm up and down. Clips from
  `cycle` are keyed at twice Blender's 30 frames a second (`RATE`, the
  marks' "rate") and played back that much faster (`Look._speed_up`): with
  14 frames a stride each limb changed speed all at once at every key. The
  leg that pushes off must not be asked to reach too far: past its length
  it snaps straight, so stand the hips a little lower, land the foot nearer
  or keep it down for less. A sidearm's sprint carry
  (`ActionPose.carry_port_sidearm`) is set to the chest's turn in this
  clip: turn the chest more and the gun wrist bends past its range
  (`tests/joint_limit_tests.gd`). A long gun's (`carry_port_long_turn`) is
  turned as far across the chest as it is so the off hand keeps the fore
  end through the chest's whole swing: turned less, the gun was pulled in
  each stride and the off arm twitched (`tests/hold_steady_tests.gd`).
  The strafes are keyed the same way (`Verge_Strafe_L`, `Verge_Strafe_R`,
  put in place of "Run_Left" and "Run_Right"): the library's was a side
  shuffle at 1.5 m/s with the hips turned away from the travel, and played
  2.3 times faster its legs trailed the body by 25 to 33 cm. Nobody shuffles
  sideways at 6 m/s, so a strafe is the run sent sideways (`gait.py`,
  `_sideways`): the feet run along the travel, the hips (`STRAFE_HIPS`, 50
  degrees), knees and feet turn into it, and the spine gives the hips' turn
  back over its three bones (a spec's "untwist") so the chest stays on the
  aim. The clip's marks also say which way it goes ("heading") and which
  way its legs face ("legs_yaw"). `Locomotion` reads both: whatever bends a
  knee or keeps the feet apart goes by the way the legs face
  (`_legs_face`), never by the actor's front, or the knees bend outward. In
  the fighting stance the legs so pass each other as a runner's do, kept
  `fight_feet_apart` across the travel. Slower than it is keyed (down the
  sights) a strafe takes shorter steps too (`_shorten_stride`). The hips
  have no turn left for going backward as well, so a backward diagonal
  plays the backpedal (`strafe_back_cost`). An aimed gun's stillness
  (`_hold_upper_still`) holds the spine as it stands in the body, not on
  the turning hips. Checks: `tests/strafe_form_tests.gd`;
  `visual_check.tscn -- <dir> --foot-plant-only only=strafe,strafe_left
  follow` films them from close by.
  The clips the game's gun poses are tuned on (the
  relaxed stand under a gun, the gun holds and the run with the gun up,
  the sword) are the old bodies' own, carried across from `rig_m.glb` and
  `rig_f.glb` (`_retarget`); the pack has no rifle clips. The old hands
  have a metacarpal bone the new ones lack, so the old `Index2` (the
  knuckle) drives the new `Index1` and so on out (`_old_bone`), and a
  finger tip with no old bone holds its rest. Those old
  stands spread the new bodies' feet wide and bow the knees, so a gun held
  low and a blade out stand on the relaxed stand's legs
  (`ActorSkin.LEGS_FROM_STAND`); the blade's ready stance is the fighting
  pose's stagger on top (`Locomotion.fight_*`). The fighting stance is never
  still (Caleb: the stances looked stiff): at ready the shoulders sway and
  the chest breathes (`ActionPose.stance_breath`, `stance_sway`, each body
  on its own beat), half as much behind a guard and not at all through a
  windup, swing or reel. A light's follow-through is held for
  `ONE_HAND_RECOVER_HOLD` of the recovery, and once a cut is over the arm,
  the shoulders and the blade in the fist settle back to the ready hold at
  `settle_rate` rather than snapping to it (`_cut_hold`); a light cut turns
  the shoulders further and steps in further (`step_light`), so the body
  commits to it. Checks: `melee_stance_tests.gd`. A swing plays the old
  body's slash clip for its arms only: its legs are the relaxed stand's
  too, stepped by the footwork (the old clip's legs flared one out). Any
  knee `_sink` bends (the crouch, the fighting stance, a landing) bends
  forward over the toes and a touch out (`knee_out`), never the way the
  clip's relaxed knee happened to point. A gun raised to shoot
  takes its legs from the relaxed stand too (its clip stands right foot forward) and stands left foot forward over it (`Locomotion.gun_stance`); the sights' relief is unchanged (`ads_tests.gd`). Worn armor
  gets room: `Locomotion.arm_clear` (meters, 0 bare; set by whoever
  dresses the body in a frame) swings each upper arm out so the elbow
  clears the plates and pouches by that much, before the weapon arm
  reaches for its grip (`_clear_arms`). With a melee weapon out the arms
  are kept out of the trunk and its armor through every swing (Caleb's
  call: no arm through the armor in any swing, held naturally), in
  `WeaponArm`: the skin teaches it the trunk's outline whenever what is
  worn changes (`ActorSkin._teach_arm`, `WeaponArm.learn_trunk`: radii
  round the chest bone, slice by slice, from the trunk's skin and every
  piece hung off the arms, pulled in where the arms at rest lie; where
  the outline is empty, a bin pulled in to nothing or past its top and
  bottom, the search (`_clear_cost`) reads an arm as clear by any
  distance, never touching: read as touching, `clear_margin` made it turn
  a knife's elbow out at rest to dodge empty space beside the trunk, and
  the turn unwound through the overhead cut and bent it,
  `tests/melee_orientation_tests.gd`; the elbow's swing (`_swivel_clear`)
  still reads it as touching and holds its turn there, or a pistol's
  upper arm eased back into the chest's side on a strafe,
  `tests/hold_steady_tests.gd`). Bare hands, whose covering elbow lies right
  by the ribs, are reckoned finer (`_close`): the outline eased between two
  bins (`_between`), the upper arm as thick as this body's own (`_slim`) and
  an armor pad only at the elbow it is worn on, or a woman's covering elbow
  was lifted level with the shoulder off a chest it did not touch
  (`tests/fist_flow_tests.gd`). Before
  each arm reaches (`_keep_clear`) the weapon hand rides the chest's lunge
  (`_ride`: a step in leans the chest into where the hand was), a free off
  hand rides its turn too (`_ride_off`, every frame, cleared or not: held
  in the actor's frame it was left behind as the chest leaned into a cut
  and folded into the shoulder), a hand in front is held out by
  how far the armor stands off the chest (`_bulk`), and then a step a
  frame toward the least that clears it: the elbow's pole turned, the hand
  out, the shoulder forward round its collarbone (as anyone holding
  something in both hands does), each eased back once not needed; held
  (out of a fight: no attack wound up, swung or just recovered from,
  `_quick`, `fight_linger`) each comes in slower (`clear_hold_turn_rate`,
  `clear_hold_push_rate`, `clear_hold_forth_rate`; of these a gun takes the
  turn's, and the push's for its weapon hand), the ride and the
  armor's stand-off are the same whether the reach is easing in or not
  (the stand-off comes in as far as the reach has: taken in whole, a
  jogging guard's hand jumped by it the frame the reach began), and the
  elbow's swing round out of the trunk (`_swivel_clear`) speeds up and
  slows (`clear_swivel_accel`) rather than starting at full pace, goes out
  from the body first, and lets go only once clear for `clear_swivel_wait`,
  longer than half a stride (a gun's weapon hand after
  `clear_swivel_wait_gun`: held out longer, its elbow came in late going
  into a sprint and bent the wrist past its range). Held in
  tight, a hand is eased out to at least `fold_least` of the arm (from
  `fold_from`): folded right in, the elbow swung wide for every
  centimetre the hand moved. No arm
  locks out straight (Caleb: the melee looked janky, a puppet's stiff
  arms): past `soft_from` of its length a hand is eased in toward
  `soft_most` (the weapon hand) or `soft_most_off` (a free off hand), never
  past it (`WeaponArm._soft_reach`), except the weapon arm through the cut
  itself (`_cutting`, from the swing's lead to well past the hit), which
  drives out as far as the cut takes it so its path keeps the edge
  leading, and the empty hand a clip swings, which goes as far out as it is
  keyed (beside a one-handed blade, axe or knife: `melee.md`, "The empty hand
  beside a one-handed weapon"). Any other empty off hand held up as a guard
  closes into a loose fist (`guard_curl`), never a flat open palm.
  A weapon hand asked for right in front of the face (a backhand's windup
  drawn across the chin) is taken down under it (`WeaponArm._clear_of_face`,
  a zone in the eyes' frame, `face_clear_*`, eased at every edge), so the
  forearm never fills the view from the eyes; the same pose in every
  view. A body struck by a blade is knocked away from the blow, chest and
  head, and springs back (`WeaponArm.flinch`, a spring stepped in short
  slices, `flinch_kick`, `flinch_stiffness`, `flinch_damping`), never a
  body seen from inside it (`ActorSkin.worn_view`). Only a
  body posed every frame searches (`WeaponArm.fine`); one posed less often,
  far off or out of frame, keeps what it last found and only eases. Both
  hands on a handle never move off it (the off arm could not follow),
  so a two-handed technique's keys (`ActionPose.techniques`: `cut`,
  `chop2`) keep both hands ahead of the chest themselves: a windup no
  further back than about the chest's front, a follow-through that
  finishes well out in front of the far hip, and the hammer and spear
  carried out from the body (`WeaponArm.carry_point`), since the off hand
  on the handle sits nearer the body than the weapon hand. A spear's
  thrust still draws well back first (its windup, `melee_viability`).
  Through a kick the body leans hard over its leg, so a weapon carried in
  both hands is held out with the chest, turn and all (`_kick_ride`,
  eased by `kick_ride_rate`), its off hand following on the handle; a
  katana keeps its held-ready hold (ridden, its off arm folded in).
  Once both arms have reached, an elbow still inside is swung round its
  shoulder-to-wrist line out of it (`_swivel_clear`), the wrist kept as it
  was. In a fight it looks all the way round for the nearest swing that
  clears it, not only as far as it can swing in a frame: a swing left from
  the start of a cut held the arm in the armor on the way out. Measure the real meshes with `--swing-clip-only` (every melee
  weapon, frame and swing, frame by frame; the skin is read in the
  skeleton's modified pose, inside `skeleton_updated`); compare with the
  arms left alone through `--moves-only armor=frame_bulwark noclear`;
  `tests/arm_clear_tests.gd` keeps it. The cleft between the
  glutes is filled most of the way out in the mesh (`_fill_cleft`, Caleb's
  call), so the armor is fitted to the filled body. A
  body is sized in its relaxed stand (`stand_legs`), never in an idle that
  bends the knees or spreads the feet, or the whole body grows. A glide lays the
  body out over the relaxed stand too: the pack's idles turn the chest,
  and the wings hang from it. Carrying a clip
  across keeps each bone's turn; limbs are bent to point the old way, the
  trunk and collarbones are not (bent, the chest tips and the long
  collarbone shrugs the shoulder up), and a collarbone's turn is scaled by
  how much longer it is. A foot is placed relative to how it stands in the
  old idle (the old feet are IK bones that lie differently), and a finger
  takes only how far the old one curls, about its own curl axis from the
  pack's closed hand (turned over whole, the fingers splay into a claw). The hair is its own choice on either body: a
  hairstyle (`Human.STYLES`, "shaved" for none) and facial hair
  (`Human.FACIAL`), all free, picked apart from any outfit; a look saved
  before that keeps its head outfit's old hair (`Human.HAIR`,
  `_legacy_hair`, which only ever maps to a pack mesh worn whole). The brows
  and lashes take `Human.BROW_COLORS`, a natural shade under every hair
  colour, never the dye. The bodies' textures import compressed for video
  memory (`compress/mode=2`; skin and eyes in high quality, normals as
  normal maps): about 70 MB for all four builds, 312 MB before. Styles
  beyond the pack's six are cut from its meshes by `HeadShape`
  (`core/visual/head_shape.gd`, named "Hair_Long:bob"): a cut only drops,
  folds or moves what is there, dropping strands and buns as whole pieces
  so it never opens a hole. A face shape (`Human.FACES`) moves the head's
  skin, brows, hair and beard by one smooth field set around the eyes, in
  the head bone's space (the pack's hair is bound from the first build's
  head), so a beard follows its jaw; the eyes move whole and the neck's
  open edge stays put (`SEAM_FREE`), so the head still meets the body. Cut
  and shaped meshes are made once per build and shared; the worn hair
  nodes are named `Worn_<mesh>`. The eyes take a chosen iris colour (`Human.iris_for`:
  `character.gdshader` tints only the disc in the middle of the eye's UVs,
  `iris_centre`, `iris_radius`). The suit is cloth, not paint on the bare
  body (Caleb's call: it hugged every curve): `SuitShape`
  (`core/visual/suit_shape.gd`) reshapes the torso and legs meshes at rest
  into cloth hung over the body (each slice filled to its hull, draped from
  the chest and seat, what stands out at the front and back eased back,
  `SLACK` off the skin; shoulders, arms and below the knee left alone),
  then lays the seat over as one piece of cloth (`_seat`, after the
  smoothing, which would sink a narrow fill back in): behind, the trunk and
  both thighs share one hull per slice from the crotch up, so the cleft
  between the cheeks does not show, and the cloth hangs from the cheeks
  down the back of each thigh (`DRAPE_SEAT`) over the crease, never toward
  the other leg. The pressed-flat faces there take the cloth's normal, and
  the normals are summed over the torso and legs together so their seam
  at the waist shades as one,
  then cuts all four parts again along clean lines (`_recut`: the collar,
  the waist at `hip + 0.1`, the ankle at `ANKLE`), splitting the triangles
  across each, since the body file splits them triangle by triangle and
  two parts in different colours met in saw teeth
  (`tests/body_seams_tests.gd`; look with `--body-seams-only`). All of it is
  baked offline into `suit_<build>_<part>.res` by `tools/suit_shape` and
  swapped in by `Human.build`. Re-bake whenever the bodies or `suit_shape.gd`
  change, then re-measure with `tools/body_fit` (which measures the suited
  body) and run `tools/armor_fit/clip_check.tscn`. The shader draws a
  fatigue kit on it (`suit_kit`: a belt at `belt_y`, cargo pockets down the
  outer thighs, knee pads, a shoulder yoke), prints a chosen pattern on
  it in shades of its own colour (`suit_pattern`, `Human.PATTERNS`:
  woodland, digital, tiger stripe, splinter, from the rest body so it stays
  put; gloves stay plain) and keeps only a little of the
  body's normal map. An outfit no longer swaps meshes: it picks
  the suit's style and colours, unless it is modelled (`Clothes`, below).
  The style (Caleb asked for real styles, not only a colour) is
  `Human.SUIT_STYLES`, outfit -> [cut, cloth,
  second colour]: the cut (`suit_cut`, `suit_style` in the shader) lays
  out panels, seams, pockets, stripes, piping and trims on the rest body
  (tactical kit, pressure suit, field jacket, hoodie, track suit, leather,
  work bib, formal, Breton, warlord, hi-vis, sellsword, mystic, envoy; the
  boots their own `BOOT_CUT`), and the cloth (`suit_material`,
  `suit_weave`) is the weave and sheen (hex weave, canvas, knit, leather,
  satin, quilted, rubberised, denim, worsted, linen, channel quilting).
  Each part is its own surface, so a top and legs of different outfits
  mix; every cut draws the whole body and a part shows what falls on it
  (the top's lowest edge is `hip + 0.1`, where the torso mesh ends). A
  style sits on either build through `Human.body_marks` (`suit_trunk`,
  `suit_arm`, `suit_leg`, from `BodyFitData`'s bones). Its second colour
  is a shade of the suit's own (`Human.second_shade`), so a dye, the trim
  colour (`Human.TRIM_COLORS`, the Mirror's "Trim colour") and an armor
  paint all carry through it. A style is drawn only in the shader, never
  in the mesh, so it cannot change the suit's shape or poke through armor,
  and it is the same in first and third person. Check it with
  `visual_check.tscn -- <dir> --suit-styles-only`. The feet are boots,
  not bare feet: `BootShape` reshapes the feet part at rest into a boot's
  last (a rounded shell over toes, arch and tendons, the toe smoothed
  harder), once per build as it loads, leaving the part's top where the
  legs meet it and the bones alone; its rest places (CUSTOM0) move with the
  shape, so the sole's lines run round the boot, not over the bare toes. What the boot looks
  like comes from the feet outfit (`Human.BOOTS`, outfit -> [height up
  the shin, kind]: combat, trainer, dress shoe, tall riding boot,
  pressure boot, wrapped; `boot_style` in the shader, `suit_boot` and
  `suit_boot_color`, set by `Human.boot_for`). The shaft up the shin is
  painted on the legs, so a boot never changes the legs' shape and armor
  fits over it as before. `SUIT_BARE_FEET=1` renders the old feet to
  compare. Each top also wears a collar, a lowered hood (bunched round the
  back and sides of the neck, low enough to stay under long hair) or cuffs
  (`Human.SUIT_GEAR`, how far each stands off the suit, a few centimetres
  at most). Unlike the rest of a style these move the surface: the vertex
  stage lifts the suit out along itself where `gear_at` says, with the
  skin, so they can never come loose from the body, and the same model is
  drawn in both views. Every human body carries a canonical Y-up `Root`
  (`Transform3D.IDENTITY` at rest) and the limbs' helper bones ("How the
  skin follows the limbs" below), while
  `Locomotion._turn_spine` distributes trunk lean across `Abdomen`/`Torso`/`Chest`
  instead of hinging solely on `Abdomen`. `tests/skeleton_twist_tests.gd`
  verifies the skeleton layout, `CUSTOM0`, the helper bones and bracer mounting.
  `ActorSkin._update_suit_gear` turns each off where
  something is worn over it (`suit_gear_on`): a frame hides all three, a
  helmet the collar and hood, a flight rig the hood. Any new thing worn at
  the neck, the upper back or the wrists must be added there. The colours are
  `Human.SUITS`, and the
  shader draws every surface below the head as a fitted tactical suit
  (`suit`, `suit_color`, `suit_trim`, gloves and a lit cuff;
  `Human.surface_kind` says which surfaces it covers) over the body's own
  normal and roughness maps. An armor frame recolours the same suit in its
  "suit" and "accent" colours, keeping its style with its second colour
  a shade of the paint (`ActorSkin._wear_undersuit`, view only, the
  outfit's colours given back when it comes off, the appearance
  untouched). Check by eye with `body_check.tscn -- <dir> [--suit]`.
  Online it travels in the spawn data as
  `data["look"]`; the server keeps what each signed-in player sent
  (`NetSession.look_for_peer`). `Raid` and gameplay never read it.
  Looks are changed only in front of a mirror, never on a flat screen
  (Caleb's immersion rule): the phone's Mirror app anywhere, or the base's
  Wardrobe, a standing mirror (`HomeBase._dress_wardrobe`) whose glass the
  app uses in first person (`Main._use_wardrobe`). Its rows are
  `CharacterPanel.PICKS`: body, hairstyle, facial hair, hair colour, eyes,
  skin, face, then the suit: its top, legs and boots styles, top and
  bottom colours, trim colour and pattern.
  A look changed while in a world (the phone's Mirror app) is checked by the
  server in `_request_look` and passed to everyone there with `_look_changed`.
  The mirror itself (`core/visual/mirror.gd`) is a client-side view: no
  collision, and nothing in `Raid` reads it. Its camera sees the head that
  your own first-person camera leaves out (`Mirror.HEAD_LAYER`).
  Players may only wear `Human.STARTER` clothes plus outfits they own:
  `Human.player_look(raw, owned)` enforces it on the profile, in the
  customizer and on the server (clothes tried on in the mirror show on your
  own screen only: "Saved looks" in `ui-phone-watch.md`). Better outfits are bought or earned, never
  added to the starter list. Bots use `Human.sanitize` and can wear anything.
- Modelled clothes (`core/visual/clothes.gd`, December 2026). This
  replaces the earlier rule of one painted suit and no loose clothes: an
  outfit may now have a shape of its own, folds, hems, pockets, laces and
  soles. Modelled so far (`Clothes.MODELLED`): "Field kit" on all four
  builds (Caleb judged its pilot in play and said to go on), and the
  free starter outfits Hoodie and Homesteader (Builds A and C), Rigger
  (B and D) and Street (all four, `Casual_2` and `Casual`), and the first
  bought outfits: Trooper (`Swat`, `Soldier`), Suit, Punk and Scout
  (`Adventurer`) on all four builds, Sellsword (`Medieval`) and Envoy
  (`Formal`) on B and D, the builds that have them, and the last four:
  Drifter (`Beach`, a free starter) and Warlord (`King`) on A and C, Mystic
  (`Witch`) on B and D, and the Void suit (`Spacesuit`, `SciFi`) on all four.
  Every outfit a player can wear is modelled now; a new one must be too
  (`tests/clothes_tests.gd`). Rules:
  - A top ends at the waist, over the trousers' belt or waistband, never
    down on the hips (Caleb's correction on the pilot): `field.py` `HEM`.
  - A modelled part takes the place of the body part it covers
    (`PartBody`, `PartLegs`, `PartFeet`): the body under it is not in the
    mesh, so skin can never come through, and a part stays one mesh and
    one surface, one draw, like the suit. What shows of the body (hands,
    the shirt at the neck) is in the mesh.
  - It has the body's own skeleton, binds and weights, so clips, helper
    bones and joint limits need nothing new. Clothes sewn before a change to
    the body's weights take the new ones from `tools/human_rig/reweight.tscn`
    (its header has the commands), without being sewn again. No cloth is simulated in the
    game: the folds are settled once in Blender. It is the same model in
    first and third person, and changes no hitbox.
  - What each point is made of is in its vertex colour (`modelled_look` in
    `character.gdshader`), coloured from the same `Human.SUITS`, dyes, trim,
    patterns and armor paint as a drawn suit. The top, legs and boots mix
    with drawn ones. Channel quilting (`SUIT_STYLES` cloth 10) shows on the
    top only; the trousers under it are plain wool. So does diamond quilting
    (cloth 5), wrapped round the trunk and sleeves, with bands, braid and
    sashes on it plain satin. The Drifter's stripes are the shader's too
    (cut 8). The Void suit's and Mystic's trim is lit, but not under a frame.
  - Modelled boots and belts are brown leather unless `Human.LEATHER` names
    the outfit's own.
  - Fits: the meshes come loose, "framed" (close to the body, under an armor
    frame, whose plates are fitted to the body) and "strapped" (the jacket
    flat over the back and shoulders, under a pack or a flight rig).
    `ActorSkin._fit_clothes` picks one. Anything new worn over the body
    must be checked against them. Under a frame, trim and reflective tape
    go plain (`suit_under`), or they show between the plates as torn strips.
    From the bought outfits on, everything sewn onto the cloth (pockets,
    pouches, straps, studs, lapels) goes inside it there (`Piece.sunk`,
    `bought.py` `sink`), for the same reason.
    Check with:
    `tools/armor_fit/clip_check.tscn -- --clothes Field` for frames (a
    holster's thigh strap meets the cloth between the legs, which does not
    show), `--clothes-only worn` and `move` by eye.
  - Budget up close: 12,500 triangles for a top with its hands, 6,000 for
    trousers, 7,500 for boots, with coarser levels baked in
    (`tests/clothes_tests.gd`).
  - Only for players for now: a look from `Human.random` or `for_name` (a
    crowd's, a bot's) is marked "drawn" and wears the outfit's
    `SUIT_STYLES` line, and `player_look` takes the mark off. So every
    modelled outfit still needs that line, and lines in `SUITS`,
    `SUIT_GEAR`, `BOOTS` and `HAIR`.
  - What a new outfit is cut from is in `tools/clothes/field.py` (the
    shells, boots and fits) and `starter.py` (bands, zips, strips, hood,
    collars, trainers) and `bought.py` (a jacket cut open over a shirt,
    lapels, webbing, straps, rips) and `bought_more.py` (a strap slung
    across the trunk, rolled sleeves, a neckerchief, a jerkin over a coat,
    lames, bracers, cords) and `bought_last.py` (bellows, hoses, a helmet's
    ring, a rope, a sash with braid, metal pauldrons and greaves, lit marks,
    hip drapes); a new one is a function that puts them together.
    `evened` draws the cloth smooth where a band, strap or bellows goes
    round it, or folds come through; `hoop` closes a band's two ends.
    `tucked` draws the cloth in under a band: use it in a new outfit.
    `boot` rounds every toe off inside its sole.
  - Made by `tools/clothes` (see its README) from the game's own bodies.
    Make them again whenever the bodies, their weights or `suit_shape.gd`
    change. Compare with the drawn suit: `visual_check.tscn -- <dir>
    --clothes-only`.

## Jumping and stepping

The jump's feel lives in `Actor._simulate_movement`, and like all movement it
is worked out from `ActorCommand` ticks alone, so a client predicts it the
same as the server (`docs/systems/online.md`). Tests: `tests/jump_feel_tests.gd`.

- Coyote time (`coyote_time`, 0.12 s): a press just after walking off a
  ledge is still a ground jump, ahead of a rig's air press (burst, wall
  kick, pulse), and starts no glide or skim that tick. Not after a jump, nor after the body was put somewhere from outside
  (a teleport, out of a seat).
- Jump buffer (`jump_buffer_time`, 0.12 s): a press in the air that nothing
  took (no rig burst, wall kick, pulse, glide or skim) is kept and jumps on
  the landing tick.
- Short hop (`jump_cut`, 0.55): a ground jump taken with jump held is cut
  once if the key is let go while it still rises, unless gliding, hovering,
  skating, skimming or in a rig special. A press with the key never held (a
  bot's one-tick press) arms no cut, so bots keep the full jump.
- Step-up (`step_height`, 0.35 m): a ground move stopped by static ground no
  higher than that (a curb, a stair) moves up, on far enough for the capsule's
  round foot to stand on the top, and down onto it, with three `test_move`
  checks and only when a wall stopped the move. Never onto a body or a
  vehicle (only `StaticBody3D`), never while jumping.
- Step-down (`Actor._step_down`): a ground move that ends off the floor, over
  walkable static ground no further down than `step_height`, is set down on it
  and stays on the floor, so a run down a flight is never in the air. The
  engine's own snap cannot do it: the capsule's round foot meets a step's edge
  as ground steeper than it stands on. A higher ledge, a jump and a rig's
  special are left alone. Both steps are physics queries from the body's own
  place, so client and server agree. Checked by `tests/stairs_down_tests.gd`.

## Vaulting and mantling

Jump pressed on the ground (or in coyote time, or buffered) while pushing
forward into an obstacle carries the body over it instead of jumping
(`Actor._try_vault`). Movement and views are split the same way as the
roll. Tests: `tests/vault_tests.gd`; renders: `visual_check.tscn -- <dir>
--vault-only` (the Test Range's waist-high wall and chest-high block).

- What counts (`_vault_probe`): a face no further than `vault_reach`
  (0.7 m) ahead of the body's skin, whose top stands `vault_min` to
  `vault_max` (0.5 to 1.4 m) over the feet, with room over it for the
  body and `vault_clear` (8 cm) to spare. Static ground only (never a body,
  a vehicle or an `AnimatableBody3D`), not crouched, knocked down, carrying a
  crate, riding, hovering or skating, and only pushing forward (`move.y` at
  least 0.3). Anything else is a plain jump.
- Which: an obstacle no deeper than `vault_depth` (1.2 m) with ground
  beyond at least 0.35 m under its top is vaulted (over and down the far
  side, no further down than `vault_drop` under the start; deeper, the body
  falls the rest), in `vault_time` (0.55 s), keeping `vault_keep` (all) of
  the run's speed out of it. Anything else is mantled (up onto its top) in
  `mantle_time` (0.7 s), keeping `mantle_keep` (half). Out of it the body
  runs on, or slides with crouch held.
- The move: the probe proves a polyline clear with the body's own shape
  (`test_move` on every leg: up the face, across the top, down the far side
  or onto the top), and the body walks it at an even pace over gravity
  (`_simulate_vault`), each leg's height counted at `VAULT_UP_COST` of its
  length so the body keeps going forward. Physics queries and `ActorCommand`
  only, so a client predicts it the same, and the same commands give the same
  path twice over (checked). Weapons take no input through it.
- The look (`ActorSkin._show_vault`): the pack's own clips, "SafetyVault"
  and "ClimbUp_1m" (`Look.HUMAN_ANIMS` `vault`, `mantle`), timed to the
  move. Both are in place, so the body is drawn on a floor of its own, not
  on the actor's path (`Locomotion.vault_lift`, the root bones moved in the
  "LegsToTravel" hook, before `JointLimits`): a vault's floor stays at the
  start, raised by how much taller the obstacle is than the clip's
  `vault_clip_height` (1 m) and eased onto the landing; a mantle's rises
  onto the top over `mantle_rise` of the clip. The floor is taken at the
  moment the body is shown between ticks (`ShownMotion`), so it never
  steps. The clip has the arms and the weapon rides the hand, as in a roll
  (`ActionPose.rolling`), and a vaulting body is never a far copy
  (`can_go_far`). One body and one clip, first and third person alike:
  first person's eyes ride the drawn head.
- Bots go through the same command, so a bot stuck at a lip that presses
  jump while pushing on (`BotBrain._climb_out`) vaults or mantles it too.

## The roll

The ground roll (`tools/blender/clips/roll.py`, `verge_roll_*`) is a
dive into a parkour shoulder roll: the knees load, one leg drives the body
out long and low with a hand reaching for the ground, then a diagonal over one shoulder to the
opposite hip, chin tucked to the other side, the feet landing one at a time
so the body comes up into a stride.

- Two rolls, each over the left shoulder and over the right (legs and trunk
  mirrored, the weapon hand always the right one): `Verge_Roll`, a tuck out
  of a stand, and `Verge_Dive`, long and flat out of a sprint. They share
  their times and everything after the shoulder touches, so
  `Look.mixed_clip` makes the ones between, by how fast the body goes in
  (`ActorSkin.roll_dive`). A new clip that must follow a speed can do the
  same: key the two ends on the same times and mix them.
- The foot further along the way, about to come down, pushes off
  (`_foot_ahead`), and the shoulder on that side goes over. The dive has no
  squat before it: a squat in the middle of a stride read as a stumble.
- Back from the aim it is `Verge_Backstep`: the front foot shoves off, the
  back one catches the body, the chest and the weapon's own hold stay to
  the foe. It turns the body only `step_turn` of the way it goes off
  straight back.
- The clip builder solves the hips' height from the lowest point of the
  body's own mesh, so shoulder, back and foot touch the floor in turn on all
  four builds. In the leap (`air` in the spec) they rise in an arc between
  where the foot leaves the ground and where the shoulder meets it. Never key the hips' height by hand: the old clip dived at
  waist height and came down on the crown of the head.
- In it blends fast (`roll_blend`), since an evade has to answer at once;
  out of it slower (`roll_out_blend`), and the gait starts on the foot the
  roll came up on, at full stride (`_stand_pace`), or the body glides
  upright for a moment before the run starts again.
- One clip drives both views. In first person the eyes duck and go ahead of
  the body while it is over (`PlayerController.roll_eyes_*`,
  `docs/systems/camera-and-views.md`).
- Judge a change by tracing each tick, not by stills: how far a planted
  foot slides and the sharpest turn of a leg or arm in a tick.
  `tests/ground_roll_tests.gd` holds the slide, how high the body gets and the
  crown clear of the floor.

## Momentum

A body's flat velocity is put together in one place each tick
(`Actor._simulate_movement`, "The body's momentum" in `actor.gd`), from
three kinds of thing, so sprint, slide, jump and a rig's flight hand their
speed on to each other. Like the jump it is worked out from `ActorCommand`
ticks and the body's own state alone, so a client predicts it the same as
the server. Tests: `tests/momentum_tests.gd`.

- Its own momentum: what the body carries from tick to tick, steered by
  whatever drives it now (the legs, the air, a rig's skate, glide, cruise or
  boost). An impulse changes it for good: `Actor.add_impulse`, a boots'
  kick, a wing boost, a wall kick.
- An override flies its own line for a while and hands the momentum on
  when it ends: the dodge, the slide, the wings' dive, a vault or mantle
  (which moves the body itself and sets the velocity it leaves with).
- A push is carried on top for a tick at a time and never kept: the air
  dash, a shove (`Actor.shove`), the boots' lunge. Add one with
  `Actor._push`; never add speed to `velocity` and subtract it later. After
  the move `_settle_pushes` notes what of the pushes the walls let through,
  and the next tick `_own_momentum` takes exactly that back off, so a push
  against the way a body flies costs it nothing once it is over and one
  along it leaves nothing behind. When something outside set the velocity
  in between (the netcode, a teleport, a blade's lunge, anything but
  `add_impulse`), the pushes are taken off only as far as they are still
  in it, so a velocity the server sent is never turned round.
- In a plain jump or fall the keys never brake speed along the way they
  point: they turn the momentum and make up what is short of the legs'
  speed, and add none over what the body has (no strafe-jumping). The
  speed over a sprint's bleeds off by `air_carry_drag` a second, so a
  slide's extra lasts a jump and a rig's cruise speed is not hopped along
  with.
- Landing or running faster than the legs go, with the keys held along it
  (`carry_cone`), the extra is run off at `carry_decel` instead of stopped
  at `ground_accel`. Keys let go or turned away, the feet plant as ever.
- A dodge's burst is never carried on (`_dash_spent`): out of an air dash
  the body comes back down to the speed it went in with, keys held or not,
  and it is never run off on the ground.
- A jetpack's or boots' cruise lit from a jump or a fall at more than its
  own speed bites over `flight_blend` (0.15 s), from `flight_blend_floor`
  of its strength (`Actor._rig_bite`), so the speed handed to it is eased
  down onto its own. Inside its own speed it answers in full at once, so a
  tap of the jets still stops you over a spot. A glide, a skate and a boost
  already take on what they are handed at their own rates. Every
  `FlightRig` number is as it was.
- The vertical is not part of this: gravity, the jump, a rig's lift and an
  updraft's rise (added for the move, taken off after it) are as they were.

## How the skin follows the limbs

A mesh hung on nothing but the bones a clip turns caves in where a joint
folds and wrings like a cloth where a limb turns about its length. So the
bones the clips and hooks turn are joined by 24 helper bones that only the
skin hangs on. They are leaves, no clip has a track for them (`Look`'s clip
trim drops any it finds), nothing may pose or parent to them but
`JointLimits.apply_helper_bones`, which places them last of all, at every
distance.

- `UpperArmHalf`, `LowerArmHalf`, `UpperLegHalf` and `LowerLegHalf` sit at
  the shoulder, elbow, hip and knee, and make half the joint's swing. The
  skin in the fold hangs on them, which keeps the limb's thickness there.
- The `...Twist...` bones lie down each segment and take a growing share of
  its turn about its length: none at the shoulder, hip and knee, half
  halfway down the upper arm, and the forearm's from none at the elbow to
  all of it, with most of the hand's own turn, at the wrist
  (`JointLimits.HELPERS`). A twist is read round the middle of the joint's
  range, not round 0, so a forearm turned far over never flips.
- Which skin hangs on which is worked out in
  `tools/human_rig/limb_weights.py` from where a point lies along its limb.
  `python3 tools/human_rig/upgrade_rig.py` puts the bones and the weights in
  the four `body_*.glb`; `tools/human_rig/reweight.tscn` does the meshes
  saved apart from them (the suits, `Clothes`). Both only move weights:
  the shape at rest, the other bones, clips and proportions stay, and
  running them again is safe (a few points at the leg joints shift a little). The numbers in the Python table and
  in `JointLimits.HELPERS` must agree.
- Code that asks what part of the body a point belongs to must count a
  helper bone as its limb: `JointLimits.limb_bone(name)`.
- A hard piece worn on the forearm hangs on `LowerArmTwistC`, which turns
  as the skin under it does.
- `tests/skeleton_twist_tests.gd` skins the bodies in the hardest bends and
  fails when a joint keeps less than `KEPT` of its thickness (`BENDS`).
  See it: `visual_check.tscn -- <dir> --limb-shape-only [build=f]`.

## Joint limits

Every person's body keeps to a person's range of motion (Caleb: build the
skeleton to human rules, so it takes a lot of new animations but only
ever bends the way a body bends). `JointLimits` (`core/visual/joint_limits.gd`)
is a `SkeletonModifier3D` that `ActorSkin._add_joint_limits` adds as the
very last modifier on the skeleton, after the clips, every `Locomotion`
hook, the weapon arm, the melee clips, the phone, emote, gesture and
glide hooks. A new hook goes before it (`tests/joint_limit_tests.gd`
fails when anything else is last). One body for both views, so first and
third person bend the same.

- The limits are data, per rig (`JointLimits.RIGS`; the human rig's are
  `HUMAN`, `HUMAN_LIMBS` and `HUMAN_FRAME`), in degrees from the rig's
  T-pose, each relative to its parent bone, in the body's own words
  ("forward", "up", "out"...). Most joints swing in a cone that reaches
  further some ways than others (`reach`, eased between the ways named:
  a hip lifts the knee 140 degrees ahead but crosses it only 30 over the
  other leg) and turn only so far about their length (`twist`); the
  elbows and knees are hinges (`flex` folded in their own plane, `side`
  out of it). A skin picks a rig with "joint_limits" in `Look.SKINS`
  ("" for none); by default any skeleton with the rig's bones gets it, so
  the walker, android and creature rigs get none.
- Limbs keep their ends. Each arm and leg is laid again so its hand or
  foot is where the pose put it, facing the same way (before the trunk
  was kept, so a shoulder brought back into range never takes a hand off
  a grip), never stretched past its reach, with the elbow or knee a true
  hinge bent its own way: the upper bone turns about its length (the hip
  or shoulder rotating) until the hinge bends in its plane, the least
  turn that leaves it within `hinge_keep` of it. A limb whose hinge is
  inside its side range (`hinge_slack`) is left alone, and nearly
  straight (`hinge_from`) its plane means little, so nothing jumps as it
  straightens. Only when the hinge would bend backward does the elbow or
  knee swing round the line from shoulder to hand (`SWIVELS`, each
  degree of swing costed by `swivel_cost`), as a real one does; otherwise
  it stays where the pose had it, since a frame-to-frame swing of it
  shows. A hand's turn past the wrist's range is the forearm's
  (`passes_twist`), the way round nearest last frame's, so a forearm
  never flips over between frames; when that twist is all that is wrong,
  the forearm and hand are turned about the forearm's length and nothing
  is laid again (`_pass_twist`).
- Arms with a blade or nothing in them, and every leg, are laid whole
  (`JointLimits.free_arms`, `_solve_arm`, `_solve_leg`; Caleb: "the arm and
  elbow are twitchy and bending like they are dislocated"). The way above
  has no answer when the pose itself is one no arm can take, and left it
  broken. Here the hand or foot stays put and the elbow or knee goes to the
  place round the line to it that costs least (`_lay_cost`): how far the upper
  arm is turned in its socket, how far the wrist is wrung once the forearm has
  rolled, how deep the elbow is in the trunk or its armor (`trunk_depth`), how
  far that is from where the pose had it and from where it was a frame ago.
  - Where it goes is eased (`Elbow`): it speeds up only so much a frame and
    what it is behind is given back over the next few, so it swings across and
    never leaps. So do the forearm's roll and the wrist's turn.
  - An elbow doesn't cross to the other side for a pose only a little better
    (`arm_far`, `arm_far_cost`): it would swing through poses no arm can take
    and back a moment later. If a clip makes one want to, mend the clip.
  - A weapon for both hands stays the way the clip swings it, whatever the
    arms need (`WeaponArm.haft_way`, `_hold_shown`); carried off by a wrist
    brought back into its range, a spear's thrust left with the point up. Each
    fist turns round the handle as far as its wrist needs (`_round_haft`), and
    is put back on it once the wrist is in range (`_hold_fist`). The weapon hand
    is laid first: where its arm is too short, the weapon comes with it and the
    off hand follows. That fist may lean on the handle only so far
    (`haft_lean`), and a wrung wrist counts for more than that (`haft_wrung`).
  - Of two ways round a handle as good as each other, a fist keeps the one it
    has (`haft_stay`): without that the katana's main hand swapped between them
    in a held guard, its wrist going right round on the way.
  - A weapon for one hand still goes with the hand.
  - In flight the rig on the back counts as the trunk does (`rig_near`,
    `rig_depth`), and an elbow easing to a new place goes round it, never
    through it (`_past_rig`): `flight_immersion_tests.gd`.
  - A gun's arms and a dead body's keep the older way above: `WristEase` has
    already seen to a gun's wrists.
  - `tests/natural_body_tests.gd` reads every melee weapon a tick at a time off
    the body as shown: no elbow off its hinge, no wrist wrung, no upper arm
    turned past its socket, no arm shaking while a weapon is only carried, both
    hands on the handle.
- Then every limited bone is clamped into its range, and every bone but
  the hips keeps its length (a foot pushed off the end of its shin is put
  back). A gun's arm (`holds`) still past its range after it was laid is left
  as it is and only reported, since turning a shoulder, elbow or hand
  would take what it holds off its grip or aim: that is a hook to fix
  (as the wrists on a gun below are), not a clamp to lean on.
- Wrists on a gun. A gun says where its hands go and how they are turned,
  so a body that crouches, slides or blades brings the forearm in at an
  angle no wrist follows (the off wrist was 25 to 45 degrees past its
  range). `WristEase` (`core/visual/wrist_ease.gd`, the last hook before
  the grip closes) does what a person does: it swings the elbow round the
  line from shoulder to wrist, the least swing that brings the wrist in
  range (`swing_most`, never into the trunk), and what is left the hand
  turns on what it holds, its fist on the same spot (`give_most`: little
  for the gun hand, more for the off hand). The gun never moves or turns
  for it. A raised elbow costs (`raise_cost`), and in the sights the gun
  arm's costs so much it stays down (`raise_cost_sights`), or it comes up
  into the view. It runs only on bodies whose limits are kept.
  `tests/wrist_ease_tests.gd` checks it; `visual_check.tscn -- <dir>
  --wrists-only` shows each gun before and after.
- The clamp is a safety net. `tests/joint_limit_tests.gd` checks the
  limits on a bare body posed by hand, plays every clip in
  `Look.HUMAN_ANIMS` and holds a body on the Test Range through the ways
  it moves, aims and fights with each kind of weapon, with `watch` on,
  and fails when a bone needed more clamping than
  `JointLimits.HUMAN_SLACK` (or what `CLIP_SLACK` and `GAME_SLACK` list
  for what leans on it today: those numbers may only come down), or a
  hand or foot moved off where the clip put it. A new clip or hook that
  bends a body wrong fails there before anyone sees it.
- Cost: most bones, most frames, are inside every range and cost a
  quaternion and a compare; a limb is laid again only when its hinge is
  off its plane, its hand twisted past the wrist or its shoulder was
  moved, which is most of what it costs (about 120 us a body posed every
  frame on a cloud runner, `COST_US` in the test). Only bodies posed every
  frame (`ActorSkin.joint_limit_step`, the same bodies whose weapon arm is
  `fine`) and nearer the camera than `ActorSkin.joint_limit_range` (8 m)
  keep it: further off a joint past its range is too small to
  see, and baked far copies (`FarBodies`) cost no posing at all.
- See it: `visual_check.tscn -- <dir> --joint-limits-only` films each gun
  through the moves where the hooks bend a body most, the limits only
  watching and then keeping, side by side.

## Far bodies

- A bot past `FarBodies.far_range` (60 m seen, the second of
  `ViewBudget.RANGES`, scaled by the camera's zoom so a scope brings the
  real body back) is drawn as a baked copy (`core/visual/far_bodies.gd`):
  its skin is put out of sight and stops posing (`ActorSkin.go_far`: no
  `_process`, its animation and skeleton on manual and not stepped, its
  hand and `ShownMotion` off), and it is one instance of a baked pose in a
  MultiMesh per look and pose. The pose follows what it does: a frame of
  the run cycle stepped by how far it moves (`PoseBaker` measures how far a
  cycle carries the body), standing, aiming (a gun in hand), kneeling
  (crouched) or fallen (dead). It is a real body again, posed at once
  (`come_near`), `near_margin` nearer, or when it does something the poses
  do not show (`ActorSkin.can_go_far`: riding, a dodge, knocked down,
  cloaked, a weapon materializing, the phone, a toy, a bandage, a blow's
  hold; `air_limit` seconds off the ground). Players are never copies,
  only bots (`FarBodies.enlist`, a bot of the raid's `bot_seeds`).
- What a bot looks like (`ActorSkin.far_key`: its skin, uniform, colour,
  worn helmet, frame and pack, and the weapon in its hands) is baked once a
  run by `PoseBaker` (`core/visual/pose_baker.gd`, shared with Ashfront's
  scenery army): a stand-in made the way a client makes the same bot
  (`Raid.spawn_bot`: the world's `equip_bot` with the bot's seed, or its
  raider kit, a warlord made one) is posed off in a world of its own (kept
  for the next bake, since a new `SubViewport` waits on the renderer), and
  each pose merged into one mesh coloured per vertex and simplified to
  `FarBodies.triangles` on a thread of the art's own (`LongJobs`,
  `smooth-trips.md`). The main thread only catches
  a pose (`PoseBaker.snapshot`: each skinned part's bind transforms,
  worked out from its skeleton as `Skeleton3D` works them out, its place
  in the body and its colours); posing the parts, merging and simplifying
  (`build`, `simplified`) run on that thread, which poses a skinned part
  exactly as `bake_mesh_from_current_skeleton_pose` does. The pose is
  caught in the skeleton's `skeleton_updated` (`PoseBaker._grab`): only
  then do its bones hold the modifiers' work (`WeaponArm.Hook`), which
  the skeleton puts back once the renderer has them, so a pose read
  between frames lacks the arm and the planted feet. Nothing is asked of
  the renderer once a pose: a mesh's arrays are read once a run
  (`MeshArrays.of`) and a texture's image once (`PoseBaker._image`),
  since a read-back waits on the graphics card (baking used to cost
  Ashfront a 30 ms hitch every few frames; see "Waiting on the renderer"
  in `view-budget.md`). A few bake at once (`PoseBaker.AT_ONCE`), catching one pose a
  frame between them (`PoseBaker._merged_frame`); until its look is baked
  a bot stays a real body (`tests/pose_baker_tests.gd`).
  Build and height are not part of the look: a copy is scaled to the
  body's height. Clothes and skin are not either: the vertices mark the
  undersuit (top and legs) and bare skin, and each instance carries the
  body's own suit colours and skin tone (`ActorSkin.far_colours`,
  `far_body.gdshader`), so a copy never shows a person in another's skin.
- Headless (no skeleton on the renderer to pose from) a skinned part is
  baked in its rest pose: everything still runs, so tests and headless
  benches measure it.
- `visual_check.tscn -- <dir> --far-bodies-only` renders a row of range
  bots real and as copies, far and close up, side by side. The cloud's
  OpenGL fallback draws the copies' colours wrong; check them with Vulkan
  (Forward+, as the game runs; in the cloud, lavapipe:
  `VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json`).

## Enemy bodies

- No stock robot model stands in any world (`tests/enemy_bodies_tests.gd`).
  A heavy or a boss is a person (`Look.SKINS` "vanguard", "tide_brute",
  "scrap_brute", "slag_brute", "warlord", "baron", "crown_lord") in plates
  of its own: a skin's "frame" names the weight and, after a colon, the
  frame look (`ActorSkin.FRAME_STYLES`), worn in the skin's "paint"
  (`"heavy:scrap"` with "desert"); `ActorSkin.frame_weight`/`frame_look`
  read `"skin:<weight>:<look>"`, and the skin's own helmet ("helmet", where
  "scrap" is the Junker's bucket) takes the plates' colours. A world picks
  the skin: the roster's "look", or `make_warlord` setting the boss's
  (an Ashfront walker warlord stays a walker).
- A boss's "regalia" (`ActorSkin._build_regalia`: "warlord", "baron",
  "crown") is built in code: a cloak in two panels, the upper on the chest
  and the lower on the hips, and a banner, an engine with exhaust stacks or
  a crown. Plain pieces, merged as they hang.
- A plain fighter wears a touch of its own, a skin's "gear"
  (`ActorSkin._build_gear`), so a marksman or a runner reads apart from
  the rifleman beside it: "hood" (a hood framing the face and a short
  cape, in the army's colour, darkened: "legion_marksman"), "scarf" (a
  scarf wound twice round the neck, tails flying: "tide_runner"), "nomad"
  (a wrap round the crown, a gaiter over the mouth and nose, goggles on a
  strap and a sash: the Dune Sea's "sand_raider", over light scrap plate
  in "desert") and "duster" (the gaiter and goggles under a hood, a cape
  and a long coat open at the front: "dune_marksman"). Rounded pieces
  (spheres, rings, cones) fitted round the head's middle, about 0.1 above
  the "Head" bone, hung on the head, chest and hips; `--plain-fighters-only`
  in `visual_check` shoots them close. No world's fighter wears the players'
  "raider" or the civilians' "scavenger". A Legion Marksman's rifle shows
  a long scope (`Gun.attachments` set without `fit`, so its stats leave
  the tuning alone). View only.
- Frostline's automata ("sentinel", "colossus", "core_colossus") are a
  body built in code round Stan's walking skeleton, its mesh hidden
  ("chassis": "android", `ActorSkin._build_android`, "heavy_chassis" for
  the colossus). "core_chassis" (the Heart Warden's "core_colossus") is a
  heavy one in dark plate with its core bared in a cage of ribs, a crown
  of vents behind the head instead of the missile pod, horns instead of
  the crest and a third shoulder layer, so the last boss never reads as
  the Sentinel grown taller; the crown's vents are laid as pieces of the
  carapace, not child nodes, so they merge with it. The
  weapon is the right forearm (`_update_arm_weapon`, rebuilt when the
  weapon changes): a gun housing with a barrel, lit coils and an
  "ArmMuzzle" (set on the gun's visual as "drawn_muzzle", so
  `Gun.muzzle_point` draws every tracer and beam shot leaving it, and the
  lock beam and flash start there too), or a blade. A gun
  arm is swung up along the aim while it fights (`_aim_arm`, a hook after
  the clip: the upper arm and then the forearm turned so the next joint
  lies along the aim, blended by `_arm_raise`). The shot itself still
  starts at the eyes. View only.
- The Feral Stalker is a creature ("feral", `_build_creature` with
  `_feral`): the marsh stalker's body furred, its glow the cold's blue
  (`FROST_GLOW`).
- People are never told apart by skin. `Human.for_name` draws the skin
  tone from the name alone, the same whatever the outfits on offer, and
  the character shader keeps skin out of the skin's tint, saturation and
  brightness (`bare_skin`, `SKIN_SATURATION`, `SKIN_BRIGHTNESS`). An army
  is dressed in its uniform instead: the bot's "uniform" meta ("top" and
  "bottom" `Human.CLOTH_COLORS`, Ashfront's `ARMIES`), merged into the
  appearance `Look.character` makes for anyone who has not chosen one.
- What a body checks every frame it is posed stays cheap when nothing
  changed. Its shadow body (`ActorSkin._update_shadow_body`) is looked at
  again only when a part joins or leaves the skeleton or is shown or
  hidden (signals mark it), and every `SHADOW_RECHECK` frames for anything
  else, such as a swapped mesh. The worn-gear fit (`_fit_worn`) compares
  its inputs as integers (`_fit_quick`) before it builds its key.
- What a body stands up with is shared, or a crowd arriving costs a frame
  each: a person plays from one small library a skin, holding only the clips
  a person uses (meta `clips_by_skin`), so never write to a clip in it (every
  body playing from it goes through all its clips again); what a build
  measures of itself is learned once, off the frame (`Look.learn_build`,
  `JointLimits.rig_key`); and its files stay in memory once a person has
  been seen (`Look.warm_people`). `smooth-trips.md` has why.
