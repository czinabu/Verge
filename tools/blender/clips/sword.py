"""The one-handed blade's clips (the sword and the hookblade, and every enemy
that carries one), blocked from whole-body key poses for `keyer.py`
(`clips/blocking.py`), the way the bare hands' are.

Frames at 30 a second, the actor's frame: x right, y up, z back, metres. The
weapon arm is keyed by its joints ("arm"): the upper arm's way from the
shoulder, the forearm's from the elbow and the way the blade should point,
all in the chest's frame, so the arm rides the body's turn. The blade follows
the arm and the wrist only tips it (`keyer._pose_arm`). The empty hand is a
saber fighter's: loose, kept back and low out of the blades' way, sent ahead to
point the way as the blade is drawn, and thrown out behind as the cut goes in,
the weight on the other end of it (`blocking._free_arm`).

What the poses are built on:

- **Each cut is the load of the next.** The forehand ends low past the left
  hip, where the backhand starts; that one rises and ends high on the right,
  where the overhead (and a string's big last cut) starts. So a string is one
  line drawn by the point, never a cut, a stop and a fresh windup. In a
  string the game starts a clip where it passes nearest the arm
  (`MeleeClips._entry`), so the frames from ready to there are only for a cut
  thrown on its own.
- **The hips go first**, then the chest, then the elbow, then the hand, and
  the point last: the blade is still behind the hand halfway to the hit.
- **The blade is across the foe at the hit.** The keyed hit has the point
  ahead of the chest, on the line to the foe, never already past it: what
  meets them is the blade and not the hilt (`tests/melee_strike_tests.gd`).
- **Nothing stops at the end.** The arm runs on past the hit slower and
  slower, and is on its way home before the swing's last frame ("follow_end"
  is short of the furthest pose), so a cut that nothing follows never hangs.

The feet only pivot here; the steps under a cut are the game's
(`MeleeClips._step_feet`). Between cuts the blade is up on the right side,
its hand out ahead of the shoulder: that is most of the forehand's windup
done, and it is in view. "cut" names the frames the edge leads the way the
point goes. Marks: windup start, lead (the cut leaves), hit, end of the
follow-through, back at ready.
"""
import math

from clips import blocking
from clips.blocking import FOE

# Lighter on its feet than the bare hands' crouch, the back straighter.
STANCE = dict(blocking.STANCE, chest=(-0.20, -0.09, 0.0), hips=(0.0, -0.075, 0.01))
# The free arm (which way its two halves go, in the chest's frame): hung back
# by the hip; ahead of the body as a cut is drawn; thrown out behind as one goes
# in, higher the bigger it is, and coming down after; wide to the left as the
# chest opens under a backhand, and up on that side under an overhead (a string has
# it out there already: sent ahead, it crossed the whole body in three ticks).
FREE = {"free": ((-0.46, -0.76, 0.46), (-0.26, -0.92, -0.10))}
FREE_LEADS = {"free": ((-0.36, -0.80, -0.48), (0.0, -0.10, -0.99), FOE)}
FREE_POINTS = {"free": ((-0.30, -0.50, -0.81), (0.0, 0.12, -0.99), FOE)}
FREE_THROWN = {"free": ((-0.80, -0.50, 0.36), (-0.80, -0.36, 0.42))}
FREE_FLUNG = {"free": ((-0.84, -0.22, 0.44), (-0.84, 0.04, 0.50))}
FREE_FALLS = {"free": ((-0.68, -0.66, 0.34), (-0.52, -0.82, 0.12))}
# (Under an overhead the chest bows: thrown wider, to go by heavy plates.)
FREE_CLEAR = {"free": ((-0.90, -0.32, 0.30), (-0.88, -0.24, 0.40))}
FREE_SINKS = {"free": ((-0.80, -0.54, 0.26), (-0.70, -0.68, 0.22))}
FREE_WIDE = {"free": ((-0.84, -0.50, 0.08), (-0.78, -0.46, -0.36))}
FREE_OPEN = {"free": ((-0.80, -0.48, 0.34), (-0.88, -0.38, -0.02))}
FREE_UP = {"free": ((-0.80, -0.34, -0.20), (-0.78, 0.10, -0.52))}

READY = {
	"arm": ((0.32, -0.80, -0.50), (-0.06, 0.52, -0.85), (-0.22, 0.90, -0.36)),
	"shoulder": (0.10, 0.02),
	"free": FREE["free"],
	"chest": (0.0, 0.0, 0.0),
	"pelvis": (0.0, 0.0),
	"hips": (0.0, 0.0, 0.0),
	"foot_L": (0.0, 0.0, 0.0),
	"foot_R": (0.0, 0.0, 0.0),
	"foot_L_turn": (0.0, 0.0),
	"foot_R_turn": (0.0, 0.0),
}


def pose(base: dict = READY, **changes) -> dict:
	return blocking.pose(base, **changes)


def clip(name: str, frames: int, marks: dict, poses: list, **more) -> dict:
	return blocking.clip(name, frames, marks, poses, stance=STANCE, loose_fist=0.4, **more)


# The forehand, down from the right shoulder and across to the left hip.
_R_LOAD = pose(arm=((0.80, -0.05, 0.20), (0.05, 0.92, -0.10), (-0.10, 0.75, 0.60)), shoulder=(-0.15, 0.20),
		**FREE_LEADS, chest=(-0.32, 0.03, 0.04), pelvis=(-0.10, 0.0), hips=(0.03, -0.01, 0.04),
		foot_R_turn=(0.0, -0.10))
_R_HIT = pose(arm=((0.24, 0.02, -0.97), (-0.06, 0.08, -0.99), (0.06, 0.26, -0.96)), shoulder=(0.30, 0.08), **FREE_THROWN,
		chest=(0.28, -0.09, -0.02), pelvis=(0.22, 0.0), hips=(-0.02, -0.035, -0.09), foot_R_turn=(0.55, 0.35))
_R_END = pose(_R_HIT, **FREE_FALLS, arm=((-0.18, -0.62, -0.76), (-0.72, -0.32, -0.60), (-0.78, -0.45, 0.10)), shoulder=(0.34, -0.04),
		chest=(0.92, -0.17, -0.04), pelvis=(0.32, 0.0), hips=(-0.04, -0.05, -0.11), foot_R_turn=(0.70, 0.42))
LIGHT_RIGHT = clip("Verge_Sword_Light_R", 28, {"windup_start": 0, "lead": 5, "hit": 8, "follow_end": 13, "ready": 28}, [
	(0, READY, "inout"),
	(5, _R_LOAD, "inout"),
	(6.6, pose(_R_LOAD, arm=((0.62, 0.22, -0.62), (0.22, 0.72, -0.62), (-0.05, 0.98, 0.10)), shoulder=(0.10, 0.18),
			chest=(0.10, -0.03, 0.02), pelvis=(0.12, 0.0), hips=(0.0, -0.02, -0.03), foot_R_turn=(0.3, 0.15)), "in"),
	(8, _R_HIT, "linear"),
	(10, pose(_R_HIT, arm=((0.02, -0.28, -0.96), (-0.54, -0.18, -0.82), (-0.82, -0.18, -0.54)), shoulder=(0.34, 0.02),
			chest=(0.74, -0.15, -0.04), pelvis=(0.32, 0.0), hips=(-0.035, -0.045, -0.11), foot_R_turn=(0.68, 0.42)), "linear"),
	(14.5, _R_END, "out"),
	(21, pose(arm=((0.10, -0.80, -0.58), (-0.40, 0.25, -0.88), (-0.62, 0.62, -0.48)), shoulder=(0.20, 0.0),
			chest=(0.42, -0.08, -0.02), pelvis=(0.12, 0.0), hips=(-0.02, -0.02, -0.05), foot_R_turn=(0.4, 0.22)), "inout"),
	(28, READY, "out"),
], cut=(5, 13))

# The backhand: from where the forehand ends, up across the chest and out
# high to the right.
_L_LOAD = pose(arm=((-0.20, -0.42, -0.88), (-0.76, -0.04, -0.65), (-0.86, -0.08, 0.16)), shoulder=(0.42, 0.0), **FREE_FALLS,
		chest=(0.88, -0.12, -0.03), pelvis=(0.22, 0.0), hips=(-0.04, -0.045, -0.02), foot_R_turn=(0.55, 0.30))
_L_HIT = pose(arm=((-0.04, -0.02, -1.0), (-0.12, 0.12, -0.99), (-0.24, 0.24, -0.94)), shoulder=(0.26, 0.08), **FREE_WIDE,
		chest=(0.28, -0.07, 0.02), pelvis=(-0.12, 0.0), hips=(0.02, -0.03, -0.09), foot_L_turn=(-0.25, 0.10), foot_R_turn=(0.15, 0.12))
_L_END = pose(_L_HIT, **FREE_OPEN, arm=((0.74, 0.10, -0.62), (0.56, 0.76, -0.34), (0.40, 0.90, 0.10)), shoulder=(-0.05, 0.22),
		chest=(-0.40, 0.03, 0.05), pelvis=(-0.26, 0.0), hips=(0.04, -0.01, -0.08), foot_L_turn=(-0.45, 0.18), foot_R_turn=(-0.05, 0.05))
LIGHT_LEFT = clip("Verge_Sword_Light_L", 30, {"windup_start": 0, "lead": 7, "hit": 10, "follow_end": 15, "ready": 30}, [
	(0, READY, "inout"),
	(4, pose(_L_LOAD, arm=((-0.12, -0.68, -0.72), (-0.72, 0.02, -0.68), (-0.80, 0.25, -0.05)), chest=(0.55, -0.08, -0.02),
			hips=(-0.02, -0.03, -0.01)), "inout"),
	(7, _L_LOAD, "out"),
	(8.6, pose(_L_LOAD, arm=((-0.18, -0.30, -0.94), (-0.43, 0.05, -0.90), (-0.60, 0.08, -0.80)), shoulder=(0.35, 0.04), chest=(0.50, -0.10, 0.0),
			pelvis=(0.02, 0.0), hips=(-0.01, -0.04, -0.06), foot_L_turn=(-0.1, 0.05), foot_R_turn=(0.35, 0.2)), "in"),
	(10, _L_HIT, "linear"),
	(12, pose(_L_HIT, arm=((0.42, 0.10, -0.90), (0.62, 0.42, -0.66), (0.78, 0.60, -0.18)), shoulder=(0.05, 0.14), chest=(-0.24, -0.03, 0.04),
			pelvis=(-0.24, 0.0), hips=(0.035, -0.02, -0.09), foot_L_turn=(-0.42, 0.18), foot_R_turn=(0.0, 0.05)), "linear"),
	(16.5, _L_END, "out"),
	(23, pose(arm=((0.50, -0.55, -0.62), (0.18, 0.64, -0.74), (0.05, 0.98, -0.15)), shoulder=(0.05, 0.08),
			chest=(-0.20, 0.0, 0.02), pelvis=(-0.12, 0.0), hips=(0.02, -0.01, -0.04), foot_L_turn=(-0.2, 0.08)), "inout"),
	(30, READY, "out"),
], cut=(7, 15))

# The overhead: on over the top from where the backhand ends and straight
# down the middle, the body folding over the cut.
_O_LOAD = pose(arm=((0.60, 0.72, -0.18), (-0.18, 0.74, 0.55), (0.0, 0.45, 0.90)), shoulder=(0.0, 0.32), **FREE_UP,
		chest=(-0.20, 0.13, 0.03), pelvis=(-0.08, 0.0), hips=(0.02, 0.005, 0.03), foot_R_turn=(0.0, -0.05))
_O_HIT = pose(arm=((0.16, 0.06, -0.98), (-0.12, -0.02, -0.99), (-0.05, 0.28, -0.96)), shoulder=(0.25, 0.10), **FREE_CLEAR,
		chest=(0.32, -0.22, 0.0), pelvis=(0.12, 0.0), hips=(-0.01, -0.06, -0.10), foot_R_turn=(0.35, 0.34))
_O_END = pose(_O_HIT, **FREE_SINKS, arm=((0.05, -0.62, -0.78), (-0.30, -0.42, -0.86), (-0.28, -0.52, -0.80)), shoulder=(0.25, -0.05),
		chest=(0.48, -0.36, 0.0), pelvis=(0.16, 0.0), hips=(-0.02, -0.09, -0.12), foot_R_turn=(0.42, 0.40))
OVERHEAD = clip("Verge_Sword_Overhead", 32, {"windup_start": 0, "lead": 7, "hit": 11, "follow_end": 16, "ready": 32}, [
	(0, READY, "inout"),
	(3.5, pose(_O_LOAD, arm=((0.70, 0.18, -0.45), (0.12, 0.96, -0.05), (0.08, 0.94, 0.30)), shoulder=(-0.02, 0.22),
			chest=(-0.18, 0.06, 0.03)), "inout"),
	(7, _O_LOAD, "out"),
	(9.2, pose(_O_LOAD, arm=((0.42, 0.68, -0.60), (0.08, 0.94, -0.30), (0.0, 0.95, 0.28)), shoulder=(0.10, 0.28), chest=(0.06, -0.02, 0.0),
			pelvis=(0.04, 0.0), hips=(0.0, -0.02, -0.04), foot_R_turn=(0.15, 0.15)), "in"),
	(11, _O_HIT, "linear"),
	(13, pose(_O_HIT, arm=((0.10, -0.32, -0.94), (-0.18, -0.30, -0.94), (-0.12, -0.18, -0.98)), chest=(0.42, -0.32, 0.0),
			hips=(-0.02, -0.08, -0.12), foot_R_turn=(0.40, 0.40)), "linear"),
	(17.5, _O_END, "out"),
	(24.5, pose(arm=((0.22, -0.80, -0.56), (-0.22, 0.15, -0.96), (-0.30, 0.55, -0.78)), shoulder=(0.18, 0.0), chest=(0.24, -0.12, 0.0),
			pelvis=(0.06, 0.0), hips=(-0.01, -0.03, -0.05), foot_R_turn=(0.22, 0.22)), "inout"),
	(32, READY, "out"),
], cut=(7, 16))

# The heavy: drawn back beside the shoulder, the point at the foe, and driven
# straight out along the aim with the whole body behind it.
_H_LOAD = pose(arm=((0.62, -0.42, 0.66), (-0.06, 0.34, -0.94), (-0.10, 0.04, -0.99)), shoulder=(-0.28, 0.06),
		**FREE_POINTS, chest=(-0.50, 0.03, 0.03), pelvis=(-0.14, 0.0), hips=(0.03, -0.06, 0.08),
		foot_R_turn=(-0.05, -0.25))
_H_HIT = pose(arm=((0.24, -0.02, -0.97), (0.20, 0.12, -0.97), (0.30, 0.10, -0.95)), shoulder=(0.38, 0.08), **FREE_FLUNG,
		chest=(0.50, -0.18, 0.0), pelvis=(0.34, 0.0), hips=(-0.03, -0.09, -0.17), foot_R_turn=(0.65, 0.55))
HEAVY = clip("Verge_Sword_Heavy", 38, {"windup_start": 0, "lead": 13, "hit": 17, "follow_end": 23, "ready": 38}, [
	(0, READY, "inout"),
	(6, pose(_H_LOAD, arm=((0.62, -0.62, 0.10), (0.0, 0.52, -0.85), (-0.14, 0.45, -0.88)), shoulder=(-0.10, 0.06), chest=(-0.28, 0.01, 0.02),
			pelvis=(-0.08, 0.0), hips=(0.02, -0.04, 0.05), foot_R_turn=(0.0, -0.1)), "inout"),
	(13, _H_LOAD, "out"),
	(15.2, pose(_H_LOAD, arm=((0.52, -0.52, -0.45), (-0.12, 0.30, -0.95), (-0.08, 0.05, -1.0)), shoulder=(0.10, 0.06), chest=(0.18, -0.08, 0.02),
			pelvis=(0.20, 0.0), hips=(0.0, -0.08, -0.07), foot_R_turn=(0.4, 0.3)), "in"),
	(17, _H_HIT, "linear"),
	(19.5, pose(_H_HIT, arm=((0.22, -0.02, -0.97), (0.22, 0.12, -0.97), (0.36, 0.10, -0.93)), chest=(0.58, -0.21, 0.0), hips=(-0.035, -0.10, -0.19)),
			"out"),
	(25, pose(_H_HIT, **FREE_FALLS, arm=((0.18, -0.50, -0.85), (-0.16, 0.16, -0.97), (-0.12, 0.22, -0.97)), shoulder=(0.28, 0.04), chest=(0.50, -0.15, 0.0),
			pelvis=(0.24, 0.0), hips=(-0.03, -0.07, -0.13), foot_R_turn=(0.5, 0.4)), "inout"),
	(31, pose(arm=((0.26, -0.78, -0.52), (-0.12, 0.40, -0.90), (-0.20, 0.68, -0.70)), chest=(0.20, -0.06, 0.0), pelvis=(0.08, 0.0),
			hips=(-0.01, -0.03, -0.06), foot_R_turn=(0.2, 0.2)), "linear"),
	(38, READY, "out"),
])

# A string's two endings (`MeleeWeapon.ending`). The opener, off one cut: the
# backhand made hard, up from the left hip, that knocks a guard open.
_OP_LOAD = pose(_L_LOAD, arm=((-0.34, -0.74, -0.58), (-0.86, -0.32, -0.40), (-0.76, -0.38, 0.52)), chest=(1.02, -0.20, -0.05),
		pelvis=(0.26, 0.0), hips=(-0.05, -0.085, 0.02), foot_R_turn=(0.6, 0.30))
OPENER = clip("Verge_Sword_Opener", 36, {"windup_start": 0, "lead": 10, "hit": 14, "follow_end": 20, "ready": 36}, [
	(0, READY, "inout"),
	(4.5, pose(_L_LOAD, arm=((-0.12, -0.70, -0.70), (-0.74, -0.08, -0.66), (-0.80, 0.10, -0.05)), chest=(0.62, -0.12, -0.03),
			hips=(-0.02, -0.04, -0.01)), "inout"),
	(10, _OP_LOAD, "out"),
	(12.2, pose(_OP_LOAD, arm=((-0.20, -0.38, -0.90), (-0.48, 0.0, -0.88), (-0.60, -0.04, -0.80)), shoulder=(0.35, 0.02), chest=(0.55, -0.14, -0.01),
			pelvis=(0.0, 0.0), hips=(-0.01, -0.07, -0.07), foot_L_turn=(-0.1, 0.05), foot_R_turn=(0.35, 0.2)), "in"),
	(14, pose(_L_HIT, arm=((-0.02, 0.0, -1.0), (-0.12, 0.14, -0.98), (-0.26, 0.26, -0.93)), chest=(0.26, -0.06, 0.03), pelvis=(-0.18, 0.0),
			hips=(0.03, -0.04, -0.12)), "linear"),
	(16.5, pose(_L_HIT, arm=((0.50, 0.10, -0.86), (0.70, 0.44, -0.56), (0.80, 0.60, -0.10)), shoulder=(0.02, 0.18), chest=(-0.34, 0.0, 0.05),
			pelvis=(-0.30, 0.0), hips=(0.045, -0.02, -0.12), foot_L_turn=(-0.50, 0.22), foot_R_turn=(-0.05, 0.05)), "linear"),
	(21.5, pose(_L_END, arm=((0.78, 0.16, -0.58), (0.54, 0.80, -0.28), (0.36, 0.92, 0.16)), chest=(-0.50, 0.05, 0.05), pelvis=(-0.32, 0.0),
			hips=(0.05, 0.0, -0.10), foot_L_turn=(-0.52, 0.22)), "out"),
	(29, pose(arm=((0.50, -0.55, -0.62), (0.18, 0.64, -0.74), (0.05, 0.98, -0.15)), shoulder=(0.05, 0.08),
			chest=(-0.22, 0.0, 0.02), pelvis=(-0.12, 0.0), hips=(0.02, -0.01, -0.05), foot_L_turn=(-0.2, 0.08)), "inout"),
	(36, READY, "out"),
], cut=(10, 20))

# The finish, off two cuts: from high on the right, where the second ended,
# the forehand made big, the blade laid right back and the body thrown over
# the front knee behind it.
_F_LOAD = pose(arm=((0.78, 0.34, 0.42), (-0.05, 0.92, 0.32), (-0.08, 0.30, 0.95)), shoulder=(-0.22, 0.30), **FREE_POINTS,
		chest=(-0.52, 0.12, 0.05), pelvis=(-0.14, 0.0), hips=(0.04, -0.02, 0.08), foot_R_turn=(-0.05, -0.25))
_F_HIT = pose(_R_HIT, **FREE_FLUNG, arm=((0.26, 0.04, -0.96), (-0.06, 0.06, -0.99), (0.04, 0.26, -0.96)), shoulder=(0.35, 0.08), chest=(0.32, -0.18, -0.02),
		pelvis=(0.34, 0.0), hips=(-0.03, -0.08, -0.14), foot_R_turn=(0.70, 0.50))
FINISH = clip("Verge_Sword_Finish", 44, {"windup_start": 0, "lead": 14, "hit": 18, "follow_end": 25, "ready": 44}, [
	(0, READY, "inout"),
	(6, pose(_F_LOAD, arm=((0.78, 0.05, -0.12), (0.06, 0.96, -0.02), (-0.04, 0.80, 0.55)), shoulder=(-0.10, 0.20), chest=(-0.32, 0.05, 0.04),
			hips=(0.03, -0.01, 0.05), foot_R_turn=(0.0, -0.1)), "inout"),
	(14, _F_LOAD, "out"),
	(16.2, pose(_F_LOAD, arm=((0.62, 0.40, -0.60), (0.22, 0.84, -0.42), (-0.02, 0.92, 0.32)), shoulder=(0.10, 0.22), chest=(0.18, -0.02, 0.02),
			pelvis=(0.18, 0.0), hips=(0.0, -0.05, -0.04), foot_R_turn=(0.4, 0.2)), "in"),
	(18, _F_HIT, "linear"),
	(20.5, pose(_F_HIT, arm=((-0.04, -0.40, -0.91), (-0.58, -0.32, -0.74), (-0.84, -0.34, -0.40)), shoulder=(0.36, 0.0), chest=(0.98, -0.28, -0.04),
			pelvis=(0.42, 0.0), hips=(-0.05, -0.11, -0.17), foot_R_turn=(0.85, 0.55)), "linear"),
	(26.5, pose(_F_HIT, **FREE_FALLS, arm=((-0.18, -0.70, -0.70), (-0.72, -0.42, -0.55), (-0.74, -0.55, 0.12)), shoulder=(0.36, -0.06), chest=(1.12, -0.34, -0.05),
			pelvis=(0.42, 0.0), hips=(-0.06, -0.13, -0.17), foot_R_turn=(0.88, 0.55)), "out"),
	(35, pose(arm=((0.10, -0.80, -0.58), (-0.40, 0.25, -0.88), (-0.62, 0.62, -0.48)), shoulder=(0.20, 0.0), chest=(0.46, -0.12, -0.02),
			pelvis=(0.12, 0.0), hips=(-0.02, -0.04, -0.07), foot_R_turn=(0.45, 0.28)), "inout"),
	(44, READY, "out"),
], cut=(14, 25))

# Between cuts the blade and the weight are never quite still.
READY_FRAMES = 48


def _breathe(frame: float) -> dict:
	t = math.tau * frame / READY_FRAMES
	down = 0.5 - 0.5 * math.cos(2.0 * t)
	late = 0.5 - 0.5 * math.cos(2.0 * t - 0.7) - (0.5 - 0.5 * math.cos(0.7))
	sway = math.sin(t)
	upper, fore, blade = READY["arm"]
	(ux, uy, uz), (fx, fy, fz) = READY["free"]
	return pose(arm=((upper[0], upper[1], upper[2] - 0.03 * sway), (fore[0], fore[1] - 0.04 * late, fore[2]),
			(blade[0] - 0.03 * sway, blade[1], blade[2] - 0.05 * late)), free=((ux, uy, uz - 0.05 * sway), (fx - 0.04 * late, fy, fz - 0.10 * sway)),
			hips=(0.006 * sway, -0.012 * down, -0.012 * sway), chest=(0.03 * sway, -0.012 * down, 0.0), foot_R_turn=(0.0, 0.05 * sway))


STAND = clip("Verge_Sword_Ready", READY_FRAMES, {"loop": READY_FRAMES},
		[(f, _breathe(f), "linear") for f in range(0, READY_FRAMES + 1, 2)])


def _guard(name: str, held: dict) -> dict:
	"""A guard: raised from ready in 4 frames and held (the game holds "up"
	while the guard is up)."""
	return clip(name, 12, {"up": 4}, [(0, READY, "inout"), (4, held, "out2"), (12, held, "inout")])


# The guards: the blade upright over the side it covers, edge out, where the
# eyes see it, or flat over the head; the body behind it, sunk on the knees.
_SET_R = pose(arm=((0.45, -0.70, -0.55), (0.15, 0.60, -0.80), (0.15, 1.0, -0.10)), chest=(-0.02, 0.02, 0.0), hips=(0.01, -0.03, 0.03))
GUARD_R = _guard("Verge_Sword_Guard_R", _SET_R)
GUARD_L = _guard("Verge_Sword_Guard_L", pose(arm=((-0.10, -0.60, -0.80), (-0.60, 0.50, -0.60), (-0.25, 1.0, -0.05)), shoulder=(0.25, 0.0),
		**FREE_FALLS, chest=(0.55, 0.02, 0.0), pelvis=(0.08, 0.0), hips=(-0.01, -0.03, 0.03),
		foot_R_turn=(0.2, 0.05)))
GUARD_UP = _guard("Verge_Sword_Guard_Up", pose(arm=((0.50, 0.85, -0.20), (-0.65, 0.60, -0.45), (-1.0, 0.02, -0.28)), shoulder=(0.05, 0.25),
		chest=(0.15, 0.08, 0.0), hips=(0.0, -0.05, 0.03)))

# The parry: from the right guard, a short hard beat out and across that
# knocks the blow aside, and back behind the blade.
_BEAT = pose(_SET_R, arm=((0.55, -0.50, -0.65), (0.55, 0.50, -0.65), (0.75, 0.60, -0.25)), shoulder=(0.20, 0.10), **FREE_OPEN,
		chest=(-0.26, -0.02, 0.03), pelvis=(-0.10, 0.0), hips=(0.03, -0.035, -0.03), foot_L_turn=(-0.15, 0.05))
PARRY = clip("Verge_Sword_Parry", 14, {"beat": 2, "ready": 14}, [
	(0, _SET_R, "inout"),
	(2, _BEAT, "out2"),
	(5, pose(_BEAT, arm=((0.54, -0.52, -0.65), (0.52, 0.50, -0.68), (0.68, 0.68, -0.25)), chest=(-0.24, -0.01, 0.03)), "out"),
	(14, _SET_R, "inout"),
])

CLIPS = [LIGHT_RIGHT, LIGHT_LEFT, OVERHEAD, HEAVY, OPENER, FINISH, STAND, GUARD_R, GUARD_L, GUARD_UP, PARRY]
