"""The katana's clips: kenjutsu, both hands on the handle (`haft.py`).

Nothing like the one-handed sword's: the right foot leads, the hips stay
square to the foe and the back upright; every cut is raised over the head
first and falls down the middle of the body, the left hand driving and the
right steering; and each stops where it is meant to, the point still on the
foe. From the right it is a kesa-giri, from the left its mirror, then a
shomen straight down; the heavy is a tsuki from the hip; a string opens a
guard with a kiri-age, rising, and ends with a level cut all the way round.
Frames at 30 a second, metres; fists from the middle of the shoulders, as the
fighter sees them (`blocking.holding`).
"""
import math

from clips import blocking

WEAPON = ""
STANCE = dict(blocking.RIGHT_LEAD, chest=(0.10, -0.05, 0.0), hips=(0.0, -0.075, 0.0),
		foot_L=(-0.09, 0.0, 0.22), foot_R=(0.09, 0.0, -0.22), foot_L_turn=(0.25, 0.36, 0.0), foot_R_turn=(0.04, 0.0, 0.0))
# The left hand is right under the right one, all the handle there is.
BELOW = -0.095


def pose(at=None, blade=None, base=None, **changes) -> dict:
	return blocking.holding(STANCE, base or READY, at, blade, **changes)


def clip(name: str, frames: int, marks: tuple, poses: list, **more) -> dict:
	keys = ("windup_start", "lead", "hit", "follow_end", "ready")
	return blocking.clip("Verge_Katana_" + name, frames, dict(zip(keys, marks)) if isinstance(marks, tuple) else marks, poses,
			stance=STANCE, tip=1.0, **more)


# Chudan: the hilt in front of the belly, the point at the foe's throat.
READY = blocking.holding(STANCE, None, (-0.03, -0.26, -0.41), (-0.04, 0.50, -0.86), slide=BELOW,
		chest=(0.0, 0.0, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.0, 0.0), foot_L=(0.0, 0.0, 0.0), foot_R=(0.0, 0.0, 0.0))

# How each cut steps, as changes to the stance: the front foot in and the back
# one drawn up after it (okuri-ashi); the back foot passed through to the front
# (ayumi-ashi); and the front one lifted and stamped down (fumikomi).
STEP_IN = dict(foot_R=(0.0, 0.0, -0.24), foot_L=(0.0, 0.0, -0.06))
PASS = dict(foot_L=(-0.02, 0.0, -0.46), foot_R=(0.02, 0.0, 0.38), foot_L_turn=(-0.20, -0.36, 0.0), foot_R_turn=(-0.34, 0.40, 0.0))
PASSING = dict(foot_L=(0.03, 0.07, -0.20), foot_R=(0.01, 0.0, 0.16), foot_L_turn=(-0.12, -0.10, 0.0), foot_R_turn=(-0.12, 0.10, 0.0))
LIFTED = dict(foot_R=(0.0, 0.08, 0.02), foot_L=(0.0, 0.0, 0.0), foot_R_turn=(0.0, -0.10, 0.0))
STAMP = dict(foot_R=(0.0, 0.0, -0.32), foot_L=(0.0, 0.0, -0.06))

# Kesa-giri: raised by the right shoulder, down through the collar to the hip.
LIGHT_RIGHT = clip("Light_R", 32, (0, 7, 10, 15, 32), [
	(0, READY, "inout"),
	(4, pose((0.10, -0.06, -0.26), (0.10, 0.95, -0.15), chest=(-0.42, 0.03, 0.0), pelvis=(-0.16, 0.0), hips=(0.01, -0.01, 0.03)), "inout"),
	(7, pose((0.14, 0.13, -0.17), (0.16, 0.72, 0.62), chest=(-0.8, 0.07, 0.03), pelvis=(-0.3, 0.0), hips=(0.02, -0.02, 0.06)), "out"),
	(8.6, pose((0.10, 0.08, -0.32), (0.06, 0.94, -0.18), chest=(-0.28, -0.02, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.04, -0.03)), "in"),
	(10, pose((-0.03, -0.12, -0.41), (-0.26, 0.20, -0.94), chest=(0.24, -0.1, 0.0), pelvis=(0.28, 0.0), hips=(-0.01, -0.06, -0.12), **STEP_IN), "linear"),
	(12, pose((-0.14, -0.28, -0.37), (-0.54, -0.18, -0.82), chest=(0.58, -0.15, -0.03), pelvis=(0.4, 0.0), hips=(-0.02, -0.08, -0.14), **STEP_IN), "linear"),
	(16, pose((-0.19, -0.28, -0.40), (-0.68, -0.12, -0.72), chest=(0.82, -0.17, -0.04), pelvis=(0.45, 0.0), hips=(-0.03, -0.085, -0.14), **STEP_IN), "out"),
	(23, pose((-0.13, -0.24, -0.37), (-0.42, 0.62, -0.66), chest=(0.42, -0.07, -0.01), pelvis=(0.2, 0.0), hips=(-0.01, -0.04, -0.07)), "inout"),
	(32, READY, "out"),
], cut=(8, 13))

# Gyaku-kesa: its mirror, raised by the left shoulder, the forearms crossing.
LIGHT_LEFT = clip("Light_L", 32, (0, 7, 10, 15, 32), [
	(0, READY, "inout"),
	(3.5, pose((-0.13, -0.14, -0.29), (-0.34, 0.86, -0.38), chest=(0.46, 0.02, 0.0), pelvis=(0.16, 0.0), hips=(-0.01, -0.01, 0.02)), "inout"),
	(7, pose((-0.11, 0.11, -0.22), (-0.24, 0.80, 0.48), chest=(0.82, 0.06, -0.03), pelvis=(0.3, 0.0), hips=(-0.02, -0.02, 0.05)), "out"),
	(8.6, pose((-0.10, 0.07, -0.32), (-0.10, 0.94, -0.20), chest=(0.3, -0.02, 0.0), pelvis=(-0.06, 0.0), hips=(0.0, -0.04, -0.05), **PASSING), "in"),
	(10, pose((0.03, -0.12, -0.41), (0.26, 0.20, -0.94), chest=(-0.2, -0.1, 0.0), pelvis=(-0.28, 0.0), hips=(0.01, -0.05, -0.13), **PASS), "linear"),
	(12, pose((0.11, -0.27, -0.37), (0.54, -0.16, -0.83), chest=(-0.52, -0.14, 0.03), pelvis=(-0.4, 0.0), hips=(0.02, -0.07, -0.15), **PASS), "linear"),
	(16, pose((0.15, -0.27, -0.40), (0.68, -0.10, -0.73), chest=(-0.76, -0.16, 0.04), pelvis=(-0.46, 0.0), hips=(0.03, -0.075, -0.15), **PASS), "out"),
	(23, pose((0.10, -0.22, -0.37), (0.32, 0.70, -0.62), chest=(-0.4, -0.06, 0.01), pelvis=(-0.2, 0.0), hips=(0.01, -0.035, -0.07)), "inout"),
	(32, READY, "out"),
], cut=(8, 13))

# Shomen: from jodan straight down the middle, stopped at the belly with the
# point still on the foe, the back foot drawn up after it.
OVERHEAD = clip("Overhead", 34, (0, 8, 11, 15, 34), [
	(0, READY, "inout"),
	(4, pose((0.02, 0.0, -0.30), (0.0, 0.97, -0.22), chest=(-0.16, 0.05, 0.0), pelvis=(-0.06, 0.0), hips=(0.0, 0.0, 0.02)), "inout"),
	(8, pose((0.0, 0.29, -0.17), (0.0, 0.50, 0.86), chest=(-0.24, 0.16, 0.02), pelvis=(-0.1, 0.0), hips=(0.0, 0.01, 0.05), **LIFTED), "out"),
	(9.6, pose((0.0, 0.21, -0.36), (0.0, 0.95, -0.12), chest=(-0.1, 0.02, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.02, -0.05)), "in"),
	(11, pose((0.0, -0.07, -0.44), (0.0, 0.26, -0.96), chest=(0.08, -0.14, 0.0), pelvis=(0.1, 0.0), hips=(0.0, -0.06, -0.14), **STAMP), "linear"),
	(13, pose((0.0, -0.22, -0.41), (0.0, -0.06, -1.0), chest=(0.18, -0.22, 0.0), pelvis=(0.14, 0.0), hips=(0.0, -0.1, -0.17), **STAMP), "linear"),
	(17, pose((0.0, -0.27, -0.38), (0.0, 0.02, -1.0), chest=(0.2, -0.23, 0.0), pelvis=(0.14, 0.0), hips=(0.0, -0.105, -0.17), **STAMP), "out"),
	(25, pose((0.01, -0.28, -0.34), (-0.02, 0.36, -0.93), chest=(0.08, -0.09, 0.0), pelvis=(0.05, 0.0), hips=(0.0, -0.05, -0.08)), "inout"),
	(34, READY, "out"),
], cut=(9, 14))

# Tsuki: the hilt drawn to the right hip, the point never leaving the foe,
# then both arms and the whole body straight in behind it.
_TSUKI = pose((0.21, -0.24, -0.21), (-0.20, 0.14, -0.97), chest=(-0.82, 0.03, 0.0), pelvis=(-0.34, 0.0), hips=(0.02, -0.08, 0.13))
HEAVY = clip("Heavy", 40, (0, 13, 17, 23, 40), [
	(0, READY, "inout"),
	(6, pose((0.14, -0.28, -0.24), (-0.12, 0.28, -0.95), chest=(-0.55, 0.02, 0.0), pelvis=(-0.2, 0.0), hips=(0.01, -0.05, 0.08)), "inout"),
	(13, _TSUKI, "out"),
	(15.2, pose((0.15, -0.18, -0.34), (-0.12, 0.09, -0.99), chest=(-0.3, -0.05, 0.0), pelvis=(0.1, 0.0), hips=(0.01, -0.09, -0.08)), "in"),
	(17, pose((0.01, -0.12, -0.51), (0.0, 0.07, -1.0), chest=(0.02, -0.13, 0.0), pelvis=(0.34, 0.0), hips=(0.0, -0.11, -0.25), **STAMP), "linear"),
	(19.5, pose((0.01, -0.12, -0.515), (0.0, 0.05, -1.0), chest=(0.06, -0.16, 0.0), pelvis=(0.4, 0.0), hips=(0.0, -0.12, -0.28), **STAMP), "out"),
	(25, pose((0.02, -0.16, -0.36), (-0.02, 0.10, -0.99), chest=(0.1, -0.09, 0.0), pelvis=(0.18, 0.0), hips=(0.0, -0.08, -0.17)), "inout"),
	(32, pose((0.02, -0.26, -0.32), (-0.05, 0.36, -0.93), chest=(0.02, -0.03, 0.0), pelvis=(0.05, 0.0), hips=(0.0, -0.04, -0.06)), "linear"),
	(40, READY, "out"),
])

HEAVY["keys"]["elbows_L"] = [(0, (-0.62, -0.75, 0.25), "linear"), (14, (-0.62, -0.75, 0.25), "inout"), (17, (-0.30, -1.0, 0.0), "linear"),
	(24, (-0.30, -1.0, 0.0), "inout"), (32, (-0.62, -0.75, 0.25), "linear")]

# The opener, a kiri-age: from low by the left hip, up through the guard.
OPENER = clip("Opener", 38, (0, 9, 13, 18, 38), [
	(0, READY, "inout"),
	(4.5, pose((-0.13, -0.33, -0.29), (-0.62, -0.10, -0.78), chest=(0.52, -0.1, -0.01), pelvis=(0.18, 0.0), hips=(-0.01, -0.05, 0.01)), "inout"),
	(9, pose((-0.18, -0.36, -0.20), (-0.78, -0.58, 0.18), chest=(0.92, -0.16, -0.04), pelvis=(0.36, 0.0), hips=(-0.03, -0.12, 0.05)), "out"),
	(11.3, pose((-0.11, -0.34, -0.33), (-0.46, -0.42, -0.78), chest=(0.48, -0.12, 0.0), pelvis=(0.0, 0.0), hips=(-0.01, -0.09, -0.06), **PASSING), "in"),
	(13, pose((0.02, -0.13, -0.42), (0.16, 0.24, -0.96), chest=(-0.1, -0.05, 0.02), pelvis=(-0.28, 0.0), hips=(0.01, -0.05, -0.14), **PASS), "linear"),
	(15, pose((0.13, 0.05, -0.36), (0.48, 0.74, -0.48), chest=(-0.48, 0.03, 0.04), pelvis=(-0.42, 0.0), hips=(0.02, -0.01, -0.15), **PASS), "linear"),
	(19.5, pose((0.17, 0.12, -0.27), (0.46, 0.88, 0.10), chest=(-0.72, 0.07, 0.04), pelvis=(-0.48, 0.0), hips=(0.03, 0.0, -0.14), **PASS), "out"),
	(28, pose((0.08, -0.12, -0.32), (0.06, 0.88, -0.46), chest=(-0.3, 0.01, 0.0), pelvis=(-0.18, 0.0), hips=(0.01, -0.01, -0.06)), "inout"),
	(38, READY, "out"),
], cut=(10, 17))

# The finish: the blade wheeled round over the head and down behind the right
# hip in one twirl, sunk on both knees, and drawn level all the way round by
# the hips on a deep step; then still, the point back on the foes (zanshin), and
# the blade flicked clean (chiburi) on its way home.
FINISH = clip("Finish", 58, (0, 14, 18, 25, 58), [
	(0, READY, "inout"),
	(3.5, pose((-0.06, 0.04, -0.33), (-0.62, 0.52, -0.58), chest=(0.38, 0.05, 0.0), pelvis=(0.14, 0.0), hips=(-0.01, 0.0, 0.0)), "in"),
	(6.5, pose((0.0, 0.24, -0.25), (-0.30, 0.78, 0.55), chest=(-0.06, 0.1, 0.0), pelvis=(-0.02, 0.0), hips=(0.0, 0.01, 0.03), **LIFTED), "linear"),
	(9, pose((0.14, 0.12, -0.20), (0.30, 0.74, 0.60), chest=(-0.62, 0.05, 0.0), pelvis=(-0.22, 0.0), hips=(0.02, -0.05, 0.06)), "linear"),
	(11.5, pose((0.26, 0.07, -0.20), (0.76, 0.36, 0.54), chest=(-0.9, 0.0, 0.0), pelvis=(-0.36, 0.0), hips=(0.03, -0.11, 0.08)), "linear"),
	(14, pose((0.27, 0.04, -0.21), (0.86, 0.04, 0.51), chest=(-1.0, -0.03, 0.0), pelvis=(-0.46, 0.0), hips=(0.03, -0.15, 0.08)), "out"),
	(16.3, pose((0.22, -0.05, -0.31), (0.86, -0.02, -0.40), chest=(-0.55, -0.07, 0.0), pelvis=(-0.04, 0.0), hips=(0.01, -0.15, -0.04)), "in"),
	(18, pose((0.03, -0.14, -0.43), (0.0, 0.10, -0.99), chest=(0.22, -0.1, 0.0), pelvis=(0.34, 0.0), hips=(-0.01, -0.16, -0.17), **STAMP), "linear"),
	(20.5, pose((-0.15, -0.11, -0.40), (-0.84, 0.14, -0.50), chest=(0.78, -0.11, 0.0), pelvis=(0.54, 0.0), hips=(-0.03, -0.17, -0.2), **STAMP), "linear"),
	(24, pose((-0.28, -0.07, -0.26), (-0.96, 0.22, -0.12), chest=(1.12, -0.09, 0.0), pelvis=(0.62, 0.0), hips=(-0.04, -0.17, -0.2), **STAMP), "out"),
	(29, pose((-0.18, -0.09, -0.36), (-0.62, 0.20, -0.76), chest=(0.92, -0.09, 0.0), pelvis=(0.52, 0.0), hips=(-0.04, -0.165, -0.19), **STAMP), "inout"),
	(33, pose((-0.17, -0.095, -0.36), (-0.60, 0.21, -0.77), chest=(0.90, -0.09, 0.0), pelvis=(0.50, 0.0), hips=(-0.04, -0.16, -0.19), **STAMP), "linear"),
	(37, pose((-0.04, -0.08, -0.36), (-0.24, 0.88, -0.42), chest=(0.42, -0.03, 0.0), pelvis=(0.18, 0.0), hips=(-0.01, -0.09, -0.12), **STEP_IN), "in"),
	(40.5, pose((0.18, -0.23, -0.34), (0.68, -0.16, -0.72), chest=(-0.28, -0.04, 0.0), pelvis=(-0.1, 0.0), hips=(0.01, -0.04, -0.07)), "out"),
	(46, pose((0.18, -0.235, -0.34), (0.68, -0.17, -0.71), chest=(-0.28, -0.04, 0.0), pelvis=(-0.1, 0.0), hips=(0.01, -0.035, -0.06)), "inout"),
	(58, READY, "inout"),
], cut=(15, 22))

# The left elbow under the hilt while it is up by the face, or it stands in
# the middle of the fighter's own view.
_OUT, _UNDER = (-0.62, -0.75, 0.25), (-0.20, -1.0, 0.10)
FINISH["keys"]["elbows_L"] = [(0, _OUT, "linear"), (3.5, _UNDER, "inout"), (20, _UNDER, "linear"), (26, _OUT, "inout")]
OVERHEAD["keys"]["elbows_L"] = [(0, _OUT, "linear"), (5, _UNDER, "inout"), (11, _UNDER, "linear"), (17, _OUT, "inout")]

READY_FRAMES = 60


def _breathe(frame: float) -> dict:
	"""Barely moving: the breath in the shoulders, the point settling on it."""
	t = math.tau * frame / READY_FRAMES
	breath, sway = 0.5 - 0.5 * math.cos(2.0 * t), math.sin(t)
	return pose((-0.03 + 0.004 * sway, -0.26 + 0.010 * breath, -0.41), (-0.04 + 0.02 * sway, 0.50 + 0.03 * breath, -0.86),
			chest=(0.015 * sway, 0.014 * breath, 0.0), hips=(0.0, -0.006 * breath, -0.012 * sway), foot_L_turn=(0.0, 0.03 * sway))


STAND = clip("Ready", READY_FRAMES, {"loop": READY_FRAMES}, [(f, _breathe(f), "linear") for f in range(0, READY_FRAMES + 1, 3)])


def _guard(name: str, held: dict) -> dict:
	return clip(name, 12, {"up": 4}, [(0, READY, "inout"), (4, held, "out2"), (12, held, "inout")])


# The held guards, each one of the longsword chart's: close by either side
# with the blade slanting up and out, hanging over the brow with the point low,
# and on the move a short steep one going back and the point levelled from the
# shoulder going in.
_SET_R = pose((0.12, -0.13, -0.35), (0.16, 0.88, -0.44), chest=(-0.50, 0.0, 0.0), pelvis=(-0.10, 0.0), hips=(0.01, -0.04, 0.03))
_SET_L = pose((-0.12, -0.13, -0.35), (-0.24, 0.86, -0.44), chest=(0.40, 0.0, 0.0), pelvis=(0.08, 0.0), hips=(-0.01, -0.04, 0.03))
_SET_UP = pose((-0.05, 0.13, -0.33), (0.80, -0.14, -0.58), chest=(0.14, 0.04, 0.0), hips=(0.0, -0.05, 0.03))
_SET_BACK = pose((0.02, -0.19, -0.33), (-0.05, 0.82, -0.57), chest=(-0.06, 0.05, 0.0), hips=(0.0, -0.05, 0.05))
_SET_IN = pose((0.10, -0.02, -0.38), (-0.16, 0.06, -0.98), chest=(-0.36, -0.02, 0.0), pelvis=(-0.08, 0.0), hips=(0.01, -0.06, -0.02))
GUARD_R = _guard("Guard_R", _SET_R)
GUARD_L = _guard("Guard_L", _SET_L)
GUARD_UP = _guard("Guard_Up", _SET_UP)
GUARD_BACK = _guard("Guard_Back", _SET_BACK)
GUARD_IN = _guard("Guard_In", _SET_IN)


def _caught(name: str, held: dict, given: dict) -> dict:
	"""A blow stopped on a held guard: driven in on it, the knees taking the
	weight, then pressed back out."""
	return clip(name, 11, {"beat": 2, "ready": 11}, [(0, held, "inout"), (2, given, "out2"), (4, given, "inout"), (11, held, "inout")])


BLOCK_R = _caught("Block_R", _SET_R, pose((0.07, -0.12, -0.22), (0.02, 0.96, -0.26), base=_SET_R, chest=(-0.62, 0.06, 0.02), hips=(0.0, -0.075, 0.07)))
BLOCK_L = _caught("Block_L", _SET_L, pose((-0.07, -0.12, -0.22), (-0.06, 0.96, -0.26), base=_SET_L, chest=(0.54, 0.06, -0.02), hips=(0.0, -0.075, 0.07)))
BLOCK_UP = _caught("Block_Up", _SET_UP, pose((-0.05, 0.07, -0.29), (0.84, -0.26, -0.46), base=_SET_UP, chest=(0.10, 0.08, 0.0), hips=(0.0, -0.10, 0.05)))


def _turned(name: str, held: dict, beat: dict, drawn: dict, by=None) -> dict:
	"""A blow turned aside: beaten out past the shoulder, and the blade
	carried on round (`by` the way) into the guard its answer is cut from."""
	return clip(name, 18, {"beat": 2, "ready": 18},
			[(0, held, "inout"), (2, beat, "out2")] + ([(5, by, "linear")] if by else []) + [(8, drawn, "out"), (11, drawn, "inout"), (18, held, "inout")])


# From either side into hasso by that shoulder; from over the brow the blow
# slides off the hanging blade, whose point swings on round behind the back
# into jodan (uke-nagashi).
PARRY_R = _turned("Parry_R", _SET_R,
		pose((0.14, -0.10, -0.36), (0.46, 0.74, -0.48), chest=(-0.62, -0.02, 0.0), pelvis=(-0.16, 0.0), hips=(0.02, -0.035, -0.03)),
		pose((0.14, 0.09, -0.21), (0.14, 0.86, 0.36), chest=(-0.42, 0.04, 0.02), pelvis=(-0.10, 0.0), hips=(0.01, -0.01, 0.01)))
PARRY_L = _turned("Parry_L", _SET_L,
		pose((-0.14, -0.10, -0.35), (-0.50, 0.72, -0.48), chest=(0.54, -0.02, 0.0), pelvis=(0.12, 0.0), hips=(-0.02, -0.035, -0.03)),
		pose((-0.10, 0.09, -0.24), (-0.22, 0.88, 0.30), chest=(0.40, 0.04, -0.02), pelvis=(0.08, 0.0), hips=(-0.01, -0.01, 0.01)))
PARRY_UP = _turned("Parry_Up", _SET_UP,
		pose((-0.04, 0.17, -0.34), (0.82, -0.32, -0.38), chest=(0.20, 0.07, 0.0), hips=(0.0, -0.02, 0.0)),
		pose((0.02, 0.26, -0.22), (0.06, 0.80, 0.52), chest=(-0.08, 0.09, 0.0), hips=(0.0, 0.01, 0.01)),
		pose((0.02, 0.22, -0.28), (0.74, 0.38, 0.34), chest=(0.04, 0.08, 0.0), hips=(0.0, 0.0, 0.01)))

CLIPS = [LIGHT_RIGHT, LIGHT_LEFT, OVERHEAD, HEAVY, OPENER, FINISH, STAND, GUARD_R, GUARD_L, GUARD_UP, GUARD_BACK, GUARD_IN,
		BLOCK_R, BLOCK_L, BLOCK_UP, PARRY_R, PARRY_L, PARRY_UP]
