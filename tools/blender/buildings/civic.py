"""A Concourse civic building, one of a kind by its `style`. `w` along its
front (x), `d` deep (y), `h` up, its collision box's size in the game;
`storey` the game's floor height. The front faces -y (the game's +z).
Every style keeps a plain alloy bay in the middle of the front (`bay`
wide), where the game hangs the building's sign and its way in.

  hall     the clan hall: a colonnade of tall alloy pilasters with deep
           glass between, lit banner blades either side of the bay, an
           attic band and a stepped crown over the door, like a guild's
           seat.
  lobby    the quarters: calm and domestic, deep horizontal bands at each
           floor with ribbon glass between, a glass lift shaft rising out
           of the roof at the back and a long canopy.
  arena    the arena's gatehouse: a stadium's ribs, raking buttresses on
           the sides, red chevrons up the front and blades round the roof.
  station  the transit hall: a long glass front in big panes, a lit
           departures band under the cornice and a ribbed vault over the
           roof.
"""

import math
import random

import concourse
from bkit import Builder, box_faces, joints
from mathutils import Vector

PLINTH = 0.6


def build(name: str, w: float, d: float, h: float, storey: float = 4.5, bay: float = 8.0, style: str = "hall",
		seed: int = 0, front: str = "-y"):
	rng = random.Random(seed)
	b = Builder(name)
	faces = box_faces(w, d, h)
	{"hall": _hall, "lobby": _lobby, "arena": _arena, "station": _station}[style](b, faces, w, d, h, storey, bay,
			rng, front)
	# The gatehouse's roof is kept bare under its blades: its walls are
	# all glass and ribs, so plant housings would be most of what stands
	# on it unsolid.
	concourse.roof(b, w, d, h, rng, units=0 if style == "arena" else (3 if w * d > 200.0 else 1))
	if style != "station":
		concourse.roof_rail(b, w, d, h)
	return b.build()


def _plinth(b, f) -> None:
	f.slab(b, -0.08, 0.0, f.width + 0.08, PLINTH, 0.0, 0.08, "concrete_dark")


def _bay(b, f, bay: float, top: float) -> tuple:
	"""The plain bay in the front's middle, its sides lit. Returns its edges."""
	mid = f.width * 0.5
	left, right = mid - bay * 0.5, mid + bay * 0.5
	for x in (left - 0.2, right + 0.08):
		concourse.seam(b, f, x, PLINTH, x + 0.12, top)
	joints(b, f, [], [PLINTH + (top - PLINTH) * t for t in (0.25, 0.5, 0.75)],
			[(0.0, 0.0, left, top + 5.0), (right, 0.0, f.width, top + 5.0)], PLINTH, top)
	return left, right


# ------------------------------------------------------------------ hall

def _hall(b, faces, w, d, h, storey, bay, rng, front) -> None:
	attic = 2.2
	top = h - attic
	for key, f in faces.items():
		holes = []
		if key == front:
			left, right = _bay(b, f, bay, h)
			spans = ((0.6, left - 1.4), (right + 1.4, f.width - 0.6))
		else:
			spans = ((0.6, f.width - 0.6),)
		# A colonnade: pilasters standing out, deep glass between them.
		for (x0, x1) in spans:
			if x1 - x0 < 1.5:
				continue
			n = max(1, round((x1 - x0) / 2.6))
			step = (x1 - x0) / n
			for i in range(n):
				gx0 = x0 + step * i + 0.35
				gx1 = x0 + step * (i + 1) - 0.35
				holes.append(concourse.curtain(b, f, gx0, PLINTH + 0.3, gx1, top - 0.4, rng, storey, pane=1.0,
						depth=0.6, lit=0.8 if key == front else 0.5))
			for i in range(n + 1):
				x = x0 + step * i
				# Shallow where people brush past them, deeper overhead.
				f.slab(b, x - 0.35, PLINTH, x + 0.35, 2.6, 0.0, 0.3, "concrete")
				f.slab(b, x - 0.35, 2.6, x + 0.35, top, 0.0, 0.45, "concrete")
				f.slab(b, x - 0.42, top - 0.5, x + 0.42, top, 0.45, 0.55, "metal")
				f.slab(b, x - 0.42, PLINTH, x + 0.42, PLINTH + 0.4, 0.3, 0.34, "concrete_dark")
		f.wall(b, holes, "concrete", z_from=PLINTH, z_to=h)
		_plinth(b, f)
		# The attic band over the colonnade, lit along its foot, capped dark.
		f.slab(b, -0.1, top, f.width + 0.1, top + 0.3, 0.0, 0.6, "metal")
		f.slab(b, -0.1, top + 0.1, f.width + 0.1, top + 0.18, 0.6, 0.62, "trim")
		f.slab(b, -0.1, h - 0.3, f.width + 0.1, h, 0.0, 0.3, "concrete_dark")
		if key == front:
			# Banner blades either side of the door, and a stepped crown over it.
			mid = f.width * 0.5
			for s in (-1.0, 1.0):
				x = mid + s * (bay * 0.5 + 0.7)
				f.slab(b, x - 0.12, PLINTH, x + 0.12, 2.6, 0.0, 0.3, "metal")
				f.slab(b, x - 0.12, 2.6, x + 0.12, h + 1.2, 0.0, 0.7, "metal")
				f.slab(b, x - 0.04, 2.8, x + 0.04, h + 1.0, 0.7, 0.73, "trim")
			# The game makes the crown solid to the same sizes
			# (`worlds/plaza/map.gd` `_crown_solids`).
			for k, (half, rise) in enumerate(((bay * 0.5 + 0.4, 0.9), (bay * 0.35, 1.7), (bay * 0.18, 2.5))):
				f.slab(b, mid - half, h - 0.6, mid + half, h + rise, -1.2 - k * 0.6, 0.1, "concrete")
				f.slab(b, mid - half, h + rise - 0.08, mid + half, h + rise, 0.1, 0.13, "trim")
	concourse.corners(b, faces, top, PLINTH)


# ------------------------------------------------------------------ lobby

def _lobby(b, faces, w, d, h, storey, bay, rng, front) -> None:
	top = h - 0.8
	floors = max(1, round((top - PLINTH) / storey))
	tall = (top - PLINTH) / floors
	for key, f in faces.items():
		holes = []
		if key == front:
			left, right = _bay(b, f, bay, top)
			spans = ((0.5, left - 0.5), (right + 0.5, f.width - 0.5))
		else:
			spans = ((0.5, f.width - 0.5),)
		for k in range(floors):
			z0 = PLINTH + k * tall
			for (x0, x1) in spans:
				if x1 - x0 > 1.0:
					holes.append(concourse.curtain(b, f, x0, z0 + 0.9, x1, z0 + tall - 0.45, rng, tall,
							base=PLINTH, pane=1.3, depth=0.3, lit=0.7))
			# A deep band at each floor, broken round the front's bay so the
			# sign and the lift's frame stand clear.
			z = z0 + tall
			runs = ((-0.15, left - 0.3), (right + 0.3, f.width + 0.15)) if key == front else ((-0.15, f.width + 0.15),)
			for (x0, x1) in runs:
				f.slab(b, x0, z - 0.35, x1, z + 0.05, 0.0, 0.55, "concrete")
				f.slab(b, x0, z - 0.42, x1, z - 0.35, 0.1, 0.45, "concrete_dark")
				f.slab(b, x0, z - 0.2, x1, z - 0.14, 0.55, 0.58, "trim")
		f.wall(b, holes, "concrete", z_from=PLINTH, z_to=h)
		_plinth(b, f)
		if key == front:
			# A long canopy over the way in, lit underneath.
			mid = f.width * 0.5
			z = PLINTH + 3.6
			f.slab(b, mid - bay * 0.5 - 2.0, z, mid + bay * 0.5 + 2.0, z + 0.25, 0.0, 0.72, "metal")
			f.slab(b, mid - bay * 0.5 - 1.8, z - 0.02, mid + bay * 0.5 + 1.8, z, 0.15, 0.6, "glow")
	# The lift's glass shaft rising out of the roof at the back (solid in
	# the game to the same size, `_crown_solids`).
	hw, hd = 1.6, 1.6
	y = d * 0.5 - hd - 0.6
	b.box((-hw, y - hd, h), (hw, y + hd, h + 2.6), "glass_lit", top="concrete_dark", skip=("-z",))
	for sx in (-hw, hw):
		for sy in (y - hd, y + hd):
			b.box((sx - 0.08, sy - 0.08, h), (sx + 0.08, sy + 0.08, h + 2.7), "metal", skip=("-z",))
	b.box((-hw - 0.1, y - hd - 0.1, h + 2.55), (hw + 0.1, y + hd + 0.1, h + 2.7), "trim", skip=("-z",))
	concourse.corners(b, faces, top, PLINTH)


# ------------------------------------------------------------------ arena

def _arena(b, faces, w, d, h, storey, bay, rng, front) -> None:
	top = h - 0.9
	for key, f in faces.items():
		holes = []
		if key == front:
			left, right = _bay(b, f, bay, top)
			spans = ((0.4, left - 0.4), (right + 0.4, f.width - 0.4))
		else:
			spans = ((0.4, f.width - 0.4),)
		# Ribs every 1.2 m, glass between them, the stands' lights behind.
		for (x0, x1) in spans:
			if x1 - x0 < 1.0:
				continue
			holes.append(concourse.curtain(b, f, x0, PLINTH + 0.4, x1, top - 0.3, rng, storey, pane=1.2,
					depth=0.35, lit=0.6))
			n = max(1, round((x1 - x0) / 1.2))
			for i in range(n + 1):
				x = x0 + (x1 - x0) * i / n
				f.slab(b, x - 0.1, PLINTH, x + 0.1, top, 0.0, 0.35, "metal")
		f.wall(b, holes, "concrete", z_from=PLINTH, z_to=h)
		_plinth(b, f)
		f.slab(b, -0.1, top, f.width + 0.1, h, 0.0, 0.4, "concrete_dark")
		f.slab(b, -0.1, top + 0.35, f.width + 0.1, top + 0.45, 0.4, 0.42, "trim")
		if key == front:
			# Red chevrons climbing either side of the gate.
			mid = f.width * 0.5
			for s in (-1.0, 1.0):
				x = mid + s * (bay * 0.5 + 0.9)
				if x < 0.8 or x > f.width - 0.8:
					continue
				for k in range(4):
					z = 2.6 + k * (top - 3.6) / 4.0
					a = f.at(x - 0.6, z, 0.42)
					c = f.at(x, z + 0.7, 0.42)
					e = f.at(x + 0.6, z, 0.42)
					concourse.beam(b, a, c, f.normal, 0.05, 0.16, "trim")
					concourse.beam(b, c, e, f.normal, 0.05, 0.16, "trim")
		else:
			# Raking buttresses down the sides and back.
			n = max(1, int(f.width / 6.0))
			for i in range(n):
				x = f.width * (i + 0.5) / n
				# Raking down to head height, then a pier to the plinth kept
				# within a hand of the wall.
				concourse.beam(b, f.at(x, top, 0.15), f.at(x, 2.4, 0.55), f.along, 0.5, 0.3, "concrete")
				concourse.beam(b, f.at(x, top - 0.1, 0.32), f.at(x, 2.5, 0.72), f.along, 0.12, 0.04, "trim")
				f.slab(b, x - 0.25, PLINTH, x + 0.25, 2.5, 0.0, 0.3, "concrete")
	# Blades up round the roof's edge, standing off the walls and leaning
	# in over them: outside the roof, so nothing on it is left unsolid.
	for f in faces.values():
		n = max(2, int(f.width / 3.0))
		for k in range(n):
			x = f.width * (k + 0.5) / n
			concourse.beam(b, f.at(x, top - 0.6, 0.62), f.at(x, h + 2.4, 0.2), f.along, 0.5, 0.12, "metal")
			concourse.beam(b, f.at(x, top - 0.2, 0.7), f.at(x, h + 2.3, 0.28), f.along, 0.08, 0.06, "trim")
	concourse.corners(b, faces, top, PLINTH)


# ------------------------------------------------------------------ station

def _station(b, faces, w, d, h, storey, bay, rng, front) -> None:
	band = 1.1
	top = h - band - 0.3
	for key, f in faces.items():
		holes = []
		if key == front:
			left, right = _bay(b, f, bay, top)
			spans = ((0.5, left - 0.4), (right + 0.4, f.width - 0.5))
		else:
			spans = ((0.5, f.width - 0.5),)
		# Big panes, one tall room: the hall inside.
		for (x0, x1) in spans:
			if x1 - x0 > 1.0:
				holes.append(concourse.curtain(b, f, x0, PLINTH + 0.2, x1, top, rng, h, pane=2.4, depth=0.25,
						lit=0.9 if key == front else 0.6, fins=0.3))
		f.wall(b, holes, "concrete", z_from=PLINTH, z_to=h)
		_plinth(b, f)
		# The departures band: a dark strip with a glowing row of boards.
		f.slab(b, -0.1, top + 0.1, f.width + 0.1, top + band + 0.1, 0.0, 0.3, "concrete_dark")
		k = 0.6
		i = 0
		while k + 1.6 < f.width - 0.4:
			f.slab(b, k, top + 0.35, k + 1.6, top + 0.85, 0.3, 0.32, "trim" if i % 3 == 0 else "glow")
			k += 1.9
			i += 1
		f.slab(b, -0.15, h - 0.2, f.width + 0.15, h, 0.0, 0.45, "metal")
	# The vault: ribs arching across the roof, a lit spine along its crown
	# (solid in the game to the same arch, `_crown_solids`).
	hw, hd = w * 0.5, d * 0.5
	rise = 2.6
	n = max(2, int(w / 3.0))
	xs = [-hw + 0.6 + (w - 1.2) * i / n for i in range(n + 1)]
	for x in xs:
		prev = None
		for s in range(9):
			t = s / 8.0
			p = Vector((x, -hd + 0.5 + (d - 1.0) * t, h + rise * math.sin(math.pi * t)))
			if prev is not None:
				concourse.beam(b, prev, p, Vector((1, 0, 0)), 0.18, 0.22, "metal")
			prev = p
	concourse.beam(b, Vector((xs[0], 0.0, h + rise)), Vector((xs[-1], 0.0, h + rise)), Vector((0, 1, 0)), 0.2,
			0.16, "trim")
	for s in (-1.0, 1.0):
		t = 0.25 if s < 0 else 0.75
		y = -hd + 0.5 + (d - 1.0) * t
		z = h + rise * math.sin(math.pi * t)
		concourse.beam(b, Vector((xs[0], y, z)), Vector((xs[-1], y, z)), Vector((0, 1, 0)), 0.12, 0.12, "metal")
	concourse.corners(b, faces, top, PLINTH)
