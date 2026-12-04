"""The home base's Blender kit: what its pieces are built with (`Piece`, a
mesh of boxes and members whose faces only name a shell surface), a flight
of stairs, and the studio render and export every piece script shares.

No UVs: every face only names its surface, which the game swaps for the
finish being built in (`HomeBase._kit_surfaces`): floor, seal, beam, rib,
kick, glow, accent, and the hangar's hazard, glass and paint, the
cliffside's rock and rock_dark, and the rooms' rubber, warm (a lit
amber strip), crate and crate_blue (the stores' crates), red (the
garage's tool chest), and the lounge's wood, leather, bottle (softly lit
glass) and leaf. A piece is one mesh
with a few materials, so it costs a draw or two whatever its detail.
"""

import math
import os
import sys

import bpy  # first: bmesh loads with it
import bmesh
from mathutils import Matrix, Vector

COLORS = {
	"floor": ((0.4, 0.41, 0.44), 0.2, 0.6, 0.0),
	"seal": ((0.28, 0.29, 0.31), 0.3, 0.55, 0.0),
	"beam": ((0.12, 0.13, 0.14), 0.6, 0.45, 0.0),
	"rib": ((0.2, 0.21, 0.23), 0.6, 0.45, 0.0),
	"kick": ((0.1, 0.1, 0.11), 0.5, 0.5, 0.0),
	"glow": ((0.92, 0.95, 1.0), 0.0, 0.5, 5.0),
	"accent": ((0.45, 0.9, 1.0), 0.0, 0.5, 5.0),
	"hazard": ((0.85, 0.62, 0.1), 0.3, 0.5, 0.0),
	"glass": ((0.08, 0.1, 0.12), 0.6, 0.1, 0.0),
	"paint": ((0.3, 0.34, 0.3), 0.4, 0.5, 0.0),
	"rock": ((0.42, 0.36, 0.31), 0.0, 0.95, 0.0),
	"rock_dark": ((0.26, 0.23, 0.21), 0.0, 0.95, 0.0),
	"rubber": ((0.05, 0.055, 0.06), 0.0, 0.9, 0.0),
	"warm": ((1.0, 0.72, 0.4), 0.0, 0.5, 5.0),
	"crate": ((0.62, 0.38, 0.17), 0.1, 0.7, 0.0),
	"crate_blue": ((0.17, 0.29, 0.42), 0.1, 0.7, 0.0),
	"red": ((0.58, 0.2, 0.15), 0.4, 0.45, 0.0),
	"wood": ((0.36, 0.22, 0.13), 0.0, 0.55, 0.0),
	"leather": ((0.3, 0.16, 0.1), 0.0, 0.5, 0.0),
	"bottle": ((0.62, 0.3, 0.1), 0.0, 0.2, 1.5),
	"leaf": ((0.16, 0.32, 0.15), 0.0, 0.7, 0.0),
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

	def cyl(self, centre, radius: float, height: float, surface: str, segments: int = 32) -> None:
		"""An upright cylinder `radius` round and `height` tall round `centre`."""
		geom = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segments,
				radius1=radius, radius2=radius, depth=height)
		verts = geom["verts"]
		bmesh.ops.translate(self.bm, vec=Vector(centre), verts=verts)
		for f in {f for v in verts for f in v.link_faces}:
			f.material_index = self._slot(surface)

	def blob(self, centre, radius: float, surface: str, squash: float = 1.0, subdiv: int = 1) -> None:
		"""A faceted ball `radius` round about `centre`, its height scaled by
		`squash`: a low-poly icosphere (a plant's foliage)."""
		geom = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=radius)
		verts = geom["verts"]
		m = Matrix.Translation(Vector(centre)) @ Matrix.Diagonal((1.0, 1.0, squash, 1.0))
		bmesh.ops.transform(self.bm, matrix=m, verts=verts)
		for f in {f for v in verts for f in v.link_faces}:
			f.material_index = self._slot(surface)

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


def stair(run: float, rise: float, wide: float, name: str) -> bpy.types.Object:
	"""A flight `run` long rising `rise` from the floor to a deck, `wide`
	across: two steel stringers, a tread per step with a lit nosing, and a
	sloped soffit under it all. Its origin at the middle of its foot, rising
	toward +Y (Godot's -Z)."""
	p = Piece(name)
	steps = round(rise / 0.2)
	step_rise = rise / steps
	step_run = run / steps
	slope = math.atan2(rise, run)
	length = math.hypot(rise, run)
	tilt = Matrix.Rotation(-(math.pi / 2 - slope), 3, "X")
	half = wide / 2
	for i in range(steps):
		y = step_run * (i + 0.5)
		top = step_rise * (i + 1)
		p.box((0, y, top - 0.04), (wide - 0.16, step_run + 0.02, 0.08), "floor")
		p.box((0, step_run * i + 0.02, top - 0.012), (wide - 0.24, 0.04, 0.024), "accent")
		p.box((0, step_run * i + 0.01, top - step_rise / 2 - 0.02), (wide - 0.16, 0.02, step_rise - 0.04), "seal")
	mid = Vector((0, run / 2, rise / 2))
	normal = Vector((0, -math.sin(slope), math.cos(slope)))
	for side in (-1, 1):
		p.box(mid + Vector((side * (half - 0.04), 0, 0)) - normal * 0.05, (0.08, 0.45, length + 0.2), "beam", tilt)
		p.box(mid + Vector((side * (half - 0.09), 0, 0)) + normal * 0.1, (0.02, 0.04, length), "accent", tilt)
	p.box(mid - normal * 0.32, (wide - 0.1, 0.1, length), "seal", tilt)
	p.box(mid - normal * 0.38, (0.12, 0.02, length - 0.6), "glow", tilt)
	p.box((0, run - 0.02, rise - 0.04), (wide, 0.04, 0.08), "floor")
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


def export(objs: list, folder: str) -> None:
	os.makedirs(folder, exist_ok=True)
	for obj in objs:
		bpy.ops.object.select_all(action="DESELECT")
		obj.select_set(True)
		bpy.context.view_layer.objects.active = obj
		bpy.ops.export_scene.gltf(filepath=os.path.join(folder, obj.name + ".glb"), use_selection=True,
				export_apply=True, export_format="GLB", export_yup=True, export_normals=True,
				export_texcoords=False, export_materials="EXPORT")
		print("wrote", obj.name, len(obj.data.polygons), "faces", flush=True)


def build(pieces) -> None:
	"""Builds `pieces` (functions returning objects), then renders and
	exports them as the command line asks (`--render DIR`, `--export DIR`)."""
	a = args()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	objs = [make() for make in pieces]
	if a["render"]:
		render(objs, a["render"])
	if a["export"]:
		export(objs, a["export"])
