"""Frostline's pressure ridges: low walls of broken ice slabs where the lake's
and the river's ice was pushed together and up, built in Blender from code and
exported for the game.

  tools/blender/run.sh tools/blender/ice/pressure_ridge.py -- --out /tmp/ridges [--export assets/props/ice] [--norender]

Each is built at a reference size (8 m long, 1.6 m across, about 0.6 m high)
as a low mound of crushed ice with slabs a hand thick broken off and stood on
edge along it, leaning either way, a few lying flat and chips between them,
everything cut off flat at the ice. In the game's units each fills the unit
box (x and z -0.5 to 0.5, y 0 to 1, flat underneath), x along the ridge, so
the map scales it to the ridge it lays. No material: the game wears them in
`Look.surface("ice")`, snow on their tops. View only (the map gives them no
collision), so they are kept under half a metre high when laid.
"""

import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector, noise

VARIANTS = 3
LENGTH = 8.0
ACROSS = 1.6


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


def slab(bm, rng: random.Random, at: Vector, size: Vector, tilt: float, yaw: float, roll: float) -> None:
	"""A broken slab: a box with its corners knocked about, turned and set at `at`."""
	geom = bmesh.ops.create_cube(bm, size=1.0)
	verts = geom["verts"]
	for v in verts:
		v.co = Vector((v.co.x * size.x, v.co.y * size.y, v.co.z * size.z))
		# Broken edges: each corner pulled in or out a little, more along the slab's face.
		v.co.x += rng.uniform(-0.12, 0.12) * size.x
		v.co.z += rng.uniform(-0.18, 0.1) * size.z
	turn = Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Rotation(roll, 4, "Y")
	bmesh.ops.transform(bm, matrix=Matrix.Translation(at) @ turn, verts=verts)


def build(variant: int) -> bpy.types.Object:
	rng = random.Random(6200 + variant * 37)
	bm = bmesh.new()
	# The mound: crushed ice heaped along the line, a flattened lumpy capsule.
	geom = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=6, radius=1.0)
	seed = Vector((variant * 2.3, variant * 4.1, 0.7))
	for v in geom["verts"]:
		p = v.co.copy()
		p.x *= LENGTH * 0.5
		p.y *= ACROSS * 0.42
		p.z *= 0.14
		p.z += 0.08 * noise.noise(Vector((p.x * 0.6, p.y, 0.0)) + seed)
		v.co = p
	# Slabs stood on edge along it, leaning one way or the other.
	x = -LENGTH * 0.5 + rng.uniform(0.2, 0.5)
	while x < LENGTH * 0.5 - 0.3:
		long = rng.uniform(0.5, 1.2)
		tall = rng.uniform(0.4, 0.85)
		thick = rng.uniform(0.09, 0.16)
		# Lower towards the ends of the ridge.
		end = 1.0 - (abs(x) / (LENGTH * 0.5)) ** 2
		lean = rng.choice((-1.0, 1.0)) * rng.uniform(0.15, 0.75)
		at = Vector((x, rng.uniform(-0.25, 0.25), tall * 0.5 * end * math.cos(lean) - 0.05))
		slab(bm, rng, at, Vector((long, thick, tall * (0.5 + 0.5 * end))), lean, rng.uniform(-0.4, 0.4), rng.uniform(-0.25, 0.25))
		if rng.random() < 0.45:
			# A second, smaller one against it.
			at2 = at + Vector((rng.uniform(-0.3, 0.3), -math.copysign(0.25, lean), -0.05))
			slab(bm, rng, at2, Vector((long * 0.6, thick, tall * 0.55)), -lean * 0.7, rng.uniform(-0.6, 0.6), 0.0)
		x += long * rng.uniform(0.35, 0.6)
	# Slabs lying flat at its foot and chips between, on both sides.
	for _ in range(8):
		side = rng.choice((-1.0, 1.0))
		at = Vector((rng.uniform(-LENGTH * 0.45, LENGTH * 0.45), side * rng.uniform(0.45, 0.75), 0.0))
		size = Vector((rng.uniform(0.25, 0.7), rng.uniform(0.2, 0.5), rng.uniform(0.06, 0.1)))
		slab(bm, rng, at, size, side * rng.uniform(0.05, 0.3), rng.uniform(0, math.pi), 0.0)
	# Everything under the ice cut away, flat.
	bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0), plane_no=(0, 0, 1),
			clear_inner=True)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	mesh = bpy.data.meshes.new("ridge_%d" % variant)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(mesh.name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	bpy.context.view_layer.objects.active = obj
	obj.select_set(True)
	bpy.ops.object.shade_smooth_by_angle(angle=math.radians(30))
	# Fit to the unit box: x along, z up from 0 (glTF's y).
	vs = obj.data.vertices
	lo = Vector((min(v.co.x for v in vs), min(v.co.y for v in vs), min(v.co.z for v in vs)))
	hi = Vector((max(v.co.x for v in vs), max(v.co.y for v in vs), max(v.co.z for v in vs)))
	print("ridge_%d: %.2f x %.2f x %.2f m at reference size" % (variant, hi.x - lo.x, hi.y - lo.y, hi.z - lo.z))
	for v in vs:
		v.co = Vector(((v.co.x - lo.x) / (hi.x - lo.x) - 0.5, (v.co.y - lo.y) / (hi.y - lo.y) - 0.5,
				(v.co.z - lo.z) / (hi.z - lo.z)))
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
		o.location = (0.0, (i - (len(objs) - 1) * 0.5) * 2.2, 0.0)
		o.scale = (LENGTH, ACROSS, 0.45)
	mat = bpy.data.materials.new("ice")
	mat.diffuse_color = (0.78, 0.86, 0.92, 1.0)
	for o in objs:
		o.data.materials.append(mat)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	scene.collection.objects.link(cam)
	cam.location = (0.0, -9.0, 3.2)
	cam.rotation_euler = (math.radians(72), 0, 0)
	scene.camera = cam
	scene.render.engine = "BLENDER_WORKBENCH"
	scene.display.shading.light = "STUDIO"
	scene.display.shading.color_type = "MATERIAL"
	scene.display.shading.show_cavity = True
	scene.render.resolution_x = 1400
	scene.render.resolution_y = 700
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def main() -> None:
	a = args()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	objs = []
	for v in range(VARIANTS):
		o = build(v)
		print("ridge_%d: %d triangles" % (v, sum(len(p.vertices) - 2 for p in o.data.polygons)))
		if a.get("export"):
			export(o, os.path.join(a["export"], "ridge_%d.glb" % v))
		objs.append(o)
	if a.get("out") and not a.get("norender"):
		os.makedirs(a["out"], exist_ok=True)
		render(objs, os.path.join(a["out"], "ridges.png"))


main()
