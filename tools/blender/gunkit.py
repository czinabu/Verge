"""Verge's gun kit: the parts every gun model is built from in Blender, its
materials, and the markers the game reads to put hands and attachments on it.

A gun is built along +X (the butt at x = 0, the muzzle at +X), with the bore
on z = 0 and the gun's right side toward -Y, in metres, at the size it is in
the game. Exported as glTF the file's +X is the muzzle, the way the packs'
guns point, and `Look` turns it to point along -Z in the hand.

Markers are empties whose frames are given in the gun's own space as the
game sees it once held ("gun space": +X the gun's right, +Y up, -Z toward the
muzzle), converted here to Blender's. Every gun uses the same names
(`MARKERS`); a gun without a part leaves its marker out.
"""

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

## Marker names, the same on every gun (case-sensitive).
##   Grip         where the handle's centre line passes through the closed fist,
##                +Y up the grip, -Z toward the muzzle
##   Trigger      the trigger's face, where the first finger's pad rests
##   TriggerRest  on the frame over the guard, where the straight finger lies
##   ForeGrip     where the off hand's palm meets the fore end, +Y out of the
##                palm (up into the gun), -Z toward the muzzle
##   Stock        the middle of the butt pad, -Z toward the muzzle
##   Sight        the eye point of the gun's own sights, -Z along the line
##   MagWell      the mouth of the magazine well, +Y the way a magazine goes in
##   Charge       the charging handle or slide grip
##   ThumbRest    a sidearm's support-side thumb rest, for a cupped grip
##   Optic        the top of the rail where an optic's base sits
##   Muzzle       the end of the bore, -Z out of the barrel
##   Underbarrel  the underside rail where a fore grip mounts
##   Mag          where a fitted magazine's top seats (the well's mouth)
MARKERS = ("Grip", "Trigger", "TriggerRest", "ForeGrip", "Stock", "Sight", "MagWell", "Charge", "ThumbRest",
		"Optic", "Muzzle", "Underbarrel", "Mag", "Eyepiece")

## Gun space to Blender: gun +X (right) is Blender -Y, gun +Y (up) is
## Blender +Z, gun -Z (toward the muzzle) is Blender +X.
GUN_TO_BLENDER = Matrix(((0, 0, -1), (-1, 0, 0), (0, 1, 0)))
EMPTY_FIX = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))


# ----------------------------------------------------------------- materials

## name: (base colour, metallic, roughness, emission strength)
PALETTE = {
	# The frame and working metal: dark gunmetal, a touch blue.
	"Metal": ((0.045, 0.05, 0.058), 0.85, 0.38, 0.0),
	# Furniture: a dusty olive-drab polymer, matte.
	"Polymer": ((0.16, 0.16, 0.12), 0.0, 0.62, 0.0),
	# Armour-like shells over the receiver and fore end: a lighter sand.
	"Shell": ((0.36, 0.33, 0.26), 0.05, 0.5, 0.0),
	# Bright worked steel: the bolt, the trigger, the bore's crown.
	"Steel": ((0.42, 0.43, 0.45), 1.0, 0.28, 0.0),
	# Rubber: the butt pad and grip panels.
	"Rubber": ((0.025, 0.025, 0.027), 0.0, 0.85, 0.0),
	# Hazard accent: the safety, the charging handle.
	"Accent": ((0.85, 0.32, 0.05), 0.0, 0.45, 0.0),
	# Lit details: the round counter, the sight dots, the strip lights.
	"Glow": ((0.25, 0.9, 1.0), 0.0, 0.3, 6.0),
	# The cell rifle's charge: mint green, no other gun's colour.
	"GlowMint": ((0.05, 0.62, 0.27), 0.0, 0.3, 1.2),
	# Glass: optics.
	"Glass": ((0.05, 0.12, 0.14), 0.0, 0.05, 0.0),
	# A pane you aim through (a reflex sight's): barely there.
	"ClearGlass": ((0.3, 0.65, 0.7), 0.0, 0.05, 0.0),
	# A red warning light: a long scope's ranging lamp.
	"Warn": ((1.0, 0.18, 0.1), 0.0, 0.4, 5.0),
	# A reflex sight's reticle: red, and no brighter, so it stays red instead
	# of washing out white, and shows against bright sky and snow.
	"Reticle": ((1.0, 0.06, 0.03), 0.0, 0.4, 1.6),
	# The scrap rifle's salvage: bare sheet steel gone dull, rusted pipe and
	# cloth tape.
	"Scrap": ((0.11, 0.105, 0.095), 0.7, 0.6, 0.0),
	"Rust": ((0.11, 0.045, 0.022), 0.3, 0.85, 0.0),
	"Tape": ((0.045, 0.042, 0.034), 0.0, 0.95, 0.0),
	# The flak launcher's own paint (`flak.py`): cream armour over sage
	# furniture, and the brass of a shell. `KIND_OF` says what each is made of.
	"Cream": ((0.46, 0.42, 0.315), 0.05, 0.5, 0.0),
	"Sage": ((0.27, 0.285, 0.215), 0.0, 0.62, 0.0),
	"Brass": ((0.42, 0.26, 0.09), 1.0, 0.32, 0.0),
	# Melee weapons (`melee.py`). `Look._tech_melee` reads each part's
	# lightness (`Look.tech_part`): a light bare alloy is an edge or head
	# (energy edge, folds away), a mid grey a fitting, a dark one a wrap.
	"Edge": ((0.55, 0.56, 0.6), 1.0, 0.28, 0.0),
	"Fitting": ((0.115, 0.115, 0.125), 0.9, 0.4, 0.0),
	"Wrap": ((0.012, 0.012, 0.014), 0.0, 0.85, 0.0),
}

## A paint of one gun's own, and which of `gunskin.KINDS` it wears like.
KIND_OF = {"Cream": "Shell", "Sage": "Polymer", "Brass": "Steel"}


# How solid each see-through material is.
GLASS = {"Glass": 0.35, "ClearGlass": 0.02}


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
	if name in GLASS:
		bsdf.inputs["Alpha"].default_value = GLASS[name]
		mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else None
	mat.diffuse_color = (*color, 1)
	return mat


# -------------------------------------------------------------------- parts

_root = None


def begin(name: str) -> bpy.types.Object:
	"""Starts a gun: an empty at the origin that every part and marker hangs
	from. Returns it."""
	global _root
	_root = bpy.data.objects.new(name, None)
	bpy.context.scene.collection.objects.link(_root)
	return _root


def _finish(obj: bpy.types.Object, mat: str, bevel: float, segments: int, angle: float = 40.0) -> bpy.types.Object:
	obj.data.materials.clear()
	obj.data.materials.append(material(mat))
	if bevel > 0.0:
		mod = obj.modifiers.new("Bevel", "BEVEL")
		mod.width = bevel
		mod.segments = segments
		mod.limit_method = "ANGLE"
		mod.angle_limit = math.radians(angle)
		mod.harden_normals = True
		mod.miter_outer = "MITER_ARC"
	for poly in obj.data.polygons:
		poly.use_smooth = True
	wn = obj.modifiers.new("Normals", "WEIGHTED_NORMAL")
	wn.keep_sharp = True
	obj.parent = _root
	return obj


def _new_obj(name: str, bm: bmesh.types.BMesh) -> bpy.types.Object:
	mesh = bpy.data.meshes.new(name)
	bm.normal_update()
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	return obj


def side(name: str, profile: list, width: float, mat: str, y: float = 0.0, bevel: float = 0.002,
		segments: int = 2, holes: list = (), angle: float = 40.0) -> bpy.types.Object:
	"""A part drawn as its side outline ((x, z) points, either winding),
	`width` across and centred on `y`. `holes` are outlines cut through it."""
	bm = bmesh.new()
	outer = [bm.verts.new((x, y - width / 2, z)) for x, z in profile]
	face = bm.faces.new(outer)
	cut_faces = []
	for hole in holes:
		hv = [bm.verts.new((x, y - width / 2, z)) for x, z in hole]
		cut_faces.append(bm.faces.new(hv))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	ext = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
	moved = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
	bmesh.ops.translate(bm, verts=moved, vec=(0, width, 0))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	obj = _new_obj(name, bm)
	for hole in holes:
		_cut(obj, hole, width, y)
	return _finish(obj, mat, bevel, segments, angle)


def _cut(obj, hole, width, y):
	"""Cuts a hole outline straight through a side part."""
	bm = bmesh.new()
	vs = [bm.verts.new((x, y - width, z)) for x, z in hole]
	bm.faces.new(vs)
	ext = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
	moved = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
	bmesh.ops.translate(bm, verts=moved, vec=(0, width * 2, 0))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	cutter = _new_obj(obj.name + "_cut", bm)
	cutter.hide_render = True
	cutter.hide_viewport = True
	_boolean(obj, cutter)


def _boolean(obj, cutter, op="DIFFERENCE"):
	mod = obj.modifiers.new("Cut", "BOOLEAN")
	mod.operation = op
	mod.object = cutter
	mod.solver = "EXACT"
	bpy.context.view_layer.objects.active = obj
	bpy.ops.object.modifier_apply(modifier=mod.name)
	bpy.data.objects.remove(cutter)


def section(name: str, profile: list, x0: float, x1: float, mat: str, bevel: float = 0.002,
		segments: int = 2, angle: float = 40.0, taper: float = 1.0) -> bpy.types.Object:
	"""A part drawn as its cross-section ((y, z) points) run along X from `x0`
	to `x1`; `taper` scales the far end's section."""
	bm = bmesh.new()
	a = [bm.verts.new((x0, y, z)) for y, z in profile]
	b = [bm.verts.new((x1, y * taper, z * taper)) for y, z in profile]
	bm.faces.new(a)
	bm.faces.new(list(reversed(b)))
	n = len(profile)
	for i in range(n):
		j = (i + 1) % n
		bm.faces.new((a[i], a[j], b[j], b[i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return _finish(_new_obj(name, bm), mat, bevel, segments, angle)


def box(name: str, lo: tuple, hi: tuple, mat: str, bevel: float = 0.0015, segments: int = 1) -> bpy.types.Object:
	(x0, y0, z0), (x1, y1, z1) = lo, hi
	return side(name, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y1 - y0, mat, (y0 + y1) / 2, bevel, segments)


def tube(name: str, radius: float, x0: float, x1: float, mat: str, sides: int = 24, z: float = 0.0,
		y: float = 0.0, bevel: float = 0.001, inner: float = 0.0) -> bpy.types.Object:
	"""A round (or, with few `sides`, faceted) bar along X; `inner` > 0 bores
	it out to that radius. A bevel wider than the wall closes the hole again
	(it blacked out the reflex sight), so a thin wall gets a finer one."""
	wall = radius * math.cos(math.pi / sides) - inner
	if inner > 0.0 and wall > 0.0:
		bevel = min(bevel, wall * 0.45)
	pts = [(y + radius * math.cos(2 * math.pi * i / sides + math.pi / sides),
			z + radius * math.sin(2 * math.pi * i / sides + math.pi / sides)) for i in range(sides)]
	obj = section(name, pts, x0, x1, mat, bevel, 1, 60.0)
	if inner > 0.0:
		bm = bmesh.new()
		pts_in = [(y + inner * math.cos(2 * math.pi * i / 24), z + inner * math.sin(2 * math.pi * i / 24)) for i in range(24)]
		a = [bm.verts.new((x0 - 0.01, py, pz)) for py, pz in pts_in]
		b = [bm.verts.new((x1 + 0.01, py, pz)) for py, pz in pts_in]
		bm.faces.new(a)
		bm.faces.new(list(reversed(b)))
		for i in range(24):
			j = (i + 1) % 24
			bm.faces.new((a[i], a[j], b[j], b[i]))
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
		cutter = _new_obj(name + "_bore", bm)
		_boolean(obj, cutter)
	return obj


def post(name: str, radius: float, z0: float, z1: float, mat: str, x: float, y: float = 0.0, sides: int = 24,
		inner: float = 0.0, bevel: float = 0.001) -> bpy.types.Object:
	"""A round bar standing up along Z at `x`; `inner` > 0 bores it out to
	that radius."""
	def ring(r: float, z: float) -> list:
		return [bm.verts.new((x + r * math.cos(2 * math.pi * (i + 0.5) / sides), y + r * math.sin(2 * math.pi * (i + 0.5) / sides), z))
				for i in range(sides)]
	bm = bmesh.new()
	low, high = ring(radius, z0), ring(radius, z1)
	low_in, high_in = (ring(inner, z0), ring(inner, z1)) if inner > 0.0 else (None, None)
	for i in range(sides):
		j = (i + 1) % sides
		bm.faces.new((low[i], low[j], high[j], high[i]))
		if inner > 0.0:
			bm.faces.new((low_in[j], low_in[i], high_in[i], high_in[j]))
			bm.faces.new((low[j], low[i], low_in[i], low_in[j]))
			bm.faces.new((high[i], high[j], high_in[j], high_in[i]))
	if inner <= 0.0:
		bm.faces.new(list(reversed(low)))
		bm.faces.new(high)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return _finish(_new_obj(name, bm), mat, bevel, 1, 60.0)


def frame(name: str, outer: list, inner: list, x0: float, x1: float, mat: str,
		bevel: float = 0.0006) -> bpy.types.Object:
	"""A window frame run along X from `x0` to `x1`: its outline and its
	opening, both (y, z) points, as many of each and in step."""
	assert len(outer) == len(inner), name
	bm = bmesh.new()
	rings = [[bm.verts.new((x, y, z)) for y, z in pts] for x in (x0, x1) for pts in (outer, inner)]
	back_out, back_in, front_out, front_in = rings
	for i in range(len(outer)):
		j = (i + 1) % len(outer)
		for a, b in ((back_out, back_in), (back_in, front_in), (front_in, front_out), (front_out, back_out)):
			bm.faces.new((a[i], a[j], b[j], b[i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return _finish(_new_obj(name, bm), mat, bevel, 1, 40.0)


def cut_box(obj: bpy.types.Object, lo: tuple, hi: tuple) -> None:
	"""Cuts a box out of a part (vents, ports, slots)."""
	(x0, y0, z0), (x1, y1, z1) = lo, hi
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1.0)
	for v in bm.verts:
		v.co = Vector((x0 if v.co.x < 0 else x1, y0 if v.co.y < 0 else y1, z0 if v.co.z < 0 else z1))
	cutter = _new_obj(obj.name + "_slot", bm)
	# Booleans must cut before the bevel and normals, which stay last.
	mods = [(m.name, m.type) for m in obj.modifiers]
	mod = obj.modifiers.new("Cut", "BOOLEAN")
	mod.operation = "DIFFERENCE"
	mod.object = cutter
	mod.solver = "EXACT"
	while obj.modifiers.find(mod.name) > 0:
		bpy.context.view_layer.objects.active = obj
		bpy.ops.object.modifier_move_up(modifier=mod.name)
	bpy.context.view_layer.objects.active = obj
	bpy.ops.object.modifier_apply(modifier=mod.name)
	bpy.data.objects.remove(cutter)


def rail(name: str, x0: float, x1: float, z: float, mat: str = "Metal", width: float = 0.021, down: bool = False,
		pitch: float = 0.0104) -> bpy.types.Object:
	"""A mounting rail along X: a base, the dovetail and cross slots every
	`pitch`. Its top (or its underside, `down`) is at `z`."""
	s = -1.0 if down else 1.0
	h = 0.0095
	base = [(-width / 2, 0), (width / 2, 0), (width / 2, h * 0.45), (width * 0.36, h * 0.6), (width / 2, h * 0.8),
			(width / 2, h), (-width / 2, h), (-width / 2, h * 0.8), (-width * 0.36, h * 0.6), (-width / 2, h * 0.45)]
	prof = [(y, z - s * h + s * zz) for y, zz in base]
	if down:
		prof = list(reversed(prof))
	obj = section(name, prof, x0, x1, mat, 0.0006, 1)
	x = x0 + pitch * 0.6
	while x + pitch * 0.5 < x1:
		top = z if not down else z - 0.0035
		cut_box(obj, (x, -width, top - 0.0035 if not down else top), (x + pitch * 0.45, width, top + 0.0035 if not down else top + 0.0035))
		x += pitch
	return obj


# ------------------------------------------------------------------ markers

def marker(name: str, at: tuple, up: tuple = (0, 1, 0), ahead: tuple = (0, 0, -1)) -> bpy.types.Object:
	"""A marker at `at` (Blender space, metres) whose frame, in gun space, has
	+Y along `up` and -Z along `ahead` (given in gun space)."""
	assert name in MARKERS, name
	y = Vector(up).normalized()
	z = -Vector(ahead)
	z = (z - y * z.dot(y)).normalized()
	x = y.cross(z).normalized()
	gun = Matrix((x, y, z)).transposed()
	# The glTF round trip turns an empty's own axes a quarter turn about its
	# X (Y comes out as Z); undone here so the game reads the frame as given.
	basis = GUN_TO_BLENDER @ gun @ EMPTY_FIX
	m = basis.to_4x4()
	m.translation = Vector(at)
	empty = bpy.data.objects.new(name, None)
	empty.empty_display_type = "ARROWS"
	empty.empty_display_size = 0.02
	empty.matrix_world = m
	bpy.context.scene.collection.objects.link(empty)
	empty.parent = _root
	return empty


def gun_dir(x: float, z: float) -> tuple:
	"""A direction drawn in the side view (Blender x forward, z up) as gun
	space."""
	return (0.0, z, -x)


# ------------------------------------------------------------------- export

def export(path: str) -> None:
	"""Writes the gun under the current root as a GLB, modifiers applied."""
	bpy.ops.object.select_all(action="DESELECT")
	keep = [_root] + [o for o in _root.children_recursive]
	for o in keep:
		o.hide_set(False)
		o.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_format="GLB",
			export_yup=True, export_extras=True, export_materials="EXPORT")


def measures(root: bpy.types.Object) -> dict:
	"""The gun's own fit numbers from its markers: length of pull, grip rake,
	sight over bore, grip under bore, grip to fore end, trigger reach."""
	mk = {o.name.split(".")[0]: o for o in root.children if o.type == "EMPTY"}
	out = {}
	pts = []
	for o in root.children:
		if o.type == "MESH" and not o.hide_render:
			pts += [o.matrix_world @ Vector(c) for c in o.bound_box]
	lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
	hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
	out["length"] = hi.x - lo.x
	if "Trigger" in mk:
		t = mk["Trigger"].matrix_world.translation
		out["length_of_pull"] = t.x - lo.x
	if "Grip" in mk:
		g = mk["Grip"].matrix_world
		up = g.to_3x3() @ EMPTY_FIX.transposed() @ Vector((0, 1, 0))
		out["grip_rake_deg"] = math.degrees(math.atan2(-up.x, up.z))
		out["grip_under_bore"] = -g.translation.z
		if "ForeGrip" in mk:
			out["grip_to_fore"] = mk["ForeGrip"].matrix_world.translation.x - g.translation.x
		if "Trigger" in mk:
			out["trigger_reach_from_grip_axis"] = mk["Trigger"].matrix_world.translation.x - g.translation.x
	if "Sight" in mk:
		out["sight_over_bore"] = mk["Sight"].matrix_world.translation.z
		if "Stock" in mk:
			out["comb_drop_at_cheek"] = None
	return {k: (round(v, 4) if isinstance(v, float) else v) for k, v in out.items()}
