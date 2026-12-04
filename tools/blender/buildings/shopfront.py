"""A Market Row shopfront: a walk-in shop on the street with studios or
offices stacked over it, one of a kind by its `style`. The front faces -y
(the game's +z, the street).

The game keeps the shop itself (its windows, door, counter and the pale
panels lining the room, `worlds/plaza/map.gd` `_build_shop`); this models
the shell round it and the block above:
  the shell   the alley and back walls' outsides from the deck to the
              shop's roof (`from`), the pilasters either side of the
              front, the fascia over the windows (the game hangs the
              shop's name on it, so nothing here stands past `fascia`'s
              face) with a warm light along its soffit, and a terrace on
              the roof in front of the block with planter troughs.
  the block   `w` wide, `d` deep, from `from` up to `h`, set back
              `setback` from the shop's front so the street's canopy
              ribs clear it, floors `storey` apart (the rooms the game
              draws behind the glass follow them).

  gallery  glass all round in tall panes, every other mullion a fin, a
           lit floor plate at every storey.
  bands    deep alloy bands at every floor with ribbon glass between,
           lit along their noses.
  screen   a big lit screen across the front in the shop's colour, glass
           either side and round the sides.

`w` and `d` are the block's (its collision box); the shell reaches
`setback` further toward the street, where the game's shell walls are
solid to the same sizes (`_style_solids`).
"""

import random

import concourse
import residence
from bkit import Builder, Face, box_faces, joints
from mathutils import Vector

PLINTH = 0.5


def build(name: str, w: float, d: float, h: float, storey: float = 4.1, style: str = "gallery", seed: int = 0,
		front: str = "-y", planters: list = (), setback: float = 1.2, fascia: list = (6.0, 0.25), **_parts):
	rng = random.Random(seed)
	b = Builder(name)
	base = _parts.get("from", 8.2)
	hw, hd = w * 0.5, d * 0.5
	yf = -(hd + setback)
	_shell(b, hw, hd, yf, base, fascia, rng)
	# The block over the shop.
	faces = box_faces(w, d, h)
	for key, f in faces.items():
		STYLES[style](b, f, key, front, base, h, storey, rng)
	concourse.corners(b, faces, h - 0.7, base)
	concourse.roof(b, w, d, h, rng, units=1)
	concourse.roof_rail(b, w, d, h)
	# The terrace in front of the block, on the shop's roof: troughs where
	# the game set them (`_style_features`), which grow leaves.
	for (x, soil, z, size) in planters:
		residence._trough(b, x, -z, soil, size)
	return b.build()


def _shell(b, hw, hd, yf, base, fascia, rng) -> None:
	"""The shop's walls from outside, its pilasters, fascia and terrace."""
	deep = hd - yf
	sides = {
		"+x": Face((hw, yf, 0.0), (1, 0, 0), deep, base),
		"-x": Face((-hw, hd, 0.0), (-1, 0, 0), deep, base),
		"+y": Face((hw, hd, 0.0), (0, 1, 0), hw * 2.0, base),
	}
	for key, f in sides.items():
		holes = []
		if key != "+y":
			# A high clerestory along the alley, lit from the shop within.
			near, far = (0.8, f.width - 0.8) if key == "+x" else (0.8, f.width - 0.8)
			holes.append(concourse.curtain(b, f, near, 4.4, far, 5.6, rng, 9.0, pane=1.4, depth=0.15, lit=0.8))
			# A lit seam up the corner at the street.
			x = f.width - 0.12 if key == "-x" else 0.0
			concourse.seam(b, f, x, PLINTH, x + 0.12, base - 0.4)
		else:
			# The service door, under a small lamp.
			mid = f.width * 0.5
			f.recess(b, mid - 0.7, PLINTH, mid + 0.7, 2.6, 0.06, "metal")
			holes.append((mid - 0.7, PLINTH, mid + 0.7, 2.6))
			f.slab(b, mid - 0.4, 2.85, mid + 0.4, 2.95, 0.0, 0.18, "glow")
		joints(b, f, [f.width * t for t in (0.25, 0.5, 0.75)], [2.2], holes, PLINTH, 4.2)
		f.wall(b, holes, "concrete", z_from=PLINTH, z_to=base)
		f.slab(b, -0.06, 0.0, f.width + 0.06, PLINTH, 0.0, 0.06, "concrete_dark")
		# A dark band under the roof's edge, lit along its foot.
		f.slab(b, -0.06, base - 0.6, f.width + 0.06, base, 0.0, 0.12, "concrete_dark")
		f.slab(b, -0.06, base - 0.62, f.width + 0.06, base - 0.56, 0.12, 0.14, "trim")
	front = Face((-hw, yf, 0.0), (0, -1, 0), hw * 2.0, base)
	top, out = fascia
	# The pilasters at the front's ends, over the side walls' ends.
	for (x0, x1) in ((0.0, 0.42), (front.width - 0.42, front.width)):
		front.slab(b, x0, 0.0, x1, top, 0.0, 0.1, "concrete")
		front.slab(b, x0, 0.0, x1, PLINTH, 0.1, 0.14, "concrete_dark")
	concourse.seam(b, front, 0.42, PLINTH, 0.5, top, out=0.08)
	concourse.seam(b, front, front.width - 0.5, PLINTH, front.width - 0.42, top, out=0.08)
	# The fascia: plain dark alloy where the game hangs the name, a lit lip
	# along its top and a warm line under it lighting the windows.
	front.slab(b, 0.0, top, front.width, base - 0.2, 0.0, out, "concrete_dark")
	front.slab(b, 0.0, base - 0.28, front.width, base - 0.2, out, out + 0.02, "trim")
	front.slab(b, 0.3, top - 0.03, front.width - 0.3, top, 0.04, out - 0.04, "glow")
	# The terrace: the shop's roof in front of the block, a coping at its lip.
	b.box((-hw, yf - out, base - 0.2), (hw, -hd, base), "concrete_dark", top="concrete")
	b.box((-hw, yf - out, base), (hw, yf - out + 0.3, base + 0.12), "metal", skip=("-z",))


def _cornice(b, f, h) -> None:
	f.slab(b, -0.15, h - 0.7, f.width + 0.15, h, 0.0, 0.25, "concrete_dark")
	f.slab(b, -0.15, h - 0.62, f.width + 0.15, h - 0.56, 0.25, 0.27, "trim")


def _gallery(b, f, key, front, base, h, storey, rng) -> None:
	holes = [concourse.curtain(b, f, 0.5, base + 0.3, f.width - 0.5, h - 0.8, rng, storey, base=0.0, pane=1.3,
			depth=0.3, lit=0.6, fins=0.35 if key == front else 0.2)]
	z = base + storey
	while z < h - 1.0:
		concourse.plate(b, f, z, out=0.12, thick=0.22, lit=key == front)
		z += storey
	f.wall(b, holes, "concrete", z_from=base, z_to=h)
	_cornice(b, f, h)


def _bands(b, f, key, front, base, h, storey, rng) -> None:
	holes = []
	z0 = base
	while z0 < h - 1.0:
		z1 = min(z0 + storey, h - 0.7)
		holes.append(concourse.curtain(b, f, 0.4, z0 + 1.0, f.width - 0.4, z1 - 0.35, rng, storey, base=0.0,
				pane=1.5, depth=0.3, lit=0.55))
		f.slab(b, -0.1, z0 + 0.2, f.width + 0.1, z0 + 0.95, 0.0, 0.45, "concrete")
		f.slab(b, -0.1, z0 + 0.5, f.width + 0.1, z0 + 0.56, 0.45, 0.48, "trim")
		z0 += storey
	f.wall(b, holes, "concrete", z_from=base, z_to=h)
	_cornice(b, f, h)


def _screen(b, f, key, front, base, h, storey, rng) -> None:
	if key != front:
		_gallery(b, f, key, front, base, h, storey, rng)
		return
	mid = f.width * 0.5
	half = f.width * 0.3
	holes = []
	for (x0, x1) in ((0.5, mid - half - 0.5), (mid + half + 0.5, f.width - 0.5)):
		holes.append(concourse.curtain(b, f, x0, base + 0.3, x1, h - 0.8, rng, storey, base=0.0, pane=1.0,
				depth=0.3, lit=0.7))
	f.wall(b, holes, "concrete", z_from=base, z_to=h)
	# The screen in a steel frame, lit seams down its sides.
	z0, z1 = base + 0.8, h - 1.2
	f.slab(b, mid - half - 0.2, z0 - 0.2, mid + half + 0.2, z1 + 0.2, 0.0, 0.25, "metal")
	f.quad(b, mid - half, z0, mid + half, z1, 0.26, "screen")
	for x in (mid - half - 0.35, mid + half + 0.23):
		concourse.seam(b, f, x, base + 0.2, x + 0.12, h - 0.7)
	_cornice(b, f, h)


STYLES = {"gallery": _gallery, "bands": _bands, "screen": _screen}
