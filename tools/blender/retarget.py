"""Motion capture onto the game's skeleton.

Takes a BVH take (the CMU Graphics Lab database's MotionBuilder-friendly
conversion: free for commercial projects, no credit needed, see
`assets/LICENSES.md`) and lays it on a game body bone by bone: each game
bone turns in the world as its source bone turns away from the take's
T-pose (its first frame), starting from the game body's own T-pose (its
rest), so proportions never matter for the turns. The hips' travel is
scaled by leg length. A window of the take becomes an action at the game's
30 frames a second, facing the game's way (-Y) at its first frame, and can
be put in place (its travel taken out) for clips that stand.

The result is raw: `clips/` then polishes it (the feet planted, the hands
put where a weapon needs them, the joints kept in range).

  tools/blender/run.sh tools/blender/retarget.py -- --bvh take.bvh --from 120 --to 360 --out <dir> [--views front,side]
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(__file__))
import vb  # noqa: E402

## Game bone -> the take's bone. The game's spine has three bones over the
## hips as the take's does.
MAP = {
	"Hips": "Hips",
	"Abdomen": "LowerBack",
	"Torso": "Spine",
	"Chest": "Spine1",
	"Neck": "Neck",
	"Head": "Head",
	"Shoulder.L": "LeftShoulder",
	"UpperArm.L": "LeftArm",
	"LowerArm.L": "LeftForeArm",
	"Wrist.L": "LeftHand",
	"Shoulder.R": "RightShoulder",
	"UpperArm.R": "RightArm",
	"LowerArm.R": "RightForeArm",
	"Wrist.R": "RightHand",
	"UpperLeg.L": "LeftUpLeg",
	"LowerLeg.L": "LeftLeg",
	"Foot.L": "LeftFoot",
	"Toe.L": "LeftToeBase",
	"UpperLeg.R": "RightUpLeg",
	"LowerLeg.R": "RightLeg",
	"Foot.R": "RightFoot",
	"Toe.R": "RightToeBase",
}
## The CMU takes are in inches over a scale of their own; this makes them metres.
CMU_SCALE = 0.056444
## The rate the CMU takes were recorded at.
SOURCE_FPS = 120


def load_bvh(path: str) -> bpy.types.Object:
	bpy.ops.import_anim.bvh(filepath=path, global_scale=CMU_SCALE, frame_start=0, update_scene_fps=False,
			update_scene_duration=False, rotate_mode="NATIVE")
	src = bpy.context.selected_objects[0]
	src.name = "Take"
	return src


def _world_rot(arm, bone: str) -> Quaternion:
	return (arm.matrix_world @ arm.pose.bones[bone].matrix).to_quaternion()


def _facing(arm, left: str, right: str) -> float:
	"""The yaw (about +Z) the body faces, from its hips' left-to-right line:
	0 when it faces -Y as the game's body does."""
	l = arm.matrix_world @ arm.pose.bones[left].head
	r = arm.matrix_world @ arm.pose.bones[right].head
	across = r - l
	# Facing -Y, the right hip is at -X from the left one.
	return math.atan2(across.y, across.x) - math.pi


def retarget(src, dst, first: int, last: int, name: str, in_place: bool = False, keep_yaw: bool = False,
		source_fps: int = SOURCE_FPS, aim=None, yaw: float = 0.0) -> bpy.types.Action:
	"""Bakes frames `first`..`last` of the take on `src` onto `dst` as the
	action `name`, at `vb.FPS`. The take is turned to face -Y: by its hips at
	`first`, or with `aim` (a take frame and bone), so that bone points
	straight ahead of the chest on that frame (a punch's fist at its hit),
	then by `yaw` more (radians, left). `in_place` takes out the hips'
	drift from the first frame to the last, keeping the steps between."""
	scene = bpy.context.scene
	# The take's T-pose (frame 0) against the game body's rest.
	scene.frame_set(0)
	bpy.context.view_layer.update()
	src_t = {g: _world_rot(src, s) for g, s in MAP.items()}
	t_yaw = _facing(src, "LeftUpLeg", "RightUpLeg")
	dst.animation_data_create()
	for b in dst.pose.bones:
		b.rotation_mode = "QUATERNION"
		b.matrix_basis = Matrix.Identity(4)
	bpy.context.view_layer.update()
	dst_rest = {g: _world_rot(dst, g) for g in MAP}
	dst_hips = (dst.matrix_world @ dst.pose.bones["Hips"].head).copy()
	src_leg = (src.pose.bones["LeftUpLeg"].head - src.pose.bones["LeftFoot"].head).length
	dst_leg = (dst.pose.bones["UpperLeg.L"].head - dst.pose.bones["Foot.L"].head).length
	ratio = dst_leg / max(src_leg, 1e-4)
	src_hips_t = (src.matrix_world @ src.pose.bones["Hips"].head).copy()
	# The take turned so its first frame faces -Y, and moved so it starts
	# over the origin.
	scene.frame_set(first)
	bpy.context.view_layer.update()
	yaw0 = _facing(src, "LeftUpLeg", "RightUpLeg")
	start = (src.matrix_world @ src.pose.bones["Hips"].head).copy()
	if aim is not None:
		scene.frame_set(int(aim[0]))
		bpy.context.view_layer.update()
		bones = [aim[1]] if isinstance(aim[1], str) else list(aim[1])
		at = sum(((src.matrix_world @ src.pose.bones[b].head) for b in bones), Vector()) / len(bones)
		ahead = at - (src.matrix_world @ src.pose.bones["Spine1"].head)
		yaw0 = math.atan2(ahead.y, ahead.x) + math.pi / 2.0
		scene.frame_set(int(last))
		bpy.context.view_layer.update()
		end = (src.matrix_world @ src.pose.bones["Hips"].head).copy()
		scene.frame_set(first)
		bpy.context.view_layer.update()
	else:
		scene.frame_set(int(last))
		bpy.context.view_layer.update()
		end = (src.matrix_world @ src.pose.bones["Hips"].head).copy()
		scene.frame_set(first)
		bpy.context.view_layer.update()
	yaw0 -= yaw
	turn = Quaternion((0, 0, 1), -yaw0)
	turn_t = Quaternion((0, 0, 1), -t_yaw)
	action = bpy.data.actions.new(name)
	dst.animation_data.action = None
	dst.animation_data.action = action
	if hasattr(action, "slots") and not action.slots:
		dst.animation_data.action_slot = action.slots.new(id_type="OBJECT", name=dst.name)
	step = source_fps / vb.FPS
	frames = int((last - first) / step)
	order = [g for g in _parents_first(dst) if g in MAP]
	for out_frame in range(frames + 1):
		scene.frame_set(int(round(first + out_frame * step)))
		bpy.context.view_layer.update()
		want = {}
		for g in order:
			delta = _world_rot(src, MAP[g]) @ src_t[g].inverted()
			delta = turn @ delta @ turn_t.inverted() if not keep_yaw else delta
			want[g] = delta @ dst_rest[g]
		for g in order:
			pb = dst.pose.bones[g]
			parent_world = (dst.matrix_world @ pb.parent.matrix).to_quaternion() if pb.parent else Quaternion()
			rest_local = pb.bone.matrix_local.to_quaternion()
			parent_rest = pb.parent.bone.matrix_local.to_quaternion() if pb.parent else Quaternion()
			# matrix_basis: rotation relative to the bone's rest in its parent.
			local_rest = parent_rest.inverted() @ rest_local
			basis = (parent_world @ local_rest).inverted() @ want[g]
			pb.rotation_quaternion = basis
			if g == "Hips":
				h = (src.matrix_world @ src.pose.bones["Hips"].head) - start
				if in_place:
					h -= (end - start) * (out_frame / max(frames, 1))
				h = turn @ h
				height = (src.matrix_world @ src.pose.bones["Hips"].head).z - src_hips_t.z
				world_off = Vector((h.x * ratio, h.y * ratio, height * ratio))
				# Hips location is in the bone's rest frame.
				rest_m = (dst.matrix_world @ pb.bone.matrix_local).to_3x3()
				pb.location = rest_m.inverted() @ world_off
			bpy.context.view_layer.update()
		for g in order:
			pb = dst.pose.bones[g]
			pb.keyframe_insert("rotation_quaternion", frame=out_frame)
			if g == "Hips":
				pb.keyframe_insert("location", frame=out_frame)
	scene.frame_start, scene.frame_end = 0, frames
	return action


def _parents_first(arm) -> list:
	out = []
	def walk(b):
		out.append(b.name)
		for c in b.children:
			walk(c)
	for b in arm.data.bones:
		if b.parent is None:
			walk(b)
	return out


def workbench(size: int = 320) -> None:
	"""A fast plain render for browsing takes."""
	scene = bpy.context.scene
	scene.render.engine = "BLENDER_WORKBENCH"
	scene.display.shading.light = "STUDIO"
	scene.display.shading.color_type = "MATERIAL"
	scene.display.shading.show_shadows = True
	scene.render.resolution_x = size
	scene.render.resolution_y = size


if __name__ == "__main__":
	a = vb.args()
	vb.fresh()
	dst = vb.load_body(str(a.get("body", "m")))
	src = load_bvh(os.path.abspath(str(a["bvh"])))
	act = retarget(src, dst, int(a.get("from", 1)), int(a.get("to", 240)), str(a.get("name", "Take")),
			in_place="in_place" in a)
	src.hide_render = True
	vb.stage()
	workbench(int(a.get("size", 320)))
	vb.camera()
	views = str(a.get("views", "front,side")).split(",")
	out = os.path.abspath(str(a.get("out", "/tmp/mocap_out")))
	shots = vb.render_frames(dst, views, os.path.join(out, "frames", act.name), int(a.get("step", 2)), int(a.get("size", 320)))
	vb.sheet_and_gif(shots, os.path.join(out, act.name), act.name, vb.FPS / int(a.get("step", 2)))


# -- clips from takes ----------------------------------------------------------

FINGERS = ("Index", "Middle", "Ring", "Pinky", "Thumb")
_takes: dict = {}


## Where the takes come from (the CMU database's BVH conversion, mirrored on
## GitHub) and where they are kept once fetched (ignored by git: the raw
## data is never shipped or committed, only the clips made from it).
MIRROR = "https://raw.githubusercontent.com/meshula/cmu-mocap/master/data/%03d/%s.bvh"
CACHE = os.path.join(os.path.dirname(__file__), ".takes")


def fetch(take: str) -> str:
	"""The local path of a CMU take ("14_01"), fetched on first use."""
	path = os.path.join(CACHE, take + ".bvh")
	if not os.path.exists(path):
		import urllib.request
		os.makedirs(CACHE, exist_ok=True)
		urllib.request.urlretrieve(MIRROR % (int(take.split("_")[0]), take), path + ".part")
		os.replace(path + ".part", path)
	return path


def _take(take: str):
	"""A CMU take ("14_01") or a BVH file's path, loaded once."""
	path = take if take.endswith(".bvh") else fetch(take)
	try:
		alive = take in _takes and _takes[take].name in bpy.data.objects
	except ReferenceError:
		alive = False
	if not alive:
		_takes[take] = load_bvh(os.path.abspath(path))
		# Hidden from renders only: hidden from the viewport it would not
		# be evaluated, and would stand still.
		_takes[take].hide_render = True
	return _takes[take]


def _sample(arm) -> dict:
	"""The armature's pose now, bone -> (location, rotation)."""
	return {b.name: (b.location.copy(), b.rotation_quaternion.copy()) for b in arm.pose.bones}


def _fist(arm, tight: float = 1.7) -> dict:
	"""Both hands shut: the sword grip's curl (`Sword_Idle`) carried on to a
	fist, the left hand the right's mirror."""
	act = bpy.data.actions["Sword_Idle"]
	arm.animation_data.action = act
	if hasattr(arm.animation_data, "action_slot") and act.slots:
		arm.animation_data.action_slot = act.slots[0]
	bpy.context.scene.frame_set(0)
	out = {}
	for b in arm.pose.bones:
		if b.name.endswith(".R") and b.name.startswith(FINGERS):
			axis, angle = b.matrix_basis.to_quaternion().to_axis_angle()
			q = Quaternion(axis, angle * (tight if not b.name.startswith("Thumb") else 1.0 + (tight - 1.0) * 0.4))
			out[b.name] = q
			out[b.name[:-2] + ".L"] = Quaternion((q.w, q.x, -q.y, -q.z))
	arm.animation_data.action = None
	return out


def take_pose(arm, take: str, frame: int, aim, yaw: float = 0.0) -> dict:
	"""One frame of a take on `arm`, as `_sample` gives it."""
	src = _take(take)
	act = retarget(src, arm, frame, frame + 1, "_pose", aim=(frame, aim), yaw=yaw)
	bpy.context.scene.frame_set(0)
	pose = _sample(arm)
	bpy.data.actions.remove(act)
	return pose


def build(spec: dict, body: str = "m", arm=None) -> tuple:
	"""Builds the clip `spec` names from its take (see `clips/mocap_fists.py`)
	on `body` (or on `arm`, already loaded); returns (armature, action).

	The window `spec["take"]` from `spec["from"]` to `spec["to"]` (take
	frames) is retargeted facing its aim (`spec["aim"]`, a bone or bones
	pointed straight ahead on `spec["hit"]`), put in place, the fists shut
	and the wrists kept straight (a boxer's are; the takes' hands are
	barely measured), and eased in from and out to the shared `spec["home"]`
	pose over `ease_in` and `ease_out` frames, so every clip starts and ends
	in the same stance and the game can chain them."""
	if arm is None:
		vb.fresh()
		arm = vb.load_body(body)
	fist = _fist(arm, spec.get("fist_tight", 1.7))
	home = None
	if "home" in spec:
		h = spec["home"]
		home = take_pose(arm, h[0], h[1], h[2], h[3] if len(h) > 3 else 0.0)
	src = _take(spec["take"])
	act = retarget(src, arm, spec["from"], spec["to"], spec["name"], in_place=True,
			aim=(spec["hit"], spec["aim"]), yaw=spec.get("yaw", 0.0))
	scene = bpy.context.scene
	last = scene.frame_end
	poses = []
	for f in range(last + 1):
		scene.frame_set(f)
		poses.append(_sample(arm))
	ease_in = spec.get("ease_in", 0)
	ease_out = spec.get("ease_out", 0)
	for f, pose in enumerate(poses):
		w = 1.0
		if home is not None and ease_in > 0 and f < ease_in:
			w = f / ease_in
		if home is not None and ease_out > 0 and f > last - ease_out:
			w = min(w, (last - f) / ease_out)
		w = w * w * (3.0 - 2.0 * w)
		for b in arm.pose.bones:
			loc, rot = pose[b.name]
			if home is not None and w < 1.0:
				hl, hr = home[b.name]
				if hr.dot(rot) < 0.0:
					hr = -hr
				loc = hl.lerp(loc, w)
				rot = hr.slerp(rot, w)
			if b.name in fist:
				rot = fist[b.name]
			elif b.name.startswith("Wrist."):
				rot = Quaternion()
			b.rotation_mode = "QUATERNION"
			b.rotation_quaternion = rot
			b.keyframe_insert("rotation_quaternion", frame=f)
			if b.name == "Hips":
				b.location = loc
				b.keyframe_insert("location", frame=f)
	step = SOURCE_FPS / vb.FPS
	hit = int(round((spec["hit"] - spec["from"]) / step))
	spec.setdefault("frames", last)
	spec.setdefault("marks", {"windup_start": 0, "lead": max(hit - spec.get("lead", 4), 1), "hit": hit,
			"follow_end": min(hit + spec.get("follow", 5), last - 1), "ready": last})
	return arm, act
