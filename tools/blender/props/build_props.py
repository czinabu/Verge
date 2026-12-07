"""Build all CC0 debris and Ashfront set-piece GLBs in Blender 5.3.

Replaces the 21 Fab Megascans debris props (``assets/props/debris/``) and
19 Fab Megascans set-piece props (``assets/props/scans/``) with Blender-built
meshes sharing Verge's CC0 textures in ``assets/textures/`` via
``GroundDress.scan_material``.

Run:
    blender --background --python-exit-code 1 --python tools/blender/props/build_props.py
    blender --background --python-exit-code 1 --python tools/blender/props/build_props.py -- --preview <out_dir>
"""

from __future__ import annotations

import argparse
import math
import os
import random
import sys
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

DEBRIS_DIR = os.path.join("assets", "props", "debris")
SCANS_DIR = os.path.join("assets", "props", "scans")

# Exact Godot (W, H, D) sizes from ``worlds/ashfront/map.gd`` (``SCRAP`` + ``_cover_scan``).
SCAN_SPECS: dict[str, tuple[float, float, float]] = {
	"cover_barrier": (3.13, 0.83, 0.65),
	"cover_sandbag_a": (1.96, 1.12, 0.85),
	"cover_sheet_a": (1.86, 1.26, 0.14),
	"scrap_generator": (0.99, 1.00, 0.88),
	"scrap_fuel_tank": (2.67, 1.89, 1.46),
	"scrap_drum": (0.68, 1.39, 0.59),
	"barrel_a": (0.62, 0.88, 0.66),
	"barrel_b": (0.58, 0.88, 0.60),
	"ruin_pipe": (1.72, 0.51, 0.52),
	"ruin_beam_a": (0.63, 0.62, 0.35),
	"ruin_beam_b": (0.67, 0.72, 0.41),
	"ruin_frame": (1.40, 1.04, 0.42),
	"ruin_wall_a": (2.06, 0.95, 0.27),
	"ruin_wall_b": (2.44, 0.95, 1.38),
	"cover_sandbag_b": (2.50, 1.52, 0.54),
	"cover_sheet_b": (3.26, 1.00, 0.13),
	"tree_burnt_a": (0.66, 1.55, 0.40),
	"tree_burnt_b": (0.14, 0.88, 0.14),
	"tree_burnt_c": (0.25, 1.02, 0.20),
}


def _clear_scene() -> None:
	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.object.delete(use_global=False)
	for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.lights, bpy.data.cameras):
		for item in list(coll):
			if item.users == 0:
				coll.remove(item)


def _hash3(ix: int, iy: int, iz: int, seed: int) -> float:
	n = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1597334677) & 0x7FFFFFFF
	n = (n ^ (n >> 13)) * 1274126177 & 0x7FFFFFFF
	return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def _vnoise(p: Vector, seed: int) -> float:
	ix, iy, iz = math.floor(p.x), math.floor(p.y), math.floor(p.z)
	fx, fy, fz = p.x - ix, p.y - iy, p.z - iz
	ux = fx * fx * (3.0 - 2.0 * fx)
	uy = fy * fy * (3.0 - 2.0 * fy)
	uz = fz * fz * (3.0 - 2.0 * fz)

	def c(dx: int, dy: int, dz: int) -> float:
		return _hash3(ix + dx, iy + dy, iz + dz, seed)

	c00 = c(0, 0, 0) * (1.0 - ux) + c(1, 0, 0) * ux
	c10 = c(0, 1, 0) * (1.0 - ux) + c(1, 1, 0) * ux
	c01 = c(0, 0, 1) * (1.0 - ux) + c(1, 0, 1) * ux
	c11 = c(0, 1, 1) * (1.0 - ux) + c(1, 1, 1) * ux
	c0 = c00 * (1.0 - uy) + c10 * uy
	c1 = c01 * (1.0 - uy) + c11 * uy
	return (c0 * (1.0 - uz) + c1 * uz) * 2.0 - 1.0


def _fbm(p: Vector, seed: int, octaves: int = 3) -> float:
	total = 0.0
	amp = 0.5
	freq = 1.0
	for i in range(octaves):
		total += amp * _vnoise(p * freq, seed + i * 29)
		freq *= 2.05
		amp *= 0.5
	return total


def _box_uv(bm: bmesh.types.BMesh, uv_scale: float = 1.0) -> None:
	uv_layer = bm.loops.layers.uv.verify()
	for face in bm.faces:
		n = face.normal
		ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
		for loop in face.loops:
			co = loop.vert.co
			if az >= ax and az >= ay:
				u, v = co.x, co.y
			elif ax >= ay and ax >= az:
				u, v = co.y, co.z
			else:
				u, v = co.x, co.z
			loop[uv_layer].uv = (u * uv_scale + 0.5, v * uv_scale + 0.5)


def _xform(rot: tuple[float, float, float] = (0.0, 0.0, 0.0), pos: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> Matrix:
	return Matrix.Translation(Vector(pos)) @ Euler(rot, "XYZ").to_matrix().to_4x4()


def _add_box(bm: bmesh.types.BMesh, size: tuple[float, float, float], pos: tuple[float, float, float] = (0.0, 0.0, 0.0), rot: tuple[float, float, float] = (0.0, 0.0, 0.0), bevel: float = 0.0) -> list[bmesh.types.BMVert]:
	ret = bmesh.ops.create_cube(bm, size=1.0)
	verts = ret["verts"]
	s = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
	bmesh.ops.transform(bm, matrix=_xform(rot, pos) @ s, verts=verts)
	if bevel > 0.0:
		edges = list({e for v in verts for e in v.link_edges})
		bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
	return verts


def _add_cyl(bm: bmesh.types.BMesh, radius: float, length: float, segs: int = 12, pos: tuple[float, float, float] = (0.0, 0.0, 0.0), rot: tuple[float, float, float] = (0.0, 0.0, 0.0), r2: float | None = None) -> list[bmesh.types.BMVert]:
	ret = bmesh.ops.create_cone(
		bm,
		cap_ends=True,
		cap_tris=False,
		segments=segs,
		radius1=radius,
		radius2=radius if r2 is None else r2,
		depth=length,
	)
	verts = ret["verts"]
	bmesh.ops.transform(bm, matrix=_xform(rot, pos), verts=verts)
	return verts


def _add_rock_lump(bm: bmesh.types.BMesh, radii: tuple[float, float, float], seed: int, subdiv: int = 2, amp: float = 0.22, pos: tuple[float, float, float] = (0.0, 0.0, 0.0), rot: tuple[float, float, float] = (0.0, 0.0, 0.0), flat_bottom: bool = True) -> None:
	sub = bmesh.new()
	bmesh.ops.create_icosphere(sub, subdivisions=subdiv, radius=1.0)
	for v in sub.verts:
		p = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2]))
		n = _fbm(p * 3.2 + Vector((seed * 0.37, 0.0, 0.0)), seed, 3)
		p += v.co.normalized() * (amp * min(radii) * n)
		if flat_bottom and p.z < -radii[2] * 0.45:
			p.z = -radii[2] * 0.45
		v.co = p
	bmesh.ops.transform(sub, matrix=_xform(rot, pos), verts=sub.verts)
	tmp_mesh = bpy.data.meshes.new("_tmp")
	sub.to_mesh(tmp_mesh)
	sub.free()
	bm.from_mesh(tmp_mesh)
	bpy.data.meshes.remove(tmp_mesh)


def _add_sandbag(bm: bmesh.types.BMesh, size: tuple[float, float, float], pos: tuple[float, float, float], rot: tuple[float, float, float], seed: int) -> None:
	sub = bmesh.new()
	bmesh.ops.create_cube(sub, size=1.0)
	bmesh.ops.subdivide_edges(sub, edges=sub.edges, cuts=2, use_grid_fill=True)
	hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
	for v in sub.verts:
		p = v.co.copy()  # in [-0.5, 0.5]
		r_xy = math.sqrt((p.x * 2.0) ** 2 + (p.y * 2.0) ** 2)
		bulge = max(0.25, 1.0 - 0.35 * (p.x * 2.0) ** 2 - 0.18 * (p.y * 2.0) ** 2)
		crease = 0.05 * math.sin(p.x * 9.0 + seed)
		v.co = Vector((
			p.x * size[0],
			p.y * size[1] * (1.0 - 0.15 * abs(p.x)),
			p.z * size[2] * bulge + crease * hz - 0.04 * max(0.0, r_xy - 0.8) * hz,
		))
	bmesh.ops.transform(sub, matrix=_xform(rot, pos), verts=sub.verts)
	tmp_mesh = bpy.data.meshes.new("_tmp_bag")
	sub.to_mesh(tmp_mesh)
	sub.free()
	bm.from_mesh(tmp_mesh)
	bpy.data.meshes.remove(tmp_mesh)


def _normalize_debris(bm: bmesh.types.BMesh, max_height: float = 0.42) -> None:
	bm.verts.ensure_lookup_table()
	xs = [v.co.x for v in bm.verts]
	ys = [v.co.y for v in bm.verts]
	zs = [v.co.z for v in bm.verts]
	cx = 0.5 * (min(xs) + max(xs))
	cy = 0.5 * (min(ys) + max(ys))
	min_z = min(zs)
	span_xy = max(max(xs) - min(xs), max(ys) - min(ys), 1e-5)
	inv = 1.0 / span_xy
	height = (max(zs) - min_z) * inv
	z_scale = min(1.0, max_height / max(height, 1e-5))
	for v in bm.verts:
		v.co.x = (v.co.x - cx) * inv
		v.co.y = (v.co.y - cy) * inv
		v.co.z = (v.co.z - min_z) * inv * z_scale
		if v.co.z < 0.0:
			v.co.z = 0.0


def _fit_scan_bounds(bm: bmesh.types.BMesh, target_godot: tuple[float, float, float]) -> None:
	# target_godot = (W, H, D) -> Blender (W, D, H)
	tw, td, th = target_godot[0], target_godot[2], target_godot[1]
	bm.verts.ensure_lookup_table()
	xs = [v.co.x for v in bm.verts]
	ys = [v.co.y for v in bm.verts]
	zs = [v.co.z for v in bm.verts]
	min_x, max_x = min(xs), max(xs)
	min_y, max_y = min(ys), max(ys)
	min_z, max_z = min(zs), max(zs)
	cx = 0.5 * (min_x + max_x)
	cy = 0.5 * (min_y + max_y)
	sx = tw / max(max_x - min_x, 1e-5)
	sy = td / max(max_y - min_y, 1e-5)
	sz = th / max(max_z - min_z, 1e-5)
	for v in bm.verts:
		v.co.x = (v.co.x - cx) * sx
		v.co.y = (v.co.y - cy) * sy
		v.co.z = (v.co.z - min_z) * sz


def _finalize_and_export(bm: bmesh.types.BMesh, name: str, out_dir: str, uv_scale: float = 1.2, smooth: bool = False, max_tris: int | None = None) -> tuple[int, tuple[float, float, float]]:
	bmesh.ops.triangulate(bm, faces=bm.faces)
	_box_uv(bm, uv_scale=uv_scale)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()

	for poly in mesh.polygons:
		poly.use_smooth = smooth

	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)

	if max_tris is not None and len(mesh.polygons) > max_tris:
		mod = obj.modifiers.new(name="Decimate", type="DECIMATE")
		mod.ratio = (max_tris - 12) / float(len(mesh.polygons))
		bpy.context.view_layer.objects.active = obj
		bpy.ops.object.modifier_apply(modifier=mod.name)
		bm2 = bmesh.new()
		bm2.from_mesh(obj.data)
		bmesh.ops.triangulate(bm2, faces=bm2.faces)
		_box_uv(bm2, uv_scale=uv_scale)
		bm2.to_mesh(obj.data)
		bm2.free()

	tris = len(obj.data.polygons)
	verts = [v.co for v in obj.data.vertices]
	gx = max(v.x for v in verts) - min(v.x for v in verts)
	gy = max(v.z for v in verts) - min(v.z for v in verts)
	gz = max(v.y for v in verts) - min(v.y for v in verts)

	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.context.view_layer.objects.active = obj
	out_path = os.path.join(out_dir, f"{name}.glb")
	bpy.ops.export_scene.gltf(
		filepath=out_path,
		use_selection=True,
		export_format="GLB",
		export_yup=True,
		export_apply=True,
		export_texcoords=True,
		export_normals=True,
		export_materials="NONE",
	)
	return tris, (gx, gy, gz)


# ---------------------------------------------------------------------------
# Debris builders (21)
# ---------------------------------------------------------------------------

def _build_debris(name: str) -> tuple[bmesh.types.BMesh, bool]:
	bm = bmesh.new()
	smooth = False
	if name == "chunk_concrete_a":
		_add_rock_lump(bm, (0.48, 0.38, 0.24), seed=101, subdiv=2, amp=0.30, flat_bottom=True)
		_add_rock_lump(bm, (0.18, 0.14, 0.10), seed=102, subdiv=1, amp=0.22, pos=(0.35, -0.18, -0.06))
	elif name == "chunk_concrete_b":
		_add_rock_lump(bm, (0.42, 0.34, 0.22), seed=103, subdiv=2, amp=0.28, rot=(0.12, -0.08, 0.4))
		_add_box(bm, (0.28, 0.20, 0.08), pos=(-0.18, 0.16, 0.02), rot=(0.25, 0.15, -0.4))
	elif name == "chunk_cinder":
		_add_box(bm, (0.46, 0.26, 0.20), pos=(0.0, 0.0, 0.10), rot=(0.08, -0.05, 0.2))
		_add_box(bm, (0.22, 0.22, 0.16), pos=(0.24, 0.02, 0.08), rot=(-0.12, 0.18, -0.3))
		_add_rock_lump(bm, (0.14, 0.12, 0.09), seed=105, subdiv=1, amp=0.25, pos=(-0.28, -0.14, 0.04))
	elif name == "slab_concrete":
		sub = bmesh.new()
		bmesh.ops.create_icosphere(sub, subdivisions=2, radius=1.0)
		for v in sub.verts:
			v.co.x *= 0.50
			v.co.y *= 0.36
			v.co.z = max(-0.07, min(0.08, v.co.z * 0.08)) + _fbm(v.co * 4.5, 201, 2) * 0.025
		tmp = bpy.data.meshes.new("_slab")
		sub.to_mesh(tmp)
		sub.free()
		bm.from_mesh(tmp)
		bpy.data.meshes.remove(tmp)
	elif name == "slab_asphalt":
		_add_rock_lump(bm, (0.50, 0.34, 0.08), seed=202, subdiv=2, amp=0.24, rot=(0.04, -0.03, 0.1))
		_add_rock_lump(bm, (0.22, 0.16, 0.05), seed=203, subdiv=1, amp=0.18, pos=(0.30, -0.18, -0.01), rot=(0.15, 0.1, 0.5))
	elif name == "plate_sheet":
		# Corrugated bent sheet (5 waves, <= 200 tris)
		cols, rows = 10, 4
		grid = []
		for r in range(rows):
			row_v = []
			y = -0.32 + r * (0.64 / (rows - 1))
			for c in range(cols):
				x = -0.50 + c * (1.0 / (cols - 1))
				z = 0.028 * math.sin(c * math.pi * 0.9) + 0.045 * (x * x)
				row_v.append(bm.verts.new((x, y, z)))
			grid.append(row_v)
		for r in range(rows - 1):
			for c in range(cols - 1):
				bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
		bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.016)
	elif name == "plate_scrap":
		_add_box(bm, (0.68, 0.44, 0.024), pos=(-0.05, 0.0, 0.03), rot=(0.08, -0.06, 0.15))
		_add_box(bm, (0.38, 0.34, 0.022), pos=(0.24, -0.08, 0.06), rot=(-0.28, 0.22, -0.4))
		_add_box(bm, (0.64, 0.04, 0.05), pos=(-0.04, 0.0, 0.05), rot=(0.08, -0.06, 0.15))
	elif name == "rod_bar":
		_add_cyl(bm, 0.018, 0.96, segs=6, pos=(0.0, 0.0, 0.02), rot=(0.05, 1.50, 0.20))
		_add_cyl(bm, 0.016, 0.82, segs=6, pos=(0.06, 0.08, 0.04), rot=(-0.08, 1.44, -0.45))
		_add_cyl(bm, 0.014, 0.65, segs=6, pos=(-0.10, -0.06, 0.05), rot=(0.12, 1.38, 0.85))
	elif name == "rod_beam":
		# Snapped H/I beam lying on ground
		_add_box(bm, (0.96, 0.03, 0.15), pos=(0.0, -0.08, 0.08), rot=(0.08, 0.04, 0.12))
		_add_box(bm, (0.94, 0.03, 0.15), pos=(0.0, 0.08, 0.08), rot=(0.08, 0.04, 0.12))
		_add_box(bm, (0.95, 0.15, 0.028), pos=(0.0, 0.0, 0.08), rot=(0.08, 0.04, 0.12))
	elif name in ("pile_bricks", "pile_brick_spill"):
		rng = random.Random(301 if name == "pile_bricks" else 302)
		is_spill = name == "pile_brick_spill"
		# Low core rubble bed
		_add_rock_lump(bm, (0.44, 0.40, 0.11 if not is_spill else 0.06), seed=310, subdiv=2, amp=0.18, pos=(0.0, 0.0, 0.04))
		count = 26 if not is_spill else 30
		for i in range(count):
			ang = rng.uniform(0.0, math.tau)
			rad = rng.uniform(0.04, 0.42 if not is_spill else 0.46)
			x = math.cos(ang) * rad
			y = math.sin(ang) * rad * 0.9
			z = (0.14 * max(0.0, 1.0 - rad * 2.1) if not is_spill else 0.04 * max(0.0, 1.0 - rad * 2.0)) + rng.uniform(0.01, 0.05)
			bw = rng.uniform(0.14, 0.19)
			bd = rng.uniform(0.07, 0.10)
			bh = rng.uniform(0.045, 0.065)
			_add_box(bm, (bw, bd, bh), pos=(x, y, z), rot=(rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(0.0, math.tau)))
	elif name in ("pile_construction", "pile_concrete", "pile_ruin", "pile_spill"):
		seed_map = {"pile_construction": 401, "pile_concrete": 402, "pile_ruin": 403, "pile_spill": 404}
		seed = seed_map[name]
		rng = random.Random(seed)
		is_spill = name == "pile_spill"
		_add_rock_lump(bm, (0.46, 0.42, 0.14 if not is_spill else 0.08), seed=seed, subdiv=2, amp=0.22, pos=(0.0, 0.0, 0.05))
		_add_rock_lump(bm, (0.28, 0.24, 0.12 if not is_spill else 0.06), seed=seed + 7, subdiv=2, amp=0.24, pos=(0.14, -0.10, 0.08 if not is_spill else 0.04))
		chunks = 14 if not is_spill else 18
		for i in range(chunks):
			ang = rng.uniform(0.0, math.tau)
			rad = rng.uniform(0.06, 0.44)
			x = math.cos(ang) * rad
			y = math.sin(ang) * rad * 0.9
			z = (0.14 * max(0.0, 1.0 - rad * 1.9) if not is_spill else 0.05) + rng.uniform(0.0, 0.05)
			_add_rock_lump(
				bm,
				(rng.uniform(0.07, 0.13), rng.uniform(0.06, 0.11), rng.uniform(0.035, 0.07)),
				seed=seed + 20 + i,
				subdiv=1,
				amp=0.28,
				pos=(x, y, z),
				rot=(rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), rng.uniform(0.0, math.tau)),
			)
		if name in ("pile_construction", "pile_ruin"):
			_add_cyl(bm, 0.012, 0.58, segs=6, pos=(0.05, 0.02, 0.16), rot=(0.25, 1.25, 0.6))
			_add_box(bm, (0.44, 0.10, 0.03), pos=(-0.08, 0.10, 0.12), rot=(0.22, -0.18, 0.5))
		if name == "pile_ruin":
			_add_box(bm, (0.30, 0.22, 0.06), pos=(-0.12, -0.06, 0.14), rot=(-0.28, 0.24, 0.9))
	elif name == "litter_ammo":
		_add_box(bm, (0.46, 0.22, 0.18), pos=(0.0, 0.0, 0.09), bevel=0.008)
		_add_box(bm, (0.49, 0.24, 0.035), pos=(0.0, 0.0, 0.185), bevel=0.005)
		_add_box(bm, (0.04, 0.25, 0.07), pos=(0.24, 0.0, 0.16))  # latch
		_add_box(bm, (0.18, 0.03, 0.025), pos=(0.0, 0.0, 0.21))  # handle bar
	elif name == "litter_box":
		_add_box(bm, (0.42, 0.30, 0.17), pos=(0.0, 0.0, 0.085), bevel=0.006)
		# Slightly flared top flaps + strapping bands
		_add_box(bm, (0.42, 0.15, 0.015), pos=(0.0, -0.07, 0.185), rot=(-0.22, 0.0, 0.0))
		_add_box(bm, (0.42, 0.15, 0.015), pos=(0.0, 0.07, 0.18), rot=(0.18, 0.0, 0.0))
		_add_box(bm, (0.025, 0.31, 0.175), pos=(-0.11, 0.0, 0.088))
		_add_box(bm, (0.025, 0.31, 0.175), pos=(0.11, 0.0, 0.088))
	elif name == "litter_crate":
		_add_box(bm, (0.44, 0.32, 0.18), pos=(0.0, 0.0, 0.09))
		for sx in (-0.195, 0.195):
			_add_box(bm, (0.045, 0.335, 0.196), pos=(sx, 0.0, 0.098))
		for sy in (-0.135, 0.135):
			_add_box(bm, (0.465, 0.045, 0.204), pos=(0.0, sy, 0.102))
	elif name == "litter_crate_long":
		_add_box(bm, (0.96, 0.32, 0.22), pos=(0.0, 0.0, 0.11))
		_add_box(bm, (1.00, 0.35, 0.04), pos=(0.0, 0.0, 0.22))
		for sx in (-0.42, -0.14, 0.14, 0.42):
			_add_box(bm, (0.045, 0.36, 0.25), pos=(sx, 0.0, 0.125))
	elif name == "litter_wheel":
		smooth = False
		# Annular tire carcass (profile revolved into a recessed wheel well)
		segs = 14
		prof = [
			(0.28, 0.03), (0.45, 0.0), (0.50, 0.07),
			(0.50, 0.27), (0.45, 0.34), (0.28, 0.31),
			(0.25, 0.22), (0.25, 0.11),
		]
		rings = []
		for i in range(segs):
			ang = i * (math.tau / segs)
			ca, sa = math.cos(ang), math.sin(ang)
			rings.append([bm.verts.new((r * ca, r * sa, z)) for (r, z) in prof])
		np = len(prof)
		for i in range(segs):
			j = (i + 1) % segs
			for k in range(np):
				kn = (k + 1) % np
				bm.faces.new((rings[i][k], rings[j][k], rings[j][kn], rings[i][kn]))
		# Recessed steel dish + raised hub & lugs
		_add_cyl(bm, 0.26, 0.14, segs=14, pos=(0.0, 0.0, 0.16))
		_add_cyl(bm, 0.09, 0.21, segs=10, pos=(0.0, 0.0, 0.19))
		for i in range(8):
			ang = i * (math.tau / 8.0)
			_add_box(bm, (0.07, 0.08, 0.31), pos=(math.cos(ang) * 0.47, math.sin(ang) * 0.47, 0.17), rot=(0.0, 0.0, ang))
	elif name == "litter_tank":
		smooth = True
		_add_cyl(bm, 0.20, 0.68, segs=16, pos=(0.0, 0.0, 0.22), rot=(0.0, math.pi * 0.5, 0.0))
		_add_cyl(bm, 0.17, 0.08, segs=14, pos=(-0.37, 0.0, 0.22), rot=(0.0, math.pi * 0.5, 0.0), r2=0.20)
		_add_cyl(bm, 0.20, 0.08, segs=14, pos=(0.37, 0.0, 0.22), rot=(0.0, math.pi * 0.5, 0.0), r2=0.17)
		# Cradle bands & valve collar
		for sx in (-0.20, 0.20):
			_add_box(bm, (0.06, 0.42, 0.14), pos=(sx, 0.0, 0.07))
		_add_cyl(bm, 0.07, 0.08, segs=10, pos=(0.42, 0.0, 0.22), rot=(0.0, math.pi * 0.5, 0.0))
	else:
		raise ValueError(f"Unknown debris: {name}")

	max_h = 0.41 if name.startswith("litter_") else 0.34
	_normalize_debris(bm, max_height=max_h)
	return bm, smooth


# ---------------------------------------------------------------------------
# Set-piece builders (19)
# ---------------------------------------------------------------------------

def _build_scan(name: str) -> tuple[bmesh.types.BMesh, bool]:
	bm = bmesh.new()
	smooth = False
	tw, th, td = SCAN_SPECS[name]
	# Work in Blender coords: X=tw, Y=td, Z=th
	if name == "cover_barrier":
		# Jersey concrete barrier along X
		prof = [
			(-td * 0.50, 0.0),
			(td * 0.50, 0.0),
			(td * 0.50, th * 0.16),
			(td * 0.28, th * 0.34),
			(td * 0.19, th * 0.96),
			(td * 0.14, th),
			(-td * 0.14, th),
			(-td * 0.19, th * 0.96),
			(-td * 0.28, th * 0.34),
			(-td * 0.50, th * 0.16),
		]
		half_x = tw * 0.495
		front_v = [bm.verts.new((-half_x, y, z)) for (y, z) in prof]
		back_v = [bm.verts.new((half_x, y, z)) for (y, z) in prof]
		bm.faces.new(front_v)
		bm.faces.new(list(reversed(back_v)))
		n = len(prof)
		for i in range(n):
			j = (i + 1) % n
			bm.faces.new((front_v[i], back_v[i], back_v[j], front_v[j]))
		# Lifting / drainage notches at base
		for sx in (-tw * 0.25, tw * 0.25):
			_add_box(bm, (0.28, td * 0.92, 0.07), pos=(sx, 0.0, 0.035))
	elif name == "cover_sandbag_a":
		rng = random.Random(701)
		rows = 5
		cols = 5
		bag_w = tw / cols * 1.06
		bag_h = th / rows * 1.04
		bag_d = td * 0.88
		for r in range(rows):
			z = (r + 0.5) * (th / rows)
			stagger = (bag_w * 0.45) if (r % 2 == 1) else 0.0
			n_col = cols if r % 2 == 0 else cols - 1
			for c in range(n_col):
				x = -tw * 0.5 + bag_w * 0.5 + stagger + c * ((tw - bag_w - stagger * 2.0) / max(1, n_col - 1)) if n_col > 1 else 0.0
				y = rng.uniform(-0.04, 0.04) - 0.08 * math.cos(x * 1.2)
				_add_sandbag(bm, (bag_w, bag_d * (1.0 - r * 0.05), bag_h), (x, y, z), (rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), rng.uniform(-0.06, 0.06)), 710 + r * 10 + c)
	elif name == "cover_sandbag_b":
		rng = random.Random(702)
		rows = 6
		cols = 6
		bag_w = tw / cols * 1.05
		bag_h = th / rows * 1.04
		bag_d = td * 0.90
		for r in range(rows):
			z = (r + 0.5) * (th / rows)
			stagger = (bag_w * 0.42) if (r % 2 == 1) else 0.0
			n_col = cols if r % 2 == 0 else cols - 1
			for c in range(n_col):
				x = -tw * 0.5 + bag_w * 0.5 + stagger + c * ((tw - bag_w - stagger * 2.0) / max(1, n_col - 1))
				y = rng.uniform(-0.025, 0.025)
				_add_sandbag(bm, (bag_w, bag_d * (1.0 - r * 0.04), bag_h), (x, y, z), (rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), rng.uniform(-0.04, 0.04)), 810 + r * 10 + c)
	elif name in ("cover_sheet_a", "cover_sheet_b"):
		panels = 2 if name == "cover_sheet_a" else 3
		# Corrugated steel sheet
		cols = 18 if name == "cover_sheet_a" else 26
		grid = []
		for r in range(3):
			z = r * (th * 0.47) + th * 0.03
			row_v = []
			for c in range(cols):
				x = -tw * 0.49 + c * ((tw * 0.98) / (cols - 1))
				y = math.sin(c * math.pi * 0.85) * (td * 0.28)
				row_v.append(bm.verts.new((x, y, z)))
			grid.append(row_v)
		for r in range(2):
			for c in range(cols - 1):
				bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
		bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.022)
		# Frame posts & rails
		for i in range(panels + 1):
			px = -tw * 0.47 + i * ((tw * 0.94) / panels)
			_add_box(bm, (0.06, td * 0.92, th), pos=(px, 0.0, th * 0.5))
		for pz in (th * 0.14, th * 0.55, th * 0.92):
			_add_box(bm, (tw * 0.98, td * 0.72, 0.045), pos=(0.0, 0.0, pz))
	elif name == "scrap_generator":
		# Skid rails + canopy cabinet + radiator grille + top muffler
		_add_box(bm, (tw * 0.98, td * 0.95, 0.09), pos=(0.0, 0.0, 0.045))
		_add_box(bm, (tw * 0.88, td * 0.84, th * 0.66), pos=(-0.03, 0.0, 0.09 + th * 0.33), bevel=0.025)
		_add_box(bm, (tw * 0.16, td * 0.72, th * 0.52), pos=(tw * 0.40, 0.0, 0.09 + th * 0.28))  # control panel box
		for i in range(5):
			_add_box(bm, (0.03, td * 0.62, 0.035), pos=(-tw * 0.48, 0.0, 0.24 + i * 0.10))  # radiator louvers
		_add_cyl(bm, 0.09, tw * 0.42, segs=12, pos=(0.05, -0.10, th - 0.12), rot=(0.0, math.pi * 0.5, 0.0))  # muffler
		_add_cyl(bm, 0.035, 0.16, segs=10, pos=(0.24, -0.10, th - 0.06))  # stack
	elif name == "scrap_fuel_tank":
		smooth = True
		r = min(th, td) * 0.42
		# Two welded A-frame cradle supports
		for sx in (-tw * 0.28, tw * 0.28):
			_add_box(bm, (0.14, td * 0.94, 0.10), pos=(sx, 0.0, 0.05))
			_add_box(bm, (0.12, 0.14, th * 0.48), pos=(sx, -td * 0.28, th * 0.26), rot=(0.24, 0.0, 0.0))
			_add_box(bm, (0.12, 0.14, th * 0.48), pos=(sx, td * 0.28, th * 0.26), rot=(-0.24, 0.0, 0.0))
		# Main tank cylinder + dished heads
		_add_cyl(bm, r, tw * 0.82, segs=20, pos=(0.0, 0.0, th * 0.54), rot=(0.0, math.pi * 0.5, 0.0))
		_add_cyl(bm, r * 0.78, 0.16, segs=20, pos=(-tw * 0.45, 0.0, th * 0.54), rot=(0.0, math.pi * 0.5, 0.0), r2=r)
		_add_cyl(bm, r, 0.16, segs=20, pos=(tw * 0.45, 0.0, th * 0.54), rot=(0.0, math.pi * 0.5, 0.0), r2=r * 0.78)
		# Top hatch & guard rail
		_add_cyl(bm, 0.20, 0.16, segs=12, pos=(0.0, 0.0, th - 0.12))
		_add_box(bm, (0.55, 0.45, 0.05), pos=(0.0, 0.0, th - 0.03))
	elif name == "scrap_drum":
		smooth = True
		r = min(tw, td) * 0.40
		# Caged chemical drum stack in angle-iron frame
		_add_box(bm, (tw * 0.98, td * 0.98, 0.08), pos=(0.0, 0.0, 0.04))
		_add_box(bm, (tw * 0.94, td * 0.94, 0.05), pos=(0.0, 0.0, th - 0.03))
		for sx in (-tw * 0.44, tw * 0.44):
			for sy in (-td * 0.44, td * 0.44):
				_add_box(bm, (0.045, 0.045, th * 0.96), pos=(sx, sy, th * 0.50))
		_add_cyl(bm, r, th * 0.78, segs=16, pos=(0.0, 0.0, th * 0.46))
		_add_cyl(bm, r * 1.04, 0.04, segs=16, pos=(0.0, 0.0, th * 0.34))
		_add_cyl(bm, r * 1.04, 0.04, segs=16, pos=(0.0, 0.0, th * 0.58))
		_add_cyl(bm, 0.08, 0.12, segs=10, pos=(0.0, 0.0, th * 0.90))
	elif name in ("barrel_a", "barrel_b"):
		smooth = True
		r = min(tw, td) * 0.48
		tilt = (0.04, -0.03, 0.0) if name == "barrel_a" else (-0.02, 0.02, 0.4)
		_add_cyl(bm, r, th * 0.96, segs=18, pos=(0.0, 0.0, th * 0.50), rot=tilt)
		# Rim chimes and rolling ribs
		rib_z = (0.04, 0.32, 0.66, 0.96) if name == "barrel_a" else (0.04, 0.28, 0.50, 0.72, 0.96)
		for fz in rib_z:
			_add_cyl(bm, r * 1.05, 0.035, segs=18, pos=(0.0, 0.0, th * fz), rot=tilt)
		# Top bungs
		_add_cyl(bm, 0.045, 0.04, segs=8, pos=(0.11, 0.05, th * 0.98), rot=tilt)
		_add_cyl(bm, 0.025, 0.04, segs=8, pos=(-0.10, -0.06, th * 0.98), rot=tilt)
	elif name == "ruin_pipe":
		smooth = True
		r = min(th, td) * 0.41
		# Concrete pipe saddle blocks
		for sx in (-tw * 0.30, tw * 0.30):
			_add_box(bm, (0.18, td * 0.88, th * 0.30), pos=(sx, 0.0, th * 0.15))
		_add_cyl(bm, r, tw * 0.95, segs=18, pos=(0.0, 0.0, th * 0.54), rot=(0.0, math.pi * 0.5, 0.0))
		# Bolted end flanges & center collar
		for sx in (-tw * 0.46, 0.0, tw * 0.46):
			_add_cyl(bm, r * 1.22, 0.07, segs=18, pos=(sx, 0.0, th * 0.54), rot=(0.0, math.pi * 0.5, 0.0))
	elif name in ("ruin_beam_a", "ruin_beam_b"):
		seed = 901 if name == "ruin_beam_a" else 902
		# Concrete pedestal + jagged shear break + exposed rebar
		_add_box(bm, (tw * 0.96, td * 0.96, th * 0.25), pos=(0.0, 0.0, th * 0.125), bevel=0.015)
		_add_box(bm, (tw * 0.76, td * 0.78, th * 0.58), pos=(0.0, 0.0, th * 0.48), rot=(0.04 if seed == 901 else -0.03, 0.0, 0.0))
		_add_rock_lump(bm, (tw * 0.38, td * 0.36, th * 0.16), seed=seed, subdiv=1, amp=0.28, pos=(0.0, 0.0, th * 0.76))
		for sx in (-tw * 0.20, tw * 0.20):
			for sy in (-td * 0.18, td * 0.18):
				_add_cyl(bm, 0.014, th * 0.24, segs=6, pos=(sx, sy, th * 0.88), rot=(0.15, -0.12, sx * 4.0))
	elif name == "ruin_frame":
		# Concrete frame stub (left pier, right pier, top broken lintel, sill)
		_add_box(bm, (tw * 0.98, td * 0.96, th * 0.14), pos=(0.0, 0.0, th * 0.07))
		_add_box(bm, (tw * 0.24, td * 0.82, th * 0.84), pos=(-tw * 0.36, 0.0, th * 0.50))
		_add_box(bm, (tw * 0.24, td * 0.82, th * 0.74), pos=(tw * 0.36, 0.0, th * 0.45))
		_add_box(bm, (tw * 0.72, td * 0.74, th * 0.22), pos=(-tw * 0.10, 0.0, th * 0.88), rot=(0.0, -0.05, 0.0))
		_add_cyl(bm, 0.015, tw * 0.38, segs=6, pos=(tw * 0.24, 0.0, th * 0.84), rot=(0.0, math.pi * 0.45, 0.12))
	elif name == "ruin_wall_a":
		# Breached wall stub along X with stepped ragged top
		_add_box(bm, (tw, td, th * 0.22), pos=(0.0, 0.0, th * 0.11))
		steps = [(-0.34, 0.30, 0.96), (-0.06, 0.28, 0.78), (0.20, 0.28, 0.58), (0.40, 0.18, 0.40)]
		for fx, fw, fh in steps:
			_add_box(bm, (tw * fw, td * 0.84, th * fh), pos=(tw * fx, 0.0, th * fh * 0.5))
		_add_rock_lump(bm, (tw * 0.18, td * 0.40, th * 0.14), seed=911, subdiv=1, amp=0.25, pos=(-tw * 0.15, 0.0, th * 0.84))
	elif name == "ruin_wall_b":
		# L-shaped corner ruined wall
		_add_box(bm, (tw * 0.98, td * 0.26, th * 0.20), pos=(0.0, -td * 0.36, th * 0.10))
		_add_box(bm, (tw * 0.22, td * 0.98, th * 0.20), pos=(-tw * 0.38, 0.0, th * 0.10))
		_add_box(bm, (tw * 0.58, td * 0.22, th * 0.94), pos=(-tw * 0.18, -td * 0.36, th * 0.47))
		_add_box(bm, (tw * 0.34, td * 0.19, th * 0.62), pos=(tw * 0.26, -td * 0.36, th * 0.31))
		_add_box(bm, (tw * 0.18, td * 0.84, th * 0.82), pos=(-tw * 0.38, -td * 0.04, th * 0.41))
		_add_rock_lump(bm, (0.24, 0.24, 0.14), seed=912, subdiv=1, amp=0.25, pos=(0.12, -td * 0.36, th * 0.62))
	elif name == "tree_burnt_a":
		# Flared charred stump + two jagged broken branch stubs
		_add_cyl(bm, 0.19, th * 0.22, segs=8, pos=(0.0, 0.0, th * 0.11), r2=0.13)
		_add_cyl(bm, 0.13, th * 0.58, segs=8, pos=(0.02, 0.0, th * 0.48), rot=(0.04, 0.06, 0.0), r2=0.09)
		_add_cyl(bm, 0.08, th * 0.36, segs=7, pos=(-0.10, 0.02, th * 0.80), rot=(0.12, -0.45, 0.2), r2=0.03)
		_add_cyl(bm, 0.07, th * 0.38, segs=7, pos=(0.14, -0.02, th * 0.84), rot=(-0.08, 0.48, -0.1), r2=0.02)
	elif name == "tree_burnt_b":
		_add_cyl(bm, 0.068, th * 0.52, segs=7, pos=(0.0, 0.0, th * 0.26), r2=0.048)
		_add_cyl(bm, 0.048, th * 0.48, segs=7, pos=(0.01, 0.0, th * 0.74), rot=(0.04, 0.05, 0.0), r2=0.015)
	elif name == "tree_burnt_c":
		_add_cyl(bm, 0.095, th * 0.46, segs=7, pos=(0.0, 0.0, th * 0.23), r2=0.07)
		_add_cyl(bm, 0.068, th * 0.56, segs=7, pos=(-0.02, 0.0, th * 0.72), rot=(0.05, -0.10, 0.0), r2=0.02)
		_add_cyl(bm, 0.042, th * 0.26, segs=6, pos=(0.06, 0.02, th * 0.56), rot=(0.08, 0.45, 0.0), r2=0.012)
	else:
		raise ValueError(f"Unknown scan: {name}")

	_fit_scan_bounds(bm, (tw, th, td))
	return bm, smooth


DEBRIS_LIST = [
	"chunk_concrete_a", "chunk_concrete_b", "chunk_cinder",
	"slab_concrete", "slab_asphalt",
	"plate_sheet", "plate_scrap",
	"rod_bar", "rod_beam",
	"pile_bricks", "pile_construction", "pile_concrete", "pile_ruin",
	"pile_spill", "pile_brick_spill",
	"litter_ammo", "litter_box", "litter_crate", "litter_crate_long",
	"litter_wheel", "litter_tank",
]


def _render_preview(out_dir: str) -> None:
	os.makedirs(out_dir, exist_ok=True)
	_clear_scene()
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 24
	scene.render.resolution_x = 1280
	scene.render.resolution_y = 720
	scene.view_settings.view_transform = "Standard"

	def _setup_stage() -> bpy.types.Material:
		world = bpy.data.worlds.new("Preview")
		scene.world = world
		world.use_nodes = True
		bg = world.node_tree.nodes.get("Background")
		if bg:
			bg.inputs[0].default_value = (0.14, 0.14, 0.16, 1.0)
		sun = bpy.data.lights.new("Sun", type="SUN")
		sun.energy = 3.2
		sun_obj = bpy.data.objects.new("Sun", sun)
		sun_obj.rotation_euler = Euler((0.75, 0.25, 0.8), "XYZ")
		bpy.context.collection.objects.link(sun_obj)
		mat_local = bpy.data.materials.new("Clay")
		mat_local.use_nodes = True
		bsdf = mat_local.node_tree.nodes.get("Principled BSDF")
		if bsdf:
			bsdf.inputs["Base Color"].default_value = (0.62, 0.60, 0.57, 1.0)
			bsdf.inputs["Roughness"].default_value = 0.72
		cam_data = bpy.data.cameras.new("Cam")
		cam_data.lens = 45.0
		cam_obj = bpy.data.objects.new("Cam", cam_data)
		bpy.context.collection.objects.link(cam_obj)
		scene.camera = cam_obj
		return mat_local

	mat = _setup_stage()
	cam = scene.camera

	# Sheet 1: all 21 debris in a 7x3 grid (each 1.0 m across, 1.35 m spacing)
	for idx, name in enumerate(DEBRIS_LIST):
		bpy.ops.import_scene.gltf(filepath=os.path.join(DEBRIS_DIR, f"{name}.glb"))
		objs = [o for o in bpy.context.selected_objects if o.type == "MESH"]
		col = idx % 7
		row = idx // 7
		for o in objs:
			o.location = Vector(((col - 3.0) * 1.35, (1.0 - row) * 1.35, 0.0))
			if o.data.materials:
				o.data.materials[0] = mat
			else:
				o.data.materials.append(mat)

	cam.location = Vector((0.0, -7.2, 5.4))
	cam.rotation_euler = (Vector((0.0, 0.0, 0.1)) - cam.location).to_track_quat("-Z", "Y").to_euler()
	scene.render.filepath = os.path.join(out_dir, "props_debris_sheet.png")
	bpy.ops.render.render(write_still=True)

	# Clear and render Sheet 2: all 19 set pieces + 3 cliffs
	_clear_scene()
	mat = _setup_stage()
	cam = scene.camera

	all_scans = [(SCANS_DIR, k, 1.0) for k in SCAN_SPECS] + [
		(os.path.join("assets", "props", "rocks"), c, 2.4)
		for c in ("cliff_sharp", "cliff_quarry", "cliff_coast")
	]
	for idx, (folder, name, scale) in enumerate(all_scans):
		bpy.ops.import_scene.gltf(filepath=os.path.join(folder, f"{name}.glb"))
		col = idx % 6
		row = idx // 6
		for o in [ob for ob in bpy.context.selected_objects if ob.type == "MESH"]:
			o.scale = Vector((scale, scale, scale))
			o.location = Vector(((col - 2.5) * 3.8, (1.5 - row) * 3.1, 0.0))
			if o.data.materials:
				o.data.materials[0] = mat
			else:
				o.data.materials.append(mat)

	cam.location = Vector((0.0, -16.5, 11.5))
	cam.rotation_euler = (Vector((0.0, 0.0, 0.6)) - cam.location).to_track_quat("-Z", "Y").to_euler()
	scene.render.filepath = os.path.join(out_dir, "props_scans_cliffs_sheet.png")
	bpy.ops.render.render(write_still=True)


def main() -> int:
	argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
	parser = argparse.ArgumentParser()
	parser.add_argument("--preview", type=str, default="")
	args = parser.parse_args(argv)

	os.makedirs(DEBRIS_DIR, exist_ok=True)
	os.makedirs(SCANS_DIR, exist_ok=True)

	worst_debris = 0
	worst_pile = 0
	for name in DEBRIS_LIST:
		_clear_scene()
		bm, smooth = _build_debris(name)
		budget = 1700 if (name.startswith("pile_") or "spill" in name) else 450
		tris, size = _finalize_and_export(bm, name, DEBRIS_DIR, uv_scale=1.6, smooth=smooth, max_tris=budget)
		if budget == 1700:
			worst_pile = max(worst_pile, tris)
		else:
			worst_debris = max(worst_debris, tris)
		assert tris <= budget, f"{name} exceeded budget: {tris} > {budget}"
		assert size[1] <= 0.45, f"{name} too tall: {size}"
		print(f"debris/{name}: {tris} tris, size=({size[0]:.3f}, {size[1]:.3f}, {size[2]:.3f})")

	worst_scan = 0
	for name, spec in SCAN_SPECS.items():
		_clear_scene()
		bm, smooth = _build_scan(name)
		tris, size = _finalize_and_export(bm, name, SCANS_DIR, uv_scale=1.1, smooth=smooth, max_tris=4000)
		worst_scan = max(worst_scan, tris)
		dist = math.sqrt(sum((a - b) ** 2 for a, b in zip(size, spec)))
		assert tris <= 4000 and dist < 0.05, f"{name}: tris={tris}, size={size}, spec={spec}"
		print(f"scans/{name}: {tris} tris, size=({size[0]:.3f}, {size[1]:.3f}, {size[2]:.3f}) target={spec}")

	print(f"Summary: 21 debris (max small={worst_debris}, max pile={worst_pile}), 19 scans (max={worst_scan})")

	if args.preview:
		_render_preview(args.preview)
		print(f"Saved preview sheets in {args.preview}")
	return 0


if __name__ == "__main__":
	sys.exit(main())
