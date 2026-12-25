extends Node3D
## Greybox Frostline: one long frozen river valley, about 600 metres from end
## to end.
##
## The valley runs north (-Z) from the river mouth, where players arrive, up
## through the Narrows and across a frozen lake to the glacier head, where
## the Stilled Engine lies half buried: the terraforming drum that once kept
## this world warm. Both walls step up in two tiers, a shelf about 14 m over
## the floor (heater huts, strongpoints, ramps up to them) and a rim about
## 40 m up that only flight reaches (old listening posts, the best caches).
## Fights here are about who holds the high side, not who reaches the middle.
##
## The layout uses a fixed seed, so the map is the same every time while loot
## and spawns vary. The rest of the game relies only on the map contract in
## WorldDef. The ground, its collision and the navigation mesh are worked out
## once per run of the game and shared by every copy of the map.
##
## It stands on the Glacier planet type (DESIGN.md "Planet kit"): its sky
## and light, its snow, ice and banded rock on the ground, and its land and
## shards past the valley's walls out to the horizon, all view only.

const LAYOUT_SEED := 4242
## Metres between ground samples, and how many there are along each edge.
const CELL := 2.0
const SIDE := 321
## Heights over the valley floor of the shelf and the rim.
const SHELF := 14.0
const RIM := 40.0
## How far past the floor's edge each step of the wall starts and ends.
const SHELF_FROM := 6.0
const SHELF_TO := 18.0
const RIM_TO := 26.0
## The risk zones run along the valley: the river mouth is the outer ring,
## the Narrows and the lake the middle, the glacier head the core.
const MIDDLE_FROM_Z := 40.0
const CORE_FROM_Z := -150.0
## Where the Stilled Engine lies across the valley head, turned a little
## off square, on a bed of ground levelled for it (`engine_bed`).
const ENGINE_Z := -235.0
const ENGINE_RADIUS := 22.0
const ENGINE_LENGTH := 76.0
const ENGINE_YAW := PI / 2.0 + 0.12
## How far its axis stands over the bed: most of the drum is out of the ice.
const ENGINE_AXIS := ENGINE_RADIUS * 0.2
## The bed reaches this far past the drum, then blends back into the valley
## over the skirt.
const ENGINE_PAD := 6.0
const ENGINE_SKIRT := 18.0
## The Engine's inside (DESIGN.md "The Engine's inside"), measured in the
## drum's own frame (`engine_frame`): x across it (+ toward the glacier, the
## hatch on -x), y up from its axis, z along it (+ east). The hull is
## `ENGINE_HULL` thick, its outside where the old solid drum's was.
const ENGINE_HULL := 1.2
const ENGINE_SEGMENTS := 40
## The Drum Hall's floor is the bed, about 40 m across and 75 m long.
const HALL_FLOOR := -ENGINE_AXIS
## The hatch: a doorway through the hull on the valley side, floor to lintel.
const HATCH_Z := -12.0
const HATCH_WIDTH := 9.0
const HATCH_HEIGHT := 7.6
## Catwalks along both walls, this high over the floor, and how wide.
const CATWALK_UP := 8.0
const CATWALK_WIDTH := 3.2
## The Shaft: a well in the hall's east end with two switchback ramps
## (`SHAFT_RAMP` wide) down `SHAFT_DEPTH` metres, a landing halfway, to a
## floor where the way on to the Coil Galleries waits, sealed for now.
const SHAFT_FROM_Z := 6.0
const SHAFT_TO_Z := 31.0
const SHAFT_HALF := 11.0
const SHAFT_DEPTH := 26.0
const SHAFT_RAMP := 9.0
const SHAFT_LANDING := 4.0
## The Shaft's foot runs on west under the hall's floor, so the second ramp
## comes down into open floor rather than at a wall.
const SHAFT_FOOT := 7.0
## The valley's ground is dropped out of the way under the Shaft this far
## past its walls, so the heightfield's slope stays under the hall's floor.
const SHAFT_CLEAR := 3.0
## The Coil Galleries, on the Shaft's floor east of it, under the valley
## floor: two long halls 14 m across joined by three cross halls (a loop to
## fight round), coil alcoves off their outer walls and a channel of frozen
## coolant down the south hall. Each room is [x0, x1, z0, z1] in the drum's
## frame, all `GALLERY_UP` high.
const GALLERY_FLOOR := HALL_FLOOR - SHAFT_DEPTH
const GALLERY_UP := 9.0
const GALLERY_ROOMS := [
	[-5.0, 5.0, 31.0, 38.0],
	[-6.0, 6.0, 38.0, 48.0],
	[-6.0, 6.0, 69.0, 79.0],
	[-6.0, 6.0, 100.0, 110.0],
	[6.0, 20.0, 38.0, 110.0],
	[-20.0, -6.0, 38.0, 110.0],
	[20.0, 26.0, 52.0, 60.0],
	[20.0, 26.0, 84.0, 92.0],
	[-26.0, -20.0, 52.0, 60.0],
	[-26.0, -20.0, 84.0, 92.0],
	[-5.0, 5.0, 110.0, 114.0],
]
## The frozen coolant down the south gallery: the cold bites hardest there.
## A raised walkway along the north gallery's outer wall ([x0, x1, z0, z1]
## of its deck), `WALKWAY_UP` over the floor and reached by a ramp at each
## end, the galleries' high ground (like the hall's catwalks, a way round,
## not the way through).
const WALKWAY := [16.0, 20.0, 47.0, 101.0]
const WALKWAY_UP := 4.5
const WALKWAY_RAMP := 8.0
const GALLERY_COOLANT := [-15.0, -11.0, 40.0, 108.0]
## The Descent: a well past the galleries' east end, three ramps
## (`DESCENT_LANE` wide, each down a third of `DESCENT_DROP`) switching back
## along it between landings, to its foot, where the cable lift stops and the
## door to the Heart stands open in the east wall.
const DESCENT_FROM_Z := 114.0
const DESCENT_TO_Z := 176.0
const DESCENT_HALF := 11.0
const DESCENT_LANE := 10.0
const DESCENT_DROP := 40.0
const DESCENT_LANDING := 6.0
const DESCENT_FOOT := 18.0
const DESCENT_FLOOR := GALLERY_FLOOR - DESCENT_DROP
## How far the well's roof stands over the galleries' roof.
const DESCENT_ROOF := 3.0
## Where the collision ground is cut away ([x0, x1, z0, z1]) so the way on
## from the Shaft's foot passes the edge of the ground dropped under it. It is
## all under the hall's floor, so nobody can reach the hole from above.
const ENGINE_HOLE := [-6.5, 6.5, 32.5, 36.3]
## The cable lift (`WorldDef`'s "lift_stop"): its stop in the hall, its stop
## at the Descent's foot, and the switch beside that one that powers it
## (x, z in the drum's frame).
const LIFT_ID := "engine"
const LIFT_TOP := Vector2(15.5, -8.0)
const LIFT_FOOT := Vector2(-7.0, 169.0)
const LIFT_SWITCH := Vector2(-9.0, 174.0)
const LIFT_STOP := 2.6
const LIFT_CAGE := 6.0
## The Heart (DESIGN.md "The Engine's inside"): through a door
## `HEART_DOOR` wide in the Descent's east wall, a short way on
## (`HEART_WAY` long) to a round chamber `HEART_RADIUS` round its middle at
## `HEART_Z` and `HEART_UP` high, on the Descent's floor. A balcony runs
## round it `HEART_BALCONY` up (`HEART_LEDGE` deep), reached by a ramp up
## each side; four coolant pylons stand round the middle, the frozen core
## hangs over it, and the vault is in the far wall.
const HEART_KEEPER := "heart_warden"
const HEART_DOOR := 10.0
const HEART_DOOR_UP := 8.0
const HEART_WAY := 6.0
const HEART_RADIUS := 34.0
const HEART_Z := DESCENT_TO_Z + 1.0 + HEART_WAY + HEART_RADIUS
const HEART_UP := 34.0
const HEART_SEGMENTS := 40
const HEART_BALCONY := 9.0
const HEART_LEDGE := 3.5
## The pylons, at (+-`HEART_PYLON`, +-`HEART_PYLON`) off the middle, and
## the purge lanes they vent across the floor (`WorldDef`'s "purge"): the
## two diagonals together, then the two rows together.
const HEART_PYLON := 12.0
const PYLON_RADIUS := 1.8
const PURGE_WIDTH := 5.0
const PURGE_DAMAGE := 26.0
## The wall sockets the Heart Warden calls Wardens out of, by their angle
## from the far wall (the door is at 180).
const HEART_SOCKETS := [45.0, -45.0, 135.0, -135.0]
## How far round its middle the Heart Warden keeps its ground, and seconds
## before it wakes again after it falls.
const HEART_GROUND := 22.0
const HEART_RESPAWN := 600.0
## How far round the hatch the Engine Sentinel keeps its guard.
const SENTINEL_GROUND := 16.0
## The valley's end: the glacier climbs behind it (and the pack ice at the
## mouth past its mirror), so nothing on the ground lies further out.
const VALLEY_HEAD_Z := 262.0
## The frozen lake where the valley widens.
const LAKE_Z := -95.0
const LAKE_RADIUS := Vector2(44.0, 40.0)
## The middle of the lake is thin ice (`WorldDef.thin_ice`): within this
## share of its radius a heavy vehicle breaks through. The shore ice holds.
const THIN_ICE := 0.7
## The planet's land past the map's edge rises this far, to meet the
## heightfield's mountains there (DESIGN.md "Planet kit").
const FAR_RIM := 80.0
## It starts at the map's own height all round, low past the river mouth and
## high past the walls, and takes this far to become the planet's.
const FAR_BLEND := 180.0
## The planet's props stand this far past the rim's top, or further.
const PROPS_PAST_RIM := 24.0


## The ground the Engine lies on, levelled flat.
static func engine_bed() -> float:
	return floor_at(ENGINE_Z)


## The drum's own frame: its axis along local z, at `ENGINE_AXIS` over the bed.
static func engine_frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, ENGINE_YAW), Vector3(centre(ENGINE_Z), engine_bed() + ENGINE_AXIS, ENGINE_Z))


## A point in the drum's own frame.
static func engine_local(pos: Vector3) -> Vector3:
	if not _engine_known:
		_engine_inverse = engine_frame().affine_inverse()
		_engine_known = true
	return _engine_inverse * pos


static var _engine_inverse := Transform3D.IDENTITY
static var _engine_known := false


## Whether a point is inside the Engine: in the Drum Hall, down the Shaft,
## in the Coil Galleries or down the Descent.
static func inside_engine(pos: Vector3) -> bool:
	var p := engine_local(pos)
	var inner := ENGINE_RADIUS - ENGINE_HULL
	if absf(p.z) < ENGINE_LENGTH * 0.5 and p.x * p.x + p.y * p.y < inner * inner and p.y > HALL_FLOOR - 0.5:
		return true
	if absf(p.x) < SHAFT_HALF and p.z > SHAFT_FROM_Z - SHAFT_FOOT and p.z < SHAFT_TO_Z \
			and p.y > GALLERY_FLOOR - 0.5 and p.y <= HALL_FLOOR - 0.5:
		return true
	if p.y > GALLERY_FLOOR - 0.5 and p.y <= GALLERY_FLOOR + GALLERY_UP:
		for room: Array in GALLERY_ROOMS:
			if p.x > room[0] and p.x < room[1] and p.z > room[2] and p.z < room[3]:
				return true
	if absf(p.x) < DESCENT_HALF and p.z > DESCENT_FROM_Z and p.z < DESCENT_TO_Z \
			and p.y > DESCENT_FLOOR - 0.5 and p.y < GALLERY_FLOOR + GALLERY_UP + DESCENT_ROOF:
		return true
	return in_heart(pos)


## Whether a point is in the Heart or the way on to it from the Descent.
static func in_heart(pos: Vector3) -> bool:
	var p := engine_local(pos)
	if p.y <= DESCENT_FLOOR - 0.5 or p.y >= DESCENT_FLOOR + HEART_UP:
		return false
	if Vector2(p.x, p.z - HEART_Z).length() < HEART_RADIUS:
		return true
	return absf(p.x) < HEART_DOOR * 0.5 and p.z >= DESCENT_TO_Z - 0.5 and p.z <= HEART_Z


## Whether a point stands on the galleries' frozen coolant.
static func on_coolant(pos: Vector3) -> bool:
	var p := engine_local(pos)
	var c: Array = GALLERY_COOLANT
	return p.x > c[0] and p.x < c[1] and p.z > c[2] and p.z < c[3] \
			and p.y > GALLERY_FLOOR - 0.5 and p.y < GALLERY_FLOOR + 3.0


## How far down the Engine a point is: 0 in the hall, 1 at the Shaft's foot
## and in the galleries, 2 down the Descent, 3 in the Heart.
static func engine_depth(pos: Vector3) -> int:
	var p := engine_local(pos)
	if p.y > HALL_FLOOR - 2.0:
		return 0
	if p.y > GALLERY_FLOOR - 2.0:
		return 1
	if p.z > DESCENT_TO_Z:
		return 3
	return 2


## How far out on the lake a point is: 0 at its middle, 1 at its shore.
static func lake_reach(x: float, z: float) -> float:
	return Vector2((x - centre(z)) / LAKE_RADIUS.x, (z - LAKE_Z) / LAKE_RADIUS.y).length()
## Ramps cut into the walls up to the shelf: which side, where the top is,
## and which way along the valley they run down.
const RAMPS := [
	{"side": -1.0, "top": 175.0, "down": 1.0},
	{"side": 1.0, "top": 60.0, "down": 1.0},
	{"side": -1.0, "top": -60.0, "down": 1.0},
	{"side": 1.0, "top": -185.0, "down": 1.0},
]
const RAMP_LENGTH := 50.0
const RAMP_WIDTH := 8.0
## The strongpoints, on the shelves and at the lake's north shore. Held by
## the Wardens to begin with.
const POSTS := [
	{"name": "Echo Post", "z": 150.0, "side": -1.0, "shelf": true},
	{"name": "Drift Post", "z": -142.0, "side": 0.0, "shelf": false},
	{"name": "Vigil Post", "z": -200.0, "side": 1.0, "shelf": true},
]
## Heater huts on the shelves: where to warm up and something worth a look.
## The "landmark" one, the first past the river mouth, holds a lamp out over
## the shelf's edge so it is found from the valley floor.
const HUTS := [
	{"z": 205.0, "side": 1.0, "landmark": true},
	{"z": 95.0, "side": -1.0},
	{"z": 20.0, "side": 1.0},
	{"z": -30.0, "side": -1.0},
	{"z": -105.0, "side": 1.0},
	{"z": -205.0, "side": -1.0},
]
## Ruined shacks on the shelves, between the huts: four walls with a doorway
## toward the valley, one wall broken open and the front of the roof fallen
## in. Out of the wind but unheated, so they chill you slowly instead of
## hurting (`WorldDef.indoor_chill`), and a whiteout leaks in.
const RUINS := [
	{"z": 150.0, "side": 1.0},
	{"z": 30.0, "side": -1.0},
	{"z": -55.0, "side": 1.0},
	{"z": -120.0, "side": -1.0},
]
## The rooms (`WorldDef`'s "indoors" markers): how much a heated hut warms
## anywhere inside (gentler than standing at its heater, so you thaw over a
## few seconds), and how much of a whiteout's extra cold gets into an
## open-fronted hut and into a broken ruin.
const HUT_HEAT := 5.0
const HUT_LEAK := 0.5
const RUIN_LEAK := 0.6
## Warm vents on the valley floor, between the huts up on the shelves: the
## Engine's old heat lines still breathe here (z, and how far off the middle,
## clear of the frozen river).
const VENTS := [
	{"z": 200.0, "off": 18.0},
	{"z": 120.0, "off": -18.0},
	{"z": 40.0, "off": 17.0},
	{"z": -20.0, "off": -17.0},
	{"z": -70.0, "off": 46.0},
	{"z": -178.0, "off": -24.0},
]
## How much warmth each kind of place gives back, a second, and how far it
## reaches (see "The cold" in `WorldDef`).
const HEATER := {"radius": 3.4, "warmth": 10.0}
const VENT := {"radius": 3.5, "warmth": 6.0}
const CAMP := {"radius": 7.0, "warmth": 10.0}
const HATCH := {"radius": 5.0, "warmth": 8.0}
## The air rising over a warm vent and, gentler and lower, over a beacon's
## heat lamp (`RisingAir`): how wide, how fast, how high over it. Neither goes over
## a jetpack's own ceiling, so no flier gets anywhere a rig could not.
const VENT_AIR := {"radius": 12.0, "rise": 6.0, "top": 40.0}
const BEACON_AIR := {"radius": 10.0, "rise": 5.0, "top": 27.0}
## How much of the steam it carries up shows, at its thickest.
const AIR_SHOWN := 0.11
## The warm beacons: the only way out of the valley (`WorldDef.sign_out_at_beacons`).
## A beacon is a mast on the floor whose heat lamp powers up the lift home
## while someone holds it, so each one is also somewhere warm to stand.
const BEACONS := [
	{"name": "Mouth Beacon", "z": 232.0, "off": -22.0},
	{"name": "Narrows Beacon", "z": -2.0, "off": 24.0},
	{"name": "Lakeshore Beacon", "z": -60.0, "off": -40.0},
	{"name": "Glacier Beacon", "z": -180.0, "off": 24.0},
]
const BEACON := {"radius": 6.0, "warmth": 8.0}
## The warm beacon's model (ChatGPT's, `astra-pilot` in the project
## folder), where its levels of detail take over (`Look.authored_lods`),
## and its foot and lamp head as the model's collision guides give them
## (size, middle above the ground); the mast is the 0.5 m box below.
const BEACON_MODEL := "res://assets/props/ice/beacon.glb"
const BEACON_LOD_SWITCH := [30.0, 90.0]
const BEACON_FOOT := [Vector3(1.6, 0.6, 1.6), 0.3]
const BEACON_HEAD := [Vector3(1.1, 1.1, 0.5), 5.2]
## How far up its mast a beacon's lamp is, and the light it throws: how
## strong and how far (m). The glow in the air is `_dress_lamp_glow`'s.
const BEACON_LAMP_UP := 5.6
const BEACON_LIGHT := 11.0
const BEACON_LIGHT_REACH := 22.0
## The glow of anything warm, in the air round it.
const AMBER := Color(1.0, 0.5, 0.17)
## Old listening posts on the rims, reached only by flight.
const LISTENING := [
	{"z": 175.0, "side": 1.0},
	{"z": 110.0, "side": -1.0},
	{"z": 5.0, "side": 1.0},
	{"z": -60.0, "side": -1.0},
	{"z": -125.0, "side": -1.0},
	{"z": -190.0, "side": 1.0},
]

## Kept from the first map built in this run: { navmesh }.
static var _shared := {}
## The ground may be worked out on another thread ahead of a visit
## (`prepare_shared`); whoever comes second waits for the first.
static var _ground_lock := Mutex.new()
## The shared ground, { heights, collision, tiles, solid, far_land }, kept
## apart from `_shared` so only this is ever touched from two threads, and
## only under the lock.
static var _ground_shared := {}

var nav_region: NavigationRegion3D
var terrain: Terrain
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _huts: Array[Dictionary] = []
var _posts: Array[Vector3] = []
var _engine_at := Vector3.ZERO
var _vents: Array[Vector3] = []
var _beacons: Array[Vector3] = []
## Each beacon's mast box and the way its face is turned (toward the valley's middle).
var _beacon_masts: Array[Node3D] = []
var _beacon_turns: Array[float] = []
var _camp := Vector3.ZERO
## Bot spawn spots, placed last in order of `rank`: the Raid fills the first
## `bot_count` markers at the start, so a mix of both factions comes first.
var _bot_spots: Array[Dictionary] = []
var _weather: Node3D
# Blue Divide study. Never tint the cached Glacier ground or the lake sheet.
var _divide_rock: ShaderMaterial
var _divide_falls: ShaderMaterial
var _basalt_rock: ShaderMaterial
var _divide_amount := 0.0
var _divide_mood: Look.WarMood
## The basalt crest over each rim along the pilot stretch: { variant, frame,
## lift (its share of the modelled height) }.
var _crest: Array[Dictionary] = []
## The heaps of fallen columns at the cliffs' feet: each one's frame.
var _talus: Array[Transform3D] = []
## The cold heard (view only; null where `Look` is off): the wind off the
## ice, the Engine's hum under it and the ice groaning far off.
var _soundscape: Soundscape
## The planet the map stands on (`WorldDef.planet_type`), set before it
## enters the tree; a map made on its own (as the checks do) takes the
## Glacier.
var planet: PlanetType
## The valley floor's rocks wear the planet's ground, so their tops hold
## snow and their sides show the banded rock of the walls.
var ROCK: Material

## The slabs along the walls are the valley's own rock, matte and banded,
## with snow lying on their ledges and tops (not polished blue concrete,
## which shone like metal under a low sun).
@onready var ICE_WALL := Look.surface("rock", {"tint": Color(0.62, 0.66, 0.74), "snow": 0.85, "snow_patchy": 0.55,
		"grime": 0.0, "scale": 0.09, "saturation": 0.45})
@onready var STEEL := Look.surface("metal", {"tint": Color(0.42, 0.46, 0.52), "snow": 0.8, "grime": 0.5, "scale": 0.3,
		"window_glow": Color(1.0, 0.6, 0.3), "lit_windows": 0.15})
@onready var HULL := Look.surface("metal", {"tint": Color(0.34, 0.38, 0.44), "snow": 0.45, "grime": 0.6, "scale": 0.08})
@onready var HULL_DARK := Look.surface("metal", {"tint": Color(0.22, 0.25, 0.3), "snow": 0.4, "grime": 0.7, "scale": 0.1})
@onready var DECK := Look.surface("metal", {"tint": Color(0.3, 0.33, 0.38), "snow": 0.25, "grime": 0.55, "scale": 0.15})
@onready var FROST := Look.surface("metal", {"tint": Color(0.78, 0.86, 0.95), "snow": 1.0, "grime": 0.0, "scale": 0.3})
@onready var COOLANT := Look.surface("metal", {"tint": Color(0.5, 0.78, 0.92), "snow": 0.6, "grime": 0.0, "scale": 0.2,
		"rough_mult": 0.15})


func _ready() -> void:
	set_process(false)
	if planet == null:
		planet = PlanetTypes.get_type("glacier")
	ROCK = Planet.ground_material(planet)
	_seed_layout()
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Geometry"
	add_child(nav_region)
	# A client arriving under the lane between worlds builds the valley a
	# step a frame (`_pause`), counted as building (`Look.building`) so the
	# lane holds and `Raid._setup` waits for it. Every step runs in the same
	# order, so the layout's random numbers come out the same.
	_spread = Look.spread_dressing and get_parent() is Raid \
			and (get_parent() as Raid).mode == Raid.Mode.CLIENT
	if _spread:
		Look.building(self)
	for step: Callable in [_build_environment, _build_ground, _build_walls, _build_crest, _build_talus, _build_mouth,
			_build_posts, _build_huts, _build_ruins, _build_listening_posts, _build_floor, _build_engine, _build_vents,
			_build_beacons, _build_deep_beacon, _place_bot_spots, _place_lore]:
		if not await _pause():
			return
		await step.call()
	if _spread:
		Look.built(self)
		_spread = false
	_dress()
	if Look.enabled:
		add_child(make_soundscape())
	set_process(Look.enabled)


## Whether this copy is built a step a frame (`_ready`).
var _spread := false


## Between two steps of a build spread over frames: carries on at once
## while the frame has room (`Look.breathe`). False if the map went.
func _pause() -> bool:
	if not _spread:
		return true
	return await Look.breathe(self)


## The valley's sound (`docs/systems/audio.md`): a cold wind always blowing, the
## Engine's deep hum under everything (louder inside it, where the wind
## drops away), now and then far gunfire from the posts, and the ice
## groaning somewhere out in the valley.
func make_soundscape() -> Soundscape:
	_soundscape = Soundscape.new()
	_soundscape.name = "Soundscape"
	_soundscape.wind_sound = "wind_cold"
	_soundscape.wind_db = -14.0
	_soundscape.rumble_db = Vector2(-34.0, -26.0)
	_soundscape.fire_rate = Vector2(0.02, 0.3)
	_soundscape.fire_distance = 70.0
	_soundscape.accents = [
		{"sound": "ice_crack", "rate": 0.05, "db": Vector2(-30.0, -20.0), "distance": Vector2(40.0, 120.0)},
	]
	return _soundscape


func _seed_layout() -> void:
	_rng.seed = LAYOUT_SEED
	_noise.seed = LAYOUT_SEED
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.02


## Works out the ground every copy of this map shares, and the far land's
## mesh, on a map that is never added to the tree (`WorldDef.prepare_map`, off
## the main thread).
func prepare_shared() -> void:
	terrain = Terrain.new()
	terrain.cell = CELL
	terrain.side = SIDE
	_ground_lock.lock()
	if not _ground_shared.has("heights"):
		_seed_layout()
		_share_ground()
	terrain.heights = _ground_shared["heights"]
	_ground_lock.unlock()
	if Look.enabled:
		_ground_lock.lock()
		if not _ground_shared.has("far_land"):
			planet = PlanetTypes.get_type("glacier")
			_ground_shared["far_land"] = Planet.horizon_arrays(planet.horizon, far_land(), terrain.extent() * 0.5)
		_ground_lock.unlock()
	terrain.free()
	terrain = null


## Shapes the ground and keeps it for every copy of this map
## (`_ground_shared`, its lock held).
func _share_ground() -> void:
	terrain.shape(_height)
	_ground_shared["collision"] = _cut_holes(terrain.collision_data(), int(terrain.extent()) + 1)
	_ground_shared["tiles"] = terrain.tile_arrays()
	_ground_shared["heights"] = terrain.heights


func bake_navigation() -> void:
	if not _shared.has("navmesh"):
		var navmesh := NavigationMesh.new()
		navmesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
		navmesh.geometry_collision_mask = Actor.LAYER_WORLD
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


## Where the wind lifts snow off an edge in a storm (`WeatherView`'s
## spindrift): along both rims' crests and the shelves' lips, every
## `RIDGE_STEP` metres down the valley.
const RIDGE_STEP := 14.0
var _ridges := PackedVector3Array()


func weather_ridges() -> PackedVector3Array:
	if not _ridges.is_empty():
		return _ridges
	var z := VALLEY_HEAD_Z
	while z > -VALLEY_HEAD_Z:
		for side: float in [-1.0, 1.0]:
			for out: float in [RIM_TO, SHELF_FROM]:
				var x := centre(z) + side * (half_width(z) + out)
				_ridges.append(Vector3(x, ground_height(x, z), z))
		z -= RIDGE_STEP
	return _ridges


func _process(_delta: float) -> void:
	_light_lift()
	_light_heart()
	Look.show_lamp_glow(1.0 - Look.weather_cover)
	# The snow blows round whoever is looking, not over the whole valley.
	var camera := get_viewport().get_camera_3d()
	if camera != null and _divide_rock != null:
		_divide_light(camera.global_position)
	if camera != null and is_instance_valid(_weather):
		# None falls inside the Engine.
		_weather.visible = not inside_engine(camera.global_position)
		if _soundscape != null:
			_soundscape.shelter = 0.0 if _weather.visible else 1.0
		_weather.global_position = Vector3(camera.global_position.x, camera.global_position.y - 8.0,
				camera.global_position.z)


# Keep the cold fill along the valley and its shelves. Return to the original
# Glacier light as the lake opens up. WarMood still owns the sky and storm.
func _divide_light(eye: Vector3) -> void:
	if eye.z <= LAKE_Z and _divide_amount == 0.0:
		return
	var amount := smoothstep(LAKE_Z, float(BEACONS[2]["z"]), eye.z)
	amount *= 1.0 - smoothstep(280.0, 295.0, eye.z)
	var beyond := absf(eye.x - centre(eye.z)) - half_width(eye.z)
	amount *= 1.0 - smoothstep(SHELF_TO, RIM_TO + 8.0, beyond)
	amount *= 1.0 - smoothstep(SHELF + 6.0, RIM, eye.y - floor_at(eye.z))
	if amount == _divide_amount:
		return
	_divide_amount = amount
	var rock_a: Color = planet.ground.rock_a
	var rock_b: Color = planet.ground.rock_b
	_divide_rock.set_shader_parameter("rock_a", rock_a.lerp(Color("405670"), amount))
	_divide_rock.set_shader_parameter("rock_b", rock_b.lerp(Color("2f4056"), amount))
	_divide_rock.set_shader_parameter("cap_on_slopes", lerpf(planet.ground.cap_on_slopes, 0.065, amount))
	_divide_falls.set_shader_parameter("tint", Color.WHITE.lerp(Color("9cddf6"), amount))
	if _divide_mood != null:
		var base: Color = planet.calm.ambient_color
		var fill := base.lerp(Color("6086b4"), amount)
		_divide_mood.calm.ambient_color = fill
		_divide_mood.env.ambient_light_color = fill.lerp(_divide_mood.storm.ambient_color, _divide_mood.storm_shown)


func _build_environment() -> void:
	# A war that ended long ago: a cold grey day over the snow, the
	# Glacier's low sun pale behind cloud, and a blue haze down the valley. The only warm colours
	# are the heaters' and the Engine's one teal light. The planet's storm
	# mood is the heart of a whiteout (DESIGN.md "Frostline"): the sun gone
	# to a pale smear, a body a shape at 30 m and gone by 70 m.
	Planet.atmosphere(self, planet)
	_divide_mood = get_node_or_null("WarMood") as Look.WarMood
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		# A low sun throws long shadows: reach far enough to keep them.
		Look.GameSettings.fit_sun(sun, 220.0)
	Look.weather(self, "snow", 40.0, 24.0)
	_weather = get_node_or_null("Weather")


# --- The shape of the valley ------------------------------------------------------

## The middle of the valley floor at `z`: it bends gently.
static func centre(z: float) -> float:
	return 16.0 * sin(z / 70.0)


## How far the floor reaches either side of the middle at `z`.
static func half_width(z: float) -> float:
	if z > 150.0:
		return 80.0
	if z > MIDDLE_FROM_Z:
		return lerpf(30.0, 80.0, smoothstep(MIDDLE_FROM_Z, 150.0, z))
	if z > -40.0:
		return lerpf(62.0, 30.0, smoothstep(-40.0, MIDDLE_FROM_Z, z))
	return 62.0


## The height of the valley floor at `z`: level at the mouth, a step up to
## the lake, and a climb onto the glacier.
static func floor_at(z: float) -> float:
	if z > -40.0:
		return lerpf(4.0, 0.0, smoothstep(-40.0, 280.0, z))
	if z > CORE_FROM_Z:
		return 4.0
	return lerpf(4.0, 26.0, smoothstep(CORE_FROM_Z, -300.0, z))


## Where on the shelf of `side` (-1 west, 1 east) a thing at `z` stands.
static func shelf_point(z: float, side: float) -> Vector2:
	return Vector2(centre(z) + side * (half_width(z) + (SHELF_FROM + SHELF_TO) * 0.5), z)


static func rim_point(z: float, side: float) -> Vector2:
	return Vector2(centre(z) + side * (half_width(z) + RIM_TO + 10.0), z)


func _height(x: float, z: float) -> float:
	var across := x - centre(z)
	var d := absf(across)
	var w := half_width(z)
	var f := floor_at(z)
	var n := _noise.get_noise_2d(x, z)
	var h := f + n * 0.4
	var t := d - w
	if d < w:
		# The river cut, frozen over, and the lake.
		if z > -40.0 and d < 12.0:
			h = f - 0.8 * (1.0 - smoothstep(8.0, 12.0, d))
		var lake := Vector2(across / LAKE_RADIUS.x, (z - LAKE_Z) / LAKE_RADIUS.y).length()
		if lake < 1.15:
			h = lerpf(f - 0.6, h, smoothstep(0.95, 1.15, lake))
	else:
		var shelf := SHELF + n * 0.5
		var rim := RIM + n * 3.0
		if t < SHELF_FROM:
			h = f + shelf * smoothstep(0.0, SHELF_FROM, t)
		elif t < SHELF_TO:
			h = f + shelf
		elif t < RIM_TO + 14.0:
			h = f + lerpf(shelf, rim, smoothstep(SHELF_TO, RIM_TO, t))
		else:
			# Mountains past the rim: nobody goes there.
			h = f + rim + smoothstep(RIM_TO + 14.0, RIM_TO + 40.0, t) * 50.0
	# Ramps: a ledge along the foot of the wall that climbs from the floor to
	# the shelf, wide enough to walk and drive up.
	for ramp: Dictionary in RAMPS:
		if signf(across) != float(ramp["side"]):
			continue
		var along := (z - float(ramp["top"])) * float(ramp["down"])
		if along < -2.0 or along > RAMP_LENGTH or t < -RAMP_WIDTH or t > SHELF_FROM + 1.0:
			continue
		h = maxf(h, f + SHELF * (1.0 - clampf(along / RAMP_LENGTH, 0.0, 1.0)))
	# The valley head: the glacier climbs behind the Engine and closes the end.
	h += smoothstep(-262.0, -310.0, z) * 60.0
	# The river mouth runs out onto a frozen sea that rises into pack ice.
	h += smoothstep(296.0, 318.0, z) * 30.0
	return _engine_ground(x, z, h)


## The Engine's bed: flat under the drum and round it, blending back into
## the valley over the skirt, and dropped away under the Shaft (its floor
## and walls are the Engine's own; the drop stays under the hall's floor).
static func _engine_ground(x: float, z: float, h: float) -> float:
	var p := engine_local(Vector3(x, 0.0, z))
	if absf(p.x) < SHAFT_HALF + SHAFT_CLEAR and p.z > SHAFT_FROM_Z - SHAFT_FOOT - SHAFT_CLEAR \
			and p.z < SHAFT_TO_Z + SHAFT_CLEAR:
		return engine_bed() - SHAFT_DEPTH
	var across := maxf(absf(p.x) - ENGINE_RADIUS - ENGINE_PAD, 0.0)
	var along := maxf(absf(p.z) - ENGINE_LENGTH * 0.5 - ENGINE_PAD, 0.0)
	return lerpf(engine_bed(), h, smoothstep(0.0, ENGINE_SKIRT, Vector2(across, along).length()))


func _build_ground() -> void:
	terrain = Terrain.new()
	terrain.name = "Ground"
	terrain.cell = CELL
	terrain.side = SIDE
	_ground_lock.lock()
	if not _ground_shared.has("heights"):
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
	# Nobody leaves over the mountains.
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


## Cuts the collision ground away over `ENGINE_HOLE` (a heightfield's hole
## is a NaN height), so the way on from the Shaft's foot to the galleries
## passes the edge of the ground dropped under the Shaft. Only the collision:
## the drawn ground there is under the hall's floor.
static func _cut_holes(collision: PackedFloat32Array, width: int) -> PackedFloat32Array:
	var half := (width - 1) * 0.5
	var hole: Array = ENGINE_HOLE
	var frame := engine_frame()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for corner: Vector2 in [Vector2(hole[0], hole[2]), Vector2(hole[1], hole[2]), Vector2(hole[0], hole[3]),
			Vector2(hole[1], hole[3])]:
		var at := frame * Vector3(corner.x, 0.0, corner.y)
		low = Vector2(minf(low.x, at.x), minf(low.y, at.z))
		high = Vector2(maxf(high.x, at.x), maxf(high.y, at.z))
	for iz in range(maxi(int(floorf(low.y + half)), 0), mini(int(ceilf(high.y + half)) + 1, width)):
		for ix in range(maxi(int(floorf(low.x + half)), 0), mini(int(ceilf(high.x + half)) + 1, width)):
			var p := engine_local(Vector3(ix - half, 0.0, iz - half))
			if p.x > hole[0] and p.x < hole[1] and p.z > hole[2] and p.z < hole[3]:
				collision[iz * width + ix] = NAN
	return collision


func _ground(at: Vector2) -> Vector3:
	return terrain.on_ground(at.x, at.y)


## The cliff band: both walls drawn as one continuous cliff of layered rock,
## pieces modelled in Blender (`tools/blender/ice/cliff_band.py`) set one
## after another along each wall, overlapping so their joints hide. "low"
## pieces stand from the valley floor to the shelf, "high" ones from the
## shelf to the rim. Each has a box of collision a little proud of its
## face's mean, leaning back as the face does, so what you see is about what
## you stand against; without `Look` the box is what is drawn. The low band
## is cover along the wall's foot, and it leaves the ramps open.
## { variant, upper, side, frame (the piece's model space: x along the wall,
## y up from its foot, -z toward the valley), height, icefall, body }.
var _band: Array[Dictionary] = []
const BAND_STEP := 13.0
const BAND_LOW := 6
const BAND_HIGH := 4
## The modelled heights of a low and a high piece, foot to lip.
const BAND_MODEL_LOW := 14.6
const BAND_MODEL_HIGH := 27.0
## How far the faces lean back for each metre they climb (the model's).
const BAND_LEAN := 0.12
## Where each band's foot stands, metres past the floor's edge.
const BAND_LOW_AT := 0.6
const BAND_HIGH_AT := 17.6
## Its collision: this far in front of the face's mean, this deep.
const BAND_PROUD := 0.3
const BAND_DEPTH := 6.0
## Lower pieces given over to icefalls, spread down the valley.
const ICEFALLS := 6


## Shattered basalt (Caleb's pick for the pilot stretch at the river mouth):
## all down the outer ring, the walls you see from there, both
## walls are broken columns (`tools/blender/ice/basalt.py`) in place of the
## layered band's pieces, piece for piece, so the solid, the ramps and the
## shelves are the band's own.
const BASALT_TO := MIDDLE_FROM_Z
## The crest: a third tier of columns from the rim's back up the mountain,
## the stretch's skyline. How far past the floor's edge its foot stands, how
## tall it is modelled, and how high its top is in each quarter of each piece
## along the wall (basalt.py's CREST_TOPS).
const CREST_AT := 43.0
const CREST_TOPS := [
	[41.0, 46.0, 43.0, 35.0],
	[31.0, 38.0, 44.0, 48.0],
	[45.0, 39.0, 33.0, 37.0],
	[42.0, 47.0, 40.0, 44.0],
]
## The heaps of fallen columns: how many shapes, and how high and how far out
## from the wall a heap's solid slope runs.
const TALUS := 3
const TALUS_SCALE := 1.3
const TALUS_SIZE := Vector3(5.0, 1.35, 2.7) * TALUS_SCALE


## Whether the walls at `z` are the pilot stretch's basalt.
static func in_basalt(z: float) -> bool:
	return z > BASALT_TO


## Where a piece of the band stands: its frame, from the wall's line at `z`.
static func band_frame(z: float, side: float, upper: bool, floor_y: float, past := -999.0) -> Transform3D:
	var t := past if past > -999.0 else (BAND_HIGH_AT if upper else BAND_LOW_AT)
	var x := func(zz: float) -> float: return centre(zz) + side * (half_width(zz) + t)
	var along := Vector3(float(x.call(z + 1.0)) - float(x.call(z - 1.0)), 0.0, 2.0).normalized()
	# Its back toward the wall, its face toward the valley.
	var into := Vector3.UP.cross(along).normalized()
	if signf(into.x) != side:
		into = -into
	var basis := Basis(Vector3.UP.cross(into).normalized(), Vector3.UP, into)
	return Transform3D(basis, Vector3(x.call(z), floor_y + (SHELF if upper else 0.0), z))


func _build_walls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 37
	var z := 290.0
	var lows: Array[int] = []
	# The pieces of a kind were cut in order from one long wall: laid in
	# order down each wall (its model x runs down the valley on the east
	# wall, up it on the west) each meets the next with its layers lined up.
	var along := 0
	while z > -262.0:
		for side: float in [-1.0, 1.0]:
			for upper: bool in [false, true]:
				var count := BAND_HIGH if upper else BAND_LOW
				var variant := posmod(along if side > 0.0 else -along, count)
				if not upper and _on_ramp(z, side):
					_ramp_piece(z, side, rng, variant)
					continue
				var f := floor_at(z)
				var frame := band_frame(z, side, upper, f)
				var height := (RIM - SHELF + 1.0) if upper else (SHELF + 0.2)
				var piece := {"variant": variant,
						"upper": upper, "side": side, "frame": frame, "height": height, "icefall": false, "ramp": false}
				piece["body"] = _band_box(piece)
				if not upper:
					lows.append(_band.size())
				_band.append(piece)
		z -= BAND_STEP
		along += 1
	# The icefalls: lower pieces spread down the valley, alternating sides.
	for n in ICEFALLS:
		var from := int((n + 0.5) / ICEFALLS * lows.size())
		var want := 1.0 if n % 2 == 0 else -1.0
		for j in range(from, mini(from + 4, lows.size())):
			var piece: Dictionary = _band[lows[j]]
			if float(piece["side"]) == want:
				piece["icefall"] = true
				# The ice stands in front of the rock: its collision does too.
				(piece["body"] as Node3D).free()
				piece["body"] = _band_box(piece)
				break


## Under a ramp's open edge, where the ramp's side drops to the floor: a low
## piece as tall as the ramp stands there, its lip sloping with the ramp
## (sheared, not tilted, so its foot stays sunk). The ramp's own ground is
## the solid there; the rock is drawn on its face. None where the ramp is
## too low to show a face.
func _ramp_piece(z: float, side: float, rng: RandomNumberGenerator, variant: int) -> void:
	for ramp: Dictionary in RAMPS:
		if float(ramp["side"]) != side:
			continue
		var down := float(ramp["down"])
		var along := (z - float(ramp["top"])) * down
		if along < -8.0 or along > RAMP_LENGTH + 8.0:
			continue
		if along < 0.0 or along > RAMP_LENGTH:
			# Past either end of the ramp the wall is whole again, but a box
			# here would stand over the ramp's top or foot: drawn only.
			_band.append({"variant": variant, "upper": false, "side": side,
					"frame": band_frame(z, side, false, floor_at(z)), "height": SHELF + 0.2, "icefall": false,
					"ramp": true, "body": null})
			return
		var rise := SHELF * (1.0 - along / RAMP_LENGTH)
		if rise < 2.5:
			if in_basalt(z):
				# Too low to show a side, but the wall over it runs on.
				_band.append({"variant": variant, "upper": false, "side": side,
						"frame": band_frame(z, side, false, floor_at(z)), "height": SHELF + 0.2, "icefall": false,
						"ramp": true, "body": null})
			return
		var frame := band_frame(z, side, false, floor_at(z), -RAMP_WIDTH - 3.4)
		# The lip follows the ramp: its height changes along the wall.
		var slope := -SHELF / RAMP_LENGTH * down
		frame.basis.x += Vector3.UP * frame.basis.x.z * slope
		# Columns only meet laid in order; the layered pieces are mixed.
		var edge_mixed := rng.randi() % BAND_LOW
		var edge := {"variant": variant if in_basalt(z) else edge_mixed, "upper": false, "side": side, "frame": frame,
				"height": rise - 0.3, "icefall": false, "ramp": true, "body": null}
		# Solid up to the ramp's lowest point along it (a box can't slope).
		var lowest := rise - SHELF / RAMP_LENGTH * BAND_STEP * 0.7
		if lowest > 1.0:
			edge["body"] = _band_box({"frame": Transform3D(frame.basis.orthonormalized(), frame.origin),
					"height": lowest, "icefall": false})
		_band.append(edge)
		# And the wall over the ramp's inner side, from the ramp up to the
		# shelf: level at the top, its foot sunk under the ramp at its low
		# end. It stands where the wall's slope rises past the ramp.
		var low := maxf(rise - SHELF / RAMP_LENGTH * BAND_STEP * 0.7, 0.0)
		if SHELF - low < 0.8:
			return
		var inner_mixed := rng.randi() % BAND_LOW
		var past := SHELF_FROM * _rise_at(rise / SHELF) - 1.0
		var inner := band_frame(z, side, false, floor_at(z) + low - 0.6, past)
		_band.append({"variant": variant if in_basalt(z) else inner_mixed, "upper": false, "side": side, "frame": inner,
				"height": SHELF + 0.8 - low, "icefall": false, "ramp": true, "body": null})
		return


## The crest over both rims along the basalt, solid in four steps a piece as
## its columns stand. It runs down to nothing where the basalt ends. (Nobody
## walks up here, but a rig can reach the rim in front of it.)
func _build_crest() -> void:
	var z := 290.0
	var along := 0
	while in_basalt(z):
		var lift := lerpf(0.35, 1.0, smoothstep(BASALT_TO - BAND_STEP, BASALT_TO + BAND_STEP * 2.5, z))
		for side: float in [-1.0, 1.0]:
			var variant := posmod(along if side > 0.0 else -along, CREST_TOPS.size())
			var rim := centre(z) + side * (half_width(z) + CREST_AT - 3.0)
			var frame := band_frame(z, side, false, terrain.height_at(rim, z) - 0.6, CREST_AT)
			_crest.append({"variant": variant, "frame": frame, "lift": lift})
			var lean := Basis(Vector3.RIGHT, atan(BAND_LEAN))
			var wide := BAND_STEP * _along(frame) / 4.0
			for k in 4:
				var size := Vector3(wide + 0.2, float(CREST_TOPS[variant][k]) * lift + 3.0, BAND_DEPTH)
				var local := Vector3((k - 1.5) * wide, 0.0, 0.0) \
						+ lean * Vector3(0.0, size.y * 0.5 - 3.0, size.z * 0.5 - BAND_PROUD)
				var body := _box(size, frame * local, ICE_WALL)
				body.basis = frame.basis * lean
				body.add_to_group("basalt_crest")
		z -= BAND_STEP
		along += 1


## How much longer a piece is laid than modelled: by as much as the wall runs
## slant to the valley's axis, so one piece reaches the next's start.
static func _along(frame: Transform3D) -> float:
	return 1.0 / maxf(absf(frame.basis.x.normalized().z), 0.5)


## Fallen columns heaped against the basalt's foot, clear of the ramps, the
## icefalls and the landmark hut's cables: a slope you can step up, solid
## under the rock that is drawn. Its own RNG.
func _build_talus() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 53
	for piece: Dictionary in _band:
		var frame: Transform3D = piece["frame"]
		var z := frame.origin.z + rng.randf_range(-3.0, 3.0)
		var skip := rng.randf() < 0.3
		if skip or piece["upper"] or piece["ramp"] or piece["icefall"] or not in_basalt(z):
			continue
		var side: float = piece["side"]
		if HUTS.any(func(h: Dictionary) -> bool: return h["side"] == side and absf(float(h["z"]) - z) < 8.0):
			continue
		var out := band_frame(z, side, false, 0.0)
		var foot := out * Vector3(0.0, 0.0, -1.5)
		out.origin.y = terrain.height_at(foot.x, foot.z)
		_talus.append(out)
		var tilt := Basis(Vector3.RIGHT, -atan2(TALUS_SIZE.y, TALUS_SIZE.z))
		var size := Vector3(TALUS_SIZE.x, 1.0, Vector2(TALUS_SIZE.y, TALUS_SIZE.z).length())
		var middle := Vector3(0.0, TALUS_SIZE.y * 0.5, -TALUS_SIZE.z * 0.5) - tilt.y * size.y * 0.5
		var body := _box(size, out * middle, ROCK)
		body.basis = out.basis * tilt
		body.add_to_group("basalt_talus")


## Where a smoothstep reaches `share` (0 to 1): how far up the wall's foot
## (as a share of `SHELF_FROM`) its slope stands at that share of the shelf.
static func _rise_at(share: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for i in 20:
		var mid := (lo + hi) * 0.5
		if smoothstep(0.0, 1.0, mid) < share:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## A piece's collision: a box from below its foot to its lip, the face a
## little proud of the rock's mean (further, for an icefall's ice), leaning
## back with the face.
func _band_box(piece: Dictionary) -> Node3D:
	var frame: Transform3D = piece["frame"]
	var height: float = piece["height"]
	var proud := BAND_PROUD + (ICE_PROUD if piece["icefall"] else 0.0)
	var lean := Basis(Vector3.RIGHT, atan(BAND_LEAN))
	var size := Vector3(BAND_STEP + 0.6, height + 3.0, BAND_DEPTH)
	var local := lean * Vector3(0.0, size.y * 0.5 - 3.0, size.z * 0.5 - proud)
	var body := _box(size, frame * local, ICE_WALL)
	body.basis = frame.basis * lean
	return body


func _on_ramp(z: float, side: float) -> bool:
	for ramp: Dictionary in RAMPS:
		var along := (z - float(ramp["top"])) * float(ramp["down"])
		if float(ramp["side"]) == side and along > -8.0 and along < RAMP_LENGTH + 8.0:
			return true
	return false


## The river mouth: where players arrive, with a depot either side of the
## river and a few rocks to land behind.
func _build_mouth() -> void:
	for i in 6:
		var z := 268.0 + (i % 2) * 10.0
		var x := centre(z) + (floori(i / 2.0) - 1) * 34.0 + (6.0 if i % 2 else -6.0)
		_add_marker("spawn_player", _ground(Vector2(x, z)))
	# The camp's fire between the spawns, to set out warm and come back to.
	_camp = _ground(Vector2(centre(262.0) + 17.0, 262.0))
	_add_warmth(_camp, CAMP)
	for side: float in [-1.0, 1.0]:
		var at := Vector2(centre(250.0) + side * 30.0, 250.0)
		_add_depot(_ground(at), Vector2(side, 0.0))
		_add_rocks(at + Vector2(side * 8.0, -6.0), 2)


## The three strongpoints: a hut and a low wall round its yard, a depot
## beside it, a cache inside and the Wardens who hold it.
func _build_posts() -> void:
	for post: Dictionary in POSTS:
		var z: float = post["z"]
		var side: float = post["side"]
		var at := shelf_point(z, side) if post["shelf"] else Vector2(centre(z), z)
		var base := _ground(at)
		_posts.append(base)
		var marker := _add_marker("strongpoint", base)
		marker.set_meta("name", post["name"])
		marker.set_meta("radius", 13.0)
		marker.set_meta("holder", "warden")
		marker.set_meta("holder_name", "the Wardens")
		# The hut stands against the wall, open toward the valley.
		var facing := -side if side != 0.0 else 1.0
		var hut_at := at + Vector2(-facing * 3.0, 0.0) if side != 0.0 else at + Vector2(0, -6.0)
		_add_hut(_ground(hut_at), facing, true)
		for k in 3:
			var spot := at + Vector2(facing * 6.0, (k - 1) * 6.0) if side != 0.0 else at + Vector2((k - 1) * 7.0, 7.0)
			var wall := _box(Vector3(5.0, 1.4, 0.8), _ground(spot) + Vector3(0, 0.5, 0), STEEL)
			wall.rotation.y = PI / 2.0 if side != 0.0 else 0.0
		_add_depot(_ground(at + (Vector2(0, -9.0) if side != 0.0 else Vector2(-12.0, 0))))
		_add_marker("spawn_cache", base + Vector3(0, 0.1, 0))
		for k in 2:
			_bot_spot(_ground(at + Vector2(facing * 3.0, (k * 2 - 1) * 4.0)), "warden", 0 if k == 0 else 3,
					"post " + str(post["name"]), 13.0)


## A heater hut: three walls and a roof against the cliff, open toward the
## valley, with a heater at the back.
func _build_huts() -> void:
	for hut: Dictionary in HUTS:
		var at := shelf_point(hut["z"], hut["side"])
		_add_hut(_ground(at), -float(hut["side"]), false, hut.get("landmark", false))
		_add_marker("spawn_cache", _ground(at) + Vector3(0, 0.1, 0))


## The landmark hut's lamp arm (`tools/blender/ice/heater_hut.py`), in the
## hut's space: its mast, its boom and the lamp at its end, each a size and
## its middle.
const HUT_ARM := [
	[Vector3(0.3, 4.1, 0.3), Vector3(2.75, 5.45, 1.2)],
	[Vector3(0.2, 0.44, 11.4), Vector3(2.75, 6.6, 5.7)],
	[Vector3(1.2, 1.6, 1.2), Vector3(2.75, 5.3, 11.0)],
]
## How far from a hut's middle a cover rock must stand, so none is inside it
## or shuts its way in.
const HUT_CLEAR := 7.0
const HUT_MODEL := "res://assets/props/ice/heater_hut.glb"
## The same hut without the arm, and the strongpoints' taller one.
const HUT_PLAIN_MODEL := "res://assets/props/ice/heater_hut_plain.glb"
const HUT_POST_MODEL := "res://assets/props/ice/heater_hut_post.glb"


func _add_hut(base: Vector3, facing: float, post: bool, landmark := false) -> void:
	var hut := Node3D.new()
	hut.position = base
	# The open side faces +X when `facing` is 1, -X when it is -1.
	hut.rotation.y = PI / 2.0 * facing
	nav_region.add_child(hut)
	var height := 3.4 if not post else 4.2
	for part: Array in [
			[Vector3(6.4, height, 0.3), Vector3(0, height * 0.5, -2.6)],
			[Vector3(0.3, height, 5.2), Vector3(-3.1, height * 0.5, 0)],
			[Vector3(0.3, height, 5.2), Vector3(3.1, height * 0.5, 0)],
			[Vector3(6.8, 0.3, 5.8), Vector3(0, height + 0.15, 0)],
			# The heater against the back wall.
			[Vector3(1.4, 1.4, 0.9), Vector3(0, 0.7, -1.9)]]:
		_box(part[0], part[1], STEEL, hut)
	if landmark:
		for part: Array in HUT_ARM:
			_box(part[0], part[1], STEEL, hut)
	_huts.append({"at": base, "facing": facing, "height": height, "post": post, "landmark": landmark, "node": hut})
	# Its heater warms the inside of the hut.
	_add_warmth(base + hut.basis * Vector3(0, 0, -0.6), HEATER)
	_add_room(base, hut.rotation.y, Vector3(6.1, height, 5.1), HUT_HEAT, HUT_LEAK)


## Ruined shacks on the shelves (`RUINS`): out of the wind, no heater.
func _build_ruins() -> void:
	for ruin: Dictionary in RUINS:
		var at := shelf_point(ruin["z"], ruin["side"])
		var base := _ground(at)
		var shack := Node3D.new()
		shack.position = base
		# The doorway faces the valley (local +Z, turned like a hut).
		shack.rotation.y = PI / 2.0 * -float(ruin["side"])
		nav_region.add_child(shack)
		for part: Array in [
				# The back wall and the whole left wall.
				[Vector3(7.0, 3.2, 0.3), Vector3(0, 1.6, -3.0)],
				[Vector3(0.3, 3.2, 6.0), Vector3(-3.5, 1.6, 0)],
				# The right wall, broken open toward the front.
				[Vector3(0.3, 1.2, 6.0), Vector3(3.5, 0.6, 0)],
				[Vector3(0.3, 2.0, 2.8), Vector3(3.5, 2.2, -1.6)],
				# The front wall either side of the doorway.
				[Vector3(2.6, 3.2, 0.3), Vector3(-2.2, 1.6, 3.0)],
				[Vector3(2.6, 3.2, 0.3), Vector3(2.2, 1.6, 3.0)],
				# What is left of the roof, the front fallen in.
				[Vector3(7.4, 0.3, 4.2), Vector3(0, 3.35, -1.1)]]:
			_box(part[0], part[1], STEEL, shack)
		_add_room(base, shack.rotation.y, Vector3(6.7, 3.2, 5.7), 0.0, RUIN_LEAK)
		# Something worth the look, in the back corner.
		_add_marker("spawn_cache", base + shack.basis * Vector3(-2.4, 0.1, -2.0))


## A room out of the open cold (`WorldDef`'s "indoors"): a box `size` big
## standing at `at`, turned by `yaw`.
func _add_room(at: Vector3, yaw: float, size: Vector3, heat: float, leak: float) -> void:
	var room := _add_marker("indoors", at)
	room.rotation.y = yaw
	room.set_meta("size", size)
	room.set_meta("heat", heat)
	room.set_meta("leak", leak)


## Old listening posts on the rims: a bunker and a mast, with the rooftop
## haul on top. Wardens keep watch from some of them.
func _build_listening_posts() -> void:
	for i in LISTENING.size():
		var spot: Dictionary = LISTENING[i]
		var at := rim_point(spot["z"], spot["side"])
		var base := _ground(at)
		_box(Vector3(5, 4, 5), base + Vector3(0, 1.8, 0), STEEL)
		_box(Vector3(1, 8, 1), base + Vector3(0, 7.8, 0), STEEL)
		# The dish on the bunker's roof.
		var top := base + Vector3(0, 3.8, 0)
		SolidProp.place(nav_region, "Antenna_2.glb", 2.2, top + Vector3(1.4, 0, 1.0), -float(spot["side"]) * PI / 2.0, 0.5)
		_add_marker("spawn_cache", base + Vector3(0, 4.0, 0)).set_meta("loot_source", "rooftop")
		if i % 2 == 0:
			_bot_spot(_ground(at + Vector2(-float(spot["side"]) * 4.0, 0)), "warden", 2, "listening %d" % i, 8.0)


## The valley floor: rock for cover in a few repeated shapes, caches among
## them, and the Feral packs' dens in the Narrows and round the lake.
func _build_floor() -> void:
	var placed := 0
	var attempts := 0
	while placed < 46 and attempts < 400:
		attempts += 1
		var z := _rng.randf_range(-215.0, 285.0)
		var w := half_width(z) - RAMP_WIDTH - 4.0
		var x := centre(z) + _rng.randf_range(-w, w)
		if absf(x - centre(z)) < 13.0 and z > -40.0:
			continue
		var lake := Vector2((x - centre(z)) / LAKE_RADIUS.x, (z - LAKE_Z) / LAKE_RADIUS.y).length()
		if lake < 1.2 or absf(z - ENGINE_Z) < ENGINE_RADIUS + 8.0:
			continue
		_add_rocks(Vector2(x, z), _rng.randi_range(1, 3))
		if placed % 4 == 0:
			_add_marker("spawn_cache", _ground(Vector2(x + 3.5, z)))
		placed += 1
	# Four dens, each pocket at least 85 m from the next and from any
	# Warden's (DESIGN.md "Enemy layout": you never pull two at once).
	var dens: Array[float] = [100.0, 15.0, -75.0, LAKE_Z + LAKE_RADIUS.y]
	for k in dens.size():
		var z := dens[k]
		var side := 1.0 if k % 2 == 0 else -1.0
		var w := half_width(z) * (0.6 if absf(z - LAKE_Z) > LAKE_RADIUS.y else 0.95)
		# A pack of three to a den, close together, so they set out as one.
		var den := Vector2(centre(z) + side * w, z)
		for p in 3:
			_bot_spot(_ground(den + Vector2(-side * 3.0 * p, (p - 1) * 3.0)), "feral", 1, "den %d" % k, 14.0)


## The cover rocks (`_add_rocks`): { body, size }. Their boxes are the
## solid; `_dress_rocks` draws a boulder modelled in Blender
## (`tools/blender/ice/boulders.py`) filling each box.
var _rocks: Array[Dictionary] = []


func _add_rocks(at: Vector2, count: int) -> void:
	var shapes := [Vector3(3, 1.6, 2.2), Vector3(5, 2.4, 3), Vector3(2, 1.2, 2)]
	for k in count:
		var size: Vector3 = shapes[(k + int(absf(at.x))) % 3]
		var spot := at + Vector2(_rng.randf_range(-2.5, 2.5), _rng.randf_range(-2.5, 2.5))
		# Drawn before the check, so a rock left out moves no other.
		var turned := Vector3(0, _rng.randf() * TAU, _rng.randf_range(-0.08, 0.08))
		if _huts.any(func(h: Dictionary) -> bool: return spot.distance_to(Vector2(h["at"].x, h["at"].z)) < HUT_CLEAR):
			continue
		var rock := _box(size + Vector3(0, 0.6, 0), _ground(spot) + Vector3(0, size.y * 0.5 - 0.3, 0), ROCK)
		rock.rotation = turned
		_rocks.append({"body": rock, "size": size + Vector3(0, 0.6, 0)})


## The Stilled Engine: a colossal drum lying across the valley head, ribbed
## and finned, and hollow (DESIGN.md "The Engine's inside"). Its back is the
## relay's old perch, the richest cache outside, reached only by flight; the
## foot of it is the core, with the core's caches round its hatch and the
## Engine Sentinel on guard. Through the hatch is the Drum Hall, and in the
## hall's east end the Shaft goes down.
func _build_engine() -> void:
	var frame := engine_frame()
	var base := Vector3(frame.origin.x, engine_bed(), frame.origin.z)
	_engine_at = base
	var engine := StaticBody3D.new()
	engine.name = "Engine"
	engine.collision_layer = Actor.LAYER_WORLD
	engine.collision_mask = 0
	engine.transform = frame
	_build_hull(engine)
	_build_hall(engine)
	_build_lift_top(engine)
	_build_shaft(engine)
	_flush_parts(engine)
	# Each level is its own mesh, so the lamps of one light it alone (a
	# mesh takes only so many lights).
	_build_galleries(engine)
	_flush_parts(engine)
	_build_descent(engine)
	_flush_parts(engine)
	_build_heart(engine)
	_flush_parts(engine)
	# In once it is whole: the physics engine fits a body in the world
	# together again for every shape it is given, and this one has hundreds
	# (100 ms of a trip in, against 6).
	nav_region.add_child(engine)
	# The intake rings at its east end and the cooling fins along its back.
	for k in 3:
		_cylinder(engine, ENGINE_RADIUS - 4.0 - k * 5.0, 1.2, Vector3(0, 0, ENGINE_LENGTH * 0.5 + 0.4 + k * 0.4),
				HULL_DARK if k % 2 == 0 else HULL)
	for k in 7:
		_box(Vector3(8.0, 7.0, 1.2), Vector3(-6.0, ENGINE_RADIUS + 2.5, -18.0 + k * 6.0), HULL_DARK, engine)
	_add_marker("spawn_cache", base + Vector3(4.0, ENGINE_RADIUS * 1.2 + 0.2, 0)).set_meta("loot_source", "relay")
	# The Engine still breathes a little warmth out of its hatch.
	_add_warmth(_ground(_flat(frame * Vector3(-ENGINE_RADIUS - 3.0, HALL_FLOOR, HATCH_Z))), HATCH)
	# The defence grid's boss, the Engine Sentinel, guards the hatch.
	var boss := _add_marker("spawn_boss", _ground(_flat(frame * Vector3(-ENGINE_RADIUS - 9.0, HALL_FLOOR, HATCH_Z + 4.0))))
	boss.set_meta("faction", "warden")
	boss.set_meta("boss", "sentinel")
	boss.set_meta("radius", SENTINEL_GROUND)
	for x: float in [-14.0, 0.0, 14.0]:
		_add_marker("spawn_cache", _ground(Vector2(base.x + x, base.z + ENGINE_RADIUS + 7.0))).set_meta("loot_source", "cache_core")
	for x: float in [-20.0, 20.0]:
		_bot_spot(_ground(Vector2(base.x + x, base.z + ENGINE_RADIUS + 12.0)), "warden", 4, "core", 14.0)
	_add_rocks(Vector2(base.x - 10.0, base.z + ENGINE_RADIUS + 16.0), 3)
	_add_rocks(Vector2(base.x + 12.0, base.z + ENGINE_RADIUS + 18.0), 2)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


## A solid part of a body, in the body's own space, turned by `basis`. Its
## shape is drawn with every other part of the same material as one mesh
## (`_flush_parts`): the Engine is hundreds of parts.
func _part(body: StaticBody3D, size: Vector3, at: Vector3, material: Material, basis := Basis.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.transform = Transform3D(basis, at)
	body.add_child(col)
	var mesh := BoxMesh.new()
	mesh.size = size
	_batch(material).append([MeshArrays.of(mesh, 0), Transform3D(basis, at)])


## Material -> its pieces for `MeshArrays.joined`, filled by `_part` and `_tank`.
var _batches := {}


func _batch(material: Material) -> Array:
	return _batches.get_or_add(material, [])


## Turns every batch into one mesh on `body`.
func _flush_parts(body: Node3D) -> void:
	for material: Material in _batches:
		var mesh := MeshArrays.mesh_of(MeshArrays.joined(_batches[material]))
		mesh.surface_set_material(0, material)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		body.add_child(node)
	_batches.clear()


## A slab from `low` to `high` (each (z, y) in the drum's frame, its top
## along that line) between `x_from` and `x_to`: a ramp.
func _slope(body: StaticBody3D, x_from: float, x_to: float, a: Vector2, b: Vector2, material: Material,
		thick := 0.8) -> void:
	var run := b - a
	var tilt := atan2(-run.y, run.x)
	var basis := Basis(Vector3.RIGHT, tilt)
	var mid := Vector3((x_from + x_to) * 0.5, (a.y + b.y) * 0.5, (a.x + b.x) * 0.5)
	_part(body, Vector3(x_to - x_from, thick, run.length()), mid - basis.y * thick * 0.5, material, basis)


## The hull: a ring of panels round the axis (none under the bed), cut by
## the hatch, the six bands round it and the two end walls.
func _build_hull(engine: StaticBody3D) -> void:
	var step := TAU / ENGINE_SEGMENTS
	var mid := ENGINE_RADIUS - ENGINE_HULL * 0.5
	var width := step * ENGINE_RADIUS + 0.3
	for i in ENGINE_SEGMENTS:
		var a := -PI + (float(i) + 0.5) * step
		var up := cos(a) * mid
		if up < HALL_FLOOR - 2.5:
			continue
		var basis := Basis(Vector3.BACK, -a)
		var at := Vector3(sin(a), cos(a), 0.0) * mid
		if sin(a) < -0.5 and up < HALL_FLOOR + HATCH_HEIGHT - 2.0:
			# The hatch's opening, floor to lintel, on the valley side.
			var west := HATCH_Z - HATCH_WIDTH * 0.5 + ENGINE_LENGTH * 0.5
			var east := ENGINE_LENGTH * 0.5 - HATCH_Z - HATCH_WIDTH * 0.5
			_part(engine, Vector3(width, ENGINE_HULL, west), at + Vector3(0, 0, -ENGINE_LENGTH * 0.5 + west * 0.5), HULL, basis)
			_part(engine, Vector3(width, ENGINE_HULL, east), at + Vector3(0, 0, ENGINE_LENGTH * 0.5 - east * 0.5), HULL, basis)
		else:
			_part(engine, Vector3(width, ENGINE_HULL, ENGINE_LENGTH), at, HULL, basis)
		for k in 6:
			var z := -ENGINE_LENGTH * 0.4 + k * ENGINE_LENGTH * 0.16
			if up > HALL_FLOOR - 2.5:
				_part(engine, Vector3(width + 0.2, 1.4, 2.4), Vector3(sin(a), cos(a), 0.0) * (ENGINE_RADIUS + 0.7)
						+ Vector3(0, 0, z), HULL_DARK, basis)
	# The hatch's frame: a post either side and the lintel over it.
	var face := -(ENGINE_RADIUS - ENGINE_HULL * 0.5)
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(1.8, HATCH_HEIGHT + 1.0, 1.0),
				Vector3(face, HALL_FLOOR + (HATCH_HEIGHT + 1.0) * 0.5, HATCH_Z + side * (HATCH_WIDTH * 0.5 + 0.5)), HULL_DARK)
	_part(engine, Vector3(1.8, 1.0, HATCH_WIDTH + 2.0), Vector3(face, HALL_FLOOR + HATCH_HEIGHT + 0.5, HATCH_Z), HULL_DARK)
	# The end walls, laid in strips across the drum's round.
	var y := HALL_FLOOR - 1.0
	while y < ENGINE_RADIUS:
		var strip := minf(1.6, ENGINE_RADIUS - y)
		var level := y + strip * 0.5
		var rim := ENGINE_RADIUS - 0.3
		var half := sqrt(maxf(rim * rim - level * level, 0.0))
		for end: float in [-1.0, 1.0]:
			_part(engine, Vector3(half * 2.0, strip, ENGINE_HULL),
					Vector3(0, level, end * (ENGINE_LENGTH * 0.5 - ENGINE_HULL * 0.5)), HULL_DARK)
		y += strip


## How far across the hall is at a height `up` over its axis.
static func _hall_half(up: float) -> float:
	var inner := ENGINE_RADIUS - ENGINE_HULL
	return sqrt(maxf(inner * inner - up * up, 0.0))


## The Drum Hall: the bed floored over, catwalks along both walls with a
## ramp up at each end, the stator rings' frozen vanes overhead, fallen
## vanes and crates for cover, coolant tanks, the engine bay's heater, two
## caches and the hall's guards.
func _build_hall(engine: StaticBody3D) -> void:
	var f := HALL_FLOOR
	var half := _hall_half(f)
	var west := -ENGINE_LENGTH * 0.5
	var east := ENGINE_LENGTH * 0.5
	# The floor, round the Shaft's well.
	_part(engine, Vector3(half * 2.0, 1.0, SHAFT_FROM_Z - west), Vector3(0, f - 0.48, (west + SHAFT_FROM_Z) * 0.5), DECK)
	_part(engine, Vector3(half * 2.0, 1.0, east - SHAFT_TO_Z), Vector3(0, f - 0.48, (east + SHAFT_TO_Z) * 0.5), DECK)
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(half - SHAFT_HALF, 1.0, SHAFT_TO_Z - SHAFT_FROM_Z),
				Vector3(side * (half + SHAFT_HALF) * 0.5, f - 0.48, (SHAFT_FROM_Z + SHAFT_TO_Z) * 0.5), DECK)
	# Catwalks along both walls, a railing on the open side, ramps up.
	var walk := f + CATWALK_UP
	var out := _hall_half(walk + 2.0) - 0.4
	var inner := out - CATWALK_WIDTH
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(CATWALK_WIDTH, 0.4, ENGINE_LENGTH - 2.4), Vector3(side * (out - CATWALK_WIDTH * 0.5), walk - 0.2, 0), STEEL)
		for span: Vector2 in [Vector2(west + 1.2, -27.0), Vector2(-11.0, 7.0), Vector2(23.0, east - 1.2)]:
			_part(engine, Vector3(0.2, 1.1, span.y - span.x), Vector3(side * inner, walk + 0.55, (span.x + span.y) * 0.5), HULL_DARK)
		var lane := Vector2(side * (inner - 3.4), side * inner)
		_slope(engine, minf(lane.x, lane.y), maxf(lane.x, lane.y), Vector2(-26.0, walk), Vector2(-12.0, f), STEEL, 0.5)
		_slope(engine, minf(lane.x, lane.y), maxf(lane.x, lane.y), Vector2(8.0, f), Vector2(22.0, walk), STEEL, 0.5)
	# The stator rings: frozen vanes standing in from the hull overhead.
	for z: float in [-24.0, 0.0, 22.0]:
		for k in 9:
			var a := (float(k) - 4.0) * 0.3
			if cos(a) < 0.5:
				continue
			var vane_mid := ENGINE_RADIUS - ENGINE_HULL - 4.0
			_part(engine, Vector3(1.2, 8.0, 2.4), Vector3(sin(a), cos(a), 0.0) * vane_mid + Vector3(0, 0, z), STEEL,
					Basis(Vector3.BACK, -a))
	# Fallen vanes, low cover; crates and coolant tanks to stand behind.
	for spot: Array in HALL_VANES:
		var at: Vector2 = spot[0]
		_part(engine, Vector3(9.0, 1.4, 2.4), Vector3(at.x, f + 0.7, at.y), STEEL, Basis(Vector3.UP, spot[1]))
	for at: Vector2 in HALL_CRATES:
		_part(engine, Vector3(3.0, 2.6, 3.0), Vector3(at.x, f + 1.3, at.y), HULL_DARK)
	for at: Vector2 in HALL_TANKS:
		_tank(engine, Vector3(at.x, f, at.y))
	var frame := engine_frame()
	_add_warmth(frame * Vector3(-6.0, f, west + 4.0), ENGINE_BAY)
	_add_marker("spawn_cache", frame * Vector3(12.0, f + 0.1, west + 4.0)).set_meta("loot_source", "engine")
	_add_marker("spawn_cache", frame * Vector3(-(out - CATWALK_WIDTH * 0.5), walk + 0.1, east - 4.0)).set_meta("loot_source", "engine")
	for at: Vector3 in [Vector3(-4.0, f, -22.0), Vector3(8.0, f, -12.0), Vector3(2.0, f, -32.0),
			Vector3(out - CATWALK_WIDTH * 0.5, walk, 0.0)]:
		_guard(frame * (at + Vector3(0, 0.1, 0)), HALL_GUARD, "hall")


## Where the hall's fallen vanes lie (x, z in the drum's frame; a turn).
const HALL_VANES := [
	[Vector2(-8.0, -28.0), 0.4], [Vector2(6.0, -20.0), -0.9], [Vector2(-10.0, -4.0), 1.2],
	[Vector2(7.0, -2.0), 0.2], [Vector2(0.0, -14.0), -0.3], [Vector2(-3.0, 2.0), 0.8],
]
const HALL_CRATES := [Vector2(-12.0, -20.0), Vector2(14.0, -32.0), Vector2(4.0, -28.0), Vector2(-14.0, 2.0)]
const HALL_TANKS := [Vector2(-17.5, -33.0), Vector2(17.5, -33.0), Vector2(-17.5, -2.0), Vector2(17.5, 2.0)]
## How far each guard keeps from its post.
const HALL_GUARD := 12.0
## How near a player comes before a pocket inside the Engine wakes (metres):
## its walls hide it from further off.
const ENGINE_WAKE := 50.0
## The lift switch's own guards stay close by it.
const SWITCH_GUARDS := [Vector2(-4.0, 173.5), Vector2(-6.5, 175.0)]
const SWITCH_GUARD := 5.0
const SHAFT_GUARD := 9.0
## The Engine's warm pockets inside: the hall's engine bay and the
## Shaft's foot. Somewhere to get warm again on the way down.
const ENGINE_BAY := {"radius": 4.0, "warmth": 9.0}


## A coolant tank standing on the floor: something solid to hide behind.
func _tank(engine: StaticBody3D, at: Vector3, radius := 1.6, height := 5.0, material: Material = null) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at + Vector3(0, height * 0.5, 0)
	engine.add_child(col)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	_batch(material if material != null else HULL_DARK).append([MeshArrays.of(mesh, 0), col.transform])


## The Shaft: walls down to its floor, a railing round its lip, the first
## ramp down along the back wall to the landing at the east end, the second
## back along the front wall to the floor. At the foot, the Shaft's heater,
## its caches, its guards and the sealed way on to the Coil Galleries.
func _build_shaft(engine: StaticBody3D) -> void:
	var f := HALL_FLOOR
	var low := f - SHAFT_DEPTH
	var mid_y := f - SHAFT_DEPTH * 0.5
	var length := SHAFT_TO_Z - SHAFT_FROM_Z
	var mid_z := (SHAFT_FROM_Z + SHAFT_TO_Z) * 0.5
	var foot := SHAFT_FROM_Z - SHAFT_FOOT
	var deep := SHAFT_TO_Z - foot
	var deep_z := (foot + SHAFT_TO_Z) * 0.5
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(1.0, SHAFT_DEPTH + 1.0, deep + 2.0), Vector3(side * (SHAFT_HALF + 0.5), mid_y - 0.5, deep_z), ICE_WALL)
		_part(engine, Vector3(0.3, 1.1, length), Vector3(side * (SHAFT_HALF + 0.15), f + 0.55, mid_z), HULL_DARK)
	_part(engine, Vector3(SHAFT_HALF * 2.0 + 2.0, SHAFT_DEPTH + 1.0, 1.0), Vector3(0, mid_y - 0.5, foot - 0.5), ICE_WALL)
	# The east wall, cut by the way on to the Coil Galleries.
	var door := GALLERY_ROOMS[0] as Array
	var door_top := low + GALLERY_UP
	# The way on's own walls and roof (`_build_galleries`) stand in the
	# doorway's first metre, so these leave room for them.
	var jamb := float(door[1]) + 1.0
	var beside := SHAFT_HALF + 1.0 - jamb
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(beside, SHAFT_DEPTH + 1.0, 1.0),
				Vector3(side * (jamb + beside * 0.5), mid_y - 0.5, SHAFT_TO_Z + 0.5), ICE_WALL)
	_part(engine, Vector3(jamb * 2.0, f - door_top - 1.0, 1.0),
			Vector3(0, (f + door_top + 1.0) * 0.5, SHAFT_TO_Z + 0.5), ICE_WALL)
	_part(engine, Vector3(SHAFT_HALF * 2.0, 1.1, 0.3), Vector3(0, f + 0.55, SHAFT_TO_Z - 0.15), HULL_DARK)
	var gap := SHAFT_HALF - SHAFT_RAMP
	_part(engine, Vector3(SHAFT_HALF + gap, 1.1, 0.3), Vector3((-SHAFT_HALF + gap) * 0.5, f + 0.55, SHAFT_FROM_Z + 0.15), HULL_DARK)
	# Down: the first ramp along the back (+x), the landing, the second along the front.
	var turn := SHAFT_TO_Z - SHAFT_LANDING
	_slope(engine, gap, SHAFT_HALF, Vector2(SHAFT_FROM_Z, f), Vector2(turn, mid_y), DECK)
	_part(engine, Vector3(SHAFT_HALF * 2.0, 0.8, SHAFT_LANDING), Vector3(0, mid_y - 0.4, turn + SHAFT_LANDING * 0.5), DECK)
	_slope(engine, -SHAFT_HALF, -gap, Vector2(SHAFT_FROM_Z, low), Vector2(turn, mid_y), DECK)
	_part(engine, Vector3(SHAFT_HALF * 2.0, 1.0, deep), Vector3(0, low - 0.48, deep_z), DECK)
	# Rails along the ramps' open sides.
	_slope(engine, gap - 0.3, gap, Vector2(SHAFT_FROM_Z, f + 1.1), Vector2(turn, mid_y + 1.1), HULL_DARK, 1.1)
	_slope(engine, -gap, -gap + 0.3, Vector2(SHAFT_FROM_Z, low + 1.1), Vector2(turn, mid_y + 1.1), HULL_DARK, 1.1)
	var frame := engine_frame()
	_add_warmth(frame * Vector3(4.0, low, turn), ENGINE_BAY)
	for at: Vector3 in [Vector3(7.0, low, SHAFT_TO_Z - 2.5), Vector3(0.0, mid_y, SHAFT_TO_Z - 2.0)]:
		_add_marker("spawn_cache", frame * (at + Vector3(0, 0.1, 0))).set_meta("loot_source", "engine")
	for at: Vector3 in [Vector3(-4.0, mid_y, turn + 2.0), Vector3(4.0, low, 18.0), Vector3(-1.0, low, turn),
			Vector3(-4.0, low, foot + 2.5)]:
		_guard(frame * (at + Vector3(0, 0.1, 0)), SHAFT_GUARD, "shaft")


## The Coil Galleries: the rooms floored, roofed and walled, cover down
## both long halls, coil stacks in the alcoves, the coolant channel, a
## heater in the middle cross hall, caches and the galleries' guards.
func _build_galleries(engine: StaticBody3D) -> void:
	var g := GALLERY_FLOOR
	var shaft := [-SHAFT_HALF, SHAFT_HALF, SHAFT_FROM_Z - SHAFT_FOOT, SHAFT_TO_Z]
	var well := [-DESCENT_HALF, DESCENT_HALF, DESCENT_FROM_Z, DESCENT_TO_Z]
	_room_walls(engine, GALLERY_ROOMS, [shaft, well], g, GALLERY_UP, HULL)
	for room: Array in GALLERY_ROOMS:
		var size := Vector2(room[1] - room[0], room[3] - room[2])
		var mid := Vector2(room[0] + room[1], room[2] + room[3]) * 0.5
		_part(engine, Vector3(size.x, 1.0, size.y), Vector3(mid.x, g + GALLERY_UP + 0.5, mid.y), HULL_DARK)
		_floor_round(engine, room, GALLERY_COOLANT, g)
	var c: Array = GALLERY_COOLANT
	_part(engine, Vector3(c[1] - c[0], 1.0, c[3] - c[2]),
			Vector3((c[0] + c[1]) * 0.5, g - 0.48, (c[2] + c[3]) * 0.5), COOLANT)
	for at: Vector2 in GALLERY_CRATES:
		_part(engine, Vector3(3.0, 2.6, 3.0), Vector3(at.x, g + 1.3, at.y), HULL_DARK)
	for spot: Array in GALLERY_HOUSINGS:
		var at: Vector2 = spot[0]
		_part(engine, Vector3(5.0, 1.6, 2.4), Vector3(at.x, g + 0.8, at.y), STEEL, Basis(Vector3.UP, spot[1]))
	for at: Vector2 in coil_spots():
		_tank(engine, Vector3(at.x, g, at.y), COIL_RADIUS, 5.0, STEEL)
		# The plinth, frost cap and conduit the dressing draws round it
		# (`_dress_gallery_shell`).
		for part: Array in [[COIL_RADIUS + 0.3, 0.4, g], [COIL_RADIUS + 0.05, 0.35, g + 5.0], [0.45, GALLERY_UP - 5.2, g + 5.2]]:
			var drum := CylinderShape3D.new()
			drum.radius = part[0]
			drum.height = part[1]
			var col := CollisionShape3D.new()
			col.shape = drum
			col.position = Vector3(at.x, float(part[2]) + float(part[1]) * 0.5, at.y)
			engine.add_child(col)
	_build_walkway(engine)
	var frame := engine_frame()
	_add_warmth(frame * Vector3(0.0, g, 74.0), ENGINE_BAY)
	for at: Vector2 in [Vector2(21.6, 56.0), Vector2(21.6, 88.0), Vector2(-21.6, 88.0), Vector2(0.0, 106.0)]:
		_add_marker("spawn_cache", frame * Vector3(at.x, g + 0.1, at.y)).set_meta("loot_source", "engine")
	for at: Vector2 in [Vector2(13.0, 46.0), Vector2(14.0, 90.0), Vector2(12.0, 72.0), Vector2(-17.5, 58.0),
			Vector2(-8.5, 96.0), Vector2(3.0, 103.0)]:
		_guard(frame * Vector3(at.x, g + 0.1, at.y), HALL_GUARD, "galleries south" if at.y < 75.0 else "galleries north")
	_guard(frame * Vector3(18.0, g + WALKWAY_UP + 0.1, 70.0), HALL_GUARD, "galleries south")


## The north gallery's walkway: a deck on posts along the outer wall, a
## ramp up at each end and a rail on its open side.
func _build_walkway(engine: StaticBody3D) -> void:
	var g := GALLERY_FLOOR
	var w: Array = WALKWAY
	var top := g + WALKWAY_UP
	var x0: float = w[0]
	var x1: float = w[1]
	var z0: float = w[2]
	var z1: float = w[3]
	_part(engine, Vector3(x1 - x0, 0.5, z1 - z0), Vector3((x0 + x1) * 0.5, top - 0.25, (z0 + z1) * 0.5), DECK)
	_slope(engine, x0, x1, Vector2(z0 - WALKWAY_RAMP, g), Vector2(z0, top), DECK)
	_slope(engine, x0, x1, Vector2(z1, top), Vector2(z1 + WALKWAY_RAMP, g), DECK)
	# The rail on the open side, up the ramps too.
	_part(engine, Vector3(0.3, 1.1, z1 - z0), Vector3(x0 + 0.15, top + 0.55, (z0 + z1) * 0.5), HULL_DARK)
	_slope(engine, x0, x0 + 0.3, Vector2(z0 - WALKWAY_RAMP + 2.0, g + 1.1 + WALKWAY_UP * 2.0 / WALKWAY_RAMP),
			Vector2(z0, top + 1.1), HULL_DARK, 1.1)
	_slope(engine, x0, x0 + 0.3, Vector2(z1, top + 1.1),
			Vector2(z1 + WALKWAY_RAMP - 2.0, g + 1.1 + WALKWAY_UP * 2.0 / WALKWAY_RAMP), HULL_DARK, 1.1)
	# Posts under its open edge.
	var z := z0 + 4.0
	while z < z1 - 2.0:
		_part(engine, Vector3(0.5, WALKWAY_UP - 0.5, 0.5), Vector3(x0 + 0.4, g + (WALKWAY_UP - 0.5) * 0.5, z), STEEL)
		z += 9.0


## Low cover down the galleries: crates, and fallen coil housings (x, z;
## a turn), clear of the coolant.
const GALLERY_CRATES := [Vector2(10.0, 58.0), Vector2(16.5, 66.0), Vector2(9.5, 84.0), Vector2(16.0, 100.0),
		Vector2(-18.0, 48.0), Vector2(-8.5, 66.0), Vector2(-18.0, 80.0), Vector2(-8.5, 90.0)]
const GALLERY_HOUSINGS := [[Vector2(13.0, 78.0), 0.3], [Vector2(-8.5, 52.0), 1.4], [Vector2(-17.5, 100.0), -0.2],
		[Vector2(12.0, 42.0), -0.5]]
const COIL_RADIUS := 1.3


## Where the Engine Coils stand: two in each alcove, against its back wall.
static func coil_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for room: Array in GALLERY_ROOMS.slice(6, 10):
		var out := 1.0 if room[0] > 0.0 else -1.0
		var back: float = room[1] if out > 0.0 else room[0]
		var mid := (float(room[2]) + float(room[3])) * 0.5
		for k: float in [-2.2, 2.2]:
			spots.append(Vector2(back - out * (COIL_RADIUS + 0.4), mid + k))
	return spots


## A room's floor at `y`, round a `hole` that some other floor fills.
func _floor_round(engine: StaticBody3D, room: Array, hole: Array, y: float) -> void:
	var x0 := maxf(room[0], hole[0])
	var x1 := minf(room[1], hole[1])
	var z0 := maxf(room[2], hole[2])
	var z1 := minf(room[3], hole[3])
	var pieces: Array = [room]
	if x0 < x1 and z0 < z1:
		pieces = [[room[0], x0, room[2], room[3]], [x1, room[1], room[2], room[3]],
				[x0, x1, room[2], z0], [x0, x1, z1, room[3]]]
	for piece: Array in pieces:
		var size := Vector2(piece[1] - piece[0], piece[3] - piece[2])
		if size.x <= 0.0 or size.y <= 0.0:
			continue
		_part(engine, Vector3(size.x, 1.0, size.y),
				Vector3((piece[0] + piece[1]) * 0.5, y - 0.48, (piece[2] + piece[3]) * 0.5), DECK)


## Walls round a set of rooms on a metre grid ([x0, x1, z0, z1], whole
## metres), from under their floor at `y` to over their roof `up` higher:
## along every edge with rock beyond, none where another room or one of the
## `open` spaces (built on their own) carries on. Runs along one line are
## one wall, stretched to close the corners.
func _room_walls(engine: StaticBody3D, rooms: Array, open: Array, y: float, up: float, material: Material) -> void:
	var inside := {}
	for room: Array in rooms:
		for ix in range(int(room[0]), int(room[1])):
			for iz in range(int(room[2]), int(room[3])):
				inside[Vector2i(ix, iz)] = true
	var near := inside.duplicate()
	for room: Array in open:
		for ix in range(int(room[0]), int(room[1])):
			for iz in range(int(room[2]), int(room[3])):
				near[Vector2i(ix, iz)] = true
	# Faces by side (+x, -x, +z, -z) and line: the cells along it.
	var faces := [{}, {}, {}, {}]
	var steps := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for cell: Vector2i in inside:
		for k in 4:
			var beyond: Vector2i = cell + steps[k]
			if near.has(beyond):
				continue
			var line := beyond.x if k < 2 else beyond.y
			var along := cell.y if k < 2 else cell.x
			var lines: Dictionary = faces[k]
			if not lines.has(line):
				lines[line] = []
			(lines[line] as Array).append(along)
	var tall := up + 2.0
	var mid_y := y + up * 0.5
	for k in 4:
		var lines: Dictionary = faces[k]
		for line: int in lines:
			var cells: Array = lines[line]
			cells.sort()
			var start: int = cells[0]
			for i in cells.size():
				var last: int = cells[i]
				if i + 1 < cells.size() and int(cells[i + 1]) == last + 1:
					continue
				var a := start
				var b := last + 1
				# Close a corner with rock beyond it.
				var before := Vector2i(line, a - 1) if k < 2 else Vector2i(a - 1, line)
				var after := Vector2i(line, b) if k < 2 else Vector2i(b, line)
				var from := float(a) - (0.0 if near.has(before) else 1.0)
				var to := float(b) + (0.0 if near.has(after) else 1.0)
				var out := float(line) + 0.5
				if k < 2:
					_part(engine, Vector3(1.0, tall, to - from), Vector3(out, mid_y, (from + to) * 0.5), material)
				else:
					_part(engine, Vector3(to - from, tall, 1.0), Vector3((from + to) * 0.5, mid_y, out), material)
				if i + 1 < cells.size():
					start = cells[i + 1]


## The Descent: the well's walls and roof, its floor, three ramps switching
## back between a landing at each end (the first and the third along the
## north lane, the second along the south), rails on every open edge, the
## foot's heater, caches and guards, the cable lift's lower stop and its
## switch, and the sealed door to the Heart in the east wall.
func _build_descent(engine: StaticBody3D) -> void:
	var g := GALLERY_FLOOR
	var step := DESCENT_DROP / 3.0
	var bottom := DESCENT_FLOOR
	var top := g + GALLERY_UP + DESCENT_ROOF
	var h := DESCENT_HALF
	var from := DESCENT_FROM_Z
	var to := DESCENT_TO_Z
	var west := from + DESCENT_LANDING
	var east := to - DESCENT_FOOT
	var length := to - from
	var mid_z := (from + to) * 0.5
	var base := bottom - 1.0
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(1.0, top - base, length + 2.0), Vector3(side * (h + 0.5), (top + base) * 0.5, mid_z), ICE_WALL)
	# The east wall, open where the door to the Heart stands.
	var post := h + 1.0 - HEART_DOOR * 0.5
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(post, top - base, 1.0), Vector3(side * (HEART_DOOR * 0.5 + post * 0.5), (top + base) * 0.5, to + 0.5), ICE_WALL)
	_part(engine, Vector3(HEART_DOOR, top - bottom - HEART_DOOR_UP, 1.0),
			Vector3(0, (top + bottom + HEART_DOOR_UP) * 0.5, to + 0.5), ICE_WALL)
	# The west wall, open where the way from the galleries comes in. The way
	# on's own walls and roof stand in its last metre.
	var door := GALLERY_ROOMS[GALLERY_ROOMS.size() - 1] as Array
	var jamb := float(door[1]) + 1.0
	_part(engine, Vector3(h * 2.0 + 2.0, g - 1.0 - base, 1.0), Vector3(0, (g - 1.0 + base) * 0.5, from - 0.5), ICE_WALL)
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(h + 1.0 - jamb, GALLERY_UP + 2.0, 1.0),
				Vector3(side * (jamb + (h + 1.0 - jamb) * 0.5), g + GALLERY_UP * 0.5, from - 0.5), ICE_WALL)
	_part(engine, Vector3(h * 2.0 + 2.0, top - g - GALLERY_UP - 1.0, 1.0),
			Vector3(0, (top + g + GALLERY_UP + 1.0) * 0.5, from - 0.5), ICE_WALL)
	_part(engine, Vector3(h * 2.0 + 2.0, 1.0, length + 2.0), Vector3(0, top + 0.5, mid_z), HULL_DARK)
	_part(engine, Vector3(h * 2.0, 1.0, length), Vector3(0, bottom - 0.48, mid_z), DECK)
	# The landings: the top one level with the galleries, the east one under
	# the first ramp's foot, the west one under the top.
	_part(engine, Vector3(h * 2.0, 1.0, DESCENT_LANDING), Vector3(0, g - 0.48, from + DESCENT_LANDING * 0.5), DECK)
	_part(engine, Vector3(h * 2.0, 0.8, DESCENT_LANDING), Vector3(0, g - step - 0.4, east + DESCENT_LANDING * 0.5), DECK)
	_part(engine, Vector3(h * 2.0, 0.8, DESCENT_LANDING), Vector3(0, g - step * 2.0 - 0.4, from + DESCENT_LANDING * 0.5), DECK)
	# The ramps. The third is solid down to the floor, so nothing gets under it.
	var lane := h - DESCENT_LANE
	_slope(engine, lane, h, Vector2(west, g), Vector2(east, g - step), DECK)
	_slope(engine, -h, -lane, Vector2(west, g - step * 2.0), Vector2(east, g - step), DECK)
	_slope(engine, lane, h, Vector2(west, g - step * 2.0), Vector2(east, bottom), DECK, 14.0)
	# Rails along the ramps' inner edges and across the landings' open edges.
	_slope(engine, lane, lane + 0.3, Vector2(west, g + 1.1), Vector2(east, g - step + 1.1), HULL_DARK, 1.1)
	_slope(engine, -lane - 0.3, -lane, Vector2(west, g - step * 2.0 + 1.1), Vector2(east, g - step + 1.1), HULL_DARK, 1.1)
	_slope(engine, lane, lane + 0.3, Vector2(west, g - step * 2.0 + 1.1), Vector2(east, bottom + 1.1), HULL_DARK, 1.1)
	_part(engine, Vector3(h + lane, 1.1, 0.3), Vector3((lane - h) * 0.5, g + 0.55, west - 0.15), HULL_DARK)
	_part(engine, Vector3(lane * 2.0, 1.1, 0.3), Vector3(0, g - step + 0.55, east + 0.15), HULL_DARK)
	_part(engine, Vector3(h * 2.0, 1.1, 0.3), Vector3(0, g - step + 0.55, east + DESCENT_LANDING - 0.15), HULL_DARK)
	_part(engine, Vector3(lane * 2.0, 1.1, 0.3), Vector3(0, g - step * 2.0 + 0.55, west - 0.15), HULL_DARK)
	# Cover at the foot and on the east landing.
	for at: Vector3 in [Vector3(-6.0, g - step, east + 3.0), Vector3(3.0, bottom, 165.0), Vector3(-2.0, bottom, 161.0)]:
		_part(engine, Vector3(3.0, 2.6, 3.0), at + Vector3(0, 1.3, 0), HULL_DARK)
	# The cable lift's lower stop and its switch.
	_lift_cage(engine, Vector3(LIFT_FOOT.x, bottom, LIFT_FOOT.y), bottom + GALLERY_UP)
	_part(engine, Vector3(1.4, 1.3, 0.8), Vector3(LIFT_SWITCH.x, bottom + 0.65, LIFT_SWITCH.y + 1.2), STEEL)
	var frame := engine_frame()
	var lift_stop := _add_marker("lift_stop", frame * Vector3(LIFT_FOOT.x, bottom + 0.1, LIFT_FOOT.y))
	lift_stop.set_meta("lift", LIFT_ID)
	lift_stop.set_meta("radius", LIFT_STOP)
	var switch := _add_marker("lift_power", frame * Vector3(LIFT_SWITCH.x, bottom + 0.1, LIFT_SWITCH.y))
	switch.set_meta("lift", LIFT_ID)
	switch.set_meta("radius", LIFT_STOP)
	switch.set_meta("name", "Cable lift")
	_add_warmth(frame * Vector3(5.0, bottom, 172.0), ENGINE_BAY)
	for at: Vector3 in [Vector3(8.0, g - step, east + 3.0), Vector3(9.0, bottom, 174.0)]:
		_add_marker("spawn_cache", frame * (at + Vector3(0, 0.1, 0))).set_meta("loot_source", "engine")
	for at: Vector3 in [Vector3(4.0, g, from + 3.0), Vector3(-6.0, g - step, east + 1.5),
			Vector3(5.0, g - step * 2.0, from + 3.0), Vector3(6.0, bottom, 167.0), Vector3(-3.0, bottom, 163.5)]:
		_guard(frame * (at + Vector3(0, 0.1, 0)), SHAFT_GUARD, "descent" if at.y > bottom else "lift")
	# Two more keep the lift's switch: powering it is a fight, never free.
	for at: Vector2 in SWITCH_GUARDS:
		_guard(frame * Vector3(at.x, bottom + 0.1, at.y), SWITCH_GUARD, "lift")


## The cable lift's upper stop, in the hall beside the Shaft.
func _build_lift_top(engine: StaticBody3D) -> void:
	var f := HALL_FLOOR
	_lift_cage(engine, Vector3(LIFT_TOP.x, f, LIFT_TOP.y), f + CATWALK_UP - 1.0)
	var stop := _add_marker("lift_stop", engine_frame() * Vector3(LIFT_TOP.x, f + 0.1, LIFT_TOP.y))
	stop.set_meta("lift", LIFT_ID)
	stop.set_meta("radius", LIFT_STOP)


## A lift cage standing on the floor at `at`: a post at each corner up to
## its head at `head`, something to stand behind while it is called.
func _lift_cage(engine: StaticBody3D, at: Vector3, head: float) -> void:
	var half := LIFT_CAGE * 0.5
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_part(engine, Vector3(0.4, head - at.y, 0.4),
				Vector3(at.x + corner.x * (half - 0.2), (at.y + head) * 0.5, at.z + corner.y * (half - 0.2)), STEEL)
	_part(engine, Vector3(LIFT_CAGE, 0.5, LIFT_CAGE), Vector3(at.x, head + 0.25, at.z), HULL_DARK)


## The Heart: the way on from the Descent's door, the round chamber with its
## balcony, ramps, pylons and cover, and everything its keeper's fight is
## made of, as map markers (`WorldDef`'s "spawn_boss", "boss_socket",
## "purge" and "vault"; the deep beacon is `_build_deep_beacon`).
func _build_heart(engine: StaticBody3D) -> void:
	var bottom := DESCENT_FLOOR
	var c := HEART_Z
	var r := HEART_RADIUS
	var up := HEART_UP
	var frame := engine_frame()
	# The way on: a floor, walls (deep enough to close the chamber's wall on
	# each side of its doorway) and a roof.
	var way_from := DESCENT_TO_Z
	var way_to := c - r + 2.5
	var way_mid := (way_from + way_to) * 0.5
	_part(engine, Vector3(HEART_DOOR + 4.0, 1.0, way_to - way_from), Vector3(0, bottom - 0.48, way_mid), DECK)
	for side: float in [-1.0, 1.0]:
		_part(engine, Vector3(2.0, HEART_DOOR_UP + 1.0, way_to - way_from + 1.0),
				Vector3(side * (HEART_DOOR * 0.5 + 1.0), bottom + (HEART_DOOR_UP + 1.0) * 0.5, way_mid), ICE_WALL)
	_part(engine, Vector3(HEART_DOOR + 4.0, 1.0, way_to - way_from + 1.0), Vector3(0, bottom + HEART_DOOR_UP + 0.5, way_mid), HULL_DARK)
	_add_warmth(frame * Vector3(0, bottom, way_from + 3.0), ENGINE_BAY)
	# The chamber: floor and roof, and its wall round in segments, open at the
	# door. A segment's inner face stands at the radius.
	_part(engine, Vector3(r * 2.0 + 4.0, 1.0, r * 2.0 + 4.0), Vector3(0, bottom - 0.48, c), DECK)
	_part(engine, Vector3(r * 2.0 + 4.0, 1.0, r * 2.0 + 4.0), Vector3(0, bottom + up + 0.5, c), HULL_DARK)
	var step := TAU / HEART_SEGMENTS
	var wide := r * step + 0.3
	for i in HEART_SEGMENTS:
		var a := (float(i) + 0.5) * step
		var turn := Basis(Vector3.UP, a)
		var out := Vector3(sin(a), 0, cos(a))
		if absf(wrapf(a - PI, -PI, PI)) > step * 0.6:
			_part(engine, Vector3(wide, up + 1.0, 1.2), out * (r + 0.6) + Vector3(0, bottom + up * 0.5, c), ICE_WALL, turn)
		else:
			var over := up - HEART_DOOR_UP
			_part(engine, Vector3(wide, over + 0.5, 1.2), out * (r + 0.6) + Vector3(0, bottom + HEART_DOOR_UP + over * 0.5 + 0.25, c),
					ICE_WALL, turn)
		# The balcony round it, and its rail but where the ramps come up.
		var ledge := r - HEART_LEDGE * 0.5
		_part(engine, Vector3((r - HEART_LEDGE * 0.5) * step + 0.4, 0.8, HEART_LEDGE + 0.2),
				out * ledge + Vector3(0, bottom + HEART_BALCONY - 0.4, c), DECK, turn)
		if absf(absf(wrapf(a, -PI, PI)) - deg_to_rad(70.0)) > deg_to_rad(12.0):
			_part(engine, Vector3((r - HEART_LEDGE) * step + 0.2, 1.1, 0.3),
					out * (r - HEART_LEDGE + 0.15) + Vector3(0, bottom + HEART_BALCONY + 0.55, c), HULL_DARK, turn)
	# A ramp up each side to a landing on the balcony.
	for side: float in [-1.0, 1.0]:
		var near := 24.0
		var far := 28.5
		var xs := [near, far] if side > 0.0 else [-far, -near]
		_slope(engine, xs[0], xs[1], Vector2(c - 12.0, bottom), Vector2(c + 8.0, bottom + HEART_BALCONY), DECK, 1.0)
		var rail_x := side * near
		_slope(engine, rail_x - 0.15, rail_x + 0.15, Vector2(c - 12.0, bottom + 1.1), Vector2(c + 8.0, bottom + HEART_BALCONY + 1.1), HULL_DARK, 1.1)
		_part(engine, Vector3(r - 22.5, 0.8, 6.0), Vector3(side * (22.5 + (r - 22.5) * 0.5), bottom + HEART_BALCONY - 0.4, c + 11.0), DECK)
	# The pylons, floor to roof: cover a solo player dashes round.
	for spot: Vector2 in heart_pylons():
		_tank(engine, Vector3(spot.x, bottom, spot.y), PYLON_RADIUS, up, HULL_DARK)
		# The collar the dressing puts round its foot (`_dress_heart`).
		var collar := CylinderShape3D.new()
		collar.radius = PYLON_RADIUS + 0.6
		collar.height = 1.2
		var foot := CollisionShape3D.new()
		foot.shape = collar
		foot.position = Vector3(spot.x, bottom + 0.6, spot.y)
		engine.add_child(foot)
	# Cover: fallen housings and crates off the middle.
	for spot: Array in [[Vector2(-19.0, c - 17.0), 0.4], [Vector2(18.0, c - 19.0), -0.3], [Vector2(-21.0, c + 15.0), 1.2],
			[Vector2(20.0, c + 16.0), -1.0], [Vector2(0.0, c - 22.0), 0.0]]:
		var at: Vector2 = spot[0]
		_part(engine, Vector3(5.0, 1.6, 2.2), Vector3(at.x, bottom + 0.8, at.y), HULL_DARK, Basis(Vector3.UP, float(spot[1])))
	for at: Vector2 in [Vector2(-8.0, c - 25.0), Vector2(9.0, c + 22.0)]:
		_part(engine, Vector3(3.0, 2.6, 3.0), Vector3(at.x, bottom + 1.3, at.y), HULL_DARK)
	# The keeper, in the middle under the core.
	var boss := _add_marker("spawn_boss", frame * Vector3(0, bottom + 0.1, c + 2.0))
	boss.set_meta("faction", "warden")
	boss.set_meta("boss", HEART_KEEPER)
	boss.set_meta("keeper", true)
	boss.set_meta("radius", HEART_GROUND)
	boss.set_meta("arena", r)
	boss.set_meta("respawn", HEART_RESPAWN)
	boss.set_meta("name", "The Heart")
	# Its wall sockets, its purge lanes, its vault and the deep beacon.
	for angle: float in HEART_SOCKETS:
		var a := deg_to_rad(angle)
		var socket := _add_marker("boss_socket", frame * Vector3(sin(a) * (r - 2.5), bottom + 0.1, c + cos(a) * (r - 2.5)))
		socket.set_meta("keeper", HEART_KEEPER)
		socket.set_meta("faction", "warden")
	for lane: Array in heart_purges():
		var from: Vector2 = lane[0]
		var to: Vector2 = lane[1]
		var purge := _add_marker("purge", frame * Vector3(from.x, bottom + 0.1, from.y))
		purge.set_meta("keeper", HEART_KEEPER)
		purge.set_meta("toward", frame * Vector3(to.x, bottom + 0.1, to.y))
		purge.set_meta("width", PURGE_WIDTH)
		purge.set_meta("damage", PURGE_DAMAGE)
	var vault := _add_marker("vault", frame * Vector3(0, bottom + 0.1, c + r - 4.0))
	vault.basis = frame.basis
	vault.set_meta("keeper", HEART_KEEPER)


## The deep beacon in the Heart and its warmth, both dark while the Heart
## Warden stands. Placed after the valley's beacons, so theirs come first.
func _build_deep_beacon() -> void:
	var at := engine_frame() * Vector3(0, DESCENT_FLOOR + 0.1, HEART_Z + 20.0)
	var beacon := _add_marker("beacon", at)
	beacon.set_meta("name", "The deep beacon")
	beacon.set_meta("radius", BEACON["radius"])
	beacon.set_meta("keeper", HEART_KEEPER)
	beacon.set_meta("run", BEACONS.size() + 1)
	var warm := _add_marker("warmth", at)
	warm.set_meta("radius", BEACON["radius"])
	warm.set_meta("warmth", BEACON["warmth"])
	warm.set_meta("keeper", HEART_KEEPER)


## The pylons round the Heart's middle (x, z in the drum's frame).
static func heart_pylons() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		out.append(Vector2(k.x * HEART_PYLON, HEART_Z + k.y * HEART_PYLON))
	return out


## The purge lanes, each from a pylon's foot to the next one's ([from, to],
## x, z in the drum's frame), in the order they are vented: the two
## diagonals (an X over the middle), then the two rows (either side of it).
static func heart_purges() -> Array:
	var p := heart_pylons()
	var out := []
	for pair: Array in [[0, 2], [1, 3], [0, 1], [3, 2]]:
		var a: Vector2 = p[pair[0]]
		var b: Vector2 = p[pair[1]]
		var along := (b - a).normalized() * (PYLON_RADIUS + 0.4)
		out.append([a + along, b - along])
	return out


## A Warden of the Engine's garrison (`WorldDef`'s "spawn_guard"), one of
## its section's pocket, which wakes only when a player is close: walls
## hide it from further off.
func _guard(at: Vector3, radius: float, pocket: String) -> void:
	var marker := _add_marker("spawn_guard", at)
	marker.set_meta("faction", "warden")
	marker.set_meta("radius", radius)
	marker.set_meta("pocket", "engine " + pocket)
	marker.set_meta("wake", ENGINE_WAKE)


## The warm vents on the floor: a grate, low enough to walk over.
func _build_vents() -> void:
	for vent: Dictionary in VENTS:
		var z: float = vent["z"]
		var at := _ground(Vector2(centre(z) + float(vent["off"]), z))
		_vents.append(at)
		_add_warmth(at, VENT)
		_add_rising(at, VENT_AIR)


## The warm beacons: a mast to stand by (no random numbers, so the layout
## around them is the same as without them).
func _build_beacons() -> void:
	var striped := _divide_mast() if Look.enabled else STEEL
	for beacon: Dictionary in BEACONS:
		var z: float = beacon["z"]
		var at := _ground(Vector2(centre(z) + float(beacon["off"]), z))
		_beacons.append(at)
		var marker := _add_marker("beacon", at + Vector3(0, 0.1, 0))
		marker.set_meta("name", beacon["name"])
		marker.set_meta("radius", BEACON["radius"])
		marker.set_meta("run", _beacons.size())
		_add_warmth(at, BEACON)
		_add_rising(at + Vector3(0, BEACON_LAMP_UP, 0), BEACON_AIR)
		_beacon_masts.append(_box(Vector3(0.5, 5.0, 0.5), at + Vector3(0, 2.5, 0), striped if z > LAKE_Z else STEEL))
		# Its face (the control box) toward the valley's middle.
		var turn := PI * 0.5 * (1.0 if float(beacon["off"]) < 0.0 else -1.0)
		_beacon_turns.append(turn)
		var face := Basis(Vector3.UP, turn)
		# Its anchored foot and the heat lamp on top (`_dress_beacons`).
		SolidProp.box(nav_region, BEACON_FOOT[0], Transform3D(face, at + Vector3(0, BEACON_FOOT[1], 0)))
		SolidProp.box(nav_region, BEACON_HEAD[0], Transform3D(face, at + Vector3(0, BEACON_HEAD[1], 0)))


## A place that gives body heat back (`WorldDef`'s "The cold").
func _add_warmth(at: Vector3, kind: Dictionary) -> void:
	var marker := _add_marker("warmth", at + Vector3(0, 0.1, 0))
	marker.set_meta("radius", kind["radius"])
	marker.set_meta("warmth", kind["warmth"])


## Warm air standing over a vent or a beacon (`RisingAir`).
func _add_rising(at: Vector3, kind: Dictionary) -> void:
	RisingAir.mark(_add_marker("rising_air", at), kind["radius"], kind["rise"], kind["top"])


## A spot of one of the valley's encounter pockets (`WorldDef.pocket_wake`):
## a guard of `faction` who keeps to `radius` metres round it, waking with
## the rest of `pocket`. It is also a "spawn_bot" marker, where a world
## event comes in.
func _bot_spot(at: Vector3, faction: String, rank: int, pocket: String, radius: float) -> void:
	_bot_spots.append({"at": at, "faction": faction, "rank": rank, "order": _bot_spots.size(),
			"pocket": pocket, "radius": radius})


func _place_bot_spots() -> void:
	_bot_spots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.rank < b.rank or (a.rank == b.rank and a.order < b.order))
	for spot in _bot_spots:
		_add_marker("spawn_bot", spot.at).set_meta("faction", spot.faction)
		var guard := _add_marker("spawn_guard", spot.at)
		guard.set_meta("faction", spot.faction)
		guard.set_meta("pocket", spot.pocket)
		guard.set_meta("radius", spot.radius)


## The things left to read (`LoreObject`, `lore.json`): each stands where its
## words are about, with no random numbers of its own.
func _place_lore() -> void:
	# What the beacons are for, at the first one up from the camp.
	var mouth := _beacons[0]
	_read("frost_beacon_manual", Vector2(mouth.x + 3.0, mouth.z + 2.0), 0.3)
	# The sled that never reached the third beacon.
	_read("frost_expedition_radio", Vector2(centre(-40.0) - 27.0, -40.0), 0.6)
	# In the dry corner of the ruin under the west wall, across from its cache.
	var ruin: Dictionary = RUINS[1]
	var turn := PI / 2.0 * -float(ruin["side"])
	_read("frost_climber_tag", shelf_point(ruin["z"], ruin["side"])
			+ _flat(Basis(Vector3.UP, turn) * Vector3(2.5, 0.0, -2.0)), turn)
	# Beside the Engine's hatch, facing whoever comes up to it.
	_read("frost_stilled_engine_log", _flat(engine_frame() * Vector3(-ENGINE_RADIUS - 5.0, 0.0, HATCH_Z - 8.0)),
			ENGINE_YAW - PI / 2.0)
	# The Wardens' own, in Echo Post's yard.
	var echo := _posts[0]
	_read("frost_warden_plate", Vector2(echo.x, echo.z + 4.8), PI / 2.0)


func _read(id: String, at: Vector2, yaw: float) -> void:
	nav_region.add_child(LoreObject.make(id, _ground(at), yaw))


func _cylinder(parent: Node3D, radius: float, length: float, at: Vector3, material: Material) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = length
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = at
	col.rotation.x = PI / 2.0
	parent.add_child(col)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 16
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation.x = PI / 2.0
	parent.add_child(node)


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
	return marker


## A solid box. With a `parent` it is a part of that body (in its space),
## otherwise a body of its own in the map.
func _box(size: Vector3, at: Vector3, material: Material, parent: Node3D = null) -> Node3D:
	var body: Node3D = parent
	var offset := at
	if parent == null or not parent is StaticBody3D:
		var own := StaticBody3D.new()
		own.collision_layer = Actor.LAYER_WORLD
		own.collision_mask = 0
		own.position = at
		(parent if parent != null else nav_region).add_child(own)
		body = own
		offset = Vector3.ZERO
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = offset
	body.add_child(col)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = mesh
	mesh_node.position = offset
	body.add_child(mesh_node)
	return body


# --- Dressing ---------------------------------------------------------------------

## Everything below is decoration: no collision, nothing the game depends on.
func _dress() -> void:
	if not Look.enabled:
		return
	# Built a slice at a time while the lane between worlds covers the view
	# (`Look.dressing`), each step in turn.
	var art := Look.dressing(self)
	for step: Callable in [_dress_ice, _dress_huts, _dress_warmth, _dress_beacons, _dress_lamp_glow, _dress_engine, _dress_horizon, _dress_frost,
			_dress_walls, _dress_rocks, _dress_scree, _dress_used]:
		if not await Look.breathe(art):
			return
		await step.call(art)
	Look.dressed(art)


## What has been lived and worked in: soot over each hut's heater, oil on the
## Drum Hall's floor, rust run down the galleries' walls, and the reflections
## of every closed room, so steel in a warm hut or down in the Engine shows
## its own lamps and not the sky outside. Its own RNG.
func _dress_used(art: Node3D) -> void:
	SurfaceDetail.mark(self)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90417
	for hut: Dictionary in _huts:
		var place := Transform3D(Basis(Vector3.UP, PI / 2.0 * float(hut["facing"])), hut["at"])
		var high: float = hut["height"]
		# Upside down: it climbs the wall from the heater and thins out.
		SurfaceDetail.stain(art, "soot", place * Vector3(0, 2.3, -2.4), place.basis.z, Vector2(2.4, 1.9), PI, 0.9)
		SurfaceDetail.reflect_room(art, place * Transform3D(Basis.IDENTITY, Vector3(0, high * 0.5, 0)),
				Vector3(6.4, high + 0.3, 5.6))
	var frame := engine_frame()
	for i in 9:
		var spot := Vector3(rng.randf_range(-12.0, 12.0), HALL_FLOOR, rng.randf_range(-34.0, 2.0))
		SurfaceDetail.stain(art, "oil", frame * spot, Vector3.UP, Vector2.ONE * rng.randf_range(1.6, 3.4), rng.randf() * TAU, 0.9)
	for z: float in [43.0, 66.0, 73.0, 79.0, 97.0, 105.0]:
		for side: float in [-1.0, 1.0]:
			var tall := rng.randf_range(3.5, 5.0)
			SurfaceDetail.stain(art, "rust", frame * Vector3(side * 20.0, GALLERY_FLOOR + GALLERY_UP - tall * 0.5, z + rng.randf_range(-2.0, 2.0)),
					frame.basis * Vector3(-side, 0, 0), Vector2(rng.randf_range(2.6, 4.2), tall))
	# The Drum Hall, both galleries and the Heart.
	var half := _hall_half(HALL_FLOOR)
	for room: Array in [
			[Vector3(0, HALL_FLOOR + 9.0, 0), Vector3(half * 2.0 + 4.0, 20.0, ENGINE_LENGTH)],
			[Vector3(13.0, GALLERY_FLOOR + GALLERY_UP * 0.5, 74.0), Vector3(14.4, GALLERY_UP + 0.4, 72.4)],
			[Vector3(-13.0, GALLERY_FLOOR + GALLERY_UP * 0.5, 74.0), Vector3(14.4, GALLERY_UP + 0.4, 72.4)],
			[Vector3(0, DESCENT_FLOOR + HEART_UP * 0.5, HEART_Z), Vector3(HEART_RADIUS * 2.0, HEART_UP, HEART_RADIUS * 2.0)]]:
		SurfaceDetail.reflect_room(art, frame * Transform3D(Basis.IDENTITY, room[0]), room[1])


## The cold made visible on the ground: snow banked in drifts along the
## foot of each wall and wind-scoured patches of grey glaze ice out on the
## floor (breath in the air is each body's own, `ActorSkin._update_breath`).
## Its own RNG, so the steps before it never shift it.
func _dress_frost(art: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 71
	var marks: Array = []
	var z := 286.0
	while z > -250.0:
		for side: float in [-1.0, 1.0]:
			var w := half_width(z)
			var at := Vector2(centre(z) + side * (w - rng.randf_range(0.5, 3.0)), z + rng.randf_range(-3.0, 3.0))
			var white := rng.randf_range(0.9, 0.97)
			marks.append({"at": at, "radius": rng.randf_range(4.0, 7.0), "stretch": Vector2(rng.randf_range(1.6, 2.6), 0.8),
					"turn": PI * 0.5 + rng.randf_range(-0.2, 0.2), "color": Color(white * 0.93, white * 0.96, white),
					"strength": rng.randf_range(0.7, 1.0), "lift": 0.06})
		z -= rng.randf_range(7.0, 11.0)
	# Cornices: snow heaped along the lip of each shelf and the foot and lip
	# of the rim, so where a face meets level ground the snow lies in a
	# ragged bank, not in the ground grid's even teeth.
	for edge: float in [SHELF_FROM, SHELF_TO, RIM_TO]:
		if not await Look.breathe(art):
			return
		z = 288.0
		while z > -255.0:
			for side: float in [-1.0, 1.0]:
				if _on_ramp(z, side):
					continue
				var at := Vector2(centre(z) + side * (half_width(z) + edge + rng.randf_range(-0.8, 0.8)), z + rng.randf_range(-2.0, 2.0))
				var white := rng.randf_range(0.88, 0.96)
				marks.append({"at": at, "radius": rng.randf_range(3.0, 4.5), "stretch": Vector2(rng.randf_range(1.8, 2.6), 0.75),
						"turn": PI * 0.5 + rng.randf_range(-0.15, 0.15), "color": Color(white * 0.93, white * 0.96, white),
						"strength": rng.randf_range(0.8, 1.0), "lift": 0.1})
			z -= rng.randf_range(5.0, 7.0)
	if not await Look.breathe(art):
		return
	for i in 40:
		var along := rng.randf_range(-215.0, 285.0)
		var at := Vector2(centre(along) + rng.randf_range(-0.8, 0.8) * half_width(along), along)
		var lake := Vector2((at.x - centre(along)) / LAKE_RADIUS.x, (along - LAKE_Z) / LAKE_RADIUS.y).length()
		if lake < 1.25 or (absf(at.x - centre(along)) < 14.0 and along > -40.0) or absf(along - ENGINE_Z) < ENGINE_RADIUS + 20.0:
			continue
		var grey := rng.randf_range(0.66, 0.76)
		marks.append({"at": at, "radius": rng.randf_range(2.5, 6.5), "stretch": Vector2(rng.randf_range(1.2, 2.2), 1.0),
				"turn": rng.randf_range(1.3, 1.8), "color": Color(grey * 0.86, grey * 0.94, grey * 1.04),
				"kind": GroundDress.GLAZED, "strength": rng.randf_range(0.35, 0.55), "lift": 0.09})
	await _lay_snow(art, marks)


## Snow laid on the ground: `GroundDress.marks` in the valley's snow, its
## thousands of corners (a quarter of a second) worked out off the frame
## while decoration is spread.
func _lay_snow(art: Node3D, marks: Array) -> void:
	var arrays: Variant = await Look.off_thread(art, GroundDress.mark_arrays.bind(marks, terrain.height_reader()))
	if arrays != null:
		art.add_child(GroundDress.marks_from(arrays, "Snow008A", 0.7))


## The cliff band drawn: each piece's model, one MultiMesh a variant and
## 120 m stretch of wall (`_band_cells`), worn in the planet's own ground so
## snow lies on the ledges as on the slopes around it, the pieces' greybox
## boxes hidden. Icefalls hang in front of theirs: curtains of glacial ice
## modelled in Blender (`tools/blender/ice/icefall.py`), worn in
## `Look.surface("ice")`.
const BAND_DIR := "res://assets/props/ice/"
const BAND_CELL := 120.0


func _dress_walls(art: Node3D) -> void:
	var placed := {}
	var ice := {}
	var mat := Planet.ground_material(planet)
	_divide_rock = Look.copy_shader_material(mat as ShaderMaterial)
	# The basalt is the same ground with a greyer, plainer rock.
	_basalt_rock = Look.copy_shader_material(mat as ShaderMaterial)
	_basalt_rock.set_shader_parameter("rock_a", Color("586577"))
	_basalt_rock.set_shader_parameter("rock_b", Color("3e4959"))
	# No layers across the columns, and less of the scan's frost.
	_basalt_rock.set_shader_parameter("strata", 0.0)
	_basalt_rock.set_shader_parameter("photo_detail", 0.55)
	_basalt_rock.set_shader_parameter("cap_on_slopes", 0.02)
	var ice_mat := Look.surface("ice", {"grime": 0.0, "saturation": 0.75, "scale": 0.11})
	_divide_falls = Look.copy_shader_material(ice_mat as ShaderMaterial)
	for n in _band.size():
		var piece := _band[n]
		var body: Node3D = piece["body"]
		if body != null:
			for child in body.get_children():
				if child is MeshInstance3D:
					(child as MeshInstance3D).visible = false
		var frame: Transform3D = piece["frame"]
		var upper: bool = piece["upper"]
		var model := BAND_MODEL_HIGH if upper else BAND_MODEL_LOW
		var lift := float(piece["height"]) / model
		var t := Transform3D(frame.basis * Basis.from_scale(Vector3(_along(frame), lift, 1.0)), frame.origin)
		var name := "%s_%s_%d" % ["basalt" if in_basalt(frame.origin.z) else "cliff", "high" if upper else "low",
				int(piece["variant"])]
		var key := "%s:%d" % [name, int(floor(frame.origin.z / BAND_CELL))]
		placed.get_or_add(key, []).append(t)
		if piece["icefall"]:
			ice.get_or_add("icefall_%d" % (ice.size() % ICE_VARIANTS), []).append(_icefall(frame, float(piece["height"])))
	for body: Node in get_tree().get_nodes_in_group("basalt_crest"):
		if is_ancestor_of(body):
			(body.get_child(1) as Node3D).visible = false
	for piece in _crest:
		var frame: Transform3D = piece["frame"]
		var t := Transform3D(frame.basis * Basis.from_scale(Vector3(_along(frame), piece["lift"], 1.0)), frame.origin)
		placed.get_or_add("basalt_crest_%d:%d" % [int(piece["variant"]), int(floor(frame.origin.z / BAND_CELL))], []).append(t)
	for key: String in placed:
		var node := _band_field(key.get_slice(":", 0), placed[key])
		if node != null:
			# The glacier head keeps its own material.
			if key.begins_with("basalt"):
				node.material_override = _basalt_rock
			else:
				node.material_override = _divide_rock if int(key.get_slice(":", 1)) >= -1 else mat
			node.visibility_range_end = 1400.0
			art.add_child(node)
	for key: String in ice:
		var node := _band_field(key, ice[key])
		if node != null:
			node.material_override = _divide_falls
			art.add_child(node)


## Each cover rock drawn as a boulder filling its box, one MultiMesh a
## variant, worn in the planet's ground; the boxes hidden.
const BOULDERS := 3


func _dress_rocks(art: Node3D) -> void:
	var placed := {}
	for n in _rocks.size():
		var rock := _rocks[n]
		var body: Node3D = rock["body"]
		for child in body.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).visible = false
		var t := body.global_transform
		t.basis = t.basis.orthonormalized() * Basis.from_scale(rock["size"])
		placed.get_or_add("boulder_%d:%d" % [n % BOULDERS, int(in_basalt(t.origin.z))], []).append(t)
	var mat := Planet.ground_material(planet)
	for key: String in placed:
		var node := _band_field(key.get_slice(":", 0), placed[key])
		if node != null:
			node.material_override = _basalt_rock if key.ends_with(":1") else mat
			node.visibility_range_end = 500.0
			art.add_child(node)


## The basalt's litter: the heaps drawn over their solid slopes, stones no
## higher than a step thick near the walls and round the cover rocks and thin
## in the open, a tail of drifted snow in the lee of each cover rock, and
## patches where the wind has worn the snow down to rock. Its own RNG.
const STONES := 3


func _dress_scree(art: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 97
	var placed := {}
	for body: Node in get_tree().get_nodes_in_group("basalt_talus"):
		if is_ancestor_of(body):
			(body.get_child(1) as Node3D).visible = false
	for n in _talus.size():
		placed.get_or_add("talus_%d" % (n % TALUS), []).append(_talus[n].scaled_local(Vector3.ONE * TALUS_SCALE))
	var spots: Array[Vector2] = []
	var marks: Array = []
	# The way the wind blows: down the valley, a little across it.
	var lee := Vector2(0.35, 1.0).normalized()
	for rock in _rocks:
		var body: Node3D = rock["body"]
		if not in_basalt(body.position.z):
			continue
		var at := Vector2(body.position.x, body.position.z)
		var size: Vector3 = rock["size"]
		for k in 2:
			spots.append(at + Vector2.from_angle(rng.randf() * TAU) * (size.x * 0.5 + rng.randf_range(0.6, 2.4)))
		marks.append({"at": at + lee * (size.x * 0.5 + 2.6), "radius": size.x * 0.55, "stretch": Vector2(2.3, 0.75),
				"turn": lee.angle(), "color": Color(0.88, 0.92, 0.97), "strength": 0.95, "lift": 0.07})
	var z := 288.0
	while in_basalt(z):
		for side: float in [-1.0, 1.0]:
			var on_ramp := _on_ramp(z, side)
			for k in 3:
				var off := (RAMP_WIDTH + 4.5 if on_ramp else 1.5) + absf(rng.randfn(0.0, 4.5))
				spots.append(Vector2(centre(z) + side * (half_width(z) - off), z + rng.randf_range(-2.5, 2.5)))
			spots.append(Vector2(centre(z) + side * rng.randf_range(15.0, half_width(z) - 14.0), z + rng.randf_range(-3.0, 3.0)))
			if rng.randf() < 0.45:
				var worn := Vector2(centre(z) + side * rng.randf_range(18.0, half_width(z) - 6.0), z)
				var mark := {"at": worn, "radius": rng.randf_range(1.6, 3.4), "stretch": Vector2(1.9, 0.8),
						"turn": lee.angle() + rng.randf_range(-0.2, 0.2), "color": Color(0.62, 0.67, 0.74),
						"strength": rng.randf_range(0.35, 0.55), "lift": 0.08}
				if _litter_clear(worn):
					marks.append(mark)
					spots.append(worn)
		z -= 6.0
	for at in spots:
		if absf(at.x - centre(at.y)) < 13.5 or not _litter_clear(at):
			continue
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.15))
		placed.get_or_add("stones_%d" % (rng.randi() % STONES), []).append(Transform3D(basis, _ground(at)))
	for key: String in placed:
		var node := _band_field(key, placed[key])
		if node == null:
			continue
		node.material_override = _basalt_rock
		if key.begins_with("stones"):
			node.set_meta("walk_through", "stones no higher than a step")
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(node)
	await _lay_snow(art, marks)


## Whether litter may lie at `at`: not on a landing spot, a depot's pad, the
## camp or the ground a beacon is held from.
func _litter_clear(at: Vector2) -> bool:
	for beacon in _beacons:
		if at.distance_to(Vector2(beacon.x, beacon.z)) < float(BEACON["radius"]) + 3.0:
			return false
	for side: float in [-1.0, 1.0]:
		if at.distance_to(Vector2(centre(250.0) + side * 30.0, 250.0)) < 7.0:
			return false
	return at.distance_to(Vector2(_camp.x, _camp.z)) > 4.0


func _band_field(model: String, list: Array) -> MultiMeshInstance3D:
	var mesh := _band_mesh(model)
	if mesh == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
	var node := MultiMeshInstance3D.new()
	node.name = model.capitalize().replace(" ", "")
	node.multimesh = mm
	return node


## How far an icefall's ice stands out from the rock, and so its collision.
const ICE_PROUD := 1.4
const ICE_VARIANTS := 3
## How deep the modelled curtains are, front to back, at unit scale.
const ICE_DEPTH := 0.4
## How wide an icefall hangs, along the wall.
const ICE_WIDTH := 9.0


## An icefall in front of a piece of the band: a curtain of glacial ice
## (1 m wide, 2 m tall, its back at z 0 and its face toward -z in the
## model), from the foot to the lip, leaning back with the rock, standing
## `ICE_PROUD` out from the face's mean.
func _icefall(frame: Transform3D, height: float) -> Transform3D:
	var lean := Basis(Vector3.RIGHT, atan(BAND_LEAN))
	var tall := height / cos(atan(BAND_LEAN))
	var scale := Vector3(ICE_WIDTH, tall * 0.5, (ICE_PROUD + 0.6) / ICE_DEPTH)
	# Its back 0.6 m into the rock, so no gap shows behind it.
	var basis := frame.basis * lean * Basis.from_scale(scale)
	return Transform3D(basis, frame * (lean * Vector3(0.0, -0.5, 0.6)))


func _band_mesh(model: String) -> Mesh:
	var scene := load(BAND_DIR + model + ".glb") as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate()
	var found: Mesh = null
	for node in root.find_children("*", "MeshInstance3D", true, false):
		found = (node as MeshInstance3D).mesh
		break
	root.free()
	return found


## The frozen river and lake: one ribbon of ice down the river's cut and one
## sheet over the lake (`Look.ice_sheet`: Material Maker's RiverIce and
## ThinIce), each lying level across where the water froze and tucked under
## the banks so the shore is where the snow meets it. The lake's middle,
## where `THIN_ICE` says a heavy vehicle breaks through, is dark black ice
## and its edge is drawn where the rule puts it. Pressure ridges of broken
## slabs (`tools/blender/ice/pressure_ridge.py`) lie along the river's banks
## and round the thin ice's edge, one MultiMesh a variant. Its own RNG.
const RIVER_FROM_Z := 294.0
const RIVER_TO_Z := -38.0
## How far either side of the river's middle its ribbon reaches (the cut is
## 12 m; the ribbon's edge lies under the bank).
const RIVER_HALF := 11.0
## The ice over the frozen bed, and how far under a bank its edge tucks.
const ICE_UP := 0.03
const ICE_TUCK := 0.08
const RIDGE_VARIANTS := 3
## How far out on the lake its ring of ridges lies, just outside the thin ice.
const RIDGE_REACH := THIN_ICE + 0.07


func _dress_ice(art: Node3D) -> void:
	var sheets: Variant = await Look.off_thread(art, _ice_arrays.bind(terrain.height_reader()))
	if sheets == null:
		return
	var mat := Look.ice_sheet({"dust": 0.2, "lamps": ice_lamps()})
	for n in 2:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sheets[n])
		mesh.surface_set_material(0, mat)
		var sheet := MeshInstance3D.new()
		sheet.name = "RiverIce" if n == 0 else "LakeIce"
		sheet.mesh = mesh
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(sheet)
	if not await Look.breathe(art):
		return
	_dress_ridges(art)


## The lamps whose light lies on the ice: every beacon's head, and the
## landmark hut's lamp arm out over the valley.
func ice_lamps() -> PackedVector4Array:
	var lamps := PackedVector4Array()
	for at in _beacons:
		lamps.append(Vector4(at.x, at.y + BEACON_LAMP_UP, at.z, 1.0))
	for hut in _huts:
		if hut["landmark"]:
			var at := hut_lamp(hut)
			lamps.append(Vector4(at.x, at.y, at.z, 0.6))
	return lamps


## Pressure ridges: low walls of broken slabs where the ice was pushed up,
## in a broken ring on the safe side of the thin ice's edge (so the edge
## reads from the shore) and here and there along the river's banks. Each
## model fills the unit box (x along the ridge, y 0 to 1 up); scaled to
## 5 to 11 m long and under half a metre high, so a body steps over one.
## View only, no collision. The planet's glacial ice, snow on top.
func _dress_ridges(art: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 83
	var placed := {}
	var put := func(at: Vector2, yaw: float, size: Vector3) -> void:
		var y := terrain.height_at(at.x, at.y) + ICE_UP - 0.06
		var t := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), Vector3(at.x, y, at.y))
		placed.get_or_add("ridge_%d" % rng.randi_range(0, RIDGE_VARIANTS - 1), []).append(t)
	var a := 0.0
	while a < TAU:
		var long := rng.randf_range(5.0, 10.0)
		if rng.randf() < 0.7:
			var reach := RIDGE_REACH + rng.randf_range(-0.01, 0.03)
			var z := LAKE_Z + sin(a) * reach * LAKE_RADIUS.y
			var x := centre(z) + cos(a) * reach * LAKE_RADIUS.x
			# Along the ring: its tangent in the ellipse.
			var along := Vector2(-sin(a) * LAKE_RADIUS.x, cos(a) * LAKE_RADIUS.y)
			put.call(Vector2(x, z), atan2(-along.y, along.x) + rng.randf_range(-0.12, 0.12),
					Vector3(long, rng.randf_range(0.28, 0.45), rng.randf_range(1.2, 2.0)))
		a += (long + rng.randf_range(1.0, 4.0)) / (RIDGE_REACH * (LAKE_RADIUS.x + LAKE_RADIUS.y) * 0.5)
	var z := RIVER_FROM_Z - 14.0
	while z > RIVER_TO_Z + 12.0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var at := Vector2(centre(z) + side * rng.randf_range(6.4, 7.4), z)
		var slope := (centre(z - 1.0) - centre(z + 1.0)) * 0.5
		put.call(at, atan2(1.0, slope) + rng.randf_range(-0.15, 0.15),
				Vector3(rng.randf_range(6.0, 11.0), rng.randf_range(0.3, 0.5), rng.randf_range(1.2, 2.0)))
		z -= rng.randf_range(16.0, 34.0)
	var mat := Look.surface("ice", {"grime": 0.0, "saturation": 0.75, "scale": 0.3, "snow": 0.8, "tint": Color(1.15, 1.2, 1.25)})
	for key: String in placed:
		var node := _band_field(key, placed[key])
		if node != null:
			node.material_override = mat
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 220.0
			art.add_child(node)


## Both sheets, the river's and the lake's (`_dress_ice`'s job on another
## thread: numbers only, and nothing of the map itself).
static func _ice_arrays(height: Callable) -> Array:
	return [river_ice_arrays(height), lake_ice_arrays(height)]


## The river's ribbon: rows down the cut every `CELL`, columns a metre apart
## across it, U across and V along in metres. Data only (another thread).
static func river_ice_arrays(height: Callable) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := int(RIVER_HALF) * 2 + 1
	var rows := 0
	var z := RIVER_FROM_Z
	while z >= RIVER_TO_Z - 0.01:
		var c := centre(z)
		var level: float = height.call(c, z) + ICE_UP
		# Snow over its two ends, where it runs out under the drifts.
		var ends := maxf(1.0 - smoothstep(RIVER_TO_Z, RIVER_TO_Z + 10.0, z), smoothstep(RIVER_FROM_Z - 8.0, RIVER_FROM_Z, z))
		for i in cols:
			var d := float(i) - RIVER_HALF
			var ground: float = height.call(c + d, z)
			var y := level if ground < level else ground - ICE_TUCK
			var bank := smoothstep(level - 0.01, level + 0.2, ground)
			st.set_color(Color(maxf(bank, ends), 0.0, 0.0))
			st.set_uv(Vector2(d, -z))
			st.set_uv2(Vector2(-100.0, 0.0))
			st.add_vertex(Vector3(c + d, y, z))
		rows += 1
		z -= CELL
	_grid_indices(st, rows, cols)
	return _finish(st)


## The lake's sheet: rings out from its middle in its own ellipse (as
## `lake_reach` measures it), close together round the thin ice's edge,
## out past the shore. UV is x and z in metres, UV2.x how far inside the
## thin ice. Data only (another thread).
static func lake_ice_arrays(height: Callable) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[float] = []
	var r := 0.0
	while r < 1.14:
		rings.append(r)
		r += 0.02 if absf(r - THIN_ICE) < 0.12 else 0.05
	var segs := 96
	var level := floor_at(LAKE_Z) - 0.6 + ICE_UP
	var mean := (LAKE_RADIUS.x + LAKE_RADIUS.y) * 0.5
	for reach: float in rings:
		for k in segs + 1:
			var a := TAU * float(k) / float(segs)
			var z := LAKE_Z + sin(a) * reach * LAKE_RADIUS.y
			var x := centre(z) + cos(a) * reach * LAKE_RADIUS.x
			var ground: float = height.call(x, z)
			var y := level if ground < level else ground - ICE_TUCK
			var bank := maxf(smoothstep(level - 0.01, level + 0.2, ground), smoothstep(0.9, 1.04, reach))
			st.set_color(Color(bank, 0.0, 0.0))
			st.set_uv(Vector2(x, z))
			st.set_uv2(Vector2((THIN_ICE - reach) * mean, 0.0))
			st.add_vertex(Vector3(x, y, z))
	_grid_indices(st, rings.size(), segs + 1)
	return _finish(st)


## Two triangles a cell of a `rows` by `cols` grid of vertices, facing up
## whichever way the rows run.
static func _grid_indices(st: SurfaceTool, rows: int, cols: int) -> void:
	for j in rows - 1:
		for i in cols - 1:
			var a := j * cols + i
			var b := a + cols
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(b + 1)
			st.add_index(b)


static func _finish(st: SurfaceTool) -> Array:
	st.generate_normals()
	# Face up whichever way round the grid was wound.
	var arrays := st.commit_to_arrays()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var up := 0.0
	for n in normals:
		up += n.y
	if up < 0.0:
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			var keep := idx[t + 1]
			idx[t + 1] = idx[t + 2]
			idx[t + 2] = keep
		for n in normals.size():
			normals[n] = -normals[n]
		arrays[Mesh.ARRAY_INDEX] = idx
		arrays[Mesh.ARRAY_NORMAL] = normals
	var again := SurfaceTool.new()
	again.create_from_arrays(arrays)
	again.generate_tangents()
	return again.commit_to_arrays()


func _visual_box(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	node.mesh = mesh
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## A heater glowing at the back of every hut, its grille lit, and a vent
## pipe on the roof.
func _dress_huts(art: Node3D) -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.5, 0.15)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.42, 0.1)
	glow.emission_energy_multiplier = 4.0
	for hut in _huts:
		var turn := Basis(Vector3.UP, PI / 2.0 * float(hut["facing"]))
		var base: Vector3 = hut["at"]
		if _wear_hut(art, hut, turn):
			if hut["landmark"]:
				_dress_landmark(art, hut, turn)
			continue
		for k in 4:
			var bar := _visual_box(Vector3(1.0, 0.1, 0.05), base + turn * Vector3(0, 0.4 + k * 0.25, -1.43), glow)
			bar.basis = turn
			art.add_child(bar)
		var lamp := Look.lamp(Color(1.0, 0.5, 0.2), 4.0, 9.0)
		lamp.position = base + turn * Vector3(0, 1.4, 0)
		art.add_child(lamp)
		var pipe := Look.prop("Pipe_1.glb", 2.4, 0.6)
		pipe.position = base + turn * Vector3(2.0, float(hut["height"]) + 0.3, -1.8)
		art.add_child(pipe)


## A hut worn as a riveted bunker over its own solid boxes, which stay only
## to cast its shadow, with its heater's light. False without its model.
func _wear_hut(art: Node3D, hut: Dictionary, turn: Basis) -> bool:
	var file := HUT_MODEL if hut["landmark"] else (HUT_POST_MODEL if hut["post"] else HUT_PLAIN_MODEL)
	var model := Look.building_model(file, _hut_looks())
	if model == null:
		return false
	var base: Vector3 = hut["at"]
	model.name = "HutModel"
	model.transform = Transform3D(turn, base)
	art.add_child(model)
	for found in (hut["node"] as Node).find_children("*", "MeshInstance3D", true, false):
		(found as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var heat := Look.lamp(Color(1.0, 0.66, 0.36), 6.0, 10.0)
	heat.position = base + turn * Vector3(0, 1.9, 0.4)
	art.add_child(heat)
	return true


## What every hut's surfaces wear, made once so the huts draw together.
func _hut_looks() -> Dictionary:
	if not _shared.has("hut_looks"):
		var stripe := StandardMaterial3D.new()
		stripe.albedo_color = Color("d9a01a").darkened(0.15)
		stripe.roughness = 0.8
		_shared["hut_looks"] = {
			"steel": _beacon_steel(),
			"rust": Look.surface("metal", {"tint": Color("8f7767"), "grime": 0.75, "scale": 0.35}),
			"stripe": stripe,
			"dark": Look.surface("metal", {"tint": Color(0.16, 0.17, 0.19), "grime": 0.6, "scale": 0.4}),
			"snow": _beacon_snow(),
			"glow": _glow(Color("ff640d"), 2.2),
		}
	return _shared["hut_looks"]


## What only the landmark hut has: its lamp lit over the shelf's edge, its
## vent steaming, and its cables run down the rock to the floor.
func _dress_landmark(art: Node3D, hut: Dictionary, turn: Basis) -> void:
	var base: Vector3 = hut["at"]
	var beam := Look.lamp(Color("ff963e"), 14.0, 28.0)
	beam.position = hut_lamp(hut)
	art.add_child(beam)
	art.add_child(_steam(base + turn * Vector3(-2.1, 5.2, -1.9), 0.6))
	# Three cables from the hut's foot over the lip, hanging clear of the rock.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := floor_at(base.z)
	for k in 3:
		var x := 2.85 + k * 0.17
		var slack := 0.25 * k
		var curve := Curve3D.new()
		var path: Array[Vector3] = [base + turn * Vector3(x, 0.5, 2.7)]
		for z: float in [4.0, 6.0, 8.0, 9.6]:
			var p := base + turn * Vector3(x + 0.25 * sin(z + k), 0.0, z)
			# On the snow, or on the columns' tops where they stand over it.
			var tops := foot + SHELF + 0.2 - 0.65 * clampf((9.7 - z) / 8.0, 0.0, 1.0)
			p.y = maxf(terrain.height_at(p.x, p.z), tops) + 0.09
			path.append(p)
		for drop: Array in [[10.7, 12.6], [11.4, 8.5], [11.8 + slack, 4.0], [12.4 + slack, 1.0], [13.8 + slack, 0.0], [16.0, -0.2]]:
			var p := base + turn * Vector3(x + (k - 1) * (14.0 - float(drop[1])) * 0.06, 0.0, float(drop[0]))
			p.y = foot + float(drop[1]) if float(drop[1]) > 0.5 else terrain.height_at(p.x, p.z) + float(drop[1]) + 0.05
			path.append(p)
		for i in path.size():
			var ease := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]) / 6.0
			curve.add_point(path[i], -ease, ease)
		_tube(tool, curve, 0.05)
	tool.generate_normals()
	var cables := MeshInstance3D.new()
	cables.name = "HutCables"
	cables.mesh = tool.commit()
	cables.material_override = _hut_looks()["dark"]
	cables.set_meta("walk_through", "cables thinner than a wrist")
	cables.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(cables)


## A round tube along `curve`, `radius` thick, added to `tool`.
static func _tube(tool: SurfaceTool, curve: Curve3D, radius: float) -> void:
	const SIDES := 6
	var points := curve.tessellate(3, 6.0)
	var rings: Array[PackedVector3Array] = []
	for i in points.size():
		var ahead := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var across := ahead.cross(Vector3.BACK).normalized()
		var ring := PackedVector3Array()
		for k in SIDES:
			ring.append(points[i] + across.rotated(ahead, TAU * k / SIDES) * radius)
		rings.append(ring)
	for i in rings.size() - 1:
		for k in SIDES:
			var j := (k + 1) % SIDES
			for p: Vector3 in [rings[i][k], rings[i + 1][k], rings[i][j], rings[i][j], rings[i + 1][k], rings[i + 1][j]]:
				tool.add_vertex(p)


## The vents glow orange under their grates and steam, and the camp at the
## river mouth has a fire drum: you can see warmth from a way off.
func _dress_warmth(art: Node3D) -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.45, 0.12)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.4, 0.1)
	glow.emission_energy_multiplier = 3.0
	var grate := StandardMaterial3D.new()
	grate.albedo_color = Color(0.12, 0.13, 0.15)
	grate.metallic = 0.6
	grate.roughness = 0.5
	for at in _vents:
		art.add_child(_visual_box(Vector3(2.2, 0.06, 2.2), at + Vector3(0, 0.04, 0), glow))
		for k in 5:
			art.add_child(_visual_box(Vector3(2.4, 0.12, 0.14), at + Vector3(0, 0.1, -0.9 + k * 0.45), grate))
		var lamp := Look.lamp(Color(1.0, 0.5, 0.2), 2.5, 7.0)
		lamp.position = at + Vector3(0, 0.8, 0)
		art.add_child(lamp)
		art.add_child(_steam(at + Vector3(0, 0.2, 0), 1.0))
		art.add_child(_warm_air(at, VENT_AIR))
	for at in _beacons:
		art.add_child(_warm_air(at + Vector3(0, BEACON_LAMP_UP, 0), BEACON_AIR))
	# The camp: a fire drum, glowing through its holes.
	var drum := MeshInstance3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 0.45
	body.bottom_radius = 0.45
	body.height = 0.9
	body.material = grate
	drum.mesh = body
	drum.position = _camp + Vector3(0, 0.45, 0)
	art.add_child(drum)
	art.add_child(_visual_box(Vector3(0.7, 0.1, 0.7), _camp + Vector3(0, 0.92, 0), glow))
	var fire := Look.lamp(Color(1.0, 0.5, 0.18), 5.0, 12.0)
	fire.position = _camp + Vector3(0, 1.6, 0)
	art.add_child(fire)
	var flicker := create_tween().set_loops()
	flicker.tween_property(fire, "light_energy", 3.6, 0.22)
	flicker.tween_property(fire, "light_energy", 5.2, 0.31)
	art.add_child(_steam(_camp + Vector3(0, 1.0, 0), 0.6))


## A single amber collar below the lamp, drawn in the existing mast's UVs.
## The three approach masts share this strip and need no extra surfaces.
func _divide_mast() -> StandardMaterial3D:
	var band := Gradient.new()
	band.offsets = PackedFloat32Array([0.0, 0.105, 0.215, 1.0])
	band.colors = PackedColorArray([Color.BLACK, Color.WHITE, Color.BLACK, Color.BLACK])
	band.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var strip := GradientTexture2D.new()
	strip.width = 1
	strip.height = 64
	strip.fill_to = Vector2.DOWN
	strip.gradient = band
	var mast := StandardMaterial3D.new()
	mast.albedo_color = Color("324259")
	mast.roughness = 0.78
	mast.emission_enabled = true
	mast.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mast.emission_texture = strip
	mast.emission = Color("ff710b")
	mast.emission_energy_multiplier = 1.35
	return mast


## Where a landmark hut's lamp hangs at the end of its arm.
func hut_lamp(hut: Dictionary) -> Vector3:
	var turn := Basis(Vector3.UP, PI / 2.0 * float(hut["facing"]))
	return (hut["at"] as Vector3) + turn * ((HUT_ARM[2][1] as Vector3) + Vector3(0, -1.0, 0))


## The glow every heat lamp hangs in the cold air, all in one draw
## (`Look.halos`): each beacon's head, the huts' open fronts and the landmark
## hut's lamp. `_process` takes them away in a whiteout.
func _dress_lamp_glow(art: Node3D) -> void:
	var glows: Array[Array] = []
	for at in _beacons:
		glows.append([at + Vector3(0, BEACON_LAMP_UP, 0), 7.0, Color(AMBER, 0.9), 0.12])
	for hut in _huts:
		var turn := Basis(Vector3.UP, PI / 2.0 * float(hut["facing"]))
		glows.append([(hut["at"] as Vector3) + turn * Vector3(0, 1.3, 1.6), 5.0, Color(AMBER, 0.5), 0.12])
		if hut["landmark"]:
			glows.append([hut_lamp(hut), 9.0, Color(AMBER, 0.9), 0.0])
	var halos := Look.halos(glows)
	if halos != null:
		art.add_child(halos)


## Each beacon wears a heat lamp at the top of its mast and a ring of light
## on the snow round it, the size of the ground you hold to power it up.
func _dress_beacons(art: Node3D) -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.62, 0.25)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.55, 0.2)
	glow.emission_energy_multiplier = 2.5
	var radius: float = BEACON["radius"]
	var amber_head := _glow(Color("ff640d"), 2.2)
	for i in _beacons.size():
		var at := _beacons[i]
		var approach := at.z > LAKE_Z
		var head := amber_head if approach else glow
		# The model where there is one (its mast box then only solid),
		# else a glowing head box on the mast.
		var model := Look.building_model(BEACON_MODEL, {
			"metal": _beacon_steel(),
			"glow": head,
			"snow": _beacon_snow(),
		})
		if model != null:
			Look.authored_lods(model, BEACON_LOD_SWITCH)
			for found in model.find_children("*_LOD*", "GeometryInstance3D", true, false):
				(found as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			model.position = at
			model.rotation.y = _beacon_turns[i]
			art.add_child(model)
			(_beacon_masts[i].get_child(1) as Node3D).visible = false
		else:
			art.add_child(_visual_box(Vector3(1.1, 0.5, 1.1), at + Vector3(0, 5.2, 0), head))
		# More yellow than its own glow: on blue snow a redder light goes pink.
		var amber := Color("ffa444")
		# Wide enough that its warm pool on the snow is seen from far off.
		var lamp := Look.lamp(amber, BEACON_LIGHT, BEACON_LIGHT_REACH)
		lamp.position = at + Vector3(0, BEACON_LAMP_UP, 0)
		art.add_child(lamp)
		for k in 16:
			var a := TAU * k / 16.0
			var dash := _visual_box(Vector3(0.3, 0.05, radius * TAU / 32.0),
					at + Vector3(cos(a) * radius, 0.08, sin(a) * radius), glow)
			dash.rotation.y = -a
			art.add_child(dash)
		art.add_child(_steam(at + Vector3(0, 5.6, 0), 0.5))


## The beacon model's painted steel: the old masts' slate blue, worn.
func _beacon_steel() -> Material:
	if not _shared.has("beacon_steel"):
		_shared["beacon_steel"] = Look.surface("metal", {"tint": Color("5a6d8c"), "grime": 0.6, "scale": 0.3})
	return _shared["beacon_steel"]


## Snow lying on the beacon's ledges.
func _beacon_snow() -> Material:
	if not _shared.has("beacon_snow"):
		var snow := StandardMaterial3D.new()
		snow.albedo_color = Color("d6deeb")
		snow.roughness = 0.9
		_shared["beacon_snow"] = snow
	return _shared["beacon_snow"]


## Warm air rising off something into the cold: soft white puffs.
func _steam(at: Vector3, size: float) -> CPUParticles3D:
	var puffs := CPUParticles3D.new()
	puffs.position = at
	puffs.amount = 14
	puffs.lifetime = 3.2
	puffs.local_coords = false
	puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puffs.emission_sphere_radius = 0.6 * size
	puffs.direction = Vector3.UP
	puffs.spread = 12.0
	puffs.gravity = Vector3(0.4, 0.5, 0)
	puffs.initial_velocity_min = 0.6
	puffs.initial_velocity_max = 1.1
	puffs.scale_amount_min = 1.0 * size
	puffs.scale_amount_max = 2.2 * size
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 1.0))
	puffs.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(0.95, 0.97, 1.0, 0.32))
	puffs.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(0.8, 0.8)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _puff_texture()
	quad.material = mat
	puffs.mesh = quad
	return puffs


## What shows the air rising over `kind`'s spot: a little of its steam
## carried on up, thin enough to look past.
func _warm_air(at: Vector3, kind: Dictionary) -> Node3D:
	var air := Look.rising_air(float(kind["top"]) - 6.0, float(kind["radius"]) * 0.3, Color(0.9, 0.93, 0.97, AIR_SHOWN))
	air.position = at
	return air


## A soft round puff, made once.
func _puff_texture() -> Texture2D:
	if not _shared.has("puff"):
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(1, 1, 1, 0))
		var tex := GradientTexture2D.new()
		tex.gradient = ramp
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 64
		tex.height = 64
		_shared["puff"] = tex
	return _shared["puff"]


## The Engine's one light still blinks over its hatch. Inside, the grid's
## teal still glows along the catwalks and round the stator rings, a few
## amber work lamps burn, and the sealed way on at the Shaft's foot shows
## its warning stripe.
func _dress_engine(art: Node3D) -> void:
	var frame := engine_frame()
	var teal := _glow(Color(0.2, 1.0, 0.85), 6.0)
	var bulb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.material = teal
	bulb.mesh = sphere
	bulb.position = frame * Vector3(-ENGINE_RADIUS - 0.6, HALL_FLOOR + HATCH_HEIGHT + 1.4, HATCH_Z)
	bulb.set_meta("walk_through", "a warning lamp over the hatch")
	art.add_child(bulb)
	var light := Look.lamp(Color(0.2, 1.0, 0.85), 5.0, 22.0)
	light.position = frame * Vector3(-ENGINE_RADIUS - 2.0, HALL_FLOOR + HATCH_HEIGHT + 1.0, HATCH_Z)
	art.add_child(light)
	var blink := create_tween().set_loops()
	blink.tween_property(light, "light_energy", 0.3, 0.15).set_delay(1.6)
	blink.tween_property(light, "light_energy", 5.0, 0.15)
	var strip := _glow(Color(0.2, 1.0, 0.85), 3.0)
	var amber := _glow(Color(1.0, 0.55, 0.2), 3.0)
	var walk := HALL_FLOOR + CATWALK_UP
	var inner := _hall_half(walk + 2.0) - 0.4 - CATWALK_WIDTH
	for side: float in [-1.0, 1.0]:
		if not await Look.breathe(art):
			return
		_glow_box(art, frame, Vector3(0.3, 0.15, ENGINE_LENGTH - 4.0), Vector3(side * (inner + 0.4), walk - 0.5, 0), strip)
		_glow_box(art, frame, Vector3(0.3, 0.12, SHAFT_TO_Z - SHAFT_FROM_Z), Vector3(side * (SHAFT_HALF - 0.3),
				HALL_FLOOR - SHAFT_DEPTH * 0.5 + 3.0, (SHAFT_FROM_Z + SHAFT_TO_Z) * 0.5), strip)
	for z: float in [-24.0, 0.0, 22.0]:
		if not await Look.breathe(art):
			return
		_lamp_at(art, frame * Vector3(0, 9.0, z), Color(0.45, 0.85, 1.0), 6.0, 36.0)
	for spot: Vector3 in [Vector3(-12.0, 6.0, -32.0), Vector3(12.0, 6.0, -8.0), Vector3(-12.0, 6.0, 16.0)]:
		if not await Look.breathe(art):
			return
		_lamp_at(art, frame * (spot + Vector3(0, HALL_FLOOR, 0)), Color(1.0, 0.6, 0.3), 4.0, 18.0)
	# Down the Shaft.
	var mid := (SHAFT_FROM_Z + SHAFT_TO_Z) * 0.5
	_lamp_at(art, frame * Vector3(0, HALL_FLOOR - 6.0, mid), Color(1.0, 0.6, 0.3), 5.0, 26.0)
	_lamp_at(art, frame * Vector3(0, HALL_FLOOR - SHAFT_DEPTH + 6.0, mid), Color(0.3, 0.9, 1.0), 5.0, 26.0)
	# The way on to the galleries: a lit frame round the Shaft's east door.
	var low := GALLERY_FLOOR
	_glow_box(art, frame, Vector3(10.0, 0.3, 0.2), Vector3(0, low + GALLERY_UP - 0.2, SHAFT_TO_Z - 0.05), strip)
	for x: float in [-5.0, 5.0]:
		if not await Look.breathe(art):
			return
		_glow_box(art, frame, Vector3(0.3, GALLERY_UP, 0.2), Vector3(x, low + GALLERY_UP * 0.5, SHAFT_TO_Z - 0.05), strip)
	_dress_galleries(art, frame, strip, amber)
	_dress_descent(art, frame, strip, amber)
	_dress_lift(art, frame)
	_dress_heart(art, frame, amber)


## The galleries: lamps down both halls (cold blue over the coolant), a lit
## strip along every long wall, glowing bands round the Engine Coils and a
## faint light off the coolant.
func _dress_galleries(art: Node3D, frame: Transform3D, strip: Material, amber: Material) -> void:
	var g := GALLERY_FLOOR
	var roof := g + GALLERY_UP
	var cool := _glow(Color(0.7, 0.95, 1.0), 4.0)
	var warm := _glow(Color(1.0, 0.75, 0.45), 4.0)
	for z: float in [50.0, 74.0, 98.0]:
		_hung_lamp(art, frame, Vector3(11.0, roof - 1.0, z), roof, cool, Color(0.35, 0.95, 1.0), 4.5, 24.0)
		_hung_lamp(art, frame, Vector3(-13.0, roof - 1.0, z), roof, cool, Color(0.45, 0.7, 1.0), 4.0, 24.0)
	for z: float in [43.0, 105.0]:
		_hung_lamp(art, frame, Vector3(0.0, roof - 1.6, z), roof, warm, Color(1.0, 0.6, 0.3), 3.5, 16.0)
	_dress_gallery_shell(g)
	# Strips along the long halls' walls, broken where a cross hall or an
	# alcove opens in them.
	for run: Array in GALLERY_WALL_RUNS:
		var face: float = run[0]
		var into := 0.55 if face < 10.0 else -0.55
		for side: float in [-1.0, 1.0]:
			var length: float = float(run[2]) - float(run[1]) - 1.0
			_glow_box(art, frame, Vector3(0.2, 0.12, length),
					Vector3(side * (face + into), g + 2.6, (float(run[1]) + float(run[2])) * 0.5), strip)
	var coil := _glow(Color(1.0, 0.55, 0.2), 4.0)
	var band := CylinderMesh.new()
	band.top_radius = COIL_RADIUS + 0.06
	band.bottom_radius = COIL_RADIUS + 0.06
	band.height = 0.25
	band.radial_segments = 14
	band.material = coil
	for at: Vector2 in coil_spots():
		for up: float in [1.2, 2.5, 3.8]:
			var ring := MeshInstance3D.new()
			ring.mesh = band
			ring.position = frame * Vector3(at.x, g + up, at.y)
			art.add_child(ring)
	var c: Array = GALLERY_COOLANT
	var cold := _glow(Color(0.5, 0.85, 1.0), 1.2)
	for x: float in [c[0] + 0.1, c[1] - 0.1]:
		_glow_box(art, frame, Vector3(0.12, 0.05, c[3] - c[2]), Vector3(x, g + 0.03, (c[2] + c[3]) * 0.5), cold)
	_glow_box(art, frame, Vector3(0.3, 0.3, 0.2), Vector3(0, g + GALLERY_UP - 0.4, 110.1), amber)
	var mist := StandardMaterial3D.new()
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.albedo_color = Color(0.75, 0.9, 1.0, 0.09)
	mist.cull_mode = BaseMaterial3D.CULL_DISABLED
	for up: float in [0.25, 0.6, 1.0]:
		_glow_box(art, frame, Vector3(c[1] - c[0] + 0.6, 0.01, c[3] - c[2] - 1.0),
				Vector3((c[0] + c[1]) * 0.5, g + up, (c[2] + c[3]) * 0.5), mist)
	# The walkway's edge, lit like the hall's catwalks.
	var w: Array = WALKWAY
	_glow_box(art, frame, Vector3(0.2, 0.12, float(w[3]) - float(w[2])),
			Vector3(float(w[0]) + 0.1, g + WALKWAY_UP - 0.4, (float(w[2]) + float(w[3])) * 0.5), strip)
	_flush_deco(art, frame)


## The galleries' shell, so they read as the inside of a machine: ribs up
## the long walls, beams across the roof, pipes and cable trays along the
## walls, the coils' plinths, frosted caps and conduits, kerbs along the
## coolant. All of it decoration, merged.
func _dress_gallery_shell(g: float) -> void:
	var roof := g + GALLERY_UP
	for run: Array in GALLERY_WALL_RUNS:
		var face: float = run[0]
		var into := 1.0 if face < 10.0 else -1.0
		for side: float in [-1.0, 1.0]:
			var z: float = float(run[1]) + 1.0
			while z < float(run[2]) - 0.5:
				_deco(Vector3(0.4, GALLERY_UP, 0.7), Vector3(side * (face + into * 0.25), g + GALLERY_UP * 0.5, z), HULL_DARK)
				z += 4.0
			var length: float = float(run[2]) - float(run[1])
			var mid := (float(run[1]) + float(run[2])) * 0.5
			if into < 0.0:
				for up: float in [7.0, 7.7]:
					_deco_cyl(0.22, length, Vector3(side * (face - 0.6), g + up, run[1]), STEEL, Basis(Vector3.RIGHT, PI / 2.0))
			else:
				_deco(Vector3(0.7, 0.15, length), Vector3(side * (face + 0.55), g + 7.4, mid), STEEL)
				_deco(Vector3(0.7, 0.4, 0.05), Vector3(side * (face + 0.55), g + 7.55, mid), HULL_DARK)
	var z := 41.0
	while z < 109.0:
		for x: float in [-13.0, 13.0]:
			_deco(Vector3(14.0, 0.7, 0.6), Vector3(x, roof - 0.35, z), HULL_DARK)
		z += 6.0
	for at: Vector2 in coil_spots():
		_deco_cyl(COIL_RADIUS + 0.3, 0.4, Vector3(at.x, g, at.y), HULL_DARK)
		_deco_cyl(COIL_RADIUS + 0.05, 0.35, Vector3(at.x, g + 5.0, at.y), FROST)
		_deco_cyl(0.45, GALLERY_UP - 5.2, Vector3(at.x, g + 5.2, at.y), STEEL)
	var c: Array = GALLERY_COOLANT
	for x: float in [c[0] - 0.15, c[1] + 0.15]:
		_deco(Vector3(0.3, 0.2, c[3] - c[2]), Vector3(x, g + 0.1, (c[2] + c[3]) * 0.5), STEEL)


## The long halls' walls ([x of the face, z from, z to]), broken where a
## cross hall or an alcove opens in them.
const GALLERY_WALL_RUNS := [[6.0, 48.0, 69.0], [6.0, 79.0, 100.0], [20.0, 38.0, 52.0], [20.0, 60.0, 84.0],
		[20.0, 92.0, 110.0]]


## The Descent: a lamp over each landing and the foot, strips down the
## lanes, and the open door to the Heart, marked out in amber.
func _dress_descent(art: Node3D, frame: Transform3D, strip: Material, amber: Material) -> void:
	var g := GALLERY_FLOOR
	var step := DESCENT_DROP / 3.0
	var mid := (DESCENT_FROM_Z + DESCENT_TO_Z) * 0.5
	var top := g + GALLERY_UP + DESCENT_ROOF
	var cool := _glow(Color(0.7, 0.95, 1.0), 4.0)
	var warm := _glow(Color(1.0, 0.75, 0.45), 4.0)
	_hung_lamp(art, frame, Vector3(0, g + GALLERY_UP, DESCENT_FROM_Z + 3.0), top, cool, Color(0.35, 0.95, 1.0), 4.5, 26.0)
	_hung_lamp(art, frame, Vector3(0, g - step + 6.0, DESCENT_TO_Z - DESCENT_FOOT + 3.0), top, warm, Color(1.0, 0.6, 0.3), 4.5, 26.0)
	_hung_lamp(art, frame, Vector3(0, g - step * 2.0 + 6.0, DESCENT_FROM_Z + 3.0), top, cool, Color(0.35, 0.95, 1.0), 4.5, 26.0)
	_hung_lamp(art, frame, Vector3(0, DESCENT_FLOOR + 7.0, DESCENT_TO_Z - 8.0), top, warm, Color(1.0, 0.6, 0.3), 5.0, 28.0)
	_hung_lamp(art, frame, Vector3(0, g - step * 1.5, mid), top, cool, Color(0.45, 0.7, 1.0), 4.0, 30.0)
	# The well's lining: ribs up its long walls, girders under its roof and
	# pipes down either side of the Heart's door.
	var base := DESCENT_FLOOR
	var z := DESCENT_FROM_Z + 2.0
	while z < DESCENT_TO_Z - 1.0:
		for side: float in [-1.0, 1.0]:
			_deco(Vector3(0.4, top - base, 0.8), Vector3(side * (DESCENT_HALF - 0.2), (top + base) * 0.5, z), HULL_DARK)
		_deco(Vector3(DESCENT_HALF * 2.0, 0.8, 0.6), Vector3(0, top - 0.4, z), HULL_DARK)
		z += 6.0
	for x: float in [-8.0, -7.2, 7.2, 8.0]:
		_deco_cyl(0.3, top - base, Vector3(x, base, DESCENT_TO_Z - 0.4), STEEL)
	for side: float in [-1.0, 1.0]:
		_glow_box(art, frame, Vector3(0.2, 0.12, DESCENT_TO_Z - DESCENT_FROM_Z - 2.0),
				Vector3(side * (DESCENT_HALF - 0.1), g - step, mid), strip)
	var low := DESCENT_FLOOR
	var face := DESCENT_TO_Z - 0.05
	_glow_box(art, frame, Vector3(10.0, 0.4, 0.2), Vector3(0, low + 8.2, face), amber)
	for x: float in [-5.0, 5.0]:
		_glow_box(art, frame, Vector3(0.4, 8.0, 0.2), Vector3(x, low + 4.0, face), amber)
	# The seal's two leaves, drawn back into the wall either side.
	for side: float in [-1.0, 1.0]:
		_deco(Vector3(0.6, HEART_DOOR_UP - 0.2, 1.4), Vector3(side * (HEART_DOOR * 0.5 + 0.3), low + HEART_DOOR_UP * 0.5, face + 0.5), STEEL)
	_flush_deco(art, frame)


## The cable lift: cables up from each cage's head, a light ring on its
## floor and a lamp, red while the lift is dead and teal while it runs
## (`_light_lift`, from the map's "lift_power" meta the `Raid` sets).
func _dress_lift(art: Node3D, frame: Transform3D) -> void:
	_lift_glow = _glow(LIFT_DEAD, 2.0)
	var cable := _glow(Color(0.5, 0.55, 0.6), 0.2)
	for stop: Vector3 in [Vector3(LIFT_TOP.x, HALL_FLOOR, LIFT_TOP.y), Vector3(LIFT_FOOT.x, DESCENT_FLOOR, LIFT_FOOT.y)]:
		var head := HALL_FLOOR + CATWALK_UP - 1.0 if stop.y == HALL_FLOOR else DESCENT_FLOOR + GALLERY_UP
		var roof := HALL_FLOOR + 22.0 if stop.y == HALL_FLOOR else GALLERY_FLOOR + GALLERY_UP + DESCENT_ROOF
		for k: float in [-1.0, 1.0]:
			_glow_box(art, frame, Vector3(0.12, roof - head, 0.12),
					Vector3(stop.x + k * 0.8, (roof + head) * 0.5, stop.z), cable)
		var half := LIFT_CAGE * 0.5 - 0.3
		for k: float in [-1.0, 1.0]:
			_glow_box(art, frame, Vector3(LIFT_CAGE - 0.6, 0.06, 0.15), Vector3(stop.x, stop.y + 0.07, stop.z + k * half), _lift_glow)
			_glow_box(art, frame, Vector3(0.15, 0.06, LIFT_CAGE - 0.6), Vector3(stop.x + k * half, stop.y + 0.07, stop.z), _lift_glow)
		var light := Look.lamp(LIFT_DEAD, 2.0, 9.0)
		light.position = frame * Vector3(stop.x, head - 0.6, stop.z)
		art.add_child(light)
		_lift_lights.append(light)
		_dress_cage(stop, head, roof)
		for cage in _flush_deco(art, frame):
			# A cage you step into: its bars are too thin to stop anyone.
			cage.set_meta("walk_through", "the lift's cage")
	_glow_box(art, frame, Vector3(1.0, 0.5, 0.1), Vector3(LIFT_SWITCH.x, DESCENT_FLOOR + 1.2, LIFT_SWITCH.y + 0.75), _lift_glow)


## A lift cage that reads as one: a deck plate, a frame round its head, a
## barred back to the wall and bars along its sides, and the headgear its
## cables run over, up under the roof.
func _dress_cage(stop: Vector3, head: float, roof: float) -> void:
	var half := LIFT_CAGE * 0.5
	var wall := 1.0 if stop.x > 0.0 else -1.0
	_deco(Vector3(LIFT_CAGE - 0.5, 0.06, LIFT_CAGE - 0.5), stop + Vector3(0, 0.03, 0), STEEL)
	for k: float in [-1.0, 1.0]:
		_deco(Vector3(LIFT_CAGE, 0.3, 0.3), Vector3(stop.x, head - 0.15, stop.z + k * (half - 0.2)), HULL_DARK)
		_deco(Vector3(0.3, 0.3, LIFT_CAGE), Vector3(stop.x + k * (half - 0.2), head - 0.15, stop.z), HULL_DARK)
		# Bars along the sides, above head height and at the waist.
		for up: float in [1.1, head - stop.y - 1.2]:
			_deco(Vector3(LIFT_CAGE - 0.4, 0.1, 0.1), Vector3(stop.x, stop.y + up, stop.z + k * (half - 0.2)), STEEL)
	var bar_x := stop.x + wall * (half - 0.2)
	var z := -half + 0.7
	while z < half - 0.5:
		_deco(Vector3(0.08, head - stop.y - 0.4, 0.08), Vector3(bar_x, (head + stop.y) * 0.5, stop.z + z), STEEL)
		z += 0.5
	_deco(Vector3(3.0, 1.2, 2.2), Vector3(stop.x, roof - 0.6, stop.z), HULL_DARK)
	_deco_cyl(0.8, 0.3, Vector3(stop.x, roof - 2.0, stop.z - 0.15), STEEL, Basis(Vector3.RIGHT, PI / 2.0))
	_deco(Vector3(0.3, 1.0, 0.6), Vector3(stop.x, roof - 1.6, stop.z), HULL_DARK)


## The Heart: ribs up its wall, lamps under its roof, the frozen core hung
## over the middle (`_core_glow`, lit by the keeper's phase), coolant
## strips up the pylons, the sockets lit in the wall, the vault's door, the
## deep beacon's mast (dark until the keeper falls) and the purge lanes,
## hidden until one warns (`show_purge`).
func _dress_heart(art: Node3D, frame: Transform3D, amber: Material) -> void:
	var bottom := DESCENT_FLOOR
	var c := HEART_Z
	var r := HEART_RADIUS
	var roof := bottom + HEART_UP
	var cool := _glow(Color(0.7, 0.95, 1.0), 4.0)
	var coolant := _glow(Color(0.3, 0.9, 1.0), 3.0)
	for spot: Vector2 in [Vector2(0, c + 24.0), Vector2(24.0, c), Vector2(-24.0, c), Vector2(0, c - 24.0)]:
		_hung_lamp(art, frame, Vector3(spot.x, roof - 8.0, spot.y), roof, cool, Color(0.4, 0.8, 1.0), 4.5, 34.0)
	var step := TAU / HEART_SEGMENTS
	for i in HEART_SEGMENTS:
		var a := float(i) * step
		var out := Vector3(sin(a), 0, cos(a))
		var turn := Basis(Vector3.UP, a)
		var from := bottom + (HEART_DOOR_UP + 1.0 if absf(wrapf(a - PI, -PI, PI)) < step * 1.2 else 0.0)
		_deco(Vector3(0.5, roof - from, 0.8), out * (r - 0.3) + Vector3(0, (roof + from) * 0.5, c), HULL_DARK, turn)
		# Roof beams out from the middle.
		if i % 4 == 0:
			_deco(Vector3(0.7, 0.9, r - 6.0), out * (r * 0.5 + 3.0) + Vector3(0, roof - 0.45, c), HULL_DARK, turn)
	# The core: a frozen sphere banded in frost, hung on cables from the roof.
	var core_at := Vector3(0, bottom + 19.0, c)
	_core_glow = _glow(CORE_COLD, 2.5)
	var sphere := SphereMesh.new()
	sphere.radius = 4.5
	sphere.height = 9.0
	sphere.material = _core_glow
	var core := MeshInstance3D.new()
	core.mesh = sphere
	core.position = frame * core_at
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	art.add_child(core)
	for k in 3:
		var band := Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, float(k) * PI / 3.0)
		_deco_cyl(4.8, 0.6, core_at - band.y * 0.3, FROST, band)
	for k: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var top := Vector3(k.x * 6.0, roof, c + k.y * 6.0)
		var low := core_at + Vector3(k.x * 2.6, 2.6, k.y * 2.6)
		var run := top - low
		var basis := Basis(Quaternion(Vector3.UP, run.normalized()))
		_deco_cyl(0.15, run.length(), low, STEEL, basis)
	_core_light = Look.lamp(CORE_COLD, 3.0, 40.0)
	_core_light.position = frame * core_at
	art.add_child(_core_light)
	# The pylons: frost bands and coolant strips up each.
	for spot: Vector2 in heart_pylons():
		var y := bottom + 3.0
		while y < roof - 1.0:
			_deco_cyl(PYLON_RADIUS + 0.2, 0.45, Vector3(spot.x, y, spot.y), FROST)
			y += 6.0
		for k: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			_glow_box(art, frame, Vector3(0.18, HEART_UP - 2.0, 0.18),
					Vector3(spot.x + k.x * (PYLON_RADIUS + 0.05), bottom + HEART_UP * 0.5, spot.y + k.y * (PYLON_RADIUS + 0.05)), coolant)
		_deco_cyl(PYLON_RADIUS + 0.6, 1.2, Vector3(spot.x, bottom, spot.y), HULL_DARK)
	# The sockets: a dark recess framed in light, under the balcony.
	for angle: float in HEART_SOCKETS:
		var a := deg_to_rad(angle)
		var out := Vector3(sin(a), 0, cos(a))
		var turn := Basis(Vector3.UP, a)
		var at := out * (r - 0.25) + Vector3(0, bottom, c)
		_deco(Vector3(3.4, 4.6, 0.3), at + Vector3(0, 2.3, 0), HULL_DARK, turn)
		var side := turn.x
		for k: float in [-1.0, 1.0]:
			_glow_box(art, frame, Vector3(0.25, 4.8, 0.25), at - out * 0.2 + side * k * 1.8 + Vector3(0, 2.4, 0), coolant)
		_glow_box(art, frame, Vector3(3.8, 0.25, 0.25), at - out * 0.2 + Vector3(0, 4.8, 0), coolant)
	# The vault's door in the far wall: a round door ringed in amber, bolted.
	var door_at := Vector3(0, bottom + 5.5, c + r - 0.5)
	var face := Basis(Vector3.RIGHT, PI * 0.5)
	_deco_cyl(5.2, 0.5, door_at - face.y * 0.25, HULL_DARK, face)
	_deco_cyl(4.4, 0.6, door_at - face.y * 0.6, STEEL, face)
	for k in 8:
		var a := float(k) * TAU / 8.0
		_deco(Vector3(0.6, 0.6, 0.4), door_at + Vector3(cos(a) * 3.6, sin(a) * 3.6, -0.9), HULL_DARK)
	for k in 16:
		var a := float(k) * TAU / 16.0
		_glow_box(art, frame, Vector3(1.9, 0.25, 0.2), door_at + Vector3(cos(a) * 5.05, sin(a) * 5.05, -0.55), amber)
	_lamp_at(art, frame * (door_at + Vector3(0, 4.0, -4.0)), Color(1.0, 0.65, 0.3), 3.0, 20.0)
	# The deep beacon: a mast, its head dark until the keeper falls.
	var mast := Vector3(0, bottom, c + 20.0)
	_deco(Vector3(0.5, 5.0, 0.5), mast + Vector3(0, 2.5, 0), STEEL)
	_deep_glow = _glow(BEACON_DARK, 0.5)
	_glow_box(art, frame, Vector3(1.0, 0.8, 1.0), mast + Vector3(0, 5.4, 0), _deep_glow)
	for k: float in [-1.0, 1.0]:
		_glow_box(art, frame, Vector3(BEACON["radius"] * 2.0, 0.05, 0.2), mast + Vector3(0, 0.06, k * BEACON["radius"]), _deep_glow)
		_glow_box(art, frame, Vector3(0.2, 0.05, BEACON["radius"] * 2.0), mast + Vector3(k * BEACON["radius"], 0.06, 0), _deep_glow)
	_deep_light = Look.lamp(BEACON_LIT, 0.0, 14.0)
	_deep_light.position = frame * (mast + Vector3(0, 5.0, 0))
	art.add_child(_deep_light)
	_flush_deco(art, frame)
	# The purge lanes: a sheet over the floor that flashes while it warns
	# and a wall of coolant while it vents.
	for lane: Array in heart_purges():
		var from: Vector2 = lane[0]
		var to: Vector2 = lane[1]
		var run := to - from
		var mid := Vector3((from.x + to.x) * 0.5, bottom, (from.y + to.y) * 0.5)
		var turn := Basis(Vector3.UP, atan2(run.x, run.y))
		var sheet_mat := _purge_material()
		var sheet := _visual_box(Vector3(PURGE_WIDTH, 0.04, run.length()), Vector3.ZERO, sheet_mat)
		sheet.transform = frame * Transform3D(turn, mid + Vector3(0, 0.08, 0))
		sheet.visible = false
		art.add_child(sheet)
		var wall_mat := _purge_material()
		var wall := _visual_box(Vector3(PURGE_WIDTH, 2.8, run.length()), Vector3.ZERO, wall_mat)
		wall.transform = frame * Transform3D(turn, mid + Vector3(0, 1.4, 0))
		wall.visible = false
		art.add_child(wall)
		_purge_views.append({"sheet": sheet, "wall": wall, "sheet_mat": sheet_mat, "wall_mat": wall_mat,
				"state": 0, "since": 0.0})


func _purge_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(PURGE_WARN, 0.0)
	return m


const CORE_COLD := Color(0.45, 0.78, 1.0)
const CORE_THAW := Color(1.0, 0.5, 0.2)
const CORE_DEAD := Color(0.12, 0.16, 0.2)
const BEACON_DARK := Color(0.15, 0.2, 0.24)
const BEACON_LIT := Color(1.0, 0.7, 0.35)
const PURGE_WARN := Color(1.0, 0.6, 0.15)
const PURGE_VENT := Color(0.75, 0.95, 1.0)
var _core_glow: StandardMaterial3D
var _core_light: OmniLight3D
var _deep_glow: StandardMaterial3D
var _deep_light: OmniLight3D
var _purge_views: Array[Dictionary] = []
var _heart_phase := 1


## One of the Heart's purge lanes warns (1), vents (2) or goes quiet (0)
## (`Raid.purge_changed`, by its place among the map's "purge" markers;
## view only).
func show_purge(index: int, state: int) -> void:
	if index < 0 or index >= _purge_views.size():
		return
	var view: Dictionary = _purge_views[index]
	view.state = state
	view.since = Time.get_ticks_msec() * 0.001


## Lights the Heart from its keeper's phase (the map's "keepers" meta, set
## by the `Raid`) and plays the purge lanes (view only).
func _light_heart() -> void:
	if _core_glow == null:
		return
	var phase := int((get_meta("keepers", {}) as Dictionary).get(HEART_KEEPER, 1))
	var now := Time.get_ticks_msec() * 0.001
	if phase != _heart_phase:
		_heart_phase = phase
		var lit := phase == 0
		_deep_glow.albedo_color = BEACON_LIT if lit else BEACON_DARK
		_deep_glow.emission = _deep_glow.albedo_color
		_deep_glow.emission_energy_multiplier = 4.0 if lit else 0.5
		_deep_light.light_energy = 5.0 if lit else 0.0
		var color := CORE_COLD if phase == 1 else (CORE_THAW if phase == 2 else CORE_DEAD)
		_core_glow.albedo_color = color
		_core_glow.emission = color
		_core_glow.emission_energy_multiplier = 0.2 if phase == 0 else 2.5
		_core_light.light_color = color
		_core_light.light_energy = 0.3 if phase == 0 else 3.0
	if phase == 2:
		# The thawing core throbs.
		var throb := 0.5 + 0.5 * sin(now * 5.0)
		_core_glow.emission_energy_multiplier = 2.0 + throb * 3.0
		_core_light.light_energy = 2.5 + throb * 2.5
	for view: Dictionary in _purge_views:
		var state := int(view.state)
		var age := now - float(view.since)
		(view.sheet as Node3D).visible = state != 0
		(view.wall as Node3D).visible = state == 2
		if state == 1:
			# Flashing faster as the vent comes.
			var flash := 0.5 + 0.5 * sin(age * (10.0 + age * 14.0))
			(view.sheet_mat as StandardMaterial3D).albedo_color = Color(PURGE_WARN, 0.2 + 0.55 * flash)
		elif state == 2:
			(view.sheet_mat as StandardMaterial3D).albedo_color = Color(PURGE_VENT, 0.85)
			(view.wall_mat as StandardMaterial3D).albedo_color = Color(PURGE_VENT, clampf(0.55 - age * 0.5, 0.1, 0.55))


const LIFT_DEAD := Color(1.0, 0.25, 0.15)
const LIFT_LIVE := Color(0.2, 1.0, 0.85)
var _lift_glow: StandardMaterial3D
var _lift_lights: Array[OmniLight3D] = []
var _lift_live := false


## Lights the lift while it runs (view only).
func _light_lift() -> void:
	if _lift_glow == null:
		return
	var powers: Dictionary = get_meta("lift_power", {})
	var live := float(powers.get(LIFT_ID, 0.0)) > 0.0
	if live == _lift_live:
		return
	_lift_live = live
	var color := LIFT_LIVE if live else LIFT_DEAD
	_lift_glow.albedo_color = color
	_lift_glow.emission = color
	for light in _lift_lights:
		light.light_color = color


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## A lit strip with no collision, in the drum's frame.
func _glow_box(art: Node3D, frame: Transform3D, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = frame * Transform3D(Basis.IDENTITY, at)
	art.add_child(node)


## Decoration merged like `_part` but with no collision: boxes and
## cylinders in the drum's frame, one mesh per material per `_flush_deco`.
var _deco_batches := {}


func _deco(size: Vector3, at: Vector3, material: Material, basis := Basis.IDENTITY) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_deco_batch(material).append([MeshArrays.of(mesh, 0), Transform3D(basis, at)])


## A cylinder standing on `at` (its axis up, or turned by `basis`).
func _deco_cyl(radius: float, height: float, at: Vector3, material: Material, basis := Basis.IDENTITY) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	_deco_batch(material).append([MeshArrays.of(mesh, 0), Transform3D(basis, at + basis.y * height * 0.5)])


func _deco_batch(material: Material) -> Array:
	return _deco_batches.get_or_add(material, [])


func _flush_deco(art: Node3D, frame: Transform3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for material: Material in _deco_batches:
		var mesh := MeshArrays.mesh_of(MeshArrays.joined(_deco_batches[material]))
		mesh.surface_set_material(0, material)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.transform = frame
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		art.add_child(node)
		out.append(node)
	_deco_batches.clear()
	return out


## A lamp hung from the roof at `roof`: a rod, a housing and a lit panel
## under it, so the light comes from something.
func _hung_lamp(art: Node3D, frame: Transform3D, at: Vector3, roof: float, panel: Material, color: Color,
		energy: float, reach: float) -> void:
	if roof - at.y > 0.6:
		_deco(Vector3(0.1, roof - at.y, 0.1), Vector3(at.x, (roof + at.y) * 0.5, at.z), STEEL)
	_deco(Vector3(1.6, 0.35, 0.9), at + Vector3(0, 0.15, 0), HULL_DARK)
	_deco(Vector3(1.4, 0.05, 0.7), at - Vector3(0, 0.05, 0), panel)
	_lamp_at(art, frame * (at - Vector3(0, 0.5, 0)), color, energy, reach)


func _lamp_at(art: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := Look.lamp(color, energy, reach)
	light.position = at
	art.add_child(light)


## The planet's land past the map: raised (`FAR_RIM`) like the mountains the
## walls end on, and joined to the map's edge, which is some 60 m lower at the
## river mouth.
func far_land() -> PlanetTerrain:
	var recipe := planet.terrain.duplicate()
	recipe["rim"] = FAR_RIM
	var land := PlanetTerrain.new(recipe, LAYOUT_SEED)
	# Its mesh is worked out on another thread (`Planet.horizon`), which may
	# outlive the map.
	land.meet(terrain.height_reader(), terrain.extent() * 0.5, FAR_BLEND)
	return land


## Past the valley's walls the Glacier's own land runs on to the horizon;
## none of it collides (`far_land`). The planet's
## boulders and shards stand only up on those mountains, past the rim
## (`PROPS_PAST_RIM`), never where anyone fights or takes cover.
func _dress_horizon(art: Node3D) -> void:
	var land := far_land()
	var half := terrain.extent() * 0.5
	_ground_lock.lock()
	var made: Array = _ground_shared.get("far_land", [])
	_ground_lock.unlock()
	var ring := await Planet.horizon(planet, land, half, 0.0, Callable(), art, made)
	if ring == null:
		return
	art.add_child(ring)
	var height_of := func(x: float, z: float) -> float:
		return terrain.height_at(x, z) if maxf(absf(x), absf(z)) < half else land.height_at(x, z)
	var clear := func(x: float, z: float) -> bool:
		return absf(x - centre(z)) - half_width(z) > RIM_TO + PROPS_PAST_RIM
	await PlanetProps.scatter(art, planet, height_of, half, LAYOUT_SEED + 3, clear, true)
