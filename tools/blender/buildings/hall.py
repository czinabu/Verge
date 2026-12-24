"""A factory hall of the Works: `depth` across (x), `length` along the street
(y), `height` up, its collision box's size in the game. `side` 1 stands it
east of the street (its street front faces -x), -1 west (front faces +x).
Built from the close-up kit (`weathered.py`).

The street front is steel-framed: I-beam columns every bay on concrete
footings, roller shutters and a steel door at street level under the
catwalk (`deck` up), banks of steel sashes above, the world's trim band
under the cornice. The back and ends are rendered brick in a concrete frame
with high windows, a bricked-up loading door, pipes and shell holes.
A sawtooth roof (`roof` "saw") is modelled on the game's solid teeth
(`map.gd` `_add_sawtooth`, rising toward +y here, -z in the game) with
glazing in each steep face; a flat roof gets a low lip and skylights.
"""

import random

from mathutils import Vector

import weathered as wx
from bkit import UP, Face, box_faces, lamp

SUNK = 1.5
## The game's sawtooth: a tooth every `PITCH` metres of length, `RISE` high.
PITCH = 6.0
RISE = 2.4
BAY = 6.0
PIER = 0.7
BASE = 0.6


def build(name: str, depth: float, length: float, height: float, side: float = 1.0, roof: str = "flat",
		deck: float = 6.0, seed: int = 0):
	rng = random.Random(seed)
	b = wx.Weathered(name, seed + 1)
	w, d, h = depth, length, height
	hw, hd = w * 0.5, d * 0.5
	street = "-x" if side > 0 else "+x"
	low = []
	for key, f in box_faces(w, d, h).items():
		holes = []
		if key == street:
			_street_front(b, f, h, deck, holes, low, rng)
		else:
			_plain_side(b, f, h, deck, holes, low, rng, key in ("-y", "+y"))
			wx.shell_holes(b, f, holes, rng.choice((1, 2, 2)), PIER, 1.0, h - 1.6)
		wx.wall(b, f, holes, PIER - 0.05, f.width - PIER + 0.05, 0.0, h, -wx.RECESS)
		wx.shed_coat(b, f, h, 20.0)
		dress_edges(b, f, h, 1.0 if key in ("-y", "+y") else 0.0)
		if roof != "saw":
			# Only a low lip and flush skylights: the box under a hall's
			# roof is its only collision, so nothing on it may stand taller
			# than the walk-through check's skin (tests/collision_tests.gd).
			wx.parapet(b, f, h, None, 0.0 if key in ("-y", "+y") else 0.3, 0.16, 0.3, 0.35, loose=False)
	for (sx, sy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
		wx.corner_pier(b, (sx * (hw + 0.06), sy * (hd + 0.06), 0.0), Vector((-sx, 0, 0)), Vector((0, -sy, 0)), PIER, 0.06 + wx.RECESS, BASE - 0.05, h - 0.35)
	faces = box_faces(w, d, h)
	wx.downpipe(b, faces["-y"], PIER + 0.15, 0.05, h - 1.3, r=0.08)
	wx.downpipe(b, faces["+y"], PIER + 0.15, 0.05, h - 1.3, r=0.08, broken=True)
	if roof == "saw":
		_sawtooth(b, w, d, h)
	else:
		b.box((-hw, -hd, h - 0.01), (hw, hd, h), "concrete_dark", skip=("-z", "-x", "+x", "-y", "+y"))
		_skylights(b, w, d, h)
	wx.drift(b, hw, hd, 0.1, low)
	return b.build()


def dress_edges(b, f: Face, h: float, past: float) -> None:
	"""The plinth, the trim band with lengths of it gone and the cornice of
	one wall; `past` 1 carries them round the corners, 0 stops at them."""
	wx.bar(b, f, -0.1 * past, -SUNK, f.width + 0.1 * past, BASE, -0.2, 0.1, "concrete_dark", chip=0.03, bites=0.28, most=0.12, step=1.2)
	for (z0, z1, out) in ((h - 0.42, h - 0.2, 0.1), (h - 0.2, h, 0.2)):
		wx.bar(b, f, -out * past, z0, f.width + out * past, z1, -0.2, out, "concrete_dark", chip=0.02, bites=0.25, most=0.13, step=1.2)
	x = -0.08 * past
	while x < f.width:
		end = min(f.width + 0.08 * past, x + b.rng.uniform(1.6, 2.6))
		if b.rng.random() < 0.88:
			f.slab(b, x + 0.01, h - 1.15, end - 0.01, h - 0.85, -wx.RECESS, 0.08, "trim")
			f.slab(b, x + 0.05, h - 1.2, x + 0.11, h - 0.8, -wx.RECESS, 0.1, "metal")
		x = end


def _street_front(b, f: Face, h: float, deck: float, holes: list, low: list, rng) -> None:
	bays = max(2, round(f.width / BAY))
	bay = f.width / bays
	for i in range(bays + 1):
		_column(b, f, min(max(bay * i, 0.3), f.width - 0.3), h - 0.42)
	top_of = min(4.4, deck - 1.2)
	for i in range(bays):
		x0, x1 = bay * i + 0.6, bay * (i + 1) - 0.6
		if i == 0:
			x0 = max(x0, PIER)
		if i == bays - 1:
			x1 = min(x1, f.width - PIER)
		cx = (x0 + x1) * 0.5
		# Street level, under the catwalk: shutters, or a door and a window.
		if i % 2 == 0 or rng.random() < 0.3:
			sw = min(4.6, x1 - x0 - 0.6)
			holes.append(_shutter(b, f, cx - sw * 0.5, cx + sw * 0.5, top_of, rng))
			low.append((f.at(cx, 0.0, 0.3), 2.8))
		else:
			holes.append(steel_door(b, f, x0 + 1.0, 1.2, 0.45))
			low.append((f.at(x0 + 1.0, 0.0, 0.3), 1.6))
			holes.append(wx.sash(b, f, x0 + 2.2, 1.2, x1 - 0.3, 3.2, lit=0.3, blown=0.2))
		# A lintel over each, and the beam the catwalk hangs from.
		wx.bar(b, f, x0 - 0.3, top_of + 0.55, x1 + 0.3, top_of + 0.9, -wx.RECESS, 0.02, bites=0.2)
		wx.bar(b, f, x0 - 0.3, deck + 0.2, x1 + 0.3, deck + 0.5, -wx.RECESS, 0.04, "concrete_dark", bites=0.2, most=0.1)
		# Above the deck: banks of sashes, two rows on a tall hall.
		bottom, top = deck + 0.9, h - 1.7
		rows = 2 if top - bottom > 5.5 else 1
		row_h = min(2.5, (top - bottom) / rows - 0.6)
		if row_h < 0.8:
			continue
		lights = max(2, round((x1 - x0) / 1.7))
		step = (x1 - x0) / lights
		for r in range(rows):
			z0 = bottom + r * (top - bottom) / rows + 0.2
			for k in range(lights):
				holes.append(wx.sash(b, f, x0 + step * k + 0.09, z0, x0 + step * (k + 1) - 0.09, z0 + row_h, lit=0.26, blown=0.2, bricked=0.04, boarded=0.12))


def _plain_side(b, f: Face, h: float, deck: float, holes: list, low: list, rng, end: bool) -> None:
	bays = max(1, round(f.width / (BAY * 0.75)))
	bay = f.width / bays
	doors = []
	if end and f.width > 9.0 and rng.random() < 0.7:
		# A loading door bricked up long ago.
		cx = bay * (bays // 2 + 0.5)
		wide = min(4.0, bay - 0.9)
		x0, x1 = cx - wide * 0.5, cx + wide * 0.5
		wx.reveal(b, f, x0, 0.0, x1, 4.0, -wx.RECESS, -wx.RECESS - 0.1, "concrete")
		b.raw = 1.0
		wx.wall(b, f, [], x0, x1, 0.0, 4.0, -wx.RECESS - 0.1)
		b.raw = 0.0
		wx.bar(b, f, x0 - 0.3, 4.0, x1 + 0.3, 4.4, -wx.RECESS, 0.12, "concrete", bites=0.3, most=0.14)
		lamp(b, f, cx, 4.75)
		doors.append((x0, 0.0, x1, 4.0))
	else:
		cx = bay * (rng.randrange(bays) + 0.5)
		doors.append(steel_door(b, f, cx, 1.2, 0.45))
		lamp(b, f, cx, 2.75)
		low.append((f.at(cx, 0.0, 0.3), 1.6))
	holes.extend(doors)
	for i in range(1, bays):
		wx.bar(b, f, bay * i - 0.3, BASE, bay * i + 0.3, h - 0.42, -wx.RECESS, 0.1, bites=0.16, most=0.2)
	beams = [deck] if h > 8.0 else []
	if h > 13.0:
		beams.append(deck + (h - deck) * 0.5)
	for z in beams:
		wx.bar(b, f, PIER - 0.02, z - 0.2, f.width - PIER + 0.02, z + 0.2, -wx.RECESS, 0.03, bites=0.2)
		wx.bar(b, f, PIER - 0.02, z + 0.2, f.width - PIER + 0.02, z + 0.31, -wx.RECESS, 0.12, "concrete_dark", bites=0.25, most=0.1)
	rows = [(h - 3.6, h - 1.75, 0.85)]
	if h > 11.0:
		rows.append((deck + 0.9, min(deck + 2.9, h - 4.3), 0.65))
	rows.append((1.5, 3.1, 0.35))
	for (z0, z1, share) in rows:
		if z1 - z0 < 0.8:
			continue
		for i in range(bays):
			if rng.random() > share:
				continue
			cx = bay * (i + 0.5)
			wide = min(2.4, bay - 1.3)
			x0, x1 = cx - wide * 0.5, cx + wide * 0.5
			if any(x0 < o[2] + 0.4 and x1 > o[0] - 0.4 and z0 < o[3] + 1.2 for o in doors):
				continue
			holes.append(wx.sash(b, f, x0, z0, x1, z1, lit=0.08, blown=0.28, bricked=0.15, boarded=0.15))
	if not end:
		wx.pipe_run(b, f, 0.3, f.width - 0.3, 4.6, 0.12)
		wx.pipe_run(b, f, 0.3, f.width - 0.3, 5.0, 0.07)


def steel_door(b, f: Face, cx: float, wide: float, deep: float) -> tuple:
	x0, x1, z1 = cx - wide * 0.5, cx + wide * 0.5, 2.3
	hole = wx.opening(b, f, x0, 0.0, x1, z1, deep, "metal")
	for (xa, za, xb, zb) in ((x0, 0.0, x0 + 0.08, z1), (x1 - 0.08, 0.0, x1, z1), (x0, z1 - 0.08, x1, z1)):
		f.slab(b, xa, za, xb, zb, -deep, -deep + 0.08, "metal")
	for (za, zb) in ((0.2, 0.9), (1.05, 1.5), (1.6, 2.1)):
		f.slab(b, x0 + 0.2, za, x1 - 0.2, zb, -deep, -deep + 0.03, "metal")
	f.slab(b, x1 - 0.19, 0.93, x1 - 0.14, 1.15, -deep, -deep + 0.08, "metal")
	wx.bar(b, f, x0 - 0.2, -0.3, x1 + 0.2, 0.13, 0.0, 0.5, "concrete_dark", chip=0.03, bites=0.2, most=0.09, step=0.4)
	return hole


def _shutter(b, f: Face, x0, x1, z1, rng) -> tuple:
	"""A roller shutter in its opening, slat by slat, with striped jambs;
	one in three is wrenched half open, its last slats hanging bent."""
	deep = 0.42
	open_to = z1 * rng.uniform(0.25, 0.42) if rng.random() < 0.33 else 0.0
	hole = wx.opening(b, f, x0, 0.0, x1, z1, deep, "metal")
	if open_to:
		f.quad(b, x0, 0.0, x1, open_to, -deep + 0.02, "interior")
	z = open_to
	k = 0
	tilt = rng.choice((-1, 1)) * rng.uniform(0.12, 0.3)
	while z < z1 - 0.1:
		# A dent runs down the door; torn ones sag at one side.
		sag = tilt * max(0.0, 1.0 - k / 4.0) if open_to else 0.0
		dent = 0.02 * rng.random()
		pts = [(x0, sag), ((x0 + x1) * 0.5, 0.0), (x1, -sag)]
		for ((xa, sa), (xb, sb)) in zip(pts, pts[1:]):
			za, zb = max(z + sa, 0.02), max(z + sb, 0.02)
			o = -deep + 0.055 + dent
			b.face([f.at(xa, za, -deep + 0.02), f.at(xb, zb, -deep + 0.02), f.at(xb, zb + 0.07, o), f.at(xa, za + 0.07, o)], "metal", f.normal - UP)
			b.face([f.at(xa, za + 0.07, o), f.at(xb, zb + 0.07, o), f.at(xb, zb + 0.19, -deep + 0.02), f.at(xa, za + 0.19, -deep + 0.02)], "metal", f.normal + UP)
		z += 0.2
		k += 1
	# The box the shutter rolls into, its guides and the striped jambs.
	f.slab(b, x0 - 0.12, z1, x1 + 0.12, z1 + 0.42, -wx.RECESS, 0.24, "metal")
	f.slab(b, x0 - 0.16, z1 + 0.42, x1 + 0.16, z1 + 0.47, -wx.RECESS, 0.28, "metal")
	for (x, s) in ((x0, 1.0), (x1, -1.0)):
		f.slab(b, min(x, x + s * 0.09), 0.0, max(x, x + s * 0.09), z1, -deep, -deep + 0.16, "metal")
		f.slab(b, min(x, x - s * 0.24), 0.0, max(x, x - s * 0.24), z1, -wx.RECESS, 0.03, "hazard")
		# A bollard before each jamb takes the knocks.
		c = f.at(x - s * 0.12, 0.0, 0.42)
		b.cylinder((c.x, c.y), 0.09, -0.3, 0.95, "metal", sides=8)
	return hole


def _column(b, f: Face, x, z1) -> None:
	"""An I-beam column standing out of the face on a concrete footing, a
	bolted splice half way up and a bracket under the deck."""
	wx.bar(b, f, x - 0.36, -0.3, x + 0.36, 0.48, 0.0, 0.52, "concrete_dark", chip=0.04, bites=0.5, most=0.12, step=0.3)
	f.slab(b, x - 0.28, 0.48, x + 0.28, 0.52, 0.0, 0.46, "metal")
	f.slab(b, x - 0.22, 0.5, x + 0.22, z1, -wx.RECESS, 0.04, "metal")
	f.slab(b, x - 0.03, 0.5, x + 0.03, z1, 0.04, 0.36, "metal")
	f.slab(b, x - 0.2, 0.5, x + 0.2, z1, 0.36, 0.4, "metal", skip_back=False)
	z = 1.9
	while z < z1 - 0.3:
		f.slab(b, x - 0.19, z, x + 0.19, z + 0.03, 0.04, 0.36, "metal")
		z += 1.9
	mid = z1 * 0.62
	f.slab(b, x - 0.17, mid - 0.3, x + 0.17, mid + 0.3, 0.4, 0.42, "metal")
	for u in (-0.1, 0.1):
		for v in (-0.2, 0.0, 0.2):
			f.slab(b, x + u - 0.022, mid + v - 0.022, x + u + 0.022, mid + v + 0.022, 0.42, 0.445, "metal")


def _skylights(b, w, d, h) -> None:
	"""Glazed strips laid along a flat roof, set in low metal curbs, panes
	of them fallen in."""
	rows = max(1, int(d / 5.0))
	for k in range(rows):
		y = -d * 0.5 + d * (k + 0.5) / rows
		x0, x1 = -w * 0.5 + 1.5, w * 0.5 - 1.5
		b.box((x0, y - 0.7, h), (x1, y + 0.7, h + 0.18), "metal", skip=("-z",))
		n = max(2, round((x1 - x0) / 0.9))
		step = (x1 - x0 - 0.2) / n
		for i in range(n):
			xa = x0 + 0.1 + step * i
			for (ya, yb) in ((y - 0.6, y - 0.03), (y + 0.03, y + 0.6)):
				b.face([(xa + 0.03, ya, h + 0.2), (xa + step - 0.03, ya, h + 0.2), (xa + step - 0.03, yb, h + 0.2), (xa + 0.03, yb, h + 0.2)],
						"interior" if b.rng.random() < 0.25 else "glass", UP)
			b.box((xa - 0.03, y - 0.65, h + 0.18), (xa + 0.03, y + 0.65, h + 0.24), "metal", skip=("-z",))
		b.box((x0, y - 0.04, h + 0.18), (x1, y + 0.04, h + 0.25), "metal", skip=("-z",))


def _sawtooth(b, w, d, h) -> None:
	"""The teeth over the game's solid ones: each a slope of sheeting from
	its low end up to a steep glazed face, the face's steel frame and the
	gutters."""
	rng = b.rng
	teeth = max(int(d / PITCH), 1)
	step = d / teeth
	hw = w * 0.5
	rise = Vector((0, step, RISE))
	up = Vector((0, -RISE, step)).normalized()
	for k in range(teeth):
		y0 = -d * 0.5 + k * step
		y1 = y0 + step

		def on(x, t, out=0.0):
			# A point `t` of the way up the slope, a little proud of the
			# game's slab so it covers it.
			return Vector((x, y0, h + 0.2)) + rise * t + up * out

		# Sheets lapped up the slope, some slipped or patched.
		cols = max(4, round((w + 0.2) / 1.1))
		cw = (w + 0.2) / cols
		b.face([on(-hw - 0.1, 0), on(hw + 0.1, 0), on(hw + 0.1, 1), on(-hw - 0.1, 1)], "metal", up)
		for i in range(cols):
			x0 = -hw - 0.1 + cw * i
			for (t0, t1) in ((0.0, 0.36), (0.34, 0.69), (0.67, 1.0)):
				if rng.random() < 0.12:
					continue
				lift = 0.03 + (0.07 * rng.random() if rng.random() < 0.2 else 0.0)
				skew = rng.uniform(-0.04, 0.04) if rng.random() < 0.25 else 0.0
				q = [on(x0 + 0.01 + skew, t0, lift), on(x0 + cw - 0.01 + skew, t0, lift), on(x0 + cw - 0.01, t1, 0.012), on(x0 + 0.01, t1, 0.012)]
				b.face(q, "metal", up)
				b.face([q[0], q[1], on(x0 + cw - 0.01 + skew, t0, 0.0), on(x0 + 0.01 + skew, t0, 0.0)], "metal", -rise)
		# The ends of the slope, closing the triangle over the walls.
		for sx in (-1, 1):
			x = sx * (hw + 0.1)
			b.face([(x, y0, h), (x, y1, h), (x, y1, h + RISE + 0.2), (x, y0, h + 0.2)], "concrete", Vector((sx, 0, 0)))
			for (t0, t1) in ((0.0, 0.5), (0.5, 1.0)):
				a, c = on(x, t0), on(x, t1)
				b.face([a - up * 0.2, c - up * 0.2, c + up * 0.05, a + up * 0.05], "concrete_dark", Vector((sx, 0, 0)))
		# The steep face: panes in a steel frame, many of them gone.
		f = Face((hw + 0.1, y1, h), (0, 1, 0), w + 0.2, RISE + 0.2)
		n = max(4, int(w / 1.1))
		pw = (w - 0.6) / n
		z0, zm, z1 = 0.35, RISE * 0.5 + 0.1, RISE - 0.15
		f.quad(b, 0.0, 0.0, f.width, f.height, 0.0, "metal")
		for i in range(n):
			x0 = 0.4 + pw * i
			for (za, zb) in ((z0, zm), (zm, z1)):
				f.quad(b, x0 + 0.03, za + 0.03, x0 + pw - 0.03, zb - 0.03, 0.01, "interior" if rng.random() < 0.3 else "glass")
			f.slab(b, x0 - 0.03, z0 - 0.05, x0 + 0.03, z1 + 0.05, 0.0, 0.06, "metal")
		for z in (z0, zm, z1):
			f.slab(b, 0.35, z - 0.03, f.width - 0.35, z + 0.03, 0.0, 0.08, "metal")
		f.slab(b, 0.0, RISE + 0.08, f.width, RISE + 0.26, 0.0, 0.14, "metal")
		# A gutter along each valley.
		b.box((-hw, y0 - 0.2, h), (hw, y0 + 0.2, h + 0.28), "metal", skip=("-z",))
