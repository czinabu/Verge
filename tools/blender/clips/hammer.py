"""The hammer's clips: a great sword's fighting, with a maul in the hands.

Everything it does is done by the whole body, for the arms alone would never
move it. The left foot leads in a wide low stance with the head up by the
right shoulder; every blow is hauled right back behind the body first, the
hands lead it out and the head comes round last, and then its weight goes on
and turns the fighter after it, who has to heave it home again. From the right
a blow down across the body on a long step, from the left its mirror on a
passing one, from above the ground itself struck; the heavy is wound up behind
the back and swung level by the hips with the back foot thrown through; a
string opens a guard from below, and ends with the hammer wheeled down the
left side and over the head into a leap. It guards with the haft in both
fists, held wide apart. Frames at 30 a second, metres; fists from the middle
of the shoulders, as the fighter sees them (`blocking.holding`).
"""
import math

from clips import blocking

WEAPON = ""
STANCE = dict(blocking.STANCE, chest=(-0.34, -0.10, 0.0), hips=(0.0, -0.12, 0.02),
		foot_L=(-0.11, 0.0, -0.27), foot_R=(0.15, 0.0, 0.27), foot_L_turn=(-0.12, 0.0, 0.0), foot_R_turn=(-0.70, 0.16, 0.0))
# Where the left hand is on the haft: down by its foot, a third of the haft
# under the right one, and up towards the head for a guard. The hands close on
# each other as the head comes round, the way a sledge is swung.
FOOT, CLOSED, WIDE = -0.31, -0.23, 0.36


def pose(at=None, blade=None, base=None, **changes) -> dict:
	return blocking.holding(STANCE, base or READY, at, blade, **changes)


def clip(name: str, frames: int, marks: tuple, poses: list, **more) -> dict:
	keys = ("windup_start", "lead", "hit", "follow_end", "ready")
	return blocking.clip("Verge_Hammer_" + name, frames, dict(zip(keys, marks)) if isinstance(marks, tuple) else marks, poses,
			stance=STANCE, tip=0.78, hinged_legs=True, picks_feet_up=True, **more)


# The head up in front of the right shoulder, the haft slanting down to the
# left hand by the belt.
_AT, _WAY = (0.19, -0.15, -0.27), (0.28, 0.86, -0.42)
READY = blocking.holding(STANCE, None, _AT, _WAY, slide=FOOT,
		chest=(0.0, 0.0, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.0, 0.0), foot_L=(0.0, 0.0, 0.0), foot_R=(0.0, 0.0, 0.0))

# How each blow steps: sat back on the rear leg with the front foot light; the
# front one thrown long; the back one carried through to the front; the front
# one lifted and stamped down.
SAT = dict(foot_L=(0.0, 0.0, 0.05), foot_L_turn=(0.0, -0.10, 0.0))
STEP = dict(foot_L=(0.0, 0.0, -0.32), foot_R=(0.0, 0.0, 0.04), foot_R_turn=(0.40, 0.34, 0.0))
PASSING = dict(foot_R=(-0.02, 0.08, -0.32), foot_L=(0.0, 0.0, 0.18), foot_R_turn=(0.40, -0.10, 0.0), foot_L_turn=(0.12, 0.10, 0.0))
PASS = dict(foot_R=(0.0, 0.0, -0.72), foot_L=(0.0, 0.0, 0.48), foot_R_turn=(0.70, -0.10, 0.0), foot_L_turn=(0.40, 0.42, 0.0))
LONG_PASS = dict(foot_R=(0.0, 0.0, -0.82), foot_L=(0.0, 0.0, 0.54), foot_R_turn=(0.80, -0.10, 0.0), foot_L_turn=(0.50, 0.44, 0.0))
LIFTED = dict(foot_L=(0.0, 0.11, 0.02), foot_R=(0.0, 0.0, 0.0), foot_L_turn=(0.0, -0.12, 0.0))
COMING = dict(foot_L=(0.0, 0.09, -0.16))
STAMP = dict(foot_L=(0.0, 0.0, -0.34), foot_R=(0.0, 0.0, 0.0), foot_R_turn=(0.30, 0.34, 0.0))

# From the right: hauled back over the shoulder till the head hangs behind,
# then thrown down across the body, the head whipping round last, and on past
# the left hip with the fighter turned after it.
LIGHT_RIGHT = clip("Light_R", 38, (0, 9, 13, 19, 38), [
	(0, READY, "inout"),
	(3, pose((0.29, 0.00, -0.14), (0.34, 0.84, 0.42), slide=FOOT, chest=(-0.44, 0.04, 0.0), pelvis=(-0.16, 0.0), hips=(0.01, -0.01, 0.04)), "in"),
	(6.4, pose((0.33, 0.08, 0.05), (0.30, 0.44, 0.85), slide=FOOT, chest=(-0.80, 0.08, 0.04), pelvis=(-0.34, 0.0), hips=(0.03, -0.04, 0.11), **SAT), "out"),
	(9, pose((0.34, 0.08, 0.09), (0.26, 0.22, 0.94), slide=FOOT, chest=(-0.92, 0.10, 0.05), pelvis=(-0.42, 0.0), hips=(0.03, -0.06, 0.13), **SAT), "inout"),
	(11.2, pose((0.31, 0.05, -0.22), (0.72, 0.58, 0.38), slide=FOOT, chest=(-0.36, 0.0, 0.02), pelvis=(0.04, 0.0), hips=(0.0, -0.07, -0.06)), "in"),
	(13, pose((0.05, -0.10, -0.53), (0.04, 0.16, -0.99), slide=CLOSED, chest=(0.42, -0.12, 0.0), pelvis=(0.36, 0.0), hips=(-0.01, -0.09, -0.20), **STEP), "linear"),
	(15.2, pose((-0.26, -0.32, -0.42), (-0.76, -0.46, -0.46), slide=CLOSED, chest=(0.96, -0.22, -0.04), pelvis=(0.54, 0.0), hips=(-0.03, -0.13, -0.24), **STEP), "linear"),
	(18.6, pose((-0.32, -0.34, -0.30), (-0.88, -0.42, 0.08), slide=CLOSED, chest=(1.36, -0.22, -0.07), pelvis=(0.68, 0.0), hips=(-0.05, -0.14, -0.24), **STEP), "out"),
	(23, pose((-0.24, -0.28, -0.42), (-0.52, -0.16, -0.84), slide=FOOT, chest=(1.06, -0.16, -0.05), pelvis=(0.50, 0.0), hips=(-0.04, -0.12, -0.20), **STEP), "inout"),
	(30, pose((-0.08, -0.17, -0.38), (-0.24, 0.70, -0.67), slide=FOOT, chest=(0.66, -0.04, -0.02), pelvis=(0.26, 0.0), hips=(-0.02, -0.07, -0.10)), "inout"),
	(38, READY, "out"),
], cut=(10, 17))

# From the left: off the other shoulder, the back foot carried through.
LIGHT_LEFT = clip("Light_L", 38, (0, 9, 13, 19, 38), [
	(0, READY, "inout"),
	(3, pose((-0.06, 0.00, -0.32), (-0.36, 0.90, 0.24), slide=FOOT, chest=(0.70, 0.04, 0.0), pelvis=(0.16, 0.0), hips=(-0.01, -0.01, 0.03)), "in"),
	(6.4, pose((-0.23, 0.12, -0.18), (-0.38, 0.46, 0.80), slide=FOOT, chest=(1.24, 0.08, -0.04), pelvis=(0.36, 0.0), hips=(-0.03, -0.04, 0.08)), "out"),
	(9, pose((-0.25, 0.14, -0.14), (-0.34, 0.26, 0.90), slide=FOOT, chest=(1.36, 0.10, -0.05), pelvis=(0.42, 0.0), hips=(-0.03, -0.06, 0.10)), "inout"),
	(11.2, pose((-0.22, 0.10, -0.38), (-0.72, 0.62, 0.30), slide=FOOT, chest=(0.86, 0.0, -0.02), pelvis=(0.04, 0.0), hips=(0.0, -0.07, -0.08), **PASSING), "in"),
	(13, pose((0.02, -0.10, -0.55), (0.02, 0.16, -0.99), slide=CLOSED, chest=(0.18, -0.12, 0.0), pelvis=(-0.30, 0.0), hips=(0.01, -0.08, -0.24), **PASS), "linear"),
	(15.2, pose((0.29, -0.30, -0.42), (0.78, -0.44, -0.44), slide=CLOSED, chest=(-0.42, -0.21, 0.04), pelvis=(-0.48, 0.0), hips=(0.03, -0.12, -0.28), **PASS), "linear"),
	(18.6, pose((0.40, -0.32, -0.18), (0.78, -0.38, 0.50), slide=CLOSED, chest=(-0.80, -0.20, 0.07), pelvis=(-0.60, 0.0), hips=(0.05, -0.13, -0.28), **PASS), "out"),
	(23, pose((0.30, -0.27, -0.38), (0.52, -0.12, -0.85), slide=FOOT, chest=(-0.58, -0.15, 0.05), pelvis=(-0.46, 0.0), hips=(0.04, -0.12, -0.24), **PASS), "inout"),
	(30, pose((0.24, -0.16, -0.32), (0.34, 0.74, -0.58), slide=FOOT, chest=(-0.34, -0.04, 0.02), pelvis=(-0.24, 0.0), hips=(0.02, -0.07, -0.12)), "inout"),
	(38, READY, "out"),
], cut=(10, 17))

# Straight down: heaved up over the head till it pulls the back into a bow,
# and the ground itself struck, the knees folding under it.
OVERHEAD = clip("Overhead", 42, (0, 10, 14, 19, 42), [
	(0, READY, "inout"),
	(3.4, pose((0.16, 0.10, -0.32), (0.18, 0.97, 0.14), slide=FOOT, chest=(0.0, 0.08, 0.0), pelvis=(-0.06, 0.0), hips=(0.0, 0.02, 0.03)), "in"),
	(7, pose((0.07, 0.38, -0.20), (0.06, 0.44, 0.90), slide=FOOT, chest=(0.06, 0.20, 0.02), pelvis=(-0.06, 0.0), hips=(0.0, 0.05, 0.05), **LIFTED), "out"),
	(10, pose((0.05, 0.42, -0.14), (0.04, 0.10, 0.99), slide=FOOT, chest=(0.06, 0.26, 0.02), pelvis=(-0.06, 0.0), hips=(0.0, 0.06, 0.06), **LIFTED), "inout"),
	(12.2, pose((0.05, 0.34, -0.40), (0.02, 0.96, 0.28), slide=FOOT, chest=(0.16, 0.0, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.02, -0.06), **COMING), "in"),
	(14, pose((0.03, -0.06, -0.57), (-0.01, 0.20, -0.98), slide=CLOSED, chest=(0.30, -0.22, 0.0), pelvis=(0.12, 0.0), hips=(0.0, -0.10, -0.20), **STAMP), "linear"),
	(16, pose((0.03, -0.38, -0.44), (-0.02, -0.48, -0.88), slide=CLOSED, chest=(0.36, -0.40, 0.0), pelvis=(0.16, 0.0), hips=(0.0, -0.20, -0.24), **STAMP), "linear"),
	(20, pose((0.03, -0.43, -0.40), (-0.02, -0.58, -0.81), slide=CLOSED, chest=(0.36, -0.46, 0.0), pelvis=(0.16, 0.0), hips=(0.0, -0.23, -0.24), **STAMP), "out"),
	(24.5, pose((0.05, -0.29, -0.46), (0.01, -0.08, -0.997), slide=FOOT, chest=(0.30, -0.32, 0.0), pelvis=(0.13, 0.0), hips=(0.0, -0.19, -0.22), **STAMP), "inout"),
	(32, pose((0.13, -0.18, -0.40), (0.12, 0.50, -0.86), slide=FOOT, chest=(0.16, -0.14, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.09, -0.10)), "inout"),
	(42, READY, "out"),
], cut=(11, 17))

# The heavy: wound right round behind the back, the fighter sat down on the
# rear leg and looking over the front shoulder; then the hips open, the back
# foot is thrown through to the front, and the head comes round level at the
# end of both arms and carries on till it is behind the other shoulder.
HEAVY = clip("Heavy", 50, (0, 14, 18, 26, 50), [
	(0, READY, "inout"),
	(4, pose((0.30, -0.02, -0.12), (0.44, 0.76, 0.48), slide=FOOT, chest=(-0.52, 0.04, 0.0), pelvis=(-0.20, 0.0), hips=(0.01, -0.03, 0.06)), "in"),
	(8.5, pose((0.35, 0.03, 0.10), (0.34, 0.16, 0.93), slide=FOOT, chest=(-0.96, 0.05, 0.04), pelvis=(-0.44, 0.0), hips=(0.03, -0.10, 0.15), **SAT), "linear"),
	(14, pose((0.34, 0.00, 0.17), (0.08, -0.04, 1.0), slide=FOOT, chest=(-1.14, 0.03, 0.05), pelvis=(-0.56, 0.0), hips=(0.04, -0.15, 0.17), **SAT), "out"),
	(16.2, pose((0.36, -0.04, -0.14), (0.90, 0.06, 0.42), slide=FOOT, chest=(-0.52, -0.05, 0.02), pelvis=(-0.02, 0.0), hips=(0.01, -0.13, -0.05), **PASSING), "in"),
	(18, pose((0.08, -0.12, -0.54), (0.10, 0.06, -0.99), slide=CLOSED, chest=(0.44, -0.10, 0.0), pelvis=(0.30, 0.0), hips=(0.0, -0.10, -0.27), **LONG_PASS), "linear"),
	(20.4, pose((-0.27, -0.10, -0.42), (-0.93, 0.10, -0.36), slide=CLOSED, chest=(1.10, -0.10, -0.03), pelvis=(0.56, 0.0), hips=(-0.03, -0.11, -0.32), **LONG_PASS), "linear"),
	(26, pose((-0.37, 0.00, -0.20), (-0.66, 0.26, 0.70), slide=CLOSED, chest=(1.58, -0.08, -0.06), pelvis=(0.76, 0.0), hips=(-0.05, -0.12, -0.32), **LONG_PASS), "out"),
	(31.5, pose((-0.16, -0.10, -0.42), (-0.42, 0.42, -0.80), slide=FOOT, chest=(0.70, -0.03, 0.0), pelvis=(0.28, 0.0), hips=(-0.02, -0.06, -0.14)), "inout"),
	(50, READY, "out"),
], cut=(15, 23))

# The opener: let down behind the right hip, the head near the ground, and
# swung up from there under the foe's guard till both arms are over the head
# and the heels are off the floor.
OPENER = clip("Opener", 48, (0, 11, 15, 21, 48), [
	(0, READY, "inout"),
	(5.4, pose((0.33, -0.22, -0.04), (0.76, -0.10, 0.62), slide=FOOT, chest=(-0.56, -0.06, 0.0), pelvis=(-0.22, 0.0), hips=(0.01, -0.07, 0.07)), "inout"),
	(11, pose((0.34, -0.30, 0.10), (0.42, -0.56, 0.71), slide=FOOT, chest=(-0.92, -0.14, 0.04), pelvis=(-0.44, 0.0), hips=(0.03, -0.18, 0.13), **SAT), "out"),
	(13.3, pose((0.27, -0.38, -0.22), (0.52, -0.80, -0.30), slide=FOOT, chest=(-0.28, -0.16, 0.0), pelvis=(0.0, 0.0), hips=(0.01, -0.16, -0.06)), "in"),
	(15, pose((0.05, -0.20, -0.53), (0.0, 0.10, -0.99), slide=CLOSED, chest=(0.38, -0.06, 0.0), pelvis=(0.30, 0.0), hips=(0.0, -0.07, -0.20), **STEP), "linear"),
	(17, pose((-0.12, 0.14, -0.44), (-0.36, 0.86, -0.36), slide=CLOSED, chest=(0.74, 0.06, -0.03), pelvis=(0.44, 0.0), hips=(-0.02, 0.0, -0.22), **STEP), "linear"),
	(22.5, pose((-0.17, 0.34, -0.20), (-0.36, 0.52, 0.77), slide=CLOSED, chest=(0.94, 0.14, -0.05), pelvis=(0.50, 0.0), hips=(-0.03, 0.03, -0.20), **STEP), "out"),
	(34, pose((0.04, 0.02, -0.34), (0.02, 0.98, -0.18), slide=FOOT, chest=(0.36, 0.03, 0.0), pelvis=(0.16, 0.0), hips=(0.0, 0.0, -0.09)), "inout"),
	(48, READY, "out"),
], cut=(12, 19))

# The finish: the head let fall down the left side and wheeled round by its
# own weight, up behind and over the top, the fighter leaping after it, both
# feet off the ground, and coming down with it on the spot the foe is on; then
# bent over it, and it is dragged out of the ground and heaved up again.
_LEAP = dict(foot_L=(0.0, 0.20, 0.02), foot_R=(0.0, 0.26, 0.06), foot_L_turn=(0.0, 0.20, 0.0), foot_R_turn=(0.20, 0.40, 0.0))
_CRASH = dict(foot_L=(0.0, 0.0, -0.30), foot_R=(0.02, 0.0, 0.02), foot_R_turn=(0.30, 0.40, 0.0))
FINISH = clip("Finish", 66, {"windup_start": 0, "lead": 19, "hit": 23, "follow_end": 31, "ready": 66, "hop": 15, "land": 22}, [
	(0, READY, "inout"),
	(3, pose((0.20, 0.14, -0.36), (0.24, 0.94, -0.24), slide=FOOT, chest=(-0.04, 0.04, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.0, 0.0)), "in"),
	(6, pose((-0.08, -0.04, -0.50), (-0.42, 0.10, -0.90), slide=FOOT, chest=(0.66, -0.10, -0.02), pelvis=(0.20, 0.0), hips=(-0.01, -0.05, -0.05)), "linear"),
	(8.6, pose((-0.28, -0.32, -0.34), (-0.60, -0.76, -0.24), slide=FOOT, chest=(1.10, -0.18, -0.05), pelvis=(0.40, 0.0), hips=(-0.03, -0.12, -0.02)), "linear"),
	(11, pose((-0.34, -0.20, -0.20), (-0.60, -0.20, 0.77), slide=FOOT, chest=(1.24, -0.08, -0.05), pelvis=(0.44, 0.0), hips=(-0.03, -0.17, 0.03)), "linear"),
	(14, pose((-0.18, 0.20, -0.26), (-0.36, 0.40, 0.84), slide=FOOT, chest=(0.84, 0.10, -0.03), pelvis=(0.28, 0.0), hips=(-0.01, -0.06, -0.02)), "linear"),
	(17, pose((0.02, 0.41, -0.20), (0.0, 0.42, 0.91), slide=FOOT, chest=(0.26, 0.24, 0.0), pelvis=(0.06, 0.0), hips=(0.0, 0.16, -0.02), **_LEAP), "out"),
	(19, pose((0.04, 0.43, -0.14), (0.03, 0.12, 0.99), slide=FOOT, chest=(0.16, 0.28, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.18, -0.02), **_LEAP), "inout"),
	(21.2, pose((0.04, 0.34, -0.40), (0.02, 0.96, 0.28), slide=FOOT, chest=(0.20, -0.02, 0.0), pelvis=(0.04, 0.0), hips=(0.0, 0.04, -0.08), foot_L=(0.0, 0.06, -0.24), foot_R=(0.0, 0.10, 0.06), foot_R_turn=(0.20, 0.36, 0.0)), "in"),
	(23, pose((0.03, -0.10, -0.56), (-0.01, 0.06, -1.0), slide=CLOSED, chest=(0.30, -0.26, 0.0), pelvis=(0.12, 0.0), hips=(0.0, -0.18, -0.20), **_CRASH), "linear"),
	(25, pose((0.03, -0.40, -0.42), (-0.02, -0.52, -0.85), slide=CLOSED, chest=(0.36, -0.44, 0.0), pelvis=(0.16, 0.0), hips=(0.0, -0.32, -0.22), **_CRASH), "linear"),
	(28.5, pose((0.03, -0.44, -0.40), (-0.02, -0.55, -0.83), slide=CLOSED, chest=(0.36, -0.48, 0.0), pelvis=(0.16, 0.0), hips=(0.0, -0.36, -0.20), **_CRASH), "out"),
	(31, pose((0.03, -0.43, -0.40), (-0.02, -0.54, -0.84), slide=CLOSED, chest=(0.35, -0.47, 0.0), pelvis=(0.15, 0.0), hips=(0.0, -0.35, -0.19), **_CRASH), "inout"),
	(35.5, pose((0.05, -0.30, -0.46), (0.01, -0.10, -0.995), slide=FOOT, chest=(0.28, -0.34, 0.0), pelvis=(0.10, 0.0), hips=(0.0, -0.28, -0.16), **_CRASH), "inout"),
	(43, pose((0.15, -0.24, -0.38), (0.16, 0.18, -0.97), slide=FOOT, chest=(0.0, -0.18, 0.0), pelvis=(-0.04, 0.0), hips=(0.01, -0.17, 0.0), foot_L=(0.0, 0.0, -0.14)), "inout"),
	(53, pose((0.27, -0.14, -0.24), (0.44, 0.72, -0.54), slide=FOOT, chest=(-0.22, 0.0, 0.02), pelvis=(-0.12, 0.0), hips=(0.01, -0.05, 0.04)), "inout"),
	(66, READY, "inout"),
], cut=(20, 27))

READY_FRAMES = 72


def _breathe(frame: float) -> dict:
	"""Slow and deep: the shoulders lift the whole weight a little."""
	t = math.tau * frame / READY_FRAMES
	breath, sway = 0.5 - 0.5 * math.cos(2.0 * t), math.sin(t)
	x, y, z = _AT
	bx, by, bz = _WAY
	return pose((x + 0.003 * sway, y + 0.014 * breath, z), (bx + 0.03 * sway, by, bz + 0.02 * sway), slide=FOOT,
			chest=(0.02 * sway, 0.02 * breath, 0.0), hips=(0.004 * sway, -0.008 * breath, -0.010 * sway), foot_R_turn=(0.0, 0.02 * sway))


STAND = clip("Ready", READY_FRAMES, {"loop": READY_FRAMES}, [(f, _breathe(f), "linear") for f in range(0, READY_FRAMES + 1, 3)])


def _guard(name: str, held: dict) -> dict:
	return clip(name, 14, {"up": 5}, [(0, READY, "inout"), (5, held, "out2"), (14, held, "inout")])


# The held guards, the haft a bar between two fists held wide: stood up on the
# side a blow comes to with the head on top, or laid over the brow; backing
# off, low and long in front; going in, slanted across the body, the shoulder
# behind the head.
_SET_R = pose((0.27, -0.28, -0.24), (0.02, 0.95, -0.30), slide=WIDE, chest=(-0.24, 0.0, 0.0), pelvis=(-0.06, 0.0), hips=(0.01, -0.06, 0.02))
_SET_L = pose((0.00, -0.28, -0.30), (-0.30, 0.90, -0.30), slide=WIDE, chest=(0.50, 0.0, 0.0), pelvis=(0.12, 0.0), hips=(-0.01, -0.06, 0.02))
_SET_UP = pose((0.27, 0.14, -0.26), (-0.94, 0.10, -0.32), slide=0.46, chest=(0.26, 0.05, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.09, 0.03))
_SET_BACK = pose((0.25, -0.26, -0.12), (-0.40, 0.30, -0.87), slide=WIDE, chest=(0.0, 0.02, 0.0), hips=(0.01, -0.06, 0.05))
_SET_IN = pose((0.23, -0.24, -0.26), (-0.50, 0.74, -0.45), slide=WIDE, chest=(0.24, -0.04, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.08, -0.03))
GUARD_R = _guard("Guard_R", _SET_R)
GUARD_L = _guard("Guard_L", _SET_L)
GUARD_UP = _guard("Guard_Up", _SET_UP)
GUARD_BACK = _guard("Guard_Back", _SET_BACK)
GUARD_IN = _guard("Guard_In", _SET_IN)


def _caught(name: str, held: dict, given: dict) -> dict:
	"""A blow stopped on the haft: hardly given to at all, the whole stance
	taking it."""
	return clip(name, 11, {"beat": 2, "ready": 11}, [(0, held, "inout"), (2, given, "out2"), (4, given, "inout"), (11, held, "inout")])


BLOCK_R = _caught("Block_R", _SET_R, pose((0.25, -0.27, -0.20), (-0.02, 0.97, -0.22), base=_SET_R, slide=WIDE, chest=(-0.30, 0.03, 0.02), hips=(0.0, -0.10, 0.06)))
BLOCK_L = _caught("Block_L", _SET_L, pose((0.02, -0.27, -0.26), (-0.24, 0.94, -0.22), base=_SET_L, slide=WIDE, chest=(0.56, 0.03, -0.02), hips=(0.0, -0.10, 0.06)))
BLOCK_UP = _caught("Block_Up", _SET_UP, pose((0.27, 0.10, -0.23), (-0.95, 0.08, -0.29), base=_SET_UP, slide=0.46, chest=(0.24, 0.08, 0.0), hips=(0.0, -0.14, 0.05)))


def _turned(name: str, held: dict, beat: dict, drawn: dict) -> dict:
	"""A blow knocked away with the head, which goes on round behind the
	shoulder for the blow that answers, the left hand back down the haft."""
	return clip(name, 22, {"beat": 2, "ready": 22}, [(0, held, "inout"), (2, beat, "out2"), (9, drawn, "inout"), (13, drawn, "inout"), (22, held, "inout")])


_ANSWER = pose((0.32, 0.02, -0.06), (0.36, 0.72, 0.60), slide=FOOT, chest=(-0.60, 0.05, 0.02), pelvis=(-0.24, 0.0), hips=(0.02, -0.06, 0.08), **SAT)
PARRY_R = _turned("Parry_R", _SET_R,
		pose((0.30, -0.24, -0.32), (0.34, 0.84, -0.42), slide=WIDE, chest=(-0.40, -0.02, 0.0), pelvis=(-0.12, 0.0), hips=(0.02, -0.06, -0.05)), _ANSWER)
PARRY_L = _turned("Parry_L", _SET_L,
		pose((-0.02, -0.24, -0.38), (-0.54, 0.74, -0.40), slide=WIDE, chest=(0.72, -0.02, 0.0), pelvis=(0.20, 0.0), hips=(-0.02, -0.06, -0.05)), _ANSWER)
PARRY_UP = _turned("Parry_Up", _SET_UP,
		pose((0.27, 0.20, -0.32), (-0.88, 0.28, -0.38), slide=0.44, chest=(0.34, 0.08, 0.0), hips=(0.0, -0.03, -0.03)), _ANSWER)

CLIPS = [LIGHT_RIGHT, LIGHT_LEFT, OVERHEAD, HEAVY, OPENER, FINISH, STAND, GUARD_R, GUARD_L, GUARD_UP, GUARD_BACK, GUARD_IN,
		BLOCK_R, BLOCK_L, BLOCK_UP, PARRY_R, PARRY_L, PARRY_UP]
