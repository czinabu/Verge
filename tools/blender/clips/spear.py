"""The spear's clips: the Chinese spear, with the Japanese one's upright back.

The left foot leads and the body stands side-on behind the point. The right
hand holds the butt end by the hip and drives; the left only guides, the shaft
running through it, so a thrust goes out by the whole length of the arm and
the back hand ends beside the front one. The point is never still on its way:
it rolls round the foe's weapon first (lan, na) and then goes straight
(zha). From the right a thrust to the middle, from the left a rising one to
the throat on a passing step, from above the whole shaft slammed down; the heavy
sinks back on the rear leg and lunges its whole length; a string opens a guard
with a whip of the shaft up across it, and ends with the spear wheeled round
over the head into the longest lunge of all, sprung back out of behind the
point. Frames at 30 a second, metres; fists from the middle of the shoulders,
as the fighter sees them (`blocking.holding`).
"""
import math

from clips import blocking

WEAPON = ""
STANCE = dict(blocking.STANCE, chest=(-0.62, -0.06, 0.0), hips=(0.0, -0.10, 0.03),
		foot_L=(-0.05, 0.0, -0.28), foot_R=(0.10, 0.0, 0.27), foot_L_turn=(-0.12, 0.0, 0.0), foot_R_turn=(-0.95, 0.10, 0.0))
# Where the left hand is up the shaft: guiding, and met by the right one.
GUIDE, MET = 0.40, 0.115


def pose(at=None, blade=None, base=None, **changes) -> dict:
	return blocking.holding(STANCE, base or READY, at, blade, **changes)


def clip(name: str, frames: int, marks: tuple, poses: list, **more) -> dict:
	keys = ("windup_start", "lead", "hit", "follow_end", "ready")
	return blocking.clip("Verge_Spear_" + name, frames, dict(zip(keys, marks)) if isinstance(marks, tuple) else marks, poses,
			stance=STANCE, tip=1.35, hinged_legs=True, picks_feet_up=True, fist_past=0.085, **more)


# Zhongping, the middle spear: the back hand by the hip, the point at the
# foe's throat.
_AT, _WAY = (0.21, -0.32, -0.10), (-0.14, 0.17, -0.97)
READY = blocking.holding(STANCE, None, _AT, _WAY, slide=GUIDE,
		chest=(0.0, 0.0, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.0, 0.0), foot_L=(0.0, 0.0, 0.0), foot_R=(0.0, 0.0, 0.0))

# How each blow steps: the front foot in and the back one after it; the back
# one passed through to the front; the front one lifted and stamped; and the
# long lunge (gong bu), the back leg long behind it.
STEP_IN = dict(foot_L=(0.0, 0.0, -0.26), foot_R=(0.0, 0.0, 0.03), foot_R_turn=(0.20, 0.16, 0.0))
PASSING = dict(foot_R=(-0.03, 0.07, -0.34), foot_L=(0.0, 0.0, 0.18), foot_R_turn=(0.40, -0.10, 0.0), foot_L_turn=(0.12, 0.10, 0.0))
PASS = dict(foot_R=(0.02, 0.0, -0.74), foot_L=(-0.02, 0.0, 0.50), foot_R_turn=(0.85, -0.10, 0.0), foot_L_turn=(0.50, 0.42, 0.0))
LIFTED = dict(foot_L=(0.0, 0.09, 0.04), foot_R=(0.0, 0.0, 0.0), foot_L_turn=(0.0, -0.12, 0.0))
COMING = dict(foot_L=(0.0, 0.09, -0.16))
STAMP = dict(foot_L=(0.0, 0.0, -0.30), foot_R=(0.0, 0.0, -0.04))
SUNK = dict(foot_L=(0.0, 0.0, 0.03), foot_L_turn=(0.0, -0.10, 0.0))
LUNGE = dict(foot_L=(0.0, 0.0, -0.44), foot_R=(0.0, 0.0, 0.07), foot_R_turn=(0.45, 0.36, 0.0))
# Sprung back off the front foot, both feet off the ground, and landed low.
PUSHED = dict(foot_L=(0.0, 0.03, -0.26), foot_R=(0.0, 0.10, 0.02), foot_L_turn=(0.0, 0.34, 0.0), foot_R_turn=(0.20, 0.20, 0.0))
SPRUNG = dict(foot_L=(0.0, 0.17, 0.00), foot_R=(0.0, 0.13, 0.08), foot_L_turn=(0.0, 0.26, 0.0), foot_R_turn=(0.10, 0.24, 0.0))
LANDED = dict(foot_L=(0.0, 0.0, -0.04), foot_R=(0.0, 0.0, 0.10), foot_L_turn=(0.0, -0.08, 0.0))

# The middle thrust: the back hand drawn right back behind the hip like a
# bowstring, the front arm long down the shaft, the point rolled round to the
# right; then the back hand thrown out to meet the front one.
LIGHT_RIGHT = clip("Light_R", 32, (0, 7, 10, 15, 32), [
	(0, READY, "inout"),
	(2.2, pose((0.28, -0.29, 0.06), (0.06, 0.26, -0.96), slide=0.46, chest=(-0.20, 0.03, 0.0), pelvis=(-0.10, 0.0), hips=(0.01, -0.01, 0.05)), "in"),
	(4.8, pose((0.31, -0.21, 0.25), (-0.06, 0.16, -0.985), slide=0.55, chest=(-0.46, 0.06, 0.02), pelvis=(-0.22, 0.0), hips=(0.02, -0.04, 0.10), **SUNK), "out"),
	(7, pose((0.31, -0.19, 0.30), (-0.13, 0.05, -0.99), slide=0.58, chest=(-0.54, 0.07, 0.02), pelvis=(-0.26, 0.0), hips=(0.02, -0.05, 0.12), **SUNK), "inout"),
	(8.6, pose((0.20, -0.17, -0.10), (-0.11, 0.04, -0.99), slide=0.38, chest=(-0.08, -0.03, 0.0), pelvis=(0.08, 0.0), hips=(0.0, -0.06, -0.05)), "in"),
	(10, pose((0.04, -0.08, -0.44), (-0.04, 0.03, -1.0), slide=0.15, chest=(0.28, -0.09, 0.0), pelvis=(0.32, 0.0), hips=(-0.01, -0.08, -0.17), **STEP_IN), "linear"),
	(12, pose((0.0, -0.06, -0.49), (-0.01, 0.01, -1.0), slide=MET, chest=(0.34, -0.12, 0.0), pelvis=(0.44, 0.0), hips=(-0.02, -0.09, -0.20), **STEP_IN), "out"),
	(16, pose((0.01, -0.08, -0.47), (-0.02, 0.03, -1.0), slide=0.125, chest=(0.32, -0.11, 0.0), pelvis=(0.40, 0.0), hips=(-0.02, -0.09, -0.19), **STEP_IN), "inout"),
	(23, pose((0.18, -0.24, -0.14), (-0.10, 0.14, -0.98), slide=0.36, chest=(0.14, -0.03, 0.0), pelvis=(0.08, 0.0), hips=(0.0, -0.03, -0.07)), "inout"),
	(32, READY, "out"),
])

# The rising one: the back hand carried up behind the shoulder so the point
# hangs low on the left, then swung down round and through past the hip, and
# the point leaps up into the throat as the back foot passes to the front.
LIGHT_LEFT = clip("Light_L", 32, (0, 7, 10, 15, 32), [
	(0, READY, "inout"),
	(2.2, pose((0.27, -0.14, 0.0), (-0.28, -0.08, -0.955), slide=0.44, chest=(-0.14, 0.04, 0.02), pelvis=(-0.06, 0.0), hips=(0.0, -0.01, 0.04)), "in"),
	(4.8, pose((0.32, 0.05, 0.05), (-0.42, -0.42, -0.80), slide=0.45, chest=(-0.32, 0.02, 0.06), pelvis=(-0.16, 0.0), hips=(-0.01, -0.05, 0.07)), "out"),
	(7, pose((0.32, 0.10, 0.09), (-0.44, -0.50, -0.745), slide=0.45, chest=(-0.38, 0.00, 0.07), pelvis=(-0.20, 0.0), hips=(-0.01, -0.09, 0.08)), "inout"),
	(8.6, pose((0.27, -0.24, -0.04), (-0.28, -0.24, -0.93), slide=0.35, chest=(0.10, -0.08, 0.0), pelvis=(0.12, 0.0), hips=(0.0, -0.10, -0.07), **PASSING), "in"),
	(10, pose((0.07, -0.16, -0.43), (-0.06, 0.16, -0.985), slide=0.16, chest=(0.36, -0.05, 0.0), pelvis=(0.40, 0.0), hips=(0.01, -0.05, -0.24), **PASS), "linear"),
	(12, pose((0.02, 0.0, -0.49), (-0.01, 0.24, -0.97), slide=MET, chest=(0.46, -0.02, 0.0), pelvis=(0.50, 0.0), hips=(0.02, -0.05, -0.30), **PASS), "out"),
	(16, pose((0.02, -0.02, -0.47), (-0.02, 0.24, -0.97), slide=0.125, chest=(0.42, -0.02, 0.0), pelvis=(0.46, 0.0), hips=(0.02, -0.06, -0.29), **PASS), "inout"),
	(23, pose((0.17, -0.22, -0.18), (-0.12, 0.18, -0.976), slide=0.34, chest=(0.36, -0.02, 0.0), pelvis=(0.12, 0.0), hips=(0.01, -0.03, -0.09)), "inout"),
	(32, READY, "out"),
])

# The chop (pi): the whole spear heaved up over the head on lifted arms, the
# point behind, and the front foot with it; then slammed down the middle, the
# back hand hauled in to the belt as the front one drives over it on a stamp.
OVERHEAD = clip("Overhead", 34, (0, 8, 11, 15, 34), [
	(0, READY, "inout"),
	(2.5, pose((0.16, -0.06, -0.26), (-0.12, 0.72, -0.68), slide=0.30, chest=(0.04, 0.08, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.01, 0.02)), "in"),
	(5.4, pose((0.16, 0.20, -0.34), (-0.03, 0.94, 0.34), slide=0.26, chest=(0.0, 0.14, 0.02), pelvis=(-0.02, 0.0), hips=(0.0, 0.03, 0.02), **LIFTED), "out"),
	(8, pose((0.16, 0.26, -0.33), (-0.03, 0.76, 0.65), slide=0.25, chest=(-0.04, 0.18, 0.02), pelvis=(-0.04, 0.0), hips=(0.0, 0.03, 0.02), **LIFTED), "inout"),
	(9.6, pose((0.12, 0.10, -0.36), (-0.05, 0.96, -0.28), slide=0.28, chest=(0.08, 0.06, 0.0), pelvis=(0.04, 0.0), hips=(0.0, -0.02, -0.05), **COMING), "in"),
	(11, pose((0.12, -0.20, -0.22), (-0.08, 0.26, -0.96), slide=0.34, chest=(0.26, -0.16, 0.0), pelvis=(0.16, 0.0), hips=(0.0, -0.09, -0.18), **STAMP), "linear"),
	(13, pose((0.15, -0.31, -0.16), (-0.12, -0.10, -0.988), slide=0.36, chest=(0.32, -0.26, 0.0), pelvis=(0.20, 0.0), hips=(0.0, -0.14, -0.21), **STAMP), "linear"),
	(17, pose((0.16, -0.32, -0.14), (-0.13, -0.20, -0.97), slide=0.36, chest=(0.32, -0.28, 0.0), pelvis=(0.20, 0.0), hips=(0.0, -0.15, -0.21), **STAMP), "out"),
	(25, pose((0.19, -0.30, -0.12), (-0.13, 0.06, -0.99), slide=0.39, chest=(0.12, -0.08, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.06, -0.08)), "inout"),
	(34, READY, "out"),
], cut=(9, 14))

# The heavy: sunk right back over the rear leg, the back hand drawn as far
# behind as the arm goes while the point rolls round the foe's guard, and then
# the whole body straight in behind it.
_COIL = pose((0.31, -0.10, 0.36), (-0.11, 0.00, -0.99), slide=0.70, chest=(-0.68, 0.08, 0.04), pelvis=(-0.36, 0.0), hips=(0.03, -0.14, 0.18), **SUNK)
HEAVY = clip("Heavy", 40, (0, 13, 17, 23, 40), [
	(0, READY, "inout"),
	(4, pose((0.28, -0.28, 0.10), (0.05, 0.14, -0.99), slide=0.50, chest=(-0.26, 0.04, 0.0), pelvis=(-0.14, 0.0), hips=(0.01, -0.05, 0.08)), "in"),
	(7, pose((0.31, -0.18, 0.26), (-0.14, -0.04, -0.99), slide=0.62, chest=(-0.50, 0.06, 0.02), pelvis=(-0.26, 0.0), hips=(0.02, -0.10, 0.14), **SUNK), "linear"),
	(10, pose((0.31, -0.11, 0.34), (-0.20, 0.09, -0.975), slide=0.69, chest=(-0.64, 0.08, 0.04), pelvis=(-0.34, 0.0), hips=(0.03, -0.13, 0.17), **SUNK), "linear"),
	(13, _COIL, "out"),
	(15.2, pose((0.21, -0.12, -0.08), (-0.09, 0.02, -0.99), slide=0.38, chest=(-0.10, -0.04, 0.0), pelvis=(0.12, 0.0), hips=(0.01, -0.13, -0.04)), "in"),
	(17, pose((0.03, -0.07, -0.46), (-0.03, 0.03, -1.0), slide=0.14, chest=(0.30, -0.14, 0.0), pelvis=(0.48, 0.0), hips=(-0.01, -0.09, -0.27), **LUNGE), "linear"),
	(19.5, pose((0.0, -0.05, -0.50), (0.0, 0.01, -1.0), slide=0.105, chest=(0.36, -0.18, 0.0), pelvis=(0.60, 0.0), hips=(-0.02, -0.10, -0.32), **LUNGE), "out"),
	(25, pose((0.02, -0.09, -0.46), (-0.03, 0.04, -1.0), slide=0.13, chest=(0.32, -0.13, 0.0), pelvis=(0.48, 0.0), hips=(-0.02, -0.09, -0.27), **LUNGE), "inout"),
	(32, pose((0.18, -0.24, -0.15), (-0.10, 0.14, -0.98), slide=0.35, chest=(0.20, -0.04, 0.0), pelvis=(0.10, 0.0), hips=(0.0, -0.06, -0.10)), "inout"),
	(40, READY, "out"),
])

# The opener: the shaft swept back low on the right with the body wound over
# it, and whipped up across the foe's guard and away over the left shoulder,
# off both hands and the hips.
OPENER = clip("Opener", 38, (0, 9, 13, 18, 38), [
	(0, READY, "inout"),
	(4.5, pose((0.29, -0.28, 0.06), (0.34, -0.20, -0.92), slide=0.42, chest=(-0.34, -0.04, 0.0), pelvis=(-0.16, 0.0), hips=(0.01, -0.06, 0.06)), "inout"),
	(9, pose((0.32, -0.24, 0.16), (0.68, -0.42, -0.60), slide=0.42, chest=(-0.64, -0.08, 0.02), pelvis=(-0.34, 0.0), hips=(0.03, -0.13, 0.12), **SUNK), "out"),
	(11.3, pose((0.24, -0.26, -0.14), (0.36, -0.24, -0.90), slide=0.34, chest=(-0.02, -0.06, 0.0), pelvis=(0.04, 0.0), hips=(0.01, -0.10, -0.04)), "in"),
	(13, pose((0.14, -0.18, -0.40), (-0.10, 0.18, -0.98), slide=0.24, chest=(0.50, -0.05, 0.0), pelvis=(0.34, 0.0), hips=(0.0, -0.07, -0.17), **STEP_IN), "linear"),
	(15, pose((0.05, -0.08, -0.40), (-0.54, 0.52, -0.66), slide=0.22, chest=(0.78, 0.02, -0.03), pelvis=(0.48, 0.0), hips=(-0.02, -0.05, -0.19), **STEP_IN), "linear"),
	(19.5, pose((-0.02, 0.02, -0.34), (-0.72, 0.64, -0.26), slide=0.22, chest=(1.00, 0.08, -0.05), pelvis=(0.56, 0.0), hips=(-0.03, -0.04, -0.19), **STEP_IN), "out"),
	(28, pose((0.16, -0.24, -0.20), (-0.28, 0.40, -0.87), slide=0.35, chest=(0.30, 0.0, 0.0), pelvis=(0.14, 0.0), hips=(0.0, -0.03, -0.08)), "inout"),
	(38, READY, "out"),
], cut=(10, 17))

# The finish: the spear wheeled right round over the head on lifted arms, the
# point up on the left, behind, and down outside the right, drawn right back
# and sunk on the back leg as it comes level, and driven out in the longest
# lunge of all; then the shaft torn back through the front hand as the body
# springs out behind the point.
FINISH = clip("Finish", 58, {"windup_start": 0, "lead": 14, "hit": 18, "follow_end": 25, "ready": 58, "hop": 21, "land": 28}, [
	(0, READY, "inout"),
	(2.5, pose((0.08, 0.06, -0.36), (-0.46, 0.62, -0.64), slide=0.20, chest=(0.24, 0.06, 0.0), pelvis=(0.08, 0.0), hips=(-0.01, 0.01, 0.0)), "in"),
	(5, pose((0.02, 0.34, -0.26), (-0.50, 0.70, 0.50), slide=0.13, chest=(0.04, 0.16, 0.0), pelvis=(0.0, 0.0), hips=(0.0, 0.02, 0.03), **LIFTED), "linear"),
	(7.5, pose((0.18, 0.30, -0.16), (0.44, 0.56, 0.70), slide=0.14, chest=(-0.36, 0.12, 0.02), pelvis=(-0.18, 0.0), hips=(0.02, -0.02, 0.08), **LIFTED), "linear"),
	(9.8, pose((0.42, 0.02, -0.17), (0.90, 0.20, -0.16), slide=0.22, chest=(-0.54, 0.06, 0.03), pelvis=(-0.30, 0.0), hips=(0.03, -0.09, 0.13), **SUNK), "linear"),
	# (Down past the outside of the shoulder, never through it: a hand
	# drawn straight back there folds the whole arm up and flings the elbow.)
	(12, pose((0.42, -0.21, 0.04), (0.38, 0.06, -0.92), slide=0.44, chest=(-0.66, 0.06, 0.04), pelvis=(-0.36, 0.0), hips=(0.03, -0.15, 0.17), **SUNK), "linear"),
	(14, pose((0.32, -0.19, 0.31), (-0.06, 0.04, -1.0), slide=0.66, chest=(-0.70, 0.06, 0.04), pelvis=(-0.38, 0.0), hips=(0.03, -0.18, 0.18), **SUNK), "out"),
	(16.3, pose((0.21, -0.12, -0.10), (-0.08, 0.04, -0.99), slide=0.36, chest=(-0.10, -0.05, 0.0), pelvis=(0.14, 0.0), hips=(0.01, -0.18, -0.06)), "in"),
	(18, pose((0.03, -0.06, -0.46), (-0.03, 0.05, -1.0), slide=0.14, chest=(0.30, -0.15, 0.0), pelvis=(0.52, 0.0), hips=(-0.01, -0.12, -0.30), **LUNGE), "linear"),
	(19.6, pose((0.0, -0.03, -0.50), (0.0, 0.03, -1.0), slide=0.105, chest=(0.38, -0.18, 0.0), pelvis=(0.64, 0.0), hips=(-0.02, -0.11, -0.33), **LUNGE), "out"),
	(21.4, pose((0.01, -0.03, -0.49), (-0.01, 0.03, -1.0), slide=0.11, chest=(0.30, -0.12, 0.0), pelvis=(0.46, 0.0), hips=(-0.01, -0.02, -0.16), **PUSHED), "in"),
	(24.4, pose((0.24, -0.13, -0.12), (-0.09, 0.05, -0.99), slide=0.36, chest=(-0.06, 0.00, 0.0), pelvis=(0.02, 0.0), hips=(0.01, 0.06, 0.02), **SPRUNG), "linear"),
	(28, pose((0.31, -0.12, 0.24), (-0.13, 0.03, -0.99), slide=0.62, chest=(-0.44, 0.00, 0.02), pelvis=(-0.22, 0.0), hips=(0.02, -0.12, 0.10), **LANDED), "out"),
	(31, pose((0.31, -0.13, 0.25), (-0.14, 0.00, -0.99), slide=0.62, chest=(-0.47, 0.02, 0.02), pelvis=(-0.24, 0.0), hips=(0.03, -0.16, 0.13), **LANDED), "inout"),
	(36, pose((0.31, -0.13, 0.24), (-0.14, 0.01, -0.99), slide=0.62, chest=(-0.45, 0.04, 0.02), pelvis=(-0.23, 0.0), hips=(0.03, -0.11, 0.13), **SUNK), "inout"),
	(46, pose((0.26, -0.26, 0.04), (-0.14, 0.10, -0.985), slide=0.46, chest=(-0.14, 0.02, 0.0), pelvis=(-0.08, 0.0), hips=(0.01, -0.05, 0.05)), "inout"),
	(58, READY, "inout"),
])

READY_FRAMES = 60


def _breathe(frame: float) -> dict:
	"""The breath in the shoulders, the point drawing a small slow ring."""
	t = math.tau * frame / READY_FRAMES
	breath, sway, round_ = 0.5 - 0.5 * math.cos(2.0 * t), math.sin(t), math.cos(t) - 1.0
	x, y, z = _AT
	bx, by, bz = _WAY
	return pose((x + 0.003 * sway, y + 0.010 * breath, z), (bx + 0.018 * sway, by + 0.018 * round_, bz), slide=GUIDE,
			chest=(0.015 * sway, 0.014 * breath, 0.0), hips=(0.0, -0.006 * breath, -0.012 * sway), foot_R_turn=(0.0, 0.03 * sway))


STAND = clip("Ready", READY_FRAMES, {"loop": READY_FRAMES}, [(f, _breathe(f), "linear") for f in range(0, READY_FRAMES + 1, 3)])


def _guard(name: str, held: dict) -> dict:
	return clip(name, 12, {"up": 4}, [(0, READY, "inout"), (4, held, "out2"), (12, held, "inout")])


# The held guards: the shaft stood up between the hands on the side a blow
# comes to, or laid across over the brow; backing off, low and long behind the
# point; going in, slanted across the body like a shield.
_SET_R = pose((0.27, -0.24, -0.26), (0.08, 0.92, -0.38), slide=0.36, chest=(-0.16, 0.0, 0.0), pelvis=(-0.06, 0.0), hips=(0.01, -0.03, 0.03))
_SET_L = pose((0.00, -0.24, -0.33), (-0.28, 0.88, -0.38), slide=0.36, chest=(0.50, 0.0, 0.0), pelvis=(0.14, 0.0), hips=(-0.01, -0.03, 0.03))
_SET_UP = pose((0.27, 0.15, -0.24), (-0.92, 0.12, -0.37), slide=0.44, chest=(0.36, 0.04, 0.0), pelvis=(0.10, 0.0), hips=(0.0, -0.05, 0.04))
_SET_BACK = pose((0.25, -0.18, -0.02), (-0.14, -0.10, -0.985), slide=0.44, chest=(-0.08, 0.04, 0.0), hips=(0.01, -0.05, 0.06))
_SET_IN = pose((0.24, -0.25, -0.28), (-0.52, 0.76, -0.38), slide=0.38, chest=(0.22, -0.02, 0.0), pelvis=(0.06, 0.0), hips=(0.0, -0.05, -0.03))
GUARD_R = _guard("Guard_R", _SET_R)
GUARD_L = _guard("Guard_L", _SET_L)
GUARD_UP = _guard("Guard_Up", _SET_UP)
GUARD_BACK = _guard("Guard_Back", _SET_BACK)
GUARD_IN = _guard("Guard_In", _SET_IN)


def _caught(name: str, held: dict, given: dict) -> dict:
	"""A blow stopped on a held guard: driven in on it, the knees taking the
	weight, then pressed back out."""
	return clip(name, 11, {"beat": 2, "ready": 11}, [(0, held, "inout"), (2, given, "out2"), (4, given, "inout"), (11, held, "inout")])


BLOCK_R = _caught("Block_R", _SET_R, pose((0.23, -0.23, -0.21), (0.02, 0.95, -0.24), base=_SET_R, slide=0.36, chest=(-0.26, 0.05, 0.02), hips=(0.0, -0.07, 0.07)))
BLOCK_L = _caught("Block_L", _SET_L, pose((0.03, -0.23, -0.28), (-0.20, 0.93, -0.24), base=_SET_L, slide=0.36, chest=(0.60, 0.05, -0.02), hips=(0.0, -0.07, 0.07)))
BLOCK_UP = _caught("Block_Up", _SET_UP, pose((0.27, 0.09, -0.21), (-0.94, 0.08, -0.32), base=_SET_UP, slide=0.44, chest=(0.32, 0.08, 0.0), hips=(0.0, -0.10, 0.06)))


def _turned(name: str, held: dict, beat: dict, drawn: dict, by=None) -> dict:
	"""A blow turned aside: beaten out past the shoulder, and the point
	brought round (`by` the way) onto the foe for the thrust that answers."""
	return clip(name, 18, {"beat": 2, "ready": 18},
			[(0, held, "inout"), (2, beat, "out2")] + ([(5, by, "linear")] if by else []) + [(8, drawn, "out"), (11, drawn, "inout"), (18, held, "inout")])


_ANSWER = pose((0.27, -0.24, 0.08), (-0.10, 0.06, -0.99), slide=0.47, chest=(-0.24, 0.02, 0.0), pelvis=(-0.10, 0.0), hips=(0.02, -0.06, 0.08))
PARRY_R = _turned("Parry_R", _SET_R,
		pose((0.28, -0.22, -0.32), (0.42, 0.78, -0.46), slide=0.36, chest=(-0.30, -0.02, 0.0), pelvis=(-0.10, 0.0), hips=(0.02, -0.03, -0.03)), _ANSWER,
		pose((0.28, -0.24, -0.10), (0.26, 0.26, -0.93), slide=0.43, chest=(-0.28, 0.0, 0.0), pelvis=(-0.10, 0.0), hips=(0.02, -0.04, 0.03)))
PARRY_L = _turned("Parry_L", _SET_L,
		pose((0.01, -0.22, -0.38), (-0.52, 0.72, -0.46), slide=0.36, chest=(0.62, -0.02, 0.0), pelvis=(0.16, 0.0), hips=(-0.02, -0.03, -0.03)), _ANSWER,
		pose((0.16, -0.25, -0.12), (-0.40, 0.22, -0.89), slide=0.43, chest=(0.16, 0.0, 0.0), pelvis=(0.02, 0.0), hips=(0.0, -0.04, 0.03)))
PARRY_UP = _turned("Parry_Up", _SET_UP,
		pose((0.27, 0.20, -0.27), (-0.88, 0.24, -0.41), slide=0.44, chest=(0.40, 0.07, 0.0), hips=(0.0, -0.02, 0.0)),
		pose((0.25, 0.14, 0.04), (-0.14, -0.06, -0.99), slide=0.46, chest=(-0.14, 0.08, 0.0), pelvis=(-0.06, 0.0), hips=(0.01, -0.02, 0.07)),
		pose((0.27, 0.18, -0.12), (-0.56, 0.10, -0.82), slide=0.45, chest=(0.12, 0.08, 0.0), hips=(0.0, -0.01, 0.03)))

CLIPS = [LIGHT_RIGHT, LIGHT_LEFT, OVERHEAD, HEAVY, OPENER, FINISH, STAND, GUARD_R, GUARD_L, GUARD_UP, GUARD_BACK, GUARD_IN,
		BLOCK_R, BLOCK_L, BLOCK_UP, PARRY_R, PARRY_L, PARRY_UP]
