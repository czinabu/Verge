"""A Concourse apartment block: homes stacked over a glazed lobby. `w` along
x, `d` along y, `h` up, its collision box's size in the game; `storey`
the game's floor height (the rooms it draws behind the glass follow it).
The front faces -y (the game's +z).

Each block is one of a kind by its `style`, over the same lobby:
  loggia   deep balconies set into the block, staggered floor to floor,
           among window walls; a crown of steel fins.
  ribbon   a balcony wrapping every floor, full glass behind; a thin roof
           slab floating on posts over the top.
  spine    solid alloy punched with small square windows, a lit glass
           spine up the middle of each face rising into a lantern.
  braced   glass behind a steel exoskeleton of X braces every three
           floors; its columns run on past the roof.

The lobby: a plinth and glass lit warm, its way in a plain alloy panel in
the middle of the front (the game hangs its lit door there), a canopy
over it. A rail round the roof.
"""

import random

import concourse
from bkit import Builder, box_faces

LOGGIA = 1.1


def build(name: str, w: float, d: float, h: float, storey: float = 3.5, style: str = "loggia", seed: int = 0,
		front: str = "-y", planters: list = ()):
	rng = random.Random(seed)
	b = Builder(name)
	floors = max(2, round(h / storey))
	storey = h / floors
	faces = box_faces(w, d, h)
	pier = 0.7
	door = 3.4
	for key, f in faces.items():
		holes = []
		mid = f.width * 0.5
		lobby_top = storey - 0.5
		# The lobby: glass all along, the door's panel kept plain.
		if key == front:
			holes.append(concourse.curtain(b, f, pier, 0.45, mid - door * 0.5 - 0.3, lobby_top, rng, storey,
					pane=1.4, lit=0.9))
			holes.append(concourse.curtain(b, f, mid + door * 0.5 + 0.3, 0.45, f.width - pier, lobby_top, rng, storey,
					pane=1.4, lit=0.9))
			# A canopy over the way in, lit underneath.
			z = storey - 0.35
			f.slab(b, mid - door * 0.5 - 0.6, z, mid + door * 0.5 + 0.6, z + 0.22, 0.0, 0.72, "metal")
			f.slab(b, mid - door * 0.5 - 0.3, z - 0.02, mid + door * 0.5 + 0.3, z, 0.1, 0.6, "glow")
			concourse.seam(b, f, mid - door * 0.5 - 0.3, 0.0, mid - door * 0.5 - 0.18, z)
			concourse.seam(b, f, mid + door * 0.5 + 0.18, 0.0, mid + door * 0.5 + 0.3, z)
		else:
			holes.append(concourse.curtain(b, f, pier, 0.45, f.width - pier, lobby_top, rng, storey, pane=1.6, lit=0.6))
		concourse.plate(b, f, storey, out=0.2, thick=0.3, lit=True)
		# The homes, in the block's own style.
		usable = f.width - pier * 2.0
		bays = max(2, round(usable / 3.2))
		bay = usable / bays
		STYLES[style](b, f, key, h, floors, storey, pier, bays, bay, holes, rng)
		f.wall(b, holes, "concrete")
		# A plinth, flush with the lobby glass's foot.
		f.slab(b, 0.0, 0.0, f.width, 0.45, 0.0, 0.08, "concrete_dark")
		CROWNS[style](b, f, h, storey, pier, bays, bay)
	if style != "spine":
		concourse.corners(b, faces, h)
	# A roof garden instead of plant housings, and troughs on the balconies:
	# where the game set them (`worlds/plaza/map.gd` `_style_features`),
	# which plants a clump of leaves in each.
	concourse.roof(b, w, d, h, rng, units=0 if planters else 2)
	for (x, soil, z, size) in planters:
		_trough(b, x, -z, soil, size)
	if any(p[3] >= 1.0 for p in planters):
		# Paths between the beds: pale paving on the roof, a bench or two.
		b.box((-w * 0.5 + 0.6, -0.5, h), (w * 0.5 - 0.6, 0.5, h + 0.03), "concrete", skip=("-z",))
		b.box((-0.5, -d * 0.5 + 0.6, h), (0.5, d * 0.5 - 0.6, h + 0.03), "concrete", skip=("-z",))
		for s in (-1.0, 1.0):
			b.box((s * 2.2 - 0.8, -0.25 + s * 1.4, h), (s * 2.2 + 0.8, 0.25 + s * 1.4, h + 0.45), "metal")
	concourse.roof_rail(b, w, d, h)
	return b.build()


def _loggia(b: Builder, f, x0: float, z0: float, x1: float, z1: float, rng, storey: float) -> tuple:
	"""A balcony set into the block: its floor, its sides, the home's glass
	at the back, a rail at the face (an alloy upstand, posts, a top rail)."""
	f.recess(b, x0, z0, x1, z1, LOGGIA, "concrete_dark", reveal="concrete")
	# The home's window wall at the back, a hair in front of it.
	lit = rng.random() < 0.45
	pane = (x1 - x0) / 2.0
	for i in range(2):
		f.quad(b, x0 + pane * i + 0.06, z0 + 0.05, x0 + pane * (i + 1) - 0.06, z1 - 0.1, -LOGGIA + 0.02,
				"glass_lit" if lit else "glass")
	f.slab(b, x0 + pane - 0.04, z0, x0 + pane + 0.04, z1, -LOGGIA, -LOGGIA + 0.1, "metal")
	# The rail.
	f.slab(b, x0, z0, x1, z0 + 0.3, -0.08, 0.0, "concrete")
	f.slab(b, x0, z0 + 1.0, x1, z0 + 1.06, -0.1, 0.0, "metal")
	posts = max(2, int((x1 - x0) / 0.9))
	for k in range(1, posts):
		x = x0 + (x1 - x0) * k / posts
		f.slab(b, x - 0.02, z0 + 0.3, x + 0.02, z0 + 1.0, -0.07, -0.03, "metal")
	return (x0, z0, x1, z1)


# ------------------------------------------------------------------ styles

def _loggias(b, f, key, h, floors, storey, pier, bays, bay, holes, rng) -> None:
	"""Loggias staggered floor to floor among window walls."""
	shift = rng.randint(0, 2)
	for k in range(1, floors):
		z0 = k * storey
		for i in range(bays):
			x0 = pier + bay * i + 0.12
			x1 = pier + bay * (i + 1) - 0.12
			if (i + k + shift) % 3 == 0 and f.width > 8.0:
				holes.append(_loggia(b, f, x0, z0 + 0.15, x1, z0 + storey - 0.35, rng, storey))
			else:
				holes.append(concourse.curtain(b, f, x0, z0 + 0.95, x1, z0 + storey - 0.35, rng, storey,
						pane=1.0, depth=0.22, lit=0.3))
		if k < floors - 1:
			concourse.plate(b, f, (k + 1) * storey - 0.12, out=0.12, thick=0.2, lit=(k + 1) % 3 == 0)


def _fins_crown(b, f, h, storey, pier, bays, bay) -> None:
	"""Steel fins standing up past the roof at the bays."""
	for i in range(bays + 1):
		x = pier + bay * i
		f.slab(b, x - 0.09, h - storey * 0.6, x + 0.09, h + 2.2, -0.2, 0.3, "metal")
	concourse.plate(b, f, h - 0.15, out=0.18, thick=0.3, lit=True)


def _ribbons(b, f, key, h, floors, storey, pier, bays, bay, holes, rng) -> None:
	"""A balcony wrapping every floor: a slab standing out all round, a
	glass-and-steel rail on it, full-height glass behind."""
	for k in range(1, floors):
		z0 = k * storey
		holes.append(concourse.curtain(b, f, 0.35, z0 + 0.2, f.width - 0.35, z0 + storey - 0.3, rng, storey,
				pane=1.5, depth=0.5, lit=0.35))
		# The slab, its nose lit every other floor, and its rail.
		f.slab(b, -0.7, z0 - 0.05, f.width + 0.7, z0 + 0.2, 0.0, 0.7, "concrete")
		if k % 2 == 0:
			f.slab(b, -0.7, z0 + 0.02, f.width + 0.7, z0 + 0.08, 0.7, 0.72, "trim")
		f.slab(b, -0.7, z0 + 1.05, f.width + 0.7, z0 + 1.1, 0.62, 0.7, "metal")
		posts = max(2, int(f.width / 1.6))
		for i in range(posts + 1):
			x = -0.6 + (f.width + 1.2) * i / posts
			f.slab(b, x - 0.03, z0 + 0.2, x + 0.03, z0 + 1.05, 0.63, 0.69, "metal")


def _slab_crown(b, f, h, storey, pier, bays, bay) -> None:
	"""A thin roof slab floating over the top floor on slender posts."""
	f.slab(b, -0.7, h - 0.05, f.width + 0.7, h + 0.25, -1.0, 0.7, "concrete")
	f.slab(b, -0.7, h + 0.05, f.width + 0.7, h + 0.15, 0.7, 0.72, "trim")
	for i in range(bays + 1):
		x = pier + bay * i
		f.slab(b, x - 0.05, h + 0.25, x + 0.05, h + 2.4, -0.6, -0.5, "metal")
	f.slab(b, -0.4, h + 2.3, f.width + 0.4, h + 2.5, -1.2, -0.3, "concrete_dark")


def _spine(b, f, key, h, floors, storey, pier, bays, bay, holes, rng) -> None:
	"""A lit glass spine up the middle of every face, solid alloy either
	side punched with a grid of small square windows."""
	mid = f.width * 0.5
	half = 1.1
	holes.append(concourse.curtain(b, f, mid - half, storey + 0.1, mid + half, h - 0.6, rng, storey, pane=0.75,
			depth=0.45, lit=0.75))
	for x in (mid - half - 0.18, mid + half + 0.06):
		concourse.seam(b, f, x, storey, x + 0.12, h + 0.6, out=0.12)
	for k in range(1, floors):
		z0 = k * storey
		for (x0, x1) in ((pier, mid - half - 0.5), (mid + half + 0.5, f.width - pier)):
			n = max(1, int((x1 - x0) / 1.4))
			step = (x1 - x0) / n
			for i in range(n):
				cx = x0 + step * (i + 0.5)
				holes.append(concourse.curtain(b, f, cx - 0.45, z0 + 1.0, cx + 0.45, z0 + 2.0, rng, storey,
						pane=0.9, depth=0.3, lit=0.3))
		f.slab(b, 0.0, z0 - 0.06, mid - half - 0.3, z0 + 0.06, 0.0, 0.04, "concrete_dark")
		f.slab(b, mid + half + 0.3, z0 - 0.06, f.width, z0 + 0.06, 0.0, 0.04, "concrete_dark")


def _mast_crown(b, f, h, storey, pier, bays, bay) -> None:
	"""The spine rises past the roof as a lit glass lantern (solid in the
	game to the same size, `worlds/plaza/map.gd` `_style_solids`)."""
	mid = f.width * 0.5
	f.slab(b, mid - 1.2, h - 0.6, mid + 1.2, h + 2.6, -1.6, 0.1, "glass_lit")
	f.slab(b, mid - 1.3, h + 2.6, mid + 1.3, h + 2.8, -1.7, 0.15, "trim")
	f.slab(b, 0.0, h - 0.35, f.width, h, 0.0, 0.12, "concrete_dark")


def _braced(b, f, key, h, floors, storey, pier, bays, bay, holes, rng) -> None:
	"""Glass behind a steel exoskeleton: big X braces across every three
	floors, the columns and ring beams they hang from."""
	top = h - 0.4
	holes.append(concourse.curtain(b, f, 0.3, storey + 0.05, f.width - 0.3, top, rng, storey, pane=1.2, depth=0.4,
			lit=0.35))
	span = 3
	cols = [0.3, f.width * 0.5, f.width - 0.3]
	for x in cols:
		f.slab(b, x - 0.2, storey, x + 0.2, top, 0.0, 0.4, "metal")
	k = 1
	while k < floors:
		z0 = k * storey
		z1 = min(top, (k + span) * storey)
		f.slab(b, 0.0, z0 - 0.15, f.width, z0 + 0.15, 0.0, 0.42, "metal")
		for (xa, xb) in zip(cols[:-1], cols[1:]):
			concourse.beam(b, f.at(xa, z0, 0.3), f.at(xb, z1, 0.3), f.normal, 0.25, 0.2, "metal")
			concourse.beam(b, f.at(xb, z0, 0.3), f.at(xa, z1, 0.3), f.normal, 0.25, 0.2, "metal")
			concourse.beam(b, f.at(xa, z0, 0.42), f.at(xb, z1, 0.42), f.normal, 0.06, 0.03, "trim")
		k += span
	f.slab(b, 0.0, top - 0.15, f.width, top + 0.15, 0.0, 0.42, "metal")


def _braced_crown(b, f, h, storey, pier, bays, bay) -> None:
	"""The columns run on past the roof, tied by a lit ring."""
	for x in (0.3, f.width * 0.5, f.width - 0.3):
		f.slab(b, x - 0.2, h - 0.4, x + 0.2, h + 2.0, 0.0, 0.4, "metal")
	f.slab(b, 0.0, h + 1.7, f.width, h + 1.9, 0.0, 0.42, "trim")
	f.slab(b, 0.0, h - 0.3, f.width, h, -0.1, 0.1, "concrete_dark")


STYLES = {"loggia": _loggias, "ribbon": _ribbons, "spine": _spine, "braced": _braced}
CROWNS = {"loggia": _fins_crown, "ribbon": _slab_crown, "spine": _mast_crown, "braced": _braced_crown}


def _trough(b, x: float, y: float, soil: float, size: float) -> None:
	"""A planter trough round (x, y), its soil at `soil`: alloy sides, a
	steel rim, dark soil; `size` 1 on a roof, smaller on a balcony."""
	hx, hy = 0.9 * size, 0.5 * size
	z0 = soil - 0.45 * size
	b.box((x - hx, y - hy, z0), (x + hx, y + hy, soil), "concrete", top="interior")
	b.box((x - hx - 0.04, y - hy - 0.04, soil), (x + hx + 0.04, y + hy + 0.04, soil + 0.05), "metal", skip=("-z",))
	b.box((x - hx - 0.01, y - hy - 0.01, z0 + 0.08), (x + hx + 0.01, y + hy + 0.01, z0 + 0.12), "trim")
