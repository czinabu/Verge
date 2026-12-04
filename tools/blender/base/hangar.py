"""The home base's hangar kit (`HomeBase._build_loft`, `_hangar_middle`):
its arched roof, the great shutter over its front wall, its two catwalk
stairs and the gunship parked on its floor, each a model the game hangs in
place of a greybox or over the plain shell (`Look.base_kit`).

	tools/blender/run.sh tools/blender/base/hangar.py -- --export assets/base
	tools/blender/run.sh tools/blender/base/hangar.py -- --render /tmp/hangar   # studio shots

Each piece is built at its size in the game, +Z up, +Y toward Godot's -Z
(the back of the hangar), its origin where the game places it: the roof's
on the floor in the middle of the hall; the shutter's on the floor in the
middle of the front wall's inner face, built out from it toward +Y; a
stair's at the middle of its foot; the gunship's on the floor under its
middle, nose toward -Y (the way out), inside the solid boxes the game
gives it (`HANGAR_SHIP_SOLIDS`). The measures here follow
`HomeBase.HUB_SIZES["hangar"]` and `LOFTS["hangar"]`: change them together.
What every piece is built with is in `kit.py`.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(__file__))
from kit import Piece, build, stair  # noqa: E402

# HomeBase's measures (see the module's doc).
WIDE = 30.0              # HUB_SIZES["hangar"].x
HIGH = 15.0              # HUB_SIZES["hangar"].y: the arch's crown
LONG = 44.0              # HUB_SIZES["hangar"].z
UP = 6.6                 # LOFTS["hangar"]["up"]
STAIR_WIDE = 2.4         # "stair_wide"
STAIR_RUN = 22.0 - 3.0 - 3.0   # "stair_from" (-3) to the deck's inner edge (z/2 - "deck")
SPRING = 11.2            # where the arch springs from the side walls: clear of the upper doorways' plates
SHUTTER = 11.1           # half the shutter's width: clear of the deploy area (to x 10.6)


def roof() -> bpy.types.Object:
	"""A segmental barrel vault from wall to wall down the hall's length:
	plated, with a deep rib every four metres, a cornice along each
	springing, and two lit strips either side of the crown."""
	p = Piece("hangar_roof")
	rise = HIGH - SPRING
	half = WIDE / 2
	radius = (rise * rise + half * half) / (2 * rise)
	centre = HIGH - radius
	reach = math.asin(half / radius)
	bays = 24

	def arc(a: float, inset: float = 0.0) -> tuple:
		return (math.sin(a) * (radius - inset), centre + math.cos(a) * (radius - inset))

	for k in range(bays):
		a0 = -reach + 2 * reach * k / bays
		a1 = -reach + 2 * reach * (k + 1) / bays
		x0, z0 = arc(a0)
		x1, z1 = arc(a1)
		lit = k in (bays // 2 - 3, bays // 2 + 2)
		# A plate along the whole length between these two angles.
		mid_a = (a0 + a1) / 2
		mx, mz = arc(mid_a, -0.08)
		width = math.hypot(x1 - x0, z1 - z0) + 0.02
		rot = Matrix.Rotation(mid_a, 3, "Y")
		p.box((mx, 0, mz), (width, LONG, 0.16), "glow" if lit else "seal", rot)
	# Ribs: the arch traced in short straight members, every four metres.
	ribs = int(LONG / 4) + 1
	for i in range(ribs):
		y = -LONG / 2 + 0.3 + (LONG - 0.6) * i / (ribs - 1)
		for k in range(bays):
			a0 = -reach + 2 * reach * k / bays
			a1 = -reach + 2 * reach * (k + 1) / bays
			x0, z0 = arc(a0, 0.32)
			x1, z1 = arc(a1, 0.32)
			p.beam((x0, y, z0), (x1, y, z1), (0.36, 0.5), "beam")
	# Purlins: light members down the length tying the ribs.
	for k in range(2, bays - 1, 4):
		a = -reach + 2 * reach * k / bays
		x, z = arc(a, 0.62)
		p.beam((x, -LONG / 2, z), (x, LONG / 2, z), (0.16, 0.16), "rib")
	# The cornice along each springing, lit underneath.
	for side in (-1, 1):
		p.box((side * (half - 0.35), 0, SPRING - 0.25), (0.7, LONG, 0.5), "beam")
		p.box((side * (half - 0.66), 0, SPRING - 0.52), (0.06, LONG - 0.4, 0.04), "accent")
	return p.finish()


def shutter() -> bpy.types.Object:
	"""The great shutter over the front wall: a frame of hazard-banded posts
	and a header with warning lamps, and ribbed slats filling it, left open
	round the way out (the game's `Door`, 2.7 wide and 3.1 high)."""
	p = Piece("hangar_door")
	top = SPRING - 0.6
	# Posts, hazard banded.
	for side in (-1, 1):
		x = side * (SHUTTER + 0.4)
		p.box((x, 0.25, top / 2), (0.8, 0.5, top), "beam", bevel=0.03)
		for k in range(int(top / 1.2)):
			p.box((x, 0.51, 0.3 + k * 1.2), (0.82, 0.02, 0.6), "hazard")
		p.box((side * (SHUTTER + 0.02), 0.45, top / 2), (0.05, 0.05, top - 0.4), "accent")
	# The header and its lamps.
	p.box((0, 0.3, top + 0.35), (2 * SHUTTER + 1.6, 0.6, 0.7), "beam", bevel=0.03)
	for x in (-SHUTTER * 0.6, 0.0, SHUTTER * 0.6):
		p.box((x, 0.62, top + 0.35), (0.6, 0.05, 0.22), "glow")
	# The slats, 0.1 deep so the wall mirror (0.16 out) stays clear, left
	# open round the door.
	slat = 0.36
	door_half = 1.6
	door_top = 3.3
	n = int(top / slat)
	for k in range(n):
		z = slat * (k + 0.5)
		if z + slat / 2 < door_top:
			for side in (-1, 1):
				span = SHUTTER - door_half
				p.box((side * (door_half + span / 2), 0.05, z), (span, 0.1, slat - 0.04), "seal")
		else:
			p.box((0, 0.05, z), (2 * SHUTTER, 0.1, slat - 0.04), "seal")
	# A lintel and jambs round the way out.
	p.box((0, 0.1, door_top + 0.1), (2 * door_half + 0.3, 0.2, 0.2), "beam")
	for side in (-1, 1):
		p.box((side * (door_half + 0.05), 0.1, door_top / 2), (0.1, 0.2, door_top), "beam")
	return p.finish()


def gunship() -> bpy.types.Object:
	"""A blunt twin-engined gunship on its skids, nose toward -Y: a hull with
	a glazed cockpit, a wing with an engine pod at each tip, a tail boom
	with twin fins, and lit engine faces. It stays inside the game's solid
	boxes: the hull (1.9 x 2.3 x 7.6) and the wing (9.2 x 0.5 x 2.6, its top
	1.7 up, 0.4 toward the nose)."""
	p = Piece("hangar_gunship")
	# The hull: a deep box with chamfered edges, and the cockpit before it.
	p.box((0, 0.3, 1.15), (1.8, 4.6, 1.5), "paint", bevel=0.18)
	p.box((0, -2.5, 1.0), (1.6, 1.4, 1.2), "paint", bevel=0.2)
	p.box((0, -2.55, 1.6), (1.3, 1.1, 0.5), "glass", bevel=0.12)
	p.box((0, -3.4, 0.9), (1.0, 0.5, 0.7), "paint", bevel=0.15)
	p.box((0, 0.6, 2.05), (1.2, 2.6, 0.3), "seal", bevel=0.08)
	# The tail boom and fins.
	p.box((0, 3.2, 1.45), (0.6, 1.6, 0.5), "paint", bevel=0.1)
	for side in (-1, 1):
		p.box((side * 0.5, 3.6, 1.95), (0.08, 0.7, 0.8), "paint")
		p.box((side * 0.5, 3.55, 1.65), (0.1, 0.6, 0.06), "hazard")
	# The wing, and an engine pod at each tip.
	p.box((0, -0.4, 1.45), (9.0, 2.2, 0.22), "paint", bevel=0.05)
	for side in (-1, 1):
		x = side * 4.0
		p.box((x, -0.4, 1.45), (0.9, 2.5, 0.48), "seal", bevel=0.12)
		p.box((x, 0.86, 1.45), (0.7, 0.04, 0.32), "accent")
		p.box((x, -1.66, 1.45), (0.72, 0.04, 0.36), "beam")
		p.box((side * 4.42, -0.4, 1.45), (0.06, 2.0, 0.08), "hazard")
	# Skids under it.
	for side in (-1, 1):
		p.box((side * 0.75, 0.0, 0.08), (0.12, 5.6, 0.12), "beam")
		for y in (-1.8, 1.6):
			p.box((side * 0.75, y, 0.3), (0.1, 0.1, 0.45), "beam")
	return p.finish()


build([
	roof,
	shutter,
	lambda: stair(STAIR_RUN, UP, STAIR_WIDE, "hangar_stair"),
	gunship,
])
