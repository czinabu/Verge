"""The ground roll (Alt), built by `build_clips.py` with its own `build`.

`keyer.py` turns a trunk that stays upright; a roll goes right round, so this
poses the whole body from joint angles (forward kinematics), each laid on the
library's stand, and only the hands are reached for (two-bone IK in the
chest's frame). What makes it a roll and not a dive:

- **It is jumped into** (Caleb's call): the knees load, one leg drives the
  body out long and low, a hand reaches for the ground and the shoulder
  follows it down. `air` is when it leaves the ground, when it is down again
  and how far the hips rise over the straight line between (m).
- **It is never hung in the air.** The hips' height is not keyed: outside the
  leap the body is set down every frame until its lowest skin touches the
  floor (`_ground`), so it goes from the hand to the shoulder, the back and a
  foot as one wheel.
- **It goes over a shoulder**, never the head: the trunk is turned `yaw` as it
  goes over, so the line on the ground runs from one shoulder blade across
  the back to the other hip, the chin tucked away from it.
- **It comes up running.** One foot plants under the body, the other is
  already swinging through, and the last part of the clip (after
  `Actor.roll_time`) is two low running steps for the game to fade the run
  in over.

The `_L` clips go over the left shoulder and the `_R` ones over the right,
legs and trunk mirrored, but the weapon is in the right hand in both: it is
held in against the chest, and the left hand is the one that takes the floor.
`Verge_Roll` is the roll out of a stand and `Verge_Dive` the one out of a
sprint; they differ only until the shoulder touches, on the same times, so the
game mixes the two by the pace it is begun at (`Look.mixed_clip`).

`Verge_Backstep` is the dodge backward: nobody somersaults away from a foe
they cannot see. The front foot (`_L`: the left) shoves off, the back one
catches the body, and the chest stays to the foe.

Times are seconds in the game; the clip is keyed `RATE` times finer than the
30 frames a second Blender writes, and the game plays it that much faster.
Angles are degrees. Actor frame: x right, y up, z back.
"""
import math

import numpy as np

WEAPON = ""
RATE = 2
FPS = 30 * RATE

## What each number in a pose is. `pitch` is how far the pelvis has gone over
## forward (it runs on past 360), `curl` how far the spine is bent forward
## over it, `yaw` the trunk's turn to the left, `twist` the chest's further
## turn, `tilt` its lean to the right, `chin` how far the neck is tucked and
## `look` the head's turn to the left. For the near leg (the rolling
## shoulder's side, "n") and the far one ("f"): the thigh ahead of the trunk
## and out, the knee's bend and the toes pointed.
ANGLES = ("pitch", "curl", "yaw", "twist", "tilt", "chin", "look",
		"n_thigh", "n_out", "n_knee", "n_toe", "f_thigh", "f_out", "f_knee", "f_toe", "along")

# (time, the angles above; `along` is how far the hips are behind the
# actor's own place, m)
# From the shoulder's touch on, the same out of every pace.
TUMBLE = [
	(0.36, 136, 70, 38, 18, 0, 50, 24, 82, 6, 66, 30, 58, 6, 48, 30, -0.02),
	(0.43, 200, 70, 36, 14, 0, 48, 22, 112, 8, 108, 20, 92, 8, 86, 20, 0.04),
	(0.49, 258, 62, 26, 8, 0, 36, 14, 122, 14, 134, 10, 108, 6, 92, 0, 0.10),
	(0.55, 306, 50, 14, 4, 0, 22, 6, 108, 14, 136, 10, 118, 4, 108, -14, 0.12),
	(0.62, 342, 42, 5, 0, 0, 10, 0, 84, 8, 122, 10, 104, 3, 112, -22, 0.08),
	(0.68, 362, 36, 0, 0, 0, 0, 0, 98, 4, 116, 0, 74, 3, 100, -20, 0.02),
	(0.75, 372, 30, 0, 0, 0, -6, 0, 100, 3, 92, -12, 38, 3, 76, 4, 0.00),
	(0.83, 376, 22, 0, 0, 0, -10, 0, 76, 3, 62, -8, 4, 3, 62, 30, 0.00),
	(0.92, 378, 12, 0, 0, 0, -10, 0, 34, 3, 40, -6, 36, 3, 98, 14, 0.00),
	(1.02, 375, 8, 0, 0, 0, -8, 0, -4, 3, 34, 14, 66, 3, 70, -4, 0.00),
]
# From a stand or a walk: down over the front foot and round, a short hop.
SHORT = [
	(0.00, 10, 8, 0, 0, 0, 0, 0, 35, 3, 40, 0, -10, 3, 35, 15, 0.00),
	(0.07, 34, 36, 6, 4, 0, 14, 0, 82, 4, 98, -24, 34, 4, 78, 10, -0.02),
	(0.16, 66, 48, 16, 10, 0, 28, 8, 42, 4, 34, 34, 66, 5, 88, 20, -0.06),
	(0.24, 94, 60, 28, 16, 0, 42, 18, 48, 5, 40, 36, 60, 5, 66, 30, -0.07),
	(0.31, 116, 68, 34, 18, 0, 50, 24, 68, 6, 54, 34, 56, 6, 52, 32, -0.05),
] + TUMBLE
# Out of a sprint: no squat, the stride's own foot throws the body out long
# and flat, the other thigh driving through.
LONG = [
	(0.00, 16, 8, 0, 0, 0, 0, 0, 46, 3, 26, 0, 4, 3, 62, 15, 0.00),
	(0.07, 34, 16, 4, 6, 0, 0, 0, 38, 4, 38, -6, 52, 4, 92, 8, -0.04),
	(0.16, 60, 8, 8, 8, 0, -6, 4, 12, 3, 8, 40, 62, 4, 70, 24, -0.10),
	(0.24, 90, 8, 18, 14, 0, 4, 10, 8, 4, 16, 42, 30, 5, 40, 38, -0.12),
	(0.31, 116, 42, 30, 18, 0, 38, 20, 40, 5, 32, 36, 44, 6, 42, 36, -0.08),
] + TUMBLE
# The step back: the near leg is the front one, which shoves the body off
# backward; the other reaches behind and catches it. The chest stays to the foe.
BACKSTEP = [
	(0.00, 6, 6, 0, 0, 0, 0, 0, 26, 4, 34, -10, -6, 4, 28, 0, 0.00),
	(0.05, 16, 18, 0, 0, 0, -8, 0, 58, 5, 72, -28, 34, 5, 74, -20, 0.00),
	(0.12, 4, 12, 0, 0, 0, -4, 0, 32, 5, 14, 22, -14, 5, 36, 20, 0.02),
	(0.22, 12, 22, 0, 0, 0, -10, 0, 62, 6, 62, 14, 0, 6, 34, 24, 0.02),
	(0.31, 16, 24, 0, 0, 0, -12, 0, 62, 6, 48, 0, -12, 6, 22, 0, 0.00),
	(0.39, 24, 28, 0, 0, 0, -14, 0, 74, 6, 62, -10, 38, 6, 96, -36, 0.00),
	(0.50, 18, 20, 0, 0, 0, -10, 0, 54, 5, 54, -16, 18, 5, 66, -32, 0.00),
	(0.68, 8, 8, 0, 0, 0, -4, 0, 30, 4, 34, -12, -4, 4, 30, -22, 0.00),
]

## Where the hands are, from their own shoulder in the chest's frame (m, for
## the man's arm), and which way the elbow points: (time, hand, elbow). The
## weapon hand is held in; the free hand takes the floor.
HELD = [
	(0.00, (-0.05, -0.28, -0.26), (0.6, -0.7, 0.4)),
	(0.07, (-0.08, -0.22, -0.28), (0.6, -0.7, 0.3)),
	(0.17, (-0.10, -0.12, -0.33), (0.8, -0.6, 0.1)),
	(0.32, (-0.13, -0.13, -0.27), (0.8, -0.6, 0.1)),
	(0.53, (-0.14, -0.14, -0.26), (0.8, -0.6, 0.1)),
	(0.66, (-0.10, -0.15, -0.30), (0.7, -0.7, 0.1)),
	(0.75, (-0.06, -0.12, -0.35), (0.6, -0.8, 0.1)),
	(1.02, (-0.06, -0.16, -0.33), (0.6, -0.8, 0.2)),
]
FREE_L = [
	(0.00, (0.02, -0.34, -0.22), (-0.5, -0.6, 0.6)),
	(0.07, (0.02, -0.30, -0.16), (-0.6, -0.4, 0.7)),
	(0.16, (0.02, 0.04, -0.44), (-0.9, -0.3, 0.2)),
	(0.24, (0.02, 0.26, -0.36), (-1.0, 0.0, 0.1)),
	(0.31, (0.06, 0.00, -0.42), (-1.0, 0.1, 0.0)),
	(0.36, (0.18, -0.14, -0.30), (-1.0, 0.0, -0.2)),
	(0.45, (0.16, -0.26, -0.24), (-0.8, -0.5, 0.1)),
	(0.55, (0.06, -0.26, -0.32), (-0.8, -0.5, 0.2)),
	(0.66, (0.08, -0.20, -0.36), (-0.7, -0.7, 0.2)),
	(0.75, (0.12, -0.12, -0.42), (-0.6, -0.8, 0.1)),
	(1.02, (0.10, -0.16, -0.38), (-0.6, -0.8, 0.2)),
]
FREE_R = [
	(0.00, (0.02, -0.34, -0.22), (-0.5, -0.6, 0.6)),
	(0.07, (0.02, -0.30, -0.16), (-0.6, -0.4, 0.7)),
	(0.16, (0.02, 0.04, -0.44), (-0.9, -0.3, 0.2)),
	(0.24, (0.02, 0.26, -0.36), (-1.0, 0.0, 0.1)),
	(0.31, (0.10, 0.02, -0.42), (-1.0, 0.1, 0.0)),
	(0.36, (0.12, -0.12, -0.34), (-0.9, -0.3, 0.0)),
	(0.45, (0.14, -0.26, -0.25), (-0.8, -0.5, 0.1)),
	(0.55, (0.02, -0.26, -0.34), (-0.8, -0.5, 0.2)),
	(0.66, (0.08, -0.20, -0.36), (-0.7, -0.7, 0.2)),
	(0.75, (0.12, -0.12, -0.42), (-0.6, -0.8, 0.1)),
	(1.02, (0.10, -0.16, -0.38), (-0.6, -0.8, 0.2)),
]
# Stepping back both hands stay up in front (a weapon's own hold is laid
# over them by the game).
HELD_STEP = [(0.00, (-0.06, -0.16, -0.33), (0.6, -0.8, 0.2)), (0.68, (-0.06, -0.16, -0.33), (0.6, -0.8, 0.2))]
FREE_STEP = [(0.00, (0.10, -0.16, -0.38), (-0.6, -0.8, 0.2)), (0.68, (0.10, -0.16, -0.38), (-0.6, -0.8, 0.2))]


HOP = (0.16, 0.34, 0.05)
LEAP = (0.16, 0.36, 0.17)
STEP = (0.12, 0.31, 0.07)


def _clip(name: str, body: list, near: str, held: list, free: list, air: tuple) -> dict:
	length = body[-1][0]
	return {"name": name, "frames": round(length * FPS), "body": body, "near": near, "held": held, "free": free, "air": air,
			"base": "Idle_Stand", "marks": {"pace": 9.0, "rate": RATE}}


CLIPS = [
	_clip("Verge_Roll_L", SHORT, "L", HELD, FREE_L, HOP),
	_clip("Verge_Roll_R", SHORT, "R", HELD, FREE_R, HOP),
	_clip("Verge_Dive_L", LONG, "L", HELD, FREE_L, LEAP),
	_clip("Verge_Dive_R", LONG, "R", HELD, FREE_R, LEAP),
	_clip("Verge_Backstep_L", BACKSTEP, "L", HELD_STEP, FREE_STEP, STEP),
	_clip("Verge_Backstep_R", BACKSTEP, "R", HELD_STEP, FREE_STEP, STEP),
]

## The spine's share of the curl and the twist, from the pelvis up.
SPINE = (("Abdomen", 0.3), ("Torso", 0.35), ("Chest", 0.35))
## The man's arm (m, shoulder to wrist): the hands' places are scaled to a body's.
ARM = 0.491
## How far over the floor a wrist stays (m), and how much of the arm's
## length it may reach.
WRIST_UP = 0.06
REACH = 0.97
## Actor frame to Blender's (x to the right -> -x, y up -> z, z back -> y).
TO_B = np.array([[-1.0, 0.0, 0.0], [0.0, 0.0, 1.0], [0.0, 1.0, 0.0]])


def curve(keys: list, t: float) -> np.ndarray:
	"""A smooth curve through (time, values...) keys (cubic Hermite, each
	key's slope limited so it never swings past its neighbours)."""
	ts = [k[0] for k in keys]
	vs = [np.array(k[1:], dtype=float) for k in keys]
	if t <= ts[0]:
		return vs[0]
	if t >= ts[-1]:
		return vs[-1]
	i = int(np.searchsorted(ts, t, side="right")) - 1

	def slope(j: int) -> np.ndarray:
		if j == 0 or j == len(ts) - 1:
			a, b = (0, 1) if j == 0 else (j - 1, j)
			return (vs[b] - vs[a]) / (ts[b] - ts[a])
		h0, h1 = ts[j] - ts[j - 1], ts[j + 1] - ts[j]
		d0, d1 = (vs[j] - vs[j - 1]) / h0, (vs[j + 1] - vs[j]) / h1
		m = (d0 * h1 + d1 * h0) / (h0 + h1)
		most = 3.0 * np.minimum(np.abs(d0), np.abs(d1))
		return np.where(d0 * d1 <= 0.0, 0.0, np.clip(m, -most, most))

	h = ts[i + 1] - ts[i]
	u = (t - ts[i]) / h
	return ((2 * u ** 3 - 3 * u ** 2 + 1) * vs[i] + (u ** 3 - 2 * u ** 2 + u) * h * slope(i)
			+ (3 * u ** 2 - 2 * u ** 3) * vs[i + 1] + (u ** 3 - u ** 2) * h * slope(i + 1))


def _hands(keys: list, t: float) -> tuple:
	v = curve([(k[0],) + tuple(k[1]) + tuple(k[2]) for k in keys], t)
	return v[:3], v[3:]


def rot(axis: str, degrees: float) -> np.ndarray:
	a = math.radians(degrees)
	c, s = math.cos(a), math.sin(a)
	return {"x": np.array([[1, 0, 0], [0, c, -s], [0, s, c]]), "y": np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]),
			"z": np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])}[axis]


def _unit(v: np.ndarray) -> np.ndarray:
	return v / max(float(np.linalg.norm(v)), 1e-9)


def _frame(along: np.ndarray, across: np.ndarray) -> np.ndarray:
	"""Axes along a bone and across its hinge."""
	y = _unit(along)
	x = _unit(across - y * float(across @ y))
	return np.stack([x, y, np.cross(x, y)], axis=1)


def turns(spec: dict, t: float) -> dict:
	"""Each bone's turn from the stand (actor frame), all but the arms."""
	p = dict(zip(ANGLES, curve(spec["body"], t)))
	near = spec["near"]
	# As keyed it goes over the right shoulder (the trunk turned left).
	m = 1.0 if near == "R" else -1.0
	q = {}
	q["Hips"] = rot("x", -p["pitch"]) @ rot("y", m * p["yaw"]) @ rot("z", -m * p["tilt"])
	up = q["Hips"]
	for bone, share in SPINE:
		up = up @ rot("x", -p["curl"] * share) @ rot("y", m * p["twist"] * share)
		q[bone] = up
	q["Neck"] = up @ rot("x", -p["chin"] * 0.6) @ rot("y", m * p["look"] * 0.5)
	q["Head"] = q["Neck"] @ rot("x", -p["chin"] * 0.4) @ rot("y", m * p["look"] * 0.5)
	for side in ("L", "R"):
		k = "n_" if side == near else "f_"
		out = 1.0 if side == "R" else -1.0
		q["Shoulder." + side] = up
		q["UpperLeg." + side] = q["Hips"] @ rot("z", out * p[k + "out"]) @ rot("x", p[k + "thigh"])
		q["LowerLeg." + side] = q["UpperLeg." + side] @ rot("x", -p[k + "knee"])
		q["Foot." + side] = q["LowerLeg." + side] @ rot("x", -p[k + "toe"])
		q["Toe." + side] = q["Foot." + side]
	q["along"] = p["along"]
	return q


def _ground(arm, skins: list, deps) -> float:
	"""The height of the body's lowest skin (the arms left out)."""
	low = 1e9
	for o, keep in skins:
		ev = o.evaluated_get(deps)
		mesh = ev.to_mesh()
		co = np.empty(len(mesh.vertices) * 3)
		mesh.vertices.foreach_get("co", co)
		w = np.array(o.matrix_world)
		z = co.reshape(-1, 3) @ w[2, :3] + w[2, 3]
		low = min(low, float(z[keep].min()))
		ev.to_mesh_clear()
	return low


def _skins(arm) -> list:
	"""The body's skinned meshes, each with which vertices are not an arm's."""
	out = []
	import bpy
	for o in bpy.data.objects:
		if o.type != "MESH" or o.hide_viewport or o.find_armature() is not arm:
			continue
		arms = {g.index for g in o.vertex_groups if g.name.startswith(("UpperArm", "LowerArm", "Wrist", "Index", "Middle", "Ring", "Pinky", "Thumb"))}
		keep = np.array([sum(g.weight for g in v.groups if g.group in arms) < 0.3 for v in o.data.vertices])
		if keep.any():
			out.append((o, keep))
	return out


def build(spec: dict, body: str = "m", arm=None, seen=None) -> tuple:
	"""Keys `spec` on `body` (or on `arm`, a body loaded already); returns
	(armature, action). `seen(frame, arm)` is called on each posed frame."""
	import bpy
	from mathutils import Matrix, Vector
	import keyer
	import vb
	if arm is None:
		vb.fresh()
		arm = vb.load_body(body)
	base = keyer._pose_from(arm, spec["base"], 0)
	fist = keyer._pose_from(arm, "Sword_Idle", 0, [b.name for b in arm.pose.bones if b.name.startswith(keyer.FINGERS) and b.name.endswith(".R")])
	base.update(fist)
	action = bpy.data.actions.new(spec["name"])
	arm.animation_data.action = action
	scene = bpy.context.scene
	scene.frame_start, scene.frame_end = 0, spec["frames"]
	for b in arm.pose.bones:
		b.rotation_mode = "QUATERNION"
		b.matrix_basis = base[b.name].copy()
	bpy.context.view_layer.update()
	to_arm = np.array(arm.matrix_world.to_3x3().normalized()).T
	size = arm.matrix_world.to_scale()[0]
	stand = {b.name: np.array(vb.bone_world(arm, b.name).to_3x3().normalized()) for b in arm.pose.bones}
	at = {b.name: TO_B.T @ np.array(vb.bone_world(arm, b.name).translation) for b in arm.pose.bones}
	hips_home = np.array(vb.bone_world(arm, "Hips").translation)
	skins = _skins(arm)
	arms = {}
	for s in ("L", "R"):
		upper, fore = at["LowerArm." + s] - at["UpperArm." + s], at["Wrist." + s] - at["LowerArm." + s]
		# The hinge's axis as the arm hangs: across the body.
		hinge = _unit(np.cross(upper, fore)) if np.linalg.norm(np.cross(_unit(upper), _unit(fore))) > 0.05 else np.array([1.0, 0.0, 0.0])
		arms[s] = {"upper": float(np.linalg.norm(upper)), "fore": float(np.linalg.norm(fore)),
				"upper0": _frame(upper, hinge), "fore0": _frame(fore, hinge)}

	def put(bone: str, turn: np.ndarray, head=None) -> None:
		pb = arm.pose.bones[bone]
		world = TO_B @ turn @ TO_B.T @ stand[bone]
		m = Matrix((to_arm @ world).tolist()).to_4x4()
		m.translation = pb.matrix.translation if head is None else arm.matrix_world.inverted() @ Vector(head)
		pb.matrix = m
		bpy.context.view_layer.update()

	order = ["Hips"] + [b for b, _ in SPINE] + ["Neck", "Head", "Shoulder.L", "Shoulder.R"] \
			+ [b + s for s in (".L", ".R") for b in ("UpperLeg", "LowerLeg", "Foot", "Toe")]

	def lay(q: dict) -> np.ndarray:
		"""Poses all but the arms; returns where the hips are, set down on the floor."""
		for b in arm.pose.bones:
			b.matrix_basis = base[b.name].copy()
		bpy.context.view_layer.update()
		place = hips_home + TO_B @ np.array([0.0, 0.0, q["along"] * size])
		for bone in order:
			put(bone, q[bone], place if bone == "Hips" else None)
		place[2] -= _ground(arm, skins, bpy.context.evaluated_depsgraph_get())
		return place

	off, down, rise = spec["air"]
	off_at, down_at = lay(turns(spec, off))[2], lay(turns(spec, down))[2]
	for frame in range(0, spec["frames"] + 1):
		t = frame / FPS
		q = turns(spec, t)
		place = lay(q)
		if off < t < down:
			u = (t - off) / (down - off)
			place[2] = max(place[2], off_at + (down_at - off_at) * u + 4.0 * rise * size * u * (1.0 - u))
		put("Hips", q["Hips"], place)
		for s, keys in (("R", spec["held"]), ("L", spec["free"])):
			a = arms[s]
			hand, pole = _hands(keys, t)
			most = (a["upper"] + a["fore"]) * REACH
			shoulder = TO_B.T @ np.array(vb.bone_world(arm, "UpperArm." + s).translation)
			wrist = shoulder + q["Chest"] @ (hand * (a["upper"] + a["fore"]) / ARM)
			wrist[1] = max(wrist[1], WRIST_UP)
			line = wrist - shoulder
			far = min(float(np.linalg.norm(line)), most)
			line = _unit(line)
			out = q["Chest"] @ pole
			out = _unit(out - line * float(out @ line))
			along = (a["upper"] ** 2 + far ** 2 - a["fore"] ** 2) / (2.0 * far)
			elbow = shoulder + line * along + out * math.sqrt(max(a["upper"] ** 2 - along ** 2, 0.0))
			wrist = shoulder + line * far
			upper, fore = elbow - shoulder, wrist - elbow
			hinge = np.cross(upper, fore)
			turn_fore = _frame(fore, hinge) @ a["fore0"].T
			put("UpperArm." + s, _frame(upper, hinge) @ a["upper0"].T)
			put("LowerArm." + s, turn_fore)
			put("Wrist." + s, turn_fore)
		if seen is not None:
			seen(frame, arm)
		for b in arm.pose.bones:
			b.keyframe_insert("rotation_quaternion", frame=frame)
			b.keyframe_insert("location", frame=frame)
	keyer_fix(arm, action)
	return arm, action


def keyer_fix(arm, action) -> None:
	"""Keeps each bone's turn on the same side of the sphere from key to key,
	so a player that blends straight never takes the long way round."""
	import vb  # noqa: F401
	curves = {}
	for layer in action.layers:
		for strip in layer.strips:
			for bag in strip.channelbags:
				for c in bag.fcurves:
					if c.data_path.endswith("rotation_quaternion"):
						curves.setdefault(c.data_path, {})[c.array_index] = c
	for four in curves.values():
		last = None
		for i in range(len(four[0].keyframe_points)):
			v = np.array([four[k].keyframe_points[i].co[1] for k in range(4)])
			if last is not None and float(v @ last) < 0.0:
				v = -v
				for k in range(4):
					four[k].keyframe_points[i].co[1] = v[k]
			last = v
