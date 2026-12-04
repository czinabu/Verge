"""The artifacts' relics (`RelicView`): the one an outing carries rides on
the left hip and is raised in the left hand and opened to use it.

	tools/blender/run.sh tools/blender/relics.py -- --export assets/gear/relics
	tools/blender/run.sh tools/blender/relics.py -- --render /tmp/relics

Each relic is about 7 cm across, small enough for one hand:

* relic_rewind (Time Rewind): a brass pocket watch. Its lid flips open on
  a lit face whose hands run backwards.
* relic_cloak (Phase Cloak): a pale crystal in a cage of three slats that
  fold out from its foot.
* relic_overclock (Overclock Core): a reactor cell, its glowing core seen
  through vent slots; the cap lifts and turns and four fins swing out.
* relic_bloom (Static Bloom): a closed seed of four shells on a foot that
  open like a flower round a lit coil.

Axes (Godot's, after the glTF export): the relic stands up +Y from its
foot, its origin at its middle. The parts that move are nodes of their own,
named for how they move when it opens, which `RelicView` reads:
"hinge_<axis>_<degrees>_<tag>" turns about its own axis by that many degrees
(an "n" before them for negative), "slide_<axis>_<mm>_<tag>" moves along its
parent's axis that far, "spin_<axis>_<tag>" keeps turning while it is open.
Every other node stays put. A part fanned round the relic hangs from an
empty turned about Y, so its own X is its hinge.

Materials as `chips.py`: "Gunmetal", "Dark" and "Gold" are drawn as they are;
"Glow" and "Trim" are recoloured and lit by the game in the relic's colour.
"""

import math
import os
import sys

import bpy  # noqa: I001
from mathutils import Euler, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

PALETTE = {
	"Gunmetal": ((0.11, 0.115, 0.125), 0.85, 0.32, 0.0),
	"Dark": ((0.02, 0.022, 0.025), 0.3, 0.45, 0.0),
	"Gold": ((0.9, 0.65, 0.25), 1.0, 0.25, 0.0),
	"Brass": ((0.55, 0.4, 0.18), 1.0, 0.35, 0.0),
	"Glow": ((1.0, 1.0, 1.0), 0.0, 0.3, 4.0),
	"Trim": ((1.0, 1.0, 1.0), 0.0, 0.3, 2.0),
}
RELICS = ("relic_rewind", "relic_cloak", "relic_overclock", "relic_bloom")
## Each relic's colour, for the renders only (the game lights them itself).
COLOURS = {"relic_rewind": (1.0, 0.7, 0.25), "relic_cloak": (0.6, 0.85, 1.0),
		"relic_overclock": (0.3, 0.6, 1.0), "relic_bloom": (0.55, 1.0, 0.6)}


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


def _add(o, mat, bevel=0.0):
	if bevel > 0:
		b = o.modifiers.new("bevel", "BEVEL")
		b.width = bevel
		b.segments = 2
		b.limit_method = "ANGLE"
	o.data.materials.append(material(mat))
	return o


# Blender axes while building: Z up (Godot +Y), Y forward (Godot -Z).

def box(size, loc, mat, rot=(0, 0, 0), bevel=0.0):
	bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
	o = bpy.context.object
	o.scale = size
	bpy.ops.object.transform_apply(scale=True)
	return _add(o, mat, bevel)


def cyl(r, depth, loc, mat, verts=32, rot=(0, 0, 0), r2=None, bevel=0.0):
	if r2 is None:
		bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
	else:
		bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
	return _add(bpy.context.object, mat, bevel)


def torus(R, r, loc, mat, segs=32, rot=(0, 0, 0)):
	bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, rotation=rot,
			major_segments=segs, minor_segments=8)
	return _add(bpy.context.object, mat)


def sphere(r, loc, mat, segs=24):
	bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=segs, ring_count=segs // 2)
	o = bpy.context.object
	bpy.ops.object.shade_smooth()
	return _add(o, mat)


def join(parts, name, origin=(0, 0, 0)):
	"""One mesh of `parts`, its modifiers applied, its origin at `origin`."""
	for p in parts:
		bpy.context.view_layer.objects.active = p
		for m in list(p.modifiers):
			bpy.ops.object.modifier_apply(modifier=m.name)
	bpy.ops.object.select_all(action="DESELECT")
	for p in parts:
		p.select_set(True)
	bpy.context.view_layer.objects.active = parts[0]
	if len(parts) > 1:
		bpy.ops.object.join()
	o = bpy.context.object
	o.name = name
	o.data.name = name
	bpy.context.scene.cursor.location = origin
	bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
	bpy.context.scene.cursor.location = (0, 0, 0)
	return o


def empty(name, rot_z=0.0, loc=(0, 0, 0), parent=None):
	e = bpy.data.objects.new(name, None)
	bpy.context.collection.objects.link(e)
	e.location = loc
	e.rotation_euler = (0, 0, rot_z)
	if parent:
		e.parent = parent
	return e


def fan(root, part, count, tag):
	"""Hangs `count` copies of `part` (built at azimuth +Y, hinged on its own
	X) round the relic, each from an empty turned about Z."""
	out = []
	for i in range(count):
		a = 2 * math.pi * i / count
		pivot = empty("fan_%s_%d" % (tag, i), a, parent=root)
		if i == 0:
			p = part
		else:
			p = part.copy()
			p.data = part.data
			bpy.context.collection.objects.link(p)
		p.name = "%s_%d" % (part.name.rsplit("_", 1)[0], i)
		p.parent = pivot
		out.append(p)
	return out


def wedge_shell(r, z0, z_mid, half_angle, mat, thickness=0.002, name="shell"):
	"""A curved shell: the part of a sphere of radius `r` round `z_mid`
	within `half_angle` of azimuth +Y and above `z0`."""
	import bmesh
	bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=(0, 0, z_mid), segments=32, ring_count=16)
	o = bpy.context.object
	bm = bmesh.new()
	bm.from_mesh(o.data)
	gone = []
	for f in bm.faces:
		c = f.calc_center_median()
		az = math.atan2(c.x, c.y)
		if abs(az) > half_angle or c.z + z_mid < z0:
			gone.append(f)
	bmesh.ops.delete(bm, geom=gone, context="FACES")
	bm.to_mesh(o.data)
	bm.free()
	sol = o.modifiers.new("thick", "SOLIDIFY")
	sol.thickness = thickness
	bpy.ops.object.shade_smooth()
	o.name = name
	return _add(o, mat)


# --------------------------------------------------------------------------

def rewind(root):
	"""A pocket watch lying face up, its crown toward -Y (Godot +Z, the
	holder), its lid hinged at the far side so it opens away from them."""
	r = 0.032
	body = [cyl(r, 0.012, (0, 0, 0.0), "Brass", verts=48, bevel=0.002),
			torus(r, 0.0022, (0, 0, 0.006), "Gold", segs=48),
			cyl(r * 0.88, 0.002, (0, 0, 0.0055), "Dark", verts=48),
			torus(r * 0.8, 0.0009, (0, 0, 0.0066), "Glow", segs=48),
			cyl(0.006, 0.008, (0, -r - 0.003, 0), "Gold", verts=16, rot=(math.pi / 2, 0, 0)),
			torus(0.006, 0.0015, (0, -r - 0.0095, 0), "Gold", segs=16, rot=(0, math.pi / 2, 0))]
	for i in range(12):
		a = 2 * math.pi * i / 12
		long = 0.007 if i % 3 == 0 else 0.004
		body.append(box((0.0012, long, 0.0012), (math.sin(a) * r * 0.66, math.cos(a) * r * 0.66, 0.0074), "Trim",
				rot=(0, 0, -a)))
	b = join(body, "body")
	b.parent = root
	hands = [box((0.0016, 0.016, 0.0008), (0, 0.007, 0.0078), "Glow"),
			box((0.0012, 0.011, 0.0008), (0.004, -0.003, 0.0082), "Glow", rot=(0, 0, 2.2)),
			cyl(0.0022, 0.0016, (0, 0, 0.0078), "Gold", verts=12)]
	h = join(hands, "spin_y_hands")
	h.parent = root
	lid = [cyl(r, 0.004, (0, 0, 0.0085), "Brass", verts=48, r2=r * 0.92, bevel=0.0008),
			torus(r * 0.62, 0.0012, (0, 0, 0.0108), "Gold", segs=48),
			torus(r * 0.35, 0.0009, (0, 0, 0.0108), "Trim", segs=32)]
	for i in range(6):
		a = 2 * math.pi * i / 6
		lid.append(box((0.0009, 0.009, 0.0008), (math.sin(a) * r * 0.48, math.cos(a) * r * 0.48, 0.0108), "Gold",
				rot=(0, 0, -a)))
	lid.append(cyl(0.004, 0.006, (0, r + 0.001, 0.0075), "Gold", verts=12, rot=(0, math.pi / 2, 0)))
	lid_o = join(lid, "hinge_x_n115_lid", origin=(0, r + 0.001, 0.0075))
	lid_o.parent = root


def cloak(root):
	"""A pale crystal standing on a hex foot in three folding slats."""
	foot = [cyl(0.026, 0.01, (0, 0, -0.03), "Gunmetal", verts=6, bevel=0.0012),
			cyl(0.02, 0.004, (0, 0, -0.023), "Dark", verts=6),
			torus(0.024, 0.001, (0, 0, -0.0248), "Trim", segs=6)]
	f = join(foot, "body")
	f.parent = root
	crystal = [cyl(0.011, 0.04, (0, 0, -0.002), "Glow", verts=6),
			cyl(0.011, 0.012, (0, 0, 0.024), "Glow", verts=6, r2=0.0),
			cyl(0.011, 0.008, (0, 0, -0.026), "Glow", verts=6, r2=0.0, rot=(math.pi, 0, 0))]
	c = join(crystal, "spin_y_crystal")
	c.parent = root
	# One slat at +Y, its hinge at the foot's rim, folding out (negative).
	hinge = (0, 0.019, -0.024)
	slat = [box((0.018, 0.0025, 0.046), (0, 0.019, 0.0), "Gunmetal", bevel=0.0008),
			box((0.004, 0.0012, 0.044), (0, 0.0175, 0.002), "Trim"),
			box((0.02, 0.006, 0.004), (0, 0.016, 0.027), "Gunmetal", rot=(0.6, 0, 0)),
			cyl(0.0025, 0.022, hinge, "Gold", verts=12, rot=(0, math.pi / 2, 0))]
	s = join(slat, "hinge_x_n40_slat", origin=hinge)
	fan(root, s, 3, "slat")


def overclock(root):
	"""A reactor cell standing up: core seen through slots, a cap that
	lifts and turns, four fins that swing out."""
	shell = [cyl(0.019, 0.048, (0, 0, -0.004), "Gunmetal", verts=24, bevel=0.001),
			cyl(0.022, 0.008, (0, 0, -0.03), "Dark", verts=24, bevel=0.001),
			torus(0.0195, 0.0012, (0, 0, -0.025), "Trim", segs=24)]
	for i in range(6):
		a = 2 * math.pi * i / 6 + math.pi / 6
		shell.append(box((0.006, 0.006, 0.03), (math.sin(a) * 0.018, math.cos(a) * 0.018, -0.002), "Dark",
				rot=(0, 0, -a)))
	b = join(shell, "body")
	b.parent = root
	core = [cyl(0.0125, 0.04, (0, 0, 0), "Glow", verts=24)]
	for z in (-0.012, 0.0, 0.012):
		core.append(torus(0.0135, 0.0012, (0, 0, z), "Gunmetal", segs=24))
	c = join(core, "core")
	c.parent = root
	cap = [cyl(0.02, 0.008, (0, 0, 0.024), "Gunmetal", verts=24, bevel=0.0012),
			cyl(0.012, 0.004, (0, 0, 0.03), "Dark", verts=24),
			torus(0.009, 0.0012, (0, 0, 0.032), "Trim", segs=24)]
	for i in range(3):
		a = 2 * math.pi * i / 3
		cap.append(box((0.003, 0.014, 0.003), (math.sin(a) * 0.007, math.cos(a) * 0.007, 0.032), "Gold", rot=(0, 0, -a)))
	slide = empty("slide_y_10_cap", parent=root)
	cap_o = join(cap, "spin_y_cap")
	cap_o.parent = slide
	hinge = (0, 0.02, -0.026)
	fin = [box((0.012, 0.0025, 0.04), (0, 0.0215, -0.006), "Gunmetal", bevel=0.0006),
			box((0.0025, 0.001, 0.034), (0, 0.0232, -0.006), "Trim")]
	fin_o = join(fin, "hinge_x_n35_fin", origin=hinge)
	fan(root, fin_o, 4, "fin")


def bloom(root):
	"""A seed of four shells on a foot, opening like a flower round a coil."""
	foot = [cyl(0.02, 0.008, (0, 0, -0.03), "Gunmetal", verts=24, bevel=0.001),
			cyl(0.012, 0.01, (0, 0, -0.022), "Dark", verts=24),
			torus(0.017, 0.001, (0, 0, -0.0258), "Trim", segs=24)]
	f = join(foot, "body")
	f.parent = root
	coil = [cyl(0.0025, 0.03, (0, 0, -0.006), "Gold", verts=12)]
	for i in range(7):
		coil.append(torus(0.006 - i * 0.0003, 0.0011, (0, 0, -0.018 + i * 0.0036), "Gold", segs=16))
	coil.append(sphere(0.0065, (0, 0, 0.013), "Glow"))
	c = join(coil, "core")
	c.parent = root
	hinge = (0, 0.014, -0.022)
	petal = wedge_shell(0.03, -0.022, 0.004, math.pi / 4 - 0.02, "Gunmetal", name="petal")
	trim = wedge_shell(0.0305, 0.012, 0.004, 0.08, "Trim", thickness=0.001, name="petal_trim")
	p = join([petal, trim], "hinge_x_n70_petal", origin=hinge)
	fan(root, p, 4, "petal")


BUILDERS = {"relic_rewind": rewind, "relic_cloak": cloak, "relic_overclock": overclock, "relic_bloom": bloom}


def build(name):
	bpy.ops.object.select_all(action="SELECT")
	bpy.ops.object.delete()
	for block in (bpy.data.meshes, bpy.data.objects):
		for item in list(block):
			if item.users == 0:
				block.remove(item)
	root = empty(name)
	BUILDERS[name](root)
	return root


def parts_of(root):
	out = [root]
	for c in root.children_recursive:
		out.append(c)
	return out


def open_pose(root, amount):
	"""Poses the parts as `RelicView` opens them (for the renders)."""
	for o in parts_of(root):
		bits = o.name.split("_")
		if bits[0] == "hinge":
			deg = float(bits[2].replace("n", "-"))
			axis = {"x": 0, "y": 2, "z": 1}[bits[1]]
			rot = list(o.rotation_euler)
			rot[axis] = math.radians(deg) * amount * (-1 if bits[1] == "z" else 1)
			o.rotation_euler = Euler(rot)
		elif bits[0] == "slide":
			o.location = (0, 0, float(bits[2].replace("n", "-")) / 1000.0 * amount)
		elif bits[0] == "spin":
			o.rotation_euler = (0, 0, 0.9 * amount)


def export(root, path):
	bpy.ops.object.select_all(action="DESELECT")
	for o in parts_of(root):
		o.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
			export_yup=True, export_materials="EXPORT")


def render(root, path, colour):
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 32
	scene.render.resolution_x = 960
	scene.render.resolution_y = 480
	scene.render.film_transparent = False
	world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
	scene.world = world
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.055, 0.06, 1)
	for name in ("Glow", "Trim"):
		m = bpy.data.materials.get(name)
		if m:
			p = m.node_tree.nodes["Principled BSDF"]
			p.inputs["Base Color"].default_value = (*colour, 1)
			p.inputs["Emission Color"].default_value = (*colour, 1)
	# Closed on the left, open on the right.
	closed = root
	open_copy = []
	for o in parts_of(root):
		c = o.copy()
		if o.data:
			c.data = o.data
		bpy.context.collection.objects.link(c)
		open_copy.append((o, c))
	mapping = {o: c for o, c in open_copy}
	for o, c in open_copy:
		if o.parent in mapping:
			c.parent = mapping[o.parent]
		c.name = o.name
	open_root = mapping[root]
	closed.location = (-0.045, 0, 0)
	open_root.location = (0.045, 0, 0)
	open_pose(open_root, 1.0)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	scene.collection.objects.link(cam)
	cam.data.lens = 50
	cam.location = (0.0, -0.3, 0.17)
	cam.rotation_euler = (Vector((0, 0, 0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
	scene.camera = cam
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.data.energy = 3
	sun.rotation_euler = (0.7, 0.2, 0.6)
	scene.collection.objects.link(sun)
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def main():
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = argv[argv.index("--export") + 1] if "--export" in argv else None
	shots = argv[argv.index("--render") + 1] if "--render" in argv else None
	only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else RELICS
	for name in only:
		root = build(name)
		faces = sum(len(o.data.polygons) for o in parts_of(root) if o.type == "MESH")
		print(name, faces, "faces")
		if out:
			os.makedirs(out, exist_ok=True)
			export(root, os.path.join(out, name + ".glb"))
		if shots:
			os.makedirs(shots, exist_ok=True)
			render(root, os.path.join(shots, name + ".png"), COLOURS[name])


main()
