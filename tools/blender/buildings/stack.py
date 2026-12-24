"""A chimney stack on a hall's roof: `width` square and `height` tall, its
collision box's size in the game, standing on z = 0. A square brick base, a
round rendered shaft tapering up with the render off it in patches, steel
bands, a caged ladder, the world's trim band near the top and a flared,
broken, smoke-black lip. Built from the close-up kit (`weathered.py`)."""

import math
import random

from mathutils import Vector

import weathered as wx
from bkit import UP, box_faces

SIDES = 20


def build(name: str, width: float, height: float, seed: int = 0):
	rng = random.Random(seed)
	b = wx.Weathered(name, seed + 1)
	hw = width * 0.5
	base = 2.2
	top = height - 0.6
	r0, r1 = hw * 0.92, hw * 0.74
	b.smoked = (height - 3.6, height + 0.4)
	for key, f in box_faces(width, width, base).items():
		past = 1.0 if key in ("-y", "+y") else 0.0
		wx.wall(b, f, [], 0.0, width, -0.3, base - 0.2, 0.0)
		wx.bar(b, f, -0.1 * past, -0.3, width + 0.1 * past, 0.35, -0.1, 0.1, "concrete_dark", bites=0.3, step=0.6)
		wx.bar(b, f, -0.1 * past, base - 0.3, width + 0.1 * past, base, -0.1, 0.1, "concrete_dark", bites=0.4, step=0.5)
		b.scars.append((f.at(rng.uniform(0.2, width - 0.2), rng.uniform(0.4, 1.8), 0.0), 1.1, 1.0))
	b.face([(-hw, -hw, base), (hw, -hw, base), (hw, hw, base), (-hw, hw, base)], "concrete_dark", UP)
	# The shaft, in rings close enough to be painted.
	n = round((top - base) / 0.55)
	rings = []
	for k in range(n + 1):
		t = k / n
		z = base + (top - base) * t
		r = r0 + (r1 - r0) * t
		rings.append([Vector((math.cos(a) * r, math.sin(a) * r, z)) for a in (math.tau * i / SIDES for i in range(SIDES))])
	b.soft = True
	_rings(b, rings)
	b.soft = False
	for _i in range(16):
		z = rng.uniform(base, top)
		a = rng.uniform(0, math.tau)
		b.scars.append((Vector((math.cos(a) * r0, math.sin(a) * r0, z)), rng.uniform(0.6, 1.3), 1.0))
	# Steel bands, each with its clamp.
	for k in range(1, 6):
		z = base + (top - base) * k / 6.0
		r = r0 + (r1 - r0) * k / 6.0
		_band(b, r, z - 0.07, z + 0.07, 0.035, "metal")
		a = rng.uniform(0, math.tau)
		b.turned_box((math.cos(a) * (r + 0.05), math.sin(a) * (r + 0.05), z), (0.12, 0.2, 0.2), a, "metal")
	_band(b, r1 + 0.03, height - 2.65, height - 2.35, 0.04, "trim")
	# The lip: flared courses, the last of them broken.
	_band(b, r1, top - 0.12, top + 0.08, 0.08, "concrete_dark")
	_band(b, r1, top + 0.08, top + 0.28, 0.17, "concrete_dark")
	tops = [height + rng.uniform(-0.3, 0.0) if rng.random() < 0.75 else height - 0.32 for _i in range(SIDES)]
	tops[0] = height
	out, inn = r1 + 0.14, r1 - 0.14
	for i in range(SIDES):
		j = (i + 1) % SIDES
		a0, a1 = math.tau * i / SIDES, math.tau * j / SIDES
		d0, d1 = Vector((math.cos(a0), math.sin(a0), 0)), Vector((math.cos(a1), math.sin(a1), 0))
		low = UP * (top + 0.28)
		b.raw = 0.4
		wx._twisted(b, d0 * out + low, d1 * out + low, d1 * out + UP * tops[j], d0 * out + UP * tops[i], "concrete", d0 + d1)
		b.raw = 1.0
		wx._twisted(b, d0 * out + UP * tops[i], d1 * out + UP * tops[j], d1 * inn + UP * tops[j], d0 * inn + UP * tops[i], "concrete", UP)
		b.raw = 0.0
		wx._twisted(b, d0 * inn + UP * tops[i], d1 * inn + UP * tops[j], d1 * inn + UP * (top - 0.4), d0 * inn + UP * (top - 0.4), "interior", -d0 - d1)
	b.face([Vector((math.cos(math.tau * i / SIDES) * inn, math.sin(math.tau * i / SIDES) * inn, top - 0.4)) for i in range(SIDES)], "interior", UP)
	# A ladder up one side in its cage.
	side = rng.choice((-1, 1))
	z = base
	while z < top - 0.4:
		y = side * (r0 + (r1 - r0) * (z - base) / (top - base) + 0.16)
		b.box((-0.22, y - 0.012, z), (0.22, y + 0.012, z + 0.025), "metal")
		z += 0.32
	for x in (-0.22, 0.22):
		b.tube([(x, side * (r0 + 0.16), base), (x, side * (r1 + 0.16), top - 0.2)], 0.025, "metal", 4)
	hoops = []
	z = base + 2.2
	while z < top - 0.3:
		y = side * (r0 + (r1 - r0) * (z - base) / (top - base) + 0.16)
		hoop = [Vector((-0.3 * math.cos(math.pi * i / 6), y + side * 0.42 * math.sin(math.pi * i / 6), z)) for i in range(7)]
		b.tube(hoop, 0.015, "metal", 3)
		hoops.append(hoop)
		z += 1.3
	for i in (1, 3, 5):
		b.tube([hoop[i] for hoop in hoops], 0.012, "metal", 3)
	return b.build()


def _rings(b, rings: list, mat: str = "concrete") -> None:
	for k in range(len(rings) - 1):
		for i in range(SIDES):
			j = (i + 1) % SIDES
			out = rings[k][i] + rings[k][j]
			b.face([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]], mat, Vector((out.x, out.y, 0)))


def _band(b, r: float, z0: float, z1: float, out: float, mat: str) -> None:
	"""A ring round the shaft, `out` proud of radius `r`."""
	def at(radius, z):
		return [Vector((math.cos(math.tau * i / SIDES) * radius, math.sin(math.tau * i / SIDES) * radius, z)) for i in range(SIDES)]

	lo, hi, lo_in, hi_in = at(r + out, z0), at(r + out, z1), at(r - 0.08, z0), at(r - 0.08, z1)
	_rings(b, [lo, hi], mat)
	for i in range(SIDES):
		j = (i + 1) % SIDES
		b.face([hi[i], hi[j], hi_in[j], hi_in[i]], mat, UP)
		b.face([lo[i], lo[j], lo_in[j], lo_in[i]], mat, -UP)
