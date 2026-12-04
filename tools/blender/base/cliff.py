"""The home base's cliffside kit (`HomeBase._build_cliff_view`): the rock the
gallery is cut into and the landing deck out over the drop, view only,
seen through the gallery's glass (`Look.base_kit`).

	tools/blender/run.sh tools/blender/base/cliff.py -- --export assets/base
	tools/blender/run.sh tools/blender/base/cliff.py -- --render /tmp/cliff   # studio shots

Built at the game's size, +Z up, +Y toward Godot's -Z (into the cliff).
The rock's origin is the base's: the gallery's floor in its middle, its
front wall's outer face 8.5 m toward -Y. It is faceted boulders (seeded, so a
rebuild makes the same rock): a face under the floor falling away out of
sight, an outcrop beyond each end of the gallery framing the view, and an
overhang over its roof, none of it inside the gallery or its end rooms.
The deck's origin is the middle of its near edge on the floor's level,
reaching out toward -Y. The measures here follow `HomeBase.HUB_SIZES["cliff"]`
and `CLIFF_DECK_AT`: change them together. What every piece is built with
is in `kit.py`.
"""

import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(__file__))
from kit import Piece, build  # noqa: E402

HALF_X = 22.0            # HUB_SIZES["cliff"].x / 2
FACE = -8.5              # the front wall's outer face (Godot z 8.5)
ROOF = 7.5               # HUB_SIZES["cliff"].y
ROOMS = 22.5 + 9.75 + 0.6   # the end rooms reach this far out (x)
DECK = (12.0, 13.5)      # the deck: wide (x), out (y)


def boulder(p: Piece, rng: random.Random, centre: Vector, radius: float, surface: str = "rock") -> None:
	"""A faceted boulder: an icosphere squashed and turned at random, its
	points pushed in and out."""
	geom = bmesh.ops.create_icosphere(p.bm, subdivisions=2, radius=1.0)
	verts = geom["verts"]
	for v in verts:
		v.co *= 1.0 + rng.uniform(-0.22, 0.18)
	stretch = Matrix.Diagonal((radius * rng.uniform(0.8, 1.3), radius * rng.uniform(0.7, 1.1), radius * rng.uniform(0.7, 1.2), 1.0))
	turn = Matrix.Rotation(rng.uniform(0, math.tau), 4, "Z") @ Matrix.Rotation(rng.uniform(-0.4, 0.4), 4, "X")
	bmesh.ops.transform(p.bm, matrix=Matrix.Translation(centre) @ turn @ stretch, verts=verts)
	slot = p._slot(surface)
	for f in {f for v in verts for f in v.link_faces}:
		f.material_index = slot


## How far a boulder can reach from its centre, at most: its radius
## stretched and pushed out (`boulder`).
REACH = 1.3 * 1.22


def clear(centre: Vector, r: float) -> bool:
	"""True if a boulder of radius `r` at `centre` stays out of the gallery,
	its end rooms and the corridor behind: wholly under the floor, over the
	roof, in front of the face, or beyond the end rooms."""
	reach = r * REACH
	if centre.z + reach < -0.3 or centre.z - reach > ROOF + 0.6:
		return True
	if centre.y + reach < FACE - 0.3:
		return True
	return abs(centre.x) - reach > ROOMS


def rock() -> bpy.types.Object:
	p = Piece("cliff_rock")
	rng = random.Random(11)

	def place(centre: Vector, r: float, dark: float = 0.25) -> None:
		if clear(centre, r):
			boulder(p, rng, centre, r, "rock" if rng.random() > dark else "rock_dark")

	# The face under the floor, rows of boulders falling away.
	for row in range(9):
		size = 4.5 + row * 1.6
		x = -70.0 + rng.uniform(0, size)
		while x < 70.0:
			r = size * rng.uniform(0.8, 1.15)
			y = FACE + r * 0.4 + rng.uniform(-1.0, 1.0)
			z = -r * REACH - 0.4 - row * size * 1.05
			place(Vector((x, y, z)), r)
			x += size * rng.uniform(1.0, 1.4)
	# An outcrop beyond each end, from below the floor to well over the roof,
	# out in front of the face: it frames the view.
	for side in (-1, 1):
		for k in range(40):
			r = rng.uniform(4.0, 9.0)
			place(Vector((side * rng.uniform(HALF_X + 4.0, ROOMS + 30.0), rng.uniform(FACE - 30.0, FACE + 4.0), rng.uniform(-25.0, 26.0))), r, 0.3)
		# Its root behind, beyond the end rooms.
		for k in range(10):
			r = rng.uniform(6.0, 10.0)
			place(Vector((side * rng.uniform(ROOMS + r * REACH, ROOMS + 30.0), rng.uniform(FACE, 20.0), rng.uniform(-20.0, 24.0))), r)
	# The mountain over the roof, set back from the face, and a short lip.
	x = -60.0
	while x < 60.0:
		r = rng.uniform(5.0, 8.0)
		place(Vector((x, rng.uniform(FACE + r * 0.6, 20.0), ROOF + 0.7 + r * REACH)), r)
		place(Vector((x + rng.uniform(-3, 3), rng.uniform(FACE + 8.0, 26.0), ROOF + 6.0 + r * 1.5)), r * 1.4)
		lip = rng.uniform(1.8, 2.8)
		place(Vector((x, FACE - lip * 0.3, ROOF + 0.7 + lip * REACH)), lip)
		x += r * 1.3
	return p.finish()


def deck() -> bpy.types.Object:
	"""A steel landing deck out over the drop: a plated slab with a lit edge,
	a hazard ring for the pad, railings on its three open sides, struts
	down to the rock under it and a lamp at each outer corner."""
	p = Piece("cliff_deck")
	w, out = DECK
	p.box((0, -out / 2, -0.3), (w, out, 0.6), "floor", bevel=0.05)
	p.box((0, -out / 2, -0.72), (w - 1.0, out - 1.0, 0.3), "beam")
	for side in (-1, 1):
		p.box((side * (w / 2 + 0.02), -out / 2, -0.15), (0.04, out, 0.06), "accent")
	p.box((0, -out - 0.02, -0.15), (w, 0.04, 0.06), "accent")
	# The pad's ring.
	ring = 4.6
	for k in range(28):
		a = math.tau * k / 28
		p.box((math.sin(a) * ring, -out / 2 + math.cos(a) * ring, 0.004), (0.5, 0.25, 0.01), "hazard",
				Matrix.Rotation(-a, 3, "Z"))
	# Railings.
	def rail(a: Vector, b: Vector) -> None:
		span = (b - a).length
		count = max(1, int(span / 2.0))
		for k in range(count + 1):
			at = a.lerp(b, k / count)
			p.box(at + Vector((0, 0, 0.55)), (0.08, 0.08, 1.1), "beam")
		p.beam(a + Vector((0, 0, 1.1)), b + Vector((0, 0, 1.1)), (0.07, 0.07), "rib")
		p.beam(a + Vector((0, 0, 0.55)), b + Vector((0, 0, 0.55)), (0.04, 0.04), "rib")
		p.beam(a + Vector((0, 0, 0.06)), b + Vector((0, 0, 0.06)), (0.03, 0.03), "accent")
	edge = Vector((w / 2 - 0.15, 0, 0))
	rail(Vector((-edge.x, -0.3, 0)), Vector((-edge.x, -out + 0.15, 0)))
	rail(Vector((edge.x, -0.3, 0)), Vector((edge.x, -out + 0.15, 0)))
	rail(Vector((-edge.x, -out + 0.15, 0)), Vector((edge.x, -out + 0.15, 0)))
	# Struts from under its outer half back down to the rock.
	for side in (-1, 1):
		p.beam(Vector((side * (w / 2 - 1.0), -out + 1.0, -0.9)), Vector((side * (w / 2 - 1.5), 1.0, -11.0)), (0.4, 0.4), "beam")
		p.beam(Vector((side * (w / 2 - 1.0), -out / 2, -0.9)), Vector((side * (w / 2 - 1.5), 1.0, -6.0)), (0.3, 0.3), "beam")
	# Lamps on posts at the outer corners.
	for side in (-1, 1):
		p.box((side * (w / 2 - 0.4), -out + 0.4, 1.0), (0.14, 0.14, 2.0), "beam")
		p.box((side * (w / 2 - 0.4), -out + 0.4, 2.05), (0.34, 0.34, 0.12), "glow")
	return p.finish()


build([rock, deck])
