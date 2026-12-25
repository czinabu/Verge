"""Jumping, falling and landing, for `keyer.py`, posed from scratch.

None of these is played at a pace of its own: the game lays each at the
point the body's own rise and fall has got to (`Locomotion._advance_air`), so
the same poses fit a hop, a full jump and a long drop. Shares of a clip run
from 0 to 1. In the air 0 is the foot leaving the ground, 0.5 the top and 1
the feet meeting the ground again; a landing starts there. With a weapon in
the hands the game takes only the hips and the legs, with nothing in them
the whole body.

A pose is written as joint angles in degrees, as in `keyposes.py`: a thigh
or an upper arm is ahead of hanging straight down when positive (the arm
against the trunk), a knee or an elbow is 0 straight, a foot's `ankle` points
the toes when positive. Frames at 30 a second, the actor frame (x right, y
up, z back).
"""
import math

import numpy as np

from clips.keyposes import FOREARM, KEYER_HEEL, LEG, UPPER_ARM, _leg_to, _off_ball, _unit

WEAPON = ""

## What each side of a pose holds. A leg: thigh, knee, ankle, and how far out
## to its side the foot is (m). An arm: upper arm, elbow, upper arm out to
## its side, forearm turned in across the body.
SIDES = ("leg_L", "leg_R", "arm_L", "arm_R")


def _curve(keys: list, frames: int) -> np.ndarray:
	"""A smooth curve through (share, value) keys, sampled a frame, that never
	overshoots a key (monotone cubic) and is at rest at neither end."""
	t = np.array([k[0] for k in keys], float)
	v = np.array([k[1] for k in keys], float)
	at = np.linspace(0.0, 1.0, frames + 1)
	if len(t) == 1:
		return np.full(frames + 1, v[0])
	h = np.diff(t)
	d = np.diff(v) / h
	m = np.zeros(len(t))
	m[0], m[-1] = d[0], d[-1]
	for i in range(1, len(t) - 1):
		if d[i - 1] * d[i] > 0.0:
			a, b = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
			m[i] = (a + b) / (a / d[i - 1] + b / d[i])
	i = np.clip(np.searchsorted(t, at, side="right") - 1, 0, len(h) - 1)
	u = (at - t[i]) / h[i]
	return ((1 + 2 * u) * (1 - u) ** 2 * v[i] + u * (1 - u) ** 2 * h[i] * m[i]
			+ u * u * (3 - 2 * u) * v[i + 1] + u * u * (u - 1) * h[i] * m[i + 1])


def _ankle(leg: tuple, hip: float) -> tuple:
	"""Where the ankle is (ahead of the hips, over the floor) and the foot's
	pitch (radians, heel up) with the hip joints `hip` over the floor."""
	th, kn = math.radians(leg[0]), math.radians(leg[1])
	ahead = LEG["thigh"] * math.sin(th) + LEG["shin"] * math.sin(th - kn)
	under = LEG["thigh"] * math.cos(th) + LEG["shin"] * math.cos(th - kn)
	return ahead, hip - under, kn - th + math.radians(leg[2])


def _stood(leg: tuple) -> float:
	"""How high the hip joints ride with the ball of that leg's foot on the
	floor."""
	_a, up, pitch = _ankle(leg, 0.0)
	return LEG["ankle"] - LEG["ball_under"] + _off_ball(LEG, pitch)[1] - up


def _planted(hip: float, ahead: float, heel: float, out: float) -> tuple:
	"""The leg with its foot on the floor, the ankle of the flat foot `ahead`
	of the hips and the heel up by `heel` degrees over the ball."""
	pitch = math.radians(heel)
	along, up = _off_ball(LEG, pitch)
	at = ahead + LEG["ball_ahead"] + along
	th, kn = _leg_to(LEG, -at, hip - (LEG["ankle"] - LEG["ball_under"] + up))
	return th, kn, heel - (kn - th), out


def _mirror(pose: dict) -> dict:
	out = dict(pose)
	for a, b in (("leg_L", "leg_R"), ("arm_L", "arm_R")):
		out[a], out[b] = pose[b], pose[a]
	for k in ("turn", "hips_turn", "tip"):
		if k in out:
			out[k] = -out[k]
	return out


def clip(name: str, frames: int, poses: list, flip: bool = False) -> dict:
	"""A move from whole poses: (share, pose) rows, each pose with `hip` (the
	hip joints' height), `back` (the hips behind the body's middle), `lean`,
	`turn` (the chest to the left), `hips_turn` (the pelvis, against it),
	`tip` (the left hip up) and the `SIDES`."""
	if flip:
		poses = [(t, _mirror(p)) for t, p in poses]
	rad = math.radians

	def line(get) -> np.ndarray:
		return _curve([(t, get(p)) for t, p in poses], frames)

	hip = line(lambda p: p["hip"])
	back = line(lambda p: p.get("back", 0.0))
	lean = line(lambda p: p["lean"])
	turn = line(lambda p: p.get("turn", 0.0))
	hips_turn = line(lambda p: p.get("hips_turn", 0.0))
	tip = line(lambda p: p.get("tip", 0.0))
	limbs = {side: [line(lambda p, i=i, side=side: p[side][i]) for i in range(4)] for side in SIDES}
	keys = {k: [] for k in ("foot_L", "foot_R", "foot_L_turn", "foot_R_turn", "hips", "turn", "pelvis", "hand",
			"off", "elbow", "off_elbow")}
	for f in range(frames + 1):
		keys["hips"].append((f, (0.0, hip[f] + LEG["hip_drop"], back[f]), "linear"))
		chest = rad(turn[f])
		keys["turn"].append((f, (chest, -rad(lean[f]), 0.0), "linear"))
		# The keyer gives the hips a quarter of the chest's turn; taken back.
		keys["pelvis"].append((f, (rad(hips_turn[f]) - chest * 0.25, rad(tip[f]), 0.0), "linear"))
		for side, out in (("L", -1.0), ("R", 1.0)):
			leg = [c[f] for c in limbs["leg_" + side]]
			ahead, up, pitch = _ankle(leg, hip[f])
			keys["foot_" + side].append((f, (out * leg[3], up - KEYER_HEEL * pitch, back[f] - ahead), "linear"))
			keys["foot_" + side + "_turn"].append((f, (0.0, pitch, 0.0), "linear"))
		for hand, pole, side, out in (("hand", "elbow", "R", 1.0), ("off", "off_elbow", "L", -1.0)):
			arm, bend, wide, across = [c[f] for c in limbs["arm_" + side]]
			a, e, o, i = rad(arm - lean[f]), rad(bend), rad(wide), rad(across)
			up = (out * math.sin(o), -math.cos(a) * math.cos(o), -math.sin(a) * math.cos(o))
			fore = (-out * math.sin(i), -math.cos(a + e) * math.cos(i), -math.sin(a + e) * math.cos(i))
			joint = tuple(UPPER_ARM * c for c in up)
			fist = tuple(joint[c] + FOREARM * fore[c] for c in range(3))
			d = -sum(up[c] * fore[c] for c in range(3))
			p = _unit(tuple(-up[c] - d * fore[c] for c in range(3)))
			keys[hand].append((f, fist, tuple(0.85 * fore[c] + 0.53 * p[c] for c in range(3)),
					tuple(0.53 * fore[c] - 0.85 * p[c] for c in range(3)), "linear"))
			point = _unit(tuple(joint[c] - 0.5 * (joint[c] + 0.24 * fore[c]) for c in range(3)))
			keys[pole].append((f, tuple(joint[c] + 0.3 * point[c] for c in range(3)), "linear"))
	return {
		"name": name,
		"frames": frames,
		"marks": {},
		"fist": "Sword_Idle",
		"fist_tight": 0.35,
		"mirror_fist": True,
		"knees_follow": True,
		"knee_out": 0.0,
		"absolute_legs": True,
		"base": "Idle_Stand",
		"head_level": True,
		"hands_from_shoulder": True,
		"keyed_elbows": True,
		"arm_reach": 0.98,
		"keys": keys,
	}


## The hip joints' height standing at ease.
STAND = 0.945

# How the feet meet the ground out of a jump on the spot: the balls first,
# the knees already giving, the left foot a little ahead.
_MEET_L = _planted(0.935, 0.15, 12.0, 0.115)
_MEET_R = _planted(0.935, -0.01, 20.0, 0.120)
_MEET = {"hip": 0.935, "back": 0.01, "lean": 9.0, "leg_L": _MEET_L, "leg_R": _MEET_R,
		"arm_L": (20.0, 62.0, 38.0, 4.0), "arm_R": (14.0, 58.0, 40.0, 4.0)}

# The jump on the spot, 0.7 s of it. The game is off the ground the tick the
# key goes down, so there is no crouch to wind up from: it opens on the push
# itself, the ankles, knees and hips snapping straight and the toes the last
# to leave, while the arms throw up ahead. The knees draw up under the body to
# the top, one a little over the other, the arms float out to the sides for
# balance, and coming down the legs open and reach for the ground.
JUMP = clip("Verge_Jump", 42, [
	(0.0, {"hip": STAND + 0.005, "lean": 9.0, "leg_L": (3.0, 7.0, 22.0, 0.105), "leg_R": (-1.0, 6.0, 26.0, 0.105),
		"arm_L": (18.0, 48.0, 12.0, 6.0), "arm_R": (14.0, 46.0, 12.0, 6.0)}),
	(0.10, {"hip": STAND + 0.02, "lean": 5.0, "leg_L": (-4.0, 6.0, 48.0, 0.10), "leg_R": (-9.0, 8.0, 52.0, 0.10),
		"arm_L": (32.0, 88.0, 22.0, 10.0), "arm_R": (26.0, 86.0, 22.0, 10.0)}),
	(0.28, {"hip": STAND + 0.01, "lean": 6.0, "leg_L": (26.0, 56.0, 36.0, 0.10), "leg_R": (6.0, 50.0, 40.0, 0.105),
		"arm_L": (40.0, 98.0, 36.0, 10.0), "arm_R": (33.0, 96.0, 37.0, 10.0)}),
	(0.50, {"hip": STAND, "lean": 11.0, "leg_L": (57.0, 92.0, 16.0, 0.11), "leg_R": (33.0, 84.0, 22.0, 0.115),
		"arm_L": (38.0, 78.0, 45.0, 8.0), "arm_R": (31.0, 76.0, 47.0, 8.0)}),
	(0.72, {"hip": STAND, "lean": 11.0, "leg_L": (43.0, 62.0, 12.0, 0.115), "leg_R": (22.0, 56.0, 14.0, 0.12),
		"arm_L": (32.0, 62.0, 50.0, 5.0), "arm_R": (24.0, 58.0, 52.0, 5.0)}),
	(0.88, {"hip": STAND - 0.01, "lean": 9.0, "leg_L": (26.0, 28.0, 10.0, 0.115), "leg_R": (12.0, 25.0, 8.0, 0.12),
		"arm_L": (24.0, 60.0, 47.0, 4.0), "arm_R": (17.0, 56.0, 49.0, 4.0)}),
	(1.0, _MEET),
])

# The running jump, a leap off one foot onto the other: the right leg drives
# out behind to its toe as the left knee punches up, the stride hangs open
# over the top, and the left leg swings down and reaches for the ground in the
# very pose the run lands in (`RUN` in `gait.py` at its start), so the stride
# goes on from there. The arms go across from the legs as a runner's do,
# wider. The other way round for a jump off the left foot.
_LANDS_L = (30.0, 21.0, 9.0, 0.08)
_LANDS_R = (13.0, 106.0, 2.0, 0.08)
LEAP = [
	(0.0, {"hip": STAND, "lean": 10.0, "turn": -4.0, "hips_turn": 5.0, "leg_L": (52.0, 92.0, 4.0, 0.085), "leg_R": (-24.0, 12.0, 22.0, 0.08),
		"arm_L": (-34.0, 78.0, 27.0, 4.0), "arm_R": (28.0, 100.0, 15.0, 15.0)}),
	(0.14, {"hip": STAND + 0.015, "lean": 7.0, "turn": -6.0, "hips_turn": 7.0, "leg_L": (72.0, 96.0, 6.0, 0.09), "leg_R": (-26.0, 14.0, 44.0, 0.085),
		"arm_L": (-36.0, 76.0, 32.0, 4.0), "arm_R": (50.0, 92.0, 20.0, 16.0)}),
	(0.34, {"hip": STAND + 0.01, "lean": 9.0, "turn": -6.0, "hips_turn": 7.0, "leg_L": (71.0, 74.0, 12.0, 0.09), "leg_R": (-24.0, 40.0, 42.0, 0.09),
		"arm_L": (-30.0, 66.0, 41.0, 4.0), "arm_R": (42.0, 88.0, 34.0, 12.0)}),
	(0.54, {"hip": STAND, "lean": 13.0, "turn": -4.0, "hips_turn": 5.0, "leg_L": (62.0, 52.0, 12.0, 0.09), "leg_R": (-22.0, 60.0, 36.0, 0.09),
		"arm_L": (-22.0, 62.0, 48.0, 4.0), "arm_R": (29.0, 80.0, 44.0, 9.0)}),
	(0.76, {"hip": STAND, "lean": 13.0, "turn": 0.0, "hips_turn": 2.0, "leg_L": (50.0, 32.0, 6.0, 0.085), "leg_R": (-17.0, 80.0, 24.0, 0.085),
		"arm_L": (-22.0, 72.0, 42.0, 4.0), "arm_R": (13.0, 86.0, 36.0, 8.0)}),
	(1.0, {"hip": _stood(_LANDS_L), "lean": 11.0, "turn": 0.0, "hips_turn": 0.0, "leg_L": _LANDS_L, "leg_R": _LANDS_R,
		"arm_L": (-8.0, 98.0, 22.0, 8.0), "arm_R": (-8.0, 96.0, 22.0, 8.0)}),
]

# Falling a long way: the knees soft and never still, the legs treading slowly
# against each other and the arms held wide, working to stay upright.
_FALL = {"hip": STAND, "lean": 12.0, "leg_L": (36.0, 52.0, 16.0, 0.125), "leg_R": (8.0, 46.0, 26.0, 0.13),
		"arm_L": (24.0, 48.0, 64.0, 0.0), "arm_R": (10.0, 44.0, 66.0, 0.0)}
_TREAD = {"hip": STAND, "lean": 12.0, "leg_L": (20.0, 46.0, 22.0, 0.125), "leg_R": (24.0, 54.0, 18.0, 0.13),
		"arm_L": (8.0, 42.0, 70.0, 0.0), "arm_R": (28.0, 50.0, 60.0, 0.0)}


def _between(a: dict, b: dict, w: float) -> dict:
	out = {}
	for k in a:
		out[k] = tuple(x + (y - x) * w for x, y in zip(a[k], b[k])) if isinstance(a[k], tuple) else a[k] + (b[k] - a[k]) * w
	return out


FALL = clip("Verge_Fall", 42, [(i / 12.0, _between(_FALL, _TREAD, 0.5 - 0.5 * math.cos(math.tau * i / 12.0))) for i in range(13)])


# Landing, feet where they met the ground. The heels come down and the hips
# sink back over them with the chest forward, quickest at first; the arms
# drop past the hips and swing on; then the legs push it all up again, slower
# than it went down. `LAND` is what a jump on the spot takes, `LAND_HARD` a
# fall about as far as the legs can take: right down over the thighs.
def _foot(hip: float, back: float, heel_L: float, heel_R: float) -> dict:
	# The balls stay where `_MEET` set them down.
	out = {}
	for side, meet, heel in (("leg_L", _MEET_L, heel_L), ("leg_R", _MEET_R, heel_R)):
		ahead, _up, pitch = _ankle(meet, _MEET["hip"])
		flat = ahead - _off_ball(LEG, pitch)[0] - LEG["ball_ahead"]
		out[side] = _planted(hip, flat - _MEET["back"] + back, heel, meet[3])
	return dict(out, hip=hip, back=back)


LAND = clip("Verge_Land", 30, [
	(0.0, _MEET),
	(0.12, dict(_foot(0.845, 0.03, 0.0, 3.0), lean=17.0, arm_L=(6.0, 46.0, 34.0, 3.0), arm_R=(0.0, 44.0, 35.0, 3.0))),
	(0.28, dict(_foot(0.785, 0.055, 0.0, 0.0), lean=22.0, arm_L=(-4.0, 34.0, 27.0, 3.0), arm_R=(-10.0, 34.0, 27.0, 3.0))),
	(0.50, dict(_foot(0.850, 0.035, 0.0, 0.0), lean=14.0, arm_L=(6.0, 34.0, 20.0, 4.0), arm_R=(0.0, 34.0, 20.0, 4.0))),
	(0.76, dict(_foot(0.920, 0.01, 0.0, 0.0), lean=5.0, arm_L=(6.0, 28.0, 13.0, 5.0), arm_R=(2.0, 28.0, 13.0, 5.0))),
	(1.0, dict(_foot(0.935, 0.0, 0.0, 0.0), lean=2.0, arm_L=(3.0, 22.0, 9.0, 5.0), arm_R=(0.0, 22.0, 9.0, 5.0))),
])
LAND_HARD = clip("Verge_Land_Hard", 30, [
	(0.0, _MEET),
	(0.10, dict(_foot(0.760, 0.06, 0.0, 6.0), lean=24.0, arm_L=(0.0, 40.0, 42.0, 3.0), arm_R=(-8.0, 38.0, 43.0, 3.0))),
	(0.26, dict(_foot(0.560, 0.15, 2.0, 14.0), lean=43.0, arm_L=(30.0, 30.0, 26.0, 8.0), arm_R=(-14.0, 34.0, 38.0, 3.0))),
	(0.40, dict(_foot(0.580, 0.14, 1.0, 11.0), lean=41.0, arm_L=(28.0, 34.0, 24.0, 8.0), arm_R=(-10.0, 34.0, 34.0, 3.0))),
	(0.68, dict(_foot(0.800, 0.05, 0.0, 0.0), lean=22.0, arm_L=(14.0, 36.0, 18.0, 6.0), arm_R=(4.0, 36.0, 20.0, 5.0))),
	(0.88, dict(_foot(0.915, 0.01, 0.0, 0.0), lean=7.0, arm_L=(6.0, 28.0, 12.0, 5.0), arm_R=(2.0, 28.0, 12.0, 5.0))),
	(1.0, dict(_foot(0.935, 0.0, 0.0, 0.0), lean=2.0, arm_L=(3.0, 22.0, 9.0, 5.0), arm_R=(0.0, 22.0, 9.0, 5.0))),
])


CLIPS = [JUMP, clip("Verge_Leap_L", 42, LEAP), clip("Verge_Leap_R", 42, LEAP, True), FALL, LAND, LAND_HARD]
