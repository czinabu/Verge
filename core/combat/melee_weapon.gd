class_name MeleeWeapon
extends Weapon
## Blade-style melee.
##
## Attacks: a three-hit light combo, a heavy lunge, and a dive slam from the air.
## All on one button: a tap is a light attack, and holding past `hold_time`
## charges into the heavy (or the dive slam in the air). The tap strikes on
## release; the heavy shows its full windup once the charge turns into it.
## Every attack has a windup you can see, which is what makes parrying possible.
## A press made while the blade is still busy (mid-swing or recovering) is kept
## for `press_buffer` and plays as soon as it is free, so combos chain without
## pixel-perfect timing. The time a tap was held counts toward its windup.
## A heavy lunges at the foe in front of you and stops at striking distance; in
## the air, with an airborne foe in the aim cone, it becomes the magnetic
## air-lunge instead of a dive slam.
## Sprinting, the heavy is a dash-strike instead: it closes up to `dash_range`
## on the foe in front within the same windup, so a blade can reach a gunner.
## Backing away (move back) with a foe right behind you, a light attack is a
## back strike: a reverse stab behind you for `back_strike_mult`.
## Defense: hold block to stop hits from the front at a stamina cost. Raising the
## guard just before a hit lands is a parry: no damage, the attacker is
## staggered, and your next hit is a stronger riposte. Against small-arms fire
## the fresh guard deflects every round from the front for `deflect_window`; after
## that a held guard only turns aside part of each. A guard raised again too
## soon after the last (`guard_rearm`) gets no parry or deflect, so it has to
## be timed rather than spammed.
## Blades are quiet and slip past armor: melee hits ignore armor
## (`armor_pierce`) and never make noise (`Combat.noise`), so a blade kill does
## not bring the next patrol. Each melee item is tagged "one_handed" (moves
## faster) or "two_handed" (moves slower, and its heavies stagger and break
## armor), read with `is_two_handed_id`.
##
## Everything is directional. The actor's command carries a stance (overhead,
## left or right). An attack swings toward its stance: a left swing starts on
## your right and ends on your left (Caleb's call), so it comes from the
## mirrored side (`swing_from`). A guard covers the side of its stance, and
## only stops a melee hit that arrives at that side, so you read the enemy's
## windup and they read yours. Two fighters who both pick left meet: the left
## swing arrives on the defender's left.

signal swung(kind: String)
signal blocked_hit(info: DamageInfo)
signal parried_hit(info: DamageInfo)
## A strike reached `target`: emitted on every machine the swing is simulated
## on, before the server decides the damage, so the attacker's own view can
## answer at once. `outcome` is the local guess: "hit", "block" or "parry".
signal contact(target: Actor, outcome: String, at: Vector3)
## The shown swing begins to move, on every machine (view only: the trail
## behind the edge, `BladeTrail`).
signal swing_shown

enum Dir { OVERHEAD, LEFT, RIGHT }

const DIR_NAMES := ["overhead", "left", "right"]
const REST_POSE := -0.45
const GUARD_POSE := 0.25
const SWING_TIME := 0.16
## The shown swing starts this long before the strike lands (at most
## `SWING_LEAD_SHARE` of the windup), so the blade accelerates into the hit
## and arrives as the damage does, then eases out through the follow-through
## (`swing_arc`). View only: the strike still lands when the windup ends.
const SWING_LEAD := 0.13
## How sharply the shown swing speeds into the hit (the arc goes as this
## power of the lead's share): high enough that it accelerates, low enough
## that the cut is seen on its way, never one jump from windup to hit.
const SWING_EASE_IN := 1.5
const SWING_LEAD_SHARE := 0.6
## A two-hander's swing leads and follows through this much slower, so it
## shows its weight.
const TWO_HAND_SWING := 1.35
const WINDUP_ROLL := 1.1
## Where the blade ends its swing; recovery eases back from here to rest.
const FOLLOW_THROUGH := -2.1
## A strike counts this much of a body's width beyond `reach` and the arc,
## so one that visibly reaches someone's shoulder is not a miss.
const HIT_ALLOWANCE := 0.2
## How far past `reach` a body's middle may be and its hit zones still reached.
const BIG_BODY_REACH := 4.0
## How far to the side a side swing starts and ends, beside the hand.
const SIDE_REACH := 0.28
## A side swing sweeps across, more flat than a chop: its pitch at the start
## and the end.
const SIDE_SWING_FROM := 0.5
const SIDE_SWING_TO := -1.0
## The blade's pitch for a thrust, drawn back and driven out (point
## forward), and for a chop, raised behind the shoulder.
const THRUST_COCKED := -1.35
const THRUST_OUT := -1.6
const CHOP_RAISED := 1.45
## How long a landed strike holds the swing still (view only); a
## two-hander's lands with `TWO_HAND_HITSTOP` times the pause, its weight.
## The default of `hitstop`, which each weapon may set for its moves.
const HITSTOP := 0.06
const TWO_HAND_HITSTOP := 1.8
## A heavy's landed strike holds this many times as long as a light's.
const HEAVY_HITSTOP := 1.6
## How long a strike met by a guard holds still, while the two blades meet
## at one point (`ActionPose.bind`; view only).
const BIND_HOLD := 0.12
## How fast the shown swing still goes as a hold begins, of its own pace: a
## clean blow bites and is through again by the end of its `hitstop`, steel
## on steel presses on slowly for all of `BIND_HOLD`. Never 0: a blade
## stopped dead at each hit cut a string into pieces (Caleb's call).
const HIT_SLOW := 0.35
const BIND_SLOW := 0.15
## Where the blade is held, relative to the hand, for each guard.
const GUARD_OFFSET_OVERHEAD := Vector3(-0.25, 0.3, 0.0)
const GUARD_OFFSET_LEFT := Vector3(-0.5, 0.05, 0.0)
const GUARD_OFFSET_RIGHT := Vector3(0.12, 0.05, 0.0)

## Hold the attack button this long and it becomes a heavy instead of a light.
var hold_time := 0.25
## A press made while the blade is busy is kept this long and plays once it is
## free. Held, it keeps charging toward a heavy meanwhile.
var press_buffer := 0.35
## The time a tap was held counts toward its light windup, down to this share
## of `light_windup`, so a tap answers quickly but still shows a windup.
var light_windup_floor := 0.5

var light_damage := 28.0
var heavy_damage := 65.0
var reach := 2.8
var arc_deg := 110.0
var light_windup := 0.1
var light_recover := 0.28
var combo_finisher_mult := 1.5
var combo_window := 0.9
var heavy_windup := 0.4
var heavy_recover := 0.5
## Speed of the heavy lunge, m/s, held through the windup. It carries you at
## most `heavy_lunge * heavy_windup` metres, and stops at striking distance
## from the foe it aims at.
var heavy_lunge := 9.0
## With nobody to lunge at, a heavy still steps this far forward.
var heavy_step := 1.0
## Lunges stop with the foe this far inside `reach`.
var lunge_stop := 0.6
## Foes within this cone of the aim are lunged at.
var lunge_cone_deg := 60.0
## How far sideways the move must lean (of 1) for a string's first light to
## go to that side instead of the combo's own (`next_stance`).
var strafe_side := 0.5
## Online, a cut reaching a player whose guard is down waits up to this
## long (their `Actor.view_behind`) for the guard they may already have
## raised on their own screen: one raised before the hit showed there is
## judged as raised that long before it (a parry inside `parry_window`), one
## raised after is too late. Offline and against bots it lands at once.
var parry_slack := 0.15
## A dodge cuts a blow's recovery short this long after the strike (its
## impact hold, `on_dodge`): rolling clear drops the blade's work, so no
## weight is brought back round first.
var light_cancel := 0.06
## A light tapped during a string's first or second light cuts the rest of
## its recovery short once the weapon's momentum is spent, so a combo runs
## pose to pose, at the pace its weight allows and no faster however quickly
## the button goes (Caleb's call: speed follows weight, no spamming). Worked
## out from `kg`, `balance` and `face` (`SwingWeight`, `weigh`); a blade a
## world builds for itself keeps a sword's. The string's third blow spends
## its whole recovery.
var carry_through := 0.15
## What it weighs (kg), how far past the hands that weight sits (m) and what
## it pushes through the air (m2).
var kg := 2.0
var balance := 0.3
var face := 0.01
## A swing that meets nobody has nothing to stop it: its momentum runs on
## this many times as long (and the recovery, where that is shorter).
var miss_carry := 1.5
## A landed blow slows the shown swing for this long (`HIT_SLOW`; a heavy
## `HEAVY_HITSTOP` times it, a two-hander `TWO_HAND_HITSTOP`). Only the pose
## is slowed: the feet
## keep moving, and movement never reads the hold (view only).
var hitstop := HITSTOP
## Each further blow of a light combo lands this much higher in pitch and
## this many dB louder (Caleb: about 4% a step).
var combo_pitch_step := 0.04
var combo_volume_step := 1.0
## Every light on the ground drives the body this far forward through its
## windup (the strike's own step, Caleb's 20 cm), on top of any walking;
## a foe just out of reach steps you in further (`light_close`). Turned
## toward a foe up to `strike_homing_deg` off the aim.
var strike_step := 0.2
var strike_homing_deg := 15.0
## The step is carried on top of the walk, and the walk keeps following the
## move keys through the windup (`Actor.walk_target`, eased at the ground's
## own pace): a strike never locks the steering.
var _step_steers := false
var _step_vel := Vector3.ZERO
var _step_walk := Vector3.ZERO
## How fast the actor was walking when the lunge now carrying it began
## (only a strike's step carries a walk on; 0 for every other lunge), so
## the views keep a stepping body on its feet and a walking one in its
## gait (`MeleeClips`).
var lunge_walk := 0.0
## A light attack steps in up to this far when the foe is just out of reach.
var light_step := 0.3
## A light at a foe further than this share of `reach` steps you in to it
## through the windup, so the blade is seen to meet the body: `reach` is
## forgiving, well past where the blade's edge is drawn (Sifu's step into
## every strike). The step is at most `light_close_step` metres, taken over
## at least `light_close_time` seconds.
var light_close := 0.5
var light_close_step := 1.2
var light_close_time := 0.16
## The magnetic air-lunge: a heavy in the air at an airborne foe within this
## range and cone pulls you to them (design doc, "Melee air-lunge").
var air_lunge_range := 6.0
var air_lunge_cone_deg := 40.0
## What is left of the lunge's speed once it has carried you there.
var air_lunge_keep := 0.35
var slam_damage := 55.0
var slam_radius := 4.5
var slam_fall_speed := 32.0

var light_stamina := 10.0
var heavy_stamina := 28.0
var slam_stamina := 20.0

## Hits from within this arc in front of you can be blocked.
var block_arc_deg := 130.0
## A guard raised this recently counts as a parry: short enough that one
## raised at the start of a light is only a timed block, long enough that
## one raised on seeing the light (about 0.3 s) still parries it.
var parry_window := 0.2
var block_stamina_per_damage := 0.6
## Blocking rewards timing over holding (Caleb's call): a guard raised
## within `timed_window` of a hit is a timed block and pays only
## `timed_block_cost` of the stamina; a guard held longer drains
## `hold_drain` stamina a second, growing by `hold_drain_ramp` of it for
## every second held, and pays full price for every hit.
var timed_window := 0.4
var timed_block_cost := 0.15
var hold_drain := 5.0
var hold_drain_ramp := 0.6
## Blade against blade, every light shows this long more windup than its
## weapon's own, so a defender can see it coming and time a guard (counted
## from the press, the hold of the tap included). Against anyone without a
## blade drawn the cut stays quick, so a blade still beats a gun in reach
## (`facing_blade`).
var light_tell := 0.2
## The share of `light_tell` a follow-up keeps (Caleb's call: linked blows,
## and less time to answer them). The first light of a string, a late cut
## and whatever comes after a string's third keep all of it. Never 0: a
## sword's cuts then landed 0.18 s apart, too quick for a parry to be timed.
var chain_tell := 0.5
## A blade only turns aside part of a bullet.
var bullet_block_fraction := 0.5
## False for a guard that stops no round at all (bare forearms, `fists`).
var stops_bullets := true
## Share of a melee blow a held or timed block stops (bare forearms let some
## through). A parry stops all of it.
var guard_stop := 1.0
## Bullets from the front within this long of raising the guard are deflected
## outright, each costing `deflect_stamina`.
var deflect_window := 0.3
var deflect_stamina := 4.0
## Rounds from guns with any of these tags are not small arms: no guard
## deflects or blocks them (Caleb's call: no deflecting sniper rounds or
## explosives; blasts are not "bullet" hits at all).
var undeflectable_tags: Array[String] = ["power", "marksman", "sniper"]
## A guard raised within this long of the last one dropping gets no parry,
## deflect or timed block, so mashing the guard is not timing. A guard that
## met a hit in time (`_guard_paid`) is rearmed at once.
var guard_rearm := 0.4
## A kill with a carried weapon (never fists, nor an army's own blades) gives
## this much stamina back, a dash-strike and two cuts, so a blade can go on
## through a crowd. The dial for how well a sword does against several.
var kill_stamina := 60.0
## Someone brought this weapon in (`Loadout._setup_weapon`): not bare hands,
## and not a blade a world builds for its own armies and beasts.
var carried := false
## A parried attacker reels this long, or as long as the parrier's own heavy
## needs to land (`parry_margin` past it, at most `parry_stagger_most`): time
## for one strong answer with any weapon, never a whole string
## (`parry_stagger_now`).
var parry_stagger := 0.7
var parry_margin := 0.08
var parry_stagger_most := 1.05
## A blow that lands on someone winding up or charging a swing cuts it off
## and holds them this long: the quicker blade wins a trade. A guard or a
## body at rest is never held, so a landed light never locks anyone up.
var interrupt_stagger := 0.3
## Two strikes meeting: a blow that arrives while the foe's own swing is
## within `clash_window` of landing is a clash; neither cuts, both are
## knocked back for `clash_stagger` and the blades meet.
var clash_window := 0.08
var clash_stagger := 0.35
## A heavy cancelled early in its windup (aim pressed before its last
## `SWING_LEAD`) is a feint: it costs `feint_stamina` and the guard comes up.
var feint_stamina := 12.0
## A heavy thrown straight after a light, inside the combo window, comes
## `combo_heavy_speed` of the time and from the side the next light would,
## so lights and a heavy flow as one string.
var combo_heavy_speed := 0.8
## Lights of a string that must connect before its finish (`next_ending`).
var finish_hits := 2
## Combos with choices (Caleb's pick from the melee duel review): how a
## string of lights ends decides what the ending does, with the one button.
## `ending` names the blow under way, set as its windup begins:
## "opener", a heavy after one light: quick and lighter
##   (`opener_mult`), it knocks a held guard open (`_open_guard`). A timed
##   block or a parry still answers it, so it tells as any heavy does.
## "finish", a heavy after two lights: the big one, and what it does is the
##   weapon's own (`finish`).
## "late", a light after a pause of `late_after` in the string: it catches a
##   guard raised for the blow that did not come. Any guard but a parry pays
##   full price for it and lets `late_bite` of it through. The pause gives
##   the foe time to swing first, which is its cost.
## Everything else is "" and works as it always did.
var ending := ""
var opener_speed := 0.7
var opener_mult := 0.75
## An opened guard reels its owner until this weapon's next light can land
## (`opener_margin` past it), within these seconds.
var opener_stagger := Vector2(0.6, 0.95)
var opener_margin := 0.08
var late_after := 0.25
var late_bite := 0.5
## A string waits at least this long for its next blow once the weapon is
## ready again, so a slow weapon's can be paused or ended with a heavy too.
var string_rest := 0.6
## What this weapon's finish does, on top of a heavy's blow (each weapon
## type has one of its own, `FINISH_NAMES`):
## "shove"   (swords) drives the foe `finish_shove` m/s away, for room.
## "slip"    (the knife) carries its user round the foe to the side
##           (`slip_deg`, the way the move keys lean), past a guard that does
##           not turn with them.
## "drag"    (the axe) hauls down any guard that did not parry it.
## "down"    (the hammer) knocks a foe struck clean off their feet for
##           `finish_down`: up again in time to meet the next blow.
## "sweep"   (the katana) cuts everyone within `sweep_deg`.
## "spring"  (spears) springs its user back out to the point's distance
##           (`spring_back` metres).
## "reel"    (the hook blade) hauls a foe struck clean in, `finish_reel` m/s.
## "wind"    (the bare hands) knocks the breath out: `finish_wind` stamina.
var finish := "shove"
const FINISH_NAMES := {"shove": "drives them back", "slip": "slips to their side", "drag": "drags a guard down",
		"down": "knocks them down", "sweep": "cuts all round", "spring": "springs back out",
		"reel": "hauls them in", "wind": "knocks the breath out"}
var finish_shove := 13.0
var finish_shove_time := 0.32
var slip_deg := 85.0
var slip_speed := 14.0
var finish_down := 0.9
var sweep_deg := 230.0
var spring_back := 2.0
var spring_time := 0.24
var finish_reel := 9.0
var finish_wind := 35.0
## Pressure adds up (Caleb's pick from the Sifu comparison). Stamina is the
## guard, so there is no second bar. A parry takes `parry_wear` from whoever
## was parried, bot or person. A person's clean blow also takes `pressure`
## stamina for each point of its damage, from enemy bots only
## (`can_be_finished`): between people whoever landed first would run away
## with the fight.
var parry_wear := 30.0
var pressure := 0.45
## A bot whose stamina that empties is guard broken (`Actor.break_guard`),
## open until this weapon can land its finishing blow with `finish_think`
## seconds to spare, within `open_time`.
var finish_think := 0.7
var open_time := Vector2(1.4, 2.4)
## The finishing blow (`_finish_open`): the next press with a broken guard
## within reach (or `finish_step` metres past it) throws the weapon's own
## finish at that foe, `finisher_speed` of a heavy's time and free. It kills
## an ordinary soldier. One with more than `TOUGH_FROM` health and armor (a
## heavy, an exo) loses `tough_share` of its full health and gets its guard
## back. Never on a person, a boss or a body far bigger than a person.
var finish_step := 1.5
var finisher_speed := 0.7
const TOUGH_FROM := 200.0
var tough_share := 0.5
## The kick (V): breaks a held guard (`kick_guard_stagger`, through any
## guard, unblockable), costs `kick_stamina`, shows a slow windup a swing
## beats (`kick_windup`, longer than a light's) and leaves its kicker open
## after (`kick_recover`). Reaches `kick_reach` within `kick_arc_deg`.
var kick_windup := 0.38
var kick_recover := 0.4
var kick_reach := 2.0
var kick_arc_deg := 80.0
var kick_damage := 6.0
var kick_stamina := 15.0
var kick_guard_stagger := 0.85
## A kick started in a slide (`Actor.is_sliding`) is a slide kick: the
## slide is its windup, so it lands in `slide_kick_windup` (still a tell a
## swing can beat), reaches `slide_kick_reach` further as the body comes
## on, and drives whoever it lands on along the slide (`slide_kick_shove`
## m/s at a full slide's pace, at least half that, over
## `slide_kick_shove_time`) and off balance for `slide_kick_stagger`,
## guarding or not. The slide carries on under it, and its lead leg is the
## kick (no kick clip plays over the slide pose).
var slide_kick_windup := 0.22
var slide_kick_reach := 0.6
var slide_kick_shove := 9.0
var slide_kick_shove_time := 0.35
var slide_kick_stagger := 0.45
## True while the kick under way was started in a slide.
var slide_kicking := false
var guard_break_stagger := 0.9
## A weapon ability (`ActorCommand.weapon_ability_pressed`, a key of its
## own), picked by the item's stats: "" for none. "ground_pound" (the
## hammer): on the ground, the weapon goes up over the head for
## `ability_windup`, longer than a heavy's so anyone near can read it and
## dodge, block or step out, then is driven into the ground. A shock ring
## reaches everyone on the ground within `ability_radius` for a little
## damage (`ability_damage`, through `Combat.deal`, so a guard blocks it and
## a parry staggers the pounder) and knocks them back off their feet: down
## for `ability_knockdown` (`Actor.knock_down`) and shoved out and up
## (`ability_knock`, `ability_lift`, less at the ring's edge). Then it is spent for
## `ability_cooldown` seconds, from the press.
## "shadow_step" (the knife): a short crouch (`ability_windup`), then a step
## through to just behind the foe in front within `ability_radius`, turned
## to face their back, where the knife's cut is a backstab. With no foe in
## front it does nothing and costs nothing.
## "counter_stance" (swords): the blade held up for `ability_windup`; a melee
## hit that lands on it from the front is turned aside (a parry, the
## attacker staggered) and answered at once with a quick riposte cut. It
## ends on the first hit, and leaves its user open while it lasts to a
## kick, which goes through any guard.
## "guard_hook" (axes): a windup (`ability_windup`), then the axe's beard
## hooks the foe in front within `ability_radius`: through any guard (a
## held guard is torn open, `guard_break_stagger`), a little damage, and a
## pull a step toward the axe (`ability_knock`). A dodge slips it.
## "vault" (spears): the spear is planted (`ability_windup`) and the body
## vaults up and ahead (`ability_lift`, `ability_knock`); from the top of
## the arc the heavy is the spear's dive slam or air-lunge.
## "trip" (the hook blade): a low hooked cut (`ability_windup`) at the foe in
## front within `ability_radius`, blockable like any cut, that knocks them
## down for `ability_knockdown`.
var ability := ""
var ability_windup := 0.65
var ability_recover := 0.7
var ability_cooldown := 12.0
var ability_radius := 5.0
var ability_damage := 12.0
var ability_knockdown := 1.4
var ability_knock := 10.0
var ability_lift := 5.0
var ability_stamina := 25.0
## Who is higher above (or below) the pounder than this rides over the ring.
const POUND_HEIGHT := 1.5
## What each ability is called on the weapon line and in the controls.
const ABILITY_NAMES := {"ground_pound": "pound", "shadow_step": "shadow step", "counter_stance": "counter",
		"guard_hook": "hook", "vault": "vault", "trip": "trip"}
## How wide in front the hook and the trip reach, in degrees.
const ABILITY_ARC_DEG := 80.0
## How far behind the foe's back a shadow step lands, and the windup of the
## riposte a counter stance answers with.
const STEP_BEHIND := 1.3
const COUNTER_ANSWER := 0.08
var riposte_window := 1.6
var riposte_mult := 1.5
## A riposte's bonus never takes one blow past this much damage, so no one
## answer kills a person in full health.
var riposte_most := 90.0

## What sets one melee type apart. The defaults change nothing, so a weapon
## only gets the traits its item stats ask for.
## Hits on someone facing away, from outside their front `backstab_arc_deg`,
## are multiplied by this. A guard never covers the back anyway.
var backstab_mult := 1.0
var backstab_arc_deg := 180.0
## A guard that stops this weapon's hit pays this many times the usual stamina,
## so heavy chopping breaks guards.
var guard_crush := 1.0
## How far above or below you a swing still connects. Long reach pokes fliers.
var vertical_reach := 2.5
## Targets closer than this are inside the point and take `close_mult` damage.
var close_range := 0.0
var close_mult := 1.0
## A heavy hit that lands unblocked staggers the target for this long.
var heavy_stagger := 0.0

## Share of a melee hit that goes past armor (`DamageInfo.armor_pierce`).
var armor_pierce := 1.0
## Armor a hit tears off, as a share of its damage (`DamageInfo.armor_break`).
var armor_break := 0.0
## The hold class, from the item's "one_handed" or "two_handed" tag: walk
## speed with it in hand, and what a two-hander adds to its heavies.
var one_hand_speed := 1.08
var two_hand_speed := 0.9
## Overrides the hold class's speed when above zero (the knife is lighter).
var move_mult := 0.0
var two_hand_stagger := 0.7
## A one-hander's unblocked heavy staggers this long (Caleb's call, the
## reactive melee pass): shorter than a two-hander's, but a heavy that lands
## always rocks the foe off what they were doing. Long enough that the
## attacker is ready again first (Caleb's pick, "hits keep your turn").
var one_hand_stagger := 0.6
## Whoever lands a clean blow keeps the turn: the one struck cannot start
## their own next swing until this long (s) after the attacker can
## (`_keep_turn`, `Actor.lose_turn`), so with the same weapon the attacker's
## next blow always lands first, by more than a clash (`clash_window`). At
## most `turn_most`. Their guard, roll and feet stay free.
var turn_lead := 0.15
var turn_most := 0.9
## The reactive melee pass (Caleb's call): every clean hit moves the foe.
## A clean light rocks a bot back for `hit_stun` (a quiet stagger, shorter
## than a light's own swing, so it cancels what the bot was doing without
## locking it up); people are never stunned by a light, so a landed light
## never locks a player (DESIGN.md "Melee duels"). Every clean hit shoves
## the foe along the cut (`Actor.shove`): `light_shove` m/s for a light,
## `heavy_shove` for a heavy (times `TWO_HAND_SHOVE` for a two-hander),
## easing off over `shove_time`.
var hit_stun := 0.2
var light_shove := 3.0
var heavy_shove := 6.0
var shove_time := 0.2
const TWO_HAND_SHOVE := 1.35
## A body taller than this share of a person's height is not stunned by a
## light (a walker, a giant).
const STUN_HEIGHT_SHARE := 1.3
var two_hand_armor_break := 0.5

## How the attacks look, from the item's stats (view only): "slash" sweeps an
## arc (swords), "thrust" stabs straight out along the aim (the spear),
## "chop" comes down from over the shoulder (the axe, the hammer), "cut"
## is a two-handed sword's kenjutsu cuts (the katana, `ActionPose.cuts`).
## `heavy_style` gives the heavy its own, "" for the same. `swing_scale`
## sizes the motion (a knife's are small and tight).
var swing_style := "slash"
var heavy_style := ""
var swing_scale := 1.0
## What a swing of it sounds like (an `Sfx` voice, from the item's stats):
## a knife's flick, a blade, an axe, a spear's thrust, a hammer's heave.
var swing_voice := "swing_blade"
## A heavy is the same voice, this much lower.
var heavy_swing_pitch := 0.86
## How far out from a body's middle its front is, for the sparks of a cut (m).
const CUT_OUT := 0.2
## Attacks that swing nothing, so nothing is heard cutting the air.
const NO_SWING := ["kick", "pound", "counter", "vault", "hook"]

## The dash-strike: a heavy started while sprinting reaches a foe up to this
## far away (flat metres past striking distance), over the heavy's windup.
var dash_range := 9.0
## Extra stamina a heavy pays when it dashes further than a plain lunge.
var dash_stamina := 12.0
## A charge: a heavy started at a sprint at a foe out of reach runs its
## whole `dash_range` toward them instead of stopping at striking distance,
## so a foe who steps aside lets it run on past (into whatever stands
## behind).
var dash_through := false
## A light attack while moving back, with a foe behind in reach, strikes
## behind you for this much more. Zero turns the move off.
var back_strike_mult := 1.4

## Footwork in a duel of blades (`squared_up`): backing away walks at
## `back_speed` of the walk and a sidestep at `side_speed`, so distance is
## won by timing and not by walking backward. Against anyone without a blade
## drawn, and with your back turned, the feet are as free as ever.
var back_speed := 0.67
var side_speed := 0.9
## How near a foe with a blade must be, in front, to be squared up to.
var duel_range := 6.0
## A plain heavy or dash-strike at a foe with a blade keeps following them
## through this share of its windup, then holds its line: a step back has to
## come after that, or start from further off than the lunge can reach.
var heavy_track := 0.5
## A swing or a kick that met nobody in a duel leaves the guard down this
## long. A guard asked for meanwhile comes up after it untimed: no parry or
## timed block until it is let go and raised again.
var miss_open := 0.2

## The stance the actor is asking for right now.
var stance := Dir.OVERHEAD
## The side the current or last attack comes from, as the attacker sees it:
## `swing_from(stance)` when it started, so a left swing comes from the right.
var attack_dir := Dir.OVERHEAD
## The side the guard covers, as the defender sees it. Set when it is raised.
var guard_dir := Dir.OVERHEAD

var combo_step := 0:
	set(step):
		combo_step = step
		if step == 0:
			string_hits = 0
## Lights of the running string that connected: struck or were blocked, never
## a miss, a dodge, a clash or a parry (`next_ending`).
var string_hits := 0
## Seconds the weapon has stood ready with the string still running, for a
## late cut (`late_after`).
var _pause := 0.0
## The stance of this string's first light, and whether it was thrown
## strafing: the others alternate from it (`next_stance`).
var _string_from := Dir.LEFT
var _string_strafed := false
## This string began as a riposte: what follows it keeps its whole tell, or a
## parry's answer lands a third cut before the foe is up and pays too much.
var _string_answers := false
var _from_was := Dir.LEFT
var _strafed_was := false
## How much of its `light_tell` the light now winding up shows, and how much
## less that is than a string's first shows (`tell_cut`).
var _tell := 0.0
var _tell_cut := 0.0
## The string as it was before the blow under way (`hold_swing`).
var _string_was := 0
var _hits_was := 0
var _pause_was := 0.0
## The foe a slipping finish goes round, the way round (+1 or -1), how far
## round there is left (radians) and the seconds the whole slip takes.
var _slip_foe: Actor = null
## The foe the finishing blow under way is for.
var _finish_foe: Actor = null
var _slip_way := 1.0
var _slip_left := 0.0
var _slip_time := 0.0
var _cooldown := 0.0
var _combo_timer := 0.0
var _windup_left := 0.0
var _windup_kind := ""
var _windup_damage := 0.0
var _slamming := false
var _blocking := false
var _block_time := 0.0
## How far behind the server its owner's view was when the guard went up.
var _guard_behind := 0.0
## Cuts held for a laggy defender's guard (`parry_slack`): [target, info,
## kind, cut direction, stagger, was swinging, seconds since the hit, wait].
var _late_hits: Array = []
## Seconds since the guard last dropped, for `guard_rearm`.
var _since_guard := 99.0
## Seconds left of a miss's open guard (`miss_open`), and whether the guard
## was asked for in it and has not been let go since.
var _miss_left := 0.0
var _held_through_miss := false
## The foe a heavy is still following, for how much longer, and the metres
## and speed it has for it (`heavy_track`).
var _track_foe: Actor = null
var _track_left := 0.0
var _track_budget := 0.0
var _track_speed := 0.0
## The guard now up was raised in time to parry or deflect.
var _parry_ready := true
## The guard up now met a hit with a parry or timed block.
var _guard_paid := false
## The aim (guard) button was down last tick: a press is its edge.
var _aim_was := false
## Whether a blade faces this guard (`facing_blade`), looked at every
## quarter second while it is held.
var _blade_near := false
var _blade_check := 0.0
## The command asked to sprint this tick: a heavy now is a dash-strike.
var _sprinting := false
## The heavy winding up was started at a sprint (`is_rushing`).
var _rushing := false
## The lunge in progress is a dash-strike (status and tests).
var _dashing := false
## The command is moving back this tick: a light now may be a back strike.
var _backing := false
## The light winding up strikes behind (`back_strike_mult`).
var _back_strike := false
var _swing_left := 0.0
## Seconds the attack button has been held, or below zero when not charging.
var _charge := -1.0
## A press made while busy, waiting to play (`press_buffer`).
var _queued := false
var _queued_age := 0.0
## How long the queued press has been held, or below zero once let go.
var _queued_held := 0.0
## The lunge in progress: velocity held each tick for `_lunge_left` seconds.
var _lunge_vel := Vector3.ZERO
var _lunge_left := 0.0
var _air_lunge := false
## The airborne foe an air-lunge homes on.
var _lunge_foe: Actor = null
## The recovery after the last strike, for the pose (view only).
var _recover_total := 0.0
## The windup's full length, the shown swing's lead into the strike and its
## follow-through time (view only, see `swing_arc`).
var _windup_total := 0.0
var _swing_lead := 0.0
var _swing_time := SWING_TIME
## How long the last strike's momentum runs on (`carry_through`, more after a
## miss).
var _carry := 0.0
## The swing being shown is a back strike (the reverse stab).
var _back_shown := false
## The kind of the attack being shown ("light" or "heavy"), for its style.
var _shown_kind := "light"
## The shown swing has begun (`_begin_swing`).
var _swing_begun := false
var _hitstop_left := 0.0
var _hitstop_total := 0.0
var _hitstop_slow := HIT_SLOW
## How hard the last strike that reached someone was, for the views that
## answer `contact`: 0 a light, 1 a heavy, more for a two-hander's heavy
## (`TWO_HAND_HITSTOP`). View only.
var contact_weight := 0.0
## Seconds until the weapon ability can be used again.
var ability_left := 0.0
## Seconds left in a counter stance.
var _countering_left := 0.0
## The foe a shadow step is going behind.
var _step_foe: Actor = null


func build_visual() -> Node3D:
	var root := Node3D.new()
	if item_id != "" and ItemDB.has_tag(item_id, "unarmed"):
		# The bare hands hold nothing: an empty node where a blade would be,
		# so the arm still has a grip to place.
		root.rotation.x = REST_POSE
		return root
	root.add_child(Weapon.make_part(Vector3(0.05, 0.22, 0.05), Vector3(0, 0.0, 0), Color(0.15, 0.15, 0.15)))
	root.add_child(Weapon.make_part(Vector3(0.2, 0.04, 0.06), Vector3(0, 0.12, 0), Color(0.3, 0.3, 0.3)))
	root.add_child(Weapon.make_part(Vector3(0.06, 0.95, 0.015), Vector3(0, 0.62, 0), Color(0.45, 0.9, 1.0), true))
	root.rotation.x = REST_POSE
	return root


## True for an item held with both hands (its "two_handed" tag). The one
## flag gameplay and the view (`Look.is_two_handed`) both read.
static func is_two_handed_id(id: String) -> bool:
	return id != "" and ItemDB.has_tag(id, "two_handed")


## Works out what its weight does to its pace (`SwingWeight`), once its item's
## stats are on it.
func weigh() -> void:
	kg = CarryLoad.weight_of(item_id) if carried else 0.0
	carry_through = SwingWeight.of(kg, balance, face, is_two_handed())["carry"]


func is_two_handed() -> bool:
	return is_two_handed_id(item_id)


## True for a weapon with no edge (the bare hands, "box"): it thuds and
## leaves no cut streak.
func is_blunt() -> bool:
	return swing_style == "box"


func move_speed_mult() -> float:
	return hold_speed_mult() * footwork_mult()


## The weapon's own share of the walk, whichever way the feet go.
func hold_speed_mult() -> float:
	if move_mult > 0.0:
		return move_mult
	return two_hand_speed if is_two_handed() else one_hand_speed


## What a duel leaves of the walk the way the feet are asked to go now: all
## of it forward, `side_speed` sideways, `back_speed` straight back. Read
## from the command, so a client predicts it as the server moves it.
func footwork_mult() -> float:
	if actor == null or actor.cmd == null or actor.cmd.move.length() < 0.1:
		return 1.0
	var way := actor.cmd.move.normalized()
	if way.y > 0.99 or not squared_up():
		return 1.0
	return lerpf(side_speed, back_speed if way.y < 0.0 else 1.0, absf(way.y))


## True when a foe with a blade drawn stands in front within `duel_range`:
## two blades facing each other.
func squared_up() -> bool:
	if not actor.is_inside_tree():
		return false
	var forward := Basis(Vector3.UP, actor.cmd.yaw) * Vector3.FORWARD
	for node: Variant in ActorIndex.near(actor.get_tree(), actor.global_position, duel_range):
		var other := node as Actor
		if other == null or other == actor or other.is_dead or not (other.get_active_weapon() is MeleeWeapon):
			continue
		var to := other.global_position - actor.global_position
		if absf(to.y) > vertical_reach:
			continue
		to.y = 0.0
		if to.length() <= duel_range and to.dot(forward) > 0.0 and Raid.together(actor, other) \
				and not _ally(other):
			return true
	return false


## True when a living foe stands in front within `range` m, whatever it
## holds: enough for the body to take up its stance (view only).
func foe_ahead(range: float) -> bool:
	if actor == null or not actor.is_inside_tree():
		return false
	var forward := -actor.global_basis.z
	for node: Variant in ActorIndex.near(actor.get_tree(), actor.global_position, range):
		var other := node as Actor
		if other == null or other == actor or other.is_dead or _ally(other) or not Raid.together(actor, other):
			continue
		var to := other.global_position - actor.global_position
		if absf(to.y) <= vertical_reach and Vector2(to.x, to.z).length() <= range and to.dot(forward) > 0.0:
			return true
	return false


## How long until the blow being wound up lands, seconds.
func windup_left() -> float:
	return maxf(_windup_left, 0.0)


## How long an unblocked heavy staggers: the item's own, or its hold's.
func heavy_stagger_now() -> float:
	return maxf(heavy_stagger, two_hand_stagger if is_two_handed() else one_hand_stagger)


## How long an unblocked heavy staggers `other`: a body far bigger than a
## person (`STUN_HEIGHT_SHARE`) shrugs off a one-hander's heavy, as before
## the reactive pass (only the item's own `heavy_stagger` holds it).
func heavy_stagger_on(other: Actor) -> float:
	if not is_two_handed() and other.stand_height > Actor.BODY_HEIGHT * STUN_HEIGHT_SHARE:
		return heavy_stagger
	return heavy_stagger_now()


func armor_break_now() -> float:
	return maxf(armor_break, two_hand_armor_break) if is_two_handed() else armor_break


## True when a guard can stop rounds from the gun `id`: small arms only.
func stops_round(id: String) -> bool:
	if not stops_bullets:
		return false
	for tag in undeflectable_tags:
		if id != "" and ItemDB.has_tag(id, tag):
			return false
	return true


## True while a heavy started at a sprint winds up: until it strikes, the
## weapon ahead of the body turns small-arms rounds from the front aside,
## each for `deflect_stamina` (`modify_incoming`).
func is_rushing() -> bool:
	return _rushing and _windup_left > 0.0 and _windup_kind == "heavy" and carried


## Deals this weapon's hit through `Combat.deal`, and pays `kill_stamina`
## for a kill.
func _deal(other: Actor, info: DamageInfo) -> bool:
	var dealt := Combat.deal(other, info)
	if dealt and other.is_dead and carried:
		actor.gain_stamina(kill_stamina)
	return dealt


## True while the guard is fresh enough that a hit of `kind` is parried (a
## blade) or deflected (a bullet) rather than only blocked.
func in_parry_window(kind: String) -> bool:
	if not _blocking or not _parry_ready:
		return false
	if kind == "bullet":
		return _block_time <= deflect_window
	return _guard_age() <= parry_window


## How long ago the guard rose, as its owner saw the fight: online their
## view trails the server by `_guard_behind`, so a guard raised too early on
## their screen is too early here as well (`parry_slack`).
func _guard_age() -> float:
	return _block_time + minf(_guard_behind, parry_slack)


## The side a swing toward `p_stance` starts from: a swing to the left is
## cocked on the right and sweeps across to the left, and back the other way.
static func swing_from(p_stance: int) -> int:
	return mirror(p_stance)


## A swing from the attacker's left arrives on the defender's right.
static func mirror(dir: int) -> int:
	if dir == Dir.LEFT:
		return Dir.RIGHT
	if dir == Dir.RIGHT:
		return Dir.LEFT
	return dir


func controls_hint() -> String:
	var pound := "   Q or the mouse's thumb button: %s" % ABILITY_NAMES[ability] if ABILITY_NAMES.has(ability) else ""
	return "Tap left mouse to swing, hold it for a heavy (a dive slam in the air)" + pound \
			+ "   Tap then hold opens a held guard, tap twice then hold %s, tap, wait, tap slips past an early guard" % FINISH_NAMES.get(finish, "finishes") + "   A foe sunk to a knee has a broken guard: swing to finish it" + "   Right mouse just before a hit parries, a little earlier blocks cheaply; held, the guard drains stamina"


func is_blocking() -> bool:
	return _blocking


func is_winding_up() -> bool:
	return _windup_left > 0.0


func tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	ability_left = maxf(0.0, ability_left - delta)
	_countering_left = maxf(0.0, _countering_left - delta)
	_miss_left = maxf(0.0, _miss_left - delta)
	# A pause is standing open: a guard, a stagger or a lost turn starts it over.
	if is_busy() or _blocking or actor.stagger_left > 0.0 or actor.struck_left > 0.0 or combo_step == 0:
		_pause = 0.0
	else:
		_pause += delta
	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			combo_step = 0
	if actor.stagger_left > 0.0:
		# Being staggered cancels an attack in progress and drops the guard.
		# And it breaks the string: a parry stops a combo.
		combo_step = 0
		_windup_left = 0.0
		_windup_kind = ""
		_blocking = false
		_lunge_left = 0.0
		_queued = false
		_countering_left = 0.0
		_step_foe = null
	elif _windup_left > 0.0:
		_windup_left -= delta
		if _windup_left <= 0.0:
			if _windup_kind == "kick":
				_kick_lands()
			elif _windup_kind == "pound":
				_pound_lands()
			elif _windup_kind == "step":
				_shadow_step_lands()
			elif _windup_kind == "hook":
				_hook_lands()
			elif _windup_kind == "vault":
				_vault_lands()
			elif _windup_kind == "trip":
				_trip_lands()
			else:
				_strike(_windup_damage, _windup_kind)
			_windup_kind = ""
	_carry_lunge(delta)
	_tick_late_hits(delta)
	_animate(delta)


func handle_input(cmd: ActorCommand, delta: float) -> void:
	# Sides are the blade's own (Caleb's call: melee is timing, not
	# matching a side): lights run through the combo's sides, or go the way
	# you strafe, and the guard turns to meet whatever comes.
	if not is_busy():
		stance = next_stance(cmd.move.x) as Dir
	_sprinting = cmd.sprint
	_backing = cmd.move.y < -0.5
	if cmd.secondary and not _aim_was:
		_try_feint()
	_aim_was = cmd.secondary
	if not cmd.secondary:
		_held_through_miss = false
	elif _miss_left > 0.0:
		_held_through_miss = true
	var wants_block := cmd.secondary and not _slamming and _windup_left <= 0.0 and actor.stamina > 0.0 \
			and _miss_left <= 0.0
	if wants_block and not _blocking:
		_block_time = 0.0
		_guard_behind = actor.view_behind
		_blade_check = 0.0
		_guard_paid = false
		guard_dir = _guard_toward() as Dir
		_parry_ready = _since_guard >= guard_rearm and not _held_through_miss
	if _blocking and not wants_block:
		_since_guard = guard_rearm if _guard_paid else 0.0
	_blocking = wants_block
	if not _blocking:
		_since_guard += delta
	if _blocking:
		_charge = -1.0
		_queued = false
		_block_time += delta
		_drain_held_guard(delta)
		actor.pause_stamina_regen()
		return
	if is_busy() or actor.struck_left > 0.0:
		# Just struck: the turn is the attacker's, and a press waits for it
		# to pass as it waits for a recovery.
		_charge = -1.0
		_queue_press(cmd, delta)
		if actor.struck_left > 0.0 or not _cancel_recovery():
			return
		# Freed early: the next blow comes from the combo's next side.
		stance = next_stance(cmd.move.x) as Dir
	if cmd.kick_pressed:
		_charge = -1.0
		_queued = false
		kick()
		return
	if cmd.weapon_ability_pressed:
		_charge = -1.0
		_queued = false
		weapon_ability()
		return
	if cmd.tertiary_pressed:
		# A heavy asked for outright (bots, or a bound key).
		_charge = -1.0
		_queued = false
		if _finish_open():
			return
		_heavy_or_slam()
		return
	if (_queued or cmd.primary_pressed or _charge >= 0.0) and _finish_open():
		return
	if _queued:
		# A press made while busy plays now: a tap that was let go is a light,
		# one still held carries on charging from where it got to.
		_queued = false
		if _queued_held < 0.0:
			_light_attack(0.0)
			return
		_charge = _queued_held
	elif cmd.primary_pressed:
		_charge = 0.0
	if _charge < 0.0:
		return
	if not cmd.primary:
		# Let go before the charge turned: a tap, so a light attack.
		var held := _charge
		_charge = -1.0
		_light_attack(held)
		return
	_charge += delta
	if _charge >= hold_time:
		_charge = -1.0
		_heavy_or_slam()


## A kick (`ActorCommand.kick_pressed`): on the ground only, with a windup
## a swing can beat; a slide kick in a slide. With a gun in hand the body's
## own `fists` kick (`Gun._kick`). True when it started.
func kick() -> bool:
	if not actor.is_on_floor() or not actor.spend_stamina(kick_stamina):
		return false
	slide_kicking = actor.is_sliding()
	var windup := slide_kick_windup if slide_kicking else kick_windup
	_windup_kind = "kick"
	_windup_damage = kick_damage
	_windup_left = windup
	_windup_total = windup
	_shown_kind = "kick"
	_swing_lead = 0.0
	_cooldown = windup + kick_recover
	_recover_total = 0.0
	# No guard stops it, and the foe is told so.
	if not actor.is_player:
		actor.telegraph(windup, Actor.TELL_UNBLOCKABLE)
	swung.emit("kick_windup")
	return true


## The whole kick under way, windup and recovery (a slide kick's is shorter).
func kick_time() -> float:
	return (slide_kick_windup if slide_kicking else kick_windup) + kick_recover


## True when the weapon has an ability and it is ready to use.
func ability_ready() -> bool:
	return ability != "" and ability_left <= 0.0


## The weapon's ability (`ability`): the ground pound, on the ground only.
func weapon_ability() -> void:
	if ability == "" or ability_left > 0.0 or not actor.is_on_floor():
		return
	var foe: Actor = null
	if ability == "shadow_step":
		var found := _lunge_target(ability_radius)
		if found.is_empty():
			return
		foe = found[0]
	elif not ABILITY_NAMES.has(ability):
		return
	if not actor.spend_stamina(ability_stamina):
		return
	ability_left = ability_cooldown
	combo_step = 0
	_cooldown = ability_windup + ability_recover
	match ability:
		"ground_pound":
			_begin_windup("pound", ability_damage, ability_windup)
			attack_dir = Dir.OVERHEAD
			swung.emit("pound_windup")
		"shadow_step":
			_step_foe = foe
			_begin_windup("step", 0.0, ability_windup)
			swung.emit("step_windup")
		"guard_hook", "vault", "trip":
			var kind: String = {"guard_hook": "hook", "vault": "vault", "trip": "trip"}[ability]
			_begin_windup(kind, ability_damage, ability_windup)
			if kind == "trip":
				attack_dir = swing_from(stance) as Dir
			swung.emit(kind + "_windup")
		"counter_stance":
			_countering_left = ability_windup
			_shown_kind = "counter"
			guard_dir = Dir.OVERHEAD
			_recover_total = 0.0
			swung.emit("counter")


## The foes in front within `ability_radius` and `ABILITY_ARC_DEG`, with
## where this machine sees them.
func _ability_reach() -> Array:
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	var seen := Combat.positions_seen_by(actor)
	var out: Array = []
	for other in _other_actors():
		var at: Vector3 = seen.get(other, other.global_position)
		var to := at - actor.global_position
		if absf(to.y) > 1.2:
			continue
		to.y = 0.0
		if to.length() - HIT_ALLOWANCE > ability_radius:
			continue
		if to.length() > 0.6 and forward.angle_to(to.normalized()) > deg_to_rad(ABILITY_ARC_DEG) * 0.5:
			continue
		out.append([other, at, to])
	return out


## The axe's hook lands: through any guard, and a pull toward the axe.
func _hook_lands() -> void:
	swung.emit("hook")
	_swing_left = SWING_TIME
	_swing_time = SWING_TIME
	_recover_total = _cooldown
	Sfx.play("block", null if actor.is_player else actor.global_position, -4.0)
	for reached: Array in _ability_reach():
		var other: Actor = reached[0]
		var to: Vector3 = reached[2]
		var blade := other.get_active_weapon() as MeleeWeapon
		var guarding := blade != null and blade.is_blocking()
		_contact(other, reached[1])
		if not Combat.deal(other, DamageInfo.make(_windup_damage, actor, "hook", reached[1])) or other.is_dead:
			continue
		if guarding:
			blade.drop_aim()
			other.stagger(guard_break_stagger)
			other.notice.emit("Guard hooked open")
		var back := -to.normalized() if to.length() > 0.1 else Vector3.ZERO
		# A little lift, so the pull carries over the ground.
		other.add_impulse(back * ability_knock + Vector3.UP * 2.5)


## The spear's vault: up and ahead off the planted spear.
func _vault_lands() -> void:
	swung.emit("vault")
	_shown_kind = "vault"
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	actor.velocity = forward * ability_knock + Vector3.UP * ability_lift
	if actor.is_inside_tree():
		Fx.puff(actor.get_parent(), actor.global_position + forward * 0.6, 0.7, Color(0.55, 0.5, 0.45, 0.6))
	Sfx.play("dash", null if actor.is_player else actor.global_position, -4.0)
	# Free in the air at once, for the heavy from the top.
	_cooldown = minf(_cooldown, ability_recover)


## The hook blade's trip: a low cut that takes the feet out.
func _trip_lands() -> void:
	swung.emit("trip")
	_swing_time = SWING_TIME
	_swing_left = _swing_time
	_recover_total = _cooldown
	if not _swing_begun:
		_begin_swing()
	for reached: Array in _ability_reach():
		var other: Actor = reached[0]
		_contact(other, reached[1])
		var info := DamageInfo.make(_windup_damage, actor, "melee", reached[1])
		info.direction = attack_dir
		info.armor_pierce = armor_pierce
		if not _deal(other, info) or info.blocked or info.parried or other.is_dead:
			continue
		other.knock_down(ability_knockdown)


## True while a counter stance is held.
func is_countering() -> bool:
	return _countering_left > 0.0


## The guard is shown: held, or a counter stance. For poses.
func is_guard_shown() -> bool:
	return _blocking or _countering_left > 0.0


## The shadow step lands: through to just behind the foe, facing their back.
func _shadow_step_lands() -> void:
	var foe := _step_foe
	_step_foe = null
	_shown_kind = "step"
	if foe == null or not is_instance_valid(foe) or foe.is_dead:
		return
	var seen := Combat.positions_seen_by(actor)
	var at: Vector3 = seen.get(foe, foe.global_position)
	var facing := foe.get_aim_dir()
	facing.y = 0.0
	if facing.length() < 0.01:
		facing = (at - actor.global_position) * Vector3(1, 0, 1)
	facing = facing.normalized()
	var to := at - facing * STEP_BEHIND
	if actor.is_inside_tree():
		# Never through a wall: short of it, or the side the step came from.
		var chest := Vector3.UP * Actor.BODY_HEIGHT * 0.6
		var query := PhysicsRayQueryParameters3D.create(at + chest, to + chest, Actor.LAYER_WORLD)
		var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			var room := at.distance_to(hit.position) - 0.5
			if room < 0.8:
				return
			to = at - facing * room
	if actor.is_inside_tree():
		Fx.puff(actor.get_parent(), actor.global_position + Vector3.UP * 0.9, 0.8, Color(0.15, 0.15, 0.18, 0.6))
		Fx.puff(actor.get_parent(), to + Vector3.UP * 0.9, 0.6, Color(0.15, 0.15, 0.18, 0.5))
	actor.global_position = to
	actor.velocity = Vector3.ZERO
	# Turned to the foe's back: the view follows (`Actor.turn_request`).
	var look := at - to
	actor.turn_request = atan2(-look.x, -look.z)
	Sfx.play("dash", null if actor.is_player else actor.global_position, -6.0)
	swung.emit("step")
	# The blade is ready at once behind them.
	_cooldown = minf(_cooldown, ability_recover)


## True while the ground pound is winding up or being shown.
func is_pounding() -> bool:
	return _shown_kind == "pound" and (_windup_left > 0.0 or _cooldown > 0.0)


## The ground pound lands: a ring through everyone on the ground near.
func _pound_lands() -> void:
	swung.emit("pound")
	_swing_time = SWING_TIME * TWO_HAND_SWING
	_swing_left = _swing_time
	_back_shown = false
	_recover_total = _cooldown
	Sfx.play("slam", null if actor.is_player else actor.global_position)
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	if actor.is_inside_tree():
		var ground := actor.global_position + Vector3.UP * 0.08
		Fx.ring(actor.get_parent(), ground, ability_radius, Color(1.0, 0.62, 0.3), 0.7, false)
		Fx.puff(actor.get_parent(), ground + forward * 1.4, 1.3, Color(0.55, 0.5, 0.45, 0.7))
	var seen := Combat.positions_seen_by(actor)
	for other in _other_actors():
		var at: Vector3 = seen.get(other, other.global_position)
		var to := at - actor.global_position
		if absf(to.y) > POUND_HEIGHT:
			continue
		to.y = 0.0
		var dist := to.length()
		if dist - HIT_ALLOWANCE > ability_radius:
			continue
		var info := DamageInfo.make(_windup_damage, actor, "melee", at)
		info.direction = Dir.OVERHEAD
		info.armor_pierce = armor_pierce
		if not _deal(other, info) or info.blocked or info.parried or other.is_dead:
			continue
		other.knock_down(ability_knockdown)
		var away := to / dist if dist > 0.1 else forward
		var share := 1.0 - 0.5 * clampf(dist / maxf(ability_radius, 0.1), 0.0, 1.0)
		other.add_impulse(away * ability_knock * share + Vector3.UP * ability_lift * share)


## True while a kick is winding up or just landed.
func is_kicking() -> bool:
	return _shown_kind == "kick" and (_windup_left > 0.0 or _cooldown > 0.0)


## The kick lands: on a raised guard it breaks it open, and it only scuffs
## anyone else. It goes through any guard; a dodge slips it.
func _kick_lands() -> void:
	swung.emit("kick")
	Sfx.play("block", null if actor.is_player else actor.global_position, -6.0)
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	forward = forward.normalized()
	var seen := Combat.positions_seen_by(actor)
	var reach := kick_reach + (slide_kick_reach if slide_kicking else 0.0)
	# A slide kick drives the foe on the way the slide goes.
	var along := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
	var pace := clampf(along.length() / maxf(actor.slide_speed, 0.1), 0.5, 1.0)
	var drive := (along.normalized() if along.length() > 0.5 else forward) * slide_kick_shove * pace
	var met := false
	for other in _other_actors():
		var at: Vector3 = seen.get(other, other.global_position)
		var to := at - actor.global_position
		if absf(to.y) > 1.2:
			continue
		to.y = 0.0
		if to.length() - HIT_ALLOWANCE > reach:
			continue
		if to.length() > 0.6 and forward.angle_to(to.normalized()) > deg_to_rad(kick_arc_deg) * 0.5:
			continue
		var blade := other.get_active_weapon() as MeleeWeapon
		var guarding := blade != null and blade.is_blocking()
		met = met or other.evade_left <= 0.0
		var info := DamageInfo.make(kick_damage, actor, "kick", at)
		if not _deal(other, info) or info.amount <= 0.0 or other.is_dead:
			continue
		if guarding:
			other.stagger(kick_guard_stagger)
			other.notice.emit("Guard kicked open")
		if slide_kicking:
			other.stagger(slide_kick_stagger)
			other.shove(drive, slide_kick_shove_time)
	if not met:
		_missed()


## Aim pressed early in a heavy's windup feints it: the heavy is let go
## (it never lands) and the guard comes up from the same press.
func _try_feint() -> void:
	if _windup_kind != "heavy" or _windup_left <= _swing_lead or _windup_left <= 0.0:
		return
	if not actor.spend_stamina(feint_stamina):
		return
	_windup_left = 0.0
	_windup_kind = ""
	_lunge_left = 0.0
	_dashing = false
	_cooldown = 0.0
	_shown_kind = "light"
	actor.notice.emit("Feint")
	swung.emit("feint")


## True when `other` stands on this body's side (`Combat.same_side`).
func _ally(other: Actor) -> bool:
	return Combat.same_side(actor, other)


## True when the nearest foe in reach has a blade drawn: a duel of blades,
## where cuts are measured (`light_tell`).
func facing_blade() -> bool:
	var nearest := INF
	var blade := false
	var seen := Combat.positions_seen_by(actor)
	for other in _other_actors():
		var at: Vector3 = seen.get(other, other.global_position)
		var dist := at.distance_to(actor.global_position)
		if dist < nearest and dist <= reach * 2.0:
			nearest = dist
			blade = other.get_active_weapon() is MeleeWeapon
	return blade


## The side the next swing goes toward (each starts on the other side,
## `swing_from`). Standing or moving straight, a string runs left, right, then
## over the top. Begun strafing past `strafe_side` (the command's sideways
## move, -1 left to 1 right) its first light goes the way you move and the
## rest go from side to side for as long as it runs straight on, whichever way
## you move by then (Caleb's calls): moving left it is cocked on the right and
## cuts to the left, and bare hands throw the hand on that side.
func next_stance(strafe := 0.0) -> int:
	match combo_step % 3:
		1:
			return mirror(_string_from)
		2:
			return _string_from if _string_strafed else Dir.OVERHEAD
	if absf(strafe) < strafe_side:
		return Dir.LEFT
	if combo_step == 3 and _string_strafed and _pause < late_after:
		return mirror(_string_from)
	return Dir.LEFT if strafe < 0.0 else Dir.RIGHT


## The side a guard raised now turns to: to meet the nearest foe's swing
## that is coming, else across the middle.
func _guard_toward() -> int:
	var best := -1
	var nearest := INF
	for other in _other_actors():
		var blade := other.get_active_weapon() as MeleeWeapon
		if blade == null or blade.threat_dir() < 0:
			continue
		var dist := other.global_position.distance_to(actor.global_position)
		if dist < nearest and dist <= blade.reach * 1.5:
			nearest = dist
			best = mirror(blade.threat_dir())
	return best if best >= 0 else Dir.OVERHEAD


## A guard held past `timed_window` costs stamina for every moment it stays
## up, more the longer it is held; once the stamina is gone the guard drops.
func _drain_held_guard(delta: float) -> void:
	if _block_time <= timed_window or hold_drain <= 0.0:
		return
	# Only blade against blade: a guard held up against gunfire is still the
	# shield it was (each round it turns aside costs on its own).
	_blade_check -= delta
	if _blade_check <= 0.0:
		_blade_check = 0.25
		_blade_near = facing_blade()
	if not _blade_near:
		return
	var held := _block_time - timed_window
	actor.stamina = maxf(0.0, actor.stamina - hold_drain * (1.0 + hold_drain_ramp * held) * delta)


## True while the guard up now still counts as timed: raised just now, and
## not mashed.
func in_timed_window() -> bool:
	return _blocking and _parry_ready and _guard_age() <= timed_window


## How long an attacker this guard parries reels (`parry_stagger`).
func parry_stagger_now() -> float:
	return clampf(hold_time + heavy_windup + parry_margin, parry_stagger, maxf(parry_stagger, parry_stagger_most))


## A tapped light waiting through a light's recovery: once the strike's
## impact hold (`light_cancel`) has passed, the rest of the recovery is
## cut short so the queued blow starts now. True when it was.
func _cancel_recovery() -> bool:
	if not _queued or _queued_held >= 0.0 or _windup_left > 0.0 or _slamming or _countering_left > 0.0:
		return false
	if _shown_kind != "light" or not _past_impact_hold():
		return false
	# The weight has to be stopped before it can come back the other way, and
	# a string ends: the third blow's recovery is paid in full.
	if combo_step >= 3 or _recover_total - _cooldown < _carry:
		return false
	_cooldown = 0.0
	return true


## True in a recovery this weapon may cut short (`_cancel_recovery`,
## `on_dodge`): the strike's impact hold (`light_cancel`) has passed, and
## the weapon is fists or one-handed. A two-hander's recovery is its
## commitment, and runs out in full (Caleb's call).
func _past_impact_hold() -> bool:
	if is_two_handed() or _windup_left > 0.0 or _slamming or _countering_left > 0.0:
		return false
	if _recover_total <= 0.0 or _cooldown <= 0.0:
		return false
	return _recover_total - _cooldown >= light_cancel


## The body has just started a dodge (`Actor` on the dash): past the
## strike's impact hold, it cuts the rest of the recovery short the way a
## tapped light does (`_cancel_recovery`), light or heavy, so a blow can be
## rolled out of. The weapon still waits out the dodge
## (`Actor.dodge_recover`). A windup is not cancelled: a swing begun is
## thrown. Runs from the command on every machine.
func on_dodge() -> void:
	if not _past_impact_hold():
		return
	_cooldown = 0.0
	_queued = false
	_lunge_left = 0.0
	_step_steers = false


## True while a swing, its recovery or a slam keeps the blade from attacking.
func is_busy() -> bool:
	return _cooldown > 0.0 or _slamming or _windup_left > 0.0 or _countering_left > 0.0


## Remembers a press made while busy, and how long it is held.
func _queue_press(cmd: ActorCommand, delta: float) -> void:
	if cmd.primary_pressed:
		_queued = true
		_queued_age = 0.0
		_queued_held = 0.0 if cmd.primary else -1.0
		return
	if not _queued:
		return
	# A press made during a windup is kept until its strike: only the
	# recovery after it counts toward forgetting a tap.
	if _windup_left <= 0.0:
		_queued_age += delta
	if _queued_held >= 0.0:
		_queued_held = _queued_held + delta if cmd.primary else -1.0
	# A tap is forgotten once it is old; a press still held is a charge.
	if _queued_held < 0.0 and _queued_age > press_buffer:
		_queued = false


## True while the attack button is held but has not yet become a heavy.
func is_charging() -> bool:
	return _charge >= 0.0


func _heavy_or_slam() -> void:
	if actor.is_on_floor():
		_heavy_attack()
		return
	var foe := _air_lunge_target()
	if foe:
		_air_lunge_at(foe)
	else:
		_start_slam()


## The hand is taken from the weapon this tick (a dodge, a stagger): the
## guard drops and a charge is let go without a swing.
func drop_aim() -> void:
	if _blocking:
		_since_guard = guard_rearm if _guard_paid else 0.0
	_blocking = false
	_charge = -1.0


func on_holster() -> void:
	_charge = -1.0
	_queued = false
	_blocking = false
	_windup_left = 0.0
	_windup_kind = ""
	_lunge_left = 0.0
	_miss_left = 0.0
	_track_foe = null
	_slip_foe = null
	ending = ""
	_air_lunge = false
	_dashing = false
	_back_strike = false
	_lunge_foe = null
	combo_step = 0
	# A slam put away mid-fall does not land.
	if _slamming:
		_slamming = false
		if actor.landed.is_connected(_on_slam_landed):
			actor.landed.disconnect(_on_slam_landed)


## The side an attack is coming from right now, as the attacker sees it: the
## windup's side, or the stance while the button is held for a heavy. -1 when
## nothing is coming. What a defender can read off the blade.
func threat_dir() -> int:
	if _windup_left > 0.0:
		return attack_dir
	if _charge >= 0.0:
		return swing_from(stance)
	return -1


## 0 at the start of the recovery after a strike, 1 once ready again, or -1
## when not recovering. For poses.
func recover_progress() -> float:
	if _recover_total <= 0.0 or _cooldown <= 0.0 or _windup_left > 0.0:
		return -1.0
	return clampf(1.0 - _cooldown / _recover_total, 0.0, 1.0)


func is_lunging() -> bool:
	return _lunge_left > 0.0


## A dash-strike (or a charge) is carrying the actor.
func is_dashing() -> bool:
	return _dashing and _lunge_left > 0.0


func status_text() -> String:
	if _blocking:
		return "%s  guarding %s" % [display_name, DIR_NAMES[guard_dir]]
	if _dashing and _lunge_left > 0.0:
		return "%s  dash strike" % display_name
	if _slamming:
		return "%s  dive slam" % display_name
	if is_pounding():
		return "%s  ground pound" % display_name
	if _countering_left > 0.0:
		return "%s  counter stance" % display_name
	if _air_lunge and _windup_left > 0.0:
		return "%s  air lunge" % display_name
	if actor.riposte_left > 0.0:
		return "%s  riposte ready" % display_name
	if combo_step > 0:
		return "%s  %s  combo %d" % [display_name, DIR_NAMES[stance], combo_step]
	if ability != "" and ability_left > 0.0:
		return "%s  %s  %s in %ds" % [display_name, DIR_NAMES[stance], ABILITY_NAMES.get(ability, "ability"), ceili(ability_left)]
	return "%s  %s" % [display_name, DIR_NAMES[stance]]


func modify_incoming(info: DamageInfo) -> void:
	if _countering_left > 0.0 and info.kind == "melee" and _counter(info):
		return
	var rushing := info.kind == "bullet" and not _blocking and is_rushing()
	if (not _blocking and not rushing) or info.kind not in ["bullet", "melee"]:
		return
	if info.kind == "bullet" and not stops_round(info.weapon_id):
		return
	var source := info.source as Node3D
	if source == null:
		return
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	var to := source.global_position - actor.global_position
	to.y = 0.0
	if to.length() > 0.01 and forward.normalized().angle_to(to.normalized()) > deg_to_rad(block_arc_deg) * 0.5:
		return
	if info.kind == "melee" and info.direction >= 0:
		# The guard turns to meet the swing, whichever side it comes from.
		guard_dir = mirror(info.direction) as Dir

	if info.kind == "bullet" and (rushing or in_parry_window("bullet")) and actor.spend_stamina(deflect_stamina):
		# A fresh guard, or a rush, turns every round from the front aside.
		info.amount = 0.0
		info.parried = true
		actor.notice.emit("Deflected")
		if actor.is_inside_tree():
			Fx.burst(actor.get_parent(), actor.get_eye_position() + actor.get_aim_dir() * 0.6, 0.25, Color(1.0, 0.85, 0.4))
		parried_hit.emit(info)
		Sfx.play("parry", null if actor.is_player else actor.global_position)
		return

	if rushing:
		# Too spent to turn it: a rush is no guard, so the round lands whole.
		return

	if info.kind == "melee" and in_parry_window("melee"):
		info.amount = 0.0
		info.parried = true
		_guard_paid = true
		actor.riposte_left = riposte_window
		actor.notice.emit("Parry!")
		var attacker := source as Actor
		if info.kind == "melee" and attacker:
			attacker.stagger(parry_stagger_now())
			_parry_wears(attacker)
		# The answer starts a string of its own, never a combo's finisher.
		combo_step = 0
		parried_hit.emit(info)
		Sfx.play("parry", null if actor.is_player else actor.global_position)
		finisher_thump(null if actor.is_player else actor.global_position)
		return

	var stopped := info.amount * guard_stop if info.kind == "melee" else info.amount * bullet_block_fraction
	var cost := stopped * block_stamina_per_damage * info.guard_mult
	# A late cut catches a guard raised too soon: no timed block, and part
	# of it goes through (`late_bite`).
	stopped *= 1.0 - info.guard_bite
	var timed := in_timed_window() and info.guard_bite <= 0.0
	if timed:
		cost *= timed_block_cost
	if actor.spend_stamina(cost):
		info.amount -= stopped
		info.blocked = true
		info.timed = timed
		if timed:
			_guard_paid = true
		blocked_hit.emit(info)
		Sfx.play("block", null if actor.is_player else actor.global_position)
	else:
		actor.stamina = 0.0
		_blocking = false
		var striker := source as Actor
		var blade := striker.get_active_weapon() as MeleeWeapon if striker != null else null
		if info.kind == "melee" and blade != null and blade.can_finish(actor):
			actor.break_guard(blade.open_for())
			return
		actor.stagger(guard_break_stagger)
		actor.notice.emit("Guard broken")


## A counter stance meets `info`: from the front it is turned aside, the
## attacker staggered, and a quick riposte answers. True when it did.
func _counter(info: DamageInfo) -> bool:
	var attacker := info.source as Actor
	if attacker == null:
		return false
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	var to := attacker.global_position - actor.global_position
	to.y = 0.0
	if to.length() > 0.01 and forward.normalized().angle_to(to.normalized()) > deg_to_rad(block_arc_deg) * 0.5:
		return false
	info.amount = 0.0
	info.parried = true
	_countering_left = 0.0
	attacker.stagger(parry_stagger_now())
	_parry_wears(attacker)
	combo_step = 0
	actor.notice.emit("Countered!")
	parried_hit.emit(info)
	Sfx.play("parry", null if actor.is_player else actor.global_position)
	# The answer: a riposte cut straight away, at the riposte's strength.
	actor.riposte_left = riposte_window
	_cooldown = COUNTER_ANSWER + light_recover
	_begin_windup("light", light_damage, COUNTER_ANSWER)
	return true


func _light_attack(held: float) -> void:
	if not actor.spend_stamina(light_stamina):
		return
	_string_was = combo_step
	_hits_was = string_hits
	_pause_was = _pause
	# The time the button was held is part of the blow, not of the pause.
	var late := combo_step in [1, 2] and _pause - held >= late_after
	_from_was = _string_from
	_strafed_was = _string_strafed
	var tell := next_tell(late)
	_tell_cut = light_tell - tell if _chains(late) and tell > 0.0 else 0.0
	combo_step = combo_step % 3 + 1
	if combo_step == 1:
		string_hits = 0
		_string_from = stance
		_string_strafed = absf(actor.cmd.move.x) >= strafe_side
		_string_answers = actor.riposte_left > 0.0
	var finisher := combo_step == 3
	# The hold before the release was already part of the windup.
	var windup := maxf(light_windup + tell - held, light_windup * light_windup_floor)
	_cooldown = windup + light_recover * (1.6 if finisher else 1.0)
	_combo_timer = maxf(combo_window + windup, _cooldown + string_rest)
	_tell = tell
	_begin_windup("light", light_damage * (combo_finisher_mult if finisher else 1.0), windup)
	_back_strike = _backing and back_strike_mult > 0.0 and _foe_behind()
	if _back_strike:
		return
	ending = "late" if late else ""
	# Step in through the windup so the cut meets the body where the blade
	# is drawn, from just out of reach too.
	var foe := _lunge_target(reach + light_step)
	if foe.size() > 0:
		var gap := minf(foe[1] - reach * light_close, light_close_step)
		if gap > 0.0:
			var time := maxf(windup, light_close_time)
			_start_lunge(foe[2] * (gap / time), time)
			return
	_strike_step(foe, windup)


## The extra windup the next light shows a foe with a blade. A riposte drops
## it: the foe is reeling from the parry, so the answer comes as quick as the
## weapon can throw it (Sifu's parry and punch as one motion), still with the
## weapon's own windup. A follow-up shows `chain_tell` of it whoever is in
## front (the blade is on its way back from the last blow, so it is no
## quicker against a gun), unless it is thrown `late` to catch a guard or the
## string began as a riposte.
func next_tell(late := false) -> float:
	if actor.riposte_left > 0.0:
		return 0.0
	if _chains(late):
		return light_tell * chain_tell
	return light_tell if facing_blade() else 0.0


## True when the next light follows another of its string with no pause, and
## comes sooner for it.
func _chains(late := false) -> bool:
	return combo_step in [1, 2] and not late and not _string_answers


## Seconds less warning the light now winding up gives than a string's first
## would. Whoever reads the string knows it is coming (`BotBrain`).
func tell_cut() -> float:
	return _tell_cut if _windup_kind == "light" else 0.0


## The light's own step forward through its windup (`strike_step`), on
## the ground, carried on top of the walk; toward `foe` ([actor, distance,
## way]) when it is within `strike_homing_deg` of the aim.
func _strike_step(foe: Array, windup: float) -> void:
	if strike_step <= 0.0 or not actor.is_on_floor():
		return
	var way := actor.get_aim_dir()
	way.y = 0.0
	if way.length() < 0.01:
		return
	way = way.normalized()
	if foe.size() > 0 and way.angle_to(foe[2]) <= deg_to_rad(strike_homing_deg):
		way = foe[2]
		# Never walked into the foe: stop at the step's share of the gap.
		if float(foe[1]) < reach * light_close:
			return
	var time := maxf(windup, 0.08)
	var walk := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
	# The body's own move pulls a lunge back toward the walk by its ground
	# acceleration each tick before it moves; the step is paid that back so
	# it really covers its 20 cm.
	var pull := actor.ground_accel * actor.carry_accel / float(Engine.physics_ticks_per_second)
	_start_lunge(walk + way * (strike_step / time + pull), time)
	lunge_walk = walk.length()
	_step_steers = true
	_step_walk = walk
	_step_vel = way * (strike_step / time + pull)


func _heavy_attack() -> void:
	if not actor.spend_stamina(heavy_stamina):
		return
	_rushing = _sprinting
	# Straight off a light, the heavy ends the string: quicker, and what it
	# does depends on how many lights came first (`ending`).
	var ends := next_ending()
	var windup := heavy_windup * float({"opener": opener_speed, "finish": combo_heavy_speed}.get(ends, 1.0))
	_string_was = combo_step
	_hits_was = string_hits
	_pause_was = _pause
	combo_step = 0
	_cooldown = windup + heavy_recover
	_begin_windup("heavy", heavy_damage * (opener_mult if ends == "opener" else 1.0), windup)
	ending = ends
	if ends == "opener":
		# From the side the next cut would come, never over the top, so the
		# two endings are told apart by eye.
		attack_dir = (swing_from(stance) if stance != Dir.OVERHEAD else Dir.LEFT) as Dir
	elif ends == "finish" and finish == "sweep":
		attack_dir = Dir.RIGHT
	var time := maxf(windup, 0.05)
	var most := heavy_lunge * time
	var dash := dash_range if _sprinting and dash_range > most else most
	var foe := _lunge_target(reach + dash)
	if foe.size() > 0:
		# Close to striking distance, never past the foe, unless it charges.
		var travel := clampf(foe[1] - reach * lunge_stop, 0.0, dash)
		if dash_through and _sprinting and foe[1] > reach * 1.4:
			travel = dash
		# Further than a plain lunge reaches is a dash-strike, and costs more.
		if travel > most and not actor.spend_stamina(dash_stamina):
			travel = most
		_dashing = travel > most
		_start_lunge(foe[2] * (travel / time), time)
		if ends == "finish" and finish == "slip" and not _dashing:
			_start_slip(foe[0], time)
			return
		if not (dash_through and _sprinting) and (foe[0] as Actor).get_active_weapon() is MeleeWeapon:
			_track_foe = foe[0]
			_track_left = time * heavy_track
			_track_budget = dash if _dashing else most
			_track_speed = _track_budget / time
			_lunge_left = time
	else:
		var forward := actor.get_aim_dir()
		forward.y = 0.0
		_start_lunge(forward.normalized() * (minf(heavy_step, most) / time), time)


## True for an enemy bot whose guard can be broken and finished: not a
## person, nor a bot that plays like one, nor a boss, nor a body far bigger
## than a person. The same answer on a client, which has no brains to ask.
static func can_be_finished(other: Actor) -> bool:
	if not is_enemy_bot(other) or other.has_meta("boss") or str(other.get_meta("kind", "")) == "walker" \
			or other.stand_height > Actor.BODY_HEIGHT * STUN_HEIGHT_SHARE:
		return false
	return not Raid.of(other).warlords.has(other)


## True for a raid's own bots, but the rival raiders, who play like people.
static func is_enemy_bot(other: Actor) -> bool:
	if other.is_player or other.has_meta("raider_kit"):
		return false
	var brain := other.get_node_or_null("Brain") as BotBrain
	if brain != null and brain.uses_kit:
		return false
	var raid := Raid.of(other)
	return raid != null and raid.bots.has(other)


## True when this weapon's blows wear down and finish `other`: only a
## person's do, so the armies' own battles go on as they were.
func can_finish(other: Actor) -> bool:
	return can_be_finished(other) and not is_enemy_bot(actor) and not _ally(other)


## The finishing blow's windup.
func finisher_windup() -> float:
	return heavy_windup * finisher_speed


## How long a guard this weapon breaks stays open.
func open_for() -> float:
	return clampf(_ready_in() + finisher_windup() + finish_think, open_time.x, open_time.y)


## True while a finishing blow winds up. The bots near hold their turn
## through it (`BotBrain._may_attack`).
func is_finishing() -> bool:
	return _finish_foe != null and _windup_left > 0.0


## The nearest foe in front whose broken guard this weapon can finish from
## here, as `_lunge_target` gives one, or [].
func open_foe() -> Array:
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	if forward.length() < 0.01 or not actor.is_on_floor():
		return []
	forward = forward.normalized()
	var seen := Combat.positions_seen_by(actor)
	var best: Array = []
	for node: Variant in ActorIndex.near(actor.get_tree(), actor.global_position, reach + finish_step + 1.0):
		var other := node as Actor
		if other == null or other == actor or other.is_dead or not other.guard_broken() \
				or not Raid.together(actor, other) or not can_finish(other):
			continue
		var to: Vector3 = seen.get(other, other.global_position) - actor.global_position
		var up := absf(to.y)
		to.y = 0.0
		var dist := to.length()
		if up > vertical_reach or dist < 0.01 or dist > reach + finish_step \
				or forward.angle_to(to / dist) > deg_to_rad(lunge_cone_deg) * 0.5:
			continue
		if best.is_empty() or dist < best[1]:
			best = [other, dist, to / dist]
	return best


## Throws the finishing blow if a broken guard is in reach. True when it did.
func _finish_open() -> bool:
	var foe := open_foe()
	if foe.is_empty():
		return false
	_charge = -1.0
	_queued = false
	combo_step = 0
	var windup := finisher_windup()
	_cooldown = windup + heavy_recover * finisher_speed
	_begin_windup("heavy", heavy_damage, windup)
	ending = "finish"
	_finish_foe = foe[0]
	if finish == "sweep":
		attack_dir = Dir.RIGHT
	_start_lunge(foe[2] * (maxf(float(foe[1]) - reach * lunge_stop, 0.0) / windup), windup)
	return true


## What the finishing blow does to the foe it was thrown at.
func _make_finisher(other: Actor, info: DamageInfo) -> void:
	var body := other.health
	info.finisher = true
	info.armor_pierce = 1.0
	info.guard_mult = 1.0
	if body.max_health + body.max_armor > TOUGH_FROM:
		info.amount = body.max_health * tough_share
	else:
		info.amount = maxf(info.amount, body.health + 1.0)


## A parry wears the parried `attacker`'s guard, bot or person; only a bot's
## breaks by it.
func _parry_wears(attacker: Actor) -> void:
	if attacker.wear_guard(parry_wear) and can_finish(attacker):
		attacker.break_guard(open_for())


## A clean blow of `amount` wears an enemy bot's guard, and may break it.
func _press_guard(other: Actor, amount: float) -> void:
	if other.broken_left <= 0.0 and can_finish(other) and other.wear_guard(amount * pressure):
		other.break_guard(open_for())


## Which ending a heavy thrown now would be (`ending`): "opener" after one
## light of a running string, "finish" once `finish_hits` of its lights have
## connected (`string_hits`; Caleb's call: a finish is earned), "" otherwise
## (a third that connects ends the string by itself).
func next_ending() -> String:
	if _combo_timer <= 0.0 or not actor.is_on_floor():
		return ""
	if combo_step >= 2:
		return "finish" if string_hits == finish_hits else ""
	return "opener" if combo_step == 1 else ""


## The knife's finish: round `foe` to the side over the windup `time`,
## toward the way the move keys lean, or away from the last cut's side.
func _start_slip(foe: Actor, time: float) -> void:
	_slip_foe = foe
	_slip_way = signf(actor.cmd.move.x) if absf(actor.cmd.move.x) >= strafe_side else 1.0
	_slip_left = deg_to_rad(slip_deg)
	_slip_time = time
	_lunge_left = time


## The slip's velocity this tick: on to the next point of the circle round
## the foe at striking distance. The view turns with it, as far as the way
## to the foe turned (`Actor.turn_request`), so the foe stays in front.
func _slip_velocity(delta: float) -> Vector3:
	if not is_instance_valid(_slip_foe) or _slip_foe.is_dead:
		_slip_foe = null
		return Vector3.ZERO
	var at: Vector3 = Combat.positions_seen_by(actor).get(_slip_foe, _slip_foe.global_position)
	var out := actor.global_position - at
	out.y = 0.0
	if out.length() < 0.05:
		return Vector3.ZERO
	var turn := minf(deg_to_rad(slip_deg) * delta / maxf(_slip_time, delta), _slip_left)
	_slip_left -= turn
	var to := out.normalized().rotated(Vector3.UP, turn * _slip_way) * reach * lunge_stop
	actor.turn_request = wrapf(actor.cmd.yaw + turn * _slip_way, -PI, PI)
	return ((to - out) / maxf(delta, 0.001)).limit_length(slip_speed)


## True when a foe stands behind within striking reach, for a back strike.
func _foe_behind() -> bool:
	var back := -actor.get_aim_dir()
	back.y = 0.0
	if back.length() < 0.01:
		return false
	back = back.normalized()
	var seen := Combat.positions_seen_by(actor)
	for other in _other_actors():
		var to: Vector3 = seen.get(other, other.global_position) - actor.global_position
		if absf(to.y) > vertical_reach:
			continue
		to.y = 0.0
		if to.length() > 0.01 and to.length() - HIT_ALLOWANCE <= reach \
				and back.angle_to(to.normalized()) <= deg_to_rad(arc_deg) * 0.5:
			return true
	return false


## The nearest foe on the ground within `range_m` and the lunge cone, as
## [actor, flat distance, flat direction], or [] for none. Foes are where this
## attacker sees them, so a lunge online goes where it looked like it would.
func _lunge_target(range_m: float) -> Array:
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	if forward.length() < 0.01:
		return []
	forward = forward.normalized()
	var half := deg_to_rad(lunge_cone_deg) * 0.5
	var seen := Combat.positions_seen_by(actor)
	var best: Array = []
	for other in _other_actors():
		var at: Vector3 = seen.get(other, other.global_position)
		var to := at - actor.global_position
		if absf(to.y) > vertical_reach:
			continue
		to.y = 0.0
		var dist := to.length()
		if dist < 0.01 or dist > range_m or forward.angle_to(to / dist) > half:
			continue
		if best.is_empty() or dist < best[1]:
			best = [other, dist, to / dist]
	return best


## An airborne foe the magnetic air-lunge can reach, or null.
func _air_lunge_target() -> Actor:
	if air_lunge_range <= 0.0:
		return null
	var aim := actor.get_aim_dir().normalized()
	var half := deg_to_rad(air_lunge_cone_deg) * 0.5
	var seen := Combat.positions_seen_by(actor)
	var best: Actor = null
	var best_dist := INF
	for other in _other_actors():
		if other.is_on_floor():
			continue
		var at: Vector3 = seen.get(other, other.global_position)
		var to := at - actor.global_position
		var dist := to.length()
		if dist < 0.01 or dist > air_lunge_range or dist >= best_dist or aim.angle_to(to / dist) > half:
			continue
		best = other
		best_dist = dist
	return best


## A heavy in the air at an airborne foe: the full heavy windup, spent flying
## to them, and the strike lands as you arrive. A whiff leaves you drifting.
func _air_lunge_at(foe: Actor) -> void:
	if not actor.spend_stamina(heavy_stamina):
		return
	combo_step = 0
	_cooldown = heavy_windup + heavy_recover
	_begin_windup("heavy", heavy_damage, heavy_windup)
	_air_lunge = true
	_lunge_foe = foe
	_lunge_left = maxf(heavy_windup, 0.05)
	_lunge_vel = _air_lunge_velocity(_lunge_left)


## Toward the air-lunge's foe, fast enough to arrive at striking distance as
## `time_left` runs out. It follows them as they fly: that is the magnet.
func _air_lunge_velocity(time_left: float) -> Vector3:
	if _lunge_foe == null or not is_instance_valid(_lunge_foe) or _lunge_foe.is_dead:
		return _lunge_vel
	var seen := Combat.positions_seen_by(actor)
	var to: Vector3 = seen.get(_lunge_foe, _lunge_foe.global_position) - actor.global_position
	var travel := maxf(to.length() - reach * lunge_stop, 0.0)
	if to.length() < 0.01:
		return Vector3.ZERO
	return to.normalized() * (travel / maxf(time_left, 1.0 / 60.0))


func _start_lunge(vel: Vector3, time: float) -> void:
	lunge_walk = 0.0
	_step_steers = false
	_track_foe = null
	_slip_foe = null
	_lunge_vel = vel
	_lunge_left = time if vel.length() > 0.01 else 0.0


## A heavy still following its foe: the velocity that brings it to striking
## distance of where they are now as the windup ends, within the metres it
## has left. Once `heavy_track` of the windup is spent it holds its line.
func _track_velocity(delta: float) -> Vector3:
	_track_left -= delta
	_track_budget -= Vector2(_lunge_vel.x, _lunge_vel.z).length() * delta
	if _track_left <= 0.0 or not is_instance_valid(_track_foe) or _track_foe.is_dead:
		_track_foe = null
		return _lunge_vel
	var to: Vector3 = Combat.positions_seen_by(actor).get(_track_foe, _track_foe.global_position) - actor.global_position
	to.y = 0.0
	var dist := to.length()
	if dist < 0.01:
		return Vector3.ZERO
	var travel := clampf(dist - reach * lunge_stop, 0.0, maxf(_track_budget, 0.0))
	return to / dist * minf(travel / maxf(_lunge_left, delta), _track_speed)


## Holds the lunge's velocity. Runs after the actor has moved this tick, so
## the next move carries it; movement only eases it a little in between.
func _carry_lunge(delta: float) -> void:
	if _lunge_left <= 0.0:
		return
	if actor.get_active_weapon() != self:
		_lunge_left = 0.0
		return
	# A hitstop holds only the shown swing (`_animate`), never the body's
	# move: it is set from a local guess at the hit (`_contact`), and a
	# client and the server must move the body the same.
	_lunge_left -= delta
	if _air_lunge:
		if _lunge_left > 0.0:
			_lunge_vel = _air_lunge_velocity(_lunge_left)
		actor.velocity = _lunge_vel if _lunge_left > 0.0 else _lunge_vel * air_lunge_keep
	elif _lunge_left > 0.0:
		if _step_steers:
			# The walk under the step follows the move keys as the body's
			# own move would; the step rides on top of it.
			_step_walk = _step_walk.move_toward(actor.walk_target, actor.ground_accel * actor.carry_accel * delta)
			_lunge_vel = _step_walk + _step_vel
			lunge_walk = _step_walk.length()
		elif _track_foe != null:
			_lunge_vel = _track_velocity(delta)
		elif _slip_foe != null:
			_lunge_vel = _slip_velocity(delta)
		actor.velocity.x = _lunge_vel.x
		actor.velocity.z = _lunge_vel.z
	if _lunge_left <= 0.0:
		_step_steers = false
		_air_lunge = false
		_dashing = false
		_lunge_foe = null
		_track_foe = null
		_slip_foe = null


func _begin_windup(kind: String, amount: float, time: float) -> void:
	if actor.riposte_left > 0.0:
		amount = maxf(amount, minf(amount * riposte_mult, riposte_most))
		actor.riposte_left = 0.0
	ending = ""
	_finish_foe = null
	_windup_kind = kind
	_windup_damage = amount
	_windup_left = maxf(time, 0.001)
	_windup_total = _windup_left
	_shown_kind = kind
	_swing_begun = false
	var weight := TWO_HAND_SWING if is_two_handed() else 1.0
	_swing_lead = minf(SWING_LEAD * weight, _windup_left * SWING_LEAD_SHARE)
	_back_shown = false
	# A heavy comes from the middle, over the top; a light from its side.
	attack_dir = Dir.OVERHEAD if kind == "heavy" else swing_from(stance) as Dir
	# Someone else's blow tells its coming (a light's tell, any heavy or
	# ability), so what answers it is read off them: `Actor.telegraph`.
	if not actor.is_player and kind != "vault" and (kind == "heavy" \
			or time >= light_windup + (_tell if kind == "light" and _tell > 0.0 else light_tell) * 0.5):
		actor.telegraph(time, tell_of(kind))


## What a blow of `kind` tells of itself (`Actor.telegraph`): the hook and
## the kick go through any guard; the rest can be parried, a light at once.
static func tell_of(kind: String) -> String:
	if kind in ["hook", "kick"]:
		return Actor.TELL_UNBLOCKABLE
	return Actor.TELL_LIGHT if kind in ["light", "step"] else Actor.TELL_HEAVY


## Takes back a swing only just begun and keeps its press for once the turn
## comes back (`Actor.take_struck`): on a client, where the server never
## began it. The stamina it cost comes back with it.
func hold_swing() -> void:
	var cost: float = {"light": light_stamina, "heavy": heavy_stamina, "kick": kick_stamina}.get(_windup_kind, -1.0)
	if _windup_left <= 0.0 or cost < 0.0:
		return
	if _finish_foe != null:
		cost = 0.0
	# A kick is not kept: a press of it made while busy never is.
	_queued = _windup_kind != "kick"
	_queued_age = _windup_total - _windup_left
	_queued_held = hold_time if _windup_kind == "heavy" else -1.0
	actor.stamina = minf(actor.stamina + cost * actor.boosts.cost_mult(), actor.max_stamina)
	if _windup_kind in ["light", "heavy"]:
		combo_step = _string_was
		string_hits = _hits_was
		_pause = _pause_was
		if _windup_kind == "light":
			_string_from = _from_was
			_string_strafed = _strafed_was
	ending = ""
	_windup_left = 0.0
	_windup_kind = ""
	_cooldown = 0.0
	_lunge_left = 0.0
	_dashing = false
	_step_steers = false


func _start_slam() -> void:
	if not actor.spend_stamina(slam_stamina):
		return
	_slamming = true
	_cooldown = 1.0
	actor.velocity.y = -slam_fall_speed
	if not actor.landed.is_connected(_on_slam_landed):
		actor.landed.connect(_on_slam_landed, CONNECT_ONE_SHOT)


func _on_slam_landed(_impact_speed: float) -> void:
	_slamming = false
	swung.emit("slam")
	Sfx.play("slam", null if actor.is_player else actor.global_position)
	var seen := Combat.positions_seen_by(actor)
	for other in _other_actors():
		var at: Vector3 = seen.get(other, other.global_position)
		if at.distance_to(actor.global_position) <= slam_radius:
			_deal(other, DamageInfo.make(slam_damage, actor, "slam", at))


func _strike(amount: float, kind: String) -> void:
	swung.emit(kind)
	# The follow-through is as long as the weight takes to stop.
	_carry = carry_through
	_swing_time = maxf(SWING_TIME * (TWO_HAND_SWING if is_two_handed() else 1.0), _carry)
	_swing_left = _swing_time
	_back_shown = _back_strike
	_recover_total = _cooldown
	if not _swing_begun:
		_begin_swing()
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	forward = forward.normalized()
	if _back_strike:
		# The reverse stab reaches behind.
		forward = -forward
		amount *= back_strike_mult
		_back_strike = false
	var finishing := finish if ending == "finish" else ""
	var half_arc := deg_to_rad(maxf(arc_deg, sweep_deg) if finishing == "sweep" else arc_deg) * 0.5
	var met := false
	var connected := false
	var seen := Combat.positions_seen_by(actor)
	if finishing == "slip" and is_instance_valid(_slip_foe):
		# Struck at the foe it went round, wherever the view has got to.
		var toward: Vector3 = seen.get(_slip_foe, _slip_foe.global_position) - actor.global_position
		toward.y = 0.0
		if toward.length() > 0.05:
			forward = toward.normalized()
	elif finishing == "spring" and actor.is_on_floor():
		_start_lunge(-forward * (spring_back / spring_time), spring_time)
	for other in _other_actors():
		var at: Vector3 = seen.get(other, other.global_position)
		var to := at - actor.global_position
		var vertical := absf(to.y)
		to.y = 0.0
		var dist := to.length()
		# A blade reaches a body, not the middle of it: count its width, all
		# of it for a big beast or machine (its hit zones, `HitBody`).
		var allowance := HIT_ALLOWANCE
		if dist - HIT_ALLOWANCE > reach and dist < reach + BIG_BODY_REACH:
			allowance = maxf(allowance, dist - HitBody.flat_gap(other, actor.global_position, at))
		if dist - allowance > reach or vertical > vertical_reach:
			continue
		if dist > 0.8 and forward.angle_to(to.normalized()) > half_arc + atan(allowance / dist):
			continue
		var hit := amount
		if dist < close_range:
			hit *= close_mult
		if backstab_mult != 1.0 and is_behind(other, actor.global_position, backstab_arc_deg):
			hit *= backstab_mult
		# A blow slipped by a dodge met nobody.
		met = met or other.evade_left <= 0.0
		# (Guessed before the blow changes the guard it met, and the same on a
		# client and the server: a parry the guess missed staggers, which
		# breaks the string on both.)
		if _contact(other, at, kind == "heavy") in ["hit", "block"] and other.evade_left <= 0.0:
			connected = true
		var info := DamageInfo.make(hit, actor, "melee", at)
		info.direction = attack_dir
		info.guard_mult = guard_crush
		info.armor_pierce = armor_pierce
		info.ending = finishing if finishing != "" else ending
		if info.ending in ["opener", "drag"] or (_string_answers and kind == "light"):
			# These open a guard rather than wear it down, so the axe's
			# crushing never breaks one for full damage on top. Nor does a
			# string begun as a riposte: one parry never pays a whole life.
			info.guard_mult = 1.0
		info.guard_bite = late_bite if ending == "late" else 0.0
		if kind == "heavy":
			info.armor_break = armor_break_now()
		if other == _finish_foe and other.guard_broken():
			_make_finisher(other, info)
		var stagger := heavy_stagger_on(other)
		var foe_blade := other.get_active_weapon() as MeleeWeapon
		var swinging := foe_blade != null and (foe_blade.is_winding_up() or foe_blade.is_charging())
		if clashes_with(foe_blade):
			# Two strikes meet: neither cuts, both are knocked back.
			if Combat.authoritative:
				actor.stagger(clash_stagger)
				other.stagger(clash_stagger)
				actor.notice.emit("Clash")
				other.notice.emit("Clash")
			continue
		var wait := _guard_wait(other, foe_blade)
		if wait > 0.0:
			_late_hits.append([other, info, kind, forward, stagger, swinging, 0.0, wait])
			continue
		_land(other, info, kind, forward, stagger, swinging)
	if connected and kind == "light":
		string_hits += 1
	if not met:
		_missed()


## A blow met nobody: the weapon swings on past (`miss_carry`), and in a duel
## of blades the guard stays down a moment (`miss_open`), so a bait that draws
## a miss earns something.
func _missed() -> void:
	_carry = carry_through * miss_carry
	_cooldown = maxf(_cooldown, _carry)
	_recover_total = _cooldown
	_swing_time = maxf(_swing_time, _carry)
	_swing_left = _swing_time
	if miss_open > 0.0 and squared_up():
		_miss_left = miss_open


## Deals a cut that reached `other`, and what follows a clean one.
func _land(other: Actor, info: DamageInfo, kind: String, forward: Vector3, stagger: float, swinging: bool) -> void:
	var weight := info.amount
	if not _deal(other, info) or info.parried or other.is_dead:
		return
	if info.blocked:
		# The opener beats a guard held up, not one timed to it; the axe
		# hauls down either.
		if info.ending == "drag" or (info.ending == "opener" and not info.timed):
			_open_guard(other)
		elif info.ending == "late":
			other.notice.emit("Caught early")
		return
	if info.finisher:
		# It took the blow and lives: up again, its guard back.
		other.mend_guard()
		other.stagger_left = 0.0
	_react(other, forward, kind == "heavy", info.ending)
	_keep_turn(other)
	if kind == "heavy" and stagger > 0.0:
		other.stagger(stagger)
	_finish_on(other, info.ending)
	if swinging:
		other.stagger(interrupt_stagger)
		other.notice.emit("Interrupted")
	if not info.finisher:
		_press_guard(other, weight)


## A string's ending knocks `other`'s guard open: they reel until this
## weapon's next light can land, so the opening is worth one blow.
func _open_guard(other: Actor) -> void:
	var blade := other.get_active_weapon() as MeleeWeapon
	if blade != null:
		blade.drop_aim()
	other.stagger(clampf(_ready_in() + light_windup + light_tell + opener_margin, opener_stagger.x, opener_stagger.y))
	other.notice.emit("Guard knocked open")


## What a weapon's finish does to a foe it struck clean, past the shove and
## the stagger every heavy has. A body far bigger than a person keeps its feet.
func _finish_on(other: Actor, what: String) -> void:
	match what:
		"down":
			if other.stand_height <= Actor.BODY_HEIGHT * STUN_HEIGHT_SHARE:
				other.knock_down(finish_down)
		"wind":
			if other.broken_left <= 0.0 and can_finish(other):
				if other.wear_guard(finish_wind):
					other.break_guard(open_for())
			else:
				other.stamina = maxf(other.stamina - finish_wind, 0.0)
			other.notice.emit("Winded")


## A clean blow keeps this attacker's turn: `other` cannot start a swing
## until a moment after this weapon can (`turn_lead`). Timed from this
## weapon's own recovery, so a hammer's blow buys as sure a turn as a
## knife's. A body far bigger than a person shrugs it off, as it does a
## one-hander's heavy.
func _keep_turn(other: Actor) -> void:
	if turn_lead <= 0.0 or other.stand_height > Actor.BODY_HEIGHT * STUN_HEIGHT_SHARE:
		return
	other.lose_turn(minf(_ready_in() + turn_lead, turn_most), actor)


## Seconds until this weapon can start its next blow, just after a strike:
## what is left of its momentum where a tapped light cuts the recovery short
## (`_cancel_recovery`), else the rest of the recovery.
func _ready_in() -> float:
	if _shown_kind == "light" and not is_two_handed() and combo_step < 3:
		return minf(_cooldown, maxf(_carry - (_recover_total - _cooldown), 0.0))
	return _cooldown


## How long a cut reaching `other` waits for a guard they may have raised on
## their own screen already: on the server, for a player with a blade whose
## guard is down and whose view trails it. 0 lands it now.
func _guard_wait(other: Actor, foe_blade: MeleeWeapon) -> float:
	if not Combat.authoritative or parry_slack <= 0.0 or foe_blade == null or foe_blade._blocking:
		return 0.0
	return minf(other.view_behind, parry_slack)


## The held cuts: one lands once its defender's guard comes up (judged by
## when it rose on their screen) or the wait runs out (unguarded).
func _tick_late_hits(delta: float) -> void:
	if _late_hits.is_empty():
		return
	var keep: Array = []
	for late: Array in _late_hits:
		var other: Variant = late[0]
		if not is_instance_valid(other) or (other as Actor).is_dead:
			continue
		late[6] = float(late[6]) + delta
		var blade := (other as Actor).get_active_weapon() as MeleeWeapon
		var up := blade != null and blade._blocking
		if not up and float(late[6]) < float(late[7]):
			keep.append(late)
			continue
		_land_late(other as Actor, blade if up else null, late)
	_late_hits = keep


## Lands a held cut. With the guard up, it was raised `lead` seconds before
## the hit showed on the defender's screen: the guard meets the cut as if
## raised that long before it, or not at all if it rose after.
func _land_late(other: Actor, blade: MeleeWeapon, late: Array) -> void:
	if blade == null:
		_land(other, late[1], late[2], late[3], late[4], late[5])
		return
	# Never more behind than the slack: a client claiming an old view can
	# buy no more than an honest laggy one gets.
	var lead: float = minf(blade._guard_behind, parry_slack) + blade._block_time - float(late[6])
	var held := blade._block_time
	var behind := blade._guard_behind
	if lead > 0.0:
		# `lead` counts how far behind their view was already.
		blade._block_time = lead
		blade._guard_behind = 0.0
	else:
		blade._blocking = false
	_land(other, late[1], late[2], late[3], late[4], late[5])
	if lead > 0.0:
		blade._block_time = held
		blade._guard_behind = behind
	elif not blade._blocking and is_instance_valid(other) and not other.is_dead \
			and other.stagger_left <= 0.0 and other.get_active_weapon() == blade:
		blade._blocking = true


## A clean hit lands on `other`, cut along `along`: they are shoved along
## it, and a bot is rocked off what it was doing by a light (`hit_stun`).
## Authority only (it follows a dealt hit).
func _react(other: Actor, along: Vector3, heavy: bool, ends := "") -> void:
	var push := heavy_shove * (TWO_HAND_SHOVE if is_two_handed() else 1.0) if heavy else light_shove
	if ends in ["shove", "reel"]:
		push = finish_shove if ends == "shove" else finish_reel
	# A bigger body is heavier: a machine twice a person's height barely
	# rocks (its weight goes with the cube of its height).
	push /= pow(maxf(other.stand_height / Actor.BODY_HEIGHT, 1.0), 3.0)
	var away := other.global_position - actor.global_position
	away.y = 0.0
	# Along the cut, leaning out from the attacker, so a foe at the arc's
	# edge is pushed off it rather than into the next one.
	var way := (along + away.normalized()) if away.length() > 0.05 else along
	way.y = 0.0
	if ends == "reel":
		# Hauled in, never through the one who hauls.
		way = -away
		push = minf(push, maxf(away.length() - 1.0, 0.0) * 2.0 / finish_shove_time)
	if way.length() > 0.01:
		other.shove(way.normalized() * push, finish_shove_time if ends in ["shove", "reel"] else shove_time)
	if not heavy and hit_stun > 0.0 and is_stunned_by_lights(other):
		other.stagger(hit_stun, true)


## True when a clean light rocks `other` back (`hit_stun`): a bot with a
## blade in hand that does not play like a person, and is not far bigger
## than one (`STUN_HEIGHT_SHARE`). People, and bots that play like them, are
## never held by a light; a gunner cut flinches its own way
## (`BotBrain.melee_flinch`).
static func is_stunned_by_lights(other: Actor) -> bool:
	if other.is_player or not (other.get_active_weapon() is MeleeWeapon) \
			or other.stand_height > Actor.BODY_HEIGHT * STUN_HEIGHT_SHARE:
		return false
	var brain := other.get_node_or_null("Brain") as BotBrain
	return brain != null and not brain.uses_kit


## The strike reached `other`: guess what their guard does with it, and let
## the views answer now rather than after the server's word. The guess.
func _contact(other: Actor, at: Vector3, heavy := false) -> String:
	var outcome := guess_outcome(other)
	contact_weight = (TWO_HAND_HITSTOP if is_two_handed() else 1.0) if heavy else 0.0
	_hitstop_slow = HIT_SLOW if outcome == "hit" else BIND_SLOW
	_hitstop_left = hitstop * (HEAVY_HITSTOP if heavy else 1.0) * (TWO_HAND_HITSTOP if is_two_handed() else 1.0) \
			if outcome == "hit" else BIND_HOLD
	_hitstop_total = _hitstop_left
	if _air_lunge and _lunge_left > 0.0:
		# Arrived: the lunge has done its job.
		_lunge_left = minf(_lunge_left, 0.0001)
	var chest := at + Vector3(0.0, Actor.BODY_HEIGHT * 0.6, 0.0)
	contact.emit(other, outcome, chest)
	if outcome == "hit":
		# The blow is heard where it lands, by everyone (yours in your
		# ears): a cut, the crunch of a heavy, or a clank on armor plates.
		# Each blow of a light combo a little higher and punchier than the
		# last; a finisher or a heavy adds a low thump and a snap.
		var up := maxi(combo_step - 1, 0) if _shown_kind == "light" else 0
		var where: Variant = null if actor.is_player else chest
		Sfx.play(impact_voice(other, contact_weight > 0.0, is_blunt()), where,
				(2.0 if contact_weight > 0.0 else 0.0) + combo_volume_step * up, 90.0, Sfx.UNIT_SIZE, 1.0 + combo_pitch_step * up)
		if heavy or (_shown_kind == "light" and combo_step == 3):
			finisher_thump(where)
	if actor.is_inside_tree() and outcome == "hit":
		# A cut's streak and sparks where it lands (a guard's spark is
		# struck where the blades meet, `ActorSkin`).
		var away := other.global_position - actor.global_position
		away.y = 0.0
		if is_blunt():
			# A punch leaves no cut: a puff of dust where it lands.
			Fx.burst(actor.get_parent(), at + Vector3(0.0, Actor.BODY_HEIGHT * 0.6, 0.0) - away.normalized() * 0.2,
					0.18 + 0.1 * contact_weight, Color(0.75, 0.7, 0.62))
		else:
			Fx.slash(actor.get_parent(), cut_point(other, at), cut_along(), away, Color(1.0, 0.55, 0.3), contact_weight)
	return outcome


## The heavy low thump and snap of a combo's finisher, a heavy landing or
## a parry that staggers (existing voices, pitched). View only.
static func finisher_thump(where: Variant) -> void:
	Sfx.play("melee_heavy", where, 1.0, 90.0, Sfx.UNIT_SIZE, 0.78)
	Sfx.play("impact_hard", where, -3.0, 90.0, Sfx.UNIT_SIZE, 1.4)


## Where on `other` (standing at `at`) this cut is seen to land: the nearest
## spot on their body to the edge as it is drawn, so the sparks fly from
## where the blade is. Chest high when no edge is drawn. View only.
func cut_point(other: Actor, at: Vector3) -> Vector3:
	var out := actor.global_position - at
	out.y = 0.0
	out = out.normalized() if out.length() > 0.05 else Vector3.BACK
	var up := other.stand_height * 0.62
	var side := 0.0
	var model := visual.get_node_or_null("Model") as Node3D if visual != null else null
	if model != null and model.has_meta("edge_line") and model.is_inside_tree():
		var line: Array = model.get_meta("edge_line")
		# Seen where the arm shows it, which is not where the hand is parked.
		var shown := model.global_transform
		if actor.hand.has_meta("shown_local"):
			shown = actor.global_transform * (actor.hand.get_meta("shown_local") as Transform3D) \
					* actor.hand.global_transform.affine_inverse() * shown
		var edge := Geometry3D.get_closest_point_to_segment(at + Vector3.UP * up, shown * (line[0] as Vector3), shown * (line[1] as Vector3))
		up = clampf(edge.y - at.y, other.stand_height * 0.35, other.stand_height * 0.78)
		side = clampf((edge - at).dot(out.cross(Vector3.UP)), -0.16, 0.16)
	return at + Vector3.UP * up + out.cross(Vector3.UP) * side + out * CUT_OUT


## The shown swing starts: heard now, as the blade begins to move, so the
## sound is at its loudest as the blow lands rather than after it, and a
## heavy let go before this (a feint) stays silent. View only.
func _begin_swing() -> void:
	_swing_begun = true
	if not _shown_kind in NO_SWING:
		Sfx.play(swing_voice, null if actor.is_player else actor.global_position, 2.0 if shows_heavy() else 0.0,
				90.0, Sfx.UNIT_SIZE, heavy_swing_pitch if shows_heavy() else 1.0)
	if _shown_kind != "kick":
		swing_shown.emit()


## The way the edge travels through a strike now, in the world: across
## the body for a side cut (from the swing's side), down for one over the
## top, straight on for a thrust. View only (`Fx.slash`).
func cut_along() -> Vector3:
	var forward := actor.get_aim_dir()
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	if style_now() == "thrust":
		return forward
	if attack_dir == Dir.OVERHEAD:
		return (Vector3.DOWN + forward * 0.35).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	# A side cut sweeps from its side across and a little down.
	return (-right * _side(attack_dir) + Vector3.DOWN * 0.3).normalized()


## What a clean blow on `other` sounds like: "melee_heavy" for a heavy,
## "melee_armor" for a light on someone wearing plates, else "melee_hit".
static func impact_voice(other: Actor, heavy: bool, blunt := false) -> String:
	if blunt:
		# A fist thuds into a body and knocks dully off plates.
		return "impact_hard" if other.health.armor > 0.0 else "impact_flesh"
	if heavy:
		return "melee_heavy"
	return "melee_armor" if other.health.armor > 0.0 else "melee_hit"


## True when `foe_blade`'s own strike is about to land as this one does, so
## the two meet in a clash.
func clashes_with(foe_blade: MeleeWeapon) -> bool:
	return foe_blade != null and foe_blade._windup_kind in ["light", "heavy"] \
			and foe_blade._windup_left > 0.0 and foe_blade._windup_left <= clash_window


## What `other`'s guard would do with a strike from this blade right now:
## "parry", "block" or "hit". The server's `modify_incoming` decides for real;
## this only lets the attacker's view answer straight away.
func guess_outcome(other: Actor) -> String:
	var blade := other.get_active_weapon() as MeleeWeapon
	if clashes_with(blade):
		return "clash"
	if blade == null or not blade.is_guard_shown() or other.stagger_left > 0.0:
		return "hit"
	var facing := other.get_aim_dir()
	facing.y = 0.0
	var to := actor.global_position - other.global_position
	to.y = 0.0
	if facing.length() > 0.01 and to.length() > 0.01 \
			and facing.normalized().angle_to(to.normalized()) > deg_to_rad(blade.block_arc_deg) * 0.5:
		return "hit"
	return "parry" if blade.is_countering() or blade.in_parry_window("melee") else "block"


## How far through the shown swing the blade is, 0 to 1 along its arc, or -1
## when no swing is showing. It starts `_swing_lead` before the strike and
## speeds up into it (half the arc at the moment of the hit), then slows
## through the follow-through. View only; both views read it.
func swing_arc() -> float:
	if _slamming:
		return -1.0
	if _windup_left > 0.0:
		if _windup_left > _swing_lead or _swing_lead <= 0.0:
			return -1.0
		var into := 1.0 - _windup_left / _swing_lead
		# The pound is driven all the way down by the time it lands.
		return into * into if _shown_kind == "pound" else 0.5 * pow(into, SWING_EASE_IN)
	if _swing_left > 0.0:
		if _shown_kind == "pound":
			return 1.0
		var after := 1.0 - _swing_left / maxf(_swing_time, 0.001)
		return 0.5 + 0.5 * (1.0 - (1.0 - after) * (1.0 - after))
	return -1.0


## The style of the attack being shown or about to be: the heavy's own when
## it has one, else `swing_style`.
func style_now() -> String:
	var heavy := _shown_kind == "heavy" or (_charge >= 0.0 and _charge >= hold_time * 0.5)
	return heavy_style if heavy and heavy_style != "" else swing_style


## True while the attack shown (or on its way) is a heavy.
func shows_heavy() -> bool:
	return _shown_kind == "heavy"


## True while a landed blow slows the shown swing (`hitstop`).
func is_held_by_hit() -> bool:
	return _hitstop_left > 0.0


## How fast the shown swing goes now, of its own pace: slowed as a blow
## lands, a clean one gathering speed again through the body. View only.
func shown_pace() -> float:
	if _hitstop_left <= 0.0:
		return 1.0
	if _hitstop_slow != HIT_SLOW:
		return _hitstop_slow
	var through := clampf(1.0 - _hitstop_left / maxf(_hitstop_total, 0.001), 0.0, 1.0)
	return lerpf(HIT_SLOW, 1.0, through * through)


## How far into its windup the blade is drawn back (0 to 1, before the
## swing's lead), for a windup that keeps coiling instead of holding still.
func windup_coil() -> float:
	var span := _windup_total - _swing_lead
	if _windup_left <= 0.0 or span <= 0.0:
		return 0.0
	return clampf(1.0 - (_windup_left - _swing_lead) / span, 0.0, 1.0)


## How long the blade is drawn back for in this windup, before the swing's
## lead, seconds.
func coil_time() -> float:
	return maxf(_windup_total - _swing_lead, 0.0)


## True while a back strike is winding up or being shown.
func showing_back_strike() -> bool:
	return (_back_strike and _windup_left > 0.0) or (_back_shown and _swing_left > 0.0)


## True when `from` is outside the front `front_arc_deg` of `target`, the way
## it faces.
static func is_behind(target: Actor, from: Vector3, front_arc_deg: float) -> bool:
	var facing := target.get_aim_dir()
	facing.y = 0.0
	var to := from - target.global_position
	to.y = 0.0
	if facing.length() < 0.01 or to.length() < 0.01:
		return false
	return facing.normalized().angle_to(to.normalized()) > deg_to_rad(front_arc_deg) * 0.5


## Greybox poses. The blade is cocked to the attack's side for a windup, swept
## through on a strike, and held on the guarded side while blocking, so both
## fighters can read the direction.
func _animate(delta: float) -> void:
	# The shown swing's clock runs for every weapon, the bare hands too
	# (they have no model, but their clips are timed by it, `MeleeClips`).
	if _hitstop_left > 0.0:
		# A landed strike slows the swing for a moment, and never stops it.
		var pace := shown_pace()
		_hitstop_left -= delta
		delta *= pace
	var arc := swing_arc()
	if arc < 0.0:
		_swing_begun = false
	elif not _swing_begun:
		_begin_swing()
	if _swing_left > 0.0 and _windup_left <= 0.0:
		_swing_left -= delta
	if visual == null:
		return
	var pose := REST_POSE
	var roll := 0.0
	var offset := Vector3.ZERO
	var follow := 24.0
	if is_kicking():
		# A kick is the leg's: the weapon stays held as it rests (cocking
		# it like a swing's windup flung a carried hammer out behind).
		pass
	elif _slamming:
		pose = 1.3
	elif showing_back_strike():
		# A reverse grip, the point turned back past the hip, thrust back.
		pose = -2.6
		offset.z = 0.12 * maxf(arc, 0.0)
		follow = 40.0
	elif arc >= 0.0:
		# Swept across to the other side (a side swing), or chopped down:
		# faster into the hit, slower through the follow-through.
		var u := arc
		follow = 60.0
		var style := style_now()
		if style == "thrust":
			# Point first, straight out.
			pose = lerpf(THRUST_COCKED, THRUST_OUT, u)
			offset.z = lerpf(0.08, -0.05, u)
		elif style == "chop":
			# Down from over the shoulder, a side chop on a diagonal.
			var side := _side(attack_dir)
			pose = lerpf(CHOP_RAISED - 0.3, FOLLOW_THROUGH, u)
			roll = lerpf(side * 0.5, -side * 0.3, u) * WINDUP_ROLL
			offset.x = lerpf(-side, side, u) * SIDE_REACH * 0.5
		elif attack_dir == Dir.OVERHEAD:
			pose = lerpf(0.6, FOLLOW_THROUGH, u)
		else:
			var side := _side(attack_dir)
			pose = lerpf(SIDE_SWING_FROM, SIDE_SWING_TO, u)
			roll = lerpf(side, -side, u) * WINDUP_ROLL
			offset.x = lerpf(-side, side, u) * SIDE_REACH
	elif _windup_left > 0.0:
		# Cocked on the side the swing comes from, drawing further back as
		# the windup goes on.
		var coil := windup_coil()
		var style := style_now()
		if style == "thrust":
			# Drawn back, point toward the foe.
			pose = THRUST_COCKED
			offset.z = 0.08 + 0.04 * coil
		elif style == "chop":
			# Raised high behind the shoulder.
			pose = CHOP_RAISED + 0.15 * coil
			roll = _side(attack_dir) * WINDUP_ROLL * 0.5
			offset.x = -_side(attack_dir) * SIDE_REACH * 0.5
			offset.y = 0.1
		else:
			pose = (1.0 if _windup_kind == "heavy" else 0.7) + 0.15 * coil
			roll = _side(attack_dir) * WINDUP_ROLL * (1.0 + 0.1 * coil)
			offset.x = -_side(attack_dir) * SIDE_REACH
			if attack_dir == Dir.OVERHEAD:
				pose += 0.35
				offset.y = 0.12
	elif is_guard_shown():
		pose = GUARD_POSE
		if guard_dir == Dir.OVERHEAD:
			roll = 1.4
			offset = GUARD_OFFSET_OVERHEAD
		else:
			roll = _side(guard_dir) * 0.2
			offset = GUARD_OFFSET_LEFT if guard_dir == Dir.LEFT else GUARD_OFFSET_RIGHT
	elif _charge >= 0.0 or (_queued and _queued_held >= 0.0):
		# Drawing back while the button is held, toward the heavy's windup.
		var held := _charge if _charge >= 0.0 else _queued_held
		var t := clampf(held / maxf(hold_time, 0.01), 0.0, 1.0)
		pose = lerpf(REST_POSE, 0.6, t)
		roll = _side(swing_from(stance)) * WINDUP_ROLL * t
	elif recover_progress() >= 0.0:
		# Recovering: ease back from where the swing ended, so the wait
		# before the next attack can be seen.
		var t := smoothstep(0.0, 1.0, recover_progress())
		var style := style_now()
		if style == "thrust":
			pose = lerpf(THRUST_OUT, REST_POSE, t)
		elif style == "chop" or attack_dir == Dir.OVERHEAD:
			pose = lerpf(FOLLOW_THROUGH * 0.75, REST_POSE, t)
		else:
			var side := _side(attack_dir)
			pose = lerpf(SIDE_SWING_TO, REST_POSE, t)
			roll = -side * WINDUP_ROLL * (1.0 - t)
			offset.x = side * SIDE_REACH * (1.0 - t)
	var weight := 1.0 - exp(-follow * delta)
	var turn := visual.rotation
	turn.z = lerp_angle(turn.z, roll, weight)
	turn.x = lerp_angle(turn.x, pose, 1.0 - exp(-maxf(follow, 40.0) * delta))
	if turn != visual.rotation:
		visual.rotation = turn
	var at := visual.position.lerp(offset, weight)
	if at != visual.position:
		visual.position = at


## +1 for the actor's left, -1 for the right, 0 for overhead.
static func _side(dir: int) -> float:
	if dir == Dir.LEFT:
		return 1.0
	if dir == Dir.RIGHT:
		return -1.0
	return 0.0


func _other_actors() -> Array[Actor]:
	var out: Array[Actor] = []
	if not actor.is_inside_tree():
		return out
	for node in actor.get_tree().get_nodes_in_group("actors"):
		var other := node as Actor
		if other and other != actor and not other.is_dead and Raid.together(actor, other):
			out.append(other)
	return out
