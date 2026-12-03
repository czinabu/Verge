"""The helmets modelled in Blender (the rest are built in code,
`core/visual/helmet_model.gd`): each is a set of named parts, every part one
material slot named for the helmet kit's material it takes in the game
("plate", "plate2", "metal", "rubber", "glow", "dim", "visor", "glass"), so
the game paints it in the worn frame's colours (`HelmetModel._from_model`).

	tools/blender/run.sh tools/blender/helmets.py -- --out /tmp/helmets          # renders only
	tools/blender/run.sh tools/blender/helmets.py -- --export assets/gear/helmets  # the game's files

Laid out as the game's helmets are, in metres round the middle of a head of
`HelmetModel.HEAD` (0.27 x 0.31 x 0.31): Blender +Y is the face's front
(-Z in the game once exported Y-up), +X its right, +Z up. Each part is a
patch of a shell in (polar from the crown, azimuth from the front, + to the
right) laid on an ellipsoid and pushed by a shaping function, given
thickness and smoothed with a subdivision surface: the smooth sculpted
outline the code-built helmets cannot reach. A helmet must enclose the hood
(`HelmetModel.R` at 0.92 x 0.86 x 0.93, 0.023 down), leave the right of the
brow for the lamp (`ActorSkin.lamp_at`) and the back of the head clear for
the vitals strip.
"""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))

PI = math.pi
MATS = {
	# Preview colours only: the game swaps in its own kit materials by name.
	"plate": (0.45, 0.07, 0.06, 1), "plate2": (0.05, 0.05, 0.06, 1), "metal": (0.78, 0.62, 0.34, 1),
	"rubber": (0.03, 0.03, 0.03, 1), "glow": (1.0, 0.68, 0.25, 1), "dim": (0.8, 0.5, 0.2, 1),
	"visor": (1.0, 0.6, 0.2, 1), "glass": (0.02, 0.02, 0.025, 1),
}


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


def material(name: str) -> bpy.types.Material:
	mat = bpy.data.materials.get(name)
	if mat is None:
		mat = bpy.data.materials.new(name)
		mat.use_nodes = True
		bsdf = mat.node_tree.nodes["Principled BSDF"]
		bsdf.inputs["Base Color"].default_value = MATS[name]
		bsdf.inputs["Roughness"].default_value = 0.35 if name in ("plate", "plate2", "glass") else 0.6
		if name in ("glow", "dim", "visor"):
			bsdf.inputs["Emission Color"].default_value = MATS[name]
			bsdf.inputs["Emission Strength"].default_value = 3.0 if name == "glow" else 1.2
	return mat


## How square the helmet being built is: the superellipsoid's power (2 a
## plain ellipsoid). A helmet has a real outline, never a ball.
N = 2.0


def on(r: Vector, p: float, a: float, push=None) -> Vector:
	"""The point at polar `p`, azimuth `a` on the superellipsoid of radii `r`
	(x across, y front to back, z up) and power `N`, scaled by `push(p, a)`."""
	d = Vector((math.sin(p) * math.sin(a), math.sin(p) * math.cos(a), math.cos(p)))
	k = 1.0 / (abs(d.x) ** N + abs(d.y) ** N + abs(d.z) ** N) ** (1.0 / N)
	k *= push(p, a) if push else 1.0
	return Vector((d.x * r.x, d.y * r.y, d.z * r.z)) * k


def patch(name: str, mat: str, r, p0, p1, a0, a1, thick: float, push=None, cols=24, rows=10, smooth=1,
		centre=(0.0, 0.0, 0.0), closed=False) -> bpy.types.Object:
	"""A shell patch from polar `p0` to `p1` (callables of the azimuth, or
	numbers) and azimuth `a0` to `a1`, `thick` thick outward, smoothed."""
	r = Vector(r)
	pf0 = p0 if callable(p0) else (lambda a, v=p0: v)
	pf1 = p1 if callable(p1) else (lambda a, v=p1: v)
	bm = bmesh.new()
	grid = []
	ncols = cols if closed else cols + 1
	for j in range(rows + 1):
		row = []
		for i in range(ncols):
			a = a0 + (a1 - a0) * i / cols
			p = pf0(a) + (pf1(a) - pf0(a)) * j / rows
			row.append(bm.verts.new(on(r, p, a, push) + Vector(centre)))
		grid.append(row)
	for j in range(rows):
		for i in range(cols):
			i2 = (i + 1) % ncols if closed else i + 1
			bm.faces.new((grid[j][i], grid[j][i2], grid[j + 1][i2], grid[j + 1][i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)
	obj.data.materials.append(material(mat))
	# Outward from the centre: flip if the normals point in.
	mesh.update()
	c = Vector(centre)
	inward = sum(((f.center - c).dot(f.normal) < 0) for f in mesh.polygons)
	if inward > len(mesh.polygons) / 2:
		for f in mesh.polygons:
			f.flip()
	so = obj.modifiers.new("Thick", "SOLIDIFY")
	so.thickness = thick
	so.offset = 1.0
	so.use_even_offset = True
	if smooth:
		ss = obj.modifiers.new("Smooth", "SUBSURF")
		ss.levels = smooth
		ss.render_levels = smooth
	for f in mesh.polygons:
		f.use_smooth = True
	return obj


def box(name: str, mat: str, size, at, rot=(0, 0, 0), bevel=0.002) -> bpy.types.Object:
	bpy.ops.mesh.primitive_cube_add(size=1.0, location=at, rotation=rot)
	obj = bpy.context.active_object
	obj.name = name
	obj.scale = size
	bpy.ops.object.transform_apply(scale=True)
	obj.data.materials.append(material(mat))
	if bevel > 0:
		bv = obj.modifiers.new("Bevel", "BEVEL")
		bv.width = bevel
		bv.segments = 2
	return obj


def blade(name: str, mat: str, outline, thick: float, at, rot) -> bpy.types.Object:
	"""A flat piece cut to `outline` (x, z points in its own plane), `thick`
	deep, placed at `at` turned by `rot`."""
	bm = bmesh.new()
	verts = [bm.verts.new((x, 0.0, z)) for x, z in outline]
	face = bm.faces.new(verts)
	ext = bmesh.ops.extrude_face_region(bm, geom=[face])
	moved = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
	bmesh.ops.translate(bm, vec=(0, thick, 0), verts=moved)
	bmesh.ops.translate(bm, vec=(0, -thick * 0.5, 0), verts=bm.verts)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.collection.objects.link(obj)
	obj.location = at
	obj.rotation_euler = rot
	obj.data.materials.append(material(mat))
	bv = obj.modifiers.new("Bevel", "BEVEL")
	bv.width = min(0.002, thick * 0.4)
	bv.segments = 2
	return obj


## ---------------------------------------------------------------- Ronin

def ronin() -> None:
	"""A cyber-samurai kabuto: a fluted black bowl under a forward peak, a
	flared three-lame neck guard laced in lit cord with its front ends turned
	back, twin swept blades rising off the brow, a lit eye band under the
	peak and a black menpo over the lower face with lit breathing slits and
	a throat guard."""
	global N
	N = 2.3
	r = Vector((0.13, 0.15, 0.158))
	c = (0.0, 0.0, 0.004)

	def flutes(p, a):
		# Raised ribs running down the bowl from the crown.
		rib = max(0.0, math.cos(a * 16.0)) ** 10
		return 1.0 + 0.016 * rib * math.sin(min(p, 1.2) * 1.3)
	patch("Shell", "plate2", r, 0.0, 1.34, -PI, PI, 0.006, flutes, cols=96, rows=14, centre=c, closed=True)
	# A gold ring round the crown (the tehen) and a band at the bowl's foot.
	patch("Crown", "metal", r * 1.02, 0.0, 0.16, -PI, PI, 0.004, cols=32, rows=2, centre=c, closed=True)
	patch("Band", "metal", r * 1.03, 1.24, 1.32, -PI, PI, 0.004, cols=64, rows=2, centre=c, closed=True)

	def peak(p, a):
		# The peak juts out and down over the eyes.
		return 1.0 + 0.32 * ((p - 1.3) / 0.16) * max(0.0, math.cos(a)) ** 2
	patch("Brim", "plate2", r * 1.04, 1.3, 1.46, -1.25, 1.25, 0.005, peak, cols=32, rows=3, centre=c)
	patch("BrimEdge", "glow", r * 1.04, 1.455, 1.47, -1.2, 1.2, 0.003, lambda p, a: peak(p, a) + 0.005, cols=32, rows=1,
			centre=c)
	# The neck guard: three lames round the sides and back, each lower one
	# further out (flared), a lit cord along the foot of each.
	for k in range(3):
		# Lapped: each starts under the foot of the one above it.
		p0 = 1.34 + k * 0.17
		p1 = p0 + 0.2

		def flare(p, a, k=k, p0=p0):
			return 1.05 + k * 0.045 + 0.14 * (p - p0)
		patch("Lame%d" % k, "plate", r, p0, p1, 0.95, 2 * PI - 0.95, 0.006, flare, cols=40, rows=3, centre=c)
		patch("Lace", "dim", r, p1 - 0.035, p1 - 0.015, 1.0, 2 * PI - 1.0, 0.003, lambda p, a, f=flare: f(p, a) + 0.035,
				cols=40, rows=1, centre=c)
	# The turnbacks: the top lame's front ends folded out by the cheeks.
	for side in (-1.0, 1.0):
		a0, a1 = (0.62, 1.0) if side > 0 else (-1.0, -0.62)

		def fold(p, a, side=side):
			t = (1.0 - abs(a) + 0.62) / 0.38 if abs(a) < 1.0 else 0.0
			return 1.12 + 0.22 * t
		patch("Fukigaeshi", "plate", r, 1.32, 1.62, a0, a1, 0.006, fold, cols=6, rows=4, centre=c)
		patch("Mon", "metal", r, 1.42, 1.5, a0 + 0.12 if side > 0 else a0 + 0.14, a1 - 0.14 if side > 0 else a1 - 0.12, 0.003,
				lambda p, a, f=fold: f(p, a) + 0.05, cols=3, rows=1, centre=c, smooth=0)
	# The crest: twin blades rising from the brow in a V, swept back, lit
	# along their inner edge; a lit disc where they meet.
	outline = [(0.0, 0.0), (0.016, 0.0), (0.04, 0.06), (0.07, 0.12), (0.05, 0.125), (0.02, 0.07), (-0.004, 0.02)]
	for side in (-1.0, 1.0):
		pts = [(x * side, z) for x, z in outline]
		if side < 0:
			pts.reverse()
		blade("Crest", "metal", pts, 0.006, (side * 0.006, 0.142, 0.075), (-0.35, 0.0, 0.0))
		edge = [(x * side, z) for x, z in [(0.006, 0.02), (0.012, 0.02), (0.052, 0.122), (0.047, 0.124)]]
		if side < 0:
			edge.reverse()
		blade("CrestLight", "glow", edge, 0.0075, (side * 0.006, 0.142, 0.075), (-0.35, 0.0, 0.0))
	bpy.ops.mesh.primitive_cylinder_add(radius=0.016, depth=0.008, location=(0.0, 0.158, 0.068), rotation=(PI * 0.5 - 0.35, 0, 0))
	disc = bpy.context.active_object
	disc.name = "CrestMon"
	disc.data.materials.append(material("dim"))
	# The eye band under the peak: dark glass with a lit seam over it.
	patch("Glass", "glass", r * 0.99, 1.48, 1.68, -1.15, 1.15, 0.004, lambda p, a: 1.0 + 0.06 * max(0.0, math.cos(a)), cols=28,
			rows=3, centre=c)

	# The menpo: a black mask from under the eyes to the chin, a ridge down
	# the nose, cheeks swept back to the turnbacks, lit slits at the mouth.
	def mask(p, a):
		front = max(0.0, math.cos(a))
		nose = math.exp(-(a / 0.18) ** 2) * math.exp(-((p - 1.85) / 0.18) ** 2)
		return 1.0 + 0.1 * front ** 2 + 0.07 * nose
	patch("Face", "plate2", r * 1.0, 1.7, 2.62, -1.35, 1.35, 0.006, mask, cols=30, rows=10, centre=c)
	for k in range(3):
		p = 2.12 + k * 0.07
		w = 0.42 - k * 0.08
		patch("Vent", "glow", r, p, p + 0.022, -w, w, 0.003, lambda pp, a: mask(pp, a) + 0.05, cols=8, rows=1, centre=c, smooth=0)
	# The throat guard: two short lames under the chin.
	for k in range(2):
		p0 = 2.6 + k * 0.12
		patch("Throat", "plate" if k == 0 else "plate2", r, p0, p0 + 0.11, -1.2, 1.2, 0.005,
				lambda p, a, k=k: 1.04 + 0.06 * k + 0.25 * (p - 2.6), cols=20, rows=2, centre=c)


## ---------------------------------------------------------------- Apex

def apex() -> None:
	"""A seamless racing helmet: a smooth shell drawn out a little at the
	back, a wide wraparound visor of dark glass edged in light, a raised
	ridge down the crown that ends in a rear spoiler, pods over the ears with
	lit rings, a vented chin bar and a lit livery stripe."""
	global N
	N = 2.6
	r = Vector((0.136, 0.158, 0.168))
	c = (0.0, 0.0, -0.004)

	def body(p, a):
		back = max(0.0, -math.cos(a))
		return 1.0 + 0.06 * back * math.sin(p) - 0.03 * max(0.0, math.cos(a)) * math.sin(p) ** 4

	def vis_top(a):
		return 1.22 + 0.06 * (abs(a) / 1.3) ** 2

	def vis_bot(a):
		return 2.0 - 0.14 * (abs(a) / 1.3) ** 2

	# The shell, open where the visor sits: above it, round the back, and
	# the chin bar under it.
	patch("Shell", "plate", r, 0.0, lambda a: vis_top(a) if abs(a) < 1.3 else 2.25, -PI, PI, 0.007, body, cols=96, rows=16,
			centre=c, closed=True)
	patch("Shell", "plate", r, 2.25, 2.4, 1.3, 2 * PI - 1.3, 0.007, body, cols=40, rows=2, centre=c)
	for side in (-1.0, 1.0):
		patch("Shell", "plate", r, lambda a: vis_bot(a) if abs(a) < 1.3 else 2.25, 2.4, side * 1.3, side * 1.36, 0.007, body,
				cols=2, rows=4, centre=c, smooth=0)

	def chin(p, a):
		return body(p, a) + 0.07 * max(0.0, math.cos(a)) ** 2
	patch("Chin", "plate", r, vis_bot, 2.55, -1.3, 1.3, 0.008, chin, cols=32, rows=6, centre=c)
	patch("Glass", "glass", r * 1.0, vis_top, vis_bot, -1.3, 1.3, 0.005, lambda p, a: body(p, a) + 0.01, cols=36, rows=8, centre=c)
	patch("VisorLight", "visor", r, lambda a: vis_top(a) - 0.035, vis_top, -1.32, 1.32, 0.003,
			lambda p, a: body(p, a) + 0.05, cols=36, rows=1, centre=c, smooth=0)
	# The ridge down the crown into the spoiler.
	patch("Ridge", "plate2", r, 0.35, 1.3, PI - 0.05, PI + 0.05, 0.012, lambda p, a: body(p, a) + 0.045, cols=2, rows=10, centre=c,
			smooth=0)
	patch("Ridge", "plate2", r, 0.35, 1.0, -0.05, 0.05, 0.01, lambda p, a: body(p, a) + 0.045, cols=2, rows=8, centre=c, smooth=0)
	patch("Spoiler", "plate2", r, 1.15, 1.42, PI - 0.7, PI + 0.7, 0.007,
			lambda p, a: body(p, a) + 0.05 + 0.5 * (1.42 - p) * 0.0 + 0.18 * (p - 1.15), cols=20, rows=3, centre=c)
	# Ear pods with lit rings.
	for side in (-1.0, 1.0):
		d = on(r, 1.75, side * PI * 0.5, body)
		n = Vector((side, 0.0, 0.0))
		bpy.ops.mesh.primitive_cylinder_add(radius=0.042, depth=0.03, location=d + n * 0.01 + Vector(c), rotation=(0, PI * 0.5, 0),
				vertices=32)
		pod = bpy.context.active_object
		pod.name = "Pod"
		pod.data.materials.append(material("plate2"))
		bv = pod.modifiers.new("Bevel", "BEVEL")
		bv.width = 0.006
		bv.segments = 3
		bpy.ops.mesh.primitive_torus_add(major_radius=0.03, minor_radius=0.003, location=d + n * 0.026 + Vector(c),
				rotation=(0, PI * 0.5, 0))
		ring = bpy.context.active_object
		ring.name = "PodLight"
		ring.data.materials.append(material("glow"))
		# Vents in the chin bar's sides.
		for k in range(3):
			at = on(r, 2.2 + k * 0.08, side * 0.75, chin) + Vector(c)
			box("Vent", "rubber", (0.004, 0.03, 0.008), at, (0.0, 0.0, -side * 0.75))
	# The livery stripe: lit, from the brow back over the left of the crown.
	patch("Livery", "dim", r, 0.3, 1.2, -0.42, -0.3, 0.002, lambda p, a: body(p, a) + 0.05, cols=2, rows=12, centre=c, smooth=0)


def render(out: str, name: str) -> None:
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.samples = 16
	scene.cycles.device = "CPU"
	scene.render.resolution_x = 900
	scene.render.resolution_y = 300
	world = bpy.data.worlds.new("w")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.47, 0.5, 1)
	scene.world = world
	bpy.ops.object.light_add(type="SUN", rotation=(0.8, 0.2, 0.6))
	bpy.context.active_object.data.energy = 3.0
	cam_data = bpy.data.cameras.new("cam")
	cam_data.type = "ORTHO"
	cam_data.ortho_scale = 0.42
	cam = bpy.data.objects.new("cam", cam_data)
	scene.collection.objects.link(cam)
	scene.camera = cam
	import tempfile
	shots = []
	for i, (az, el) in enumerate([(0.0, 0.1), (0.8, 0.15), (PI * 0.5, 0.05), (PI, 0.1)]):
		d = Vector((math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el)))
		cam.location = d * 1.5
		cam.rotation_euler = (d * -1).to_track_quat("-Z", "Y").to_euler()
		scene.render.resolution_x = 300
		path = os.path.join(tempfile.gettempdir(), "%s_%d.png" % (name, i))
		scene.render.filepath = path
		bpy.ops.render.render(write_still=True)
		shots.append(path)
	try:
		from PIL import Image
		ims = [Image.open(p) for p in shots]
		sheet = Image.new("RGB", (300 * len(ims), 300))
		for i, im in enumerate(ims):
			sheet.paste(im.convert("RGB"), (300 * i, 0))
		sheet.save(os.path.join(out, name + ".png"))
	except ImportError:
		pass


def main() -> None:
	a = args()
	only = a.get("only", "ronin,apex").split(",")
	for name in only:
		bpy.ops.wm.read_factory_settings(use_empty=True)
		global N
		N = 2.0
		{"ronin": ronin, "apex": apex}[name]()
		if a.get("out"):
			os.makedirs(a["out"], exist_ok=True)
			render(a["out"], name)
		if a.get("export"):
			os.makedirs(a["export"], exist_ok=True)
			for obj in bpy.context.scene.objects:
				obj.select_set(obj.type == "MESH")
			bpy.ops.export_scene.gltf(filepath=os.path.join(a["export"], "helm_%s.glb" % name), use_selection=True,
					export_apply=True, export_format="GLB", export_yup=True, export_materials="EXPORT")


main()
