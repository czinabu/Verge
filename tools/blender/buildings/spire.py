"""The Concourse's spire: the ringed landmark at the heart of the deck
(Caleb's pick), a faceted glass-and-alloy needle near 300 m tall. An
octagon in plan all the way up, slim at the foot, swelling over the heads
of the people arriving round it and tapering to the top in straight runs,
eight raking fins round its foot, a lit cap and a mast on top.

The halo rings that float round it and the turning crest over its cap are
light, not geometry, and are drawn by the game (`worlds/plaza/plaza_dress.gd`
`spire_halos`); here each ring's height gets a collar of emitters on the
shaft, so the rings read as held by the spire.

The game's sizes, in its frame (x across, y up, z out of the front),
worked out once in `worlds/plaza/map.gd` `_style_features` and made solid
to the same numbers (`_style_solids`):
  w, d, h   the plinth's square, its top `h`.
  drum      [apothem, top]: the octagonal base over the plinth, where the
            game hangs its SAFE ZONE signs on the four faces square to
            the building's frame turned 45 degrees (the world's axes).
  shaft     [[y, apothem], ...]: the needle's octagon at each height, a
            straight taper between.
  collars   [[y, out], ...]: a lit collar 1.6 m tall at each halo's
            height, standing `out` past the shaft.
  fin       [[r, y], ...]: one fin's side profile, out from the axis (a
            convex outline from its inner foot, out along the deck, up its
            outer edge and back in at the top); one on every corner of the
            octagon, `FIN` thick.
  cap       [from, to, apothem]: the lit cap at the top of the shaft.
  mast      the mast's top.

An octagon here has its flats square to x and y, so it is the same octagon
in the building's frame and turned 45 degrees in the world's.
"""

import math

import concourse
from bkit import Builder
from mathutils import Vector

FIN = 0.6
## The glass between the corner ribs is set this far in from the alloy.
INSET = 0.12
## How far apart the steel mullion bands run up the glass.
BAND = 7.5


def corner(apothem: float, k: int, z: float) -> Vector:
	"""Corner `k` (0 to 7) of the octagon with `apothem`, at height `z`."""
	c = apothem / math.cos(math.pi / 8.0)
	a = math.pi / 8.0 + k * math.pi / 4.0
	return Vector((math.cos(a) * c, math.sin(a) * c, z))


def flat(k: int) -> Vector:
	"""The outward normal of flat `k`, between corners `k - 1` and `k`."""
	a = k * math.pi / 4.0
	return Vector((math.cos(a), math.sin(a), 0.0))


def build(name: str, w: float, d: float, h: float, drum: list = (4.4, 6.0), shaft: list = (), collars: list = (),
		fin: list = (), cap: list = (), mast: float = 0.0, seed: int = 0, **_parts):
	b = Builder(name)
	_plinth(b, w, d, h)
	_drum(b, h, float(drum[0]), float(drum[1]))
	for i in range(len(shaft) - 1):
		(z0, a0), (z1, a1) = shaft[i], shaft[i + 1]
		_run(b, float(z0), float(a0), float(z1), float(a1))
		if i > 0:
			_joint(b, float(z0), float(a0))
	for (z, out) in collars:
		_collar(b, float(z), _apothem(shaft, float(z)), float(out))
	for k in range(8):
		_fin(b, fin, k)
	_cap(b, *[float(v) for v in cap])
	if mast > float(cap[1]):
		b.cylinder((0, 0), 0.34, float(cap[1]), mast - 2.0, "metal", sides=8, radius_top=0.14)
		b.cylinder((0, 0), 0.24, mast - 2.0, mast, "trim", sides=8)
	return b.build()


def _apothem(shaft, z: float) -> float:
	for i in range(len(shaft) - 1):
		(z0, a0), (z1, a1) = shaft[i], shaft[i + 1]
		if z0 <= z <= z1:
			return a0 + (a1 - a0) * (z - z0) / (z1 - z0)
	return float(shaft[-1][1])


def _plinth(b, w, d, h) -> None:
	"""A square block of dark alloy, a lit line round its top edge."""
	hw, hd = w * 0.5, d * 0.5
	b.box((-hw, -hd, 0.0), (hw, hd, h), "concrete_dark", top="metal", skip=("-z",))
	b.box((-hw - 0.03, -hd - 0.03, h - 0.16), (hw + 0.03, hd + 0.03, h - 0.08), "trim", skip=("-z", "+z"))


def _prism(b, a0: float, z0: float, a1: float, z1: float, mat: str, top: str = None) -> None:
	"""An octagonal frustum from apothem `a0` at `z0` to `a1` at `z1`."""
	for k in range(8):
		p, q = corner(a0, k - 1, z0), corner(a0, k, z0)
		b.face([p, q, corner(a1, k, z1), corner(a1, k - 1, z1)], mat, flat(k))
	if top:
		b.face([corner(a1, k, z1) for k in range(8)], top, Vector((0, 0, 1)))


def _drum(b, z0, a, top) -> None:
	"""The base: alloy with a deep plate at its foot and a lit band round
	its top, the four faces the signs hang on left plain."""
	_prism(b, a, z0, a, top, "concrete")
	_prism(b, a + 0.15, z0, a + 0.15, z0 + 0.5, "concrete_dark", top="concrete_dark")
	_prism(b, a + 0.12, top - 0.7, a + 0.12, top - 0.4, "trim")
	_prism(b, a + 0.2, top - 0.4, a + 0.2, top, "concrete_dark", top="concrete_dark")


def _run(b, z0, a0, z1, a1) -> None:
	"""One straight run of the needle: on each flat, a sheet of glass set
	in between alloy margins, steel bands across it every `BAND` metres,
	and a lit rib up every corner."""
	for k in range(8):
		n = flat(k)
		lo = [corner(a0, k - 1, z0), corner(a0, k, z0)]
		hi = [corner(a1, k - 1, z1), corner(a1, k, z1)]
		# The face's frame: a margin of alloy down each side.
		def at(s: float, t: float, out: float = 0.0) -> Vector:
			left = lo[0].lerp(hi[0], t)
			right = lo[1].lerp(hi[1], t)
			return left.lerp(right, s) + n * out
		m = 0.16
		b.face([at(0, 0), at(m, 0), at(m, 1), at(0, 1)], "concrete", n)
		b.face([at(1 - m, 0), at(1, 0), at(1, 1), at(1 - m, 1)], "concrete", n)
		# The glass, a little in, with its reveals.
		b.face([at(m, 0, -INSET), at(1 - m, 0, -INSET), at(1 - m, 1, -INSET), at(m, 1, -INSET)], "glass", n)
		for (s0, s1) in ((m, m), (1 - m, 1 - m)):
			b.face([at(s0, 0), at(s0, 1), at(s1, 1, -INSET), at(s1, 0, -INSET)], "concrete_dark", n)
		# Steel bands across the glass, a lit one every third.
		count = max(1, int((z1 - z0) / BAND))
		for j in range(1, count):
			t = j / count
			dt = 0.22 / (z1 - z0)
			mat = "trim" if j % 3 == 0 else "metal"
			b.face([at(m, t - dt, -INSET + 0.06), at(1 - m, t - dt, -INSET + 0.06), at(1 - m, t + dt, -INSET + 0.06),
					at(m, t + dt, -INSET + 0.06)], mat, n)
	# The lit ribs up the corners, standing a hand proud.
	for k in range(8):
		p = corner(a0 + 0.06, k, z0)
		q = corner(a1 + 0.06, k, z1)
		concourse.beam(b, p, q, Vector((-p.y, p.x, 0.0)), 0.16, 0.16, "trim")


def _joint(b, z, a) -> None:
	"""Where two runs meet: a dark alloy band round the shaft."""
	_prism(b, a + 0.14, z - 0.5, a + 0.14, z + 0.5, "concrete_dark", top="concrete_dark")
	_prism(b, a + 0.16, z - 0.06, a + 0.16, z + 0.06, "trim")


def _collar(b, z, a, out) -> None:
	"""A halo's collar: dark alloy, a ring of lit emitters round its
	middle, sloped caps above and below so it reads as part of the
	needle."""
	r = a + out
	_prism(b, a, z - 1.4, r, z - 0.8, "concrete")
	_prism(b, r, z - 0.8, r, z + 0.8, "concrete_dark")
	_prism(b, r + 0.04, z - 0.25, r + 0.04, z + 0.25, "trim")
	_prism(b, r, z + 0.8, a, z + 1.4, "concrete")
	# Emitter pods on the flats, glowing.
	for k in range(8):
		n = flat(k)
		c = n * (r + 0.18) + Vector((0, 0, z))
		side = Vector((-n.y, n.x, 0.0))
		b.face([c - side * 0.35 - Vector((0, 0, 0.5)), c + side * 0.35 - Vector((0, 0, 0.5)),
				c + side * 0.35 + Vector((0, 0, 0.5)), c - side * 0.35 + Vector((0, 0, 0.5))], "trim", n)


def _fin(b, profile, k) -> None:
	"""A raking fin on corner `k`: the side profile swept `FIN` thick,
	its outer edge lit."""
	a = math.pi / 8.0 + k * math.pi / 4.0
	out = Vector((math.cos(a), math.sin(a), 0.0))
	side = Vector((-out.y, out.x, 0.0))
	pts = [out * float(r) + Vector((0, 0, float(y))) for (r, y) in profile]
	half = FIN * 0.5
	left = [p + side * half for p in pts]
	right = [p - side * half for p in pts]
	b.face(left, "concrete", side)
	b.face(list(reversed(right)), "concrete", -side)
	n = len(pts)
	for i in range(n):
		j = (i + 1) % n
		edge = pts[j] - pts[i]
		normal = edge.cross(side)
		mid = (pts[i] + pts[j]) * 0.5
		if normal.dot(mid - sum(pts, Vector()) / n) < 0.0:
			normal = -normal
		b.face([left[i], left[j], right[j], right[i]], "concrete_dark", normal)
	# The lit line up its outer edge: the profile runs from its inner foot,
	# out along the deck, up the outer edge and back in at the top, so the
	# outer edge runs from its third point to its second last.
	for i in range(2, n - 2):
		a, c = pts[i] + out * 0.05, pts[i + 1] + out * 0.05
		concourse.beam(b, a, c, side, 0.14, 0.14, "trim")


def _cap(b, z0, z1, a) -> None:
	"""The cap at the top of the needle: a dark crown, lit through its
	middle, where the crest turns over it."""
	_prism(b, a * 0.8, z0 - 1.0, a, z0, "concrete")
	_prism(b, a, z0, a, z1, "glass_lit")
	for k in range(8):
		c0 = corner(a + 0.05, k, z0)
		concourse.beam(b, c0, corner(a + 0.05, k, z1), Vector((-c0.y, c0.x, 0.0)), 0.14, 0.14, "metal")
	_prism(b, a + 0.1, z1 - 0.3, a + 0.1, z1, "concrete_dark", top="concrete_dark")
	_prism(b, a + 0.12, z1 - 0.2, a + 0.12, z1 - 0.12, "trim")
