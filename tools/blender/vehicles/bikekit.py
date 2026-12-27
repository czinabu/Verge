"""What the bike models built in Blender share: materials from the game's own
CC0 maps, a mesh builder that gathers a part's pieces into one object, the
turnaround render and the `.glb` export.

A model is a script beside this one (`scrapper.py`, `comet.py`) that sets
`PartBuilder.materials` to its own palette, builds its parts and hands them to
`report`, `export_glb` and `render_turnaround`. Blender's +X is the bike's right,
+Y its nose (-Z in Godot) and +Z up.
"""

import json
import math
import os
import struct
import sys
import tempfile

import bpy
import bmesh  # After bpy: the pip module only knows it once Blender is up.
import numpy as np
from mathutils import Euler, Matrix, Vector

PI = math.pi
TAU = PI * 2.0

# Repo root (`tools/blender/vehicles/bikekit.py` -> 3 levels up)
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
TEX_DIR = os.path.join(ROOT, "assets", "textures")


def parse_args() -> dict:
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


# ----------------------------------------------------------------- materials

_MAT_CACHE = {}


def _load_image(rel_path: str, colorspace: str) -> bpy.types.Image | None:
	path = os.path.join(TEX_DIR, rel_path)
	if not os.path.isfile(path):
		return None
	name = "tex_" + rel_path.replace("\\", "_").replace("/", "_")
	img = bpy.data.images.get(name)
	if img is None:
		img = bpy.data.images.load(path, check_existing=True)
		img.name = name
	try:
		img.colorspace_settings.name = colorspace
	except Exception:
		pass
	return img


def _pbr_mat(name: str, folder: str, tint=None, rough_fallback=0.5, metal_fallback=0.4,
		uv_scale: float = 2.5, emit=None, emit_strength: float = 0.0,
		alpha: float = 1.0) -> bpy.types.Material:
	if name in _MAT_CACHE:
		return _MAT_CACHE[name]
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	nt = mat.node_tree
	nt.nodes.clear()

	out = nt.nodes.new("ShaderNodeOutputMaterial")
	bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
	nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

	tc = nt.nodes.new("ShaderNodeTexCoord")
	mp = nt.nodes.new("ShaderNodeMapping")
	mp.inputs["Scale"].default_value = (uv_scale, uv_scale, uv_scale)
	nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])

	color_img = _load_image(os.path.join(folder, "Color.png"), "sRGB") \
			or _load_image(os.path.join(folder, "Color.jpg"), "sRGB")
	if color_img is not None:
		tex_c = nt.nodes.new("ShaderNodeTexImage")
		tex_c.image = color_img
		nt.links.new(mp.outputs["Vector"], tex_c.inputs["Vector"])
		if tint is not None:
			mix = nt.nodes.new("ShaderNodeMix")
			mix.data_type = "RGBA"
			mix.blend_type = "MULTIPLY"
			mix.inputs["Factor"].default_value = 0.94
			mix.inputs[7].default_value = (*tint, 1.0)
			nt.links.new(tex_c.outputs["Color"], mix.inputs[6])
			nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
		else:
			nt.links.new(tex_c.outputs["Color"], bsdf.inputs["Base Color"])
	elif tint is not None:
		bsdf.inputs["Base Color"].default_value = (*tint, 1.0)

	norm_img = _load_image(os.path.join(folder, "NormalGL.png"), "Non-Color") \
			or _load_image(os.path.join(folder, "NormalGL.jpg"), "Non-Color")
	if norm_img is not None:
		tex_n = nt.nodes.new("ShaderNodeTexImage")
		tex_n.image = norm_img
		nt.links.new(mp.outputs["Vector"], tex_n.inputs["Vector"])
		nm = nt.nodes.new("ShaderNodeNormalMap")
		nm.inputs["Strength"].default_value = 0.7
		nt.links.new(tex_n.outputs["Color"], nm.inputs["Color"])
		nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])

	orm_img = _load_image(os.path.join(folder, "ORM.png"), "Non-Color")
	rough_img = _load_image(os.path.join(folder, "Roughness.jpg"), "Non-Color") \
			or _load_image(os.path.join(folder, "Roughness.png"), "Non-Color")
	if orm_img is not None:
		tex_orm = nt.nodes.new("ShaderNodeTexImage")
		tex_orm.image = orm_img
		nt.links.new(mp.outputs["Vector"], tex_orm.inputs["Vector"])
		sep = nt.nodes.new("ShaderNodeSeparateColor")
		nt.links.new(tex_orm.outputs["Color"], sep.inputs["Color"])
		nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
		nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
	elif rough_img is not None:
		tex_r = nt.nodes.new("ShaderNodeTexImage")
		tex_r.image = rough_img
		nt.links.new(mp.outputs["Vector"], tex_r.inputs["Vector"])
		nt.links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])
		bsdf.inputs["Metallic"].default_value = metal_fallback
	else:
		bsdf.inputs["Roughness"].default_value = rough_fallback
		bsdf.inputs["Metallic"].default_value = metal_fallback

	if emit is not None and emit_strength > 0.0:
		bsdf.inputs["Emission Color"].default_value = (*emit, 1.0)
		bsdf.inputs["Emission Strength"].default_value = emit_strength
	if alpha < 1.0:
		bsdf.inputs["Alpha"].default_value = alpha
		if hasattr(mat, "blend_method"):
			mat.blend_method = "BLEND"

	_MAT_CACHE[name] = mat
	return mat


def _solid_mat(name: str, color, metal: float, rough: float,
		emit=None, emit_strength: float = 0.0, alpha: float = 1.0) -> bpy.types.Material:
	if name in _MAT_CACHE:
		return _MAT_CACHE[name]
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	bsdf = mat.node_tree.nodes["Principled BSDF"]
	bsdf.inputs["Base Color"].default_value = (*color, 1.0)
	bsdf.inputs["Metallic"].default_value = metal
	bsdf.inputs["Roughness"].default_value = rough
	if emit is not None and emit_strength > 0.0:
		bsdf.inputs["Emission Color"].default_value = (*emit, 1.0)
		bsdf.inputs["Emission Strength"].default_value = emit_strength
	if alpha < 1.0:
		bsdf.inputs["Alpha"].default_value = alpha
		if hasattr(mat, "blend_method"):
			mat.blend_method = "BLEND"
	_MAT_CACHE[name] = mat
	return mat


def _paint(name: str, srgb: tuple, grain_of: str, uv_scale: float, chips: float = -1.0) -> bpy.types.Material:
	"""One of the game's own surfaces (`assets/textures/gear/<grain_of>`) in one
	flat colour. The colour is painted here, not left to a tint: a tint never
	reaches the `.glb`, and could not be lighter than the grey map under it.
	With dust, and with `chips` at 0 a few chips down to primer (more above)."""
	mat = _pbr_mat(name, os.path.join("gear", grain_of), uv_scale=uv_scale)
	src = _load_image(os.path.join("gear", grain_of, "Color.png"), "sRGB")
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


# ----------------------------------------------------------------- mesh builder

class PartBuilder:
	"""Accumulates geometry cleanly into one multi-material BMesh object."""

	# The model's palette, set by its script: () -> {key: material}.
	materials = None

	def __init__(self, name: str, origin: Vector = Vector((0, 0, 0))):
		self.name = name
		self.origin = Vector(origin)
		self.bm = bmesh.new()
		self.mats: list[str] = []

	def _mat_idx(self, mat_key: str) -> int:
		if mat_key not in self.mats:
			self.mats.append(mat_key)
		return self.mats.index(mat_key)

	def _local(self, p) -> Vector:
		return Vector(p) - self.origin

	def add_face(self, pts: list, mat_key: str) -> None:
		mi = self._mat_idx(mat_key)
		verts = [self.bm.verts.new(self._local(p)) for p in pts]
		f = self.bm.faces.new(verts)
		f.material_index = mi
		f.smooth = True

	def _assign_mat(self, faces: list, mat_key: str, smooth: bool = True) -> None:
		mi = self._mat_idx(mat_key)
		for f in faces:
			f.material_index = mi
			f.smooth = smooth

	def add_box(self, size, center, mat_key: str, rot=(0.0, 0.0, 0.0),
			bevel: float = 0.0) -> None:
		res = bmesh.ops.create_cube(self.bm, size=1.0)
		verts = res["verts"]
		mat_xf = Matrix.Translation(self._local(center)) @ \
				Euler(rot, "XYZ").to_matrix().to_4x4() @ \
				Matrix.Diagonal((size[0], size[1], size[2], 1.0))
		bmesh.ops.transform(self.bm, matrix=mat_xf, verts=verts)
		vset = set(verts)
		faces = [f for f in self.bm.faces if all(v in vset for v in f.verts)]
		if bevel > 0.0:
			edges = list({e for f in faces for e in f.edges})
			bev = bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=2,
					affect="EDGES", clamp_overlap=True)
			bverts = set(bev.get("verts", [])) | vset
			faces = [f for f in self.bm.faces if all(v in bverts for v in f.verts)]
		self._assign_mat(faces, mat_key, smooth=(bevel > 0.0))

	def add_cyl(self, r1: float, r2: float, length: float, center, mat_key: str,
			rot=(0.0, 0.0, 0.0), segs: int = 16, cap: bool = True) -> None:
		res = bmesh.ops.create_cone(self.bm, cap_ends=cap, cap_tris=False,
				segments=segs, radius1=r1, radius2=r2, depth=length)
		verts = res["verts"]
		mat_xf = Matrix.Translation(self._local(center)) @ \
				Euler(rot, "XYZ").to_matrix().to_4x4()
		bmesh.ops.transform(self.bm, matrix=mat_xf, verts=verts)
		vset = set(verts)
		faces = [f for f in self.bm.faces if all(v in vset for v in f.verts)]
		self._assign_mat(faces, mat_key, smooth=True)

	def add_strut(self, a, b, radius_a: float, radius_b: float, mat_key: str,
			segs: int = 12, cap: bool = True) -> None:
		va = Vector(a)
		vb = Vector(b)
		d = vb - va
		L = d.length
		if L < 1e-6:
			return
		mid = (va + vb) * 0.5
		q = Vector((0, 0, 1)).rotation_difference(d.normalized())
		res = bmesh.ops.create_cone(self.bm, cap_ends=cap, cap_tris=False,
				segments=segs, radius1=radius_a, radius2=radius_b, depth=L)
		verts = res["verts"]
		mat_xf = Matrix.Translation(self._local(mid)) @ q.to_matrix().to_4x4()
		bmesh.ops.transform(self.bm, matrix=mat_xf, verts=verts)
		vset = set(verts)
		faces = [f for f in self.bm.faces if all(v in vset for v in f.verts)]
		self._assign_mat(faces, mat_key, smooth=True)

	def add_tube_path(self, points: list[Vector], radii, mat_key: str,
			segs: int = 12, cap: bool = True) -> None:
		"""Sweeps a circular tube smoothly along a polyline of 3D points."""
		n = len(points)
		if n < 2:
			return
		mi = self._mat_idx(mat_key)
		rings = []
		prev_x = Vector((1, 0, 0))
		for i, p in enumerate(points):
			if i == 0:
				t = (points[1] - points[0]).normalized()
			elif i == n - 1:
				t = (points[-1] - points[-2]).normalized()
			else:
				t1 = (points[i] - points[i - 1]).normalized()
				t2 = (points[i + 1] - points[i]).normalized()
				t = (t1 + t2).normalized()
				if t.length < 1e-5:
					t = t1
			# Parallel transport orthogonal frame
			x = prev_x - t * prev_x.dot(t)
			if x.length < 1e-5:
				ref = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
				x = t.cross(ref).normalized()
			else:
				x.normalize()
			y = t.cross(x).normalized()
			prev_x = x
			r = radii[i] if isinstance(radii, (list, tuple)) else radii
			ring = []
			lp = self._local(p)
			for s in range(segs):
				ang = TAU * s / segs
				v = lp + (x * math.cos(ang) + y * math.sin(ang)) * r
				ring.append(self.bm.verts.new(v))
			rings.append(ring)

		for i in range(n - 1):
			r0, r1 = rings[i], rings[i + 1]
			for s in range(segs):
				s1 = (s + 1) % segs
				f = self.bm.faces.new((r0[s], r0[s1], r1[s1], r1[s]))
				f.material_index = mi
				f.smooth = True
		if cap:
			f0 = self.bm.faces.new(list(reversed(rings[0])))
			f0.material_index = mi
			f0.smooth = False
			f1 = self.bm.faces.new(rings[-1])
			f1.material_index = mi
			f1.smooth = False

	def add_profile_x(self, outline: list, width: float, x_center: float, mat_key: str,
			bevel: float = 0.0, segs: int = 2) -> None:
		"""Extrudes a 2D (y, z) side profile along X centered at `x_center`."""
		hw = width * 0.5
		mi = self._mat_idx(mat_key)
		vs = [self.bm.verts.new(self._local((x_center - hw, y, z))) for y, z in outline]
		f = self.bm.faces.new(vs)
		ext = bmesh.ops.extrude_face_region(self.bm, geom=[f])
		moved = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
		bmesh.ops.translate(self.bm, verts=moved, vec=(width, 0, 0))
		vset = set(vs) | set(moved)
		faces = [fc for fc in self.bm.faces if all(v in vset for v in fc.verts)]
		bmesh.ops.recalc_face_normals(self.bm, faces=faces)
		if bevel > 0.0:
			edges = list({e for fc in faces for e in fc.edges})
			bev = bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=segs,
					affect="EDGES", clamp_overlap=True)
			bverts = set(bev.get("verts", [])) | vset
			faces = [fc for fc in self.bm.faces if all(v in bverts for v in fc.verts)]
		self._assign_mat(faces, mat_key, smooth=(bevel > 0.0))

	def add_loft(self, sections: list[list[Vector]], mat_key: str,
			closed_u: bool = True, cap_ends: bool = True, mirror_x: bool = False) -> None:
		"""Lofts a smooth shell across ordered rings of (x, y, z) points."""
		passes = [1.0, -1.0] if mirror_x else [1.0]
		mi = self._mat_idx(mat_key)
		for sx in passes:
			grid = []
			for sec in sections:
				row = [self.bm.verts.new(self._local((p[0] * sx, p[1], p[2]))) for p in sec]
				if sx < 0.0:
					row.reverse()
				grid.append(row)
			m = len(grid)
			k = len(grid[0])
			nu = k if closed_u else k - 1
			for i in range(m - 1):
				for j in range(nu):
					j1 = (j + 1) % k
					pts = (grid[i][j], grid[i][j1], grid[i + 1][j1], grid[i + 1][j])
					if len({v for v in pts}) >= 3:
						f = self.bm.faces.new(pts)
						f.material_index = mi
						f.smooth = True
			if cap_ends and closed_u:
				for end_ring, rev in ((grid[0], True), (grid[-1], False)):
					seq = list(reversed(end_ring)) if rev else end_ring
					f = self.bm.faces.new(seq)
					f.material_index = mi
					f.smooth = False

	def build(self, bevel: float = 0.0, uv_scale: float = 1.0) -> bpy.types.Object:
		bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
		# Box-project UVs from 3D world-scale coordinates so CC0 textures tile cleanly
		uv_layer = self.bm.loops.layers.uv.verify()
		for f in self.bm.faces:
			n = f.normal
			ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
			for loop in f.loops:
				co = loop.vert.co * uv_scale
				if ax >= ay and ax >= az:
					loop[uv_layer].uv = (co.y, co.z)
				elif ay >= ax and ay >= az:
					loop[uv_layer].uv = (co.x, co.z)
				else:
					loop[uv_layer].uv = (co.x, co.y)

		mesh = bpy.data.meshes.new(self.name)
		self.bm.normal_update()
		self.bm.to_mesh(mesh)
		self.bm.free()

		obj = bpy.data.objects.new(self.name, mesh)
		obj.location = self.origin
		bpy.context.scene.collection.objects.link(obj)
		mat_map = PartBuilder.materials()
		for mk in self.mats:
			obj.data.materials.append(mat_map[mk])

		if bevel > 0.0:
			bv = obj.modifiers.new("Bevel", "BEVEL")
			bv.width = bevel
			bv.segments = 2
			bv.limit_method = "ANGLE"
			bv.angle_limit = math.radians(38.0)
			bv.harden_normals = True
			bv.miter_outer = "MITER_ARC"
		wn = obj.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
		wn.keep_sharp = True
		return obj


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
			rings.append([Vector((axle.x + x, axle.y + math.cos(a) * r, axle.z + math.sin(a) * r)) for x, r in profile])
		self.add_loft(rings, mat_key, closed_u=True, cap_ends=False)

	def finish(self) -> bpy.types.Object:
		"""Soft only across shallow angles, so turned parts are round and
		plates stay flat."""
		bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts[:], dist=0.00002)
		for e in self.bm.edges:
			e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(PI) < math.radians(32.0)
		return self.build()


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


def _fold(pb: Plates, pts: list, key: str, out, back: str = "gunmetal", thick: float = 0.022,
		gap: float = 0.006, lift: float = 0.008) -> None:
	"""A wall of `back` with a plate of `key` on its outer face. Four corners
	off one plane fold along the shorter way across, so nothing twists."""
	pts = [Vector(p) for p in pts]
	faces = [pts]
	if len(pts) == 4 and abs((pts[3] - pts[0]).dot(Plates.normal(pts[:3]))) > 0.004:
		a, b, c, d = pts
		faces = [[a, b, c], [a, c, d]] if (a - c).length < (b - d).length else [[a, b, d], [b, c, d]]
	for face in faces:
		pb.slab(face, thick, back, out)
		if key:
			pb.clad(_flat(face), key, out, gap=gap, lift=lift)


def _bolts(pb: Plates, at: list, out, size: float = 0.008) -> None:
	way = Vector(out).normalized()
	for p in at:
		p = Vector(p)
		pb.add_strut(p, p + way * 0.007, size, size * 0.8, "steel", segs=6)


## Which way each side of `_shell` faces.
OUTS = [(1, 0, 0.7), (1, 0, -0.3), (0, 0, -1), (-1, 0, -0.3), (-1, 0, 0.7), (0, 0, 1)]


def _panel(pb: Plates, pts: list, key: str, out) -> None:
	"""One flat plate over a dark face that may bend a little under it."""
	pts = [Vector(p) for p in pts]
	if len(pts) == 4:
		a, b, c, d = pts
		pb.solid([[a, b, c], [a, c, d]] if (a - c).length < (b - d).length else [[a, b, d], [b, c, d]], "gunmetal")
	else:
		pb.solid([pts], "gunmetal")
	if key:
		pb.clad(_flat(pts), key, out, gap=0.005, lift=0.011)


def _shell(pb: Plates, secs: list, keys, under: str = "") -> None:
	"""A six-sided hull through `secs` (y, half width, top, shoulder, bottom,
	the share of the width its top keeps, and its bottom), front to back,
	plated by `keys(section, side)`; "" leaves it dark."""
	rings = [[Vector((hw * kt, y, t)), Vector((hw, y, e)), Vector((hw * kb, y, b)), Vector((-hw * kb, y, b)), Vector((-hw, y, e)), Vector((-hw * kt, y, t))]
			for y, hw, t, e, b, kt, kb in secs]
	for n, (a, b) in enumerate(zip(rings, rings[1:])):
		for i in range(6):
			j = (i + 1) % 6
			key = under if i == 2 else keys(n, {0: "top", 4: "top", 1: "low", 3: "low", 5: "deck"}[i])
			_panel(pb, [a[i], a[j], b[j], b[i]], key, OUTS[i])
	pb.solid([rings[0], list(reversed(rings[-1]))], "gunmetal")


def report(name: str, objs: list[bpy.types.Object]) -> None:
	"""Prints the model's evaluated triangles and bounds."""
	dg = bpy.context.evaluated_depsgraph_get()
	total_tris = 0
	sizes = []
	mn = Vector((1e9, 1e9, 1e9))
	mx = Vector((-1e9, -1e9, -1e9))
	for obj in objs:
		ev = obj.evaluated_get(dg)
		me = ev.to_mesh()
		me.calc_loop_triangles()
		total_tris += len(me.loop_triangles)
		sizes.append("%s %d" % (obj.name, len(me.loop_triangles)))
		for v in me.vertices:
			w = obj.matrix_world @ v.co
			mn.x = min(mn.x, w.x); mn.y = min(mn.y, w.y); mn.z = min(mn.z, w.z)
			mx.x = max(mx.x, w.x); mx.y = max(mx.y, w.y); mx.z = max(mx.z, w.z)
		ev.to_mesh_clear()
	print("%s: %d parts, %d evaluated triangles" % (name, len(objs), total_tris))
	print("  " + ", ".join(sizes))
	print("  bounds Blender: X[%.3f, %.3f] Y[%.3f, %.3f] Z[%.3f, %.3f]" % (mn.x, mx.x, mn.y, mx.y, mn.z, mx.z))


# ----------------------------------------------------------------- preview render

def render_turnaround(name: str, out_dir: str, samples: int = 32) -> None:
	os.makedirs(out_dir, exist_ok=True)
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = samples
	scene.cycles.use_denoising = True
	scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in scene.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
	scene.view_settings.look = "None"
	scene.render.resolution_x = 800
	scene.render.resolution_y = 600

	# Neutral studio world
	world = bpy.data.worlds.new("Studio")
	world.use_nodes = True
	bg = world.node_tree.nodes["Background"]
	bg.inputs["Color"].default_value = (0.28, 0.30, 0.33, 1.0)
	bg.inputs["Strength"].default_value = 0.75
	scene.world = world

	# Studio floor disc with subtle contact shadow
	bpy.ops.mesh.primitive_cylinder_add(radius=4.5, depth=0.05, location=(0, 0, -0.025), vertices=48)
	floor = bpy.context.active_object
	floor.name = "_StudioFloor"
	fmat = bpy.data.materials.new("_FloorMat")
	fmat.use_nodes = True
	fmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.22, 0.23, 0.25, 1.0)
	fmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.82
	floor.data.materials.append(fmat)

	# 3-point studio lighting
	def _light(kind, loc, target, energy, color=(1, 1, 1), size=2.5):
		ld = bpy.data.lights.new(kind, type="AREA" if kind != "SUN" else "SUN")
		ld.energy = energy
		ld.color = color
		if ld.type == "AREA":
			ld.size = size
		lo = bpy.data.objects.new(kind, ld)
		lo.location = loc
		lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
		scene.collection.objects.link(lo)

	focus = Vector((0.0, 0.0, 0.72))
	_light("Key", (2.6, 2.4, 3.2), focus, energy=380.0, color=(1.0, 0.96, 0.90), size=2.4)
	_light("Fill", (-3.0, 1.5, 1.8), focus, energy=160.0, color=(0.82, 0.90, 1.0), size=3.2)
	_light("Rim", (-1.8, -3.2, 2.6), focus, energy=260.0, color=(0.95, 0.98, 1.0), size=2.0)

	cam_d = bpy.data.cameras.new("Cam")
	cam_d.lens = 42.0
	cam = bpy.data.objects.new("Cam", cam_d)
	scene.collection.objects.link(cam)
	scene.camera = cam

	# 4 angles: Front-Right 3/4, Right Profile, Rear-Left 3/4, Front-Left 3/4
	views = [
		(2.55, 2.05, 1.35),
		(3.05, 0.0, 0.88),
		(-2.55, -2.15, 1.38),
		(-2.55, 2.05, 1.35),
	]
	tmp_shots = []
	for idx, loc in enumerate(views):
		cam.location = loc
		cam.rotation_euler = (focus - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
		p = os.path.join(tempfile.gettempdir(), "%s_view_%d.png" % (name, idx))
		scene.render.filepath = p
		bpy.ops.render.render(write_still=True)
		tmp_shots.append(p)

	sheet_path = os.path.join(out_dir, "%s_sheet.png" % name)
	try:
		from PIL import Image
		ims = [Image.open(p).convert("RGB") for p in tmp_shots]
		w, h = ims[0].size
		sheet = Image.new("RGB", (w * 2, h * 2))
		for i, im in enumerate(ims):
			sheet.paste(im, ((i % 2) * w, (i // 2) * h))
		sheet.save(sheet_path)
		print("Saved turnaround sheet: %s" % sheet_path)
	except ImportError:
		import shutil
		for i, p in enumerate(tmp_shots):
			shutil.copyfile(p, os.path.join(out_dir, "%s_%d.png" % (name, i)))
		print("PIL missing; saved individual shots to %s" % out_dir)

	# Clean studio helper objects before any GLB export
	for obj in list(bpy.data.objects):
		if obj.name.startswith("_Studio") or obj.type in ("LIGHT", "CAMERA"):
			bpy.data.objects.remove(obj, do_unlink=True)


def _strip_profiles(path: str) -> None:
	"""Takes the colour profile out of every JPEG packed in the `.glb`: Blender
	writes one, and Godot 4.7 cannot read a picture that carries it
	(`docs/systems/content-lint.md`)."""
	raw = open(path, "rb").read()
	size = struct.unpack("<I", raw[12:16])[0]
	doc = json.loads(raw[20:20 + size])
	data = raw[20 + size + 8:]
	pictures = {img["bufferView"] for img in doc.get("images", [])}
	out = bytearray()
	for i, view in enumerate(doc["bufferViews"]):
		at = view.get("byteOffset", 0)
		piece = data[at:at + view["byteLength"]]
		if i in pictures and piece[:2] == b"\xff\xd8":
			piece = _without_app2(piece)
		out += b"\0" * (-len(out) % 4)
		view["byteOffset"] = len(out)
		view["byteLength"] = len(piece)
		out += piece
	out += b"\0" * (-len(out) % 4)
	doc["buffers"][0]["byteLength"] = len(out)
	head = json.dumps(doc, separators=(",", ":")).encode()
	head += b" " * (-len(head) % 4)
	with open(path, "wb") as f:
		f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(head) + 8 + len(out)))
		f.write(struct.pack("<I4s", len(head), b"JSON") + head)
		f.write(struct.pack("<I4s", len(out), b"BIN\0") + out)


def _without_app2(jpeg: bytes) -> bytes:
	out = bytearray(jpeg[:2])
	at = 2
	while jpeg[at + 1] != 0xDA:  # The picture itself starts here.
		size = 2 + struct.unpack(">H", jpeg[at + 2:at + 4])[0]
		if jpeg[at + 1] != 0xE2:
			out += jpeg[at:at + size]
		at += size
	return bytes(out + jpeg[at:])


def export_glb(name: str, objs: list[bpy.types.Object], export_dir: str) -> str:
	os.makedirs(export_dir, exist_ok=True)
	bpy.ops.object.select_all(action="DESELECT")
	for obj in objs:
		obj.select_set(True)
	out_path = os.path.join(export_dir, name + ".glb")
	bpy.ops.export_scene.gltf(
		filepath=out_path,
		use_selection=True,
		export_apply=True,
		export_format="GLB",
		export_yup=True,
		export_materials="EXPORT",
		export_image_format="JPEG",
		export_jpeg_quality=88,
	)
	_strip_profiles(out_path)
	size_kb = os.path.getsize(out_path) / 1024.0
	print("Exported %s (%.1f KB)" % (out_path, size_kb))
	return out_path
