"""Poses the hands of a clip keyed by what they hold ("haft" keys): where the
weapon hand's fist is, which way the weapon runs out of it, and for a weapon
in both hands how far along it the off hand closes. The keys never say how a
hand is turned: that is worked out here over the whole clip at once, the way
a real pair of arms would settle it, so both hands stay on the handle, the
wrists stay straight, the forearms are never wrung and through a cut the edge
leads the way the point goes.

Each hand is free in two ways: the fist rolled about the handle, and the elbow
swung about the line from the shoulder to the wrist. Both are found by the
cheapest path through the clip's frames (Viterbi), so neither ever jumps.
"""
import math

import numpy as np

## The rolls and elbow swings tried, degrees.
ROLLS = np.radians(np.arange(0, 360, 6))
SWINGS = np.radians(np.array([-90, -75, -60, -45, -30, -15, 0, 15, 30, 45, 60, 75, 90]))
## How far a hand may be bent off its forearm before it costs a lot, and how
## far a forearm may be turned from thumb up, degrees.
BEND = 42.0
TWIST = 78.0
## What a degree off the edge's lead costs in a cut against a degree of wrist.
EDGE = 2.0
## What changing the roll or the elbow from frame to frame costs.
ROLL_EVEN = 0.045
SWING_EVEN = 0.05
## The most of an arm's length a hand on a handle is from its shoulder.
REACH = 0.965
## Which way the elbows hang (the chest's frame: x right, y up, z back).
ELBOWS = {"R": (0.62, -0.75, 0.25), "L": (-0.85, -0.50, -0.05)}


## What an arm in the trunk costs: nothing till it presses this deep (m), then
## the square of how many times `TRUNK_DEEP` it goes further.
TRUNK_SLACK = 0.005
TRUNK_DEEP = 0.022
## How far a fist's middle stands off the body (m): the fist and the wrist behind it.
FIST_ROOM = 0.115


class Trunk:
	"""The body's outline round the chest, as the game learns it
	(`WeaponArm.learn_trunk`, the same slices and bins), so the arms are
	posed clear of it here and the game's own clearing has nothing left to
	do: it only swings the elbows out, and through a long windup it winged
	them. Points are in the chest bone's frame (y up the spine), metres."""
	LOW, HIGH, BAND, BINS = -0.62, 0.30, 0.06, 24
	ARM = 0.045
	UPPER_AT, FORE_AT = (0.55, 0.75, 1.0), (0.35, 0.7)

	def __init__(self, body: np.ndarray, arms: list):
		"""`body` the trunk's own vertices and `arms` [(shoulder, elbow,
		wrist)...], all at rest."""
		self.slices = int(math.ceil((self.HIGH - self.LOW) / self.BAND))
		out = np.zeros((self.slices, self.BINS))
		at, turn, far = self._where(body)
		keep = (at >= 0) & (at < self.slices)
		np.maximum.at(out, (at[keep], turn[keep]), far[keep])
		# The arms hang clear at rest, whatever a shoulder's own bulk says.
		for shoulder, elbow, wrist in arms:
			points = [shoulder + (elbow - shoulder) * t for t in (0.4, 0.55, 0.7, 0.85, 1.0)] \
					+ [elbow + (wrist - elbow) * t for t in (0.35, 0.7, 1.0)]
			at, turn, far = self._where(np.array(points))
			for i, b, f in zip(at, turn, far):
				if 0 <= i < self.slices:
					for k in (-1, 0, 1):
						out[i, (b + k) % self.BINS] = min(out[i, (b + k) % self.BINS], max(f - self.ARM, 0.0))
		self.out = out

	def _where(self, p: np.ndarray) -> tuple:
		at = np.floor((p[..., 1] - self.LOW) / self.BAND).astype(int)
		turn = np.floor((np.arctan2(p[..., 2], p[..., 0]) + math.pi) / math.tau * self.BINS).astype(int) % self.BINS
		return at, turn, np.hypot(p[..., 0], p[..., 2])

	def _reach(self, p: np.ndarray) -> tuple:
		"""How far the outline reaches at each point, eased from the middle of
		one bin to the next (`WeaponArm._between`), 0 where it is empty, and
		how far out the point is."""
		at, _, far = self._where(p)
		turn = (np.arctan2(p[..., 2], p[..., 0]) + math.pi) / math.tau * self.BINS - 0.5
		low = np.floor(turn).astype(int)
		inside = (at >= 0) & (at < self.slices)
		row = np.clip(at, 0, self.slices - 1)
		a, b = self.out[row, low % self.BINS], self.out[row, (low + 1) % self.BINS]
		out = np.where((a > 0.0) & (b > 0.0), a + (b - a) * (turn - low), np.maximum(a, b))
		return np.where(inside, out, 0.0), far

	def off(self, p: np.ndarray, room: float) -> np.ndarray:
		"""How far (m) each point is short of `room` clear of the outline."""
		out, far = self._reach(p)
		return np.where(out > 0.0, np.maximum(out + room - far, 0.0), 0.0)

	def depth(self, shoulder: np.ndarray, elbow: np.ndarray, wrist: np.ndarray) -> np.ndarray:
		"""How deep the deepest point of an arm goes in, below 0 clear."""
		worst = np.full(elbow.shape[:-1], -1.0)
		for points in [shoulder + (elbow - shoulder) * t for t in self.UPPER_AT] + [elbow + (wrist - elbow) * t for t in self.FORE_AT]:
			out, far = self._reach(points)
			worst = np.maximum(worst, np.where(out > 0.0, out + self.ARM - far, -1.0))
		return worst


def _unit(v, axis=-1):
	return v / np.maximum(np.linalg.norm(v, axis=axis, keepdims=True), 1e-9)


def _about(v, axis, angle):
	"""`v` turned `angle` about the unit `axis` (all broadcast)."""
	c, s = np.cos(angle)[..., None], np.sin(angle)[..., None]
	return v * c + np.cross(axis, v) * s + axis * np.sum(axis * v, axis=-1, keepdims=True) * (1.0 - c)


def _path(cost: np.ndarray, step: np.ndarray, even: float) -> np.ndarray:
	"""The cheapest way through `cost` (frames, choices), a change between
	choices costing `even` times its square, `step` the change in degrees."""
	change = even * step ** 2
	best = cost[0].copy()
	came = np.zeros(cost.shape, dtype=int)
	for i in range(1, len(cost)):
		total = best[:, None] + change
		came[i] = np.argmin(total, axis=0)
		best = total[came[i], np.arange(cost.shape[1])] + cost[i]
	out = np.zeros(len(cost), dtype=int)
	out[-1] = int(np.argmin(best))
	for i in range(len(cost) - 1, 0, -1):
		out[i - 1] = came[i][out[i]]
	return out


def _smooth(a: np.ndarray, rounds: int = 3) -> np.ndarray:
	for _ in range(rounds):
		a = np.concatenate([a[:1], (a[:-2] + 2.0 * a[1:-1] + a[2:]) * 0.25, a[-1:]])
	return a


def frames_along(blade: np.ndarray, start: np.ndarray) -> np.ndarray:
	"""A way across the blade for every frame, carried along with it without
	turning about it (what a roll is measured from)."""
	out = [_unit(start - blade[0] * start.dot(blade[0]))]
	for i in range(1, len(blade)):
		v = out[-1] - blade[i] * out[-1].dot(blade[i])
		out.append(_unit(v))
	return np.array(out)


def reachable(hold: np.ndarray, blade: np.ndarray, hands: list) -> np.ndarray:
	"""How far the held thing must move for every hand to reach it: `hands` is
	[(shoulders, how far along the blade, the most its fist is from its
	shoulder)...]."""
	move = np.zeros_like(hold)
	for _ in range(40):
		for shoulder, along, most in hands:
			to = hold + move + blade * along[:, None] - shoulder
			far = np.linalg.norm(to, axis=1)
			over = np.maximum(far - most, 0.0)
			move -= _unit(to) * (over * 0.6)[:, None]
	return move


def held_off(hold: np.ndarray, blade: np.ndarray, alongs: list, trunk: Trunk, chest: np.ndarray) -> np.ndarray:
	"""How far the held thing must move forward for its fists (`alongs` how
	far along the blade each is) to stand `FIST_ROOM` off the body: a hilt
	keyed at the belly has its wrists inside it."""
	onto = np.linalg.inv(chest)[:, :3, :3]
	ahead = _unit(onto[:, :, 2])
	move = np.zeros(len(hold))
	for _ in range(12):
		short = np.zeros(len(hold))
		for along in alongs:
			fist = hold + ahead * move[:, None] + blade * along[:, None]
			short = np.maximum(short, trunk.off(np.einsum("nij,nj->ni", chest[:, :3, :3], fist) + chest[:, :3, 3], FIST_ROOM))
		move += short * 0.6
	return ahead * _smooth(move)[:, None]


def solve(side: str, shoulder: np.ndarray, fist: np.ndarray, blade: np.ndarray, hint: np.ndarray, upper: float, fore: float,
		grip: np.ndarray, way=None, sign: float = 1.0, trunk=None, chest=None) -> dict:
	"""One arm over a clip. `shoulder`, `fist` and `hint` (which way its elbow
	hangs) are places and ways a frame, `grip` the fist's frame in the wrist's
	(4x4: x across, y the knuckles' way, z along the handle), `way` how the
	edge should face a frame with how much that counts (n, 4), or None, and
	`sign` whether it is the knuckles (1) or the back of the fist (-1) that
	lead. `trunk` is what the arm keeps out of, on `chest` (its frame's
	inverse for every frame, n, 4, 4). Returns the wrists' turns and places, the elbows' and what it cost."""
	n = len(fist)
	across = frames_along(blade, np.array([0.3, -1.0, 0.2]))
	turn_in = grip[:3, :3].T
	# The hand's length, the line across its knuckles, and the wrist, all in
	# the fist's frame.
	hand_in = turn_in @ np.array([0.0, 1.0, 0.0])
	wrist_in = -turn_in @ grip[:3, 3]
	y = _about(across[:, None, :], blade[:, None, :], np.broadcast_to(ROLLS, (n, len(ROLLS))))
	z = np.broadcast_to(blade[:, None, :], y.shape)
	x = np.cross(y, z)
	turned = np.stack([x, y, z], axis=-1)
	wrist = fist[:, None, :] + turned @ wrist_in
	hand = turned @ hand_in
	to = wrist - shoulder[:, None, :]
	far = np.linalg.norm(to, axis=-1)
	line = _unit(to)
	reach = np.minimum(far, (upper + fore) * 0.995)
	along = (upper ** 2 - fore ** 2 + reach ** 2) / (2.0 * np.maximum(reach, 1e-6))
	out = np.sqrt(np.maximum(upper ** 2 - along ** 2, 0.0))
	hang = hint[:, None, :] - line * np.sum(hint[:, None, :] * line, axis=-1, keepdims=True)
	hang = _unit(hang)
	rest_along = math.degrees(math.asin(max(-1.0, min(1.0, hand_in[2]))))
	costs, elbows = [], []

	def into_chest(p):
		return np.einsum("nij,n...j->n...i", chest[:, :3, :3], p) + chest[:, :3, 3].reshape((n,) + (1,) * (p.ndim - 2) + (3,))

	if trunk is not None:
		shoulder_in, wrist_in_chest = into_chest(shoulder[:, None, :]), into_chest(wrist)
	for swing in SWINGS:
		bow = _about(hang, line, np.full(far.shape, swing))
		elbow = shoulder[:, None, :] + line * along[..., None] + bow * out[..., None]
		fore_way = _unit(wrist - elbow)
		bend = np.degrees(np.arccos(np.clip(np.sum(fore_way * hand, axis=-1), -1.0, 1.0)))
		# The thumb (up the handle) from the way the elbow folds.
		fold = _unit(-bow + fore_way * np.sum(bow * fore_way, axis=-1, keepdims=True))
		thumb = _unit(z - fore_way * np.sum(z * fore_way, axis=-1, keepdims=True))
		twist = np.degrees(np.arccos(np.clip(np.sum(fold * thumb, axis=-1), -1.0, 1.0)))
		bent = np.clip(out / upper * 1.6, 0.25, 1.0)
		# A wrist gives most toward the little finger, which is what lays a
		# weapon out along the forearm, and least toward the thumb.
		out_along = np.degrees(np.arcsin(np.clip(np.sum(fore_way * z, axis=-1), -1.0, 1.0))) - rest_along
		most = np.where(out_along > 0.0, BEND, 0.7 * BEND)
		cost = (bend / np.where(out_along > 0.0, 45.0, 30.0)) ** 2 + 4.0 * (np.maximum(bend - most, 0.0) / 10.0) ** 2
		cost = cost + bent * 3.0 * (np.maximum(twist - TWIST, 0.0) / 20.0) ** 2
		cost = cost + (np.degrees(swing) / 45.0) ** 2 * 0.5 * np.clip(out / upper * 2.0, 0.3, 1.0)
		cost = cost + 60.0 * np.maximum(far / (upper + fore) - 0.985, 0.0) * 10.0
		if trunk is not None:
			deep = trunk.depth(shoulder_in, into_chest(elbow), wrist_in_chest)
			press = np.maximum(deep - TRUNK_SLACK, 0.0) / TRUNK_DEEP
			# (Square at first and then even, so an arm that can't be clear
			# doesn't give up everything else for a centimetre; and a cut's
			# edge comes first, the few frames it is on its way.)
			cost = cost + press ** 2 / (1.0 + press / 3.0) * (1.0 if way is None else 1.0 - 0.75 * way[:, None, 3])
		costs.append(cost)
		elbows.append(elbow)
	costs = np.stack(costs, axis=-1)
	least = np.min(costs, axis=-1)
	if way is not None:
		lead = np.sum(y * sign * way[:, None, :3], axis=-1)
		off = np.degrees(np.arccos(np.clip(lead, -1.0, 1.0)))
		least = least + way[:, None, 3] * EDGE * (np.maximum(off - 10.0, 0.0) / 20.0) ** 2
	step = np.degrees(np.abs((ROLLS[:, None] - ROLLS[None, :] + math.pi) % (2.0 * math.pi) - math.pi))
	rolls = _path(least, step, ROLL_EVEN)
	at = np.arange(n)
	swings = _path(costs[at, rolls], np.abs(np.degrees(SWINGS[:, None] - SWINGS[None, :])), SWING_EVEN)
	price = float(np.sum(least[at, rolls]))
	# Between the choices tried: both evened out over neighbouring frames.
	roll = _smooth(np.unwrap(ROLLS[rolls]))
	swing = _smooth(SWINGS[swings])
	y = _about(across, blade, roll)
	turned = np.stack([np.cross(y, blade), y, blade], axis=-1)
	wrist = fist + turned @ wrist_in
	to = wrist - shoulder
	far = np.linalg.norm(to, axis=-1)
	line = _unit(to)
	reach = np.minimum(far, (upper + fore) * 0.995)
	along = (upper ** 2 - fore ** 2 + reach ** 2) / (2.0 * reach)
	out = np.sqrt(np.maximum(upper ** 2 - along ** 2, 0.0))
	hang = _unit(hint - line * np.sum(hint * line, axis=-1, keepdims=True))
	elbow = shoulder + line * along[:, None] + _about(hang, line, swing) * out[:, None]
	hand = turned @ hand_in
	bend = np.degrees(np.arccos(np.clip(np.sum(_unit(wrist - elbow) * hand, axis=-1), -1.0, 1.0)))
	report = {"wrist_bend": round(float(bend.max()), 0), "at": int(bend.argmax()), "straightest": round(float((far / (upper + fore)).max()), 3),
			"folded": round(float((far / (upper + fore)).min()), 2)}
	if trunk is not None:
		deep = trunk.depth(into_chest(shoulder), into_chest(elbow), into_chest(wrist))
		report["in_trunk_cm"] = {int(i): round(float(deep[i]) * 100.0, 1) for i in np.nonzero(deep > 0.02)[0]}
	if way is not None:
		off = np.degrees(np.arccos(np.clip(np.sum(y * sign * way[:, :3], axis=-1), -1.0, 1.0)))
		cut = way[:, 3] > 0.5
		report["edge_off"] = {int(i): int(off[i]) for i in np.nonzero(cut)[0]}
	return {"turn": turned @ turn_in, "wrist": wrist, "elbow": elbow, "price": price, "report": report}


def edge_ways(hold: np.ndarray, blade: np.ndarray, tip: float, cut, marks: dict) -> np.ndarray:
	"""Which way the edge should face each frame (across the blade, the way
	its point goes) and how much it counts: all of it through the cut, the
	more the faster it goes."""
	n = len(hold)
	at = hold + blade * tip
	ways = np.zeros((n, 4))
	first, last = cut
	goes = np.zeros_like(at)
	goes[1:-1] = (at[2:] - at[:-2]) * 0.5
	goes[0], goes[-1] = at[1] - at[0], at[-1] - at[-2]
	for i in range(n):
		v = goes[i] - blade[i] * goes[i].dot(blade[i])
		speed = np.linalg.norm(v)
		if speed < 1e-5:
			continue
		ways[i, :3] = v / speed
		if first <= i <= last:
			ways[i, 3] = min(speed / 0.06, 1.0)
	return ways
