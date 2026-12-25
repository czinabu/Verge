"""The inside of Frostline's Stilled Engine ("frozen furnace"): the machine
itself, built in Blender from code, one model a level (`LEVELS`).

  tools/blender/run.sh tools/blender/ice/engine_kit.py -- [--only hall,heart] --export assets/props/ice/engine

Everything is in the drum's own frame (map.gd `engine_frame`): x across, y up
from the axis, z along it. The solid boxes are map.gd's: this only dresses
them, so every size and place it shares with them is read out of map.gd
(`read_map`), never typed again here. After moving anything in the Engine in
map.gd, run this again (`tests/engine_look_tests.gd` tells you if you forgot).

What stands where a body can reach is either inside a solid box or no
further off a wall than `REACH`. A level is cut into a few chunks (one object
each) so what is out of view is not drawn, and each chunk is one mesh, a
surface a material: "iron" riveted plate, "steel" worn bare metal, "dark"
frames and cable, "copper" windings, "brass" fittings, "rust", "ice", "frost",
"ember" what still glows, "cold" coolant light, "grid" the Wardens' teal,
"stripe" hazard paint.
"""

import json
import math
import os
import random
import re
import sys

import bpy
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
MAP = os.path.join(HERE, "../../../worlds/frostline/map.gd")
KINDS = ("iron", "steel", "dark", "copper", "brass", "rust", "ice", "frost", "ember", "cold", "grid", "stripe")
LEVELS = ("hall", "shaft", "galleries", "descent", "heart")
# How far a dressing may stand off a wall where a body can touch it (metres).
REACH = 0.45


def read_map() -> dict:
	"""map.gd's constants, worked out."""
	text = open(MAP, encoding="utf-8").read()
	known = {"PI": math.pi, "TAU": math.tau, "Vector2": lambda x, y: (x, y), "Vector3": lambda x, y, z: (x, y, z)}
	for name, value in re.findall(r"^const (\w+) := ((?:.|\n)*?)(?=\n(?:const|var|static|func|##|#|$))", text, re.M):
		try:
			known[name] = eval(re.sub(r"\s+", " ", value), {"__builtins__": {}}, known)
		except Exception:
			pass
	return known


class Read(dict):
	"""map.gd's constants, noting which of them the models are cut to."""
	used = set()

	def __getitem__(self, name):
		self.used.add(name)
		return super().__getitem__(name)


M = Read(read_map())
R = M["ENGINE_RADIUS"] - M["ENGINE_HULL"]
F, G, D = M["HALL_FLOOR"], M["GALLERY_FLOOR"], M["DESCENT_FLOOR"]
UP = Vector((0, 1, 0))
X, Z = Vector((1, 0, 0)), Vector((0, 0, 1))
rng = random.Random(7)
chunks = {}
chunk = ""


# --- Drawing ----------------------------------------------------------------------

def into(name: str) -> None:
	global chunk
	chunk = name


def faces(kind: str, points, polys, smooth=False) -> None:
	verts, out = chunks.setdefault(chunk, {}).setdefault(kind, ([], []))
	base = len(verts)
	verts.extend(tuple(p) for p in points)
	out.extend((tuple(base + i for i in poly), smooth) for poly in polys)


def turned(x=None, y=None, z=None) -> Matrix:
	"""A basis from two of its axes, the third worked out."""
	if x is None:
		y, z = Vector(y).normalized(), Vector(z).normalized()
		x = y.cross(z)
	elif y is None:
		z, x = Vector(z).normalized(), Vector(x).normalized()
		y = z.cross(x)
	else:
		x, y = Vector(x).normalized(), Vector(y).normalized()
		z = x.cross(y)
	return Matrix((x, y, z)).transposed()


def about_y(a: float) -> Matrix:
	return Matrix.Rotation(a, 3, "Y")


CUBE = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]


def box(kind: str, size, at, turn=None, cut=0.0) -> None:
	"""A box, its long edges chamfered by `cut`: the shape a casting has."""
	hx, hy, hz = (s * 0.5 for s in size)
	at = Vector(at)
	put = (lambda p: at + turn @ Vector(p)) if turn is not None else (lambda p: at + Vector(p))
	cut = min(cut, hx * 0.6, hy * 0.6, hz * 0.6)
	if cut <= 0.0:
		pts = [put((sx * hx, sy * hy, sz * hz)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
		faces(kind, pts, CUBE)
		return
	corner = {}
	pts = []
	for sx in (-1, 1):
		for sy in (-1, 1):
			for sz in (-1, 1):
				for k in range(3):
					corner[(sx, sy, sz, k)] = len(pts)
					inset = [hx - cut, hy - cut, hz - cut]
					inset[k] += cut
					pts.append(put((sx * inset[0], sy * inset[1], sz * inset[2])))
	polys = []
	for k in range(3):
		i, j = (k + 1) % 3, (k + 2) % 3
		for s in (-1, 1):
			ring = []
			for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
				sign = [0, 0, 0]
				sign[k], sign[i], sign[j] = s, a, b
				ring.append(corner[(*sign, k)])
			polys.append(tuple(ring if s > 0 else reversed(ring)))
	for k in range(3):
		i, j = (k + 1) % 3, (k + 2) % 3
		for a in (-1, 1):
			for b in (-1, 1):
				lo, hi = [0, 0, 0], [0, 0, 0]
				lo[k], hi[k] = -1, 1
				lo[i] = hi[i] = a
				lo[j] = hi[j] = b
				ring = (corner[(*lo, i)], corner[(*hi, i)], corner[(*hi, j)], corner[(*lo, j)])
				polys.append(ring if a * b < 0 else tuple(reversed(ring)))
	for sx in (-1, 1):
		for sy in (-1, 1):
			for sz in (-1, 1):
				ring = tuple(corner[(sx, sy, sz, k)] for k in range(3))
				polys.append(ring if sx * sy * sz > 0 else tuple(reversed(ring)))
	faces(kind, pts, polys)


def lathe(kind: str, at, axis, profile, sides=16, smooth=True, turn=0.0) -> None:
	"""`profile`, pairs of (radius, how far along `axis`), spun round it."""
	at, axis = Vector(at), Vector(axis).normalized()
	side = axis.orthogonal().normalized()
	other = axis.cross(side)
	for (r0, h0), (r1, h1) in zip(profile, profile[1:]):
		if r0 == r1 and h0 == h1:
			continue
		pts, polys = [], []
		for k in range(sides):
			a = turn + math.tau * k / sides
			out = side * math.cos(a) + other * math.sin(a)
			pts += [at + axis * h0 + out * r0, at + axis * h1 + out * r1]
		for k in range(sides):
			n = (k + 1) % sides
			ring = [k * 2, n * 2, n * 2 + 1, k * 2 + 1]
			if r0 <= 1e-6:
				ring = [k * 2, n * 2 + 1, k * 2 + 1]
			elif r1 <= 1e-6:
				ring = [k * 2, n * 2, k * 2 + 1]
			polys.append(tuple(ring))
		faces(kind, pts, polys, smooth)


def rod(kind: str, a, b, radius: float, sides=8, caps=True) -> None:
	a, b = Vector(a), Vector(b)
	long = (b - a).length
	lathe(kind, a, b - a, [(0, 0), (radius, 0), (radius, long), (0, long)] if caps else [(radius, 0), (radius, long)], sides)


def tube(kind: str, points, radius: float, sides=6) -> None:
	"""A pipe or a cable through `points`."""
	points = [Vector(p) for p in points]
	rings = []
	for i, p in enumerate(points):
		ahead = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
		side = ahead.cross(UP if abs(ahead.y) < 0.9 else X).normalized()
		other = ahead.cross(side)
		rings.append([p + (side * math.cos(math.tau * k / sides) + other * math.sin(math.tau * k / sides)) * radius for k in range(sides)])
	pts = [p for ring in rings for p in ring]
	polys = []
	for i in range(len(rings) - 1):
		for k in range(sides):
			n = (k + 1) % sides
			polys.append((i * sides + k, i * sides + n, (i + 1) * sides + n, (i + 1) * sides + k))
	faces(kind, pts, polys, True)


def ring(kind: str, at, axis, radius: float, thick: float, around=32, sides=8) -> None:
	"""A torus: one turn of a winding, a hoop, a gimbal."""
	lathe(kind, at, axis, [(radius + thick * math.cos(math.tau * k / sides), thick * math.sin(math.tau * k / sides))
			for k in range(sides + 1)], around)


def sag(a, b, drop: float, n=8) -> list:
	a, b = Vector(a), Vector(b)
	return [a.lerp(b, i / n) - UP * drop * 4 * (i / n) * (1 - i / n) for i in range(n + 1)]


def bolts(kind: str, spots, out, size=0.09) -> None:
	for at in spots:
		lathe(kind, at, out, [(size, 0), (size * 0.8, size * 0.6), (0, size * 0.6)], 6, False)


# --- Ice --------------------------------------------------------------------------

def crept(place, u0, u1, v0, v1, deep: float, cell=0.5, seed=0, hang=1.0, edge=0.45, kind="ice") -> None:
	"""Ice grown over a surface: `place(u, v, off)` gives a point `off` metres
	off it. It is thickest in the middle, runs down (v is up) in ropes and
	stops in a ragged edge; where it is thinner than nothing, nothing is drawn."""
	nu, nv = max(2, int((u1 - u0) / cell)), max(2, int((v1 - v0) / cell))
	thick = []
	for j in range(nv + 1):
		for i in range(nu + 1):
			u, v = u0 + (u1 - u0) * i / nu, v0 + (v1 - v0) * j / nv
			s, t = 2 * i / nu - 1, 2 * j / nv - 1
			rope = noise.noise(Vector((u * 1.3 + seed * 7.1, v * 0.16 * hang, seed)))
			lump = noise.noise(Vector((u * 0.35, v * 0.35, seed + 9.3)))
			ragged = noise.noise(Vector((u * 0.7, v * 0.45, seed + 3.7)))
			fall = 1.0 - max(abs(s), abs(t)) ** 2.0
			thick.append(deep * (fall * 1.1 + ragged * 0.55 + lump * 0.3 - edge) * (0.75 + 0.6 * rope))
	pts = []
	for j in range(nv + 1):
		for i in range(nu + 1):
			u, v = u0 + (u1 - u0) * i / nu, v0 + (v1 - v0) * j / nv
			pts.append(place(u, v, max(-0.12, min(deep, thick[j * (nu + 1) + i]))))
	polys = []
	for j in range(nv):
		for i in range(nu):
			q = (j * (nu + 1) + i, j * (nu + 1) + i + 1, (j + 1) * (nu + 1) + i + 1, (j + 1) * (nu + 1) + i)
			if max(thick[k] for k in q) > 0.0:
				polys.append(q)
	if not polys:
		return
	# Turned to face off the surface, whichever way `place` runs.
	a, b, c = (Vector(place(u0 + (u1 - u0) * s, v0 + (v1 - v0) * t, 0)) for s, t in ((0.5, 0.5), (0.52, 0.5), (0.5, 0.52)))
	if (b - a).cross(c - a).dot(Vector(place((u0 + u1) * 0.5, (v0 + v1) * 0.5, 1.0)) - a) < 0:
		polys = [tuple(reversed(q)) for q in polys]
	used = sorted({i for q in polys for i in q})
	at = {i: k for k, i in enumerate(used)}
	faces(kind, [pts[i] for i in used], [tuple(at[i] for i in q) for q in polys], True)


def icicles(at, along, count: int, long: float, kind="ice") -> None:
	"""A row hung from `at` along `along`, no two alike."""
	at, along = Vector(at), Vector(along)
	for k in range(count):
		p = at + along * ((k + rng.uniform(0.1, 0.9)) / count)
		h = long * rng.uniform(0.25, 1.0) ** 1.4
		r = 0.05 + h * 0.07
		lathe(kind, p + UP * 0.05, -UP, [(r, 0), (r * 0.62, h * 0.35), (r * 0.25, h * 0.75), (0, h)], 5)


def heap(at, size, seed=0, kind="frost", n=7) -> None:
	"""A low bank of rime against something's foot."""
	at = Vector(at)
	sx, sy, sz = size
	pts, polys = [], []
	for j in range(n + 1):
		for i in range(n + 1):
			s, t = 2 * i / n - 1, 2 * j / n - 1
			up = max(0.0, 1.0 - s * s) * max(0.0, 1.0 - t * t)
			up *= 0.7 + 0.6 * noise.noise(Vector((s * 1.7 + seed, t * 1.7, seed * 3.1)))
			pts.append(at + Vector((s * sx * 0.5, up * sy - 0.02, t * sz * 0.5)))
	for j in range(n):
		for i in range(n):
			a = j * (n + 1) + i
			polys.append((a, a + n + 1, a + n + 2, a + 1))
	faces(kind, pts, polys, True)


# --- The machine's own parts --------------------------------------------------------

def rail(a, b, high=1.1, thick=0.3, inward=0.0) -> None:
	"""A railing along the solid one from `a` to `b` (its foot): a plated
	kick, posts, a heavy top rail."""
	a, b = Vector(a), Vector(b)
	run = b - a
	long = run.length
	flat = Vector((run.x, 0, run.z)).normalized()
	side = flat.cross(UP)
	basis = turned(x=side, z=run)
	lift = lambda t, h: a + run * t + UP * h
	box("iron", (0.07, 0.72, long), lift(0.5, 0.4), basis)
	box("dark", (0.14, 0.14, long), lift(0.5, 0.07), basis)
	box("steel", (0.2, 0.12, long + 0.06), lift(0.5, high - 0.06), basis, 0.04)
	box("dark", (0.1, 0.08, long), lift(0.5, 0.8), basis)
	n = max(1, round(long / 2.0))
	for k in range(n + 1):
		box("dark", (0.18, high - 0.06, 0.16), lift(min(max(k / n, 0.08 / long), 1 - 0.08 / long), high * 0.5 - 0.03),
				turned(x=side, y=UP))


def girder(a, b, high=0.7, wide=0.4, kind="dark", up=UP) -> None:
	"""An I-beam from `a` to `b`, its top along that line."""
	a, b = Vector(a), Vector(b)
	run = b - a
	basis = turned(x=run.cross(up), z=run)
	y = basis @ UP
	if y.dot(up) < 0:
		y = -y
	mid = (a + b) * 0.5
	flange = high * 0.14
	box(kind, (wide, flange, run.length), mid - y * flange * 0.5, basis)
	box(kind, (wide, flange, run.length), mid - y * (high - flange * 0.5), basis)
	box(kind, (wide * 0.25, high, run.length), mid - y * high * 0.5, basis)


def under_ramp(x0, x1, a, b, thick: float) -> None:
	"""The structure under a ramp's slab: side girders and cross beams.
	`a` and `b` are (z, y) of its top."""
	(za, ya), (zb, yb) = a, b
	for x in (x0 + 0.5, x1 - 0.5):
		girder((x, ya - thick, za), (x, yb - thick, zb), 0.8, 0.5)
	n = int(abs(zb - za) / 3.0)
	for k in range(1, n):
		t = k / n
		y, z = ya + (yb - ya) * t - thick, za + (zb - za) * t
		girder((x0 + 0.5, y, z), (x1 - 0.5, y, z), 0.5, 0.3)


def crate(at, turn=0.0, seed=0, size=(3.0, 2.6, 3.0)) -> None:
	"""A machine housing the size of the cover box it fills: a framed casing
	with a different face each way."""
	at = Vector(at)
	b = about_y(turn)
	put = lambda x, y, z: at + b @ Vector((x, y, z))
	sx, sy, sz = size
	hx, hz = sx * 0.5, sz * 0.5
	pick = random.Random(seed * 13 + 5)
	box("iron", (sx - 0.24, sy - 0.2, sz - 0.24), put(0, sy * 0.5, 0), b)
	for x in (-1, 1):
		for z in (-1, 1):
			box("dark", (0.3, sy, 0.3), put(x * (hx - 0.15), sy * 0.5, z * (hz - 0.15)), b, 0.06)
	for y in (0.14, sy - 0.14):
		for s in (-1, 1):
			box("dark", (sx - 0.5, 0.28, 0.22), put(0, y, s * (hz - 0.11)), b, 0.05)
			box("dark", (0.22, 0.28, sz - 0.5), put(s * (hx - 0.11), y, 0), b, 0.05)
	for k in range(4):
		a = b @ about_y(k * math.pi / 2)
		half = hz if k % 2 == 0 else hx
		wide = (sx if k % 2 == 0 else sz) - 0.7
		face = lambda x, y, off: at + a @ Vector((x, y, half - 0.12 + off))
		look = pick.randrange(4)
		if look == 0:
			for i in range(7):
				box("steel", (wide, 0.09, 0.14), face(0, 0.55 + i * (sy - 1.1) / 6, 0.03), a @ Matrix.Rotation(0.5, 3, "X"))
		elif look == 1:
			lathe("steel", face(0, sy * 0.5, 0), a @ Z, [(0.85, 0), (0.85, 0.08), (0.62, 0.1), (0.55, 0.05), (0, 0.05)], 16)
			bolts("brass", [face(math.cos(t) * 0.74, sy * 0.5 + math.sin(t) * 0.74, 0.08) for t in [i * math.tau / 8 for i in range(8)]], a @ Z, 0.05)
		elif look == 2:
			box("steel", (wide * 0.92, sy - 0.95, 0.07), face(0, sy * 0.5, 0.03), a, 0.03)
			box("stripe", (wide * 0.92, 0.14, 0.02), face(0, sy - 0.75, 0.075), a)
			bolts("dark", [face(x * wide * 0.4, y, 0.06) for x in (-1, 1) for y in (0.7, sy - 0.95)], a @ Z, 0.05)
		else:
			for x in (-0.5, 0.0, 0.5):
				rod("copper", face(x, 0.3, 0.0), face(x, sy - 0.3, 0.0), 0.11, 8, False)
			box("brass", (wide * 0.8, 0.12, 0.12), face(0, sy * 0.5, 0.05), a)
	box("steel", (sx * 0.55, 0.08, sz * 0.55), put(0, sy - 0.08, 0), b, 0.03)
	heap(put(pick.uniform(-0.3, 0.3), sy - 0.12, pick.uniform(-0.3, 0.3)), (sx * 0.8, 0.18, sz * 0.8), seed)
	heap(put(hx * 0.6, 0, hz * 0.8), (2.6, 0.3, 1.5), seed + 4)


def blade(at, long, across, thin, length: float, chord: float, thick: float, twist=0.5, taper=0.8, kind="steel", steps=6) -> None:
	"""A turbine vane along `long` from its root at `at`: an aerofoil that
	twists and tapers."""
	at, long, across, thin = Vector(at), Vector(long).normalized(), Vector(across).normalized(), Vector(thin).normalized()
	section = [(-0.5, 0.0), (-0.42, 0.3), (-0.2, 0.5), (0.1, 0.42), (0.5, 0.05), (0.5, -0.05), (0.1, -0.12), (-0.2, -0.2), (-0.42, -0.2)]
	pts, polys = [], []
	n = len(section)
	for i in range(steps + 1):
		t = i / steps
		a = twist * (t - 0.5)
		c, s = math.cos(a), math.sin(a)
		size = 1.0 + (taper - 1.0) * t
		for u, v in section:
			p, q = u * chord * size, v * thick * size
			pts.append(at + long * length * t + across * (p * c - q * s) + thin * (p * s + q * c))
	for i in range(steps):
		for k in range(n):
			m = (k + 1) % n
			polys.append((i * n + k, i * n + m, (i + 1) * n + m, (i + 1) * n + k))
	if across.cross(thin).dot(long) > 0:
		polys = [tuple(reversed(q)) for q in polys]
	faces(kind, pts, polys, True)
	for i in (0, steps):
		cap = pts[i * n:(i + 1) * n]
		faces(kind, cap, [tuple(range(n)) if (i == 0) == (across.cross(thin).dot(long) < 0) else tuple(reversed(range(n)))])


def fallen_vane(at, turn: float, size=(9.0, 1.4, 2.4)) -> None:
	"""A stator vane come down: cover, bedded in rime."""
	at = Vector(at)
	b = about_y(turn)
	sx, sy, sz = size
	blade(at + b @ Vector((-sx * 0.42, 0.62, 0)), b @ X, b @ Z, UP, sx * 0.92, sz * 1.02, sy * 1.35, 0.35, 0.9)
	box("dark", (0.7, sy, sz), at + b @ Vector((-sx * 0.5 + 0.35, sy * 0.5, 0)), b, 0.12)
	box("brass", (0.12, sy * 0.8, sz * 0.8), at + b @ Vector((-sx * 0.5 + 0.76, sy * 0.5, 0)), b)
	box("rust", (sx * 0.8, 0.5, sz * 0.7), at + b @ Vector((0.4, 0.25, 0)), b)
	heap(at + b @ Vector((0.6, 0, 0)), (sx * 0.95, 0.6, sz * 1.5), int(at.x * 3 + at.z))


def winding(at, axis, long: float, radius: float, pitch=0.3, kind="copper", around=20) -> None:
	"""Turns of heavy copper round a core, `radius` to their outside."""
	at, axis = Vector(at), Vector(axis).normalized()
	n = max(1, round(long / pitch))
	r = long / n * 0.5
	profile = []
	for k in range(n):
		mid = (k + 0.5) * long / n
		profile += [(radius - r * 0.8, mid - r), (radius, mid)]
	profile.append((radius - r * 0.8, long))
	lathe(kind, at, axis, profile, around)


def spool(at, turn: float, size=(5.0, 1.6, 2.4)) -> None:
	"""A coil thrown out of its housing, on its side in a cradle: low cover."""
	at = Vector(at)
	b = about_y(turn)
	sx, sy, sz = size
	put = lambda x, y, z: at + b @ Vector((x, y, z))
	r = sy * 0.5
	for k in (-1, 1):
		x = k * (sx * 0.5 - 0.2)
		lathe("iron", put(x - 0.2, r, 0), b @ X, [(0, 0), (r, 0), (r, 0.4), (0, 0.4)], 12, False)
		box("dark", (0.4, sy * 0.62, sz), put(x, sy * 0.31, 0), b, 0.12)
	box("dark", (0.35, 0.5, sz), put(0, 0.25, 0), b, 0.08)
	winding(put(-sx * 0.5 + 0.45, r, 0), b @ X, sx - 0.9, r * 0.97, 0.28)
	for k in (-1, 1):
		box("rust", (sx - 0.4, 0.3, 0.3), put(0, 0.15, k * (sz * 0.5 - 0.15)), b, 0.05)
	heap(put(0, 0, 0.5), (sx * 0.9, 0.55, sz * 1.4), int(at.x + at.z))


def coolant_tank(at, radius=1.6, high=5.0) -> None:
	at = Vector(at)
	lathe("steel", at, UP, [(radius, 0.35), (radius, high - 0.9), (radius * 0.85, high - 0.4), (radius * 0.5, high - 0.08), (0.3, high)], 20)
	lathe("dark", at, UP, [(radius + 0.12, 0), (radius + 0.12, 0.35), (radius, 0.4)], 20, False)
	for y in (1.2, high - 1.1):
		lathe("brass" if y > 2 else "dark", at + UP * y, UP, [(radius, -0.14), (radius + 0.08, -0.1), (radius + 0.08, 0.1), (radius, 0.14)], 20, False)
	for k in range(4):
		a = k * math.pi / 2 + 0.4
		out = Vector((math.cos(a), 0, math.sin(a)))
		rod("dark", at + out * (radius + 0.04) + UP * 0.3, at + out * (radius + 0.04) + UP * (high - 1.0), 0.07, 6, False)
	lathe("frost", at + UP * (high - 0.7), UP, [(radius * 0.97, -0.25), (radius * 0.9, 0.35), (radius * 0.55, 0.7), (0, 0.8)], 14)
	heap(at, (radius * 3.2, 0.5, radius * 3.2), int(at.x * 2 + at.z))


def hearth(at, face=0.0) -> None:
	"""One of the Engine's warm pockets: a round grate in the floor over what
	still burns below. Low enough to walk over."""
	at = Vector(at)
	lathe("ember", at + UP * 0.03, UP, [(1.7, 0), (0, 0.0)], 20, False)
	lathe("dark", at, UP, [(2.15, 0), (2.1, 0.1), (1.72, 0.1), (1.7, 0)], 24, False)
	lathe("brass", at, UP, [(2.4, 0), (2.38, 0.05), (2.15, 0.05)], 24, False)
	for k in range(-4, 5):
		x = k * 0.38
		half = math.sqrt(max(1.72 ** 2 - x * x, 0.05))
		box("dark", (0.12, 0.07, half * 2), at + Vector((x, 0.075, 0)))
	box("dark", (3.4, 0.08, 0.16), at + Vector((0, 0.08, 0)))


def flat_wall(x: float, out: float, y0: float):
	"""`crept`'s place on a wall at `x` facing `out` (+1 or -1 along x): u is z, v is up."""
	return lambda u, v, off: Vector((x + out * off, y0 + v, u))


def end_wall(z: float, out: float, y0: float):
	return lambda u, v, off: Vector((u, y0 + v, z + out * off))


# --- The Drum Hall -----------------------------------------------------------------

def on_hull(a: float, r: float, z: float) -> Vector:
	return Vector((math.sin(a) * r, math.cos(a) * r, z))


def rib_depth(a: float) -> float:
	"""Slim where bodies pass, heavy overhead."""
	y = math.cos(a) * R
	t = min(max((y - 6.5) / 8.0, 0.0), 1.0)
	return 0.42 + 1.15 * t * t * (3 - 2 * t)


def arc_beam(kind: str, a0: float, a1: float, r0, r1, z0: float, z1: float, n: int, bow=None) -> None:
	"""A square-section arch round the axis between radii `r0` and `r1`
	(numbers or functions of the angle)."""
	f0 = r0 if callable(r0) else (lambda a: r0)
	f1 = r1 if callable(r1) else (lambda a: r1)
	pts, polys = [], []
	for i in range(n + 1):
		a = a0 + (a1 - a0) * i / n
		ring4 = [on_hull(a, f0(a), z0), on_hull(a, f1(a), z0), on_hull(a, f1(a), z1), on_hull(a, f0(a), z1)]
		pts += [p for p in ring4 for _ in range(2)]
	for i in range(n):
		p, q = i * 8, i * 8 + 8
		for k in range(4):
			s, e = k * 2 + 1, ((k + 1) % 4) * 2
			polys.append((p + s, q + s, q + e, p + e))
	if a1 > a0:
		polys = [tuple(reversed(q)) for q in polys]
	faces(kind, pts, polys, False)


def hatch_open(a: float, z: float, pad=0.0) -> bool:
	y = math.cos(a) * R
	return math.sin(a) < 0 and y < F + M["HATCH_HEIGHT"] + 0.6 + pad and abs(z - M["HATCH_Z"]) < M["HATCH_WIDTH"] * 0.5 + 0.6 + pad


def hall() -> None:
	half = M["ENGINE_LENGTH"] * 0.5 - M["ENGINE_HULL"]
	low = math.acos(F / R)
	step = math.tau / M["ENGINE_SEGMENTS"]
	ribs = [z * 6.0 for z in range(-6, 7)]
	part = lambda z: "hall_%d" % (0 if z < -13 else (1 if z < 12 else 2))
	# The ribs: a deep web, a flange with its bolts, a boss at each foot.
	for z in ribs:
		into(part(z))
		start = -low
		if abs(z - M["HATCH_Z"]) < M["HATCH_WIDTH"] * 0.5 + 0.5:
			start = -math.acos((F + M["HATCH_HEIGHT"] + 1.3) / R)
		arc_beam("dark", start, low, lambda a: R - rib_depth(a) + 0.1, R + 0.05, z - 0.13, z + 0.13, 44)
		arc_beam("iron", start, low, lambda a: R - rib_depth(a), lambda a: R - rib_depth(a) + 0.12, z - 0.42, z + 0.42, 44)
		arc_beam("dark", start, low, R - 0.14, R + 0.05, z - 0.5, z + 0.5, 44)
		n = 26
		for k in range(1, n):
			a = start + (low - start) * k / n
			for dz in (-0.29, 0.29):
				bolts("steel", [on_hull(a, R - rib_depth(a), z + dz)], -on_hull(a, 1, 0), 0.06)
	# The lining: a plate a facet a bay, some gone, a run of copper behind.
	for bay in range(len(ribs) + 1):
		z0 = ribs[bay - 1] if bay > 0 else -half
		z1 = ribs[bay] if bay < len(ribs) else half
		if z1 - z0 < 1.5:
			continue
		into(part((z0 + z1) * 0.5))
		for i in range(M["ENGINE_SEGMENTS"]):
			a = -math.pi + (i + 0.5) * step
			if math.cos(a) * R < F + 0.6:
				continue
			mid = (z0 + z1) * 0.5
			spans = [(z0 + 0.55, z1 - 0.55)]
			if hatch_open(a, mid, 3.0):
				spans = [(p, q) for p, q in ((z0 + 0.55, min(z1 - 0.55, M["HATCH_Z"] - 5.4)), (max(z0 + 0.55, M["HATCH_Z"] + 5.4), z1 - 0.55)) if q - p > 0.6]
			for p, q in spans:
				wide = 2 * R * math.tan(step * 0.5) - 0.24
				basis = turned(x=on_hull(a + math.pi / 2, 1, 0), y=on_hull(a, 1, 0))
				roll = rng.random()
				if roll < 0.13 and math.cos(a) * R > 1.0:
					# Gone: what is behind shows.
					for k in (-0.8, 0.0, 0.8):
						at = on_hull(a, R - 0.1, 0) + basis @ X * k
						rod("copper" if k == 0 else "dark", at + Z * p, at + Z * q, 0.13, 6, False)
					box("rust", (wide, 0.05, 0.3), on_hull(a, R - 0.05, (p + q) * 0.5), basis)
				elif roll < 0.5:
					for k in (-1, 1):
						box("steel" if roll < 0.25 else "iron", (wide * 0.48, 0.12, q - p), on_hull(a, R - 0.05, (p + q) * 0.5) + basis @ X * k * wide * 0.25, basis, 0.05)
				else:
					box("rust" if roll > 0.93 else "iron", (wide, 0.12, q - p), on_hull(a, R - 0.05, (p + q) * 0.5), basis, 0.05)
					box("dark", (wide * 0.9, 0.08, 0.16), on_hull(a, R - 0.13, (p + q) * 0.5), basis)
	# Copper mains along the shoulders, clamped at every rib.
	for side in (-1, 1):
		for k, a in enumerate((0.72, 0.79, 0.86)):
			for c in range(3):
				into("hall_%d" % c)
				z0, z1 = ((-half, -13), (-13, 12), (12, half))[c]
				at = on_hull(side * a, R - 0.62, 0)
				rod("copper", at + Z * z0, at + Z * z1, 0.26, 10, False)
			for z in ribs:
				into(part(z))
				lathe("brass", on_hull(side * a, R - 0.62, z - 0.55), Z, [(0.26, 0), (0.36, 0), (0.36, 0.22), (0.26, 0.22)], 10, False)
	# The stator rings: vanes standing in from the hull to an inner band.
	for z in M["HALL_STATORS"]:
		into(part(z))
		for k in range(9):
			a = (k - 4) * 0.3
			if math.cos(a) < 0.5:
				continue
			blade(on_hull(a, R - 0.1, z), -on_hull(a, 1, 0), Z, on_hull(a + math.pi / 2, 1, 0), 8.0, 2.5, 1.0, 0.7, 0.85, "steel", 8)
			box("brass", (1.5, 0.35, 2.7), on_hull(a, R - 0.35, z), turned(x=on_hull(a + math.pi / 2, 1, 0), y=on_hull(a, 1, 0)), 0.1)
			box("ember", (0.5, 0.03, 0.16), on_hull(a + 0.15, M["STATOR_BAND"] - 0.02, z), turned(x=on_hull(a + 0.15 + math.pi / 2, 1, 0), y=on_hull(a + 0.15, 1, 0)))
			icicles(on_hull(a - 0.1, M["STATOR_BAND"], z), on_hull(a + 0.1, M["STATOR_BAND"], z) - on_hull(a - 0.1, M["STATOR_BAND"], z), 4, 1.6)
		s = M["STATOR_SPAN"]
		arc_beam("iron", -s, s, M["STATOR_BAND"], M["STATOR_BAND"] + 0.45, z - 1.35, z + 1.35, 36)
		for dz in (-1.35, 1.35):
			arc_beam("brass", -s, s, M["STATOR_BAND"] - 0.07, M["STATOR_BAND"] + 0.55, z + dz - 0.1, z + dz + 0.1, 36)
	# The turbine in the west wall, its hub still warm.
	into("hall_wheel")
	face = -half
	for k in range(52):
		a = math.tau * k / 52
		reach = 19.4
		if math.cos(a) * reach < F:
			reach = F / math.cos(a) - 0.15
		root = 5.0
		if reach - root < 1.0:
			continue
		swirl = on_hull(a + math.pi / 2, 1, 0)
		blade(on_hull(a, root, face + 0.35), on_hull(a, 1, 0), (swirl + Z * 0.5).normalized(), (Z - swirl * 0.5).normalized(), reach - root, 1.45, 0.34, -0.5, 1.25, "steel", 5)
	arc_beam("dark", -math.acos(F / 20.4), math.acos(F / 20.4), 19.4, R + 0.05, face - 0.1, face + 0.75, 60)
	arc_beam("brass", -math.acos(F / 12.6), math.acos(F / 12.6), 12.2, 12.55, face + 0.1, face + 0.8, 60)
	h = M["TURBINE_HUB"]
	lathe("iron", (0, 0, face), Z, [(5.6, 0), (5.6, 0.75), (h[0], 0.95), (h[0], h[1] - 0.35), (h[0] - 0.4, h[1])], 40, False)
	lathe("ember", (0, 0, face), Z, [(h[0] - 0.4, h[1] - 0.3), (2.3, h[1] - 0.3)], 40, False)
	lathe("dark", (0, 0, face), Z, [(2.4, h[1] - 0.35), (2.4, h[1] + 0.05), (1.9, h[1] + 0.15), (0.6, h[1] + 0.2), (0, h[1] + 0.2)], 24, False)
	for k in range(16):
		a = math.tau * k / 16
		box("dark", (0.42, h[0] - 2.6, 0.4), on_hull(a, (h[0] + 2.0) * 0.5, face + h[1] - 0.16), turned(x=on_hull(a + math.pi / 2, 1, 0), y=on_hull(a, 1, 0)), 0.08)
	bolts("brass", [on_hull(math.tau * k / 24, h[0] - 0.2, face + h[1] - 0.02) for k in range(24)], Z, 0.1)
	# The east end: a bearing seat, and the glacier come in through it.
	into("hall_2")
	lathe("dark", (0, 0, half), -Z, [(9.5, 0), (9.5, 0.5), (8.6, 0.6), (8.6, 0.25), (6.2, 0.25), (6.2, 0.6), (5.4, 0.6), (5.2, 0.1)], 48, False)
	for k in range(12):
		a = math.tau * k / 12 + 0.13
		if math.cos(a) * 19 > F + 1:
			girder(on_hull(a, 9.4, half - 0.5), on_hull(a, 20.3, half - 0.5), 0.55, 0.7, "iron", -Z)
	crept(end_wall(half, -1, F), -15.0, 9.0, 3.0, 24.0, 1.7, 0.55, 3, 1.0, 0.3)
	# Ice down the hull where the plates let it in.
	for c, side, z0, z1, v0, v1, deep, seed in ((0, 1, -34, -19, 0, 22, 0.6, 11), (1, -1, -4, 9, 5, 26, 0.7, 12), (2, 1, 9, 30, 12, 34, 0.9, 13), (0, -1, -36, -27, 8, 26, 0.8, 14)):
		into("hall_%d" % c)
		base = low if side > 0 else -low
		place = (lambda u, v, off, base=base, side=side: on_hull(base - side * v / R, R - 0.1 - off, u))
		crept(place, z0, z1, v0, v1, deep, 0.5, seed, 1.0, 0.35)
	for z in ribs:
		into(part(z))
		a = rng.uniform(-0.5, 0.5)
		icicles(on_hull(a, R - rib_depth(a), z), on_hull(a + 0.35, R - rib_depth(a), z) - on_hull(a, R - rib_depth(a), z), 9, 2.4)
	# The catwalks: a grating lip, brackets to the hull, the rails, the grid's light.
	walk = F + M["CATWALK_UP"]
	out = math.sqrt(R * R - (walk + 2.0) ** 2) - 0.4
	inner = out - M["CATWALK_WIDTH"]
	for side in (-1, 1):
		for z in [-33.0 + 6.0 * k for k in range(12)]:
			into(part(z))
			girder((side * inner, walk - 0.4, z), (side * (out + 0.7), walk - 0.4, z), 0.35, 0.25)
			rod("dark", (side * (inner + 0.5), walk - 0.7, z), (side * (out + 0.75), walk - 3.0, z), 0.09, 6)
			box("grid", (0.06, 0.07, 1.6), (side * (inner - 0.03), walk - 0.22, z))
			if rng.random() < 0.6:
				icicles((side * (inner + 0.05), walk - 0.4, z + 1.5), Z * 2.5, 7, 1.0)
		for c, (z0, z1) in enumerate(((-half, -13), (-13, 12), (12, half))):
			into("hall_%d" % c)
			box("dark", (0.16, 0.42, z1 - z0), (side * inner, walk - 0.2, (z0 + z1) * 0.5))
		for z0, z1 in M["CATWALK_RAILS"]:
			into(part((z0 + z1) * 0.5))
			rail((side * inner, walk, z0), (side * inner, walk, z1))
		lane = sorted((side * (inner - 3.4), side * inner))
		for a, b in (((-26.0, walk), (-12.0, F)), ((22.0, walk), (8.0, F))):
			into(part(a[0]))
			for x in lane:
				girder((x, a[1] - 0.05, a[0]), (x, b[1] + 0.0, b[0]), 0.6, 0.18)
	# Cover.
	for at, turn in M["HALL_VANES"]:
		into(part(at[1]))
		fallen_vane((at[0], F, at[1]), turn)
	for k, at in enumerate(M["HALL_CRATES"]):
		into(part(at[1]))
		crate((at[0], F, at[1]), 0.0, k)
	for at in M["HALL_TANKS"]:
		into(part(at[1]))
		coolant_tank((at[0], F, at[1]))
	into("hall_0")
	hearth((-6.0, F, 4.0 - M["ENGINE_LENGTH"] * 0.5))
	# Snow blown in at the hatch.
	into("hall_1")
	for k in range(7):
		heap((-19.0 + k * 1.7, F, M["HATCH_Z"] + rng.uniform(-3.5, 3.5)), (5.5, 0.16, 4.5), 40 + k)


# --- The Shaft ----------------------------------------------------------------------

def tube_bank(x: float, out: float, z0: float, z1: float, y0: float, y1: float, pitch=0.62) -> None:
	"""A wall of the heat exchanger: pipes top to bottom, held by collars,
	warm behind toward the foot."""
	z = z0 + pitch * 0.5
	k = 0
	while z < z1:
		rod("copper" if k % 7 == 3 else ("rust" if k % 5 == 1 else "steel"), (x, y0, z), (x, y1, z), 0.24, 8, False)
		z += pitch
		k += 1
	y = y0 + 2.2
	while y < y1:
		box("dark", (0.62, 0.34, z1 - z0), (x + out * 0.05, y, (z0 + z1) * 0.5), None, 0.06)
		y += 4.4
	for k in range(3):
		box("ember", (0.12, 0.05, z1 - z0 - 0.3), (x + out * 0.2, y0 + 2.45 + 4.4 * k, (z0 + z1) * 0.5))


def shaft() -> None:
	h = M["SHAFT_HALF"]
	z0, z1 = M["SHAFT_FROM_Z"], M["SHAFT_TO_Z"]
	foot = z0 - M["SHAFT_FOOT"]
	mid_y = F - M["SHAFT_DEPTH"] * 0.5
	turn = z1 - M["SHAFT_LANDING"]
	gap = h - M["SHAFT_RAMP"]
	into("shaft")
	posts = [foot + 0.4, 5.4, 12.0, 18.5, 25.0, z1 - 0.4]
	for side in (-1, 1):
		for a, b in zip(posts, posts[1:]):
			tube_bank(side * h, -side, a + 0.45, b - 0.45, G, F - 1.0)
		for z in posts:
			box("iron", (0.7, F - 1.0 - G, 0.9), (side * h, (F - 1.0 + G) * 0.5, z), None, 0.12)
			bolts("steel", [(side * (h - 0.35), G + 1.0 + 2.2 * k, z + dz) for k in range(11) for dz in (-0.25, 0.25)], (-side, 0, 0), 0.07)
		box("dark", (0.8, 0.9, z1 - foot), (side * h, F - 1.05, (foot + z1) * 0.5), None, 0.1)
		rail((side * (h + 0.15), F, z0), (side * (h + 0.15), F, z1))
	# The front wall, under the hall's floor, is lost to the ice.
	for x in (-7.5, 0.0, 7.5):
		box("iron", (0.9, F - 1.0 - G, 0.5), (x, (F - 1.0 + G) * 0.5, foot), None, 0.12)
	crept(end_wall(foot, 1, G), -11.0, 11.0, 0.0, 25.0, 0.8, 0.5, 21, 1.0, 0.1)
	crept(flat_wall(-h + 0.2, 1, G), foot, 14.0, 0.0, 25.0, 0.55, 0.5, 22, 1.0, 0.35)
	crept(flat_wall(h - 0.2, -1, G), 14.0, z1, 11.0, 25.5, 0.6, 0.5, 23, 1.0, 0.3)
	# The way on, framed: a heavy lintel, jambs and the grid's light.
	top = G + M["GALLERY_UP"]
	for side in (-1, 1):
		box("iron", (1.3, M["GALLERY_UP"] + 1.2, 0.5), (side * 5.75, G + (M["GALLERY_UP"] + 1.2) * 0.5, z1 - 0.05), None, 0.15)
		box("grid", (0.1, 5.0, 0.06), (side * 5.35, G + 4.0, z1 - 0.32))
		for x in (7.6, 8.7, 9.8):
			rod("copper" if x == 8.7 else "dark", (side * x, G, z1 - 0.1), (side * x, mid_y - 0.8, z1 - 0.1), 0.3, 10, False)
	box("iron", (12.8, 1.3, 0.6), (0, top + 0.65, z1 - 0.05), None, 0.18)
	box("stripe", (9.6, 0.16, 0.04), (0, top + 0.2, z1 - 0.37))
	bolts("brass", [(x * 1.0, top + 0.75, z1 - 0.35) for x in range(-6, 7)], -Z, 0.1)
	for x in range(-10, 11, 4):
		box("iron", (3.7, F - 1.4 - mid_y, 0.16), (x, (F - 1.0 + mid_y) * 0.5, z1 - 0.02), None, 0.06)
	rail((-h, F, z1 - 0.15), (h, F, z1 - 0.15))
	rail((-h, F, z0 + 0.15), (gap, F, z0 + 0.15))
	# The ramps' and the landing's structure and rails.
	under_ramp(gap, h, (z0, F), (turn, mid_y), 0.8)
	under_ramp(-h, -gap, (z0, G), (turn, mid_y), 0.8)
	rail((gap - 0.15, F, z0), (gap - 0.15, mid_y, turn))
	rail((-gap + 0.15, G, z0), (-gap + 0.15, mid_y, turn))
	for z in (turn + 0.3, z1 - 0.5):
		girder((-h, mid_y - 0.8, z), (h, mid_y - 0.8, z), 0.9, 0.5)
	icicles((-h + 1, mid_y - 0.8, turn), X * (h * 2 - 2), 40, 2.0)
	icicles((-h + 0.5, F - 1.0, foot + 0.3), X * (h * 2 - 1), 40, 3.0)
	hearth((4.0, G, turn))


# --- The Coil Galleries ---------------------------------------------------------------

def wall_bay(face: float, into_x: float, z0: float, z1: float, y0: float, up: float, look: int) -> None:
	"""A bay of the galleries' wall between two frames, `look` one of a few."""
	mid, wide = (z0 + z1) * 0.5, z1 - z0
	x = lambda off: face + into_x * off
	turn = turned(x=Vector((0, 0, -into_x)), y=UP)
	box("dark", (0.2, 0.7, wide), (x(0.1), y0 + 0.35, mid), None, 0.05)
	if look == 0:
		# Cooling fins.
		box("iron", (0.1, 4.6, wide), (x(0.05), y0 + 3.0, mid))
		n = int(wide / 0.32)
		for k in range(n):
			box("steel", (0.36, 4.2, 0.07), (x(0.2), y0 + 3.0, z0 + (k + 0.5) * wide / n))
		for y in (1.3, 4.8):
			box("dark", (0.42, 0.2, wide), (x(0.2), y0 + y, mid), None, 0.05)
	elif look == 1:
		# Two plates and a round access port.
		box("iron", (0.14, 5.0, wide * 0.96), (x(0.07), y0 + 3.2, mid), None, 0.05)
		lathe("dark", (x(0.12), y0 + 2.9, mid), (into_x, 0, 0), [(1.25, 0), (1.25, 0.16), (1.0, 0.2), (0.95, 0.1), (0, 0.1)], 24, False)
		lathe("steel", (x(0.2), y0 + 2.9, mid), (into_x, 0, 0), [(0.75, 0), (0.7, 0.1), (0, 0.16)], 20)
		bolts("brass", [(x(0.28), y0 + 2.9 + math.sin(t) * 1.12, mid + math.cos(t) * 1.12) for t in [i * math.tau / 10 for i in range(10)]], (into_x, 0, 0), 0.06)
	elif look == 2:
		# A vent with the furnace's last warmth behind it.
		box("iron", (0.14, 5.0, wide * 0.96), (x(0.05), y0 + 3.2, mid), None, 0.05)
		box("ember", (0.04, 1.3, wide * 0.56), (x(0.14), y0 + 1.9, mid))
		for k in range(7):
			box("dark", (0.22, 0.08, wide * 0.62), (x(0.22), y0 + 1.3 + k * 0.2, mid), Matrix.Rotation(0.6 * into_x, 3, "Z"))
		box("dark", (0.3, 0.16, wide * 0.7), (x(0.16), y0 + 2.7, mid), None, 0.04)
		box("dark", (0.3, 0.16, wide * 0.7), (x(0.16), y0 + 1.1, mid), None, 0.04)
		box("steel", (0.08, 1.5, wide * 0.7), (x(0.16), y0 + 4.2, mid), None, 0.03)
	else:
		# Conduit: a stack of pipes turning up the wall.
		box("rust", (0.1, 5.2, wide), (x(0.05), y0 + 3.0, mid))
		for k in range(5):
			z = z0 + wide * (0.18 + 0.16 * k)
			rod("copper" if k % 2 else "steel", (x(0.2), y0 + 0.6, z), (x(0.2), y0 + 5.6, z), 0.13, 8, False)
		for y in (1.6, 4.4):
			box("dark", (0.36, 0.16, wide * 0.86), (x(0.2), y0 + y, mid), None, 0.04)


def coil(at) -> None:
	"""An Engine Coil standing: two packs of copper round an iron core, warm
	between the turns."""
	at = Vector(at)
	r = M["COIL_RADIUS"]
	lathe("iron", at, UP, [(r + 0.3, 0), (r + 0.3, 0.3), (r + 0.1, 0.4), (0, 0.4)], 20, False)
	for y in (0.45, 2.75):
		winding(at + UP * y, UP, 1.95, r, 0.24, "copper", 24)
	for y in (0.4, 2.42, 4.72):
		lathe("dark", at + UP * y, UP, [(r - 0.1, 0), (r + 0.04, 0), (r + 0.04, 0.05), (r - 0.1, 0.05)], 20, False)
	lathe("ember", at + UP * 2.46, UP, [(r - 0.12, 0), (r - 0.12, 0.28)], 20)
	for k in range(6):
		a = math.tau * k / 6
		rod("brass", at + Vector((math.cos(a) * (r - 0.02), 2.4, math.sin(a) * (r - 0.02))), at + Vector((math.cos(a) * (r - 0.02), 2.8, math.sin(a) * (r - 0.02))), 0.07, 6)
	lathe("iron", at + UP * 4.75, UP, [(r, 0), (r, 0.3), (0.5, 0.6), (0.45, 0.6)], 20, False)
	rod("dark", at + UP * 5.3, at + UP * M["GALLERY_UP"], 0.42, 12, False)
	for y in (5.7, 6.7, 7.7):
		lathe("brass", at + UP * y, UP, [(0.42, 0), (0.52, 0.02), (0.52, 0.2), (0.42, 0.22)], 12, False)
	lathe("frost", at + UP * 4.98, UP, [(r + 0.04, -0.12), (r * 0.98, 0.14), (0.6, 0.42)], 16)


def wound_arch(x: float, z: float, half: float, high: float, y0: float) -> None:
	"""A bus arch over a cross hall's mouth, wound in copper."""
	# Sunk in the wall it stands on: the windings come out no further than `REACH`.
	leg = half + 0.64 - REACH
	bend = 3.2
	path = [Vector((x, y0, z - leg)), Vector((x, y0 + high - bend, z - leg))]
	for k in range(1, 7):
		a = math.pi / 2 * k / 6
		path.append(Vector((x, y0 + high - bend + math.sin(a) * bend, z - leg + bend - math.cos(a) * bend)))
	path += [Vector((p.x, p.y, 2 * z - p.z)) for p in reversed(path)]
	tube("dark", path, 0.3, 10)
	run = 0.0
	for a, b in zip(path, path[1:]):
		long = (b - a).length
		if long < 0.2:
			continue
		if a.y > y0 + 0.5 or long > 3:
			lo = 1.1 if a.y < y0 + 0.1 else 0.05
			hi = long - (1.1 if b.y < y0 + 0.1 else 0.05)
			if hi - lo > 0.3:
				winding(a + (b - a) * lo / long, b - a, hi - lo, 0.42, 0.22, "copper", 12)
		run += long
	for s in (-1, 1):
		box("iron", (1.0, 1.0, 0.9), (x, y0 + 0.5, z + s * half), None, 0.12)
		box("brass", (0.8, 0.12, 0.84), (x, y0 + 1.05, z + s * half))


def galleries() -> None:
	g, up = G, M["GALLERY_UP"]
	roof = g + up
	rooms = M["GALLERY_ROOMS"]
	name = lambda x, z: "gallery_%s%d" % ("n" if x > 0 else "s", 0 if z < 74 else 1)
	inner_open = [(38, 48), (69, 79), (100, 110)]
	outer_open = [(52, 60), (84, 92)]
	shut = lambda z, gaps, pad: not any(a - pad < z < b + pad for a, b in gaps)
	frames = [38.6 + k * 5.925 for k in range(13)]
	walk = M["WALKWAY"]
	for side in (-1, 1):
		for z in frames:
			into(name(side, z))
			# The frame: legs, haunches, a beam across.
			for face, gaps, out in ((6.0, inner_open, 1), (20.0, outer_open, -1)):
				if shut(z, gaps, 0.5):
					box("dark", (0.4, up, 0.8), (side * (face + out * 0.2), g + up * 0.5, z), None, 0.08)
					box("iron", (0.16, up - 2.4, 1.1), (side * (face + out * 0.12), g + (up - 2.4) * 0.5, z), None, 0.05)
				a, b = Vector((side * (face + out * 0.1), roof - 2.6, z)), Vector((side * (face + out * 2.4), roof - 0.4, z))
				box("dark", (3.3, 0.5, 0.6), (a + b) * 0.5, turned(x=b - a, z=Z), 0.08)
				box("iron", (0.7, 1.0, 0.9), a, None, 0.1)
			girder((side * 6.0, roof, z), (side * 20.0, roof, z), 0.75, 0.7)
			bolts("steel", [(side * x, roof - 0.76, z + dz) for x in (9.0, 9.5, 12.7, 13.3, 16.5, 17.0) for dz in (-0.22, 0.22)], -UP, 0.07)
		# The walls, a bay at a time.
		for face, gaps, out in ((6.0, inner_open, 1), (20.0, outer_open, -1)):
			edges = sorted(set([38.0, 110.0] + [e for gap in gaps for e in gap] + [z for z in frames if shut(z, gaps, 0.2)]))
			for a, b in zip(edges, edges[1:]):
				if not shut((a + b) * 0.5, gaps, 0.0) or b - a < 1.6:
					continue
				into(name(side, (a + b) * 0.5))
				wall_bay(side * face, side * out, a + 0.5, b - 0.5, g, up, rng.randrange(4))
			# Three copper bars run the hall's length on insulators.
			for c, (z0, z1) in enumerate(((38.0, 74.0), (74.0, 110.0))):
				into(name(side, z0 + 1))
				for k in range(3):
					box("copper", (0.09, 0.26, z1 - z0), (side * (face + out * 0.62), roof - 1.35 - k * 0.42, (z0 + z1) * 0.5))
			for z in frames:
				into(name(side, z))
				for k in range(3):
					rod("frost", (side * (face + out * 0.3), roof - 1.35 - k * 0.42, z), (side * (face + out * 0.7), roof - 1.35 - k * 0.42, z), 0.1, 8)
		# Overhead: a duct, pipes and slack cable between the frames.
		for z0, z1 in zip(frames, frames[1:]):
			into(name(side, (z0 + z1) * 0.5))
			box("iron", (1.8, 0.5, z1 - z0 - 0.8), (side * 14.6, roof - 0.25, (z0 + z1) * 0.5), None, 0.08)
			for x in (10.2, 10.7):
				rod("steel", (side * x, roof - 0.5, z0), (side * x, roof - 0.5, z1), 0.16, 8, False)
			tube("dark", sag((side * 12.0, roof - 0.75, z0), (side * 12.2, roof - 0.75, z1), rng.uniform(0.3, 1.0)), 0.05, 5)
			tube("dark", sag((side * 12.3, roof - 0.75, z0), (side * 11.9, roof - 0.75, z1), rng.uniform(0.2, 0.7)), 0.035, 5)
			if rng.random() < 0.5:
				icicles((side * 13.7, roof - 0.5, z0 + 1.0), Z * 3.5, 9, 1.2)
	# The cross halls: plated walls, and an arch of wound copper at each mouth.
	for z0, z1 in inner_open:
		mid = (z0 + z1) * 0.5
		into("gallery_x%d" % (0 if mid < 60 else (1 if mid < 90 else 2)))
		for x in (-5.4, 5.4):
			wound_arch(x, mid, 5.0, up - 0.35, g)
		for x in (-3.2, 0.0, 3.2):
			girder((x, roof, z0), (x, roof, z1), 0.6, 0.5)
		for wall, out in ((z0, 1), (z1, -1)):
			if abs(wall - 38.0) < 0.1 or abs(wall - 110.0) < 0.1:
				continue
			for x in (-3.3, 0.0, 3.3):
				box("iron", (3.1, up - 1.2, 0.16), (x, g + (up - 1.2) * 0.5, wall + out * 0.06), None, 0.06)
				box("dark", (2.4, 0.2, 0.2), (x, g + 3.4, wall + out * 0.14), None, 0.04)
			box("grid", (1.6, 0.06, 0.05), (0, g + 2.6, wall + out * 0.17))
	# The alcoves and their coils.
	for at in [(s * (M["GALLERY_ROOMS"][6][1] - (r + 0.4)), z) for s in (1, -1) for r in (M["COIL_RADIUS"],) for a, b in outer_open for z in ((a + b) * 0.5 - 2.2, (a + b) * 0.5 + 2.2)]:
		into(name(at[0], at[1]))
		coil((at[0], g, at[1]))
	for side in (-1, 1):
		for a, b in outer_open:
			into(name(side, a))
			for z in (a, b):
				box("iron", (0.9, up, 0.5), (side * 20.35, g + up * 0.5, z + (0.1 if z == a else -0.1)), None, 0.12)
			box("iron", (0.8, 1.0, b - a), (side * 20.4, roof - 0.5, (a + b) * 0.5), None, 0.12)
			box("stripe", (0.03, 0.14, b - a - 1.0), (side * 19.98, roof - 0.85, (a + b) * 0.5))
			for z in (a + 1.0, (a + b) * 0.5, b - 1.0):
				box("dark", (0.3, up, 0.3), (side * 25.95, g + up * 0.5, z), None, 0.05)
			tube("copper", [(side * 24.3, roof - 1.6, a + 1.8), (side * 23.6, roof - 1.3, (a + b) * 0.5), (side * 24.3, roof - 1.6, b - 1.8)], 0.16, 8)
	# The way in from the Shaft and the way on to the Descent.
	for z0, z1 in ((31.0, 38.0), (110.0, 114.0)):
		into("gallery_x0" if z0 < 60 else "gallery_x2")
		for z in (z0 + 0.8, z1 - 0.8):
			for s in (-1, 1):
				box("iron", (0.4, up, 0.9), (s * 4.9, g + up * 0.5, z), None, 0.1)
				box("dark", (2.6, 0.45, 0.7), (s * 4.0, roof - 0.95, z), Matrix.Rotation(-s * 0.72, 3, "Z"), 0.08)
			girder((-5.0, roof, z), (5.0, roof, z), 0.6, 0.8)
	# The coolant: a skin of ice, a kerb it broke, a frozen fall at its head.
	x0, x1, z0, z1 = M["GALLERY_COOLANT"]
	for k, (a, b) in enumerate(((z0, 74.0), (74.0, z1))):
		into("gallery_s%d" % k)
		pts, polys = [], []
		nx, nz = 6, int((b - a) / 0.7)
		for j in range(nz + 1):
			for i in range(nx + 1):
				x, z = x0 + (x1 - x0) * i / nx, a + (b - a) * j / nz
				pts.append((x, g + 0.05 + 0.07 * noise.noise(Vector((x * 0.8, z * 0.45, 4.0))), z))
		for j in range(nz):
			for i in range(nx):
				q = j * (nx + 1) + i
				polys.append((q, q + nx + 1, q + nx + 2, q + 1))
		faces("ice", pts, polys, True)
		for x in (x0 - 0.15, x1 + 0.15):
			z = a
			while z < b - 0.1:
				long = min(3.0, b - z)
				if rng.random() > 0.16:
					box("steel", (0.3, 0.2, long - 0.06), (x, g + 0.1, z + long * 0.5), None, 0.05)
				z += 3.0
		for i in range(7):
			heap((rng.choice((x0, x1)) + rng.uniform(-0.3, 0.3), g, rng.uniform(a, b)), (2.6, 0.22, 3.4), 60 + i, "ice")
	into("gallery_s0")
	crept(end_wall(38.0, 1, g), -18.0, -8.0, 0.0, 8.6, 0.8, 0.4, 31, 1.0, 0.12)
	into("gallery_s1")
	crept(flat_wall(-20.0, 1, g), 92.5, 109.5, 0.0, 9.0, 0.5, 0.45, 32, 1.0, 0.25)
	into("gallery_n1")
	crept(flat_wall(6.0, 1, g), 80.0, 97.0, 2.0, 9.0, 0.6, 0.45, 33, 1.0, 0.3)
	into("gallery_n0")
	crept(end_wall(38.0, 1, g), 9.0, 20.0, 1.0, 9.0, 0.6, 0.45, 34, 1.0, 0.25)
	# The walkway: rail, trussed posts, the grid's light under its lip.
	wx0, wx1, wz0, wz1 = walk
	top = g + M["WALKWAY_UP"]
	ramp = M["WALKWAY_RAMP"]
	for k, (a, b) in enumerate(((wz0, 74.0), (74.0, wz1))):
		into("gallery_n%d" % k)
		rail((wx0 + 0.15, top, a), (wx0 + 0.15, top, b))
		girder((wx0 + 0.3, top - 0.5, a), (wx0 + 0.3, top - 0.5, b), 0.5, 0.35)
	start = 2.0 / ramp * M["WALKWAY_UP"]
	into("gallery_n0")
	rail((wx0 + 0.15, g + start, wz0 - ramp + 2.0), (wx0 + 0.15, top, wz0))
	into("gallery_n1")
	rail((wx0 + 0.15, top, wz1), (wx0 + 0.15, g + start, wz1 + ramp - 2.0))
	z = wz0 + 4.0
	while z < wz1 - 2.0:
		into(name(1, z))
		box("iron", (0.5, 0.3, 0.7), (wx0 + 0.4, g + 0.15, z), None, 0.06)
		box("dark", (0.34, M["WALKWAY_UP"] - 0.5, 0.34), (wx0 + 0.4, g + (M["WALKWAY_UP"] - 0.5) * 0.5, z), None, 0.05)
		for s in (-1, 1):
			rod("dark", (wx0 + 0.4, top - 2.2, z), (wx0 + 0.4, top - 0.9, z + s * 1.3), 0.08, 6)
		girder((wx0 + 0.3, top - 0.5, z), (wx1, top - 0.5, z), 0.4, 0.3)
		box("grid", (0.05, 0.06, 1.6), (wx0 - 0.03, top - 0.3, z + 4.0))
		z += 9.0
	# Cover and the hearth.
	for k, at in enumerate(M["GALLERY_CRATES"]):
		into(name(at[0], at[1]))
		crate((at[0], g, at[1]), 0.0, 20 + k)
	for at, turn in M["GALLERY_HOUSINGS"]:
		into(name(at[0], at[1]))
		spool((at[0], g, at[1]), turn)
	into("gallery_x1")
	hearth((0.0, g, 74.0))


# --- The Descent ------------------------------------------------------------------------

def descent() -> None:
	h = M["DESCENT_HALF"]
	z0, z1 = M["DESCENT_FROM_Z"], M["DESCENT_TO_Z"]
	step = M["DESCENT_DROP"] / 3.0
	top = G + M["GALLERY_UP"] + M["DESCENT_ROOF"]
	west, east = z0 + M["DESCENT_LANDING"], z1 - M["DESCENT_FOOT"]
	lane = h - M["DESCENT_LANE"]
	levels = [D + k * 5.2 for k in range(11) if D + k * 5.2 < top]
	posts = [z0 + 0.6 + k * 7.6 for k in range(9)]
	for side in (-1, 1):
		for k, (a, b) in enumerate(zip(posts, posts[1:])):
			into("descent_%d" % (0 if a < 143 else 1))
			mid = (a + b) * 0.5
			for j, y in enumerate(levels):
				high = min(5.2, top - y) - 0.6
				if high < 1.0:
					continue
				look = rng.random()
				hot = j < 4
				if look < 0.3:
					# A trunk of copper going down behind the armour.
					box("rust", (0.08, high, b - a - 1.0), (side * h, y + 0.3 + high * 0.5, mid))
					for z in (mid - 1.6, mid, mid + 1.6):
						rod("copper", (side * (h + 0.35), y, z), (side * (h + 0.35), y + high + 0.6, z), 0.62, 12, False)
				elif look < 0.45 and hot:
					box("ember", (0.04, high * 0.5, b - a - 2.4), (side * (h - 0.06), y + 0.3 + high * 0.5, mid))
					n = 12
					for i in range(n):
						box("dark", (0.3, high * 0.6, 0.14), (side * (h - 0.12), y + 0.3 + high * 0.5, a + 1.0 + (i + 0.5) * (b - a - 2.0) / n))
					for s in (-1, 1):
						box("iron", (0.34, 0.3, b - a - 1.4), (side * (h - 0.1), y + 0.3 + high * (0.5 + s * 0.32), mid), None, 0.06)
				else:
					box("iron" if look < 0.85 else "steel", (0.26, high, b - a - 1.1), (side * (h - 0.02), y + 0.3 + high * 0.5, mid), None, 0.12)
					box("dark", (0.2, 0.3, b - a - 2.0), (side * (h - 0.16), y + 0.3 + high * 0.5, mid), None, 0.05)
		for z in posts:
			into("descent_%d" % (0 if z < 143 else 1))
			box("dark", (0.55, top - D, 1.0), (side * (h - 0.05), (top + D) * 0.5, z), None, 0.12)
			bolts("steel", [(side * (h - 0.33), D + 1.2 + 2.6 * k, z + dz) for k in range(20) for dz in (-0.3, 0.3)], (-side, 0, 0), 0.08)
		for y in levels[1:]:
			for c, (a, b) in enumerate(((z0, 145.0), (145.0, z1))):
				into("descent_%d" % c)
				box("dark", (0.5, 0.45, b - a), (side * h, y, (a + b) * 0.5), None, 0.1)
	for z in posts:
		into("descent_%d" % (0 if z < 143 else 1))
		girder((-h, top, z), (h, top, z), 0.9, 0.7)
	# The ramps, landings and their rails.
	into("descent_0")
	under_ramp(lane, h, (west, G), (east, G - step), 0.8)
	under_ramp(-h, -lane, (west, G - step * 2), (east, G - step), 0.8)
	rail((lane + 0.15, G, west), (lane + 0.15, G - step, east))
	rail((-lane - 0.15, G - step * 2, west), (-lane - 0.15, G - step, east))
	rail((lane + 0.15, G - step * 2, west), (lane + 0.15, D, east))
	rail((-h, G, west - 0.15), (lane, G, west - 0.15))
	rail((-lane, G - step * 2, west - 0.15), (lane, G - step * 2, west - 0.15))
	for z in (z0 + 0.5, west - 0.4):
		for y in (G, G - step * 2):
			girder((-h, y - 0.8, z), (h, y - 0.8, z), 0.9, 0.5)
	icicles((-h + 1, G - 1.0, west), X * (h * 2 - 2), 34, 2.6)
	icicles((-h + 1, G - step * 2 - 0.8, west), X * (h - 1), 20, 2.0)
	into("descent_1")
	rail((-lane, G - step, east + 0.15), (lane, G - step, east + 0.15))
	rail((-h, G - step, east + M["DESCENT_LANDING"] - 0.15), (h, G - step, east + M["DESCENT_LANDING"] - 0.15))
	for z in (east + 0.4, east + M["DESCENT_LANDING"] - 0.6):
		girder((-h, G - step - 0.8, z), (h, G - step - 0.8, z), 0.9, 0.5)
	icicles((-h + 1, G - step - 0.8, east + M["DESCENT_LANDING"] - 0.2), X * (h * 2 - 2), 34, 2.4)
	# The solid third ramp's flank, plated.
	n = 6
	for k in range(n):
		a, b = west + (east - west) * k / n, west + (east - west) * (k + 1) / n
		y = G - step * 2 - step * (k + 1) / n
		if y - D > 0.8:
			box("iron", (0.14, y - D - 0.3, (b - a) - 0.2), (lane - 0.02, (y + D) * 0.5, (a + b) * 0.5), None, 0.05)
	# Ice: down the west end behind the landings, and a great fall in the north corner.
	into("descent_0")
	crept(end_wall(z0, 1, D), -11.0, 1.0, 0.0, 24.0, 0.8, 0.55, 41, 1.0, 0.1)
	crept(flat_wall(-h + 0.3, 1, D), z0, z0 + 24.0, 0.0, 38.0, 0.6, 0.6, 42, 1.0, 0.25)
	into("descent_1")
	crept(end_wall(z1, -1, D), -10.8, 10.8, 13.0, 50.0, 1.3, 0.6, 43, 1.0, 0.15)
	icicles((-7.0, D + 13.6, z1 - 0.6), X * 14.0, 26, 3.4)
	# The door to the Heart: a toothed frame, the seal's leaves drawn back.
	half, high = M["HEART_DOOR"] * 0.5, M["HEART_DOOR_UP"]
	for s in (-1, 1):
		box("iron", (1.5, high + 1.4, 0.6), (s * (half + 0.8), D + (high + 1.4) * 0.5, z1 - 0.15), None, 0.2)
		box("steel", (0.5, high, 0.9), (s * (half + 0.15), D + high * 0.5, z1 + 0.4), None, 0.1)
		for k in range(5):
			box("steel", (0.3, 0.75, 0.8), (s * (half - 0.1), D + 0.9 + k * 1.55, z1 + 0.45), None, 0.08)
		box("ember", (0.12, high - 0.8, 0.05), (s * (half + 0.45), D + high * 0.5, z1 - 0.47))
		for k in range(6):
			box("stripe", (0.4, 0.12, 0.03), (s * (half + 1.05), D + 0.8 + k * 0.32, z1 - 0.46), Matrix.Rotation(0.6, 3, "Z"))
		for x in (7.9, 8.9, 9.9):
			rod("copper" if x == 8.9 else "dark", (s * x, D, z1 - 0.1), (s * x, D + 13.0, z1 - 0.1), 0.34, 10, False)
	box("iron", (half * 2 + 3.2, 1.7, 0.7), (0, D + high + 0.95, z1 - 0.15), None, 0.25)
	box("ember", (half * 2 - 0.4, 0.12, 0.05), (0, D + high + 0.35, z1 - 0.52))
	lathe("brass", (0, D + high + 1.05, z1 - 0.5), -Z, [(0.75, 0), (0.75, 0.12), (0.5, 0.16), (0.45, 0.06), (0, 0.06)], 20, False)
	bolts("brass", [(x * 1.1, D + high + 1.3, z1 - 0.5) for x in range(-5, 6) if x != 0], -Z, 0.11)
	# Cover, the hearth, the switch by the lift.
	for k, at in enumerate(M["DESCENT_CRATES"]):
		into("descent_1")
		crate(at, 0.0, 40 + k)
	hearth((5.0, D, 172.0))
	sx, sz = M["LIFT_SWITCH"]
	box("iron", (1.4, 1.3, 0.8), (sx, D + 0.65, sz + 1.2), None, 0.12)
	box("steel", (1.2, 0.08, 0.7), (sx, D + 1.3, sz + 1.1), Matrix.Rotation(-0.35, 3, "X"), 0.03)
	rod("brass", (sx + 0.4, D + 1.2, sz + 1.1), (sx + 0.4, D + 1.75, sz + 0.95), 0.05, 6)
	lathe("rust", (sx + 0.4, D + 1.72, sz + 0.96), UP, [(0, 0), (0.1, 0.03), (0.1, 0.14), (0, 0.18)], 8)


# --- The Heart ----------------------------------------------------------------------------

def heart() -> None:
	c, r, up, bottom = M["HEART_Z"], M["HEART_RADIUS"], M["HEART_UP"], D
	roof = bottom + up
	middle = Vector((0, bottom, c))
	out = lambda a: Vector((math.sin(a), 0, math.cos(a)))
	n = M["HEART_SEGMENTS"]
	step = math.tau / n
	door = lambda a: abs(math.remainder(a - math.pi, math.tau))
	quarter = lambda a: "heart_%d" % (int((a % math.tau) / (math.pi / 2)) % 4)
	ledge = M["HEART_BALCONY"]
	# The way in.
	into("heart_way")
	z0, z1 = M["DESCENT_TO_Z"] + 1.0, c - r + 1.5
	half, high = M["HEART_DOOR"] * 0.5, M["HEART_DOOR_UP"]
	for z in (z0 + 0.7, (z0 + z1) * 0.5, z1 - 0.7):
		for s in (-1, 1):
			box("iron", (0.4, high, 0.9), (s * (half - 0.1), bottom + high * 0.5, z), None, 0.1)
			box("dark", (2.4, 0.45, 0.7), (s * (half - 0.9), bottom + high - 0.9, z), Matrix.Rotation(-s * 0.72, 3, "Z"), 0.08)
		girder((-half, bottom + high, z), (half, bottom + high, z), 0.5, 0.8)
	hearth((0, bottom, M["DESCENT_TO_Z"] + 3.0))
	# Great arms rise up the wall and bend in over the core.
	for i in range(n):
		a = i * step
		into(quarter(a))
		o = out(a)
		side = out(a + math.pi / 2)
		if i % 2 == 0:
			from_y = high + 1.0 if door(a) < step * 1.5 else 0.0
			if abs(math.remainder(a, math.tau)) < step * 1.5:
				from_y = 11.2
			path = [(r - 0.1, from_y), (r - 0.1, 12.0), (r - 0.3, 19.0), (r - 2.2, 25.0), (r - 7.0, 29.5), (r - 14.0, 32.0), (9.0, 33.0)]
			path = [p for k, p in enumerate(path) if k == 0 or p[1] > from_y]
			deep = [0.45, 0.6, 1.3, 1.9, 1.8, 1.4, 1.0][-len(path):]
			pts, polys = [], []
			for k, (rad, y) in enumerate(path):
				ahead = Vector((path[min(k + 1, len(path) - 1)][0] - path[max(k - 1, 0)][0], path[min(k + 1, len(path) - 1)][1] - path[max(k - 1, 0)][1])).normalized()
				inward = (-ahead[1], ahead[0])
				for dn, w in ((0.0, 0.9), (deep[k], 0.5)):
					p = middle + o * (rad + inward[0] * dn) + UP * (y + inward[1] * dn)
					pts += [p - side * w * 0.5, p + side * w * 0.5]
			for k in range(len(path) - 1):
				b = k * 4
				for q in ((0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)):
					quad = [pts[b + j] for j in q]
					mid = sum(quad, Vector()) / 4
					heartline = sum(pts[b:b + 8], Vector()) / 8
					normal = (quad[1] - quad[0]).cross(quad[2] - quad[0])
					if normal.dot(mid - heartline) < 0:
						quad.reverse()
					faces("iron" if q[0] != 2 else "steel", quad, [(0, 1, 2, 3)])
			for k in range(1, len(path)):
				rad, y = path[k]
				if y > 13:
					box("brass", (1.1, 0.5, 0.6), middle + o * (rad - deep[k] * 0.4) + UP * y, turned(x=side, y=UP), 0.1)
		else:
			# Between the arms: armour below the balcony, ducts and copper above.
			if door(a) < step * 1.6 or abs(math.remainder(a, math.tau)) < step * 1.6:
				continue
			basis = turned(x=side, y=UP)
			wide = 2 * r * math.sin(step) - 1.2
			socket = any(abs(math.remainder(a - math.radians(s), math.tau)) < step * 0.8 for s in M["HEART_SOCKETS"])
			if not socket:
				box("iron", (wide, 3.4, 0.2), middle + o * (r - 0.12) + UP * 2.2, basis, 0.08)
				box("dark", (wide * 0.8, 2.2, 0.16), middle + o * (r - 0.24) + UP * 5.6, basis, 0.05)
				if i % 4 == 1:
					box("ember", (wide * 0.5, 0.5, 0.05), middle + o * (r - 0.34) + UP * 5.6, basis)
					for k in range(5):
						box("dark", (0.12, 0.7, 0.1), middle + o * (r - 0.38) + UP * 5.6 + side * (k - 2) * wide * 0.11, basis)
			box("iron", (wide, 6.0, 0.3), middle + o * (r - 0.15) + UP * 13.6, basis, 0.12)
			for k in range(-2, 3):
				rod("copper" if k % 2 == 0 else "steel", middle + o * (r - 0.2) + side * k * 0.62 + UP * 17.0, middle + o * (r - 0.2) + side * k * 0.62 + UP * (up - 0.5), 0.24, 8, False)
			for y in (17.2, 22.0, 27.0):
				box("dark", (wide, 0.5, 0.5), middle + o * (r - 0.2) + UP * y, basis, 0.1)
	into("heart_core")
	lathe("dark", (0, roof, c), -UP, [(9.6, 0), (9.6, 1.1), (8.0, 1.3), (8.0, 0.5), (5.4, 0.5), (5.0, 1.6), (3.6, 1.9), (0, 1.9)], 40, False)
	lathe("brass", (0, roof, c), -UP, [(9.7, 0.4), (9.7, 0.8), (9.5, 0.8)], 40, False)
	# The core: a shell of iron and ice over the light in it, in three hoops.
	core = middle + UP * M["CORE_UP"]
	k_r = M["CORE_RADIUS"]
	shell(core, k_r)
	for k, (hoop, tilt) in enumerate(zip(M["CORE_HOOPS"], M["CORE_TILTS"])):
		axis = Vector((math.sin(tilt[0]) * math.cos(tilt[1]), math.cos(tilt[0]), math.sin(tilt[0]) * math.sin(tilt[1])))
		ring("iron" if k != 1 else "brass", core, axis, hoop, 0.3, 48, 8)
		side = axis.orthogonal().normalized()
		other = axis.cross(side)
		for j in range(8):
			a = math.tau * j / 8 + k
			spoke = side * math.cos(a) + other * math.sin(a)
			tangent = axis.cross(spoke)
			winding(core + spoke * hoop - tangent * 0.8, tangent, 1.6, 0.46, 0.2, "copper", 12)
	for k in range(4):
		a = math.pi / 4 + k * math.pi / 2
		o = out(a)
		girder(core + o * (M["CORE_HOOPS"][2] + 0.2) + UP * 1.5, middle + o * 9.0 + UP * (up - 1.0), 0.9, 0.6, "iron", o)
		rod("steel", core + o * k_r * 0.8 + UP * k_r * 0.6, middle + o * 4.4 + UP * (up - 1.7), 0.22, 8)
		tube("dark", sag(core + o * 5.0 + UP * 3.6, middle + o * 16.0 + UP * (up - 1.6), 2.6, 10), 0.09, 6)
		tube("copper", sag(core + o * 4.6 + UP * 4.0, middle + out(a + 0.25) * 14.0 + UP * (up - 1.2), 1.8, 10), 0.11, 6)
	lathe("iron", core - UP * (k_r - 0.4), -UP, [(1.9, 0), (1.6, 0.6), (0.9, 0.9), (0.55, 2.0), (0, 2.8)], 16, False)
	icicles(core + Vector((-2.4, -k_r * 0.86, 0)), X * 4.8, 14, 2.6)
	icicles(core + Vector((0, -k_r * 0.86, -2.4)), Z * 4.8, 14, 2.2)
	# The pylons: stacks of coil, clamped, with the coolant's light in the gaps.
	pr = M["PYLON_RADIUS"]
	for sx in (-1, 1):
		for sz in (-1, 1):
			at = Vector((sx * M["HEART_PYLON"], bottom, c + sz * M["HEART_PYLON"]))
			lathe("iron", at, UP, [(pr + 0.6, 0), (pr + 0.6, 0.9), (pr + 0.25, 1.2), (pr, 1.2)], 24, False)
			bolts("brass", [at + Vector((math.cos(t) * (pr + 0.42), 1.02, math.sin(t) * (pr + 0.42))) for t in [k * math.tau / 12 for k in range(12)]], UP, 0.09)
			rod("dark", at + UP, at + UP * up, pr - 0.35, 16, False)
			y = 1.5
			k = 0
			while y < up - 2.5:
				winding(at + UP * y, UP, 3.0, pr, 0.33, "copper", 20)
				lathe("frost" if k % 2 else "iron", at + UP * (y + 3.05), UP, [(pr - 0.3, 0), (pr + 0.12, 0.05), (pr + 0.12, 0.3), (pr - 0.3, 0.35)], 20, False)
				lathe("cold", at + UP * (y + 3.45), UP, [(pr - 0.32, 0), (pr - 0.32, 0.4)], 20)
				lathe("iron", at + UP * (y + 3.9), UP, [(pr - 0.3, 0), (pr + 0.12, 0.03), (pr + 0.12, 0.2), (pr - 0.3, 0.24)], 20, False)
				for j in range(4):
					t = j * math.pi / 2 + 0.4
					o = Vector((math.cos(t), 0, math.sin(t))) * (pr - 0.02)
					rod("brass", at + o + UP * (y + 3.1), at + o + UP * (y + 4.0), 0.08, 6)
				y += 4.2
				k += 1
			lathe("iron", at + UP * (up - 1.4), UP, [(pr, 0), (pr + 0.3, 0.3), (pr + 1.2, 1.4)], 20, False)
			# The nozzles the purges come out of, facing the other three.
			for ox, oz in ((-sx, -sz), (-sx, 0), (0, -sz)):
				if ox == 0:
					continue
				o = Vector((ox, 0, oz)).normalized()
				box("dark", (1.5, 0.6, 0.5), at + o * (pr + 0.38) + UP * 0.62, turned(y=UP, z=o), 0.1)
				box("cold", (1.1, 0.1, 0.05), at + o * (pr + 0.65) + UP * 0.62, turned(y=UP, z=o))
			heap(at + Vector((sx * 1.6, 0, 0)), (4.4, 0.5, 6.0), int(sx * 2 + sz + 5))
	# The floor: rings and seams let into it, and a grate under the core.
	into("heart_floor")
	for rad, wide, kind in ((6.4, 0.35, "brass"), (17.6, 0.5, "dark"), (24.2, 0.22, "brass"), (30.0, 0.5, "dark")):
		lathe(kind, middle, UP, [(rad, 0.0), (rad, 0.035), (rad - wide, 0.035), (rad - wide, 0.0)], 72, False)
	lathe("ember", middle + UP * 0.012, UP, [(6.0, 0), (0, 0)], 32, False)
	for k in range(-15, 16):
		x = k * 0.4
		long = math.sqrt(max(6.05 ** 2 - x * x, 0.02))
		box("dark", (0.27, 0.05, long * 2), middle + Vector((x, 0.03, 0)))
	for k in range(24):
		a = math.tau * k / 24 + 0.13
		box("dark", (0.16, 0.03, 10.6), middle + out(a) * 12.0 + UP * 0.015, turned(y=UP, z=out(a)))
	# The balcony: brackets under it, a rail, a dripping edge.
	inner = r - M["HEART_LEDGE"]
	for i in range(n):
		a = (i + 0.5) * step
		into(quarter(a))
		o, side = out(a), out(a + math.pi / 2)
		basis = turned(x=side, y=UP)
		wide = inner * step
		if abs(abs(math.remainder(a, math.tau)) - math.radians(70.0)) > math.radians(12.0):
			p = middle + o * (inner + 0.15) + UP * ledge
			rail(p - side * wide * 0.5, p + side * wide * 0.5)
		box("dark", (wide + 0.1, 0.5, 0.2), middle + o * (inner - 0.1) + UP * (ledge - 0.35), basis, 0.05)
		if i % 2 == 0:
			girder(middle + o * inner + UP * (ledge - 0.8), middle + o * r + UP * (ledge - 0.8), 0.6, 0.35)
			rod("dark", middle + o * (inner + 0.7) + UP * (ledge - 1.2), middle + o * (r - 0.1) + UP * (ledge - 3.2), 0.12, 6)
		if i % 5 == 2:
			icicles(middle + o * (inner - 0.1) + UP * (ledge - 0.55) - side * wide * 0.5, side * wide, 12, 1.8)
	for side in (-1, 1):
		x0, x1 = sorted((side * M["HEART_RAMP"][0], side * M["HEART_RAMP"][1]))
		a, b = (c - 12.0, bottom), (c + 8.0, bottom + ledge)
		into("heart_0" if side > 0 else "heart_3")
		rail((side * M["HEART_RAMP"][0], a[1], a[0]), (side * M["HEART_RAMP"][0], b[1], b[0]))
		for x in (x0 + 0.3, x1 - 0.3):
			girder((x, a[1] + 0.2, a[0] + 2.6), (x, b[1] - 1.0, b[0]), 0.8, 0.4)
		for z, y in ((c + 0.0, 5.4 - 1.2), (c + 7.0, 8.5 - 1.2)):
			for x in (x0 + 0.3, x1 - 0.3):
				box("dark", (0.4, y, 0.4), (x, bottom + y * 0.5, z), None, 0.06)
	# The sockets the Wardens come out of: a cradle in the wall, clamps open.
	for s in M["HEART_SOCKETS"]:
		a = math.radians(s)
		into(quarter(a))
		o, side = out(a), out(a + math.pi / 2)
		basis = turned(x=side, y=UP)
		at = middle + o * (r - 0.1)
		box("dark", (3.4, 5.0, 0.2), at + UP * 2.5, basis)
		for k in (-1, 1):
			box("iron", (0.7, 5.6, 0.5), at - o * 0.12 + side * k * 2.0 + UP * 2.8, basis, 0.14)
			box("cold", (0.09, 4.2, 0.05), at - o * 0.4 + side * k * 1.72 + UP * 2.5, basis)
			for y in (1.4, 3.4):
				box("brass", (0.8, 0.3, 0.45), at - o * 0.2 + side * k * 1.35 + UP * y, basis, 0.08)
		box("iron", (4.8, 0.8, 0.55), at - o * 0.12 + UP * 5.5, basis, 0.16)
		box("stripe", (3.6, 0.14, 0.03), at - o * 0.42 + UP * 5.4, basis)
		tube("dark", [at + UP * 5.8 - side * 0.8, at - o * 0.3 + UP * 7.0 - side * 0.5, at + UP * 8.0], 0.12, 6)
	# The vault: a round door as thick as a body is tall, wheel, bolts, hinge.
	into("heart_vault")
	v = Vector((0, bottom + M["VAULT_DOOR"][1], c + r))
	lathe("iron", v, -Z, [(6.1, -0.6), (6.1, 0.5), (5.5, 0.75), (5.2, 0.75), (5.2, 0.3)], 56, False)
	lathe("steel", v, -Z, [(5.05, 0), (5.05, 0.55), (4.5, 0.8), (3.2, 0.8), (3.1, 0.55), (1.6, 0.55), (1.5, 0.95), (0, 1.05)], 56, False)
	lathe("ember", v, -Z, [(5.2, 0.34), (5.05, 0.34)], 56, False)
	lathe("copper", v, -Z, [(3.05, 0.5), (3.0, 0.68), (2.75, 0.68), (2.7, 0.5)], 48, False)
	for k in range(12):
		a = math.tau * k / 12
		o = Vector((math.cos(a), math.sin(a), 0))
		basis = turned(y=o, z=Z)
		box("dark", (0.55, 1.5, 0.35), v + o * 4.55 - Z * 0.88, basis, 0.08)
		rod("brass", v + o * 3.6 - Z * 0.9, v + o * 5.4 - Z * 0.9, 0.15, 8)
		bolts("brass", [v + (o * math.cos(0.13) + Vector((-o.y, o.x, 0)) * math.sin(0.13)) * 5.8 - Z * 0.62], -Z, 0.14)
	ring("brass", v - Z * 1.3, Z, 1.15, 0.09, 28, 6)
	for k in range(5):
		a = math.tau * k / 5 + 0.3
		rod("brass", v - Z * 1.15, v + Vector((math.cos(a), math.sin(a), 0)) * 1.15 - Z * 1.3, 0.06, 6)
	for y in (-3.0, 0.0, 3.0):
		box("dark", (1.6, 1.0, 0.7), v + Vector((-5.9, y, -0.35)), None, 0.14)
	# Ice down the wall behind it all.
	round_wall = lambda u, y, off: middle + out(u / r) * (r - off) + UP * y
	for a0, a1, y0, y1, deep, seed in ((0.25, 0.75, 10.5, 32, 1.4, 51), (2.0, 2.6, 10.5, 32, 1.6, 52), (3.7, 4.2, 10.5, 32, 1.5, 53), (5.0, 5.6, 10.5, 30, 1.2, 54)):
		into(quarter((a0 + a1) * 0.5))
		crept(round_wall, a0 * r, a1 * r, y0, y1, deep, 0.7, seed, 1.0, 0.2)
	# Cover.
	into("heart_floor")
	for at, turn in M["HEART_HOUSINGS"]:
		spool((at[0], bottom, c + at[1]), turn, (5.0, 1.6, 2.2))
	for k, at in enumerate(M["HEART_CRATES"]):
		crate((at[0], bottom, c + at[1]), 0.0, 60 + k)


def shell(at: Vector, radius: float) -> None:
	"""The core's skin: plates cut from a ball, shrunk so the light shows in
	the cracks between, a few lost to ice."""
	t = (1 + math.sqrt(5)) / 2
	ico = [Vector(p).normalized() for p in ((-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1))]
	tris = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
			(3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
	small = []
	for a, b, c in tris:
		a, b, c = ico[a], ico[b], ico[c]
		ab, bc, ca = (a + b).normalized(), (b + c).normalized(), (c + a).normalized()
		small += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]
	for tri in small:
		mid = sum(tri, Vector()) / 3
		look = rng.random()
		if look < 0.1:
			continue
		kind = "ice" if look < 0.35 else ("iron" if look < 0.85 else "copper")
		shrink = 0.84 if kind != "ice" else 0.92
		thick = rng.uniform(0.15, 0.4) if kind != "ice" else rng.uniform(0.3, 0.7)
		low = [at + (mid + (p - mid) * shrink).normalized() * (radius - 0.1) for p in tri]
		top = [at + (mid + (p - mid) * shrink * 0.9).normalized() * (radius + thick) for p in tri]
		faces(kind, top, [(0, 1, 2)])
		for k in range(3):
			m = (k + 1) % 3
			faces(kind, [low[k], low[m], top[m], top[k]], [(0, 1, 2, 3)])


# --- Out ------------------------------------------------------------------------------------

def make(level: str, a: dict) -> None:
	global rng
	rng = random.Random(level)
	chunks.clear()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	mats = {kind: bpy.data.materials.new(kind) for kind in KINDS}
	globals()[level]()
	total = 0
	for name, parts in sorted(chunks.items()):
		mesh = bpy.data.meshes.new(name)
		verts, polys, smooth, index = [], [], [], []
		for k, kind in enumerate([k for k in KINDS if k in parts]):
			mesh.materials.append(mats[kind])
			points, out = parts[kind]
			base = len(verts)
			# The game's axes to Blender's.
			verts += [(x, -z, y) for x, y, z in points]
			for poly, soft in out:
				polys.append([base + i for i in poly])
				smooth.append(soft)
				index.append(k)
		mesh.from_pydata(verts, [], polys)
		mesh.polygons.foreach_set("material_index", index)
		mesh.polygons.foreach_set("use_smooth", smooth)
		mesh.update()
		obj = bpy.data.objects.new(name, mesh)
		bpy.context.scene.collection.objects.link(obj)
		obj.select_set(True)
		tris = sum(len(p) - 2 for p in polys)
		total += tris
		print("  %s: %d triangles, %d surfaces" % (name, tris, len(mesh.materials)))
	print("%s: %d triangles" % (level, total))
	if a.get("export"):
		os.makedirs(a["export"], exist_ok=True)
		bpy.ops.export_scene.gltf(filepath=os.path.join(a["export"], "engine_%s.glb" % level), use_selection=True, export_format="GLB",
				export_yup=True, export_normals=True, export_texcoords=False, export_materials="EXPORT")


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	a = {}
	for k, word in enumerate(argv):
		if word.startswith("--"):
			a[word[2:]] = argv[k + 1] if k + 1 < len(argv) and not argv[k + 1].startswith("--") else True
	for level in a["only"].split(",") if a.get("only") else LEVELS:
		make(level, a)
	if a.get("export") and not a.get("only"):
		# What the models were cut to, for `tests/engine_look_tests.gd`.
		with open(os.path.join(a["export"], "cut_to.json"), "w") as out:
			json.dump({name: dict.__getitem__(M, name) for name in sorted(Read.used)}, out, indent="\t")
			out.write("\n")


if __name__ == "__main__":
	main()
