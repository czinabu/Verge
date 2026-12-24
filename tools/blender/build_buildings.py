"""Builds a world's buildings in Blender from code (`buildings/`), exports
them for the game and renders concept shots.

  tools/blender/run.sh tools/blender/build_buildings.py -- --world ashfront --out /tmp/b [--only block_95x160x101] [--export assets/buildings/ashfront] [--norender]

The list of buildings, each with its size in the game, comes from the game
itself: `buildings/<world>.json`, written by `game_buildings.gd` (run it
again after a world's layout changes; `tests/building_model_tests.gd` says
when a building has no model of its size). Each entry names its archetype
(`kind`, a module here), its file name and its sizes; the module's `build`
makes it.
"""

import json
import math
import os
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "buildings"))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import bkit  # noqa: E402
import block  # noqa: E402
import civic  # noqa: E402
import hall  # noqa: E402
import residence  # noqa: E402
import shed  # noqa: E402
import shopfront  # noqa: E402
import spire  # noqa: E402
import stack  # noqa: E402
import steel  # noqa: E402
import tower  # noqa: E402

KINDS = {"block": block, "civic": civic, "hall": hall, "residence": residence, "shed": shed, "shopfront": shopfront, "spire": spire, "stack": stack, "steel": steel,
		"tower": tower}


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


def make(entry: dict):
	builder = KINDS[entry["kind"]].build
	params = dict(entry)
	params.pop("kind")
	name = params.pop("file")
	# Each building's own wear (which windows are lit or blown out, where
	# its parapet fell) is seeded by its name, so a rebuild is the same.
	params.setdefault("seed", zlib.crc32(name.encode()))
	return builder(name, **params)


def studio(obj, out_png: str, size: int = 900) -> None:
	scene = bpy.context.scene
	scene.render.engine = "CYCLES"
	scene.cycles.samples = 24
	scene.cycles.device = "CPU"
	scene.render.resolution_x = size * 16 // 10
	scene.render.resolution_y = size
	scene.view_settings.view_transform = "AgX"
	world = bpy.data.worlds.new("w") if scene.world is None else scene.world
	scene.world = world
	world.use_nodes = True
	world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.22, 0.12, 1.0)
	world.node_tree.nodes["Background"].inputs[1].default_value = 0.5
	sun_data = bpy.data.lights.new("sun", "SUN")
	sun_data.energy = 3.0
	sun_data.color = (1.0, 0.7, 0.5)
	sun = bpy.data.objects.new("sun", sun_data)
	sun.rotation_euler = (math.radians(50), 0, math.radians(35))
	scene.collection.objects.link(sun)
	# Ground.
	bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, 0))
	ground = bpy.context.active_object
	gm = bpy.data.materials.new("ground")
	gm.use_nodes = True
	gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.12, 0.08, 0.06, 1)
	ground.data.materials.append(gm)
	dims = obj.dimensions
	reach = max(dims.x, dims.y, dims.z)
	cam_data = bpy.data.cameras.new("cam")
	cam_data.lens = 30
	cam = bpy.data.objects.new("cam", cam_data)
	scene.collection.objects.link(cam)
	centre = Vector((0, 0, dims.z * 0.4))
	cam.location = centre + Vector((-0.9, -1.25, 0.55)).normalized() * reach * 1.9
	cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
	scene.camera = cam
	scene.render.filepath = out_png
	bpy.ops.render.render(write_still=True)
	for o in (sun, ground, cam):
		bpy.data.objects.remove(o, do_unlink=True)


def main() -> None:
	a = args()
	world = a.get("world", "ashfront")
	with open(os.path.join(HERE, "buildings", world + ".json")) as f:
		entries = json.load(f)["buildings"]
	only = set(str(a["only"]).split(",")) if "only" in a else None
	report = []
	for entry in entries:
		if only and entry["file"] not in only and entry["kind"] not in only:
			continue
		bkit.clear()
		obj = make(entry)
		st = bkit.stats(obj)
		report.append(st)
		print("%-32s %6d tris  %s" % (st["name"], st["tris"], ",".join(st["materials"])))
		if "export" in a:
			os.makedirs(a["export"], exist_ok=True)
			bkit.export([obj], os.path.join(a["export"], entry["file"] + ".glb"))
		if "out" in a and "norender" not in a:
			os.makedirs(a["out"], exist_ok=True)
			studio(obj, os.path.join(a["out"], entry["file"] + ".png"), int(a.get("size", 700)))
	if "out" in a:
		with open(os.path.join(a["out"], "report.json"), "w") as f:
			json.dump(report, f, indent=1)


main()
