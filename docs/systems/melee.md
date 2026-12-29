# Melee

Rules for melee types, techniques, the one button, timing, guards, feints, the kick and the dodge. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- Melee types differ only by item stats on the one `MeleeWeapon` class:
  `backstab_mult` (knife), `guard_crush` (axe, carried on
  `DamageInfo.guard_mult`), `vertical_reach`, `close_range`/`close_mult` and
  `heavy_stagger` (spear). Their defaults change nothing. Add a melee type as
  data plus a `Look.MELEE_MODELS` entry, not as a new class. Every melee item
  carries exactly one hold tag, "one_handed" or "two_handed"
  (`MeleeWeapon.is_two_handed_id`): it sets the walk speed with it in hand,
  makes a two-hander's heavies stagger longer and break armor, and is what
  `Look.is_two_handed` (the one place views ask) answers for the grip.
  Every melee weapon spends one budget its own way (Caleb's calls: weapons
  differ in damage, and rarity buys a more unusual trait, never more power;
  DESIGN.md "What each axis means"). The slower the type, the harder each
  hit (hammer, axe, sword, knife), and the hammer swings widest and fights
  like a great sword (Caleb's call: slow, committed swings, wide open after a
  miss, the stoutest guard: `block_stamina_per_damage` 0.36 against 0.6, and
  `bullet_block_fraction` 0.7 of a round against half); a slow,
  readable windup lands less often, so it pays for the damage. The score is
  damage a second, times how often a swing lands, times reach, area (arc)
  and traits (`melee_balance_tests.gd`, its weights a first guess for
  playtesting), and every melee item, world ones too, scores within `BAND`
  of the scrap blade; no heavy kills an unarmored person in one blow. A swing
  hits everyone in its arc and reach at full damage, so the arc is the area
  stat. A new or retuned weapon must fit the band; how a bot fights with each
  one: `duel_bench.tscn -- --melee <id>`. A weapon ability counts in the
  traits too (`ABILITY_WEIGHTS`).
- The bare hands (DESIGN.md "Unarmed"). Every actor has fists,
  `Actor.fists`: a `MeleeWeapon` built from the "fists" item's stats
  (tagged "unarmed", never "weapon" or "melee", so no slot, stash, bag,
  shop, loot table, carousel weight, mastery track or melee bench lists it).
  It is not in `Actor.weapons`; it is drawn as `active_weapon_index`
  `Actor.FISTS` (`ActorCommand.FISTS` in the command, so online it is a
  switch like any other) and ticked beside the weapons. They come up by
  choice (the watch's Fists entry, or a second press of Z within
  `PlayerController.fists_double_tap`), or by a pull of the trigger when
  nothing is left to draw (`slot_order` empty), and that pull punches.
  Holstering them never changes `last_drawn`, so Z still draws the last
  weapon. Since they are not in `Actor.weapons`, anything that drops a
  weapon it no longer finds there must keep the fists too: the skin's
  switch (`ActorSkin._still_held`) once dropped them every frame, so a
  weapon drawn before the fists came up stayed in the hand
  (`tests/fists_switch_tests.gd`). Where weapons are locked they are locked too. Fists are blunt
  (`armor_pierce` 0, plates soak a punch), their guard stops no round
  (`stops_bullets` false) and a held or timed block lets a quarter of a
  blow through (`guard_stop` 0.75) for twice a blade's stamina; a parry is a
  parry. `MeleeWeapon.build_visual` builds no blade for them, and
  `Look.weapon_model` none. Checks: `tests/unarmed_tests.gd`.
- How the bare hands move (view only). Their technique is "box"
  (`swing_style`), shown by the fists clips (`MeleeClips.SETS["fists"]`),
  keyed as whole-body poses in `tools/blender/clips/fists.py` (a set
  retargeted from boxing mocap came before: its arms whirled between blows
  and its feet slid). The combo's three blows are the lead hand's jab, the
  rear hand's cross and the lead hand's hook, the heavy a rear-hand
  haymaker, a string's endings the back hand's hook ("opener") and the lead
  fist dug into the ribs ("finish"), and the guard a tight shell, sunk on
  the knees. What the poses keep to: each blow unwinds the last (jab right,
  cross left, hook right), so a string needs no windups of its own; the
  hips go before the chest and the chest before the fist; three frames out,
  one at full reach, then straight on its way home; a jab and a cross land
  on a straight arm, a hook on a bent one; the wrist runs on from the
  forearm; the fist not punching stays by the chin, its elbow hanging;
  nothing is ever held still. The stance between blows (the set's `ready`
  clip, a loop, until a sprint) shifts its weight from foot to foot. Both
  hands are fists: `WeaponArm._boxing` lets the off arm reach as far as the
  other (a free off hand stops at `soft_most_off`), and keeps the clip's
  arms from being carried along with the chest a second time
  (`_clip_carries`; a clip keyed on the chest moves with it already).
  Checks: `tests/fist_flow_tests.gd`, `tests/melee_combo_feel_tests.gd`; by
  eye, every frame of a string from the side, the front, the eyes and the
  game's own third-person camera, with `visual_check.tscn -- <dir>
  --melee-flow-only held=fists` (run with `--fixed-fps 60`).
- Hips, chest, hand (Caleb's pick from the animation tips check). The bare
  hands' and the katana's blows go from the ground up: the hips (their turn,
  the feet pivoting and the knees) come round first, then the chest, then the
  hand. Keyed on the same frames the whole body arrived at once. The poses
  still say where everything is; `AHEAD` in `clips/fists.py` and
  `clips/katana.py` says how many frames the hips and the chest run before
  them (`keyer.py`, "ahead"), eased in over the windup and out by "ready".
  The hands stay where the poses have them and "lead" and "hit" are not
  moved, so nothing about when a blow lands or can be parried changes: turn
  the body earlier, never the hand later. Checks: `tests/blow_order_tests.gd`.
- The bare hands' feet step (`MeleeClips._step_feet`, any set that says
  "steps"): each ball stands where it is on the ground while the blow
  carries the body over it, then steps back under the stance, one at a
  time, the one on the side the body goes to first. A step lands no further
  out than the leg reaches with the foot flat (`_landing`; past it the foot
  came down on tiptoe and slapped flat), and only a foot left behind rises
  on its ball. How far a blow carries the body is the game's, so steps are
  worked out in the game and never keyed; the legs give back to the gait
  over `legs_give_time`. On the move the fighting stance keeps the feet
  `Locomotion.fight_feet_apart` across the way the legs face, each leg
  swung out at the hip, so the legs never tangle under a punch
  (`_feet_apart`); a strafe's legs run along the travel and pass each other
  clear, as a runner's do.
- How the one-handed blade moves (view only; the sword, the hookblade and
  every enemy that carries one). Keyed as whole-body poses in
  `tools/blender/clips/sword.py`, on what the bare hands' set shares with it
  (`clips/blocking.py`). What the poses keep to: each cut is the load of the
  next (the forehand ends low past the left hip, where the backhand starts;
  that ends high on the right, where the overhead and the big finish start);
  the hips go before the chest, the chest before the hand and the point
  comes last; the arm lands out but never locked; and nothing stops at the
  end of a cut, "follow_end" is short of the furthest pose. In the game a
  clip is come into at the frame of its windup whose weapon arm is nearest
  the one shown, at most `entry_most` of the way (`MeleeClips._entry`), so a
  string never goes home between cuts; the clip shown after a hit is the
  blow that landed whatever is held next (`_struck`: the string's ending
  shown from its hit on threw the hand 58 cm); and the recovery runs at the
  pace it was keyed (`home_rate`), not held to the weapon's, which hung the
  arm at the end of its cut. A set with "ready_for" stands in its stance that
  long (1.6 s) after a blow, then goes back to the ready carry
  (`relax_rate`). It "steps" like the bare hands. A strafe can
  start a string from either side ("Linked blows"), so the forehand and the
  backhand must each run into the other. Checks: `tests/sword_flow_tests.gd`; by eye with
  `--melee-flow-only held=blade_scrap`.
- Fighting footwork (view only; the bare hands, the one-handed blades and
  every enemy with either). On the move a fighter keeps the stance and
  shuffles in it, square to the foe, rather than running under the blows
  (`MeleeClips.shuffles`): from the first blow or guard until `fight_linger`
  after the last, and while a foe is in front within `fight_near`
  (`MeleeWeapon.foe_ahead`). Sprinting, rolling, crouching, sliding, the air
  and a body too far to plant its feet all give the legs back to the gait.
  The feet are planned in the world, never keyed (`core/visual/fight_steps.gd`):
  the foot on the side the body goes to reaches, the other closes up behind
  and lands short of it, so they never pass each other under a blow; one on
  the ground stays exactly where it stands, and comes up early once the body
  has gone `trail_most` past it (a blow throws the body on at 10 m/s).
  Circling at speed with no blow on (`pass_from`, `pass_aside`) that shuffle
  took seven steps a second and looked it, so there the feet pass each other
  in long steps, four a second (`time_pass`): the hips turn into the travel
  (`turn_pass`), the back turns the chest back onto the foe, each heel pushes
  off, and a blow squares the body up again. Turned straight back, the foot
  furthest out is planted and pushed off (`plant_under`); stopped, the body
  comes up over its feet (`FightSteps.settle`) and each foot goes home from
  where it is. With a foe in front every set that "steps" stands ready, blow
  or no blow: with nothing shown there was neither gait nor steps, and the
  legs were dragged behind the body (`_asked`). While a blow
  winds up the steps hurry or wait a little (`hurry`, `wait`) so it lands as
  its foot is set down ("back_foot" lists the blows off the right one). It
  never changes how fast the body goes or when a blow lands. Traps: knees
  bend the way the clip has them (`Locomotion._sink`), or they swing round as
  the clip gets the legs; a body put somewhere else (over 2 m) starts its
  steps anew; a foot goes across the other only as far as the hips have
  turned (`cross_square`, `cross_turned`), or `JointLimits` pushes it into
  the ground; the back's joints share the turn evenly (`spine_even`), or the
  one the stance already turns is held back and the chest leaves its arms;
  and the step a foot is on is changed through `FightSteps._go_to`, or the
  head jumps. Every melee weapon a person holds has clips with legs now
  ("A set for each weapon"), so they all shuffle. Checks: `tests/fight_steps_tests.gd` (under blows) and
  `tests/duel_strafe_tests.gd` (circling a foe); by eye with
  `--melee-flow-only only=combo_jog,combo_back,combo_diagonal` and
  `--duel-strafe-only`.
- A set for each weapon (Caleb's call: every weapon stands, blocks and
  strikes the way someone who really uses it would, and none looks like
  another). A person's katana, spear, hammer, axes and knife are shown by
  whole-body clips, one set a weapon (`tools/blender/clips/<set>.py`,
  `MeleeClips.WEAPON_SETS`, `_whole_set`), all made alike: a stance, a light
  from each side, the heavy, the two endings, a guard for each side a blow
  comes to and two more for a guard held going back or in, a blow stopped
  and one turned aside on each side. The katana is samurai two-handed: it
  stands in chudan (the middle guard, the point at the foe's eyes) and winds
  up through the other guards of the school, ending in a full turn; the
  spear thrusts low and high as Chinese and Japanese spearmen do and slams
  from above, springing back out of its finish; the hammer is a great
  sword's fighting, hauled right back and swung by the hips, ending in a
  leap; the axe is a Viking's, chopping on long steps, hooking the guard,
  ending in a full circle that hauls the foe in; the knife is Kali held
  reversed the whole time ("pakal"), the free hand checking the foe's arm.
  What every set keeps to:
  - The arms swing from the shoulder, and a windup shows in where the hands
    hold the handle (by the ear, over the far shoulder, over the brow), not
    only in where the point is. Fists are keyed from the middle of the
    shoulders and swing past the hip opposite.
  - Each blow has a step of its own and the hips and chest turn right
    through it; a heavy steps longest and turns most.
  - Every blow ends where the next one starts, so a string never goes home.
    A finish's first frames must pass near where the last light ends, or
    `MeleeClips._entry` skips its turn.
  - The weapon is held in its stance as long as it is out and nobody is
    going anywhere ("stands"), not for a moment after a blow.
  - Both hands stay on a two-hander: the off hand sits `slide` metres up the
    handle ("hands": the clips' marks), the game lays both arms to the one
    handle (`WeaponArm._clip_both`, `clip_slide`), and a test that wants the
    second hand's place asks `clip_slide`, not the model's "off_grip".
  - Between blows the old pose is held and faded out as the new clip runs
    in (`_fades`), rather than its difference laid over the new one: with
    arms that go right round, the difference threw a hand or an elbow for a
    frame.
  - A foot is picked up to move, one after the other, and set down where it
    stands: in the clip ("picks_feet_up") and, where the game moves it on,
    in `_step_feet` (`step_lift_pace`), which lifts a foot that goes fast.
  - A blow that goes in point first is listed in the set's `thrusts`; the
    edge of any other must lead (`melee_orientation_tests.gd`).
  - A pose has to be one the arms can hold: a blade hung level over the
    brow points ahead more than aside (across to the right the weapon wrist is
    past its range), a hand slid along a shaft doesn't end on a straight arm that
    folds the next frame, and a load across the chest keeps the elbow ahead of
    heavy plates. The game mends a pose that isn't
    (bodies-and-animation.md, "Joint limits"), but by moving it off what was
    keyed: `natural_body_tests.gd` and `arm_clear_tests.gd` tell.
  - A low blow rises into view as it lands, and after a cut the head of the
    weapon is back in the first-person view within about 0.2 s.
  Checks: `tests/weapon_flow_tests.gd` (no part of the body goes there and
  back in a frame, no foot slides, the off hand stays on, a finish follows
  two lights that landed), `melee_guard_move_tests.gd`; by eye with
  `--melee-flow-only held=<id> only=combo,heavy,finish views=side,front,first`.
- A blow is staged for the camera behind its owner (Caleb: the knife looked
  weak in third person). That camera looks over the player's back, and what a
  short weapon does in front of the chest is hidden by it: half of each knife
  blow was. So the knife's set (`clips/knife.py`) is keyed on these:
  - A blow is drawn out past the right shoulder or the left hip and followed
    through past the other side, clear of the body; only the moment between
    crosses behind it. The chest turns side on to the foe under a cut to the
    left, or the arm can't get clear of the trunk.
  - It lands a little right of the middle with the trunk tipped to the left,
    so the fist shows over the shoulder as it meets the foe.
  - The body says it as well: each light has a level of its own (down and
    across, up and open, up on the toes and down to a knee), and the heavy
    sinks before it leaps.
  - The empty hand checks low, by the belly, never across the knife's end.
  - First person is the same clip, so an end past the hip stays ahead of the
    shoulders (0.3 m or more) and high enough to be in view.
  - A parry goes to the side it met: out with the knife to the right, the
    empty hand sweeping to the left, both up from above, then drawn back where
    the next cut starts.
  A blade shorter than `BladeTrail.short_edge` shows its cut air from a slower
  tip on and for longer (`short_speeds`, `short_life`), and one held reversed
  lays it along its edge in a stab too. Checks: `tests/melee_seen_tests.gd`,
  from the game's own camera; a set reworked this way goes in its `SHOWN`.
- The empty hand beside a one-handed weapon (Caleb: natural and fluid for its
  weapon type; it was a boxer's fist held still at the chest). Every set in
  `MeleeClips.FREE_HANDED` (sword, axe, knife) swings it from the shoulder:
  - A pose says which way its upper arm and forearm go, in the chest's frame
    ("free", or as the fighter faces with `FOE` after them), and two springs
    carry them there, the forearm after the upper arm
    (`tools/blender/clips/blocking.py`, `_free_arm`). So the arm lags the
    chest, whips and settles, with a key every frame. Never key its hand.
  - Each weapon uses it its own way. The saber's rests low behind the hip,
    goes out ahead as the cut is drawn and is thrown back as it goes in, a
    counterweight. The axe's reaches for the foe and is ripped back as the axe
    bites. The knife's checks: by the belly, slapping the foe's arm down before
    the blade comes, swept wide under a backhand.
  - The hand is loosely cupped ("loose_fist"), neither a fist nor spread.
  - Out of a fight the gait has the whole arm (`WeaponArm.free_hand`): it hangs
    and swings with the walk, and is not steered round the trunk, which made
    its elbow leap at the back of each stride. Letting go of the stance it goes
    straight there, never by way of the handle.
  - In heavy plates an overhead bows the chest onto the arm, so there it is
    thrown wider (`arm_clear_tests.gd`).
  Checks: `tests/free_hand_tests.gd`, `hold_steady_tests.gd`.
- The bare hands in front of the eyes. The guard is keyed with the fists at
  the chin in both views, never a first-person offset, and the arms frame
  the first-person view rather than fill it (Caleb, backing up through a
  combo): with the fists up, the chest turns back over the hips until
  neither shoulder is ahead of the eyes (`WeaponArm._shoulders_back`,
  `shoulder_ahead_most`), a fist up by the face (not one low by the chin,
  under the view already) is held `fist_ahead` out in front of them and an
  elbow nearer than `elbow_clear` is bent out and down (`_eye_clear`), in
  every view. Anything more than 40 degrees under the eye line is off the
  screen, so a blow aimed low has to rise into the view as it lands: the
  body blow is keyed that way.
- Combo feel (Caleb's Sifu-style spec, every melee weapon). A light
  pressed during a string's first or second recovery cancels it once the
  weapon's momentum is spent (`carry_through`, "Speed follows weight";
  `MeleeWeapon._cancel_recovery`), so a string runs pose to pose. Fists and one-handed weapons only: a two-hander's recovery is its
  commitment and always runs out (`_past_impact_hold`, Caleb's call in the
  combat plan). A dodge started in a recovery past the impact hold
  (`light_cancel`, 0.06 s, whatever the weight) cuts it short too, light or heavy (`MeleeWeapon.on_dodge`, called by
  `Actor` as the dash starts; the weapon still waits out the dodge and its recovery),
  and the same two-hander rule applies. A dodge never takes back a windup:
  a swing begun is thrown; the clips blend `blend_time` (0.09 s) between blows and
  `settle_time` (0.22 s) back to ready; brief press-and-release holds under
  `MeleeClips.charge_heavy_from` preview the light a tap would bring instead
  of snapping briefly into the heavy clip (never the heavy's own first
  frames: 80 ms into a hold the hand jumped back 40 cm), and `MeleeClips`
  fades out in crouch, slide, and air so standing boxing poses never fight locomotion. The old whole-body
  `"attack"` clip plays only while standing still on foot and clears on
  stagger, feint, finish, or movement past walk speed. Every light on the ground drives
  the body `strike_step` (0.2 m) forward through its windup
  (`_strike_step`, paying back the ground's pull on the lunge), turned
  toward a foe within `strike_homing_deg` (15°) and never into one already
  inside `reach * light_close`. The step rides on top of the walk, and the
  walk keeps following the move keys through the windup
  (`Actor.walk_target`, eased at the ground's pace in `_carry_lunge`), so
  a strike never locks the steering; it reads only the command, so a
  client and the server steer it the same. A light's close-in step at a
  foe just out of reach, a heavy's lunge and a dash-strike still hold
  their line. A hitstop (`hitstop`, 0.06 s, per weapon; a heavy
  `HEAVY_HITSTOP` and a two-hander `TWO_HAND_HITSTOP` times it) slows only
  the shown swing and pose (`shown_pace`, "Linked blows"), never the body's move: it comes from a local
  guess at the hit, and a client must move the body as the server does.
  Movement never reads it. Checks: `tests/melee_steer_tests.gd`. Each further light of a combo lands `combo_pitch_step`
  (4%) higher and `combo_volume_step` dB louder, and a combo's third
  blow, a heavy and a staggering parry add `finisher_thump` (the
  "melee_heavy" voice pitched low and "impact_hard" pitched up as the
  snap). View only.
- Speed follows weight (Caleb's call: "make sure the speed is reflective of
  its weight so you cant spam and the enemy ai isnt spammy", with momentum,
  air friction, wind-up and follow-through). `SwingWeight` works a blow out
  as a weight on the end of an arm: driven round against the air into the
  strike, then stopped by the same arm.
  - An item's `weight` (kg, the number on its card), `balance` (metres past
    the hands) and `face` (square metres through the air) give `draw`, the
    least wind-up it could honestly show, and `carry`, how long its momentum
    runs on. No weapon's `light_windup` may be under its draw nor its
    `light_recover` under its carry (a test checks every item); give a new
    weapon its three numbers and set the rest at or over what they say.
  - However fast the button goes, the next light waits for the carry
    (`MeleeWeapon.weigh`, `carry_through`). Hits land this far apart: fists
    0.25 s, knife 0.27, sword 0.38, hook blade 0.40, katana 0.47, reed spear
    0.48, axe 0.48, lancer spear 0.55, hammer 0.85. The shown follow-through
    is at least as long.
  - A string's third blow pays its whole recovery (x1.6), so the next string
    starts 0.53 s (knife) to 1.23 s (hammer) after it. The guard still comes up
    in any recovery and a one-hander can still roll out of it.
  - A swing that meets nobody has nothing to stop it: `miss_carry` (1.5) times
    the carry.
  - Air is a small thing beside the weight, as it is in life; a broad head
    loses a little speed to it and stops a little sooner.
  - A string begun as a riposte never crushes a guard (`guard_crush`), or an
    axe's paid a whole life for one parry.
  - Enemies breathe: the pause is counted from the end of a swing's own
    recovery (`BotBrain.swing_breath`, `kit_breath`), so a heavier weapon
    swings less often, and a foe's recovery is no opening until it is over
    (`_breath_left`; a stagger or a won parry still is). In a crowd one
    enemy's swing at a person holds the others' back until `crowd_beat` after
    it lands (`SquadBoard.may_swing`, `swing`, `stop_swing`); rival raiders
    and bots fighting bots keep no turns.
  Checks: `tests/swing_weight_tests.gd`.
- Linked blows (Caleb's pick, "Link the blows": follow-ups come sooner, an
  impact slows the blade and never freezes it, and a strafed combo keeps
  alternating; defenders get less time to answer follow-ups).
  - Against a blade a string's first light shows all of its `light_tell`, its
    second and third `chain_tell` (half) of it (`next_tell`), whoever is in
    front: a follow-up is no quicker against a gun. Never so little that a gap
    is under the 0.2 s parry window. How far apart they land is the weapon's
    weight ("Speed follows weight"): a guard raised 0.22 s after a sword's hit
    has to parry the next. What keeps the whole
    tell: the light after a string's third (the defender's breath), a late cut
    (it is thrown to catch a guard, so it must be seen), and every light of a
    string begun as a riposte, or a parry's answer lands a third cut.
  - Bots take the same rules both ways. A bot reads a follow-up sooner by what
    its tell lacks (`tell_cut`, `BotBrain._guard_against`), or its
    `guard_reaction` came after every one of them.
  - A clean hit starts the hold at `HIT_SLOW` (0.35) of the swing's pace and is
    back to all of it by its end; steel on steel presses on at `BIND_SLOW` for
    `BIND_HOLD`. Ask `shown_pace()`, never stop a clock on `is_held_by_hit`.
  - A string begun strafing goes from side to side for as long as it runs
    straight on, starting the way you move (`next_stance`). It has no overhead:
    after a forehand that threw a sword's hand half a metre in a tick.
  - A short windup spreads the weapon hand's way evenly over its ticks
    (`MeleeClips._drawn`, `even_pace`), or most of it goes in one.
  Checks: `tests/melee_linked_tests.gd`; by eye against a foe with
  `visual_check.tscn -- <dir> --melee-linked-only`.
- A blow on its way is told on the attacker, never on the HUD (Caleb's
  pick, "clear warnings"; there is no mark round the crosshair and none may
  come back). `Actor.telegraph(seconds, kind)` is the one hook, called from
  `MeleeWeapon._begin_windup` (a light with a real tell, every heavy and
  ability) and `kick`; a creature's own attack may call it too, and the
  player's own blows never tell. The kind says what answers it
  (`MeleeWeapon.tell_of`): `TELL_LIGHT` parry it now, `TELL_HEAVY` parry it
  later, `TELL_UNBLOCKABLE` (the kick, the axe's hook) no guard stops it. A
  new blow that goes through a guard must tell as unblockable. Each kind has
  its own sound, told apart by shape and not only pitch so it works for a
  blow from behind (`Actor.TELL_VOICES`: one short high ring, a hum that
  rises until the blow lands, two low knocks), and its own shape on the body,
  told apart without colour (`StrikeTell`, `core/visual/strike_tell.gd`, hung
  by `ActorSkin`): a thin glint running up the edge once, a broad glow that
  fills the weapon as the windup runs, a cross-shaped flare throwing out two
  rings at the raised knee or the hook. It rides the weapon, fist or knee on
  the pose just made (`skeleton_updated`), goes dark the moment the windup
  ends (a hit, a feint, an interrupt), fades right in front of the eye so it
  never tints the whole view, and is one card a body, drawn only within
  `range_m` (30 m). View only, the same from every camera. Checks:
  `tests/melee_turn_tests.gd`; see it with `visual_check.tscn -- <dir>
  --melee-tells-only [view=third] [weapon=<id>|fists] [only=light,kick]`.
- Weapon abilities are data: the item's `ability` stat picks one on
  `MeleeWeapon`, fired by its own press (`ActorCommand.weapon_ability_pressed`,
  Q or the mouse's thumb button, `MeleeWeapon.weapon_ability`) and spent for
  `ability_cooldown` from the press. The first is the Breaker Hammer's
  "ground_pound": a windup longer than its heavy, the hammer driven into the
  ground (`swing_arc` reaches the ground at the hit), and a ring
  (`ability_radius`) through everyone on the ground near: a little damage
  through `Combat.deal` as a melee hit, so a guard stops it and a parry
  staggers the pounder, then a knockdown and a shove out and up
  (`ability_knockdown`, `ability_knock`, `ability_lift`). Anyone more than
  `POUND_HEIGHT` above rides over it. A knockdown (`Actor.knock_down`) is a
  stagger that also stops walking; the server sends it in the state
  (`ActorCommand.STATE_KNOCKED_DOWN`, past bit 31, so states only) and
  `ActorSkin._show_knocked_down` poses it by what is left, so every view
  shows the same moment: a person is thrown onto the back (`knock_fall`,
  the library's "Hit_Knockback"), lies there and pushes up to stand
  (`knock_rise`, "LayToIdle" from `knock_rise_from` to `knock_rise_to`),
  the fall taking at most `knock_fall_time` and the rise `knock_rise_time`
  (a short knockdown splits its time between them). Both play at the speed
  they are shown at, never held still, or the blend in from the stand
  never finishes. A body without those clips plays the death clip's fall,
  holds it and plays it back up. A bot pounds when the pound is
  ready and a second foe stands in its ring, now and then on one alone
  (`BotBrain._wants_pound`, asked only as a hammer bot picks a swing). Check with
  `visual_check.tscn -- <dir> --moves-only weapon=<id> only=ability`
  (bots stand where the ability needs them; `frames` for a clip).
  Every melee type has one (`MeleeWeapon.ABILITY_NAMES`), each weighted
  alike in the budget so none buys power with it: the knife's
  "shadow_step" (a crouch, then through to just behind the foe in front,
  turned to their back through `Actor.turn_request`, which the player's
  controller takes as the view's yaw; nothing in front, no cost), the
  swords' "counter_stance" (the guard shown for `ability_windup`; a melee
  hit from the front is parried there and answered by a quick riposte,
  `_counter`, ahead of the plain guard in `modify_incoming`; a kick still
  goes through), the axes' "guard_hook" (kind "hook": through any guard,
  tearing a held one open, a pull a step in; a dodge slips it), the
  spears' "vault" (planted, then up and ahead, the heavy from the top a dive
  slam or air-lunge) and the hook blade's "trip" (a blockable low cut that
  knocks down). Bots use all but the vault (`BotBrain._wants_ability`).
  Melee is made to answer guns (DESIGN.md "Melee against guns"): blades go
  past armor (`DamageInfo.armor_pierce`), a heavy started sprinting is a
  dash-strike (`dash_range`; with `dash_through`, a charge that runs its
  whole length past a foe who steps aside), a light while moving back at a foe behind is a
  back strike, and a fresh guard deflects small-arms rounds for
  `deflect_window`, rearming after `guard_rearm`; a gun's round carries its
  `DamageInfo.weapon_id` and `undeflectable_tags` (marksman, power) go
  through any guard (a world's own marksman rifle, no item, names the item
  whose rounds it fires, `Gun.rounds_as`). A heavy started at a sprint is a
  rush (`is_rushing`): until it strikes it turns the same rounds from the
  front, each for `deflect_stamina`, and one it cannot pay for lands whole.
  A kill gives `kill_stamina` back: every hit this weapon deals goes
  through `MeleeWeapon._deal`, never `Combat.deal` straight. Both are only
  for a weapon someone brought in (`carried`, set by
  `Loadout._setup_weapon`), not fists or the blades worlds build for their
  armies and beasts (`tests/melee_crowd_tests.gd`; measure with the duel
  bench's `--rush`). Noise is `Combat.noise`, which only guns call (a person's
  shot, at most every `Gun.noise_every`): patrolling bots hear it through
  `Actor.heard`. Never make a blade call it; melee kills are silent.
  Each weapon fights its own way (Caleb's call: every attack and guard
  matches how the weapon is really used; view only). A person shows it with
  the weapon's clips ("A set for each weapon", above); a body the clips do not
  fit, and the arm's reach under a clip, use the keyed techniques here. Its
  `swing_style`
  ("slash", "thrust", "chop", "cut"), `heavy_style`, hold and hands pick a
  technique (`ActionPose.technique`): a table in `ActionPose.techniques` of
  keyed swings per side (and a heavy from the middle) and a guard per side.
  Each swing is three keys, windup, contact and follow-through, each the
  weapon hand and the way the blade goes, so the blade turns through the
  cut edge first (`technique_blade`, `keyed_reach`) and every strike meets
  the foe in front of the chest where the eyes see it; each guard holds the
  weapon across its side in front of the body. The sword cuts diagonally
  and thrusts for its heavy, the axe chops from high behind the shoulder,
  the knife slashes short in a forward grip and stabs for its heavy, the
  hammer is hauled over in both hands, the spear thrusts from the hip, and
  the katana keeps its kenjutsu cuts (kesa-giri, gyaku-kesa, shomen and a
  tsuki, both hands on the handle). The katana (the Arc Blade) is a
  two-hander in play too (Caleb's call): tagged "two_handed", it walks at
  the two-hand speed and its heavies stagger and break armor. It is the one
  two-hander not carried across the body (`Look.is_carried`): it keeps its
  ready hold, the hilt in front of the body's middle where the off hand
  can close on it, and the off hand never leaves the hilt. With no handle
  read off its shape, its off hand's place is by the pommel
  (`Look._melee_model`).
- Where a weapon is held, and what of it lands (Caleb's call: never an axe or
  a hammer by the bottom of its haft, and the right end of every weapon does
  the hitting). The hand's place is the fourth field of a `MELEE_MODELS` row,
  metres up from the foot; `Look.haft_grip` takes it for a haft, while a hilt
  is held right under its guard (`_fit_hands`).
  - Axes: 0.26 of 0.95 m, a hand choked up with the haft's foot behind it.
  - Hammer: 0.42 of 1.27 m, the left hand by the foot of the haft; the two
    close on each other as the head comes round (`FOOT`, `CLOSED` in
    `clips/hammer.py`), the way a sledge is swung.
  - Katana: right hand under the guard, left at the foot of a 28 cm handle, a
    palm between them (`BELOW` in `clips/katana.py`, the model's "off_grip").
  - Spears: the rear hand at 0.45 of 1.8 m, the front one sliding along the
    shaft ahead of it.
  - Sword and hookblade: under the guard. Knife: reversed, a full fist.
  A longer haft goes on below the hand, so the head stays as far past the hands
  as the clip's `tip` and the item's `balance` say; move one and check all.
  A clip's hit pose has the striking part on the line to the foe, not already
  swept past it, and a reversed knife's stab names where its point goes
  (`point` in `clips/knife.py`). `tests/melee_strike_tests.gd` checks both.
- Fitted grips. A person's weapon hand closes round each melee model's own
  handle, not with the one fist every handle used to get (Caleb saw fingers
  through every handle). `tools/blender/make_grips.py` fits the fingers in
  Blender, joint by joint, to the handle as the game draws it and where the
  game closes the hand (`tools/blender/game_grips.gd` builds each holder the
  way `Look._melee_model` does), for each body build, into
  `assets/characters/humans/clips/verge_grips_<build>.glb` (one finger pose a
  model, named by `Look.grip_name`) and `.tres` (where the handle runs, in
  the hand's own frame). `Look._melee_model` names the grip on the model
  ("grip_clip" meta); `WeaponArm.use_grip` closes the weapon hand with it
  and runs the handle where it was fitted, and gives the one fist back for
  a gun or a body that is not a person's (`WeaponArm.build` empty). The off
  hand keeps its fist. Each is fitted twice: the clip sets hold a handle
  aslant across the palm (`vb.GRIP_TILT`, 40 degrees), so there is a second
  pose, `<name>_Lean`, that `WeaponArm` closes to and runs the handle by as
  far as a set is shown (`clip_lean`, `_leaning`); ask `handle_axis()` and
  `handle_middle()` where the handle runs, never `_grip_axis`. Handles are drawn no thicker than
  `Look.grip_radius` where hands hold them (`Look.slim_handle`, Caleb's
  call: the models came 5 to 10 cm thick); view only. A new melee model, or
  a change to a model, its length, `grip_radius` or `_fit_hands`, needs
  `tools/blender/run.sh tools/blender/make_grips.py` again
  (`tests/fitted_grip_tests.gd` fails on a model without one). Check by eye
  with `visual_check.tscn -- <dir> --grips-only`.
- Hand-keyed clips. A person's one-handed "slash" (the sword and the
  hookblade), and the bare hands' "box" (`clips/fists.py`, `--set fists`,
  `verge_fists_<build>.glb`), are shown by clips keyed in Blender by the joints
  (`tools/blender/clips/sword.py`, Caleb's pass: the shoulder, elbow,
  forearm and wrist working together, a full-body swing with footwork, the
  edge rolled onto the cut), exported per body build by
  `tools/blender/run.sh tools/blender/build_clips.py -- --set sword --norender --body <build>
  --export assets/characters/humans/clips/verge_sword_<build>.glb` (with
  `.marks.json`, the frames of each clip's lead, hit, follow-through and
  ready). `MeleeClips` (`core/visual/melee_clips.gd`, loaded by
  `Look.melee_clips`) picks a clip and a frame from the weapon's state each
  pose, never playing it through: the windup draws to the lead mark
  (`windup_coil`, from where a charge left the heavy), the swing's arc
  lands the hit mark as the blow does (`swing_frame` takes the arc's easing
  back out, so the clip keeps its own pace), the recovery runs to ready, a
  held guard raises its side's guard, and a parried blow plays the parry's
  beat. It lays the trunk (and the legs, standing still or lunging) right
  after the relaxed legs, and both arms after the weapon arm has reached
  (`WeaponArm.clip_weight` eases the reach and the shoulder turn away and
  holds the weapon as the clip's fist did, `CLIP_GRIP_TILT`); the head
  still looks where its owner aims. The melee timing is the weapon's: a
  light's windup is a tenth of a second, so its clip's draw goes by fast.
  The old whole-body "attack" clip plays only for weapons the clips do not
  cover. A change to a clip's keys needs the export again for all four
  builds; check with `tests/melee_clips_tests.gd` and by eye with
  `visual_check.tscn -- <dir> --sword-clips-only` (run with
  `--fixed-fps 60`).
- A blow flows into the next pose. A recovery starts from the frame the clip
  is showing, whichever way the swing ended, runs on to `ready` no faster
  than `recover_rate` clip frames a second (a one-handed blade's at
  `home_rate`), and plays out even when the
  weapon is free again first; a new blow takes over at once. What fades is
  how far the old pose was from the new clip's (`_leave`), while the new
  clip already runs, so the first frame after a press is the blow's own; the
  same blow twice in a row blends into its own start the same way (a blade
  over `again_time`, it has its whole arc to go back over), never
  back through its hit. The clip's
  weight comes in and out turning the short way it started
  (`MeleeClips._toward`), so an arm half way round never swaps sides. The
  edge turns to lead the cut quickly but not in one frame
  (`WeaponArm.clip_lead_rate`), and only as far as the tip travels across
  the blade (`clip_lead_across`): a thrust has no leading edge. Timing is the weapon's: none of this
  changes when a blow lands, cancels or can be parried.
- A clip on the move without the footwork above (sprinting, or a set that does
  not "step"). The gait has the hips and the legs, so the turn the
  clip has in the hips goes onto the spine, shared by its three joints
  (`MeleeClips._lay_body`; on one of them it was more than a back turns, and
  strafing left `JointLimits` took it back once the arms had reached: the
  head and chest looked away from the foe and the lead arm locked out). Each
  clip carries a reach track (`keyer.reach_track`: both wrists, forearms,
  the hips and the shoulders each frame, in `marks.json` under "reach"), and
  `WeaponArm.clip_reach` lays the wrists on it: a set that "steps" carries
  it with the shoulders, lean and all, so a punch at a run goes out as far
  as one thrown standing, any other only up and down with the hips
  (`MeleeClips.reach_places`). What carries it is read as last posed
  (`_carriers`): between two poses the skeleton has the gait's own back.
- A beast's attack is the same kind of clip, keyed on the walking
  skeleton every beast rides (`tools/blender/creatures/attacks.py`,
  `creature_attacks.glb`), three to a set: from the right, from the left
  and the heavy's ("Claw_R", "Claw_L", "Claw_Over"). The stalker, the
  broodlings, the feral and the hound rake with their claws; the shellback,
  the elder and the magma crawler ram; the lurker, the drowned and the
  burrower coil and snap; the keeper and the brood mother drag their hooks;
  the bloater slaps. A skin names its set with "attack_set". Forelimbs have
  bones of their own (`tools/blender/creatures/forelimbs.py`,
  `CreatureModel._add_bones`), turned by the clip's "arms" marks.
- `BeastAttack` (`core/visual/beast_attack.gd`) shows them, as a layer over
  the animation player, never a clip played on it: held at a frame there a
  clip's blend never moved on, and a beast on its feet attacked without
  moving at all. Every pose it picks the clip by the side the blow comes
  from and the frame by the melee's own state: "lead" is drawn over the
  windup (`windup_coil`), the blow over the swing (`MeleeClips.swing_frame`),
  and the recovery goes on from the frame the blow got to and plays out. A
  new blow blends in from the pose shown and a feint eases back. On the move
  the gait has the legs. Check with `tests/beast_attack_tests.gd`, by the
  numbers with `anim_bench.tscn -- --foes all`, and by eye with
  `visual_check.tscn -- <dir> --foe-melee-only foes=stalker move=combo`.
- The sword clips' weapon arm is keyed by the upper arm's, forearm's and
  blade's ways, and how the forearm is turned about its length is worked out
  over the whole clip at once (`keyer._turn_hands`): a blade lying along the
  forearm says nothing about it, and decided frame by frame the hand flipped
  over at a thrust's hit. An arm thrown from down to up needs a key on the
  way, out past the side, or the elbow swings round the shoulder in a frame.
- A knife is held reversed whatever is done with it (Caleb's call), by the
  clips and the techniques alike: it never turns over in the hand
  (`ActionPose.ready_holds`). A weapon drawn after one held the other way
  round comes round over `WeaponArm.turn_over_time`, the wrist following,
  never thrown round in a frame.
- The Marsh
  Hookblade is a one-hander with a look of its own ("hookblade" tag, its
  `Look.MELEE_MODELS` row): the plain sword with its point curled back over
  the spine into a hook (`Look._hook_bits`), held and swung like a sword.
  The keys are a bare body's (the bare hands' are fitted to each build's
  own head and shoulders as they are exported, `fit_body` in `keyer.py`);
  worn armor and the chest's lean are made room for as the arms reach (`WeaponArm._keep_clear`, see
  bodies-and-animation.md), so a technique never needs keys per frame
  weight, and `--swing-clip-only` measures every swing in every frame for
  arms through the armor. `swing_scale` draws a small weapon's keys in toward
  the middle (`swing_centre`). A new melee weapon picks a style, or a new
  technique gets a table; `view_match_tests.gd` (`_check_techniques`)
  checks that every weapon's strikes are in view and its guards show their
  side. Every swing leads with the weapon's striking face (an axe's bit, a
  hammer's face, a blade's edge): each model is turned about its length so
  that face points along `Look.STRIKE_FACE`, the way `ActionPose.cut_edge`
  says every technique leads, from the face the model has in its own space
  (the last field of its `MELEE_MODELS` entry; a pack model may face any
  way across, so it is read from the model, never assumed). The edge turns
  toward where the tip actually travels, the hand's path and the blade's
  turn together (`ActionPose._blade_at`). The arm keeps it there: the
  forearm rolls the fist round toward the blade before the wrist bends
  (`WeaponArm.forearm_roll_limit`, keeping the way it last rolled near a
  half turn, `roll_keep`, so a guard held on the move never flips each
  stride, and, for a blade held reversed, never faster than
  `roll_rate` from where the fist lay, not from the arm's own turn under
  it, or the blade swings with the run, and keeping most of the roll it had while the blade lies nearly
  along the forearm, where the roll is barely defined and could throw the
  hand across mid-swing), and the handle turns in the fist so the face matches the
  technique (`WeaponArm._face_strike`). `melee_orientation_tests.gd` plays
  every swing of every melee weapon and checks the face leads through the
  hit, and `melee_guard_move_tests.gd` that a guard holds steady on the
  move; a new melee model needs its face and an entry in both.
  `ActionPose.windup_reach`/`follow_reach` and
  `MeleeWeapon._animate` read `style_now()`. The shown swing starts
  `SWING_LEAD` before the strike and speeds into it (as the
  `SWING_EASE_IN` power of the lead's share: seen on its way, never one
  jump from windup to hit), half its arc at the
  hit, then eases out (`MeleeWeapon.swing_arc`; both views read it); a
  windup keeps coiling back (`windup_coil`); two-handers swing slower and
  turn the body more, hold their follow-through longer (`ActionPose.two_hand_follow`,
  `TWO_HAND_RECOVER_HOLD`: the first part of the recovery stays down in the
  swing's weight before hauling back up) and pause longer on a landed hit
  (`MeleeWeapon.TWO_HAND_HITSTOP`; `melee_weight_tests.gd`). A new melee weapon picks a style; check it by eye with
  `visual_check.tscn -- <dir> --swing-only` (run with `--fixed-fps 60`),
  which films each move frame by frame, or quicker, one weapon's stance,
  swings and guards from the front, the side and the eyes at once with
  `--technique-only <item id>`. Every melee
  model is dressed as tech by `Look._tech_melee` (`assets/shaders/melee.gdshader`):
  bare metal becomes brushed steel, fittings dark gunmetal, wood and wraps
  black polymer, all worn at the corners and dirty in the seams like the
  guns ("Field-worn"). The energy, in the weapon's rarity color, is a
  hairline on the cutting edge and a little heat behind it, never a glow on
  the flat, the outline or the grip (`edge_core`, `core_glow`, `edge_heat`,
  `heat_glow` in the shader). Our own models bring an atlas of where the
  corners, seams and the ground edge are (`<name>_Wear.png`, baked by
  `tools/blender/melee.py`); a part built in code takes its edge from its
  own box, across the length the mesh actually lies along
  (`Look.blade_axes`, `_up_axis`; a pack mesh may lie along Z). A hammer
  has no edge, only its vents are lit, and scrap plates have none. Guns wear the same house finish (the weapon pass, to sit with
  the sci-fi armor, helmets and vehicles): `Look._dress_gun` turns a pack
  model's dark parts graphite (`GUN_FRAME`), its light parts ceramic
  (`GUN_SHELL`) and its warm parts the gun's
  `GUN_GLOW` colour, lit softly, never a whole part aglow; each gun then
  wears its own kit (`Look._gun_kit`: coils, cells, a drum, a shell carrier),
  under a "Kit" node that `_measure_mounts` skips, so a kit never moves a
  grip, a sight or the muzzle. Power weapons are built in the same finish
  (`_power_model`). The melee models are our own (`tools/blender/melee.py`,
  `assets/weapons/verge/melee`, `Look.OWN_MELEE`, `Look.melee_path`): the
  sword (scrap blade, hookblade and the plain blade, one file scaled), the
  Arc Blade, the knife, the axe and the hammer, each standing along +Y from
  its pommel with its edge or face toward +X, in three materials ("Edge",
  "Fitting", "Wrap") that `_tech_melee` reads by lightness. Each keeps its
  old length, and its guard sits where the old pack model's hand closed, so
  the holds and clips keep their reach; a folding blade's guard is one
  piece with its pommel, so the fold takes only the blade. After changing
  one, re-fit the hand (`tools/blender/make_grips.py`, which fits with the
  handle square to the hand, `vb.GRIP_TILT` 0). Compare every weapon side on with
  `visual_check.tscn -- <dir> --arsenal-only` (`ARSENAL_IDS` picks rows). The scrap kit's blade
  (`starter`) is a sword made from scrap (Caleb's call): `Look._scrap_bits`
  welds crooked patch plates and rivets on the blade, winds wire round the
  grip and threads a nut on for a pommel, and it runs dim and worn
  (`scrap_energy`, `scrap_wear`). A holstered blade is worn
  folded away (the last field of its `MELEE_MODELS` entry: "blade" draws the
  blade into the hilt, "telescope" slides a spear shaft, or an axe's or
  hammer's haft above the hand, into itself, `Look._haft_fold`, so every
  melee weapon is worn retracted) and
  slides out once drawn (`Look.set_extend`, timed by `ActorSkin._update_fold`).
  Folding is done in the shader's vertex step, so it is view-only.
  Every material Look swaps onto a blade's mesh (folded, part drawn, storm
  lit) is kept alive on that mesh node (`Look._hold_material`): one freed
  before the node logs an error each time the blade is put away and freed.
- Melee attacks share one button (Caleb's call): a tap of `ActorCommand.primary`
  is a light attack, released before `MeleeWeapon.hold_time`; holding past it
  starts the heavy (a dive slam in the air) with its full visible windup. A bare
  `primary_pressed` with no hold is a light (how bots swing), and
  `tertiary_pressed` still asks for a heavy outright, but no key binds it.
  A press made while the blade is busy is kept (`press_buffer`) and plays
  once it is free, and the time a tap was held counts toward its windup (down
  to `light_windup_floor`). A heavy lunges at the foe in front and stops at
  striking distance (`heavy_lunge` is its speed through the windup); in the
  air, at an airborne foe in the aim cone, it is the magnetic air-lunge
  (`air_lunge_range`) instead of a slam. A light steps you in through its
  windup to the foe in front further than `light_close` of `reach` (at most
  `light_close_step` metres, over at least `light_close_time`), so the cut is
  seen to meet the body: `reach` is forgiving, well past where the blade's
  edge is drawn, and a hit that lands with the blade visibly short was the
  armed melee's biggest jank (filmed on Caleb's PC; Sifu steps into every
  strike). `tests/melee_step_in_tests.gd`. Lunges are held by
  `MeleeWeapon._carry_lunge` from the command and the foe's position as the
  attacker saw it (`Combat.positions_seen_by`), so they predict online.
  A strike that reaches someone emits `MeleeWeapon.contact` on every machine
  it is simulated on, with a local guess at the guard; the views answer that
  at once, and the server's `hit_confirmed` only drives the hit marker. A
  clean blow is heard where it lands (`MeleeWeapon.impact_voice`:
  "melee_hit", "melee_armor" on plates, "melee_heavy"; your own in your
  ears), never the gun's hit-marker tick; the blade's pose holds for
  `HITSTOP` (`HEAVY_HITSTOP` times for a heavy, `TWO_HAND_HITSTOP` for a
  two-hander) and the struck body's pose holds with it (`ActorSkin.hold_impact`,
  never your own body); the view kicks the way the blade swung, harder by
  `contact_weight` (`PlayerController.heavy_kick_gain`). A cut that lands
  glints where the edge is drawn (`MeleeWeapon.cut_point`) and throws
  sparks on through the body the way it travels (`cut_along`, `Fx.slash`,
  bigger for a heavy); the struck body is lit along its rim only, its own
  colours kept (`character.gdshader`), and a blade's hit flinches the body a
  step harder than a round of the same damage, at the shoulder the blow is
  swung at and away from it, or at the head from above (`Actor._mark_hit`,
  from `DamageInfo.direction`: a blow is dealt where its foe stands, at the
  feet, which used to double every foe over at the stomach).
- The trail. A swing leaves a thin sheet of cut air along the way its edge
  really went (`core/visual/blade_trail.gd`, `blade_trail.gdshader`), read
  each pose off the model as it is shown (its "edge_line" meta,
  `Look._note_edge`), never a path of its own, so it is right from every
  camera. It fades with the tip's speed, lasts a tenth of a second, and is
  drawn to 40 m, view only. A new melee model needs an edge or a head
  `_note_edge` can find (`tests/blade_weight_tests.gd`).
- Swings sound like their weapon (`swing_voice` in the item's stats; what
  the sounds are is in audio.md). The sound starts as the shown swing begins
  to move (`_begin_swing`), so it is loudest as the blow lands; a heavy is
  the same voice lower (`heavy_swing_pitch`), and a feint makes none.
- No arm turns over in one frame. The off elbow of a weapon in both hands
  is carried round, never flipped, where its pole lies in line with the arm
  (`WeaponArm._carry_off_elbow`); the forearm rolls at `swing_roll_rate` at
  most; and a clip that drives the point straight out is listed in its
  set's "thrusts" (`MeleeClips.SETS`), so no edge lead rolls its wrist.
  The off hand sits right on the haft held and on guard, and is eased a
  little short of it only through a blow (`_hand_on_haft`).
  Look for new flips with `anim_bench.tscn -- --kits hammer,blade --only
  light,combo,heavy --trace Wrist.R,UpperArm.L`.
- Hits land on the foe (Caleb's call, the reactive melee pass; DESIGN.md
  "Melee duels"). After a dealt clean hit, `MeleeWeapon._react` shoves the
  foe along the cut, leaning out from the attacker (`Actor.shove`: a push
  that eases off over `shove_time`, taken back off each tick like the air
  dash so walking carries on under it; `light_shove`, `heavy_shove`,
  `TWO_HAND_SHOVE`), and a clean light staggers an enemy bot quietly for
  `hit_stun` (`Actor.stagger(t, true)`, no notice). Only bots that do not
  play like people are stunned by a light (`is_stunned_by_lights`): a light
  never holds a player. A one-hander's unblocked heavy staggers for
  `one_hand_stagger`, a two-hander's for `two_hand_stagger`
  (`heavy_stagger_now`). Authority only, like all damage.
  A clean blow keeps its attacker's turn (Caleb's pick, "hits keep your
  turn"): the one struck cannot start a swing, a kick or a weapon ability
  until `turn_lead` (0.15 s, more than `clash_window`) after the attacker's
  own weapon is ready again (`MeleeWeapon._keep_turn`, `_ready_in`), so with
  the same weapon the attacker's next blow lands first with every melee
  type, a slow two-hander's too. It is never a stun: the guard, the roll and
  the feet are free at once, and a press made meanwhile waits in the same
  buffer as one made in a recovery. `Actor.lose_turn` keeps the time
  (`struck_left`, at most `turn_most`); a second attacker's blow adds
  nothing while it runs or for `struck_rest` after, so a crowd cannot keep
  anyone from swinging, and a body far bigger than a person ignores it. The
  server decides; it travels in the actor state (`WIRE_ACTOR_STATE` 5), and
  a client that began a swing before it heard takes it back
  (`Actor.take_struck`, `MeleeWeapon.hold_swing`), as the server never began
  it. A new weapon needs nothing for this, but it must pass
  `tests/melee_turn_tests.gd` (add it to `ARMS`). Against a
  foe with a blade a melee bot keeps its measure (`BotBrain.measure`: just
  outside the longer of the two reaches, `measure_gap`), drifting in and
  out of it (`measure_bob`) and circling (`circle_speed`, `circle_turn`);
  it walks in to `strike_share` of its reach to swing, back out to its
  measure once the swing is spent, and out of a swing it reads at
  `step_out_chance`, holds its ground (never walks in) while the foe
  winds up, never sprinting within `sprint_past` of its measure
  (`BotBrain._footwork`) though it may still open with a dash-strike from
  past it. A blade shorter than its foe's by `short_reach` presses in
  under the longer one instead of keeping the measure (at that measure
  the longer, quicker blade won every exchange), and a foe stepping into
  a bot's reach is met with a swing at `guard_skill` (at once when only the foe is closing,
  else a reaction after, `stop_hit_delay`, so two stepping in together do
  not swing on one tick and clash; how bots guard and mix their swings is in bots.md). It answers a
  clean cut once its stun ends (`_answer_struck`: a guard for
  `struck_guard` s at `guard_skill`, a dodge at `struck_dodge`, else a
  swing straight back). Checks: `melee_reaction_tests.gd`; see it with
  `visual_check.tscn -- <dir> --melee-hits-only view=side` (or `shoulder`,
  `eyes`; `guard` to compare a guarded combo; run with `--fixed-fps 60`).
- How a string ends is a choice (Caleb's pick, "combos with choices"), all
  on the one button. `MeleeWeapon.ending` names the blow under way, set as
  its windup begins from how many lights came first (`next_ending`). The
  finish is earned (Caleb's call): both lights before it must have connected
  (`string_hits`, `finish_hits`), struck or blocked, never missed, dodged or
  parried; after two that did not, a held blow is a plain heavy. A stagger
  ends the string, hits and all. Views read `ending`, so nothing shows a
  finish that was not earned:
  - Tap, hold: the **opener**. A heavy after one light, quick
    (`opener_speed`) and lighter (`opener_mult`), from the side. It knocks a
    guard held up open (`_open_guard`: a reel long enough for this weapon's
    next light, `opener_stagger`) and deals nothing through it. A timed
    block holds and a parry turns it, so it tells as a heavy, never as
    unblockable.
  - Tap, tap, hold: the **finish**. A heavy after two lights that landed, at
    `combo_heavy_speed`, over the top. What it does is the weapon's own,
    its `finish` stat (`FINISH_NAMES`): "shove" (swords) drives a foe struck
    clean about 2 m off; "slip" (knife) carries its user `slip_deg` round
    the foe, the view turning with it (`Actor.turn_request`), past a guard
    that does not turn too; "drag" (axe) pulls down any guard but a parry;
    "down" (hammer) knocks down for `finish_down`, short enough to be up and
    guarding before the hammer's next blow; "sweep" (katana) cuts all within
    `sweep_deg`; "spring" (spears) springs back out to the point's distance;
    "reel" (hook blade) hauls the foe in; "wind" (fists) takes
    `finish_wind` stamina.
  - Tap, wait, tap: the **late cut**. A light at least `late_after` after
    the weapon was ready again, the string still running. Against any guard
    but a parry it gets no timed block's discount and `late_bite` of it goes
    through (`DamageInfo.guard_bite`). The pause must be stood open (a
    guard, a stagger or a lost turn starts it over), so the foe may swing
    first. The string goes on after it.
  - Three taps still end in the third light's `combo_finisher_mult`, and a
    heavy after that is a plain one.
  The endings add no damage over what a chained heavy dealt before, and an
  opener or a drag never uses `guard_crush`. A parry starts a string of its
  own, so its answer stays under a whole life. Only the authority opens
  guards and moves foes; the slip and the spring move their own user from the
  command, so a client predicts them. `string_rest` keeps a slow weapon's
  string alive long enough for all three. A new melee type picks a `finish`
  (or keeps the sword's) and goes in `tests/melee_endings_tests.gd`. Bots
  press on after a light at `string_chance` by ring (`BotBrain._press_on`)
  and rest longer for it. Every set shows the endings with clips of its own
  (`Verge_<set>_Opener`, `Verge_<set>_Finish`; the bare hands'
  `Verge_Fists_Body`). See them with `visual_check.tscn -- <dir>
  --melee-endings-only [only=axe_finish]`.
- Who is winning is read off the body, never off a bar (Caleb's pick from
  the duel review, "seeing who is winning"; DESIGN.md "A broken guard is
  shown on the body"). It is all the stamina there already was.
  `ActionPose.worn` is how tired a fighter looks with a melee weapon or the
  fists up, from `worn_from` (0.85) of the stamina left down to `worn_full`
  (0.1). Worn, the hands sink and the blade's point droops (`sag`,
  `sag_offset`, `sag_turn`): all of it behind a guard, `sag_ready` between
  blows, none through a blow of their own (`fighting_now`), so every windup
  reads as it always does. A one-handed guard also drifts out to its own
  side (`sag_aside`), or it would sink across the eyes in first person. The
  chest slumps and heaves (`pant`), breathing is heard past `worn_heard`
  (`ActorSkin._update_worn`), and the blade's energy sinks and gutters
  (`gutter` in `melee.gdshader`), which only ever dims, so it is never taken
  for the glint of a blow on its way. View only, one body in both views: a
  sagging guard stops exactly what a high one does. The clips (sword, fists)
  and the techniques sink by the same offset (`WeaponArm.clip_reach`,
  `_droop_clip`), so a new weapon needs nothing. What is shown is
  `Actor.stamina_share`; online it is the server's (online.md). Checks:
  `tests/melee_worn_tests.gd` (add a new type to its `ARMS`); see it with
  `visual_check.tscn -- <dir> --melee-worn-only [weapons=<id>,...] [film]`.
- Pressure and finishing blows (Caleb's pick from the Sifu comparison;
  DESIGN.md "Pressure and finishing blows"). Stamina is the guard: never add
  a second bar for it. Two things wear it besides a blocked blow. A parry
  takes `parry_wear` (30) from whoever was parried, bot or person
  (`_parry_wears`). A clean blow takes `pressure` (0.45) stamina a point of
  its damage (`_press_guard`), so every weapon's budget wears alike, but only
  a person's blow and only from an enemy bot: between people whoever landed
  first would run away with the fight, and the armies' own battles stay as
  they were. A bot worn to nothing, by either or by a guard that could not
  pay, is guard broken (`Actor.break_guard`): `broken_left` holds it
  staggered, its brain sinks it down where it stands (`cmd.crouch`, so the
  body, its hit zones and every client agree with no pose of its own), its
  stamina stays empty, and left alone it gets up with `guard_back` of it.
  A person's guard never breaks this way: a parry that empties them holds
  them no longer than any parry does.
  The next press, tap or hold, with a broken guard in front within `reach` +
  `finish_step` is the finishing blow (`_finish_open`): the weapon's own
  "finish" clip at `finisher_speed` of a heavy, free, with its windup on
  show, and a blow like any other (`DamageInfo.finisher`, through
  `Combat.deal`), never a two-body animation. It takes an ordinary soldier's
  whole life; one with over `TOUGH_FROM` (200) health and armor loses
  `tough_share` (half) of its full health and has its guard back. Whom it
  works on is `can_be_finished`: never a person, a rival raider, a boss, a
  warlord, a walker or a body far bigger than a person, and none of those
  wear down by clean blows either. Bots hold their turn on someone
  finishing a foe (`is_finishing`, `BotBrain._may_attack`).
  Online nothing new is sent: a client reads a broken guard off the stagger
  and the empty stamina it already gets (`Actor.guard_broken`), so it
  predicts the finish as the server throws it. A test that wants a foe to
  stand for a person sets its "raider_kit" meta, or its guard breaks under
  the test's blows. Checks: `tests/melee_pressure_tests.gd`; see it with
  `visual_check.tscn -- <dir> --melee-pressure-only [only=<id>]
  [foe=gunners] [tough] [view=side|first|third]`; tune with the duel bench's
  `--pressure` and `--parry-wear`, which counts finishers a fight.
- Footwork matters while two blades face each other (Caleb's pick;
  `MeleeWeapon.squared_up`: a foe with a blade drawn, not on your side, in
  front within `duel_range`, 6 m). Against anyone else, or with your back
  turned, nothing below applies, so running from guns is unchanged.
  Backing away walks at `back_speed` (0.67) and a sidestep at `side_speed`
  (0.9), from the command (`footwork_mult`, inside `move_speed_mult`), so a
  client predicts it. A heavy or a dash-strike keeps following its foe
  through `heavy_track` of its windup (half; the hammer 0.6, its windup is
  longer), never past the metres or the speed the lunge had
  (`_track_velocity`), then holds its line; a `dash_through` charge never
  follows. So walking straight back loses to a heavy from inside about 4 m
  (4.6 m is out of a sword's reach) and a roll beats it from anywhere. A
  swing or a kick that meets nobody, a dodged one too, leaves the guard down
  for `miss_open` (0.2 s), and a guard held through that comes up untimed
  until it is let go; the roll and the next swing stay free, and a hit or a
  guarded blow recovers as quickly as before. Bots know it: one that steps
  out of a heavy it reads rolls (`BotBrain.step_out_roll`), except in the
  outer ring, which never dodges and is caught walking. Checks:
  `tests/melee_parry_footwork_tests.gd`.
- Melee is timing, not sides (Caleb's call, DESIGN.md "Melee duels"): the
  blade picks its own sides (`MeleeWeapon.next_stance`: a light combo runs
  right, left, over the top; begun while strafing past `strafe_side`, its
  first light is swung the way you move, left to the left and right to the
  right, bare hands with that side's fist, and the rest alternate from it,
  Caleb's calls 2026-12-24 and 2026-12-27, `tests/melee_strafe_side_tests.gd`; a heavy comes over the top, or from
  the side straight off a light), and a guard turns to meet whatever comes from the
  front (`_guard_toward`, `guard_dir` set by the hit), so nothing matches a
  side and `ActorCommand.stance` is unused. A swing still goes toward its
  stance (`attack_dir` is `swing_from(stance)`), and windup and guard poses
  must show their side; `threat_dir()` is what a defender reads. What a
  guard does is timing (online, judged by when it rose on the defender's
  screen, `parry_slack`, see online.md): a parry in `parry_window` (0.2 s:
  a guard raised as a light starts is only a timed block, one raised on
  seeing it still parries; the arc blade 0.23, the gutter knife 0.16; both
  windows count from when the guard rose on its owner's screen,
  `_guard_age`), a timed block in
  `timed_window` for `timed_block_cost` of the stamina, and a guard held
  longer drains (`_drain_held_guard`); a guard raised straight after one
  that met nothing is not timed (`guard_rearm`), one that met its hit in
  time rearms at once (`_guard_paid`). One parry earns one strong answer and
  never a kill from full health (Caleb's pick, "parries that need timing and
  pay fairly"): the parried reels for `parry_stagger` (0.7 s) or as long as
  the parrier's own heavy needs to land, at most `parry_stagger_most`
  (`parry_stagger_now`), the riposte's bonus stops at `riposte_most` (90), and
  the answer starts a string of its own, never a combo's finisher. A new
  weapon must pass `tests/melee_parry_footwork_tests.gd` (add it to
  `melee_turn_tests.gd`'s `ARMS`): lights or a heavy after a parry stay
  under 100 damage against a foe who holds the guard. A parry leaves a riposte ready
  (`Actor.riposte_left`): the next strike lands `riposte_mult` harder and
  drops the blade-on-blade tell (`light_tell`), so parry then strike is one
  quick motion (Sifu's), still with the weapon's own windup. How it all
  flows is measured in `tests/melee_flow_tests.gd`, for fists and a blade:
  motion on the press's tick (the arm draws back on the press,
  `ActionPose.charge_amount`), a guard up within 0.12 s of a strike
  landing, a mashed string with no press lost, and a riposte no slower than
  a plain light. Fists are blunt (`is_blunt`, the "box" style): a punch
  thuds (`impact_flesh`, `impact_hard` on plates) and puffs dust instead of
  a cut's glint. A blow landing on a windup
  interrupts it (`interrupt_stagger`); strikes landing together clash
  (`clashes_with`); the kick (`ActorCommand.kick_pressed`, V,
  `MeleeWeapon.kick`) goes through a guard and breaks it open but loses to
  a swing (the weapon is not cocked through it, `MeleeWeapon._animate`: the
  leg is the tell; a carried two-hander leans with the chest instead,
  `WeaponArm._keep_clear`). The kick works with any weapon in hand
  (DESIGN.md "Quick melee with a gun in hand"): with a gun the body's own
  `Actor.fists` kick for it (`Gun._kick`), the same kick, and it cancels a
  reload; views and bots read whose kick it is from `Actor.kicking_weapon`,
  never the weapon in hand. A kick started in a slide is a slide kick
  (`slide_kicking`): a shorter windup (`slide_kick_windup`), a little more
  reach, and on landing a shove along the slide (`slide_kick_shove`, by the
  slide's pace) and `slide_kick_stagger`, guarding or not; the slide
  carries on, and its lead leg is the kick, so no kick clip plays over it
  (`tests/gun_kick_tests.gd`; see it with `visual_check.tscn -- <dir>
  --moves-only only=kick,slide_kick gun`). Aim early in a heavy's windup feints it (`_try_feint`). The
  dodge is the dash (Alt, `Actor.dodge_style`; the rig's own dodge only in
  the air). Swings pass through it (`evade_left`), rounds do not. On the
  ground, rig or none, it follows the way the body moves, as Souls-likes do
  (Caleb's call):
  - Any way ahead or to a side it is a roll, a leap and then a somersault
    (`roll_time`, 0.8 s), its hit body low once it is down
    (`Actor.roll_low` in `HitBody.zones`). It goes at `roll_speed` out of a
    stand (about 4 m) or at the run's pace up to a sprint, a little quicker
    off the line than coming up (`roll_burst`). Swings pass through its first
    `roll_evade`, and it rests `roll_rest` before the next, so a body is safe
    no greater share of the time than with the old quick roll.
  - Further round than `step_from` from straight ahead, or from a stand with
    no way held, it is a step back (`_steps_back`, the `step_*` values):
    0.5 s, about 2.5 m, still facing the foe with the weapon up and the hit
    body standing, safe from swings as long as the old quick roll
    was (`step_evade`, 0.34 s), so backing off in time still beats a heavy. Nobody somersaults
    away from a foe they cannot see.
  - Out of a run the path bends into the dodge's over `turn_in_time`
    instead of turning in a tick; from a stand it goes at once.

  A blade or a fist answers `roll_recover` (0.05 s) after either; a gun, and
  any weapon after another dodge, waits out `dodge_recover` (0.2 s). It
  chains: a dodge pressed up to `dodge_keep` early (the last still resting,
  a stagger ending) goes as soon as it can, the way the keys point then,
  and an attack pressed in the roll's last `roll_press_keep` is thrown as
  the weapon answers. Presses kept longer feel like the game acting on its
  own, so keep both windows short. The view picks the clip
  (`ActorSkin._show_roll`; how they are made and blended is in
  `bodies-and-animation.md` "The roll"). The camera never turns
  with it, and both views show the same body. See the roll in first
  person, third person and side on with `visual_check.tscn -- <dir>
  --roll-only` (`--dirs f,l,r,b,bl` for each way from behind and above),
  and every frame of it chained with a run, a blow, a shot or a crouch with
  `--roll-flow-only` (`tests/visual/roll_flow.gd`);
  `tests/ground_roll_tests.gd` checks it. What a guarded strike,
  a reel and the feet look like is view only: `ActionPose.bind` (both
  blades meet at `ActorSkin.bind_point`, at the defender's guard, at most
  `GUARD_OUT` in front of it, with sparks off both blades, `Fx.slash`), `reel`, `footwork`; check with
  `visual_check.tscn -- <dir> --bind-only` (the foe is armed through
  `Loadout.refit`, so its blade has its model). Each technique moves the
  feet its own way (`ActionPose.technique_steps`, [windup, strike, rate]
  as multiples of the `step_*` values): a knife short and quick, a
  one-handed axe settling back further, a hammer hauling right back and
  driving in slowly, a spear lunging furthest, a katana a touch past a
  sword. See a weapon's swings with `--moves-only weapon=<id>`.
- The sparring partner in the base (`core/base/sparring.gd`, rules in
  `home-base.md` "The ring") throws these same blows by pressing the same keys and
  reads its answers off `Actor.hit_confirmed`, `DamageInfo.parried` and
  `blocked`, the guard's age and `MeleeWeapon.swung`. A change to a windup or
  the parry window needs nothing there; a new move or a new way to answer
  one is added to its `MOVES`, `RIGHT` and `WORDS`. In a bout it fights with
  `SparBrain`, the enemies' own blade fighting at three levels.
