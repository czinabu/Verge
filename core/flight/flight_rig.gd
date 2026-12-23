class_name FlightRig
extends Node
## One class covers every rig; the item's stats decide how it flies. Each rig
## has one job and one weakness (DESIGN.md section 5, Caleb's balance pass):
##   jetpack        - height and hover. `thrust_accel`: hold jump in the air
##                    to climb, hold aim to hover and cruise, Shift boosts.
##                    Heat-limited, steady aim, but loud and slow across the
##                    map, and clumsy under a roof (`indoor_mult`).
##   thruster boots - ground agility and stealth. Faster on foot
##                    (`ground_speed_mult`), kicks (`burst_velocity`) and air
##                    dashes paid from charges (`max_charges`), not heat, a
##                    graze window on every dash (`graze_window`), a short
##                    skim (`skim_time`), quiet on scans, low ceiling.
##   glide wings    - distance and speed. A launch, then `glide_speed` with
##                    dives; soaring spends glide stamina (`glide_heat`) that
##                    refills only on the ground, and a couple of boosts a
##                    flight (`max_charges`). No hover, poor aim, no use
##                    indoors.
## Each Mk tier adds about 15% to the rig's strength only.

## An air jump went off. Cosmetic: the model fires its nozzles for a moment.
signal burst_fired
## The rig's special was set off (`try_special`): its windup starts.
signal special_fired
## A late burn caught a fall just above the ground (`try_late_burn`).
signal late_burn_fired
## Boots kicked off as the ground turned up (`Actor._slope_kick`).
signal slope_kick_fired
## Boots swung round to fly back the way they came (`Actor._try_flip`).
signal flip_fired
## Boots kicked on from one wall to another (`Actor._wall_kick`).
signal wall_chain_fired
## Wings eased out of a dive in the window (`Actor._update_pull`).
signal clean_pull_fired
## Wings swung round at the top of a climb (`Actor._update_wingover`).
signal wingover_fired

## The jetpack's level flying speed (m/s), the default `fly_speed`.
const CRUISE_SPEED := 14.0
## How far past `max_heat` a burst or pulse may land (it then overheats).
const BURST_SLACK := 0.05
## Below its ceiling a rig's climb eases off over this many meters, so the
## climb comes to rest on the ceiling instead of hitting it.
const CEILING_EASE := 4.0
## A kick, pulse or launch that could lift you less than this (m/s) under the
## ceiling is refused rather than spent.
const MIN_LIFT := 3.0
## The glide speed `glide_accel` is tuned for (the Mk1 wings): a faster
## glide launches harder in step, so every tier bites in the same time.
const GLIDE_REFERENCE := 22.0

var item_id := ""
var display_name := "No rig"
## False until a rig item is equipped.
var enabled := false

## The rig's tier (Mk1, Mk2, ...). Each tier adds about 15% to the rig's
## own strength only (`ItemDB._rig_tier`).
var tier := 1
## The highest the rig can lift you, in meters over the world's ground (a
## roof under you does not count, so roof-hopping never stacks it): jets
## stop climbing there and a kick, pulse or launch tops out on it. It only
## limits lift; dropping off something higher is fine, and the rig still
## holds or glides you there. 0: no ceiling.
var ceiling := 0.0
## Set by the `Actor` every tick in the air: how high you are over the
## world's ground, and whether the world says where that is
## (`Actor.ground_level`). Where it does not, there is no ceiling.
var altitude := 0.0
var altitude_known := false

## The defaults are the free Mk1 jetpack; other rigs set what differs.
var thrust_accel := 36.0
var max_rise_speed := 8.0
var max_heat := 100.0
## Heat a second of hovering costs; climbing and boosting cost multiples of
## it (`climb_heat_mult`, `boost_heat_mult`).
var heat_per_sec := 12.5
var cool_per_sec := 25.0
var cool_delay := 0.5
## After overheating, thrust stays locked until heat falls below this.
var recover_heat := 35.0
## Upward speed from pressing jump in the air, and the heat each press costs.
## A press that would take heat past `max_heat` is refused, not fired.
var burst_velocity := 0.0
var burst_heat := 0.0
## Only one burst until you touch the ground again (wings: the launch).
var launch_once := false
## Wings: pressing jump while gliding gives this much upward speed, keeping
## your airspeed, for `pulse_heat`. Gliding cools at `glide_cool` a second
## with no delay, so one pulse every `pulse_heat / glide_cool` seconds holds
## a level flight and pulsing faster overheats.
var pulse_velocity := 0.0
var pulse_heat := 0.0
var glide_cool := 0.0
## While holding jump and falling: the fastest you sink, and how fast you fly.
## Zero means the rig cannot glide.
var glide_fall_speed := 0.0
var glide_speed := 0.0
var glide_accel := 22.0

## Jet flight, for rigs with thrust. Holding aim in the air lights the jets
## and they stay lit only while it is held (Caleb's call: no hover that stays
## on by itself): the rig holds you up, the move keys cruise you about at
## `fly_speed`, jump climbs and the descend key (held slide) coasts: the jets
## idle, you sink at `descend_speed` keeping your speed, and the rig cools at
## `coast_cool` a second. A sprint press in the air is a boost, no hover
## needed, and holding sprint keeps it going: you speed up head first toward
## `boost_speed` along the view's heading, laid out prone, climbing or
## sinking only on jump and descend (0: no boost). The keys fly every rig; the mouse only looks.
## Holding still costs `hover_heat_mult` of `heat_per_sec`, cruising
## `cruise_heat_mult`, climbing `climb_heat_mult` and boosting
## `boost_heat_mult` (Caleb's call: 1x, 1x, 1.5x; the climb trimmed to
## 1.3x so a cool Mk1 reaches its ceiling in one climb). The boost is the
## jetpack's travel and cruise (Caleb's call): `boost_heat_mult`, so a Mk1
## bar lasts about 45 s prone, paid for by no shooting from it (`Actor._wants_boost`); a climb
## in a boost costs the climb's heat.
## At cruise speed the heading turns at most `cruise_turn_rate` rad/s: a
## jetpack makes wide turns but stops dead. Landing or overheating puts the
## jets out.
var fly_speed := CRUISE_SPEED
var fly_accel := 24.0
var boost_speed := 0.0
var boost_accel := 16.0
## Out of a standstill or a hover the boost spools up harder, easing down to
## `boost_accel` as it nears `boost_speed`, so it pulls away at once and
## settles into the cruise without a lurch (the Shift press that starts it
## is not also an air dash).
var boost_launch_accel := 36.0
## In a boost the flight path comes round toward the view at most
## `boost_turn_rate` radians a second, keeping its speed, and while it is
## still swinging round it settles for `boost_turn_bleed` less speed (all of
## it with a radian or more left to turn), built back up out of the turn. A low rate is a wide, heavy arc (the jetpack, the
## straight-line rocket); a high one cuts round almost at once (the boots,
## the agile rig). Caleb's balance: the jetpack fastest straight with the
## widest turns, the boots a little slower with the best changes of
## direction.
var boost_turn_rate := 1.6
var boost_turn_bleed := 0.1
## Speed earned past `boost_speed` (a dive, a late burn, a jump off
## something fast) is kept (Caleb's call, "earned speed"): it fades at only
## `earned_drag` m/s a second, plus up to `earned_turn_drag` in a hard turn,
## up to `dive_speed`; anything faster still brakes to that at the boost's
## own rate. 0 drag: no earned speed, a boost brakes straight to its own.
var earned_drag := 0.0
var earned_turn_drag := 6.0
## The dive burn: descend held in a boost tips it into a head-first dive,
## sinking at up to `dive_sink` as gravity takes it (never faster), and
## speeding up toward `dive_speed` at `dive_accel` in step with how fast it
## falls. It makes no heat: height is what it costs. 0: descend in a boost only sinks at `descend_speed`.
var dive_speed := 0.0
var dive_sink := 18.0
var dive_accel := 9.0
## The late burn: jump pressed while falling at `late_burn_min_fall` m/s or
## more, with `late_burn_window` s or less left before the ground, catches the fall
## for `late_burn_heat`. On the move it throws you back up at
## `late_burn_keep` of the speed you fell at (`late_burn_rise` at most, so
## never higher than you fell from) and on by `late_burn_push` m/s, up to
## `dive_speed`; with no move key it sets you down softly. Pressed sooner it
## is an ordinary climb. 0 rise: no late burn.
var late_burn_rise := 0.0
var late_burn_keep := 0.9
var late_burn_push := 4.0
var late_burn_min_fall := 9.0
var late_burn_window := 0.4
var late_burn_heat := 2.5
## The boots' techniques (DESIGN.md "Techniques"). Slope skate: skating
## downhill builds earned speed up to `slope_speed`, `slope_pull` m/s² for
## each meter dropped per meter flown, and a climb takes earned speed back
## the same way, never the skate's own. 0 speed: slopes do nothing.
var slope_speed := 0.0
var slope_pull := 22.0
## The slope kick: a kick in the first `slope_kick_window` s after a
## downhill steeper than `slope_least` levels out or turns up is free,
## gives a charge back, adds
## `slope_kick_push` m/s the way you go (up to `slope_speed`), and nothing
## of your speed fades until you are down again. Any other kick is the
## ordinary one.
var slope_least := 0.08
var slope_kick_window := 0.45
var slope_kick_push := 4.0
## Wall chain: a kick off a wall facing another way than the last one is
## allowed again in the same flight, and adds this along your way (m/s, up
## to `slope_speed`). 0: one wall kick a flight.
var wall_chain_push := 0.0
## Flip turn: the dash with back held, cruising at `flip_least` m/s or
## more, swings the boots ahead and sends you back the way you came at
## `flip_keep` of your speed over `flip_time` s, for one charge. The heading
## then holds for `flip_hold` s, or until the view has come round to it.
## 0 keep: an ordinary dash back.
var flip_keep := 0.0
var flip_least := 12.0
var flip_time := 0.3
var flip_hold := 0.9
## Rhythm: a dash pressed less than `rhythm_rest` s after the last press
## gives less speed, down to `rhythm_least` of it, and a kick less of what
## takes it past the rig's cruise (`kick_push`). A press that comes to
## nothing counts too, so mashing keeps it weak. A kick's lift, and its push
## up to the cruise, are always whole. 0 rest: every press gives all of it.
var rhythm_rest := 0.0
var rhythm_least := 0.4
var descend_speed := 6.0
## How fast the jets bring your climb or sink to what you ask for, in m/s².
var hover_accel := 30.0
var hover_heat_mult := 1.0
var cruise_heat_mult := 1.0
var climb_heat_mult := 1.3
var boost_heat_mult := 0.7
var coast_cool := 25.0
var cruise_turn_rate := 1.2
## A jetpack carries heavy loads: it builds only part of a heavy load's
## extra heat (`CarryLoad.heat_mult`).
var heavy_lift := false
## The wearer's load scales every bit of heat the rig builds (`CarryLoad`,
## set by `Actor.refresh_carry`): over 1 when heavy, under when light.
var load_heat := 1.0
## Gliding is flown like a wing. The heading turns toward where you steer at
## up to `glide_turn_rate` (radians a second) instead of sliding sideways.
## Speed is energy: W dives (up to `glide_dive_gain` faster,
## sinking up to `glide_dive_fall`, gaining `glide_dive_accel` m/s²), and
## S held trades speed for height until you are down to the stall speed
## (`glide_stall` of `glide_speed`); each meter climbed costs speed
## (`glide_climb_cost`: about gravity's own, so a swoop gives back the
## height a dive spent, and the speed a boost bought, but never more;
## Caleb's call, so the wings climb out of a dive and a boost).
## Below glide speed you only pick speed back up slowly (`glide_recover`).
var glide_turn_rate := 1.6
var glide_dive_gain := 0.6
var glide_dive_fall := 10.0
var glide_dive_accel := 5.0
var glide_drag := 2.0
var glide_stall := 0.6
var glide_climb_cost := 10.0
## A pull-up rising faster than would carry it to the glide's high point
## (`Actor._glide_high`) is slowed at this many g, so a swoop never tops
## where its dive began.
var glide_climb_over := 3.0
## The wings' airbrake (S held in a glide, Caleb's call): how fast it bleeds
## airspeed (m/s a second), never under the stall speed.
var glide_brake := 9.0
var glide_recover := 6.0
var glide_lift_accel := 36.0
## How hard the wings catch a fall or a dive back to the glide's own sink, in
## m/s². It is never instant: a snap in one tick reads as a hitch.
var glide_catch_accel := 30.0
## How fast the bank rolls in and out on the strafe keys, per second: full
## bank after 1 / `glide_bank_rate` seconds. A tap only nudges the heading.
var glide_bank_rate := 8.0
## Forward held with no strafe key turns the glide onto the view's heading:
## full bank while it is off by this many radians or more, easing to level
## as it comes round, so it settles on the view without swinging past.
var glide_align_angle := 0.5
## Flying like a wing (see `Actor._glide_velocity`): speed lost a second in
## a full bank, how much more a pull tightens a banked turn, how much faster
## a full bank sinks (1: twice as fast), how much of a pull's climb a full
## bank turns into turning instead, and how well stalled wings still turn.
var glide_turn_drag := 3.0
var glide_pull_turn := 0.6
var glide_bank_sink := 1.0
var glide_bank_lift_loss := 0.7
var stall_authority := 0.3
## Stalled, the nose drops and the fall gives back this much speed a second.
var stall_recover := 8.0
## Below the stall speed a glide sinks this fast (0: just the glide sink).
var stall_sink := 0.0
## The wings' techniques (DESIGN.md "Techniques"). Deep stoop: forward held
## past `stoop_delay` s tucks the wings in over `stoop_time` s and the dive
## steepens from `glide_dive_fall` to `stoop_fall` m/s down, `stoop_speed`
## at most along its line, what the fall gains taken off the speed ahead at
## `stoop_bend` m/s². 0 fall: a dive never deepens.
var stoop_fall := 0.0
var stoop_delay := 0.45
var stoop_time := 0.8
var stoop_speed := 34.0
var stoop_bend := 16.0
## The pull-out: let go of forward falling at `pull_least_fall` m/s or more
## and the wings open, turning the fall into speed ahead (at most
## `pull_bend` m/s²) and keeping `pull_keep` of the dive's speed. Back first
## pressed `pull_from` to `pull_until` s after letting go is a clean one and
## keeps `pull_clean_keep`; sooner, later or never is the ordinary one.
var pull_least_fall := 8.0
var pull_from := 0.12
var pull_until := 0.45
var pull_keep := 0.85
var pull_clean_keep := 0.95
var pull_bend := 40.0
## The share of a dive's height a swoop may climb back, after an ordinary
## pull-out and after a clean one. Under 1, a chain of dives and swoops
## comes down in the end. 1: a swoop gives all of it back.
var swoop_keep := 1.0
var swoop_clean_keep := 1.0
## Skimming: gliding within `hug_reach` m of the ground, a roof or a wall at
## `hug_least` of the glide's speed or more, the boost tank gains `hug_fuel`
## more a second and a dive's speed fades at only `hug_drag` of `glide_drag`,
## for `hug_time` s a dive (so boosts alone never hold a speed the bikes
## cannot match); over ground or a roof the glide sinks at `hug_sink` of its
## rate.
## 0 reach: none.
var hug_reach := 0.0
var hug_least := 0.8
var hug_drag := 0.6
var hug_time := 5.0
var hug_sink := 0.35
var hug_fuel := 0.0
## Wingover: pulled up after climbing for `wingover_climb` s or more, slowed
## to `wingover_most` of the glide's speed or for `wingover_top` s where the
## climb tops out, a press of a strafe key swings the wings round that way in
## `wingover_time` s to face back, at `wingover_keep` of the speed and
## `wingover_exit` of the glide's at least, the nose dropping at
## `wingover_sink` m/s. The new heading then holds `wingover_hold` s, or
## until the view has come round to it. 0 time: none.
var wingover_time := 0.0
var wingover_climb := 0.4
var wingover_most := 0.82
var wingover_top := 0.7
var wingover_keep := 0.9
var wingover_exit := 0.8
var wingover_sink := 5.0
var wingover_hold := 0.9
## Wings: only a sidearm fires while they are spread, and a main gun only
## `glide_stow_time` after they fold.
var glide_sidearm_only := false
var glide_stow_time := 0.35
## Wings: touching down at least this fast turns into a slide that keeps the
## speed (0: off).
var slide_landing_speed := 0.0
## Sideways speed an air jump adds along the move keys (thruster boots).
var burst_push := 0.0
## Boots: holding jump in the air skims at this speed (0: no skim), holding
## your height (a kick still carries you up first; descend sinks). The heat
## depends on the height over the ground or roof below: under `skim_low`
## meters the boots cool at `skim_cool` a second, up to `skim_high` they
## cost `skim_mid_heat`, and above it `skim_high_heat`. You stop dead when
## you let go of the move keys (`skim_accel`). Boots only ever cool near a
## surface (`aloft`): a set of kicks tops a rooftop, and the roof under your
## feet is where they cool again.
var skim_speed := 0.0
var skim_accel := 40.0
var skim_hold_accel := 30.0
var skim_low := 6.0
var skim_high := 12.0
var skim_cool := 5.0
var skim_mid_heat := 8.0
var skim_high_heat := 20.0
## How far down the boots look for a surface.
var skim_probe := 30.0
## Every rig cruises on held sprint in the air (Caleb's call: each rig has
## its own sustained forward flight). A jetpack's is its boost
## (`boost_speed`, `boost_heat_mult`). Boots skate: held sprint within
## `skate_reach` meters of a surface flies you `skate_height` over it at
## `skate_speed`, carving after the view at `skate_turn_rate`, building
## `skate_heat` a second (Caleb's call: every rig has a fair limit, so a
## Mk1 skates about 20 s from cold and then drops off it, overheated, until
## the heat is back under `recover_heat`; it cools on the ground)
## (a kick hops you off it and you skate again once you are back down in
## reach). 0 speed: no skate.
var skate_speed := 0.0
var skate_heat := 0.0
var skate_accel := 14.0
var skate_height := 1.6
var skate_reach := 4.0
var skate_turn_rate := 3.2
## How fast the boots chase the skate height (m/s at most, up and down).
var skate_lift := 6.0
## Wings soar: held sprint in a glide keeps the wings at `glide_speed`
## (thrust making up what drag, turns and climbs cost, at `soar_accel`) and
## level instead of sinking, on glide stamina; pulling up climbs at up to
## `soar_climb` m/s. 0 accel: no soar.
var soar_accel := 0.0
var soar_climb := 4.0
## Boots' wall kick (Caleb's call, the style pass): jump in the air beside a
## wall kicks up at `wall_kick` m/s and away from it at `wall_kick_push`,
## free, once a time in the air (`Actor._wall_kick`). 0 for none.
var wall_kick := 0.0
var wall_kick_push := 0.0
## How far away bots hear this rig at work (`noise`, `BotBrain.noise_of`),
## in meters: the jetpack loud, the wings a rush of air, boots quiet.
var noise_range := 0.0
## Every rig: pressing sprint in the air dashes the way the move keys point
## (forward with none held). The dash adds `air_dash_speed` that way on top
## of how the rig is flying for `air_dash_time`, then takes it back off, so
## a glide or a cruise carries on as before. It costs `air_dash_heat` and
## waits `air_dash_cooldown` before the next (0 speed: no dash). The
## defaults are the jetpacks'; boots dash furthest (their edge), wings
## shortest but cheapest. Holding sprint on after a jetpack's forward dash
## keeps boosting (`boost_speed`).
var air_dash_speed := 16.0
var air_dash_time := 0.25
var air_dash_heat := 15.0
var air_dash_cooldown := 0.7
## Wings: Shift or a press of W in a glide is a boost instead of a dash.
## It thrusts you the way you face, adding `glide_boost` m/s of airspeed
## that the glide keeps and bleeds off at `glide_drag`, or, the nose pulled
## well up, climbs at `glide_boost_climb` m/s, keeping the airspeed. Either costs
## `glide_boost_heat` (0 boost: the ordinary dash).
var glide_boost := 0.0
var glide_boost_climb := 0.0
var glide_boost_heat := 0.0
## Wings: the boost runs on a fuel tank (`fuel_max` seconds of thrust, Caleb's
## call) instead of counted boosts. Shift held in a glide thrusts as long as
## there is fuel, a full tank adding `glide_boost` m/s in all. The tank
## refills at `fuel_regen` a second whenever it is not being burned, in the
## air too; run it dry and nothing refills for `fuel_empty_delay` seconds
## first. 0 `fuel_max`: no tank (the rig's boosts are charges or heat).
var fuel_max := 0.0
var fuel_regen := 0.2
var fuel_empty_delay := 4.0

## Rigs that run on charges instead of heat (the boots' kicks and dashes,
## the wings' boosts): each spends one charge, and one comes back every
## `charge_time` seconds, only on the ground with `charge_on_ground`. A
## launch-once launch is free. 0: everything costs heat.
var max_charges := 0
var charge_time := 1.5
var charge_on_ground := false
## Boots: how long a skim holds you up per time in the air, refilled on
## landing (0: no limit, only heat).
var skim_time := 0.0
## Wings: glide stamina, as heat a second of soaring builds (a plain glide
## is free, Caleb's call: it sinks, so height is its fuel). With
## `ground_cool_only` it comes back only on the ground.
var glide_heat := 0.0
var ground_cool_only := false
## On foot with the rig worn: walk, sprint and slide speed scale.
var ground_speed_mult := 1.0
## How much the air spoils aim while the rig flies its own way (jets lit
## and not boosting, a boots dash, a glide), against 1 for a plain fall.
## See `Actor.air_aim`.
var flight_aim := 1.0
## The share of fall damage taken on landing (`Actor.fall_safe_speed`).
## Landing out of a glide takes none whatever the rig.
var fall_damage_mult := 1.0
## Boots: every dash opens a window this long where rounds only graze,
## doing `graze_mult` of their damage (0: no window).
var graze_window := 0.0
var graze_mult := 0.25
## How far a thermal visor or a Seeker scan picks up whoever wears the rig,
## in meters (0: the visor's own reach). Loud, bright rigs carry further.
var scan_range := 0.0
## Under a roof (`indoors`): the share of flying speed and climb left. 1
## works fully, 0 cannot fly at all (wings cannot open).
var indoor_mult := 1.0
## Wings: a hover held by hard flaps (DESIGN.md "Hero flight"). With it the
## rig's thrust works only in a hover (aim held), never a climb on Space
## from a fall, which is the glide's; Space climbs inside the hover.
var flap_hover := false
## Under a roof, the share of a hover's climb and drift left (below 0:
## `indoor_mult`, as for everything else). Wings flap a hover indoors
## though they cannot glide there.
var indoor_hover := -1.0
## The air spread in a hover, against 1 for a plain fall (below 0:
## `flight_aim`, the rig's own; see `Actor.air_aim`).
var hover_aim := -1.0
## How hard a storm's gusts push this rig in the air (`Weather.gust_at`):
## wings catch the wind worst, boots barely.
var gust_mult := 0.6
## The rig's special (DESIGN.md "Hero flight", Caleb's call: movement that
## fights, never a weapon), fired on its own key
## (`ActorCommand.rig_special_pressed`). `special` picks it, "" for none:
##   "lunge" - boots' afterburner lunge: after a crouch of `special_windup`
##             s, `special_distance` m any way in `special_time` s (the move
##             keys' way, or where you look with none held), a dodge window
##             on the way, and whoever it runs into is shoved
##             (`special_shove` m/s) and staggered (`special_stagger` s)
##             through `Combat.deal`, for no damage; a guard blocks it and a
##             parry staggers the one lunging (`Actor._rig_special`).
##   "dive"  - wings' power dive, only in the air: the wings fold for
##             `special_windup` s (their shriek is the tell), then drop down
##             the aim's line, speeding up to `special_speed` m/s at
##             `special_accel`, for up to `special_time` s. Striking the
##             ground knocks down everyone within `special_radius` m for
##             `special_stagger` s, for no damage; Space held pulls out
##             into a glide that swoops up on the speed (`Actor._dive_step`).
##   "burn"  - jetpack's hard burn: after a flare of `special_windup` s, a
##             rocket burst `special_distance` m in `special_time` s, the
##             way the move keys point or straight up with none (no higher
##             than the ceiling). Whoever is right under you as it lights
##             (`special_radius` across) is knocked back and staggered, for
##             no damage (`Actor._burn_blast`). It takes `special_heat`.
## Each waits `special_cooldown` s before the next and costs `special_heat`.
var special := ""
var special_cooldown := 12.0
var special_windup := 0.15
var special_distance := 10.0
var special_time := 0.35
var special_shove := 9.0
var special_stagger := 0.6
var special_heat := 0.0
var special_speed := 34.0
var special_accel := 40.0
var special_radius := 3.5
## Seconds before the special can go again (0: ready).
var special_wait := 0.0

var heat := 0.0
var overheated := false
## Charges left (see `max_charges`), and the skim time left this flight.
var charges := 0
## The boost tank, in seconds of thrust (see `fuel_max`).
var fuel := 0.0
var _fuel_lock := 0.0
var _fuel_burning := false
var skim_left := 0.0
## A roof is close overhead (the `Actor` sets it every tick in the air).
var indoors := false
var _charge_wait := 0.0
## An artifact's Overclock Core is running: flying makes no heat.
var heat_free := false
## Riding an updraft (`WorldDef.updraft_at`; the `Actor` sets it every
## tick): the rising air holds wings up, so gliding spends no stamina.
var in_updraft := false
## Seconds left with the rig shut off by an artifact's Static Bloom. While
## jammed it does nothing at all: no thrust, no glide, no skim, no dash.
var jam_left := 0.0
var is_thrusting := false
var is_gliding := false
## The jets are lit and holding you up (see `fly_speed`).
var is_hovering := false
## Flying head first at boost speed.
var is_boosting := false
## Wings burning fuel this tick (see `fuel_max`).
var is_boosting_fuel := false
## Jets idle, sinking and cooling (see `coast_cool`).
var is_coasting := false
## Boots skimming (holding jump in the air).
var is_skimming := false
## Boots skating: the cruise low over the ground (`skate_speed`).
var is_skating := false
## Wings soaring: the cruise, level at glide speed (`soar_accel`).
var is_soaring := false
## Wings skimming something close (`hug_reach`; the `Actor` sets it).
var is_hugging := false
## Wings diving or swooping away from everything (the `Actor` sets it): the
## boost tank waits, so it fills in level flight, skimming, in rising air or
## on the ground, and boosts alone never keep a chain of swoops going.
var is_swooping := false
## Boots: the height over the surface below while skimming, in meters.
var skim_height := 0.0
## Boots in the air at `skim_low` or more over the surface below: they do not
## cool there (the `Actor` sets it every tick).
var aloft := false
## The launch of a `launch_once` rig has been used this time in the air.
var launched := false
var _since_thrust := 0.0


## Advances the rig one tick and returns the upward acceleration it provides.
## `heat_mult` scales the heat this tick costs (hovering costs less).
func tick(wants_thrust: bool, delta: float, heat_mult := 1.0) -> float:
	is_thrusting = working() and wants_thrust and not overheated and thrust_accel > 0.0
	if is_thrusting:
		_since_thrust = 0.0
		heat += _heat(heat_per_sec * heat_mult * delta)
		if heat >= max_heat:
			heat = max_heat
			overheated = true
			is_hovering = false
			is_boosting = false
		return thrust_accel
	_since_thrust += delta
	if is_skating and skate_heat > 0.0:
		_since_thrust = 0.0
		heat += _heat(skate_heat * delta)
		if heat >= max_heat:
			heat = max_heat
			overheated = true
			is_skating = false
		return 0.0
	if is_gliding and not in_updraft and (glide_cool > 0.0 or glide_heat > 0.0):
		# A plain glide is free (Caleb's call): it always sinks, so height is
		# its fuel. Only the soar, flown level or climbing on the wings'
		# thrust, spends glide stamina.
		heat = maxf(0.0, heat + ((_heat(glide_heat) if is_soaring else 0.0) - glide_cool) * delta)
		if heat >= max_heat:
			heat = max_heat
			overheated = true
			is_gliding = false
	elif _since_thrust >= cool_delay and not aloft:
		heat = maxf(0.0, heat - cool_per_sec * delta)
	_recover()
	return 0.0


## Jets idle while lit: no thrust, and the rig cools at `coast_cool`.
func coast(delta: float) -> void:
	is_thrusting = false
	heat = maxf(0.0, heat - coast_cool * delta)
	_recover()


## Boots skimming at `height` over the surface below: cools low down,
## heats up higher (see `skim_speed`).
func skim(delta: float, height: float) -> void:
	is_thrusting = false
	skim_height = height
	skim_left = maxf(0.0, skim_left - delta)
	if height < skim_low:
		heat = maxf(0.0, heat - skim_cool * delta)
		_recover()
		return
	_since_thrust = 0.0
	heat += _heat((skim_mid_heat if height < skim_high else skim_high_heat) * delta)
	if heat >= max_heat:
		heat = max_heat
		overheated = true
		is_skimming = false


## Which band a skim is in: 0 cool (low), 1 warm, 2 burning.
func skim_band() -> int:
	return 0 if skim_height < skim_low else (1 if skim_height < skim_high else 2)


## How far away this rig is heard right now: its `noise_range` while it
## works (jets lit, a glide, a skate or skim, a kick's burst), else 0.
func noise() -> float:
	if not enabled:
		return 0.0
	if is_thrusting or is_hovering or is_boosting or is_gliding or is_skating or is_skimming:
		return noise_range
	return 0.0


func can_skate() -> bool:
	return working() and skate_speed > 0.0


func can_soar() -> bool:
	return working() and soar_accel > 0.0


func can_skim() -> bool:
	return working() and skim_speed > 0.0


## True if a skim may start or go on: boots with skim time left.
func skim_ready() -> bool:
	return can_skim() and not overheated and (skim_time <= 0.0 or skim_left > 0.0)


## Every tick: a rig on charges refills them (only on the ground with
## `charge_on_ground`), and landing refills the skim.
func refill(delta: float, on_floor: bool) -> void:
	special_wait = maxf(0.0, special_wait - delta)
	if on_floor:
		skim_left = skim_time
	_refuel(delta)
	if max_charges <= 0 or charges >= max_charges:
		_charge_wait = 0.0
		return
	if charge_on_ground and not on_floor:
		return
	_charge_wait += delta
	while _charge_wait >= charge_time and charges < max_charges:
		_charge_wait -= charge_time
		charges += 1


func _refuel(delta: float) -> void:
	var burning := _fuel_burning
	_fuel_burning = false
	if fuel_max <= 0.0 or burning or is_swooping:
		return
	if _fuel_lock > 0.0:
		_fuel_lock = maxf(0.0, _fuel_lock - delta)
		return
	fuel = minf(fuel_max, fuel + (fuel_regen + (hug_fuel if is_hugging else 0.0)) * delta)


## Wings: burns `delta` seconds of fuel for thrust. Returns the share of
## `delta` that was powered (0 with an empty tank or a locked one). A tank
## run dry locks the refill for `fuel_empty_delay`.
func burn_fuel(delta: float) -> float:
	if fuel_max <= 0.0 or fuel <= 0.0 or not working() or overheated:
		return 0.0
	var used := minf(fuel, delta)
	fuel -= used
	_fuel_burning = true
	if fuel <= 0.0:
		fuel = 0.0
		_fuel_lock = fuel_empty_delay
	return used / maxf(delta, 0.0001)


## The thrust a burn gives, in m/s a second of fuel.
func fuel_thrust() -> float:
	return glide_boost / maxf(fuel_max, 0.01)


## Full charges and skim, as a rig is put on.
func fill() -> void:
	fuel = fuel_max
	_fuel_lock = 0.0
	charges = max_charges
	special_wait = 0.0
	skim_left = skim_time
	_charge_wait = 0.0


## The share of flying speed and climb left here (see `indoor_mult`).
func indoor_factor() -> float:
	return indoor_mult if indoors else 1.0


## The share of a hover's climb and drift left here (see `indoor_hover`).
func hover_factor() -> float:
	return (indoor_hover if indoor_hover >= 0.0 else indoor_mult) if indoors else 1.0


## Pays for a kick, dash or boost: a charge on a rig that runs on them,
## else `cost` heat (see `_spend`).
func _pay(cost: float) -> bool:
	if max_charges <= 0:
		return _spend(cost)
	if charges <= 0:
		return false
	charges -= 1
	return true


## A dash in the air. True if it goes off (and takes its heat).
## `cost` overrides the dash's heat (a wing boost); below zero it is
## `air_dash_heat`.
func try_air_dash(cost := -1.0) -> bool:
	if not working() or overheated or air_dash_speed <= 0.0 or indoor_factor() <= 0.0:
		return false
	if not _pay(air_dash_heat if cost < 0.0 else cost):
		return false
	burst_fired.emit()
	return true


## True if the special is there and ready: worn, working, not overheated,
## off its cooldown, and with room to fly where the rig is (`indoor_factor`).
func special_ready() -> bool:
	return special != "" and working() and not overheated and special_wait <= 0.0 and indoor_factor() > 0.0


## Starts the special's cooldown and pays its heat. True if it goes off.
func try_special() -> bool:
	if not special_ready():
		return false
	if special_heat > 0.0 and not _spend(special_heat):
		return false
	special_wait = special_cooldown
	special_fired.emit()
	return true


## True if a late burn could catch a fall of `fall` m/s with `height` m
## left under the feet (see `late_burn_rise`).
func late_burn_open(fall: float, height: float) -> bool:
	return late_burn_rise > 0.0 and working() and not overheated \
			and fall >= late_burn_min_fall and height <= fall * late_burn_window


## The fastest earned speed that is kept (see `earned_drag`).
func earned_top() -> float:
	return maxf(boost_speed, maxf(dive_speed, slope_speed))


## How fresh a press is, 0 to 1, `since` seconds after the last one (see
## `rhythm_rest`).
func rhythm(since: float) -> float:
	return clampf(since / rhythm_rest, 0.0, 1.0) if rhythm_rest > 0.0 else 1.0


## The share of a dash's speed pressed `since` seconds after the last press.
func dash_share(since: float) -> float:
	return lerpf(rhythm_least, 1.0, rhythm(since))


## A kick's push along for a body already going `along` m/s its way. What
## takes it past the rig's own cruise is earned, so only a fresh press gets
## that part, and never past `earned_top`.
func kick_push(along: float, since: float) -> float:
	var push := burst_push * clampf(1.0 - along / (burst_push * 2.0), 0.0, 1.0)
	if earned_drag <= 0.0:
		return push
	var plain := clampf(boost_speed - along, 0.0, push)
	return plain + clampf((push - plain) * rhythm(since), 0.0, maxf(0.0, earned_top() - along - plain))


## Pays for a late burn. True if it goes off.
func try_late_burn() -> bool:
	if not _spend(late_burn_heat):
		return false
	late_burn_fired.emit()
	return true


## The special's name for the HUD and the takeoff hint ("" for none).
func special_name() -> String:
	match special:
		"lunge":
			return "Afterburner lunge"
		"dive":
			return "Power dive"
		"burn":
			return "Hard burn"
	return ""


func _recover() -> void:
	if overheated and heat <= recover_heat:
		overheated = false


## An air jump. Returns the upward speed to set, or zero if the rig has no
## burst, is overheated or is too close under its ceiling (`cap`, from
## `lift_cap`: the speed is cut so the jump tops out on the ceiling).
func try_burst(cap := INF) -> float:
	if not working() or overheated or burst_velocity <= 0.0 or (launch_once and launched) \
			or maxf(indoor_factor(), hover_factor() if flap_hover else 0.0) <= 0.0:
		return 0.0
	if minf(cap, burst_velocity) < MIN_LIFT or not (_spend(burst_heat) if launch_once else _pay(burst_heat)):
		return 0.0
	launched = true
	burst_fired.emit()
	return minf(burst_velocity, cap)


## A wing pulse while gliding. Returns the upward speed to set, or zero;
## `cap` limits it under the ceiling like a burst.
func try_pulse(cap := INF) -> float:
	if not working() or overheated or pulse_velocity <= 0.0 or minf(cap, pulse_velocity) < MIN_LIFT:
		return 0.0
	if not _spend(pulse_heat):
		return 0.0
	burst_fired.emit()
	return minf(pulse_velocity, cap)


## Takes `cost` heat if it fits under the limit, with a little slack
## (`BURST_SLACK` of the limit) so the last burst of a set can go off and
## overheat the rig. One that would go further is refused.
func _spend(cost: float) -> bool:
	if heat + cost > max_heat * (1.0 + BURST_SLACK):
		return false
	_since_thrust = 0.0
	heat += _heat(cost)
	if heat >= max_heat:
		heat = max_heat
		overheated = true
	return true


## True if a rig is worn and not shut off (`jam`).
func working() -> bool:
	return enabled and jam_left <= 0.0


## Shuts the rig off for `seconds` (an artifact's Static Bloom): whatever it
## was doing stops, and you drop.
func jam(seconds: float) -> void:
	if not enabled:
		return
	jam_left = maxf(jam_left, seconds)
	is_thrusting = false
	is_hovering = false
	is_boosting = false
	is_gliding = false
	is_skimming = false
	is_skating = false
	is_soaring = false


## Overheats the rig at once (an Overclock Core burning out).
func lock_up() -> void:
	if not enabled:
		return
	heat = max_heat
	overheated = true
	is_hovering = false
	is_boosting = false
	is_skimming = false
	is_skating = false
	is_soaring = false


## Heat that `amount` really adds: none while overclocked, and scaled by
## what the wearer carries (`load_heat`) otherwise.
func _heat(amount: float) -> float:
	return 0.0 if heat_free else amount * load_heat


## True if the rig can hold you up and fly you about (it has thrust).
## True for thruster boots (kicks on charges, no wings), and for a
## jetpack: the two thrust rigs, told apart for how they look and sound.
func is_boots() -> bool:
	return working() and max_charges > 0 and glide_fall_speed <= 0.0


func is_jetpack() -> bool:
	return working() and thrust_accel > 0.0 and not is_boots() and glide_fall_speed <= 0.0


func can_hover() -> bool:
	return working() and thrust_accel > 0.0


## True if the wings can spread: worn, working, with glide stamina left
## and no roof overhead that stops them.
func can_glide() -> bool:
	return working() and glide_fall_speed > 0.0 and not overheated and indoor_factor() > 0.0


## The rig's controls in one short line, put on the watch as you take off
## (Caleb's ask: each rig flies differently, so it says how).
func takeoff_hint() -> String:
	if not enabled:
		return ""
	if glide_fall_speed > 0.0:
		return "%s: hold Space to fly the wings (let go folds them), W dives, S climbs, Shift boosts, C airbrakes, hold Shift to soar%s" \
				% [display_name, (", right mouse hovers on flaps" if flap_hover else "") + (", Ctrl power dives" if special == "dive" else "")]
	if is_boots():
		return "%s: Space in the air kicks, hold Space to climb, right mouse hovers, hold Shift to cruise (a skate near the ground)%s, Ctrl lunges" \
				% [display_name, ", skate downhill for speed and kick as the ground turns up, Alt + S flips you round" if slope_speed > 0.0 else ""]
	if thrust_accel > 0.0:
		return "%s: hold Space to climb, right mouse hovers, C coasts down, Shift boosts%s%s" \
				% [display_name, ", Shift + C dives for speed, Space just above the ground burns off the fall" if late_burn_rise > 0.0 else "", ", Ctrl hard burns" if special == "burn" else ""]
	return "%s: Space in the air kicks, hold Shift near the ground to skate, C sinks, S brakes" % display_name


## What the jump key does with this rig, for the HUD.
func controls_hint() -> String:
	if not enabled:
		return "Space jump"
	var parts: Array[String] = ["Space jump"]
	if flap_hover:
		parts.append("hold right mouse in the air to hover on flaps, Space climbing (indoors too)")
	elif thrust_accel > 0.0:
		parts.append("hold to climb, hold right mouse in the air to hover (C coasts down to cool%s)"
				% (", Shift in the air to boost%s" % (", with C to dive for speed" if dive_speed > 0.0 else "") if boost_speed > 0.0 else ""))
	if late_burn_rise > 0.0:
		parts.append("press just above the ground in a fast fall to burn it off (with a move key it throws you on, with none it lands you)")
	if burst_velocity > 0.0:
		parts.append(("press again in the air to launch" if launch_once else "press again in the air to kick")
				+ (" the way you move" if burst_push > 0.0 else ""))
	if slope_speed > 0.0:
		parts.append("skating downhill builds speed, a kick as the ground turns up is free and keeps it")
	if wall_chain_push > 0.0:
		parts.append("press beside one wall after another to chain kicks")
	if flip_keep > 0.0:
		parts.append("Alt with S held in a cruise flips you back the way you came")
	if can_skim():
		parts.append("hold in the air to skim a moment (C sinks)")
	if can_glide():
		parts.append("hold while falling to glide (let go folds the wings; W dives, S climbs, Shift boosts, C airbrakes%s)"
				% (", press again to pulse up" if pulse_velocity > 0.0 else ""))
	if boost_speed > 0.0 or skate_speed > 0.0 or soar_accel > 0.0:
		parts.append("hold Shift in the air to cruise" if skate_speed <= 0.0 and soar_accel <= 0.0
				else ("hold Shift near the ground to skate" if skate_speed > 0.0 else "hold Shift in a glide to soar level"))
	if special == "lunge":
		parts.append("Ctrl lunges the way you move or look (a shove, then %d s to wait)" % roundi(special_cooldown))
	elif special == "burn":
		parts.append("Ctrl is a hard burn, up or the way you move (knocks back whoever is under you; %d heat, then %d s to wait)"
				% [roundi(special_heat), roundi(special_cooldown)])
	elif special == "dive":
		parts.append("Ctrl in the air folds the wings into a power dive where you look (Space pulls out; landing knocks down those near, then %d s to wait)"
				% roundi(special_cooldown))
	if air_dash_speed > 0.0:
		parts.append("Alt dashes the way the move keys point in the air%s" % (" (gliding, Shift boosts ahead, with S held it climbs)" if can_glide() else ""))
	return ", ".join(parts)


## How much of a full climb the ceiling still allows, 0 to 1: 1 well under
## it, easing to 0 over the last `CEILING_EASE` meters.
func climb_room() -> float:
	if ceiling <= 0.0 or not altitude_known:
		return 1.0
	return clampf((ceiling - altitude) / CEILING_EASE, 0.0, 1.0)


## The most upward speed a kick, pulse or launch may give so that, under
## `gravity`, it tops out on the ceiling (INF with no ceiling).
func lift_cap(gravity: float) -> float:
	if ceiling <= 0.0 or not altitude_known:
		return INF
	return sqrt(2.0 * gravity * maxf(0.0, ceiling - altitude))


## True once the rig can lift you no higher.
func at_ceiling() -> bool:
	return climb_room() <= 0.0


func heat_fraction() -> float:
	return heat / max_heat
