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
import vb  # noqa: E402

a = vb.args()
clip_set = importlib.import_module("clips." + str(a.get("set", "sword")))
only = str(a["only"]).split(",") if "only" in a else None
out = os.path.abspath(str(a.get("out", "blender_out")))
views = str(a.get("views", "side,front,eyes")).split(",")
weapon = str(a.get("weapon", a.get("set", "sword")))
for spec in clip_set.CLIPS:
	if only and spec["name"] not in only:
		continue
	arm, action, held = keyer.build(spec, str(a.get("body", "m")), weapon)
	report = keyer.check(arm, spec)
	print("check", spec["name"], json.dumps(report))
	if "norender" not in a:
		vb.stage()
		vb.camera()
		shots = vb.render_frames(arm, views, os.path.join(out, "frames", spec["name"]), int(a.get("step", 1)), int(a.get("size", 360)))
		vb.sheet_and_gif(shots, os.path.join(out, spec["name"]), spec["name"], vb.FPS / int(a.get("step", 1)))
	print("built", spec["name"])
