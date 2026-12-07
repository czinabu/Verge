"""Build CC0 procedural cliff outcrop GLBs for ``assets/props/rocks/``.

Replaces the three Fab Megascans cliff outcrops (``cliff_sharp``,
``cliff_quarry``, ``cliff_coast``) with Blender-generated stratified rock
formations whose UVs pair with Verge's shared CC0 ``Rock051`` / ``Rock060``
textures in ``Planet.scan_material``.

Run:
    blender --background --python-exit-code 1 --python tools/blender/props/build_cliffs.py
"""

from __future__ import annotations

import math
import os
import random
import sys
import bmesh
import bpy
from mathutils import Euler, Vector

OUT_DIR = os.path.join("assets", "props", "rocks")


def _clear_scene() -> None:
	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.object.delete(use_global=False)
	for coll in (bpy.data.meshes, bpy.data.materials):
		for item in list(coll):
			if item.users == 0:
				coll.remove(item)


def _hash3(ix: int, iy: int, iz: int, seed: int) -> float:
	n = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 1597334677) & 0x7FFFFFFF
	n = (n ^ (n >> 13)) * 1274126177 & 0x7FFFFFFF
	return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def _value_noise(p: Vector, seed: int) -> float:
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


def _fbm(p: Vector, seed: int, octaves: int = 4) -> float:
	total = 0.0
	amp = 0.5
	freq = 1.0
	for i in range(octaves):
		total += amp * _value_noise(p * freq, seed + i * 31)
		freq *= 2.07
		amp *= 0.5
	return total


def _triplanar_box_uv(bm: bmesh.types.BMesh, uv_scale: float = 0.9) -> None:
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


def _normalize_mesh(bm: bmesh.types.BMesh) -> None:
	bm.verts.ensure_lookup_table()
	xs = [v.co.x for v in bm.verts]
	ys = [v.co.y for v in bm.verts]
	zs = [v.co.z for v in bm.verts]
	cx = 0.5 * (min(xs) + max(xs))
	cy = 0.5 * (min(ys) + max(ys))
	min_z = min(zs)
	span_xy = max(max(xs) - min(xs), max(ys) - min(ys), 1e-5)
	inv = 1.0 / span_xy
	for v in bm.verts:
		v.co.x = (v.co.x - cx) * inv
		v.co.y = (v.co.y - cy) * inv
		v.co.z = (v.co.z - min_z) * inv
		if v.co.z < 0.0:
			v.co.z = 0.0


def _slice_planes(bm: bmesh.types.BMesh, planes: list[tuple[Vector, Vector]]) -> None:
	for point, normal in planes:
		geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
		res = bmesh.ops.bisect_plane(
			bm,
			geom=geom,
			plane_co=point,
			plane_no=normal.normalized(),
			clear_outer=True,
			clear_inner=False,
		)
		cut_edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
		if cut_edges:
			bmesh.ops.contextual_create(bm, geom=cut_edges)


def _build_cliff(name: str, style: str, seed: int) -> bpy.types.Object:
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=4, radius=0.62)

	rng = random.Random(seed)
	if style == "sharp":
		aspect = Vector((1.0, 0.78, 1.48))
		strata_freq = 4.2
		strata_amp = 0.065
		ridge_amp = 0.24
		planes = [
			(Vector((0.36, 0.08, 0.75)), Vector((0.88, 0.24, 0.42))),
			(Vector((-0.34, -0.14, 0.80)), Vector((-0.82, -0.35, 0.45))),
			(Vector((0.02, 0.34, 0.82)), Vector((0.15, 0.90, 0.41))),
			(Vector((-0.05, -0.36, 0.70)), Vector((-0.20, -0.92, 0.34))),
			(Vector((0.0, 0.0, -0.45)), Vector((0.0, 0.0, -1.0))),
		]
	elif style == "quarry":
		aspect = Vector((1.12, 0.86, 0.96))
		strata_freq = 7.5
		strata_amp = 0.095
		ridge_amp = 0.16
		planes = [
			(Vector((0.46, 0.0, 0.40)), Vector((0.96, 0.12, 0.24))),
			(Vector((-0.44, 0.06, 0.44)), Vector((-0.94, 0.18, 0.28))),
			(Vector((0.0, 0.38, 0.52)), Vector((0.08, 0.94, 0.33))),
			(Vector((0.0, -0.38, 0.42)), Vector((-0.10, -0.96, 0.24))),
			(Vector((0.0, 0.0, 0.56)), Vector((0.18, -0.12, 0.98))),
			(Vector((0.0, 0.0, -0.38)), Vector((0.0, 0.0, -1.0))),
		]
	else:  # coast
		aspect = Vector((1.04, 0.88, 1.18))
		strata_freq = 5.6
		strata_amp = 0.08
		ridge_amp = 0.20
		planes = [
			(Vector((0.39, 0.15, 0.58)), Vector((0.86, 0.38, 0.34))),
			(Vector((-0.38, -0.12, 0.54)), Vector((-0.89, -0.25, 0.38))),
			(Vector((0.08, 0.37, 0.50)), Vector((0.20, 0.91, 0.36))),
			(Vector((-0.08, -0.36, 0.62)), Vector((-0.18, -0.84, 0.51))),
			(Vector((0.0, 0.0, -0.40)), Vector((0.0, 0.0, -1.0))),
		]

	for v in bm.verts:
		p = v.co.copy()
		p.x *= aspect.x
		p.y *= aspect.y
		p.z *= aspect.z

		# Taper upward slightly so silhouette sits grounded like a cliff mass.
		h = max(0.0, min(1.0, (p.z + 0.5) / 1.35))
		taper = 1.08 - 0.28 * (h ** 1.3)
		p.x *= taper
		p.y *= taper

		if style == "coast" and h < 0.35:
			# Slight wave undercut near base, flared foot right at z = 0.
			p.x *= 0.92 + 0.14 * (1.0 - h / 0.35)
			p.y *= 0.92 + 0.14 * (1.0 - h / 0.35)

		n = _fbm(p * 2.1 + Vector((rng.uniform(-4, 4), rng.uniform(-4, 4), 0.0)), seed)
		ridge = 1.0 - abs(_fbm(p * 3.4, seed + 101, 3))
		strata = math.sin(p.z * strata_freq + n * 2.4) * strata_amp
		disp = n * 0.18 + (ridge - 0.5) * ridge_amp + strata
		radial = Vector((p.x, p.y, p.z * 0.6))
		if radial.length > 1e-4:
			p += radial.normalized() * disp
		v.co = p

	_slice_planes(bm, planes)
	bmesh.ops.triangulate(bm, faces=bm.faces)
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)

	# Decimate / dissolve very tiny triangles only if over target budget.
	_normalize_mesh(bm)
	_triplanar_box_uv(bm, uv_scale=1.15)

	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()

	for poly in mesh.polygons:
		poly.use_smooth = False

	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)

	# Keep triangles crisp within 1,600..2,800 tris (hard limit 5,200).
	target_tris = 2200
	cur_tris = len(mesh.polygons)
	if cur_tris > target_tris:
		mod = obj.modifiers.new(name="Decimate", type="DECIMATE")
		mod.ratio = target_tris / float(cur_tris)
		bpy.context.view_layer.objects.active = obj
		bpy.ops.object.modifier_apply(modifier=mod.name)

	# Re-normalize after decimation so min.y == 0 and across == 1.0 exactly.
	bm2 = bmesh.new()
	bm2.from_mesh(obj.data)
	bmesh.ops.triangulate(bm2, faces=bm2.faces)
	_normalize_mesh(bm2)
	_triplanar_box_uv(bm2, uv_scale=1.15)
	bm2.to_mesh(obj.data)
	bm2.free()
	obj.data.update()
	return obj


def _export_cliff(obj: bpy.types.Object, out_path: str) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.context.view_layer.objects.active = obj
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


def main() -> int:
	os.makedirs(OUT_DIR, exist_ok=True)
	specs = [
		("cliff_sharp", "sharp", 401),
		("cliff_quarry", "quarry", 503),
		("cliff_coast", "coast", 607),
	]
	for name, style, seed in specs:
		_clear_scene()
		obj = _build_cliff(name, style, seed)
		tris = len(obj.data.polygons)
		verts = [v.co for v in obj.data.vertices]
		xs = [v.x for v in verts]
		ys = [v.y for v in verts]
		zs = [v.z for v in verts]
		out_path = os.path.join(OUT_DIR, f"{name}.glb")
		_export_cliff(obj, out_path)
		size_kb = os.path.getsize(out_path) / 1024.0
		print(
			f"{name}: {tris} tris, {size_kb:.1f} KB | "
			f"Godot size=({max(xs)-min(xs):.3f}, {max(zs)-min(zs):.3f}, {max(ys)-min(ys):.3f}) "
			f"minY={min(zs):.4f}"
		)
	return 0


if __name__ == "__main__":
	sys.exit(main())
