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
# The right hand is just under the guard and the left at the foot of the
# handle, a palm's width between them: the left drives and the right steers.
BELOW = -0.15
# The hips and then the chest go this many frames before the hands, which stay
# where the poses have them (`keyer.py`, "ahead"): keyed together, the chest
# and the blade came round in the same frame.
AHEAD = {"hips": 1.3, "chest": 0.8}


def pose(at=None, blade=None, base=None, **changes) -> dict:
	return blocking.holding(STANCE, base or READY, at, blade, **changes)


def clip(name: str, frames: int, marks: tuple, poses: list, **more) -> dict:
	keys = ("windup_start", "lead", "hit", "follow_end", "ready")
	return blocking.clip("Verge_Katana_" + name, frames, dict(zip(keys, marks)) if isinstance(marks, tuple) else marks, poses,
			stance=STANCE, tip=1.0, picks_feet_up=True, ahead=AHEAD, **more)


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
COMING = dict(foot_R=(0.0, 0.09, -0.16))
STAMP = dict(foot_R=(0.0, 0.0, -0.32), foot_L=(0.0, 0.0, -0.06))
LONG = dict(foot_R=(0.0, 0.0, -0.44), foot_L=(0.0, 0.0, 0.0), foot_L_turn=(0.10, 0.34, 0.0))

# Kesa-giri: drawn up beside the right ear, the blade hanging down the back,
# then thrown out over the foe on long arms and through to behind the left hip.
LIGHT_RIGHT = clip("Light_R", 32, (0, 7, 10, 15, 32), [
	(0, READY, "inout"),
	(2, pose((0.16, -0.04, -0.28), (0.22, 0.92, -0.20), chest=(-0.42, 0.04, 0.0), pelvis=(-0.15, 0.0), hips=(0.01, -0.01, 0.03)), "in"),
	(4.5, pose((0.29, 0.13, -0.06), (0.14, 0.80, 0.58), chest=(-0.90, 0.09, 0.04), pelvis=(-0.33, 0.0), hips=(0.03, -0.01, 0.08)), "out"),
	(7, pose((0.31, 0.15, -0.01), (0.12, 0.70, 0.70), chest=(-1.0, 0.11, 0.05), pelvis=(-0.38, 0.0), hips=(0.03, -0.02, 0.10)), "inout"),
	(8.6, pose((0.27, 0.15, -0.32), (0.30, 0.92, -0.10), chest=(-0.42, -0.02, 0.02), pelvis=(0.04, 0.0), hips=(0.0, -0.04, -0.04)), "in"),
	(10, pose((0.00, -0.06, -0.60), (-0.20, 0.24, -0.95), chest=(0.30, -0.12, 0.0), pelvis=(0.30, 0.0), hips=(-0.01, -0.07, -0.14), **STEP_IN), "linear"),
	(12, pose((-0.28, -0.32, -0.46), (-0.70, -0.34, -0.63), chest=(0.76, -0.20, -0.04), pelvis=(0.46, 0.0), hips=(-0.03, -0.10, -0.17), **STEP_IN), "linear"),
	(16, pose((-0.38, -0.40, -0.24), (-0.86, -0.42, 0.02), chest=(1.08, -0.22, -0.06), pelvis=(0.54, 0.0), hips=(-0.04, -0.11, -0.17), **STEP_IN), "out"),
	(23, pose((-0.24, -0.22, -0.36), (-0.62, 0.52, -0.58), chest=(0.56, -0.08, -0.02), pelvis=(0.24, 0.0), hips=(-0.02, -0.05, -0.08)), "inout"),
	(32, READY, "out"),
], cut=(8, 13))

# Gyaku-kesa: its mirror, off the left shoulder with the forearms crossed.
LIGHT_LEFT = clip("Light_L", 32, (0, 7, 10, 15, 32), [
	(0, READY, "inout"),
	(2, pose((-0.18, -0.06, -0.30), (-0.38, 0.90, -0.22), chest=(0.46, 0.03, 0.0), pelvis=(0.15, 0.0), hips=(-0.01, -0.01, 0.02)), "in"),
	(4.5, pose((-0.27, 0.18, -0.15), (-0.24, 0.72, 0.65), chest=(0.90, 0.08, -0.04), pelvis=(0.33, 0.0), hips=(-0.03, -0.01, 0.06)), "out"),
	(7, pose((-0.28, 0.21, -0.11), (-0.20, 0.56, 0.80), chest=(1.0, 0.10, -0.05), pelvis=(0.38, 0.0), hips=(-0.03, -0.02, 0.08)), "inout"),
	(8.6, pose((-0.25, 0.16, -0.36), (-0.30, 0.90, -0.18), chest=(0.44, -0.02, -0.02), pelvis=(-0.04, 0.0), hips=(0.0, -0.04, -0.06), **PASSING), "in"),
	(10, pose((0.00, -0.06, -0.60), (0.20, 0.24, -0.95), chest=(-0.26, -0.12, 0.0), pelvis=(-0.30, 0.0), hips=(0.01, -0.06, -0.15), **PASS), "linear"),
	(12, pose((0.28, -0.30, -0.46), (0.70, -0.32, -0.64), chest=(-0.72, -0.19, 0.04), pelvis=(-0.46, 0.0), hips=(0.03, -0.09, -0.18), **PASS), "linear"),
	(16, pose((0.38, -0.37, -0.24), (0.88, -0.38, -0.02), chest=(-1.04, -0.21, 0.06), pelvis=(-0.54, 0.0), hips=(0.04, -0.10, -0.18), **PASS), "out"),
	(23, pose((0.22, -0.20, -0.34), (0.50, 0.64, -0.58), chest=(-0.52, -0.07, 0.02), pelvis=(-0.24, 0.0), hips=(0.02, -0.045, -0.08)), "inout"),
	(32, READY, "out"),
], cut=(8, 13))

# Shomen: lifted right over the head, the elbows open and the back arched,
# and the whole body folded in behind it down to the knees.
OVERHEAD = clip("Overhead", 34, (0, 8, 11, 15, 34), [
	(0, READY, "inout"),
	(2.5, pose((0.01, 0.10, -0.36), (0.0, 0.98, -0.18), chest=(-0.14, 0.08, 0.0), pelvis=(-0.06, 0.0), hips=(0.0, 0.0, 0.03)), "in"),
	(5, pose((0.0, 0.41, -0.18), (0.0, 0.52, 0.85), chest=(-0.20, 0.22, 0.02), pelvis=(-0.1, 0.0), hips=(0.0, 0.02, 0.05), **LIFTED), "out"),
	(8, pose((0.0, 0.44, -0.12), (0.0, 0.22, 0.975), chest=(-0.22, 0.27, 0.02), pelvis=(-0.1, 0.0), hips=(0.0, 0.02, 0.06), **LIFTED), "inout"),
	(9.6, pose((0.0, 0.36, -0.36), (0.0, 0.94, 0.10), chest=(-0.1, 0.05, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.02, -0.06), **COMING), "in"),
	(11, pose((0.0, 0.00, -0.60), (0.0, 0.28, -0.96), chest=(0.08, -0.18, 0.0), pelvis=(0.1, 0.0), hips=(0.0, -0.08, -0.17), **STAMP), "linear"),
	(13, pose((0.0, -0.30, -0.47), (0.0, -0.28, -0.96), chest=(0.18, -0.32, 0.0), pelvis=(0.14, 0.0), hips=(0.0, -0.14, -0.21), **STAMP), "linear"),
	(17, pose((0.0, -0.43, -0.34), (0.0, -0.44, -0.90), chest=(0.2, -0.36, 0.0), pelvis=(0.14, 0.0), hips=(0.0, -0.16, -0.21), **STAMP), "out"),
	(25, pose((0.0, -0.32, -0.38), (-0.02, 0.24, -0.97), chest=(0.08, -0.14, 0.0), pelvis=(0.05, 0.0), hips=(0.0, -0.07, -0.10)), "inout"),
	(34, READY, "out"),
], cut=(9, 14))

# Tsuki out of kasumi, the ox: the hilt drawn back past the right ear with the
# point level at the foe's face, then both arms and the whole body driven
# straight in behind it off the longest step.
_KASUMI = pose((0.19, 0.15, -0.16), (-0.46, -0.10, -0.88), chest=(-1.10, 0.05, 0.03), pelvis=(-0.46, 0.0), hips=(0.03, -0.10, 0.17))
HEAVY = clip("Heavy", 40, (0, 13, 17, 23, 40), [
	(0, READY, "inout"),
	(4, pose((0.16, -0.02, -0.32), (-0.42, 0.74, -0.52), chest=(-0.50, 0.05, 0.0), pelvis=(-0.18, 0.0), hips=(0.01, -0.03, 0.06)), "in"),
	(8, pose((0.18, 0.14, -0.20), (-0.50, 0.06, -0.86), chest=(-0.96, 0.05, 0.03), pelvis=(-0.38, 0.0), hips=(0.03, -0.08, 0.14)), "out"),
	(13, _KASUMI, "inout"),
	(15.2, pose((0.14, -0.02, -0.32), (-0.26, 0.10, -0.96), chest=(-0.42, -0.04, 0.0), pelvis=(0.08, 0.0), hips=(0.01, -0.11, -0.06)), "in"),
	(17, pose((0.01, -0.17, -0.56), (-0.02, 0.15, -0.99), chest=(0.26, -0.16, 0.0), pelvis=(0.42, 0.0), hips=(-0.01, -0.14, -0.28), **LONG), "linear"),
	(19.5, pose((-0.03, -0.18, -0.58), (0.02, 0.14, -0.99), chest=(0.52, -0.20, 0.0), pelvis=(0.54, 0.0), hips=(-0.02, -0.16, -0.32), **LONG), "out"),
	(25, pose((0.0, -0.21, -0.50), (-0.01, 0.18, -0.98), chest=(0.36, -0.14, 0.0), pelvis=(0.30, 0.0), hips=(-0.01, -0.12, -0.24), **LONG), "inout"),
	(32, pose((0.0, -0.24, -0.40), (-0.04, 0.36, -0.93), chest=(0.06, -0.04, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.05, -0.08)), "linear"),
	(40, READY, "out"),
])
# The right elbow goes out to the side as the hilt is drawn back past the ear.
HEAVY["keys"]["elbows_R"] = [(0, (0.62, -0.75, 0.25), "inout"), (5, (0.95, -0.35, 0.10), "inout"), (14, (0.95, -0.35, 0.10), "inout"),
	(18, (0.62, -0.75, 0.25), "inout"), (40, (0.62, -0.75, 0.25), "inout")]

# The opener, a kiri-age: the blade let down behind the left hip, out of
# sight, then up through the guard and away over the right shoulder.
OPENER = clip("Opener", 38, (0, 9, 13, 18, 38), [
	(0, READY, "inout"),
	(4.5, pose((-0.24, -0.33, -0.28), (-0.80, -0.20, -0.56), chest=(0.66, -0.1, -0.02), pelvis=(0.24, 0.0), hips=(-0.02, -0.06, 0.02)), "inout"),
	(9, pose((-0.37, -0.32, -0.18), (-0.78, -0.48, 0.40), chest=(1.08, -0.18, -0.06), pelvis=(0.44, 0.0), hips=(-0.04, -0.14, 0.06)), "out"),
	(11.3, pose((-0.22, -0.38, -0.36), (-0.62, -0.60, -0.50), chest=(0.54, -0.14, 0.0), pelvis=(0.02, 0.0), hips=(-0.01, -0.11, -0.07), **PASSING), "in"),
	(13, pose((0.02, -0.12, -0.55), (0.14, 0.18, -0.97), chest=(-0.14, -0.05, 0.02), pelvis=(-0.30, 0.0), hips=(0.01, -0.05, -0.16), **PASS), "linear"),
	(15, pose((0.24, 0.16, -0.40), (0.54, 0.80, -0.26), chest=(-0.66, 0.06, 0.05), pelvis=(-0.46, 0.0), hips=(0.03, 0.0, -0.17), **PASS), "linear"),
	(19.5, pose((0.33, 0.26, -0.10), (0.44, 0.62, 0.65), chest=(-1.0, 0.12, 0.06), pelvis=(-0.54, 0.0), hips=(0.04, 0.01, -0.15), **PASS), "out"),
	(28, pose((0.16, -0.04, -0.30), (0.12, 0.90, -0.42), chest=(-0.4, 0.02, 0.0), pelvis=(-0.2, 0.0), hips=(0.01, -0.01, -0.07)), "inout"),
	(38, READY, "out"),
], cut=(11, 17))
# The right elbow lifted over the hilt as it goes down behind the left hip, or
# the forearm would be wrung right round by the edge turning up.
OPENER["keys"]["elbows_R"] = [(0, (0.62, -0.75, 0.25), "inout"), (7, (0.70, 0.50, -0.40), "inout"), (13, (0.90, 0.10, -0.20), "inout"),
	(20, (0.62, -0.75, 0.25), "inout"), (38, (0.62, -0.75, 0.25), "inout")]

# The finish: from the last cut's end by the right hip the blade is wheeled up
# past the face and round behind the right shoulder in one twirl, sunk on both
# knees, and drawn level all the way round by the hips on a deep step until it
# points behind the fighter; then still, the point back on the foes (zanshin),
# and the blade flicked clean (chiburi) on its way home.
FINISH = clip("Finish", 58, (0, 14, 18, 25, 58), [
	(0, READY, "inout"),
	(2.5, pose((0.20, -0.14, -0.38), (0.36, 0.72, -0.59), chest=(-0.30, 0.0, 0.0), pelvis=(-0.10, 0.0), hips=(0.01, -0.02, 0.0)), "in"),
	(5, pose((0.00, 0.08, -0.40), (-0.46, 0.82, -0.34), chest=(0.16, 0.06, 0.0), pelvis=(0.06, 0.0), hips=(-0.01, 0.0, 0.0)), "linear"),
	(7.5, pose((0.02, 0.13, -0.33), (-0.50, 0.52, 0.69), chest=(-0.16, 0.12, 0.0), pelvis=(-0.02, 0.0), hips=(0.0, 0.02, 0.03), **LIFTED), "linear"),
	(9.7, pose((0.22, 0.12, -0.20), (0.22, 0.50, 0.84), chest=(-0.70, 0.08, 0.02), pelvis=(-0.26, 0.0), hips=(0.02, -0.04, 0.07)), "linear"),
	(11.8, pose((0.34, 0.07, 0.00), (0.62, 0.12, 0.77), chest=(-1.0, 0.02, 0.03), pelvis=(-0.42, 0.0), hips=(0.03, -0.12, 0.10)), "linear"),
	(14, pose((0.37, 0.0, 0.07), (0.66, -0.06, 0.75), chest=(-1.16, -0.04, 0.03), pelvis=(-0.54, 0.0), hips=(0.04, -0.17, 0.11)), "out"),
	(16.3, pose((0.32, -0.07, -0.26), (0.95, -0.02, -0.30), chest=(-0.62, -0.08, 0.0), pelvis=(-0.06, 0.0), hips=(0.01, -0.17, -0.05)), "in"),
	(18, pose((0.04, -0.10, -0.56), (0.02, 0.08, -1.0), chest=(0.24, -0.11, 0.0), pelvis=(0.38, 0.0), hips=(-0.01, -0.18, -0.20), **LONG), "linear"),
	(20.5, pose((-0.27, -0.10, -0.42), (-0.92, 0.10, -0.36), chest=(0.92, -0.12, 0.0), pelvis=(0.60, 0.0), hips=(-0.03, -0.20, -0.25), **LONG), "linear"),
	(24, pose((-0.38, -0.04, -0.24), (-0.84, 0.18, 0.51), chest=(1.30, -0.10, -0.03), pelvis=(0.72, 0.0), hips=(-0.05, -0.20, -0.25), **LONG), "out"),
	(29, pose((-0.24, -0.08, -0.36), (-0.70, 0.16, -0.70), chest=(1.0, -0.10, 0.0), pelvis=(0.58, 0.0), hips=(-0.04, -0.19, -0.23), **LONG), "inout"),
	(33, pose((-0.23, -0.085, -0.37), (-0.67, 0.17, -0.72), chest=(0.98, -0.10, 0.0), pelvis=(0.56, 0.0), hips=(-0.04, -0.185, -0.23), **LONG), "linear"),
	(37, pose((-0.08, 0.06, -0.38), (-0.28, 0.90, -0.34), chest=(0.44, -0.01, 0.0), pelvis=(0.18, 0.0), hips=(-0.01, -0.09, -0.12), **STEP_IN), "in"),
	(40.5, pose((0.30, -0.30, -0.30), (0.80, -0.32, -0.50), chest=(-0.52, -0.06, 0.02), pelvis=(-0.18, 0.0), hips=(0.02, -0.05, -0.07)), "out"),
	(46, pose((0.30, -0.305, -0.30), (0.80, -0.33, -0.49), chest=(-0.52, -0.06, 0.02), pelvis=(-0.18, 0.0), hips=(0.02, -0.045, -0.06)), "inout"),
	(58, READY, "inout"),
], cut=(15, 22))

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
_SET_UP = pose((-0.03, 0.13, -0.33), (0.36, -0.10, -0.93), chest=(0.14, 0.04, 0.0), hips=(0.0, -0.05, 0.03))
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
BLOCK_UP = _caught("Block_Up", _SET_UP, pose((-0.03, 0.07, -0.29), (0.44, -0.20, -0.88), base=_SET_UP, chest=(0.10, 0.08, 0.0), hips=(0.0, -0.10, 0.05)))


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
		pose((-0.03, 0.17, -0.34), (0.46, -0.28, -0.84), chest=(0.20, 0.07, 0.0), hips=(0.0, -0.02, 0.0)),
		pose((0.02, 0.26, -0.22), (0.06, 0.80, 0.52), chest=(-0.08, 0.09, 0.0), hips=(0.0, 0.01, 0.01)),
		pose((0.02, 0.22, -0.28), (0.74, 0.38, 0.34), chest=(0.04, 0.08, 0.0), hips=(0.0, 0.0, 0.01)))

CLIPS = [LIGHT_RIGHT, LIGHT_LEFT, OVERHEAD, HEAVY, OPENER, FINISH, STAND, GUARD_R, GUARD_L, GUARD_UP, GUARD_BACK, GUARD_IN,
		BLOCK_R, BLOCK_L, BLOCK_UP, PARRY_R, PARRY_L, PARRY_UP]
