"""Verge's melee weapons, built in Blender round the game's hand.

Each weapon stands along +Z from its foot (the pommel) at z = 0, its
striking face or edge toward +X, its flat across Y, in metres at the size
it is in the game (`Look.MELEE_MODELS` scales it to the table's length;
the sword is built at the scrap blade's 0.7 m and scaled for the longer
blades). Exported as glTF it stands along +Y with its face toward +X
(`MELEE_MODELS` face `Vector3(1, 0, 0)`).

`Look` finds the handle by its shape (`Look._measure_handle`: the first
slice clearly wider than everything below it ends the handle), so every
handle is plain up to its guard or head, and any ring on it stays inside
the pommel's width. Where the hand closes follows from that: under the
guard on a short handle, a hand's width up from the foot on a long haft;
each model puts its guard where the old pack model's hand was, so the
hand-keyed clips and holds keep their reach. A folding blade
(`Look._tech_melee` mode "blade") folds every part that starts near the
blade, so its guard is one object with its pommel, which starts at the
foot.

Three materials (gunkit's "Edge", "Fitting", "Wrap"): `Look._tech_melee`
dresses them by lightness, the edge in the weapon's energy colour. A blade
is ground: `ground` thins it toward the sides that cut, and `CUTS` keeps
those lines, so the energy runs along the true edge whatever its curve.
`--export` also bakes each weapon's atlas, `<name>_Wear.png` (`skin`), the
way the guns' is (`gunskin.py`): red near a corner, green open to the air,
blue how near the cutting edge (1 on it, 0 from `CUT_REACH` away).

  tools/blender/run.sh tools/blender/melee.py -- [--only sword,axe] --export assets/weapons/verge/melee [--out <dir>]
"""

import math
import os
import sys

import bpy  # noqa: I001 (bpy first: it provides bmesh)
import bmesh
import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import gunkit as k  # noqa: E402
import gunskin  # noqa: E402
import vb  # noqa: E402


def rod(name: str, radius: float, z0: float, z1: float, mat: str, sides: int = 8, x: float = 0.0,
		taper: float = 1.0, squash: float = 1.0, bevel: float = 0.0012) -> bpy.types.Object:
	"""A bar standing along Z, `sides` faceted (a flat toward +X), `squash`
	times as thick across Y as across X; `taper` scales its top."""
	bm = bmesh.new()
	pts = [(radius * math.cos(2 * math.pi * i / sides + math.pi / sides),
			radius * squash * math.sin(2 * math.pi * i / sides + math.pi / sides)) for i in range(sides)]
	a = [bm.verts.new((x + px, py, z0)) for px, py in pts]
	b = [bm.verts.new((x + px * taper, py * taper, z1)) for px, py in pts]
	bm.faces.new(list(reversed(a)))
	bm.faces.new(b)
	for i in range(sides):
		j = (i + 1) % sides
		bm.faces.new((a[i], a[j], b[j], b[i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	return k._finish(k._new_obj(name, bm), mat, bevel, 1, 50.0)


## Metres from the cutting edge where the atlas's blue runs out. Keep it in
## step with `melee.gdshader`.
CUT_REACH = 0.012
## Each ground part's cutting lines, by object name: pairs of (x, z) points.
CUTS = {}
## Boxes (low and high corner) whose insides are lit whole, by object name: a
## hammer's vents, which has no edge to light.
LIT = {}


def ground(name: str, outline: list, cuts: list, thick: float, grind: float, mat: str = "Edge",
		holes: list = ()) -> bpy.types.Object:
	"""A flat blade from its outline ((x, z) points), ground to an edge along
	the sides in `cuts` (side i runs from point i to the next): the full
	thickness stops `grind` metres short of them. The rest is only broken at
	its corners."""
	n = len(outline)
	turn = sum(outline[i][0] * outline[(i + 1) % n][1] - outline[(i + 1) % n][0] * outline[i][1] for i in range(n))
	inward = 1.0 if turn > 0.0 else -1.0
	lines = []
	for i in range(n):
		(x0, z0), (x1, z1) = outline[i], outline[(i + 1) % n]
		length = math.hypot(x1 - x0, z1 - z0)
		dx, dz = (x1 - x0) / length, (z1 - z0) / length
		off = grind if i in cuts else 0.0007
		lines.append((x0 - dz * inward * off, z0 + dx * inward * off, dx, dz))
	inner = []
	for i in range(n):
		ax, az, adx, adz = lines[i - 1]
		bx, bz, bdx, bdz = lines[i]
		det = adx * bdz - adz * bdx
		if abs(det) < 0.02:
			inner.append(((ax + bx) / 2 if i == 0 else bx, bz))
			continue
		t = ((bx - ax) * bdz - (bz - az) * bdx) / det
		inner.append((ax + adx * t, az + adz * t))
	bm = bmesh.new()
	rims, flats = [], []
	for s in (-1.0, 1.0):
		half = [0.0003 if (i in cuts or (i - 1) % n in cuts) else thick / 2 - 0.0007 for i in range(n)]
		rims.append([bm.verts.new((x, s * half[i], z)) for i, (x, z) in enumerate(outline)])
		flats.append([bm.verts.new((x, s * thick / 2, z)) for x, z in inner])
	for s in range(2):
		bm.faces.new(flats[s])
		for i in range(n):
			j = (i + 1) % n
			bm.faces.new((rims[s][i], rims[s][j], flats[s][j], flats[s][i]))
	for i in range(n):
		j = (i + 1) % n
		bm.faces.new((rims[0][i], rims[0][j], rims[1][j], rims[1][i]))
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	obj = k._new_obj(name, bm)
	for hole in holes:
		k._cut(obj, hole, thick, 0.0)
	k._finish(obj, mat, 0.0, 1)
	for e in obj.data.edges:
		e.use_edge_sharp = False
	bm = bmesh.new()
	bm.from_mesh(obj.data)
	for e in bm.edges:
		e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0.0) < math.radians(9.0)
	bm.to_mesh(obj.data)
	bm.free()
	CUTS[name] = [(outline[i], outline[(i + 1) % n]) for i in cuts]
	return obj


def skin(root, name: str, out_dir: str, size: int = 1024) -> None:
	"""Unwraps the weapon's parts into one atlas and bakes
	`<out_dir>/<name>_Wear.png`. The parts stay apart: the game folds, grips
	and dresses them by where each starts."""
	graph = bpy.context.evaluated_depsgraph_get()
	objs = [o for o in root.children_recursive if o.type == "MESH"]
	corners = []
	for o in objs:
		corners.append(gunskin._corners(o))
		mesh = bpy.data.meshes.new_from_object(o.evaluated_get(graph), preserve_all_data_layers=True, depsgraph=graph)
		o.modifiers.clear()
		o.data = mesh
		while mesh.uv_layers:
			mesh.uv_layers.remove(mesh.uv_layers[0])
	gunskin._unwrap(objs, size)

	def near_edge(part, at, _facing):
		out = np.zeros(part.shape, dtype=np.float32)
		for index, o in enumerate(objs):
			mine = part == index
			for a, b in CUTS.get(o.name.split(".")[0], []):
				p = at[mine][:, [0, 2]]
				a, d = np.array(a), np.array(b) - np.array(a)
				t = np.clip(((p - a) @ d) / (d @ d), 0.0, 1.0)
				far = np.linalg.norm(p - (a + t[:, None] * d), axis=1)
				out[mine] = np.maximum(out[mine], 1.0 - far / CUT_REACH)
			for lo, hi in LIT.get(o.name.split(".")[0], []):
				out[mine] = np.maximum(out[mine], ((at[mine] > lo) & (at[mine] < hi)).all(1))
		return np.clip(out, 0.0, 1.0)

	gunskin._atlas(objs, corners, size, near_edge, os.path.join(out_dir, name + "_Wear.png"))


def join(name: str, objs: list) -> bpy.types.Object:
	"""Joins parts of one material into one object (modifiers applied), so a
	fold or a handle search sees them as one piece."""
	bpy.ops.object.select_all(action="DESELECT")
	for o in objs:
		o.select_set(True)
		bpy.context.view_layer.objects.active = o
		for m in list(o.modifiers):
			bpy.ops.object.modifier_apply(modifier=m.name)
	bpy.context.view_layer.objects.active = objs[0]
	bpy.ops.object.join()
	objs[0].name = name
	objs[0].data.name = name
	return objs[0]


# ------------------------------------------------------------------ weapons

def sword():
	"""The sword (scrap blade 0.7 m, hookblade 0.9, the plain blade 1.15): a
	straight double edge with a tanto point and a slotted fuller, a swept
	cross-guard, a ribbed grip and a hex pommel."""
	root = k.begin("Verge_Sword")
	g = 0.18    # the guard's foot: the hand closes a palm's width under it
	pommel = rod("Pommel", 0.0205, 0.0, 0.022, "Fitting", sides=6, taper=0.82)
	guard = k.side("Guard", [(-0.05, g + 0.012), (-0.034, g), (0.034, g), (0.05, g + 0.012), (0.044, g + 0.02),
			(0.016, g + 0.016), (-0.016, g + 0.016), (-0.044, g + 0.02)], 0.026, "Fitting", bevel=0.002)
	collar = rod("Collar", 0.0135, g + 0.014, g + 0.036, "Fitting", sides=8, squash=0.75, taper=0.9)
	join("Hilt", [pommel, guard, collar])
	rod("Grip", 0.0148, 0.02, g, "Wrap", sides=8, squash=0.85)
	for i, z in enumerate((0.05, 0.085, 0.12, 0.152)):
		rod("Rib%d" % i, 0.0162, z, z + 0.008, "Wrap", sides=8, squash=0.85)
	b0 = g + 0.03
	ground("Blade", [(-0.021, b0), (0.021, b0), (0.019, 0.6), (0.008, 0.7), (-0.019, 0.655)], [1, 2, 3, 4], 0.0075, 0.0105,
			holes=[[(-0.004, b0 + 0.04), (0.004, b0 + 0.04), (0.004, 0.5), (-0.004, 0.49)]])
	return root


def arc_blade():
	"""The Arc Blade (1.28 m, held at the hilt with both hands): a long
	single edge on the outside of a gentle curve, a squared guard and a
	28 cm wrapped handle, room for two fists with a palm between them."""
	root = k.begin("Verge_ArcBlade")
	g = 0.279
	cap = rod("Cap", 0.019, 0.0, 0.02, "Fitting", sides=8, squash=0.8, taper=0.85)
	guard = k.side("Guard", [(-0.034, g), (0.04, g), (0.046, g + 0.006), (0.04, g + 0.013), (-0.034, g + 0.013),
			(-0.04, g + 0.006)], 0.046, "Fitting", bevel=0.002)
	collar = rod("Collar", 0.0145, g + 0.012, g + 0.03, "Fitting", sides=8, squash=0.7)
	join("Hilt", [cap, guard, collar])
	rod("Handle", 0.0175, 0.018, g, "Wrap", sides=8, squash=0.85)
	for i in range(8):
		z = 0.04 + i * 0.03
		rod("Bind%d" % i, 0.018, z, z + 0.012, "Wrap", sides=4, squash=0.85)
	# The blade: its middle line bows back (toward -X) as it rises, so the
	# edge (+X) runs round the outside of the curve; the point sweeps up
	# from the edge to the back.
	b0, top = g + 0.024, 1.28
	steps = 16
	spine, edge = [], []
	for i in range(steps + 1):
		u = i / steps
		z = b0 + (top - b0 - 0.07) * u
		mid = -0.075 * u * u
		half = 0.017 - 0.003 * u
		spine.append((mid - half, z))
		edge.append((mid + half, z))
	tip_x = -0.075 - 0.02
	point = [(edge[-1][0] - 0.004, top - 0.04), (edge[-1][0] - 0.016, top - 0.012), (tip_x, top)]
	# The edge and the point cut; the back stays thick.
	ground("Blade", edge + point + list(reversed(spine)), list(range(len(edge) + 2)), 0.0075, 0.014)
	return root


def knife():
	"""The Gutter Knife (0.5 m): a clip point with a sawback spine, a short
	guard and a ribbed grip with a skull-crusher pommel."""
	root = k.begin("Verge_Knife")
	g = 0.195
	pommel = rod("Pommel", 0.019, 0.0, 0.022, "Fitting", sides=6, squash=0.8, taper=0.8)
	guard = k.side("Guard", [(-0.03, g), (0.036, g), (0.04, g + 0.008), (0.03, g + 0.015), (-0.026, g + 0.015),
			(-0.034, g + 0.007)], 0.024, "Fitting", bevel=0.0015)
	join("Hilt", [pommel, guard])
	rod("Grip", 0.0142, 0.02, g, "Wrap", sides=8, squash=0.8)
	for i, z in enumerate((0.06, 0.1, 0.14)):
		rod("Rib%d" % i, 0.0156, z, z + 0.01, "Wrap", sides=8, squash=0.8)
	b0 = g + 0.012
	spine = [(-0.014, b0)]
	z = 0.24
	while z < 0.33:
		spine += [(-0.014, z), (-0.019, z + 0.008), (-0.014, z + 0.016)]
		z += 0.018
	spine += [(-0.014, 0.42), (-0.004, 0.5)]
	edge = [(0.022, b0), (0.024, 0.36), (0.021, 0.42), (0.012, 0.465)]
	outline = spine + list(reversed(edge))
	ground("Blade", outline, list(range(len(spine) - 1, len(outline) - 1)), 0.0065, 0.015)
	return root


def axe():
	"""The Splitter Axe (0.95 m, one hand): a bearded bit on a forged
	socket with a back spike, on a metal haft wrapped past
	where the hand closes (0.26 m up, `Look.MELEE_MODELS`)."""
	root = k.begin("Verge_Axe")
	rod("Pommel", 0.0225, 0.0, 0.03, "Fitting", sides=8, squash=0.85, taper=0.8)
	rod("Grip", 0.0165, 0.025, 0.4, "Wrap", sides=8, squash=0.85)
	rod("Haft", 0.015, 0.4, 0.94, "Fitting", sides=8, squash=0.85, taper=0.92)
	rod("Ring", 0.0182, 0.4, 0.412, "Fitting", sides=8, squash=0.85)
	k.side("Socket", [(-0.03, 0.79), (0.03, 0.79), (0.034, 0.93), (-0.032, 0.93)], 0.034, "Fitting", bevel=0.003)
	k.side("Spike", [(-0.03, 0.835), (-0.096, 0.866), (-0.03, 0.895)], 0.016, "Fitting", bevel=0.002)
	ground("Bit", [(0.02, 0.90), (0.07, 0.91), (0.14, 0.95), (0.16, 0.87), (0.15, 0.76), (0.12, 0.725), (0.085, 0.75),
			(0.045, 0.82), (0.02, 0.82)], [2, 3, 4], 0.011, 0.022, holes=[[(0.06, 0.845), (0.09, 0.86), (0.085, 0.885), (0.058, 0.875)]])
	return root


def hammer():
	"""The Breaker Hammer (1.27 m, both hands): a long haft with a wrapped
	grip and langets, and a heavy breaching head with a flat face toward
	+X and vents down its sides."""
	root = k.begin("Verge_Hammer")
	rod("Pommel", 0.027, 0.0, 0.035, "Fitting", sides=8, squash=0.85, taper=0.82)
	rod("Grip", 0.0195, 0.03, 0.58, "Wrap", sides=8, squash=0.85)
	rod("Haft", 0.018, 0.58, 1.09, "Fitting", sides=8, squash=0.85)
	for i, z in enumerate((0.58, 0.74)):
		rod("Band%d" % i, 0.022, z, z + 0.014, "Fitting", sides=8, squash=0.85)
	for s in (-1.0, 1.0):
		k.side("Langet" + ("L" if s > 0 else "R"), [(-0.012, 0.96), (0.012, 0.96), (0.016, 1.08), (-0.016, 1.08)],
				0.006, "Fitting", y=s * 0.019, bevel=0.0015)
	head = k.side("Head", [(-0.1, 1.08), (0.09, 1.08), (0.11, 1.1), (0.11, 1.25), (0.09, 1.27), (-0.1, 1.27),
			(-0.115, 1.25), (-0.115, 1.1)], 0.1, "Edge", bevel=0.008, segments=2)
	for z in (1.12, 1.16, 1.2):
		k.cut_box(head, (-0.07, -0.06, z), (0.05, -0.045, z + 0.02))
		k.cut_box(head, (-0.07, 0.045, z), (0.05, 0.06, z + 0.02))
		# Only the vents' floors, 5 mm down.
		LIT.setdefault("Head", []).append(((-0.071, -0.0455, z - 0.001), (0.051, 0.0455, z + 0.021)))
	k.side("Face", [(0.108, 1.095), (0.124, 1.105), (0.124, 1.245), (0.108, 1.255)], 0.092, "Fitting", bevel=0.004)
	k.side("Back", [(-0.113, 1.11), (-0.13, 1.12), (-0.13, 1.23), (-0.113, 1.24)], 0.07, "Fitting", bevel=0.004)
	return root


MODELS = {"sword": sword, "arc_blade": arc_blade, "knife": knife, "axe": axe, "hammer": hammer}


def main() -> None:
	a = vb.args()
	only = str(a.get("only", "")).split(",") if a.get("only") else list(MODELS)
	for name in only:
		vb.fresh()
		CUTS.clear()
		LIT.clear()
		root = MODELS[name]()
		bpy.context.view_layer.update()
		zs = [(o.matrix_world @ v.co).z for o in root.children_recursive if o.type == "MESH" for v in o.data.vertices]
		print("BUILT", root.name, "height %.3f" % (max(zs) - min(zs)))
		if "export" in a:
			os.makedirs(a["export"], exist_ok=True)
			skin(root, root.name, a["export"])
			k.export(os.path.join(a["export"], root.name + ".glb"))
		if "out" in a:
			os.makedirs(a["out"], exist_ok=True)
			bpy.ops.wm.save_as_mainfile(filepath=os.path.join(a["out"], root.name + ".blend"))


if __name__ == "__main__":
	main()
