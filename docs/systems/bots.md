# Bots and armies

Rules for armies, commanders, kinds, doctrine, group fights, senses, grudges, cover and melee bots. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- The enemies switch (`Raid.enemies`, the stability pass). One flag turns
  every world's enemies off: the army (`Raid.army_size()` is 0, so
  `bot_target`, bosses and guards see an empty world, as with `--bots 0`),
  respawns and reinforcements, rival raiders, and the events that bring
  bots (warlord, convoy, airship and its Sky Leviathan). Caches, vehicles,
  weather and supply pods carry on. `Main` reads it at boot
  (`Raid.enemies_wanted`): `--enemies` / `--no-enemies`, then
  `ARES_ENEMIES`, then a `--bots` count over 0, then the project setting
  `ares/stability/enemies` (on; it was off during the stability pass and
  came back on once each world had its own roster, pockets and budget). The test
  runner and the benches keep enemies on and set `ARES_ENEMIES` for the
  servers they start. In a solo world the dev console's `enemies on|off`
  flips it live. Never delete an enemy system to get a quiet world: gate it
  on `Raid.enemies`. The arena's gladiators and the race's AI riders are
  that venue's rules and are not switched.
- The enemy budget (with enemies on). `Raid.enemy_cap` is the most
  enemies a world holds at once, all counted (`bots`): the army takes
  `army_size()` (its `bot_count` up to the cap, leaving room for the map's
  bosses and guards and the world's raiders (`WorldDef.raider_count`) but
  never under half the cap), and broods, keeper adds and raiders wait for
  `enemy_room()`. A respawn or reinforcement asks `_army_may_grow()`, which
  also keeps the places of raiders and bosses still to come. An event that
  brings bots makes its own room (`_make_room`): soldiers no player is
  within `STAND_DOWN_CLEAR` of, or being fought by, leave quietly, and the
  army fills up again once the event is over. If too few can leave, a
  scheduled event waits up to `event_lifetime` while the army sends nobody
  new. On Ashfront the 24 are 19 soldiers, a boss and 4 raiders, or 16
  soldiers with a warlord and escort. A new thing that brings enemies must
  get its places the same way, or the army fills them first. `Raid.near_full_cap` lets only that many of the bots in
  full-detail range of a player run every tick (`_tick_detail`); the rest
  there take every second tick. `Main` reads `ares/stability/enemy_cap`
  (8, from the frame bench on an RTX 5070: Ashfront holds about 58 fps at 8 bots and 30 at 60) and `ares/stability/enemies_full_detail` (12), or `--enemy-cap <n>`
  / `ARES_ENEMY_CAP`; 0 is no cap, and with no enemy cap there is no near
  cap either. A world may hold its own budget in place of the project's
  (`WorldDef.enemy_cap`, read through `Raid.enemy_budget()`, only while
  the project's cap is on): 24 on Ashfront (frame bench on an RTX 5070,
  seed 7: about 58 fps at 24, against 50 before far bodies were posed less
  often and parked vehicles rested; the processor, not the graphics card,
  sets the pace),
  12 in the Marsh, Dune Sea and Rift. The tests and benches run without a budget unless a bench is
  given `--enemy-cap`. Raise the cap only with a frame bench showing the
  frame steady at the new count.
- Bot armies. A "spawn_bot" marker may name a faction (meta "faction");
  the `Raid` sets it on the bot before `WorldDef.equip_bot`, and `NetSession`
  sends it so a client builds the same soldier. Where
  `WorldDef.bots_contest_sites` is on, `Raid._tick_orders` has each
  faction's commander (`WarCommander`, DESIGN.md "Army commanders") give its
  orders through `BotBrain.post_to`: a garrison on every site it holds and
  fireteams (`BotBrain.team`) spread over the objectives worth most, never
  all one way and never a player. Reinforcements follow
  the war: `Raid.bot_target()` is `bot_count` plus a share of
  `WorldDef.war_reinforcements` by `war.intensity`, new bots join the faction
  with the fewest alive, and extra bots are not replaced once it cools.
  A world caps rare kinds with `WorldDef.bot_allowed` (authority only: the
  `Raid` rolls a turned-away bot again from a new seed, so clients only hear
  of the kept seed). Ashfront's kinds (meta "kind": soldier, heavy, exo,
  walker, and each army's own, the Legion marksman and the Tide runner;
  DESIGN.md "Heavy units", "The enemy AI pass") come from the seed in
  `equip_bot`, and each army fights its own way (`DOCTRINE`, as metas:
  "range" the distance it keeps, "fall_back", "hunters" added to the
  ring's, "flankers" 2 for a pincer from both sides, `SquadBoard.flank`'s
  cap, and "breaks_at", the share of its fireteam lost before the rest
  break off, counted by `BotBrain.set_team` and `ally_down`, which the
  `Raid` calls on a death, `_tell_team`); a big
  body is `Actor.set_stand_height` (capsule, hit tests and eyes follow
  `body_height()`), a weak spot `Actor.rear_damage_mult` (paid on its baked "weak" zone, docs/systems/hit-zones.md, or from behind where it has none), and a gun that
  must hold a lock first `BotBrain.lock_time` (meta "lock_time"), whose
  tracking beam every view draws from the held aim (`ActorSkin._update_beam`). Bots
  killing bots only simmer the meter (`WarDirector.report_battle`, capped at
  `battle_ceiling`); only players take it higher. World-event bots
  (`Raid._event_bots`) are outside all of this, and so are rival raiders
  (`Raid.raiders`, `WorldDef.raider_count`, DESIGN.md "Rival raiders"):
  bots that play like players, each a side of its own ("raider:<name>"),
  wearing a real kit from `WorldDef.raider_kit` put on with `Loadout.equip`
  (never `equip_bot`). A client builds one from that kit (`spawn_bot`'s
  `kit`), not from the seed. The `Raid` sends them on errands
  (`BotBrain.go_to`) and signs them out; armies never order them.
  Nobody attacks a person throwing a finishing blow
  (`MeleeWeapon.is_finishing`, asked in `_may_attack` before the ring and
  `point_blank`), and a bot whose own guard is broken (`Actor.broken_left`)
  only crouches where it stands until it is up again.
  Group fights take turns (Caleb's call, DESIGN.md "Group fights"): only
  `BotBrain.attack_slots` army bots shoot or swing at one person at a time
  (`BotBrain.RING_SLOTS`: 1 outer, 2 middle, 3 core; `take_slot`, keyed by
  the target, held `token_hold` and passed on after `token_beat`). A bot
  without a slot keeps its gun on the target and holds fire, crouched in
  cover from the target's eyes (`_find_cover`, a few ray probes every
  1.5 s) or, past the outer ring, working round a flank. Return fire
  (`return_fire_time`, not for a kind with the meta "holds_turn",
  Frostline's Wardens) and anything inside `point_blank` skip the queue,
  and bots fighting bots are never rationed (`BotBrain.is_person`); nor is a
  bot on a vehicle's mounted gun (a weapon marked "mounted"), which fires
  out to `MOUNTED_REACH` whatever its kind's own reach, keeps that gun in
  hand (`_primary_index`) and, riding, watches all round. Spotting
  takes longer far off and against a crouch (`notice_mult`), and the gun
  comes up halfway through the reaction with a bark heard nearby
  (`ActorSkin._update_bark`) before the first shot. Measure with the duel
  bench's `--group 2,3,5` (and `--slots off` to compare).
  Bots react only to what they sense (DESIGN.md "Enemy senses and squads",
  Caleb's "everyone converges on me"): sight, a person's noise (shots,
  `Combat.noise`, told nearest first; footsteps, engines and a flight
  rig at work as far as it carries, `BotBrain.noise_of`,
  `FlightRig.noise`), a hit and a squadmate's callout (`_call_out`, a
  snapshot when the spotter raises its gun). What they learn is a place,
  never live tracking: a lost contact is searched for (`_lost`) and let go.
  A world gives a kind its own senses with metas set in `equip_bot`
  ("sight", "fov", "reach", "far_notice"; how it fires, "burst" and
  "slots"; and how it hunts, "tracker", "preys_on_cold", "shuns_warmth",
  "storm_bold"; DESIGN.md "The enemy AI pass"), never a second brain. A
  storm-bold kind (the Dune Sea's burrowers) is the one a storm helps: its
  sight and leash grow by that share of the storm's strength where it
  stands (`BotBrain.storm_boost`), and the storm never cuts its sight. A
  "trail" meta makes the Raid leave a hurting cloud where the bot walks
  (`Raid._tick_trails`, the Rift's Magma Crawlers). A tracker follows
  the freshest mark in `Raid.tracks` near it to where the mark was laid,
  never to the person (`BotBrain._sniff`, through `_sensed`), and a bot
  that shuns warmth neither targets anyone in a "warmth" ring nor walks
  into one (`BotBrain.in_warmth`, `_outside_warmth`). Any gun with a
  "lock_time" meta draws its tracking beam. Smoke hides people from bots as it hides them from
  eyes: anything a player cannot see through is a cloud in `Raid.smoke`
  (`Smoke.add`, authority only; a shell leaves one; a map's
  "smoke_screen" markers stand for good, `Smoke.add_standing`, laid by the
  `Raid` at the start), and bot sight asks
  `Smoke.blocks`, never a view. An army remembers a player for one life
  (`WorldDef.grudge_factions`, `Raid.grudges`, authority only): hurting
  its bots raises its grudge, time fades it, death clears it, and over
  `grudge_hunt` the `Raid` sends its nearest few after where that player
  roughly is (`BotBrain.hunt_grudge`, through `_sensed`, so the hunter and
  leash limits hold). The player is told only which army
  (`Actor.hunted_by`, `NetSession._hunted`, the visor's tag
  `VisorHud.hunted_text`).
  Army contracts (DESIGN.md "Army contracts"): a player may sign on with
  one of `WorldDef.contract_armies` for one life (`Actor.allegiance`, set
  only by the authority's `Raid.sign_on`). Whether a bot counts someone
  as its own is `BotBrain.friendly` (its faction, or a player signed on
  with its army), never a bare faction compare, so targeting, hearing and
  hunting all skip a contractor; `Combat.deal` stops the army's damage to
  them, while theirs to it is allowed and is a betrayal past
  `WorldDef.betrayal_damage` (`Raid._own_fire`, `betray`: the army's whole
  `grudge_cap`, and no signing back on that life). The other army keeps
  at least `rival_grudge` against them (`Raid._rival_floor`), so it hunts
  them through the grudge rules above. An officer hunt marks an existing
  soldier (meta "officer", `Raid._mark_officer`, `_tick_officers` every
  `OFFICER_EVERY`, only over the contractors). Nothing here scans the actors:
  the checks ride on the ones bots already make, so it costs nothing
  against the enemy budget.
  Battles follow the ground (DESIGN.md "The enemy AI pass", step 4): with
  its orders the `Raid` sets each soldier's style from
  `WorldDef.ground_at` and `ground_styles` (`BotBrain.set_ground`, always
  laid over the bot's own numbers), keeps `line_share` of an army on its
  "line_post" markers (`_man_lines`, "line"), has a team ring a manned
  enemy site for `siege_time` before storming it (`_besieging`,
  `_siege_spot`, "siege"), and a strongpoint marker's "hot_at"
  (`Strongpoint.hot_at`) keeps every team off it until the war is that
  hot, then sends only `WorldDef.elite_kinds` (`WarCommander.plan`). A
  bot on foot that gets nowhere jumps and steps aside
  (`BotBrain._climb_out`). Once a walking bot's path has run out it
  heads for the path's real end and stops within `ARRIVE_STOP`, never
  straight on at a goal past a drop. A bot with the meta "edge_guard" (a
  world with deadly drops sets it) also has its goal and patrol points
  moved onto the navmesh (`_onto_nav`), and checks each step stays on
  it (`_keep_on_ground`, one closest-point query a step), sliding along
  the edge instead. Paths: Godot finds a path's two end polygons by
  checking every polygon of every region the query may use, so a query
  over a whole map-sized mesh costs in proportion to the map, not the
  distance (about 2 ms on Ashfront's 31,000 polygons, and it was most of
  the slowest game ticks). A map bakes its mesh with `await NavTiles.bake`:
  at once on a server, and off the frame while a solo world goes up under
  the lane (`smooth-trips.md`). `Raid` cuts every baked mesh of 3,000
  polygons or more into 48 m tiles right after `bake_navigation`
  (`NavTiles.split_all`: a `NavigationRegion3D` a tile under the baked
  region, which is switched off; the tiles share their border points, so
  paths cross them as before). A bot searches its own paths
  (`BotBrain._find_path`, no `NavigationAgent3D`) over only the tiles
  within `PATH_MARGIN` (24 m) of the path's two ends (`NavTiles.around`),
  with no polygon cap since that ground bounds the search: about a fifth
  of the cost. A path that ends short of a goal further than that is
  searched once more over `PATH_WIDE_MARGIN` (72 m); a bot never asks
  again for the same goal from the end of a path that fell short of it
  (`_path_partial`), since the answer is the same and Godot logs "It's not
  expect to not find the most reachable polygons" when the start is
  already the nearest reachable point. Closest-point lookups
  (`_onto_nav`, `_keep_on_ground`) ask only the tiles round the point
  (`NavTiles.closest_point`). A pushed bot more than `PATH_OFF` (5 m) off
  its path asks for a new one. Every bot in the process still shares
  `PATHS_PER_TICK` new paths a physics tick (`_path_allowed`): one over
  the budget asks again next tick and walks straight meanwhile. Anything
  new that searches the navmesh asks `NavTiles` for the ground near it,
  never the whole map. `tests/nav_tiles_tests.gd` checks that tiled
  paths and lookups land where whole-map ones do.
  Only a few act on it, through `SquadBoard` claims (static, with an
  expiry, like the slots): `noise_lookers` go to look at one person's
  noise, `RING_HUNTERS` army bots may leave their ground to hunt one person
  (`_may_close`), one bot flanks them, and no two take the same cover. A
  chase never goes past `leash` beyond a bot's post. A new way to send a bot
  after a person goes through `_sensed`, never by setting its state.
  Cover is chosen by the attacker's angle (`_find_cover`), bots peek and
  move up cover to cover (`_advance`), the slot holder pins a person who
  ducks (`_suppress`), a badly hurt soldier falls back (`_fall_back`), and
  a bot runs from a round about to burst (`Gun.live_rounds`, `_think_danger`).
  Melee bots fight like people (DESIGN.md "Melee bots"): held heavies,
  feints (a charge that switches side and lets go as a light) and
  dash-strikes by ring (`BotBrain.RING_HEAVY`, `RING_FEINT`, `RING_DASH`),
  and a strike into an opening once it has its breath back (melee.md "Speed
  follows weight": the breath after a swing, and turns in a crowd); inner rings press on after a light into
  a string's ending now and then (`RING_STRING`, `_press_on`: a held
  heavy, or a late cut into a guard held up) and rest longer after it;
  they press the same buttons a player
  does (`_start_attack`, `_carry_charge`), the weapon ability too
  (`_wants_ability`: a hammer pounds a crowd, a sword counters a swing
  coming, an axe hooks a raised guard, a knife steps behind and a hook
  blade trips now and then; no bot vaults). How often a bot guards,
  parries, holds a heavy, feints, kicks and dodges is its ring's chance
  times its world's meta "melee_style" (`BotBrain.STYLE_KEYS`,
  `_take_melee_style`; a world builds it from its doctrine and the kind
  with `BotBrain.melee_style_of`, so the core names no kind; Ashfront's
  `DOCTRINE` "melee" and `MELEE_KIND_STYLE`, the Dune Sea's and the Rift's
  roster metas); a style scales a chance, so a ring the design keeps at 0
  (outer-ring feints) stays 0. A swing a bot reads and means to meet holds
  its own next swing until the guard has gone up (`_read_left`), a read
  during its own charge lets the charge go for the guard, and against a
  blade nothing else holds the guard back after a swing (`_guard_delay` is
  for guns only), or the bot is always mid-windup when its guard is due.
  Of the swings it reads, `parry_share` are met at `parry_lead` (a parry),
  the rest at `guard_lead` (a timed block). A foe stepping in is met with
  a swing at once only when the bot is not closing too, else a reaction
  later (`stop_hit_delay`), or two closing together both swing on one tick
  and only clash; for the same reason each swing
  against a blade is let go at a distance of its own (`strike_at`, a share
  of the reach rolled per swing; a gunner is struck as soon as it is in
  reach). A bot learns its foe's habits (Caleb's ask): it keeps the
  kinds of the foe's last `habit_memory` swings (`_foe_swings`, cleared on
  a new contact), and the more of them are one kind, the more often it
  reads that kind and parries it (`habit_share`, up to `habit_gain` on its
  `guard_skill` and `parry_share`; kicks the same, where they are
  answered). Blades waiting their turn on a person (`_wait_turn_melee`)
  keep to a ring `wait_gap` past their measure, fanned across the
  person's front `ring_spread` apart in the order they joined
  (`_hold_ring`, the static `_ring`), never stacked behind one another or
  out of sight behind the person. Checks: `melee_habit_tests.gd`,
  `melee_group_tests.gd`.
  Check by eye and in numbers with `visual_check.tscn -- <dir>
  --melee-duel-only` (its `paths.csv` logs guards, charges, windups and
  each parry, block, feint, clash and hit) and `melee_bot_style_tests.gd`.
  A blade in reach beats a rifle
  (Caleb's call): an army gunner cut by a blade flinches
  (`BotBrain.melee_flinch`, its aim and trigger only, never a player's)
  and gives ground from one (`blade_backoff`). Measure with the duel
  bench's `--melee <blade id>`.
  A blade that plays like a person (`uses_kit`: the reference, a rival
  raider) closing on a gunner bounds from cover to cover (`_bound`,
  `_find_bound`, Caleb's pick "Cover to close the gap"): it sprints for a
  spot the gunner's eyes cannot see crouched (the far side of a body near
  the way, found with one shape query; a dip in the ground; a smoke
  screen), at least `bound_gain` nearer and at most `bound_reach` away,
  ducks there `bound_pause` and goes on; inside `bound_until`, or with
  nowhere nearer, it charges. It looks again at most every 0.5 s, never a
  tick. Measure with the duel bench's `--group 3 --cover`.

## Under fire

A gun bot answers gunfire, not only blades (`BotBrain._under_fire`, from
`_on_damaged` when the round came from someone holding a gun):

- It flinches: aim knocked off, trigger held for `shot_flinch` s, then its
  aim `shaken_mult` looser for `shaken_time` s, both less for a sharp bot.
  At most once every `shot_flinch_every` s, so a fast gun never pins it.
- By skill (`shift_chance`) it moves, at most once every `shift_every` s:
  to cover within `shift_reach` (one `_find_cover`, a handful of rays) and
  down behind it, else a hard strafe the other way, from the hip.
- Kinds that stand their ground (`_stands_ground`: heavy, exo, walker,
  bosses) do neither.
- Each burst and pause has its own length (`burst_jitter`, `pause_jitter`
  times the kind's `burst`), so the rhythm cannot be timed.
- Up close (`close_sense_range`) it may push in from the hip
  (`_rushes`): always on a foe who is reloading, else by a roll per
  contact (`rush_chance`), never at a blade, never while falling back.
  Caught reloading up close with a blade on its belt, it draws it
  (`_draw_blade_close`) and puts the gun back up once the foe is off.

All of it runs on the brain's own ticks (`Actor.ticks_now`), keeps its
times in physics frames (a hit can land between a thinned bot's ticks),
rolls on the brain's seeded `_rng`, and adds no per-tick scan.
`tests/bot_under_fire_tests.gd` checks it on the Test Range.

## Searching for who is near

A bot's target search (`BotBrain._find_target`), its tracking (`_sniff`),
the hammer's crowd check and the noise a shot makes (`Combat`, the nearest
bots that go to look) ask `ActorIndex.near(tree, at, radius)` for the
bodies round a point instead of scanning the whole "actors" group: the
grid (`core/actor/actor_index.gd`, 24 m cells) is built once a tick on
the first ask, rebuilt at once when an actor enters or leaves the tree,
and hands bodies back in the group's own order with `SLACK` metres spare,
so each caller keeps its own exact distance checks and tie breaks and
finds what a full scan would. A new search by where bodies stand now uses
it too; one by lag compensation's rewound positions (`Combat.sweep`'s
`seen`) still scans the group. `ActorIndex.enabled = false` hands back the
whole group, for comparisons (`tests/actor_index_tests.gd`).

A bot searches every `BotBrain.THINK_EVERY` (0.2 s), and one nobody is
near (its body thinned past `Raid.half_detail_range`, `tick_every` over
2) every `far_think_every` (0.6 s): no player is close enough to see it
react a moment later, and the search is a brain's dearest step (on a
120-bot Ashfront it took the searches from 2.1 to 0.9 ms a frame).
`tests/bot_think_rate_tests.gd` checks both.
