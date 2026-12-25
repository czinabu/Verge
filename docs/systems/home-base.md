# The home base

Rules for the modular base, its rooms, the plan table, the bench, the range and course, and upgrades. These are part of the rules in `CLAUDE.md` that must not be
broken: read this file before changing anything it covers, and keep it up to
date in the same PR.

- The home base (`core/base/`) is a view of a stash, never a second store.
  `HomeBase.show_gear(stash, loadout)` rebuilds the room from plain data, so
  it shows the local `Profile` solo and the server's account snapshot in a
  lobby. `core/base/base_layout.gd` decides what goes where from item tags.
  Whatever is worn is always on show (`BaseLayout.plan` gives it a spot
  even when better gear fills its section), so anything can be taken off
  in the room.
  While the launch scope holds them back (`docs/systems/launch-scope.md`),
  the lounge's doorway is sealed (`BasePlan.held`) and the trophy shelf and
  artifact case have no spots.
  The base is modular (Caleb's call, DESIGN.md "Home base"): a hub with seven
  doorways of one size (`BasePlan.SOCKETS`, `HomeBase.socket_transform`)
  and seven rooms standing in them, one each (`BasePlan.ROOMS`: armory,
  briefing, garage, ops, gear hall, stores, lounge). The seventh socket,
  "F1", is in the hub's front wall left of the door in the hall and the
  courtyard, and off the corridor's left wall in the spine and the ring,
  whose hub walls are full (`HomeBase.corridor_socket`,
  `CORRIDOR_SOCKET_FROM`); there the corridor runs longer to clear it, so
  ask `range_from`/`shape_range_from`, never a fixed length. The lounge's
  pieces are built by `_furnish_lounge` under a "LoungePieces" node and
  merged (`Look.merge_pieces`), with collision as separate boxes
  (`_lounge_solid`); its window view is one shader
  (`assets/shaders/lounge_view.gdshader`) only when `Look` is on, never a
  second world or camera. The whole den (the free style) is Caleb's draft
  (`_den_whole`, the `DEN_*` measures, which follow the Blender kit): a
  slatted ceiling higher than the other styles' (`DEN_CEILING`) over a
  window 8.4 wide (`DEN_WINDOW`), an L sofa facing it (`DEN_SOFA`, its run
  with its back to the way in and its leg along the right), a low table on
  a rug before it, the bar down the left-hand wall (its counter, three
  stools, two lit shelves of bottles and three pendant lamps), the screen
  (standing `SCREEN_OFF_WALL` off its wall) and three trophy shelves on the
  right-hand wall, and a plant either side of the window. Each is a kit
  piece (`lounge_den_*`) where `Look` is on, plain boxes otherwise, and
  solid either way; the sofa is solid only to its seat's top and its
  backs, so its seats are clear. Every seat is marked (`DEN_SEATS`: the
  seat's top and the way a sitter faces) and carries a `HomeBase.Seat`, an
  `Interactable` whose prompt reads "[F] Sit down", "Taken" (a guest sits
  there) or "[F] Stand up"; using it emits `seat_requested`, and `Main`
  calls `PlayerController.sit_down`: the actor is held at the seat
  (`Actor.seated`, `seat_point`, no move of its own) playing the `sit` emote,
  so first and third person show one pose, and F, moving, jumping or any
  fight stands you back where you stood (the phone and watch keep you
  seated). A visitor's sit rides the command's emote and position
  (`guest_moved` holds a guest that is in the sit pose on a seat's point). The trophy shelves' ornaments are a fixed look and track
  nothing. The lounge's wood and leather are Material Maker surfaces
  (`Look` "wood" and "leather", `WoodPlanks` and `Leather`), untinted and
  without wall grime (`_lounge_surface`); where a set is missing
  (`Look.has_surface`) the kit's plain colours stand in, and the floor is
  coloured planks instead of one slab of the set. Which room stands where is the
  account's plan (`core/base/base_plan.gd`, static rules like
  `BaseUpgrades`; `Profile.base_plan` solo, the account's online, in the
  snapshot and in `StashRules.CARRIED`), always passed through
  `BasePlan.clean`. `HomeBase.show_gear` takes it as its fourth argument.
  Everything in a room is laid out in the room's own space
  (`HomeBase.room_spot`, `STATIONS`' "room", `BENCH_AT`) and placed through
  `room_transform`, so it moves with its room; a display kind's room is
  `HomeBase.KIND_ROOMS`. Ask where something is with `room_at` (and
  `in_armory`, `in_briefing`, `in_garage`), never with coordinates. The
  plan also picks the hub's shape (`BasePlan.SHAPES`: hall, ring, spine,
  courtyard; `HomeBase.HUB_SIZES`, `shape_socket`, `in_hub`, `range_from`,
  `front_half`, `mirror_at`, `deploy_span`, so ask those, never the hall's
  numbers; a socket can stand above the floor, so `room_at` and
  `in_corridor` look at height too) and each room's style (`BasePlan.STYLES`, three a room: where
  its displays, stations and bench stand, `_style_spot`,
  `style_station_spot`, and what furnishes it, `_furnish_style`; every
  style lays out every spot its room has, whole and small) and the finish
  the hub and each room wear (`BasePlan.FINISHES`, the plan's "finishes":
  steel free, then gunmetal, ceramic, brass, blackout), built through the
  shell's builders (`HomeBase.FINISH_LOOKS`: `_shell`'s surfaces, the
  seams, ribs, kick plates, ceiling light and lamps, `_lit`, set per area
  by `_finish`), never by a second set of builders. A shape or hub finish
  change rebuilds the shell (`_build_static`; the wall mirror only moves).
  The two-floor hubs, the atrium and the hangar (`LOFTS`, built by
  `_build_loft`; Caleb's call: grand layouts for a lot of scrip), stand
  W1, E1, N1 and N2 on their floor and `LOFT_UPPER` (W2, E2, F1) off a
  U-shaped deck `LOFTS[shape]["up"]` high along their side and back walls,
  which are built in two bands (`_wall_run`'s `top`); a stair (`_ramp`,
  solid, with glass rails, `_rail`) climbs each side just inside the deck
  to its back run. Their stairs, piers and the shape's own big pieces (the
  atrium's skylight truss, `_atrium_middle`; the hangar's arched roof,
  front shutter and parked gunship, `_hangar_middle`, the gunship solid as
  `HANGAR_SHIP_SOLIDS`) are the base's Blender kit (`tools/blender/base/`,
  `assets/base/`), hung by `_kit_piece` through `Look.base_kit` with their
  faces in the finish being built in (`_kit_surfaces`) and any greybox
  hidden; their small pieces are merged under "LoftPieces". The kit's
  measures follow `LOFTS` and `HUB_SIZES`: change them together.
  The cliffside (`"cliff"`, the third grand layout) is one floor: a long
  gallery with W2, N1, N2 and E2 off its back wall, W1 and E1 off its ends
  and the lounge's F1 down the corridor (`CORRIDOR_SOCKET_FROM`, walled by
  `_cliff_corridor_walls`, sealed by `_seal_corridor`'s cliff branch). Its
  front is glass between a sill and a header (`_build_cliff_front`, solid
  panes, `CLIFF_SOLID` the solid wall behind the plan table), and what is
  seen through it is view only (`_build_cliff_view`: the kit's
  `cliff_rock` and `cliff_deck` at `CLIFF_DECK_AT` with the gunship on it,
  and the valley drawn on one far quad, `assets/shaders/cliff_view.gdshader`),
  none of it solid or reachable.
  The first shape, each room's first style and steel are free; any other
  (a finish bought once goes on any room) is a design
  unlock (`BaseUpgrades` track "Designs", `is_design`, never counted by
  `needs_count`), bought once with scrip and free to switch after (Caleb's
  call). The plan table in the middle of the hub (`HomeBase.PlanTable`) is
  the one place to change the plan: using it emits `plan_used` and
  `main.gd` brings the view in with the bench's view (`BenchView.target`
  "plan"), which mounts the customizer (`core/ui/plan_panel.gd`, a view)
  on the lectern's screen as a `WorldScreen` (`HomeBase.plan_screen`,
  forwarded with `WorldScreen.forward_mouse`; a change rebuilds the table,
  so the view puts the screen back each frame, but never once it has left:
  a screen left on the lectern shows the freed viewport, solid white,
  checked in `tests/plan_screen_tests.gd`): tabs for the layout, the
  rooms, the styles and the finishes, with whatever it points at shown on the hologram
  over the table (`plan_preview`, `plan_mark`). Only a pick asks for a
  change (`plan_change`, `room_placed`; `BasePlan.change` with a socket,
  "shape", "style:<room>" or "finish:<hub or room>"): `Profile.place_room` solo,
  `NetSession.place_room` online, decided by `StashService.place_room`,
  which checks the unlock is owned. An unlock is bought from the screen
  with a confirming click (`plan_buy`, `upgrade_requested`) and put in use
  once owned. A change is free, moves nothing in or out of the stash and is
  allowed while deployed. A new room
  needs a socket for it, not a spot in the hub. Room names are a plate over
  each doorway (`_name_plate`); the base has no banner, and the only other
  signs are the lit section signs over what is on show in the armory, the
  whole gear hall and the whole stores and over the wall racks of the
  vault and the gallery (`_section_header`, each kind's title, as wide as its
  spots run; Caleb's pick of the room drafts, December 2026), and in the
  whole ops room a sign for each station (the wardrobe's on its booth,
  mastery's on its column's cap, the trader's and the records' on
  their screens; `_wall_sign`, `_dress_ops_station`).
  Picking things out: every display keeps its hit box (`hit_box`,
  `hit_at`, a cubby's width for a helmet), and the one the player aims at
  gets lit corners round that box (`HomeBase.focus`, one frame moved to
  it, asked by `BaseHud._show_tag`) and the card beside it says what it is
  (`BaseLayout.type_name`), its rarity, worth and description. The long
  guns on show hang by class, rifles, SMGs, shotguns then marksman rifles
  (`BaseLayout.gun_class`), once the dearest have won their spots.
  The armory's free style (rack) hangs each weapon on a pegboard panel
  (`_build_mount`, the kit's `armory_cradle_*`), the heavies two by two on
  the left-hand wall past the sidearms (at 4.8 m over the long guns they
  could only be aimed at from right under them, looking steeply up), a runner down the middle (`_runner`) and,
  whole, the loadout table (`LOADOUT_TABLE`, solid): what you have on in
  each weapon slot laid under its glass (`_build_loadout_guns`, view only,
  rebuilt only when `_loadout_key` changes). The gear hall's free style
  (stands), small, keeps the helmet shelf over the armor stands; whole, the
  helmets sit in lit cubbies on the left wall (`CUBBY`, three across, two
  high), the armor stands on plinths down the right wall (`PLINTH_HIGH`),
  the rigs in lit bays on the back wall and the chips and artifacts under
  glass on a counter in the middle (`CHIP_CASE`), each facing its own side
  of it, the packs left of the way in. The garage's free style
  (bays) puts a lit plate at each bay's foot naming the vehicle in it
  (`_bay_plate`, under the display, on the floor however high it parks);
  whole, the first bay parks on a lit turntable (`TURNTABLE_HIGH`) and the
  second up on a lift (`LIFT_BAY_HIGH`, its deck solid), with a roll-up
  door in a hazard frame on the back wall (a dummy, it never opens), the
  tool wall and chest on the left (`TOOL_WALL`), tire stacks in the back
  corner (`TIRES`) and a lane painted down the middle. The stores' free
  style (shelves), small, keeps the supplies' shelf on the back wall;
  whole, a pallet rack runs down each side wall (`RACK_*`, `rack_cell`,
  solid to its bottom shelf), the supplies on the left's middle shelves and
  the trophies on the right's, crates in every middle cell with nothing on
  show, and the fabricator stands in front of its glass-front booth on the
  back wall (`FAB_BOOTH`). The ops room's free style (consoles), small,
  keeps the trader's console (showing mastery and records too, `MERGED`)
  and the wardrobe's mirror at their `STATIONS` spots; whole, each station
  is built as Caleb's draft has it (`_dress_ops_station`, each solid, its
  screen at `Station.screen`): the trader behind its counter across the
  back wall (`TRADER_COUNTER`), its wide screen on the wall behind under a
  half-up shutter (`TRADER_SCREEN`), the wardrobe's standing mirror (still
  the mirror, Caleb's rule) against a solid booth on the left wall with a
  lit plinth before it (`WARDROBE_BOOTH`), the records' trophy wall further
  back on the left under its screen (`RECORDS_*`), and mastery's column of
  light on the right, a tier ring per level (`MASTERY_COLUMN`; it has no
  screen of its own, the screen comes up before it in use). The rings are
  a fixed look and track nothing yet. The screens on a wall stand
  `SCREEN_OFF_WALL` off it, clear of its ribs. The briefing room's free
  style (table): the war table is round (`war_table_round`,
  `WAR_TABLE_RADIUS`, a cylinder to bump into) with a wireframe globe over
  it under a ring of light in the ceiling (`HOLO_RING_RADIUS`), its line
  a sign on its near edge instead of a hologram over it; the world board
  is a screen for each of `board_worlds()` in a curve across the back wall
  (`board_screen_spot`, `BOARD_SCREEN`, `BOARD_CURVE`, narrowed where more
  worlds than four must fit), each with its world's name and news from
  `board_text` (never a name written in) and a status bar lit by its war's
  heat (`board_bars`, `_tint_bar`); the ready pads stand in an arc round
  the table's near side (`READY_ARC`) and tiered benches run down both side
  walls (`BRIEF_BENCH`, solid). Their furniture is the
  Blender kit's (`tools/blender/base/rooms.py`): change the measures
  together.
  Every weapon goes on the one armory rack (`BaseLayout.ARMORY`, Caleb's
  call): its sections hang on the armory's walls (`HomeBase.in_armory`).
  Each weapon hangs on a lit mount (`HomeBase._build_mount`). The gunsmith
  bench stands where its guns are fired (Caleb's pick, the Ready Room):
  in the firing range's lobby behind the firing line, left of the walk to
  the line, facing downrange (`BENCH_RANGE_AT`), and in the starter bunker
  against the test lane's left wall before its counter, facing across the
  lane (the counter stands `lane_counter` in to leave it room). Ask
  `bench_transform`, which follows the range upgrade, never a room. The
  fabricator stands in the stores (`craft_transform`, `CRAFT_AT`), on the
  spot each stores style gives it (`style_spot("stores", CRAFT_ID, ...)`).
  The briefing room was the workshop (Caleb's pick, 3 December 2026): a
  saved plan's "workshop" and its styles are read as the briefing room's
  by `BasePlan.clean` (`RENAMED`, `RENAMED_STYLES`), and its styles' unlocks
  keep the workshop's ids (`style_workshop_island` is the theatre,
  `style_workshop_pit` the sunken table), so nothing an account bought is
  lost. Each style places the war table and the world board
  (`style_station_spot(room, "table" or "board", ...)`) and
  `_furnish_briefing` builds them, and the ready pads before the table.
  The war table's hologram (`briefing_header`) says where the open portal
  leads, or how many of `pad_people()` stand on a pad (`ready_count`); the
  world board
  (`board_cells`) has a column for each of `board_worlds()`
  (`board_text`), read from `HomeBase.world_status`, which `Main._open_base`
  sets to the session's own `NetSession.world_status` so it stays current
  (empty offline: "No word offline"). The table is an Interactable
  (`HomeBase.WarTable`): using it (`use_war`) emits `war_used` and
  `main.gd` brings the view in with the bench's view (`BenchView.target`
  "war", `war_transform`); the wheel turns `war_choice` through
  `Portal.from_base()` (`war_scroll`, shown on the header), a click
  (`war_select`) emits `war_portal_requested` and `Main._on_war_portal`
  steps back and opens it through the watch's own path
  (`_on_portal_requested` with `war_portal_spot`, so `open_portal` places it
  just inside the room's way in and online it is shared the same way).
  `_tick_briefing` looks again every
  `BRIEFING_EVERY` seconds and sets a label only when its text changed. It
  is plain Label3D, and the table itself decides nothing: a portal opened
  at it is the watch's portal.
  The
  locker stands in the hub by the way out. The bench holds one gun at a
  time and nothing else is on show there (Caleb's call: no pegboard of
  attachments). At rest it is the primary (its rack pegs stand empty) with
  its attachments on; using it (`HomeBase.Bench`) emits `bench_used`, and
  `main.gd` brings the view in to it (`core/ui/bench_view.gd`, a camera and
  input like `WorldScreen`, no overlay): the wheel turns through your guns
  and then each attachment slot's choices, each shown on the gun and the
  bench card at once, a click picks, a right click steps back, Esc leaves.
  The bench state (`bench_row`, `bench_picking`, `bench_choice`) is view
  only; only a pick asks for a change, through the same `equip_requested`.
  A new kind of weapon gets a rack
  section there, not a display of its own elsewhere in the room. In your own base
  you always wear your loadout, and what you equip goes straight on (Caleb's
  call: no suit-up step): `HomeBase.suit_up`, run when the base opens and
  whenever `show_gear` brings a changed `suit_kit()`, dresses the player
  where they stand with `Loadout.refit`, weapons locked: the same actor,
  only the changed pieces swapped, so they keep moving (a new actor on every
  equip was Caleb's equip stutter). Only with no player standing does it
  make a new actor and emit `player_replaced` for `main.gd` to hand it the
  controller. Likewise `show_gear` rebuilds only the displays whose plan
  changed (`HomeBase._rebuild`'s `plan_key`), never every model in the
  room; measure with `equip_bench.tscn`. A visited base
  dresses you in your own loadout (`HomeBase.wear`, from `Main._open_base`),
  never the owner's, and nothing in it can be equipped. Every base has a mirror on its wall
  (`HomeBase.wall_mirror`, the phone's `Mirror` with `wall_mounted`, drawn
  only while its viewer is in front of it; it shows plain glass until its
  view has drawn, never the noise of an empty one). The hub keeps the deploy
  area (the wall mirror, with room in front to open a portal) along the
  front wall right of the exit (`HomeBase.deploy_span`), the plan table in
  the middle (Caleb's pick) and the rest of the floor clear. The ready pads
  (the Ready Room, Caleb's pick of the squad concepts) are one per place in
  a squad (`READY_PADS` is `SocialService.MAX_SQUAD`), flat in the floor of
  the briefing room in a row before the war table, `READY_PAD_OUT` out
  from its near edge and `READY_PAD_GAP` apart, or in an arc `READY_ARC`
  round the round table's middle in the free style (Caleb's call, 3 December
  2026: they moved there from the hub), clear of the table, the pit's rail
  and the portal's spot in every style (`ready_pad_spots`, from
  `war_transform` and `war_table_size`; built with the room by
  `_build_ready_pads` from `_furnish_briefing`, so ask those, never fixed
  numbers). A squad portal opens in the base only once everyone in it
  stands on one (`ready_check`, asked by `open_portal`, which the watch
  and the war table both go through), always at `war_portal_spot`, inside
  the briefing room's way in. A pad lights
  while someone stands on it, with a card over it naming them and saying
  what they carry (`pad_card`); `_tick_ready_pads` checks `pad_people()`
  (the player and any guests) and changes a pad
  only when who stands on it or what they carry changes. `on_pads` and
  `pad_of` say who stands where. The pads are floor only: no collision, no
  station, nothing sent anywhere; online the owner's game, which opens the
  portal, sees the guests where their games report them. The exit in the
  front wall is a portal, not a door (Caleb: "a straight portal to the
  concourse"), and only the portal, no frame round it (Caleb: "restyle
  the door so its just the portal"): an upright oval of moving light in
  the social world's colour with a lit rim (`Look.portal_surface`,
  `portal_surface.gdshader`, `HomeBase._build_door`; headless a plain
  greybox frame), the sheet the walk through it starts from
  (`HomeBase.door_surface`, see "A portal's way in" in `online.md`),
  named over it by `door_title` (set in `Main._update_door`: the social
  world's name, "YOUR BASE" from a visit, "EXIT" in a lobby). You walk into
  it as into a plaza gate (`HomeBase._tick_door`): stepping into it
  (`door_contains`) emits `leave_requested` at once, as [F] at it does,
  straight into the lane (`door_walk_in_time` is 0; above 0 it counts down
  and stepping out first cancels), and once it has taken you it waits for
  you to step out. The spawn point never stands in it. The shell is
  steel, never bare rock: plated floors, ribbed wall panels and a ceiling
  grid (`HomeBase._floor`, `_wall`, `_ceiling`; a trim stands off a wall's
  face, never on it, or the two shimmer), so a new space builds with
  those. Bikes park in the garage (`HomeBase.in_garage`). Down the corridor
  behind the hub, between the back rooms (`in_corridor`, `range_from`), is
  the firing range (`HomeBase.in_range`), which the plan never moves: the player's weapons unlock only there and
  never run dry, and `HomeBase` scores shots from each gun's `fired` signal
  against its `RangeTarget`s, which stop shots like walls; the score is
  written on a board hung over the lane, never on the screen. Nothing on the
  range goes through `Combat.deal` or pays mastery, because nothing there is
  real damage; never add an Actor target that takes some.
  The sparring room (below, "The ring") is the one place in a base where a
  hit is real. It stands off the right of the range's lobby.
  The starter bunker has no range: the same door opens on a small test
  lane (`HomeBase._build_test_lane`, `in_lane`), 3 m by 17 m, the gunsmith bench, a counter and
  three plates at 4, 8 and 12 m that drop and pop back up, a hit counter on
  its end wall, sealed at the far end by the firing range's bulkhead.
  Buying the range removes the lane. Nothing there is real damage either.
  The corridor and the range hall are closed all round in every shape and
  every form: where a back room is still small (or held back at launch) its
  walls stop short, so `HomeBase._seal_corridor` gives the rest of the
  corridor a solid wall and the range hall a near wall over that room's
  width (the spine and the ring, which have no back rooms, always get the
  near wall). Never leave trim alone where a wall should be: the void shows
  past it and you can jump out (`tests/base_seal_tests.gd` casts rays out of
  the corridor, the lane and the range hall in each shape, starter and whole).
  Past the range's far end is the flight course (`HomeBase._build_course`,
  `in_course`): a tall lit hangar, walled and roofed so nobody flies out
  (Caleb's call), its roof over every rig's ceiling and past
  `Actor.roof_reach` of it, so it never flies as indoors, with a climb tower (and a ramp for wings), a gap to a second
  tower and a sprint, timed by `_tick_course` from the player's position
  alone and written on its board, never on the screen.
  The flight drills run down its left wall (`FlightDrills`, rules in
  `gear.md`); while one is being flown the course's clock is off.
  The practice runs (`FlightRuns`, `core/flight/flight_runs.gd`, DESIGN.md
  "Flight practice runs", `tests/flight_runs_tests.gd`) use the whole hall:
  - Rings, landings and air targets, each begun at a panel inside the door
    (`RunPanel`) and timed from its first mark to its last. One runs at a
    time, and the course's clock and the drills stay out of its way.
  - Routes are data for each kind of rig (`RingCourse.kind_of`): `routes`,
    `landings`, `perches`. Wings cannot climb, so their pads only go down.
    The tests fly every ring route, and fail when a ring or a drone's perch
    cuts into something solid, so run them after moving anything in the hall.
  - Guns fire in the hall only while the drones are up (`guns_free`), a shot
    counts only from the air, and nothing there is real damage.
  - Keep it quiet: three marks lit at most, and nothing at all between runs.
    The hoops are the ring races' own (`ring_course.gdshader`).
  - Bests are the player's own, in `user://flight_runs.json`, and pay nothing.
  - The hall is 48 m by 150 m (`course_size`): the drills' lane and the wall
    chain's alley on the left, the course on the right, the landing pillars
    past the finish.
  - Look at it with `visual_check.tscn -- <dir> --flight-runs-only`.
  The base grows with the account's upgrades (`core/base/base_upgrades.gd`,
  static rules like `Economy`): a list of owned upgrade ids kept beside the
  stash and scrip (`Profile.base_upgrades` solo, the account's online, sent
  in the snapshot), never in the stash. `HomeBase.show_gear` takes it as its
  third argument; none is the starter bunker. `BaseLayout.spots(kind,
  upgrades)` is how many spots a display kind has. Every room stands from
  the start in its small form (`small_depth`, behind a sealed wall) and
  its upgrade (`BasePlan.ROOMS[room]["opens"]`, `room_open`, `room_depth`)
  opens the rest of it wherever it stands; `HomeBase` offers what is not
  owned (`_build_gates`: a post in each small room, the range's slab at the
  test lane's end, tags on the bench) as a `Bulkhead` with its price on it
  in the room.
  Using one twice emits `upgrade_requested`; `main.gd` buys through
  `Profile.buy_upgrade` or `NetSession.buy_upgrade`, and only the server
  decides online (`StashService.buy_upgrade`). An upgrade never adds combat
  power or storage. A new room or feature for the base goes behind an entry
  in `BaseUpgrades.UPGRADES` ("ready": false until it is built) and is gated
  in `_build_gates`, not built for everyone. Dev mode keeps the base full.
  Using a display only emits `equip_requested`; `main.gd` applies it through
  `Profile` or `NetSession.equip`. Like `Raid`, `HomeBase` has no camera, HUD
  or input code, and its displays are greybox shapes that `Look` dresses
  (any node with the meta `display_item`).

- The wardrobe is a standing mirror, not a console (`HomeBase._dress_wardrobe`,
  `wardrobe_mirror`): using it turns you to the glass and brings the phone
  up on its Mirror app, which looks into that glass in first person and
  swings to the dressing room in third (`Main._use_wardrobe`). It shares
  nothing: until the ops consoles, the mastery bench and the records both
  share the trader's console (`HomeBase.MERGED`).
- Shared visits (Caleb's pick of the shared room, 2 December 2026). Online,
  the owner and up to three friends who accepted their base invite are in
  one room on the server: `NetSession._base_rooms` (static, so a room spans
  every session of a program), joined with `open_base_room(visiting)` as a
  base opens (`Main._join_base_room`) and left with `close_base_room` as it
  closes or when the connection drops. A visitor may join only the room of
  the base invite they accepted or the squadmate's base they dropped in on
  (`_base_grant`, set by `_send_base_visit`). Each game still builds the
  base itself from the owner's account; the server simulates nothing in
  it, because nothing in a base settles a result. It passes along who is
  there (`_base_room`: account id, name, look, loadout, owner), the owner's
  changes to their visitors (`_base_gear`, from `_send_account`, so every
  lobby answer carries it) and, ten times a second while anyone else is
  there, where each stands (`Main._send_base_presence`: base-local
  position, velocity, `ActorCommand.to_array`). The server checks every
  report (`HomeBase.clean_presence`: held within `GUEST_REACH` and
  `GUEST_TOP_SPEED`, nothing pressed) and relays it only within the room,
  on its own "base" request limit. Each game shows the others as guests
  (`HomeBase.add_guest`, `guest_moved`, `remove_guest`): a body in their own
  kit (`worn_kit`) playing their command, eased toward where they are
  (`_tick_guests`, put there past `guest_snap`), weapons locked so a guest
  never fires in someone else's game, and counted by the ready pads.
  A squad portal the owner opens from the watch in their base opens in
  each visitor's base too, where the owner's game put it
  (`share_base_portal`, only the room's owner, only to `Portal.from_base`
  but the plaza, relayed as `_base_portal`; `HomeBase.open_shared_portal`),
  so the squad walks through together, each on their own kit
  (`Main.go_through_portal`). Tests: `tests/base_guest_tests.gd` (offline) and
  `tests/online_base_visit_tests.gd` (a server). A room lives in one
  program. With one program per world, a squadmate dropping in on a base
  that is on another program is told which (`_base_visit_elsewhere`, from
  `SocialService.visit`'s "world" and "at_home"); their game goes to that
  program's lobby the way the phone's Join goes to a world, without
  deploying, and asks again there (`Main._on_base_visit_elsewhere`,
  `_pending_visit`). Tested in `tests/world_cluster_tests.gd` (`_drop_in`).
  An invite still reaches only a visitor on the owner's program. The
  locker by the door is a guest locker online (`HomeBase.guest_locker`,
  set by `Main._open_base` in a server's lobby; `guest_may_use` says it is
  the only station a visitor may use): it opens the visitor's own locker
  screen, equipping from their own stash on their own account, and
  `Main._refresh_base` puts what they picked on them (`wear`, `suit_up`);
  the server's account answer tells the room (`_base_account_changed`).

## The ring

The sparring room (Caleb's calls: a separate room by the range, hits real in
it; then a bigger ring, bouts against an AI and bouts with friends in the
base) is a hall 18 by 24 m off the right of the range's lobby
(`core/base/spar_room.gd`, `HomeBase.spar_size`, `spar_door`,
`in_spar_room`), so it comes with the firing range. In it are a ring 13 m
wide, two corner posts, a wall of plates and a board. It grows back alongside
the range and stays clear of the hall past the range's far end.

- What a hit may do: `HomeBase.can_damage`, asked by `Combat.deal`, lets only
  the two in a set or a bout hurt each other. Both are held at 1 health and
  made whole for every try and round. It pays no mastery and goes on no
  record. Blades swing in there and no gun comes out (`Actor.guns_locked`);
  in a bout no chip, artifact or healing works either (`Actor.blades_only`).
  What you wear counts.
- The partner comes when a plate calls it and goes when a plate sends it
  away or you leave the range. It is only in your own game: guests do not
  see it, and a base you visit has none.
- Practice (`sparring.gd`): it throws the one move picked, fifteen times a
  set, and says over its head how each answer went. `Sparring` drives it only
  through its `ActorCommand`, so its blows have the timing and the warnings
  of anyone's, and judges by what the blades decided, never by timings of its
  own. Putting the weapon away or walking out ends a set.
- A bout is first to 1, 3 or 5 rounds. The card (`spar_bout.gd`) is plain
  rules with no bodies in it: corners, round, score. `spar_fight.gd` plays it
  out: the pause, the countdown, who is beaten.
- A bout with the partner is kept by your own game. It fights with
  `SparBrain` (`spar_brain.gd`), a `BotBrain` set to one of three levels
  (`TUNING`: rookie, fighter, master) that only ever sees you. A knob tuned
  for enemies in `BotBrain` moves the partner too unless `TUNING` sets it.
  `BotBrain.ration_attacks` and other statics are shared by every bot: never
  set one for the partner.
- A bout with a friend, in a base shared online: each takes a corner post and
  it starts when both are held. Whoever waits in a corner is a notice to the
  others in the base, wherever in it they stand. It takes the ring from the
  partner. Walking out of the room, leaving the base or losing the connection
  gives the bout to the other. How it goes over the wire and why each game
  settles its own player's hits is in `online.md` "The sparring ring".
- The room is drawn only from the corridor, the range and itself.

Look at it with `visual_check.tscn -- <dir> --sparring-only` (with
`--fixed-fps 60`); checks: `tests/base_sparring_tests.gd`,
`tests/base_spar_bout_tests.gd` (two games over a slow, lossy line) and
`tests/online_spar_tests.gd` (a real server).

## Room to use it

Every room style, whole and small, and every hub shape is measured by
`tests/base_layouts_tests.gd` with every spot filled. A new style, or a
moved spot, must keep these (Caleb: rooms easy to interact with and a good
use of space):

- Everything on show, every station and every price post can be aimed at
  from at least `PLACES` places on the floor you can walk to, within
  `REACH` (the game's is `Actor.interact_range`, 3.5 m from the eyes) and
  with the head tipped no more than `TIP`. So nothing you use hangs over
  about 2.6 m, and nothing stands behind something solid.
- No thing's aim box reaches into another's, and none is sunk in furniture.
- The floor is one space: what is on show counts as in the way though a
  display is not solid. No more than `CUT_OFF` of it is closed off.
- In every hub shape two abreast can walk to each ground-floor doorway, the
  corridor, the locker, the plan table and all over the deploy area (it
  stops short of a two-floor hub's piers, `deploy_span`).

How the bought styles use their rooms: the vault has long guns on both
faces of its island, melee down the left wall, heavies down the right and
sidearms across the back. The gallery has six cases down each side wall,
melee across the back, heavies either side of the way in and sidearms on
the table (`GALLERY_TABLE`). The ring gear hall stands suits and rigs in
one ring facing its middle (`_ring_place`), helmets round a counter there
(`GEAR_RING_COUNTER`), chips and artifacts by the way in. The lockers keep
chips and artifacts down both sides of one case. The lift rack's upper
deck is low enough to aim over (`LIFT_HIGH`). The ops war table's consoles
stand with their backs to the walls, facing the table. A price post stands
clear of the style's furniture (`_build_gates`).

Floor plans: `visual_check.tscn -- <dir> --layouts-only`, with `--form
whole|small|starter`, `--rooms`, `--style <n>`, `--shapes` and `--tag`.
`test_runner.tscn -- --only base_layouts --map` prints each room's floor and
how easily each thing in it is reached.

## Names and cards

Caleb's pick (December 2026): no words hang in the air round the items.

- An item's name is printed on a small dark plate, its left edge in the
  rarity colour, fixed to what holds the item (`_name_tag`): leaning on a
  tray's front, on a gun's board, on a stake before a stand or a vehicle, on
  a lifted deck's front edge. `_fill` says where for each kind (`tag`); a new
  kind says its own. A long name is printed smaller to fit, never wider than
  its place. The words are not a hologram (meta `holo` false).
- What an item is and does is on one card, opened only for the item you aim
  at (`BaseHud._place_tag`): on its right as you see it, on its left where
  the screen ends, else over it, never across the item. Its words are as
  large on the screen near or far.
- `tests/item_tags_tests.gd` checks both in every style. Pictures:
  `visual_check.tscn -- <dir> --item-tags-only`, with `--kind`, `--set 0..2`
  and `--small`.

## The finish of a room

- Walls, floors and ceilings are kept steel: `FINISH_LOOKS` turns the
  texture's chips and stains down with `Look.surface`'s `wear` (0 to 1).
  At full wear they read as cracked concrete.
- Every wall has ribs, a rail, a kick plate and a darker band along its
  foot (`_trim`). What stands on a wall says which span it takes
  (`wall_clear` for a room, `front_clear` for the hub's front wall) and no
  rib runs there. New furniture on a wall gets its span there. Signs stand
  `SIGN_OFF_WALL` off it, in front of the ribs.
- Each room's colour (`ROOM_COLORS`) is on its name plate, in a line round
  the inside of its doorway (`_door_edge`) and in a thin line under its
  ceiling rail (`_cove`).
- Each section of the armory's rack hangs on one dark board
  (`RACK_BACKS`), and a place with nothing on it shows as a bare panel, or
  an empty tray in the chip counter (`_build_empty_places`, built again
  only when which places are bare changes). Guns hang by their middle, not
  their grip (`Look._centre_across`).
- The lit bar under what you have on (`EquippedMark`) sits on the edge of
  its panel, tray or plinth, never in the air. A vehicle with a bay plate
  shows no name tag as well.
- Every station's screen at rest is the same dark glass with a line of its
  colour, its name and what it is for (`_idle_face`). Words over a lit
  surface get dark glass of their own (the war table's `HeaderPlate`,
  sized by `_fit_header`).
- A large lit face of a kit piece is turned down (`_soft_glow`): at full
  strength it is a white blot.
- A room's and the hub's still, unnamed pieces are merged one mesh a
  material once built (`Look.merge_pieces`), so trim costs almost no
  draws. A piece that must be found or changed later needs a name.
- Coming home, the base is raised a step a frame under the lane (`rising`,
  `_step`, then `raised`; `smooth-trips.md`): a new room's work goes between
  steps, and nothing outside asks the base for anything before `raised`
  (`await` what opens it). Everywhere else it stands at once.
- Pictures: `visual_check.tscn -- <dir> --rooms-only --room <id or hub>
  --views door,left`, with `--shape` and `--finish` for the hub's others.
  Checks: `tests/base_polish_tests.gd`.
- Each room, the hub and the range has its own reflections, and the garage
  floor its oil and tyre marks: `surface-detail.md`.
