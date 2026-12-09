"""The natural stand (the empty-handed idle), for `keyer.py`.

The stand the rig builds ("Idle_Stand") is a body at attention: both sides
the same, feet parallel, knees locked, nothing moving (Caleb: the idle and
the movement do not look natural). Nobody stands like that. A person at
rest stands the way this is keyed, after the usual figures for relaxed
standing:

- the weight more on one leg (about 60/40): the hips over toward it and a
  little down, the pelvis dropped on the free side, that knee soft and its
  foot a little ahead and turned out;
- the feet about hip width, toes out a few degrees;
- the chest eased back over the hips, the shoulders level again over the
  tipped pelvis, the head over the standing foot;
- the arms hanging with the elbows a little bent, the hands just ahead of
  the hip seam, never held out from the body;
- and never still: the chest and shoulders rise with each breath (15 a
  minute, 4 s each), and the weight drifts a little over the standing leg
  and back through the loop.

One loop is 8 seconds (two breaths, one drift), so its first and last
frames are the same pose. Frames at 30 a second, the actor frame (x right,
y up, z back). The legs are keyed as shifts from the square stand's.
"""
import math

WEAPON = ""

FRAMES = 240
## A key every this many frames; the keyer runs a curve through them.
STEP = 6

## The weight's side: -1 stands on the left leg, the right one free.
SIDE = -1.0
## How far the hips sit over the standing leg and how far down (m), and how
## far that drifts through the loop.
HIPS_OVER = 0.028
HIPS_DOWN = 0.004
DRIFT = 0.007
## The pelvis dropped on the free side, and the trunk rolled back over it so
## the shoulders sit level (radians).
PELVIS_DROP = 0.05
TRUNK_BACK = 0.035
## The chest eased back over the hips, and how far a breath lifts it more.
EASE_BACK = 0.0
BREATH = 0.006
## How far a breath lifts each shoulder (radians at the collarbone), and
## the hips with it (m).
BREATH_SHOULDER = 0.02
BREATH_RISE = 0.003
## The free foot: ahead of where the square stand has it and out (m), and
## turned out (radians). The standing foot is turned out less.
FREE_AHEAD = 0.04
FREE_OUT = 0.0
FREE_TOES = 0.12
STAND_TOES = 0.06
## The upper arm's and the forearm's lie hanging (x out from the body, y up,
## z back) and the lengths the keys are written for, as `gait.py`.
UPPER = (0.10, -1.0, -0.03)
FORE = (0.05, -1.0, -0.20)
UPPER_ARM = 0.25
FOREARM = 0.42


def _unit(v: tuple) -> tuple:
	length = math.sqrt(sum(c * c for c in v)) or 1.0
	return tuple(c / length for c in v)


def _arm(side: float, sway: float) -> tuple:
	"""A hanging arm on `side` (1 the right), swung `sway` radians forward
	about the shoulder: (fist, thumb, knuckles, elbow pole), from the
	shoulder, as the run's arms are keyed (`gait._from_mocap`)."""
	c, s = math.cos(sway), math.sin(sway)
	up = _unit((UPPER[0] * side, UPPER[1] * c + UPPER[2] * s, -UPPER[1] * s + UPPER[2] * c))
	fore = _unit((FORE[0] * side, FORE[1] * c + FORE[2] * s, -FORE[1] * s + FORE[2] * c))
	elbow = tuple(UPPER_ARM * v for v in up)
	fist = tuple(elbow[i] + FOREARM * fore[i] for i in range(3))
	back = tuple(-v for v in up)
	d = sum(back[i] * fore[i] for i in range(3))
	p = _unit(tuple(back[i] - d * fore[i] for i in range(3)))
	thumb = tuple(0.85 * fore[i] + 0.53 * p[i] for i in range(3))
	knuckles = tuple(0.53 * fore[i] - 0.85 * p[i] for i in range(3))
	wrist = tuple(elbow[i] + 0.24 * fore[i] for i in range(3))
	out = _unit(tuple(elbow[i] - 0.5 * wrist[i] for i in range(3)))
	pole = (elbow[0] + 0.3 * out[0] + side * 0.03, elbow[1] + 0.3 * out[1], elbow[2] + 0.3 * out[2])
	return fist, thumb, knuckles, pole


def _idle() -> dict:
	free = -SIDE
	keys = {"foot_L": [], "foot_R": [], "foot_L_turn": [], "foot_R_turn": [], "hips": [], "turn": [],
			"pelvis": [], "hand": [], "off": [], "elbow": [], "off_elbow": [], "shoulder": [], "off_shoulder": []}
	for f in range(-STEP * 2, FRAMES + STEP * 2 + 1, STEP):
		t = f / FRAMES
		breath = 0.5 - 0.5 * math.cos(math.tau * 2.0 * t)
		drift = math.sin(math.tau * t)
		for name, side in (("L", -1.0), ("R", 1.0)):
			is_free = side == free
			at = (side * FREE_OUT, 0.0, -FREE_AHEAD) if is_free else (0.0, 0.0, 0.0)
			keys["foot_" + name].append((f, at, "linear"))
			# Toes out: the left foot turns to the left (positive).
			keys["foot_" + name + "_turn"].append((f, (-side * (FREE_TOES if is_free else STAND_TOES), 0.0, 0.0), "linear"))
		over = HIPS_OVER + DRIFT * drift
		keys["hips"].append((f, (SIDE * over, -HIPS_DOWN - 0.002 * drift + BREATH_RISE * breath, 0.0), "linear"))
		# The free hip drops; the trunk rolls back the other way over it.
		drop = PELVIS_DROP * (1.0 + 0.15 * drift)
		keys["pelvis"].append((f, (free * 0.03, free * drop, 0.0), "linear"))
		keys["turn"].append((f, (-free * 0.02, EASE_BACK + BREATH * breath, -free * TRUNK_BACK * (1.0 + 0.15 * drift)), "linear"))
		for key, pole, collar, side in (("hand", "elbow", "shoulder", 1.0), ("off", "off_elbow", "off_shoulder", -1.0)):
			# The arm on the standing side hangs a touch further forward,
			# and both drift a little with the breath: never a mirror.
			sway = (0.05 if side == SIDE else -0.02) + 0.012 * breath + 0.01 * drift * side
			fist, thumb, knuckles, at = _arm(side, sway)
			keys[key].append((f, fist, thumb, knuckles, "linear"))
			keys[pole].append((f, at, "linear"))
			keys[collar].append((f, (0.0, BREATH_SHOULDER * breath, 0.0), "linear"))
	return {
		"name": "Verge_Idle",
		"frames": FRAMES,
		"marks": {},
		# The stand's own half-open hands, alike on both sides.
		"fist": "Idle_Stand",
		"mirror_fist": True,
		"knees_follow": True,
		"knee_out": 0.08,
		"base": "Idle_Stand",
		"hands_from_shoulder": True,
		"keyed_elbows": True,
		"arm_reach": 0.99,
		"soft_reach": 0.95,
		"soft_wrist": 20.0,
		"keys": keys,
	}


IDLE = _idle()
CLIPS = [IDLE]
