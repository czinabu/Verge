"""The wreck at Carrier Grave: a section of a fallen ship's hull, its tail
fin and a torn-off wing, each modelled round its solid box's middle at that
box's size (`map.gd` `_build_carrier`), which the game turns and tips.

A hull section (`build`, `w` across, `h` up, `d` along) is plated in
strakes over frames, with a row of ports down each side (a few still lit),
chamfered along the keel, armour plates, hatches and a turret ring on its
deck, and both ends torn open on the dark inside, girders sticking out and
the plating's edge ragged; a `burning` one glows in there. The fin and the
wing (`build_fin`, `build_wing`) are ribbed plates, torn at the root, with
the fleet's stripes.
"""

import math
import random

from bkit import Builder, Face, window
from mathutils import Vector

FRAME = 2.4


def build(name: str, w: float, h: float, d: float, burning: bool = False, seed: int = 0):
	rng = random.Random(seed)
	b = Builder(name)
	hw, hh, hd = w * 0.5, h * 0.5, d * 0.5
	keel = min(1.6, h * 0.18)
	# The cross-section, round the hull (x across, z up): chamfered at the
	# keel and a little at the deck's edge.
	section = [(-hw + keel, -hh), (hw - keel, -hh), (hw, -hh + keel), (hw, hh - 0.4), (hw - 0.4, hh),
			(-hw + 0.4, hh), (-hw, hh - 0.4), (-hw, -hh + keel)]
	n = len(section)
	for i in range(n):
		a = section[i]
		c = section[(i + 1) % n]
		mid = Vector(((a[0] + c[0]) * 0.5, 0, (a[1] + c[1]) * 0.5))
		out = Vector((c[1] - a[1], 0, -(c[0] - a[0]))).normalized()
		if out.dot(mid) < 0:
			out = -out
		if abs(a[0]) == hw and abs(c[0]) == hw:
			continue  # the flat sides are built with their ports below
		b.face([(a[0], -hd, a[1]), (c[0], -hd, c[1]), (c[0], hd, c[1]), (a[0], hd, a[1])],
				"metal", out)
	# The flat sides, with a row of ports.
	for sx in (-1, 1):
		z0, z1 = -hh + keel, hh - 0.4
		if sx > 0:
			f = Face((hw, -hd, z0), (1, 0, 0), d, z1 - z0)
		else:
			f = Face((-hw, hd, z0), (-1, 0, 0), d, z1 - z0)
		holes = []
		ports = int(d / 2.4)
		pz = (z1 - z0) * 0.68
		for k in range(ports):
			cx = (k + 0.5) * d / ports
			holes.append(window(b, f, cx - 0.35, pz, cx + 0.35, pz + 0.55, rng, lit=0.12, blown=0.25, depth=0.2, sill=False))
		f.wall(b, holes, "metal")
		# Strakes along and frames up, proud of the plating.
		for k in range(1, 4):
			z = (z1 - z0) * k / 4.0
			if abs(z - pz - 0.27) > 0.6:
				f.slab(b, 0.0, z - 0.05, d, z + 0.05, 0.0, 0.07, "metal")
		x = FRAME * 0.5
		while x < d:
			f.slab(b, x - 0.12, 0.0, x + 0.12, z1 - z0, 0.0, 0.16, "metal")
			x += FRAME
		# Rust and scorch on the plating.
		for _k in range(rng.randint(2, 4)):
			cx = rng.uniform(1.5, d - 1.5)
			cz = rng.uniform(0.5, (z1 - z0) * 0.5)
			sw = rng.uniform(1.0, 2.8)
			f.quad(b, cx - sw, cz, cx + sw, cz + rng.uniform(0.6, 1.6), 0.08, "rust")
	# The deck: armour plates, hatches and a turret's ring, all low.
	for _k in range(rng.randint(3, 5)):
		cx = rng.uniform(-hw + 1.5, hw - 1.5)
		cy = rng.uniform(-hd + 1.5, hd - 1.5)
		sx, sy = rng.uniform(1.5, 3.5), rng.uniform(1.5, 3.5)
		b.box((cx - sx * 0.5, cy - sy * 0.5, hh), (cx + sx * 0.5, cy + sy * 0.5, hh + 0.12), "metal", skip=("-z",))
	for _k in range(2):
		cx = rng.uniform(-hw + 2, hw - 2)
		cy = rng.uniform(-hd + 2, hd - 2)
		b.box((cx - 0.6, cy - 0.6, hh), (cx + 0.6, cy + 0.6, hh + 0.3), "metal", top="concrete_dark", skip=("-z",))
	b.cylinder((rng.uniform(-1, 1), rng.uniform(-hd * 0.4, hd * 0.4)), 2.0, hh, hh + 0.45, "metal", sides=16, top="concrete_dark")
	# Both ends torn open.
	for e in (-1, 1):
		_torn_end(b, section, e * hd, e, burning, rng)
	return b.build()


def _torn_end(b, section, y, e, burning, rng):
	"""A hull's end ripped open: a ring of ragged plating round the dark
	inside set back a little, and girders sticking out of it."""
	inset = 1.4
	yb = y - e * inset
	# The inside, a dark cap set back.
	pts = [Vector((p[0] * 0.92, yb, p[1] * 0.92)) for p in section]
	b.face(pts, "interior", Vector((0, e, 0)))
	if burning:
		# The fire inside: a ragged glow low in the dark.
		lo = section[0][1] * 0.9
		hi = section[4][1] * 0.1
		xs = [section[1][0] * 0.8 * (2.0 * k / 7.0 - 1.0) for k in range(8)]
		top = [Vector((x, yb + e * 0.05, rng.uniform(lo * 0.3, hi))) for x in xs]
		base = Vector((0.0, yb + e * 0.05, lo))
		for i in range(len(top) - 1):
			b.face([base, top[i], top[i + 1]], "glow", Vector((0, e, 0)))
	n = len(section)
	for i in range(n):
		a = section[i]
		c = section[(i + 1) % n]
		# The plating's inner face back to the cap.
		b.face([(a[0], y, a[1]), (c[0], y, c[1]), (c[0] * 0.92, yb, c[1] * 0.92), (a[0] * 0.92, yb, a[1] * 0.92)],
				"interior", Vector((-(a[0] + c[0]), 0, -(a[1] + c[1]))))
		# Ragged teeth of plating past the end.
		teeth = 3
		for t in range(teeth):
			p0 = Vector(a).lerp(Vector(c), t / teeth)
			p1 = Vector(a).lerp(Vector(c), (t + 1) / teeth)
			tip = (p0 + p1) * 0.5
			reach = rng.uniform(0.15, 0.65)
			b.face([(p0.x, y, p0.y), (p1.x, y, p1.y), (tip.x, y + e * reach, tip.y)], "metal",
					Vector((tip.x, 0, tip.y)))
			b.face([(p0.x, y, p0.y), (p1.x, y, p1.y), (tip.x, y + e * reach, tip.y)], "metal",
					-Vector((tip.x, 0, tip.y)))
	# Girders sticking out of the break.
	for _k in range(rng.randint(2, 4)):
		x = rng.uniform(-section[1][0], section[1][0])
		z = rng.uniform(section[0][1] * 0.6, section[4][1] * 0.8)
		length = rng.uniform(0.8, 1.9)
		b.turned_box(Vector((x, y - e * inset + e * length * 0.5, z)), (0.3, length, 0.45), rng.uniform(-0.3, 0.3),
				"metal", pitch=rng.uniform(-0.25, 0.25))


def build_fin(name: str, w: float, h: float, d: float, seed: int = 0):
	"""The tail fin: `w` thick, `h` tall, `d` long; a plate ribbed both
	sides, a stripe band, a lamp at its top and its foot torn."""
	rng = random.Random(seed)
	b = Builder(name)
	hw, hh, hd = w * 0.5, h * 0.5, d * 0.5
	b.box((-hw, -hd, -hh), (hw, hd, hh), "metal")
	for sx in (-1, 1):
		x0, x1 = sorted((sx * hw, sx * (hw + 0.1)))
		for k in range(1, int(h / 2.6)):
			z = -hh + k * h / int(h / 2.6)
			b.box((x0, -hd, z - 0.1), (x1, hd, z + 0.1), "metal")
		for y in (-hd * 0.5, 0.0, hd * 0.5):
			b.box((x0, y - 0.15, -hh), (x1, y + 0.15, hh), "metal")
		b.box((min(x0, x1 - 0.02), -hd, hh - 4.0), (x1 + sx * 0.02 if sx > 0 else x1, hd, hh - 2.6), "hazard")
		b.box((x0, -hd, -hh + 1.0), (x1, hd, -hh + 3.5), "rust")
	b.box((-0.3, -0.3, hh), (0.3, 0.3, hh + 0.4), "glow")
	return b.build()


def build_wing(name: str, w: float, h: float, d: float, seed: int = 0):
	"""A wing torn off and dug in: `w` wide, `h` thick, `d` long; a plate
	with spars along its top, flap gaps near its trailing edge and its root
	(the +y end) ragged."""
	rng = random.Random(seed)
	b = Builder(name)
	hw, hh, hd = w * 0.5, h * 0.5, d * 0.5
	b.box((-hw, -hd, -hh), (hw, hd, hh), "metal")
	for x in (-hw * 0.6, 0.0, hw * 0.6):
		b.box((x - 0.12, -hd, hh), (x + 0.12, hd, hh + 0.12), "metal")
	for k in range(int(d / 3.0)):
		y = -hd + 1.5 + k * 3.0
		b.box((hw - 1.4, y - 1.2, hh), (hw - 0.2, y + 1.2, hh + 0.04), "concrete_dark")
	b.box((-hw, -hd, hh), (hw, -hd + 2.0, hh + 0.03), "hazard")
	for x in range(int(w)):
		x0 = -hw + x * w / int(w)
		b.face([(x0, hd, hh), (x0 + w / int(w), hd, hh), (x0 + w / int(w) * 0.5, hd + rng.uniform(0.3, 0.7), 0.0)], "metal", Vector((0, 0, 1)))
	return b.build()
