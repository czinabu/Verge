extends Node3D
## The megacity round the Concourse (Caleb's ask: from the ground it should
## feel tall and grand, a city that goes on up and down for ever). View
## only: no collision, nothing read by the simulation, built by the map only
## where `Look` is on, from its own RNG so it never shifts the layout.
##
## The deck is one terrace part way up the city, not its roof. The towers
## round it stand on a canyon floor far below (`FLOOR_Y`) and rise in rings
## that fade into the haze: a near ring that looks down on you, a middle
## ring hundreds of metres over the deck, a far ring of giants a kilometre
## tall and a few landmark spires over all of it. Skyways link tower to
## tower, and streams of air traffic circle the Concourse at many heights.
##
## Everything is drawn in a handful of meshes: every tower box in one, lit
## with windows by `megacity.gdshader` from the world position (no window is
## geometry), the lights on top in another, and the traffic a few
## MultiMeshes flown by their shaders alone (`skycar.gd`, `sky_lanes.gd`), so
## none of it costs the CPU a thing per frame.

const MEGACITY_SHADER := preload("res://assets/shaders/megacity.gdshader")
const SKYCAR := preload("res://worlds/plaza/skycar.gd")
const SKYCAR_SHADER := preload("res://assets/shaders/skycar.gdshader")
const SKYCAR_GLOW := preload("res://assets/shaders/skycar_glow.gdshader")
const SKY_LANES := preload("res://worlds/plaza/sky_lanes.gd")
const SKYCRAFT := preload("res://worlds/plaza/skycraft.gd")
const SKYSCRAPER := preload("res://worlds/plaza/skyscraper.gd")
const SIGN_SHADER := preload("res://assets/shaders/holo_sign.gdshader")

## The canyon floor, far under the deck.
const FLOOR_Y := -420.0
const CYAN := Color(0.25, 0.9, 1.0)
const MAGENTA := Color(1.0, 0.3, 0.85)
const AMBER := Color(1.0, 0.62, 0.25)
const RED := Color(1.0, 0.18, 0.12)
## The rings of towers: [from, to, count, lowest top, highest top, narrowest,
## widest], radii from the middle of the deck and tops in metres over it.
const RINGS := [
	[300.0, 520.0, 46, 70.0, 300.0, 24.0, 46.0],
	[520.0, 900.0, 64, 160.0, 560.0, 34.0, 70.0],
	[900.0, 1500.0, 72, 260.0, 850.0, 50.0, 110.0],
	[1500.0, 2400.0, 60, 380.0, 1150.0, 70.0, 150.0],
]
## The rings whose towers are built in full (`skyscraper.gd`).
const FULL_RINGS := [RINGS[0], RINGS[1]]
## Landmark spires: [bearing, radius, top, width]. Placed where they stand
## over the places people look: past the gates, over Market Row and off the
## civic square and the residences.
const LANDMARKS := [
	[18.0, 820.0, 1350.0, 90.0],
	[160.0, 1050.0, 1500.0, 110.0],
	[95.0, 640.0, 980.0, 70.0],
	[265.0, 900.0, 1200.0, 85.0],
	[320.0, 1500.0, 1700.0, 140.0],
]
## The low city in the canyon under the rail: block tops between these.
const UNDERCITY := [260.0, 700.0, 180, -330.0, -45.0]
## Air lanes: [radius, height, craft each way, speed]. Each is a road
## (`sky_lanes.gd`) that bends round the towers near that radius.
const LANES := [
	[264.0, -21.0, 32, 32.0],
	[290.0, 85.0, 46, 55.0],
	[396.0, -30.0, 50, 60.0],
	[420.0, 120.0, 60, 65.0],
	[520.0, 210.0, 60, 80.0],
	[610.0, 60.0, 70, 75.0],
	[760.0, 320.0, 70, 90.0],
	[900.0, 160.0, 80, 85.0],
	[1100.0, 450.0, 80, 100.0],
	[1350.0, 260.0, 90, 95.0],
	[1700.0, 600.0, 90, 110.0],
]

## The cars' paints, the common ones more than once.
const PAINTS := [
	Color(0.62, 0.62, 0.66), Color(0.62, 0.62, 0.66), Color(0.80, 0.78, 0.75), Color(0.80, 0.78, 0.75),
	Color(0.16, 0.17, 0.20), Color(0.16, 0.17, 0.20), Color(0.05, 0.05, 0.065), Color(0.05, 0.05, 0.065),
	Color(0.36, 0.05, 0.06), Color(0.05, 0.11, 0.30), Color(0.04, 0.24, 0.27), Color(0.62, 0.30, 0.10),
]
## The craft (0 the car, then as `skycraft.gd` numbers them): each is drawn
## in full nearer than this (m), light past it.
const CRAFT_LIGHT_FROM := {0: 105.0, SKYCRAFT.VAN: 115.0, SKYCRAFT.BUS: 170.0, SKYCRAFT.HAULER: 170.0, SKYCRAFT.TRAIN: 190.0, SKYCRAFT.TRAIN_END: 190.0}
const CRAFT_NAMES := {0: "Cars", SKYCRAFT.VAN: "Vans", SKYCRAFT.BUS: "Buses", SKYCRAFT.HAULER: "Haulers", SKYCRAFT.TRAIN: "Trains", SKYCRAFT.TRAIN_END: "TrainEnds"}

## The near towers' skyways reach out to towers on this ring.
const TIE_RADIUS := 345.0
## The designs (`skyscraper.gd`) of the tie towers, in turn, stone and neon.
const TIE_DESIGNS := [0, 1, 2, 1]
## Past this far (m) a near tower is drawn in its lighter version.
const LIGHT_FROM := 430.0
## A skyway between towers is built in full when its middle is this near (m).
const NEAR_SKYWAYS := 560.0
## The skyways of the ties: one mesh, long enough to end inside the tower.
const TIE_SPAN := 206.0
## The monorail round the deck: its ring and the height of its rail.
const RAIL_RADIUS := 300.0
const RAIL_HEIGHT := 46.0
## Its trains: [cars, way round, where they start].
const TRAINS := [[7, 1.0, 0.0], [6, -1.0, 2.0], [7, 1.0, 3.5], [5, -1.0, 5.2]]
const TRAIN_SPEED := 32.0
## How far the view must draw to see all of it.
const VIEW_FAR := 3200.0

var rng := RandomNumberGenerator.new()
## The deck's rail radius: nothing stands nearer.
var rim := 240.0
var _boxes: Array = []
var _lights := {}
## Lit signs, colour -> parts, drawn with `holo_sign.gdshader`.
var _signs := {}
## Towers already placed, [position (xz), half width], so none overlap.
var _placed: Array = []
## Tower tops, for skyways: [position, top].
var _tops: Array = []
var _material: ShaderMaterial
## While true a tower's boxes and lights are worked out but not kept, so the
## towers after it still draw the same numbers.
var _unbuilt := false
## Towers to build in full: [design, where its roof's middle is, neon colour].
var _near: Array = []
## The tie skyways' places, and those of the doors they go in by.
var _bridges: Array[Transform3D] = []
var _doors: Array[Transform3D] = []
## Near skyways between other towers: [length, place].
var _tubes: Array = []
## The sign the last unbuilt tower would have had: [wide, tall, height, colour].
var _asked_sign: Array = []
## What the air lanes keep clear of: each tower's [middle, reach, top], and
## each skyway's two ends.
var _solids: Array = []
var _spans: Array = []
## The air lanes' roads and the cars on them, for whoever films them.
var roads: Array[PackedVector3Array] = []
var cars: Array = []
## Whether the roads are still being looked for (`_find_roads`).
var _finding := false

## The shapes every copy of the city is built from, as plain numbers
## (`_shape`), kept for the next visit, and the roads found for each city
## (`_find_roads`): a second of work on another thread in all.
static var _shapes := MeshArrays.Kept.new()
static var _roads := {}


func _init(p_seed: int, p_rim: float) -> void:
	rng.seed = p_seed
	rim = p_rim
	name = "Megacity"


## Works the city's shapes out ahead of the first visit
## (`WorldDef.prepare_map`), on any thread.
static func prepare() -> void:
	for design in SKYSCRAPER.DESIGNS.size():
		for light: bool in [false, true]:
			_shape("tower", design, light)
	for what: String in ["skyway", "door", "rail"]:
		_shape(what)
	for kind: int in CRAFT_LIGHT_FROM:
		for what: String in ["craft", "glow"]:
			_shape(what, kind)
		_shape("craft", kind, true)


## One shape's arrays (`MeshArrays.mesh_of`), worked out the first time it
## is asked for: a "tower" in a design, the ties' "skyway", its "door", the
## monorail's "rail", a "craft" by its kind or the "glow" of its lamps.
## `light` is what is drawn far off.
static func _shape(what: String, which := 0, light := false) -> Array:
	return _shapes.of([what, which, light], _shaped.bind(what, which, light))


static func _shaped(what: String, which: int, light: bool) -> Array:
	match what:
		"tower": return SKYSCRAPER.new().build(SKYSCRAPER.DESIGNS[which], light)
		"skyway": return SKYSCRAPER.new().bridge(TIE_SPAN)
		"door": return SKYSCRAPER.new().door()
		"rail": return SKYSCRAPER.new().rail(RAIL_RADIUS, RAIL_HEIGHT, FLOOR_Y)
		"craft": return _craft(which).build(light)
		"glow": return _craft(which).glow()
	return []


static func _craft(kind: int) -> SKYCAR:
	return SKYCRAFT.new(kind) if kind > 0 else SKYCAR.new()


## The window material of the rings further out.
static func material_for() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = MEGACITY_SHADER
	mat.set_shader_parameter("window_glow", 0.86)
	mat.set_shader_parameter("band_glow", 1.35)
	mat.set_shader_parameter("haze_reach", 510.0)
	return mat


## `near` is the map's own near ring, [[position, top], ...]: each is tied
## to the city past the rail by a skyway high over the deck. Awaited: with
## `art` (the map's `Look.dressing`) it breathes between its steps, so it
## spreads over frames under the lane between worlds; it stops if `art` goes.
func build(near: Array = [], art: Node = null) -> void:
	_material = material_for()
	_ties(near)
	for ring: Array in RINGS:
		if not await _go_on(art):
			return
		_ring(ring, ring in FULL_RINGS)
	for spec: Array in LANDMARKS:
		_landmark(spec)
	if not await _go_on(art) or not await _undercity(art) or not await _go_on(art):
		return
	_skyways()
	# The monorail round the deck; its trains fly with the traffic.
	for i in 18:
		_solids.append([_at(RAIL_RADIUS, i * 20.0), 2.7, RAIL_HEIGHT])
	_find_roads(art)
	await _raise_near(art)
	_canyon_floor()
	if not await _go_on(art):
		return
	await _flush(art)
	if not await _go_on(art):
		return
	await _traffic(art)


func _go_on(art: Node) -> bool:
	if art == null:
		return true
	return await Look.breathe(art)


## `full`: its towers are built in full (`skyscraper.gd`).
func _ring(ring: Array, full := false) -> void:
	var from: float = ring[0]
	var to: float = ring[1]
	var count: int = ring[2]
	var tries := count * 6
	var made := 0
	while made < count and tries > 0:
		tries -= 1
		var bearing := rng.randf() * 360.0
		var r := rng.randf_range(from, to)
		var w := rng.randf_range(ring[5], ring[6])
		var at := _at(r, bearing)
		if not _free(at, w * 0.75):
			continue
		var top := rng.randf_range(ring[3], ring[4])
		# Taller further out on average, but with a few short ones between,
		# so the skyline steps rather than ramps.
		if rng.randf() < 0.25:
			top *= 0.55
		var deep := rng.randf_range(0.7, 1.0) * w
		var yaw := rng.randf() * TAU
		_unbuilt = full
		_tower(at, w, deep, top, yaw)
		_unbuilt = false
		if full:
			_near_tower(_design_for(w, made), at, top, yaw)
		made += 1


func _free(at: Vector3, half: float) -> bool:
	for other: Array in _placed:
		var o: Vector3 = other[0]
		if Vector2(at.x - o.x, at.z - o.z).length() < (half + float(other[1])) * 1.15:
			return false
	_placed.append([at, half])
	return true


## One tower from the canyon floor to `top` over the deck: a shape picked
## at random from a few (stepped setbacks, a sheer slab with a crown, twin
## blades joined high up, a needle), lit by the window shader, with a crown
## of light and a red beacon.
func _tower(at: Vector3, w: float, d: float, top: float, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	if not _unbuilt:
		_solids.append([at, w * 0.6, top])
	var kind := rng.randi_range(0, 5)
	var bottom := FLOOR_Y
	var accent: Color = [CYAN, MAGENTA, AMBER, Color(0.6, 0.7, 1.0)][rng.randi_range(0, 3)]
	match kind:
		0:
			# Stepped setbacks, three to five of them.
			var tiers := rng.randi_range(3, 5)
			var y := bottom
			var tw := w
			var td := d
			var span := top - bottom
			for t in tiers:
				var share := 0.5 if t == 0 else (1.0 - 0.5) / float(tiers - 1)
				var tall := span * share
				_box(Vector3(tw, tall, td), at + Vector3(0, y + tall * 0.5, 0), turn)
				_band(at, Vector3(tw, 0, td), y + tall, turn, accent)
				y += tall
				tw *= rng.randf_range(0.66, 0.84)
				td *= rng.randf_range(0.66, 0.84)
			_crown(at, Vector3(tw, 0, td), top, turn, accent, rng.randf() < 0.5)
		1:
			# A sheer slab with a lit crown and a mast.
			_box(Vector3(w, top - bottom, d * 0.55), at + Vector3(0, (top + bottom) * 0.5, 0), turn)
			_band(at, Vector3(w, 0, d * 0.55), top, turn, accent)
			_crown(at, Vector3(w * 0.3, 0, d * 0.3), top, turn, accent, true)
		2:
			# Twin blades, joined by a bridge block high up.
			var gap := w * 0.35
			for side: float in [-1.0, 1.0]:
				var tall := top - bottom - (0.0 if side < 0 else top * 0.18)
				var c := at + turn * Vector3(side * (gap + w * 0.3) * 0.5, 0, 0)
				_box(Vector3(w * 0.3, tall, d), c + Vector3(0, bottom + tall * 0.5, 0), turn)
				_band(c, Vector3(w * 0.3, 0, d), bottom + tall, turn, accent)
			var link_y := top * rng.randf_range(0.45, 0.7)
			_box(Vector3(gap + w * 0.6, 14.0, d * 0.7), at + Vector3(0, link_y, 0), turn)
			_light(Vector3(gap + w * 0.62, 1.2, d * 0.72), at + Vector3(0, link_y - 7.0, 0), turn, accent)
			_crown(at + turn * Vector3(-(gap + w * 0.3) * 0.5, 0, 0), Vector3(w * 0.3, 0, d), top, turn, accent, false)
		4, 5:
			# A round or six-sided drum, stepping in once or twice, with a
			# lit ring at each step.
			var sides := 24 if kind == 4 else 6
			var y := bottom
			var tw := w
			var steps := rng.randi_range(2, 3)
			var span := top - bottom
			for t in steps:
				var tall := span * (0.6 if t == 0 else 0.4 / float(steps - 1))
				if not _unbuilt:
					_boxes.append([Vector3(tw, tall, tw), Transform3D(turn, at + Vector3(0, y + tall * 0.5, 0)), sides])
				_light_round(Vector3(tw + 1.2, 1.6, tw + 1.2), at + Vector3(0, y + tall - 0.8, 0), turn, accent, sides)
				y += tall
				tw *= rng.randf_range(0.6, 0.8)
			_crown(at, Vector3(tw * 0.5, 0, tw * 0.5), top, turn, accent, true)
		_:
			# A needle: a broad foot, a slim shaft and a long spire.
			var foot := (top - bottom) * 0.45
			_box(Vector3(w, foot, d), at + Vector3(0, bottom + foot * 0.5, 0), turn)
			_band(at, Vector3(w, 0, d), bottom + foot, turn, accent)
			var shaft := top - bottom - foot
			_box(Vector3(w * 0.5, shaft, d * 0.5), at + Vector3(0, bottom + foot + shaft * 0.5, 0), turn)
			_crown(at, Vector3(w * 0.5, 0, d * 0.5), top, turn, accent, true)
	_tops.append([at, top])
	_maybe_sign(at, w, top, turn)


## The middle layer (Caleb's ask): each near tower is tied to a tower of
## its own just past the rail by a skyway high over the deck, so the deck
## reads as part of the city rather than an island in front of it.
func _ties(near: Array) -> void:
	for i in near.size():
		var spec: Array = near[i]
		var from: Vector3 = spec[0]
		var top: float = spec[1]
		var out := Vector3(from.x, 0, from.z).normalized()
		var at := out * TIE_RADIUS
		var w := rng.randf_range(34.0, 46.0)
		_placed.append([at, w * 0.75])
		var anchor_top := rng.randf_range(360.0, 520.0)
		_unbuilt = true
		_tower(at, w, w * 0.9, anchor_top, atan2(out.x, out.z))
		_unbuilt = false
		var design: int = TIE_DESIGNS[i % TIE_DESIGNS.size()]
		var yaw := atan2(out.x, out.z)
		_near_tower(design, at, anchor_top, yaw)
		var y := top * rng.randf_range(0.4, 0.55)
		var turn := Basis(Vector3.UP, yaw)
		var deep: float = (SKYSCRAPER.DESIGNS[design].size as Vector2).y
		_doors.append(Transform3D(turn, at - out * deep * 0.5 + Vector3(0, y, 0)))
		_spans.append([from + Vector3(0, y, 0), at + Vector3(0, y, 0)])
		_bridges.append(Transform3D(turn, from + out * (6.0 + TIE_SPAN * 0.5) + Vector3(0, y, 0)))


## The design for a tower `w` across: one of the two nearest in size, by turns.
func _design_for(w: float, turn: int) -> int:
	var order := range(SKYSCRAPER.DESIGNS.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		return absf((SKYSCRAPER.DESIGNS[a].size as Vector2).x - w) < absf((SKYSCRAPER.DESIGNS[b].size as Vector2).x - w))
	return order[turn % 3]


## Notes down a tower to build in full, and hangs the sign it was given on
## the wall that looks at the deck, clear of its setbacks.
func _near_tower(design: int, at: Vector3, top: float, yaw: float) -> void:
	var look: Dictionary = SKYSCRAPER.DESIGNS[design]
	var color: Color = [CYAN, MAGENTA, AMBER][_near.size() % 3] if look.neon else CYAN
	_solids.append([at, (look.size as Vector2).length() * 0.5, top])
	_near.append([design, Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, top, 0)), color])
	if _asked_sign.is_empty():
		return
	var wide: float = _asked_sign[0]
	var tall: float = _asked_sign[1]
	var y := minf(_asked_sign[2], top - float(look.steps[0][0]) - tall * 0.5 - 6.0)
	color = _asked_sign[3]
	_asked_sign = []
	if y < 10.0:
		return
	var half: Vector2 = look.size * 0.5
	var best := Vector3.ZERO
	var reach := 0.0
	for side: Array in [[Vector3.RIGHT, half.x], [Vector3.LEFT, half.x], [Vector3.BACK, half.y], [Vector3.FORWARD, half.y]]:
		var n := Basis(Vector3.UP, yaw) * (side[0] as Vector3)
		if n.dot(-at) > best.dot(-at):
			best = n
			reach = side[1]
	if not _signs.has(color):
		_signs[color] = []
	(_signs[color] as Array).append([Vector3(wide, tall, 0.5),
			Transform3D(Basis(Vector3.UP, atan2(best.x, best.z)), at + best * (reach + 1.6) + Vector3(0, y, 0))])


## Builds each design once and stands every near tower: towers of one design
## share its mesh, so the renderer draws them together, and swap to its
## light version far off. The shapes are half a second of work, all of it
## off the frame; the frames only make the meshes and stand them.
func _raise_near(art: Node) -> void:
	var materials := {false: SKYSCRAPER.material(), true: SKYSCRAPER.material(true)}
	# The designs worn: [design, whether the light version, its towers].
	var worn: Array[Array] = []
	for design in SKYSCRAPER.DESIGNS.size():
		for light: bool in [false, true]:
			var wearers := _near.filter(func(spec: Array) -> bool: return spec[0] == design and (light or _comes_near(spec)))
			if not wearers.is_empty():
				worn.append([design, light, wearers])
	var tubes := _tubes
	var shapes: Variant = await _worked_out(art, func() -> Array:
		var out := worn.map(func(one: Array) -> Array: return _shape("tower", one[0], one[1]))
		for what: String in ["skyway", "door", "rail"]:
			out.append(_shape(what))
		for spec: Array in tubes:
			out.append(SKYSCRAPER.new().bridge(spec[0]))
		return out)
	if shapes == null:
		return
	for at in worn.size():
		if not await _go_on(art):
			return
		var mesh := MeshArrays.mesh_of(shapes[at])
		var light: bool = worn[at][1]
		var look: Dictionary = SKYSCRAPER.DESIGNS[worn[at][0]]
		for i in _near.size():
			var spec: Array = _near[i]
			if not spec in (worn[at][2] as Array):
				continue
			var node := _stand(mesh, materials[look.neon], spec[1])
			node.set_instance_shader_parameter("accent", spec[2])
			node.set_instance_shader_parameter("seed", float(i * 13))
			# The renderer measures to the middle of the bounds, far below.
			var middle := (spec[1] as Transform3D) * mesh.get_aabb().get_center()
			var swap := Vector2(LIGHT_FROM, middle.y).length()
			if light and not _comes_near(spec):
				continue
			if light:
				node.visibility_range_begin = swap
			else:
				node.visibility_range_end = swap
	if not await _go_on(art):
		return
	var next := worn.size()
	var tube := MeshArrays.mesh_of(shapes[next])
	for place in _bridges:
		_stand(tube, materials[false], place)
	var door := MeshArrays.mesh_of(shapes[next + 1])
	for place in _doors:
		_stand(door, materials[false], place)
	_stand(MeshArrays.mesh_of(shapes[next + 2]), materials[false], Transform3D.IDENTITY)
	for i in _tubes.size():
		if not await _go_on(art):
			return
		_stand(MeshArrays.mesh_of(shapes[next + 3 + i]), materials[false], _tubes[i][1])
	_near.clear()
	_tubes.clear()


## Whether anyone on the deck can come within `LIGHT_FROM` of this tower.
func _comes_near(spec: Array) -> bool:
	var at := (spec[1] as Transform3D).origin
	return Vector2(at.x, at.z).length() < rim + LIGHT_FROM


func _stand(mesh: Mesh, material: Material, place: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.transform = place
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node


## A landmark: a colossal stepped spire over everything, with lit fins up
## its corners and a long mast.
func _landmark(spec: Array) -> void:
	var at := _at(spec[1], spec[0])
	var top: float = spec[2]
	var w: float = spec[3]
	_placed.append([at, w * 0.8])
	_solids.append([at, w * 0.7, top])
	var turn := Basis(Vector3.UP, deg_to_rad(spec[0]) + PI / 4.0)
	var y := FLOOR_Y
	var tw := w
	var levels := [0.38, 0.24, 0.16, 0.12, 0.10]
	var span := top - y
	for share: float in levels:
		var tall := span * share
		_box(Vector3(tw, tall, tw), at + Vector3(0, y + tall * 0.5, 0), turn)
		# Fins up each corner, lit along their edge.
		for cx: float in [-1.0, 1.0]:
			for cz: float in [-1.0, 1.0]:
				var corner := turn * Vector3(cx * tw * 0.5, 0, cz * tw * 0.5)
				_light(Vector3(1.4, tall, 1.4), at + corner + Vector3(0, y + tall * 0.5, 0), turn, CYAN)
		_band(at, Vector3(tw, 0, tw), y + tall, turn, CYAN)
		y += tall
		tw *= 0.74
	var mast := top * 0.12
	_box(Vector3(tw * 0.25, mast, tw * 0.25), at + Vector3(0, top + mast * 0.5, 0), turn)
	_light(Vector3(tw * 0.3, 3.0, tw * 0.3), at + Vector3(0, top + mast, 0), turn, Color(0.8, 1.0, 1.0))
	_light(Vector3(4, 4, 4), at + Vector3(0, top + mast + 6.0, 0), turn, RED)
	_tops.append([at, top])


## The low city down in the canyon, round under the rail: what you see when
## you look over it.
func _undercity(art: Node) -> bool:
	var made := 0
	var tries: int = UNDERCITY[2] * 5
	while made < UNDERCITY[2] and tries > 0:
		if tries % 16 == 0 and not await _go_on(art):
			return false
		tries -= 1
		var bearing := rng.randf() * 360.0
		var r := rng.randf_range(UNDERCITY[0], UNDERCITY[1])
		var w := rng.randf_range(16.0, 40.0)
		var at := _at(r, bearing)
		if not _free(at, w * 0.6):
			continue
		var top := rng.randf_range(UNDERCITY[3], UNDERCITY[4])
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		_solids.append([at, w * 0.7, top])
		_box(Vector3(w, top - FLOOR_Y, w * rng.randf_range(0.6, 1.0)), at + Vector3(0, (top + FLOOR_Y) * 0.5, 0), turn)
		if rng.randf() < 0.5:
			_light(Vector3(w * 0.5, 1.5, w * 0.5), at + Vector3(0, top + 0.75, 0), turn,
					[CYAN, MAGENTA, AMBER][rng.randi_range(0, 2)])
		made += 1
	# The deck's own underside: the terrace sits on a great tapering pier
	# going down into the dark, ringed with lit bands.
	var y := -2.0
	var r := rim + 2.0
	for k in 6:
		if not await _go_on(art):
			return false
		var tall := 55.0
		for i in 24:
			var bearing := 360.0 * (i + 0.5) / 24.0
			var turn := Basis(Vector3.UP, -deg_to_rad(bearing))
			var seg := TAU * r / 24.0 + 2.0
			_box(Vector3(seg, tall, 6.0), _at(r - 3.0, bearing) + Vector3(0, y - tall * 0.5, 0), turn)
			if k % 2 == 0:
				_light(Vector3(seg, 0.8, 0.4), _at(r + 0.2, bearing) + Vector3(0, y - 4.0, 0), turn, CYAN)
		y -= tall
		r *= 0.86
	return true


## Skyways: long bridges between towers that stand near each other, at a
## height both reach, with lit edges.
func _skyways() -> void:
	var made := 0
	for i in _tops.size():
		if made >= 60:
			break
		var a: Array = _tops[i]
		for j in range(i + 1, _tops.size()):
			var b: Array = _tops[j]
			var pa: Vector3 = a[0]
			var pb: Vector3 = b[0]
			var span := Vector2(pb.x - pa.x, pb.z - pa.z).length()
			if span < 60.0 or span > 260.0 or rng.randf() > 0.35:
				continue
			var low := minf(a[1], b[1])
			var height := rng.randf_range(-200.0, low * 0.8)
			var mid := (pa + pb) * 0.5 + Vector3(0, height, 0)
			var yaw := atan2(pb.x - pa.x, pb.z - pa.z)
			var turn := Basis(Vector3.UP, yaw)
			made += 1
			_spans.append([Vector3(pa.x, height, pa.z), Vector3(pb.x, height, pb.z)])
			if Vector2(mid.x, mid.z).length() < NEAR_SKYWAYS:
				_tubes.append([span, Transform3D(turn, mid)])
				break
			_box(Vector3(8.0, 5.0, span), mid, turn)
			for side: float in [-1.0, 1.0]:
				_light(Vector3(0.6, 0.6, span), mid + turn * Vector3(side * 4.2, -2.2, 0), turn, AMBER)
			break


## The canyon floor: lit streets far below, lost in the warm haze.
func _canyon_floor() -> void:
	_box(Vector3(6000, 2, 6000), Vector3(0, FLOOR_Y - 1.0, 0), Basis.IDENTITY)


func _box(size: Vector3, at: Vector3, turn: Basis) -> void:
	if _unbuilt:
		return
	_boxes.append([size, Transform3D(turn, at)])


func _light(size: Vector3, at: Vector3, turn: Basis, color: Color) -> void:
	if _unbuilt:
		return
	if not _lights.has(color):
		_lights[color] = []
	(_lights[color] as Array).append([size, Transform3D(turn, at)])


## A lit band round a box's top edge at height `y`.
func _band(at: Vector3, size: Vector3, y: float, turn: Basis, color: Color) -> void:
	_light(Vector3(size.x + 0.8, 1.6, size.z + 0.8), at + Vector3(0, y - 0.8, 0), turn, color)


## A lit ring round a round tower.
func _light_round(size: Vector3, at: Vector3, turn: Basis, color: Color, sides: int) -> void:
	if _unbuilt:
		return
	if not _lights.has(color):
		_lights[color] = []
	(_lights[color] as Array).append([size, Transform3D(turn, at), sides])


## Now and then a great lit sign high on a tower's face toward the deck:
## a tall banner of light, no words, scrolling slowly (`holo_sign.gdshader`).
func _maybe_sign(at: Vector3, w: float, top: float, _turn: Basis) -> void:
	var flat := Vector2(at.x, at.z)
	if flat.length() > 1300.0 or rng.randf() > 0.3 or top < 120.0:
		return
	var facing := -flat.normalized()
	var yaw := atan2(facing.x, facing.y)
	var tall := rng.randf_range(40.0, minf(140.0, top * 0.35))
	var wide := minf(w * 0.55, tall * rng.randf_range(0.25, 0.5))
	var y := rng.randf_range(maxf(20.0, tall * 0.5), top - tall * 0.6)
	var face := at + Vector3(facing.x, 0, facing.y) * (w * 0.5 + 2.5)
	var color: Color = [CYAN, MAGENTA, AMBER][rng.randi_range(0, 2)]
	if _unbuilt:
		_asked_sign = [wide, tall, y, color]
		return
	if not _signs.has(color):
		_signs[color] = []
	(_signs[color] as Array).append([Vector3(wide, tall, 0.5), Transform3D(Basis(Vector3.UP, yaw), face + Vector3(0, y, 0))])


## The top of a tower: a lit cap, sometimes a mast, always a red beacon.
func _crown(at: Vector3, size: Vector3, top: float, turn: Basis, color: Color, mast: bool) -> void:
	_light(Vector3(size.x * 0.7, 2.0, size.z * 0.7), at + Vector3(0, top + 1.0, 0), turn, color)
	var tip := top + 2.0
	if mast:
		var tall := rng.randf_range(20.0, 70.0)
		_box(Vector3(2.5, tall, 2.5), at + Vector3(0, top + tall * 0.5, 0), turn)
		tip = top + tall
	_light(Vector3(3.0, 3.0, 3.0), at + Vector3(0, tip + 1.5, 0), turn, RED)


func _flush(art: Node = null) -> void:
	await _mesh(_boxes, _material, art)
	for color: Color in _lights:
		if not await _go_on(art):
			return
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color * 1.1
		mat.disable_fog = true
		await _mesh(_lights[color], mat, art)
	for color: Color in _signs:
		var sign_mat := ShaderMaterial.new()
		sign_mat.shader = SIGN_SHADER
		sign_mat.set_shader_parameter("color", color)
		sign_mat.set_shader_parameter("seed", rng.randf() * 10.0)
		await _mesh(_signs[color], sign_mat, art)
	_boxes.clear()
	_lights.clear()
	_signs.clear()


## One mesh of `parts`: [size, transform] a box, and how many sides after them
## a round or many-sided tower.
func _mesh(parts: Array, material: Material, art: Node = null) -> void:
	if parts.is_empty():
		return
	var arrays: Variant = await _worked_out(art, MeshArrays.blocks.bind(parts))
	if arrays == null:
		return
	var node := MeshInstance3D.new()
	node.mesh = MeshArrays.mesh_of(arrays, material)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


## Looks for the air lanes' roads between everything that stands (`_solids`,
## `_spans`), and works the craft that fly them out: the longest job of the
## city, so it is under way while the towers go up. `_traffic` waits for it.
func _find_roads(art: Node) -> void:
	_finding = true
	var solids := _solids
	var spans := _spans
	var inside := rim + 24.0
	# The same city has the same roads every visit.
	var key := hash([LANES, inside, solids, spans])
	var known := _roads.has(key)
	var found: Variant = await _worked_out(art, func() -> Array[PackedVector3Array]:
		for kind: int in CRAFT_LIGHT_FROM:
			_shape("craft", kind)
			_shape("craft", kind, true)
			_shape("glow", kind)
		var ways: Array[PackedVector3Array] = []
		if not known:
			for lane: Array in LANES:
				ways.append(SKY_LANES.find(lane[0], lane[1], inside, solids, spans))
		return ways)
	if found == null:
		return
	if not known:
		_roads[key] = found
	roads.assign(_roads[key])
	_finding = false


## The air traffic: the cars on their roads, and the monorail's trains.
func _traffic(art: Node) -> void:
	while _finding:
		await get_tree().process_frame
		if not is_instance_valid(art) or not is_inside_tree():
			return
	# The craft by kind. The roads that come by the deck carry the full mesh
	# and the light one, the shader showing one of them by how far off the
	# craft is; the rest only ever show the light one.
	var near := {}
	var all := {}
	for kind: int in CRAFT_LIGHT_FROM:
		near[kind] = []
		all[kind] = []
	for row in LANES.size():
		if not await _go_on(art):
			return
		var by := {}
		for kind: int in CRAFT_LIGHT_FROM:
			by[kind] = _comes_by(roads[row], CRAFT_LIGHT_FROM[kind])
		var flown := SKY_LANES.cars(row, SKY_LANES.length(roads[row]), LANES[row][2], LANES[row][3], rng)
		cars.append(flown)
		for one: Array in flown:
			one.append(PAINTS[rng.randi_range(0, PAINTS.size() - 1)])
			(all[one[2]] as Array).append(one)
			if by[one[2]]:
				(near[one[2]] as Array).append(one)
	if not await _go_on(art):
		return
	_trains(near, all)
	var map := SKY_LANES.texture(roads)
	for kind: int in all:
		if not await _go_on(art):
			return
		var title: String = CRAFT_NAMES[kind]
		_fly(title, MeshArrays.mesh_of(_shape("craft", kind)), near[kind], kind, map, SKYCAR_SHADER, true)
		_fly(title + "Far", MeshArrays.mesh_of(_shape("craft", kind, true)), all[kind], kind, map, SKYCAR_SHADER)
		if kind != SKYCRAFT.TRAIN:
			_fly(title + "Glow", MeshArrays.mesh_of(_shape("glow", kind)), all[kind], kind, map, SKYCAR_GLOW)


## Plain numbers worked out off the frame while the lane covers it.
func _worked_out(art: Node, job: Callable) -> Variant:
	if art == null:
		return job.call()
	return await Look.off_thread(art, job, Look.spread_dressing, true)


## Whether a craft on this road can come within `reach` of the deck.
func _comes_by(road: PackedVector3Array, reach: float) -> bool:
	for p in road:
		if Vector2(maxf(Vector2(p.x, p.z).length() - rim, 0.0), p.y).length() < reach:
			return true
	return false


func _fly(title: String, mesh: Mesh, flown: Array, kind: int, map: Texture2D, shader: Shader, full := false) -> void:
	if flown.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = flown.size()
	for i in flown.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, flown[i][0]))
		multi.set_instance_custom_data(i, flown[i][1])
		multi.set_instance_color(i, flown[i][3])
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("routes", map)
	mat.set_shader_parameter("railed", kind >= SKYCRAFT.TRAIN)
	if shader == SKYCAR_SHADER:
		mat.set_shader_parameter("swap", CRAFT_LIGHT_FROM[kind])
		mat.set_shader_parameter("full", full)
		mat.set_shader_parameter("craft", kind)
		mat.set_shader_parameter("cab", SKYCRAFT.cab(kind))
	_in_the_sky(title, multi, mat)


## The monorail's trains, nose to tail on a road of their own along the
## beam: a car with a nose at each end, the last one facing back.
func _trains(near: Dictionary, all: Dictionary) -> void:
	var ring := PackedVector3Array()
	for i in SKY_LANES.POINTS:
		ring.append(_at(RAIL_RADIUS, i * 360.0 / SKY_LANES.POINTS) + Vector3(0, RAIL_HEIGHT - 1.8, 0))
	roads.append(ring)
	var loop := SKY_LANES.length(ring)
	var pace := roundf(TRAIN_SPEED * SKY_LANES.HOUR / loop) * loop / SKY_LANES.HOUR
	var row := roads.size() - 1
	for train: Array in TRAINS:
		var way: float = train[1]
		for c in int(train[0]):
			var last: bool = c == int(train[0]) - 1
			var kind := SKYCRAFT.TRAIN_END if c == 0 or last else SKYCRAFT.TRAIN
			var at := fposmod(float(train[2]) * RAIL_RADIUS - c * 16.0 * way, loop)
			# Its number is 2 up on the last car, which wears its lamps red.
			var custom := Color(row, at, rng.randf() + (2.0 if last else 0.0), -way if last else way)
			var one := [Vector3(0, 0.5, -pace if last else pace), custom, kind, Color.WHITE]
			(near[kind] as Array).append(one)
			(all[kind] as Array).append(one)


## Stands a MultiMesh whose shader moves every instance: its bounds are the
## whole sky.
func _in_the_sky(title: String, multi: MultiMesh, mat: ShaderMaterial) -> void:
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = multi
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-2000, -500, -2000), Vector3(4000, 1500, 4000))
	add_child(node)


## A point `radius` metres out on compass `bearing` (degrees, 0 north, clockwise).
static func _at(radius: float, bearing: float) -> Vector3:
	var a := deg_to_rad(bearing)
	return Vector3(sin(a) * radius, 0, -cos(a) * radius)
