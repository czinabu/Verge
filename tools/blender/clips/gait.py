"""The walk and run cycles (the walk, the slow run, the run, the runs back, the sprint and the strafes), for
`keyer.py`. All but the strafes are posed from scratch (`keyposes.py`);
the strafes are taken from motion capture of real runners.

Hand-keyed cycles never looked like running (Caleb: the arms stayed up at
the chest, the hips turned with the shoulders, and it must look
symmetrical, swing every joint as a runner's does and never read as a
speed walk). So the strafes come from the CMU Graphics Lab Motion Capture
Database (free for commercial use, no credit required; assets/LICENSES.md):
`tools/blender/mocap/gait_cycle.py` averages every stride of a runner's
takes into one table (`mocap/*.json`), the left side made the mirror of
the right half a cycle on. Here the table becomes keys: the ankles and the
hips where the runner had them (scaled to each body's leg), the foot's
heel lift, the pelvis turning and dropping against the chest, and the arms
along the runner's own upper arm and forearm off each body's shoulders, the
fist on along the forearm. `tests/run_form_tests.gd` checks every joint's
swing against a runner's, left against right, and the flight.

Frames at 30 a second, the actor frame (x right, y up, z back). A cycle
starts with the left foot landing; the right foot runs half a cycle
behind. The first and last frames are the same pose, so it loops.
"""
import json
import math
import os

from clips.keyposes import SPRINT_LEG, cycle

WEAPON = ""


## The upper arm's length and the forearm's out to the fist's grip point
## (the forearm, then 0.135 m along the hand), the man's; the keyer scales
## them to each body's arm.
UPPER_ARM = 0.25
FOREARM = 0.375


## How much further forward than the runner's the arms are keyed (radians):
## measured in the game (`tests/run_form_tests.gd`), the trunk's lean and
## settle carried them about 10 deg further back than the capture.
ARM_AHEAD = 0.17
## How far each collarbone turns forward and back with its arm's swing
## (radians a radian): the shoulder joint travels with the arm, as
## `tests/body_unison_tests.gd` asks of real running.
COLLAR = 0.0
## The share of the runner's forearm swing across the body kept.
ACROSS = 0.6

## How near the lowest an ankle gets (metres) counts as the foot down, and
## over how many samples either end of that the foot eases onto the floor.
## The capture's cycle is smoothed to a few harmonics, which rounds the
## time a foot is down into a dip it slides through; `_plant` lays it flat
## on the floor and sends it back at an even pace, so the feet stay put
## (and `Locomotion.measure` reads the pace the runner went).
PLANT = 0.03
PLANT_EASE = 3
## Foot pitch (radians, toe down positive) synced to `_plant`: mild
## dorsiflexion approaching strike, flat mid-stance, controlled toe-off, and
## capped in swing so the ankle stays well inside `JointLimits`.
STRIKE_PITCH = -0.02
MID_PITCH = 0.05
TOE_OFF_PITCH = 0.26
MAX_FOOT_PITCH = 0.56


def _table(name: str, plant: float = PLANT, stance: float = 0.0) -> dict:
	"""A run cycle taken from motion capture (`tools/blender/mocap/gait_cycle.py`),
	its feet planted (`_plant`). `stance` above 0 first retimes the cycle so
	each foot is down that share of it (`_retime`): the faster a runner goes,
	the less of each stride is spent on the ground. The table then says how
	its planted foot travels: "stance_share" of the cycle down, from
	"on_z" ahead of the hips to "off_z" behind them (m)."""
	path = os.path.join(os.path.dirname(__file__), "mocap", name + ".json")
	with open(path) as fh:
		table = json.load(fh)
	if stance > 0.0:
		table = _retime(table, stance, plant)
	for side in ("L", "R"):
		table["ankle_" + side], table["foot_pitch_" + side] = _plant(
			table["ankle_" + side], table["foot_pitch_" + side], plant)
	rows = table["ankle_L"]
	low = min(r[1] for r in rows)
	down = [i for i in range(len(rows)) if rows[i][1] < low + 1e-6]
	start = next(i for i in down if (i - 1) % len(rows) not in down)
	table["stance_share"] = len(down) / len(rows)
	table["on_z"] = rows[start][2]
	table["off_z"] = rows[(start + len(down) - 1) % len(rows)][2]
	return table


def _retime(table: dict, share: float, plant: float = PLANT) -> dict:
	"""`table` with its time bent so each foot is down `share` of the cycle
	rather than the capture's own: the time a foot is down is squeezed (or
	stretched) evenly and the flight between takes up the rest. The bend
	repeats every half cycle, so both feet, the hips and the arms stay in
	step with each other."""
	rows = table["ankle_L"]
	n = len(rows)
	low = min(r[1] for r in rows)
	down = [r[1] < low + plant for r in rows]
	if all(down) or not any(down):
		return table
	start = next(i for i in range(n) if down[i] and not down[i - 1])
	length = 0
	while down[(start + length) % n] and length < n:
		length += 1
	was = length / n
	at = (start / n) % 0.5
	out = dict(table)
	for key, value in table.items():
		if not isinstance(value, list) or len(value) != n:
			continue
		bent = []
		for i in range(n):
			p = i / n
			into = (p - at) % 0.5
			if into < share:
				old = into * was / share
			else:
				old = was + (into - share) * (0.5 - was) / (0.5 - share)
			bent.append(_at(table, key, p - into + old))
		out[key] = [list(b) if isinstance(b, tuple) else b for b in bent]
	return out


def _plant(rows: list, pitches: list, plant: float = PLANT) -> tuple:
	"""An ankle's path round the cycle with the foot flat on the floor while
	it is down (within `plant` of its lowest), going back at an even pace from
	where it landed to where it lifts, eased on and off over `PLANT_EASE`
	samples, with `foot_pitch` synced to strike, flat mid-stance, and
	controlled toe-off."""
	n = len(rows)
	low = min(r[1] for r in rows)
	down = [r[1] < low + plant for r in rows]
	if all(down) or not any(down):
		return rows, pitches
	# The one stretch down, round the loop: from the first down after an up.
	start = next(i for i in range(n) if down[i] and not down[i - 1])
	length = 0
	while down[(start + length) % n] and length < n:
		length += 1
	on = rows[start]
	off = rows[(start + length - 1) % n]
	out = [list(r) for r in rows]
	swing_pitch = []
	for i in range(n):
		p = max(-0.20, min(MAX_FOOT_PITCH, pitches[i]))
		dz = rows[(i + 1) % n][2] - rows[(i - 1) % n][2]
		if dz < 0.0 and rows[i][2] < 0.25:
			fwd_u = max(0.0, min(1.0, (0.25 - rows[i][2]) / 0.45))
			s = fwd_u * fwd_u * (3.0 - 2.0 * fwd_u)
			target = 0.08 * (1.0 - fwd_u) + STRIKE_PITCH * fwd_u
			p = p + (min(p, target) - p) * s
		swing_pitch.append(p)
	out_pitches = list(swing_pitch)
	shift = []
	stance_pitches = []
	for k in range(length):
		u = k / max(length - 1, 1)
		flat = (on[0] + (off[0] - on[0]) * u, low, on[2] + (off[2] - on[2]) * u)
		row = rows[(start + k) % n]
		shift.append([flat[c] - row[c] for c in range(3)])
		if u < 0.25:
			t = u / 0.25
			t = t * t * (3.0 - 2.0 * t)
			stance_pitches.append(STRIKE_PITCH + (MID_PITCH - STRIKE_PITCH) * t)
		elif u <= 0.60:
			stance_pitches.append(MID_PITCH)
		else:
			t = (u - 0.60) / 0.40
			t = t * t * (3.0 - 2.0 * t)
			stance_pitches.append(MID_PITCH + (TOE_OFF_PITCH - MID_PITCH) * t)
	for k in range(-PLANT_EASE, length + PLANT_EASE):
		i = (start + k) % n
		if 0 <= k < length:
			by, w = shift[k], 1.0
			out_pitches[i] = stance_pitches[k]
		else:
			# Either side the foot's shift onto the floor fades out, so it
			# lands and lifts off smoothly.
			by = shift[0] if k < 0 else shift[-1]
			w = 1.0 - (-k if k < 0 else k - length + 1) / (PLANT_EASE + 1)
			w = w * w * (3.0 - 2.0 * w)
			edge_p = STRIKE_PITCH if k < 0 else TOE_OFF_PITCH
			out_pitches[i] = swing_pitch[i] + (edge_p - swing_pitch[i]) * w
		out[i] = [rows[i][c] + by[c] * w for c in range(3)]
	return out, out_pitches


def _at(table: dict, key: str, t: float):
	"""`key` of `table` at cycle share `t`, eased between its samples."""
	rows = table[key]
	n = len(rows)
	x = (t % 1.0) * n
	i = int(x) % n
	j = (i + 1) % n
	u = x - int(x)
	a, b = rows[i], rows[j]
	if isinstance(a, list):
		return tuple(a[c] + (b[c] - a[c]) * u for c in range(len(a)))
	return a + (b - a) * u


def _unit(v: tuple) -> tuple:
	length = math.sqrt(sum(c * c for c in v)) or 1.0
	return tuple(c / length for c in v)


def _angle(a, b) -> float:
	"""The angle (radians) between two directions."""
	a, b = _unit(tuple(a)), _unit(tuple(b))
	return math.acos(max(-1.0, min(1.0, sum(a[c] * b[c] for c in range(3)))))


def _bend_to(up: tuple, fore: tuple, share: float, bend: float) -> tuple:
	"""`fore` turned in its plane with `up` by `share` of the way from its
	angle off `up` to `bend` (radians)."""
	d = sum(up[c] * fore[c] for c in range(3))
	perp = tuple(fore[c] - d * up[c] for c in range(3))
	if math.sqrt(sum(c * c for c in perp)) < 1e-6:
		return fore
	perp = _unit(perp)
	angle = _angle(up, fore)
	angle += (bend - angle) * share
	return _unit(tuple(math.cos(angle) * up[c] + math.sin(angle) * perp[c] for c in range(3)))


def _lean(v: tuple, lean: float) -> tuple:
	"""`v`, kept against an upright trunk, turned with the trunk leaning
	forward by `lean` (radians)."""
	c, s = math.cos(lean), math.sin(lean)
	return (v[0], v[1] * c + v[2] * s, -v[1] * s + v[2] * c)


def _from_mocap(name: str, table: dict, frames: int, lean: float, stride: float = 1.0, lift: float = 1.0,
		arm_swing: float = 1.0, twist: float = 1.0, bounce: float = 1.0, chest: float = 1.0,
		arm_ahead: float = ARM_AHEAD, across: float = ACROSS, elbow_keep: float = 0.0,
		collar: float = COLLAR, tuck: float = 1.0, hips_up: float = 0.0, pelvis: float = 1.0,
		sway: float = 1.0, stride_ahead: float = 1.0, stride_behind: float = 1.0,
		knee_drive: float = 0.0, hips_ahead: float = 0.0, arm_out: float = 0.0,
		elbow_open: float = 0.0, back_open: float = 0.0, pace: float = 0.0,
		ahead_share: float = 0.42, trail: float = 0.25) -> dict:
	"""A cycle keyed from a motion-capture `table`: the ankles, hips, pelvis
	and chest where the runner had them, the arms hung off each body's own
	shoulders along the runner's upper arm and forearm (kept against the
	trunk, so they lean with it). `stride` and `lift`
	stretch the feet's path ahead and behind and up off the ground,
	`arm_swing` the arms' swing about their average, `twist` the pelvis's
	and chest's turn, `chest` the chest's alone (0 holds it square over the
	turning hips) and `bounce` the hips' rise and fall, each about the
	capture's own (1). `arm_ahead` (radians) carries the arms that much
	further forward than the runner's, against the game's own lean and
	settle, which ride them back. `elbow_keep` holds each elbow that share of
	the way to its average bend (a sprinter's elbows open and close less
	than a jogger's; at the sprint's quick cadence the runner's whole bend
	whipped the hand round faster than `tests/hold_steady_tests.gd` allows).
	`collar` turns each collarbone forward and back with its arm's swing
	(radians a radian of swing), as a runner's shoulders go with the arms.
	`tuck` scales how far each upper arm points out to its side, and
	`hips_up` (m) carries the hips that much higher than the runner's, and
	`pelvis` scales the pelvis's own turn and drop against the chest, and
	`sway` the hips' shift side to side.

	`pace` (m/s) keys the cycle at the speed the game plays it: while a foot
	is down it goes back under the hips at that speed (so far in the time
	`frames` and the table's stance give it), landing `ahead_share` of that
	way ahead of the hips and leaving the rest behind them. Past where it
	leaves the ground the foot trails on only `trail` of the capture's way,
	so a long stride never drags the leg out straight behind."""
	on_z, off_z = table["on_z"], table["off_z"]
	z_ahead = z_behind = 1.0
	if pace > 0.0:
		sweep = pace * table["stance_share"] * frames / 30.0
		z_ahead = sweep * ahead_share / -on_z
		z_behind = sweep * (1.0 - ahead_share) / off_z
	keys = {"foot_L": [], "foot_R": [], "foot_L_turn": [], "foot_R_turn": [], "hips": [], "turn": [],
			"pelvis": [], "hand": [], "off": [], "elbow": [], "off_elbow": [], "shoulder": [], "off_shoulder": []}
	mean = {}
	for k in ("upper_L", "upper_R", "fore_L", "fore_R", "hips"):
		rows = table[k]
		mean[k] = tuple(sum(r[c] for r in rows) / len(rows) for c in range(3))
	bend = {}
	for side in ("L", "R"):
		rows = list(zip(table["upper_" + side], table["fore_" + side]))
		bend[side] = sum(_angle(u, f) for u, f in rows) / len(rows)
	# Keys run a few frames past either end, round the loop, since the keyer
	# samples the trunk and the elbows a frame or two ahead and behind.
	for f in range(-PAD, frames + 1 + PAD):
		t = f / frames
		hx, hy, hz = _at(table, "hips", t)
		my = mean["hips"][1]
		mx = mean["hips"][0]
		for side in ("L", "R"):
			x, y, z = _at(table, "ankle_" + side, t)
			floor = SPRINT_FLOOR
			x += WIDEN * (-1.0 if side == "L" else 1.0)
			if pace > 0.0:
				z = z * z_ahead if z < 0.0 else (z * z_behind if z <= off_z else off_z * z_behind + (z - off_z) * trail)
			z_scale = stride * (stride_ahead if z < 0.0 else stride_behind)
			drive = knee_drive * max(0.0, y - floor)
			fy = floor + (y - floor) * lift
			fz = z * z_scale - drive
			pitch = _at(table, "foot_pitch_" + side, t)
			if pace > 0.0:
				# A long stride leaves the foot far behind the hips while it
				# is still down: the heel comes up with the leg's lean (the
				# foot rolling onto its ball), so the ankle never folds past
				# what an ankle does (`JointLimits`), and the ankle rises
				# with the heel, the ball staying on the floor.
				hip_y = my + (hy - my) * bounce + hips_up
				shin = _shin_lean(fz - (hz - hips_ahead), hip_y - HIP_DROP - fy)
				roll = max(shin - ANKLE_FOLD, pitch)
				if roll > pitch:
					# On the floor the heel only comes up once the foot is
					# behind the hips (the push off); under them it stays
					# flat, the ankle folding as a runner's does in the
					# middle of a step.
					near = max(0.0, 1.0 - (fy - floor) / 0.12)
					behind = max(0.0, min(1.0, (fz - (hz - hips_ahead)) / HEEL_UP_BEHIND))
					behind = behind * behind * (3.0 - 2.0 * behind)
					roll = pitch + (roll - pitch) * (behind * near + 1.0 - near)
					fy += BALL * math.sin(min(roll, 0.9) - max(pitch, 0.0)) * near
					pitch = roll
			keys["foot_" + side].append((f, (x, fy, fz), "linear"))
			keys["foot_" + side + "_turn"].append((f, (0.0, pitch, 0.0), "linear"))
		keys["hips"].append((f, (mx + (hx - mx) * sway, my + (hy - my) * bounce + hips_up, hz - hips_ahead), "linear"))
		chest_yaw = _at(table, "chest_yaw", t) * twist * chest
		keys["turn"].append((f, (chest_yaw, -lean, 0.0), "linear"))
		keys["pelvis"].append((f, ((_at(table, "pelvis_yaw", t) * twist - chest_yaw * 0.25) * pelvis, PELVIS_ROLL * _at(table, "pelvis_roll", t) * pelvis, 0.0), "linear"))
		for key, side in (("hand", "R"), ("off", "L")):
			up = _at(table, "upper_" + side, t)
			# The arm's swing ahead of its average (radians), the collarbone
			# going with it.
			ahead = math.asin(max(-1.0, min(1.0, -_unit(up)[2]))) - math.asin(max(-1.0, min(1.0, -_unit(mean["upper_" + side])[2])))
			keys["shoulder" if key == "hand" else "off_shoulder"].append((f, (ahead * arm_swing * collar, 0.0, 0.0), "linear"))
			fore = _at(table, "fore_" + side, t)
			# The swing stretched about the arm's average lie.
			up = _lean(_unit(tuple(mean["upper_" + side][c] + (up[c] - mean["upper_" + side][c]) * arm_swing
					for c in range(3))), lean - arm_ahead)
			fore = _lean(_unit(tuple(mean["fore_" + side][c] + (fore[c] - mean["fore_" + side][c]) * arm_swing
					for c in range(3))), lean - arm_ahead)
			if tuck != 1.0:
				outward = -1.0 if side == "L" else 1.0
				if up[0] * outward > 0.0:
					up = _unit((up[0] * tuck, up[1], up[2]))
			if arm_out > 0.0:
				outward = -1.0 if side == "L" else 1.0
				up = _unit((up[0] + outward * arm_out, up[1], up[2]))
			if elbow_keep > 0.0:
				fore = _bend_to(up, fore, elbow_keep, bend[side])
			if elbow_open > 0.0 or back_open > 0.0:
				back_share = max(0.0, min(1.0, (up[2] + 0.15) / 0.65))
				want_bend = max(math.radians(70.0), min(math.radians(136.0),
						_angle(up, fore) - elbow_open - back_open * back_share))
				fore = _bend_to(up, fore, 1.0, want_bend)
			# Across the body less than the runner (a bare runner's fists
			# cross toward the middle; here they would cross into a vest).
			inward = -1.0 if side == "R" else 1.0
			if fore[0] * inward > 0.0:
				fore = _unit((fore[0] * across, fore[1], fore[2]))
			elbow = tuple(UPPER_ARM * c for c in up)
			fist = tuple(elbow[c] + FOREARM * fore[c] for c in range(3))
			# The fist's frame as in `_arm`: the hand on along the forearm,
			# the knuckles ahead and down off it.
			back = tuple(-c for c in up)
			d = sum(back[c] * fore[c] for c in range(3))
			p = _unit(tuple(back[c] - d * fore[c] for c in range(3)))
			thumb = tuple(0.85 * fore[c] + 0.53 * p[c] for c in range(3))
			knuckles = tuple(0.53 * fore[c] - 0.85 * p[c] for c in range(3))
			keys[key].append((f, fist, thumb, knuckles, "linear"))
			wrist = tuple(elbow[c] + 0.24 * fore[c] for c in range(3))
			out = _unit(tuple(elbow[c] - 0.5 * wrist[c] for c in range(3)))
			outward = -1.0 if side == "L" else 1.0
			keys["elbow" if key == "hand" else "off_elbow"].append((f, (
					elbow[0] + 0.3 * out[0] + outward * arm_out * 0.25,
					elbow[1] + 0.3 * out[1],
					elbow[2] + 0.3 * out[2]), "linear"))
	return {
		"name": name,
		"frames": frames,
		# The pace it is keyed at (m/s), for `Locomotion` to play it by: read
		# off the feet instead, the few frames a foot is down at this speed
		# are mostly its landing and its push, and it reads a third slow.
		"marks": {"pace": pace} if pace > 0.0 else {},
		# Both fists the square stand's half-closed hands, curled tight
		# alike (a blade's grip on one and a mirrored copy on the other set
		# the two wrists apart).
		"fist": "Sword_Idle",
		"fist_tight": 0.48,
		"mirror_fist": True,
		"knees_follow": True,
		"knee_out": 0.0,
		"absolute_legs": True,
		# The square stand under it, not the pack's staggered idle: its turned
		# pelvis set the hips askew over the feet.
		"base": "Idle_Stand",
		"head_level": True,
		"hands_from_shoulder": True,
		"keyed_elbows": True,
		"arm_reach": 0.95,
		"soft_reach": 0.88,
		"soft_wrist": 20.0,
		"keys": keys,
	}


## Keyed at a `pace`: how far the shin may lean ahead over a flat foot
## (radians) before the heel lifts with it, and how
## far the ankle sits behind the ball of the foot it rolls onto (m).
ANKLE_FOLD = 0.4
BALL = 0.11
## How far behind the hips (m) a foot on the floor is before its heel is
## all the way up with the shin.
HEEL_UP_BEHIND = 0.3
## The thigh's and the shin's length and how far under the hips' height the
## hip joints sit (m, the man's), for reading the shin's lean off a key.
THIGH = 0.45
SHIN = 0.438
HIP_DROP = 0.06


def _shin_lean(back: float, down: float) -> float:
	"""How far the shin leans from upright (radians, its foot end back) with
	the ankle `back` behind the hip joint and `down` under it, the knee
	bending forward: the angle the foot turns toe-down to stay square on the
	shin."""
	reach = min(max(math.hypot(back, down), 0.05), THIGH + SHIN - 0.001)
	line = math.atan2(back, down)
	at_hip = math.acos(max(-1.0, min(1.0, (THIGH * THIGH + reach * reach - SHIN * SHIN) / (2.0 * THIGH * reach))))
	thigh = line - at_hip
	knee = (THIGH * math.sin(thigh), THIGH * math.cos(thigh))
	return math.atan2(back - knee[0], down - knee[1])


## How much wider apart than the runner's the feet land (m, each): the
## runner set them almost on one line, which on the game's broader hips
## crossed the legs and turned the knees in over the feet.
WIDEN = 0.05
## Frames keyed past each end of a cycle.
PAD = 4
## The ankle's height standing (m): a foot lifted further (`lift`) rises
## from here.
SPRINT_FLOOR = 0.125
## The keyer's pelvis roll against the capture's (the right hip up).
PELVIS_ROLL = -1.0


## A strafe (`_sideways`): how far the hips, the knees and the feet turn
## into the travel (radians, a quarter turn being all the way), and how far
## the trunk tips into it. The hips stop short of what a waist turns with
## the chest still on the aim; the feet come nearly the rest of the way.
STRAFE_HIPS = 0.87
STRAFE_KNEES = 1.1
STRAFE_FEET = 1.2
STRAFE_TIP = 0.07
## How much wider apart than the run's the feet pass (m, each): seen from
## the front they pass one ahead of the other, so they need the room.
STRAFE_WIDEN = 0.035
## The hips' turn is given back over the whole spine, the lower back most.
STRAFE_UNTWIST = [("Abdomen", 0.38), ("Torso", 0.34), ("Chest", 0.28)]


def _sideways(spec: dict, way: float) -> dict:
	"""A run cycle keyed ahead (`_from_mocap`) made a strafe: the feet's and
	the hips' path turned to the left (`way` 1) or the right (-1), the hips,
	knees and feet turned most of the way after it, the chest kept ahead."""
	keys = spec["keys"]

	def turned(p: tuple) -> tuple:
		return (p[2] * way, p[1], -p[0] * way)

	for side in ("L", "R"):
		out = STRAFE_WIDEN * (-1.0 if side == "L" else 1.0)
		foot = keys["foot_" + side]
		keys["foot_" + side] = [(f, turned((p[0] + out, p[1], p[2])), e) for f, p, e in foot]
		turn = keys["foot_" + side + "_turn"]
		keys["foot_" + side + "_turn"] = [(f, (STRAFE_FEET * way, p[1], p[2]), e) for f, p, e in turn]
	keys["hips"] = [(f, turned(p), e) for f, p, e in keys["hips"]]
	keys["turn"] = [(f, (p[0], p[1], -STRAFE_TIP * way), e) for f, p, e in keys["turn"]]
	keys["pelvis"] = [(f, (p[0] + STRAFE_HIPS * way, p[1], p[2]), e) for f, p, e in keys["pelvis"]]
	spec["untwist"] = STRAFE_UNTWIST
	spec["knee_yaw"] = STRAFE_KNEES * way
	# Which way it goes and which way its legs face (radians to the left),
	# for `Locomotion`.
	spec["marks"].update({"heading": math.pi / 2.0 * way, "legs_yaw": STRAFE_KNEES * way})
	return spec


# The game runs fast (`Actor.walk_speed` 6 m/s, `sprint_speed` 9.5), and a
# body's shape changes with its speed, not only its tempo: a jogger's cycle
# played faster looks like a jogger in a hurry, never a runner (Caleb: the
# jog and run look completely off). So each cycle is keyed at the pace the
# game plays it (`pace`), from the faster of the two captures, with the
# cadence, the time on the ground and the form of a runner going that fast.
# `Locomotion.measure` then reads that pace off the clip and plays it at
# its own speed with its own stride.

# The run, at 6 m/s, posed from scratch as the sprint below is. The one
# before it was a 4.2 m/s runner's capture bent to this speed: it ran sitting
# down, the knees never straighter than 32 degrees and the thigh pushing only
# 13 back. This one is a runner's key poses at 6 m/s: three and a third
# steps a second, each foot down a little over an eighth of a second, the
# knee bent about 20 degrees landing and 45 under the body, the thigh pushing
# well back and driving up less than a sprinter's, the heel coming up behind
# the knee, and the hands swinging from the hip pocket to the chest. It rides
# tall: lower, with the hands held up in front, it looked like the old jog.
# The shoulders turn as far as they do with the hands free; the game keeps
# less of it with a gun in them (`Locomotion.run_chest_held`).
_RUN = dict(frames=18, pace=6.0, down=0.225, land_ahead=0.385,
		hips=[(0.0, 0.926), (0.10, 0.912), (0.225, 0.924), (0.36, 0.962)],
		heel=[(0.0, 0.0), (0.08, 2.0), (0.145, 18.0), (0.225, 56.0)],
		thigh=[(0.30, -26.0), (0.39, -11.0), (0.50, 20.0), (0.62, 49.0), (0.72, 58.0), (0.81, 53.0), (0.92, 37.0)],
		knee=[(0.305, 46.0), (0.38, 79.0), (0.455, 104.0), (0.535, 117.0), (0.63, 106.0), (0.72, 80.0), (0.82, 48.0), (0.92, 25.0)],
		ankle=[(0.30, 12.0), (0.48, 4.0), (0.72, -2.0), (0.83, 0.0), (0.92, 5.0)],
		arm=[(0.24, -53.0), (0.49, -9.0), (0.74, 33.0), (0.99, -9.0)],
		elbow=[(0.24, 109.0), (0.47, 98.0), (0.74, 108.0), (0.98, 92.0)],
		arm_out=[(0.24, 18.0), (0.74, 13.0)],
		hand_in=[(0.24, 2.0), (0.49, 7.0), (0.74, 20.0), (0.99, 7.0)],
		lean=10.0, hips_turn=8.0, hips_drop=4.0, chest_turn=11.0, turn_at=0.76, feet_apart=0.075, hand_trail=0.016)
RUN = cycle("Verge_Run", **_RUN)
# The run with a gun up: the same legs, under the library's gun hold. The
# library's own run ("Run_Shoot") was keyed at 2.8 m/s, played over twice as
# fast with its stride stretched, and swung the chest 27 degrees each way
# under a gun that has to stay on its aim; here the chest and the arms keep
# where they stand in it on average and `sway` of their swing.
RUN_GUN = dict(cycle("Verge_Run_Gun", **_RUN), upper_from={"clip": "Run_Shoot", "lands": 0.43, "sway": 0.25})
# The slow run, at 3.3 m/s: a gun aimed down its sights, a crate in the arms
# and most patrols go about this fast. Before it the 6 m/s run played at half
# its speed, bounding along in slow motion. A runner this slow takes 2.7 steps
# a second and has a foot down a third of the stride; the thigh drives half
# as high as at 6 m/s, the heel stays under the knee and the arms only rock.
_JOG = dict(frames=22, pace=3.3, down=0.33, land_ahead=0.36, steps=8,
		hips=[(0.0, 0.927), (0.12, 0.906), (0.30, 0.900), (0.42, 0.942)],
		heel=[(0.0, -4.0), (0.05, 0.0), (0.14, 1.0), (0.23, 16.0), (0.33, 52.0)],
		thigh=[(0.40, -19.0), (0.50, -4.0), (0.60, 14.0), (0.71, 31.0), (0.81, 39.0), (0.91, 34.0)],
		knee=[(0.40, 54.0), (0.48, 78.0), (0.56, 92.0), (0.64, 90.0), (0.74, 72.0), (0.84, 43.0), (0.93, 22.0)],
		ankle=[(0.40, 10.0), (0.55, 3.0), (0.75, 0.0), (0.88, 1.0)],
		arm=[(0.31, -36.0), (0.56, -11.0), (0.81, 12.0), (0.06, -11.0)],
		elbow=[(0.31, 86.0), (0.56, 87.0), (0.81, 99.0), (0.06, 92.0)],
		arm_out=[(0.31, 15.0), (0.81, 12.0)],
		hand_in=[(0.31, 3.0), (0.56, 6.0), (0.81, 11.0), (0.06, 6.0)],
		lean=7.0, hips_turn=5.0, hips_drop=3.0, chest_turn=3.0, turn_at=0.83, feet_apart=0.08)
JOG = cycle("Verge_Jog", **_JOG)
JOG_GUN = dict(cycle("Verge_Jog_Gun", **_JOG), upper_from={"clip": "Run_Shoot", "lands": 0.43, "sway": 0.2})
# The walk, at 1.5 m/s: two steps a second, each foot down three fifths of the
# stride, so there is always one on the ground and for a moment both. It lands
# on its heel with the toes up and the leg nearly straight, the body rides
# highest over the standing leg, and the arms hang and swing from the
# shoulder with the elbows barely bent. The library's was keyed at under 1 m/s.
_WALK = dict(frames=30, pace=1.5, down=0.60, land_ahead=0.485, steps=12,
		hips=[(0.05, 0.917), (0.15, 0.942), (0.29, 0.960), (0.42, 0.940)],
		heel=[(0.0, -18.0), (0.04, -8.0), (0.08, 0.0), (0.32, 0.0), (0.42, 12.0), (0.52, 38.0), (0.60, 64.0)],
		thigh=[(0.67, 3.0), (0.75, 17.0), (0.84, 26.0), (0.93, 27.0)],
		knee=[(0.67, 58.0), (0.74, 61.0), (0.82, 43.0), (0.90, 18.0), (0.96, 9.0)],
		ankle=[(0.68, 8.0), (0.76, 1.0), (0.86, -2.0), (0.95, -1.0)],
		arm=[(0.47, -23.0), (0.72, -4.0), (0.97, 17.0), (0.22, -4.0)],
		elbow=[(0.47, 18.0), (0.72, 25.0), (0.97, 36.0), (0.22, 28.0)],
		arm_out=[(0.47, 11.0), (0.97, 9.0)],
		hand_in=[(0.47, 0.0), (0.72, 3.0), (0.97, 9.0), (0.22, 3.0)],
		lean=3.0, hips_turn=5.0, hips_drop=3.5, chest_turn=3.0, turn_at=0.97, feet_apart=0.07, closed=0.3)
WALK = cycle("Verge_Walk", **_WALK)
WALK_GUN = dict(cycle("Verge_Walk_Gun", **_WALK), upper_from={"clip": "Run_Shoot", "lands": 0.43, "sway": 0.12})
# The run backward, at 6 m/s, posed from scratch. The library's was a trot
# keyed at 3.9 m/s and played half as fast again with long steps: bolt upright
# and lunging, the legs split wide fore and aft. Running backward is not a run
# in reverse: the steps are quicker and shorter, the body sits a little and
# leans over its toes so it does not topple, the foot reaches back and lands
# on its ball with the knee bent, comes down flat under the body and pushes
# off out in front, and the thigh never swings far behind.
_BACK = dict(frames=16, pace=-6.0, down=0.27, land_ahead=-0.40,
		hips=[(0.0, 0.872), (0.12, 0.858), (0.27, 0.872), (0.39, 0.898)],
		heel=[(0.0, 46.0), (0.06, 24.0), (0.13, 6.0), (0.20, 0.0), (0.27, 0.0)],
		thigh=[(0.35, 43.0), (0.47, 36.0), (0.60, 17.0), (0.74, -6.0), (0.86, -18.0), (0.94, -16.0)],
		knee=[(0.35, 50.0), (0.47, 80.0), (0.60, 97.0), (0.74, 88.0), (0.86, 62.0), (0.94, 45.0)],
		ankle=[(0.35, 2.0), (0.47, 8.0), (0.65, 10.0), (0.85, 3.0)],
		arm=[(0.33, 4.0), (0.58, -13.0), (0.83, -32.0), (0.08, -13.0)],
		elbow=[(0.33, 102.0), (0.58, 96.0), (0.83, 90.0), (0.08, 96.0)],
		arm_out=[(0.33, 15.0), (0.83, 18.0)],
		hand_in=[(0.33, 14.0), (0.58, 8.0), (0.83, 4.0), (0.08, 8.0)],
		lean=13.0, hips_turn=5.0, hips_drop=3.0, chest_turn=3.0, turn_at=0.33, feet_apart=0.09)
BACK = cycle("Verge_Back", **_BACK)
BACK_GUN = dict(cycle("Verge_Back_Gun", **_BACK), upper_from={"clip": "Run_Shoot", "lands": 0.43, "sway": 0.2})
# Backing up at 3.3 m/s, a gun aimed down its sights: the same, with shorter,
# lower steps and a foot down two fifths of the stride.
_BACK_SLOW = dict(frames=20, pace=-3.3, down=0.40, land_ahead=-0.42, steps=8,
		hips=[(0.0, 0.884), (0.14, 0.876), (0.30, 0.882), (0.44, 0.896)],
		heel=[(0.0, 40.0), (0.07, 20.0), (0.16, 4.0), (0.24, 0.0), (0.40, 0.0)],
		thigh=[(0.48, 33.0), (0.58, 25.0), (0.68, 11.0), (0.79, -5.0), (0.89, -14.0)],
		knee=[(0.48, 50.0), (0.58, 70.0), (0.68, 77.0), (0.79, 68.0), (0.89, 50.0)],
		ankle=[(0.48, 0.0), (0.60, 5.0), (0.75, 7.0), (0.89, 2.0)],
		arm=[(0.42, 0.0), (0.67, -11.0), (0.92, -24.0), (0.17, -11.0)],
		elbow=[(0.42, 92.0), (0.67, 87.0), (0.92, 82.0), (0.17, 87.0)],
		arm_out=[(0.42, 13.0), (0.92, 15.0)],
		hand_in=[(0.42, 10.0), (0.67, 6.0), (0.92, 3.0), (0.17, 6.0)],
		lean=9.0, hips_turn=4.0, hips_drop=3.0, chest_turn=2.0, turn_at=0.42, feet_apart=0.09)
BACK_SLOW = cycle("Verge_Back_Slow", **_BACK_SLOW)
BACK_SLOW_GUN = dict(cycle("Verge_Back_Slow_Gun", **_BACK_SLOW), upper_from={"clip": "Run_Shoot", "lands": 0.43, "sway": 0.15})
# The sprint, at 9.5 m/s, posed from scratch (Caleb: strip it and make our
# own so it looks normal). The one before it was the run's capture (a 4.2 m/s
# runner) bent to this speed: hunched 23 degrees over, its elbows never came
# ahead of the body and its knees hardly lifted. This one is a sprinter's key
# poses (`keyposes.py`), with a real sprint's numbers: 4.3 steps a second,
# each foot down a tenth of a second and landing just ahead of the hips, the
# knee bent about 20 to 25 degrees landing and pushing off and folded under
# the seat between, the thigh driven well up; the trunk tall (the game leans
# it), the hands pumping from the hip pocket to the height of the shoulder.
# What the game makes of it is in docs/systems/bodies-and-animation.md.
SPRINT = cycle("Verge_Sprint", frames=14, pace=9.5, down=0.20, land_ahead=0.40,
		hips=[(0.0, 0.935), (0.09, 0.922), (0.20, 0.915), (0.34, 0.955)],
		heel=[(0.0, 0.0), (0.07, 4.0), (0.13, 26.0), (0.20, 60.0)],
		thigh=[(0.27, -30.0), (0.36, -19.0), (0.50, 14.0), (0.61, 50.0), (0.72, 74.0), (0.80, 71.0), (0.90, 47.0)],
		knee=[(0.27, 40.0), (0.34, 72.0), (0.42, 106.0), (0.50, 126.0), (0.61, 120.0), (0.72, 93.0), (0.80, 62.0), (0.90, 30.0), (0.955, 24.0)],
		ankle=[(0.32, 12.0), (0.50, 2.0), (0.72, -5.0), (0.90, 3.0)],
		arm=[(0.24, -54.0), (0.49, -5.0), (0.74, 44.0), (0.99, -5.0)],
		elbow=[(0.24, 105.0), (0.47, 92.0), (0.74, 110.0), (0.98, 82.0)],
		arm_out=[(0.24, 16.0), (0.74, 12.0)],
		hand_in=[(0.24, 2.0), (0.49, 6.0), (0.74, 18.0), (0.99, 6.0)],
		lean=6.0, hips_turn=8.0, hips_drop=3.0, chest_turn=11.0, turn_at=0.76, feet_apart=0.08, leg=SPRINT_LEG, hand_trail=0.016)


# The strafes, at 6 m/s. Nobody shuffles sideways that fast: the hips turn
# most of the way into the travel and the legs run, passing each other as a
# runner's do, while the chest stays on the aim over them. The library's
# strafe was a side shuffle at 1.5 m/s with the hips turned away from the
# travel, played over twice as fast with the stride stretched 1.7 times: the
# legs trailed the body and toppled it. So each is the same capture as the
# run, its feet sent along the travel (`_sideways`), a little quicker and
# shorter in the step than the run, the trunk upright.
STRAFE_TABLE = _table("cmu_run", plant=0.030, stance=0.24)


def _strafe(name: str, way: float) -> dict:
	"""The strafe to the left (`way` 1) or the right (-1)."""
	return _sideways(_from_mocap(name, STRAFE_TABLE, 16, lean=0.06, pace=6.0,
			lift=0.95, knee_drive=0.10, hips_up=-0.02,
			arm_swing=0.8, arm_ahead=0.14, arm_out=0.12, across=0.5,
			elbow_keep=0.5, elbow_open=0.05, twist=0.7, chest=0.5,
			bounce=0.8, pelvis=0.8, sway=0.5, ahead_share=0.5, trail=0.15), way)


CLIPS = [RUN, RUN_GUN, JOG, JOG_GUN, WALK, WALK_GUN, BACK, BACK_GUN, BACK_SLOW, BACK_SLOW_GUN, SPRINT, _strafe("Verge_Strafe_L", 1.0), _strafe("Verge_Strafe_R", -1.0)]
