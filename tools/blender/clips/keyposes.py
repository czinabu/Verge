"""Builds a walking or running cycle from a handful of key poses, for `keyer.py`.

A cycle is written the way an animator blocks it: for one leg, from the
moment its foot lands, what the thigh and the knee do at each key pose of
the swing; for the arm across from it, where the upper arm and the elbow
are; and how the hips ride and turn. Everything is a joint angle in
degrees, so a pose can be checked against a real runner's. The other side
is the same half a cycle later, so both sides always swing alike.

The one thing not posed is the foot on the ground: while it is down its
ball goes back under the body at exactly `pace`, and the leg is solved to
reach it, so a planted foot stays planted. The solved poses and the key
poses then share one closed smooth curve per joint, so the leg runs into
and out of the ground without a corner.

Shares of a cycle run from 0 (the foot lands) round to 1. Angles: a thigh
or an upper arm is ahead of hanging straight down when positive (the arm
against the trunk, the thigh against the vertical), a knee or an elbow is
0 straight, and a foot's `ankle` points the toes when positive.
"""
import math

import numpy as np

## The man's arm (m), as `keyer.py` scales it to each body.
UPPER_ARM = 0.25
FOREARM = 0.375
## The man's leg on the rig as measured on `body_m.glb` standing (m): the
## thigh and the shin, how far under the hips bone the hip joints sit
## (negative: over it), the ankle's height over a flat foot, and how far
## the ball of the foot is ahead of the ankle and under it, and how far the
## heel is behind it.
LEG = {"thigh": 0.429, "shin": 0.459, "hip_drop": -0.022, "ankle": 0.087, "ball_ahead": 0.143, "ball_under": 0.072,
		"heel_behind": 0.05}
## The leg the sprint was posed for, before the rig was measured: its hip
## joints 8 cm too low and its ankle 4 cm too high, so the clip's legs come
## out straighter than its poses say and `Locomotion.settle_reach` bends them
## back in the game. The sprint was approved as it looks with it; key new
## cycles for `LEG`.
SPRINT_LEG = {"thigh": 0.45, "shin": 0.438, "hip_drop": 0.06, "ankle": 0.125, "ball_ahead": 0.11, "ball_under": 0.10}
## What `keyer.py` lifts the ankle by with the heel (m a radian).
KEYER_HEEL = 0.06
## Frames keyed past each end of the cycle.
PAD = 4
## Keys for each frame at 30 a second.
RATE = 2


class Loop:
	"""A closed curve through (share, value) keys, smooth to its second
	derivative all the way round."""

	def __init__(self, keys: list):
		keys = sorted((t % 1.0, float(v)) for t, v in keys)
		self.t = np.array([k[0] for k in keys])
		self.v = np.array([k[1] for k in keys])
		n = len(keys)
		self.h = np.array([(self.t[(i + 1) % n] - self.t[i]) % 1.0 for i in range(n)])
		a = np.zeros((n, n))
		b = np.zeros(n)
		for i in range(n):
			before, after = self.h[i - 1], self.h[i]
			a[i, i - 1] += before
			a[i, i] += 2.0 * (before + after)
			a[i, (i + 1) % n] += after
			b[i] = 6.0 * ((self.v[(i + 1) % n] - self.v[i]) / after - (self.v[i] - self.v[i - 1]) / before)
		self.m = np.linalg.solve(a, b)

	def __call__(self, t: float) -> float:
		t %= 1.0
		n = len(self.t)
		i = int(np.searchsorted(self.t, t, side="right")) - 1
		h = self.h[i]
		u = (t - self.t[i]) % 1.0
		j = (i + 1) % n
		w = h - u
		return float(self.m[i] * w ** 3 / (6 * h) + self.m[j] * u ** 3 / (6 * h)
				+ (self.v[i] / h - self.m[i] * h / 6) * w + (self.v[j] / h - self.m[j] * h / 6) * u)


def _twice(keys: list) -> Loop:
	"""A curve that repeats every half cycle (what both legs do alike, the
	hips' rise and fall)."""
	return Loop([(t, v) for t, v in keys] + [(t + 0.5, v) for t, v in keys])


def _leg_to(leg: dict, back: float, down: float) -> tuple:
	"""The thigh's and the knee's angle (degrees) with the ankle `back` behind
	the hip joint and `down` under it."""
	upper, lower = leg["thigh"], leg["shin"]
	reach = min(math.hypot(back, down), upper + lower - 0.001)
	at_knee = math.acos((upper ** 2 + lower ** 2 - reach ** 2) / (2 * upper * lower))
	at_hip = math.acos((upper ** 2 + reach ** 2 - lower ** 2) / (2 * upper * reach))
	return math.degrees(at_hip - math.atan2(back, down)), 180.0 - math.degrees(at_knee)


def _off_ball(leg: dict, pitch: float) -> tuple:
	"""How far (ahead, up) the ankle sits from the ball of a foot whose heel is
	up by `pitch` (radians). With the toes up instead (a walk's landing) the
	foot stands on its heel, and it is from where the ball will come down."""
	c, s = math.cos(pitch), math.sin(pitch)
	if pitch < 0.0:
		heel, under = leg["heel_behind"], leg["ankle"]
		return (-leg["ball_ahead"] - heel + heel * c + under * s, under * c - heel * s - under + leg["ball_under"])
	return (-leg["ball_ahead"] * c + leg["ball_under"] * s, leg["ball_under"] * c + leg["ball_ahead"] * s)


def _unit(v: tuple) -> tuple:
	length = math.sqrt(sum(c * c for c in v))
	return tuple(c / length for c in v)


def cycle(name: str, frames: int, pace: float, down: float, land_ahead: float, hips: list, heel: list,
		thigh: list, knee: list, ankle: list, arm: list, elbow: list, arm_out: list, hand_in: list,
		lean: float, hips_turn: float, hips_drop: float, chest_turn: float, turn_at: float,
		feet_apart: float, leg: dict = LEG, marks: dict = None, steps: int = 6, closed: float = 0.48,
		hand_trail: float = 0.0) -> dict:
	"""A walking or running cycle as a `keyer.py` spec.

	`frames` at 30 a second and `pace` (m/s) are what the game plays (going
	backward `pace` is negative and the foot lands behind: `land_ahead` below
	0); the
	clip is keyed `RATE` times as finely and the game plays it that much
	faster (its marks' "rate", `Look.use_gait`): a sprint's stride is only 14
	frames long, too few to swing a limb round smoothly. Each
	foot is `down` that share of the cycle, its ball landing `land_ahead` (m)
	in front of the hips. `hips` is the hip joints' height (m) over a half
	cycle and `heel` how far the heel is up (degrees) over the time the foot
	is down (negative: the toes up, the foot on its heel), both as (share of the cycle, value). `thigh`, `knee` and `ankle`
	pose the swing. `arm`, `elbow`, `arm_out` (the upper arm out to its side)
	and `hand_in` (the forearm turned in across the body) pose the arm across
	from the leg. The trunk leans `lean` forward; the hips turn `hips_turn`
	each way and drop `hips_drop` on the swinging side, and the chest turns
	`chest_turn` against them, most at `turn_at`. `leg` is the leg it is posed for, `steps` how many
	times the leg is solved while its foot is down (more for a foot down
	longer), and `closed` how far the hands are closed. The hand trails the
	forearm by `hand_trail` of the cycle: a loose wrist bends back against the
	way the forearm swings and catches up as it slows, so shoulder, elbow and
	hand never turn round all at once (0 holds it straight on the forearm)."""
	rise = _twice(hips)
	heels = [(t / down, v) for t, v in heel]
	sweep = pace * down * frames / 30.0
	thighs, knees, pitches = [], [], []
	for i in range(steps + 1):
		u = i / steps
		t = down * u
		pitch = float(np.interp(u, [k[0] for k in heels], [k[1] for k in heels]))
		ahead, up = _off_ball(leg, math.radians(pitch))
		back = -land_ahead + sweep * u - ahead
		th, kn = _leg_to(leg, back, rise(t) - (leg["ankle"] - leg["ball_under"] + up))
		thighs.append((t, th))
		knees.append((t, kn))
		# The ankle's own bend: the foot against the shin.
		pitches.append((t, pitch - (kn - th)))
	thigh_at = Loop(thighs + thigh)
	knee_at = Loop(knees + knee)
	ankle_at = Loop(pitches + ankle)
	arm_at, elbow_at, out_at, in_at = Loop(arm), Loop(elbow), Loop(arm_out), Loop(hand_in)
	frames *= RATE
	keys = {k: [] for k in ("foot_L", "foot_R", "foot_L_turn", "foot_R_turn", "hips", "turn", "pelvis", "hand",
			"off", "elbow", "off_elbow")}
	rad = math.radians
	for f in range(-PAD, frames + 1 + PAD):
		t = f / frames
		y = rise(t)
		keys["hips"].append((f, (0.0, y + leg["hip_drop"], 0.0), "linear"))
		# Most turned with the left thigh ahead: the hips to the right, the
		# chest to the left.
		swing = math.cos(math.tau * (t - turn_at))
		chest = rad(chest_turn) * swing
		keys["turn"].append((f, (chest, -rad(lean), 0.0), "linear"))
		# The right hip drops while the left foot is down, and the other way.
		drop = rad(hips_drop) * math.cos(math.tau * (t - down * 0.5))
		# The keyer gives the hips a quarter of the chest's turn; taken back.
		keys["pelvis"].append((f, (-rad(hips_turn) * swing - chest * 0.25, drop, 0.0), "linear"))
		for side, off, out in (("L", 0.0, -1.0), ("R", 0.5, 1.0)):
			s = t - off
			th, kn = rad(thigh_at(s)), rad(knee_at(s))
			pitch = kn - th + rad(ankle_at(s))
			ahead = leg["thigh"] * math.sin(th) + leg["shin"] * math.sin(th - kn)
			under = leg["thigh"] * math.cos(th) + leg["shin"] * math.cos(th - kn)
			keys["foot_" + side].append((f, (out * feet_apart, y - under - KEYER_HEEL * pitch, -ahead), "linear"))
			keys["foot_" + side + "_turn"].append((f, (0.0, pitch, 0.0), "linear"))
		# The arm across from each leg: the right hand goes with the left leg.
		for hand, pole, off, out in (("hand", "elbow", 0.0, 1.0), ("off", "off_elbow", 0.5, -1.0)):
			s = t - off
			a = rad(arm_at(s) - lean)
			o, e, i = rad(out_at(s)), rad(elbow_at(s)), rad(in_at(s))
			up = (out * math.sin(o), -math.cos(a) * math.cos(o), -math.sin(a) * math.cos(o))
			fore = (-out * math.sin(i), -math.cos(a + e) * math.cos(i), -math.sin(a + e) * math.cos(i))
			# Where the forearm pointed `hand_trail` ago is where the hand does.
			late = 0.0
			if hand_trail > 0.0:
				late = rad(arm_at(s - hand_trail) + elbow_at(s - hand_trail)) - (rad(arm_at(s)) + e)
			joint = tuple(UPPER_ARM * c for c in up)
			fist = tuple(joint[c] + FOREARM * fore[c] for c in range(3))
			# The fist on along the forearm, the thumb up over it.
			d = -sum(up[c] * fore[c] for c in range(3))
			p = _unit(tuple(-up[c] - d * fore[c] for c in range(3)))
			on = tuple(math.cos(late) * fore[c] + math.sin(late) * p[c] for c in range(3))
			over = tuple(math.cos(late) * p[c] - math.sin(late) * fore[c] for c in range(3))
			keys[hand].append((f, fist, tuple(0.85 * on[c] + 0.53 * over[c] for c in range(3)),
					tuple(0.53 * on[c] - 0.85 * over[c] for c in range(3)), "linear"))
			point = _unit(tuple(joint[c] - 0.5 * (joint[c] + 0.24 * fore[c]) for c in range(3)))
			keys[pole].append((f, tuple(joint[c] + 0.3 * point[c] for c in range(3)), "linear"))
	return {
		"name": name,
		"frames": frames,
		"marks": dict({"pace": abs(pace), "rate": RATE}, **({"heading": math.pi} if pace < 0.0 else {}), **(marks or {})),
		"fist": "Sword_Idle",
		"fist_tight": closed,
		"mirror_fist": True,
		"knees_follow": True,
		"knee_out": 0.0,
		"absolute_legs": True,
		"base": "Idle_Stand",
		"head_level": True,
		"hands_from_shoulder": True,
		"keyed_elbows": True,
		"arm_reach": 0.98,
		"soft_reach": 0.94,
		"soft_wrist": 20.0,
		"keys": keys,
	}
