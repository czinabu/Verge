"""A Concourse apartment block: homes stacked over a glazed lobby. `w` along
x, `d` along y, `h` up, its collision box's size in the game; `storey`
the game's floor height (the rooms it draws behind the glass follow it).
The front faces -y (the game's +z).

A plinth and a glass lobby lit warm, its way in a plain alloy panel in the
middle of the front (the game hangs its lit door there), a canopy over it.
Above, each floor a row of bays: deep loggias (a balcony set into the
block, its rail at the face, the home's glass behind) staggered with
window walls, floor plates between, a lit line every few floors and up
each corner. A crown of steel fins round the roof and a rail inside them.
"""

import random

import concourse
from bkit import Builder, box_faces

LOGGIA = 1.1


def build(name: str, w: float, d: float, h: float, storey: float = 3.5, seed: int = 0, front: str = "-y"):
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
		# The homes: bays across the face, loggias staggered floor to floor.
		usable = f.width - pier * 2.0
		bays = max(2, round(usable / 3.2))
		bay = usable / bays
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
		f.wall(b, holes, "concrete")
		# A plinth, flush with the lobby glass's foot.
		f.slab(b, 0.0, 0.0, f.width, 0.45, 0.0, 0.08, "concrete_dark")
		# The crown: steel fins standing up past the roof at the bays.
		for i in range(bays + 1):
			x = pier + bay * i
			f.slab(b, x - 0.09, h - storey * 0.6, x + 0.09, h + 2.2, -0.2, 0.3, "metal")
		concourse.plate(b, f, h - 0.15, out=0.18, thick=0.3, lit=True)
	concourse.corners(b, faces, h)
	concourse.roof(b, w, d, h, rng, units=2)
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
