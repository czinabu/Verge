"""The brood keeper's body: a hunched giant of the stalkers' kind, its back
heaped with lit egg sacs under a skin of membrane, long arms ending in
hooks that reach near the ground, feeding tendrils trailing from under its
belly and a short, heavy tail.
"""

import math
import random

import ckit
from ckit import add, aligned, lerp

## The height this body is sculpted at (`ckit.at_scale`).
SCULPT_AT = 2.4


def build(j: dict, kind: str, mats: dict) -> list:
	parts = []
	b = ckit.Body()
	ckit.legs(b, j, 1.55, toe=0.2, splay=0.09, hip_in=0.16)
	# The trunk, sloping up to a great hump over the shoulders.
	b.ell((0, 0.1, 1.48), (0.42, 0.5, 0.36), "Body", 0.15)
	b.ell((0, -0.35, 1.62), (0.5, 0.55, 0.45), "Torso", 0.18, ckit.rot_xyz(x=-0.35))
	b.ell((0, -0.72, 1.78), (0.48, 0.38, 0.4), "Chest", 0.16)
	b.ell((0, -0.4, 1.32), (0.36, 0.5, 0.26), "Torso", 0.15)  # the belly
	b.chain([(0, 0.4, 1.46), (0, 0.85, 1.3), (0, 1.25, 1.1), (0, 1.55, 0.95)], [0.3, 0.2, 0.12, 0.04], "Body", 0.08)
	# The neck, thrust forward and down from the hump, and the head.
	b.chain([(0, -0.9, 1.75), (0, -1.12, 1.66), (0, -1.28, 1.6)], [0.26, 0.2, 0.17], ["Chest", "Neck"], 0.08)
	skull = (0, -1.38, 1.6)
	b.ell(skull, (0.19, 0.24, 0.17), "Head", 0.06)
	b.cone((0, -1.45, 1.6), (0, -1.68, 1.55), 0.13, 0.07, "Head", 0.06)
	b.cone((0, -1.36, 1.5), (0, -1.64, 1.46), 0.1, 0.05, "Head", 0.04)
	b.ell((0, -1.55, 1.515), (0.11, 0.16, 0.016), "Head", 0.012, cut=True)
	b.mirror(lambda s: b.ell((s * 0.1, -1.42, 1.69), (0.06, 0.13, 0.04), "Head", 0.04))  # brow ridges
	# Arms: heavy shoulders, long forearms reaching down.
	def arm(s):
		shoulder = (s * 0.48, -0.72, 1.72)
		elbow = (s * 0.66, -1.0, 1.2)
		wrist = (s * 0.56, -1.22, 0.62)
		b.ell(lerp(shoulder, elbow, 0.4), (0.15, 0.15, 0.3), "Chest", 0.1, aligned(shoulder, elbow))
		b.cone(shoulder, elbow, 0.15, 0.1, "Chest", 0.08)
		b.cone(elbow, wrist, 0.1, 0.07, "Chest", 0.05)
		b.ell(lerp(elbow, wrist, 0.3), (0.09, 0.09, 0.2), "Chest", 0.05, aligned(elbow, wrist))
		b.ell(add(wrist, (0, -0.02, -0.04)), (0.08, 0.09, 0.07), "Chest", 0.03)
	b.mirror(arm)
	skin = ckit.flesh(b, kind, mats["hide"], step=0.01, lumps=0.008)
	parts.append(skin)
	rng = random.Random(23)
	# The eggs heaped on its back, each lit from inside, and the membrane
	# drawn over them, the eggs swelling through it.
	for i in range(18):
		at = (rng.uniform(-0.32, 0.32), rng.uniform(-0.75, 0.2), 0.0)
		top = 1.66 + 0.4 * math.sqrt(max(0.0, 1.0 - (at[0] / 0.52) ** 2 - ((at[1] + 0.3) / 0.62) ** 2))
		r = rng.uniform(0.07, 0.12)
		egg = ckit.sphere("Egg", (at[0], at[1], top + r * 0.3), r, 18, (1.0, 1.1, 0.9))
		ckit.give(egg, mats["weak"])
		parts.append(ckit.rigid(egg, "Torso" if at[1] > -0.5 else "Chest"))
	# Spines along the hump's front edge.
	for i in range(5):
		x = (i - 2) * 0.16
		sp = ckit.hook("Spine", (x, -0.85, 2.02 - abs(i - 2) * 0.04), (x * 0.5, 0.3, 1), 0.3 - abs(i - 2) * 0.04, 0.045, 0.5,
				bend_axis=(1, 0, 0))
		ckit.give(sp, mats["bone"])
		parts.append(ckit.rigid(sp, "Chest"))
	for s in (1.0, -1.0):
		# Two pairs of eyes.
		for e in range(2):
			eye = ckit.sphere("Eye", (s * (0.1 + e * 0.06), -1.55 + e * 0.05, 1.65 + e * 0.04), 0.03)
			ckit.give(eye, mats["glow"])
			parts.append(ckit.rigid(eye, "Head"))
		for t in range(6):
			y = -1.5 - t * 0.03
			tooth = ckit.hook("Tooth", (s * (0.08 - t * 0.007), y, 1.53), (0, -0.2, -1), 0.05 - t * 0.003, 0.01, 0.4)
			ckit.give(tooth, mats["bone"])
			parts.append(ckit.rigid(tooth, "Head"))
		# The hooks: three long curved talons on each hand.
		wrist = (s * 0.56, -1.26, 0.58)
		for c in (-1, 0, 1):
			hk = ckit.hook("Hook", add(wrist, (c * 0.04, -0.02, 0)), (c * 0.15, -0.5, -0.9), 0.32, 0.03, 1.6, bend_axis=(1, 0, 0))
			ckit.give(hk, mats["bone"])
			parts.append(ckit.rigid(hk, "Chest"))
	# Feeding tendrils trailing from under its belly.
	for i in range(7):
		a = i * 0.9
		root = (math.cos(a) * 0.22, -0.4 + math.sin(a) * 0.25, 1.12)
		pts = [root]
		for k in range(5):
			pts.append(add(pts[-1], (math.cos(a * 2.1 + k) * 0.04, 0.02, -0.1)))
		t = ckit.tube("Tendril", pts, [0.04, 0.034, 0.026, 0.018, 0.01, 0.004], 8)
		ckit.give(t, mats["hide"])
		parts.append(ckit.rigid(t, "Torso"))
	parts += ckit.toe_claws(j, mats["bone"], 1.55, 0.2, 0.09)
	if kind == "brood_mother":
		parts += _brood_mother(mats, rng)
	return parts


def _brood_mother(mats: dict, rng) -> list:
	"""A keeper grown old and huge: a swollen abdomen of lit eggs dragged
	behind her, and old roots grown out of her back."""
	parts = []
	b = ckit.Body()
	b.ell((0, 0.75, 1.25), (0.55, 0.75, 0.5), "Body", 0.2)
	b.ell((0, 1.25, 1.05), (0.4, 0.45, 0.36), "Body", 0.15)
	sac = ckit.flesh(b, "abdomen", mats["hide"], step=0.012, lumps=0.012)
	parts.append(sac)
	for i in range(30):
		d = [rng.uniform(-1, 1), rng.uniform(-0.2, 1), rng.uniform(-0.3, 1)]
		n = math.sqrt(sum(x * x for x in d)) or 1.0
		c = (d[0] / n * 0.55, 0.75 + d[1] / n * 0.75, 1.25 + d[2] / n * 0.5)
		egg = ckit.sphere("Egg", c, rng.uniform(0.07, 0.11), 14)
		ckit.give(egg, mats["weak"])
		parts.append(ckit.rigid(egg, "Body"))
	for i in range(5):
		root = (rng.uniform(-0.3, 0.3), rng.uniform(-0.5, 0.3), 1.95)
		pts = [root]
		for k in range(5):
			pts.append(add(pts[-1], (rng.uniform(-0.08, 0.08), 0.06 + rng.uniform(0, 0.08), 0.12 - k * 0.02)))
		r = ckit.tube("Root", pts, [0.06, 0.05, 0.04, 0.03, 0.02, 0.008], 8)
		ckit.give(r, mats["fan"])
		parts.append(ckit.rigid(r, "Torso"))
	return parts
