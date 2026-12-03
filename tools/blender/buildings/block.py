"""A war-worn concrete block: the Foundry's tall shells, Signal Hill's relay
station, the Breach's guard houses. `w` along x, `d` along y, `h` up, its
collision box's size in the game.

Storeys about 3.3 m, a plinth, a ledge at each floor, corner piers, deep-set
windows in steel frames (a few still lit, more blown out to the dark), a
cornice and a parapet knocked down in places with the pieces on the roof,
drainpipes, a door on the front and a few wall units.
"""

import math
import random

from bkit import Builder, box_faces, joints, lamp, parapet, ring, roof_kit, window

STOREY = 3.3
SUNK = 1.5


def build(name: str, w: float, d: float, h: float, seed: int = 0, front: str = "-y"):
	rng = random.Random(seed)
	b = Builder(name)
	floors = max(1, round(h / STOREY))
	storey = h / floors
	faces = box_faces(w, d, h + SUNK, -SUNK)
	pier = 0.55 if min(w, d) > 5.5 else 0.4
	small = h <= 4.5
	for key, f in faces.items():
		holes = []
		usable = f.width - pier * 2.0 - 0.4
		bays = max(1, round(usable / (2.6 if small else 3.0)))
		bay = usable / bays
		win_w = min(1.7, bay * 0.58)
		for k in range(floors):
			floor_z = SUNK + k * storey
			win_h = min(1.75, storey * 0.52)
			sill = floor_z + min(0.95, storey * 0.3)
			for i in range(bays):
				cx = pier + 0.2 + bay * (i + 0.5)
				if k == 0 and key == front and i == bays // 2:
					# The way in: a steel door under a canopy.
					dw = min(1.5, bay * 0.7)
					x0, x1 = cx - dw * 0.5, cx + dw * 0.5
					z1 = SUNK + min(2.4, storey - 0.4)
					f.recess(b, x0, SUNK, x1, z1, 0.3, "metal")
					f.slab(b, x0 - 0.3, z1 + 0.05, x1 + 0.3, z1 + 0.2, 0.0, 0.7, "concrete_dark")
					lamp(b, f, cx, z1 + 0.5)
					holes.append((x0, SUNK, x1, z1))
					continue
				if small and k == 0 and rng.random() < 0.35:
					continue
				blown = 0.35 if k == floors - 1 else 0.15
				holes.append(window(b, f, cx - win_w * 0.5, sill, cx + win_w * 0.5, sill + win_h, rng,
						lit=0.07, blown=blown, depth=0.3))
				# Now and then a wall unit hung under a window.
				if k > 0 and rng.random() < 0.12:
					f.slab(b, cx - 0.45, sill - 0.95, cx + 0.45, sill - 0.3, 0.0, 0.45, "metal")
		f.wall(b, holes, "concrete")
		# Panel joints between the bays.
		joints(b, f, [pier + 0.2 + bay * i for i in range(1, bays)], [], holes, SUNK + 0.6, SUNK + h - 0.4)
	# The roof.
	b.box((-w * 0.5, -d * 0.5, h - 0.01), (w * 0.5, d * 0.5, h), "concrete_dark", skip=("-z", "-x", "+x", "-y", "+y"))
	# Plinth, floor ledges and the cornice, all a little proud.
	ring(b, w, d, -SUNK, 0.55, 0.1, "concrete_dark")
	for k in range(1, floors):
		z = k * storey
		ring(b, w, d, z - 0.12, z + 0.1, 0.08, "concrete")
	ring(b, w, d, h - 0.38, h - 0.02, 0.14, "concrete_dark")
	# Corner piers, full height.
	hw, hd = w * 0.5, d * 0.5
	for sx in (-1, 1):
		for sy in (-1, 1):
			xs = sorted((sx * (hw + 0.1), sx * (hw - pier)))
			ys = sorted((sy * (hd + 0.1), sy * (hd - pier)))
			b.box((xs[0], ys[0], 0.55), (xs[1], ys[1], h - 0.38), "concrete", skip=("-z", "+z"))
	# Drainpipes down two corners.
	for (px, py) in ((hw + 0.12, -hd + pier + 0.25), (-hw - 0.12, hd - pier - 0.25)):
		b.box((px - 0.07, py - 0.07, 0.0), (px + 0.07, py + 0.07, h - 0.4), "metal", skip=("-z",))
	# The parapet, broken in places, and the roof's low clutter.
	broken = 0.3 if h > 5.0 else 0.15
	rubble = parapet(b, w, d, h, 0.55 if h > 5.0 else 0.4, rng, thick=0.25, broken=broken)
	roof_kit(b, w, d, h, rng, rubble, count=2 + int(w * d / 40.0))
	return b.build()
