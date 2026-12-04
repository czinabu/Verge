"""The kit Verge's wildlife is sculpted with: bodies as signed distance
fields (ellipsoids and round cones blended by smooth unions, so muscle runs
into muscle with no seam), meshed by marching cubes, skinned to the walking
skeleton the game drives them with (`assets/characters/Leela.glb`, scaled
as `Look.stand_model` scales it) and shaded as wet or dry hide.

Every primitive names the bone it moves with, and a vertex is weighted to
the bones of the primitives it lies in or near, so the skin follows the
sculpt and not just the nearest bone. Blender's frame: the beast faces -Y,
its left is +X, up is +Z, in metres at its size in the game.
"""

import math
import os
import subprocess
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise

## Set by the game build: hard parts are built with fewer sides (they are
## small on screen, and every side is a triangle the game draws).
LOW = False

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SKELETON = "assets/characters/Leela.glb"


def need_skimage():
	try:
		import skimage.measure  # noqa: F401
	except ImportError:
		lib = os.environ.get("VERGE_BPY", os.path.join(REPO, "tools", "blender", ".bpy"))
		subprocess.check_call([sys.executable, "-m", "pip", "install", "--quiet", "--target", lib, "scikit-image"])
		import importlib
		importlib.invalidate_caches()


def args() -> dict:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out: dict = {}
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


# --- Distance fields -------------------------------------------------------

def _ellipsoid(p, c, r, rot):
	q = (p - c) @ rot  # into the ellipsoid's own axes
	k0 = np.linalg.norm(q / r, axis=-1)
	k1 = np.linalg.norm(q / (r * r), axis=-1)
	return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def _round_cone(p, a, b, r1, r2):
	ba = b - a
	l2 = float(ba @ ba)
	rr = r1 - r2
	a2 = l2 - rr * rr
	il2 = 1.0 / l2
	pa = p - a
	y = pa @ ba
	z = y - l2
	w = pa * l2 - np.outer(y, ba)
	x2 = np.einsum("ij,ij->i", w, w)
	y2 = y * y * l2
	z2 = z * z * l2
	k = math.copysign(1.0, rr) * rr * rr * x2
	end_b = np.sqrt(x2 + z2) * il2 - r2
	end_a = np.sqrt(x2 + y2) * il2 - r1
	side = (np.sqrt(np.maximum(x2 * a2 * il2, 0.0)) + y * rr) * il2 - r1
	return np.where(np.sign(z) * a2 * z2 > k, end_b, np.where(np.sign(y) * a2 * y2 < k, end_a, side))


def _smin(a, b, k):
	if k <= 0.0:
		return np.minimum(a, b)
	h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return b * (1.0 - h) + a * h - k * h * (1.0 - h)


def _smax(a, b, k):
	return -_smin(-a, -b, k)


def rot_xyz(x=0.0, y=0.0, z=0.0) -> np.ndarray:
	return np.array(Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X"))


class Prim:
	def __init__(self, kind, data, blend, bone, cut=False, tag=""):
		self.kind = kind
		self.data = data
		self.blend = blend
		self.bone = bone
		self.cut = cut
		self.tag = tag

	def dist(self, p):
		if self.kind == "ell":
			c, r, rot = self.data
			return _ellipsoid(p, c, r, rot)
		a, b, r1, r2 = self.data
		return _round_cone(p, a, b, r1, r2)

	def box(self):
		if self.kind == "ell":
			c, r, _rot = self.data
			m = float(np.max(r))
			return c - m, c + m
		a, b, r1, r2 = self.data
		m = max(r1, r2)
		return np.minimum(a, b) - m, np.maximum(a, b) + m


class Body:
	"""A beast's sculpt: primitives blended in the order they are added."""

	def __init__(self):
		self.prims: list = []

	def ell(self, c, r, bone, blend=0.04, rot=None, tag="", cut=False):
		self.prims.append(Prim("ell", (np.array(c, float), np.array(r, float),
				rot if rot is not None else np.eye(3)), blend, bone, cut, tag))

	def cone(self, a, b, r1, r2, bone, blend=0.04, tag="", cut=False):
		self.prims.append(Prim("cone", (np.array(a, float), np.array(b, float), float(r1), float(r2)),
				blend, bone, cut, tag))

	def chain(self, points, radii, bone, blend=0.03, tag=""):
		"""Round cones joined end to end: a tail, a neck, a tendril. `bone`
		may be one name or one a segment."""
		for i in range(len(points) - 1):
			b = bone[i] if isinstance(bone, (list, tuple)) else bone
			self.cone(points[i], points[i + 1], radii[i], radii[i + 1], b, blend, tag)

	def mirror(self, fn):
		"""Calls fn(side) for the left (+1) and right (-1) side."""
		for side in (1.0, -1.0):
			fn(side)

	def mesh(self, name: str, step: float = 0.007) -> bpy.types.Object:
		need_skimage()
		from skimage.measure import marching_cubes
		lo = np.min([p.box()[0] for p in self.prims if not p.cut], axis=0) - 0.08
		hi = np.max([p.box()[1] for p in self.prims if not p.cut], axis=0) + 0.08
		shape = np.ceil((hi - lo) / step).astype(int) + 1
		axes = [lo[i] + np.arange(shape[i]) * step for i in range(3)]
		field = np.full(shape, 1.0, dtype=np.float32)
		for prim in self.prims:
			a, b = prim.box()
			pad = prim.blend * 2.0 + step * 3.0
			i0 = np.clip(np.floor((a - pad - lo) / step).astype(int), 0, shape - 1)
			i1 = np.clip(np.ceil((b + pad - lo) / step).astype(int) + 1, 1, shape)
			sub = field[i0[0]:i1[0], i0[1]:i1[1], i0[2]:i1[2]]
			gx, gy, gz = np.meshgrid(axes[0][i0[0]:i1[0]], axes[1][i0[1]:i1[1]], axes[2][i0[2]:i1[2]], indexing="ij")
			pts = np.stack([gx.ravel(), gy.ravel(), gz.ravel()], axis=-1)
			d = prim.dist(pts).reshape(sub.shape).astype(np.float32)
			if prim.cut:
				sub[...] = _smax(sub, -d, prim.blend)
			else:
				sub[...] = _smin(sub, d, prim.blend)
		verts, faces, _n, _v = marching_cubes(field, 0.0, spacing=(step, step, step))
		verts = verts + lo
		mesh = bpy.data.meshes.new(name)
		mesh.from_pydata(verts.tolist(), [], faces.tolist())
		mesh.update()
		obj = bpy.data.objects.new(name, mesh)
		bpy.context.scene.collection.objects.link(obj)
		for poly in mesh.polygons:
			poly.use_smooth = True
		return obj

	def weights(self, obj: bpy.types.Object, falloff: float = 0.05) -> None:
		"""Vertex groups from the primitives: each vertex leans to the bones
		of the primitives nearest it, the three strongest kept."""
		verts = np.array([v.co[:] for v in obj.data.vertices])
		bones: dict = {}
		for prim in self.prims:
			if prim.cut or prim.bone is None:
				continue
			d = prim.dist(verts)
			w = np.exp(-np.maximum(d, 0.0) / falloff) * (d < 0.12)
			bones[prim.bone] = np.maximum(bones.get(prim.bone, 0.0), w)
		names = list(bones.keys())
		mat = np.stack([bones[n] for n in names], axis=-1)
		mat = mat ** 3  # crisp at the joints, soft only where muscle meets
		keep = np.argsort(-mat, axis=1)[:, :3]
		for n in names:
			if n not in obj.vertex_groups:
				obj.vertex_groups.new(name=n)
		for vi in range(len(verts)):
			row = mat[vi, keep[vi]]
			total = row.sum()
			if total <= 0.0:
				continue
			for j, bi in enumerate(keep[vi]):
				if row[j] / total > 0.01:
					obj.vertex_groups[names[bi]].add([vi], float(row[j] / total), "REPLACE")


def lump(obj, amount=0.006, scale=7.0, seed=0.0):
	"""Pushes the surface in and out a little along its normals: no living
	thing is a perfect blend of ellipsoids."""
	me = obj.data
	n = len(me.vertices)
	co = np.empty(n * 3)
	nor = np.empty(n * 3)
	me.vertices.foreach_get("co", co)
	me.vertex_normals.foreach_get("vector", nor)
	co = co.reshape(-1, 3)
	nor = nor.reshape(-1, 3)
	off = Vector((seed, seed * 1.7, seed * 2.3))
	push = np.array([noise.noise(Vector(c) * scale + off) for c in co])
	co += nor * (push * amount)[:, None]
	me.vertices.foreach_set("co", co.ravel())
	me.update()


def scutes(obj, scale=6.0, width=0.08, depth=0.012, seed=0.0):
	"""Cuts grooves between plates (the edges of Voronoi cells) into a hard
	surface: a shell's scutes, a back's plates."""
	me = obj.data
	n = len(me.vertices)
	co = np.empty(n * 3)
	nor = np.empty(n * 3)
	me.vertices.foreach_get("co", co)
	me.vertex_normals.foreach_get("vector", nor)
	co = co.reshape(-1, 3)
	nor = nor.reshape(-1, 3)
	off = Vector((seed, seed, seed))
	push = np.empty(n)
	for i, c in enumerate(co):
		dist, _pts = noise.voronoi(Vector(c) * scale + off, distance_metric="DISTANCE", exponent=2.5)
		edge = (dist[1] - dist[0]) / scale
		g = max(0.0, 1.0 - edge / (width / scale)) if width > 0 else 0.0
		# Grooves at the edges, each plate swelling a little at its middle.
		push[i] = -depth * g * g + depth * 0.4 * min(1.0, edge * scale)
	co += nor * push[:, None]
	me.vertices.foreach_set("co", co.ravel())
	me.update()


def smooth(obj, iterations=4, factor=0.5):
	"""Laplacian smoothing: takes the marching cubes' stair-steps out."""
	bm = bmesh.new()
	bm.from_mesh(obj.data)
	for _ in range(iterations):
		bmesh.ops.smooth_vert(bm, verts=bm.verts[:], factor=factor, use_axis_x=True, use_axis_y=True, use_axis_z=True)
	bm.to_mesh(obj.data)
	bm.free()
	obj.data.update()


# --- Hard parts: teeth, claws, spines, horns -----------------------------

def tube(name, points, radii, segs=8, cap=True):
	"""A tapered tube through `points`: a claw, a tooth, a horn."""
	if LOW:
		segs = max(4, segs // 2 + 1)
	bm = bmesh.new()
	rings = []
	pts = [Vector(p) for p in points]
	for i, p in enumerate(pts):
		ahead = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		side = ahead.cross(Vector((0, 0, 1)))
		if side.length < 0.01:
			side = ahead.cross(Vector((1, 0, 0)))
		side.normalize()
		up = side.cross(ahead).normalized()
		r = radii[i]
		ring = []
		for s in range(segs):
			a = s / segs * math.tau
			ring.append(bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * max(r, 1e-4)))
		rings.append(ring)
	for i in range(len(rings) - 1):
		for s in range(segs):
			bm.faces.new((rings[i][s], rings[i][(s + 1) % segs], rings[i + 1][(s + 1) % segs], rings[i + 1][s]))
	if cap:
		bm.faces.new(list(reversed(rings[0])))
		bm.faces.new(rings[-1])
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	for poly in mesh.polygons:
		poly.use_smooth = True
	return obj


def hook(name, root, direction, length, radius, curl=0.6, segs=7, bend_axis=None):
	"""A claw or tooth: tapering from `radius` at `root` along `direction`,
	curling `curl` radians over its length."""
	d = Vector(direction).normalized()
	axis = Vector(bend_axis) if bend_axis else d.cross(Vector((0, 0, 1)))
	if axis.length < 0.01:
		axis = Vector((1, 0, 0))
	axis.normalize()
	pts, rs = [], []
	p = Vector(root)
	n = 6
	for i in range(n + 1):
		pts.append(p.copy())
		rs.append(radius * (1.0 - i / n) ** 0.8 + 0.0008)
		step = Matrix.Rotation(curl / n * i, 3, axis) @ d
		p += step * (length / n)
	obj = tube(name, pts, rs, segs)
	obj["tip"] = pts[-1][:]
	return obj


def sphere(name, at, r, segs=16, scale=(1.0, 1.0, 1.0), rot=(0.0, 0.0, 0.0)):
	"""A ball `r` across, squashed by `scale` and turned by `rot` (Euler XYZ)
	about its own middle, then set at `at`."""
	from mathutils import Euler
	if LOW:
		segs = max(8, segs // 2)
	bm = bmesh.new()
	bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=segs // 2, radius=r)
	m = Euler(rot).to_matrix().to_4x4() @ Matrix.Diagonal((*scale, 1.0))
	bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
	bmesh.ops.translate(bm, verts=bm.verts[:], vec=Vector(at))
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	for poly in mesh.polygons:
		poly.use_smooth = True
	return obj


def rigid(obj, bone):
	"""A hard part rides one bone whole."""
	g = obj.vertex_groups.new(name=bone)
	g.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
	return obj


# --- The skeleton --------------------------------------------------------

def skeleton(height: float):
	"""Imports the walking skeleton at the size `Look.stand_model` gives it
	for a skin `height` tall; returns (armature, joints) where joints maps a
	bone's name to its (head, tail) in the beast's frame."""
	bpy.ops.import_scene.gltf(filepath=os.path.join(REPO, SKELETON))
	arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
	arm["as_shipped"] = [v for row in arm.matrix_world for v in row]
	for o in list(bpy.data.objects):
		if o.type == "MESH":
			bpy.data.objects.remove(o)
	heads = [(arm.matrix_world @ b.head_local).z for b in arm.data.bones]
	low, high = min(heads), max(heads)
	s = height / ((high - low) * 1.22)
	arm.scale = arm.scale * s
	arm.location.z = -low * s + height * 0.06
	bpy.context.view_layer.update()
	joints = {b.name: (arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local) for b in arm.data.bones}
	return arm, joints


def bind(obj, arm):
	obj.parent = arm
	obj.matrix_parent_inverse = arm.matrix_world.inverted()
	m = obj.modifiers.new("Armature", "ARMATURE")
	m.object = arm


def pose(arm, clip, frame):
	if arm.animation_data is None:
		arm.animation_data_create()
	arm.animation_data.action = bpy.data.actions[clip]
	bpy.context.scene.frame_set(int(frame))


# --- Hides ---------------------------------------------------------------

def _node(nt, kind, loc, **props):
	n = nt.nodes.new(kind)
	n.location = loc
	for k, v in props.items():
		setattr(n, k, v)
	return n


def hide(name, back, belly, style="wet", glow=(0.5, 1.0, 0.65), freckles=0.04, scale=1.0, mottle=(0.0, 0.0, 0.0), veins=0.0):
	"""A beast's hide for the drafts (and the bake): darker down the back,
	paler under the belly, mottled, with lit freckles in the planet's glow.
	`style`: "wet" (smooth, glossy, wrinkled, lit through), "scaled" (pebbled
	scales, drier), "fur" (dense short fur, matte), "plate" (a hard shell)."""
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	nt = mat.node_tree
	for n in list(nt.nodes):
		nt.nodes.remove(n)
	out = _node(nt, "ShaderNodeOutputMaterial", (1200, 0))
	bsdf = _node(nt, "ShaderNodeBsdfPrincipled", (900, 0))
	nt.links.new(bsdf.outputs[0], out.inputs[0])
	coord = _node(nt, "ShaderNodeTexCoord", (-1200, 0))
	geo = _node(nt, "ShaderNodeNewGeometry", (-1200, -300))
	sep = _node(nt, "ShaderNodeSeparateXYZ", (-1000, -300))
	nt.links.new(geo.outputs["Normal"], sep.inputs[0])
	# Back to belly: by which way the surface faces.
	grad = _node(nt, "ShaderNodeMapRange", (-800, -300))
	grad.inputs["From Min"].default_value = -0.5
	grad.inputs["From Max"].default_value = 0.2
	# Which way the sculpt faced, kept on its vertices (`flesh`), so a bake
	# reads the same back and belly as a render.
	up = _node(nt, "ShaderNodeAttribute", (-1000, -450), attribute_name="up")
	nt.links.new(up.outputs["Fac"], grad.inputs["Value"])
	tone = _node(nt, "ShaderNodeMix", (-500, 0), data_type="RGBA")
	tone.inputs["A"].default_value = (*belly, 1.0)
	tone.inputs["B"].default_value = (*back, 1.0)
	nt.links.new(grad.outputs[0], tone.inputs["Factor"])
	# Mottling: big blotches and a finer speckle.
	blot = _node(nt, "ShaderNodeTexNoise", (-800, 200))
	blot.inputs["Scale"].default_value = 6.0 * scale
	blot.inputs["Detail"].default_value = 6.0
	blot.inputs["Roughness"].default_value = 0.6
	blot.inputs["Distortion"].default_value = 0.4
	nt.links.new(coord.outputs["Object"], blot.inputs["Vector"])
	blot_ramp = _node(nt, "ShaderNodeValToRGB", (-600, 250))
	blot_ramp.color_ramp.elements[0].position = 0.45
	blot_ramp.color_ramp.elements[1].position = 0.62
	nt.links.new(blot.outputs["Fac"], blot_ramp.inputs[0])
	darker = _node(nt, "ShaderNodeMix", (-300, 100), data_type="RGBA", blend_type="MULTIPLY")
	darker.inputs["Factor"].default_value = 0.55
	nt.links.new(tone.outputs["Result"], darker.inputs["A"])
	darker.inputs["B"].default_value = (*(mottle if any(mottle) else tuple(c * 0.45 for c in back)), 1.0)
	nt.links.new(blot_ramp.outputs[0], darker.inputs["Factor"])
	# Cavity-ish: darker in the creases the fine pattern makes.
	fine = _node(nt, "ShaderNodeTexVoronoi", (-800, 600))
	fine.inputs["Scale"].default_value = {"wet": 60.0, "scaled": 85.0, "fur": 220.0, "plate": 30.0}[style] * scale
	if style in ("scaled", "plate"):
		fine.feature = "DISTANCE_TO_EDGE"
	nt.links.new(coord.outputs["Object"], fine.inputs["Vector"])
	wrinkle = _node(nt, "ShaderNodeTexNoise", (-800, 900))
	wrinkle.inputs["Scale"].default_value = (25.0 if style == "wet" else 40.0) * scale
	wrinkle.inputs["Detail"].default_value = 8.0
	wrinkle.inputs["Distortion"].default_value = 1.2 if style == "wet" else 0.3
	nt.links.new(coord.outputs["Object"], wrinkle.inputs["Vector"])
	if style == "fur":
		# Fur: a stretched noise along the body reads as strands.
		stretch = _node(nt, "ShaderNodeMapping", (-1000, 900))
		stretch.inputs["Scale"].default_value = (6.0, 1.0, 6.0)
		nt.links.new(coord.outputs["Object"], stretch.inputs["Vector"])
		nt.links.new(stretch.outputs[0], wrinkle.inputs["Vector"])
		wrinkle.inputs["Scale"].default_value = 60.0 * scale
	ao_mix = _node(nt, "ShaderNodeMix", (-100, 200), data_type="RGBA", blend_type="MULTIPLY")
	ao_mix.inputs["Factor"].default_value = 0.35 if style != "wet" else 0.2
	nt.links.new(darker.outputs["Result"], ao_mix.inputs["A"])
	cav = _node(nt, "ShaderNodeValToRGB", (-500, 600))
	cav.color_ramp.elements[0].position = 0.0
	cav.color_ramp.elements[0].color = (0.35, 0.35, 0.35, 1)
	cav.color_ramp.elements[1].position = 0.25 if style in ("scaled", "plate") else 0.6
	nt.links.new(fine.outputs["Distance"], cav.inputs[0])
	nt.links.new(cav.outputs[0], ao_mix.inputs["B"])
	nt.links.new(ao_mix.outputs["Result"], bsdf.inputs["Base Color"])
	# Surface relief.
	bump = _node(nt, "ShaderNodeBump", (600, -400))
	bump.inputs["Strength"].default_value = {"wet": 0.35, "scaled": 0.6, "fur": 0.5, "plate": 0.5}[style]
	bump.inputs["Distance"].default_value = 0.004
	if style in ("scaled", "plate"):
		nt.links.new(cav.outputs[0], bump.inputs["Height"])
	else:
		nt.links.new(wrinkle.outputs["Fac"], bump.inputs["Height"])
	nt.links.new(bump.outputs[0], bsdf.inputs["Normal"])
	rough = {"wet": 0.42, "scaled": 0.55, "fur": 0.85, "plate": 0.45}[style]
	rough_n = _node(nt, "ShaderNodeMapRange", (500, -100))
	rough_n.inputs["To Min"].default_value = rough - 0.1
	rough_n.inputs["To Max"].default_value = rough + 0.15
	nt.links.new(blot.outputs["Fac"], rough_n.inputs["Value"])
	nt.links.new(rough_n.outputs[0], bsdf.inputs["Roughness"])
	if style == "wet":
		bsdf.inputs["Subsurface Weight"].default_value = 0.25
		bsdf.inputs["Subsurface Radius"].default_value = (0.9, 0.5, 0.35)
		bsdf.inputs["Subsurface Scale"].default_value = 0.02
		bsdf.inputs["Coat Weight"].default_value = 0.12
		bsdf.inputs["Coat Roughness"].default_value = 0.25
	elif style == "fur":
		bsdf.inputs["Sheen Weight"].default_value = 0.6
		bsdf.inputs["Sheen Roughness"].default_value = 0.4
	# Lit freckles over the back and flanks.
	if freckles > 0.0:
		dots = _node(nt, "ShaderNodeTexVoronoi", (-800, -700))
		dots.inputs["Scale"].default_value = 22.0 * scale
		dots.inputs["Randomness"].default_value = 1.0
		nt.links.new(coord.outputs["Object"], dots.inputs["Vector"])
		dot_ramp = _node(nt, "ShaderNodeMapRange", (-600, -700))
		dot_ramp.inputs["From Min"].default_value = 0.0
		dot_ramp.inputs["From Max"].default_value = 0.12 * (freckles / 0.04) ** 0.5
		dot_ramp.inputs["To Min"].default_value = 1.0
		dot_ramp.inputs["To Max"].default_value = 0.0
		nt.links.new(dots.outputs["Distance"], dot_ramp.inputs["Value"])
		pick = _node(nt, "ShaderNodeMath", (-400, -800), operation="GREATER_THAN")
		pick.inputs[1].default_value = 0.72
		nt.links.new(dots.outputs["Color"], pick.inputs[0])
		on_back = _node(nt, "ShaderNodeMath", (-300, -600), operation="MULTIPLY")
		nt.links.new(dot_ramp.outputs[0], on_back.inputs[0])
		nt.links.new(grad.outputs[0], on_back.inputs[1])
		lit = _node(nt, "ShaderNodeMath", (-100, -650), operation="MULTIPLY")
		nt.links.new(on_back.outputs[0], lit.inputs[0])
		nt.links.new(pick.outputs[0], lit.inputs[1])
		amp = _node(nt, "ShaderNodeMath", (100, -650), operation="MULTIPLY")
		amp.inputs[1].default_value = 6.0
		nt.links.new(lit.outputs[0], amp.inputs[0])
		bsdf.inputs["Emission Color"].default_value = (*glow, 1.0)
		nt.links.new(amp.outputs[0], bsdf.inputs["Emission Strength"])
	if veins > 0.0:
		# Veins of glow under a thin hide: the edges of big, warped cells.
		warp = _node(nt, "ShaderNodeTexNoise", (-1000, -1100))
		warp.inputs["Scale"].default_value = 3.0
		nt.links.new(coord.outputs["Object"], warp.inputs["Vector"])
		mix = _node(nt, "ShaderNodeMix", (-800, -1100), data_type="VECTOR")
		mix.inputs["Factor"].default_value = 0.5
		nt.links.new(coord.outputs["Object"], mix.inputs[4])
		nt.links.new(warp.outputs["Color"], mix.inputs[5])
		cells = _node(nt, "ShaderNodeTexVoronoi", (-600, -1100), feature="DISTANCE_TO_EDGE")
		cells.inputs["Scale"].default_value = 4.5
		nt.links.new(mix.outputs[1], cells.inputs["Vector"])
		line = _node(nt, "ShaderNodeMapRange", (-400, -1100))
		line.inputs["From Min"].default_value = 0.0
		line.inputs["From Max"].default_value = 0.012
		line.inputs["To Min"].default_value = veins
		line.inputs["To Max"].default_value = 0.0
		nt.links.new(cells.outputs["Distance"], line.inputs["Value"])
		total = _node(nt, "ShaderNodeMath", (300, -900), operation="ADD")
		link = bsdf.inputs["Emission Strength"].links
		if link:
			nt.links.new(link[0].from_socket, total.inputs[0])
		else:
			total.inputs[0].default_value = 0.0
		nt.links.new(line.outputs[0], total.inputs[1])
		bsdf.inputs["Emission Color"].default_value = (*glow, 1.0)
		nt.links.new(total.outputs[0], bsdf.inputs["Emission Strength"])
	return mat


def solid(name, color, rough=0.4, emit=0.0, sss=0.0, metal=0.0):
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	b = mat.node_tree.nodes["Principled BSDF"]
	b.inputs["Base Color"].default_value = (*color, 1.0)
	b.inputs["Roughness"].default_value = rough
	b.inputs["Metallic"].default_value = metal
	if emit > 0.0:
		b.inputs["Emission Color"].default_value = (*color, 1.0)
		b.inputs["Emission Strength"].default_value = emit
	if sss > 0.0:
		b.inputs["Subsurface Weight"].default_value = sss
		b.inputs["Subsurface Scale"].default_value = 0.02
	return mat


def bone_mat():
	"""Teeth, claws and spines: old ivory going dark at the root."""
	mat = bpy.data.materials.new("Bone")
	mat.use_nodes = True
	nt = mat.node_tree
	b = nt.nodes["Principled BSDF"]
	b.inputs["Roughness"].default_value = 0.35
	b.inputs["Subsurface Weight"].default_value = 0.2
	b.inputs["Subsurface Scale"].default_value = 0.01
	n = nt.nodes.new("ShaderNodeTexNoise")
	n.inputs["Scale"].default_value = 40.0
	r = nt.nodes.new("ShaderNodeValToRGB")
	r.color_ramp.elements[0].color = (0.32, 0.27, 0.2, 1)
	r.color_ramp.elements[1].color = (0.86, 0.8, 0.66, 1)
	nt.links.new(n.outputs["Fac"], r.inputs[0])
	nt.links.new(r.outputs[0], b.inputs["Base Color"])
	return mat


def give(obj, mat):
	obj.data.materials.clear()
	obj.data.materials.append(mat)


# --- The studio ---------------------------------------------------------

def studio(ground=(0.018, 0.02, 0.016), world=(0.012, 0.016, 0.016), samples=64):
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = samples
	scene.cycles.use_denoising = True
	scene.view_settings.view_transform = "AgX"
	scene.view_settings.look = "AgX - Medium High Contrast"
	w = bpy.data.worlds.new("World")
	w.use_nodes = True
	w.node_tree.nodes["Background"].inputs[0].default_value = (*world, 1.0)
	scene.world = w
	bpy.ops.mesh.primitive_plane_add(size=40.0)
	floor = bpy.context.active_object
	give(floor, solid("Floor", ground, 0.8))
	for name, at, energy, size, color in (
			("Key", (-2.5, -3.0, 4.0), 650.0, 2.5, (1.0, 0.96, 0.9)),
			("Fill", (3.5, -2.0, 1.8), 220.0, 4.0, (0.7, 0.8, 1.0)),
			("Rim", (1.5, 3.5, 3.0), 700.0, 1.5, (0.9, 1.0, 0.95))):
		light = bpy.data.objects.new(name, bpy.data.lights.new(name, "AREA"))
		light.data.energy = energy
		light.data.size = size
		light.data.color = color
		light.location = at
		light.rotation_euler = (Vector((0, 0, 0.8)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
		scene.collection.objects.link(light)


def frame_on(objs) -> tuple:
	"""The middle and the longest side of what the shots must hold."""
	lo = Vector((1e9, 1e9, 1e9))
	hi = -lo
	for o in objs:
		for c in o.bound_box:
			w = o.matrix_world @ Vector(c)
			lo = Vector(map(min, lo, w))
			hi = Vector(map(max, hi, w))
	return (lo + hi) * 0.5, max(hi - lo)


def shoot(path, at, target, lens=50.0, size=(960, 600)):
	scene = bpy.context.scene
	cam = scene.camera
	if cam is None:
		cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
		scene.collection.objects.link(cam)
		scene.camera = cam
	cam.data.lens = lens
	cam.location = Vector(at)
	cam.rotation_euler = (Vector(target) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
	scene.render.resolution_x, scene.render.resolution_y = size
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def aligned(a, b) -> np.ndarray:
	"""A rotation whose local Z runs from a to b (for an ellipsoid laid
	along a limb)."""
	z = Vector(b) - Vector(a)
	q = z.to_track_quat("Z", "Y")
	return np.array(q.to_matrix())


def lerp(a, b, t):
	return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def add(a, b):
	return tuple(a[i] + b[i] for i in range(3))


def legs(b: "Body", j: dict, thick: float = 1.0, toe: float = 0.16, splay: float = 0.06, hip_in: float = 0.14) -> None:
	"""The walking skeleton's bird legs, fleshed: a heavy thigh from the hip
	to the knee, the shank with its calf and tendon back to the hock, the long
	foot bone down to splayed toes and a spur behind. `thick` scales the
	flesh, never where the joints are (the clips move them)."""
	def leg(s):
		side = "L" if s > 0 else "R"
		hip = tuple(j["UpperLeg." + side][0])
		knee = tuple(j["MidLeg." + side][0])
		hock = tuple(j["LowerLeg." + side][0])
		foot = tuple(j["FootBack." + side][0])
		heel = tuple(j["FootBack." + side][1])
		root = add(hip, (-s * hip_in, 0.02, 0.0))
		t = thick
		b.ell(lerp(root, knee, 0.42), (0.12 * t, 0.13 * t, 0.25 * t ** 0.5), "UpperLeg." + side, 0.06 * t, aligned(root, knee))
		b.ell(lerp(hip, knee, 0.25), (0.1 * t, 0.12 * t, 0.14 * t), "UpperLeg." + side, 0.05 * t)
		b.cone(root, knee, 0.11 * t, 0.065 * t, "UpperLeg." + side, 0.05 * t)
		b.cone(knee, hock, 0.075 * t, 0.05 * t, "MidLeg." + side, 0.03 * t)
		b.ell(lerp(knee, hock, 0.32), (0.075 * t, 0.085 * t, 0.17 * t ** 0.5), "MidLeg." + side, 0.04 * t, aligned(knee, hock))
		b.cone(add(knee, (0, 0.05 * t, 0.0)), add(hock, (0, 0.035 * t, 0.02)), 0.03 * t, 0.025 * t, "MidLeg." + side, 0.03)
		b.ell(hock, (0.055 * t, 0.06 * t, 0.06 * t), "LowerLeg." + side, 0.025 * t)
		b.cone(hock, foot, 0.05 * t, 0.038 * t, "LowerLeg." + side, 0.025 * t)
		sole = add(foot, (0, 0, -0.05))
		for k in (-1, 0, 1):
			tip = add(sole, (k * splay * t, -toe * t + abs(k) * 0.04 * t, -0.03))
			b.cone(add(foot, (k * 0.015 * t, -0.01, -0.02)), tip, 0.032 * t, 0.016 * t, "FootBack." + side, 0.02)
		b.cone(foot, lerp(foot, add(heel, (0, 0, -0.03)), 0.35), 0.03 * t, 0.018 * t, "FootBack." + side, 0.015)
	b.mirror(leg)


def toe_claws(j: dict, mat, thick: float = 1.0, toe: float = 0.16, splay: float = 0.06) -> list:
	parts = []
	for s in (1.0, -1.0):
		side = "L" if s > 0 else "R"
		foot = tuple(j["FootBack." + side][0])
		for k in (-1, 0, 1):
			tip = (foot[0] + k * splay * thick, foot[1] - toe * thick + abs(k) * 0.04 * thick, foot[2] - 0.075)
			cl = hook("ToeClaw", tip, (k * 0.2, -1, -0.3), 0.06 * thick ** 0.7, 0.012 * thick, 1.2, bend_axis=(1, 0, 0))
			give(cl, mat)
			parts.append(rigid(cl, "FootBack." + side))
	return parts


def flesh(sculpt: "Body", name: str, mat, step: float = 0.007, lumps: float = 0.004) -> bpy.types.Object:
	"""Meshes a sculpt, smooths it, lumps it, gives it its hide and its
	weights."""
	obj = sculpt.mesh(name, step)
	smooth(obj, 3, 0.5)
	if lumps > 0.0:
		lump(obj, lumps, 9.0)
	give(obj, mat)
	sculpt.weights(obj)
	n = len(obj.data.vertices)
	nor = np.empty(n * 3)
	obj.data.vertex_normals.foreach_get("vector", nor)
	attr = obj.data.attributes.new("up", "FLOAT", "POINT")
	attr.data.foreach_set("value", nor.reshape(-1, 3)[:, 2].copy())
	return obj


def at_scale(j: dict, height: float, at: float = 1.6) -> dict:
	"""The skeleton's joints as they stand for a skin `at` metres tall (the
	height a beast's module is sculpted at, its `SCULPT_AT`, 1.6 unless it
	says): a skin of the same family at another height (a broodling, a
	boss) is the same sculpt scaled (`grow`), the skeleton being the same
	shape at every height."""
	k = at / height
	return {name: (h * k, t * k) for name, (h, t) in j.items()}


def grow(objs, height: float, at: float = 1.6) -> None:
	k = height / at
	for o in objs:
		o.data.transform(Matrix.Scale(k, 4))
		o.data.update()


def ribbon(name, root, direction, length, width, bend=0.4, segs=3):
	"""A flat, tapering blade from `root` along `direction`, curling `bend`
	radians: one lock of fur (drawn from both sides)."""
	d = Vector(direction).normalized()
	side = d.cross(Vector((0, 0, 1)))
	if side.length < 0.01:
		side = Vector((1, 0, 0))
	side.normalize()
	axis = side
	bm = bmesh.new()
	left, right = [], []
	p = Vector(root)
	for i in range(segs + 1):
		w = width * (1.0 - i / segs)
		left.append(bm.verts.new(p - side * w * 0.5))
		right.append(bm.verts.new(p + side * w * 0.5))
		p = p + (Matrix.Rotation(bend / segs * (i + 1), 3, axis) @ d) * (length / segs)
	for i in range(segs):
		bm.faces.new((left[i], right[i], right[i + 1], left[i + 1]))
	bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	return obj


def fur(skin, sculpt: "Body", mat, count=500, length=0.09, seed=3, where=None) -> list:
	"""Locks of fur over a sculpt's skin: rooted on its surface (where
	`where(co, normal)` allows), lying back along the body and out from it,
	each riding the bones its root is weighted to (as one joined object)."""
	import random
	rng = random.Random(seed)
	me = skin.data
	n = len(me.vertices)
	co = np.empty(n * 3)
	nor = np.empty(n * 3)
	me.vertices.foreach_get("co", co)
	me.vertex_normals.foreach_get("vector", nor)
	co = co.reshape(-1, 3)
	nor = nor.reshape(-1, 3)
	locks = []
	tries = 0
	while len(locks) < count and tries < count * 20:
		tries += 1
		i = rng.randrange(n)
		c = Vector(co[i])
		nv = Vector(nor[i])
		if where is not None and not where(c, nv):
			continue
		lie = (Vector((rng.uniform(-0.2, 0.2), 1, -0.25)) * 0.9 + nv * 0.35).normalized()
		lock = ribbon("Fur", c - nv * 0.006, lie, length * rng.uniform(0.6, 1.3), length * rng.uniform(0.4, 0.6),
				rng.uniform(0.3, 0.8))
		give(lock, mat)
		locks.append(lock)
	if not locks:
		return []
	bpy.ops.object.select_all(action="DESELECT")
	for o in locks:
		o.select_set(True)
	bpy.context.view_layer.objects.active = locks[0]
	bpy.ops.object.join()
	coat = locks[0]
	coat.name = "Fur"
	sculpt.weights(coat)
	return [coat]
