"""All seven helmets in Verge, modelled in Blender (`HelmetModel.MODELS`).
Each is a set of named parts, every part one material slot named for the
helmet kit's material it takes in the game ("plate", "plate2", "fabric",
"metal", "rubber", "hood", "glow", "dim", "visor", "glass", "lens", "trim", "glint"),
so the game paints it in the worn frame's colours (`HelmetModel._from_model`).

	blender --background --python tools/blender/helmets.py -- --out /tmp/helmets
	blender --background --python tools/blender/helmets.py -- --export assets/gear/helmets

Laid out around the middle of a head of `HelmetModel.HEAD` (0.27 x 0.31 x 0.31)
in metres: Blender +Y is the face's front (-Z in Godot once exported Y-up),
+X its right, +Z up. Each helmet encloses the hood (`HelmetModel.R` at
0.92 x 0.86 x 0.93, 0.023 down), holds the lamp
(`ActorSkin.lamp_at`, around (+0.138, +0.06, +0.05)) in a clamp and has a
window for the vitals strip low on the back (`bay`, whose place in the game is
`HelmetModel.VITALS`: change both together). A `gaiter` closes the neck.

Parts named `Mk2Trim` (material `"trim"`) are exported inside the GLB and
toggled on in Godot only when `tier >= 2`.
"""
import math
import os
import sys
import tempfile

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(__file__))

PI = math.pi
TAU = math.tau

VALID_SLOTS = {
	"plate", "plate2", "fabric", "metal", "rubber", "hood",
	"glow", "dim", "visor", "glass", "lens", "trim", "glint",
}

## Exact `HelmetModel._hood` ellipsoid in Blender coordinates (+Y front, +Z up)
HOOD_C = Vector((0.0, -0.00292, -0.02336))
HOOD_R = Vector((0.11684, 0.13578, 0.12556))

BASE_MATS = {
	"plate": (0.35, 0.37, 0.40, 1.0),
	"plate2": (0.13, 0.14, 0.16, 1.0),
	"fabric": (0.24, 0.22, 0.19, 1.0),
	"metal": (0.56, 0.57, 0.59, 1.0),
	"rubber": (0.04, 0.04, 0.045, 1.0),
	"hood": (0.045, 0.045, 0.05, 1.0),
	"glow": (0.4, 0.85, 1.0, 1.0),
	"dim": (0.28, 0.62, 0.78, 1.0),
	"visor": (0.35, 0.78, 0.95, 1.0),
	"glass": (0.025, 0.03, 0.04, 1.0),
	"lens": (0.22, 0.07, 0.02, 1.0),
	"trim": (0.4, 0.88, 1.0, 1.0),
	"glint": (0.95, 0.97, 1.0, 1.0),
}

HELMET_PALETTES = {
	"scav": {
		"plate": (0.42, 0.30, 0.20, 1.0),
		"plate2": (0.18, 0.13, 0.09, 1.0),
		"fabric": (0.30, 0.25, 0.18, 1.0),
		"accent": (0.90, 0.74, 0.44, 1.0),
	},
	"spotter": {
		"plate": (0.44, 0.48, 0.53, 1.0),
		"plate2": (0.18, 0.21, 0.25, 1.0),
		"accent": (1.0, 0.75, 0.30, 1.0),
	},
	"seeker": {
		"plate": (0.36, 0.37, 0.27, 1.0),
		"plate2": (0.14, 0.15, 0.12, 1.0),
		"accent": (0.35, 1.0, 0.78, 1.0),
	},
	"warden": {
		"plate": (0.26, 0.27, 0.29, 1.0),
		"plate2": (0.11, 0.12, 0.14, 1.0),
		"accent": (0.50, 0.80, 1.0, 1.0),
	},
	"ember": {
		"plate": (0.56, 0.55, 0.52, 1.0),
		"plate2": (0.16, 0.15, 0.15, 1.0),
		"accent": (1.0, 0.42, 0.20, 1.0),
	},
	"ronin": {
		"plate": (0.46, 0.07, 0.06, 1.0),
		"plate2": (0.05, 0.05, 0.06, 1.0),
		"fabric": (0.11, 0.12, 0.22, 1.0),
		"metal": (0.78, 0.62, 0.34, 1.0),
		"accent": (1.0, 0.68, 0.25, 1.0),
	},
	"apex": {
		"plate": (0.78, 0.79, 0.78, 1.0),
		"plate2": (0.78, 0.30, 0.08, 1.0),
		"accent": (1.0, 0.45, 0.15, 1.0),
	},
}

REQUIRED_PARTS = {
	"scav": ["Shell", "Glass", "Crack", "Filter"],
	"spotter": ["Shell", "Glass", "Lens0", "Mk2Trim"],
	"seeker": ["Shell", "Band", "Face", "Mk2Trim"],
	"warden": ["Shell", "Glass", "Brow", "Mk2Trim"],
	"ember": ["Shell", "Glass", "Lens", "Mk2Trim"],
	"ronin": ["Shell", "Glass"],
	"apex": ["Shell", "Glass"],
}

ALL_HELMETS = ("scav", "spotter", "seeker", "warden", "ember", "ronin", "apex")

_ACTIVE_PALETTE = {}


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


def material(name: str) -> bpy.types.Material:
	mat = bpy.data.materials.get(name)
	if mat is not None:
		return mat
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	bsdf = mat.node_tree.nodes["Principled BSDF"]
	col = _ACTIVE_PALETTE.get(name, BASE_MATS[name])
	accent = _ACTIVE_PALETTE.get("accent", BASE_MATS["glow"])
	if name in ("glow", "dim", "visor", "trim"):
		col = accent
	bsdf.inputs["Base Color"].default_value = col
	if name == "metal":
		bsdf.inputs["Metallic"].default_value = 0.85
		bsdf.inputs["Roughness"].default_value = 0.30
	elif name == "glass":
		bsdf.inputs["Base Color"].default_value = (
			0.02 + accent[0] * 0.04, 0.02 + accent[1] * 0.04, 0.03 + accent[2] * 0.04, 1.0
		)
		bsdf.inputs["Metallic"].default_value = 0.85
		bsdf.inputs["Roughness"].default_value = 0.07
	elif name == "glint":
		bsdf.inputs["Metallic"].default_value = 0.9
		bsdf.inputs["Roughness"].default_value = 0.05
	elif name in ("rubber", "fabric", "hood"):
		bsdf.inputs["Roughness"].default_value = 0.90
	else:
		bsdf.inputs["Metallic"].default_value = 0.18
		bsdf.inputs["Roughness"].default_value = 0.40 if name == "plate" else 0.52
	if name in ("glow", "dim", "visor", "trim"):
		strength = {"glow": 3.0, "trim": 2.4, "visor": 1.6, "dim": 1.0}[name]
		bsdf.inputs["Emission Color"].default_value = accent
		bsdf.inputs["Emission Strength"].default_value = strength
	return mat


## ---------------------------------------------------------------- anatomical hard-surface kit

def pol(y: float) -> float:
	return math.acos(max(-1.0, min(1.0, y)))


def smoothstep(e0: float, e1: float, x: float) -> float:
	t = max(0.0, min(1.0, (x - e0) / (e1 - e0))) if e1 != e0 else 0.0
	return t * t * (3.0 - 2.0 * t)


def lerpf(a: float, b: float, t: float) -> float:
	return a + (b - a) * t


def min_hood_clear(pt: Vector, margin: float = 0.0055) -> Vector:
	"""Ensures `pt` stays outside `HelmetModel._hood` (+ 3mm skin + `margin`)."""
	if pt.z < -0.145:
		return pt
	hr = HOOD_R + Vector((margin, margin, margin))
	u = Vector(((pt.x - HOOD_C.x) / hr.x, (pt.y - HOOD_C.y) / hr.y, (pt.z - HOOD_C.z) / hr.z))
	len_u = u.length
	if len_u < 1.0 and len_u > 1e-5:
		u /= len_u
		return Vector((HOOD_C.x + u.x * hr.x, HOOD_C.y + u.y * hr.y, HOOD_C.z + u.z * hr.z))
	return pt


def battle_profile(
	r=(0.120, 0.148, 0.145),
	centre=(0.0, -0.002, -0.002),
	n_power: float = 2.8,
	crown_flat: float = 0.018,
	crown_ridge: float = 0.0,
	temple_bevel: float = 0.014,
	brow_jut: float = 0.018,
	brow_z: float = 0.042,
	brow_drop: float = 0.012,
	visor_recess: float = 0.008,
	cheek_hollow: float = 0.016,
	chin_taper: float = 0.28,
	chin_jut: float = 0.022,
	nape_cut: float = 0.022,
	rear_bustle: float = 0.014,
	ear_flare: float = 0.0,
	clamp_hood: bool = True,
):
	"""Returns a callable `profile(p, a) -> Vector` sculpting an authentic
	non-spherical battle / tactical helmet hull in Blender coordinates."""
	rv = Vector(r)
	cv = Vector(centre)

	def eval_pt(p: float, a: float) -> Vector:
		d = Vector((math.sin(p) * math.sin(a), math.sin(p) * math.cos(a), math.cos(p)))
		k = 1.0 / (abs(d.x) ** n_power + abs(d.y) ** n_power + abs(d.z) ** n_power) ** (1.0 / n_power)
		pt = Vector((d.x * rv.x, d.y * rv.y, d.z * rv.z)) * k + cv

		front = max(0.0, math.cos(a))
		back = max(0.0, -math.cos(a))
		side_a = abs(math.sin(a))

		# 1. Flatten/angle the crown so it never reads as a round ball
		if pt.z > 0.055:
			t_top = smoothstep(0.055, rv.z, pt.z)
			pt.z -= crown_flat * t_top * (1.0 - 0.35 * (front + back))
			# Subtle flat top bevel across width
			pt.z -= 0.008 * smoothstep(0.03, 0.11, abs(pt.x)) * t_top
		if crown_ridge != 0.0:
			pt.z += crown_ridge * math.exp(-(pt.x / 0.024) ** 2) * smoothstep(0.04, 0.10, pt.z)

		# 2. Shave crisp temple chamfers along upper sides (ballistic facet)
		if temple_bevel != 0.0 and pt.z > 0.025:
			tb = temple_bevel * side_a * smoothstep(0.025, 0.115, pt.z)
			pt.x -= math.copysign(tb, pt.x) if abs(pt.x) > 1e-4 else 0.0

		# 3. Forward-projecting overhanging armored brow peak
		if brow_jut != 0.0 and pt.y > 0.0:
			bz = math.exp(-((pt.z - brow_z) / 0.024) ** 2)
			pt.y += brow_jut * (front ** 1.4) * bz
			pt.z -= brow_drop * (front ** 1.8) * bz

		# 4. Deep visor recess under the brow (eyes level)
		if visor_recess != 0.0 and pt.y > 0.02:
			vz = math.exp(-((pt.z - 0.005) / 0.022) ** 2)
			pt.y -= visor_recess * (front ** 1.2) * vz

		# 5. Cheek hollow & V-tapered warrior jawline/chin (eliminates diver bulge)
		if pt.z < 0.01:
			t_low = smoothstep(0.01, -0.13, pt.z)
			# Narrow the jaw smoothly toward the chin
			pt.x *= 1.0 - chin_taper * t_low * (0.45 + 0.55 * front)
			# Carve athletic cheek hollows along sides/front-quarters
			ch_w = math.exp(-((abs(a) - 0.85) / 0.45) ** 2) * math.exp(-((pt.z + 0.042) / 0.035) ** 2)
			pt.x -= (math.copysign(cheek_hollow * ch_w, pt.x) if abs(pt.x) > 1e-4 else 0.0)
			# Forward-projecting armored mandible/chin prow
			pt.y += chin_jut * (front ** 2.1) * smoothstep(-0.015, -0.105, pt.z)

		# 6. Rear counterweight bustle + sharp ballistic nape undercut
		if pt.y < 0.0:
			bz = math.exp(-((pt.z - 0.025) / 0.045) ** 2)
			pt.y -= rear_bustle * (back ** 1.5) * bz
			if pt.z < -0.015:
				pt.y += nape_cut * (back ** 1.2) * smoothstep(-0.015, -0.105, pt.z)

		# 7. Optional flared ballistic ear skirts (for Stahlhelm / combat pot)
		if ear_flare != 0.0 and pt.z < 0.02:
			pt.x += (math.copysign(ear_flare, pt.x) if abs(pt.x) > 1e-4 else 0.0) * (side_a ** 1.5) * smoothstep(0.02, -0.08, pt.z)
			pt.y -= ear_flare * 0.55 * back * smoothstep(0.02, -0.08, pt.z)

		return min_hood_clear(pt) if clamp_hood else pt

	return eval_pt


def sculpt_frame(profile, p: float, a: float, out: float = 0.0, scale: float = 1.0, offset=(0.0, 0.0, 0.0)):
	"""Returns `(point, normal, right, up)` on any `profile(p, a)` hull."""
	off = Vector(offset)
	def pt_at(pp, aa):
		return profile(pp, aa) * scale + off

	pt = pt_at(p, a)
	da = 0.015
	dp = 0.015
	p_lo = max(0.02, p - dp)
	p_hi = min(PI - 0.02, p + dp)
	right = (pt_at(p, a + da) - pt_at(p, a - da)).normalized()
	up = (pt_at(p_lo, a) - pt_at(p_hi, a)).normalized()
	normal = up.cross(right).normalized()
	if (pt - Vector((0.0, 0.0, -0.01))).dot(normal) < 0.0:
		normal = -normal
	up = normal.cross(right).normalized()
	return pt + normal * out, normal, right, up


def rot_outward(normal: Vector, up_hint=(0.0, 0.0, 1.0)):
	n = normal.normalized()
	uh = Vector(up_hint).normalized()
	if abs(n.dot(uh)) > 0.96:
		uh = Vector((0.0, -1.0, 0.0))
	x = uh.cross(n).normalized()
	y = n.cross(x).normalized()
	return Matrix((x, y, n)).transposed().to_euler()


def rot_forward(fwd: Vector, up_hint=(0.0, 0.0, 1.0)):
	y = fwd.normalized()
	uh = Vector(up_hint).normalized()
	if abs(y.dot(uh)) > 0.96:
		uh = Vector((0.0, 1.0, 0.0))
	x = y.cross(uh).normalized()
	z = x.cross(y).normalized()
	return Matrix((x, y, z)).transposed().to_euler()


def _finish_obj(obj: bpy.types.Object, mat: str, bevel: float = 0.0, segs: int = 2,
		smooth: bool = True, split_deg: float = 36.0):
	obj.data.materials.append(material(mat))
	if smooth:
		for f in obj.data.polygons:
			f.use_smooth = True
	if bevel > 0.0:
		bv = obj.modifiers.new("Bevel", "BEVEL")
		bv.width = bevel
		bv.segments = segs
		bv.limit_method = "ANGLE"
		bv.angle_limit = math.radians(32.0)
	if smooth and split_deg > 0.0:
		es = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
		es.split_angle = math.radians(split_deg)
		es.use_edge_angle = True
	return obj


def sculpt_patch(name: str, mat: str, profile, p0, p1, a0, a1, thick: float, cols=36, rows=10,
		closed=False, split_deg: float = 36.0, scale: float = 1.0, offset=(0.0, 0.0, 0.0),
		out_push: float = 0.0, offset_dir: float = 1.0) -> bpy.types.Object:
	"""Builds a curved hard-surface patch from `profile(p, a)` with smooth faces + sharp edge split."""
	pf0 = p0 if callable(p0) else (lambda a, v=p0: v)
	pf1 = p1 if callable(p1) else (lambda a, v=p1: v)
	off = Vector(offset)
	bm = bmesh.new()
	grid = []
	ncols = cols if closed else cols + 1
	pole_top = closed and abs(pf0(a0)) < 1e-4
	start_j = 1 if pole_top else 0
	top_vert = None
	if pole_top:
		pt0 = profile(0.0, 0.0) * scale + off
		if out_push != 0.0:
			pt0 += Vector((0.0, 0.0, 1.0)) * out_push
		top_vert = bm.verts.new(pt0)
	for j in range(start_j, rows + 1):
		row = []
		for i in range(ncols):
			a = a0 + (a1 - a0) * i / cols
			p = pf0(a) + (pf1(a) - pf0(a)) * j / rows
			pt = profile(p, a) * scale + off
			if out_push != 0.0:
				_, nrm, _, _ = sculpt_frame(profile, p, a, out=0.0, scale=scale, offset=offset)
				pt += nrm * out_push
			row.append(bm.verts.new(pt))
		grid.append(row)
	if pole_top:
		for i in range(cols):
			i2 = (i + 1) % ncols
			bm.faces.new((top_vert, grid[0][i], grid[0][i2]))
	for j in range(len(grid) - 1):
		for i in range(cols):
			i2 = (i + 1) % ncols if closed else i + 1
			bm.faces.new((grid[j][i], grid[j][i2], grid[j + 1][i2], grid[j + 1][i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)
	obj.data.materials.append(material(mat))
	mesh.update()
	c_ref = Vector((0.0, 0.0, -0.01))
	inward = sum(((f.center - c_ref).dot(f.normal) < 0) for f in mesh.polygons)
	if inward > len(mesh.polygons) / 2:
		for f in mesh.polygons:
			f.flip()
	if thick > 0.0:
		so = obj.modifiers.new("Thick", "SOLIDIFY")
		so.thickness = thick
		so.offset = offset_dir
		so.use_even_offset = False
	for f in mesh.polygons:
		f.use_smooth = True
	if split_deg > 0.0:
		es = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
		es.split_angle = math.radians(split_deg)
		es.use_edge_angle = True
	return obj


def box(name: str, mat: str, size, at, rot=(0, 0, 0), bevel=0.002, segs=2) -> bpy.types.Object:
	bpy.ops.mesh.primitive_cube_add(size=1.0, location=at, rotation=rot)
	obj = bpy.context.active_object
	obj.name = name
	obj.scale = size
	bpy.ops.object.transform_apply(scale=True)
	return _finish_obj(obj, mat, bevel=bevel, segs=segs, smooth=True, split_deg=40.0)


def cyl(name: str, mat: str, r1: float, depth: float, at, rot=(0, 0, 0), r2: float = None,
		verts: int = 20, bevel: float = 0.0) -> bpy.types.Object:
	if r2 is None or abs(r2 - r1) < 1e-5:
		bpy.ops.mesh.primitive_cylinder_add(radius=r1, depth=depth, location=at, rotation=rot, vertices=verts)
	else:
		bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth, location=at, rotation=rot, vertices=verts)
	obj = bpy.context.active_object
	obj.name = name
	return _finish_obj(obj, mat, bevel=bevel, segs=2, smooth=True, split_deg=42.0)


def torus(name: str, mat: str, major: float, minor: float, at, rot=(0, 0, 0),
		maj_s: int = 24, min_s: int = 10) -> bpy.types.Object:
	bpy.ops.mesh.primitive_torus_add(
		major_radius=major, minor_radius=minor, location=at, rotation=rot,
		major_segments=maj_s, minor_segments=min_s
	)
	obj = bpy.context.active_object
	obj.name = name
	return _finish_obj(obj, mat, bevel=0.0, smooth=True, split_deg=0.0)


def prism(name: str, mat: str, outline, thick: float, at, rot=(0, 0, 0),
		bevel: float = 0.002, taper: float = 1.0, axis: str = "Y") -> bpy.types.Object:
	bm = bmesh.new()
	if axis == "Y":
		verts = [bm.verts.new((x, 0.0, z)) for x, z in outline]
		vec = (0.0, thick, 0.0)
		back = (0.0, -thick * 0.5, 0.0)
	else:
		verts = [bm.verts.new((0.0, x, z)) for x, z in outline]
		vec = (thick, 0.0, 0.0)
		back = (-thick * 0.5, 0.0, 0.0)
	face = bm.faces.new(verts)
	ext = bmesh.ops.extrude_face_region(bm, geom=[face])
	moved = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
	bmesh.ops.translate(bm, vec=vec, verts=moved)
	if abs(taper - 1.0) > 1e-4:
		mid_c = sum((v.co for v in moved), Vector()) / max(1, len(moved))
		for v in moved:
			if axis == "Y":
				v.co.x = lerpf(mid_c.x, v.co.x, taper)
				v.co.z = lerpf(mid_c.z, v.co.z, taper)
			else:
				v.co.y = lerpf(mid_c.y, v.co.y, taper)
				v.co.z = lerpf(mid_c.z, v.co.z, taper)
	bmesh.ops.translate(bm, vec=back, verts=bm.verts)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)
	obj.location = at
	obj.rotation_euler = rot
	return _finish_obj(obj, mat, bevel=min(bevel, thick * 0.38), segs=2, smooth=True, split_deg=40.0)


def _catmull(pts, samples_per_seg: int):
	pts = [Vector(p) for p in pts]
	if len(pts) < 2:
		return pts
	ext = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
	out = []
	for i in range(1, len(ext) - 2):
		p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
		for s in range(samples_per_seg):
			t = s / samples_per_seg
			t2, t3 = t * t, t * t * t
			q = 0.5 * (
				2 * p1
				+ (-p0 + p2) * t
				+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
				+ (-p0 + 3 * p1 - 3 * p2 + p3) * t3
			)
			out.append(q)
	out.append(pts[-1])
	return out


def tube(name: str, mat: str, points, radius: float, segs: int = 10, sub: int = 5,
		ribbed: bool = False) -> bpy.types.Object:
	spine = _catmull(points, sub)
	bm = bmesh.new()
	rings = []
	prev_up = Vector((0.0, 0.0, 1.0))
	for idx, pt in enumerate(spine):
		if idx == 0:
			tan = (spine[1] - spine[0]).normalized()
		elif idx == len(spine) - 1:
			tan = (spine[-1] - spine[-2]).normalized()
		else:
			tan = (spine[idx + 1] - spine[idx - 1]).normalized()
		up = prev_up - tan * prev_up.dot(tan)
		if up.length < 1e-4:
			up = Vector((1.0, 0.0, 0.0)) if abs(tan.x) < 0.8 else Vector((0.0, 1.0, 0.0))
			up = (up - tan * up.dot(tan)).normalized()
		else:
			up.normalize()
		prev_up = up
		right = tan.cross(up).normalized()
		r_here = radius * (1.0 + 0.16 * math.sin(idx * PI * 0.85)) if ribbed else radius
		ring = []
		for k in range(segs):
			ang = TAU * k / segs
			ring.append(bm.verts.new(pt + (right * math.cos(ang) + up * math.sin(ang)) * r_here))
		rings.append(ring)
	for j in range(len(rings) - 1):
		for k in range(segs):
			k2 = (k + 1) % segs
			bm.faces.new((rings[j][k], rings[j][k2], rings[j + 1][k2], rings[j + 1][k]))
	bm.faces.new(rings[0][::-1])
	bm.faces.new(rings[-1])
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)
	return _finish_obj(obj, mat, bevel=0.0, smooth=True, split_deg=0.0)


## ---------------------------------------------------------------- drawing on a hull (Ronin, Apex)

def on_hull(profile, z: float, a: float) -> float:
	"""The `p` at which `profile` stands at height `z` toward azimuth `a`."""
	lo, hi = 0.02, PI - 0.02
	for _ in range(26):
		mid = (lo + hi) * 0.5
		if profile(mid, a).z > z:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


def azimuth_at(profile, z: float, y: float, side: float) -> float:
	"""The azimuth on `side` (1 the right) where the hull at height `z` is at depth `y`."""
	lo, hi = 0.0, PI
	for _ in range(24):
		mid = (lo + hi) * 0.5
		if profile(on_hull(profile, z, mid), mid).y > y:
			lo = mid
		else:
			hi = mid
	return side * (lo + hi) * 0.5


def hull_point(profile, z: float, a: float, out: float = 0.0):
	pt, normal, _, _ = sculpt_frame(profile, on_hull(profile, z, a), a, out=out)
	return pt, normal


def over_top(profile, across: float, start: float, end: float, n: int = 30):
	"""Points over the crown from front to back, `across` (a share of the
	hull's half width) off its middle; `start` and `end` are turns down from
	straight up, front (positive) and back (negative)."""
	out = []
	for i in range(n + 1):
		t = lerpf(start, end, i / n)
		rest = math.sqrt(max(0.0, 1.0 - across * across))
		d = Vector((across, math.sin(t) * rest, math.cos(t) * rest))
		pt, normal, _, _ = sculpt_frame(profile, math.acos(d.z), math.atan2(d.x, d.y))
		out.append((pt, normal))
	return out


def mesh_object(name: str, mat: str, verts, faces, split_deg: float = 40.0, outward=None) -> bpy.types.Object:
	"""A smooth-shaded mesh; with `outward` (a point inside) turned to face away from it."""
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata([tuple(v) for v in verts], [], faces)
	mesh.update()
	if outward is not None:
		c = Vector(outward)
		if sum((f.center - c).dot(f.normal) * f.area for f in mesh.polygons) < 0.0:
			mesh.flip_normals()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)
	return _finish_obj(obj, mat, smooth=True, split_deg=split_deg)


def ribbon(name: str, mat: str, points, width, height: float, closed: bool = False, sink: float = 0.0015) -> bpy.types.Object:
	"""A flat raised strip with sloped sides along `points` ([(place, normal)]);
	`width` a number or a callable of the way along it, 0 to 1."""
	n = len(points)
	verts, faces = [], []
	for i, (pt, normal) in enumerate(points):
		before = points[(i - 1) % n][0] if closed or i > 0 else pt
		after = points[(i + 1) % n][0] if closed or i < n - 1 else pt
		across = (after - before).cross(normal).normalized()
		w = (width(i / max(1, n - 1)) if callable(width) else width) * 0.5
		edge = min(w * 0.45, height)
		verts += [pt - across * w - normal * sink, pt - across * (w - edge) + normal * height,
				pt + across * (w - edge) + normal * height, pt + across * w - normal * sink]
	for i in range(n if closed else n - 1):
		j = (i + 1) % n
		for k in range(3):
			faces.append((i * 4 + k, i * 4 + k + 1, j * 4 + k + 1, j * 4 + k))
	obj = mesh_object(name, mat, verts, faces, split_deg=34.0)
	mesh = obj.data
	# Out of the hull, whichever way the line was drawn.
	if sum(mesh.polygons[i * 3 + 1].normal.dot(points[i][1]) for i in range(len(mesh.polygons) // 3)) < 0.0:
		mesh.flip_normals()
	return obj


def pod(name: str, mat: str, profile, outline, height: float, side: float, round_off: float = 0.35, sink: float = 0.002) -> bpy.types.Object:
	"""A raised patch on the hull's side: `outline` as (depth y, height z)
	points, seen from that side, its rim sloping up to `height` over the outer
	`round_off` of it."""
	cy = sum(q[0] for q in outline) / len(outline)
	cz = sum(q[1] for q in outline) / len(outline)
	rings = [(1.0, -sink), (1.0 - round_off * 0.25, height * 0.62), (1.0 - round_off * 0.6, height * 0.92), (1.0 - round_off, height), (0.4, height)]
	verts, faces = [], []
	n = len(outline)
	for share, out in rings:
		for y, z in outline:
			yy, zz = cy + (y - cy) * share, cz + (z - cz) * share
			verts.append(hull_point(profile, zz, azimuth_at(profile, zz, yy, side), out)[0])
	verts.append(hull_point(profile, cz, azimuth_at(profile, cz, cy, side), height)[0])
	for r in range(len(rings) - 1):
		for i in range(n):
			j = (i + 1) % n
			faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
	last = (len(rings) - 1) * n
	for i in range(n):
		faces.append((last + i, last + (i + 1) % n, len(verts) - 1))
	return mesh_object(name, mat, verts, faces, split_deg=44.0, outward=(0.0, cy, cz))


def rounded(points, sub: int = 4):
	"""A smooth closed outline through `points`."""
	n = len(points)
	out = []
	for i in range(n):
		p0, p1, p2, p3 = (Vector(points[(i + k) % n]) for k in (-1, 0, 1, 2))
		for s in range(sub):
			t = s / sub
			q = 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3)
			out.append((q.x, q.y))
	return out


def bump(x: float, middle: float, wide: float) -> float:
	return math.exp(-((x - middle) / wide) ** 2)


## ---------------------------------------------------------------- shared pieces (the five field helmets)

def plate_shape(name: str, mat: str, verts, faces, thick: float = 0.0, bevel: float = 0.0014,
		split_deg: float = 14.0, outward=(0.0, 0.0, -0.01)) -> bpy.types.Object:
	"""A hard plate from its own corners: flat faces, `thick` inward, its
	edges cut by `bevel`."""
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata([tuple(v) for v in verts], [], faces)
	bm = bmesh.new()
	bm.from_mesh(mesh)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(mesh)
	bm.free()
	mesh.update()
	c = Vector(outward)
	if sum((f.center - c).dot(f.normal) * f.area for f in mesh.polygons) < 0.0:
		mesh.flip_normals()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)
	obj.data.materials.append(material(mat))
	for f in mesh.polygons:
		f.use_smooth = True
	if thick > 0.0:
		so = obj.modifiers.new("Thick", "SOLIDIFY")
		so.thickness = thick
		so.offset = -1.0
	if bevel > 0.0:
		bv = obj.modifiers.new("Bevel", "BEVEL")
		bv.width = bevel
		bv.segments = 1
		bv.limit_method = "ANGLE"
		bv.angle_limit = math.radians(20.0)
	es = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
	es.split_angle = math.radians(split_deg)
	es.use_edge_angle = True
	return obj


def loft(name: str, mat: str, rings, around: bool = True, cap: bool = False, ends: bool = False, **kw) -> bpy.types.Object:
	"""Flat plates between `rings`, each a list of corners on the wearer's
	right (+X) from the front's middle backward, mirrored to the left.
	`around` closes them behind (the last corner is the back's middle);
	`cap` fills the first ring, `ends` the open ends."""
	full = []
	for ring in rings:
		pts = [Vector(q) for q in ring]
		other = [Vector((-q.x, q.y, q.z)) for q in pts]
		if around:
			full.append(pts + other[-2:0:-1])
		else:
			full.append(other[:0:-1] + pts)
	n = len(full[0])
	verts = [q for ring in full for q in ring]
	faces = []
	for j in range(len(full) - 1):
		for i in range(n if around else n - 1):
			k = (i + 1) % n
			faces.append((j * n + i, j * n + k, (j + 1) * n + k, (j + 1) * n + i))
	if cap:
		faces.append(tuple(range(n)))
	if ends:
		faces.append(tuple(j * n for j in range(len(full))))
		faces.append(tuple(j * n + n - 1 for j in range(len(full)))[::-1])
	return plate_shape(name, mat, verts, faces, **kw)


def both(build) -> None:
	for side in (-1.0, 1.0):
		build(side)


def side_plate(name: str, mat: str, outline, x_in: float, x_out: float, side: float, inset: float = 0.82,
		lean_z: float = 0.0, lean_y: float = 0.0, bevel: float = 0.0012) -> bpy.types.Object:
	"""A thick plate on the side of the head with sloped edges: `outline` in
	(depth y, height z); `lean_z` and `lean_y` bring its foot and its front in."""
	cy = sum(q[0] for q in outline) / len(outline)
	cz = sum(q[1] for q in outline) / len(outline)
	n = len(outline)
	verts = []
	for x, share in ((x_in, 1.0), (lerpf(x_in, x_out, 0.55), 1.0), (x_out, inset)):
		for y, z in outline:
			yy, zz = cy + (y - cy) * share, cz + (z - cz) * share
			verts.append(Vector((side * (x + (zz - cz) * lean_z - (yy - cy) * lean_y), yy, zz)))
	faces = [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(2) for i in range(n)]
	faces.append(tuple(range(2 * n, 3 * n)))
	return plate_shape(name, mat, verts, faces, bevel=bevel, outward=(0.0, cy, cz))


def sheet(name: str, mat: str, f, a0: float, a1: float, top, low, cols: int, rows: int, thick: float = 0.0035,
		split_deg: float = 0.0, middle: float = 0.0) -> bpy.types.Object:
	"""One sculpted sheet `f(z, a)` between the heights `top(a)` and
	`low(a)`; `middle` crowds its columns toward the face's middle."""
	verts, faces = [], []
	for j in range(rows + 1):
		for i in range(cols + 1):
			u = i / cols * 2.0 - 1.0
			u = (1.0 - middle) * u + middle * u ** 3
			a = lerpf(a0, a1, (u + 1.0) * 0.5)
			verts.append(f(lerpf(top(a), low(a), j / rows), a))
	for j in range(rows):
		for i in range(cols):
			b = j * (cols + 1) + i
			faces.append((b, b + 1, b + cols + 2, b + cols + 1))
	obj = mesh_object(name, mat, verts, faces, split_deg=0.0, outward=(0.0, 0.0, -0.05))
	if thick > 0.0:
		so = obj.modifiers.new("Thick", "SOLIDIFY")
		so.thickness = thick
		so.offset = -1.0
		so.use_rim_only = True
	es = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
	es.split_angle = math.radians(split_deg if split_deg > 0.0 else 50.0)
	es.use_edge_angle = True
	return obj


def jaw_p(z: float, a: float, out: float = 0.0, rx: float = 0.117, front: float = 0.138, back: float = 0.140, taper: float = 0.30) -> Vector:
	"""The dark lining under the plates: close round the hood, in at the jaw."""
	low = smoothstep(-0.03, -0.150, z)
	x, y = math.sin(a), math.cos(a)
	ry = (front if y > 0.0 else back) - (0.018 if y > 0.0 else 0.040) * low
	return min_hood_clear(Vector((x * (rx * (1.0 - taper * low) + out), y * (ry + out), z)), 0.0035 + out)


def lining(mat: str, top: float, front_low: float, back_low: float, **kw) -> None:
	"""The dark lining all round, and the gaiter from it into the suit's collar."""
	low = lambda a: lerpf(back_low, front_low, smoothstep(-0.7, 0.9, math.cos(a)))
	sheet("Lining", mat, lambda z, a: jaw_p(z, a, **kw), 0.0, TAU, lambda a: top, low, 40, 8, thick=0.0)


def gaiter(mat: str = "hood") -> None:
	verts, faces = [], []
	# Over the suit's throat, which the hidden head leaves open, then in to the neck.
	rings = [(-0.095, 0.092, 0.112, 0.0), (-0.125, 0.081, 0.100, 0.004), (-0.150, 0.073, 0.094, 0.004), (-0.163, 0.067, 0.091, 0.002), (-0.184, 0.057, 0.058, -0.018)]
	for z, rx, ry, cy in rings:
		verts += [Vector((math.sin(TAU * i / 24) * rx, cy + math.cos(TAU * i / 24) * ry, z)) for i in range(24)]
	for j in range(len(rings) - 1):
		faces += [(j * 24 + i, j * 24 + (i + 1) % 24, (j + 1) * 24 + (i + 1) % 24, (j + 1) * 24 + i) for i in range(24)]
	mesh_object("Gaiter", mat, verts, faces, split_deg=0.0, outward=(0.0, 0.0, -0.14))


## `ActorSkin.lamp_at` in Blender's axes; the barrel runs 0.052 either way
## along Y, 0.015 across.
LAMP = Vector((0.138, 0.060, 0.050))
ALONG = (PI * 0.5, 0.0, 0.0)


def lamp_clamp(ring: str, foot: str, width: float = 0.026, reach: float = 0.034, at: float = 0.0) -> None:
	"""A collar round the lamp's barrel on a foot that goes into the shell."""
	c = LAMP + Vector((0.0, at, 0.0))
	cyl("LampRing", ring, 0.0185, width, c, ALONG, verts=14, bevel=0.0015)
	box("LampFoot", foot, (reach, width * 0.92, 0.021), c - Vector((reach * 0.5, 0.0, 0.0)), bevel=0.002)


def bay(mat: str, y: float, z: float, half: float = 0.066, tall: float = 0.028, deep: float = 0.030) -> None:
	"""A sunk frame round the vitals strip (`HelmetModel.VITALS`, its middle at depth `y`)."""
	h = tall * 0.5
	outer = [(-half, -h), (half, -h), (half, h), (-half, h)]
	verts, faces = [], []
	for wide, grow, back in ((0.026, 0.010, -deep), (0.005, 0.005, 0.002), (0.0, 0.0, 0.002), (0.0, 0.0, -0.002)):
		for x, dz in outer:
			verts.append(Vector((x + math.copysign(wide, x), y - back, z + dz + math.copysign(grow, dz))))
	for j in range(3):
		faces += [(j * 4 + i, j * 4 + (i + 1) % 4, (j + 1) * 4 + (i + 1) % 4, (j + 1) * 4 + i) for i in range(4)]
	faces.append((12, 13, 14, 15))
	plate_shape("Bay", mat, verts, faces, bevel=0.0, outward=(0.0, 0.0, z))


def behind(name: str, mat: str, rings, thick: float = 0.006, split_deg: float = 11.0) -> None:
	"""A plate round the back of the head: `rings` of corners on the right,
	from the side to the back's middle, mirrored."""
	rows = [[(-x, y, z) for x, y, z in ring] + [(x, y, z) for x, y, z in ring[-2::-1]] for ring in rings]
	n = len(rows[0])
	faces = [(j * n + i, j * n + i + 1, j * n + i + n + 1, j * n + i + n) for j in range(len(rows) - 1) for i in range(n - 1)]
	plate_shape(name, mat, [q for row in rows for q in row], faces, thick=thick, bevel=0.0016, split_deg=split_deg)


## ---------------------------------------------------------------- 1. Scav ("Patchwork")

def scav() -> None:
	"""Scav Visor (Caleb's pick, "Patchwork"): an old steel pot with a short
	brim and a flared skirt, a dent and a riveted patch, a leather strap round
	it, welding goggles with one round and one square lens, a rubber gas mask
	with one filter can on the left, and olive cloth wound under the jaw."""

	def pot_p(p, a):
		d = Vector((math.sin(p) * math.sin(a), math.sin(p) * math.cos(a), math.cos(p)))
		n = 2.25
		k = 1.0 / (abs(d.x) ** n + abs(d.y) ** n + abs(d.z) ** n) ** (1.0 / n)
		pt = Vector((d.x * 0.117, d.y * 0.145, d.z * 0.134)) * k + Vector((0.0, -0.002, 0.006))
		front = max(0.0, math.cos(a))
		flare = smoothstep(0.040, -0.064, pt.z) * (1.0 - 0.7 * front)
		out = 0.017 * flare
		pt += Vector((math.sin(a) * out, math.cos(a) * out, 0.0))
		pt.y += 0.030 * front ** 1.6 * smoothstep(0.062, 0.026, pt.z)
		# The dent, up on the right of the brow.
		dent = (pt - Vector((0.043, 0.082, 0.105))).length
		pt -= Vector((0.3, 0.55, 0.75)) * (0.0085 * math.exp(-(dent / 0.017) ** 2) - 0.0022 * math.exp(-((dent - 0.026) / 0.008) ** 2))
		return min_hood_clear(pt)

	def rim_z(a):
		aa = abs((a + PI) % TAU - PI)
		return lerpf(0.026, -0.060, smoothstep(0.78, 1.50, aa)) - 0.006 * smoothstep(1.9, PI, aa)

	rim_p = lambda a: on_hull(pot_p, rim_z(a), a)
	sculpt_patch("Shell", "plate", pot_p, 0.0, rim_p, -PI, PI, 0.0045, cols=48, rows=17, closed=True, split_deg=50.0, offset_dir=-1.0)
	tube("Lip", "plate", [pot_p(rim_p(a), a) for a in np.linspace(-PI, PI, 61)], 0.0040, segs=6, sub=1)

	# The leather strap, higher in front than behind.
	strap = [hull_point(pot_p, 0.050 + 0.014 * math.cos(a), a) for a in np.linspace(0.0, TAU, 57)[:-1]]
	ribbon("Strap", "plate2", strap, 0.026, 0.0034, closed=True)

	# The patch over the crack, bent over the shell on the left.
	verts, faces = [], []
	place = lambda u, v: sculpt_frame(pot_p, 0.66 + v * 0.19 + u * 0.05, -0.76 + u * 0.23, out=0.0042)
	for j in range(5):
		for i in range(5):
			verts.append(place(i / 2.0 - 1.0, j / 2.0 - 1.0)[0])
	faces = [(j * 5 + i, j * 5 + i + 1, j * 5 + i + 6, j * 5 + i + 5) for j in range(4) for i in range(4)]
	plate_shape("Patch", "metal", verts, faces, thick=0.006, bevel=0.0008, split_deg=35.0)
	for u in (-0.72, 0.72):
		for v in (-0.74, 0.74):
			pt, normal, _, _ = place(u, v)
			cyl("PatchBolt", "metal", 0.0045, 0.0045, pt + normal * 0.0012, rot_outward(normal), r2=0.0026, verts=8)

	# The lamp, held by a steel band bolted over the strap.
	lamp_clamp("metal", "metal", 0.030, 0.026)
	pt, normal, _, _ = sculpt_frame(pot_p, on_hull(pot_p, 0.052, 1.13), 1.13, out=0.004)
	box("LampPlate", "metal", (0.030, 0.005, 0.060), pt, rot_forward(normal), bevel=0.0012)
	for dz in (-0.024, 0.024):
		q = pt + Vector((0.0, 0.0, dz)) + normal * 0.003
		cyl("PatchBolt", "metal", 0.0042, 0.004, q, rot_outward(normal), r2=0.0026, verts=8)

	# The gas mask: brow to chin, a nose bridge, full cheeks and a muzzle.
	def mask_f(z, a):
		x = math.sin(a)
		down = smoothstep(-0.02, -0.155, z)
		pt = min_hood_clear(Vector((x * (0.114 - 0.040 * down ** 1.4), math.cos(a) * (0.139 - 0.004 * down), z)), 0.003)
		ax = abs(pt.x)
		out = 0.022 * math.exp(-(ax / 0.017) ** 2) * bump(z, -0.052, 0.034)
		out += 0.012 * bump(ax, 0.052, 0.026) * bump(z, -0.062, 0.026)
		out += 0.024 * math.exp(-(ax / 0.044) ** 2.6) * bump(z, -0.112, 0.034)
		out -= 0.005 * bump(ax, 0.036, 0.010) * bump(z, -0.078, 0.024)
		pt.y += out * max(0.25, math.cos(a))
		pt.x += out * 0.4 * x
		return pt

	mask_low = lambda a: -0.153 + 0.048 * smoothstep(0.35, 1.30, abs(a))
	sheet("Mask", "rubber", mask_f, -1.32, 1.32, lambda a: 0.030, mask_low, 44, 26, middle=0.3)
	# Its outlet valve, a grille of spokes.
	way = Vector((0.0, 0.94, -0.30)).normalized()
	at = Vector((0.0, 0.158, -0.112))
	cyl("Outlet", "rubber", 0.034, 0.022, at, rot_outward(way), r2=0.030, verts=22, bevel=0.0025)
	torus("OutletRim", "plate2", 0.0275, 0.0040, at + way * 0.011, rot_outward(way), maj_s=22, min_s=6)
	cyl("OutletCap", "plate2", 0.015, 0.008, at + way * 0.012, rot_outward(way), verts=16, bevel=0.001)
	for k in range(3):
		spoke = Matrix.Rotation(PI * k / 3.0, 3, way) @ Vector((1.0, 0.0, 0.0))
		tube("Spoke", "plate2", [at + way * 0.0115 - spoke * 0.027, at + way * 0.0115 + spoke * 0.027], 0.0022, segs=5, sub=1)
	# The filter can, on the left only.
	way = Vector((-0.66, 0.66, -0.36)).normalized()
	at = Vector((-0.074, 0.112, -0.103))
	cyl("FilterNeck", "rubber", 0.021, 0.030, at - way * 0.012, rot_outward(way), verts=16)
	cyl("Filter", "plate2", 0.041, 0.038, at + way * 0.020, rot_outward(way), verts=24, bevel=0.003)
	cyl("FilterBand", "plate2", 0.0426, 0.007, at + way * 0.022, rot_outward(way), verts=24, bevel=0.0012)
	cyl("FilterCap", "rubber", 0.029, 0.003, at + way * 0.0398, rot_outward(way), verts=20)
	cyl("FilterCap", "metal", 0.009, 0.005, at + way * 0.0410, rot_outward(way), verts=12, bevel=0.001)

	# The goggles: one round lens, one square, in steel rims on a leather bed.
	def goggle_line(x):
		return Vector((x, 0.150 - 3.2 * x * x, -0.010))

	eye = goggle_line(0.047)
	way = Vector((0.20, 0.98, 0.0)).normalized()
	cyl("Goggle", "plate2", 0.040, 0.034, eye - way * 0.012, rot_outward(way), r2=0.035, verts=24, bevel=0.002)
	torus("GoggleRim", "metal", 0.0315, 0.0042, eye + way * 0.0055, rot_outward(way), maj_s=26, min_s=6)
	cyl("Glass", "glass", 0.0305, 0.003, eye + way * 0.0052, rot_outward(way), verts=24)
	turn = rot_outward(way)
	for (x0, y0), (x1, y1) in (((-0.012, -0.026), (-0.002, -0.004)), ((-0.002, -0.004), (0.010, 0.010)), ((-0.002, -0.004), (-0.015, 0.007)), ((0.010, 0.010), (0.013, 0.024))):
		ends = [eye + way * 0.0070 + turn.to_matrix() @ Vector((x, y, 0.0)) for x, y in ((x0, y0), (x1, y1))]
		tube("Crack", "glint", ends, 0.0005, segs=3, sub=1)
	eye = goggle_line(-0.050)
	way = Vector((-0.20, 0.98, 0.0)).normalized()
	turn = rot_forward(way)
	box("Goggle", "plate2", (0.078, 0.034, 0.064), eye - way * 0.012, turn, bevel=0.009, segs=3)
	box("GoggleRim", "metal", (0.069, 0.010, 0.055), eye + way * 0.0040, turn, bevel=0.0045, segs=2)
	box("Glass", "glass", (0.056, 0.004, 0.042), eye + way * 0.0085, turn, bevel=0.0015)
	box("GoggleBridge", "plate2", (0.030, 0.014, 0.018), (0.0, 0.147, -0.006), bevel=0.004)

	def goggle_strap(side):
		marks = [Vector((side * x, y, z)) for x, y, z in ((0.078, 0.126, -0.009), (0.099, 0.099, -0.006), (0.111, 0.072, -0.003), (0.113, 0.058, -0.002))]
		ribbon("GoggleStrap", "plate2", [(q, Vector((q.x * 1.3, q.y, 0.0)).normalized()) for q in marks], 0.026, 0.004)
		box("Buckle", "metal", (0.018, 0.005, 0.032), (side * 0.1025, 0.1005, -0.006), (0.0, 0.0, -side * 0.88), bevel=0.0012)

	both(goggle_strap)

	# The cloth: from under the skirt round the jaw, in slanting folds.
	def cloth_f(z, a):
		aa = abs((a + PI) % TAU - PI)
		fold = 0.0030 * math.sin(z * 150.0 + aa * 5.0) + 0.0016 * math.sin(z * 330.0 - aa * 8.0)
		low = smoothstep(-0.05, -0.165, z)
		fold *= smoothstep(1.10, 1.45, aa)
		q = Vector((math.sin(a) * (0.1215 - 0.040 * low + fold), math.cos(a) * ((0.137 if math.cos(a) > 0.0 else 0.142) - 0.036 * low + fold), z))
		return min_hood_clear(q, 0.004)

	gap = 1.10
	sheet("Wrap", "fabric", cloth_f, gap, TAU - gap, lambda a: -0.030, lambda a: -0.150 - 0.010 * smoothstep(0.0, 1.0, math.cos(a)), 40, 22, thick=0.0)
	tube("Wrap", "fabric", [Vector((math.sin(a) * 0.077, math.cos(a) * 0.100 + 0.002, -0.149 - 0.008 * max(0.0, math.cos(a)) + 0.002 * math.sin(a * 2.0)))
			for a in np.linspace(PI, PI * 3.0, 33)], 0.0110, segs=7, sub=1)
	gaiter()
	bay("plate2", -0.162, -0.078)


## ---------------------------------------------------------------- 2. Spotter ("Longwatch")

def spotter() -> None:
	"""Spotter Helmet (zoom; Caleb's pick, "Longwatch"): a light scout's shell
	cut high over big flat ear covers, a short straight brim over a framed
	dark visor, an angular cheek guard, a folded optic hinged on the left of
	the brow, a stub aerial and a battery on the back."""

	def egg_p(p, a):
		d = Vector((math.sin(p) * math.sin(a), math.sin(p) * math.cos(a), math.cos(p)))
		n = 2.12
		k = 1.0 / (abs(d.x) ** n + abs(d.y) ** n + abs(d.z) ** n) ** (1.0 / n)
		pt = Vector((d.x * 0.121, d.y * 0.150, d.z * 0.141)) * k + Vector((0.0, -0.004, 0.002))
		back = max(0.0, -math.cos(a))
		if pt.z < -0.02:
			pt.y += 0.010 * back * smoothstep(-0.02, -0.08, pt.z)
		return min_hood_clear(pt)

	def edge_z(a):
		aa = abs((a + PI) % TAU - PI)
		z = lerpf(0.022, 0.010, smoothstep(0.85, 1.2, aa))
		z = lerpf(z, -0.056, smoothstep(1.75, 2.15, aa))
		return z

	low = lambda a: on_hull(egg_p, edge_z(a), a)
	sculpt_patch("Shell", "plate", egg_p, 0.0, low, -PI, PI, 0.0045, cols=64, rows=20, closed=True, split_deg=50.0, offset_dir=-1.0)
	# A panel line along each side, over the crown's edge and round the back.
	def seams(side):
		marks = _catmull([(1.02, 0.030, 0.0), (1.10, 0.066, 0.0), (1.32, 0.092, 0.0), (1.72, 0.098, 0.0), (2.12, 0.082, 0.0), (2.42, 0.046, 0.0), (PI, 0.040, 0.0)], 6)
		ribbon("Seam", "rubber", [hull_point(egg_p, q.y, side * q.x) for q in marks], 0.0022, 0.0006)

	both(seams)

	# The brim: straight and short, thick at its edge.
	wide = 0.98
	verts, faces = [], []
	cols = 26
	for i in range(cols + 1):
		a = lerpf(-wide, wide, i / cols)
		root, _ = hull_point(egg_p, 0.040, a, 0.001)
		foot, _ = hull_point(egg_p, 0.016, a, 0.001)
		reach = 0.026 * math.cos(a * 1.35) ** 0.7
		tip = Vector((foot.x, foot.y, 0.0)) + Vector((math.sin(a) * 0.25, 1.0, 0.0)) * reach
		verts += [root, Vector((tip.x, tip.y, 0.0245)), Vector((tip.x, tip.y, 0.0145)), foot]
	for i in range(cols):
		for s in range(3):
			faces.append((i * 4 + s, i * 4 + s + 1, i * 4 + 5 + s, i * 4 + 4 + s))
	faces += [(0, 1, 2, 3), (cols * 4 + 3, cols * 4 + 2, cols * 4 + 1, cols * 4)]
	plate_shape("Brim", "plate", verts, faces, bevel=0.0012, split_deg=30.0)

	lining("rubber", 0.040, -0.146, -0.108)
	gaiter()

	# The visor, sunk in its rubber frame, a plate post at each temple.
	def visor_f(z, a, out=0.004):
		return jaw_p(z, a, out, front=0.140)

	vis_top = lambda a: 0.014
	vis_low = lambda a: -0.045 + 0.012 * bump(a, 0.0, 0.17) + 0.030 * smoothstep(0.55, 1.12, abs(a))
	sheet("Glass", "glass", visor_f, -1.12, 1.12, vis_top, vis_low, 32, 5, thick=0.0)
	frame = [(visor_f(vis_top(a) - 0.001, a, 0.0045), Vector((math.sin(a), math.cos(a), 0.0))) for a in np.linspace(-1.12, 1.12, 21)]
	frame += [(visor_f(vis_low(a), a, 0.0045), Vector((math.sin(a), math.cos(a), 0.0))) for a in np.linspace(1.12, -1.12, 33)]
	ribbon("VisorEdge", "rubber", frame, 0.009, 0.0045, closed=True)

	def post(side):
		ring = lambda x0, y0, z0: Vector((side * x0, y0, z0))
		verts = [ring(0.121, 0.052, 0.030), ring(0.109, 0.088, 0.022), ring(0.118, 0.062, -0.016), ring(0.125, 0.022, -0.020), ring(0.126, 0.012, 0.028)]
		plate_shape("Post", "plate", verts, [(0, 1, 2, 3, 4)], thick=0.006, bevel=0.001, split_deg=30.0)

	both(post)

	# The guard: a ridge over the nose, flat cheeks, a square chin.
	rows = [
		[(0.0, 0.158, -0.036), (0.022, 0.155, -0.037), (0.050, 0.140, -0.050), (0.088, 0.105, -0.042), (0.114, 0.050, -0.022), (0.121, 0.010, -0.012)],
		[(0.0, 0.166, -0.058), (0.024, 0.160, -0.060), (0.052, 0.142, -0.068), (0.086, 0.105, -0.064), (0.110, 0.052, -0.050), (0.119, 0.010, -0.044)],
		[(0.0, 0.156, -0.112), (0.025, 0.152, -0.112), (0.050, 0.134, -0.112), (0.078, 0.098, -0.106), (0.099, 0.050, -0.094), (0.109, 0.010, -0.086)],
		[(0.0, 0.140, -0.158), (0.024, 0.136, -0.157), (0.044, 0.120, -0.150), (0.066, 0.090, -0.138), (0.085, 0.048, -0.124), (0.095, 0.010, -0.112)],
	]
	loft("Guard", "plate2", rows, around=False, thick=0.006, bevel=0.0012, split_deg=18.0)

	def cheek(side):
		verts = [Vector((side * x, y, z)) for x, y, z in ((0.123, 0.014, -0.044), (0.090, 0.108, -0.074), (0.060, 0.139, -0.106), (0.053, 0.132, -0.146), (0.071, 0.100, -0.140), (0.108, 0.014, -0.104))]
		plate_shape("Cheek", "plate2", verts, [(0, 1, 5), (1, 4, 5), (1, 2, 3, 4)], thick=0.009, bevel=0.0014, split_deg=16.0)

	both(cheek)
	plate_shape("ChinPiece", "plate2", [Vector(q) for q in ((-0.022, 0.1460, -0.146), (0.022, 0.1460, -0.146), (0.028, 0.1400, -0.162), (-0.028, 0.1400, -0.162))],
			[(0, 1, 2, 3)], thick=0.010, bevel=0.0014)

	# Big flat ear covers, soft-cornered, in a rubber seat.
	ear = [(-0.076, 0.024), (-0.004, 0.024), (0.016, 0.004), (0.016, -0.070), (-0.002, -0.092), (-0.058, -0.092), (-0.088, -0.066), (-0.088, 0.008)]
	def ears(side):
		cy, cz = -0.036, -0.034
		side_plate("EarSeat", "rubber", [(cy + (y - cy) * 1.08, cz + (z - cz) * 1.07) for y, z in ear], 0.096, 0.123, side, 0.94, lean_z=0.10)
		side_plate("Ear", "plate2", ear, 0.108, 0.135, side, 0.80, lean_z=0.10)

	both(ears)

	# The optic, folded up along the left of the brow (the lens looks ahead).
	eye = Vector((-0.064, 0.147, 0.050))
	box("OpticBody", "plate2", (0.036, 0.036, 0.034), eye - Vector((0.0, 0.008, 0.0)), (0.0, 0.0, 0.10), bevel=0.004)
	cyl("Optic", "rubber", 0.0155, 0.060, eye - Vector((0.0, 0.002, 0.0)), ALONG, verts=18, bevel=0.0015)
	cyl("Lens0", "metal", 0.0165, 0.008, eye + Vector((0.0, 0.027, 0.0)), ALONG, verts=20, bevel=0.0012)
	cyl("LensLight", "visor", 0.0112, 0.002, eye + Vector((0.0, 0.0315, 0.0)), ALONG, verts=18)
	box("OpticArm", "plate2", (0.034, 0.016, 0.020), (-0.093, 0.118, 0.050), (0.0, 0.0, 0.82), bevel=0.003)
	cyl("OpticHinge", "metal", 0.010, 0.032, (-0.108, 0.096, 0.049), verts=14, bevel=0.0015)
	box("OpticFoot", "plate2", (0.014, 0.044, 0.024), (-0.115, 0.070, 0.047), (0.0, 0.0, 0.25), bevel=0.003)

	# The aerial on the left ear, no taller than the shell.
	cyl("AntennaBase", "plate2", 0.0070, 0.022, (-0.131, -0.030, 0.022), verts=10, bevel=0.001)
	cyl("Antenna", "rubber", 0.0042, 0.080, (-0.133, -0.034, 0.068), (0.06, 0.03, 0.0), r2=0.0032, verts=8)

	lamp_clamp("rubber", "plate2", 0.040, 0.026, -0.002)
	box("LampGrip", "plate2", (0.008, 0.024, 0.016), LAMP + Vector((0.0165, -0.002, 0.0)), bevel=0.0015)
	# The battery over the light bar.
	at, _ = hull_point(egg_p, -0.026, PI, 0.0)
	box("Battery", "plate2", (0.086, 0.028, 0.040), at + Vector((0.0, -0.002, 0.0)), (-0.10, 0.0, 0.0), bevel=0.005)
	bay("rubber", -0.150, -0.072, tall=0.024)

	# Mk2: a light round the brim's root and one down the crown.
	ribbon("Mk2Trim", "trim", [hull_point(egg_p, 0.046, a) for a in np.linspace(-0.88, 0.62, 21)], 0.0040, 0.0020)
	ribbon("Mk2Trim", "trim", over_top(egg_p, 0.0, 0.85, -1.05, 24), 0.0040, 0.0020)


## ---------------------------------------------------------------- 3. Seeker ("Listener")

def seeker() -> None:
	"""Seeker Helmet (scan; Caleb's pick, "Listener"): a faceted cowl with a
	flat plate set in its crown, over a dark glass band from ear to ear with
	a fine lit line in front, and one blank folded plate for a face. The back
	is plated shut: a band and a line there read as a second pair of eyes
	(Caleb)."""
	ledge = [(0.0, 0.168, 0.029), (0.064, 0.163, 0.029), (0.121, 0.086, 0.029), (0.129, -0.045, 0.029), (0.082, -0.158, 0.029), (0.0, -0.166, 0.029)]
	shell = [
		[(0.0, 0.058, 0.139), (0.036, 0.055, 0.139), (0.054, 0.030, 0.139), (0.055, -0.045, 0.139), (0.036, -0.074, 0.139), (0.0, -0.077, 0.139)],
		[(0.0, 0.117, 0.106), (0.052, 0.114, 0.106), (0.097, 0.062, 0.106), (0.099, -0.045, 0.106), (0.064, -0.129, 0.106), (0.0, -0.134, 0.106)],
		[(0.0, 0.156, 0.062), (0.061, 0.151, 0.062), (0.116, 0.081, 0.062), (0.123, -0.045, 0.062), (0.079, -0.152, 0.062), (0.0, -0.160, 0.062)],
		ledge,
	]
	loft("Shell", "plate", shell, cap=True, thick=0.004)
	# The ledge turns under and in, so the band sits in its shadow.
	loft("Ledge", "plate2", [ledge, [(x * 0.90, y * 0.90, 0.0245) for x, y, _ in ledge]], bevel=0.0)
	# The crown plate, lying on the crown and folding down over its front.
	crown = [[(0.0, -0.090, 0.141), (0.030, -0.088, 0.141)], [(0.0, -0.050, 0.1455), (0.040, -0.046, 0.1455)],
			[(0.0, 0.040, 0.1455), (0.042, 0.036, 0.1455)], [(0.0, 0.076, 0.134), (0.043, 0.074, 0.134)], [(0.0, 0.106, 0.1175), (0.026, 0.104, 0.1175)]]
	loft("Crown", "plate2", crown, around=False, thick=0.009, bevel=0.0018)

	band = lambda z, a, out=0.0: jaw_p(z, a, out + 0.0025, front=0.141, back=0.146)
	sheet("Band", "glass", band, 0.0, TAU, lambda a: 0.034, lambda a: -0.050, 56, 4, thick=0.0)
	line = lambda a: (band(0.003, a, 0.0004), Vector((math.sin(a), math.cos(a), 0.0)))
	ribbon("BandLight", "visor", [line(a) for a in np.linspace(-0.72, 0.72, 21)], 0.0052, 0.0014)

	lining("plate2", -0.030, -0.140, -0.120)
	gaiter()

	# The face: folded down its middle, narrowing to the chin.
	face = [
		[(0.0, 0.157, -0.021), (0.062, 0.142, -0.028), (0.117, 0.058, -0.007)],
		[(0.0, 0.164, -0.074), (0.053, 0.141, -0.080), (0.107, 0.066, -0.064)],
		[(0.0, 0.158, -0.118), (0.040, 0.137, -0.120), (0.080, 0.083, -0.112)],
		[(0.0, 0.142, -0.156), (0.026, 0.129, -0.150), (0.054, 0.092, -0.134)],
	]
	loft("Face", "plate", face, around=False, thick=0.006, split_deg=17.0)

	def ears(side):
		plate = [(0.036, -0.008), (-0.092, -0.008), (-0.084, -0.076), (-0.058, -0.093), (0.012, -0.093), (0.034, -0.070)]
		side_plate("Ear", "plate", plate, 0.108, 0.131, side, 0.86, lean_z=0.10)

	both(ears)
	# The back plate, up under the shell's ledge, with a rib down its middle,
	# and the stepped nape with the light bar.
	behind("Back", "plate", [
		[(0.123, -0.046, 0.027), (0.087, -0.143, 0.027), (0.0, -0.159, 0.027)],
		[(0.121, -0.046, -0.026), (0.088, -0.140, -0.026), (0.0, -0.157, -0.026)],
		[(0.117, -0.046, -0.066), (0.084, -0.134, -0.066), (0.0, -0.151, -0.066)],
		[(0.106, -0.046, -0.090), (0.076, -0.118, -0.090), (0.0, -0.136, -0.090)]])
	behind("Nape", "plate2", [
		[(0.111, -0.046, -0.084), (0.080, -0.124, -0.084), (0.0, -0.142, -0.084)],
		[(0.108, -0.046, -0.106), (0.078, -0.119, -0.106), (0.0, -0.137, -0.106)],
		[(0.094, -0.046, -0.124), (0.066, -0.100, -0.124), (0.0, -0.118, -0.124)]], 0.009)
	out = Vector((0.0, -1.0, 0.0))
	ribbon("BackRib", "plate2", [(Vector((0.0, y, z)), out) for y, z in ((-0.159, 0.025), (-0.157, -0.026), (-0.151, -0.066), (-0.145, -0.076))], 0.030, 0.0045)
	bay("plate2", -0.149, -0.092, tall=0.022)

	lamp_clamp("plate2", "plate2", 0.050, 0.030, -0.022)
	cyl("LampTail", "plate2", 0.0185, 0.018, LAMP + Vector((0.0, -0.056, 0.0)), (PI * 0.5, 0.0, 0.0), r2=0.009, verts=14, bevel=0.002)

	# Mk2: a light round the crown plate and one down each front edge.
	def edges(side):
		lines = [(0.0475, 0.034, 0.1405), (0.0475, 0.068, 0.1325)]
		lines = [(side * 0.046, -0.048, 0.1405)] + [(side * x, y, z) for x, y, z in lines] + [(side * 0.031, 0.110, 0.1125)]
		ribbon("Mk2Trim", "trim", [(Vector(q), Vector((0.0, 0.25, 1.0)).normalized()) for q in lines], 0.0038, 0.0022)

	both(edges)


## ---------------------------------------------------------------- 4. Warden ("Bastion")

def warden() -> None:
	"""Warden Helmet (threat, and an exo's closed helm; Caleb's pick,
	"Bastion"): thick slabs, a raised ridge from brow to nape, a heavy brow
	like the front of a bunker over a narrow lit slit, big cheek plates either
	side of a blunt jaw, thick ear plates with a sensor and two neck plates."""
	shell = [
		[(0.0, 0.050, 0.150), (0.036, 0.047, 0.150), (0.054, 0.026, 0.150), (0.054, -0.046, 0.150), (0.036, -0.066, 0.150), (0.0, -0.070, 0.150)],
		[(0.0, 0.111, 0.121), (0.050, 0.107, 0.121), (0.092, 0.060, 0.121), (0.096, -0.048, 0.121), (0.062, -0.114, 0.121), (0.0, -0.119, 0.121)],
		[(0.0, 0.156, 0.074), (0.061, 0.146, 0.074), (0.114, 0.082, 0.074), (0.121, -0.048, 0.074), (0.082, -0.143, 0.074), (0.0, -0.160, 0.074)],
		[(0.0, 0.160, 0.024), (0.064, 0.150, 0.024), (0.119, 0.086, 0.024), (0.126, -0.048, 0.024), (0.086, -0.150, 0.024), (0.0, -0.170, 0.024)],
	]
	loft("Shell", "plate", shell, cap=True, thick=0.004)

	def ridge(name, marks):
		pts = [Vector((0.0, y, z)) for y, z in marks]
		line = []
		for i, q in enumerate(pts):
			along = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
			line.append((q, Vector((0.0, -along.z, along.y)) * (1.0 if along.y < 0.0 and False else -1.0)))
		if line[len(line) // 2][1].z < 0.0:
			line = [(q, -normal) for q, normal in line]
		obj = ribbon(name, "plate", line, 0.070, 0.013, sink=0.006)
		bv = obj.modifiers.new("Bevel", "BEVEL")
		bv.width = 0.0012
		bv.segments = 1
		return obj

	ridge("Ridge", [(0.119, 0.114), (0.112, 0.121), (0.050, 0.150), (-0.070, 0.150), (-0.122, 0.121), (-0.160, 0.074), (-0.166, 0.040)])
	ridge("RidgeFoot", [(0.160, 0.066), (0.156, 0.074), (0.1205, 0.1125)])

	# The brow: 2 cm thick from temple to temple, its underside cut back.
	brow = [
		[(0.0, 0.156, 0.080), (0.062, 0.146, 0.080), (0.114, 0.084, 0.080), (0.121, 0.022, 0.080)],
		[(0.0, 0.178, 0.069), (0.068, 0.171, 0.069), (0.127, 0.093, 0.069), (0.132, 0.022, 0.069)],
		[(0.0, 0.183, 0.026), (0.070, 0.175, 0.026), (0.129, 0.095, 0.026), (0.134, 0.022, 0.026)],
		[(0.0, 0.174, 0.013), (0.067, 0.167, 0.013), (0.124, 0.090, 0.013), (0.128, 0.022, 0.013)],
		[(0.0, 0.140, 0.014), (0.056, 0.130, 0.014), (0.106, 0.074, 0.014), (0.112, 0.022, 0.014)],
	]
	loft("Brow", "plate", brow, around=False, ends=True, bevel=0.0022)

	lining("rubber", 0.030, -0.140, -0.130, taper=0.26)
	gaiter()
	slit = lambda z, a, out=0.0: jaw_p(z, a, out + 0.004, front=0.140)
	sheet("Glass", "glass", slit, -1.10, 1.10, lambda a: 0.018, lambda a: -0.040, 30, 3, thick=0.0)
	ribbon("SlitLight", "visor", [(slit(-0.006 + 0.005 * abs(a), a, 0.0004), Vector((math.sin(a), math.cos(a), 0.0))) for a in np.linspace(-0.80, 0.80, 21)], 0.0050, 0.0014)

	# The jaw: a blunt block down the middle, its shoulders up under the eyes.
	jaw = [
		[(0.0, 0.158, -0.036), (0.032, 0.156, -0.036), (0.046, 0.148, -0.027), (0.094, 0.104, -0.018), (0.121, 0.050, -0.006), (0.126, 0.024, -0.002)],
		[(0.0, 0.168, -0.048), (0.034, 0.165, -0.048), (0.052, 0.150, -0.046), (0.096, 0.106, -0.042), (0.121, 0.050, -0.036), (0.126, 0.024, -0.034)],
		[(0.0, 0.166, -0.104), (0.036, 0.162, -0.104), (0.052, 0.146, -0.104), (0.082, 0.102, -0.100), (0.108, 0.050, -0.092), (0.114, 0.024, -0.088)],
		[(0.0, 0.146, -0.166), (0.026, 0.143, -0.165), (0.044, 0.128, -0.156), (0.066, 0.092, -0.140), (0.090, 0.050, -0.122), (0.098, 0.024, -0.116)],
	]
	loft("Jaw", "plate", jaw, around=False, thick=0.006, split_deg=17.0)

	def cheeks(side):
		q = lambda x, y, z: Vector((side * x, y, z))
		verts = [q(0.133, 0.014, -0.026), q(0.084, 0.142, -0.066), q(0.056, 0.163, -0.078), q(0.047, 0.152, -0.152), q(0.072, 0.128, -0.156), q(0.115, 0.012, -0.110)]
		plate_shape("Cheek", "plate", verts, [(0, 1, 4, 5), (1, 2, 3, 4)], thick=0.014, bevel=0.0022, split_deg=12.0)
		# The air slot in the cheek's front face.
		mid = (verts[1] + verts[2] + verts[3] + verts[4]) * 0.25
		normal = (verts[2] - verts[1]).cross(verts[3] - verts[2]).normalized()
		normal *= 1.0 if normal.y > 0.0 else -1.0
		down = ((verts[3] + verts[4]) - (verts[1] + verts[2])).normalized()
		turn = rot_forward(normal, -down)
		box("SlotRim", "plate2", (0.017, 0.005, 0.056), mid, turn, bevel=0.0012)
		box("Slot", "rubber", (0.009, 0.007, 0.046), mid, turn, bevel=0.0008)
		# The ear plate and its sensor.
		ear = [(-0.062, 0.058), (0.006, 0.058), (0.020, 0.036), (0.016, -0.050), (0.004, -0.108), (-0.040, -0.108), (-0.096, -0.034), (-0.096, 0.024)]
		side_plate("Ear", "plate", ear, 0.104, 0.147, side, 0.80, lean_z=0.09, bevel=0.0022)
		at = Vector((side * 0.1475, -0.036, -0.002))
		cyl("SensorSeat", "plate2", 0.0150, 0.006, at, (0.0, side * PI * 0.5, 0.0), verts=18, bevel=0.001)
		cyl("Sensor", "visor", 0.0088, 0.009, at, (0.0, side * PI * 0.5, 0.0), verts=16, bevel=0.0015)

	both(cheeks)

	# Behind: a heavy band, and two neck plates, the light bar between them.
	behind("BackBand", "plate", [
		[(0.122, -0.060, 0.044), (0.080, -0.157, 0.044), (0.0, -0.166, 0.044)],
		[(0.131, -0.060, 0.032), (0.086, -0.168, 0.032), (0.0, -0.177, 0.032)],
		[(0.129, -0.060, -0.012), (0.084, -0.165, -0.012), (0.0, -0.174, -0.012)],
		[(0.117, -0.060, -0.030), (0.077, -0.149, -0.030), (0.0, -0.158, -0.030)]], 0.010)
	behind("NeckPlate", "plate2", [
		[(0.117, -0.056, -0.022), (0.080, -0.142, -0.022), (0.0, -0.152, -0.022)],
		[(0.112, -0.056, -0.074), (0.076, -0.134, -0.074), (0.0, -0.142, -0.074)]], 0.006)
	behind("NeckPlate", "plate", [
		[(0.114, -0.054, -0.070), (0.078, -0.139, -0.070), (0.0, -0.148, -0.070)],
		[(0.111, -0.054, -0.100), (0.075, -0.135, -0.100), (0.0, -0.144, -0.100)],
		[(0.100, -0.050, -0.124), (0.066, -0.112, -0.124), (0.0, -0.120, -0.124)]], 0.008)
	bay("plate2", -0.156, -0.084, tall=0.024)

	lamp_clamp("rubber", "plate2", 0.022, 0.022, 0.0)

	# Mk2: a light down each side of the ridge.
	def trims(side):
		marks = [(0.122, 0.112), (0.112, 0.121), (0.050, 0.150), (-0.070, 0.150), (-0.122, 0.121), (-0.158, 0.076)]
		up = [Vector((0.0, 0.7, 0.7)), Vector((0.0, 0.6, 0.8)), Vector((0.0, 0.2, 1.0)), Vector((0.0, -0.2, 1.0)), Vector((0.0, -0.6, 0.8)), Vector((0.0, -0.8, 0.6))]
		ribbon("Mk2Trim", "trim", [(Vector((side * 0.0385, y - (0.002 if y > 0.1 else 0.0), z)), n.normalized()) for (y, z), n in zip(marks, up)], 0.0042, 0.0050)

	both(trims)


## ---------------------------------------------------------------- 5. Ember ("Cold Eye")

def ember() -> None:
	"""Ember Helmet (thermal; Caleb's pick, "Cold Eye"): pale ceramic in three
	long pieces with two dark cooling channels between them, one big amber
	thermal lens over the right eye and a plain pane over the left, a breathing
	mask with two short hoses, three heat vents behind and a knitted collar."""

	def core_p(p, a):
		d = Vector((math.sin(p) * math.sin(a), math.sin(p) * math.cos(a), math.cos(p)))
		n = 2.25
		k = 1.0 / (abs(d.x) ** n + abs(d.y) ** n + abs(d.z) ** n) ** (1.0 / n)
		pt = Vector((d.x * 0.119, d.y * 0.147, d.z * 0.139)) * k + Vector((0.0, -0.003, 0.001))
		if pt.z < -0.03:
			pt.y += 0.012 * max(0.0, -math.cos(a)) * smoothstep(-0.03, -0.09, pt.z)
		return min_hood_clear(pt)

	# The dark core shows in the channels.
	sculpt_patch("Core", "rubber", core_p, 0.0, lambda a: on_hull(core_p, lerpf(-0.076, 0.016, smoothstep(-0.2, 0.5, math.cos(a))), a),
			-PI, PI, 0.0, cols=48, rows=16, closed=True, split_deg=60.0)

	# The middle piece, brow to nape, thick, its brow stepping out.
	def strip(x_of, out_of, t0, t1, n, name, mat):
		verts, faces = [], []
		cols = 8
		for i in range(n + 1):
			t = lerpf(t0, t1, i / n)
			half = x_of(t)
			row = []
			for j in range(cols + 1):
				x = lerpf(-half, half, j / cols)
				# On the hull straight over (x, t), found by its share of the width.
				d = Vector((x / 0.119, math.sin(t), math.cos(t)))
				d.normalize()
				pt, normal, _, _ = sculpt_frame(core_p, math.acos(max(-1.0, min(1.0, d.z))), math.atan2(d.x, d.y))
				pt.x = x
				row.append((pt, normal))
			rim = [(row[0][0], row[0][1], -0.002)] + [(q, m, out_of(t)) for q, m in row] + [(row[-1][0], row[-1][1], -0.002)]
			verts += [q + m * out for q, m, out in rim]
		w = cols + 3
		faces = [(i * w + j, i * w + j + 1, (i + 1) * w + j + 1, (i + 1) * w + j) for i in range(n) for j in range(w - 1)]
		faces += [tuple(range(w)), tuple(range(n * w, n * w + w))[::-1]]
		return plate_shape(name, mat, verts, faces, bevel=0.0018, split_deg=28.0)

	strip(lambda t: 0.058 - 0.004 * abs(t), lambda t: 0.0120 + 0.0060 * smoothstep(1.02, 1.22, t), 1.50, -2.02, 40, "Spine", "plate")

	# The side pieces: up to the channel, down to the ear, round the temple.
	def flank(side):
		verts, faces = [], []
		cols, rows = 30, 12
		def at(a, share):
			x_top = 0.076
			lo_z = lerpf(-0.070, 0.018, smoothstep(-0.10, 0.62, math.cos(a)))
			p_hi = on_hull(core_p, lo_z, a)
			# Up to where the hull comes in to the channel's edge.
			lo, hi = 0.02, p_hi
			for _ in range(22):
				mid = (lo + hi) * 0.5
				if abs(core_p(mid, a).x) < x_top:
					lo = mid
				else:
					hi = mid
			return sculpt_frame(core_p, lerpf(hi, p_hi, share), a)
		a0, a1 = 0.60, 2.55
		for i in range(cols + 1):
			a = side * lerpf(a0, a1, i / cols)
			line = [at(a, j / rows) for j in range(rows + 1)]
			end = min(i, cols - i)
			out = 0.0085 if end > 0 else -0.001
			verts.append(line[0][0] - line[0][1] * 0.001)
			verts += [q + m * out for q, m, _, _ in line]
			verts.append(line[-1][0] - line[-1][1] * 0.001)
		w = rows + 3
		faces = [(i * w + j, i * w + j + 1, (i + 1) * w + j + 1, (i + 1) * w + j) for i in range(cols) for j in range(w - 1)]
		plate_shape("Shell", "plate", verts, faces, bevel=0.0, split_deg=32.0, outward=(0.0, 0.0, -0.01))
		ear = [(-0.078, 0.022), (-0.052, 0.034), (0.010, 0.034), (0.042, -0.040), (0.012, -0.074), (-0.056, -0.074), (-0.082, -0.040)]
		side_plate("Ear", "plate", ear, 0.104, 0.136, side, 0.80, lean_z=0.08, bevel=0.0022)
		# The cheek plate from the ear to the mask, and a dark duct under it.
		q = lambda x, y, z: Vector((side * x, y, z))
		verts = [q(0.128, 0.026, -0.010), q(0.121, 0.062, -0.010), q(0.099, 0.108, -0.040), q(0.066, 0.143, -0.060), q(0.054, 0.148, -0.084), q(0.088, 0.110, -0.080), q(0.120, 0.034, -0.052)]
		plate_shape("Cheek", "plate", verts, [(0, 1, 2, 6), (2, 5, 6), (2, 3, 4, 5)], thick=0.009, bevel=0.0018, split_deg=14.0)
		verts = [q(0.119, 0.030, -0.044), q(0.088, 0.106, -0.074), q(0.056, 0.140, -0.080), q(0.050, 0.138, -0.140), q(0.074, 0.100, -0.132), q(0.103, 0.030, -0.104)]
		plate_shape("Duct", "plate2", verts, [(0, 1, 4, 5), (1, 2, 3, 4)], thick=0.006, bevel=0.0014, split_deg=14.0)
		# The hose, half sunk along the jaw between its two ends.
		run = [q(0.116, 0.030, -0.078), q(0.112, 0.062, -0.104), q(0.090, 0.104, -0.123), q(0.062, 0.136, -0.122)]
		tube("Hose", "rubber", run, 0.0125, segs=10, sub=5)
		way = (run[1] - run[0]).normalized()
		cyl("HoseEnd", "plate2", 0.0165, 0.032, run[0] + way * 0.004, rot_outward(way), r2=0.0150, verts=14, bevel=0.002)
		way = (run[3] - run[2]).normalized()
		cyl("HoseEnd", "plate", 0.0165, 0.020, run[3] - way * 0.002, rot_outward(way), verts=14, bevel=0.003)

	both(flank)

	# Under the brow: the dark socket, the pane on the left, the lens on the right.
	lining("rubber", 0.030, -0.128, -0.096)
	pane = lambda z, a: jaw_p(z, a, 0.0060, front=0.140)
	pane_low = lambda a: -0.046 + 0.018 * smoothstep(0.55, 1.05, abs(a)) + 0.016 * bump(a, 0.0, 0.20)
	sheet("Glass", "glass", pane, -1.02, 1.02, lambda a: 0.018, pane_low, 28, 4, thick=0.0)
	rim = [(pane(0.012, a), Vector((math.sin(a), math.cos(a), 0.0))) for a in np.linspace(-1.02, 1.02, 19)]
	rim += [(pane(pane_low(a), a), Vector((math.sin(a), math.cos(a), 0.0))) for a in np.linspace(1.02, -1.02, 25)]
	ribbon("PaneRim", "plate2", rim, 0.009, 0.0040, closed=True)
	way = Vector((0.10, 0.99, 0.0)).normalized()
	eye = Vector((0.053, 0.150, -0.006))
	turn = rot_outward(way)
	cyl("LensMount", "plate2", 0.040, 0.044, eye - way * 0.018, turn, verts=28, bevel=0.003)
	cyl("Lens", "plate2", 0.0375, 0.018, eye + way * 0.008, turn, r2=0.0345, verts=28, bevel=0.0018)
	torus("LensRing", "rubber", 0.0305, 0.0045, eye + way * 0.0165, turn, maj_s=28, min_s=6)
	cyl("LensGlass", "lens", 0.0290, 0.003, eye + way * 0.0165, turn, verts=26)
	torus("LensGlow", "dim", 0.0125, 0.0011, eye + way * 0.0178, turn, maj_s=24, min_s=4)
	box("LensArm", "plate2", (0.030, 0.018, 0.026), (0.093, 0.114, -0.004), (0.0, 0.0, -0.85), bevel=0.004)

	# The breathing mask: a ridge down the nose, cheekbones, a blunt chin.
	mask = [
		[(0.0, 0.160, -0.022), (0.014, 0.156, -0.024), (0.026, 0.148, -0.038), (0.044, 0.143, -0.052)],
		[(0.0, 0.176, -0.056), (0.022, 0.172, -0.056), (0.046, 0.150, -0.062), (0.064, 0.138, -0.064)],
		[(0.0, 0.180, -0.068), (0.026, 0.175, -0.068), (0.045, 0.151, -0.082), (0.058, 0.136, -0.086)],
		[(0.0, 0.170, -0.112), (0.025, 0.165, -0.112), (0.040, 0.148, -0.114), (0.052, 0.130, -0.114)],
		[(0.0, 0.150, -0.160), (0.022, 0.146, -0.158), (0.034, 0.134, -0.152), (0.044, 0.116, -0.144)],
	]
	loft("Mask", "plate2", mask, around=False, thick=0.006, split_deg=12.0)
	both(lambda side: box("Vent", "rubber", (0.0032, 0.006, 0.017), (side * 0.0205, 0.1665, -0.106), (0.18, 0.0, -side * 0.18), bevel=0.0008))
	line = [Vector((x, y, z)) for x, y, z in ((-0.020, 0.1765, -0.078), (-0.014, 0.1800, -0.070), (0.014, 0.1800, -0.070), (0.020, 0.1765, -0.078))]
	ribbon("MaskLine", "rubber", [(q, Vector((0.0, 1.0, 0.1)).normalized()) for q in line], 0.0040, 0.0010)
	plate_shape("ChinPiece", "plate2", [Vector(q) for q in ((-0.016, 0.161, -0.140), (0.016, 0.161, -0.140), (0.022, 0.151, -0.163), (-0.022, 0.151, -0.163))],
			[(0, 1, 2, 3)], thick=0.010, bevel=0.0014)

	# Behind: three hooded vents, lit deep inside, and the base with the light bar.
	for z in (0.050, 0.018, -0.014):
		pt, normal = hull_point(core_p, z, PI, 0.0135)
		turn = rot_forward(normal)
		box("BackVent", "rubber", (0.084, 0.004, 0.015), pt, turn, bevel=0.0012)
		box("BackGlow", "dim", (0.068, 0.0045, 0.0032), pt + turn.to_matrix() @ Vector((0.0, 0.0006, -0.0030)), turn, bevel=0.0)
		box("BackHood", "plate", (0.092, 0.010, 0.005), pt + turn.to_matrix() @ Vector((0.0, 0.0, 0.0095)), turn, bevel=0.0022)
	rows = [[(-x, y, z) for x, y, z in ring] + [(x, y, z) for x, y, z in ring[-2::-1]] for ring in (
		[(0.121, 0.020, -0.056), (0.116, -0.060, -0.058), (0.080, -0.134, -0.060), (0.0, -0.158, -0.060)],
		[(0.116, 0.020, -0.092), (0.110, -0.060, -0.090), (0.076, -0.124, -0.092), (0.0, -0.146, -0.092)],
		[(0.106, 0.020, -0.108), (0.098, -0.060, -0.106), (0.066, -0.110, -0.106), (0.0, -0.128, -0.106)])]
	plate_shape("Base", "plate2", [Vector(q) for row in rows for q in row],
			[(j * 7 + i, j * 7 + i + 1, j * 7 + i + 8, j * 7 + i + 7) for j in range(2) for i in range(6)], thick=0.006, split_deg=30.0)
	bay("plate2", -0.156, -0.078, tall=0.022)

	# The knitted collar.
	verts, faces = [], []
	cols = 72
	rings = [(-0.094, 0.103, 0.122), (-0.108, 0.0985, 0.118), (-0.130, 0.0900, 0.109), (-0.144, 0.0850, 0.102), (-0.152, 0.071, 0.084)]
	for k, (z, rx, ry) in enumerate(rings):
		for i in range(cols):
			a = TAU * i / cols
			rib = 0.0016 * (1.0 if i % 2 else -1.0) if 0 < k < 4 else 0.0
			verts.append(Vector((math.sin(a) * (rx + rib), math.cos(a) * (ry + rib) + 0.002, z - 0.020 * max(0.0, math.cos(a)))))
	faces = [(j * cols + i, j * cols + (i + 1) % cols, (j + 1) * cols + (i + 1) % cols, (j + 1) * cols + i) for j in range(len(rings) - 1) for i in range(cols)]
	mesh_object("Collar", "fabric", verts, faces, split_deg=0.0, outward=(0.0, 0.0, -0.13))
	gaiter()

	lamp_clamp("rubber", "rubber", 0.034, 0.024, 0.0)

	# Mk2: a light in each cooling channel.
	for across in (-0.555, 0.555):
		ribbon("Mk2Trim", "trim", over_top(core_p, across, 0.95, -1.25, 26), 0.0042, 0.0016)


## ---------------------------------------------------------------- 6. Ronin (Cyber-Samurai Battle Kabuto)

def ronin() -> None:
	"""Ronin Kabuto (Caleb's pick, "Wandering Blade"): a round black bowl with
	raised ribs edged in gold, a short riveted peak, a small crescent with one
	tip broken off, four flared crimson neck lames tied with gold cord whose
	front corners turn back, a sculpted black face mask with two lit slots in
	its mouth under a dark eye strip, and an indigo cloth wound under the jaw
	and knotted behind."""
	bowl_p = battle_profile(
		r=(0.126, 0.150, 0.137),
		centre=(0.0, -0.002, 0.006),
		n_power=2.15,
		crown_flat=0.0,
		temple_bevel=0.0,
		brow_jut=0.0,
		visor_recess=0.0,
		cheek_hollow=0.0,
		chin_taper=0.0,
		chin_jut=0.0,
		nape_cut=0.0,
		rear_bustle=0.0,
	)
	sculpt_patch("Shell", "plate2", bowl_p, 0.0, 1.44, -PI, PI, 0.0, cols=44, rows=11, closed=True)
	for across, wide in ((0.0, 0.034), (0.46, 0.015), (-0.46, 0.015), (0.80, 0.013), (-0.80, 0.013)):
		line = over_top(bowl_p, across, 1.24, -1.40, 22)
		ribbon("RibEdge", "metal", line, wide + 0.0024, 0.0050)
		ribbon("Rib", "plate2", line, wide, 0.0095)

	# The peak: a riveted band on the brow that runs out into a short brim.
	brow = lambda a: 1.17 + 0.09 * (abs(a) / 1.15) ** 2
	edge = lambda a: 1.50 - 0.04 * (abs(a) / 1.15) ** 2

	def peak_p(p, a):
		pt = bowl_p(p, a)
		k = smoothstep(1.27, 1.52, p) * max(0.0, math.cos(a * 1.12)) ** 0.8
		pt += Vector((math.sin(a) * 0.014, math.cos(a) * 0.046, 0.0)) * k
		pt.z += 0.010 * k
		return pt

	sculpt_patch("Brim", "plate2", peak_p, brow, edge, -1.15, 1.15, 0.0045, cols=30, rows=8, out_push=0.009, split_deg=50.0)
	rim = [(sculpt_frame(peak_p, edge(a), a, out=0.0112)[0]) for a in np.linspace(-1.15, 1.15, 25)]
	tube("BrimEdge", "metal", rim, 0.0026, segs=6, sub=1)
	for a in (-0.98, -0.5, 0.5, 0.98):
		pt, normal, _, _ = sculpt_frame(peak_p, brow(a) + 0.045, a, out=0.0138)
		cyl("Rivet", "metal", 0.0036, 0.003, pt, rot_outward(normal), r2=0.002, verts=8)

	# The crescent, its left tip snapped off.
	outline = []
	for i in range(15):
		t = lerpf(-1.32, 1.12, i / 14)
		outline.append((math.sin(t) * 0.062, 0.062 - math.cos(t) * 0.062))
	outline += [(0.0475, 0.0395), (0.0455, 0.0330), (0.0425, 0.0325)]
	for i in range(13):
		t = lerpf(0.92, -1.22, i / 12)
		outline.append((math.sin(t) * 0.0545, 0.0735 - math.cos(t) * 0.0545))
	# Blender's +X is the wearer's right.
	outline = [(-x, z) for x, z in outline][::-1]
	root_at = sculpt_frame(bowl_p, 1.17, 0.0, out=0.0)[0]
	lean = (0.10, 0.0, 0.0)
	at = root_at + Vector((0.0, 0.026, 0.004))
	prism("Crest", "metal", outline, 0.005, at, lean, bevel=0.0012)
	cyl("CrestMon", "metal", 0.0125, 0.010, at + Vector((0.0, 0.0, 0.010)), (PI * 0.5 + 0.10, 0.0, 0.0), verts=20, bevel=0.0015)
	box("CrestFoot", "plate2", (0.014, 0.030, 0.014), at + Vector((0.0, -0.014, 0.004)), bevel=0.002)

	# Four lames round the back, each flaring out below the one above.
	tall, low, high = 0.041, -0.120, 0.030
	front = 1.10

	def lame_p(z, a, out=0.0):
		down = (high - z) / (high - low)
		grow = 0.010 + 0.044 * down ** 1.15 + out
		return Vector((math.sin(a) * (0.128 + grow), math.cos(a) * (0.150 + grow) - 0.002, z))

	def lame_n(z, a):
		return Vector((math.sin(a), math.cos(a), 0.25)).normalized()

	for k in range(4):
		z1 = high - k * 0.0375
		z0 = max(low, z1 - tall)
		step = -0.0022 * k + 0.0066
		verts, faces = [], []
		cols = 28
		for i in range(cols + 1):
			a = lerpf(front, TAU - front, i / cols)
			for z, out in ((z1, step - 0.005), (z0, step), (z0, step - 0.0045), (z1, step - 0.0095)):
				verts.append(lame_p(z, a, out))
		for i in range(cols):
			for s in range(4):
				faces.append((i * 4 + s, i * 4 + (s + 1) % 4, i * 4 + 4 + (s + 1) % 4, i * 4 + 4 + s))
		faces += [(0, 1, 2, 3), (cols * 4 + 3, cols * 4 + 2, cols * 4 + 1, cols * 4)]
		mesh_object("Lame", "plate", verts, faces, split_deg=30.0, outward=(0.0, 0.0, -0.03))
		# Gold along its foot and up both front ends.
		foot = [lame_p(lerpf(z1, z0, j / 3), front, lerpf(step - 0.005, step, j / 3)) for j in range(3)]
		foot += [lame_p(z0, lerpf(front, TAU - front, i / cols), step - 0.0015) for i in range(cols + 1)]
		foot += [lame_p(lerpf(z0, z1, (j + 1) / 3), TAU - front, lerpf(step, step - 0.005, (j + 1) / 3)) for j in range(3)]
		tube("LameEdge", "metal", foot, 0.0023, segs=5, sub=1)
		# Crossed gold cord.
		for a in (front + 0.12, 1.78, 2.66, TAU - 2.66, TAU - 1.78, TAU - front - 0.12):
			z = z1 - 0.012
			for lean_way in (-1.0, 1.0):
				ends = [lame_p(z + 0.006 * s, a + 0.034 * s * lean_way, step + 0.0002) for s in (-1.0, 0.0, 1.0)]
				ribbon("Lace", "metal", [(q, lame_n(z, a)) for q in ends], 0.0038, 0.0022)

	# The top lame's front corners turn out and back.
	for side in (-1.0, 1.0):
		verts, faces, rim = [], [], []
		n = 9
		start = lame_p(0.010, side * front, 0.0035)
		out_way = Vector((side * math.sin(front), math.cos(front), 0.0))
		along = Vector((side * math.cos(front), -math.sin(front), 0.0))
		for i in range(n + 1):
			turn = lerpf(0.0, 2.7, i / n)
			r = 0.0155
			mid = start - along * (math.sin(turn) * r) + out_way * (r - math.cos(turn) * r)
			if i == n:
				mid += along * 0.012 + out_way * 0.003
			normal = (-along * math.sin(turn) - out_way * -math.cos(turn)).normalized()
			drop = 0.006 * i / n
			for z in (0.031, -0.010 - drop):
				for thick in (0.0, 0.0035):
					verts.append(Vector((mid.x, mid.y, z)) + normal * (thick - 0.0018))
		for i in range(n):
			b, c = i * 4, i * 4 + 4
			faces += [(b, b + 2, c + 2, c), (b + 1, c + 1, c + 3, b + 3), (b, c, c + 1, b + 1), (b + 2, b + 3, c + 3, c + 2)]
		faces += [(0, 1, 3, 2), (n * 4, n * 4 + 2, n * 4 + 3, n * 4 + 1)]
		obj = mesh_object("Fukigaeshi", "plate", verts, faces, split_deg=36.0)
		bm = bmesh.new()
		bm.from_mesh(obj.data)
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		bm.to_mesh(obj.data)
		bm.free()
		mids = [(verts[i * 4] + verts[i * 4 + 1]) * 0.5 for i in range(n + 1)]
		lows = [(verts[i * 4 + 2] + verts[i * 4 + 3]) * 0.5 for i in range(n + 1)]
		tube("LameEdge", "metal", mids + lows[::-1], 0.0023, segs=5, sub=1)

	# The mask: one sculpted sheet from under the eyes to the chin.
	def face_p(z, a):
		x = math.sin(a)
		down = smoothstep(-0.03, -0.150, z)
		rx = 0.115 - 0.044 * down ** 1.3
		ry = 0.146 - 0.012 * down
		pt = min_hood_clear(Vector((x * rx, math.cos(a) * ry, z)), 0.003)
		ax = abs(pt.x)
		out = 0.0
		# Nose: a narrow bridge widening to the tip, cut under sharply.
		run = smoothstep(0.012, -0.040, z)
		under = 1.0 - smoothstep(-0.043, -0.053, z)
		out += (0.012 + 0.026 * run) * under * math.exp(-(ax / (0.0085 + 0.0085 * run)) ** 2.4)
		out += 0.011 * bump(ax, 0.0165, 0.0075) * bump(z, -0.041, 0.0095)
		# Cheekbones, the hollows under them and the lines from the nose.
		out += 0.019 * bump(ax, 0.060, 0.026) * bump(z, -0.022 - 0.12 * max(0.0, ax - 0.05), 0.014)
		out -= 0.006 * bump(ax, 0.066, 0.022) * bump(z, -0.066, 0.020)
		out -= 0.005 * bump(ax, 0.027 + 0.30 * max(0.0, -0.045 - z), 0.0055) * smoothstep(-0.034, -0.050, z) * (1.0 - smoothstep(-0.085, -0.105, z))
		# The mouth: scowling lips round a deep slot.
		mouth = -0.074 - 7.0 * ax * ax
		lip = 1.0 - smoothstep(0.030, 0.043, ax)
		out += 0.0095 * lip * (bump(z, mouth + 0.0155, 0.0060) + bump(z, mouth - 0.0165, 0.0065))
		out -= 0.009 * lip * bump(z, mouth, 0.0095)
		# A jutting chin with a hollow over it, and a jaw line.
		out -= 0.004 * bump(ax, 0.0, 0.03) * bump(z, -0.106, 0.007)
		out += 0.016 * bump(ax, 0.0, 0.026) * bump(z, -0.130, 0.015)
		out += 0.007 * bump(ax, 0.052, 0.018) * bump(z, -0.112, 0.016)
		pt.y += out * max(0.2, math.cos(a))
		pt.x += out * 0.5 * x
		return pt

	mask_top = lambda a: -0.009 - 0.010 * bump(abs(a), 0.42, 0.22) + 0.012 * bump(a, 0.0, 0.12) + 0.012 * smoothstep(0.8, 1.35, abs(a))
	mask_low = lambda a: -0.150 + 0.040 * smoothstep(0.45, 1.42, abs(a))
	cols, rows = 50, 36
	verts, faces = [], []
	for j in range(rows + 1):
		for i in range(cols + 1):
			# Closer together in the middle, where the shapes are finest.
			u = i / cols * 2.0 - 1.0
			a = 1.42 * (0.55 * u + 0.45 * u ** 3)
			verts.append(face_p(lerpf(mask_top(a), mask_low(a), j / rows), a))
	for j in range(rows):
		for i in range(cols):
			b = j * (cols + 1) + i
			faces.append((b, b + 1, b + cols + 2, b + cols + 1))
	mask = mesh_object("Face", "plate2", verts, faces, split_deg=0.0, outward=(0.0, 0.0, -0.07))
	so = mask.modifiers.new("Thick", "SOLIDIFY")
	so.thickness = 0.004
	so.offset = -1.0
	so.use_rim_only = True
	for k in range(2):
		slot = []
		for i in range(9):
			x = lerpf(-0.029, 0.029, i / 8)
			z = -0.0695 - 7.0 * x * x - k * 0.0095
			q = face_p(z, math.asin(x / 0.10))
			slot.append((Vector((x, q.y - 0.0005, z)), Vector((0.0, 1.0, 0.0))))
		ribbon("Vent", "glow", slot, 0.0040, 0.0018)

	# The eye strip, set back under the peak, in a black frame.
	def strip_p(p, a):
		z = lerpf(0.050, -0.030, p)
		return min_hood_clear(Vector((math.sin(a) * 0.116, math.cos(a) * 0.1435, z)), 0.002)

	sculpt_patch("Glass", "glass", strip_p, 0.0, 1.0, -1.34, 1.34, 0.003, cols=28, rows=2)

	# Cloth: over the jaw's sides, then wound twice round the neck, a gold
	# clasp in front and a knot with two tails behind.
	def coif_p(p, a):
		z = lerpf(0.040, -0.150, p)
		down = smoothstep(-0.05, -0.15, z)
		fold = 0.0016 * math.sin(p * 21.0 + abs(a) * 3.0)
		return min_hood_clear(Vector((math.sin(a) * (0.1185 - 0.030 * down + fold), math.cos(a) * (0.139 - 0.020 * down + fold) - 0.003, z)), 0.002)

	sculpt_patch("Coif", "fabric", coif_p, 0.0, 1.0, 1.05, TAU - 1.05, 0.0, cols=24, rows=7, split_deg=0.0)
	for k, (z, rx, ry, dip) in enumerate(((-0.140, 0.092, 0.112, 0.016), (-0.158, 0.088, 0.106, 0.018), (-0.174, 0.081, 0.097, 0.016))):
		ring = []
		for i in range(25):
			a = TAU * i / 24
			ring.append(Vector((math.sin(a) * rx, math.cos(a) * ry - 0.004, z - dip * max(0.0, math.cos(a)) + 0.003 * math.sin(a * 2.0 + k * 2.1))))
		tube("Wrap", "fabric", ring, 0.0125 - k * 0.0010, segs=6, sub=1)
	box("Clasp", "metal", (0.026, 0.008, 0.009), (0.0, 0.1135, -0.174), (0.25, 0.0, 0.0), bevel=0.0025)
	box("Knot", "fabric", (0.030, 0.024, 0.026), (0.0, -0.124, -0.158), bevel=0.009, segs=3)
	for side in (-1.0, 1.0):
		tail = [(Vector((side * (0.008 + 0.017 * t), -0.126 - 0.016 * math.sin(t * 2.2), -0.162 - 0.046 * t)), Vector((side * 0.25, -1.0, 0.15)).normalized())
				for t in np.linspace(0.0, 1.0, 6)]
		strip = ribbon("Tail", "fabric", tail, lambda t: 0.013 + 0.011 * t, 0.0025)
		back = strip.modifiers.new("Thick", "SOLIDIFY")
		back.thickness = 0.003


## ---------------------------------------------------------------- 7. Apex (Slipstream Racing Helm)

def apex() -> None:
	"""Apex Helmet (scan, racing; Caleb's pick, "Slipstream"): a white shell
	drawn back to a point, two dark channels over the crown, a wide visor swept
	back round the sides in a black rubber edge, an orange stripe from the point
	down behind the ears, teardrop ear covers, angled chin vents, a dark chin
	piece and base rim, and a fairing that runs into the lamp on the right."""

	def hull_p(p, a):
		d = Vector((math.sin(p) * math.sin(a), math.sin(p) * math.cos(a), math.cos(p)))
		n = 2.2
		k = 1.0 / (abs(d.x) ** n + abs(d.y) ** n + abs(d.z) ** n) ** (1.0 / n)
		pt = Vector((d.x * 0.126, d.y * 0.147, d.z * 0.146)) * k + Vector((0.0, -0.002, -0.002))
		front = max(0.0, math.cos(a))
		back = max(0.0, -math.cos(a))
		# Drawn back to a ledge, long over it and quick under it.
		above = pt.z - 0.042
		pull = math.exp(-abs(above) / 0.075) if above > 0.0 else math.exp(-(abs(above) / 0.052) ** 1.15)
		pt.y -= 0.056 * back ** 1.5 * pull
		# Narrow at the jaw, the chin carried forward.
		if pt.z < 0.0:
			low = smoothstep(0.0, -0.145, pt.z)
			pt.x *= 1.0 - (0.10 + 0.24 * front) * low
			pt.y += 0.024 * front ** 2 * smoothstep(-0.03, -0.12, pt.z)
			pt.y += 0.018 * back * low
			# A keel down the chin.
			pt.y += 0.006 * front * bump(pt.x, 0.0, 0.03) * low
		return min_hood_clear(pt)

	def base_z(a):
		return lerpf(-0.088, -0.136, smoothstep(-1.0, 0.95, math.cos(a)))

	wide = 1.62
	vis_top_z = lambda a: 0.047 + 0.006 * bump(abs(a), 0.46, 0.17) - 0.036 * smoothstep(0.45, wide, abs(a)) ** 1.3
	vis_bot_z = lambda a: -0.064 + 0.073 * smoothstep(0.36, wide, abs(a)) ** 0.92
	top_p = lambda a: on_hull(hull_p, vis_top_z(a), a)
	bot_p = lambda a: on_hull(hull_p, vis_bot_z(a), a)
	base_p = lambda a: on_hull(hull_p, base_z(a), a)

	# The shell in three: over the visor, the sides and back, the chin.
	sculpt_patch("Shell", "plate", hull_p, 0.0, lambda a: top_p(a) if abs(a) <= wide else on_hull(hull_p, 0.010, a), -PI, PI, 0.0,
			cols=64, rows=18, closed=True, split_deg=50.0)
	sculpt_patch("Shell", "plate", hull_p, lambda a: on_hull(hull_p, 0.010, a), base_p, wide, TAU - wide, 0.0, cols=40, rows=12, split_deg=50.0)
	sculpt_patch("Chin", "plate", hull_p, bot_p, base_p, -wide, wide, 0.0, cols=44, rows=10, split_deg=50.0)

	# The visor, a little proud of the shell, and its rubber edge.
	def visor_p(p, a):
		pt = hull_p(p, a)
		mid = lerpf(top_p(a), bot_p(a), 0.5)
		half = max(0.02, (bot_p(a) - top_p(a)) * 0.5)
		return pt + Vector((math.sin(a), math.cos(a), 0.0)) * (0.0035 * max(0.0, 1.0 - ((p - mid) / half) ** 2))

	sculpt_patch("Glass", "glass", visor_p, top_p, bot_p, -wide, wide, 0.0, cols=44, rows=10, split_deg=0.0, out_push=0.0006)
	loop = [hull_point(hull_p, vis_top_z(a), a) for a in np.linspace(-wide, wide, 41)]
	loop += [hull_point(hull_p, vis_bot_z(a), a) for a in np.linspace(wide, -wide, 41)[1:-1]]
	ribbon("VisorEdge", "rubber", loop, 0.0115, 0.0052, closed=True, sink=0.003)

	# Two channels over the crown, joined under the point.
	for across in (-0.43, 0.43):
		line = over_top(hull_p, across, 1.22, -1.245, 34)
		ribbon("Channel", "rubber", line, 0.0135, 0.0012)
	ledge = [hull_point(hull_p, 0.0355, a) for a in np.linspace(PI - 0.36, PI + 0.36, 13)]
	ribbon("Channel", "rubber", ledge, 0.013, 0.0014)

	for side in (-1.0, 1.0):
		# The stripe, from the point down behind the ear to the rim.
		marks = _catmull([(PI - 0.36, 0.034, 0.0), (2.42, 0.013, 0.0), (2.06, -0.030, 0.0), (1.80, -0.074, 0.0), (1.73, -0.098, 0.0)], 7)
		sweep = [hull_point(hull_p, q.y, side * q.x) for q in marks]
		ribbon("StripeBed", "rubber", sweep, lambda t: 0.0165 + 0.021 * t, 0.0010)
		ribbon("Stripe", "plate2", sweep, lambda t: 0.0135 + 0.021 * t, 0.0020)
		# The ear's teardrop in its dark surround.
		drop = [(0.012, -0.002), (0.026, -0.028), (0.020, -0.052), (-0.008, -0.056), (-0.040, -0.034), (-0.058, -0.004), (-0.046, 0.012), (-0.014, 0.010)]
		around = [(-0.016 + (y + 0.016) * 1.17, -0.021 + (z + 0.021) * 1.20) for y, z in drop]
		pod("EarSeat", "rubber", hull_p, rounded(around, 3), 0.0065, side, 0.12)
		pod("Ear", "plate", hull_p, rounded(drop, 3), 0.0140, side, 0.32)
		# Chin vents: a dark slot in a sharp frame.
		vent = [(0.066, -0.066), (0.112, -0.094), (0.105, -0.116), (0.078, -0.104)]
		pod("VentRim", "plate", hull_p, [(0.088 + (y - 0.088) * 1.26, -0.095 + (z + 0.095) * 1.32) for y, z in vent], 0.0030, side, 0.10)
		pod("Vent", "rubber", hull_p, vent, 0.0042, side, 0.10)
		# One fine seam from the channel to the temple.
		seam = _catmull([(0.62, 0.118, 0.0), (1.02, 0.086, 0.0), (1.30, 0.050, 0.0), (1.95, 0.044, 0.0), (2.45, 0.050, 0.0)], 5)
		ribbon("Seam", "rubber", [hull_point(hull_p, q.y, side * q.x) for q in seam], 0.0022, 0.0006)

	# The dark chin piece and the rim round the base.
	chin_top = lambda a: on_hull(hull_p, base_z(a) + 0.024 - 0.020 * smoothstep(0.22, 0.40, abs(a)), a)
	sculpt_patch("ChinPiece", "rubber", hull_p, chin_top, base_p, -0.42, 0.42, 0.0, cols=16, rows=3, out_push=0.0055, split_deg=30.0)
	rim = [hull_point(hull_p, base_z(a) + 0.003, a) for a in np.linspace(0.0, TAU, 57)[:-1]]
	ribbon("Rim", "rubber", rim, 0.013, 0.0055, closed=True, sink=0.004)

	# A recess at the back for the vitals strip.
	def back_quad(name, mat, hw0, hw1, z0, z1, out):
		quad = lambda z, w: [hull_point(hull_p, z, PI + s * math.asin(min(1.0, w / 0.122)), out)[0] for s in np.linspace(-1.0, 1.0, 9)]
		verts = quad(z1, hw1) + quad((z0 + z1) * 0.5, (hw0 + hw1) * 0.5) + quad(z0, hw0)
		faces = [(j * 9 + i, j * 9 + i + 1, j * 9 + i + 10, j * 9 + i + 9) for j in range(2) for i in range(8)]
		obj = mesh_object(name, mat, verts, faces, split_deg=0.0, outward=(0.0, 0.0, -0.05))
		so = obj.modifiers.new("Thick", "SOLIDIFY")
		so.thickness = 0.005
		so.offset = -1.0

	back_quad("Bay", "rubber", 0.082, 0.068, -0.084, -0.050, 0.004)

	# A dark gaiter from the rim down into the suit's collar.
	verts, faces = [], []
	for z, rx, ry, cy in ((-0.108, 0.084, 0.108, 0.004), (-0.135, 0.076, 0.098, 0.006), (-0.180, 0.062, 0.064, 0.004)):
		verts += [Vector((math.sin(TAU * i / 24) * rx, cy + math.cos(TAU * i / 24) * ry, z)) for i in range(24)]
	for j in range(2):
		faces += [(j * 24 + i, j * 24 + (i + 1) % 24, (j + 1) * 24 + (i + 1) % 24, (j + 1) * 24 + i) for i in range(24)]
	mesh_object("Gaiter", "hood", verts, faces, split_deg=0.0, outward=(0.0, 0.0, -0.14))

	# The fairing behind the lamp (`ActorSkin.lamp_at`), growing out of the shell.
	verts, faces = [], []
	segs = 14
	stations = [(0.034, 0.0178), (0.030, 0.0195), (0.014, 0.0210), (-0.008, 0.0200), (-0.032, 0.0155), (-0.054, 0.0085), (-0.068, 0.0015)]
	for y, r in stations:
		back_way = (0.034 - y) / 0.102
		c = Vector((lerpf(0.138, 0.114, back_way ** 1.8), y, 0.050 - 0.006 * back_way))
		for i in range(segs):
			t = TAU * i / segs
			verts.append(c + Vector((math.cos(t) * r, 0.0, math.sin(t) * r * 0.95)))
	for j in range(len(stations) - 1):
		for i in range(segs):
			faces.append((j * segs + i, j * segs + (i + 1) % segs, (j + 1) * segs + (i + 1) % segs, (j + 1) * segs + i))
	faces.append(tuple(range(segs))[::-1])
	mesh_object("Fairing", "plate", verts, faces, split_deg=50.0, outward=(0.13, 0.0, 0.05))


BUILDERS = {
	"scav": scav,
	"spotter": spotter,
	"seeker": seeker,
	"warden": warden,
	"ember": ember,
	"ronin": ronin,
	"apex": apex,
}


## ---------------------------------------------------------------- validation & studio

def validate(name: str) -> bool:
	depsgraph = bpy.context.evaluated_depsgraph_get()
	found_parts = set()
	bad_mats = set()
	total_tris = 0
	mn = Vector((1e9, 1e9, 1e9))
	mx = Vector((-1e9, -1e9, -1e9))
	lamp_hits = 0
	vitals_hits = 0
	hood_pokes = 0
	lamp_pt = Vector((0.138, 0.060, 0.050))

	for obj in bpy.context.scene.objects:
		if obj.type != "MESH":
			continue
		part = obj.name.split(".")[0].split("_0")[0]
		found_parts.add(part)
		for m in obj.data.materials:
			slot = m.name.split(".")[0] if m else ""
			if slot not in VALID_SLOTS:
				bad_mats.add(slot)
		eval_obj = obj.evaluated_get(depsgraph)
		me = eval_obj.to_mesh()
		me.calc_loop_triangles()
		total_tris += len(me.loop_triangles)
		mw = obj.matrix_world
		for v in me.vertices:
			w = mw @ v.co
			mn.x, mn.y, mn.z = min(mn.x, w.x), min(mn.y, w.y), min(mn.z, w.z)
			mx.x, mx.y, mx.z = max(mx.x, w.x), max(mx.y, w.y), max(mx.z, w.z)
			if (w - lamp_pt).length < 0.013:
				lamp_hits += 1
			if abs(w.x) < 0.085 and -0.09 <= w.z <= -0.02 and w.y < -0.185:
				vitals_hits += 1
			if w.z > -0.125:
				d_hood = (
					((w.x - HOOD_C.x) / HOOD_R.x) ** 2
					+ ((w.y - HOOD_C.y) / HOOD_R.y) ** 2
					+ ((w.z - HOOD_C.z) / HOOD_R.z) ** 2
				) ** 0.5
				if d_hood < 1.005:
					hood_pokes += 1
		eval_obj.to_mesh_clear()

	missing = [p for p in REQUIRED_PARTS[name] if p not in found_parts]
	ok = not missing and not bad_mats
	size = mx - mn
	print(
		f"[{name}] tris={total_tris} size=({size.x:.3f}, {size.y:.3f}, {size.z:.3f}) "
		f"bounds=({mn.x:.3f}..{mx.x:.3f}, {mn.y:.3f}..{mx.y:.3f}, {mn.z:.3f}..{mx.z:.3f}) "
		f"lamp_hits={lamp_hits} vitals_hits={vitals_hits} hood_pokes={hood_pokes}"
	)
	if missing:
		print(f"  ERROR missing parts: {missing}", file=sys.stderr)
	if bad_mats:
		print(f"  ERROR invalid material slots: {sorted(bad_mats)}", file=sys.stderr)
	if total_tris > 14000:
		print(f"  WARNING high triangle count: {total_tris}", file=sys.stderr)
	return ok


def _stitch(shots, out_path: str, cell_w: int = 320, cell_h: int = 320) -> None:
	try:
		from PIL import Image
		ims = [Image.open(p).convert("RGB") for p in shots]
		sheet = Image.new("RGB", (cell_w * len(ims), cell_h))
		for i, im in enumerate(ims):
			sheet.paste(im, (cell_w * i, 0))
		sheet.save(out_path)
		return
	except ImportError:
		pass
	rows = []
	for p in shots:
		im = bpy.data.images.load(p)
		arr = np.array(im.pixels[:], dtype=np.float32).reshape((im.size[1], im.size[0], 4))
		rows.append(arr)
		bpy.data.images.remove(im)
	joined = np.concatenate(rows, axis=1)
	out_im = bpy.data.images.new("sheet", width=cell_w * len(shots), height=cell_h, alpha=False)
	out_im.pixels.foreach_set(joined.ravel())
	out_im.filepath_raw = out_path
	out_im.file_format = "PNG"
	out_im.save()
	bpy.data.images.remove(out_im)


def render(out: str, name: str, show_mk2: bool = False) -> str:
	for obj in bpy.context.scene.objects:
		if obj.name.split(".")[0].startswith("Mk2Trim"):
			obj.hide_render = not show_mk2
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.samples = 24
	scene.cycles.device = "CPU"
	scene.render.resolution_x = 480
	scene.render.resolution_y = 480
	scene.view_settings.view_transform = "Standard"
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.14, 0.16, 0.19, 1.0)
	scene.world = world

	bpy.ops.object.light_add(type="SUN", rotation=(0.75, 0.25, 0.65))
	key = bpy.context.active_object
	key.data.energy = 3.2
	key.data.color = (1.0, 0.97, 0.92)
	bpy.ops.object.light_add(type="SUN", rotation=(1.05, -0.35, -2.35))
	rim = bpy.context.active_object
	rim.data.energy = 1.6
	rim.data.color = (0.72, 0.84, 1.0)

	cam_data = bpy.data.cameras.new("cam")
	cam_data.type = "ORTHO"
	cam_data.ortho_scale = 0.44
	cam = bpy.data.objects.new("cam", cam_data)
	scene.collection.objects.link(cam)
	scene.camera = cam

	angles = [(0.0, 0.06), (0.65, 0.14), (PI * 0.5, 0.04), (PI, 0.06)]
	shots = []
	for i, (az, el) in enumerate(angles):
		d = Vector((math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el)))
		cam.location = d * 1.5
		cam.rotation_euler = (d * -1).to_track_quat("-Z", "Y").to_euler()
		path = os.path.join(tempfile.gettempdir(), f"{name}_{i}.png")
		scene.render.filepath = path
		bpy.ops.render.render(write_still=True)
		shots.append(path)

	out_file = os.path.join(out, f"{name}.png")
	_stitch(shots, out_file, 480, 480)
	for p in shots:
		if os.path.exists(p):
			os.remove(p)
	return out_file


def _stack_sheets(paths, out_path: str) -> None:
	if len(paths) <= 1:
		return
	imgs = []
	for p in paths:
		im = bpy.data.images.load(p)
		arr = np.array(im.pixels[:], dtype=np.float32).reshape((im.size[1], im.size[0], 4))
		imgs.append(arr)
		bpy.data.images.remove(im)
	stacked = np.concatenate(list(reversed(imgs)), axis=0)
	h, w, _ = stacked.shape
	out_im = bpy.data.images.new("all_sheet", width=w, height=h, alpha=False)
	out_im.pixels.foreach_set(stacked.ravel())
	out_im.filepath_raw = out_path
	out_im.file_format = "PNG"
	out_im.save()
	bpy.data.images.remove(out_im)


def main() -> None:
	a = args()
	only = a.get("only", ",".join(ALL_HELMETS)).split(",")
	show_mk2 = bool(a.get("mk2", False))
	sheet_paths = []
	all_ok = True
	for name in only:
		name = name.strip()
		if not name:
			continue
		bpy.ops.wm.read_factory_settings(use_empty=True)
		global _ACTIVE_PALETTE
		_ACTIVE_PALETTE = HELMET_PALETTES[name]
		BUILDERS[name]()
		if not validate(name):
			all_ok = False
		if a.get("out"):
			os.makedirs(a["out"], exist_ok=True)
			sheet_paths.append(render(a["out"], name, show_mk2=show_mk2))
		if a.get("export"):
			os.makedirs(a["export"], exist_ok=True)
			bpy.ops.object.select_all(action="DESELECT")
			for obj in bpy.context.scene.objects:
				if obj.type == "MESH":
					obj.hide_render = False
					obj.select_set(True)
			bpy.ops.export_scene.gltf(
				filepath=os.path.join(a["export"], f"helm_{name}.glb"),
				use_selection=True,
				export_apply=True,
				export_format="GLB",
				export_yup=True,
				export_materials="EXPORT",
			)
	if a.get("out") and len(sheet_paths) > 1:
		_stack_sheets(sheet_paths, os.path.join(a["out"], "all_helmets.png"))
	if not all_ok:
		sys.exit(1)


main()
