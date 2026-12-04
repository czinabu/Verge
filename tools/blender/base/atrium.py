"""The home base's atrium kit (`HomeBase._build_loft`): its two stairs, its
balcony piers and the truss under its skylight, each a model the game hangs
in place of a greybox ramp, box or frame (`Look.base_kit`).

	tools/blender/run.sh tools/blender/base/atrium.py -- --export assets/base
	tools/blender/run.sh tools/blender/base/atrium.py -- --render /tmp/atrium   # studio shots

Each piece is built at its size in the game, +Z up, its origin where the
game places it: a stair's at the middle of its foot on the floor, rising
toward +Y (Godot's -Z); a pier's at the middle of its foot; the truss's at
the ceiling over the middle, hanging below it. The measures here follow
`HomeBase.LOFTS["atrium"]` and `HUB_SIZES["atrium"]`: change them together.

What every piece is built with is in `kit.py`.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
from kit import Piece, build, stair  # noqa: E402

# HomeBase's measures (see the module's doc).
UP = 6.6                 # LOFTS["atrium"]["up"]: the deck's top
STAIR_WIDE = 2.4         # "stair_wide"
STAIR_RUN = 2.0 + 10.0   # "stair_from" to the deck's inner edge (z/2 - "deck")
HIGH = 14.5              # HUB_SIZES["atrium"].y
SKY = 2.0 * 10.0 - 2.0   # the skylight's span: inside the balcony, a metre in
PIER = 0.6


def pier(tall: float, name: str) -> bpy.types.Object:
	"""A square steel pier with a plinth, a cap and a lit channel down two
	opposite faces."""
	p = Piece(name)
	p.box((0, 0, 0.12), (PIER + 0.16, PIER + 0.16, 0.24), "kick", bevel=0.03)
	p.box((0, 0, tall / 2), (PIER, PIER, tall), "seal", bevel=0.05)
	p.box((0, 0, tall - 0.18), (PIER + 0.12, PIER + 0.12, 0.3), "beam", bevel=0.03)
	for face in (-1, 1):
		p.box((face * (PIER / 2 + 0.005), 0, tall / 2), (0.03, 0.14, tall - 0.8), "beam")
		p.box((face * (PIER / 2 + 0.02), 0, tall / 2), (0.01, 0.05, tall - 1.0), "accent")
		p.box((0, face * (PIER / 2 + 0.005), tall / 2), (0.36, 0.02, tall - 0.8), "rib")
	return p.finish()


def skylight() -> bpy.types.Object:
	"""The truss over the skylight, hung from the ceiling: a deep frame round
	it, main girders each way every quarter, a lattice of diagonals in each
	main girder, and a pendant lamp where the girders cross."""
	p = Piece("atrium_skylight")
	half = SKY / 2
	deep = 0.7
	# The frame round it.
	for side in (-1, 1):
		p.box((side * (half + 0.15), 0, -deep / 2), (0.3, SKY + 0.6, deep), "beam")
		p.box((0, side * (half + 0.15), -deep / 2), (SKY + 0.6, 0.3, deep), "beam")
		p.box((side * (half + 0.01), 0, -deep + 0.02), (0.04, SKY, 0.04), "accent")
		p.box((0, side * (half + 0.01), -deep + 0.02), (SKY, 0.04, 0.04), "accent")
	# Main girders: a top and a bottom chord with diagonals between.
	for i in (1, 2, 3):
		at = -half + SKY * i / 4
		for axis in ("x", "y"):
			def pt(u: float, z: float) -> Vector:
				return Vector((at, u, z)) if axis == "x" else Vector((u, at, z))
			p.beam(pt(-half, -0.08), pt(half, -0.08), (0.16, 0.16), "beam")
			p.beam(pt(-half, -deep + 0.08), pt(half, -deep + 0.08), (0.16, 0.16), "beam")
			bays = 12
			for k in range(bays):
				u0 = -half + SKY * k / bays
				u1 = -half + SKY * (k + 1) / bays
				lo, hi = (-deep + 0.08, -0.08) if k % 2 == 0 else (-0.08, -deep + 0.08)
				p.beam(pt(u0, lo), pt(u1, hi), (0.06, 0.06), "rib")
	# A pendant lamp where the middle girders cross.
	p.box((0, 0, -deep - 0.6), (0.04, 0.04, 1.2), "rib")
	p.box((0, 0, -deep - 1.25), (1.4, 1.4, 0.12), "beam", bevel=0.03)
	p.box((0, 0, -deep - 1.32), (1.2, 1.2, 0.02), "glow")
	return p.finish()


build([
	lambda: stair(STAIR_RUN, UP, STAIR_WIDE, "atrium_stair"),
	lambda: pier(UP - 0.5, "atrium_pier"),
	lambda: pier(HIGH, "atrium_pier_tall"),
	skylight,
])
