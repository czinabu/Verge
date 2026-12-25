# The Spore Marsh and Ashfront's scenery

Rules for the Spore Marsh's wildlife, fouling, spores and Rootways, and Ashfront's scenery army, battle shelves, horde, flares, low sky, rim fort and kit-clad landmarks. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- The Spore Marsh (DESIGN.md "The Spore Marsh", `worlds/marsh/`): a co-op
  PvE world whose enemy is wildlife, each kind a faction of its own
  (stalker, shellback, bloater) that hunts the others and never its own.
  It keeps to its ground as encounter pockets (`pocket_wake` 90 m, a
  budget of 12; the map's `_bot_spot` names each one's pocket): a forest's
  pack with its hive keeper, a station's pair, the den's stalkers, a
  hummock's lone beast, a lurker's pool and each Rootway's gallery.
  Guns foul there (Caleb's call): with `WorldDef.gun_fouling` over 0 each
  shot adds to `Gun.fouling`, which widens the spread, clears once the
  trigger rests and at full jams the gun (`Gun.jammed`) until a reload; it
  is simulated in `Gun` from the command like the bloom, never touches a
  heavy weapon, and every other world leaves it at 0. A world's
  `death_burst(bot)` leaves a cloud where a bot dies (the bloaters'
  spores): only the authority keeps it (`Raid.burst_cloud`,
  `_tick_clouds`) and hurts everyone in it but its own faction through
  `Combat.deal`; clients hear of it through `NetSession._cloud` and draw
  it from `Raid.cloud_burst`. A beast's body is a model sculpted in Blender
  (`tools/blender/creatures`, the skin's "model" in `Look.SKINS`): one
  skinned mesh baked with its hide's colour, normals and glow, worn on the
  walking skeleton its skin already plays (`CreatureModel.wear`, which
  rebinds it to that skeleton's rest) and dressed in
  `creature_baked.gdshader`, whose fine scales or fur (the skin's
  "detail") repeat across the baked hide and fade with distance. Its
  size is the skin's "height", never `set_stand_height`, so a boss grown
  from a common beast needs a skin of its own (`tests/marsh_tests.gd`
  holds the Grey Matriarch to it). Its
  surfaces are named for what they are drawn in ("Hide", "Shell", "Bone",
  "Glow", "Soft", "Weak", "Moss", "Cap", "Fin", "Ice", "Fur"). Its attack
  is a set of clips keyed on that skeleton (the skin's "attack_set",
  `BeastAttack`, `tools/blender/creatures/attacks.py`; melee.md), played
  from the melee's own windup, blow and recovery
  so the windup a player parries is the one they see. A skin without a
  model still builds its beast in code like the walker's ("creature",
  `ActorSkin._build_creature`). A skin marked "bare" shows nothing in the hand. A world makes a kind
  feint more than its ring with the bot's "feint_chance" meta. Kinds that
  are one family (a brood keeper and its broodlings) share a kind through
  the world's `KIN`, which `can_damage` compares. A bot with the meta
  "lies_low" (the lurkers) sits crouched at its post until it sees
  someone, and a skin's "lurks" share sinks a crouched body (view only;
  the crouch is what replicates). A "spawn_guard" marker's "brood" metas
  make its guard spill extra bots near a player (`Raid._tick_brood`,
  authority only, counted in `is_guard`), and a cache marker's "hive"
  meta keeps that cache sealed while the guard with the same "hive" stands
  (`Raid._seal_hives`, `LootContainer.sealed`). The forests' close air is
  a planet's `close` mood the map blends in by its "close_here" meta
  (`Look.close_cover` brings the depth fog's floor down like a storm's),
  view only; what a bot sees there is `WorldDef.sight_at`, never the
  view. Rain storms are the shared weather with `weather_kind` "rain"
  (`RAIN_*` in `worlds/marsh/world.gd`): sight, shot and footstep reach
  and fouling all come from the cell where it happens, and down a
  Rootway is out of it (`sheltered_at`). Their look and sound are the
  "rain" weather kit (`Look.WEATHER_KITS`, its "sound" a synthesized
  `Sfx` loop), view only. Its scale and floor are view only (`worlds/marsh/flora.gd`,
  built by the map where `Look` is on): far giants drawn in the haze
  (`giant_haze.gdshader`, standing at `Flora.giant_spots`, veiled under
  the caps and in a storm by `Flora.set_veil`) and the forest floor's
  plants, one MultiMesh a kind on dry ground clear of the stalks, from
  their own seed. A beast built in code wears `creature.gdshader`
  (`ActorSkin._creature_hide`, freckled by `CREATURE_FRECKLES`, which
  every "creature" kind needs an entry in), patterned in the piece's own
  space so it stays on the body. Check by eye with
  `visual_check.tscn -- <dir> --marsh-only`.
- The Rootways (DESIGN.md "The Spore Marsh (the Rootways)",
  `worlds/marsh/rootway.gd`): the marsh's dungeons, part of the one
  running world, laid out alike in each one's own frame (`Rootway.frame`:
  x across, z inward from the mouth, y the world's height) from
  `Rootway.ROOTWAYS`, whose mouths sit on whole even metres so the cut
  lies on the ground's samples. The cut is a hole in the ground
  (`Rootway.holes`, set on the `Terrain` before its collision and mesh are
  made, also off the main thread in `prepare_shared`), the black water is
  drawn round it (`water_pieces`), and nothing of the floor's dressing
  grows in it (the map's `in_cut`). Everything under the ground stays
  under the deepest pool's bed (`ROOF` plus its thickness). Each Rootway
  is its own `NavigationRegion3D` holding only what is walked on and round
  (floors, the pillar's foot, the knots); its walls and roof sit beside it
  so no mesh is baked over their tops (baking them with the open ground
  tangles the layers), and a `NavigationLink3D` joins the ground at the
  mouth to the ramp. Inside (`Rootway.inside`) is sheltered and in close
  air for the view (the map's "close_here") and for bots (`sight_at`). Its
  keeper runs on the `Raid`'s keeper machinery (see `frostline.md`): its
  sockets, vents and vault are markers named by its kind in "keeper", the
  world builds it in `make_warlord` from the "boss" meta, `roll_vault`
  pays its shares, and the map draws the vents (`show_purge`, indexes
  in "purge" marker order) and lights the chamber from the "keepers" meta
  (`Rootway.animate`), view only. The passage and chamber sit `BEND` across
  from the line of the mouth; `Rootway.inside` and `way_at` know it, so
  anything placed past the gallery adds it. Every gap in it is 9 m or more.
  Each entry in `ROOTWAYS` names its keeper's kind, the faction it is made
  from, what it calls out of its sockets ("" for no sockets) and whether
  its chamber stands snags (`SNAGS`, "boss_snag" markers, solid trunks in
  the floors' body so bots path round them) instead of the low knots. A
  way's vents are `VENTS.size()` "purge" indexes from `index *
  VENTS.size()`. The Shellback Elder's charge is a dash-strike with
  `MeleeWeapon.dash_through`, started by its brain as any dash-strike is
  ("dash" 1.0, "dash_every" by phase through `WorldDef.on_keeper_phase`),
  and its snags stagger it through `Raid._check_snags` on the authority,
  so the stun reaches clients with the actor's state. A way with "pools"
  floods its chamber (`FLOOD`, view only) and places "boss_pool" markers
  (`POOLS`); its keeper dives on the Raid's keeper machinery, and the map
  stirs a pool's ring while that keeper's body is down at it
  (`Rootway.animate` with the bodies the map finds by their "boss" meta,
  at most once a second while one is missing): its crouch, which every
  machine has from its commands, is what says it is down. Check by eye with
  `visual_check.tscn -- <dir> --rootway-only [--way N]`.
- The scenery army (DESIGN.md "The scenery army", Caleb's call): Ashfront's
  far fights are view only (`worlds/ashfront/battle.gd`, added by the map's
  `make_battle` only where `Look` is on): no collision, no `Combat.deal`,
  nothing sent online. They fight only on the battle shelves past the rim
  (Caleb's call: never anywhere a player can go, so nothing vanishes in
  front of one): the map's `SHELVES` and `SHELF_STEPS`, stepped into the far
  land by `FarLand` (the horizon keeps its mountains off them through
  `Planet.horizon`'s `peaks_kept`), stood on through the map's
  `scenery_height`, all past the map's edge walls. A new fight goes on a
  shelf's flat (`shelf_flats`), never on the field; anything that must sit
  out there (the low sky's targets, smoke, the horde) asks
  `scenery_height`, not `ground_height`. `keep_off` stays as a last guard
  for a flier. Its soldiers are far copies of the armies' own riflemen
  (the world's `dress_extra`), baked once per run in a world of their own
  (`PoseBaker`, shared with the real bots far off, `FarBodies`) into one
  mesh per pose and drawn one MultiMesh per pose
  (`extras.gdshader`: dithered fade, grown to `min_px` on screen, no fog,
  hidden by a storm through `veil`). A round from the local player's gun
  or a shell drops one on that screen only. The horde behind them
  (`worlds/ashfront/horde.gd`, the map's `make_horde`) is laid once and
  moved only on the graphics card: keep it that way (no per-figure work a
  frame). The flares over real fights (`worlds/ashfront/flares.gd`) look
  at a few actors a second, never all of them, and keep at most `LIGHTS`
  lights. Everything of the far war asks `GameSettings.war_share` for how
  much of it to show (the "Far battle scenery" row each graphics pick
  sets); a new piece of it does the same. Check by eye with
  `visual_check.tscn -- <dir> --battle-only [--fov <deg>]` (with
  `--fixed-fps 60`). The busy low sky over it is view only too
  (`worlds/ashfront/lowsky.gd`, the map's `make_low_sky`): gunships rake
  only scenery fights (`may_rake`: as far from everyone as a fight is
  placed) and wrecks come down only past the rim; check with
  `--sky-only`.
  The planet doom over it is view only too (`worlds/ashfront/doom.gd`,
  added by the map after the sunshafts): the ashland sky hangs a
  shattered moon (`body1_cracks`, see the planet kit) and pieces of it
  fall burning past the rim (`fall_every`, sooner with the war, thinned by
  `GameSettings.war_share` like the rest of the far war) and land with a
  flash, a boom delayed by distance and a small kick of the view
  (`PlayerController.kick_view`); dry lightning flashes in the low cloud
  (`bolt_every`). Ash falls with the embers (the map's `_ash`, following
  the camera like its weather). A shot that wants a fall in view sets
  `toward`. Check with `--ashfront-only` (its "doom" view) and
  `planet_check.tscn -- <dir> ashland` (`ashland_body`).
  The air at the camera is thick too (Caleb's pick, "Thick air around
  you"): `Look.weather`'s "flakes" (small grey ash flakes) and "sparks" kept
  in a small box round the camera (the map's `NEAR_AIR`, `_near_air`), as
  thick as `war_share` allows and thinned in a storm. No speck of any
  weather drifts right at the lens: each fades in from
  `Look.weather_clear_near` to `weather_clear_far` metres off, the flakes
  from `flakes_clear_near` to `flakes_clear_far` (past a third person
  camera's own figure), after Caleb's playtest where big pale flakes up
  close read as snow or spots on the lens. The falling ash ("ash" and the near
  "flakes") is charcoal, small sharp specks drifting slowly sideways and
  fluttering, lit by the scene (`Look._charcoal`: sRGB colour, per-vertex
  lit), so it is dark in shadow and catches the light only near fires and
  toward the sun; the glow comes from the embers and sparks alone (Caleb's
  playtest: grey specks washed the scene out). Smoke cards (plumes, flak puffs,
  the war column) use `Look.smoke_puff`, a fine eased puff, never the small
  dot magnified. Every plume grows and fades by the same pictures
  (`Look.life_curve`, `Look.life_ramp`): give one another ramp, never change
  the one it shares. A particle smoke card is `Look.smoke_card`: its colour
  ramp is read as sRGB, the colours written (read as linear, the default,
  dark smoke drew pale grey-peach on Forward+ while the compatibility
  renderer hid it), and it fades in a few metres from the lens; the war
  column's shader converts the same way. In all-out war the sun shafts
  nearly close (`sunshafts.gd` `WAR_DIM`) and take an amber tint. Check
  the air with `--ash-air-only` (each view quiet and in all-out war;
  `ASH_AIR_VIEWS` picks some views, `ASH_AIR_STEPS` a step, and
  `ASH_AIR_HIDE` turns parts off to find what a patch in a shot is).
  The big guns past the rim are view only too (`worlds/ashfront/barrage.gd`,
  the map's `make_barrage`, Caleb's pick, "Big lit explosions"): heavy
  shells land on the battle shelves or the far land past the map's square
  (never the field), each a flash, a wide glow in the haze, a light (at
  most `LIGHTS` at once), a fireball and a dark column
  (`ShellView.blast_cloud` at `size` times a shell, at most `CLOUDS`
  hanging), its boom late through the `Soundscape`, and any scenery
  soldier under it drops (`battle.shell_landed`). The rate follows the
  war, `war_share` and a storm's cover; of a few spots each shell takes
  the one most in front of the camera, so they are seen. Check with
  `--ashfront-only` (its "blasts" view).
  The flak over the far lines (`worlds/ashfront/skyfire.gd`) bursts
  overhead too (Caleb's pick, "The war overhead"): `OVERHEAD_SHARE` of
  its clusters burst high over the field (`OVERHEAD_HEIGHT`, over the
  fighters' height), never low enough to read as a hit near anyone.
  The fortress line on the rim (`worlds/ashfront/rim_fort.gd`, the map's
  `make_rim_fort`) is view only too: it stands on the crest between the
  edge walls and the terrain's end (`LINE`, 317 m out), where
  `scenery_height` still reads the field's own terrain (past 318 m the far
  land drops away and anything there is hidden behind the crest). Nothing
  of it may reach in past the edge walls, since a flier can get there and
  it has no collision: a long piece runs along the wall, never across it.
  It is merged once into one mesh a side with one surface a material
  (`KEYS`, through `KitMesh`); keep a new piece in those few surfaces,
  never a node of its own. Only the breaches' smoke
  is a node (the map's `_smoke`, through `smoke_maker`). Rubble on the
  slope stays on its steep top, as the planet's rocks do. Check with
  `--rim-only`, which ends looking up at two breaches.
  The field's greybox landmarks are clad in the same kit
  (`worlds/ashfront/kit_dress.gd`, called from the map's dressing): the
  map's plain boxes stay the collision, and the kit pieces are laid over
  their faces, merged into one `KitMesh` node a landmark (`KitMesh.raised`:
  the merging on another core, the mesh a surface a turn, so a landmark
  never costs the frame it appears in; `smooth-trips.md`). Kit pieces keep
  their UVs and wear the kit's own trim sheets (`Look.kit_trim`,
  `KitMesh.trims`, the "t1" to "t3" keys), tinted per landmark; plain
  boxes in the same mesh use `Look.surface`. The rim fort carries
  `walk_through` (it stands past the edge walls). A piece may
  stand out from the box under it by at most `SKIN` (0.3 m, inside the
  collision check's own skin), so nothing you can see is a ghost: wall
  panels only from `FLAT_PANELS`, posts set into the corners, and
  anything deeper needs a solid of its own in the gameplay pass. Cladding
  draws from its own RNG. Wrecks keep the boxes `_add_wreck` builds as
  their collision (`_boxes_since` records them for the dressing): a tank is
  drawn as the tank wreck model with its boxes hidden, the other kinds
  have their boxes plated (`clad_box`, `HULL_PANELS`). Check with
  `--kit-only` (`--kit-only wreck` for the wrecks, one of each kind up
  close). Every wall `_add_wall` builds and every steel plate is faced
  in short kit panels (`_dress_walls`, `SHORT_PANELS`); the relay mast on
  Signal Hill is a box drawn as a lattice of pipe columns (`_mast`).
  Supply piles (the kit's crates, tarped crates and barrels, `CLUTTER`)
  are placed in the gameplay pass with their own seed (`_add_clutter`,
  after everything else, asking nothing of `_pads`), each standing in a
  `SolidProp.box` cut to it, and drawn by `_dress_clutter` in the kit's
  prop textures (`KitMesh.prop_trims`), its barrels in scanned rust where
  the scans are there. Heaps of scanned scrap, broken concrete and burnt
  trees (`SCRAP`, `SCRAP_HEAPS`) stand about the open field the same way
  (`_add_scrap`, its own seed, after the clutter, clear of the barricades
  and of each other), each piece a `SolidProp.box` its scanned size (a
  burnt tree only its trunk), drawn by `_dress_scrap` through `ScanProps`
  (plain boxes where the scans are missing). The barricades
  (`_dress_cover`) wear the scanned concrete barrier, sandbag wall and
  corrugated sheet wall stretched to their boxes (`_cover_scan`), which
  stay the cover, and fall back to the made courses, foot and stripes.
  The giants (`giants.gd`) gather each moving part's hull (the body,
  head, each hip, knee and foot, the capital ship, each dropship) into
  one `KitMesh` node named "Hull" (`_merge_hulls`): the big boxes that
  give the shape, broken up by `_plated` (armour ribs proud of the top
  and flanks, machinery blocks on the back, rows of lit ports), kit pipe
  columns and vents, turrets, aerials and engine bells, from their own
  RNG. All of it is far silhouette in the skyline's hand-hazed shading:
  hull in `Look.trim("distant_relief")` (faintly lit by how a face
  turns, so ribs and plates read), ports and engines in
  `"distant_window"`. Lights and the eye stay nodes of their own, so
  the weather and the fade still reach them. The skyline past the rim
  (`_dress_horizon`) is one `KitMesh` node too ("Skyline", a surface for
  the dark hulks and one for the lit city), its blocks given a broken
  roofline (tanks, plant, aerials, hanging slabs) from their own seed.
  Check with `--kit-only giants` and `--kit-only skyline`.
- Ashfront's ground is worn by the war, so no stretch of the field looks
  like the next (Caleb's playtest: one flat brown surface). `map.gd
  _dress_scars` lays every crater's burnt bowl and the pale earth thrown
  out round it, wind-laid drifts of grey ash across the brown, small burns
  where shells fell and oil under the wrecks, all as marks draped on the
  ground in one mesh (`GroundDress.marks`), and rubble spilled round every
  building, wreck, crater lip and burn (`GroundDress.debris`, one
  MultiMesh a kind, nothing taller than a step), with litter at its real
  size (`_litter`, `LITTER_SIZE`, its own seed: ammo cans, boxes and
  crates behind the barricades, wheels and tanks by the wrecks) and flat
  spills of broken concrete by the buildings and craters. Its own RNG, so the rest
  of the dressing never shifts. The roads, ruts and scorched beds under the
  cracks wear scanned ground (`Look.trim` "track", "rut", "scorch"), not
  flat paint. The marks are `ground_mark.gdshader`'s: a trail (`"path"` in
  a mark: tyre ruts and boot prints from each gate, `_gate_trails`) is one
  more strip in the same mesh, not a draw. Check with `--ashfront-only` (`ASH_VIEWS=field,runway` for a
  few views).
- Ashfront is the "buried front" (Caleb's pick, 22 Dec 2026): an army dug
  in for years while ash buries it, with riveted iron gates. The pieces are
  built in `worlds/ashfront/buried.gd` and hung by `_dress_outposts` (the
  gates and yards), `_dress_drifts` (ash against walls, buildings, wrecks
  and barricades), `_dress_patches` (the Works' boarded windows, plates and
  sandbags) and `_burn` (tank wrecks as rusted steel with ash on top).
  Rules that keep it looking right: ash is a dirty, warm mid-grey, never
  pale or blue, or it reads as snow (`ASH`, `ROOF_ASH`, the ashland's
  `patch_a`); it lies torn over dark churned earth and does not glow
  (`patch_molten` 0); glowing cracks are few, thin and only in bare earth;
  shade is filled cool, so the red belongs to the sky and the fires; green
  is only for safe ground (the gate's lamps, sign and line). Rules that keep
  it affordable: each outpost is one merged mesh, all the drifts another,
  all the patches another. Rules that keep it honest: every piece stays
  within the skin of the plain box under it, except ash and litter lower
  than a step (`DRIFT_HIGH`), and nothing hangs in a gateway under head
  height (`hook_reach`). Checks: `ashfront_buried_tests.gd`,
  `collision_tests.gd`; see it with `visual_check.tscn -- <dir>
  --ash-walk-only` (`--views 01_yard_out,08_tank`), which also prints each
  view's draws.
- The light along the way in (Caleb's lighting pass, 22 Dec 2026,
  `worlds/ashfront/lights.gd`): sodium floodlights on both faces of every
  gate's beam, the glow each lamp hangs in the smoke, beams under the
  Works' street lamps, one unburnt wreck smouldering by each gate's trail,
  and a furnace glow the Forge stands against. Rules: warm light marks work
  and fire, green stays only for safe ground, and the shade between stays
  cool. Every glow on the map is one draw (`Look.halos`, `lamp_halo.gdshader`)
  and every lamp beam another (`Look.trim("lamp_beam")`, merged cones); a new
  lamp is one more entry in `glows` and `beams`, never a node of its own. The
  lights cast no shadow and fade out with distance. `Look.show_lamp_glow`
  hides both in a storm. A big fire-lit plume (`_smoke`) never stands by the
  trail: its cards hang a red sheet over the view. Embers and near sparks
  are thin orange streaks along their flight (`_streak`), since round dots
  burnt out to white and read as snow. Loose ash snakes over the ground in
  the ground's own shader (`blown` in `planet_ground.gdshader`, the
  ashland's `"blown"`), so it lies on every rise and costs no draw. Checks:
  `ashfront_lights_tests.gd`; see it with `--ash-walk-only`, which draws on
  the High pick (a cloud machine otherwise starts on Lowest, with no fog,
  bloom or bounce light).
- Ashfront stands in thick lit smoke (Caleb picked the strongest of three
  strengths, after Ready Player One's Planet Doom): from 32 m the smoke
  builds a layer at a time and is full by 170 m, in quiet
  (`PlanetTypes.ashland`) and in all-out war (`map.gd`
  `_build_environment`) alike, so the air never clears when the war peaks.
  A fight at 30 m is clear and a figure at 50 m still stands out. To make
  it thicker, bring the depth in; a higher `fog_density` or a paler
  `fog_color` turns the far wall, the ships and the skyline to flat pale
  cutouts, seen best from mid-field (`--ash-air-only`, `player_city`).
  Checks: `ash_air_tests.gd`.
- Ashfront's buildings are modelled in Blender, from code
  (`tools/blender/build_buildings.py`, the kit in `tools/blender/buildings`):
  the Foundry's, Signal Hill's and the Breach's blocks (`block.py`: storeys,
  ledges, piers, deep-set windows lit, dark or burnt out with soot over
  them, a broken parapet), the Works' halls (`hall.py`: a steel-framed
  street front with shutters and ribbon windows, precast backs and ends,
  sawtooth roofs over the solid teeth, or a flat roof with only a low lip
  and skylights, since nothing taller may stand ghost-like on the box),
  their open-fronted sheds
  (`shed.py`: worked insides, lamps, trusses under the roof), their stacks
  (`stack.py`, all alike, so drawn together by `Look.building_field`). The
  game never loses its plain solid boxes: a model is the look only, built
  at its box's exact size (each a file named by it, `map.gd`
  `building_models`), filling it and standing no more than trims proud of
  it (`tests/building_model_tests.gd`). Dressed by `_dress_buildings`
  (`Look.building_model`): the model casts no shadow and the box (and a
  sawtooth's teeth, a stack's box) turns shadow-only, one plain draw a
  shadow split where the model would be many; faces are named for kit
  materials (`Look.building_material`) on the world-space triplanar
  surfaces, so models carry no UVs or textures, and Godot makes their
  levels of detail on import. A box whose model is missing keeps its old
  dressed look. After changing the layout, write the list again
  (`game_buildings.gd`) and rebuild (README "Buildings"). Still its own
  build: Carrier Grave's wreck (boxes clad by `kit_dress.gd`, which read
  better there than a first Blender hull did). The Forge is a model of its
  own (`assets/buildings/ashfront/forge.glb`, made by ChatGPT from
  `tools/blender/astra/forge.py` to the envelope of its tier and tower
  boxes, Caleb's pick of the sloped-buttress concept): three levels of
  detail it brings itself (`FORGE_LOD_SWITCH`, `Look.authored_lods`), kit
  materials by name, and its own shadow (the level drawn), since its
  furnace mouths and truss webs sink into the boxes and the boxes' shadow
  would bury them; the boxes stay solid but are not drawn. The sloped
  armour at the foot of tiers 1 and 2 is solid too, as the model's
  `_COL` guides step it (`FORGE_BUTTRESSES`, on the server as on a client;
  `tests/forge_model_tests.gd` holds the two to each other). Without the
  model the boxes are clad as before (`_clad_forge`). See it with
  `visual_check.tscn -- <dir> --forge-only --tag <tag>`.
  War damage you can see from afar, with the solid boxes reshaped to match
  (Caleb's "yes", 3 Dec): a block 10 m or taller and 6 m or more a side has
  one top corner shot off (`map.gd` `_notch_for`, the corner turning with
  each building so the skyline varies). Its main box stops at the broken
  floor, a storey and a half down, and two upper boxes make the L around
  the hole (`_notched_top`), so a player can stand in the crater and take
  cover behind its broken walls; rooftop props in the hole drop to its
  floor. The model's file carries the corner (`block_<size>_n<e|w><s|n>`)
  and shows the broken floor, rebar, torn slab edges and opened rooms
  (`block.py` `_hole_inside`, cut through by `Builder.voids`). Shell
  craters on walls (`bkit.craters`) are looks only, not holes, so the boxes
  stay whole; some burnt-out windows and opened rooms smoulder with an
  ember glow (the `ember` material). The test drops rays into each notch.
  The street level is lit, not black: a model carries empties named
  `light_<kind>_<n>` where it shows a wall lamp or a burning room
  (`bkit.lamp`, the notch's fire), and `Look.building_model` hangs a real
  light at each (no shadows, at most `Look.BUILDING_LIGHTS` (3) a building,
  faded out past `BUILDING_LIGHT_FADE` m); a shed's lamps stay looks only,
  since `_shed_light` already lights it. Blocks' ground floors are lit more
  often than their upper ones. Work lamps hang under the Works' catwalks
  and gantries (`_dress_works`). The Forge core's slag lies in ragged
  puddles with a cooled crust round them (`_puddle_mesh`, Look's "molten"
  trim), never flat discs; all the puddles' crusts are one mesh and all
  their slag another, and the work lamps' fixtures one more. Kinds the game
  draws alike share a surface in the models (`bkit.SAME_DRAW`: soot with
  the gutted rooms), a draw less a building.
  Their walls are scans at true size (Look's "brick_old", "concrete_weathered",
  "cladding" and "steel_rust" surfaces, a tile 1 / scale metres across, so a
  brick is a brick's height): a block wears old brick or weathered concrete
  by where it stands (`map.gd` `_facade`), a hall weathered concrete with
  ribbed cladding on its shutters, the scan's own colour only shaded by the
  box's tint. Their glass shows a room behind it (`window_rooms.gdshader`,
  interior mapping: the eye's ray is followed to a back wall, floor or
  ceiling a storey high, the storey set per building through the
  `storey` instance parameter), lit or dark as the model says, some with a
  desk or blinds, a few flickering; from past 25 m a lit room fades to a
  plain lit window so it still reads across the field.
  Check with `--ashfront-only` (`ASH_VIEWS=works_front,foundry_block`),
  which prints each view's draws, objects and primitives.
  The close-up kit (Caleb: the buildings read low-poly and blocky; he
  picked it on one block, then for all of them): every building but the
  Forge is built from `weathered.py`. Walls stand back 16 cm between
  piers, pilasters and floor beams that stay at the solid box's face;
  every edge is lofted and chipped, never a straight arris; windows are
  steel sashes with single panes gone, some with a low fire behind; broken
  ends are ragged with their rods showing; ash and rubble drift against
  the foot, within 0.75 m of the solid box (`building_model` checks it).
  The Works' catwalks, gantries, stairs, crane and fallen girder are one
  model (`steel.py`, `works_steel`), dressed over the plain boxes, which
  stay for collision and cast the shadows (`map.gd` `_dress_steel`); move
  one of those boxes and the model must be rebuilt. Wear is painted in the
  vertices (`COLOR`: red open to the air, green its coat whole, blue free
  of soot) and read by the surface shader's `masked` (`Look.surface`
  "masked", "under": the brick that shows where the render fell), so it
  adds no surface and no draw. A mesh with no vertex colours reads white,
  which is no wear. See it with `--ash-buildings-only`
  (`tests/visual/ash_buildings.gd`).
- Approach cover (Caleb's pick "Cover to close the gap", 2 Dec: rather
  than weaken guns up close, break up the open ground so a blade can close
  on a group of shooters). No open spot of the field (off the roads, sites,
  the Works, drop points and camps) should be more than `APPROACH_GAP`
  (15 m) from something that hides a crouching body: anything solid a
  crouch tall, a trench or sap, a deep crater's bowl or a smoke screen
  (the map's `cover_gaps`, the grid every check reads). The saps are dug
  first, in `_plan` (`_plan_saps`, `SAPS` zigzag trenches in from the outer
  field between the drop points, their own seed, kept in `_saps` apart
  from `_trenches` so nothing placed with the layout's numbers moves); then,
  after everything else stands, `_add_approach_cover` drops small tank
  wrecks (tanks only: the other kinds' dressing is drawn for big wrecks)
  and barricade lots on the spots furthest from cover,
  widest first, at most `APPROACH_MAX`, lending `_add_wreck` and
  `_add_cover` its own RNG. Only those that hold a screen burn (a fire is a light and a plume). The first `SMOKE_SCREENS` wrecks at least
  `SCREEN_APART` apart burn oil and hold a smoke screen: a "smoke_screen"
  marker (meta "radius", "height") that the `Raid` turns into standing smoke
  (`Smoke.add_standing`, which hides people from bots for good), drawn as a
  low bank of the same size (`_dress_screens`, `_smoke_bank`) so eyes and
  bots agree. It must not become a melee map: long sightlines over open
  ground (25 to 60 m, eye to eye) stay at least half clear (66% before,
  about 59% now), and a new piece of cover on the field goes through the same
  grid rather than a hand-placed list. Checks: `approach_cover_tests.gd`;
  measure a blade against a group with the duel bench's `--cover` (the same
  rule laid between the fighters, `--smoke` for a screen); see it with
  `visual_check.tscn -- <dir> --approach-only`. It must stay cheap to
  draw: the approach tanks are drawn together (`Look.prop_field`, the
  model baked once and one MultiMesh a material and 160 m square, about 80
  draws for all of them instead of one a surface a tank) and leave no
  litter behind them (`_dress_field` reads only the layout's cover spots).
  The approach cover once added about 1,600 surfaces to the dressed map
  (2,935 to 4,536), and that showed up as a slower frame on a real GPU.
- Rising air (DESIGN.md "Rising air", `_add_rising_air`): off the burning
  wrecks at least `AIR_APART` apart whose way up is clear of roofs, high
  ground and the titans (`_air_clear`). The column starts at the wreck's top
  and leans with `_smoke`, whose drift it copies (`FIRE_AIR_LEAN`,
  `FIRE_AIR_BEND`): the smoke is its only sign, so change them together.
- Oil, tyre marks, burns, rust and soot in Ashfront's Works, on its buildings
  and in the gate yards are laid last (`_dress_stains`): `surface-detail.md`.
