"""The lurker's body: long and flat, made to lie in the black water. A
broad, low trunk under a ridge of scutes, a wide flat skull whose jaw runs
half its length, a lit lure on a stalk over the snout, barbels hanging off
the jaw, fins along the flanks and a heavy tail.
"""

import ckit

## The height this body is sculpted at (`ckit.at_scale`).
SCULPT_AT = 1.4
from ckit import add


def build(j: dict, kind: str, mats: dict) -> list:
	parts = []
	low = j["Body"][0].z * 0.86
	b = ckit.Body()
	ckit.legs(b, j, 1.2, toe=0.15, splay=0.08, hip_in=0.08)
	b.ell((0, 0.05, low), (0.42, 0.8, 0.22), "Torso", 0.12)
	b.ell((0, -0.5, low + 0.01), (0.36, 0.35, 0.17), "Chest", 0.1)
	b.ell((0, 0.0, low - 0.08), (0.34, 0.7, 0.1), "Torso", 0.1)
	tail = [(0, 0.7, low), (0, 1.05, low - 0.02), (0, 1.4, low - 0.05), (0, 1.75, low - 0.08), (0, 2.1, low - 0.1)]
	b.chain(tail, [0.26, 0.19, 0.13, 0.08, 0.025], "Body", 0.06)
	# The tail's flattened paddle.
	b.ell((0, 1.65, low - 0.07), (0.035, 0.42, 0.13), "Body", 0.05)
	at = (0, -0.98, low + 0.04)
	b.chain([(0, -0.7, low + 0.02), at], [0.27, 0.24], "Neck", 0.08)
	b.ell(at, (0.3, 0.32, 0.1), "Head", 0.06)
	b.ell(add(at, (0, -0.18, -0.08)), (0.28, 0.36, 0.06), "Head", 0.05)  # the lower jaw
	b.ell(add(at, (0, -0.22, -0.035)), (0.27, 0.32, 0.012), "Head", 0.01, cut=True)
	b.mirror(lambda s: b.ell(add(at, (s * 0.18, 0.05, 0.08)), (0.06, 0.06, 0.045), "Head", 0.03))  # eye bumps
	# Scutes down the back, two rows.
	for i in range(9):
		for s in (-1.0, 1.0):
			b.ell((s * 0.1, -0.6 + i * 0.2, low + 0.16 - abs(i - 4) * 0.004), (0.06, 0.07, 0.04), "Torso" if i < 6 else "Body", 0.03)
	skin = ckit.flesh(b, kind, mats["hide"])
	parts.append(skin)
	for s in (1.0, -1.0):
		e = ckit.sphere("Eye", add(at, (s * 0.18, 0.02, 0.11)), 0.03)
		ckit.give(e, mats["glow"])
		parts.append(ckit.rigid(e, "Head"))
		for t in range(6):
			tooth = ckit.hook("Tooth", add(at, (s * (0.24 - t * 0.03), -0.12 - t * 0.06, -0.04)), (0, -0.2, -1), 0.045, 0.009, 0.3)
			ckit.give(tooth, mats["bone"])
			parts.append(ckit.rigid(tooth, "Head"))
		# Fins along the flanks.
		for i in range(4):
			f = ckit.sphere("Fin", (s * 0.44, -0.35 + i * 0.28, low - 0.04), 0.11, 16, (1.3, 1.0, 0.08), (0, -s * 0.25, s * 0.3))
			ckit.give(f, mats["fan"])
			parts.append(ckit.rigid(f, "Torso"))
	# The lure: a stalk over the snout, its bulb lit.
	root = add(at, (0, 0.05, 0.09))
	stalk = ckit.hook("LureStalk", root, (0, -0.5, 1.0), 0.5, 0.02, 1.4, bend_axis=(1, 0, 0))
	ckit.give(stalk, mats["hide"])
	parts.append(ckit.rigid(stalk, "Head"))
	lure = ckit.sphere("Lure", tuple(stalk["tip"]), 0.05)
	ckit.give(lure, mats["glow"])
	parts.append(ckit.rigid(lure, "Head"))
	for k in range(4):
		r = add(at, ((k - 1.5) * 0.1, -0.35 + abs(k - 1.5) * 0.06, -0.1))
		bar = ckit.hook("Barbel", r, ((k - 1.5) * 0.3, -0.4, -1), 0.18, 0.012, -0.8, bend_axis=(1, 0, 0))
		ckit.give(bar, mats["hide"])
		parts.append(ckit.rigid(bar, "Head"))
	parts += ckit.toe_claws(j, mats["bone"], 1.2, 0.15, 0.08)
	if kind == "drowned":
		parts += _drowned(at, low, mats)
	return parts


def _drowned(at, low, mats) -> list:
	"""A lurker grown old in the deep: a crown of three more lures, a ridge
	of jagged bony plates down its back, weed hanging in beards from its
	jaw, glowcaps grown on it like barnacles, and roots it dragged down
	with it stuck through its back."""
	import random
	rng = random.Random(67)
	parts = []
	for i in (-1, 1, 0):
		root = add(at, (i * 0.16, 0.12, 0.09))
		stalk = ckit.hook("CrownStalk", root, (i * 0.6, -0.3, 1.0), 0.42, 0.018, 1.0, bend_axis=(1, 0, 0))
		ckit.give(stalk, mats["hide"])
		lure = ckit.sphere("CrownLure", tuple(stalk["tip"]), 0.04)
		ckit.give(lure, mats["glow"])
		parts += [ckit.rigid(stalk, "Head"), ckit.rigid(lure, "Head")]
	for i in range(9):
		y = -0.55 + i * 0.2
		p = ckit.hook("BackPlate", (0, y, low + 0.2), (0, 0.4, 1), 0.2 - abs(i - 4) * 0.015, 0.05, 0.4, segs=6, bend_axis=(1, 0, 0))
		ckit.give(p, mats["bone"])
		parts.append(ckit.rigid(p, "Torso" if y < 0.4 else "Body"))
	for i in range(8):
		root = add(at, (rng.uniform(-0.25, 0.25), rng.uniform(-0.3, 0.05), -0.1))
		w = ckit.hook("Weed", root, (rng.uniform(-0.2, 0.2), 0.1, -1), rng.uniform(0.2, 0.35), 0.015, 0.5)
		ckit.give(w, mats["fan"])
		parts.append(ckit.rigid(w, "Head"))
	for i in range(14):
		c = (rng.uniform(-0.25, 0.25), rng.uniform(-0.6, 0.9), low + 0.21)
		bar = ckit.sphere("Barnacle", c, rng.uniform(0.03, 0.05), 10, (1, 1, 0.6))
		ckit.give(bar, mats["glow_soft"])
		parts.append(ckit.rigid(bar, "Torso" if c[1] < 0.4 else "Body"))
	for i in range(3):
		root = (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.6), low + 0.1)
		pts = [root]
		for k in range(4):
			pts.append(add(pts[-1], (rng.uniform(-0.1, 0.1), rng.uniform(-0.05, 0.1), 0.14)))
		r = ckit.tube("Root", pts, [0.05, 0.04, 0.03, 0.02, 0.006], 8)
		ckit.give(r, mats["fan"])
		parts.append(ckit.rigid(r, "Torso"))
	return parts
