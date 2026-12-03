"""An open-fronted shed of the Works: `depth` across (x), `length` along the
street (y), `height` up, its footprint in the game (`map.gd` `_add_shed`:
a back wall and two end walls `wall` thick and a roof slab, open to the
street). `side` 1 stands it east of the street (open toward -x), -1 west.

Outside it matches the halls: precast concrete, piers, high windows, the
trim band under the eaves. Inside, where people fight, it is lit and
worked: steel columns along the back wall, a striped dado, pipe runs, a
lamp each bay, and steel trusses under the roof (high over any head).
"""

import random

from bkit import Builder, Face, craters, joints, lamp, pipe, ring, roof_kit, window
from mathutils import Vector

SUNK = 1.0
BAY = 6.0


def build(name: str, depth: float, length: float, height: float, side: float = 1.0, wall: float = 0.6,
		seed: int = 0):
	rng = random.Random(seed)
	b = Builder(name)
	w, d, h = depth, length, height
	hw, hd = w * 0.5, d * 0.5
	s = 1.0 if side > 0 else -1.0
	# The walls' solid boxes: the back at the far side from the street, the
	# ends across it.
	back_out = s * hw
	back_in = s * (hw - wall)
	roof_under = h - 0.6
	# --- the back wall, outside: facing away from the street.
	f = Face((back_out, -s * hd, -SUNK), (s, 0, 0), d, h + SUNK)
	holes = []
	bays = max(1, round(d / BAY))
	bay = d / bays
	for i in range(1, bays):
		f.slab(b, bay * i - 0.35, 0.0, bay * i + 0.35, SUNK + h - 0.4, 0.0, 0.25, "concrete")
	for i in range(bays):
		cx = bay * (i + 0.5)
		if h > 7.0 and rng.random() < 0.75:
			holes.append(window(b, f, cx - 1.1, SUNK + h - 3.4, cx + 1.1, SUNK + h - 2.3, rng, lit=0.15, blown=0.3, depth=0.22))
	craters(b, f, holes, rng.choice((1, 2)), rng, SUNK + 1.0, SUNK + h - 1.6)
	joints(b, f, [x for x in (3.0 * k for k in range(1, int(d / 3.0) + 1)) if 0.5 < x < d - 0.5
			and all(abs(x - bay * i) > 0.6 for i in range(1, bays))], [SUNK + 3.0], holes, SUNK + 0.6, SUNK + h - 1.2)
	pipe(b, f, 0.4, d - 0.4, SUNK + 3.8)
	f.wall(b, holes, "concrete")
	# Inside face of the back wall, toward the street.
	fi = Face((back_in, s * hd - s * wall, -SUNK), (-s, 0, 0), d - wall * 2.0, roof_under + SUNK)
	inner = []
	ib = (d - wall * 2.0) / bays
	for i in range(bays + 1):
		x = min(max(ib * i, 0.25), d - wall * 2.0 - 0.25)
		fi.slab(b, x - 0.2, SUNK, x + 0.2, SUNK + roof_under, 0.0, 0.06, "metal")
		fi.slab(b, x - 0.05, SUNK, x + 0.05, SUNK + roof_under, 0.06, 0.3, "metal")
	for i in range(bays):
		cx = ib * (i + 0.5)
		lamp(b, fi, cx, SUNK + roof_under - 1.2, light=False)
		if rng.random() < 0.6:
			fi.recess(b, cx - 0.6, SUNK, cx + 0.6, SUNK + 2.3, 0.25, "metal")
			inner.append((cx - 0.6, SUNK, cx + 0.6, SUNK + 2.3))
	# A striped dado, waist high, between the doors.
	for (x0, x1) in _gaps(0.0, d - wall * 2.0, [(h0[0] - 0.1, h0[2] + 0.1) for h0 in inner]):
		fi.slab(b, x0, SUNK + 0.9, x1, SUNK + 1.2, 0.0, 0.03, "hazard")
	pipe(b, fi, 0.3, d - wall * 2.0 - 0.3, SUNK + 3.3, out=0.35)
	fi.wall(b, inner, "concrete")
	# --- the end walls, outside and in.
	for e in (-1.0, 1.0):
		y_out = e * hd
		y_in = e * (hd - wall)
		# Outside, facing along the street.
		fo = _end_face(hw, y_out, e, w, h)
		hs = []
		if h > 7.0:
			for k in range(max(1, int(w / 4.0))):
				cx = w * (k + 0.5) / max(1, int(w / 4.0))
				if rng.random() < 0.6:
					hs.append(window(b, fo, cx - 0.9, SUNK + h - 3.4, cx + 0.9, SUNK + h - 2.4, rng, lit=0.1, blown=0.3, depth=0.22))
		joints(b, fo, [3.0 * k for k in range(1, int(w / 3.0) + 1) if 0.5 < 3.0 * k < w - 0.5], [SUNK + 3.0], hs, SUNK + 0.6, SUNK + h - 1.2)
		fo.wall(b, hs, "concrete")
		# Inside, facing in, from the back wall to the open front.
		fe = _end_face(hw, y_in, -e, w - wall, roof_under, x_from_back=s)
		lamp(b, fe, fe.width * 0.5, SUNK + roof_under - 1.6, light=False)
		fe.wall(b, [], "concrete")
		# The open front's edge of the wall, and its column.
		front = -s * hw
		b.face([(front, y_in, -SUNK), (front, y_out, -SUNK), (front, y_out, h), (front, y_in, h)], "concrete", Vector((-s, 0, 0)))
		# A steel post faces the wall's end.
		b.box((min(front, front - s * 0.15), min(y_in, y_out), -SUNK + 0.6), (max(front, front - s * 0.15), max(y_in, y_out), roof_under),
				"metal", skip=("-z", "+z"))
	# Plinth, trim band and cornice round the outside walls only.
	for (x0, x1, y0, y1) in _outside_strips(hw, hd, s):
		b.box((x0, y0, -SUNK), (x1, y1, 0.6), "concrete_dark", skip=("-z",))
		b.box((x0, y0, h - 1.15), (x1, y1, h - 0.85), "trim")
		b.box((x0, y0, h - 0.35), (x1, y1, h), "concrete_dark")
	# The roof: its top, its underside, the lip along the open front and
	# steel trusses across under it.
	b.box((-hw, -hd, h - 0.01), (hw, hd, h), "concrete_dark", skip=("-z", "-x", "+x", "-y", "+y"))
	b.face([(-hw, -hd + wall, roof_under), (hw, -hd + wall, roof_under), (hw, hd - wall, roof_under), (-hw, hd - wall, roof_under)],
			"metal", Vector((0, 0, -1)))
	front = -s * hw
	b.box((min(front, front - s * 0.12), -hd, roof_under - 0.5), (max(front, front - s * 0.12), hd, h + 0.25), "metal")
	b.box((min(front, front - s * 0.14), -hd, roof_under - 0.75), (max(front, front - s * 0.14), hd, roof_under - 0.5), "hazard")
	trusses = max(2, round((d - wall * 2.0) / BAY))
	for i in range(1, trusses):
		y = -hd + wall + (d - wall * 2.0) * i / trusses
		b.box((-hw + 0.1, y - 0.12, roof_under - 0.7), (hw - 0.1, y + 0.12, roof_under), "metal", skip=("+z",))
		b.box((-hw + 0.1, y - 0.25, roof_under - 0.8), (hw - 0.1, y + 0.25, roof_under - 0.7), "metal")
	roof_kit(b, w, d, h, rng, [], count=3)
	return b.build()


def _end_face(hw, y, e, width, height, x_from_back=None):
	"""An end wall's face at `y`, facing `e` along y. Inside faces (with
	`x_from_back`) run from the back wall's inner face to the open front."""
	n = Vector((0, e, 0))
	along = Vector((0, 0, 1)).cross(n)
	if x_from_back is None:
		start = -hw if along.x > 0 else hw
	else:
		# Along runs +x or -x; start where the face begins along it.
		back_in = x_from_back * (hw - (2 * hw - width))
		front = -x_from_back * hw
		start = min(back_in, front) if along.x > 0 else max(back_in, front)
	return Face((start, y, -SUNK), n, width, height + SUNK)


def _gaps(lo, hi, cuts):
	out = []
	at = lo
	for (c0, c1) in sorted(cuts):
		if c0 > at:
			out.append((at, min(c0, hi)))
		at = max(at, c1)
	if at < hi:
		out.append((at, hi))
	return out


def _outside_strips(hw, hd, s):
	"""Thin bands round the outside of the back and end walls (not the open
	front), each 0.1 proud: (x0, x1, y0, y1)."""
	o = 0.1
	back = s * hw
	return [
		(min(back, back + s * o), max(back, back + s * o), -hd - o, hd + o),
		(-hw - (o if s < 0 else 0.0), hw + (o if s > 0 else 0.0), -hd - o, -hd),
		(-hw - (o if s < 0 else 0.0), hw + (o if s > 0 else 0.0), hd, hd + o),
	]
