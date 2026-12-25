"""The solid pieces of the firing effects (`ShotFx`): muzzle-flash shapes,
spent casings and the rounds that fly (the Helion's rocket, the Arc Mortar's
charge, the Rail Lance's slug).

	tools/blender/run.sh tools/blender/fx/build_fx.py -- --export assets/weapons/verge/fx
	tools/blender/run.sh tools/blender/fx/build_fx.py -- --only casing_rifle,round_rocket --render /tmp/fx

Every piece is one mesh, built at its size in the game, pointing along
Godot's -Z (Blender +Y, which the glTF export turns into -Z), its origin
where the game places it: a flash at the bore, a casing and a round at
their middle. The flash shapes carry UVs the game's flash shader reads:
U runs from the bore (0) out to the tip of a petal or the rim of a disc
(1), V across a petal (0 to 1) or round a disc. Their material is a
placeholder: the game draws them with `shot_flash.gdshader`.
"""

import math
import os
import sys

import bpy  # noqa: I001 (bpy first: it puts bmesh on the path)
import bmesh
from mathutils import Matrix, Vector

## name: (base colour, metallic, roughness, emission strength)
PALETTE = {
	"Brass": ((0.72, 0.5, 0.2), 1.0, 0.3, 0.0),
	"Primer": ((0.55, 0.52, 0.5), 1.0, 0.35, 0.0),
	"Hull": ((0.42, 0.05, 0.04), 0.0, 0.55, 0.0),
	"Gunmetal": ((0.05, 0.055, 0.062), 0.85, 0.38, 0.0),
	"Shell": ((0.36, 0.33, 0.26), 0.05, 0.5, 0.0),
	"Cell": ((0.12, 0.13, 0.15), 0.8, 0.35, 0.0),
	"GlowCyan": ((0.35, 0.95, 1.0), 0.0, 0.3, 8.0),
	"GlowOrange": ((1.0, 0.45, 0.15), 0.0, 0.3, 8.0),
	"GlowViolet": ((0.7, 0.45, 1.0), 0.0, 0.3, 8.0),
	"Flash": ((1.0, 0.8, 0.5), 0.0, 1.0, 4.0),
}

PIECES = ("flash_star", "flash_cone", "flash_brake", "flash_ring", "casing_rifle", "casing_pistol",
		"casing_shell", "casing_cell", "round_rocket", "round_arc", "round_slug", "round_flak")


def material(name: str) -> bpy.types.Material:
	if name in bpy.data.materials:
		return bpy.data.materials[name]
	color, metal, rough, glow = PALETTE[name]
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	bsdf = mat.node_tree.nodes["Principled BSDF"]
	bsdf.inputs["Base Color"].default_value = (*color, 1)
	bsdf.inputs["Metallic"].default_value = metal
	bsdf.inputs["Roughness"].default_value = rough
	if glow > 0.0:
		bsdf.inputs["Emission Color"].default_value = (*color, 1)
		bsdf.inputs["Emission Strength"].default_value = glow
	mat.diffuse_color = (*color, 1)
	return mat


def clear() -> None:
	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o, do_unlink=True)
	for m in list(bpy.data.meshes):
		bpy.data.meshes.remove(m)


def to_object(name: str, bm: bmesh.types.BMesh, mats: list, smooth: bool = True) -> bpy.types.Object:
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	for m in mats:
		me.materials.append(material(m))
	for poly in me.polygons:
		poly.use_smooth = smooth
	obj = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(obj)
	return obj


# ------------------------------------------------------------- lathe parts

def lathe(bm: bmesh.types.BMesh, profile: list, sides: int, mat: int, cap0: bool = True, cap1: bool = True) -> None:
	"""Turns `profile` [(y, r), ...] about the Y axis (the piece's length)."""
	uv = bm.loops.layers.uv.verify()
	rings = []
	for y, r in profile:
		ring = []
		for i in range(sides):
			a = math.tau * i / sides
			ring.append(bm.verts.new((math.cos(a) * r, y, math.sin(a) * r)))
		rings.append(ring)
	total = len(profile) - 1
	for k in range(total):
		for i in range(sides):
			j = (i + 1) % sides
			f = bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
			f.material_index = mat
			for loop, (u, v) in zip(f.loops, ((i / sides, k / total), (j / sides, k / total),
					(j / sides, (k + 1) / total), (i / sides, (k + 1) / total))):
				loop[uv].uv = (u, v)
	if cap0 and profile[0][1] > 0.0:
		f = bm.faces.new(list(reversed(rings[0])))
		f.material_index = mat
	if cap1 and profile[-1][1] > 0.0:
		f = bm.faces.new(rings[-1])
		f.material_index = mat


def centre_on_length(bm: bmesh.types.BMesh) -> None:
	ys = [v.co.y for v in bm.verts]
	mid = (min(ys) + max(ys)) * 0.5
	for v in bm.verts:
		v.co.y -= mid


# ------------------------------------------------------------- flash parts

def petal(bm: bmesh.types.BMesh, uv, length: float, width: float, axis: Vector, roll: float, steps: int = 6,
		bulge: float = 0.35) -> None:
	"""A flat tapered petal from the bore along `axis`, turned `roll` about
	it. U runs out along it, V across."""
	axis = axis.normalized()
	side = axis.cross(Vector((0, 0, 1)))
	if side.length < 0.01:
		side = Vector((1, 0, 0))
	side.normalize()
	side = Matrix.Rotation(roll, 3, axis) @ side
	rows = []
	for s in range(steps + 1):
		t = s / steps
		# Widest a third of the way out, closing to a point.
		w = width * (0.35 + bulge * math.sin(math.pi * min(1.0, t * 1.5))) * (1.0 - t * 0.85)
		c = axis * (length * t)
		rows.append((bm.verts.new(c - side * w * 0.5), bm.verts.new(c + side * w * 0.5), t))
	for s in range(steps):
		a0, b0, t0 = rows[s]
		a1, b1, t1 = rows[s + 1]
		f = bm.faces.new((a0, b0, b1, a1))
		for loop, (u, v) in zip(f.loops, ((t0, 0.0), (t0, 1.0), (t1, 1.0), (t1, 0.0))):
			loop[uv].uv = (u, v)


def star_disc(bm: bmesh.types.BMesh, uv, radius: float, points: int, y: float = 0.0, inner: float = 0.38) -> None:
	"""A flat star facing along the bore: U from the centre (0) to the
	points (1), V round it."""
	centre = bm.verts.new((0, y, 0))
	rim = []
	count = points * 2
	for i in range(count):
		a = math.tau * i / count
		r = radius if i % 2 == 0 else radius * inner
		rim.append((bm.verts.new((math.cos(a) * r, y, math.sin(a) * r)), 1.0 if i % 2 == 0 else inner, i / count))
	for i in range(count):
		va, ua, wa = rim[i]
		vb, ub, wb = rim[(i + 1) % count]
		f = bm.faces.new((centre, va, vb))
		for loop, (u, v) in zip(f.loops, ((0.0, (wa + wb) * 0.5), (ua, wa), (ub, wb))):
			loop[uv].uv = (u, v)


def flash_star() -> bpy.types.Object:
	"""A rifle's flash: four petals forward round a star at the bore, a
	metre long at scale 1 (the game scales it per gun)."""
	bm = bmesh.new()
	uv = bm.loops.layers.uv.verify()
	for k in range(4):
		petal(bm, uv, 1.0, 0.42, Vector((0, 1, 0)), math.pi * k / 4.0)
	star_disc(bm, uv, 0.32, 5, 0.02)
	return to_object("flash_star", bm, ["Flash"], smooth=False)


def flash_cone() -> bpy.types.Object:
	"""A shotgun's or hand cannon's flash: a short wide burst, six petals
	splayed out from the bore round a broad star."""
	bm = bmesh.new()
	uv = bm.loops.layers.uv.verify()
	for k in range(6):
		a = math.tau * k / 6.0
		d = Vector((math.cos(a) * 0.42, 1.0, math.sin(a) * 0.42))
		petal(bm, uv, 0.8, 0.5, d, a + math.pi * 0.5, bulge=0.45)
	petal(bm, uv, 1.0, 0.55, Vector((0, 1, 0)), 0.0)
	petal(bm, uv, 1.0, 0.55, Vector((0, 1, 0)), math.pi * 0.5)
	star_disc(bm, uv, 0.45, 7, 0.02, 0.45)
	return to_object("flash_cone", bm, ["Flash"], smooth=False)


def flash_brake() -> bpy.types.Object:
	"""A muzzle brake's flash (the DMR): the gas thrown out sideways from
	the ports, with a short tongue forward."""
	bm = bmesh.new()
	uv = bm.loops.layers.uv.verify()
	for side in (-1, 1):
		for tilt in (-0.25, 0.25):
			d = Vector((side, 0.35, tilt))
			petal(bm, uv, 0.55, 0.4, d, math.pi * 0.5, bulge=0.5)
			petal(bm, uv, 0.55, 0.4, d, 0.0, bulge=0.5)
	petal(bm, uv, 0.6, 0.3, Vector((0, 1, 0)), 0.0)
	petal(bm, uv, 0.6, 0.3, Vector((0, 1, 0)), math.pi * 0.5)
	star_disc(bm, uv, 0.22, 4, 0.02)
	return to_object("flash_brake", bm, ["Flash"], smooth=False)


def flash_ring() -> bpy.types.Object:
	"""A flat ring facing along the bore, radius 1 at scale 1: the shock a
	rail slug throws off as it leaves, and an energy gun's flash. U across
	the band (0 inside, 1 out), V round it."""
	bm = bmesh.new()
	uv = bm.loops.layers.uv.verify()
	sides = 40
	inner, outer = [], []
	for i in range(sides):
		a = math.tau * i / sides
		inner.append(bm.verts.new((math.cos(a) * 0.72, 0.0, math.sin(a) * 0.72)))
		outer.append(bm.verts.new((math.cos(a), 0.0, math.sin(a))))
	for i in range(sides):
		j = (i + 1) % sides
		f = bm.faces.new((inner[i], inner[j], outer[j], outer[i]))
		for loop, (u, v) in zip(f.loops, ((0.0, i / sides), (0.0, (i + 1) / sides), (1.0, (i + 1) / sides), (1.0, i / sides))):
			loop[uv].uv = (u, v)
	return to_object("flash_ring", bm, ["Flash"], smooth=False)


# ------------------------------------------------------------------ casings

def casing_rifle() -> bpy.types.Object:
	"""A bottlenecked rifle case, 45 mm long: rim, body, shoulder, neck."""
	bm = bmesh.new()
	lathe(bm, [(0.0, 0.0042), (0.0012, 0.0048), (0.0014, 0.0040), (0.0028, 0.0040), (0.0034, 0.0048),
			(0.034, 0.0046), (0.037, 0.0031), (0.045, 0.0029)], 12, 0)
	# The primer, set into the head.
	lathe(bm, [(-0.0002, 0.0), (-0.0002, 0.0018)], 10, 1, cap0=False)
	centre_on_length(bm)
	return to_object("casing_rifle", bm, ["Brass", "Primer"])


def casing_pistol() -> bpy.types.Object:
	"""A straight pistol case, 19 mm long."""
	bm = bmesh.new()
	lathe(bm, [(0.0, 0.0045), (0.0012, 0.0049), (0.0014, 0.0042), (0.0025, 0.0042), (0.003, 0.0048),
			(0.019, 0.0046)], 12, 0)
	lathe(bm, [(-0.0002, 0.0), (-0.0002, 0.0019)], 10, 1, cap0=False)
	centre_on_length(bm)
	return to_object("casing_pistol", bm, ["Brass", "Primer"])


def casing_shell() -> bpy.types.Object:
	"""A spent shotgun shell, 70 mm: a brass head and a red hull, crimp open."""
	bm = bmesh.new()
	lathe(bm, [(0.0, 0.0115), (0.0015, 0.0115), (0.0016, 0.0105), (0.016, 0.0105)], 14, 0)
	lathe(bm, [(0.016, 0.0103), (0.066, 0.0103), (0.070, 0.0094)], 14, 1)
	lathe(bm, [(-0.0002, 0.0), (-0.0002, 0.0028)], 10, 0, cap0=False)
	centre_on_length(bm)
	return to_object("casing_shell", bm, ["Brass", "Hull"])


def casing_cell() -> bpy.types.Object:
	"""A Rail Lance's spent cell: a six-sided capacitor slug, 50 mm, still
	glowing round its middle."""
	bm = bmesh.new()
	lathe(bm, [(0.0, 0.006), (0.004, 0.009), (0.018, 0.009)], 6, 0)
	lathe(bm, [(0.018, 0.0094), (0.032, 0.0094)], 6, 1)
	lathe(bm, [(0.032, 0.009), (0.046, 0.009), (0.05, 0.006)], 6, 0)
	centre_on_length(bm)
	return to_object("casing_cell", bm, ["Cell", "GlowCyan"], smooth=False)


# ------------------------------------------------------------------- rounds

def round_rocket() -> bpy.types.Object:
	"""The Helion's plasma rocket, 0.55 m: an ogive nose, a lit band, the
	body, four fins and a nozzle, nose forward (+Y)."""
	bm = bmesh.new()
	lathe(bm, [(0.06, 0.03), (0.08, 0.045), (0.30, 0.045)], 16, 0)
	lathe(bm, [(0.30, 0.0465), (0.36, 0.0465)], 16, 1)
	lathe(bm, [(0.36, 0.045), (0.42, 0.042), (0.47, 0.034), (0.51, 0.022), (0.54, 0.009), (0.55, 0.0)], 16, 0, cap1=False)
	# The nozzle, a flared bell behind the body.
	lathe(bm, [(0.0, 0.032), (0.02, 0.024), (0.06, 0.03)], 12, 2, cap0=False, cap1=False)
	# Four fins.
	for k in range(4):
		a = math.tau * k / 4 + math.pi / 4
		d = Vector((math.cos(a), 0.0, math.sin(a)))
		t = Vector((-d.z, 0.0, d.x)) * 0.003
		root0, root1 = Vector((0, 0.07, 0)) + d * 0.044, Vector((0, 0.19, 0)) + d * 0.044
		tip0, tip1 = Vector((0, 0.05, 0)) + d * 0.1, Vector((0, 0.12, 0)) + d * 0.1
		vs = [bm.verts.new(p + s) for s in (t, -t) for p in (root0, root1, tip1, tip0)]
		bm.faces.new(vs[0:4])
		bm.faces.new(list(reversed(vs[4:8])))
		for i in range(4):
			j = (i + 1) % 4
			f = bm.faces.new((vs[i], vs[4 + i], vs[4 + j], vs[j]))
			f.material_index = 0
	centre_on_length(bm)
	return to_object("round_rocket", bm, ["Shell", "GlowOrange", "Gunmetal"], smooth=True)


def round_arc() -> bpy.types.Object:
	"""The Arc Mortar's charge: a glowing core in a cage of three rings,
	with stubby electrodes poking out."""
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.06)
	for f in bm.faces:
		f.material_index = 1
	for axis in ((1, 0, 0), (0, 1, 0), (0, 0, 1)):
		ring = bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=0.085, radius2=0.085, depth=0.014)
		inner = bmesh.ops.create_cone(bm, cap_ends=False, segments=20, radius1=0.075, radius2=0.075, depth=0.014)
		verts = ring["verts"] + inner["verts"]
		rot = Matrix.Rotation(math.pi / 2, 4, "X") if axis == (0, 1, 0) else (
				Matrix.Rotation(math.pi / 2, 4, "Y") if axis == (1, 0, 0) else Matrix.Identity(4))
		bmesh.ops.transform(bm, matrix=rot, verts=verts)
	for d in ((1, 1, 1), (-1, 1, -1), (1, -1, -1), (-1, -1, 1)):
		v = Vector(d).normalized()
		spike = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.012, radius2=0.004, depth=0.05)
		rot = v.to_track_quat("Z", "Y").to_matrix().to_4x4()
		bmesh.ops.transform(bm, matrix=Matrix.Translation(v * 0.085) @ rot, verts=spike["verts"])
	return to_object("round_arc", bm, ["Gunmetal", "GlowViolet"])


def round_flak() -> bpy.types.Object:
	"""The flak launcher's shell: a fat 40 mm round with a brass driving band,
	a dark fuse cap ringed with its sensor's lit eye, and a tracer in its base."""
	bm = bmesh.new()
	lathe(bm, [(0.0, 0.0), (0.0, 0.017), (0.004, 0.0195), (0.016, 0.0195)], 20, 0, cap0=False, cap1=False)
	lathe(bm, [(0.016, 0.0205), (0.024, 0.0205)], 20, 3, cap0=False, cap1=False)
	lathe(bm, [(0.024, 0.0195), (0.07, 0.0195), (0.076, 0.018)], 20, 1, cap0=False, cap1=False)
	lathe(bm, [(0.076, 0.0165), (0.081, 0.0162)], 20, 2, cap0=False, cap1=False)
	lathe(bm, [(0.081, 0.0165), (0.092, 0.0145), (0.103, 0.0095), (0.108, 0.0)], 20, 0, cap0=False, cap1=False)
	lathe(bm, [(-0.002, 0.0), (-0.002, 0.01), (0.0, 0.01)], 12, 2, cap0=False, cap1=False)
	centre_on_length(bm)
	return to_object("round_flak", bm, ["Gunmetal", "Shell", "GlowOrange", "Brass"], smooth=True)


def round_slug() -> bpy.types.Object:
	"""The Rail Lance's slug: a 12 cm finned dart, glowing at its tail."""
	bm = bmesh.new()
	lathe(bm, [(0.0, 0.004), (0.02, 0.007), (0.09, 0.007), (0.12, 0.0)], 8, 0)
	lathe(bm, [(-0.004, 0.0), (-0.004, 0.006), (0.0, 0.006)], 8, 1, cap0=False, cap1=False)
	centre_on_length(bm)
	return to_object("round_slug", bm, ["Gunmetal", "GlowCyan"])


BUILDERS = {name: globals()[name] for name in PIECES}


def export(obj: bpy.types.Object, path: str) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
			export_yup=True, export_materials="EXPORT")


def render(obj: bpy.types.Object, path: str) -> None:
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 16
	scene.render.resolution_x = 512
	scene.render.resolution_y = 512
	scene.render.film_transparent = False
	world = bpy.data.worlds.new("w") if scene.world is None else scene.world
	scene.world = world
	world.color = (0.12, 0.13, 0.15)
	size = max(obj.dimensions) or 0.1
	cam_data = bpy.data.cameras.new("cam")
	cam_data.type = "ORTHO"
	cam_data.ortho_scale = size * 1.5
	cam = bpy.data.objects.new("cam", cam_data)
	scene.collection.objects.link(cam)
	centre = sum((obj.matrix_world @ Vector(c) for c in obj.bound_box), Vector()) / 8.0
	cam.location = centre + Vector((size * 1.2, -size * 0.6, size * 0.9))
	cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
	scene.camera = cam
	sun_data = bpy.data.lights.new("sun", "SUN")
	sun_data.energy = 4.0
	sun = bpy.data.objects.new("sun", sun_data)
	sun.rotation_euler = (0.7, 0.2, 0.6)
	scene.collection.objects.link(sun)
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)
	for o in (cam, sun):
		bpy.data.objects.remove(o, do_unlink=True)


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	def arg(key: str, fallback: str = "") -> str:
		return argv[argv.index(key) + 1] if key in argv and argv.index(key) + 1 < len(argv) else fallback
	only = [n for n in arg("--only").split(",") if n] or list(PIECES)
	out = arg("--export")
	shots = arg("--render")
	for d in (out, shots):
		if d:
			os.makedirs(d, exist_ok=True)
	for name in only:
		clear()
		obj = BUILDERS[name]()
		print("%s: %d verts, %.3f x %.3f x %.3f m" % (name, len(obj.data.vertices), *obj.dimensions))
		if out:
			export(obj, os.path.join(out, name + ".glb"))
		if shots:
			render(obj, os.path.join(shots, name + ".png"))


main()
