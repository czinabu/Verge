"""A factory hall of the Works: `depth` across (x), `length` along the street
(y), `height` up, its collision box's size in the game. `side` 1 stands it
east of the street (its street front faces -x), -1 west (front faces +x).

The street front is steel-framed: I-beam columns every bay, roller shutters
and a steel door at street level under the catwalk (`deck` up), ribbon
windows in steel mullions above, the world's trim band under the cornice.
The back and ends are plain concrete with piers and a row of high windows.
A sawtooth roof (`roof` "saw") is modelled on the game's solid teeth
(`map.gd` `_add_sawtooth`, rising toward +y here, -z in the game) with
glazing in each steep face; a flat roof gets a low lip and skylights.
"""

import math
import random

from bkit import Builder, Face, box_faces, craters, joints, lamp, parapet, pipe, ring, window
from mathutils import Vector

SUNK = 1.5
## The game's sawtooth: a tooth every `PITCH` metres of length, `RISE` high.
PITCH = 6.0
RISE = 2.4
BAY = 6.0


def _shutter(b, f: Face, x0, z0, x1, z1, rng):
	"""A roller shutter in a recess, ribbed, with striped jambs; one in
	three is wrenched half open on the dark inside."""
	depth = 0.35
	if rng.random() < 0.33:
		gap = (z1 - z0) * rng.uniform(0.25, 0.45)
		f.recess(b, x0, z0, x1, z1, depth, "metal")
		# The dark under the lifted door, set in front of the shutter.
		f.quad(b, x0, z0, x1, z0 + gap, -depth + 0.02, "interior")
		z_ribs = z0 + gap
	else:
		f.recess(b, x0, z0, x1, z1, depth, "metal")
		z_ribs = z0
	z = z_ribs + 0.2
	while z < z1 - 0.2:
		f.slab(b, x0, z, x1, z + 0.06, -depth, -depth + 0.05, "metal")
		z += 0.32
	# The box the shutter rolls into, and striped jambs.
	f.slab(b, x0 - 0.1, z1, x1 + 0.1, z1 + 0.45, 0.0, 0.3, "metal")
	for x in (x0 - 0.25, x1):
		f.slab(b, x, z0, x + 0.25, z1, 0.0, 0.06, "hazard")


def _column(b, f: Face, x, z0, z1):
	"""An I-beam column standing out of the face."""
	f.slab(b, x - 0.22, z0, x + 0.22, z1, 0.0, 0.06, "metal")
	f.slab(b, x - 0.05, z0, x + 0.05, z1, 0.06, 0.34, "metal")
	f.slab(b, x - 0.2, z0, x + 0.2, z1, 0.34, 0.4, "metal")


def build(name: str, depth: float, length: float, height: float, side: float = 1.0, roof: str = "flat",
		deck: float = 6.0, seed: int = 0):
	rng = random.Random(seed)
	b = Builder(name)
	w, d, h = depth, length, height
	faces = box_faces(w, d, h + SUNK, -SUNK)
	street = "-x" if side > 0 else "+x"
	for key, f in faces.items():
		holes = []
		if key == street:
			bays = max(2, round(f.width / BAY))
			bay = f.width / bays
			for i in range(bays + 1):
				_column(b, f, min(max(bay * i, 0.25), f.width - 0.25), 0.0, h + SUNK - 0.35)
			for i in range(bays):
				x0 = bay * i + 0.6
				x1 = bay * (i + 1) - 0.6
				cx = (x0 + x1) * 0.5
				# Street level, under the catwalk: shutters, or a door and a window.
				if i % 2 == 0 or rng.random() < 0.3:
					sw = min(4.6, x1 - x0 - 0.6)
					_shutter(b, f, cx - sw * 0.5, SUNK, cx + sw * 0.5, SUNK + min(4.4, deck - 1.2), rng)
					holes.append((cx - sw * 0.5, SUNK, cx + sw * 0.5, SUNK + min(4.4, deck - 1.2)))
				else:
					f.recess(b, x0 + 0.4, SUNK, x0 + 1.6, SUNK + 2.3, 0.3, "metal")
					holes.append((x0 + 0.4, SUNK, x0 + 1.6, SUNK + 2.3))
					holes.append(window(b, f, x0 + 2.4, SUNK + 1.2, x1 - 0.4, SUNK + 3.0, rng, lit=0.1, blown=0.2))
				# Above the deck: ribbon windows, two rows on a tall hall.
				top = SUNK + h - 1.7
				bottom = SUNK + deck + 0.9
				rows = 2 if top - bottom > 5.5 else 1
				row_h = min(2.3, (top - bottom) / rows - 0.8)
				for r in range(rows):
					z0 = bottom + r * (top - bottom) / rows + 0.2
					if row_h > 0.8:
						holes.append(window(b, f, x0 + 0.15, z0, x1 - 0.15, z0 + row_h, rng,
								lit=0.16, blown=0.25, depth=0.22, mullions=max(2, int((x1 - x0) / 1.3))))
		else:
			# Plain concrete: piers each bay and a row of high windows; an
			# end wall gets a bricked-up loading door.
			bays = max(1, round(f.width / BAY))
			bay = f.width / bays
			for i in range(1, bays):
				f.slab(b, bay * i - 0.35, 0.0, bay * i + 0.35, SUNK + h - 0.4, 0.0, 0.25, "concrete")
			for i in range(bays):
				cx = bay * (i + 0.5)
				z0 = SUNK + h - 3.6
				if h > 7.0 and rng.random() < 0.8:
					holes.append(window(b, f, cx - 1.1, z0, cx + 1.1, z0 + 1.1, rng, lit=0.04, blown=0.25, depth=0.22))
			# A second row lower down on a tall hall.
			if h > 11.0:
				for i in range(bays):
					cx = bay * (i + 0.5)
					z0 = SUNK + deck + 0.8
					if rng.random() < 0.6:
						holes.append(window(b, f, cx - 0.9, z0, cx + 0.9, z0 + 1.3, rng, lit=0.05, blown=0.3, depth=0.22))
			if key in ("-y", "+y") and f.width > 9.0 and rng.random() < 0.7:
				cx = f.width * rng.uniform(0.35, 0.65)
				if any(hx0 - 2.4 < cx < hx1 + 2.4 for (hx0, hz0, hx1, hz1) in holes if hz0 < SUNK + 4.5):
					cx = f.width * 0.5
				f.recess(b, cx - 2.0, SUNK, cx + 2.0, SUNK + 4.0, 0.12, "concrete_dark")
				f.slab(b, cx - 2.3, SUNK + 4.0, cx + 2.3, SUNK + 4.4, 0.0, 0.2, "concrete")
				lamp(b, f, cx, SUNK + 4.9)
				holes.append((cx - 2.0, SUNK, cx + 2.0, SUNK + 4.0))
			else:
				# A steel door with its lamp.
				cx = f.width * rng.uniform(0.25, 0.75)
				f.recess(b, cx - 0.6, SUNK, cx + 0.6, SUNK + 2.3, 0.25, "metal")
				lamp(b, f, cx, SUNK + 2.7)
				holes.append((cx - 0.6, SUNK, cx + 0.6, SUNK + 2.3))
			craters(b, f, holes, rng.choice((1, 1, 2)), rng, SUNK + 1.0, SUNK + h - 1.6)
			# Precast panels: a joint every 3 m and at the deck.
			xs = [x for x in (3.0 * k for k in range(1, int(f.width / 3.0) + 1)) if 0.5 < x < f.width - 0.5
					and all(abs(x - bay * i) > 0.6 for i in range(1, bays))]
			joints(b, f, xs, [SUNK + deck * 0.5, SUNK + deck + 3.2], holes, SUNK + 0.6, SUNK + h - 1.2)
			# A pipe along the back, at the height of a man's reach and more.
			if key not in ("-y", "+y"):
				pipe(b, f, 0.4, f.width - 0.4, SUNK + 3.6 + rng.uniform(0.0, 1.5))
		f.wall(b, holes, "concrete")
	# Plinth, the ledge at the deck, the trim band and the cornice.
	ring(b, w, d, -SUNK, 0.6, 0.1, "concrete_dark")
	ring(b, w, d, deck - 0.1, deck + 0.15, 0.1, "concrete_dark")
	ring(b, w, d, h - 1.15, h - 0.85, 0.08, "trim")
	ring(b, w, d, h - 0.35, h, 0.16, "concrete_dark")
	if roof == "saw":
		_sawtooth(b, w, d, h)
	else:
		b.box((-w * 0.5, -d * 0.5, h - 0.01), (w * 0.5, d * 0.5, h), "concrete_dark", skip=("-z", "-x", "+x", "-y", "+y"))
		# Only a low lip and flush skylights: the box under a hall's roof
		# is its only collision, so nothing on it may stand taller than
		# the walk-through check's skin (tests/collision_tests.gd).
		parapet(b, w, d, h, 0.24, rng, thick=0.3)
		_skylights(b, w, d, h)
	return b.build()


def _skylights(b, w, d, h):
	"""Glazed strips laid along a flat roof, set in low metal curbs."""
	rows = max(1, int(d / 5.0))
	for k in range(rows):
		y = -d * 0.5 + d * (k + 0.5) / rows
		x0, x1 = -w * 0.5 + 1.5, w * 0.5 - 1.5
		b.box((x0, y - 0.7, h), (x1, y + 0.7, h + 0.18), "metal", skip=("-z",))
		b.box((x0 + 0.12, y - 0.58, h + 0.18), (x1 - 0.12, y + 0.58, h + 0.2), "glass", skip=("-z",))


def _sawtooth(b, w, d, h):
	"""The teeth over the game's solid ones: each a slope from its low end
	up to a steep glazed face, the face's steel frame and the gutters."""
	teeth = max(int(d / PITCH), 1)
	step = d / teeth
	hw = w * 0.5
	for k in range(teeth):
		y0 = -d * 0.5 + k * step
		y1 = y0 + step
		# The slope, a little proud of the game's slab so it covers it.
		lo = Vector((0, y0, h + 0.2))
		hi = Vector((0, y1, h + RISE + 0.2))
		b.face([(-hw - 0.1, lo.y, lo.z), (hw + 0.1, lo.y, lo.z), (hw + 0.1, hi.y, hi.z), (-hw - 0.1, hi.y, hi.z)],
				"metal", Vector((0, -RISE, step)))
		# The ends of the slope, closing the triangle over the walls.
		for sx in (-1, 1):
			b.face([(sx * (hw + 0.1), y0, h), (sx * (hw + 0.1), y1, h), (sx * (hw + 0.1), y1, h + RISE + 0.2),
					(sx * (hw + 0.1), y0, h + 0.2)], "concrete", Vector((sx, 0, 0)))
		# The steep face: glazing in a steel frame.
		f = Face((hw + 0.1, y1, h), (0, 1, 0), w + 0.2, RISE + 0.2)
		holes = []
		panes = max(2, int(w / 2.2))
		pw = (w - 0.6) / panes
		for i in range(panes):
			x0 = 0.4 + pw * i + 0.06
			x1 = x0 + pw - 0.12
			f.recess(b, x0, 0.35, x1, RISE - 0.15, 0.06, "glass", reveal="metal")
			holes.append((x0, 0.35, x1, RISE - 0.15))
		f.wall(b, holes, "metal")
		# A gutter along each valley.
		b.box((-hw, y0 - 0.2, h), (hw, y0 + 0.2, h + 0.28), "metal", skip=("-z",))
