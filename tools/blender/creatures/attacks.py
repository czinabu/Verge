"""The wildlife's attacks, keyed on the walking skeleton every beast wears:
what the beast does with its body when it strikes, so a player can read it
coming and parry it (CLAUDE.md: every melee attack keeps a visible windup).

  tools/blender/run.sh tools/blender/creatures/attacks.py -- --export assets/characters/creatures/creature_attacks.glb
  tools/blender/run.sh tools/blender/creatures/attacks.py -- --render /tmp/attacks --only Claw_R

A beast fights with a set of three clips (`SETS`): "<set>_R" and "<set>_L",
the light from its right and its left (the left is the right mirrored), and
"<set>_Over", its heavy. Every clip starts and ends in the beast's idle and
keeps its marks as the people's melee clips do (frames at 30 a second,
`<file>.marks.json`): "lead" ends the windup (the coil the player reads),
"hit" is the blow, "follow_end" the end of the follow-through, "ready" back
at rest. The game lays each part over the melee's own timing
(`core/visual/beast_attack.gd`), so the blow lands on the hit mark whatever
the beast's timing.

A pose is written as turns of the trunk's bones about their own joints, in
the beast's frame (-Y ahead, +X its left, +Z up), and the body moved: the
feet stay planted by IK, the striking side's stepping ahead with the blow,
so a lunge stretches the legs and a rear-up folds them. The body leads and
the head and claws come after (`LEAD`), and a blow passes through its hit
at full speed, coming to rest only in the follow-through. The forelimbs
have bones the walking skeleton lacks (`forelimbs.py`), so their turns go
into the marks file ("arms", a [pitch, yaw, tilt] a frame) for the game.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ckit  # noqa: E402

FPS = 30
TRUNK = ["Body", "Torso", "Chest", "Neck", "Head"]
ARMS = ["Fore.L", "Claw.L", "Fore.R", "Claw.R"]
## How many frames ahead of its keys each part moves: a blow starts in the
## hips and runs up the trunk, and the claws come last.
LEAD = {"move": 1.6, "step": 1.2, "lift": 1.2, "Body": 1.6, "Torso": 1.2, "Chest": 0.6, "Neck": 0.0, "Head": -0.3,
		"Fore": 0.0, "Claw": -0.6}

## A key is (frame, {"move": (x, y, z) metres for a beast 1.6 m tall, bone:
## (pitch, yaw, tilt) degrees (+ pitch drops the nose, + yaw turns to its
## left, + tilt leans to its left), "step": metres the striking side's foot
## steps ahead, "lift": metres it is off the ground}). What a key leaves out
## is at rest there.
##
## set -> (kind shown in its renders, {clip: (marks, keys)}); "R" is
## mirrored into "L".
SETS = {
	# The stalkers' kind: turned back with one claw drawn up, then the whole
	# body turned through the rake. The heavy sinks, then pounces with both.
	"Claw": ("stalker", {
		"R": ({"lead": 12, "hit": 16, "follow_end": 22, "ready": 36}, [
			(0, {}),
			(7, {"move": (-0.03, 0.12, -0.07), "Torso": (-12, -9, -4), "Chest": (-14, -15, -7), "Neck": (3, 11, 2),
				"Head": (2, 10, 0), "Fore.R": (-62, -16, 0), "Claw.R": (-42, 0, 0), "Fore.L": (10, 0, 0)}),
			(12, {"move": (-0.04, 0.17, -0.09), "Torso": (-15, -11, -5), "Chest": (-17, -19, -9), "Neck": (4, 14, 3),
				"Head": (3, 13, 0), "Fore.R": (-78, -22, 0), "Claw.R": (-55, 0, 0), "Fore.L": (16, 0, 0)}),
			(16, {"move": (0.02, -0.34, -0.09), "Torso": (8, 7, 4), "Chest": (10, 12, 7), "Neck": (-5, -8, -2),
				"Head": (-2, -8, 0), "Fore.R": (-48, 18, 0), "Claw.R": (2, 0, 0), "Fore.L": (22, 0, 0), "step": 0.2, "lift": 0.0}),
			(19, {"move": (0.03, -0.37, -0.1), "Torso": (12, 12, 6), "Chest": (15, 22, 10), "Neck": (-8, -14, -3),
				"Head": (-3, -14, 0), "Fore.R": (2, 34, 0), "Claw.R": (34, 0, 0), "Fore.L": (14, 0, 0), "step": 0.2}),
			(22, {"move": (0.03, -0.34, -0.09), "Torso": (10, 11, 5), "Chest": (13, 20, 9), "Neck": (-7, -13, -3),
				"Head": (-3, -13, 0), "Fore.R": (8, 32, 0), "Claw.R": (30, 0, 0), "Fore.L": (8, 0, 0), "step": 0.2}),
			(29, {"move": (0.0, -0.1, -0.04), "Torso": (1, 2, 1), "Chest": (0, 4, 1), "Neck": (0, -2, 0), "Head": (2, -2, 0),
				"Fore.R": (-6, 6, 0), "Claw.R": (4, 0, 0), "step": 0.07, "lift": 0.05}),
			(36, {}),
		]),
		"Over": ({"lead": 14, "hit": 18, "follow_end": 25, "ready": 41}, [
			(0, {}),
			(4, {"move": (0, 0.04, -0.1), "Torso": (5, 0, 0), "Chest": (5, 0, 0), "Neck": (-6, 0, 0), "Head": (-4, 0, 0)}),
			(10, {"move": (0, 0.17, 0.0), "Torso": (-24, 0, 0), "Chest": (-20, 0, 0), "Neck": (12, 0, 0), "Head": (8, 0, 0),
				"Fore.R": (-78, -12, 0), "Claw.R": (-46, 0, 0), "Fore.L": (-78, 12, 0), "Claw.L": (-46, 0, 0)}),
			(14, {"move": (0, 0.2, 0.02), "Torso": (-28, 0, 0), "Chest": (-24, 0, 0), "Neck": (15, 0, 0), "Head": (10, 0, 0),
				"Fore.R": (-92, -16, 0), "Claw.R": (-58, 0, 0), "Fore.L": (-92, 16, 0), "Claw.L": (-58, 0, 0)}),
			(18, {"move": (0, -0.4, -0.08), "Torso": (12, 0, 0), "Chest": (12, 0, 0), "Neck": (-4, 0, 0), "Head": (4, 0, 0),
				"Fore.R": (-52, 8, 0), "Claw.R": (0, 0, 0), "Fore.L": (-52, -8, 0), "Claw.L": (0, 0, 0), "step": 0.26}),
			(21, {"move": (0, -0.44, -0.16), "Torso": (20, 0, 0), "Chest": (18, 0, 0), "Neck": (-10, 0, 0), "Head": (-6, 0, 0),
				"Fore.R": (0, 14, 0), "Claw.R": (34, 0, 0), "Fore.L": (0, -14, 0), "Claw.L": (34, 0, 0), "step": 0.26}),
			(25, {"move": (0, -0.4, -0.14), "Torso": (17, 0, 0), "Chest": (15, 0, 0), "Neck": (-9, 0, 0), "Head": (-6, 0, 0),
				"Fore.R": (6, 12, 0), "Claw.R": (28, 0, 0), "Fore.L": (6, -12, 0), "Claw.L": (28, 0, 0), "step": 0.26}),
			(33, {"move": (0, -0.12, -0.05), "Torso": (2, 0, 0), "Chest": (0, 0, 0), "Neck": (0, 0, 0),
				"Fore.R": (-6, 2, 0), "Fore.L": (-6, -2, 0), "step": 0.08, "lift": 0.05}),
			(41, {}),
		]),
	}),
	# The shelled grazers: weight back and the head swung low to one side,
	# then a ram that hooks up across. The heavy rears and comes down.
	"Ram": ("shellback", {
		"R": ({"lead": 14, "hit": 18, "follow_end": 25, "ready": 41}, [
			(0, {}),
			(8, {"move": (-0.05, 0.15, -0.09), "Torso": (6, -7, -5), "Neck": (9, -15, 0), "Head": (6, -13, -8)}),
			(14, {"move": (-0.07, 0.22, -0.12), "Torso": (8, -9, -6), "Neck": (12, -20, 0), "Head": (9, -17, -11)}),
			(18, {"move": (0.02, -0.4, -0.06), "Torso": (-3, 4, 3), "Neck": (-4, 6, 0), "Head": (-6, 5, 5), "step": 0.24}),
			(21, {"move": (0.05, -0.45, -0.03), "Torso": (-6, 8, 5), "Neck": (-12, 15, 0), "Head": (-13, 13, 10), "step": 0.24}),
			(25, {"move": (0.05, -0.41, -0.03), "Torso": (-5, 7, 4), "Neck": (-10, 13, 0), "Head": (-11, 11, 9), "step": 0.24}),
			(34, {"move": (0.01, -0.12, -0.03), "Torso": (1, 1, 0), "Neck": (2, 2, 0), "Head": (2, 1, 1), "step": 0.07, "lift": 0.04}),
			(41, {}),
		]),
		"Over": ({"lead": 16, "hit": 20, "follow_end": 28, "ready": 46}, [
			(0, {}),
			(4, {"move": (0, 0.03, -0.08), "Torso": (4, 0, 0), "Neck": (6, 0, 0), "Head": (4, 0, 0)}),
			(11, {"move": (0, 0.16, 0.04), "Torso": (-17, 0, 0), "Neck": (-10, 0, 0), "Head": (6, 0, 0)}),
			(16, {"move": (0, 0.19, 0.06), "Torso": (-21, 0, 0), "Neck": (-13, 0, 0), "Head": (8, 0, 0)}),
			(20, {"move": (0, -0.34, -0.12), "Torso": (7, 0, 0), "Neck": (8, 0, 0), "Head": (6, 0, 0), "step": 0.2}),
			(23, {"move": (0, -0.38, -0.2), "Torso": (11, 0, 0), "Neck": (13, 0, 0), "Head": (3, 0, 0), "step": 0.2}),
			(28, {"move": (0, -0.35, -0.15), "Torso": (8, 0, 0), "Neck": (9, 0, 0), "Head": (0, 0, 0), "step": 0.2}),
			(38, {"move": (0, -0.1, -0.03), "Torso": (-1, 0, 0), "Neck": (-1, 0, 0), "step": 0.06, "lift": 0.04}),
			(46, {}),
		]),
	}),
	# The long ambushers: the neck drawn back in a curl to one side, then
	# loosed across. The heavy sinks low and comes up under its prey.
	"Snap": ("lurker", {
		"R": ({"lead": 11, "hit": 14, "follow_end": 20, "ready": 34}, [
			(0, {}),
			(6, {"move": (-0.04, 0.19, -0.05), "Torso": (3, -8, -4), "Neck": (-9, -19, 0), "Head": (-6, 9, -8)}),
			(11, {"move": (-0.06, 0.26, -0.07), "Torso": (4, -11, -5), "Neck": (-12, -25, 0), "Head": (-9, 13, -11)}),
			(14, {"move": (0.02, -0.44, 0.02), "Torso": (-4, 5, 2), "Neck": (1, 4, 0), "Head": (2, -2, 4), "step": 0.24}),
			(16, {"move": (0.05, -0.5, 0.0), "Torso": (-5, 9, 4), "Neck": (3, 12, 0), "Head": (4, 7, 7), "step": 0.24}),
			(20, {"move": (0.04, -0.44, -0.01), "Torso": (-3, 8, 3), "Neck": (3, 10, 0), "Head": (3, 4, 5), "step": 0.24}),
			(28, {"move": (0.01, -0.12, -0.02), "Torso": (0, 1, 0), "Neck": (0, 0, 0), "Head": (-2, -2, 0), "step": 0.07, "lift": 0.05}),
			(34, {}),
		]),
		"Over": ({"lead": 13, "hit": 16, "follow_end": 23, "ready": 39}, [
			(0, {}),
			(8, {"move": (0, 0.23, -0.13), "Torso": (8, 0, 0), "Neck": (9, 0, 0), "Head": (-20, 0, 0)}),
			(13, {"move": (0, 0.3, -0.17), "Torso": (11, 0, 0), "Neck": (12, 0, 0), "Head": (-26, 0, 0)}),
			(16, {"move": (0, -0.48, 0.05), "Torso": (-14, 0, 0), "Neck": (-10, 0, 0), "Head": (2, 0, 0), "step": 0.28}),
			(18, {"move": (0, -0.56, 0.09), "Torso": (-18, 0, 0), "Neck": (-14, 0, 0), "Head": (20, 0, 0), "step": 0.28}),
			(23, {"move": (0, -0.48, 0.02), "Torso": (-10, 0, 0), "Neck": (-4, 0, 0), "Head": (14, 0, 0), "step": 0.28}),
			(32, {"move": (0, -0.13, -0.03), "Torso": (1, 0, 0), "Neck": (2, 0, 0), "Head": (0, 0, 0), "step": 0.08, "lift": 0.05}),
			(39, {}),
		]),
	}),
	# The bloater: its sac swung wide to one side, then slapped round. The
	# heavy swells up tall and drops the sac forward.
	"Slap": ("bloater", {
		"R": ({"lead": 16, "hit": 20, "follow_end": 28, "ready": 46}, [
			(0, {}),
			(9, {"move": (-0.09, 0.09, -0.03), "Torso": (-5, -12, -9), "Chest": (-6, -16, -10), "Head": (0, 10, 4)}),
			(16, {"move": (-0.12, 0.13, -0.04), "Torso": (-7, -16, -12), "Chest": (-8, -21, -14), "Head": (0, 14, 6)}),
			(20, {"move": (0.03, -0.26, -0.07), "Torso": (6, 9, 5), "Chest": (8, 9, 5), "Head": (3, -4, 0), "step": 0.17}),
			(24, {"move": (0.09, -0.3, -0.09), "Torso": (8, 17, 10), "Chest": (11, 24, 12), "Head": (3, -10, -3), "step": 0.17}),
			(28, {"move": (0.08, -0.27, -0.07), "Torso": (7, 14, 8), "Chest": (8, 19, 9), "Head": (2, -8, -2), "step": 0.17}),
			(36, {"move": (-0.02, -0.08, -0.02), "Torso": (0, -1, -3), "Chest": (-1, -3, -4), "step": 0.05, "lift": 0.03}),
			(41, {"move": (0.01, -0.02, 0.0), "Torso": (0, 0, 1), "Chest": (0, 1, 1)}),
			(46, {}),
		]),
		"Over": ({"lead": 18, "hit": 22, "follow_end": 30, "ready": 50}, [
			(0, {}),
			(5, {"move": (0, 0.02, -0.08), "Torso": (4, 0, 0), "Chest": (5, 0, 0)}),
			(12, {"move": (0, 0.12, 0.07), "Torso": (-11, 0, 0), "Chest": (-15, 0, 0), "Head": (-6, 0, 0)}),
			(18, {"move": (0, 0.15, 0.09), "Torso": (-14, 0, 0), "Chest": (-19, 0, 0), "Head": (-8, 0, 0)}),
			(22, {"move": (0, -0.28, -0.12), "Torso": (10, 0, 0), "Chest": (14, 0, 0), "Head": (4, 0, 0), "step": 0.18}),
			(25, {"move": (0, -0.32, -0.2), "Torso": (14, 0, 0), "Chest": (22, 0, 0), "Head": (9, 0, 0), "step": 0.18}),
			(30, {"move": (0, -0.28, -0.12), "Torso": (8, 0, 0), "Chest": (11, 0, 0), "Head": (2, 0, 0), "step": 0.18}),
			(39, {"move": (0, -0.08, -0.01), "Torso": (-2, 0, 0), "Chest": (-4, 0, 0), "step": 0.05, "lift": 0.03}),
			(44, {"move": (0, -0.02, -0.02), "Torso": (1, 0, 0), "Chest": (1, 0, 0)}),
			(50, {}),
		]),
	}),
	# The keepers: one long hook hauled back over the shoulder and dragged
	# down across. The heavy rears up tall with both.
	"Hooks": ("stalker", {
		"R": ({"lead": 15, "hit": 19, "follow_end": 27, "ready": 44}, [
			(0, {}),
			(9, {"move": (-0.04, 0.12, 0.0), "Torso": (-13, -10, -5), "Chest": (-13, -15, -8), "Neck": (6, 13, 3), "Head": (4, 10, 0),
				"Fore.R": (-88, -14, 0), "Claw.R": (-48, 0, 0), "Fore.L": (14, 0, 0)}),
			(15, {"move": (-0.05, 0.17, 0.02), "Torso": (-17, -13, -7), "Chest": (-17, -20, -10), "Neck": (8, 17, 4),
				"Head": (5, 13, 0), "Fore.R": (-112, -18, 0), "Claw.R": (-62, 0, 0), "Fore.L": (20, 0, 0)}),
			(19, {"move": (0.02, -0.28, -0.08), "Torso": (8, 6, 4), "Chest": (10, 11, 6), "Neck": (-4, -7, -2), "Head": (0, -7, 0),
				"Fore.R": (-62, 16, 0), "Claw.R": (-8, 0, 0), "Fore.L": (26, 0, 0), "step": 0.2}),
			(23, {"move": (0.04, -0.32, -0.11), "Torso": (13, 12, 7), "Chest": (16, 21, 10), "Neck": (-9, -14, -3),
				"Head": (-3, -12, 0), "Fore.R": (4, 32, 0), "Claw.R": (22, 0, 0), "Fore.L": (18, 0, 0), "step": 0.2}),
			(27, {"move": (0.04, -0.29, -0.1), "Torso": (11, 11, 6), "Chest": (14, 19, 9), "Neck": (-8, -12, -3),
				"Head": (-3, -11, 0), "Fore.R": (10, 30, 0), "Claw.R": (18, 0, 0), "Fore.L": (10, 0, 0), "step": 0.2}),
			(36, {"move": (0.0, -0.09, -0.03), "Torso": (1, 2, 1), "Chest": (0, 3, 1), "Head": (1, -1, 0),
				"Fore.R": (-7, 6, 0), "Claw.R": (-3, 0, 0), "step": 0.06, "lift": 0.05}),
			(44, {}),
		]),
		"Over": ({"lead": 17, "hit": 21, "follow_end": 29, "ready": 48}, [
			(0, {}),
			(5, {"move": (0, 0.03, -0.08), "Torso": (5, 0, 0), "Chest": (6, 0, 0), "Neck": (-5, 0, 0), "Head": (-4, 0, 0)}),
			(12, {"move": (0, 0.16, 0.04), "Torso": (-23, 0, 0), "Chest": (-18, 0, 0), "Neck": (12, 0, 0), "Head": (8, 0, 0),
				"Fore.R": (-98, -12, 0), "Claw.R": (-46, 0, 0), "Fore.L": (-98, 12, 0), "Claw.L": (-46, 0, 0)}),
			(17, {"move": (0, 0.19, 0.06), "Torso": (-28, 0, 0), "Chest": (-22, 0, 0), "Neck": (15, 0, 0), "Head": (10, 0, 0),
				"Fore.R": (-116, -16, 0), "Claw.R": (-58, 0, 0), "Fore.L": (-116, 16, 0), "Claw.L": (-58, 0, 0)}),
			(21, {"move": (0, -0.3, -0.1), "Torso": (12, 0, 0), "Chest": (14, 0, 0), "Neck": (-5, 0, 0), "Head": (2, 0, 0),
				"Fore.R": (-64, 6, 0), "Claw.R": (-8, 0, 0), "Fore.L": (-64, -6, 0), "Claw.L": (-8, 0, 0), "step": 0.2}),
			(25, {"move": (0, -0.34, -0.16), "Torso": (18, 0, 0), "Chest": (21, 0, 0), "Neck": (-11, 0, 0), "Head": (-5, 0, 0),
				"Fore.R": (2, 10, 0), "Claw.R": (24, 0, 0), "Fore.L": (2, -10, 0), "Claw.L": (24, 0, 0), "step": 0.2}),
			(29, {"move": (0, -0.3, -0.14), "Torso": (15, 0, 0), "Chest": (17, 0, 0), "Neck": (-9, 0, 0), "Head": (-5, 0, 0),
				"Fore.R": (8, 9, 0), "Claw.R": (18, 0, 0), "Fore.L": (8, -9, 0), "Claw.L": (18, 0, 0), "step": 0.2}),
			(39, {"move": (0, -0.09, -0.03), "Torso": (1, 0, 0), "Chest": (-1, 0, 0),
				"Fore.R": (-7, 2, 0), "Fore.L": (-7, -2, 0), "step": 0.06, "lift": 0.05}),
			(48, {}),
		]),
	}),
}


def _mirrored(keys: list) -> list:
	"""The same blow from the other side."""
	out = []
	for frame, pose in keys:
		flipped = {}
		for part, v in pose.items():
			if part == "move":
				flipped[part] = (-v[0], v[1], v[2])
			elif isinstance(v, tuple):
				name = part[:-1] + ("R" if part.endswith("L") else "L") if part in ARMS else part
				flipped[name] = (v[0], -v[1], -v[2])
			else:
				flipped[part] = v
		out.append((frame, flipped))
	return out


## clip -> (kind shown, marks, keys, the side whose foot steps)
CLIPS = {}
for _set, (_kind, _made) in SETS.items():
	for _name, (_marks, _keys) in _made.items():
		CLIPS["%s_%s" % (_set, _name)] = (_kind, _marks, _keys, "R")
		if _name == "R":
			CLIPS["%s_L" % _set] = (_kind, _marks, _mirrored(_keys), "L")


def _curve(points: list, at: float) -> float:
	"""A smooth curve through (frame, value) points that never swings past
	them (monotone cubic): at rest only where the value turns back, so a
	blow runs through its hit key without slowing."""
	if at <= points[0][0]:
		return points[0][1]
	if at >= points[-1][0]:
		return points[-1][1]
	n = len(points)
	h = [points[i + 1][0] - points[i][0] for i in range(n - 1)]
	d = [(points[i + 1][1] - points[i][1]) / h[i] for i in range(n - 1)]
	slope = [0.0] * n
	for i in range(1, n - 1):
		if d[i - 1] * d[i] > 0.0:
			w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
			slope[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])
	i = max(k for k in range(n - 1) if points[k][0] <= at)
	t = (at - points[i][0]) / h[i]
	return ((2 * t ** 3 - 3 * t ** 2 + 1) * points[i][1] + (t ** 3 - 2 * t ** 2 + t) * h[i] * slope[i]
			+ (-2 * t ** 3 + 3 * t ** 2) * points[i + 1][1] + (t ** 3 - t ** 2) * h[i] * slope[i + 1])


def pose_at(keys: list, part: str, frame: int):
	"""`part`'s three numbers (or one, for "step" and "lift") on `frame`,
	`LEAD` frames ahead of its keys, still landing on rest at both ends."""
	single = part in ("step", "lift")
	last = keys[-1][0]
	ahead = LEAD[part.split(".")[0]]
	# Eased to nothing at the ends, so a clip still starts and ends at rest.
	at = frame + ahead * min(1.0, frame / 4.0, (last - frame) / 4.0)
	values = [[(f, pose.get(part, 0.0) if single else pose.get(part, (0.0, 0.0, 0.0))[c]) for f, pose in keys]
			for c in range(1 if single else 3)]
	out = [_curve(v, at) for v in values]
	return out[0] if single else out


def _turn(arm, pb, pitch: float, yaw: float, tilt: float) -> None:
	"""Turns a bone about its own joint, in the beast's frame."""
	head = pb.head.copy()  # armature space
	spin = (Matrix.Rotation(math.radians(yaw), 4, "Z") @ Matrix.Rotation(math.radians(tilt), 4, "Y")
			@ Matrix.Rotation(math.radians(pitch), 4, "X"))
	pb.matrix = Matrix.Translation(head) @ spin @ Matrix.Translation(-head) @ pb.matrix
	bpy.context.view_layer.update()


def build_clip(arm, idle: dict, name: str, keys: list, steps: str, scale: float, feet: dict) -> bpy.types.Action:
	action = bpy.data.actions.new(name)
	arm.animation_data.action = action
	for frame in range(keys[-1][0] + 1):
		for pb in arm.pose.bones:
			pb.matrix_basis = idle[pb.name]
		bpy.context.view_layer.update()
		body = arm.pose.bones["Body"]
		# Moved in the armature's own frame: the beast's frame scaled.
		m = body.matrix.copy()
		m.translation += Vector(pose_at(keys, "move", frame)) / scale
		body.matrix = m
		bpy.context.view_layer.update()
		for bone in TRUNK:
			_turn(arm, arm.pose.bones[bone], *pose_at(keys, bone, frame))
		for pb in arm.pose.bones:
			pb.keyframe_insert("location", frame=frame)
			pb.keyframe_insert("rotation_quaternion", frame=frame)
		# The feet: planted, the striking side's stepping ahead with the blow.
		step = Vector((0, -pose_at(keys, "step", frame), pose_at(keys, "lift", frame))) / scale
		for side, (target, rest) in feet.items():
			target.location = rest + (step if side == steps else Vector())
			target.keyframe_insert("location", frame=frame)
	return action


def arms_of(keys: list) -> dict:
	"""The forelimbs' turns a frame, for those the clip moves."""
	out = {}
	for bone in ARMS:
		if any(bone in pose for _f, pose in keys):
			out[bone] = [[round(v, 2) for v in pose_at(keys, bone, f)] for f in range(keys[-1][0] + 1)]
	return out


def setup_ik(arm) -> dict:
	"""IK on each leg (the shank and foot bones to the hip) at an empty set
	where the idle has the foot; returns side -> (empty, rest place) in the
	armature's frame."""
	feet = {}
	for side in ("L", "R"):
		pb = arm.pose.bones["LowerLeg." + side]
		target = bpy.data.objects.new("Foot" + side, None)
		bpy.context.scene.collection.objects.link(target)
		target.parent = arm
		rest = pb.tail.copy()
		target.location = rest
		pole = bpy.data.objects.new("Pole" + side, None)
		bpy.context.scene.collection.objects.link(pole)
		pole.parent = arm
		pole.location = arm.pose.bones["PoleTarget." + side].head.copy()
		c = pb.constraints.new("IK")
		c.target = target
		c.pole_target = pole
		c.pole_angle = math.radians(-90)
		c.chain_count = 3
		feet[side] = (target, rest)
	return feet


def bake(arm, action: bpy.types.Action, last: int) -> bpy.types.Action:
	arm.animation_data.action = action
	bpy.context.view_layer.objects.active = arm
	arm.select_set(True)
	bpy.ops.object.mode_set(mode="POSE")
	bpy.ops.pose.select_all(action="SELECT")
	bpy.ops.nla.bake(frame_start=0, frame_end=last, only_selected=False, visual_keying=True,
			clear_constraints=False, use_current_action=True, bake_types={"POSE"})
	bpy.ops.object.mode_set(mode="OBJECT")
	return arm.animation_data.action


def main():
	a = ckit.args()
	only = [c for c in a.get("only", ",".join(CLIPS)).split(",") if c]
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.context.scene.render.fps = FPS
	arm, j = ckit.skeleton(1.6)
	scale = arm.scale.x
	arm.animation_data_create()
	arm.animation_data.action = bpy.data.actions["Idle"]
	bpy.context.scene.frame_set(0)
	idle = {pb.name: pb.matrix_basis.copy() for pb in arm.pose.bones}
	feet = setup_ik(arm)
	made = {}
	marks = {}
	for name in only:
		_kind_shown, m, keys, steps = CLIPS[name]
		action = build_clip(arm, idle, name, keys, steps, scale, feet)
		baked = bake(arm, action, m["ready"])
		baked.name = name
		made[name] = baked
		marks[name] = dict(m, arms=arms_of(keys))
		print("keyed", name, flush=True)
	for side in ("L", "R"):
		pb = arm.pose.bones["LowerLeg." + side]
		for c in list(pb.constraints):
			pb.constraints.remove(c)
	for o in [o for o in bpy.data.objects if o.type == "EMPTY"]:
		bpy.data.objects.remove(o)
	if a.get("render"):
		render(arm, j, made, marks, a["render"])
	if a.get("export"):
		export(arm, made, marks, a["export"])


def render(arm, j, made, marks, out):
	"""Each clip on its beast's sculpt: a GIF from the side and three
	quarters, and a sheet of the marks."""
	import importlib
	from PIL import Image, ImageDraw
	from draft import KINDS, materials
	os.makedirs(out, exist_ok=True)
	ckit.studio(samples=12)
	for name, action in made.items():
		kind = CLIPS[name][0]
		mod, height, glow, back, belly = KINDS[kind]
		for o in [o for o in bpy.data.objects if o.type == "MESH" and o.name != "Plane"]:
			bpy.data.objects.remove(o)
		mats = materials(kind, "scaled", glow, back, belly)
		parts = importlib.import_module(mod).build(j, kind, mats)  # the clips are keyed at 1.6 m
		for p in parts:
			ckit.bind(p, arm)
		arm.animation_data.action = action
		m = marks[name]
		frames = []
		for f in range(0, m["ready"] + 1, 2):
			bpy.context.scene.frame_set(f)
			row = []
			for view, at in (("side", (-4.2, -0.6, 1.2)), ("quarter", (-2.8, -3.4, 1.6))):
				path = os.path.join(out, "%s_%s_%03d.png" % (name, view, f))
				ckit.shoot(path, at, (0, -0.6, 0.8), 40, (480, 300))
				row.append(Image.open(path).convert("RGB"))
			img = Image.new("RGB", (960, 300))
			img.paste(row[0], (0, 0))
			img.paste(row[1], (480, 0))
			d = ImageDraw.Draw(img)
			phase = "windup" if f < m["lead"] else ("strike" if f <= m["hit"] else ("follow" if f <= m["follow_end"] else "recover"))
			d.text((10, 10), "%s  frame %d  %s" % (name, f, phase), fill=(255, 255, 255))
			frames.append(img)
		frames[0].save(os.path.join(out, name + ".gif"), save_all=True, append_images=frames[1:], duration=66, loop=0)
		print("rendered", name, flush=True)


def export(arm, made, marks, path):
	"""The clips alone on the skeleton (no mesh), the skeleton put back as
	Leela.glb has it, and the marks beside them."""
	shipped = arm["as_shipped"]
	arm.matrix_world = Matrix([shipped[0:4], shipped[4:8], shipped[8:12], shipped[12:16]])
	for action in list(bpy.data.actions):
		if action.name not in made:
			bpy.data.actions.remove(action)
	arm.animation_data.action = None
	for track in list(arm.animation_data.nla_tracks):
		arm.animation_data.nla_tracks.remove(track)
	for name, action in made.items():
		track = arm.animation_data.nla_tracks.new()
		track.name = name
		track.strips.new(name, 0, action)
	os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
	bpy.ops.object.select_all(action="DESELECT")
	arm.select_set(True)
	bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
			export_animation_mode="NLA_TRACKS", export_skins=True, export_morph=False)
	with open(os.path.splitext(path)[0] + ".marks.json", "w") as f:
		json.dump({"fps": FPS, "clips": marks}, f, separators=(",", ":"))
	print("wrote", path, flush=True)


if __name__ == "__main__":
	main()
