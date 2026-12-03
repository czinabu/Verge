"""A war-worn concrete block: the Foundry's tall shells, Signal Hill's relay
station, the Breach's guard houses. `w` along x, `d` along y, `h` up, its
collision box's size in the game.

Storeys about 3.3 m, a plinth, a ledge at each floor, corner piers, deep-set
windows in steel frames (a few still lit, more blown out to the dark), a
cornice and a parapet knocked down in places with the pieces on the roof,
drainpipes, a door on the front, a few wall units and shell craters.

A `notch` ([x side, z side, cut, deep], in the game's axes) is a top corner
a shell took off: `cut` in from both sides and `deep` down. The game builds
the storeys round it as solid boxes and leaves the hole open
(`map.gd` `_notched_top`); here the walls stop round it, the rooms inside
show at its cut faces, and its broken floor holds the rubble.
"""

import math
import random

import math

from bkit import Builder, Face, box_faces, craters, joints, lamp, parapet, ring, roof_kit, window
from mathutils import Vector

STOREY = 3.3
SUNK = 1.5


def build(name: str, w: float, d: float, h: float, seed: int = 0, front: str = "-y", notch: list = None):
	rng = random.Random(seed)
	b = Builder(name)
	floors = max(1, round(h / STOREY))
	storey = h / floors
	faces = box_faces(w, d, h + SUNK, -SUNK)
	pier = 0.55 if min(w, d) > 5.5 else 0.4
	small = h <= 4.5
	hw, hd = w * 0.5, d * 0.5
	hole = None
	if notch:
		# The game's z is Blender's -y.
		sx, sy, cut, deep = notch[0], -notch[1], notch[2], notch[3]
		xs = sorted((sx * (hw - cut), sx * (hw + 0.8)))
		ys = sorted((sy * (hd - cut), sy * (hd + 0.8)))
		hole = (Vector((xs[0], ys[0], h - deep)), Vector((xs[1], ys[1], h + 3.0)))
		b.voids.append(hole)
	for key, f in faces.items():
		holes = []
		cut_here = _hole_on(f, hole, SUNK) if hole else None
		if cut_here:
			holes.append(cut_here)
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
				if cut_here and _overlaps((cx - win_w * 0.5, sill, cx + win_w * 0.5, sill + win_h), cut_here, 0.3):
					continue
				holes.append(window(b, f, cx - win_w * 0.5, sill, cx + win_w * 0.5, sill + win_h, rng,
						lit=0.3 if k == 0 else 0.07, blown=blown, depth=0.3))
				# Now and then a wall unit hung under a window.
				if k > 0 and rng.random() < 0.12:
					f.slab(b, cx - 0.45, sill - 0.95, cx + 0.45, sill - 0.3, 0.0, 0.45, "metal")
		if not small:
			craters(b, f, holes, rng.choice((0, 1, 1, 2)), rng, SUNK + 1.0, SUNK + h - 0.8)
		f.wall(b, holes, "concrete")
		# Panel joints between the bays.
		joints(b, f, [pier + 0.2 + bay * i for i in range(1, bays)], [], holes, SUNK + 0.6, SUNK + h - 0.4)
	# The roof, round the hole if there is one.
	if hole:
		_roof_round(b, hw, hd, h, hole)
		_hole_inside(b, hw, hd, h, hole, storey, rng)
	else:
		b.box((-hw, -hd, h - 0.01), (hw, hd, h), "concrete_dark", skip=("-z", "-x", "+x", "-y", "+y"))
	# Plinth, floor ledges and the cornice, all a little proud.
	ring(b, w, d, -SUNK, 0.55, 0.1, "concrete_dark")
	for k in range(1, floors):
		z = k * storey
		ring(b, w, d, z - 0.12, z + 0.1, 0.08, "concrete")
	ring(b, w, d, h - 0.38, h - 0.02, 0.14, "concrete_dark")
	# Corner piers, full height.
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


def _overlaps(a, c, pad=0.0) -> bool:
	return a[0] < c[2] + pad and a[2] > c[0] - pad and a[1] < c[3] + pad and a[3] > c[1] - pad


def _hole_on(f: Face, hole, sunk: float):
	"""The part of face `f` the notch takes, in its own (along, up) space,
	or None when the hole is not on this face."""
	(lo, hi) = hole
	axis = 0 if abs(f.normal.x) > 0.5 else 1
	at = f.origin[axis]
	if not (lo[axis] - 1e-4 <= at <= hi[axis] + 1e-4):
		return None
	other = 1 - axis
	span = []
	for v in (lo[other], hi[other]):
		p = Vector((0, 0, 0))
		p[axis] = at
		p[other] = v
		span.append((p - f.origin).dot(f.along))
	x0 = max(0.0, min(span))
	x1 = min(f.width, max(span))
	if x1 - x0 < 0.05:
		return None
	return (x0, lo[2] + sunk, x1, f.height + 0.01)


def _roof_round(b: Builder, hw, hd, h, hole):
	"""The flat roof as two strips round the hole's corner."""
	(lo, hi) = hole
	up = Vector((0, 0, 1))
	# The strip the full width, clear of the hole along y; then the rest.
	if lo.y > -hd + 0.01:
		y0, y1, yh0, yh1 = -hd, lo.y, lo.y, hd
	else:
		y0, y1, yh0, yh1 = hi.y, hd, -hd, hi.y
	b.face([(-hw, y0, h), (hw, y0, h), (hw, y1, h), (-hw, y1, h)], "concrete_dark", up)
	if lo.x > -hw + 0.01:
		x0, x1 = -hw, lo.x
	else:
		x0, x1 = hi.x, hw
	b.face([(x0, yh0, h), (x1, yh0, h), (x1, yh1, h), (x0, yh1, h)], "concrete_dark", up)


def _hole_inside(b: Builder, hw, hd, h, hole, storey, rng):
	"""The shot-off corner from inside: its broken floor heaped with
	rubble, the rooms open at its two cut faces (dark doorways, the floor
	slabs' broken edges sticking out, bent rebar) and ragged lumps along
	the break."""
	(lo, hi) = hole
	fx0, fx1 = max(lo.x, -hw), min(hi.x, hw)
	fy0, fy1 = max(lo.y, -hd), min(hi.y, hd)
	z = lo.z
	b.face([(fx0, fy0, z), (fx1, fy0, z), (fx1, fy1, z), (fx0, fy1, z)], "concrete_dark", Vector((0, 0, 1)))
	# The fire still going in the rooms the shell opened.
	b.lights.append((Vector(((fx0 + fx1) * 0.5, (fy0 + fy1) * 0.5, z + 1.2)), "ember"))
	# The two cut faces, standing on the inner edges of the hole and
	# facing into it.
	inner_x = lo.x if lo.x > -hw + 0.01 else hi.x
	inner_y = lo.y if lo.y > -hd + 0.01 else hi.y
	out_x = 1.0 if inner_x == lo.x else -1.0
	out_y = 1.0 if inner_y == lo.y else -1.0
	cuts = []
	# The face across x (its plane x = inner_x) runs over the hole's y span.
	ya, yb = (fy0, fy1)
	fa = Face((inner_x, ya if out_x > 0 else yb, z), (out_x, 0, 0), yb - ya, h - z)
	xa, xb = (fx0, fx1)
	fb = Face((xb if out_y > 0 else xa, inner_y, z), (0, out_y, 0), xb - xa, h - z)
	for f in (fa, fb):
		holes = []
		x = rng.uniform(0.4, 0.9)
		while x + 1.0 < f.width - 0.3:
			if rng.random() < 0.7:
				f.recess(b, x, 0.0, x + 0.9, min(2.1, f.height - 0.3), 0.6, "ember" if rng.random() < 0.25 else "interior", reveal="concrete")
				holes.append((x, 0.0, x + 0.9, min(2.1, f.height - 0.3)))
			x += rng.uniform(1.6, 2.4)
		f.wall(b, holes, "concrete_dark")
		# The next floor up, broken off where the shell went through.
		k = 1
		while z + storey * k < h - 0.3:
			fz = storey * k
			x = 0.0
			while x < f.width:
				step = min(rng.uniform(0.5, 1.2), f.width - x)
				reach = rng.uniform(0.2, 1.1)
				f.slab(b, x, fz - 0.12, x + step, fz + 0.12, 0.0, reach, "concrete")
				if rng.random() < 0.4:
					bar = Vector(f.at(x + step * 0.5, fz, reach))
					b.turned_box(bar + f.normal * 0.3, (0.04, 0.04, 0.8), rng.uniform(0, math.tau), "metal",
							pitch=rng.uniform(0.6, 1.4))
				x += step
			k += 1
	# Rubble on the broken floor and lumps along the break.
	for _i in range(rng.randint(6, 10)):
		at = Vector((rng.uniform(fx0 + 0.3, fx1 - 0.3), rng.uniform(fy0 + 0.3, fy1 - 0.3), z))
		size = (rng.uniform(0.3, 1.0), rng.uniform(0.3, 0.8), rng.uniform(0.15, 0.45))
		b.turned_box(at + Vector((0, 0, size[2] * 0.35)), size, rng.uniform(0, math.tau), "concrete",
				pitch=rng.uniform(-0.4, 0.4), roll=rng.uniform(-0.4, 0.4))
