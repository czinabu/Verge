extends RefCounted
## The Garage's fit-out (`worlds/plaza/shop_kit.gd`): a working bay open to
## the street under a rolled shutter. A bike on a turntable by the door,
## another up on the lift, the tool wall and an engine on its stand to the
## right, parts in bins behind the counter, a hoist on a yellow beam over
## it all.

const KIT := preload("res://worlds/plaza/shop_kit.gd")
const CONCRETE := Color(0.50, 0.505, 0.51, 0.0)
const SHEET := Color(0.27, 0.31, 0.34, 0.35)
const YELLOW := Color(0.86, 0.60, 0.10, 0.0)
const BLACK := Color(0.09, 0.09, 0.095, 0.0)
const RED := Color(0.55, 0.13, 0.09, 0.1)
const TYRE := Color(0.07, 0.07, 0.075, 0.0)
const BAY := 6.0


static func build(f: KIT.Fit, accent: Color) -> void:
	f.light = Color(0.93, 0.97, 1.0)
	_room(f, accent)
	_front(f, accent)
	_bays(f, accent)
	_left_wall(f, accent)
	_right_wall(f, accent)
	_parts(f, accent)
	KIT.counter(f, accent, [KIT.RIBBED, SHEET], [KIT.BRUSHED, KIT.STEEL], Vector3(4.4, 0, -7.6), 3.6)
	f.lamps.append([Vector3(-3.2, 4.2, -4.6), 10.0, 9.0])
	f.lamps.append([Vector3(4.2, 3.8, -7.0), 9.0, 8.5])


## Chevrons in black on a yellow band `wide` long, along x.
static func _hazard(f: KIT.Fit, at: Vector3, wide: float, high: float, front: float) -> void:
	f.trim(Vector3(wide, high, 0.02), at, YELLOW)
	var step := high * 1.5
	for k in int(wide / step):
		var x := at.x - wide * 0.5 + step * (k + 0.5)
		# A leaning stripe, flat on the band.
		var o := Vector3(x - step * 0.25, at.y - high * 0.5, at.z + front * 0.012)
		f.quad(o, Vector3(step * 0.45, 0, 0), Vector3(high * 0.5, high, 0), Vector3(0, 0, front), KIT.PAINT, BLACK, 0.0, Vector2.ZERO, true)


static func _room(f: KIT.Fit, accent: Color) -> void:
	KIT.shell(f, [KIT.PANEL, CONCRETE], [KIT.RIBBED, SHEET], [KIT.PAINT, KIT.CHARCOAL.darkened(0.3)])
	# A painted dado, scuffed panels to the height of a fender.
	for s: float in [-1.0, 1.0]:
		f.trim(Vector3(0.05, 1.1, 10.5), Vector3(s * 7.7, 0.58, -5.4), CONCRETE.darkened(0.1), 0.0, Basis.IDENTITY, KIT.PANEL)
		f.trim(Vector3(0.06, 0.07, 10.5), Vector3(s * 7.7, 1.15, -5.4), YELLOW)
	f.trim(Vector3(15.3, 1.1, 0.05), Vector3(0, 0.58, KIT.BACK + 0.04), CONCRETE.darkened(0.1), 0.0, Basis.IDENTITY, KIT.PANEL)
	# Steel trusses and the crane beam down the middle with its hoist.
	for z: float in [-1.6, -4.6, -7.6]:
		for y: float in [5.2, 5.72]:
			f.block(Vector3(KIT.HALF * 2.0, 0.09, 0.12), Vector3(0, y, z), KIT.PAINT, KIT.GRAPHITE, y < 5.5)
		for k in 14:
			var x := -7.2 + k * 1.1
			f.bar(Vector3(x, 5.22, z), Vector3(x + (0.55 if k % 2 else -0.55), 5.7, z), 0.022, KIT.GRAPHITE, 5)
	f.block(Vector3(0.26, 0.05, 9.6), Vector3(-0.4, 5.13, -5.2), KIT.PAINT, YELLOW)
	f.block(Vector3(0.07, 0.24, 9.6), Vector3(-0.4, 5.0, -5.2), KIT.PAINT, YELLOW)
	f.block(Vector3(0.26, 0.05, 9.6), Vector3(-0.4, 4.87, -5.2), KIT.PAINT, YELLOW)
	f.block(Vector3(0.4, 0.36, 0.6), Vector3(-0.4, 4.62, -5.6), KIT.PAINT, YELLOW.darkened(0.1))
	f.trim(Vector3(0.42, 0.1, 0.3), Vector3(-0.4, 4.6, -5.6), BLACK)
	for x: float in [-0.46, -0.34]:
		f.bar(Vector3(x, 4.45, -5.6), Vector3(x, 3.35, -5.6), 0.012, KIT.STEEL, 5)
	f.block(Vector3(0.22, 0.2, 0.12), Vector3(-0.4, 3.27, -5.6), KIT.PAINT, YELLOW)
	f.bar(Vector3(-0.4, 3.18, -5.6), Vector3(-0.4, 3.04, -5.6), 0.022, KIT.STEEL, 6)
	f.bar(Vector3(-0.48, 3.0, -5.6), Vector3(-0.34, 3.04, -5.6), 0.022, KIT.STEEL, 6)
	# Tubes in pairs over each bay, cold and even.
	for x: float in [-5.0, -2.2, 2.6, 5.4]:
		f.trim(Vector3(0.3, 0.07, 6.6), Vector3(x, 4.86, -5.0), KIT.CHARCOAL)
		f.strip(Vector3(x, 4.79, -8.2), Vector3(x, 4.79, -1.8), 8.5, 7.0, 0.06)
		for z: float in [-7.6, -4.6]:
			f.bar(Vector3(x, 4.88, z), Vector3(x, 5.18, z), 0.012, KIT.STEEL, 5)


## A wide bay between two ribbed piers, its shutter rolled up on a drum
## over it behind a hazard band.
static func _front(f: KIT.Fit, accent: Color) -> void:
	for s: float in [-1.0, 1.0]:
		f.block(Vector3(8.0 - BAY, 6.0, 0.5), Vector3(s * (BAY + 1.0), 3.0, 0), KIT.RIBBED, SHEET, true, 0.0, 1)
		f.block(Vector3(8.0 - BAY, 0.5, 0.6), Vector3(s * (BAY + 1.0), 0.25, 0), KIT.STONE, CONCRETE)
		f.block(Vector3(0.24, 4.7, 0.66), Vector3(s * (BAY - 0.02), 2.35, 0), KIT.BRUSHED, KIT.GRAPHITE, true, 0.0, 1)
		# A striped guard at the foot of each jamb.
		for k in 5:
			f.trim(Vector3(0.27, 0.11, 0.69), Vector3(s * (BAY - 0.02), 0.12 + k * 0.22, 0), YELLOW)
			f.trim(Vector3(0.27, 0.11, 0.69), Vector3(s * (BAY - 0.02), 0.23 + k * 0.22, 0), BLACK)
		# A caged lamp on the pier, a poster frame under it.
		f.block(Vector3(0.3, 0.12, 0.3), Vector3(s * 7.0, 3.5, 0.4), KIT.PAINT, KIT.GRAPHITE, false)
		f.trim(Vector3(0.16, 0.24, 0.16), Vector3(s * 7.0, 3.32, 0.42), Color(1.0, 0.75, 0.35), 1.6)
		f.strips.append([Vector3(s * 6.8, 3.25, 0.7), Vector3(s * 7.2, 3.25, 0.7), 3.4, 1.8])
		f.trim(Vector3(1.0, 1.4, 0.04), Vector3(s * 7.0, 1.9, 0.27), KIT.GRAPHITE)
		f.trim(Vector3(0.9, 1.3, 0.05), Vector3(s * 7.0, 1.9, 0.27), accent.darkened(0.35))
		var hub := Vector3(s * 7.0, 2.05, 0.29)
		for ring: Array in [[0.33, BLACK, 0.012], [0.24, accent.darkened(0.35), 0.016], [0.07, BLACK, 0.02]]:
			f.bar(hub, hub + Vector3(0, 0, ring[2]), ring[0], ring[1], 24)
		for k in 3:
			f.trim(Vector3(0.5, 0.03, 0.01), hub + Vector3(0, 0, 0.02), BLACK, 0.0, Basis(Vector3.BACK, PI * k / 3.0))
		f.trim(Vector3(0.7, 0.05, 0.01), Vector3(s * 7.0, 1.5, 0.295), BLACK)
	# The rolled shutter: its drum, its last slats and bottom rail.
	f.block(Vector3(BAY * 2.0, 0.7, 0.44), Vector3(0, 5.65, 0), KIT.RIBBED, SHEET, true, 0.0, 1)
	f.bar(Vector3(-BAY + 0.1, 5.05, -0.32), Vector3(BAY - 0.1, 5.05, -0.32), 0.3, KIT.GRAPHITE, 16)
	f.bulk(Vector3(BAY * 2.0, 1.0, 0.5), Vector3(0, 5.2, -0.2))
	for k in 5:
		f.trim(Vector3(BAY * 2.0 - 0.2, 0.1, 0.06), Vector3(0, 5.16 - k * 0.115, 0.02), KIT.STEEL.darkened(0.25), 0.0, Basis.IDENTITY, KIT.BRUSHED)
	f.trim(Vector3(BAY * 2.0 - 0.2, 0.09, 0.1), Vector3(0, 4.58, 0.02), BLACK)
	_hazard(f, Vector3(0, 5.5, 0.235), BAY * 2.0, 0.34, 1.0)
	f.trim(Vector3(BAY * 2.0, 0.05, 0.02), Vector3(0, 5.27, 0.24), accent, 1.4)
	f.strip(Vector3(-4.6, 5.0, 0.32), Vector3(4.6, 5.0, 0.32), 5.5, 2.0, 0.05)
	KIT.board(f, accent, BLACK, KIT.GRAPHITE)
	# A drain across the threshold.
	f.trim(Vector3(BAY * 2.0 - 0.3, 0.02, 0.26), Vector3(0, 0.045, -0.45), BLACK)
	for k in 46:
		f.trim(Vector3(0.05, 0.022, 0.22), Vector3(-5.75 + k * 0.255, 0.048, -0.45), KIT.STEEL)


## The two bays on the left, each with a machine in it.
static func _bays(f: KIT.Fit, accent: Color) -> void:
	for z: float in [-1.2, -5.5, -9.9]:
		f.trim(Vector3(4.6, 0.014, 0.1), Vector3(-3.6, 0.05, z), YELLOW)
	for x: float in [-5.85, -1.35]:
		f.trim(Vector3(0.1, 0.014, 8.7), Vector3(x, 0.05, -5.55), YELLOW)
	f.piece("garage_turntable", Vector3(-3.6, 0.045, -3.3))
	f.rides.append(["bike_scrapper", Vector3(-3.6, 0.13, -3.3), 2.45])
	f.piece("garage_lift", Vector3(-3.6, 0.045, -7.7), PI / 2.0, Vector3(2.8, 1.3, 3.6))
	f.rides.append(["bike_scrapper", Vector3(-3.6, 1.36, -7.7), PI / 2.0 + PI])
	# A drip tray by the lift, a stool by the engine.
	f.trim(Vector3(0.7, 0.05, 0.5), Vector3(-3.4, 0.07, -6.05), BLACK)
	_stool(f, Vector3(3.0, 0, -2.6), RED)


static func _stool(f: KIT.Fit, at: Vector3, color: Color) -> void:
	f.turned([Vector2(0.17, 0.5), Vector2(0.18, 0.56), Vector2(0.15, 0.6), Vector2(0.0, 0.6)], at, KIT.PAINT, color, 14)
	f.bar(at + Vector3(0, 0.12, 0), at + Vector3(0, 0.5, 0), 0.025, KIT.STEEL, 8)
	for k in 4:
		var dir := Vector3(cos(k * PI / 2.0 + 0.4), 0, sin(k * PI / 2.0 + 0.4))
		f.bar(at + Vector3(0, 0.13, 0), at + dir * 0.22 + Vector3(0, 0.08, 0), 0.015, KIT.STEEL, 5)
	f.bulk(Vector3(0.4, 0.6, 0.4), at + Vector3(0, 0.3, 0))


## A tyre lying flat, or standing against something.
static func _tyre(f: KIT.Fit, at: Vector3, wide: float, turn := Basis.IDENTITY) -> void:
	# Drawn as a ring of blocks round a hub, so it can stand at any angle.
	var n := 14
	for k in n:
		var spin := turn * Basis(Vector3.UP, TAU * k / n)
		f.trim(Vector3(wide * 0.3, 0.15, TAU * wide / n * 1.02), at + spin * Vector3(wide * 0.85, 0, 0), TYRE, 0.0, spin, KIT.CLOTH)
	for k in 3:
		var spoke := turn * Basis(Vector3.UP, PI * k / 3.0)
		f.trim(Vector3(wide * 1.4, 0.05, 0.05), at, KIT.STEEL, 0.0, spoke, KIT.BRUSHED)


## The left wall: drums and cans at its foot, wheels on a rail, a lit sign.
static func _left_wall(f: KIT.Fit, accent: Color) -> void:
	var x := -KIT.HALF
	for k in 4:
		var at := Vector3(x + 0.42, 0.045, -9.9 + k * 0.72)
		var paint: Color = [RED, SHEET, YELLOW, SHEET][k]
		f.turned([Vector2(0.29, 0.0), Vector2(0.29, 0.29), Vector2(0.305, 0.3), Vector2(0.29, 0.32), Vector2(0.29, 0.6),
				Vector2(0.305, 0.61), Vector2(0.29, 0.63), Vector2(0.29, 0.9), Vector2(0.27, 0.9), Vector2(0.27, 0.87), Vector2(0.0, 0.87)],
				at, KIT.PAINT, paint, 16)
		f.bulk(Vector3(0.6, 0.92, 0.6), at + Vector3(0, 0.46, 0))
	# An air tank with its motor, and the hose on its reel over it.
	var tank := Vector3(x + 0.5, 0.55, -6.1)
	f.bar(tank + Vector3(0, 0, -0.6), tank + Vector3(0, 0, 0.6), 0.27, RED, 16)
	f.trim(Vector3(0.3, 0.3, 0.4), tank + Vector3(0, 0.4, -0.2), KIT.GRAPHITE)
	f.bar(tank + Vector3(0, 0.42, 0.05), tank + Vector3(0, 0.42, 0.36), 0.13, KIT.STEEL, 12)
	for z: float in [-0.45, 0.45]:
		f.trim(Vector3(0.36, 0.3, 0.05), tank + Vector3(0, -0.36, z), BLACK)
	f.bulk(Vector3(0.6, 1.2, 1.3), Vector3(tank.x, 0.6, tank.z))
	for k in 4:
		f.bar(Vector3(x + 0.12 + k * 0.05, 2.0, -6.1), Vector3(x + 0.15 + k * 0.05, 2.0, -6.1), 0.3 - 0.01 * (k % 2), [KIT.STEEL, YELLOW, YELLOW, KIT.STEEL][k], 18)
	# Wheels on a rail.
	f.trim(Vector3(0.08, 0.08, 3.4), Vector3(x + 0.12, 2.55, -3.2), KIT.STEEL)
	for k in 4:
		_tyre(f, Vector3(x + 0.18, 2.2, -4.5 + k * 0.86), 0.36, Basis(Vector3.BACK, PI / 2.0))
	f.piece("garage_tires", Vector3(x + 0.5, 0.045, -2.4), PI / 2.0, Vector3(1.4, 0.95, 0.7))
	# The sign: a wheel and two bars in the shop's light.
	for k in 20:
		var t := TAU * k / 20.0
		f.trim(Vector3(0.04, 0.05, 0.2), Vector3(x + 0.1, 3.75 + sin(t) * 0.6, -6.6 + cos(t) * 0.6), accent, 1.7, Basis(Vector3.RIGHT, -t - PI / 2.0))
	for k in 3:
		f.trim(Vector3(0.04, 0.05, 1.8 - k * 0.4), Vector3(x + 0.1, 3.5 + k * 0.25, -4.9 - k * 0.2), accent, 1.7)
	f.strips.append([Vector3(x + 0.7, 3.6, -7.2), Vector3(x + 0.7, 3.6, -4.2), 2.6, 1.4])


## The right wall: the tool wall and the engine being rebuilt before it.
static func _right_wall(f: KIT.Fit, accent: Color) -> void:
	var x := KIT.HALF
	f.piece("garage_tool_wall", Vector3(x - 0.12, 0.045, -4.3), -PI / 2.0, Vector3(2.7, 1.0, 1.1))
	f.strip(Vector3(x - 0.75, 3.1, -5.5), Vector3(x - 0.75, 3.1, -3.1), 3.4, 3.6, 0.05)
	# The engine: a block on a stand, two banks of finned barrels.
	var at := Vector3(4.3, 0, -3.5)
	for s: float in [-1.0, 1.0]:
		f.trim(Vector3(0.08, 0.08, 1.2), at + Vector3(s * 0.4, 0.14, 0), YELLOW)
		f.trim(Vector3(0.08, 0.6, 0.08), at + Vector3(s * 0.4, 0.45, -0.3), YELLOW)
		for z: float in [-0.55, 0.55]:
			f.bar(at + Vector3(s * 0.4 - 0.03, 0.1, z), at + Vector3(s * 0.4 + 0.03, 0.1, z), 0.06, BLACK, 10)
	f.trim(Vector3(0.88, 0.08, 0.08), at + Vector3(0, 0.72, -0.3), YELLOW)
	f.pad(Vector3(0.5, 0.42, 0.72), at + Vector3(0, 0.95, 0), 0.05, KIT.BRUSHED, KIT.STEEL.darkened(0.2))
	for s: float in [-1.0, 1.0]:
		var lean := Vector3(s * 0.62, 0.78, 0).normalized()
		for k in 2:
			var foot := at + Vector3(s * 0.14, 1.1, -0.18 + k * 0.36)
			f.bar(foot, foot + lean * 0.34, 0.1, KIT.GRAPHITE, 12)
			for j in 5:
				f.bar(foot + lean * (0.05 + j * 0.055), foot + lean * (0.07 + j * 0.055), 0.145, KIT.STEEL, 12)
			f.bar(foot + lean * 0.34, foot + lean * 0.42, 0.12, RED, 12)
			f.bar(foot + lean * 0.2 + Vector3(s * 0.1, 0, 0), foot + Vector3(s * 0.5, -0.1, 0.05), 0.035, KIT.BRONZE, 8)
	f.bar(at + Vector3(0, 0.95, 0.36), at + Vector3(0, 0.95, 0.46), 0.17, KIT.STEEL, 16)
	f.bulk(Vector3(1.0, 1.5, 1.3), at + Vector3(0, 0.75, 0))
	# A rolling chest beside it, its top drawer out.
	var chest := Vector3(5.75, 0, -2.0)
	f.block(Vector3(0.9, 0.86, 0.5), chest + Vector3(0, 0.55, 0), KIT.PAINT, RED)
	for k in 5:
		f.trim(Vector3(0.84, 0.13, 0.02), chest + Vector3(0, 0.23 + k * 0.155, 0.255), RED.lightened(0.08))
		f.trim(Vector3(0.6, 0.02, 0.03), chest + Vector3(0, 0.27 + k * 0.155, 0.27), KIT.STEEL)
	f.trim(Vector3(0.92, 0.03, 0.52), chest + Vector3(0, 0.99, 0), BLACK, 0.0, Basis.IDENTITY, KIT.CLOTH)
	for k in 5:
		f.trim(Vector3(0.03, 0.015, 0.2 + 0.03 * k), chest + Vector3(-0.3 + k * 0.1, 1.01, 0), KIT.STEEL)
	f.block(Vector3(0.24, 0.2, 0.16), chest + Vector3(0.28, 1.1, 0), KIT.PAINT, YELLOW, false)
	for s: float in [-1.0, 1.0]:
		f.bar(chest + Vector3(s * 0.36, 0.07, -0.2), chest + Vector3(s * 0.36, 0.07, 0.2), 0.07, BLACK, 10)


## Behind the counter: bins of parts by colour, belts and spare panels over
## them.
static func _parts(f: KIT.Fit, accent: Color) -> void:
	var z := KIT.BACK
	f.bulk(Vector3(6.4, 3.4, 0.5), Vector3(4.4, 1.7, z + 0.27))
	for k in 5:
		f.block(Vector3(0.06, 3.4, 0.5), Vector3(1.25 + k * 1.575, 1.74, z + 0.28), KIT.PAINT, KIT.GRAPHITE, false)
	var paints: Array[Color] = [YELLOW, RED, SHEET.lightened(0.15), YELLOW, KIT.CARD.darkened(0.25)]
	for row in 7:
		var y := 0.16 + row * 0.5
		f.trim(Vector3(6.3, 0.04, 0.5), Vector3(4.4, y, z + 0.28), KIT.GRAPHITE)
		if row == 6:
			continue
		for bay in 4:
			var wide := 0.35 if (row + bay) % 3 else 0.47
			var many := int(1.48 / (wide + 0.02))
			for k in many:
				var at := Vector3(1.32 + bay * 1.575 + (wide + 0.02) * (k + 0.5), y + 0.17, z + 0.32)
				var paint := paints[(row * 2 + bay) % 5]
				f.trim(Vector3(wide, 0.28, 0.4), at, paint.darkened(0.06 * (k % 3)))
				f.trim(Vector3(wide - 0.05, 0.02, 0.36), at + Vector3(0, 0.14, 0), BLACK)
				f.trim(Vector3(wide * 0.5, 0.07, 0.01), at + Vector3(0, 0.0, 0.205), KIT.CARD, 0.1)
	f.strip(Vector3(1.5, 3.65, z + 0.75), Vector3(7.3, 3.65, z + 0.75), 4.2, 5.0, 0.05)
	# On the back wall of the lift's bay: fenders and a frame hung up.
	f.trim(Vector3(5.6, 2.2, 0.06), Vector3(-3.6, 2.9, z + 0.06), KIT.CHARCOAL, 0.0, Basis.IDENTITY, KIT.PANEL)
	for k in 4:
		var hub := Vector3(-5.55 + k * 1.3, 2.75, z + 0.2)
		var paint: Color = [RED, YELLOW, KIT.CARD, SHEET.lightened(0.2)][k]
		# A mudguard, curved over the peg it hangs on.
		for j in 9:
			var t := 0.25 + j * 0.29
			f.trim(Vector3(0.158, 0.03, 0.2), hub + Vector3(cos(t) * 0.5, sin(t) * 0.5 + 0.1, 0), paint, 0.0, Basis(Vector3.BACK, t + PI / 2.0))
		f.bar(hub + Vector3(0, 0.56, -0.12), hub + Vector3(0, 0.56, 0.14), 0.02, KIT.STEEL, 6)
		# A tank under it, its cap up.
		f.pad(Vector3(0.62, 0.26, 0.2), hub + Vector3(0, 0.02, 0), 0.09, KIT.PAINT, [SHEET.lightened(0.2), RED, YELLOW, KIT.CARD][k])
		f.bar(hub + Vector3(0.1, 0.14, 0), hub + Vector3(0.1, 0.19, 0), 0.045, KIT.STEEL, 10)
		f.trim(Vector3(0.6, 0.03, 0.01), hub + Vector3(0, 0.0, 0.102), BLACK)
		# Handlebars at the foot.
		f.bar(hub + Vector3(-0.2, -0.62, 0), hub + Vector3(0.2, -0.62, 0), 0.016, KIT.STEEL, 6)
		for e: float in [-1.0, 1.0]:
			f.bar(hub + Vector3(e * 0.2, -0.62, 0), hub + Vector3(e * 0.28, -0.4, 0.03), 0.016, KIT.STEEL, 6)
			f.bar(hub + Vector3(e * 0.28, -0.4, 0.03), hub + Vector3(e * 0.48, -0.42, 0), 0.022, BLACK, 7)
	f.strip(Vector3(-6.2, 4.1, z + 0.5), Vector3(-1.0, 4.1, z + 0.5), 3.4, 3.0, 0.05)
	# On the counter: a ledger, a socket set, an oil can.
	f.trim(Vector3(0.34, 0.03, 0.26), Vector3(3.3, 1.075, -7.5), KIT.CARD)
	f.turned([Vector2(0.07, 0.0), Vector2(0.07, 0.12), Vector2(0.015, 0.2), Vector2(0.01, 0.32)], Vector3(6.0, 1.06, -7.5), KIT.PAINT, RED, 12)
	f.trim(Vector3(0.36, 0.06, 0.24), Vector3(3.9, 1.09, -7.45), BLACK)
	for k in 6:
		f.bar(Vector3(3.76 + k * 0.056, 1.12, -7.45), Vector3(3.76 + k * 0.056, 1.15, -7.45), 0.018, KIT.STEEL, 8)
