extends RefCounted
## Meridian's paddock: where everyone arrives on race night (Caleb's call:
## walk in to the event, like arriving at a big stadium). A fans' car park
## west of race control, then a lit arch, a short street with food trucks,
## tables, a crowd and the league wall, and race control's desks straight
## ahead, where a racer signs on. About eleven seconds' walk. Anyone back
## within the world's `return_window` lands just inside the arch instead.
##
## The ground here is kept clear for it: Coilrun's road runs north of it,
## Skyhook's Corkscrew west and its Flyover south, and the works keep out
## (`map.gd` `WORKS_KEEP_OUT`). The markers are gameplay (`markers`, built
## on every machine); the rest is spectacle (`dress`, a `stands.gd`), solid
## on every machine and drawn only where `Look` is on, from its own seed.
##
## Map contract it adds: Marker3D nodes in group "spawn_player" (the car
## park) and "spawn_return" (inside the arch), each with a meta "yaw" that
## turns the arrival toward race control.
##
## Load with `const Paddock := preload("res://worlds/meridian/paddock.gd")`.

## Positive X is east, toward race control.
const PARK_X := Vector2(-254.0, -224.0)
const PARK_Z := Vector2(-50.0, -6.0)
const ARCH_X := -216.0
const STREET_Z := Vector2(-44.0, -12.0)
## Where people arrive, and where returners land.
const ARRIVAL := Vector3(-246.0, 0.3, -28.0)
const RETURN_AT := Vector3(-207.0, 0.3, -28.0)
## Facing east, toward race control's desks.
const FACING := -PI * 0.5
## The middle of race control's row of desks (`map.gd` `_build_race_control`).
const DESKS := Vector3(-180.0, 0.0, -37.5)
## The car park's lamp masts, at the aisle's edges.
const MASTS := [Vector3(-250.0, 0, -21.5), Vector3(-238.0, 0, -34.5), Vector3(-229.0, 0, -21.5),
		Vector3(-226.0, 0, -34.5)]
## Where strings of lights cross the street, a post at each side clear of
## the trucks, tables and the league wall, a lamp over the middle.
const STREET_SPANS: Array[float] = [-206.0, -196.0, -186.0]
## The street's sides the spans' posts stand at.
const SPAN_Z := Vector2(-40.0, -16.0)
## What the works keep clear of here: [centre, radius, fence distance].
const KEEP_OUT := [Vector3(-232, 0, -28), 42.0, 30.0]

const CYAN := Color(0.3, 0.85, 1.0)
const AMBER := Color(1.0, 0.6, 0.2)
const MAGENTA := Color(1.0, 0.3, 0.7)
const WARM := Color(1.0, 0.85, 0.65)
const SEED := 5303


## The arrival and return spots. Gameplay: built on every machine.
static func markers(map: Node3D) -> void:
	for i in 8:
		var marker := Marker3D.new()
		marker.name = "Arrival%d" % i
		marker.position = ARRIVAL + Vector3((i / 4) * 2.0, 0, (i % 4 - 1.5) * 1.8)
		marker.set_meta("yaw", FACING)
		marker.add_to_group("spawn_player")
		map.add_child(marker)
	for i in 4:
		var marker := Marker3D.new()
		marker.name = "Return%d" % i
		marker.position = RETURN_AT + Vector3(0, 0, (i - 1.5) * 1.8)
		marker.set_meta("yaw", FACING)
		marker.add_to_group("spawn_return")
		map.add_child(marker)


## The car park, the arch, the street and its people, through `st` (a
## `stands.gd`): solid everywhere, drawn where `Look` is on.
static func dress(st: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var dark: Material = st.get("dark")
	var steel: Material = st.get("steel")
	var paints: Array[Material] = []
	for tint: Color in [Color(0.5, 0.1, 0.12), Color(0.1, 0.18, 0.4), Color(0.55, 0.55, 0.58), Color(0.08, 0.08, 0.09),
			Color(0.6, 0.45, 0.1), Color(0.3, 0.1, 0.4)]:
		paints.append(Look.surface("metal", {"metal": 0.4, "tint": tint, "grime": 0.2, "scale": 0.5}))
	var asphalt := Look.surface("asphalt", {"tint": Color(0.26, 0.26, 0.28), "grime": 0.3, "scale": 0.25})
	_car_park(st, rng, paints, asphalt, dark)
	_arch(st, dark, steel)
	_street(st, rng, dark, steel)


static func _box(st: RefCounted, size: Vector3, at: Vector3, mat: Material, yaw := 0.0) -> void:
	st.call("box", size, Transform3D(Basis(Vector3.UP, yaw), at), mat)


## Rows of fans' machines either side of the aisle down the middle, nose
## to the aisle, with lit bay lines and two lamp masts.
static func _car_park(st: RefCounted, rng: RandomNumberGenerator, paints: Array[Material], asphalt: Material,
		dark: Material) -> void:
	var mid := Vector3((PARK_X.x + PARK_X.y) * 0.5, 0, (PARK_Z.x + PARK_Z.y) * 0.5)
	# The lot's surface, a hair above the salt so it reads as paved.
	_box(st, Vector3(PARK_X.y - PARK_X.x, 0.04, PARK_Z.y - PARK_Z.x), mid + Vector3(0, 0.02, 0), asphalt)
	for side: float in [-1.0, 1.0]:
		var z := ARRIVAL.z + side * 9.0
		var x := PARK_X.x + 2.0
		while x < PARK_X.y - 1.5:
			if rng.randf() < 0.75:
				var paint: Material = paints[rng.randi() % paints.size()]
				var long := rng.randf_range(3.9, 4.5)
				var at := Vector3(x, 0, z + side * long * 0.5)
				_box(st, Vector3(1.9, 0.8, long), at + Vector3(0, 0.6, 0), paint)
				_box(st, Vector3(1.6, 0.6, long * 0.5), at + Vector3(0, 1.3, side * 0.3), dark)
				if rng.randf() < 0.5:
					for sx: float in [-0.6, 0.6]:
						_box(st, Vector3(0.35, 0.12, 0.05), at + Vector3(sx, 0.75, -side * (long * 0.5 + 0.03)),
								st.call("glow", WARM, 3.0))
			# The bay's line.
			_box(st, Vector3(0.12, 0.03, 5.0), Vector3(x + 1.5, 0.05, z + side * 2.5), st.call("glow", WARM, 0.6))
			x += 3.2
	for mast: Vector3 in MASTS:
		_box(st, Vector3(0.4, 10.0, 0.4), mast + Vector3(0, 5.0, 0), dark)
		_box(st, Vector3(0.8, 0.3, 2.4), mast + Vector3(0, 10.0, -signf(mast.z - ARRIVAL.z) * 0.9), dark)
		_box(st, Vector3(0.6, 0.06, 2.2), mast + Vector3(0, 9.84, -signf(mast.z - ARRIVAL.z) * 0.9),
				st.call("glow", WARM, 5.0))


## The lit arch over the way in: two towers and a span with the circuit's
## name, cyan and magenta like the rest of race night.
static func _arch(st: RefCounted, dark: Material, steel: Material) -> void:
	var height := 9.0
	for z: float in [STREET_Z.x - 1.0, STREET_Z.y + 1.0]:
		_box(st, Vector3(2.0, height, 2.0), Vector3(ARCH_X, height * 0.5, z), dark)
		_box(st, Vector3(0.16, height - 0.6, 0.16), Vector3(ARCH_X - 1.05, height * 0.5, z), st.call("glow", CYAN, 3.5))
	var span := STREET_Z.y - STREET_Z.x + 4.0
	var mid_z := (STREET_Z.x + STREET_Z.y) * 0.5
	_box(st, Vector3(1.6, 2.4, span), Vector3(ARCH_X, height + 1.2, mid_z), steel)
	for y: float in [height + 0.05, height + 2.35]:
		_box(st, Vector3(1.66, 0.14, span), Vector3(ARCH_X, y, mid_z), st.call("glow", MAGENTA, 3.5))
	# The name faces the car park (west); race control's way on the far side.
	st.call("label", "MERIDIAN CIRCUIT  ·  PADDOCK", Transform3D(Basis(Vector3.UP, -PI * 0.5),
			Vector3(ARCH_X - 0.85, height + 1.2, mid_z)), 160, CYAN, 0.012)
	st.call("label", "RACE CONTROL  ·  SIGN ON AT THE DESKS", Transform3D(Basis(Vector3.UP, PI * 0.5),
			Vector3(ARCH_X + 0.85, height + 1.2, mid_z)), 120, AMBER, 0.01)


## The street from the arch to race control: food trucks and tables on the
## north side, the league wall on the south, people standing about.
static func _street(st: RefCounted, _rng: RandomNumberGenerator, dark: Material, steel: Material) -> void:
	# Paving from the arch to race control, a hair above the salt.
	var paving := Look.surface("concrete", {"tint": Color(0.46, 0.45, 0.48), "grime": 0.2, "scale": 0.3})
	_box(st, Vector3(DESKS.x - 4.0 - ARCH_X, 0.04, STREET_Z.y - STREET_Z.x),
			Vector3((ARCH_X + DESKS.x - 4.0) * 0.5, 0.02, (STREET_Z.x + STREET_Z.y) * 0.5), paving)
	# Food trucks backed onto the north edge, serving hatch to the street.
	for k in 2:
		var at := Vector3(ARCH_X + 5.0 + k * 8.0, 0, STREET_Z.y + 0.5)
		_box(st, Vector3(6.0, 2.8, 2.4), at + Vector3(0, 1.6, 0), steel)
		_box(st, Vector3(2.0, 2.2, 2.3), at + Vector3(-3.6, 1.3, 0), dark)
		_box(st, Vector3(3.6, 0.9, 0.05), at + Vector3(0.4, 2.0, -1.23), st.call("glow", AMBER if k == 0 else MAGENTA, 2.2))
		_box(st, Vector3(4.2, 0.1, 1.2), at + Vector3(0.4, 2.7, -1.8), dark)
		for wx: float in [-2.0, 2.0]:
			for wz: float in [-1.0, 1.0]:
				_box(st, Vector3(0.4, 0.8, 0.4), at + Vector3(wx, 0.2, wz * 1.25), dark)
	# Tables in front of them.
	for k in 4:
		var at := Vector3(ARCH_X + 4.0 + k * 4.5, 0, STREET_Z.y - 5.5 - (k % 2) * 1.5)
		_box(st, Vector3(1.4, 0.08, 1.4), at + Vector3(0, 1.05, 0), steel)
		_box(st, Vector3(0.2, 1.05, 0.2), at + Vector3(0, 0.52, 0), dark)
	# The league wall on the south side, facing the street: the board's
	# times (Coilrun's, `race_board`) under a lit head.
	var wall := Vector3(ARCH_X + 9.0, 0, STREET_Z.x - 0.5)
	_box(st, Vector3(14.0, 7.0, 0.6), wall + Vector3(0, 4.5, 0), dark)
	for y: float in [1.05, 8.0]:
		_box(st, Vector3(14.2, 0.18, 0.66), wall + Vector3(0, y, 0), st.call("glow", CYAN, 3.0))
	for x: float in [-6.0, 6.0]:
		_box(st, Vector3(0.6, 1.0, 0.6), wall + Vector3(x, 0.5, 0), dark)
	st.call("label", "LEAGUE  ·  BEST LAPS TONIGHT", Transform3D(Basis(), wall + Vector3(0, 7.2, 0.35)), 140, AMBER, 0.01)
	var rows := Label3D.new()
	rows.name = "PaddockBoard"
	rows.add_to_group("race_board")
	rows.text = "No times yet"
	rows.font_size = 72
	rows.pixel_size = 0.012
	rows.line_spacing = 6
	rows.modulate = Color(0.6, 0.9, 1.0)
	rows.position = wall + Vector3(0, 4.2, 0.35)
	(st.get("root") as Node3D).add_child(rows)
	# Strings of lights across the street, each with a lamp over the middle.
	var bulb: Material = st.call("glow", WARM, 4.0)
	for x: float in STREET_SPANS:
		for z: float in [SPAN_Z.x, SPAN_Z.y]:
			_box(st, Vector3(0.22, 6.6, 0.22), Vector3(x, 3.3, z), dark)
		_box(st, Vector3(0.05, 0.05, SPAN_Z.y - SPAN_Z.x), Vector3(x, 6.4, (SPAN_Z.x + SPAN_Z.y) * 0.5), dark)
		var z := SPAN_Z.x + 1.5
		while z < SPAN_Z.y - 1.0:
			_box(st, Vector3(0.18, 0.18, 0.18), Vector3(x, 6.25 - 0.25 * sin(PI * (z - SPAN_Z.x) / (SPAN_Z.y - SPAN_Z.x)), z), bulb)
			z += 1.5
		_box(st, Vector3(1.4, 0.3, 1.4), Vector3(x, 6.2, (SPAN_Z.x + SPAN_Z.y) * 0.5), dark)
		_box(st, Vector3(1.2, 0.06, 1.2), Vector3(x, 6.03, (SPAN_Z.x + SPAN_Z.y) * 0.5), st.call("glow", WARM, 5.0))
	# Lit kerbs along the way, pointing at race control.
	var x := ARCH_X + 2.0
	while x < DESKS.x - 16.0:
		for z: float in [STREET_Z.x + 2.5, STREET_Z.y - 1.5]:
			_box(st, Vector3(2.0, 0.04, 0.14), Vector3(x, 0.04, z), st.call("glow", CYAN, 2.0))
		x += 4.0
	# People: round the tables, at the trucks and along the wall.
	st.call("fill_deck", Transform3D(Basis(), Vector3(ARCH_X + 11.0, 0, STREET_Z.y - 6.0)), Vector2(9.0, 3.0), 22)
	st.call("fill_deck", Transform3D(Basis(), Vector3(ARCH_X + 9.0, 0, STREET_Z.x + 3.5)), Vector2(6.0, 1.2), 10, 0.0)
	st.call("fill_deck", Transform3D(Basis(), Vector3((PARK_X.x + PARK_X.y) * 0.5, 0, ARRIVAL.z)), Vector2(10.0, 2.0), 8)


## Real lights, none casting shadows, coming up with the dark: a few strong
## ones rather than many, so the paddock stays cheap to draw: under every
## mast, over the middle of the street at each string of lights, under the
## arch and at the league wall. View only.
static func lights(art: Node3D) -> void:
	var spots: Array = []
	for mast: Vector3 in MASTS:
		spots.append([mast + Vector3(0, 9.4, -signf(mast.z - ARRIVAL.z) * 1.2), WARM, 7.0, 30.0])
	for x: float in STREET_SPANS:
		spots.append([Vector3(x, 5.6, (SPAN_Z.x + SPAN_Z.y) * 0.5), WARM, 8.0, 20.0])
	spots.append([Vector3(ARCH_X - 1.5, 7.5, (STREET_Z.x + STREET_Z.y) * 0.5), Color(1.0, 0.75, 0.9), 6.0, 20.0])
	spots.append([Vector3(ARCH_X + 9.0, 6.0, STREET_Z.x + 4.0), Color(0.75, 0.9, 1.0), 5.0, 18.0])
	for spot: Array in spots:
		var lamp := OmniLight3D.new()
		lamp.light_color = spot[1]
		lamp.set_meta(Look.NIGHT_ENERGY, spot[2])
		lamp.light_energy = float(spot[2]) * Look.night
		lamp.visible = lamp.light_energy > 0.02
		lamp.omni_range = spot[3]
		lamp.omni_attenuation = 1.2
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 120.0
		lamp.distance_fade_length = 30.0
		lamp.position = spot[0]
		lamp.add_to_group(Look.NIGHT_GROUP)
		art.add_child(lamp)
