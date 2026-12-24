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


LEGS = ("UpperLeg", "LowerLeg", "Foot", "Toe")
ARMS = ("Shoulder", "UpperArm", "LowerArm")


def _smooth(t: float) -> float:
	t = min(max(t, 0.0), 1.0)
	return t * t * (3.0 - 2.0 * t)


def _bump(frame: float, rise: tuple, fall: tuple) -> float:
	"""0 before `rise[0]`, up to 1 by `rise[1]`, held, down to 0 from
	`fall[0]` to `fall[1]`."""
	up = _smooth((frame - rise[0]) / max(rise[1] - rise[0], 1e-3))
	down = 1.0 - _smooth((frame - fall[0]) / max(fall[1] - fall[0], 1e-3))
	return min(up, down)


def _fcurves(action) -> list:
	if hasattr(action, "layers") and action.layers:
		return [fc for layer in action.layers for strip in layer.strips for bag in strip.channelbags for fc in bag.fcurves]
	return list(action.fcurves)


def _pose_at(poses: list, at: float) -> dict:
	"""The pose `at` (a fractional frame) of `poses`, blended between frames."""
	at = min(max(at, 0.0), len(poses) - 1.0)
	i = int(math.floor(at))
	j = min(i + 1, len(poses) - 1)
	t = at - i
	out = {}
	for name, (la, ra) in poses[i].items():
		lb, rb = poses[j][name]
		if ra.dot(rb) < 0.0:
			rb = -rb
		out[name] = (la.lerp(lb, t), ra.slerp(rb, t))
	return out


def _snap(poses: list, hit: int, timing: dict) -> tuple:
	"""Retimes a blow for snap (Caleb's combat-feel spec): from the guard
	the take's last `reach` frames before the hit are thrown in `startup`
	frames, eased in hard so the fist is most of the way out by the
	frame before the hit; the hit is held `hold` frames with only
	`drift` of the take's next frame of motion, so the silhouette reads;
	the follow-through runs `follow` frames of the take over `follow_out`;
	then the rest of the take back toward the guard over `settle`.
	Returns the new poses and their marks."""
	startup = timing.get("startup", 4)
	reach = timing.get("reach", 6)
	hold = timing.get("hold", 3)
	drift = timing.get("drift", 0.3)
	follow = timing.get("follow", 6)
	follow_out = timing.get("follow_out", 5)
	settle = timing.get("settle", 8)
	out = [_pose_at(poses, max(hit - reach - 2, 0))]
	for k in range(1, startup + 1):
		# Steep ease-in: 80% of the way by the frame before the hit.
		t = (k / startup) ** 0.45
		out.append(_pose_at(poses, (hit - reach) + reach * t))
	lead = 1
	at_hit = len(out) - 1
	for k in range(1, hold + 1):
		out.append(_pose_at(poses, hit + drift * k / hold))
	follow_end = len(out) - 1
	for k in range(1, follow_out + 1):
		out.append(_pose_at(poses, hit + drift + (follow - drift) * k / follow_out))
	rest = len(poses) - 1 - (hit + follow)
	for k in range(1, settle + 1):
		out.append(_pose_at(poses, hit + follow + rest * k / settle))
	return out, {"windup_start": 0, "lead": lead, "hit": at_hit, "follow_end": follow_end, "ready": len(out) - 1}


def _raise_guard(arm, home: dict, guard_at: dict, collar_lift: float) -> dict:
	"""The home pose with its fists put at `guard_at` (side -> actor-frame
	point: x right, y up, z back), the elbows tucked down in front of the
	ribs, and the collarbones raised `collar_lift` radians, solved once by
	IK so both views show the same guard (Caleb: fists at chin and cheek
	height, in the lower third of the first-person view)."""
	import keyer
	arm.animation_data.action = None
	for b in arm.pose.bones:
		b.rotation_mode = "QUATERNION"
		b.location, b.rotation_quaternion = home[b.name]
	for sd in ("L", "R"):
		if collar_lift:
			pb = arm.pose.bones["Shoulder." + sd]
			# Up about the body's forward axis, in the bone's own frame.
			fwd = pb.bone.matrix_local.to_3x3().inverted() @ Vector((0, -1, 0))
			pb.rotation_quaternion = pb.rotation_quaternion @ Quaternion(fwd, collar_lift if sd == "L" else -collar_lift)
	bpy.context.view_layer.update()
	made = []
	for sd in ("L", "R"):
		goal = keyer._empty("guard_goal." + sd)
		pole = keyer._empty("guard_pole." + sd)
		wrist = vb.bone_world(arm, "Wrist." + sd)
		m = wrist.copy()
		m.translation = keyer.to_blender(guard_at[sd])
		goal.matrix_world = keyer._tail_goal(arm, "Wrist." + sd, m)
		# Elbows down and out a little, in front of the ribs.
		elbow = vb.bone_world(arm, "LowerArm." + sd).translation
		pole.location = Vector((elbow.x * 1.3, elbow.y - 0.2, elbow.z - 0.4))
		c = arm.pose.bones["Wrist." + sd].constraints.new("IK")
		c.target = goal
		c.pole_target = pole
		c.chain_count = 3
		c.use_tail = True
		c.use_rotation = False
		bpy.context.view_layer.update()
		keyer._calibrate_pole(arm, c, "LowerArm." + sd, Vector((elbow.x, elbow.y, elbow.z - 0.12)))
		made.append((c, goal, pole))
	bpy.context.view_layer.update()
	seen = {b.name: b.matrix.copy() for b in arm.pose.bones}
	for b in arm.pose.bones:
		for c in list(b.constraints):
			b.constraints.remove(c)
	for _c, goal, pole in made:
		bpy.data.objects.remove(goal)
		bpy.data.objects.remove(pole)
	# The solved arms, as plain local turns.
	out = dict(home)
	for name in [n for n in seen if n.startswith(("Shoulder.", "UpperArm.", "LowerArm."))]:
		pb = arm.pose.bones[name]
		pb.matrix = seen[name]
		bpy.context.view_layer.update()
		out[name] = (pb.location.copy(), pb.rotation_quaternion.copy())
	return out


def build(spec: dict, body: str = "m", arm=None) -> tuple:
	"""Builds the clip `spec` names from its take (the last was `clips/mocap_fists.py`,
	in the git history)
	on `body` (or on `arm`, already loaded); returns (armature, action).

	Every clip stands in one shared stance, `spec["home"]` (a frame of a
	take: the boxer squared up between blows), so the game can chain
	them and hold that stance between them:
	- the take's window (`from`..`to`, take frames at 120 a second) is
	  turned so its hips face the way the home's do at its first frame,
	  and put in place;
	- the trunk and the punching arm are the take's; the other arm is
	  held `guard_hold` of the way to the home guard (its fist up by the
	  chin, not dropped as a tired boxer's is);
	- the feet stay planted where the home stance has them (IK legs), the
	  hips moving as the take's do (`hips_keep` of the way), so the weight
	  rocks and drives through the blow without the feet sliding or the
	  knees popping, and the light blows' short timing never has to show
	  a whole step;
	- the punching wrist is bent onto `reach_to` (actor frame, x right, y
	  up, z back) at the hit, so every blow lands where the foe stands;
	- it eases in from and out to the home pose over `ease_in` and
	  `ease_out` frames."""
	if arm is None:
		vb.fresh()
		arm = vb.load_body(body)
	scene = bpy.context.scene
	fist = _fist(arm, spec.get("fist_tight", 1.7))
	h = spec["home"]
	home = take_pose(arm, h[0], h[1], h[2])
	if "guard_at" in spec:
		home = _raise_guard(arm, home, spec["guard_at"], spec.get("collar_lift", 0.0))
	# The home stance as posed: its hips' facing, and where its feet are.
	for b in arm.pose.bones:
		b.location, b.rotation_quaternion = home[b.name]
	bpy.context.view_layer.update()
	home_yaw = _facing(arm, "UpperLeg.L", "UpperLeg.R")
	home_feet = {sd: vb.bone_world(arm, "Foot." + sd).copy() for sd in ("L", "R")}
	# Each knee's pole: ahead of the knee the way its foot points.
	home_knees = {}
	for sd in ("L", "R"):
		toes = vb.bone_world(arm, "Toe." + sd).translation - home_feet[sd].translation
		toes.z = 0.0
		home_knees[sd] = vb.bone_world(arm, "LowerLeg." + sd).translation + toes.normalized() * 0.6
	src = _take(spec["take"])
	act = retarget(src, arm, spec["from"], spec["to"], spec["name"], in_place=True, yaw=home_yaw + spec.get("yaw", 0.0))
	last = scene.frame_end
	poses = []
	for f in range(last + 1):
		scene.frame_set(f)
		poses.append(_sample(arm))
	step = SOURCE_FPS / vb.FPS
	hit = int(round((spec["hit"] - spec["from"]) / step))
	if "snap" in spec:
		poses, marks = _snap(poses, hit, spec["snap"])
		last = len(poses) - 1
		hit = marks["hit"]
		spec.setdefault("marks", marks)
		# The keys past the retimed end go.
		for fc in _fcurves(act):
			for i in reversed(range(len(fc.keyframe_points))):
				if fc.keyframe_points[i].co.x > last:
					fc.keyframe_points.remove(fc.keyframe_points[i])
		scene.frame_end = last
	spec.setdefault("frames", last)
	spec.setdefault("marks", {"windup_start": 0, "lead": max(hit - spec.get("lead", 4), 1), "hit": hit,
			"follow_end": min(hit + spec.get("follow", 5), last - 1), "ready": last})
	side = "L" if str(spec["aim"]).startswith("Left") else "R"
	guard = "R" if side == "L" else "L"
	if not isinstance(spec["aim"], str):
		side = ""
		guard = ""
	ease_in = spec.get("ease_in", 0)
	ease_out = spec.get("ease_out", 0)
	guard_hold = spec.get("guard_hold", 0.7)
	hips_keep = spec.get("hips_keep", 0.6)
	legs_home = spec.get("legs_home", 0.6)
	home_hips = home["Hips"][0]
	for f, pose in enumerate(poses):
		w = 1.0
		if ease_in > 0 and f < ease_in:
			w = f / ease_in
		if ease_out > 0 and f > last - ease_out:
			w = min(w, (last - f) / ease_out)
		w = 0.0 if spec.get("hold") else _smooth(w)
		for b in arm.pose.bones:
			loc, rot = pose[b.name]
			hl, hr = home[b.name]
			if hr.dot(rot) < 0.0:
				hr = -hr
			keep = w
			if b.name.startswith(LEGS):
				keep = w * (1.0 - legs_home)
			elif guard and b.name.startswith(ARMS) and b.name.endswith("." + guard):
				keep = w * (1.0 - guard_hold)
			if b.name == "Hips":
				loc = home_hips.lerp(loc, w * hips_keep)
			else:
				loc = hl.lerp(loc, keep)
			rot = hr.slerp(rot, keep)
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
	_plant(arm, spec, home_feet, home_knees, side, hit)
	return arm, arm.animation_data.action


def _plant(arm, spec: dict, home_feet: dict, home_knees: dict, side: str, hit: int) -> None:
	"""IK over the keyed pose: the feet on the home stance's, and the
	punching wrist bent onto `spec["reach_to"]` around the hit. Baked."""
	import keyer
	scene = bpy.context.scene
	last = scene.frame_end
	marks = spec["marks"]
	# What the keys alone give, every frame: the wrists and elbows.
	wrists = []
	for f in range(last + 1):
		scene.frame_set(f)
		wrists.append({sd: (vb.bone_world(arm, "Wrist." + sd).copy(), vb.bone_world(arm, "LowerArm." + sd).translation.copy(),
				vb.bone_world(arm, "UpperArm." + sd).translation.copy()) for sd in ("L", "R")})
	goals = {}
	cons = []
	for sd in ("L", "R"):
		goal = keyer._empty("foot_goal." + sd)
		knee = keyer._empty("knee_pole." + sd)
		scene.frame_set(0)
		rest_knee = vb.bone_world(arm, "LowerLeg." + sd).translation.copy()
		knee.location = home_knees[sd]
		goal.matrix_world = keyer._tail_goal(arm, "Foot." + sd, home_feet[sd])
		c = keyer._ik(arm, "Foot." + sd, goal, knee, 3)
		cons.append(c)
		bpy.context.view_layer.update()
		keyer._calibrate_pole(arm, c, "LowerLeg." + sd, rest_knee)
		goals[sd] = (goal, knee)
	hand = None
	if side and "reach_to" in spec:
		goal = keyer._empty("hand_goal")
		pole = keyer._empty("elbow_pole")
		c = keyer._ik(arm, "Wrist." + side, goal, pole, 3)
		cons.append(c)
		hand = (goal, pole, c)
		want = keyer.to_blender(spec["reach_to"])
		hit_wrist = wrists[hit][side][0].translation
		shift = want - hit_wrist
		rise = (max(marks["lead"] - 3, 0), hit)
		fall = (marks["follow_end"], min(marks["follow_end"] + 4, last))
	# The strike's step (`MeleeWeapon.strike_step`): the game carries the
	# body `step` metres forward through the windup, so in the clip's own
	# frame the lead foot rides with it (lifted a little, stepping) while
	# the rear one is left behind, then drawn up after the hit.
	step = spec.get("step", 0.0)
	lead_foot = "L" if home_feet["L"].translation.y < home_feet["R"].translation.y else "R"
	for f in range(last + 1):
		scene.frame_set(f)
		for sd in ("L", "R"):
			goal, knee = goals[sd]
			m = keyer._tail_goal(arm, "Foot." + sd, home_feet[sd])
			if step > 0.0:
				moved = step * _smooth(f / max(hit, 1))
				drawn = step * _smooth((f - hit) / max(marks["follow_end"] + 4 - hit, 1))
				if sd == lead_foot:
					m.translation.z += 0.03 * math.sin(math.pi * min(f / max(hit, 1), 1.0))
				else:
					m.translation.y += moved - drawn
					m.translation.z += 0.02 * math.sin(math.pi * min(max((f - hit) / max(marks["follow_end"] + 4 - hit, 1), 0.0), 1.0))
			goal.matrix_world = m
			knee.keyframe_insert("location", frame=f)
			goal.keyframe_insert("location", frame=f)
			goal.keyframe_insert("rotation_euler", frame=f)
		if hand is not None:
			goal, pole, c = hand
			m, elbow, shoulder = wrists[f][side]
			m = m.copy()
			m.translation = m.translation + shift * _bump(f, rise, fall)
			goal.matrix_world = keyer._tail_goal(arm, "Wrist." + side, m)
			mid = shoulder.lerp(m.translation, 0.5)
			out = elbow - mid
			pole.location = elbow + (out.normalized() * 0.4 if out.length > 1e-4 else Vector((0, 0, -0.4)))
			goal.keyframe_insert("location", frame=f)
			goal.keyframe_insert("rotation_euler", frame=f)
			pole.keyframe_insert("location", frame=f)
	if hand is not None:
		scene.frame_set(0)
		bpy.context.view_layer.update()
		keyer._calibrate_pole(arm, hand[2], "LowerArm." + side, wrists[0][side][1])
	keyer._bake(arm, {"frames": last, "name": spec["name"]})
	for o in list(bpy.data.objects):
		if o.type == "EMPTY" and o.name.startswith(("foot_goal", "knee_pole", "hand_goal", "elbow_pole")):
			bpy.data.objects.remove(o)
