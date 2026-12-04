"""A Concourse civic building: the clan hall, the quarters' lobby, the arena's
gatehouse, the transit hall. `w` along its front (x), `d` deep (y), `h`
up, its collision box's size in the game; `storey` the game's floor
height. The front faces -y (the game's +z).

A dark plinth; across the front, tall glass curtain walls behind steel
fins either side of a plain alloy bay in the middle (`bay` wide), where the
game hangs the building's sign and its way in, a lit seam up each side of
it; a deep cornice over the whole front, lit along its nose. The sides
and back are alloy panels with reveals and a band of tall slit windows.
A flat roof with a coping, a rail and a few plant housings.
"""

import random

import concourse
from bkit import Builder, box_faces, joints


def build(name: str, w: float, d: float, h: float, storey: float = 4.5, bay: float = 8.0, seed: int = 0,
		front: str = "-y"):
	rng = random.Random(seed)
	b = Builder(name)
	faces = box_faces(w, d, h)
	plinth = 0.6
	cornice = 1.3
	for key, f in faces.items():
		holes = []
		mid = f.width * 0.5
		top = h - cornice - 0.2
		if key == front:
			left = mid - bay * 0.5
			right = mid + bay * 0.5
			for (x0, x1) in ((0.8, left - 0.5), (right + 0.5, f.width - 0.8)):
				if x1 - x0 > 1.2:
					holes.append(concourse.curtain(b, f, x0, plinth, x1, top, rng, storey, pane=1.5, depth=0.4,
							lit=0.85, fins=0.4))
			# The bay's sides: lit seams from the plinth to the cornice.
			for x in (left - 0.2, right + 0.08):
				concourse.seam(b, f, x, plinth, x + 0.12, h - cornice)
			# Faint panel joints across the bay, flush enough to sit behind a sign.
			joints(b, f, [], [plinth + (h - cornice - plinth) * t for t in (0.25, 0.5, 0.75)], [(0.0, 0.0, left, h),
					(right, 0.0, f.width, h)], plinth, h - cornice)
		else:
			# Slits: tall narrow windows in a band, about every 3 m.
			usable = f.width - 2.0
			n = max(1, int(usable / 3.0))
			step = usable / n
			for i in range(n):
				cx = 1.0 + step * (i + 0.5)
				holes.append(concourse.curtain(b, f, cx - 0.35, plinth + 0.6, cx + 0.35, top - 0.4, rng, storey,
						pane=0.7, depth=0.3, lit=0.5))
			zs = []
			z = plinth + 1.5
			while z < h - cornice - 0.3:
				zs.append(z)
				z += 1.5
			joints(b, f, [1.0 + step * i for i in range(n + 1)], zs, holes, plinth, h - cornice)
		f.wall(b, holes, "concrete", z_from=plinth, z_to=h)
		# The plinth, standing a little proud.
		f.slab(b, -0.08, 0.0, f.width + 0.08, plinth, 0.0, 0.08, "concrete_dark")
		# The cornice: deep over the front, shallow elsewhere, lit along its nose.
		out = 0.7 if key == front else 0.25
		f.slab(b, -out, h - cornice, f.width + out, h - cornice + 0.35, 0.0, out, "metal")
		f.slab(b, -out, h - cornice + 0.12, f.width + out, h - cornice + 0.2, out, out + 0.02, "trim")
		if key == front:
			# A soffit light under the cornice along the glass.
			f.slab(b, 0.8, h - cornice - 0.02, f.width - 0.8, h - cornice, 0.2, 0.5, "glow")
	concourse.corners(b, faces, h - cornice, plinth)
	concourse.roof(b, w, d, h, rng, units=3 if w * d > 200.0 else 1)
	concourse.roof_rail(b, w, d, h)
	return b.build()
