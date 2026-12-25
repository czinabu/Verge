class_name HomeBase
extends Node3D
## A player's home base: a steel hub you walk around in, with a room off it
## in each of its six sockets (`BasePlan`) and everything in your stash on
## show in those rooms: every weapon on the armory's rack, armor, helmets,
## rigs and chips in the gear hall, vehicles in the garage, supplies,
## trophies and the fabricator in the stores, the war table and world board
## in the briefing room, and the wardrobe, records, mastery and trader
## consoles in ops. The gunsmith bench stands on the firing range.
## Which room stands in which socket is the owner's choice, made at the plan
## table in the middle of the hub (`plan_used`, `room_placed`); the hub
## keeps the door, the locker, the wall mirror and room for a portal, and the
## firing range and flight course always lie behind it, down the corridor
## between the back sockets. There is no launch pad: you leave for a world
## through a squad portal opened from the watch (`open_portal`).
##
## The base is a view of a stash, never a second store. `show_gear` is given a
## stash and a loadout (the local `Profile`'s, or the account a server keeps)
## and rebuilds the displays. Using a display asks for a loadout change through
## `equip_requested`; whoever owns the stash decides and calls `show_gear` again.
##
## The base grows with the account's upgrades (`BaseUpgrades`, the third
## thing `show_gear` is given). With none it is the starter bunker: the
## armory is a shallow nook, the garage has one bay, the firing range is
## replaced by a small test lane (`_build_test_lane`) and a few displays have fewer spots (`BaseLayout.spots`). What is not
## owned yet is sealed behind a `Bulkhead` that shows its name and price in
## the room; using one twice asks to buy it through `upgrade_requested`, and
## whoever owns the account decides and calls `show_gear` again. Each room
## starts in its small form, sealed halfway back, and its upgrade
## (`BasePlan.ROOMS`) opens the rest of it, wherever it stands; its bulkhead
## is inside that room, never out in the hub.
##
## Like `Raid`, this has no camera, HUD or input code. `player` is an `Actor`
## driven through its `ActorCommand`, so it runs headless.

## The player used a piece of gear on show. `item_id` is "" to take the slot's
## item off.
signal equip_requested(slot: String, item_id: String)
## The player used the door.
signal leave_requested
## The player used a station (a key of `STATIONS`): the locker, the mastery
## bench, the wardrobe, the records board or the trader. (Going online is
## the phone's Servers app, not a station.) Whoever owns the base opens what it offers.
signal station_requested(station: String)
## The player used a seat in the lounge (`Seat`): where to sit (global) and
## the yaw to face.
signal seat_requested(point: Vector3, yaw: float)
## The player confirmed buying an upgrade (an id from `BaseUpgrades`) at its
## bulkhead. Whoever owns the account checks the price and takes the scrip.
signal upgrade_requested(id: String)
## The displays were rebuilt.
signal gear_shown
## The player used the gunsmith bench. Whoever drives the player brings the
## view to the bench and works it with `bench_scroll`, `bench_select`,
## `bench_back` and `leave_bench`.
signal bench_used
## The player walked into the squad portal they opened from the watch
## (`open_portal`). Whoever owns the base sends them to `destination` (a
## `Portal.from_base()` id: a world, the arena or the plaza).
signal portal_entered(destination: String)
## The loadout changed and the player now wears it: `player` is a new actor
## in the same spot. Whoever drives the player (a controller, a camera)
## takes it over.
signal player_replaced(actor: Actor)
## The player used the plan table. Whoever drives the player brings the view
## to it, mounts the customizer on its screen (`plan_screen`) and steps away
## with `leave_plan`, like the bench.
signal plan_used
## The player used the war table in the briefing room. Whoever drives the
## player brings the view in over it (`BenchView` target "war"), where the
## wheel turns through the places a portal goes (`war_scroll`) and a click
## picks one (`war_select`), and steps away with `leave_war`.
signal war_used
## A destination was picked at the war table: whoever drives the player opens
## the squad portal there, as the watch's portal icon does, at
## `war_portal_spot()` by the table.
signal war_portal_requested(destination: String)
## The player picked a change to the plan at the table (`BasePlan.change`):
## `socket` a socket and `room` the room moved there (the room there takes
## its old socket), or `socket` "shape" or "style:<room>" and `room` the
## shape or style. Whoever owns the account keeps the plan and calls
## `show_gear` again with it.
signal room_placed(socket: String, room: String)
## The player used an armor stand's paint swatch: wear `paint` (an
## `ArmorPaint` id, "" for the frame's own colours) on frames of the look
## `look`. Whoever owns the account keeps it in the appearance and calls
## `show_paints` with the paints worn.
signal paint_requested(look: String, paint: String)
## The player used a rig stand's trail swatch: wear `trail` (a `RigTrail`
## id, "" for the factory flame) on every rig. Whoever owns the account keeps
## it in the appearance and calls `show_trail` with the trail worn.
signal trail_requested(trail: String)
## A shot hit a plate on the test lane or a target on the firing range.
## Nothing there is real damage; the new player's tour listens for it.
signal target_hit
## The sparring ring's words for the server, sent only in a base shared
## online (`spar_room.gd`): "take" a corner, "leave" it, the "goal" to fight
## to or "beaten" in a round; what this player did in a bout (packed inputs
## and state); and what came of a blow on them.
signal spar_asked(op: String, value: int)
signal spar_reported(packet: PackedByteArray, state: Array)
signal spar_struck(hit: Array)
## The base stands: emitted by one that was raised a step a frame (`rising`).
signal raised

const StashRules := preload("res://core/account/stash_rules.gd")
const Economy := preload("res://core/economy/economy.gd")
const BaseLayout := preload("res://core/base/base_layout.gd")
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")
const VehicleScript := preload("res://core/vehicle/vehicle.gd")
const MirrorScript := preload("res://core/visual/mirror.gd")
const SkinScript := preload("res://core/visual/actor_skin.gd")
const PackModel := preload("res://core/visual/pack_model.gd")
const SparRoom := preload("res://core/base/spar_room.gd")

# Room tuning.
## The hub, inside its walls: width (x), height (y) and depth (z), set from
## its shape (`HUB_SIZES`). The door out is in the middle of its front wall
## (+Z).
var room_size := Vector3(23.0, 6.0, 20.0)
## Every room off the hub, inside its walls: width (x, along the hub's wall),
## height (y) and depth (z, away from the hub). All sockets are this size.
var socket_size := Vector3(9.5, 6.0, 9.75)
## How wide and high a room's doorway through the hub's wall is.
var room_door := Vector2(4.0, 3.4)
## How deep a room is in its small form, before its upgrade opens the rest.
var small_depth := 5.0
## The corridor from the hub's back wall to the range, between the two back
## sockets: this wide inside and this high.
var corridor := Vector2(3.0, 3.4)
## The firing range past the end of the corridor (-Z, `range_from`): width
## (x), height (y) and length (z), entered through a door `range_door` wide
## and high.
var range_size := Vector3(12.0, 10.0, 50.0)
var range_door := Vector2(1.6, 3.0)
## The starter bunker's test lane, in the first stretch of the range's hall
## behind the same door: width (x), height (y) and length (z) from the back
## wall's face, a counter `lane_counter` in from the wall (room before it
## for the gunsmith bench along the left wall), and a plate this
## far past the counter for each of `lane_plates`. A plate that is hit drops
## and stands again after `lane_pop`. Buying the firing range takes it away.
var lane_size := Vector3(3.0, 3.5, 17.0)
var lane_counter := 3.2
var lane_plates: Array[float] = [4.0, 8.0, 12.0]
var lane_pop := 1.5
## The flight hall: a roofed yard past the
## far end of the range, entered through a door `course_door` (x offset,
## width, height) in the range's end wall, to time each rig on a climb, a
## gap and a sprint. Its size is width (x), wall height (y) and length (z);
## the walls stand taller than any rig's ceiling, so nothing flies out.
## The climb is a tower `course_tower` (width, height, depth) with a ramp up
## its side for rigs that cannot climb, the gap is `course_gap` meters of
## open air to a second tower, and the sprint `course_sprint` meters on to
## the finish line. Touching the floor in the gap ends the run. The hall's
## width and what lies past the finish are for the flight drills and the
## practice runs (`FlightDrills`, `FlightRuns`).
var course_size := Vector3(48.0, 56.0, 150.0)
var course_door := Vector3(-4.0, 2.4, 3.0)
var course_tower := Vector3(6.0, 8.0, 6.0)
var course_gap := 14.0
var course_sprint := 40.0
## How far past the back wall the firing line stands: a clear lobby between
## the door and the line.
var firing_line := 8.0
## The sparring room off the right of that lobby, through the range's side
## wall: its size inside (x, y, z) and its doorway, how far past the back
## wall its middle is and how wide and high.
var spar_size := Vector3(18.0, 6.4, 24.0)
var spar_door := Vector3(4.0, 2.4, 3.0)
var spawn_point := Vector3(0.0, 0.1, 6.0)
## Weapons hang a little larger than life so they read from across the room.
var weapon_scale := 1.5
## How long a first press on a bulkhead waits for the second that confirms.
var confirm_time := 4.0
## How big the gun in the gunsmith bench's vise is shown.
var bench_scale := 1.4
## Long guns on the armory's back wall hang bigger still, so they read from
## the way in.
var rack_gun_scale := 2.1
## And a heavy on its wall panel, so it stays within it.
var heavy_scale := 1.2
## The shell: floor plates, ceiling beams and wall ribs are this far apart.
var plate_size := 2.0
var beam_spacing := 3.0
var rib_spacing := 2.5

## Whose base this is, shown on the HUD. "" for your own.
var owner_name := ""
## True when visiting someone else's base: gear can be looked at, not equipped.
var read_only := false
## In a base you visit, the loadout you wear there: your own, as you would
## deploy with it. Empty, you stay as you came.
var wear := {}
## In a base you visit online: the locker by the door is yours to use, for
## your own loadout from your own stash (the guest locker). Nothing else in
## a visited base can be used.
var guest_locker := false
## What the door says it does. Whoever owns the base sets it to where the door
## leads from here (online, back to the plaza, home from a visit).
var door_text := "Head out: play online"
## The name over the way out (`Main._update_door`): the social world's from
## your own base, "YOUR BASE" from a visit.
var door_title := ""
## Seconds you stand in the way out before it takes you through: none, as
## with the plaza's gates (`PlazaView.gate_walk_in_time`), so walking in
## takes you straight into the lane. Above 0 it counts down over the opening
## and stepping out first cancels. [F] goes at once.
var door_walk_in_time := 0.0
## How far in front of the way out's face counts as standing in it (metres,
## into the room), and half its width.
var door_reach := Vector2(1.05, 1.0)
var _door_left := 0.0
var _door_counting := false
## The way out already took you: it waits for you to step out of it.
var _door_done := false
var _door_label: Label3D
var _door_count: Label3D
## The door's portal surface (with art): what the way through starts from.
var _door_sheet: MeshInstance3D

## Where each station stands and which way it faces (local +Z toward whoever
## uses it), in the space of the room it stands in ("room": a `BasePlan` room,
## or "hub"; see `room_transform`), with its title and prompt. The locker
## stands in the hub by the door; the rest are the ops room's, two down
## each side of its small form (`at`); the whole room in its free style
## puts them where its furniture is (`style_station_spot`, "consoles").
const STATIONS := {
	"locker": {"prompt": "Pick your loadout", "title": "Locker", "room": "hub", "at": Vector3(-4.6, 0.0, 9.45), "yaw": PI, "color": Color(0.45, 0.75, 1.0)},
	"wardrobe": {"prompt": "Change how you look", "title": "Wardrobe", "room": "ops", "at": Vector3(-4.2, 0.0, -2.5), "yaw": PI / 2.0, "color": Color(0.85, 0.6, 1.0)},
	"records": {"prompt": "Read your record and stash", "title": "Records", "room": "ops", "at": Vector3(-4.2, 0.0, -6.8), "yaw": PI / 2.0, "color": Color(0.9, 0.9, 0.85)},
	"mastery": {"prompt": "Pick mastery variants", "title": "Mastery bench", "room": "ops", "at": Vector3(4.2, 0.0, -6.8), "yaw": -PI / 2.0, "color": Color(1.0, 0.8, 0.3)},
	"trader": {"prompt": "Buy and sell", "title": "Trader", "room": "ops", "at": Vector3(4.2, 0.0, -2.5), "yaw": -PI / 2.0, "color": Color(0.45, 1.0, 0.6)},
}

## The gunsmith bench stands where its guns are fired (Caleb's pick, the
## Ready Room): on the firing range, in the lobby behind the firing line,
## this far left of the walk to the line and this far back from it (local
## +Z, where you stand to use it, toward the hub, so you face downrange
## over it). In the starter bunker it stands against the test lane's left
## wall before the counter, facing across the lane (`bench_transform`).
## One gun sits on it at a time: using the bench brings the view to it,
## where the wheel turns through your guns and then each attachment slot's
## choices, shown on the gun as you go (`bench_used`).
const BENCH_RANGE_AT := Vector2(-3.75, 2.2)
## The fabricator: the crafting console. It stands in the stores, with the
## materials it makes things from (`craft_transform`): against the left-hand
## wall just inside the way in, facing into the room, in the plinths style
## and the small stores; in front of its glass-front booth on the back wall
## in the whole shelves style (`FAB_BOOTH`); against the back wall in the
## cargo style.
const CRAFT_ID := "craft"
const CRAFT_AT := Vector3(-4.3, 0.0, -1.5)
const CRAFT_YAW := PI / 2.0
const CRAFT_TITLE := "Fabricator"
const CRAFT_COLOR := Color(0.3, 0.9, 1.0)
## Until the ops consoles are bought, each of these stations also shows the
## stations named beside it, which have no console of their own yet. The
## wardrobe is a mirror with no screen, so it shows nothing else.
const MERGED := {"trader": ["mastery", "records"]}

## The wall mirror (Caleb's call: every base has one): on the hub's front
## wall in the deploy area by the door, its glass facing into the room
## (local +Z), so you see what you are wearing before you head out.
const MIRROR_AT := Vector3(5.0, 0.35, 9.84)
const MIRROR_YAW := PI
## The deploy area: the hub's front wall between these x, this deep. The
## wall mirror stands in it, with room in front to open a squad portal from
## the watch.
const DEPLOY_FROM_X := 2.2
const DEPLOY_TO_X := 10.6
const DEPLOY_DEPTH := 4.4
## The ready pads (DESIGN.md "Home base", the Ready Room): one lit pad for
## each of a squad (`SocialService.MAX_SQUAD`) on the briefing room's floor,
## in a row before the war table (Caleb's call: the squad gathers there),
## this far out from the table's near edge and this far apart. Whoever
## stands on one is shown over it on a small card: their name, their first
## weapon, their armor and their load. A squad portal opens in the base only
## once everyone in it stands on one (`ready_check`).
const READY_PADS := 4
const READY_PAD_OUT := 0.9
const READY_PAD_GAP := 1.5
const READY_PAD_RADIUS := 0.7
const READY_PAD_COLORS: Array[Color] = [Color(0.35, 0.85, 1.0), Color(0.4, 1.0, 0.6), Color(1.0, 0.75, 0.3), Color(0.8, 0.6, 1.0)]
## The plan table: where it stands in the hub, its top this high, and how far
## across its round top is.
const PLAN_AT := Vector3(0.0, 0.0, 0.0)
const PLAN_TOP := 1.0
const PLAN_RADIUS := 1.3
## The plan table's screen: its size, and where it stands on the lectern at
## the table's near edge (in the table's space), tipped back to be read.
const PLAN_SCREEN := Vector2(1.6, 0.9)
const PLAN_SCREEN_AT := Transform3D(Basis(Vector3.RIGHT, -0.85), Vector3(0.0, 1.0, 1.75))
## The big pieces of each room style, sketched on the plan table with its
## displays (`style_sketch`): [centre, size] in the room's own space.
const STYLE_PIECES := {
	"vault": [[Vector3(0, 1.6, -5.4), Vector3(0.4, 3.2, 6.4)]],
	"gallery": [[Vector3(0, 0.5, GALLERY_TABLE.y), Vector3(GALLERY_TABLE_WIDE, 1.0, GALLERY_TABLE.x)]],
	"table": [[Vector3(0, BOARD_SCREEN_Y, -9.1), Vector3(8.0, BOARD_SCREEN.y, 0.4)], [WAR_TABLE_AT + Vector3(0, 0.5, 0), Vector3(3.2, 1.0, 3.2)],
		[Vector3(-3.85, 0.45, BRIEF_BENCH_Z), Vector3(1.2, 0.9, BRIEF_BENCH_RUN)], [Vector3(3.85, 0.45, BRIEF_BENCH_Z), Vector3(1.2, 0.9, BRIEF_BENCH_RUN)]],
	"consoles": [[Vector3(0, 0.55, -9.75 + TRADER_BACK + TRADER_COUNTER.y * 0.5), Vector3(TRADER_COUNTER.x, TRADER_COUNTER.z, TRADER_COUNTER.y)],
		[Vector3(-4.75 + WARDROBE_BOOTH.x * 0.5, 1.5, WARDROBE_Z), Vector3(WARDROBE_BOOTH.x, WARDROBE_BOOTH.z, WARDROBE_BOOTH.y)],
		[Vector3(-4.75 + RECORDS_WALL.y * 0.5, 1.5, RECORDS_Z), Vector3(RECORDS_WALL.y, 3.0, RECORDS_WALL.x)],
		[MASTERY_COLUMN + Vector3(0, MASTERY_HIGH * 0.5, 0), Vector3(1.6, MASTERY_HIGH, 1.6)]],
	"theatre": [[Vector3(0, 3.8, -9.65), Vector3(8.6, 3.6, 0.1)], [Vector3(0, 0.25, -3.2), Vector3(7.8, 0.5, 0.6)],
		[Vector3(0, 0.25, -4.8), Vector3(7.8, 0.5, 0.6)]],
	"pit": [[Vector3(0.9, 0.05, -5.2), Vector3(4.6, 0.1, 4.6)], [Vector3(-4.65, 3.4, -5.2), Vector3(0.1, 3.6, 8.6)]],
	"showroom": [[Vector3(0, 0.05, -4.6), Vector3(3.6, 0.1, 3.6)]],
	"lift": [[Vector3(-2.3, 1.9, -5.5), Vector3(2.4, 0.12, 3.8)], [Vector3(2.3, 1.9, -5.5), Vector3(2.4, 0.12, 3.8)]],
	"ring": [[GEAR_RING + Vector3(0, 0.45, 0), Vector3(2.4, 0.9, 2.4)]],
	"lockers": [[Vector3(0, 0.5, -5.3), Vector3(1.0, 1.0, 4.6)]],
	"war_table": [[Vector3(0, 0.45, -5.2), Vector3(3.0, 0.9, 2.6)]],
	"bridge": [[Vector3(0, 3.6, -9.6), Vector3(8.5, 2.0, 0.1)], [Vector3(0, 0.5, -4.4), Vector3(0.7, 1.0, 0.7)]],
	"plinths": [[Vector3(0, 0.01, -4.9), Vector3(1.2, 0.02, 8.9)]],
	"rack": [[LOADOUT_TABLE + Vector3(0, 0.475, 0), Vector3(1.5, 0.95, 2.8)]],
	"stands": [[CHIP_CASE + Vector3(0, 0.5, 0), Vector3(1.6, 1.0, 4.4)], [CUBBY + Vector3(0.3, 0.4, 0), Vector3(0.6, 0.8, 3.7)]],
	"cargo": [[Vector3(4.3, 1.5, -5.3), Vector3(0.7, 3.0, 7.6)]],
	"bays": [[Vector3(-2.3, 0.04, -2.6), Vector3(3.3, 0.08, 3.3)], [Vector3(2.3, 0.45, -2.6), Vector3(2.4, 0.9, 3.6)],
		[Vector3(0, 1.9, -9.7), Vector3(4.6, 3.8, 0.1)], [TOOL_WALL + Vector3(0.3, 0.5, 0), Vector3(0.6, 1.0, 1.2)]],
	"shelves": [[Vector3(-4.3, 1.6, RACK_MID_Z), Vector3(0.9, 3.2, 6.8)], [Vector3(4.3, 1.6, RACK_MID_Z), Vector3(0.9, 3.2, 6.8)],
		[Vector3(0, 1.5, -9.25), Vector3(2.8, 3.0, 1.0)]],
	"den": [[DEN_SOFA + Vector3(0.725, 0.475, 0), Vector3(DEN_SOFA_RUN + DEN_SOFA_DEEP, 0.95, DEN_SOFA_DEEP)],
		[DEN_SOFA + Vector3(2.425, 0.475, -0.5 - DEN_SOFA_LEG * 0.5 + DEN_SOFA_DEEP * 0.5), Vector3(DEN_SOFA_DEEP, 0.95, DEN_SOFA_LEG - DEN_SOFA_DEEP)],
		[DEN_TABLE + Vector3(0, DEN_TABLE_SIZE.y * 0.5, 0), DEN_TABLE_SIZE],
		[Vector3(-4.75 + DEN_BAR_OUT + DEN_BAR_COUNTER.x * 0.5, DEN_BAR_COUNTER.y * 0.5, DEN_BAR_Z), Vector3(DEN_BAR_COUNTER.x, DEN_BAR_COUNTER.y, DEN_BAR_COUNTER.z)]],
	"bar": [[Vector3(3.15, 0.55, -5.0), Vector3(0.85, 1.1, 6.2)], [Vector3(-2.6, 0.4, -8.7), Vector3(2.85, 0.8, 0.95)]],
	"quarters": [[Vector3(4.05, 1.3, -6.65), Vector3(1.4, 2.6, 2.8)], [Vector3(0.9, 0.4, -9.1), Vector3(1.8, 0.8, 0.8)],
		[Vector3(-3.9, 0.4, -5.2), Vector3(0.95, 0.8, 2.0)]],
}
## How high the helmet shelf over the armor stands is (the gear hall's small
## form; whole, the helmets are in the cubbies, `CUBBY`).
const HELMET_SHELF_Y := 3.0
## The armory's loadout table down the middle of the whole room: the guns
## you have on, laid out under its glass (`_build_loadout_table`).
const LOADOUT_TABLE := Vector3(0.0, 0.0, -5.4)
## The whole gear hall (its free style, "stands"): the helmet cubbies'
## middle on the left wall (three across, two high, `CUBBY_CELL` each over a
## plinth `CUBBY_BASE` high), the chip counter's middle (its glass top
## `CHIP_TOP` up), the armor stands' plinths down the right wall
## (`PLINTH_HIGH` tall) and the rig bays on the back wall. These follow the
## Blender kit (`tools/blender/base/rooms.py`): change them together.
## The gallery armory's table of sidearms: how long it is and where its
## middle stands (z), whole and small; `GALLERY_TABLE_WIDE` across.
const GALLERY_TABLE := Vector2(4.1, -5.1)
const GALLERY_TABLE_SMALL := Vector2(1.0, -2.2)
const GALLERY_TABLE_WIDE := 2.2
const CUBBY := Vector3(-4.75, 0.0, -4.2)
const CUBBY_CELL := Vector2(1.2, 1.0)
const CUBBY_BASE := 0.8
const CHIP_CASE := Vector3(-1.0, 0.0, -5.3)
const CHIP_TOP := 1.0
const PLINTH_HIGH := 0.25
## The ring gear hall, whole: the ring's middle, how far out its suits and
## rigs stand, and the round counter of helmets in the middle (its radius
## and height).
const GEAR_RING := Vector3(0.0, 0.0, -5.4)
const GEAR_RING_OUT := 3.65
const GEAR_RING_COUNTER := Vector2(1.35, 0.95)
## The whole garage (its free style, "bays"): the first bay parks on a lit
## turntable (`TURNTABLE_HIGH` up), the second on a lift (`LIFT_BAY_HIGH`);
## the tool wall's middle on the left-hand wall, the tire stacks' in the
## back right corner and the roll-up door on the back wall (`DOOR_WIDE`
## across). These follow the Blender kit (`tools/blender/base/rooms.py`):
## change them together.
const TURNTABLE_HIGH := 0.08
const TURNTABLE_RADIUS := 1.65
const LIFT_BAY_HIGH := 0.9
const LIFT_DECK := Vector2(2.4, 3.6)
const TOOL_WALL := Vector3(-4.75, 0.0, -4.75)
const TIRES := Vector3(4.25, 0.0, -8.9)
const DOOR_WIDE := 4.0
## The whole stores (their free style, "shelves"): a pallet rack down each
## side wall, `RACK_BAYS` bays of `RACK_BAY` round `RACK_MID_Z`,
## `RACK_DEEP` out from the wall, its shelves' tops at `RACK_LEVELS`. Crates
## fill the bottom and top shelves; the supplies stand on the two between
## on the left, the trophies on the right. The fabricator's booth
## (`FAB_BOOTH`: wide, deep, tall) stands against the back wall with its
## console in front. These follow the Blender kit: change them together.
const RACK_BAY := 1.7
const RACK_BAYS := 4
const RACK_MID_Z := -4.8
const RACK_DEEP := 0.9
const RACK_LEVELS: Array[float] = [0.15, 1.05, 1.95, 2.85]
const FAB_BOOTH := Vector3(2.8, 1.0, 3.0)
## The whole ops room (its free style, "consoles"). The trader's counter
## across the back wall (`TRADER_COUNTER`: wide, deep, high), its front
## `TRADER_COUNTER.y + TRADER_BACK` out from the wall, with its wide screen
## (`TRADER_SCREEN`, its middle `TRADER_SCREEN_Y` up) on the wall behind
## under a half-up shutter. The wardrobe's mirror booth on the left-hand
## wall (`WARDROBE_BOOTH`: out from the wall, along it, high; its middle at
## `WARDROBE_Z`), the standing mirror against its face and a lit plinth in
## front (`WARDROBE_PLINTH` out from the mirror). The records' trophy wall
## further back on the left (`RECORDS_Z`, `RECORDS_SHELVES` up, each
## `RECORDS_WALL.x` long and `RECORDS_WALL.y` deep), its screen over them
## (`RECORDS_SCREEN_Y`). Mastery's column of light on the right
## (`MASTERY_COLUMN`, `MASTERY_RADIUS` round, `MASTERY_HIGH` tall). These
## follow the Blender kit (`tools/blender/base/rooms.py`): change them
## together.
const TRADER_COUNTER := Vector3(4.0, 0.8, 1.1)
const TRADER_BACK := 0.5
const TRADER_SCREEN := Vector2(3.6, 0.9)
const TRADER_SCREEN_Y := 1.8
const WARDROBE_BOOTH := Vector3(1.2, 2.6, 3.0)
const WARDROBE_Z := -2.8
const WARDROBE_PLINTH := 0.75
const RECORDS_Z := -6.6
const RECORDS_WALL := Vector2(2.4, 0.4)
const RECORDS_SHELVES: Array[float] = [1.0, 1.75, 2.5]
const RECORDS_SCREEN_Y := 3.4
## How far the trader's and the records' screens stand off their wall,
## clear of its ribs.
const SCREEN_OFF_WALL := 0.15
const MASTERY_COLUMN := Vector3(3.35, 0.0, -5.0)
const MASTERY_RADIUS := 0.8
const MASTERY_HIGH := 4.3
## The whole briefing room (its free style, "table"): the round war table
## (`WAR_TABLE_RADIUS`) at `WAR_TABLE_AT` under a ring of light in the
## ceiling (`HOLO_RING_RADIUS`), the ready pads in an arc before it
## (`READY_ARC` from its middle, `READY_ARC_STEP` apart), the world board's
## screens in a curve across the back wall (`BOARD_SCREEN` each, their
## middles `BOARD_SCREEN_Y` up, `BOARD_CURVE` bending the ends out toward
## the room) and tiered benches down both side walls (`BRIEF_BENCH`: each
## tier's depth and the low and high seat, `BRIEF_BENCH_RUN` long round
## `BRIEF_BENCH_Z`). These follow the Blender kit: change them together.
const WAR_TABLE_AT := Vector3(0.0, 0.0, -5.4)
const WAR_TABLE_RADIUS := 1.6
const HOLO_RING_RADIUS := 2.6
const READY_ARC := 2.6
const READY_ARC_STEP := 0.58
const BOARD_SCREEN := Vector2(1.9, 2.5)
const BOARD_SCREEN_Y := 2.6
const BOARD_CURVE := 0.04
const BRIEF_BENCH := Vector3(0.6, 0.45, 0.9)
const BRIEF_BENCH_RUN := 5.0
const BRIEF_BENCH_Z := -4.5
## The shelves' heights in the stores (supplies, trophies) and the gear
## hall's chip shelf.
const STORAGE_ROWS := {"supplies": 0.95, "chip_case": 1.5, "trophy": 2.2}
## Each display kind's room (`BasePlan.ROOMS`).
const KIND_ROOMS := {
	"rack_guns": "armory", "rack_sidearms": "armory", "rack_melee": "armory", "heavy_wall": "armory",
	"armor_stand": "gear", "helmet_shelf": "gear", "rig_stand": "gear", "chip_case": "gear",
	"artifact_case": "gear", "pack_hooks": "gear", "bay": "garage", "supplies": "stores", "trophy": "stores",
}
## Each room's colour: the lit edge of its name plate over the doorway and
## its tile on the plan table.
const ROOM_COLORS := {
	"armory": Color(1.0, 0.55, 0.25), "briefing": Color(1.0, 0.78, 0.35), "garage": Color(0.95, 0.8, 0.3),
	"ops": Color(0.75, 0.55, 1.0), "gear": Color(0.4, 0.75, 1.0), "stores": Color(0.45, 0.9, 0.6),
	"lounge": Color(1.0, 0.6, 0.42),
}

## Each hub shape's size (`room_size`): the ring's is across its flats.
const HUB_SIZES := {
	"hall": Vector3(23.0, 6.0, 20.0), "ring": Vector3(24.0, 7.0, 24.0),
	"spine": Vector3(10.0, 6.0, 32.0), "courtyard": Vector3(30.0, 8.0, 28.0),
	"atrium": Vector3(26.0, 14.5, 26.0), "hangar": Vector3(30.0, 15.0, 44.0), "cliff": Vector3(44.0, 7.5, 16.0),
}
## The two-floor hubs (the atrium, the hangar), each:
##   up          how high its upper floor (a U-shaped deck along the side and
##               back walls; the front wall stands clear to the roof) stands
##   deck        how far that deck runs in from the side and back walls
##   stair_wide  how wide each of its two stairs is, one up each side just
##               inside the deck, rising toward the back run
##   stair_from  where a stair's foot is (z); its head is the back run's edge
##   stair_x     how far a stair's inner edge stands from the middle (x)
##   pair        how far from the middle (z) the side sockets stand: the
##               ground floor's toward the front, the upper's toward the back
## The upper sockets are `LOFT_UPPER`; F1 stands upstairs in the middle of
## the back wall, over the corridor.
const LOFTS := {
	"atrium": {"up": 6.6, "deck": 3.0, "stair_wide": 2.4, "stair_from": 2.0, "stair_x": 7.5, "pair": 7.0},
	"hangar": {"up": 6.6, "deck": 3.0, "stair_wide": 2.4, "stair_from": -3.0, "stair_x": 9.5, "pair": 10.0},
}
const LOFT_UPPER: Array[String] = ["W2", "E2", "F1"]
## The cliffside's front wall: the solid middle round the way out, the
## locker and the mirror, as Vector2(from x, to x), glass either side; how
## high the glass's sill is and how far its header comes down from the
## ceiling; and where its landing deck stands out over the drop (its near
## edge's middle, on the floor's level).
const CLIFF_SOLID := Vector2(-7.5, 11.5)
const CLIFF_SILL := 0.6
const CLIFF_HEAD := 0.8
const CLIFF_DECK_AT := Vector3(-15.0, 0.0, 8.5)
## Where the hangar's gunship is parked (on the floor's middle line), and
## its solid parts: the hull and the wings, as [size, centre] from there.
const HANGAR_SHIP_AT := Vector3(0.0, 0.0, -10.5)
const HANGAR_SHIP_SOLIDS := [[Vector3(1.9, 2.3, 7.6), Vector3(0, 1.15, 0)], [Vector3(9.2, 0.5, 2.6), Vector3(0, 1.45, 0.4)]]
## Which face of the ring each socket stands on: its bearing from the way
## out (+Z), turning toward +X. The back face (PI) leads to the range.
const RING_BEARINGS := {
	"E2": PI / 4.0, "E1": PI / 2.0, "N2": PI * 0.75, "N1": PI * 1.25, "W1": PI * 1.5, "W2": PI * 1.75,
}

## The seventh socket's doorway on the front wall (the hall, the courtyard):
## its middle this far in from the hub's left wall, clear of the locker.
const FRONT_SOCKET_IN := 4.0
## Where the corridor holds the seventh socket (the spine, the ring): how far
## past the hub's back wall its room begins, clear of the back rooms (the
## ring's stand out on the diagonals).
const CORRIDOR_SOCKET_FROM := {"spine": 0.75, "ring": 7.25, "cliff": 11.0}

## How high the lift rack garage's upper vehicles are parked: over the
## tallest parked under one, low enough to aim at over the deck's edge. The
## small garage's one lift stands left of the middle.
const LIFT_HIGH := 1.95
const LIFT_SMALL_X := -1.8

## The size of every station's screen, in metres (16:9).
const SCREEN_SIZE := Vector2(1.6, 0.9)

var player: Actor
## The squad portal open in the room (`open_portal`), or null.
var portal: Portal
var displays: Array[Display] = []
var door: Door
var stations: Array[Station] = []
## The mirror on the wall (`core/visual/mirror.gd`, view only). Whoever
## drives the player tells it who looks into it (`Mirror.setup`).
var wall_mirror: Node3D
## The wardrobe: a standing mirror in the ops room (`_dress_wardrobe`).
## Using it opens the phone's Mirror app in front of this glass.
var wardrobe_mirror: Node3D
## True while the player wears the owner's loadout (`suited_kit`). In your
## own base that is always: gear you equip goes straight on (Caleb's call).
var suited := false
var suited_kit: Array[String] = []
## The firing range's targets, its score and the board that shows it.
var targets: Array[RangeTarget] = []
var range_shots := 0
var range_hits := 0
var range_last := ""
var range_board: Label3D
var range_sign: Node3D
## The starter bunker's test lane: its plates, its score and the small board
## that shows it. Empty once the firing range is bought.
var lane_targets: Array[RangeTarget] = []
var lane_shots := 0
var lane_hits := 0
var lane_board: Label3D
## The flight course's run: -1 waiting at the start line, then 0 climbing,
## 1 crossing the gap, 2 sprinting. Seconds since the start, the time at
## each stage's end, the rig flown, the last result and each rig's best
## time (rig name -> seconds), written on `course_board`.
var course_stage := -1
var course_time := 0.0
var course_splits: Array[float] = []
var course_rig := ""
var course_last := ""
var course_best := {}
var course_board: Label3D
## The flight drills down the yard's left side, and their lift (`FlightDrills`).
var drills: FlightDrills
## The rings, pads and drones of the same hall (`FlightRuns`).
var runs: FlightRuns
## The sparring room and the partner in it (`spar_room.gd`).
var spar: SparRoom
var _course_prev_z := INF
var _range_time := 0.0
## Who this player is in the ring: their account id online, "me" alone.
var my_id := "me"
## This base is shared through a server, so friends may take a corner.
var spar_online := false
## The ring's card as the server last sent it, kept for a room built again.
var spar_card := {}
var stash: Array = []
var loadout := {}
## The armor paints the owner wears, frame look to paint (`ArmorPaint`,
## from their appearance; `show_paints`): the armor stands show them.
var paints := {}
## The thruster trail the owner wears (`RigTrail`, from their appearance;
## `show_trail`): the rig stands burn in it.
var trail := ""
## The upgrade ids this base's owner has (see `BaseUpgrades`). Empty is the
## starter bunker.
var upgrades: Array[String] = []
## Which room stands in which socket (`BasePlan`), as `show_gear` was given.
var base_plan: Dictionary = BasePlan.clean(null)
## The owner's scrip, shown on the price panels. Set it with `set_scrip`.
var scrip := 0
## The sealed upgrades on show, each with its price panel.
var bulkheads: Array[Bulkhead] = []
## Everything built from the upgrades, rebuilt when they change.
var _gated: Array[Node] = []
## What `_build_static` built for the hub's shape, cleared when it changes.
var _static_nodes: Array[Node] = []
## The gunsmith bench in use. While `bench_open`, `bench_row` is the row the
## bench card points at (0 the gun, then each of `Loadout.ATTACHMENT_SLOTS`)
## and, while `bench_picking`, the wheel turns through that row's choices
## and `bench_choice` is the one on show. Nothing is equipped until a choice
## is picked (`bench_select`), which asks through `equip_requested`. View
## state only: the loadout stays whatever its owner says it is.
var bench_open := false
var bench_row := 0
var bench_picking := false
var bench_choice := ""
## The plan table's state while in use (view only): open, the plan its
## screen is pointing at (`plan_preview`, empty for none) and the room it
## marks on the hologram (`plan_mark`).
var plan_open := false
var plan_hover := {}
var plan_focus := ""
## The table in the hub.
var plan_table: PlanTable
## The ready pads, in order left to right as you face the door
## (`_build_ready_pads`), and who stands on each (an `Actor`, or null).
var ready_pads: Array[Node3D] = []
var pad_standing: Array = []
## Online, whoever else is in this base with you (shared visits): account id
## -> their body here. Each is driven by what their own game reports
## (`guest_moved`), never by this one, and can never fire.
var guests := {}
## Where each guest's game last said they were: account id -> [base-local
## position, velocity, msec it arrived].
var _guest_goal := {}
## How far a guest may drift from where their game says before they are put
## there at once, in metres; inside it they are eased toward it.
var guest_snap := 2.5

var _display_root := Node3D.new()
## The room `_build_rooms` is building into (see `_target`), or null.
var _into: Node3D
## The finish (`BasePlan.FINISHES`) the shell's builders are building in: the
## hub's while the hub is built, each room's while it is.
var _finish := "steel"


## Something on show. Looking at it gives its name; using it equips it.
class Display:
	extends Interactable

	var base: HomeBase
	var item_id := ""
	var kind := ""
	var index := 0
	var count := 1
	var slot := ""
	var equipped := false

	func get_prompt() -> String:
		var shown := ItemDB.item_name(item_id)
		if count > 1:
			shown += " x%d" % count
		if slot == "" or (base and base.read_only):
			return shown + (" (equipped)" if equipped else "")
		if equipped:
			return "[F] Take off %s (equipped)" % shown
		return "[F] Equip %s" % shown

	func interact(_actor: Actor) -> void:
		if slot != "" and base and not base.read_only:
			base.equip_requested.emit(slot, "" if equipped else item_id)


## A place to sit in the lounge (`DEN_SEATS`): looking at it offers to sit,
## using it sits you down, the same on the sofa and at the bar.
class Seat:
	extends Interactable

	var base: HomeBase
	## Which of `DEN_SEATS` this is.
	var index := 0

	## Where a sitter's body goes (global): the seat's top, a little under
	## where the hips rest.
	func sit_point() -> Vector3:
		return global_position - Vector3(0.0, 0.25 + HomeBase.SIT_DROP, 0.0)

	## The yaw a sitter faces (the controller's yaw).
	func sit_yaw() -> float:
		var way := global_basis * (HomeBase.DEN_SEATS[index][1] as Vector3)
		return atan2(-way.x, -way.z)

	func taken() -> bool:
		if base == null:
			return false
		for id: String in base.guests:
			var guest: Variant = base.guests[id]
			if guest != null and is_instance_valid(guest) and (guest as Actor).seated \
					and (guest as Actor).global_position.distance_to(sit_point()) < 0.4:
				return true
		return false

	func get_prompt() -> String:
		if base and base.player != null and is_instance_valid(base.player) and base.player.seated:
			return "[F] Stand up"
		return "Taken" if taken() else "[F] Sit down"

	func interact(_actor: Actor) -> void:
		if base and not taken() and not (base.player != null and base.player.seated):
			base.seat_requested.emit(sit_point(), sit_yaw())


## A console that opens one of the game's screens: what was the menu lives
## here, in the room.
class Station:
	extends Interactable

	var base: HomeBase
	var id := ""
	## Where the station's screen is: centred on it, facing out along its +Z,
	## `HomeBase.SCREEN_SIZE` across. Whoever shows the screen mounts it here.
	var screen: Node3D

	func _init() -> void:
		super()
		# A console you walk up to, not through.
		collision_layer |= Actor.LAYER_WORLD

	func get_prompt() -> String:
		var title: String = base.station_title(id) if base else str(HomeBase.STATIONS[id]["title"])
		if base and base.read_only and not base.guest_may_use(id):
			return "%s (not yours)" % title
		if base and base.read_only:
			return "[F] %s: Pick your own loadout" % HomeBase.STATIONS[id]["title"]
		var prompt: String = HomeBase.STATIONS[id]["prompt"]
		if base:
			for other: String in base.also_shows(id):
				var more: String = HomeBase.STATIONS[other]["prompt"]
				prompt += ", " + more.left(1).to_lower() + more.substr(1)
		return "[F] %s: %s" % [title, prompt]

	func words_above() -> bool:
		return true

	## The cabinet under the screen: the screen has words of its own.
	func prompt_box() -> AABB:
		var box := super()
		if screen != null and is_instance_valid(screen):
			var foot := screen.position.y - HomeBase.SCREEN_SIZE.y * 0.5
			if foot > box.position.y + 0.3:
				box.size.y = minf(box.size.y, foot - box.position.y)
		return box

	func interact(_actor: Actor) -> void:
		if base and (not base.read_only or base.guest_may_use(id)):
			base.station_requested.emit(id)


## The fabricator on the gunsmith bench: the console that crafts gear from
## blueprints (`Hub.STATIONS["craft"]`, DESIGN.md section 10). A station like
## the others, but it stands with the bench, not at a spot of its own.
class CraftConsole:
	extends Station

	func get_prompt() -> String:
		if base and base.read_only:
			return "%s (not yours)" % HomeBase.CRAFT_TITLE
		return "[F] %s: craft from blueprints" % HomeBase.CRAFT_TITLE


## Something to shoot at on the firing range: a plate on a post, one that
## slides across the lane, or a drone circling overhead. It stops shots like a
## wall; `HomeBase` scores the shots that end on it.
class RangeTarget:
	extends StaticBody3D

	var kind := "plate"
	var home := Vector3.ZERO
	var phase := 0.0
	var size := Vector3.ONE
	var centre := Vector3.ZERO
	var plate: MeshInstance3D
	var hits := 0
	## More than 0: a hit drops it, and it stands again after this many seconds.
	var pop_time := 0.0
	var _flash := 0.0
	var _down := 0.0

	func _init() -> void:
		collision_layer = Actor.LAYER_WORLD
		collision_mask = 0

	## Where it should be `time` seconds into the visit.
	func place(time: float) -> void:
		match kind:
			"slider":
				position = home + Vector3(sin(time * 0.9) * 3.0, 0, 0)
			"drone":
				var turn := time * 0.6 + phase
				position = home + Vector3(cos(turn) * 2.8, sin(time * 1.3 + phase) * 0.8, sin(turn) * 3.0)

	## True if a shot that stopped at `point` (global) stopped on this.
	func took(point: Vector3) -> bool:
		if _down > 0.0:
			return false
		var local := to_local(point) - centre
		var half := size * 0.5 + Vector3.ONE * 0.12
		return absf(local.x) <= half.x and absf(local.y) <= half.y and absf(local.z) <= half.z

	func flash() -> void:
		hits += 1
		_flash = 0.15
		if pop_time > 0.0:
			_down = pop_time
			rotation.x = -1.45
			collision_layer = 0
		elif plate:
			plate.scale = Vector3.ONE * 1.12

	func cool(delta: float) -> void:
		if _flash > 0.0:
			_flash -= delta
			if _flash <= 0.0 and plate:
				plate.scale = Vector3.ONE
		if _down > 0.0:
			_down -= delta
			if _down <= 0.0:
				rotation.x = 0.0
				collision_layer = Actor.LAYER_WORLD
			elif _down < 0.2:
				rotation.x = -1.45 * _down / 0.2


## A sealed upgrade: a bulkhead, shutter or post with a panel that names
## what is behind it, what it adds and what it costs. The first use arms it
## and a second within `HomeBase.confirm_time` asks to buy it.
class Bulkhead:
	extends Interactable

	var base: HomeBase
	## The upgrade's id in `BaseUpgrades`.
	var id := ""
	var status: Label3D
	var _armed_until := 0

	func armed() -> bool:
		return Time.get_ticks_msec() < _armed_until

	func get_prompt() -> String:
		var title := BaseUpgrades.title(id)
		if base == null or base.read_only:
			return "%s (sealed)" % title
		var cost := "%s scrip" % HomeBase.commas(BaseUpgrades.price(id))
		var why := base.upgrade_blocked(id)
		if why != "":
			return "%s, %s. %s" % [title, cost, why]
		if armed():
			return "[F] Press again to confirm: %s for %s" % [title, cost]
		return "[F] Buy %s: %s" % [title, cost]

	func interact(_actor: Actor) -> void:
		if base == null or base.read_only or base.upgrade_blocked(id) != "":
			return
		if armed():
			_armed_until = 0
			base.upgrade_requested.emit(id)
		else:
			_armed_until = Time.get_ticks_msec() + int(base.confirm_time * 1000.0)

	## Writes the panel's last line: whether it can be bought, and if not, why.
	func refresh() -> void:
		if status == null:
			return
		if base == null or base.read_only:
			status.text = "Sealed"
			status.modulate = Color(0.7, 0.7, 0.72)
			return
		var why := base.upgrade_blocked(id)
		status.text = "Press %s to buy" % Hud.PhoneScript.key_name("interact") if why == "" else why
		status.modulate = Color(0.5, 1.0, 0.6) if why == "" else Color(1.0, 0.8, 0.4)


## The gun on the gunsmith bench. Using it takes up the bench (`bench_used`).
class Bench:
	extends Interactable

	var base: HomeBase
	var item_id := ""

	func get_prompt() -> String:
		var shown := ItemDB.item_name(item_id)
		if base == null or base.read_only:
			return "%s on the bench" % shown
		return "[F] %s: pick your gun and fit it out" % base.bench_name()

	func interact(_actor: Actor) -> void:
		if base and not base.read_only and not base.bench_open:
			base.use_bench()


## The plan table in the middle of the hub: using it takes it up
## (`plan_used`), like the bench.
class WarTable:
	extends Interactable

	var base: HomeBase

	func get_prompt() -> String:
		if base == null or base.read_only:
			return "War table (not yours)"
		return "[F] War table: pick where the squad goes"

	func interact(_actor: Actor) -> void:
		if base and not base.read_only and not base.war_open:
			base.use_war()


class PlanTable:
	extends Interactable

	var base: HomeBase

	func get_prompt() -> String:
		if base == null or base.read_only:
			return "Plan table (not yours)"
		return "[F] Plan table: lay out your base"

	func interact(_actor: Actor) -> void:
		if base and not base.read_only and not base.plan_open:
			base.use_plan()


## The paint swatch on an armor stand: shows the paint its frame's look is
## worn in, and using it puts on the next paint owned (`paint_requested`),
## round to the frame's own colours. Paints are bought at the Tailor or
## earned (`ArmorPaint`).
class PaintSwatch:
	extends Interactable

	var base: HomeBase
	var look := ""

	func get_prompt() -> String:
		if base == null:
			return "Paint"
		var now := ArmorPaint.paint_name(str(base.paints.get(look, "")))
		if base.read_only:
			return "Paint: %s" % now
		if base.owned_paints().is_empty():
			return "Paint: %s. Armor paints are sold at the Tailor" % now
		return "[F] Paint: %s (next %s)" % [now, ArmorPaint.paint_name(base.next_paint(look))]

	func interact(_actor: Actor) -> void:
		if base and not base.read_only and not base.owned_paints().is_empty():
			base.paint_requested.emit(look, base.next_paint(look))


## The trail swatch on a rig stand: shows the thruster trail every rig burns
## in, and using it puts on the next trail owned (`trail_requested`), round
## to the factory flame. Trails are bought at the Tailor or earned
## (`RigTrail`).
class TrailSwatch:
	extends Interactable

	var base: HomeBase

	func get_prompt() -> String:
		if base == null:
			return "Trail"
		var now := RigTrail.trail_name(base.trail)
		if base.read_only:
			return "Trail: %s" % now
		if base.owned_trails().is_empty():
			return "Trail: %s. Thruster trails are sold at the Tailor" % now
		return "[F] Trail: %s (next %s)" % [now, RigTrail.trail_name(base.next_trail())]

	func interact(_actor: Actor) -> void:
		if base and not base.read_only and not base.owned_trails().is_empty():
			base.trail_requested.emit(base.next_trail())


## The way out.
class Door:
	extends Interactable

	var base: HomeBase

	func get_prompt() -> String:
		# No key: you walk in, though using it takes you too.
		return base.door_text if base else "Leave"

	func interact(_actor: Actor) -> void:
		if base:
			base.leave_requested.emit()


func _ready() -> void:
	# Home plays the plaza's track, like the start screen (view only).
	Sfx.music("plaza")
	rising = Look.enabled and Look.spread_dressing
	if rising:
		# Nothing in it ticks before it all stands.
		set_physics_process(false)
		Look.building(self)
		await _step()
	_apply_shape()
	_display_root.name = "Displays"
	add_child(_display_root)
	_build_wall_mirror()
	await _build_static()
	await _build_upgrades()
	_spawn_player()
	await _step()
	await _rebuild()
	# Your own base: you stand in it wearing your loadout.
	suit_up()
	if rising:
		rising = false
		set_physics_process(true)
		Look.built(self)
		raised.emit()


## True while the base goes up a step a frame, as it does when it enters the
## tree under the lane between worlds (`Look.spread_dressing`): over a second
## of a small computer's work, seen as the lane running on instead of one
## frozen frame. `raised` says it stands. Anywhere else, and for whatever is
## built again later (`show_gear`), it is all built at once.
var rising := false


## Awaited between the pieces of a base being raised: the frames go on
## (`Look.breathe`). Carries straight on in any other.
func _step() -> void:
	if rising:
		await Look.breathe(self)


## Shows this stash and loadout, in a base with these upgrades (ids from
## `BaseUpgrades`) and this plan (`BasePlan`: which room is in which
## socket); leave either out to keep the one it has. Safe to call before the
## base is in the tree.
func show_gear(p_stash: Array, p_loadout: Dictionary, p_upgrades: Variant = null, p_plan: Variant = null) -> void:
	stash = p_stash.duplicate()
	loadout = p_loadout.duplicate()
	var changed := false
	if p_upgrades != null:
		var fresh := BaseUpgrades.clean(p_upgrades)
		if fresh != upgrades:
			upgrades = fresh
			changed = true
	var reshaped := false
	var refinished := false
	if p_plan != null:
		var placed := BasePlan.clean(p_plan)
		if placed != base_plan:
			reshaped = str(placed["shape"]) != hub_shape()
			refinished = str(placed["finishes"][BasePlan.HUB]) != area_finish(BasePlan.HUB)
			base_plan = placed
			changed = true
	if reshaped:
		_apply_shape()
	if changed and is_inside_tree():
		if reshaped or refinished:
			_build_static()
		_build_upgrades()
		_keep_player_inside()
	if is_inside_tree():
		_rebuild()
		# What you equip goes straight on. Deferred: the change may come from
		# the player's own tick (using a display), and the player is replaced.
		if suited and suited_kit != suit_kit():
			suit_up.call_deferred()


## Builds the shell that only the hub's shape changes: the hub itself, the
## corridor, the range and the course behind it and the door out, clearing
## any built for another shape first. The wall mirror stays (it is handed
## the camera that draws it) and only moves.
func _build_static() -> void:
	for node in _static_nodes:
		if is_instance_valid(node):
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.queue_free()
	_static_nodes.clear()
	targets.clear()
	range_board = null
	range_sign = null
	course_board = null
	course_stage = -1
	drills = null
	runs = null
	if spar != null:
		spar.stop()
	spar = null
	door = null
	var before := {}
	for child in get_children():
		before[child] = true
	_finish = area_finish(BasePlan.HUB)
	_build_room()
	await _step()
	_build_range()
	await _step()
	spar = SparRoom.new()
	await spar.setup(self)
	await _step()
	await _build_course()
	await _step()
	_build_door()
	await _merge_static(before)
	await _step()
	for child in get_children():
		if not before.has(child):
			SurfaceDetail.mark(child)
	# What the hub's and the range's metal reflects, a gun in hand included.
	SurfaceDetail.reflect_room(self, Transform3D(Basis.IDENTITY, Vector3(0, room_size.y * 0.5, 0)), room_size + ROOM_REFLECT)
	SurfaceDetail.reflect_room(self, Transform3D(Basis.IDENTITY, Vector3(0, range_size.y * 0.5, -range_from() - range_size.z * 0.5)),
			range_size + ROOM_REFLECT, 1.0, Vector3(0, 0, range_size.z * 0.5 - 6.0))
	for child in get_children():
		if not before.has(child):
			_static_nodes.append(child)
	if wall_mirror != null:
		wall_mirror.position = mirror_at()


## Draws the hub's and the range's still, unnamed pieces (seams, ribs,
## beams, lines) as one mesh a material, whatever was there `before` left
## alone. View only.
func _merge_static(before: Dictionary) -> void:
	if not Look.enabled:
		return
	var shell := Node3D.new()
	shell.name = "ShellPieces"
	_loose = shell
	var moved := 0
	for child in get_children():
		if not before.has(child) and child is MeshInstance3D and str(child.name).begins_with("@"):
			remove_child(child)
			shell.add_child(child)
			moved += 1
			if moved % 10 == 0:
				await _step()
	await _step()
	# Merged before it joins the base: only the few meshes left enter the tree.
	await Look.merge_spread(shell, false, true)
	add_child(shell)


## The shell's pieces while they are merged, out of the tree: a base left
## before it stands takes them along.
var _loose: Node3D


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_loose) and _loose.get_parent() == null:
		_loose.free()


## After the rooms are built again: a player left standing where no room is
## now (a room that moved) is put back in the hub.
func _keep_player_inside() -> void:
	if player != null and is_instance_valid(player) and not inside(to_local(player.global_position)):
		player.global_position = to_global(spawn_point)
		player.velocity = Vector3.ZERO


## Shows the owner's scrip on the price panels.
func set_scrip(amount: int) -> void:
	scrip = amount
	for gate in bulkheads:
		gate.refresh()


## True if the base's owner has this upgrade.
func owns(id: String) -> bool:
	return id in upgrades


## Why the owner cannot buy this upgrade right now, or "" if they can.
func upgrade_blocked(id: String) -> String:
	var why := BaseUpgrades.blocked(upgrades, id)
	if why == "" and scrip < BaseUpgrades.price(id):
		why = "Not enough scrip: you have %s." % commas(scrip)
	return why


## The bulkhead selling this upgrade, or null if it is owned or not on show.
func bulkhead(id: String) -> Bulkhead:
	for gate in bulkheads:
		if gate.id == id:
			return gate
	return null


## True if this station has a console in the room. The mastery bench and the
## records board share another station's console until the ops consoles are
## bought (`MERGED`). The fabricator comes with the bench.
func has_station(id: String) -> bool:
	if id == CRAFT_ID:
		return true
	if not STATIONS.has(id) or owns("ops_consoles"):
		return STATIONS.has(id)
	for shared: Array in MERGED.values():
		if id in shared:
			return false
	return true


## The other stations this station's console shows as well, for now.
func also_shows(id: String) -> Array[String]:
	var out: Array[String] = []
	if id == CRAFT_ID:
		return out
	if MERGED.has(id) and not owns("ops_consoles"):
		for other: String in MERGED[id]:
			out.append(other)
	return out


## The name on a station's console.
func station_title(id: String) -> String:
	var names: Array[String] = [str(STATIONS[id]["title"])]
	for other in also_shows(id):
		names.append(str(STATIONS[other]["title"]).to_lower())
	if names.size() == 1:
		return names[0]
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[-1]


## Where the gunsmith bench stands in the base and which way it faces: at the
## back of the workshop, wherever the workshop stands.
func bench_transform() -> Transform3D:
	var start := range_from()
	if owns("firing_range"):
		return _spot(Vector3(BENCH_RANGE_AT.x, 0.0, -start - firing_line + BENCH_RANGE_AT.y), 0.0)
	return _spot(Vector3(-lane_size.x * 0.5 + 0.42, 0.0, -start - 1.6), PI / 2.0)


## Where the fabricator stands: its spot in the stores, in the stores' style.
func craft_transform() -> Transform3D:
	return room_transform("stores") * style_spot("stores", CRAFT_ID, _spot(CRAFT_AT, CRAFT_YAW))


## A number with thousands separators: 1200 -> "1,200".
static func commas(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if amount < 0 else "") + digits + out


## What you wear in your base: each loadout slot's item, as a deploy would
## take it. An empty slot is bare. Vehicles stay parked, supplies stay on
## the shelf, and a heavy stays on the wall: only what is worn or carried
## in hand. A PvP deploy is what puts the heavy in the chamber.
func suit_kit() -> Array[String]:
	return worn_kit(wear if read_only else loadout)


## What a body wears in a base for this loadout (see `suit_kit`).
static func worn_kit(p_loadout: Dictionary) -> Array[String]:
	var kit: Array[String] = []
	for slot: String in Loadout.SLOTS:
		var id: String = str(p_loadout.get(slot, ""))
		# A heavy stays on the wall until a PvP deploy puts it in the chamber.
		# The base is not a world that carries one.
		if id != "" and slot != "power" and not ItemDB.has_tag(id, "vehicle"):
			kit.append(id)
	return kit


## Puts the loadout on the player where they stand, wearing `suit_kit()`,
## its weapons locked (nobody fights at home, the range aside). The player
## is dressed in place (`Loadout.refit`): only the pieces that changed are
## swapped, so they keep moving and the view never drops a beat. A new actor
## is made only when there is none standing (`player_replaced` says who it
## is). Called whenever the loadout changes, so your own base always shows
## you in what you will deploy with; a base you visit leaves you as you came.
func suit_up() -> void:
	if (read_only and wear.is_empty()) or not is_inside_tree() or (suited and suited_kit == suit_kit()):
		return
	var kit := suit_kit()
	if player != null and is_instance_valid(player) and player.is_inside_tree() and not player.is_dead:
		var first_time := not suited
		Loadout.refit(player, kit)
		# Arriving in the base, never armed until they choose to be (Caleb's
		# call); a later change of loadout leaves the hand as it is.
		if first_time:
			Loadout.arrive_unarmed(player)
		suited_kit = kit
		_suit_locked(player)
		suited = true
		return
	var fresh := _new_player(spawn_point)
	add_child(fresh)
	player = fresh
	# Equipped once it stands in the room: the hand holds weapons in the world.
	suited_kit = kit
	Loadout.equip(fresh, suited_kit)
	# Never armed until they choose to be (Caleb's call), as in every world.
	Loadout.arrive_unarmed(fresh)
	_suit_locked(fresh)
	suited = true
	player_replaced.emit(fresh)


## Locks the suited player's weapons and has the range score their shots.
func _suit_locked(actor: Actor) -> void:
	# Weapons come out anywhere in the base; only the range lets them fire.
	actor.weapons_locked = false
	actor.fire_safe = true
	for weapon in actor.weapons:
		var gun := weapon as Gun
		if gun and not gun.has_meta("range_scored"):
			gun.set_meta("range_scored", true)
			gun.fired.connect(_on_range_shot.bind(gun))


## The watch's squad portal: opens a portal to `destination` (a
## `Portal.from_base()` id) in front of the player, in place of any open
## one. The base is a safe space, so it always may. Returns "" if it opened,
## or why not. Online your squad joins you on the other side; only you are
## in your base.
func open_portal(destination: String) -> String:
	if read_only:
		return "Not your base"
	if player == null or not is_instance_valid(player):
		return "not now"
	if destination not in Portal.from_base():
		return "No portal goes there"
	var why := ready_check()
	if why != "":
		return why
	close_portal()
	portal = Portal.new()
	portal.name = "Portal"
	portal.destination = destination
	add_child(portal)
	portal.transform = war_portal_spot()
	_refresh_briefing()
	return ""


## A portal the owner of this base opened, as their game placed it
## (base-local), so everyone in the base with them can walk through it
## (shared visits). Only to a place a base's portal may go.
func open_shared_portal(destination: String, at: Transform3D) -> bool:
	if destination not in Portal.from_base() or not at.origin.is_finite():
		return false
	close_portal()
	portal = Portal.new()
	portal.name = "Portal"
	portal.destination = destination
	add_child(portal)
	portal.transform = at.orthonormalized()
	return true


func close_portal() -> void:
	if portal != null and is_instance_valid(portal):
		portal.queue_free()
	portal = null


func _tick_portal(delta: float) -> void:
	if portal == null or not is_instance_valid(portal):
		portal = null
		return
	portal.tick(delta)
	if not portal.is_open():
		close_portal()
	elif player != null and is_instance_valid(player) and player not in portal.sent \
			and portal.contains(player.global_position):
		portal.sent.append(player)
		portal_entered.emit(portal.destination)


func _physics_process(delta: float) -> void:
	_tick_portal(delta)
	_tick_door(delta)
	_tick_toy_throws(delta)
	_tick_guests()
	_tick_ready_pads()
	_tick_briefing(delta)
	_range_time += delta
	for target in targets:
		target.place(_range_time)
		target.cool(delta)
	for target in lane_targets:
		target.cool(delta)
	if not suited or player == null or not is_instance_valid(player):
		return
	if drills != null:
		drills.tick(player, delta)
		runs.tick(player, delta)
	_tick_course(delta)
	if spar != null:
		spar.tick(player, delta)
	# Weapons are free only past the firing line, and in the flight hall while
	# its drones are up, and never run dry there. In the sparring room blades
	# are, and no gun comes out.
	var here := to_local(player.global_position)
	var on_range := in_range(here) or (runs != null and runs.guns_free(here))
	player.weapons_locked = false
	player.guns_locked = in_spar_room(here)
	player.blades_only = spar != null and spar.in_bout(player)
	player.fire_safe = not on_range and not player.guns_locked
	if on_range:
		for weapon in player.weapons:
			var gun := weapon as Gun
			if gun and gun.reserve_ammo < gun.full_reserve():
				gun.reserve_ammo = gun.full_reserve()


## A shot from the player's gun: scored if it was fired on the range.
func _on_range_shot(from: Vector3, to: Vector3, gun: Gun) -> void:
	if in_lane(to_local(from)):
		lane_shots += 1
		for target in lane_targets:
			if target.took(to):
				target.flash()
				lane_hits += 1
				target_hit.emit()
				break
		_update_lane_board()
		return
	if in_course(to_local(from)):
		runs.shot(player, to)
		return
	if not in_range(to_local(from)):
		return
	range_shots += 1
	for target in targets:
		if target.took(to):
			target.flash()
			range_hits += 1
			range_last = "%s at %d m" % [gun.display_name, int(round(from.distance_to(to)))]
			target_hit.emit()
			break
	_update_board()


func _update_board() -> void:
	if range_board == null:
		return
	var accuracy := int(round(100.0 * range_hits / range_shots)) if range_shots > 0 else 0
	range_board.text = "SHOTS %d    HITS %d    ACCURACY %d%%" % [range_shots, range_hits, accuracy]
	if range_last != "":
		range_board.text += "\nLast hit: %s" % range_last
	else:
		range_board.text += "\nStep past the line and fire. Nothing here is lost."


func _update_lane_board() -> void:
	if lane_board == null:
		return
	lane_board.text = "HITS %d    SHOTS %d" % [lane_hits, lane_shots]
	var marks := PackedStringArray()
	for metres in lane_plates:
		marks.append(str(int(metres)))
	lane_board.text += "\nPlates at %s m" % ", ".join(marks)


## The station with this id, or null.
func station(id: String) -> Station:
	for found in stations:
		if found.id == id:
			return found
	return null


## The display showing `item_id`, or null.
func display_for(item_id: String) -> Display:
	for display in displays:
		if display.item_id == item_id:
			return display
	return null


## True if `point` (local to the base) is inside the hub or one of the
## spaces off it: a room, the corridor, the firing range, the sparring room
## or the course.
func inside(point: Vector3) -> bool:
	return in_hub(point) or room_at(point) != "" or in_corridor(point) or in_range(point) \
			or in_spar_room(point) or in_course(point)


## True if `point` (local to the base) is on the hub's own floor, whatever
## its shape.
func in_hub(point: Vector3) -> bool:
	var half := room_size * 0.5
	if absf(point.x) >= half.x or absf(point.z) >= half.z:
		return false
	if hub_shape() == "ring":
		# The rotunda's diagonal walls cut its corners.
		return absf(point.x) + absf(point.z) < half.x * sqrt(2.0)
	return true


## The room (`BasePlan.ROOMS` id) whose open space holds `point` (local to the
## base), or "" for none. A room in its small form holds only its front part.
func room_at(point: Vector3) -> String:
	for socket: String in BasePlan.SOCKETS:
		var room: String = base_plan.get(socket, "")
		var local := socket_transform(socket).affine_inverse() * point
		if absf(local.x) <= socket_size.x * 0.5 and local.z <= 0.0 and local.z >= -room_depth(room) \
				and local.y > -1.0 and local.y < socket_size.y + 0.5:
			return room
	return ""


## The room's transform in the base: its origin on the floor in the middle of
## its doorway, local +Z out through the doorway into the hub, its space at
## negative z. "hub" is the base's own space.
func room_transform(room: String) -> Transform3D:
	if room == "hub":
		return Transform3D.IDENTITY
	return socket_transform(BasePlan.socket_of(base_plan, room))


## Where a socket's room stands (see `room_transform`) in the hub as it is
## now.
func socket_transform(socket: String) -> Transform3D:
	return shape_socket(hub_shape(), socket)


## Where a socket's room stands in a hub of `shape` (`BasePlan.SHAPES`). The
## hall and the courtyard: two sockets in each side wall, two in the back wall
## either side of the corridor. The spine: three down each side. The ring: one
## on each of its six side faces, the back face the corridor's and the front
## the way out.
func shape_socket(shape: String, socket: String) -> Transform3D:
	var size: Vector3 = HUB_SIZES.get(shape, HUB_SIZES["hall"])
	if socket == "F1":
		return _lounge_socket(shape, size)
	match shape:
		"ring":
			var bearing: float = RING_BEARINGS.get(socket, 0.0)
			var out := Vector3(sin(bearing), 0, cos(bearing))
			return _spot(out * (size.x * 0.5 + 0.5), bearing + PI)
		"atrium", "hangar":
			var up: float = LOFTS[shape]["up"]
			var side_x := size.x * 0.5 + 0.5
			var pair: float = LOFTS[shape]["pair"]
			var back := corridor.x * 0.5 + 0.25 + socket_size.x * 0.5
			match socket:
				"W1":
					return _spot(Vector3(-side_x, 0, pair), PI / 2.0)
				"E1":
					return _spot(Vector3(side_x, 0, pair), -PI / 2.0)
				"W2":
					return _spot(Vector3(-side_x, up, -pair), PI / 2.0)
				"E2":
					return _spot(Vector3(side_x, up, -pair), -PI / 2.0)
				"N1":
					return _spot(Vector3(-back, 0, -(size.z * 0.5 + 0.5)), 0.0)
				"N2":
					return _spot(Vector3(back, 0, -(size.z * 0.5 + 0.5)), 0.0)
			return Transform3D.IDENTITY
		"cliff":
			# One room off each end, four in a row along the back (into the
			# rock), the seventh off the corridor (`_lounge_socket`).
			var end_x := size.x * 0.5 + 0.5
			var back_z := -(size.z * 0.5 + 0.5)
			var near := corridor.x * 0.5 + 0.25 + socket_size.x * 0.5
			var far := near + socket_size.x + 0.5
			match socket:
				"W1":
					return _spot(Vector3(-end_x, 0, 0), PI / 2.0)
				"E1":
					return _spot(Vector3(end_x, 0, 0), -PI / 2.0)
				"W2":
					return _spot(Vector3(-far, 0, back_z), 0.0)
				"N1":
					return _spot(Vector3(-near, 0, back_z), 0.0)
				"N2":
					return _spot(Vector3(near, 0, back_z), 0.0)
				"E2":
					return _spot(Vector3(far, 0, back_z), 0.0)
			return Transform3D.IDENTITY
		"spine":
			var side_x := size.x * 0.5 + 0.5
			var step := socket_size.x + 1.0
			match socket:
				"N1":
					return _spot(Vector3(-side_x, 0, -step), PI / 2.0)
				"W1":
					return _spot(Vector3(-side_x, 0, 0), PI / 2.0)
				"W2":
					return _spot(Vector3(-side_x, 0, step), PI / 2.0)
				"N2":
					return _spot(Vector3(side_x, 0, -step), -PI / 2.0)
				"E1":
					return _spot(Vector3(side_x, 0, 0), -PI / 2.0)
				"E2":
					return _spot(Vector3(side_x, 0, step), -PI / 2.0)
			return Transform3D.IDENTITY
	var side_x := size.x * 0.5 + 0.5
	var back_z := size.z * 0.5 + 0.5
	var pair := size.z * 0.25
	var back := corridor.x * 0.5 + 0.25 + socket_size.x * 0.5
	match socket:
		"W1":
			return _spot(Vector3(-side_x, 0, -pair), PI / 2.0)
		"W2":
			return _spot(Vector3(-side_x, 0, pair), PI / 2.0)
		"E1":
			return _spot(Vector3(side_x, 0, -pair), -PI / 2.0)
		"E2":
			return _spot(Vector3(side_x, 0, pair), -PI / 2.0)
		"N1":
			return _spot(Vector3(-back, 0, -back_z), 0.0)
		"N2":
			return _spot(Vector3(back, 0, -back_z), 0.0)
	return Transform3D.IDENTITY


## Where the seventh socket, "F1" (the lounge's), stands in a hub of
## `shape` that is `size` big: on the front wall left of the way out in the
## hall and the courtyard, clear of the locker; in the spine and the ring,
## whose front is the way out, off the left of the corridor to the range,
## far enough down it to clear the back rooms.
func _lounge_socket(shape: String, size: Vector3) -> Transform3D:
	match shape:
		"atrium", "hangar":
			# Upstairs, in the middle of the back wall, over the corridor.
			return _spot(Vector3(0, LOFTS[shape]["up"], -(size.z * 0.5 + 0.5)), 0.0)
		"spine", "ring", "cliff":
			var x := -(corridor.x * 0.5 + 0.5)
			return _spot(Vector3(x, 0, -(size.z * 0.5 + CORRIDOR_SOCKET_FROM[shape] + socket_size.x * 0.5)), PI / 2.0)
	var at_x := -(size.x * 0.5 - FRONT_SOCKET_IN)
	return _spot(Vector3(at_x, 0, size.z * 0.5 + 0.5), PI)


## True if the seventh socket stands off the corridor in a hub of `shape`
## (see `_lounge_socket`), not in the hub's own walls.
static func corridor_socket(shape: String) -> bool:
	return shape in CORRIDOR_SOCKET_FROM


## The hub's shape now (`BasePlan.SHAPES`).
func hub_shape() -> String:
	return str(base_plan.get("shape", "hall"))


## A room's style now (`BasePlan.STYLES`).
func room_style(room: String) -> String:
	return str(base_plan.get("styles", {}).get(room, BasePlan.default_style(room)))


## Half the width of the hub's front wall, which holds the way out, the
## locker and the deploy area.
func front_half() -> float:
	if hub_shape() == "ring":
		return room_size.x * 0.5 * tan(PI / 8.0)
	return room_size.x * 0.5


## Where the wall mirror hangs: on the front wall right of the door, in the
## deploy area.
func mirror_at() -> Vector3:
	return Vector3(minf(MIRROR_AT.x, front_half() - 1.6), MIRROR_AT.y, room_size.z * 0.5 - 0.16)


## The deploy area's span along the front wall, as Vector2(from x, to x).
func deploy_span() -> Vector2:
	var to := minf(DEPLOY_TO_X, front_half() - 0.3)
	if LOFTS.has(hub_shape()):
		# Short of the piers under the deck's edge.
		to = minf(to, room_size.x * 0.5 - float(LOFTS[hub_shape()]["deck"]) - 0.6)
	return Vector2(DEPLOY_FROM_X, to)


## Takes up the hub's shape from the plan: its size and where you come in.
func _apply_shape() -> void:
	room_size = HUB_SIZES.get(hub_shape(), HUB_SIZES["hall"])
	spawn_point = Vector3(0.0, 0.1, room_size.z * 0.5 - 4.0)


## True if the room is in its whole form: its upgrade is owned (or it has
## none).
func room_open(room: String) -> bool:
	var opens := str(BasePlan.ROOMS.get(room, {}).get("opens", ""))
	return opens == "" or owns(opens)


## How deep the room is now: all of its socket once opened, else its small
## form.
func room_depth(room: String) -> float:
	return socket_size.z if room_open(room) else small_depth


## True if `point` (local to the base) is in the corridor between the back
## sockets that leads to the range.
func in_corridor(point: Vector3) -> bool:
	return absf(point.x) < corridor.x * 0.5 and point.z <= -room_size.z * 0.5 and point.z > -range_from() \
			and point.y < corridor.y + 1.0


## How far behind the hub's middle the range begins: past the back rooms and
## their back wall (the hall and the courtyard), or a short corridor's
## length behind the hub's back wall (the spine and the ring, whose rooms
## stand clear of it).
func range_from() -> float:
	return shape_range_from(hub_shape())


## True if the corridor to the range needs walls of its own: no back rooms
## stand either side of it.
func _corridor_walled() -> bool:
	return hub_shape() in ["spine", "ring"]


## True if `point` (local to the base) is inside the garage.
func in_garage(point: Vector3) -> bool:
	return room_at(point) == "garage"


## True if `point` (local to the base) is inside the firing range.
func in_range(point: Vector3) -> bool:
	var start := range_from()
	return point.z < -start and point.z > -start - range_size.z and absf(point.x) < range_size.x * 0.5


## True if `point` (local to the base) is inside the starter bunker's test
## lane (never once the firing range is bought: it takes its place).
func in_lane(point: Vector3) -> bool:
	if owns("firing_range"):
		return false
	var start := range_from()
	return point.z < -start and point.z > -start - lane_size.z and absf(point.x) < lane_size.x * 0.5


## The middle of the sparring room's floor (local to the base).
func spar_middle() -> Vector3:
	return Vector3(range_size.x * 0.5 + 0.5 + spar_size.x * 0.5, 0, -range_from() - 0.5 - spar_size.z * 0.5)


## True if `point` (local to the base) is inside the sparring room, its
## doorway included.
func in_spar_room(point: Vector3) -> bool:
	var off := point - spar_middle()
	return off.x >= -spar_size.x * 0.5 - 0.5 and off.x < spar_size.x * 0.5 and absf(off.z) < spar_size.z * 0.5 \
			and off.y > -1.0 and off.y < spar_size.y


## The server's card for the sparring ring in this base.
func take_spar_card(card: Dictionary) -> void:
	spar_card = card
	if spar != null:
		spar.take_card(card)


## The name of someone else who holds a corner of the ring with nobody in
## the other, or "".
func spar_waiting() -> String:
	var card := SparRoom.SparBout.clean(spar_card)
	var held: Array = card["fighters"]
	for i in 2:
		if held[i] != "" and held[i] != my_id and held[1 - i] == "":
			return card["names"][i]
	return ""


## Whether `source` may hurt `target` in a base (`Combat.deal`): only the two
## in a set or a bout in the sparring room. Anyone else, and anyone on the
## range, never; what someone does to themselves (a fall) is as anywhere.
func can_damage(source: Variant, target: Actor) -> bool:
	if not source is Actor or source == target:
		return true
	return spar != null and spar.can_damage(source, target)


## True if `point` (local to the base) is inside the flight course's yard.
func in_course(point: Vector3) -> bool:
	var start := _course_z()
	return point.z < start and point.z > start - course_size.z and absf(point.x) < course_size.x * 0.5


## Where the flight course's yard begins: the range's end wall.
func _course_z() -> float:
	return -range_from() - range_size.z - 0.5


## The course's marks along the yard, as z (local to the base): the start
## line, each tower's centre and the finish line.
func course_marks() -> Dictionary:
	var start := _course_z() - 4.0
	var tower_a := start - 14.0
	var tower_b := tower_a - course_tower.z - course_gap
	return {"start": start, "tower_a": tower_a, "tower_b": tower_b,
			"finish": tower_b - course_tower.z * 0.5 - course_sprint}


## True if `lp` (local) stands on top of the tower centred at z `at`.
func _on_tower(lp: Vector3, at: float) -> bool:
	return absf(lp.x - _tower_x()) < course_tower.x * 0.5 + 0.2 and absf(lp.z - at) < course_tower.z * 0.5 + 0.2 \
			and lp.y > course_tower.y - 0.5 and player.is_on_floor()


func _tower_x() -> float:
	return course_size.x * 0.5 - course_tower.x * 0.5 - 4.0


## Times a run of the flight course: crossing the start line starts it,
## standing on the first tower ends the climb, landing on the second without
## touching the floor ends the gap, and crossing the finish line ends the
## sprint. Going back over the start line or leaving the yard cancels it.
func _tick_course(delta: float) -> void:
	var lp := to_local(player.global_position)
	var marks := course_marks()
	var crossed: bool = _course_prev_z >= marks.start and lp.z < marks.start and in_course(lp)
	_course_prev_z = lp.z
	if drills != null and (drills.running != "" or runs.running != ""):
		# A drill's or a practice run is its own, not the course's.
		if course_stage >= 0:
			_end_course("Run cancelled. Cross the start line to go again.")
		return
	if course_stage < 0:
		if crossed:
			course_stage = 0
			course_time = 0.0
			course_splits.clear()
			course_rig = player.flight.display_name if player.flight.enabled else "On foot"
			_update_course_board()
		return
	course_time += delta
	if not in_course(lp) or lp.z > marks.start:
		_end_course("Run cancelled. Cross the start line to go again.")
		return
	match course_stage:
		0:
			if _on_tower(lp, marks.tower_a):
				_course_split()
		1:
			if _on_tower(lp, marks.tower_b):
				_course_split()
			elif player.is_on_floor() and lp.y < 0.5:
				_end_course("%s fell in the gap. Back to the start line." % course_rig)
		2:
			if lp.z < marks.finish:
				_course_split()
				var total := course_time
				var best: float = course_best.get(course_rig, INF)
				course_best[course_rig] = minf(best, total)
				_end_course("%s: %.1f s   (climb %.1f, gap %.1f, sprint %.1f)%s" % [course_rig, total,
						course_splits[0], course_splits[1] - course_splits[0], course_splits[2] - course_splits[1],
						"   BEST" if total < best else ""])


func _course_split() -> void:
	course_splits.append(course_time)
	course_stage += 1
	_update_course_board()


func _end_course(result: String) -> void:
	course_stage = -1
	course_last = result
	_update_course_board()


func _update_course_board() -> void:
	if course_board == null:
		return
	var lines: Array[String] = ["CLIMB  >  GAP  >  SPRINT"]
	if course_stage >= 0 and course_stage < 3:
		lines.append("%s   %s" % [course_rig, ["climb", "gap", "sprint"][course_stage]])
	else:
		lines.append(course_last if course_last != "" else "Cross the start line with any rig. Nothing here is lost.")
	var bests: Array[String] = []
	for rig: String in course_best:
		bests.append("%s %.1f s" % [rig, course_best[rig]])
	if not bests.is_empty():
		lines.append("Best: " + "   ".join(bests))
	course_board.text = "\n".join(lines)


## True if `point` (local to the base) is inside the armory.
func in_armory(point: Vector3) -> bool:
	return room_at(point) == "armory"


## True if `point` (local to the base) is inside the briefing room.
func in_briefing(point: Vector3) -> bool:
	return room_at(point) == "briefing"


## Where a spot is in the base, and which way it faces: local +Z points out
## toward whoever looks at it. Each display kind has its room
## (`KIND_ROOMS`), and its spot is laid out in that room's space
## (`room_spot`), so it follows the room to whichever socket it stands in.
func spot_transform(kind: String, index: int) -> Transform3D:
	return room_transform(str(KIND_ROOMS.get(kind, "stores"))) * room_spot(kind, index)


## A spot in its room's own space (see `room_transform`: the doorway at z 0,
## the room at negative z, its side walls at x of plus and minus half its
## width). The small form puts what it has on its sealed wall, halfway back.
func room_spot(kind: String, index: int) -> Transform3D:
	var room := str(KIND_ROOMS.get(kind, "stores"))
	return style_room_spot(kind, index, room_style(room), room_open(room))


## A spot in its room's own space as the room would lay it out in `style`,
## whole or in its small form. Each style lays out every spot its room's
## kinds have (`BaseLayout.KINDS`), whole and small.
func style_room_spot(kind: String, index: int, style: String, whole: bool) -> Transform3D:
	var back := -(socket_size.z if whole else small_depth)
	var styled: Variant = _style_spot(kind, index, style, whole, back)
	if styled != null:
		return styled
	var side := socket_size.x * 0.5
	var i := float(index)
	match kind:
		"rack_guns":
			# The back wall: three rows of four, facing the way in. The small
			# form's short rack is one row of four on its sealed wall.
			var col := float(index % 4)
			var row := float(index / 4)
			if not whole:
				return _spot(Vector3(-3.4 + 1.95 * col, 1.95, back + 0.3), 0.0)
			return _spot(Vector3(-3.0 + 2.0 * col, 3.05 - 1.1 * row, back + 0.3), 0.0)
		"heavy_wall":
			# The back half of the left-hand wall, past the sidearms: two by
			# two, low enough to aim at.
			return _spot(Vector3(-side + 0.3, 2.2 - 1.12 * float(index / 2), -6.6 - 1.92 * float(index % 2)), PI / 2.0)
		"rack_sidearms":
			# The left-hand wall going in: two rows of four.
			var col := float(index % 4)
			var row := float(index / 4)
			return _spot(Vector3(-side + 0.3, 2.3 - 0.95 * row, -1.5 - 1.15 * col), PI / 2.0)
		"rack_melee":
			# The right-hand wall going in: one row, standing upright.
			return _spot(Vector3(side - 0.3, 1.3, -1.8 - 1.05 * i), -PI / 2.0)
		"armor_stand":
			# Along the back wall; the small form's one stands left.
			if not whole:
				return _spot(Vector3(-2.6, 0.0, back + 0.9), 0.0)
			# Whole: each on its plinth down the right-hand wall, facing in.
			return _spot(Vector3(side - 1.05, PLINTH_HIGH, -1.4 - 1.2 * i), -PI / 2.0)
		"helmet_shelf":
			# A shelf over the armor stands.
			if not whole:
				return _spot(Vector3(-3.1 + 1.0 * i, HELMET_SHELF_Y, back + 0.3), 0.0)
			# Whole: a cell each in the cubbies on the left-hand wall, the
			# bottom row first, resting on the cell's floor.
			var col := float(index % 3)
			var row := float(index / 3)
			return _spot(CUBBY + Vector3(0.35, CUBBY_BASE + 0.25 + CUBBY_CELL.y * row, CUBBY_CELL.x * (col - 1.0)), PI / 2.0)
		"rig_stand":
			# Down the right-hand wall; the small form's one stands right.
			if not whole:
				return _spot(Vector3(1.2, 0.0, back + 0.9), 0.0)
			# Whole: a lit bay each on the back wall, clear of the armor.
			return _spot(Vector3(-3.4 + 2.0 * i, 0.0, back + 0.9), 0.0)
		"chip_case":
			# Under the glass of the counter in the middle, two across, each
			# facing out to its own side of it so none stands before another.
			var out := -1.0 if index % 2 == 0 else 1.0
			return _spot(CHIP_CASE + Vector3(0.35 * out, CHIP_TOP + 0.34, 1.4 - float(index / 2)), out * PI / 2.0)
		"artifact_case":
			# The chip shelf's far end, past its six spots; the small form's
			# one by the way in.
			if not whole:
				return _spot(Vector3(-side + 0.4, STORAGE_ROWS["chip_case"], -2.2), PI / 2.0)
			# The counter's last row, past the chips.
			var out := -1.0 if index == 0 else 1.0
			return _spot(CHIP_CASE + Vector3(0.35 * out, CHIP_TOP + 0.34, -1.6), out * PI / 2.0)
		"pack_hooks":
			# Hooks on the wall beside the way in, the packs hanging to face
			# into the room: two side by side, a third over them, clear of
			# the wall's pillar. On the right, but on the left in the whole
			# hall, whose armor stands down the right.
			var col := float(index % 2)
			var row := float(index / 2)
			var out := -1.0 if whole and style == "stands" else 1.0
			return _spot(Vector3(out * (side - 0.6 - 0.7 * col - 0.35 * row), 1.45 + 0.95 * row, -0.3), PI)
		"supplies":
			if not whole:
				return _spot(Vector3(-0.95 + 0.95 * i, STORAGE_ROWS[kind], back + 0.45), 0.0)
			# Whole: on the left-hand rack's middle shelves, three bays of
			# it, the lower shelf first, facing into the room.
			return rack_cell(-1.0, index % 3, index / 3)
		"trophy":
			# Whole only: the right-hand rack's middle shelves, all four bays.
			return rack_cell(1.0, index % 4, index / 4)
		"bay":
			# Two by two, parked nose-out toward the way in. Whole, the first
			# stands on the turntable and the second up on the lift.
			var col := float(index % 2)
			var row := float(index / 2)
			var high := 0.0
			if whole:
				high = TURNTABLE_HIGH if index == 0 else (LIFT_BAY_HIGH if index == 1 else 0.0)
			return _spot(Vector3(-2.3 + 4.6 * col, high, -2.6 - 4.3 * row), 0.0)
	return _spot(Vector3(-3.0 + 1.1 * i, 1.1, back + 0.4), 0.0)


## A spot as a style other than its room's free one lays it out, or null to
## use the free style's (`style_room_spot`). Room space: the doorway at z 0,
## the room at negative z back to `back`, its side walls at x of plus and
## minus half its width.
func _style_spot(kind: String, index: int, style: String, whole: bool, back: float) -> Variant:
	var side := socket_size.x * 0.5
	var i := float(index)
	match style:
		"vault":
			match kind:
				"rack_guns":
					# Both faces of the island rack: three across, two high
					# (one across in the small form's short island).
					var face := 1.0 if index < (6 if whole else 2) else -1.0
					var j := index % (6 if whole else 2)
					var col := float(j % 3) if whole else 0.0
					var row := float(j / 3) if whole else float(j)
					var mid := -5.4 if whole else -2.9
					return _spot(Vector3(face * 0.32, 2.5 - 1.05 * row, mid + 2.0 - 2.0 * col if whole else mid), face * PI / 2.0)
				"rack_sidearms":
					var col := float(index % 4)
					var row := float(index / 4)
					if not whole:
						return _spot(Vector3(-1.2 + 2.4 * i, 1.8, back + 0.3), 0.0)
					return _spot(Vector3(-2.7 + 1.8 * col, 2.3 - 0.9 * row, back + 0.3), 0.0)
				"rack_melee":
					# All down the left-hand wall; the small form's one each side.
					if whole:
						return _spot(Vector3(-side + 0.3, 1.3, -2.2 - 1.15 * i), PI / 2.0)
					return _spot(Vector3((-1.0 if index == 0 else 1.0) * (side - 0.3), 1.3, -2.6), PI / 2.0 if index == 0 else -PI / 2.0)
				"heavy_wall":
					# All down the right-hand wall, at chest height.
					return _spot(Vector3(side - 0.3, 1.7, -2.2 - 1.95 * i), -PI / 2.0)
		"gallery":
			match kind:
				"rack_guns":
					# Stood upright in lit cases, six down each side wall; the
					# small form's four stand along its back wall, clear of the
					# price post.
					if not whole:
						return _upright(Vector3(-3.6 + 1.5 * i, 1.55, back + 0.65), 0.0)
					var out := -1.0 if index < 6 else 1.0
					return _upright(Vector3(out * (side - 0.65), 1.55, -1.9 - 1.25 * float(index % 6)), -out * PI / 2.0)
				"rack_sidearms":
					# Lying in the glass-topped table in the middle.
					if not whole:
						return _flat(Vector3(-0.52 + 1.04 * i, 1.16, GALLERY_TABLE_SMALL.y), 0.0)
					return _flat(Vector3(-0.52 + 1.04 * float(index % 2), 1.16, GALLERY_TABLE.y + 1.35 - 0.9 * float(index / 2)), 0.0)
				"rack_melee":
					# Upright across the back wall; the small form's stand either
					# side of the way in, facing into the room.
					if whole:
						return _spot(Vector3(-3.25 + 1.3 * i, 1.3, back + 0.3), 0.0)
					return _spot(Vector3(-2.6 if index == 0 else 2.6, 1.3, -0.45), PI)
				"heavy_wall":
					# Two, one over the other, either side of the way in, facing
					# into the room.
					return _spot(Vector3(-3.4 if index % 2 == 0 else 3.4, 2.2 - 1.12 * float(index / 2), -0.3), PI)
		"showroom":
			if kind == "bay":
				if not whole:
					return _spot(Vector3(-2.2 if index == 0 else 1.2, 0.0, -2.6), 0.0)
				match index:
					0:
						return _spot(Vector3(0, 0, -4.6), 0.0)
					1:
						return _spot(Vector3(-3.4, 0, -4.6), 0.0)
					2:
						return _spot(Vector3(3.4, 0, -4.6), 0.0)
				return _spot(Vector3(0, 0, -8.3), PI / 2.0)
		"lift":
			if kind == "bay":
				# Two lifts, one vehicle parked under and one over each, its nose
				# up to the deck's edge.
				var x := (-2.3 + 4.6 * float(index % 2)) if whole else LIFT_SMALL_X
				var high := index >= 2 if whole else index == 1
				return _spot(Vector3(x, LIFT_HIGH if high else 0.0, (-5.5 if whole else -2.6) + (0.4 if high else 0.0)), 0.0)
		"ring":
			# Whole: the suits and the rigs stand round the walls of a ring,
			# facing its middle, open toward the way in; the helmets lie
			# round a counter in the middle, so all of it is a step away.
			match kind:
				"armor_stand":
					if not whole:
						return _spot(Vector3(0, 0, -2.9), 0.0)
					return _ring_place(index if index < 3 else index + 4)
				"rig_stand":
					if not whole:
						return _spot(Vector3(-3.6, 0, -3.2), PI / 2.0)
					return _ring_place(index + 3)
				"helmet_shelf":
					if not whole:
						return _spot(Vector3(-1.3 + 2.6 * i, 1.35, -2.9), 0.0)
					var angle := TAU * i / 6.0
					return _spot(GEAR_RING + Vector3(sin(angle), 0, cos(angle)) * 1.1 + Vector3(0, GEAR_RING_COUNTER.y + 0.23, 0), angle)
				"chip_case":
					# Two shelves on the left-hand wall by the way in.
					return _spot(Vector3(-side + 0.4, 1.15 + 0.85 * float(index / 3), -0.7 - 0.85 * float(index % 3)), PI / 2.0)
				"artifact_case":
					# On the right-hand wall by the way in; the small form's one
					# on a pedestal.
					if not whole:
						return _spot(Vector3(3.9, 1.29, -2.4), -PI / 2.0)
					return _spot(Vector3(side - 0.45, 1.29, -1.8 - 0.95 * i), -PI / 2.0)
		"lockers":
			match kind:
				"armor_stand":
					if not whole:
						return _spot(Vector3(-side + 0.75, 0, -2.6), PI / 2.0)
					var left := index < 3
					return _spot(Vector3((-1.0 if left else 1.0) * (side - 0.75), 0, -2.4 - 2.2 * float(index % 3)),
							PI / 2.0 if left else -PI / 2.0)
				"helmet_shelf":
					if not whole:
						return _spot(Vector3(-side + 0.55, 2.45, -2.1 - 1.0 * i), PI / 2.0)
					var left := index < 3
					return _spot(Vector3((-1.0 if left else 1.0) * (side - 0.55), 2.45, -2.4 - 2.2 * float(index % 3)),
							PI / 2.0 if left else -PI / 2.0)
				"rig_stand":
					if not whole:
						return _spot(Vector3(side - 0.75, 0, -2.6), -PI / 2.0)
					return _spot(Vector3(-3.0 + 2.0 * i, 0, back + 0.8), 0.0)
				"chip_case":
					var left := index < 3
					return _spot(Vector3(-0.32 if left else 0.32, 1.29, -3.7 - 1.05 * float(index % 3)), -PI / 2.0 if left else PI / 2.0)
				"artifact_case":
					if not whole:
						return _spot(Vector3(0, 1.4, back + 0.4), 0.0)
					# The last place down each side of the chips' case.
					return _spot(Vector3(-0.32 if index == 0 else 0.32, 1.29, -6.85), -PI / 2.0 if index == 0 else PI / 2.0)
		"plinths":
			match kind:
				"trophy":
					var left := index < 4
					return _spot(Vector3((-1.0 if left else 1.0) * 2.4, 1.27, -2.4 - 1.6 * float(index % 4)),
							PI / 2.0 if left else -PI / 2.0)
				"supplies":
					if not whole:
						return _spot(Vector3(-2.2 + 2.2 * i, 1.27, back + 0.8), 0.0)
					# The shelf across the back wall.
					return _spot(Vector3(-2.375 + 0.95 * i, STORAGE_ROWS[kind], back + 0.45), 0.0)
		"cargo":
			match kind:
				"supplies":
					var high := index % 2 == 1
					return _spot(Vector3(-side + 0.75, 1.55 if high else 0.95, -1.4 - (1.4 if whole else 1.2) * i), PI / 2.0)
				"trophy":
					return _spot(Vector3(side - 0.6, 1.05 if index < 4 else 2.25, -2.6 - 1.8 * float(index % 4)), -PI / 2.0)
	return null


## Where the `n`th of the ring gear hall's ten stands is: round `GEAR_RING`
## from the left of its opening to the right, facing the middle.
func _ring_place(n: int) -> Transform3D:
	var angle := deg_to_rad(-73.0 - 23.8 * float(n))
	return _spot(GEAR_RING + Vector3(sin(angle), 0, cos(angle)) * GEAR_RING_OUT, angle + PI)


## A display stood on end: turned a quarter about its facing, so a long gun
## stands upright in a case.
func _upright(at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)) * Basis(Vector3.BACK, PI / 2.0), at)


## A display laid flat, facing up, its top toward the back of the room.
func _flat(at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)) * Basis(Vector3.RIGHT, -PI / 2.0), at)


## A cell of the whole stores' racks (`RACK_LEVELS`): on the left-hand rack
## (`side` -1) or the right (1), `col` bays back from the way in, on the
## `row`th of its two middle shelves, facing into the room. Where something
## on show stands: the default display's tray rests on the shelf.
func rack_cell(side: float, col: int, row: int) -> Transform3D:
	var x := side * (socket_size.x * 0.5 - RACK_DEEP * 0.5)
	var z := RACK_MID_Z + RACK_BAY * (float(RACK_BAYS) * 0.5 - 0.5 - float(col))
	return _spot(Vector3(x, RACK_LEVELS[1 + row] + 0.31, z), -side * PI / 2.0)


## Where a station (`STATIONS`) or the bench stands in its room as the
## room's style puts it: `fallback` (the free style's spot) unless the style
## moves it. Room space, local +Z toward whoever uses it.
func style_spot(room: String, id: String, fallback: Transform3D) -> Transform3D:
	return style_station_spot(room, id, room_style(room), room_open(room), fallback)


## `style_spot` for any style, whole or small.
func style_station_spot(room: String, id: String, style: String, whole: bool, fallback: Transform3D) -> Transform3D:
	var back := -(socket_size.z if whole else small_depth)
	match style:
		"table":
			# The briefing room: the round war table in the middle, the
			# board's curve of screens on the back wall facing the way in.
			match id:
				"table":
					return _spot(WAR_TABLE_AT, 0.0)
				"board":
					return _spot(Vector3(0, BOARD_SCREEN_Y, back + 0.3), 0.0)
		"consoles":
			if not whole:
				return fallback
			# Whole: the trader behind its counter across the back wall, the
			# wardrobe's mirror against its booth on the left, the records'
			# trophy wall further back on the left and mastery's column on
			# the right. Each spot is where you use it from, facing you.
			var wall := socket_size.x * 0.5
			match id:
				"trader":
					return _spot(Vector3(0, 0, back + TRADER_BACK + TRADER_COUNTER.y), 0.0)
				"wardrobe":
					return _spot(Vector3(-wall + WARDROBE_BOOTH.x + 0.05, 0, WARDROBE_Z), PI / 2.0)
				"records":
					return _spot(Vector3(-wall + RECORDS_WALL.y, 0, RECORDS_Z), PI / 2.0)
				"mastery":
					return _spot(MASTERY_COLUMN, -PI / 2.0)
		"theatre":
			# Two rows of seats facing the board, the table at the front
			# under it.
			match id:
				"table":
					return _spot(Vector3(0, 0, back + 1.6), 0.0)
				"board":
					return _spot(Vector3(0, 3.8, back + 0.1), 0.0)
		"pit":
			# The table down in the pit, the board on the left-hand wall.
			match id:
				"table":
					return _spot(Vector3(0.9, 0, -5.2), 0.0)
				"board":
					return _spot(Vector3(-socket_size.x * 0.5 + 0.1, 3.4, -5.2), PI / 2.0)
		"cargo":
			if id == CRAFT_ID:
				# Against the back wall, between the crates and the pallet rack.
				return _spot(Vector3(0, 0, back + 0.45), 0.0)
		"shelves":
			if id == CRAFT_ID and whole:
				# Whole: in front of its booth on the back wall, between the
				# racks, facing the way in.
				return _spot(Vector3(0, 0, back + FAB_BOOTH.y + 0.45), 0.0)
		"war_table":
			var table := Vector3(0, 0, -5.2 if whole else -3.0)
			var at: Vector3 = {"wardrobe": Vector3(-3.85, 0, -2.4), "records": Vector3(-3.85, 0, -8.0),
					"mastery": Vector3(3.85, 0, -8.0), "trader": Vector3(3.85, 0, -2.4)}.get(id, fallback.origin)
			if not whole:
				at = Vector3(-3.9 if id == "wardrobe" else 3.9, 0, -2.3)
			# Backs to the walls, facing the table: you use one from the open
			# floor round it.
			return _spot(at, atan2(table.x - at.x, table.z - at.z))
		"bridge":
			var order := ["wardrobe", "records", "mastery", "trader"]
			if not whole:
				return _spot(Vector3(-1.4 if id == "wardrobe" else 1.4, 0, -3.9), 0.0)
			return _spot(Vector3(-3.3 + 2.2 * float(order.find(id)), 0, -8.3), 0.0)
	return fallback


func _spot(at: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), at)


# --- The room ----------------------------------------------------------------

## The hub in its shape (`hub_shape`): floor, ceiling and walls, with a
## doorway for each socket and the corridor to the range, its lights and
## what the shape has of its own (the courtyard's skylight and planters,
## the spine's runner, the ring's inlay). The rooms in the sockets are built
## with the upgrades (`_build_rooms`).
func _build_room() -> void:
	match hub_shape():
		"ring":
			_build_ring()
		"atrium", "hangar":
			_build_loft()
		_:
			_build_rect()
	_build_corridor()
	_build_deploy_area()
	var ambient := Color(0.62, 0.66, 0.7) if hub_shape() in ["courtyard", "atrium", "hangar", "cliff"] else Color(0.56, 0.6, 0.66)
	Look.interior(self, ambient, 1.6)


## A rectangular hub (the hall, the spine, the courtyard): its side walls
## and back wall cut with a doorway wherever a socket stands against them,
## and the corridor's in the back wall.
func _build_rect() -> void:
	var x := room_size.x
	var y := room_size.y
	var z := room_size.z
	_floor(Vector2(x, z), Vector3.ZERO)
	_ceiling(Vector2(x, z), Vector3.ZERO, y)
	var door := room_door
	var west: Array = []
	var east: Array = []
	var back: Array = [Vector2(0.0, corridor.x)]
	var front: Array = []
	for socket: String in BasePlan.SOCKETS:
		if socket == "F1" and corridor_socket(hub_shape()):
			continue
		var xf := socket_transform(socket)
		var inward := xf.basis.z
		if inward.z < -0.5:
			front.append(Vector2(xf.origin.x, door.x))
		elif inward.x > 0.5:
			west.append(Vector2(xf.origin.z, door.x))
		elif inward.x < -0.5:
			east.append(Vector2(xf.origin.z, door.x))
		else:
			back.append(Vector2(xf.origin.x, door.x))
	_wall_run(Vector3(-(x * 0.5 + 0.25), 0, 0), Vector3(0, 0, 1), z + 1.0, west, door.y, Vector3(1, 0, 0))
	_wall_run(Vector3(x * 0.5 + 0.25, 0, 0), Vector3(0, 0, 1), z + 1.0, east, door.y, Vector3(-1, 0, 0))
	_wall_run(Vector3(0, 0, -z * 0.5 - 0.25), Vector3(1, 0, 0), x, back, door.y, Vector3.BACK)
	# The front wall: the door out stands against it, and the lounge's
	# doorway goes through it left of the door. The cliffside's is glazed
	# either side of the door, over the drop.
	if hub_shape() == "cliff":
		_build_cliff_front()
	else:
		_wall_run(Vector3(0, 0, z * 0.5 + 0.25), Vector3(1, 0, 0), x + 1.0, front, door.y, Vector3.FORWARD, 0.0, front_clear())
	var lamps: Array[Vector3] = []
	match hub_shape():
		"cliff":
			_build_cliff_view()
			for at_x: float in [-16.0, -5.5, 5.5, 16.0]:
				lamps.append(Vector3(at_x, y - 1.3, -2.5))
		"spine":
			_build_spine_runner()
			var at := -z * 0.5 + 4.0
			while at < z * 0.5 - 1.0:
				lamps.append(Vector3(0, y - 1.2, at))
				at += 6.5
		"courtyard":
			_build_courtyard()
			for corner: Vector3 in [Vector3(-9, 0, -8), Vector3(9, 0, -8), Vector3(-9, 0, 8), Vector3(9, 0, 8)]:
				lamps.append(corner + Vector3(0, y - 1.5, 0))
		_:
			lamps.assign([Vector3(-6, 4.8, -4), Vector3(6, 4.8, -4), Vector3(-6, 4.8, 5), Vector3(6, 4.8, 5), Vector3(0, 4.8, 0.5)])
	if Look.enabled:
		for at in lamps:
			var light := Look.lamp(_lit(Color(1.0, 0.93, 0.84)), 4.4, 16.0)
			light.position = at
			add_child(light)


## What stands on the hub's front wall, as `_trim` wants it: the way out
## with its name over it, and the wall mirror.
func front_clear() -> Array[Vector2]:
	return [_span(0.0, 2.8), _span(mirror_at().x, 1.6)]


## The cliffside's glazed front wall: solid in the middle round the way
## out, the locker and the wall mirror (`CLIFF_SOLID`), and glass from a
## low sill to a header either side, over the drop. The glass is solid; its
## mullions are merged under "CliffGlazing".
func _build_cliff_front() -> void:
	var x := room_size.x
	var y := room_size.y
	var face_z := room_size.z * 0.5 + 0.25
	var solid := CLIFF_SOLID
	_wall_run(Vector3((solid.x + solid.y) * 0.5, 0, face_z), Vector3(1, 0, 0), solid.y - solid.x, [], room_door.y, Vector3.FORWARD)
	var frames := Node3D.new()
	frames.name = "CliffGlazing"
	_target().add_child(frames)
	var mullion: Color = _finish_look()["beam"]
	for bay: Vector2 in [Vector2(-x * 0.5 - 0.5, solid.x), Vector2(solid.y, x * 0.5 + 0.5)]:
		var wide := bay.y - bay.x
		var mid := (bay.x + bay.y) * 0.5
		_wall(Vector3(wide, CLIFF_SILL, 0.5), Vector3(mid, CLIFF_SILL * 0.5, face_z), Vector3.FORWARD)
		var head := y - CLIFF_HEAD
		_wall(Vector3(wide, y - head, 0.5), Vector3(mid, (y + head) * 0.5, face_z), Vector3.ZERO)
		var pane := StaticBody3D.new()
		pane.name = "CliffGlass"
		pane.collision_layer = Actor.LAYER_WORLD
		pane.collision_mask = 0
		pane.position = Vector3(mid, (CLIFF_SILL + head) * 0.5, face_z)
		var shape := BoxShape3D.new()
		shape.size = Vector3(wide, head - CLIFF_SILL, 0.1)
		var col := CollisionShape3D.new()
		col.shape = shape
		pane.add_child(col)
		pane.add_child(_glass(Vector3(wide, head - CLIFF_SILL, 0.04), Vector3.ZERO))
		_target().add_child(pane)
		var count := maxi(1, int(round(wide / 2.6)))
		for k in count + 1:
			var at_x := bay.x + wide * k / count
			frames.add_child(_part(Vector3(0.14, head - CLIFF_SILL, 0.24), Vector3(at_x, (CLIFF_SILL + head) * 0.5, face_z), mullion))
		frames.add_child(_part(Vector3(wide, 0.1, 0.24), Vector3(mid, CLIFF_SILL + 0.05, face_z), mullion))
		frames.add_child(_part(Vector3(wide, 0.03, 0.05), Vector3(mid, CLIFF_SILL - 0.02, face_z - 0.27), _finish_look()["accent"], true))
	if Look.enabled:
		Look.merge_pieces(frames)


## What the cliffside's glass looks out on, view only and built only where
## `Look` is on: the rock the gallery is cut into (`cliff_rock`), a landing
## deck out over the drop off the left glass with a gunship on it
## (`cliff_deck`, `hangar_gunship`), and the valley beyond, one painted
## panorama on a far quad (`assets/shaders/cliff_view.gdshader`), never a
## world.
func _build_cliff_view() -> void:
	if not Look.enabled:
		return
	_kit_piece("cliff_rock", Transform3D.IDENTITY, null)
	_kit_piece("cliff_deck", _spot(CLIFF_DECK_AT, 0.0), null)
	_kit_piece("hangar_gunship", _spot(CLIFF_DECK_AT + Vector3(0, 0, 6.5), -PI * 0.75), null)
	var view := MeshInstance3D.new()
	view.name = "ValleyView"
	var quad := QuadMesh.new()
	quad.size = Vector2(1400.0, 520.0)
	view.mesh = quad
	var shader := ShaderMaterial.new()
	shader.shader = load("res://assets/shaders/cliff_view.gdshader")
	view.material_override = shader
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = Vector3(0, -60.0, 420.0)
	view.rotation.y = PI
	add_child(view)
	# Low evening light in through the glass.
	for at_x: float in [-15.0, 17.0]:
		var spill := Look.lamp(Color(1.0, 0.72, 0.48), 2.0, 12.0)
		spill.position = Vector3(at_x, 3.0, room_size.z * 0.5 - 1.5)
		add_child(spill)


## The spine's floor runner: a dark band down the middle of the gallery with
## a lit edge either side, and ribs arching over it.
func _build_spine_runner() -> void:
	var z := room_size.z
	var y := room_size.y
	add_child(_part(Vector3(2.4, 0.012, z - 1.0), Vector3(0, 0.006, 0), Color(0.16, 0.17, 0.19)))
	for side: float in [-1.0, 1.0]:
		add_child(_part(Vector3(0.05, 0.016, z - 1.0), Vector3(side * 1.2, 0.008, 0), Color(0.45, 0.9, 1.0), true))
	var at := -z * 0.5 + 2.75
	while at < z * 0.5 - 1.0:
		add_child(_part(Vector3(room_size.x, 0.35, 0.3), Vector3(0, y - 0.45, at), Color(0.2, 0.21, 0.23)))
		at += 5.25


## The courtyard's middle: a skylight over the table, four planters with a
## tree in each and a lit ring set in the floor round the table.
func _build_courtyard() -> void:
	var y := room_size.y
	var sky := 12.0
	var frame := Color(0.2, 0.21, 0.23)
	var light_panel := _part(Vector3(sky, 0.04, sky), Vector3(0, y - 0.3, 0), Color(0.75, 0.88, 1.0), true)
	light_panel.name = "Skylight"
	add_child(light_panel)
	for i in 5:
		var at := -sky * 0.5 + sky * 0.25 * i
		add_child(_part(Vector3(0.18, 0.3, sky + 0.2), Vector3(at, y - 0.4, 0), frame))
		add_child(_part(Vector3(sky + 0.2, 0.3, 0.18), Vector3(0, y - 0.4, at), frame))
	var soil := Color(0.16, 0.12, 0.09)
	var leaf := Color(0.22, 0.42, 0.2)
	for corner: Vector2 in [Vector2(-7.5, -6.5), Vector2(7.5, -6.5), Vector2(-7.5, 6.5), Vector2(7.5, 6.5)]:
		var at := Vector3(corner.x, 0, corner.y)
		var planter := _box(Vector3(2.4, 0.7, 2.4), at + Vector3(0, 0.35, 0), _shell("seal"))
		planter.name = "Planter"
		add_child(_part(Vector3(2.2, 0.05, 2.2), at + Vector3(0, 0.71, 0), soil))
		add_child(_part(Vector3(2.44, 0.04, 2.44), at + Vector3(0, 0.6, 0), Color(0.45, 0.9, 1.0), true))
		add_child(_part(Vector3(0.22, 2.2, 0.22), at + Vector3(0, 1.8, 0), Color(0.3, 0.22, 0.15)))
		for layer in 3:
			var wide := 1.9 - 0.45 * layer
			add_child(_part(Vector3(wide, 0.6, wide), at + Vector3(0, 2.6 + 0.55 * layer, 0), leaf.lightened(0.08 * layer)))
	var ring := MeshInstance3D.new()
	ring.name = "FloorRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 3.4
	torus.outer_radius = 3.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.9, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.9, 1.0)
	torus.material = mat
	ring.mesh = torus
	ring.scale = Vector3(1, 0.1, 1)
	ring.position = Vector3(0, 0.0, 0)
	add_child(ring)
	if Look.enabled:
		var sun := Look.lamp(_lit(Color(0.85, 0.92, 1.0)), 4.0, 14.0)
		sun.position = Vector3(0, y - 1.0, 0)
		add_child(sun)


## A two-floor hub (`LOFTS`: the atrium, the hangar). Its side and back
## walls are built in two bands, the ground floor's with the lower sockets'
## doorways and the upper's with the upper sockets' (`LOFT_UPPER`), over a
## U-shaped deck along them; the front wall stands whole to the roof. A
## stair climbs each side just inside the deck to its back run. Its solid
## parts are plain boxes and ramps; where `Look` is on, its stairs, piers
## and the shape's own big pieces are the Blender kit's (`Look.base_kit`),
## and its small pieces are merged under "LoftPieces". What the shape has
## of its own: the atrium's skylight (`_atrium_middle`), the hangar's
## arched roof, door and gunship (`_hangar_middle`).
func _build_loft() -> void:
	var shape := hub_shape()
	var loft: Dictionary = LOFTS[shape]
	var x := room_size.x
	var y := room_size.y
	var z := room_size.z
	var up: float = loft["up"]
	var door := room_door
	_floor(Vector2(x, z), Vector3.ZERO)
	if shape == "hangar":
		# The arch is its ceiling: only a plain slab over it, to stop a flier.
		_box(Vector3(x, 0.5, z), Vector3(0, y + 0.25, 0), _shell("ceiling"))
	else:
		_ceiling(Vector2(x, z), Vector3.ZERO, y)
	var lower := {"west": [], "east": [], "back": [Vector2(0.0, corridor.x)]}
	var upper := {"west": [], "east": [], "back": []}
	for socket: String in BasePlan.SOCKETS:
		var xf := socket_transform(socket)
		var inward := xf.basis.z
		var band: Dictionary = upper if xf.origin.y > 1.0 else lower
		if inward.x > 0.5:
			band["west"].append(Vector2(xf.origin.z, door.x))
		elif inward.x < -0.5:
			band["east"].append(Vector2(xf.origin.z, door.x))
		else:
			band["back"].append(Vector2(xf.origin.x, door.x))
	for level: Array in [[lower, 0.0, up], [upper, up, y - up]]:
		var gaps: Dictionary = level[0]
		var at_y: float = level[1]
		var tall: float = level[2]
		_wall_run(Vector3(-(x * 0.5 + 0.25), at_y, 0), Vector3(0, 0, 1), z + 1.0, gaps["west"], door.y, Vector3(1, 0, 0), tall)
		_wall_run(Vector3(x * 0.5 + 0.25, at_y, 0), Vector3(0, 0, 1), z + 1.0, gaps["east"], door.y, Vector3(-1, 0, 0), tall)
		_wall_run(Vector3(0, at_y, -z * 0.5 - 0.25), Vector3(1, 0, 0), x, gaps["back"], door.y, Vector3.BACK, tall)
	_wall_run(Vector3(0, 0, z * 0.5 + 0.25), Vector3(1, 0, 0), x + 1.0, [], door.y, Vector3.FORWARD)
	var pieces := Node3D.new()
	pieces.name = "LoftPieces"
	_target().add_child(pieces)
	var steel: Color = _finish_look()["beam"]
	var accent: Color = _finish_look()["accent"]
	var b: float = loft["deck"]
	var inner := Vector2(x * 0.5 - b, z * 0.5 - b)
	# The deck: a run down each side and one across the back, its top at
	# `up`, its inner edge faced with a lit strip.
	for side: float in [-1.0, 1.0]:
		var run := _box(Vector3(b, 0.5, z), Vector3(side * (x * 0.5 - b * 0.5), up - 0.25, 0), _shell("floor"))
		run.name = "Deck%s" % ("East" if side > 0.0 else "West")
		pieces.add_child(_part(Vector3(0.08, 0.5, z - b), Vector3(side * inner.x, up - 0.25, b * 0.5), steel))
		pieces.add_child(_part(Vector3(0.1, 0.05, z - b), Vector3(side * inner.x, up - 0.52, b * 0.5), accent, true))
	var back_run := _box(Vector3(x - 2.0 * b, 0.5, b), Vector3(0, up - 0.25, -z * 0.5 + b * 0.5), _shell("floor"))
	back_run.name = "DeckBack"
	pieces.add_child(_part(Vector3(x - 2.0 * b, 0.5, 0.08), Vector3(0, up - 0.25, -inner.y), steel))
	pieces.add_child(_part(Vector3(x - 2.0 * b, 0.05, 0.1), Vector3(0, up - 0.52, -inner.y), accent, true))
	# The stairs: a ramp each side from the floor up to the back run, inside
	# the side run, railed both sides.
	var wide: float = loft["stair_wide"]
	var stair_x: float = loft["stair_x"]
	var foot := Vector2(loft["stair_from"], 0.0)
	var head := Vector2(-inner.y, up)
	var slope := Vector3(0, head.y - foot.y, head.x - foot.x)
	for side: float in [-1.0, 1.0]:
		var mid_x := side * (stair_x + wide * 0.5)
		var ramp := _ramp(Vector3(mid_x, 0, foot.x), slope, wide)
		ramp.name = "Stair%s" % ("East" if side > 0.0 else "West")
		for edge: float in [-1.0, 1.0]:
			var rail_x := mid_x + edge * (wide * 0.5 - 0.04)
			_rail(Vector3(rail_x, 0, foot.x + 0.3), Vector3(rail_x, up, head.x), pieces)
		_kit_piece("%s_stair" % shape, _spot(Vector3(mid_x, 0, foot.x), 0.0), ramp)
	# Rails round the deck's inner edge, open where the stairs come up.
	for side: float in [-1.0, 1.0]:
		_rail(Vector3(side * inner.x, up, z * 0.5 - 0.3), Vector3(side * inner.x, up, -inner.y), pieces)
		_rail(Vector3(side * inner.x, up, -inner.y), Vector3(side * (stair_x + wide), up, -inner.y), pieces)
		_rail(Vector3(side * stair_x, up, -inner.y), Vector3(0, up, -inner.y), pieces)
	# Piers under the deck's inner edge, about every ten metres down each
	# side, at its back corners and either side of the corridor.
	var pier_at: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var at_z := z * 0.5 - 4.0
		while at_z > -inner.y + 3.0:
			pier_at.append(Vector3(side * (inner.x + 0.35), 0, at_z))
			at_z -= 10.0
		pier_at.append(Vector3(side * (inner.x + 0.35), 0, -inner.y - 0.35))
		pier_at.append(Vector3(side * 4.0, 0, -inner.y - 0.35))
	for at: Vector3 in pier_at:
		var corner := shape == "atrium" and absf(at.z + inner.y + 0.35) < 0.01 and absf(at.x) > 5.0
		var tall := y if corner else up - 0.5
		var pier := _box(Vector3(0.6, tall, 0.6), at + Vector3(0, tall * 0.5, 0), _shell("seal"))
		pier.name = "Pier"
		_kit_piece("atrium_pier_tall" if corner else "atrium_pier", _spot(at, 0.0), pier)
	add_child(_ring(4.2, Vector3(0, 0.004, 0), accent, 0.05))
	var lamps: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var at_z := z * 0.5 - 7.0
		while at_z > -z * 0.5:
			lamps.append(Vector3(side * (x * 0.5 - b * 0.5), up - 1.0, at_z))
			at_z -= 12.0
	if shape == "hangar":
		lamps.append_array(_hangar_middle(pieces))
	else:
		lamps.append_array(_atrium_middle(pieces, inner))
	if Look.enabled:
		Look.merge_pieces(pieces)
		for at: Vector3 in lamps:
			var light := Look.lamp(_lit(Color(1.0, 0.9, 0.76)), 3.4 if at.y > up else 2.4, 18.0 if at.y > up else 9.0)
			light.position = at
			add_child(light)


## The atrium's own: a lit skylight panel under a truss over the middle,
## and the piers at the deck's back corners carried on up to it. Gives its
## high lamps.
func _atrium_middle(pieces: Node3D, inner: Vector2) -> Array[Vector3]:
	var y := room_size.y
	var sky := 2.0 * minf(inner.x, inner.y) - 2.0
	var panel := _part(Vector3(sky, 0.04, sky), Vector3(0, y - 0.3, 0), Color(0.75, 0.88, 1.0), true)
	panel.name = "Skylight"
	add_child(panel)
	var truss := Node3D.new()
	truss.name = "SkylightTruss"
	truss.position = Vector3(0, y, 0)
	add_child(truss)
	if not _kit_piece("atrium_skylight", Transform3D.IDENTITY, null, truss):
		var frame := Color(0.2, 0.21, 0.23)
		for i in 5:
			var at := -sky * 0.5 + sky * 0.25 * i
			pieces.add_child(_part(Vector3(0.18, 0.3, sky + 0.2), Vector3(at, y - 0.4, 0), frame))
			pieces.add_child(_part(Vector3(sky + 0.2, 0.3, 0.18), Vector3(0, y - 0.4, at), frame))
	var high: Array[Vector3] = [Vector3(0, y - 1.6, 0)]
	for side: float in [-1.0, 1.0]:
		high.append(Vector3(side * (room_size.x * 0.5 - LOFTS["atrium"]["deck"] * 0.5), y - 1.5, 0.0))
	return high


## The hangar's own: an arched roof over the whole hall (springing from the
## side walls, `hangar_roof`), a great shutter over the front wall round
## the way out (`hangar_door`), and a gunship parked on a marked pad in the
## back half (`hangar_gunship`, solid as `HANGAR_SHIP_SOLIDS`), with lanes
## painted down the floor either side. Gives its high lamps, hung from the
## arch down the middle.
func _hangar_middle(pieces: Node3D) -> Array[Vector3]:
	var x := room_size.x
	var y := room_size.y
	var z := room_size.z
	var hazard := Color(0.95, 0.68, 0.12)
	_kit_piece("hangar_roof", Transform3D.IDENTITY, null)
	_kit_piece("hangar_door", _spot(Vector3(0, 0, z * 0.5), 0.0), null)
	# The gunship: solid boxes (its greybox), the model where `Look` is on.
	var ship := StaticBody3D.new()
	ship.name = "Gunship"
	ship.collision_layer = Actor.LAYER_WORLD
	ship.collision_mask = 0
	ship.position = HANGAR_SHIP_AT
	_target().add_child(ship)
	for solid: Array in HANGAR_SHIP_SOLIDS:
		var shape := BoxShape3D.new()
		shape.size = solid[0]
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = solid[1]
		ship.add_child(col)
		var mesh := BoxMesh.new()
		mesh.size = solid[0]
		mesh.material = _shell("seal")
		var hull := MeshInstance3D.new()
		hull.mesh = mesh
		hull.position = solid[1]
		ship.add_child(hull)
	_kit_piece("hangar_gunship", Transform3D.IDENTITY, null, ship)
	if Look.enabled:
		for child in ship.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
	# Its pad: a hazard border round it, and the lanes down the floor.
	var pad := Vector2(11.0, 10.0)
	var pad_at := HANGAR_SHIP_AT + Vector3(0, 0.006, 0)
	for side: float in [-1.0, 1.0]:
		pieces.add_child(_part(Vector3(pad.x, 0.012, 0.25), pad_at + Vector3(0, 0, side * pad.y * 0.5), hazard))
		pieces.add_child(_part(Vector3(0.25, 0.012, pad.y), pad_at + Vector3(side * pad.x * 0.5, 0, 0), hazard))
	for lane_x: float in [-6.5, 6.5]:
		var at_z := z * 0.5 - 6.0
		while at_z > -z * 0.5 + 4.0:
			pieces.add_child(_part(Vector3(0.18, 0.012, 1.6), Vector3(lane_x, 0.006, at_z), hazard))
			at_z -= 3.2
	var high: Array[Vector3] = []
	var at_z := z * 0.5 - 6.0
	while at_z > -z * 0.5 + 2.0:
		high.append(Vector3(0, y - 2.0, at_z))
		at_z -= 11.0
	return high


## A solid ramp `wide` across from `foot` (on the floor, its middle) rising
## by `slope` (y up, z along), 0.3 thick under its walking face.
func _ramp(foot: Vector3, slope: Vector3, wide: float) -> StaticBody3D:
	var length := slope.length()
	var along := slope.normalized()
	var normal := Vector3(1, 0, 0).cross(along).normalized()
	if normal.y < 0.0:
		normal = -normal
	var basis := Basis(Vector3(1, 0, 0), normal, Vector3(1, 0, 0).cross(normal))
	var body := _box(Vector3(wide, 0.3, length), Vector3.ZERO, _shell("seal"))
	body.transform = Transform3D(basis, foot + slope * 0.5 - normal * 0.15)
	return body


## A glass rail with a steel top bar from `a` to `b` (on the floor it
## stands on), 1.05 high, solid, its small parts into `pieces`.
func _rail(a: Vector3, b: Vector3, pieces: Node3D) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.05:
		return
	var along := span / length
	var side := Vector3.UP.cross(along).normalized()
	var up := along.cross(side).normalized()
	if up.y < 0.0:
		up = -up
		side = -side
	var frame := Transform3D(Basis(side, up, along), (a + b) * 0.5)
	var body := StaticBody3D.new()
	body.name = "Rail"
	body.collision_layer = Actor.LAYER_WORLD
	body.collision_mask = 0
	body.transform = frame
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.08, 1.05, length)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0, 0.525, 0)
	body.add_child(col)
	var pane := _glass(Vector3(0.03, 0.9, length), Vector3(0, 0.5, 0))
	body.add_child(pane)
	_target().add_child(body)
	var bar := _part(Vector3(0.07, 0.06, length), Vector3(0, 1.05, 0), _finish_look()["rib"])
	bar.transform = frame * bar.transform
	pieces.add_child(bar)
	var glow := _part(Vector3(0.05, 0.03, length), Vector3(0, 0.06, 0), _finish_look()["accent"], true)
	glow.transform = frame * glow.transform
	pieces.add_child(glow)


## Hangs a piece of the base's Blender kit (`assets/base/<file>.glb`,
## `Look.base_kit`) at `where` under `parent` (the target if null), its
## surfaces in the finish being built in, and hides the greybox it stands
## for. False where `Look` is off or the kit has no such piece.
func _kit_piece(file: String, where: Transform3D, greybox: Node3D, parent: Node3D = null, looks := {}) -> bool:
	if not Look.enabled:
		return false
	var piece := Look.base_kit(file, _kit_surfaces().merged(looks, true))
	if piece == null:
		return false
	if greybox != null:
		# Stands in the greybox's place: under it, so it moves with it.
		piece.transform = greybox.transform.affine_inverse() * where if parent == null else where
		for child in greybox.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
		(parent if parent != null else greybox).add_child(piece)
	else:
		piece.transform = where
		(parent if parent != null else _target()).add_child(piece)
	return true


## The kit's plain lit surface turned down to `share`, for a large lit face,
## which at full strength is a white blot with no shape (`_kit_piece`).
func _soft_glow(share: float) -> Dictionary:
	var glow: Color = _finish_look()["glow"]
	return {"glow": Color(glow.r * share, glow.g * share, glow.b * share)}


## The base kit's surfaces by the names its models give them, in the finish
## being built in.
func _kit_surfaces() -> Dictionary:
	var look := _finish_look()
	return {"wall": _shell("wall"), "floor": _shell("floor"), "seal": _shell("seal"), "ceiling": _shell("ceiling"),
		"beam": look["beam"], "rib": look["rib"], "kick": look["kick"], "glow": look["glow"], "accent": look["accent"],
		"hazard": Color(0.85, 0.62, 0.12), "glass": Color(0.06, 0.08, 0.1), "paint": Color(0.3, 0.34, 0.31),
		"rock": Look.surface("rock", {"tint": Color(0.78, 0.68, 0.6)}), "rock_dark": Look.surface("rock", {"tint": Color(0.5, 0.45, 0.42)}),
		"rubber": Color(0.05, 0.055, 0.06), "warm": Color(1.0, 0.72, 0.4),
		"crate": Color(0.62, 0.38, 0.17), "crate_blue": Color(0.17, 0.29, 0.42), "red": Color(0.58, 0.2, 0.15),
		"wood": _lounge_surface("wood", LOUNGE_WOOD), "leather": _lounge_surface("leather", LOUNGE_LEATHER),
		"bottle": LOUNGE_BOTTLE, "leaf": Color(0.16, 0.32, 0.15)}


## The lounge's wood or leather: its Material Maker surface where that is
## in (`Look.has_surface`), its own colours (no tint, no wall grime, full
## saturation: it is indoors and kept), else plain `color`.
static func _lounge_surface(kind: String, color: Color) -> Variant:
	if Look.enabled and Look.has_surface(kind):
		return Look.surface(kind, {"tint": Color.WHITE, "grime": 0.0, "saturation": 1.0})
	return color


## The ring: an eight-sided rotunda round the plan table. Each face is a
## straight wall in its own frame, a doorway in each socket's face and the
## corridor's in the back one; the front face holds the way out. Its floor
## and ceiling are cut to the eight sides, and a lit inlay rings the table.
func _build_ring() -> void:
	var a := room_size.x * 0.5
	var y := room_size.y
	var face := 2.0 * a * tan(PI / 8.0)
	var corner := a / cos(PI / 8.0)
	var outline := PackedVector2Array()
	for i in 8:
		var angle := PI / 8.0 + PI / 4.0 * i
		outline.append(Vector2(sin(angle), cos(angle)) * corner)
	var slab := StaticBody3D.new()
	slab.name = "RingSlabs"
	slab.collision_layer = Actor.LAYER_WORLD
	slab.collision_mask = 0
	for at_y: float in [-0.25, y + 0.25]:
		var shape := BoxShape3D.new()
		shape.size = Vector3(a * 2.0, 0.5, a * 2.0)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0, at_y, 0)
		slab.add_child(col)
	slab.add_child(_poly_slab(outline, 0.0, true, _shell("floor")))
	slab.add_child(_poly_slab(outline, y, false, _shell("ceiling")))
	add_child(slab)
	for i in 8:
		var bearing := PI / 4.0 * i
		var out := Vector3(sin(bearing), 0, cos(bearing))
		var node := Node3D.new()
		node.name = "RingFace%d" % i
		node.transform = _spot(out * (a + 0.25), bearing + PI)
		add_child(node)
		_into = node
		if i == 0:
			_wall(Vector3(face + 0.45, y, 0.5), Vector3(0, y * 0.5, 0), Vector3.BACK)
		else:
			var gap := corridor.x if i == 4 else room_door.x
			_wall_run(Vector3.ZERO, Vector3(1, 0, 0), face + 0.45, [Vector2(0.0, gap)], room_door.y, Vector3.BACK)
		_into = null
	# Radial beams under the ceiling and a lit ring over the table.
	var beam := Color(0.2, 0.21, 0.23)
	for i in 8:
		var spoke := Node3D.new()
		spoke.rotation.y = PI / 8.0 + PI / 4.0 * i
		spoke.add_child(_part(Vector3(0.2, 0.3, corner - 3.0), Vector3(0, y - 0.15, (corner + 3.0) * 0.5), beam))
		add_child(spoke)
	for radius: float in [3.0, 7.5]:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius - 0.06
		torus.outer_radius = radius + 0.06
		torus.rings = 48
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.9, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.45, 0.9, 1.0)
		torus.material = mat
		ring.mesh = torus
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if radius < 5.0:
			ring.position = Vector3(0, y - 0.35, 0)
		else:
			# The floor inlay: flattened into the floor.
			ring.scale = Vector3(1, 0.1, 1)
		add_child(ring)
	if Look.enabled:
		for i in 6:
			var angle := TAU * i / 6.0
			var light := Look.lamp(_lit(Color(1.0, 0.9, 0.76)), 2.6, 13.0)
			light.position = Vector3(sin(angle) * 6.5, y - 1.4, cos(angle) * 6.5)
			add_child(light)
		var middle := Look.lamp(_lit(Color(0.9, 0.95, 1.0)), 2.4, 10.0)
		middle.position = Vector3(0, y - 1.2, 0)
		add_child(middle)


## A flat polygon (`points` as x, z) at height `y`, facing up or down, for a
## floor or ceiling that is not a rectangle. Only the look: its collision is
## built beside it.
func _poly_slab(points: PackedVector2Array, y: float, up: bool, material: Material) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normal := Vector3.UP if up else Vector3.DOWN
	# Both windings: the one facing away is culled, so whichever way round
	# the points go, the side it faces shows.
	for i in range(1, points.size() - 1):
		for tri: Array in [[points[0], points[i], points[i + 1]], [points[0], points[i + 1], points[i]]]:
			for p: Vector2 in tri:
				tool.set_normal(normal)
				tool.set_uv(p * 0.25)
				tool.add_vertex(Vector3(p.x, y, p.y))
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	mesh.material_override = material
	return mesh


## A straight wall `length` long through `centre` (on the floor) along unit
## axis `along`, 0.5 thick, panelled on its `inward` face, with doorways cut
## through it: each `Vector2(at, width)` along the wall, `high` metres high,
## with the wall carried on over it. `top` cuts it short of the ceiling
## (the atrium's walls are built in two bands, one a floor); `centre.y` is
## where it stands.
func _wall_run(centre: Vector3, along: Vector3, length: float, gaps: Array, high: float, inward: Vector3, top := 0.0, clear: Array[Vector2] = []) -> void:
	var y := top if top > 0.0 else room_size.y
	var cuts: Array = gaps.duplicate()
	cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var from := -length * 0.5
	var thick := Vector3(absf(along.z), 0, absf(along.x)) * 0.5
	for gap: Vector2 in cuts + [Vector2(length * 0.5 + 1.0, 0.0)]:
		var to := minf(gap.x - gap.y * 0.5, length * 0.5)
		if to - from > 0.01:
			var mid := centre + along * ((from + to) * 0.5)
			_wall(along.abs() * (to - from) + thick + Vector3(0, y, 0), mid + Vector3(0, y * 0.5, 0), inward, clear)
		if gap.y > 0.0:
			var over := centre + along * gap.x
			_wall(along.abs() * gap.y + thick + Vector3(0, y - high, 0), over + Vector3(0, (y + high) * 0.5, 0), Vector3.ZERO)
			# A steel frame round the doorway on the hub's side.
			var frame := Color(0.2, 0.21, 0.23)
			var face := over + inward * 0.27
			for end: float in [-1.0, 1.0]:
				_target().add_child(_part(along.abs() * 0.14 + inward.abs() * 0.06 + Vector3(0, high, 0),
						face + along * (end * (gap.y * 0.5 + 0.07)) + Vector3(0, high * 0.5, 0), frame))
			_target().add_child(_part(along.abs() * (gap.y + 0.28) + inward.abs() * 0.06 + Vector3(0, 0.14, 0),
					face + Vector3(0, high + 0.07, 0), frame))
		from = gap.x + gap.y * 0.5


## The corridor from the hub's back wall to the range, between the two back
## sockets: a floor, a low ceiling and a light. Its walls are the back rooms'
## side walls; the range's door closes its far end (`_build_range`).
func _build_corridor() -> void:
	var start := room_size.z * 0.5
	var length := range_from() - start
	var mid := Vector3(0, 0, -start - length * 0.5)
	_floor(Vector2(corridor.x, length), mid)
	# The ceiling starts past the hub's wall, so it never lies along the
	# lintel over the way in (two faces in one plane shimmer).
	_ceiling(Vector2(corridor.x, length - 0.5), mid - Vector3(0, 0, 0.25), corridor.y)
	# Its side walls are the back rooms' walls (panel their faces), or in a
	# hub with no back rooms, walls of its own. The cliffside has both: its
	# back rooms' walls, then walls of its own past them to the range, the
	# seventh socket's doorway in the left one.
	if hub_shape() == "cliff":
		_cliff_corridor_walls(start, length)
		length = 0.0
	for side: float in ([] if length == 0.0 else [-1.0, 1.0]):
		var wall_at := Vector3(side * (corridor.x * 0.5 + 0.125), corridor.y * 0.5, mid.z - 0.25)
		if side < 0.0 and corridor_socket(hub_shape()):
			# The seventh socket's doorway goes through the left wall, which
			# stands as high as the room behind it.
			var gap := socket_transform("F1").origin.z - (mid.z - 0.25)
			_wall_run(Vector3(-(corridor.x * 0.5 + 0.25), 0, mid.z - 0.25), Vector3(0, 0, 1), length - 0.5,
					[Vector2(gap, room_door.x)], room_door.y, Vector3(1, 0, 0))
			continue
		if _corridor_walled():
			_box(Vector3(0.25, corridor.y, length - 0.5), wall_at, _shell("wall"))
		_trim(Vector3(0.25, corridor.y, length - 0.5), wall_at, Vector3(-side, 0, 0))
	if Look.enabled:
		length = range_from() - start
		var lamps := maxi(1, int(length / 7.0))
		for i in lamps:
			var light := Look.lamp(_lit(Color(1.0, 0.94, 0.85)), 2.0, 7.0)
			light.position = Vector3(0, corridor.y - 0.5, -start - length * (float(i) + 0.5) / float(lamps))
			add_child(light)


## The cliffside's corridor walls (see `_build_corridor`): panelling on the
## back rooms' walls alongside them, then walls of its own from behind them
## to the range, the seventh socket's doorway through the left one.
func _cliff_corridor_walls(start: float, length: float) -> void:
	var own_from := start + 0.5 + socket_size.z + 0.5
	var flank := own_from - start
	for side: float in [-1.0, 1.0]:
		_trim(Vector3(0.25, corridor.y, flank - 0.5), Vector3(side * (corridor.x * 0.5 + 0.125), corridor.y * 0.5, -start - flank * 0.5 - 0.25), Vector3(-side, 0, 0))
	var own := range_from() - own_from
	var mid_z := -own_from - own * 0.5
	var gap := socket_transform("F1").origin.z - mid_z
	_wall_run(Vector3(-(corridor.x * 0.5 + 0.25), 0, mid_z), Vector3(0, 0, 1), own,
			[Vector2(gap, room_door.x)], room_door.y, Vector3(1, 0, 0))
	var right := Vector3(corridor.x * 0.5 + 0.125, corridor.y * 0.5, mid_z)
	_box(Vector3(0.25, corridor.y, own), right, _shell("wall"))
	_trim(Vector3(0.25, corridor.y, own), right, Vector3(-1, 0, 0))


## A small name plate over a doorway, on the hub's side: a dark plate with a
## lit edge in `color` along its foot and the name on it. The one sign a room
## has. `where` is the doorway's middle on the floor, local +Z toward the
## reader.
func _name_plate(text: String, where: Transform3D, color: Color, high: float) -> Node3D:
	var plate := Node3D.new()
	plate.name = "Plate_%s" % text.to_pascal_case()
	# `where` is on the wall's far face: the plate stands just off its near one.
	plate.transform = where * Transform3D(Basis.IDENTITY, Vector3(0, high + 0.52, 0.54))
	var width := maxf(1.6, 0.6 + 0.24 * float(text.length()))
	plate.add_child(_part(Vector3(width + 0.06, 0.56, 0.04), Vector3(0, 0, -0.01), Color(0.2, 0.21, 0.23)))
	plate.add_child(_part(Vector3(width, 0.5, 0.05), Vector3.ZERO, Color(0.045, 0.05, 0.058)))
	plate.add_child(_part(Vector3(width, 0.03, 0.055), Vector3(0, -0.235, 0.003), color, true))
	var label := _label(text.to_upper(), color.lightened(0.35), 0.32)
	label.name = "Name"
	label.outline_size = 0
	label.position = Vector3(0, 0.015, 0.03)
	plate.add_child(label)
	return plate


## Builds every room in its socket (`base_plan`), each in its own node in its
## room's space: floor, ceiling and walls to its depth (`room_depth`), a
## sealed wall closing off the rest until its upgrade is owned, its
## furniture, lights and the name plate over its doorway. Called again
## whenever the plan or the upgrades change.
func _build_rooms() -> void:
	for socket: String in BasePlan.SOCKETS:
		await _step()
		var room: String = base_plan[socket]
		var node := Node3D.new()
		node.name = "Room_%s" % socket
		node.transform = socket_transform(socket)
		_keep(node)
		_into = node
		_finish = area_finish(room)
		if BasePlan.held(room):
			# Held back at launch (`LaunchScope`): a sealed panel in the
			# doorway, no room behind it and no plate over it.
			var seal := _box(Vector3(room_door.x + 0.2, room_door.y + 0.1, 0.3),
					Vector3(0, (room_door.y + 0.1) * 0.5, 0.25), _shell("seal"))
			seal.name = "SealedDoor"
			_into = null
			_finish = area_finish(BasePlan.HUB)
			continue
		_build_shell(room)
		await _step()
		match room_style(room):
			"rack":
				_furnish_armory()
			"stands":
				_furnish_gear()
			"shelves":
				_furnish_stores()
			"bays":
				_furnish_garage()
			"consoles":
				_furnish_ops()
			var style:
				_furnish_style(room, style)
		await _step()
		if Look.enabled:
			# The shell's seams, ribs, beams and lines: one draw a material.
			await Look.merge_spread(node, true, true)
		if room == "garage" and room_open(room):
			_stain_garage(node)
		SurfaceDetail.mark(node)
		var inside_size := Vector3(socket_size.x, socket_size.y, room_depth(room))
		SurfaceDetail.reflect_room(node, Transform3D(Basis.IDENTITY, Vector3(0, inside_size.y * 0.5, -inside_size.z * 0.5)),
				inside_size + ROOM_REFLECT)
		_into = null
		_finish = area_finish(BasePlan.HUB)
		var plate_at := socket_transform(socket)
		var plate_high := room_door.y
		if socket == "F1" and corridor_socket(hub_shape()):
			# The corridor's ceiling is no higher than the doorway: the plate
			# goes on the wall beside it.
			plate_at = plate_at * _spot(Vector3(room_door.x * 0.5 + 0.9, 0, 0), 0.0)
			plate_high = 1.6
		_keep(_name_plate(BasePlan.title(room), plate_at, ROOM_COLORS.get(room, Color.WHITE), plate_high))


## How far past a room's inside its reflections reach, so its own walls are
## in them.
const ROOM_REFLECT := Vector3(0.4, 0.4, 0.4)


## The garage's floor as a working garage's: oil beside the lift and by the
## turntable, and tyre marks in from the roll-up door.
func _stain_garage(node: Node3D) -> void:
	SurfaceDetail.stain(node, "oil", Vector3(0.9, 0.0, -3.0), Vector3.UP, Vector2(1.7, 1.7), 0.6, 0.85)
	SurfaceDetail.stain(node, "oil", Vector3(-0.4, 0.0, -2.0), Vector3.UP, Vector2(0.9, 0.9), 2.4, 0.7)
	SurfaceDetail.stain(node, "skid", Vector3(0.1, 0.0, -socket_size.z + 2.4), Vector3.UP, Vector2(1.7, 4.4), 0.08, 0.6)


## A room's shell in its own space, into `_into`: floor and ceiling to its
## depth, side walls, and a back wall (the sealed wall in its small form,
## dark steel with amber stripes), panelled inside, its front face panelled
## either side of the doorway, and two lamps.
func _build_shell(room: String) -> void:
	var w := socket_size.x
	var y := socket_size.y
	var depth := room_depth(room)
	var mid := Vector3(0, 0, -depth * 0.5)
	# The floor runs on under the doorway in the hub's wall.
	_floor(Vector2(w, depth + 0.5), mid + Vector3(0, 0, 0.25))
	_ceiling(Vector2(w, depth), mid, y)
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(0.25, y, depth + 0.5), Vector3(side * (w * 0.5 + 0.125), y * 0.5, mid.z), Vector3(-side, 0, 0),
				wall_clear(room, "left" if side < 0.0 else "right"))
	if room_open(room):
		_wall(Vector3(w, y, 0.5), Vector3(0, y * 0.5, -depth - 0.25), Vector3.BACK, wall_clear(room, "back"))
	else:
		var seal := _box(Vector3(w, y, 0.5), Vector3(0, y * 0.5, -depth - 0.25), _shell("seal"))
		seal.name = "SealedWall"
		_trim(Vector3(w, y, 0.5), Vector3(0, y * 0.5, -depth - 0.25), Vector3.BACK)
		for at_y: float in [0.45, y - 0.75]:
			_target().add_child(_part(Vector3(w - 0.4, 0.12, 0.04), Vector3(0, at_y, -depth + 0.11), Color(1.0, 0.62, 0.22), true))
	# The hub's wall is the room's front: panel it either side of the doorway.
	var piece := (w - room_door.x) * 0.5
	for side: float in [-1.0, 1.0]:
		_trim(Vector3(piece, y, 0.5), Vector3(side * (room_door.x * 0.5 + piece * 0.5), y * 0.5, 0.25), Vector3.FORWARD)
	_cove(room, w, y, depth)
	_door_edge(room)
	if Look.enabled:
		for at_z: float in ([-depth * 0.3, -depth * 0.75] if room_open(room) else [-depth * 0.5]):
			var light := Look.lamp(_lit(Color(1.0, 0.94, 0.86)), room_lamp, 10.0)
			light.position = Vector3(0, y - 1.3, at_z)
			_target().add_child(light)


## How bright a room's two lamps are.
var room_lamp := 4.2


## A thin line of light in the room's colour under the rail at the top of
## its walls, so each room has its own light at a glance.
func _cove(room: String, w: float, y: float, depth: float) -> void:
	var color: Color = (ROOM_COLORS.get(room, Color.WHITE) as Color).darkened(0.25)
	var high := y - 0.4
	for side: float in [-1.0, 1.0]:
		_target().add_child(_part(Vector3(0.03, 0.03, depth), Vector3(side * (w * 0.5 - 0.075), high, -depth * 0.5), color, true))
	_target().add_child(_part(Vector3(w - 0.15, 0.03, 0.03), Vector3(0, high, -depth + 0.075), color, true))
	for side: float in [-1.0, 1.0]:
		var piece := (w - room_door.x) * 0.5
		_target().add_child(_part(Vector3(piece, 0.03, 0.03), Vector3(side * (room_door.x * 0.5 + piece * 0.5), high, -0.075), color, true))


## A room's way in from the hub, in its own space: a dark threshold across
## the floor and a line of light in its colour round the inside of the
## opening.
func _door_edge(room: String) -> void:
	var color: Color = ROOM_COLORS.get(room, Color.WHITE)
	var wide := room_door.x
	var high := room_door.y
	_target().add_child(_part(Vector3(wide, 0.012, 0.56), Vector3(0, 0.008, 0.25), _finish_look()["kick"]))
	for side: float in [-1.0, 1.0]:
		_target().add_child(_part(Vector3(0.02, high, 0.05), Vector3(side * (wide * 0.5 - 0.01), high * 0.5, 0.25), color, true))
	_target().add_child(_part(Vector3(wide, 0.02, 0.05), Vector3(0, high - 0.01, 0.25), color, true))


## The armory's rack (its free style): each weapon on its own pegboard
## panel, a lit sign over each section (`_section_header`), a runner down
## the middle and, whole, the loadout table (`_build_loadout_table`).
func _furnish_armory() -> void:
	var back := -room_depth("armory")
	var whole := room_open("armory")
	# Each gun on its own pegboard panel (`_build_mount`); a sign over each section of the rack, and a runner down the middle.
	for kind: String in BaseLayout.ARMORY:
		_section_header(kind, "rack")
	_runner(Vector3(0, 0, back * 0.5 - 0.1), -back - 1.2)
	if whole:
		_build_loadout_table()


## A section's lit sign over its spots on the wall (`BaseLayout.KINDS`'s
## title), as wide as they run, laid out as `style` lays them out. None for
## a section with no spots.
func _section_header(kind: String, style: String) -> void:
	var count := BaseLayout.spots(kind, upgrades)
	if count <= 0:
		return
	var room := str(KIND_ROOMS[kind])
	var whole := room_open(room)
	var first := style_room_spot(kind, 0, style, whole)
	var facing := first.basis.z
	var along := Vector3.UP.cross(facing).normalized()
	var low := INF
	var high := -INF
	var top := -INF
	var middle := Vector3.ZERO
	for i in count:
		var at := style_room_spot(kind, i, style, whole).origin
		middle += at
		low = minf(low, at.dot(along))
		high = maxf(high, at.dot(along))
		top = maxf(top, at.y)
	middle /= float(count)
	var reach: Vector3 = SECTION_REACH.get(kind, Vector3(1.0, 0.6, 0.3))
	var lift := reach.y
	var wide := high - low + reach.x
	# On the wall behind the spots, in front of its ribs.
	var at := middle - facing * (middle.dot(facing) - first.origin.dot(facing) + reach.z - SIGN_OFF_WALL)
	at.y = top + lift
	var where := Transform3D(Basis(along, Vector3.UP, facing), at)
	var board := Node3D.new()
	board.name = "Header_%s" % kind
	board.transform = where
	_target().add_child(board)
	board.add_child(_part(Vector3(wide, 0.3, 0.06), Vector3(0, 0, 0.03), Color(0.12, 0.12, 0.13)))
	board.add_child(_part(Vector3(wide - 0.04, 0.012, 0.01), Vector3(0, -0.13, 0.065), Color(1.0, 0.72, 0.4), true))
	if Look.enabled:
		var piece := Look.base_kit("room_header", _kit_surfaces())
		if piece != null:
			for child in board.get_children():
				(child as MeshInstance3D).visible = false
			piece.scale = Vector3(wide, 1.0, 1.0)
			board.add_child(piece)
	var title := _label(str(BaseLayout.KINDS[kind]["title"]).to_upper(), Color(1.0, 0.85, 0.65), 0.2)
	title.name = "Title"
	title.outline_size = 0
	title.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	title.position = Vector3(0, -0.005, 0.075)
	board.add_child(title)
	if RACK_BACKS.has(kind):
		# The one dark board the section's weapons hang on, from its sign
		# down past its lowest spot, over the wall's ribs.
		var low_y := INF
		for i in count:
			low_y = minf(low_y, style_room_spot(kind, i, style, whole).origin.y)
		var foot := low_y - float(RACK_BACKS[kind])
		var tall := at.y - 0.15 - foot
		var backing := _part(Vector3(wide, tall, 0.1), where * Vector3(0, -0.15 - tall * 0.5, 0.05 - SIGN_OFF_WALL), Color(0.075, 0.08, 0.088))
		backing.basis = where.basis
		backing.name = "Backing_%s" % kind
		_target().add_child(backing)


## How far under its lowest spot's middle a rack section's board reaches.
const RACK_BACKS := {"rack_guns": 0.66, "heavy_wall": 0.62, "rack_sidearms": 0.46, "rack_melee": 0.96}

## How far a sign hung on a wall stands off it: clear of the ribs.
const SIGN_OFF_WALL := 0.085

## How far a section's sign reaches past its outer spots' middles (one
## display's width), how far over the top spot's middle it hangs, and how
## far the spots stand out from the wall it hangs on.
const SECTION_REACH := {
	"rack_guns": Vector3(1.9, 0.78, 0.3), "heavy_wall": Vector3(1.9, 0.72, 0.3), "rack_sidearms": Vector3(1.1, 0.62, 0.3),
	"rack_melee": Vector3(0.9, 1.95, 0.3), "armor_stand": Vector3(1.1, 2.5, 1.05), "helmet_shelf": Vector3(1.2, 0.95, 0.35),
	"rig_stand": Vector3(1.6, 3.0, 0.9), "supplies": Vector3(1.5, 1.5, 0.45), "trophy": Vector3(1.5, 1.5, 0.45),
}


## The rubber runner down a room's middle, `length` long round `at` on the
## floor, lit along its edges.
func _runner(at: Vector3, length: float) -> void:
	var strip := Node3D.new()
	strip.name = "Runner"
	strip.position = at
	_target().add_child(strip)
	strip.add_child(_part(Vector3(2.0, 0.012, length), Vector3(0, 0.006, 0), Color(0.06, 0.065, 0.07)))
	for side: float in [-1.0, 1.0]:
		strip.add_child(_part(Vector3(0.02, 0.014, length), Vector3(side * 0.93, 0.008, 0), Color(1.0, 0.62, 0.22), true))
	if Look.enabled:
		var piece := Look.base_kit("room_runner", _kit_surfaces())
		if piece != null:
			for child in strip.get_children():
				(child as MeshInstance3D).visible = false
			piece.scale = Vector3(1.0, 1.0, length)
			strip.add_child(piece)


## The armory's loadout table down the middle (`LOADOUT_TABLE`): solid, with
## a dark glass top the guns you have on lie under (`_build_loadout_guns`)
## and a lit sign on the end facing the way in.
func _build_loadout_table() -> void:
	var body := _box(Vector3(1.5, 0.95, 2.8), LOADOUT_TABLE + Vector3(0, 0.475, 0), _shell("seal"))
	body.name = "LoadoutTable"
	_kit_piece("armory_loadout_table", Transform3D(Basis.IDENTITY, LOADOUT_TABLE), null)
	if Look.enabled:
		for child in body.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
	var sign := _label("YOUR LOADOUT", Color(0.5, 1.0, 0.65), 0.11)
	sign.name = "LoadoutSign"
	sign.outline_size = 0
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sign.position = LOADOUT_TABLE + Vector3(0, 0.55, 1.412)
	_target().add_child(sign)


## Furnishes a room in a style other than its free one (`BasePlan.STYLES`),
## into `_into` in the room's own space. The displays stand at the style's
## spots (`_style_spot`); this builds what they stand on and in.
func _furnish_style(room: String, style: String) -> void:
	var whole := room_open(room)
	var back := -room_depth(room)
	var side := socket_size.x * 0.5
	var steel := Color(0.24, 0.25, 0.27)
	var dark := Color(0.13, 0.13, 0.14)
	var cyan := Color(0.45, 0.9, 1.0)
	var warm := Color(1.0, 0.85, 0.6)
	var amber := Color(1.0, 0.62, 0.22)
	match style:
		"den", "bar", "quarters":
			_furnish_lounge(style, whole)
		"vault":
			# The island rack down the middle, and heavy vault pillars just
			# inside the way in.
			var length := 6.4 if whole else 2.8
			var mid := -5.4 if whole else -2.9
			var island := _box(Vector3(0.3, 3.2, length), Vector3(0, 1.6, mid), _shell("seal"))
			island.name = "IslandRack"
			# A line of light along the top of each face.
			for face: float in [-1.0, 1.0]:
				_target().add_child(_part(Vector3(0.02, 0.05, length), Vector3(face * 0.16, 3.17, mid), Color(0.85, 0.92, 1.0), true))
			_target().add_child(_part(Vector3(0.9, 0.12, length + 0.4), Vector3(0, 0.06, mid), dark))
			for face: float in [-1.0, 1.0]:
				_target().add_child(_part(Vector3(0.03, 2.4, length - 0.3), Vector3(face * 0.165, 1.95, mid), dark))
			for x: float in [-1.0, 1.0]:
				_box(Vector3(0.7, socket_size.y, 0.7), Vector3(x * (room_door.x * 0.5 + 0.55), socket_size.y * 0.5, -0.6), _shell("seal"))
				_target().add_child(_part(Vector3(0.04, 2.6, 0.04), Vector3(x * (room_door.x * 0.5 + 0.18), 1.5, -0.27), amber, true))
			if whole:
				for kind: String in ["rack_sidearms", "rack_melee", "heavy_wall"]:
					_section_header(kind, style)
		"gallery":
			# A lit glass case for each long gun's spot, and the sidearms'
			# glass-topped table in the middle.
			for i in BaseLayout.spots("rack_guns", upgrades):
				var xf := style_room_spot("rack_guns", i, style, whole)
				var case := Node3D.new()
				case.name = "Case_%d" % i
				case.transform = _spot(xf.origin * Vector3(1, 0, 1), atan2(xf.basis.z.x, xf.basis.z.z))
				_target().add_child(case)
				var room_node := _into
				_into = case
				_box(Vector3(0.8, 0.5, 0.6), Vector3(0, 0.25, -0.05), _shell("seal"))
				_into = room_node
				case.add_child(_part(Vector3(0.82, 0.03, 0.62), Vector3(0, 0.51, -0.05), cyan, true))
				case.add_child(_glass(Vector3(0.8, 2.2, 0.6), Vector3(0, 1.62, -0.05)))
				case.add_child(_part(Vector3(0.8, 0.08, 0.6), Vector3(0, 2.76, -0.05), dark))
				case.add_child(_part(Vector3(0.6, 0.02, 0.4), Vector3(0, 2.71, -0.05), warm, true))
			var length := GALLERY_TABLE.x if whole else GALLERY_TABLE_SMALL.x
			var mid := GALLERY_TABLE.y if whole else GALLERY_TABLE_SMALL.y
			_box(Vector3(GALLERY_TABLE_WIDE, 0.95, length), Vector3(0, 0.475, mid), _shell("seal"))
			_target().add_child(_glass(Vector3(GALLERY_TABLE_WIDE, 0.04, length), Vector3(0, 1.0, mid)))
			_target().add_child(_part(Vector3(GALLERY_TABLE_WIDE + 0.02, 0.03, length + 0.02), Vector3(0, 0.92, mid), cyan, true))
			if whole:
				_section_header("rack_melee", style)
		"table", "theatre", "pit":
			_furnish_briefing(room, style, whole)
		"showroom":
			# A turntable under the first bay with a lit rim, and a lit
			# band round the walls.
			var bay := style_room_spot("bay", 0, style, whole).origin
			var table := MeshInstance3D.new()
			table.name = "Turntable"
			var disc := CylinderMesh.new()
			disc.top_radius = 1.8 if whole else 1.5
			disc.bottom_radius = disc.top_radius
			disc.height = 0.06
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.12, 0.13, 0.15)
			disc.material = mat
			table.mesh = disc
			table.position = bay + Vector3(0, 0.03, 0)
			_target().add_child(table)
			_target().add_child(_ring(disc.top_radius, bay + Vector3(0, 0.065, 0), cyan, 0.04))
			for x: float in [-1.0, 1.0]:
				_target().add_child(_part(Vector3(0.03, 0.06, room_depth(room) - 0.6), Vector3(x * (side - 0.05), 3.0, back * 0.5), cyan, true))
		"lift":
			# A lift over each pair of bays: four posts and a platform.
			for x: float in ([-2.3, 2.3] if whole else [LIFT_SMALL_X]):
				var at := Vector3(x, 0, -5.5 if whole else -2.6)
				var deck := _box(Vector3(2.4, 0.12, 3.8), at + Vector3(0, LIFT_HIGH - 0.06, 0), _shell("seal"))
				deck.name = "LiftDeck"
				for edge: float in [-1.0, 1.0]:
					_target().add_child(_part(Vector3(2.42, 0.05, 0.06), at + Vector3(0, LIFT_HIGH - 0.03, edge * 1.9), amber, true))
					for end: float in [-1.0, 1.0]:
						_box(Vector3(0.16, LIFT_HIGH + 0.4, 0.16), at + Vector3(edge * 1.3, (LIFT_HIGH + 0.4) * 0.5, end * 1.8), _shell("seal"))
		"ring":
			# The lit dais in the middle, the helmets' counter on it (a
			# pedestal each in the small form) and the shelves by the way in.
			var centre := GEAR_RING if whole else Vector3(0, 0, -2.9)
			var radius := 3.0 if whole else 1.9
			var dais := MeshInstance3D.new()
			dais.name = "Dais"
			var disc := CylinderMesh.new()
			disc.top_radius = radius
			disc.bottom_radius = radius
			disc.height = 0.04
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.16, 0.17, 0.19)
			disc.material = mat
			dais.mesh = disc
			dais.position = centre + Vector3(0, 0.02, 0)
			_target().add_child(dais)
			_target().add_child(_ring(radius, centre + Vector3(0, 0.045, 0), cyan, 0.04))
			if whole:
				var counter := StaticBody3D.new()
				counter.name = "HelmetCounter"
				counter.collision_layer = Actor.LAYER_WORLD
				counter.collision_mask = 0
				counter.position = centre
				var round_shape := CylinderShape3D.new()
				round_shape.radius = GEAR_RING_COUNTER.x
				round_shape.height = GEAR_RING_COUNTER.y
				var round_col := CollisionShape3D.new()
				round_col.shape = round_shape
				round_col.position = Vector3(0, GEAR_RING_COUNTER.y * 0.5, 0)
				counter.add_child(round_col)
				counter.add_child(_cylinder(GEAR_RING_COUNTER.x, GEAR_RING_COUNTER.y, Vector3(0, GEAR_RING_COUNTER.y * 0.5, 0), steel))
				counter.add_child(_ring(GEAR_RING_COUNTER.x, Vector3(0, GEAR_RING_COUNTER.y - 0.04, 0), cyan, 0.02))
				_target().add_child(counter)
			else:
				for i in BaseLayout.spots("helmet_shelf", upgrades):
					var at := style_room_spot("helmet_shelf", i, style, whole).origin
					_box(Vector3(0.36, 1.1, 0.36), Vector3(at.x, 0.55, at.z), _shell("seal"))
					_target().add_child(_part(Vector3(0.38, 0.03, 0.38), Vector3(at.x, 1.08, at.z), cyan, true))
			for i in BaseLayout.spots("artifact_case", upgrades):
				var at := style_room_spot("artifact_case", i, style, whole).origin
				_box(Vector3(0.5, 0.95, 0.5), Vector3(at.x, 0.475, at.z), _shell("seal"))
				_target().add_child(_part(Vector3(0.52, 0.03, 0.52), Vector3(at.x, 0.92, at.z), amber, true))
			if whole:
				for i: int in [1, 4]:
					_shelf(style_room_spot("chip_case", i, style, whole).origin, 2.5, true)
		"lockers":
			# An open locker round each suit (its helmet on the shelf over
			# it), alcoves for the rigs and the chips' case down the middle.
			for i in BaseLayout.spots("armor_stand", upgrades):
				var xf := style_room_spot("armor_stand", i, style, whole)
				var locker := Node3D.new()
				locker.name = "Locker_%d" % i
				locker.transform = xf
				# The small form's one is wide enough for two helmets.
				var wide := 1.4 if whole else 2.1
				locker.add_child(_part(Vector3(wide, 3.0, 0.05), Vector3(0, 1.5, -0.7), Color(0.18, 0.19, 0.21)))
				for x: float in [-wide * 0.5, wide * 0.5]:
					locker.add_child(_part(Vector3(0.05, 3.0, 0.9), Vector3(x, 1.5, -0.3), steel))
				locker.add_child(_part(Vector3(wide, 0.05, 0.9), Vector3(0, 2.2, -0.3), steel))
				locker.add_child(_part(Vector3(wide, 0.03, 0.04), Vector3(0, 2.23, 0.14), cyan, true))
				locker.add_child(_part(Vector3(wide, 0.08, 0.9), Vector3(0, 3.0, -0.3), dark))
				_target().add_child(locker)
			if whole:
				for i in BaseLayout.spots("rig_stand", upgrades):
					var at := style_room_spot("rig_stand", i, style, whole).origin
					_target().add_child(_part(Vector3(1.7, 3.0, 0.04), Vector3(at.x, 1.5, back + 0.08), Color(0.18, 0.19, 0.21)))
					_target().add_child(_part(Vector3(1.6, 0.04, 0.04), Vector3(at.x, 2.9, back + 0.12), warm, true))
				_box(Vector3(1.0, 0.95, 4.6), Vector3(0, 0.475, -5.3), _shell("seal"))
				_target().add_child(_glass(Vector3(0.9, 0.5, 4.4), Vector3(0, 1.21, -5.3)))
				_target().add_child(_part(Vector3(1.02, 0.03, 4.62), Vector3(0, 0.92, -5.3), cyan, true))
			else:
				_shelf(Vector3(0, 1.4, back + 0.45), 1.2, false)
		"war_table":
			# The map table in the middle: a dark top with a lit map on it.
			var at := Vector3(0, 0, -5.2) if whole else Vector3(0, 0, -3.0)
			var size := Vector2(3.0, 2.6) if whole else Vector2(1.8, 1.4)
			_box(Vector3(size.x, 0.9, size.y), at + Vector3(0, 0.45, 0), _shell("seal"))
			_target().add_child(_part(Vector3(size.x - 0.2, 0.02, size.y - 0.2), at + Vector3(0, 0.91, 0), Color(0.05, 0.12, 0.16), true))
			for k in 5:
				var x := -size.x * 0.4 + size.x * 0.2 * k
				_target().add_child(_part(Vector3(0.02, 0.025, size.y - 0.3), at + Vector3(x, 0.92, 0), Color(0.4, 0.85, 1.0), true))
			for k in 4:
				var z := -size.y * 0.35 + size.y * 0.233 * k
				_target().add_child(_part(Vector3(size.x - 0.3, 0.025, 0.02), at + Vector3(0, 0.92, z), Color(0.4, 0.85, 1.0), true))
			_target().add_child(_part(Vector3(0.16, 0.03, 0.16), at + Vector3(size.x * 0.15, 0.94, -size.y * 0.1), amber, true))
			if Look.enabled:
				var glow := Look.lamp(Color(0.5, 0.85, 1.0), 1.4, 4.0)
				glow.position = at + Vector3(0, 1.6, 0)
				_target().add_child(glow)
		"bridge":
			# A wide screen over the consoles, a step the consoles stand on
			# and the commander's chair.
			var wide := side * 2.0 - 1.0 if whole else 4.6
			_target().add_child(_part(Vector3(wide + 0.2, 2.1, 0.06), Vector3(0, 3.6, back + 0.08), dark))
			_target().add_child(_part(Vector3(wide, 1.9, 0.02), Vector3(0, 3.6, back + 0.12), Color(0.04, 0.1, 0.16), true))
			for k in 6:
				_target().add_child(_part(Vector3(wide * (0.3 + 0.1 * (k % 3)), 0.02, 0.01), Vector3(-wide * 0.1 * (k % 2), 3.0 + 0.22 * k, back + 0.135), Color(0.4, 0.85, 1.0), true))
			_target().add_child(_part(Vector3(wide + 0.4, 0.02, 2.0), Vector3(0, 0.01, back + 1.4), Color(0.16, 0.17, 0.19)))
			_target().add_child(_part(Vector3(wide + 0.4, 0.025, 0.05), Vector3(0, 0.012, back + 2.4), cyan, true))
			var chair := Vector3(0, 0, -4.4 if whole else -1.6)
			_box(Vector3(0.7, 0.5, 0.7), chair + Vector3(0, 0.25, 0), _shell("seal"))
			_target().add_child(_part(Vector3(0.7, 0.9, 0.12), chair + Vector3(0, 0.95, 0.32), dark))
			_target().add_child(_part(Vector3(0.72, 0.03, 0.13), chair + Vector3(0, 1.4, 0.32), amber, true))
		"plinths":
			# A lit plinth for each trophy (each supply in the small form)
			# down a lit aisle.
			var kind := "trophy" if whole else "supplies"
			for i in BaseLayout.spots(kind, upgrades):
				var at := style_room_spot(kind, i, style, whole).origin
				_box(Vector3(0.6, 0.95, 0.6), Vector3(at.x, 0.475, at.z), _shell("seal"))
				_target().add_child(_part(Vector3(0.62, 0.03, 0.62), Vector3(at.x, 0.92, at.z), warm, true))
			_target().add_child(_part(Vector3(1.2, 0.012, room_depth(room) - 0.8), Vector3(0, 0.006, back * 0.5), Color(0.16, 0.17, 0.19)))
			for x: float in [-0.6, 0.6]:
				_target().add_child(_part(Vector3(0.04, 0.016, room_depth(room) - 0.8), Vector3(x, 0.008, back * 0.5), cyan, true))
			if whole:
				_shelf(Vector3(0, STORAGE_ROWS["supplies"], back + 0.45), 6.2, false)
		"cargo":
			# A crate stack under each supply, and a pallet rack for the
			# trophies along the right-hand wall.
			for i in BaseLayout.spots("supplies", upgrades):
				var at := style_room_spot("supplies", i, style, whole).origin
				var high := at.y - 0.3
				var crate := _box(Vector3(1.1, high, 1.1), Vector3(at.x - 0.15, high * 0.5, at.z), _shell("seal"))
				crate.name = "Crate"
				_target().add_child(_part(Vector3(1.12, 0.06, 1.12), Vector3(at.x - 0.15, high - 0.25, at.z), amber.darkened(0.3)))
			if whole:
				for level: float in [0.75, 1.95]:
					_target().add_child(_part(Vector3(0.7, 0.06, 7.6), Vector3(side - 0.45, level, -5.3), steel))
					_target().add_child(_part(Vector3(0.02, 0.02, 7.6), Vector3(side - 0.79, level + 0.03, -5.3), cyan, true))
				for z: float in [-1.5, -3.5, -5.3, -7.1, -9.1]:
					_box(Vector3(0.1, 3.0, 0.1), Vector3(side - 0.12, 1.5, z), _shell("seal"))
					_box(Vector3(0.1, 3.0, 0.1), Vector3(side - 0.78, 1.5, z), _shell("seal"))


# --- The briefing room (DESIGN.md "Home base", the Ready Room) ---------------
# Where a squad gathers to plan a trip: the war table, with everyone in the
# base over it as a hologram (their kit and whether they stand on a ready
# pad) under where the open portal leads, and the world board on the wall,
# a column for each world saying how it is doing (`world_status`, what the
# server last told this game; nothing offline). Only a view: nothing here
# changes a result, and the portal is still opened from the watch. Plain
# Label3D text, changed only when it changes (`_tick_briefing`).

## How often the briefing room's text is looked at again, in seconds.
const BRIEFING_EVERY := 0.5
## The war table's top: its size and height.
const WAR_TABLE_SIZE := Vector2(3.0, 2.0)
const WAR_TABLE_TOP := 0.95
## The world board's size on its wall, and the most columns across it.
const BOARD_SIZE := Vector2(8.6, 3.6)
const BOARD_COLUMNS := 4
## Each world's news as the server last told this game (`NetSession.world_status`,
## shared, so it stays current): world id -> its `Raid.status()`. Empty offline.
var world_status := {}
## The war table's hologram: the line over it. Who is ready shows on the
## ready pads before it.
var briefing_header: Label3D
## The world board: world id -> its column.
var board_cells := {}
## The curved board's status bars (the free style), world id -> its bar,
## lit by how hot that world's war is.
var board_bars := {}
var _briefing_wait := 0.0


## The briefing room in `style`: the war table, the world board and what the
## style adds (rows of seats, or the pit and its rail), into `_into`.
func _furnish_briefing(room: String, style: String, whole: bool) -> void:
	var steel := Color(0.24, 0.25, 0.27)
	var dark := Color(0.13, 0.13, 0.14)
	var cyan := Color(0.45, 0.9, 1.0)
	var amber := Color(1.0, 0.62, 0.22)
	var side := socket_size.x * 0.5
	var table := style_station_spot(room, "table", style, whole, Transform3D.IDENTITY)
	var board := style_station_spot(room, "board", style, whole, Transform3D.IDENTITY)
	match style:
		"theatre":
			# Two rows of benches across the room either side of an aisle,
			# all facing the board.
			for row in 2:
				var z := -3.2 - 1.6 * row
				for x: float in [-1.0, 1.0]:
					var at := Vector3(x * 2.3, 0.0, z)
					_box(Vector3(3.2, 0.45, 0.55), at + Vector3(0, 0.225, 0), _shell("seal"))
					_target().add_child(_part(Vector3(3.2, 0.5, 0.08), at + Vector3(0, 0.7, 0.26), dark))
					_target().add_child(_part(Vector3(3.22, 0.02, 0.02), at + Vector3(0, 0.46, -0.28), cyan, true))
		"pit":
			# A dark pit plate round the table with lit edges, and a rail
			# round three sides, open toward the way in.
			var at := table.origin
			var half := 2.3
			_target().add_child(_part(Vector3(half * 2.0, 0.012, half * 2.0), at + Vector3(0, 0.006, 0), Color(0.06, 0.06, 0.07)))
			for edge: float in [-1.0, 1.0]:
				_target().add_child(_part(Vector3(half * 2.0 + 0.1, 0.016, 0.1), at + Vector3(0, 0.008, edge * half), amber, true))
				_target().add_child(_part(Vector3(0.1, 0.016, half * 2.0 + 0.1), at + Vector3(edge * half, 0.008, 0), amber, true))
			# The side rails run only the back half, clear of the ready pads
			# before the table.
			for rail: Array in [[Vector3(0, 1.0, -half), Vector3(half * 2.0, 0.06, 0.06)],
					[Vector3(-half, 1.0, -half * 0.5), Vector3(0.06, 0.06, half)], [Vector3(half, 1.0, -half * 0.5), Vector3(0.06, 0.06, half)]]:
				_target().add_child(_part(rail[1], at + rail[0], steel))
			for post: Vector3 in [Vector3(-half, 0, -half), Vector3(half, 0, -half), Vector3(-half, 0, 0), Vector3(half, 0, 0)]:
				_box(Vector3(0.08, 1.0, 0.08), at + post + Vector3(0, 0.5, 0), _shell("seal"))
		"table":
			# Caleb's draft: tiered benches with lit edges down both side
			# walls, and a ring of light in the ceiling over the table.
			for x: float in [-1.0, 1.0]:
				_build_brief_bench(x)
			var ring := Node3D.new()
			ring.name = "HoloRing"
			ring.position = table.origin + Vector3(0, socket_size.y, 0)
			_target().add_child(ring)
			ring.add_child(_cylinder(HOLO_RING_RADIUS - 0.1, 0.05, Vector3(0, -0.04, 0), dark))
			ring.add_child(_ring(HOLO_RING_RADIUS, Vector3(0, -0.06, 0), Color(0.92, 0.95, 1.0), 0.04))
			if _kit_piece("briefing_holo_ring", Transform3D(Basis.IDENTITY, ring.position), null):
				for child in ring.get_children():
					(child as MeshInstance3D).visible = false
	_build_war_table(table, style)
	_build_world_board(board, style == "table")
	_build_ready_pads()
	if Look.enabled:
		var glow := Look.lamp(Color(0.5, 0.85, 1.0), 1.4, 4.0)
		glow.position = table * Vector3(0, 2.0, 0)
		_target().add_child(glow)
	_refresh_briefing()


## The war table at `where` (room space): a dark top with a lit map grid, and
## over it the hologram's line and a card for each of a squad. `small` is the
## theatre's shorter table at the front. In the free style ("table") it is
## round (`WAR_TABLE_RADIUS`) with a wireframe globe over it, and its line
## is a sign on its near edge.
func _build_war_table(where: Transform3D, style: String) -> void:
	var size := war_table_size(style)
	var round_top := war_table_round(style)
	var node := WarTable.new()
	node.name = "WarTable"
	node.base = self
	node.transform = where
	# It stands in the way like the plan table, so it is part of the world too.
	node.collision_layer = Actor.LAYER_WORLD | Actor.LAYER_INTERACT
	node.collision_mask = 0
	_target().add_child(node)
	var map := Color(0.4, 0.85, 1.0)
	briefing_header = _label("", Color(1.0, 0.8, 0.45), 0.18)
	briefing_header.name = "Header"
	briefing_header.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	briefing_header.double_sided = true
	briefing_header.position = Vector3(0, WAR_TABLE_TOP + 1.05, 0)
	node.add_child(briefing_header)
	if round_top:
		var shape := CylinderShape3D.new()
		shape.radius = WAR_TABLE_RADIUS
		shape.height = WAR_TABLE_TOP
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0, WAR_TABLE_TOP * 0.5, 0)
		node.add_child(col)
		var greybox := Node3D.new()
		greybox.name = "Greybox"
		node.add_child(greybox)
		greybox.add_child(_cylinder(0.9, WAR_TABLE_TOP - 0.1, Vector3(0, (WAR_TABLE_TOP - 0.1) * 0.5, 0), Color(0.13, 0.13, 0.14)))
		var top := _cylinder(WAR_TABLE_RADIUS, 0.1, Vector3(0, WAR_TABLE_TOP - 0.05, 0), Color(0.2, 0.21, 0.23))
		greybox.add_child(top)
		greybox.add_child(_ring(WAR_TABLE_RADIUS, Vector3(0, WAR_TABLE_TOP - 0.02, 0), map, 0.025))
		greybox.add_child(_cylinder(0.5, 0.3, Vector3(0, WAR_TABLE_TOP + 0.15, 0), Color(0.45, 0.8, 0.95)))
		for k in 3:
			greybox.add_child(_ring(0.7 * sin(PI * (k + 1) / 4.0), Vector3(0, WAR_TABLE_TOP + 0.95 - 0.7 * cos(PI * (k + 1) / 4.0), 0), map, 0.012))
		if _kit_piece("briefing_war_table", Transform3D.IDENTITY, null, node):
			greybox.visible = false
		# The line: a sign on the near edge, read from the pads.
		briefing_header.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		briefing_header.double_sided = false
		briefing_header.outline_size = 0
		briefing_header.pixel_size = 0.13 / 64.0
		briefing_header.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		briefing_header.position = Vector3(0, WAR_TABLE_TOP + 0.1, WAR_TABLE_RADIUS - 0.18)
		briefing_header.rotation.x = -0.35
		# On dark glass of its own, as big as what it says (`_fit_header`):
		# over the table's lit grid alone it could not be read.
		var glass := Node3D.new()
		glass.name = "HeaderPlate"
		glass.transform = briefing_header.transform
		glass.add_child(_part(Vector3.ONE, Vector3.ZERO, Color(0.02, 0.03, 0.04)))
		glass.add_child(_part(Vector3.ONE, Vector3.ZERO, Color(1.0, 0.72, 0.35), true))
		node.add_child(glass)
		_fit_header()
		return
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x, WAR_TABLE_TOP, size.y)
	box.material = _shell("seal")
	body.mesh = box
	body.position = Vector3(0, WAR_TABLE_TOP * 0.5, 0)
	node.add_child(body)
	_add_collision(node, Vector3(size.x, WAR_TABLE_TOP, size.y), Vector3(0, WAR_TABLE_TOP * 0.5, 0))
	node.add_child(_part(Vector3(size.x - 0.2, 0.02, size.y - 0.2), Vector3(0, WAR_TABLE_TOP + 0.01, 0), Color(0.05, 0.12, 0.16), true))
	for k in 5:
		node.add_child(_part(Vector3(0.02, 0.025, size.y - 0.3), Vector3(-size.x * 0.4 + size.x * 0.2 * k, WAR_TABLE_TOP + 0.02, 0), map, true))
	for k in 3:
		node.add_child(_part(Vector3(size.x - 0.3, 0.025, 0.02), Vector3(0, WAR_TABLE_TOP + 0.02, -size.y * 0.3 + size.y * 0.3 * k), map, true))


## Sizes the round war table's dark plate to its line (`briefing_header`).
func _fit_header() -> void:
	var plate := briefing_header.get_parent().get_node_or_null("HeaderPlate") if briefing_header != null else null
	if plate == null:
		return
	var lines := briefing_header.text.split("\n")
	var longest := 12
	for line in lines:
		longest = maxi(longest, line.length())
	var size := Vector2(0.24 + 0.068 * float(longest), 0.08 + 0.165 * float(lines.size()))
	var back := plate.get_child(0) as Node3D
	back.scale = Vector3(size.x, size.y, 0.02)
	back.position = Vector3(0, size.y * 0.5 - 0.04, -0.02)
	var edge := plate.get_child(1) as Node3D
	edge.scale = Vector3(size.x, 0.014, 0.026)
	edge.position = Vector3(0, -0.04, -0.018)


## The war table's top in `style`: the theatre's is smaller, at the front;
## the free style's round one (`war_table_round`) is as wide as it is deep.
func war_table_size(style: String) -> Vector2:
	if war_table_round(style):
		return Vector2.ONE * WAR_TABLE_RADIUS * 2.0
	return WAR_TABLE_SIZE * (Vector2(0.85, 0.7) if style == "theatre" else Vector2.ONE)


## True where the war table is round: the briefing room's free style.
static func war_table_round(style: String) -> bool:
	return style == "table"


## One of the free style's tiered benches down a side wall (`side` -1 the
## left, 1 the right, `BRIEF_BENCH`): solid, a low seat toward the middle
## and a high one against the wall, each with a lit front edge.
func _build_brief_bench(side: float) -> void:
	var wall := socket_size.x * 0.5
	var deep := BRIEF_BENCH.x
	var bench := Node3D.new()
	bench.name = "Bench_%s" % ("L" if side < 0.0 else "R")
	_target().add_child(bench)
	var cyan := Color(0.45, 0.9, 1.0)
	var seats: Array[StaticBody3D] = []
	for tier in 2:
		var high: float = BRIEF_BENCH.y if tier == 0 else BRIEF_BENCH.z
		var x := side * (wall - deep * (1.5 - float(tier)))
		var seat := _box(Vector3(deep, high, BRIEF_BENCH_RUN), Vector3(x, high * 0.5, BRIEF_BENCH_Z), _shell("seal"))
		seat.name = "BenchTier_%d" % tier
		seats.append(seat)
		bench.add_child(_part(Vector3(0.03, 0.02, BRIEF_BENCH_RUN), Vector3(x - side * (deep * 0.5 + 0.005), high - 0.03, BRIEF_BENCH_Z), cyan, true))
	if _kit_piece("briefing_bench", _spot(Vector3(side * wall, 0, BRIEF_BENCH_Z), -side * PI / 2.0), null, bench):
		for child in bench.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
		for seat in seats:
			for child in seat.get_children():
				if child is MeshInstance3D:
					(child as MeshInstance3D).visible = false


## The world board at `where` (room space, facing the room): a dark lit panel
## with a column for each world a portal from here can reach (`board_worlds`).
## `curved` (the free style): a screen for each world in a curve instead,
## each under its name and a status bar lit by how hot its war is.
func _build_world_board(where: Transform3D, curved := false) -> void:
	var node := Node3D.new()
	node.name = "WorldBoard"
	node.transform = where
	_target().add_child(node)
	board_cells.clear()
	board_bars.clear()
	var ids := board_worlds()
	if curved:
		_build_board_screens(node, ids)
		return
	node.add_child(_part(Vector3(BOARD_SIZE.x + 0.2, BOARD_SIZE.y + 0.2, 0.06), Vector3.ZERO, Color(0.1, 0.1, 0.11)))
	node.add_child(_part(Vector3(BOARD_SIZE.x, BOARD_SIZE.y, 0.02), Vector3(0, 0, 0.035), Color(0.03, 0.08, 0.12), true))
	node.add_child(_part(Vector3(BOARD_SIZE.x, 0.03, 0.02), Vector3(0, BOARD_SIZE.y * 0.5 - 0.42, 0.05), Color(0.4, 0.85, 1.0), true))
	var title := _label("THE WORLDS", Color(0.55, 0.9, 1.0), 0.24)
	title.name = "Title"
	title.outline_size = 0
	title.position = Vector3(0, BOARD_SIZE.y * 0.5 - 0.22, 0.06)
	node.add_child(title)
	if ids.is_empty():
		return
	var columns := mini(ids.size(), BOARD_COLUMNS)
	var rows := ceili(float(ids.size()) / float(columns))
	var cell := Vector2(BOARD_SIZE.x / float(columns), (BOARD_SIZE.y - 0.6) / float(rows))
	for i in ids.size():
		var label := _label("", Color(0.85, 0.92, 1.0), 0.16)
		label.name = "World_%s" % ids[i]
		label.outline_size = 0
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.width = (cell.x - 0.2) / label.pixel_size
		var col := i % columns
		var row := i / columns
		label.position = Vector3(-BOARD_SIZE.x * 0.5 + cell.x * (col + 0.5), BOARD_SIZE.y * 0.5 - 0.6 - cell.y * row, 0.06)
		node.add_child(label)
		board_cells[ids[i]] = label


## Where the curved board's screen for the `index`th of `count` worlds
## stands in the board's space (`BOARD_SCREEN` each, side by side across
## no more than 8.4 m, the ends bent out toward the room by `BOARD_CURVE`),
## facing into the room.
static func board_screen_spot(index: int, count: int) -> Transform3D:
	var step := minf(BOARD_SCREEN.x + 0.1, 8.4 / float(maxi(count, 1)))
	var x := (float(index) - float(count - 1) * 0.5) * step
	return Transform3D(Basis.from_euler(Vector3(0, -atan(2.0 * BOARD_CURVE * x), 0)), Vector3(x, 0, BOARD_CURVE * x * x))


## The curved board's screens, one for each of `ids` (their names and news
## from the worlds themselves, `board_text`), into the board `node`.
func _build_board_screens(node: Node3D, ids: Array[String]) -> void:
	var step := minf(BOARD_SCREEN.x + 0.1, 8.4 / float(maxi(ids.size(), 1)))
	var wide := minf(BOARD_SCREEN.x, step - 0.1)
	var face := Vector2(wide - 0.15, BOARD_SCREEN.y - 0.4)
	for i in ids.size():
		var screen := Node3D.new()
		screen.name = "Screen_%s" % ids[i]
		screen.transform = board_screen_spot(i, ids.size())
		node.add_child(screen)
		var frame := _part(Vector3(wide, BOARD_SCREEN.y, 0.1), Vector3(0, 0, -0.05), Color(0.12, 0.13, 0.14))
		screen.add_child(frame)
		# Solid: the curve's ends stand out from the wall within reach.
		var solid := StaticBody3D.new()
		solid.name = "Solid"
		solid.collision_layer = Actor.LAYER_WORLD
		solid.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = Vector3(wide, BOARD_SCREEN.y, 0.12)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0, 0, -0.05)
		solid.add_child(col)
		screen.add_child(solid)
		screen.add_child(_part(Vector3(face.x, face.y, 0.01), Vector3(0, 0.05, 0.005), Color(0.05, 0.14, 0.2), true))
		var bar := _part(Vector3(face.x - 0.15, 0.06, 0.01), Vector3(0, face.y * 0.5 - 0.05, 0.012), Color(0.4, 1.0, 0.6), true)
		bar.name = "Status"
		screen.add_child(bar)
		board_bars[ids[i]] = bar
		var label := _label("", Color(0.85, 0.92, 1.0), clampf(face.x * 0.088, 0.085, 0.14))
		label.name = "World_%s" % ids[i]
		label.set_meta("narrow", true)
		label.outline_size = 0
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.width = (face.x - 0.2) / label.pixel_size
		label.position = Vector3(0, face.y * 0.5 - 0.18, 0.014)
		screen.add_child(label)
		board_cells[ids[i]] = label
		# The kit's screen, narrowed where there are more worlds than fit.
		if _kit_piece("briefing_screen", Transform3D(Basis.from_scale(Vector3(wide / BOARD_SCREEN.x, 1, 1)), Vector3.ZERO), null, screen):
			frame.visible = false


## The worlds on the board: every world a portal from the base deploys into.
static func board_worlds() -> Array[String]:
	var out: Array[String] = []
	for world in Worlds.raid_worlds():
		out.append(world.id)
	return out


## What the war table's line says: while in use, the place the wheel has
## turned to; else where the open portal leads, or how to open one.
func briefing_header_text() -> String:
	if war_open:
		var places := Portal.from_base()
		var place := places[clampi(war_choice, 0, places.size() - 1)]
		var about := "Out to the plaza"
		var world := Worlds.get_world(place)
		if world != null:
			about = board_text(place, world_status.get(place, {}), not world_status.is_empty()).get_slice("\n", 1)
		elif place != Portal.PLAZA:
			about = "Fight in the arena"
		var why := ready_check()
		return "WHERE TO?\n<  %s  >\n%s\n%s" % [Portal.title_of(place).to_upper(), about,
				"Click to open the portal" if why == "" else why]
	if portal != null and is_instance_valid(portal) and portal.is_open():
		return "PORTAL OPEN\n%s" % Portal.title_of(portal.destination).to_upper()
	var count := ready_count()
	if count[1] > 0 and count[0] >= count[1]:
		return "SQUAD READY\nPick where at this table"
	return "%d OF %d READY\nEveryone onto a ready pad" % [count[0], count[1]]


## What a world's column on the board says: its name, what is at stake there
## and how many it takes, then its news (`status`, one world's
## `Raid.status()`). `online` false says there is no news offline.
static func board_text(world_id: String, status: Dictionary, online: bool) -> String:
	var world := Worlds.get_world(world_id)
	if world == null:
		return world_id
	var stake := "Full loot"
	if world.keep_gear_on_death:
		stake = "You keep your kit"
	elif world.death_drops_scrip:
		stake = "You drop scrip"
	var lines: Array[String] = [world.display_name.to_upper(), "%s  ·  %d max" % [stake, world.max_players]]
	if not online:
		lines.append("No word offline")
	elif status.is_empty():
		lines.append("No news yet")
	else:
		var players := int(status.get("players", 0))
		lines.append("%s  ·  %s" % [str(status.get("level", "Quiet")).to_upper(),
				"1 there now" if players == 1 else "%d there now" % players])
		if int(status.get("bounty", 0)) > 0:
			lines.append("Top bounty %d scrip" % int(status.bounty))
		if str(status.get("event", "")) != "":
			lines.append(str(status.event))
		if str(status.get("storm", "")) != "":
			lines.append(str(status.storm))
	return "\n".join(lines)


## The war table in use (view only until a pick): whether it is, and which
## of `Portal.from_base()` the wheel has turned to.
var war_open := false
var war_choice := 0


## Where the war table stands in the base, and which way it faces.
func war_transform() -> Transform3D:
	return room_transform("briefing") * style_spot("briefing", "table", Transform3D.IDENTITY)


## Where a portal opened at the war table stands: just inside the briefing
## room's way in, clear of the table and the seats in every style, facing
## into the room.
func war_portal_spot() -> Transform3D:
	return room_transform("briefing") * _spot(Vector3(0, 0, -1.2), PI)


## Takes up the war table: starts on where the open portal leads, else the
## first place.
func use_war() -> void:
	if read_only:
		return
	war_open = true
	war_choice = 0
	if portal != null and is_instance_valid(portal):
		war_choice = maxi(0, Portal.from_base().find(portal.destination))
	war_used.emit()
	_refresh_briefing()


## Turns the war table to the next (or last) place, round the list.
func war_scroll(step: int) -> void:
	var count := Portal.from_base().size()
	if not war_open or count == 0:
		return
	war_choice = posmod(war_choice + step, count)
	_refresh_briefing()


## Picks the place the wheel has turned to: asks for the squad portal there.
func war_select() -> void:
	if not war_open:
		return
	var places := Portal.from_base()
	if places.is_empty():
		return
	war_portal_requested.emit(places[clampi(war_choice, 0, places.size() - 1)])


## A right click at the war table: nothing to step back from, so it leaves.
func war_back() -> bool:
	return false


func leave_war() -> void:
	if not war_open:
		return
	war_open = false
	_refresh_briefing()


## Looks at the briefing room's text again every `BRIEFING_EVERY` seconds.
func _tick_briefing(delta: float) -> void:
	_briefing_wait -= delta
	if _briefing_wait > 0.0:
		return
	_briefing_wait = BRIEFING_EVERY
	_refresh_briefing()


## Sets the war table's and the board's text, touching a label only when
## what it says changed.
func _refresh_briefing() -> void:
	if briefing_header != null and is_instance_valid(briefing_header):
		if _set_text(briefing_header, briefing_header_text()):
			_fit_header()
	var online := not world_status.is_empty()
	for id: String in board_cells:
		var cell: Variant = board_cells[id]
		if cell != null and is_instance_valid(cell):
			var entry: Variant = world_status.get(id, {})
			var says := board_text(id, entry if typeof(entry) == TYPE_DICTIONARY else {}, online)
			if (cell as Label3D).has_meta("narrow"):
				# A screen of its own is too narrow for two facts a line.
				says = says.replace("  ·  ", "\n")
			_set_text(cell, says)
			var war := float((entry as Dictionary).get("war", 0.0)) if typeof(entry) == TYPE_DICTIONARY else 0.0
			# Pale while a world is quiet, toward red as its war heats up,
			# the same as the plaza's gate signs.
			(cell as Label3D).modulate = Color(0.8, 0.9, 1.0).lerp(Color(1.0, 0.3, 0.2), clampf(war, 0.0, 1.0))
			var bar: Variant = board_bars.get(id)
			if bar != null and is_instance_valid(bar):
				_tint_bar(bar, war)


## A curved board screen's status bar: green while its world is quiet,
## through amber to red as its war heats up (`war` 0 to 1).
static func _tint_bar(bar: MeshInstance3D, war: float) -> void:
	var heat := clampf(war, 0.0, 1.0)
	var color := Color(0.4, 1.0, 0.6).lerp(Color(1.0, 0.7, 0.25), minf(heat * 2.0, 1.0)).lerp(Color(1.0, 0.3, 0.2), maxf(heat * 2.0 - 1.0, 0.0))
	var mat := (bar.mesh as BoxMesh).material as StandardMaterial3D
	if mat != null and mat.albedo_color != color:
		mat.albedo_color = color
		mat.emission = color


static func _set_text(label: Label3D, text: String) -> bool:
	if label.text == text:
		return false
	label.text = text
	return true


# --- The lounge (DESIGN.md "The lounge") ----------------------------------------
# The one room for living in rather than for gear: wood and fabric under a
# low slatted ceiling and warm lamps, in three styles. Its pieces are plain
# shapes in shared materials, merged one mesh per material where `Look` is
# on (`Look.merge_pieces`), with collision of their own for what you would
# bump into. Nothing in it is a display: it shows nothing from the stash yet.

const LOUNGE_WOOD := Color(0.36, 0.22, 0.13)
const LOUNGE_WARM := Color(1.0, 0.7, 0.42)
const LOUNGE_LEATHER := Color(0.3, 0.16, 0.1)
## The bar's bottles: amber glass, lit softly from within.
const LOUNGE_BOTTLE := Color(0.62, 0.3, 0.1)
## How high the lounge's slatted ceiling hangs; the whole den's hangs
## higher (`DEN_CEILING`), over its tall window.
const LOUNGE_CEILING := 3.9
## The whole den (the lounge's free style, Caleb's draft). An L sofa facing
## the window: its run `DEN_SOFA_RUN` long with its back to the way in, the
## middle of its seat at `DEN_SOFA`, and its leg `DEN_SOFA_LEG` long off
## the run's right end toward the window, its back to the right-hand wall,
## both `DEN_SOFA_DEEP` deep. The low table (`DEN_TABLE`, `DEN_TABLE_SIZE`:
## wide, high, deep) before it on a rug. The bar on the left-hand wall: its
## counter (`DEN_BAR_COUNTER`: deep, high, long) `DEN_BAR_OUT` off the wall
## round `DEN_BAR_Z`, stools `DEN_STOOL_OUT` off the wall at
## `DEN_BAR_STOOLS` along it, and bottle shelves on the wall
## (`DEN_BAR_SHELVES`, each its top). On the right-hand wall the screen
## (`DEN_SCREEN`, its middle `DEN_SCREEN_Y` up, `SCREEN_OFF_WALL` off it)
## at `DEN_SCREEN_Z` and three trophy shelves at `DEN_SHELVES_Z`
## (`DEN_SHELF_LEVELS`). Plants either side of the window (`DEN_PLANTS`),
## which is `DEN_WINDOW` (wide, high, its sill). These follow the Blender
## kit (`tools/blender/base/rooms.py`): change them together.
const DEN_CEILING := 5.3
const DEN_SOFA := Vector3(0.4, 0.0, -4.0)
const DEN_SOFA_RUN := 3.4
const DEN_SOFA_LEG := 3.0
const DEN_SOFA_DEEP := 0.95
const DEN_TABLE := Vector3(0.6, 0.0, -5.7)
const DEN_TABLE_SIZE := Vector3(1.6, 0.4, 0.9)
const DEN_BAR_Z := -5.0
const DEN_BAR_COUNTER := Vector3(0.7, 1.1, 3.6)
const DEN_BAR_OUT := 0.75
const DEN_STOOL_OUT := 1.9
const DEN_BAR_STOOLS: Array[float] = [-1.1, 0.0, 1.1]
const DEN_BAR_SHELVES: Array[float] = [1.6, 2.2]
const DEN_SCREEN := Vector2(2.2, 1.2)
const DEN_SCREEN_Y := 1.8
const DEN_SCREEN_Z := -3.4
const DEN_SHELVES_Z := -7.0
const DEN_SHELF_LEVELS: Array[float] = [1.1, 1.8, 2.5]
const DEN_PLANTS: Array[Vector3] = [Vector3(-3.8, 0.0, -9.15), Vector3(3.8, 0.0, -9.15)]
const DEN_WINDOW := Vector3(8.4, 3.4, 0.9)
## Where someone could sit in the whole den, for sitting down later
## (DESIGN.md "The lounge": sitting comes later): [the middle of the seat's
## top, the way a sitter faces] each, in the room's space. Three places
## along the sofa's run and two down its leg, from the kit's cushions, and
## the bar's stools facing the counter. Nothing uses them yet.
const DEN_SEATS := [
	[DEN_SOFA + Vector3(-0.72, 0.56, -0.125), Vector3(0, 0, -1)],
	[DEN_SOFA + Vector3(0.35, 0.56, -0.125), Vector3(0, 0, -1)],
	[DEN_SOFA + Vector3(1.42, 0.56, -0.125), Vector3(0, 0, -1)],
	[DEN_SOFA + Vector3(2.3, 0.56, -0.94), Vector3(-1, 0, 0)],
	[DEN_SOFA + Vector3(2.3, 0.56, -1.86), Vector3(-1, 0, 0)],
	[Vector3(-4.75 + DEN_STOOL_OUT, 0.84, DEN_BAR_Z + 1.1), Vector3(-1, 0, 0)],
	[Vector3(-4.75 + DEN_STOOL_OUT, 0.84, DEN_BAR_Z), Vector3(-1, 0, 0)],
	[Vector3(-4.75 + DEN_STOOL_OUT, 0.84, DEN_BAR_Z - 1.1), Vector3(-1, 0, 0)],
]
## How far under a seat's top a sitter's body origin goes (the sit pose
## holds the hips just above it).
const SIT_DROP := 0.08

## The lounge's pieces' materials by colour and glow, shared so they merge.
var _lounge_mats := {}
## Where the lounge's pieces go while it is built.
var _lounge_root: Node3D


## Furnishes the lounge in `style`, whole or in its small form, into `_into`.
func _furnish_lounge(style: String, whole: bool) -> void:
	var depth := socket_size.z if whole else small_depth
	_lounge_root = Node3D.new()
	_lounge_root.name = "LoungePieces"
	_target().add_child(_lounge_root)
	_lounge_shell(depth, DEN_CEILING if whole and style == "den" else LOUNGE_CEILING)
	match style:
		"bar":
			_lounge_bar(whole)
		"quarters":
			_lounge_quarters(whole)
		_:
			_lounge_den(whole)
	if Look.enabled:
		Look.merge_pieces(_lounge_root)
	_lounge_root = null


## The warm shell over the room's steel: a plank floor, a slatted ceiling
## `y` up with a lit cove round it, and warm lamps under it. Where the
## planks' Material Maker surface is in (`Look.has_surface`, "wood") the
## floor is one slab of it.
func _lounge_shell(depth: float, y: float) -> void:
	var w := socket_size.x
	var mid := -depth * 0.5
	if Look.enabled and Look.has_surface("wood"):
		_lounge_slab(Vector3(w - 0.05, 0.02, depth - 0.1), Vector3(0, 0.012, mid), _lounge_surface("wood", LOUNGE_WOOD))
	else:
		var planks := int(w / 0.525)
		for i in planks:
			var tone := LOUNGE_WOOD.darkened(0.05 * float(i % 3))
			_piece(Vector3(0.52, 0.02, depth - 0.1), Vector3(-w * 0.5 + 0.26 + i * 0.525, 0.012, mid), tone)
	_piece(Vector3(w - 0.1, 0.06, depth - 0.1), Vector3(0, y + 0.3, mid), Color(0.08, 0.07, 0.06))
	var slats := int((w - 1.2) / 0.56)
	for i in slats:
		_piece(Vector3(0.16, 0.08, depth - 1.2), Vector3(-(slats - 1) * 0.28 + i * 0.56, y, mid), LOUNGE_WOOD.lightened(0.1))
	for side: float in [-1.0, 1.0]:
		_piece(Vector3(0.06, 0.05, depth - 0.6), Vector3(side * (w * 0.5 - 0.2), y - 0.1, mid), LOUNGE_WARM, 0.0, true)
	_piece(Vector3(w - 0.6, 0.05, 0.06), Vector3(0, y - 0.1, -depth + 0.25), LOUNGE_WARM, 0.0, true)
	if Look.enabled:
		for at_z: float in ([-2.6, -7.0] if depth > 6.0 else [-2.5]):
			var light := Look.lamp(_lit(LOUNGE_WARM), 1.6, 7.0)
			light.position = Vector3(0, y - 0.4, at_z)
			_target().add_child(light)


## The den: a sofa round a rug and a low table, a floor lamp and a plant;
## the whole room is Caleb's draft (`_den_whole`).
func _lounge_den(whole: bool) -> void:
	var fabric := Color(0.42, 0.3, 0.24)
	if not whole:
		_lounge_rug(Vector3(-1.4, 0, -2.6), Vector2(3.0, 2.6), Color(0.45, 0.2, 0.16))
		_lounge_sofa(Vector3(-3.9, 0, -2.6), PI / 2.0, 3, fabric)
		_lounge_table(Vector3(-1.9, 0, -2.6), Vector3(0.7, 0.36, 1.2))
		_lounge_lamp(Vector3(-3.9, 0, -4.4))
		_lounge_plant(Vector3(3.9, 0, -4.3), 1.1)
		return
	_den_whole()


## The whole den, after Caleb's draft: an L sofa facing the tall window
## over a rug and a low table, the bar down the left-hand wall under
## pendant lamps, the screen and trophy shelves on the right-hand wall and a
## plant either side of the window. Each piece is the kit's where `Look` is
## on (`lounge_den_*`), else plain boxes, and solid either way.
func _den_whole() -> void:
	var wall := socket_size.x * 0.5
	_lounge_window(DEN_WINDOW.x, DEN_WINDOW.y, DEN_WINDOW.z, 0.0)
	_lounge_rug(Vector3(0.2, 0, -5.4), Vector2(4.2, 3.4), Color(0.3, 0.13, 0.09))
	# The sofa: the run, and the leg off its right end.
	var run := Vector3(DEN_SOFA_RUN + DEN_SOFA_DEEP, 0.95, DEN_SOFA_DEEP)
	var run_at := DEN_SOFA + Vector3(0.725, 0.475, 0)
	var leg := Vector3(DEN_SOFA_DEEP, 0.95, DEN_SOFA_LEG - DEN_SOFA_DEEP)
	var leg_at := DEN_SOFA + Vector3(2.425, 0.475, -(DEN_SOFA_LEG - DEN_SOFA_DEEP) * 0.5 - DEN_SOFA_DEEP * 0.5)
	# Solid to the seat's top, and to the top of its backs, so a seat is
	# clear to sit on (`DEN_SEATS`).
	_lounge_solid(Vector3(run.x, 0.56, run.z), Vector3(run_at.x, 0.28, run_at.z))
	_lounge_solid(Vector3(leg.x, 0.56, leg.z), Vector3(leg_at.x, 0.28, leg_at.z))
	_lounge_solid(Vector3(run.x, 0.95, 0.25), Vector3(run_at.x, 0.475, DEN_SOFA.z + DEN_SOFA_DEEP * 0.5 - 0.125))
	_lounge_solid(Vector3(0.25, 0.95, DEN_SOFA_LEG - 0.25), Vector3(DEN_SOFA.x + 2.775, 0.475, DEN_SOFA.z + DEN_SOFA_DEEP * 0.5 - 0.25 - (DEN_SOFA_LEG - 0.25) * 0.5))
	if not _kit_piece("lounge_den_sofa", _spot(DEN_SOFA, 0.0), null, _lounge_root):
		_piece(Vector3(run.x, 0.44, run.z), run_at + Vector3(0, -0.255, 0), LOUNGE_LEATHER)
		_piece(Vector3(leg.x, 0.44, leg.z), leg_at + Vector3(0, -0.255, 0), LOUNGE_LEATHER)
		_piece(Vector3(run.x, 0.5, 0.25), run_at + Vector3(0, 0.225, -run.z * 0.5 + 0.125), LOUNGE_LEATHER)
		_piece(Vector3(0.25, 0.5, leg.z), leg_at + Vector3(leg.x * 0.5 - 0.125, 0.225, 0), LOUNGE_LEATHER)
	_lounge_solid(DEN_TABLE_SIZE, DEN_TABLE + Vector3(0, DEN_TABLE_SIZE.y * 0.5, 0))
	if not _kit_piece("lounge_den_table", _spot(DEN_TABLE, 0.0), null, _lounge_root):
		_piece(DEN_TABLE_SIZE, DEN_TABLE + Vector3(0, DEN_TABLE_SIZE.y * 0.5, 0), LOUNGE_WOOD.lightened(0.1))
	_den_bar(wall)
	_den_right_wall(wall)
	_den_seats()
	for at: Vector3 in DEN_PLANTS:
		if _kit_piece("lounge_den_plant", _spot(at, 0.0), null, _lounge_root):
			_lounge_solid(Vector3(0.7, 1.7, 0.7), at + Vector3(0, 0.85, 0))
		else:
			_lounge_plant(at, 1.0)


## A `Seat` over each of `DEN_SEATS`, to look at and use.
func _den_seats() -> void:
	for i in DEN_SEATS.size():
		var seat := Seat.new()
		seat.name = "Seat%d" % i
		seat.base = self
		seat.index = i
		seat.position = (DEN_SEATS[i][0] as Vector3) + Vector3(0.0, 0.25, 0.0)
		_add_collision(seat, Vector3(0.7, 0.5, 0.7), Vector3.ZERO)
		_target().add_child(seat)


## The den's bar on the left-hand wall: the counter with its foot rail, the
## stools before it and the bottle shelves on the wall behind, and three
## pendant lamps over the counter with one light among them.
func _den_bar(wall: float) -> void:
	var counter := DEN_BAR_COUNTER
	var front := -wall + DEN_BAR_OUT + counter.x
	# The counter, its top's lip and the foot rail before it.
	_lounge_solid(Vector3(counter.x + 0.2, counter.y, counter.z + 0.1), Vector3(front - counter.x * 0.5 + 0.1, counter.y * 0.5, DEN_BAR_Z))
	# The shelves and their bottles against the wall.
	_lounge_solid(Vector3(0.3, 1.1, counter.z), Vector3(-wall + 0.15, 2.0, DEN_BAR_Z))
	for along: float in DEN_BAR_STOOLS:
		_lounge_solid(Vector3(0.42, 0.84, 0.42), Vector3(-wall + DEN_STOOL_OUT, 0.42, DEN_BAR_Z - along))
	if not _kit_piece("lounge_den_bar", _spot(Vector3(-wall, 0, DEN_BAR_Z), PI / 2.0), null, _lounge_root):
		_piece(Vector3(counter.x, counter.y - 0.06, counter.z), Vector3(front - counter.x * 0.5, (counter.y - 0.06) * 0.5, DEN_BAR_Z), LOUNGE_WOOD)
		_piece(Vector3(counter.x + 0.12, 0.04, counter.z + 0.1), Vector3(front - counter.x * 0.5 + 0.02, counter.y - 0.02, DEN_BAR_Z), Color(0.12, 0.1, 0.09))
		_piece(Vector3(0.03, 0.03, counter.z - 0.12), Vector3(front + 0.02, 0.015, DEN_BAR_Z), LOUNGE_WARM, 0.0, true)
		for along: float in DEN_BAR_STOOLS:
			_lounge_round(0.21, 0.08, Vector3(-wall + DEN_STOOL_OUT, 0.8, DEN_BAR_Z - along), LOUNGE_LEATHER)
			_lounge_round(0.035, 0.76, Vector3(-wall + DEN_STOOL_OUT, 0.38, DEN_BAR_Z - along), Color(0.15, 0.13, 0.1))
		for level: float in DEN_BAR_SHELVES:
			_piece(Vector3(0.3, 0.04, counter.z - 0.2), Vector3(-wall + 0.15, level - 0.02, DEN_BAR_Z), LOUNGE_WOOD)
			for b in 9:
				_lounge_round(0.045, 0.28, Vector3(-wall + 0.15, level + 0.14, DEN_BAR_Z + 1.4 - b * 0.35), LOUNGE_BOTTLE, true)
	# Pendants over the counter.
	var hang := DEN_CEILING - 2.4
	for along: float in DEN_BAR_STOOLS:
		var at := Vector3(front - counter.x * 0.5, 0, DEN_BAR_Z - along)
		_lounge_round(0.006, DEN_CEILING - hang - 0.2, at + Vector3(0, (DEN_CEILING + hang + 0.2) * 0.5, 0), Color(0.1, 0.1, 0.1))
		var shade := CylinderMesh.new()
		shade.top_radius = 0.05
		shade.bottom_radius = 0.16
		shade.height = 0.22
		shade.radial_segments = 12
		shade.rings = 1
		_lounge_mesh(shade, at + Vector3(0, hang + 0.09, 0), Color(0.1, 0.09, 0.08), 0.0, false, Vector3.ZERO)
		_lounge_round(0.12, 0.02, at + Vector3(0, hang - 0.02, 0), LOUNGE_WARM, true)
	if Look.enabled:
		var light := Look.lamp(_lit(Color(1.0, 0.62, 0.32)), 1.3, 4.5)
		light.position = Vector3(front - counter.x * 0.5 + 0.3, hang - 0.3, DEN_BAR_Z)
		_target().add_child(light)


## The den's right-hand wall: the screen nearer the way in, standing off
## the wall clear of its ribs, and the three trophy shelves further back.
func _den_right_wall(wall: float) -> void:
	_lounge_solid(Vector3(0.2, DEN_SCREEN.y + 0.06, DEN_SCREEN.x + 0.06), Vector3(wall - 0.1, DEN_SCREEN_Y, DEN_SCREEN_Z))
	if not _kit_piece("lounge_den_screen", _spot(Vector3(wall, 0, DEN_SCREEN_Z), -PI / 2.0), null, _lounge_root):
		_piece(Vector3(0.05, DEN_SCREEN.y + 0.06, DEN_SCREEN.x + 0.06), Vector3(wall - SCREEN_OFF_WALL + 0.02, DEN_SCREEN_Y, DEN_SCREEN_Z), Color(0.12, 0.12, 0.13))
		_piece(Vector3(0.01, DEN_SCREEN.y - 0.04, DEN_SCREEN.x - 0.04), Vector3(wall - SCREEN_OFF_WALL - 0.006, DEN_SCREEN_Y, DEN_SCREEN_Z), Color(0.06, 0.08, 0.1))
	_lounge_solid(Vector3(0.3, 1.9, 1.8), Vector3(wall - 0.15, 1.85, DEN_SHELVES_Z))
	if not _kit_piece("lounge_den_shelves", _spot(Vector3(wall, 0, DEN_SHELVES_Z), -PI / 2.0), null, _lounge_root):
		for i in DEN_SHELF_LEVELS.size():
			var level: float = DEN_SHELF_LEVELS[i]
			_piece(Vector3(0.3, 0.04, 1.6), Vector3(wall - 0.15, level - 0.02, DEN_SHELVES_Z), LOUNGE_WOOD)
			_piece(Vector3(0.12, 0.26, 0.12), Vector3(wall - 0.15, level + 0.13, DEN_SHELVES_Z + (0.55 if i % 2 == 0 else -0.55)), LOUNGE_WARM, 0.0, true)
	if Look.enabled:
		var light := Look.lamp(_lit(LOUNGE_WARM), 0.8, 3.0)
		light.position = Vector3(wall - 0.6, 2.0, DEN_SHELVES_Z)
		_target().add_child(light)


## The bar: a counter down the right wall with stools and lit bottle shelves
## behind it; the whole room adds a booth round a table under the window.
func _lounge_bar(whole: bool) -> void:
	var side := socket_size.x * 0.5
	var length := 6.0 if whole else 3.4
	var mid := -5.0 if whole else -2.6
	_piece(Vector3(0.7, 1.05, length), Vector3(side - 1.6, 0.525, mid), LOUNGE_WOOD, 0.0, false, true)
	_piece(Vector3(0.85, 0.06, length + 0.2), Vector3(side - 1.6, 1.08, mid), Color(0.12, 0.1, 0.09))
	_piece(Vector3(0.05, 0.04, length), Vector3(side - 1.98, 0.15, mid), LOUNGE_WARM, 0.0, true)
	var stools := int(length / 1.2)
	for k in stools:
		var z := mid + length * 0.5 - 0.6 - k * 1.2
		_lounge_round(0.2, 0.06, Vector3(side - 2.35, 0.75, z), Color(0.4, 0.2, 0.15))
		_lounge_round(0.03, 0.75, Vector3(side - 2.35, 0.37, z), Color(0.15, 0.13, 0.1))
	_piece(Vector3(0.35, 2.4, length), Vector3(side - 0.2, 1.6, mid), Color(0.07, 0.06, 0.05))
	var tints := [Color(0.5, 0.3, 0.1), Color(0.2, 0.4, 0.2), Color(0.6, 0.55, 0.4), Color(0.25, 0.2, 0.4)]
	for level: float in [1.3, 1.85, 2.4]:
		_piece(Vector3(0.36, 0.04, length - 0.2), Vector3(side - 0.4, level, mid), LOUNGE_WARM, 0.0, true)
		var bottles := int((length - 0.6) / 0.34)
		for b in bottles:
			_lounge_round(0.045, 0.28 + 0.06 * float(b % 3), Vector3(side - 0.42, level + 0.17,
					mid - (length - 0.6) * 0.5 + 0.17 + b * 0.34), tints[b % 4], true)
	for k in stools:
		var z := mid + length * 0.5 - 0.9 - k * 1.2
		_lounge_round(0.12, 0.2, Vector3(side - 1.6, 2.6, z), LOUNGE_WARM, true)
		_lounge_round(0.008, 1.1, Vector3(side - 1.6, 3.25, z), Color(0.1, 0.1, 0.1))
	if not whole:
		_lounge_plant(Vector3(-3.9, 0, -4.3), 1.1)
		_lounge_sofa(Vector3(-3.9, 0, -2.6), PI / 2.0, 2, Color(0.45, 0.15, 0.13))
		return
	_lounge_window(5.0, 2.2, 1.0, -1.6)
	_lounge_sofa(Vector3(-2.6, 0, -8.7), 0.0, 3, Color(0.45, 0.15, 0.13))
	_lounge_sofa(Vector3(-4.05, 0, -6.9), PI / 2.0, 2, Color(0.45, 0.15, 0.13))
	_lounge_rug(Vector3(-2.5, 0, -7.2), Vector2(3.0, 3.0), Color(0.22, 0.18, 0.15))
	_lounge_round(0.55, 0.05, Vector3(-2.5, 0.75, -7.2), LOUNGE_WOOD.lightened(0.15))
	_lounge_round(0.05, 0.75, Vector3(-2.5, 0.37, -7.2), Color(0.15, 0.13, 0.1))
	_lounge_solid(Vector3(1.1, 0.8, 1.1), Vector3(-2.5, 0.4, -7.2))
	# A jukebox by the way in.
	_piece(Vector3(0.6, 1.5, 0.9), Vector3(-3.9, 0.75, -0.9), Color(0.3, 0.12, 0.1), 0.0, false, true)
	_piece(Vector3(0.05, 0.9, 0.7), Vector3(-3.58, 0.9, -0.9), Color(0.3, 0.9, 1.0), 0.0, true)
	_piece(Vector3(0.62, 0.2, 0.92), Vector3(-3.9, 1.6, -0.9), Color(1.0, 0.55, 0.2), 0.0, true)
	_lounge_plant(Vector3(-0.2, 0, -8.8), 1.2)


## Quarters: a bunk in a curtained alcove on the right wall with a reading
## light and a footlocker; the whole room adds a desk under the window, a
## small sofa and a lamp.
func _lounge_quarters(whole: bool) -> void:
	var side := socket_size.x * 0.5
	var mid := -6.65 if whole else -2.75
	var shell := Color(0.18, 0.16, 0.14)
	for end: float in [1.35, -1.35]:
		_piece(Vector3(1.4, 2.6, 0.12), Vector3(side - 0.7, 1.3, mid + end), shell, 0.0, false, true)
	_piece(Vector3(1.4, 0.12, 2.8), Vector3(side - 0.7, 2.6, mid), shell)
	_piece(Vector3(1.2, 0.5, 2.6), Vector3(side - 0.7, 0.25, mid), Color(0.12, 0.1, 0.09), 0.0, false, true)
	_piece(Vector3(1.15, 0.18, 2.5), Vector3(side - 0.7, 0.59, mid), Color(0.75, 0.72, 0.65))
	_piece(Vector3(1.0, 0.2, 0.5), Vector3(side - 0.7, 0.76, mid - 0.95), Color(0.85, 0.82, 0.75))
	_piece(Vector3(1.17, 0.08, 1.5), Vector3(side - 0.7, 0.72, mid + 0.45), Color(0.2, 0.3, 0.36))
	_piece(Vector3(0.04, 0.04, 2.6), Vector3(side - 1.38, 2.45, mid), LOUNGE_WARM, 0.0, true)
	for k in 7:
		_piece(Vector3(0.06, 2.3, 0.22), Vector3(side - 1.42 + 0.06 * float(k % 2), 1.25, mid + 1.15 - k * 0.18),
				Color(0.3, 0.32, 0.28), 0.5 if k % 2 == 0 else -0.5)
	_piece(Vector3(0.6, 0.45, 1.0), Vector3(side - 1.9, 0.225, mid - 0.75), Color(0.25, 0.3, 0.22), 0.0, false, true)
	if Look.enabled:
		var light := Look.lamp(_lit(LOUNGE_WARM), 1.0, 2.6)
		light.position = Vector3(side - 0.7, 2.2, mid)
		_target().add_child(light)
	if not whole:
		_lounge_plant(Vector3(-3.9, 0, -4.3), 1.0)
		_lounge_lamp(Vector3(-3.9, 0, -1.2))
		return
	_lounge_window(3.6, 2.0, 1.0, -2.4)
	_piece(Vector3(1.8, 0.06, 0.8), Vector3(0.9, 0.76, -9.1), LOUNGE_WOOD.lightened(0.1))
	_lounge_solid(Vector3(1.8, 0.8, 0.8), Vector3(0.9, 0.4, -9.1))
	for x: float in [0.1, 1.7]:
		_piece(Vector3(0.06, 0.76, 0.7), Vector3(x, 0.38, -9.1), Color(0.15, 0.13, 0.1))
	_piece(Vector3(0.8, 0.5, 0.04), Vector3(1.1, 1.1, -9.4), Color(0.3, 0.6, 0.8), 0.0, true)
	_piece(Vector3(0.55, 0.45, 0.55), Vector3(0.9, 0.45, -8.4), Color(0.2, 0.18, 0.16), 0.0, false, true)
	_lounge_rug(Vector3(-2.0, 0, -5.2), Vector2(3.0, 2.4), Color(0.25, 0.32, 0.36))
	_lounge_sofa(Vector3(-3.9, 0, -5.2), PI / 2.0, 2, Color(0.2, 0.3, 0.36))
	_lounge_table(Vector3(-2.4, 0, -5.2), Vector3(0.7, 0.4, 0.7))
	_lounge_lamp(Vector3(-3.9, 0, -3.6))
	_lounge_plant(Vector3(-3.9, 0, -8.8), 1.0)


## A box of the lounge in its own space: `yaw` turns it about its middle.
## `solid` gives it collision too.
func _piece(size: Vector3, at: Vector3, color: Color, yaw := 0.0, glow := false, solid := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _lounge_mesh(mesh, at, color, yaw, glow, size if solid else Vector3.ZERO)


## An upright cylinder of the lounge (a stool, a pole, a bottle).
func _lounge_round(radius: float, height: float, at: Vector3, color: Color, glow := false) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	return _lounge_mesh(mesh, at, color, 0.0, glow, Vector3.ZERO)


func _lounge_mesh(mesh: PrimitiveMesh, at: Vector3, color: Color, yaw: float, glow: bool, solid: Vector3) -> MeshInstance3D:
	var key := "%s:%s" % [color.to_html(), glow]
	if not _lounge_mats.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.6
		if glow:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 2.2
		_lounge_mats[key] = mat
	mesh.material = _lounge_mats[key]
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation.y = yaw
	if glow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(_lounge_root if _lounge_root != null else _target()).add_child(node)
	if solid != Vector3.ZERO:
		_lounge_solid(solid, at, yaw)
	return node


## A box of the lounge in its own `mat` (a Material Maker surface), merged
## with any other in the same.
func _lounge_slab(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	(_lounge_root if _lounge_root != null else _target()).add_child(node)
	return node


## Collision with nothing drawn: what the player bumps into.
func _lounge_solid(size: Vector3, at: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.name = "LoungeSolid"
	body.collision_layer = Actor.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	body.rotation.y = yaw
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_target().add_child(body, true)


## A sofa of `seats` places, its back to local -Z turned by `yaw`, so it
## faces +Z turned by `yaw`.
func _lounge_sofa(at: Vector3, yaw: float, seats: int, color: Color) -> void:
	var w := 0.85 * float(seats)
	var turn := Basis(Vector3.UP, yaw)
	var place := func(local: Vector3) -> Vector3: return at + turn * local
	_piece(Vector3(w + 0.3, 0.22, 0.95), place.call(Vector3(0, 0.16, 0)), Color(0.1, 0.09, 0.08), yaw)
	_lounge_solid(Vector3(w + 0.3, 0.8, 0.95), place.call(Vector3(0, 0.4, 0)), yaw)
	for s in seats:
		var x := -w * 0.5 + 0.425 + s * 0.85
		_piece(Vector3(0.82, 0.18, 0.78), place.call(Vector3(x, 0.36, 0.05)), color, yaw)
		_piece(Vector3(0.8, 0.5, 0.2), place.call(Vector3(x, 0.66, -0.36)), color, yaw)
	for end: float in [-1.0, 1.0]:
		_piece(Vector3(0.16, 0.42, 0.95), place.call(Vector3(end * (w * 0.5 + 0.08), 0.48, 0)), color, yaw)
	_piece(Vector3(0.5, 0.36, 0.14), place.call(Vector3(-w * 0.5 + 0.4, 0.62, -0.2)), Color(0.75, 0.6, 0.35), yaw + 0.25)


func _lounge_table(at: Vector3, size: Vector3) -> void:
	_piece(size, at + Vector3(0, size.y * 0.5, 0), LOUNGE_WOOD.lightened(0.1), 0.0, false, true)


func _lounge_rug(at: Vector3, size: Vector2, color: Color) -> void:
	_piece(Vector3(size.x, 0.02, size.y), at + Vector3(0, 0.03, 0), color)
	_piece(Vector3(size.x - 0.3, 0.021, size.y - 0.3), at + Vector3(0, 0.032, 0), color.lightened(0.15))


## A standing lamp with a lit shade and its light.
func _lounge_lamp(at: Vector3) -> void:
	var metal := Color(0.15, 0.13, 0.1)
	_lounge_round(0.02, 1.5, at + Vector3(0, 0.75, 0), metal)
	_lounge_round(0.2, 0.04, at + Vector3(0, 0.02, 0), metal)
	var shade := CylinderMesh.new()
	shade.top_radius = 0.12
	shade.bottom_radius = 0.24
	shade.height = 0.3
	shade.radial_segments = 12
	shade.rings = 1
	_lounge_mesh(shade, at + Vector3(0, 1.55, 0), Color(1.0, 0.82, 0.6), 0.0, true, Vector3.ZERO)
	if Look.enabled:
		var light := Look.lamp(_lit(LOUNGE_WARM), 1.2, 4.5)
		light.position = at + Vector3(0, 1.45, 0)
		_target().add_child(light)


## A potted plant: a pot and a spray of blades.
func _lounge_plant(at: Vector3, scale: float) -> void:
	_lounge_solid(Vector3(0.7, 1.15, 0.7) * scale, at + Vector3(0, 0.575 * scale, 0))
	_lounge_round(0.22 * scale, 0.45 * scale, at + Vector3(0, 0.225 * scale, 0), Color(0.2, 0.19, 0.18))
	var leaf := Color(0.2, 0.45, 0.22)
	for k in 12:
		var blade := _piece(Vector3(0.12, 0.7 * scale, 0.02), Vector3.ZERO, leaf)
		blade.rotation = Vector3(0.0, k * 2.4, 0.35 + 0.35 * float(k % 3))
		blade.position = at + Vector3(0, 0.45 * scale, 0) + blade.basis.y * 0.35 * scale


## The window on the back wall: a frame, and where `Look` is on, a view out
## (`assets/shaders/lounge_view.gdshader`, one panorama, never a world).
func _lounge_window(width: float, high: float, sill: float, x: float) -> void:
	var z := -socket_size.z + 0.02
	var frame := Color(0.12, 0.11, 0.1)
	_piece(Vector3(width + 0.3, 0.18, 0.3), Vector3(x, sill - 0.05, z + 0.13), frame)
	_piece(Vector3(width + 0.3, 0.18, 0.3), Vector3(x, sill + high + 0.05, z + 0.13), frame)
	for k in 4:
		_piece(Vector3(0.1, high, 0.2), Vector3(x - width * 0.5 + width * k / 3.0, sill + high * 0.5, z + 0.08), frame)
	if not Look.enabled:
		return
	var view := MeshInstance3D.new()
	view.name = "WindowView"
	var quad := QuadMesh.new()
	quad.size = Vector2(width, high)
	view.mesh = quad
	var shader := ShaderMaterial.new()
	shader.shader = load("res://assets/shaders/lounge_view.gdshader")
	view.material_override = shader
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = Vector3(x, sill + high * 0.5, z)
	_target().add_child(view)
	var spill := Look.lamp(Color(1.0, 0.62, 0.4), 1.4, 6.0)
	spill.position = Vector3(x, sill + high * 0.6, z + 1.2)
	_target().add_child(spill)


## A see-through pane `size` big centred on `at`: a case's glass.
func _glass(size: Vector3, at: Vector3, clear := 0.12) -> MeshInstance3D:
	var pane := _part(size, at, Color(0.7, 0.85, 0.95))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.85, 0.95, clear)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	mat.metallic_specular = 0.9
	pane.material_override = mat
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pane


## A plain upright cylinder `radius` round and `height` tall round `at`.
func _cylinder(radius: float, height: float, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var shape := MeshInstance3D.new()
	shape.mesh = mesh
	shape.position = at
	return shape


## A thin lit ring `radius` across, lying flat at `at`.
func _ring(radius: float, at: Vector3, color: Color, thick: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - thick
	torus.outer_radius = radius + thick
	torus.rings = 48
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	torus.material = mat
	ring.mesh = torus
	ring.scale = Vector3(1, 0.3, 1)
	ring.position = at
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


## The gear hall. Small: a low plate the stands stand on along the back
## wall, the helmet shelf over them and a short chip shelf. Whole: the
## helmet cubbies (`CUBBY`), the chip counter under glass (`CHIP_CASE`), a
## plinth under each armor stand, the rig bays and a sign over each.
func _furnish_gear() -> void:
	var w := socket_size.x
	var back := -room_depth("gear")
	var plate := Color(0.2, 0.21, 0.23)
	var accent := Color(0.45, 0.9, 1.0)
	var steel := Color(0.24, 0.25, 0.27)
	if not room_open("gear"):
		_target().add_child(_part(Vector3(w - 0.6, 0.03, 1.8), Vector3(0, 0.016, back + 1.0), plate))
		_target().add_child(_part(Vector3(w - 0.6, 0.035, 0.06), Vector3(0, 0.02, back + 1.9), accent, true))
		_target().add_child(_part(Vector3(w - 0.6, 0.05, 0.4), Vector3(0, HELMET_SHELF_Y - 0.22, back + 0.3), steel))
		_shelf(Vector3(-w * 0.5 + 0.4, STORAGE_ROWS["chip_case"], -2.2), 1.2, true)
		return
	# Whole: helmets in lit cubbies on the left, armor on plinths down the
	# right, the rigs in bays on the back wall and the chips under glass in
	# the middle, each under its sign.
	var dark := Color(0.12, 0.12, 0.13)
	var cubby := _box(Vector3(0.6, CUBBY_BASE, CUBBY_CELL.x * 3.0 + 0.1), CUBBY + Vector3(0.3, CUBBY_BASE * 0.5, 0), _shell("seal"))
	cubby.name = "Cubbies"
	var cells := Node3D.new()
	cells.name = "CubbyCells"
	_target().add_child(cells)
	cells.add_child(_part(Vector3(0.06, CUBBY_CELL.y * 2.0, CUBBY_CELL.x * 3.0 + 0.1), CUBBY + Vector3(0.03, CUBBY_BASE + CUBBY_CELL.y, 0), dark))
	for row in 3:
		cells.add_child(_part(Vector3(0.6, 0.05, CUBBY_CELL.x * 3.0 + 0.1), CUBBY + Vector3(0.3, CUBBY_BASE + CUBBY_CELL.y * row, 0), steel))
	for col in 4:
		cells.add_child(_part(Vector3(0.6, CUBBY_CELL.y * 2.0, 0.05), CUBBY + Vector3(0.3, CUBBY_BASE + CUBBY_CELL.y, CUBBY_CELL.x * (col - 1.5)), steel))
	if _kit_piece("gear_cubbies", _spot(CUBBY, PI / 2.0), null):
		cells.visible = false
		for child in cubby.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
	var counter := _box(Vector3(1.6, CHIP_TOP, 4.4), CHIP_CASE + Vector3(0, CHIP_TOP * 0.5, 0), _shell("seal"))
	counter.name = "ChipCounter"
	if _kit_piece("gear_chip_case", Transform3D(Basis.IDENTITY, CHIP_CASE), null, null, _soft_glow(0.4)):
		for child in counter.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
	var hood := _glass(Vector3(1.5, 0.72, 4.3), CHIP_CASE + Vector3(0, CHIP_TOP + 0.37, 0), 0.04)
	hood.name = "ChipGlass"
	_target().add_child(hood)
	for i in BaseLayout.spots("armor_stand", upgrades):
		var at := style_room_spot("armor_stand", i, "stands", true).origin
		var stand := Node3D.new()
		stand.name = "Plinth_%d" % i
		stand.position = Vector3(at.x, 0, at.z)
		_target().add_child(stand)
		var grey := _cylinder(0.55, PLINTH_HIGH, Vector3(0, PLINTH_HIGH * 0.5, 0), steel)
		stand.add_child(grey)
		var rim := _ring(0.56, Vector3(0, 0.1, 0), Color(1.0, 0.72, 0.4), 0.012)
		stand.add_child(rim)
		if _kit_piece("gear_plinth", Transform3D.IDENTITY, null, stand):
			grey.visible = false
			rim.visible = false
	var rigs := Node3D.new()
	rigs.name = "RigWall"
	_target().add_child(rigs)
	for i in 4:
		rigs.add_child(_part(Vector3(1.5, 2.6, 0.04), Vector3(-3.4 + 2.0 * i, 1.4, back + 0.02), dark))
	if _kit_piece("gear_rig_wall", _spot(Vector3(0, 0, back), 0.0), null):
		rigs.visible = false
	_runner(Vector3(1.6, 0, back * 0.5 - 0.1), -back - 1.4)
	for kind: String in ["helmet_shelf", "armor_stand", "rig_stand"]:
		_section_header(kind, "stands")
	var chips := _label("CHIPS  ·  ARTIFACTS", Color(1.0, 0.85, 0.65), 0.1)
	chips.name = "ChipSign"
	chips.outline_size = 0
	chips.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	chips.position = CHIP_CASE + Vector3(0, CHIP_TOP * 0.55, 2.212)
	_target().add_child(chips)
	if Look.enabled:
		var lamp := Look.lamp(Color(0.95, 0.92, 0.88), 1.2, 4.5)
		lamp.position = CHIP_CASE + Vector3(0, 2.6, 0)
		_target().add_child(lamp)


## The stores. Small: a shelf for the supplies across the back wall. Whole
## (Caleb's draft): a pallet rack down each side wall under a lit sign, the
## supplies on the left, the trophies on the right, crates in every cell
## with nothing on show, and the fabricator's glass-front booth on the back
## wall between them.
func _furnish_stores() -> void:
	var back := -room_depth("stores")
	var steel := Color(0.24, 0.25, 0.27)
	if not room_open("stores"):
		if BaseLayout.spots("supplies", upgrades) > 0:
			_shelf(Vector3(0, STORAGE_ROWS["supplies"], back + 0.45), 3.0, false)
			# A solid cupboard under it, so you bump into it like all the rest.
			var cupboard := _box(Vector3(2.9, 0.58, 0.5), Vector3(0, 0.29, back + 0.45), _shell("seal"))
			cupboard.name = "Cupboard"
		for side: float in [-1.0, 1.0]:
			_target().add_child(_part(Vector3(0.08, 1.5, 0.6), Vector3(side * 1.55, 0.75, back + 0.45), steel))
		return
	var hazard := Color(0.85, 0.62, 0.12)
	_build_rack(-1.0, BaseLayout.spots("supplies", upgrades), 3)
	_build_rack(1.0, BaseLayout.spots("trophy", upgrades), RACK_BAYS)
	for kind: String in ["supplies", "trophy"]:
		_section_header(kind, "shelves")
	# The booth: solid, its dark glass front over the console you use.
	var booth := _box(Vector3(FAB_BOOTH.x, FAB_BOOTH.z, FAB_BOOTH.y), Vector3(0, FAB_BOOTH.z * 0.5, back + FAB_BOOTH.y * 0.5), _shell("seal"))
	booth.name = "FabricatorBooth"
	var window := _part(Vector3(2.2, 1.4, 0.02), Vector3(0, 1.75 - FAB_BOOTH.z * 0.5, FAB_BOOTH.y * 0.5 + 0.01), Color(0.06, 0.08, 0.1))
	booth.add_child(window)
	_kit_piece("stores_fabricator", _spot(Vector3(0, 0, back), 0.0), booth)
	var sign := _label(CRAFT_TITLE.to_upper(), Color(1.0, 0.85, 0.65), 0.16)
	sign.name = "FabricatorSign"
	sign.outline_size = 0
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sign.position = Vector3(0, 2.82, back + FAB_BOOTH.y + 0.02)
	_target().add_child(sign)
	# A stripe across the floor at the way in, and a lit line along the
	# foot of each rack.
	_target().add_child(_part(Vector3(5.0, 0.012, 0.12), Vector3(0, 0.006, -1.0), hazard))
	for side: float in [-1.0, 1.0]:
		_target().add_child(_part(Vector3(0.05, 0.014, RACK_BAY * RACK_BAYS),
				Vector3(side * (socket_size.x * 0.5 - RACK_DEEP - 0.12), 0.007, RACK_MID_Z), hazard, true))
	if Look.enabled:
		var lamp := Look.lamp(Color(0.92, 0.95, 1.0), 1.2, 5.0)
		lamp.position = Vector3(0, 3.6, back + 2.6)
		_target().add_child(lamp)


## One of the whole stores' pallet racks (`RACK_LEVELS`), down the left-hand
## wall (`side` -1) or the right: solid up to its bottom shelf's crates, so
## it is not walked through, with crates (`stores_rack_crates`) in each
## middle cell past the first `shown` (`per_row` a shelf), which hold what
## is on show.
func _build_rack(side: float, shown: int, per_row: int) -> void:
	var x := side * (socket_size.x * 0.5 - RACK_DEEP * 0.5)
	var length := RACK_BAY * RACK_BAYS
	var body := _box(Vector3(RACK_DEEP, 0.65, length), Vector3(x, 0.325, RACK_MID_Z), _shell("seal"))
	body.name = "Rack_%s" % ("L" if side < 0.0 else "R")
	var frame := Node3D.new()
	frame.name = "RackFrame"
	body.add_child(frame)
	var steel := Color(0.24, 0.25, 0.27)
	var hazard := Color(0.85, 0.62, 0.12)
	for level: float in RACK_LEVELS:
		frame.add_child(_part(Vector3(RACK_DEEP - 0.04, 0.05, length), Vector3(0, level - 0.025 - 0.325, 0), steel))
	for n in RACK_BAYS + 1:
		var z := -length * 0.5 + RACK_BAY * float(n)
		frame.add_child(_part(Vector3(0.08, 3.2, 0.09), Vector3(-side * (RACK_DEEP * 0.5 - 0.06), 1.6 - 0.325, z), hazard))
	if _kit_piece("stores_rack", _spot(Vector3(side * socket_size.x * 0.5, 0, RACK_MID_Z), -side * PI / 2.0), body, null, _soft_glow(0.35)):
		frame.visible = false
	if not Look.enabled:
		return
	for row in 2:
		for col in RACK_BAYS:
			if col < per_row and row * per_row + col < shown:
				continue
			var cell := rack_cell(side, col, row)
			_kit_piece("stores_rack_crates", Transform3D(cell.basis, cell.origin - Vector3(0, 0.31, 0)), null, null, _soft_glow(0.35))


## One shelf: a steel board with a lit lip, `length` long, its top just under
## `at` (where what is on it stands), along the wall the room's x (`side_on`
## false) or z (`side_on` true) runs.
func _shelf(at: Vector3, length: float, side_on: bool) -> void:
	var steel := Color(0.24, 0.25, 0.27)
	var board := Vector3(0.55, 0.05, length) if side_on else Vector3(length, 0.05, 0.55)
	_target().add_child(_part(board, at + Vector3(0, -0.33, 0), steel))
	var lip := Vector3(0.02, 0.02, length) if side_on else Vector3(length, 0.02, 0.02)
	var out := Vector3(0.28, 0, 0) if side_on else Vector3(0, 0, 0.28)
	_target().add_child(_part(lip, at + Vector3(0, -0.31, 0) + out, Color(0.45, 0.9, 1.0), true))


## The ops room. Small: nothing of its own (the trader's console, which
## shows mastery and records too until the room is whole, `MERGED`, and the
## wardrobe's mirror stand in it). Whole (Caleb's draft): the wardrobe's
## mirror booth on the left-hand wall with a lit plinth before the glass,
## mastery's sign on its column's cap and a warm lamp
## over the trader's counter. What you use (the counter, the trophy wall,
## the column) is each station's own (`_dress_ops_station`).
func _furnish_ops() -> void:
	if not room_open("ops"):
		return
	var wall := socket_size.x * 0.5
	var back := -socket_size.z
	var violet: Color = STATIONS["wardrobe"]["color"]
	# The booth: solid, the standing mirror against its face.
	var booth := _box(Vector3(WARDROBE_BOOTH.x, WARDROBE_BOOTH.z, WARDROBE_BOOTH.y),
			Vector3(-wall + WARDROBE_BOOTH.x * 0.5, WARDROBE_BOOTH.z * 0.5, WARDROBE_Z), _shell("seal"))
	booth.name = "WardrobeBooth"
	# The plinth you stand on before the glass: flat, nothing to step up.
	var plinth := Node3D.new()
	plinth.name = "WardrobePlinth"
	plinth.position = Vector3(-wall + WARDROBE_BOOTH.x + 0.05 + WARDROBE_PLINTH, 0, WARDROBE_Z)
	_target().add_child(plinth)
	plinth.add_child(_cylinder(0.5, 0.03, Vector3(0, 0.015, 0), Color(0.12, 0.12, 0.13)))
	plinth.add_child(_ring(0.48, Vector3(0, 0.032, 0), violet, 0.02))
	if _kit_piece("ops_wardrobe_booth", _spot(Vector3(-wall, 0, WARDROBE_Z), PI / 2.0), booth):
		for child in plinth.get_children():
			(child as MeshInstance3D).visible = false
	_wall_sign("WardrobeSign", str(STATIONS["wardrobe"]["title"]).to_upper(), 1.8,
			_spot(Vector3(-wall + WARDROBE_BOOTH.x + 0.01, WARDROBE_BOOTH.z - 0.3, WARDROBE_Z), PI / 2.0), false)
	# Mastery's sign stands on its column's cap, facing the room.
	_wall_sign("MasterySign", str(STATIONS["mastery"]["title"]).get_slice(" ", 0).to_upper(), 2.4,
			_spot(Vector3(MASTERY_COLUMN.x - 0.42, MASTERY_HIGH + 0.15, MASTERY_COLUMN.z), -PI / 2.0), true)
	if Look.enabled:
		var lamp := Look.lamp(Color(1.0, 0.8, 0.6), 1.2, 5.0)
		lamp.position = Vector3(0, 3.4, back + TRADER_BACK + TRADER_COUNTER.y + 1.4)
		_target().add_child(lamp)


## A lit sign `wide` across saying `text`, at `where` (its face toward
## local +Z): on the section signs' board (`room_header`) where `board`,
## else the words alone on the face behind them.
func _wall_sign(sign_name: String, text: String, wide: float, where: Transform3D, board: bool) -> void:
	var sign := Node3D.new()
	sign.name = sign_name
	sign.transform = where
	_target().add_child(sign)
	if board:
		var plate := _part(Vector3(wide, 0.3, 0.06), Vector3(0, 0, 0.03), Color(0.12, 0.12, 0.13))
		sign.add_child(plate)
		sign.add_child(_part(Vector3(wide - 0.04, 0.012, 0.01), Vector3(0, -0.13, 0.065), Color(1.0, 0.72, 0.4), true))
		if Look.enabled:
			var piece := Look.base_kit("room_header", _kit_surfaces())
			if piece != null:
				for child in sign.get_children():
					(child as MeshInstance3D).visible = false
				piece.scale = Vector3(wide, 1.0, 1.0)
				sign.add_child(piece)
	var title := _label(text, Color(1.0, 0.85, 0.65), 0.2)
	title.name = "Title"
	title.outline_size = 0
	title.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	title.position = Vector3(0, -0.005, 0.075 if board else 0.01)
	sign.add_child(title)


## A station of the whole ops room in its free style, at its spot
## (`style_station_spot`, local +Z toward whoever uses it): the trader's
## counter under its wide screen and half-up shutter, the records' trophy
## wall under its screen, or mastery's column of light, a tier ring per
## level, its screen coming up before it in use. Each is solid, and what
## you aim at to use it; its greybox hides under the kit's piece.
func _dress_ops_station(console: Station, id: String, color: Color) -> void:
	var dark := Color(0.13, 0.13, 0.14)
	var steel := Color(0.3, 0.31, 0.33)
	var amber := Color(1.0, 0.62, 0.22)
	var greybox := Node3D.new()
	greybox.name = "Greybox"
	console.add_child(greybox)
	var screen := Node3D.new()
	screen.name = "Screen"
	var face := Vector2.ZERO
	var piece := ""
	var piece_at := Vector3.ZERO
	match id:
		"trader":
			var deep := TRADER_COUNTER.y
			var wall_z := -(deep + TRADER_BACK)
			_add_collision(console, Vector3(TRADER_COUNTER.x, TRADER_COUNTER.z, deep), Vector3(0, TRADER_COUNTER.z * 0.5, -deep * 0.5))
			_add_collision(console, Vector3(TRADER_SCREEN.x, TRADER_SCREEN.y, 0.16), Vector3(0, TRADER_SCREEN_Y, wall_z + 0.08))
			greybox.add_child(_part(Vector3(TRADER_COUNTER.x, TRADER_COUNTER.z - 0.05, deep), Vector3(0, (TRADER_COUNTER.z - 0.05) * 0.5, -deep * 0.5), dark))
			greybox.add_child(_part(Vector3(TRADER_COUNTER.x + 0.1, 0.05, deep + 0.1), Vector3(0, TRADER_COUNTER.z - 0.025, -deep * 0.5), steel))
			greybox.add_child(_part(Vector3(TRADER_COUNTER.x, 0.04, 0.02), Vector3(0, TRADER_COUNTER.z - 0.1, 0.01), amber, true))
			greybox.add_child(_part(Vector3(TRADER_COUNTER.x, 1.5, 0.1), Vector3(0, TRADER_SCREEN_Y + TRADER_SCREEN.y * 0.5 + 0.75, wall_z + TRADER_BACK), steel))
			greybox.add_child(_part(Vector3(TRADER_SCREEN.x + 0.1, TRADER_SCREEN.y + 0.1, 0.14), Vector3(0, TRADER_SCREEN_Y, wall_z + 0.07), dark))
			screen.position = Vector3(0, TRADER_SCREEN_Y, wall_z + SCREEN_OFF_WALL)
			face = TRADER_SCREEN
			piece = "ops_trader"
			piece_at = Vector3(0, 0, wall_z)
		"records":
			var deep := RECORDS_WALL.y
			_add_collision(console, Vector3(RECORDS_WALL.x, 2.1, deep), Vector3(0, 1.75, -deep * 0.5))
			_add_collision(console, Vector3(RECORDS_WALL.x, 0.9, 0.16), Vector3(0, RECORDS_SCREEN_Y, -deep + 0.08))
			var looks: Array[Color] = [amber.lightened(0.3), steel, Color(0.85, 0.83, 0.78)]
			for r in RECORDS_SHELVES.size():
				var y: float = RECORDS_SHELVES[r]
				greybox.add_child(_part(Vector3(RECORDS_WALL.x, 0.05, deep), Vector3(0, y - 0.025, -deep * 0.5), dark))
				for c in 4:
					greybox.add_child(_part(Vector3(0.15, 0.3, 0.15), Vector3(-0.9 + 0.6 * c, y + 0.15, -deep * 0.5), looks[(r + c) % 3], (r + c) % 3 == 0))
			greybox.add_child(_part(Vector3(RECORDS_WALL.x + 0.1, 1.0, 0.14), Vector3(0, RECORDS_SCREEN_Y, -deep + 0.07), dark))
			screen.position = Vector3(0, RECORDS_SCREEN_Y, -deep + SCREEN_OFF_WALL)
			face = Vector2(RECORDS_WALL.x, 0.9)
			piece = "ops_records_wall"
			piece_at = Vector3(0, 0, -deep)
		"mastery":
			var shape := CylinderShape3D.new()
			shape.radius = MASTERY_RADIUS
			shape.height = MASTERY_HIGH
			var col := CollisionShape3D.new()
			col.shape = shape
			col.position = Vector3(0, MASTERY_HIGH * 0.5, 0)
			console.add_child(col)
			greybox.add_child(_cylinder(MASTERY_RADIUS, 0.3, Vector3(0, 0.15, 0), dark))
			greybox.add_child(_cylinder(0.32, MASTERY_HIGH - 0.6, Vector3(0, 0.3 + (MASTERY_HIGH - 0.6) * 0.5, 0), Color(0.85, 0.93, 1.0)))
			greybox.add_child(_cylinder(0.5, 0.12, Vector3(0, MASTERY_HIGH - 0.06, 0), dark))
			for i in 6:
				greybox.add_child(_ring(0.55, Vector3(0, 0.6 + 0.6 * i, 0), amber if i < 4 else steel, 0.05))
			# No screen of its own: the column is its face, and the screen
			# comes up before it in use.
			screen.position = Vector3(0, 1.55, MASTERY_RADIUS + 0.25)
			piece = "ops_mastery_column"
	console.add_child(screen)
	console.screen = screen
	if face != Vector2.ZERO:
		_idle_face(console, face, screen.position + Vector3(0, 0, -0.015), station_title(id), str(STATIONS[id]["prompt"]), color)
	if _kit_piece(piece, Transform3D(Basis.IDENTITY, piece_at), null, console, _soft_glow(0.3)):
		greybox.visible = false
## each parked vehicle's display, with a plate at its foot naming it
## (`_bay_plate`). Whole (Caleb's draft): the first bay on a lit turntable,
## the second up on a lift, a roll-up door in a hazard frame on the back
## wall, the tool wall and chest on the left, tire stacks in the back
## corner and a lane painted down the middle.
func _furnish_garage() -> void:
	var hazard := Color(0.85, 0.65, 0.15)
	for side: float in [-1.0, 1.0]:
		_target().add_child(_part(Vector3(0.2, 0.025, 1.0), Vector3(side * (room_door.x * 0.5 - 0.1), 0.015, -0.5), hazard.darkened(0.3)))
	if not room_open("garage"):
		return
	var back := -socket_size.z
	var dark := Color(0.12, 0.12, 0.13)
	# The turntable, lit from over it.
	var bay := style_room_spot("bay", 0, "bays", true).origin * Vector3(1, 0, 1)
	var table := Node3D.new()
	table.name = "Turntable"
	table.position = bay
	_target().add_child(table)
	table.add_child(_cylinder(TURNTABLE_RADIUS, TURNTABLE_HIGH, Vector3(0, TURNTABLE_HIGH * 0.5, 0), dark))
	table.add_child(_ring(TURNTABLE_RADIUS - 0.1, Vector3(0, TURNTABLE_HIGH + 0.002, 0), Color(0.92, 0.95, 1.0), 0.04))
	if _kit_piece("garage_turntable", Transform3D.IDENTITY, null, table, {"glow": Color(0.2, 0.22, 0.24)}):
		for child in table.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
	# The lift: a solid deck on four posts.
	var lift_at := style_room_spot("bay", 1, "bays", true).origin * Vector3(1, 0, 1)
	var deck := _box(Vector3(LIFT_DECK.x, 0.12, LIFT_DECK.y), lift_at + Vector3(0, LIFT_BAY_HIGH - 0.06, 0), _shell("seal"))
	deck.name = "LiftDeck"
	var posts := Node3D.new()
	posts.name = "LiftPosts"
	deck.add_child(posts)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			posts.add_child(_part(Vector3(0.14, 1.5, 0.14), Vector3(sx * (LIFT_DECK.x * 0.5 + 0.05), 0.75 - LIFT_BAY_HIGH + 0.06,
					sz * (LIFT_DECK.y * 0.5 - 0.15)), hazard))
	if _kit_piece("garage_lift", Transform3D(Basis.IDENTITY, lift_at), deck):
		posts.visible = false
	# The roll-up door in its hazard frame on the back wall.
	var door := Node3D.new()
	door.name = "RollDoor"
	door.position = Vector3(0, 0, back)
	_target().add_child(door)
	door.add_child(_part(Vector3(DOOR_WIDE, 3.6, 0.04), Vector3(0, 1.8, 0.03), Color(0.3, 0.31, 0.33)))
	for side: float in [-1.0, 1.0]:
		door.add_child(_part(Vector3(0.28, 3.9, 0.16), Vector3(side * (DOOR_WIDE * 0.5 + 0.14), 1.95, 0.08), hazard))
	door.add_child(_part(Vector3(DOOR_WIDE + 0.56, 0.3, 0.16), Vector3(0, 3.8, 0.08), hazard))
	if _kit_piece("garage_door", Transform3D.IDENTITY, null, door):
		for child in door.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
	# The tool wall and its chest on the left-hand wall, between the bays.
	var chest := _box(Vector3(0.55, 1.0, 1.2), TOOL_WALL + Vector3(0.3, 0.5, -0.2), _shell("seal"))
	chest.name = "ToolChest"
	var board := _part(Vector3(0.04, 1.3, 2.6), TOOL_WALL + Vector3(0.03, 1.8, 0), dark)
	board.name = "ToolBoard"
	_target().add_child(board)
	if _kit_piece("garage_tool_wall", _spot(TOOL_WALL, PI / 2.0), chest):
		board.visible = false
	# Tire stacks in the back right corner.
	var tires := _box(Vector3(0.75, 1.0, 1.55), TIRES + Vector3(0, 0.5, 0), _shell("seal"))
	tires.name = "Tires"
	_kit_piece("garage_tires", _spot(TIRES, -PI / 2.0), tires)
	# The lane: a dashed line down the middle from the way in to the door,
	# and a stripe across in front of the door.
	var lane := Node3D.new()
	lane.name = "Lane"
	_target().add_child(lane)
	for n in 5:
		lane.add_child(_part(Vector3(0.12, 0.012, 0.9), Vector3(0, 0.006, -1.4 - 1.6 * float(n)), hazard))
	lane.add_child(_part(Vector3(DOOR_WIDE, 0.012, 0.15), Vector3(0, 0.006, back + 0.6), hazard))
	if Look.enabled:
		var lamp := Look.lamp(Color(0.95, 0.96, 1.0), 1.4, 4.5)
		lamp.position = bay + Vector3(0, 3.2, 0)
		_target().add_child(lamp)


## The lit plate at a garage bay's foot naming the vehicle parked in it,
## under `display`, on the floor however high the bay is.
func _bay_plate(display: Display) -> void:
	var plate := Node3D.new()
	plate.name = "BayPlate"
	plate.position = Vector3(0, -display.position.y, 1.95)
	display.add_child(plate)
	var post := _part(Vector3(0.1, 0.6, 0.1), Vector3(0, 0.3, 0), Color(0.12, 0.12, 0.13))
	plate.add_child(post)
	var face := _part(Vector3(0.84, 0.44, 0.05), Vector3(0, 0.68, 0), Color(0.1, 0.1, 0.11))
	face.rotation.x = -deg_to_rad(35.0)
	plate.add_child(face)
	if Look.enabled:
		var piece := Look.base_kit("garage_bay_plate", _kit_surfaces())
		if piece != null:
			post.visible = false
			face.visible = false
			plate.add_child(piece)
	var title := _label(ItemDB.item_name(display.item_id).to_upper(), Color(1.0, 0.85, 0.65), 0.08)
	title.name = "Name"
	title.outline_size = 0
	title.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	title.width = 700.0
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.rotation.x = -deg_to_rad(35.0)
	title.position = Vector3(0, 0.7, 0.06)
	plate.add_child(title)
	if display.equipped:
		var bar := _part(Vector3(0.6, 0.02, 0.01), Vector3(0, 0.55, 0.13), Color(1.0, 0.62, 0.22), true)
		bar.rotation.x = -deg_to_rad(35.0)
		plate.add_child(bar)


## The firing range: a long hall behind the back wall. Past the firing line
## your weapons are free and never run dry, and targets stand, slide and fly
## at set distances. A board over the lane keeps score. Nothing here is real:
## no damage is dealt and no mastery is earned (only use in a world pays).
## The right side wall has the doorway to the sparring room (`spar_room.gd`).
func _build_range() -> void:
	var wall_mat := _shell("wall")
	var wall_z := range_from()
	var width := range_size.x
	var y := range_size.y
	var length := range_size.z
	var mid_z := -wall_z - length * 0.5
	_floor(Vector2(width, length), Vector3(0, 0, mid_z))
	_ceiling(Vector2(width, length), Vector3(0, 0, mid_z), y)
	# The end wall, with the door out to the flight course near its left end.
	var end_z := -wall_z - length - 0.25
	var door_x := course_door.x
	var door_w := course_door.y
	var left := (door_x - door_w * 0.5) - (-width * 0.5 - 0.5)
	var right := (width * 0.5 + 0.5) - (door_x + door_w * 0.5)
	_wall(Vector3(left, y, 0.5), Vector3(-width * 0.5 - 0.5 + left * 0.5, y * 0.5, end_z), Vector3.BACK)
	_wall(Vector3(right, y, 0.5), Vector3(width * 0.5 + 0.5 - right * 0.5, y * 0.5, end_z), Vector3.BACK)
	_wall(Vector3(door_w, y - course_door.z, 0.5), Vector3(door_x, (y + course_door.z) * 0.5, end_z), Vector3.ZERO)
	_wall(Vector3(0.5, y, length), Vector3(-width * 0.5 - 0.25, y * 0.5, mid_z), Vector3.RIGHT)
	_wall_run(Vector3(width * 0.5 + 0.25, 0, mid_z), Vector3(0, 0, 1), length,
			[Vector2(length * 0.5 - spar_door.x, spar_door.y)], spar_door.z, Vector3.LEFT, y)
	# The near wall: the back rooms' back walls either side, the end of the
	# corridor with the door in it, and over all of them the wall goes on up.
	var near := -wall_z + 0.25
	_wall_run(Vector3(0, 0, near), Vector3(1, 0, 0), corridor.x, [Vector2(0.0, range_door.x)], range_door.y, Vector3.BACK)
	_wall(Vector3(width + 1.0, y - socket_size.y, 0.5), Vector3(0, (y + socket_size.y) * 0.5, near), Vector3.ZERO)
	# Panelled on the range's side either side of the door.
	var piece := (width - range_door.x) * 0.5
	for side: float in [-1.0, 1.0]:
		_trim(Vector3(piece, socket_size.y, 0.5), Vector3(side * (range_door.x * 0.5 + piece * 0.5), socket_size.y * 0.5, near), Vector3.FORWARD)
	var accent := Color(1.0, 0.62, 0.22)
	var line_z := -wall_z - firing_line
	# The firing line: a counter either side of a gap to walk through, and a
	# stripe on the floor.
	var counter := (width - 3.0) * 0.5
	for side: float in [-1.0, 1.0]:
		_box(Vector3(counter, 1.0, 0.5), Vector3(side * (1.5 + counter * 0.5), 0.5, line_z), wall_mat)
	var stripe := _part(Vector3(width, 0.03, 0.12), Vector3(0, 0.02, line_z - 0.4), accent, true)
	stripe.name = "FiringLine"
	add_child(stripe)
	# Distance marks down the lane, every 5 m.
	for metres: int in range(5, int(length - firing_line), 5):
		var mark := _part(Vector3(width, 0.02, 0.06), Vector3(0, 0.015, line_z - float(metres)), Color(0.75, 0.75, 0.72))
		add_child(mark)
		var number := _label("%d m" % metres, Color(0.85, 0.85, 0.8), 0.25)
		number.position = Vector3(-width * 0.5 + 0.4, 0.05, line_z - float(metres))
		number.rotation.x = -PI / 2.0
		add_child(number)
	# The corridor's name plate in the hub, over its way in.
	range_sign = _name_plate("Firing range", _spot(Vector3(0, 0, -room_size.z * 0.5 - 0.5), 0.0), accent, corridor.y)
	range_sign.name = "RangeSign"
	add_child(range_sign)
	# The scoreboard: a screen hung over the lane on two rods, facing the
	# line, with the score written on it.
	var board := Node3D.new()
	board.name = "ScoreBoard"
	board.position = Vector3(0, 4.2, line_z - 4.0)
	add_child(board)
	board.add_child(_part(Vector3(4.2, 1.15, 0.12), Vector3(0, 0, -0.08), Color(0.1, 0.11, 0.12)))
	board.add_child(_part(Vector3(4.0, 0.98, 0.02), Vector3(0, 0, -0.01), Color(0.02, 0.05, 0.07), true))
	board.add_child(_part(Vector3(4.2, 0.04, 0.03), Vector3(0, -0.6, 0.0), accent, true))
	for x: float in [-1.6, 1.6]:
		board.add_child(_part(Vector3(0.05, y - 4.8, 0.05), Vector3(x, (y - 4.2) * 0.5 + 0.3, -0.08), Color(0.3, 0.31, 0.33)))
	range_board = _label("", Color(0.6, 0.95, 1.0), 0.17)
	range_board.name = "RangeBoard"
	range_board.outline_size = 0
	range_board.position = Vector3(0, 0, 0.02)
	board.add_child(range_board)
	_update_board()
	_build_targets(line_z)
	if Look.enabled:
		for at_z: float in [-wall_z - 3.0, line_z, line_z - 12.0, line_z - 24.0, line_z - 36.0]:
			var light := Look.lamp(_lit(Color(1.0, 0.94, 0.85)), 3.5, 14.0)
			light.position = Vector3(0, y - 1.0, at_z)
			add_child(light)


## The starter bunker's test lane: bare concrete behind the back wall's door,
## 3 m wide and about 15 m long, with a waist-high counter to shoot over and
## three plates that drop when hit and stand again, at set distances from the
## counter, and a small board on the end wall that counts hits. It sits in
## the range's own hall, so the weapons are free there like on the range
## (`in_range`), but it is sealed at its far end by the firing range's
## bulkhead; buying the range clears all of this. Nothing here is real damage.
func _build_test_lane() -> void:
	var width := lane_size.x
	var height := lane_size.y
	var length := lane_size.z
	var start := -range_from()
	var mid := start - length * 0.5
	var end := start - length
	var accent := Color(1.0, 0.62, 0.22)
	var first := get_child_count()
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(0.5, height, length), Vector3(side * (width * 0.5 + 0.25), height * 0.5, mid), Vector3(-side, 0, 0))
	_ceiling(Vector2(width, length), Vector3(0, 0, mid), height)
	# Bare concrete over the range's floor marks.
	add_child(_part(Vector3(width, 0.04, length), Vector3(0, 0.02, mid), Color(0.38, 0.38, 0.37)))
	var line_z := start - lane_counter
	_box(Vector3(width, 1.0, 0.5), Vector3(0, 0.5, line_z), _shell("wall"))
	add_child(_part(Vector3(width, 0.04, 0.6), Vector3(0, 1.02, line_z), accent, true))
	var plate_x: Array[float] = [-0.8, 0.8, -0.8]
	for i in lane_plates.size():
		var metres := lane_plates[i]
		var at := Vector3(plate_x[i % plate_x.size()], 0, line_z - metres)
		var target := _make_target("plate", at)
		target.pop_time = lane_pop
		target.name = "LanePlate_%d" % i
		add_child(target)
		lane_targets.append(target)
		var number := _label("%d m" % int(metres), Color(0.85, 0.85, 0.8), 0.25)
		number.position = Vector3(-width * 0.5 + 0.5, 0.06, line_z - metres)
		number.rotation.x = -PI / 2.0
		add_child(number)
	var board := Node3D.new()
	board.name = "LaneBoard"
	board.position = Vector3(0, 2.95, end + 0.08)
	board.add_child(_part(Vector3(2.4, 0.55, 0.05), Vector3(0, 0, -0.03), Color(0.1, 0.11, 0.12)))
	board.add_child(_part(Vector3(2.28, 0.45, 0.02), Vector3(0, 0, 0.0), Color(0.02, 0.05, 0.07), true))
	lane_board = _label("", Color(0.6, 0.95, 1.0), 0.12)
	lane_board.name = "LaneScore"
	lane_board.outline_size = 0
	lane_board.position = Vector3(0, 0, 0.02)
	board.add_child(lane_board)
	add_child(board)
	_update_lane_board()
	if Look.enabled:
		var light := Look.lamp(_lit(Color(1.0, 0.94, 0.85)), 3.0, 10.0)
		light.position = Vector3(0, height - 0.4, mid)
		add_child(light)
	# All of it goes with the upgrade: one node to clear.
	var lane := Node3D.new()
	lane.name = "TestLane"
	for node in get_children().slice(first):
		remove_child(node)
		lane.add_child(node)
	_keep(lane)
	_add_bulkhead("firing_range", _spot(Vector3(0, 0, end - 0.25), 0.0), "slab", Vector2(width, height))


## The flight course's yard past the range: a tall hangar, walls and roof,
## the climb tower with its ramp, the gap to the second tower, the sprint
## to the finish, and the board at the start that times each run.
func _build_course() -> void:
	var start := _course_z()
	var w := course_size.x
	var h := course_size.y
	var length := course_size.z
	var mid := start - length * 0.5
	var accent := Color(0.45, 0.85, 1.0)
	_floor(Vector2(w, length), Vector3(0, 0, mid))
	_wall(Vector3(w + 1.0, h, 0.5), Vector3(0, h * 0.5, start - length - 0.25), Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(0.5, h, length), Vector3(side * (w * 0.5 + 0.25), h * 0.5, mid), Vector3(-side, 0, 0))
	# The range's end wall closes the yard's near end either side of the door;
	# past the range's width the yard is closed by a wall of its own.
	var reach := (w - range_size.x) * 0.5
	for side: float in [-1.0, 1.0]:
		_wall(Vector3(reach, h, 0.5), Vector3(side * (range_size.x * 0.5 + 0.5 + reach * 0.5), h * 0.5, start + 0.25), Vector3.FORWARD)
	# Over the range's roof the yard's own wall goes on up, and a hangar roof
	# closes the top (Caleb's call: contained, never open onto the dark).
	# It stands well over every rig's ceiling, so flying in the yard never
	# counts as under a roof (`Actor.roof_reach`).
	var over := h - range_size.y
	_wall(Vector3(range_size.x + 1.0, over, 0.5), Vector3(0, range_size.y + over * 0.5, start + 0.25), Vector3.FORWARD)
	_ceiling(Vector2(w + 1.0, length + 0.5), Vector3(0, 0, mid), h)
	await _step()
	var marks := course_marks()
	var tx := _tower_x()
	var tower := _shell("wall")
	for at: float in [marks.tower_a, marks.tower_b]:
		var block := _box(course_tower, Vector3(tx, course_tower.y * 0.5, at), tower)
		block.name = "CourseTower"
	# The ramp up the first tower's side, for rigs that cannot climb.
	var rise := course_tower.y
	var run := rise / tan(deg_to_rad(34.0))
	var slope := sqrt(rise * rise + run * run)
	var ramp := _box(Vector3(slope, 0.4, 3.0), Vector3(tx - course_tower.x * 0.5 - run * 0.5, rise * 0.5 - 0.2, marks.tower_a), tower)
	ramp.name = "CourseRamp"
	ramp.rotation.z = atan2(rise, run)
	for line: Array in [["START", marks.start], ["FINISH", marks.finish]]:
		add_child(_part(Vector3(w, 0.03, 0.2), Vector3(0, 0.02, line[1]), accent, true))
		var word := _label(line[0], accent, 0.5)
		word.position = Vector3(0, 0.05, line[1] + 0.8)
		word.rotation.x = -PI / 2.0
		add_child(word)
	for stage: Array in [["CLIMB", marks.tower_a], ["GAP", (marks.tower_a + marks.tower_b) * 0.5],
			["SPRINT", marks.tower_b - course_tower.z * 0.5 - course_sprint * 0.5]]:
		var word := _label(stage[0], accent, 0.4)
		# On the towers' side, over their tops: the drills have the other wall.
		word.position = Vector3(w * 0.5 - 0.06, 10.5, stage[1])
		word.rotation.y = -PI / 2.0
		add_child(word)
	var title := _label("FLIGHT COURSE", accent, 0.36)
	# Over the door, on the range's side of its end wall.
	title.position = Vector3(course_door.x, course_door.z + 0.5, start + 0.56)
	add_child(title)
	# The board: hung over the yard just past the start, facing the way in.
	var board := Node3D.new()
	board.name = "CourseBoard"
	board.position = Vector3(-7.5, 3.4, marks.start - 3.0)
	add_child(board)
	board.add_child(_part(Vector3(6.2, 1.3, 0.12), Vector3(0, 0, -0.08), Color(0.1, 0.11, 0.12)))
	board.add_child(_part(Vector3(6.0, 1.12, 0.02), Vector3(0, 0, -0.01), Color(0.02, 0.05, 0.07), true))
	for x: float in [-2.6, 2.6]:
		board.add_child(_part(Vector3(0.05, 3.4, 0.05), Vector3(x, -1.7, -0.08), Color(0.3, 0.31, 0.33)))
	course_board = _label("", Color(0.6, 0.95, 1.0), 0.16)
	course_board.name = "CourseText"
	course_board.outline_size = 0
	course_board.position = Vector3(0, 0, 0.02)
	board.add_child(course_board)
	_update_course_board()
	await _step()
	drills = FlightDrills.new()
	drills.setup(self, marks.start)
	await _step()
	runs = FlightRuns.new()
	runs.setup(self, marks.start)
	if Look.enabled:
		for at_z: float in [marks.start, marks.tower_a, marks.tower_b, marks.finish, marks.finish - 40.0]:
			var light := Look.lamp(Color(0.85, 0.92, 1.0), 4.0, 22.0)
			light.position = Vector3(0, 9.0, at_z)
			add_child(light)
			var high := Look.lamp(Color(0.8, 0.9, 1.0), 3.0, h + 10.0)
			high.position = Vector3(0, h - 3.0, at_z)
			add_child(high)


## Standing plates at 10, 20, 30 and 40 m, sliders at 15 and 35 m, and drones
## circling high up at 14 to 30 m for shooting from a rig.
func _build_targets(line_z: float) -> void:
	var specs := [
		{"at": Vector3(-3.0, 0, line_z - 10.0), "kind": "plate"},
		{"at": Vector3(3.0, 0, line_z - 20.0), "kind": "plate"},
		{"at": Vector3(-2.0, 0, line_z - 30.0), "kind": "plate"},
		{"at": Vector3(0.0, 0, line_z - 40.0), "kind": "plate"},
		{"at": Vector3(0.0, 0, line_z - 15.0), "kind": "slider"},
		{"at": Vector3(0.0, 0, line_z - 35.0), "kind": "slider"},
		{"at": Vector3(0.0, 6.0, line_z - 18.0), "kind": "drone", "phase": 0.0},
		{"at": Vector3(0.0, 7.0, line_z - 26.0), "kind": "drone", "phase": TAU / 3.0},
		{"at": Vector3(0.0, 5.0, line_z - 14.0), "kind": "drone", "phase": TAU * 2.0 / 3.0},
		{"at": Vector3(0.0, 7.0, line_z - 30.0), "kind": "drone", "phase": TAU / 2.0},
	]
	for spec: Dictionary in specs:
		var target := _make_target(spec["kind"], spec["at"], spec.get("phase", 0.0))
		target.name = "Target_%s_%d" % [target.kind, targets.size()]
		add_child(target)
		targets.append(target)


## One range target of this kind standing (or flying) at `at`: a plate on a
## post or a drone, with its collision. The caller names it and adds it.
## `drone_size` is how many times the range's own a drone is.
func _make_target(kind: String, at: Vector3, phase := 0.0, drone_size := 1.0) -> RangeTarget:
	var target := RangeTarget.new()
	target.kind = kind
	target.home = at
	target.phase = phase
	target.position = at
	var face := Color(0.95, 0.9, 0.8)
	var size := Vector3(0.8, 1.6, 0.1)
	var centre := Vector3(0, 1.3, 0)
	if kind == "drone":
		size = Vector3(0.7, 0.3, 0.7) * drone_size
		centre = Vector3.ZERO
		face = Color(0.4, 0.9, 1.0)
	else:
		target.add_child(_part(Vector3(0.08, 0.5, 0.08), Vector3(0, 0.25, 0), Color(0.3, 0.3, 0.32)))
	target.size = size
	target.centre = centre
	target.plate = _part(size, centre, face, kind == "drone")
	target.add_child(target.plate)
	if kind != "drone":
		# Rings on the plate, so a hit near the middle reads as one.
		target.add_child(_part(Vector3(0.4, 0.4, 0.02), centre + Vector3(0, 0.2, 0.06), Color(0.8, 0.25, 0.2)))
		target.add_child(_part(Vector3(0.14, 0.14, 0.03), centre + Vector3(0, 0.2, 0.07), Color(0.95, 0.9, 0.8)))
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = centre
	target.add_child(col)
	return target


func _box(size: Vector3, at: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = mesh
	body.add_child(mesh_node)
	_target().add_child(body)
	return body


## Where the shell's builders put what they make: the room being built
## (`_into`, in that room's own space) or the base itself.
func _target() -> Node3D:
	return _into if _into != null else self


## How each finish (`BasePlan.FINISHES`) dresses the shell: the surface of
## each part, the colours of its seams, beams, ribs and kick plates, the
## ceiling panels' light and the lamps' (null keeps each lamp its own).
## "strip" lights the kick plate in that colour, and "accent" is the lit
## trim the hub's "finish" upgrade runs round it.
const FINISH_LOOKS := {
	"steel": {
		"floor": {"tint": Color(0.6, 0.62, 0.66), "grime": 0.3, "wear": 0.3, "scale": 0.5, "metal": 0.1, "rough_mult": 1.5},
		"ceiling": {"tint": Color(0.42, 0.44, 0.47), "grime": 0.2, "wear": 0.2, "scale": 0.5, "metal": 0.1, "rough_mult": 1.4},
		"seal": {"tint": Color(0.42, 0.43, 0.46), "grime": 0.3, "wear": 0.25, "scale": 0.4, "metal": 0.15, "rough_mult": 1.3},
		"skirt": {"tint": Color(0.50, 0.52, 0.56), "grime": 0.3, "wear": 0.25, "scale": 0.4, "metal": 0.15, "rough_mult": 1.3},
		"wall": {"tint": Color(0.88, 0.91, 0.95), "grime": 0.05, "wear": 0.2, "scale": 0.4, "metal": 0.15, "rough_mult": 1.3},
		"seam": Color(0.14, 0.15, 0.17), "beam": Color(0.2, 0.21, 0.23), "rib": Color(0.3, 0.32, 0.35),
		"kick": Color(0.18, 0.19, 0.21), "glow": Color(0.92, 0.95, 1.0), "lamp": null, "strip": null, "accent": Color(0.45, 0.9, 1.0)},
	"gunmetal": {
		"floor": {"tint": Color(0.26, 0.29, 0.33), "grime": 0.2, "wear": 0.3, "scale": 0.5, "metal": 0.35, "rough_mult": 1.1},
		"ceiling": {"tint": Color(0.17, 0.19, 0.22), "grime": 0.1, "wear": 0.2, "scale": 0.5, "metal": 0.3, "rough_mult": 1.1},
		"seal": {"tint": Color(0.2, 0.22, 0.26), "grime": 0.2, "wear": 0.25, "scale": 0.4, "metal": 0.35, "rough_mult": 1.0},
		"skirt": {"tint": Color(0.20, 0.22, 0.26), "grime": 0.2, "wear": 0.25, "scale": 0.4, "metal": 0.35, "rough_mult": 1.0},
		"wall": {"tint": Color(0.32, 0.35, 0.4), "grime": 0.1, "wear": 0.2, "scale": 0.4, "metal": 0.35, "rough_mult": 1.0},
		"seam": Color(0.07, 0.08, 0.1), "beam": Color(0.11, 0.12, 0.14), "rib": Color(0.16, 0.18, 0.21),
		"kick": Color(0.09, 0.1, 0.12), "glow": Color(0.62, 0.84, 1.0), "lamp": Color(0.72, 0.86, 1.0), "strip": null, "accent": Color(0.45, 0.8, 1.0)},
	"ceramic": {
		"floor": {"tint": Color(0.8, 0.81, 0.82), "grime": 0.05, "wear": 0.3, "scale": 0.5, "metal": 0.0, "rough_mult": 0.9},
		"ceiling": {"tint": Color(0.86, 0.87, 0.88), "grime": 0.0, "wear": 0.2, "scale": 0.5, "metal": 0.0, "rough_mult": 1.0},
		"seal": {"tint": Color(0.7, 0.72, 0.74), "grime": 0.05, "wear": 0.25, "scale": 0.4, "metal": 0.0, "rough_mult": 0.9},
		"skirt": {"tint": Color(0.70, 0.72, 0.74), "grime": 0.05, "wear": 0.25, "scale": 0.4, "metal": 0.0, "rough_mult": 0.9},
		"wall": {"tint": Color(0.92, 0.93, 0.94), "grime": 0.0, "wear": 0.2, "scale": 0.4, "metal": 0.0, "rough_mult": 0.9},
		"seam": Color(0.4, 0.42, 0.45), "beam": Color(0.7, 0.72, 0.74), "rib": Color(0.6, 0.63, 0.66),
		"kick": Color(0.36, 0.38, 0.41), "glow": Color(0.97, 0.99, 1.0), "lamp": Color(0.95, 0.98, 1.0), "strip": null, "accent": Color(0.45, 0.9, 1.0)},
	"brass": {
		"floor": {"tint": Color(0.42, 0.37, 0.31), "grime": 0.3, "wear": 0.3, "scale": 0.5, "metal": 0.25, "rough_mult": 1.3},
		"ceiling": {"tint": Color(0.3, 0.27, 0.23), "grime": 0.2, "wear": 0.2, "scale": 0.5, "metal": 0.2, "rough_mult": 1.3},
		"seal": {"tint": Color(0.36, 0.32, 0.27), "grime": 0.3, "wear": 0.25, "scale": 0.4, "metal": 0.25, "rough_mult": 1.2},
		"skirt": {"tint": Color(0.36, 0.32, 0.27), "grime": 0.3, "wear": 0.25, "scale": 0.4, "metal": 0.25, "rough_mult": 1.2},
		"wall": {"tint": Color(0.53, 0.48, 0.41), "grime": 0.2, "wear": 0.2, "scale": 0.4, "metal": 0.25, "rough_mult": 1.2},
		"seam": Color(0.2, 0.16, 0.11), "beam": Color(0.24, 0.2, 0.15), "rib": Color(0.72, 0.55, 0.27),
		"kick": Color(0.55, 0.41, 0.2), "glow": Color(1.0, 0.88, 0.68), "lamp": Color(1.0, 0.82, 0.58), "strip": null, "accent": Color(1.0, 0.72, 0.35)},
	"blackout": {
		"floor": {"tint": Color(0.11, 0.11, 0.12), "grime": 0.1, "wear": 0.3, "scale": 0.5, "metal": 0.05, "rough_mult": 1.6},
		"ceiling": {"tint": Color(0.08, 0.08, 0.09), "grime": 0.0, "wear": 0.2, "scale": 0.5, "metal": 0.05, "rough_mult": 1.6},
		"seal": {"tint": Color(0.1, 0.1, 0.11), "grime": 0.1, "wear": 0.25, "scale": 0.4, "metal": 0.05, "rough_mult": 1.5},
		"skirt": {"tint": Color(0.10, 0.10, 0.11), "grime": 0.1, "wear": 0.25, "scale": 0.4, "metal": 0.05, "rough_mult": 1.5},
		"wall": {"tint": Color(0.14, 0.14, 0.15), "grime": 0.05, "wear": 0.2, "scale": 0.4, "metal": 0.05, "rough_mult": 1.5},
		"seam": Color(0.04, 0.04, 0.05), "beam": Color(0.06, 0.06, 0.07), "rib": Color(0.08, 0.08, 0.09),
		"kick": Color(1.0, 0.32, 0.48), "glow": Color(1.0, 0.55, 0.66), "lamp": Color(1.0, 0.78, 0.84), "strip": Color(1.0, 0.32, 0.48), "accent": Color(1.0, 0.35, 0.5)},
}


## The look of the finish being built in.
func _finish_look() -> Dictionary:
	return FINISH_LOOKS.get(_finish, FINISH_LOOKS["steel"])


## The finish an area (`BasePlan.areas`: the hub or a room) wears.
func area_finish(area: String) -> String:
	return str(base_plan.get("finishes", {}).get(area, "steel"))


## A lamp's colour in the finish being built in: its own, or the finish's.
func _lit(own: Color) -> Color:
	var tint: Variant = _finish_look()["lamp"]
	return own if tint == null else tint


## The base's shell is steel, not rock, in the finish being built in: plated
## floors, panelled walls between ribs and a ceiling grid. One material for
## each part.
func _shell(part: String) -> Material:
	var look := _finish_look()
	return Look.surface("metal", look.get(part, look["wall"]))


## A plated floor `size` across (x, z) centred on `at`, its top at y 0, with a
## seam every `plate_size` metres.
func _floor(size: Vector2, at: Vector3) -> void:
	_box(Vector3(size.x, 0.5, size.y), at + Vector3(0, -0.25, 0), _shell("floor"))
	var seam: Color = _finish_look()["seam"]
	var x := -size.x * 0.5 + plate_size
	while x < size.x * 0.5 - 0.1:
		_target().add_child(_part(Vector3(0.035, 0.008, size.y), at + Vector3(x, 0.004, 0), seam))
		x += plate_size
	var z := -size.y * 0.5 + plate_size
	while z < size.y * 0.5 - 0.1:
		_target().add_child(_part(Vector3(size.x, 0.008, 0.035), at + Vector3(0, 0.004, z), seam))
		z += plate_size


## A ceiling over a space `size` across centred on `at`, `height` up: a grid of
## beams with a light panel in every other bay of it.
func _ceiling(size: Vector2, at: Vector3, height: float) -> void:
	_box(Vector3(size.x, 0.5, size.y), at + Vector3(0, height + 0.25, 0), _shell("ceiling"))
	var beam: Color = _finish_look()["beam"]
	var glow: Color = _finish_look()["glow"]
	var cols := maxi(1, int(round(size.x / beam_spacing)))
	var rows := maxi(1, int(round(size.y / beam_spacing)))
	var step := Vector2(size.x / cols, size.y / rows)
	for i in range(1, cols):
		_target().add_child(_part(Vector3(0.16, 0.2, size.y), at + Vector3(-size.x * 0.5 + step.x * i, height - 0.1, 0), beam))
	for j in range(1, rows):
		_target().add_child(_part(Vector3(size.x, 0.2, 0.16), at + Vector3(0, height - 0.1, -size.y * 0.5 + step.y * j), beam))
	for i in cols:
		for j in rows:
			if (i + j) % 2 == 0:
				var centre := Vector3(-size.x * 0.5 + step.x * (i + 0.5), height - 0.02, -size.y * 0.5 + step.y * (j + 0.5))
				_target().add_child(_part(Vector3(minf(step.x * 0.5, 1.6), 0.03, minf(step.y * 0.3, 0.6)), at + centre, glow, true))


## A wall: a box like `_box`, panelled on the face toward `inward` (a unit
## axis, or zero for a wall that shows no face) with ribs every
## `rib_spacing` metres, a kick plate at the floor and a rail at the top.
## `clear` keeps the ribs out of what stands on the wall (`_trim`).
func _wall(size: Vector3, at: Vector3, inward: Vector3, clear: Array[Vector2] = []) -> void:
	_box(size, at, _shell("wall"))
	_trim(size, at, inward, clear)


## The panelling `_wall` puts on a wall `size` big centred on `at`, on its
## face toward `inward`, without the wall itself: for a face of a wall built
## by someone else (the hub's wall seen from a room). Every part stands a
## little off the face, and the ribs further than the kick plate and rail,
## so no two faces share a plane. A darker wainscot runs along its foot.
## `clear` are the spans of the wall (from, to along it, x or z in the space
## it is built in) that a window, a door or furniture takes up: no rib runs
## there, so none cuts through what stands on the wall.
func _trim(size: Vector3, at: Vector3, inward: Vector3, clear: Array[Vector2] = []) -> void:
	if inward == Vector3.ZERO:
		return
	var along_x := absf(inward.z) > 0.5
	var length := size.x if along_x else size.z
	var depth := (size.z if along_x else size.x) * 0.5
	var face := at + inward * depth
	var bottom := at.y - size.y * 0.5
	var rib: Color = _finish_look()["rib"]
	var kick: Color = _finish_look()["kick"]
	var strip: Variant = _finish_look()["strip"]
	var span := func(long: float, high: float, thick: float) -> Vector3:
		return Vector3(long, high, thick) if along_x else Vector3(thick, high, long)
	_target().add_child(_part(span.call(length, 0.25 if strip == null else 0.06, 0.06), face + inward * 0.03 + Vector3(0, bottom + (0.125 if strip == null else 0.2) - at.y, 0), kick, strip != null))
	_target().add_child(_part(span.call(length, 0.12, 0.06), face + inward * 0.03 + Vector3(0, bottom + size.y - 0.3 - at.y, 0), rib))
	if size.y > WAINSCOT + 1.0 and length > 0.5:
		var skirt := _part(span.call(length, WAINSCOT, 0.02), face + inward * 0.01 + Vector3(0, bottom + WAINSCOT * 0.5 - at.y, 0), rib)
		skirt.material_override = _shell("skirt")
		_target().add_child(skirt)
		_target().add_child(_part(span.call(length, 0.03, 0.04), face + inward * 0.02 + Vector3(0, bottom + WAINSCOT - at.y, 0), rib))
	var count := int(floor(length / rib_spacing))
	if count < 1:
		return
	var gap := length / float(count + 1)
	for i in range(1, count + 1):
		var offset := -length * 0.5 + gap * i
		var rib_at := face + inward * 0.04 + (Vector3(offset, 0, 0) if along_x else Vector3(0, 0, offset))
		if not rib_clear((at.x if along_x else at.z) + offset, clear):
			_target().add_child(_part(span.call(0.16, size.y - 0.4, 0.08), rib_at + Vector3(0, 0.05, 0), rib))


## True where a rib `along` a wall would run into one of its `clear` spans.
static func rib_clear(along: float, clear: Array[Vector2]) -> bool:
	for span in clear:
		if along > span.x - 0.1 and along < span.y + 0.1:
			return true
	return false


## How high the darker band along a wall's foot is (`_trim`).
const WAINSCOT := 1.1


## What takes up a room's `wall` ("back", "left", "right") in its whole,
## free style, as `_trim` wants it: x along the back wall and z along the
## sides, in the room's space.
func wall_clear(room: String, wall: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not room_open(room):
		return out
	match [room_style(room), wall]:
		["bays", "back"]:
			out.append(_span(0.0, DOOR_WIDE + 0.6))
		["bays", "left"]:
			out.append(_span(TOOL_WALL.z, 2.7))
		["stands", "back"]:
			out.append(_span(-0.4, 7.8))
		["stands", "left"]:
			out.append(_span(CUBBY.z, CUBBY_CELL.x * 3.0 + 0.2))
		["consoles", "back"]:
			out.append(_span(0.0, TRADER_COUNTER.x + 0.4))
		["consoles", "left"]:
			out.append(_span(RECORDS_Z, RECORDS_WALL.x + 0.2))
			out.append(_span(WARDROBE_Z, WARDROBE_BOOTH.y))
		["den", "back"]:
			out.append(_span(0.0, DEN_WINDOW.x + 0.4))
		["den", "left"]:
			out.append(_span(DEN_BAR_Z, DEN_BAR_COUNTER.z))
		["den", "right"]:
			out.append(_span(DEN_SHELVES_Z, 2.4))
			out.append(_span(DEN_SCREEN_Z, DEN_SCREEN.x + 0.2))
	return out


## The span `wide` round `middle`, as (from, to).
static func _span(middle: float, wide: float) -> Vector2:
	return Vector2(middle - wide * 0.5, middle + wide * 0.5)


## Where each ready pad's middle is, in the base's space: a row before the
## war table (`READY_PAD_OUT` past its near edge, `READY_PAD_GAP` apart), or
## an arc round the near side of the round one (`READY_ARC`).
func ready_pad_spots() -> Array[Vector3]:
	var table := war_transform()
	var out := war_table_size(room_style("briefing")).y * 0.5 + READY_PAD_OUT
	var spots: Array[Vector3] = []
	for i in READY_PADS:
		if war_table_round(room_style("briefing")):
			# Round the round table's near side in an arc (`READY_ARC`).
			var angle := (float(i) - (READY_PADS - 1) * 0.5) * READY_ARC_STEP
			spots.append(table * Vector3(sin(angle) * READY_ARC, 0.0, cos(angle) * READY_ARC))
		else:
			spots.append(table * Vector3((float(i) - (READY_PADS - 1) * 0.5) * READY_PAD_GAP, 0.0, out))
	return spots


## The ready pads: a dark disc in the floor with a ring round it that lights
## in the pad's colour while someone stands on it, and a card over it,
## turned to face whoever looks, saying who that is and what they carry.
## Flat on the floor, so nothing stops you walking across them.
func _build_ready_pads() -> void:
	for old: Variant in ready_pads:
		if old != null and is_instance_valid(old):
			if old.get_parent():
				old.get_parent().remove_child(old)
			old.queue_free()
	ready_pads.clear()
	pad_standing.clear()
	var spots := ready_pad_spots()
	for i in spots.size():
		var pad := Node3D.new()
		pad.name = "ReadyPad_%d" % i
		pad.position = spots[i]
		var color: Color = READY_PAD_COLORS[i % READY_PAD_COLORS.size()]
		var disc := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = READY_PAD_RADIUS
		cyl.bottom_radius = READY_PAD_RADIUS
		cyl.height = 0.02
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.12, 0.13, 0.15)
		cyl.material = mat
		disc.mesh = cyl
		disc.position = Vector3(0, 0.012, 0)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pad.add_child(disc)
		var dim := _ring(READY_PAD_RADIUS, Vector3(0, 0.025, 0), Color(0.3, 0.31, 0.33), 0.025)
		dim.name = "Dim"
		pad.add_child(dim)
		var lit := _ring(READY_PAD_RADIUS, Vector3(0, 0.03, 0), color, 0.05)
		lit.name = "Lit"
		lit.visible = false
		pad.add_child(lit)
		var card := _label("", color.lightened(0.55), 0.1)
		card.name = "Card"
		card.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		card.double_sided = true
		card.position = Vector3(0, 2.35, 0)
		card.visible = false
		pad.add_child(card)
		add_child(pad)
		ready_pads.append(pad)
		pad_standing.append(null)


## Everyone in the base who can stand on a pad: the player now; squadmates
## when a visit is shared.
func pad_people() -> Array:
	var people := [player] if player != null and is_instance_valid(player) else []
	for who: Variant in guests.values():
		if who != null and is_instance_valid(who):
			people.append(who)
	return people


# --- Guests ------------------------------------------------------------------

## Someone else in this base with you online: a body named `shown_name`
## wearing `kit` (`worn_kit`), standing by the door until their game says
## where they are. Its look is the caller's to put on (view only).
## Whether a visitor may use this station in the base they visit: only the
## locker, as a guest locker (`guest_locker`).
func guest_may_use(station_id: String) -> bool:
	return read_only and guest_locker and station_id == "locker"


func add_guest(id: String, shown_name: String, kit: Array[String]) -> Actor:
	remove_guest(id)
	var actor := _new_player(spawn_point)
	# Heard and shown where they stand, not as this player's own.
	actor.is_player = false
	actor.name = "Guest_%s" % id.validate_node_name()
	actor.display_name = shown_name
	add_child(actor)
	Loadout.equip(actor, kit)
	Loadout.arrive_unarmed(actor)
	actor.set_meta("guest_kit", kit)
	_lock_guest(actor)
	guests[id] = actor
	return actor


## A guest changed what they wear: dressed in place, like your own body.
func refit_guest(id: String, kit: Array[String]) -> void:
	var actor: Variant = guests.get(id)
	if actor == null or not is_instance_valid(actor) or actor.get_meta("guest_kit", []) == kit:
		return
	Loadout.refit(actor, kit)
	actor.set_meta("guest_kit", kit)
	_lock_guest(actor)


func remove_guest(id: String) -> void:
	var actor: Variant = guests.get(id)
	guests.erase(id)
	_guest_goal.erase(id)
	if actor != null and is_instance_valid(actor):
		actor.queue_free()


## What a guest's game reports: where they stand in this base (base-local),
## how fast they move, and what they are doing (`ActorCommand.to_array`).
## Their body plays that command, so it walks, crouches, aims and emotes as
## they do, and is eased toward where they are (`_tick_guests`).
func guest_moved(id: String, at: Vector3, velocity: Vector3, command: Array) -> void:
	var actor: Variant = guests.get(id)
	if actor == null or not is_instance_valid(actor):
		return
	if spar != null and spar.in_bout(actor):
		# Their blows come with their report (`SparFight.take_report`).
		return
	(actor as Actor).cmd.apply_array(command)
	# A guest in the sit pose on one of the lounge's seats is held there,
	# not left to fall through the sofa.
	var sitting := (actor as Actor).cmd.emote == Emotes.number_of("sit") and _seat_at(to_global(at)) != null
	(actor as Actor).seated = sitting
	if sitting:
		(actor as Actor).seat_point = to_global(at)
	# Nothing a guest presses happens here: their shots, reaches and uses
	# are their own game's.
	_quiet_presses((actor as Actor).cmd)
	if not _guest_goal.has(id):
		(actor as Actor).position = at
	_guest_goal[id] = [at, velocity, Time.get_ticks_msec()]


## The lounge's seat whose sit point is within 0.4 m of `global_at`, or null.
func _seat_at(global_at: Vector3) -> Seat:
	for seat: Node in find_children("Seat*", "StaticBody3D", true, false):
		if seat is Seat and (seat as Seat).sit_point().distance_to(global_at) < 0.4:
			return seat
	return null


## How far from a base's middle a guest's reported position may be, in metres.
const GUEST_REACH := 120.0
## How fast a guest may be said to move, in m/s.
const GUEST_TOP_SPEED := 40.0


## A presence report (shared visits) as a client sent it, checked: a position near
## the base, a believable speed, and a command with nothing pressed (what a
## visitor presses happens only in their own game). [] if it is malformed.
static func clean_presence(data: Array) -> Array:
	if data.size() != 3 or typeof(data[0]) != TYPE_VECTOR3 or typeof(data[1]) != TYPE_VECTOR3 \
			or typeof(data[2]) != TYPE_ARRAY or (data[2] as Array).size() != ActorCommand.ARRAY_SIZE:
		return []
	var at: Vector3 = data[0]
	var speed: Vector3 = data[1]
	if not at.is_finite() or not speed.is_finite():
		return []
	at = Vector3(clampf(at.x, -GUEST_REACH, GUEST_REACH), clampf(at.y, -10.0, 40.0), clampf(at.z, -GUEST_REACH, GUEST_REACH))
	speed = speed.limit_length(GUEST_TOP_SPEED)
	var cmd := ActorCommand.new()
	cmd.apply_array(data[2])
	_quiet_presses(cmd)
	return [at, speed, cmd.to_array()]


static func _quiet_presses(cmd: ActorCommand) -> void:
	cmd.primary = false
	cmd.secondary = false
	cmd.primary_pressed = false
	cmd.secondary_pressed = false
	cmd.tertiary_pressed = false
	cmd.kick_pressed = false
	cmd.weapon_ability_pressed = false
	cmd.rig_special_pressed = false
	cmd.reload_pressed = false
	cmd.interact_pressed = false
	cmd.heal_pressed = false
	cmd.ability_pressed = false
	cmd.artifact_pressed = false
	cmd.visor_pressed = false
	cmd.jump_pressed = false
	cmd.sprint_pressed = false


func _lock_guest(actor: Actor) -> void:
	actor.weapons_locked = true
	actor.fire_safe = true


## Eases each guest toward where their game last put them, carried on by
## their speed for as long as that report is old (at most a third of a
## second), or puts them there when they are too far off.
func _tick_guests() -> void:
	for id: String in _guest_goal.keys():
		var actor: Variant = guests.get(id)
		if actor == null or not is_instance_valid(actor):
			_guest_goal.erase(id)
			continue
		var goal: Array = _guest_goal[id]
		var age := minf((Time.get_ticks_msec() - int(goal[2])) / 1000.0, 0.33)
		var want: Vector3 = goal[0] + goal[1] * age
		var gap := want - (actor as Actor).position
		if gap.length() > guest_snap:
			(actor as Actor).position = want
			(actor as Actor).velocity = goal[1]
		else:
			(actor as Actor).position += gap * 0.2


## The pad `actor` stands on, or -1.
func pad_of(actor: Actor) -> int:
	for i in pad_standing.size():
		if pad_standing[i] == actor:
			return i
	return -1


## Everyone standing on a pad, left to right.
func on_pads() -> Array:
	var standing := []
	for who: Variant in pad_standing:
		if who != null and is_instance_valid(who):
			standing.append(who)
	return standing


## Who stands on each pad now; a pad's ring and card change only when that
## does, or when what they carry does.
func _tick_ready_pads() -> void:
	if ready_pads.is_empty():
		return
	var people := pad_people()
	for i in ready_pads.size():
		var pad: Node3D = ready_pads[i]
		if not is_instance_valid(pad):
			continue
		var found: Variant = null
		for who: Variant in people:
			if who != null and is_instance_valid(who) and _stands_on(who, pad):
				found = who
				break
		var text := "" if found == null else pad_card(found)
		var card := pad.get_node("Card") as Label3D
		if pad_standing[i] == found and card.text == text:
			continue
		pad_standing[i] = found
		pad.get_node("Lit").visible = found != null
		pad.get_node("Dim").visible = found == null
		card.text = text
		card.visible = found != null


## Whether `actor` stands on `pad`.
func _stands_on(actor: Actor, pad: Node3D) -> bool:
	var at: Vector3 = to_local(actor.global_position) - pad.position
	return Vector2(at.x, at.z).length() <= READY_PAD_RADIUS and absf(at.y) < 1.0


## How many of everyone in the base stand on a ready pad now, and how many
## are in the base: [ready, all].
func ready_count() -> Array[int]:
	var people := pad_people()
	var ready := 0
	for who: Variant in people:
		for pad: Variant in ready_pads:
			if pad != null and is_instance_valid(pad) and _stands_on(who, pad):
				ready += 1
				break
	return [ready, people.size()]


## Whether a squad portal may open: "" once everyone in the base stands on a
## ready pad (Caleb's call), else why not.
func ready_check() -> String:
	var count := ready_count()
	if count[1] > 0 and count[0] >= count[1]:
		return ""
	if count[1] <= 1:
		return "Stand on a ready pad by the war table first"
	return "Everyone onto a ready pad first: %d of %d ready" % [count[0], count[1]]


## What a pad's card says about who stands on it: their name, the gun in
## their first weapon, their armor and how heavy a load they carry, then READY.
func pad_card(actor: Actor) -> String:
	return "%s\nREADY" % kit_lines(actor)


## Who `actor` is and what they carry, for a ready pad's card and the war
## table: their name, the gun in their first weapon, their armor and their
## load.
func kit_lines(actor: Actor) -> String:
	var who := actor.display_name if actor != player or owner_name != "" else "You"
	var gun := "No gun"
	for weapon: Variant in actor.weapons:
		if weapon != null and is_instance_valid(weapon):
			gun = (weapon as Weapon).display_name
			break
	var load := CarryLoad.tier(CarryLoad.of_actor(actor))
	return "%s\n%s  ·  %s\n%s load" % [who, gun, actor.frame_name, load.capitalize()]


## The deploy area along the hub's front wall, right of the door: a darker
## plate in the floor where the wall mirror hangs, with room in front to open
## a portal. No sign: the mirror says what it is for.
func _build_deploy_area() -> void:
	var wall_z := room_size.z * 0.5
	var span := deploy_span()
	var mid_x := (span.x + span.y) * 0.5
	var width := span.y - span.x
	add_child(_part(Vector3(width, 0.012, DEPLOY_DEPTH), Vector3(mid_x, 0.006, wall_z - DEPLOY_DEPTH * 0.5), Color(0.2, 0.21, 0.23)))
	# A lit line round it with heavier corners, so it reads as a marked bay.
	var line := (_finish_look()["accent"] as Color).darkened(0.35)
	var from := Vector2(span.x + 0.12, wall_z - DEPLOY_DEPTH + 0.12)
	var to := Vector2(span.y - 0.12, wall_z - 0.35)
	for at_z: float in [from.y, to.y]:
		add_child(_part(Vector3(to.x - from.x, 0.024, 0.04), Vector3(mid_x, 0.012, at_z), line, true))
	for at_x: float in [from.x, to.x]:
		add_child(_part(Vector3(0.04, 0.024, to.y - from.y), Vector3(at_x, 0.012, (from.y + to.y) * 0.5), line, true))
	var arm := minf(0.7, width * 0.2)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner := Vector3(from.x if sx < 0.0 else to.x, 0.01, from.y if sz < 0.0 else to.y)
			add_child(_part(Vector3(arm, 0.018, 0.09), corner - Vector3(sx * arm * 0.5, 0, 0), line, true))
			add_child(_part(Vector3(0.09, 0.018, arm), corner - Vector3(0, 0, sz * arm * 0.5), line, true))
	_build_plan_inlay()


## The flat dark ring set in the hub's floor round the plan table, lit along
## both its edges, in the shapes that have no such ring of their own.
func _build_plan_inlay() -> void:
	if hub_shape() in ["ring", "courtyard", "spine"]:
		return
	var inlay := Node3D.new()
	inlay.name = "PlanInlay"
	inlay.position = PLAN_AT
	add_child(inlay)
	var disc := _cylinder(PLAN_INLAY, 0.012, Vector3(0, 0.006, 0), Color(0.12, 0.125, 0.135))
	(disc.mesh as CylinderMesh).radial_segments = 96
	inlay.add_child(disc)
	for radius: float in [PLAN_INLAY, PLAN_INLAY - 0.35]:
		var ring := _ring(radius, Vector3(0, 0.012, 0), (_finish_look()["accent"] as Color).darkened(0.3), 0.018)
		ring.scale.y = 0.2
		(ring.mesh as TorusMesh).rings = 96
		inlay.add_child(ring)


## How far out the ring in the floor round the plan table reaches.
const PLAN_INLAY := 2.9


## The way out: a portal in a heavy frame, a window onto where it leads
## (the social world, `Worlds.social_world()`) in its colour, which you walk
## into as you would a gate in the plaza (`_tick_door`). Where `Look` does
## not draw, the window is a plain sheet.
func _build_door() -> void:
	door = Door.new()
	door.name = "Door"
	door.base = self
	door.position = Vector3(0, 1.3, room_size.z * 0.5 - 0.15)
	# Like the displays, its local +Z points into the room.
	door.rotation.y = PI
	var size := Vector3(2.2, 2.6, 0.3)
	_add_collision(door, size, Vector3.ZERO)
	var outside := Worlds.social_world()
	var type: PlanetType = outside.planet_type() if outside != null else null
	var accent := Look.gate_color(type)
	if Look.enabled:
		# Just the portal: a standing oval of moving light, no frame round it.
		_door_sheet = Look.portal_surface(Vector2(2.0, 2.6), accent)
		door.add_child(_door_sheet)
		# Always open, and in a quiet room: a faint hum, only up close.
		PortalSound.standing(door, Vector3.ZERO, 7.0, -21.0)
	else:
		var frame := Color(0.16, 0.17, 0.19)
		door.add_child(_part(Vector3(2.7, 0.3, 0.36), Vector3(0, 1.45, 0), frame))
		for side: float in [-1.0, 1.0]:
			door.add_child(_part(Vector3(0.25, 2.9, 0.36), Vector3(side * 1.22, 0.15, 0), frame))
		door.add_child(_part(Vector3(2.16, 2.56, 0.12), Vector3.ZERO, accent.darkened(0.6), true))
	door_title = outside.display_name.to_upper() if outside != null else "EXIT"
	_door_label = _label(door_title, accent, 0.3)
	_door_label.position = Vector3(0, 1.85, 0.06)
	door.add_child(_door_label)
	_door_count = _label("", Color(1.0, 0.95, 0.8), 0.22)
	_door_count.name = "WalkIn"
	_door_count.position = Vector3(0, 0.95, 0.35)
	_door_count.visible = false
	door.add_child(_door_count)
	add_child(door)


## The door's portal surface, the sheet the way through it starts from
## (`PortalVeil.THROUGH`); null without art.
func door_surface() -> MeshInstance3D:
	return _door_sheet if _door_sheet != null and is_instance_valid(_door_sheet) else null


## Whether `point` (global) stands in the way out: just in front of its face.
func door_contains(point: Vector3) -> bool:
	if door == null or not is_instance_valid(door):
		return false
	var local := door.to_local(point)
	return absf(local.x) < door_reach.y and local.z > -0.3 and local.z < door_reach.x and local.y > -1.6 and local.y < 1.4


## Standing in the way out takes you through after `door_walk_in_time`
## seconds, as `leave_requested` (what [F] at it asks too); stepping out
## first cancels it, and once it has taken you it waits for you to step out.
## Its countdown shows over the opening and its window brightens.
func _tick_door(delta: float) -> void:
	if _door_label != null and _door_label.text != door_title and door_title != "":
		_door_label.text = door_title
	var inside := player != null and is_instance_valid(player) and door_contains(player.global_position)
	if not inside:
		_door_counting = false
		_door_done = false
	elif not _door_done:
		if not _door_counting:
			_door_counting = true
			_door_left = door_walk_in_time
		_door_left -= delta
		if _door_left <= 0.0:
			_door_counting = false
			_door_done = true
			leave_requested.emit()
	var progress := door_walk_in_progress()
	if _door_count != null:
		_door_count.visible = progress >= 0.0
		if progress >= 0.0:
			_door_count.text = "%.1f" % maxf(_door_left, 0.0)
	if _door_sheet != null:
		(_door_sheet.material_override as ShaderMaterial).set_shader_parameter("glow", 1.0 + maxf(progress, 0.0) * 0.8)


## How far the walk-in countdown at the way out has run, 0 to 1, or -1.
func door_walk_in_progress() -> float:
	if not _door_counting or door_walk_in_time <= 0.0:
		return -1.0
	return clampf(1.0 - _door_left / door_walk_in_time, 0.0, 1.0)


func _build_stations() -> void:
	for id: String in STATIONS:
		if not has_station(id):
			continue
		var info: Dictionary = STATIONS[id]
		var console := Station.new()
		console.name = "Station_%s" % id
		console.base = self
		console.id = id
		console.transform = station_transform(id)
		if id == "wardrobe":
			_dress_wardrobe(console, info["color"])
		elif str(info["room"]) == "ops" and room_style("ops") == "consoles" and room_open("ops"):
			_dress_ops_station(console, id, info["color"])
		else:
			_dress_console(console, info["color"], str(info["prompt"]), station_title(id))
		add_child(console)
		_gated.append(console)
		stations.append(console)


## Where a station stands in the base and which way it faces (local +Z toward
## whoever uses it): its spot in its room's space, wherever that room stands.
func station_transform(id: String) -> Transform3D:
	var info: Dictionary = STATIONS[id]
	if id == "locker":
		# By the way out, left of the door, whatever the front wall's width.
		return _spot(Vector3(-minf(absf(info["at"].x), front_half() - 1.0), 0.0, room_size.z * 0.5 - 0.55), info["yaw"])
	return room_transform(str(info["room"])) * style_spot(str(info["room"]), id, _spot(info["at"], info["yaw"]))


## A console's cabinet, stripe and screen: a cabinet with a stripe of `color`
## and a monitor on top whose idle face carries its name and `prompt`. The
## live screen is mounted in front of it (`Station.screen`). Its name is on
## the screen and on a small plate on the cabinet's front, never floating
## over it.
func _dress_console(console: Station, color: Color, prompt: String, title: String) -> void:
	var dark := Color(0.17, 0.17, 0.19)
	console.add_child(_part(Vector3(1.2, 1.0, 0.5), Vector3(0, 0.5, 0), dark))
	console.add_child(_part(Vector3(1.22, 0.06, 0.52), Vector3(0, 0.3, 0), color, true))
	console.add_child(_part(Vector3(0.12, 0.25, 0.12), Vector3(0, 1.1, 0), dark))
	_add_collision(console, Vector3(1.3, 1.7, 0.7), Vector3(0, 0.85, 0))
	var screen := Node3D.new()
	screen.name = "Screen"
	screen.position = Vector3(0, 1.62, 0.05)
	screen.rotation.x = -0.08
	screen.add_child(_part(Vector3(SCREEN_SIZE.x + 0.08, SCREEN_SIZE.y + 0.08, 0.06), Vector3(0, 0, -0.035), dark))
	_idle_face(screen, SCREEN_SIZE, Vector3.ZERO, title, prompt, color)
	console.add_child(screen)
	console.screen = screen
	var name_plate := _label(title.to_upper(), color, 0.09)
	name_plate.name = "Title"
	name_plate.outline_size = 0
	name_plate.position = Vector3(0, 0.72, 0.26)
	console.add_child(name_plate)


## A screen at rest, `size` across at `at` on `parent`: dark glass with a
## line of the station's `color` along its top and foot, its name and,
## smaller under it, what it is for. Every station's is the same. The live
## screen covers it in use.
func _idle_face(parent: Node3D, size: Vector2, at: Vector3, title: String, prompt: String, color: Color) -> void:
	var idle := _part(Vector3(size.x, size.y, 0.01), at, Color(0.012, 0.02, 0.028))
	idle.name = "Idle"
	parent.add_child(idle)
	for edge: float in [-1.0, 1.0]:
		var line := _part(Vector3(size.x - 0.12, 0.014 if edge > 0.0 else 0.006, 0.004), at + Vector3(0, edge * (size.y * 0.5 - 0.07), 0.006), color.darkened(0.15), true)
		line.name = "IdleLine%d" % int(edge + 1.0)
		parent.add_child(line)
	# The name as large as the glass takes.
	var high := minf(size.y * 0.24, (size.x - 0.2) / (0.62 * maxf(float(title.length()), 1.0)))
	var name_text := _label(title.to_upper(), color.lightened(0.35), high)
	name_text.name = "IdleText"
	name_text.outline_size = 0
	name_text.position = at + Vector3(0, size.y * 0.09, 0.008)
	parent.add_child(name_text)
	var hint := _label(prompt, Color(0.72, 0.78, 0.84), minf(0.095, size.y * 0.11))
	hint.name = "IdlePrompt"
	hint.outline_size = 0
	hint.position = at + Vector3(0, -size.y * 0.17, 0.008)
	parent.add_child(hint)


## The wardrobe: a tall standing mirror instead of a console (Caleb's
## immersion rule: you change how you look in front of a mirror, seeing your
## own body, not on a screen). Using it opens the phone's Mirror app with
## this glass as the mirror (`Main.open_station`). Its name is on a plate
## at its foot.
func _dress_wardrobe(console: Station, color: Color) -> void:
	_add_collision(console, Vector3(1.3, 2.2, 0.4), Vector3(0, 1.1, -0.1))
	var glass := MirrorScript.new()
	glass.name = "Glass"
	glass.wall_mounted = true
	glass.stands = true
	glass.eye_from_view = true
	glass.width = 1.1
	glass.height = 1.9
	glass.draw_range = 7.0
	console.add_child(glass)
	wardrobe_mirror = glass
	var name_plate := _label(str(STATIONS["wardrobe"]["title"]).to_upper(), color, 0.09)
	name_plate.name = "Title"
	name_plate.outline_size = 0
	name_plate.position = Vector3(0, 0.07, 0.06)
	console.add_child(name_plate)


## Builds everything that depends on the upgrades and the plan: the rooms
## in their sockets, the consoles, the bench, the plan table, and a bulkhead
## for every upgrade still to buy, each in the room it opens. Called again
## whenever either changes.
func _build_upgrades() -> void:
	for node in _gated:
		if is_instance_valid(node):
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.queue_free()
	_gated.clear()
	stations.clear()
	bulkheads.clear()
	lane_targets.clear()
	lane_board = null
	await _build_rooms()
	_seal_corridor()
	_build_bench()
	await _step()
	_build_stations()
	await _step()
	_build_plan_table()
	await _step()
	_build_gates()
	await _step()


## Closes what the back rooms leave open behind the hub. In the hall and the
## courtyard the corridor's side walls and the range hall's near wall either
## side of it are the back rooms' walls, but only once a room is whole: in its
## small form (or held back at launch) it stops short, so the rest of the
## corridor gets a solid wall of its own and the range hall a near wall over
## the room's width, never trim alone over the dark (Caleb: "the endless void
## is on the walls of the hallway and you can jump out into it"). The spine
## and the ring have no back rooms: the range hall's near wall is built either
## side of the corridor's own walls. Plain walls: the corridor's trim
## (`_build_corridor`) and the range's (`_build_range`) already panel their
## faces, and the far faces stand in a closed pocket nobody sees.
func _seal_corridor() -> void:
	var seal := Node3D.new()
	seal.name = "CorridorSeal"
	_keep(seal)
	_into = seal
	var material := _shell("wall")
	var near := -range_from() + 0.25
	var high := socket_size.y
	var range_half := range_size.x * 0.5 + 0.5
	for side: float in [-1.0, 1.0]:
		var from_x := corridor.x * 0.5
		if hub_shape() == "cliff":
			# Back rooms alongside its first part, walls of its own past
			# them (`_cliff_corridor_walls`): a back room in its small form
			# leaves a gap to fill up to where those walls start.
			var cliff_room: String = base_plan["N1" if side < 0.0 else "N2"]
			var hub_back := room_size.z * 0.5 + 0.5
			var own_from := hub_back + socket_size.z + 0.5
			if BasePlan.held(cliff_room) or room_depth(cliff_room) < socket_size.z:
				var gap_from := hub_back if BasePlan.held(cliff_room) else hub_back + room_depth(cliff_room) + 0.25
				var gap := own_from - gap_from
				_box(Vector3(0.25, corridor.y, gap),
						Vector3(side * (corridor.x * 0.5 + 0.125), corridor.y * 0.5, -gap_from - gap * 0.5), material)
			from_x += 0.5 if side < 0.0 else 0.25
		elif _corridor_walled():
			# Past the corridor's own wall: 0.5 thick on the seventh
			# socket's side (`_wall_run`), 0.25 on the other.
			from_x += 0.5 if side < 0.0 and corridor_socket(hub_shape()) else 0.25
		else:
			var room: String = base_plan["N1" if side < 0.0 else "N2"]
			var back_z := room_size.z * 0.5 + 0.5
			if not BasePlan.held(room) and room_depth(room) >= socket_size.z:
				continue
			# From the end of the room's side wall (or the hub's back wall if
			# the room is held back) to the range's near wall.
			var start := back_z if BasePlan.held(room) else back_z + room_depth(room) + 0.25
			var length := -near - 0.25 - start
			if length > 0.01:
				_box(Vector3(0.25, corridor.y, length),
						Vector3(side * (corridor.x * 0.5 + 0.125), corridor.y * 0.5, -start - length * 0.5), material)
		var width := range_half - from_x
		_box(Vector3(width, high, 0.5), Vector3(side * (from_x + width * 0.5), high * 0.5, near), material)
	_into = null


## The bulkheads: each room still in its small form has one by its sealed
## wall, the garage a hatch where its second bay will be, the armory's heavy
## wall a post at the back once the armory is whole, the range a slab at the
## test lane's end, the bench's own upgrades a tag on the bench and the
## finish a post beside the plan table. Plus what an upgrade adds once owned:
## the finish's trim (the whole garage's turntable and lift are its own,
## `_furnish_garage`).
const LOUNGE_POST_X := 1.4


func _build_gates() -> void:
	var side := socket_size.x * 0.5
	for room: String in BasePlan.ROOMS:
		var opens := str(BasePlan.ROOMS[room]["opens"])
		var xf := room_transform(room)
		if opens != "" and not owns(opens) and not BasePlan.held(room):
			_add_bulkhead(opens, xf * _spot(Vector3(LOUNGE_POST_X if room == "lounge" else side - 0.6, 0, -small_depth + 0.45), 0.0), "post")
	var garage := room_transform("garage")
	if not owns("bay_second"):
		var bay := room_spot("bay", 1).origin * Vector3(1, 0, 1)
		# Behind the bay it opens, or beside the lift it would park on.
		var post := Vector3(2.6, 0, -0.9) if room_style("garage") == "lift" else Vector3(0, 0, -1.4)
		_add_bulkhead("bay_second", garage * _spot(bay + post, 0.0), "hatch")
	if owns("armory_alcove") and not owns("heavy_wall"):
		# Where the first heavy will hang.
		var hung := room_spot("heavy_wall", 0)
		_add_bulkhead("heavy_wall", room_transform("armory") * Transform3D(hung.basis, hung.origin * Vector3(1, 0, 1) + hung.basis.z * 0.15), "post")
	# The firing range: the starter bunker has a small test lane at the end
	# of the corridor, sealed off at its far end from the range hall.
	if range_sign:
		range_sign.get_node("Name").text = "FIRING RANGE" if owns("firing_range") else "TEST LANE"
	if not owns("firing_range"):
		_build_test_lane()
	if not owns("finish"):
		# On a post beside the table, clear of its edge so the table is
		# always the thing you look at over it.
		_add_bulkhead("finish", _spot(PLAN_AT + Vector3(PLAN_RADIUS + 1.6, 0, 1.4), -0.6), "post")
	elif hub_shape() == "ring":
		# Lit trim along the top of each face and a light column in each
		# corner of the rotunda.
		var trim: Color = FINISH_LOOKS[area_finish(BasePlan.HUB)]["accent"]
		var a := room_size.x * 0.5
		var corner := a / cos(PI / 8.0) - 0.2
		for i in 8:
			var bearing := PI / 4.0 * i
			var face := Node3D.new()
			face.transform = _spot(Vector3(sin(bearing), 0, cos(bearing)) * (a - 0.11), bearing)
			face.add_child(_part(Vector3(2.0 * a * tan(PI / 8.0), 0.08, 0.05), Vector3(0, room_size.y - 0.2, 0), trim, true))
			_keep(face)
			var angle := bearing + PI / 8.0
			_keep(_part(Vector3(0.12, room_size.y, 0.12), Vector3(sin(angle) * corner, room_size.y * 0.5, cos(angle) * corner), trim, true))
	else:
		# Lit trim round the top of the hub and a light column in each corner.
		var trim: Color = FINISH_LOOKS[area_finish(BasePlan.HUB)]["accent"]
		var top := room_size.y - 0.2
		var wall_x := room_size.x * 0.5
		var wall_z := room_size.z * 0.5
		for end: float in [-1.0, 1.0]:
			_keep(_part(Vector3(room_size.x, 0.08, 0.05), Vector3(0, top, end * (wall_z - 0.11)), trim, true))
			_keep(_part(Vector3(0.05, 0.08, room_size.z), Vector3(end * (wall_x - 0.11), top, 0), trim, true))
			for far: float in [-1.0, 1.0]:
				_keep(_part(Vector3(0.12, room_size.y, 0.12), Vector3(end * (wall_x - 0.14), room_size.y * 0.5, far * (wall_z - 0.14)), trim, true))
	# The bench's own upgrades are bought at the bench.
	for id: String in ["bench_workshop", "bench_master"]:
		if not owns(id):
			_add_bulkhead(id, bench_transform() * Transform3D(Basis.from_euler(Vector3(-0.5, 0, 0)), Vector3(-0.9, 1.12, 0.3)), "tag")
			break


## Adds a part built from the upgrades, so it is cleared when they change.
func _keep(node: Node3D) -> Node3D:
	add_child(node)
	_gated.append(node)
	return node


## Builds one sealed upgrade with its price panel. `where` is where it stands
## and faces (local +Z toward the reader). Styles: "slab" fills a doorway
## `size` across and blocks it, "post" is a panel on a post, "hatch" a post
## beside a sealed plate in the floor, "tag" a small panel on a bench.
func _add_bulkhead(id: String, where: Transform3D, style: String, size := Vector2(2.2, 3.0)) -> void:
	var gate := Bulkhead.new()
	gate.name = "Bulkhead_%s" % id
	gate.base = self
	gate.id = id
	gate.transform = where
	# Amber if it can be bought some day soon, grey while it is not built.
	var accent := Color(1.0, 0.62, 0.22) if BaseUpgrades.is_ready(id) else Color(0.55, 0.58, 0.62)
	var dark := Color(0.15, 0.15, 0.17)
	var glass := Color(0.05, 0.06, 0.07)
	var text_at := Vector3.ZERO
	var s := 1.0
	match style:
		"slab":
			# It blocks the way as well as carrying the panel.
			gate.collision_layer = Actor.LAYER_WORLD | Actor.LAYER_INTERACT
			gate.add_child(_part(Vector3(size.x, size.y, 0.5), Vector3(0, size.y * 0.5, 0), Color(0.2, 0.21, 0.23)))
			for y: float in [0.1, size.y - 0.1]:
				gate.add_child(_part(Vector3(size.x, 0.14, 0.02), Vector3(0, y, 0.26), accent, true))
			s = clampf(size.x / 2.2, 0.6, 1.0)
			text_at = Vector3(0, minf(1.8, size.y * 0.55), 0.3)
			gate.add_child(_part(Vector3(1.9 * s, 1.35 * s, 0.03), text_at - Vector3(0, 0, 0.03), glass))
			_add_collision(gate, Vector3(size.x, size.y, 0.5), Vector3(0, size.y * 0.5, 0))
		"tag":
			s = 0.2
			gate.add_child(_part(Vector3(0.4, 0.29, 0.02), Vector3(0, 0, -0.012), glass))
			_add_collision(gate, Vector3(0.42, 0.3, 0.12), Vector3.ZERO)
		_:
			if style == "hatch":
				# A sealed plate in the floor, where you stand to read the post.
				gate.add_child(_part(Vector3(1.6, 0.05, 1.6), Vector3(0, 0.025, 1.3), Color(0.2, 0.21, 0.23)))
				for side: float in [-1.0, 1.0]:
					gate.add_child(_part(Vector3(1.6, 0.055, 0.08), Vector3(0, 0.03, 1.3 + side * 0.76), accent, true))
					gate.add_child(_part(Vector3(0.08, 0.055, 1.6), Vector3(side * 0.76, 0.03, 1.3), accent, true))
			# A post you walk round, not through.
			gate.collision_layer = Actor.LAYER_WORLD | Actor.LAYER_INTERACT
			gate.add_child(_part(Vector3(0.24, 1.0, 0.24), Vector3(0, 0.5, 0), dark))
			gate.add_child(_part(Vector3(0.06, 1.0, 0.02), Vector3(0, 0.5, 0.125), accent, true))
			s = 0.5
			text_at = Vector3(0, 1.42, 0.06)
			gate.add_child(_part(Vector3(0.98, 0.7, 0.04), text_at - Vector3(0, 0, 0.03), glass))
			_add_collision(gate, Vector3(1.0, 1.8, 0.4), Vector3(0, 0.9, 0))
	var title := _label(BaseUpgrades.title(id).to_upper(), accent, 0.16 * s)
	title.name = "Title"
	title.position = text_at + Vector3(0, 0.46 * s, 0)
	gate.add_child(title)
	var what := _label(BaseUpgrades.adds(id), Color(0.85, 0.83, 0.8), 0.085 * s)
	what.name = "Adds"
	what.position = text_at + Vector3(0, 0.14 * s, 0)
	gate.add_child(what)
	var price := _label("%s SCRIP" % commas(BaseUpgrades.price(id)), Color(1.0, 0.85, 0.4), 0.17 * s)
	price.name = "Price"
	price.position = text_at + Vector3(0, -0.2 * s, 0)
	gate.add_child(price)
	gate.status = _label("", Color(1.0, 0.8, 0.4), 0.085 * s)
	gate.status.name = "Status"
	gate.status.position = text_at + Vector3(0, -0.47 * s, 0)
	gate.add_child(gate.status)
	gate.refresh()
	add_child(gate)
	_gated.append(gate)
	bulkheads.append(gate)


func _spawn_player() -> void:
	player = _new_player(spawn_point)
	add_child(player)


func _new_player(at: Vector3) -> Actor:
	var actor := Actor.new()
	actor.name = "Player"
	actor.is_player = true
	actor.display_name = "You"
	actor.position = at
	# Flight ceilings count from the base's own floor.
	actor.ground_map = self
	return actor


## The mirror on the front wall, by the door, in every base.
func _build_wall_mirror() -> void:
	wall_mirror = MirrorScript.new()
	wall_mirror.name = "WallMirror"
	wall_mirror.wall_mounted = true
	wall_mirror.width = 1.5
	wall_mirror.position = mirror_at()
	wall_mirror.rotation.y = MIRROR_YAW
	add_child(wall_mirror)


# --- Displays ----------------------------------------------------------------

## The bench's nodes under the displays, built by `_build_bench_gun`.
const BENCH_NODES := ["BenchGun", "SpecTablet", "SpecCard", "SpecStats"]
## What the bench was last built for (see `_rebuild`).
var _bench_key := ""


func _rebuild() -> void:
	# A display whose plan is unchanged keeps its node and its dressed model:
	# rebuilding every model in the room on each equip was a hitch. Only the
	# displays that changed, the signs and the bench are built again.
	var old_displays := {}
	for display in displays:
		if is_instance_valid(display):
			old_displays[display.get_meta("plan_key", "")] = display
	# The bench likewise stays when what it shows is the same.
	var keep_bench := _bench_key_now() == _bench_key
	for child in _display_root.get_children():
		if child is Display and old_displays.values().has(child):
			continue
		if keep_bench and str(child.name) in BENCH_NODES:
			continue
		if child.name == "LoadoutGuns" and child.get_meta("key", "") == _loadout_key():
			continue
		if child.name == "EmptyPlaces":
			# Kept or built again by `_build_empty_places`.
			continue
		_display_root.remove_child(child)
		child.queue_free()
	displays.clear()
	# In your own base the free scrap pieces are on show too, last in their
	# sections: every player owns them, and taking one off leaves its slot
	# bare. A base you visit shows only its owner's stash.
	var shown: Array = stash if read_only else StashRules.equippable(stash)
	var plan := BaseLayout.plan(shown, loadout, upgrades)
	var keys: Array[String] = []
	for entry: Dictionary in plan:
		keys.append(var_to_str([entry, spot_transform(entry["kind"], entry["index"]), upgrades, _stand_paint(entry)]))
	# What is no longer on show goes first, so a new display can take its name.
	for key: String in old_displays.keys():
		if key not in keys:
			var gone: Display = old_displays[key]
			old_displays.erase(key)
			_display_root.remove_child(gone)
			gone.queue_free()
	for i in plan.size():
		var entry: Dictionary = plan[i]
		var at := spot_transform(entry["kind"], entry["index"])
		var key := keys[i]
		var reused: Display = old_displays.get(key)
		if reused != null:
			old_displays.erase(key)
			displays.append(reused)
			continue
		var display := Display.new()
		display.base = self
		display.item_id = entry["id"]
		display.kind = entry["kind"]
		display.index = entry["index"]
		display.count = entry["count"]
		display.slot = entry["slot"]
		display.equipped = entry["equipped"]
		display.name = "%s_%d" % [display.kind, display.index]
		display.transform = at
		display.set_meta("plan_key", key)
		# `Look` swaps in real models for displays tagged like this.
		display.set_meta("display_item", display.item_id)
		_fill(display)
		_display_root.add_child(display)
		displays.append(display)
		await _step()
	if not keep_bench:
		_build_bench_gun()
		await _step()
	if _display_root.get_node_or_null("LoadoutGuns") == null:
		_build_loadout_guns()
		await _step()
	_build_empty_places(plan)
	gear_shown.emit()


## What a place with nothing in it shows, by kind: the size of its bare
## panel (as `_build_mount`'s) and its middle from the spot. A chip's or an
## artifact's is its tray.
const EMPTY_PLACES := {
	"rack_guns": [Vector2(1.82, 1.05), Vector3.ZERO], "heavy_wall": [Vector2(1.82, 1.05), Vector3.ZERO],
	"rack_sidearms": [Vector2(1.0, 0.62), Vector3.ZERO], "rack_melee": [Vector2(0.8, 2.3), Vector3(0, 0.3, 0)],
}


## Marks each place on the armory's walls (in every style) and in the gear hall's chip counter
## that holds nothing yet, so a small stash reads as room to fill, not as a
## bare wall. Built again only when which places are bare changes. View
## only, nothing to aim at.
func _build_empty_places(plan: Array) -> void:
	var taken := {}
	for entry: Dictionary in plan:
		taken["%s_%d" % [entry["kind"], int(entry["index"])]] = true
	var bare: Array = []
	if not BasePlan.held("armory"):
		for kind: String in EMPTY_PLACES:
			if kind == "rack_guns" and room_style("armory") == "gallery":
				# An empty case shows as one by itself.
				continue
			for i in BaseLayout.spots(kind, upgrades):
				if not taken.has("%s_%d" % [kind, i]):
					bare.append([kind, i, spot_transform(kind, i)])
	if room_style("gear") == "stands" and room_open("gear") and not BasePlan.held("gear"):
		for kind: String in ["chip_case", "artifact_case"]:
			for i in BaseLayout.spots(kind, upgrades):
				if not taken.has("%s_%d" % [kind, i]):
					bare.append([kind, i, spot_transform(kind, i)])
	var key := var_to_str(bare)
	var old := _display_root.get_node_or_null("EmptyPlaces")
	if old != null:
		if old.get_meta("key", "") == key:
			return
		_display_root.remove_child(old)
		old.queue_free()
	var node := Node3D.new()
	node.name = "EmptyPlaces"
	node.set_meta("key", key)
	var edge := Color(0.2, 0.21, 0.23)
	var face := Color(0.105, 0.11, 0.12)
	for place: Array in bare:
		var spot: Transform3D = place[2]
		var parts: Array[MeshInstance3D] = []
		if EMPTY_PLACES.has(place[0]):
			var size: Vector2 = EMPTY_PLACES[place[0]][0]
			var middle: Vector3 = EMPTY_PLACES[place[0]][1]
			parts.append(_part(Vector3(size.x, size.y, 0.02), middle + Vector3(0, 0, -0.17), edge))
			parts.append(_part(Vector3(size.x - 0.05, size.y - 0.05, 0.02), middle + Vector3(0, 0, -0.165), face))
		else:
			parts.append(_part(Vector3(0.5, 0.06, 0.5), Vector3(0, -0.31, 0), face))
			parts.append(_part(Vector3(0.3, 0.02, 0.3), Vector3(0, -0.275, 0), edge))
		for part in parts:
			part.transform = spot * part.transform
			node.add_child(part)
	if Look.enabled:
		Look.merge_pieces(node, false, true)
	_display_root.add_child(node)


## Where each weapon you have on lies on the loadout table, in the table's
## space on its glass: the long guns down the left, the short ones right.
const LOADOUT_LAYOUT := {
	"primary": Vector3(-0.36, 0.0, 0.5), "power": Vector3(-0.36, 0.0, -0.8),
	"sidearm": Vector3(0.38, 0.0, 0.75), "melee": Vector3(0.38, 0.0, -0.45),
}


## What the loadout table shows, to tell when it must be laid out again: ""
## where there is no table (the armory in another style, or small).
func _loadout_key() -> String:
	if room_style("armory") != "rack" or not room_open("armory") \
			or BasePlan.held("armory"):
		return ""
	var ids: Array = []
	for slot: String in LOADOUT_LAYOUT:
		ids.append(str(loadout.get(slot, "")))
	return var_to_str([ids, room_transform("armory")])


## Lays the weapons you have on out on the armory's loadout table: view
## only, nothing to pick up (the rack is where you change them). `Look`
## puts the real models in (`display_item`).
func _build_loadout_guns() -> void:
	var key := _loadout_key()
	if key == "":
		return
	var node := Node3D.new()
	node.name = "LoadoutGuns"
	node.set_meta("key", key)
	node.transform = room_transform("armory") * Transform3D(Basis.IDENTITY, LOADOUT_TABLE + Vector3(0, 0.97, 0))
	for slot: String in LOADOUT_LAYOUT:
		var id := str(loadout.get(slot, ""))
		if id == "" or not ItemDB.has_item(id):
			continue
		var weapon: Weapon = null
		if ItemDB.has_tag(id, "firearm"):
			weapon = Gun.new()
		elif ItemDB.has_tag(id, "melee"):
			weapon = MeleeWeapon.new()
		if weapon == null:
			continue
		weapon.item_id = id
		var visual := weapon.build_visual()
		weapon.free()
		# On its side, the muzzle toward the back of the room.
		visual.rotation = Vector3(0.0, 0.0, PI / 2.0)
		visual.scale = Vector3.ONE * (rack_gun_scale * 0.75 if slot in ["primary", "power"] else weapon_scale)
		var laid := Node3D.new()
		laid.name = slot.capitalize()
		laid.position = LOADOUT_LAYOUT[slot]
		laid.set_meta("display_item", id)
		var model := Node3D.new()
		model.name = "Model"
		model.add_child(visual)
		laid.add_child(model)
		node.add_child(laid)
	_display_root.add_child(node)


## The lit corners round what the player aims at (`BaseHud` asks): one frame
## moved to the display's hit box (`hit_box`, `hit_at`), hidden for null.
## View only.
var _focus_frame: Node3D
var _focused: Node3D


func focus(display: Node3D) -> void:
	if display == _focused and (display == null or is_instance_valid(display)):
		return
	_focused = display
	if display == null or not is_instance_valid(display) or not display.has_meta("hit_box") or not display.is_inside_tree():
		if _focus_frame != null and is_instance_valid(_focus_frame):
			_focus_frame.visible = false
		return
	if _focus_frame == null or not is_instance_valid(_focus_frame):
		_focus_frame = Node3D.new()
		_focus_frame.name = "FocusFrame"
		_focus_frame.top_level = true
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.8, 0.5)
		var bar := BoxMesh.new()
		bar.size = Vector3.ONE
		bar.material = mat
		for i in 8:
			var piece := MeshInstance3D.new()
			piece.mesh = bar
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_focus_frame.add_child(piece)
		add_child(_focus_frame)
	var size: Vector3 = display.get_meta("hit_box")
	var at: Vector3 = display.get_meta("hit_at", Vector3.ZERO)
	_focus_frame.global_transform = display.global_transform * Transform3D(Basis.IDENTITY, at + Vector3(0, 0, size.z * 0.5))
	var thick := 0.018
	var arm := minf(0.22, minf(size.x, size.y) * 0.3)
	var n := 0
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var across := _focus_frame.get_child(n) as MeshInstance3D
			across.position = Vector3(sx * (size.x * 0.5 - arm * 0.5), sy * size.y * 0.5, 0)
			across.scale = Vector3(arm, thick, thick)
			var up := _focus_frame.get_child(n + 1) as MeshInstance3D
			up.position = Vector3(sx * size.x * 0.5, sy * (size.y * 0.5 - arm * 0.5), 0)
			up.scale = Vector3(thick, arm, thick)
			n += 2
	_focus_frame.visible = true


## A weapon's place on the armory rack: a lit panel behind it, so it stands
## out from the wall, with a strip of its rarity colour along the bottom.
func _build_mount(display: Display, size: Vector2, at: Vector3, color: Color) -> void:
	var mount := Node3D.new()
	mount.name = "Mount"
	mount.position = at
	var face := _part(Vector3(size.x, size.y, 0.03), Vector3(0, 0, -0.12), Color(0.3, 0.31, 0.33))
	mount.add_child(face)
	var edge := _part(Vector3(size.x + 0.04, size.y + 0.04, 0.02), Vector3(0, 0, -0.135), Color(0.1, 0.1, 0.11))
	mount.add_child(edge)
	# The kit's pegboard panel in its place, for the three sizes it has.
	var cradle := "armory_cradle_long" if size.x > 1.5 else ("armory_cradle_tall" if size.y > 1.5 else "armory_cradle_short")
	if Look.enabled:
		var piece := Look.base_kit(cradle, _kit_surfaces())
		if piece != null:
			face.visible = false
			edge.visible = false
			mount.add_child(piece)
	var strip := _part(Vector3(size.x * 0.9, 0.025, 0.02), Vector3(0, -size.y * 0.5 + 0.04, -0.1), color, true)
	strip.name = "RarityStrip"
	mount.add_child(strip)
	display.add_child(mount)


## A small hard case with a supply in it: a dark shell with a lid, latches
## and a handle, and a band in the item's rarity colour, lit from epic up.
func _supply_case(model: Node3D, at: Vector3, color: Color, glow: bool) -> void:
	var shell := Color(0.15, 0.16, 0.18)
	var steel := Color(0.42, 0.44, 0.47)
	model.add_child(_part(Vector3(0.46, 0.095, 0.3), at + Vector3(0, -0.03, 0), shell))
	model.add_child(_part(Vector3(0.46, 0.055, 0.3), at + Vector3(0, 0.05, 0), shell.lightened(0.08)))
	model.add_child(_part(Vector3(0.12, 0.157, 0.306), at + Vector3(0, 0.0, 0), color if glow else color.darkened(0.15), glow))
	for side: float in [-1.0, 1.0]:
		model.add_child(_part(Vector3(0.035, 0.05, 0.012), at + Vector3(side * 0.15, 0.02, 0.153), steel))
		model.add_child(_part(Vector3(0.03, 0.157, 0.04), at + Vector3(side * 0.222, 0, 0.14), steel))


## Fades a label out past `reach` metres from the camera.
func _near_only(label: Label3D, reach: float) -> void:
	label.visibility_range_end = reach
	label.visibility_range_end_margin = reach * 0.15
	label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


## How tall a line on a name tag is, and how far off a tag's words and the
## tag itself are drawn.
const TAG_LINE := 0.085
const TAG_WORDS_RANGE := 5.0
const TAG_RANGE := 9.0


## An item's name on a small dark plate fixed to what it hangs from or
## stands on, its left edge in the item's rarity colour: printed words,
## never a hologram hanging in the air (Caleb's pick, December 2026). `tag`
## places it in `display`'s space: "at" its bottom edge's middle (its top
## edge's with "down", its lower left corner with "corner"), "wide" the most
## room it may take (longer names print smaller), "lean" how far it tips
## back to be read from above, in degrees, "post" the height its stake
## starts from, "arm" how far behind it the wall it is held off is, and "upright" to stand level under a display that is turned
## on its side. Returns the words ("Plate"); the plate is "NameTag".
func _name_tag(display: Display, text: String, color: Color, tag: Dictionary) -> Label3D:
	var words := _label(text, Color(0.9, 0.92, 0.94), TAG_LINE)
	words.name = "Plate"
	words.outline_size = 0
	# Printed, so not dressed as a hologram (`HoloText`).
	words.set_meta("holo", false)
	words.line_spacing = -8.0
	var room := 0.035
	var size := HoloText.words_size(words)
	var fit := minf(1.0, (float(tag["wide"]) - room * 2.0) / maxf(size.x, 0.01))
	words.pixel_size *= fit
	size = size * fit + Vector2(room * 2.0, 0.02)
	var lean := Basis(Vector3.RIGHT, -deg_to_rad(float(tag.get("lean", 0.0))))
	var middle := Vector3(0, size.y * (-0.5 if tag.has("down") else 0.5), 0)
	if tag.has("corner"):
		middle.x = size.x * 0.5
	var at := Transform3D(Basis.IDENTITY, tag["at"])
	if tag.has("upright"):
		at = Transform3D(Basis(Vector3.BACK, -PI / 2.0), Vector3.ZERO) * at
	var plate := Node3D.new()
	plate.name = "NameTag"
	plate.transform = at * Transform3D(lean, lean * middle)
	plate.add_child(_part(Vector3(size.x, size.y, 0.012), Vector3.ZERO, Color(0.055, 0.06, 0.07)))
	plate.add_child(_part(Vector3(0.012, size.y, 0.016), Vector3(-size.x * 0.5 + 0.006, 0, 0), color, true))
	if tag.has("post"):
		var foot := float(tag["post"])
		var high := float((tag["at"] as Vector3).y) + 0.03 - foot
		var post := _part(Vector3(0.025, high, 0.025), Vector3.ZERO, Color(0.16, 0.165, 0.175))
		post.transform = plate.transform.affine_inverse() * Transform3D(Basis.IDENTITY,
				Vector3(tag["at"].x, foot + high * 0.5, tag["at"].z - 0.03))
		plate.add_child(post)
	if tag.has("arm"):
		var reach := float(tag["arm"])
		for side: float in [-1.0, 1.0]:
			var arm := _part(Vector3(0.015, 0.03, reach), Vector3.ZERO, Color(0.16, 0.165, 0.175))
			arm.transform = plate.transform.affine_inverse() * Transform3D(Basis.IDENTITY,
					plate.position + Vector3(side * (size.x * 0.5 - 0.03), 0, -reach * 0.5 - 0.012))
			plate.add_child(arm)
	for piece: MeshInstance3D in plate.get_children():
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.visibility_range_end = TAG_RANGE
	display.add_child(plate)
	words.transform = plate.transform * Transform3D(Basis.IDENTITY, Vector3(0.004, 0, 0.0075))
	# Read once you walk up to the item, not from across the room.
	_near_only(words, TAG_WORDS_RANGE)
	display.add_child(words)
	return words


## Builds the greybox model, hit box and name plate for one display.
func _fill(display: Display) -> void:
	var id := display.item_id
	var color: Color = ItemDB.RARITY_COLORS[ItemDB.item_rarity(id)]
	var model := Node3D.new()
	model.name = "Model"
	var box := Vector3(1.0, 1.0, 0.6)
	var box_at := Vector3.ZERO
	# Its name tag (`_name_tag`): leaning on the front of the tray it stands
	# on, over any lip its shelf has, unless its kind says otherwise.
	var tag := {"at": Vector3(0, -0.27, 0.21), "wide": 0.76, "lean": 25.0}
	# Where the lit bar under what you have on goes: on the edge of what the
	# item stands on or hangs from, never in the air.
	var mark_at := Vector3(0, -0.3, 0.25)
	var mark_wide := 0.6
	match display.kind:
		"rack_guns", "rack_sidearms", "heavy_wall":
			var gun := Gun.new()
			gun.item_id = id
			var visual := gun.build_visual()
			gun.free()
			# Side-on to the room, hanging on two pegs.
			visual.rotation.y = PI / 2.0
			var small := display.kind == "rack_sidearms"
			var heavy := display.kind == "heavy_wall"
			visual.scale = Vector3.ONE * (weapon_scale if small else (heavy_scale if heavy else rack_gun_scale))
			model.add_child(visual)
			model.position.z = 0.15
			display.set_meta("centre", true)
			for x: float in ([-0.15, 0.15] if small else [-0.3, 0.3]):
				display.add_child(_part(Vector3(0.05, 0.05, 0.3), Vector3(x, -0.18, 0.05), Color(0.2, 0.2, 0.22)))
			box = Vector3(0.8, 0.7, 0.6) if small else Vector3(1.8, 1.0, 0.6)
			# On the board: under a sidearm's panel, in the lower corner of a
			# long gun's, clear of its magazine.
			tag = {"at": Vector3(0, -0.365, -0.1), "wide": 0.98, "down": true} if small \
					else {"at": Vector3(-0.88, -0.455, -0.095), "wide": 1.1, "corner": true}
			if display.kind == "rack_guns" and room_style("armory") == "gallery":
				# At the foot of its glass case, whichever way the gun is turned.
				tag = {"at": Vector3(0, -1.0, 0.2), "wide": 0.68, "lean": 30.0, "upright": true}
			_build_mount(display, Vector2(1.0, 0.62) if small else Vector2(1.82, 1.05), Vector3(0, 0, 0.0), color)
			mark_at = Vector3(0, -0.345, -0.11) if small else Vector3(0, -0.56, -0.11)
			mark_wide = 1.04 if small else 1.86
			if display.equipped and display.kind == "rack_guns" and Loadout.is_primary(id):
				# The primary you deploy with is on the bench, not on the wall:
				# its pegs stand empty.
				model.visible = false
				model.set_meta("on_bench", true)
		"rack_melee":
			var blade := MeleeWeapon.new()
			blade.item_id = id
			var visual := blade.build_visual()
			blade.free()
			# Upright, handle down.
			visual.rotation = Vector3.ZERO
			visual.scale = Vector3.ONE * weapon_scale
			model.add_child(visual)
			model.position = Vector3(0, -0.5, 0.12)
			box = Vector3(0.95, 2.2, 0.6)
			box_at = Vector3(0, 0.3, 0)
			# Held out in front of the handle, which would run across it.
			tag = {"at": Vector3(0, -0.79, 0.3), "wide": 0.74, "lean": 20.0, "arm": 0.4}
			_build_mount(display, Vector2(0.8, 2.3), Vector3(0, 0.3, 0.0), color)
			mark_at = Vector3(0, -0.885, -0.11)
			mark_wide = 0.84
		"armor_stand":
			_build_armor(model, id, color)
			_build_swatch(display, id)
			box = Vector3(1.2, 2.0, 1.0)
			box_at = Vector3(0, 1.0, 0)
			tag = {"at": Vector3(0, 0.42, 0.42), "wide": 0.8, "lean": 35.0, "post": 0.03}
			mark_at = Vector3(0, 0.015, 0.47)
			mark_wide = 0.5
		"helmet_shelf":
			# A bracket off the wall, the helmet resting on it as it is worn.
			model.add_child(_part(Vector3(0.6, 0.05, 0.45), Vector3(0, -0.2, 0.1), Color(0.2, 0.2, 0.22)))
			var stats := ItemDB.item_stats(id)
			var helmet := SkinScript.build_helmet(SkinScript.helmet_design(id, str(stats.get("mode", ""))), stats.get("glass_color", Color.WHITE),
					Vector3(0.27, 0.31, 0.31), Color(0.22, 0.23, 0.25), int(stats.get("tier", 1)))
			# Helmet models face -Z (the way a head does); a display faces
			# +Z toward the room, so turn it round to look out at you.
			helmet.rotation.y = PI
			helmet.position = Vector3(0, -0.02, 0.12)
			model.add_child(helmet)
			# A cubby's width: aim anywhere in it.
			box = Vector3(0.95, 0.8, 0.55)
			box_at = Vector3(0, 0.05, 0.1)
			# A locker's lit shelf edge stands before the bracket's: under it.
			tag = {"at": Vector3(0, -0.29 if room_style("gear") == "lockers" else -0.2, 0.335), "wide": 0.8, "down": true}
			mark_at = Vector3(0, -0.2, 0.335)
		"rig_stand":
			_build_rig(model, id, color)
			_build_trail_swatch(display)
			box = Vector3(1.2, 2.0, 1.0)
			box_at = Vector3(0, 1.0, 0)
			tag = {"at": Vector3(0, 0.42, 0.42), "wide": 0.8, "lean": 35.0, "post": 0.03}
			mark_at = Vector3(0, 0.03, 0.55)
			mark_wide = 0.8
		"chip_case":
			model.add_child(_part(Vector3(0.5, 0.08, 0.5), Vector3(0, -0.3, 0), Color(0.16, 0.16, 0.18)))
			var chip := _part(Vector3(0.26, 0.26, 0.04), Vector3(0, 0, 0), color, true)
			chip.rotation.z = PI / 4.0
			model.add_child(chip)
			box = Vector3(0.7, 0.8, 0.6)
			tag = {"at": Vector3(0, -0.255, 0.2), "wide": 0.6, "lean": 40.0}
			mark_at = Vector3(0, -0.3, 0.262)
			mark_wide = 0.44
		"pack_hooks":
			# A hook off the wall, the storage rig hanging from it as worn
			# (`PackModel.display`, the pieces `ActorSkin._update_pack` hangs),
			# its front out from the wall: the model's front is -Z, the display's +Z.
			model.add_child(_part(Vector3(0.06, 0.06, 0.2), Vector3(0, 0.36, 0.1), Color(0.3, 0.3, 0.32)))
			var pack := PackModel.display(int(ItemDB.item_stats(id).get("pack_size", 1)), SkinScript.FRAME_STYLES["trooper"])
			pack.basis = Basis(Vector3.UP, PI)
			pack.position = Vector3(0, -0.12, 0.16)
			model.add_child(pack)
			box = Vector3(0.6, 0.8, 0.5)
			box_at = Vector3(0, 0.05, 0.2)
			tag = {"at": Vector3(0, -0.5, 0.03), "wide": 0.6, "down": true}
			mark_at = Vector3(0, 0.42, 0.02)
			mark_wide = 0.3
		"artifact_case":
			# A dark plinth, the artifact a glowing core standing on its point.
			model.add_child(_part(Vector3(0.5, 0.08, 0.5), Vector3(0, -0.3, 0), Color(0.12, 0.12, 0.14)))
			var core := _part(Vector3(0.18, 0.18, 0.18), Vector3(0, -0.02, 0), color, true)
			core.rotation = Vector3(PI / 4.0, 0.0, PI / 4.0)
			core.name = "Core"
			model.add_child(core)
			box = Vector3(0.7, 0.8, 0.6)
			tag = {"at": Vector3(0, -0.255, 0.2), "wide": 0.6, "lean": 40.0}
			mark_at = Vector3(0, -0.3, 0.262)
			mark_wide = 0.44
		"bay":
			var vehicle: Node3D = VehicleScript.new()
			vehicle.setup(id)
			var visual: Node3D = vehicle.build_visual()
			# A bike fills the bay; bigger vehicles park as smaller models.
			visual.scale = Vector3.ONE * float(vehicle.bay_scale)
			vehicle.free()
			visual.name = "Body"
			model.add_child(visual)
			# Parked nose-out, on a painted bay (the whole garage's turntable
			# and lift, in its own style, are their own floor), with a plate
			# at its foot naming it there.
			model.rotation.y = PI
			var own_style := room_style("garage") == "bays"
			var on_disc := room_style("garage") == "showroom" and display.index == 0
			if not on_disc and not (own_style and room_open("garage") and display.index < 2):
				display.add_child(_part(Vector3(2.2, 0.02, 3.4), Vector3(0, 0.01, 0), Color(0.75, 0.6, 0.15)))
				display.add_child(_part(Vector3(2.0, 0.03, 3.2), Vector3(0, 0.012, 0), Color(0.2, 0.2, 0.21)))
			if own_style:
				_bay_plate(display)
			box = Vector3(1.2, 1.4, 2.4)
			box_at = Vector3(0, 0.7, 0)
			# On a stake at the vehicle's nose, or on the front of the deck it
			# is up on.
			tag = {"at": Vector3(0, 0.45, 1.75), "wide": 1.0, "lean": 35.0, "post": 0.0}
			if display.position.y > 1.0:
				tag = {"at": Vector3(0, -0.07, 1.56), "wide": 1.4, "down": true}
			mark_at = Vector3(0, 0.03, 1.6)
			mark_wide = 1.2
		_:
			model.add_child(_part(Vector3(0.8, 0.04, 0.45), Vector3(0, -0.29, 0), Color(0.2, 0.2, 0.22)))
			var glow: bool = ItemDB.item_rarity(id) >= ItemDB.Rarity.EPIC
			# A taller stack the more copies you hold.
			var stack := mini(display.count, 4)
			for n in stack:
				_supply_case(model, Vector3(0, -0.19 + 0.17 * n, 0), color, glow)
			if Look.enabled:
				Look.merge_pieces(model, false, true)
			box = Vector3(0.85, 0.8, 0.6)
	display.add_child(model)
	_add_collision(display, box, box_at)
	# What `focus` frames when this is aimed at.
	display.set_meta("hit_box", box)
	display.set_meta("hit_at", box_at)
	var text := ItemDB.item_name(id)
	if display.count > 1:
		text += "  x%d" % display.count
	if model.has_meta("on_bench"):
		text += "\nON THE BENCH"
	elif display.equipped:
		text += "\nEQUIPPED"
	var plate := _name_tag(display, text, color, tag)
	# A bay's own plate names what is parked there: once is enough.
	if display.has_node("BayPlate"):
		plate.visible = false
		(display.get_node("NameTag") as Node3D).visible = false
	if display.equipped:
		# A lit bar under whatever you are taking on your next run.
		var bar := _part(Vector3(mark_wide, 0.025, 0.03), mark_at, Color(1.0, 0.62, 0.22), true)
		bar.name = "EquippedMark"
		display.add_child(bar)


## The gunsmith bench: a heavy table against the workshop's back wall, with a
## cradle in the middle for the one gun on it and a lit card on the panel
## behind that says what is on the gun and what can go on it. The gun and
## the card are rebuilt with the rest of the displays.
func _build_bench() -> void:
	var bench := StaticBody3D.new()
	bench.name = "GunsmithBench"
	bench.collision_layer = Actor.LAYER_WORLD
	bench.collision_mask = 0
	bench.transform = bench_transform()
	var top := Color(0.2, 0.21, 0.23)
	var steel := Color(0.24, 0.25, 0.27)
	var dark := Color(0.1, 0.1, 0.11)
	bench.add_child(_part(Vector3(2.0, 0.08, 0.8), Vector3(0, 0.92, 0), top))
	for x: float in [-0.92, 0.92]:
		for z: float in [-0.34, 0.34]:
			bench.add_child(_part(Vector3(0.08, 0.88, 0.08), Vector3(x, 0.44, z), steel))
	bench.add_child(_part(Vector3(1.9, 0.04, 0.7), Vector3(0, 0.25, 0), steel))
	# The cradle the gun lies in, lit along its front edge.
	bench.add_child(_part(Vector3(1.2, 0.05, 0.3), Vector3(0, 0.985, 0.0), dark))
	bench.add_child(_part(Vector3(1.2, 0.012, 0.02), Vector3(0, 1.01, 0.16), Color(0.25, 0.9, 1.0), true))
	for x: float in [-0.35, 0.35]:
		bench.add_child(_part(Vector3(0.06, 0.16, 0.2), Vector3(x, 1.06, 0.0), steel))
	# The panel behind, which carries the card, and a lamp over the cradle.
	bench.add_child(_part(Vector3(2.0, 1.3, 0.05), Vector3(0, 1.62, -0.38), Color(0.15, 0.15, 0.17)))
	bench.add_child(_part(Vector3(0.5, 0.03, 0.12), Vector3(0, 2.36, -0.25), Color(1.0, 0.85, 0.6), true))
	if owns("bench_workshop"):
		# A workshop bench: a parts cabinet under the top and a second lamp.
		bench.add_child(_part(Vector3(0.6, 0.6, 0.6), Vector3(0.6, 0.57, 0.0), steel))
		for y: float in [0.42, 0.72]:
			bench.add_child(_part(Vector3(0.5, 0.02, 0.01), Vector3(0.6, y, 0.305), Color(1.0, 0.85, 0.6), true))
		bench.add_child(_part(Vector3(0.4, 0.03, 0.12), Vector3(-0.7, 2.36, -0.25), Color(1.0, 0.85, 0.6), true))
	if owns("bench_master"):
		# A master's bench: lit edges.
		for z: float in [-0.4, 0.4]:
			bench.add_child(_part(Vector3(2.0, 0.03, 0.03), Vector3(0, 0.95, z), Color(0.25, 0.9, 1.0), true))
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.1, 1.0, 0.85)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0, 0.5, 0)
	bench.add_child(col)
	# Its name on the panel's top edge, under the lamp.
	var title := _label(bench_name().to_upper(), Color(1.0, 0.62, 0.22), 0.08)
	title.name = "Title"
	title.outline_size = 0
	title.position = Vector3(0, 2.22, -0.35)
	bench.add_child(title)
	_keep(bench)
	_build_craft_console()
	if Look.enabled:
		var light := Look.lamp(Color(1.0, 0.9, 0.75), 2.0, 5.0)
		light.position = bench_transform() * Vector3(0, 2.2, 0.2)
		_keep(light)


## The fabricator: a cabinet in the workshop with a screen on top, where
## gear is crafted from blueprints.
func _build_craft_console() -> void:
	var console := CraftConsole.new()
	console.name = "Station_%s" % CRAFT_ID
	console.base = self
	console.id = CRAFT_ID
	console.transform = craft_transform()
	_dress_console(console, CRAFT_COLOR, "Craft from blueprints", CRAFT_TITLE)
	# A print bed beside the monitor post, lit like something is being made.
	console.add_child(_part(Vector3(0.4, 0.03, 0.3), Vector3(0.36, 1.02, 0.05), CRAFT_COLOR, true))
	_keep(console)
	stations.append(console)


## What the bench is called, by how far it has been upgraded.
func bench_name() -> String:
	if owns("bench_master"):
		return "Master bench"
	return "Workshop bench" if owns("bench_workshop") else "Gunsmith bench"


## The one gun on the bench, its attachments on, and the card behind it. At
## rest that is the primary you will deploy with; in use it is whatever the
## wheel has turned to (`bench_shown_gun`, `bench_shown_fitted`), so every
## change shows on the gun before it is picked.
func _build_bench_gun() -> void:
	_bench_key = _bench_key_now()
	var id := bench_shown_gun()
	if id == "":
		return
	var fitted := bench_shown_fitted()
	var gun := bench_gun(id, fitted)
	var bare := bench_gun(id, [])
	var visual := gun.build_visual()
	var shown := Bench.new()
	shown.base = self
	shown.item_id = id
	shown.name = "BenchGun"
	shown.transform = bench_transform() * _spot(Vector3(0.0, 1.2, 0.0), 0.0)
	var model := Node3D.new()
	model.name = "Model"
	visual.rotation.y = PI / 2.0
	# Bigger than on the rack, so what is fitted shows from the bench.
	visual.scale = Vector3.ONE * bench_scale
	model.add_child(visual)
	shown.add_child(model)
	_add_collision(shown, Vector3(1.6, 0.5, 0.6), Vector3.ZERO)
	# `Look` swaps in the real model and moves the attachments onto it.
	shown.set_meta("display_item", id)
	_display_root.add_child(shown)
	# The card: a lit panel on the board above the gun, the rows on its left
	# and what the attachments change on its right.
	var where := bench_transform() * Transform3D(Basis.IDENTITY, Vector3(0, 1.93, -0.35))
	var tablet := _part(Vector3(1.84, 0.68, 0.02), Vector3.ZERO, Color(0.05, 0.06, 0.07))
	tablet.name = "SpecTablet"
	tablet.transform = where * Transform3D(Basis.IDENTITY, Vector3(0, -0.03, 0))
	_display_root.add_child(tablet)
	var columns := [["SpecCard", bench_card(), -0.86], ["SpecStats", bench_stats(gun, bare), 0.12]]
	for column: Array in columns:
		var label := _label(column[1], Color(0.55, 0.95, 1.0), 0.036)
		label.name = column[0]
		label.outline_size = 4
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		# Its text starts at the column's x and runs right.
		label.width = 0.84 / label.pixel_size
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.transform = where * Transform3D(Basis.IDENTITY, Vector3(column[2], 0.27, 0.012))
		_display_root.add_child(label)
	gun.free()
	bare.free()


# --- Using the bench -----------------------------------------------------------

## The rows on the bench card: the gun, then each attachment slot.
func bench_rows() -> Array[String]:
	var rows: Array[String] = ["primary"]
	for slot: String in Loadout.ATTACHMENT_SLOTS:
		rows.append(slot)
	return rows


## What a row can be turned to. The gun: every primary in the stash, one of
## each, then "" (nothing equipped: the free scrap gun). An attachment slot:
## "" (nothing fitted), then every attachment in the stash that fits it.
func bench_choices(slot: String) -> Array[String]:
	var out: Array[String] = []
	if slot == "primary":
		out = bench_guns()
		out.append("")
		return out
	out.append("")
	for id: Variant in stash:
		if typeof(id) == TYPE_STRING and Loadout.fits(slot, id) and id not in out:
			out.append(id)
	return out


## Every gun that can go on the bench: the primaries in the stash, in stash
## order, one of each, then the free scrap gun.
func bench_guns() -> Array[String]:
	var out: Array[String] = []
	for id: Variant in StashRules.equippable(stash):
		if typeof(id) == TYPE_STRING and Loadout.is_primary(id) and id not in out:
			out.append(id)
	return out


## What a row holds in the loadout now ("" for nothing).
func bench_current(slot: String) -> String:
	var id: String = loadout.get(slot, "")
	if slot == "primary" and (id == "" or not ItemDB.has_tag(id, "firearm")):
		return ""
	return id


## The gun on the bench: the one the wheel is on while the gun row is being
## picked, else the primary in the loadout (or the free scrap gun).
func bench_shown_gun() -> String:
	var id := bench_current("primary")
	if bench_open and bench_picking and bench_row == 0:
		id = bench_choice
	return id if id != "" else starter_primary()


## The attachments on the bench's gun: the loadout's, with the one the wheel
## is on in place of its slot's while an attachment row is being picked.
func bench_shown_fitted() -> Array[String]:
	var out: Array[String] = []
	var picking := bench_rows()[bench_row] if bench_open and bench_picking and bench_row > 0 else ""
	for slot: String in Loadout.ATTACHMENT_SLOTS:
		var id := bench_choice if slot == picking else bench_current(slot)
		if id != "":
			out.append(id)
	return out


## Takes up the bench: the wheel starts on the gun row, on the gun in the
## loadout.
func use_bench() -> void:
	if read_only:
		return
	bench_open = true
	bench_row = 0
	bench_picking = true
	bench_choice = bench_current("primary")
	bench_used.emit()
	_refresh_bench()


## Steps away from the bench. Anything turned to but not picked is dropped.
func leave_bench() -> void:
	if not bench_open:
		return
	bench_open = false
	bench_picking = false
	bench_row = 0
	_refresh_bench()


## A notch of the wheel (`step` 1 down, -1 up): picking, the next choice of
## the row, shown on the gun at once; otherwise the next attachment row.
func bench_scroll(step: int) -> void:
	if not bench_open or step == 0:
		return
	if bench_picking:
		var choices := bench_choices(bench_rows()[bench_row])
		var at := maxi(choices.find(bench_choice), 0)
		bench_choice = choices[posmod(at + signi(step), choices.size())]
	else:
		var count := bench_rows().size() - 1
		bench_row = 1 + posmod(bench_row - 1 + signi(step), count)
	_refresh_bench()


## A click: on a row, start turning through its choices; picking, take the
## choice on show. A gun picked moves on to its attachments.
func bench_select() -> void:
	if not bench_open:
		return
	if not bench_picking:
		bench_picking = true
		bench_choice = bench_current(bench_rows()[bench_row])
		_refresh_bench()
		return
	var slot := bench_rows()[bench_row]
	var choice := bench_choice
	bench_picking = false
	if slot == "primary":
		bench_row = 1
	_refresh_bench()
	if choice != bench_current(slot):
		equip_requested.emit(slot, choice)


## A step back: picking, drop the choice on show and return to the rows.
## Returns false when there is nothing to step back from (time to leave).
func bench_back() -> bool:
	if not bench_open:
		return false
	if not bench_picking:
		return false
	bench_picking = false
	if bench_row == 0:
		bench_row = 1
	_refresh_bench()
	return true


## What the bench shows, to tell when it needs building again.
func _bench_key_now() -> String:
	return var_to_str([bench_shown_gun(), bench_shown_fitted(), bench_card()])


## Rebuilds the bench's gun and card from the bench state.
func _refresh_bench() -> void:
	if not is_inside_tree():
		return
	for node_name: String in BENCH_NODES:
		var old := _display_root.get_node_or_null(node_name)
		if old:
			_display_root.remove_child(old)
			old.queue_free()
	_build_bench_gun()


## The bench card's left column: a row for the gun and each attachment slot
## with what is on it, the row in use marked (‹ › while the wheel turns
## through it), and in use the controls under them.
func bench_card() -> String:
	var lines: Array[String] = []
	var rows := bench_rows()
	for i in rows.size():
		var slot := rows[i]
		var id := bench_shown_gun() if slot == "primary" else ""
		if slot != "primary":
			var shown := bench_shown_fitted()
			for fitted: String in shown:
				if Loadout.attachment_slot(fitted) == slot:
					id = fitted
		var label := "GUN" if slot == "primary" else slot.to_upper()
		var value := ItemDB.item_name(id) if id != "" else "—"
		if slot == "primary" and bench_current("primary") == "" and not (bench_open and bench_picking and bench_row == 0):
			# No primary: the scrap gun stands in so attachments show on something.
			value = "— none equipped"
		if slot != "primary":
			var spare := bench_choices(slot).size() - 1
			if id == "" and spare == 0:
				value = "— (none owned)"
		var here := bench_open and bench_row == i
		if here and bench_picking:
			value = "‹ %s ›" % value
		lines.append("%s %s   %s" % ["▶" if here else "   ", label, value])
	if bench_open:
		lines.append("")
		lines.append("◎ turn   ● pick   ○ back   Esc leave")
	return "\n".join(lines)


## The bench card's right column: the gun's name and what its attachments
## change, from the bare gun's value to the fitted one.
func bench_stats(gun: Gun, bare: Gun) -> String:
	var lines: Array[String] = [gun.display_name.to_upper()]
	var diffs := spec_lines(gun, bare)
	if diffs.is_empty():
		lines.append("Nothing fitted changes it")
	lines.append_array(diffs)
	return "\n".join(lines)


## What the attachments change on a gun, one line per stat, from the bare
## gun's value to the fitted one.
static func spec_lines(gun: Gun, bare: Gun) -> Array[String]:
	var lines: Array[String] = []
	var rows := [
		["Damage", "damage", "%.0f"], ["Fire rate", "rpm", "%.0f/min"], ["Magazine", "mag_size", "%d"],
		["Reload", "reload_time", "%.1fs"], ["Spread", "spread_deg", "%.2f°"], ["Aimed spread", "ads", "%.2f°"],
		["Moving spread", "move_spread_deg", "%.2f°"], ["Longest spray", "max_bloom", "+%.2f°"],
		["Spread a shot", "bloom_per_shot", "+%.2f°"], ["Spray settles", "bloom_recovery", "%.1f°/s"],
		["Recoil", "recoil_kick_deg", "%.2f°"], ["Aiming takes", "ads_time", "%.2fs"],
		["Full damage to", "falloff_start", "%.0fm"], ["Range", "max_range", "%.0fm"],
		["Heard from", "shot_noise", "%.0fm"], ["Zoom", "ads_zoom", "%.1fx"],
	]
	for row: Array in rows:
		var before := _spec_value(bare, row[1])
		var after := _spec_value(gun, row[1])
		if row[1] == "max_range" and bare.falloff_start > 0.0:
			# The full-damage range tells it better, and the card has little room.
			continue
		if absf(after - before) > 0.001:
			lines.append("%s  %s → %s" % [row[0], row[2] % before, row[2] % after])
	if gun.quiet:
		lines.append("Suppressed: no tracer or flash")
	return lines


## The attachments in the loadout, one per slot.
func fitted_attachments() -> Array[String]:
	var out: Array[String] = []
	for slot: String in Loadout.ATTACHMENT_SLOTS:
		var id: String = loadout.get(slot, "")
		if id != "":
			out.append(id)
	return out


## The free primary, for when none is equipped.
static func starter_primary() -> String:
	for id: String in ItemDB.all_ids():
		if ItemDB.has_tag(id, "starter") and Loadout.fits("primary", id):
			return id
	return ""


## A gun set up as `id` with `fitted` attachments on, not in any tree.
static func bench_gun(id: String, fitted: Array) -> Gun:
	var gun := Gun.new()
	gun.item_id = id
	gun.display_name = ItemDB.item_name(id)
	Loadout._apply_stats(gun, ItemDB.item_stats(id))
	gun.fit(fitted)
	return gun


static func _spec_value(gun: Gun, key: String) -> float:
	match key:
		"rpm":
			return 60.0 / maxf(gun.fire_interval, 0.001)
		"ads":
			return gun.spread_deg * gun.ads_spread_mult
	return float(gun.get(key))


# --- The plan table ------------------------------------------------------------

## The plan table: a round table in the middle of the hub with the base
## drawn over it in light (the hub in its shape, a tile per socket in its
## room's colour with the room's style sketched on it), and a screen on a
## lectern at its near edge. Using it takes it up (`use_plan`): the view
## moves in over the lectern and the screen there is the customizer
## (`core/ui/plan_panel.gd`, mounted by the view): the layout, the rooms and
## each room's style. Whatever the screen points at is shown on the
## hologram at once (`plan_preview`); a pick asks for the change
## (`plan_change`, `room_placed`) or for the unlock (`plan_buy`,
## `upgrade_requested`).
func _build_plan_table() -> void:
	var table := PlanTable.new()
	table.name = "PlanTable"
	table.base = self
	table.transform = plan_transform()
	var dark := Color(0.14, 0.15, 0.17)
	var glow := Color(0.35, 0.85, 1.0)
	table.add_child(_part(Vector3(0.8, PLAN_TOP - 0.06, 0.8), Vector3(0, (PLAN_TOP - 0.06) * 0.5, 0), dark))
	table.add_child(_part(Vector3(1.3, 0.06, 1.3), Vector3(0, 0.03, 0), dark))
	var top := MeshInstance3D.new()
	top.name = "Top"
	var disc := CylinderMesh.new()
	disc.top_radius = PLAN_RADIUS
	disc.bottom_radius = PLAN_RADIUS - 0.08
	disc.height = 0.08
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.12, 0.14)
	disc.material = mat
	top.mesh = disc
	top.position = Vector3(0, PLAN_TOP - 0.04, 0)
	table.add_child(top)
	var rim := _ring(PLAN_RADIUS, Vector3(0, PLAN_TOP, 0), glow, 0.02)
	rim.name = "Rim"
	rim.scale = Vector3.ONE
	table.add_child(rim)
	var shape := CylinderShape3D.new()
	shape.radius = PLAN_RADIUS
	shape.height = PLAN_TOP
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0, PLAN_TOP * 0.5, 0)
	table.add_child(col)
	# The lectern at the near edge, its screen tipped back toward whoever
	# stands at it. At rest the screen says what the table does.
	var lectern := PLAN_SCREEN_AT.origin
	table.add_child(_part(Vector3(0.24, lectern.y - 0.2, 0.24), Vector3(0, (lectern.y - 0.2) * 0.5, lectern.z - 0.12), dark))
	_add_collision(table, Vector3(PLAN_SCREEN.x + 0.1, lectern.y + 0.3, 0.5), Vector3(0, (lectern.y + 0.3) * 0.5, lectern.z - 0.1))
	var screen := Node3D.new()
	screen.name = "PlanScreen"
	screen.transform = PLAN_SCREEN_AT
	screen.add_child(_part(Vector3(PLAN_SCREEN.x + 0.08, PLAN_SCREEN.y + 0.08, 0.06), Vector3(0, 0, -0.035), dark))
	screen.add_child(_part(Vector3(PLAN_SCREEN.x + 0.1, 0.02, 0.07), Vector3(0, PLAN_SCREEN.y * 0.5 + 0.05, -0.03), glow, true))
	var idle := _part(Vector3(PLAN_SCREEN.x, PLAN_SCREEN.y, 0.01), Vector3.ZERO, Color(0.02, 0.06, 0.08), true)
	idle.name = "Idle"
	screen.add_child(idle)
	var hint := _label("BASE PLAN\nLayout  ·  Rooms  ·  Styles", glow.lightened(0.2), 0.1)
	hint.name = "IdleText"
	hint.position = Vector3(0, 0, 0.012)
	screen.add_child(hint)
	table.add_child(screen)
	# The table takes up the room in the middle: it stands in the way like
	# the bench, so it is part of the world too.
	table.collision_layer = Actor.LAYER_WORLD | Actor.LAYER_INTERACT
	add_child(table)
	_gated.append(table)
	plan_table = table
	_refresh_plan()


## Where the plan table stands and which way it faces (local +Z is where you
## stand to use it: toward the door, so the base lies on it as you see it).
func plan_transform() -> Transform3D:
	return _spot(PLAN_AT, 0.0)


## The lectern's screen node, where the customizer is mounted while in use.
func plan_screen() -> Node3D:
	if plan_table == null or not is_instance_valid(plan_table):
		return null
	return plan_table.get_node_or_null("PlanScreen")


## The plan the table shows: the one in use, or what the screen points at
## (`plan_preview`).
func plan_shown() -> Dictionary:
	return plan_hover if plan_open and not plan_hover.is_empty() else base_plan


## Shows `plan` on the table's hologram while the table is in use, as a
## preview: nothing changes until it is picked. An empty plan shows the one
## in use again.
func plan_preview(plan: Dictionary) -> void:
	var shown := {} if plan.is_empty() else BasePlan.clean(plan)
	if shown == base_plan:
		shown = {}
	if shown == plan_hover:
		return
	plan_hover = shown
	_refresh_plan()


## Picks a change at the table (see `BasePlan.change`: a socket and a room,
## "shape" and a hub shape, "style:<room>" and a style). If the base's
## upgrades allow it, asks for it (`room_placed`) and returns ""; otherwise
## returns why not (an unlock to buy first: `plan_unlock`).
func plan_change(key: String, value: String) -> String:
	if read_only:
		return "Not your base."
	var result := BasePlan.change(base_plan, upgrades, key, value)
	if not result.ok:
		return str(result.error)
	if result.plan != base_plan:
		room_placed.emit(key, value)
	return ""


## What a change still needs unlocking, or "" if it is free or owned.
func plan_unlock(key: String, value: String) -> String:
	var id := BasePlan.unlock_for(key, value)
	return "" if id == "" or owns(id) else id


## Asks to buy the unlock a change needs (`upgrade_requested`). Returns ""
## if asked, or why not.
func plan_buy(key: String, value: String) -> String:
	if read_only:
		return "Not your base."
	var id := plan_unlock(key, value)
	if id == "":
		return "Already yours."
	var why := upgrade_blocked(id)
	if why != "":
		return why
	upgrade_requested.emit(id)
	return ""


## The hub's outline in a shape, as x, z points round it (local to the base).
func shape_outline(shape: String) -> PackedVector2Array:
	var size: Vector3 = HUB_SIZES.get(shape, HUB_SIZES["hall"])
	var out := PackedVector2Array()
	if shape == "ring":
		var corner := size.x * 0.5 / cos(PI / 8.0)
		for i in 8:
			var angle := PI / 8.0 + PI / 4.0 * i
			out.append(Vector2(sin(angle), cos(angle)) * corner)
		return out
	var half := Vector2(size.x, size.z) * 0.5
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		out.append(corner * half)
	return out


## A socket's room's outline in a shape, whole, as x, z points (local to the
## base).
func socket_outline(shape: String, socket: String) -> PackedVector2Array:
	var xf := shape_socket(shape, socket)
	var half := socket_size.x * 0.5
	var out := PackedVector2Array()
	for at: Vector3 in [Vector3(-half, 0, 0), Vector3(half, 0, 0), Vector3(half, 0, -socket_size.z), Vector3(-half, 0, -socket_size.z)]:
		var p := xf * at
		out.append(Vector2(p.x, p.z))
	return out


## How far behind the hub's middle the range would begin in a shape (see
## `range_from`).
func shape_range_from(shape: String) -> float:
	var size: Vector3 = HUB_SIZES.get(shape, HUB_SIZES["hall"])
	if corridor_socket(shape):
		# Past the seventh socket's room off the corridor.
		return size.z * 0.5 + CORRIDOR_SOCKET_FROM[shape] + socket_size.x + 1.0
	return size.z * 0.5 + 0.5 + socket_size.z + 0.5


## A sketch of a room laid out in a style, whole, for the table's hologram
## and the screen's pictures: boxes as [centre, size] in the room's own space
## (`room_transform`), one for each spot its displays have, for its
## stations and bench, and for the style's big pieces (`STYLE_PIECES`).
func style_sketch(room: String, style: String) -> Array:
	var out: Array = []
	for kind: String in KIND_ROOMS:
		if KIND_ROOMS[kind] != room:
			continue
		var size := Vector3(2.0, 1.0, 3.2) if kind == "bay" else Vector3(0.55, 0.6, 0.55)
		if kind in ["rack_guns", "heavy_wall"]:
			size = Vector3(1.5, 0.4, 0.3)
		for i in int(BaseLayout.KINDS[kind]["spots"]):
			var xf := style_room_spot(kind, i, style, true)
			var turned := absf(xf.basis.z.x) > 0.7
			out.append([xf.origin + Vector3(0, size.y * 0.5, 0), Vector3(size.z, size.y, size.x) if turned else size])
	var spots: Array = []
	if room == "briefing":
		spots.append(style_station_spot(room, "table", style, true, Transform3D.IDENTITY))
	if room == "stores":
		spots.append(style_station_spot(room, CRAFT_ID, style, true, _spot(CRAFT_AT, CRAFT_YAW)))
	for id: String in STATIONS:
		if str(STATIONS[id]["room"]) == room:
			spots.append(style_station_spot(room, id, style, true, _spot(STATIONS[id]["at"], STATIONS[id]["yaw"])))
	for xf: Transform3D in spots:
		var turned := absf(xf.basis.z.x) > 0.7
		out.append([xf.origin + Vector3(0, 0.5, 0), Vector3(0.8, 1.0, 1.8) if turned else Vector3(1.8, 1.0, 0.8)])
	for piece: Array in STYLE_PIECES.get(style, []):
		out.append(piece)
	return out


## Draws the base over the table again, from the plan it shows: the hub in
## its shape, the corridor to the range, and a tile per socket with its
## room's style sketched on it. The room the screen points at stands out.
func _refresh_plan() -> void:
	if plan_table == null or not is_instance_valid(plan_table):
		return
	var old := plan_table.get_node_or_null("Holo")
	if old:
		plan_table.remove_child(old)
		old.queue_free()
	var shown := plan_shown()
	var shape := str(shown["shape"])
	var size: Vector3 = HUB_SIZES.get(shape, HUB_SIZES["hall"])
	var holo := Node3D.new()
	holo.name = "Holo"
	# A miniature of the base, centred over the table and sized to it
	# whatever the shape: the widest of them across its rooms.
	var reach := 0.0
	var far := 0.0
	for socket: String in BasePlan.SOCKETS:
		for p in socket_outline(shape, socket):
			reach = maxf(reach, absf(p.x))
			far = minf(far, p.y)
	var from := shape_range_from(shape)
	far = minf(far, -from)
	var span := maxf(reach * 2.0, size.z * 0.5 - far)
	var k := (PLAN_RADIUS * 2.0 - 0.3) / span
	var middle_z := (size.z * 0.5 + far) * 0.5
	holo.position = Vector3(0, PLAN_TOP + 0.3, -middle_z * k)
	holo.scale = Vector3.ONE * k
	plan_table.add_child(holo)
	var cyan := Color(0.35, 0.85, 1.0)
	if shape == "ring":
		var prism := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = size.x * 0.5 / cos(PI / 8.0)
		cyl.bottom_radius = cyl.top_radius
		cyl.height = 2.0
		cyl.radial_segments = 8
		cyl.rings = 1
		var probe := _holo(Vector3.ONE, Vector3.ZERO, cyan, 0.12)
		cyl.material = (probe.mesh as BoxMesh).material
		probe.free()
		prism.mesh = cyl
		prism.rotation.y = PI / 8.0
		prism.position = Vector3(0, 1.0, 0)
		prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holo.add_child(prism)
	else:
		holo.add_child(_holo(Vector3(size.x, 2.0, size.z), Vector3(0, 1.0, 0), cyan, 0.12))
	var lane := from - size.z * 0.5
	holo.add_child(_holo(Vector3(corridor.x, 2.4, lane), Vector3(0, 1.2, -size.z * 0.5 - lane * 0.5), cyan, 0.1))
	var styles: Dictionary = shown["styles"]
	for socket: String in BasePlan.SOCKETS:
		var room: String = shown[socket]
		var xf := shape_socket(shape, socket)
		var color: Color = ROOM_COLORS.get(room, cyan)
		var here := room == plan_focus
		var tile_node := Node3D.new()
		tile_node.name = "Tile_%s" % socket
		tile_node.transform = xf
		holo.add_child(tile_node)
		var tile := _holo(Vector3(socket_size.x - 0.4, 0.3, socket_size.z - 0.4), Vector3(0, 0.15, -socket_size.z * 0.5),
				color, 0.55 if here else 0.25)
		tile_node.add_child(tile)
		for piece: Array in style_sketch(room, str(styles.get(room, ""))):
			var box: Vector3 = piece[1]
			tile_node.add_child(_holo(box * Vector3(1, 1.6, 1), piece[0] * Vector3(1, 1.6, 1) + Vector3(0, 0.3, 0),
					color.lightened(0.35), 0.7 if here else 0.45))
		var name_label := _label(BasePlan.title(room).to_upper(), color.lightened(0.5), 1.1)
		name_label.name = "Name_%s" % socket
		name_label.outline_size = 4
		name_label.position = xf * Vector3(0, 5.5, -socket_size.z * 0.5)
		name_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		name_label.fixed_size = false
		holo.add_child(name_label)


## A see-through lit box for the table's hologram.
func _holo(size: Vector3, at: Vector3, color: Color, alpha: float) -> MeshInstance3D:
	var part := _part(size, at, color, true)
	var mat := (part.mesh as BoxMesh).material as StandardMaterial3D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color, alpha)
	mat.emission_energy_multiplier = 0.8
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return part


## Takes up the plan table: the view moves in over it (`plan_used`).
func use_plan() -> void:
	if read_only:
		return
	plan_open = true
	plan_hover = {}
	plan_focus = ""
	plan_used.emit()
	_refresh_plan()


## Steps away from the table. A preview not picked goes.
func leave_plan() -> void:
	if not plan_open:
		return
	plan_open = false
	plan_hover = {}
	plan_focus = ""
	_refresh_plan()


## Marks a room on the hologram (the one the screen points at), or none.
func plan_mark(room: String) -> void:
	if room == plan_focus:
		return
	plan_focus = room
	_refresh_plan()


## The armor paints the stash holds (`ArmorPaint`), in their order.
func owned_paints() -> Array[String]:
	return ArmorPaint.owned_paints(Economy.unlocked_outfits(stash))


## The paint after the one frames of `look` wear now, among those owned,
## round to "" (the frame's own colours).
func next_paint(look: String) -> String:
	var choices: Array[String] = [""]
	choices.append_array(owned_paints())
	var at := choices.find(str(paints.get(look, "")))
	return choices[(at + 1) % choices.size()]


## Shows the armor paints worn (frame look to paint, cleaned): the stands
## whose paint changed are built again.
func show_paints(p_paints: Variant) -> void:
	var fresh := ArmorPaint.clean(p_paints)
	if fresh == paints:
		return
	paints = fresh
	if is_inside_tree():
		_rebuild()


## The paint an armor stand's frame is shown in, or the trail a rig stand's
## nozzles burn in ("" for anything else).
func _stand_paint(entry: Dictionary) -> String:
	match entry.get("kind", ""):
		"armor_stand":
			return str(paints.get(SkinScript.frame_look(str(entry.get("id", ""))), ""))
		"rig_stand":
			return trail
	return ""


## The thruster trails the stash holds (`RigTrail`), in their order.
func owned_trails() -> Array[String]:
	return RigTrail.owned_trails(Economy.unlocked_outfits(stash))


## The trail after the one worn now, among those owned, round to "" (the
## factory flame).
func next_trail() -> String:
	var choices: Array[String] = [""]
	choices.append_array(owned_trails())
	var at := choices.find(trail)
	return choices[(at + 1) % choices.size()]


## Shows the thruster trail worn (cleaned): the rig stands are built again
## when it changed.
func show_trail(p_trail: Variant) -> void:
	var fresh := RigTrail.clean(p_trail)
	if fresh == trail:
		return
	trail = fresh
	if is_inside_tree():
		_rebuild()


## The trail swatch beside a rig stand (`TrailSwatch`): a small card on an
## arm at the stand's front right, a nozzle on it burning in the trail worn,
## named under it.
func _build_trail_swatch(display: Display) -> void:
	var colours := RigTrail.colours(trail)
	var swatch := TrailSwatch.new()
	swatch.name = "TrailSwatch"
	swatch.base = self
	swatch.position = Vector3(0.42, 0.95, 0.56)
	swatch.add_child(_part(Vector3(0.03, 0.03, 0.2), Vector3(0, -0.05, -0.12), Color(0.2, 0.2, 0.22)))
	swatch.add_child(_part(Vector3(0.24, 0.2, 0.025), Vector3.ZERO, Color(0.1, 0.1, 0.11)))
	swatch.add_child(_part(Vector3(0.06, 0.04, 0.02), Vector3(0, 0.07, 0.016), Color(0.3, 0.3, 0.32)))
	var glow := _part(Vector3(0.07, 0.08, 0.01), Vector3(0, 0.01, 0.016), colours["glow"], true)
	glow.name = "Glow"
	swatch.add_child(glow)
	var core := _part(Vector3(0.03, 0.05, 0.012), Vector3(0, 0.025, 0.018), colours["core"], true)
	core.name = "Core"
	swatch.add_child(core)
	var label := _label(RigTrail.trail_name(trail), Color(0.85, 0.87, 0.9), 0.04)
	label.position = Vector3(0, -0.075, 0.016)
	label.name = "TrailName"
	_near_only(label, 4.0)
	swatch.add_child(label)
	_add_collision(swatch, Vector3(0.26, 0.24, 0.08), Vector3.ZERO)
	display.add_child(swatch)


## The paint swatch beside an armor stand (`PaintSwatch`): a small card on
## an arm at the stand's front right, its plate colour and lit accent
## showing the paint the frame is in, named under it.
func _build_swatch(display: Display, id: String) -> void:
	var look := SkinScript.frame_look(id)
	var paint := str(paints.get(look, ""))
	var style := SkinScript.frame_style(id, paint)
	var swatch := PaintSwatch.new()
	swatch.name = "PaintSwatch"
	swatch.base = self
	swatch.look = look
	swatch.position = Vector3(0.42, 0.95, 0.56)
	swatch.add_child(_part(Vector3(0.03, 0.03, 0.2), Vector3(0, -0.05, -0.12), Color(0.2, 0.2, 0.22)))
	swatch.add_child(_part(Vector3(0.24, 0.2, 0.025), Vector3.ZERO, Color(0.1, 0.1, 0.11)))
	var plate := _part(Vector3(0.1, 0.12, 0.01), Vector3(-0.05, 0.02, 0.016), style["plate"])
	plate.name = "Plate"
	swatch.add_child(plate)
	swatch.add_child(_part(Vector3(0.1, 0.05, 0.01), Vector3(0.06, 0.05, 0.016), style["plate2"]))
	var accent := _part(Vector3(0.1, 0.025, 0.01), Vector3(0.06, -0.01, 0.016), style["accent"], true)
	accent.name = "Accent"
	swatch.add_child(accent)
	var label := _label(ArmorPaint.paint_name(paint), Color(0.85, 0.87, 0.9), 0.04)
	label.position = Vector3(0, -0.075, 0.016)
	label.name = "PaintName"
	_near_only(label, 4.0)
	swatch.add_child(label)
	_add_collision(swatch, Vector3(0.26, 0.24, 0.08), Vector3.ZERO)
	display.add_child(swatch)


## A mannequin wearing the frame: the same carrier, belt and shoulder pads
## it is worn as (`ActorSkin.build_frame`, `build_belt`, `build_pad`), in
## the paint its look is worn in (`paints`), so the stand shows its look,
## its weight and its colours.
func _build_armor(model: Node3D, id: String, _color: Color) -> void:
	var paint := str(paints.get(SkinScript.frame_look(id), ""))
	var dummy := Color(0.22, 0.22, 0.24)
	model.add_child(_part(Vector3(0.7, 0.08, 0.7), Vector3(0, 0.04, 0), dummy))
	model.add_child(_part(Vector3(0.1, 0.9, 0.1), Vector3(0, 0.5, 0), dummy))
	# A torso the carrier fits, about a body's (0.3 m by 0.25 m at the chest).
	model.add_child(_part(Vector3(0.28, 0.52, 0.22), Vector3(0, 1.22, 0), dummy))
	model.add_child(_part(Vector3(0.14, 0.2, 0.14), Vector3(0, 1.6, 0), dummy))
	# Hung as a body wears them (the first build, its arms down), on a frame
	# turned to face +Z with the mannequin; the plates are built facing -Z.
	var Fit = SkinScript.ArmorModel.BodyFit
	var worn := Node3D.new()
	worn.rotation.y = PI
	model.add_child(worn)
	for piece: Array in [[SkinScript.build_frame(id, paint), "Chest"], [SkinScript.build_belt(id, paint), "Hips"]]:
		var plates: Node3D = piece[0]
		plates.position = Fit.bone("m", piece[1])
		worn.add_child(plates)
	for out: float in [-1.0, 1.0]:
		var pad := SkinScript.build_pad(id, out, paint)
		var arm = SkinScript.ArmorModel.Limb.new("m", "UpperArm", out)
		var poses: Array = Fit.arm_poses("m", out)
		pad.transform = (poses[0] if not poses.is_empty() else Transform3D.IDENTITY) * arm.frame
		worn.add_child(pad)


## A flight rig on a stand. Its stats pick the shape: wings glide, boots only
## kick, a jetpack thrusts.
func _build_rig(model: Node3D, id: String, color: Color) -> void:
	var stats := ItemDB.item_stats(id)
	var dark := Color(0.2, 0.2, 0.22)
	# The nozzles glow in the thruster trail worn (`RigTrail`).
	var flame: Color = RigTrail.colours(trail)["glow"]
	model.add_child(_part(Vector3(0.7, 0.08, 0.7), Vector3(0, 0.04, 0), dark))
	model.add_child(_part(Vector3(0.1, 1.3, 0.1), Vector3(0, 0.7, -0.1), dark))
	if stats.has("glide_fall_speed"):
		for x: float in [-1.0, 1.0]:
			var wing := _part(Vector3(0.9, 0.06, 0.4), Vector3(x * 0.5, 1.35, 0), color)
			wing.rotation.z = x * 0.35
			model.add_child(wing)
		model.add_child(_part(Vector3(0.24, 0.4, 0.2), Vector3(0, 1.3, 0), dark))
	elif int(stats.get("max_charges", 0)) > 0:
		for x: float in [-0.16, 0.16]:
			model.add_child(_part(Vector3(0.18, 0.4, 0.34), Vector3(x, 0.3, 0.1), color))
			model.add_child(_part(Vector3(0.1, 0.08, 0.1), Vector3(x, 0.1, -0.02), flame, true))
	else:
		model.add_child(_part(Vector3(0.5, 0.6, 0.2), Vector3(0, 1.25, 0), color))
		for x: float in [-0.18, 0.18]:
			model.add_child(_part(Vector3(0.16, 0.5, 0.16), Vector3(x, 1.05, -0.16), dark))
			model.add_child(_part(Vector3(0.1, 0.06, 0.1), Vector3(x, 0.78, -0.16), flame, true))


func _add_collision(body: Interactable, size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at
	body.add_child(col)


func _part(size: Vector3, at: Vector3, color: Color, glow := false) -> MeshInstance3D:
	return Weapon.make_part(size, at, color, glow)


func _label(text: String, color: Color, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.outline_size = 12
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Writing on a wall is read from the front only, never mirrored from
	# behind. Labels that turn to face you (billboards) are unaffected.
	label.double_sided = false
	return label


# ------------------------------------------------ the watch's summon at home ----
# Every vehicle and weapon the account owns can be summoned off the watch at
# home (Caleb's call). Like the rest of the room this is a view of the stash:
# a vehicle thrown here unpacks to be ridden around the base and packs back
# onto the watch, and nothing here is stored, risked or sent anywhere. A
# weapon picked on the watch is equipped through `equip_requested`.

## How far ahead of the thrower a vehicle unpacks, at most.
var toy_reach := 7.0
## The room a vehicle needs to unpack, unless its `footprint` stat says.
var toy_room := Vector3(1.3, 1.2, 2.6)
## The vehicles out in the base, item id -> vehicle.
var out_vehicles := {}
## Seconds from a throw to the toy leaving the hand (as `Raid.toy_windup`),
## and how fast it flies to where it unpacks, in m/s along the ground.
var toy_windup := 0.3
var toy_fly_speed := 11.0
## Throws on their way: { id, at, heading, windup, from, age, time, node }.
var _toy_throws: Array[Dictionary] = []


## The base a node is in, or null.
static func of(node: Node) -> HomeBase:
	while node != null:
		if node is HomeBase:
			return node
		node = node.get_parent()
	return null


## The vehicles on the watch at home: every one the owner has, one of each,
## less those already out in the base.
func watch_vehicles() -> Array[String]:
	var ids: Array[String] = []
	if read_only:
		return ids
	for id: String in stash + [str(loadout.get("vehicle", ""))]:
		if ItemDB.has_tag(id, "vehicle") and id not in ids and not is_instance_valid(out_vehicles.get(id)) \
				and not LaunchScope.holds_item(id) \
				and not _toy_throws.any(func(t: Dictionary) -> bool: return t.id == id):
			ids.append(id)
	return ids


## The weapons the owner has that are not worn, for the watch's carousel at
## home, one of each.
func watch_weapons() -> Array[String]:
	var ids: Array[String] = []
	if read_only:
		return ids
	var worn: Array = [loadout.get("primary", ""), loadout.get("sidearm", ""), loadout.get("melee", "")]
	for id: String in StashRules.equippable(stash):
		if Loadout.summonable(id) and id not in ids and id not in worn:
			ids.append(id)
	return ids


## Throws vehicle `item_id` off the watch: it unpacks on the floor ahead of
## `actor`, where they aim, if there is room. Returns "" if it did, or why
## not (also sent as a notice).
func throw_toy(actor: Actor, item_id: String) -> String:
	var why := ""
	var at := Vector3.INF
	var heading := actor.cmd.yaw if actor != null else 0.0
	var room: Vector3 = ItemDB.item_stats(item_id).get("footprint", toy_room)
	if actor == null or actor != player or actor.is_dead:
		why = "not now"
	elif item_id not in watch_vehicles():
		why = "That is not on your watch"
	elif actor.vehicle != null:
		why = "Get off first"
	elif not _toy_throws.is_empty():
		why = "Throwing"
	else:
		at = toy_spot(actor, room)
		if at == Vector3.INF:
			why = "No room there"
	if why != "":
		if actor != null:
			actor.notice.emit(why)
		return why
	# The arm draws back and comes through; the toy flies at the release and
	# unpacks where it comes down (`_tick_toy_throws`).
	actor.toy_in_hand = item_id
	actor.toy_throws += 1
	_toy_throws.append({"id": item_id, "at": at, "heading": heading, "windup": toy_windup})
	if toy_windup <= 0.0:
		_tick_toy_throws(0.0)
	return ""


## Takes vehicle `item_id` off the watch into the player's hand to throw,
## or puts it back with "". Only the look. "" if it is in hand, or why not.
func hold_toy(actor: Actor, item_id: String) -> String:
	if actor == null or actor != player or actor.is_dead or not _toy_throws.is_empty():
		return "not now"
	var why := ""
	if item_id != "" and item_id not in watch_vehicles():
		why = "That is not on your watch"
	elif item_id != "" and actor.vehicle != null:
		why = "Get off first"
	actor.toy_in_hand = item_id if why == "" else ""
	return why


## Thrown toys at home: each leaves the hand after the windup, flies an arc
## to the spot picked when it was thrown, and unpacks there.
func _tick_toy_throws(delta: float) -> void:
	for toy in _toy_throws.duplicate():
		if toy.has("windup"):
			toy.windup -= delta
			if toy.windup > 0.0:
				continue
			toy.erase("windup")
			if player == null or not is_instance_valid(player) or player.is_dead or player.vehicle != null:
				_toy_throws.erase(toy)
				if player != null and is_instance_valid(player):
					player.toy_in_hand = ""
				continue
			var aim := player.get_aim_dir()
			toy.from = player.get_eye_position() + aim * 0.6 - Vector3(0.0, 0.25, 0.0)
			var flat: float = Vector2(toy.at.x - toy.from.x, toy.at.z - toy.from.z).length()
			toy.time = clampf(flat / maxf(toy_fly_speed, 0.1), 0.25, 0.9)
			toy.age = 0.0
			var node: Node3D = VehicleScript.toy_model(toy.id)
			add_child(node)
			node.global_position = toy.from
			toy.node = node
			player.toy_in_hand = ""
			continue
		toy.age += delta
		var u := clampf(toy.age / toy.time, 0.0, 1.0)
		var node: Node3D = toy.node
		# A lob: along the line to the spot, with an arc over it.
		var lift: float = toy.time * toy.time * 2.5
		node.global_position = (toy.from as Vector3).lerp(toy.at, u) + Vector3.UP * 4.0 * lift * u * (1.0 - u)
		node.basis = VehicleScript.toy_flight_basis(toy.heading, VehicleScript.TOY_FLIP_TIME * u / 0.8).scaled(Vector3.ONE * VehicleScript.TOY_SCALE)
		if u < 1.0:
			continue
		_toy_throws.erase(toy)
		node.queue_free()
		var vehicle: Node3D = VehicleScript.new()
		vehicle.name = "Out_%s" % toy.id
		vehicle.setup(toy.id)
		vehicle.set("local_only", true)
		vehicle.rotation.y = toy.heading
		add_child(vehicle)
		vehicle.global_position = toy.at + Vector3(0.0, 0.25, 0.0)
		vehicle.call("unpack")
		out_vehicles[toy.id] = vehicle


## Where a vehicle needing `room` unpacks for `actor`: on the floor along
## their aim, short of any wall, or `Vector3.INF` if it does not fit.
func toy_spot(actor: Actor, room: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var flat := Vector3(actor.get_aim_dir().x, 0.0, actor.get_aim_dir().z)
	if flat.length() < 0.01:
		flat = Vector3(-sin(actor.cmd.yaw), 0.0, -cos(actor.cmd.yaw))
	flat = flat.normalized()
	var chest := actor.global_position + Vector3(0.0, 1.0, 0.0)
	var reach := toy_reach
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + flat * reach, Actor.LAYER_WORLD))
	if not wall.is_empty():
		reach = chest.distance_to(wall.position) - room.z * 0.5 - 0.3
	# Out from under the thrower's own feet, then as far as it goes.
	var near := room.z * 0.5 + 1.2
	var d := reach
	while d >= near:
		var over := chest + flat * d
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * 4.0, Actor.LAYER_WORLD))
		if not hit.is_empty() and Raid.room_to_unpack(space, hit.position, actor.cmd.yaw, room):
			return hit.position
		d -= 0.75
	return Vector3.INF


## Packs the vehicle `actor` is looking at back onto the watch, if it is one
## of theirs out in the base with nobody on it. "" if it was packed.
func pack_vehicle(actor: Actor) -> String:
	var seat := actor.find_interactable() if actor != null and actor.vehicle == null else null
	var vehicle: Variant = seat.get("vehicle") if seat != null else null
	var id := ""
	for key: String in out_vehicles:
		if out_vehicles[key] == vehicle:
			id = key
	if id == "" or vehicle.call("is_occupied"):
		var why := "Look at a vehicle to pack it" if id == "" else "Someone is riding it"
		if actor != null:
			actor.notice.emit(why)
		return why
	out_vehicles.erase(id)
	vehicle.queue_free()
	actor.notice.emit("Packed %s onto your watch" % ItemDB.item_name(id))
	return ""
