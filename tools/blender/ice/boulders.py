"""Frostline's boulders: the cover rocks strewn on the valley floor, built in
Blender from code and exported for the game.

  tools/blender/run.sh tools/blender/ice/boulders.py -- --out /tmp/boulders [--export assets/props/ice] [--norender]

Each is a block of the same layered rock as the cliff band, broken off and
weathered: a cube rounded off, cut by a few fracture planes into facets,
banded by a couple of strata steps, lumped by noise. In the game's units
each fills the unit box (x, y and z -0.5 to 0.5, flat underneath), so the
map scales it to the cover rock's collision box and what you hide behind
is what you see. No material: the game wears them in the planet's ground,
so snow lies on their tops.
"""

import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Vector, noise

VARIANTS = 3
TRIS = 900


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


def build(variant: int) -> bpy.types.Object:
	rng = random.Random(5100 + variant * 71)
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=2.0)
	bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=14, use_grid_fill=True)
	seed = Vector((variant * 3.1, variant * 1.7, variant * 5.3))
	# Round the cube toward a pebble, then lump and band it.
	steps = [rng.uniform(-0.5, 0.5) for _ in range(2)]
	for v in bm.verts:
		p = v.co.copy()
		sphere = p.normalized() * 1.25
		p = p.lerp(sphere, 0.45)
		p *= 1.0 + 0.16 * noise.noise(p * 0.9 + seed) + 0.05 * noise.noise(p * 3.0 + seed)
		for s in steps:
			if p.z > s:
				p.x *= 0.94
				p.y *= 0.94
		v.co = p
	# Fracture planes: everything past each plane pushed back onto it.
	for _ in range(rng.randint(3, 5)):
		n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 0.9))).normalized()
		d = rng.uniform(0.7, 0.95)
		for v in bm.verts:
			over = v.co.dot(n) - d
			if over > 0.0:
				v.co -= n * over
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	mesh = bpy.data.meshes.new("boulder_%d" % variant)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(mesh.name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	bpy.context.view_layer.objects.active = obj
	obj.select_set(True)
	dec = obj.modifiers.new("thin", "DECIMATE")
	have = sum(len(p.vertices) - 2 for p in mesh.polygons)
	dec.ratio = min(1.0, TRIS / max(have, 1))
	bpy.ops.object.modifier_apply(modifier="thin")
	bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
	# Fit to the unit box, flat underneath.
	vs = obj.data.vertices
	lo = Vector((min(v.co.x for v in vs), min(v.co.y for v in vs), min(v.co.z for v in vs)))
	hi = Vector((max(v.co.x for v in vs), max(v.co.y for v in vs), max(v.co.z for v in vs)))
	for v in vs:
		v.co = Vector(((v.co.x - lo.x) / (hi.x - lo.x) - 0.5, (v.co.y - lo.y) / (hi.y - lo.y) - 0.5,
				(v.co.z - lo.z) / (hi.z - lo.z) - 0.5))
	obj.data.update()
	return obj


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
		o.location.x = (i - (len(objs) - 1) * 0.5) * 1.4
		o.scale = (1.0, 0.8, 0.7)
	mat = bpy.data.materials.new("rock")
	mat.diffuse_color = (0.5, 0.52, 0.55, 1.0)
	for o in objs:
		o.data.materials.append(mat)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	scene.collection.objects.link(cam)
	cam.location = (0.0, -5.0, 1.6)
	cam.rotation_euler = (math.radians(75), 0, 0)
	scene.camera = cam
	scene.render.engine = "BLENDER_WORKBENCH"
	scene.display.shading.light = "STUDIO"
	scene.display.shading.color_type = "MATERIAL"
	scene.display.shading.show_cavity = True
	scene.render.resolution_x = 1200
	scene.render.resolution_y = 600
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def main() -> None:
	a = args()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	objs = []
	for v in range(VARIANTS):
		o = build(v)
		print("boulder_%d: %d triangles" % (v, sum(len(p.vertices) - 2 for p in o.data.polygons)))
		if a.get("export"):
			export(o, os.path.join(a["export"], "boulder_%d.glb" % v))
		objs.append(o)
	if a.get("out") and not a.get("norender"):
		os.makedirs(a["out"], exist_ok=True)
		render(objs, os.path.join(a["out"], "boulders.png"))


main()
