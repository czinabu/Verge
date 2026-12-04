"""The home base's atrium kit (`HomeBase._build_atrium`): its two stairs, its
balcony piers and the truss under its skylight, each a model the game hangs
in place of a greybox ramp, box or frame (`Look.base_kit`).

	tools/blender/run.sh tools/blender/base/atrium.py -- --export assets/base
	tools/blender/run.sh tools/blender/base/atrium.py -- --render /tmp/atrium   # studio shots

Each piece is built at its size in the game, +Z up, its origin where the
game places it: a stair's at the middle of its foot on the floor, rising
toward +Y (Godot's -Z); a pier's at the middle of its foot; the truss's at
the ceiling over the middle, hanging below it. The measures here follow
`HomeBase`'s `ATRIUM_*` and `HUB_SIZES["atrium"]`: change them together.

No UVs: every face only names its surface, which the game swaps for the
finish being built in (`HomeBase._kit_surfaces`): floor, seal, beam, rib,
kick, glow, accent. A piece is one mesh with a few materials, so it costs a
draw or two whatever its detail.
"""

import math
import os
import sys

import bpy  # first: bmesh loads with it
import bmesh
from mathutils import Matrix, Vector

# HomeBase's measures (see the module's doc).
UP = 6.6                 # ATRIUM_UP: the balcony's top
STAIR_WIDE = 2.4         # ATRIUM_STAIR_WIDE
STAIR_RUN = 2.0 + 10.0   # ATRIUM_STAIR_FROM to the balcony's inner edge (z/2 - ATRIUM_BALCONY)
HIGH = 14.5              # HUB_SIZES["atrium"].y
SKY = 2.0 * 10.0 - 2.0   # the skylight's span: inside the balcony, a metre in
PIER = 0.6

COLORS = {
	"floor": ((0.4, 0.41, 0.44), 0.2, 0.6, 0.0),
	"seal": ((0.28, 0.29, 0.31), 0.3, 0.55, 0.0),
	"beam": ((0.12, 0.13, 0.14), 0.6, 0.45, 0.0),
	"rib": ((0.2, 0.21, 0.23), 0.6, 0.45, 0.0),
	"kick": ((0.1, 0.1, 0.11), 0.5, 0.5, 0.0),
	"glow": ((0.92, 0.95, 1.0), 0.0, 0.5, 5.0),
	"accent": ((0.45, 0.9, 1.0), 0.0, 0.5, 5.0),
}


def material(name: str) -> bpy.types.Material:
	mat = bpy.data.materials.get(name)
	if mat is not None:
		return mat
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	color, metal, rough, glow = COLORS[name]
	node = mat.node_tree.nodes["Principled BSDF"]
	node.inputs["Base Color"].default_value = (*color, 1.0)
	node.inputs["Metallic"].default_value = metal
	node.inputs["Roughness"].default_value = rough
	if glow > 0.0:
		node.inputs["Emission Color"].default_value = (*color, 1.0)
		node.inputs["Emission Strength"].default_value = glow
	return mat


class Piece:
	"""One mesh built of boxes and slabs, each face naming its surface."""

	def __init__(self, name: str):
		self.name = name
		self.bm = bmesh.new()
		self.slots: list[str] = []

	def _slot(self, surface: str) -> int:
		if surface not in self.slots:
			self.slots.append(surface)
		return self.slots.index(surface)

	def box(self, centre, size, surface: str, rot: Matrix | None = None, bevel: float = 0.0) -> None:
		"""A box `size` big round `centre`, turned by `rot`; its edges cut
		at 45 degrees by `bevel` where given."""
		geom = bmesh.ops.create_cube(self.bm, size=1.0)
		verts = geom["verts"]
		m = Matrix.Translation(Vector(centre)) @ (rot.to_4x4() if rot else Matrix.Identity(4)) \
				@ Matrix.Diagonal((*size, 1.0))
		bmesh.ops.transform(self.bm, matrix=m, verts=verts)
		faces = list({f for v in verts for f in v.link_faces})
		for f in faces:
			f.material_index = self._slot(surface)
		if bevel > 0.0:
			edges = list({e for v in verts for e in v.link_edges})
			done = bmesh.ops.bevel(self.bm, geom=edges, offset=bevel, segments=1, affect="EDGES", profile=0.5)
			for f in done["faces"]:
				f.material_index = self._slot(surface)

	def beam(self, a, b, section, surface: str, roll: float = 0.0) -> None:
		"""A straight member from `a` to `b`, `section` (width, depth) across."""
		a, b = Vector(a), Vector(b)
		along = b - a
		z = along.normalized()
		x = Vector((0, 0, 1)).cross(z)
		if x.length < 1e-4:
			x = Vector((1, 0, 0))
		x.normalize()
		y = z.cross(x)
		rot = Matrix((x, y, z)).transposed() @ Matrix.Rotation(roll, 3, "Z")
		self.box((a + b) / 2, (section[0], section[1], along.length), surface, rot)

	def finish(self) -> bpy.types.Object:
		mesh = bpy.data.meshes.new(self.name)
		self.bm.normal_update()
		self.bm.to_mesh(mesh)
		self.bm.free()
		for surface in self.slots:
			mesh.materials.append(material(surface))
		for poly in mesh.polygons:
			poly.use_smooth = False
		obj = bpy.data.objects.new(self.name, mesh)
		bpy.context.scene.collection.objects.link(obj)
		return obj


def stair() -> bpy.types.Object:
	"""A flight from the floor to the balcony: two steel stringers, a tread
	per step with a lit nosing, and a sloped soffit under it all."""
	p = Piece("atrium_stair")
	steps = round(UP / 0.2)
	rise = UP / steps
	run = STAIR_RUN / steps
	slope = math.atan2(UP, STAIR_RUN)
	length = math.hypot(UP, STAIR_RUN)
	tilt = Matrix.Rotation(-(math.pi / 2 - slope), 3, "X")
	half = STAIR_WIDE / 2
	for i in range(steps):
		y = run * (i + 0.5)
		top = rise * (i + 1)
		p.box((0, y, top - 0.04), (STAIR_WIDE - 0.16, run + 0.02, 0.08), "floor")
		p.box((0, run * i + 0.02, top - 0.012), (STAIR_WIDE - 0.24, 0.04, 0.024), "accent")
		p.box((0, run * i + 0.01, top - rise / 2 - 0.02), (STAIR_WIDE - 0.16, 0.02, rise - 0.04), "seal")
	# The stringers: deep steel plates along each side, from the floor up
	# past the top step into the balcony's edge.
	mid = Vector((0, STAIR_RUN / 2, UP / 2))
	down = Vector((0, -math.sin(slope), math.cos(slope)))
	for side in (-1, 1):
		p.box(mid + Vector((side * (half - 0.04), 0, 0)) + down * -0.05, (0.08, 0.45, length + 0.2), "beam", tilt)
		p.box(mid + Vector((side * (half - 0.09), 0, 0)) + down * 0.1, (0.02, 0.04, length), "accent", tilt)
	# The soffit: a plate under the steps, its underside lit down the middle.
	p.box(mid + down * -0.32, (STAIR_WIDE - 0.1, 0.1, length), "seal", tilt)
	p.box(mid + down * -0.38, (0.12, 0.02, length - 0.6), "glow", tilt)
	# A landing plate at the top that meets the balcony.
	p.box((0, STAIR_RUN - 0.02, UP - 0.04), (STAIR_WIDE, 0.04, 0.08), "floor")
	return p.finish()


def pier(tall: float, name: str) -> bpy.types.Object:
	"""A square steel pier with a plinth, a cap and a lit channel down two
	opposite faces."""
	p = Piece(name)
	p.box((0, 0, 0.12), (PIER + 0.16, PIER + 0.16, 0.24), "kick", bevel=0.03)
	p.box((0, 0, tall / 2), (PIER, PIER, tall), "seal", bevel=0.05)
	p.box((0, 0, tall - 0.18), (PIER + 0.12, PIER + 0.12, 0.3), "beam", bevel=0.03)
	for face in (-1, 1):
		p.box((face * (PIER / 2 + 0.005), 0, tall / 2), (0.03, 0.14, tall - 0.8), "beam")
		p.box((face * (PIER / 2 + 0.02), 0, tall / 2), (0.01, 0.05, tall - 1.0), "accent")
		p.box((0, face * (PIER / 2 + 0.005), tall / 2), (0.36, 0.02, tall - 0.8), "rib")
	return p.finish()


def skylight() -> bpy.types.Object:
	"""The truss over the skylight, hung from the ceiling: a deep frame round
	it, main girders each way every quarter, a lattice of diagonals in each
	main girder, and a pendant lamp where the girders cross."""
	p = Piece("atrium_skylight")
	half = SKY / 2
	deep = 0.7
	# The frame round it.
	for side in (-1, 1):
		p.box((side * (half + 0.15), 0, -deep / 2), (0.3, SKY + 0.6, deep), "beam")
		p.box((0, side * (half + 0.15), -deep / 2), (SKY + 0.6, 0.3, deep), "beam")
		p.box((side * (half + 0.01), 0, -deep + 0.02), (0.04, SKY, 0.04), "accent")
		p.box((0, side * (half + 0.01), -deep + 0.02), (SKY, 0.04, 0.04), "accent")
	# Main girders: a top and a bottom chord with diagonals between.
	for i in (1, 2, 3):
		at = -half + SKY * i / 4
		for axis in ("x", "y"):
			def pt(u: float, z: float) -> Vector:
				return Vector((at, u, z)) if axis == "x" else Vector((u, at, z))
			p.beam(pt(-half, -0.08), pt(half, -0.08), (0.16, 0.16), "beam")
			p.beam(pt(-half, -deep + 0.08), pt(half, -deep + 0.08), (0.16, 0.16), "beam")
			bays = 12
			for k in range(bays):
				u0 = -half + SKY * k / bays
				u1 = -half + SKY * (k + 1) / bays
				lo, hi = (-deep + 0.08, -0.08) if k % 2 == 0 else (-0.08, -deep + 0.08)
				p.beam(pt(u0, lo), pt(u1, hi), (0.06, 0.06), "rib")
	# A pendant lamp where the middle girders cross.
	p.box((0, 0, -deep - 0.6), (0.04, 0.04, 1.2), "rib")
	p.box((0, 0, -deep - 1.25), (1.4, 1.4, 0.12), "beam", bevel=0.03)
	p.box((0, 0, -deep - 1.32), (1.2, 1.2, 0.02), "glow")
	return p.finish()


def args() -> dict:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	out = {"export": "", "render": ""}
	for key in out:
		if "--" + key in argv:
			out[key] = argv[argv.index("--" + key) + 1]
	return out


def render(objs: list, folder: str) -> None:
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.samples = 24
	scene.cycles.use_denoising = True
	scene.render.resolution_x = 960
	scene.render.resolution_y = 720
	world = bpy.data.worlds.new("w")
	scene.world = world
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.06, 1)
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.data.energy = 3.0
	sun.rotation_euler = (0.8, 0.2, 0.6)
	scene.collection.objects.link(sun)
	os.makedirs(folder, exist_ok=True)
	for obj in objs:
		for other in objs:
			other.hide_render = other is not obj
		size = max(obj.dimensions)
		centre = sum((obj.matrix_world @ Vector(c) for c in obj.bound_box), Vector()) / 8
		cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
		scene.collection.objects.link(cam)
		at = centre + Vector((size * 0.9, -size * 0.8, size * 0.5))
		cam.location = at
		cam.rotation_euler = (centre - at).to_track_quat("-Z", "Y").to_euler()
		scene.camera = cam
		scene.render.filepath = os.path.join(folder, obj.name + ".png")
		bpy.ops.render.render(write_still=True)


def main() -> None:
	a = args()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	objs = [stair(), pier(UP - 0.5, "atrium_pier"), pier(HIGH, "atrium_pier_tall"), skylight()]
	if a["render"]:
		render(objs, a["render"])
	if a["export"]:
		os.makedirs(a["export"], exist_ok=True)
		for obj in objs:
			bpy.ops.object.select_all(action="DESELECT")
			obj.select_set(True)
			bpy.context.view_layer.objects.active = obj
			bpy.ops.export_scene.gltf(filepath=os.path.join(a["export"], obj.name + ".glb"), use_selection=True,
					export_apply=True, export_format="GLB", export_yup=True, export_normals=True,
					export_texcoords=False, export_materials="EXPORT")
			print("wrote", obj.name, len(obj.data.polygons), "faces", flush=True)


main()
