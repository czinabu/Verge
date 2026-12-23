"""Frostline's heater huts: a stocky riveted bunker in the basalt, built in
Blender from code. Three of them (`HUTS`): the landmark, its lamp held out
over the shelf's edge, the plain hut and the strongpoints' taller one.

  tools/blender/run.sh tools/blender/ice/heater_hut.py -- --out /tmp/hut [--only heater_hut_post] [--export assets/props/ice] [--norender]

It dresses the solid boxes `map.gd` builds (`_add_hut`: walls 6.4 by 5.2 m,
3.4 or 4.2 m tall, 0.3 m thick, a roof slab and the heater), so nothing here stands
more than a hand's breadth past them, and the way in stays clear. In the
game's units: y up, the open front toward +z, the floor at y 0. The lamp
arm's mast, boom and lamp are solid in the map too: keep them in step with
map.gd's HUT_ARM. Surfaces, named for `Look.building_model`: "steel" the
plate, "rust" the inside and the brackets, "stripe" hazard yellow, "dark"
pipes, seams and grilles, "snow", "glow" the lamp and the heater's bars.
"""

import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

COLORS = {"steel": (0.2, 0.26, 0.35), "rust": (0.42, 0.29, 0.23), "stripe": (0.85, 0.63, 0.1), "dark": (0.08, 0.09, 0.1),
		"snow": (0.85, 0.88, 0.93), "glow": (1.0, 0.5, 0.15)}
W, D = 3.2, 2.6
# File -> the walls' height (map.gd's `_add_hut`) and whether it is the
# landmark, with the lamp arm.
HUTS = {"heater_hut": (3.4, True), "heater_hut_plain": (3.4, False), "heater_hut_post": (4.2, False)}
# The arm: its mast's middle (x, z), the boom's height, and how far it reaches.
MAST = (2.75, 1.2)
BOOM_Y = 6.6
REACH = 11.4
LAMP_Y = 5.2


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


# The game's (x, y, z) in Blender's axes.
SPACE = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
parts = {}


def add(kind: str, bm: bmesh.types.BMesh, at, turn=None) -> None:
	m = (turn or Matrix.Identity(3)).to_4x4()
	m.translation = Vector(at)
	bm.transform(SPACE.to_4x4() @ m)
	mesh = bpy.data.meshes.new("part")
	bm.to_mesh(mesh)
	bm.free()
	parts[kind].from_mesh(mesh)
	bpy.data.meshes.remove(mesh)


def box(kind: str, size: tuple, at: tuple, turn: Matrix = None, bevel: float = 0.02) -> None:
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0)
	bmesh.ops.scale(bm, vec=size, verts=bm.verts)
	if bevel > 0.0:
		bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.3), segments=1, affect="EDGES")
	add(kind, bm, at, turn)


def rod(kind: str, a, b, radius: float, sides=8) -> None:
	a, b = Vector(a), Vector(b)
	bm = bmesh.new()
	bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius, radius2=radius, depth=(b - a).length)
	add(kind, bm, (a + b) * 0.5, (b - a).to_track_quat("Z", "Y").to_matrix())


def rivets(spots: list) -> None:
	for at, out in spots:
		bm = bmesh.new()
		bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.045, radius2=0.03, depth=0.03)
		add("rust", bm, Vector(at) + Vector(out) * 0.012, Vector(out).to_track_quat("Z", "Y").to_matrix())


def stripes(x: float, y0: float, y1: float, z: float, width: float) -> None:
	"""Hazard bands up a post's front."""
	y = y0
	while y < y1:
		box("stripe", (width, 0.075, 0.012), (x, y, z), Matrix.Rotation(0.6, 3, "Z"), 0.0)
		y += 0.21


def heat_mark(side: float, y: float, z: float) -> None:
	"""The shelter's sign on a side wall: a roof over three rising waves."""
	x = side * (W + 0.135)
	for lean in (-1.0, 1.0):
		box("stripe", (0.02, 0.07, 0.62), (x, y + 0.42, z + lean * 0.24), Matrix.Rotation(lean * 0.62, 3, "X"), 0.0)
	for k in (-1.0, 0.0, 1.0):
		for step in range(4):
			box("stripe", (0.02, 0.17, 0.05), (x, y - 0.3 + step * 0.14, z + k * 0.2),
					Matrix.Rotation(0.5 if step % 2 else -0.5, 3, "X"), 0.0)
	box("stripe", (0.02, 0.06, 0.8), (x, y - 0.5, z), None, 0.0)


def build(H: float, landmark: bool) -> None:
	# How much taller than the landmark: what is spaced up a wall spreads.
	tall = H / 3.4
	# The solid it stands on: walls and roof with no gap to see out of.
	for side in (-1.0, 1.0):
		box("rust", (0.26, H, 5.2), (side * (W - 0.1), H * 0.5, 0), None, 0.0)
	box("rust", (6.3, H, 0.26), (0, H * 0.5, -D), None, 0.0)
	box("rust", (6.7, 0.28, 5.7), (0, H + 0.15, 0), None, 0.0)
	# Outside: thick plates with a seam between, a rib over each seam.
	for side in (-1.0, 1.0):
		out = side * (W + 0.07)
		for k in range(3):
			z = -1.75 + k * 1.72
			box("steel", (0.12, H - 0.5, 1.6), (out, H * 0.5 + 0.1, z))
			box("rust", (0.17, 0.35, 1.66), (out, 0.17, z))
		for z in (-2.62, -0.89, 0.83, 2.5):
			box("steel", (0.24, H + 0.05, 0.2), (side * (W + 0.1), H * 0.5, z))
			rivets([((side * (W + 0.22), y, z), (side, 0, 0)) for y in (0.5 * tall, 1.1 * tall, 1.7 * tall, 2.3 * tall, 2.9 * tall)])
		# Pipes along the wall and up over the roof.
		rod("dark", (side * (W + 0.24), H - 0.65, -2.5), (side * (W + 0.24), H - 0.65, 2.2), 0.07)
	box("steel", (6.5, H, 0.12), (0, H * 0.5, -D - 0.2))
	# The roof: a heavy fascia all round, plates and a hatch, under snow.
	for z, long in ((2.95, 7.1), (-2.95, 7.1)):
		box("steel", (long, 0.52, 0.16), (0, H + 0.12, z), None, 0.04)
	for side in (-1.0, 1.0):
		box("steel", (0.16, 0.52, 5.8), (side * 3.47, H + 0.12, 0), None, 0.04)
	rivets([((-3.2 + k * 0.64, H + 0.12, 3.03), (0, 0, 1)) for k in range(11)])
	box("stripe", (6.9, 0.045, 0.02), (0, H - 0.09, 3.035), None, 0.0)
	for k in range(4):
		box("steel", (1.6, 0.1, 5.4), (-2.5 + k * 1.67, H + 0.34, 0))
	# Snow lying in uneven slabs, hanging a little over the edge.
	for x, z, sx, sz, h in ((-1.5, -1.1, 3.8, 3.4, 0.26), (1.7, -1.6, 3.3, 2.4, 0.2), (-2.0, 1.5, 2.7, 2.6, 0.15), (0.9, 1.7, 2.2, 1.9, 0.12)):
		box("snow", (sx, h, sz), (x, H + 0.38 + h * 0.5, z), None, h * 0.45)
	# The open front: posts either side, brackets under the fascia, a sill.
	for side in (-1.0, 1.0):
		box("steel", (0.5, H, 0.34), (side * 3.02, H * 0.5, 2.62), None, 0.03)
		stripes(side * 3.02, 0.6, 1.7, 2.797, 0.3)
		rivets([((side * 3.02 + dx, y, 2.79), (0, 0, 1)) for y in (0.3, H - 0.45) for dx in (-0.17, 0.17)])
		box("rust", (0.14, 0.8, 0.14), (side * 2.6, H - 0.35, 2.55), Matrix.Rotation(side * 0.8, 3, "Z"))
	box("rust", (6.0, 0.06, 5.0), (0, 0.03, 0))
	for k in range(9):
		box("stripe", (0.34, 0.02, 0.14), (-2.56 + k * 0.64, 0.065, 2.42), Matrix.Rotation(0.5, 3, "Y"), 0.0)
	for k in range(1, 4):
		box("dark", (0.03, 0.012, 5.0), (-3.0 + k * 1.5, 0.063, 0), None, 0.0)
	# Inside: rusted panels between ribs, beams under the roof, pipes.
	for side in (-1.0, 1.0):
		for k in range(3):
			box("rust", (0.05, 1.35 * tall, 1.5), (side * 2.94, 0.85 * tall, -1.65 + k * 1.62))
			box("rust", (0.05, 1.35 * tall, 1.5), (side * 2.94, 2.4 * tall, -1.65 + k * 1.62))
		for z in (-0.84, 0.78):
			box("steel", (0.12, H, 0.12), (side * 2.9, H * 0.5, z))
	for k in range(4):
		for y in (0.85, 2.4):
			box("rust", (1.38, 1.35 * tall, 0.05), (-2.16 + k * 1.44, y * tall, -2.42))
	for z in (-1.6, 0.0, 1.6):
		box("steel", (5.8, 0.22, 0.16), (0, H - 0.12, z))
	for x in (-1.5, 1.5):
		box("steel", (0.14, 0.16, 5.0), (x, H - 0.09, 0))
	for y in (H - 0.45, H - 0.65):
		rod("dark", (-2.7, y, -2.3), (2.6, y, -2.3), 0.05)
	rod("dark", (2.6, 0.0, -2.3), (2.6, H - 0.45, -2.3), 0.07)
	rod("dark", (-1.2, 0.3, -2.3), (-1.2, H - 0.65, -2.3), 0.05)
	# The heater: a cased block with lit bars.
	box("steel", (1.5, 0.12, 1.0), (0, 1.43, -1.9))
	for side in (-1.0, 1.0):
		box("rust", (0.14, 1.42, 1.0), (side * 0.69, 0.71, -1.9))
	box("dark", (1.26, 1.3, 0.02), (0, 0.71, -1.44), None, 0.0)
	for k in range(5):
		box("glow", (1.08, 0.09, 0.05), (0, 0.27 + k * 0.22, -1.42), None, 0.0)
	# A vent stack at the back.
	rod("dark", (-2.1, H, -1.9), (-2.1, H + 1.5, -1.9), 0.2, 12)
	rod("rust", (-2.1, H + 1.5, -1.9), (-2.1, H + 1.62, -1.9), 0.3, 12)
	if landmark:
		lamp_arm(H)
		return
	# No arm: a lamp on the fascia over the way in, the shelter's sign on
	# both sides, and ribs on the back, which a post in the open shows.
	box("dark", (0.9, 0.2, 0.08), (0, H + 0.14, 3.06))
	box("glow", (0.72, 0.1, 0.05), (0, H + 0.12, 3.11), None, 0.0)
	for side in (-1.0, 1.0):
		heat_mark(side, H * 0.5 + 0.1, -0.03)
	for x in (-3.1, -1.05, 1.05, 3.1):
		box("steel", (0.2, H + 0.05, 0.14), (x, H * 0.5, -D - 0.28))


def lamp_arm(H: float) -> None:
	# The lamp arm: a mast bolted to the roof, a lattice boom over the edge.
	mx, mz = MAST
	box("steel", (0.7, 0.16, 0.7), (mx, H + 0.44, mz))
	box("steel", (0.3, BOOM_Y - H + 0.9, 0.3), (mx, (BOOM_Y + H + 0.9) * 0.5, mz))
	for dy in (-0.16, 0.16):
		box("steel", (0.12, 0.1, REACH - mz + 1.2), (mx, BOOM_Y + dy, (REACH + mz - 1.2) * 0.5))
	z, up = mz + 0.2, True
	while z < REACH - 0.6:
		rod("rust", (mx, BOOM_Y + (-0.14 if up else 0.14), z), (mx, BOOM_Y + (0.14 if up else -0.14), z + 0.6), 0.03, 6)
		z += 0.6
		up = not up
	box("rust", (0.5, 0.55, 0.7), (mx, BOOM_Y, mz - 1.4))
	rod("dark", (mx, BOOM_Y + 0.85, mz), (mx, BOOM_Y + 0.18, REACH - 1.6), 0.025, 6)
	rod("dark", (mx, BOOM_Y + 0.85, mz), (mx, BOOM_Y + 0.2, mz - 1.5), 0.025, 6)
	box("stripe", (0.13, 0.44, 0.5), (mx, BOOM_Y, REACH - 0.45))
	# The caged lamp hung from its end, big enough to find from the far bank.
	rod("dark", (mx, BOOM_Y - 0.15, REACH - 0.4), (mx, LAMP_Y + 0.8, REACH - 0.4), 0.035, 6)
	at = Vector((mx, LAMP_Y, REACH - 0.4))
	upright = Matrix.Rotation(math.radians(-90), 3, "X")
	for kind, r0, r1, deep, dy in (("rust", 0.72, 0.25, 0.3, 0.72), ("glow", 0.46, 0.46, 1.14, 0.0), ("rust", 0.62, 0.62, 0.12, -0.62)):
		bm = bmesh.new()
		bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=r0, radius2=r1, depth=deep)
		add(kind, bm, at + Vector((0, dy, 0)), upright)
	for k in range(8):
		a = math.tau * k / 8
		x, zz = at.x + 0.58 * math.cos(a), at.z + 0.58 * math.sin(a)
		rod("dark", (x, at.y - 0.6, zz), (x, at.y + 0.62, zz), 0.03, 5)


def make(name: str, a: dict) -> None:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	for kind in COLORS:
		parts[kind] = bmesh.new()
	build(*HUTS[name])
	joined = bmesh.new()
	mesh = bpy.data.meshes.new(name)
	for index, (kind, color) in enumerate(COLORS.items()):
		mat = bpy.data.materials.new(kind)
		mat.diffuse_color = (*color, 1.0)
		mesh.materials.append(mat)
		for f in parts[kind].faces:
			f.material_index = index
			f.smooth = False
		piece = bpy.data.meshes.new(kind)
		parts[kind].to_mesh(piece)
		joined.from_mesh(piece)
	joined.to_mesh(mesh)
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	print("%s: %d triangles" % (name, sum(len(p.vertices) - 2 for p in mesh.polygons)))
	if a.get("export"):
		obj.select_set(True)
		bpy.context.view_layer.objects.active = obj
		bpy.ops.export_scene.gltf(filepath=os.path.join(a["export"], name + ".glb"), use_selection=True, export_format="GLB",
				export_yup=True, export_normals=True, export_texcoords=False, export_materials="EXPORT")
	if a.get("out") and not a.get("norender"):
		os.makedirs(a["out"], exist_ok=True)
		scene = bpy.context.scene
		cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
		scene.collection.objects.link(cam)
		cam.location = (-9.0, -15.0, 5.0)
		cam.rotation_euler = (Vector((0.5, -2.5, 2.8)) - cam.location).to_track_quat("-Z", "Y").to_euler()
		cam.data.lens = 28
		scene.camera = cam
		scene.render.engine = "BLENDER_WORKBENCH"
		scene.display.shading.light = "STUDIO"
		scene.display.shading.color_type = "MATERIAL"
		scene.display.shading.show_cavity = True
		scene.render.resolution_x = 1280
		scene.render.resolution_y = 800
		scene.render.filepath = os.path.join(a["out"], name + ".png")
		bpy.ops.render.render(write_still=True)


def main() -> None:
	a = args()
	for name in a["only"].split(",") if a.get("only") else HUTS:
		make(name, a)


main()
