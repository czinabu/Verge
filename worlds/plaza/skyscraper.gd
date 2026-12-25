extends RefCounted
## The believable towers of the megacity (`megacity.gd`), for where people
## can come near: stepped shafts with stone piers or lines of neon, ledges,
## balconies, louvred plant floors, planted terraces and an open, lit crown.
## What is behind the glass is `skyscraper.gdshader`'s. View only.
##
## A handful of designs (`DESIGNS`), each one mesh shared by every tower that
## wears it: a tower differs by its height, its turn, its lit rooms and its
## neon. Local space: y down from the roof (0), -Z the front.

const SHADER := preload("res://assets/shaders/skyscraper.gdshader")

## Kinds of surface, as the shader reads them.
const GLASS := 0
const SOLID := 1
const LOUVRE := 2
const LIGHT := 3
const ROOF := 4
## Tones of a solid, and colours of a light.
const METAL := 0.0
const BRONZE := 0.5
const STONE := 1.0
const WARM := 0.0
const ACCENT := 0.5
const BEACON := 1.0

## The designs. "size": across and deep (m). "plan": the footprint, "notched"
## corners, "cut" corners or "round". "steps": [how far under the roof this
## step of the shaft ends, its share of the size], the lowest first. "neon":
## dark glass with lines of light, else pale stone. "homes": balconies up the
## notches. "brace": lit crossed bracing over the long faces. "reach": how far under the roof there is detail; below it the
## tower is lost in the canyon's haze.
const DESIGNS := [
	{"size": Vector2(40, 36), "plan": "notched", "steps": [[200.0, 1.0], [110.0, 0.84], [45.0, 0.66], [0.0, 0.46]], "neon": false, "homes": true, "reach": 570.0},
	{"size": Vector2(42, 38), "plan": "notched", "steps": [[170.0, 1.0], [75.0, 0.78], [0.0, 0.56]], "neon": true, "homes": false, "reach": 630.0},
	{"size": Vector2(36, 36), "plan": "cut", "steps": [[150.0, 1.0], [50.0, 0.82], [0.0, 0.62]], "neon": false, "homes": false, "reach": 630.0},
	{"size": Vector2(44, 22), "plan": "notched", "steps": [[70.0, 1.0], [0.0, 0.8]], "neon": true, "homes": false, "brace": true, "reach": 410.0},
	{"size": Vector2(32, 32), "plan": "round", "steps": [[90.0, 1.0], [28.0, 0.82], [0.0, 0.6]], "neon": true, "homes": false, "reach": 410.0},
	{"size": Vector2(28, 26), "plan": "notched", "steps": [[95.0, 1.0], [30.0, 0.82], [0.0, 0.6]], "neon": false, "homes": true, "reach": 410.0},
	{"size": Vector2(56, 48), "plan": "notched", "steps": [[260.0, 1.0], [120.0, 0.8], [0.0, 0.58]], "neon": true, "homes": false, "brace": true, "reach": 600.0},
	{"size": Vector2(62, 62), "plan": "cut", "steps": [[220.0, 1.0], [90.0, 0.8], [0.0, 0.58]], "neon": true, "homes": false, "reach": 600.0},
	{"size": Vector2(26, 26), "plan": "cut", "steps": [[60.0, 1.0], [0.0, 0.74]], "neon": true, "homes": false, "reach": 410.0},
]
## Every tower's foot, this far under its roof: past the canyon floor.
const FOOT := 950.0

const STOREY := 3.8
const BAY := 1.6
## A pier stands every so many bays; a room is as wide.
const PIER_BAYS := 4
## A ledge runs round every so many storeys, and a plant floor (louvres, two
## storeys) takes the place of every so many ledges.
const LEDGE_EVERY := 9
const PLANT_EVERY := 3
## The corner notches, where the balconies are (m).
const NOTCH := 4.4
## How far up a lamp on a terrace washes the wall behind it (m).
const WASH := 16.0
## How far a band of neon lights the glass over and under it (m).
const GLOW := 7.0

var _st := SurfaceTool.new()
var _walls := 0
var _neon := false
var _shape := "notched"
var _homes := false
var _brace := false
## Without balconies and the sides of piers, for far off.
var _light := false
## No detail under this height.
var _detail_from := 0.0


## A design as one surface's arrays, worked out on any thread, as is every
## piece here. `light`: the version for far off.
func build(design: Dictionary, light := false) -> Array:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_neon = design.neon
	_shape = design.plan
	_homes = design.homes and not light
	_light = light
	_brace = design.get("brace", false)
	_detail_from = -float(design.reach)
	var size: Vector2 = design.size
	var steps: Array = design.steps
	var y := _snap(-FOOT)
	for i in steps.size():
		var to := _snap(-float(steps[i][0]))
		var half := size * 0.5 * float(steps[i][1])
		_tier(half, y, to, i > 0)
		if i + 1 < steps.size():
			_terrace(half, size * 0.5 * float(steps[i + 1][1]), to)
		else:
			_crown(half, to)
		y = to
	return _st.commit_to_arrays()


## The stone surround a skyway comes in through, two storeys high, its
## middle on the tower's face.
func door() -> Array:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_door()
	return _st.commit_to_arrays()


## A skyway `length` long down Z, middle at the origin: a glazed tube over a
## truss, lamps under its floor.
func bridge(length: float) -> Array:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := length * 0.5
	for side: float in [-1.0, 1.0]:
		var n := Vector3(side, 0, 0)
		# One storey of glass, floor and roof edges proud of it.
		_wall(Vector3(side * 3.0, 0, half * side), Vector3(side * 3.0, 0, -half * side), n, 0.0, STOREY, GLASS, METAL)
		_box(Vector3(side * 3.1, -0.3, 0), Vector3(0.7, 0.7, length), STONE)
		_box(Vector3(side * 3.1, STOREY + 0.1, 0), Vector3(0.6, 0.4, length), BRONZE)
		_box(Vector3(side * 2.2, -3.4, 0), Vector3(0.45, 0.45, length), METAL)
		_box(Vector3(side * 3.48, -0.55, 0), Vector3(0.08, 0.1, length), WARM, LIGHT)
	_box(Vector3(0, -0.4, 0), Vector3(6.0, 0.4, length), METAL)
	_box(Vector3(0, STOREY + 0.15, 0), Vector3(6.0, 0.3, length), METAL)
	var bays := maxi(2, int(round(length / 6.4)))
	var step := length / bays
	for k in bays + 1:
		var z := -half + step * k
		for side: float in [-1.0, 1.0]:
			_box(Vector3(side * 3.15, STOREY * 0.5, z), Vector3(0.45, STOREY, 0.4), STONE)
			_strut(Vector3(side * 2.9, -0.6, z), Vector3(side * 2.2, -3.4, z), 0.28)
			if k < bays:
				var up := k % 2 == 0
				_strut(Vector3(side * 2.2, -3.4 if up else -0.6, z), Vector3(side * 2.2, -0.6 if up else -3.4, z + step), 0.28)
		_box(Vector3(0, -3.4, z), Vector3(4.4, 0.3, 0.3), METAL)
		if k < bays:
			_box(Vector3(0, -0.65, z + step * 0.5), Vector3(0.9, 0.12, 0.9), WARM, LIGHT)
	return _st.commit_to_arrays()


## The monorail: a beam on a ring of `radius`, its top at `height`, on
## pylons from `foot`, a line of light along its outer edge.
func rail(radius: float, height: float, foot: float) -> Array:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 72
	for i in count:
		var a := TAU * i / count
		var b := TAU * (i + 1) / count
		for ring: Array in [[1.5, STONE, SOLID, -1.8, -4.0], [1.1, METAL, SOLID, -4.0, -4.7], [1.56, WARM, LIGHT, -3.5, -3.75]]:
			for side: float in [1.0, -1.0]:
				var r: float = radius + side * float(ring[0])
				var p := Vector3(sin(a) * r, 0, cos(a) * r)
				var q := Vector3(sin(b) * r, 0, cos(b) * r)
				var n := Vector3(sin((a + b) * 0.5), 0, cos((a + b) * 0.5)) * side
				if side > 0.0:
					_wall(p, q, n, height + float(ring[4]), height + float(ring[3]), ring[2], ring[1])
				else:
					_wall(q, p, n, height + float(ring[4]), height + float(ring[3]), ring[2], ring[1])
		_deck_piece(a, b, radius, 1.5, height - 1.8, true)
		_deck_piece(a, b, radius, 1.5, height - 4.0, false)
		_deck_piece(a, b, radius, 1.1, height - 4.7, false)
		if i % 4 == 0:
			var at := Vector3(sin(a), 0, cos(a)) * radius
			_box(at + Vector3(0, (foot + height - 4.7) * 0.5, 0), Vector3(3.2, height - 4.7 - foot, 3.2), STONE)
			_box(at + Vector3(0, height - 6.6, 0), Vector3(5.4, 2.6, 5.4), STONE)
			_box(at + Vector3(0, height - 8.1, 0), Vector3(4.2, 0.3, 4.2), WARM, LIGHT)
	return _st.commit_to_arrays()


## One stretch of the rail's top or underside, from angle `a` to `b`.
func _deck_piece(a: float, b: float, radius: float, half: float, y: float, up: bool) -> void:
	var c := Color(ROOF / 8.0, 1.0 if up else 0.5, 0.0, METAL if up else STONE)
	var da := Vector3(sin(a), 0, cos(a))
	var db := Vector3(sin(b), 0, cos(b))
	var h := Vector3(0, y, 0)
	var p := [da * (radius + half) + h, db * (radius + half) + h, db * (radius - half) + h, da * (radius - half) + h]
	if not up:
		p = [p[3], p[2], p[1], p[0]]
	_quad(p, Vector3.UP if up else Vector3.DOWN, [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN], [c, c, c, c], Vector2(1, 0))


static func material(neon := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	if neon:
		mat.set_shader_parameter("stone", Color(0.30, 0.31, 0.40))
		mat.set_shader_parameter("bronze", Color(0.20, 0.21, 0.29))
		mat.set_shader_parameter("metal", Color(0.24, 0.25, 0.33))
		mat.set_shader_parameter("lit_share", 0.42)
		mat.set_shader_parameter("neon", 1.0)
	return mat


## The glass of the towers on the deck, whose models carry no numbers for
## the shader: `storey` theirs, `bay` a whole share of their width.
static func model_glass(storey: float, bay: float) -> ShaderMaterial:
	var mat := material(true)
	mat.set_shader_parameter("by_place", true)
	mat.set_shader_parameter("storey", storey)
	mat.set_shader_parameter("place_bay", bay)
	return mat


static func _snap(y: float) -> float:
	return roundf(y / STOREY) * STOREY


## The footprint, in the order `_wall` wants it: a rectangle with a square
## bite out of each corner, or with its corners cut off, or round.
func _plan(half: Vector2, notch: float) -> PackedVector2Array:
	var x := half.x
	var z := half.y
	var c := notch
	if _shape == "round":
		var ring := PackedVector2Array()
		for i in 16:
			var turn := PI * 0.5 + TAU * (0.5 - i) / 16.0
			ring.append(Vector2(cos(turn) * x, sin(turn) * z))
		return ring
	if _shape == "cut":
		return PackedVector2Array([
			Vector2(-x + c, z), Vector2(x - c, z), Vector2(x, z - c), Vector2(x, -z + c),
			Vector2(x - c, -z), Vector2(-x + c, -z), Vector2(-x, -z + c), Vector2(-x, z - c)])
	return PackedVector2Array([
		Vector2(-x + c, z), Vector2(x - c, z), Vector2(x - c, z - c), Vector2(x, z - c),
		Vector2(x, -z + c), Vector2(x - c, -z + c), Vector2(x - c, -z), Vector2(-x + c, -z),
		Vector2(-x + c, -z + c), Vector2(-x, -z + c), Vector2(-x, z - c), Vector2(-x + c, z - c)])


## The faces that carry piers: a notched plan's four long ones, or all.
func _faces(plan: PackedVector2Array) -> Array:
	return [0, 3, 6, 9] if _shape == "notched" else range(plan.size())


static func _notch(half: Vector2) -> float:
	return minf(NOTCH, minf(half.x, half.y) * 0.36)


## One step of the shaft: glass between piers, cut by ledges and plant
## floors, balconies up the notches.
func _tier(half: Vector2, from: float, to: float, washed: bool) -> void:
	var notch := _notch(half)
	var plan := _plan(half, notch)
	# Where the glass is broken: [from, to] of each plant floor.
	var y := from
	var count := 0
	while y < to - 0.1:
		var next := minf(y + LEDGE_EVERY * STOREY, to)
		if to - next < 3.0 * STOREY:
			next = to
		var plant := count % PLANT_EVERY == PLANT_EVERY - 1 and next < to and y > _detail_from
		var glass_to := next - 2.0 * STOREY if plant else next
		if washed and count == 0:
			# The terrace's lamps wash up the first storeys.
			var lit := minf(y + WASH, glass_to)
			_ring(plan, y, lit, GLASS, BRONZE, 0.6, 1.0, 1.0, 0.0)
			_ring(plan, lit, glass_to, GLASS, BRONZE)
		elif _neon and y > _detail_from and glass_to - y > GLOW * 2.0:
			# The bands of light spill onto the storeys next to them.
			_ring(plan, y, y + GLOW, GLASS, METAL, 1.0, 1.0, 0.75, 0.0)
			_ring(plan, y + GLOW, glass_to - GLOW, GLASS, METAL)
			_ring(plan, glass_to - GLOW, glass_to, GLASS, METAL, 1.0, 1.0, 0.0, 0.75)
		else:
			_ring(plan, y, glass_to, GLASS, METAL if _neon else BRONZE)
		if plant:
			# Set in, dark, a line of light under the storey over it.
			var inner := _plan(half - Vector2(0.9, 0.9), notch)
			if _neon and (count / PLANT_EVERY) % 2 == 0:
				# A sky lobby in its place, lit through.
				_ring(inner, glass_to, next, GLASS, STONE, 0.7, 0.5, 0.5, 0.5)
			else:
				_ring(inner, glass_to, next, LOUVRE, STONE, 0.7, 0.5, 0.55, 0.0)
			_annulus(inner, plan, glass_to + 0.15, true, 0.6)
			_annulus(inner, plan, next - 0.3, false, 0.35)
			_slab(plan, glass_to - 0.35, glass_to + 0.15, 0.5, STONE)
			if not _light:
				_slab(inner, glass_to + 0.2, glass_to + (0.9 if _neon else 0.36), 0.3, ACCENT if _neon else WARM, LIGHT)
			if _neon:
				_slab(plan, next + 0.45, next + 0.8, 0.5, ACCENT, LIGHT)
				if not _light:
					_slab(plan, next + 1.3, next + 1.65, 0.5, ACCENT, LIGHT)
		if next < to and next > _detail_from:
			_slab(plan, next - 0.3, next + 0.3, 0.55, STONE)
		y = next
		count += 1
	_piers(plan, maxf(from, _detail_from), to, washed)
	if _homes:
		_balconies(half, notch, maxf(from, _detail_from), to)
	if _neon:
		_neon_lines(plan, maxf(from, _detail_from), to)


## Lines of light: up the inside of each notch, or up every other corner,
## and round the top of the step.
func _neon_lines(plan: PackedVector2Array, from: float, to: float) -> void:
	for i: int in [2, 5, 8, 11] if _shape == "notched" else range(0, plan.size(), 2 if _shape == "cut" else 4):
		# A tube standing out of a dark rail.
		var out := plan[i].normalized()
		var mid := (from + to) * 0.5
		if not _light:
			_box(Vector3(plan[i].x + out.x * 0.3, mid, plan[i].y + out.y * 0.3), Vector3(1.5, to - from, 1.5), METAL)
		_box(Vector3(plan[i].x + out.x * 1.1, mid, plan[i].y + out.y * 1.1), Vector3(0.6, to - from, 0.6), ACCENT, LIGHT)
	_slab(plan, to - 1.9, to - 1.5, 0.55, ACCENT, LIGHT)
	if not _light:
		_slab(plan, to - 3.0, to - 2.6, 0.55, ACCENT, LIGHT)
	if _shape == "notched" and not _light:
		_ledges(plan, from, to)
	if _brace:
		_bracing(plan, from, to)


## A floor across each notch every few storeys, so its depth reads.
func _ledges(plan: PackedVector2Array, from: float, to: float) -> void:
	var y := _snap(from) + 3.0 * STOREY
	while y < to - STOREY:
		for i: int in [2, 5, 8, 11]:
			var inner := plan[i]
			var sx := signf(inner.x)
			var sz := signf(inner.y)
			var deep := absf(plan[(i + 1) % 12].x - inner.x) + absf(plan[(i + 1) % 12].y - inner.y) - 1.4
			_plate(Vector3(inner.x + sx * deep * 0.5, y, inner.y + sz * deep * 0.5), deep, sx, sz)
		y += 3.0 * STOREY


## Crossed bracing over the two broad faces, a line of light down each bar.
func _bracing(plan: PackedVector2Array, from: float, to: float) -> void:
	for i: int in [0, 6]:
		var a := plan[i]
		var b := plan[i + 1]
		var t := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
		var n := t.cross(Vector3.UP)
		var count := maxi(1, int(round((to - from) / (a.distance_to(b) * 1.1))))
		var tall := (to - from) / count
		for k in count:
			for flip: bool in [false, true]:
				var low := b if flip else a
				var high := a if flip else b
				var p := Vector3(low.x, from + tall * k, low.y) + n
				var q := Vector3(high.x, from + tall * (k + 1), high.y) + n
				if not _light:
					_strut(p, q, 1.0)
				_strut(p + n * 0.55, q + n * 0.55, 0.4, ACCENT, LIGHT)


## Stone piers up the four long faces, one every `PIER_BAYS` bays.
func _piers(plan: PackedVector2Array, from: float, to: float, washed: bool) -> void:
	for i: int in _faces(plan):
		var a := plan[i]
		var b := plan[(i + 1) % plan.size()]
		var t := (b - a).normalized()
		var n := Vector3(t.x, 0, t.y).cross(Vector3.UP)
		var spots := _bays((b - a).length()) / PIER_BAYS
		# Where faces meet at a corner they share the pier on it.
		for k in spots + (1 if _shape == "notched" else 0):
			var at := a.lerp(b, float(k) / spots)
			var ends := k == 0 or k == spots
			var size := Vector2(1.1 if ends else 0.7, 0.75)
			_pier(Vector3(at.x, 0, at.y), Vector3(t.x, 0, t.y), n, size, from, to, washed)


func _pier(at: Vector3, t: Vector3, n: Vector3, size: Vector2, from: float, to: float, washed: bool) -> void:
	var cuts := [from, minf(from + WASH, to), to] if washed else [from, to]
	for c in cuts.size() - 1:
		var w0 := 1.0 if washed and c == 0 else 0.0
		var l := at - t * size.x * 0.5 - n * 0.2
		var r := at + t * size.x * 0.5 - n * 0.2
		var out := n * (size.y + 0.2)
		_wall(l + out, r + out, n, cuts[c], cuts[c + 1], SOLID, STONE, 1.0, 1.0, w0, 0.0)
		if _light:
			continue
		_wall(l, l + out, -t, cuts[c], cuts[c + 1], SOLID, STONE, 0.6, 0.6, w0 * 0.8, 0.0)
		_wall(r + out, r, t, cuts[c], cuts[c + 1], SOLID, STONE, 0.6, 0.6, w0 * 0.8, 0.0)


## A balcony on every storey of every notch: a slab with a bronze rail.
func _balconies(half: Vector2, notch: float, from: float, to: float) -> void:
	var deep := notch - 0.9
	var y := _snap(from) + STOREY
	while y < to - STOREY * 0.5:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var inner := Vector3(sx * (half.x - notch), y, sz * (half.y - notch))
				var mid := inner + Vector3(sx, 0, sz) * deep * 0.5
				_plate(mid, deep, sx, sz)
				# The rail's two outer sides, one face each way.
				var corner := inner + Vector3(sx, 0, sz) * (deep - 0.08)
				_rail(Vector3(inner.x, 0, corner.z), Vector3(corner.x, 0, corner.z), Vector3(0, 0, sz), y)
				_rail(Vector3(corner.x, 0, inner.z), Vector3(corner.x, 0, corner.z), Vector3(sx, 0, 0), y)
		y += STOREY


func _rail(a: Vector3, b: Vector3, n: Vector3, y: float) -> void:
	var t := Vector3.UP.cross(n)
	if (b - a).dot(t) < 0.0:
		var c := a
		a = b
		b = c
	_wall(a, b, n, y + 0.14, y + 1.15, SOLID, BRONZE, 0.9, 1.0)


## A step's roof: a parapet, a planted bed with lamps along the wall above.
func _terrace(half: Vector2, above: Vector2, y: float) -> void:
	var notch := _notch(half)
	var plan := _plan(half, notch)
	_roof(half, notch, y)
	_slab(plan, y - 0.5, y + 1.3, 0.35, STONE)
	_slab(plan, y - 1.1, y - 0.95, 0.12, WARM, LIGHT)
	# Lamps between the parapet and the wall, and the planting round them.
	for s: float in [-1.0, 1.0]:
		var mid := (half + above) * 0.5
		_box(Vector3(0, y + 0.5, s * mid.y), Vector3(above.x * 1.7, 0.9, 0.9), BRONZE)
		_box(Vector3(s * mid.x, y + 0.5, 0), Vector3(0.9, 0.9, above.y * 1.7), BRONZE)
		_box(Vector3(0, y + 0.98, s * mid.y), Vector3(above.x * 1.6, 0.08, 0.3), WARM, LIGHT)
		_box(Vector3(s * mid.x, y + 0.98, 0), Vector3(0.3, 0.08, above.y * 1.6), WARM, LIGHT)


## The top: the piers run on past the roof as an open screen, lit from
## inside, round the plant room, the tanks and a stepped mast.
func _crown(half: Vector2, y: float) -> void:
	var notch := _notch(half)
	var plan := _plan(half, notch)
	var tall := 17.0
	_roof(half, notch, y)
	_slab(plan, y - 0.4, y + 0.5, 0.5, STONE)
	for i: int in _faces(plan):
		var a := plan[i]
		var b := plan[(i + 1) % plan.size()]
		var t := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
		var spots := _bays((b - a).length()) / 2
		# Where faces meet at a corner they share the pier on it.
		for k in spots + (1 if _shape == "notched" else 0):
			var at := a.lerp(b, float(k) / spots)
			_beam(Vector3(at.x, y, at.y), t, Vector2(0.45, 0.9), tall, 1.0)
	for level: float in ([1.0] if _light else [0.5, 1.0]):
		_slab(plan, y + tall * level - 0.35, y + tall * level + 0.35, 0.45, STONE)
		if not _light:
			_slab_back(plan, y + tall * level - 0.35, y + tall * level + 0.35)
	_slab(plan, y + tall + 0.35, y + tall + 0.95, 0.3, ACCENT, LIGHT)
	# The plant room, washed by the lamps at its foot so the screen reads
	# against it.
	var core := half * 0.62
	var inner := _plan(core, notch * 0.4)
	_ring(inner, y, y + 11.0, LOUVRE, STONE, 0.6, 1.0, 1.0, 0.25)
	_roof(core, notch * 0.4, y + 11.0)
	_slab(inner, y + 0.1, y + 0.3, 0.5, WARM, LIGHT)
	if not _light:
		_box(Vector3(core.x * 0.4, y + 12.6, core.y * 0.3), Vector3(4.2, 3.2, 3.4), METAL)
		_box(Vector3(-core.x * 0.45, y + 12.2, -core.y * 0.35), Vector3(3.2, 2.4, 5.0), METAL)
	var at := y + 11.0
	for part: Array in [[1.8, 14.0], [1.0, 16.0], [0.45, 18.0]]:
		_box(Vector3(0, at + float(part[1]) * 0.5, 0), Vector3(part[0], part[1], part[0]), METAL)
		at += part[1]
		_box(Vector3(0, at, 0), Vector3(float(part[0]) + 1.2, 1.4, float(part[0]) + 1.2), BEACON, LIGHT)


func _door() -> void:
	var y := 0.0
	var z := -0.6
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 5.0, y + 1.5, z), Vector3(2.2, 13.0, 3.2), STONE)
		_box(Vector3(side * 3.8, y + 1.5, z - 1.4), Vector3(0.12, 11.0, 0.12), WARM, LIGHT)
	_box(Vector3(0, y + 7.6, z), Vector3(12.2, 1.6, 3.6), STONE)
	_box(Vector3(0, y - 4.6, z), Vector3(12.2, 1.6, 3.6), STONE)


# --- Pieces ---

static func _bays(length: float) -> int:
	return maxi(1, int(round(length / BAY / PIER_BAYS))) * PIER_BAYS


## Walls round a whole footprint.
func _ring(plan: PackedVector2Array, y0: float, y1: float, kind: int, tone: float, open0 := 1.0, open1 := 1.0, wash0 := 0.0, wash1 := 0.0) -> void:
	for i in plan.size():
		var a := plan[i]
		var b := plan[(i + 1) % plan.size()]
		var t := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
		# The notches see less sky.
		var shut := 0.55 if _shape == "notched" and i % 3 != 0 else 1.0
		# and a neon tower's are lit by the tube up them.
		var lit := 0.5 if _neon and shut < 1.0 and kind != LIGHT and y0 > _detail_from else 0.0
		_wall(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), t.cross(Vector3.UP), y0, y1, kind, tone,
				open0 * shut, open1 * shut, maxf(wash0, lit), maxf(wash1, lit))


## An upright quad from `a` to `b` (left to right as seen from outside).
func _wall(a: Vector3, b: Vector3, n: Vector3, y0: float, y1: float, kind: int, tone: float,
		open0 := 1.0, open1 := 1.0, wash0 := 0.0, wash1 := 0.0) -> void:
	if y1 - y0 < 0.01:
		return
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var bays := _bays(length) if length > 3.0 else (2 if length > 2.4 else 1)
	_walls += 1
	var info := Vector2(length / bays, _walls % 512)
	var up := Vector3.UP
	var c0 := Color(kind / 8.0, open0, wash0, tone)
	var c1 := Color(kind / 8.0, open1, wash1, tone)
	_quad([a + up * y0, b + up * y0, b + up * y1, a + up * y1], n,
			[Vector2(0, y0 / STOREY), Vector2(bays, y0 / STOREY), Vector2(bays, y1 / STOREY), Vector2(0, y1 / STOREY)],
			[c0, c0, c1, c1], info)


## Four corners as seen from outside: bottom left, bottom right, top right,
## top left.
func _quad(p: Array, n: Vector3, uv: Array, colors: Array, info: Vector2) -> void:
	for i: int in [0, 3, 2, 0, 2, 1]:
		_st.set_normal(n)
		_st.set_uv(uv[i])
		_st.set_uv2(info)
		_st.set_color(colors[i])
		_st.add_vertex(p[i])


## A flat face up or down: `mid` its middle, `size` its reach in x and z.
func _flat(mid: Vector3, size: Vector2, n: Vector3, kind: int, tone: float, open := 1.0) -> void:
	var x := Vector3(size.x * 0.5, 0, 0)
	var z := Vector3(0, 0, size.y * 0.5) * signf(n.y)
	var c := Color(kind / 8.0, open, 0.0, tone)
	_quad([mid - x + z, mid + x + z, mid + x - z, mid - x - z], n,
			[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [c, c, c, c], Vector2(1, 0))


func _box(mid: Vector3, size: Vector3, tone: float, kind := SOLID) -> void:
	var h := size * 0.5
	_ring_plain(mid, h, kind, tone)
	_flat(mid + Vector3(0, h.y, 0), Vector2(size.x, size.z), Vector3.UP, LIGHT if kind == LIGHT else ROOF, tone)
	_flat(mid - Vector3(0, h.y, 0), Vector2(size.x, size.z), Vector3.DOWN, LIGHT if kind == LIGHT else ROOF, tone, 0.35)


func _ring_plain(mid: Vector3, h: Vector3, kind: int, tone: float) -> void:
	var c := [Vector3(-h.x, 0, h.z), Vector3(h.x, 0, h.z), Vector3(h.x, 0, -h.z), Vector3(-h.x, 0, -h.z)]
	var base := Vector3(mid.x, 0, mid.z)
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		_wall(base + a, base + b, (b - a).normalized().cross(Vector3.UP), mid.y - h.y, mid.y + h.y, kind, tone)


## A balcony's slab in the notch at corner (`sx`, `sz`): its top, its
## underside and its two open edges, none where it meets the walls.
func _plate(mid: Vector3, deep: float, sx: float, sz: float) -> void:
	var h := deep * 0.5
	var up := Vector3(0, 0.14, 0)
	_flat(mid + up, Vector2(deep, deep), Vector3.UP, ROOF, STONE)
	_flat(mid - up, Vector2(deep, deep), Vector3.DOWN, ROOF, STONE, 0.35)
	var foot := Vector3(mid.x, 0, mid.z)
	for n: Vector3 in [Vector3(sx, 0, 0), Vector3(0, 0, sz)]:
		var t := Vector3.UP.cross(n) * h
		_wall(foot + n * h - t, foot + n * h + t, n, mid.y - 0.14, mid.y + 0.14, SOLID, STONE)


## A band standing `out` proud all round a footprint, closed top and bottom.
func _slab(plan: PackedVector2Array, y0: float, y1: float, out: float, tone: float, kind := SOLID) -> void:
	var outer := PackedVector2Array()
	var count := plan.size()
	for i in count:
		var before := (plan[i] - plan[(i + count - 1) % count]).normalized()
		var after := (plan[(i + 1) % count] - plan[i]).normalized()
		var n0 := Vector2(-before.y, before.x)
		var n1 := Vector2(-after.y, after.x)
		outer.append(plan[i] + (n0 + n1) * out / (1.0 + n0.dot(n1)))
	_ring(outer, y0, y1, kind, tone)
	var flat := LIGHT if kind == LIGHT else ROOF
	# Far off, nobody looks down on a ledge.
	if not _light:
		_annulus(plan, outer, y1, true, 1.0, tone, flat)
	_annulus(plan, outer, y0, false, 0.3, tone, flat)


## The flat ring between two footprints at height `y`, facing up or down.
func _annulus(inner: PackedVector2Array, outer: PackedVector2Array, y: float, up: bool, open: float,
		tone := STONE, kind := ROOF) -> void:
	var c := Color(kind / 8.0, open, 0.0, tone)
	var uv := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
	for i in inner.size():
		var j := (i + 1) % inner.size()
		var a := Vector3(outer[i].x, y, outer[i].y)
		var b := Vector3(outer[j].x, y, outer[j].y)
		var ia := Vector3(inner[i].x, y, inner[i].y)
		var ib := Vector3(inner[j].x, y, inner[j].y)
		_quad([a, b, ib, ia] if up else [ia, ib, b, a], Vector3.UP if up else Vector3.DOWN, uv, [c, c, c, c], Vector2(1, 0))


## A footprint's roof, fanned out from its middle.
func _roof(half: Vector2, notch: float, y: float) -> void:
	var plan := _plan(half, notch)
	var c := Color(ROOF / 8.0, 0.8, 0.0, METAL)
	for i in plan.size():
		var a := plan[i]
		var b := plan[(i + 1) % plan.size()]
		for p: Vector2 in [a, Vector2.ZERO, b]:
			_st.set_normal(Vector3.UP)
			_st.set_uv(Vector2.ZERO)
			_st.set_uv2(Vector2(1, 0))
			_st.set_color(c)
			_st.add_vertex(Vector3(p.x, y, p.y))


## The inner side of a rail that stands clear of any wall.
func _slab_back(plan: PackedVector2Array, y0: float, y1: float) -> void:
	for i in plan.size():
		var a := plan[(i + 1) % plan.size()]
		var b := plan[i]
		var t := Vector3(b.x - a.x, 0, b.y - a.y).normalized()
		_wall(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), t.cross(Vector3.UP), y0, y1, SOLID, STONE, 0.7, 0.7, 0.6, 0.6)


## An upright fin of the crown, lit from its foot.
func _beam(at: Vector3, t: Vector3, size: Vector2, tall: float, wash: float) -> void:
	var n := t.cross(Vector3.UP)
	var x := t * size.x * 0.5
	var z := n * size.y * 0.5
	var foot := Vector3(at.x, 0, at.z)
	var c := [foot - x + z, foot + x + z, foot + x - z, foot - x - z]
	var normals := [n, t, -n, -t]
	for i in 4:
		_wall(c[i], c[(i + 1) % 4], normals[i], at.y, at.y + tall, SOLID, STONE, 1.0, 1.0, wash, 0.15)


## A square bar between two points.
func _strut(a: Vector3, b: Vector3, thick: float, tone := METAL, kind := SOLID) -> void:
	var along := (b - a).normalized()
	var x := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var z := x.cross(along)
	var c := Color(kind / 8.0, 0.7, 0.0, tone)
	for i in 4:
		var n := x.rotated(along, i * PI * 0.5)
		var s := z.rotated(along, i * PI * 0.5) * thick * 0.5
		var o := n * thick * 0.5
		_quad([a + o + s, a + o - s, b + o - s, b + o + s], n,
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [c, c, c, c], Vector2(1, 0))
