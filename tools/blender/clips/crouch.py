"""The crouched stand, the crouched walks and the slide, for `keyer.py`, all
posed from scratch.

The game takes only the hips, the legs and (in a slide) the spine up to the
chest from these (`Locomotion._crouch_legs_clip`, `_slide_clip`): the arms
keep their hold on whatever they carry. The walks are cycles from a few key
poses at the speed the game goes (`keyposes.py`); the stand and the slide are
whole poses, each keyed where the hips, the feet and the knees are. What they
replace in a body's library is `Look.CROUCH_CLIPS`.

Frames at 30 a second, the actor frame (x right, y up, z back).
"""
from clips.gait import STRAFE_UNTWIST, _sideways
from clips.keyposes import cycle

WEAPON = ""


# The crouched walk, at 3 m/s (`Actor.crouch_speed`), posed from scratch. The
# library's was keyed at a creep with the hips half way to the floor and the
# game played it over twice as fast, lifted: short scuttling steps on legs
# that never changed length. Going this fast this low is a real gait, the one
# soldiers use under fire: the hips stay level 30 cm under the stand (so a
# gun aimed over them does too), the foot lands well ahead on a bent knee and
# rolls over its ball with the heel coming up early, since no ankle folds
# flat under a knee this bent, and the thigh does all the reaching.
_CROUCH = dict(frames=22, pace=3.0, down=0.48, land_ahead=0.50, steps=8,
		hips=[(0.0, 0.650), (0.12, 0.638), (0.28, 0.648), (0.42, 0.664)],
		heel=[(0.0, 0.0), (0.05, 2.0), (0.12, 7.0), (0.18, 14.0), (0.24, 21.0), (0.30, 28.0), (0.36, 36.0), (0.42, 47.0), (0.48, 62.0)],
		thigh=[(0.56, -10.0), (0.65, 14.0), (0.74, 45.0), (0.83, 72.0), (0.91, 82.0)],
		knee=[(0.56, 84.0), (0.65, 106.0), (0.74, 118.0), (0.83, 112.0), (0.91, 95.0)],
		ankle=[(0.56, -10.0), (0.68, -10.0), (0.82, -14.0), (0.92, -10.0)],
		arm=[(0.35, -30.0), (0.60, -8.0), (0.85, 16.0), (0.10, -8.0)],
		elbow=[(0.35, 80.0), (0.60, 80.0), (0.85, 90.0), (0.10, 82.0)],
		arm_out=[(0.35, 14.0), (0.85, 12.0)],
		hand_in=[(0.35, 3.0), (0.60, 6.0), (0.85, 11.0), (0.10, 6.0)],
		lean=12.0, hips_turn=6.0, hips_drop=3.0, chest_turn=2.0, turn_at=0.87, feet_apart=0.10)
CROUCH_FWD = cycle("Verge_Crouch_Fwd", **_CROUCH)
# Backing up crouched: the foot reaches back onto its ball, comes down under
# the body and leaves flat out in front, the steps a little quicker.
CROUCH_BACK = cycle("Verge_Crouch_Back", frames=20, pace=-3.0, down=0.48, land_ahead=-0.46, steps=8,
		hips=[(0.0, 0.655), (0.14, 0.642), (0.30, 0.646), (0.44, 0.660)],
		heel=[(0.0, 58.0), (0.06, 45.0), (0.12, 35.0), (0.18, 27.0), (0.24, 19.0), (0.30, 11.0), (0.36, 5.0), (0.42, 1.0), (0.48, 0.0)],
		thigh=[(0.57, 75.0), (0.66, 61.0), (0.76, 35.0), (0.86, 9.0), (0.94, -6.0)],
		knee=[(0.57, 97.0), (0.66, 114.0), (0.76, 117.0), (0.86, 102.0), (0.94, 82.0)],
		ankle=[(0.57, -14.0), (0.70, -16.0), (0.84, -18.0), (0.94, -22.0)],
		arm=[(0.42, 2.0), (0.67, -10.0), (0.92, -24.0), (0.17, -10.0)],
		elbow=[(0.42, 90.0), (0.67, 86.0), (0.92, 82.0), (0.17, 86.0)],
		arm_out=[(0.42, 13.0), (0.92, 15.0)],
		hand_in=[(0.42, 10.0), (0.67, 6.0), (0.92, 3.0), (0.17, 6.0)],
		lean=12.0, hips_turn=5.0, hips_drop=3.0, chest_turn=2.0, turn_at=0.42, feet_apart=0.11)


def _crouch_strafe(name: str, way: float) -> dict:
	"""Crouched to the left (`way` 1) or the right (-1): the crouched walk
	sent along the travel as a strafe is, the steps shorter and quicker (a
	hip takes the thigh only 30 degrees across the other leg) and the heels
	up sooner (the ankle bends to the side as well)."""
	return _sideways(cycle(name, **dict(_CROUCH, frames=18, down=0.47, land_ahead=0.45,
			heel=[(0.0, 0.0), (0.05, 5.0), (0.12, 14.0), (0.18, 23.0), (0.24, 31.0), (0.30, 37.0), (0.36, 43.0), (0.42, 50.0), (0.47, 59.0)])), way)


def _held(name: str, frames: int, keys: dict, marks: dict = None) -> dict:
	"""A move of the hips, legs and trunk keyed pose by pose (a slide, a
	crouched stand): the game takes only those from it, so the arms hang."""
	hang = {
		"hand": [(0, (0.06, -0.60, -0.10), (0.0, -0.75, -0.66), (0.0, -0.66, 0.75), "linear")],
		"off": [(0, (-0.06, -0.60, -0.10), (0.0, -0.75, -0.66), (0.0, -0.66, 0.75), "linear")],
		"elbow": [(0, (0.10, -0.25, 0.30), "linear")],
		"off_elbow": [(0, (-0.10, -0.25, 0.30), "linear")],
	}
	return {
		"name": name,
		"frames": frames,
		"marks": marks or {},
		"fist": "Sword_Idle",
		"fist_tight": 0.3,
		"mirror_fist": True,
		"knees_follow": True,
		"knee_out": 0.0,
		"absolute_legs": True,
		"base": "Idle_Stand",
		"head_level": True,
		"hands_from_shoulder": True,
		"keyed_elbows": True,
		"arm_reach": 0.98,
		"untwist": STRAFE_UNTWIST,
		"keys": dict(hang, **keys),
	}


# The crouched stand: the left foot flat ahead, the right back on its ball
# with that knee lower, the hips where the crouched walk carries them, and a
# breath in the knees so a waiting body is never frozen.
CROUCH_IDLE = _held("Verge_Crouch_Idle", 90, {
	"hips": [(0, (0.0, 0.626, 0.0)), (45, (0.0, 0.619, -0.004)), (90, (0.0, 0.626, 0.0))],
	"turn": [(0, (0.0, -0.20, 0.0))],
	"pelvis": [(0, (-0.10, 0.04, 0.0))],
	"foot_L": [(0, (-0.125, 0.087, -0.23))],
	"foot_L_turn": [(0, (0.10, 0.0, 0.0))],
	"foot_R": [(0, (0.125, 0.135, 0.27))],
	"foot_R_turn": [(0, (-0.16, 0.75, 0.0))],
	"knee_L": [(0, (-0.16, 0.15, -1.0))],
	"knee_R": [(0, (0.20, 0.0, -1.0))],
})

# The slide, posed from scratch: a runner's hip slide. The library's lay down
# flat on its back, the head at knee height, so the body lay well under its
# own eyes. This one sits: down on the right hip with that leg folded flat
# underneath, its knee out and its shin across under the left knee (the
# pelvis rolls onto that hip, or the thigh would turn out further than a hip
# does), the left leg reaching
# ahead on its heel, and the trunk rolled back only as far as balances it,
# the chest curled forward to see (and shoot) over the feet.
_SAT = {
	"hips": (0.02, 0.185, -0.14),
	"turn": (0.0, 0.50, 0.0),
	"pelvis": (-0.12, 0.30, 0.0),
	"foot_L": (-0.10, 0.105, -0.93),
	"foot_L_way": ((-0.08, 0.86, -0.50), (0.0, 0.50, 0.86)),
	"knee_L": (-0.10, 1.0, -0.15),
	"foot_R": (0.01, 0.085, -0.50),
	"foot_R_way": ((-0.80, -0.10, -0.59), (0.30, 0.55, -0.78)),
	"knee_R": (1.0, 1.0, -0.30),
}


def _slide_keys(rows: list) -> dict:
	"""Keys from whole poses: rows of (frame, what differs from `_SAT`)."""
	keys = {k: [] for k in _SAT}
	for f, change in rows:
		pose = dict(_SAT, **change)
		for k, v in pose.items():
			keys[k].append((f,) + (v if k.endswith("_way") else (v,)) + ("linear",))
	return keys


# Into it: the right foot lets go under the body as the left kicks through,
# the hips drop behind the kick (the eyes are down in an eighth of a second,
# `Actor.crouch_rate`, so the body must be too), touch, and settle.
SLIDE_IN = _held("Verge_Slide_In", 12, _slide_keys([
	(0, {"hips": (0.0, 0.78, -0.02), "turn": (0.0, -0.12, 0.0), "pelvis": (0.0, 0.0, 0.0),
		"foot_L": (-0.09, 0.30, -0.42), "foot_L_way": ((0.0, 0.10, -1.0), (0.0, 1.0, 0.10)), "knee_L": (0.0, 0.3, -1.0),
		"foot_R": (0.09, 0.17, 0.22), "foot_R_way": ((0.0, -0.50, -0.86), (0.0, 0.86, -0.50)), "knee_R": (0.15, 0.1, -1.0)}),
	(2, {"hips": (0.01, 0.56, -0.06), "turn": (0.0, 0.16, 0.0), "pelvis": (-0.05, 0.10, 0.0),
		"foot_L": (-0.09, 0.24, -0.72), "foot_L_way": ((0.0, 0.50, -0.86), (0.0, 0.86, 0.50)), "knee_L": (0.0, 0.6, -0.8),
		"foot_R": (0.09, 0.135, 0.02), "foot_R_way": ((-0.30, -0.45, -0.84), (0.05, 0.85, -0.50)), "knee_R": (0.45, 0.4, -0.85)}),
	(4, {"hips": (0.02, 0.32, -0.11), "turn": (0.0, 0.42, 0.0), "pelvis": (-0.10, 0.22, 0.0),
		"foot_L": (-0.10, 0.17, -0.88), "foot_L_way": ((-0.04, 0.75, -0.66), (0.0, 0.66, 0.75)),
		"foot_R": (0.06, 0.09, -0.28), "foot_R_way": ((-0.60, -0.20, -0.78), (0.20, 0.65, -0.72)), "knee_R": (0.85, 0.8, -0.60)}),
	(6, {"hips": (0.02, 0.18, -0.14), "turn": (0.0, 0.55, 0.0), "foot_L": (-0.10, 0.12, -0.94), "foot_R": (0.02, 0.085, -0.45)}),
	(8, {"hips": (0.02, 0.172, -0.14), "turn": (0.0, 0.54, 0.0)}),
	(12, {}),
]))
# Held: the ground rattles up through the heel and the hip.
SLIDE_HOLD = _held("Verge_Slide", 24, _slide_keys([
	(0, {}),
	(5, {"hips": (0.02, 0.191, -0.14), "turn": (0.0, 0.485, 0.01), "foot_L": (-0.10, 0.113, -0.925)}),
	(10, {"hips": (0.02, 0.183, -0.14), "turn": (0.0, 0.51, 0.0), "foot_L": (-0.102, 0.102, -0.93)}),
	(16, {"hips": (0.02, 0.193, -0.14), "turn": (0.0, 0.49, -0.01), "foot_L": (-0.10, 0.116, -0.925)}),
	(20, {"hips": (0.02, 0.184, -0.14), "turn": (0.0, 0.505, 0.0), "foot_L": (-0.099, 0.104, -0.93)}),
	(24, {}),
]))
# Out of it into a run, a pop-up slide: the left foot catches flat and stays
# where it is while the body's own speed carries it up and over, the folded
# leg swinging through under it into the next stride.
_UP = {"foot_L_way": ((0.0, 0.0, -1.0), (0.0, 1.0, 0.0)), "knee_L": (-0.05, 0.4, -1.0)}
SLIDE_OUT = _held("Verge_Slide_Out", 12, _slide_keys([
	(0, {}),
	(2, dict(_UP, hips=(0.01, 0.29, -0.15), turn=(0.0, 0.16, 0.0), foot_L=(-0.10, 0.09, -0.70),
		foot_L_way=((0.0, 0.25, -0.97), (0.0, 0.97, 0.25)), knee_L=(-0.05, 1.0, -0.5),
		foot_R=(0.05, 0.115, -0.33), foot_R_way=((-0.60, -0.40, -0.70), (0.20, 0.65, -0.72)), knee_R=(0.75, 0.8, -0.70), pelvis=(-0.08, 0.18, 0.0))),
	(4, dict(_UP, hips=(0.0, 0.50, -0.10), turn=(0.0, -0.22, 0.0), pelvis=(-0.03, 0.05, 0.0), foot_L=(-0.10, 0.087, -0.38),
		foot_R=(0.09, 0.15, -0.02), foot_R_way=((-0.15, -0.60, -0.78), (0.05, 0.78, -0.60)), knee_R=(0.30, 0.3, -0.95))),
	(6, dict(_UP, hips=(0.0, 0.71, -0.05), turn=(0.0, -0.34, 0.0), pelvis=(0.0, 0.0, 0.0), foot_L=(-0.09, 0.09, -0.05),
		foot_R=(0.09, 0.28, 0.16), foot_R_way=((0.0, -0.75, -0.66), (0.0, 0.66, -0.75)), knee_R=(0.10, 0.1, -1.0))),
	(8, dict(_UP, hips=(0.0, 0.85, -0.02), turn=(0.0, -0.30, 0.0), pelvis=(0.0, 0.0, 0.0), foot_L=(-0.09, 0.15, 0.26),
		foot_L_way=((0.0, -0.45, -0.89), (0.0, 0.89, -0.45)),
		foot_R=(0.09, 0.38, -0.06), foot_R_way=((0.0, -0.45, -0.89), (0.0, 0.89, -0.45)), knee_R=(0.05, 0.2, -1.0))),
	(10, dict(_UP, hips=(0.0, 0.92, 0.0), turn=(0.0, -0.24, 0.0), pelvis=(0.0, 0.0, 0.0), foot_L=(-0.09, 0.30, 0.46),
		foot_L_way=((0.0, -0.80, -0.60), (0.0, 0.60, -0.80)),
		foot_R=(0.09, 0.36, -0.40), foot_R_way=((0.0, -0.05, -1.0), (0.0, 1.0, -0.05)), knee_R=(0.0, 0.3, -1.0))),
	(12, dict(_UP, hips=(0.0, 0.92, 0.0), turn=(0.0, -0.20, 0.0), pelvis=(0.0, 0.0, 0.0), foot_L=(-0.09, 0.44, 0.44),
		foot_L_way=((0.0, -0.90, -0.42), (0.0, 0.42, -0.90)),
		foot_R=(0.09, 0.20, -0.52), foot_R_way=((0.0, 0.10, -1.0), (0.0, 1.0, 0.10)), knee_R=(0.0, 0.3, -1.0))),
]))


CLIPS = [CROUCH_IDLE, CROUCH_FWD, CROUCH_BACK, _crouch_strafe("Verge_Crouch_Left", 1.0), _crouch_strafe("Verge_Crouch_Right", -1.0),
		SLIDE_IN, SLIDE_HOLD, SLIDE_OUT]
