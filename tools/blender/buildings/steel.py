"""The Works' steel: the catwalks along both sides of its street, the
gantries across it, the stairs up out of the alleys, the crane astride the
crossroads and the girder that came down. One model for all of it, standing
where the game's solid boxes do (`map.gd` `_works_steel`).

Every list is in the game's axes, metres, from the crossroads at the street's
level: `decks` (x0, x1, z0, z1) with their top at `deck`; `rails` (x0, z0,
x1, z1) along a deck's edge; `stairs` (side, foot x, top x, z, width);
`legs` and `beams` and the `trolley` as boxes (x0, y0, z0, x1, y1, z1);
`girder` (centre x, y, z, size x, y, z, turn about y).

What can be stood behind or walked on is closed steel, filling its box: a
bullet the box stops never seems to stop in the air.
"""

import math
import random

from mathutils import Matrix, Vector

import weathered as wx
from bkit import UP

THICK = 0.4


def build(name: str, deck: float, decks: list, rails: list, stairs: list, legs: list, beams: list, trolley: list, girder: list,
		seed: int = 0, **_size):
	rng = random.Random(seed)
	b = wx.Weathered(name, seed + 1)
	for r in decks:
		_deck(b, r[0], r[1], -r[3], -r[2], deck, rng)
	for r in rails:
		_rail(b, Vector((r[0], -r[1], deck)), Vector((r[2], -r[3], deck)), rng)
	for s in stairs:
		_stair(b, *s, deck, rng)
	for box in legs:
		lo, hi = _box(box)
		wx.plated(b, lo, hi, 2, 2.0)
		at = (lo + hi) * 0.5
		# A footing it is bolted to, and a teal band as the halls wear.
		wide = (hi.x - lo.x) * 0.5 + 0.22
		b.chunk((at.x, at.y, 0.12), (wide * 2.0, wide * 2.0, 0.55), 0.0, "concrete_dark")
		for (z0, z1) in ((6.85, 7.15),):
			b.box((lo.x - 0.05, lo.y - 0.05, z0), (hi.x + 0.05, hi.y + 0.05, z1), "trim")
	for box in beams:
		lo, hi = _box(box)
		wx.plated(b, lo, hi, 0, 1.7)
		# Striped along its web, lengths of it worn away.
		x = lo.x + 0.3
		while x < hi.x - 0.5:
			end = min(hi.x - 0.3, x + rng.uniform(1.4, 2.4))
			if rng.random() < 0.8:
				z = (lo.z + hi.z) * 0.5
				b.box((x, lo.y - 0.03, z - 0.22), (end, hi.y + 0.03, z + 0.22), "hazard")
			x = end + 0.02
		# The rail the trolley runs on.
		b.box((lo.x, (lo.y + hi.y) * 0.5 - 0.06, hi.z), (hi.x, (lo.y + hi.y) * 0.5 + 0.06, hi.z + 0.14), "metal")
	_trolley(b, trolley, rng)
	_fallen(b, girder, rng)
	return b.build()


def _box(r: list) -> tuple:
	return Vector((r[0], -r[5], r[1])), Vector((r[3], -r[2], r[4]))


def _deck(b, x0, x1, y0, y1, top, rng) -> None:
	"""A walkway: plates on joists between two channels."""
	along = 1 if y1 - y0 > x1 - x0 else 0
	lo, hi = (y0, y1) if along else (x0, x1)
	side0, side1 = (x0, x1) if along else (y0, y1)

	def box(a0, s0, z0, a1, s1, z1, mat="metal", skip=()):
		p, q = ((s0, a0, z0), (s1, a1, z1)) if along else ((a0, s0, z0), (a1, s1, z1))
		b.box(p, q, mat, skip)

	# The plates: each its own, some lifted at an edge, all closed below.
	a = lo
	while a < hi - 0.01:
		end = min(hi, a + 1.5)
		if hi - end < 0.4:
			end = hi
		box(a + 0.008, side0, top - 0.05, end - 0.008, side1, top - rng.uniform(0.0, 0.015))
		a = end
	box(lo, side0 + 0.02, top - 0.1, hi, side1 - 0.02, top - 0.05)
	# Channels down both edges, joists across, a bracing X now and then.
	for (s, t) in ((side0, 1.0), (side1, -1.0)):
		box(lo, min(s, s + t * 0.05), top - THICK, hi, max(s, s + t * 0.05), top - 0.05)
		for z in (top - THICK, top - 0.1):
			box(lo, min(s, s + t * 0.14), z, hi, max(s, s + t * 0.14), z + 0.04)
	n = max(1, round((hi - lo) / 1.5))
	for k in range(n + 1):
		a = min(max(lo + (hi - lo) * k / n, lo + 0.05), hi - 0.05)
		box(a - 0.05, side0, top - THICK + 0.05, a + 0.05, side1, top - 0.05)
		if k < n and k % 2 == 0:
			c = lo + (hi - lo) * (k + 1) / n
			for (s, t) in ((side0, side1), (side1, side0)):
				p, q = (Vector((s, a, top - 0.3)), Vector((t, c, top - 0.3))) if along else (Vector((a, s, top - 0.3)), Vector((c, t, top - 0.3)))
				b.tube([p, q], 0.025, "metal", 3)


def _rail(b, p, q, rng) -> None:
	"""A handrail and its knee rail on posts, a striped kick plate at its
	foot; a length of it here and there is bent out, and some plate gone."""
	run = (q - p).length
	if run < 0.2:
		return
	d = (q - p) / run
	n = Vector((-d.y, d.x, 0))
	posts = max(1, round(run / 2.0))
	step = run / posts
	lean = [rng.uniform(-0.03, 0.03) if rng.random() < 0.8 else rng.uniform(-0.14, 0.14) for _i in range(posts + 1)]
	heads = []
	for i in range(posts + 1):
		foot = p + d * step * i
		heads.append((foot, foot + n * lean[i] + UP * 1.05))
		b.tube([foot, heads[-1][1]], 0.028, "metal", 4)
		b.box((foot.x - 0.07, foot.y - 0.07, foot.z), (foot.x + 0.07, foot.y + 0.07, foot.z + 0.02), "metal")
	b.soft = True
	for (t, r) in ((1.0, 0.03), (0.52, 0.022)):
		pts = []
		for i in range(posts + 1):
			pts.append(heads[i][0].lerp(heads[i][1], t))
			if i < posts:
				knock = rng.uniform(-0.16, 0.16) if rng.random() < 0.15 else 0.0
				pts.append((heads[i][0].lerp(heads[i][1], t) + heads[i + 1][0].lerp(heads[i + 1][1], t)) * 0.5 + n * knock - UP * abs(knock) * 0.5)
		b.tube(pts, r, "metal", 6)
	b.soft = False
	for i in range(posts):
		if rng.random() < 0.1:
			continue
		a, c = p + d * (step * i + 0.02), p + d * (step * (i + 1) - 0.02)
		w = n * 0.012
		tip = UP * 0.26
		sag = n * (rng.uniform(-0.05, 0.05) if rng.random() < 0.2 else 0.0)
		for s in (1.0, -1.0):
			b.face([a + w * s, c + w * s, c + w * s + tip + sag, a + w * s + tip], "hazard", n * s)
		b.face([a + w + tip, c + w + tip + sag, c - w + tip + sag, a - w + tip], "hazard", UP)


def _stair(b, side, foot, top_x, z, wide, deck, rng) -> None:
	"""A flight between two stringers, over the game's sloping slab: its
	treads' edges lie on the slope you walk."""
	y = -z
	rise = deck
	n = round(rise / 0.22)
	go = (top_x - foot) / n
	slope = Vector((top_x - foot, 0, rise)).normalized()
	up = Vector((-slope.z * (1 if slope.x > 0 else -1), 0, abs(slope.x)))
	p, q = Vector((foot, y, 0.0)), Vector((top_x, y, deck))
	for s in (-1.0, 1.0):
		w0, w1 = s * wide * 0.5, s * (wide * 0.5 - 0.06)
		a0, a1 = Vector((0, w0, 0)), Vector((0, w1, 0))
		lo, hi = -up * 0.36, up * 0.06
		c = [p + a0 + lo, q + a0 + lo, q + a0 + hi, p + a0 + hi]
		e = [p + a1 + lo, q + a1 + lo, q + a1 + hi, p + a1 + hi]
		b.face(c, "metal", Vector((0, s, 0)))
		b.face(e, "metal", Vector((0, -s, 0)))
		b.face([c[2], c[3], e[3], e[2]], "metal", up)
		b.face([c[0], c[1], e[1], e[0]], "metal", -up)
		# Its handrail.
		b.soft = True
		b.tube([p + a0 * 0.96 + UP * 1.0, q + a0 * 0.96 + UP * 1.0], 0.03, "metal", 6)
		b.tube([p + a0 * 0.96 + UP * 0.55, q + a0 * 0.96 + UP * 0.55], 0.022, "metal", 6)
		b.soft = False
		for k in range(8):
			at = p.lerp(q, (k + 0.15) / 7.6 if k < 7 else 0.985) + a0 * 0.96
			b.tube([at, at + UP * 1.0], 0.026, "metal", 4)
	# The slab's underside, closed, and the treads over it.
	h = Vector((0, wide * 0.5 - 0.06, 0))
	for (o, face) in ((-up * 0.34, -up), (-up * 0.12, up)):
		b.face([p - h + o, q - h + o, q + h + o, p + h + o], "metal", face)
	for k in range(n):
		x = foot + go * (k + 0.5)
		t = rise * (k + 0.5) / n + 0.12
		half = abs(go) * 0.56
		b.box((x - half, y - wide * 0.5 + 0.06, t - 0.035), (x + half, y + wide * 0.5 - 0.06, t), "metal")
		edge = x - half if go > 0 else x + half
		b.box((edge - 0.02, y - wide * 0.5 + 0.06, t - 0.07), (edge + 0.02, y + wide * 0.5 - 0.06, t + 0.004), "hazard" if k in (0, n - 1) else "metal")


def _trolley(b, r, rng) -> None:
	"""The crane's winch house slung between its beams, the cable and the
	striped hook block still hanging over the crossroads."""
	lo, hi = _box(r)
	wx.plated(b, lo, hi, 1, 1.4)
	c = (lo + hi) * 0.5
	b.box((lo.x + 0.4, c.y - 1.2, hi.z), (hi.x - 0.4, c.y + 1.2, hi.z + 0.7), "metal")
	b.cylinder((c.x, c.y), 0.3, hi.z + 0.7, hi.z + 1.0, "metal", sides=10)
	hook = 8.2
	for s in (-0.16, 0.16):
		b.tube([(c.x + s, c.y, lo.z), (c.x + s * 0.8, c.y, hook + 0.45)], 0.025, "metal", 4)
	b.box((c.x - 0.42, c.y - 0.16, hook - 0.35), (c.x + 0.42, c.y + 0.16, hook + 0.45), "hazard")
	for s in (-0.19, 0.19):
		b.box((c.x - 0.48, c.y + s - 0.03, hook - 0.42), (c.x + 0.48, c.y + s + 0.03, hook + 0.5), "metal")
	pts = [Vector((c.x, c.y, hook - 0.35)), Vector((c.x, c.y, hook - 0.65))]
	for i in range(6):
		a = math.pi * (0.5 - i * 0.28)
		pts.append(Vector((c.x + math.cos(a) * 0.26, c.y, hook - 0.92 + math.sin(a) * 0.26)))
	b.tube(pts, 0.06, "metal", 6)


def _fallen(b, g, rng) -> None:
	"""The girder that came down across the street, its torn end curling and
	ash banked along it."""
	(x, y, z, sx, sy, sz, turn) = g
	first = len(b.verts)
	wx.plated(b, (-sx * 0.5, -sz * 0.5, -sy * 0.5), (sx * 0.5, sz * 0.5, sy * 0.5), 1, 1.5)
	for _i in range(5):
		u = rng.uniform(-sx * 0.45, sx * 0.45)
		v = rng.uniform(-sy * 0.4, sy * 0.45)
		bend = Vector((rng.uniform(-0.3, 0.3), 0, rng.uniform(-0.2, 0.4)))
		at = Vector((u, sz * 0.5, v))
		b.tube([at, at + Vector((0, 0.3, 0)) + bend * 0.3, at + Vector((0, 0.5, 0)) + bend], 0.035, "metal", 4)
	place = Matrix.Translation(Vector((x, -z, y))) @ Matrix.Rotation(turn, 4, "Z")
	for i in range(first, len(b.verts)):
		b.verts[i] = place @ b.verts[i]
	for _i in range(16):
		s = rng.uniform(0.12, 0.4)
		at = place @ Vector((rng.choice((-1, 1)) * (sx * 0.5 + rng.uniform(0.0, 0.35)), rng.uniform(-sz, sz) * 0.5, 0))
		b.chunk((at.x, at.y, s * 0.2), (s * 1.3, s, s * 0.8), rng.uniform(0, math.tau), "concrete_dark", rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4))
