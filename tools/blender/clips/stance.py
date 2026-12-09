"""The natural stand (the empty-handed idle), built by `build_clips.py`.

The stand the rig builds ("Idle_Stand", `tools/human_rig/build_rig.gd`) is
the pose Caleb wants kept: upright, both sides alike. What it lacks is
life: nothing moves. A weight-shifted, re-keyed stand was tried and looked
worse (knees bowed, arms pulled back), and so did the library's own idles
(a fighting crouch, a stiff bent-knee stand), so this keeps every bone of
"Idle_Stand" and only lays a breath and a barely seen drift over it:

- the chest lifts and eases back a little with each breath (15 a minute,
  4 s each), the collarbones rise with it, and the neck and head take the
  lift back so the eyes stay level (the first-person view does not bob);
- the trunk leans a hair to one side and back through the loop from the
  waist up, the head kept over it, so the weight seems to settle;
- the arms hang from the shoulders and go with them, each a touch forward
  and back out of step with the other, so the hands are never frozen.

The hips, legs and feet are the stand's, untouched: the feet never slide
and the stand's silhouette is the same. One loop is 8 seconds (two
breaths, one drift); its first frame is exactly "Idle_Stand" (no breath,
no drift), so the hit zones and the armor fitted on the stand still fit.
The turns are laid on the stand bone by bone (forward kinematics), not
through the keyer's reaching hands and feet.
"""
import math

WEAPON = ""

FRAMES = 240

## A breath: how far the chest leans back (radians, shared out up the
## spine) and the collarbones rise.
BREATH_PITCH = 0.016
BREATH_SHOULDER = 0.022
## The drift: how far the trunk leans to the side from the waist, and
## back, through the loop (radians).
DRIFT_ROLL = 0.008
DRIFT_PITCH = 0.004
## How far each upper arm swings forward and back through the loop.
ARM_SWAY = 0.018
## Of the trunk's turns, the share each bone takes.
SPINE = (("Abdomen", 0.3), ("Torso", 0.3), ("Chest", 0.4))
## Of the trunk's turns, the share the neck and head take back.
HEAD_KEEP = 0.9

IDLE = {"name": "Verge_Idle", "frames": FRAMES, "marks": {}, "base": "Idle_Stand"}
CLIPS = [IDLE]


def wave(frame: int) -> tuple:
	"""(breath 0..1, drift -1..1, sway -1..1) on `frame`: all zero on the
	first frame and back to it on the last."""
	t = frame / FRAMES
	breath = 0.5 - 0.5 * math.cos(math.tau * 2.0 * t)
	return breath, math.sin(math.tau * t), math.sin(math.tau * t + 0.9) - math.sin(0.9)


def build(spec: dict, body: str = "m", arm=None) -> tuple:
	"""Keys `spec` on `body` (or on `arm`, a body loaded already): the
	stand's pose on every frame with the breath laid on; returns (armature,
	action)."""
	import bpy
	import keyer
	import vb
	if arm is None:
		vb.fresh()
		arm = vb.load_body(body)
	base = keyer._pose_from(arm, spec["base"], 0)
	action = bpy.data.actions.new(spec["name"])
	arm.animation_data.action = action
	scene = bpy.context.scene
	scene.frame_start, scene.frame_end = 0, spec["frames"]
	for b in arm.pose.bones:
		b.rotation_mode = "QUATERNION"
	for frame in range(0, spec["frames"] + 1):
		scene.frame_set(frame)
		for b in arm.pose.bones:
			b.matrix_basis = base[b.name].copy()
		bpy.context.view_layer.update()
		breath, drift, sway = wave(frame)
		pitch = BREATH_PITCH * breath + DRIFT_PITCH * drift
		roll = DRIFT_ROLL * drift
		for name, share in SPINE:
			keyer._turn_bone(arm, name, 0.0, pitch * share, roll * share)
		keyer._turn_bone(arm, "Neck", 0.0, -pitch * HEAD_KEEP * 0.5, -roll * HEAD_KEEP * 0.5)
		keyer._turn_bone(arm, "Head", 0.0, -pitch * HEAD_KEEP * 0.5, -roll * HEAD_KEEP * 0.5)
		for s, side in (("R", 1.0), ("L", -1.0)):
			keyer._turn_bone(arm, "Shoulder." + s, 0.0, 0.0, -BREATH_SHOULDER * breath * side)
			# Forward is a lean "back" turned the other way; the two arms
			# out of step.
			keyer._turn_bone(arm, "UpperArm." + s, 0.0, -ARM_SWAY * sway * side, 0.0)
		for b in arm.pose.bones:
			b.keyframe_insert("rotation_quaternion", frame=frame)
			b.keyframe_insert("location", frame=frame)
	return arm, action
