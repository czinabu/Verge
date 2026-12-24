"""Blocking a clip from whole-body poses, for the sets keyed that way
(`fists.py`, `sword.py`), the way an animator does: a pose says where both
arms, the hips, the chest and both feet are at once, so nothing is left to
drift. The fighting stance the poses are changes to is here too, one for
every set, so the feet stand alike whatever is in the hand.
"""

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

STANCE = {"chest": CHEST, "hips": HIPS, "foot_L": FOOT_L, "foot_R": FOOT_R, "foot_L_turn": FOOT_L_TURN,
		"foot_R_turn": FOOT_R_TURN}
# Channels keyed as (where or which way, ways round..., ease) and not offsets.
HELD = ("hand", "off", "arm")


def pose(base: dict, **changes) -> dict:
	"""A whole-body pose: `base` with `changes`. Fists, arms and elbows are
	where they are; the chest, pelvis, hips and feet are changes to the
	stance. A fist sent somewhere stops going with the head ("by_head")."""
	sent = {fist + "_by_head": (0.0, 0.0) for fist in ("hand", "off") if fist in changes}
	return dict(base, **dict(sent, **changes))


def clip(name: str, frames: int, marks: dict, poses: list, stance: dict = STANCE, **more) -> dict:
	"""A clip through `poses`: (frame, pose, ease into it, ease of the arms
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
			if channel in HELD:
				keys.setdefault(channel, []).append((frame,) + tuple(value) + (fists,))
				continue
			value = tuple(value) + (0.0,) * (3 - len(value))
			value = tuple(a + b for a, b in zip(value, stance.get(channel, (0.0, 0.0, 0.0))))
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
			"keyed_elbows": True, "loose_fist": 1.0, "knees_follow": True, "knee_out": 0.12, "tuck": 0.2,
			"feet_flat": True, "by_head": by_head, "soft_wrist": 8.0, "wrist_most": 20.0, "fit_body": True}
	spec.update(more)
	return spec
