"""Keys a clip on the game's skeleton from a spec written as data, and bakes
it to plain bone keys the game can play.

A spec (see `clips/`) says where the weapon hand goes and which way the blade
points, where the empty hand goes, how the trunk turns and how the hips shift,
each as keys on frames. Everything is given in the game's actor frame, the
one `ActionPose` and `Actor.HAND_REST` use: x to the right, y up, z back,
metres from the ground under the body. Between keys, positions run on a
centripetal Catmull-Rom curve (so a cut travels in an arc through its keys,
not in straight lines between them) and directions turn on the matching
spherical path; each key names the ease into it.

The trunk turns from the ground up: the hips take a turn `LEAD` frames before
the chest does, so the body drives the swing and the arm follows. Hands are
placed with Blender's IK (elbow poles keyed like the hands) and the feet stay
planted where the base pose puts them unless keyed. Then the whole thing is
baked to forward keys on every bone, every frame, and the helpers are removed.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(__file__))
import haft  # noqa: E402
from clips import blocking  # noqa: E402
import vb  # noqa: E402

## Trunk bones in order from the ground up, the share of a turn each takes,
## and how many frames ahead of the turn's curve each one runs (the hips
## lead, the chest trails).
TRUNK = [("Hips", 0.25, 2.0), ("Abdomen", 0.2, 1.0), ("Torso", 0.2, 0.0), ("Chest", 0.35, -1.0)]
## The head turns back against the trunk's yaw by this share, so the eyes
## stay on the target while the body winds up and unwinds.
HEAD_KEEP = 0.85
## The farthest the grip goes from the shoulder, as a share of the arm.
ARM_REACH = 0.95
# The reach of the clip being built: a clip's own "arm_reach" (a punch
# thrown out to the end of the arm), else `ARM_REACH`.
_reach_most = ARM_REACH
# Where a clip's reach starts easing in toward that most (a clip's
# "soft_reach", a share of the arm), or None for a hard stop there.
_reach_soft = None
## A spec's `soft_wrist` (degrees): past it a free hand's bend off the
## forearm eases toward the most it may bend instead of stopping dead there.
## That most is `WRIST_BEND`, or a spec's own `wrist_most` (a fist that hits
## things is held in line with its forearm).
_wrist_soft = None
_wrist_most = None
## The leg (hip joint to ankle) and arm (shoulder to wrist) that keys given
## where they go ("absolute_legs", "hands_from_shoulder") are written for:
## the man's.
ABSOLUTE_LEG = 0.888
ABSOLUTE_ARM = 0.491
## Where the man's head and shoulders are in the library's stand (actor
## frame; the shoulders across and up): what a "fit_body" clip's hands and
## elbows are keyed for.
FIT_HEAD = 1.626
FIT_SHOULDERS = {"R": (0.249, 1.484), "L": (-0.173, 1.484)}
## The share of what its shoulders are nearer the middle that a narrower
## body's elbows come in: its chest is not as much narrower, and an elbow
## brought in all the way was in it.
FIT_ELBOW_IN = 0.4
## Frames the elbow's pole runs ahead of the hand.
ELBOW_LEAD = 1.5
SIDES = {"R": "R", "L": "L"}


# -- frames ------------------------------------------------------------------

def to_blender(v) -> Vector:
	"""Actor frame (x right, y up, z back) -> Blender's (the body faces -Y,
	its left is +X)."""
	return Vector((-v[0], v[2], v[1]))


def frame_from(blade, edge) -> Matrix:
	"""A grip frame (3x3, Blender space) from the blade's direction and the
	edge's (actor frame): Z along the blade, Y the edge's lead, X across."""
	z = to_blender(blade).normalized()
	y = to_blender(edge)
	y = (y - z * y.dot(z)).normalized()
	x = y.cross(z).normalized()
	return Matrix((x, y, z)).transposed()


# -- curves ------------------------------------------------------------------

EASES = {
	"linear": lambda t: t,
	"in": lambda t: t ** 1.5,
	"in2": lambda t: t * t,
	"out": lambda t: 1.0 - (1.0 - t) ** 1.5,
	"out2": lambda t: 1.0 - (1.0 - t) ** 2,
	"inout": lambda t: t * t * (3.0 - 2.0 * t),
}


def _segment(keys: list, frame: float):
	"""The key pair around `frame`: (index of the first, eased share)."""
	if frame <= keys[0][0]:
		return 0, 0.0
	for i in range(len(keys) - 1):
		f0, f1 = keys[i][0], keys[i + 1][0]
		if frame <= f1:
			t = (frame - f0) / max(f1 - f0, 1e-6)
			ease = keys[i + 1][2] if len(keys[i + 1]) > 2 else "inout"
			return i, EASES[ease](t)
	return len(keys) - 2, 1.0


def _ahead(spec: dict, frame: float, most: float) -> float:
	"""How many frames ahead a part led by `most` ("ahead") is at `frame`."""
	marks = spec["marks"]
	if not most or "hit" not in marks:
		return 0.0
	into = min(max(frame / max(marks["lead"], 1.0), 0.0), 1.0)
	home = min(max((marks["ready"] - frame) / (marks["ready"] - marks["follow_end"]), 0.0), 1.0)
	return most * EASES["inout"](into) * EASES["inout"](home)


def _kept_place(turns: list, key: tuple, ahead: float) -> tuple:
	"""A "haft" key, which rides the chest, for a chest that is `ahead` frames
	further round by then: the weapon stays where the pose had it."""
	was, now = (tuple(sample_point(turns, key[0] + by)) for by in (0.0, ahead))
	level = {"chest": (0.0, 0.0, 0.0)}
	at, blade = (blocking.turned(was, level, v) for v in key[1:3])
	return (key[0],) + blocking.placed(now, level, at, blade) + tuple(key[3:])


def _catmull(p0: Vector, p1: Vector, p2: Vector, p3: Vector, t: float) -> Vector:
	"""Centripetal Catmull-Rom between p1 and p2."""
	def knot(a: Vector, b: Vector, k: float) -> float:
		return k + max((b - a).length, 1e-4) ** 0.5
	t0 = 0.0
	t1 = knot(p0, p1, t0)
	t2 = knot(p1, p2, t1)
	t3 = knot(p2, p3, t2)
	u = t1 + (t2 - t1) * t
	a1 = p0 * ((t1 - u) / (t1 - t0)) + p1 * ((u - t0) / (t1 - t0))
	a2 = p1 * ((t2 - u) / (t2 - t1)) + p2 * ((u - t1) / (t2 - t1))
	a3 = p2 * ((t3 - u) / (t3 - t2)) + p3 * ((u - t2) / (t3 - t2))
	b1 = a1 * ((t2 - u) / (t2 - t0)) + a2 * ((u - t0) / (t2 - t0))
	b2 = a2 * ((t3 - u) / (t3 - t1)) + a3 * ((u - t1) / (t3 - t1))
	return b1 * ((t2 - u) / (t2 - t1)) + b2 * ((u - t1) / (t2 - t1))


def sample_point(keys: list, frame: float) -> Vector:
	"""A position on the curve through `keys` ((frame, (x, y, z), ease)...)."""
	if len(keys) == 1:
		return Vector(keys[0][1])
	i, t = _segment(keys, frame)
	pts = [Vector(k[1]) for k in keys]
	p1, p2 = pts[i], pts[i + 1]
	p0 = pts[i - 1] if i > 0 else p1 * 2.0 - p2
	p3 = pts[i + 2] if i + 2 < len(pts) else p2 * 2.0 - p1
	if (p2 - p1).length < 1e-5:
		return p1.copy()
	return _catmull(p0, p1, p2, p3, t)


def sample_value(keys: list, frame: float) -> float:
	return sample_point([(k[0], (k[1], 0.0, 0.0)) + tuple(k[2:]) for k in keys], frame).x


def sample_frame(keys: list, frame: float) -> Matrix:
	"""A grip frame along keys of (frame, blade, edge, ease)."""
	if len(keys) == 1:
		return frame_from(keys[0][1], keys[0][2])
	i, t = _segment([(k[0], None, k[3] if len(k) > 3 else "inout") for k in keys], frame)
	# The blade turns on the short way between its keys by itself, so a
	# keyed edge never drags it round the long way; the edge is carried
	# with it from both keys and blended.
	a = frame_from(keys[i][1], keys[i][2])
	b = frame_from(keys[i + 1][1], keys[i + 1][2])
	blade = a.col[2].slerp(b.col[2], t) if a.col[2].angle(b.col[2]) > 1e-4 else a.col[2].copy()
	edge_a = a.col[2].rotation_difference(blade) @ a.col[1]
	edge_b = b.col[2].rotation_difference(blade) @ b.col[1]
	edge = edge_a.slerp(edge_b, t) if edge_a.angle(edge_b) < 3.1 else (edge_a if t < 0.5 else edge_b)
	return frame_from(_from_blender(blade), _from_blender(edge))


# -- the rig -----------------------------------------------------------------

def _empty(name: str) -> bpy.types.Object:
	o = bpy.data.objects.new(name, None)
	bpy.context.scene.collection.objects.link(o)
	return o


def _ik(arm, bone: str, target, pole, chain: int) -> bpy.types.Constraint:
	c = arm.pose.bones[bone].constraints.new("IK")
	c.target = target
	c.chain_count = chain
	c.use_tail = True
	c.use_rotation = True
	if pole is not None:
		c.pole_target = pole
	return c


## How often a knee's pole is set right for a "knee_L_way", and by how much of
## what it is off: the knee goes about half as far as its pole.
KNEE_PASSES = 6
KNEE_GAIN = 1.6


def _turn_knee(arm, pole, s: str, way: float) -> None:
	"""Swings a knee's pole about the leg toward where the knee points `way`."""
	hip, knee, ankle = (vb.bone_world(arm, b + s).translation for b in ("UpperLeg.", "LowerLeg.", "Foot."))
	line = (ankle - hip).normalized()
	bow = knee - hip
	bow -= line * bow.dot(line)
	if bow.length < 0.01:
		return
	off = math.remainder(way - math.atan2(bow.x, -bow.y), math.tau)
	middle = (hip + ankle) * 0.5
	pole.location = middle + Matrix.Rotation(off * KNEE_GAIN, 3, "Z") @ (pole.location - middle)


def _tail_goal(arm, bone: str, world: Matrix) -> Matrix:
	"""The IK target for a bone whose head should sit at `world`: the same
	turn, moved out to where its tail would be."""
	m = world.copy()
	m.translation = world.translation + world.to_3x3() @ Vector((0, arm.pose.bones[bone].length, 0))
	return m


def _calibrate_pole(arm, c: bpy.types.Constraint, check: str, want: Vector) -> None:
	"""Finds the pole angle that leaves `check`'s head nearest `want` with
	the target on the base pose (bone rolls differ per body)."""
	best = (1e9, 0.0)
	for deg in range(-180, 180, 5):
		c.pole_angle = math.radians(deg)
		bpy.context.view_layer.update()
		err = (vb.bone_world(arm, check).translation - want).length
		if err < best[0]:
			best = (err, deg)
	for deg10 in range(best[1] * 10 - 40, best[1] * 10 + 41, 5):
		c.pole_angle = math.radians(deg10 / 10.0)
		bpy.context.view_layer.update()
		err = (vb.bone_world(arm, check).translation - want).length
		if err < best[0]:
			best = (err, deg10 / 10.0)
	c.pole_angle = math.radians(best[1])
	bpy.context.view_layer.update()


def _pose_from(arm, clip: str, frame: int, bones=None) -> dict:
	"""Every bone's local pose (matrix_basis) on a frame of a library clip."""
	vb.play(arm, clip)
	bpy.context.scene.frame_set(frame)
	return {b.name: b.matrix_basis.copy() for b in arm.pose.bones if bones is None or b.name in bones}


FINGERS = ("Index", "Middle", "Ring", "Pinky", "Thumb")


def build(spec: dict, body: str = "m", weapon: str = "sword", arm=None) -> tuple:
	"""Keys and bakes `spec` on `body` (or on `arm`, a body already loaded,
	keeping the clips built on it before); returns (armature, action, held
	weapon). The action is named `spec["name"]`."""
	global _reach_most
	_reach_most = spec.get("arm_reach", ARM_REACH)
	global _reach_soft, _wrist_soft, _wrist_most
	_reach_soft = spec.get("soft_reach")
	_wrist_soft = spec.get("soft_wrist")
	_wrist_most = spec.get("wrist_most", WRIST_BEND)
	if arm is None:
		vb.fresh()
		arm = vb.load_body(body)
	scene = bpy.context.scene
	# The base pose: the stand for the body and legs, the grip's fist for
	# the fingers.
	base = _pose_from(arm, spec.get("base", "Idle_Neutral"), spec.get("base_frame", 0))
	fist = _pose_from(arm, spec.get("fist", "Sword_Idle"), spec.get("fist_frame", 0),
			[b.name for b in arm.pose.bones if b.name.startswith(FINGERS)])
	if "fist_tight" in spec:
		# A fist with nothing in it: the grip's curl carried further, the
		# fingers (and less the thumb) shut tight on the palm.
		for name, m in fist.items():
			axis, angle = m.to_quaternion().to_axis_angle()
			share = spec["fist_tight"] if not name.startswith("Thumb") else 1.0 + (spec["fist_tight"] - 1.0) * 0.4
			q = Quaternion(axis, angle * share)
			fist[name] = Matrix.Translation(m.to_translation()) @ q.to_matrix().to_4x4()
	if spec.get("mirror_fist", False):
		for name in list(fist.keys()):
			if name.endswith(".L"):
				other = fist.get(name[:-2] + ".R")
				if other is not None:
					q = other.to_quaternion()
					mirrored = Quaternion((q.w, q.x, -q.y, -q.z))
					fist[name] = Matrix.Translation(fist[name].to_translation()) @ mirrored.to_matrix().to_4x4()
	base.update(fist)
	action = bpy.data.actions.new(spec["name"])
	arm.animation_data.action = action
	for b in arm.pose.bones:
		b.rotation_mode = "QUATERNION"
		b.matrix_basis = base[b.name]
	scene.frame_start, scene.frame_end = 0, spec["frames"]
	bpy.context.view_layer.update()
	rest_world = {b.name: vb.bone_world(arm, b.name) for b in arm.pose.bones}
	# The fist's grip frame inside the wrist, measured on the base pose.
	held = vb.hold(arm, weapon) if weapon else None
	grip_in_wrist = {}
	for s in ("R", "L"):
		g = _grip_world(arm, s)
		grip_in_wrist[s] = rest_world["Wrist." + s].inverted() @ g

	# Controls.
	goals = {}
	poles = {}
	cons = []
	for s in ("R", "L"):
		goals[s] = _empty("hand_goal." + s)
		poles[s] = _empty("elbow_pole." + s)
		goals[s].matrix_world = _tail_goal(arm, "Wrist." + s, rest_world["Wrist." + s])
		poles[s].location = rest_world["LowerArm." + s].translation + Vector((-0.4 if s == "R" else 0.4, 0.4, -0.3))
		c = _ik(arm, "Wrist." + s, goals[s], poles[s], 3)
		cons.append(c)
		bpy.context.view_layer.update()
		_calibrate_pole(arm, c, "LowerArm." + s, rest_world["LowerArm." + s].translation)
	feet = {}
	knees = {}
	knee_rest = {}
	for s in ("R", "L"):
		feet[s] = _empty("foot_goal." + s)
		knee = _empty("knee_pole." + s)
		feet[s].matrix_world = _tail_goal(arm, "Foot." + s, rest_world["Foot." + s])
		# The knee points over the toes, a little in (Caleb saw the knees
		# bowed out like a sumo squat).
		knee.location = rest_world["LowerLeg." + s].translation + Vector((0.12 if s == "R" else -0.12, -0.6, 0))
		if spec.get("absolute_legs", False):
			# Legs placed where they go take the pole straight ahead of the
			# knee, as the keys place it (below), and keep the stand's knee.
			knee.location = rest_world["LowerLeg." + s].translation + Vector((0, -1.2, 0))
		knees[s] = knee
		knee_rest[s] = knee.location.copy()
		c = _ik(arm, "Foot." + s, feet[s], knee, 3)
		cons.append(c)
		bpy.context.view_layer.update()
		knee_at = rest_world["LowerLeg." + s].translation
		if not spec.get("absolute_legs", False):
			knee_at = knee_at + Vector((0.05 if s == "R" else -0.05, -0.02, 0))
		_calibrate_pole(arm, c, "LowerLeg." + s, knee_at)

	keys = spec["keys"]
	# "ahead" ({"hips": frames, "chest": frames}): how far the hips (their own
	# turn, the feet pivoting under them and the knees over those) and the
	# whole trunk's turn run ahead of the keys, so a blow goes hips, chest,
	# hand. Eased in over the windup and out by the end: the clip still starts
	# and ends on the stance, and the hand is where its keys have it.
	hips_ahead, chest_ahead = (spec.get("ahead", {}).get(k, 0.0) for k in ("hips", "chest"))
	if chest_ahead and "haft" in keys:
		keys = dict(keys, haft=[_kept_place(keys["turn"], key, _ahead(spec, key[0], chest_ahead)) for key in keys["haft"]])
	# "absolute_legs": the hips and ankle keys are where they go in the
	# actor frame (not offsets from the stand) for a body whose hip-to-ankle
	# leg is `ABSOLUTE_LEG` long, scaled to this body's; "hands_from_shoulder":
	# the hand and elbow keys are offsets from this body's own shoulder each
	# frame, scaled to its arm (a cycle taken from motion capture).
	absolute = spec.get("absolute_legs", False)
	leg_scale = (arm.pose.bones["UpperLeg.L"].length + arm.pose.bones["LowerLeg.L"].length) / ABSOLUTE_LEG
	arm_scale = (arm.pose.bones["UpperArm.R"].length + arm.pose.bones["LowerArm.R"].length) / ABSOLUTE_ARM
	trunk_base = {name: base[name].copy() for name, _, _ in TRUNK}
	for name in ("Neck", "Head", "Shoulder.R", "Shoulder.L"):
		trunk_base[name] = base[name].copy()
	hip_rest = rest_world["Hips"].translation.copy()
	# "feet_flat": the library's stands float (Idle_Neutral's ankles are 3.8 cm
	# over where the man's feet are flat on the ground, the woman's 1.7 with
	# the toes up), and the game then stood the feet down and pulled the knees
	# out of the bend they were keyed with. Here the whole stand is let down
	# until the feet are flat, and they pivot on their balls ("foot_R_turn").
	flat = spec.get("feet_flat", False)
	soles = {}
	if flat:
		for s in ("R", "L"):
			foot, toe = ((arm.matrix_world @ arm.data.bones[b + s].matrix_local) for b in ("Foot.", "Toe."))
			at = rest_world["Foot." + s].translation
			# 2 mm down into it: the game looks for feet that stand over the
			# ground and refits the whole leg when it finds them.
			move = Matrix.Translation(Vector((at.x - foot.translation.x, at.y - foot.translation.y, -0.002)))
			soles[s] = (move @ foot, move @ toe)
		floats = sum(rest_world["Foot." + s].translation.z - soles[s][0].translation.z for s in soles) / 2.0
	cut = _cut_plane(spec)
	elbow_turn = None
	chest_rest = rest_world["Chest"].to_3x3().normalized()
	if "loose_fist" in spec or "arm" in keys or "haft" in keys:
		_close_off_hand(arm, spec.get("loose_fist", 0.75))
	aims = []
	held_at = []
	# "by_head" (channel -> [(frame, (along, up), ease), ...]): the shares of
	# the way the head has gone from the clip's first pose, along the ground
	# and up or down, that a fist goes with it, its elbow too: one held by the
	# chin stays there as the body leans and turns into the other's blow. The
	# pose before the first key is where the head is measured from.
	by_head = spec.get("by_head", {})
	head_home = None
	# "fit_body": a body that stands lower or narrower than the man has its
	# fists as much lower as its head is, its elbows as much lower as its
	# shoulders are and part of the way in with them (FIT_ELBOW_IN). Keyed at
	# the man's height, the woman's fists were 5 cm nearer her eyes, and the
	# game pushed them off her face and her elbows out level with her shoulders.
	fit_hand = Vector()
	fit_elbow = {"R": Vector(), "L": Vector()}
	if spec.get("fit_body", False):
		fit_hand.y = _from_blender(rest_world["Head"].translation)[1] - FIT_HEAD
		for s in fit_elbow:
			across, up = _from_blender(rest_world["UpperArm." + s].translation)[:2]
			fit_elbow[s] = Vector(((across - FIT_SHOULDERS[s][0]) * FIT_ELBOW_IN, up - FIT_SHOULDERS[s][1], 0.0))
	for frame in ([-100] if by_head else []) + list(range(0, spec["frames"] + 1)):
		scene.frame_set(frame)
		# Trunk: reset to the base, then turn each bone about its own head
		# by its share of the turn, sampled `lead` frames ahead.
		for name, base_m in trunk_base.items():
			arm.pose.bones[name].matrix_basis = base_m.copy()
		bpy.context.view_layer.update()
		shift = sample_point(keys["hips"], frame) if "hips" in keys else Vector()
		if flat:
			shift = shift - Vector((0.0, floats, 0.0))
		hips = arm.pose.bones["Hips"]
		m = hips.matrix.copy()
		if absolute and "hips" in keys:
			m.translation = _vec_to_arm(arm, to_blender(shift * leg_scale))
		else:
			m.translation = m.translation + _vec_to_arm(arm, to_blender(shift))
		hips.matrix = m
		bpy.context.view_layer.update()
		yaw_total = 0.0
		pitch_total = 0.0
		for name, share, lead in TRUNK:
			turn = sample_point(keys["turn"], frame + lead + _ahead(spec, frame, chest_ahead)) if "turn" in keys else Vector()
			yaw, pitch, roll = turn.x * share, turn.y * share, turn.z * share
			yaw_total += yaw
			pitch_total += pitch
			_turn_bone(arm, name, yaw, pitch, roll)
		# "tuck" (radians): the pelvis tilted back under the trunk and the
		# spine over it given the tilt back, so the lower back stays flat
		# instead of arching with the hips pushed out behind.
		if "tuck" in spec:
			_turn_bone(arm, "Hips", 0.0, spec["tuck"], 0.0)
			_turn_bone(arm, "Abdomen", 0.0, -spec["tuck"], 0.0)
		# "pelvis" keys (yaw, roll, radians): the pelvis alone turns and
		# tips (a runner's hips turn with the leg swinging forward, against
		# the chest, and drop on the side of the swinging leg), and the spine
		# over it is given the turn back, so the chest keeps the trunk's turn.
		if "pelvis" in keys:
			p_yaw, p_roll = sample_point(keys["pelvis"], frame + _ahead(spec, frame, hips_ahead)).to_tuple()[:2]
			_turn_bone(arm, "Hips", p_yaw, 0.0, p_roll)
			if "untwist" in spec:
				# ((bone, share), ...): a big turn of the hips (a strafe's)
				# given back over the whole spine, never all at the waist.
				back = _body_turn(p_yaw, 0.0, p_roll).inverted()
				for name, share in spec["untwist"]:
					_turn_bone_by(arm, name, Quaternion().slerp(back, share))
			else:
				_turn_bone(arm, "Abdomen", -p_yaw, 0.0, -p_roll)
		head_pitch = -pitch_total if spec.get("head_level", False) else 0.0
		_turn_bone(arm, "Neck", -yaw_total * HEAD_KEEP * 0.4, head_pitch * 0.45, 0.0)
		_turn_bone(arm, "Head", -yaw_total * HEAD_KEEP * 0.6, head_pitch * 0.55, 0.0)
		if by_head:
			head = Vector(_from_blender(arm.matrix_world.inverted() @ vb.bone_world(arm, "Head").translation))
			if head_home is None:
				head_home = head
				continue
		# The collarbones: "shoulder" / "off_shoulder" keys (forward, raise)
		# reach the shoulder out with the arm and lift it with a high hand,
		# so shoulder, elbow and hand work as one chain.
		for s, key in (("R", "shoulder"), ("L", "off_shoulder")):
			if key in keys:
				fwd, raise_ = sample_point(keys[key], frame).to_tuple()[:2]
				side = 1.0 if s == "R" else -1.0
				_turn_bone(arm, "Shoulder." + s, fwd * side, 0.0, -raise_ * side)
		# Hands: the grip frame from the keys, turned into the wrist goal.
		for s, key in (("R", "hand"), ("L", "off")):
			if key not in keys:
				continue
			k = keys[key]
			pos = sample_point([(f, p, e) for f, p, _b, _e, e in k], frame)
			rot = sample_frame([(f, b, ed, e) for f, _p, b, ed, e in k], frame)
			if s == "R" and cut is not None:
				rot = _in_cut(rot, cut, frame)
			grip = rot.to_4x4()
			if spec.get("hands_from_shoulder", False):
				pos = Vector(_from_blender(arm.matrix_world.inverted() @ vb.bone_world(arm, "UpperArm." + s).translation)) \
						+ pos * arm_scale
			# "off_from_shoulder": the same for the empty hand alone (a free arm
			# swung by `blocking._free_arm`), so its elbow is the pole's to say.
			swung = s == "L" and spec.get("off_from_shoulder", False)
			if swung:
				pos = Vector(_from_blender(arm.matrix_world.inverted() @ vb.bone_world(arm, "UpperArm.L").translation)) + pos * arm_scale
			with_head = Vector()
			if key in by_head:
				along, up = sample_point(by_head[key], frame).to_tuple()[:2]
				gone = head - head_home
				with_head = Vector((gone.x * along, gone.y * up, gone.z * along))
			pos = pos if swung else pos + with_head + fit_hand
			grip.translation = arm.matrix_world @ to_blender(pos)
			wrist = grip @ grip_in_wrist[s].inverted()
			# The wrist never past `ARM_REACH` of the arm's length from the
			# shoulder, so the elbow keeps a bend and never locks straight.
			shoulder = vb.bone_world(arm, "UpperArm." + s).translation
			reach = sum(arm.pose.bones[b + s].length for b in ("UpperArm.", "LowerArm."))
			out = wrist.translation - shoulder
			if _reach_soft is not None and out.length > reach * _reach_soft:
				# Eased in toward the most (a clip's "soft_reach" share on):
				# clamped hard, an arm swung out to it stopped dead there for
				# frames, then snapped away (the run's arms).
				over = (out.length / reach - _reach_soft) / (_reach_most - _reach_soft)
				wrist.translation = shoulder + out.normalized() * reach * (_reach_soft + (_reach_most - _reach_soft) * math.tanh(over))
			elif out.length > reach * _reach_most:
				wrist.translation = shoulder + out.normalized() * reach * _reach_most
			goals[s].matrix_world = _tail_goal(arm, "Wrist." + s, wrist)
			pole_key = "elbow" if s == "R" else "off_elbow"
			if pole_key in keys:
				# The elbow runs a little ahead of the hand, so it leads the
				# cut and the forearm follows.
				pole_at = sample_point(keys[pole_key], frame if swung else frame + ELBOW_LEAD)
				if swung:
					pole_at = Vector(_from_blender(arm.matrix_world.inverted() @ vb.bone_world(arm, "UpperArm.L").translation)) + pole_at * arm_scale
				if spec.get("hands_from_shoulder", False):
					pole_at = Vector(_from_blender(arm.matrix_world.inverted() @ vb.bone_world(arm, "UpperArm." + s).translation)) \
							+ pole_at * arm_scale
				poles[s].location = arm.matrix_world @ to_blender(pole_at if swung else pole_at + with_head + fit_elbow[s])
		for s in ("R", "L"):
			fk = "foot_" + s
			if fk in keys:
				m = (soles[s][0] if flat else rest_world["Foot." + s]).copy()
				if absolute:
					at = arm.matrix_world @ to_blender(sample_point(keys[fk], frame) * leg_scale)
					off = at - m.translation
				else:
					off = to_blender(sample_point(keys[fk], frame))
				# "steps" ({side: [(from, to, height), ...]}): the foot picked up
				# over the ground it crosses between those frames.
				for start, end, high in spec.get("steps", {}).get(s, ()):
					if start < frame < end:
						t = (frame - start) / (end - start)
						off.z += high * math.sin(math.pi * t * t * (3.0 - 2.0 * t))
				m.translation = m.translation + off
				# The knee's pole goes with the foot (sideways and along), so a
				# foot set wide or stepped in keeps its knee over the toes
				# instead of caving in toward where the foot stood at rest.
				# "knee_out" (metres) leads the pole further out still, so the
				# knee opens over the toes of a foot set wide.
				if spec.get("knees_follow", False):
					out = spec.get("knee_out", 0.0) * (1.0 if s == "L" else -1.0)
					if absolute:
						# Well ahead, in the plane of the hip and the ankle where
						# they are: the knee points ahead over the foot, never led
						# in by the ankle's distance from the stand's wider foot.
						# "knee_yaw" (radians to the left): ahead is that way
						# instead, for legs that run across the body (a strafe).
						hip = vb.bone_world(arm, "UpperLeg." + s).translation
						if "knee_yaw" in spec:
							way = Vector((math.sin(spec["knee_yaw"]), -math.cos(spec["knee_yaw"]), 0.0))
							knees[s].location = (hip + m.translation) * 0.5 + way * 1.2
							knees[s].location.z = knee_rest[s].z
						else:
							knees[s].location = Vector(((hip.x + m.translation.x) * 0.5 + out, knee_rest[s].y, knee_rest[s].z))
					else:
						knees[s].location = knee_rest[s] + Vector((off.x * 2.0 + out, off.y, 0.0))
				# "knee_L" / "knee_R" keys: the way that knee points off the line
				# from the hip to the ankle (a leg folded flat in a slide opens
				# out to its side, never ahead over its foot).
				if "knee_" + s in keys:
					hip = vb.bone_world(arm, "UpperLeg." + s).translation
					way = to_blender(sample_point(keys["knee_" + s], frame)).normalized()
					knees[s].location = (hip + m.translation) * 0.5 + way * 1.2
				if fk + "_turn" in keys:
					# (yaw, heel up): the foot pivots on its ball as the hips
					# turn and the heel lifts as the weight leaves it.
					yaw, heel = sample_point(keys[fk + "_turn"], frame + _ahead(spec, frame, hips_ahead)).to_tuple()[:2]
					r = Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(heel, 4, "X")
					at = soles[s][1].translation + off if flat else m.translation.copy()
					m = Matrix.Translation(at) @ r @ Matrix.Translation(-at) @ m
					if not flat:
						m.translation.z += heel * 0.06
					else:
						# The toes stay flat on the ground as the heel comes up.
						toe = soles[s][1].to_3x3().normalized()
						bend = toe.inverted() @ Matrix.Rotation(-heel, 3, "X") @ toe
						arm.pose.bones["Toe." + s].matrix_basis = bend.to_4x4()
				if fk + "_way" in keys:
					# (toes, instep): which way the foot points and which way its
					# top faces, for one lying on its side or up on its heel.
					way = sample_frame(keys[fk + "_way"], frame) @ frame_from((0, 0, -1), (0, 1, 0)).inverted()
					at = m.translation.copy()
					m = Matrix.Translation(at) @ way.to_4x4() @ Matrix.Translation(-at) @ m
				feet[s].matrix_world = _tail_goal(arm, "Foot." + s, m)
		bpy.context.view_layer.update()
		if "arm" in keys:
			aims.append(_pose_arm(arm, keys["arm"], frame, goals["R"], poles["R"], grip_in_wrist["R"], chest_rest, spec.get("cut")))
			_keep_wrist(arm, goals["L"], "L")
			bpy.context.view_layer.update()
		elif "haft" in keys:
			held_at.append(_hold_haft(arm, keys, frame, chest_rest, arm_scale))
			if "slide" not in keys:
				_keep_wrist(arm, goals["L"], "L")
				bpy.context.view_layer.update()
		else:
			# A held blade's elbow swings to where the wrist bends least; a
			# spec whose elbow poles already say where both elbows go (the
			# run's, from motion capture) says "keyed_elbows".
			if not spec.get("keyed_elbows", False):
				elbow_turn = _choose_elbow(arm, poles["R"], "R", elbow_turn)
			for _pass in range(3):
				for s in ("R", "L"):
					_keep_wrist(arm, goals[s], s)
				bpy.context.view_layer.update()
		# "knee_L_way" / "knee_R_way" (radians to the left of straight ahead):
		# which way each knee points off the line from hip to ankle. The pole
		# only leans the leg that way, so it is swung until the knee is there.
		for _pass in range(KNEE_PASSES):
			for s in ("R", "L"):
				if "knee_" + s + "_way" in keys:
					_turn_knee(arm, knees[s], s, sample_point(keys["knee_" + s + "_way"], frame + _ahead(spec, frame, hips_ahead)).x)
			bpy.context.view_layer.update()
		for name in list(trunk_base.keys()) + ["Toe." + s for s in soles]:
			pb = arm.pose.bones[name]
			pb.keyframe_insert("rotation_quaternion", frame=frame)
			pb.keyframe_insert("location", frame=frame)
		for o in list(goals.values()) + list(poles.values()) + list(feet.values()) + list(knees.values()):
			o.keyframe_insert("location", frame=frame)
			o.keyframe_insert("rotation_euler", frame=frame)
		# Bones the spec leaves alone keep the base pose.
		if frame in (0, spec["frames"]):
			for b in arm.pose.bones:
				if b.name not in trunk_base:
					b.keyframe_insert("rotation_quaternion", frame=frame)
					b.keyframe_insert("location", frame=frame)
	if aims:
		_turn_hands(arm, aims, goals["R"], grip_in_wrist["R"], spec["marks"].get("hit", 0))
	if held_at:
		held = _hold_hafts(arm, spec, held_at, goals, poles, grip_in_wrist)
	_bake(arm, spec)
	if held_at:
		_lay_arms(arm, spec, held)
	if spec.get("hinged_legs", False):
		_lay_legs(arm, spec)
	if "upper_from" in spec:
		_upper_from(arm, spec, fist.keys())
	for o in list(goals.values()) + list(poles.values()) + list(feet.values()):
		bpy.data.objects.remove(o)
	for o in [o for o in bpy.data.objects if o.name.startswith("knee_pole")]:
		bpy.data.objects.remove(o)
	return arm, arm.animation_data.action, held


def _cut_plane(spec: dict):
	"""A cut's window, if the spec names one ("cut": (first frame, last
	frame)): over it the edge is turned to lead the way the blade's tip
	actually travels (the hand's path and the blade's turn together), so the
	sword cuts with its edge, never the flat (Caleb saw it hit flat-on), and
	does not roll about its length as it swings."""
	if "cut" not in spec or "hand" not in spec["keys"]:
		return None
	first, last = spec["cut"]
	k = spec["keys"]["hand"]
	# The edge turns onto the tip's path over the whole windup into the cut
	# and back off it over the whole recovery, so the roll is slow and
	# hidden in moves that already turn the blade.
	frames = [f for f, *_rest in k]
	before = max([f for f in frames if f < first], default=first - 2)
	after = min([f for f in frames if f > last], default=last + 2)
	return (k, first, last, before, after)


## How far out along the blade the tip's path is measured (metres).
TIP = 0.6


def _tip(k: list, frame: float) -> Vector:
	pos = to_blender(sample_point([(f, p, e) for f, p, _b, _e, e in k], frame))
	blade = sample_frame([(f, b, ed, e) for f, _p, b, ed, e in k], frame).col[2]
	return pos + blade * TIP


def _in_cut(rot: Matrix, cut: tuple, frame: float) -> Matrix:
	"""`rot` with its edge leading the tip's path, eased in from the hand
	key before the cut and out to the one after."""
	k, first, last, before, after = cut
	if frame <= before or frame >= after:
		return rot
	blade = rot.col[2].copy()
	at = min(max(frame, first), last)
	# Ahead from the cut's first frame (where the windup still drifts
	# back), centred after it.
	way = _tip(k, at + 1.0) - _tip(k, at) if at == first else _tip(k, min(at + 0.5, last)) - _tip(k, at - 0.5)
	edge = way - blade * way.dot(blade)
	if edge.length < 1e-4:
		return rot
	edge.normalize()
	flat = frame_from(_from_blender(blade), _from_blender(edge)).to_quaternion()
	share = 1.0
	if frame < first:
		share = EASES["inout"]((frame - before) / float(first - before))
	elif frame > last:
		share = EASES["inout"]((after - frame) / float(after - last))
	q = rot.to_quaternion()
	if q.dot(flat) < 0.0:
		flat.negate()
	return q.slerp(flat, share).to_matrix()


def _from_blender(v: Vector) -> tuple:
	return (-v.x, v.z, v.y)


def _grip_world(arm, s: str) -> Matrix:
	"""The closed fist's grip frame, as `vb.hold` finds it."""
	return vb.grip_frame(arm, s)


def _vec_to_arm(arm, v: Vector) -> Vector:
	return arm.matrix_world.to_3x3().inverted() @ v


def _turn_bone(arm, name: str, yaw: float, pitch: float, roll: float) -> None:
	"""Turns a bone about its head by body-frame angles: yaw about up
	(positive turns the chest to the left), pitch about the body's right
	(positive leans back), roll about its forward."""
	if abs(yaw) + abs(pitch) + abs(roll) < 1e-6:
		return
	_turn_bone_by(arm, name, _body_turn(yaw, pitch, roll))


def _body_turn(yaw: float, pitch: float, roll: float) -> Quaternion:
	"""The body-frame turn `_turn_bone` makes."""
	return Quaternion(Vector((0, 0, 1)), yaw) @ Quaternion(Vector((-1, 0, 0)), pitch) @ Quaternion(Vector((0, -1, 0)), roll)


def _turn_bone_by(arm, name: str, q: Quaternion) -> None:
	"""Turns a bone about its head by `q` (Blender's axes)."""
	pb = arm.pose.bones[name]
	m = pb.matrix.copy()
	head = m.translation.copy()
	r = q.to_matrix().to_4x4()
	pb.matrix = Matrix.Translation(head) @ r @ Matrix.Translation(-head) @ m
	bpy.context.view_layer.update()


## How far the hand may bend off the line of the forearm (degrees), the way a
## wrist holding a sword can (Caleb saw wrists bent 90 degrees and more).
## Past it the hand, and the blade with it, turns back toward the forearm.
WRIST_BEND = 40.0


def wrist_bend(arm, s: str) -> float:
	fa = vb.bone_world(arm, "LowerArm." + s).to_3x3().normalized()
	wr = vb.bone_world(arm, "Wrist." + s).to_3x3().normalized()
	return math.degrees((fa @ Vector((0, 1, 0))).angle(wr @ Vector((0, 1, 0))))


## The elbow search: candidate turns of the elbow about the shoulder-wrist
## line (degrees), and what each kind of wrongness costs against degrees of
## wrist bend.
ELBOW_STEPS = 24
ELBOW_UP_COST = 80.0
ELBOW_IN_COST = 80.0
ELBOW_KEYED_COST = 0.08
ELBOW_JUMP_COST = 0.12


def _choose_elbow(arm, pole, s: str, last):
	"""Swings the elbow round the line from the shoulder to the hand to where
	the forearm best lines up with the way the keyed grip holds the blade
	(the least wrist bend), keeping the elbow from pointing up or in toward
	the body, near the keyed pole and near last frame's choice. Returns the
	turn chosen (radians) for the next frame."""
	shoulder = vb.bone_world(arm, "UpperArm." + s).translation
	wrist = vb.bone_world(arm, "Wrist." + s).translation
	line = (wrist - shoulder)
	if line.length < 1e-4:
		return last
	line.normalize()
	keyed = pole.location.copy()
	mid = shoulder.lerp(wrist, 0.5)
	ref = keyed - mid
	ref = ref - line * ref.dot(line)
	if ref.length < 1e-4:
		ref = Vector((0, 0, -1)) - line * line.z
	ref.normalize()
	out = Vector((-1, 0, 0)) if s == "R" else Vector((1, 0, 0))
	best = None
	for i in range(ELBOW_STEPS):
		turn = math.tau * i / ELBOW_STEPS - math.pi
		way = Quaternion(line, turn) @ ref
		pole.location = mid + way * 0.5
		bpy.context.view_layer.update()
		elbow = vb.bone_world(arm, "LowerArm." + s).translation
		point = elbow - (shoulder + line * (elbow - shoulder).dot(line))
		if point.length > 1e-4:
			point.normalize()
		cost = wrist_bend(arm, s)
		cost += ELBOW_UP_COST * max(0.0, point.z - 0.6)
		cost += ELBOW_IN_COST * max(0.0, -point.dot(out) - 0.3)
		cost += ELBOW_KEYED_COST * abs(math.degrees(turn))
		if os.environ.get("ELBOW_DEBUG") == "2":
			print("cand", round(math.degrees(turn)), round(wrist_bend(arm, s), 1), tuple(round(c, 2) for c in elbow), tuple(round(c, 2) for c in pole.location))
		if last is not None:
			cost += ELBOW_JUMP_COST * abs(math.degrees(math.remainder(turn - last, math.tau)))
		if best is None or cost < best[0]:
			best = (cost, turn, mid + way * 0.5)
	pole.location = best[2]
	bpy.context.view_layer.update()
	if os.environ.get("ELBOW_DEBUG"):
		print("elbow", round(best[0], 1), round(math.degrees(best[1])), round(wrist_bend(arm, s), 1))
	return best[1]


## How far the wrist bends the blade toward the forearm's line (ulnar, the
## little finger's side) and away from it (radial, the thumb's), degrees.
WRIST_ULNAR = 35.0
WRIST_RADIAL = 25.0


def _arm_ways(arm, k: list, frame: float, chest: Matrix) -> tuple:
	way = lambda i: (chest @ to_blender(sample_point([(kk[0], kk[1 + i], kk[4]) for kk in k], frame))).normalized()
	return way(0), way(1), way(2)


def _arm_tip(arm, k: list, frame: float, chest: Matrix, shoulder: Vector) -> Vector:
	"""Where the keys put the blade's tip on `frame` (for the edge's lead)."""
	upper, fore, blade = _arm_ways(arm, k, frame, chest)
	return shoulder + upper * arm.pose.bones["UpperArm.R"].length + fore * arm.pose.bones["LowerArm.R"].length + blade * TIP


## How far the wrist's bend toward the palm or the back of the hand may roll
## the edge round the blade (degrees).
WRIST_FLEX = 50.0


def _pose_arm(arm, k: list, frame: float, goal, pole, grip_in_wrist: Matrix, chest_rest: Matrix, cut=None) -> dict:
	"""Poses the weapon arm from joint keys, the way an animator does: each
	key (frame, upper arm's way, forearm's way, the blade's wished way,
	ease), in the chest's frame so the arm rides the body's turn. The elbow
	sits where the upper arm ends and the hand where the forearm ends.
	Returns what `_turn_hands` needs to turn the hand, once every frame is
	known."""
	chest = vb.bone_world(arm, "Chest").to_3x3().normalized() @ chest_rest.inverted()
	upper, fore, blade = _arm_ways(arm, k, frame, chest)
	shoulder = vb.bone_world(arm, "UpperArm.R").translation
	elbow = shoulder + upper * arm.pose.bones["UpperArm.R"].length
	wrist_at = elbow + fore * arm.pose.bones["LowerArm.R"].length
	goal.matrix_world = _tail_goal(arm, "Wrist.R", Matrix.Translation(wrist_at))
	out = elbow - shoulder.lerp(wrist_at, 0.5)
	pole.location = elbow + (out.normalized() if out.length > 1e-4 else Vector((0, 0, -1))) * 0.4
	bpy.context.view_layer.update()
	way = None
	if cut is not None and cut[0] <= frame <= cut[1]:
		way = _arm_tip(arm, k, frame + 0.5, chest, shoulder) - _arm_tip(arm, k, frame - 0.5, chest, shoulder)
	return {"fore": fore, "blade": blade, "wrist": wrist_at, "way": way}


def _hold_haft(arm, keys: dict, frame: float, chest_rest: Matrix, scale: float) -> dict:
	"""What the "haft" keys say on `frame`, on the trunk as it is posed now:
	(frame, the weapon fist's place from the middle of the shoulders, the way
	the weapon runs out of it, ease), both in the chest's frame, metres on
	the man's arms; "slide" (how far up the weapon the off hand is) and
	"elbows_R" / "elbows_L" (which way an elbow hangs) beside them."""
	chest = vb.bone_world(arm, "Chest").to_3x3().normalized() @ chest_rest.inverted()
	k = keys["haft"]
	shoulders = {s: vb.bone_world(arm, "UpperArm." + s).translation for s in ("R", "L")}
	middle = (shoulders["R"] + shoulders["L"]) * 0.5
	out = {"chest": vb.bone_world(arm, "Chest"), "hold": middle + chest @ to_blender(sample_point([(kk[0], kk[1], kk[3]) for kk in k], frame)) * scale,
			"blade": (chest @ to_blender(_sample_way([(kk[0], kk[2], kk[3]) for kk in k], frame))).normalized()}
	for s in shoulders:
		hint = sample_point(keys["elbows_" + s], frame) if "elbows_" + s in keys else Vector(haft.ELBOWS[s])
		out["S" + s] = shoulders[s]
		out["E" + s] = (chest @ to_blender(hint)).normalized()
		out["T" + s], out["F" + s] = _arm_at_rest(arm, s)
	if "slide" in keys:
		out["slide"] = sample_point(keys["slide"], frame).x
	return out


def _arm_at_rest(arm, s: str) -> tuple:
	"""Which way the upper arm on side `s` would lie, and its elbow fold, in
	the T-pose on the collarbone as it is posed now: what the game reads the
	arm's turn about its own length from (`JointLimits`)."""
	rest = lambda b: (arm.matrix_world @ arm.data.bones[b + s].matrix_local).to_3x3().normalized()
	moved = vb.bone_world(arm, "Shoulder." + s).to_3x3().normalized() @ rest("Shoulder.").inverted()
	return (moved @ rest("UpperArm.").col[1]).normalized(), (moved @ to_blender(Vector((0, 0, -1)))).normalized()


def _sample_way(keys: list, frame: float) -> Vector:
	"""A direction along keys of (frame, way, ease): on the curve through them
	on the unit sphere, so a weapon swings round at an even pace even where two
	keys are far apart."""
	if len(keys) == 1:
		return Vector(keys[0][1]).normalized()
	i, t = _segment(keys, frame)
	ways = [Vector(k[1]).normalized() for k in keys]
	b, c = ways[i], ways[i + 1]
	a = ways[i - 1] if i > 0 else b
	d = ways[i + 2] if i + 2 < len(ways) else c

	def slerp(p: Vector, q: Vector, share: float) -> Vector:
		return p.slerp(q, share) if 1e-4 < p.angle(q) < 3.1 else p.lerp(q, share).normalized()

	def log(at: Vector, to: Vector) -> Vector:
		angle = at.angle(to)
		flat = to - at * to.dot(at)
		return flat.normalized() * angle if flat.length > 1e-6 else Vector()

	def exp(at: Vector, by: Vector) -> Vector:
		return (at * math.cos(by.length) + by.normalized() * math.sin(by.length)) if by.length > 1e-6 else at.copy()

	# Squad: the curve's handles from the ways either side of each key.
	in_b = exp(b, (log(b, a) + log(b, c)) * -0.25)
	in_c = exp(c, (log(c, b) + log(c, d)) * -0.25)
	return slerp(slerp(b, c, t), slerp(in_b, in_c, t), 2.0 * t * (1.0 - t)).normalized()


def _trunk(arm) -> haft.Trunk:
	"""The outline of `arm`'s body that its arms keep out of."""
	to_chest = (arm.matrix_world @ arm.data.bones["Chest"].matrix_local).inverted()
	points = []
	for o in arm.children:
		if o.type != "MESH" or not o.name.startswith(("PartBody", "PartLegs")):
			continue
		names = {g.index: g.name for g in o.vertex_groups}
		onto = to_chest @ o.matrix_world
		for v in o.data.vertices:
			if sum(g.weight for g in v.groups if names[g.group] in ("Chest", "Torso", "Abdomen", "Hips", "Neck")) > 0.5:
				points.append(tuple(onto @ v.co))
	rest = lambda b: np.array(tuple(to_chest @ (arm.matrix_world @ arm.data.bones[b].head_local)))
	return haft.Trunk(np.array(points), [[rest(b + s) for b in ("UpperArm", "LowerArm", "Wrist")] for s in (".R", ".L")])


def _hold_hafts(arm, spec: dict, held_at: list, goals: dict, poles: dict, grip_in_wrist: dict) -> dict:
	"""Puts the hands on what they hold on every frame (`haft.solve`), and
	returns what was found for each arm."""
	of = lambda name: np.array([tuple(h[name]) for h in held_at])
	hold, blade = of("hold"), of("blade")
	n = len(held_at)
	lengths = {s: (arm.pose.bones["UpperArm." + s].length, arm.pose.bones["LowerArm." + s].length) for s in ("R", "L")}
	two = "slide" in held_at[0]
	slide = np.array([h["slide"] for h in held_at]) if two else None
	# A fist is a hand's length past its wrist, the less of it the more the
	# hand is bent off the arm ("fist_past": a thrust lays them in one line).
	past = spec.get("fist_past", 0.045)
	hands = [(of("SR"), np.zeros(n), sum(lengths["R"]) * haft.REACH + past)]
	if two:
		hands.append((of("SL"), slide, sum(lengths["L"]) * haft.REACH + past))
	trunk = _trunk(arm)
	chest = np.array([np.array(h["chest"].inverted()) for h in held_at])
	off = haft.held_off(hold, blade, [along for _, along, _ in hands], trunk, chest)
	move = off + haft._smooth(haft.reachable(hold + off, blade, hands), 2)
	hold = hold + move
	way = None
	if "cut" in spec:
		way = haft.edge_ways(hold, blade, spec.get("tip", 0.8), spec["cut"], spec["marks"])
	found = {"R": haft.solve("R", of("SR"), hold, blade, of("ER"), *lengths["R"], np.array(grip_in_wrist["R"]), way, spec.get("edge", 1.0),
			trunk=trunk, chest=chest, at_rest=(of("TR"), of("FR")))}
	if two:
		found["L"] = haft.solve("L", of("SL"), hold + blade * slide[:, None], blade, of("EL"), *lengths["L"], np.array(grip_in_wrist["L"]),
				trunk=trunk, chest=chest, at_rest=(of("TL"), of("FL")))
	spec["report"] = {"moved": round(float(np.linalg.norm(move, axis=1).max()), 3), "moved_at": int(np.linalg.norm(move, axis=1).argmax()),
			"off_body": [round(float(v), 2) for v in np.linalg.norm(off, axis=1)[::4]],
			"price": round(found["R"]["price"]), **{s: f["report"] for s, f in found.items()}}
	for s, f in found.items():
		for i in range(n):
			m = Matrix(f["turn"][i].tolist()).to_4x4()
			m.translation = Vector(f["wrist"][i])
			goals[s].matrix_world = _tail_goal(arm, "Wrist." + s, m)
			middle = (Vector(held_at[i]["S" + s]) + m.translation) * 0.5
			elbow = Vector(f["elbow"][i])
			bow = elbow - middle
			poles[s].location = elbow + (bow.normalized() if bow.length > 1e-4 else Vector((0, 0, -1))) * 0.4
			for o in (goals[s], poles[s]):
				o.keyframe_insert("location", frame=i)
				o.keyframe_insert("rotation_euler", frame=i)
	return found


## How much of a hand's turn about its forearm the forearm itself takes.
FOREARM_SHARE = 0.5


def _lay_arms(arm, spec: dict, held: dict) -> None:
	"""Lays the baked arms over again from the shoulders, elbows and wrists
	`haft.solve` found: the elbow a plain hinge, the forearm taking an even
	share of the hand's turn. The IK shares that turn out by itself, and once
	it passes half way round it turned the forearm the other way in a single
	frame with the wrist against it, so halfway between the two the game
	showed the hand and the blade spun off somewhere else. The IK's own first
	frame (the stance) says how the bones are rolled."""
	scene = bpy.context.scene
	inside = arm.matrix_world.inverted()
	for s, found in held.items():
		bones = [arm.pose.bones[b + s] for b in ("UpperArm.", "LowerArm.", "Wrist.")]
		rolls, first, last = [], 0.0, None
		for i in range(spec["frames"] + 1):
			scene.frame_set(i)
			shoulder = bones[0].matrix.translation.copy()
			elbow = inside @ Vector(found["elbow"][i])
			wrist = (inside.to_3x3() @ Matrix(found["turn"][i].tolist())).normalized()
			at = inside @ Vector(found["wrist"][i])
			upper, fore = (elbow - shoulder).normalized(), (at - elbow).normalized()
			bow = upper - fore
			planes = [_hinge(upper, bow), _hinge(fore, bow)]
			# How far the hand is turned about the forearm from the elbow's
			# plane, carried on past half way round.
			across = planes[1].inverted() @ wrist
			turn = math.atan2(across[0][2] - across[2][0], across[0][0] + across[2][2])
			last = turn if last is None else last + math.remainder(turn - last, math.tau)
			if i == 0:
				first = last
				rolls = [planes[k].inverted() @ bones[k].matrix.to_3x3().normalized() for k in range(2)]
			_turn_chain(arm, bones, [planes[0] @ rolls[0],
					planes[1] @ Matrix.Rotation((last - first) * FOREARM_SHARE, 3, "Y") @ rolls[1], wrist], i)


def _hinge(way: Vector, bow: Vector) -> Matrix:
	"""The frame of a bone lying along `way` with its joint bowed out to `bow`."""
	out = (bow - way * bow.dot(way)).normalized()
	return Matrix((way.cross(out), way, out)).transposed()


def _turn_chain(arm, bones: list, turns: list, frame: int) -> None:
	"""Keys each of a limb's `bones`, parents first, turned as `turns` says
	(3x3, in the armature's space)."""
	rest = {b.name: b.matrix_local for b in arm.data.bones}
	parent, parent_rest = bones[0].parent.matrix, rest[bones[0].parent.name]
	for bone, turned in zip(bones, turns):
		stood = parent @ parent_rest.inverted() @ rest[bone.name]
		bone.rotation_quaternion = (stood.to_3x3().normalized().inverted() @ turned).to_quaternion()
		bone.keyframe_insert("rotation_quaternion", frame=frame)
		parent = Matrix.Translation(stood.translation) @ turned.to_4x4()
		parent_rest = rest[bone.name]


def _lay_legs(arm, spec: dict) -> None:
	"""Lays the baked legs over again as plain hinges between the hips and
	ankles they were baked with, each knee just the way its keys point it
	("knee_L_way"), for a clip with "hinged_legs". The IK only goes about half
	way there, and in a long lunge it threw the back knee from one side of the
	leg to the other between two frames."""
	scene = bpy.context.scene
	for s in ("R", "L"):
		if "knee_" + s + "_way" not in spec["keys"]:
			continue
		bones = [arm.pose.bones[b + s] for b in ("UpperLeg.", "LowerLeg.", "Foot.")]
		thigh, shin = bones[0].length, bones[1].length
		to_world = arm.matrix_world.to_3x3().normalized()
		rolls = []
		for i in range(spec["frames"] + 1):
			scene.frame_set(i)
			hip, knee, ankle = (b.matrix.translation.copy() for b in bones)
			foot = bones[2].matrix.to_3x3().normalized()
			line = (ankle - hip).normalized()
			way = sample_point(spec["keys"]["knee_" + s + "_way"], i).x
			# The way asked is over the ground: the knee is as far that way as
			# the leg's own slope lets it.
			up = to_world.inverted() @ Vector((0.0, 0.0, 1.0))
			bow = to_world.inverted() @ Vector((math.sin(way), -math.cos(way), 0.0))
			bow = (bow - up * (bow.dot(line) / line.dot(up))).normalized()
			reach = min((ankle - hip).length, (thigh + shin) * 0.999)
			along = (thigh ** 2 - shin ** 2 + reach ** 2) / (2.0 * reach)
			bent = hip + line * along + bow * math.sqrt(max(thigh ** 2 - along ** 2, 0.0))
			end = hip + line * reach
			ways = [(bent - hip).normalized(), (end - bent).normalized()]
			if i == 0:
				own = knee - hip
				own = (own - line * own.dot(line)).normalized()
				rolls = [_hinge((b - a).normalized(), own).inverted() @ bone.matrix.to_3x3().normalized()
						for a, b, bone in ((hip, knee, bones[0]), (knee, ankle, bones[1]))]
			_turn_chain(arm, bones, [_hinge(way_, bow) @ roll for way_, roll in zip(ways, rolls)] + [foot], i)


## How hard the forearm's turn and the edge's roll are held to change evenly
## from frame to frame, against how hard they are held to the keys.
TURN_EVEN = 6.0
ROLL_EVEN = 2.0


def _even(want: list, weight: list, stiff: float) -> list:
	"""The angles nearest `want` (each frame held to it by its `weight`)
	that change speed the least."""
	n = len(want)
	a = np.diag(np.maximum(np.array(weight, dtype=float), 1e-4))
	b = a @ np.array(want, dtype=float)
	bend = np.zeros((n - 2, n))
	for i in range(n - 2):
		bend[i, i:i + 3] = (1.0, -2.0, 1.0)
	return list(np.linalg.solve(a + stiff * bend.T @ bend, b))


def _signed(a: Vector, b: Vector, about: Vector) -> float:
	return math.atan2(a.cross(b).dot(about), a.dot(b))


def _turn_hands(arm, aims: list, goal, grip_in_wrist: Matrix, hit: int) -> None:
	"""Turns the hand on every frame of an arm posed by `_pose_arm`: the
	forearm turns (pronation) to bring the blade round toward its wished
	way, and the wrist tips it toward or away from the forearm's line only
	within a real wrist's range, so the blade follows the arm (Caleb saw
	wrists bent 90 degrees to aim it). Through the cut the wrist also rolls
	an edge onto the tip's path, so the sword cuts with an edge, never the
	flat.

	Both turns are worked out over the whole clip at once. A blade that
	lies along the forearm (a thrust's hit, a sword cocked over the
	shoulder) says nothing about how the forearm is turned, and either edge
	will do for a cut; decided frame by frame, the hand flipped 100 degrees
	and more in one frame there. Now such frames count for little and the
	turn runs evenly through them. The keys hold hardest on the first and
	last frames, so clips still meet at ready, and on the `hit`."""
	bones = arm.data.bones
	wrist_in_fa = bones["LowerArm.R"].matrix_local.to_3x3().normalized().inverted() \
			@ bones["Wrist.R"].matrix_local.to_3x3().normalized()
	grip = grip_in_wrist.to_3x3().normalized()
	b0 = wrist_in_fa @ grip @ Vector((0, 0, 1))
	# The forearm carried from frame to frame without turning about its own
	# length: the pronation is measured against that.
	frames, want, weight = [], [], []
	last = 0.0
	fa = Vector((0, 1, 0)).rotation_difference(aims[0]["fore"]).to_matrix()
	for i, aim in enumerate(aims):
		fore = aim["fore"]
		if i:
			fa = aims[i - 1]["fore"].rotation_difference(fore).to_matrix() @ fa
		frames.append(fa.copy())
		have = fa @ b0
		have_p = have - fore * have.dot(fore)
		want_p = aim["blade"] - fore * aim["blade"].dot(fore)
		turn = _signed(have_p, want_p, fore)
		turn = last + math.remainder(turn - last, math.tau)
		if i == 0 or want_p.length > ALONG:
			last = turn
		want.append(turn)
		weight.append(want_p.length ** 4 * (HELD if i in (0, hit, len(aims) - 1) else 1.0))
	# Where the blade lies along the forearm, turning the forearm rolls the
	# edge: there the cut says how the forearm is turned. Each pass moves
	# the forearm by the roll still missing, so the wrist has little to do.
	turns = _even(want, weight, TURN_EVEN)
	for _pass in range(EDGE_PASSES + 1):
		hands, rolls, sure = [], [], []
		for i, aim in enumerate(aims):
			fore = aim["fore"]
			fa = Matrix.Rotation(turns[i], 3, fore) @ frames[i]
			have = fa @ b0
			tip = math.degrees(have.angle(fore)) - math.degrees(aim["blade"].angle(fore))
			tip = max(-WRIST_RADIAL, min(WRIST_ULNAR, tip))
			hand = Matrix.Rotation(math.radians(tip), 3, have.cross(fore).normalized()) @ fa @ wrist_in_fa
			hands.append(hand)
			roll, sureness = None, 0.2
			if aim["way"] is not None:
				blade, edge = hand @ grip @ Vector((0, 0, 1)), hand @ grip @ Vector((0, 1, 0))
				path = aim["way"] - blade * aim["way"].dot(blade)
				sureness = min(path.length / 0.05, 1.0)
				roll = _signed(edge, path, blade)
			rolls.append(roll)
			sure.append(HELD if i in (0, len(aims) - 1) else sureness)
		# Either edge will do: the nearer one at the hit, and the same one all
		# the way through the cut, worked out from the hit both ways.
		for way in (range(hit, -1, -1), range(hit, len(aims))):
			near = 0.0
			for i in way:
				if rolls[i] is not None:
					near += math.remainder(rolls[i] - near, math.pi)
					rolls[i] = near
		if _pass < EDGE_PASSES:
			ask, firm = list(want), list(weight)
			for i, r in enumerate(rolls):
				if r is not None:
					along = max(1.0 - aims[i]["blade"].cross(aims[i]["fore"]).length / EDGE_ALONG, 0.0) * sure[i]
					if along > 0.0:
						ask[i] = (want[i] * weight[i] + (turns[i] + r) * along) / (weight[i] + along)
						firm[i] = weight[i] + along
			turns = _even(ask, firm, TURN_EVEN)
	most = math.radians(WRIST_FLEX)
	rolls = [0.0 if r is None else max(-most, min(most, r)) for r in rolls]
	rolls = _even(rolls, sure, ROLL_EVEN)
	for i, aim in enumerate(aims):
		m = (Matrix.Rotation(rolls[i], 3, hands[i] @ grip @ Vector((0, 0, 1))) @ hands[i]).to_4x4()
		m.translation = aim["wrist"]
		goal.matrix_world = _tail_goal(arm, "Wrist.R", m)
		goal.keyframe_insert("location", frame=i)
		goal.keyframe_insert("rotation_euler", frame=i)


## How much harder a held frame counts than another.
HELD = 50.0
## A blade closer to the forearm's line than this (the sine of the angle)
## does not say which way round the forearm is turned.
ALONG = 0.35
## Under this (again a sine) turning the forearm is what leads the cut with
## the edge, the more so the nearer the blade lies along it; and how many
## times that is worked out over.
EDGE_ALONG = 0.7
EDGE_PASSES = 4


def _close_off_hand(arm, amount: float) -> None:
	"""Closes the empty hand into a loose fist: its finger bones take the
	weapon hand's grip, mirrored, `amount` of the way (Caleb saw it held
	open like a claw in every frame)."""
	for pb in arm.pose.bones:
		if pb.name.endswith(".L") and pb.name.startswith(FINGERS):
			other = arm.pose.bones.get(pb.name[:-2] + ".R")
			if other is None:
				continue
			q = other.matrix_basis.to_quaternion()
			mirrored = Quaternion((q.w, q.x, -q.y, -q.z))
			now = pb.matrix_basis.to_quaternion()
			pb.rotation_mode = "QUATERNION"
			pb.rotation_quaternion = now.slerp(mirrored, amount)
			pb.keyframe_insert("rotation_quaternion", frame=0)
	bpy.context.view_layer.update()


def _keep_wrist(arm, goal, s: str) -> None:
	"""Turns the wrist goal so the hand bends no more than `WRIST_BEND` (or a
	spec's `wrist_most`) off the forearm, about the wrist (eased in from
	`soft_wrist`, when a spec sets it)."""
	fa = vb.bone_world(arm, "LowerArm." + s).to_3x3().normalized()
	wm = vb.bone_world(arm, "Wrist." + s)
	wr = wm.to_3x3().normalized()
	y_fa = fa @ Vector((0, 1, 0))
	y_hand = wr @ Vector((0, 1, 0))
	bent = math.degrees(y_fa.angle(y_hand))
	# Clamped hard, a hand keyed still while the forearm swung (a run's
	# pumping arm) stood still until the bend reached the limit and then
	# turned with the forearm at once, a snap each swing: with
	# `soft_wrist` the bend eases in toward the limit from there.
	most = bent
	if _wrist_soft is not None and bent > _wrist_soft:
		room = _wrist_most - _wrist_soft
		most = _wrist_soft + room * math.tanh((bent - _wrist_soft) / room)
	elif bent > _wrist_most:
		most = _wrist_most
	if bent - most < 1e-4:
		return
	axis = y_hand.cross(y_fa)
	if axis.length < 1e-6:
		return
	q = Quaternion(axis.normalized(), math.radians(bent - most))
	m = (q.to_matrix() @ wr).to_4x4()
	m.translation = wm.translation
	shoulder = vb.bone_world(arm, "UpperArm." + s).translation
	reach = sum(arm.pose.bones[b + s].length for b in ("UpperArm.", "LowerArm."))
	out = m.translation - shoulder
	if out.length > reach * _reach_most:
		m.translation = shoulder + out.normalized() * reach * _reach_most
	goal.matrix_world = _tail_goal(arm, "Wrist." + s, m)


def _bake(arm, spec: dict) -> None:
	"""Bakes what the constraints show into plain keys on every bone, then
	drops the constraints."""
	bpy.context.view_layer.objects.active = arm
	for o in bpy.context.view_layer.objects:
		o.select_set(o == arm)
	bpy.ops.object.mode_set(mode="POSE")
	for b in arm.pose.bones:
		if hasattr(b, "select"):
			b.select = True
		else:
			b.bone.select = True
	bpy.ops.nla.bake(frame_start=0, frame_end=spec["frames"], only_selected=True, visual_keying=True,
			clear_constraints=True, use_current_action=True, bake_types={"POSE"})
	bpy.ops.object.mode_set(mode="OBJECT")
	arm.animation_data.action.name = spec["name"]


def _upper_from(arm, spec: dict, fingers) -> None:
	"""Gives a baked cycle the upper body of a library cycle: a spec's
	"upper_from" is {"clip", "lands" (the share of that clip where its left
	foot lands, laid on this cycle's start), "sway"}. The chest stands and
	the arms, the neck and the head hang on it as they do there on average,
	moving only `sway` of what they move there; the hips and legs stay this
	clip's own, the spine between taking up the difference evenly."""
	given = spec["upper_from"]
	names = ["Neck", "Head"] + list(fingers) + [b + s for s in (".R", ".L") for b in ("Shoulder", "UpperArm", "LowerArm", "Wrist")]
	spine = ("Abdomen", "Torso", "Chest")
	own = arm.animation_data.action
	scene = bpy.context.scene
	vb.play(arm, given["clip"])
	first, last = arm.animation_data.action.frame_range
	count = 40
	chests, poses = [], []
	for i in range(count):
		at = first + (last - first) * ((i / count + given["lands"]) % 1.0)
		scene.frame_set(int(at), subframe=at - int(at))
		chests.append(vb.bone_world(arm, "Chest").to_quaternion())
		poses.append({n: arm.pose.bones[n].matrix_basis.to_quaternion() for n in names})

	def calm(turns: list) -> list:
		mean = Quaternion((0.0, 0.0, 0.0, 0.0))
		for q in turns:
			mean += q if q.dot(turns[0]) >= 0.0 else -q
		mean.normalize()
		return [mean.slerp(q if q.dot(mean) >= 0.0 else -q, given["sway"]) for q in turns]

	chests = calm(chests)
	eased = {n: calm([p[n] for p in poses]) for n in names}

	def at_share(turns: list, share: float) -> Quaternion:
		x = (share % 1.0) * count
		i = int(x) % count
		return turns[i].slerp(turns[(i + 1) % count], x - int(x))

	arm.animation_data.action = own
	if hasattr(own, "slots") and len(own.slots):
		arm.animation_data.action_slot = own.slots[0]
	for frame in range(0, spec["frames"] + 1):
		scene.frame_set(frame)
		share = frame / spec["frames"]
		for i, name in enumerate(spine):
			now = vb.bone_world(arm, "Chest").to_quaternion()
			want = at_share(chests, share)
			back = want @ now.inverted()
			_turn_bone_by(arm, name, Quaternion().slerp(back if back.w >= 0.0 else -back, 1.0 / (len(spine) - i)))
			arm.pose.bones[name].keyframe_insert("rotation_quaternion", frame=frame)
		for name in names:
			arm.pose.bones[name].rotation_quaternion = at_share(eased[name], share)
			arm.pose.bones[name].keyframe_insert("rotation_quaternion", frame=frame)


def check(arm, spec: dict) -> dict:
	"""Measures a baked clip against the melee rules: the weapon grip's
	worst share of the arm's reach, frames where the grip comes into the
	zone in front of the eyes (`_clear_of_face` in the game), and how far
	the blade rolls about its length through the cut."""
	scene = bpy.context.scene
	reach = sum(arm.pose.bones[b].length for b in ("UpperArm.R", "LowerArm.R")) + 0.08
	worst = 0.0
	off_worst = 0.0
	in_face = []
	roll = 0.0
	last_edge = None
	first, last = spec.get("cut", (-1, -1))
	marks = spec.get("marks", {})
	out_of_view = []
	through_body = []
	scene.frame_set(0)
	hip_rest = vb.bone_world(arm, "Hips").translation.z
	chest_rest = _yaw_of(arm, "Chest")
	hips_low = 0.0
	twist = 0.0
	edge_off = 0.0
	last_tip = None
	arm_in_body = []
	for frame in range(0, spec["frames"] + 1):
		scene.frame_set(frame)
		shoulder = vb.bone_world(arm, "UpperArm.R").translation
		grip = _grip_world(arm, "R").translation
		worst = max(worst, (grip - shoulder).length / reach)
		blade_m = _grip_world(arm, "R").to_3x3()
		if first <= frame <= last:
			if last_edge is not None and frame > first:
				was = last_edge - blade_m.col[2] * last_edge.dot(blade_m.col[2])
				if was.length > 1e-6:
					turned = math.degrees(was.normalized().angle(blade_m.col[1]))
					roll += min(turned, 180.0 - turned)
			last_edge = blade_m.col[1].copy()
		off = (_grip_world(arm, "L").translation - vb.bone_world(arm, "UpperArm.L").translation).length
		off_worst = max(off_worst, off / reach)
		g = grip - vb.eye_point(arm)
		# Actor frame: x right = -X, y up = Z, ahead = -Y.
		right, up, ahead = -g.x, g.z, -g.y
		if -0.3 < up < 0.12 and -0.3 < right < 0.15 and 0.0 < ahead < 0.45:
			in_face.append(frame)
		tip = grip + blade_m.col[2] * BLADE_LENGTH
		if "cut" in spec and marks.get("lead", first) < frame <= marks.get("hit", last - 2) + 2 and last_tip is not None:
			way = tip - last_tip
			way = way - blade_m.col[2] * way.dot(blade_m.col[2])
			if way.length > 0.01 and way.length > (tip - last_tip).length * 0.3:
				off = math.degrees(way.normalized().angle(blade_m.col[1]))
				# A double edge: either edge leading is a cut.
				edge_off = max(edge_off, min(off, 180.0 - off))
		last_tip = tip
		for upper, lower in (("UpperArm.R", "LowerArm.R"), ("LowerArm.R", "Wrist.R")):
			a, b = vb.bone_world(arm, upper).translation, vb.bone_world(arm, lower).translation
			if any(_inside_trunk(arm, a.lerp(b, k / 4.0), 0.14) for k in range(1, 5)):
				arm_in_body.append(frame)
				break
		points = [grip + blade_m.col[2] * (BLADE_LENGTH * k / 5.0) for k in range(1, 6)]
		if marks.get("lead", 99) <= frame <= marks.get("hit", -1) and not any(_seen(arm, q) for q in points):
			out_of_view.append(frame)
		if any(_inside_body(arm, q) for q in points[1:]):
			through_body.append(frame)
		hips_low = max(hips_low, hip_rest - vb.bone_world(arm, "Hips").translation.z)
		twist = max(twist, abs(math.remainder(_yaw_of(arm, "Chest") - chest_rest, math.tau)))
	return {"reach_share_max": round(worst, 3), "off_reach_share_max": round(off_worst, 3), "frames_in_face": in_face,
			"cut_roll_degrees": round(roll, 1), "cut_out_of_view": out_of_view, "blade_through_body": through_body,
			"hips_drop": round(hips_low, 3), "twist_degrees": round(math.degrees(twist), 1),
			"edge_off_cut_degrees": round(edge_off, 1), "arm_in_body": arm_in_body}


## How long the checked blade is (metres from the grip), and the first-person
## view it must stay in (`vb.EYE_FOV` tall, 16:9).
BLADE_LENGTH = 0.7
VIEW_ASPECT = 16.0 / 9.0


def _seen(arm, q: Vector) -> bool:
	g = q - vb.eye_point(arm)
	right, up, ahead = -g.x, g.z, -g.y
	if ahead <= 0.05:
		return False
	half = math.tan(math.radians(vb.EYE_FOV) * 0.5)
	return abs(up / ahead) < half and abs(right / ahead) < half * VIEW_ASPECT


def _segment_distance(q: Vector, a: Vector, b: Vector) -> float:
	ab = b - a
	t = max(0.0, min(1.0, (q - a).dot(ab) / max(ab.length_squared, 1e-9)))
	return (q - (a + ab * t)).length


def _inside_trunk(arm, q: Vector, radius: float) -> bool:
	w = lambda b: vb.bone_world(arm, b).translation
	return _segment_distance(q, w("Hips"), w("Neck")) < radius


def _inside_body(arm, q: Vector) -> bool:
	"""True where `q` is inside the trunk or a thigh (rough capsules)."""
	w = lambda b: vb.bone_world(arm, b).translation
	if _segment_distance(q, w("Hips"), w("Neck")) < 0.12:
		return True
	for s in ("L", "R"):
		if _segment_distance(q, w("UpperLeg." + s), w("LowerLeg." + s)) < 0.075:
			return True
	return False


def _yaw_of(arm, bone: str) -> float:
	"""The bone's turn about up, from the way the body faces (-Y)."""
	m = vb.bone_world(arm, bone).to_3x3()
	side = m @ Vector((1, 0, 0))
	return math.atan2(side.y, side.x)


## Bones whose places `reach_track` keeps, in this order: the weapon
## (right) arm's wrist and elbow, then the off (left) arm's, the hips, then
## the two shoulders.
REACH_BONES = ("Wrist.R", "LowerArm.R", "Wrist.L", "LowerArm.L", "Hips", "UpperArm.R", "UpperArm.L")


def reach_track(arm, action) -> list:
	"""Where `action` puts each wrist and elbow, frame by frame, in the
	body's own space as Godot reads it (x right, y up, z back; the
	armature's space): one list of 21 numbers a frame, `REACH_BONES` in
	order. The game aims the arms at these on the move, when the legs and
	hips are the gait's rather than the clip's, so a blow lands where the
	clip lands it whatever the feet do (`MeleeClips`)."""
	vb.play(arm, action.name)
	scene = bpy.context.scene
	out = []
	for frame in range(scene.frame_start, scene.frame_end + 1):
		scene.frame_set(frame)
		row = []
		for name in REACH_BONES:
			p = arm.pose.bones[name].head
			row += [round(p.x, 4), round(p.z, 4), round(-p.y, 4)]
		out.append(row)
	return out


def slide_track(spec: dict) -> list:
	"""How far up the weapon the off hand holds it, frame by frame (metres from
	the weapon hand): the game puts the hand there on the weapon it draws."""
	return [round(sample_point(spec["keys"]["slide"], f).x, 4) for f in range(0, spec["frames"] + 1)]


def export(arm, actions: list, path: str, marks: dict, reach=None, slide=None) -> None:
	"""Writes the armature with only `actions` (no meshes) to a glTF binary
	at `path`, and the clips' timing marks to `<path>.marks.json` (frames at
	`vb.FPS`), since glTF keeps no markers."""
	import json
	for a in list(bpy.data.actions):
		if a not in actions:
			bpy.data.actions.remove(a)
	for o in bpy.context.view_layer.objects:
		o.select_set(o == arm)
	bpy.context.view_layer.objects.active = arm
	arm.animation_data.action = None
	# The limbs' helper bones are placed by the game after every pose
	# (`JointLimits`): keyed at rest here they would only be tracks to play.
	bpy.ops.object.mode_set(mode="EDIT")
	for b in [b for b in arm.data.edit_bones if "Twist" in b.name or "Half" in b.name]:
		arm.data.edit_bones.remove(b)
	bpy.ops.object.mode_set(mode="OBJECT")
	os.makedirs(os.path.dirname(path), exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
			export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True,
			export_frame_step=1, export_anim_single_armature=True, export_skins=True,
			export_def_bones=False, export_optimize_animation_size=False)
	with open(path + ".marks.json", "w") as f:
		data = {"fps": vb.FPS, "clips": marks}
		if reach:
			data["reach"] = reach
		if slide:
			data["slide"] = slide
		json.dump(data, f, indent="\t", sort_keys=True)
		f.write("\n")
