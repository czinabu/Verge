"""Blocking a clip from whole-body poses, for the sets keyed that way
(`fists.py`, `sword.py`), the way an animator does: a pose says where both
arms, the hips, the chest and both feet are at once, so nothing is left to
drift. The fighting stance the poses are changes to is here too, one for
every set, so the feet stand alike whatever is in the hand.
"""
import math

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
# The same stance with the right foot ahead (a katana's, a knife's): each
# leg does what the other does in the first.
RIGHT_LEAD = {"chest": (0.20, -0.17, 0.0), "hips": HIPS, "foot_L": (-FOOT_R[0], 0.0, FOOT_R[2]), "foot_R": (-FOOT_L[0], 0.0, FOOT_L[2]),
		"foot_L_turn": (0.55, 0.30, 0.0), "foot_R_turn": (0.15, 0.0, 0.0)}
# Channels keyed as (where or which way, ways round..., ease) and not offsets.
HELD = ("hand", "off", "arm", "haft")


def pose(base: dict, **changes) -> dict:
	"""A whole-body pose: `base` with `changes`. Fists, arms and elbows are
	where they are; the chest, pelvis, hips and feet are changes to the
	stance. A fist sent somewhere stops going with the head ("by_head")."""
	sent = {fist + "_by_head": (0.0, 0.0) for fist in ("hand", "off") if fist in changes}
	return dict(base, **dict(sent, **changes))


def placed(chest: tuple, stance: dict, at: tuple, blade: tuple) -> tuple:
	"""A "haft" key from where the fist is and which way the weapon runs as
	seen by the fighter (x right, y up, z back, whatever way the chest is
	turned; the fist from the middle of the shoulders), turned into the
	chest's own frame, which it then rides."""
	yaw, pitch, roll = (a + b for a, b in zip(tuple(chest) + (0.0,) * (3 - len(chest)), stance["chest"]))

	def into(v):
		x, y, z = v
		# The chest's turn taken back out: yaw to the left, then a lean back,
		# then a tip to the right.
		c, s = math.cos(yaw), math.sin(yaw)
		x, z = x * c - z * s, x * s + z * c
		c, s = math.cos(pitch), math.sin(pitch)
		y, z = y * c + z * s, z * c - y * s
		c, s = math.cos(roll), math.sin(roll)
		x, y = x * c - y * s, x * s + y * c
		return (x, y, z)
	return into(at), into(blade)


def turned(chest: tuple, stance: dict, v: tuple) -> tuple:
	"""A way in the chest's own frame turned out into the actor's: the other
	way round from `placed`."""
	yaw, pitch, roll = (a + b for a, b in zip(tuple(chest) + (0.0,) * (3 - len(chest)), stance["chest"]))
	x, y, z = v
	c, s = math.cos(roll), math.sin(roll)
	x, y = x * c + y * s, y * c - x * s
	c, s = math.cos(pitch), math.sin(pitch)
	y, z = y * c - z * s, z * c + y * s
	c, s = math.cos(yaw), math.sin(yaw)
	return (x * c + z * s, y, z * c - x * s)


# The free arm of a one-handed weapon ("free" in a pose: which way the upper
# arm and the forearm go, in the chest's frame, or with `FOE` after them as the
# fighter faces, for a hand held at the foe whatever way the chest is) hangs from a shoulder that the
# blow throws about, so it is swung and not placed: each half is drawn to
# where the pose has it by a spring, the forearm's the looser, so the elbow
# goes first, the hand trails it, runs on a little and comes back. Placed by
# keys it stood still in the air between them while the body turned (Caleb:
# the off hand has to look natural and fluid).
# (How fast each follows, radians a second, and how much of its swing it
# keeps to itself.)
FOE = "foe"
UPPER_SPRING = (27.0, 0.85)
FORE_SPRING = (21.0, 0.62)
# Frames the arm sets out before the pose it goes to, for what it trails by.
FREE_LEAD = 1.6
FREE_SLICES = 6
# The upper arm, and the elbow to the middle of the hand, of the arm the
# keyer scales to each body's (`keyer.ABSOLUTE_ARM`).
FREE_UPPER, FREE_FORE = 0.25, 0.305


def _norm(v) -> tuple:
	far = math.sqrt(sum(c * c for c in v)) or 1.0
	return tuple(c / far for c in v)


def _between(a, b, t: float) -> tuple:
	return tuple(x + (y - x) * t for x, y in zip(a, b))


def _across(v, way) -> tuple:
	"""What of `v` is square to `way`."""
	along = sum(a * b for a, b in zip(v, way))
	return tuple(a - b * along for a, b in zip(v, way))


def _free_arm(poses: list, frames: int, stance: dict, loops: bool) -> dict:
	"""The free arm's tracks, a key a frame, from its shoulder (the spec's
	"off_from_shoulder")."""
	poses = [(p[0], dict(p[1], free=placed(p[1]["chest"], stance, *p[1]["free"][:2])) if len(p[1]["free"]) > 2 else p[1]) + tuple(p[2:])
			for p in poses]
	eases = {"linear": lambda t: t, "in": lambda t: t ** 1.5, "out": lambda t: 1.0 - (1.0 - t) ** 1.5,
			"out2": lambda t: 1.0 - (1.0 - t) ** 2, "inout": lambda t: t * t * (3.0 - 2.0 * t)}

	def asked(frame: float, what: str, part=None) -> tuple:
		for a, b in zip(poses, poses[1:]):
			if frame <= b[0]:
				t = eases[b[2]](max(frame - a[0], 0.0) / (b[0] - a[0]))
				one, two = (p[1][what] if part is None else p[1][what][part] for p in (a, b))
				return _between(tuple(one) + (0.0,) * (3 - len(one)), tuple(two) + (0.0,) * (3 - len(two)), t)
		last = poses[-1][1][what] if part is None else poses[-1][1][what][part]
		return tuple(last) + (0.0,) * (3 - len(last))

	def wanted(frame: float, lead: float) -> list:
		ahead = (frame + lead) % frames if loops else min(frame + lead, frames)
		return [_norm(turned(asked(frame, "chest"), stance, _norm(asked(ahead, "free", part)))) for part in (0, 1)]

	at = wanted(0.0, 0.0)
	going = [(0.0, 0.0, 0.0), (0.0, 0.0, 0.0)]
	shown = []
	for lap in range(2 if loops else 1):
		shown = [list(at)]
		for i in range(frames * FREE_SLICES):
			dt = 1.0 / (30.0 * FREE_SLICES)
			goal = wanted((i + 1) / FREE_SLICES, FREE_LEAD)
			for part, (quick, own) in enumerate((UPPER_SPRING, FORE_SPRING)):
				going[part] = tuple(v + (quick * quick * (g - x) - 2.0 * own * quick * v) * dt
						for v, g, x in zip(going[part], goal[part], at[part]))
				at[part] = _norm(tuple(x + v * dt for x, v in zip(at[part], going[part])))
			if (i + 1) % FREE_SLICES == 0:
				shown.append(list(at))
	# Home exactly by the last frame, where the next clip starts.
	home = shown[0] if loops else wanted(frames, 0.0)
	settle = max(frames * 0.35, 3.0)
	tracks = {"off": [], "off_elbow": [], "off_shoulder": []}
	for frame, (upper, fore) in enumerate(shown):
		t = min(max((frame - frames + settle) / settle, 0.0), 1.0)
		t = t * t * (3.0 - 2.0 * t)
		off_by = [tuple(h - s for h, s in zip(home[part], shown[-1][part])) for part in (0, 1)]
		upper, fore = (_norm(tuple(v + o * t for v, o in zip(way, by))) for way, by in zip((upper, fore), off_by))
		# The way the elbow folds: the thumb is on that side of the forearm.
		fold = _across(fore, upper)
		meant = wanted(frame, 0.0)
		fold = _norm(_between(_across(meant[1], meant[0]), fold, min(math.sqrt(sum(c * c for c in fold)) / 0.35, 1.0)))
		thumb = _norm(_across(tuple(a - 0.9 * b for a, b in zip(fold, upper)), fore))
		elbow = tuple(FREE_UPPER * c for c in upper)
		hand = tuple(e + FREE_FORE * c for e, c in zip(elbow, fore))
		bow = _norm(tuple(a - 0.05 * b for a, b in zip(_across(elbow, _norm(hand)), fold)))
		tracks["off"].append((frame, hand, thumb, fore, "linear"))
		tracks["off_elbow"].append((frame, tuple(h * 0.5 + b * 0.6 for h, b in zip(hand, bow)), "linear"))
		(x, y, z), _ = placed(asked(frame, "chest"), stance, hand, hand)
		tracks["off_shoulder"].append((frame, (min(max((-z - 0.05) * 0.6, -0.22), 0.26), min(max((y + 0.12) * 0.5, -0.03), 0.25), 0.0), "linear"))
	return tracks


def _feet(stance: dict, chest: float, pelvis: float) -> dict:
	"""How the feet pivot under hips turned by a blow: the back one drives up
	on its ball as they come round over the lead one, which pivots as they go
	back the other way."""
	hips = pelvis + chest * HIPS_OF_CHEST
	left_leads = stance["foot_L"][2] < stance["foot_R"][2]
	side = 1.0 if left_leads else -1.0
	over = hips * side
	back = (1.5 * max(over, 0.0) * side, 0.95 * max(over, 0.0) + max(0.4 * min(over, 0.0), -0.25))
	lead = (1.3 * min(over, 0.0) * side, 0.5 * max(-over, 0.0))
	return {"foot_R_turn": back if left_leads else lead, "foot_L_turn": lead if left_leads else back}


def _collar(at: tuple) -> tuple:
	"""How far a shoulder goes with its fist (forward, raised), from where the
	fist is in the chest's frame."""
	return (min(max((-at[2] - 0.15) * 1.0, -0.2), 0.38), min(max((at[1] + 0.05) * 0.7, -0.04), 0.3))


def holding(stance: dict, base, at=None, blade=None, slide=None, **changes) -> dict:
	"""A pose by what the hands hold (`placed`, `haft.py`): the fist `at`, the
	weapon running `blade`'s way out of it, both as the fighter sees them, and
	with both hands on it the off one `slide` metres up it. The feet pivot and
	the shoulders go with it unless said otherwise."""
	out = pose(base or {}, **changes)
	if "chest" in changes or "pelvis" in changes or base is None:
		out.update({k: v for k, v in _feet(stance, out["chest"][0], out["pelvis"][0]).items() if k not in changes})
	if slide is not None:
		out["slide"] = (slide,)
	if at is not None:
		out["haft"] = placed(out["chest"], stance, at, blade)
		(x, y, z), (bx, by, bz) = out["haft"]
		if "shoulder" not in changes:
			out["shoulder"] = _collar((x, y, z))
		if "slide" in out and "off_shoulder" not in changes:
			far = out["slide"][0]
			out["off_shoulder"] = _collar((x + bx * far, y + by * far, z + bz * far))
	return out


def clip(name: str, frames: int, marks: dict, poses: list, stance: dict = STANCE, **more) -> dict:
	"""A clip through `poses`: (frame, pose, ease into it, ease of the arms
	into it when it is another)."""
	keys = {}
	by_head = {}
	for entry in poses:
		frame, at, ease = entry[:3]
		fists = entry[3] if len(entry) > 3 else ease
		for channel, value in at.items():
			if channel == "free":
				continue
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
		legs = (("L", KNEE_L, 0.65 if hips > 0.0 else 0.45), ("R", KNEE_R, 0.25 if hips > 0.0 else 0.55))
		if stance["foot_R"][2] < stance["foot_L"][2]:
			legs = (("R", -KNEE_L, 0.65 if hips < 0.0 else 0.45), ("L", -KNEE_R, 0.25 if hips < 0.0 else 0.55))
		for side, home, with_hips in legs:
			way = home + with_hips * hips + 0.1 * at["foot_%s_turn" % side][0]
			keys.setdefault("knee_%s_way" % side, []).append((frame, (way, 0.0, 0.0), ease))
	spec = {"name": name, "frames": frames, "marks": marks, "keys": keys, "arm_reach": 0.985, "soft_reach": 0.93,
			"keyed_elbows": True, "loose_fist": 1.0, "knees_follow": True, "knee_out": 0.12, "tuck": 0.2,
			"feet_flat": True, "by_head": by_head, "soft_wrist": 8.0, "wrist_most": 20.0, "fit_body": True}
	if "free" in poses[0][1]:
		keys.update(_free_arm(poses, frames, stance, "loop" in marks))
		spec["off_from_shoulder"] = True
	spec.update(more)
	if spec.pop("picks_feet_up", False):
		spec["steps"] = _picked_up(keys, marks.get("hit", marks.get("beat", 0)))
	return spec


# A foot set down more than this far (metres) from where it stood steps there,
# as high as the game's own steps are for as far (`MeleeClips.step_lift`).
STEP_FROM = 0.07


def _picked_up(keys: dict, hit: float) -> dict:
	"""The steps a clip's feet take along the ground, {side: [(from, to,
	height), ...]}, for the keyer to pick them up over. Going in, the foot that
	goes ahead steps and the other stands where it is while the body leaves it.
	Coming home both have to step, and never both at once: the back one comes
	up first, then the front one goes back."""
	steps = {"L": [], "R": []}
	home = {}
	for side in steps:
		track = keys.get("foot_" + side, [])
		out = track[:1]
		for a, b in zip(track, track[1:]):
			far = math.hypot(b[1][0] - a[1][0], b[1][2] - a[1][2])
			if far > STEP_FROM and max(a[1][1], b[1][1]) < 0.02:
				if a[0] >= hit:
					home.setdefault((a[0], b[0]), {})[side] = (a, b, far)
				elif b[1][2] < a[1][2]:
					steps[side].append((a[0], b[0], 0.025 + 0.12 * far))
			out.append(b)
	for (start, end), both in home.items():
		first = max(both, key=lambda side: both[side][0][1][2])
		for side, (a, b, far) in both.items():
			at, to = start, end
			if len(both) == 2:
				at, to = (start, (start + end) / 2.0) if side == first else ((start + end) / 2.0, end)
				track = keys["foot_" + side]
				i = track.index(b)
				track.insert(i, (to, b[1], "inout") if side == first else (at, a[1], "linear"))
				if side == first:
					track[i + 1] = (end, b[1], "linear")
			steps[side].append((at, to, 0.025 + 0.12 * far))
	return steps
