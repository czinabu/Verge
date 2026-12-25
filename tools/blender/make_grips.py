"""Fits the weapon hand to every melee model's handle, on every body, and
writes the finger poses as one-frame clips the game closes the hand with
(`WeaponArm.use_grip`, `Look.grip_clip`).

The models, their lengths and where the hand closes on them are read from
the game itself (`game_grips.gd`, which builds each holder the way
`Look._melee_model` does), so a grip fits the handle exactly where the game
puts the hand. Needs `godot` on the path (or `--godot <path>`). Each body gets its own
file (`assets/characters/humans/clips/verge_grips_<build>.glb`), since a
finger pose is turned from that body's own rest. Clip names: `Look.grip_name`.

  tools/blender/run.sh tools/blender/make_grips.py -- [--builds m,f,rm,rf] [--out assets/characters/humans/clips] [--render <dir>]
"""
import itertools
import json
import os
import subprocess
import tempfile
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import grip_check as gc  # noqa: E402
import keyer  # noqa: E402
import vb  # noqa: E402

## Where the game closes the hand on each model, and each model as drawn:
## `game_grips.gd`'s output, in a scratch folder.
GAME_GRIPS = os.path.join(tempfile.mkdtemp(prefix="verge_grips_"), "game_grips.json")
## The clip the game's closed fist comes from (`Look.HUMAN_ANIMS["fist"]`).
FIST = "Sword_Idle"
## The end of the name of a grip fitted to the handle as the clips hold it
## (`Look.LEAN_GRIP`).
LEAN = "_Lean"


def game_models(godot: str = "godot") -> list:
	"""Each melee model as `Look._melee_model` holds it, read from the game
	itself (`game_grips.gd`), so a grip fits where the hand really closes."""
	subprocess.run([godot, "--headless", "--path", vb.REPO, "-s", "tools/blender/game_grips.gd", "--", GAME_GRIPS],
			check=True, stdout=subprocess.DEVNULL)
	with open(GAME_GRIPS) as f:
		return list(json.load(f).values())


def grip_name(file: str, length: float) -> str:
	"""The clip's name: as `Look.grip_name` makes it."""
	return "Grip_%s_%d" % (file.replace(".glb", ""), int(round(length * 100)))


def fit(build: str, model: tuple, lean: float = 0.0) -> tuple:
	"""Fits a hand of `build` to `model`, its handle leaning `lean` degrees
	across the palm; returns (armature, holder, finger rotations, report)."""
	vb.GRIP_TILT = lean
	vb.fresh()
	arm = vb.load_body(build)
	vb.play(arm, FIST)
	bpy.context.scene.frame_set(0)
	closed = {b.name: b.matrix_basis.copy() for b in arm.pose.bones}
	holder = vb.hold(arm, "", as_game=model)
	arm.animation_data.action = None
	for b in arm.pose.bones:
		b.rotation_mode = "QUATERNION"
		b.matrix_basis = closed[b.name]
	bpy.context.view_layer.update()
	report = gc.wrap_grip(arm, holder, "R", closed, clear_palm=lean > 0.0)
	report["after"] = gc.measure(arm, holder, model["file"])
	fingers = {b.name: b.rotation_quaternion.copy() for b in arm.pose.bones
			if b.name.endswith(".R") and b.name.startswith(gc.FINGERS)}
	report["line"] = handle_line(arm, holder, "R")
	return arm, holder, fingers, report


def hand_frame(arm, hand: str) -> tuple:
	"""The frame `WeaponArm._hand_frame` builds from the fitted joints:
	origin the middle finger's knuckle, x toward the first finger's knuckle
	from the little finger's, y out along the middle finger, measured in
	hand widths (knuckle to knuckle), so it reads the same in Godot whatever
	the bones' own axes or the skeleton's scale."""
	def head(n):
		return (arm.matrix_world @ arm.pose.bones[n + "." + hand].matrix).translation
	o = head("Middle1")
	width = (head("Index1") - head("Pinky1")).length
	x = (head("Index1") - head("Pinky1")).normalized()
	y = head("Middle2") - o
	y = (y - x * y.dot(x)).normalized()
	return o, width, x, y, x.cross(y)


def handle_line(arm, holder, hand: str) -> list:
	"""Where the handle runs through the fitted hand: its middle where the
	hand closes and its direction (toward the blade), in `hand_frame`."""
	g = holder.matrix_world
	axis = (g.to_3x3() @ Vector((0, 0, 1))).normalized()
	at = g.translation + axis * float(holder["grip"])
	o, width, x, y, z = hand_frame(arm, hand)
	d = (at - o) / width
	return [d.dot(x), d.dot(y), d.dot(z), axis.dot(x), axis.dot(y), axis.dot(z)]


def write_lines(path: str, lines: dict) -> None:
	"""The handle lines as a text resource the game loads with the clips
	(`Look.grip_line`): metadata "lines", clip name -> [middle, direction]."""
	rows = []
	for name, v in sorted(lines.items()):
		rows.append('"%s": [Vector3(%.5f, %.5f, %.5f), Vector3(%.5f, %.5f, %.5f)]' % ((name,) + tuple(v)))
	with open(path, "w") as f:
		f.write('[gd_resource type="Resource" format=3]\n\n[resource]\nmetadata/lines = {\n%s\n}\n' % ",\n".join(rows))


if __name__ == "__main__":
	# The game's grip lines are square to the hand (`WeaponArm._learn_grip`,
	# the melee tuning); the hand-keyed clips lean the handle across the palm
	# (`vb.GRIP_TILT`), so each model is fitted a second time for them
	# (`LEAN`).
	leans = {"": 0.0, LEAN: vb.GRIP_TILT}
	a = vb.args()
	builds = str(a.get("builds", "m,f,rm,rf")).split(",")
	out = os.path.abspath(str(a.get("out", os.path.join(vb.REPO, "assets/characters/humans/clips"))))
	models = game_models(str(a.get("godot", "godot")))
	for build in builds:
		poses = {}
		lines = {}
		for model, (held, lean) in itertools.product(models, leans.items()):
			arm, holder, fingers, report = fit(build, model, lean)
			name = grip_name(model["file"], model["length"]) + held
			poses[name] = fingers
			lines[name] = report["line"]
			print("grip", build, name, report["handle_radius_cm"], report["after"])
			if "render" in a:
				vb.stage()
				cam = vb.camera(lens=70)
				sc = bpy.context.scene
				sc.render.resolution_x = sc.render.resolution_y = 320
				from mathutils import Vector
				g = holder.matrix_world
				ax = g.to_3x3() @ Vector((0, 0, 1))
				at = g.translation + ax * holder["grip"]
				for n, off in (("a", Vector((-0.3, -0.25, 0.05))), ("b", Vector((0.05, -0.38, -0.1)))):
					vb.aim(cam, at + off, at)
					sc.render.filepath = os.path.join(str(a["render"]), "%s_%s_%s.png" % (build, name, n))
					bpy.ops.render.render(write_still=True)
		# One scene, one armature, a one-frame clip per model.
		vb.fresh()
		arm = vb.load_body(build)
		vb.play(arm, FIST)
		bpy.context.scene.frame_set(0)
		base = {b.name: b.matrix_basis.copy() for b in arm.pose.bones}
		actions = []
		for name, fingers in poses.items():
			act = bpy.data.actions.new(name)
			act.use_fake_user = True
			arm.animation_data.action = act
			for b in arm.pose.bones:
				if b.name in fingers:
					b.rotation_mode = "QUATERNION"
					b.rotation_quaternion = fingers[b.name]
					for f in (0, 1):
						b.keyframe_insert("rotation_quaternion", frame=f)
			actions.append(act)
		keyer.export(arm, actions, os.path.join(out, "verge_grips_%s.glb" % build), {n: {} for n in poses})
		write_lines(os.path.join(out, "verge_grips_%s.tres" % build), lines)
		# A grip has no marks: drop the marks file the exporter writes.
		marks = os.path.join(out, "verge_grips_%s.glb.marks.json" % build)
		if os.path.exists(marks):
			os.remove(marks)
		print("wrote", build)
