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
  club     the flight club, in the old quarters: a hangar front of tall
           finned glass over a plain wall where the game hangs its
           leaderboards, lit speed lines raking up the sides, and on the
           roof a launch deck (runway lines and chevrons) running to the
           ring races' start gate (`gate`: [x, half its span, its
           height], solid in the game to the same size), with the stair
           head at the back.
"""

import math
import random

import concourse
from bkit import Builder, box_faces, joints
from mathutils import Vector

PLINTH = 0.6


def build(name: str, w: float, d: float, h: float, storey: float = 4.5, bay: float = 8.0, style: str = "hall",
		seed: int = 0, front: str = "-y", **parts):
	"""`parts` are what the game worked out for the style beyond the box
	(`worlds/plaza/map.gd` `_style_features`), in the game's frame: x
	across, y up, z out of the front. `G` turns a point into Blender's."""
	rng = random.Random(seed)
	b = Builder(name)
	faces = box_faces(w, d, h)
	{"hall": _hall, "lobby": _lobby, "arena": _arena, "station": _station, "club": _club}[style](b, faces, w, d, h,
			storey, bay, rng, front)
	if style == "arena":
		_stadium(b, h, rng, parts)
	elif style == "station":
		_maglev(b, h, rng, parts)
	elif style == "hall":
		_citadel(b, h, rng, parts)
	elif style == "club":
		_launch_deck(b, w, d, h, parts)
	# The gatehouse's and the station's roofs carry the drum's foot and the
	# line: no plant housings there.
	concourse.roof(b, w, d, h, rng, units=0 if style in ("arena", "station", "club") else (3 if w * d > 200.0 else 1))
	if style not in ("station",):
		concourse.roof_rail(b, w, d, h)
	return b.build()


def G(x: float, y: float, z: float) -> Vector:
	"""The game's (x, y up, z out of the front) as Blender's."""
	return Vector((x, -z, y))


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
				f.slab(b, x - 0.35, PLINTH, x + 0.35, 2.6, 0.0, 0.22, "concrete")
				f.slab(b, x - 0.35, 2.6, x + 0.35, top, 0.0, 0.45, "concrete")
				f.slab(b, x - 0.42, top - 0.5, x + 0.42, top, 0.45, 0.55, "metal")
				f.slab(b, x - 0.42, PLINTH, x + 0.42, PLINTH + 0.4, 0.22, 0.26, "concrete_dark")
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
			# (`worlds/plaza/map.gd` `_style_solids`).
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
	_lift_head(b, d, h)
	concourse.corners(b, faces, top, PLINTH)


def _lift_head(b, d, h) -> None:
	"""The lift's glass shaft rising out of the roof at the back (solid in
	the game to the same size, `_style_solids`)."""
	hw, hd = 1.6, 1.6
	y = d * 0.5 - hd - 0.6
	b.box((-hw, y - hd, h), (hw, y + hd, h + 2.6), "glass_lit", top="concrete_dark", skip=("-z",))
	for sx in (-hw, hw):
		for sy in (y - hd, y + hd):
			b.box((sx - 0.08, sy - 0.08, h), (sx + 0.08, sy + 0.08, h + 2.7), "metal", skip=("-z",))
	b.box((-hw - 0.1, y - hd - 0.1, h + 2.55), (hw + 0.1, y + hd + 0.1, h + 2.7), "trim", skip=("-z",))


# ------------------------------------------------------------------ club

## How high the flight club's plain wall stands under its glass, where the
## game hangs the leaderboards.
BOARD_WALL = 4.6


def _club(b, faces, w, d, h, storey, bay, rng, front) -> None:
	top = h - 1.0
	for key, f in faces.items():
		holes = []
		if key == front:
			left, right = _bay(b, f, bay, top)
			# Tall finned glass over the boards' wall, either side of the bay.
			for (x0, x1) in ((0.5, left - 0.5), (right + 0.5, f.width - 0.5)):
				if x1 - x0 > 1.0:
					holes.append(concourse.curtain(b, f, x0, BOARD_WALL + 0.6, x1, top - 0.3, rng, 40.0, pane=1.1,
							depth=0.35, lit=0.85, fins=0.45))
					# A lit line along the wall's top, under the glass.
					f.slab(b, x0, BOARD_WALL + 0.2, x1, BOARD_WALL + 0.3, 0.0, 0.25, "trim")
					f.slab(b, x0, BOARD_WALL + 0.3, x1, BOARD_WALL + 0.6, 0.0, 0.3, "concrete_dark")
			# Over the bay, a pair of swept wings in light.
			mid = f.width * 0.5
			z = top - 1.2
			for s in (-1.0, 1.0):
				concourse.beam(b, f.at(mid + s * 0.4, z - 0.6, 0.12), f.at(mid + s * bay * 0.42, z + 0.4, 0.12), f.normal,
						0.05, 0.22, "trim")
				concourse.beam(b, f.at(mid + s * 0.9, z - 1.1, 0.12), f.at(mid + s * bay * 0.34, z - 0.3, 0.12),
						f.normal, 0.05, 0.14, "trim")
		else:
			# Two storeys of glass all round.
			for k in range(2):
				z0 = PLINTH + 0.5 + k * (top - PLINTH) * 0.5
				z1 = PLINTH + (k + 1) * (top - PLINTH) * 0.5 - 0.4
				holes.append(concourse.curtain(b, f, 0.6, z0, f.width - 0.6, z1, rng, 40.0, pane=1.4, depth=0.3,
						lit=0.6))
			if key in ("-x", "+x"):
				# Lit speed lines raking up toward the back, as if the hall
				# were moving.
				back = f.width if key == "+x" else 0.0
				fore = f.width - back
				for k in range(3):
					z = PLINTH + 1.4 + k * 2.6
					a = f.at(fore + (back - fore) * 0.08, z, 0.14)
					c = f.at(fore + (back - fore) * 0.92, z + 2.4, 0.14)
					concourse.beam(b, a, c, f.normal, 0.05, 0.16, "trim")
		f.wall(b, holes, "concrete", z_from=PLINTH, z_to=h)
		_plinth(b, f)
		# A deep cornice, lit along its foot.
		f.slab(b, -0.15, top, f.width + 0.15, h, 0.0, 0.5, "concrete_dark")
		f.slab(b, -0.15, top + 0.05, f.width + 0.15, top + 0.13, 0.5, 0.53, "trim")
		if key == front:
			# The canopy over the door, lit underneath.
			mid = f.width * 0.5
			z = PLINTH + 4.6
			f.slab(b, mid - bay * 0.5 - 0.6, z, mid + bay * 0.5 + 0.6, z + 0.25, 0.0, 0.72, "metal")
			f.slab(b, mid - bay * 0.5 - 0.4, z - 0.02, mid + bay * 0.5 + 0.4, z, 0.15, 0.6, "glow")
	_lift_head(b, d, h)
	concourse.corners(b, faces, top, PLINTH)


def _launch_deck(b, w, d, h, parts) -> None:
	"""The roof's launch deck: two lit runway lines and chevrons pointing
	down it to the start gate, and the gate's frame (`gate`: [x, half its
	span, its height] in the game's frame; the ring of light inside it is
	the game's)."""
	gx, half, tall = (float(v) for v in parts.get("gate", (11.0, 4.8, 7.0)))
	z = h + 0.02
	start = -w * 0.5 + 2.0
	for y in (-2.2, 2.2):
		b.box((start, y - 0.08, h), (gx - 1.2, y + 0.08, z), "trim", skip=("-z",))
	x = start + 2.5
	while x < gx - 3.0:
		for s in (-1.0, 1.0):
			concourse.beam(b, Vector((x, s * 1.6, z)), Vector((x + 1.2, 0.0, z)), Vector((0, 0, 1)), 0.03, 0.3, "trim")
		x += 4.5
	# The gate: two pylons and a lintel in dark alloy, lit inside.
	pw = 0.45
	for s in (-1.0, 1.0):
		y = s * half
		b.box((gx - pw, y - pw, h), (gx + pw, y + pw, h + tall), "concrete_dark", skip=("-z",))
		b.box((gx - pw * 0.6, y - s * (pw + 0.03), h + 0.3), (gx + pw * 0.6, y - s * pw, h + tall - 0.2), "trim",
				skip=("-z",))
	b.box((gx - pw, -half - pw, h + tall), (gx + pw, half + pw, h + tall + 1.0), "concrete_dark")
	b.box((gx - pw * 0.6, -half + pw, h + tall - 0.03), (gx + pw * 0.6, half - pw, h + tall), "trim", skip=("+z",))
	# A checkered start line across the deck under it.
	n = 10
	for i in range(n):
		y0 = -half + pw + (2.0 * (half - pw)) * i / n
		y1 = -half + pw + (2.0 * (half - pw)) * (i + 1) / n
		b.box((gx - 0.6, y0, h), (gx + 0.6, y1, z), "trim" if i % 2 == 0 else "metal", skip=("-z",))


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
	concourse.corners(b, faces, top, PLINTH)


# ------------------------------------------------------------------ stadium

def _ring(b, cx, cy, r0, r1, z0, z1, mat, n=48, a0=0.0, a1=math.tau, inward=False):
	"""A band of a drum (or a cone, `r0` at `z0` to `r1` at `z1`) round
	(cx, cy), from angle `a0` to `a1`, facing out (in with `inward`)."""
	for i in range(n):
		t0 = a0 + (a1 - a0) * i / n
		t1 = a0 + (a1 - a0) * (i + 1) / n
		p = [Vector((cx + math.cos(t0) * r0, cy + math.sin(t0) * r0, z0)),
				Vector((cx + math.cos(t1) * r0, cy + math.sin(t1) * r0, z0)),
				Vector((cx + math.cos(t1) * r1, cy + math.sin(t1) * r1, z1)),
				Vector((cx + math.cos(t0) * r1, cy + math.sin(t0) * r1, z1))]
		mid = (t0 + t1) * 0.5
		out = Vector((math.cos(mid), math.sin(mid), (r0 - r1) / max(0.01, z1 - z0) if z1 > z0 else 0.0))
		b.face(p, mat, -out if inward else out)


def _stadium(b, h, rng, parts) -> None:
	"""The stadium behind the gatehouse: a drum of glass concourses behind
	steel ribs on a dark base, lit bands between its tiers, a dark dome
	with glowing ribs, floodlight masts round it and the big screen over
	the gate."""
	cz, r, tall, rise = parts["bowl"]
	c = G(0, 0, cz)
	n = 48
	# The base, then three tiers of lit concourse glass, bands between.
	_ring(b, c.x, c.y, r, r, 0.0, 3.0, "concrete_dark", n)
	step = (tall - 0.6 - 3.0) / 3.0
	tiers = [(3.0 + step * k + (0.6 if k else 0.0), 3.0 + step * (k + 1)) for k in range(3)]
	for (z0, z1) in tiers:
		_ring(b, c.x, c.y, r - 0.3, r - 0.3, z0, z1, "glass_lit", n)
		_ring(b, c.x, c.y, r, r, z1, z1 + 0.6, "concrete", n)
		_ring(b, c.x, c.y, r + 0.02, r + 0.02, z1 + 0.22, z1 + 0.32, "trim", n)
		# The floor behind each tier's glass, a ledge out to the face.
		_ring(b, c.x, c.y, r - 0.3, r, z0, z0, "concrete_dark", n)
		_ring(b, c.x, c.y, r, r - 0.3, z1, z1, "concrete_dark", n)
	_ring(b, c.x, c.y, r, r, tall - 0.6, tall, "metal", n)
	# Steel ribs up the drum, every other one carrying a lit line.
	ribs = 32
	for i in range(ribs):
		a = math.tau * i / ribs
		out = Vector((math.cos(a), math.sin(a), 0))
		foot = Vector((c.x, c.y, 0)) + out * (r + 0.05)
		concourse.beam(b, foot + Vector((0, 0, 3.0)), foot + Vector((0, 0, tall)) + out * 0.25, out.cross(Vector((0, 0, 1))),
				0.35, 0.3, "metal")
		if i % 2 == 0:
			concourse.beam(b, foot + out * 0.17 + Vector((0, 0, 3.2)), foot + out * 0.42 + Vector((0, 0, tall - 0.2)),
					out.cross(Vector((0, 0, 1))), 0.06, 0.04, "trim")
	# The dome: dark panels on glowing ribs, a lit crown.
	_ring(b, c.x, c.y, r + 0.3, r * 0.6, tall, tall + rise * 0.8, "concrete_dark", n)
	_ring(b, c.x, c.y, r * 0.6, 0.01, tall + rise * 0.8, tall + rise, "concrete_dark", n)
	for i in range(16):
		a = math.tau * i / 16
		out = Vector((math.cos(a), math.sin(a), 0))
		p0 = Vector((c.x, c.y, tall)) + out * (r + 0.3)
		p1 = Vector((c.x, c.y, tall + rise * 0.8)) + out * (r * 0.6)
		p2 = Vector((c.x, c.y, tall + rise))
		side = out.cross(Vector((0, 0, 1)))
		concourse.beam(b, p0 + Vector((0, 0, 0.08)), p1 + Vector((0, 0, 0.08)), side, 0.14, 0.1, "trim")
		concourse.beam(b, p1 + Vector((0, 0, 0.08)), p2 + Vector((0, 0, 0.08)), side, 0.14, 0.1, "trim")
	b.cylinder((c.x, c.y), 1.2, tall + rise - 0.2, tall + rise + 0.4, "trim", sides=12)
	# The floodlight masts: a lattice of four legs, a ring of lamps on top
	# turned to the dome.
	for (mx, mz) in parts["masts"]:
		mast(b, G(mx, 0, mz), Vector((c.x, c.y, 0)), parts["mast_height"])
	# The big screen over the gate, on brackets off the drum.
	sw, sh, sy = parts["screen"]
	face = cz + r
	f0 = G(-sw * 0.5, sy - sh * 0.5, face - 1.2)
	f1 = G(sw * 0.5, sy + sh * 0.5, face + 0.4)
	b.box((f0.x, f1.y, f0.z), (f1.x, f0.y, f1.z), "metal")
	z = face + 0.41
	b.face([G(-sw * 0.5 + 0.25, sy - sh * 0.5 + 0.25, z), G(sw * 0.5 - 0.25, sy - sh * 0.5 + 0.25, z),
			G(sw * 0.5 - 0.25, sy + sh * 0.5 - 0.25, z), G(-sw * 0.5 + 0.25, sy + sh * 0.5 - 0.25, z)], "screen",
			Vector((0, -1, 0)))


# ------------------------------------------------------------------ maglev

def _maglev(b, h, rng, parts) -> None:
	"""A maglev terminus on the station's roof: the guideway running out
	past the hall on pylons, a train waiting at the platform, the
	platform's roof on slim posts."""
	half, width, deck = parts["line"]
	# The guideway: a deep beam, lit along both sides, rails on top.
	b.box(G(-half, deck, width * 0.5), G(half, deck + 1.0, -width * 0.5), "concrete_dark", top="metal")
	for s in (-1.0, 1.0):
		y = s * (width * 0.5 + 0.01)
		b.box((-half, y - 0.02, deck + 0.45), (half, y + 0.02, deck + 0.55), "trim")
		b.box((-half, s * 0.85 - 0.08, deck + 1.0), (half, s * 0.85 + 0.08, deck + 1.12), "metal", skip=("-z",))
	for x in parts["pylons"]:
		b.box((x - 0.7, -0.7, 0.0), (x + 0.7, 0.7, deck), "concrete")
		b.box((x - 0.75, -0.75, deck - 1.2), (x + 0.75, 0.75, deck), "metal")
		b.box((x - 0.72, -0.72, deck - 0.8), (x + 0.72, 0.72, deck - 0.7), "trim")
		b.box((x - 0.8, -0.8, 0.0), (x + 0.8, 0.8, 0.5), "concrete_dark")
	# Buffer stops at the ends.
	for s in (-1.0, 1.0):
		x = s * (half - 0.3)
		b.box((x - 0.3, -1.2, deck + 1.0), (x + 0.3, 1.2, deck + 1.8), "metal")
		b.box((x - 0.31, -1.0, deck + 1.5), (x + 0.31, 1.0, deck + 1.65), "trim")
	t_half, t_w, t_h = parts["train"]
	train(b, t_half, t_w, t_h, deck + 1.15)
	# The platform's roof: a thin slab on slim posts, lit underneath and
	# along its edges.
	c_half, c_depth, c_y = parts["canopy"]
	b.box((-c_half, -c_depth, c_y), (c_half, c_depth, c_y + 0.35), "metal", bottom="concrete_dark")
	for s in (-1.0, 1.0):
		b.box((-c_half, s * c_depth - 0.03, c_y + 0.1), (c_half, s * c_depth + 0.03, c_y + 0.2), "trim")
	for x in (-c_half + 3.0, -c_half * 0.35, c_half * 0.35, c_half - 3.0):
		b.box((x - 1.4, -c_depth + 0.4, c_y - 0.02), (x + 1.4, c_depth - 0.4, c_y), "glow")
	for x in (-11.0, -4.0, 4.0, 11.0):
		for y in (-2.6, 2.6):
			b.box((x - 0.15, y - 0.15, h), (x + 0.15, y + 0.15, c_y), "metal")


# ------------------------------------------------------------------ citadel

def _citadel(b, h, rng, parts) -> None:
	"""The clan hall as a guild's citadel: banner towers either side of its
	front, each hung with a long banner in the hall's colour, and a keep on
	the roof behind with the clans' crest lit on its face."""
	for (tx, tz, side, tall) in parts["towers"]:
		c = G(tx, 0, tz)
		hs = side * 0.5
		b.box((c.x - hs, c.y - hs, 0.0), (c.x + hs, c.y + hs, tall), "concrete")
		b.box((c.x - hs - 0.1, c.y - hs - 0.1, 0.0), (c.x + hs + 0.1, c.y + hs + 0.1, PLINTH + 0.4), "concrete_dark")
		# Pilasters up the corners, a lit band under the top, slit windows.
		for (dx, dy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
			x = c.x + dx * (hs - 0.3)
			y = c.y + dy * (hs - 0.3)
			b.box((x - 0.35, y - 0.35, 0.0), (x + 0.35, y + 0.35, tall + 0.6), "metal")
		b.box((c.x - hs - 0.05, c.y - hs - 0.05, tall - 2.2), (c.x + hs + 0.05, c.y + hs + 0.05, tall - 2.0), "trim")
		for (nx, ny) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
			for z0 in (6.0, 11.0, 16.0):
				x = c.x + nx * (hs + 0.01)
				y = c.y + ny * (hs + 0.01)
				if nx:
					b.box((x - 0.02, y - 0.25, z0), (x + 0.02, y + 0.25, z0 + 3.0), "glass_lit")
				else:
					b.box((x - 0.25, y - 0.02, z0), (x + 0.25, y + 0.02, z0 + 3.0), "glass_lit")
		# The cap: a steep pyramid, glowing edges.
		top = Vector((c.x, c.y, tall + 4.0))
		corners = [Vector((c.x + dx * hs, c.y + dy * hs, tall)) for (dx, dy) in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
		for i in range(4):
			p0 = corners[i]
			p1 = corners[(i + 1) % 4]
			mid = (p0 + p1) * 0.5
			b.face([p0, p1, top], "metal", mid - Vector((c.x, c.y, mid.z)) + Vector((0, 0, 0.5)))
			concourse.beam(b, p0, top, Vector((1, 1, 0)), 0.12, 0.12, "trim")
		# The banner, hung from a rod down the tower's front.
		fy = c.y - hs - 0.14
		b.box((c.x - 1.9, fy - 0.08, tall - 3.0), (c.x + 1.9, fy + 0.08, tall - 2.8), "metal")
		bw = 1.6
		bottom = 6.5
		b.face([(c.x - bw, fy, bottom + 1.2), (c.x, fy, bottom), (c.x + bw, fy, bottom + 1.2), (c.x + bw, fy, tall - 3.0),
				(c.x - bw, fy, tall - 3.0)], "banner", Vector((0, -1, 0)))
		# Its device: a lit diamond over a bar.
		mid_z = (bottom + tall) * 0.55
		dy = fy - 0.02
		b.face([(c.x, dy, mid_z + 1.6), (c.x + 1.0, dy, mid_z), (c.x, dy, mid_z - 1.6), (c.x - 1.0, dy, mid_z)], "trim",
				Vector((0, -1, 0)))
		b.box((c.x - 1.3, dy - 0.01, mid_z - 2.6), (c.x + 1.3, dy + 0.01, mid_z - 2.3), "trim")
	# The keep: a tall block on the roof at the back, the crest on its face.
	kw, kz0, kz1, ktop = parts["keep"]
	y0 = -kz0
	y1 = -kz1
	b.box((-kw, y0, h), (kw, y1, ktop), "concrete", skip=("-z",), top="concrete_dark")
	b.box((-kw - 0.1, y0 - 0.1, ktop - 0.6), (kw + 0.1, y1 + 0.1, ktop), "metal")
	b.box((-kw - 0.12, y0 - 0.12, ktop - 0.45), (kw + 0.12, y1 + 0.12, ktop - 0.35), "trim")
	# Fins up its face where a fort would have merlons, kept on the walls
	# (its roof is walked on).
	x = -kw + 0.6
	while x < kw - 0.3:
		b.box((x - 0.15, y0 - 0.3, ktop - 2.4), (x + 0.15, y0, ktop + 0.6), "metal")
		x += 1.5
	# Tall lit windows down its sides, the crest on its front.
	for xs in (-kw + 1.2, kw - 1.2):
		b.box((xs - 0.3, y0 - 0.02, h + 1.0), (xs + 0.3, y0, ktop - 1.4), "glass_lit")
	cz = (h + ktop) * 0.5 + 0.4
	cy = y0 - 0.03
	b.face([(0, cy, cz + 2.4), (1.7, cy, cz), (0, cy, cz - 2.4), (-1.7, cy, cz)], "trim", Vector((0, -1, 0)))
	b.face([(0, cy - 0.01, cz + 1.5), (1.0, cy - 0.01, cz), (0, cy - 0.01, cz - 1.5), (-1.0, cy - 0.01, cz)], "banner",
			Vector((0, -1, 0)))


def mast(b, foot: Vector, centre: Vector, tall: float) -> None:
	"""A floodlight mast: four steel legs braced every few metres, a lamp
	frame on top facing `centre`, its lamps glowing."""
	leg = 0.32
	for (dx, dy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
		x = foot.x + dx * leg
		y = foot.y + dy * leg
		b.box((x - 0.07, y - 0.07, 0.0), (x + 0.07, y + 0.07, tall), "metal")
	z = 1.5
	while z < tall - 1.0:
		for (ax, ay, bx, by) in ((-1, -1, 1, -1), (1, -1, 1, 1), (1, 1, -1, 1), (-1, 1, -1, -1)):
			concourse.beam(b, Vector((foot.x + ax * leg, foot.y + ay * leg, z)),
					Vector((foot.x + bx * leg, foot.y + by * leg, z + 2.2)), Vector((0, 0, 1)), 0.05, 0.05, "metal")
		z += 2.2
	b.box((foot.x - 0.5, foot.y - 0.5, 0.0), (foot.x + 0.5, foot.y + 0.5, 0.4), "concrete_dark")
	# The lamp frame: a panel tipped toward the drum, a grid of lamps.
	to = (centre - foot)
	to.z = 0.0
	to.normalize()
	side = Vector((-to.y, to.x, 0))
	top = Vector((foot.x, foot.y, tall))
	b.box((foot.x - 0.45, foot.y - 0.45, tall - 0.3), (foot.x + 0.45, foot.y + 0.45, tall + 0.3), "metal")
	panel = top + to * 0.5 + Vector((0, 0, 0.6))
	up = Vector((0, 0, 1)) * 0.8 - to * 0.45
	concourse.beam(b, panel - up, panel + up, side, 3.2, 0.25, "metal")
	face = to.normalized() * 0.14
	for i in range(4):
		for k in range(2):
			o = panel + side * (-1.2 + 0.8 * i) + up * (-0.45 + 0.9 * k) + face
			b.face([o - side * 0.3 - up * 0.32, o + side * 0.3 - up * 0.32, o + side * 0.3 + up * 0.32,
					o - side * 0.3 + up * 0.32], "glow", to + Vector((0, 0, -0.5)))


def train(b, half: float, width: float, tall: float, z0: float) -> None:
	"""A maglev train waiting at the platform: three cars along x, each a
	rounded body (flat sides, a curved roof) on a dark skirt, a band of lit
	windows, a stripe in the line's colour, noses tapered at either end."""
	gap = 0.35
	cars = 3
	length = (half * 2.0 - gap * (cars - 1)) / cars
	hw = width * 0.5
	# The body's section: x along, (y, z) round the profile from the
	# skirt up one side, over the roof and down the other.
	prof = [(hw * 0.86, 0.0), (hw, 0.5), (hw, tall * 0.72), (hw * 0.82, tall * 0.92), (hw * 0.45, tall),
			(-hw * 0.45, tall), (-hw * 0.82, tall * 0.92), (-hw, tall * 0.72), (-hw, 0.5), (-hw * 0.86, 0.0)]
	mats = ["concrete_dark", "concrete", "concrete", "concrete", "concrete", "concrete", "concrete", "concrete",
			"concrete_dark"]
	for c in range(cars):
		x0 = -half + c * (length + gap)
		x1 = x0 + length
		nose0 = c == 0
		nose1 = c == cars - 1
		bx0 = x0 + (3.2 if nose0 else 0.0)
		bx1 = x1 - (3.2 if nose1 else 0.0)
		for i in range(len(prof) - 1):
			(y0, z_0), (y1, z_1) = prof[i], prof[i + 1]
			n = Vector((0, (y0 + y1) * 0.5, (z_0 + z_1) * 0.5 - tall * 0.5))
			b.face([(bx0, y0, z0 + z_0), (bx1, y0, z0 + z_0), (bx1, y1, z0 + z_1), (bx0, y1, z0 + z_1)], mats[i], n)
		# The ends: a flat end at a coupling, a tapered nose at the front.
		for (bx, nose, sign) in ((bx0, nose0, -1.0), (bx1, nose1, 1.0)):
			ring = [Vector((bx, y, z0 + z)) for (y, z) in prof]
			if nose:
				tip = Vector((bx + sign * 3.2, 0.0, z0 + tall * 0.35))
				for i in range(len(ring) - 1):
					mid = (ring[i] + ring[i + 1]) * 0.5
					b.face([ring[i], ring[i + 1], tip], "glass" if ring[i].z > z0 + tall * 0.6 and ring[i + 1].z > z0 + tall * 0.6
							else "concrete", Vector((sign, 0, 0)) + (mid - Vector((bx, 0, z0 + tall * 0.5))) * 0.3)
				b.face(ring + [tip], "concrete_dark", Vector((0, 0, -1)))
			else:
				b.face(ring, "concrete_dark", Vector((sign, 0, 0)))
		# Windows and the stripe, a hair proud of each side.
		for s in (-1.0, 1.0):
			y = s * (hw + 0.012)
			b.box((bx0 + 0.6, y - 0.01, z0 + tall * 0.45), (bx1 - 0.6, y + 0.01, z0 + tall * 0.68), "glass_lit")
			b.box((x0 + 0.3, y - 0.01, z0 + tall * 0.3), (x1 - 0.3, y + 0.01, z0 + tall * 0.36), "trim")
			# Doors: two a car, darker panels in the window band.
			for t in (0.3, 0.7):
				dx = bx0 + (bx1 - bx0) * t
				b.box((dx - 0.6, y - 0.015, z0 + 0.5), (dx + 0.6, y + 0.015, z0 + tall * 0.8), "metal")
