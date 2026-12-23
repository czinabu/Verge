"""Models clothes on the game's own bodies (step 2 of `tools/clothes/README.md`).

    VERGE_BPY=... tools/blender/run.sh tools/clothes/make.py <dir> [--outfit Field] [build...]

Reads the bodies `dump.gd` wrote to <dir> and writes `<build>_<outfit>.json`
and `.bin` there for `bake.gd`. Everything is in the skeleton's own space: metres,
feet at y 0, front +Z, the left side +X, arms held out.
"""
import json
import os
import sys

import bpy  # first: bmesh and mathutils come with it
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


# --- The body ---------------------------------------------------------------

class Body:
	"""A dumped body: its parts' arrays, its bones and where they are."""

	def __init__(self, folder, build):
		self.build = build
		with open(f"{folder}/{build}.json") as f:
			info = json.load(f)
		with open(f"{folder}/{build}.bin", "rb") as f:
			raw = f.read()
		self.parts = {}
		for name, part in info["parts"].items():
			# The last surface is the skin (the head's others are eyes and brows).
			for surface in part["surfaces"]:
				if not surface["material"].startswith(("MI_Hair", "MI_Eye")):
					arrays = {}
					for key, at in surface.items():
						if key != "material":
							arrays[key] = np.frombuffer(raw[at[0]:at[0] + at[1]], np.int32 if at[2] else np.float32).copy()
					count = len(arrays["v"]) // 3
					for key in arrays:
						arrays[key] = arrays[key].reshape(-1, 3) if key == "index" else arrays[key].reshape(count, -1)
					self.parts[name] = arrays
		self.binds = [b[0] for b in info["parts"]["PartBody"]["binds"]]
		self.bones = {}
		self.parent = {}
		for name, parent, flat in info["bones"]:
			self.bones[name] = np.vstack([np.array(flat).reshape(3, 4), [0, 0, 0, 1]])
			self.parent[name] = info["bones"][parent][0] if parent >= 0 else None
		marks = info["marks"]
		self.hip, self.chest, self.neck, self.shoulder = marks["suit_trunk"]
		self.arm_y, self.arm_z, self.elbow, self.wrist = marks["suit_arm"]
		self.leg_x, self.knee, self.ankle, self.leg_z = marks["suit_leg"]
		# One mesh of all four, for weights and collisions.
		v, f, w = [], [], []
		base = 0
		for name in ["PartHead", "PartBody", "PartLegs", "PartFeet"]:
			a = self.parts[name]
			v.append(a["v"])
			f.append(a["index"][:, ::-1] + base)  # Godot winds faces the other way
			base += len(a["v"])
			w.append(self.dense(a))
		self.v, self.f, self.w = np.vstack(v), np.vstack(f), np.vstack(w)
		self.n = np.vstack([self.parts[p]["n"] for p in ["PartHead", "PartBody", "PartLegs", "PartFeet"]])
		self.tree = BVHTree.FromPolygons(self.v.tolist(), self.f.tolist())
		# Points all along its edges too, so a thin slice never misses it.
		_, _, e = neighbours(len(self.v), self.f)
		self.cloud = np.vstack([self.v] + [self.v[e[:, 0]] * (1 - t) + self.v[e[:, 1]] * t for t in (0.2, 0.4, 0.6, 0.8)])
		self.cloud_w = np.vstack([self.w] + [self.w[e[:, 0]] * (1 - t) + self.w[e[:, 1]] * t for t in (0.2, 0.4, 0.6, 0.8)])

	def dense(self, a):
		out = np.zeros((len(a["v"]), len(self.binds)))
		for k in range(a["bones"].shape[1]):
			np.add.at(out, (np.arange(len(out)), a["bones"][:, k]), a["weights"][:, k])
		return out / np.maximum(out.sum(1, keepdims=True), 1e-9)

	def group(self, names):
		"""How much of each point of the cloud is on the bones whose names start with one of `names`."""
		cols = [i for i, b in enumerate(self.binds) if b.startswith(tuple(names))]
		return self.cloud_w[:, cols].sum(1)

	def weights_at(self, points):
		"""The skin's weights at the nearest place on the body to each point."""
		out = np.zeros((len(points), len(self.binds)))
		for i, p in enumerate(points):
			at, _, face, _ = self.tree.find_nearest(Vector(p))
			tri = self.f[face]
			bary = barycentric(np.array(at), *self.v[tri])
			out[i] = bary @ self.w[tri]
		return out


def barycentric(p, a, b, c):
	v0, v1, v2 = b - a, c - a, p - a
	d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
	den = d00 * d11 - d01 * d01
	if abs(den) < 1e-14:
		return np.array([1.0, 0.0, 0.0])
	v = (d11 * d20 - d01 * d21) / den
	w = (d00 * d21 - d01 * d20) / den
	out = np.clip([1.0 - v - w, v, w], 0.0, 1.0)
	return out / out.sum()


# --- Mesh helpers -----------------------------------------------------------

def smoothstep(lo, hi, x):
	t = np.clip((np.asarray(x, float) - lo) / (hi - lo), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


def new_object(name, v, f):
	mesh = bpy.data.meshes.new(name)
	mesh.from_pydata([tuple(p) for p in v], [], [tuple(int(i) for i in t) for t in f])
	mesh.update()
	ob = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(ob)
	return ob


def mesh_arrays(mesh):
	v = np.empty(len(mesh.vertices) * 3)
	mesh.vertices.foreach_get("co", v)
	mesh.calc_loop_triangles()
	f = np.empty(len(mesh.loop_triangles) * 3, np.int32)
	mesh.loop_triangles.foreach_get("vertices", f)
	return v.reshape(-1, 3), f.reshape(-1, 3)


def apply_modifiers(ob):
	"""The object's mesh as its modifiers leave it, in its place."""
	deps = bpy.context.evaluated_depsgraph_get()
	mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(deps))
	ob.modifiers.clear()
	ob.data = mesh
	return ob


def neighbours(count, f):
	"""(from, to) of every edge both ways, for smoothing."""
	e = np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
	e = np.unique(np.sort(e, 1), axis=0)
	return np.concatenate([e[:, 0], e[:, 1]]), np.concatenate([e[:, 1], e[:, 0]]), e


def smooth_values(values, f, passes, amount=0.5, hold=None):
	a, b, _ = neighbours(len(values), f)
	count = np.bincount(a, minlength=len(values)).astype(float)
	out = values.astype(float).copy()
	for _ in range(passes):
		sums = np.zeros_like(out)
		np.add.at(sums, a, out[b])
		mean = sums / np.maximum(count, 1.0).reshape([-1] + [1] * (out.ndim - 1))
		k = amount if hold is None else (amount * (1.0 - hold)).reshape([-1] + [1] * (out.ndim - 1))
		out = out + (mean - out) * k
	return out


def normals_of(v, f):
	face = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
	out = np.zeros_like(v)
	for k in range(3):
		np.add.at(out, f[:, k], face)
	return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def hull2(points):
	"""The convex hull of 2D points, anticlockwise."""
	pts = sorted(set(map(tuple, np.round(points, 5))))
	if len(pts) < 3:
		return np.array(pts)

	def half(seq):
		out = []
		for p in seq:
			while len(out) > 1 and (out[-1][0] - out[-2][0]) * (p[1] - out[-2][1]) - (out[-1][1] - out[-2][1]) * (p[0] - out[-2][0]) <= 0:
				out.pop()
			out.append(p)
		return out
	low, high = half(pts), half(reversed(pts))
	return np.array(low[:-1] + high[:-1])


def ray_hull(hull, centre, angles):
	"""How far out from `centre` a hull reaches at each angle."""
	out = np.zeros(len(angles))
	a, b = hull - centre, np.roll(hull, -1, 0) - centre
	for i, ang in enumerate(angles):
		d = np.array([np.cos(ang), np.sin(ang)])
		e = b - a
		den = d[0] * e[:, 1] - d[1] * e[:, 0]
		den = np.where(np.abs(den) < 1e-12, 1e-12, den)
		t = (a[:, 0] * e[:, 1] - a[:, 1] * e[:, 0]) / den
		u = (a[:, 0] * d[1] - a[:, 1] * d[0]) / den
		ok = (t > 0) & (u >= -1e-6) & (u <= 1 + 1e-6)
		out[i] = t[ok].max() if ok.any() else 0.0
	return out


RING = 40


def loft(points, axis, levels, ease, span=0.02, spread=3):
	"""A tube round the body's `points` along `axis` (0 x, 1 y): at each level the
	hull of the points near it, evened out along the tube, standing `ease(level)`
	off it, capped. Returns (vertices, faces)."""
	across = [i for i in range(3) if i != axis]
	angles = np.linspace(0, 2 * np.pi, RING, endpoint=False)
	hulls = [hull2(points[np.abs(points[:, axis] - level) < span][:, across]) for level in levels]
	centres = np.array([(h.min(0) + h.max(0)) * 0.5 for h in hulls])
	for _ in range(spread):
		pad = np.vstack([centres[:1], centres, centres[-1:]])
		centres = (pad[:-2] + 2 * pad[1:-1] + pad[2:]) / 4
	radii = np.array([ray_hull(h, c, angles) for h, c in zip(hulls, centres)])
	for _ in range(spread):
		pad = np.vstack([radii[:1], radii, radii[-1:]])
		radii = np.maximum(radii, (pad[:-2] + 2 * pad[1:-1] + pad[2:]) / 4)
	v = []
	for i, level in enumerate(levels):
		r = radii[i] + ease(level)
		ring = np.zeros((RING, 3))
		ring[:, axis] = level
		ring[:, across[0]] = centres[i, 0] + np.cos(angles) * r
		ring[:, across[1]] = centres[i, 1] + np.sin(angles) * r
		v.append(ring)
	v = np.vstack(v)
	f = []
	n = len(levels)
	for i in range(n - 1):
		for j in range(RING):
			a, b = i * RING + j, i * RING + (j + 1) % RING
			f += [(a, b, b + RING), (a, b + RING, a + RING)]
	for end, at in [(0, 0), (n - 1, (n - 1) * RING)]:
		v = np.vstack([v, v[at:at + RING].mean(0)])
		for j in range(RING):
			f.append((at + j, at + (j + 1) % RING, len(v) - 1))
	return v, np.array(f)


def union(solids, voxel, smooth=4):
	"""One even mesh round several solids."""
	ob = new_object("union", *joined(solids))
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(ob.data)
	bm.free()
	mod = ob.modifiers.new("remesh", "REMESH")
	mod.mode = "VOXEL"
	mod.voxel_size = voxel
	mod.adaptivity = 0.0
	apply_modifiers(ob)
	if smooth:
		mod = ob.modifiers.new("smooth", "SMOOTH")
		mod.iterations = smooth
		mod.factor = 0.5
		apply_modifiers(ob)
	return ob


def cut(ob, point, normal):
	"""Cuts away what is on the side `normal` points to, along a clean line."""
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=0.0004, plane_co=point, plane_no=normal,
			clear_outer=True)
	bm.to_mesh(ob.data)
	bm.free()


def largest_island(ob):
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	left = set(bm.verts)
	best = []
	while left:
		stack = [left.pop()]
		seen = [stack[0]]
		while stack:
			for e in stack.pop().link_edges:
				for o in e.verts:
					if o in left:
						left.discard(o)
						stack.append(o)
						seen.append(o)
		if len(seen) > len(best):
			best = seen
	keep = set(best)
	bmesh.ops.delete(bm, geom=[x for x in bm.verts if x not in keep], context="VERTS")
	bm.to_mesh(ob.data)
	bm.free()


# --- Hanging the cloth ------------------------------------------------------

def pose_matrices(body, turns):
	"""Each bind's move from rest when bones turn: `turns` is bone -> 3x3."""
	world = {}

	def at(name):
		if name in world:
			return world[name]
		rest = body.bones[name]
		parent = body.parent[name]
		if parent is None:
			m = np.eye(4)
		else:
			m = at(parent)
		if name in turns:
			t = np.eye(4)
			t[:3, :3] = turns[name]
			to = np.eye(4)
			to[:3, 3] = rest[:3, 3]
			back = np.eye(4)
			back[:3, 3] = -rest[:3, 3]
			m = m @ to @ t @ back
		world[name] = m
		return m
	return np.array([at(b) for b in body.binds])


def blend(matrices, w):
	return np.einsum("ij,jkl->ikl", w, matrices)


def move(m, v):
	return np.einsum("ijk,ik->ij", m[:, :3, :3], v) + m[:, :3, 3]


def turn(axis, degrees):
	return np.array(Matrix.Rotation(np.radians(degrees), 3, axis))


def hang_pose(share):
	"""The pose cloth is hung in: the arms down and a little bent, as they are
	carried most of the time, `share` of the way there from rest."""
	out = {}
	for side, s in [("L", 1.0), ("R", -1.0)]:
		out["UpperArm." + side] = turn("Z", -58.0 * s * share) @ turn("Y", -14.0 * s * share)
		out["LowerArm." + side] = turn("Y", -42.0 * s * share)
	return out


def hang(body, v, f, w, pins, grow, under=None, frames=46, settle=14, stiff=6.0, quality=6, clear=0.003):
	"""Lets the cloth `v`, `f` settle on the body while the arms come down, then
	takes the folds back to the rest pose through the same weights. `pins` (0 to
	1 a vertex) hold it to the body; `grow` is how much longer the cloth is cut
	than the shape it starts in (a share, a vertex), which is what folds it.
	`under` is what is worn beneath, (vertices, faces, weights)."""
	scene = bpy.context.scene
	scene.gravity = (0.0, -9.81, 0.0)
	scene.frame_start, scene.frame_end = 1, frames
	# Both follow the bones through shape keys, one every few frames.
	steps = 8
	arrive = frames - settle

	def animated(name, rest, faces, weights):
		ob = new_object(name, rest, faces)
		ob.shape_key_add(name="Basis")
		for s in range(1, steps + 1):
			key = ob.shape_key_add(name=f"s{s}")
			at = move(blend(pose_matrices(body, hang_pose(s / steps)), weights), rest)
			key.data.foreach_set("co", at.reshape(-1))
			when = [1 + (arrive - 1) * (s + d) / steps for d in (-1, 0, 1)]
			for frame, value in zip(when, (0.0, 1.0, 0.0 if s < steps else 1.0)):
				key.value = value
				key.keyframe_insert("value", frame=frame)
		action = ob.data.shape_keys.animation_data.action
		curves = action.fcurves if hasattr(action, "fcurves") else action.layers[0].strips[0].channelbags[0].fcurves
		for curve in curves:
			for point in curve.keyframe_points:
				point.interpolation = "LINEAR"
		return ob
	if under is None:
		skin = animated("skin", body.v, body.f, body.w)
	else:
		skin = animated("skin", np.vstack([body.v, under[0]]), np.vstack([body.f, under[1] + len(body.v)]),
				np.vstack([body.w, under[2]]))
	hit = skin.modifiers.new("hit", "COLLISION")
	skin.collision.thickness_outer = clear
	skin.collision.cloth_friction = 12.0
	cloth = animated("cloth", v, f, w)
	group = cloth.vertex_groups.new(name="pin")
	for i in np.nonzero(pins > 0.0)[0]:
		group.add([int(i)], float(pins[i]), "REPLACE")
	mod = cloth.modifiers.new("cloth", "CLOTH")
	s = mod.settings
	s.quality = quality
	s.mass = 0.35
	s.air_damping = 2.0
	s.tension_stiffness = s.compression_stiffness = 14.0
	s.shear_stiffness = 6.0
	s.bending_stiffness = stiff
	s.tension_damping = s.compression_damping = s.shear_damping = 12.0
	s.bending_damping = 1.0
	s.vertex_group_mass = "pin"
	s.pin_stiffness = 3.0
	most = float(np.max(grow))
	loose = cloth.vertex_groups.new(name="loose")
	for i in range(len(v)):
		loose.add([i], float(grow[i] / most), "REPLACE")
	s.vertex_group_shrink = "loose"
	s.shrink_min = 0.0
	s.shrink_max = -most
	mod.collision_settings.use_collision = True
	mod.collision_settings.distance_min = clear
	mod.collision_settings.collision_quality = 3
	mod.point_cache.frame_start, mod.point_cache.frame_end = 1, frames
	for frame in range(1, frames + 1):
		scene.frame_set(frame)
	deps = bpy.context.evaluated_depsgraph_get()
	posed, _ = mesh_arrays(cloth.evaluated_get(deps).to_mesh())
	back = np.linalg.inv(blend(pose_matrices(body, hang_pose(1.0)), w))
	bpy.data.objects.remove(cloth)
	bpy.data.objects.remove(skin)
	return move(back, posed)


# --- Pieces -----------------------------------------------------------------

# What a vertex is made of, kept in its colour's red (`character.gdshader`
# `modelled_look`): as made in the pack (hands), the cloth, its second colour,
# the undershirt, lining, boot leather, its second colour, rubber, metal, the
# trim colour, laces, reflective tape, ribbed knit, a trainer's pale sole and
# laces, its upper, its upper's second colour.
(PACK, CLOTH, SECOND, SHIRT, LINING, LEATHER, LEATHER2, RUBBER, METAL, TRIM, LACE, TAPE, RIB, SOLE, UPPER,
		UPPER2) = range(16)
# How far from its edge a point of plain cloth is said to be: no stitching.
FAR = 0.2


class Piece:
	"""A stretch of one material: vertices, faces, and for each vertex where it
	is along the nearest edge and how far in from it (metres), for stitching."""

	def __init__(self, v, f, kind, uv=None, w=None, n=None, lift=0.0):
		self.v = np.asarray(v, float)
		self.f = np.asarray(f, np.int64)
		self.kind = kind
		self.uv = np.tile([0.0, FAR], (len(self.v), 1)) if uv is None else np.asarray(uv, float)
		self.w = w
		self.n = normals_of(self.v, self.f) if n is None else n
		# How far over the cloth it sits when everything is pulled in.
		self.lift = lift
		# Under an armor frame it goes inside the cloth, out of sight: a
		# pocket pressed flat shows between the plates as torn scraps.
		self.sunk = False
		# The body's own skin keeps its place at rest and tangents.
		self.rest = None
		self.tangent = None
		# Moves as one, never bends (metal).
		self.stiff = kind == METAL


def joined(meshes):
	"""Several (vertices, faces) as one."""
	v, f, base = [], [], 0
	for a, b in meshes:
		v.append(a)
		f.append(np.asarray(b) + base)
		base += len(a)
	return np.vstack(v), np.vstack(f)


def tree_of(v, f):
	return BVHTree.FromPolygons(v.tolist(), f.tolist())


def patch(tree, ray, half, corner, thick, kind, puff=0.0, grid=(8, 8), sink=0.004, turn_in=0.0025, lift=0.002, outline=None, taut=8):
	"""A sewn-on piece, a rounded rectangle `half` (half width, half height, in
	metres) laid on the cloth `tree`. `ray(u, v)` gives a place to look from and
	a direction for a point of it; it lands on the cloth there. It stands `thick`
	off the cloth with its edge turned down into it, and `puff` more in the
	middle. `outline(u, v)` may bend a point of the rectangle."""
	hu, hv = half

	def lines(h, n):
		inner = np.linspace(-(h - turn_in * 2), h - turn_in * 2, n)
		return np.concatenate([[-h, -h + turn_in * 0.35], inner, [h - turn_in * 0.35, h]])
	us, vs = lines(hu, grid[0]), lines(hv, grid[1])
	pts, uv, reach = [], [], []
	for y in vs:
		for x in us:
			# Rounded corners.
			px, py = x, y
			ex, ey = abs(x) - (hu - corner), abs(y) - (hv - corner)
			if ex > 0 and ey > 0:
				m = max(ex, ey)
				k = m / np.hypot(ex, ey)
				px, py = np.sign(x) * (hu - corner + ex * k), np.sign(y) * (hv - corner + ey * k)
				edge = corner - m
			else:
				edge = min(hu - abs(x), hv - abs(y))
			along = y if hu - abs(x) < hv - abs(y) else x
			u, w = (px, py) if outline is None else outline(px, py)
			origin, way = ray(u, w)
			way = way / np.linalg.norm(way)
			hit, normal, _, _ = tree.ray_cast(Vector(origin), Vector(way))
			if hit is None:
				hit, normal, _, _ = tree.find_nearest(Vector(origin + way * 0.1))
			normal = np.array(normal)
			if normal @ way < 0 and np.linalg.norm(np.array(hit) - origin) > 0.4:
				normal = -normal
			high = thick * float(smoothstep(0.0, turn_in, edge)) - sink * (1.0 - float(smoothstep(0.0, turn_in * 0.8, edge)))
			mid = max(0.0, 1.0 - (x / hu) ** 2) * max(0.0, 1.0 - (y / hv) ** 2)
			pts.append((origin, way, high + puff * mid ** 0.6))
			reach.append((np.array(hit) - origin) @ way)
			uv.append((along, edge))
	n = len(us)
	# Stretched over the folds under it: never below one, smooth between.
	real = np.array(reach).reshape(len(vs), n)
	far = real.copy()
	for _ in range(taut):
		pad = np.pad(far, 1, mode="edge")
		far = np.maximum(real, (pad[:-2, 1:-1] + pad[2:, 1:-1] + pad[1:-1, :-2] + pad[1:-1, 2:] + 2 * far) / 6)
	base = np.array([p[0] + p[1] * d for p, d in zip(pts, far.reshape(-1))]).reshape(len(vs), n, 3)
	# The way it stands off the cloth, evened out over the piece.
	du = np.gradient(base, axis=1)
	dv = np.gradient(base, axis=0)
	out = np.cross(du, dv)
	out /= np.maximum(np.linalg.norm(out, axis=2, keepdims=True), 1e-9)
	ways = np.array([p[1] for p in pts]).reshape(len(vs), n, 3)
	flip = np.sign((out * ways).sum(2).mean()) or 1.0
	out = out * flip
	mean = out.reshape(-1, 3).mean(0)
	out = out * 0.6 + 0.4 * mean / max(np.linalg.norm(mean), 1e-9)
	out /= np.linalg.norm(out, axis=2, keepdims=True)
	v = base + out * np.array([p[2] for p in pts]).reshape(len(vs), n, 1)
	f = []
	for j in range(len(vs) - 1):
		for i in range(n - 1):
			a, b, c, d = j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i
			f += [(a, b, c), (a, c, d)] if flip > 0 else [(a, c, b), (a, d, c)]
	return Piece(v.reshape(-1, 3), f, kind, uv, lift=lift + min(thick + puff * 0.3, 0.004))


def strip(tree, rays, half, thick, kind, lift=0.004, stitch=False, sink=0.002):
	"""A ribbon `half` to each side of a line over the cloth `tree`, standing
	`thick` off it: piping, a stripe, a strap, a zip. `rays` are the line's
	(where from, which way), each landing on the cloth."""
	at, out = [], []
	for origin, way in rays:
		way = np.asarray(way, float) / np.linalg.norm(way)
		hit, normal, _, _ = tree.ray_cast(Vector(origin), Vector(way))
		if hit is None:
			hit, normal, _, _ = tree.find_nearest(Vector(np.asarray(origin) + way * 0.1))
		at.append(np.array(hit))
		out.append(np.array(normal))
	at, out = np.array(at), np.array(out)
	for _ in range(2):
		pad = np.vstack([out[:1], out, out[-1:]])
		out = pad[:-2] + 2 * pad[1:-1] + pad[2:]
		out /= np.linalg.norm(out, axis=1, keepdims=True)
		pad = np.vstack([at[:1], at, at[-1:]])
		even = (pad[:-2] + 2 * pad[1:-1] + pad[2:]) / 4
		# Drawn tight over a dip, never into a bump.
		at = at + out * np.maximum(((even - at) * out).sum(1, keepdims=True), 0.0)
	way = np.gradient(at, axis=0)
	side = np.cross(way, out)
	side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
	run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(at, axis=0), axis=1))])
	turned = min(0.0012, half * 0.3)
	across = [(-half, -sink), (-half + turned, thick), (0.0, thick), (half - turned, thick), (half, -sink)]
	v, uv, f = [], [], []
	for i in range(len(at)):
		for x, h in across:
			# Each side lies on the cloth under it, not only the middle.
			p = at[i] + side[i] * x
			under = tree.ray_cast(Vector(p + out[i] * 0.02), Vector(-out[i]), 0.035)[0]
			if under is not None:
				p = p + out[i] * max(0.0, (np.array(under) - p) @ out[i])
			v.append(p + out[i] * h)
			uv.append((run[i], half - abs(x) if stitch else FAR))
	m = len(across)
	for i in range(len(at) - 1):
		for k in range(m - 1):
			a, b = i * m + k, i * m + k + 1
			f += [(a, b, b + m), (a, b + m, a + m)]
	v, f = np.array(v), np.array(f)
	n = normals_of(v, f)
	if (n[2::m] * out).sum() < 0:
		f = f[:, ::-1]
	piece = Piece(v, f, kind, uv, lift=lift)
	piece.stiff = False
	return piece


def clear_of(tree, v, gap):
	"""The points moved out of the cloth `tree`, at least `gap` off it."""
	out = v.copy()
	for i, p in enumerate(v):
		at, normal, _, _ = tree.find_nearest(Vector(p))
		off = (p - np.array(at)) @ np.array(normal)
		if off < gap:
			out[i] = p + np.array(normal) * (gap - off)
	return out


def edge_loop(v, f, near):
	"""The open edge whose points are nearest where `near(point)` is least, in order."""
	count = {}
	for t in f:
		for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
			count[(min(a, b), max(a, b))] = count.get((min(a, b), max(a, b)), 0) + 1
	link = {}
	for (a, b), c in count.items():
		if c == 1:
			link.setdefault(a, []).append(b)
			link.setdefault(b, []).append(a)
	loops, left = [], set(link)
	while left:
		at = left.pop()
		loop = [at]
		while True:
			step = [o for o in link[loop[-1]] if o in left]
			if not step:
				break
			left.discard(step[0])
			loop.append(step[0])
		loops.append(loop)
	loops = [l for l in loops if len(l) > 12]
	return min(loops, key=lambda l: np.mean([near(v[i]) for i in l]))


def even_ring(points, axis, count, start, smooth=3):
	"""A closed ring through `points` at `count` even angles about `axis` (0 x,
	1 y), from the angle nearest direction `start`; smoothed."""
	across = [i for i in range(3) if i != axis]
	c = points.mean(0)
	rel = points - c
	ang = np.arctan2(rel[:, across[1]], rel[:, across[0]])
	order = np.argsort(ang)
	ang, pts = ang[order], points[order]
	ang = np.concatenate([ang - 2 * np.pi, ang, ang + 2 * np.pi])
	pts = np.vstack([pts, pts, pts])
	first = np.arctan2(start[across[1]], start[across[0]])
	at = (first + np.linspace(0, 2 * np.pi, count, endpoint=False) + np.pi) % (2 * np.pi) - np.pi
	out = np.stack([np.interp(at, ang, pts[:, k]) for k in range(3)], 1)
	for _ in range(smooth):
		out = (np.roll(out, 1, 0) + 2 * out + np.roll(out, -1, 0)) / 4
	return out


def band(ring, along, profile, kind, closed=True, lift=0.002, stitch=True, outward=None, lean=None):
	"""A band run round `ring`: `profile` is (how far along `along`, how far out)
	pairs, from its outer lower edge over the front to where it turns inside.
	`lean` tilts it to a body that narrows: how far each point of the ring moves
	per metre along."""
	n = len(ring)
	if lean is None:
		lean = np.zeros((n, 3))
	c = ring.mean(0)
	along = np.asarray(along, float)
	if outward is None:
		tangent = np.roll(ring, -1, 0) - np.roll(ring, 1, 0)
		outward = np.cross(tangent, along)
		outward /= np.maximum(np.linalg.norm(outward, axis=1, keepdims=True), 1e-9)
		if ((ring - c) * outward).sum() < 0:
			outward = -outward
	run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.roll(ring, -1, 0) - ring, axis=1))])
	profile = np.asarray(profile, float)
	reach = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(profile, axis=0), axis=1))])
	v, uv = [], []
	columns = n + 1 if closed else n
	for i in range(columns):
		j = i % n
		for k, (a, o) in enumerate(profile):
			v.append(ring[j] + (along + lean[j]) * a + outward[j] * o)
			uv.append((run[i], min(reach[k], reach[-1] - reach[k]) if stitch else FAR))
	m = len(profile)
	f = []
	for i in range(columns - 1):
		for k in range(m - 1):
			a, b, d, e = i * m + k, i * m + k + 1, (i + 1) * m + k, (i + 1) * m + k + 1
			f += [(a, b, e), (a, e, d)]
	v, f = np.array(v), np.array(f)
	# Facing out.
	mid = v[f].mean(1)
	face = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
	wide = int(np.argmax(np.linalg.norm(np.diff(profile, axis=0), axis=1) * (np.abs(np.diff(profile[:, 0])) > np.abs(np.diff(profile[:, 1])))
			* (profile[:-1, 1] >= profile[:, 1].max() - 0.004)))
	sample = [i * (m - 1) * 2 + wide * 2 for i in range(columns - 1)]
	if (face[sample] * outward[[i % n for i in range(columns - 1)]]).sum() < 0:
		f = f[:, ::-1]
	n_out = normals_of(v, f)
	if closed:
		both = n_out[:m] + n_out[-m:]
		both /= np.maximum(np.linalg.norm(both, axis=1, keepdims=True), 1e-9)
		n_out[:m] = n_out[-m:] = both
	return Piece(v, f, kind, uv, n=n_out, lift=lift)


def tube(path, radius, kind, sides=5, lift=0.004):
	"""A cord along `path`."""
	path = np.asarray(path, float)
	way = np.gradient(path, axis=0)
	way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
	v, f = [], []
	side = np.cross(way[0], [0.3, 0.9, 0.2])
	for p, d in zip(path, way):
		side = side - d * (side @ d)
		side /= np.linalg.norm(side)
		up = np.cross(d, side)
		for k in range(sides):
			a = 2 * np.pi * k / sides
			v.append(p + (side * np.cos(a) + up * np.sin(a)) * radius)
	for i in range(len(path) - 1):
		for k in range(sides):
			a, b = i * sides + k, i * sides + (k + 1) % sides
			f += [(a, b, b + sides), (a, b + sides, a + sides)]
	return Piece(v, f, kind, lift=lift)


def stud(at, way, radius, high, kind, sides=8, lift=0.005):
	"""A round stud or button standing `high` along `way`."""
	way = np.asarray(way, float) / np.linalg.norm(way)
	side = np.cross(way, [0.13, 0.98, 0.11])
	side /= np.linalg.norm(side)
	up = np.cross(way, side)
	v, f = [], []
	for r, h in [(radius, -0.001), (radius * 0.8, high)]:
		for k in range(sides):
			a = 2 * np.pi * k / sides
			v.append(at + (side * np.cos(a) + up * np.sin(a)) * r + way * h)
	for k in range(sides):
		a, b = k, (k + 1) % sides
		f += [(a, b, b + sides), (a, b + sides, a + sides)]
	for k in range(1, sides - 1):
		f.append((sides, sides + k, sides + k + 1))
	return Piece(v, f, kind, lift=lift)


def box(centre, axes, half, kind, lift=0.005):
	"""A small block with bevelled edges; `axes` its three directions."""
	v, f = [], []
	centre, half = np.asarray(centre, float), np.asarray(half, float)
	axes = np.asarray(axes, float)
	bev = min(half) * 0.45
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=2.0)
	for x in bm.verts:
		x.co = Vector((x.co.x * half[0], x.co.y * half[1], x.co.z * half[2]))
	bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=1, affect="EDGES")
	bmesh.ops.triangulate(bm, faces=bm.faces[:])
	# Flat faces: each its own corners.
	for t in bm.faces:
		f.append((len(v), len(v) + 1, len(v) + 2))
		v += [centre + np.array(x.co) @ axes for x in t.verts]
	bm.free()
	v = np.array(v)
	f = np.array(f)
	if np.linalg.det(axes) < 0:
		f = f[:, ::-1]
	return Piece(v, f, kind, lift=lift)


def thinned(v, f, target):
	"""The cloth in about `target` triangles, its normals still the fine one's."""
	ob = new_object("thin", v, f)
	fine = normals_of(v, f)
	tree = tree_of(v, f)
	mod = ob.modifiers.new("thin", "DECIMATE")
	mod.ratio = min(1.0, target / len(f))
	mod.use_collapse_triangulate = True
	apply_modifiers(ob)
	nv, nf = mesh_arrays(ob.data)
	bpy.data.objects.remove(ob)
	n = np.zeros_like(nv)
	for i, p in enumerate(nv):
		at, _, face, _ = tree.find_nearest(Vector(p))
		n[i] = barycentric(np.array(at), *v[f[face]]) @ fine[f[face]]
	n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
	return nv, nf, n


def kept(body, part, choose, kind):
	"""The triangles of one of the body's own parts whose middle `choose` picks."""
	a = body.parts[part]
	f = a["index"][:, ::-1]
	f = f[choose(a["v"][f].mean(1))]
	used, f = np.unique(f, return_inverse=True)
	piece = Piece(a["v"][used], f.reshape(-1, 3), kind, a["uv"][used], body.dense(a)[used], a["n"][used])
	piece.rest = a["rest"][used]
	piece.tangent = a["tangent"][used]
	return piece


def hull3(points):
	"""The convex hull of some points, as a solid."""
	bm = bmesh.new()
	for p in points:
		bm.verts.new(p)
	made = bmesh.ops.convex_hull(bm, input=bm.verts[:])
	spare = {g for g in made["geom_interior"] + made["geom_unused"] if isinstance(g, bmesh.types.BMVert)}
	bmesh.ops.delete(bm, geom=list(spare), context="VERTS")
	bmesh.ops.triangulate(bm, faces=bm.faces[:])
	bm.verts.index_update()
	v = np.array([x.co[:] for x in bm.verts])
	f = np.array([[x.index for x in t.verts] for t in bm.faces])
	bm.free()
	return v, f


def clip(v, f, n, level):
	"""The part of a mesh where `level` (a value a vertex) is above 0, cut along
	that line: (vertices, faces, normals, levels)."""
	pv, pn, pl, faces, cuts = list(v), list(n), list(level), [], {}

	def crossing(a, b):
		key = (min(a, b), max(a, b))
		if key not in cuts:
			t = pl[a] / (pl[a] - pl[b])
			cuts[key] = len(pv)
			pv.append(pv[a] + (pv[b] - pv[a]) * t)
			pn.append(pn[a] + (pn[b] - pn[a]) * t)
			pl.append(0.0)
		return cuts[key]
	for tri in f:
		poly = []
		for k in range(3):
			a, b = tri[k], tri[(k + 1) % 3]
			if level[a] >= 0:
				poly.append(a)
			if (level[a] >= 0) != (level[b] >= 0):
				poly.append(crossing(a, b))
		faces += [(poly[0], poly[k], poly[k + 1]) for k in range(1, len(poly) - 1)]
	used, faces = np.unique(np.array(faces), return_inverse=True)
	pv, pn, pl = np.array(pv)[used], np.array(pn)[used], np.maximum(np.array(pl)[used], 0.0)
	pn /= np.maximum(np.linalg.norm(pn, axis=1, keepdims=True), 1e-9)
	return pv, faces.reshape(-1, 3), pn, pl


# --- Finishing --------------------------------------------------------------

def follow(pieces, shell):
	"""Gives each piece the weights of the cloth `shell` (vertices, faces,
	weights) it is sewn to, so it never slides on it."""
	v, f, w = shell
	tree = tree_of(v, f)
	for piece in pieces:
		if piece.w is not None:
			continue
		out = np.zeros((len(piece.v), w.shape[1]))
		for i, p in enumerate(piece.v):
			at, _, face, _ = tree.find_nearest(Vector(p))
			out[i] = barycentric(np.array(at), *v[f[face]]) @ w[f[face]]
		piece.w = np.tile(out.mean(0), (len(out), 1)) if piece.stiff else out


def shade(body, pieces, rays=40, reach=0.16):
	"""How open each vertex is to the light, 0 to 1, in the pose the cloth was
	hung in: what darkens the folds and the places under flaps."""
	turns = pose_matrices(body, hang_pose(1.0))
	head = body.v[:, 1] > body.neck
	solids = [(move(blend(turns, body.w), body.v), body.f[head[body.f].all(1)])]
	posed = []
	for piece in pieces:
		m = blend(turns, piece.w)
		at = move(m, piece.v)
		n = np.einsum("ijk,ik->ij", m[:, :3, :3], piece.n)
		posed.append((at, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)))
		solids.append((at, piece.f))
	tree = tree_of(*joined(solids))
	rng = np.random.default_rng(3)
	ways = rng.normal(size=(rays, 3))
	ways /= np.linalg.norm(ways, axis=1, keepdims=True)
	for piece, (at, n) in zip(pieces, posed):
		open_ = np.zeros(len(at))
		for i in range(len(at)):
			d = ways + n[i] * 1.02
			d /= np.linalg.norm(d, axis=1, keepdims=True)
			start = Vector(at[i] + n[i] * 0.002)
			total = 0.0
			for way in d:
				hit = tree.ray_cast(start, Vector(way), reach)[3]
				total += 1.0 if hit is None else hit / reach
			open_[i] = total / rays
		piece.light = smooth_values(open_, piece.f, 1)


def pulled_in(body, piece, most):
	"""The piece drawn in toward the body, for what is worn over it: no point
	further off than `most(points)` (below 0 is inside it) and the piece's
	own lift, which is less where all of it is pressed."""
	if piece.rest is not None:
		return piece.v, piece.n
	near = np.zeros_like(piece.v)
	n = np.zeros_like(piece.v)
	for i, p in enumerate(piece.v):
		at, _, face, _ = body.tree.find_nearest(Vector(p))
		near[i] = at
		tri = body.f[face]
		n[i] = barycentric(np.array(at), *body.v[tri]) @ body.n[tri]
	n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
	off = piece.v - near
	far = np.linalg.norm(off, axis=1)
	inside = (off * n).sum(1) < 0
	way = np.where(((far > 1e-4) & ~inside)[:, None], off / np.maximum(far, 1e-9)[:, None], n)
	far = np.where(inside, -far, far)
	limit = most(piece.v)
	limit = limit + np.where(limit < 0, -0.012 if piece.sunk else piece.lift * 0.4, piece.lift)
	pressed = near + way * np.minimum(far, limit)[:, None]
	share = np.clip((far - limit) / 0.006, 0.0, 1.0)[:, None]
	bent = piece.n * (1.0 - share) + n * share
	return pressed, bent / np.maximum(np.linalg.norm(bent, axis=1, keepdims=True), 1e-9)


def write(folder, name, parts):
	"""`parts`: part name -> (pieces, {variant: most}). One surface a part."""
	info = {}
	with open(f"{folder}/{name}.bin", "wb") as raw:
		for part, (body, pieces, variants) in parts.items():
			out = {k: [] for k in ("v", "n", "uv", "rest", "color", "bones", "weights", "tangent", "index")}
			for variant in variants:
				out["v_" + variant], out["n_" + variant] = [], []
			base = 0
			for piece in pieces:
				count = len(piece.v)
				out["v"].append(piece.v)
				out["n"].append(piece.n)
				out["uv"].append(piece.uv)
				out["rest"].append(np.hstack([piece.v, np.zeros((count, 1))]) if piece.rest is None else piece.rest)
				out["color"].append(np.stack([np.full(count, (piece.kind + 0.5) / 16.0), piece.light, np.ones(count), np.ones(count)], 1))
				top = np.argsort(-piece.w, axis=1)[:, :4]
				w = np.take_along_axis(piece.w, top, 1)
				out["bones"].append(top)
				out["weights"].append(w / w.sum(1, keepdims=True))
				if piece.tangent is None:
					side = np.cross(piece.n, [0.12, 0.31, 0.94])
					side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-9)
					out["tangent"].append(np.hstack([side, np.ones((count, 1))]))
				else:
					out["tangent"].append(piece.tangent)
				# Godot winds faces the other way.
				out["index"].append(piece.f[:, ::-1] + base)
				for variant, most in variants.items():
					v, n = pulled_in(body, piece, most)
					out["v_" + variant].append(v)
					out["n_" + variant].append(n)
				base += count
			entry = {}
			for key, lists in out.items():
				data = np.vstack(lists).astype(np.int32 if key in ("bones", "index") else np.float32).tobytes()
				entry[key] = [raw.tell(), len(data)]
				raw.write(data)
			info[part] = entry
			print(f"{name} {part}: {base} vertices, {sum(len(p.f) for p in pieces)} triangles")
	with open(f"{folder}/{name}.json", "w") as f:
		json.dump(info, f)


def main():
	import bought
	import bought_last
	import bought_more
	import field
	import starter
	patterns = {"Field": field.make_all, **starter.OUTFITS, **bought.OUTFITS, **bought_more.OUTFITS, **bought_last.OUTFITS}
	args = sys.argv[1:]
	outfit = "Field"
	if "--outfit" in args:
		at = args.index("--outfit")
		outfit = args[at + 1]
		del args[at:at + 2]
	folder, builds = args[0], args[1:] or ["m", "f"]
	for build in builds:
		body = Body(folder, build)
		write(folder, f"{build}_{outfit.lower()}", patterns[outfit](body))


if __name__ == "__main__":
	# So `field` shares this module, not a second copy of it.
	sys.modules["make"] = sys.modules["__main__"]
	main()
