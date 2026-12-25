"""Builds Verge's own gun models from `tools/blender/guns/<gun>.py`, prints
their fit numbers, exports them and renders concept shots.

  tools/blender/run.sh tools/blender/build_guns.py -- --guns carbine,pistol --out /tmp/guns [--export assets/weapons/verge] [--norender]
  tools/blender/run.sh tools/blender/build_guns.py -- --attachments all --out /tmp/guns [--export assets/weapons/verge/attachments]

`--attachments` builds the attachments instead (`guns/attachments.py`, all or
a comma list), each exported as `Verge_Att_<model>.glb`, the name the game
looks for.
"""

import importlib
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "guns"))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import gunkit  # noqa: E402
import gunskin  # noqa: E402
import vb  # noqa: E402


def studio() -> None:
	"""A dark studio for a hero shot: a soft key, a rim and a floor fading to
	black."""
	scene = bpy.context.scene
	world = bpy.data.worlds.new("World")
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.06, 0.065, 0.075, 1)
	world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
	scene.world = world
	for name, kind, energy, loc, size in (("Key", "AREA", 14.0, (0.3, -0.9, 0.7), 0.8),
			("Rim", "AREA", 12.0, (0.5, 0.9, 0.5), 0.6), ("Top", "AREA", 6.0, (0.4, 0.0, 1.2), 1.0)):
		light = bpy.data.objects.new(name, bpy.data.lights.new(name, kind))
		light.data.energy = energy
		light.data.size = size
		light.location = loc
		light.rotation_euler = (Vector((0.4, 0, 0)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
		scene.collection.objects.link(light)
	scene.render.engine = "CYCLES"
	scene.cycles.device = "CPU"
	scene.cycles.samples = 48
	scene.cycles.use_denoising = True
	scene.view_settings.view_transform = "AgX"
	scene.view_settings.look = "AgX - Medium High Contrast"


SHOTS = {
	# name: camera from, looking at, lens, ortho scale (0 = perspective)
	"side_right": (Vector((0.4, -2.0, 0.0)), Vector((0.4, 0, -0.01)), 0, 0.92),
	"side_left": (Vector((0.4, 2.0, 0.0)), Vector((0.4, 0, -0.01)), 0, 0.92),
	"three_quarter": (Vector((1.25, -0.85, 0.42)), Vector((0.4, 0, -0.01)), 50, 0),
	"rear_quarter": (Vector((-0.45, 0.75, 0.32)), Vector((0.36, 0, 0.0)), 50, 0),
}


def render(root, out_dir: str, size: int, length: float) -> list:
	scene = bpy.context.scene
	cam = vb.camera("Cam")
	paths = []
	mid = length / 2
	# Frame the whole gun: a pistol's grip hangs well below its bore.
	zs = [(o.matrix_world @ Vector(c)).z for o in root.children_recursive if o.type == "MESH" and not o.hide_render
			for c in o.bound_box]
	zc = (min(zs) + max(zs)) / 2 if zs else 0.0
	for name, (at, target, lens, ortho) in SHOTS.items():
		k = length / 0.8
		at = Vector((mid + (at.x - 0.4) * k, at.y * k, at.z * k))
		target = Vector((mid + (target.x - 0.4) * k, target.y, target.z + zc))
		at.z += zc
		if ortho > 0:
			cam.data.type = "ORTHO"
			cam.data.ortho_scale = max(ortho * k, (max(zs) - min(zs)) * 2.2 if zs else 0.0)
		else:
			cam.data.type = "PERSP"
			cam.data.lens = lens
		vb.aim(cam, at, target)
		scene.render.resolution_x = size
		scene.render.resolution_y = int(size * 0.56)
		path = os.path.join(out_dir, "%s_%s.png" % (root.name, name))
		scene.render.filepath = path
		bpy.ops.render.render(write_still=True)
		paths.append(path)
	return paths


def fit(root, names: list) -> None:
	"""Hangs attachments on a built gun at its mount markers, folding its
	irons away under an optic, the way the game fits them."""
	import attachments
	marks = {o.name.split(".")[0]: o for o in root.children if o.type == "EMPTY"}
	gun_root = root
	for name in names:
		build, mount = attachments.ALL[name]
		att = build()
		if mount not in marks:
			for o in list(att.children_recursive) + [att]:
				bpy.data.objects.remove(o)
			continue
		att.matrix_world = Matrix.Translation(marks[mount].matrix_world.translation)
		if mount == "Mag" and "MagWell" in marks:
			# Raked the way the gun's own magazine goes in: the well's +Y
			# (gun space) is Blender's marker +Z after `EMPTY_FIX`.
			up = (marks["MagWell"].matrix_world.to_3x3() @ gunkit.EMPTY_FIX.to_3x3().transposed() @ Vector((0, 1, 0)))
			att.matrix_world = Matrix.Translation(marks[mount].matrix_world.translation) @ \
					Vector((0, 0, 1)).rotation_difference(up.normalized()).to_matrix().to_4x4()
		fold = {"Optic": "Iron", "Mag": "Magazine"}.get(mount)
		if fold:
			for o in gun_root.children:
				if o.name.startswith(fold):
					o.hide_render = True


def build_attachments(a: dict, out: str) -> None:
	import attachments
	names = list(attachments.ALL) if a["attachments"] == "all" else str(a["attachments"]).split(",")
	for name in names:
		vb.fresh()
		root = attachments.ALL[name][0]()
		bpy.context.view_layer.update()
		if "export" in a:
			os.makedirs(a["export"], exist_ok=True)
			gunskin.dress(root, "Verge_Att_%s" % name, a["export"], 256)
			gunkit.export(os.path.join(a["export"], "Verge_Att_%s.glb" % name))
		if not a.get("norender"):
			studio()
			zs = [(o.matrix_world @ Vector(c)).z for o in root.children_recursive if o.type == "MESH" for c in o.bound_box]
			xs = [(o.matrix_world @ Vector(c)).x for o in root.children_recursive if o.type == "MESH" for c in o.bound_box]
			size = max(max(xs) - min(xs), (max(zs) - min(zs)) * 1.6)
			centre = Vector(((max(xs) + min(xs)) / 2, 0.0, (max(zs) + min(zs)) / 2))
			cam = vb.camera("Cam")
			cam.data.lens = 50
			vb.aim(cam, centre + Vector((0.9, -1.0, 0.55)) * size * 1.3, centre)
			scene = bpy.context.scene
			scene.render.resolution_x = int(a.get("size", 640))
			scene.render.resolution_y = int(int(a.get("size", 640)) * 0.75)
			scene.render.filepath = os.path.join(out, "att_%s.png" % name)
			bpy.ops.render.render(write_still=True)


def main() -> None:
	a = vb.args()
	out = a.get("out", "/tmp/guns")
	os.makedirs(out, exist_ok=True)
	if "attachments" in a:
		build_attachments(a, out)
		return
	report = {}
	for gun in str(a.get("guns", "carbine")).split(","):
		vb.fresh()
		spec = importlib.import_module(gun)
		root = spec.build()
		bpy.context.view_layer.update()
		m = gunkit.measures(root)
		report[gun] = m
		print("FIT", gun, json.dumps(m))
		if "export" in a:
			os.makedirs(a["export"], exist_ok=True)
			gunskin.dress(root, spec.NAME, a["export"], getattr(spec, "ATLAS", 1024), getattr(spec, "MARKINGS", []))
			gunkit.export(os.path.join(a["export"], spec.NAME + ".glb"))
		bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, spec.NAME + ".blend"))
		if not a.get("norender"):
			studio()
			render(root, out, int(a.get("size", 1280)), m["length"])
			# `--fit reflex+vertical_grip,scope+compensator`: each set fitted
			# in turn, rendered as <gun>_<n>.
			for i, names in enumerate(str(a.get("fit", "")).split(",") if a.get("fit") else []):
				old = [o for o in bpy.data.objects if o.name.startswith("Att_")]
				for o in [c for r in old for c in r.children_recursive] + old:
					bpy.data.objects.remove(o)
				for o in root.children:
					o.hide_render = o.type == "EMPTY" or o.name.endswith(("_cut", "_slot", "_bore"))
				fit(root, names.split("+"))
				root.name = "%s_fit%d" % (spec.NAME, i + 1)
				render(root, out, int(a.get("size", 1280)), m["length"])
				root.name = spec.NAME
	with open(os.path.join(out, "fit.json"), "w") as f:
		json.dump(report, f, indent=1)


if __name__ == "__main__":
	main()
