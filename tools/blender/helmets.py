"""All seven helmets in Verge, modelled in Blender (`HelmetModel.MODELS`).
Each is a set of named parts, every part one material slot named for the
helmet kit's material it takes in the game ("plate", "plate2", "fabric",
"metal", "rubber", "hood", "glow", "dim", "visor", "glass", "trim", "glint"),
so the game paints it in the worn frame's colours (`HelmetModel._from_model`).

	blender --background --python tools/blender/helmets.py -- --out /tmp/helmets
	blender --background --python tools/blender/helmets.py -- --export assets/gear/helmets

Laid out around the middle of a head of `HelmetModel.HEAD` (0.27 x 0.31 x 0.31)
in metres: Blender +Y is the face's front (-Z in Godot once exported Y-up),
+X its right, +Z up. Each helmet encloses the hood (`HelmetModel.R` at
0.92 x 0.86 x 0.93, 0.023 down), leaves the right brow clear for the lamp
(`ActorSkin.lamp_at`, around (+0.138, +0.06, +0.05)) and keeps the back of
the head clear for the vitals strip (`ActorSkin.vitals_offset`).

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
	"glow", "dim", "visor", "glass", "trim", "glint",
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
		"plate2": (0.07, 0.07, 0.08, 1.0),
		"metal": (0.78, 0.62, 0.34, 1.0),
		"accent": (1.0, 0.68, 0.25, 1.0),
	},
	"apex": {
		"plate": (0.78, 0.79, 0.78, 1.0),
		"plate2": (0.12, 0.13, 0.15, 1.0),
		"accent": (1.0, 0.45, 0.15, 1.0),
	},
}

REQUIRED_PARTS = {
	"scav": ["Shell", "Glass", "Crack"],
	"spotter": ["Shell", "Glass", "Lens0", "Mk2Trim"],
	"seeker": ["Shell", "Glass", "Fin", "Mk2Trim"],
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


## ---------------------------------------------------------------- 1. Scav (Trench-Raider Battle Pot)

def scav() -> None:
	"""Junker / Scav Visor: welded wasteland Stahlhelm/combat pot with flat-crested
	crown, flared ballistic ear skirts, canted bolted steel brow brim, proud
	riveted seam band, welded crown spine, octagonal armored monocular optic +
	welded slit eye, V-tapered tactical gas mask with swept cheek filter cans,
	corrugated respirator hose, and woven neck wrap."""
	shell_p = battle_profile(
		r=(0.118, 0.146, 0.145),
		centre=(0.0, -0.002, 0.004),
		n_power=2.7,
		crown_flat=0.018,
		temple_bevel=0.014,
		brow_jut=0.022,
		brow_z=0.042,
		brow_drop=0.010,
		visor_recess=0.0,
		cheek_hollow=0.0,
		chin_taper=0.0,
		chin_jut=0.0,
		nape_cut=0.0,
		rear_bustle=0.010,
		ear_flare=0.016,
	)

	def edge(a):
		aa = abs((a + PI) % TAU - PI)
		cant = 0.035 * math.sin(a)
		return pol(lerpf(0.18, -0.46, smoothstep(0.70, 1.45, aa)) + cant)

	sculpt_patch("Shell", "plate", shell_p, 0.0, edge, -PI, PI, 0.008, cols=36, rows=10, closed=True)
	sculpt_patch("Lip", "plate2", shell_p, lambda a: edge(a) - 0.06, edge, -PI, PI, 0.005,
			cols=36, rows=1, closed=True, out_push=0.005)

	# Proud riveted iron belly-band & welded crown spine
	sculpt_patch("Band", "metal", shell_p, pol(0.46), pol(0.32), -PI, PI, 0.006,
			cols=36, rows=2, closed=True, out_push=0.007)
	for k in range(14):
		a = -PI + TAU * k / 14.0
		pt, nrm, _, _ = sculpt_frame(shell_p, pol(0.39), a, out=0.014)
		cyl("Rivet", "plate2", 0.0042, 0.006, pt, rot_outward(nrm), r2=0.003, verts=8)

	sculpt_patch("Weld", "plate2", shell_p, 0.05, pol(-0.14), -0.042, 0.042, 0.009, cols=3, rows=10, out_push=0.006)
	sculpt_patch("Weld", "plate2", shell_p, 0.05, pol(-0.26), PI - 0.042, PI + 0.042, 0.009, cols=3, rows=10, out_push=0.006)

	# Bent welded steel combat brow visor raised cleanly above the optics (clear of lamp_at)
	sculpt_patch("BrowPlate", "plate2", shell_p,
			lambda a: pol(0.34 + 0.03 * math.sin(a)),
			lambda a: pol(0.16 + 0.02 * math.sin(a)),
			-0.88, 0.84, 0.007, cols=20, rows=2, out_push=0.008)

	# Bolted scrap armor patch on upper-left rear
	pt_p, nrm_p, r_p, u_p = sculpt_frame(shell_p, 0.80, -2.02, out=0.011)
	box("Patch", "metal", (0.054, 0.006, 0.044), pt_p, rot_forward(nrm_p), bevel=0.0015)
	for sx in (-0.019, 0.019):
		for sz in (-0.014, 0.014):
			cyl("PatchBolt", "plate2", 0.003, 0.005, pt_p + nrm_p * 0.003 + r_p * sx + u_p * sz, rot_outward(nrm_p), verts=6)

	# V-tapered tactical gas-mask mandible (narrowed jaw, forward respirator prow)
	mask_p = battle_profile(
		r=(0.118, 0.145, 0.148),
		centre=(0.0, -0.002, -0.002),
		n_power=2.9,
		visor_recess=0.006,
		cheek_hollow=0.018,
		chin_taper=0.34,
		chin_jut=0.036,
		nape_cut=0.02,
	)
	sculpt_patch("Mask", "rubber", mask_p, pol(0.12), lambda a: pol(lerpf(-0.95, -0.50, abs(a) / 1.48)),
			-1.48, 1.48, 0.009, cols=28, rows=8)
	sn_pt, sn_nrm, _, _ = sculpt_frame(mask_p, pol(-0.62), 0.0, out=0.012)
	box("Respirator", "plate2", (0.046, 0.026, 0.042), sn_pt, rot_forward(sn_nrm), bevel=0.004)
	box("RespiratorCap", "metal", (0.034, 0.028, 0.028), sn_pt, rot_forward(sn_nrm), bevel=0.002)

	# Swept-back angled cheek CBRN filter cartridges (tucked along jawline, not sticking out sideways)
	for side in (-1.0, 1.0):
		fdir = Vector((side * 0.42, 0.78, -0.42)).normalized()
		fp, _, _, _ = sculpt_frame(mask_p, pol(-0.56), side * 0.58, out=0.012)
		frot = rot_outward(fdir)
		cyl("Filter", "plate2", 0.026, 0.038, fp + fdir * 0.015, frot, r2=0.024, verts=12, bevel=0.002)
		cyl("FilterRing", "dim", 0.027, 0.007, fp + fdir * 0.026, frot, verts=12)
		cyl("FilterCap", "metal", 0.020, 0.040, fp + fdir * 0.017, frot, verts=12)

	# Corrugated breathing hose from left filter smoothly under jawline to rear collar
	hose_pts = [
		Vector((-0.056, 0.132, -0.092)),
		Vector((-0.088, 0.075, -0.132)),
		Vector((-0.098, -0.015, -0.135)),
		Vector((-0.080, -0.095, -0.120)),
	]
	tube("Hose", "rubber", hose_pts, 0.0085, segs=10, sub=4, ribbed=True)

	# Left eye: chunky beveled octagonal armored monocular goggle clearly visible below brim
	eye_l = Vector((-0.042, 0.154, 0.002))
	erot_l = (-0.05, 0.0, 0.16)
	box("Goggle", "plate2", (0.054, 0.026, 0.044), eye_l, erot_l, bevel=0.008)
	box("GoggleRim", "metal", (0.046, 0.029, 0.036), eye_l, erot_l, bevel=0.006)
	box("Glass", "glass", (0.040, 0.031, 0.030), eye_l, erot_l, bevel=0.004)
	for dx, dz, ang, length in [(-0.003, 0.004, 0.65, 0.022), (0.005, -0.004, -0.45, 0.019), (-0.005, -0.005, 1.9, 0.016)]:
		box("Crack", "glow", (length, 0.0025, 0.0025), eye_l + Vector((dx, 0.016, dz)), (0.0, ang, 0.16), bevel=0.0)

	# Right eye: welded armored vision slit plate
	eye_r = Vector((0.044, 0.150, 0.002))
	slot_rot = (0.0, 0.0, -0.16)
	box("Slot", "metal", (0.056, 0.024, 0.030), eye_r, slot_rot, bevel=0.003)
	box("Glass", "glass", (0.044, 0.008, 0.010), eye_r + Vector((0.002, 0.011, 0.0)), slot_rot, bevel=0.001)
	box("SlotGlow", "dim", (0.030, 0.004, 0.003), eye_r + Vector((0.002, 0.014, 0.0)), slot_rot, bevel=0.0)

	# Tactical shemagh / scarf neck wrap meeting the lower rear rim seamlessly
	wrap_p = battle_profile(
		r=(0.120, 0.142, 0.156),
		centre=(0.0, -0.002, -0.004),
		n_power=2.6,
		chin_taper=0.22,
		nape_cut=0.015,
	)
	sculpt_patch("Wrap", "fabric", wrap_p, pol(-0.32), pol(-0.98), -PI, PI, 0.011, cols=28, rows=5, closed=True)


## ---------------------------------------------------------------- 2. Spotter (Spec-Ops Recon Marksman)

def spotter() -> None:
	"""Spotter Helmet (zoom, recon): high-cut SF ballistic recon helmet with
	flat-crested beveled crown, swept counterweight rear bustle & sharp nape
	undercut, overhanging sniper brow peak, deeply recessed swept tactical
	visor, forehead NVG mount + articulated tri-lens telescopic rangefinder pod,
	hollowed V-tapered cheek-weld mandible, high-cut tactical ear cups, and
	twin swept whip antennas."""
	shell_p = battle_profile(
		r=(0.118, 0.147, 0.144),
		centre=(0.0, -0.004, 0.002),
		n_power=3.0,
		crown_flat=0.020,
		crown_ridge=0.004,
		temple_bevel=0.020,
		brow_jut=0.026,
		brow_z=0.044,
		brow_drop=0.014,
		visor_recess=0.010,
		cheek_hollow=0.006,
		chin_taper=0.30,
		chin_jut=0.024,
		nape_cut=0.026,
		rear_bustle=0.018,
	)

	# High-cut ballistic ear arch on the shell
	def edge(a):
		aa = abs((a + PI) % TAU - PI)
		ear_cut = 0.24 * math.exp(-((aa - 1.55) / 0.42) ** 2)
		return pol(lerpf(0.22, -0.52, smoothstep(0.82, 1.48, aa)) + ear_cut)

	sculpt_patch("Shell", "plate", shell_p, 0.0, edge, -PI, PI, 0.008, cols=40, rows=11, closed=True)
	sculpt_patch("Lip", "rubber", shell_p, lambda a: edge(a) - 0.045, edge, -PI, PI, 0.005,
			cols=40, rows=1, closed=True, out_push=0.004)

	# Forward-raked sniper sun-visor peak over the brow (cleanly inside lamp_at azimuth)
	brow_top = lambda a: pol(lerpf(0.46, 0.30, abs(a) / 1.08))
	brow_bot = lambda a: pol(lerpf(0.14, 0.13, abs(a) / 1.08))
	sculpt_patch("Brow", "plate2", shell_p, brow_top, brow_bot, -1.08, 1.08, 0.009, cols=24, rows=3, out_push=0.010)

	# Forehead NVG mount shroud + dorsal aero spine + rear counterweight pack
	box("NVGMount", "plate2", (0.042, 0.022, 0.032), (0.0, 0.156, 0.068), (-0.30, 0.0, 0.0), bevel=0.003)
	box("NVGPlate", "metal", (0.028, 0.014, 0.022), (0.0, 0.164, 0.068), (-0.30, 0.0, 0.0), bevel=0.002)
	spine_pts = [(-0.088, 0.0), (0.072, 0.0), (0.056, 0.016), (-0.076, 0.018)]
	prism("Spine", "plate2", spine_pts, 0.016, (0.0, -0.012, 0.128), (0.0, 0.0, 0.0), bevel=0.003, axis="X")
	sculpt_patch("Spine", "plate2", shell_p, 0.14, pol(0.24), PI - 0.10, PI + 0.10, 0.008, cols=4, rows=6, out_push=0.006)
	sculpt_patch("SpineLight", "dim", shell_p, 0.22, pol(0.30), PI - 0.024, PI + 0.024, 0.003, cols=2, rows=5, out_push=0.013)

	# Deeply recessed tactical panoramic visor + amber telemetry edge
	vtop = lambda a: pol(lerpf(0.20, 0.14, abs(a) / 1.44))
	vbot = lambda a: pol(lerpf(-0.28, -0.10, abs(a) / 1.44))
	sculpt_patch("Glass", "glass", shell_p, vtop, vbot, -1.44, 1.44, 0.005, cols=30, rows=5, out_push=0.002)
	ltop = lambda a: pol(lerpf(-0.28, -0.10, abs(a) / 1.44) + 0.016)
	lbot = lambda a: pol(lerpf(-0.28, -0.10, abs(a) / 1.44) - 0.006)
	sculpt_patch("VisorLight", "visor", shell_p, ltop, lbot, -1.36, 1.36, 0.0035, cols=26, rows=1, out_push=0.006)
	sculpt_patch("Glint", "glint", shell_p,
			lambda a: pol(lerpf(0.08, 0.04, abs(a) / 1.0)),
			lambda a: pol(lerpf(0.062, 0.026, abs(a) / 1.0)), -0.88, 0.36, 0.002, cols=16, rows=1, out_push=0.007)

	# Narrow V-tapered cheek-weld sniper mandible guard
	sculpt_patch("Guard", "plate2", shell_p,
			lambda a: pol(lerpf(-0.29, -0.11, abs(a) / 1.50)),
			lambda a: pol(lerpf(-0.96, -0.58, abs(a) / 1.50)),
			-1.50, 1.50, 0.009, cols=28, rows=6, out_push=0.005)
	for k in range(4):
		box("Vent", "rubber", (0.030 - k * 0.004, 0.008, 0.004), (0.0, 0.168 - k * 0.004, -0.062 - k * 0.010), bevel=0.001)

	# Articulated NVG-mount boom -> multi-lens telescopic rangefinder pod over right eye
	arm_pts = [Vector((0.014, 0.166, 0.066)), Vector((0.062, 0.184, 0.056)), Vector((0.056, 0.184, 0.034))]
	tube("Arm", "metal", arm_pts, 0.006, segs=10, sub=4)
	pod_at = Vector((0.052, 0.182, 0.026))
	box("Rangefinder", "plate2", (0.048, 0.034, 0.036), pod_at, bevel=0.004)
	box("RangefinderTrim", "metal", (0.050, 0.012, 0.018), pod_at + Vector((0.0, 0.004, 0.0)), bevel=0.002)
	l0_at = pod_at + Vector((-0.011, 0.022, 0.005))
	cyl("Lens0", "metal", 0.013, 0.016, l0_at, (PI * 0.5, 0.0, 0.0), r2=0.015, verts=18, bevel=0.001)
	cyl("Lens0Glass", "glow", 0.009, 0.018, l0_at, (PI * 0.5, 0.0, 0.0), verts=16)
	l1_at = pod_at + Vector((0.013, 0.018, 0.006))
	cyl("Lens1", "glass", 0.008, 0.010, l1_at, (PI * 0.5, 0.0, 0.0), verts=14)
	l2_at = pod_at + Vector((0.011, 0.019, -0.009))
	cyl("Lens2", "visor", 0.0055, 0.010, l2_at, (PI * 0.5, 0.0, 0.0), verts=12)

	# Tactical high-cut comms earcups (tucked neatly into high-cut arch, clear of lamp_at)
	for side in (-1.0, 1.0):
		ep, en, _, _ = sculpt_frame(shell_p, pol(-0.16), side * (PI * 0.5 + 0.16), out=0.005)
		erot = rot_outward(en)
		cyl("Pod", "plate2", 0.030, 0.018, ep, erot, r2=0.025, verts=16, bevel=0.003)
		torus("PodRing", "dim", 0.026, 0.0025, ep + en * 0.006, erot, maj_s=18, min_s=8)
		cyl("PodCap", "metal", 0.018, 0.021, ep, erot, verts=14)

	# Twin swept whip tactical antennas off left rear comms module
	for k, length in enumerate((0.125, 0.085)):
		ap, _, _, _ = sculpt_frame(shell_p, pol(0.02), -PI * 0.5 - 0.42 - k * 0.22, out=0.006)
		adir = Vector((-0.14, -0.62, 0.77)).normalized()
		arot = rot_outward(adir)
		cyl("AntennaBase", "plate2", 0.0065, 0.018, ap, arot, verts=10)
		cyl("Antenna", "rubber", 0.0035, length, ap + adir * (length * 0.5), arot, r2=0.002, verts=8)
		if k == 0:
			cyl("AntennaTip", "glow", 0.003, 0.010, ap + adir * (length + 0.003), arot, verts=8)

	# Mk2Trim: sniper brow peak rim + crown spine trace
	sculpt_patch("Mk2Trim", "trim", shell_p, brow_top, lambda a: brow_top(a) + 0.022, -1.04, 1.04, 0.0035, cols=22, rows=1, out_push=0.019)
	box("Mk2Trim", "trim", (0.005, 0.12, 0.004), (0.0, -0.012, 0.146), bevel=0.001)


## ---------------------------------------------------------------- 3. Seeker (Stealth Cyber-Recon)

def seeker() -> None:
	"""Seeker Helmet (scan, intel): stealth-fighter faceted angular battle cowl
	with flat-crested chine crown, swept-forward pointed brow beak, crisp nape
	undercut, V-tapered eyeless cyber faceplate with three V-angled glowing
	phased-array slits, integrated dorsal scan-pulse radar spine + glowing halo
	fin (`Fin`), louvered ear sensor baffles, and twin swept transceiver blades."""
	shell_p = battle_profile(
		r=(0.119, 0.148, 0.146),
		centre=(0.0, -0.002, 0.002),
		n_power=3.1,
		crown_flat=0.020,
		crown_ridge=0.006,
		temple_bevel=0.020,
		brow_jut=0.024,
		brow_z=0.046,
		brow_drop=0.012,
		visor_recess=0.005,
		cheek_hollow=0.015,
		chin_taper=0.34,
		chin_jut=0.020,
		nape_cut=0.025,
		rear_bustle=0.016,
	)

	def edge(a):
		aa = abs((a + PI) % TAU - PI)
		return pol(lerpf(0.28, -0.60, smoothstep(0.80, 1.48, aa)))

	sculpt_patch("Shell", "plate", shell_p, 0.0, edge, -PI, PI, 0.008, cols=40, rows=11, closed=True)
	sculpt_patch("Lip", "plate2", shell_p, lambda a: edge(a) - 0.045, edge, -PI, PI, 0.005,
			cols=40, rows=1, closed=True, out_push=0.004)

	# Pointed stealth brow cowl overhanging the recessed faceplate (clear of lamp_at)
	sculpt_patch("BrowCowl", "plate2", shell_p, pol(0.50), lambda a: pol(lerpf(0.26, 0.22, abs(a) / 1.08)),
			-1.08, 1.08, 0.009, cols=24, rows=3, out_push=0.011)

	# Chiseled V-tapered dark cyber faceplate (rows=16 so it follows visor_recess without bridging over slits)
	ftop = lambda a: pol(lerpf(0.29, 0.22, abs(a) / 1.34))
	fbot = lambda a: pol(lerpf(-0.98, -0.66, abs(a) / 1.34))
	sculpt_patch("Face", "plate2", shell_p, ftop, fbot, -1.34, 1.34, 0.007, cols=26, rows=16, out_push=0.001)

	# Three crisp V-angled phased-array glowing sensor slits cleanly spaced below BrowCowl
	for k in range(3):
		y = 0.14 - k * 0.105
		w = 0.96 - k * 0.22
		vdrop = 0.032 * (1.0 - k * 0.12)
		t_fn = lambda a, y=y, w=w, vd=vdrop: pol(y - vd * abs(a) / w)
		b_fn = lambda a, y=y, w=w, vd=vdrop: pol(y - 0.034 - vd * abs(a) / w)
		sculpt_patch("Glass", "glass", shell_p, t_fn, b_fn, -w, w, 0.007, cols=22, rows=1, out_push=0.009)
		lt_fn = lambda a, y=y, w=w, vd=vdrop: pol(y - 0.011 - vd * abs(a) / w)
		lb_fn = lambda a, y=y, w=w, vd=vdrop: pol(y - 0.023 - vd * abs(a) / w)
		sculpt_patch("SlitLight", "visor", shell_p, lt_fn, lb_fn, -w + 0.08, w - 0.08, 0.007, cols=22, rows=1, out_push=0.012)

	# Vertical acoustic breather grille on the chin prow
	for k in range(5):
		x = (k - 2) * 0.0105
		pt, nrm, _, _ = sculpt_frame(shell_p, pol(-0.62), x / 0.13, out=0.010)
		box("Grille", "rubber", (0.005, 0.009, 0.038), pt, rot_forward(nrm), bevel=0.001)

	# Integrated Dorsal Radar Spine & Pulse-Emitter Fin (`Fin`) along the flat crown
	crown_z = 0.132
	spine_prof = [(-0.115, -0.014), (0.092, -0.010), (0.068, 0.014), (-0.105, 0.018)]
	prism("EmitterSpine", "plate2", spine_prof, 0.044, (0.0, -0.008, crown_z), (0.0, 0.0, 0.0), bevel=0.004, axis="X")
	cyl("Emitter", "plate2", 0.042, 0.016, (0.0, -0.014, crown_z + 0.014), (0.0, 0.0, 0.0), r2=0.036, verts=22, bevel=0.002)
	torus("Fin", "glow", 0.034, 0.0045, (0.0, -0.014, crown_z + 0.023), (0.0, 0.0, 0.0), maj_s=22, min_s=8)
	cyl("Dome", "metal", 0.026, 0.014, (0.0, -0.014, crown_z + 0.022), (0.0, 0.0, 0.0), r2=0.014, verts=18, bevel=0.002)
	blade_prof = [(-0.088, -0.004), (0.022, 0.0), (0.008, 0.036), (-0.098, 0.028)]
	prism("EmitterBlade", "plate2", blade_prof, 0.010, (0.0, -0.036, crown_z + 0.018), (0.0, 0.0, 0.0), bevel=0.002, axis="X")
	box("EmitterBladeGlow", "glow", (0.005, 0.095, 0.004), (0.0, -0.072, crown_z + 0.050), (-0.08, 0.0, 0.0), bevel=0.001)

	# Angular louvered ear sensor baffles (behind lamp_at)
	for side in (-1.0, 1.0):
		a_mid = side * 1.72
		sculpt_patch("EarPlate", "plate2", shell_p, pol(0.14), pol(-0.46), a_mid - 0.34, a_mid + 0.34, 0.009,
				cols=10, rows=4, out_push=0.006)
		for k in range(4):
			y = 0.04 - k * 0.13
			sculpt_patch("Rib", "rubber", shell_p, pol(y), pol(y - 0.04), a_mid - 0.28, a_mid + 0.28, 0.004,
					cols=8, rows=1, out_push=0.014)

	# Rear telemetry sensor bar (above vitals bay)
	sculpt_patch("SensorBar", "plate2", shell_p, pol(0.24), pol(0.10), PI - 0.95, PI + 0.95, 0.009,
			cols=16, rows=1, out_push=0.006)
	sculpt_patch("SensorLight", "dim", shell_p, pol(0.19), pol(0.15), PI - 0.78, PI + 0.78, 0.003,
			cols=14, rows=1, out_push=0.014)

	# Twin swept-back angular transceiver stalks behind temples (clear of lamp_at)
	for side in (-1.0, 1.0):
		sp, _, _, _ = sculpt_frame(shell_p, pol(0.32), side * 1.92, out=0.008)
		box("StalkBase", "plate2", (0.018, 0.036, 0.022), sp, (0.35, 0.0, side * -0.15), bevel=0.003)
		dir_v = Vector((side * 0.22, -0.78, 0.58)).normalized()
		cyl("Stalk", "metal", 0.0052, 0.105, sp + dir_v * 0.052, rot_outward(dir_v), r2=0.0036, verts=10)
		box("StalkTip", "glow", (0.011, 0.014, 0.011), sp + dir_v * 0.106, rot_outward(dir_v), bevel=0.002)

	# Mk2Trim: stealth crown chine conduits
	for side in (-1.0, 1.0):
		sculpt_patch("Mk2Trim", "trim", shell_p, 0.22, pol(0.46), side * 0.34, side * 0.40, 0.004, cols=2, rows=6, out_push=0.014)


## ---------------------------------------------------------------- 4. Warden (Heavy Frontline Assault)

def warden() -> None:
	"""Warden Helmet (threat, assault & exo 'slit'): chiseled heavy frontline
	battle helmet with flat-crested multi-faceted ballistic dome, heavy
	overhanging armored `Brow`, deeply recessed V-chevron visor, layered
	cheek armor sweeping into a forward-jutting mandible prow, 360-degree
	Threat-Sense micro-camera turrets, dorsal command crest, high-cut bolted
	ear armor + accessory rails, occipital neck lames, and dual rear batteries."""
	shell_p = battle_profile(
		r=(0.123, 0.148, 0.148),
		centre=(0.0, -0.002, 0.003),
		n_power=3.3,
		crown_flat=0.018,
		crown_ridge=0.006,
		temple_bevel=0.020,
		brow_jut=0.026,
		brow_z=0.042,
		brow_drop=0.015,
		visor_recess=0.012,
		cheek_hollow=0.016,
		chin_taper=0.28,
		chin_jut=0.030,
		nape_cut=0.024,
		rear_bustle=0.018,
	)

	def edge(a):
		aa = abs((a + PI) % TAU - PI)
		return pol(lerpf(0.20, -0.52, smoothstep(0.86, 1.56, aa)))

	sculpt_patch("Shell", "plate", shell_p, 0.0, edge, -PI, PI, 0.009, cols=36, rows=10, closed=True)
	sculpt_patch("Brow", "metal", shell_p, lambda a: edge(a) - 0.055, edge, -PI, PI, 0.006,
			cols=36, rows=1, closed=True, out_push=0.009)

	# Forward-jutting armored mandible prow
	ftop = lambda a: pol(lerpf(0.18, 0.06, abs(a) / 1.48))
	fbot = lambda a: pol(lerpf(-0.96, -0.60, abs(a) / 1.48))
	sculpt_patch("Face", "plate2", shell_p, ftop, fbot, -1.48, 1.48, 0.010, cols=22, rows=7, out_push=0.004)

	# Fierce recessed chevron visor slit
	vtop = lambda a: pol(0.09 - 0.065 * (1.0 - abs(a) / 1.06) + 0.030)
	vbot = lambda a: pol(0.09 - 0.065 * (1.0 - abs(a) / 1.06) - 0.030)
	sculpt_patch("Glass", "glass", shell_p, vtop, vbot, -1.06, 1.06, 0.011, cols=22, rows=1, out_push=0.006)
	ltop = lambda a: pol(0.09 - 0.065 * (1.0 - abs(a) / 0.96) + 0.008)
	lbot = lambda a: pol(0.09 - 0.065 * (1.0 - abs(a) / 0.96) - 0.008)
	sculpt_patch("VisorLight", "visor", shell_p, ltop, lbot, -0.96, 0.96, 0.011, cols=20, rows=1, out_push=0.008)

	# Layered heavy cheek armor + angled intake slots
	for side in (-1.0, 1.0):
		a_from, a_to = (0.48, 1.72) if side > 0 else (-1.72, -0.48)
		ctop = lambda a: pol(-0.14)
		cbot = lambda a: pol(lerpf(-0.92, -0.60, abs(abs(a) - 0.48) / 1.24))
		sculpt_patch("Cheek", "plate", shell_p, ctop, cbot, a_from, a_to, 0.010, cols=10, rows=4, out_push=0.012)
		for k in range(3):
			box("Slot", "rubber", (0.032, 0.007, 0.006), (side * 0.060, 0.148, -0.078 - k * 0.014), (0.0, 0.0, -side * 0.70), bevel=0.001)

		# 360-degree Threat-Sense micro-camera pods (clear of seam & lamp_at)
		for az, el in [(side * 0.94, 0.34), (side * 1.98, 0.25), (side * 2.58, 0.28)]:
			ep, en, _, _ = sculpt_frame(shell_p, pol(el), az, out=0.011)
			cyl("SensorEye", "plate2", 0.0105, 0.012, ep, rot_outward(en), r2=0.009, verts=12, bevel=0.0015)
			cyl("SensorLight", "glow", 0.0068, 0.014, ep, rot_outward(en), verts=10)

		# Swept-back armored temple blade
		bp, _, _, _ = sculpt_frame(shell_p, pol(0.48), side * 1.78, out=0.010)
		blade_pts = [(0.0, 0.0), (0.022, 0.0), (-0.065, 0.052), (-0.088, 0.046), (-0.028, 0.005)]
		prism("Blade", "plate2", blade_pts, 0.008, bp, (0.0, 0.0, side * -0.15), bevel=0.0015, axis="X")
		edge_pts = [(-0.028, 0.005), (-0.088, 0.046), (-0.082, 0.040), (-0.024, 0.002)]
		prism("BladeEdge", "dim", edge_pts, 0.009, bp, (0.0, 0.0, side * -0.15), bevel=0.0008, axis="X")

	# Two-tier occipital neck guard lames
	for k in range(2):
		sculpt_patch("NeckLame", "plate2" if k else "plate", shell_p,
				pol(-0.50 - k * 0.18), pol(-0.72 - k * 0.18), PI - 1.50, PI + 1.50, 0.009,
				cols=18, rows=2, out_push=0.010 + k * 0.006)

	# Low angular dorsal command crest on flat-crested crown
	crest_pts = [(-0.095, 0.0), (0.090, 0.0), (0.075, 0.024), (-0.080, 0.026)]
	prism("Crest", "plate2", crest_pts, 0.016, (0.0, -0.004, 0.138), (0.0, 0.0, 0.0), bevel=0.003, axis="X")
	box("CrestLight", "dim", (0.010, 0.13, 0.005), (0.0, -0.008, 0.162), bevel=0.001)

	# Panel seams, bolted ear armor + slotted accessory rails (below lamp_at), rear plate & batteries
	for a in (-2.35, -0.80, 0.80, 2.35):
		sculpt_patch("Seam", "rubber", shell_p, pol(0.92), lambda x: edge(x) - 0.06, a - 0.018, a + 0.018, 0.0035,
				cols=2, rows=8, out_push=0.009)
	for side in (-1.0, 1.0):
		af, at = (side * 1.38, 2.12) if side > 0 else (-2.12, -1.38)
		sculpt_patch("EarArmor", "plate2", shell_p, pol(0.14), pol(-0.46), af, at, 0.009, cols=10, rows=4, out_push=0.009)
		rail_at = Vector((side * 0.128, -0.024, 0.018))
		box("Rail", "plate2", (0.012, 0.115, 0.016), rail_at, (-0.08, 0.0, 0.0), bevel=0.002)
		for k in range(4):
			box("RailSlot", "metal", (0.006, 0.008, 0.018), rail_at + Vector((side * 0.005, -0.042 + k * 0.028, 0.0)),
					(-0.08, 0.0, 0.0), bevel=0.001)
		bp, bn, _, _ = sculpt_frame(shell_p, pol(-0.24), PI + side * 1.05, out=0.016)
		brot = rot_forward(bn)
		box("Battery", "plate2", (0.030, 0.020, 0.050), bp, brot, bevel=0.004)
		box("BatteryCap", "metal", (0.022, 0.022, 0.007), bp + Vector((0.0, 0.0, 0.025)), brot, bevel=0.001)
		box("BatteryLight", "dim", (0.005, 0.004, 0.025), bp + bn * 0.011, brot, bevel=0.0005)

	sculpt_patch("RearPlate", "plate2", shell_p, pol(0.64), pol(0.16), PI - 0.72, PI + 0.72, 0.009,
			cols=10, rows=3, out_push=0.009)
	for a in (PI - 0.56, PI + 0.56):
		for p_b in (pol(0.54), pol(0.24)):
			bp, bn, _, _ = sculpt_frame(shell_p, p_b, a, out=0.018)
			cyl("Bolt", "metal", 0.005, 0.006, bp, rot_outward(bn), verts=8)
	sculpt_patch("Patch", "fabric", shell_p, pol(0.86), pol(0.68), PI - 0.38, PI + 0.38, 0.005,
			cols=8, rows=2, out_push=0.009)
	box("Strobe", "plate2", (0.028, 0.032, 0.015), (0.0, -0.095, 0.130), (-0.40, 0.0, 0.0), bevel=0.004)
	box("StrobeLight", "dim", (0.015, 0.018, 0.005), (0.0, -0.099, 0.138), (-0.40, 0.0, 0.0), bevel=0.001)

	# Mk2Trim: glowing command chevron along upper brow ridge + twin channels flanking crest
	sculpt_patch("Mk2Trim", "trim", shell_p, pol(0.35), pol(0.32), -0.96, 0.96, 0.004,
			cols=22, rows=1, out_push=0.013)
	for side in (-1.0, 1.0):
		box("Mk2Trim", "trim", (0.005, 0.13, 0.005), (side * 0.013, -0.004, 0.156), bevel=0.001)


## ---------------------------------------------------------------- 5. Ember (Thermal Hunter Battle Mask)

def ember() -> None:
	"""Ember Helmet (thermal): angular ceramic thermal-hunter battle helmet with
	flat-crested armored crown, triple swept dorsal radiator fins, overhanging
	ceramic brow hood, deeply recessed V-tapered dark faceplate with sharp dark
	visor slit, chamfered octagonal central IR thermal camera (`Lens`) flanked
	by angry slanted thermal eyes, V-tapered respirator snout with corrugated
	coolant hoses tucked along hollowed jawline, louvered ear heat-sinks, and
	rear thermal exhaust."""
	shell_p = battle_profile(
		r=(0.120, 0.146, 0.145),
		centre=(0.0, -0.002, 0.003),
		n_power=2.9,
		crown_flat=0.020,
		temple_bevel=0.018,
		brow_jut=0.028,
		brow_z=0.044,
		brow_drop=0.016,
		visor_recess=0.012,
		cheek_hollow=0.020,
		chin_taper=0.35,
		chin_jut=0.028,
		nape_cut=0.025,
		rear_bustle=0.016,
	)

	def edge(a):
		aa = abs((a + PI) % TAU - PI)
		return pol(lerpf(0.28, -0.54, smoothstep(0.74, 1.48, aa)))

	sculpt_patch("Shell", "plate", shell_p, 0.0, edge, -PI, PI, 0.009, cols=40, rows=11, closed=True)
	sculpt_patch("Lip", "plate2", shell_p, lambda a: edge(a) - 0.045, edge, -PI, PI, 0.005,
			cols=40, rows=1, closed=True, out_push=0.004)

	# Overhanging angular ceramic brow hood (clear of lamp_at)
	sculpt_patch("BrowCowl", "plate", shell_p, pol(0.50), lambda a: pol(lerpf(0.22, 0.18, abs(a) / 1.08)),
			-1.08, 1.08, 0.010, cols=22, rows=3, out_push=0.011)
	sculpt_patch("BrowRim", "plate2", shell_p, lambda a: pol(lerpf(0.22, 0.18, abs(a) / 1.08)),
			lambda a: pol(lerpf(0.18, 0.14, abs(a) / 1.08)), -1.08, 1.08, 0.011, cols=22, rows=1, out_push=0.011)

	# Recessed V-tapered dark ballistic faceplate + fierce angular IR visor slit
	ftop = lambda a: pol(lerpf(0.28, 0.18, abs(a) / 1.22))
	fbot = lambda a: pol(lerpf(-0.96, -0.62, abs(a) / 1.22))
	sculpt_patch("Mask", "plate2", shell_p, ftop, fbot, -1.22, 1.22, 0.008, cols=28, rows=8, out_push=0.002)

	vtop = lambda a: pol(0.12 - 0.04 * abs(a) / 1.04)
	vbot = lambda a: pol(0.02 - 0.02 * abs(a) / 1.04)
	sculpt_patch("Glass", "glass", shell_p, vtop, vbot, -1.04, 1.04, 0.008, cols=22, rows=2, out_push=0.005)

	# Chamfered octagonal armored central IR thermal camera (`Lens`) + slanted flanking thermal eyes
	lens_pt, lens_nrm, _, _ = sculpt_frame(shell_p, pol(0.075), 0.0, out=0.028)
	lrot = rot_forward(lens_nrm)
	box("LensHousing", "plate2", (0.062, 0.022, 0.052), lens_pt, lrot, bevel=0.010)
	cyl("LensRing", "metal", 0.022, 0.026, lens_pt + lens_nrm * 0.002, rot_outward(lens_nrm), r2=0.019, verts=16)
	cyl("Lens", "glass", 0.017, 0.028, lens_pt + lens_nrm * 0.003, rot_outward(lens_nrm), verts=16)
	cyl("LensEye", "glow", 0.0075, 0.030, lens_pt + lens_nrm * 0.003, rot_outward(lens_nrm), verts=12)
	for side in (-1.0, 1.0):
		dp, dn, _, _ = sculpt_frame(shell_p, pol(0.065), side * 0.44, out=0.016)
		box("Diode", "glow", (0.024, 0.008, 0.008), dp, (0.0, side * -0.18, side * -0.35), bevel=0.001)

	# Chiseled V-tapered rebreather snout + corrugated coolant hoses tucked along jawline
	sn_pt, sn_nrm, _, _ = sculpt_frame(shell_p, pol(-0.62), 0.0, out=0.030)
	sn_rot = (-0.32, 0.0, 0.0)
	box("Snout", "plate", (0.056, 0.038, 0.044), sn_pt, sn_rot, bevel=0.007)
	box("SnoutTrim", "plate2", (0.044, 0.014, 0.036), sn_pt + Vector((0.0, 0.018, -0.004)), sn_rot, bevel=0.003)
	for k in range(3):
		box("SnoutVent", "dim", (0.034, 0.006, 0.004), sn_pt + Vector((0.0, 0.024, -0.010 + k * 0.009)), sn_rot, bevel=0.001)

	for side in (-1.0, 1.0):
		p1 = sn_pt + Vector((side * 0.024, -0.010, -0.004))
		p2, _, _, _ = sculpt_frame(shell_p, pol(-0.64), side * 1.15, out=0.018)
		p3, _, _, _ = sculpt_frame(shell_p, pol(-0.54), side * 1.95, out=0.018)
		p4, _, _, _ = sculpt_frame(shell_p, pol(-0.42), side * 2.40, out=0.016)
		tube("Hose", "rubber", [p1, p2, p3, p4], 0.008, segs=10, sub=4, ribbed=True)
		cyl("HoseCollar", "metal", 0.0105, 0.014, p4, rot_outward((p4 - p3).normalized()), verts=10)

	# Triple swept dorsal radiator cooling fins along flat-crested crown
	fin_prof = [(-0.095, -0.012), (0.088, -0.012), (0.068, 0.038), (-0.088, 0.030)]
	for idx, x in enumerate((-0.036, 0.0, 0.036)):
		scale_z = 1.0 if x == 0.0 else 0.78
		prof = [(px, pz * scale_z) for px, pz in fin_prof]
		z_base = 0.132 if x == 0.0 else 0.125
		prism("CrownFin", "plate2", prof, 0.009, (x, -0.008, z_base), (0.0, 0.0, 0.0), bevel=0.002, axis="X")
		if idx < 2:
			box("CrownGlow", "glow", (0.006, 0.135, 0.005), (x + 0.018, -0.008, z_base + 0.004), bevel=0.001)

	# Louvered glowing ear heat-sink arrays (tucked in cheek recesses, clear of lamp_at & hood)
	for side in (-1.0, 1.0):
		sp, sn, _, _ = sculpt_frame(shell_p, pol(-0.14), side * (PI * 0.5 + 0.22), out=0.016)
		srot = rot_outward(sn)
		box("SinkHousing", "plate2", (0.068, 0.052, 0.012), sp, srot, bevel=0.002)
		box("SinkGlow", "glow", (0.058, 0.040, 0.014), sp + sn * 0.002, srot, bevel=0.001)
		for k in range(4):
			box("Sink", "metal", (0.006, 0.046, 0.018), sp + Vector((0.0, -0.020 + k * 0.0135, 0.0)) + sn * 0.007,
					srot, bevel=0.001)

	# Upper rear thermal exhaust manifold (above vitals bay)
	ex_pt, _, _, _ = sculpt_frame(shell_p, pol(0.32), PI, out=0.016)
	ex_rot = (0.30, 0.0, 0.0)
	box("Exhaust", "plate2", (0.070, 0.018, 0.040), ex_pt, ex_rot, bevel=0.004)
	for k in range(3):
		box("ExhaustGlow", "dim", (0.048, 0.005, 0.005), ex_pt + Vector((0.0, -0.009, -0.010 + k * 0.010)), ex_rot, bevel=0.001)

	# Mk2Trim: thermal conduit rails along dorsal radiator flanks and brow cowl
	for side in (-1.0, 1.0):
		box("Mk2Trim", "trim", (0.005, 0.140, 0.005), (side * 0.050, -0.008, 0.128), bevel=0.001)
	sculpt_patch("Mk2Trim", "trim", shell_p, pol(0.50), pol(0.475), -1.08, 1.08, 0.0035, cols=20, rows=1, out_push=0.019)


## ---------------------------------------------------------------- 6. Ronin (Cyber-Samurai Battle Kabuto)

def ronin() -> None:
	"""Ronin Kabuto (threat): lower-crowned fluted cyber-sujibachi war kabuto
	with proud gold tehen & brow band, aggressive raked mabisashi peak, sweeping
	crescent maedate horns, smooth fukigaeshi cheek wings, integrated Threat-Sense
	nodes, smoked visor slit, sharp V-tapered cyber-menpo oni mask, and three
	flared shikoro neck lames."""
	bowl_p = battle_profile(
		r=(0.120, 0.144, 0.146),
		centre=(0.0, 0.0, 0.004),
		n_power=2.5,
		crown_flat=0.014,
		temple_bevel=0.008,
		brow_jut=0.0,
		visor_recess=0.0,
		cheek_hollow=0.0,
		chin_taper=0.0,
		chin_jut=0.0,
		nape_cut=0.0,
		rear_bustle=0.0,
	)

	def fluted_bowl(p, a):
		pt = bowl_p(p, a)
		rib = max(0.0, math.cos(a * 14.0)) ** 10
		pt += Vector((pt.x, pt.y, max(0.0, pt.z))).normalized() * (0.0026 * rib * math.sin(min(p, 1.2) * 1.3))
		return pt

	sculpt_patch("Shell", "plate2", fluted_bowl, 0.0, 1.34, -PI, PI, 0.006, cols=56, rows=10, closed=True)
	sculpt_patch("Crown", "metal", bowl_p, 0.0, 0.18, -PI, PI, 0.004, cols=24, rows=2, closed=True, out_push=0.005)
	sculpt_patch("Band", "metal", bowl_p, 1.24, 1.33, -PI, PI, 0.005, cols=48, rows=2, closed=True, out_push=0.007)

	# Forward-raked mabisashi war peak with glowing edge
	def peak_p(p, a):
		pt = bowl_p(p, a)
		k = ((p - 1.28) / 0.18) * (max(0.0, math.cos(a)) ** 2)
		pt.y += 0.038 * k
		pt.x += math.copysign(0.012 * k, pt.x) if abs(pt.x) > 1e-4 else 0.0
		return pt

	sculpt_patch("Brim", "plate2", peak_p, 1.28, 1.46, -1.24, 1.24, 0.006, cols=30, rows=3, out_push=0.006)
	sculpt_patch("BrimEdge", "glow", peak_p, 1.45, 1.47, -1.18, 1.18, 0.003, cols=28, rows=1, out_push=0.008)

	# Stepped flared 3-lame shikoro armor neck guard
	for k in range(3):
		p0 = 1.34 + k * 0.165
		p1 = p0 + 0.19

		def flare_p(p, a, k=k, p0=p0):
			pt = bowl_p(p, a)
			f = 1.04 + k * 0.044 + 0.15 * (p - p0)
			return Vector((pt.x * f, pt.y * f, pt.z))

		sculpt_patch("Lame", "plate", flare_p, p0, p1, 0.96, TAU - 0.96, 0.006, cols=32, rows=3)
		sculpt_patch("Lace", "dim", flare_p, p1 - 0.032, p1 - 0.012, 1.02, TAU - 1.02, 0.003, cols=30, rows=1, out_push=0.005)

	# Angled fukigaeshi cheek wings + gold mon + Threat-Sense micro-optics
	for side in (-1.0, 1.0):
		a0, a1 = (0.68, 1.06) if side > 0 else (-1.06, -0.68)

		def fold_p(p, a):
			pt = bowl_p(p, a)
			t = max(0.0, min(1.0, (1.06 - abs(a)) / 0.38))
			f = 1.12 + 0.18 * (t ** 1.3)
			return Vector((pt.x * f, pt.y * f, pt.z))

		sculpt_patch("Fukigaeshi", "plate", fold_p, 1.44, 1.68, a0, a1, 0.006, cols=12, rows=4)
		sculpt_patch("Mon", "metal", fold_p, 1.50, 1.58, a0 + 0.10, a1 - 0.10, 0.003, cols=6, rows=1, out_push=0.006)
		for az, el in [(side * 0.92, 0.30), (side * 2.25, 0.26)]:
			ep, en, _, _ = sculpt_frame(fluted_bowl, pol(el), az, out=0.009)
			cyl("SensorEye", "plate2", 0.009, 0.010, ep, rot_outward(en), verts=10)
			cyl("SensorLight", "glow", 0.0055, 0.012, ep, rot_outward(en), verts=10)

	# Sweeping curved crescent samurai maedate horns + central mon disc
	outline = [
		(0.0, 0.0), (0.016, 0.0), (0.044, 0.036), (0.072, 0.088),
		(0.092, 0.145), (0.068, 0.128), (0.044, 0.082), (0.018, 0.036), (-0.004, 0.018)
	]
	edge_pts = [
		(0.004, 0.018), (0.016, 0.034), (0.042, 0.080),
		(0.067, 0.126), (0.088, 0.142), (0.062, 0.124), (0.012, 0.030)
	]
	for side in (-1.0, 1.0):
		pts = [(x * side, z) for x, z in outline]
		epts = [(x * side, z) for x, z in edge_pts]
		if side < 0:
			pts.reverse()
			epts.reverse()
		prism("Crest", "metal", pts, 0.006, (side * 0.006, 0.142, 0.070), (-0.34, 0.0, 0.0), bevel=0.0015)
		prism("CrestLight", "glow", epts, 0.0075, (side * 0.006, 0.142, 0.070), (-0.34, 0.0, 0.0), bevel=0.0008)
	cyl("CrestMon", "dim", 0.016, 0.008, (0.0, 0.156, 0.063), (PI * 0.5 - 0.34, 0.0, 0.0), verts=18)

	# V-tapered angular cyber-menpo oni mask + smoked visor + throat lames
	menpo_p = battle_profile(
		r=(0.118, 0.144, 0.148),
		centre=(0.0, 0.0, 0.0),
		n_power=2.8,
		visor_recess=0.008,
		cheek_hollow=0.018,
		chin_taper=0.35,
		chin_jut=0.028,
		nape_cut=0.02,
	)
	sculpt_patch("Glass", "glass", menpo_p, 1.48, 1.68, -1.14, 1.14, 0.005, cols=26, rows=3, out_push=0.004)
	sculpt_patch("VisorLight", "visor", menpo_p, 1.56, 1.60, -0.92, 0.92, 0.004, cols=24, rows=1, out_push=0.008)

	def oni_face(p, a):
		pt = menpo_p(p, a)
		nose = math.exp(-(a / 0.16) ** 2) * math.exp(-((p - 1.86) / 0.16) ** 2)
		pt.y += 0.012 * nose
		return pt

	sculpt_patch("Face", "plate2", oni_face, 1.70, 2.60, -1.30, 1.30, 0.006, cols=26, rows=8, out_push=0.002)
	for k in range(3):
		p = 2.12 + k * 0.068
		w = 0.40 - k * 0.08
		sculpt_patch("Vent", "glow", oni_face, p, p + 0.022, -w, w, 0.003, cols=10, rows=1, out_push=0.008)
	for k in range(2):
		p0 = 2.58 + k * 0.115
		sculpt_patch("Throat", "plate" if k == 0 else "plate2", menpo_p, p0, p0 + 0.105, -1.14, 1.14, 0.005,
				cols=18, rows=2, out_push=0.006 + k * 0.006)


## ---------------------------------------------------------------- 7. Apex (Fighter-Pilot / Aero Battle Helm)

def apex() -> None:
	"""Apex Helmet (scan, racing): wind-tunnel fighter-pilot / hyper-racer
	battle helmet with flat-sleek aerodynamic crown, sharp side aero channels,
	aggressive V-notched fighter-pilot panoramic visor, wind-cutting V-tapered
	chin prow, continuous brow ram-air scoop -> dorsal scan-pulse aero fin
	(`Fin`), crisp nape undercut, high twin-strake rear spoiler wing, and flush
	temple pivot pods."""
	aero_p = battle_profile(
		r=(0.121, 0.155, 0.148),
		centre=(0.0, -0.004, 0.001),
		n_power=2.9,
		crown_flat=0.020,
		temple_bevel=0.018,
		brow_jut=0.018,
		brow_z=0.052,
		brow_drop=0.010,
		visor_recess=0.004,
		cheek_hollow=0.011,
		chin_taper=0.30,
		chin_jut=0.028,
		nape_cut=0.026,
		rear_bustle=0.022,
	)

	# V-notched fighter-pilot panoramic visor boundaries
	vis_top = lambda a: 1.18 + 0.08 * (abs(a) / 1.32) ** 2
	vis_bot = lambda a: 2.02 - 0.18 * (abs(a) / 1.32) ** 1.5

	sculpt_patch("Shell", "plate", aero_p, 0.0, lambda a: vis_top(a) if abs(a) < 1.32 else 2.24, -PI, PI, 0.007,
			cols=44, rows=11, closed=True)
	sculpt_patch("Shell", "plate", aero_p, 2.24, 2.42, 1.32, TAU - 1.32, 0.007, cols=24, rows=2)
	for side in (-1.0, 1.0):
		sculpt_patch("Shell", "plate", aero_p, lambda a: vis_bot(a) if abs(a) < 1.32 else 2.24, 2.42,
				side * 1.32, side * 1.38, 0.007, cols=2, rows=4)

	# Sharp wind-cutting V-tapered chin prow + splitter
	sculpt_patch("Chin", "plate", aero_p, vis_bot, 2.54, -1.32, 1.32, 0.008, cols=28, rows=5, out_push=0.004)
	sculpt_patch("ChinSplitter", "plate2", aero_p, 2.44, 2.56, -0.56, 0.56, 0.006, cols=14, rows=2, out_push=0.008)

	# Aggressive fighter-pilot visor + glowing brow strip + glint
	sculpt_patch("Glass", "glass", aero_p, vis_top, vis_bot, -1.32, 1.32, 0.005, cols=32, rows=6, out_push=0.003)
	sculpt_patch("VisorLight", "visor", aero_p, lambda a: vis_top(a) - 0.030, vis_top, -1.32, 1.32, 0.003,
			cols=30, rows=1, out_push=0.009)
	sculpt_patch("Glint", "glint", aero_p, lambda a: vis_top(a) + 0.06, lambda a: vis_top(a) + 0.11, -0.85, 0.35, 0.002,
			cols=16, rows=1, out_push=0.009)

	# Continuous brow ram-air scoop -> knife-edge dorsal scan-pulse aero fin (`Fin`)
	sculpt_patch("Scoop", "plate2", aero_p, 0.36, 1.04, -0.09, 0.09, 0.010, cols=4, rows=7, out_push=0.006)
	box("ScoopIntake", "rubber", (0.020, 0.012, 0.009), (0.0, 0.136, 0.086), (0.45, 0.0, 0.0), bevel=0.001)
	fin_outline = [(-0.125, -0.020), (0.088, -0.020), (0.062, 0.010), (-0.135, 0.032)]
	prism("Fin", "plate2", fin_outline, 0.014, (0.0, -0.028, 0.136), (0.0, 0.0, 0.0), bevel=0.002, axis="X")
	box("FinGlow", "glow", (0.006, 0.165, 0.0045), (0.0, -0.034, 0.159), (-0.11, 0.0, 0.0), bevel=0.001)

	# Clean high-mounted split-wing rear aero spoiler (zero strake poke-through, above vitals bay)
	def wing_p(p, a):
		pt = aero_p(p, a)
		k = (p - 1.06) / 0.30
		pt.y -= 0.014 + 0.026 * k
		pt.z += 0.008 - 0.004 * k
		return pt

	sculpt_patch("Spoiler", "plate2", wing_p, 1.06, 1.36, PI - 0.72, PI + 0.72, 0.007, cols=18, rows=3)
	for side in (-1.0, 1.0):
		sp_pt, _, _, _ = sculpt_frame(aero_p, 1.22, PI + side * 0.45, out=0.002)
		box("SpoilerStrake", "plate2", (0.007, 0.028, 0.016), sp_pt + Vector((0.0, -0.010, 0.004)), (0.25, 0.0, 0.0), bevel=0.001)

	# Flush temple pivot pods + chin intake gills + racing livery stripe
	for side in (-1.0, 1.0):
		ep, en, _, _ = sculpt_frame(aero_p, 1.76, side * (PI * 0.5 + 0.14), out=0.005)
		erot = rot_outward(en)
		cyl("Pod", "plate2", 0.035, 0.022, ep, erot, r2=0.031, verts=20, bevel=0.004)
		torus("PodLight", "glow", 0.025, 0.0025, ep + en * 0.011, erot, maj_s=20, min_s=8)
		for k in range(3):
			vp, vn, _, _ = sculpt_frame(aero_p, 2.18 + k * 0.08, side * 0.74, out=0.009)
			box("Vent", "rubber", (0.026, 0.006, 0.007), vp, rot_forward(vn), bevel=0.001)

	sculpt_patch("Livery", "dim", aero_p, 0.28, 1.18, -0.42, -0.30, 0.003, cols=2, rows=10, out_push=0.007)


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
	scene.render.resolution_x = 320
	scene.render.resolution_y = 320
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

	angles = [(0.0, 0.06), (0.65, 0.14), (PI * 0.5, 0.04), (PI - 0.42, 0.12)]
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
	_stitch(shots, out_file, 320, 320)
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
