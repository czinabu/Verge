"""Frostline's icefalls: frozen waterfalls hung down a cliff face, built in
Blender from code and exported for the game.

  tools/blender/run.sh tools/blender/ice/icefall.py -- --out /tmp/ice [--export assets/props/ice] [--norender]

Each variant is a curtain of ropes of ice fused into one sheet: a lip of
ice where the water ran over the top, ropes running down (most to the foot,
where they pooled and swelled, a few icicles that stopped short) and an
apron at the bottom. Made from metaballs (so the ropes melt into one
another the way ice does), turned to a mesh, its back cut flat against the
wall, lumped a little and thinned to a game's budget.

In the game's units each stands 1 m wide (x -0.5 to 0.5), 2 m tall (y 0 to
2) and up to about 0.45 m deep, its face toward -z and its flat back at
z 0; the map scales it to the slab it covers. No material: the game wears
it in its own ice (`Look.surface("ice")`).
"""

import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Vector

VARIANTS = 3
TRIS = 3000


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


def clear() -> None:
	bpy.ops.wm.read_factory_settings(use_empty=True)


def ball(mb, at, radius: float, stiff: float = 2.0, kind: str = "BALL", size=None) -> None:
	e = mb.elements.new(type=kind)
	e.co = at
	e.radius = radius
	e.stiffness = stiff
	if size is not None:
		e.size_x, e.size_y, e.size_z = size


def build(variant: int) -> bpy.types.Object:
	rng = random.Random(9100 + variant * 31)
	data = bpy.data.metaballs.new("icefall_%d" % variant)
	data.resolution = 0.022
	data.threshold = 0.6
	obj = bpy.data.objects.new("icefall_%d" % variant, data)
	bpy.context.scene.collection.objects.link(obj)
	# Blender is z up; the face looks along +y (the game's -z).
	# The lip: water that froze as it ran over the top.
	for k in range(9):
		x = -0.42 + k * 0.105 + rng.uniform(-0.02, 0.02)
		ball(data, (x, 0.07, 1.93 + rng.uniform(-0.04, 0.03)), rng.uniform(0.09, 0.13))
	# The ropes.
	ropes = rng.randint(8, 11)
	for r in range(ropes):
		x = -0.44 + 0.88 * (r + rng.uniform(0.2, 0.8)) / ropes
		short = rng.random() < 0.22
		bottom = rng.uniform(0.7, 1.3) if short else rng.uniform(0.0, 0.08)
		base_r = rng.uniform(0.045, 0.085) * (0.8 if short else 1.0)
		drift = rng.uniform(-0.05, 0.05)
		z = 1.95
		while z > bottom:
			t = (1.95 - z) / max(1.95 - bottom, 0.01)
			if short:
				rr = base_r * (1.0 - t ** 1.3) + 0.012
			else:
				# Thin through the fall, swelling where it reached the foot.
				rr = base_r * (0.9 + 0.25 * math.sin(z * 9.0 + r) * 0.4 + 1.6 * t ** 5)
			out = 0.05 + rr * 0.9 + 0.04 * math.sin(z * 2.3 + r * 1.7)
			ball(data, (x + drift * math.sin(t * math.pi), out, z), rr * 1.9)
			z -= rr * 0.9
	# The apron: what pooled at the foot.
	for k in range(7):
		x = -0.45 + k * 0.15 + rng.uniform(-0.04, 0.04)
		ball(data, (x, 0.16 + rng.uniform(0.0, 0.08), 0.06), rng.uniform(0.16, 0.22), kind="ELLIPSOID",
				size=(1.4, 1.0, 0.6))
	bpy.context.view_layer.objects.active = obj
	obj.select_set(True)
	bpy.context.view_layer.update()
	mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
	bpy.data.objects.remove(obj)
	solid = bpy.data.objects.new("icefall_%d" % variant, mesh)
	bpy.context.scene.collection.objects.link(solid)
	# Cut the back flat against the wall and the bottom flat on the ground.
	bm = bmesh.new()
	bm.from_mesh(mesh)
	geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
	bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0.0, 0), plane_no=(0, -1, 0), clear_outer=True)
	geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
	bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, 0.0), plane_no=(0, 0, -1), clear_outer=True)
	bm.to_mesh(mesh)
	bm.free()
	bpy.context.view_layer.objects.active = solid
	solid.select_set(True)
	# A little lumpiness, then thin to the budget.
	tex = bpy.data.textures.new("lumps_%d" % variant, type="CLOUDS")
	tex.noise_scale = 0.08
	disp = solid.modifiers.new("lumps", "DISPLACE")
	disp.texture = tex
	disp.strength = 0.012
	dec = solid.modifiers.new("thin", "DECIMATE")
	tris = sum(len(p.vertices) - 2 for p in mesh.polygons)
	dec.ratio = min(1.0, TRIS / max(tris, 1))
	bpy.ops.object.modifier_apply(modifier="lumps")
	bpy.ops.object.modifier_apply(modifier="thin")
	for p in solid.data.polygons:
		p.use_smooth = True
	# Fit it to 1 m wide, 2 m tall, standing on 0.
	lo = Vector((min(v.co.x for v in solid.data.vertices), min(v.co.y for v in solid.data.vertices), min(v.co.z for v in solid.data.vertices)))
	hi = Vector((max(v.co.x for v in solid.data.vertices), max(v.co.y for v in solid.data.vertices), max(v.co.z for v in solid.data.vertices)))
	sx = 1.0 / (hi.x - lo.x)
	sz = 2.0 / (hi.z - lo.z)
	for v in solid.data.vertices:
		v.co = Vector(((v.co.x - (lo.x + hi.x) * 0.5) * sx, v.co.y * sx, (v.co.z - lo.z) * sz))
	solid.data.update()
	return solid


def export(obj, path: str) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.context.view_layer.objects.active = obj
	os.makedirs(os.path.dirname(path), exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
			export_yup=True, export_normals=True, export_texcoords=False, export_materials="NONE")


def render(objs: list, path: str) -> None:
	scene = bpy.context.scene
	for i, o in enumerate(objs):
		o.location.x = (i - (len(objs) - 1) * 0.5) * 1.3
	mat = bpy.data.materials.new("ice")
	mat.diffuse_color = (0.62, 0.76, 0.86, 1.0)
	for o in objs:
		o.data.materials.append(mat)
	cam_data = bpy.data.cameras.new("cam")
	cam = bpy.data.objects.new("cam", cam_data)
	scene.collection.objects.link(cam)
	cam.location = (1.2, 5.5, 1.4)
	cam.rotation_euler = (math.radians(88), 0, math.radians(168))
	cam_data.lens = 35
	scene.camera = cam
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(150))
	scene.collection.objects.link(sun)
	scene.render.engine = "BLENDER_WORKBENCH"
	scene.display.shading.light = "STUDIO"
	scene.display.shading.color_type = "MATERIAL"
	scene.display.shading.show_cavity = True
	scene.render.resolution_x = 1600
	scene.render.resolution_y = 900
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def main() -> None:
	a = args()
	clear()
	objs = []
	for v in range(VARIANTS):
		o = build(v)
		tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
		print("icefall_%d: %d triangles" % (v, tris))
		if a.get("export"):
			export(o, os.path.join(a["export"], "icefall_%d.glb" % v))
		objs.append(o)
	if a.get("out") and not a.get("norender"):
		os.makedirs(a["out"], exist_ok=True)
		render(objs, os.path.join(a["out"], "icefalls.png"))


main()
