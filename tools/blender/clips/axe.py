"""The axe's clips (and the ice axe's): the Norse way with a bearded axe in one
hand and nothing in the other.

It is a chopping, hooking thing, so nothing here is a sword's cut. It waits
cocked by the right ear over the back leg, the empty hand out in front to feel
for the foe, and that hand is ripped back as the axe goes out, elbow first and
then flung open behind, so the whole trunk turns behind it
(`blocking._free_arm`). From the right a chop over the shoulder and down across
the body, from the left a backhand raked up from the hip on a passing step,
from above a chop straight down on a stamp; the heavy is hung down the back
and thrown over with the back foot leaping through. The beard does the rest: a
string opens a guard by hooking over it and ripping it aside, and ends with
the axe swung a full circle at the end of the arm, sunk into the foe, and the
foe hauled in on it. Frames at 30 a second, metres; the fist from the middle
of the shoulders, as the fighter sees it (`blocking.holding`); the empty arm
by which way its halves go in the chest's frame ("free").
"""
import math

from clips import blocking
from clips.blocking import FOE

WEAPON = ""
STANCE = dict(blocking.STANCE, chest=(-0.40, -0.10, 0.0), hips=(0.0, -0.10, 0.03),
		foot_L=(-0.10, 0.0, -0.24), foot_R=(0.14, 0.0, 0.25), foot_L_turn=(-0.12, 0.0, 0.0), foot_R_turn=(-0.70, 0.20, 0.0))
# The free arm: out towards the foe, stretched after him as the axe is drawn,
# let down as it starts, the elbow ripped back as it bites and the hand flung
# open after it; wide behind a backhand and on round after it; gathered in
# by the hip before one; out to its side under a blow from above.
AHEAD = {"free": ((-0.36, -0.76, -0.54), (0.04, 0.14, -0.99), FOE)}
AFTER = {"free": ((-0.26, -0.44, -0.86), (0.04, 0.22, -0.97), FOE)}
DROPS = {"free": ((-0.62, -0.72, -0.16), (-0.24, -0.36, -0.90))}
BACK = {"free": ((-0.52, -0.40, 0.76), (-0.36, -0.62, -0.56))}
FLUNG = {"free": ((-0.76, -0.36, 0.54), (-0.78, -0.48, 0.32))}
GATHERED = {"free": ((-0.50, -0.84, 0.16), (0.02, -0.70, -0.71))}
ASIDE = {"free": ((-0.74, -0.46, -0.34), (-0.46, 0.06, -0.88))}
WIDE = {"free": ((-0.90, -0.34, -0.10), (-0.80, -0.10, -0.60))}
SWEPT = {"free": ((-0.84, -0.36, 0.40), (-0.92, -0.26, 0.20))}
CLOSE = {"free": ((-0.40, -0.84, -0.32), (0.34, 0.36, -0.87))}


def pose(at=None, blade=None, base=None, **changes) -> dict:
	return blocking.holding(STANCE, base or READY, at, blade, **changes)


def clip(name: str, frames: int, marks: tuple, poses: list, **more) -> dict:
	keys = ("windup_start", "lead", "hit", "follow_end", "ready")
	return blocking.clip("Verge_Axe_" + name, frames, dict(zip(keys, marks)) if isinstance(marks, tuple) else marks, poses,
			stance=STANCE, tip=0.59, hinged_legs=True, picks_feet_up=True, loose_fist=0.4, **more)


_AT, _WAY = (0.28, -0.11, -0.25), (0.16, 0.84, -0.52)
READY = blocking.holding(STANCE, {}, _AT, _WAY, **AHEAD,
		chest=(0.0, 0.0, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.0, 0.0), foot_L=(0.0, 0.0, 0.0), foot_R=(0.0, 0.0, 0.0))

# How each blow steps, as the hammer's do but lighter.
SAT = dict(foot_L=(0.0, 0.0, 0.05), foot_L_turn=(0.0, -0.12, 0.0))
STEP = dict(foot_L=(0.0, 0.0, -0.28), foot_R=(0.0, 0.0, 0.03), foot_R_turn=(0.36, 0.30, 0.0))
PASSING = dict(foot_R=(-0.03, 0.08, -0.32), foot_L=(0.0, 0.0, 0.18), foot_R_turn=(0.40, -0.10, 0.0), foot_L_turn=(0.12, 0.10, 0.0))
PASS = dict(foot_R=(0.0, 0.0, -0.70), foot_L=(0.0, 0.0, 0.46), foot_R_turn=(0.75, -0.10, 0.0), foot_L_turn=(0.40, 0.42, 0.0))
LEAPING = dict(foot_R=(-0.02, 0.18, -0.40), foot_L=(0.0, 0.06, 0.20), foot_R_turn=(0.40, 0.10, 0.0), foot_L_turn=(0.12, 0.40, 0.0))
LONG_PASS = dict(foot_R=(0.0, 0.0, -0.84), foot_L=(0.0, 0.0, 0.52), foot_R_turn=(0.80, -0.10, 0.0), foot_L_turn=(0.50, 0.46, 0.0))
LIFTED = dict(foot_L=(0.0, 0.12, 0.0), foot_R=(0.0, 0.0, 0.0), foot_L_turn=(0.0, -0.14, 0.0))
COMING = dict(foot_L=(0.0, 0.09, -0.16))
STAMP = dict(foot_L=(0.0, 0.0, -0.32), foot_R=(0.0, 0.0, 0.02), foot_R_turn=(0.30, 0.34, 0.0))
LUNGE = dict(foot_L=(0.0, 0.0, -0.42), foot_R=(0.0, 0.0, 0.06), foot_R_turn=(0.45, 0.38, 0.0))

# From the right: up past the ear till the head hangs behind the shoulder, the
# empty hand pointing the way, then thrown over and down to the other hip.
LIGHT_RIGHT = clip("Light_R", 32, (0, 7, 10, 15, 32), [
	(0, READY, "inout"),
	(2.2, pose((0.36, 0.04, -0.08), (0.24, 0.92, 0.30), chest=(-0.26, 0.04, 0.02), pelvis=(-0.12, 0.0), hips=(0.01, -0.01, 0.04)), "in"),
	(4.8, pose((0.40, 0.17, 0.08), (0.18, 0.58, 0.79), **AFTER, chest=(-0.56, 0.08, 0.04), pelvis=(-0.26, 0.0), hips=(0.03, -0.03, 0.09), **SAT), "out"),
	(7, pose((0.41, 0.19, 0.11), (0.14, 0.42, 0.90), **AFTER, chest=(-0.66, 0.10, 0.05), pelvis=(-0.32, 0.0), hips=(0.03, -0.04, 0.11), **SAT), "inout"),
	(8.6, pose((0.35, 0.18, -0.26), (0.40, 0.88, 0.24), **DROPS, chest=(-0.12, -0.02, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.05, -0.05)), "in"),
	(10, pose((0.08, 0.00, -0.55), (-0.12, 0.30, -0.95), **BACK, chest=(0.50, -0.12, 0.0), pelvis=(0.34, 0.0), hips=(-0.01, -0.07, -0.18), **STEP), "linear"),
	(12, pose((-0.20, -0.24, -0.46), (-0.62, -0.42, -0.66), **FLUNG, chest=(0.96, -0.20, -0.04), pelvis=(0.50, 0.0), hips=(-0.03, -0.10, -0.21), **STEP), "linear"),
	(16, pose((-0.32, -0.33, -0.24), (-0.82, -0.52, 0.22), **FLUNG, chest=(1.22, -0.22, -0.06), pelvis=(0.58, 0.0), hips=(-0.04, -0.11, -0.21), **STEP), "out"),
	(23, pose((-0.02, -0.20, -0.42), (-0.34, 0.52, -0.78), chest=(0.56, -0.08, -0.02), pelvis=(0.22, 0.0), hips=(-0.02, -0.05, -0.09)), "inout"),
	(32, READY, "out"),
], cut=(8, 13))

# From the left: the backhand, the axe let down behind the left hip and raked
# up and out across the foe on a passing step, the chest thrown open.
LIGHT_LEFT = clip("Light_L", 32, (0, 7, 10, 15, 32), [
	(0, READY, "inout"),
	(2.2, pose((-0.10, -0.18, -0.38), (-0.62, 0.32, -0.71), chest=(0.66, -0.06, 0.0), pelvis=(0.16, 0.0), hips=(-0.01, -0.02, 0.02)), "in"),
	(4.8, pose((-0.30, -0.27, -0.22), (-0.84, -0.26, 0.48), **GATHERED, chest=(1.12, -0.12, -0.04), pelvis=(0.34, 0.0), hips=(-0.03, -0.07, 0.05)), "out"),
	(7, pose((-0.32, -0.29, -0.18), (-0.76, -0.36, 0.54), **GATHERED, chest=(1.24, -0.14, -0.05), pelvis=(0.40, 0.0), hips=(-0.03, -0.09, 0.06)), "inout"),
	(8.6, pose((-0.16, -0.24, -0.46), (-0.95, -0.24, -0.16), **GATHERED, chest=(0.76, -0.10, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.09, -0.08), **PASSING), "in"),
	(10, pose((0.14, -0.07, -0.56), (-0.34, 0.18, -0.92), **WIDE, chest=(0.16, -0.06, 0.0), pelvis=(-0.28, 0.0), hips=(0.01, -0.06, -0.24), **PASS), "linear"),
	(12, pose((0.44, 0.06, -0.43), (0.36, 0.42, -0.83), **SWEPT, chest=(-0.32, 0.02, 0.03), pelvis=(-0.44, 0.0), hips=(0.03, -0.05, -0.28), **PASS), "linear"),
	(16, pose((0.61, 0.17, -0.14), (0.70, 0.66, -0.26), **SWEPT, chest=(-0.68, 0.08, 0.05), pelvis=(-0.52, 0.0), hips=(0.04, -0.05, -0.27), **PASS), "out"),
	(23, pose((0.36, -0.02, -0.24), (0.34, 0.90, -0.27), chest=(-0.24, 0.02, 0.02), pelvis=(-0.18, 0.0), hips=(0.02, -0.03, -0.11)), "inout"),
	(32, READY, "out"),
], cut=(8, 13))

# Straight down: up on the back leg with the axe down the spine, and split.
OVERHEAD = clip("Overhead", 34, (0, 8, 11, 15, 34), [
	(0, READY, "inout"),
	(2.5, pose((0.27, 0.16, -0.22), (0.08, 0.97, 0.22), chest=(0.0, 0.08, 0.0), pelvis=(-0.04, 0.0), hips=(0.0, 0.02, 0.02)), "in"),
	(5.4, pose((0.25, 0.40, -0.08), (0.02, 0.48, 0.88), **ASIDE, chest=(-0.06, 0.18, 0.02), pelvis=(-0.08, 0.0), hips=(0.0, 0.05, 0.03), **LIFTED), "out"),
	(8, pose((0.27, 0.41, -0.04), (0.04, 0.26, 0.96), **ASIDE, chest=(-0.08, 0.22, 0.02), pelvis=(-0.08, 0.0), hips=(0.0, 0.05, 0.04), **LIFTED), "inout"),
	(9.6, pose((0.20, 0.33, -0.36), (0.0, 0.88, 0.47), **DROPS, chest=(0.16, 0.0, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.02, -0.06), **COMING), "in"),
	(11, pose((0.09, -0.05, -0.55), (-0.04, 0.46, -0.89), **BACK, chest=(0.46, -0.20, 0.0), pelvis=(0.18, 0.0), hips=(0.0, -0.09, -0.19), **STAMP), "linear"),
	(13, pose((0.05, -0.32, -0.47), (-0.06, -0.24, -0.97), **FLUNG, chest=(0.56, -0.34, 0.0), pelvis=(0.22, 0.0), hips=(0.0, -0.16, -0.22), **STAMP), "linear"),
	(16, pose((0.04, -0.42, -0.41), (-0.06, -0.46, -0.89), **FLUNG, chest=(0.58, -0.38, 0.0), pelvis=(0.22, 0.0), hips=(0.0, -0.18, -0.22), **STAMP), "out"),
	(20.5, pose((0.07, -0.27, -0.46), (-0.02, -0.06, -0.998), **DROPS, chest=(0.48, -0.26, 0.0), pelvis=(0.18, 0.0), hips=(0.0, -0.14, -0.19), **STAMP), "inout"),
	(27, pose((0.20, -0.17, -0.34), (0.10, 0.62, -0.78), chest=(0.16, -0.10, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.06, -0.09)), "inout"),
	(34, READY, "out"),
], cut=(9, 14))

# The heavy: hauled up by the brow over a deep back leg, the head hanging down
# the back and the elbow at the foe (where its own eyes still see the fist),
# the empty hand held at the foe's throat; then the back foot leaps through
# and the axe comes over with the whole weight falling behind it.
HEAVY = clip("Heavy", 42, {"windup_start": 0, "lead": 13, "hit": 17, "follow_end": 23, "ready": 42}, [
	(0, READY, "inout"),
	(4, pose((0.35, 0.10, -0.24), (0.20, 0.93, 0.30), chest=(-0.30, 0.05, 0.02), pelvis=(-0.18, 0.0), hips=(0.01, -0.03, 0.06)), "in"),
	(8.5, pose((0.31, 0.22, -0.18), (0.16, 0.66, 0.73), **AFTER, chest=(-0.44, 0.08, 0.04), pelvis=(-0.36, 0.0), hips=(0.03, -0.09, 0.13), **SAT), "linear"),
	(13, pose((0.30, 0.25, -0.18), (0.15, 0.60, 0.79), **AFTER, chest=(-0.52, 0.12, 0.05), pelvis=(-0.44, 0.0), hips=(0.04, -0.13, 0.15), **SAT), "out"),
	(15.2, pose((0.26, 0.31, -0.29), (0.12, 0.90, 0.42), **DROPS, chest=(-0.20, 0.06, 0.0), pelvis=(-0.02, 0.0), hips=(0.01, 0.02, -0.08), **LEAPING), "in"),
	(17, pose((0.09, -0.02, -0.56), (-0.10, 0.42, -0.90), **BACK, chest=(0.56, -0.16, 0.0), pelvis=(0.34, 0.0), hips=(-0.01, -0.09, -0.28), **LONG_PASS), "linear"),
	(19.4, pose((-0.18, -0.32, -0.46), (-0.55, -0.58, -0.60), **FLUNG, chest=(1.06, -0.30, -0.04), pelvis=(0.54, 0.0), hips=(-0.03, -0.16, -0.33), **LONG_PASS), "linear"),
	(24, pose((-0.31, -0.39, -0.26), (-0.78, -0.58, 0.22), **FLUNG, chest=(1.34, -0.32, -0.06), pelvis=(0.62, 0.0), hips=(-0.04, -0.19, -0.33), **LONG_PASS), "out"),
	(28.5, pose((-0.15, -0.28, -0.44), (-0.42, -0.10, -0.90), **DROPS, chest=(1.0, -0.24, -0.04), pelvis=(0.46, 0.0), hips=(-0.03, -0.15, -0.28), **LONG_PASS), "inout"),
	(34.5, pose((0.10, -0.18, -0.38), (-0.10, 0.68, -0.73), chest=(0.38, -0.08, -0.01), pelvis=(0.16, 0.0), hips=(-0.01, -0.07, -0.12)), "inout"),
	(42, READY, "out"),
], cut=(14, 20))

# The hook: thrown round past the edge of the foe's guard so the beard drops
# behind it, and ripped back by the hips till the elbow is behind the ribs.
_HOOKED = dict(STEP, foot_L=(0.0, 0.0, -0.24))
OPENER = clip("Opener", 38, (0, 9, 13, 18, 38), [
	(0, READY, "inout"),
	(4.5, pose((0.37, 0.05, -0.12), (0.40, 0.84, 0.36), **AHEAD, chest=(-0.36, 0.03, 0.02), pelvis=(-0.18, 0.0), hips=(0.01, -0.03, 0.06)), "inout"),
	(9, pose((0.43, 0.11, 0.08), (0.62, 0.42, 0.66), **AFTER, chest=(-0.72, 0.05, 0.04), pelvis=(-0.36, 0.0), hips=(0.03, -0.09, 0.12), **SAT), "out"),
	(11.3, pose((0.40, 0.08, -0.28), (0.82, 0.36, -0.44), **DROPS, chest=(-0.14, -0.02, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.08, -0.07)), "in"),
	(13, pose((0.14, 0.03, -0.55), (-0.34, 0.20, -0.92), **BACK, chest=(0.52, -0.08, 0.0), pelvis=(0.32, 0.0), hips=(-0.01, -0.08, -0.20), **_HOOKED), "linear"),
	(14.6, pose((0.12, -0.05, -0.50), (-0.50, 0.10, -0.86), **FLUNG, chest=(0.50, -0.06, 0.0), pelvis=(0.26, 0.0), hips=(0.0, -0.09, -0.16), **_HOOKED), "linear"),
	(19.5, pose((0.40, -0.19, 0.02), (-0.42, 0.22, -0.88), chest=(-0.62, 0.06, 0.04), pelvis=(-0.34, 0.0), hips=(0.03, -0.12, 0.12), **SAT), "out"),
	(28, pose((0.34, -0.14, -0.16), (0.02, 0.70, -0.71), chest=(-0.30, 0.03, 0.02), pelvis=(-0.14, 0.0), hips=(0.01, -0.05, 0.05)), "inout"),
	(38, READY, "out"),
], cut=(10, 13))

# The finish: from the backhand's end the axe falls forward and is swung a
# whole circle at the end of the arm, down past the thigh, up behind and over,
# into the longest step of all; it bites, and the foe is hauled in on it as
# the weight goes back.
FINISH = clip("Finish", 56, (0, 14, 18, 25, 56), [
	(0, READY, "inout"),
	(2.5, pose((0.24, 0.10, -0.50), (0.08, 0.60, -0.79), chest=(0.06, -0.04, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.0, -0.02)), "in"),
	(5, pose((0.32, -0.16, -0.50), (0.06, -0.62, -0.78), **DROPS, chest=(0.06, -0.12, 0.0), pelvis=(0.02, 0.0), hips=(0.0, -0.05, -0.02)), "linear"),
	(7.2, pose((0.48, -0.36, -0.04), (0.18, -0.84, 0.50), chest=(-0.40, -0.06, 0.02), pelvis=(-0.18, 0.0), hips=(0.02, -0.08, 0.07)), "linear"),
	(9.4, pose((0.50, -0.10, 0.18), (0.14, 0.16, 0.98), **AFTER, chest=(-0.74, 0.04, 0.04), pelvis=(-0.36, 0.0), hips=(0.03, -0.10, 0.13), **SAT), "linear"),
	(11.6, pose((0.38, 0.18, -0.06), (0.10, 0.64, 0.76), **AFTER, chest=(-0.56, 0.12, 0.05), pelvis=(-0.36, 0.0), hips=(0.03, -0.08, 0.14), **SAT), "linear"),
	(14, pose((0.30, 0.25, -0.18), (0.13, 0.60, 0.79), **AFTER, chest=(-0.46, 0.15, 0.05), pelvis=(-0.36, 0.0), hips=(0.03, -0.06, 0.13), **SAT), "out"),
	(16.3, pose((0.24, 0.31, -0.31), (0.10, 0.88, 0.46), **DROPS, chest=(-0.06, 0.02, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.02, -0.08)), "in"),
	(18, pose((0.09, -0.04, -0.56), (-0.07, 0.46, -0.89), **BACK, chest=(0.50, -0.18, 0.0), pelvis=(0.34, 0.0), hips=(-0.01, -0.10, -0.28), **LUNGE), "linear"),
	(19.6, pose((0.04, -0.20, -0.54), (-0.12, -0.04, -0.99), **FLUNG, chest=(0.66, -0.26, 0.0), pelvis=(0.42, 0.0), hips=(-0.02, -0.14, -0.32), **LUNGE), "linear"),
	(21.4, pose((0.05, -0.21, -0.52), (-0.12, -0.06, -0.99), **FLUNG, chest=(0.64, -0.26, 0.0), pelvis=(0.40, 0.0), hips=(-0.02, -0.14, -0.31), **LUNGE), "inout"),
	(28, pose((0.40, -0.24, 0.04), (-0.24, 0.10, -0.97), chest=(-0.68, 0.06, 0.04), pelvis=(-0.36, 0.0), hips=(0.03, -0.16, 0.15), **SAT), "inout"),
	(35, pose((0.40, -0.23, 0.05), (-0.22, 0.14, -0.965), chest=(-0.70, 0.06, 0.04), pelvis=(-0.36, 0.0), hips=(0.03, -0.15, 0.14), **SAT), "inout"),
	(45, pose((0.34, -0.14, -0.14), (0.04, 0.72, -0.69), chest=(-0.28, 0.03, 0.02), pelvis=(-0.14, 0.0), hips=(0.01, -0.05, 0.05)), "inout"),
	(56, READY, "inout"),
], cut=(15, 20))

# The guard hook, an ability of its own: the same reach over a guard, made
# long. The game counts it as landed the moment its windup is over, so the
# beard is behind the guard by "lead" and the haul is what follows.
HOOK = clip("Hook", 34, (0, 13, 14, 20, 34), [
	(0, READY, "inout"),
	(4, pose((0.38, 0.06, -0.10), (0.44, 0.82, 0.37), chest=(-0.44, 0.04, 0.02), pelvis=(-0.22, 0.0), hips=(0.01, -0.04, 0.07)), "inout"),
	(8, pose((0.44, 0.12, 0.10), (0.62, 0.42, 0.66), **AFTER, chest=(-0.84, 0.06, 0.05), pelvis=(-0.42, 0.0), hips=(0.03, -0.12, 0.14), **SAT), "out"),
	(10.8, pose((0.42, 0.09, -0.26), (0.84, 0.34, -0.42), **DROPS, chest=(-0.18, -0.02, 0.0), pelvis=(0.02, 0.0), hips=(0.0, -0.09, -0.08)), "in"),
	(13, pose((0.12, 0.02, -0.55), (-0.40, 0.14, -0.91), **BACK, chest=(0.60, -0.10, 0.0), pelvis=(0.36, 0.0), hips=(-0.01, -0.10, -0.24), **LUNGE), "out"),
	(14.4, pose((0.12, -0.04, -0.52), (-0.50, 0.06, -0.86), **FLUNG, chest=(0.56, -0.08, 0.0), pelvis=(0.32, 0.0), hips=(0.0, -0.11, -0.22), **LUNGE), "inout"),
	(20, pose((0.41, -0.18, 0.06), (-0.42, 0.24, -0.87), chest=(-0.76, 0.08, 0.05), pelvis=(-0.40, 0.0), hips=(0.03, -0.12, 0.06), **SAT), "out"),
	(26, pose((0.36, -0.15, -0.08), (-0.12, 0.60, -0.79), chest=(-0.44, 0.05, 0.02), pelvis=(-0.22, 0.0), hips=(0.02, -0.09, 0.08)), "inout"),
	(34, READY, "out"),
], cut=(10, 13))

READY_FRAMES = 60


def _breathe(frame: float) -> dict:
	"""Weight rocking from foot to foot, the axe nodding with it, the empty
	hand never quite still."""
	t = math.tau * frame / READY_FRAMES
	breath, sway = 0.5 - 0.5 * math.cos(2.0 * t), math.sin(t)
	x, y, z = _AT
	bx, by, bz = _WAY
	(ux, uy, uz), (fx, fy, fz), _ = AHEAD["free"]
	return pose((x + 0.006 * sway, y + 0.012 * breath, z), (bx + 0.03 * sway, by, bz + 0.05 * sway),
			chest=(0.025 * sway, 0.014 * breath, 0.0), hips=(0.006 * sway, -0.008 * breath, -0.014 * sway), foot_R_turn=(0.0, 0.03 * sway),
			free=((ux, uy, uz - 0.05 * sway), (fx + 0.07 * sway, fy + 0.08 * breath, fz), FOE))


STAND = clip("Ready", READY_FRAMES, {"loop": READY_FRAMES}, [(f, _breathe(f), "linear") for f in range(0, READY_FRAMES + 1, 3)])


def _guard(name: str, held: dict) -> dict:
	return clip(name, 12, {"up": 4}, [(0, READY, "inout"), (4, held, "out2"), (12, held, "inout")])


# The held guards: the haft stood up in front of the side a blow comes to, the
# head over the fist, or laid across over the brow; the empty hand held in
# close behind it. Backing off, the head hangs low in front to keep the foe
# off; going in, it leads high.
_SET_R = pose((0.31, -0.10, -0.32), (-0.08, 0.95, -0.30), **CLOSE, chest=(-0.14, 0.0, 0.0), pelvis=(-0.04, 0.0), hips=(0.01, -0.03, 0.03))
_SET_L = pose((-0.05, -0.12, -0.42), (-0.22, 0.93, -0.30), **CLOSE, chest=(0.62, 0.0, 0.0), pelvis=(0.14, 0.0), hips=(-0.01, -0.03, 0.03))
_SET_UP = pose((0.27, 0.19, -0.34), (-0.92, 0.20, -0.34), **CLOSE, chest=(0.12, 0.05, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.06, 0.04))
_SET_BACK = pose((0.28, -0.16, -0.34), (-0.18, 0.44, -0.88), **AHEAD, chest=(-0.04, 0.03, 0.0), hips=(0.01, -0.05, 0.05))
_SET_IN = pose((0.18, -0.03, -0.42), (-0.34, 0.86, -0.38), **CLOSE, chest=(0.26, -0.02, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.05, -0.03))
GUARD_R = _guard("Guard_R", _SET_R)
GUARD_L = _guard("Guard_L", _SET_L)
GUARD_UP = _guard("Guard_Up", _SET_UP)
GUARD_BACK = _guard("Guard_Back", _SET_BACK)
GUARD_IN = _guard("Guard_In", _SET_IN)


def _caught(name: str, held: dict, given: dict) -> dict:
	"""A blow stopped on the haft: driven in on it, then shoved back out."""
	return clip(name, 11, {"beat": 2, "ready": 11}, [(0, held, "inout"), (2, given, "out2"), (4, given, "inout"), (11, held, "inout")])


BLOCK_R = _caught("Block_R", _SET_R, pose((0.27, -0.09, -0.26), (-0.12, 0.97, -0.20), base=_SET_R, chest=(-0.24, 0.05, 0.02), hips=(0.0, -0.07, 0.08)))
BLOCK_L = _caught("Block_L", _SET_L, pose((-0.02, -0.11, -0.36), (-0.14, 0.97, -0.20), base=_SET_L, chest=(0.72, 0.05, -0.02), hips=(0.0, -0.07, 0.08)))
BLOCK_UP = _caught("Block_Up", _SET_UP, pose((0.26, 0.12, -0.31), (-0.94, 0.16, -0.29), base=_SET_UP, chest=(0.10, 0.09, 0.0), hips=(0.0, -0.12, 0.06)))


def _turned(name: str, held: dict, beat: dict, drawn: dict) -> dict:
	"""A blow knocked aside with the head, which goes on round over the
	shoulder for the chop that answers."""
	return clip(name, 18, {"beat": 2, "ready": 18}, [(0, held, "inout"), (2, beat, "out2"), (7.5, drawn, "inout"), (11, drawn, "inout"), (18, held, "inout")])


_ANSWER = pose((0.39, 0.12, 0.02), (0.20, 0.74, 0.64), **AHEAD, chest=(-0.50, 0.06, 0.03), pelvis=(-0.22, 0.0), hips=(0.02, -0.05, 0.09), **SAT)
PARRY_R = _turned("Parry_R", _SET_R,
		pose((0.40, -0.06, -0.38), (0.36, 0.84, -0.41), **CLOSE, chest=(-0.36, -0.02, 0.0), pelvis=(-0.10, 0.0), hips=(0.02, -0.03, -0.03)), _ANSWER)
PARRY_L = _turned("Parry_L", _SET_L,
		pose((-0.14, -0.08, -0.44), (-0.56, 0.74, -0.37), **SWEPT, chest=(0.86, -0.02, 0.0), pelvis=(0.22, 0.0), hips=(-0.02, -0.03, -0.03)), _ANSWER)
PARRY_UP = _turned("Parry_Up", _SET_UP,
		pose((0.29, 0.25, -0.38), (-0.72, 0.60, -0.35), **CLOSE, chest=(0.20, 0.08, 0.0), hips=(0.0, -0.01, -0.02)), _ANSWER)

CLIPS = [LIGHT_RIGHT, LIGHT_LEFT, OVERHEAD, HEAVY, OPENER, FINISH, HOOK, STAND, GUARD_R, GUARD_L, GUARD_UP, GUARD_BACK, GUARD_IN,
		BLOCK_R, BLOCK_L, BLOCK_UP, PARRY_R, PARRY_L, PARRY_UP]
