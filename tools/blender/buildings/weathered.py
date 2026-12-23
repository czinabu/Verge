"""The close-up kit for a world's buildings: `bkit`'s flat boxes given depth,
worn edges and a skin that shows its damage. (Ashfront's blocks,
halls, sheds, stacks and the Works' steel are built from it.)

What it adds to a wall:
  - a frame of piers, pilasters and floor beams standing at the building's
    solid face, the walls between them set back `RECESS`;
  - no razor edges: every pier, ledge and sill is lofted in short steps
    whose corners are chipped by a varying amount (`bar`, `corner_pier`),
    and what is broken ends ragged (`ragged`);
  - steel sashes with single panes gone or broken to shards (`sash`);
  - ash drifted and rubble fallen against its foot (`drift`).

What it adds to the surface is painted in the vertices, so it costs no
draw and no texture (`Look.surface`'s "masked"):
  red    how open to the air a point is (its corners and undersides dark,
         streaks run down from its sills)
  green  1 whole, toward 0 its coat is off and the brick under it shows
  blue   1 clean, toward 0 black with soot
"""

import math
import random

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from bkit import UP, Builder, Face, material

## How far the walls stand back from the frame (m).
RECESS = 0.16
## The widest square a wall is cut into, so its masks have points to sit on.
CELL = 0.45


class Weathered(Builder):
	"""A `Builder` that also keeps, for each face, whether its coat is off
	(`raw`) and whether it is rounded (`soft`), and paints the masks when
	it is built."""

	def __init__(self, name: str, seed: int):
		super().__init__(name)
		self.rng = random.Random(seed)
		self.raws: list = []
		self.softs: list = []
		self.raw = 0.0
		self.soft = False
		## Where the coat came off: (point, radius, how much).
		self.scars: list = []
		## Burnt windows: (face, x0, x1, head, reach).
		self.fires: list = []
		## Wet streaks under a sill's ends: (face, x, z, length).
		self.runs: list = []
		## Smoke-black from this height up to that one (a chimney's lip).
		self.smoked = None

	def face(self, pts, mat, facing=None) -> None:
		super().face(pts, mat, facing)
		self.raws.append(self.raw)
		self.softs.append(self.soft)

	def turned_box(self, centre, size, yaw, mat, pitch=0.0, roll=0.0) -> None:
		if mat.startswith("concrete"):
			self.chunk(centre, size, yaw, mat, pitch, roll)
		else:
			super().turned_box(centre, size, yaw, mat, pitch, roll)

	def chunk(self, centre, size, yaw, mat, pitch=0.0, roll=0.0) -> None:
		"""A lump of broken wall: a box with its corners knocked in, and
		one of them off."""
		from mathutils import Euler
		rot = Euler((pitch, roll, yaw), "ZYX").to_matrix()
		c = Vector(centre)
		bm = bmesh.new()
		for sx in (-0.5, 0.5):
			for sy in (-0.5, 0.5):
				for sz in (-0.5, 0.5):
					cuts = 3 if self.rng.random() < 0.4 else 1
					for k in range(cuts):
						p = Vector((sx * size[0], sy * size[1], sz * size[2]))
						if cuts == 3:
							p[k] *= self.rng.uniform(0.1, 0.6)
						for i in range(3):
							p[i] *= self.rng.uniform(0.72, 1.0)
						bm.verts.new(p)
		bmesh.ops.convex_hull(bm, input=bm.verts)
		was = self.raw
		for face in bm.faces:
			self.raw = self.rng.choice((0.0, 0.3, 1.0))
			mid = face.calc_center_median()
			self.face([c + rot @ v.co for v in face.verts], mat, rot @ mid)
		self.raw = was
		bm.free()

	def tube(self, pts: list, r: float, mat: str, sides: int = 4) -> None:
		"""A bar, wire or pipe through `pts`."""
		pts = [Vector(p) for p in pts]
		rings = []
		for i, p in enumerate(pts):
			d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
			u = d.cross(UP if abs(d.z) < 0.9 else Vector((1, 0, 0))).normalized()
			v = d.cross(u)
			rings.append([p + (u * math.cos(math.tau * k / sides) + v * math.sin(math.tau * k / sides)) * r for k in range(sides)])
		for i in range(len(rings) - 1):
			mid = (pts[i] + pts[i + 1]) * 0.5
			for k in range(sides):
				n = (k + 1) % sides
				quad = [rings[i][k], rings[i][n], rings[i + 1][n], rings[i + 1][k]]
				self.face(quad, mat, sum(quad, Vector()) / 4.0 - mid)

	def build(self) -> bpy.types.Object:
		mesh = bpy.data.meshes.new(self.name)
		mesh.from_pydata([tuple(v) for v in self.verts], [], self.faces)
		for n in self.names:
			mesh.materials.append(material(n))
		mesh.polygons.foreach_set("material_index", self.mats)
		mesh.polygons.foreach_set("use_smooth", self.softs)
		raw = mesh.attributes.new("raw", "FLOAT", "FACE")
		raw.data.foreach_set("value", self.raws)
		bm = bmesh.new()
		bm.from_mesh(mesh)
		bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
		bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=0.0005)
		self._paint(bm)
		bm.to_mesh(mesh)
		bm.free()
		mesh.color_attributes.active_color = mesh.color_attributes["mask"]
		mesh.attributes.remove(mesh.attributes["raw"])
		obj = bpy.data.objects.new(self.name, mesh)
		bpy.context.scene.collection.objects.link(obj)
		for n, (at, kind) in enumerate(self.lights):
			mark = bpy.data.objects.new("light_%s_%d" % (kind, n), None)
			mark.location = tuple(at)
			mark.parent = obj
			bpy.context.scene.collection.objects.link(mark)
		return obj

	def _paint(self, bm) -> None:
		bm.faces.ensure_lookup_table()
		tree = BVHTree.FromBMesh(bm)
		raw = bm.faces.layers.float["raw"]
		mask = bm.loops.layers.float_color.new("mask")
		painted = {i for i, n in enumerate(self.names) if n in ("concrete", "concrete_dark", "metal")}
		# The rays a point looks along, spread over the half sphere.
		rays = []
		for i in range(14):
			z = 1.0 - (i + 0.5) / 14.0
			a = i * 2.39996
			s = math.sqrt(1.0 - z * z)
			rays.append((s * math.cos(a), s * math.sin(a), z))
		seen = {}
		for face in bm.faces:
			if face.material_index not in painted:
				for loop in face.loops:
					loop[mask] = (1.0, 1.0, 1.0, 1.0)
				continue
			mid = face.calc_center_median()
			for loop in face.loops:
				n = loop.vert.normal if face.smooth else face.normal
				co = loop.vert.co
				key = (loop.vert.index, round(n.x, 1), round(n.y, 1), round(n.z, 1))
				if key not in seen:
					u = n.orthogonal().normalized()
					v = n.cross(u)
					# Off the very corner, so a wall does not shade itself.
					at = co + (mid - co) * 0.08 + n * 0.012
					dark = 0.0
					for (x, y, z) in rays:
						hit = tree.ray_cast(at, u * x + v * y + n * z, 1.4)
						if hit[0] is not None:
							dark += 1.0 - hit[3] / 1.4
					seen[key] = 1.0 - dark / len(rays)
				open_air = seen[key]
				loop[mask] = (open_air * self._streak(co, n), 1.0 - max(face[raw], self._bare(co)), 1.0 - self._soot(co, n), 1.0)

	def _bare(self, p) -> float:
		most = 0.0
		for (at, r, much) in self.scars:
			d = (p - at).length / r
			if d < 1.0:
				most = max(most, much * (1.0 - d * d))
		return most

	def _soot(self, p, n) -> float:
		most = 0.0
		if self.smoked:
			(z0, z1) = self.smoked
			most = max(0.0, min(1.0, (p.z - z0) / (z1 - z0)))
		for (f, x0, x1, z, reach) in self.fires:
			rel = p - f.origin
			# On this side of the wall only: a shed has an inside.
			if not -0.4 < rel.dot(f.normal) < 0.7:
				continue
			up = p.z - z
			if not -0.9 < up < reach:
				continue
			x = rel.dot(f.along)
			off = max(x0 - x, x - x1, 0.0) / (0.35 + max(up, 0.0) * 0.25)
			most = max(most, (1.0 - max(up, 0.0) / reach) * max(0.0, 1.0 - off) * (1.0 if up > 0.0 else 0.6))
		return min(most * 1.3, 1.0)

	def _streak(self, p, n) -> float:
		least = 1.0
		for (f, x, z, length) in self.runs:
			rel = p - f.origin
			if abs(rel.dot(f.normal)) > 0.4 or not 0.0 < z - p.z < length:
				continue
			off = abs(rel.dot(f.along) - x) / 0.4
			if off < 1.0:
				least = min(least, 1.0 - 0.45 * (1.0 - off) * (1.0 - (z - p.z) / length))
		return least


# ------------------------------------------------------------------ edges

def _chips(rng, count: int, chip: float, bites: float, most: float) -> list:
	"""How far a corner is knocked in at each of `count` steps along it: a
	little everywhere, `most` at the bites, eased out to either side."""
	out = [chip * rng.uniform(0.4, 1.4) for _i in range(count)]
	i = 0
	while i < count:
		if rng.random() < bites:
			big = most * rng.uniform(0.35, 1.0)
			out[i] = big
			if i + 1 < count and rng.random() < 0.6:
				out[i + 1] = big * rng.uniform(0.4, 1.1)
			i += 2
		i += 1
	return out


def _steps(rng, a: float, b: float, step: float) -> list:
	n = max(1, round((b - a) / step))
	out = [a + (b - a) * i / n for i in range(n + 1)]
	for i in range(1, n):
		out[i] += (b - a) / n * rng.uniform(-0.3, 0.3)
	return out


def _worn(rng, a: float, b: float, step: float, chip: float, bites: float, most: float) -> tuple:
	"""Steps along a bar from `a` to `b` and how far its two corners are
	knocked in at each: worn a little all along, with a short sharp bite
	now and then (`bites` the chance a step, a side)."""
	ss, low, high = [], [], []

	def add(s, lo, hi):
		ss.append(s)
		low.append(lo)
		high.append(hi)

	def little():
		return chip * rng.uniform(0.3, 1.5)

	marks = _steps(rng, a, b, step)
	for i, s in enumerate(marks):
		add(s, little(), little())
		if i == len(marks) - 1:
			break
		room = marks[i + 1] - s
		at_low, at_high = rng.random() < bites, rng.random() < bites
		if room < 0.2 or not (at_low or at_high):
			continue
		wide = min(room * 0.7, rng.uniform(0.12, 0.38))
		start = s + rng.uniform(0.1, 0.9) * (room - wide)
		big = most * rng.uniform(0.4, 1.0)
		add(start, little(), little())
		for t in (rng.uniform(0.15, 0.35), rng.uniform(0.6, 0.85)):
			much = big * rng.uniform(0.6, 1.0)
			add(start + wide * t, much if at_low else little(), much if at_high else little())
		add(start + wide, little(), little())
	return ss, low, high


def _left(a: float, b: float, lo: float, hi: float) -> list:
	"""What is left of the run a to b with lo to hi taken out."""
	return [(p, q) for (p, q) in ((a, min(b, lo)), (max(a, hi), b)) if q - p > 0.05]


def bar(b: Weathered, f: Face, x0, z0, x1, z1, out0, out1, mat="concrete", chip=0.025, bites=0.08, most=0.14, step=1.1,
		cut=None, raw=True) -> None:
	"""A pier, beam, ledge or sill standing out of face `f` from `out0` to
	`out1`, lofted along its longer side with its two front corners
	chipped. `cut` is the part of the face a shell took."""
	upright = z1 - z0 > x1 - x0
	a, z = (z0, z1) if upright else (x0, x1)
	if cut and x0 < cut[2] and x1 > cut[0] and z0 < cut[3] and z1 > cut[1]:
		for (p, q) in _left(a, z, cut[1] if upright else cut[0], cut[3] if upright else cut[2]):
			r = (x0, p, x1, q) if upright else (p, z0, q, z1)
			bar(b, f, *r, out0, out1, mat, chip, bites, most, step, None, raw)
		return
	lo, hi = (x0, x1) if upright else (z0, z1)
	deep = out1 - out0
	most = min(most, (hi - lo) * 0.42, deep * 0.9)
	chip = min(chip, (hi - lo) * 0.2, deep * 0.4)

	def at(s, u, o):
		return f.at(u, s, o) if upright else f.at(s, u, o)

	ss, low, high = _worn(b.rng, a, z, step, chip, bites, most)
	side = f.along if upright else UP
	was = b.raw
	prof = []
	for i, s in enumerate(ss):
		dl, dh = low[i] * b.rng.uniform(0.6, 1.2), high[i] * b.rng.uniform(0.6, 1.2)
		dl, dh = min(dl, deep), min(dh, deep)
		prof.append([at(s, lo, out0), at(s, lo, out1 - dl), at(s, lo + low[i], out1), at(s, hi - high[i], out1),
				at(s, hi, out1 - dh), at(s, hi, out0)])
	faces = (-side, f.normal - side, f.normal, f.normal + side, side)
	for i in range(len(ss) - 1):
		for k in range(5):
			b.raw = was
			if raw and k == 1:
				b.raw = max(was, min(1.0, max(low[i], low[i + 1]) * 9.0))
			elif raw and k == 3:
				b.raw = max(was, min(1.0, max(high[i], high[i + 1]) * 9.0))
			_twisted(b, prof[i][k], prof[i][k + 1], prof[i + 1][k + 1], prof[i + 1][k], mat, faces[k])
	b.raw = was
	end = UP if upright else f.along
	b.face(prof[0], mat, -end)
	b.face(prof[-1], mat, end)


def _twisted(b, p, q, r, s, mat, facing) -> None:
	"""A quad that may not be flat: two triangles where it is not."""
	n = (q - p).cross(r - p)
	if n.length > 1e-9 and abs((s - p).dot(n.normalized())) < 0.002:
		b.face([p, q, r, s], mat, facing)
		return
	for tri in ((p, q, r), (p, r, s)):
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).length > 1e-7:
			b.face(list(tri), mat, facing)


def corner_pier(b: Weathered, corner, into_a, into_b, width, back, z0, z1, mat="concrete") -> None:
	"""The pier at a building's corner: `corner` its outer edge, `into_a`
	and `into_b` along the two walls, `width` its width on each. Its edge
	is chipped all the way up, with bigger pieces gone low down."""
	corner = Vector(corner)
	rng = b.rng
	zs = _steps(rng, z0, z1, 0.32)
	edge = _chips(rng, len(zs), 0.045, 0.16, 0.36)
	la = _chips(rng, len(zs), 0.02, 0.05, 0.1)
	lb = _chips(rng, len(zs), 0.02, 0.05, 0.1)
	prof = []
	for i, z in enumerate(zs):
		c = corner + UP * z
		ea, eb = edge[i] * rng.uniform(0.6, 1.3), edge[i] * rng.uniform(0.6, 1.3)
		# A big bite is hollow, not a flat slice.
		deep = min(edge[i], 0.3) * rng.uniform(0.45, 0.75)
		prof.append([c + into_a * width + into_b * back, c + into_a * width + into_b * la[i], c + into_a * (width - la[i]),
				c + into_a * ea, c + (into_a + into_b) * deep, c + into_b * eb,
				c + into_b * (width - lb[i]), c + into_b * width + into_a * lb[i], c + into_b * width + into_a * back])
	na, nb = -into_b, -into_a
	facing = (into_a, into_a + na, na, na + nb * 0.6, nb + na * 0.6, nb, into_b + nb, into_b)
	for i in range(len(zs) - 1):
		bite = min(1.0, max(edge[i], edge[i + 1]) * 6.0)
		for k in range(8):
			b.raw = bite if k in (3, 4) else 0.0
			_twisted(b, prof[i][k], prof[i][k + 1], prof[i + 1][k + 1], prof[i + 1][k], mat, facing[k])
	b.raw = 1.0
	top = corner + (into_a + into_b) * width * 0.4 + UP * z1
	for k in range(8):
		b.face([top, prof[-1][k], prof[-1][k + 1]], mat, UP)
	b.raw = 0.0


def ragged(b: Weathered, place, ss: list, tops: list, thick: float, mat="concrete", facing=None, up=None) -> None:
	"""A broken wall's end: `place(s, t, k)` a point `s` along it, `t` out of
	the break and `k` through its thickness; `tops` how far it still
	stands at each of `ss`."""
	mids = [t + b.rng.uniform(-0.05, 0.08) if t > 0.06 else t for t in tops]
	for i in range(len(ss) - 1):
		for (k, sign) in ((0.0, 1.0), (thick, -1.0)):
			b.raw = 0.35
			_twisted(b, place(ss[i], 0, k), place(ss[i + 1], 0, k), place(ss[i + 1], tops[i + 1], k), place(ss[i], tops[i], k),
					mat, facing * sign)
		b.raw = 1.0
		half = thick * 0.5
		_twisted(b, place(ss[i], tops[i], 0), place(ss[i + 1], tops[i + 1], 0), place(ss[i + 1], mids[i + 1], half),
				place(ss[i], mids[i], half), mat, up)
		_twisted(b, place(ss[i], mids[i], half), place(ss[i + 1], mids[i + 1], half), place(ss[i + 1], tops[i + 1], thick),
				place(ss[i], tops[i], thick), mat, up)
	along = place(ss[-1], 0, 0) - place(ss[0], 0, 0)
	for (i, sign) in ((0, -1.0), (len(ss) - 1, 1.0)):
		if tops[i] > 0.02:
			b.face([place(ss[i], 0, 0), place(ss[i], tops[i], 0), place(ss[i], tops[i], thick), place(ss[i], 0, thick)], mat, along * sign)
	b.raw = 0.0


def rebar(b: Weathered, at, out, length: float) -> None:
	"""A steel rod left sticking out of a break, bent."""
	at = Vector(at)
	out = Vector(out).normalized()
	bend = Vector((b.rng.uniform(-1, 1), b.rng.uniform(-1, 1), b.rng.uniform(-0.9, 0.3)))
	b.tube([at - out * 0.05, at + out * length * 0.5, at + out * length * 0.85 + bend * length * 0.25,
			at + out * length + bend * length * 0.55], 0.012, "metal", 3)


# ------------------------------------------------------------------ walls

def wall(b: Weathered, f: Face, holes: list, x0, x1, z0, z1, out: float, mat="concrete") -> None:
	"""A flat wall with rectangular holes, cut small enough to be painted."""
	xs = {x0, x1}
	zs = {z0, z1}
	for h in holes:
		xs.update(x for x in (h[0], h[2]) if x0 < x < x1)
		zs.update(z for z in (h[1], h[3]) if z0 < z < z1)
	xs = _fine(sorted(xs))
	zs = _fine(sorted(zs))
	for i in range(len(xs) - 1):
		for k in range(len(zs) - 1):
			cx, cz = (xs[i] + xs[i + 1]) * 0.5, (zs[k] + zs[k + 1]) * 0.5
			if not any(h[0] < cx < h[2] and h[1] < cz < h[3] for h in holes):
				f.quad(b, xs[i], zs[k], xs[i + 1], zs[k + 1], out, mat)


def _fine(vals: list) -> list:
	out = [vals[0]]
	for v in vals[1:]:
		n = max(1, math.ceil((v - out[-1]) / CELL - 0.2))
		a = out[-1]
		out.extend(a + (v - a) * i / n for i in range(1, n + 1))
	return out


def reveal(b: Weathered, f: Face, x0, z0, x1, z1, out0, out1, mat) -> None:
	for (xa, za, xb, zb, n) in ((x0, z0, x1, z0, UP), (x0, z1, x1, z1, -UP), (x0, z0, x0, z1, f.along), (x1, z0, x1, z1, -f.along)):
		b.face([f.at(xa, za, out0), f.at(xb, zb, out0), f.at(xb, zb, out1), f.at(xa, za, out1)], mat, n)


def sash(b: Weathered, f: Face, x0, z0, x1, z1, lit=0.06, blown=0.2, bricked=0.06, boarded=0.1, embers=0.2, pane=0.45, deep=0.8) -> tuple:
	"""A steel factory window: a deep reveal, a frame of small panes, some
	of them gone or broken. Or it is burnt out to a dark room, boarded up
	or bricked up. The dark behind it goes `deep` further in. Returns the
	hole for `wall`."""
	rng = b.rng
	face = -RECESS
	depth = face - 0.24
	roll = rng.random()
	if roll < bricked:
		reveal(b, f, x0, z0, x1, z1, face, face - 0.09, "concrete")
		b.raw = 1.0
		f.quad(b, x0, z0, x1, z1, face - 0.09, "concrete")
		b.raw = 0.0
		_sill(b, f, x0, x1, z0)
		return (x0, z0, x1, z1)
	roll = rng.random()
	is_lit = roll < lit
	out = not is_lit and roll < lit + blown
	reveal(b, f, x0, z0, x1, z1, face, depth, "concrete")
	fr, fd = 0.055, 0.07
	for (xa, za, xb, zb) in ((x0, z0, x0 + fr, z1), (x1 - fr, z0, x1, z1), (x0 + fr, z0, x1 - fr, z0 + fr), (x0 + fr, z1 - fr, x1 - fr, z1)):
		f.slab(b, xa, za, xb, zb, depth, depth + fd, "metal")
	nx = max(2, round((x1 - x0) / pane))
	nz = max(2, round((z1 - z0) / (pane + 0.05)))
	dx, dz = (x1 - x0) / nx, (z1 - z0) / nz
	if is_lit:
		f.quad(b, x0, z0, x1, z1, depth + 0.005, "glass_lit")
	else:
		ember = out and rng.random() < embers
		reveal(b, f, x0, z0, x1, z1, depth, depth - deep, "interior")
		f.quad(b, x0, z0, x1, z1, depth - deep, "interior")
		if ember:
			# What still burns in there, low down along the back of the room.
			n = 7
			tops = [z0 + (z1 - z0) * rng.uniform(0.08, 0.42) for _i in range(n + 1)]
			for i in range(n):
				xa, xb = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
				o = depth - deep + 0.02
				b.face([f.at(xa, z0, o), f.at(xb, z0, o), f.at(xb, tops[i + 1], o), f.at(xa, tops[i], o)], "ember", f.normal)
	# A burnt-out one has lost whole bars, the rest only panes.
	mullions = [i for i in range(1, nx) if not out or rng.random() < 0.45]
	rails = [k for k in range(1, nz) if not out or rng.random() < 0.35]
	for i in mullions:
		x = x0 + dx * i
		top = z1 if not out or rng.random() < 0.6 else z0 + (z1 - z0) * rng.uniform(0.3, 0.8)
		f.slab(b, x - 0.016, z0 + fr, x + 0.016, top - 0.01, depth, depth + 0.05, "metal")
	for k in rails:
		f.slab(b, x0 + fr, z0 + dz * k - 0.016, x1 - fr, z0 + dz * k + 0.016, depth, depth + 0.045, "metal")
	if not is_lit:
		gone = 0.93 if out else rng.choice((0.08, 0.2, 0.45))
		for i in range(nx):
			for k in range(nz):
				px0, pz0, px1, pz1 = x0 + dx * i, z0 + dz * k, x0 + dx * (i + 1), z0 + dz * (k + 1)
				if rng.random() >= gone:
					f.quad(b, px0, pz0, px1, pz1, depth + 0.012, "glass")
				elif not out and rng.random() < 0.7:
					_shards(b, f, px0, pz0, px1, pz1, depth + 0.012)
	if out:
		if rng.random() < 0.45:
			b.fires.append((f, x0, x1, z1, rng.uniform(1.0, 2.0)))
		b.scars.append((f.at((x0 + x1) * 0.5, z1, face), rng.uniform(0.7, 1.2), 0.7))
	elif not is_lit and rng.random() < boarded:
		# Sheet and planks nailed over it, not quite straight.
		z = z0 + 0.05
		while z < z1 - 0.15:
			if rng.random() < 0.8:
				mid = f.at((x0 + x1) * 0.5 + rng.uniform(-0.05, 0.05), z + 0.1, face + 0.03)
				tilt = rng.uniform(-0.09, 0.09)
				d = (f.along + UP * tilt).normalized() * (x1 - x0) * 0.56
				u = Vector((0, 0, rng.uniform(0.08, 0.13)))
				o = f.normal * rng.uniform(0.02, 0.05)
				b.face([mid - d - u + o, mid + d - u + o, mid + d + u + o, mid - d + u + o], "metal", f.normal)
				b.face([mid - d + u, mid + d + u, mid + d + u + o, mid - d + u + o], "metal", UP)
				b.face([mid - d - u, mid + d - u, mid + d - u + o, mid - d - u + o], "metal", -UP)
			z += rng.uniform(0.24, 0.34)
	_sill(b, f, x0, x1, z0)
	return (x0, z0, x1, z1)


def _sill(b, f, x0, x1, z) -> None:
	bar(b, f, x0 - 0.1, z - 0.12, x1 + 0.1, z, -RECESS, 0.05, "concrete_dark", chip=0.015, bites=0.12, most=0.07, step=1.2)
	for x in (x0 - 0.06, x1 + 0.06):
		if b.rng.random() < 0.7:
			b.runs.append((f, x, z - 0.1, b.rng.uniform(0.7, 1.8)))


def _shards(b, f, x0, z0, x1, z1, out) -> None:
	corners = [(x0, z0, 1, 1), (x1, z0, -1, 1), (x1, z1, -1, -1), (x0, z1, 1, -1)]
	b.rng.shuffle(corners)
	for (x, z, sx, sz) in corners[:b.rng.randint(1, 3)]:
		b.face([f.at(x, z, out), f.at(x + sx * (x1 - x0) * b.rng.uniform(0.25, 0.9), z, out),
				f.at(x, z + sz * (z1 - z0) * b.rng.uniform(0.25, 0.9), out)], "glass", f.normal)


def shell_hole(b: Weathered, f: Face, cx, cz, r) -> tuple:
	"""Where a shell hit: the coat blown off round a rough bowl of broken
	brick. Looks only; the wall behind it stays solid."""
	rng = b.rng
	n = 16
	out = -RECESS
	rings = [[], [], [], []]
	wide = [rng.uniform(0.62, 0.95) for _i in range(n)]
	for i in range(n):
		a = math.tau * i / n
		dx, dz = math.cos(a), math.sin(a)
		k = r / max(abs(dx), abs(dz))
		w = r * wide[i]
		rings[0].append(f.at(cx + dx * k, cz + dz * k, out))
		rings[1].append(f.at(cx + dx * w, cz + dz * w, out))
		rings[2].append(f.at(cx + dx * w * rng.uniform(0.72, 0.9), cz + dz * w * rng.uniform(0.72, 0.9), out - rng.uniform(0.08, 0.16)))
		rings[3].append(f.at(cx + dx * w * 0.45, cz + dz * w * 0.45, out - rng.uniform(0.26, 0.36)))
	for i in range(n):
		t = (i + 1) % n
		for k in range(3):
			b.raw = 0.75 if k == 0 else 1.0
			_twisted(b, rings[k][i], rings[k][t], rings[k + 1][t], rings[k + 1][i], "concrete", f.normal)
		b.face([f.at(cx, cz, out - 0.38), rings[3][i], rings[3][t]], "concrete", f.normal)
	b.raw = 0.0
	b.scars.append((f.at(cx, cz, out), r * 2.4, 1.0))
	for _i in range(rng.randint(1, 3)):
		a = rng.uniform(0, math.tau)
		rebar(b, f.at(cx + math.cos(a) * r * 0.6, cz + math.sin(a) * r * 0.6, out - 0.15), f.normal - f.along * math.cos(a) - UP * math.sin(a), 0.45)
	return (cx - r, cz - r, cx + r, cz + r)


def drift(b: Weathered, hw: float, hd: float, plinth: float, gaps: list, open_side=None) -> None:
	"""Ash drifted against the building's foot all the way round, uneven,
	with what fell off the walls lying in it. `gaps` are (point, radius)
	kept low: a doorway. None lies along `open_side`, a shed's open front."""
	rng = b.rng
	loop = []
	for (cx, cy, a0) in ((hw, -hd, -90), (hw, hd, 0), (-hw, hd, 90), (-hw, -hd, 180)):
		c = Vector((cx, cy, 0))
		for a in (0, 30, 60, 90):
			r = math.radians(a0 + a)
			loop.append((c, Vector((math.cos(r), math.sin(r), 0))))
		n = loop[-1][1]
		t = Vector((-n.y, n.x, 0))
		length = (hw if abs(t.x) > 0.5 else hd) * 2.0
		k = 0.45
		while k < length - 0.3:
			loop.append((c + t * k, n))
			k += 0.45
	phase = [rng.uniform(0, math.tau) for _i in range(4)]
	rows = []
	run = 0.0
	total = 4.0 * (hw + hd)
	for i, (p, n) in enumerate(loop):
		if i:
			run += (p - loop[i - 1][0]).length
		t = math.tau * run / total
		wave = 0.5 + 0.22 * math.sin(3 * t + phase[0]) + 0.17 * math.sin(7 * t + phase[1]) + 0.13 * math.sin(13 * t + phase[2])
		wave = max(0.06, min(1.0, wave + rng.uniform(-0.06, 0.06)))
		for (at, r) in gaps:
			d = (p + n * 0.3 - at).length / r
			if d < 1.0:
				wave = min(wave, max(0.04, d * d * wave))
		reach = 0.28 + 0.4 * wave
		high = 0.16 + 0.6 * wave
		inner = p + n * (plinth - 0.03)
		# Out at its toe it goes under the ground, which is not quite flat.
		rows.append([inner + UP * high, inner + n * reach * 0.3 + UP * high * 0.66, inner + n * reach * 0.62 + UP * high * 0.27,
				inner + n * reach * 0.9 + UP * 0.08, inner + n * reach + UP * -0.4])
	b.soft = True
	for i in range(len(rows)):
		j = (i + 1) % len(rows)
		if open_side is not None and (loop[i][1].dot(open_side) > 0.9 or loop[j][1].dot(open_side) > 0.9):
			continue
		for k in range(4):
			_twisted(b, rows[i][k], rows[j][k], rows[j][k + 1], rows[i][k + 1], "concrete_dark", loop[i][1] + UP)
	b.soft = False
	for _i in range(int(total * 1.1)):
		(p, n) = rng.choice(loop)
		if any((p - at).length < r * 0.6 for (at, r) in gaps) or (open_side is not None and n.dot(open_side) > 0.1):
			continue
		s = rng.uniform(0.08, 0.2) if rng.random() < 0.75 else rng.uniform(0.25, 0.42)
		# Its far corner stays within the drift: the game's fit check allows 0.75.
		out = min(plinth + rng.uniform(0.08, 0.6 - s * 0.5), 0.7 - s)
		at = p + n * out + UP * rng.uniform(0.08, 0.28)
		b.chunk(at, (s * rng.uniform(0.9, 1.5), s, s * rng.uniform(0.5, 0.9)), rng.uniform(0, math.tau), rng.choice(("concrete", "concrete", "concrete_dark")),
				rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5))


def downpipe(b: Weathered, f: Face, x, z0, z1, r=0.065, broken=False) -> None:
	"""A round drainpipe with its hopper and brackets, or with a length of
	it gone."""
	out = 0.03 + r + 0.04
	runs = [(z0, z1)]
	if broken:
		gap = z0 + (z1 - z0) * b.rng.uniform(0.3, 0.6)
		runs = [(z0, gap), (gap + b.rng.uniform(1.2, 2.2), z1)]
	for (a, z) in runs:
		b.soft = True
		b.tube([f.at(x, a, out), f.at(x, z, out)], r, "metal", 8)
		b.soft = False
		k = a + 0.5
		while k < z - 0.2:
			f.slab(b, x - r - 0.03, k, x + r + 0.03, k + 0.06, 0.0, out + r + 0.015, "metal")
			k += 1.9
	f.slab(b, x - 0.16, z1 - 0.05, x + 0.16, z1 + 0.22, 0.0, 0.26, "metal")


def opening(b: Weathered, f: Face, x0, z0, x1, z1, deep, back: str) -> tuple:
	"""A doorway through the set-back wall, `deep` in from the building's
	face. Returns the hole for `wall`."""
	reveal(b, f, x0, z0, x1, z1, -RECESS, -deep, "concrete")
	f.quad(b, x0, z0, x1, z1, -deep, back)
	return (x0, z0, x1, z1)


def parapet(b: Weathered, f: Face, h: float, cut=None, inset: float = 0.0, full: float = 0.55, thick: float = 0.28, down_share: float = 0.5,
		loose: bool = True) -> None:
	"""The low wall round a roof at `h`: whole lengths under a coping, and
	lengths shot down to a broken edge with its rods showing."""
	rng = b.rng
	spans = [(inset, f.width - inset)]
	if cut:
		spans = _left(inset, f.width - inset, cut[0], cut[2])
	for (a, z) in spans:
		x = a
		down = rng.random() < down_share
		while x < z - 0.05:
			end = min(z, x + rng.uniform(1.0, 2.6))
			if z - end < 0.6:
				end = z
			if down:
				ss = _steps(rng, x, end, 0.24)
				tops = [full * rng.uniform(0.85, 1.0)]
				for _i in ss[1:]:
					tops.append(max(0.04, min(full, tops[-1] + full * rng.uniform(-0.55, 0.4))))
				ragged(b, lambda s, t, k: f.at(s, h + t, 0.02 - k), ss, tops, thick, facing=f.normal, up=UP)
				if loose:
					for _i in range(rng.randint(1, 3)):
						i = rng.randrange(len(ss))
						rebar(b, f.at(ss[i], h + tops[i], -thick * 0.5), UP + f.normal * rng.uniform(-0.3, 0.5), rng.uniform(0.3, 0.8))
					for _i in range(rng.randint(2, 5)):
						s = rng.uniform(0.12, 0.45)
						spot = f.at(rng.uniform(x, end), h + s * 0.25, -rng.uniform(0.5, 1.6))
						if not b.in_void(spot, 0.5):
							b.chunk(spot, (s * 1.3, s, s * 0.7), rng.uniform(0, math.tau), "concrete", rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4))
			else:
				wall(b, f, [], x, end, h, h + full, 0.02)
				b.face([f.at(x, h, 0.02 - thick), f.at(end, h, 0.02 - thick), f.at(end, h + full, 0.02 - thick), f.at(x, h + full, 0.02 - thick)], "concrete", -f.normal)
				bar(b, f, x, h + full, end, h + full + 0.1, -thick - 0.04, 0.08, "concrete_dark", chip=0.02, bites=0.2, most=0.1, step=0.5)
			x = end
			down = not down if rng.random() < 0.8 else down


def shed_coat(b: Weathered, f: Face, h: float, share: float = 14.0) -> None:
	"""Marks where the coat has come away from a wall `h` high: low down
	most, and here and there, a patch every `share` square metres."""
	for _i in range(int(f.width * h / share)):
		z = b.rng.uniform(0.2, 2.0) if b.rng.random() < 0.45 else b.rng.uniform(1.0, h)
		b.scars.append((f.at(b.rng.uniform(0.0, f.width), z, 0.0), b.rng.uniform(0.6, 1.7), b.rng.uniform(0.6, 1.0)))


def shell_holes(b: Weathered, f: Face, holes: list, count: int, edge: float, z0: float, z1: float) -> None:
	"""Up to `count` of them, clear of the wall's `holes`, which they join."""
	for _i in range(count):
		for _try in range(12):
			r = b.rng.uniform(0.32, 0.55)
			if f.width < (edge + r) * 2.0 or z1 - z0 < r * 2.0:
				return
			x, z = b.rng.uniform(edge + r, f.width - edge - r), b.rng.uniform(z0 + r, z1 - r)
			if not any(x - r < o[2] + 0.12 and x + r > o[0] - 0.12 and z - r < o[3] + 0.12 and z + r > o[1] - 0.12 for o in holes):
				holes.append(shell_hole(b, f, x, z, r))
				break


def pipe_run(b: Weathered, f: Face, x0, x1, z, r=0.11) -> None:
	"""A round pipe along a wall on brackets, with a collar at each joint."""
	out = r + 0.12
	b.soft = True
	b.tube([f.at(x0, z, out), f.at(x1, z, out)], r, "metal", 8)
	b.soft = False
	x = x0 + 0.4
	k = 0
	while x < x1 - 0.1:
		if k % 2:
			b.tube([f.at(x - 0.06, z, out), f.at(x + 0.06, z, out)], r + 0.035, "metal", 8)
		f.slab(b, x - 0.03, z - r - 0.05, x + 0.03, z + r + 0.05, -RECESS, out, "metal")
		x += 1.6
		k += 1


def plated(b: Weathered, lo, hi, axis: int, bay: float = 1.6) -> None:
	"""A built-up steel girder or leg filling the box `lo` to `hi`, long
	along `axis`: its webs set in between angle-iron edges, a stiffener
	every `bay`, a splice plate with its bolts now and then."""
	lo, hi = Vector(lo), Vector(hi)
	others = [i for i in range(3) if i != axis]
	size = hi - lo
	thin = min(size[others[0]], size[others[1]])
	inset, edge = thin * 0.09, thin * 0.2
	core_lo, core_hi = lo.copy(), hi.copy()
	for i in others:
		core_lo[i] += inset
		core_hi[i] -= inset
	b.box(tuple(core_lo), tuple(core_hi), "metal")
	for a in (0, 1):
		for c in (0, 1):
			p, q = lo.copy(), hi.copy()
			for (i, side) in ((others[0], a), (others[1], c)):
				if side:
					p[i] = hi[i] - edge
				else:
					q[i] = lo[i] + edge
			b.box(tuple(p), tuple(q), "metal")
	n = max(1, round(size[axis] / bay))
	for k in range(n + 1):
		at = lo[axis] + size[axis] * k / n
		splice = k % 3 == 1
		wide = 0.24 if splice else 0.035
		p, q = lo.copy(), hi.copy()
		p[axis] = max(lo[axis], at - wide)
		q[axis] = min(hi[axis], at + wide)
		if splice:
			for i in others:
				p[i] -= 0.02
				q[i] += 0.02
		b.box(tuple(p), tuple(q), "metal")
		if splice and 0 < k < n:
			for i in others:
				j = others[1] if i == others[0] else others[0]
				for (side, x) in ((-1.0, p[i]), (1.0, q[i])):
					for u in (0.12, 0.5, 0.88):
						for v in (-0.15, 0.15):
							c = Vector((0, 0, 0))
							c[i], c[j], c[axis] = x + side * 0.012, p[j] + (q[j] - p[j]) * u, at + v
							bolt = Vector((0.022, 0.022, 0.022))
							b.box(tuple(c - bolt), tuple(c + bolt), "metal")
