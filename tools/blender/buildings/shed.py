"""An open-fronted shed of the Works: `depth` across (x), `length` along the
street (y), `height` up, its footprint in the game (`map.gd` `_add_shed`:
a back wall and two end walls `wall` thick and a roof slab, open to the
street). `side` 1 stands it east of the street (open toward -x), -1 west.
Built from the close-up kit (`weathered.py`).

Outside it matches the halls: rendered brick in a concrete frame, high
windows, the trim band under the eaves. Inside, where people fight, it is
lit and worked: steel columns along the back wall, a striped dado, pipe
runs, a lamp each bay, and lattice trusses under the roof (high over any
head).
"""

import random

from mathutils import Vector

import weathered as wx
from bkit import UP, Face, joints, lamp, roof_kit
from hall import BASE, PIER, dress_edges

SUNK = 1.0
BAY = 6.0
## How far a window's dark goes in: what is left of the wall's thickness.
THROUGH = 0.12


def build(name: str, depth: float, length: float, height: float, side: float = 1.0, wall: float = 0.6,
		seed: int = 0):
	rng = random.Random(seed)
	b = wx.Weathered(name, seed + 1)
	w, d, h = depth, length, height
	hw, hd = w * 0.5, d * 0.5
	s = 1.0 if side > 0 else -1.0
	# The walls' solid boxes: the back at the far side from the street, the
	# ends across it.
	back_out = s * hw
	back_in = s * (hw - wall)
	front = -s * hw
	roof_under = h - 0.6
	# --- outside: the back wall, facing away from the street, and the ends.
	outer = [Face((back_out, -s * hd, 0.0), (s, 0, 0), d, h)]
	for e in (-1.0, 1.0):
		outer.append(_end_face(hw, e * hd, e, w, h))
	for (k, f) in enumerate(outer):
		holes = []
		bays = max(1, round(f.width / 4.5))
		bay = f.width / bays
		for i in range(1, bays):
			wx.bar(b, f, bay * i - 0.3, BASE, bay * i + 0.3, h - 0.42, -wx.RECESS, 0.1, bites=0.16, most=0.2)
		wx.bar(b, f, PIER - 0.02, 3.6, f.width - PIER + 0.02, 3.95, -wx.RECESS, 0.03, bites=0.2)
		wx.bar(b, f, PIER - 0.02, 3.95, f.width - PIER + 0.02, 4.06, -wx.RECESS, 0.12, "concrete_dark", bites=0.25, most=0.1)
		for i in range(bays):
			cx = bay * (i + 0.5)
			wide = min(2.4, bay - 1.3)
			if rng.random() < 0.8:
				holes.append(wx.sash(b, f, cx - wide * 0.5, h - 3.6, cx + wide * 0.5, h - 1.75, lit=0.15, blown=0.3, bricked=0.12, embers=0.0, deep=THROUGH))
		wx.shell_holes(b, f, holes, rng.choice((1, 2)), PIER, 1.0, h - 1.6)
		wx.wall(b, f, holes, 0.0, f.width, 0.0, h, -wx.RECESS)
		wx.shed_coat(b, f, h, 20.0)
		dress_edges(b, f, h, 0.0 if k == 0 else 1.0)
		if k == 0:
			wx.pipe_run(b, f, 0.3, f.width - 0.3, 4.5, 0.12)
			wx.downpipe(b, f, PIER + 0.15, 0.05, h - 1.3, r=0.08, broken=True)
		# The wall's skin at the open front's edge.
		wx.bar(b, f, 0.0, BASE, PIER, h - 0.42, -wx.RECESS, 0.0, bites=0.2, most=0.15)
		wx.bar(b, f, f.width - PIER, BASE, f.width, h - 0.42, -wx.RECESS, 0.0, bites=0.2, most=0.15)
	# --- the back wall's inside face, toward the street.
	fi = Face((back_in, s * hd - s * wall, 0.0), (-s, 0, 0), d - wall * 2.0, roof_under)
	bays = max(1, round(d / BAY))
	inner = []
	ib = fi.width / bays
	for i in range(bays + 1):
		x = min(max(ib * i, 0.25), fi.width - 0.25)
		fi.slab(b, x - 0.2, 0.0, x + 0.2, roof_under, 0.0, 0.04, "metal")
		fi.slab(b, x - 0.03, 0.0, x + 0.03, roof_under, 0.04, 0.27, "metal")
		fi.slab(b, x - 0.18, 0.0, x + 0.18, roof_under, 0.27, 0.3, "metal", skip_back=False)
		wx.bar(b, fi, x - 0.24, -0.3, x + 0.24, 0.35, 0.0, 0.34, "concrete_dark", bites=0.5, most=0.1, step=0.3)
	for i in range(bays):
		cx = ib * (i + 0.5)
		lamp(b, fi, cx, roof_under - 1.2, light=False)
		if rng.random() < 0.6:
			x0, x1 = cx - 0.6, cx + 0.6
			fi.recess(b, x0, 0.0, x1, 2.3, 0.06, "metal")
			for (za, zb) in ((0.2, 0.9), (1.05, 1.5), (1.6, 2.1)):
				fi.slab(b, x0 + 0.2, za, x1 - 0.2, zb, -0.06, -0.03, "metal")
			for (xa, za, xb, zb) in ((x0 - 0.08, 0.0, x0, 2.38), (x1, 0.0, x1 + 0.08, 2.38), (x0, 2.3, x1, 2.38)):
				fi.slab(b, xa, za, xb, zb, 0.0, 0.05, "metal")
			inner.append((x0, 0.0, x1, 2.3))
	# A striped dado, waist high, between the doors.
	for (x0, x1) in _gaps(0.0, fi.width, [(h0[0] - 0.1, h0[2] + 0.1) for h0 in inner]):
		fi.slab(b, x0, 0.9, x1, 1.2, 0.0, 0.03, "hazard")
	wx.pipe_run(b, fi, 0.3, fi.width - 0.3, 3.3, 0.11)
	wx.pipe_run(b, fi, 0.3, fi.width - 0.3, 3.65, 0.06)
	wx.wall(b, fi, inner, 0.0, fi.width, -SUNK, roof_under, 0.0)
	wx.shed_coat(b, fi, roof_under, 18.0)
	# --- the end walls inside, their open edges and the posts on them.
	for e in (-1.0, 1.0):
		y_out, y_in = e * hd, e * (hd - wall)
		fe = _end_face(hw, y_in, -e, w - wall, roof_under, x_from_back=s)
		lamp(b, fe, fe.width * 0.5, roof_under - 1.6, light=False)
		wx.wall(b, fe, [], 0.0, fe.width, -SUNK, roof_under, 0.0)
		wx.shed_coat(b, fe, roof_under, 18.0)
		joints(b, fe, [], [2.6], [], 0.6, roof_under - 0.6)
		edge = Face((front, y_in if (e > 0) == (s > 0) else y_out, -SUNK), (-s, 0, 0), wall, h + SUNK)
		if edge.along.y * (y_out + y_in - 2.0 * edge.origin.y) < 0.0:
			edge.origin.y = y_out + y_in - edge.origin.y
		edge.quad(b, 0.0, 0.0, wall, h + SUNK, 0.0, "concrete")
		# A steel post faces the wall's end, on a chipped footing.
		edge.slab(b, 0.0, SUNK, wall, SUNK + roof_under, 0.0, 0.04, "metal")
		edge.slab(b, 0.0, SUNK, 0.05, SUNK + roof_under, 0.04, 0.15, "metal")
		edge.slab(b, wall - 0.05, SUNK, wall, SUNK + roof_under, 0.04, 0.15, "metal")
		wx.bar(b, edge, 0.0, 0.0, wall, SUNK + 0.4, 0.0, 0.18, "concrete_dark", bites=0.4, most=0.1, step=0.3)
	# The roof: its top, its underside, and the lip along the open front.
	b.box((-hw, -hd, h - 0.01), (hw, hd, h), "concrete_dark", skip=("-z", "-x", "+x", "-y", "+y"))
	b.face([(-hw, -hd + wall, roof_under), (hw, -hd + wall, roof_under), (hw, hd - wall, roof_under), (-hw, hd - wall, roof_under)],
			"metal", -UP)
	b.box((min(front, front - s * 0.12), -hd, roof_under - 0.5), (max(front, front - s * 0.12), hd, h + 0.25), "metal")
	y = -hd
	while y < hd - 0.05:
		end = min(hd, y + 1.5)
		b.box((min(front, front - s * 0.15), y, roof_under - 0.5), (max(front, front - s * 0.15), y + 0.05, h + 0.25), "metal")
		if rng.random() < 0.9:
			drop = rng.uniform(0.0, 0.05)
			b.box((min(front, front - s * 0.14), y + 0.01, roof_under - 0.75 - drop), (max(front, front - s * 0.14), end - 0.01, roof_under - 0.5), "hazard")
		y = end
	trusses = max(2, round((d - wall * 2.0) / BAY)) * 2
	for i in range(1, trusses):
		_truss(b, -hw + 0.1, hw - 0.1, -hd + wall + (d - wall * 2.0) * i / trusses, roof_under)
	# Purlins along the shed over the trusses.
	for k in range(1, 6):
		x = -hw + w * k / 6.0
		b.box((x - 0.05, -hd + wall, roof_under - 0.12), (x + 0.05, hd - wall, roof_under), "metal", skip=("+z", "-y", "+y"))
	roof_kit(b, w, d, h, rng, [], count=3)
	wx.drift(b, hw, hd, 0.1, [], Vector((-s, 0, 0)))
	return b.build()


def _truss(b, x0: float, x1: float, y: float, top: float) -> None:
	"""A lattice truss across the shed: two chords and the webs between."""
	low = top - 0.85
	for z in (top - 0.2, low):
		b.box((x0, y - 0.07, z), (x1, y + 0.07, z + 0.09), "metal")
	n = max(4, round((x1 - x0) / 1.1))
	n += n % 2
	step = (x1 - x0) / n
	for i in range(n):
		za, zc = (low + 0.05, top - 0.15) if i % 2 == 0 else (top - 0.15, low + 0.05)
		b.tube([(x0 + step * i, y, za), (x0 + step * (i + 1), y, zc)], 0.035, "metal", 4)
		if i % 2:
			b.box((x0 + step * i - 0.12, y - 0.02, top - 0.3), (x0 + step * i + 0.12, y + 0.02, top - 0.12), "metal")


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
	return Face((start, y, 0.0), n, width, height)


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
