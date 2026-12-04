"""The ability chips and the wrist port they sit in (`ChipView`).

	tools/blender/run.sh tools/blender/chips.py -- --export assets/gear/chips
	tools/blender/run.sh tools/blender/chips.py -- --render /tmp/chips

Each chip is a cartridge about 46 by 28 by 7 mm with its own symbol lit in
its window: Phase Step a forward chevron, Kinetic Barrier a hex cell in a
hex rim, Shock Pulse a dot in rings. The port is a sleeve worn on the
outside of the left forearm, behind the watch, with a lit lip round its
mouth. One mesh a piece, at its size in the game.

Axes (Godot's, after the glTF export): a chip lies face up (+Y), its gold
contacts toward -Z, the end that goes into the port; its origin at its
middle. The port's back sits on the arm at its origin, its face out along
+Y, its mouth open toward +Z; a chip seated in it sits at `SEAT` (Godot
axes, metres).

`chip_shell` is Kinetic Barrier's shell: a geodesic ball of hex cells (and
twelve pentagons), radius 1 m, each cell fanned from its middle. Its vertex
colour says where a point is in its cell (red 0 in the middle, 1 on the
cell's edge) and which cell it is (green and blue, the cell's middle as an
angle), which `chip_shell.gdshader` draws lines and breaks cells from. Its
UV says the same: U how far out in the cell, V a number for the cell.

Materials: "Gunmetal", "Dark" and "Gold" are drawn as they are; "Glow" (the
symbol) and "Trim" (the side strips, the port's lip) are white here and
recoloured and lit by the game in the chip's colour.
"""

import math
import os
import sys

import bpy  # noqa: I001
from mathutils import Vector

PALETTE = {
	"Gunmetal": ((0.11, 0.115, 0.125), 0.85, 0.32, 0.0),
	"Dark": ((0.02, 0.022, 0.025), 0.3, 0.45, 0.0),
	"Gold": ((0.9, 0.65, 0.25), 1.0, 0.25, 0.0),
	"Glow": ((1.0, 1.0, 1.0), 0.0, 0.3, 4.0),
	"Trim": ((1.0, 1.0, 1.0), 0.0, 0.3, 2.0),
}
CHIPS = ("chip_blink", "chip_barrier", "chip_pulse")
## Where a seated chip's middle sits in the port (Godot axes).
SEAT = (0.0, 0.0105, 0.004)


def material(name):
	m = bpy.data.materials.get(name)
	if m:
		return m
	base, metal, rough, emit = PALETTE[name]
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	p = m.node_tree.nodes["Principled BSDF"]
	p.inputs["Base Color"].default_value = (*base, 1)
	p.inputs["Metallic"].default_value = metal
	p.inputs["Roughness"].default_value = rough
	if emit > 0:
		p.inputs["Emission Color"].default_value = (*base, 1)
		p.inputs["Emission Strength"].default_value = emit
	return m


def _add(o, mat, bevel=0.0, segments=2):
	if bevel > 0:
		b = o.modifiers.new("bevel", "BEVEL")
		b.width = bevel
		b.segments = segments
		b.limit_method = "ANGLE"
	o.data.materials.append(material(mat))
	return o


def box(size, loc, mat, rot=(0, 0, 0), bevel=0.0):
	bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
	o = bpy.context.object
	o.scale = size
	bpy.ops.object.transform_apply(scale=True)
	return _add(o, mat, bevel)


def cyl(r, depth, loc, mat, verts=32):
	bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc)
	return _add(bpy.context.object, mat)


def ring(R, r, loc, mat, verts=6):
	bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, major_segments=verts * (1 if verts <= 8 else 1),
			minor_segments=4)
	return _add(bpy.context.object, mat)


def join(parts, name):
	"""One mesh, its modifiers applied, rotated so Blender's +X (built along) points along +Y (Godot -Z)."""
	for p in parts:
		p.select_set(True)
	bpy.context.view_layer.objects.active = parts[0]
	for p in parts:
		bpy.context.view_layer.objects.active = p
		for m in list(p.modifiers):
			bpy.ops.object.modifier_apply(modifier=m.name)
	bpy.ops.object.select_all(action="DESELECT")
	for p in parts:
		p.select_set(True)
	bpy.context.view_layer.objects.active = parts[0]
	bpy.ops.object.join()
	o = bpy.context.object
	o.name = name
	o.data.name = name
	o.rotation_euler = (0, 0, math.pi / 2)
	bpy.ops.object.transform_apply(rotation=True)
	return o


def chip(kind):
	"""Built along Blender +X (contacts at +X), face up +Z."""
	parts = [box((0.046, 0.028, 0.007), (0, 0, 0), "Gunmetal", bevel=0.0016)]
	parts.append(box((0.026, 0.018, 0.0015), (-0.003, 0, 0.0036), "Dark", bevel=0.0006))
	for y in (-0.0142, 0.0142):
		parts.append(box((0.030, 0.0008, 0.0016), (-0.002, y, 0.0005), "Trim"))
	for i in range(6):
		parts.append(box((0.005, 0.0022, 0.0006), (0.0205, -0.0085 + i * 0.0034, 0.0036), "Gold"))
	for i in range(3):
		parts.append(box((0.0012, 0.022, 0.0012), (-0.0195 + i * 0.0026, 0, 0.0038), "Dark"))
	z = 0.0046
	if kind == "chip_blink":
		for s in (-1, 1):
			parts.append(box((0.011, 0.0022, 0.0008), (-0.002, s * 0.0034, z), "Glow", rot=(0, 0, s * -0.75)))
		parts.append(box((0.007, 0.0016, 0.0008), (-0.0095, 0, z), "Glow"))
	elif kind == "chip_barrier":
		parts.append(cyl(0.0068, 0.0008, (-0.003, 0, z), "Glow", verts=6))
		parts.append(ring(0.0085, 0.0006, (-0.003, 0, z), "Trim", verts=6))
	else:
		parts.append(cyl(0.0024, 0.0008, (-0.003, 0, z), "Glow", verts=16))
		for R in (0.0048, 0.0072):
			parts.append(ring(R, 0.00045, (-0.003, 0, z), "Glow", verts=24))
	return join(parts, kind)


def port():
	"""A sleeve on the arm: back at z=0, the chip slides in from -X (Godot +Z) toward +X."""
	parts = [box((0.034, 0.036, 0.009), (0.006, 0, 0.0045), "Gunmetal", bevel=0.0015)]
	# The slot's floor and walls: the chip rests on the floor, half of it in the sleeve.
	parts.append(box((0.03, 0.03, 0.002), (0.008, 0, 0.0095), "Dark"))
	parts.append(box((0.03, 0.003, 0.012), (0.008, -0.0165, 0.012), "Gunmetal", bevel=0.0006))
	parts.append(box((0.03, 0.003, 0.012), (0.008, 0.0165, 0.012), "Gunmetal", bevel=0.0006))
	parts.append(box((0.022, 0.036, 0.0025), (0.012, 0, 0.0185), "Gunmetal", bevel=0.0006))
	# The lit lip round the mouth (at -X).
	for y in (-0.0165, 0.0165):
		parts.append(box((0.0016, 0.0032, 0.013), (-0.0075, y, 0.012), "Trim"))
	parts.append(box((0.0016, 0.036, 0.0016), (0.0005, 0, 0.0196), "Trim"))
	return join(parts, "chip_port")


def shell():
	"""The dual of a subdivided icosahedron: one fanned cell per vertex of it."""
	import bmesh
	bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=1.0)
	ico = bpy.context.object
	src = bmesh.new()
	src.from_mesh(ico.data)
	src.verts.ensure_lookup_table()
	centres = {f.index: f.calc_center_median().normalized() for f in src.faces}
	out = bmesh.new()
	colour = out.loops.layers.color.new("Col")
	uv = out.loops.layers.uv.new("UVMap")
	for v in src.verts:
		mid = v.co.normalized()
		faces = list(v.link_faces)
		# Order the faces round the vertex.
		ref = (centres[faces[0].index] - mid).normalized()
		side = mid.cross(ref)
		faces.sort(key=lambda f: math.atan2((centres[f.index] - mid).dot(side), (centres[f.index] - mid).dot(ref)))
		ring_pts = [centres[f.index] for f in faces]
		g = math.atan2(mid.y, mid.x) / (2 * math.pi) + 0.5
		b = math.acos(max(-1.0, min(1.0, mid.z))) / math.pi
		c = out.verts.new(mid)
		rim = [out.verts.new(p) for p in ring_pts]
		for i in range(len(rim)):
			f = out.faces.new((c, rim[i], rim[(i + 1) % len(rim)]))
			cell = (math.sin(g * 1271.3 + b * 3117.9) * 43758.5453) % 1.0
			for loop in f.loops:
				edge = 0.0 if loop.vert == c else 1.0
				loop[colour] = (edge, g, b, 1.0)
				loop[uv].uv = (edge, cell)
	out.normal_update()
	me = bpy.data.meshes.new("chip_shell")
	out.to_mesh(me)
	for poly in me.polygons:
		poly.use_smooth = True
	bpy.data.objects.remove(ico)
	o = bpy.data.objects.new("chip_shell", me)
	bpy.context.collection.objects.link(o)
	o.data.materials.append(material("Glow"))
	bpy.context.view_layer.objects.active = o
	return o


def build(name):
	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.object.delete()
	if name == "chip_shell":
		return shell()
	return port() if name == "chip_port" else chip(name)


def export(o, path):
	bpy.ops.object.select_all(action="DESELECT")
	o.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
			export_yup=True, export_materials="EXPORT", export_vertex_color="ACTIVE",
			export_all_vertex_colors=False)


def render(o, path):
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 24
	scene.render.resolution_x = scene.render.resolution_y = 480
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	scene.collection.objects.link(cam)
	cam.location = (0.07, -0.08, 0.08)
	cam.rotation_euler = (Vector((0, 0, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
	scene.camera = cam
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.data.energy = 4
	sun.rotation_euler = (0.6, 0.2, 0.5)
	scene.collection.objects.link(sun)
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--export") + 1] if "--export" in argv else None
	shots = argv[argv.index("--render") + 1] if "--render" in argv else None
	for name in CHIPS + ("chip_port", "chip_shell"):
		o = build(name)
		print(name, len(o.data.polygons), "faces")
		if out:
			os.makedirs(out, exist_ok=True)
			export(o, os.path.join(out, name + ".glb"))
		if shots:
			os.makedirs(shots, exist_ok=True)
			render(o, os.path.join(shots, name + ".png"))


main()
