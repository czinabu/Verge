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

# The fighting stance (the sword's feet): left foot a short step ahead.
FOOT_L = (-0.03, 0.0, -0.13)
FOOT_R = (0.06, 0.0, 0.15)
HIPS_SET = (0.0, -0.035, 0.0)

# Home: fists up by the cheekbones, the lead one a little out, thumbs back
# toward the face and knuckles up and forward, elbows down over the ribs.
HOME_R = (0.13, 1.6, -0.2)
HOME_L = (-0.1, 1.61, -0.3)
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
	return keys


def _home_r(frame: int, ease: str = "inout") -> tuple:
	return (frame, HOME_R, HOME_THUMB_R, HOME_KNUCKLES, ease)


def _home_l(frame: int, ease: str = "inout") -> tuple:
	return (frame, HOME_L, HOME_THUMB_L, HOME_KNUCKLES, ease)


# The jab: the lead fist straight out from the cheek and straight back, a
# small turn of the lead shoulder in behind it and a half step in.
JAB = {
	"name": "Verge_Fists_Jab",
	"frames": 14,
	"marks": {"windup_start": 0, "lead": 2, "hit": 5, "follow_end": 7, "ready": 14},
	"keys": {
		"off": [
			_home_l(0),
			(2, (-0.1, 1.6, -0.36), (0.6, 0.2, 0.75), (0.0, 0.5, -0.86), "out"),
			(5, (-0.05, 1.63, -0.66), JAB_THUMB, STRAIGHT, "in2"),
			(7, (-0.05, 1.63, -0.64), JAB_THUMB, STRAIGHT, "out"),
			_home_l(14),
		],
		"hand": [_home_r(0), (5, (0.12, 1.61, -0.24), HOME_THUMB_R, HOME_KNUCKLES, "inout"), _home_r(14)],
		"off_elbow": [(0, ELBOW_L, "inout"), (5, (-0.45, 1.38, -0.2), "in"), (14, ELBOW_L, "inout")],
		"elbow": [(0, ELBOW_R, "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (2, (0.05, 0.0, 0.0), "out"), (5, (-0.28, -0.06, -0.04), "in2"),
				(8, (-0.28, -0.06, -0.04), "out"), (14, (0.0, 0.0, 0.0), "inout")],
		"off_shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (5, (0.35, 0.12, 0.0), "in2"), (8, (0.3, 0.1, 0.0), "out"),
				(14, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (5, (0.0, -0.05, -0.06), "in"), (9, (0.0, -0.05, -0.05), "out"),
				(14, HIPS_SET, "inout")],
		"foot_L": [(0, FOOT_L, "inout"), (2, (FOOT_L[0], 0.04, FOOT_L[2] - 0.04), "out"),
				(5, (FOOT_L[0], 0.0, FOOT_L[2] - 0.1), "in"), (10, (FOOT_L[0], 0.0, FOOT_L[2] - 0.1), "inout"),
				(14, FOOT_L, "inout")],
	},
}

# The cross: the rear fist driven straight down the middle, the hips and
# shoulders turning through and the rear heel coming up off the floor.
CROSS = {
	"name": "Verge_Fists_Cross",
	"frames": 16,
	"marks": {"windup_start": 0, "lead": 3, "hit": 6, "follow_end": 8, "ready": 16},
	"keys": {
		"hand": [
			_home_r(0),
			(3, (0.12, 1.59, -0.3), (-0.6, 0.2, 0.75), (0.0, 0.5, -0.86), "out"),
			(6, (0.0, 1.63, -0.68), CROSS_THUMB, STRAIGHT, "in2"),
			(8, (0.0, 1.63, -0.66), CROSS_THUMB, STRAIGHT, "out"),
			_home_r(16),
		],
		# The lead fist comes home tight to the chin as the right goes out.
		"off": [_home_l(0), (6, (-0.1, 1.63, -0.2), HOME_THUMB_L, HOME_KNUCKLES, "inout"), _home_l(16)],
		"elbow": [(0, ELBOW_R, "inout"), (6, (0.45, 1.38, -0.25), "in"), (16, ELBOW_R, "inout")],
		"off_elbow": [(0, ELBOW_L, "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (3, (-0.08, 0.0, 0.0), "out"), (6, (0.55, -0.08, 0.04), "in2"),
				(9, (0.55, -0.08, 0.04), "out"), (16, (0.0, 0.0, 0.0), "inout")],
		"shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (6, (0.4, 0.12, 0.0), "in2"), (9, (0.35, 0.1, 0.0), "out"),
				(16, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (6, (-0.02, -0.05, -0.07), "in"), (10, (-0.02, -0.05, -0.06), "out"),
				(16, HIPS_SET, "inout")],
		"foot_R_turn": [(0, (0.0, 0.0, 0.0), "inout"), (3, (0.0, 0.0, 0.0), "inout"), (6, (0.5, 0.45, 0.0), "in"),
				(10, (0.5, 0.42, 0.0), "out"), (16, (0.0, 0.0, 0.0), "inout")],
	},
}

# The hook: the lead fist round flat from the side at head height, the
# elbow up level with it, the whole trunk turning it through; palm down.
HOOK = {
	"name": "Verge_Fists_Hook",
	"frames": 18,
	"marks": {"windup_start": 0, "lead": 4, "hit": 8, "follow_end": 10, "ready": 18},
	"keys": {
		"off": [
			_home_l(0),
			# Loaded: dipped a little to the lead side, the fist turning over.
			(4, (-0.3, 1.57, -0.3), (0.3, 0.2, 0.93), (0.6, 0.6, -0.5), "out"),
			(6, (-0.22, 1.63, -0.48), (0.4, 0.0, 0.92), (0.92, 0.0, -0.4), "in"),
			(8, (0.04, 1.63, -0.5), (0.0, 0.0, 1.0), (1.0, 0.0, 0.0), "in"),
			(10, (0.1, 1.61, -0.44), (-0.2, 0.0, 0.98), (0.98, 0.0, -0.2), "out"),
			_home_l(18),
		],
		"hand": [_home_r(0), (8, (0.11, 1.63, -0.22), HOME_THUMB_R, HOME_KNUCKLES, "inout"), _home_r(18)],
		"off_elbow": [(0, ELBOW_L, "inout"), (4, (-0.7, 1.33, -0.1), "out"), (8, (-0.6, 1.73, -0.2), "in"),
				(11, (-0.5, 1.68, -0.1), "out"), (18, ELBOW_L, "inout")],
		"elbow": [(0, ELBOW_R, "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (4, (0.25, 0.0, 0.08), "out"), (8, (-0.45, -0.04, -0.06), "in"),
				(11, (-0.5, -0.04, -0.06), "out"), (18, (0.0, 0.0, 0.0), "inout")],
		"off_shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (4, (-0.1, 0.0, 0.0), "out"), (8, (0.3, 0.3, 0.0), "in"),
				(11, (0.25, 0.25, 0.0), "out"), (18, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (4, (-0.04, -0.06, 0.0), "out"), (8, (0.02, -0.05, -0.03), "in"),
				(12, (0.02, -0.05, -0.03), "out"), (18, HIPS_SET, "inout")],
		"foot_L_turn": [(0, (0.0, 0.0, 0.0), "inout"), (4, (0.0, 0.0, 0.0), "inout"), (8, (-0.45, 0.3, 0.0), "in"),
				(12, (-0.45, 0.25, 0.0), "out"), (18, (0.0, 0.0, 0.0), "inout")],
	},
}

# The haymaker: the rear fist drawn back and low with the shoulders turned
# away, then thrown in a wide flat loop with the whole body behind it, past
# the middle and on across.
HAYMAKER = {
	"name": "Verge_Fists_Haymaker",
	"frames": 30,
	"marks": {"windup_start": 0, "lead": 11, "hit": 15, "follow_end": 19, "ready": 30},
	"keys": {
		"hand": [
			_home_r(0),
			(8, (0.38, 1.53, 0.05), (-0.3, 0.3, 0.9), (0.2, 0.3, -0.93), "out"),
			(11, (0.42, 1.57, 0.04), (-0.2, 0.2, 0.96), (0.2, 0.0, -0.98), "out2"),
			(13, (0.36, 1.63, -0.4), (-0.4, 0.0, 0.92), (-0.92, 0.0, -0.4), "in"),
			(15, (0.02, 1.63, -0.56), (0.0, 0.0, 1.0), (-1.0, 0.0, 0.0), "in"),
			(19, (-0.24, 1.51, -0.42), (0.3, -0.1, 0.95), (-0.9, -0.2, 0.3), "out"),
			_home_r(30),
		],
		"off": [_home_l(0), (11, (-0.14, 1.63, -0.36), HOME_THUMB_L, HOME_KNUCKLES, "inout"),
				(16, (-0.12, 1.63, -0.2), HOME_THUMB_L, HOME_KNUCKLES, "inout"), _home_l(30)],
		"elbow": [(0, ELBOW_R, "inout"), (10, (0.75, 1.33, 0.35), "out"), (15, (0.65, 1.73, -0.25), "in"),
				(19, (0.3, 1.53, -0.4), "out"), (30, ELBOW_R, "inout")],
		"off_elbow": [(0, ELBOW_L, "inout")],
		"turn": [(0, (0.0, 0.0, 0.0), "inout"), (11, (-0.6, 0.06, 0.08), "out2"), (15, (0.45, -0.1, -0.06), "in"),
				(19, (0.75, -0.14, -0.08), "out"), (24, (0.6, -0.1, -0.05), "inout"), (30, (0.0, 0.0, 0.0), "inout")],
		"shoulder": [(0, (0.0, 0.0, 0.0), "inout"), (11, (-0.3, 0.1, 0.0), "out2"), (15, (0.35, 0.25, 0.0), "in"),
				(19, (0.4, 0.15, 0.0), "out"), (30, (0.0, 0.0, 0.0), "inout")],
		"hips": [(0, HIPS_SET, "inout"), (11, (0.04, -0.04, 0.06), "out2"), (15, (-0.03, -0.06, -0.1), "in"),
				(21, (-0.04, -0.06, -0.12), "out"), (30, HIPS_SET, "inout")],
		"foot_L": [(0, FOOT_L, "inout"), (11, FOOT_L, "inout"), (13, (FOOT_L[0], 0.05, FOOT_L[2] - 0.08), "out"),
				(15, (FOOT_L[0] - 0.02, 0.0, FOOT_L[2] - 0.15), "in"), (24, (FOOT_L[0] - 0.02, 0.0, FOOT_L[2] - 0.15), "inout"),
				(30, FOOT_L, "inout")],
		"foot_L_turn": [(0, (0.0, 0.0, 0.0), "inout"), (11, (0.0, -0.25, 0.0), "out2"), (15, (0.0, 0.0, 0.0), "in"),
				(30, (0.0, 0.0, 0.0), "inout")],
		"foot_R_turn": [(0, (0.0, 0.0, 0.0), "inout"), (11, (0.0, 0.0, 0.0), "inout"), (15, (0.55, 0.5, 0.0), "in"),
				(22, (0.6, 0.45, 0.0), "out"), (30, (0.0, 0.0, 0.0), "inout")],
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
	_clip["loose_fist"] = 1.0
	stance(_clip["keys"], _clip["frames"])
