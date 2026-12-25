extends Node3D
## Greybox Ashfront: one open battlefield, about 600 metres across.
##
## Rolling scorched ground, cratered by shelling and cut by trench lines, with
## five landmarks spread over it: a ruined foundry in the middle and four
## sites around it. Each landmark is a strongpoint with a depot and loot. Two
## armies start with two sites each, garrisoned, and muster their
## reinforcements on opposite sides of the rim; the foundry between them is
## nobody's. Between them lie the wrecks of war machines, which are the cover.
## Players drop in around the rim and ride or fly inward.
##
## The layout uses a fixed seed, so the map is the same every time while loot
## and spawns vary. The rest of the game relies only on the map contract in
## WorldDef. The ground, its collision and the navigation mesh are worked out
## once per run of the game and shared by every copy of the map.

const LAYOUT_SEED := 1337
## Blocks this tall or taller have a top corner shot off (`_notch_for`).
const NOTCH_FROM := 10.0
## Where the buildings' Blender models are (`tools/blender/build_buildings.py`,
## sized from `building_models`). A building whose model is missing keeps
## its plain dressed box.
const BUILDINGS := "res://assets/buildings/ashfront/"
## The Works' chimney stacks, all alike, as `building_models` lists them.
const STACK_MODEL := {"kind": "stack", "file": "stack_22x140", "width": 2.2, "height": 14.0}
## The Works' catwalks, gantries, stairs and crane (`_works_steel`).
const STEEL_MODEL := "works_steel"
## The stacks' and the steel's shade, as a building's (`_building_looks`).
const STACK_LOOK := {"tint": Color(0.45, 0.4, 0.38), "kind": "concrete", "works": false, "center": Vector3.ZERO}
## Metres between ground samples, and how many there are along each edge.
const CELL := 2.0
const SIDE := 321
## Beyond this distance from the middle the ground climbs into the rim.
const FIELD := 276.0
const RIM_HEIGHT := 46.0
## Players drop in on a ring this far out.
const SPAWN_RING := 248.0
const PLAYER_SPAWNS := 12
const HEIGHTS := [3.0, 6.0, 6.0, 10.0, 16.0]
const RAMP_LENGTH := 8.0
const RAMP_ANGLE_DEG := 15.0
const CRATERS := 80

## The battle this field remembers. Everything on it is placed from this
## story, not dropped at random: each army's supply roads, where each push
## was stopped, and where the giants fell.
##
## Supply roads, from each army's muster through the sites it holds and on
## toward the Forge.
const ROADS := [
	[Vector2(-212, 4), Vector2(-185, -50), Vector2(-150, -118)],
	[Vector2(-212, 4), Vector2(-190, 70), Vector2(-142, 136)],
	[Vector2(-212, 4), Vector2(-140, 8), Vector2(-60, 2)],
	[Vector2(212, -4), Vector2(190, -55), Vector2(158, -106)],
	[Vector2(212, -4), Vector2(185, 60), Vector2(134, 132)],
	[Vector2(212, -4), Vector2(140, -8), Vector2(60, -2)],
]
## Where the pushes died: wrecks of `kinds` (0 tank, 1 strider, 2 dropship)
## strung along the line from `from` to `to`, facing the way they were
## going, staggered `spread` metres either side.
const BATTLES := [
	# The Tide's last push: a tank column down the east road, stopped short
	# of the core.
	{"from": Vector2(118, -4), "to": Vector2(66, 2), "count": 9, "kinds": [0, 0, 0, 1], "spread": 9.0, "big": 1.3},
	# The Legion's air assault: dropships shot down coming in from the west,
	# their furrows all pointing at the Forge.
	{"from": Vector2(-165, -28), "to": Vector2(-82, -10), "count": 6, "kinds": [2], "spread": 14.0, "big": 1.6},
	# The Tide's striders broke on the Breach's line.
	{"from": Vector2(-76, 150), "to": Vector2(-98, 118), "count": 4, "kinds": [1], "spread": 8.0, "big": 1.4},
	# Tide tanks caught on the slope up to Signal Hill.
	{"from": Vector2(-88, -128), "to": Vector2(-112, -102), "count": 4, "kinds": [0], "spread": 7.0, "big": 1.2},
	# A Legion push on Rustfall, stopped in the open.
	{"from": Vector2(70, -132), "to": Vector2(112, -118), "count": 4, "kinds": [0, 2], "spread": 8.0, "big": 1.3},
	# A Legion convoy ambushed on the road to the Breach.
	{"from": Vector2(-198, 40), "to": Vector2(-186, 82), "count": 3, "kinds": [0], "spread": 5.0, "big": 1.0},
	# A Tide convoy hit on the road to Carrier Grave.
	{"from": Vector2(196, 30), "to": Vector2(180, 72), "count": 3, "kinds": [0], "spread": 5.0, "big": 1.0},
]
## The fallen titans: one guarding each lane into the core, the fifth on the
## Breach's flank. Each fell facing the Forge.
const TITAN_SPOTS := [Vector2(-104, -46), Vector2(30, -118), Vector2(110, 56), Vector2(-24, 112), Vector2(-62, 160)]
## Cover hops along every way in from the rim: a lot this far out on each
## drop point's spoke, swung a little to one side and the other.
const HOPS := [232.0, 180.0, 128.0, 82.0]
## The roads are for driving: nothing solid stands within this of a road's
## middle, the ground under them is graded (craters filled, trenches bridged)
## and the tank traps leave them a gap. A rover is 2 m wide.
const ROAD_CLEAR := 6.0
## `_stands_near`: the squares it keeps what is solid in, and the most room
## anyone asks for.
const SOLID_SQUARE := 16.0
const SOLID_ROOM := 6.0
## The road from each muster to the middle starts straight: the first stretch
## past the camp is a runway, long enough for a jet to reach take-off speed
## (about 30 m) with room to spare, lit along its edges.
const RUNWAY_FROM := 16.0
const RUNWAY := 60.0
## Jump ramps sit on the shoulder of the flank roads (these indices into
## `ROADS`), pointing along them, so a bike at speed swerves onto one.
const RAMP_ROADS := [0, 1, 3, 4]
## Each army's motor pool: parked bikes beside its runway.
const MOTOR_POOL := 3
## How long an emptied strongpoint's vehicle spot waits for a new one.
const SITE_VEHICLE_RESPAWN := 600.0
## The Works: a ruined factory district in the middle ring, south of the
## Forge, between the two southern drop points. One street runs north from
## its mouth straight at the Forge, lined with halls; catwalks along the
## halls' street faces and gantries across the street make a second storey
## over it, and the roofs are left to the flight rigs. Close quarters to set
## against the open field: a jetpack or boots own it, wings are no use in it.
## Laid along the z axis, so every hall is square to the map.
const WORKS_FROM := 198.0
const WORKS_TO := 104.0
## Half the street's width: a rover and a bike pass, with the catwalks over
## their outer edges.
const WORKS_STREET := 9.0
## How far the district's ground is graded, either side of the street.
const WORKS_REACH := 24.0
## The halls: which side of the street (1 east, -1 west), the z of their
## outer and inner ends, depth back from the street, height, the roof
## ("flat", or "saw" for a sawtooth's tilted teeth), and whether the hall is
## an open-fronted shed (walls and a roof, open to the street, with a floor
## under cover to fight across) instead of a solid block. One alley on each
## side, staggered so no line runs clean across, and a cross street through
## the middle make a crossroads to flank through.
const WORKS_HALLS := [
	{"side": 1.0, "from": 198.0, "to": 180.0, "depth": 13.0, "height": 12.0, "roof": "saw"},
	{"side": 1.0, "from": 174.0, "to": 160.0, "depth": 12.0, "height": 10.0, "roof": "flat", "stacks": 1},
	{"side": 1.0, "from": 150.0, "to": 124.0, "depth": 13.0, "height": 16.0, "roof": "flat", "roof_cache": true, "stacks": 2},
	{"side": 1.0, "from": 124.0, "to": 106.0, "depth": 12.0, "height": 10.0, "roof": "flat", "shed": true},
	{"side": -1.0, "from": 196.0, "to": 176.0, "depth": 12.0, "height": 9.0, "roof": "flat", "shed": true},
	{"side": -1.0, "from": 176.0, "to": 160.0, "depth": 14.0, "height": 14.0, "roof": "saw"},
	{"side": -1.0, "from": 150.0, "to": 132.0, "depth": 13.0, "height": 12.0, "roof": "flat", "roof_cache": true},
	{"side": -1.0, "from": 126.0, "to": 108.0, "depth": 13.0, "height": 10.0, "roof": "saw"},
]
## The cross street, between these z.
const WORKS_CROSS := Vector2(150.0, 160.0)
## The second storey: catwalks this high along both sides' hall fronts
## (bridging the alleys and the cross street), a gantry across the street at
## each of these z, and a stair up out of each side's alley (side, z).
const WORKS_DECK := 6.0
const WORKS_GANTRIES := [188.0, 155.0, 116.0]
const WORKS_STAIRS := [Vector2(1.0, 177.0), Vector2(-1.0, 129.0)]
const WORKS_WALK := 2.0
const FIELD_PATROLS := 8
## Risk zones (DESIGN.md section 2): the core is the molten Foundry, the
## middle reaches past the four landmarks, the outer ring is the rest.
const CORE_RADIUS := 52.0
## The war intensity the Foundry waits on before the armies send their
## elites at it (`Strongpoint.hot_at`).
const FOUNDRY_HOT := 0.5
const MIDDLE_RADIUS := 225.0
## Gate outposts: safe bubbles on four of the rim's drop points, where
## players arrive. Each is a walled yard open toward the middle of the map.
const OUTPOSTS := [
	{"spawn": 2, "name": "Cinder Gate"},
	{"spawn": 5, "name": "Ember Gate"},
	{"spawn": 8, "name": "Slag Gate"},
	{"spawn": 11, "name": "Ash Gate"},
]
const OUTPOST_RADIUS := 13.0
## Where an outpost's two army recruiters stand: this far to each side of
## the yard's middle, and this far toward its back.
const POST_SIDE := 8.0
const POST_BACK := 3.0

## The landmarks: name, where, how wide, and how far the site is lifted above
## the ground around it.
const SITES := [
	{"name": "The Foundry", "at": Vector2(0, 0), "radius": 40.0, "lift": 0.0, "kind": "foundry", "army": ""},
	{"name": "Signal Hill", "at": Vector2(-150, -118), "radius": 28.0, "lift": 11.0, "kind": "hill", "army": "legion"},
	{"name": "Rustfall", "at": Vector2(158, -106), "radius": 32.0, "lift": 0.0, "kind": "graveyard", "army": "tide"},
	{"name": "The Breach", "at": Vector2(-142, 136), "radius": 32.0, "lift": 0.0, "kind": "breach", "army": "legion"},
	{"name": "Carrier Grave", "at": Vector2(134, 132), "radius": 34.0, "lift": 0.0, "kind": "carrier", "army": "tide"},
]
## The armies: what a site they hold shows as its holder, and where on the
## rim their reinforcements muster. The Legion has the west, the Tide the east.
const ARMIES := {
	"legion": {"holder_name": "the Legion", "muster": Vector2(-212, 4)},
	"tide": {"holder_name": "the Tide", "muster": Vector2(212, -4)},
}
const MUSTER_SPOTS := 6

## The Forge's tiers from the ground up: width and height of each block. The
## top is far over every flight rig's ceiling, so its upper tiers are only
## ever seen, never stood on.
const FORGE_AT := Vector2(2, -2)
const FORGE_TIERS := [Vector2(14.0, 10.0), Vector2(10.0, 14.0), Vector2(7.0, 22.0), Vector2(4.5, 18.0), Vector2(2.0, 16.0)]
## The four towers on the plinth's corners: width and height.
const FORGE_TOWER := Vector2(3.0, 34.0)
## The furnace mouth in each face of the plinth: width, and how far up from
## the plinth's sunk foot its opening in the cladding goes.
const FORGE_MOUTH := Vector2(2.8, 6.0)
## The Forge's model (ChatGPT's, `astra-pilot` in the project folder): its
## file under `BUILDINGS`, standing on the Forge's foot, and where each of
## its authored levels of detail takes over (`Look.authored_lods`).
const FORGE_MODEL := "forge"
const FORGE_LOD_SWITCH := [90.0, 260.0]
## The sloped armour at the foot of tiers 1 and 2, stepped into boxes as
## the model's collision guides give them: on one face, [out from the
## middle, height of the box's middle, along the face either side], and the
## box's size [out, up, along]. Each face has the same, turned a quarter.
const FORGE_BUTTRESSES := [
	[5.831, 10.75, 1.42, 1.662, 1.5, 1.04],
	[5.594, 12.25, 1.42, 1.188, 1.5, 1.04],
	[5.356, 13.75, 1.42, 0.713, 1.5, 1.04],
	[5.119, 15.25, 1.42, 0.238, 1.5, 1.04],
	[4.092, 25.0, 2.23, 1.183, 2.0, 1.49],
	[3.855, 27.0, 2.23, 0.71, 2.0, 1.49],
	[3.618, 29.0, 2.23, 0.237, 2.0, 1.49],
]
## The supply piles' kit models and the box each stands in (m, its foot at
## the bottom): long sides along the pile.
const CLUTTER := {
	"Prop_Crate_Large": Vector3(3.46, 1.5, 1.5),
	"Prop_Crate_Tarp_Large": Vector3(3.22, 1.56, 1.72),
	"Prop_Crate_Tarp": Vector3(1.72, 1.56, 1.72),
	"Prop_Crate": Vector3(1.56, 1.5, 1.5),
	"Prop_Barrel1": Vector3(0.72, 1.11, 0.64),
}
## Scanned pieces standing about the field (`_add_scrap`, drawn by
## `ScanProps`): each one's size in metres as scanned, which its collision
## box takes (a burnt tree keeps only its trunk solid).
const SCRAP := {
	"scrap_generator": Vector3(0.99, 1.0, 0.88),
	"scrap_fuel_tank": Vector3(2.67, 1.89, 1.46),
	"scrap_drum": Vector3(0.68, 1.39, 0.59),
	"barrel_a": Vector3(0.62, 0.88, 0.66),
	"barrel_b": Vector3(0.58, 0.88, 0.6),
	"ruin_pipe": Vector3(1.72, 0.51, 0.52),
	"ruin_beam_a": Vector3(0.63, 0.62, 0.35),
	"ruin_beam_b": Vector3(0.67, 0.72, 0.41),
	"ruin_frame": Vector3(1.4, 1.04, 0.42),
	"ruin_wall_a": Vector3(2.06, 0.95, 0.27),
	"ruin_wall_b": Vector3(2.44, 0.95, 1.38),
	"cover_sandbag_b": Vector3(2.5, 1.52, 0.54),
	"cover_sheet_b": Vector3(3.26, 1.0, 0.13),
	"tree_burnt_a": Vector3(0.66, 1.55, 0.4),
	"tree_burnt_b": Vector3(0.14, 0.88, 0.14),
	"tree_burnt_c": Vector3(0.25, 1.02, 0.2),
}
## What a heap is made of: one big piece and a few small ones round it.
const SCRAP_HEAPS := [
	[["scrap_fuel_tank", "scrap_generator", "ruin_wall_b"], ["barrel_a", "barrel_b", "scrap_drum", "scrap_generator"]],
	[["ruin_wall_b", "ruin_wall_a", "ruin_frame", "cover_sheet_b", "cover_sandbag_b"], ["ruin_beam_a", "ruin_beam_b", "ruin_pipe"]],
	[["tree_burnt_a"], ["tree_burnt_b", "tree_burnt_c", "tree_burnt_a"]],
]
## Places tried for a heap, and how far apart heaps stand.
const SCRAP_TRIES := 60
const SCRAP_APART := 22.0
## Litter's size across, so each scan lies at its real size.
const LITTER_SIZE := {"ammo": 0.375, "box": 0.35, "crate": 0.3, "crate_long": 2.17, "wheel": 0.65, "tank": 0.77}
## How high a gate's beam stands over the lower of its posts' feet.
const BEAM_UP := 6.1
## The drifted ash, as it lies on ledges, roofs and wreckage: the ground's own
## (`PlanetTypes.ashland`).
const ASH := Color(0.4, 0.37, 0.33)
## The same ash lying flat on a roof: set paler, since a roof takes only the
## low sun and none of the ground's own lift.
const ROOF_ASH := Color(0.54, 0.5, 0.44)
## The colour the scans are worn in, dulled by the ash.
const SCAN_TINT := Color(0.78, 0.74, 0.72)
## A dropship wreck's engine, before its `big`.
const WRECK_ENGINE := Vector3(1.3, 1.3, 2.6)
## The old front: which trench lines face across no man's land, so sandbags
## go on their lips and tank traps out in front of them.
const FRONT_LINES := [0, 1, 3, 4, 5]
## The trench lines, each a run of points on the field.
const TRENCHES := [
	# The Breach: two lines facing the middle, and a communication trench.
	[Vector2(-180, 96), Vector2(-132, 92), Vector2(-96, 110), Vector2(-88, 150)],
	[Vector2(-196, 82), Vector2(-150, 70), Vector2(-104, 78)],
	[Vector2(-132, 92), Vector2(-126, 118)],
	# The old front across the middle of the field.
	[Vector2(-70, -64), Vector2(-20, -78), Vector2(34, -70), Vector2(84, -86)],
	[Vector2(-84, 62), Vector2(-30, 74), Vector2(26, 66), Vector2(70, 80)],
	[Vector2(96, -30), Vector2(110, 20), Vector2(100, 62)],
]
## Approach cover (Caleb's pick "Cover to close the gap", 2 Dec): a blade
## must be able to close on a group of shooters, so the open field is
## broken up until no spot off the roads and sites is more than
## `APPROACH_GAP` metres from something that hides a crouching body. First
## saps, short zigzag trenches dug from the outer field toward the middle
## (`SAPS` of them, `_plan_saps`, own seed, `_saps`), then, once everything
## else stands, tank wrecks and barricades dropped into whatever open ground is
## still left, the widest first (`_add_approach_cover`, own seed, at most
## `APPROACH_MAX`). The first `SMOKE_SCREENS` of those wrecks burn oil and
## keep a bank of smoke standing that hides people from bots and from eyes
## ("smoke_screen" markers, `Smoke.add_standing`). Long sightlines stay: a
## piece is a few metres across and they stand `APPROACH_GAP` apart or more.
const APPROACH_GAP := 15.0
const APPROACH_MAX := 150
const APPROACH_GRID := 4.0
const SAPS := 12
## A sap: this many legs of this length, swinging this far either side of
## the line in, starting this far out and dug where it is clear.
const SAP_LEGS := 6
const SAP_LEG := Vector2(16.0, 22.0)
const SAP_SWING := 0.5
const SAP_FROM := Vector2(222.0, 234.0)
const SMOKE_SCREENS := 8
## A smoke screen: how wide and tall the bank stands, and how far apart two
## screens keep.
const SCREEN_RADIUS := 6.0
const SCREEN_HEIGHT := 7.0
const SCREEN_APART := 60.0
## The air rising off a burning wreck (`RisingAir`), to a jetpack's own
## ceiling and no higher. It leans with the wreck's smoke (`_smoke`: the
## same drift, measured), so the smoke is the sign of it; `AIR_APART` is how
## far apart two rising fires stand at least.
const FIRE_AIR := {"radius": 11.0, "rise": 6.5, "top": 40.0}
const FIRE_AIR_LEAN := Vector2(0.4, 0.15)
const FIRE_AIR_BEND := Vector2(0.0165, 0.0065)
const AIR_APART := 45.0
const TITAN_CLEAR := 28.0
## Skirmish lines (the enemy AI pass, step 4): each army keeps soldiers in
## the front's trenches on its own half of the field, this far apart along
## a line, on a "line_post" marker. A line well inside an army's half is
## its own; the old front across the middle is split down the centre.
const LINE_POST_EVERY := 14.0
const LINE_POST_MIDDLE := 12.0
const SANDBAG_EVERY := 15.0
const TRAP_OFFSET := 13.0
const TRAP_EVERY := 6.5
## How far the Forge's beacon is drawn: the whole map and past it.
const FAR_SIGHT := 2000.0
## How far the player's view draws here (the map's "view_far" meta): the
## skyline on the far side of the field from anywhere in it.
const VIEW_FAR := 1400.0
## The Colossus and the capital ship past the rim (view only).
const GameSettings := preload("res://core/settings/game_settings.gd")
const GIANTS := preload("res://worlds/ashfront/giants.gd")
const SKYFIRE := preload("res://worlds/ashfront/skyfire.gd")
const BATTLE := preload("res://worlds/ashfront/battle.gd")
const SUNSHAFTS := preload("res://worlds/ashfront/sunshafts.gd")
const DOOM := preload("res://worlds/ashfront/doom.gd")
const LOWSKY := preload("res://worlds/ashfront/lowsky.gd")
const HORDE := preload("res://worlds/ashfront/horde.gd")
const FLARES := preload("res://worlds/ashfront/flares.gd")
const BARRAGE := preload("res://worlds/ashfront/barrage.gd")
const RIM_FORT := preload("res://worlds/ashfront/rim_fort.gd")
const BURIED := preload("res://worlds/ashfront/buried.gd")
const LIGHTS := preload("res://worlds/ashfront/lights.gd")
const KIT_DRESS := preload("res://worlds/ashfront/kit_dress.gd")
## The burning horizon: a ring of fire-glow this far out, behind the
## skyline, glowing this much when quiet and in all-out war.
const GLOW_RING := 560.0
## The thick air kept round the camera (`Look.weather` "flakes" and
## "sparks"): half its width and its height (m).
const NEAR_AIR := Vector2(14.0, 10.0)
const GLOW_STRENGTH := Vector2(0.35, 0.75)
## An ember's width and length (m) and its light (`_streak`).
const EMBER_STREAK := Vector2(0.02, 0.1)
const EMBER_COLOR := Color(2.4, 0.62, 0.1)
## The Ashland's land past the rim (DESIGN.md "Planet kit"): its rise and
## ridges near the map, kept under the skyline's floor.
const FAR_RIM := 26.0
const FAR_RIDGES := 10.0
## The battle shelves (Caleb's call: the scenery army fights only where no
## one can go): past the rim on three sides the far land climbs in broad
## steps, high enough to be seen over the rim from the field, and the
## scenery army fights on their flats. Each shelf faces the field along one
## of the map's sides ("out", a unit axis) and runs along it between two
## "lateral" coordinates (along `Vector2(-out.y, out.x)`), clear of the
## skyline's set pieces. `SHELF_STEPS` are the steps by distance out from
## the middle along "out": [the rise's foot, its top, the flat's height];
## each flat runs on to the next rise's foot (the last to `SHELF_END`).
## `SHELF_EDGE` softens a shelf's ends into the land round it.
const SHELVES := [
	{"out": Vector2(1, 0), "lateral": Vector2(80, 270)},
	{"out": Vector2(-1, 0), "lateral": Vector2(-260, -60)},
	{"out": Vector2(0, -1), "lateral": Vector2(60, 250)},
]
const SHELF_STEPS := [Vector3(330, 352, 62), Vector3(402, 426, 79), Vector3(478, 502, 97)]
const SHELF_END := 570.0
const SHELF_EDGE := 34.0
## The planet's rocks stand this far past the field's edge, or further.
const PROPS_PAST_FIELD := 12.0
## Flashes on the horizon a second: when quiet, and in all-out war.
const FLASH_RATE := Vector2(0.25, 3.0)
const FLASH_TIME := 0.45
## Molten cracks running in to the core.
const CRACKS := 5
## What a cover lot is built from: concrete jersey barriers, sandbag walls and
## steel plates. `size` is length, height and depth.
const COVER_PIECES := [
	{"kind": "jersey", "size": Vector3(3.0, 1.1, 0.7)},
	{"kind": "sandbag", "size": Vector3(3.0, 1.0, 0.9)},
	{"kind": "plate", "size": Vector3(2.2, 1.6, 0.25)},
]

## Kept from the first map built in this run: { navmesh }.
static var _shared := {}
## The ground may be worked out on another thread ahead of a visit
## (`prepare_shared`); whoever comes second waits for the first.
static var _ground_lock := Mutex.new()
## The shared ground, { heights, collision, tiles, far_land }, kept apart
## from `_shared` so only this is ever touched from two threads, and only
## under the lock.
static var _ground_shared := {}

var nav_region: NavigationRegion3D
var terrain: Terrain
var _rng := RandomNumberGenerator.new()
## Dressing has its own generator so art never shifts the gameplay layout.
var _art_rng := RandomNumberGenerator.new()
## The far war's flashes have theirs, so a decoration still being built a
## slice at a time (`Look.dressing`) comes out the same.
var _flash_rng := RandomNumberGenerator.new()
## Kit trim keys swapped for their rusted set, for a rusty box.
const RUSTED := {"t1": "t1_rust", "t2": "t2_rust", "t3": "t3_rust"}
## The crashed carrier's hull, fin and wing boxes (`_boxes_since`), for the
## dressing to plate.
var _carrier_boxes := []
## Supply pile pieces, [kit model, transform at its foot], for the dressing.
var _clutter := []
## The scanned scrap standing about the field: [name, Transform3D].
var _scrap := []
## The relay mast on Signal Hill, drawn as a lattice tower by the dressing.
var _mast: StaticBody3D
## Every length of wall `_add_wall` built, for the dressing to plate.
var _walls: Array[StaticBody3D] = []
## The gate outposts' yard walls, and their gates' posts and beams, drawn by
## `_dress_outposts` over their boxes.
var _yard_walls: Array[StaticBody3D] = []
var _yard_boxes: Array[StaticBody3D] = []
var _noise := FastNoiseLite.new()
## Flat ground: { at: Vector2, radius, height }.
var _pads: Array[Dictionary] = []
var _craters: Array[Dictionary] = []
## Trench lines as pairs of points.
var _trenches: Array[PackedVector2Array] = []
## The approach saps (`_plan_saps`): dug like the trenches, kept apart from
## them so nothing placed with the layout's own numbers moves.
var _saps: Array[PackedVector2Array] = []
## The smoke screens standing on the field: [foot, radius] each.
var _screens: Array = []
## Every building's footprint middle on the ground ("center"), its size and
## what it is. One with a "model" (what `building_models` lists for Blender)
## keeps its solid box in "body" and is drawn by that model when dressed.
var _buildings: Array[Dictionary] = []
## The Works' chimney stacks: [box, model entry] each.
var _stacks: Array = []
## The Works' catwalks, gantries, stairs and crane: their solid boxes, drawn
## together by one model (`_works_steel`).
var _steel: Array[StaticBody3D] = []
var _wrecks: Array[Dictionary] = []
var _cover_spots: Array[Vector3] = []
## Barricade pieces (jersey barriers, sandbag walls, plates, tank traps): the
## dressing draws each one by its "cover" meta over its plain collision box.
var _cover_pieces: Array[StaticBody3D] = []
## Everything solid standing on the ground: { at: Vector2, reach }.
var _solids: Array[Dictionary] = []
## Which of them come within `SOLID_ROOM` of each square of the field, so
## `_stands_near` looks at a few and not at all of over a thousand.
var _solids_in := {}
## Every marker placed (`_add_marker`).
var _markers: Array[Marker3D] = []
## Both ends of each runway kept clear of cracks (`_crack_blocked`).
var _runways: Array[Array] = []
var _weather: Node3D
var _ash: GPUParticles3D
## The thick air at the camera ("flakes" and "sparks", `NEAR_AIR`).
var _near_air: Array[GPUParticles3D] = []
var _beacon: MeshInstance3D
## The Forge's tier and tower boxes: drawn while it has no model, then
## only its shadow.
var _forge_bodies: Array[StaticBody3D] = []
var _beacon_light: OmniLight3D
## The war seen from far off: flashes past the rim, more as it heats up, and
## searchlights sweeping from the Forge. View only, timed by `_art_rng`.
var _flashes: Array[MeshInstance3D] = []
var _flash_left: Array[float] = []
var _searchlights: Array[Node3D] = []
## The lamps' and fires' glow and beams, gathered as they are dressed.
var _lights := LIGHTS.new()
var _horizon_glow: ShaderMaterial
## The far land past the rim, shelves and all (`_far_ground`).
var _land: PlanetTerrain
## The distant war heard (view only; null where `Look` is off).
var _soundscape: Soundscape

## The planet the map stands on (`WorldDef.planet_type`), set before it
## enters the tree; a map made on its own (as the checks do) takes the
## Ashland.
var planet: PlanetType
@onready var WALL := Look.surface("concrete", {"tint": Color(0.45, 0.4, 0.38), "grime": 0.8, "scale": 0.12})
@onready var COVER_METAL := Look.surface("metal", {"tint": Color(0.7, 0.42, 0.28), "scale": 0.45})
@onready var WORKS_METAL := Look.surface("metal", {"tint": Color(0.52, 0.48, 0.45), "grime": 0.8, "scale": 0.3})
@onready var COVER_CONCRETE := Look.surface("concrete", {"tint": Color(0.8, 0.74, 0.68), "grime": 0.9, "scale": 0.5})
@onready var HULL := Look.surface("metal", {"tint": Color(0.62, 0.58, 0.55), "grime": 0.8, "scale": 0.3})
@onready var HULL_RUST := Look.surface("metal", {"tint": Color(0.8, 0.45, 0.3), "grime": 0.9, "scale": 0.35})


func _ready() -> void:
	set_process(false)
	if planet == null:
		planet = PlanetTypes.get_type("ashland")
	_seed_layout()
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Geometry"
	add_child(nav_region)
	_plan()
	# A client arriving under the lane between worlds builds the field a
	# step a frame (`_pause`), counted as building (`Look.building`) so the
	# lane holds and `Raid._setup` waits for it: built in one go it was the
	# trip's one long frame (1.8 s on Caleb's PC). Every step runs in the
	# same order, so the layout's random numbers come out the same.
	_spread = Look.spread_dressing and get_parent() is Raid \
			and (get_parent() as Raid).mode == Raid.Mode.CLIENT
	if _spread:
		Look.building(self)
	for step: Callable in [_build_environment, _build_ground, _build_sites, _build_spawns, _build_works, _build_field, _build_field_kit,
			_mark_zones, _add_rising_air, _place_lore]:
		if not await _pause():
			return
		await step.call()
	if _spread:
		Look.built(self)
		_spread = false
	_art_rng.seed = LAYOUT_SEED
	_dress()
	set_meta("view_far", VIEW_FAR)
	if Look.enabled:
		await _build_scenery()
	set_process(Look.enabled)


## Everything round the field that is only seen: the soundscape, the
## giants, the sky and the war past the rim. Under the lane between worlds
## (`Look.spread_dressing`) each goes in on a frame with room for it
## (`Look.breathe`), counted as decoration so the lane holds until the last
## is in: all of them in one frame were a 750 ms frame under the lane on
## Caleb's PC. Built at once otherwise.
func _build_scenery() -> void:
	var art := Look.dressing(self)
	art.name = "SceneryBuild"
	_soundscape = Soundscape.new()
	_soundscape.name = "Soundscape"
	var giants: Node3D = GIANTS.new()
	giants.floor_y = RIM_HEIGHT - 8.0
	giants.soundscape = _soundscape
	giants.plume_maker = _plume
	var skyfire: Node3D = SKYFIRE.new()
	skyfire.floor_y = RIM_HEIGHT - 8.0
	skyfire.soundscape = _soundscape
	skyfire.giants = giants
	var shafts: Node3D = SUNSHAFTS.new()
	shafts.floor_y = RIM_HEIGHT - 8.0
	var doom: Node3D = DOOM.new()
	doom.floor_y = RIM_HEIGHT - 8.0
	doom.soundscape = _soundscape
	var battle := make_battle()
	var pieces: Array = [_soundscape, giants, skyfire, shafts, doom, battle, make_barrage(battle), make_horde(),
			make_rim_fort(), FLARES.new(), make_low_sky(battle)]
	for i in pieces.size():
		if not await Look.breathe(art):
			for rest in pieces.slice(i):
				(rest as Node).free()
			return
		add_child(pieces[i])
	Look.dressed(art)
	art.queue_free()


## The scenery army (view only): out on the battle shelves past the rim,
## where no one can go (`SHELVES`).
func make_battle() -> Node3D:
	var battle: Node3D = BATTLE.new()
	battle.field = SHELF_END + 60.0
	battle.shelves = SHELVES
	battle.flats = shelf_flats()
	battle.ground_at = scenery_height
	return battle


## The big guns' shells landing past the rim (view only, `barrage.gd`): on
## the battle shelves or the far land, never the field.
func make_barrage(battle: Node3D) -> Node3D:
	var barrage: Node3D = BARRAGE.new()
	barrage.shelves = SHELVES
	barrage.flats = shelf_flats()
	barrage.ground_at = scenery_height
	barrage.soundscape = _soundscape
	barrage.battle = battle
	return barrage


## The horde on the battle shelves (view only, `horde.gd`).
func make_horde() -> Node3D:
	var horde: Node3D = HORDE.new()
	horde.shelves = SHELVES
	horde.flats = shelf_flats()
	horde.ground_at = scenery_height
	return horde


## The fortress line on the rim (view only, `rim_fort.gd`): past the map's
## edge, broken down in front of each shelf so the far war shows through.
func make_rim_fort() -> Node3D:
	var fort: Node3D = RIM_FORT.new()
	fort.shelves = SHELVES
	fort.ground_at = scenery_height
	fort.smoke_maker = _smoke
	return fort


## The busy low sky (view only): gunships raking the scenery army, fighters
## going over and dropships coming down past the rim.
func make_low_sky(battle: Node3D) -> Node3D:
	var sky: Node3D = LOWSKY.new()
	sky.floor_y = RIM_HEIGHT - 8.0
	sky.field = FIELD
	sky.battle = battle
	sky.soundscape = _soundscape
	sky.plume_maker = _plume
	return sky


func _seed_layout() -> void:
	_rng.seed = LAYOUT_SEED
	_noise.seed = LAYOUT_SEED
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.006
	_noise.fractal_octaves = 3


## Whether this copy is built a step a frame (`_ready`).
var _spread := false


## Between two steps of a build spread over frames: carries on at once
## while the frame has room (`Look.breathe`). False if the map went.
func _pause() -> bool:
	if not _spread:
		return true
	return await Look.breathe(self)


## Works out the ground every copy of this map shares, on a map that is
## never added to the tree (`WorldDef.prepare_map`, off the main thread).
func prepare_shared() -> void:
	_ground_lock.lock()
	if not _ground_shared.has("heights"):
		_seed_layout()
		_plan()
		terrain = Terrain.new()
		terrain.cell = CELL
		terrain.side = SIDE
		_shape_ground()
		_share_ground()
		terrain.free()
		terrain = null
	_ground_lock.unlock()
	var grid := _gap_grid()
	_fixed_open(grid[0], grid[1])
	if not Look.enabled:
		return
	# The far land's mesh, half a second more of the way in.
	_ground_lock.lock()
	if not _ground_shared.has("far_land"):
		planet = PlanetTypes.get_type("ashland")
		_ground_shared["far_land"] = Planet.horizon_arrays(planet.horizon, _far_ground(), (SIDE - 1) * CELL * 0.5, 0.0, FarLand.peaks_kept)
	_ground_lock.unlock()


func bake_navigation() -> void:
	if not _shared.has("navmesh"):
		var navmesh := NavigationMesh.new()
		navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
		navmesh.geometry_collision_mask = Actor.LAYER_WORLD
		# Coarser than a street map needs: the ground is open and this keeps
		# the bake of a field this size to a moment.
		navmesh.cell_size = 0.5
		navmesh.cell_height = 0.25
		navmesh.agent_radius = 0.5
		navmesh.agent_height = 1.75
		navmesh.agent_max_climb = 0.5
		navmesh.agent_max_slope = 42.0
		nav_region.navigation_mesh = navmesh
		nav_region.bake_navigation_mesh(false)
		_shared["navmesh"] = navmesh
	nav_region.navigation_mesh = _shared["navmesh"]


## The height of the ground at a point on the map.
func ground_height(x: float, z: float) -> float:
	return terrain.height_at(x, z)


## The ground anywhere, the far land past the map's own included (view
## only: nothing out there collides). What the scenery army stands on.
func scenery_height(x: float, z: float) -> float:
	var half := terrain.extent() * 0.5 - CELL
	if maxf(absf(x), absf(z)) < half:
		return terrain.height_at(x, z)
	return _far_ground().height_at(x, z)


## The far land's height function (`FarLand`), made once.
func _far_ground() -> PlanetTerrain:
	if _land == null:
		var recipe := planet.terrain.duplicate()
		recipe["rim"] = FAR_RIM
		recipe["ridge_amp"] = FAR_RIDGES
		recipe["craters"] = 0
		_land = FarLand.new(recipe, LAYOUT_SEED)
	return _land


## The flats of the battle shelves the scenery army fights on: [from, to]
## distance out along a shelf's "out" (`SHELF_STEPS`), a little in from
## each edge.
static func shelf_flats() -> Array[Vector2]:
	var flats: Array[Vector2] = []
	for i in SHELF_STEPS.size():
		var step: Vector3 = SHELF_STEPS[i]
		var end := SHELF_END if i == SHELF_STEPS.size() - 1 else float((SHELF_STEPS[i + 1] as Vector3).x)
		flats.append(Vector2(step.y + 6.0, end - 6.0))
	return flats


## The far land with Ashfront's battle shelves stepped into it.
class FarLand extends PlanetTerrain:
	func height_at(x: float, z: float) -> float:
		var h := super.height_at(x, z)
		var shelf := FarLand.shelf(x, z)
		return lerpf(h, maxf(h, shelf.x), shelf.y)

	## A shelf's height at (x, z) and how much of it shows there (0 off every
	## shelf, 1 on one).
	static func shelf(x: float, z: float) -> Vector2:
		for entry: Dictionary in SHELVES:
			var out: Vector2 = entry["out"]
			var lateral: Vector2 = entry["lateral"]
			var p := Vector2(x, z)
			var d := p.dot(out)
			var l := p.dot(Vector2(-out.y, out.x))
			var w := smoothstep(lateral.x - SHELF_EDGE, lateral.x, l) * (1.0 - smoothstep(lateral.y, lateral.y + SHELF_EDGE, l))
			w *= smoothstep(SHELF_STEPS[0].x - 20.0, SHELF_STEPS[0].x, d)
			if w <= 0.0:
				continue
			var h := RIM_HEIGHT
			for step: Vector3 in SHELF_STEPS:
				h = lerpf(h, step.z, smoothstep(step.x, step.y, d))
			return Vector2(h, w)
		return Vector2.ZERO

	## The share of the far mountains raised at (x, z): none on a shelf.
	static func peaks_kept(x: float, z: float) -> float:
		return 1.0 - FarLand.shelf(x, z).y


func _process(delta: float) -> void:
	# The embers drift around whoever is looking, not over the whole field.
	var camera := get_viewport().get_camera_3d()
	if camera != null and is_instance_valid(_weather):
		_weather.global_position = Vector3(camera.global_position.x, camera.global_position.y + 6.0,
				camera.global_position.z)
	if camera != null and is_instance_valid(_ash):
		_ash.global_position = Vector3(camera.global_position.x, camera.global_position.y + 6.0,
				camera.global_position.z)
	for near: GPUParticles3D in _near_air:
		if camera != null:
			near.global_position = camera.global_position
		# As thick as the far war's share (the "Far battle scenery" row),
		# and thinned inside a storm, whose own ash takes over.
		near.amount_ratio = GameSettings.war_share() * (1.0 - Look.weather_cover * 0.7)
	_tick_distant_war(delta)
	# The beacon breathes, slowly, like a warning light.
	if is_instance_valid(_beacon_light):
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0021)
		_beacon_light.light_energy = 2.0 + 6.0 * pulse
		_beacon.scale = Vector3.ONE * (0.85 + 0.3 * pulse)


func _build_environment() -> void:
	# The Ashland (DESIGN.md "Planet kit"): smouldering even when it is
	# quiet, a rust-red sky over ash-grey smoke and a low, dull sun, so the
	# Forge, the cracks and the fires light the field; its storm mood is
	# the thick of an ash storm. The war mood is Ashfront's own.
	Planet.atmosphere(self, planet, {
		# All-out war: a blood-red and black sky, the horizon closing in and
		# the sun all but gone, but fog does not start inside 30 m and is
		# stays a veil when full, so a fight at 30–50 m stays readable and
		# the walls and the city still stand as dark shapes in a dark red
		# smoke (Caleb's playtest: solid by 120 m in a pale brown turned
		# them to flat glowing cutouts). Look.soften_storm enforces the
		# floor even if these numbers are pushed. The column of smoke is
		# overhead, not a wall at eye level.
		# The sky keeps some of its smoky red cloud (Caleb: the top half of
		# the screen went to dead black), the horizon still burning hottest.
		"sky_tint": Color(0.45, 0.24, 0.18),
		"sky_saturation": 0.5,
		"sky_energy": 0.6,
		"fog_color": Color(0.36, 0.12, 0.07),
		"fog_density": 0.8,
		"fog_depth_begin": 30.0,
		# As close as the quiet field's smoke, so the air never clears when
		# the war peaks.
		"fog_depth_end": 180.0,
		"fog_depth_curve": 0.75,
		"fog_height": 1.1,
		"fog_height_density": 0.12,
		"haze_height": 0.48,
		"sun_color": Color(0.95, 0.68, 0.55),
		"sun_energy": 1.35,
		# The shade filled a little cool and brighter, so a soldier out of
		# the firelight still reads against the red (Caleb: all-out war was
		# too dark to see in; his Helldivers night shots keep blue shadows
		# under warm fire).
		# Mostly this cool fill rather than the red sky's, so the shade is
		# a clear blue-violet against the orange fire (colour contrast, not
		# one red over everything).
		"ambient_color": Color(0.36, 0.38, 0.66),
		"ambient_energy": 2.1,
		"sky_fill": 0.25,
		"exposure": 1.55,
		"saturation": 0.82,
		# Less crush: at 1.22 everything out of the light went to black.
		"contrast": 1.12,
		"glow": 0.9,
	})
	if not await _pause():
		return
	Look.weather(self, "embers", 45.0)
	_weather = get_node_or_null("Weather")
	# And ash snowing down through it all the time, thick enough to see
	# against every dark wall (Caleb's "planet doom").
	if _weather != null:
		_weather.name = "Embers"
		_streak(_weather as GPUParticles3D)
		Look.weather(self, "ash", 45.0)
		_ash = get_node_or_null("Weather") as GPUParticles3D
		if _ash != null:
			# Fewer specks: a thick cloud of them washed the view out.
			_ash.amount = 1500
			_ash.name = "Ash"
		# And thick right at your face (Caleb's pick, "Thick air around
		# you"): big ash flakes fluttering down and sparks rising, kept in a
		# small box round the camera so they read up close.
		for kind: String in ["flakes", "sparks"]:
			Look.weather(self, kind, NEAR_AIR.x, NEAR_AIR.y)
			var near := get_node_or_null("Weather") as GPUParticles3D
			if near != null:
				near.name = "Near" + kind.capitalize()
				if kind == "sparks":
					_streak(near)
				_near_air.append(near)


## Embers as sparks on the wind: thin streaks lying along the way they fly,
## a deep orange. As round dots they burnt out to white and read as snow.
func _streak(embers: GPUParticles3D) -> void:
	embers.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var quad := embers.draw_pass_1 as QuadMesh
	quad.size = EMBER_STREAK
	(quad.material as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	(embers.process_material as ParticleProcessMaterial).color = EMBER_COLOR


# --- Layout ---------------------------------------------------------------------

## Decides where everything goes, in the flat, before there is any ground.
func _plan() -> void:
	for site: Dictionary in SITES:
		var at: Vector2 = site["at"]
		_pads.append({"at": at, "radius": site["radius"], "height": _rolling(at.x, at.y) + site["lift"]})
	for i in PLAYER_SPAWNS:
		var at := Vector2.from_angle(TAU * (i + 0.5) / PLAYER_SPAWNS) * SPAWN_RING
		_pads.append({"at": at, "radius": 9.0, "height": _rolling(at.x, at.y)})
	for army: String in ARMIES:
		var muster: Vector2 = ARMIES[army]["muster"]
		_pads.append({"at": muster, "radius": 13.0, "height": _rolling(muster.x, muster.y)})
	# Jump ramps need level ground.
	for ramp in _ramp_spots():
		var at: Vector2 = ramp["at"]
		_pads.append({"at": at, "radius": 10.0, "height": _rolling(at.x, at.y)})
	_trenches.clear()
	for line: Array in TRENCHES:
		_trenches.append(PackedVector2Array(line))
	for i in CRATERS:
		var radius := _rng.randf_range(6.0, 15.0)
		var at := _free_spot(radius, false)
		_craters.append({"at": at, "radius": radius, "depth": radius * _rng.randf_range(0.16, 0.26)})
	_plan_saps()


## The approach saps: one between every two drop points, zigzagging in
## from the outer field toward the middle, a leg at a time. A leg that
## would cross something (a pad, a road, the Works, a trench) is left
## undug and the sap goes on past it, so one line may be dug in pieces.
func _plan_saps() -> void:
	_saps.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 61
	for i in SAPS:
		var dir := Vector2.from_angle(TAU * float(i) / SAPS + rng.randf_range(-0.08, 0.08))
		var at := dir * rng.randf_range(SAP_FROM.x, SAP_FROM.y)
		var line := PackedVector2Array()
		for k in SAP_LEGS:
			var swing := SAP_SWING * (1.0 if (i + k) % 2 == 0 else -1.0) * rng.randf_range(0.7, 1.2)
			var next := at + (-dir).rotated(swing) * rng.randf_range(SAP_LEG.x, SAP_LEG.y)
			if _sap_clear(at) and _sap_clear(next) and _sap_clear(at.lerp(next, 0.5)):
				if line.is_empty():
					line.append(at)
				line.append(next)
			else:
				if line.size() >= 2:
					_saps.append(line)
				line = PackedVector2Array()
			at = next
		if line.size() >= 2:
			_saps.append(line)


func _sap_clear(at: Vector2) -> bool:
	# Well clear of the Works: its street runs out to a mouth a bike climbs.
	if maxf(absf(at.x), absf(at.y)) > FIELD - 24.0 or _in_works(at, 40.0):
		return false
	if _road_distance(at) < ROAD_CLEAR + 6.0:
		return false
	for pad in _pads:
		if at.distance_to(pad["at"]) < float(pad["radius"]) * 1.2 + 5.0:
			return false
	for line in _trenches:
		for k in line.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[k], line[k + 1])) < 10.0:
				return false
	return true


## A random point on the field that is clear of every pad (and, when
## `reserve` is true, becomes one itself so nothing else lands on it).
func _free_spot(radius: float, reserve := true, flat := false) -> Vector2:
	var at := Vector2.ZERO
	for attempt in 40:
		at = Vector2(_rng.randf_range(-FIELD + 20.0, FIELD - 20.0), _rng.randf_range(-FIELD + 20.0, FIELD - 20.0))
		var clear := true
		for pad in _pads:
			if at.distance_to(pad["at"]) < float(pad["radius"]) * 1.5 + radius:
				clear = false
				break
		if clear:
			break
	if reserve:
		_pads.append({"at": at, "radius": radius, "height": _rolling(at.x, at.y), "soft": not flat})
	return at


## The lie of the land before anything is dug or levelled.
func _rolling(x: float, z: float) -> float:
	return _noise.get_noise_2d(x, z) * 9.0


func _build_ground() -> void:
	terrain = Terrain.new()
	terrain.name = "Ground"
	terrain.cell = CELL
	terrain.side = SIDE
	_ground_lock.lock()
	if not _ground_shared.has("heights"):
		_shape_ground()
		_share_ground()
	var collision: PackedFloat32Array = _ground_shared["collision"]
	var tiles: Array = _ground_shared["tiles"]
	var solid: HeightMapShape3D = _ground_shared.get("solid")
	terrain.heights = _ground_shared["heights"]
	_ground_lock.unlock()
	nav_region.add_child(terrain)
	terrain.build_drawn(Planet.ground_material(planet), tiles)
	if not await _pause():
		return
	solid = terrain.build_solid(collision, solid)
	_ground_lock.lock()
	_ground_shared["solid"] = solid
	_ground_lock.unlock()
	if not await _pause():
		return
	# The rim is too steep to climb, and these stop anyone flying over it.
	var edge := terrain.extent() * 0.5 - 6.0
	for side: Vector3 in [Vector3(0, 0, -edge), Vector3(0, 0, edge), Vector3(-edge, 0, 0), Vector3(edge, 0, 0)]:
		var wall := StaticBody3D.new()
		wall.collision_layer = Actor.LAYER_WORLD
		wall.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = Vector3(edge * 2.0 + 2.0, 600.0, 2.0) if side.x == 0.0 else Vector3(2.0, 600.0, edge * 2.0 + 2.0)
		var col := CollisionShape3D.new()
		col.shape = shape
		wall.add_child(col)
		wall.position = side + Vector3(0, 250.0, 0)
		wall.add_to_group("map_edge")
		add_child(wall)


## Keeps the ground just shaped for every copy of this map (`_ground_shared`,
## its lock held).
func _share_ground() -> void:
	_ground_shared["collision"] = terrain.collision_data()
	_ground_shared["tiles"] = terrain.tile_arrays()
	_ground_shared["heights"] = terrain.heights


func _shape_ground() -> void:
	var heights := PackedFloat32Array()
	heights.resize(SIDE * SIDE)
	var half := (SIDE - 1) * CELL * 0.5
	for iz in SIDE:
		for ix in SIDE:
			var x := ix * CELL - half
			var z := iz * CELL - half
			var h := _rolling(x, z) + _noise.get_noise_2d(x * 6.0 + 400.0, z * 6.0) * 1.1
			var out := maxf(absf(x), absf(z))
			h += smoothstep(FIELD, half, out) * RIM_HEIGHT
			heights[iz * SIDE + ix] = h
	terrain.heights = heights
	for crater in _craters:
		_stamp(crater["at"], float(crater["radius"]) * 1.5, func(h: float, d: float) -> float:
			var r: float = crater["radius"]
			var t := d / r
			if t < 1.0:
				return h - float(crater["depth"]) * (1.0 - t * t)
			# The thrown-up lip.
			return h + float(crater["depth"]) * 0.25 * (1.0 - smoothstep(1.0, 1.5, t)))
	for line in _trenches + _saps:
		for i in line.size() - 1:
			_stamp_trench(line[i], line[i + 1])
	for road: Array in ROADS:
		for i in road.size() - 1:
			_stamp_road(road[i], road[i + 1])
	for pad in _pads:
		if pad.get("soft", false):
			continue
		var radius: float = pad["radius"]
		_stamp(pad["at"], radius * 1.9, func(h: float, d: float) -> float:
			return lerpf(float(pad["height"]), h, smoothstep(radius, radius * 1.9, d)))
	_grade_works()
	# Last, each road is eased along its length, so a climb (up Signal Hill,
	# off a levelled camp) is a long even grade a bike can take.
	for road: Array in ROADS:
		_ease_road(road)


## Runs `change(height, distance)` over every ground sample within `reach` of `at`.
func _stamp(at: Vector2, reach: float, change: Callable) -> void:
	var half := (SIDE - 1) * CELL * 0.5
	var x0 := maxi(int((at.x - reach + half) / CELL), 0)
	var x1 := mini(int((at.x + reach + half) / CELL) + 1, SIDE - 1)
	var z0 := maxi(int((at.y - reach + half) / CELL), 0)
	var z1 := mini(int((at.y + reach + half) / CELL) + 1, SIDE - 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var d := Vector2(ix * CELL - half, iz * CELL - half).distance_to(at)
			if d <= reach:
				terrain.heights[iz * SIDE + ix] = change.call(terrain.heights[iz * SIDE + ix], d)


## A trench between two points: deep enough to hide in, with sides a soldier
## can still walk up.
func _stamp_trench(a: Vector2, b: Vector2) -> void:
	var half := (SIDE - 1) * CELL * 0.5
	var reach := 6.0
	var x0 := maxi(int((minf(a.x, b.x) - reach + half) / CELL), 0)
	var x1 := mini(int((maxf(a.x, b.x) + reach + half) / CELL) + 1, SIDE - 1)
	var z0 := maxi(int((minf(a.y, b.y) - reach + half) / CELL), 0)
	var z1 := mini(int((maxf(a.y, b.y) + reach + half) / CELL) + 1, SIDE - 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var p := Vector2(ix * CELL - half, iz * CELL - half)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d < reach:
				var i := iz * SIDE + ix
				var dug := _rolling(p.x, p.y) - 1.9 * (1.0 - smoothstep(1.5, 4.5, d)) \
						+ 0.5 * smoothstep(4.5, 5.0, d) * (1.0 - smoothstep(5.0, 6.0, d))
				terrain.heights[i] = minf(terrain.heights[i], dug) if d < 4.5 else maxf(terrain.heights[i], dug)


## A road between two points: the lie of the land with the scars taken out
## (craters filled, trenches bridged), blended back into the field at its
## shoulders, so a rover can drive it end to end.
func _stamp_road(a: Vector2, b: Vector2) -> void:
	var half := (SIDE - 1) * CELL * 0.5
	var reach := ROAD_CLEAR + 3.0
	var x0 := maxi(int((minf(a.x, b.x) - reach + half) / CELL), 0)
	var x1 := mini(int((maxf(a.x, b.x) + reach + half) / CELL) + 1, SIDE - 1)
	var z0 := maxi(int((minf(a.y, b.y) - reach + half) / CELL), 0)
	var z1 := mini(int((maxf(a.y, b.y) + reach + half) / CELL) + 1, SIDE - 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var p := Vector2(ix * CELL - half, iz * CELL - half)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d < reach:
				var i := iz * SIDE + ix
				terrain.heights[i] = lerpf(_rolling(p.x, p.y), terrain.heights[i], smoothstep(ROAD_CLEAR - 1.5, reach, d))


## Smooths the ground along a road: its height profile is averaged over a
## stretch either way, so no pad's edge or rise is steeper than a bike can
## climb, and laid back down blended into the shoulders. Inside a site the
## site's own ground is left alone.
func _ease_road(road: Array) -> void:
	var points := PackedVector2Array()
	for i in road.size() - 1:
		var a: Vector2 = road[i]
		var b: Vector2 = road[i + 1]
		var steps := maxi(int(a.distance_to(b) / CELL), 1)
		for k in steps:
			points.append(a.lerp(b, float(k) / steps))
	points.append(road[road.size() - 1])
	var profile := PackedFloat32Array()
	for at in points:
		profile.append(terrain.height_at(at.x, at.y))
	for pass_index in 4:
		var eased := profile.duplicate()
		for i in profile.size():
			var total := 0.0
			var count := 0
			for j in range(maxi(i - 6, 0), mini(i + 7, profile.size())):
				total += profile[j]
				count += 1
			eased[i] = total / count
		profile = eased
	var half := (SIDE - 1) * CELL * 0.5
	var reach := ROAD_CLEAR + 3.0
	var best := {}
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		for iz in range(maxi(int((minf(a.y, b.y) - reach + half) / CELL), 0), mini(int((maxf(a.y, b.y) + reach + half) / CELL) + 1, SIDE - 1) + 1):
			for ix in range(maxi(int((minf(a.x, b.x) - reach + half) / CELL), 0), mini(int((maxf(a.x, b.x) + reach + half) / CELL) + 1, SIDE - 1) + 1):
				var p := Vector2(ix * CELL - half, iz * CELL - half)
				var near := Geometry2D.get_closest_point_to_segment(p, a, b)
				var d := p.distance_to(near)
				var cell := iz * SIDE + ix
				if d < reach and (not best.has(cell) or d < float(best[cell][0])):
					var along := clampf(a.distance_to(near) / maxf(a.distance_to(b), 0.001), 0.0, 1.0)
					best[cell] = [d, lerpf(profile[i], profile[i + 1], along)]
	for cell: int in best:
		var p := Vector2((cell % SIDE) * CELL - half, (cell / SIDE) * CELL - half)
		if _site_at(p, -10.0):
			continue
		var d: float = best[cell][0]
		terrain.heights[cell] = lerpf(float(best[cell][1]), terrain.heights[cell], smoothstep(ROAD_CLEAR - 1.5, reach, d))


## How far `at` is from the middle of the nearest road.
func _road_distance(at: Vector2) -> float:
	var best := INF
	for road: Array in ROADS:
		for i in road.size() - 1:
			best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, road[i], road[i + 1])))
	return best


## Where each jump ramp stands: on the shoulder of a flank road on its first
## straight out of the camp (well clear of a raised site's slope), on the
## side away from the middle, its high end pointing the way the road runs.
func _ramp_spots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for index: int in RAMP_ROADS:
		var road: Array = ROADS[index]
		var a: Vector2 = road[0]
		var b: Vector2 = road[1]
		var dir := (b - a).normalized()
		var mid := a.lerp(b, 0.62)
		var side := dir.orthogonal()
		if (mid + side).length() < mid.length():
			side = -side
		out.append({"at": mid + side * 7.0, "dir": dir, "side": side})
	return out


## The straight first stretch of the road from a muster to the middle.
func _runway(army: String) -> Dictionary:
	var muster: Vector2 = ARMIES[army]["muster"]
	for road: Array in ROADS:
		if road[0] == muster and (road[2] as Vector2).length() < 100.0:
			return {"from": road[0], "dir": ((road[1] as Vector2) - (road[0] as Vector2)).normalized()}
	return {"from": muster, "dir": -muster.normalized()}


func _ground(at: Vector2) -> Vector3:
	return terrain.on_ground(at.x, at.y)


# --- Landmarks --------------------------------------------------------------------

func _build_sites() -> void:
	for site: Dictionary in SITES:
		var at: Vector2 = site["at"]
		var radius: float = site["radius"]
		var centre := _ground(at)
		var marker := _add_marker("strongpoint", centre)
		marker.set_meta("name", site["name"])
		marker.set_meta("radius", radius)
		match site["kind"]:
			"foundry":
				# Both armies' elites fight for it, and only in a hot war.
				marker.set_meta("hot_at", FOUNDRY_HOT)
				# The army that wins the week's war starts the next one here.
				marker.set_meta("week_prize", true)
				_build_foundry(at)
				# The Forge stands on the middle: the point bots are sent to
				# hold is the open ground at its foot.
				marker.position = _open(at, 2.0)
			"hill":
				_build_hill(at)
			"graveyard":
				_build_graveyard(at)
			"breach":
				_build_breach(at)
			"carrier":
				_build_carrier(at)
		# The depot sits on the side facing the middle of the map, or north at the middle.
		var inward := -at.normalized() if at.length() > 1.0 else Vector2(0, -1)
		# Its terminal backs away from the site; at the middle, where there is no
		# away, it backs east, across the way in.
		_add_depot(_open(at + inward * (radius - 10.0), 6.0), inward if at.length() > 1.0 else Vector2(1, 0))
		# The army that starts here, its garrison, and a bike for whoever takes the place.
		var army: String = site["army"]
		if army != "":
			marker.set_meta("holder", army)
			marker.set_meta("holder_name", ARMIES[army]["holder_name"])
			for i in 4:
				var post := _add_marker("spawn_bot", _open(at + Vector2.from_angle(TAU * i / 4.0 + 0.6) * radius * 0.45))
				post.set_meta("faction", army)
		# Holding a site pays: its spot has the best odds of a rare vehicle.
		var bike := _add_marker("spawn_vehicle", _open(at - inward.orthogonal() * (radius - 6.0), 2.0))
		bike.rotation.y = atan2(-inward.x, -inward.y)
		bike.set_meta("loot_source", "vehicle_site")
		bike.set_meta("respawn", SITE_VEHICLE_RESPAWN)


## The middle of the map: the shells of a works, tall enough that the best
## loot sits on roofs only a flight rig reaches.
func _build_foundry(at: Vector2) -> void:
	var lots := [Vector2(-16, -12), Vector2(14, -16), Vector2(-18, 14), Vector2(16, 12), Vector2(0, 26)]
	for i in lots.size():
		var h: float = [16.0, 10.0, 10.0, 6.0, 6.0][i]
		_add_building(at + lots[i], Vector3(_rng.randf_range(8.0, 11.0), h, _rng.randf_range(8.0, 11.0)), true)
	# The Forge: the spire everything on the field points at, and a landmark
	# you can steer by from anywhere. Solid all the way up.
	_build_forge(at + FORGE_AT)
	# The stack it replaced drew one number; keep drawing it so the rest of
	# the layout stays where it was.
	_rng.randf()
	for offset: Vector2 in [Vector2(-4, 4), Vector2(18, -30), Vector2(28, -2), Vector2(-30, 0)]:
		_add_cover(_ground(at + offset))
		_add_marker("spawn_cache", _open(at + offset + Vector2(2.5, 1.5)))


func _build_forge(at: Vector2) -> void:
	var base := _ground(at)
	var dark := Look.surface("metal", {"tint": Color(0.5, 0.45, 0.42), "grime": 1.0, "scale": 0.12})
	var y := -1.0
	for tier: Vector2 in FORGE_TIERS:
		var height := tier.y + (1.0 if y < 0.0 else 0.0)
		_forge_bodies.append(_box(Vector3(tier.x, height, tier.x), base + Vector3(0, y + height * 0.5, 0), dark if y > 0.0 else WALL))
		y += height
	# A tower on each of the plinth's corners, flanking the keep.
	var corner := FORGE_TIERS[0].x * 0.5 - FORGE_TOWER.x * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_forge_bodies.append(_box(Vector3(FORGE_TOWER.x, FORGE_TOWER.y, FORGE_TOWER.x),
					base + Vector3(sx * corner, FORGE_TOWER.y * 0.5 - 1.0, sz * corner), dark))
			# The cap the dressing puts on it (`_dress_forge`).
			SolidProp.box(nav_region, Vector3(FORGE_TOWER.x + 0.8, 1.0, FORGE_TOWER.x + 0.8),
					Transform3D(Basis.IDENTITY, base + Vector3(sx * corner, FORGE_TOWER.y - 0.7, sz * corner)))
	# The beacon on the summit.
	SolidProp.box(nav_region, Vector3(2.2, 2.2, 2.2), Transform3D(Basis.IDENTITY, base + Vector3(0, y + 0.8, 0)))
	# The sloped armour the model wears at the foot of tiers 1 and 2, solid
	# on the server too, whether or not a client draws the model.
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		for b: Array in FORGE_BUTTRESSES:
			for along: float in [-1.0, 1.0]:
				var size := Vector3(b[3], b[4], b[5]) if k % 2 == 0 else Vector3(b[5], b[4], b[3])
				SolidProp.box(nav_region, size,
						Transform3D(Basis.IDENTITY, base + turn * Vector3(b[0], b[1], along * b[2])))
	_buildings.append({"center": base, "size": Vector3(FORGE_TIERS[0].x, y, FORGE_TIERS[0].x), "landmark": true})


## A hill with a relay station on top. Whoever holds it sees half the field.
func _build_hill(at: Vector2) -> void:
	_add_building(at + Vector2(-6, -4), Vector3(8.0, 4.0, 6.0), true)
	_add_building(at + Vector2(8, 6), Vector3(5.0, 3.0, 5.0), false)
	# The mast: a plain box to stand against, drawn as a lattice tower.
	_add_building(at + Vector2(7, -9), Vector3(1.6, 26.0, 1.6), false)
	_mast = nav_region.get_child(nav_region.get_child_count() - 1)
	for i in 5:
		var spot := at + Vector2.from_angle(TAU * i / 5.0 + 0.3) * 19.0
		_add_wall(_ground(spot), Vector3(6.0, 1.3, 1.0), -Vector2.from_angle(TAU * i / 5.0 + 0.3).angle() + PI * 0.5)
	_add_marker("spawn_cache", _open(at + Vector2(-1, 5)))
	_add_marker("spawn_cache", _open(at + Vector2(12, -2)))


## Where a column of war machines was caught in the open.
func _build_graveyard(at: Vector2) -> void:
	for i in 7:
		var spot := at + Vector2.from_angle(TAU * i / 7.0 + 0.2) * _rng.randf_range(8.0, 26.0)
		_add_wreck(spot, i % 3, _rng.randf_range(0.0, TAU), 1.0 + 0.5 * float(i == 0))
	_add_marker("spawn_cache", _open(at + Vector2(3, 2)))
	_add_marker("spawn_cache", _open(at + Vector2(-14, 10)))
	_add_marker("spawn_cache", _open(at + Vector2(12, -16)))


## A fortified line with a hole blown through it.
func _build_breach(at: Vector2) -> void:
	for i in 7:
		if i == 3:
			continue
		var spot := at + Vector2((i - 3) * 9.0, -22.0 + absf(i - 3) * 2.0)
		_add_wall(_ground(spot), Vector3(8.0, 4.5, 1.6), 0.0)
	_add_building(at + Vector2(-14, 2), Vector3(7.0, 3.0, 6.0), true)
	_add_building(at + Vector2(15, 6), Vector3(6.0, 6.0, 6.0), true)
	for offset: Vector2 in [Vector2(-2, -12), Vector2(4, 14)]:
		_add_cover(_ground(at + offset))
		_add_marker("spawn_cache", _open(at + offset + Vector2(2.0, 2.0)))


## The broken hull of something that fell out of the sky. Its upper decks
## count as rooftops.
func _build_carrier(at: Vector2) -> void:
	var first := nav_region.get_child_count()
	var yaw := 0.5
	var along := Vector2(sin(yaw), cos(yaw))
	for i in 3:
		# The hull lies along one side of the site, leaving the middle open.
		var spot := at + along * (i - 1) * 21.0 + along.orthogonal() * ((i - 1) * 3.0 - 15.0)
		var size := Vector3(14.0, [10.0, 15.0, 8.0][i], 19.0)
		var base := _ground(spot)
		var body := _box(size, base + Vector3(0, size.y * 0.5 - 1.0, 0), HULL)
		body.rotation = Vector3(0.05 * (i - 1), yaw, 0.08 * (1 - i))
		_wrecks.append({"at": base, "size": size, "burning": i == 1})
		_buildings.append({"center": base, "size": Vector3(18.0, size.y, 21.0), "wreck": true})
		var deck := _add_marker("spawn_cache", base + Vector3(0, size.y - 0.3, 0))
		deck.set_meta("loot_source", "rooftop")
	# The tail fin still stands over the wreck.
	var fin := _box(Vector3(1.6, 22.0, 9.0), _ground(at + along * 27.0 - along.orthogonal() * 15.0) + Vector3(0, 13.0, 0), HULL_RUST)
	fin.rotation = Vector3(-0.3, yaw, 0.1)
	# A wing, torn off and dug into the ground: a ramp onto the hull.
	var wing := _box(Vector3(7.0, 0.6, 20.0), _ground(at - along.orthogonal() * 30.0) + Vector3(0, 2.6, 0), HULL_RUST)
	wing.rotation = Vector3(0.28, yaw + PI * 0.5, 0.0)
	_carrier_boxes = _boxes_since(first)
	_add_marker("spawn_cache", _open(at + along.orthogonal() * 12.0))
	_add_cover(_ground(at + along.orthogonal() * 14.0 + along * 6.0))


# --- The rim and the open field ---------------------------------------------------

func _build_spawns() -> void:
	var gates := {}
	for gate: Dictionary in OUTPOSTS:
		gates[gate["spawn"]] = gate["name"]
	for i in PLAYER_SPAWNS:
		var dir := Vector2.from_angle(TAU * (i + 0.5) / PLAYER_SPAWNS)
		var at := dir * SPAWN_RING
		if gates.has(i):
			_build_outpost(at, dir, gates[i])
		else:
			# The other drop points are open ground: a low wall to land behind.
			_add_wall(_ground(at - dir * 6.0), Vector3(6.0, 1.4, 1.0), -dir.angle() + PI * 0.5)
			# A lone player's quiet drop (`Raid.EDGE_DROP`): out here at the
			# rim, away from the gates where squads gather, facing in.
			var edge := _add_marker("drop_edge", _ground(at))
			edge.set_meta("yaw", atan2(dir.x, dir.y))
		# At every other drop point a bike.
		if i % 2 == 0:
			var bike := _add_marker("spawn_vehicle", _ground(at + dir.orthogonal() * 7.0))
			bike.rotation.y = atan2(dir.x, dir.y)
			bike.set_meta("loot_source", "vehicle_rim")


## A gate outpost: a walled yard open toward the middle (the gate), with a
## depot at the back and the players' arrival spots. The Raid makes it safe
## from the "outpost" marker.
func _build_outpost(at: Vector2, dir: Vector2, title: String) -> void:
	var marker := _add_marker("outpost", _ground(at))
	marker.set_meta("name", title)
	marker.set_meta("radius", OUTPOST_RADIUS)
	var segments := 12
	for k in segments:
		var angle := TAU * (k + 0.5) / segments
		var out := Vector2.from_angle(angle)
		# Leave the side facing the middle open: that is the gate.
		if out.dot(-dir) > 0.8:
			continue
		var spot := at + out * (OUTPOST_RADIUS + 0.6)
		_add_wall(_ground(spot), Vector3(7.2, 2.4, 0.8), -angle + PI * 0.5)
		_yard_walls.append(_walls.pop_back())
	# The gate posts either side of the opening.
	for side: float in [-1.0, 1.0]:
		var post := at - dir * (OUTPOST_RADIUS + 0.6) + dir.orthogonal() * side * 4.6
		var base := _ground(post)
		_yard_boxes.append(_box(Vector3(1.0, 7.0, 1.0), base + Vector3(0, 3.0, 0), COVER_CONCRETE))
	# A beam across the post tops: the gate's sign hangs from it.
	var beam := _box(Vector3(10.2, 0.8, 1.0), _gate_beam_at(at, dir), COVER_CONCRETE)
	beam.rotation.y = atan2(dir.x, dir.y)
	_yard_boxes.append(beam)
	# The depot at the back of the yard, its terminal against the back wall.
	_add_depot(_ground(at + dir * 7.0), dir)
	for spot: Vector2 in [at + dir.orthogonal() * 4.0, at - dir.orthogonal() * 4.0, at - dir * 3.0]:
		_add_marker("spawn_player", _ground(spot))
	# A recruiter for each army either side of the yard, facing in (DESIGN.md
	# "Army contracts"): signing on happens where nobody can shoot you.
	for side: float in [-1.0, 1.0]:
		var post := _add_marker("army_post", _ground(at + dir.orthogonal() * side * POST_SIDE + dir * POST_BACK))
		post.set_meta("faction", "legion" if side < 0.0 else "tide")
		var facing := -dir.orthogonal() * side
		post.rotation.y = atan2(-facing.x, -facing.y)


## The middle of the beam over an outpost's gate, a little under the lower
## of the two post tops so it sits on both.
func _gate_beam_at(at: Vector2, dir: Vector2) -> Vector3:
	var gate := at - dir * (OUTPOST_RADIUS + 0.6)
	var low := INF
	for side: float in [-1.0, 1.0]:
		low = minf(low, _ground(gate + dir.orthogonal() * side * 4.6).y)
	return Vector3(gate.x, low + BEAM_UP, gate.y)


## Risk zones: caches pay by the zone they stand in (rooftops keep their own
## table), and a warlord holds the core.
func _mark_zones() -> void:
	for node in get_children():
		if not node.is_in_group("spawn_cache") or node.get_meta("loot_source", "cache") != "cache":
			continue
		var out := Vector2(node.position.x, node.position.z).length()
		if out <= CORE_RADIUS:
			node.set_meta("loot_source", "cache_core")
		elif out > MIDDLE_RADIUS:
			node.set_meta("loot_source", "cache_outer")
	var boss := _add_marker("spawn_boss", _open(Vector2(-6, 6), 2.0))
	boss.set_meta("radius", 30.0)
	# He serves neither army: both fight him for the Foundry.
	boss.set_meta("faction", "warlord")


## The things left to read (`LoreObject`, `lore.json`): each stands where its
## words are about, with no random numbers of its own.
func _place_lore() -> void:
	# The storm warning is posted inside every gate, where players arrive.
	for gate: Dictionary in OUTPOSTS:
		var dir := Vector2.from_angle(TAU * (float(gate["spawn"]) + 0.5) / PLAYER_SPAWNS)
		var yard := dir * SPAWN_RING
		_read("ash_storm_watch_note", yard - dir * 7.0 + dir.orthogonal() * 7.0, atan2(dir.x, dir.y))
	_read("ash_forge_shift_plate", FORGE_AT + Vector2(0.0, 12.0), 0.0)
	# In the Breach's forward trench, which the Legion dug.
	_read("ash_legion_dog_tag", Vector2(-114.0, 101.0), 0.4)
	# In the old front's southern trench, on the Tide's half.
	_read("ash_tide_radio_log", Vector2(14.0, 68.0), 0.0)
	_read("ash_diesel_mechanic_page", (SITES[2]["at"] as Vector2) + Vector2(-5.0, 7.0), -0.6)


## Stands a note at the open spot nearest `at`.
func _read(id: String, at: Vector2, yaw: float) -> void:
	nav_region.add_child(LoreObject.make(id, _open(at, 0.9), yaw))


## Air rising off the burning wrecks, where the way up is clear: placed from
## the layout alone, with no random numbers of its own. A column's foot is
## the wreck's top, where its smoke starts, so whoever stands on the wreck
## is under it.
func _add_rising_air() -> void:
	var taken := PackedVector2Array()
	for wreck: Dictionary in _wrecks:
		var tall: float = (wreck["size"] as Vector3).y
		var at: Vector3 = wreck["at"] + Vector3(0, tall, 0)
		var flat := Vector2(at.x, at.z)
		if not wreck["burning"] or not _air_clear(at):
			continue
		var near := false
		for other in taken:
			near = near or other.distance_to(flat) < AIR_APART
		if near:
			continue
		taken.append(flat)
		RisingAir.mark(_add_marker("rising_air", at), FIRE_AIR["radius"], FIRE_AIR["rise"], float(FIRE_AIR["top"]) - tall,
				FIRE_AIR_LEAN, FIRE_AIR_BEND)


## Whether nothing people stand on (a roof, higher ground) reaches into the
## air rising from `foot`, so a jump up there stays a jump.
func _air_clear(foot: Vector3) -> bool:
	var reach: float = FIRE_AIR["radius"]
	# The fallen titans are climbed, and are no box in `_buildings`.
	for titan: Vector2 in TITAN_SPOTS:
		if titan.distance_to(Vector2(foot.x, foot.z)) < TITAN_CLEAR:
			return false
	for step in int(float(FIRE_AIR["top"]) / 4.0):
		var up := RisingAir.FOOT + step * 4.0
		var aside := FIRE_AIR_LEAN * up + FIRE_AIR_BEND * up * up
		var middle := Vector2(foot.x, foot.z) + aside
		for k in 8:
			var edge := middle + Vector2.from_angle(TAU * k / 8.0) * reach
			if _ground(edge).y > foot.y + up:
				return false
		for b: Dictionary in _buildings:
			var center: Vector3 = b["center"]
			var size: Vector3 = b["size"]
			if center.y + size.y + 2.0 > foot.y + up \
					and Vector2(center.x, center.z).distance_to(middle) < reach + Vector2(size.x, size.z).length() * 0.5:
				return false
	return true


func _build_field() -> void:
	if not await _build_battles() or not await _build_routes():
		return
	# Patrols start on their own army's half of the field.
	for i in FIELD_PATROLS:
		var army := "legion" if i % 2 == 0 else "tide"
		var at := _free_spot(5.0)
		for attempt in 30:
			if (at.x < 0.0) == (army == "legion") and absf(at.x) > 30.0:
				break
			_pads.pop_back()
			at = _free_spot(5.0)
		_add_marker("spawn_bot", _open(at)).set_meta("faction", army)
	# Where each army's reinforcements arrive: a camp at the rim.
	for army: String in ARMIES:
		var muster: Vector2 = ARMIES[army]["muster"]
		var inward := -muster.normalized()
		for i in MUSTER_SPOTS:
			var spot := muster + inward.orthogonal() * (i % 3 - 1) * 5.0 + inward * (i / 3) * 5.0
			_add_marker("spawn_bot", _open(spot)).set_meta("faction", army)
		# The camp's wall, split where the runway goes out through it.
		var runway := _runway(army)
		var out: Vector2 = runway["dir"]
		for side: float in [-1.0, 1.0]:
			var post := muster + out * 13.0 + out.orthogonal() * side * (ROAD_CLEAR + 2.5)
			_add_wall(_ground(post), Vector3(4.5, 1.4, 1.0), -out.angle() + PI * 0.5)
		_add_cover(_ground(muster - inward * 7.0))
		# The motor pool: bikes parked nose out along the runway's side.
		for k in MOTOR_POOL:
			var spot := muster + out * (RUNWAY_FROM + 8.0 + k * 7.0) + out.orthogonal() * (ROAD_CLEAR + 3.5)
			var bike := _add_marker("spawn_vehicle", _ground(spot))
			bike.rotation.y = _facing(out)
			bike.set_meta("loot_source", "vehicle_rim")
	for ramp in _ramp_spots():
		var dir: Vector2 = ramp["dir"]
		var side: Vector2 = ramp["side"]
		var at: Vector2 = ramp["at"]
		_add_ramp_lot(_ground(at), _facing(dir), _ground(at + side * 4.0 - dir * 6.0))
	if not await _pause():
		return
	if not await _fortify_front():
		return
	_add_line_posts()


func _add_building(at: Vector2, size: Vector3, lootable: bool) -> void:
	var base := _ground(at)
	var shade := _rng.randf_range(0.26, 0.4)
	var tint := Color(shade, shade * 0.92, shade * 0.88) * 2.4
	var kind := "brick" if size.y <= 6.0 and shade > 0.33 else "concrete"
	var material := Look.surface(kind, {"tint": tint, "grime": 0.7})
	var notch := _notch_for(size)
	var lower := size.y - (notch.w if notch != Vector4.ZERO else 0.0)
	# Sunk a little, so no slope shows daylight under a wall.
	var body := _box(Vector3(size.x, lower + 1.5, size.z), base + Vector3(0, lower * 0.5 - 0.75, 0), material)
	Look.make_building(body.get_child(1), size, shade * 100.0)
	var entry := {"center": base, "size": size, "body": body, "tint": tint, "kind": kind}
	if notch != Vector4.ZERO:
		# A shell took a top corner off: the storeys above `lower` stand as
		# an L round the hole, whose broken floor a flyer can land on.
		entry["notch"] = notch
		entry["shadows"] = _notched_top(base, size, notch, material)
	# A mast is drawn as a lattice tower, not a block.
	if size.x >= 4.0 and size.z >= 4.0:
		entry["model"] = {"kind": "block", "file": "block_%s%s" % [_size_key(size), ("_n" + ("e" if notch.x > 0.0 else "w") + ("s" if notch.y > 0.0 else "n")) if notch != Vector4.ZERO else ""],
				"w": size.x, "d": size.z, "h": size.y}
		if notch != Vector4.ZERO:
			entry["model"]["notch"] = [notch.x, notch.y, notch.z, notch.w]
	_buildings.append(entry)
	if lootable and size.y >= 6.0:
		var marker := _add_marker("spawn_cache", base + Vector3(0, size.y, 0))
		marker.set_meta("loot_source", "rooftop")


## Whether `at` stands over a notched block's hole (`_notch_for`).
func _in_notch(b: Dictionary, at: Vector3) -> bool:
	var notch: Vector4 = b["notch"]
	var size: Vector3 = b["size"]
	var local := at - (b["center"] as Vector3)
	return local.x * notch.x > size.x * 0.5 - notch.z and local.z * notch.y > size.z * 0.5 - notch.z


## The top corner a shell took off a tall block: (x side, z side, how far
## in from each side, how deep down), or zero for a block left whole. Which
## corner goes by how many buildings stand already, so no layout number is
## drawn for it.
func _notch_for(size: Vector3) -> Vector4:
	if size.y < NOTCH_FROM or size.x < 6.0 or size.z < 6.0:
		return Vector4.ZERO
	var corner: Vector2 = [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)][_buildings.size() % 4]
	var storey := size.y / roundf(size.y / 3.3)
	return Vector4(corner.x, corner.y, minf(4.0, minf(size.x, size.z) * 0.4), snappedf(storey * 1.5, 0.1))


## The storeys left round a notched block's hole (`_notch_for`): one box the
## full width beside it and one beside that, the hole's corner left open.
func _notched_top(base: Vector3, size: Vector3, notch: Vector4, material: Material) -> Array[StaticBody3D]:
	var cut := notch.z
	var deep := notch.w
	var y := size.y - deep * 0.5
	var along_x := Vector3(size.x, deep, size.z - cut)
	var beside := Vector3(size.x - cut, deep, cut)
	return [
		_box(along_x, base + Vector3(0, y, -notch.y * cut * 0.5), material),
		_box(beside, base + Vector3(-notch.x * cut * 0.5, y, notch.y * (size.z - cut) * 0.5), material),
	]


## A length of wall, turned to `yaw`.
func _add_wall(base: Vector3, size: Vector3, yaw: float) -> void:
	var body := _box(size + Vector3(0, 1.0, 0), base + Vector3(0, size.y * 0.5 - 0.5, 0), COVER_CONCRETE)
	body.rotation.y = yaw
	_walls.append(body)


## A barricade facing the middle of the map: a short bowed line of jersey
## barriers, sandbag walls and steel plates, so a cover lot reads as a
## position someone held, not boxes dropped at random.
func _add_cover(center: Vector3) -> void:
	var flat := Vector2(center.x, center.z)
	var inward := -flat.normalized() if flat.length() > 1.0 else Vector2(0, -1)
	var along := inward.orthogonal()
	var yaw := atan2(along.x, along.y)
	var count := _rng.randi_range(2, 4)
	for i in count:
		# The draws a lot has always made, so the layout after it stays put.
		var rolled := Vector3(_rng.randf_range(1.2, 3.0), _rng.randf_range(1.0, 1.6), _rng.randf_range(1.2, 3.0))
		var jitter := Vector2(_rng.randf_range(-4.5, 4.5), _rng.randf_range(-4.5, 4.5))
		var slot := i - (count - 1) * 0.5
		var spot := flat + along * (slot * 3.3 + jitter.x * 0.1) - inward * (absf(slot) * 0.8 + jitter.y * 0.08)
		var base := terrain.on_ground(spot.x, spot.y)
		var piece: Dictionary = COVER_PIECES[(i + int(rolled.x * 10.0)) % COVER_PIECES.size()]
		var size: Vector3 = piece["size"]
		size.x = clampf(rolled.x + rolled.z, 2.6, 3.4) if piece["kind"] != "plate" else size.x
		var body := _box(size + Vector3(0, 0.8, 0), base + Vector3(0, size.y * 0.5 - 0.4, 0),
				COVER_CONCRETE if piece["kind"] == "jersey" else COVER_METAL)
		body.rotation.y = yaw
		body.set_meta("cover", piece["kind"])
		_cover_pieces.append(body)
		_cover_spots.append(terrain.on_ground(spot.x - inward.x * 1.2, spot.y - inward.y * 1.2))


## The wreck of a war machine: a tank, a fallen strider, a crashed dropship or
## a titan. Each sits the way it came to rest, not tumbled at random; plain
## boxes that stop bullets, and the dressing adds the rest.
## The kit standing about the field that you bump into (docs/systems/
## worlds-and-war.md "Collision"): tents at each army's muster, a gun dug in
## behind every fourth sandbag wall, and the units on the roofs. Solids on
## the server as on a client, so they are placed from the layout alone, the
## roofs with their own random numbers so nothing else moves.
func _build_field_kit() -> void:
	for army: String in ARMIES:
		var muster: Vector2 = ARMIES[army]["muster"]
		var inward := -muster.normalized()
		for i in 3:
			var spot := muster - inward * 9.0 + inward.orthogonal() * (i - 1) * 7.0
			SolidProp.place(nav_region, "Tent.glb", 4.5, _ground(spot) + Vector3(0, -0.1, 0), atan2(inward.x, inward.y), 1.0)
	var count := 0
	for piece in _cover_pieces:
		if piece.get_meta("cover", "") != "sandbag":
			continue
		count += 1
		if count % 4 != 0:
			continue
		# The wall's face, turned to look over it toward the middle.
		var out := Basis(Vector3.UP, piece.rotation.y).x
		out = Vector3(-out.z, 0, out.x)
		if out.dot(-Vector3(piece.position.x, 0, piece.position.z)) < 0.0:
			out = -out
		var spot := piece.position - out * 1.6
		SolidProp.place(nav_region, "Turret_Gun.glb", 2.2, terrain.on_ground(spot.x, spot.z), atan2(out.x, out.z), 1.0)
	var roofs := RandomNumberGenerator.new()
	roofs.seed = LAYOUT_SEED + 11
	for b in _buildings:
		if b.get("wreck", false) or b.get("landmark", false) or b.has("saw"):
			continue
		var size: Vector3 = b["size"]
		var top: Vector3 = b["center"] + Vector3(0, size.y, 0)
		if size.x < 4.0:
			continue
		for i in roofs.randi_range(1, 3):
			var file: String = ["AC.glb", "AC_Side.glb", "AC_Stacked.glb", "Antenna_1.glb", "Antenna_2.glb", "Tank.glb"][roofs.randi() % 6]
			var at := top + Vector3(roofs.randf_range(-0.35, 0.35) * size.x, 0, roofs.randf_range(-0.35, 0.35) * size.z)
			if b.has("notch") and _in_notch(b, at):
				# On the broken floor in the hole, not over it.
				at.y -= (b["notch"] as Vector4).w
			SolidProp.place(nav_region, file, 3.2 if file == "Antenna_1.glb" else 1.5, at, roofs.randi() % 4 * PI / 2.0)
	if not await _pause():
		return
	_add_clutter()
	if not await _add_scrap() or not await _pause():
		return
	await _add_approach_cover()


## Approach cover (see `APPROACH_GAP`): how far every open spot of the
## field is from cover is worked out on a grid, then wrecks and barricades
## are dropped on the spots furthest from any, widest first, until none is
## further than `APPROACH_GAP` (or `APPROACH_MAX` are down). Placed from
## the layout alone with their own random numbers, so nothing else moves;
## the first wrecks far enough apart burn and keep a smoke screen.
func _add_approach_cover() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 67
	var cover := _standing_cover()
	var job := func() -> Array:
		var worked := _gaps_from(cover)
		return [worked, _widest_first(worked)]
	var out: Variant = await Look.off_thread(self, job, _spread)
	if out == null:
		return
	var gaps: PackedFloat32Array = out[0]
	var order: Array[int] = out[1]
	var side: int = cover["side"]
	var from: float = cover["from"]
	# `_add_wreck` and `_add_cover` draw from the layout's numbers: lend them
	# this pass's own, so the layout after it stays put.
	var layout_rng := _rng
	_rng = rng
	var spots := _cover_spots.size()
	var placed := 0
	var screens := 0
	for i in order:
		if placed >= APPROACH_MAX:
			break
		if gaps[i] <= APPROACH_GAP:
			continue
		var at := _cell_at(i, side, from)
		if not _clutter_clear(at, 4.0):
			continue
		var roll := rng.randf()
		var reach := 4.0
		if roll < 0.6:
			# Tanks only: a dropship's dressing is drawn for the big
			# wrecks of the pushes, and a small one's would stand off its boxes.
			var kind := 0
			var big := rng.randf_range(0.75, 0.95)
			_add_wreck(at, kind, _facing(-at) + rng.randf_range(-0.9, 0.9), big)
			var wreck: Dictionary = _wrecks.back()
			wreck["approach"] = true
			# Only a screen's wreck burns: a fire is a light and a plume.
			wreck["burning"] = false
			reach = 3.0
			if screens < SMOKE_SCREENS and _screen_clear(at):
				wreck["burning"] = true
				var foot := _ground(at + Vector2.from_angle(rng.randf() * TAU) * 3.0)
				var marker := _add_marker("smoke_screen", foot)
				marker.set_meta("radius", SCREEN_RADIUS)
				marker.set_meta("height", SCREEN_HEIGHT)
				_screens.append([foot, SCREEN_RADIUS])
				screens += 1
				reach = SCREEN_RADIUS + 1.0
		else:
			_add_cover(_ground(at))
		placed += 1
		_lower_gaps(gaps, side, from, at, reach)
		# A client spreading the build lets a frame be drawn every so often.
		if not await _pause():
			_rng = layout_rng
			return
	_rng = layout_rng
	# No litter behind it (`_dress_field`): it is cover nobody held yet, and
	# a prop a spot would be a hundred more draws.
	_cover_spots.resize(spots)
	set_meta("approach_placed", placed)


func _screen_clear(at: Vector2) -> bool:
	for screen: Array in _screens:
		var foot: Vector3 = screen[0]
		if at.distance_to(Vector2(foot.x, foot.z)) < SCREEN_APART:
			return false
	return true


## How far each open spot of the field is from cover, on a grid
## `APPROACH_GRID` apart: { "gaps" (row by row, -1 where nothing may
## stand: roads, sites, the Works, the drop points and camps), "side",
## "from" (the first row's and column's coordinate) }. Cover is anything
## solid at least a crouch tall, a trench or sap, a deep crater's bowl and a
## smoke screen; gaps are counted out to `APPROACH_GAP` * 3.
func cover_gaps() -> Dictionary:
	var cover := _standing_cover()
	return {"gaps": _gaps_from(cover), "side": cover["side"], "from": cover["from"]}


## What `_gaps_from` goes by, as plain numbers: the grid ("side", "from"),
## where it is "open" for good, and what stands on it now, the "pads" where
## nothing may ([middle, reach] each), the "boxes" at least a crouch tall,
## the "lines" of the trenches and saps, and the "round" cover (craters and
## smoke screens, as the pads).
func _standing_cover() -> Dictionary:
	var grid := _gap_grid()
	var out := {"side": grid[0], "from": grid[1], "open": _fixed_open(grid[0], grid[1]), "lines": _trenches + _saps}
	var pads := []
	for pad in _pads:
		if not pad.get("soft", false):
			pads.append([pad["at"], float(pad["radius"]) + 2.0])
	out["pads"] = pads
	var boxes: Array[Rect2] = []
	for cs: Node in nav_region.find_children("*", "CollisionShape3D", true, false):
		var shape := cs as CollisionShape3D
		if not shape.shape is BoxShape3D or shape.disabled:
			continue
		var size: Vector3 = (shape.shape as BoxShape3D).size
		var box := shape.global_transform * AABB(-size * 0.5, size)
		var mid := box.get_center()
		if box.end.y - terrain.height_at(mid.x, mid.z) >= 1.0:
			boxes.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
	out["boxes"] = boxes
	var round := []
	for crater in _craters:
		if float(crater["depth"]) > 1.3:
			round.append([crater["at"], float(crater["radius"]) * 0.5])
	for screen: Array in _screens:
		var foot: Vector3 = screen[0]
		round.append([Vector2(foot.x, foot.z), float(screen[1])])
	out["round"] = round
	return out


## `cover_gaps`' "gaps" from `_standing_cover`. The long part (45 ms), and
## numbers only: a client on its way in has another thread work it out.
static func _gaps_from(cover: Dictionary) -> PackedFloat32Array:
	var side: int = cover["side"]
	var from: float = cover["from"]
	var open: PackedByteArray = cover["open"]
	var far := APPROACH_GAP * 3.0
	var gaps := PackedFloat32Array()
	gaps.resize(side * side)
	for i in gaps.size():
		gaps[i] = far if open[i] == 1 else -1.0
	# Nor a drop point or camp: each pad closes only the cells round it (as
	# `_open_field` does, asked only of the cells near it).
	for pad: Array in cover["pads"]:
		var at: Vector2 = pad[0]
		var reach: float = pad[1]
		for i in _cells(side, from, Rect2(at, Vector2.ZERO).grow(reach + 1.0)):
			if _cell_at(i, side, from).distance_to(at) < reach:
				gaps[i] = -1.0
	for box: Rect2 in cover["boxes"]:
		_lower_box(gaps, side, from, box, far)
	for line: PackedVector2Array in cover["lines"]:
		for k in line.size() - 1:
			var a := line[k]
			var b := line[k + 1]
			for i in _cells(side, from, Rect2(a, Vector2.ZERO).expand(b).grow(far)):
				var at := _cell_at(i, side, from)
				gaps[i] = minf(gaps[i], maxf(at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) - 2.5, 0.0))
	for spot: Array in cover["round"]:
		_lower_gaps(gaps, side, from, spot[0], spot[1])
	return gaps


## The cells further than `APPROACH_GAP` from cover, the furthest first.
static func _widest_first(gaps: PackedFloat32Array) -> Array[int]:
	var order: Array[int] = []
	for i in gaps.size():
		if gaps[i] > APPROACH_GAP:
			order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return gaps[a] > gaps[b] or (gaps[a] == gaps[b] and a < b))
	return order


## Open field a person crosses on foot: not a road, a site, the Works, a
## drop point or a camp, nor past the field's edge.
func _open_field(at: Vector2) -> bool:
	if _road_distance(at) < ROAD_CLEAR + 1.0 or _site_at(at, 4.0) or _in_works(at, 4.0):
		return false
	for pad in _pads:
		if not pad.get("soft", false) and at.distance_to(pad["at"]) < float(pad["radius"]) + 2.0:
			return false
	return true


## The part of `_open_field` that never changes (roads, sites, the Works)
## for every cell of `cover_gaps`' grid, 1 where open: worked out once, off
## the main thread when the world is prepared ahead (`prepare_shared`).
## `cover_gaps` asks each pad only of the cells near it: every pad of every
## cell was a third of a second of Ashfront's arrival.
func _fixed_open(side: int, from: float) -> PackedByteArray:
	_ground_lock.lock()
	var key := "open_%d_%s" % [side, from]
	if not _ground_shared.has(key):
		var mask := PackedByteArray()
		mask.resize(side * side)
		for i in mask.size():
			var at := _cell_at(i, side, from)
			mask[i] = 0 if _road_distance(at) < ROAD_CLEAR + 1.0 or _site_at(at, 4.0) or _in_works(at, 4.0) else 1
		_ground_shared[key] = mask
	var out: PackedByteArray = _ground_shared[key]
	_ground_lock.unlock()
	return out


## The grid `cover_gaps` lays over the field: [side, from].
static func _gap_grid() -> Array:
	var reach := FIELD - 24.0
	return [int(reach * 2.0 / APPROACH_GRID) + 1, -reach]


static func _lower_gaps(gaps: PackedFloat32Array, side: int, from: float, at: Vector2, reach: float) -> void:
	for i in _cells(side, from, Rect2(at, Vector2.ZERO).grow(reach + APPROACH_GAP * 3.0)):
		gaps[i] = minf(gaps[i], maxf(_cell_at(i, side, from).distance_to(at) - reach, 0.0))


## The same cells and distances as walking `_cells` with `_cell_at`, worked
## out a row and a column at a time: over a thousand boxes, each reaching
## hundreds of cells, made this most of Ashfront's arrival frame.
static func _lower_box(gaps: PackedFloat32Array, side: int, from: float, rect: Rect2, far: float) -> void:
	var grown := rect.grow(far)
	var x0 := maxi(int(ceilf((grown.position.x - from) / APPROACH_GRID)), 0)
	var x1 := mini(int(floorf((grown.end.x - from) / APPROACH_GRID)), side - 1)
	var z0 := maxi(int(ceilf((grown.position.y - from) / APPROACH_GRID)), 0)
	var z1 := mini(int(floorf((grown.end.y - from) / APPROACH_GRID)), side - 1)
	if x1 < x0 or z1 < z0:
		return
	# Doubles, as the distances were worked out before: a rounding apart
	# could reorder the gaps and move the approach cover.
	var dx2: Array[float] = []
	dx2.resize(x1 - x0 + 1)
	for ix in range(x0, x1 + 1):
		var px := from + ix * APPROACH_GRID
		var dx := maxf(maxf(rect.position.x - px, px - rect.end.x), 0.0)
		dx2[ix - x0] = dx * dx
	for iz in range(z0, z1 + 1):
		var pz := from + iz * APPROACH_GRID
		var dz := maxf(maxf(rect.position.y - pz, pz - rect.end.y), 0.0)
		var dz2 := dz * dz
		var row := iz * side
		for ix in range(x0, x1 + 1):
			var d := sqrt(dx2[ix - x0] + dz2)
			if d < gaps[row + ix]:
				gaps[row + ix] = d


## The grid cells inside `rect`.
static func _cells(side: int, from: float, rect: Rect2) -> PackedInt32Array:
	var out := PackedInt32Array()
	var x0 := maxi(int(ceilf((rect.position.x - from) / APPROACH_GRID)), 0)
	var x1 := mini(int(floorf((rect.end.x - from) / APPROACH_GRID)), side - 1)
	var z0 := maxi(int(ceilf((rect.position.y - from) / APPROACH_GRID)), 0)
	var z1 := mini(int(floorf((rect.end.y - from) / APPROACH_GRID)), side - 1)
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			out.append(iz * side + ix)
	return out


static func _cell_at(i: int, side: int, from: float) -> Vector2:
	return Vector2(from + (i % side) * APPROACH_GRID, from + (i / side) * APPROACH_GRID)


## Supply piles: crates, tarped crates and barrels stacked behind each
## army's tents and about the strongpoints, so the places look used. Solid
## (a box cut to each piece, under the navigation region) and placed from
## the layout alone with their own random numbers, so nothing else moves;
## the dressing draws the kit models over the boxes (`_dress_clutter`).
func _add_clutter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 37
	var piles: Array[Array] = []
	for army: String in ARMIES:
		var muster: Vector2 = ARMIES[army]["muster"]
		var inward := -muster.normalized()
		for k in [-1, 0, 1]:
			piles.append([muster - inward * 15.0 + inward.orthogonal() * k * 10.0, inward.orthogonal()])
	for site: Dictionary in SITES:
		if site["kind"] == "foundry":
			continue
		var at: Vector2 = site["at"]
		for n in 2:
			var dir := Vector2.from_angle(rng.randf_range(0.0, TAU))
			piles.append([at + dir * float(site["radius"]) * rng.randf_range(0.45, 0.7), dir.orthogonal()])
	for pile: Array in piles:
		var spot: Vector2 = pile[0]
		if not _clutter_clear(spot, 4.0):
			continue
		var along: Vector2 = pile[1]
		# The kit lays a crate's long side along its x.
		var yaw := atan2(-along.y, along.x)
		var x := -2.5
		for i in rng.randi_range(2, 3):
			var file: String = CLUTTER.keys()[rng.randi() % 4]
			var size: Vector3 = CLUTTER[file]
			# The third piece goes behind the first two, so a pile is a
			# heap, not a wall.
			var back := 0.0
			if i == 2:
				x = -2.0
				back = 1.9
			var place := spot + along * (x + size.x * 0.5) + along.orthogonal() * back
			_add_clutter_piece(file, terrain.on_ground(place.x, place.y) + Vector3(0, -0.05, 0), yaw + rng.randf_range(-0.12, 0.12))
			# A small crate stacked on a long one now and then.
			if size.x > 3.0 and rng.randf() < 0.5:
				_add_clutter_piece("Prop_Crate", terrain.on_ground(place.x, place.y) + Vector3(0, size.y - 0.05, 0), yaw + rng.randf_range(-0.3, 0.3))
			x += size.x + 0.15
		for b in rng.randi_range(0, 2):
			var by := spot + along * (x + 0.5 + b * 0.8) + along.orthogonal() * rng.randf_range(-0.4, 0.4)
			_add_clutter_piece("Prop_Barrel1", terrain.on_ground(by.x, by.y), rng.randf_range(0.0, TAU))


func _add_clutter_piece(file: String, at: Vector3, yaw: float) -> void:
	var size: Vector3 = CLUTTER[file]
	var xform := Transform3D(Basis(Vector3.UP, yaw), at)
	SolidProp.box(nav_region, size, xform * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5, 0)))
	_clutter.append([file, xform])


## Heaps of scrap, broken concrete and burnt trees about the open field,
## so the ground between the positions is not bare. Solid (a box a piece,
## under the navigation region) and placed from the layout alone with
## their own random numbers; the dressing draws the scans over the boxes
## (`_dress_scrap`), or plain boxes where the scans are missing. False if the
## map went meanwhile.
func _add_scrap() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 53
	var heaps: Array[Vector2] = []
	for i in SCRAP_TRIES:
		if not await _pause():
			return false
		var spot := Vector2(rng.randf_range(-FIELD, FIELD), rng.randf_range(-FIELD, FIELD)) * 0.88
		var yaw := rng.randf() * TAU
		var heap: Array = SCRAP_HEAPS[i % SCRAP_HEAPS.size()]
		if spot.length() < CORE_RADIUS + 25.0 or not _clutter_clear(spot, 5.0):
			continue
		var crowded := false
		for other in heaps:
			crowded = crowded or spot.distance_to(other) < SCRAP_APART
		for piece in _cover_pieces:
			crowded = crowded or spot.distance_to(Vector2(piece.position.x, piece.position.z)) < 8.0
		if crowded:
			continue
		heaps.append(spot)
		var big: String = heap[0][rng.randi() % heap[0].size()]
		_add_scrap_piece(big, spot, yaw)
		var reach := maxf(SCRAP[big].x, SCRAP[big].z) * 0.5
		for k in rng.randi_range(1, 3):
			var small: String = heap[1][rng.randi() % heap[1].size()]
			var size: Vector3 = SCRAP[small]
			var dir := Vector2.from_angle(rng.randf() * TAU)
			_add_scrap_piece(small, spot + dir * (reach + maxf(size.x, size.z) * 0.5 + rng.randf_range(0.6, 2.4)), rng.randf() * TAU)
	return true


func _add_scrap_piece(name: String, spot: Vector2, yaw: float) -> void:
	var size: Vector3 = SCRAP[name]
	# Sunk a little more the longer it is, so it sits on a slope.
	var at := terrain.on_ground(spot.x, spot.y) - Vector3(0, 0.05 + maxf(size.x, size.z) * 0.03, 0)
	var xform := Transform3D(Basis(Vector3.UP, yaw), at)
	var solid := Vector3(0.25, size.y, 0.25) if name.begins_with("tree_") else size
	SolidProp.box(nav_region, solid, xform * Transform3D(Basis.IDENTITY, Vector3(0, solid.y * 0.5, 0)))
	_scrap.append([name, xform])


## Clear for a supply pile: on the field, off the roads, the Works and the
## trenches, and nothing solid or marked within reach. Reserved open ground
## (`_pads`) is not asked: a camp's own pad is where its stores belong.
func _clutter_clear(at: Vector2, reach: float) -> bool:
	if maxf(absf(at.x), absf(at.y)) > FIELD - 20.0 or _in_works(at, reach):
		return false
	if _road_distance(at) < reach + ROAD_CLEAR:
		return false
	for line in _trenches + _saps:
		for i in line.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])) < reach + 5.0:
				return false
	if _stands_near(at, reach):
		return false
	for marker in _markers:
		if at.distance_to(Vector2(marker.position.x, marker.position.z)) < reach + 2.0:
			return false
	return true


func _add_wreck(at: Vector2, kind: int, yaw: float, big: float) -> void:
	var first := nav_region.get_child_count()
	var base := _ground(at)
	var turn := Basis(Vector3.UP, yaw)
	var size := Vector3.ZERO
	match kind:
		0:
			# Tank: a low hull on its tracks, the turret knocked round and the
			# barrel drooping.
			size = Vector3(4.4, 2.0, 8.0) * big
			var settle := Vector2(_rng.randf_range(-0.08, 0.08), _rng.randf_range(-0.1, 0.1)) * 0.3
			var hull := _box(size, base + Vector3(0, size.y * 0.5 - 0.2, 0), HULL)
			hull.rotation = Vector3(settle.x, yaw, settle.y)
			for side: float in [-1.0, 1.0]:
				var track := _box(Vector3(0.9, 1.3, 8.6) * big, base + turn * Vector3(side * (size.x * 0.5 + 0.35 * big), 0.45 * big, 0), HULL_RUST)
				track.rotation = Vector3(settle.x, yaw, settle.y)
			var turret := _box(Vector3(2.8, 1.2, 3.2) * big, base + turn * Vector3(0.0, size.y + 0.3 * big, 0.6 * big), HULL)
			turret.rotation.y = yaw + 0.6
			var barrel := _box(Vector3(0.45, 0.45, 5.0) * big, base + turn * Vector3(1.4 * big, size.y + 0.1 * big, -2.6 * big), HULL)
			barrel.rotation = Vector3(-0.1, yaw + 0.6, 0.0)
		1:
			# Strider: the cockpit on its side, one leg folded up at the knee,
			# the other lying out straight.
			size = Vector3(5.0, 3.6, 6.0) * big
			var body := _box(size, base + Vector3(0, size.y * 0.5 - 0.8, 0), HULL_RUST)
			body.rotation = Vector3(0.0, yaw, 0.38)
			var thigh := _box(Vector3(1.3, 6.0, 1.3) * big, base + turn * Vector3(-3.4, 3.4, 0.6) * big, HULL)
			thigh.rotation = Vector3(0.0, yaw, -0.5)
			var shin := _box(Vector3(1.1, 6.5, 1.1) * big, base + turn * Vector3(-7.4, 4.0, 0.6) * big, HULL)
			shin.rotation = Vector3(0.0, yaw, 0.55)
			var fallen := _box(Vector3(1.1, 1.1, 10.0) * big, base + turn * Vector3(4.4, 0.3, -2.0), HULL)
			fallen.rotation = Vector3(0.0, yaw + 0.5, 0.0)
		3:
			# Titan: a walker the height of a tower block, face down, with
			# two legs still standing where it stopped.
			size = Vector3(15.0, 9.0, 24.0)
			var torso := _box(size, base + Vector3(0, size.y * 0.5 - 1.5, 0), HULL)
			torso.rotation = Vector3(0.1, yaw, -0.07)
			var head := _box(Vector3(7.0, 6.0, 8.0), base + turn * Vector3(1.0, 2.0, -15.5), HULL_RUST)
			head.rotation = Vector3(0.35, yaw + 0.2, 0.1)
			for leg_side: float in [-1.0, 1.0]:
				var shin := _box(Vector3(3.2, 30.0, 3.2), base + turn * Vector3(leg_side * 9.0, 12.0, 19.0 + leg_side * 3.0), HULL)
				shin.rotation = Vector3(0.22 * leg_side, yaw, 0.16 * leg_side)
			var arm := _box(Vector3(2.6, 2.6, 19.0), base + turn * Vector3(-13.0, 0.8, -6.0), HULL_RUST)
			arm.rotation = Vector3(0.05, yaw - 0.5, 0.0)
			var back := _add_marker("spawn_cache", base + Vector3(0, size.y - 0.9, 0))
			back.set_meta("loot_source", "rooftop")
		_:
			# Dropship: came in low, nose first, broke its back on landing and
			# left a furrow behind it.
			size = Vector3(3.6, 3.2, 12.0) * big
			var front := _box(Vector3(size.x, size.y, size.z * 0.55), base + turn * Vector3(0, size.y * 0.5 - 0.9, -size.z * 0.24), HULL)
			front.rotation = Vector3(0.16, yaw, 0.0)
			var back := _box(Vector3(size.x * 0.95, size.y * 0.9, size.z * 0.45), base + turn * Vector3(0.3, size.y * 0.45 - 0.2, size.z * 0.28), HULL_RUST)
			back.rotation = Vector3(-0.05, yaw + 0.12, 0.0)
			for side: float in [-1.0, 1.0]:
				# One wing still on, the other snapped and lying in the dirt.
				var wing := _box(Vector3(4.2, 0.45, 2.8) * big,
						base + turn * Vector3(side * (size.x * 0.5 + 2.0 * big), size.y * 0.5 if side > 0.0 else 0.3, size.z * 0.12), HULL)
				wing.rotation = Vector3(0.0, yaw, -0.12 * side if side > 0.0 else 0.08)
			var fin := _box(Vector3(0.4, 2.6, 2.6) * big, base + turn * Vector3(0.3, size.y + 0.6 * big, size.z * 0.42), HULL_RUST)
			fin.rotation = Vector3(-0.05, yaw + 0.12, 0.0)
			for engine: Transform3D in _wreck_engines(base, yaw, size, big):
				SolidProp.box(nav_region, WRECK_ENGINE * big, engine)
	_wrecks.append({"at": base, "size": size, "burning": _rng.randf() < 0.4, "kind": kind, "yaw": yaw, "big": big, "boxes": _boxes_since(first)})
	_cover_spots.append(_ground(at + Vector2.from_angle(yaw) * (size.x * 0.5 + 2.0)))


## The plain boxes `_box` built under the navigation region since it had
## `first` children: [size, transform, rusty, its mesh] each, for the
## dressing to clad.
func _boxes_since(first: int) -> Array:
	var found := []
	for k in range(first, nav_region.get_child_count()):
		var body := nav_region.get_child(k) as StaticBody3D
		if body == null or body.get_child_count() < 2:
			continue
		var shown := body.get_child(1) as MeshInstance3D
		if shown == null or not shown.mesh is BoxMesh:
			continue
		var box := shown.mesh as BoxMesh
		found.append([box.size, body.transform, box.material == HULL_RUST, shown])
	return found


## Where a dropship wreck's two engines hang off its broken tail.
func _wreck_engines(base: Vector3, yaw: float, size: Vector3, big: float) -> Array[Transform3D]:
	var turn := Basis(Vector3.UP, yaw)
	var tail := Transform3D(Basis.from_euler(Vector3(-0.05, yaw + 0.12, 0.0)), base + turn * Vector3(0.3, size.y * 0.45 - 0.2, size.z * 0.28))
	var out: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		out.append(tail * Transform3D(Basis.IDENTITY, Vector3(side * (size.x * 0.5 + 0.5 * big), 0.2, size.z * 0.15)))
	return out


## Wrecks where the story put them. Each spot is nudged clear of anything
## already placed, and reserved so nothing lands on it later. False if the
## map went meanwhile.
func _build_battles() -> bool:
	for at: Vector2 in TITAN_SPOTS:
		if not await _pause():
			return false
		var spot := _clear_spot(at, 26.0)
		_add_wreck(spot, 3, _facing(-spot) + _rng.randf_range(-0.3, 0.3), 1.0)
	for battle: Dictionary in BATTLES:
		var from: Vector2 = battle["from"]
		var to: Vector2 = battle["to"]
		var count: int = battle["count"]
		var kinds: Array = battle["kinds"]
		var heading := _facing(to - from)
		var side := (to - from).normalized().orthogonal()
		for i in count:
			if not await _pause():
				return false
			var t := (i + 0.5) / count
			var stagger := float(battle["spread"]) * (1.0 if i % 2 == 0 else -1.0) * _rng.randf_range(0.4, 1.0)
			var big: float = battle["big"] * _rng.randf_range(0.85, 1.15)
			var spot := _clear_spot(from.lerp(to, t) + side * stagger, 7.0 * big)
			# Most kept their heading; a few slewed round as they were hit.
			var slew := _rng.randf_range(-0.25, 0.25) + (1.2 * signf(stagger) if i % 4 == 3 else 0.0)
			_add_wreck(spot, kinds[i % kinds.size()], heading + slew, big)
	return true


## Cover hops on the ways in: along each drop point's spoke toward the core,
## and a checkpoint beside each supply road where it bends. The first hop in
## from each drop point and a third of the rest keep a cache. False if the
## map went meanwhile.
func _build_routes() -> bool:
	var lots: Array[Vector2] = []
	var outer: Array[bool] = []
	for i in PLAYER_SPAWNS:
		var dir := Vector2.from_angle(TAU * (i + 0.5) / PLAYER_SPAWNS)
		for k in HOPS.size():
			var swing := 0.09 * (1.0 if (i + k) % 2 == 0 else -1.0)
			lots.append(dir.rotated(swing) * float(HOPS[k]))
			outer.append(k == 0)
	for road: Array in ROADS:
		lots.append(road[1])
		outer.append(false)
	var n := 0
	for index in lots.size():
		var at := lots[index]
		if _site_at(at, 8.0):
			continue
		if not await _pause():
			return false
		var spot := _clear_spot(at, 6.0)
		_add_cover(_ground(spot))
		# The first hop in from every drop point has something to pick over,
		# so a fresh arrival is never long without a find.
		if outer[index] or n % 3 == 0:
			_add_marker("spawn_cache", _open(spot + Vector2(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3))))
		n += 1
	return true


# --- The Works --------------------------------------------------------------------

## The height the whole district is levelled to: a works is built on flat ground.
func _works_level() -> float:
	return (_rolling(0.0, WORKS_FROM) + _rolling(0.0, WORKS_TO)) * 0.5


## Whether `at` is within `margin` of the Works' footprint (street and halls).
func _in_works(at: Vector2, margin: float) -> bool:
	return absf(at.x) < WORKS_REACH + margin and at.y > WORKS_TO - margin and at.y < WORKS_FROM + margin


## The district's ground, levelled (craters filled, rises cut) and blended
## back into the field round it over a long run, so the street's mouth is a
## grade a bike takes.
func _grade_works() -> void:
	var level := _works_level()
	var blend := 22.0
	var half := (SIDE - 1) * CELL * 0.5
	for iz in SIDE:
		var z := iz * CELL - half
		if z < WORKS_TO - blend or z > WORKS_FROM + blend:
			continue
		for ix in SIDE:
			var x := ix * CELL - half
			if absf(x) > WORKS_REACH + blend:
				continue
			var out := maxf(absf(x) - WORKS_REACH, maxf(WORKS_TO - z, z - WORKS_FROM))
			var i := iz * SIDE + ix
			terrain.heights[i] = lerpf(level, terrain.heights[i], smoothstep(0.0, blend, out))


func _build_works() -> void:
	var level := _works_level()
	var deck_y := level + WORKS_DECK - 0.2
	for i in WORKS_HALLS.size():
		var hall: Dictionary = WORKS_HALLS[i]
		var side: float = hall["side"]
		var depth: float = hall["depth"]
		var length: float = float(hall["from"]) - float(hall["to"])
		var base := Vector3(side * (WORKS_STREET + depth * 0.5), level, (float(hall["from"]) + float(hall["to"])) * 0.5)
		var size := Vector3(depth, float(hall["height"]), length)
		if hall.get("shed", false):
			_add_shed(base, size, side)
		else:
			_add_hall(base, size, 0.28 + 0.03 * (i % 4), hall.get("roof_cache", false), side, hall["roof"])
		_buildings[_buildings.size() - 1]["hall"] = i
		if hall["roof"] == "saw":
			_buildings[_buildings.size() - 1]["saw"] = _add_sawtooth(base + Vector3(0, size.y, 0), size)
		# Stacks stand on the back corners, away from the street.
		for k in int(hall.get("stacks", 0)):
			var corner := base + Vector3(side * (depth * 0.5 - 2.0), size.y, (length * 0.5 - 2.5) * (1.0 if k == 0 else -1.0))
			var stack := _box(Vector3(2.2, 14.0, 2.2), corner + Vector3(0, 7.0, 0), WALL)
			stack.set_meta("works_stack", true)
			_stacks.append([stack, STACK_MODEL])
	# The catwalks: one along each side's hall fronts.
	for side: float in [-1.0, 1.0]:
		var from := -INF
		var to := INF
		for hall: Dictionary in WORKS_HALLS:
			if hall["side"] == side:
				from = maxf(from, hall["from"])
				to = minf(to, hall["to"])
		_steel.append(_box(Vector3(WORKS_WALK, 0.4, from - to), Vector3(side * (WORKS_STREET - WORKS_WALK * 0.5), deck_y, (from + to) * 0.5), WORKS_METAL))
	# The stairs, running out from the street up the alleys so they never
	# narrow it.
	for stair_at: Vector2 in WORKS_STAIRS:
		var run := 12.0
		var stair := _box(Vector3(Vector2(run, WORKS_DECK).length() + 0.6, 0.4, WORKS_WALK),
				Vector3(stair_at.x * (WORKS_STREET + run * 0.5), level + WORKS_DECK * 0.5 - 0.1, stair_at.y), WORKS_METAL)
		stair.rotation.z = -stair_at.x * atan2(WORKS_DECK, run)
		stair.set_meta("works_stair", true)
		_steel.append(stair)
	# The gantries across the street, joining the two sides' catwalks.
	for z: float in WORKS_GANTRIES:
		var gantry := _box(Vector3(WORKS_STREET * 2.0 - WORKS_WALK * 2.0 + 0.2, 0.4, 3.0), Vector3(0, deck_y, z), WORKS_METAL)
		gantry.set_meta("works_gantry", true)
		_steel.append(gantry)
	_add_marker("spawn_cache", Vector3(0, deck_y + 0.2, WORKS_GANTRIES[1]))
	# The crossroads' landmark: a gantry crane astride the street, its legs
	# out in the cross street, seen over the roofs from across the field.
	var cross_z := (WORKS_CROSS.x + WORKS_CROSS.y) * 0.5
	var span := WORKS_STREET + 3.0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_steel.append(_box(Vector3(1.2, 21.0, 1.2), Vector3(sx * span, level + 10.0, cross_z + sz * 3.5), WORKS_METAL))
	for sz: float in [-1.0, 1.0]:
		var beam := _box(Vector3(span * 2.0 + 1.2, 1.6, 1.4), Vector3(0, level + 20.4, cross_z + sz * 3.5), WORKS_METAL)
		beam.set_meta("works_crane", true)
		_steel.append(beam)
	_steel.append(_box(Vector3(3.0, 2.2, 8.4), Vector3(-2.5, level + 18.5, cross_z), WORKS_METAL))
	# The crane that came down across the street: cover, and a break in the
	# long sight line from the mouth to the Forge.
	var girder := _box(Vector3(1.8, 1.8, 17.0), Vector3(-1.0, level + 0.6, 138.0), WORKS_METAL)
	girder.rotation.y = 0.65
	_steel.append(girder)
	# Where the district was held: a barricade at each end of the street.
	_add_cover(Vector3(3.0, level, 178.0))
	_add_cover(Vector3(-3.0, level, 112.0))
	# Each army sends soldiers in from here, so the Works never sits empty:
	# one in each shed, at opposite ends and behind walls, so nobody arrives
	# already in the other army's sights.
	_add_marker("spawn_bot", Vector3(-WORKS_STREET - 6.0, level, 186.0)).set_meta("faction", "legion")
	_add_marker("spawn_bot", Vector3(WORKS_STREET + 6.0, level, 115.0)).set_meta("faction", "tide")


## A sawtooth roof on a hall: teeth across it, each a tilted slab rising
## toward the street's inner end with a steep face behind it. Solid, so a
## flyer lands on what they see. Returns its boxes.
func _add_sawtooth(top: Vector3, size: Vector3) -> Array[StaticBody3D]:
	var boxes: Array[StaticBody3D] = []
	var pitch := 6.0
	var rise := 2.4
	var teeth := maxi(int(size.z / pitch), 1)
	var step := size.z / teeth
	for k in teeth:
		var z0 := top.z + size.z * 0.5 - k * step
		var slab := _box(Vector3(size.x, 0.35, Vector2(step, rise).length()), Vector3(top.x, top.y + rise * 0.5, z0 - step * 0.5), WALL)
		slab.rotation.x = atan2(rise, step)
		boxes.append(slab)
		boxes.append(_box(Vector3(size.x, rise, 0.3), Vector3(top.x, top.y + rise * 0.5, z0 - step + 0.15), WORKS_METAL))
	return boxes


## A solid factory hall: a block, its roof for whoever can fly up there.
func _add_hall(base: Vector3, size: Vector3, shade: float, roof_cache: bool, side: float, roof: String) -> void:
	var tint := Color(shade, shade * 0.92, shade * 0.88) * 2.4
	var body := _box(size + Vector3(0, 1.5, 0), base + Vector3(0, size.y * 0.5 - 0.75, 0),
			Look.surface("concrete", {"tint": tint, "grime": 0.8}))
	Look.make_building(body.get_child(1), size, shade * 100.0)
	var file := "hall_%s_%s%s" % [_size_key(size), "e" if side > 0.0 else "w", "_saw" if roof == "saw" else ""]
	_buildings.append({"center": base, "size": size, "works": true, "body": body, "tint": tint, "kind": "concrete",
			"model": {"kind": "hall", "file": file, "depth": size.x, "length": size.z, "height": size.y,
				"side": side, "roof": roof, "deck": WORKS_DECK}})
	if roof_cache:
		var marker := _add_marker("spawn_cache", base + Vector3(0, size.y, 0))
		marker.set_meta("loot_source", "rooftop")


## An open-fronted shed: back and end walls and a roof, open to the street, so
## there is a floor under cover to fight across (and no flying in it on wings).
func _add_shed(base: Vector3, size: Vector3, side: float) -> void:
	var wall := 0.6
	var back := base + Vector3(side * (size.x * 0.5 - wall * 0.5), 0, 0)
	var body := _box(Vector3(wall, size.y + 1.0, size.z), back + Vector3(0, size.y * 0.5 - 0.5, 0), WALL)
	var rest: Array[StaticBody3D] = []
	for end: float in [-1.0, 1.0]:
		var at := base + Vector3(0, 0, end * (size.z * 0.5 - wall * 0.5))
		rest.append(_box(Vector3(size.x, size.y + 1.0, wall), at + Vector3(0, size.y * 0.5 - 0.5, 0), WALL))
	rest.append(_box(Vector3(size.x, 0.6, size.z), base + Vector3(0, size.y - 0.3, 0), WALL))
	var file := "shed_%s_%s" % [_size_key(size), "e" if side > 0.0 else "w"]
	_buildings.append({"center": base, "size": size, "works": true, "shed": true, "body": body, "shadows": rest,
			"tint": Color(0.45, 0.4, 0.38), "kind": "concrete",
			"model": {"kind": "shed", "file": file, "depth": size.x, "length": size.z, "height": size.y, "side": side, "wall": wall}})
	# Its walls are solids too wide for `_open` to find the floor between.
	_add_marker("spawn_cache", base + Vector3(side * 2.0, 0, 0))


## A size as a file name's part: decimetres, "95x160x101".
static func _size_key(size: Vector3) -> String:
	return "%dx%dx%d" % [roundi(size.x * 10.0), roundi(size.y * 10.0), roundi(size.z * 10.0)]


## What Blender models for this map (`tools/blender/game_buildings.gd` writes
## it out for `build_buildings.py`): each building's archetype, file name
## and size, once per file.
func building_models() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	var entries: Array = []
	for b: Dictionary in _buildings:
		if b.has("model"):
			entries.append(b["model"])
	for stack: Array in _stacks:
		entries.append(stack[1])
	if not _steel.is_empty():
		entries.append(_works_steel())
	for entry: Dictionary in entries:
		if not seen.has(entry["file"]):
			seen[entry["file"]] = true
			out.append(entry)
	return out


## The heading a wreck has when its nose points along `dir`.
func _facing(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)


func _site_at(at: Vector2, margin: float) -> bool:
	for site: Dictionary in SITES:
		if at.distance_to(site["at"]) < float(site["radius"]) + margin:
			return true
	return false


## The open spot nearest `at` that is clear of every pad, site and trench,
## reserved as a pad of `radius` so nothing else lands on it.
func _clear_spot(at: Vector2, radius: float) -> Vector2:
	var best := at
	for ring in 16:
		var found := false
		for step in maxi(ring * 6, 1):
			var spot := at + Vector2.from_angle(TAU * step / maxf(ring * 6.0, 1.0)) * ring * 3.0
			if _spot_clear(spot, radius):
				best = spot
				found = true
				break
		if found:
			break
	_pads.append({"at": best, "radius": radius, "height": _rolling(best.x, best.y), "soft": true})
	return best


func _spot_clear(at: Vector2, radius: float) -> bool:
	if maxf(absf(at.x), absf(at.y)) > FIELD - 20.0:
		return false
	if _in_works(at, radius):
		return false
	if _road_distance(at) < radius * 0.7 + ROAD_CLEAR:
		return false
	for pad in _pads:
		if at.distance_to(pad["at"]) < float(pad["radius"]) * (1.0 if pad.get("soft", false) else 1.5) + radius:
			return false
	for line in _trenches:
		for i in line.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])) < radius * 0.7 + 5.0:
				return false
	return true


## The skirmish lines' posts: on the fire step of each front trench, just
## behind the sandbags on its lip, every `LINE_POST_EVERY` along it, each
## the army's whose half of the field it is on. Laid after the sandbags, so
## those stand where they were. The lines take turns in the list, so an
## army that mans only a few posts spreads them along its front.
func _add_line_posts() -> void:
	var lines: Array = []
	for index: int in FRONT_LINES:
		var line: PackedVector2Array = _trenches[index]
		var spots: Array[Vector2] = []
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var along := (b - a).normalized()
			var out := along.orthogonal()
			if out.dot(-(a + b) * 0.5) < 0.0:
				out = -out
			var d := LINE_POST_EVERY * 0.5
			while d < a.distance_to(b):
				var spot := a + along * d + out * 3.5
				if absf(spot.x) > LINE_POST_MIDDLE and _road_distance(spot) > ROAD_CLEAR:
					spots.append(spot)
				d += LINE_POST_EVERY
		lines.append(spots)
	var left := true
	var n := 0
	while left:
		left = false
		for spots: Array in lines:
			if n < spots.size():
				left = true
				var spot: Vector2 = spots[n]
				var post := _add_marker("line_post", _ground(spot))
				post.set_meta("faction", "legion" if spot.x < 0.0 else "tide")
		n += 1


## The front lines, dug in: sandbag walls along the lips of the trenches
## facing no man's land, with gaps to climb out through, and a row of tank
## traps out in front. Placed along the trench lines, not drawn at random,
## and kept clear of every marker and solid already down. False if the map
## went meanwhile.
func _fortify_front() -> bool:
	var keep_clear: Array[Vector2] = []
	for node in get_children():
		if node is Marker3D or node is Depot:
			keep_clear.append(Vector2(node.position.x, node.position.z))
	var clear := func(spot: Vector2, room: float) -> bool:
		if _road_distance(spot) < ROAD_CLEAR + room:
			return false
		for site: Dictionary in SITES:
			if spot.distance_to(site["at"]) < float(site["radius"]) * 0.8:
				return false
		for pad in _pads:
			if not pad.get("soft", false) and spot.distance_to(pad["at"]) < float(pad["radius"]) + room:
				return false
		for mark in keep_clear:
			if spot.distance_to(mark) < room + 2.5:
				return false
		return not _stands_near(spot, room)
	for index: int in FRONT_LINES:
		var line: PackedVector2Array = _trenches[index]
		var walked := SANDBAG_EVERY * 0.5
		for i in line.size() - 1:
			if not await _pause():
				return false
			var a := line[i]
			var b := line[i + 1]
			var along := (b - a).normalized()
			var out := along.orthogonal()
			if out.dot(-(a + b) * 0.5) < 0.0:
				out = -out
			var length := a.distance_to(b)
			var yaw := atan2(along.x, along.y)
			# Sandbags on the lip toward the enemy.
			var d := walked
			while d < length:
				var spot := a + along * d + out * 5.2
				if clear.call(spot, 1.8):
					var base := terrain.on_ground(spot.x, spot.y)
					var wall := _box(Vector3(3.4, 1.0 + 0.6, 0.9), base + Vector3(0, 0.5 - 0.3, 0), WALL)
					wall.rotation.y = yaw
					wall.set_meta("cover", "sandbag")
					_cover_pieces.append(wall)
				d += SANDBAG_EVERY
			walked = d - length
			# Tank traps out in front, every third one left out for a lane.
			var k := 0
			var t := TRAP_EVERY * 0.5
			while t < length:
				var spot := a + along * t + out * TRAP_OFFSET
				if k % 3 != 2 and clear.call(spot, 1.2):
					var base := terrain.on_ground(spot.x, spot.y)
					var trap := _box(Vector3(1.5, 1.2, 1.5), base + Vector3(0, 0.5, 0), HULL)
					trap.rotation.y = yaw + 0.4 * k
					trap.set_meta("cover", "trap")
					_cover_pieces.append(trap)
				k += 1
				t += TRAP_EVERY
	return true


## A jump ramp facing `yaw`, with a bike marker parked at `park`.
func _add_ramp_lot(center: Vector3, yaw: float, park: Vector3) -> void:
	var angle := deg_to_rad(RAMP_ANGLE_DEG)
	var thickness := 0.4
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	body.collision_mask = 0
	# Sit the low end flush with the ground; the high end lifts toward -Z.
	body.position = center + Vector3(0, RAMP_LENGTH * 0.5 * sin(angle) - thickness * 0.5 * cos(angle), 0)
	body.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, angle)
	var size := Vector3(4.0, thickness, RAMP_LENGTH)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = Look.surface("metal", {"tint": Color(0.75, 0.55, 0.3), "scale": 0.5})
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = mesh
	body.add_child(mesh_node)
	nav_region.add_child(body)
	# Parked off the road behind the low end, pointing up the ramp.
	var marker := _add_marker("spawn_vehicle", park)
	marker.rotation.y = yaw


## A depot whose uplink terminal stands on the `back` side of its pad (a
## direction on the ground; zero leaves it on the +Z side).
func _add_depot(at: Vector3, back := Vector2.ZERO) -> void:
	var zone := Depot.new()
	zone.add_to_group("depot")
	zone.position = at + Vector3(0, 2.0, 0)
	if back != Vector2.ZERO:
		zone.rotation.y = atan2(back.x, back.y)
	add_child(zone)


func _add_marker(group: String, at: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.add_to_group(group)
	marker.position = at
	add_child(marker)
	_markers.append(marker)
	return marker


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
	nav_region.add_child(body)
	_stand(Vector2(at.x, at.z), Vector2(size.x, size.z).length() * 0.5)
	return body


## Notes something solid standing at `at`, `reach` metres out from it.
func _stand(at: Vector2, reach: float) -> void:
	var far := Vector2.ONE * (reach + SOLID_ROOM)
	var low := Vector2i(((at - far) / SOLID_SQUARE).floor())
	var high := Vector2i(((at + far) / SOLID_SQUARE).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			(_solids_in.get_or_add(Vector2i(x, y), []) as Array).append(_solids.size())
	_solids.append({"at": at, "reach": reach})


## Whether anything solid stands within `room` metres (`SOLID_ROOM` at
## most) of `at`.
func _stands_near(at: Vector2, room: float) -> bool:
	for i: int in _solids_in.get(Vector2i((at / SOLID_SQUARE).floor()), []):
		var solid := _solids[i]
		if at.distance_to(solid["at"]) < float(solid["reach"]) + room:
			return true
	return false


## The ground at the open spot nearest to `at`: clear of every wall and wreck
## built so far, with `room` metres to spare.
func _open(at: Vector2, room := 1.2) -> Vector3:
	for ring in 12:
		for step in maxi(ring * 6, 1):
			var spot := at + Vector2.from_angle(TAU * step / maxf(ring * 6.0, 1.0)) * ring * 1.5
			if not _stands_near(spot, room):
				return _ground(spot)
	return _ground(at)


# --- Dressing ---------------------------------------------------------------------

## Everything below is decoration: no collision, nothing the game depends on.
func _dress() -> void:
	if not Look.enabled:
		return
	# Built a slice at a time while the lane between worlds covers the view
	# (`Look.dressing`), each step in turn, so `_art_rng` runs in order.
	var art := Look.dressing(self)
	for step: Callable in [_dress_buildings, _dress_rooftops, _dress_field, _dress_fires, _dress_screens, _dress_core, _dress_forge, _dress_wrecks, _dress_cover, _dress_walls, _dress_clutter, _dress_scrap, _dress_scars, _dress_cracks, _dress_roads, _dress_outposts, _dress_drifts, _dress_works, _dress_patches, _dress_horizon, _dress_lights, _dress_stains]:
		if not await Look.breathe(art):
			return
		await step.call(art)
	Look.dressed(art)


## What use and war left on the hard surfaces: oil, tyre marks and blast burns
## down the Works' street, rust and soot run down the halls' and the field
## buildings' walls, burns where they were hit, and oil in the gate yards.
## Decals, so they bend over whatever is there and cost no draw. Its own RNG.
func _dress_stains(art: Node3D) -> void:
	SurfaceDetail.mark(self)
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 131
	var level := _works_level()
	var street := func(kind: String, size: Vector2, turn: float, strength: float) -> void:
		var at := Vector3(rng.randf_range(-WORKS_STREET + 2.0, WORKS_STREET - 2.0), level, rng.randf_range(WORKS_TO + 3.0, WORKS_FROM - 3.0))
		SurfaceDetail.stain(art, kind, at, Vector3.UP, size, turn, strength)
	for i in 5:
		street.call("oil", Vector2.ONE * rng.randf_range(2.0, 4.0), rng.randf() * TAU, 0.95)
	# Most of it where the lamps under the walks and gantries catch its gloss.
	for z: float in range(int(WORKS_TO) + 7, int(WORKS_FROM), 14):
		var spot := Vector3((WORKS_STREET - 2.5) * (1.0 if rng.randf() < 0.5 else -1.0), level, z + rng.randf_range(-2.0, 2.0))
		SurfaceDetail.stain(art, "oil", spot, Vector3.UP, Vector2.ONE * rng.randf_range(3.0, 5.0), rng.randf() * TAU, 0.95)
	for i in 6:
		street.call("skid", Vector2(rng.randf_range(2.6, 3.2), rng.randf_range(7.0, 10.0)), rng.randf_range(-0.3, 0.3), 0.8)
	for i in 6:
		street.call("scorch", Vector2.ONE * rng.randf_range(4.0, 7.5), rng.randf() * TAU, 0.95)
	for b: Dictionary in _buildings:
		if not await Look.breathe(art):
			return
		_stain_building(art, b, rng)
	for i in PLAYER_SPAWNS:
		var out := Vector2.from_angle(TAU * (i + 0.5) / PLAYER_SPAWNS)
		for k in 3:
			var spot := out * (SPAWN_RING + rng.randf_range(-6.0, 6.0)) + out.orthogonal() * rng.randf_range(-7.0, 7.0)
			SurfaceDetail.stain(art, "oil", terrain.on_ground(spot.x, spot.y), Vector3.UP, Vector2.ONE * rng.randf_range(1.6, 2.8), rng.randf() * TAU, 0.85)


## A building's stains: on the street face of a hall, on two faces of a block.
func _stain_building(art: Node3D, b: Dictionary, rng: RandomNumberGenerator) -> void:
	var size: Vector3 = b["size"]
	var middle: Vector3 = b["center"]
	var faces: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	if b.get("shed", false):
		# Open to the street: what is on its floor shows.
		SurfaceDetail.stain(art, "oil", middle, Vector3.UP, Vector2.ONE * 3.2, rng.randf() * TAU, 0.95)
		return
	if b.get("works", false):
		faces = [Vector3(-signf(middle.x), 0, 0)]
	else:
		var first := rng.randi() % 4
		faces = [faces[first], faces[(first + 1 + rng.randi() % 3) % 4]]
	for face in faces:
		var along := Vector3(absf(face.z), 0, absf(face.x))
		var wide := size.dot(along)
		var front := middle + face * (size.dot(face.abs()) * 0.5)
		var works: bool = b.get("works", false)
		for k in maxi(1, roundi(wide / (6.0 if works else 9.0))):
			var tall := minf(rng.randf_range(3.5, 6.0), size.y * 0.7)
			var at := front + along * rng.randf_range(-0.38, 0.38) * wide + Vector3(0, size.y - 1.0 - tall * 0.5, 0)
			SurfaceDetail.stain(art, "rust" if rng.randf() < 0.45 else "soot", at, face, Vector2(rng.randf_range(2.8, 5.0), tall), 0.0, 0.9)
		for k in maxi(1, roundi(wide / 14.0)) if works else 1:
			var burn := minf(rng.randf_range(3.0, 5.5), size.y * 0.8)
			SurfaceDetail.stain(art, "scorch", front + along * rng.randf_range(-0.4, 0.4) * wide + Vector3(0, burn * rng.randf_range(0.4, 0.6), 0),
					face, Vector2(burn, burn), rng.randf() * TAU, 0.95)


## The Works dressed as a working district gone dark: a worn teal stripe under each
## roof, a few windows still lit over the street, glazing in the sawtooth
## teeth, hazard-striped kick plates and railings on the catwalks and
## gantries, work lights in the sheds, smoke from the stacks, and the crane
## striped with a warning lamp on top.
func _dress_works(art: Node3D) -> void:
	var level := _works_level()
	var teal := Look.trim("band")
	var hazard := Look.trim("hazard")
	var lit := Look.trim("orange")
	for i in WORKS_HALLS.size():
		var hall: Dictionary = WORKS_HALLS[i]
		var side: float = hall["side"]
		var depth: float = hall["depth"]
		var height: float = hall["height"]
		var length: float = float(hall["from"]) - float(hall["to"])
		var base := Vector3(side * (WORKS_STREET + depth * 0.5), level, (float(hall["from"]) + float(hall["to"])) * 0.5)
		if _hall_drawn(i):
			# The model has its own band, windows, glazing, lamps and stacks;
			# a shed's work light and the stacks' smoke are left to add.
			if hall.get("shed", false):
				art.add_child(_shed_light(base, depth, height, length))
				continue
			for k in int(hall.get("stacks", 0)):
				var corner := base + Vector3(side * (depth * 0.5 - 2.0), height, (length * 0.5 - 2.5) * (1.0 if k == 0 else -1.0))
				art.add_child(_smoke(corner + Vector3(0, 14.5, 0), 0.8))
			# The draws its lit windows made, so the dressing after it stays put.
			for row in int((height - WORKS_DECK - 2.5) / 3.0):
				for k in int(length / 4.0):
					_art_rng.randf()
			continue
		if hall.get("shed", false):
			# Work lights under the roof, and the open front's edge striped.
			art.add_child(_shed_light(base, depth, height, length))
			for k in 3:
				var at := base + Vector3(0, height - 0.9, (k - 1) * length * 0.3)
				art.add_child(_slab(Vector3(depth * 0.5, 0.12, 0.35), at, lit))
			art.add_child(_slab(Vector3(0.1, 0.5, length), base + Vector3(-side * depth * 0.5, height - 0.85, 0), hazard))
			continue
		art.add_child(_slab(Vector3(depth + 0.12, 0.3, length + 0.12), base + Vector3(0, height - 1.0, 0), teal))
		# Windows over the street, above the catwalk; most are dark now.
		var face := side * (WORKS_STREET - 0.03)
		var rows := int((height - WORKS_DECK - 2.5) / 3.0)
		for row in rows:
			var y := level + WORKS_DECK + 2.4 + row * 3.0
			var count := int(length / 4.0)
			for k in count:
				if _art_rng.randf() < 0.7:
					continue
				var z := base.z - length * 0.5 + (k + 0.5) * length / count
				art.add_child(_slab(Vector3(0.06, 0.9, 1.8), Vector3(face, y, z), lit))
		if hall["roof"] == "saw":
			var teeth := maxi(int(length / 6.0), 1)
			var step := length / teeth
			for k in teeth:
				var z0 := base.z + length * 0.5 - k * step
				art.add_child(_slab(Vector3(depth - 1.2, 1.3, 0.06), Vector3(base.x, level + height + 1.2, z0 - step - 0.03), teal))
		for k in int(hall.get("stacks", 0)):
			var corner := base + Vector3(side * (depth * 0.5 - 2.0), height, (length * 0.5 - 2.5) * (1.0 if k == 0 else -1.0))
			art.add_child(_slab(Vector3(2.4, 0.4, 2.4), corner + Vector3(0, 11.5, 0), teal))
			art.add_child(_smoke(corner + Vector3(0, 14.5, 0), 0.8))
	# The catwalks, gantries, stairs and crane: one model, or their boxes
	# with kick plates and railings.
	var deck := level + WORKS_DECK
	var steel := _dress_steel(art)
	if not steel:
		_rail_works(art, deck, hazard)
	# Work lamps under the catwalks and gantries, so the street under them
	# is lit, not a black band: a glowing fixture and a warm light each, no
	# shadows, faded out with distance.
	var fixture := Look.trim("orange")
	var under: Array[Vector3] = []
	for z: float in WORKS_GANTRIES:
		under.append(Vector3(0, deck - 0.45, z))
	for side: float in [-1.0, 1.0]:
		var from := -INF
		var to := INF
		for hall: Dictionary in WORKS_HALLS:
			if hall["side"] == side:
				from = maxf(from, hall["from"])
				to = minf(to, hall["to"])
		var lamps := maxi(int((from - to) / 14.0), 1)
		for k in lamps:
			under.append(Vector3(side * (WORKS_STREET - WORKS_WALK * 0.5), deck - 0.45, lerpf(to, from, (k + 0.5) / lamps)))
	# All the fixtures one mesh, one draw.
	var fixtures := []
	for at: Vector3 in under:
		fixtures.append([Vector3(0.9, 0.12, 0.35), Transform3D(Basis(), at)])
		var light := Look.lamp(Color(1.0, 0.64, 0.36), 4.0, 11.0)
		light.distance_fade_enabled = true
		light.distance_fade_begin = Look.BUILDING_LIGHT_FADE
		light.distance_fade_length = 20.0
		light.position = at + Vector3(0, -0.4, 0)
		art.add_child(light)
		_lights.street_lamp(at + Vector3(0, -0.06, 0), at.y - level)
	var lamps_drawn := MeshInstance3D.new()
	lamps_drawn.mesh = MeshArrays.mesh_of(MeshArrays.blocks(fixtures))
	lamps_drawn.material_override = fixture
	lamps_drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(lamps_drawn)
	# The crane: striped beams, a band round each leg, a hook hanging over
	# the crossroads and a warning lamp that can be seen across the field.
	var cross_z := (WORKS_CROSS.x + WORKS_CROSS.y) * 0.5
	var span_x := WORKS_STREET + 3.0
	for sz: float in [] if steel else [-1.0, 1.0]:
		art.add_child(_slab(Vector3(span_x * 2.0, 0.5, 1.45), Vector3(0, level + 21.0, cross_z + sz * 3.5), hazard))
		for sx: float in [-1.0, 1.0]:
			art.add_child(_slab(Vector3(1.35, 0.3, 1.35), Vector3(sx * span_x, level + 7.0, cross_z + sz * 3.5), teal))
	if not steel:
		art.add_child(_slab(Vector3(0.08, 9.0, 0.08), Vector3(-2.5, level + 13.0, cross_z), WORKS_METAL))
		art.add_child(_slab(Vector3(1.0, 0.9, 0.7), Vector3(-2.5, level + 8.2, cross_z), hazard, true))
	var warn := _slab(Vector3(0.5, 0.5, 0.5), Vector3(span_x, level + 21.6, cross_z), Look.trim("beacon"))
	art.add_child(warn)



## The railed edges of the Works' second storey at height `deck`, each from
## one end to the other: the street edge of both catwalks and both sides of
## each gantry.
func _works_rails(deck: float) -> Array[PackedVector3Array]:
	var rails: Array[PackedVector3Array] = []
	for side: float in [-1.0, 1.0]:
		var from := -INF
		var to := INF
		for hall: Dictionary in WORKS_HALLS:
			if hall["side"] == side:
				from = maxf(from, hall["from"])
				to = minf(to, hall["to"])
		var x := side * (WORKS_STREET - WORKS_WALK) - side * 0.05
		# The rail breaks where a gantry joins.
		var cuts: Array[float] = [to]
		for z: float in WORKS_GANTRIES:
			cuts.append(z - 1.5)
			cuts.append(z + 1.5)
		cuts.append(from)
		cuts.sort()
		for k in range(0, cuts.size(), 2):
			rails.append(PackedVector3Array([Vector3(x, deck, cuts[k]), Vector3(x, deck, cuts[k + 1])]))
	for z: float in WORKS_GANTRIES:
		for sz: float in [-1.0, 1.0]:
			var w := WORKS_STREET - WORKS_WALK
			rails.append(PackedVector3Array([Vector3(-w, deck, z + sz * 1.45), Vector3(w, deck, z + sz * 1.45)]))
	return rails


## Kick plates and railings as plain slabs, where the steel has no model.
func _rail_works(art: Node3D, deck: float, hazard: Material) -> void:
	for rail in _works_rails(deck):
		var a := rail[0]
		var b := rail[1]
		var along := b - a
		var mid := (a + b) * 0.5
		var span := Vector3(absf(along.x), 0, absf(along.z))
		var thin := Vector3(0.06, 0, 0.06)
		art.add_child(_slab(Vector3(maxf(span.x, 0.06), 0.3, maxf(span.z, 0.06)), mid + Vector3(0, 0.15, 0), hazard))
		art.add_child(_slab(Vector3(maxf(span.x, thin.x), 0.07, maxf(span.z, thin.z)), mid + Vector3(0, 1.05, 0), WORKS_METAL))
		var posts := maxi(int(along.length() / 2.5), 1)
		for k in posts + 1:
			art.add_child(_slab(Vector3(0.07, 1.05, 0.07), a.lerp(b, float(k) / posts) + Vector3(0, 0.52, 0), WORKS_METAL))


## The Works' steel as Blender models it (`steel.py`): every solid box it
## stands in for, in metres from the crossroads at the street's level.
func _works_steel() -> Dictionary:
	var level := _works_level()
	var cross_z := (WORKS_CROSS.x + WORKS_CROSS.y) * 0.5
	var from_here := Vector3(0, level, cross_z)
	var entry := {"kind": "steel", "file": STEEL_MODEL, "deck": WORKS_DECK, "decks": [], "rails": [], "stairs": [], "legs": [], "beams": []}
	var reach := AABB()
	for body in _steel:
		var size := _box_size(body)
		var at := body.position - from_here
		var lo := at - size * 0.5
		var hi := at + size * 0.5
		var box := [lo.x, lo.y, lo.z, hi.x, hi.y, hi.z]
		reach = reach.merge(AABB(at, Vector3.ZERO).grow(0.01)).merge((Transform3D(body.basis, at) * AABB(-size * 0.5, size)))
		if body.has_meta("works_stair"):
			var side := signf(at.x)
			entry["stairs"].append([side, side * (WORKS_STREET + 12.0), side * WORKS_STREET, at.z, WORKS_WALK])
		elif body.has_meta("works_crane"):
			entry["beams"].append(box)
		elif body.basis != Basis.IDENTITY:
			entry["girder"] = [at.x, at.y, at.z, size.x, size.y, size.z, body.rotation.y]
		elif size.y > 10.0:
			entry["legs"].append(box)
		elif size.y > 1.0:
			entry["trolley"] = box
		else:
			entry["decks"].append([lo.x, hi.x, lo.z, hi.z])
	for rail in _works_rails(WORKS_DECK):
		entry["rails"].append([rail[0].x, rail[0].z - cross_z, rail[1].x, rail[1].z - cross_z])
	# Its solids' reach, for the model's test: evened up about the middle.
	entry["w"] = maxf(-reach.position.x, reach.end.x) * 2.0
	entry["d"] = maxf(-reach.position.z, reach.end.z) * 2.0
	entry["h"] = reach.end.y
	return entry


## Draws the Works' steel by its model, its boxes left only as its shadow.
## False when there is no model, so the boxes are dressed instead.
func _dress_steel(art: Node3D) -> bool:
	var looks := _building_looks(STACK_LOOK)
	var model := Look.building_model(BUILDINGS + STEEL_MODEL + ".glb", looks)
	if model == null:
		return false
	model.position = Vector3(0, _works_level(), (WORKS_CROSS.x + WORKS_CROSS.y) * 0.5)
	art.add_child(model)
	for body in _steel:
		(body.get_child(1) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	return true


## The buildings Blender modelled (`BUILDINGS`): each drawn by its model,
## its solid box (and a sawtooth's teeth, a stack's box) kept only for the
## sun's shadow, one plain draw a split where the model's detail would be
## many. A building whose model is missing keeps its dressed box.
func _dress_buildings(art: Node3D) -> void:
	for b: Dictionary in _buildings:
		if not b.has("model"):
			continue
		var model := Look.building_model(BUILDINGS + str(b["model"]["file"]) + ".glb", _building_looks(b))
		if model == null:
			continue
		if not await Look.breathe(art):
			return
		model.position = b["center"]
		# The rooms seen through its windows stand a storey high, as the
		# model's floors do (`block.py`); a hall or shed is one tall room.
		var size: Vector3 = b["size"]
		var storey := size.y
		if b["model"]["kind"] == "block":
			storey = size.y / maxf(1.0, roundf(size.y / 3.3))
		for found in model.find_children("*", "MeshInstance3D", true, false):
			(found as GeometryInstance3D).set_instance_shader_parameter("storey", storey)
		art.add_child(model)
		b["drawn"] = true
		var shadows: Array = [b["body"]]
		shadows.append_array(b.get("saw", []))
		shadows.append_array(b.get("shadows", []))
		for body: Variant in shadows:
			if is_instance_valid(body):
				var shadow := (body as Node).get_child(1) as MeshInstance3D
				shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	# The stacks are all alike: drawn together, a draw a material for all.
	var placed: Array[Transform3D] = []
	for stack: Array in _stacks:
		placed.append(Transform3D(Basis.IDENTITY, (stack[0] as Node3D).position - Vector3(0, 7.0, 0)))
	var stacks := Look.building_field(BUILDINGS + str(STACK_MODEL["file"]) + ".glb", placed, _building_looks(STACK_LOOK)) if not placed.is_empty() else null
	if stacks != null:
		art.add_child(stacks)
		for stack: Array in _stacks:
			var body: StaticBody3D = stack[0]
			body.get_child(1).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


## A modelled building's own walls: its concrete (or brick) in its own shade.
func _building_looks(b: Dictionary) -> Dictionary:
	# The scans carry their own colour, so the box's grey shade is only
	# leaned on lightly: a darker or paler wall, never a painted one.
	var shade: float = (b["tint"] as Color).v
	var tint := Color(0.86, 0.79, 0.7) * Color.WHITE.lerp(Color(shade, shade, shade), 0.35)
	var facade := _facade(b)
	var walls := {"tint": tint, "grime": 1.0, "snow": 0.85, "snow_color": ROOF_ASH, "masked": true}
	if facade != "brick_old":
		walls["under"] = "brick_old"
	return {
		# Its wear is painted in the model's vertices (`weathered.py`): the
		# render has come off old brick in patches, brick only gone dirty.
		"concrete": Look.surface(facade, walls),
		"concrete_dark": Look.surface("concrete_weathered", {"tint": tint * 0.6, "grime": 1.0, "snow": 0.85, "snow_color": ROOF_ASH, "masked": true}),
		# A hall's steel is mostly its roller shutters: ribbed cladding.
		"metal": Look.surface("cladding" if b.get("works", false) else "steel_rust",
				{"tint": Color(0.75, 0.7, 0.66), "grime": 0.6, "snow": 0.8, "snow_color": ROOF_ASH, "masked": true}),
		"trim": Look.trim("band"),
	}


## Which scanned wall a modelled building wears: the Works' halls are bare
## weathered concrete; a low brick block old brick; the rest, by where they
## stand, weathered concrete or old brick.
func _facade(b: Dictionary) -> String:
	if b.get("works", false):
		return "concrete_weathered"
	if b["kind"] == "brick":
		return "brick_old"
	var at: Vector3 = b["center"]
	return ["concrete_weathered", "brick_old"][absi(int(at.x * 7.0 + at.z * 13.0)) % 2]


## The work light under a shed's roof.
func _shed_light(base: Vector3, depth: float, height: float, length: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.62, 0.32)
	lamp.light_energy = 2.2
	lamp.omni_range = maxf(depth, length) * 0.8
	lamp.position = base + Vector3(0, height - 1.6, 0)
	return lamp


## Whether the Works hall `i` (of `WORKS_HALLS`) is drawn by its model.
func _hall_drawn(i: int) -> bool:
	for b: Dictionary in _buildings:
		if b.get("hall", -1) == i:
			return b.get("drawn", false)
	return false


func _dress_rooftops(art: Node3D) -> void:
	for b in _buildings:
		if b.get("wreck", false) or b.get("landmark", false) or b.has("saw") or b.get("drawn", false):
			continue
		var size: Vector3 = b["size"]
		var top: Vector3 = b["center"] + Vector3(0, size.y, 0)
		if size.x < 4.0:
			continue
		# A parapet so roofs do not end in a knife edge.
		var rim := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(size.x + 0.3, 0.35, size.z + 0.3)
		mesh.material = WALL
		rim.mesh = mesh
		rim.position = top + Vector3(0, -0.1, 0)
		art.add_child(rim)


## Litter of a long war, left where people were: kit behind the cover they
## held. The tents and dug-in guns are solids (`_build_field_kit`).
func _dress_field(art: Node3D) -> void:
	var litter := ["GasCan.glb", "PropaneTank.glb", "Trashcan.glb", "Backpack.glb", "Computer.glb", "Support.glb"]
	for spot in _cover_spots:
		if not await Look.breathe(art):
			return
		if _art_rng.randf() < 0.5:
			continue
		var file: String = litter[_art_rng.randi() % litter.size()]
		var p := Look.prop(file, _art_rng.randf_range(0.5, 0.9), 0.9)
		p.position = spot
		p.rotation.y = _art_rng.randf() * TAU
		art.add_child(p)


## The core reads as dangerous from across the field: molten slag pooled
## between the works, a red glow under the smoke and heat haze over it all.
## Decoration only; the burn itself is `hazard_at` in the world.
func _dress_core(art: Node3D) -> void:
	# Every puddle's crust in one mesh and all their slag in another: two
	# draws for the lot, not two a puddle.
	var crusts := SurfaceTool.new()
	var slag := SurfaceTool.new()
	for st: SurfaceTool in [crusts, slag]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
	for i in 16:
		var at := Vector2.from_angle(_art_rng.randf() * TAU) * _art_rng.randf_range(8.0, CORE_RADIUS - 6.0)
		if _under_building(at, 5.0):
			continue
		var width := _art_rng.randf_range(2.5, 5.5)
		var stretch := _art_rng.randf_range(0.5, 1.0)
		var turn := _art_rng.randf() * TAU
		# A puddle, never a disc: a ragged edge, a ring of cooled black
		# crust round it, and the slag inside crusting over in seams.
		var shape := RandomNumberGenerator.new()
		shape.seed = hash(at)
		var ground := _ground(at)
		var lay := Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(1.0, 1.0, stretch)), ground)
		_add_puddle(crusts, lay.translated(Vector3(0, 0.05, 0)), width * 1.3, shape)
		_add_puddle(slag, lay.translated(Vector3(0, 0.08, 0)), width, shape)
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.42, 0.15)
		glow.light_energy = 1.6
		glow.omni_range = width * 3.0
		glow.position = ground + Vector3(0, 1.2, 0)
		art.add_child(glow)
	for pair: Array in [[crusts, Look.trim("scorch")], [slag, Look.trim("molten")]]:
		var pools := MeshInstance3D.new()
		pools.mesh = (pair[0] as SurfaceTool).commit()
		pools.material_override = pair[1]
		pools.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(pools)
	for i in 4:
		var at := Vector2.from_angle(TAU * i / 4.0 + 0.4) * CORE_RADIUS * 0.6
		art.add_child(_smoke(_ground(at) + Vector3(0, 1.0, 0), 5.0))
	# The rim of the core: a line of glowing cracks you see before you cross it,
	# each laid on the ground where it lies.
	var scorch := StandardMaterial3D.new()
	scorch.albedo_color = Color(0.08, 0.04, 0.03)
	scorch.emission_enabled = true
	scorch.emission = Color(0.9, 0.24, 0.05)
	scorch.emission_energy_multiplier = 1.2
	var crack := BoxMesh.new()
	crack.size = Vector3(0.7, 0.12, 3.2)
	crack.material = scorch
	for k in 72:
		var angle := TAU * k / 72.0 + _art_rng.randf_range(-0.01, 0.01)
		var at := Vector2.from_angle(angle) * CORE_RADIUS
		if _blocked(at):
			continue
		var piece := MeshInstance3D.new()
		piece.mesh = crack
		piece.position = _ground(at) + Vector3(0, 0.02, 0)
		piece.rotation.y = -angle
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(piece)


## Adds to `st` a flat puddle `radius` across at most, laid by `lay`, its
## edge ragged: a fan of points round the middle, each its own way out,
## smoothed with its neighbours so it reads as poured, not torn.
func _add_puddle(st: SurfaceTool, lay: Transform3D, radius: float, rng: RandomNumberGenerator) -> void:
	var points := 22
	var reach: Array[float] = []
	for k in points:
		reach.append(rng.randf_range(0.6, 1.0))
	var rim: Array[Vector3] = []
	for k in points:
		var a := TAU * k / points
		var r := (reach[k] * 2.0 + reach[(k + points - 1) % points] + reach[(k + 1) % points]) * 0.25 * radius
		rim.append(lay * Vector3(cos(a) * r, 0, sin(a) * r))
	for k in points:
		# Clockwise seen from above, so the face looks up.
		st.add_vertex(lay.origin)
		st.add_vertex(rim[k])
		st.add_vertex(rim[(k + 1) % points])


## Gate outposts read as a sheltered yard without any overlay: an iron gate
## with its name and rule on the sign's outer face and what waits outside on
## the inner one, caged lamps on the posts and along the walls, all in a calm
## green; and the line where the bubble ends, laid across the gate's mouth
## between two striped bollards. The line follows the bubble's own radius, so
## crossing it is exactly where protection stops. Everything but the words
## and the bollards is one mesh an outpost (`BURIED`).
func _dress_outposts(art: Node3D) -> void:
	var green := Color(0.4, 1.0, 0.6)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = green * 0.2
	glow.emission_enabled = true
	glow.emission = Color(0.16, 1.0, 0.42)
	glow.emission_energy_multiplier = 0.85
	var looks := BURIED.looks(ASH, glow)
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 71
	var height := func(x: float, z: float) -> float: return terrain.height_at(x, z)
	for node in get_children():
		if not node.is_in_group("outpost"):
			continue
		if not await Look.breathe(art):
			return
		var at := Vector2(node.position.x, node.position.z)
		var dir := at.normalized()
		var ortho := dir.orthogonal()
		var turn := Basis(Vector3.UP, atan2(dir.x, dir.y))
		var title := str(node.get_meta("name", "Outpost")).to_upper()
		var radius := float(node.get_meta("radius", OUTPOST_RADIUS))
		var kit := KitMesh.new()
		# The gate: riveted iron over the posts' and beam's boxes, a caged
		# lamp on each post.
		var beam := _gate_beam_at(at, dir)
		for side: float in [-1.0, 1.0]:
			var post := _ground(at - dir * (radius + 0.6) + ortho * side * BURIED.POST_APART)
			BURIED.gate_post(kit, post, turn, 6.5)
			BURIED.bag_ring(kit, post, turn, rng)
			var lamp := Look.lamp(green, 2.0, 14.0)
			lamp.position = post + Vector3(0, 7.0, 0)
			art.add_child(lamp)
			_lights.post_lamp(lamp.position)
		BURIED.gate_beam(kit, beam, turn)
		_lights.gate(art, beam, turn)
		# Its words, painted on the plate. Outside (facing the field, -dir)
		# and inside (facing the yard, +dir).
		for face: Array in [
				[-dir, "SAFE ZONE · WEAPONS LOCKED"],
				[dir, "LEAVING SAFE ZONE · WEAPONS FREE PAST THE LINE"]]:
			var normal: Vector2 = face[0]
			var yaw := atan2(normal.x, normal.y)
			var front := beam + Vector3(normal.x, 0, normal.y) * (BURIED.SIGN.z * 0.5 + 0.01) - Vector3(0, BURIED.SIGN_DROP, 0)
			art.add_child(_gate_label(title, front + Vector3(0, 0.16, 0), yaw, 88, Color(0.42, 0.86, 0.6)))
			art.add_child(_gate_label(face[1], front + Vector3(0, -0.42, 0), yaw, 21, Color(0.62, 0.8, 0.68)))
		# The yard's walls, and a green lamp on every other one.
		for body: StaticBody3D in _yard_walls:
			var spot := Vector2(body.position.x, body.position.z)
			if spot.distance_to(at) > radius + 4.0:
				continue
			var size := _box_size(body)
			BURIED.blast_wall(kit, body.position - Vector3(0, size.y * 0.5 - 1.0, 0), body.basis, size.x, rng)
			if absi(roundi((spot - at).angle() / (TAU / 12.0) - 0.5)) % 2 == 0:
				var inward := (at - spot).normalized()
				var lamp_at := body.position + Vector3(inward.x, 0, inward.y) * 0.42 + Vector3(0, size.y * 0.5 - 0.35, 0)
				kit.add_box("glow", Vector3(0.6, 0.14, 0.12), Transform3D(body.basis, lamp_at))
				kit.add_box("iron", Vector3(0.7, 0.05, 0.2), Transform3D(body.basis, lamp_at + Vector3(0, 0.11, 0)))
				_lights.wall_lamp(lamp_at)
		# The line where the bubble ends, across the open gate, between two
		# striped bollards.
		var reach := deg_to_rad(32.0)
		var middle := (-dir).angle()
		var line := PackedVector2Array()
		for k in 29:
			line.append(at + Vector2.from_angle(middle - reach + 2.0 * reach * k / 28.0) * radius)
		BURIED.ground_line(kit, "glow", line, 0.2, 0.17, height)
		for end: float in [-1.0, 1.0]:
			var foot := _ground(at + Vector2.from_angle(middle + end * (reach + 0.04)) * radius)
			var pole := art_box(Vector3(0.35, 1.3, 0.35), foot + Vector3(0, 0.6, 0), looks["hazard"], turn)
			pole.set_meta("walk_through", "a slim emitter post marking the line")
			art.add_child(pole)
			kit.add_box("glow", Vector3(0.28, 0.08, 0.28), Transform3D(turn, foot + Vector3(0, 1.29, 0)))
		# What years of coming and going left on the way out.
		var way := -dir
		BURIED.duckboard(kit, at + way * 7.5 + ortho * 2.2, way.rotated(0.35), 2.8, height, rng)
		BURIED.duckboard(kit, at + way * 9.6 - ortho * 1.2, way.rotated(-0.2), 3.0, height, rng)
		BURIED.duckboard(kit, at + way * 21.0 + ortho * 1.6, way.rotated(0.5), 2.8, height, rng)
		BURIED.duckboard(kit, at + way * 38.0 - ortho * 2.6, way.rotated(-0.4), 3.2, height, rng)
		for k in 7:
			var side := -1.0 if k % 2 == 0 else 1.0
			var spot := at + way * rng.randf_range(16.0, 42.0) + ortho * side * rng.randf_range(6.0, 13.0)
			BURIED.wire(kit, _ground(spot), rng.randf() * TAU, rng.randf_range(1.6, 3.2), rng)
		for k in 4:
			BURIED.cable(kit, at + way * rng.randf_range(2.0, 34.0) + ortho * rng.randf_range(-6.0, 6.0),
					way.rotated(rng.randf_range(-1.4, 1.4)), rng.randf_range(2.5, 5.0), height, rng)
		for k in 5:
			BURIED.casings(kit, at + way * rng.randf_range(4.0, 40.0) + ortho * rng.randf_range(-5.0, 5.0), 7, height, rng)
		var clad := await kit.raised(art, "Outpost" + title.to_pascal_case(), looks, [], true)
		if clad == null:
			return
		art.add_child(clad)
		for body: StaticBody3D in _yard_boxes + _yard_walls:
			if Vector2(body.position.x, body.position.z).distance_to(at) < radius + 4.0:
				(body.get_child(1) as MeshInstance3D).visible = false


## A plain dressed box, turned by `turn`.
func art_box(size: Vector3, at: Vector3, material: Material, turn: Basis) -> MeshInstance3D:
	var node := _slab(size, at, material)
	node.basis = turn
	return node


## Ash drifted against whatever stands: the yards' walls, the buildings, the
## burnt-out tanks and the barricades, all in one mesh wearing the ground's
## own ash (`BURIED.drift_arrays`), so it runs into the ground round it.
func _dress_drifts(art: Node3D) -> void:
	var feet := []
	for body in _walls + _yard_walls:
		var size := _box_size(body)
		feet.append_array(BURIED.box_feet(Vector2(body.position.x, body.position.z), Vector2(size.x, size.z + 0.4), body.rotation.y, 0.34, 1.7))
	for b: Dictionary in _buildings:
		if b.get("shed", false) or b.get("landmark", false):
			continue
		var size: Vector3 = b["size"]
		var center: Vector3 = b["center"]
		feet.append_array(BURIED.box_feet(Vector2(center.x, center.z), Vector2(size.x, size.z), 0.0, 0.34, 2.1))
	for wreck: Dictionary in _wrecks:
		if not wreck.has("at"):
			continue
		var base: Vector3 = wreck["at"]
		var size: Vector3 = wreck["size"]
		if int(wreck.get("kind", -1)) == 0:
			# The drawn tank is narrower than its hull's box.
			size.x *= 0.72
		feet.append_array(BURIED.box_feet(Vector2(base.x, base.z), Vector2(size.x, size.z), float(wreck.get("yaw", 0.0)), 0.34, 2.2))
	for piece in _cover_pieces:
		if piece.get_meta("cover", "") == "trap":
			continue
		var size := _box_size(piece)
		feet.append_array(BURIED.box_feet(Vector2(piece.position.x, piece.position.z), Vector2(size.x, size.z), piece.rotation.y, 0.26, 1.1).slice(2))
	# Worked out off the frame, as the scars are.
	var arrays: Variant = await Look.off_thread(art, BURIED.drift_arrays.bind(feet, terrain.height_reader(), LAYOUT_SEED + 73))
	if arrays == null or (arrays as Array).is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var ash := Planet.ground_material(planet)
	if ash is ShaderMaterial:
		ash = Look.copy_shader_material(ash)
		(ash as ShaderMaterial).set_shader_parameter("patch_amount", 2.0)
	mesh.surface_set_material(0, ash)
	var node := MeshInstance3D.new()
	node.name = "AshDrifts"
	node.mesh = mesh
	node.set_meta("walk_through", "loose ash lower than a step")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(node)


## The trails worn from each gate: from the yard out over the line, and on to
## the mouth of the Works where that is the way in, or off into the field.
func _gate_trails() -> Array:
	var out := []
	var mouth := Vector2(0, WORKS_FROM)
	for gate: Dictionary in OUTPOSTS:
		var dir := Vector2.from_angle(TAU * (int(gate["spawn"]) + 0.5) / PLAYER_SPAWNS)
		var at := dir * SPAWN_RING
		var side := dir.orthogonal()
		var path := PackedVector2Array([at + dir * 1.0 + side * 1.0, at - dir * 8.0, at - dir * 16.0 - side * 0.6, at - dir * 30.0 + side * 1.2])
		var branch := PackedVector2Array([at - dir * 24.0 - side * 0.5, at - dir * 36.0 + side * 9.0, at - dir * 52.0 + side * 12.0])
		if at.distance_to(mouth) < 90.0:
			var last := path[path.size() - 1]
			path.append_array(PackedVector2Array([last.lerp(mouth + Vector2(1.5, 8.0), 0.55) - dir * 3.0, mouth + Vector2(1.5, 3.0)]))
		else:
			path.append_array(PackedVector2Array([at - dir * 48.0 - side * 3.0, at - dir * 66.0 - side * 1.0]))
		for way: PackedVector2Array in [path, branch]:
			out.append({"path": way, "color": Color(0.255, 0.23, 0.2), "strength": 1.0, "lift": 0.13})
	return out


## The Works' field walls held against the front: windows boarded up, holes
## plated over and sandbags along their feet, one mesh for them all.
func _dress_patches(art: Node3D) -> void:
	var kit := KitMesh.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 79
	for hall: Dictionary in WORKS_HALLS:
		if hall.get("shed", false):
			continue
		var side: float = hall["side"]
		var size := Vector3(hall["depth"], hall["height"], float(hall["from"]) - float(hall["to"]))
		BURIED.patch_hall(kit, Vector3(side * (WORKS_STREET + size.x * 0.5), _works_level(), (float(hall["from"]) + float(hall["to"])) * 0.5), size, side, rng)
	var patches := await kit.raised(art, "WorksPatches", BURIED.looks(ASH, Look.trim("orange")))
	if patches != null:
		art.add_child(patches)


## One face of a gate sign: printed on the board, readable from its front only.
func _gate_label(text: String, at: Vector3, yaw: float, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.01
	label.outline_size = 0
	label.modulate = color
	label.double_sided = false
	# Painted on the plate, not a hologram.
	label.set_meta("holo", false)
	label.font = HoloText.font()
	label.position = at
	label.rotation.y = yaw
	return label


## Whether a point is within `margin` metres of a building's footprint.
func _under_building(at: Vector2, margin: float) -> bool:
	for b in _buildings:
		var size: Vector3 = b["size"]
		var c: Vector3 = b["center"]
		if absf(at.x - c.x) < size.x * 0.5 + margin and absf(at.y - c.z) < size.z * 0.5 + margin:
			return true
	return false


## Some wrecks still burn: a fire, its light, and smoke that leans downwind.
func _dress_fires(art: Node3D) -> void:
	var lit := 0
	for wreck in _wrecks:
		if not wreck["burning"]:
			continue
		var size: Vector3 = wreck["size"]
		var at: Vector3 = wreck["at"] + Vector3(_art_rng.randf_range(-1.0, 1.0), size.y * 0.7, _art_rng.randf_range(-1.0, 1.0))
		art.add_child(_smoke(at, size.x * 0.35))
		var fire := Look.prop("Bonfire.glb", 1.6, 0.3)
		fire.position = at
		art.add_child(fire)
		if lit < 16:
			lit += 1
			var glow := Look.lamp(Color(1.0, 0.45, 0.15), 7.0, 22.0)
			# The fire lights the smoke round it, so it burns through the haze.
			glow.light_volumetric_fog_energy = 7.0
			glow.position = at + Vector3(0, 1.2, 0)
			art.add_child(glow)


## The light along the way in (`LIGHTS`), once every lamp has stood: a wreck
## still hot by each gate's trail, then all the glows and beams in two draws.
func _dress_lights(art: Node3D) -> void:
	var gates := PackedVector2Array()
	for gate: Dictionary in OUTPOSTS:
		gates.append(Vector2.from_angle(TAU * (int(gate["spawn"]) + 0.5) / PLAYER_SPAWNS) * SPAWN_RING)
	for i in LIGHTS.smoulders(gates, _wrecks):
		var wreck: Dictionary = _wrecks[i]
		var at: Vector3 = wreck["at"] + Vector3(0, (wreck["size"] as Vector3).y * 0.6, 0)
		_lights.smoulder(art, at)
		# A thin dark wisp off it. The field's great plumes are fire-lit cards
		# 13 m wide: this near the trail they hung a red sheet over the view.
		var wisp := _smoke(at, 0.5)
		wisp.amount = 16
		(wisp.draw_pass_1 as QuadMesh).size = Vector2(4.5, 4.5)
		var ramp := ((wisp.process_material as ParticleProcessMaterial).color_ramp as GradientTexture1D).gradient
		ramp.set_color(0, Color(0.12, 0.08, 0.07, 0.0))
		ramp.set_color(1, Color(0.15, 0.1, 0.08, 0.5))
		ramp.set_color(2, Color(0.11, 0.08, 0.07, 0.35))
		art.add_child(wisp)
	_lights.hang(art, BURIED.looks(ASH, null)["iron"])


## The smoke screens (`_add_approach_cover`): a bank of thick oil smoke
## rolling low off a burning wreck, as wide and tall as the screen that
## hides people from bots (`SCREEN_RADIUS`, `SCREEN_HEIGHT`), so what a
## player sees through and what a bot sees through agree.
func _dress_screens(art: Node3D) -> void:
	for screen: Array in _screens:
		if not await Look.breathe(art):
			return
		art.add_child(_smoke_bank(screen[0], float(screen[1])))


func _smoke_bank(at: Vector3, radius: float) -> GPUParticles3D:
	var bank := GPUParticles3D.new()
	bank.name = "SmokeScreen"
	bank.amount = 56
	bank.lifetime = 9.0
	bank.preprocess = 9.0
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = radius * 0.7
	mat.direction = Vector3(0.2, 1, 0.1)
	mat.spread = 35.0
	mat.gravity = Vector3(0.25, 0.05, 0.1)
	mat.initial_velocity_min = 0.3
	mat.initial_velocity_max = 0.9
	mat.scale_min = 0.8
	mat.scale_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	mat.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(0.16, 0.15, 0.14, 0.0))
	fade.add_point(0.12, Color(0.16, 0.15, 0.14, 0.92))
	fade.add_point(0.75, Color(0.2, 0.19, 0.18, 0.85))
	fade.set_color(fade.get_point_count() - 1, Color(0.22, 0.21, 0.2, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	mat.color_ramp = fade_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 1.3, radius * 1.3)
	var draw := StandardMaterial3D.new()
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.vertex_color_use_as_albedo = true
	draw.albedo_texture = Look._soft_dot()
	quad.material = draw
	bank.process_material = mat
	bank.draw_pass_1 = quad
	bank.visibility_aabb = AABB(Vector3(-radius * 2.0, -2, -radius * 2.0), Vector3(radius * 4.0, SCREEN_HEIGHT * 2.0, radius * 4.0))
	bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bank.position = at + Vector3(0, radius * 0.45, 0)
	return bank


## Fire smoke drifting downwind. The air rising off a burning wreck leans
## with it: change its drift and `FIRE_AIR_LEAN` and `FIRE_AIR_BEND` follow.
func _smoke(at: Vector3, width: float) -> GPUParticles3D:
	var smoke := GPUParticles3D.new()
	smoke.amount = 36
	smoke.lifetime = 14.0
	smoke.preprocess = 14.0
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = width
	mat.direction = Vector3(0.35, 1, 0.12)
	mat.spread = 10.0
	mat.gravity = Vector3(0.5, 0.15, 0.2)
	mat.initial_velocity_min = 2.5
	mat.initial_velocity_max = 4.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	mat.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(0.9, 0.35, 0.1, 0.0))
	# sRGB (`Look.smoke_card`): fire-lit at the root, then a dark brown
	# that stands against the haze and still reads against the black sky.
	fade.add_point(0.06, Color(0.45, 0.2, 0.1, 0.6))
	fade.add_point(0.4, Color(0.2, 0.12, 0.09, 0.5))
	fade.set_color(fade.get_point_count() - 1, Color(0.12, 0.08, 0.07, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	mat.color_ramp = fade_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(13, 13)
	# Its ramp is read as the colours written, and a card fades in from 3 m
	# to 10 m from the camera so smoke never smears across the lens.
	quad.material = Look.smoke_card(3.0, 10.0)
	smoke.process_material = mat
	smoke.draw_pass_1 = quad
	smoke.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 90, 80))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.position = at
	return smoke


## True if a building or wreck covers `at`, or it is on a landmark.
func _blocked(at: Vector2) -> bool:
	for site: Dictionary in SITES:
		if at.distance_to(site["at"]) < float(site["radius"]):
			return true
	if _under_building(at, 1.0):
		return true
	for w in _wrecks:
		var c: Vector3 = w["at"]
		if at.distance_to(Vector2(c.x, c.z)) < 10.0:
			return true
	return false


## The Forge's boxes clad where it has no model: a teal band at the top of
## each tier, kit panels, a furnace mouth glowing on every face of the
## plinth, molten metal pouring down two faces and capped corner towers.
## False if the map went while it was being built.
func _clad_forge(art: Node3D, base: Vector3) -> bool:
	var y := -1.0
	var teal := Look.trim("teal")
	for tier: Vector2 in FORGE_TIERS:
		if not await Look.breathe(art):
			return false
		var height := tier.y + (1.0 if y < 0.0 else 0.0)
		y += height
		art.add_child(_slab(Vector3(tier.x + 0.64, 0.35, tier.x + 0.64), base + Vector3(0, y - 0.9, 0), teal))
	var plinth: Vector2 = FORGE_TIERS[0]
	var tower: Vector2 = FORGE_TIERS[1]
	# Clad in kit panels and posts, so it reads as built, not a plain block;
	# each face of the plinth left open in the middle for the furnace mouth.
	var kit := KitMesh.new()
	var clad_rng := RandomNumberGenerator.new()
	clad_rng.seed = LAYOUT_SEED + 23
	KIT_DRESS.forge(kit, base, FORGE_TIERS, FORGE_TOWER, FORGE_MOUTH, clad_rng)
	var forge_looks := KitMesh.trims(Color(0.66, 0.58, 0.52))
	forge_looks["dark"] = Look.surface("metal", {"tint": Color(0.46, 0.42, 0.39), "grime": 1.0, "scale": 0.08})
	forge_looks["glow"] = Look.trim("orange")
	var clad := await kit.raised(art, "ForgeClad", forge_looks, ["t1", "t2", "t3", "dark", "glow"])
	if clad == null:
		return false
	art.add_child(clad)
	art.add_child(_slab(Vector3(plinth.x + 0.64, 0.7, plinth.x + 0.64), base + Vector3(0, plinth.y - 1.6, 0), Look.trim("hazard")))
	for k in 4:
		if not await Look.breathe(art):
			return false
		var face := Vector3.FORWARD.rotated(Vector3.UP, k * PI * 0.5)
		var mouth := _slab(Vector3(FORGE_MOUTH.x, FORGE_MOUTH.y - 0.4, 0.2), base + face * (plinth.x * 0.5 + 0.05) + Vector3(0, (FORGE_MOUTH.y - 0.4) * 0.5, 0), Look.trim("orange"))
		mouth.rotation.y = k * PI * 0.5
		art.add_child(mouth)
		if k % 2 == 0:
			# The pour, beside the furnace mouth: down the tower, across the
			# plinth's roof and over its lip to the ground.
			var slag := Look.trim("slag")
			var aside := face.cross(Vector3.UP) * 2.6
			var parts := [
				[Vector3(1.5, tower.y - 4.0, 0.16), face * (tower.x * 0.5 + 0.24) + Vector3(0, plinth.y - 1.0 + (tower.y - 4.0) * 0.5, 0)],
				[Vector3(1.5, 0.25, (plinth.x - tower.x) * 0.5 + 0.3), face * ((plinth.x + tower.x) * 0.25 + 0.1) + Vector3(0, plinth.y - 0.85, 0)],
				[Vector3(1.6, plinth.y - 1.0, 0.16), face * (plinth.x * 0.5 + 0.24) + Vector3(0, (plinth.y - 1.0) * 0.5, 0)],
			]
			for part: Array in parts:
				var pour := _slab(part[0], base + aside + part[1], slag)
				pour.rotation.y = k * PI * 0.5
				art.add_child(pour)
	# Each corner tower capped, with a furnace slit near the top facing out.
	var corner := plinth.x * 0.5 - FORGE_TOWER.x * 0.5
	for sx: float in [-1.0, 1.0]:
		if not await Look.breathe(art):
			return false
		for sz: float in [-1.0, 1.0]:
			var top := base + Vector3(sx * corner, FORGE_TOWER.y - 1.0, sz * corner)
			art.add_child(_slab(Vector3(FORGE_TOWER.x + 0.8, 1.0, FORGE_TOWER.x + 0.8), top + Vector3(0, 0.3, 0), WALL, true))
			art.add_child(_slab(Vector3(FORGE_TOWER.x + 0.1, 0.3, FORGE_TOWER.x + 0.1), top + Vector3(0, -2.0, 0), teal))
			for out: Vector3 in [Vector3(sx, 0, 0), Vector3(0, 0, sz)]:
				var slit := _slab(Vector3(0.5, 3.0, 0.5), top + out * (FORGE_TOWER.x * 0.5) + Vector3(0, -5.0, 0), Look.trim("orange"))
				art.add_child(slit)
	return true


## The Forge dressed: its model (`FORGE_MODEL`) where there is one, else
## its boxes clad (`_clad_forge`); then a furnace glow before every face of
## the plinth, smoke from its shoulders and the red beacon on the needle.
func _dress_forge(art: Node3D) -> void:
	var base := _ground(FORGE_AT)
	var plinth: Vector2 = FORGE_TIERS[0]
	var tower: Vector2 = FORGE_TIERS[1]
	var y := -1.0
	for tier: Vector2 in FORGE_TIERS:
		y += tier.y + (1.0 if y < 0.0 else 0.0)
	# Its plate in the clad boxes' lighter steel, and the webs behind its
	# trusses a dark steel rather than black, so it reads under the red sky.
	var model := Look.building_model(BUILDINGS + FORGE_MODEL + ".glb", {
		"metal": Look.surface("metal", {"tint": Color(0.7, 0.62, 0.56), "grime": 0.7, "scale": 0.12}),
		"soot": Look.surface("metal", {"tint": Color(0.34, 0.3, 0.28), "grime": 1.0, "scale": 0.12}),
	})
	if model != null:
		Look.authored_lods(model, FORGE_LOD_SWITCH)
		model.position = base
		# The model casts its own shadow (the level drawn, a draw a material
		# a split): its boxes would bury its recesses in their shade, since
		# the model sinks into them as deep as 0.8 m at the furnace mouths.
		for found in model.find_children("*_LOD*", "GeometryInstance3D", true, false):
			(found as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		art.add_child(model)
		for body in _forge_bodies:
			(body.get_child(1) as Node3D).visible = false
	elif not await _clad_forge(art, base):
		return
	for k in 4:
		var face := Vector3.FORWARD.rotated(Vector3.UP, k * PI * 0.5)
		var glow := Look.lamp(Color(1.0, 0.45, 0.15), 4.0, 24.0)
		glow.position = base + face * (plinth.x * 0.5 + 3.0) + Vector3(0, 2.5, 0)
		art.add_child(glow)
	for side: float in [-1.0, 1.0]:
		if not await Look.breathe(art):
			return
		art.add_child(_smoke(base + Vector3(side * tower.x * 0.4, plinth.y + tower.y - 1.0, -side * tower.x * 0.4), 2.0))
	_beacon = _slab(Vector3(2.2, 2.2, 2.2), base + Vector3(0, y + 0.8, 0), Look.trim("beacon"))
	art.add_child(_beacon)
	# The halo that finds the beacon from the rim, through the smoke.
	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(16, 16)
	quad.material = Look.trim("halo")
	halo.mesh = quad
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Seen from anywhere on the map: never faded out with the small props.
	halo.visibility_range_end = FAR_SIGHT
	_beacon.visibility_range_end = FAR_SIGHT
	_beacon.add_child(halo)
	# The Forge lights the ground round it, warmest at its foot.
	var heat := Look.lamp(Color(1.0, 0.42, 0.14), 2.2, 70.0)
	heat.position = base + Vector3(0, 14.0, 0)
	art.add_child(heat)
	_lights.forge(base)
	# Two searchlights on opposite corner towers, sweeping the sky slowly.
	var reach := plinth.x * 0.5 - FORGE_TOWER.x * 0.5
	for sign: float in [-1.0, 1.0]:
		if not await Look.breathe(art):
			return
		var pivot := Node3D.new()
		pivot.position = base + Vector3(sign * reach, FORGE_TOWER.y + 0.5, sign * reach)
		pivot.rotation = Vector3(0.38, 0.0 if sign > 0.0 else PI, 0.0)
		var cone := MeshInstance3D.new()
		var shape := CylinderMesh.new()
		# Its lamp is the cone's top, where the beam is lit from.
		shape.top_radius = 0.5
		shape.bottom_radius = 10.0
		shape.height = 180.0
		shape.cap_top = false
		shape.cap_bottom = false
		shape.material = Look.trim("beam")
		cone.mesh = shape
		cone.rotation.x = PI * 0.5
		cone.position = Vector3(0, 0, -90.0)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.visibility_range_end = FAR_SIGHT
		pivot.add_child(cone)
		art.add_child(pivot)
		_searchlights.append(pivot)
	_beacon_light = Look.lamp(Color(1.0, 0.12, 0.08), 6.0, 40.0)
	_beacon_light.position = _beacon.position
	art.add_child(_beacon_light)


## The war past the rim: gun flashes and blasts flaring and fading on the
## horizon, rare when the field is quiet and constant in all-out war (the
## map's `war_intensity`), and the Forge's searchlights turning.
func _tick_distant_war(delta: float) -> void:
	if _searchlights.is_empty():
		return
	var heat := clampf(float(get_meta("war_intensity", 0.0)), 0.0, 1.0)
	if _horizon_glow != null:
		# The fires burn higher with the war; a storm's ash hides them.
		_horizon_glow.set_shader_parameter("strength",
				lerpf(GLOW_STRENGTH.x, GLOW_STRENGTH.y, heat) * (1.0 - Look.weather_cover))
	Look.show_lamp_glow(1.0 - Look.weather_cover)
	for i in _searchlights.size():
		_searchlights[i].rotation.y += delta * (0.12 + 0.05 * i) * (1.0 + heat)
	if _flashes.is_empty():
		for i in 6:
			var flash := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(1, 1)
			quad.material = Look.trim("flash")
			flash.mesh = quad
			flash.visible = false
			flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flash.visibility_range_end = FAR_SIGHT
			add_child(flash)
			_flashes.append(flash)
			_flash_left.append(0.0)
	for i in _flashes.size():
		if _flash_left[i] <= 0.0:
			continue
		_flash_left[i] -= delta
		var t := clampf(_flash_left[i] / FLASH_TIME, 0.0, 1.0)
		_flashes[i].transparency = 1.0 - t * t
		_flashes[i].visible = _flash_left[i] > 0.0
	if _flash_rng.randf() < lerpf(FLASH_RATE.x, FLASH_RATE.y, heat) * delta:
		for i in _flashes.size():
			if _flash_left[i] > 0.0:
				continue
			var angle := _flash_rng.randf() * TAU
			var reach := _flash_rng.randf_range(360.0, 500.0)
			var size := _flash_rng.randf_range(30.0, 70.0)
			_flashes[i].scale = Vector3.ONE * size
			_flashes[i].position = Vector3(cos(angle) * reach, RIM_HEIGHT + _flash_rng.randf_range(0.0, 25.0), sin(angle) * reach)
			_flashes[i].visible = true
			_flash_left[i] = FLASH_TIME
			if _soundscape != null and _soundscape.is_inside_tree():
				_soundscape.boom(_flashes[i].global_position)
			break


## A plain dressed box with no collision and no shadow.
func _slab(size: Vector3, at: Vector3, material: Material, shadow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	node.mesh = mesh
	node.position = at
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The wrecks finished off by one detail each, the same detail on every one
## of a kind: a tank's dead teal running light along its hull, a strider's
## cockpit slit, a dropship's hazard-striped fin and the furrow it ploughed.
func _dress_wrecks(art: Node3D) -> void:
	# Every wreck's hull clad in kit plating, all in one mesh.
	var kit := KitMesh.new()
	var clad_rng := RandomNumberGenerator.new()
	clad_rng.seed = LAYOUT_SEED + 29
	var approach_tanks: Array[Transform3D] = []
	for wreck in _wrecks:
		if not await Look.breathe(art):
			return
		var boxes: Array = wreck.get("boxes", [])
		if int(wreck.get("kind", -1)) == 0 and not boxes.is_empty():
			# A tank is the real thing: the boxes stay its collision, drawn
			# as a burnt-out tank model sat the way the hull settled.
			for part: Array in boxes:
				(part[3] as MeshInstance3D).visible = false
			var hull: Transform3D = boxes[0][1]
			var big: float = wreck["big"]
			var sat := Transform3D(hull.basis.orthonormalized() * Basis(Vector3.UP, PI * 0.5), Vector3(hull.origin.x, float(wreck["at"].y) - 0.3, hull.origin.z))
			if wreck.get("approach", false):
				# The approach cover's many tanks share a few draws.
				approach_tanks.append(sat * Transform3D(Basis.from_scale(Vector3.ONE * big), Vector3.ZERO))
				continue
			var tank := Look.prop("Wreck_Tank.glb", 8.8 * big, 1.0)
			tank.transform = sat
			_burn(tank)
			art.add_child(tank)
			continue
		for part: Array in boxes:
			KIT_DRESS.clad_box(kit, part[1], part[0], clad_rng, KIT_DRESS.HULL_PANELS, [], RUSTED if part[2] else {})
	# The carrier: its decks plated, and its broken hull's ports still lit
	# by the fires inside.
	for part: Array in _carrier_boxes:
		if not await Look.breathe(art):
			return
		KIT_DRESS.clad_box(kit, part[1], part[0], clad_rng, KIT_DRESS.HULL_PANELS, KIT_DRESS.FLAT_PANELS.slice(3), RUSTED if part[2] else {})
	if not approach_tanks.is_empty():
		if not await Look.breathe(art):
			return
		var field := Look.prop_field("Wreck_Tank.glb", 8.8, 1.0, approach_tanks)
		_burn(field)
		art.add_child(field)
	if not kit.is_empty():
		var looks := KitMesh.trims(Color(0.7, 0.64, 0.58))
		looks.merge(KitMesh.trims(Color(0.82, 0.52, 0.36), "_rust"))
		looks["dark"] = Look.surface("metal", {"tint": Color(0.3, 0.28, 0.27), "grime": 1.0, "scale": 0.1})
		looks["glow"] = Look.trim("orange")
		var clad := await kit.raised(art, "WreckClad", looks)
		if clad == null:
			return
		art.add_child(clad)
	var furrows: Array[PackedVector2Array] = []
	for wreck in _wrecks:
		if not await Look.breathe(art):
			return
		if not wreck.has("kind"):
			continue
		var base: Vector3 = wreck["at"]
		var yaw: float = wreck["yaw"]
		var big: float = wreck["big"]
		var size: Vector3 = wreck["size"]
		var turn := Basis(Vector3.UP, yaw)
		match int(wreck["kind"]):
			1:
				var slit := _slab(Vector3(size.x * 0.6, 0.25, 0.08), Vector3.ZERO, Look.trim("teal"))
				slit.transform = Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.38)),
						base + Vector3(0, size.y * 0.5 - 0.8, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.15, -size.z * 0.5 - 0.05))
				art.add_child(slit)
			2:
				var fin := _slab(Vector3(0.45, 1.0 * big, 2.65 * big), base + turn * Vector3(0.3, size.y + 0.6 * big, size.z * 0.42), Look.trim("hazard"))
				fin.rotation = Vector3(-0.05, yaw + 0.12, 0.0)
				art.add_child(fin)
				# The canopy on the buried nose, and the engines on the broken tail.
				var front := Transform3D(Basis.from_euler(Vector3(0.16, yaw, 0.0)), base + turn * Vector3(0, size.y * 0.5 - 0.9, -size.z * 0.24))
				var canopy := _slab(Vector3(size.x * 0.7, 0.5, 1.8 * big), Vector3.ZERO, Look.trim("teal"))
				canopy.transform = front * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 + 0.1, -size.z * 0.17))
				art.add_child(canopy)
				for at: Transform3D in _wreck_engines(base, yaw, size, big):
					var engine := _slab(WRECK_ENGINE * big, Vector3.ZERO, HULL_RUST, true)
					engine.transform = at
					art.add_child(engine)
					var nozzle := _slab(Vector3(1.0, 1.0, 0.1) * big, Vector3.ZERO, Look.trim("scorch"))
					nozzle.transform = engine.transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.31 * big))
					art.add_child(nozzle)
				var behind := Vector2(sin(yaw), cos(yaw))
				var from := Vector2(base.x, base.z) + behind * size.z * 0.5
				furrows.append(PackedVector2Array([from, from + behind * size.z * 1.6]))
	await _ground_strips(art, furrows, 2.2, Look.trim("scorch"), 0.04)


## A wreck burnt out years ago: every part of it one rusted steel, darker
## than any paint, with the ash lying on whatever faces up.
func _burn(wreck: Node3D) -> void:
	if wreck == null:
		return
	var rust := Look.surface("steel_rust", {"tint": Color(0.36, 0.24, 0.18), "scale": 0.4, "metal": 0.25, "grime": 0.8,
			"snow": 0.8, "snow_patchy": 0.5, "snow_color": ROOF_ASH})
	for found in wreck.find_children("*", "GeometryInstance3D", true, false):
		(found as GeometryInstance3D).material_override = rust


## Every wall (the other drop points, camps, the breach line, the hill's ring, the drop
## points' cover) and every steel plate faced in kit wall panels, all in
## one mesh, the walls' tops decked where they are thick enough.
func _dress_walls(art: Node3D) -> void:
	var kit := KitMesh.new()
	var clad_rng := RandomNumberGenerator.new()
	clad_rng.seed = LAYOUT_SEED + 31
	for body in _walls:
		if not await Look.breathe(art):
			return
		var size := _box_size(body)
		KIT_DRESS.clad_box(kit, body.transform, size, clad_rng, KIT_DRESS.SHORT_PANELS.slice(0, 3), [], {}, 2.0)
	for piece in _cover_pieces:
		if not await Look.breathe(art):
			return
		if piece.get_meta("cover", "") != "plate":
			continue
		var size := _box_size(piece)
		KIT_DRESS.clad_box(kit, piece.transform, size, clad_rng, [KIT_DRESS.SHORT_PANELS[3]], [], RUSTED, 1.0)
	# The relay mast: a lattice of pipe-bundle columns up its box, a red
	# lamp on top.
	if _mast != null:
		var shown := _mast.get_child(1) as MeshInstance3D
		var size: Vector3 = (shown.mesh as BoxMesh).size
		shown.visible = false
		var levels := 5
		var rise := size.y / levels
		var foot := _mast.position - Vector3(0, size.y * 0.5, 0)
		for level in levels:
			var across := size.x / 0.88
			kit.add("Column_Pipes", Transform3D(Basis(Vector3.UP, level * PI * 0.5).scaled_local(Vector3(across, rise / 5.0, across)), foot + Vector3(0, level * rise, 0)))
		kit.add_box("beacon", Vector3(0.6, 0.6, 0.6), Transform3D(Basis.IDENTITY, foot + Vector3(0, size.y + 0.3, 0)))
	if kit.is_empty():
		return
	var looks := KitMesh.trims(Color(0.72, 0.66, 0.6))
	looks.merge(KitMesh.trims(Color(0.82, 0.52, 0.36), "_rust"))
	looks["beacon"] = Look.trim("beacon")
	var clad := await kit.raised(art, "WallClad", looks)
	if clad != null:
		art.add_child(clad)


## A `_box`'s size, from its collision box: its plain box may already be
## gone (`_dress_cover` frees it, and while a trip spreads the dressing over
## frames that has happened by the time the walls are clad).
func _box_size(body: Node) -> Vector3:
	return ((body.get_child(0) as CollisionShape3D).shape as BoxShape3D).size


## The supply piles drawn as the kit's crates and barrels in its own prop
## textures, over the boxes `_add_clutter` stood them in, all in one mesh.
func _dress_clutter(art: Node3D) -> void:
	var kit := KitMesh.new()
	# The barrels in scanned rust where the scans are there, fitted to their box.
	var barrels := []
	for piece: Array in _clutter:
		if not await Look.breathe(art):
			return
		if piece[0] == "Prop_Barrel1" and ScanProps.has("barrel_a"):
			var name := "barrel_b" if barrels.size() % 2 == 1 and ScanProps.has("barrel_b") else "barrel_a"
			barrels.append([name, (piece[1] as Transform3D).scaled_local(Vector3(1.1, 1.26, 1.0))])
			continue
		kit.add("" + piece[0], piece[1])
	if not barrels.is_empty():
		art.add_child(ScanProps.draw(barrels, SCAN_TINT, 150.0))
	if kit.is_empty():
		return
	var looks := KitMesh.prop_trims(Color(0.72, 0.64, 0.55))
	looks.merge(KitMesh.trims(Color(0.7, 0.64, 0.58)))
	looks["glow"] = Look.trim("orange")
	looks["dark"] = Look.surface("metal", {"tint": Color(0.3, 0.28, 0.27), "grime": 1.0, "scale": 0.1})
	var clad := await kit.raised(art, "ClutterClad", looks, [], true)
	if clad != null:
		art.add_child(clad)


## Each barricade piece drawn over its plain box: a jersey barrier's sloped
## concrete, a sandbag wall laid in courses, a steel plate with hazard
## stripes along its top, and a tank trap of three crossed beams. Where the
## scans are there (`ScanProps`), the barrier, the sandbag wall and the
## plate wear them instead, stretched to the box, which stays the cover.
func _dress_cover(art: Node3D) -> void:
	var bags := MultiMesh.new()
	bags.transform_format = MultiMesh.TRANSFORM_3D
	var bag := BoxMesh.new()
	bag.size = Vector3(0.62, 0.24, 0.42)
	bag.material = Look.trim("sandbag")
	bags.mesh = bag
	var beams := MultiMesh.new()
	beams.transform_format = MultiMesh.TRANSFORM_3D
	var beam := BoxMesh.new()
	beam.size = Vector3(0.22, 0.22, 2.0)
	beam.material = HULL
	beams.mesh = beam
	var bag_at: Array[Transform3D] = []
	var beam_at: Array[Transform3D] = []
	var scans := []
	for piece in _cover_pieces:
		if not await Look.breathe(art):
			return
		var kind: String = piece.get_meta("cover", "")
		var shown := piece.get_child(1) as MeshInstance3D
		var size: Vector3 = (shown.mesh as BoxMesh).size
		var frame := Transform3D(Basis(Vector3.UP, piece.rotation.y), piece.position)
		if _cover_scan(kind, frame, size, terrain.on_ground(piece.position.x, piece.position.z).y - piece.position.y, scans):
			shown.queue_free()
			continue
		var ground_y := -size.y * 0.5 + 0.8 * 0.5
		match kind:
			"sandbag":
				shown.queue_free()
				var length := size.x
				for course in 4:
					var count := int(length / 0.6)
					for n in count:
						var x := -length * 0.5 + 0.3 + n * (length - 0.6) / maxf(count - 1, 1) + (0.15 if course % 2 == 1 else 0.0)
						for row: float in [-0.2, 0.2]:
							if course == 3 and row > 0.0:
								continue
							bag_at.append(frame * Transform3D(Basis(Vector3.UP, 0.04 * ((n + course) % 3 - 1)),
									Vector3(clampf(x, -length * 0.5 + 0.3, length * 0.5 - 0.3), ground_y - 0.15 + course * 0.24, row)))
			"trap":
				shown.queue_free()
				for axis in 3:
					var turn := Basis.from_euler([Vector3(0.6, 0.0, 0.0), Vector3(0.0, 0.0, 0.6) * 1.0 + Vector3(0, PI * 0.5, 0), Vector3(PI * 0.5, 0.35, 0.0)][axis])
					beam_at.append(frame * Transform3D(turn, Vector3(0, ground_y + 0.9, 0)))
			"plate":
				art.add_child(_slab(Vector3(size.x + 0.02, 0.3, size.z + 0.02), Vector3.ZERO, Look.trim("hazard")))
				art.get_child(art.get_child_count() - 1).transform = frame * Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5 - 0.55, 0))
			"jersey":
				# The barrier's sloped foot, so it reads as a cast barrier.
				var foot := _slab(Vector3(size.x, 0.45, size.z + 0.5), Vector3.ZERO, COVER_CONCRETE, true)
				foot.transform = frame * Transform3D(Basis.IDENTITY, Vector3(0, ground_y + 0.2, 0))
				art.add_child(foot)
	for set: Array in [[bags, bag_at], [beams, beam_at]]:
		if not await Look.breathe(art):
			return
		var mm: MultiMesh = set[0]
		var list: Array = set[1]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		art.add_child(node)
	if not scans.is_empty():
		# Cover is drawn as far as anyone can shoot over it.
		art.add_child(ScanProps.draw(scans, SCAN_TINT, FIELD * 2.0))


## A barricade piece's scan fitted to its box (`ground` the ground's height
## in the box's frame), added to `out`; false where there is none.
func _cover_scan(kind: String, frame: Transform3D, size: Vector3, ground: float, out: Array) -> bool:
	var tall := size.y * 0.5 - ground
	var foot := Vector3(0, ground - 0.03, 0)
	match kind:
		"jersey":
			if not ScanProps.has("cover_barrier"):
				return false
			out.append(["cover_barrier", frame * Transform3D(Basis.from_scale(Vector3(size.x / 3.13, tall / 0.83, size.z / 0.65)), foot)])
		"sandbag":
			if not ScanProps.has("cover_sandbag_a"):
				return false
			# Two lengths of wall, the second turned round so they differ.
			var half := size.x * 0.5
			for k in 2:
				var turn := Basis(Vector3.UP, PI * k) * Basis.from_scale(Vector3(half / 1.96, tall / 1.12, size.z / 0.85))
				out.append(["cover_sandbag_a", frame * Transform3D(turn, foot + Vector3((k - 0.5) * half, 0, 0))])
		"plate":
			if not ScanProps.has("cover_sheet_a"):
				return false
			out.append(["cover_sheet_a", frame * Transform3D(Basis.from_scale(Vector3(size.x / 1.86, tall / 1.26, size.z / 0.14)), foot)])
		_:
			return false
	return true


## The scanned scrap, ruins and burnt trees about the field (`_add_scrap`).
func _dress_scrap(art: Node3D) -> void:
	if not _scrap.is_empty():
		art.add_child(ScanProps.draw(_scrap, SCAN_TINT, 180.0, SCRAP, COVER_METAL))


## The ground worn by the war, so no two stretches of the field look alike:
## every crater burnt black in its bowl with its thrown-out earth pale
## round it, drifts of grey ash laid by the wind across the brown, small
## burns and oil where things were hit, and rubble spilled round every
## building, wreck and crater lip. One mesh for the marks and a MultiMesh
## a kind of debris (`GroundDress`); its own RNG, so nothing else shifts.
func _dress_scars(art: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 61
	var marks: Array = []
	var pieces: Array = []
	var wind := Vector2(1.0, 0.35).normalized()
	# Ash drifts first, lowest, so the burns lie over them.
	for i in 70:
		var at := Vector2(rng.randf_range(-FIELD, FIELD), rng.randf_range(-FIELD, FIELD))
		if at.length() < CORE_RADIUS or _crack_blocked(at, 4.0):
			continue
		var grey := rng.randf_range(0.33, 0.37)
		marks.append({"at": at, "radius": rng.randf_range(7.0, 18.0), "stretch": Vector2(rng.randf_range(1.6, 2.8), 1.0),
				"turn": wind.angle() + rng.randf_range(-0.3, 0.3), "color": Color(grey, grey * 0.94, grey * 0.88),
				"strength": rng.randf_range(0.55, 0.9), "lift": 0.05})
	for crater: Dictionary in _craters:
		if not await Look.breathe(art):
			return
		var at: Vector2 = crater["at"]
		var radius: float = crater["radius"]
		# The thrown-out ring, then the burnt bowl over it.
		marks.append({"at": at, "radius": radius * 1.75, "color": Color(0.26, 0.22, 0.185), "strength": 0.75, "lift": 0.07})
		marks.append({"at": at, "radius": radius * 1.05, "color": Color(0.2, 0.18, 0.17), "kind": GroundDress.BURNT,
				"strength": 1.0, "lift": 0.1})
		# Clods and chunks flung over the lip.
		for k in int(radius * 1.6):
			var a := rng.randf() * TAU
			var d := radius * rng.randf_range(0.95, 1.7)
			var spot := at + Vector2.from_angle(a) * d
			pieces.append([["chunk", "chunk", "slab", "rod"][rng.randi() % 4], _debris_at(spot, rng, rng.randf_range(0.25, 0.6))])
		# A heap thrown up on the lip.
		if rng.randf() < 0.6:
			var lip := at + Vector2.from_angle(rng.randf() * TAU) * radius * rng.randf_range(1.0, 1.3)
			pieces.append(["pile", _pile_at(lip, rng, clampf(radius * 0.45, 1.6, 3.6))])
	# Rubble spilled round every building, deepest at the walls.
	for building: Dictionary in _buildings:
		if not await Look.breathe(art):
			return
		var center: Vector3 = building["center"]
		var size: Vector3 = building["size"]
		var reach := Vector2(size.x, size.z) * 0.5
		for k in int(10 + size.x * size.z * 0.12):
			var side := rng.randi() % 4
			var along := rng.randf_range(-1.0, 1.0)
			var out := rng.randf_range(0.3, 4.5) * rng.randf() + 0.3
			var offset := Vector2(along * reach.x, (reach.y + out) * (1.0 if side == 0 else -1.0)) if side < 2 \
					else Vector2((reach.x + out) * (1.0 if side == 2 else -1.0), along * reach.y)
			var spot := Vector2(center.x, center.z) + offset
			if _road_distance(spot) < ROAD_CLEAR * 0.5:
				continue
			pieces.append([["chunk", "slab", "slab", "brick", "brick", "rod"][rng.randi() % 6], _debris_at(spot, rng, rng.randf_range(0.3, 0.9))])
		# Heaps of what came down, against the walls.
		for k in rng.randi_range(2, 4):
			var side := rng.randi() % 4
			var along := rng.randf_range(-0.8, 0.8)
			var out := rng.randf_range(0.6, 1.8)
			var offset := Vector2(along * reach.x, (reach.y + out) * (1.0 if side == 0 else -1.0)) if side < 2 \
					else Vector2((reach.x + out) * (1.0 if side == 2 else -1.0), along * reach.y)
			var spot := Vector2(center.x, center.z) + offset
			if _road_distance(spot) < ROAD_CLEAR * 0.5:
				continue
			pieces.append(["pile", _pile_at(spot, rng, rng.randf_range(2.0, 4.2))])
		# A burn on the ground where the building was hit.
		if rng.randf() < 0.5:
			var burn := Vector2(center.x, center.z) + Vector2(rng.randf_range(-1, 1) * reach.x, reach.y + 2.0).rotated(rng.randi() % 4 * PI * 0.5)
			marks.append({"at": burn, "radius": rng.randf_range(2.5, 5.0), "color": Color(0.24, 0.21, 0.2), "kind": GroundDress.BURNT,
					"strength": 0.9, "lift": 0.12})
	# Scrap round the wrecks, and the oil and burns under them.
	for wreck: Dictionary in _wrecks:
		if not await Look.breathe(art):
			return
		if not wreck.has("at"):
			continue
		var base: Vector3 = wreck["at"]
		var size: Vector3 = wreck["size"]
		var at := Vector2(base.x, base.z)
		var reach := maxf(size.x, size.z) * 0.5
		marks.append({"at": at, "radius": reach + 3.0, "color": Color(0.19, 0.18, 0.18), "kind": GroundDress.GLAZED,
				"strength": 0.8, "stretch": Vector2(1.3, 0.8), "turn": float(wreck.get("yaw", 0.0)), "lift": 0.11})
		for k in int(14 + reach * 3.0):
			var spot := at + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(reach * 0.7, reach + 7.0)
			pieces.append([["plate", "plate", "rod", "chunk"][rng.randi() % 4], _debris_at(spot, rng, rng.randf_range(0.4, 1.0))])
	# Small burns where shells fell in the open.
	for i in 90:
		var at := Vector2(rng.randf_range(-FIELD, FIELD), rng.randf_range(-FIELD, FIELD))
		if _crack_blocked(at, 2.0):
			continue
		marks.append({"at": at, "radius": rng.randf_range(1.4, 3.6), "color": Color(0.22, 0.2, 0.19), "kind": GroundDress.BURNT,
				"strength": rng.randf_range(0.7, 1.0), "lift": 0.12})
		for k in rng.randi_range(2, 6):
			var spot := at + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.5, 5.0)
			pieces.append([["chunk", "rod", "plate"][rng.randi() % 3], _debris_at(spot, rng, rng.randf_range(0.2, 0.45))])
	marks.append_array(_gate_trails())
	if not await _litter(art, pieces):
		return
	# Worked out off the frame while the lane runs: half a second of it.
	var arrays: Variant = await Look.off_thread(art, GroundDress.mark_arrays.bind(marks, terrain.height_reader()))
	if arrays == null:
		return
	art.add_child(GroundDress.marks_from(arrays))
	if not await Look.breathe(art):
		return
	var looks := {
		"chunk": COVER_CONCRETE, "slab": COVER_CONCRETE,
		"brick": Look.surface("brick", {"tint": Color(0.9, 0.7, 0.6), "grime": 0.8, "scale": 1.2}),
		"plate": HULL_RUST, "rod": HULL, "pile": COVER_CONCRETE,
		# The scanned pieces' own colours, dulled by the ash.
		"scan_tint": SCAN_TINT,
	}
	await GroundDress.lay_debris(art, pieces, looks)


## What was dropped where people held on: ammo cans, boxes and crates
## behind the barricades, wheels and tanks round the wrecks, and flat spills
## of broken concrete and brick by the buildings and craters. Its own random
## numbers, so the rest of the dressing stays where it was. False if `art`
## went meanwhile.
func _litter(art: Node3D, pieces: Array) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 67
	for piece in _cover_pieces:
		if not await Look.breathe(art):
			return false
		var turn := Basis(Vector3.UP, piece.rotation.y)
		var back := turn.z if turn.z.dot(piece.position) >= 0.0 else -turn.z
		for k in rng.randi_range(1, 4):
			var at: Vector3 = piece.position + back * rng.randf_range(1.0, 2.6) + turn.x * rng.randf_range(-1.6, 1.6)
			var kind: String = ["ammo", "ammo", "box", "crate", "crate_long"][rng.randi() % 5]
			pieces.append([kind, _litter_at(Vector2(at.x, at.z), rng, kind)])
	for wreck: Dictionary in _wrecks:
		if not wreck.has("at"):
			continue
		var base: Vector3 = wreck["at"]
		var size: Vector3 = wreck["size"]
		for k in rng.randi_range(1, 3):
			var spot := Vector2(base.x, base.z) + Vector2.from_angle(rng.randf() * TAU) * (maxf(size.x, size.z) * 0.5 + rng.randf_range(0.5, 4.0))
			var kind: String = ["wheel", "wheel", "tank"][rng.randi() % 3]
			pieces.append([kind, _litter_at(spot, rng, kind)])
	for building: Dictionary in _buildings:
		if not await Look.breathe(art):
			return false
		var center: Vector3 = building["center"]
		var size: Vector3 = building["size"]
		var side := Vector2.from_angle(rng.randi() % 4 * PI * 0.5)
		var spot := Vector2(center.x, center.z) + side * (absf(side.x) * size.x + absf(side.y) * size.z) * 0.5 + side * rng.randf_range(1.5, 3.5)
		if _road_distance(spot) > ROAD_CLEAR * 0.5:
			pieces.append(["spill", _pile_at(spot, rng, rng.randf_range(3.5, 6.5))])
	for crater: Dictionary in _craters:
		if rng.randf() < 0.35:
			var spot: Vector2 = crater["at"] + Vector2.from_angle(rng.randf() * TAU) * float(crater["radius"]) * rng.randf_range(1.1, 1.5)
			pieces.append(["spill", _pile_at(spot, rng, rng.randf_range(3.0, 5.5))])
	return true


## A piece of litter at `spot`, at its real size, turned any way and tipped
## a little to the ground.
func _litter_at(spot: Vector2, rng: RandomNumberGenerator, kind: String) -> Transform3D:
	var tip := Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12)))
	var size: float = LITTER_SIZE[kind]
	return Transform3D(tip.scaled_local(Vector3.ONE * size), terrain.on_ground(spot.x, spot.y) - Vector3(0, 0.02, 0))


## A piece of debris lying at `spot`: turned any way, tipped to the ground's
## slope a little, `size` across and never taller than a step.
func _debris_at(spot: Vector2, rng: RandomNumberGenerator, size: float) -> Transform3D:
	var tip := Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))
	var flat := minf(size, GroundDress.DEBRIS_TALL / 0.45)
	var basis := tip.scaled_local(Vector3(size, flat, size))
	return Transform3D(basis, terrain.on_ground(spot.x, spot.y) - Vector3(0, 0.06 * size, 0))


## A heap of rubble at `spot`, `size` across, turned any way and sunk a
## little; `GroundDress` keeps it under a step.
func _pile_at(spot: Vector2, rng: RandomNumberGenerator, size: float) -> Transform3D:
	var tip := Basis.from_euler(Vector3(rng.randf_range(-0.06, 0.06), rng.randf() * TAU, rng.randf_range(-0.06, 0.06)))
	return Transform3D(tip.scaled_local(Vector3.ONE * size), terrain.on_ground(spot.x, spot.y) - Vector3(0, 0.03 * size, 0))


## Cracks of molten metal running in from the field to the core's rim, so
## the ground itself leads the eye to the Forge. Each is drawn in segments
## laid on the ground, wider near the core, and stops where something stands.
func _dress_cracks(art: Node3D) -> void:
	var lines: Array[PackedVector2Array] = []
	for k in CRACKS:
		if not await Look.breathe(art):
			return
		var angle := TAU * (k + 0.5) / CRACKS + _art_rng.randf_range(-0.15, 0.15)
		var line := PackedVector2Array()
		var reach := _art_rng.randf_range(130.0, 180.0)
		var r := 12.0
		var heading := angle
		while r < reach:
			heading += _art_rng.randf_range(-0.012, 0.012)
			heading = lerpf(heading, angle, 0.04)
			# Flow round whatever stands in the way instead of stopping.
			var spot := Vector2.from_angle(heading) * r
			for bend in 8:
				if not _crack_blocked(spot, 1.5):
					break
				var turn := 0.04 * (bend / 2 + 1) * (1.0 if bend % 2 == 0 else -1.0)
				spot = Vector2.from_angle(heading + turn) * r
			if _crack_blocked(spot, 1.5):
				if line.size() > 1:
					lines.append(line)
				line = PackedVector2Array()
			else:
				heading = spot.angle()
				line.append(spot)
			r += 2.0
		if line.size() > 1:
			lines.append(line)
	# A charred bed under each crack, then the glow in it, widest at the core.
	await _ground_strips(art, lines, 2.6, Look.trim("scorch"), 0.06, true)
	await _ground_strips(art, lines, 0.4, Look.trim("crack"), 0.1, true)


## The supply roads: packed, rutted tracks, so the way an army came and went
## reads on the ground.
func _dress_roads(art: Node3D) -> void:
	var lines: Array[PackedVector2Array] = []
	for road: Array in ROADS:
		if not await Look.breathe(art):
			return
		var line := PackedVector2Array()
		for i in road.size() - 1:
			var a: Vector2 = road[i]
			var b: Vector2 = road[i + 1]
			var steps := maxi(int(a.distance_to(b) / 2.5), 1)
			for k in steps:
				line.append(a.lerp(b, float(k) / steps))
		line.append(road[road.size() - 1])
		lines.append(line)
	# A pale bed of packed gravel the dirt never is, so a road reads from the
	# saddle, and two dark wheel ruts worn down it by the convoys.
	await _ground_strips(art, lines, 6.0, Look.trim("track"), 0.1, false, false)
	for side: float in [-1.0, 1.0]:
		if not await Look.breathe(art):
			return
		var ruts: Array[PackedVector2Array] = []
		for line in lines:
			var rut := PackedVector2Array()
			for i in line.size():
				var dir := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
				rut.append(line[i] + dir.orthogonal() * side * 1.15)
			ruts.append(rut)
		await _ground_strips(art, ruts, 0.45, Look.trim("rut"), 0.14, false, false)
	# Each muster's runway: edge lamps down both sides and a hazard bar
	# across each end, so a pilot can find it and line up on it.
	for army: String in ARMIES:
		if not await Look.breathe(art):
			return
		var runway := _runway(army)
		var from: Vector2 = runway["from"]
		var dir: Vector2 = runway["dir"]
		var yaw := atan2(dir.x, dir.y)
		for end: float in [RUNWAY_FROM, RUNWAY_FROM + RUNWAY]:
			var at := from + dir * end
			var bar := _slab(Vector3(5.6, 0.08, 0.9), terrain.on_ground(at.x, at.y) + Vector3(0, 0.05, 0), Look.trim("hazard"))
			bar.rotation.y = yaw
			art.add_child(bar)
		var d := RUNWAY_FROM + 4.0
		while d < RUNWAY_FROM + RUNWAY:
			for side: float in [-1.0, 1.0]:
				var at := from + dir * d + dir.orthogonal() * side * 3.4
				var lamp := _slab(Vector3(0.25, 0.18, 0.5), terrain.on_ground(at.x, at.y) + Vector3(0, 0.09, 0), Look.trim("orange"))
				lamp.rotation.y = yaw
				art.add_child(lamp)
			d += 8.0


## Draws each polyline as short boxes laid on the ground and tipped with it,
## in one MultiMesh. `taper` narrows a line toward its far end. Awaited: a
## line at a time while the dressing is spread (`Look.breathe`).
func _ground_strips(art: Node3D, lines: Array[PackedVector2Array], width: float, material: Material, lift: float, taper := false, keep_off_runways := true) -> void:
	var placed: Array[Transform3D] = []
	for line in lines:
		if not await Look.breathe(art):
			return
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var mid := (a + b) * 0.5
			if _crack_blocked(mid, 0.2, keep_off_runways):
				continue
			var pa := terrain.on_ground(a.x, a.y)
			var pb := terrain.on_ground(b.x, b.y)
			var along := pb - pa
			var t := float(i) / maxf(line.size() - 1, 1)
			var w := width * (lerpf(1.0, 0.35, t) if taper else 1.0)
			var forward := along.normalized()
			# Right-handed (x, y, z), or the box is mirrored and shows its
			# insides: its top face would be culled.
			var right := Vector3.UP.cross(forward).normalized()
			var up := forward.cross(right)
			var basis := Basis(right * w, up, forward * (along.length() + 0.3))
			placed.append(Transform3D(basis, (pa + pb) * 0.5 + up * (lift - 0.3)))
	if not await Look.breathe(art):
		return
	var box := BoxMesh.new()
	# Thick and sunk, so a bump in the ground between samples never hides it.
	box.size = Vector3(1.0, 0.6, 1.0)
	box.material = material
	var node := MultiMeshInstance3D.new()
	node.multimesh = MeshArrays.many(box, MeshArrays.places(placed))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(node)


func _crack_blocked(at: Vector2, room := 0.5, keep_off_runways := true) -> bool:
	if _stands_near(at, room):
		return true
	# The runways are kept for take-off, so the cracks flow round them.
	if not keep_off_runways:
		return false
	if _runways.is_empty():
		for army: String in ARMIES:
			var runway := _runway(army)
			var from: Vector2 = runway["from"]
			var dir: Vector2 = runway["dir"]
			_runways.append([from + dir * (RUNWAY_FROM - 4.0), from + dir * (RUNWAY_FROM + RUNWAY + 4.0)])
	for runway: Array in _runways:
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, runway[0], runway[1])) < ROAD_CLEAR + room:
			return true
	return false


## The skyline: a few huge, simple shapes past the rim, each placed on
## purpose so the world reads as enormous. A capital ship that came down
## nose first in the north, each army's smokestacks behind its muster, a
## megabridge broken in the southwest, a toppled tower in the northeast,
## and between them the low line of a ruined city. Built from four pieces
## (hull, stack, pylon, block) used over and over.
func _dress_horizon(art: Node3D) -> void:
	var hulk := Look.trim("distant")
	# The burning horizon: fires past the city, so the skyline stands dark
	# against red. One open ring, no shadow.
	var ring := MeshInstance3D.new()
	var band := CylinderMesh.new()
	band.top_radius = GLOW_RING
	band.bottom_radius = GLOW_RING
	band.height = 220.0
	band.cap_top = false
	band.cap_bottom = false
	band.radial_segments = 64
	band.rings = 1
	_horizon_glow = Look.trim("horizon_glow") as ShaderMaterial
	band.material = _horizon_glow
	ring.mesh = band
	ring.name = "HorizonGlow"
	ring.position = Vector3(0, 110.0, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(ring)
	await _far_land(art)
	if not await Look.breathe(art):
		return
	var floor_y := RIM_HEIGHT - 8.0
	var at := func(angle_deg: float, reach: float, up := 0.0) -> Vector3:
		var a := deg_to_rad(angle_deg)
		return Vector3(cos(a) * reach, floor_y + up, sin(a) * reach)
	# The ruined city's blocks still have a little life in them.
	var city := Look.trim("distant_lit")
	# Every block of the skyline is gathered into one mesh, a draw for the
	# dark hulks and one for the lit city.
	var sky := KitMesh.new()
	var put := func(size: Vector3, xform: Transform3D, material: Material = hulk) -> void:
		sky.add_box("city" if material == city else "hulk", size, xform)
	# Roofline detail has its own RNG, so it never shifts the rest.
	var roof_rng := RandomNumberGenerator.new()
	roof_rng.seed = LAYOUT_SEED + 41
	# The capital ship, broadside to the field: nose buried in the west,
	# hull rising away to the east.
	var ship_at: Vector3 = at.call(-95.0, 490.0)
	var ship := Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.1) * Basis(Vector3.RIGHT, -0.3), ship_at + Vector3(0, 40, 0))
	put.call(Vector3(46, 40, 300), ship)
	put.call(Vector3(30, 22, 60), ship * Transform3D(Basis.IDENTITY, Vector3(0, -2, -170)))
	put.call(Vector3(22, 36, 34), ship * Transform3D(Basis.IDENTITY, Vector3(0, 30, 95)))
	for side: float in [-1.0, 1.0]:
		if not await Look.breathe(art):
			return
		put.call(Vector3(18, 18, 30), ship * Transform3D(Basis.IDENTITY, Vector3(side * 16, -4, 160)))
	# Its hull's armour ribs, some torn half away, and a snapped mast.
	for i in 8:
		if not await Look.breathe(art):
			return
		var torn := 0.5 if i % 3 == 1 else 1.0
		put.call(Vector3(50, 44 * torn, 10), ship * Transform3D(Basis.IDENTITY, Vector3(0, 22 * (1.0 - torn), -120 + i * 34)))
	put.call(Vector3(3, 46, 3), ship * Transform3D(Basis(Vector3.BACK, 0.5), Vector3(4, 70, 90)))
	art.add_child(_plume(ship * Vector3(0, 12, 120), 10.0))
	# Smokestacks, four to an army, behind each muster, joined by a hall.
	for angle: float in [184.0, -4.0]:
		if not await Look.breathe(art):
			return
		var hall_at: Vector3 = at.call(angle, 440.0)
		var face := Basis(Vector3.UP, -deg_to_rad(angle))
		put.call(Vector3(40, 34, 120), Transform3D(face, hall_at + Vector3(0, 17, 0)))
		for n in 4:
			var height: float = [150.0, 120.0, 135.0, 105.0][n]
			var stack: Vector3 = hall_at + face * Vector3(0, 0, (n - 1.5) * 30.0)
			var tube := CylinderMesh.new()
			tube.top_radius = 4.5
			tube.bottom_radius = 6.5
			tube.height = height
			tube.radial_segments = 8
			sky.add_mesh("hulk", tube, 0, Transform3D(Basis.IDENTITY, stack + Vector3(0, height * 0.5, 0)))
			# A walkway ring near the top.
			put.call(Vector3(16, 2.5, 16), Transform3D(Basis.IDENTITY, stack + Vector3(0, height - 14.0, 0)))
			if n % 2 == 0:
				art.add_child(_plume(stack + Vector3(0, height, 0), 4.0))
	# The megabridge: two pylons, half the deck still up, half fallen.
	var bridge_at: Vector3 = at.call(130.0, 470.0)
	var span := Basis(Vector3.UP, -deg_to_rad(130.0) + PI * 0.5)
	for side: float in [-1.0, 1.0]:
		if not await Look.breathe(art):
			return
		put.call(Vector3(26, 160, 26), Transform3D(span, bridge_at + span * Vector3(side * 85, 80, 0)))
	put.call(Vector3(80, 10, 30), Transform3D(span, bridge_at + span * Vector3(-45, 150, 0)))
	put.call(Vector3(96, 10, 30), Transform3D(span * Basis(Vector3.BACK, -1.05), bridge_at + span * Vector3(52, 72, 0)))
	# The toppled tower, leaning on the rim.
	var tower_at: Vector3 = at.call(-40.0, 470.0)
	var lean := Basis(Vector3.UP, -deg_to_rad(-40.0)) * Basis(Vector3.BACK, 0.62)
	put.call(Vector3(48, 240, 48), Transform3D(lean, tower_at + Vector3(0, 90, 0)))
	put.call(Vector3(56, 12, 56), Transform3D(lean, tower_at + Vector3(0, 90, 0) + lean * Vector3(0, 60, 0)))
	# Broken pylons in the south, the bridge's sisters.
	for n in 3:
		if not await Look.breathe(art):
			return
		var pylon_at: Vector3 = at.call(70.0 + n * 14.0, 450.0 + n * 25.0)
		var height: float = [120.0, 75.0, 95.0][n]
		put.call(Vector3(26, height, 26), Transform3D(Basis(Vector3.UP, n * 0.4), pylon_at + Vector3(0, height * 0.5, 0)))
	# The ruined city between the set pieces: square blocks, upright, gapped.
	var landmarks := [-95.0, 184.0, -4.0, 130.0, -40.0, 84.0]
	var angle := -180.0
	while angle < 180.0:
		if not await Look.breathe(art):
			return
		var near := false
		for mark: float in landmarks:
			if absf(wrapf(angle - mark, -180.0, 180.0)) < 16.0:
				near = true
		if not near:
			var width := _art_rng.randf_range(20.0, 48.0)
			var reach := _art_rng.randf_range(400.0, 470.0)
			var height := _art_rng.randf_range(30.0, 85.0)
			var block_at: Vector3 = at.call(angle, reach, height * 0.5)
			# The battle shelves stay open for the scenery army.
			if FarLand.shelf(block_at.x, block_at.z).y > 0.0:
				angle += _art_rng.randf_range(7.0, 11.0)
				continue
			var face := Basis(Vector3.UP, -deg_to_rad(angle))
			put.call(Vector3(width, height, width * _art_rng.randf_range(0.5, 0.9)), Transform3D(face, block_at), city)
			# Some kept a mast or a stepped wing beside them.
			var extra := _art_rng.randf()
			if extra < 0.2:
				put.call(Vector3(2.5, 34.0, 2.5), Transform3D(face, block_at + face * Vector3(width * 0.25, height * 0.5 + 17.0, 0)))
			elif extra < 0.45:
				var wing := height * _art_rng.randf_range(0.35, 0.6)
				put.call(Vector3(width * 0.6, wing, width * 0.6), Transform3D(face, block_at + face * Vector3(width * 0.75, (wing - height) * 0.5, 0)), city)
			# Most blocks were shelled: a narrower broken storey left on one side.
			if _art_rng.randf() < 0.6:
				var side := _art_rng.randf_range(-0.3, 0.3) * width
				var storey := _art_rng.randf_range(10.0, 26.0)
				put.call(Vector3(width * 0.35, storey, width * 0.5), Transform3D(face, block_at + face * Vector3(side, (height + storey) * 0.5, 0)), city)
			# A roofline that is not flat: tanks, plant, aerials and a
			# shelled edge's slabs hanging off.
			for n in roof_rng.randi_range(2, 4):
				var spot := Vector3(roof_rng.randf_range(-0.4, 0.4) * width, height * 0.5, roof_rng.randf_range(-0.3, 0.3) * width)
				match roof_rng.randi() % 4:
					0:
						put.call(Vector3(5, 6, 5), Transform3D(face, block_at + face * (spot + Vector3(0, 3, 0))))
					1:
						put.call(Vector3(width * 0.2, 4, width * 0.15), Transform3D(face, block_at + face * (spot + Vector3(0, 2, 0))))
					2:
						var tall := roof_rng.randf_range(10.0, 26.0)
						put.call(Vector3(1.2, tall, 1.2), Transform3D(face, block_at + face * (spot + Vector3(0, tall * 0.5, 0))))
					_:
						var tilt := Basis(Vector3.BACK, roof_rng.randf_range(0.4, 0.9) * signf(spot.x + 0.01))
						put.call(Vector3(width * 0.3, 2.5, width * 0.4), Transform3D(face * tilt, block_at + face * (spot + Vector3(0, -1, 0))), city)
		angle += _art_rng.randf_range(7.0, 11.0)
	# Smoke off the battle shelves, one column each, where their fights are.
	var flats := shelf_flats()
	for shelf: Dictionary in SHELVES:
		if not await Look.breathe(art):
			return
		var out: Vector2 = shelf["out"]
		var lateral: Vector2 = shelf["lateral"]
		var flat: Vector2 = flats[_art_rng.randi() % flats.size()]
		var spot := out * (flat.x + flat.y) * 0.5 + Vector2(-out.y, out.x) * _art_rng.randf_range(lateral.x + 30.0, lateral.y - 30.0)
		art.add_child(_plume(Vector3(spot.x, scenery_height(spot.x, spot.y), spot.y), 6.0))
	var skyline := await sky.raised(art, "Skyline", {"hulk": hulk, "city": city}, ["hulk", "city"])
	if skyline != null:
		art.add_child(skyline)


## A tall smoke plume for the skyline: the fire smoke, scaled up to be read
## from across the map.
func _plume(at: Vector3, width: float) -> GPUParticles3D:
	var plume := _smoke(at, width)
	(plume.draw_pass_1 as QuadMesh).size = Vector2(40, 40)
	# Far plumes stand dark with the skyline (which keeps out of the fog
	# too): through the fog and the lit ground smoke they turned pale cream.
	var far_draw := ((plume.draw_pass_1 as QuadMesh).material as StandardMaterial3D).duplicate() as StandardMaterial3D
	far_draw.disable_fog = true
	(plume.draw_pass_1 as QuadMesh).material = far_draw
	var mat := plume.process_material as ParticleProcessMaterial
	mat.initial_velocity_min = 7.0
	mat.initial_velocity_max = 10.0
	plume.visibility_aabb = AABB(Vector3(-150, -10, -150), Vector3(300, 260, 300))
	return plume


## Past the rim the Ashland's own land runs on to the horizon, under the
## skyline and the giants; none of it collides. It is kept low near the
## map (`FAR_RIM`, `FAR_RIDGES`) so the skyline still stands on it rather
## than in it. The planet's rocks stand only on the rim's slope and out
## past it (`FIELD` plus `PROPS_PAST_FIELD`), never where anyone fights.
func _far_land(art: Node3D) -> void:
	var land := _far_ground()
	var half := terrain.extent() * 0.5
	_ground_lock.lock()
	var made: Array = _ground_shared.get("far_land", [])
	_ground_lock.unlock()
	var ring := await Planet.horizon(planet, land, half, 0.0, FarLand.peaks_kept, art, made)
	if ring == null:
		return
	art.add_child(ring)
	var height_of := func(x: float, z: float) -> float:
		return terrain.height_at(x, z) if maxf(absf(x), absf(z)) < half else land.height_at(x, z)
	var clear := func(x: float, z: float) -> bool:
		return maxf(absf(x), absf(z)) > FIELD + PROPS_PAST_FIELD
	await PlanetProps.scatter(art, planet, height_of, half, LAYOUT_SEED + 3, clear, true)
