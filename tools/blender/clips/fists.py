"""The bare hands' clips (the "box" technique), blocked from whole-body key
poses for `keyer.py`.

Every blow is a few poses of the entire body, the way an animator blocks one:
the load, the hit, the pull back. A pose says where both fists, both elbows,
the hips, the chest and both feet are at once (`pose`), so nothing is left to
drift: the fist that is not punching is always home by the chin, and the
chest never turns further than a fighter's does. Same frame as the sword's
(`clips/sword.py`): 30 frames a second, x right, y up, z back, metres.

What the poses are built on (the research behind them is in the PR that made
them; numbers from boxing studies):

- **Each blow unwinds the last.** The jab turns the chest right behind the
  lead shoulder, the cross turns it left, the hook right again, so a string
  is one body rocking to and fro and the end of each blow is the load of the
  next. No blow needs a windup of its own, which is what lets a string
  answer a tap at once.
- **The ground comes first.** The back heel lifts and the hips go before the
  chest, the chest before the fist (`keyer.TRUNK` leads the hips by two
  frames; the fists' keys ease in late, "in2").
- **Fast out, a breath at the end, back at once.** Three frames to the
  target, one at full reach so the eye reads it, then the fist is already on
  its way home. Nothing is ever held still: a pose that stops dead between
  blows reads as a slide show.

Where the feet are is the stance's plus a pivot; the steps under a blow are
the game's (`MeleeClips`, "Steps"), which knows how far the body really goes.
Marks as the sword's: windup start, lead (the punch leaves), hit, end of the
follow-through, back at ready.
"""
import math

WEAPON = ""

# The stance (orthodox): the lead (left) foot ahead, the back one out to its
# side on the ball of its foot, knees bent, the chest a quarter side-on.
FOOT_L = (-0.10, 0.0, -0.20)
FOOT_R = (0.12, 0.0, 0.20)
FOOT_L_TURN = (-0.15, 0.0, 0.0)
FOOT_R_TURN = (-0.55, 0.30, 0.0)
# Which way each knee points, radians to the left of straight ahead.
KNEE_L = -0.35
KNEE_R = -0.21
HIPS = (0.0, -0.085, 0.01)
CHEST = (-0.20, -0.17, 0.0)
# The hips' own share of a turn of the chest (`keyer.TRUNK`).
HIPS_OF_CHEST = 0.25

# A fist's way round: (thumb, knuckles).
UPRIGHT_R = ((-0.30, 0.35, 0.88), (0.0, 0.88, -0.47))
UPRIGHT_L = ((0.30, 0.35, 0.88), (0.0, 0.88, -0.47))
# Palm down, the knuckles flat on the line of a straight punch.
STRAIGHT_R = ((-1.0, 0.0, 0.0), (0.0, 0.0, -1.0))
STRAIGHT_L = ((1.0, 0.0, 0.0), (0.0, 0.0, -1.0))
# Palm down, the knuckles leading across.
ROUND_R = ((0.0, 0.25, 0.97), (-1.0, 0.0, 0.0))
ROUND_L = ((0.0, 0.25, 0.97), (1.0, 0.0, 0.0))

READY = {
	"hand": ((0.15, 1.41, -0.27),) + UPRIGHT_R,
	"off": ((-0.11, 1.445, -0.285),) + UPRIGHT_L,
	"elbow": (0.54, 0.87, -0.12),
	"off_elbow": (-0.32, 0.915, -0.18),
	# Both shoulders rolled forward: with the back one hanging where the chest
	# has it, its elbow could only clear the ribs winged out level with it.
	"shoulder": (0.30, 0.06),
	"off_shoulder": (0.12, 0.06),
	"chest": (0.0, 0.0, 0.0),
	"pelvis": (0.0, 0.0),
	"hips": (0.0, 0.0, 0.0),
	"foot_L": (0.0, 0.0, 0.0),
	"foot_R": (0.0, 0.0, 0.0),
	"foot_L_turn": (0.0, 0.0),
	"foot_R_turn": (0.0, 0.0),
	# The shares of the head's way, along the ground and up or down, a fist
	# goes with it ("by_head", `keyer.py`): one at rest all of it, one sent
	# somewhere none.
	"hand_by_head": (1.0, 1.0),
	"off_by_head": (1.0, 1.0),
}
# The fist that is not punching, tight to the chin wherever the blow takes
# the head, its shoulder rolled well forward: as the chest turns that
# shoulder away, the arm would else be stretched after the fist and the elbow
# come up level with it.
COVER_R = {"hand": ((0.15, 1.425, -0.185),) + UPRIGHT_R, "shoulder": (0.48, 0.10), "hand_by_head": (0.8, 1.0)}
COVER_L = {"off": ((-0.11, 1.43, -0.18),) + UPRIGHT_L, "off_shoulder": (0.42, 0.10), "off_by_head": (0.8, 1.0)}
# Behind a hook, which throws the head furthest from the other shoulder:
# half the way with it, or that arm is stretched straight after it.
COVER_R_HOOK = dict(COVER_R, hand_by_head=(0.45, 1.0))
COVER_L_HOOK = dict(COVER_L, off_by_head=(0.45, 1.0))
_STANCE = {"chest": CHEST, "hips": HIPS, "foot_L": FOOT_L, "foot_R": FOOT_R, "foot_L_turn": FOOT_L_TURN,
		"foot_R_turn": FOOT_R_TURN}


def pose(base: dict = READY, **changes) -> dict:
	"""A whole-body pose: `base` with `changes`. Fists and elbows are where
	they are; the chest, pelvis, hips and feet are changes to the stance."""
	sent = {fist + "_by_head": (0.0, 0.0) for fist in ("hand", "off") if fist in changes}
	return dict(base, **dict(sent, **changes))


def clip(name: str, frames: int, marks: dict, poses: list, **more) -> dict:
	"""A clip through `poses`: (frame, pose, ease into it, ease of the fists
	into it when it is another)."""
	keys = {}
	by_head = {}
	for entry in poses:
		frame, at, ease = entry[:3]
		fists = entry[3] if len(entry) > 3 else ease
		for channel, value in at.items():
			if channel.endswith("_by_head"):
				by_head.setdefault(channel.split("_")[0], []).append((frame, value + (0.0,), fists))
				continue
			if channel in ("hand", "off"):
				keys.setdefault(channel, []).append((frame,) + tuple(value) + (fists,))
				continue
			value = tuple(value) + (0.0,) * (3 - len(value))
			value = tuple(a + b for a, b in zip(value, _STANCE.get(channel, (0.0, 0.0, 0.0))))
			key = "turn" if channel == "chest" else channel
			keys.setdefault(key, []).append((frame, value, fists if "elbow" in channel else ease))
		# The knees go with the hips over them, and a little with a foot that
		# pivots: each further the way its thigh has less room to be wrung (the
		# game throws a knee round its leg where that runs out, `JointLimits`).
		hips = at["pelvis"][0] + at["chest"][0] * HIPS_OF_CHEST
		for side, home, with_hips in (("L", KNEE_L, 0.65 if hips > 0.0 else 0.45), ("R", KNEE_R, 0.25 if hips > 0.0 else 0.55)):
			way = home + with_hips * hips + 0.1 * at["foot_%s_turn" % side][0]
			keys.setdefault("knee_%s_way" % side, []).append((frame, (way, 0.0, 0.0), ease))
	spec = {"name": name, "frames": frames, "marks": marks, "keys": keys, "arm_reach": 0.985, "soft_reach": 0.93,
			"keyed_elbows": True, "fist_tight": 1.7, "loose_fist": 1.0, "knees_follow": True, "knee_out": 0.12, "tuck": 0.2,
			"feet_flat": True, "by_head": by_head, "soft_wrist": 8.0, "wrist_most": 20.0, "fit_body": True}
	spec.update(more)
	return spec


# The jab: the lead fist straight out from where it hangs, the lead shoulder
# rolled up over the chin behind it. No draw back at all: it is 11 cm on its
# way by the time the windup is over, so the hand answers the button.
_JAB_HIT = pose(off=((0.0, 1.49, -0.80),) + STRAIGHT_L, off_elbow=(-0.36, 1.10, -0.45), off_shoulder=(0.45, 0.22), **COVER_R,
		chest=(-0.28, -0.04, -0.04), pelvis=(-0.10, 0.0), hips=(0.0, -0.01, -0.06), foot_R_turn=(0.0, 0.25))
JAB = clip("Verge_Fists_Jab", 16, {"windup_start": 0, "lead": 1, "hit": 4, "follow_end": 9, "ready": 16}, [
	(0, READY, "inout"),
	(1, pose(off=((-0.10, 1.455, -0.40),) + UPRIGHT_L, off_elbow=(-0.33, 0.95, -0.24), off_shoulder=(0.20, 0.10),
			hips=(0.0, -0.015, -0.02), chest=(-0.03, -0.01, 0.0), foot_R_turn=(0.0, 0.05)), "linear"),
	(4, _JAB_HIT, "out", "in"),
	(5, pose(_JAB_HIT, off=((0.005, 1.49, -0.82),) + STRAIGHT_L), "out"),
	(9, pose(off=((-0.08, 1.46, -0.46),) + UPRIGHT_L, **COVER_R, chest=(-0.10, -0.03, 0.0), off_shoulder=(0.18, 0.10),
			hips=(0.0, -0.005, -0.04), foot_R_turn=(0.0, 0.1)), "inout"),
	(16, READY, "out"),
])

# The cross: the back fist straight down the middle, the back heel out and
# the hip thrown through behind it, the weight over the lead knee.
_CROSS_HIT = pose(hand=((-0.03, 1.49, -0.89),) + STRAIGHT_R, elbow=(0.40, 1.12, -0.45), shoulder=(0.42, 0.18), **COVER_L,
		off_elbow=(-0.30, 0.985, -0.18), chest=(1.02, -0.09, 0.05), pelvis=(0.45, 0.0), hips=(-0.03, -0.03, -0.09),
		foot_R_turn=(0.75, 0.45))
CROSS = clip("Verge_Fists_Cross", 18, {"windup_start": 0, "lead": 1, "hit": 4, "follow_end": 9, "ready": 18}, [
	(0, READY, "inout"),
	(1, pose(hand=((0.14, 1.45, -0.30),) + UPRIGHT_R, elbow=(0.52, 0.92, -0.06), off=((-0.10, 1.45, -0.28),) + UPRIGHT_L,
			chest=(0.12, -0.02, 0.0), pelvis=(0.05, 0.0), hips=(0.0, -0.02, -0.01), foot_R_turn=(0.18, 0.12)), "linear"),
	(4, _CROSS_HIT, "linear", "in"),
	(5, pose(_CROSS_HIT, hand=((-0.035, 1.49, -0.91),) + STRAIGHT_R, chest=(1.06, -0.09, 0.05)), "out"),
	(9, pose(hand=((0.06, 1.45, -0.44),) + UPRIGHT_R, **COVER_L, chest=(0.62, -0.08, 0.02), pelvis=(0.20, 0.0), shoulder=(0.34, 0.08),
			hips=(-0.02, -0.02, -0.06), foot_R_turn=(0.5, 0.28)), "inout"),
	(18, READY, "out"),
])

# The hook: the lead elbow comes up level with the fist and stays bent at a
# right angle, and the whole body turns the arm across from where the cross
# left it, the lead foot pivoting with it.
_HOOK_HIT = pose(off=((0.09, 1.475, -0.385),) + ROUND_L, off_elbow=(-0.62, 1.42, -0.52), off_shoulder=(0.30, 0.20), **COVER_R_HOOK,
		chest=(-0.36, -0.05, -0.06), pelvis=(-0.32, 0.0), hips=(0.02, -0.02, -0.05), foot_L_turn=(-0.70, 0.35),
		foot_R_turn=(-0.1, 0.0))
HOOK = clip("Verge_Fists_Hook", 20, {"windup_start": 0, "lead": 2, "hit": 5, "follow_end": 11, "ready": 20}, [
	(0, READY, "inout"),
	(2, pose(off=((-0.27, 1.40, -0.20), (0.18, 0.32, 0.93), (0.45, 0.75, -0.48)), off_elbow=(-0.80, 1.20, 0.05), **COVER_R,
			chest=(0.32, -0.03, 0.08), pelvis=(0.12, 0.0), hips=(-0.05, -0.045, -0.02)), "out"),
	(3.6, pose(off=((-0.25, 1.455, -0.275),) + ROUND_L, off_elbow=(-0.80, 1.40, -0.20), **COVER_R, chest=(0.10, -0.05, 0.02),
			pelvis=(-0.10, 0.0), hips=(-0.02, -0.03, -0.04), foot_L_turn=(-0.35, 0.2)), "in"),
	(5, _HOOK_HIT, "linear"),
	(7.5, pose(_HOOK_HIT, off=((0.21, 1.45, -0.315),) + ROUND_L, off_elbow=(-0.45, 1.38, -0.75), chest=(-0.52, -0.05, -0.06)), "out"),
	(11, pose(off=((0.0, 1.415, -0.30),) + UPRIGHT_L, off_elbow=(-0.40, 1.115, -0.35), **COVER_R, chest=(-0.32, -0.04, -0.02),
			pelvis=(-0.18, 0.0), hips=(0.01, -0.02, -0.03), foot_L_turn=(-0.4, 0.15)), "inout"),
	(20, READY, "out"),
])

# The heavy, a haymaker: the weight sat back over the back leg, the fist out
# behind the shoulder, then the whole body thrown over the lead knee.
_HAY_LOAD = pose(hand=((0.39, 1.45, 0.17),) + UPRIGHT_R, elbow=(0.70, 1.02, 0.50), shoulder=(-0.30, 0.0),
		off=((-0.115, 1.44, -0.26),) + UPRIGHT_L, chest=(-0.48, 0.06, 0.05), pelvis=(-0.15, 0.0), hips=(0.05, -0.07, 0.08),
		foot_R_turn=(-0.1, -0.3))
_HAY_HIT = pose(hand=((-0.05, 1.475, -0.69),) + ROUND_R, elbow=(0.65, 1.42, -0.62), shoulder=(0.42, 0.18), **COVER_L_HOOK,
		chest=(1.10, -0.18, 0.04), pelvis=(0.48, 0.0), hips=(-0.04, -0.07, -0.14), foot_R_turn=(0.85, 0.5))
HAYMAKER = clip("Verge_Fists_Haymaker", 34, {"windup_start": 0, "lead": 11, "hit": 15, "follow_end": 21, "ready": 34}, [
	(0, READY, "inout"),
	(8, pose(_HAY_LOAD, chest=(-0.40, 0.05, 0.05)), "inout"),
	(11, _HAY_LOAD, "out"),
	(13.2, pose(_HAY_LOAD, hand=((0.38, 1.455, -0.29),) + ROUND_R, elbow=(0.90, 1.32, 0.0), shoulder=(0.05, 0.10), chest=(0.42, -0.06, 0.05),
			pelvis=(0.25, 0.0), hips=(0.0, -0.08, -0.04), foot_R_turn=(0.5, 0.2)), "in"),
	(15, _HAY_HIT, "out"),
	(18, pose(_HAY_HIT, hand=((-0.30, 1.225, -0.62),) + ROUND_R, elbow=(0.40, 1.265, -0.70), chest=(1.38, -0.24, 0.0),
			hips=(-0.05, -0.08, -0.15)), "out"),
	(21, pose(_HAY_HIT, hand=((-0.24, 1.165, -0.48),) + UPRIGHT_R, elbow=(0.34, 1.015, -0.50), shoulder=(0.34, 0.06),
			chest=(1.25, -0.22, 0.0), hips=(-0.05, -0.08, -0.13)), "inout"),
	(27, pose(hand=((0.03, 1.365, -0.24),) + UPRIGHT_R, **COVER_L, chest=(0.50, -0.08, 0.0), pelvis=(0.12, 0.0), hips=(-0.02, -0.03, -0.05),
			foot_R_turn=(0.4, 0.25)), "inout"),
	(34, READY, "out"),
])

# A string's opener, straight off the jab: the back hand's hook, flat and
# short, that knocks a guard across.
_OPEN_HIT = pose(hand=((-0.04, 1.485, -0.555),) + ROUND_R, elbow=(0.60, 1.40, -0.60), shoulder=(0.35, 0.15), **COVER_L_HOOK,
		chest=(0.95, -0.10, 0.05), pelvis=(0.42, 0.0), hips=(-0.03, -0.04, -0.09), foot_R_turn=(0.75, 0.45))
OPENER = clip("Verge_Fists_Opener", 26, {"windup_start": 0, "lead": 6, "hit": 10, "follow_end": 16, "ready": 26}, [
	(0, READY, "inout"),
	(6, pose(hand=((0.40, 1.42, 0.05),) + UPRIGHT_R, elbow=(0.80, 1.08, 0.35), shoulder=(-0.2, 0.0), off=((-0.11, 1.44, -0.27),) + UPRIGHT_L,
			chest=(-0.36, 0.02, 0.06), pelvis=(-0.10, 0.0), hips=(0.04, -0.045, 0.05)), "inout"),
	(8.4, pose(hand=((0.35, 1.455, -0.235),) + ROUND_R, elbow=(0.90, 1.35, -0.05), shoulder=(0.10, 0.08), **COVER_L, chest=(0.36, -0.04, 0.05),
			pelvis=(0.18, 0.0), hips=(0.0, -0.04, -0.03), foot_R_turn=(0.45, 0.25)), "in"),
	(10, _OPEN_HIT, "out"),
	(12.5, pose(_OPEN_HIT, hand=((-0.21, 1.435, -0.485),) + ROUND_R, elbow=(0.40, 1.33, -0.75), chest=(1.20, -0.12, 0.03)), "out"),
	(16, pose(_OPEN_HIT, hand=((-0.10, 1.365, -0.32),) + UPRIGHT_R, elbow=(0.36, 1.045, -0.40), shoulder=(0.34, 0.08), chest=(0.95, -0.10, 0.0)),
			"inout"),
	(26, READY, "out"),
])

# A string's finish, straight off the cross: down under the guard and the
# lead fist dug up into the ribs, which takes the breath
# (`MeleeWeapon.finish` "wind"). It rises through the hit: that low it is
# under a first person view, and comes up into it as it lands.
_BODY_LOAD = pose(off=((-0.28, 1.055, -0.01),) + ((0.45, 0.50, 0.74), (0.0, 0.83, -0.56)), off_elbow=(-0.45, 0.88, 0.42),
		off_shoulder=(-0.15, -0.1), **dict(COVER_R, hand=((0.15, 1.425, -0.285),) + UPRIGHT_R), chest=(0.72, -0.22, 0.16), pelvis=(0.15, 0.0), hips=(-0.08, -0.17, -0.02),
		foot_L_turn=(0.15, 0.0), foot_R_turn=(0.2, 0.25))
_BODY_HIT = pose(off=((-0.01, 1.14, -0.535),) + ((-0.35, 0.90, 0.25), (0.15, 0.20, -0.97)), off_elbow=(-0.42, 0.77, -0.20),
		off_shoulder=(0.35, 0.0), **dict(COVER_R_HOOK, hand=((0.15, 1.385, -0.22),) + UPRIGHT_R), chest=(-0.36, -0.12, -0.08), pelvis=(-0.32, 0.0), hips=(0.0, -0.09, -0.10),
		foot_L_turn=(-0.55, 0.35), foot_R_turn=(0.0, 0.25))
BODY = clip("Verge_Fists_Body", 30, {"windup_start": 0, "lead": 8, "hit": 12, "follow_end": 18, "ready": 30}, [
	(0, READY, "inout"),
	(6, pose(_BODY_LOAD, chest=(0.62, -0.20, 0.14)), "inout"),
	(8, _BODY_LOAD, "out"),
	(12, _BODY_HIT, "in", "in2"),
	(15, pose(_BODY_HIT, off=((0.03, 1.36, -0.56),) + ((-0.35, 0.60, 0.72), (0.10, 0.80, -0.60)), off_elbow=(-0.34, 0.90, -0.42),
			chest=(-0.54, -0.02, -0.08), hips=(0.0, -0.035, -0.10)), "out"),
	(19, pose(off=((-0.02, 1.36, -0.40),) + UPRIGHT_L, off_elbow=(-0.34, 0.93, -0.28), **COVER_R, chest=(-0.36, -0.05, -0.04),
			pelvis=(-0.18, 0.0), hips=(0.0, -0.025, -0.06), foot_L_turn=(-0.35, 0.2)), "inout"),
	(30, READY, "out"),
])

# Between blows: up on the feet, the weight never quite still.
READY_FRAMES = 40


def _bob(frame: float) -> dict:
	t = math.tau * frame / READY_FRAMES
	down = 0.5 - 0.5 * math.cos(2.0 * t)
	late = 0.5 - 0.5 * math.cos(2.0 * t - 0.7) - (0.5 - 0.5 * math.cos(0.7))
	sway = math.sin(t)
	(rx, ry, rz), (lx, ly, lz) = READY["hand"][0], READY["off"][0]
	return pose(hips=(0.006 * sway, -0.012 * down, -0.012 * sway), chest=(0.03 * sway, -0.012 * down, 0.0),
			hand=((rx, ry - 0.012 * late, rz - 0.010 * sway),) + UPRIGHT_R,
			off=((lx, ly - 0.014 * late, lz - 0.016 * sway),) + UPRIGHT_L, foot_R_turn=(0.0, 0.05 * sway))


STANCE = clip("Verge_Fists_Ready", READY_FRAMES, {"loop": READY_FRAMES},
		[(f, _bob(f), "linear") for f in range(0, READY_FRAMES + 1, 2)])

# The guard: a shell. Both forearms up tight in front of the face, the chin
# down behind them, the knees bent deeper: told from the ready stance at a
# glance, from any side.
_SHELL = pose(hand=((0.10, 1.495, -0.27),) + ((-0.45, 0.25, 0.86), (0.0, 0.97, -0.25)),
		off=((-0.10, 1.495, -0.29),) + ((0.45, 0.25, 0.86), (0.0, 0.97, -0.25)), elbow=(0.17, 0.865, -0.22), off_elbow=(-0.17, 0.865, -0.26),
		shoulder=(0.34, 0.15), off_shoulder=(0.28, 0.15), chest=(0.20, -0.16, 0.0), hips=(0.0, -0.085, 0.03))
GUARD = clip("Verge_Fists_Guard", 12, {"up": 4}, [
	(0, READY, "inout"),
	(4, _SHELL, "out2"),
	(12, _SHELL, "inout"),
])

# The parry: out of the shell, the lead forearm knocks the blow across and
# the body turns with it, loaded for the answer.
PARRY = clip("Verge_Fists_Parry", 14, {"beat": 2, "ready": 14}, [
	(0, _SHELL, "inout"),
	(2, pose(_SHELL, off=((0.10, 1.485, -0.50),) + ((0.50, 0.30, 0.80), (0.35, 0.88, -0.32)), off_elbow=(-0.28, 1.015, -0.60),
			hand=((0.17, 1.415, -0.16),) + UPRIGHT_R, elbow=(0.36, 0.965, 0.05), chest=(-0.24, -0.08, 0.0), pelvis=(-0.10, 0.0),
			hips=(0.02, -0.05, 0.03)), "out2"),
	(5, pose(_SHELL, off=((0.08, 1.445, -0.50),) + ((0.50, 0.30, 0.80), (0.35, 0.88, -0.32)), off_elbow=(-0.28, 0.985, -0.56),
			hand=((0.16, 1.415, -0.17),) + UPRIGHT_R, elbow=(0.36, 0.965, 0.0), chest=(-0.20, -0.07, 0.0), pelvis=(-0.08, 0.0),
			hips=(0.02, -0.045, 0.02)), "out"),
	(14, READY, "inout"),
])

CLIPS = [JAB, CROSS, HOOK, HAYMAKER, OPENER, BODY, STANCE, GUARD, PARRY]
