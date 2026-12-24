"""Verge's building kit: the parts a world's buildings are modelled from in
Blender, built from code like the guns (`tools/blender/gunkit.py`).

A building is modelled round its footprint's middle, standing on z = 0 (the
ground its collision box stands on in the game), +Z up, in metres at the
size it is in the game. The game keeps its plain collision box: the model
is the look only, and stays inside that box but for thin trims (ledges,
coping, sills, columns) a few centimetres proud of it.

No UVs: every surface is drawn by the game's world-space triplanar shader
(`Look.surface`), picked by the material's name (`MATERIALS`), so the model
only names what each face is made of.

Faces are flat-shaded quads built straight into one mesh (`Builder`), no
modifiers or booleans, so a building is a few thousand triangles and builds
in well under a second. Godot makes its levels of detail on import.
"""

import math
import random

import bpy
from mathutils import Vector

## The material names the game reads (`Look.building_materials`), with a
## colour so a render here reads like the game.
##   concrete       the walls
##   concrete_dark  roofs, plinths and recess reveals: the same concrete darker
##   metal          steel: columns, frames, shutters, railings, vents
##   glass          dark glazing
##   glass_lit      a window still lit behind its glass
##   interior       the dark inside of a blown-out window
##   trim           the world's accent band (teal on Ashfront)
##   hazard         black-and-yellow striped steel
##   glow           a furnace's or a lamp's glowing face
##   soot           fire's black streak up a wall from a burnt-out window
##   rust           steel gone to rust: a wreck's patches
##   ember          a fire still burning in the dark of a gutted room
##   banner         cloth hung on a wall (a clan's banner), in the world's colour
##   screen         a big screen's lit face
MATERIALS = {
	"concrete": ((0.42, 0.38, 0.35), 0.0, 0.9, 0.0),
	"concrete_dark": ((0.2, 0.18, 0.17), 0.0, 0.95, 0.0),
	"metal": ((0.22, 0.21, 0.2), 0.8, 0.5, 0.0),
	"glass": ((0.03, 0.035, 0.04), 0.2, 0.12, 0.0),
	"glass_lit": ((1.0, 0.62, 0.3), 0.0, 0.5, 3.0),
	"interior": ((0.012, 0.01, 0.01), 0.0, 1.0, 0.0),
	"trim": ((0.2, 0.75, 0.72), 0.2, 0.4, 0.6),
	"hazard": ((0.75, 0.55, 0.08), 0.4, 0.5, 0.0),
	"glow": ((1.0, 0.45, 0.12), 0.0, 0.5, 6.0),
	"soot": ((0.025, 0.02, 0.018), 0.0, 1.0, 0.0),
	"rust": ((0.35, 0.16, 0.08), 0.5, 0.8, 0.0),
	"ember": ((0.5, 0.12, 0.03), 0.0, 1.0, 1.5),
	"banner": ((0.35, 0.12, 0.45), 0.0, 0.9, 0.2),
	"screen": ((0.9, 0.25, 0.2), 0.0, 0.3, 2.0),
}

UP = Vector((0, 0, 1))


def material(name: str) -> bpy.types.Material:
	mat = bpy.data.materials.get(name)
	if mat is not None:
		return mat
	color, metal, rough, emit = MATERIALS[name]
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	bsdf = mat.node_tree.nodes["Principled BSDF"]
	bsdf.inputs["Base Color"].default_value = (*color, 1.0)
	bsdf.inputs["Metallic"].default_value = metal
	bsdf.inputs["Roughness"].default_value = rough
	if emit > 0.0:
		bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
		bsdf.inputs["Emission Strength"].default_value = emit
	return mat


# Face kinds folded into another's surface: soot is drawn with the dark of
# a gutted room. (Lit glass keeps its own: the game draws a lit room
# behind it.)
SAME_DRAW = {"soot": "interior"}


class Builder:
	"""One mesh grown face by face, each face given a material by name."""

	def __init__(self, name: str):
		self.name = name
		self.verts: list = []
		self.faces: list = []
		self.mats: list = []
		self.names: list = []
		## Boxes ((lo, hi)) knocked out of the building: a `box` running
		## through one is cut short there (`_carve`).
		self.voids: list = []
		# Where the game hangs a real light: (point, kind) each, exported
		# as empties named light_<kind>_<n> (`Look.building_model`).
		self.lights: list = []

	def in_void(self, p, margin: float = 0.0) -> bool:
		return any(all(lo[i] - margin <= p[i] <= hi[i] + margin for i in range(3)) for (lo, hi) in self.voids)

	def _mat(self, name: str) -> int:
		# Kinds the game draws alike share one surface, so a model costs a
		# draw less for each (`Look.building_material`).
		name = SAME_DRAW.get(name, name)
		if name not in self.names:
			self.names.append(name)
		return self.names.index(name)

	def face(self, pts: list, mat: str, facing: Vector = None) -> None:
		"""A flat face through `pts`; with `facing`, wound so its normal
		points that way."""
		pts = [Vector(p) for p in pts]
		if facing is not None:
			n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
			if n.length > 1e-9 and n.dot(facing) < 0.0:
				pts.reverse()
		first = len(self.verts)
		self.verts.extend(pts)
		self.faces.append(tuple(range(first, first + len(pts))))
		self.mats.append(self._mat(mat))

	def box(self, lo, hi, mat: str, skip: tuple = (), top: str = None, bottom: str = None) -> None:
		"""An axis-aligned box. `skip` names faces left out ("-x", "+z"...),
		`top` and `bottom` give those faces their own material. Cut short
		where it runs through a void."""
		pieces = self._carve(tuple(lo), tuple(hi))
		if pieces is not None:
			for (plo, phi) in pieces:
				self.box(plo, phi, mat, skip, top, bottom)
			return
		x0, y0, z0 = lo
		x1, y1, z1 = hi
		c = Vector(((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5))
		sides = {
			"-x": [(x0, y0, z0), (x0, y1, z0), (x0, y1, z1), (x0, y0, z1)],
			"+x": [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
			"-y": [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)],
			"+y": [(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)],
			"-z": [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)],
			"+z": [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
		}
		for key, pts in sides.items():
			if key in skip:
				continue
			m = mat
			if key == "+z" and top:
				m = top
			if key == "-z" and bottom:
				m = bottom
			mid = sum((Vector(p) for p in pts), Vector()) / 4.0
			self.face(pts, m, mid - c)

	def _carve(self, lo, hi):
		"""None when the box misses every void; else what is left of it.
		A void covering the box across two axes cuts it along the third;
		one that covers less leaves it whole."""
		for (vlo, vhi) in self.voids:
			if any(hi[i] <= vlo[i] or lo[i] >= vhi[i] for i in range(3)):
				continue
			covered = [vlo[i] <= lo[i] + 1e-6 and vhi[i] >= hi[i] - 1e-6 for i in range(3)]
			if sum(covered) < 2:
				continue
			axis = covered.index(False) if not all(covered) else 2
			out = []
			if lo[axis] < vlo[axis]:
				h2 = list(hi)
				h2[axis] = vlo[axis]
				out.append((lo, tuple(h2)))
			if hi[axis] > vhi[axis]:
				l2 = list(lo)
				l2[axis] = vhi[axis]
				out.append((tuple(l2), hi))
			return out
		return None

	def turned_box(self, centre, size, yaw: float, mat: str, pitch: float = 0.0, roll: float = 0.0) -> None:
		"""A box of `size` round `centre`, turned `yaw` about +Z (then
		tipped by `pitch` about its own X and `roll` about its own Y)."""
		from mathutils import Euler
		rot = Euler((pitch, roll, yaw), "ZYX").to_matrix()
		hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
		c = Vector(centre)

		def p(x, y, z):
			return c + rot @ Vector((x, y, z))

		for axis in range(3):
			for s in (-1.0, 1.0):
				n = Vector((0, 0, 0))
				n[axis] = s
				u = Vector((0, 0, 0))
				v = Vector((0, 0, 0))
				u[(axis + 1) % 3] = 1.0
				v[(axis + 2) % 3] = 1.0
				h = (hx, hy, hz)
				corners = []
				for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
					q = n * h[axis] + u * (a * h[(axis + 1) % 3]) + v * (b * h[(axis + 2) % 3])
					corners.append(p(q.x, q.y, q.z))
				self.face(corners, mat, rot @ n)

	def cylinder(self, centre, radius: float, z0: float, z1: float, mat: str, sides: int = 12,
			cap_top: bool = True, top: str = None, radius_top: float = None) -> None:
		"""An upright cylinder (or cone, with `radius_top`)."""
		cx, cy = centre[0], centre[1]
		rt = radius if radius_top is None else radius_top
		ring0 = []
		ring1 = []
		for i in range(sides):
			a = math.tau * i / sides
			ring0.append(Vector((cx + math.cos(a) * radius, cy + math.sin(a) * radius, z0)))
			ring1.append(Vector((cx + math.cos(a) * rt, cy + math.sin(a) * rt, z1)))
		for i in range(sides):
			j = (i + 1) % sides
			mid = (ring0[i] + ring0[j]) * 0.5
			self.face([ring0[i], ring0[j], ring1[j], ring1[i]], mat, mid - Vector((cx, cy, mid.z)))
		if cap_top:
			self.face(ring1, top or mat, UP)

	def build(self) -> bpy.types.Object:
		mesh = bpy.data.meshes.new(self.name)
		mesh.from_pydata([tuple(v) for v in self.verts], [], self.faces)
		for n in self.names:
			mesh.materials.append(material(n))
		for poly, m in zip(mesh.polygons, self.mats):
			poly.material_index = m
		mesh.validate()
		# Welds the corners faces share, so Godot's level-of-detail step can
		# take the mesh down without tearing it.
		import bmesh
		bm = bmesh.new()
		bm.from_mesh(mesh)
		bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
		bm.to_mesh(mesh)
		bm.free()
		for poly in mesh.polygons:
			poly.use_smooth = False
		obj = bpy.data.objects.new(self.name, mesh)
		bpy.context.scene.collection.objects.link(obj)
		for n, (at, kind) in enumerate(self.lights):
			mark = bpy.data.objects.new("light_%s_%d" % (kind, n), None)
			mark.location = tuple(at)
			mark.parent = obj
			bpy.context.scene.collection.objects.link(mark)
		return obj


# ------------------------------------------------------------------ facades

class Face:
	"""One wall face of a box: `origin` its bottom-left corner seen from
	outside, `normal` out of it, `width` along it and `height` up it. A point
	on it is (along, up, out), out positive away from the wall."""

	def __init__(self, origin, normal, width: float, height: float):
		self.origin = Vector(origin)
		self.normal = Vector(normal).normalized()
		self.along = UP.cross(self.normal).normalized()
		self.width = width
		self.height = height

	def at(self, x: float, z: float, out: float = 0.0) -> Vector:
		return self.origin + self.along * x + UP * z + self.normal * out

	def quad(self, b: Builder, x0, z0, x1, z1, out: float, mat: str, facing: Vector = None) -> None:
		b.face([self.at(x0, z0, out), self.at(x1, z0, out), self.at(x1, z1, out), self.at(x0, z1, out)],
				mat, facing if facing is not None else self.normal)

	def slab(self, b: Builder, x0, z0, x1, z1, out0: float, out1: float, mat: str, skip_back: bool = True) -> None:
		"""A box standing out of the face from `out0` to `out1`."""
		self.quad(b, x0, z0, x1, z1, out1, mat)
		for (xa, za, xb, zb, n) in (
				(x0, z0, x1, z0, -UP), (x0, z1, x1, z1, UP),
				(x0, z0, x0, z1, -self.along), (x1, z0, x1, z1, self.along)):
			b.face([self.at(xa, za, out0), self.at(xb, zb, out0), self.at(xb, zb, out1), self.at(xa, za, out1)], mat, n)
		if not skip_back:
			self.quad(b, x0, z0, x1, z1, out0, mat, -self.normal)

	def wall(self, b: Builder, holes: list, mat: str, z_from: float = 0.0, z_to: float = None) -> None:
		"""The flat face from `z_from` to `z_to`, with rectangular `holes`
		((x0, z0, x1, z1), in face space) left open, cut into a grid of
		quads along every hole's edges."""
		z_to = self.height if z_to is None else z_to
		xs = {0.0, self.width}
		zs = {z_from, z_to}
		for (x0, z0, x1, z1) in holes:
			xs.update((x0, x1))
			zs.update((max(z0, z_from), min(z1, z_to)))
		xs = sorted(x for x in xs if 0.0 <= x <= self.width)
		zs = sorted(z for z in zs if z_from <= z <= z_to)
		for i in range(len(xs) - 1):
			for k in range(len(zs) - 1):
				cx = (xs[i] + xs[i + 1]) * 0.5
				cz = (zs[k] + zs[k + 1]) * 0.5
				if any(h[0] < cx < h[2] and h[1] < cz < h[3] for h in holes):
					continue
				self.quad(b, xs[i], zs[k], xs[i + 1], zs[k + 1], 0.0, mat)

	def recess(self, b: Builder, x0, z0, x1, z1, depth: float, back: str, reveal: str = "concrete_dark") -> None:
		"""A hole's four reveals running `depth` into the wall and its back
		face (glass, a shutter, the dark of a room)."""
		for (xa, za, xb, zb, n) in (
				(x0, z0, x1, z0, UP), (x0, z1, x1, z1, -UP),
				(x0, z0, x0, z1, self.along), (x1, z0, x1, z1, -self.along)):
			b.face([self.at(xa, za, 0.0), self.at(xb, zb, 0.0), self.at(xb, zb, -depth), self.at(xa, za, -depth)], reveal, n)
		self.quad(b, x0, z0, x1, z1, -depth, back)


def window(b: Builder, f: Face, x0, z0, x1, z1, rng: random.Random, lit: float = 0.06, blown: float = 0.15,
		depth: float = 0.28, mullions: int = 0, sill: bool = True, embers: float = 0.2) -> tuple:
	"""A window in face `f`: its recess, glass (dark, now and then lit, or
	blown out to the dark room behind), a steel frame's bars and a sill.
	Returns the hole for `Face.wall`."""
	bar = 0.06
	if mullions > 0:
		# A ribbon: each pane between the mullions broken or whole on its
		# own, so a long window is never one black hole.
		f.recess(b, x0, z0, x1, z1, depth, "concrete_dark")
		f.quad(b, x0, z0, x1, z1, -depth + 0.001, "metal")
		pane = (x1 - x0) / (mullions + 1)
		for k in range(mullions + 1):
			px0 = x0 + pane * k + bar
			px1 = px0 + pane - bar * 2.0
			roll = rng.random()
			kind = "interior" if roll < blown else ("glass_lit" if roll < blown + lit else "glass")
			f.quad(b, px0, z0 + bar, px1, z1 - bar, -depth + 0.01, kind)
		if blown > 0.0 and rng.random() < blown:
			soot(b, f, x0 + (x1 - x0) * 0.3, x0 + (x1 - x0) * 0.6, z1, rng)
		if z1 - z0 > 1.3:
			z = z0 + (z1 - z0) * 0.62
			f.slab(b, x0, z - bar, x1, z + bar, -depth, -depth + 0.06, "metal")
	else:
		roll = rng.random()
		if roll < blown:
			# Gutted; now and then the fire is still going in there.
			f.recess(b, x0, z0, x1, z1, depth + 0.9, "ember" if rng.random() < embers else "interior")
			if rng.random() < 0.7:
				soot(b, f, x0, x1, z1, rng)
		else:
			f.recess(b, x0, z0, x1, z1, depth, "glass_lit" if roll < blown + lit else "glass")
			if x1 - x0 > 1.2:
				n = int((x1 - x0) / 1.2)
				for k in range(1, n + 1):
					x = x0 + (x1 - x0) * k / (n + 1)
					f.slab(b, x - bar, z0, x + bar, z1, -depth, -depth + 0.08, "metal")
			if z1 - z0 > 1.3:
				z = z0 + (z1 - z0) * 0.62
				f.slab(b, x0, z - bar, x1, z + bar, -depth, -depth + 0.08, "metal")
	if sill:
		f.slab(b, x0 - 0.08, z0 - 0.1, x1 + 0.08, z0, 0.0, 0.1, "concrete_dark")
	return (x0, z0, x1, z1)


def soot(b: Builder, f: Face, x0: float, x1: float, z: float, rng: random.Random, reach: float = 1.3) -> None:
	"""Fire's black streak licking up the wall over a burnt-out window:
	a ragged fan from the window's head, a hair proud of the wall."""
	mid = (x0 + x1) * 0.5
	half = (x1 - x0) * 0.5
	pts = [f.at(x0 - 0.05, z, 0.012)]
	steps = 6
	for k in range(steps + 1):
		t = k / steps
		x = x0 - 0.05 + (x1 - x0 + 0.1) * t
		# Higher over the middle, ragged at the edge.
		up = reach * (1.0 - abs(t - 0.5) * 1.4) * rng.uniform(0.6, 1.1)
		pts.append(f.at(x + rng.uniform(-0.1, 0.1) * half, z + max(0.15, up), 0.012))
	pts.append(f.at(x1 + 0.05, z, 0.012))
	# A fan from the window head's middle, so a ragged edge stays one face each.
	centre = f.at(mid, z + 0.02, 0.012)
	for i in range(len(pts) - 1):
		b.face([centre, pts[i], pts[i + 1]], "soot", f.normal)


def crater(b: Builder, f: Face, cx: float, cz: float, r: float, rng: random.Random, depth: float = 0.35) -> tuple:
	"""Where a shell hit a wall and did not go through: a ragged bowl of
	broken concrete `depth` deep, dark at its heart, soot round its lip.
	Returns the square it cuts from the wall (for `Face.wall`)."""
	n = 14
	square = []
	lip = []
	bowl = []
	for i in range(n):
		a = math.tau * i / n
		dx, dz = math.cos(a), math.sin(a)
		k = r / max(abs(dx), abs(dz))
		square.append((cx + dx * k, cz + dz * k))
		j = r * rng.uniform(0.6, 0.9)
		lip.append((cx + dx * j, cz + dz * j))
		m = j * rng.uniform(0.35, 0.55)
		bowl.append((cx + dx * m, cz + dz * m))
	for i in range(n):
		t = (i + 1) % n
		# The chipped face round the hole, then the bowl going in.
		b.face([f.at(*square[i], 0.0), f.at(*square[t], 0.0), f.at(*lip[t], -0.04), f.at(*lip[i], -0.04)], "soot", f.normal)
		b.face([f.at(*lip[i], -0.04), f.at(*lip[t], -0.04), f.at(*bowl[t], -depth), f.at(*bowl[i], -depth)], "concrete_dark", f.normal)
	b.face([f.at(x, z, -depth) for (x, z) in bowl], "interior", f.normal)
	return (cx - r, cz - r, cx + r, cz + r)


def craters(b: Builder, f: Face, holes: list, count: int, rng: random.Random, z_from: float, z_to: float) -> None:
	"""Up to `count` shell craters on face `f`, clear of its `holes` (which
	they join), between heights `z_from` and `z_to`."""
	for _i in range(count * 6):
		if count <= 0:
			return
		r = rng.uniform(0.5, 1.1)
		cx = rng.uniform(r + 0.4, f.width - r - 0.4)
		cz = rng.uniform(z_from + r, max(z_from + r, z_to - r))
		if any(cx + r + 0.15 > h[0] and cx - r - 0.15 < h[2] and cz + r + 0.15 > h[1] and cz - r - 0.15 < h[3] for h in holes):
			continue
		holes.append(crater(b, f, cx, cz, r, rng))
		count -= 1


def joints(b: Builder, f: Face, xs: list, zs: list, holes: list, z_from: float, z_to: float) -> None:
	"""A precast wall's joints: thin dark strips a hair proud along each x
	of `xs` (up the wall) and each z of `zs` (across it), broken round the
	holes."""
	w = 0.05

	def runs(lo, hi, cuts):
		out = []
		at = lo
		for (c0, c1) in sorted(cuts):
			if c1 <= at or c0 >= hi:
				continue
			if c0 > at:
				out.append((at, c0))
			at = max(at, c1)
		if at < hi:
			out.append((at, hi))
		return out

	for x in xs:
		for (z0, z1) in runs(z_from, z_to, [(h[1] - 0.12, h[3] + 0.12) for h in holes if h[0] - 0.1 < x < h[2] + 0.1]):
			f.quad(b, x - w, z0, x + w, z1, 0.015, "concrete_dark")
	for z in zs:
		for (x0, x1) in runs(0.0, f.width, [(h[0] - 0.12, h[2] + 0.12) for h in holes if h[1] - 0.1 < z < h[3] + 0.1]):
			f.quad(b, x0, z - w, x1, z + w, 0.015, "concrete_dark")


def lamp(b: Builder, f: Face, x: float, z: float, light: bool = True) -> None:
	"""A caged work lamp on a wall: a steel box, its glowing face down.
	With `light`, the game hangs a real light under it."""
	if light:
		b.lights.append((f.at(x, z - 0.5, 0.9), "lamp"))
	f.slab(b, x - 0.2, z, x + 0.2, z + 0.25, 0.0, 0.35, "metal")
	b.face([f.at(x - 0.15, z - 0.001, 0.05), f.at(x + 0.15, z - 0.001, 0.05), f.at(x + 0.15, z - 0.001, 0.3),
			f.at(x - 0.15, z - 0.001, 0.3)], "glow", -UP)


def pipe(b: Builder, f: Face, x0: float, x1: float, z: float, out: float = 0.3, r: float = 0.12) -> None:
	"""A pipe run along a wall at height `z`, on brackets."""
	f.slab(b, x0, z - r, x1, z + r, out - r, out + r, "metal")
	x = x0 + 0.3
	while x < x1:
		f.slab(b, x - 0.04, z - r - 0.06, x + 0.04, z + r + 0.06, 0.0, out + r + 0.03, "metal")
		x += 2.5


def box_faces(w: float, d: float, h: float, z0: float = 0.0) -> dict:
	"""The four walls of a box `w` (x) by `d` (y), from z0 up `h`, by the
	way they face."""
	hw, hd = w * 0.5, d * 0.5
	return {
		"-y": Face((-hw, -hd, z0), (0, -1, 0), w, h),
		"+x": Face((hw, -hd, z0), (1, 0, 0), d, h),
		"+y": Face((hw, hd, z0), (0, 1, 0), w, h),
		"-x": Face((-hw, hd, z0), (-1, 0, 0), d, h),
	}


def ring(b: Builder, w: float, d: float, z0: float, z1: float, out: float, mat: str, inset: float = 0.0) -> None:
	"""A band round a box `w` by `d`, standing `out` proud of its walls (a
	floor's ledge, a plinth, a trim line)."""
	hw, hd = w * 0.5 + out, d * 0.5 + out
	iw, idd = w * 0.5 - inset, d * 0.5 - inset
	b.box((-hw, -hd, z0), (hw, -idd, z1), mat)
	b.box((-hw, idd, z0), (hw, hd, z1), mat)
	b.box((-hw, -idd, z0), (-iw, idd, z1), mat, skip=("-y", "+y"))
	b.box((iw, -idd, z0), (hw, idd, z1), mat, skip=("-y", "+y"))


def parapet(b: Builder, w: float, d: float, z: float, height: float, rng: random.Random,
		thick: float = 0.3, broken: float = 0.0, mat: str = "concrete") -> list:
	"""A low wall round a flat roof at `z`, its outer face flush with the
	walls below, capped with a coping. With `broken`, that share of its
	length is knocked down to stubs, the pieces left lying on the roof.
	Returns where the pieces lie, so roof clutter can keep off them."""
	hw, hd = w * 0.5, d * 0.5
	runs = [
		((-hw, -hd), (hw, -hd), (0, 1)),
		((hw, -hd), (hw, hd), (-1, 0)),
		((hw, hd), (-hw, hd), (0, -1)),
		((-hw, hd), (-hw, -hd), (1, 0)),
	]
	rubble = []
	for (a, c, inward) in runs:
		a = Vector((a[0], a[1], 0))
		c = Vector((c[0], c[1], 0))
		inn = Vector((inward[0], inward[1], 0))
		length = (c - a).length
		along = (c - a).normalized()
		# Cut into lengths of about 2.5 m, some knocked down.
		pieces = max(1, int(length / 2.5))
		step = length / pieces
		for k in range(pieces):
			s0 = k * step
			s1 = (k + 1) * step
			top = height
			if rng.random() < broken:
				top = rng.uniform(0.05, height * 0.4)
				spot = a + along * ((s0 + s1) * 0.5) + inn * rng.uniform(0.8, 2.0)
				if not b.in_void(Vector((spot.x, spot.y, z + 0.1)), 1.0):
					rubble.append(spot)
			p0 = a + along * s0
			p1 = a + along * s1
			lo = Vector((min(p0.x, p1.x, (p0 + inn * thick).x, (p1 + inn * thick).x),
					min(p0.y, p1.y, (p0 + inn * thick).y, (p1 + inn * thick).y), z))
			hi = Vector((max(p0.x, p1.x, (p0 + inn * thick).x, (p1 + inn * thick).x),
					max(p0.y, p1.y, (p0 + inn * thick).y, (p1 + inn * thick).y), z + top))
			b.box(lo, hi, mat, skip=("-z",))
			if top == height:
				# The coping: a lip over both faces.
				b.box((lo.x - 0.05, lo.y - 0.05, z + top), (hi.x + 0.05, hi.y + 0.05, z + top + 0.08), "concrete_dark")
	for spot in rubble:
		for _i in range(rng.randint(2, 4)):
			size = (rng.uniform(0.3, 0.9), rng.uniform(0.25, 0.6), rng.uniform(0.15, 0.35))
			off = Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), 0))
			b.turned_box(spot + off + Vector((0, 0, z + size[2] * 0.4)), size, rng.uniform(0, math.tau),
					"concrete", pitch=rng.uniform(-0.3, 0.3), roll=rng.uniform(-0.3, 0.3))
	return rubble


def roof_kit(b: Builder, w: float, d: float, z: float, rng: random.Random, keep_off: list, count: int = 3) -> None:
	"""Low things on a flat roof: vent boxes, a duct, mushroom vents. Kept
	knee-high or less, since a roof is walked on and they are not solid."""
	placed = list(keep_off)
	for _i in range(count * 4):
		if count <= 0:
			break
		at = Vector((rng.uniform(-w * 0.5 + 1.2, w * 0.5 - 1.2), rng.uniform(-d * 0.5 + 1.2, d * 0.5 - 1.2), z))
		if any((at - p).to_2d().length < 1.6 for p in placed) or b.in_void(Vector((at.x, at.y, z + 0.1)), 1.2):
			continue
		placed.append(at)
		count -= 1
		kind = rng.random()
		if kind < 0.5:
			sx, sy = rng.uniform(0.8, 1.4), rng.uniform(0.6, 1.0)
			b.box((at.x - sx * 0.5, at.y - sy * 0.5, z), (at.x + sx * 0.5, at.y + sy * 0.5, z + 0.5), "metal")
			b.box((at.x - sx * 0.35, at.y - sy * 0.35, z + 0.5), (at.x + sx * 0.35, at.y + sy * 0.35, z + 0.56), "concrete_dark", skip=("-z",))
		elif kind < 0.8:
			b.cylinder(at, 0.22, z, z + 0.45, "metal", sides=8)
			b.cylinder(at, 0.34, z + 0.45, z + 0.55, "metal", sides=8, radius_top=0.2)
		else:
			# A duct run along the roof.
			length = rng.uniform(2.0, 4.0)
			if rng.random() < 0.5:
				b.box((at.x - length * 0.5, at.y - 0.25, z), (at.x + length * 0.5, at.y + 0.25, z + 0.45), "metal")
			else:
				b.box((at.x - 0.25, at.y - length * 0.5, z), (at.x + 0.25, at.y + length * 0.5, z + 0.45), "metal")


# ------------------------------------------------------------------ scene

def clear() -> None:
	for obj in list(bpy.data.objects):
		bpy.data.objects.remove(obj, do_unlink=True)
	for mesh in list(bpy.data.meshes):
		bpy.data.meshes.remove(mesh)


def export(objs: list, path: str) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	for obj in objs:
		obj.select_set(True)
		for child in obj.children:
			child.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
			export_yup=True, export_normals=True, export_texcoords=False, export_materials="EXPORT",
			# The masks a building painted in its vertices (`weathered.py`).
			export_vertex_color="NAME", export_vertex_color_name="mask", export_all_vertex_colors=False,
			export_extras=True)


def stats(obj) -> dict:
	tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
	return {"name": obj.name, "tris": tris, "materials": [m.name for m in obj.data.materials]}
