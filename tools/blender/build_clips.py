"""Builds clips from their specs (`clips/<set>.py`) and renders each for
review; with --export, writes them to a clips-only glTF and their timing
marks to a JSON beside it.

  tools/blender/run.sh tools/blender/build_clips.py -- --set sword [--only Verge_Sword_Light_R] \
      [--weapon sword] [--views side,front,eyes] [--step 1] [--size 360] --out <dir>
"""
import importlib
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import keyer  # noqa: E402
import retarget  # noqa: E402
import vb  # noqa: E402

a = vb.args()
clip_set = importlib.import_module("clips." + str(a.get("set", "sword")))
only = str(a["only"]).split(",") if "only" in a else None
out = os.path.abspath(str(a.get("out", "blender_out")))
views = str(a.get("views", "side,front,eyes")).split(",")
# A set holding nothing (the fists) says so with `WEAPON = ""`.
weapon = str(a.get("weapon", getattr(clip_set, "WEAPON", a.get("set", "sword"))))
built = []
# Only exported, a clip is built and checked once, below.
once = "norender" in a and "export" in a
for spec in clip_set.CLIPS:
	if only and spec["name"] not in only:
		continue
	if once:
		built.append(spec)
		continue
	if hasattr(clip_set, "build"):
		# A set that lays its clip on a library pose bone by bone (the
		# stand's breath, `clips/stance.py`) builds it itself.
		arm, action = clip_set.build(spec, str(a.get("body", "m")))
	elif getattr(clip_set, "MOCAP", False):
		arm, action = retarget.build(spec, str(a.get("body", "m")))
	else:
		arm, action, held = keyer.build(spec, str(a.get("body", "m")), weapon)
		report = keyer.check(arm, spec)
		print("check", spec["name"], json.dumps(report))
	if "norender" not in a:
		vb.stage()
		vb.camera()
		shots = vb.render_frames(arm, views, os.path.join(out, "frames", spec["name"]), int(a.get("step", 1)), int(a.get("size", 360)))
		vb.sheet_and_gif(shots, os.path.join(out, spec["name"]), spec["name"], vb.FPS / int(a.get("step", 1)))
	print("built", spec["name"])
	built.append(spec)
if "export" in a and built:
	# Rebuild each clip into one scene so they share one armature, then
	# write them out together.
	import bpy
	vb.fresh()
	arm = vb.load_body(str(a.get("body", "m")))
	names = []
	marks = {}
	reach = {}
	slide = {}
	for spec in built:
		if hasattr(clip_set, "build"):
			arm, action = clip_set.build(spec, arm=arm)
		elif getattr(clip_set, "MOCAP", False):
			arm, action = retarget.build(spec, arm=arm)
		else:
			arm, action, _held = keyer.build(spec, arm=arm, weapon="")
			if once:
				print("check", spec["name"], json.dumps(keyer.check(arm, spec)))
		action.use_fake_user = True
		names.append(action.name)
		marks[spec["name"]] = spec["marks"]
		if not hasattr(clip_set, "build"):
			reach[spec["name"]] = keyer.reach_track(arm, action)
			if "slide" in spec.get("keys", {}):
				slide[spec["name"]] = keyer.slide_track(spec)
	keyer.export(arm, [bpy.data.actions[n] for n in names], os.path.abspath(str(a["export"])), marks, reach, slide)
	print("exported", str(a["export"]))
