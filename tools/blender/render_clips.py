"""Renders clips of a game body as GIFs and contact sheets, from the side, the
front and the eyes, so a clip can be judged before it reaches the game.

  tools/blender/run.sh tools/blender/render_clips.py -- --clips Sword_Light_A,Sword_Heavy_A \
      [--body m] [--weapon sword] [--views side,front,eyes] [--step 2] [--size 360] --out <dir>
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import vb  # noqa: E402

a = vb.args()
clips = str(a["clips"]).split(",")
views = str(a.get("views", "side,front,eyes")).split(",")
step = int(a.get("step", 2))
size = int(a.get("size", 360))
out = os.path.abspath(str(a.get("out", "blender_out")))
for clip in clips:
	vb.fresh()
	arm = vb.load_body(str(a.get("body", "m")))
	vb.stage()
	vb.camera()
	vb.play(arm, clip)
	if "weapon" in a:
		vb.hold(arm, str(a["weapon"]))
	shots = vb.render_frames(arm, views, os.path.join(out, "frames", clip), step, size)
	vb.sheet_and_gif(shots, os.path.join(out, clip), clip, vb.FPS / step)
	print("rendered", clip, "->", os.path.join(out, clip + ".gif"))
