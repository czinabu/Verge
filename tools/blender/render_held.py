"""Renders a gun held the way the game holds it: the pose, the gun's place and
the first-person camera come from the game (`tools/gun_fit`, `--dump`), so
the shots show exactly what the game poses, rendered in Blender.

  godot --headless --path . res://tools/gun_fit/gun_fit.tscn -- --guns rifle_carbine --dump /tmp/held
  tools/blender/run.sh tools/blender/render_held.py -- --dump /tmp/held --out /tmp/held/png [--views eyes,side,close]
"""

import glob
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import vb  # noqa: E402

## Godot (Y up) to Blender (Z up).
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def xf(a: list) -> Matrix:
	m = Matrix.Identity(4)
	for col in range(3):
		for row in range(3):
			m[row][col] = a[col * 3 + row]
	m[0][3], m[1][3], m[2][3] = a[9], a[10], a[11]
	return m


def pose_body(arm, data: dict) -> None:
	"""Puts every bone where the game posed it, parents first."""
	arm.matrix_world = C @ xf(data["skeleton"]) @ C.inverted()
	bpy.context.view_layer.update()
	bones = data["bones"]
	order = sorted(arm.pose.bones, key=lambda b: len(b.parent_recursive))
	for pb in order:
		g = bones.get(pb.name)
		if g is None:
			continue
		rest_b = pb.bone.matrix_local
		m = C @ xf(g["pose"]) @ xf(g["rest"]).inverted() @ C.inverted() @ rest_b
		pb.matrix = m
		bpy.context.view_layer.update()


def place_gun(data: dict):
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=data["gun_file"])
	new = [o for o in bpy.data.objects if o not in before]
	roots = [o for o in new if o.parent is None]
	root = roots[0]
	root.matrix_world = C @ xf(data["gun_xf"]) @ C.inverted()
	for o in new:
		if o.name.split(".")[0] in data.get("hidden", []):
			o.hide_render = True
	return root


def views(data: dict, arm) -> dict:
	"""The game's first-person camera, and cameras round the body: the gun
	side, a close look at the hands and the front."""
	actor = C @ xf(data["actor"]) @ C.inverted()
	head = (arm.matrix_world @ arm.pose.bones["Head"].matrix).translation
	fwd = (actor.to_3x3() @ Vector((0, 1, 0))).normalized()  # Godot -Z is Blender +Y
	right = (actor.to_3x3() @ Vector((1, 0, 0))).normalized()
	up = Vector((0, 0, 1))
	chest = head - up * 0.3
	return {
		# A camera looks down its own -Z with +Y up in both programs, so its
		# own axes are kept: only the world turns.
		"eyes": ("cam", C @ xf(data["camera"]), data["fov"]),
		"side": ("look", chest + right * 1.7 + fwd * 0.35 + up * 0.05, chest + fwd * 0.3, 32.0),
		"close": ("look", chest + right * 0.75 + fwd * 0.75 + up * 0.35, chest + fwd * 0.32 + right * 0.08 + up * 0.12, 30.0),
		"front": ("look", chest + fwd * 1.9 + right * 0.6 + up * 0.15, chest + fwd * 0.2, 32.0),
		"over": ("look", chest + right * 0.25 - fwd * 0.65 + up * 0.55, chest + fwd * 0.6 - up * 0.1, 32.0),
	}


def main() -> None:
	a = vb.args()
	out = a.get("out", "/tmp/held")
	os.makedirs(out, exist_ok=True)
	want = str(a.get("views", "eyes,side,close,front,over")).split(",")
	for path in sorted(glob.glob(os.path.join(a["dump"], "*.json"))):
		data = json.load(open(path))
		vb.fresh()
		build = os.path.basename(data["scene"]).replace("body_", "").replace(".glb", "") or "m"
		arm = vb.load_body(build if build in vb.BODIES else "m")
		if arm.animation_data:
			arm.animation_data.action = None
		for pb in arm.pose.bones:
			pb.matrix_basis = Matrix.Identity(4)
		pose_body(arm, data)
		place_gun(data)
		vb.stage(ground=False)
		scene = bpy.context.scene
		scene.cycles.samples = int(a.get("samples", 24))
		scene.render.resolution_x = int(a.get("w", 960))
		scene.render.resolution_y = int(a.get("h", 600))
		cam = vb.camera("Cam")
		for name, spec in views(data, arm).items():
			if name not in want:
				continue
			for o in arm.children:
				if o.type == "MESH" and o.name.startswith(vb.FIRST_PERSON_HIDDEN) and not o.hide_viewport:
					o.hide_render = name == "eyes"
			if spec[0] == "cam":
				cam.matrix_world = spec[1]
				cam.data.sensor_fit = "VERTICAL"
				cam.data.angle = math.radians(spec[2])
				cam.data.clip_start = 0.02
			else:
				cam.data.sensor_fit = "AUTO"
				cam.data.lens = 50.0 * 36.0 / spec[3] / 1.6
				vb.aim(cam, spec[1], spec[2])
			scene.render.filepath = os.path.join(out, "%s_%s_%s.png" % (data["gun"], data["pose"], name))
			bpy.ops.render.render(write_still=True)


main()
