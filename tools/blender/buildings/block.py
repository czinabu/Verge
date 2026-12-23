"""A war-worn concrete block: the Foundry's tall shells, Signal Hill's relay
station, the Breach's guard houses. `w` along x, `d` along y, `h` up, its
collision box's size in the game, built from the close-up kit
(`weathered.py`).

Storeys about 3.3 m in a frame of piers, pilasters and floor beams, steel
sashes in the set-back walls between, a plinth, a bracketed cornice and a
parapet knocked down in places, a door on the front, wall units, pipes,
loose cables and shell holes, ash and rubble against its foot. A guard
house a storey high has the same parts, fewer and smaller.

A `notch` ([x side, z side, cut, deep], in the game's axes) is a top corner
a shell took off: `cut` in from both sides and `deep` down. The game builds
the storeys round it as solid boxes and leaves the hole open
(`map.gd` `_notched_top`); here the walls stop round it, the rooms inside
show at its cut faces, and its broken floor holds the rubble.
"""

import math
import random

from mathutils import Vector

import weathered as wx
from bkit import UP, Builder, Face, box_faces, lamp, roof_kit

STOREY = 3.3
SUNK = 1.5


def _span(a: float, z: float) -> list:
	n = math.ceil(z - a)
	return [a + (z - a) * i / n for i in range(n + 1)]


def _hole_box(notch, hw, hd, h):
	"""The box a `notch` takes out of the building, as (low, high) corners."""
	# The game's z is Blender's -y.
	sx, sy, cut, deep = notch[0], -notch[1], notch[2], notch[3]
	xs = sorted((sx * (hw - cut), sx * (hw + 0.8)))
	ys = sorted((sy * (hd - cut), sy * (hd + 0.8)))
	return (Vector((xs[0], ys[0], h - deep)), Vector((xs[1], ys[1], h + 3.0)))


def build(name: str, w: float, d: float, h: float, seed: int = 0, front: str = "-y", notch: list = None):
	rng = random.Random(seed)
	b = wx.Weathered(name, seed + 1)
	floors = max(1, round(h / STOREY))
	storey = h / floors
	hw, hd = w * 0.5, d * 0.5
	pier = 0.62
	plinth, base = 0.1, 0.62
	# A guard house: one low storey, its cornice a single course.
	small = h <= 4.5
	if small:
		pier, base = 0.45, 0.4
	eaves = h - (0.2 if small else 0.55)
	hole = _hole_box(notch, hw, hd, h) if notch else None
	if hole:
		b.voids.append(hole)
	doorway = None
	for key, f in box_faces(w, d, h).items():
		cut = _hole_on(f, hole, 0.0) if hole else None
		holes = [cut] if cut else []
		# What stands proud of the wall runs on past its end: cut there too.
		gap = (cut[0] - (0.0 if cut[0] > 0.1 else 1.0), cut[1], cut[2] + (0.0 if cut[2] < f.width - 0.1 else 1.0), cut[3]) if cut else None
		long_side = key in ("-y", "+y")
		usable = f.width - pier * 2.0
		bays = max(1, round(usable / 2.8))
		bay = usable / bays
		for k in range(floors):
			floor_z = k * storey
			sill = floor_z + (1.0 if k else 1.05)
			head = floor_z + storey - (0.5 if small else 0.62)
			for i in range(bays):
				cx = pier + bay * (i + 0.5)
				# The ground floor's lights are wide, the top floor's in pairs.
				wide = bay - (0.75 if k == 0 else 1.05)
				if k == 0 and key == front and i == bays // 2:
					holes.append(_door(b, f, cx, min(1.5, bay * 0.7), 1.95 if small else 2.35))
					doorway = f.at(cx, 0.0, 0.3)
					continue
				if small and rng.random() < 0.3:
					continue
				spans = [(cx - wide * 0.5, cx + wide * 0.5)]
				if k == floors - 1 and k > 0 and wide > 1.5:
					spans = [(cx - wide * 0.5, cx - 0.14), (cx + 0.14, cx + wide * 0.5)]
				for (x0, x1) in spans:
					if cut and _overlaps((x0, sill, x1, head), cut, 0.3):
						continue
					holes.append(wx.sash(b, f, x0, sill, x1, head, lit=0.42 if k == 0 else 0.13,
							blown=0.4 if k == floors - 1 and k > 0 else 0.2))
				gone = cut and _overlaps((cx - 0.6, sill - 1.0, cx + 0.6, sill), cut, 0.3)
				if k > 0 and not gone and rng.random() < 0.1:
					f.slab(b, cx - 0.42, sill - 0.82, cx + 0.42, sill - 0.2, -wx.RECESS, 0.3, "metal")
					for n in range(4):
						f.slab(b, cx - 0.36, sill - 0.74 + n * 0.13, cx + 0.36, sill - 0.69 + n * 0.13, 0.3, 0.33, "metal")
		wx.shell_holes(b, f, holes, 0 if small else rng.choice((1, 1, 2)), pier, 1.0, h - 1.2)
		wx.wall(b, f, holes, pier - 0.05, f.width - pier + 0.05, 0.0, h, -wx.RECESS)
		wx.shed_coat(b, f, h)
		if cut:
			for _i in range(7):
				z = rng.uniform(cut[1], h)
				edge = cut[0] if cut[0] > 0.1 else cut[2]
				b.scars.append((f.at(edge, z, 0.0), rng.uniform(0.8, 1.5), 1.0))
				b.scars.append((f.at(rng.uniform(cut[0], cut[2]), cut[1], 0.0), rng.uniform(0.7, 1.4), 1.0))
		# The frame: pilasters between the bays, a beam at each floor.
		for i in range(1, bays):
			x = pier + bay * i
			wx.bar(b, f, x - 0.21, base, x + 0.21, eaves, -wx.RECESS, 0.03, cut=gap, most=0.17, bites=0.2)
		for k in range(1, floors):
			z = k * storey
			wx.bar(b, f, pier - 0.02, z - 0.34, f.width - pier + 0.02, z + 0.08, -wx.RECESS, 0.0, cut=gap, bites=0.2)
			wx.bar(b, f, pier - 0.02, z + 0.08, f.width - pier + 0.02, z + 0.2, -wx.RECESS, 0.09, "concrete_dark", cut=gap, bites=0.25, most=0.1)
		# The plinth, and the cornice in three courses on small brackets.
		ends = plinth if long_side else 0.0
		wx.bar(b, f, -ends, -SUNK, f.width + ends, base, -0.2, plinth, "concrete_dark", chip=0.03, bites=0.28, most=0.12, step=0.9)
		courses = ((eaves, h, 0.16),) if small else ((eaves, h - 0.33, 0.08), (h - 0.33, h - 0.17, 0.17), (h - 0.17, h, 0.29))
		for (z0, z1, out) in courses:
			ends = out if long_side else 0.0
			wx.bar(b, f, -ends, z0, f.width + ends, z1, -0.2, out, "concrete_dark", chip=0.02, bites=0.25, most=0.16, step=0.9, cut=gap)
		x = 0.35
		while x < f.width - 0.3 and not small:
			if not (cut and cut[0] - 0.1 < x < cut[2] + 0.1) and rng.random() < 0.88:
				f.slab(b, x - 0.06, eaves - 0.16, x + 0.06, h - 0.33, 0.0, 0.16, "concrete_dark")
			x += 0.62
		wx.parapet(b, f, h, cut, 0.0 if long_side else 0.28, 0.35 if small else 0.55)
		if cut:
			_ragged_cut(b, f, cut, h, rng)
	for (sx, sy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
		top = eaves
		if hole and b.in_void(Vector((sx * hw, sy * hd, h - 0.1))):
			top = hole[0].z + 0.25
		wx.corner_pier(b, (sx * (hw + 0.06), sy * (hd + 0.06), 0.0), Vector((-sx, 0, 0)), Vector((0, -sy, 0)), pier, 0.06 + wx.RECESS, base - 0.05, top)
	if hole:
		_roof_round(b, hw, hd, h, hole)
		_hole_inside(b, hw, hd, h, hole, storey, rng)
	else:
		b.box((-hw, -hd, h - 0.01), (hw, hd, h), "concrete_dark", skip=("-z", "-x", "+x", "-y", "+y"))
	if small:
		wx.downpipe(b, box_faces(w, d, h)["+x"], pier + 0.12, 0.05, h - 0.3)
	else:
		_services(b, box_faces(w, d, h), h, pier, rng, hole)
	# Nothing long on the roof reaching out over the hole.
	keep_off = []
	if hole:
		(lo, hi) = hole
		keep_off = [Vector((x, y, h)) for x in _span(lo.x - 1.0, hi.x + 1.0) for y in _span(lo.y - 1.0, hi.y + 1.0)]
	roof_kit(b, w - 1.0, d - 1.0, h, rng, keep_off, count=2 + int(w * d / 40.0))
	wx.drift(b, hw, hd, plinth, [(doorway, 1.9)] if doorway else [])
	return b.build()


def _door(b, f: Face, cx: float, wide: float, z1: float) -> tuple:
	"""The way in: a ribbed steel door in a deep frame, up a step, under a
	chipped canopy on two brackets."""
	x0, x1 = cx - wide * 0.5, cx + wide * 0.5
	wx.reveal(b, f, x0, 0.0, x1, z1, -wx.RECESS, -0.5, "concrete")
	f.quad(b, x0, 0.0, x1, z1, -0.5, "metal")
	for (xa, za, xb, zb) in ((x0, 0.0, x0 + 0.09, z1), (x1 - 0.09, 0.0, x1, z1), (x0, z1 - 0.09, x1, z1), (cx - 0.02, 0.1, cx + 0.02, z1 - 0.1)):
		f.slab(b, xa, za, xb, zb, -0.5, -0.41, "metal")
	for side in (-1.0, 1.0):
		mid = cx + side * wide * 0.23
		for (za, zb) in ((0.25, 0.95), (1.1, z1 - 0.25)):
			f.slab(b, mid - wide * 0.15, za, mid + wide * 0.15, zb, -0.5, -0.47, "metal")
		f.slab(b, cx + side * 0.09 - 0.015, 0.95, cx + side * 0.09 + 0.015, 1.25, -0.47, -0.42, "metal")
		b.tube([f.at(cx + side * wide * 0.55, z1 - 0.25, 0.0), f.at(cx + side * wide * 0.55, z1 + 0.1, 0.55)], 0.025, "metal", 4)
	wx.bar(b, f, x0 - 0.35, z1 + 0.08, x1 + 0.35, z1 + 0.24, -wx.RECESS, 0.7, "concrete_dark", chip=0.02, bites=0.25, most=0.1, step=0.4)
	wx.bar(b, f, x0 - 0.3, -0.3, x1 + 0.3, 0.13, 0.0, 0.62, "concrete_dark", chip=0.03, bites=0.2, most=0.09, step=0.4)
	lamp(b, f, cx, z1 + 0.42)
	return (x0, 0.0, x1, z1)


def _ragged_cut(b, f: Face, cut, h: float, rng) -> None:
	"""The wall's broken edge round the shot-off corner: courses still
	sticking out into the hole up its side, a jagged stub along its foot."""
	thick = 0.32
	left = cut[0] > 0.1
	edge = cut[0] if left else cut[2]
	into = 1.0 if left else -1.0
	ss = wx._steps(rng, cut[1], h, 0.24)
	reach = [rng.uniform(0.25, 0.6) * (1.0 - 0.6 * i / len(ss)) if rng.random() < 0.65 else rng.uniform(0.03, 0.15) for i in range(len(ss))]
	wx.ragged(b, lambda s, t, k: f.at(edge + into * t, s, 0.02 - k), ss, reach, thick, facing=f.normal, up=f.along * into)
	ss = wx._steps(rng, cut[0], cut[2], 0.26)
	tops = []
	for s in ss:
		near = max(0.0, 1.0 - abs(s - edge) / 1.6)
		tops.append(rng.uniform(0.05, 0.38) + near * rng.uniform(0.2, 0.6))
	wx.ragged(b, lambda s, t, k: f.at(s, cut[1] + t, 0.02 - k), ss, tops, thick, facing=f.normal, up=UP)
	for _i in range(5):
		i = rng.randrange(len(ss))
		wx.rebar(b, f.at(ss[i], cut[1] + tops[i], -0.15), UP + f.normal * rng.uniform(-0.2, 0.7), rng.uniform(0.4, 1.0))


def _services(b, faces: dict, h: float, pier: float, rng, hole=None) -> None:
	"""What hangs on the walls: round drainpipes, a duct up the back with
	its cowl over the roof, loose cables, a mast."""
	for (key, broken) in (("+x", False), ("-x", True)):
		x = pier + 0.12
		top = h - 0.75
		if hole and b.in_void(faces[key].at(x, top, 0.1)):
			top = hole[0].z - 0.4
		wx.downpipe(b, faces[key], x, 0.05, top, broken=broken)
	f = faces["+y"]
	bays = max(1, round((f.width - pier * 2.0) / 2.8))
	x = pier + (f.width - pier * 2.0) / bays
	f.slab(b, x - 0.24, 2.6, x + 0.24, h + 1.1, 0.03, 0.45, "metal")
	z = 2.6
	while z < h + 1.0:
		f.slab(b, x - 0.28, z, x + 0.28, z + 0.05, 0.03, 0.49, "metal")
		z += 1.25
	f.slab(b, x - 0.34, h + 1.1, x + 0.34, h + 1.32, -0.05, 0.6, "metal", skip_back=False)
	# Loose cables strung along two walls, sagging between their hooks.
	for key in ("-y", "-x"):
		f = faces[key]
		z = h * rng.uniform(0.3, 0.45)
		pts = []
		hooks = 4
		for i in range(hooks):
			a = pier + (f.width - pier * 2.0) * i / hooks
			c = pier + (f.width - pier * 2.0) * (i + 1) / hooks
			drop = rng.uniform(0.08, 0.35)
			for t in (0.0, 0.25, 0.5, 0.75):
				pts.append(f.at(a + (c - a) * t, z - drop * 4.0 * t * (1.0 - t), 0.09))
		b.tube(pts, 0.018, "metal", 3)
	at = Vector((-faces["-y"].width * 0.5 + 0.5, faces["+x"].width * 0.5 - 0.5, h))
	b.tube([at, at + Vector((0.03, 0, 1.3)), at + Vector((0.12, 0.05, 2.6))], 0.03, "metal", 5)
	for z in (1.7, 2.1, 2.4):
		b.tube([at + Vector((-0.4, 0, z)), at + Vector((0.55, 0.06, z + 0.05))], 0.012, "metal", 3)


def _overlaps(a, c, pad=0.0) -> bool:
	return a[0] < c[2] + pad and a[2] > c[0] - pad and a[1] < c[3] + pad and a[3] > c[1] - pad


def _hole_on(f: Face, hole, sunk: float):
	"""The part of face `f` the notch takes, in its own (along, up) space,
	or None when the hole is not on this face."""
	(lo, hi) = hole
	axis = 0 if abs(f.normal.x) > 0.5 else 1
	at = f.origin[axis]
	if not (lo[axis] - 1e-4 <= at <= hi[axis] + 1e-4):
		return None
	other = 1 - axis
	span = []
	for v in (lo[other], hi[other]):
		p = Vector((0, 0, 0))
		p[axis] = at
		p[other] = v
		span.append((p - f.origin).dot(f.along))
	x0 = max(0.0, min(span))
	x1 = min(f.width, max(span))
	if x1 - x0 < 0.05:
		return None
	return (x0, lo[2] + sunk, x1, f.height + 0.01)


def _roof_round(b: Builder, hw, hd, h, hole):
	"""The flat roof as two strips round the hole's corner."""
	(lo, hi) = hole
	up = Vector((0, 0, 1))
	# The strip the full width, clear of the hole along y; then the rest.
	if lo.y > -hd + 0.01:
		y0, y1, yh0, yh1 = -hd, lo.y, lo.y, hd
	else:
		y0, y1, yh0, yh1 = hi.y, hd, -hd, hi.y
	b.face([(-hw, y0, h), (hw, y0, h), (hw, y1, h), (-hw, y1, h)], "concrete_dark", up)
	if lo.x > -hw + 0.01:
		x0, x1 = -hw, lo.x
	else:
		x0, x1 = hi.x, hw
	b.face([(x0, yh0, h), (x1, yh0, h), (x1, yh1, h), (x0, yh1, h)], "concrete_dark", up)


def _hole_inside(b: Builder, hw, hd, h, hole, storey, rng):
	"""The shot-off corner from inside: its broken floor heaped with
	rubble, the rooms open at its two cut faces (dark doorways, the floor
	slabs' broken edges sticking out, bent rebar) and ragged lumps along
	the break."""
	(lo, hi) = hole
	fx0, fx1 = max(lo.x, -hw), min(hi.x, hw)
	fy0, fy1 = max(lo.y, -hd), min(hi.y, hd)
	z = lo.z
	b.face([(fx0, fy0, z), (fx1, fy0, z), (fx1, fy1, z), (fx0, fy1, z)], "concrete_dark", Vector((0, 0, 1)))
	# The fire still going in the rooms the shell opened.
	b.lights.append((Vector(((fx0 + fx1) * 0.5, (fy0 + fy1) * 0.5, z + 1.2)), "ember"))
	# The two cut faces, standing on the inner edges of the hole and
	# facing into it.
	inner_x = lo.x if lo.x > -hw + 0.01 else hi.x
	inner_y = lo.y if lo.y > -hd + 0.01 else hi.y
	out_x = 1.0 if inner_x == lo.x else -1.0
	out_y = 1.0 if inner_y == lo.y else -1.0
	# The face across x (its plane x = inner_x) runs over the hole's y span.
	ya, yb = (fy0, fy1)
	fa = Face((inner_x, ya if out_x > 0 else yb, z), (out_x, 0, 0), yb - ya, h - z)
	xa, xb = (fx0, fx1)
	fb = Face((xb if out_y > 0 else xa, inner_y, z), (0, out_y, 0), xb - xa, h - z)
	for f in (fa, fb):
		holes = []
		x = rng.uniform(0.4, 0.9)
		while x + 1.0 < f.width - 0.3:
			if rng.random() < 0.7:
				f.recess(b, x, 0.0, x + 0.9, min(2.1, f.height - 0.3), 0.6, "ember" if rng.random() < 0.25 else "interior", reveal="concrete")
				holes.append((x, 0.0, x + 0.9, min(2.1, f.height - 0.3)))
			x += rng.uniform(1.6, 2.4)
		f.wall(b, holes, "concrete_dark")
		# The next floor up, broken off where the shell went through.
		k = 1
		while z + storey * k < h - 0.3:
			fz = storey * k
			x = 0.0
			while x < f.width:
				step = min(rng.uniform(0.5, 1.2), f.width - x)
				reach = rng.uniform(0.2, 1.1)
				f.slab(b, x, fz - 0.12, x + step, fz + 0.12, 0.0, reach, "concrete")
				if rng.random() < 0.4:
					bar = Vector(f.at(x + step * 0.5, fz, reach))
					b.turned_box(bar + f.normal * 0.3, (0.04, 0.04, 0.8), rng.uniform(0, math.tau), "metal",
							pitch=rng.uniform(0.6, 1.4))
				x += step
			k += 1
	# Rubble on the broken floor and lumps along the break.
	for _i in range(rng.randint(6, 10)):
		at = Vector((rng.uniform(fx0 + 0.3, fx1 - 0.3), rng.uniform(fy0 + 0.3, fy1 - 0.3), z))
		size = (rng.uniform(0.3, 1.0), rng.uniform(0.3, 0.8), rng.uniform(0.15, 0.45))
		b.turned_box(at + Vector((0, 0, size[2] * 0.35)), size, rng.uniform(0, math.tau), "concrete",
				pitch=rng.uniform(-0.4, 0.4), roll=rng.uniform(-0.4, 0.4))
