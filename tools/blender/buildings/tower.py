"""One of the Concourse's near towers: a slim glass tower stepping in as it
climbs, over a clad podium that carries a landing deck (the game builds the
deck, its struts and the skybridges). The front faces -y (the game's +z),
toward the plaza.

The game's sizes, in its frame (x across, y up, z out of the front):
  tiers  [[side, from, to], ...]: square tiers, the first `w` across from
         the deck to `h`, the rest set back over it (solid to the same
         sizes, `worlds/plaza/map.gd` `_style_solids`).
  podium the podium's top, under the landing deck.
  crown  [kind, height] over the top tier:
           lantern  a lit glass lantern between corner posts, capped;
           spire    a pyramid in steel with lit edges.
  mast   the mast's top, over the crown.

The tower's glass is one sheet a face recessed between corner piers; the
game draws it with the megacity's window shader (`glass`), so its floors
light from the world position like the city round it. Each tower is one of
a kind by its `style`, what stands over that glass:
  fins     steel fins up every face.
  bands    deep alloy spandrels every few floors, lit along their noses.
  diagrid  a steel lattice of diagonals across each face.
"""

import math
import random

import concourse
from bkit import Builder, box_faces, joints
from mathutils import Vector

PIER = 0.55


def build(name: str, w: float, d: float, h: float, storey: float = 4.0, style: str = "fins", seed: int = 0,
		front: str = "-y", tiers: list = (), podium: float = 14.5, crown: list = ("lantern", 8.0), mast: float = 0.0,
		**_parts):
	rng = random.Random(seed)
	b = Builder(name)
	_podium(b, w, podium, front)
	for k, (side, y0, y1) in enumerate(tiers):
		y0 = max(y0, podium) if k == 0 else y0
		_tier(b, side, y0, y1, style, k == len(tiers) - 1)
	side, _, top = tiers[-1]
	_crown(b, side, top, crown, mast)
	return b.build()


def _podium(b, w, top, front) -> None:
	"""The clad foot up to the deck: alloy panels, a lit portal on the
	plaza side and tall slots lit from within on the others."""
	rng = random.Random(7)
	faces = box_faces(w, w, top)
	for key, f in faces.items():
		mid = f.width * 0.5
		holes = []
		if key == front:
			f.recess(b, mid - 1.8, 0.4, mid + 1.8, 6.0, 0.4, "glass_lit")
			holes.append((mid - 1.8, 0.4, mid + 1.8, 6.0))
			f.slab(b, mid - 2.1, 6.0, mid + 2.1, 6.35, 0.0, 0.3, "metal")
			f.slab(b, mid - 1.9, 5.97, mid + 1.9, 6.0, 0.05, 0.28, "glow")
			for x in (mid - 2.1, mid + 1.98):
				concourse.seam(b, f, x, 0.4, x + 0.12, 6.0)
		else:
			for x in (mid - 2.4, mid + 1.8):
				holes.append(concourse.curtain(b, f, x, 2.0, x + 0.6, top - 2.5, rng, 40.0, pane=0.6, depth=0.2,
						lit=0.9))
		joints(b, f, [f.width * t for t in (0.2, 0.8)], [3.0, 7.5, 11.0], holes, 0.4, top - 1.0)
		f.wall(b, holes, "concrete", z_from=0.4, z_to=top)
		f.slab(b, -0.08, 0.0, f.width + 0.08, 0.4, 0.0, 0.08, "concrete_dark")
		f.slab(b, -0.08, top - 1.0, f.width + 0.08, top, 0.0, 0.1, "concrete_dark")
	concourse.corners(b, faces, top - 1.0, 0.4)


def _tier(b, side, y0, y1, style, last) -> None:
	faces = box_faces(side, side, y1)
	for key, f in faces.items():
		hole = (PIER, y0 + 0.3, f.width - PIER, y1 - 0.8)
		f.recess(b, *hole, 0.35, "glass")
		STYLES[style](b, f, hole)
		f.wall(b, [hole], "concrete", z_from=y0, z_to=y1)
		# A dark cap band at the top, lit along its foot.
		f.slab(b, -0.12, y1 - 0.8, f.width + 0.12, y1, 0.0, 0.18, "concrete_dark")
		f.slab(b, -0.12, y1 - 0.74, f.width + 0.12, y1 - 0.66, 0.18, 0.2, "trim")
	concourse.corners(b, faces, y1 - 0.8, y0)
	# Its roof, where the tier above steps in (or the crown stands).
	hs = side * 0.5
	b.face([(-hs, -hs, y1), (hs, -hs, y1), (hs, hs, y1), (-hs, hs, y1)], "concrete_dark", (0, 0, 1))


def _fins(b, f, hole) -> None:
	x0, z0, x1, z1 = hole
	n = max(2, round((x1 - x0) / 1.4))
	for i in range(1, n):
		x = x0 + (x1 - x0) * i / n
		f.slab(b, x - 0.07, z0, x + 0.07, z1, -0.35, 0.45, "metal")


def _bands(b, f, hole) -> None:
	x0, z0, x1, z1 = hole
	z = z0 + 12.0
	while z < z1 - 3.0:
		f.slab(b, x0, z - 0.45, x1, z + 0.45, -0.35, 0.25, "concrete")
		f.slab(b, x0, z - 0.04, x1, z + 0.04, 0.25, 0.27, "trim")
		z += 12.0
	n = max(2, round((x1 - x0) / 2.2))
	for i in range(1, n):
		x = x0 + (x1 - x0) * i / n
		f.slab(b, x - 0.05, z0, x + 0.05, z1, -0.35, -0.2, "metal")


def _diagrid(b, f, hole) -> None:
	x0, z0, x1, z1 = hole
	span = x1 - x0
	step = span * 1.6
	z = z0
	out = 0.12
	while z < z1 - 0.5:
		top = min(z + step, z1)
		# Two diagonals crossing, a lit node where they meet.
		for (a, c) in (((x0, z), (x1, top)), ((x1, z), (x0, top))):
			concourse.beam(b, f.at(a[0], a[1], out), f.at(c[0], c[1], out), f.normal.cross(Vector((0, 0, 1))),
					0.32, 0.28, "metal")
		f.slab(b, x0, top - 0.15, x1, top + 0.15, -0.35, out + 0.14, "metal")
		f.slab(b, (x0 + x1) * 0.5 - 0.25, (z + top) * 0.5 - 0.25, (x0 + x1) * 0.5 + 0.25, (z + top) * 0.5 + 0.25,
				out + 0.14, out + 0.17, "trim")
		z = top


def _crown(b, side, top, crown, mast) -> None:
	kind, tall = crown[0], float(crown[1])
	hs = side * 0.5
	if kind == "lantern":
		# Corner posts, a lit glass lantern between them, a cap over all.
		for sx in (-1.0, 1.0):
			for sy in (-1.0, 1.0):
				b.box((sx * hs - (0.45 if sx > 0 else 0.0), sy * hs - (0.45 if sy > 0 else 0.0), top),
						(sx * hs + (0.0 if sx > 0 else 0.45), sy * hs + (0.0 if sy > 0 else 0.45), top + tall), "metal",
						skip=("-z",))
		inner = hs - 0.6
		b.box((-inner, -inner, top), (inner, inner, top + tall - 0.6), "glass_lit", skip=("-z",), top="concrete_dark")
		b.box((-hs, -hs, top + tall - 0.6), (hs, hs, top + tall), "concrete_dark", skip=("-z",))
		b.box((-hs - 0.02, -hs - 0.02, top + tall - 0.4), (hs + 0.02, hs + 0.02, top + tall - 0.32), "trim",
				skip=("-z", "+z"))
		base = top + tall
	else:
		# A four-sided pyramid in steel, its edges lit.
		apex = Vector((0, 0, top + tall))
		corners = [Vector((-hs, -hs, top)), Vector((hs, -hs, top)), Vector((hs, hs, top)), Vector((-hs, hs, top))]
		for i in range(4):
			a, c = corners[i], corners[(i + 1) % 4]
			mid = (a + c) * 0.5
			b.face([a, c, apex], "metal", Vector((mid.x, mid.y, hs * 0.5)))
		for p in corners:
			concourse.beam(b, p + Vector((0, 0, 0.05)), apex, Vector((-p.y, p.x, 0)), 0.12, 0.12, "trim")
		base = top + tall * 0.7
	if mast > base:
		# The mast: steel tapering up from the crown, a lit tip.
		b.cylinder((0, 0), 0.3, base, mast - 1.5, "metal", sides=8, radius_top=0.12)
		b.cylinder((0, 0), 0.22, mast - 1.5, mast, "trim", sides=8)


STYLES = {"fins": _fins, "bands": _bands, "diagrid": _diagrid}
