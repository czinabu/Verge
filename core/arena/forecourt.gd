extends RefCounted
## The Pit's forecourt: the ground outside the bowl where everyone arrives
## (Caleb's call: walk in to the event, like arriving at a big stadium). From
## a car park on the south side a straight walk of about 13 seconds passes the
## ticket windows, a fan square under a big screen with the bookmakers' hall on
## one side and the hall of champions on the other, and the turnstiles at the
## foot of a ramp that climbs through a gate in the rim to the top tier.
##
## Built by the venue's `Pit` with its own helpers, so its still boxes join
## the venue's merged meshes and shared bodies. Everything here is solid on
## every machine; the light, the glow and the parked machines' lamps are
## dressing, only where `Look` is on, from their own seed.
##
## Map contract it adds: Marker3D nodes in group "spawn_player" (the car
## park, where everyone arrives), "spawn_return" (in front of the turnstiles,
## for anyone back within `WorldDef.return_window`), more "arena_booth"
## windows with a meta "kind" ("tickets" or "bets"), one more "arena_board"
## face (the big screen) and Label3D nodes in group "arena_results" that the
## arena's view writes the last result on.
##
## Load with `const Forecourt := preload("res://core/arena/forecourt.gd")`.

## Positive Z is south, away from the bowl; the walk runs north up the middle.
## The ramp: from the ground at `RAMP_FOOT_Z` up through the rim's gate to the
## top tier's floor.
const RAMP_FOOT_Z := 53.0
const RAMP_WIDTH := 4.4
## The rim's gate: the rim segment due south has no wall below this height.
const RIM_GATE_TOP := 10.2
## The turnstiles, just in front of the ramp.
const TURNSTILE_Z := 55.5
## Its posts, with a lane up the middle.
const TURNSTILE_POSTS := [-2.4, -0.8, 0.8, 2.4]
## The fan square and the halls either side of it.
const HALL_X := 26.0
const HALL_Z := Vector2(60.0, 78.0)
## The ticket windows' fronts face the car park at this Z.
const TICKETS_Z := 94.0
## The car park.
const PARK_Z := Vector2(104.0, 142.0)
const PARK_HALF_X := 62.0
## Where people arrive and where returners land.
const ARRIVAL_Z := 122.0
const RETURN_Z := 60.0
## The open ground round everything, and how far out the dark city stands.
const GROUND_HALF := 260.0
const SKYLINE_RADIUS := 290.0

const AMBER := Color(1.0, 0.55, 0.18)
const RED := Color(1.0, 0.22, 0.16)
const BLUE := Color(0.22, 0.45, 1.0)
const WARM_WHITE := Color(1.0, 0.86, 0.68)
const SEED := 4409

var pit: Node3D
var root: Node3D
var _ground: Material
var _paving: Material
var _wall: Material
var _trim: Material
var _paint: Material
var _car_paints: Array[Material] = []
var _glass: Material
var _rng := RandomNumberGenerator.new()
var _art := RandomNumberGenerator.new()


## Builds the forecourt into `p_pit` (the venue's `Pit`).
func build(p_pit: Node3D) -> void:
	pit = p_pit
	root = Node3D.new()
	root.name = "Forecourt"
	pit.add_child(root)
	_rng.seed = SEED
	_art.seed = SEED + 1
	_ground = Look.surface("asphalt", {"tint": Color(0.3, 0.3, 0.33), "grime": 0.3, "scale": 0.25})
	_paving = Look.surface("concrete", {"tint": Color(0.5, 0.49, 0.52), "grime": 0.15, "scale": 0.3, "saturation": 0.4})
	# Painted metal, mostly matte: bare metal (0.85) gives back almost no
	# lamp light, so the halls' fronts stood black beside the lit square.
	_wall = Look.surface("metal", {"tint": Color(0.58, 0.56, 0.58), "grime": 0.3, "scale": 0.2, "metal": 0.15})
	_trim = Look.surface("metal", {"tint": Color(0.22, 0.22, 0.24), "grime": 0.2, "scale": 0.3, "metal": 0.3})
	_paint = _flat(Color(0.75, 0.74, 0.7))
	for tint: Color in [Color(0.55, 0.12, 0.1), Color(0.12, 0.2, 0.42), Color(0.5, 0.5, 0.52), Color(0.1, 0.1, 0.11),
			Color(0.6, 0.42, 0.12)]:
		_car_paints.append(Look.surface("metal", {"tint": tint, "grime": 0.2, "scale": 0.5}))
	_glass = _flat(Color(0.05, 0.06, 0.08))
	_build_ground()
	_build_ramp()
	_build_turnstiles()
	_build_big_screen()
	_build_bookmakers()
	_build_champions()
	_build_fan_square()
	_build_tickets()
	_build_car_park()
	_build_walk_lamps()
	_markers()
	if Look.enabled:
		_dress()


# --- Ground ------------------------------------------------------------------

func _build_ground() -> void:
	# Just under the bowl's own floor, so the two never fight where they meet.
	_add(Vector3(GROUND_HALF * 2.0, 0.5, GROUND_HALF * 2.0), Vector3(0, -0.3, 0), _ground)
	# The paved walk from the car park to the gate, and the fan square.
	_skin(Vector3(14.0, 0.02, PARK_Z.x - RAMP_FOOT_Z), Vector3(0, -0.04, (PARK_Z.x + RAMP_FOOT_Z) * 0.5), _paving)
	_skin(Vector3(HALL_X * 2.0 - 2.0, 0.02, HALL_Z.y - HALL_Z.x + 8.0),
			Vector3(0, -0.04, (HALL_Z.x + HALL_Z.y) * 0.5), _paving)


# --- The way in --------------------------------------------------------------

## The ramp up through the rim's gate, with low walls either side, landing
## on the top tier's floor.
func _build_ramp() -> void:
	var venue: GDScript = pit.get("_venue")
	var top_y: float = venue.WALL_HEIGHT - 0.6 + (venue.STAND_TIERS - 1) * venue.TIER_RISE
	var top_z: float = venue.OUTER_RADIUS - 0.2
	var run := RAMP_FOOT_Z - top_z
	var slope := atan2(top_y, run)
	var length := sqrt(run * run + top_y * top_y)
	var thick := 0.4
	# The top face runs from (foot, 0) to (top_z, top_y); the box's middle is
	# half its thickness under that face's middle.
	var normal := Vector3(0, cos(slope), sin(slope))
	var middle := Vector3(0, top_y * 0.5, (RAMP_FOOT_Z + top_z) * 0.5) - normal * thick * 0.5
	_add(Vector3(RAMP_WIDTH, thick, length), middle, _paving, 0.0, Vector3(slope, 0, 0))
	for side: float in [-1.0, 1.0]:
		var rail := middle + Vector3(side * (RAMP_WIDTH * 0.5 + 0.15), 0.75, 0)
		_add(Vector3(0.3, 1.1, length), rail, _trim, 0.0, Vector3(slope, 0, 0))


## A row of turnstile posts across the foot of the ramp, under an arch with
## the venue's name.
func _build_turnstiles() -> void:
	for x: float in TURNSTILE_POSTS:
		_add(Vector3(0.35, 1.0, 0.9), Vector3(x, 0.5, TURNSTILE_Z), _trim)
	for x: float in [-4.4, 4.4]:
		_add(Vector3(0.9, 6.0, 0.9), Vector3(x, 3.0, TURNSTILE_Z), _wall)
	_add(Vector3(9.7, 1.1, 1.0), Vector3(0, 6.55, TURNSTILE_Z), _wall)
	_label("THE PIT", Vector3(0, 6.55, TURNSTILE_Z + 0.52), 0.0, 0.03, AMBER, 96)
	_label("GATE A  ·  SPECTATORS", Vector3(0, 5.55, TURNSTILE_Z + 0.47), 0.0, 0.012, WARM_WHITE, 64)


## The big screen over the gate: one more face of the arena's board, twice
## the size, on masts above the rim, facing the car park.
func _build_big_screen() -> void:
	var venue: GDScript = pit.get("_venue")
	var size: Vector2 = venue.BOARD_SIZE * 2.0
	var z: float = venue.OUTER_RADIUS + 1.6
	var middle_y := 18.5
	for x: float in [-size.x * 0.5 - 0.5, size.x * 0.5 + 0.5]:
		_add(Vector3(0.7, middle_y + size.y * 0.5, 0.7), Vector3(x, (middle_y + size.y * 0.5) * 0.5, z - 0.4), _trim)
	_add(Vector3(size.x + 0.6, size.y + 0.5, 0.25), Vector3(0, middle_y, z - 0.2), _trim)
	var face := Node3D.new()
	face.name = "BigScreen"
	face.position = Vector3(0, middle_y, z)
	face.scale = Vector3(2.0, 2.0, 1.0)
	face.add_to_group("arena_board")
	root.add_child(face)


# --- The halls ---------------------------------------------------------------

## East of the square: the bookmakers' hall, its betting windows along the
## front that faces the walk.
func _build_bookmakers() -> void:
	var depth := 16.0
	var long := HALL_Z.y - HALL_Z.x
	var mid := Vector3(HALL_X + depth * 0.5, 0, (HALL_Z.x + HALL_Z.y) * 0.5)
	_add(Vector3(depth, 7.0, long), mid + Vector3(0, 3.5, 0), _wall)
	# A canopy over the windows.
	_add(Vector3(3.0, 0.3, long), Vector3(HALL_X - 1.5, 4.2, mid.z), _trim)
	for i in 4:
		var z := HALL_Z.x + 3.0 + i * 4.0
		_window(Vector3(HALL_X - 1.38, 0, z), PI * 0.5, "bets", "Bookmaker: bet on the bout being called",
				"BETS", AMBER)
	_label("BOOKMAKERS", Vector3(HALL_X - 0.05, 5.8, mid.z), -PI * 0.5, 0.03, AMBER, 96)


## West of the square: the hall of champions, an open pavilion with the
## arena's last result on its plinths.
func _build_champions() -> void:
	var depth := 16.0
	var long := HALL_Z.y - HALL_Z.x
	var mid := Vector3(-HALL_X - depth * 0.5, 0, (HALL_Z.x + HALL_Z.y) * 0.5)
	for dx: float in [-depth * 0.5 + 0.5, depth * 0.5 - 0.5]:
		for dz: float in [-long * 0.5 + 0.5, long * 0.5 - 0.5]:
			_add(Vector3(1.0, 6.0, 1.0), mid + Vector3(dx, 3.0, dz), _wall)
	_add(Vector3(depth + 1.0, 0.6, long + 1.0), mid + Vector3(0, 6.3, 0), _trim)
	_add(Vector3(0.4, 6.0, long), mid + Vector3(-depth * 0.5 + 0.2, 3.0, 0), _wall)
	for i in 3:
		var at := mid + Vector3(-2.0, 0, (i - 1) * 5.5)
		_add(Vector3(2.2, 1.2, 2.2), at + Vector3(0, 0.6, 0), _paving)
		_add(Vector3(0.5, 1.6, 0.5), at + Vector3(0, 2.0, 0), _trim)
		var plaque := _label("", at + Vector3(1.15, 0.7, 0), PI * 0.5, 0.006, WARM_WHITE, 48)
		plaque.width = 360.0
		plaque.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		plaque.add_to_group("arena_results")
		plaque.set_meta("slot", i)
	_label("HALL OF CHAMPIONS", Vector3(-HALL_X + 0.3, 6.9, mid.z), PI * 0.5, 0.022, AMBER, 96)


## Food carts and tables round the square, clear of the walk up the middle.
func _build_fan_square() -> void:
	for at: Vector3 in [Vector3(-12, 0, 63), Vector3(12, 0, 63), Vector3(-12, 0, 77), Vector3(12, 0, 77)]:
		_add(Vector3(3.2, 1.1, 1.6), at + Vector3(0, 0.55, 0), _wall)
		_add(Vector3(3.6, 0.15, 2.4), at + Vector3(0, 2.6, 0.2), _trim)
		for sx: float in [-1.6, 1.6]:
			_add(Vector3(0.12, 1.5, 0.12), at + Vector3(sx, 1.85, 0.9), _trim)
	for i in 6:
		var at := Vector3((-1.0 if i % 2 == 0 else 1.0) * (17.0 + (i / 2) % 2 * 2.0), 0, 66.0 + (i / 2) * 4.0)
		_add(Vector3(1.4, 0.08, 1.4), at + Vector3(0, 0.9, 0), _trim)
		_add(Vector3(0.2, 0.9, 0.2), at + Vector3(0, 0.45, 0), _trim)
		for sz: float in [-1.0, 1.0]:
			_add(Vector3(1.4, 0.45, 0.35), at + Vector3(0, 0.22, sz * 1.0), _paving)


## The ticket windows across the walk, facing the car park: challenges,
## practice and tournaments.
func _build_tickets() -> void:
	for side: float in [-1.0, 1.0]:
		var mid := Vector3(side * 11.0, 0, TICKETS_Z - 2.0)
		_add(Vector3(10.0, 3.6, 4.0), mid + Vector3(0, 1.8, 0), _wall)
		_add(Vector3(11.0, 0.3, 5.6), mid + Vector3(0, 3.75, 0.8), _trim)
		for k: float in [-2.0, 2.0]:
			_window(Vector3(side * 11.0 + k, 0, TICKETS_Z + 1.38), PI, "tickets",
					"Tickets: fight, challenge, tournaments", "TICKETS", AMBER)
		_label("TICKETS  ·  FIGHTERS", mid + Vector3(0, 4.3, 2.82), 0.0, 0.014, AMBER, 64)


# --- The car park ------------------------------------------------------------

## Rows of parked machines either side of the aisle up the middle, with lamp
## posts. The machines are still boxes, solid like everything else.
func _build_car_park() -> void:
	var rows: Array[float] = [PARK_Z.x + 6.0, PARK_Z.x + 13.0, PARK_Z.y - 13.0, PARK_Z.y - 6.0]
	# The painted bays.
	for z: float in rows:
		for side: float in [-1.0, 1.0]:
			var x := side * 9.0
			while absf(x) < PARK_HALF_X - 2.0:
				_skin(Vector3(0.12, 0.02, 5.0), Vector3(x - side * 1.6, -0.02, z), _paint)
				x += side * 3.2
	for z: float in rows:
		var nose := 1.0 if z == rows[0] or z == rows[2] else -1.0
		for side: float in [-1.0, 1.0]:
			var x := side * 10.6
			while absf(x) < PARK_HALF_X - 2.0:
				if _rng.randf() < 0.72:
					_car(Vector3(x, 0, z), nose)
				x += side * 3.2
	for x: float in [-36.0, -12.0, 12.0, 36.0]:
		for z: float in [PARK_Z.x + 9.5, PARK_Z.y - 9.5]:
			_add(Vector3(0.3, 8.0, 0.3), Vector3(x, 4.0, z), _trim)
			_add(Vector3(1.6, 0.25, 0.5), Vector3(x, 8.0, z), _trim)


## Lamp posts either side of the walk, from the gate to the car park, clear
## of the ticket blocks.
const WALK_LAMPS_X := 7.8
const WALK_LAMPS_Z: Array[float] = [60.0, 70.0, 80.0, 100.0]


func _build_walk_lamps() -> void:
	for side: float in [-1.0, 1.0]:
		for z: float in WALK_LAMPS_Z:
			_add(Vector3(0.22, 6.0, 0.22), Vector3(side * WALK_LAMPS_X, 3.0, z), _trim)
			_add(Vector3(1.2, 0.2, 0.4), Vector3(side * (WALK_LAMPS_X - 0.45), 6.0, z), _trim)


## A parked machine: a body and a cabin on top, nose to `nose` (+1 south).
func _car(at: Vector3, nose: float) -> void:
	var paint: Material = _car_paints[_rng.randi() % _car_paints.size()]
	var long := _rng.randf_range(3.9, 4.6)
	_add(Vector3(1.9, 0.8, long), at + Vector3(0, 0.6, 0), paint)
	_add(Vector3(1.6, 0.6, long * 0.5), at + Vector3(0, 1.3, -nose * long * 0.06), _glass)
	if Look.enabled and _art.randf() < 0.5:
		for sx: float in [-0.65, 0.65]:
			pit.call("_glow", Vector3(0.35, 0.12, 0.05), Transform3D(Basis.IDENTITY,
					at + Vector3(sx, 0.75, nose * (long * 0.5 + 0.02))), WARM_WHITE, 3.0)
			pit.call("_glow", Vector3(0.35, 0.1, 0.05), Transform3D(Basis.IDENTITY,
					at + Vector3(sx, 0.8, -nose * (long * 0.5 + 0.02))), RED, 2.0)


# --- Markers -----------------------------------------------------------------

## Where people arrive (the car park's aisle, facing the bowl) and where
## anyone back within the return window lands (before the turnstiles).
func _markers() -> void:
	for i in 10:
		var marker := Marker3D.new()
		marker.name = "Arrival%d" % i
		marker.position = Vector3((i % 5 - 2) * 1.6, 0.1, ARRIVAL_Z + (i / 5) * 2.0)
		marker.set_meta("yaw", 0.0)
		marker.add_to_group("spawn_player")
		root.add_child(marker)
	for i in 4:
		var marker := Marker3D.new()
		marker.name = "Return%d" % i
		marker.position = Vector3((i - 1.5) * 1.8, 0.1, RETURN_Z)
		marker.set_meta("yaw", 0.0)
		marker.add_to_group("spawn_return")
		root.add_child(marker)


## A window the arena's view opens like a booth: a marker to stand on, its
## counter in front and the screen behind it at head height. `yaw` turns the
## marker so its +Z points at the counter.
func _window(at: Vector3, yaw: float, kind: String, label: String, title: String, color: Color) -> void:
	var marker := Marker3D.new()
	marker.name = "Window%d" % root.get_child_count()
	marker.position = at + Vector3(0, 0.0, 0)
	marker.rotation.y = yaw
	marker.set_meta("label", label)
	marker.set_meta("kind", kind)
	marker.add_to_group("arena_booth")
	root.add_child(marker)
	var basis := Basis(Vector3.UP, yaw)
	_add(Vector3(1.8, 1.05, 0.5), at + basis * Vector3(0, 0.525, 0.75), _trim, yaw)
	var screen := Node3D.new()
	screen.name = "Screen"
	screen.position = Vector3(0, 1.6, 1.08)
	screen.rotation.y = PI
	marker.add_child(screen)
	var title_label := Label3D.new()
	title_label.text = title
	title_label.font_size = 64
	title_label.pixel_size = 0.0028
	title_label.modulate = color
	title_label.position = Vector3(0, 0.66, 0)
	screen.add_child(title_label)
	if Look.enabled:
		var glow := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.6, 0.9)
		var lit := StandardMaterial3D.new()
		lit.albedo_color = Color(0.16, 0.1, 0.04)
		lit.emission_enabled = true
		lit.emission = color * 0.4
		quad.material = lit
		glow.mesh = quad
		screen.add_child(glow)


# --- Dressing ----------------------------------------------------------------

## Lit edges, lamp heads, a dark city round the ground and the real lights.
func _dress() -> void:
	var venue: GDScript = pit.get("_venue")
	# The walk's edges and the ramp's rails glow amber, leading you in.
	for side: float in [-1.0, 1.0]:
		var z := RAMP_FOOT_Z + 0.5
		while z < PARK_Z.x:
			pit.call("_glow", Vector3(0.14, 0.03, 2.4), Transform3D(Basis.IDENTITY, Vector3(side * 6.9, 0.0, z + 1.2)),
					AMBER, 2.2)
			z += 4.0
	for x: float in [-4.4, 4.4]:
		pit.call("_glow", Vector3(0.08, 5.6, 0.95), Transform3D(Basis.IDENTITY, Vector3(x, 3.0, TURNSTILE_Z)), AMBER, 3.0)
	pit.call("_glow", Vector3(9.8, 0.08, 1.05), Transform3D(Basis.IDENTITY, Vector3(0, 6.0, TURNSTILE_Z)), AMBER, 3.0)
	for x: float in TURNSTILE_POSTS:
		pit.call("_glow", Vector3(0.36, 0.06, 0.92), Transform3D(Basis.IDENTITY, Vector3(x, 1.02, TURNSTILE_Z)), AMBER, 2.5)
	# The halls' and windows' trims.
	pit.call("_glow", Vector3(0.08, 0.1, HALL_Z.y - HALL_Z.x), Transform3D(Basis.IDENTITY,
			Vector3(HALL_X - 3.0, 4.05, (HALL_Z.x + HALL_Z.y) * 0.5)), AMBER, 3.0)
	pit.call("_glow", Vector3(0.1, 0.1, HALL_Z.y - HALL_Z.x + 1.0), Transform3D(Basis.IDENTITY,
			Vector3(-HALL_X + 0.5, 6.0, (HALL_Z.x + HALL_Z.y) * 0.5)), AMBER, 2.0)
	for side: float in [-1.0, 1.0]:
		pit.call("_glow", Vector3(11.0, 0.1, 0.1), Transform3D(Basis.IDENTITY,
				Vector3(side * 11.0, 3.6, TICKETS_Z + 3.6)), AMBER, 3.0)
	# The big screen's frame, red and blue at its sides.
	var size: Vector2 = venue.BOARD_SIZE * 2.0
	var z: float = venue.OUTER_RADIUS + 1.65
	for y_sign: float in [-1.0, 1.0]:
		pit.call("_glow", Vector3(size.x + 0.6, 0.12, 0.1), Transform3D(Basis.IDENTITY,
				Vector3(0, 18.5 + y_sign * (size.y * 0.5 + 0.2), z)), AMBER, 3.5)
	pit.call("_glow", Vector3(0.14, size.y + 0.5, 0.1), Transform3D(Basis.IDENTITY, Vector3(-size.x * 0.5 - 0.3, 18.5, z)), RED, 3.5)
	pit.call("_glow", Vector3(0.14, size.y + 0.5, 0.1), Transform3D(Basis.IDENTITY, Vector3(size.x * 0.5 + 0.3, 18.5, z)), BLUE, 3.5)
	# Lamp heads in the car park, and the carts' awnings.
	for x: float in [-36.0, -12.0, 12.0, 36.0]:
		for lz: float in [PARK_Z.x + 9.5, PARK_Z.y - 9.5]:
			pit.call("_glow", Vector3(1.4, 0.06, 0.4), Transform3D(Basis.IDENTITY, Vector3(x, 7.86, lz)), WARM_WHITE, 4.0)
	for at: Vector3 in [Vector3(-12, 0, 63), Vector3(12, 0, 63), Vector3(-12, 0, 77), Vector3(12, 0, 77)]:
		pit.call("_glow", Vector3(3.6, 0.1, 0.1), Transform3D(Basis.IDENTITY, at + Vector3(0, 2.6, 1.4)),
				RED if at.x < 0.0 else BLUE, 2.5)
	pit.call("_glow", Vector3(0.1, 0.06, HALL_Z.y - HALL_Z.x - 1.0), Transform3D(Basis.IDENTITY,
			Vector3(HALL_X - 2.9, 4.02, (HALL_Z.x + HALL_Z.y) * 0.5)), WARM_WHITE, 4.0)
	_dress_facade()
	_dress_skyline()
	# The walk's lamp heads.
	for side: float in [-1.0, 1.0]:
		for lz: float in WALK_LAMPS_Z:
			pit.call("_glow", Vector3(1.0, 0.06, 0.3), Transform3D(Basis.IDENTITY,
					Vector3(side * (WALK_LAMPS_X - 0.45), 5.86, lz)), WARM_WHITE, 4.0)
	# Real lights, none casting shadows: one under every lamp head in the
	# car park and along the walk, the gate, the halls, the ticket windows,
	# the square, and a flood off the big screen onto the gate.
	var spots: Array = []
	for x: float in [-36.0, -12.0, 12.0, 36.0]:
		for lz: float in [PARK_Z.x + 9.5, PARK_Z.y - 9.5]:
			spots.append([Vector3(x, 7.4, lz), WARM_WHITE, 6.0, 24.0])
	for side: float in [-1.0, 1.0]:
		# Every other lamp along the walk, staggered across it: a few strong
		# lights rather than many keep it cheap to draw.
		for k in WALK_LAMPS_Z.size():
			if (k % 2 == 0) == (side < 0.0):
				spots.append([Vector3(side * (WALK_LAMPS_X - 0.6), 5.5, WALK_LAMPS_Z[k]), WARM_WHITE, 7.0, 20.0])
		spots.append([Vector3(side * 11.0, 4.6, TICKETS_Z + 4.0), WARM_WHITE, 5.0, 16.0])
	spots.append_array([[Vector3(0, 12, 72), WARM_WHITE, 10.0, 48.0], [Vector3(0, 8, TURNSTILE_Z + 3.0), AMBER, 6.0, 22.0],
			[Vector3(0, 15, venue.OUTER_RADIUS + 6.0), WARM_WHITE, 8.0, 34.0],
			[Vector3(-HALL_X - 6.0, 5, (HALL_Z.x + HALL_Z.y) * 0.5), WARM_WHITE, 6.0, 16.0]])
	# The halls' fronts along the square and their ends toward the car park,
	# washed from in front so they don't stand black against the lit square.
	for side: float in [-1.0, 1.0]:
		for hz: float in [HALL_Z.x + 4.0, HALL_Z.y - 4.0]:
			spots.append([Vector3(side * (HALL_X - 5.0), 4.5, hz), AMBER if side > 0.0 else WARM_WHITE, 6.0, 16.0])
		spots.append([Vector3(side * (HALL_X + 8.0), 5.0, HALL_Z.y + 5.0), WARM_WHITE, 6.0, 16.0])
	for spot: Array in spots:
		var lamp := Look.lamp(spot[1], spot[2], spot[3])
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 120.0
		lamp.distance_fade_length = 30.0
		lamp.position = spot[0]
		root.add_child(lamp)


## The bowl's outside reads as a stadium from the car park: lit bands round
## the rim and ribs of light up it, as the stands' own edges are lit inside.
func _dress_facade() -> void:
	var venue: GDScript = pit.get("_venue")
	var outer: float = venue.OUTER_RADIUS + 1.04
	var rim_top: float = venue.WALL_HEIGHT + venue.STAND_TIERS * venue.TIER_RISE + 4.0
	for band: Array in [[0.3, 2.0], [4.2, 1.6], [rim_top - 0.35, 3.0]]:
		pit.call("_glow_ring", outer, 0.1, 0.14, band[0], AMBER, band[1], 96)
	var segments: int = venue.SEGMENTS
	for i in segments:
		if i % 2 == 1 or i == 0:
			continue
		var angle := TAU * i / segments
		var out := Vector3(sin(angle), 0, cos(angle))
		var c: Color = AMBER
		if out.x < -0.6:
			c = RED
		elif out.x > 0.6:
			c = BLUE
		pit.call("_glow", Vector3(0.22, rim_top - 0.6, 0.1), Transform3D(Basis(Vector3.UP, angle),
				out * outer + Vector3(0, rim_top * 0.5, 0)), c, 2.2)
	# The gate's frame in the rim.
	for x: float in [-3.3, 3.3]:
		pit.call("_glow", Vector3(0.14, RIM_GATE_TOP, 0.14), Transform3D(Basis.IDENTITY,
				Vector3(x, RIM_GATE_TOP * 0.5, outer)), AMBER, 3.5)


## A ring of dark towers far out with lit windows, so the bowl stands in a
## city at night rather than in a void. View only: past the ground's edge.
func _dress_skyline() -> void:
	var dark := _flat(Color(0.05, 0.05, 0.07))
	var windows := Color(1.0, 0.75, 0.45)
	for i in 48:
		var bearing := TAU * (i + _art.randf() * 0.6) / 48.0
		var radius := SKYLINE_RADIUS + _art.randf_range(0.0, 90.0)
		var wide := _art.randf_range(18.0, 40.0)
		var tall := _art.randf_range(20.0, 90.0)
		var at := Vector3(sin(bearing) * radius, tall * 0.5, cos(bearing) * radius)
		var place := Transform3D(Basis(Vector3.UP, bearing), at)
		pit.call("_batch", dark).append_from(pit.call("_box_mesh", Vector3(wide, tall, wide * 0.6)), 0, place)
		for k in int(tall / 12.0):
			if _art.randf() < 0.55:
				pit.call("_glow", Vector3(wide * _art.randf_range(0.3, 0.8), 0.6, 0.1), Transform3D(Basis(Vector3.UP, bearing),
						at + Basis(Vector3.UP, bearing) * Vector3(0, -tall * 0.5 + 6.0 + k * 12.0, -wide * 0.3 - 0.06)),
						windows, 1.2)


# --- Helpers -----------------------------------------------------------------

## A solid box in the forecourt, joined to the venue's batches.
func _add(size: Vector3, at: Vector3, material: Material, yaw := 0.0, tilt := Vector3.ZERO) -> void:
	pit.call("_add", size, at, yaw, material, root, tilt)


## A box that is only drawn (paint on the ground): no collision.
func _skin(size: Vector3, at: Vector3, material: Material) -> void:
	pit.call("_batch", material).append_from(pit.call("_box_mesh", size), 0, Transform3D(Basis.IDENTITY, at))


func _label(text: String, at: Vector3, yaw: float, pixel: float, color: Color, font_size: int) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 8
	label.position = at
	label.rotation.y = yaw
	root.add_child(label)
	return label


func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	return mat
