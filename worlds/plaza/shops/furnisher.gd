extends RefCounted
## The Furnisher's fit-out (`worlds/plaza/shop_kit.gd`): rooms set out to
## walk through, on oak parquet between deep blue walls. A sitting room in
## one window and a bedroom in the other, a dining table and a reading
## corner behind them, lamps hung over all of it, and pots, clocks and
## prints on the wall behind the counter.

const KIT := preload("res://worlds/plaza/shop_kit.gd")
const BLUE := Color(0.22, 0.32, 0.38, 0.0)
const CREAM := Color(0.76, 0.71, 0.62, 0.0)
const OAK := Color(0.60, 0.44, 0.29, 0.0)
const TEAK := Color(0.42, 0.28, 0.18, 0.0)
const RUST := Color(0.60, 0.28, 0.16, 0.0)
const OCHRE := Color(0.72, 0.50, 0.20, 0.0)
const SAGE := Color(0.42, 0.50, 0.40, 0.0)
const LINEN := Color(0.80, 0.77, 0.70, 0.0)
const NAVY := Color(0.20, 0.28, 0.42, 0.0)


static func build(f: KIT.Fit, accent: Color) -> void:
	f.light = Color(1.0, 0.82, 0.60)
	KIT.shell(f, [KIT.PARQUET, OAK], [KIT.PAINT, BLUE], [KIT.PAINT, CREAM.darkened(0.35)])
	_trimmings(f)
	_front(f, accent)
	_sitting_room(f)
	_bedroom(f)
	_dining(f)
	_reading(f)
	_back_wall(f, accent)
	KIT.counter(f, accent, [KIT.TIMBER, TEAK], [KIT.STONE, CREAM])
	_vase(f, Vector3(-2.4, 1.06, -6.4), 1.0, RUST)
	_swatches(f, Vector3(2.2, 1.07, -6.35))
	f.lamps.append([Vector3(0, 3.8, -3.4), 9.0, 9.5])
	f.lamps.append([Vector3(0, 3.4, -8.6), 8.0, 8.5])


static func _trimmings(f: KIT.Fit) -> void:
	for x: float in [-4.6, 4.6]:
		f.strips.append([Vector3(x, 5.2, -8.5), Vector3(x, 5.2, -2.0), 6.5, 2.4])
	# Beams, a picture rail and a deep skirting.
	for k in 5:
		f.block(Vector3(KIT.HALF * 2.0, 0.3, 0.24), Vector3(0, 5.78, -1.4 - k * 2.1), KIT.TIMBER, TEAK, k == 0, 0.0, 0)
	for s: float in [-1.0, 1.0]:
		f.trim(Vector3(0.07, 0.3, 10.5), Vector3(s * 7.7, 0.18, -5.4), CREAM)
		f.trim(Vector3(0.07, 0.09, 10.5), Vector3(s * 7.7, 4.1, -5.4), CREAM)
	f.trim(Vector3(15.3, 0.09, 0.07), Vector3(0, 4.1, KIT.BACK + 0.05), CREAM)
	f.trim(Vector3(2.6, 0.012, 1.1), Vector3(0, 0.05, -0.95), RUST.darkened(0.3), 0.0, Basis.IDENTITY, KIT.CLOTH)


## Painted joinery with small panes over a panelled foot, a striped awning
## over each window.
static func _front(f: KIT.Fit, accent: Color) -> void:
	var paint := NAVY.darkened(0.1)
	var span := 8.0 - KIT.DOOR
	for s: float in [-1.0, 1.0]:
		var mid := s * (KIT.DOOR + span * 0.5)
		f.block(Vector3(span, 0.7, 0.3), Vector3(mid, 0.35, 0), KIT.PAINT, paint)
		for k in 4:
			f.trim(Vector3(1.2, 0.42, 0.03), Vector3(s * (KIT.DOOR + 1.05 + k * 1.42), 0.36, 0.155), paint.lightened(0.08))
		f.block(Vector3(span, 0.07, 0.5), Vector3(mid, 0.73, 0.05), KIT.TIMBER, OAK, true, 0.0, 0)
		f.bulk(Vector3(span, KIT.HEAD - 0.7, 0.06), Vector3(mid, (KIT.HEAD + 0.75) * 0.5, 0))
		var inner := KIT.DOOR + 0.24
		var wide := 7.7 - inner
		f.pane(Vector3(wide, KIT.HEAD - 0.76, 0.0), Vector3(s * (inner + wide * 0.5), (KIT.HEAD + 0.76) * 0.5, 0))
		# Three tall lights, the top of each in small panes.
		for k in 4:
			f.trim(Vector3(0.11, KIT.HEAD - 0.7, 0.18), Vector3(s * (inner + wide * k / 3.0), (KIT.HEAD + 0.76) * 0.5, 0), paint)
		for k in 9:
			if k % 3:
				f.trim(Vector3(0.035, 0.85, 0.07), Vector3(s * (inner + wide * k / 9.0), 3.48, 0), paint)
		for y: float in [3.05, 3.48]:
			f.trim(Vector3(wide, 0.05 if y < 3.2 else 0.035, 0.08), Vector3(s * (inner + wide * 0.5), y, 0), paint)
		# Over the glass, painted boards.
		f.block(Vector3(span, 6.0 - KIT.HEAD, 0.26), Vector3(mid, (6.0 + KIT.HEAD) * 0.5, -0.02), KIT.PAINT, paint)
		for k in 4:
			f.trim(Vector3(1.25, 0.7, 0.03), Vector3(s * (KIT.DOOR + 1.05 + k * 1.42), 5.35, 0.115), paint.lightened(0.06))
		_awning(f, mid, span - 0.5)
		f.strip(Vector3(mid - 2.6, KIT.HEAD + 0.02, 0.45), Vector3(mid + 2.6, KIT.HEAD + 0.02, 0.45), 4.0, 2.6, 0.03)
		# The door's posts, a carriage lamp on each.
		f.block(Vector3(0.36, 6.0, 0.5), Vector3(s * (KIT.DOOR + 0.06), 3.0, 0.02), KIT.PAINT, paint)
		f.trim(Vector3(0.42, 0.16, 0.56), Vector3(s * (KIT.DOOR + 0.06), 4.0, 0.02), CREAM)
		f.trim(Vector3(0.05, 0.05, 0.2), Vector3(s * (KIT.DOOR + 0.06), 2.95, 0.36), KIT.BRONZE)
		f.turned([Vector2(0.05, 0.0), Vector2(0.11, 0.12), Vector2(0.11, 0.26), Vector2(0.03, 0.36)], Vector3(s * (KIT.DOOR + 0.06), 2.56, 0.46),
				KIT.PAINT, Color(f.light, 0.0), 12, 1.5)
		f.strips.append([Vector3(s * (KIT.DOOR + 0.06), 2.5, 0.75), Vector3(s * (KIT.DOOR + 0.06), 2.9, 0.75), 2.4, 1.0])
	f.block(Vector3(KIT.DOOR * 2.0, 6.0 - KIT.HEAD, 0.26), Vector3(0, (6.0 + KIT.HEAD) * 0.5, -0.02), KIT.PAINT, paint)
	f.trim(Vector3(KIT.DOOR * 2.0 - 0.5, 1.0, 0.03), Vector3(0, 5.1, 0.115), CREAM)
	# A chair in lines of light over the door, the shop's sign.
	for bar: Array in [[Vector3(-0.3, 4.75, 0.15), Vector3(-0.3, 5.5, 0.15)], [Vector3(-0.3, 5.05, 0.15), Vector3(0.3, 5.05, 0.15)],
			[Vector3(0.3, 4.75, 0.15), Vector3(0.3, 5.05, 0.15)], [Vector3(-0.3, 5.45, 0.15), Vector3(-0.36, 5.5, 0.15)]]:
		f.bar(bar[0], bar[1], 0.028, accent.lightened(0.1), 6, 1.7)
	KIT.board(f, accent, paint, CREAM)


## Striped cloth on a slope out over the street, a scalloped edge hanging
## from it.
static func _awning(f: KIT.Fit, x: float, wide: float) -> void:
	var many := int(wide / 0.36)
	var step := wide / many
	for k in many:
		var color := CREAM if k % 2 else RUST
		var a := Vector3(x - wide * 0.5 + step * k, 4.85, 0.13)
		var out := Vector3(0, -0.62, 1.05)
		var n := Vector3(0, 1.05, 0.62).normalized()
		f.quad(a, Vector3(step, 0, 0), out, n, KIT.CLOTH, color, 0.0, Vector2.ZERO, true)
		f.quad(a - Vector3(0, 0.012, 0), Vector3(step, 0, 0), out, -n, KIT.CLOTH, color.darkened(0.25), 0.0, Vector2.ZERO, true)
		var foot := a + out
		for side: float in [-1.0, 1.0]:
			f.quad(foot + Vector3(0, -0.14, side * 0.004), Vector3(step, 0, 0), Vector3(0, 0.14, 0), Vector3(0, 0, side), KIT.CLOTH, color, 0.0, Vector2.ZERO, true)
			f.quad(foot + Vector3(step * 0.2, -0.2, side * 0.004), Vector3(step * 0.6, 0, 0), Vector3(0, 0.06, 0), Vector3(0, 0, side), KIT.CLOTH, color, 0.0, Vector2.ZERO, true)
	f.bulk(Vector3(wide, 0.1, 1.2), Vector3(x, 4.6, 0.62))
	for s: float in [-1.0, 1.0]:
		f.bar(Vector3(x + s * wide * 0.5, 4.24, 1.16), Vector3(x + s * wide * 0.5, 4.24, 0.12), 0.016, KIT.GRAPHITE, 5)


## A rug with a border and bands.
static func _rug(f: KIT.Fit, at: Vector3, size: Vector2, main: Color, edge: Color, band: Color) -> void:
	f.trim(Vector3(size.x, 0.02, size.y), at + Vector3(0, 0.055, 0), edge, 0.0, Basis.IDENTITY, KIT.CLOTH)
	f.trim(Vector3(size.x - 0.24, 0.022, size.y - 0.24), at + Vector3(0, 0.056, 0), main, 0.0, Basis.IDENTITY, KIT.CLOTH)
	for k in 5:
		f.trim(Vector3(0.07, 0.024, size.y - 0.44), at + Vector3((k - 2) * size.x * 0.17, 0.057, 0), band if k % 2 else edge, 0.0, Basis.IDENTITY, KIT.CLOTH)


## A sofa `wide` across: a timber base on legs, seat and back cushions and
## arms. Its back is to -Z before `yaw`.
static func _sofa(f: KIT.Fit, at: Vector3, wide: float, yaw: float, color: Color, cushions: Array) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var seats := maxi(1, int(round((wide - 0.4) / 0.75)))
	f.trim(Vector3(wide - 0.1, 0.08, 0.84), at + Vector3(0, 0.2, 0), TEAK, 0.0, turn, KIT.TIMBER)
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.34, 0.34]:
			var foot := at + turn * Vector3(x * (wide * 0.5 - 0.14), 0.05, z)
			f.bar(foot, foot + Vector3(0, 0.14, 0), 0.022, TEAK, 6)
		f.pad(Vector3(0.2, 0.42, 0.92), at + turn * Vector3(x * (wide * 0.5 - 0.1), 0.42, 0), 0.07, KIT.CLOTH, color, false, turn)
	f.pad(Vector3(wide - 0.06, 0.62, 0.22), at + turn * Vector3(0, 0.54, -0.36), 0.08, KIT.CLOTH, color, false, turn)
	var each := (wide - 0.42) / seats
	for k in seats:
		var x := (k - (seats - 1) * 0.5) * each
		f.pad(Vector3(each - 0.015, 0.2, 0.7), at + turn * Vector3(x, 0.36, 0.08), 0.07, KIT.CLOTH, color.lightened(0.05), false, turn)
		f.pad(Vector3(each - 0.03, 0.4, 0.18), at + turn * Vector3(x, 0.66, -0.2), 0.08, KIT.CLOTH, color.lightened(0.05), false,
				turn * Basis(Vector3.RIGHT, -0.16))
	for k in cushions.size():
		var x := (-1.0 if k % 2 == 0 else 1.0) * (wide * 0.5 - 0.42 - 0.16 * (k / 2))
		f.pad(Vector3(0.42, 0.4, 0.14), at + turn * Vector3(x, 0.64, 0.0), 0.069, KIT.CLOTH, cushions[k], false,
				turn * Basis(Vector3.UP, 0.3 if k % 2 == 0 else -0.3) * Basis(Vector3.RIGHT, -0.3))
	f.solids.append([Vector3(wide, 0.5, 0.92), at + Vector3(0, 0.25, 0), turn])
	f.solids.append([Vector3(wide, 0.86, 0.24), at + turn * Vector3(0, 0.43, -0.34), turn])


## A lamp on a stalk, its shade lit.
static func _lamp(f: KIT.Fit, at: Vector3, high: float, shade: Color, wide := 0.24) -> void:
	f.turned([Vector2(0.15, 0.0), Vector2(0.15, 0.025), Vector2(0.02, 0.04)], at, KIT.BRUSHED, KIT.BRONZE, 14)
	f.bar(at + Vector3(0, 0.03, 0), at + Vector3(0, high, 0), 0.012, KIT.BRONZE, 6)
	f.turned([Vector2(wide, high - 0.12), Vector2(wide * 0.68, high + 0.2)], at, KIT.CLOTH, shade, 18, 0.9)
	f.turned([Vector2(wide * 0.67, high + 0.2), Vector2(wide * 0.99, high - 0.12)], at, KIT.CLOTH, Color(f.light, 0.0), 18, 1.4)


## A shade hung from the ceiling on its flex.
static func _pendant(f: KIT.Fit, at: Vector3, wide: float, color: Color) -> void:
	f.bar(at + Vector3(0, wide * 0.7, 0), Vector3(at.x, 5.7, at.z), 0.008, KIT.CHARCOAL, 5)
	f.turned([Vector2(wide, 0.0), Vector2(wide * 0.92, wide * 0.32), Vector2(wide * 0.55, wide * 0.6), Vector2(0.04, wide * 0.72)], at, KIT.PAINT, color, 20)
	f.turned([Vector2(0.03, wide * 0.6), Vector2(wide * 0.52, wide * 0.55), Vector2(wide * 0.97, 0.01)], at, KIT.PAINT, Color(f.light, 0.0), 20, 0.8)
	f.turned([Vector2(0.0, -0.02), Vector2(0.06, 0.02), Vector2(0.06, 0.08), Vector2(0.0, 0.12)], at, KIT.PAINT, Color(f.light, 0.0), 10, 2.6)


static func _vase(f: KIT.Fit, at: Vector3, size: float, color: Color, tall := 1.0) -> void:
	f.turned([Vector2(0.06 * size, 0.0), Vector2(0.115 * size, 0.09 * size * tall), Vector2(0.11 * size, 0.17 * size * tall),
			Vector2(0.045 * size, 0.27 * size * tall), Vector2(0.06 * size, 0.31 * size * tall), Vector2(0.04 * size, 0.305 * size * tall)],
			at, KIT.PAINT, color, 14)


static func _swatches(f: KIT.Fit, at: Vector3) -> void:
	var cloth: Array[Color] = [RUST, OCHRE, SAGE, NAVY, LINEN]
	for k in 5:
		f.trim(Vector3(0.2, 0.01, 0.28), at + Vector3(k * 0.07 - 0.14, 0.006 + k * 0.008, 0), cloth[k], 0.0, Basis(Vector3.UP, 0.5 - k * 0.22), KIT.CLOTH)


static func _table(f: KIT.Fit, at: Vector3, size: Vector3, color: Color) -> void:
	f.block(Vector3(size.x, 0.05, size.z), at + Vector3(0, size.y - 0.025, 0), KIT.TIMBER, color, false, 0.0, 0)
	f.trim(Vector3(size.x - 0.2, 0.07, size.z - 0.2), at + Vector3(0, size.y - 0.085, 0), color.darkened(0.2), 0.0, Basis.IDENTITY, KIT.TIMBER)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var top := at + Vector3(x * (size.x * 0.5 - 0.14), size.y - 0.06, z * (size.z * 0.5 - 0.12))
			f.bar(top, Vector3(top.x + x * 0.07, at.y + 0.045, top.z + z * 0.05), 0.026, color.darkened(0.1), 7)
	f.bulk(size, at + Vector3(0, size.y * 0.5, 0))


static func _chair(f: KIT.Fit, at: Vector3, yaw: float, seat: Color) -> void:
	var turn := Basis(Vector3.UP, yaw)
	f.pad(Vector3(0.44, 0.07, 0.44), at + Vector3(0, 0.47, 0), 0.03, KIT.CLOTH, seat, false, turn)
	for x: float in [-0.18, 0.18]:
		f.bar(at + turn * Vector3(x, 0.45, 0.18), at + turn * Vector3(x * 1.15, 0.045, 0.21), 0.017, OAK, 6)
		f.bar(at + turn * Vector3(x, 0.92, -0.22), at + turn * Vector3(x * 1.15, 0.045, -0.2), 0.017, OAK, 6)
	for y: float in [0.68, 0.86]:
		f.trim(Vector3(0.4, 0.09, 0.025), at + turn * Vector3(0, y, -0.215), OAK, 0.0, turn, KIT.TIMBER)
	f.solids.append([Vector3(0.44, 0.9, 0.46), at + Vector3(0, 0.45, 0), turn])


## The left window: a sitting room, seen from the street over a low table.
static func _sitting_room(f: KIT.Fit) -> void:
	_rug(f, Vector3(-5.0, 0, -1.75), Vector2(4.0, 2.3), RUST.darkened(0.1), LINEN.darkened(0.15), OCHRE)
	_sofa(f, Vector3(-5.0, 0, -2.6), 2.5, 0.0, SAGE, [OCHRE, RUST, LINEN])
	_table(f, Vector3(-5.0, 0, -1.35), Vector3(1.2, 0.4, 0.6), TEAK)
	_vase(f, Vector3(-5.25, 0.4, -1.35), 0.7, NAVY)
	f.trim(Vector3(0.3, 0.05, 0.22), Vector3(-4.7, 0.425, -1.3), LINEN, 0.0, Basis(Vector3.UP, 0.3))
	f.trim(Vector3(0.26, 0.04, 0.2), Vector3(-4.7, 0.47, -1.3), RUST, 0.0, Basis(Vector3.UP, 0.1))
	_lamp(f, Vector3(-6.85, 0.045, -2.7), 1.6, CREAM, 0.28)
	f.strips.append([Vector3(-6.85, 1.5, -2.5), Vector3(-6.85, 1.8, -2.5), 3.4, 2.6])
	f.piece("lounge_den_plant", Vector3(-3.15, 0.045, -2.85), 0.4, Vector3(0.5, 0.6, 0.5), true)
	_pendant(f, Vector3(-5.0, 3.1, -1.7), 0.42, OCHRE)
	f.strips.append([Vector3(-5.5, 3.0, -1.7), Vector3(-4.5, 3.0, -1.7), 5.5, 5.0])


## The right window: a made bed under a tall headboard.
static func _bedroom(f: KIT.Fit) -> void:
	_rug(f, Vector3(4.9, 0, -1.9), Vector2(3.6, 2.6), LINEN.darkened(0.2), NAVY, SAGE)
	var at := Vector3(4.9, 0, -2.0)
	f.block(Vector3(1.8, 0.2, 2.1), at + Vector3(0, 0.28, 0), KIT.TIMBER, OAK, false, 0.0, 0)
	for x: float in [-0.8, 0.8]:
		for z: float in [-0.95, 0.95]:
			f.bar(at + Vector3(x, 0.045, z), at + Vector3(x, 0.2, z), 0.03, OAK, 7)
	f.block(Vector3(2.0, 1.25, 0.09), at + Vector3(0, 0.72, -1.08), KIT.TIMBER, OAK, false, 0.0, 0)
	f.pad(Vector3(1.7, 0.24, 2.0), at + Vector3(0, 0.49, 0), 0.08, KIT.CLOTH, LINEN)
	f.pad(Vector3(1.82, 0.12, 1.35), at + Vector3(0, 0.6, 0.36), 0.055, KIT.CLOTH, NAVY)
	f.pad(Vector3(1.84, 0.1, 0.34), at + Vector3(0, 0.64, -0.24), 0.045, KIT.CLOTH, LINEN.lightened(0.15))
	f.pad(Vector3(1.86, 0.08, 0.5), at + Vector3(0, 0.66, 0.66), 0.038, KIT.CLOTH, OCHRE)
	for s: float in [-1.0, 1.0]:
		f.pad(Vector3(0.66, 0.2, 0.42), at + Vector3(s * 0.42, 0.74, -0.74), 0.095, KIT.CLOTH, LINEN.lightened(0.2), false, Basis(Vector3.RIGHT, 0.45))
	f.bulk(Vector3(1.9, 0.7, 2.2), at + Vector3(0, 0.35, 0))
	f.bulk(Vector3(2.0, 1.35, 0.12), at + Vector3(0, 0.68, -1.08))
	for s: float in [-1.0, 1.0]:
		var stand := at + Vector3(s * 1.32, 0, -0.85)
		f.block(Vector3(0.48, 0.34, 0.4), stand + Vector3(0, 0.36, 0), KIT.TIMBER, TEAK, true, 0.0, 0)
		f.trim(Vector3(0.12, 0.02, 0.02), stand + Vector3(0, 0.38, 0.21), KIT.BRONZE)
		for x: float in [-0.18, 0.18]:
			f.bar(stand + Vector3(x, 0.045, 0), stand + Vector3(x, 0.2, 0), 0.018, TEAK, 6)
		_lamp(f, stand + Vector3(0, 0.53, 0), 0.32, CREAM, 0.16)
		f.strips.append([stand + Vector3(0, 0.9, 0.1), stand + Vector3(0, 1.1, 0.1), 2.4, 1.8])


## The left of the floor: a table laid for four under a long lamp.
static func _dining(f: KIT.Fit) -> void:
	var at := Vector3(-5.0, 0, -6.3)
	_rug(f, at, Vector2(3.4, 2.6), NAVY.lightened(0.08), LINEN.darkened(0.25), SAGE)
	_table(f, at, Vector3(2.0, 0.76, 0.95), OAK)
	for x: float in [-0.5, 0.5]:
		_chair(f, at + Vector3(x, 0, -0.78), 0.0, RUST)
		_chair(f, at + Vector3(x, 0, 0.78), PI, RUST)
		for z: float in [-0.27, 0.27]:
			f.turned([Vector2(0.07, 0.0), Vector2(0.13, 0.02), Vector2(0.12, 0.018), Vector2(0.0, 0.01)], at + Vector3(x, 0.76, z), KIT.PAINT, LINEN.lightened(0.2), 16)
	f.turned([Vector2(0.07, 0.0), Vector2(0.18, 0.09), Vector2(0.17, 0.09), Vector2(0.0, 0.03)], at + Vector3(0, 0.76, 0), KIT.PAINT, OCHRE, 16)
	for x: float in [-0.6, 0.0, 0.6]:
		_pendant(f, at + Vector3(x, 1.95, 0), 0.2, [RUST, CREAM, SAGE][int((x + 0.6) / 0.55)])
	f.strips.append([at + Vector3(-0.8, 1.9, 0), at + Vector3(0.8, 1.9, 0), 5.0, 5.0])
	# On the wall: prints in frames, and a dresser under them.
	var x := -KIT.HALF
	f.block(Vector3(0.5, 0.85, 2.4), Vector3(x + 0.29, 0.5, -9.2), KIT.TIMBER, TEAK, true, 0.0, 2)
	for k in 3:
		f.trim(Vector3(0.02, 0.6, 0.74), Vector3(x + 0.55, 0.52, -10.0 + k * 0.8), TEAK.lightened(0.08), 0.0, Basis.IDENTITY, KIT.TIMBER)
		f.trim(Vector3(0.03, 0.12, 0.02), Vector3(x + 0.57, 0.6, -9.72 + k * 0.8), KIT.BRONZE)
		_vase(f, Vector3(x + 0.3, 0.93, -9.9 + k * 0.6), 0.8 + 0.3 * (k % 2), [LINEN, SAGE, RUST][k], 1.2)
	_prints(f, x + 0.06, 1.0, -5.4)


## Framed prints on a side wall: plain shapes in the shop's colours.
static func _prints(f: KIT.Fit, x: float, face: float, z: float) -> void:
	for p: Array in [[0.0, 2.55, 0.9, 1.2, OCHRE, RUST], [1.15, 2.85, 0.7, 0.7, LINEN, NAVY], [1.15, 2.05, 0.7, 0.6, SAGE, LINEN],
			[-1.1, 2.7, 0.75, 0.95, LINEN, RUST], [-1.1, 1.95, 0.75, 0.35, RUST, OCHRE]]:
		var at := Vector3(x, p[1], z + p[0])
		f.trim(Vector3(0.05, p[3], p[2]), at, TEAK, 0.0, Basis.IDENTITY, KIT.TIMBER)
		f.trim(Vector3(0.055, p[3] - 0.08, p[2] - 0.08), at, KIT.CARD)
		f.trim(Vector3(0.06, p[3] - 0.24, p[2] - 0.24), at, p[4])
		f.trim(Vector3(0.065, (p[3] - 0.24) * 0.45, (p[2] - 0.24) * 0.6), at + Vector3(0, -(p[3] - 0.24) * 0.27, 0.0), p[5])


## The right of the floor: an armchair to read in, by a wall of shelves.
static func _reading(f: KIT.Fit) -> void:
	var x := KIT.HALF
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# Shelves the length of the wall, books and pots along them.
	f.bulk(Vector3(0.42, 3.6, 5.0), Vector3(x - 0.21, 1.84, -7.0))
	f.trim(Vector3(0.03, 3.6, 5.0), Vector3(x - 0.04, 1.84, -7.0), BLUE.lightened(0.12))
	for k in 5:
		f.trim(Vector3(0.4, 3.6, 0.05), Vector3(x - 0.22, 1.84, -9.48 + k * 1.24), OAK, 0.0, Basis.IDENTITY, KIT.TIMBER)
	var cloth: Array[Color] = [RUST, NAVY, SAGE, OCHRE, LINEN, TEAK, BLUE.lightened(0.2)]
	for row in 7:
		var y := 0.08 + row * 0.58
		f.trim(Vector3(0.4, 0.045, 5.0), Vector3(x - 0.22, y, -7.0), OAK, 0.0, Basis.IDENTITY, KIT.TIMBER)
		if row == 6:
			continue
		for bay in 4:
			var z0 := -9.42 + bay * 1.24
			match (row * 3 + bay * 2) % 5:
				0, 1, 3:
					var z := z0
					var end := z0 + (1.1 if (row + bay) % 2 else 0.7)
					while z < end:
						var thick := rng.randf_range(0.03, 0.065)
						var tall := rng.randf_range(0.26, 0.42)
						f.trim(Vector3(0.24, tall, thick - 0.004), Vector3(x - 0.26, y + 0.022 + tall * 0.5, z + thick * 0.5), cloth[rng.randi() % 7].darkened(rng.randf() * 0.2))
						z += thick
					if end < z0 + 1.0:
						_vase(f, Vector3(x - 0.24, y + 0.022, z0 + 0.93), 0.9, cloth[rng.randi() % 5])
				2:
					for k in 3:
						_vase(f, Vector3(x - 0.24, y + 0.022, z0 + 0.22 + k * 0.36), rng.randf_range(0.7, 1.1), cloth[rng.randi() % 5], rng.randf_range(0.8, 1.3))
				_:
					for k in 2:
						for j in 2 + k:
							f.pad(Vector3(0.3, 0.1, 0.44), Vector3(x - 0.24, y + 0.075 + j * 0.1, z0 + 0.3 + k * 0.54), 0.045, KIT.CLOTH, cloth[(row + k + j) % 5])
	f.strip(Vector3(x - 0.62, 3.75, -9.3), Vector3(x - 0.62, 3.75, -4.7), 4.2, 4.0, 0.04)
	var at := Vector3(5.0, 0, -5.2)
	_rug(f, at + Vector3(-0.1, 0, 0.1), Vector2(2.0, 1.9), OCHRE.darkened(0.1), RUST, LINEN)
	_sofa(f, at, 1.1, -0.7, RUST, [LINEN])
	_lamp(f, at + Vector3(0.95, 0.045, -0.35), 1.55, OCHRE.lightened(0.2), 0.24)
	f.strips.append([at + Vector3(0.9, 1.5, -0.2), at + Vector3(0.9, 1.8, -0.2), 3.2, 2.4])
	f.turned([Vector2(0.2, 0.045), Vector2(0.05, 0.08), Vector2(0.04, 0.45), Vector2(0.24, 0.47), Vector2(0.24, 0.5), Vector2(0.0, 0.5)],
			at + Vector3(-0.85, 0, 0.35), KIT.TIMBER, OAK, 18)
	f.bulk(Vector3(0.4, 0.5, 0.4), at + Vector3(-0.85, 0.25, 0.35))


## Behind the counter: a panelled wall of clocks, lamps and prints over a
## long sideboard, rolled rugs at one end.
static func _back_wall(f: KIT.Fit, accent: Color) -> void:
	var z := KIT.BACK
	f.block(Vector3(9.4, 2.9, 0.06), Vector3(0, 2.5, z + 0.06), KIT.SLATS, OAK, false, 0.0, 1)
	f.block(Vector3(8.6, 0.8, 0.56), Vector3(0, 0.55, z + 0.34), KIT.TIMBER, TEAK, true, 0.0, 0)
	for k in 7:
		f.trim(Vector3(1.1, 0.6, 0.02), Vector3(-3.66 + k * 1.22, 0.55, z + 0.63), TEAK.lightened(0.07), 0.0, Basis.IDENTITY, KIT.TIMBER)
		f.trim(Vector3(0.16, 0.02, 0.03), Vector3(-3.66 + k * 1.22, 0.76, z + 0.65), KIT.BRONZE)
	for y: float in [1.95, 2.75]:
		f.trim(Vector3(9.0, 0.05, 0.34), Vector3(0, y, z + 0.26), TEAK, 0.0, Basis.IDENTITY, KIT.TIMBER)
	var tones: Array[Color] = [RUST, LINEN, SAGE, NAVY, OCHRE]
	for k in 13:
		var x := -4.2 + k * 0.7
		_vase(f, Vector3(x, 1.975, z + 0.27), 0.9 + 0.35 * ((k * 5) % 3) * 0.5, tones[(k * 2) % 5], 0.9 + 0.3 * (k % 2))
	for k in 5:
		_lamp(f, Vector3(-3.8 + k * 1.9, 0.95, z + 0.34), 0.5, tones[(k * 3 + 1) % 5].lightened(0.15), 0.19)
	# Clocks along the top.
	for k in 5:
		var at := Vector3(-3.6 + k * 1.8, 3.3, z + 0.14)
		var wide := 0.3 + 0.08 * (k % 2)
		for ring: Array in [[wide, TEAK, 0.05], [wide * 0.88, KIT.CARD, 0.06]]:
			f.bar(at, at + Vector3(0, 0, ring[2]), ring[0], ring[1], 22)
		f.trim(Vector3(0.02, wide * 0.6, 0.01), at + Vector3(0, wide * 0.27, 0.068), KIT.CHARCOAL)
		f.trim(Vector3(wide * 0.45, 0.025, 0.01), at + Vector3(wide * 0.2, 0, 0.068), KIT.CHARCOAL)
	f.strip(Vector3(-4.4, 3.95, z + 0.5), Vector3(4.4, 3.95, z + 0.5), 4.6, 6.0, 0.04)
	f.trim(Vector3(9.0, 0.03, 0.02), Vector3(0, 0.97, z + 0.63), accent, 0.9)
	for k in 7:
		var at := Vector3(5.35 + 0.3 * (k % 4), 0.045, z + 0.4 + 0.3 * (k / 4))
		f.bar(at, at + Vector3(0.03 * (k % 3), 1.5 + 0.14 * (k % 3), -0.05), 0.12, tones[k % 5], 12)
	f.bulk(Vector3(1.4, 1.5, 0.8), Vector3(5.8, 0.75, z + 0.5))
