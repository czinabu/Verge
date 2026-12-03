"""A chimney stack on a hall's roof: `width` square and `height` tall, its
collision box's size in the game, standing on z = 0. A square brick-red
base, a round shaft tapering up, steel bands, a ladder, the world's trim
band near the top and a flared, soot-black lip."""

import random

from bkit import Builder


def build(name: str, width: float, height: float, seed: int = 0):
	rng = random.Random(seed)
	b = Builder(name)
	hw = width * 0.5
	base_h = 2.2
	b.box((-hw, -hw, -0.3), (hw, hw, base_h), "concrete", top="concrete_dark")
	b.box((-hw - 0.08, -hw - 0.08, base_h - 0.25), (hw + 0.08, hw + 0.08, base_h), "concrete_dark")
	r0 = hw * 0.92
	r1 = hw * 0.74
	b.cylinder((0, 0), r0, base_h, height - 0.6, "concrete", sides=14, cap_top=False, radius_top=r1)
	for k in range(1, 5):
		z = base_h + (height - 0.6 - base_h) * k / 5.0
		r = r0 + (r1 - r0) * k / 5.0
		b.cylinder((0, 0), r + 0.05, z - 0.12, z + 0.12, "metal", sides=14, cap_top=False)
	b.cylinder((0, 0), r1 + 0.06, height - 2.65, height - 2.35, "trim", sides=14, cap_top=False)
	b.cylinder((0, 0), r1 + 0.04, height - 0.6, height, "concrete_dark", sides=14, cap_top=False, radius_top=r1 + 0.18)
	b.cylinder((0, 0), r1 - 0.12, height - 0.4, height + 0.01, "interior", sides=14, cap_top=True)
	# A ladder up one side.
	side = rng.choice((-1, 1))
	y = side * (r0 + 0.12)
	for x in (-0.22, 0.22):
		b.box((x - 0.03, y - 0.03, base_h), (x + 0.03, y + 0.03, height - 1.0), "metal")
	return b.build()
