"""The knife's clips: Kali with the blade out of the little finger's side, the
point down and forward ("pakal", the ice-pick grip), and never turned over.

A knife held that way does three things, and the set is built on them. It
slashes when the fist goes across like a hook punch, thumb up and the blade
hanging under it, the knuckles' side leading. It stabs backhand, the point
going first as the forearm whips out from the other shoulder. And it stabs
down. The empty hand is half of it: open, out ahead, it lies on the foe's arm
before the knife comes and is drawn back under it as the
knife goes in. Every blow is drawn out past one side of the body and followed
through past the other, the chest turned after it, because the player watches
it from behind, where anything kept in front of the chest is hidden
(docs/systems/melee.md, "A blow is staged for the camera behind its owner").
The feet are quick and go deep, the
whole man inside the foe's reach before he is out of it again. A string opens
a guard by the empty hand slapping it aside, and ends by going round: ducked
under, the ribs drawn across on the way, and the point put in backhand from
the side. Frames at 30 a second, metres; `at` is where the fist is, from
the middle of the shoulders as the fighter sees it, and the forearm's roll
says where the knife points (`_handle`); the empty hand in the actor's own frame ("off").
"""
import math

import numpy as np

from clips import blocking

WEAPON = ""
# Low, the feet well apart, over the balls of them, the knife hand's shoulder back.
STANCE = dict(blocking.STANCE, chest=(-0.34, -0.15, 0.0), hips=(0.0, -0.15, 0.0),
		foot_L=(-0.10, 0.0, -0.22), foot_R=(0.13, 0.0, 0.25), foot_L_turn=(-0.10, 0.0, 0.0), foot_R_turn=(-0.55, 0.24, 0.0))
# The empty hand: open, thumb up, laid on the foe's arm ("feel"), slapping
# across it, drawn back to the ribs or the heart, tucked under the knife's end
# at the belly with the elbow behind (from behind, the knife shows over it), and
# out for balance.
PALM = ((0.10, 0.90, 0.40), (0.25, 0.45, -0.86))
FEEL = {"off": ((-0.13, 1.33, -0.46),) + PALM, "off_elbow": (-0.36, 1.00, -0.16), "off_shoulder": (0.18, 0.03)}
REACH = {"off": ((-0.12, 1.34, -0.56),) + PALM, "off_elbow": (-0.34, 1.02, -0.22), "off_shoulder": (0.26, 0.04)}
SLAP = {"off": ((0.10, 1.20, -0.42),) + PALM, "off_elbow": (-0.24, 0.98, -0.18), "off_shoulder": (0.26, 0.0)}
RIBS = {"off": ((-0.17, 1.16, -0.09),) + PALM, "off_elbow": (-0.40, 0.90, 0.18), "off_shoulder": (0.0, 0.0)}
HEART = {"off": ((-0.10, 1.19, -0.28),) + PALM, "off_elbow": (-0.35, 0.94, -0.02), "off_shoulder": (0.10, 0.0)}
BELLY = {"off": ((-0.16, 1.07, -0.02),) + PALM, "off_elbow": (-0.10, 1.00, 0.27), "off_shoulder": (0.0, 0.0)}
WIDE = {"off": ((-0.42, 1.26, -0.16),) + PALM, "off_elbow": (-0.48, 1.00, 0.06), "off_shoulder": (-0.02, 0.05)}


## The right arm (metres): half the shoulders' width, the upper arm, and the
## forearm on to the middle of the fist.
SHOULDER, UPPER, FORE = 0.19, 0.25, 0.31


def _handle(chest: tuple, at: tuple, roll: float, lean: float) -> tuple:
	"""Which way the handle runs out of the thumb's side (the knife's point the
	other way) with the fist `at` and the forearm rolled `roll` degrees from
	thumb up: 0 hangs the blade under a forearm held out and points it at the
	foe from one stood up, 90 lays it out to the right. Worked out from where
	the elbow hangs, or every new place for the fist broke the wrist. `lean` is
	how far the point trails back to the elbow (a fist holds it at 40)."""
	yaw = chest[0] + STANCE["chest"][0]
	c, s = math.cos(yaw), math.sin(yaw)
	shoulder = np.array((SHOULDER * c, 0.0, -SHOULDER * s))
	hang = np.array((0.62 * c + 0.25 * s, -0.75, 0.25 * c - 0.62 * s))
	to = np.array(at) - shoulder
	far = min(float(np.linalg.norm(to)), (UPPER + FORE) * 0.995)
	to = to / np.linalg.norm(to)
	along = (UPPER ** 2 - FORE ** 2 + far ** 2) / (2.0 * far)
	hang = hang - to * hang.dot(to)
	elbow = shoulder + to * along + hang / np.linalg.norm(hang) * math.sqrt(max(UPPER ** 2 - along ** 2, 0.0))
	fore = np.array(at) - elbow
	fore = fore / np.linalg.norm(fore)
	up = np.array((0.0, 1.0, 0.35))
	up = up - fore * up.dot(fore)
	up = up / np.linalg.norm(up)
	r, t = math.radians(roll), math.radians(lean)
	thumb = up * math.cos(r) + np.cross(up, fore) * math.sin(r)
	return tuple(float(v) for v in thumb * math.cos(t) + fore * math.sin(t))


def pose(at=None, roll=None, base=None, lean=20.0, **changes) -> dict:
	base = base or READY
	return blocking.holding(STANCE, base, at, None if at is None else _handle(changes.get("chest", base.get("chest")), at, roll, lean), **changes)


def clip(name: str, frames: int, marks: tuple, poses: list, **more) -> dict:
	keys = ("windup_start", "lead", "hit", "follow_end", "ready")
	return blocking.clip("Verge_Knife_" + name, frames, dict(zip(keys, marks)) if isinstance(marks, tuple) else marks, poses,
			stance=STANCE, tip=-0.32, hinged_legs=True, picks_feet_up=True, loose_fist=0.3, **more)


_AT, _ROLL = (0.21, 0.08, -0.38), 20.0
READY = pose(_AT, _ROLL, {"off_by_head": (1.0, 1.0)}, lean=14.0, **FEEL, chest=(0.0, 0.0, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.0, 0.0), foot_L=(0.0, 0.0, 0.0), foot_R=(0.0, 0.0, 0.0))
READY["off_by_head"] = (1.0, 1.0)

SAT = dict(foot_L=(0.0, 0.0, 0.04), foot_L_turn=(0.0, -0.10, 0.0))
STEP = dict(foot_L=(0.0, 0.0, -0.26), foot_R=(0.0, 0.0, 0.02), foot_R_turn=(0.36, 0.28, 0.0))
PASSING = dict(foot_R=(-0.03, 0.07, -0.30), foot_L=(0.0, 0.0, 0.16), foot_R_turn=(0.40, -0.10, 0.0), foot_L_turn=(0.12, 0.10, 0.0))
PASS = dict(foot_R=(0.0, 0.0, -0.62), foot_L=(0.0, 0.0, 0.40), foot_R_turn=(0.70, -0.10, 0.0), foot_L_turn=(0.40, 0.42, 0.0))
LONG_PASS = dict(foot_R=(0.0, 0.0, -0.80), foot_L=(0.0, 0.0, 0.52), foot_R_turn=(0.75, -0.10, 0.0), foot_L_turn=(0.50, 0.46, 0.0))
LIFTED = dict(foot_L=(0.0, 0.10, -0.02), foot_R=(0.0, 0.0, 0.0), foot_L_turn=(0.0, -0.12, 0.0))
COMING = dict(foot_L=(0.0, 0.09, -0.16))
STAMP = dict(foot_L=(0.0, 0.0, -0.30), foot_R=(0.0, 0.0, 0.02), foot_R_turn=(0.30, 0.34, 0.0))

# From the right, down and across: drawn out past the shoulder, through the neck
# with the front foot's step, and out past the left hip with the chest turned
# side on.
LIGHT_RIGHT = clip("Light_R", 26, (0, 5, 7.5, 12, 26), [
	(0, READY, "inout"),
	(2.6, pose((0.42, 0.16, -0.16), 10, **REACH, chest=(-0.44, 0.04, 0.02), pelvis=(-0.22, 0.0), hips=(0.02, -0.02, 0.05)), "out"),
	(5, pose((0.46, 0.24, -0.02), 0, **REACH, chest=(-0.68, 0.06, 0.04), pelvis=(-0.34, 0.0), hips=(0.03, -0.03, 0.08), **SAT), "inout"),
	(6.4, pose((0.37, 0.17, -0.36), 8, **FEEL, chest=(-0.04, -0.04, -0.04), pelvis=(0.06, 0.0), hips=(0.0, -0.05, -0.08)), "in"),
	(7.5, pose((0.22, 0.05, -0.53), 4, **HEART, chest=(0.56, -0.10, -0.14), pelvis=(0.40, 0.0), hips=(-0.05, -0.08, -0.20), **STEP), "linear"),
	(9.2, pose((-0.25, -0.02, -0.50), -14, **BELLY, chest=(1.18, -0.13, -0.10), pelvis=(0.66, 0.0), hips=(-0.03, -0.11, -0.23), **STEP), "linear"),
	(12.5, pose((-0.44, -0.05, -0.33), -35, **BELLY, chest=(1.58, -0.14, -0.06), pelvis=(0.80, 0.0), hips=(-0.03, -0.13, -0.23), **STEP), "out"),
	(18.5, pose((0.02, 0.0, -0.44), 14, chest=(0.60, -0.06, -0.02), pelvis=(0.30, 0.0), hips=(-0.02, -0.05, -0.11)), "inout"),
	(26, READY, "out"),
], cut=(6, 10))

# From the left: the point first, whipped out backhand from the other shoulder
# as the back foot comes through, up and open.
LIGHT_LEFT = clip("Light_L", 26, (0, 5, 7.5, 12, 26), [
	(0, READY, "inout"),
	(2.6, pose((-0.22, -0.02, -0.42), 30, **RIBS, chest=(0.98, -0.08, 0.0), pelvis=(0.36, 0.0), hips=(-0.01, -0.06, 0.02)), "out"),
	(5, pose((-0.42, -0.05, -0.32), 16, **BELLY, chest=(1.52, -0.12, -0.04), pelvis=(0.62, 0.0), hips=(-0.03, -0.12, 0.04)), "inout"),
	(6.4, pose((-0.16, 0.03, -0.47), 60, **RIBS, chest=(0.80, -0.08, 0.0), pelvis=(0.10, 0.0), hips=(0.0, -0.10, -0.09), **PASSING), "in"),
	(7.5, pose((0.15, 0.11, -0.54), 80, **WIDE, chest=(0.06, -0.03, 0.02), pelvis=(-0.28, 0.0), hips=(0.01, -0.06, -0.24), **PASS), "linear"),
	(9.2, pose((0.41, 0.18, -0.36), 76, **WIDE, chest=(-0.34, 0.02, 0.04), pelvis=(-0.46, 0.0), hips=(0.03, -0.04, -0.28), **PASS), "linear"),
	(12.5, pose((0.47, 0.19, -0.26), 56, **WIDE, chest=(-0.62, 0.05, 0.06), pelvis=(-0.54, 0.0), hips=(0.04, -0.03, -0.27), **PASS), "out"),
	(18.5, pose((0.33, 0.12, -0.34), 36, chest=(-0.30, 0.02, 0.02), pelvis=(-0.22, 0.0), hips=(0.02, -0.03, -0.12)), "inout"),
	(26, READY, "out"),
])

# Down: up on the toes with the elbow over the ear, the empty hand holding the
# guard down, dropped in behind the collar bone and torn out down to the right.
OVERHEAD = clip("Overhead", 28, (0, 6, 8.5, 12.5, 28), [
	(0, READY, "inout"),
	(3, pose((0.34, 0.27, -0.22), 5, **REACH, chest=(-0.20, 0.08, 0.02), pelvis=(-0.10, 0.0), hips=(0.0, 0.04, 0.03)), "out"),
	(6, pose((0.31, 0.42, -0.10), 0, **REACH, chest=(-0.34, 0.18, 0.04), pelvis=(-0.18, 0.0), hips=(0.0, 0.09, 0.03), **LIFTED), "inout"),
	(7.4, pose((0.27, 0.32, -0.39), 0, **SLAP, chest=(0.08, 0.0, -0.04), pelvis=(0.04, 0.0), hips=(0.0, 0.01, -0.08), **COMING), "in"),
	(8.5, pose((0.17, 0.05, -0.54), 0, **SLAP, chest=(0.34, -0.18, -0.08), pelvis=(0.16, 0.0), hips=(0.0, -0.08, -0.21), **STAMP), "linear"),
	(10.4, pose((0.24, -0.19, -0.46), 18, **HEART, chest=(0.18, -0.34, -0.04), pelvis=(0.10, 0.0), hips=(0.01, -0.17, -0.24), **STAMP), "linear"),
	(13, pose((0.35, -0.24, -0.35), 34, **HEART, chest=(-0.08, -0.40, 0.02), pelvis=(0.0, 0.0), hips=(0.02, -0.21, -0.24), **STAMP), "out"),
	(18, pose((0.30, 0.0, -0.38), 24, chest=(0.0, -0.18, 0.0), pelvis=(0.0, 0.0), hips=(0.0, -0.10, -0.13)), "inout"),
	(28, READY, "out"),
])

# The heavy: drawn up beside the ear like a sting, the point on the foe and
# the empty hand on his arm; then he sinks and takes the longest step he has, right through, the
# knife driven in high and dragged across and down past the left hip.
HEAVY = clip("Heavy", 38, (0, 10, 14, 20, 38), [
	(0, READY, "inout"),
	(3.5, pose((0.40, 0.14, -0.14), 15, **REACH, chest=(-0.46, 0.05, 0.03), pelvis=(-0.22, 0.0), hips=(0.02, -0.03, 0.06)), "in"),
	(7, pose((0.42, 0.28, 0.03), 0, **REACH, chest=(-0.90, 0.08, 0.05), pelvis=(-0.42, 0.0), hips=(0.04, -0.10, 0.14), **SAT), "linear"),
	(10, pose((0.40, 0.34, 0.07), 0, **REACH, chest=(-1.02, 0.10, 0.06), pelvis=(-0.50, 0.0), hips=(0.04, -0.14, 0.17), **SAT), "out"),
	(12.3, pose((0.35, 0.35, -0.29), 0, **SLAP, chest=(-0.20, 0.0, 0.0), pelvis=(-0.02, 0.0), hips=(0.01, -0.02, -0.11), **PASSING), "in"),
	(14, pose((0.24, 0.12, -0.53), 0, **RIBS, chest=(0.54, -0.18, -0.16), pelvis=(0.38, 0.0), hips=(-0.05, -0.11, -0.32), **LONG_PASS), "linear"),
	(16, pose((-0.14, -0.05, -0.54), -8, **BELLY, chest=(1.10, -0.26, -0.12), pelvis=(0.66, 0.0), hips=(-0.02, -0.18, -0.36), **LONG_PASS), "linear"),
	(20.5, pose((-0.44, -0.08, -0.32), -35, **BELLY, chest=(1.66, -0.24, -0.08), pelvis=(0.86, 0.0), hips=(-0.03, -0.21, -0.36), **LONG_PASS), "out"),
	(26, pose((0.08, 0.02, -0.45), 14, chest=(0.66, -0.12, -0.02), pelvis=(0.34, 0.0), hips=(0.0, -0.10, -0.22), foot_R=(0.0, 0.03, -0.42), foot_L=(0.0, 0.0, 0.28)), "inout"),
	(38, READY, "inout"),
])

# The guard opened: the empty hand slaps it across and holds it there, and the
# knife cuts in over the top of it and out past the left side.
OPENER = clip("Opener", 36, (0, 9, 12, 17, 36), [
	(0, READY, "inout"),
	(3.2, pose((0.36, 0.06, -0.20), 12, off=((-0.30, 1.42, -0.40),) + PALM, off_elbow=(-0.46, 1.08, -0.10), off_shoulder=(0.10, 0.06),
			chest=(-0.14, 0.03, 0.02), pelvis=(-0.06, 0.0), hips=(0.0, -0.01, 0.02)), "inout"),
	(6.4, pose((0.45, 0.15, -0.05), 5, **SLAP, chest=(-0.70, -0.03, 0.03), pelvis=(-0.28, 0.0), hips=(0.02, -0.04, -0.02)), "in"),
	(9, pose((0.46, 0.27, 0.03), 0, **SLAP, chest=(-0.92, 0.02, 0.05), pelvis=(-0.42, 0.0), hips=(0.04, -0.07, 0.05)), "out"),
	(10.8, pose((0.38, 0.17, -0.33), 5, **SLAP, chest=(-0.12, -0.05, -0.02), pelvis=(0.04, 0.0), hips=(0.01, -0.08, -0.09)), "in"),
	(12, pose((0.22, 0.05, -0.53), 6, **HEART, chest=(0.56, -0.12, -0.14), pelvis=(0.40, 0.0), hips=(-0.05, -0.10, -0.22), **STEP), "linear"),
	(14, pose((-0.26, -0.02, -0.50), -14, **BELLY, chest=(1.20, -0.14, -0.10), pelvis=(0.68, 0.0), hips=(-0.03, -0.13, -0.25), **STEP), "linear"),
	(18, pose((-0.44, -0.03, -0.32), -35, **BELLY, chest=(1.64, -0.14, -0.06), pelvis=(0.84, 0.0), hips=(-0.04, -0.14, -0.25), **STEP), "out"),
	(25, pose((0.02, 0.0, -0.44), 14, chest=(0.66, -0.06, -0.01), pelvis=(0.32, 0.0), hips=(-0.02, -0.06, -0.12)), "inout"),
	(36, READY, "out"),
], cut=(10, 15))

# The finish: from the backhand's end he drops under the foe's arm, draws the
# edge across the ribs on the way past, winds up tight behind his own shoulder
# and, as the game carries him round to the side, comes up off the back foot
# with the point backhand into the foe's back; it stays in a moment and is torn
# out behind him.
DUCK = dict(foot_L=(-0.04, 0.0, -0.12), foot_R=(0.03, 0.0, 0.10), foot_L_turn=(-0.12, -0.05, 0.0), foot_R_turn=(0.10, 0.20, 0.0))
FINISH = clip("Finish", 54, (0, 13, 17, 24, 54), [
	(0, READY, "inout"),
	(2.5, pose((0.46, 0.12, -0.18), 45, **REACH, chest=(-0.42, -0.04, 0.02), pelvis=(-0.14, 0.0), hips=(0.02, -0.08, 0.02)), "in"),
	(4.6, pose((0.32, -0.08, -0.40), 25, **WIDE, chest=(-0.10, -0.16, 0.06), pelvis=(0.0, 0.0), hips=(0.02, -0.18, -0.02), **DUCK), "linear"),
	(6.8, pose((0.02, -0.15, -0.50), 20, **RIBS, chest=(0.50, -0.24, 0.0), pelvis=(0.24, 0.0), hips=(0.02, -0.25, -0.07), **DUCK), "linear"),
	(9.4, pose((-0.32, -0.14, -0.40), 36, **RIBS, chest=(1.20, -0.22, -0.02), pelvis=(0.54, 0.0), hips=(0.0, -0.26, -0.05), **DUCK), "linear"),
	(13, pose((-0.42, -0.03, -0.31), 20, **BELLY, chest=(1.60, -0.16, -0.04), pelvis=(0.72, 0.0), hips=(-0.02, -0.24, 0.0), **DUCK), "out"),
	(15.4, pose((-0.16, 0.08, -0.47), 62, **RIBS, chest=(0.84, -0.06, 0.0), pelvis=(0.08, 0.0), hips=(0.0, -0.12, -0.10), **PASSING), "in"),
	(17, pose((0.14, 0.13, -0.56), 78, **WIDE, chest=(0.04, -0.06, 0.0), pelvis=(-0.32, 0.0), hips=(0.02, -0.07, -0.27), **LONG_PASS), "linear"),
	(19, pose((0.44, 0.19, -0.30), 76, **WIDE, chest=(-0.42, 0.0, 0.04), pelvis=(-0.48, 0.0), hips=(0.03, -0.09, -0.32), **LONG_PASS), "linear"),
	(24, pose((0.50, 0.24, -0.16), 62, **WIDE, chest=(-0.58, 0.02, 0.05), pelvis=(-0.52, 0.0), hips=(0.04, -0.10, -0.32), **LONG_PASS), "inout"),
	(29, pose((0.46, -0.10, 0.02), 30, **REACH, chest=(-0.92, -0.03, 0.04), pelvis=(-0.56, 0.0), hips=(0.04, -0.13, -0.20), **LONG_PASS), "in"),
	(35, pose((0.44, -0.12, 0.03), 28, **REACH, chest=(-0.88, -0.03, 0.04), pelvis=(-0.52, 0.0), hips=(0.04, -0.13, -0.18), **LONG_PASS), "out"),
	(44, pose((0.28, 0.0, -0.28), 50, chest=(-0.26, -0.01, 0.02), pelvis=(-0.18, 0.0), hips=(0.02, -0.05, -0.07)), "inout"),
	(54, READY, "inout"),
])

READY_FRAMES = 44


def _breathe(frame: float) -> dict:
	"""Never still: a small bounce over the feet, the knife weaving and the
	empty hand feeling about in front of it."""
	t = math.tau * frame / READY_FRAMES
	bounce, sway = 0.5 - 0.5 * math.cos(2.0 * t), math.sin(t)
	x, y, z = _AT
	(ox, oy, oz), up, knuckles = FEEL["off"]
	out = pose((x + 0.014 * sway, y + 0.010 * bounce, z - 0.012 * math.sin(2.0 * t)), _ROLL + 5.0 * math.cos(t), lean=14.0,
			chest=(0.03 * sway, 0.012 * bounce, 0.0), hips=(0.012 * sway, -0.014 * bounce, -0.010 * sway), foot_R_turn=(0.0, 0.05 * bounce),
			off=((ox - 0.018 * sway, oy + 0.014 * math.cos(t), oz - 0.018 * sway), up, knuckles))
	out["off_by_head"] = (1.0, 1.0)
	return out


STAND = clip("Ready", READY_FRAMES, {"loop": READY_FRAMES}, [(f, _breathe(f), "linear") for f in range(0, READY_FRAMES + 1, 2)])


def _guard(name: str, held: dict) -> dict:
	return clip(name, 12, {"up": 3}, [(0, READY, "inout"), (3, held, "out2"), (12, held, "inout")])


# The held guards: the forearm stood up on the side a blow comes to with the
# blade hung in front of it, the empty hand backing the wrist; over the brow it
# lies across. Backing off, the open hand is out to keep him away; going in,
# both are tucked under the chin.
BACKED = {"off": ((-0.06, 1.34, -0.30),) + PALM, "off_elbow": (-0.34, 1.02, -0.08), "off_shoulder": (0.14, 0.03)}
_SET_R = pose((0.29, 0.16, -0.37), 0, **BACKED, chest=(-0.22, 0.0, 0.0), pelvis=(-0.04, 0.0), hips=(0.01, -0.04, 0.02))
_SET_L = pose((-0.21, 0.13, -0.37), 8, **dict(BACKED, off=((-0.20, 1.26, -0.20),) + PALM), chest=(0.76, 0.0, 0.0), pelvis=(0.20, 0.0), hips=(-0.01, -0.05, 0.02))
_SET_UP = pose((0.07, 0.35, -0.32), 95, lean=4.0, **dict(BACKED, off=((-0.09, 1.30, -0.27),) + PALM), chest=(0.22, 0.04, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.08, 0.03))
_SET_BACK = pose((0.28, 0.02, -0.26), 24, **REACH, chest=(-0.14, 0.04, 0.0), hips=(0.01, -0.05, 0.05))
_SET_IN = pose((0.22, 0.11, -0.35), 12, **BACKED, chest=(0.16, -0.05, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.08, -0.04))
GUARD_R = _guard("Guard_R", _SET_R)
GUARD_L = _guard("Guard_L", _SET_L)
GUARD_UP = _guard("Guard_Up", _SET_UP)
GUARD_BACK = _guard("Guard_Back", _SET_BACK)
GUARD_IN = _guard("Guard_In", _SET_IN)


def _caught(name: str, held: dict, given: dict) -> dict:
	"""A blow stopped on the forearm's blade: he gives with it and comes back."""
	return clip(name, 10, {"beat": 2, "ready": 10}, [(0, held, "inout"), (2, given, "out2"), (3.6, given, "inout"), (10, held, "inout")])


BLOCK_R = _caught("Block_R", _SET_R, pose((0.28, 0.12, -0.23), 0, base=_SET_R, chest=(-0.42, 0.10, 0.05), hips=(-0.02, -0.14, 0.12)))
BLOCK_L = _caught("Block_L", _SET_L, pose((-0.16, 0.10, -0.29), 8, base=_SET_L, chest=(0.94, 0.09, -0.05), hips=(0.02, -0.14, 0.12)))
BLOCK_UP = _caught("Block_Up", _SET_UP, pose((0.08, 0.25, -0.27), 95, lean=4.0, base=_SET_UP, chest=(0.20, 0.13, 0.0), hips=(0.0, -0.24, 0.08)))


def _turned(name: str, held: dict, beat: dict, drawn: dict) -> dict:
	"""A blow passed on by the empty hand while the knife nips the arm that
	threw it, and is drawn back with the point on him."""
	return clip(name, 17, {"beat": 2, "ready": 17}, [(0, held, "inout"), (2, beat, "out2"), (6.5, drawn, "inout"), (10, drawn, "inout"), (17, held, "inout")])


_ANSWER = pose((0.45, 0.25, -0.03), 0, **REACH, chest=(-0.70, 0.05, 0.04), pelvis=(-0.32, 0.0), hips=(0.03, -0.08, 0.08), **SAT)
PARRY_R = _turned("Parry_R", _SET_R,
		pose((0.46, 0.08, -0.25), 34, **dict(SLAP, off=((0.12, 1.30, -0.44),) + PALM), chest=(-0.62, -0.04, 0.05), pelvis=(-0.22, 0.0), hips=(0.03, -0.06, -0.04)), _ANSWER)
PARRY_L = _turned("Parry_L", _SET_L,
		pose((-0.27, -0.02, -0.37), 24, off=((-0.45, 1.30, -0.24),) + PALM, off_elbow=(-0.52, 1.04, 0.0), off_shoulder=(0.06, 0.05),
				chest=(1.02, -0.06, -0.05), pelvis=(0.30, 0.0), hips=(-0.03, -0.07, -0.04)), _ANSWER)
PARRY_UP = _turned("Parry_Up", _SET_UP,
		pose((0.25, 0.42, -0.27), 80, **dict(REACH, off=((-0.10, 1.46, -0.44),) + PALM), chest=(-0.16, 0.13, 0.03), hips=(0.0, 0.03, -0.05)), _ANSWER)

CLIPS = [LIGHT_RIGHT, LIGHT_LEFT, OVERHEAD, HEAVY, OPENER, FINISH, STAND, GUARD_R, GUARD_L, GUARD_UP, GUARD_BACK, GUARD_IN,
		BLOCK_R, BLOCK_L, BLOCK_UP, PARRY_R, PARRY_L, PARRY_UP]
