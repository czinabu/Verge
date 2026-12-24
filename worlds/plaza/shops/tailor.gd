extends RefCounted
## The Tailor's fit-out (`worlds/plaza/shop_kit.gd`): an atelier in plum and
## brass behind arched windows. Outfits worn on dummies in both windows, a
## fitting stage before tall mirrors under a ring of light, rails of coats
## and the cutting table opposite, bolts of cloth to the ceiling behind the
## counter, with the armor paints and thruster trails sold beside them.

const KIT := preload("res://worlds/plaza/shop_kit.gd")
const PLUM := Color(0.25, 0.12, 0.20, 0.0)
const VELVET := Color(0.42, 0.10, 0.24, 0.0)
const BLUSH := Color(0.70, 0.58, 0.55, 0.0)
const IVORY := Color(0.82, 0.77, 0.70, 0.0)
const BRASS := Color(0.74, 0.56, 0.28, 0.75)
const WALNUT := Color(0.36, 0.23, 0.17, 0.0)
const GLASS := Color(0.66, 0.70, 0.74, 0.9)


static func build(f: KIT.Fit, accent: Color) -> void:
	f.light = Color(1.0, 0.86, 0.72)
	KIT.shell(f, [KIT.STONE, BLUSH], [KIT.PANEL, PLUM.lightened(0.12)], [KIT.PAINT, PLUM.darkened(0.3)])
	_trimmings(f)
	_front(f, accent)
	_windows(f, accent)
	_fitting(f)
	_rails(f)
	_cutting(f)
	_bolts(f, accent)
	KIT.counter(f, accent, [KIT.TIMBER, WALNUT], [KIT.STONE, IVORY])
	for x: float in [-2.9, 2.9]:
		f.trim(Vector3(0.05, 0.9, 0.05), Vector3(x, 0.55, -6.01), BRASS)
	f.trim(Vector3(5.8, 0.03, 0.03), Vector3(0, 0.55, -6.01), BRASS)
	# On it: a folded shirt in its box, a pincushion, a tape.
	f.trim(Vector3(0.44, 0.06, 0.34), Vector3(-2.2, 1.09, -6.4), IVORY)
	f.pad(Vector3(0.36, 0.06, 0.28), Vector3(-2.2, 1.13, -6.4), 0.025, KIT.CLOTH, VELVET)
	f.turned([Vector2(0.05, 0.0), Vector2(0.075, 0.03), Vector2(0.05, 0.07), Vector2(0.0, 0.08)], Vector3(2.0, 1.06, -6.35), KIT.CLOTH, accent.darkened(0.3), 12)
	f.lamps.append([Vector3(0, 3.8, -3.4), 6.0, 9.5])
	f.lamps.append([Vector3(0, 3.6, -8.6), 6.0, 8.5])


static func _trimmings(f: KIT.Fit) -> void:
	for s: float in [-1.0, 1.0]:
		f.trim(Vector3(0.06, 0.24, 10.5), Vector3(s * 7.7, 0.15, -5.4), WALNUT, 0.0, Basis.IDENTITY, KIT.TIMBER)
		f.trim(Vector3(0.05, 0.03, 10.5), Vector3(s * 7.69, 4.4, -5.4), BRASS)
	# Brass let into the floor in one long oval's worth of lines.
	for x: float in [-2.2, 2.2]:
		f.trim(Vector3(0.025, 0.02, 4.4), Vector3(x, 0.047, -3.2), BRASS)
	f.trim(Vector3(1.6, 0.014, 5.0), Vector3(0, 0.05, -3.0), VELVET.darkened(0.2), 0.0, Basis.IDENTITY, KIT.CLOTH)
	for x: float in [-0.74, 0.74]:
		f.trim(Vector3(0.05, 0.016, 5.0), Vector3(x, 0.05, -3.0), BRASS.darkened(0.2), 0.0, Basis.IDENTITY, KIT.CLOTH)
	# Coffers.
	for k in 5:
		f.block(Vector3(KIT.HALF * 2.0, 0.26, 0.2), Vector3(0, 5.8, -1.2 - k * 2.2), KIT.PAINT, PLUM.lightened(0.05), false)
	for k in 5:
		f.block(Vector3(0.2, 0.24, 10.4), Vector3(-6.0 + k * 3.0, 5.8, -5.4), KIT.PAINT, PLUM.lightened(0.05), false)
	# Two rings of small lamps.
	for at: Vector3 in [Vector3(0, 4.35, -3.6), Vector3(0, 4.6, -8.3)]:
		var wide := 1.05
		var n := 18
		for k in n:
			var a := TAU * k / n
			var b := TAU * (k + 1) / n
			f.bar(at + Vector3(cos(a), 0, sin(a)) * wide, at + Vector3(cos(b), 0, sin(b)) * wide, 0.022, BRASS, 6)
			if k % 2 == 0:
				f.turned([Vector2(0.0, 0.0), Vector2(0.06, 0.04), Vector2(0.075, 0.09), Vector2(0.05, 0.145), Vector2(0.0, 0.16)],
						at + Vector3(cos(a), 0, sin(a)) * wide + Vector3(0, 0.02, 0), KIT.PAINT, Color(f.light, 0.0), 10, 2.0)
		for k in 3:
			var a := TAU * k / 3.0
			f.bar(at + Vector3(cos(a), 0, sin(a)) * wide, Vector3(at.x, 5.6, at.z), 0.008, BRASS, 5)
		for s: float in [-1.0, 1.0]:
			f.strips.append([at + Vector3(-0.8, 0, s * 0.6), at + Vector3(0.8, 0, s * 0.6), 8.0, 4.2])


## A flat piece `wide` by `high` standing at `at` (its foot's middle) with
## an arched opening in it, drawn both sides: what is left over the curve.
static func _arch(f: KIT.Fit, at: Vector3, wide: float, spring: float, high: float, thick: float, color: Color) -> void:
	var n := 20
	var r := wide * 0.5
	var rise := high - spring - 0.12
	for k in n:
		var t0 := PI * k / n
		var t1 := PI * (k + 1) / n
		var p0 := Vector2(-cos(t0) * r, spring + sin(t0) * rise)
		var p1 := Vector2(-cos(t1) * r, spring + sin(t1) * rise)
		for s: float in [-1.0, 1.0]:
			var o := f.verts.size()
			for p: Vector2 in [p0, p1, Vector2(p1.x, high), Vector2(p0.x, high)]:
				f.verts.append(at + Vector3(p.x, p.y, s * thick * 0.5))
				f.norms.append(Vector3(0, 0, s))
				f.colors.append(color)
				f.uvs.append(Vector2(KIT.PAINT, 0.0))
				f.uv2s.append(p)
			f._face([o, o + 1, o + 2, o + 3])
		# The brass that follows the curve.
		f.bar(at + Vector3(p0.x, p0.y, thick * 0.5), at + Vector3(p1.x, p1.y, thick * 0.5), 0.028, BRASS, 6)


## Plum joinery with two arched windows a side, a deeper arch over the door.
static func _front(f: KIT.Fit, accent: Color) -> void:
	var span := 8.0 - KIT.DOOR
	for s: float in [-1.0, 1.0]:
		var mid := s * (KIT.DOOR + span * 0.5)
		f.block(Vector3(span, 0.42, 0.36), Vector3(mid, 0.21, 0), KIT.STONE, PLUM.darkened(0.2))
		f.trim(Vector3(span, 0.05, 0.42), Vector3(mid, 0.445, 0), BRASS, 0.0, Basis.IDENTITY, KIT.BRUSHED)
		f.bulk(Vector3(span, 5.6, 0.1), Vector3(mid, 3.2, 0))
		var inner := KIT.DOOR + 0.3
		var each := (7.8 - inner) * 0.5
		for k in 2:
			var x := s * (inner + each * (k + 0.5))
			_arch(f, Vector3(x, 0, 0), each - 0.24, 3.1, 4.9, 0.2, PLUM)
			f.pane(Vector3(each - 0.24, 4.4, 0.0), Vector3(x, 2.65, 0))
			# A brass bar across where the arch springs, a fan over it.
			f.trim(Vector3(each - 0.24, 0.05, 0.07), Vector3(x, 3.1, 0), BRASS, 0.0, Basis.IDENTITY, KIT.BRUSHED)
			for j in 3:
				var t := PI * (j + 1) / 4.0
				f.bar(Vector3(x, 3.1, 0), Vector3(x + cos(t) * (each - 0.24) * 0.5, 3.1 + sin(t) * 1.68, 0), 0.016, BRASS, 5)
		for k in 3:
			f.block(Vector3(0.24, 5.0, 0.34), Vector3(s * (inner + each * k), 2.9, 0), KIT.PAINT, PLUM.lightened(0.04), false)
			f.trim(Vector3(0.32, 0.12, 0.42), Vector3(s * (inner + each * k), 3.1, 0), BRASS, 0.0, Basis.IDENTITY, KIT.BRUSHED)
		f.trim(Vector3(span, 1.1, 0.26), Vector3(mid, 5.45, 0), PLUM)
		for k in 2:
			f.trim(Vector3(each - 0.5, 0.62, 0.03), Vector3(s * (inner + each * (k + 0.5)), 5.42, 0.14), PLUM.lightened(0.07))
		f.strip(Vector3(mid - 2.7, 5.0, 0.3), Vector3(mid + 2.7, 5.0, 0.3), 3.6, 2.2, 0.03)
		# The door's posts, a globe on each.
		f.block(Vector3(0.42, 6.0, 0.6), Vector3(s * (KIT.DOOR + 0.09), 3.0, 0.04), KIT.PAINT, PLUM.lightened(0.04))
		f.trim(Vector3(0.05, 0.05, 0.22), Vector3(s * (KIT.DOOR + 0.09), 2.72, 0.44), BRASS)
		f.turned([Vector2(0.0, 0.0), Vector2(0.1, 0.04), Vector2(0.14, 0.13), Vector2(0.1, 0.22), Vector2(0.0, 0.26)],
				Vector3(s * (KIT.DOOR + 0.09), 2.76, 0.52), KIT.PAINT, Color(f.light, 0.0), 14, 1.7)
		f.strips.append([Vector3(s * (KIT.DOOR + 0.09), 2.7, 0.85), Vector3(s * (KIT.DOOR + 0.09), 3.0, 0.85), 2.6, 1.0])
	_arch(f, Vector3(0, 0, 0.1), KIT.DOOR * 2.0 - 0.1, 3.0, 4.9, 0.3, PLUM)
	f.block(Vector3(KIT.DOOR * 2.0, 1.1, 0.4), Vector3(0, 5.45, 0.04), KIT.PAINT, PLUM)
	f.trim(Vector3(KIT.DOOR * 2.0 - 0.5, 0.62, 0.03), Vector3(0, 5.42, 0.25), PLUM.lightened(0.07))
	# A needle and its thread in light over the door.
	f.bar(Vector3(-0.75, 5.22, 0.29), Vector3(0.75, 5.62, 0.29), 0.02, accent, 6, 1.8)
	for k in 10:
		var a := Vector3(0.75 + 0.05 * k, 5.6 - 0.02 * k + 0.09 * sin(k * 1.1), 0.29)
		var b := Vector3(0.8 + 0.05 * k, 5.58 - 0.02 * k + 0.09 * sin((k + 1) * 1.1), 0.29)
		f.bar(a, b, 0.012, accent, 5, 1.8)
	KIT.board(f, accent, PLUM.darkened(0.3), BRASS)


## Two dummies in each window on round steps, velvet drawn back behind.
static func _windows(f: KIT.Fit, accent: Color) -> void:
	var worn := {-1.0: [{"build": "m", "body": "Suit", "legs": "Suit", "feet": "Suit"},
			{"build": "f", "body": "Formal", "legs": "Formal", "feet": "Formal"}],
			1.0: [{"build": "f", "body": "Medieval", "legs": "Medieval", "feet": "Medieval"},
			{"build": "m", "body": "Punk", "legs": "Punk", "feet": "Punk"}]}
	for s: float in worn:
		for k in 2:
			var at := Vector3(s * (3.55 + k * 2.75), 0, -1.15 - 0.15 * k)
			var high := 0.42 if k else 0.3
			f.turned([Vector2(0.72, 0.045), Vector2(0.72, high * 0.5), Vector2(0.56, high * 0.5), Vector2(0.56, high), Vector2(0.0, high)], at, KIT.PAINT, IVORY, 26)
			f.turned([Vector2(0.725, high * 0.5 - 0.03), Vector2(0.725, high * 0.5)], at, KIT.BRUSHED, BRASS, 26)
			f.bulk(Vector3(1.2, high, 1.2), at + Vector3(0, high * 0.5, 0))
			f.form({"look": worn[s][k], "tone": IVORY}, at + Vector3(0, high, 0), -s * 0.25)
		# Behind them a rail with velvet either side.
		f.bar(Vector3(s * 4.6, 3.9, -2.15), Vector3(s * 7.6, 3.9, -2.15), 0.03, BRASS, 8)
		for x: float in [5.0, 7.35]:
			f.block(Vector3(0.62, 3.75, 0.14), Vector3(s * x, 2.0, -2.15), KIT.DRAPE, VELVET, true, 0.0, 1)
			f.trim(Vector3(0.64, 0.06, 0.16), Vector3(s * x, 1.35, -2.15), BRASS)
		f.strip(Vector3(s * 2.8, 4.75, -0.55), Vector3(s * 7.0, 4.75, -0.55), 5.5, 5.5, 0.04)
	f.trim(Vector3(0.02, 0.02, 0.02), Vector3(0, 5.0, -0.2), accent)


## The left of the floor: a stage to stand on before three tall mirrors.
static func _fitting(f: KIT.Fit) -> void:
	var at := Vector3(-5.0, 0, -5.2)
	f.turned([Vector2(1.0, 0.045), Vector2(1.0, 0.18), Vector2(0.94, 0.2), Vector2(0.0, 0.2)], at, KIT.CLOTH, VELVET, 28)
	f.turned([Vector2(1.005, 0.1), Vector2(1.005, 0.14)], at, KIT.BRUSHED, BRASS, 28)
	f.bulk(Vector3(1.6, 0.2, 1.6), at + Vector3(0, 0.1, 0))
	f.form({"look": {"build": "m", "body": "Swat", "legs": "Swat", "feet": "Swat"}, "tone": IVORY}, at + Vector3(-0.1, 0.2, 0), 1.1)
	var x := -KIT.HALF
	for k in 3:
		var turn := Basis(Vector3.UP, PI / 2.0 + (1 - k) * 0.4)
		var foot := Vector3(x + (0.16 if k == 1 else 0.42), 0, -5.2 + (k - 1) * 1.25)
		f.block(Vector3(1.24, 3.1, 0.06), foot + Vector3(0, 1.65, 0), KIT.PAINT, BRASS, false, 0.0, 1, turn)
		f.trim(Vector3(1.12, 2.98, 0.07), foot + Vector3(0, 1.65, 0), GLASS, 0.05, turn, KIT.BRUSHED)
	f.bulk(Vector3(0.7, 3.2, 3.8), Vector3(x + 0.35, 1.6, -5.2))
	for z: float in [-7.4, -3.0]:
		f.block(Vector3(0.16, 4.2, 0.8), Vector3(x + 0.12, 2.2, z), KIT.DRAPE, VELVET, true, 0.0, 1)
	f.strip(Vector3(x + 0.85, 3.6, -6.6), Vector3(x + 0.85, 3.6, -3.8), 4.4, 5.0, 0.04)
	# A buttoned stool to wait on.
	var seat := Vector3(-3.1, 0, -7.6)
	f.turned([Vector2(0.24, 0.3), Vector2(0.3, 0.36), Vector2(0.28, 0.46), Vector2(0.0, 0.5)], seat, KIT.CLOTH, VELVET.lightened(0.1), 18)
	for k in 4:
		var dir := Vector3(cos(k * PI / 2.0 + 0.7), 0, sin(k * PI / 2.0 + 0.7))
		f.bar(seat + dir * 0.2 + Vector3(0, 0.32, 0), seat + dir * 0.25 + Vector3(0, 0.045, 0), 0.016, BRASS, 6)
	f.bulk(Vector3(0.5, 0.5, 0.5), seat + Vector3(0, 0.25, 0))


## A coat on its hanger, side on to the rail, which runs along z.
static func _coat(f: KIT.Fit, at: Vector3, color: Color, long: float) -> void:
	f.bar(at, at + Vector3(0, -0.12, 0), 0.007, BRASS, 5)
	for s: float in [-1.0, 1.0]:
		f.bar(at + Vector3(0, -0.12, 0), at + Vector3(s * 0.2, -0.19, 0), 0.012, WALNUT, 5)
		f.pad(Vector3(0.11, long * 0.68, 0.08), at + Vector3(s * 0.225, -0.2 - long * 0.36, 0), 0.036, KIT.CLOTH, color.darkened(0.1), false, Basis(Vector3.BACK, s * 0.07))
	f.pad(Vector3(0.38, long, 0.09), at + Vector3(0, -0.15 - long * 0.5, 0), 0.042, KIT.CLOTH, color)
	f.pad(Vector3(0.16, 0.08, 0.1), at + Vector3(0, -0.15, 0), 0.036, KIT.CLOTH, color.lightened(0.1))


## The right wall: two rails of coats, one over the other, hats over them.
static func _rails(f: KIT.Fit) -> void:
	var x := KIT.HALF
	f.block(Vector3(0.06, 3.9, 4.6), Vector3(x - 0.06, 2.1, -5.0), KIT.TIMBER, WALNUT, false, 0.0, 2)
	f.bulk(Vector3(0.7, 3.4, 4.6), Vector3(x - 0.35, 1.7, -5.0))
	var cloth: Array[Color] = [Color(0.22, 0.26, 0.36, 0.0), Color(0.50, 0.20, 0.18, 0.0), Color(0.34, 0.38, 0.28, 0.0), IVORY.darkened(0.15),
			Color(0.20, 0.19, 0.20, 0.0), Color(0.58, 0.42, 0.26, 0.0), VELVET]
	for row in 2:
		var y := 1.72 + row * 1.42
		f.bar(Vector3(x - 0.38, y, -7.25), Vector3(x - 0.38, y, -2.75), 0.02, BRASS, 8)
		for z: float in [-7.25, -5.0, -2.75]:
			f.bar(Vector3(x - 0.38, y, z), Vector3(x - 0.05, y + 0.1, z), 0.014, BRASS, 6)
		for k in 26:
			if (k + row * 4) % 9 == 8:
				continue
			_coat(f, Vector3(x - 0.38, y, -7.1 + k * 0.166), cloth[(k / 4 + row * 3) % 7].darkened(0.05 * (k % 3)), 0.95 + 0.12 * ((k / 4) % 3) - row * 0.05)
	f.trim(Vector3(0.6, 0.05, 4.6), Vector3(x - 0.32, 3.42, -5.0), WALNUT, 0.0, Basis.IDENTITY, KIT.TIMBER)
	for k in 6:
		var at := Vector3(x - 0.34, 3.445, -7.0 + k * 0.8)
		if k % 2:
			f.pad(Vector3(0.36, 0.22, 0.42), at + Vector3(0, 0.11, 0), 0.02, KIT.PAINT, BLUSH if k % 4 == 1 else PLUM.lightened(0.15))
		else:
			f.turned([Vector2(0.21, 0.0), Vector2(0.21, 0.015), Vector2(0.12, 0.02), Vector2(0.115, 0.13), Vector2(0.09, 0.16), Vector2(0.0, 0.15)], at, KIT.CLOTH, cloth[k], 16)
	f.strip(Vector3(x - 0.95, 4.0, -7.1), Vector3(x - 0.95, 4.0, -2.9), 4.4, 5.5, 0.04)


## The right of the floor: the cutting table, a coat half made on it.
static func _cutting(f: KIT.Fit) -> void:
	var at := Vector3(4.4, 0, -4.4)
	f.block(Vector3(1.15, 0.07, 2.3), at + Vector3(0, 0.92, 0), KIT.TIMBER, WALNUT.lightened(0.12), false, 0.0, 2)
	f.trim(Vector3(1.0, 0.16, 2.1), at + Vector3(0, 0.8, 0), WALNUT, 0.0, Basis.IDENTITY, KIT.TIMBER)
	f.trim(Vector3(0.95, 0.05, 2.0), at + Vector3(0, 0.25, 0), WALNUT, 0.0, Basis.IDENTITY, KIT.TIMBER)
	for x: float in [-0.48, 0.48]:
		for z: float in [-1.03, 1.03]:
			f.turned([Vector2(0.03, 0.045), Vector2(0.05, 0.12), Vector2(0.035, 0.3), Vector2(0.05, 0.6), Vector2(0.05, 0.9)], at + Vector3(x, 0, z), KIT.TIMBER, WALNUT, 10)
	f.bulk(Vector3(1.15, 0.95, 2.3), at + Vector3(0, 0.48, 0))
	var green := Color(0.16, 0.30, 0.26, 0.0)
	f.trim(Vector3(0.9, 0.012, 1.3), at + Vector3(0.05, 0.965, -0.3), green, 0.0, Basis.IDENTITY, KIT.CLOTH)
	f.trim(Vector3(0.02, 0.5, 1.3), at + Vector3(-0.59, 0.72, -0.3), green, 0.0, Basis.IDENTITY, KIT.DRAPE)
	f.trim(Vector3(0.2, 0.014, 1.3), at + Vector3(-0.48, 0.964, -0.3), green, 0.0, Basis.IDENTITY, KIT.CLOTH)
	f.bar(at + Vector3(0.42, 1.04, -1.0), at + Vector3(0.42, 1.04, 0.4), 0.08, green.lightened(0.06), 12)
	# Paper pattern, shears, chalk, the tape.
	f.trim(Vector3(0.36, 0.004, 0.5), at + Vector3(-0.1, 0.974, -0.45), KIT.CARD, 0.0, Basis(Vector3.UP, 0.2))
	f.trim(Vector3(0.03, 0.01, 0.3), at + Vector3(-0.1, 0.98, 0.52), KIT.STEEL, 0.0, Basis(Vector3.UP, 0.5))
	f.trim(Vector3(0.03, 0.01, 0.3), at + Vector3(-0.1, 0.985, 0.52), KIT.STEEL, 0.0, Basis(Vector3.UP, 0.15))
	f.trim(Vector3(0.025, 0.004, 0.9), at + Vector3(0.25, 0.975, 0.72), BRASS.lightened(0.2), 0.0, Basis(Vector3.UP, 1.2))
	for k in 4:
		f.bar(at + Vector3(0.36 - k * 0.12, 0.955, 0.98), at + Vector3(0.36 - k * 0.12, 1.05, 0.98), 0.035, [VELVET, IVORY, green, BRASS][k], 10)
	# Bolts on the shelf under it.
	for k in 5:
		f.bar(at + Vector3(-0.36 + k * 0.18, 0.36, -0.9), at + Vector3(-0.36 + k * 0.18, 0.36, 0.9), 0.08, [VELVET, IVORY, BLUSH, green, PLUM.lightened(0.2)][k], 10)


## Behind the counter: cloth by the bolt, sorted by colour, and at the left
## end the paints and trails.
static func _bolts(f: KIT.Fit, accent: Color) -> void:
	var z := KIT.BACK
	f.bulk(Vector3(12.0, 3.9, 0.6), Vector3(0, 1.95, z + 0.32))
	f.trim(Vector3(12.0, 3.9, 0.04), Vector3(0, 1.99, z + 0.05), PLUM.darkened(0.2))
	for k in 7:
		f.trim(Vector3(0.07, 3.9, 0.6), Vector3(-6.0 + k * 2.0, 1.99, z + 0.33), WALNUT, 0.0, Basis.IDENTITY, KIT.TIMBER)
	for row in 8:
		f.trim(Vector3(12.0, 0.045, 0.58), Vector3(0, 0.09 + row * 0.545, z + 0.33), WALNUT, 0.0, Basis.IDENTITY, KIT.TIMBER)
	for bay in range(1, 6):
		for row in 7:
			var y := 0.115 + row * 0.545
			var hue := fposmod([0.95, 0.06, 0.12, 0.45, 0.60][bay - 1] + row * 0.012, 1.0)
			for k in 9:
				var tone := Color.from_hsv(fposmod(hue + 0.012 * k, 1.0), 0.24 + 0.11 * ((k + row) % 3), 0.27 + 0.07 * ((row * 2 + k) % 5))
				tone.a = 0.0
				var at := Vector3(-5.85 + bay * 2.0 + k * 0.212, y + 0.1, z + 0.06)
				f.bar(at, at + Vector3(0, 0, 0.52), 0.098, tone, 8, 0.0, false)
				if k < 8 and (k + row + bay) % 4:
					f.bar(at + Vector3(0.106, 0.18, 0), at + Vector3(0.106, 0.18, 0.5), 0.098, tone.lightened(0.08), 8, 0.0, false)
	# The paints: tins with their colour on the lid's side. The trails: lit
	# canisters.
	var Paint: GDScript = load("res://core/visual/armor_paint.gd")
	var row := 1
	var k := 0
	for id: String in ["ashen", "desert", "woodland", "night", "arctic", "cobalt", "crimson", "hazard"]:
		var tone: Color = Paint.PAINTS[id].get("plate", IVORY)
		tone.a = 0.0
		for stack in 2:
			var at := Vector3(-5.7 + (k % 4) * 0.47, 0.115 + row * 0.545 + stack * 0.2, z + 0.4)
			f.bar(at, at + Vector3(0, 0.18, 0), 0.13, tone, 14)
			f.bar(at + Vector3(0, 0.17, 0), at + Vector3(0, 0.19, 0), 0.135, KIT.STEEL, 14)
		k += 1
		if k % 4 == 0:
			row += 1
	for j in 5:
		var tone: Color = [Color(1.0, 0.45, 0.12), Color(0.45, 1.0, 0.3), Color(0.62, 0.35, 1.0), Color(1.0, 0.15, 0.12), Color(1.0, 0.45, 0.12)][j]
		for up in 2:
			var at := Vector3(-5.72 + j * 0.36, 0.115 + (4 + up) * 0.545, z + 0.4)
			f.bar(at, at + Vector3(0, 0.05, 0), 0.075, KIT.GRAPHITE, 10)
			f.bar(at + Vector3(0, 0.05, 0), at + Vector3(0, 0.3, 0), 0.055, tone, 10, 1.1)
			f.bar(at + Vector3(0, 0.3, 0), at + Vector3(0, 0.35, 0), 0.075, KIT.GRAPHITE, 10)
	f.strip(Vector3(-5.8, 4.3, z + 1.0), Vector3(5.8, 4.3, z + 1.0), 5.4, 7.5, 0.04)
	f.trim(Vector3(12.0, 0.09, 0.66), Vector3(0, 3.98, z + 0.34), BRASS, 0.0, Basis.IDENTITY, KIT.BRUSHED)
	f.trim(Vector3(12.0, 0.03, 0.02), Vector3(0, 3.9, z + 0.67), accent, 0.9)
	# The ladder that reaches the top of them.
	for x: float in [3.7, 4.2]:
		f.bar(Vector3(x, 0.045, z + 1.15), Vector3(x, 3.9, z + 0.72), 0.022, BRASS, 7)
	for j in 9:
		f.bar(Vector3(3.7, 0.4 + j * 0.4, z + 1.11 - j * 0.045), Vector3(4.2, 0.4 + j * 0.4, z + 1.11 - j * 0.045), 0.014, WALNUT, 6)
