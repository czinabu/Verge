# Social spaces

Rules for clans, the Concourse's megacity and people, the War Room, squads and friends, safe zones and squad portals. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- Clans (`core/social/clan_service.gd`, `NetSession.clans`): the server keeps
  who is in which clan, keyed by account id, in one service shared by every
  session like the `StashService`. A client only asks (`NetSession.clan_ask`)
  and shows `clan_state`; the clan hall's terminal in the plaza is the view
  (`core/social/clan_panel.gd`). The `Raid` never asks about clans: before
  `add_player`, `NetSession` calls `Raid.set_team(owner, team, title)`, and
  a team is simply a shared side key, so strongpoints, drops and visor tags
  follow with no second mechanism. `Actor.clan` (set by the authority only
  where gear is at stake) stops friendly fire in `Combat.deal`;
  `Actor.clan_tag` is for views and is worn everywhere. Nobody changes clan
  while deployed.
- The Concourse's megacity (Caleb's "tall and grand"): the deck is one
  terrace part way up a city, not its roof. `worlds/plaza/megacity.gd`
  (view only, built by the map only where `Look` is on, its own RNG) stands
  rings of towers from a canyon floor far below (`FLOOR_Y`) to over a
  kilometre above, landmark spires, skyways (the near ring tied out past
  the rail, `_ties`), a monorail ring, lit signs and air traffic.
  Windows are never geometry: `megacity.gdshader` lights them floor by floor
  from the world position (only the far rings now, see the believable towers below)
  and does its own haze; the traffic is three MultiMeshes flown by
  shaders alone (the flying craft and the trains, below). All of it is a handful of meshes, so a new tower
  is a box in the same batch, never a node. Its meshes are worked out on
  other cores, most of them before the trip (`Megacity.prepare`), and it goes up a
  step at a time (`smooth-trips.md`): draw from its RNG in the same order, or
  the skyline changes. The map asks the view to draw
  out to `VIEW_FAR` (its "view_far" meta). Check by eye with
  `visual_check.tscn -- <dir> --hub-only`.
- The city's believable towers (December 2026: Caleb found the background
  towers skyscrapers only from a distance, picked a mix of pale stone and
  dark glass with neon, then asked for more in the neon ones). The tie
  towers and the first two rings (`FULL_RINGS`, everything within 900 m)
  wear one of nine designs (`DESIGNS` in `worlds/plaza/skyscraper.gd`):
  piers, ledges, plant floors, balconies, lit terraces and an open crown,
  3.8 m a storey. Each design is one mesh shared by all its towers, with a
  lighter one past `LIGHT_FROM`; a tower differs by its height, its turn,
  its `seed` (which rooms are lit) and its `accent` (its neon). A new look is
  a new entry there, never a mesh per tower. A neon design is dark glass
  whose tubes and bands of light wash the storeys beside them in its accent,
  with pulses climbing its mullions, rooms and sky lobbies in its colour and,
  with "brace", lit crossed bracing. The towers and the spire on the deck
  keep their Blender models and wear the same glass (`model_glass`, worked
  out from the place on the model). The monorail and the skyways near the
  deck are the same kit's. `skyscraper.gdshader` draws rooms behind the
  glass, the night sky and the city mirrored in it, and frames proud of it; below
  a pixel all of it becomes its average, so nothing shimmers. Its haze must
  stay the same as `megacity.gdshader`'s. The rings further out stay boxes.
  A tower still draws the numbers of the plain one it replaces (`_unbuilt`),
  so the far skyline does not shift. Check by eye with
  `visual_check.tscn -- <dir> --skyline-only` (nine matched views);
  `tests/skyscraper_tests.gd` holds each design to its triangles.
- The city's flying cars (December 2026: Caleb asked for the towers' rework
  on them; they were stretched boxes on perfect circles, flying through
  towers and each other). Then, at his word, vans, buses, haulers and real monorail trains
  joined it. The car is built in code (`worlds/plaza/skycar.gd`):
  a lofted body, a glazed canopy, a thruster at each corner, lift panels
  under it, a full mesh nearer than `CAR_LIGHT_FROM` and a light one past
  it (the shader shows one of them; only the roads that come by the deck
  carry both). `skycar.gdshader` draws its shut lines, the people behind
  the glass and what its paint mirrors; its haze and mirrored sky must stay
  the megacity's. `skycar_glow.gdshader` is the glow round its lamps, never
  under a few pixels, which is what a far road is seen by: white ahead, red
  behind. The bigger craft are entries in `CRAFT` (`skycraft.gd`), numbered
  as the shader's `craft` and with their extra length in
  `SKY_LANES.LONGER`, so a stream leaves them room; the long ones keep to
  the slow outer streams. A train runs on a road of its own along the beam
  (`railed`: no wander, no lean). Each of `LANES` is a road (`sky_lanes.gd`): a closed loop worked
  out once that finds its way between the towers, over or under the
  skyways and never over the deck. Anything new that stands in the city
  goes in `_solids` or `_spans`, or cars fly through it. A road is two
  streams each way, each at one speed so none catches another; the shaders
  fly it (`skycar_flight.gdshaderinc`) as a smooth curve, a car leaning
  into a bend by its speed, and every rate fits the clock's hour, so
  nothing jumps when it starts over. The CPU never moves a car. Check by
  eye with `visual_check.tscn -- <dir> --traffic-only` (`--film 4` for
  frames) and `--skycar-only` (the car alone, in seconds);
  `tests/sky_traffic_tests.gd` holds the roads clear of the real city.
- The glass rim keeps its solid rail and overlooks a traffic lane 21 m
  below the deck. `PlazaDress` follows
  `SPIRE_SHAFT` with a single light mesh and dresses the eight bench
  colliders with round-ended stone beds of grasses and ferns. Each collider uses the
  same convex hull with a 3 m straight section and 0.5 m radius ends.
  Only the open terrace windows opt into the extra ridge contrast.
  Keep the view separate
  from the spawn ring, walking lanes and podiums. For populated captures
  set `HUB_LOCALS=1` and `HUB_VIEWS=promenade,market_walk` with the hub
  harness. This adds the client's local crowd alongside the raid.
- The Concourse's pale stone (Caleb's pick of two painted looks, December
  2026: "Grand Terminal", warm pale stone with dark bands and bronze, plus
  the other look's lit trees and climbing plants; pictures in the project
  folder `concourse-art-slice/`). The floor is one drawing in world space,
  `concourse_stone.gdshader`: slabs, the dark bands and thin light lines
  down each boulevard, the rings round the spire (17, 28 and 40 m, the last
  two lit) and the fountain, and panels of bronze fans. Every paved slab
  and the open deck (`PLAZA_DRESS.paving(true)`, a deeper tone) wear it, so
  they join by themselves. A new line in the floor goes in that shader,
  never as a strip of glowing boxes, and the floor stays flat, open stone:
  no beds, steps or props on it. A boulevard's length and the fountain's
  place are written in both the map and the shader; change them together.
  Standing stone is `PLAZA_DRESS.wall`
  (`concourse_wall.gdshader`): its flutes and the warm wash up from its
  foot are shading, not geometry or lamps. It clads the towers' feet
  (`_clad_foot`), the spire's base (the four faces with signs stay dark so
  they read) and the gate wall. The gate arches, the signs, the spire's
  shaft and the city are left as they were. Lamps, trees, benches, plants
  and the fountain are pieces of `worlds/plaza/plaza_kit.gd`: one mesh and
  the one shared material each, asked for with the map's `_piece`, solid
  through `_solid` and `_solid_drum`. Leaves are cut in geometry (no
  see-through textures, so no overdraw), and trees and plant panels swap to
  a light version past `NEAR`. `tests/concourse_kit_tests.gd` holds each
  piece to its triangles. The sun's and lamps' shine on the stone is turned
  down (`light_specular`); at full they burn white patches into it. Check
  by eye with `visual_check.tscn -- <dir> --concourse-walk-only`, which
  shoots the same eight views each time and prints what each costs
  (`--launch` for the release build's gates).
- The Concourse's light (Caleb's lighting pass, December 2026) is
  `worlds/plaza/plaza_lights.gd`: warm pools under the lamps and skybridges
  against a dim night (`ambient_energy` 0.72; raise it and the pools and
  gate colours wash out), each gate's colour out over the stone in front of
  it. The
  crowd leaves no frame time, so every glow is one draw, every beam another,
  no lamp casts a shadow and each fades out by 170 m. A stretch with no lamp
  post is lit by the floor's own drawing, never by a new lamp: small lamps
  set in the wide ways' slim bands (`inset_*`), the lines' spill
  (`line_spill`) and the city in the polish (`city_sheen`). That light falls
  on the stone only, not on people. `tests/plaza_lights_tests.gd` checks it.
- The Concourse's sky (Caleb's "moonlit night" pick, 24 December 2026) is
  `city_sky.gdshader`, asked for with `Look.atmosphere`'s "clouds" and
  "sky_look": the gradient, the stars and the moon are worked out, the
  clouds are a real sky photo's shapes with its light taken out
  (`tools/sky_clouds/make_clouds.py` makes one from any CC0 "puresky" .hdr),
  lit by the city from below and the moon from above. Three things keep it
  one place: the sky's `fog_color` is the towers' `haze_low`, or the canyon
  floor draws an edge at the horizon; every shader of the city has the same
  `haze` (`tests/city_sky_tests.gd` checks both); and the glass's
  `sky_high`, `sky_mid` and `sky_low` follow the sky's colours. The one
  shadowed light comes from the moon (`MOON` in the map). The shader never
  reads `TIME`: a moving sky redraws the light map of the world every frame.
  A changed sky needs a new portal picture (`docs/systems/portal-look.md`).
  Check by eye with `visual_check.tscn -- <dir> --concourse-sky-only`.
- The district buildings (the clan hall, the flight club, the four apartment
  blocks, the arena's gatehouse, the transit hall, Market Row's shopfronts,
  the eight near towers and the spire) are modelled in Blender
  with the pipeline Ashfront uses (`tools/blender/README.md`, "Buildings"),
  from the Concourse's own kit (`tools/blender/buildings/concourse.py`:
  glass curtain walls behind steel fins, alloy panels, floor plates, lit
  seams, loggias, canopies; never worn or broken), archetypes `civic.py`
  `residence.py`, `shopfront.py`, `spire.py` and `tower.py`. Each building looks like what it is (Caleb's
  call), not only a different pattern of windows: its `style` picks its
  design and names its file. The clan hall (`hall`) is a citadel: two
  corner towers with pyramid caps, the clans' banners on them, and a
  keep rising from the back of a stepped crown. The flight club
  (`club`, `_build_flight_club`, in the old quarters: Caleb's pick, the
  home of the hub's ring races and time trials) has a hangar front of
  tall finned glass over a plain wall carrying four leaderboards (wings,
  jetpack, boots, bike; DESIGN.md section 2), lit speed lines raking up
  its sides, Wren its steward at the desk by the door, and on its roof a
  launch deck of runway lines and chevrons running to the start gate,
  whose pylons and lintel are solid (`_style_features` "gate") and whose
  ring is light (`_club_ring`). The races, and what the boards say, are
  `docs/systems/ring-races.md`. The spire (`spire`, `_build_spire`,
  Caleb's pick of a taller ringed landmark) is a faceted glass-and-alloy
  needle, an octagon all the way up (`SPIRE_SHAFT`): slim at the foot
  where people arrive round it, swelling to 13 m across over their heads
  and tapering to its lit cap at `SPIRE_TOP` (285 m) and a mast to
  `SPIRE_MAST`, with eight raking fins round its foot and the SAFE ZONE
  signs on its octagonal base. Every piece is a convex hull from the same
  numbers (`_octagon`), so a flier meets its faces. Three halo rings of
  light float round it (`SPIRE_HALOS`, each on a lit collar of emitters)
  and a crest of three rings wheels over its cap (`SPIRE_CREST`):
  `PlazaDress.spire_halos`, one draw a ring, pulses running round them
  and the crest turned in its shader (`halo_ring.gdshader`'s `tumble`),
  never by a script, and marked walk-through, since they are light. The arena gatehouse
  (`arena`) fronts a stadium seen over it: a drum of stepped tiers, a
  ribbed dome, floodlight masts and a big screen. The transit hall
  (`station`) is a maglev terminal: an elevated guideway on pylons runs
  along it with a train standing at the platform under a canopy. The
  apartment blocks (`loggia`, `braced`, `ribbon`, `spine`) wear roof
  gardens (planters, paths, benches), and the ribbon block has planters
  on its balconies; their greenery is `PlazaDress`'s. Each shop on
  Market Row is a walk-in room under a block of studios (`shopfront`,
  `_build_shop`, its look and floors from `SHOP_LOOKS`: a glass
  `gallery`, deep `bands` or a big lit `screen` in the shop's colour):
  the block stands on the shop's roof (`SHOP_ROOF`, the entry's "from",
  where its solid box starts) set back `SHOP_SETBACK` so the street's
  canopy ribs clear it, a planted terrace in front of it; the shop's side
  and back walls, roof and fascia are the style's solids, so the room
  stays open at the front, and the game still builds its windows, door,
  counter and pale lining. The fascia keeps to its 0.25 m face, where the
  game hangs the shop's name. A shop can have a fit-out of its own instead
  (`worlds/plaza/shop_kit.gd`, `SHOP_KIT.has`): the Armory's is in the
  kit, the others a file each in `worlds/plaza/shops/`, every one fitted to
  its trade and unlike its neighbours: the Outfitter (a white and birch
  expedition store behind full-height glass, gear worn on dummies), the
  Garage (an open bay under a rolled shutter, a bike on the turntable and
  one on the lift, its counter to one side), the Furnisher (rooms set out on
  parquet, small panes and striped awnings) and the Tailor (plum and brass
  behind arched windows, cloth by the bolt). The Exchange has none yet: it
  is shuttered at launch. A fit-out is its room, furniture, front and name board drawn up in the shop's own space
  through `Fit.block`, which draws a piece and makes it solid from the same
  numbers (`trim` only draws, `bulk` is only solid). All of it is one mesh
  in one material (`shop_room.gdshader`: each vertex says what its face is
  made of), its glass a second, and its strip lights (`Fit.strip`, at most
  `MAX_STRIPS`) are worked out in that shader, so only the two `Fit.lamps`
  are real lights. Its goods (`Fit.show`) are dressed once a kind and every
  copy drawn with the first (`_display_all`, `Look._copy_still`, the display
  meta "copies"). Besides goods it can show dressed dummies (`Fit.form`,
  `core/visual/show_form.gd`: a body posed once and turned into plain
  meshes, wearing any outfit, frame, helmet, storage or flight rig), the
  base kit's models (`Fit.piece`) and parked vehicles (`Fit.rides`).
  Anything over 2,000 triangles is drawn in full only within `STILL_NEAR`
  (13 m), with the usual level-of-detail steps, and past it as one light
  copy in one draw (`Look._far_still`): never add goods without
  `still_near`. Under the lane they are dressed side by side, the heavy half
  off the frame (`Look._dress_display`), and the lane waits for them; what
  they are simplified to is kept, so only a first visit pays for it. Keep
  the way from the door to the counter, round the cases
  and behind the counter clear (`tests/shop_kit_tests.gd`). Check by eye with
  `visual_check.tscn -- <dir> --market-only [--shop <id>] [--people]`. The near towers (`tower`, `_build_towers`,
  `TOWER_LOOKS`: steel `fins`, lit `bands` or a `diagrid`) keep their three
  tiers, clad foot under the landing deck and a lantern or spire crown
  with a mast, all solid; their glass is the believable towers' shader
  (`_tower_glass`, the kit's `glass`, `SKYSCRAPER.model_glass`), so they have rooms like
  the city, and the deck, its struts and the skybridges stay the map's.
  A map makes each
  through `_building` (`w` across its front, `d` deep, `h` tall, its foot,
  the way its front faces, its accent colour, its style): its solid box is
  the collision whatever is drawn, and it is listed in `building_models`
  with the storey both the model's floors and the rooms drawn behind its
  glass follow. A style's extra sizes (the stadium's bowl, masts and
  screen, the guideway, pylons, train and canopy, the towers and keep,
  the roof planters) come from `_style_features`, which the map passes to
  Blender with the entry, so both build to the same numbers. What stands
  on a roof or beside the walls that you could bump into is solid to the
  same sizes, from `_style_solids` (boxes, drums as cylinders, caps and
  the dome as convex hulls), which mirrors the Blender
  modules' numbers: change one and change the other. Anything else on a
  roof stays knee-high or stands outside the walls, and anything proud of
  a wall below head height stays within a hand of it (0.35 m), so
  `tests/collision_tests.gd` finds nothing to walk through. Where `Look` draws and the
  model is there, the box is drawn only into the sun's shadow (all of
  them one shadow-only mesh, `BuildingShadows`) and the model carries the
  lit seams (`_dress_buildings`, the kit's names dressed by
  `_building_looks`: pale alloy, the building's colour lit, rooms lit a
  soft cream like the megacity's); otherwise the box is drawn plain with
  its seams, as before. The front's middle (`bay`) is plain alloy, because
  the map hangs the building's sign, its lit door or its lift there: a new
  building keeps whatever the map puts on its front inside that bay. After
  changing one's size, run `game_buildings.gd -- plaza
  tools/blender/buildings/plaza.json` and `build_buildings.py --world
  plaza --export assets/buildings/plaza`; `tests/building_model_tests.gd`
  says when a model is missing or no longer fits its box. Check by eye
  with `visual_check.tscn -- <dir> --hub-only` (its `clan_hall`,
  `quarters`, `flight_club`, `club_roof`, `spire`, `spire_foot`,
  `spire_crown`, `apartments`, `arena_gate`, `stadium`, `transit`,
  `terminal`, `home_lift`, `shopfronts`, `shop_alley`, `towers` and
  `tower_foot` views).
- The gate terrace (`worlds/plaza/map.gd` `_build_gates`, Caleb's yes to
  "make the gates show their worlds"): an open arch carries only what reads
  from across the plaza: its world's name, its risk (`gate_stakes`, read
  from the world's rules alone: `weapons_free`, `players_allied`,
  `keep_gear_on_death`, `gear_at_risk`, `death_drops_scrip`, so a new
  world's gate needs no line) and the server's live line
  (`PlazaView.heat_signs`, flat across the top of the doorway). The full
  write-up is on a console beside each open gate (group "gate_console"),
  drawn only up close. Each arch has a stepped frame (`_build_gate_frame`: flanges, a crown,
  a lit threshold) lit in its world's colour (`Look.gate_color`, from the
  planet's storm, so it is right headless too), with the world's crest on
  both pillars (`GateLook.crest`, an emblem picked from the planet's
  weather). Where `Look` draws, the frame is ChatGPT's model
  (`assets/buildings/plaza/gate.glb`, three levels at 40 and 110 m); its
  glow strips take the world's colour, and the world's name stands on a dark
  plate over the lintel's bar of trim (`_gate_name`). Collision never comes from the
  model: `GATE_SOLIDS` (copied from its guide boxes, checked by
  `tests/astra_models_tests.gd`, opening kept clear) are built everywhere,
  and without `Look` the old box frame is drawn over them. A sealed arch is barred with clamped beams over blast doors
  (`_build_sealed_doors`). Where `Look` draws, the doorway shows a glimpse of
  the world (`GateLook.window`, `gate_window.gdshader`): one unshaded sheet
  that traces the eye's ray into a made-up scene from the world's
  `PlanetType` (sky, ridges, ground, its air and storm drifting), so it
  shifts like a window and never renders the world itself. A sealed arch
  shows a hologram of an unknown planet (`GateLook.teaser`) and never
  names a world held back (`LaunchScope`). The wall either side of every
  arch carries a slatted panel (`GateLook.meter`) that `PlazaView` fills
  from `world_status` (`gate_fill`) and pulses, with the fins' trims, when
  someone steps into the gate (`_tick_gates`, a few looks a second over
  the players, view only). Everything moving is in shaders and instance
  uniforms, so the terrace costs a few dozen draws and no per-frame
  script work beyond a running pulse. Check by eye with
  `visual_check.tscn -- <dir> --gates-only [--playtest] [--low]`.
  Whoever signs in to the Concourse arrives at its heart (Caleb: "come
  through the middle of the world"): the spawn points ring the spire's
  foot on a lit well (the map's `_build_arrival`, its "arrival" meta of
  centre and reach), taken in turn so people land beside each other
  (`Raid._free_spawn`). The view drops each newcomer in the well in down a
  beam of light (`PlazaView._tick_arrivals`, a few looks a second over the
  players; `Look.arrival_beam`, which frees itself): you as you arrive, and
  anyone after; those already about when the view starts are not. Coming
  back from anywhere (your base, the arena, a world) lands you on the
  same ring (Caleb's call: one arrival spot), and the lift home stands
  beside it (`_build_home_lift`, between two podiums, its lit door facing
  the spire), so the way back to your base is where you arrive. The
  old quarters building is now the flight club. Check by eye with
  `visual_check.tscn -- <dir> --arrival-well-only`.
  You walk into a portal that travels to go (`PlazaView.walks_in`: an open
  world gate and the lift home), and it takes you at once, straight into
  the lane between worlds (Caleb: "instant like you walk into them and get
  transported into the portal effect in real time";
  `gate_walk_in_time` is 0, and above 0 it counts down on the gate's face
  and stepping out cancels). Only stepping through the face counts: such a
  portal carries a `walk_box` (a thin slab at the arch or lift door,
  `PlazaView.portal_at`), never a circle round it, and [F] does nothing
  there (Caleb: you have to walk through it). A gate that took you
  waits for you to step out, and none takes you before you have stood
  outside every portal once, so arriving in one's reach never sends you
  back out (`step_walk_in`). A gate to a world the server lacks, or one
  the tour keeps closed (`tour_closed`), never takes you; every other door
  (shops, terminals, talkers) still waits for [F]. The greybox's lit sheet is freed
  where a glimpse is drawn, so the world shows while you stand in it.
- The War Room (DESIGN.md section 2, "Spectating screens"): the plaza's
  big screen is `WarRoom` (`core/social/war_room.gd`, view only, made by
  `PlazaView` only where `Look` is on, drawn into a `SubViewport` on the
  map's "screen_wall"). It reads only `world_status`: each world's
  landmarks and who holds them (`Raid.front`: an army's faction,
  "players" or "", never a side key), its big moments (`Raid.note_moment`,
  authority only, a warlord or boss brought down and a landmark changing
  hands; `live_moments`; a world's wall-clock set pieces are
  `WorldDef.clock_moments`, Ashfront's Colossus), who its armies hunt
  (`Raid.hunted`, from the grudges where a world keeps them: who and by
  which army, never where) and a race world's AI-only race (`Race.race_feed`,
  shot by the screen's `TrackCam` from `WorldDef.feed_tracks`; with no race
  on it shows exhibition laps and says so). A client checks all of it
  (`NetSession.clean_front`, `clean_moments`, `clean_hunted`,
  `clean_race`). Segments turn on the wall clock (`SEGMENT_TIME`) so every
  watcher sees the same one; a side's colour is `WorldDef.faction_color`.
  The console before it (the "war_room" portal, `WarRoomPanel`,
  `main.gd open_war_room`) puts a picked world on the screen for that
  viewer only (`WarRoom.focus`) and deploys through `use_portal`, the way
  its gate does. The front map is drawn in two layers (`Feed.refresh`): what
  stands still, again only when the front changes, and what moves (2.6 ms a
  redraw before, 0.5 to 0.8 after). The army that won last week's war has its banners either
  side of the screen (`WarRoom._hang_banners`, `war_banner.gdshader`), in
  `WorldDef.faction_color` with `WorldDef.faction_emblem`'s device.
  Check by eye with `visual_check.tscn -- <dir> --war-room-only`.
- The Concourse's finish (`worlds/plaza/plaza_dress.gd`, view only, from
  `map.gd _dress`): each planter grows a clump of arching leaves whose tips
  glow faintly in its colour (one MultiMesh for every planter,
  `foliage.gdshader`), never glowing sticks; the two stages carry a lit
  lip, a lighting rig on two posts (solid, built in the map's gameplay pass
  in `_build_spire` at `STAGE_RIG`) and hologram banners over it; strings
  of bulbs hang across Market Row under its canopy; a floating sign rises
  from a disc in the floor at each way out of the plaza. Everything over
  head height or flush with the floor, so it blocks nobody and keeps clear
  of the locals' routes. The map's dark trim (`DARK`: stage
  floors, the towers' landing decks) is matte blue-grey panelling, never black polished
  metal. The goods on show in the shops and the machines in the bike bay
  are baked once dressed (`map.gd` `_display`, `_show_vehicle`, the
  display meta "still", `Look.bake_still`): one mesh per material, no
  shadow on goods (a machine keeps one), goods drawn out to `STILL_REACH`.
  Nothing on show may be picked up, moved or animated; a display that
  must move needs its own look. Check with `--hub-only` (it prints draw calls).
- The Concourse's people (DESIGN.md section 2, "Locals"):
  `core/social/plaza_locals.gd`, made by `PlazaView` only where `Look` is
  on, so a server runs none and sends nothing for them. Every client makes
  the same crowd from the map's `locals_layout()` and `CROWD_SEED`, scattered
  in uneven groups (Caleb's call: never spaced evenly), and walks each local
  along a `Routine` timed by the wall clock. A local is an ordinary `Actor`
  driven only through its command, but out of the world: taken out of the
  "actors" group, no collision with people, under the client plaza view
  (so `RaidRoster` never lists one), thinned when far. The crowd is most
  of a client's bodies there, so it is cheaper than a world's: a local
  steps every tick only within `FULL_RANGE` of the camera, then every 2nd,
  4th and `FAR_STEP`th tick, twice as long out of frame
  (`PlazaLocals.thin_step`), and its skin is posed by half a body's
  distances (`DETAIL_RANGES`, `ActorSkin.detail_ranges`). Other players in
  the Concourse now use the same visual ranges (15/30/60/100 m, adjusted
  for zoom). The camera owner retains the original ranges. Beyond 90 seen
  metres an offscreen bystander waits twice the usual pose interval, but
  turning the camera onto them still forces an immediate pose. Skipped
  poses leave a locked, empty weapon holder alone. A visitor holding a
  toy keeps the last shown hand transform between poses, checked in
  `plaza_life` alongside the turn back into view. A client steps other
  players by the locals' distances too (`WorldDef.thin_ranges` and
  `thin_steps`, set by the Concourse from `PlazaLocals`), and one standing
  still (`Actor.at_rest`: on a plain floor, not told to move, turn, jump,
  crouch or fire) every fourth tick however near (`WorldDef.rest_thin`),
  back to its distance's step the tick that ends (`NetSession._thin`).
  Such a bystander is posed by its own distances however near
  (`ActorSkin.rest_pose_ranges` and `rest_pose_steps`: every second frame
  within 6 m, every sixth to 15 m, every 24th past), outside the far
  poses' share (`far_poses_per_frame`), and posed at once the moment it
  stops resting (an emote, the phone, the watch, a toy or a step all end
  it, `tests/crowd_rest_tests.gd`). The server still steps every player
  every tick. The skin's safe-zone checks ask `WorldDef.safe_zone`, never
  the plaza's id. Locals look at people
  near them and step out of their way. The people you talk to stand at the
  map's "talker" markers; "talk:<id>" portals make them answer in a speech
  card over their head (`SpeechPanel`, `core/social/speech_panel.gd`, in the
  world, never on the screen; the players' quick-chat lines use the same card).
  Every counter (a shop, the clan hall) has a keeper, a talker the
  counter's portal names in its "keeper" meta, who greets whoever uses it
  (`PlazaLocals.greet`); a talker's own lines are the marker's "lines" meta
  (or "reads" "worlds", the dispatcher reading `world_status`); a keeper's
  marker names its shop ("shop" meta), and the keeper talks about its real
  stock and the player's own snapshot (`PlazaLocals.stock_lines`: today's
  piece by the date, an upgrade they can pay for, their salvage), never a
  price the shop does not charge. The boulevards between the plaza and
  the districts are places to stop, off the lane (`_build_boulevards`, no
  signs): their carts are the layout's "stops", each with a cook and
  customers who keep to one beat (`PlazaLocals.snack`, `SNACK_BEAT`), so
  no two stand in the same place in the queue or at a table. Nothing
  marks a portal on the floor (Caleb's call: no glowing pads, no floating
  ads or signs that do not match where they stand): an arch lights its
  "Lit" child while you stand in it (`PlazaView._light_arch`), and each
  district names itself on the building that holds it.
  Marlo also names the next scheduled war event (`schedule_line`, from
  `WarSchedule`'s wall clock) and tells a player going alone where to start
  (the world that keeps your gear first, then the full-loot one); Dusk has
  a word for the lone ones too (docs/solo-and-community.md 1.2).
  What they say comes only from what the client already knows:
  `world_status` (Dusk's rumours, Kade on the board) and the account's
  contracts (Rook). Rook's favours are contract jobs of kind "favor"
  (`Contracts.favor_for`, one a day, never rerolled, left off the board's
  own lists), taken through the same `NetSession.contract_ask`.
- Squads and friends (DESIGN.md "Squads and friends"): a squad is the
  server's `SocialService` (made by a "squad" invite, kept in memory, left
  with "squad" ["leave"] or by staying offline for `squad_grace`,
  `SocialService.settle_offline`, `MAX_SQUAD`; a trip between worlds or a
  sign-out back to the plaza closes one connection before the next opens,
  and must not break the squad up, or it lands apart), and it is the
  key `Raid.set_squad` keeps for portals in place of the clan
  (`NetSession._set_squad_key`, refreshed with every phone snapshot), never
  a side. Squad chat is a message "to" `SocialService.SQUAD_CHAT`. Which
  world someone is in (`world_of`) is shown only to friends (contacts who
  saved each other) and squadmates, and the phone's Join goes there through
  `Main.join_world` (the squad portal's way), never from a world where gear
  is at stake. A squadmate's contact card has Visit base: you drop in on
  their base without an invite (`NetSession.visit_base`, checked by
  `SocialService.visit`, the "visit" action: squadmates only, never one who
  blocked you), and only while they are in it on this server; it then goes
  like an accepted base invite (`_send_base_visit`, see
  docs/systems/home-base.md "Shared visits").
- Gate musters (docs/solo-and-community.md 2.3, Caleb's call: no floor
  marks): each open gate's console (`_build_gate_console`) is a desk with
  two screens, the write-up and the muster (group "gate_muster", its
  "Muster" label), and a "muster:<world id>" portal in front. [F] there
  (`PlazaView.muster_action`) asks `NetSession.muster`: "join" (only from
  a body standing at that console in a safe zone, `muster_console_near`),
  "take" (the squad on offer) or "leave". The server's `SocialService`
  keeps the lists in memory (`_musters`, the "muster" action, so the
  account service runs the same): a listing holds while its player is
  online in the Concourse ("hub") and for `MUSTER_SECONDS`, pruned on
  every read. `muster_rings` splits a gate's list in listing order into
  rings of at most `MAX_SQUAD` people (a squad already made counts all its
  members, at most one such squad a ring) and never puts two players in
  one ring where either blocked the other (2.8); a ring of two parties or
  more is a squad on offer (`muster_offer`). It forms once two parties
  have taken it, joining the squad already there or led by the first who
  took it, and later presses join it (`muster_take`). The snapshot carries
  "muster" ({world, offer}) and "heading_out" (who is listed where, without
  anyone blocked either way); `PlazaView.set_social` writes it on the
  screens (`muster_text`) and the phone's Contacts shows "Heading out now"
  with a Join (`Main.walk_to_muster`: to the Concourse if need be, then a
  `TourGuide` light on the console until you use it). A squad that walks
  through a gate deploys with `Raid.PORTAL_DROP`, so it lands together.
- Mute and report (docs/solo-and-community.md 2.8): a contact's card on
  the phone has Mute (Unmute) and Report beside Block. A mute is
  `SocialService.mute` (the "contact" ["mute" / "unmute", other] action),
  kept in the account's social record (`Record.muted`): the muted player's
  direct and squad messages raise no notice and never reach the phone's
  snapshot (the ones already there are hidden too, and lines sent while
  muted are kept flagged "hidden" so an unmute does not bring them back).
  They are not told and can still invite you; that is what Block is for.
  The snapshot carries `muted` (account ids), and a client asks
  `NetSession.has_muted(account_id)` before it shows another player's words
  anywhere else (quick-chat, say nearby); anything new that shows a
  player's words must ask it. Report opens the reasons on the card
  (`SocialService.REPORT_REASONS`); one sends `NetSession.report_player`,
  the "report" [other, reason] action, and the server that keeps the
  accounts (the account service, or a server with its own records) writes
  it to `reports/` beside the social folder, one JSON file each, with the
  reported player's last `REPORT_LINES` lines to the reporter taken from
  the reporter's own log. The same player once per `REPORT_AGAIN`, at most
  `REPORT_LIMIT` an hour. Reports are only stored for now: nobody is
  alerted and nothing is done automatically.
- People you met (docs/solo-and-community.md 2.4): Contacts has two tabs
  (`Phone.CONTACTS_TABS`), People and Recent. Recent lists everyone you
  fought beside, were helped by, squadded with or were killed by in your
  last `SocialService.RECENT_LIVES` lives (at most `RECENT_KEPT`, newest
  first, never anyone you blocked), each with Add friend (save contact),
  Invite to squad, Block and Report. The authority's `Raid` sees the
  meetings and emits `players_met(owner, other, how)`, once a life for
  each pair and way (`Raid._meet`, `PlayerState.met`): "fought" from
  `_tick_met` (every `MET_EVERY`, over the players only: two in combat
  within `MET_RANGE` who have not hurt each other this life,
  `PlayerState.hurt_by`), "helped" and "killed_by" from a player's kill
  (`_note_met_kill`: whoever the dead one hurt in the last `HELP_WINDOW`
  was helped). `NetSession` passes each on as the "met" action and starts
  a life with "life" when a player deploys into a world where gear is
  at stake (not the plaza); "squad" is noted by the service itself when a
  squad is joined. The list is kept in the account's social record
  (`Record.recent`, `Record.lives`) and reaches the phone as the
  snapshot's `recent`. A new way of meeting is a key in
  `SocialService.MET_HOWS` and an emit from the authority.
- Safe zones: a world with `WorldDef.safe_zone` (the plaza, `worlds/plaza`)
  is a social space run by the same `Raid` and `NetSession`. `Combat.deal`
  refuses every hit there, `Actor.weapons_locked` stops attacks, abilities
  and healing (not helmets: a visor works everywhere, Caleb's call), and `NetSession` shows the loadout with `StashService.showcase`
  instead of `deploy`, so nothing leaves the stash and nothing is settled.
  Doorways are "portal" markers (see `WorldDef`); `core/social/plaza_view.gd`
  offers them and `main.gd use_portal` decides where each destination leads.
  Use `Worlds.raid_worlds()` for anything you deploy into.
- Squad portals (Caleb's call) replace the base's launch pad, arena gate and
  teleporter pad: no station deploys you. The watch's portal icon (first on
  the Mission tab, `Hud.portal_slot`, a carousel of `Portal.choices_for`)
  opens a `Portal` (`core/world/portal.gd`) in front of you, open
  `Portal.open_time` (about 15 s) for your squad to walk through. Where it
  can lead depends on where you are (Caleb's call: anywhere from
  anywhere): from your base every world, the arena and the plaza
  (`Portal.from_base`, `Portal.PLAZA` goes the way the base's door does);
  from a safe-zone world every world, the arena and `Portal.HOME` (the way
  the lift home goes); out in a world where gear is at stake
  `Portal.HOME` first, then every other world, the arena and the plaza
  (`Portal.from_world`), each a sign-out; none in the arena. A squad is `Raid.squad_of`: the key
  `Raid.set_squad` gave the owner (`NetSession` sets the clan, in every
  world), else their side. Only the authority opens one in a world
  (`Raid.open_portal`, `may_open_portal`) and decides who walks through
  (`portal_entered`); online `NetSession` shows each portal to everyone
  (`_portal`, with whether the viewer's squad may use it and how long it
  unfolds; the squad key never leaves the server) and tells the walker
  (`portal_travel`). `main.gd go_through_portal` takes the trip, and arrival
  in a world is `add_player`'s drop `Raid.PORTAL_DROP`: the same "outpost"
  marker for a whole squad, else a quiet drop. Out in a world every portal
  is a sign-out with a door, never a way round one (`Portal.signs_out`):
  opening it is `begin_sign_out` (so a fight or a bounty refuses it, and it
  takes the sign-out's own time: the gate's in an outpost, 15 s on the
  ground, 25 s and a beacon in the air), the ring unfolds over that
  countdown where everyone can see it and folds away if it is cancelled
  (`Raid._keep_sign_out_portal`), a squadmate stepping in starts their own
  sign-out through the same door (`_tick_portals`, `PlayerState.sign_out_door`).
  A sign-out through a portal on to another place (`Portal.goes_on`) that
  has counted down waits for its player to walk into the ring
  (`Raid._waits_at_door`, `PlayerState.at_door`, Caleb: "keep the portal
  open until i walk through it"): the ring is held open while anyone
  waits at it (on a client too, until the server's `_portal_closed`), its
  label drops its countdown, the prompt says to walk through
  (`Hud.waiting_door`), and a fight or the sign-out key still cancels it;
  a body left behind by a disconnect goes when its count ends, and a ring
  that is gone sends a waiting player on as before. A portal home ends
  with its countdown. Everyone leaves through `_leave` as "left" with the result's "door"
  set to where the ring led. Everything carried goes home with that, as
  with any sign-out. "home" then lands you in your base rather than the
  plaza online (`main.gd _return_to_lobby`); anything else
  (`Portal.goes_on`) carries on from home: solo `_on_solo_finished` goes
  home and then `go_through_portal`, online `_return_to_lobby` joins the
  other world's session with a portal drop (`_onward_route`), the arena's,
  or the plaza's. It never emits `portal_entered`, and no gear goes from
  one world straight into another (Caleb's call: it banks home first).
- The launch scope (`docs/systems/launch-scope.md`) shutters the arena gate
  and the Exchange (`_shutter`, a solid front with "OPENING SOON"), leaves
  the held worlds off the gate terrace and the War Room (base visits ship
  at launch); a talker whose lines are about something held says
  `HELD_LINES` instead.
