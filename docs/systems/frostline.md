# Frostline

Rules for the cold, warm beacons, tracks, thin ice, the defence grid and the Engine's inside. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- The cold (DESIGN.md "Frostline"): a world with `WorldDef.cold` over 0
  drains each player's `Actor.body_heat` by `WorldDef.cold_at` out in the
  open; warmth fills it again (map markers in group "warmth" with metas
  "radius" and "warmth", and any occupied vehicle's engine,
  `WorldDef.engine_warmth`), and once it is empty the cold hurts through
  `Combat.deal`. Worn frames ("insulation") and carried boosts (hand
  warmers, warming drinks: `Boosts`, `docs/systems/boosts.md`) keep out a
  share of it, together no more than 85% (`Raid.insulation_of`), and a
  warming drink's guard stops the drain for a while. Only the authority runs it (`Raid._tick_cold`, which
  respects `Raid.zone_rules`); the owner hears the number
  (`NetSession._body_heat`) and every client the shivering bit
  (`ActorCommand.STATE_CHILLED`, `Actor.shivering`). What it shows is view
  only and the same in both views: the visor's body heat cell and the
  watch card's bar (`Hud.feels_cold`), breath (`ActorSkin._update_breath`,
  never from a cloaked body), the shivering hunch (`Locomotion._shiver_pose`,
  the neck taking the tremor back so the eyes stay steady) and frost on the
  visor glass (`VisorHud._draw_frost`, glass only, the middle kept clear).
- Shelter (DESIGN.md "Frostline", Caleb's call): the cold hurts only out
  in the open. A map's rooms are "indoors" markers (`Raid.rooms`,
  `Raid.indoors_at`, a box of meta "size" turned with the marker; every
  machine has them, so the view reads them too). In a room `_tick_cold`
  never deals damage; an unheated one (meta "heat" 0, Frostline's shelf
  ruins) still drains `WorldDef.indoor_chill` of the open cold, a heated
  one (the huts, `HUT_HEAT`) warms anywhere inside through `warmth_at`,
  gentler than standing at its heater so the frost wears off over seconds,
  and a storm's extra bite (`weather_cold`) leaks in by the room's meta
  "leak" (doorways, broken walls), slowing even a heater's warming. A
  fire or heater inside an unheated room stops the chill like a heated
  room. Shown in the world only: the visor's body heat cell says
  "SHELTER" and does not warn, and the watch's zone line adds "shelter".
  The Engine's inside is not a room: its cold is its own and still hurts.
- Warm air (DESIGN.md "Rising air"): it rises over each vent (`VENT_AIR`)
  and each beacon's lamp (`BEACON_AIR`), never the deep beacon's, and to no
  more than a jetpack's 40 m over the valley floor.
- Warm beacons (DESIGN.md "Frostline"): a world with
  `WorldDef.sign_out_at_beacons` lets `begin_sign_out` start only inside a
  "beacon" marker's radius (`Raid.beacon_at`; the portal home is a sign-out,
  so it follows), and the count runs at `Raid._beacon_rate`: nothing while
  its player is out of the ring, faster for each other player powering the
  same beacon (`beacon_join_bonus`, `beacon_join_cap`), so a solo player can
  always get out. It is still the one sign-out, so a fight cancels it and a
  dropped connection counts down where the body stands. Authority only,
  respecting `Raid.zone_rules`; the owner gets the pace with the countdown
  (`NetSession._sign_out`'s rate).
  Each beacon's mast is ChatGPT's model (`assets/props/ice/beacon.glb`,
  levels at 30 and 90 m), turned to face the valley's middle; its foot
  and lamp-head solids (`BEACON_FOOT`, `BEACON_HEAD`, from the model's
  guides) turn with it and are built headless too. Without `Look` the
  mast box and glowing head box are drawn instead.
- The beacon run (DESIGN.md "The beacon run"): `BeaconRun`
  (`core/raid/beacon_run.gd`), the legs data in `WorldDef.run_legs`, the
  order in each "beacon" marker's meta "run". It is one player's own: a leg
  may only change what the cold (`BeaconRun.cold_of`, in `_tick_cold`) and
  enemies' hits (`Actor.enemy_harm`) do to whoever pushed on, never the
  world, its enemies or its loot for anyone else. A leg always asks for work
  (kills and caches counted from the push), or a flier would collect the
  valley in a minute, and a beacon already passed starts nothing. It pays
  parts, never gear, in a parcel reserved for its owner. Authority only; the
  owner reads it from `Actor.tally` ("run:..."), so it needs no message of
  its own. The switch is an interact box round the mast with nothing drawn.
  Only a sign-out keeps the record (`deepest_run`, on the records board) and
  pays `WorldDef.run_paint`, once. Checks: `tests/beacon_run_tests.gd`.
- Tracks (DESIGN.md "Frostline"): with `WorldDef.tracks` the authority's
  `Raid._tick_tracks` lays footprints (alternate feet) and ground vehicles'
  wheel tracks (one belt-wide line without gaps for a machine with a
  `snow_grip`, `_track_belt`) into `Raid.tracks` (a `Tracks` store in cells), only on open
  ground (`ground_height`, never a roof or a floor), and lets them go after
  `track_lifetime`. A mark is laid behind someone, never where they are, so
  it is a trail, not tracking. A client is sent only marks near its player
  (`NetSession._send_tracks`, by the last id sent per cell, within
  `TRACK_RANGE`) and draws them with `TrackView` (view only, added by the
  `Raid` only where `Look` is on). A world's air carrying shots further is
  `WorldDef.shot_carry`, which scales both `Gun.noise_reach` (bots) and
  the shot's sound.
- Huskies (`bike_husky`, `vehicles.md`) stand at three places in the valley:
  at the mouth, by the lake and further up (`SLEDS` in the map), on snow with
  clear ground ahead. One taken comes back after `SLED_RESPAWN` (10 min).
- Thin ice (DESIGN.md "Frostline"): with `WorldDef.thin_ice` the ground
  where `thin_ice_at` says so bears a ground vehicle up to `ice_holds`
  tonnes (its `weight` stat; hovering never counts). Only the authority's
  `Raid._tick_ice` strains it, cracks it (`Raid.ice_cracked`, stages 1 and
  2 a warning, 3 the break), sinks the vehicle through `remove_vehicle`
  (with `ice_keeps_vehicle`, Frostline's, back onto the thrower's or the
  driver's watch as a toy) and opens a hole (`Raid.ice_holes`) that takes the body heat of anyone in
  it, sinks anything driven into it and freezes over after
  `ice_refreeze`. Clients get the cracks and holes from `NetSession`
  (`_ice_crack`, `_ice_holes`) and draw them with `IceView` (view only).
- The defence grid (DESIGN.md "Frostline"): a world's
  `WorldDef.linked_factions` (faction to metres) makes a bot of that
  faction that is hurt and lives call the rest of it within range, through
  `Actor.heard` like a gunshot (`Raid._on_linked_hurt`, authority only, at
  most every `LINK_EVERY`); a blow that kills calls nobody. Everyone near
  sees the call (`Raid.grid_called`, `NetSession._grid_call`, drawn by
  `Raid._show_grid_call` where `Look` is on). A "spawn_boss" marker's meta
  "boss" names a world's own boss kind: the `Raid` sets it on the bot
  before `equip_bot` and `make_warlord` and `NetSession` sends it, so
  `make_warlord` builds the same machine everywhere (Frostline's Engine
  Sentinel). Where `WorldDef.boss_party_scale` is over 0 a boss is made
  for one player and the authority raises its `Actor.toughness` for each
  other player within `boss_party_range` (`Raid._scale_boss`); hits are
  divided by it in `Actor.modify_incoming`.
- The Engine's inside (DESIGN.md "The Engine's inside"): Frostline's
  dungeon is part of the one running world, never an instance (Caleb's
  call), built in the map's drum frame (`engine_frame`, `engine_local`) on
  a levelled bed whose ground drops away under the Shaft (`_engine_ground`,
  kept under the hall's floor). Its parts are drawn merged, one mesh per
  material (`_part`, `_flush_parts`), and its hundreds of solid boxes join
  the world together, once the body holding them is whole (added one by one
  the physics engine fits the lot again for each, `smooth-trips.md`). The
  valley itself is raised a step a frame under the lane, solids before
  dressing (`_ready`). A dungeon's garrison is "spawn_guard"
  markers: the `Raid` keeps a bot of the marker's faction posted there
  (`_spawn_guards`, `_tick_guards`, `is_guard`), outside the armies like a
  boss, back after `WorldDef.guard_respawn_time`. Frostline is a world of
  encounter pockets (`WorldDef.pocket_wake`, DESIGN.md "Enemy layout"):
  `bot_count` is 0, and every enemy but its two bosses is a guard. The
  valley's spots (`_bot_spot`: posts, rim lookouts, dens, the core) are
  each a "spawn_guard" with a "pocket" name and also a "spawn_bot" (where
  a world event comes in), waking at `POCKET_WAKE`; the Engine's garrison
  is pocketed by section ("engine hall", "engine shaft", ...) and wakes at
  `ENGINE_WAKE`. Keep a new den or post at least 85 m from every other
  pocket. Inside is sheltered
  (`WorldDef.sheltered_at`): `Weather.strength_at` is 0 there, so nothing
  a storm changes reaches in, and `Raid._track_mark` lays no trail; the
  world's own `cold_at` sets its cold. Squads need room (Caleb's ask): no
  way narrower than 9 m. A solo player must get through: nothing needs two
  people. Its levels sit under the valley floor; the heightfield's
  collision is cut open past the Shaft's foot (`_cut_holes`: NaN heights
  inside `ENGINE_HOLE`; `Terrain.tile_arrays`, given that collision, leaves
  those cells undrawn too, and
  `tests/engine_tests.gd` checks no ground is drawn inside the Engine), and
  the world lowers `WorldDef.void_y`
  (where `Actor` counts a body fallen out) below them. It gets colder by `engine_depth`, and the
  coolant channel (`on_coolant`) is bitter. Its cable lift is a map's
  "lift_stop" pair and "lift_power" switch (`Raid.lifts`, authority
  only): one player holding the switch for `WorldDef.lift_power_time`
  powers it for everyone for `lift_powered_for`, and a player who stands
  `lift_wait` in one stop is set down in the other; clients hear the power
  (`Raid.lift_changed`, `NetSession._lift`) and the map lights it from the
  "lift_power" meta. Its last fight is a keeper (the Heart Warden): a
  "spawn_boss" marker with the meta "keeper" (and "arena", "respawn"),
  run by the authority's `Raid._tick_keeper` from `WorldDef.keeper_*`:
  above `keeper_split` it calls its faction out of the map's "boss_socket"
  markers (outside the armies, `_is_extra`), below it vents the "purge"
  lanes, each warning before it hurts through `Combat.deal`
  (`WorldDef.on_keeper_phase` lets a world change how it fights at each
  turn). A keeper caught in a dash-strike against one of its "boss_snag"
  markers is staggered (`_check_snags`, `keeper_snag_news`). A keeper with
  "boss_pool" markers dives (`_tick_dive`, `WorldDef.keeper_dive_*`): its
  brain holds it under (`BotBrain.held_under`, a crouch every machine
  sees), `Actor.submerged` turns every hit away in `Combat.deal`, and it is
  set down at the pool nearest one of the players in its arena to rise
  (`held_still`) before it fights again. It carries
  nothing; when it falls (`_keeper_fell`) everyone who hurt it or stood in
  its arena gets a share from its "vault" (`WorldDef.roll_vault`), a
  `LootContainer` only its owner may loot (`reserved`), cleared when it
  wakes again, and markers that wait on it (a "beacon" or "warmth" with
  its kind as meta "keeper", `Raid.waits_on_keeper`) light. Clients get
  the phase (`Raid.keepers`, `NetSession._keeper`, the map's "keepers"
  meta) and the lanes (`Raid.purge_changed`, `NetSession._purge`, drawn
  by the map's `show_purge`). Check by eye with `visual_check.tscn -- <dir> --engine-only`.
- Frozen furnace, the look of the Engine's inside (Caleb's pick;
  `worlds/frostline/engine_art.gd`): one model a level
  (`assets/props/ice/engine/`), built by
  `tools/blender/run.sh tools/blender/ice/engine_kit.py -- --export
  assets/props/ice/engine`. It reads every size it shares with the map out
  of `map.gd`, so after changing an Engine constant run it again
  (`tests/engine_look_tests.gd` compares `cut_to.json` with the map and
  names what is stale). The map owns every solid. A solid a model is worn
  over is made of `WORN`: with the model it only casts its shadow, without
  it (headless, a missing file) it is the plain box. A model stands no
  further off a wall than the kit's `REACH`; anything further out needs a
  solid of its own in `map.gd` (the stator rings, the turbine's hub, the
  core and its hoops, the vault's door and the deep beacon's mast have one).
  The floors, walls and roofs are the map's own, in the `IN_*` materials.
  Each level is under its own holder, and only the levels that can be seen
  from the camera's are shown (`SEEN_FROM`, `_show_engine`); from the valley
  only the hall. The levels sit under the valley floor, where the valley's
  ground haze is solid, so the inside has close air of its own (`AIR`, the
  mood's `close`), blended in over the first 14 m past the hatch
  ("close_here"). Light: cold lamps high up by the ice, warm ones low down
  (`engine_lamps`), and every warm pocket (`_add_hearth`) has a floor grate,
  a warm lamp and a little steam, so it can be found by eye. Amber is the
  only warm colour and the Wardens' teal stays theirs. An orange lamp on
  frost turns pink: keep `EMBER` and `WARM` toward yellow. Shoot it with
  `visual_check.tscn -- <dir> --engine-look-only [--views hall,heart]`,
  which builds the Engine and its ground alone (about 40 s for two views in the cloud) and
  prints each view's draws; `--engine-only` is the fights in a whole raid.
- Frostline's look (Caleb's playtest: it read as a sunny ski slope): the
  Glacier's everyday mood is a cold overcast day, a low pale sun behind
  high cloud, soft long shadows and a blue haze that takes the far rim;
  the whiteout storm is unchanged. Its rock is matte (`rock_rough`), and
  its rock wears FrostRock, a frosted slate made in Material Maker
  (`tools/materials/src/frost_rock.glsl`). The walls are a continuous
  cliff band (`_band`, `_build_walls`): pieces of layered rock modelled in
  Blender (`tools/blender/ice/cliff_band.py`: six "low" pieces from the
  valley floor to the shelf, four "high" ones from the shelf to the rim,
  4,400 and 5,600 triangles) set every `BAND_STEP` along each wall line
  (`band_frame`). The pieces of a kind are cut in order from one long wall
  whose noise wraps round, and laid in that order (stretched to the
  wall's slant), so each meets the next with its layers lined up and no
  seam; never place them at random. Their foot flares into a skirt of
  fallen rock and their lips roll over into the ground above. Their strata step in and out, so snow lies
  on the ledges; they are worn in the Glacier's own ground
  (`Planet.ground_material`), so rock and snow match the slopes around
  them. Each has a box of collision a little proud of its face's mean,
  leaning back with it (`_band_box`), so what you see is what you stand
  against; without `Look` the boxes are drawn. The low band is cover along
  the wall's foot and leaves each ramp open; under a ramp's open edge a
  low piece as tall as the ramp is sheared to follow it (`_ramp_piece`),
  the ramp's ground its solid. Six low pieces carry icefalls (`ICEFALLS`,
  `_icefall`): curtains of glacial ice modelled in Blender
  (`tools/blender/ice/icefall.py`) hung in front of the rock, their
  collision brought out to the ice (`ICE_PROUD`), worn in
  `Look.surface("ice")`: the GlacialIce set from Material Maker
  (`tools/materials/src/glacial_ice.glsl`). The cover rocks on the floor (`_add_rocks`) are drawn as
  boulders modelled in Blender (`tools/blender/ice/boulders.py`) filling
  each box (`_dress_rocks`). All of it is one MultiMesh a model and
  120 m stretch of valley (`_band_field`), never a node each. Snow
  meets rock along a soft, ragged line: the ground shader's `slope_noise`
  and `slope_blot` move the edge by wide noise blots with little fine
  grain (`slope_fine`), where fine grain broke it into speckled shards and
  the plain test followed the ground grid's steps as even white teeth along every cliff
  lip. `_dress_frost` banks drifts along each wall's foot and along the lip of
  every shelf and the rim (cornices that blur the edge), and lays faint patches
  of glaze ice on the floor (`GroundDress.marks`), from its own RNG.
  The frozen river and lake (`_dress_ice`) are two meshes, never plates or
  a mesh a piece: one ribbon down the river's cut (`river_ice_arrays`,
  `RIVER_FROM_Z` to `RIVER_TO_Z`, a row every `CELL`, U across and V along
  in metres) and one elliptical sheet over the lake in `lake_reach`'s own
  frame (`lake_ice_arrays`, rings close together round `THIN_ICE`), worked
  out off the frame (`Look.off_thread`). Each lies level over the frozen
  bed (`ICE_UP`) and tucks under the banks (`ICE_TUCK`), so the shore is
  where the snow meets it, and stays under `IceView.LIFT` so the cracks
  and holes show on top. Both wear `Look.ice_sheet` (`ice_sheet.gdshader`):
  two Material Maker sets, RiverIce (milky ice, wind-packed snow along the
  flow, bubble trails, hairline cracks; `tools/materials/src/river_ice.glsl`)
  and ThinIce (young black ice over deep water, frozen gas bubbles, jagged
  fractures; `thin_ice.glsl`). UV2.x carries metres inside the thin ice,
  so the lake's black ice is drawn exactly where the rule is (wandering
  about a metre either way), darkest in the middle, with a pale band of
  shattered ice on its safe side, kept dark from a low angle too (its
  reflection is turned down); wind-blown snow lies only on the safe ice.
  The thin ice must always read clearly darker than the safe ice, from
  the shore and from above (`tests/frostline_ice_tests.gd` checks the
  sheets against the rule; the `lake_edge`, `lake_shore` and `lake_high`
  views check it by eye). Pressure ridges (`_dress_ridges`, Blender's
  `tools/blender/ice/pressure_ridge.py`, three variants of about 530
  triangles in the unit box) lie in a broken ring just outside the thin
  ice (`RIDGE_REACH`) and along the river's banks, one MultiMesh a
  variant, no shadow, gone past 220 m; they are view only with no
  collision, so they stay under half a metre high. Check
  with `--frostline-only` (the mouth, a wall's foot, the east wall's
  cliff close up, an icefall close up, the shelf, the lake,
  the Engine, the rim, from high up, a heater hut's front, the river close
  up, the lake from its shore, out on its ice by the thin edge and from
  above, and a body in third person on the shelf; `--views
  river,lake_edge` shoots only those).
- Shattered basalt (Caleb's pick for the river mouth, the art pilot): down
  the outer ring (`BASALT_TO`, where the middle ring starts) both walls are
  broken basalt columns, `tools/blender/ice/basalt.py`, in place of the
  layered band's pieces, one for one. Box, ramp and shelf are the band's
  own, so nothing moved. The pieces interlock, so they too are only ever
  laid in order (`_ramp_piece` as well). Over each rim stands a third tier,
  the crest (`_build_crest`, `CREST_AT`), which makes the jagged skyline: it
  is solid in four boxes a piece, whose heights (`CREST_TOPS`) are the same
  numbers in the map and in basalt.py; change both. A lip of snow is
  modelled on every top with its normals turned up, because the ground
  shader lays snow by the normal. It all wears `_basalt_rock`, the Glacier's
  ground with a greyer rock and no strata. Heaps of fallen columns
  (`_build_talus`, a solid slope you can walk up) lie at the walls' feet,
  clear of the ramps, icefalls and hut; loose stones, drifts behind the
  cover rocks and worn patches (`_dress_scree`) are view only, so no stone
  may be higher than a step. Boxes the server knows are built in the
  gameplay pass from their own RNG, never the layout's.
- The landmark hut (the first of `HUTS`, "landmark") is a riveted bunker
  (`tools/blender/ice/heater_hut.py`) worn over the same solid boxes, which
  still cast its shadow. Its lamp arm (`HUT_ARM`, solid) reaches past the
  shelf's edge so the hut is found from the valley floor, where the hut
  itself hardly shows, and its cables run down the rock. Every other hut
  wears the same bunker without the arm, and the strongpoints' a taller one
  (`HUT_PLAIN_MODEL`, `HUT_POST_MODEL`, all three from the one script, all
  sharing `_hut_looks`), with a lamp over the way in and the shelter's sign
  (a roof over rising heat) on both side walls. If a hut's boxes change in
  `_add_hut`, change the script's `HUTS` too
  (`tests/frostline_basalt_tests.gd` holds them together); look with
  `--frostline-only --views hut,hut_side,post_drift,post_drift_back,post_echo`.
  No cover rock stands within `HUT_CLEAR` of a hut.
  Check the landmark with
  `--frost-walk-only` (`tests/visual/frost_walk.gd`: fixed views from the
  portal's exit to the Mouth Beacon; `--walk` for the walk's frames).
- The far land (`far_land`) starts on the map's own edge all round and
  takes `FAR_BLEND` to become the planet's mountains (`PlanetTerrain.meet`):
  the edge is some 60 m lower at the river mouth than past the walls, so
  land raised to one height all round (`FAR_RIM`) hung in the sky there.
  Check with `--frost-mouth-only` (`tests/visual/frost_mouth.gd`);
  `tests/frostline_far_land_tests.gd` holds it.
- Storm Break, Frostline's sky and light (Caleb's pick from Gemini's two
  looks, with the other look's lamp glow and ice reflections): a cold
  overcast day, never a ski slope. The glacier's sky is storm cloud
  (`cloud_heap` in `planet_sky.gdshader`, off for every other planet) with
  one bright break up the valley (`cloud_gap_dir`, high enough to clear the
  far cliffs from the lake), which a whiteout's haze closes. It reads no
  TIME, so the radiance map is not redrawn. The sun has not moved: the break
  is only sky. Rock in shade stays a readable dark blue, never black
  (`rock_a`, `rock_b`, `_basalt_rock`, `_divide_light`). Amber is the only
  warm colour: every beacon throws a wide pool (`BEACON_LIGHT`), the lamps
  hang their glow in the air in one draw (`_dress_lamp_glow`, gone in a
  whiteout), and they lie on bare ice as streaks (`ice_lamps`, worked out in
  `ice_sheet.gdshader`, at most its `LAMPS`; nothing is drawn twice). The
  streaks do not know what stands in front of a lamp, so only give it lamps
  out over the open valley. On blue snow an orange light goes pink, so the
  beacons' light is yellower than their glow. No light here casts a shadow.
  Checks: `tests/frostline_light_tests.gd`; look with `--frost-walk-only`.
- Performance (`docs/systems/performance.md`): Frostline aims under the
  game's budget, at 2,500 draws or fewer and a 10 ms median at its 8
  enemies, since it is the solo and casual home. Measured before its
  visual overhaul: 4.5 ms first person, 2,178 draws.
- The Feral Stalker's body is sculpted in Blender like the marsh's beasts
  (`tools/blender/creatures`, the "feral" skin's "model"; see
  `marsh-and-ashfront.md`): a furred stalker, its locks of fur a surface of
  their own ("Fur", flat blades drawn from both sides), ice spines down its
  back and a central ice spur on each foreclaw ("Ice"), its hide's fine
  detail fur (the skin's "detail"). It attacks with the stalker's clip
  ("Stalker_Claw"), so its rear and lunge read the same.
- Soot over the hut heaters, oil and leaks inside the Engine, and the closed
  rooms' own reflections are laid last (`_dress_used`): `surface-detail.md`.
