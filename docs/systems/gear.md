# Gear: flight, ability chips, artifacts, helmets, armor and backpacks (storage rigs)

Rules for flight rigs and their thruster trails, ability chips, artifacts, visors and helmets, armor frames and paints, and backpacks. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- Ability chips (DESIGN.md section 4, "Gadgets") are data on the one
  `Ability` class (`core/abilities/ability.gd`), its `effect` stat picking
  "blink", "barrier" or "pulse". A press (G, `ActorCommand.ability_pressed`)
  charges the chip for its `windup` stat (Phase Step 0.12 s, Kinetic
  Barrier 0.15 s, Shock Pulse 0.3 s), then it fires: the tell others read,
  and the chip rests from the press, so a second press while it charges is
  not taken. A stagger or death while it charges calls it off
  (`called_off`) with a short rest (`called_off_rest`). The class only
  says what happened (`charging`, `activated`, `blinked`, `pulsed`,
  `shielded`, `recharged`), on every machine that simulates the actor;
  it never draws or plays anything itself.
- How a chip looks and sounds is `ChipView` (`core/visual/chip_view.gd`),
  view only, made by `ActorSkin` for a body wearing a chip and never on a
  headless server, the same body in first and third person: the port on
  the outside of the left forearm (`LowerArm.L`, near the watch) with the
  chip seated in it, whose symbol breathes in the chip's colour when it is
  ready, sits dim while it rests, flares while it charges and flashes as it
  fires; the wrist flicks up while it charges (`ActionPose.chip_flick`,
  through the watch's raise), turning the port to the eyes; Phase Step's
  afterimage (the body's one-piece shadow copy, `ActorSkin.shadow_copy`, on
  a frozen copy of its skeleton, `chip_ghost.gdshader`), streaks and
  landing ripple; Kinetic Barrier's hex shell (`chip_shell.glb`,
  `chip_shell.gdshader`: rings where struck, cracks as it wears, breaks at
  its end, kept faint seen from inside); Shock Pulse's rings, flash, dust
  and arcs to every body it reached. A shell learns of hits from
  `Ability.shielded` where hits are dealt and from `ShotFx.impact` on a
  client (`ChipView.struck`). Your own chip firing jolts your view
  (`PlayerController.chip_kick_deg`), and the visor's ability cell takes
  the chip's colour and reads CHG while it charges. Its sounds are
  `Sfx.CHIP_PIECES`. A body keeps its real self while a chip charges or a
  shell is up (`ChipView.busy`, `ActorSkin.can_go_far`); the port is drawn
  only within `port_range`, casts no shadow and lights only while charging.
  Models: `tools/blender/chips.py`; renders: `visual_check.tscn -- <dir>
  --chips-only` (Test Range).
- Artifacts (DESIGN.md section 6) are data too: items tagged "artifact" in
  the optional `artifact` loadout slot, run by the one `Artifact` class
  (`core/abilities/artifact.gd`, `Actor.artifact`) whose `effect` stat picks
  what it does ("rewind", "cloak", "overclock", "bloom"), with `charges` per
  outing (0 for no limit) and a `cooldown`. One per outing: `Loadout.equip`
  attunes the first and a second is only carried as loot. It is used from
  the watch (a click on the artifact icon, `PlayerController.is_on_artifact`)
  or by holding the chip key (G) past `PlayerController.artifact_hold`
  (`chip_key`: with an artifact ready a tap fires the chip as G is let go;
  with none ready G fires the chip as it goes down), through
  `ActorCommand.artifact_pressed`, so it is simulated from the command on
  every machine like an ability. A press first raises the relic for the
  item's `windup` stat (0.3 to 0.5 s), then it goes off; a stagger or death
  while it is raised calls it off (`called_off`) without spending a use,
  resting `called_off_rest`. Like `Ability`, the class only says what
  happened (`charging`, `used`, `called_off`, `rewound`, `bloomed`, `ended`,
  `recharged`) and never draws or plays anything. It is gear (`gear_items`),
  so it drops in the bag and goes home like the rest. Every effect must be
  seen or felt by the people it touches, and in the world, never on the
  screen. How it looks and sounds is `RelicView` (`core/visual/relic_view.gd`),
  view only, made by `ActorSkin` for a body with an artifact attuned and
  never on a headless server, the same body in first and third person: the
  relic (`assets/gear/relics`, `tools/blender/relics.py`; its moving parts
  are nodes named `hinge_`, `slide_` or `spin_` that it opens) rides on the
  left hip and is raised in the left hand, palm up, while it winds up and a
  moment after (`ActionPose.relic`, `WeaponArm.relic_from_eyes`), opening as
  it comes up; Time Rewind's ghost runs back along the trail with echoes
  (`ChipView.afterimage`) and its wearer's view ripples
  (`PlayerController.rewind_ripple_fov`, the camera only); Phase Cloak draws
  the whole body as a heat haze (`ActorSkin.cloak_material`, a screen read
  that flickers per piece when the body moves fast or is hit,
  `_cloak_flicker`); Overclock Core lights the rig blue and turns its flames
  blue (`ActorSkin.rig_flames`) and burns out in sparks and smoke; Static
  Bloom swells a dome to its reach, arcs to every rig it shut off and makes
  them spit sparks while they are dead. Its sounds are `Sfx.RELIC_PIECES`.
  A body keeps its real self while the relic is up or an overclock glows
  (`RelicView.busy`, `ActorSkin.can_go_far`); the relic casts no shadow and
  is drawn only within `relic_range`. Renders: `visual_check.tscn -- <dir>
  --relics-only` (Test Range). A cloak is read
  with `Actor.is_cloaked()` by bots, nameplates and the sign-out countdown.
  A jammed rig (`FlightRig.jam`, `working()`) and an overclocked one
  (`heat_free`, `lock_up`) are rig states, not new rig types. Artifacts
  drop from world events (`WorldDef.roll_artifact`, `warlord_artifact_chance`,
  `pod_artifact_chance`), the Heart Warden's vault and the Blade
  Tournament's weekly prize (`Arena.blade_prize_artifact`) and, most of all,
  the Spore Marsh (Caleb's call: its Grey Matriarch, pods, hollows, caps
  and den).
- Flight is simulated in `Actor` from the command, like a dash, so it
  predicts and replicates: jets lit only while aim is held in the air
  (`Actor._wants_hover`, Caleb's call: never a hover that stays on by
  itself; `FlightRig.is_hovering`, flown by `Actor._simulate_hover`; the
  server repeats it in each state as `ActorCommand.STATE_HOVERING`), a
  boost started by a sprint press in the air and held on sprint, no hover
  needed (`Actor._wants_boost`), that speeds you up along the look
  direction while the skin lays the body out prone as the speed builds, and a glide whose speed is energy
  (`Actor._glide_velocity`). Every rig cruises on held sprint in the air
  (Caleb's call, DESIGN.md "Cruising"): the jetpack's boost is its cruise;
  boots skate (`Actor._wants_skate`, `_skate_velocity`,
  `_simulate_skate`, `FlightRig.is_skating`: `skate_height` over whatever
  the ray finds below, within `skate_reach`, at `skate_speed`, building
  `skate_heat` a second (about 20 s on a Mk1, Caleb's call that every rig
  has a fair limit; overheated, the skate drops you until the heat is back
  under `recover_heat`, and it cools on the ground); a skate that touches down lifts straight off again, back brakes
  out); wings soar (`FlightRig.is_soaring`, `soar_accel`, `soar_climb`:
  held sprint keeps a glide going with jump let go, level at glide speed,
  on glide stamina; a plain glide spends none, Caleb's call "free glide,
  fuel for power", since it sinks and pays in height). All three are read from the command, so clients
  predict them like the rest. The skin poses the skate as a low jet
  skim, not the boots' flying pose (`ActorSkin.skate_style` "lean",
  Caleb's pick over the skater's stance: the legs straight and together
  trailing a little behind, the body leaned well forward and the off arm
  swept back, no strides; `_skate_tilt` leans it into the carve from the
  heading's swing; "skate" keeps the old skater, `skate_legs`), and keeps the glide and prone
  boost poses for the other two. Touching down out of a glide or a boost
  at speed is a run-out (`ActorSkin._run_out`): the body leans back
  against the skid (`run_out_lean`) with a shallow squat (`run_out_squat`)
  until it slows (at most `run_out_time`, and over at once when the player
  runs on with the stick at running speed, or the legs would freeze in
  the skid while the body runs), never pitched forward onto the ground, and the legs brace
  in a skid on the feet (`Locomotion.skid`, `_skid_pose`: the lead leg out
  ahead nearly straight, the trailing leg bent under, the back straightened),
  shown in place of the slide when a wings landing slides. Check by eye with
  `--flight-only` (run with `--fixed-fps 60`; it waits out each tick's step
  so a press on any tick lands; `wings_glide_side` and `jetpack_land_side`
  see the run-outs square from the side). Each rig has one job and one weakness
  (Caleb's balance pass, DESIGN.md section 5; the Mk1 numbers are
  `ItemDB.JETPACK_MK1`, `BOOTS_MK1` and `WINGS_MK1`, measured by
  `tests/rig_balance_tests.gd`): the jetpack is height and hover (8 s on a
  full bar, climbing 1.3x the heat, a 40 m ceiling, steady aim), its prone
  boost its cruise (Caleb's call: 22 m/s at 0.18x, about 45 s and 1 km a
  bar, a climb in it costs the climb's heat; the fastest rig in a straight
  line and the widest in a turn: a boost's flight path swings round toward
  the view at `boost_turn_rate`, settling for `boost_turn_bleed` less speed
  while it turns, `Actor._simulate_hover`, a strafe key veering it
  `Actor.boost_veer` off the view; the boots turn at 3.4 rad/s where the
  jetpack takes 1.0) paid for in the fight, not in heat: aim or
  the trigger held brings you upright into a hover (`Actor._wants_boost`,
  `_boost_flare`, the jets held while the trigger is) and a gun waits out
  `sprint_out_time` as out of a sprint, and free look (E) holds the boost's
  heading (`_boost_yaw`) like the wings'; it is loud and clumsy under a roof;
  the boots are the first rig rebuilt for hero flight (DESIGN.md "Hero
  flight"): the quickest rig, flying on the same thrust model as the
  jetpack (aim hovers, Space climbs to a 36 m ceiling, held Shift high up is
  a flat 19 m/s hero cruise, `boost_speed`, a little slower than the
  jetpack's but cutting round in a few metres, and within `skate_reach` of the
  ground the skate instead, `Actor._wants_boost`), with `max_charges` still
  paying for kicks and dashes, faster on foot (`ground_speed_mult`), no fall
  damage, steady aim and a graze window on every dash
  (`Actor.graze_left`, checked in `Actor.modify_incoming`); the boots and
  the jetpack are told apart for looks and sound by
  `FlightRig.is_boots` and `is_jetpack`, never by whether they hover.
  Each rig's special (`FlightRig.special`, its numbers `special_*`) fires
  on its own key, `rig_special` (Left Ctrl, or the mouse's forward thumb
  button), sent as `ActorCommand.rig_special_pressed`, and waits
  `special_cooldown`, the stat a higher tier shortens (never a harder
  hit). The boots' is the afterburner lunge (`Actor._rig_special`): a
  crouch of `special_windup` everyone sees (`special_windup_left`, which
  drives `Actor.crouch`; the skin tucks and the boots spool), then
  `special_distance` in `special_time` the way the keys point or the aim,
  through a dodge window (`evade_left`, `graze_left`). The first body it
  meets is hit on the authority (`_special_contact`, lag compensated)
  through `Combat.deal` as a "melee" hit of no damage, so a dodge lets it
  pass, a guard stops it and a parry staggers the lunger; otherwise they
  are shoved on and staggered, and the lunge stops on them, back at the
  speed it set off with. The wings' is the power dive, only in the air
  (`_dive_step`): the wings fold for `special_windup` with a shriek (the
  tell), then it drops down the aim's line (at least `dive_least_drop`
  down), speeding up to `special_speed` and turning after the aim;
  striking the ground (`_dive_landed`, `special_landed`) knocks down
  everyone within `special_radius` through `Combat.deal` as a "slam" of
  no damage, the diver landing as softly as out of a glide; Space held
  once under way pulls out into a glide on the speed, which swoops back up
  no higher than the dive began. The jetpack's is the hard burn: after a
  `special_windup` flare (the roar and flare are the tell) a rocket burst
  of `special_distance` in `special_time` the way the keys point, or
  straight up with none (`climb_room` keeps it under the ceiling), on
  `special_heat`; as it lights, whoever is right under the nozzles
  (`special_radius` across, `Actor.burn_reach` down) is knocked out from
  under it and staggered through `Combat.deal`, for no damage
  (`Actor._burn_blast`). A special moves first and never kills. The wings hover too
  (`FlightRig.flap_hover`): aim held in the air flaps a hover on the
  glide's stamina (`heat_per_sec`, about 6.5 s), Space climbing in it and
  never from a fall (that is the glide), at `hover_aim` spread with any
  gun (sidearm only is the glide's rule); under a roof, where they cannot
  glide, the hover keeps `indoor_hover` of its climb and drift
  (`FlightRig.hover_factor`), so the wings hover in the base. The skin
  keeps the wings folded in the pack and burns its launch jet to hold the
  hover, with a smaller roar than a jetpack's (`ActorSkin.wing_jet_db`;
  Caleb: "retract the wings and just use the jetpack portion"). The
  wings are distance and speed: a launch, a free glide that pays in
  height, a level soar on glide stamina (`glide_heat`, refilled on the
  ground only)
  and a small boost tank (2 s of thrust, refills when not burned, slowly after running dry), with only a slow climb in a soar, and in a glide
  poor aim, sidearm only and no use indoors. A rig's `scan_range` is how far scans and thermal pick
  its wearer up (`Visor.reach_to`), `indoor_mult` how well it flies with a
  roof overhead (`FlightRig.indoors`, probed by `Actor._measure_indoors`),
  `flight_aim` its air spread in its own flight (`Actor.air_aim`) and
  `fall_damage_mult` its share of fall damage (`Actor._hurt_by_fall`, out
  in a world only, through `Combat.deal`). Rigs come in tiers (Caleb's
  call): Mk1 to Mk3 of each, made with `ItemDB._rig_tier`, which scales
  only the stats in the rig's `ItemDB.RIG_STRENGTH` list by
  `RIG_TIER_STEP` (about 15% a tier, a charge a tier for boots): a tier
  improves the rig's strength, never its weakness, and the heat bar stays
  100. Each tier's strength includes something felt in the air, not only
  a longer bar (Caleb's ask): the jetpack's climb (`max_rise_speed`,
  `thrust_accel`), the boots' dash and sideways kick (`air_dash_speed`,
  `burst_push`), the wings' turn and climbing boost (`glide_turn_rate`,
  `glide_boost_climb`). Each tier also looks more advanced
  (`RigModel.tier_look`): a Mk1 field drab, a Mk2 darker with more plates
  and lit seams, a Mk3 near-black, layered again and lit all over in its
  rarity's colour; the extras stay inside the
  shapes the fit and rail checks measure. A rig's `ceiling` is measured
  from the world's ground, never a roof (`Actor.ground_level`: the map's
  `ground_height`, else its origin; the home base is its own ground),
  unless the world has that rig count from the floor its wearer last stood
  on (`WorldDef.rig_ceiling_from_floor`: the Basalt Rift's boots), and
  only limits lift: the climb eases
  off under it (`FlightRig.climb_room`) and a kick, launch or boost is cut
  to top out on it (`lift_cap`), or refused. A world's updrafts
  (`WorldDef.updraft_at`, the Basalt Rift's vents) carry a body up on top
  of whatever its rig does, past the ceiling (`Actor._ride_updraft`), and
  wings spend no glide stamina in one (`FlightRig.in_updraft`); see
  docs/systems/rift.md. Only Mk1 drops or
  is sold: Mk2 and up are crafted from blueprints (DESIGN.md section 10),
  so no loot table may list them.
  The keys fly every rig and the mouse only looks and aims
  (Caleb's call), with one exception: wings fly where you look, like a
  bird's (Caleb's call, so you never fly sideways to your view). They bank
  round onto the view's heading (`Actor.glide_steer`), the strafe keys roll
  a harder turn, and forward and back dive or pull up (`Actor.glide_trim`),
  never the view's pitch. Holding free look (E, `ActorCommand.free_look`,
  Caleb's call) the wings fly straight on and the view looks and aims
  anywhere; let go and they come round onto the view. In free look the
  body twists round its length to face the view, so looking behind lays it
  on its back, a backstroke, to shoot behind (`ActorSkin._look_roll`, view
  only; check with `visual_check.tscn -- <dir> --flight-only`). A glide flies like a wing (`Actor._glide_velocity`):
  speed is momentum, a turn costs speed, a bank sinks faster, pulling up in a
  turn tightens it, and below the stall speed the wings stall
  (`Actor.glide_stalled`: they barely turn and drop at `stall_sink` until the
  nose drops and the speed comes back). Jump held while falling keeps
  the wings spread and letting go folds them; W and S pitch them like a
  stick (Caleb's call, over the view's pitch; `Actor.glide_trim` from
  `cmd.move.y`): W held dives, S held pulls up, neither holds level,
  eased over `Actor.glide_trim_time` so it never snaps. Gliding, Shift held is a wing boost instead, burning the fuel tank (`FlightRig.fuel_max`)
  of a dash (`FlightRig.glide_boost`): it thrusts you the way you
  face and the glide keeps that speed, or boosts upward
  (`glide_boost_climb`) with S held. The pack's jet lights for it, long
  and roaring while the tank burns (`ActorSkin.wing_boosting`,
  `wing_boost_flame`, `wing_boost_db`), then low while Shift goes on
  soaring on a dry tank (`wing_soar_flame`), and goes out with Shift. C held (descend) is the
  airbrake (`Actor.glide_braking`, `FlightRig.glide_brake`), bleeding the
  speed down to the stall, never pitching. Wings never dash sideways. The
  first `Hud.takeoff_tips` takeoffs on each rig put its controls on the
  watch (`FlightRig.takeoff_hint`, `Hud._rig_takeoff_tip`). The glide's attitude is
  held in the world while the view turns, so spinning the camera never
  drags the body round (`ActorSkin._update_glide`). And a jetpack boost
  runs along the view's heading, climbing only on jump and descend, never
  on the view's pitch.
  Every rig air dashes on Alt, the dodge key, the way the move keys point
  (Caleb's call: Alt for every quick move, Shift only for speed;
  `ActorCommand.dash`, `Actor._rig_dashes`, `Actor._air_dash`, tuned by the
  rig's `air_dash_*` stats; Shift in a wing glide is the wings' boost,
  `glide_boost`, and a boost veers with a strafe key): the dash is
  added on top of the rig's own flight and taken back off, so a glide or a
  cruise carries on after it. Q and E fly nothing (Caleb's call); E holds free look and Q is the melee weapon's ability.
  The body's attitude in the air (flat, banked, leaning, barrel rolled by a
  sideways air dash) is the skin's job (`ActorSkin._update_glide`; a boost's
  prone pose eases in and out by `boost_ease`, so coming upright into a
  hover never snaps, Caleb's feedback), read
  from velocity and the simulated actor only, so remote players match. Boots
  show their thrust (`ActorSkin._update_boot_thrust`): the body leans into
  the push (gravity, drag and speeding up), the legs and swivelling flames
  fire down the exhaust, and flying forward lies the body out near flat with
  the legs dropped so the heel jets fire down and back (never fully flat,
  or nothing would hold you up). Off the
  ground (`ActorSkin.is_airborne`, from `Actor.airborne_time`) the legs
  never play a gait: a stand plays under an air pose (leap, fall, or
  hanging from lit jets: held, not dangling, legs straight and together
  under the body, toes pointed, one a touch behind the other, `hang_legs`,
  and the free arms held a little out and back, `hover_arm`). Leaving the ground starts with a short push-off
  and a running jump leans into it; a touchdown (`Actor.landed`) bends the
  knees by how hard it was (`Locomotion.squat`). A person's own jump, fall and
  landing are keyed poses (`bodies-and-animation.md`). All of it is view only. A boost keeps the arms down at the sides, never
  reaching ahead (Caleb's call). A gun drawn but not in use (no shooting,
  aiming or reload, nor `aim_hold` after) is held lowered at the side in
  the gun hand alone, whatever the flight pose: hanging on the jets, the
  boots' flight or skate (the off arm out for balance, `skate_off_arm`), a
  glide or a boost (Caleb's call; it is never put away
  in flight). The upper arm and forearm point along `side_upper` and
  `side_fore` in the body's frame, so lying flat it runs back along the
  side, the gun is turned to `side_turn` (muzzle down and ahead) with its
  grip in the fist (`WeaponArm.hold_side`), and the gun is placed again
  after the flight poses so it never stays where the arm's own hold put
  it (`ActorSkin._pose_side_hold`, `side_hold`). The off arm is free for
  the flight pose (`ActionPose.side` takes the off hand off the gun).
  Shooting or aiming raises it (`_flight_hold`). Same in both views, one
  body (`tests/gun_side_tests.gd`; by eye `--gun-side-only`). Check it by eye:
  `visual_check.tscn -- <dir> --flight-only` (or `--takeoff-only`), or
  quicker while tuning, `--air-only`: one sheet of the hover, a drift, a
  boost, a glide, boots and a fall, taking `name=value` overrides of the
  skin's tuning vars (`air_toes=0.9`) and `only=hover,glide`.
- Techniques on top of the cruise (DESIGN.md "Techniques"; the jetpack's
  are built): data on the rig, off at 0, simulated in `Actor` from the
  command and the map only so clients predict them. Earned speed
  (`FlightRig.earned_drag`, `earned_turn_drag`, `Actor._boost_pace`): past
  `boost_speed` a boost fades slowly, up to `dive_speed`, and faster than
  that brakes as before. The dive burn (`dive_speed`, `dive_sink`,
  `dive_accel`): descend held in a boost, falling no faster than gravity,
  for no heat.
  The late burn (`late_burn_*`, `Actor.late_burn_open`, `_late_burn`): a
  jump press in the last `late_burn_window` s of a fast fall. It must never
  give back more height than the fall cost (`late_burn_keep` under 1, only
  gravity slowing the rise, `_late_rising`), and with no move key the jets
  hold the sink to the ground (`_late_settling`). A new technique never
  makes holding Shift worse and never adds damage or aim, and a tier never
  widens a timing window or raises a top speed (`ItemDB.RIG_STRENGTH`: only
  `dive_accel` and `late_burn_heat`). Checked by
  `tests/jetpack_technique_tests.gd`, which also holds the gain over a held
  cruise to 15 to 27%.
- The boots' techniques (`tests/boots_technique_tests.gd`), earned speed
  kept up to `slope_speed` (25, `FlightRig.earned_top`), in the skate, the
  high cruise and the air:
  - Slope skate (`Actor._update_grade`, one ray a tick under a skate only;
    `_skate_pace`): a downhill builds speed by `slope_pull`, a climb takes
    earned speed back, never the skate's own 19. The skate's height keeping
    follows the grade, so it hugs a slope at speed.
  - Slope kick (`slope_kick_left`, `_slope_kick`): a kick in the
    `slope_kick_window` after a downhill ends is free, gives a charge back,
    adds `slope_kick_push`, leaves the dash rested, and its speed keeps in
    the air while sprint is held (`_carrying`). Any other kick is ordinary.
  - Wall chain (`_wall_kick`, `wall_chain_push`): a wall facing another way
    than the last one kicks again for free, giving back the speed the body
    reached it with and a little more. The same wall twice never does.
  - Flip turn (`_update_flip`, `flip_*`): the dash key with back held, within
    `flip_grace` of a cruise. The view is never turned for the player: the
    new heading holds (`_flip_hold_left`) until the view comes round.
  - Rhythm (`rhythm_rest`, `dash_share`, `kick_push`): a press soon after the
    last one gives a dash less speed, and a kick less of what passes the
    cruise. Refused presses count, so mashing stays weak. Lift, the graze
    window and a kick's push from slow are never cut.
- The wings' techniques (`tests/wings_technique_tests.gd`):
  - Deep stoop (`Actor.stoop`, `_update_pull`; `stoop_*`): forward held past
    `stoop_delay` deepens the sink to `stoop_fall`, the speed ahead giving
    way (`stoop_bend`) so the whole never passes `stoop_speed`.
  - Pull-out (`_begin_pull`, `pull_open`, `pull_*`): letting go of a dive
    turns the fall into speed ahead, keeping `pull_keep` of the whole, or
    `pull_clean_keep` when back is first pressed inside the window. It never
    takes speed off. The power dive's pull-out runs the same way.
  - A swoop's height (`_swoop_share`, `swoop_keep`, `swoop_clean_keep`): at
    the bottom of a dive `_glide_high` comes down by the share not given
    back (Caleb's call). A boost in a dive buys speed, never height, and the
    tank waits in a dive or swoop (`FlightRig.is_swooping`), or a chain of
    swoops would never end.
  - Skimming (`_update_hug`, `hug_*`): up to three rays a tick, only in a
    fast glide. The low drag is timed per dive (`hug_time`), so boosts alone
    never hold a speed a bike cannot match.
  - Wingover (`_update_wingover`, `wingover_open`, `wingover_*`): a fresh
    press of a strafe key at the top of a pulled-up climb. The new heading
    holds (`_wingover_hold_left`) until the view comes round.
  A tier raises only `glide_dive_accel` of these.
- The flight cue (DESIGN.md "Flight cue",
  `tests/flight_cue_tests.gd`), view only and the flier's own:
  - `FlightPath` (`core/flight/flight_path.gd`) guesses the way 1.2 s ahead
    from the body's last ticks and finds the rig's next window on it (`kind`,
    `opens`, `closes`). It never decides one: each rule stays in `Actor`
    (`late_burn_open`, `slope_kick_left`, `pull_open`, `wingover_open`,
    `wall_chain_open`). A new timed technique adds its window here, emits a
    `FlightRig` signal when hit and joins `FlightCue._hits`.
  - `FlightCue` (`core/ui/flight_cue.gd`, `flight_cue.gdshader`), mounted by
    `Hud.Wrist`, draws the one small mark as one mesh, one draw, only in the
    last `lead` seconds before a window, while it is open and for a hit's
    blink (`flight_hit`). Keep it that small and brief, and only with a
    working helmet on (`Visor.working`; both Caleb's calls). It is placed
    from the actor's drawn eyes and look, never the camera, and 20 m out, so
    both views show it by the crosshair; drawn over the ground, or a slope
    hides it. Not with the phone, the card or the sights up. At most 9 rays
    a frame, 12 in a wall chain, only while flying.
  - A held cruise must never raise a window (tested for every rig).
  - The clean burn (`ActorSkin._burn_clean`) is for everyone to see; an
    overclock's blue flames win over it.
  - Look at it with `visual_check.tscn -- <dir> --flight-cue-only`
    (Test Range; `--moves`, `--views`, `--film`).
- The flight drills (DESIGN.md "Flight drills", `tests/flight_drills_tests.gd`)
  are part of the base's flight hall, built by `HomeBase._build_course`:
  - `FlightDrills` (`core/flight/flight_drills.gd`) is the lane, its lift, the
    clock and the ghost. A drill is an entry in `DRILLS` (the lift's height
    and the `FlightRig` signal that says the move was hit) and a rig is given
    its own by its stats (`drills_of`), never its id. A rig has several: the
    plate under the lift's panel goes round them (`pick_next`), and `kind_of`
    is the one picked. "times" is how often the move must be hit, "turn" a
    drill flown out past the posts and back. It never changes the actor.
  - The wall chain flies the alley between the hall's left wall and the
    drills' own, over a wall at its end only a climb clears. Keep the alley's
    wall over 4 m from the lane, or wings skim on it.
  - `FlightTape` (`core/flight/flight_tape.gd`) is a flight as it was flown:
    a `RaceGhost` for the way, 20 bones' turns a sample for the pose, and
    when the move was hit. A pose is read in the skeleton's
    `skeleton_updated`, or the arms' work is missing from it.
  - The coach's runs are `core/flight/drill_coach.json`. Record them again
    (`tests/flight_drill_record.tscn`, headless, about 15 s) when a rig's
    flight, the lane or the flying poses change: the tests fail when the
    game no longer flies the coach's time.
  - Best runs are the player's own, in `user://flight_drills.json`, and pay
    nothing, so no server decides them.
  - The slope eases into its rise: turned up sharply, a skate scrapes the
    ground at the bottom and the kick is an ordinary jump.
  - The ghost is `FlightGhost` (`core/flight/flight_ghost.gd`), which the
    Concourse's ring races fly too (`docs/systems/ring-races.md`). Keep it
    quiet: one faint body, one draw, only during a run, gone within
    `near_from` m of the eye (`flight_ghost.gdshader`). It costs about 20
    microseconds a frame.
  - Look at it with `visual_check.tscn -- <dir> --drills-only`.
- Flown well, a rig may pass a cruising bike (24 to 26 m/s) for a few
  seconds, but bikes stay faster across a map (Caleb's call).
- Each rig flies with its own style (Caleb's style pass): the jetpack a
  heavy gunship, the boots a skater and free-runner, the wings a bird of
  prey. Gameplay, simulated from the command like the rest: a wing swoop
  (`Actor._glide_velocity`: pulled up with speed past the glide's, the
  climb pays only `glide_climb_cost` (10, about gravity's own: Caleb's
  call for more height), no drag on top, so a dive gives back most of the
  height it spent (`swoop_keep`), and never more: a pull-up rises no faster than would
  carry it to `Actor._glide_high` (where the glide last flew at its own
  speed, raised by what a boost bought) and is slowed past it at
  `glide_climb_over` g; at the
  glide's speed a pull-up bleeds speed as before), and the boots' wall kick
  (`Actor._wall_kick`, `wall_beside`, `FlightRig.wall_kick` and
  `wall_kick_push`: jump in the air beside a wall kicks up and away from
  it, free, once a time in the air, cut to the ceiling like any kick). A
  rig is heard by bots as far as it carries while it works
  (`FlightRig.noise_range`, `noise`, read by `BotBrain.noise_of`: jetpack
  60 m, wings 30, boots 12; `BotBrain.LOUDEST_HEARD` is the furthest).
  View only, read from the simulated actor so remote players match, the
  same body in both views (`ActorSkin`): a jetpack's flames stretch with
  the throttle and swivel toward the push (`_update_jet_thrust`,
  `_aim_jet_flame`, `jet_gimbal`), the body tips into the push like a
  helicopter (`_jet_lean`: into a drift, back to stop) and a boost lighting
  kicks the flames (`jet_kick`); wings sweep back and the arms tuck past
  the glide's speed (`dive_arm`), the tips bend up under load, a stall
  shudders them and spreads the arms (`stall_arm`), all through
  `RigModel.set_wing_spread`'s `sweep`, `flex` and `flutter`, and the
  wingtips stream vapor fast or pulling hard (`_Vapor`, one draw for both
  tips, never on the Low and Lowest graphics; thin wisps cut to
  `vapor_length`, tapered to the tail and faded near the camera, so a chase
  view never sees bars running past the lens); the skate pumps in strides
  (`skate_stride`), a kick off a skate spins the body once round
  (`kick_spin_time`, not while aiming) and an air dash tucks the knees
  (`dash_tuck`). On every rig the body moves with each change of speed and
  turn, never one stiff pose (Caleb's ask, `ActorSkin._update_sway`), yet
  never ragdolly (Caleb's later call: the flyer holds the body, the way a
  suit or jetpack hero flies): the pull of the acceleration rides a spring
  damped so it settles without swinging back (`sway_stiffness`,
  `sway_damping`, stepped in short slices) that gives the arms a little
  (`sway_arms`) and the legs less (`sway_legs`, the shins with the
  thighs, so a leg never whips), and while the arms
  are free of a weapon the chest leads a turn and sits back against a
  change of speed (`_pose_spine`, `sway_twist`, `sway_pitch`), so a
  weapon held up is never pulled off its aim. The flyer leads the rig
  rather than reacting to it (Caleb's ask, `ActorSkin._update_lead`): the
  intent read from `Actor.cmd` (the stick, climb and descend, the view
  swinging, and in a glide the view against the flight path and the trim)
  eases in faster than the attitude follows the velocity, so the head looks
  into a turn first, the chest turns, bends and leans, the inside arm drops
  and the outside lifts, the arms reach the way the stick points, the hands
  tip like ailerons, the legs swing to balance, and the body leans or banks
  a little ahead (`lead_*` tuning, `_pose_lead_arms`, `_leg_lead`; the arms
  only `lead_armed` of it with a weapon in hand). The legs take only
  `lead_powered` of their lead, held together in every flight, and on
  thrust (a jetpack or boots, not a glide) so do the arms: the flyer
  steers with the core and small moves of the hands, while a glide keeps
  the whole lead, a bird working its wings. A check of a posed bone
  must read it from a modifier after them all, since the skeleton puts its
  poses back once drawn (`rig_style_tests._probe`). No limb sinks into a
  rig (Caleb's rule): last in the flight pose (`ActorSkin._keep_clear_of_rig`,
  airborne only), points along each arm (with the hand) and leg are
  tested against the rig as posed this frame (`_rig_shapes`: the pack as
  the box round its own pieces, leaving out the wings, the generic straps
  and anything hung off a marker such as flames; each open wing as
  two plates, its upper arm and its fore arm with their blades as far as
  they have fanned, `RigModel.wing_spans`, `WING_THICK`; a boot's heel
  thruster as a box only the other leg avoids, and only in the air off a
  skate, `_boots_clear`: on the ground and skating a stride swings each
  leg past the other's heel, and pushing it off every step knocked the
  boots together, Caleb's report), and a limb sunk in is
  turned out at its shoulder or hip, up to four times, to stand
  `rig_clear_arm` or `rig_clear_leg` off (a plate is left toward the
  limb's own side). One body, so both views. `rig_intrusion` measures it;
  `tests/flight_immersion_tests.gd` flies every rig model's poses on both
  builds (about 10 cm deep without it, under 1 cm with it). Each rig
  takes off in its own pose (Caleb's ask, `ActorSkin._pose_takeoff`,
  `takeoff_poses`, `rig_takeoff_time`): started when the rig's flight
  lights within a moment of leaving the ground (`_update_takeoff`; the
  wings' launch a little later) or a kick or launch fires off the ground
  (`_on_burst`), laid over the flight pose before the keep-clear pass, the
  arms keeping a weapon's hold; `takeoff_weight` says how far in it is.
  The whole body flies (Caleb's ask: dynamic, smooth flight that uses the
  whole skeleton; `core/visual/flight_body.gd`, one per skin, view only and
  read from the simulated actor): the back arches over the spine's bones
  before the limbs are laid (`ActorSkin._pose_arch`; a skydiver's arch
  lying out, cupped in a dive, the chest lifting into the boots' forward
  lean, a little proud on the jets, and only `0.3` of it while aiming so
  the gun stays on the aim); a hover held still floats on each body's own
  beat (the chest breathes, the body bobs `float_bob`, the legs paddle
  against each other and the free arms drift), the limbs shake in the
  airstream past `buffet_from` m/s, the free arms flare out wide to brake a
  hard stop on the jets (`brake_arm`), and flying forward on boots the
  whole body banks into a turn as a glide does (`hero_bank`,
  `ActorSkin._turn_bank`). On wings the arms rest hanging under the chest
  in a steady glide (`glide_arm`) and reach out under the wings' leading
  edge only to steer them (`glide_steer_arm`, `_glide_steer`: a turn, a
  pull, a flare or a stall; Caleb's Falcon references), and flying near
  straight down or straight up (eased in from 62 to 78 degrees off level,
  Caleb's call: an ordinary dive or climb keeps them out) or a boost tucks
  the wings back in a V, their elbows folded and blades mostly shut, and
  the arms in (`_wing_tuck`, `wing_tuck_steep`); a hard banked turn spreads them again.
  The wings unfold like a machine (Caleb's ask, "transformative/robotic";
  `RigModel.set_wing_spread`, over `ActorSkin.wing_speed`): the shoulder
  plates shrug aside, the arm swings out through the pack's open side slot,
  the elbow snaps straight, the tip runs out and the blades fan one after
  another. Folded, both wings lie whole inside the pack, and nothing passes
  through anything on the way (Caleb's ask, checked at every step by
  `tests/rig_remodel_tests.gd`). The boots carry two
  small stabilizers between the shoulder blades whose slots burn with
  the boots (`RigModel._stabilizers`; small by Caleb's call, so the jetpack stays
  the rig with a real pack). No back thruster's flame touches a leg: the
  nozzles cant back off the body (`RigModel.nozzle_back_cant`, with
  `long_nozzle_back_cant` for the longer Mk3 jetpack exhaust), a flame on
  the back never swings toward the belly side (`ActorSkin._off_the_legs`),
  and lying out on a boost the legs trail toward the front and the arch
  eases (`boost_leg`, `boost_arch`). In flight the toes point down along
  the shin on the jetpack and the wings (`glide_toes`, `air_toes`, turned
  in `ActorSkin._pose_leg`); jet boots keep the foot flat on its jets
  (`boot_toes`). Lying out, the head lifts only a little over the body's
  line and bends through the neck and head together (`glide_look`,
  `boot_look`, `head_share`, `ActorSkin._tip_head`; Caleb found it snapped
  back too far). Check with `visual_check.tscn -- <dir>
  --flight-body-only [--move <tour>] [--tag <tag>]` on the Test Range;
  `tests/flight_body_tests.gd`. Each rig has its own voice from the body, heard by
  everyone as far as its `noise_range` (`ActorSkin._update_rig_voice`:
  the jetpack's roar with its throttle, the wings' rush with the airspeed,
  the skate's hum, a pop on each boots kick and dash), and the player hears
  the wind past their ears at speed (`PlayerController._update_air_rush`:
  from `air_rush_from` to `air_rush_full` m/s, its level on the square
  root of the share so it is heard early, its pitch rising, and a
  wavering buffet past `air_rush_buffet_from`). Worn in first person
  (`ActorSkin.worn_view`, set by the controller) the rig is heard whole
  from inside it, not as a sound beside the ear that swings round as the
  head turns: its voice barely pans (`worn_pan`), does not fall off with
  distance and sits `worn_db` lower, and the boots' pops play flat
  (`_boot_pop`). The first-person camera's share of it is in
  `camera-and-views.md`.
  Checked by `tests/rig_style_tests.gd`.
- Helmets are items tagged `helmet` in the `helmet` loadout slot, and data
  like abilities: `Visor` (`core/abilities/visor.gd`, `Actor.visor`) is one
  class whose `mode` stat picks what the visor does ("" plain, "zoom"
  binoculars, "scan" pulse, "threat" tactical, "thermal"). It is driven by
  `ActorCommand.visor_pressed` (a press: scan, Threat Sense) and
  `ActorCommand.visor_level` (held: the zoom level, thermal on).
  What a visor reveals is decided by the authority only and never goes to
  everyone: `NetSession` sends a scan's snapshots to the scanner, the ping to
  each player caught, a tag to the tagger's side, and a tactical visor's
  hit direction and Threat Sense list to its wearer. Reveals must stay fair:
  a scan is a snapshot, never live tracking, Threat Sense only shows people
  aiming at the wearer, thermal never sees through walls, and every reveal
  is felt by its target (the ping, the "Sensed" notice, the lens glint, the
  ember of a thermal visor), except where nobody can be fought
  (`Visor.peaceful`: a safe zone or the home base), where the ping and the
  "Sensed" notice are left out as noise. How warm someone looks on thermal is
  `Visor.heat_of`: `Actor.heat_signature` (frames set it with a
  `heat_signature` stat) plus flight rig heat. The picture is `VisorHud`
  (`core/ui/visor_hud.gd`), a view: its glass is drawn in first person only
  and only while a helmet is worn, wherever it is worn: worlds, the plaza,
  the arena and the home base (`BaseHud.visor`, `VisorHud.setup_base`;
  Caleb's call) (Caleb agreed a visor counts as in-world,
  since you look through it); what a visor shows out in the world (snapshots,
  tag markers, pulse rings, glints) is there in either view. The glass is thin
  projected light, never a frame, a tint or a mask over the view (playtest
  feedback: the first visors were in the way): it rests dim, trails the
  head, wakes on trouble (`VisorHud.alert`) and closes on what is aimed at
  (`VisorHud.lock`). Its dearest parts, the vitals, pitch ticks, heading
  strip and minimap, sit on layers of their own (`VisorHud.Layer`) that are
  redrawn only when what they show changes (`_layer_key`, rounded to what can
  be seen; something that moves on its own adds the time), and trail the
  head by moving, not redrawing; the glass's drawing goes through `_c`, so a
  new readout drawn on a layer needs its inputs in that layer's key. Who is
  around and which bodies carry a mark, and what the strip and minimap mark,
  are worked out every few frames (`docs/systems/view-budget.md`); the marks
  themselves follow their bodies every frame.
  Neither view is better informed (Caleb's call): in
  third person the glass itself (its rim, a scrap visor's cracks, the trail
  behind your turns) is gone, but every readout it carries is drawn flat
  in the same places (`VisorHud.flat_shown`), thermal included, and the helmet wears
  its health strip and system light on the back of the head
  (`ActorSkin._update_vitals`, `helmet_light`), where a pack or a slung gun
  never covers them. Only changed strip dimensions and material properties
  are written. The low-health and running lights still pulse. The glass hugs
  its rim and keeps the middle clear (Caleb's redesign, from a reference he
  liked, made our own: never copy any one game's look). It carries your
  always-in-view readings as a row of hex cells along the lower left curve,
  each filling like a gauge with its number over it (health, armor,
  stamina, with a flight rig its heat and cue, the ability;
  `VisorHud.vital_cells`), and under the middle of the lower rim the
  landing warning (`Hud.landing_warning`: the rig about to cut out while a
  fall from there would hurt; `VisorHud._draw_landing`, and the pack
  screen's word turns to LAND, DESIGN.md section 5). Every working helmet also has a heading tape across
  the top, bowed with the glass, that marks only what the wearer is already
  told (`VisorHud.compass_marks`): squadmates (`VisorHud.squadmate`: a player in
  the same clan, or everyone where `WorldDef.players_allied`; never a bot or
  an enemy), the side's pings and the nearest depot, plus each helmet's own
  finds (Spotter tags, Seeker scan snapshots, Warden the war's hot zone).
  The same marks are plotted round you on a minimap top left (Caleb's
  call; `VisorHud._draw_scope`): turning with you with north marked,
  `scope_range` metres round,
  over the ground and the buildings seen from above (`MapPicture`, shared
  with the watch's map, built once per map from its collision and
  `ground_height`, view only), with the strongpoints (filled where your
  side holds one, warm while contested, named), the gate outposts, a cone
  for where you look and the marks above (`scope_points`), with the
  helmet's name, role and system beside it; the contracts held and the
  tour's step are an objective block top right (`objective_lines`, from
  `hud.contracts` and `hud.objective`); faint pitch ticks run up both edges.
  Loot is read off the glass too (Caleb's call, DESIGN.md "Loot at a
  glance"): the container you look at gets a tag listing every item inside,
  with rarity and whether it beats what you wear (`VisorHud._draw_crate`,
  `loot_rows`, `versus_worn`), and what you pick up runs up a fading feed
  over the weapon readout (`_draw_pickups`), fed by `Actor.looted`, which
  only the authority emits and `NetSession._looted` repeats to the owner.
  Bottom right, mirroring the vitals, a quiet weapon readout (Caleb's pick):
  the weapon in hand, the mag over a tick a round and the pack's rounds,
  resting dim and lit only on a reload, a low mag or just after a switch
  (`VisorHud.weapon_awake`); ammo is still read off the gun's own counter.
  Each helmet has a role it names as it comes on (`role_name`) and its own
  reticle; an Ember also reads its wearer's own heat signature. A scrap
  visor manages only a bearing. Do not put the map or standing there, they
  stay on the watch. Mk2
  helmets are never sold or dropped: like rigs, they are crafted from
  blueprints (DESIGN.md section 10), so no loot table may list them. Check the glass by eye with
  `visual_check.tscn -- <dir> --visors-only`.
  A worn helmet can come off onto the hip (Caleb's call, DESIGN.md
  "Helmet off"): its own key
  (K, the "helmet" action, Caleb's ask; it is no longer on the watch) toggles the held
  `ActorCommand.helmet_off` (`PlayerController.toggle_helmet`), which
  `Actor.helmet_stow` follows (`_simulate_helmet`), so it predicts and
  everyone sees it. Off the face the visor does nothing
  (`Visor.stowed`; ask `Visor.working()`, never `enabled`, for whether a
  visor shows or senses), but the helmet stays worn gear. The skin moves
  the one model from the head to the off hand to its clip at the back of
  the left hip (`ActorSkin._place_helmet`, `helmet_clip`) and the off arm
  reaches for it (`ActionPose.helmet_hand`, `WeaponArm._off_goal`), with
  the weapon hand helping it off the head (`ActionPose.helmet_both`; it
  takes both hands, so `toggle_helmet` puts a drawn weapon away first), the
  same in both views; the face shows while it is off. It goes back on by
  itself when a new helmet goes on and on stepping out where people fight
  (`PlayerController._keep_helmet`). Check by eye with
  `visual_check.tscn -- <dir> --helmet-off-only`.
  Every worn helmet has a lamp on the right of its brow (Caleb's ask): its
  own key (J, the "lamp" action) toggles the held `ActorCommand.lamp`
  (`PlayerController.toggle_lamp`), so the server relays it and everyone
  sees the beam. `Actor.lamp_lit` says when it shines: switched on, the
  helmet on the head and its wearer alive. Clipped to the hip it goes dark
  but stays switched on, and lights again when the helmet goes back on;
  bare-headed there is nothing to switch. The barrel and lens are on the
  one helmet model (`ActorSkin._build_lamp`); the beam is a spot light kept
  off the skeleton, so first person never leaves it out, aimed along
  `Actor.get_aim_dir` from just ahead of the lens (`_update_lamp`, view
  only, tuned by `lamp_*`), fading out for far viewers. Check by eye with
  `visual_check.tscn -- <dir> --helmet-lamp-only`.
  A helmet is worn gear, not a flag: `Loadout.wear_helmet` is the one way
  one goes on or comes off (it resets the visor, keeps `gear_items` right
  and emits `Actor.helmet_changed`). Mid-raid, helmets in the pack
  are put on from the watch's pack list (`PlayerController.take_picked_from_pack`),
  and a click on one goes through the summon
  (`Raid.summon`, online `NetSession.summon`) to `Raid.swap_worn`
  (authority only, at once, then a short watch rest): it goes on and the
  worn one goes in the pack; `_worn_changed` tells every client. The skin wears it on the
  head (`ActorSkin._update_helmet`, `build_helmet`), hiding the head under it; it
  hangs off the "Head" bone, so first person leaves it out with the head.
  Each helmet looks like what it does and is its own original design
  (Caleb's call: sci-fi soldier and cyberpunk, tall rather than flat or
  wide; `helmet_model.gd`): all seven helmets (`scav`, `spotter`, `seeker`,
  `warden`, `ember`, `ronin`, `apex`) are modelled in Blender
  (`tools/blender/helmets.py`, exported to `assets/gear/helmets/helm_<name>.glb`)
  and loaded by visor `mode` or the item's "model" stat
  (`ActorSkin.helmet_design`, `HelmetModel.MODELS`) over a dark hood sized
  to the head per axis (`ActorSkin.helmet_size`). Each surface's material is
  named for a kit material ("plate", "plate2", "fabric", "metal", "rubber",
  "hood", "glow", "dim", "visor", "glass", "lens", "trim", "glint") and
  dressed in the kit's materials, so they take the frame's paint too. The
  looks are all Caleb's picks from Gemini's pictures (project folders
  `helmet-redesign/` and `ronin-apex-redesign/`), and each says what its
  wearer is: the scrap visor ("Junker") a dented round army pot with a
  riveted patch, mismatched goggles (one round and cracked, one square), a
  rubber gas mask with a filter can on one cheek and an olive cloth under
  it all; the Spotter a smooth high-cut shell with a short peak, a flat
  dark visor over an angular jaw guard, ear cups with one antenna and a
  small camera on the brow; the Seeker a low faceted cap over a dark band
  from ear to ear with a thin lit line, a folded face plate and ear plates,
  its back plated shut with no light but the health bar (a line there read
  as a second pair of eyes, Caleb's note); the Warden (and exo `"slit"`) a heavy
  faceted helm with a raised ridge, a thick brow, a thin lit slit, vented
  cheek plates and a round sensor on each ear cover; the Ember a two-tone
  shell with rubber channels over the crown, one big amber lens over the
  right eye, a breather with a hose to each side and three lit vents down
  the back; the Ronin and the Apex
  made to match their armor sets. The Ronin's is a round black kabuto bowl with
  ribs edged in gold, a short riveted peak, a small crescent with one tip
  broken off, four flared crimson neck lames tied in gold cord with their
  front corners turned back, a sculpted black face mask with two lit mouth
  slots, and an indigo cloth wound under the jaw and knotted behind; the
  Apex's a white racing shell drawn back to a point, two dark channels over
  the crown, a visor swept round the sides in a rubber edge, an orange
  stripe down behind teardrop ear covers, angled chin vents and a fairing
  that runs into the lamp. Both share the armor's smooth "sleek" finish and
  keep colours of their own worn without their frame (`HelmetModel.SETS`).
  Glass is dark and reflective, never a glowing panel; a Mk2 (`Visor.tier`)
  enables the model's fitted `Mk2Trim` parts. Worn with an armor frame,
  every helmet but the scrap visor takes the frame's plate, trim and
  fabric colours in its paint (`ActorSkin.helmet_colors`), so helmet and
  plates read as one kit. Every helmet and armor piece is built with
  `GearShapes` (`core/visual/gear_shapes.gd`), merged into one mesh in
  one worn surface (`GearShapes.merge`: "Gear", and "Glass" with no shadow; the
  parts it was made of in its "parts" meta, `has_part`) and built once
  per kind, then shared (`GearShapes.cached`). Under the lane a kind not
  seen yet is built on another core first (`Look.gear_ready`,
  `GearShapes.prepare`), so its builder makes shapes and numbers only and
  touches no node in the tree. The
  vitals strip and state light sit in a window made for them low on the back
  of every helmet (`HelmetModel.VITALS` says where, `ActorSkin._build_vitals`
  hangs them on the helmet, so they turn and scale with it): move the window
  in the model and its place there together. The lamp sits at the right brow
  (`ActorSkin.lamp_at`) in a clamp each model brings. A model also brings its
  own gaiter, which closes the throat the hidden head leaves open and must
  stay inside a suit's collar with the head all the way up or down. Look at one
  close up, and looking up and down, with `--helmet-sheet-only`; the parts,
  window and lamp are checked by `tests/helmet_models_tests.gd`. Goggles will be the
  same glass and fitting on a strap, no shell. Check by eye with
  `visual_check.tscn -- <dir> --helmets-only` (helmet_closeups.png).
  Armor frames are worn gear the same way: `Loadout.wear_frame` puts one on
  or off (`Actor.frame_id`), undoing the old frame's thermal signature
  before applying the new one (how a frame slows you and heats your rig is
  its weight, `docs/systems/carry-weight.md`), and emits `Actor.frame_changed`. One frame is
  worn; another in a kit is carried. A frame in the pack is put on from the
  pack list too and goes through `Raid.swap_worn`. Both go on at once and
  then the watch rests (`Loadout.SUMMON_TIMES` "helmet", short, and
  "armor", long), and a frame taken off keeps its armor left in
  `Actor.stowed_armor`, so spare plates are no instant refill. The skin
  wears the whole kit (`ActorSkin._update_frame`, `armor_model.gd`): a
  plate carrier on the chest (`build_frame`), a battle belt on the hips
  (`build_belt`) and on each side a segmented shoulder pad (`build_pad`),
  an elbow pad and bracer (`build_bracer`), a thigh plate (`build_tasset`,
  a drop-leg pouch on the right) and a knee pad and shin guard
  (`build_shin`), each on the bone it moves with (`_hang_limb` turns a
  limb piece along its limb), the same body in both views, over the
  undersuit, and on the base's armor stands (`HomeBase._build_armor`).
  Plates are fitted, never boxes (Caleb's call): each piece is laid over
  the measured body (over `body_fit.gd`'s reach: cloth and straps with
  `GearShapes.sheet`, hard plates with `GearShapes.panel`, corners and flat
  facets whose creases stay sharp, `ArmorModel.hard`, closed onto what is
  under them by a wall round the outline so no hollow shows), so
  it follows that build (any of `Human.BUILDS`) with no gap and no clipping. Each
  `Human.BUILDS` body is measured by `tools/body_fit` into
  `body_fit_data.gd`: the trunk at rest with the arms left out, its hollows bridged only by
  what a taut plate would span, and each limb along its bone at rest. (Both
  once read the widest of the stances and of the neighbouring angles, so an
  arm at hip height became part of the waist and every plate stood a
  finger's width off.) Run it
  again whenever the bodies change. Pieces are built in the rig's own
  metres and scaled with the body (`ActorSkin._body_scale`), and cached
  per build. Over the tops of the shoulders and the collarbone nothing is hung on a bone: a gorget, collar or strap hung there stood off a resting shoulder (Caleb: "floating off the colorbone").
  Every frame wears a yoke there instead (`ArmorModel.yoke`, laid by
  `ActorSkin._lay_yoke`): cut from the torso part's own skin at rest
  (`PartBody`, the undersuit's shape) by casting a grid over each
  shoulder, its outline smooth curves (under the carrier's and plates'
  tops, off the neck, in from the arm and following the armholes round),
  with a rim down to the skin, and drawn with that part's skin and
  weights, so it rests on the trapezius and collarbone in every pose and
  moves as the skin does. It is cut in layers from the skin out (`Yoke._layers`): on a carrier
  padded cloth with a rolled collar, on a shell thin cloth under a plate
  collar ring and collarbone plates, and on both a strap over each shoulder
  that ends in a buckle on the plate's top corner; the Ronin's
  broad gold-edged straps over black, the Apex's one white shell with its
  stripe and channel. A
  look's cut tunes it ("yoke", "yoke_neck", "yoke_front", "yoke_back",
  "yoke_scoop", "yoke_in", "yoke_dip" for how much lower than behind it stops
  on the neck in front, "strap_half"). It is built once per body mesh and look, and
  `clip_check` lays it on each stance as well. The torso's pieces and
  the belt are drawn laid on the body the same way (Caleb: all the armor
  attached to the body, not floating on it): built and hung on their bone
  as before, then a copy skinned to the body part under them
  (`ArmorModel.conform`: torso carrier/yoke exclude `Shoulder.L/R` so
  clavicle movement never pulls upper chest plates, soft fabric/webbing
  receives smoothed surface weights while connected rigid `"plate"` surfaces
  receive uniform per-island bone weights via `_cluster_rigid_weights` so
  plates never rubber-bend, `ActorSkin._lay_on_body`) is drawn in their
  place, so they bend with the spine without deforming rigid plates. Forearm
  bracers mount on `LowerArmTwistC.L/R`, which turn as the skin under them
  does, and unarmored flight rig straps scale their shoulder width
  (`over_x`) proportionally to each build's shoulder breadth
  (`ActorSkin._strap_paths`). That is why they sit close (carrier 7 mm, plates 16 mm off the measured trunk). A heavy
  frame reads heavier than a carrier by its plates' thickness, not by standing
  further off (Caleb): pecs, blades, thighs and shins are raised about twice
  as high, the pads are thicker and reach further down the arm, and the collar ring
  stands proud; the pecs thin out toward the arms so aiming stays free. The hung copy stays, hidden, for
  what measures the armor (the worn fit, the weapon arm). Limb pieces stay on their bone: a
  limb is one bone between its joints, and skinned, a pad's lapped lames
  slid through each other. `clip_check` lays and poses the torso and belt
  as the game does, and `-- --gaps` prints how far each piece stands off
  the skin. The carrier is cut round each armpit (`Trunk.armhole`,
  `CLOTH_ARMHOLE`, deep enough for an arm swinging at the side in a walk)
  and the plates' own outlines keep clear of it, the heavy side plates sit behind the arm and the
  cummerbund under the elbow, so an arm brought across to
  aim or hanging back at the low ready meets cloth, not a plate's corner,
  and come in toward the collarbone at the top (`Trunk.hug_by`); a piece
  laid by a ray cast (`Trunk.cast`) is pushed out over the carrier where
  it hangs off a flat back (`Trunk.over`: the Regular man's), the light frame's elastic
  hangs as the carrier does, a heavy thigh's back plate keeps its inner
  edge back from the other leg, and on a build whose ankles stand close
  (`ArmorModel.TIGHT_ANKLES`, the Regular man) a heavy greave and calf
  plate leave the inside of the leg open. A boot thruster's shell
  is laid round only its own leg and its armor (`WornFit.reach_round`), and
  stops `ActorSkin.boot_parting` short of the middle between the feet, so
  the two never meet. A shoulder cap lifts off the trunk in every
  stance its arm hangs in (`Limb.wrap` `clear`), a shoulder pad on an
  arm slimmer than Build A's stands off it by the difference
  (`ArmorModel.arm_shortfall`), so it is as broad on every build instead
  of shrinking to a slim shoulder (Caleb: Build B's read a third
  smaller), and starts that much further out, clear of the collar.
  Proportions by weight (Caleb's pass: the shoulders carry the
  silhouette): a medium pad stands off further than a light one, thigh
  plates stay narrower than the leg is round on light and medium, and
  heavy is more armor, not more width (Caleb: wide caps over bare limbs
  read disproportionate). A heavy pad stands no further off than
  medium's, but its rerebrace runs from under the lames to the elbow,
  flared at the top to meet them, and its vambrace starts at the elbow
  cop, so each arm reads plated its whole length; its chest sits as close as a medium frame's plates; a piece reaching past a
  knee or elbow goes over the limb above it, and plates layer in a fixed
  order (carrier, then straps, then plates, then what is mounted on
  them) so none cuts through another. `tools/armor_fit/clip_check.tscn`
  tests every piece against every other piece, against the body and
  plate against plate within a piece, on every build in every stance,
  and must report 0 clashes after any change to the armor or the bodies.
  An arm meeting the armor in a stance is the stance's to keep clear, so
  it is counted apart (`--arms`). Everything else worn goes over the body
  and the armor as they are (`ActorSkin._fit_worn`, `worn_fit.gd`): a
  back rig is moved back until it sits snug over the back or the armor,
  with its shoulder straps laid over whatever is there in place of the
  rig model's own ("Straps"): the fitted straps are one skinned mesh on
  the skeleton ("FitStraps", `ActorSkin._lay_straps`), riding the chest
  bone and, over the top of each shoulder, that side's shoulder bone, never
  hung stiff on the pack, which sways off the chest in flight (they looked
  stretched and floated off the body); they cast no shadow, go when the rig
  does, and `tests/visual/straps.gd` shows them close up (`STRAPS_OFF=1`
  adds shots without them, `STRAPS_BARE=1` puts them on the bare body).
  Over an armor frame the rig docks to the carrier's back plate: the
  straps run up the back and clip on under the back plate's top
  (`strap_dock_drop`), since over the shoulder they stood up off the
  armor beside the jaw. On a body with no armor they cross the shoulder at
  `strap_over_x`, in from the deltoid that a raised arm lifts, in one
  smooth curve (the cast is smoothed so it never shows a sawtooth), and
  run straight down the chest to the buckle. Then a backpack, then the weapons slung on
  the back, each pushed back over what came before; a weapon clamped to
  a rig's rail moves with the rig, and a sidearm, a hip blade and a
  clipped helmet are pushed out to their side. The skin builds the list
  of weapon ids and holders only after the integer fit check changes or a
  deferred fit needs retrying. Worked out once per kit
  and build from the body at rest, so a new piece of gear or a new place
  for one needs no numbers of its own. Rigs and packs are read as points
  over the boxes round their meshes, weapons and armor over their faces
  (`WornFit.cloud`, thinned and kept per model; a plate hidden because its
  skinned copy is drawn instead still counts, `WornFit.LAID`, or a rig
  fitted after the armor was laid sinks into it), and the body and the
  body in each frame are measured once each; a new kit costs a few tens
  of milliseconds once, on another core with a display (`WornFit.work_out`,
  at most one asked for a frame), so it hangs unfitted for the few frames
  that takes. Armor, plates laid on the body and straps are fitted the same
  way, in the actor's frame with the body standing (`ActorSkin._skeleton_at`,
  whose steps are the model's own), never through `global_transform`: in play
  they go on when they are built, whatever the body is doing by then.
  `tools/armor_fit/gear_check.tscn`
  wears every frame (and none) with every kind of rig, the weapons put
  away, a backpack and a helmet on the belt on every build, tests every
  piece of gear against the armor, the body and the other gear, and must
  report 0 clashes after any change to gear, armor or where gear is worn
  (a hand or the weapon in it is counted apart, `--arms`). It draws no 3D, so it runs in minutes on a machine with no graphics card, but still needs a display or xvfb: headless no body is dressed, and it exits 1 rather
  than report an empty 0; see it with
  `visual_check.tscn -- <dir> --gear-only`. Two families (Caleb's pick from Gemini's two looks,
  `ArmorModel.kit_of`): light and medium frames are a plate carrier, angular
  chest and two-part back plates mounted on padding that shows as a rim,
  open-topped magazine pouches, plates on the flanks, and limb plates
  buckled on with straps; heavy frames are a hard shell, two breast plates
  either side of a spine, ribs and belly plates below, blades and a tail on
  the back, forearms closed by clasps and a two-part thigh, with little
  cloth between. A look may ask for the other (cut "kit"). `tests/armor_fit_tests.gd`
  holds both to the body. The kit: a padded battle belt
  under a webbing belt on every frame, and nothing over the backside (no
  plates there, Caleb's call; the suit's own seat spans the cleft,
  `SuitShape`, and a cloth panel hung below the belt read as a flap
  tucked into it). Weight reads at a glance: the frame's weight tag
  picks its coverage (`ActorSkin.FRAME_BULK`), light a slim carrier,
  caps and knee pads, medium the full kit with a cummerbund and an upper
  arm plate, heavy layered plate with abdominal lames, a plated yoke, faulds
  and greaves that widens the shoulders, so a frame moved to another
  weight tier changes bulk with it. Each frame also has a look of its own
  that fits what it does (`FRAME_LOOKS` to `FRAME_STYLES`: plate,
  carrier, strap, undersuit, accent and metal colours, and details such as the Runner's cool back panel or the Bulwark's hot back vents), and a "cut" that changes the
  silhouette piece by piece (`Kit.cut_of`, "<key>_L"/"<key>_R" over
  "<key>"): Scrap's mismatched pads, the Runner's arm bands and bare
  thighs, the Thermal's soft pads and quilted arms, the
  Bulwark's ridged pads. Two looks are sets of their own feel (cut "set",
  Caleb's ask for a different vibe that sits on the body as part of it):
  no carrier or belt kit, every plate laid straight on the skin
  (`SKIN_GAP`, the skin read with its hollows, `Trunk.raw`) and split
  where the body bends. Both are Caleb's picks from Gemini's looks
  (project folder `ronin-apex-redesign/`). Ronin (`frame_ronin`), "Wandering
  Blade", is lopsided on purpose: a smooth black cuirass edged in gold over
  three laced crimson lames, a big hanging guard on the left shoulder and
  only a small cap on the sword arm's, splints tied over wound indigo cloth,
  laced thigh panels and a knotted sash with short tails. Apex
  (`frame_apex`), "Slipstream", is thin white shells whose edges run on into
  each other from collarbone to ankle, a dark channel down the chest and one
  orange stripe that follows the lines. Their plates are drawn from curves
  (`ArmorModel.trunk_region`, `limb_region`, `trunk_ribbon`), edged with
  `edged` and lined with `line` (`GearShapes.bead`), and their finish is
  smooth lacquer and ceramic ("sleek", `GearShapes.mat`): finer grain and
  less wear than field paint, broken like any plate once hit.
  `tests/armor_sets_tests.gd` holds them to that. The launch worlds' own frames (Gemini's draft) each have one too: the Legion Rivet Plate (`rivet`, blue enamel), Smelter's Slag-Guard (`slag_guard`, soot and lit vents), the Basalt-Weave Parka (`parka`, quilted) and the Beacon Warden Harness (`beacon_warden`, pale ceramic and heat coils). A new frame gets a
  `FRAME_LOOKS` entry (a test checks it). Frames can be painted
  (DESIGN.md "Armor paints", Caleb's call): `ArmorPaint`
  (`core/visual/armor_paint.gd`) is a row of the colour keys only, held in
  a safe range (`ArmorPaint.SAFE`), laid over a look by `frame_style`, so a
  paint never changes stats, shape, metal, details or glow strength. A
  paint is a cosmetic item tagged "paint" (the Tailor sells the plain
  ones; earned ones are Relic loot from `WorldDef.warlord_paint` and a
  world's own tables, or an army's top-rank reward, `WorldDef.army_paints`,
  never sold or traded), unlocked as "paint:<id>" by
  `Economy.unlocked_outfits`, and the choice (frame look to paint) rides in
  the appearance's "paints", so `Human.player_look` checks it like clothing
  and it travels wherever a look does. It is picked at the base's armor
  stands (`HomeBase.PaintSwatch`, `paint_requested`, `show_paints`).
  Check by eye with
  `visual_check.tscn -- <dir> --armor-only`.
- Flight rig models (`core/visual/rig_model.gd`) are one size for both
  builds, hung snug by the fitter above. The plate a back rig rests on
  (`RigModel.HARNESS`) is a mid grey, never the pack's dark trim: dark, it
  reads as a gap between the back and the pack in a side view. Check by
  eye with `GEAR_BUILD=m` and `f` on `--gear-only`, and run
  `tools/armor_fit/gear_check.tscn` (0 clashes) after a rig model change.
  Their look is angular and tactical (Caleb's pick, in dark paint, our own
  design): hard-edged plates with chamfered edges, layered and lapped, and
  flat slot thrusters. No tubes, cylinders or round pods, and no fins that
  stick out backward (both Caleb's calls). They are cut with
  `RigModel.Cut` (`plate`, `hull`, `box`), each piece placed and painted
  into one mesh for each part that moves on its own (the pack, a
  thruster's "Vector" joint, each joint of a wing, a shoulder plate). All
  rigs wear one material (`RigModel.paint`): the colour is in the
  vertices, and a vertex's alpha below 1 glows (`vertex_paint` and
  `vertex_glow` in `gear.gdshader`, set by `Look._worn`; `PoseBaker` reads
  the paint for far bodies), so a new colour costs no draw. A folded wing
  pack draws 3 meshes, a jetpack 3, boots 7 and spread wings about 24;
  `flight_immersion` holds a worn rig to 28. A model is built once an item
  and copied from then on (`RigModel._kept`).
  Nozzles are scaled markers, so their flames are as flat as the slot.
  Weapons clamp to flush lock strips on the pack's own back face.
  A boot thruster's shell is laid on the leg it is on
  (`ActorSkin._work_out_fit`, `RigModel.fit_shell`): twelve flat sides,
  each as far out as the leg and its armor reach that way at five heights
  (`WornFit.reach_round`), so it follows the leg's shape a few millimetres
  off it, with the heel thruster set against the back of the leg. The
  shell meshes are kept by fit, so bodies in the same kit share them.
  `tests/rig_remodel_tests.gd` checks the build, the unfolding and the
  shell. Check close up with `--rig-close-only` (`--film` for the wings
  unfolding).
- Thruster trails (DESIGN.md "Thruster trails"): `RigTrail`
  (`core/visual/rig_trail.gd`) colours the flames of every rig worn, a
  glow and a core held in a safe range (`RigTrail.SAFE`), and never a stat
  or the flame's size. `Vfx.nozzle_flame` takes the trail and
  `ActorSkin._wear_rig` passes the body's (`rig_trail`); "" is the factory
  blue, and a chosen trail burns `TRAIL_DIM` as bright so its colour
  reads. A trail is a cosmetic item tagged "trail" (the Tailor sells the
  plain ones; the earned ones are Relic loot, never sold or traded),
  unlocked as "trail:<id>" by `Economy.unlocked_outfits`; the choice (one
  id) rides in the appearance's "trail", checked by `Human.player_look`.
  It is picked at the base's rig stands (`HomeBase.TrailSwatch`,
  `trail_requested`, `show_trail`), whose nozzles glow in it. Check with
  `tests/rig_trail_tests.gd` and by eye with `--trails-only`.
- Backpacks (DESIGN.md "Backpacks") are data: items tagged "backpack" in the
  optional `pack` loadout slot, with `capacity`, `weight` and
  `pack_size` stats. `Loadout.wear_pack` sets `Actor.pack_id` and the
  inventory's capacity (`Loadout.FIELD_PACK`, 12, with none); it scales no
  speed of its own: the pack and what is in it count toward the carry
  weight (`docs/systems/carry-weight.md`). `equip` wears the first and only
  carries a second; `refit` follows the kit at home. A smaller pack never
  throws items out: a pack over its capacity just takes no more. The pack
  is gear (`gear_items`), so it drops with you. It is not put on from the
  watch's pack list mid-life. It is not worn as a backpack (Caleb's pick,
  "Tiered": the back belongs to the flight rigs) but as storage on the
  body, `PackModel` (`core/visual/pack_model.gd`), each tier adding a
  piece in a new place so a load still reads from across a field
  (`PackModel.layout`): the Rucksack is two belt pouches behind the hips
  and a drop-leg rig on the left thigh (the right carries the holster and
  the frame's own pouch); the Hauler adds a chest rig, a placard of mag
  pouches that takes the place of the frame's own mag row
  (`ArmorModel.torso`'s `mags`, `ActorSkin.build_frame`); the Mule adds
  side pouches on the chest rig and a small lumbar pack low on the back,
  under any rig's harness, never up the back. Pieces are built like the
  armor, over the body's measured shape and stood out over the frame worn
  by its weight (`OVER_BELT`, `OVER_BELLY`, `OVER_SIDE`, `OVER_THIGH`), and
  never over a piece the frame has there: the placard sits over the belly
  between the belt and the chest plate (lower on a cuirass, whose two
  lower belly lames are left off under a chest rig), the side pouches
  below a cuirass's side plates, in the frame's
  colours (Trooper's with none, plus a slim belt of its own). `ActorSkin._update_pack` hangs each on the bone
  it moves with (hips, chest, the left thigh), rebuilt when the pack or the
  frame changes; only the lumbar pack is moved back by `_fit_worn`, over
  the frame's belt and back plate, and it is fitted before a flight rig,
  which goes over it (fitted after, it was pushed out behind the rig);
  what is fitted after (a helmet on the belt) goes over the other pieces. A gun slung on the back is strapped over the
  lumbar pack (`_wears_pack`). Merged like other worn pieces, shadowless
  when far, taught to the weapon arm with the frame (`_teach_arm`), and
  checked by `tools/armor_fit/gear_check.tscn` ("pack:<piece>"). The gear
  room hangs the whole rig as worn on hooks (`PackModel.display`,
  `BaseLayout` kind `pack_hooks`). Sold by the Outfitter (`ShopDB`). By
  eye: `--backpacks-only`.

- Armor shows what it has been through (`core/visual/plate_wear.gd`, one
  `PlateWear` for each `ActorSkin`, view only). It works from what every
  machine already has, the armor left and `Actor.hit_mark`, so nothing is
  sent for it and both views see the same. Up to four marks (`MARKS`) sit
  where the last rounds landed: a round is tried against the frame's own
  shapes as it lands (`struck`, a `TriangleMesh` for each piece made from the
  corners kept as it was built, one piece a pose, `GearShapes.solids`, never
  read back from the renderer), and any
  other hit is placed by its mark's zone and direction. Paint goes from the
  edges as armor drains. At none left the plates crack and char, the yoke
  gets the same laid over it, the frame's lights stutter and die, and
  `ShotFx.armor_break` throws pieces in the plate's own paint. The wearer
  hears "armor_lost" and their visor's display dips twice
  (`VisorHud.steady`, from `Actor.armor_broke`), in the glass and nothing
  over the screen. Whole armor is drawn in the worn surface
  below: a piece changes to `GearShapes.hit_surface` (`plate_wear.gdshader`,
  the same surface with the damage over it) at its first hit and back
  when its armor is full again. That material is shared by every body too, so
  damage costs no draw calls, each mesh setting its own `hurt` and marks as
  instance uniforms. Whole armor must never use it: every mesh drawn with
  instance uniforms takes room in a table a full battle would run out of. A cloaked body drops the damage while cloaked and
  a far baked copy never shows it. Pictures: `visual_check.tscn -- <dir>
  --plate-wear-only`. `tests/plate_wear_tests.gd`.
- A frame going on (`core/visual/frame_draw_in.gd`, one `FrameDrawIn` for
  each `ActorSkin`, view only). When `Actor.frame_id` changes on a body that
  has been in view a second (`dressed_after`, so a deploy or an arrival is
  silent), the new pieces digitize in under a summoned weapon's light, chest,
  belt, arms, then legs (`STARTS`), in under 0.7 s, and "armor_on_<weight>"
  latches with them; the latches in the sound are timed to `STARTS`, so
  change both. Taking armor off with none in its place is only heard
  ("armor_off"). It delays nothing: the armor counts at once, as before, and
  every machine works it out from the frame it is told of, so nothing is
  sent. It costs nothing but while it runs. Pictures: `visual_check.tscn --
  <dir> --frame-on-only`. `tests/frame_sound_tests.gd`.
- The worn surface ("Field-worn", the look Caleb picked for the guns). Every
  piece `GearShapes.merge` makes (armor, yokes, helmets, packs) is one draw
  in one material shared by all of them, `GearShapes.worn_surface`
  (`armor_surface.gdshader`): paint worn to metal on the edges in bites,
  dirt in the seams, cloth that fades, and a fine grain by what a part is
  made of. A part is still asked for with `GearShapes.mat` or `glow`;
  `GearShapes.surface` turns that into what the shader reads from the
  vertices: the paint (colour), what it is made of (`KINDS`) and how worn
  (the colour's alpha), dirt, openness, roughness and metal (CUSTOM1), and
  how far it is from the piece's outward edges (CUSTOM2). Edges are found
  from the shape, so a new way to build a plate marks nothing. How worn a
  frame is is one number, "wear" in `ActorSkin.FRAME_STYLES`
  (`GearShapes.WEAR_USUAL` without one); shins and thighs pick up dirt too
  (`ArmorModel.SOIL_SHIN`). A new kind of part is a row in `KINDS`, one in
  each table of `armor_surface.gdshaderinc` (the same order) and, for a new
  grain, a square in `tools/materials/armor_detail.py`. Working it out takes
  a frame's pieces about a quarter of a second, so a worker does it
  (`Unfinished`): a piece made on the spot is drawn plain in its paint until
  then and its mesh is changed in place, and one made for a body in play is
  not put on before it is whole (`smooth-trips.md`, "What a body puts on").
  Anything that reads such a mesh's corners once and keeps them calls
  `GearShapes.settle` first. With "Fine surface detail
  on gear" off it is flat paint and samples nothing. Pictures:
  `visual_check.tscn -- <dir> --armor-only`. `tests/armor_surface_tests.gd`.
- Gear finishes. Gear is asked for in flat
  materials (`GearShapes.mat`); a material asked for with a finish ("plate",
  "fabric", "webbing", "rubber", `GearShapes.FINISHES`) gets that surface's
  texture laid over its colour: painted plate with scratches, dents and
  chips worn through to bare metal, woven nylon, strap webbing, rubber.
  Merged gear wears the surface above instead, so on armor these are seen
  only on a piece left unmerged.
  The maps are made in Material Maker from the graphs in `tools/materials/`
  (its README says how to re-export them) and live in
  `assets/textures/gear/<finish>/`. They are neutral grey, projected three
  ways in the piece's own space (no UVs needed, and the texture rides with
  the bone), and the colour, roughness and metal are divided by each map's
  measured mean, so a paint keeps its average shade and only gains detail.
  A plate's chips (its `Mask.png`) are bare metal laid over after the
  paint's tint, so they read bright on any paint, and wear about half as
  much on near-black paints (`GearShapes.chip_strength`). Finishes are view only:
  a headless server loads none (`GearShapes.drawn`). The "Fine surface
  detail" setting (`GameSettings.surface_detail`, off on the Low and
  Lowest picks) switches them on every material at once
  (`GearShapes.set_detail`); off, gear is its old flat colours at no cost.
  Pack guns wear two more, through `gear.gdshader` (`Look.GUN_FINISHES`,
  `Look._weather_model` with `finishes`): their dark frames gunmetal, their
  light shells polymer, scaled to the gun's fitted size and switched by the
  same setting (the `gear_detail` shader global, `Look.set_gear_detail`).
  Our own guns (`Verge_*`) wear a baked surface of their own
  (`Look.gun_surface`, `docs/systems/guns-and-feel.md`), on the same setting. The same shader dresses pack props
  (`Look.prop`, `Look.prop_finishes`: "rustpaint", painted metal gone to
  rust, unless `PROP_FINISHES` names cloth, plastic or rubber, or nothing)
  and vehicles (`Look.vehicle_finish`: paint "carpaint", bare steel
  gunmetal, rough trim polymer, glass none). A finish's tile is in metres
  as the piece stands: the scale is taken from the mesh's own space
  (`Look._relative`), so a fitted prop or a gun under a node scaled 100
  still tiles true. A prop bigger than `Look.PROP_TILE_SIZE` wears its
  tile that much larger, so a wreck's weathered patches don't repeat in a
  grid. Rusted paint's colour, roughness and metal are divided by its
  paint's means, not the rust's; in `gear.gdshader` the colour is divided by
  the map's own last mip, read the same way as the map, so it keeps its
  shade on every renderer.
  Adding a finish: a new graph, its maps, a `FINISHES` row with the means
  `texcheck.ps1` measures (albedo in linear light), and pass its name to
  `GearShapes.mat`.
