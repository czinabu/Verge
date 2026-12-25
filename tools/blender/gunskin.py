"""The worn surface of Verge's own guns and attachments. `dress` takes a
gun built by its spec (`guns/<gun>.py`, `gunkit`) just before it is
exported and

- joins the pieces that never move on their own, so a gun is one body and
  its few moving parts (`group_of`, the parts `core/visual/gun_action.gd`
  and `Look._fold_own_parts` find by name),
- puts every painted part in one material, "Paint", its colour (sRGB) in the
  vertices and what it is made of in their alpha (`KINDS`), with two UV
  sets: "Detail" runs in metres along the gun for the tiled grain
  (`tools/materials/gun_detail.py`), "Wear" is the gun's own atlas,
- bakes that atlas, `<name>_Wear.png`: red is how near an outside corner
  is (1 on it, 0 from `EDGE_REACH` away), green how open the spot is to the
  air (0 in a seam), blue the markings as a distance field (over 0.5
  inside a letter).

`assets/shaders/gun_surface.gdshader` turns the three into bare metal on the
corners, dirt in the seams and stencilled markings. A spec names its own
markings in `MARKINGS`: [text, x, z, height, side], the text's middle in the
side view (metres), its height, and -1 for the gun's right, 1 for its left.
"""

import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector

import gunkit

## What a painted part is made of, in the order the shader's tables have.
## Keep the two in step (`gun_surface.gdshader`, `tests/gun_surface_tests.gd`).
KINDS = ("Metal", "Polymer", "Shell", "Steel", "Rubber", "Accent", "Scrap", "Rust", "Tape")
## A kind's alpha is (its place + 0.5) / this.
KIND_STEPS = 16.0
EDGE_REACH = 0.008     # metres from a corner where wear ends
EDGE_ANGLE = 28.0      # a fold sharper than this many degrees is a corner
MARK_REACH = 0.0012    # metres the markings' distance field spans each way
AIR_REACH = 0.018      # metres the seam shading looks
FONT = "assets/fonts/Rajdhani-SemiBold.ttf"


def _srgb(c: float) -> float:
	return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def group_of(name: str, names: set) -> str:
	"""The piece `name` is joined into: "Body" unless the game moves or hides
	it on its own."""
	for own in ("TriggerBlade", "Magazine", "Iron", "Bolt", "ChargeHandle"):
		if name.startswith(own) and not (own == "Bolt" and name != "Bolt"):
			return own
	if "Pump" in names and (name == "Pump" or name.startswith("Strip") or name == "UnderRail"):
		return "Pump"
	if "Slide" in names:
		if name == "Slide" or name.startswith("Line"):
			return "Slide"
		if name == "Crown":
			return "Crown"
	if "Cylinder" in names:
		for own in ("Hammer", "Cylinder"):
			if name.startswith(own):
				return own
	return "Body"


def _corners(obj) -> np.ndarray:
	"""Points along the outside corners of a part as it was drawn, before its
	bevel, each with how far the bevel cuts it back."""
	bm = bmesh.new()
	bm.from_mesh(obj.data)
	bm.normal_update()
	cut = max([m.width for m in obj.modifiers if m.type == "BEVEL"] + [0.0]) * 0.6
	out = []
	for e in bm.edges:
		if len(e.link_faces) != 2 or not e.is_convex or e.calc_face_angle(0.0) < math.radians(EDGE_ANGLE):
			continue
		a, b = e.verts[0].co, e.verts[1].co
		n = max(int((b - a).length / 0.0004), 1)
		for i in range(n + 1):
			p = a.lerp(b, i / n)
			out.append((p.x, p.y, p.z, cut))
	bm.free()
	return np.array(out) if out else np.zeros((0, 4))


def _detail_uv(mesh) -> None:
	"""Metres along the gun and across it, each face laid flat the way it
	mostly faces, so brushing runs down the barrel and a tile never
	stretches by more than a face's own slant."""
	uv = mesh.uv_layers.new(name="Detail")
	for poly in mesh.polygons:
		n = poly.normal
		axis = max(range(3), key=lambda i: abs(n[i]))
		for li in poly.loop_indices:
			co = mesh.vertices[mesh.loops[li].vertex_index].co
			uv.data[li].uv = {0: (co.y, co.z + 0.37), 1: (co.x, co.z), 2: (co.x, co.y + 0.61)}[axis]


def _paint(mesh, kind: str) -> None:
	color = gunkit.PALETTE[kind][0]
	attr = mesh.color_attributes.new(name="Paint", type="FLOAT_COLOR", domain="CORNER")
	value = [_srgb(c) for c in color] + [(KINDS.index(gunkit.KIND_OF.get(kind, kind)) + 0.5) / KIND_STEPS]
	attr.data.foreach_set("color", value * len(mesh.loops))
	mesh.color_attributes.active_color = attr


def _paint_material() -> bpy.types.Material:
	mat = bpy.data.materials.get("Paint")
	if mat is None:
		mat = bpy.data.materials.new("Paint")
		mat.use_nodes = True
		bsdf = mat.node_tree.nodes["Principled BSDF"]
		bsdf.inputs["Roughness"].default_value = 0.5
		# Read by the exporter so the vertices keep their colours.
		node = mat.node_tree.nodes.new("ShaderNodeVertexColor")
		node.layer_name = "Paint"
		mat.node_tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
		mat.node_tree.links.new(node.outputs["Alpha"], bsdf.inputs["Alpha"])
	return mat


def _select(objs: list) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	for o in objs:
		o.hide_set(False)
		o.select_set(True)
	bpy.context.view_layer.objects.active = objs[0]


def _unwrap(objs: list, size: int) -> None:
	for o in objs:
		o.data.uv_layers.new(name="Wear")
		o.data.uv_layers.active = o.data.uv_layers["Wear"]
	_select(objs)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.0, area_weight=0.0, correct_aspect=False,
			scale_to_bounds=False)
	bpy.ops.uv.select_all(action="SELECT")
	bpy.ops.uv.average_islands_scale()
	bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=2.0 / size)
	bpy.ops.object.mode_set(mode="OBJECT")


def _air(objs: list, size: int) -> np.ndarray:
	"""How open each spot is, baked by Cycles with everything in place."""
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 32
	if scene.world is None:
		scene.world = bpy.data.worlds.new("World")
	scene.world.light_settings.distance = AIR_REACH
	image = bpy.data.images.new("Air", size, size, float_buffer=True)
	mat = bpy.data.materials.new("AirBake")
	mat.use_nodes = True
	node = mat.node_tree.nodes.new("ShaderNodeTexImage")
	node.image = image
	mat.node_tree.nodes.active = node
	kept = []
	for o in objs:
		kept.append([m for m in o.data.materials])
		o.data.materials.clear()
		o.data.materials.append(mat)
	_select(objs)
	bpy.ops.object.bake(type="AO", margin=4, use_clear=True)
	for o, mats in zip(objs, kept):
		o.data.materials.clear()
		for m in mats:
			o.data.materials.append(m)
	px = np.empty(size * size * 4, dtype=np.float32)
	image.pixels.foreach_get(px)
	return px.reshape(size, size, 4)[:, :, 0]


def _spots(objs: list, size: int) -> tuple:
	"""Every texel of the atlas a face covers (and a little round it): which
	part it is on, where on the gun, and the way it faces."""
	part = np.full((size, size), -1, dtype=np.int32)
	at = np.zeros((size, size, 3), dtype=np.float32)
	facing = np.zeros((size, size, 3), dtype=np.float32)
	near = np.full((size, size), -1e9, dtype=np.float32)
	for index, o in enumerate(objs):
		mesh = o.data
		mesh.calc_loop_triangles()
		uv = mesh.uv_layers["Wear"].data
		for tri in mesh.loop_triangles:
			q = np.array([uv[li].uv[:] for li in tri.loops]) * size - 0.5
			lo = np.maximum(np.floor(q.min(0) - 1.5).astype(int), 0)
			hi = np.minimum(np.ceil(q.max(0) + 1.5).astype(int), size - 1)
			if (hi < lo).any():
				continue
			(ax, ay), (bx, by), (cx, cy) = q
			det = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
			if abs(det) < 1e-9:
				continue
			gx, gy = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
			b = ((gx - ax) * (cy - ay) - (cx - ax) * (gy - ay)) / det
			c = ((bx - ax) * (gy - ay) - (gx - ax) * (by - ay)) / det
			a = 1.0 - b - c
			# How far inside the triangle (texels; under 0 is outside it).
			edges = [math.hypot(cx - bx, cy - by), math.hypot(cx - ax, cy - ay), math.hypot(bx - ax, by - ay)]
			inside = np.minimum(np.minimum(a * abs(det) / max(edges[0], 1e-6), b * abs(det) / max(edges[1], 1e-6)),
					c * abs(det) / max(edges[2], 1e-6))
			inside = np.minimum(inside, 0.0)
			view = (slice(lo[1], hi[1] + 1), slice(lo[0], hi[0] + 1))
			better = (inside > -1.6) & (inside > near[view])
			if not better.any():
				continue
			w = np.stack([a, b, c], -1)
			w = np.clip(w, 0.0, 1.0)
			w /= w.sum(-1, keepdims=True)
			corners = np.array([mesh.vertices[v].co[:] for v in tri.vertices])
			near[view][better] = inside[better]
			part[view][better] = index
			at[view][better] = (w @ corners)[better]
			facing[view][better] = tri.normal[:]
	return part, at, facing


def _marks(markings: list, part, at, facing) -> np.ndarray:
	from PIL import Image, ImageDraw, ImageFont
	from scipy.ndimage import distance_transform_edt
	out = np.zeros(part.shape, dtype=np.float32)
	dense = 24000.0   # the drawing's pixels a metre
	for text, x, z, height, side in markings:
		font = ImageFont.truetype(FONT, int(height * dense * 1.42))
		box = font.getbbox(text)
		pad = int(MARK_REACH * dense) + 2
		img = Image.new("L", (box[2] - box[0] + pad * 2, box[3] - box[1] + pad * 2))
		ImageDraw.Draw(img).text((pad - box[0], pad - box[1]), text, 255, font)
		ink = np.asarray(img) > 127
		field = (distance_transform_edt(ink) - distance_transform_edt(~ink)) / dense
		field = np.clip(0.5 + field / (2 * MARK_REACH), 0.0, 1.0)
		on = (part >= 0) & (facing[..., 1] * side > 0.85)
		# Read from the front: along the gun on its right, back along it on
		# its left.
		u = (at[..., 0] - x) * (-side) * dense + img.width / 2
		v = (z - at[..., 2]) * dense + img.height / 2
		on &= (u >= 0) & (v >= 0) & (u < img.width - 1) & (v < img.height - 1)
		out[on] = np.maximum(out[on], field[v[on].astype(int), u[on].astype(int)])
	return out


def _atlas(objs: list, corners: list, size: int, blue, path: str) -> None:
	"""`blue` is a list of markings, or what draws that channel itself (the
	melee weapons' cutting edge, `melee.skin`)."""
	from PIL import Image
	from scipy.spatial import cKDTree
	part, at, facing = _spots(objs, size)
	print("ATLAS", os.path.basename(path), "covered %.2f" % float((part >= 0).mean()))
	edge = np.zeros((size, size), dtype=np.float32)
	for index, points in enumerate(corners):
		mine = part == index
		if len(points) == 0 or not mine.any():
			continue
		far, _ = cKDTree(points[:, :3]).query(at[mine], distance_upper_bound=EDGE_REACH * 1.5, workers=-1)
		edge[mine] = np.clip(1.0 - (far - points[0, 3]) / EDGE_REACH, 0.0, 1.0)
	air = np.where(part >= 0, _air(objs, size), 1.0)
	out = np.stack([edge, np.clip(air, 0, 1), blue(part, at, facing) if callable(blue) else _marks(blue, part, at, facing)], -1)
	# Blender's rows run up from the bottom, a picture's down from the top.
	Image.fromarray((out[::-1] * 255 + 0.5).astype(np.uint8)).save(path, optimize=True)
	_import_as(path)


## How Godot takes an atlas in: small on the card, with its smaller copies.
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://%s"

[params]

compress/mode=2
compress/high_quality=true
mipmaps/generate=true
detect_3d/compress_to=0
"""


def _import_as(path: str) -> None:
	"""Leaves import settings beside a new atlas (Godot fills in the rest)."""
	inside = os.path.relpath(path, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
	if not inside.startswith("..") and not os.path.exists(path + ".import"):
		with open(path + ".import", "w") as f:
			f.write(IMPORT % inside.replace(os.sep, "/"))


def dress(root, name: str, out_dir: str, size: int = 1024, markings: list = ()) -> None:
	"""Turns the gun under `root` into its joined, painted, unwrapped self and
	saves `<out_dir>/<name>_Wear.png`."""
	names = {o.name.split(".")[0] for o in root.children_recursive}
	graph = bpy.context.evaluated_depsgraph_get()
	painted, corners, groups = [], [], {}
	for o in [c for c in root.children_recursive if c.type == "MESH"]:
		kind = o.data.materials[0].name
		if kind in gunkit.GLASS:
			continue
		points = _corners(o)
		mesh = bpy.data.meshes.new_from_object(o.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)
		o.modifiers.clear()
		o.data = mesh
		base = o.name.split(".")[0]
		group = "Barrels" if o.parent != root else group_of(base, names)
		groups.setdefault(group, []).append(o)
		_detail_uv(mesh)
		if gunkit.KIND_OF.get(kind, kind) in KINDS:
			_paint(mesh, kind)
			painted.append(o)
			corners.append(points)
		else:
			# Lit parts share a mesh with painted ones, so carry the same sets.
			color = mesh.color_attributes.new(name="Paint", type="FLOAT_COLOR", domain="CORNER")
			mesh.color_attributes.active_color = color
			mesh.uv_layers.new(name="Wear")
	_unwrap(painted, size)
	_atlas(painted, corners, size, list(markings), os.path.join(out_dir, name + "_Wear.png"))
	paint = _paint_material()
	for o in painted:
		o.data.materials.clear()
		o.data.materials.append(paint)
	for group, objs in groups.items():
		_select(objs)
		if len(objs) > 1:
			bpy.ops.object.join()
		joined = bpy.context.view_layer.objects.active
		joined.name = "Cluster" if group == "Barrels" else group
		joined.data.validate(clean_customdata=False)
		joined.data.uv_layers.active = joined.data.uv_layers["Detail"]
