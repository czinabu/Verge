# Worlds and the war

Rules for death rules per world, renown, the war director, weather, the planet kit, terrain, collision, strongpoints, drops, world heat, shelling, world events, the life log and risk zones. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- How harsh death is belongs to the world, not to `Raid`. With
  `WorldDef.keep_gear_on_death` a dead player drops only the backpack and the
  equipped gear returns in the result's `kept`. A gentle world pays for that
  with basic loot tables; rare gear stays in the PvP world. With
  `WorldDef.death_drops_scrip` (Ashfront, DESIGN.md "Scrip piles", Caleb's
  call) a death drops no gear: the authority's `Raid._drop_pile` leaves a
  scrip pile (a `LootContainer` with `pile`) worth what a trader pays for
  everything lost (`Economy.sell_price`; a bot's by `bot_pile_share`,
  growing with `war.intensity` by `pile_war_bonus`), plus the carried scrip
  and any bounty, beside one bonus item from the pack (`Raid.pile_bonus`,
  never worn gear) and any artifact, which drops as itself. Any player
  grabs it by running over it (`Raid._tick_piles`); `NetSession` sends a
  pile's scrip and bounty with the container. Visors mark piles near you
  (`VisorHud.nearby_piles`). The insured item is recalled before the pile
  is counted.
- Renown (`core/progression/renown_ledger.gd`) is decided by the `Raid`'s
  ledger and nowhere else. It is kept per owner key (`add_player`'s
  `p_owner`: the account id online), never per name, so it carries across a
  player's lives. Session renown is at stake on death; lifetime renown only
  grows, sets the rank, and travels home in the result's `renown`. The
  public part (rank, streak, bounty, exposed, marked) is copied onto the
  `Actor` for views to read, and news for everyone goes out on
  `Raid.war_feed`. Tune it with the ledger's vars.
- The war director (`core/war/war_director.gd`, `Raid.war`) is the server's
  read on the fighting: war intensity from 0 to 1 and where its centre is.
  Only the server ticks it; clients get the values from `NetSession`. The
  `Raid` passes them to the map as the metas `war_intensity` and
  `war_centre`, and that is all `Look` knows: a map that hands
  `Look.atmosphere` a second, war mood has its sky blend towards it. A world
  scales the meter with `WorldDef.war_scale` (0 keeps it quiet). New stakes
  that follow the war (reinforcements, events, loot) read `Raid.war`.
  Only a player killing a player heats it as PvP (`player_kill_heat`); a
  player killed by bots counts as a bot kill, so dying again and again in
  a solo life cannot drive the war to all-out on its own.
- Weather (DESIGN.md "Weather: ash storms"): a world with
  `WorldDef.weather_kind` ("ash" Ashfront, "snow" for Frostline's
  whiteouts, "rain" for the Spore Marsh's rain storms, "sand" for the Dune Sea's
  sandstorms, which also bury salvage fields, see `dunes.md`) has storms crossing its map one at a time, a `Weather` cell
  (`Raid.weather`) on `weather_path`, tuned by `WorldDef.weather_*`. Only
  the authority ticks it; a client is sent the cell
  (`NetSession._weather`) and only carries it on (`Weather.advance`).
  Anything a storm changes asks the cell where it happens, never a flag:
  bot sight (`BotBrain._find_target`, `sight_between`), scan reach
  (`Visor`), how far shots and footsteps carry (`Gun.shot_carry`,
  `BotBrain._find_target`), how fast guns foul (`Gun.foul_rate`,
  `fouling_at`, `weather_fouling`), gusts on a flying rig
  (`Actor._take_gusts`, the rig's `gust_mult`, a function of position only
  so it predicts), the cold (`cold_at`), tracks (`weather_wipes_tracks`)
  and army pushes (`Raid._army_target`, `weather_pushes`). Frostline's
  whiteouts (`weather_kind` "snow") add the blizzard: the driven air
  comes in gusts (`WeatherView.gust_now`, view only), a map that offers
  `weather_ridges` gets spindrift off those edges where the storm is
  (`WeatherView._place_drifts`, a kit with "drift"), and bodies on the
  ground lean into the wind (`Locomotion._wind_pose`). Thermal already
  ignores fog, so it sees through a storm. What it looks like is
  `WeatherView` (view only, the same in both views): the wall, the driven
  air round the camera and the wind. The wall is a front with no hard
  edge: two layers of a steep dome (`WeatherView.dome_mesh`,
  `storm_wall.gdshader`) that fade where seen edge on, are gone over the
  crown, go soft against the ground (the depth buffer) and thin from 80 m
  to 20 m from the camera, plus one draw of billows heaped round its
  shoulder and crown (`storm_billow.gdshader`, laid out with their own
  RNG). It stands at `WALL_REACH` (0.8) of the radius, inside the cell's
  soft edge, so the storm's haze has begun by the time the wall thins
  away; and it keeps out of the world fog (fading out from 700 m on its
  own) so a coming storm reads as a dark mass, never washed out. Check it
  by eye with `--storm-front-only` (`--cost` prints its GPU time). It
  also sets the map's "weather_here" meta, which blends `Look.atmosphere`'s storm mood in and lowers the fog floor
  (`Look.weather_cover`, `soften_weather`: gone by about 70 m at the heart,
  Caleb's pick); an ash storm also settles ash on the visor glass
  (`VisorHud._draw_ash`, `ash_settling`: glass only, the middle kept clear).
  Flying fast through any storm, or through the cold, the weather streaks
  across the glass in its own streak colour (`VisorHud._draw_streaks`,
  `streaks_wanted`: from `streak_from` to `streak_full` m/s, the storm's
  strength or `streak_cold` in the cold, first person only). Told in the world only: the visor's heading tape
  ("storm"), the watch map's ring and zone line, the plaza's heat signs.
- The planet kit (DESIGN.md "Planet kit", `core/world/planet/`): a
  `PlanetType` is a kind of planet as data (sky, calm and storm light,
  ground shape and surface, horizon, weather, props) and never names a
  world. A world stands on one with `WorldDef.take_planet(id)` first in
  its `_init`, which sets `WorldDef.planet` and the type's rule defaults
  (`PlanetType.rules`: `cold`, `shot_carry`, `planet_grip`, which
  `surface_grip` falls back to, and `snow`, which `on_snow` answers from); only those and the ground's shape
  (`PlanetTerrain`, thread safe) reach the simulation, the rest is view
  only through `Planet` and a no-op headless. Each ground layer wears a
  CC0 scan named in `PlanetType.surfaces` (detail only: the recipe's
  colours keep the hue; its gloss and how its repeats are broken up:
  `surface-detail.md`). A type's `smoke` lays low battle smoke over the
  ground (`Planet.GroundSmoke`, a volumetric fog box that follows the
  camera, thicker with the war and in a storm), off with
  `GameSettings.ground_smoke`; its "scatter", "sun" and "glow" make it
  glow toward the sun, show the sun's shafts and burn low down, and a
  map's lamps light it with their own `light_volumetric_fog_energy`
  (Ashfront's fires). A type's `cycle` turns its light slowly
  through phases and back (`Planet.SkyCycle`, view only, on the wall
  clock so every machine shows the same sky with nothing sent): each
  phase lays sky uniforms and calm mood keys over the type's own, blended
  in steps only when the blend has moved a visible step (a write redraws
  the sky's light map), handed to the `WarMood` as its calm so a storm
  still lays over it, and sets `Look.night`. Lights that come on at night
  are in `Look.NIGHT_GROUP` (full energy in the meta `Look.NIGHT_ENERGY`;
  one that also shines by day, a vehicle's headlight, keeps its day energy
  in `Look.NIGHT_DAY` and a spot's day and night reach in
  `Look.NIGHT_RANGE`, so headlights throw further in the dark)
  and glows are `Look.night_glow`; a map lights a lamp model with
  `Look.light_lamp`, hangs lit signs with `Look.neon_sign` and wets a
  road surface by night with `Look.wet_at_night` (drawn lighter too,
  `Look.night_road_lift`, so the road reads in the dark), and makes
  their posts solid itself. Each night light fades out past
  `Look.night_light_reach` and casts no shadow. A map's far ring (`Planet.horizon`) is
  built from the same `PlanetTerrain` as the map's own ground (its `field`
  and all), or it stands over the map's edge (a map whose edge is not one
  height all round joins it with `PlanetTerrain.meet`, as Frostline does); `smooth` blurs it for a
  ground of short, sharp features (dunes, terraces). A map works its numbers
  out with its ground, before the trip (`Planet.horizon_arrays`), and
  hands them over. Check by eye with
  `planet_check.tscn -- <dir> [type ids]`.
  Rocks a type scatters (`boulder`, `slab`, `outcrop`) are scans
  where `PlanetProps.SCANS` names one (CC0 from Poly Haven, and the
  outcrops' `cliff_*` CC0 Blender cliffs built by
  `tools/blender/props/build_cliffs.py` using shared `Rock051`/`Rock060`
  CC0 maps, `PlanetProps._scan_of` falling back to the kind's other scans;
  `assets/props/rocks/`, made with
  `tools/rocks/ph_to_glb.py` and thinned with `tools/rocks/rock_lods.gd`
  to a metre across, standing on y = 0, at most about 5,000 triangles),
  and the made rock where it is missing. A scan wears the ground's own
  material plus its own normal map and grain (`Planet.scan_material`),
  so it takes the planet's colour, snow and ash. An entry's `min_slope`
  keeps a prop to steep ground and `sink` buries its foot; an `outcrop`
  is a cliff-sized rock and stands only past the map's edge (`out`
  >= 1), where nobody walks into it, so it needs no collision. A sky
  body with `body1_cracks` is drawn broken: rifts that burn, a bite out
  of its edge and a ring of dark debris. Check the rocks close up with
  the `<type>_rocks` shot and the body with `<type>_body`.
- Models made outside the repo (ChatGPT's Blender scripts, `astra-pilot`
  in the project folder; their scripts under `tools/blender/astra/`) come
  to a spec: a `.glb`, Y up, metres, standing on its origin, faces named
  for kit materials (`Look.building_material`), levels of detail as
  `<Name>_LOD0`, `_LOD1`, `_LOD2` and collision guides as `<Name>_COL...`
  boxes. `Look.authored_lods` drops the guides and draws each level from
  where the one before stops, distances the detail setting never scales
  (`Look.OWN_LODS`), so levels never leave a gap. The world builds the
  solids itself from the guides (copied into the map's constants, checked
  against the model by a test), so a server needs no model. In use: Ashfront's Forge, the
  Concourse's world gates and Frostline's warm beacons.
- Built surfaces (walls, blocks, floors) are `Look.surface(kind)`: a
  texture set from `Look.SURFACES` drawn world-space triplanar by
  `surface.gdshader`, tinted per world. Most sets are CC0 scans; "concrete"
  (`ConcreteCast`: formwork joints on a 1.5 m grid, tie holes, stains) and
  "metal" (`SteelWorn`) are made for the project in Material Maker
  (`tools/materials/`, its README), each with a roughness map, and keep the
  average colour of the scan they replaced so every world's tints still
  hold. Compare them with `visual_check.tscn -- <dir> --surfaces-only`.
- Open ground is a `Terrain` (`core/world/terrain.gd`): a heightfield with
  collision and a mesh that knows nothing about any world. A map on one
  offers `ground_height(x, z)` and the `Raid` stands spawning actors on it
  (`Raid._stand`). A heightfield is a surface, not a solid: anything that
  moves an actor by setting its position (a blink, a teleport) must put the
  feet back on the ground, or the actor falls through. A map can leave
  rectangles of it open (`Terrain.holes`, on the sample lines, set before
  `collision_data` and `build`): no ground is drawn or stood on there,
  while `height_at` still answers as if it were whole (the marsh's
  Rootways go down through them). A map that cuts its collision itself (NaN
  heights) gets those cells left undrawn as well, if it hands that
  collision to `Terrain.tile_arrays`. Ashfront's map
  (`worlds/ashfront/map.gd`) works its ground and navigation mesh out once
  per run and shares them between copies (`_shared`), so a new copy is cheap;
  so do Ashfront and Frostline with the drawn tiles' numbers
  (`Terrain.tile_arrays`) and the collision shape itself
  (`Terrain.build_solid` returns it and takes it back: the physics engine
  keeps its own 25 to 45 ms of work with it). A job on another thread asks
  the ground's height through `Terrain.height_reader()`, never the node.
- Ground dressing (`core/visual/ground_dress.gd`, `GroundDress`, view
  only): marks draped over open ground (burnt earth, ash drifts, oil,
  frost glaze; `marks`, one opaque mesh for all of a map's marks, its
  torn rims cut by noise rather than faded, so nothing sorts) and fields
  of small debris (`debris`, never taller than `DEBRIS_TALL`, so it is
  walked over: a piece scaled taller is squashed). Debris kinds are
  "chunk", "slab", "plate", "rod", "brick", "pile" (a low heap),
  "spill" (a flat one) and litter, one scan a kind so a map lays it at its
  real size ("ammo", "box", "crate", "crate_long", "wheel", "tank"); a
  kind wears the CC0 Blender meshes `GroundDress.SCANS` names
  (`tools/blender/props/build_props.py`, shaded from shared CC0 maps in
  `assets/textures/` tinted by the looks' "scan_tint",
  `assets/props/debris/README.md`), and its made piece where any is
  missing. Bigger set pieces (`ScanProps`, `assets/props/scans`)
  keep their size in metres; a map gives each its collision in its
  gameplay pass from sizes it holds itself, never from the scan, and
  draws them with `ScanProps.draw` (one MultiMesh a scan and square, drawn
  only within reach, plain boxes where a scan is missing). A field is one MultiMesh a kind, scan and `DEBRIS_CELL`
  square, drawn only within `DEBRIS_REACH`. Both carry "walk_through". A mark
  laid over another lies a little higher ("lift"), or the two flicker.
  A map builds them in its decoration from its own RNG.
- Collision: nothing you can see standing in a world is a ghost you walk
  (or a bot walks, unseen) through. Collision is gameplay, so it is built in
  the map's gameplay pass on the server and the client alike, never by
  `Look` and never from a dressing RNG. A prop model that must be solid is
  placed with `SolidProp.place` (boxes cut to the model in
  `SolidProp.SHAPES`, the model hung inside only where `Look` is on); a
  piece the dressing draws gets its collision alone from `SolidProp.box` or
  a shape of its own, at the same place, worked out by a helper both passes
  share (Ashfront's `_wreck_engines`, Meridian's `_ramp_parts`,
  `skyline.gd`'s `booster_parts` and `SEARCHLIGHTS`). Put it under the
  map's navigation region before the bake, so bots path round it. Simple
  shapes (boxes, cylinders, convex hulls), never a trimesh where one will
  do. Litter you step over (a gas can, a backpack) stays decoration. Loot
  crates and base stations are on `Actor.LAYER_WORLD` as well as the
  interact layer; a dropped bag or scrip pile is not. People collide with
  vehicles (`Actor.LAYER_VEHICLES`). A mesh that is meant to be walked
  through (a zone's glow, a beam, plants, scenery past the rim) carries the meta `"walk_through"`
  on itself or a parent, its value saying why. `tests/collision_tests.gd`
  builds every world from `Worlds`, the arena and the home base with
  `Look` on and flags every mesh big enough to block a person, standing
  where one could walk, with no world collider through it; a new world is
  covered the day it is added. A scatter drawn as a MultiMesh is not
  judged (headless has no instance transforms), so a map whose scatter
  should block builds that collision itself.
- Strongpoints (`core/war/strongpoint.gd`, `Raid.strongpoints`): a map only
  marks where they are (Marker3D nodes in the group "strongpoint", see the
  map contract in `WorldDef`); the `Raid` runs them. A side is a string key
  from `Raid.side_of`: one per bot faction, one per player, or one for all
  players where `WorldDef.players_allied`. Only the authority decides who
  holds a site; clients get it from `NetSession`, including whether a site is
  theirs (`Strongpoint.viewer_holds`), and never see another player's key.
  Send bots somewhere with `BotBrain.post_to`, not a second mechanism.
  An army turning for a new site is a push and is told before it lands
  (`Raid._note_army_target`: a horn and ring at the site and a war feed
  line at most every `PUSH_EVERY`, an arrow on the watch map from
  `Raid.pushes`); clients hear of it through `NetSession._army_push`.
- The week's war (DESIGN.md "The week's war", `core/war/war_week.gd`): a world
  with `WorldDef.war_week` (Ashfront) has a `Raid.week`, a `WarWeek`: who
  holds each strongpoint, each of `contract_armies`' score and last week's
  winner. It has no nodes and never reads a file by itself in the raid:
  `NetSession` makes it before `start_server`, loads it, and saves it
  (`war_<world>.json` in the stash's `save_dir`) every `KEPT_SAVE_TICKS` and
  when it stops, only where the stash persists. A raid with no `week` (solo,
  most tests) keeps nothing. `Raid._tick_week` scores uncontested sites by
  `Strongpoint.army` only while a player is alive in the world.
  `Strongpoint.army` is the army that holds it, or the one its player holder
  works for: `_claim_for_army` sets it while a contractor stands in a site
  their side holds, `hold` and `betray` clear it. Weeks are Eastern
  (`WarWeek.week_of`), on `WarSchedule.now`. The plaza hears it in
  `Raid.status()` ("week", and "army" in `front`), checked by
  `NetSession.clean_week`. A strongpoint marker with the meta "week_prize"
  (the Foundry) is handed to the week's winner as the next one starts
  (`Raid._on_week_ended`). A strongpoint is saved by its title, so renaming
  one forgets who held it.
- Where a player lands is the `Raid`'s call. `Raid.drop_choices(owner)` lists
  what is on offer (quiet, a held strongpoint, beside the fighting) and the
  chosen id goes into `add_player`'s `p_drop`, which falls back to a quiet
  drop if the choice is no longer on offer. Online the client only sends the
  id with `NetSession.deploy(drop)`; a client lists its choices from what the
  server already told it (`Strongpoint.viewer_holds`, war intensity).
  "Into the fight" lands at the spawn nearest the war's centre that is at
  least `Raid.hot_drop_gap` (60 m) from it, so there is time to draw a gun.
  A lone player's edge drop (`Raid.EDGE_DROP`, a world with
  `WorldDef.edge_drops` and "drop_edge" markers: Ashfront's eight open rim
  drop points) lands at the marker farthest from every other player and
  from the war's centre once it burns, facing in. It is offered on the
  death report and on the watch's portal (`Portal.watch_choices` lists the
  world twice, the second marked `Portal.EDGE_MARK`; `Main._take_landing`
  turns the pick into the deploy's drop, only for whoever picked it).
  Anyone in a squad (a phone party, `Raid.in_party`; a clan alone does not
  count) is never offered it and lands at the gate outpost if they ask, so
  `NetSession` sets the squad key before `add_player`.
  An arrival with no choice lands at the spawn furthest from everyone,
  and a fresh player (`WorldDef.fresh_gear_value`) furthest from strong
  ones (`strong_gear_value`, `Raid._safest_spawn`). In a safe zone there
  is no fighting to keep away from: an arrival takes the first spawn point
  nobody stands on (`Raid._free_spawn`), so people land beside each other.
  Arriving in a safe zone is the same whichever way you come (your base,
  the arena, a world, signing in): on the arrival ring round the plaza's
  spire (Caleb's call), the lift home beside it. A plaza gate deploys you straight into its world
  (`_gate_deploy`); the world's lobby is only where a refused deploy waits.
- World heat: `Raid.status()` is what a world shows of itself from outside
  (players, war level, top bounty, the event running) and never says where
  anyone is. The one "who" it carries is `wanted` (Caleb's call, for the
  most-wanted board): up to `Raid.WANTED_SHOWN` players with a bounty or the
  Marked, by name, clan tag and bounty only, checked again on the client
  (`NetSession._clean_wanted`). The safe zone's `NetSession` gathers it from the other
  sessions in the process and sends it to everyone standing there
  (`NetSession.world_status`); `PlazaView` writes it on a sign over each
  world doorway (`heat_signs`) and the wanted on the most-wanted board
  (`wanted_text`, the map's "wanted_board" label). Anything else that
  advertises a world reads `world_status`, not a second channel.
- Shelling (DESIGN.md "Shelling", Caleb's call): a world with
  `WorldDef.shelling` over 0 has the war's artillery, `Raid.shelling`
  (`core/war/shelling.gd`), run by the authority only and where
  `Raid.zone_rules` hold. A salvo is a line of shells near an army soldier
  near `war.centre`, sooner the hotter the war; each spot is marked first
  (`Raid.shells_called`, sent to every client by `NetSession._shells`), a
  `Shelling.Marker` in `Gun.live_rounds` so bots run from it, then lands
  through `Gun.splash` with no source (kind "shell", only that raid's
  actors). Never near a gate outpost, a player spawn or a protected
  arrival (`Shelling.clear`). What it looks and sounds like is `ShellView`
  (view only, added by the `Raid` only where `Look` is on), timed from what
  it was told: a filmed eruption, fans of earth, dust along the ground and a
  dark column (`ShellView.blast_cloud`, one draw of a couple of dozen cards;
  pictures in guns-and-feel.md "Explosions"); the jolt is `PlayerController.feel_blast`. Check by eye with
  `visual_check.tscn -- <dir> --shells-only` (with `--fixed-fps 60`).
- Encounter pockets (DESIGN.md "Enemy layout"): a world with
  `WorldDef.pocket_wake` keeps its "spawn_guard" markers asleep until a
  living player comes within range of a marker of the same "pocket"
  (marker meta "wake" overrides the range), checked every `POCKET_EVERY`
  by `Raid._tick_pockets`. A waking pocket stands whole or waits for room
  under `enemy_cap`, nearest first; its guards queue
  (`_pocket_queue`, their room kept by `_pocket_room`) and stand one a
  tick (`_stand_queued`), because a body's first dressed frame is dear on
  a machine that draws it (three in one frame were a 50 ms hitch on
  Caleb's PC). At the start, everyone near stands at once. Short of room,
  awake pockets nobody is fighting that every player is `POCKET_YIELD`
  further from sleep for a waking one, farthest first. A pocket nobody
  has been within range plus `POCKET_SLEEP_MARGIN` of for
  `POCKET_SLEEP_AFTER`, and none of whose guards has a target, sleeps
  (`_sleep_pocket`): its guards and their brood leave through
  `_remove_actor`, with no body, loot or respawn timer, and stand again
  whole. A fallen guard counts down `guard_respawn_time` asleep or awake,
  and in an awake pocket comes back only with nobody within
  `POCKET_REFILL_CLEAR` of its post (marker meta "refill_clear" overrides
  it: the Test Range's dummies stand again in plain view). Pockets hold no room back from the
  army (`army_size`), and a world of pockets may have no army
  (`_fields_enemies`); `--bots 0` turns pockets off too
  (`NetSession`). Everything stays on the authority: clients see guards
  come and go as actors spawned and removed. Frostline, the Marsh, the
  Dune Sea and the Rift are worlds of pockets (`bot_count` 0); a map
  gives each guard of a group the same "pocket" (a place's name) and
  keeps a "spawn_bot" marker by it for events. `tests/world_pockets_tests.gd`
  holds each to pockets of 1 to 5 standing apart; `TestRunner.stand_pockets`
  stands every pocket for checks that want the whole garrison up.
- World events (`Raid.event`, `start_event`, `end_event`): one at a time, on
  a timer the war speeds up, tuned by `WorldDef.event_interval`,
  `event_lifetime` and `warlord_escort`. A supply pod is an ordinary
  `LootContainer`; a warlord is an ordinary bot passed through
  `WorldDef.make_warlord` (clients build the same one from `Raid.warlords`,
  so keep that hook free of randomness). A convoy (a world with
  `WorldDef.convoy_vehicles` and a map with `convoy_routes`, see
  `dunes.md`) is the third kind, and an airship (a world with
  `WorldDef.airship_vehicle` and a map with `airship_routes`, see
  `rift.md`) the fourth: `Raid.airship`, `_start_airship`,
  `_drive_airship`, its weak spots bots made with `_add_bot(..., p_boss)`
  so `WorldDef.equip_bot` builds them by their `boss` meta, its hold put
  down by `drop_spot_at`. Event bots are extra and are never
  respawned. Loot that should follow the war comes from
  `WorldDef.roll_war_loot(source, rng, intensity)`, not `roll_loot`.
- The life log (DESIGN.md "Challenge and balance data"): the authority's
  `Raid` records every finished life (`Raid._log_life`, `LifeLog`): where,
  how, what killed them and how many bots were after them, to JSON lines
  under `LifeLog.directory` (`main.gd` sets it; empty writes nothing, as in
  the tests). It is read only by `tests/life_report.tscn`, never in play.
  A new thing worth tuning by is a new field there, not a second log.
- Risk zones (DESIGN.md section 2): a world tiers its map with
  `WorldDef.zone_at` (0 outer, 1 middle, 2 core) and burns with
  `hazard_at`, which `Raid._tick_hazards` deals through `Combat.deal` once a
  second. A sea of lava is `WorldDef.molten_level` instead: anyone whose
  feet are under it, player or bot, burns four times a second whatever the
  zone rules (`Raid._tick_molten`). What anyone drops dying comes to rest
  where `Raid.drop_spot` says: on whatever is under them (they may have
  died in the air), and on top of any lava. Updrafts are
  `WorldDef.updraft_at` (docs/systems/rift.md). Air rising over a map's hot
  spots (DESIGN.md "Rising air") is "rising_air" markers made with
  `RisingAir.mark`: `Raid.rising` reads them once on every machine, and an
  actor in the air asks `Raid.rise_at`, which covers both. Nothing rises
  under `RisingAir.FOOT`, and a column stands clear of every floor people
  walk on, or a jump there becomes a flight (`tests/rising_air_tests.gd`
  checks each world's). It costs a flier about 6 microseconds a tick, a body
  on the ground nothing. Its sign is `Look.rising_air`, one draw a column:
  keep it as thin as it is (look with `visual_check.tscn -- <dir>
  --rising-air-only --world <id> --at <column>`). The `Raid` marks each bot with the zone it spawned in (meta
  "zone", sent to clients so they build the same bot) before `equip_bot`.
  Bosses stand at "spawn_boss" markers (warlords, `Raid._bosses`, outside
  the armies like event bots, `Raid._is_extra`). Gate outposts are
  "outpost" markers inside a PvP world, not safe-zone worlds: only the
  authority shelters a player (`Raid._tick_outposts`: weapons locked and
  `protected_left` held up), turns away anyone in a fight or with a bounty,
  and gives `spawn_protection` on the way out, which firing ends. Clients
  get the lock from `ActorCommand.STATE_SHELTERED` in the state. Hazards
  and zones are shown in the world and on the watch (`Raid.zone_label`),
  never as an overlay.
- Depots and gate outposts look like places, never like zones: no
  see-through boxes. A `Depot` builds its own greybox station (a deep pad
  that is the bank area, a solid uplink terminal at its back edge, local
  +Z, and a mast), which `Look._dress_depot` dresses: a lit rim round the
  pad, lamp posts at its corners, a screen saying what it does, and a
  pulsing beacon with a faint uplink beam on the mast to find it by. The
  pad's middle stays open (players and tests stand at its centre), and a
  map turns a depot with `_add_depot(at, back)` so the terminal backs onto
  a wall or away from a site. The terminal and mast are solid but not in
  the navigation bake (the depot is not under the nav region), so a bot can
  brush it; the pad, its rim and corner lamps are `walk_through`. An outpost's bubble is shown by its own
  walls and, across the open gate, a lit striped threshold laid on the
  bubble's radius between two emitter bollards, so the line is exactly
  where protection ends; the gate's sign hangs from a beam over the posts
  and reads on its front only (the rule outside, "leaving" inside), never
  floating or mirrored. Ashfront dresses its gates in `_dress_outposts`.

## Abandon

- `Raid.abandon` ends a life where it stands, for the watch's Abandon
  icon: a quick way out that is never a way to leave with the loot. It is
  a death in every way (outcome "died", cause "abandon", through
  `Actor.kill`): the world's death rule decides what drops (a bag, a scrip
  pile, or only the loot found where gear is kept on death), the insured
  item is recalled and salvage paid. The result carries "abandoned", and
  the game then goes straight home instead of offering a new life.
- If the player was hurt within `WorldDef.combat_time`, the last attacker
  (`PlayerState.last_hit_by`) is the killer, so abandoning never takes a
  kill, renown or a bounty from anyone.
- Only where `Raid.can_abandon`: out in a world where gear is at stake,
  alive, and playing the body (never a body a dropped connection left
  standing). Authority only; a client asks with `NetSession.abandon`.

## Sign-out in PvE worlds

`WorldDef.sign_out_combat_time` (negative by default, the PvP rule: no sign-out in a fight) turns on the quick PvE sign-out. Out of a fight it takes `sign_out_time` (the marsh sets 3 s, 6 s in the air); in one, `sign_out_combat_time`, and every hit given or taken restarts the count (`Raid._mark_combat`, `_sign_out_span`) so a boss or a wipe cannot be left behind. Beacon, gate and forced (disconnect) sign-outs are unchanged. The countdown shows on the watch icon and the crosshair ring as before.
- Scheduled war events (Caleb's call, 3 December 2026,
  docs/solo-and-community.md 2.1): `core/war/war_schedule.gd` holds the
  slots in US Eastern time with daylight saving (War night every evening at
  8 pm, the Weekend push Saturday and Sunday at 2 pm). A world with
  `WorldDef.scheduled_events` (Ashfront) starts the slot's event at its time
  on the authority (`Raid._tick_schedule`, in place of whatever event was
  running, named by the slot's title, called on the war feed); the first
  look only notes the time, so nothing starts late. Every machine works out
  the same times from the wall clock (`WarSchedule.now`), the War Room counts
  down in the last hour (Ashfront's `clock_moments`, kind "schedule") and
  Marlo names the next call (`PlazaLocals.schedule_line`). The test runner
  freezes the schedule's clock (`WarSchedule.frozen_at`, `CLOCK_ENV` for the
  servers it starts) so no slot passes during a check.
