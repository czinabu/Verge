"""Verge's Comet: the low, long road-racing bike modelled in Blender (DESIGN.md
section 8, "New machines"; the look is row A of its concept sheet).

Built round the item's own seat, grips and pegs ("bike_comet" in
`core/items/item_db.gd`) and to the node contract of `VehicleModel._racer()`:
  - Blender +X = right, +Y = forward (-Z in Godot), +Z = up (+Y in Godot)
  - Wheelbase 1.86 m: axles at (0, +/-0.93, 0.37), both wheels 0.37 m
  - The front wheel hangs on a one-sided arm, not a fork. It steers about the
    line from the bars' stem (`STEM`) through its own hub, so it turns in place
    while the arm stays on the body
  - `ForkBars` (the bars) and `Wheel_Front` turn on the `Steer` pivot;
    `Wheel_Front` and `Wheel_Back` spin
  - Flat plates with cut corners, sand and olive over gunmetal, orange for what
    a hand or an eye looks for, thin white light lines

Usage:
  tools/blender/run.sh tools/blender/vehicles/comet.py -- --out <dir>
  tools/blender/run.sh tools/blender/vehicles/comet.py -- --export assets/vehicles/verge
"""

import math
import os
import sys

import bpy
import bmesh  # After bpy, as in `bikekit`.
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bikekit
from bikekit import PI, TAU, PartBuilder, _pbr_mat, _solid_mat

WHEEL_R = 0.37
AXLE_Y = 0.93
FRONT_AXLE = Vector((0.0, AXLE_Y, WHEEL_R))
REAR_AXLE = Vector((0.0, -AXLE_Y, WHEEL_R))
STEM = Vector((0.0, 0.50, 0.90))
GRIP_POS = Vector((0.32, 0.46, 0.94))
PEG_POS = Vector((0.25, -0.34, 0.36))
HUB_Y = -0.10  # The motor's round case, between the rider's shins.


# ----------------------------------------------------------------- materials

def _paint(name: str, srgb: tuple, grain_of: str, uv_scale: float, chips: float = -1.0) -> bpy.types.Material:
	"""One of the game's own surfaces (`assets/textures/gear/<grain_of>`) in one
	flat colour. The colour is painted here, not left to a tint: a tint never
	reaches the `.glb`, and could not be lighter than the grey map under it.
	With dust, and with `chips` at 0 a few chips down to primer (more above)."""
	mat = _pbr_mat(name, os.path.join("gear", grain_of), uv_scale=uv_scale)
	src = bikekit._load_image(os.path.join("gear", grain_of, "Color.png"), "sRGB")
	w, h = src.size
	px = np.empty(w * h * 4, dtype=np.float32)
	src.pixels.foreach_get(px)
	grain = px.reshape(h, w, 4)[::2, ::2, 0]
	h, w = grain.shape
	grain = grain / grain.mean()
	rng = np.random.default_rng(7)

	def cloud(cells: int) -> np.ndarray:
		"""Smooth noise that tiles, 0 to 1."""
		grid = rng.random((cells, cells))
		at = np.arange(w) * cells / w
		i = at.astype(int)
		f = at - i
		f = f * f * (3.0 - 2.0 * f)
		j = (i + 1) % cells
		rows = grid[:, i] * (1.0 - f) + grid[:, j] * f
		return rows[i, :] * (1.0 - f)[:, None] + rows[j, :] * f[:, None]

	dust = cloud(5) * 0.6 + cloud(13) * 0.4
	fine = cloud(61) * 0.55 + cloud(127) * 0.45
	chip = np.clip((fine + dust * 0.25 - (0.98 - chips)) / 0.03, 0.0, 1.0)
	base = np.array(srgb)
	color = base * (np.clip(grain, 0.7, 1.3) ** 0.6)[..., None] * (0.88 + 0.2 * dust)[..., None]
	primer = np.array((0.27, 0.26, 0.24))
	color = color * (1.0 - chip[..., None]) + primer * chip[..., None]
	out = np.ones((h, w, 4), dtype=np.float32)
	out[..., :3] = np.clip(color, 0.0, 1.0)
	img = bpy.data.images.new(name + "Color", w, h)
	img.pixels.foreach_set(out.ravel())
	img.pack()
	nt = mat.node_tree
	for node in nt.nodes:
		if node.type == "TEX_IMAGE" and node.image == src:
			node.image = img
	return mat


def get_materials() -> dict[str, bpy.types.Material]:
	if "CometSand" in bikekit._MAT_CACHE:
		return PALETTE
	PALETTE.update({
		"sand": _paint("CometSand", (0.70, 0.61, 0.47), "polymer", 1.6, 0.0),
		"olive": _paint("CometOlive", (0.36, 0.39, 0.27), "polymer", 1.6, 0.0),
		"gunmetal": _paint("CometGunmetal", (0.29, 0.30, 0.31), "gunmetal", 2.4),
		"rubber": _paint("CometRubber", (0.13, 0.13, 0.135), "rubber", 3.0),
		"steel": _solid_mat("CometSteel", (0.42, 0.43, 0.45), 0.9, 0.34),
		"orange": _solid_mat("CometOrange", (0.80, 0.16, 0.025), 0.0, 0.48),
		"light": _solid_mat("CometLight", (0.95, 0.96, 1.0), 0.0, 0.2,
				emit=(0.95, 0.97, 1.0), emit_strength=3.0),
		"tail": _solid_mat("CometTail", (0.9, 0.08, 0.05), 0.1, 0.2,
				emit=(1.0, 0.12, 0.06), emit_strength=3.0),
		"glass": _solid_mat("CometGlass", (0.30, 0.34, 0.36), 0.0, 0.06, alpha=0.22),
	})
	return PALETTE


PALETTE: dict[str, bpy.types.Material] = {}


# ----------------------------------------------------------------- plates

class Plates(PartBuilder):
	"""A part made of flat plates standing off a dark hull."""

	def slab(self, pts: list, thick: float, mat_key: str, up=None) -> None:
		"""A flat plate: `pts` round its outer face, `thick` deep behind it."""
		pts = [Vector(p) for p in pts]
		n = self.normal(pts)
		if up is not None and n.dot(Vector(up)) < 0.0:
			pts.reverse()
			n = -n
		mi = self._mat_idx(mat_key)
		# The rim is chamfered, so a plate catches the light along its edge.
		mid = sum(pts, Vector()) / len(pts)
		cut = min(thick * 0.5, 0.004)
		rings = [
			[p + (mid - p).normalized() * cut for p in pts],
			[p - n * cut for p in pts],
			[p - n * thick for p in pts],
		]
		vs = [[self.bm.verts.new(self._local(p)) for p in ring] for ring in rings]
		faces = [self.bm.faces.new(vs[0]), self.bm.faces.new(list(reversed(vs[2])))]
		k = len(pts)
		for a, b in ((0, 1), (1, 2)):
			for i in range(k):
				j = (i + 1) % k
				faces.append(self.bm.faces.new((vs[a][i], vs[b][i], vs[b][j], vs[a][j])))
		for f in faces:
			f.material_index = mi
			f.smooth = False

	@staticmethod
	def normal(pts: list) -> Vector:
		n = Vector()
		for i, p in enumerate(pts):
			n += Vector(p).cross(Vector(pts[(i + 1) % len(pts)]))
		return n.normalized()

	def solid(self, faces: list, mat_key: str) -> None:
		"""The dark hull under the plates, from its faces."""
		mi = self._mat_idx(mat_key)
		for pts in faces:
			f = self.bm.faces.new([self.bm.verts.new(self._local(p)) for p in pts])
			f.material_index = mi
			f.smooth = False

	def clad(self, pts: list, mat_key: str, out, gap: float = 0.008, lift: float = 0.010) -> None:
		"""A plate over the hull's face `pts`: drawn in by `gap` along every
		edge, its corners as they fall, standing `lift` proud."""
		pts = [Vector(p) for p in pts]
		n = self.normal(pts)
		if n.dot(Vector(out)) < 0.0:
			pts.reverse()
			n = -n
		k = len(pts)
		inner = []
		for i in range(k):
			before = (pts[i] - pts[i - 1]).normalized()
			after = (pts[(i + 1) % k] - pts[i]).normalized()
			into_a = n.cross(before)
			into_b = n.cross(after)
			way = (into_a + into_b)
			way.normalize()
			reach = gap / max(way.dot(into_a), 0.35)
			inner.append(pts[i] + way * reach + n * lift)
		self.slab(inner, lift + 0.004, mat_key, n)

	def both(self, pts: list) -> list:
		return [[Vector((p[0] * s, p[1], p[2])) for p in pts] for s in (1.0, -1.0)]

	def lathe(self, profile: list, axle: Vector, mat_key: str, segs: int = 40) -> None:
		"""Turns a closed (x, radius) profile about the axle."""
		rings = []
		for i in range(segs + 1):
			a = TAU * i / segs
			rings.append([Vector((x, axle.y + math.cos(a) * r, axle.z + math.sin(a) * r)) for x, r in profile])
		self.add_loft(rings, mat_key, closed_u=True, cap_ends=False)

	def finish(self) -> bpy.types.Object:
		"""Soft only across shallow angles, so turned parts are round and
		plates stay flat."""
		bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts[:], dist=0.00002)
		for e in self.bm.edges:
			e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(PI) < math.radians(32.0)
		return self.build()


# ----------------------------------------------------------------- wheels

def build_front_wheel() -> bpy.types.Object:
	pb = Plates("Wheel_Front", FRONT_AXLE)
	c = FRONT_AXLE
	_tyre(pb, c, 0.125, 0.255)
	# Rim, five broad flat spokes and the hub.
	pb.lathe([(-0.045, 0.258), (0.045, 0.258), (0.045, 0.232), (0.026, 0.222), (-0.026, 0.222), (-0.045, 0.232)], c, "gunmetal")
	for i in range(5):
		a = TAU * i / 5.0 + 0.3
		along = Vector((0.0, math.cos(a), math.sin(a)))
		pb.add_strut(c + along * 0.045, c + along * 0.230, 0.026, 0.017, "gunmetal", segs=6)
	pb.add_cyl(0.056, 0.056, 0.11, c, "gunmetal", rot=(0, PI * 0.5, 0), segs=20)
	pb.add_cyl(0.026, 0.026, 0.128, c, "steel", rot=(0, PI * 0.5, 0), segs=12)
	# A wide brake ring on each side, drilled round.
	for side in (-1.0, 1.0):
		x = side * 0.050
		pb.lathe([(x - 0.003, 0.185), (x + 0.003, 0.185), (x + 0.003, 0.125), (x - 0.003, 0.125)], c, "steel")
		for i in range(12):
			a = TAU * i / 12.0
			pb.add_cyl(0.008, 0.008, 0.008, c + Vector((x, math.cos(a) * 0.155, math.sin(a) * 0.155)),
					"rubber", rot=(0, PI * 0.5, 0), segs=6)
		for i in range(5):
			a = TAU * i / 5.0
			pb.add_strut(c + Vector((x, math.cos(a) * 0.05, math.sin(a) * 0.05)),
					c + Vector((x, math.cos(a + 0.3) * 0.128, math.sin(a + 0.3) * 0.128)), 0.008, 0.007, "gunmetal", segs=5)
	return pb.finish()


def build_back_wheel() -> bpy.types.Object:
	pb = Plates("Wheel_Back", REAR_AXLE)
	c = REAR_AXLE
	_tyre(pb, c, 0.185, 0.262)
	# A solid plate each side, dished to the hub, a ring of bolts and three
	# round holes: what shows that it turns.
	pb.lathe([(-0.072, 0.266), (0.072, 0.266), (0.076, 0.244), (0.062, 0.236), (0.050, 0.120), (0.066, 0.098), (0.066, 0.0),
			(-0.066, 0.0), (-0.066, 0.098), (-0.050, 0.120), (-0.062, 0.236), (-0.076, 0.244)], c, "gunmetal")
	for side in (-1.0, 1.0):
		turn = (0, PI * 0.5, 0)
		pb.add_cyl(0.046, 0.046, 0.020, c + Vector((side * 0.074, 0, 0)), "steel", rot=turn, segs=18)
		for i in range(8):
			a = TAU * i / 8.0
			pb.add_cyl(0.007, 0.007, 0.010, c + Vector((side * 0.068, math.cos(a) * 0.075, math.sin(a) * 0.075)),
					"steel", rot=turn, segs=6)
		for i in range(3):
			a = TAU * i / 3.0 + 0.5
			at = c + Vector((side * 0.057, math.cos(a) * 0.180, math.sin(a) * 0.180))
			pb.add_cyl(0.030, 0.030, 0.012, at, "rubber", rot=turn, segs=16)
		for i in range(12):
			a = TAU * i / 12.0
			pb.add_cyl(0.005, 0.005, 0.010, c + Vector((side * 0.068, math.cos(a) * 0.228, math.sin(a) * 0.228)),
					"steel", rot=turn, segs=6)
	return pb.finish()


def _tyre(pb: Plates, c: Vector, wide: float, rim: float) -> None:
	"""A road slick: a round crown with three rain grooves cut in it."""
	hw = wide * 0.5
	outer = []
	steps = 14
	for i in range(steps + 1):
		a = PI * i / steps
		x = math.cos(a) * hw
		r = rim + 0.012 + (WHEEL_R - rim - 0.012) * math.sin(a) ** 0.72
		outer.append((x, r))
	pb.lathe(outer + [(-hw * 0.72, rim - 0.008), (hw * 0.72, rim - 0.008)], c, "rubber", segs=48)
	for x in (-hw * 0.42, 0.0, hw * 0.42):
		r = rim + 0.012 + (WHEEL_R - rim - 0.012) * math.sin(math.acos(x / hw)) ** 0.72
		pb.lathe([(x - 0.003, r + 0.0004), (x + 0.003, r + 0.0004), (x + 0.003, r - 0.004), (x - 0.003, r - 0.004)], c, "gunmetal", segs=48)


# ----------------------------------------------------------------- the bars

def build_bars() -> bpy.types.Object:
	pb = Plates("ForkBars")
	pb.add_strut(STEM + Vector((0, 0.02, -0.06)), STEM + Vector((0, -0.01, 0.045)), 0.026, 0.024, "gunmetal", segs=14)
	pb.add_box((0.17, 0.060, 0.022), STEM + Vector((0, -0.006, 0.036)), "gunmetal", rot=(0.35, 0, 0), bevel=0.004)
	for s in (1.0, -1.0):
		root = STEM + Vector((s * 0.075, -0.004, 0.034))
		tip = Vector((s * (GRIP_POS.x + 0.056), GRIP_POS.y - 0.024, GRIP_POS.z - 0.004))
		inner = Vector((s * (GRIP_POS.x - 0.100), GRIP_POS.y + 0.024, GRIP_POS.z + 0.003))
		pb.add_strut(root, inner, 0.015, 0.013, "gunmetal", segs=10)
		pb.add_strut(inner, tip, 0.0125, 0.0125, "steel", segs=10)
		pb.add_strut(inner, tip, 0.019, 0.019, "rubber", segs=12)
		pb.add_strut(tip, tip + (tip - inner).normalized() * 0.018, 0.020, 0.017, "gunmetal", segs=12)
		# Switch block and lever.
		pb.add_box((0.036, 0.034, 0.032), inner + Vector((-s * 0.020, 0.0, 0.002)), "gunmetal", rot=(0, 0, -s * 0.3), bevel=0.004)
		pb.add_tube_path([
			inner + Vector((-s * 0.010, 0.026, 0.0)),
			inner + Vector((s * 0.050, 0.040, -0.004)),
			inner + Vector((s * 0.118, 0.014, -0.010)),
		], [0.007, 0.006, 0.006], "steel", segs=6)
	return pb.finish()


# ----------------------------------------------------------------- the body

def build_fairing() -> bpy.types.Object:
	"""The big faceted fairing: two flanks of flat plates round a dark core."""
	pb = Plates("BodyFairing")
	# One flank's corners, (x, y, z), on the right; the left mirrors it.
	nose_t = (0.150, 0.72, 0.835)
	nose_b = (0.165, 0.60, 0.660)
	lip = (0.150, 0.50, 0.330)
	chin = (0.105, 0.42, 0.170)
	keel = (0.105, -0.12, 0.170)
	heel = (0.150, -0.26, 0.320)
	waist = (0.165, -0.04, 0.600)
	hip = (0.160, 0.10, 0.800)
	brow = (0.175, 0.40, 0.905)
	ridge_f = (0.232, 0.42, 0.560)
	ridge_m = (0.226, 0.12, 0.520)
	low_f = (0.200, 0.36, 0.300)
	low_b = (0.196, -0.04, 0.310)
	panels = [
		([nose_t, nose_b, ridge_f, brow], "sand"),
		([brow, ridge_f, ridge_m, hip], "sand"),
		([hip, ridge_m, waist], "sand"),
		([nose_b, lip, low_f, ridge_f], "olive"),
		([ridge_f, low_f, low_b, ridge_m], "sand"),
		([ridge_m, low_b, heel, waist], "sand"),
		([lip, chin, low_f], "sand"),
		([low_f, chin, keel, low_b], "olive"),
		([low_b, keel, heel], "gunmetal"),
	]
	for s in (1.0, -1.0):
		for pts, key in panels:
			face = [Vector((p[0] * s, p[1], p[2])) for p in pts]
			if len(face) == 4:
				# Four corners off one plane fold along the shorter way across.
				a = (face[0] - face[2]).length
				b = (face[1] - face[3]).length
				tris = [[face[0], face[1], face[2]], [face[0], face[2], face[3]]] if a < b \
						else [[face[0], face[1], face[3]], [face[1], face[2], face[3]]]
				pb.solid(tris, "gunmetal")
			else:
				pb.solid([face], "gunmetal")
			pb.clad(_flat(face), key, (s, 0, 0), gap=0.007, lift=0.012)
	# The core closes the two flanks: the intake behind the front wheel, the
	# belly, the back and the top.
	rim = [nose_t, nose_b, lip, chin, keel, heel, waist, hip, brow]
	for i, p in enumerate(rim):
		q = rim[(i + 1) % len(rim)]
		pb.solid([[p, q, (-q[0], q[1], q[2]), (-p[0], p[1], p[2])]], "gunmetal")
	# Intake slats across the front.
	for k in range(5):
		t = 0.16 + k * 0.17
		at = Vector(nose_b).lerp(Vector(lip), t)
		pb.add_box((0.27, 0.026, 0.010), Vector((0, at.y + 0.004, at.z)), "steel", rot=(0.5, 0, 0))
	# A long vent cut in each flank, and a white line under it.
	for s in (1.0, -1.0):
		a = Vector((s * 0.212, 0.33, 0.735))
		b = Vector((s * 0.208, 0.14, 0.690))
		out = Vector((s * 0.97, 0.0, 0.25))
		pb.slab(_strip(a, b, 0.024, out, 0.017), 0.012, "rubber", out)
	return pb.finish()


def _flat(pts: list) -> list:
	"""`pts` pressed onto the plane that fits them."""
	n = Plates.normal(pts)
	mid = sum(pts, Vector()) / len(pts)
	return [p - n * (p - mid).dot(n) for p in pts]


def _strip(a: Vector, b: Vector, wide: float, out: Vector, lift: float) -> list:
	"""A long thin plate from `a` to `b`, its ends cut on a slant."""
	along = (b - a).normalized()
	across = out.cross(along).normalized() * (wide * 0.5)
	up = out.normalized() * lift
	slant = along * wide * 0.6
	return [a + across + up + slant, a - across + up, b - across + up - slant, b + across + up]


def build_cowl() -> bpy.types.Object:
	"""The beak over the front wheel, the tank behind it and the light line."""
	pb = Plates("BodyCowl")
	# Sections nose to tank: (y, half width, z of the deck, z of the edge,
	# z of the underside, share of the width the deck keeps).
	secs = [
		(1.000, 0.070, 0.842, 0.818, 0.796, 0.70),
		(0.800, 0.150, 0.920, 0.858, 0.800, 0.62),
		(0.560, 0.186, 0.962, 0.900, 0.810, 0.60),
		(0.300, 0.190, 0.968, 0.900, 0.780, 0.58),
		(0.080, 0.150, 0.912, 0.845, 0.740, 0.62),
		(-0.110, 0.105, 0.822, 0.780, 0.700, 0.70),
	]

	def ring(sec):
		y, hw, top, edge, bot, keep = sec
		return [Vector((hw * keep, y, top)), Vector((hw, y, edge)), Vector((hw * 0.72, y, bot)),
				Vector((-hw * 0.72, y, bot)), Vector((-hw, y, edge)), Vector((-hw * keep, y, top))]

	rings = [ring(s) for s in secs]
	for a, b in zip(rings, rings[1:]):
		for i in range(6):
			j = (i + 1) % 6
			pb.solid([[a[i], a[j], b[j], b[i]]], "gunmetal")
	pb.solid([rings[0], list(reversed(rings[-1]))], "gunmetal")
	for k, (a, b) in enumerate(zip(rings, rings[1:])):
		out_y = 0.2 if k < 2 else -0.1
		if k != 2:  # Under the bars the deck stays dark.
			pb.clad(_flat([a[0], b[0], b[5], a[5]]), "sand", (0, out_y, 1), gap=0.005, lift=0.009)
		for i, j, s in ((0, 1, 1.0), (5, 4, -1.0)):
			pb.clad(_flat([a[i], a[j], b[j], b[i]]), "sand", (s, 0, 0.6), gap=0.005, lift=0.009)
		for i, j, s in ((1, 2, 1.0), (4, 3, -1.0)):
			if k < 2:
				pb.clad(_flat([a[i], a[j], b[j], b[i]]), "sand" if k else "olive", (s, 0, -0.5), gap=0.005, lift=0.007)
	# The light line: one thin bar across the nose, running back down each side.
	pb.add_box((0.118, 0.012, 0.012), Vector((0, 1.004, 0.812)), "light")
	for s in (1.0, -1.0):
		a = Vector((s * 0.068, 1.000, 0.813))
		b = Vector((s * 0.140, 0.835, 0.838))
		out = Vector((s * 0.9, 0.4, -0.15))
		pb.slab(_strip(a, b, 0.013, out, 0.013), 0.010, "light", out)
	# The dash, tipped up at the rider.
	pb.add_box((0.150, 0.100, 0.018), Vector((0, 0.605, 0.985)), "gunmetal", rot=(0.55, 0, 0), bevel=0.004)
	pb.add_box((0.084, 0.005, 0.004), Vector((0, 0.600, 0.9925)), "light", rot=(0.55, 0, 0))
	# The charge cap on the tank.
	pb.add_cyl(0.040, 0.044, 0.014, Vector((0, 0.19, 0.952)), "gunmetal", rot=(0.25, 0, 0), segs=16)
	pb.add_box((0.050, 0.012, 0.008), Vector((0, 0.19, 0.962)), "orange", rot=(0.25, 0, 0))
	return pb.finish()


def build_screen() -> bpy.types.Object:
	"""The low screen: three flat panes in a thin dark frame."""
	pb = Plates("BodyScreen")
	foot = [(0.150, 0.690, 0.905), (0.092, 0.800, 0.930), (-0.092, 0.800, 0.930), (-0.150, 0.690, 0.905)]
	head = [(0.112, 0.560, 1.060), (0.070, 0.600, 1.092), (-0.070, 0.600, 1.092), (-0.112, 0.560, 1.060)]
	for i in range(3):
		pts = [foot[i], foot[i + 1], head[i + 1], head[i]]
		pb.slab(_flat([Vector(p) for p in pts]), 0.004, "glass", (1.0 - i, 0.6, 0.6))
	for i in range(3):
		pb.add_strut(foot[i], foot[i + 1], 0.006, 0.006, "gunmetal", segs=6)
	return pb.finish()


def build_frame() -> bpy.types.Object:
	"""What carries it: the spar down each side, the motor, the arms, the
	subframe, the pegs and the shock."""
	pb = Plates("BodyFrame")
	for s in (1.0, -1.0):
		# The spar: from the stem down past the knee to the motor.
		a = Vector((s * 0.200, 0.44, 0.905))
		b = Vector((s * 0.192, 0.06, 0.700))
		d = Vector((s * 0.176, -0.17, 0.500))
		for p, q in ((a, b), (b, d)):
			out = Vector((s, 0, 0.1))
			pb.slab(_strip(p, q, 0.072, out, 0.012), 0.040, "gunmetal", out)
		pb.add_cyl(0.026, 0.026, 0.020, b + Vector((s * 0.010, 0, 0)), "steel", rot=(0, PI * 0.5, 0), segs=12)
		# The motor's round case and its cover.
		at = Vector((s * 0.120, HUB_Y, 0.400))
		pb.add_cyl(0.148, 0.148, 0.110, at, "gunmetal", rot=(0, PI * 0.5, 0), segs=28)
		pb.add_cyl(0.112, 0.112, 0.014, at + Vector((s * 0.060, 0, 0)), "steel", rot=(0, PI * 0.5, 0), segs=28)
		pb.add_cyl(0.092, 0.092, 0.012, at + Vector((s * 0.068, 0, 0)), "gunmetal", rot=(0, PI * 0.5, 0), segs=28)
		for i in range(6):
			t = TAU * i / 6.0
			pb.add_cyl(0.009, 0.009, 0.010, at + Vector((s * 0.060, math.cos(t) * 0.128, math.sin(t) * 0.128)),
					"steel", rot=(0, PI * 0.5, 0), segs=6)
		# Subframe up to the seat and tail.
		pb.add_strut((s * 0.075, -0.26, 0.500), (s * 0.070, -0.70, 0.790), 0.015, 0.013, "gunmetal", segs=8)
		pb.add_strut((s * 0.080, -0.14, 0.560), (s * 0.075, -0.20, 0.770), 0.015, 0.014, "gunmetal", segs=8)
		# Peg: its hanger, the peg and a heel plate.
		peg = Vector((s * PEG_POS.x, PEG_POS.y, PEG_POS.z))
		pb.slab([(s * 0.180, -0.18, 0.450), (s * 0.180, -0.20, 0.330), (s * 0.180, -0.36, 0.325), (s * 0.180, -0.44, 0.420),
				(s * 0.180, -0.34, 0.480)], 0.016, "gunmetal", (s, 0, 0))
		pb.add_strut(peg + Vector((-s * 0.085, 0, -0.012)), peg + Vector((s * 0.050, 0, -0.012)), 0.013, 0.012, "steel", segs=10)
	pb.add_box((0.22, 0.24, 0.20), Vector((0, HUB_Y, 0.43)), "gunmetal", bevel=0.012)
	# The front arm, on the right alone: out of the chin, round the wheel and
	# back in to the hub. It never turns; the wheel turns inside it.
	arm = [(0.150, 0.40, 0.405), (0.176, 0.60, 0.415), (0.176, 0.86, 0.385), (0.140, 0.965, 0.370)]
	for p, q, h0, h1 in ((arm[0], arm[1], 0.120, 0.112), (arm[1], arm[2], 0.112, 0.086), (arm[2], arm[3], 0.086, 0.070)):
		_beam(pb, Vector(p), Vector(q), h0, h1, 0.036, "gunmetal")
	pb.clad([(0.194, 0.63, 0.448), (0.194, 0.84, 0.414), (0.194, 0.84, 0.362), (0.194, 0.63, 0.382)], "olive", (1, 0, 0), gap=0.004, lift=0.005)
	pb.add_cyl(0.044, 0.040, 0.080, Vector((0.125, AXLE_Y, WHEEL_R)), "gunmetal", rot=(0, PI * 0.5, 0), segs=18)
	pb.add_cyl(0.024, 0.024, 0.016, Vector((0.168, AXLE_Y, WHEEL_R)), "steel", rot=(0, PI * 0.5, 0), segs=6)
	# The rear arm, on the left alone, so the right shows the solid wheel.
	_beam(pb, Vector((-0.120, -0.24, 0.430)), Vector((-0.142, -0.62, 0.420)), 0.130, 0.100, 0.044, "gunmetal")
	_beam(pb, Vector((-0.142, -0.62, 0.420)), Vector((-0.142, -0.96, 0.372)), 0.100, 0.076, 0.044, "gunmetal")
	pb.clad([(-0.164, -0.60, 0.458), (-0.164, -0.86, 0.418), (-0.164, -0.86, 0.356), (-0.164, -0.60, 0.384)], "olive", (-1, 0, 0), gap=0.004, lift=0.005)
	pb.add_cyl(0.050, 0.050, 0.070, Vector((-0.120, -AXLE_Y, WHEEL_R)), "gunmetal", rot=(0, PI * 0.5, 0), segs=20)
	pb.add_cyl(0.026, 0.026, 0.014, Vector((-0.168, -AXLE_Y, WHEEL_R)), "steel", rot=(0, PI * 0.5, 0), segs=6)
	# The shock, laid back under the seat.
	top = Vector((0, -0.24, 0.720))
	low = Vector((0, -0.46, 0.520))
	pb.add_strut(top, low, 0.016, 0.016, "steel", segs=10)
	way = (low - top)
	for k in range(6):
		p = top + way * (0.14 + k * 0.13)
		pb.add_strut(p, p + way * 0.055, 0.036, 0.036, "gunmetal", segs=14)
	pb.add_box((0.24, 0.05, 0.06), low + Vector((-0.02, -0.01, -0.02)), "gunmetal", bevel=0.006)
	return pb.finish()


def _beam(pb: Plates, a: Vector, b: Vector, tall_a: float, tall_b: float, wide: float, key: str) -> None:
	"""A box beam that tapers in height, its long edges cut."""
	rings = []
	cut = 0.010
	for p, h in ((a, tall_a * 0.5), (b, tall_b * 0.5)):
		w = wide * 0.5
		rings.append([p + Vector((x, 0, z)) for x, z in (
				(w - cut, h), (w, h - cut), (w, -h + cut), (w - cut, -h), (-w + cut, -h), (-w, -h + cut), (-w, h - cut), (-w + cut, h))])
	faces = [[rings[0][i], rings[0][(i + 1) % 8], rings[1][(i + 1) % 8], rings[1][i]] for i in range(8)]
	pb.solid(faces + [rings[0], list(reversed(rings[1]))], key)


def build_calipers() -> bpy.types.Object:
	"""The orange brakes: on the front arm and the rear one."""
	pb = Plates("BodyBrakes")
	for a, wide in ((2.05, 0.074), (2.35, 0.074)):
		at = FRONT_AXLE + Vector((0.080, math.cos(a) * 0.160, math.sin(a) * 0.160))
		pb.add_box((0.044, wide, 0.054), at, "orange", rot=(a - PI * 0.5, 0, 0), bevel=0.006)
	pb.add_strut((0.112, 0.86, 0.500), (0.150, 0.80, 0.420), 0.012, 0.014, "gunmetal", segs=8)
	return pb.finish()


def build_seat() -> bpy.types.Object:
	"""The seat pad, the tail thrown up behind it and its orange handle."""
	pb = Plates("BodySeat")
	# The pad: dished where the rider sits, (y, half width, top, bottom).
	pad = [(-0.120, 0.080, 0.822, 0.765), (-0.220, 0.122, 0.800, 0.745), (-0.420, 0.128, 0.800, 0.745), (-0.520, 0.110, 0.842, 0.770)]
	rings = []
	for y, hw, top, bot in pad:
		rings.append([Vector((hw * 0.78, y, top)), Vector((hw, y, top - 0.022)), Vector((hw * 0.9, y, bot)),
				Vector((-hw * 0.9, y, bot)), Vector((-hw, y, top - 0.022)), Vector((-hw * 0.78, y, top))])
	pb.add_loft(rings, "rubber", closed_u=True, cap_ends=True)
	# The tail: a blade that lifts and narrows.
	secs = [(-0.480, 0.128, 0.858, 0.812, 0.752), (-0.720, 0.104, 0.918, 0.876, 0.812), (-1.000, 0.052, 0.978, 0.954, 0.926)]
	hull = []
	for y, hw, top, edge, bot in secs:
		hull.append([Vector((hw * 0.55, y, top)), Vector((hw, y, edge)), Vector((hw * 0.6, y, bot)),
				Vector((-hw * 0.6, y, bot)), Vector((-hw, y, edge)), Vector((-hw * 0.55, y, top))])
	for a, b in zip(hull, hull[1:]):
		for i in range(6):
			j = (i + 1) % 6
			pb.solid([[a[i], a[j], b[j], b[i]]], "gunmetal")
			out = [(1, 0, 0.6), (1, 0, -0.5), (0, 0, -1), (-1, 0, -0.5), (-1, 0, 0.6), (0, 0, 1)][i]
			if i != 2:
				pb.clad(_flat([a[i], a[j], b[j], b[i]]), "sand", out, gap=0.005, lift=0.008)
	pb.solid([hull[0], list(reversed(hull[-1]))], "gunmetal")
	# Tail light: one thin red bar.
	pb.add_box((0.082, 0.012, 0.012), Vector((0, -1.006, 0.946)), "tail")
	# The handle: a flat orange hoop off the end of the tail.
	pb.add_tube_path([
		Vector((0.070, -0.800, 0.915)), Vector((0.072, -0.940, 0.998)), Vector((0.058, -1.055, 1.030)),
		Vector((-0.058, -1.055, 1.030)), Vector((-0.072, -0.940, 0.998)), Vector((-0.070, -0.800, 0.915)),
	], 0.012, "orange", segs=8)
	return pb.finish()


def build_comet() -> list[bpy.types.Object]:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bikekit._MAT_CACHE.clear()
	PartBuilder.materials = get_materials
	objs = [build_front_wheel(), build_back_wheel(), build_bars(), build_fairing(), build_cowl(),
			build_screen(), build_frame(), build_calipers(), build_seat()]
	bikekit.report("Verge_Comet", objs)
	return objs


def main() -> None:
	a = bikekit.parse_args()
	objs = build_comet()
	if a.get("export"):
		bikekit.export_glb("Verge_Comet", objs, a["export"])
	if a.get("out"):
		bikekit.render_turnaround("comet", a["out"], samples=int(a.get("samples", 32)))


main()
