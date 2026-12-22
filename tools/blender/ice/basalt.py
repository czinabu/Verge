"""Frostline's shattered basalt: the river mouth's cliffs as broken columns,
their fallen rock and the stones on the floor, built in Blender from code and
exported for the game.

  tools/blender/run.sh tools/blender/ice/basalt.py -- --out /tmp/basalt [--export assets/props/ice] [--norender]

The cliff pieces take the place of `cliff_band.py`'s along the pilot stretch
and keep its rules: a piece is `STEP` m along the wall (x), its foot at z 0
sunk `SINK` m, its face toward the valley leaning back `LEAN`, its cap
running back under the ground above, and the pieces of a kind are cut in
order from one long wall that wraps round, so laid in order they meet.

A wall is a field of columns seen from outside: jittered six-sided cells,
each with a top of its own. Only what can be seen is built: a side is drawn
from its column's top down to the lowest neighbour that leaves it open, so a
wall of whole columns costs little. Shafts are broken by joints, corners are
cut so a dark seam runs between two columns, and tops tilt where they
snapped. "low" stands from the valley floor to the shelf, "high" from the
shelf to the rim, "crest" from the rim up the mountain behind it, where the
jagged skyline is. A crest piece is `CREST_TOPS` high in four equal parts
along it: `map.gd` holds the same numbers for its collision.

"talus" is a heap of fallen columns against a wall's foot, "stones" a few
half buried pieces no higher than a step. No material: the game wears it all
in the planet's own ground, so snow lies on every top.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Euler, Vector, noise

STEP = 13.0
SINK = 3.0
LEAN = 0.12
KINDS = {
	# name: (pieces, height, cap depth, metres between columns)
	"low": (6, 14.6, 8.0, 1.75),
	"high": (4, 27.0, 10.0, 2.1),
	"crest": (4, 48.0, 18.0, 2.9),
}
# Metres above the crest's foot, for each quarter of each piece. Keep in step
# with map.gd's CREST_TOPS.
CREST_TOPS = [
	[41.0, 46.0, 43.0, 35.0],
	[31.0, 38.0, 44.0, 48.0],
	[45.0, 39.0, 33.0, 37.0],
	[42.0, 47.0, 40.0, 44.0],
]
TALUS = 3
STONES = 3
OPEN = -99.0


def args() -> dict:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = {}
	i = 0
	while i < len(argv):
		key = argv[i].lstrip("-")
		if i + 1 < len(argv) and not argv[i + 1].startswith("--"):
			out[key] = argv[i + 1]
			i += 2
		else:
			out[key] = True
			i += 1
	return out


class Soup:
	"""Faces with corners of their own, so every edge stays hard."""

	def __init__(self):
		self.verts = []
		self.faces = []
		self.leans = []

	def face(self, pts: list, out: Vector, lean: Vector = None) -> None:
		"""One flat face looking the way `out` points. `lean` is the normal
		it is given instead of its own: the game's ground lies snow on what
		looks up, so a lip of snow is a face told to."""
		a, b, c = Vector(pts[0]), Vector(pts[1]), Vector(pts[2])
		if (b - a).cross(c - a).dot(out) < 0.0:
			pts = pts[::-1]
		first = len(self.verts)
		self.verts.extend(tuple(p) for p in pts)
		self.faces.append(tuple(range(first, first + len(pts))))
		n = lean if lean is not None else (Vector(pts[1]) - Vector(pts[0])).cross(Vector(pts[2]) - Vector(pts[0]))
		self.leans.extend([tuple(n.normalized() if n.length > 1e-9 else out.normalized())] * len(pts))

	def object(self, name: str) -> bpy.types.Object:
		mesh = bpy.data.meshes.new(name)
		mesh.from_pydata(self.verts, [], self.faces)
		mesh.update()
		mesh.normals_split_custom_set(self.leans)
		obj = bpy.data.objects.new(name, mesh)
		bpy.context.scene.collection.objects.link(obj)
		return obj


class Cell:
	def __init__(self, at: Vector, row: int):
		self.at = at
		self.row = row
		self.top = OPEN
		self.poly = []  # [(corner, neighbour across the side that starts here)]


class Wall:
	"""A kind's whole wall, `length` m round, its columns worked out once."""

	def __init__(self, kind: str):
		self.kind = kind
		count, self.height, self.cap, s = KINDS[kind]
		self.length = count * STEP
		self.s = s
		rng = random.Random({"low": 811, "high": 1723, "crest": 2927}[kind])
		self.rng = rng
		across = round(self.length / s)
		pitch = self.length / across
		rise = s * 0.866
		rows = int(self.cap / rise) + 1
		self.cells = []
		grid = {}
		# Row -1 is broken stubs at the foot, row -2 always open ground.
		for j in range(-2, rows + 1):
			for i in range(across):
				x = (i + (0.5 if j % 2 else 0.0)) * pitch
				jit = 0.24 * s if -1 <= j else 0.1 * s
				at = Vector((x + rng.uniform(-jit, jit), s * 0.45 + j * rise + rng.uniform(-jit, jit)))
				cell = Cell(at, j)
				grid[(i, j)] = cell
				self.cells.append(cell)
		self.across = across
		for (i, j), cell in grid.items():
			cell.top = self.top_of(cell, rows)
		for (i, j), cell in grid.items():
			if j == -2 or j == rows:
				continue
			near = []
			for dj in range(-2, 3):
				for di in range(-2, 3):
					if (di or dj) and (i, j + dj) is not None:
						other = grid.get(((i + di) % across, j + dj))
						if other is not None:
							near.append((other, self.shift(other.at, cell.at)))
			cell.poly = self.clip(cell.at, near)

	def shift(self, p: Vector, by: Vector) -> Vector:
		"""`p` on the turn of the wall nearest `by`."""
		return Vector((p.x + round((by.x - p.x) / self.length) * self.length, p.y))

	def clip(self, at: Vector, near: list) -> list:
		"""The cell's outline: everything nearer to it than to any other."""
		big = self.s * 3.0
		poly = [(at + Vector(c), None) for c in ((-big, -big), (big, -big), (big, big), (-big, big))]
		for other, p in near:
			mid = (at + p) * 0.5
			n = p - at
			out = []
			for k in range(len(poly)):
				a, side = poly[k]
				b, _ = poly[(k + 1) % len(poly)]
				da, db = (a - mid).dot(n), (b - mid).dot(n)
				if da <= 0.0:
					out.append((a, side))
				if (da <= 0.0) != (db <= 0.0):
					cut = a.lerp(b, da / (da - db))
					# Going out, the new side runs along the cut.
					out.append((cut, other if da <= 0.0 else side))
			poly = out
		return poly

	def wave(self, x: float, salt: float, f: float) -> float:
		a = 2.0 * math.pi * x / self.length
		r = self.length / (2.0 * math.pi) * f
		return noise.noise(Vector((r * math.cos(a), r * math.sin(a), salt)))

	def top_of(self, cell: Cell, rows: int) -> float:
		rng = self.rng
		x, d, j = cell.at.x % self.length, cell.at.y, cell.row
		if j <= -2:
			return OPEN
		if j == -1:
			# Stubs you step over (no collision of their own).
			return rng.uniform(0.12, 0.42) if rng.random() < 0.45 else OPEN
		if self.kind == "crest":
			piece = int(x / STEP) % len(CREST_TOPS)
			lip = CREST_TOPS[piece][min(int((x % STEP) / (STEP / 4.0)), 3)]
			if d > 5.0:
				# Behind the face the columns climb the mountain with the ground.
				up = lip
				for _ in range(6):
					t = min(max((3.0 + d + LEAN * up) / 26.0, 0.0), 1.0)
					up = 50.0 * t * t * (3.0 - 2.0 * t) + 1.5
				return max(min(lip, up + 6.0), up) + rng.uniform(-1.6, 1.8)
			if j == 0 and rng.random() < 0.4:
				return lip * rng.uniform(0.35, 0.85)
			return lip + rng.uniform(-1.8, 0.4)
		back = min(max(d / self.cap, 0.0), 1.0)
		whole = self.height - 0.65 * back
		if j == 0:
			# The front row snapped off here and there, in runs.
			if self.wave(x, 4.0, 0.16) + rng.uniform(-0.35, 0.35) > 0.04:
				return self.height * rng.uniform(0.34, 0.9)
			return whole - rng.uniform(0.0, 0.7)
		if j == 1 and self.wave(x, 9.0, 0.2) + rng.uniform(-0.2, 0.2) > 0.3:
			return self.height * rng.uniform(0.72, 0.95)
		return whole - rng.uniform(0.0, 0.22)

	def piece(self, index: int) -> bpy.types.Object:
		"""The columns whose middles fall in this piece's stretch."""
		soup = Soup()
		mid = (index + 0.5) * STEP
		for n, cell in enumerate(self.cells):
			if cell.top <= OPEN or not cell.poly:
				continue
			if int((cell.at.x % self.length) / STEP) != index:
				continue
			turn = Vector((-round((cell.at.x - mid) / self.length) * self.length - mid, 0.0))
			column(soup, cell, turn, random.Random(n * 7 + len(self.kind)), self.s)
		if self.kind == "crest":
			self.leaner(soup, index)
		return soup.object("basalt_%s_%d" % (self.kind, index))

	def leaner(self, soup: Soup, index: int) -> None:
		"""A snapped column fallen against its neighbours in the piece's notch."""
		tops = CREST_TOPS[index]
		k = tops.index(min(tops))
		x = (k + 0.5) * STEP / 4.0 - STEP * 0.5
		tilt = 0.5 if k < 2 else -0.5
		prism(soup, Vector((x, -(LEAN * tops[k]) - 1.6, tops[k] + 0.6)), Euler((0.12, tilt, 0.4)), 1.45, 9.0,
				random.Random(index))


def place(p: Vector, z: float) -> tuple:
	"""Out of the wall's plan (along, back) into Blender, leaning back."""
	return (p.x, -p.y - LEAN * max(z, 0.0), z)


def column(soup: Soup, cell: Cell, turn: Vector, rng: random.Random, s: float) -> None:
	poly = cell.poly
	n = len(poly)
	at = cell.at + turn
	corners = [p + turn for p, _ in poly]
	beyond = [(o.top if o is not None else OPEN) for _, o in poly]
	# The outline with each corner cut: two points a corner, so side k runs
	# from ring[2k + 1] to ring[2k + 2] and the cut at corner k from
	# ring[2k] to ring[2k + 1]. The cuts of neighbours make the seam.
	ring = []
	for k in range(n):
		p, before, after = corners[k], corners[k - 1], corners[(k + 1) % n]
		cut = min(0.17 * s, 0.35 * (before - p).length, 0.35 * (after - p).length)
		ring.append(p + (before - p).normalized() * cut)
		ring.append(p + (after - p).normalized() * cut)
	ring = [at + (p - at) * 0.965 for p in ring]
	# How far down each part of the outline shows.
	floor = []
	for k in range(n):
		around_a = min(beyond[k - 1], beyond[k])
		around_b = min(beyond[k], beyond[(k + 1) % n])
		floor.append(around_a)
		floor.append(min(around_a, around_b) if min(around_a, around_b) < cell.top - 1.0 else beyond[k])
	floor = [max(f - 0.3, -SINK) for f in floor]
	tilt = Vector((rng.uniform(-0.13, 0.13), rng.uniform(-0.13, 0.13)))
	top = cell.top
	# Joints: the shaft in lengths, each a little out of line.
	low = min(floor)
	joints = [top]
	z = top - rng.uniform(1.4, 4.6)
	while z > low + 0.8:
		joints.append(z)
		z -= rng.uniform(1.6, 5.4)
	joints.append(low)
	rings = []
	for _ in joints[:-1]:
		size = rng.uniform(0.93, 1.0)
		off = Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05)))
		rings.append([at + off + (p - at) * size for p in ring])
	m = len(ring)

	def high(p: Vector) -> float:
		return top + tilt.dot(p - at)

	# The top, its edge worn round.
	inner = [at + (p - at) * 0.9 for p in rings[0]]
	soup.face([place(p, high(p)) for p in inner], Vector((0, 0, 1)))
	worn = 0.07 * s
	# Snow on the top hangs over its edge in a ragged lip, and lies on some
	# of the joints: seen from the floor it is all that shows of a ledge.
	lips = [rng.uniform(0.14, 0.42) * (0.75 + 0.25 * s / 1.75) for _ in range(m)]
	dusted = [rng.random() < 0.16 for _ in joints]
	for k in range(m):
		if floor[k] >= top - 0.05:
			continue
		a, b = rings[0][k], rings[0][(k + 1) % m]
		out = flat_out(a, b, at)
		soup.face([place(inner[k], high(inner[k])), place(inner[(k + 1) % m], high(inner[(k + 1) % m])),
				place(b, high(b) - worn), place(a, high(a) - worn)], out + Vector((0, 0, 1)), out * 0.3 + Vector((0, 0, 1)))
		for g in range(len(joints) - 1):
			zt, zb = joints[g], max(joints[g + 1], floor[k])
			if zb >= zt:
				break
			a, b = rings[g][k], rings[g][(k + 1) % m]
			ta = high(a) - worn if g == 0 else zt
			tb = high(b) - worn if g == 0 else zt
			if min(ta, tb) <= zb:
				continue
			snow = out * 0.45 + Vector((0, 0, 1))
			la = lips[k] if g == 0 else (0.09 if dusted[g] else 0.0)
			lb = lips[(k + 1) % m] if g == 0 else la
			if la > 0.0 and min(ta - la, tb - lb) > zb + 0.1:
				proud = out * 0.05
				p, q = Vector(place(a, ta)), Vector(place(b, tb))
				c, d = Vector(place(a, ta - la)), Vector(place(b, tb - lb))
				soup.face([p, q, d + proud, c + proud], out, snow)
				soup.face([c + proud, d + proud, d, c], Vector((0, 0, -1)), out)
				ta, tb = ta - la, tb - lb
			soup.face([place(a, ta), place(b, tb), place(b, zb), place(a, zb)], out)
			# The step to the next length down.
			if joints[g + 1] > floor[k] and g + 1 < len(rings):
				c, d = rings[g + 1][k], rings[g + 1][(k + 1) % m]
				wider = ((c + d) * 0.5 - at).length > ((a + b) * 0.5 - at).length
				soup.face([place(a, zb), place(b, zb), place(d, zb), place(c, zb)], Vector((0, 0, 1 if wider else -1)))
	# Close the seam behind the cut corners, so nobody sees into the wall.
	for k in range(n):
		other = poly[k][1]
		if other is None or other.top <= OPEN or other.top < -1.0:
			continue
		for corner, beside in ((k, beyond[k - 1]), ((k + 1) % n, beyond[(k + 1) % n])):
			head = min(top, other.top) - 0.25
			foot = max(beside - 0.3, -SINK)
			if head <= foot + 0.2:
				continue
			start, end = corners[corner], corners[(k + 1) % n] if corner == k else corners[k]
			p = start.lerp(end, 0.4)
			mine = at + (p - at) * 0.88
			face = start - end
			# This column's half; its neighbour builds the other.
			soup.face([place(p, head), place(mine, head), place(mine, foot), place(p, foot)], Vector((face.x, -face.y, 0.0)))


def flat_out(a: Vector, b: Vector, at: Vector) -> Vector:
	"""Which way a side of the outline faces, in Blender's space."""
	along = b - a
	out = Vector((along.y, -along.x))
	if out.dot((a + b) * 0.5 - at) < 0.0:
		out = -out
	out.normalize()
	return Vector((out.x, -out.y, 0.0))


def prism(soup: Soup, at: Vector, turn: Euler, radius: float, length: float, rng: random.Random) -> None:
	"""A broken length of column lying about, `at` its middle."""
	sides = rng.choice([5, 6, 6])
	start = rng.uniform(0.0, 1.0)
	mat = turn.to_matrix()
	rings = []
	for end in (-0.5, 0.5):
		skew = rng.uniform(-0.25, 0.25)
		pts = []
		for k in range(sides):
			a = 2.0 * math.pi * (k + start) / sides
			r = radius * (0.92 + 0.13 * math.sin(k * 2.3 + start * 9.0))
			p = Vector((r * math.cos(a), r * math.sin(a), end * length + skew * r * math.cos(a)))
			pts.append(at + mat @ p)
		rings.append(pts)
	up = mat @ Vector((0, 0, 1))
	soup.face(rings[0], -up)
	soup.face(rings[1], up)
	for k in range(sides):
		q = [rings[0][k], rings[0][(k + 1) % sides], rings[1][(k + 1) % sides], rings[1][k]]
		soup.face(q, sum((Vector(p) for p in q), Vector()) / 4.0 - at)


def talus(variant: int) -> bpy.types.Object:
	"""A heap of fallen columns, 7 m along the wall, its back at y 0 and
	1.5 m high there, running out 2.8 m (map.gd lays it `TALUS_SCALE` up)."""
	rng = random.Random(4100 + variant)
	soup = Soup()
	peak = rng.uniform(-1.0, 1.0)

	def rise(x: float, y: float) -> float:
		side = max(1.0 - abs(x - peak * 0.5) / 3.7, 0.0) ** 0.6
		return 1.5 * side * max(1.0 - y / 2.8, 0.0)

	# The bed the pieces lie in.
	nx, ny = 10, 5
	at = [[Vector((-3.8 + 7.6 * i / nx, -0.6 + 3.8 * j / ny, 0.0)) for i in range(nx + 1)] for j in range(ny + 1)]
	for row in at:
		for p in row:
			p.z = rise(p.x, max(p.y, 0.0)) - 0.22 + rng.uniform(-0.08, 0.08)
	for j in range(ny):
		for i in range(nx):
			a, b, c, d = at[j][i], at[j][i + 1], at[j + 1][i + 1], at[j + 1][i]
			soup.face([a, b, c], Vector((0, 0, 1)))
			soup.face([a, c, d], Vector((0, 0, 1)))
	for _ in range(58):
		x, y = rng.gauss(peak * 0.4, 1.7), abs(rng.gauss(0.2, 1.4))
		if abs(x) > 3.9 or y > 3.4:
			continue
		big = rng.uniform(0.24, 0.5) * (1.0 - 0.13 * y)
		prism(soup, Vector((x, y, rise(x, y) - 0.05)), Euler((rng.uniform(0.9, 2.1), rng.uniform(-0.5, 0.5),
				rng.uniform(0.0, 6.28))), big, big * rng.uniform(1.5, 3.2), rng)
	return soup.object("talus_%d" % variant)


def stones(variant: int) -> bpy.types.Object:
	"""A few pieces over 4 m, half under the snow, none higher than a step."""
	rng = random.Random(6200 + variant)
	soup = Soup()
	for k in range(9):
		a, out = rng.uniform(0.0, 6.28), 2.0 * math.sqrt(rng.random())
		big = rng.uniform(0.12, 0.34) if k else 0.42
		prism(soup, Vector((out * math.cos(a), out * math.sin(a), 0.02 - big * 0.25)),
				Euler((rng.uniform(1.25, 1.85), rng.uniform(-0.3, 0.3), rng.uniform(0.0, 6.28))), big,
				big * rng.uniform(1.4, 3.6), rng)
	return soup.object("stones_%d" % variant)


def export(obj, path: str) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.context.view_layer.objects.active = obj
	os.makedirs(os.path.dirname(path), exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
			export_yup=True, export_normals=True, export_texcoords=False, export_materials="NONE")


def render(rows: list, path: str) -> None:
	scene = bpy.context.scene
	mat = bpy.data.materials.new("rock")
	mat.diffuse_color = (0.4, 0.43, 0.48, 1.0)
	for objs, y, z in rows:
		for k, o in enumerate(objs):
			o.location = ((k - len(objs) * 0.5 + 0.5) * STEP, y, z)
			o.data.materials.append(mat)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	scene.collection.objects.link(cam)
	cam.location = (-14.0, 62.0, 6.0)
	cam.rotation_euler = (math.radians(108), 0, math.radians(188))
	cam.data.lens = 20
	scene.camera = cam
	scene.render.engine = "BLENDER_WORKBENCH"
	scene.display.shading.light = "STUDIO"
	scene.display.shading.color_type = "MATERIAL"
	scene.display.shading.show_cavity = True
	scene.display.shading.show_shadows = True
	scene.render.resolution_x = 1600
	scene.render.resolution_y = 1000
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def main() -> None:
	a = args()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	shown = {}
	for kind, spec in KINDS.items():
		wall = Wall(kind)
		shown[kind] = [wall.piece(v) for v in range(spec[0])]
	shown["talus"] = [talus(v) for v in range(TALUS)]
	shown["stones"] = [stones(v) for v in range(STONES)]
	for objs in shown.values():
		for o in objs:
			print("%s: %d triangles" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)))
			if a.get("export"):
				export(o, os.path.join(a["export"], o.name + ".glb"))
	if a.get("out") and not a.get("norender"):
		os.makedirs(a["out"], exist_ok=True)
		render([(shown["low"], 0.0, 0.0), (shown["high"], -17.0, 14.0), (shown["crest"], -42.0, 40.0),
				(shown["talus"], 0.5, 0.0), (shown["stones"], 12.0, 0.0)], os.path.join(a["out"], "basalt.png"))


main()
