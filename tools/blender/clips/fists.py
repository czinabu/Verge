"""The bare hands' clips (the "box" technique), keyed for `keyer.py`.

Same frame as the sword's (`clips/sword.py`): 30 frames a second, the fist's
grip in the actor frame (x right, y up, z back, metres from the ground). A
hand key is (frame, position, thumb direction, knuckle direction, ease), the
knuckles being the face that lands. "hand" is the right (rear) fist, "off"
the left (lead) one, in an orthodox stance: the left foot ahead.

The combo the game throws (`docs/systems/melee.md`, fists): the jab with the
lead hand, the cross with the rear hand, the hook with the lead hand, and a
heavy that is a rear-hand haymaker. The guard is both forearms up, fists at
the cheekbones. Every punch turns the body behind it, the rear heel lifting
on the rear hand's punches, and the other fist stays home by the chin.
Marks as the sword's: windup start, lead (the punch leaves), hit, end of the
follow-through, back at ready.
"""

# The boxer's stance (orthodox, from boxing coaching references: expertboxing
# "The perfect boxing stance"): the feet a little wider than the shoulders,
# the left a step ahead, the back heel up on the ball of the foot, the
# knees bent and the weight a touch onto the back leg, the shoulders
# turned a little side-on so the lead arm covers the body and the chin
# sits behind the lead shoulder.
FOOT_L = (-0.12, 0.0, -0.2)
FOOT_R = (0.15, 0.0, 0.18)
HIPS_SET = (0.0, -0.06, -0.02)
# The side-on turn of the stance (yaw, right) and the back heel's lift,
# both added under every clip's own keys so every clip starts, ends and
# chains from the same stance.
BLADE = -0.3
HEEL_UP = 0.35
# The trunk leaned a little forward over the hips (pitch, forward), the hips
# set under the shoulders, so the back stays straight with the chin down
# rather than arched with the hips pushed back.
STOOP = -0.04

# Home: fists up by the cheekbones, the lead one a little out, thumbs back
# toward the face and knuckles up and forward, elbows down over the ribs.
HOME_R = (0.13, 1.6, -0.2)
HOME_L = (-0.08, 1.6, -0.36)
HOME_THUMB_R = (-0.25, 0.35, 0.9)
HOME_THUMB_L = (0.25, 0.35, 0.9)
HOME_KNUCKLES = (0.0, 0.93, -0.36)
ELBOW_R = (0.35, 1.12, -0.05)
ELBOW_L = (-0.35, 1.12, -0.12)

# A straight punch lands palm down: the thumb turned in to the middle, the
# knuckles flat on the line.
JAB_THUMB = (1.0, 0.0, 0.0)
CROSS_THUMB = (-1.0, 0.0, 0.0)
STRAIGHT = (0.0, 0.0, -1.0)


def stance(keys: dict, frames: int) -> dict:
	keys.setdefault("foot_L", [(0, FOOT_L, "inout"), (frames, FOOT_L, "inout")])
	keys.setdefault("foot_R", [(0, FOOT_R, "inout"), (frames, FOOT_R, "inout")])
	keys.setdefault("hips", [(0, HIPS_SET, "inout"), (frames, HIPS_SET, "inout")])
	keys.setdefault("turn", [(0, (0.0, 0.0, 0.0), "inout"), (frames, (0.0, 0.0, 0.0), "inout")])
	keys.setdefault("foot_R_turn", [(0, (0.0, 0.0, 0.0), "inout"), (frames, (0.0, 0.0, 0.0), "inout")])
	keys["turn"] = [(f, (v[0] + BLADE, v[1] + STOOP, v[2]), e) for f, v, e in keys["turn"]]
	# The back heel stays up; a pivot lifts it further.
	keys["foot_R_turn"] = [(f, (v[0], max(v[1], HEEL_UP), v[2]), e) for f, v, e in keys["foot_R_turn"]]
	return keys


def _home_r(frame: int, ease: str = "inout") -> tuple:
	return (frame, HOME_R, HOME_THUMB_R, HOME_KNUCKLES, ease)


def _home_l(frame: int, ease: str = "inout") -> tuple:
	return (frame, HOME_L, HOME_THUMB_L, HOME_KNUCKLES, ease)


# The jab: the lead fist snapped straight out to the end of the arm and
# straight back, the lead shoulder and hip turned in behind it (the chin
# tucked behind that shoulder), a half step in, and a little bounce back to
# the stance.
JAB = {
	"name": "Verge_Fists_Jab",
	"frames": 14,
	"arm_reach": 0.99,
	"marks": {"windup_start": 0, "lead": 2, "hit": 5, "follow_end": 7, "ready": 14},
	"keys": {
		"off": [
			_home_l(0),
			(2, (-0.09, 1.6, -0.4), (0.6, 0.2, 0.75), (0.0, 0.5, -0.86), "out"),
			(5, (-0.02, 1.6, -0.9), JAB_THUMB, STRAIGHT, "in2"),
			(7, (-0.03, 1.6, -0.86), JAB_THUMB, STRAIGHT, "out"),
			(11, (-0.1, 1.6, -0.36), HOME_THUMB_L, HOME_KNUCKLES, "out2"),
			_home_l(14),
		],
		"hand": [_home_r(0), (5, (0.12, 1.6, -0.24), HOME_THUMB_R, HOME_KNUCKLES, "inout"), _home_r(14)],
		"off_elbow": [(0, ELBOW_L, "inout"), (5, (-0.5, 1.35, -0.3), "in"), (9, (-0.45, 1.2, -0.2), "out"),
				(14, ELBOW_L, "inout")],
		"elbow": [(0, ELBOW_R, "inout")],
		# The jab keeps the hips square (turning them in would make it a
		# left cross and slow the right that follows): the lead shoulder
		# alone turns in and lifts to cover the chin, the weight left on
		# the back leg to drive the cross.
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (2, (0.05, 0.0, 0.0), "out"), (5, (-0.32, -0.08, -0.04), "in2"),
				(8, (-0.3, -0.07, -0.04), "out"), (12, (0.05, 0.02, 0.0), "out2"), (14, (0.0, 0.0, 0.0), "inout")],
		"off_shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (5, (0.55, 0.28, 0.0), "in2"), (8, (0.5, 0.25, 0.0), "out"),
				(14, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (2, (0.0, -0.07, 0.03), "out"), (5, (-0.01, -0.075, -0.05), "in"),
				(9, (-0.01, -0.075, -0.045), "out"), (12, (0.0, -0.055, 0.03), "out2"), (14, HIPS_SET, "inout")],
		"foot_L": [(0, FOOT_L, "inout"), (2, (FOOT_L[0], 0.05, FOOT_L[2] - 0.05), "out"),
				(5, (FOOT_L[0], 0.0, FOOT_L[2] - 0.13), "in"), (10, (FOOT_L[0], 0.0, FOOT_L[2] - 0.13), "inout"),
				(14, FOOT_L, "inout")],
	},
}

# The cross: the rear fist driven straight down the middle to the end of
# the arm, the rear hip and shoulder thrown through behind it, the rear heel
# up and the foot pivoting on its ball, the weight onto the front leg.
CROSS = {
	"name": "Verge_Fists_Cross",
	"frames": 16,
	"arm_reach": 0.99,
	"marks": {"windup_start": 0, "lead": 3, "hit": 6, "follow_end": 8, "ready": 16},
	"keys": {
		"hand": [
			_home_r(0),
			(3, (0.13, 1.58, -0.3), (-0.6, 0.2, 0.75), (0.0, 0.5, -0.86), "out"),
			(6, (-0.04, 1.6, -0.95), CROSS_THUMB, STRAIGHT, "in2"),
			(8, (-0.03, 1.6, -0.9), CROSS_THUMB, STRAIGHT, "out"),
			(13, (0.12, 1.6, -0.28), HOME_THUMB_R, HOME_KNUCKLES, "out2"),
			_home_r(16),
		],
		# The lead fist comes home tight to the chin as the right goes out.
		"off": [_home_l(0), (6, (-0.11, 1.62, -0.18), HOME_THUMB_L, HOME_KNUCKLES, "inout"), _home_l(16)],
		"elbow": [(0, ELBOW_R, "inout"), (6, (0.5, 1.35, -0.4), "in"), (10, (0.45, 1.2, -0.2), "out"),
				(16, ELBOW_R, "inout")],
		"off_elbow": [(0, ELBOW_L, "inout"), (6, (-0.3, 1.15, -0.05), "inout"), (16, ELBOW_L, "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (3, (-0.15, 0.02, 0.0), "out"), (6, (0.95, -0.12, 0.06), "in2"),
				(9, (0.92, -0.1, 0.05), "out"), (14, (-0.06, 0.0, 0.0), "out2"), (16, (0.0, 0.0, 0.0), "inout")],
		"shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (6, (0.55, 0.15, 0.0), "in2"), (9, (0.5, 0.12, 0.0), "out"),
				(16, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (3, (0.01, -0.045, 0.03), "out"), (6, (-0.04, -0.075, -0.12), "in"),
				(10, (-0.04, -0.07, -0.11), "out"), (14, (0.0, -0.025, 0.0), "out2"), (16, HIPS_SET, "inout")],
		"foot_R_turn": [(0, (0.0, 0.0, 0.0), "inout"), (3, (0.0, 0.0, 0.0), "inout"), (6, (0.75, 0.6, 0.0), "in"),
				(10, (0.75, 0.55, 0.0), "out"), (16, (0.0, 0.0, 0.0), "inout")],
		"foot_L_turn": [(0, (0.0, 0.0, 0.0), "inout"), (6, (0.2, 0.0, 0.0), "in"), (16, (0.0, 0.0, 0.0), "inout")],
	},
}

# The hook: the lead fist round flat from the side at head height, the
# elbow up level with it, the whole trunk turning it through from a load on
# the lead hip; palm down, the lead foot pivoting with the hips.
HOOK = {
	"name": "Verge_Fists_Hook",
	"frames": 18,
	"arm_reach": 0.97,
	"marks": {"windup_start": 0, "lead": 4, "hit": 8, "follow_end": 10, "ready": 18},
	"keys": {
		"off": [
			_home_l(0),
			# Loaded: dipped to the lead side, the fist turning over.
			(4, (-0.34, 1.54, -0.28), (0.3, 0.2, 0.93), (0.6, 0.6, -0.5), "out"),
			(6, (-0.26, 1.6, -0.55), (0.4, 0.0, 0.92), (0.92, 0.0, -0.4), "in"),
			(8, (0.06, 1.6, -0.58), (0.0, 0.0, 1.0), (1.0, 0.0, 0.0), "in"),
			(10, (0.14, 1.58, -0.5), (-0.2, 0.0, 0.98), (0.98, 0.0, -0.2), "out"),
			(15, (-0.12, 1.6, -0.34), HOME_THUMB_L, HOME_KNUCKLES, "out2"),
			_home_l(18),
		],
		"hand": [_home_r(0), (8, (0.17, 1.62, -0.26), HOME_THUMB_R, HOME_KNUCKLES, "inout"), _home_r(18)],
		"elbow": [(0, ELBOW_R, "inout"), (8, (0.45, 1.15, -0.1), "inout"), (18, ELBOW_R, "inout")],
		"off_elbow": [(0, ELBOW_L, "inout"), (4, (-0.7, 1.25, -0.1), "out"), (8, (-0.62, 1.62, -0.35), "in"),
				(11, (-0.5, 1.55, -0.2), "out"), (18, ELBOW_L, "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (4, (0.4, 0.02, 0.1), "out"), (8, (-0.6, -0.06, -0.08), "in"),
				(11, (-0.62, -0.06, -0.08), "out"), (16, (0.06, 0.0, 0.0), "out2"), (18, (0.0, 0.0, 0.0), "inout")],
		"off_shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (4, (-0.15, 0.0, 0.0), "out"), (8, (0.4, 0.2, 0.0), "in"),
				(11, (0.35, 0.18, 0.0), "out"), (18, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (4, (-0.05, -0.075, 0.01), "out"), (8, (0.03, -0.06, -0.05), "in"),
				(12, (0.03, -0.06, -0.05), "out"), (16, (0.0, -0.03, 0.0), "out2"), (18, HIPS_SET, "inout")],
		"foot_L_turn": [(0, (0.0, 0.0, 0.0), "inout"), (4, (0.0, 0.0, 0.0), "inout"), (8, (-0.7, 0.4, 0.0), "in"),
				(12, (-0.7, 0.35, 0.0), "out"), (18, (0.0, 0.0, 0.0), "inout")],
	},
}

# The haymaker: the rear fist cocked back by the ear with the shoulders
# turned well away and the weight on the back foot, then thrown round in a
# big flat arc at head height with the whole body behind it, the rear heel
# up, and carried on across and down; the lead fist stays home.
HAYMAKER = {
	"name": "Verge_Fists_Haymaker",
	"frames": 30,
	"arm_reach": 0.97,
	"marks": {"windup_start": 0, "lead": 11, "hit": 15, "follow_end": 19, "ready": 30},
	"keys": {
		"hand": [
			_home_r(0),
			(8, (0.3, 1.47, 0.02), (-0.4, 0.3, 0.87), (0.1, 0.5, -0.86), "out"),
			(11, (0.34, 1.45, 0.05), (-0.3, 0.2, 0.93), (0.2, 0.2, -0.96), "out2"),
			(13, (0.42, 1.52, -0.36), (-0.4, 0.0, 0.92), (-0.92, 0.0, -0.4), "in"),
			(15, (0.04, 1.54, -0.64), (0.0, 0.0, 1.0), (-1.0, 0.0, 0.0), "in"),
			(19, (-0.24, 1.36, -0.4), (0.3, -0.2, 0.93), (-0.9, -0.3, 0.3), "out"),
			(26, (0.14, 1.58, -0.26), HOME_THUMB_R, HOME_KNUCKLES, "out2"),
			_home_r(30),
		],
		"off": [_home_l(0), (11, (-0.14, 1.62, -0.38), HOME_THUMB_L, HOME_KNUCKLES, "inout"),
				(16, (-0.13, 1.62, -0.2), HOME_THUMB_L, HOME_KNUCKLES, "inout"), _home_l(30)],
		"elbow": [(0, ELBOW_R, "inout"), (10, (0.5, 1.05, 0.4), "out"), (15, (0.65, 1.4, -0.2), "in"),
				(19, (0.3, 1.2, -0.45), "out"), (30, ELBOW_R, "inout")],
		"off_elbow": [(0, ELBOW_L, "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (11, (-0.5, 0.05, 0.0), "out2"), (15, (0.85, -0.1, 0.0), "in"),
				(19, (1.1, -0.16, 0.0), "out"), (25, (0.4, -0.06, 0.0), "inout"), (30, (0.0, 0.0, 0.0), "inout")],
		"shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (11, (-0.35, 0.0, 0.0), "out2"), (15, (0.4, 0.05, 0.0), "in"),
				(19, (0.45, 0.0, 0.0), "out"), (30, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (11, (0.05, -0.055, 0.08), "out2"), (15, (-0.04, -0.08, -0.12), "in"),
				(21, (-0.05, -0.08, -0.14), "out"), (27, (0.0, -0.03, -0.02), "inout"), (30, HIPS_SET, "inout")],
		"foot_L": [(0, FOOT_L, "inout"), (11, FOOT_L, "inout"), (13, (FOOT_L[0], 0.05, FOOT_L[2] - 0.08), "out"),
				(15, (FOOT_L[0] - 0.02, 0.0, FOOT_L[2] - 0.16), "in"), (24, (FOOT_L[0] - 0.02, 0.0, FOOT_L[2] - 0.16), "inout"),
				(30, FOOT_L, "inout")],
		"foot_L_turn": [(0, (0.0, 0.0, 0.0), "inout"), (11, (0.0, -0.3, 0.0), "out2"), (15, (0.2, 0.0, 0.0), "in"),
				(30, (0.0, 0.0, 0.0), "inout")],
		"foot_R_turn": [(0, (0.0, 0.0, 0.0), "inout"), (11, (0.0, 0.0, 0.0), "inout"), (15, (0.8, 0.6, 0.0), "in"),
				(22, (0.85, 0.55, 0.0), "out"), (30, (0.0, 0.0, 0.0), "inout")],
	},
}

# The guard: both forearms up in front of the face, fists at the temples,
# elbows in over the ribs, chin tucked, held (the game holds the "up" mark).
GUARD = {
	"name": "Verge_Fists_Guard",
	"frames": 12,
	"marks": {"up": 6},
	"keys": {
		"hand": [_home_r(0), (6, (0.1, 1.63, -0.27), (-0.3, 0.2, 0.93), (0.0, 1.0, -0.2), "out2"),
				(12, (0.1, 1.63, -0.27), (-0.3, 0.2, 0.93), (0.0, 1.0, -0.2), "inout")],
		"off": [_home_l(0), (6, (-0.09, 1.63, -0.31), (0.3, 0.2, 0.93), (0.0, 1.0, -0.2), "out2"),
				(12, (-0.09, 1.63, -0.31), (0.3, 0.2, 0.93), (0.0, 1.0, -0.2), "inout")],
		"elbow": [(0, ELBOW_R, "inout"), (6, (0.2, 1.23, -0.3), "out2"), (12, (0.2, 1.23, -0.3), "inout")],
		"off_elbow": [(0, ELBOW_L, "inout"), (6, (-0.2, 1.23, -0.32), "out2"), (12, (-0.2, 1.23, -0.32), "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (6, (0.0, -0.12, 0.0), "out2"), (12, (0.0, -0.12, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (6, (0.0, -0.06, 0.02), "out2"), (12, (0.0, -0.06, 0.02), "inout")],
	},
}

# The parry: from the guard, the lead forearm snaps out and across to knock
# the blow aside, then back up.
_UP_R = (0.1, 1.63, -0.27)
_UP_L = (-0.09, 1.63, -0.31)
PARRY = {
	"name": "Verge_Fists_Parry",
	"frames": 14,
	"marks": {"beat": 2, "ready": 14},
	"keys": {
		"hand": [(0, _UP_R, (-0.3, 0.2, 0.93), (0.0, 1.0, -0.2), "inout"),
				(14, _UP_R, (-0.3, 0.2, 0.93), (0.0, 1.0, -0.2), "inout")],
		"off": [(0, _UP_L, (0.3, 0.2, 0.93), (0.0, 1.0, -0.2), "inout"),
				(2, (0.08, 1.65, -0.44), (0.5, 0.2, 0.84), (0.3, 0.9, -0.3), "out2"),
				(5, (0.06, 1.65, -0.42), (0.5, 0.2, 0.84), (0.3, 0.9, -0.3), "out"),
				(14, _UP_L, (0.3, 0.2, 0.93), (0.0, 1.0, -0.2), "inout")],
		"elbow": [(0, (0.2, 1.23, -0.3), "inout")],
		"off_elbow": [(0, (-0.2, 1.23, -0.32), "inout"), (2, (-0.3, 1.33, -0.45), "out2"), (14, (-0.2, 1.23, -0.32), "inout")],
		"turn": [(0, (0.0, -0.12, 0.0), "inout"), (2, (-0.25, -0.12, 0.0), "out2"), (14, (0.0, -0.12, 0.0), "inout")],
		"hips": [(0, (0.0, -0.06, 0.02), "inout"), (14, (0.0, -0.06, 0.02), "inout")],
	},
}

WEAPON = ""

CLIPS = [JAB, CROSS, HOOK, HAYMAKER, GUARD, PARRY]
for _clip in CLIPS:
	# Both hands shut tight: the sword grip's curl carried on to a fist.
	_clip["fist_tight"] = 1.7
	_clip["knees_follow"] = True
	_clip["knee_out"] = 0.5
	# The pelvis tucked under: a flat lower back, not a swayback.
	_clip["tuck"] = 0.3
	_clip["loose_fist"] = 1.0
	stance(_clip["keys"], _clip["frames"])
