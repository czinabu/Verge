"""Frostline's cliff band: the rock walls along the valley's sides, built in
Blender from code and exported for the game.

  tools/blender/run.sh tools/blender/ice/cliff_band.py -- --out /tmp/cliff [--export assets/props/ice] [--norender]

Each piece is a stretch of cliff face, set one after another along a wall
so the wall reads as one continuous cliff: layers of rock (strata) of
uneven thickness, each standing a little proud of or set back from the
next, so their tops are ledges for snow to lie on; a few deep vertical
cracks, broad buttresses, and the whole face leaning back as it climbs. At
the top the face rolls over into a flat cap that runs back under the
ground above, so the cliff's lip meets the shelf or the rim with no seam.
The pieces of a kind are cut in order from one long wall whose noise wraps
round (`STEP` m each), so laid in order each meets the next, and the last
the first, with its layers lined up and no seam.

In the game's units (y up): a piece is `STEP` m along the wall (x, plus
`OVERLAP` at each end), from
`SINK` m under its foot up to its height (y), its face toward -z at z 0
at the foot, the cap running back to +z. "low" pieces stand from the
valley floor to the shelf, "high" ones from the shelf to the rim. No
material: the game wears them in the planet's own ground, so snow lies on
their ledges just as it lies on the slopes around them.
"""

import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Vector, noise

# Each piece is this long along the wall; the pieces of a kind are cut in
# order from one wall `count` pieces long whose noise wraps round, so the
# last meets the first and each meets the next with its layers lined up.
STEP = 13.0
# How far each piece runs past its share at either end, to close the crack
# where the wall bends between two.
OVERLAP = 0.25
SINK = 3.0
KINDS = {
	# name: (pieces, height above the foot, cap depth, triangles a piece)
	"low": (6, 14.6, 8.0, 4400),
	"high": (4, 27.0, 10.0, 5600),
}
# How far the face leans back for every metre it climbs.
LEAN = 0.12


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


def smooth(a: float, b: float, x: float) -> float:
	t = min(max((x - a) / (b - a), 0.0), 1.0)
	return t * t * (3.0 - 2.0 * t)


class Face:
	"""How far out the face stands (Blender y, toward the valley) at (x, z),
	for x anywhere along a wall `length` metres long that wraps round."""

	def __init__(self, rng: random.Random, height: float, seed: float, length: float):
		self.seed = seed
		self.length = length
		self.radius = length / (2.0 * math.pi)
		self.layers = []
		z = -SINK
		while z < height + 2.0:
			thick = rng.choice([rng.uniform(0.5, 1.0), rng.uniform(1.4, 3.0), rng.uniform(2.5, 4.5)])
			self.layers.append((z, z + thick, rng.uniform(-0.8, 0.6), rng.uniform(0.1, 0.7)))
			z += thick
		per = int(length / 6.0)
		self.cracks = [(rng.uniform(0.0, length), rng.uniform(0.25, 0.6), rng.uniform(0.6, 1.4)) for _ in range(per)]
		self.height = height

	def n(self, x: float, salt: float, z: float, fx: float, fz: float) -> float:
		"""Noise at frequency fx along the wall (wrapping) and fz up it."""
		a = 2.0 * math.pi * x / self.length
		r = self.radius * fx
		return noise.noise(Vector((r * math.cos(a), r * math.sin(a) + salt * 31.7 + self.seed * 17.3, z * fz)))

	def stand(self, k: int, x: float) -> float:
		return self.layers[k][2] + 0.9 * self.n(x, 30.0 + k * 3.7, 0.0, 0.09, 0.0)

	def depth(self, x: float, z: float) -> float:
		zz = z + 2.0 * self.n(x, 5.0, 0.0, 0.025, 0.0) + 1.2 * self.n(x, 3.0, z, 0.07, 0.05) + 0.3 * self.n(x, 4.0, z, 0.3, 0.2)
		out = 0.0
		for k, (lo, hi, off, slope) in enumerate(self.layers):
			if zz < hi or k == len(self.layers) - 1:
				u = (zz - lo) / (hi - lo)
				# Each layer slopes back up its height and comes and goes
				# along the wall; its edges round off.
				out = self.stand(k, x) - slope * u
				if k > 0 and zz - lo < 0.22:
					edge = self.stand(k - 1, x) - self.layers[k - 1][3]
					out = edge + (out - edge) * smooth(0.0, 0.22, zz - lo)
				break
		# Broad buttresses and hollows along the wall.
		out += 1.4 * self.n(x, 7.0, z, 0.09, 0.03) + 0.5 * self.n(x, 8.0, z, 0.3, 0.12)
		# Deep cracks running down the face.
		for at, width, deep in self.cracks:
			wander = at + 2.2 * self.n(at, 11.0, z, 0.0, 0.05) + 0.4 * self.n(at, 12.0, z, 0.0, 0.3)
			d = abs(x - wander) % self.length
			d = min(d, self.length - d)
			# Each crack opens and closes as it runs down.
			open_ = smooth(-0.3, 0.3, self.n(at, 14.0, z, 0.0, 0.12))
			out -= deep * open_ * (1.0 - smooth(0.0, width, d))
		# Rough grain.
		out += 0.12 * self.n(x, 13.0, z, 1.3, 1.3) + 0.05 * self.n(x, 17.0, z, 4.0, 4.0)
		# The whole face leans back as it climbs, and flares out at its foot
		# into a skirt of fallen rock, so the slope behind never shows below.
		out -= LEAN * max(z, 0.0)
		if z < 3.5:
			rise = smooth(0.0, 3.5, z)
			out = max(out, 1.4 - 3.0 * rise + 0.3 * self.n(x, 19.0, z, 0.4, 0.4))
		return out


def build(kind: str, piece: int, face: Face) -> bpy.types.Object:
	count, height, cap, tris = KINDS[kind]
	# This piece's stretch of the long wall, centred on 0.
	mid = (piece + 0.5) * STEP
	width = STEP + OVERLAP * 2.0
	cols = int(width / 0.25) + 1
	xs = [-width * 0.5 + width * i / (cols - 1) for i in range(cols)]
	rows = []
	z = -SINK
	while z < height:
		rows.append(z)
		z += 0.18
	rows.append(height)
	verts = []
	for z in rows:
		for x in xs:
			verts.append((x, face.depth(mid + x, z), z))
	# The cap: the lip rolls over and runs back under the ground above.
	steps = 7
	top = len(rows) - 1
	for j in range(1, steps + 1):
		f = j / steps
		for i, x in enumerate(xs):
			lip = verts[top * cols + i]
			# The lip dips here and there below the ground above it.
			drop = 1.3 * max(face.n(mid + x, 25.0, 0.0, 0.12, 0.0), 0.0)
			back = -cap * f ** 1.2
			bump = 0.25 * math.sin(math.pi * min(f * 2.0, 1.0)) - 0.5 * f + 0.2 * face.n(mid + x, 21.0, f * 3.0, 0.3, 1.0)
			verts.append((x, lip[1] + back, height + bump - drop * (1.0 - f * 0.5)))
	total = len(rows) + steps
	faces = []
	for r in range(total - 1):
		for i in range(cols - 1):
			a = r * cols + i
			faces.append((a, a + 1, a + cols + 1, a + cols))
	mesh = bpy.data.meshes.new("cliff_%s_%d" % (kind, piece))
	mesh.from_pydata(verts, [], faces)
	mesh.update()
	obj = bpy.data.objects.new(mesh.name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	bpy.context.view_layer.objects.active = obj
	obj.select_set(True)
	# Every face turned toward +y (the valley).
	bm = bmesh.new()
	bm.from_mesh(mesh)
	bm.faces.ensure_lookup_table()
	probe = bm.faces[len(bm.faces) // 3]
	probe.normal_update()
	if probe.normal.y < 0.0:
		for f in bm.faces:
			f.normal_flip()
	bm.to_mesh(mesh)
	bm.free()
	# Thinned everywhere but the two end columns, which must meet the next
	# piece's exactly.
	inner = obj.vertex_groups.new(name="inner")
	inner.add([i for i, v in enumerate(mesh.vertices) if abs(abs(v.co.x) - width * 0.5) > 0.01], 1.0, "REPLACE")
	dec = obj.modifiers.new("thin", "DECIMATE")
	dec.vertex_group = "inner"
	have = sum(len(p.vertices) - 2 for p in mesh.polygons)
	dec.ratio = min(1.0, tris / max(have, 1))
	bpy.ops.object.modifier_apply(modifier="thin")
	bpy.ops.object.shade_smooth_by_angle(angle=math.radians(48))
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
	x = 0.0
	for o in objs:
		o.location = (x, 0.0, 0.0)
		x += STEP
	mat = bpy.data.materials.new("rock")
	mat.diffuse_color = (0.5, 0.52, 0.55, 1.0)
	for o in objs:
		o.data.materials.append(mat)
	cam_data = bpy.data.cameras.new("cam")
	cam = bpy.data.objects.new("cam", cam_data)
	scene.collection.objects.link(cam)
	mid = x * 0.5 - STEP * 0.5
	cam.location = (mid - 18.0, 42.0, 12.0)
	cam.rotation_euler = (math.radians(82), 0, math.radians(200))
	cam_data.lens = 24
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
	bpy.ops.wm.read_factory_settings(use_empty=True)
	shown = []
	for kind, spec in KINDS.items():
		count, height = spec[0], spec[1]
		rng = random.Random(7300 + (0 if kind == "low" else 1000))
		face = Face(rng, height, 0.0 if kind == "low" else 0.5, count * STEP)
		for v in range(count):
			o = build(kind, v, face)
			print("cliff_%s_%d: %d triangles" % (kind, v, sum(len(p.vertices) - 2 for p in o.data.polygons)))
			if a.get("export"):
				export(o, os.path.join(a["export"], "cliff_%s_%d.glb" % (kind, v)))
			if kind == "low":
				shown.append(o)
			else:
				o.hide_render = True
	if a.get("out") and not a.get("norender"):
		os.makedirs(a["out"], exist_ok=True)
		# The last piece then the first again: they meet as well.
		render(shown + [shown[0].copy()], os.path.join(a["out"], "cliffs.png"))


main()
