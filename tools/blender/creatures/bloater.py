"""The bloater's body: a swollen, translucent sac of spores on stubby legs,
veined and studded with lit pustules, spore vents round its crown, a slack
mouth low on its front and tendrils trailing under it.
"""

import math
import random

import ckit

## The height this body is sculpted at (`ckit.at_scale`).
SCULPT_AT = 2.1
from ckit import add


def build(j: dict, kind: str, mats: dict) -> list:
	parts = []
	at = ((j["Chest"][0].z + j["Body"][0].z) * 0.5)
	c = (0, -0.05, at)
	b = ckit.Body()
	ckit.legs(b, j, 1.3, toe=0.13, splay=0.07, hip_in=0.1)
	b.ell(c, (0.66, 0.64, 0.7), "Chest", 0.1)
	b.ell(add(c, (0, 0.05, -0.42)), (0.5, 0.5, 0.32), "Torso", 0.15)  # the sagging belly
	rng = random.Random(11)
	# Lumps and folds where the sac is pulled in by the veins.
	for i in range(9):
		d = (rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.3, 1))
		n = math.sqrt(sum(x * x for x in d))
		d = tuple(x / n for x in d)
		b.ell(add(c, tuple(x * 0.5 for x in d)), (0.26, 0.26, 0.26), "Chest", 0.12)
	# The mouth: a slack, lipped hole low on its front.
	mouth = add(c, (0, -0.6, -0.22))
	b.ell(mouth, (0.2, 0.12, 0.12), "Head", 0.06)
	b.ell(add(mouth, (0, -0.1, 0)), (0.13, 0.1, 0.05), "Head", 0.03, cut=True)
	# Vents round the crown.
	for i in range(4):
		a = i * math.tau / 4 + 0.4
		foot = add(c, (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.6))
		tip = add(foot, (math.cos(a) * 0.08, math.sin(a) * 0.08, 0.18))
		b.cone(foot, tip, 0.1, 0.075, "Chest", 0.06)
		b.ell(tip, (0.05, 0.05, 0.08), "Chest", 0.02, cut=True)
	skin = ckit.flesh(b, kind, mats["hide"], lumps=0.01)
	parts.append(skin)
	# Pustules, half sunk in the sac, glowing.
	for i in range(18):
		d = [rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.5, 1)]
		n = math.sqrt(sum(x * x for x in d))
		d = [x / n for x in d]
		p = ckit.sphere("Pustule", add(c, (d[0] * 0.64, d[1] * 0.62, d[2] * 0.67)), rng.uniform(0.03, 0.06), 20)
		ckit.give(p, mats["glow_soft"])
		parts.append(ckit.rigid(p, "Chest"))
	for i in range(4):
		a = i * math.tau / 4 + 0.4
		tip = add(c, (math.cos(a) * 0.38, math.sin(a) * 0.38, 0.75))
		g = ckit.sphere("VentGlow", tip, 0.045, 12)
		ckit.give(g, mats["glow_soft"])
		parts.append(ckit.rigid(g, "Chest"))
	# Tendrils trailing under it.
	for i in range(7):
		a = i * 1.3
		root = add(c, (math.cos(a) * 0.35, math.sin(a) * 0.35, -0.55))
		pts = [root]
		for k in range(5):
			pts.append(add(pts[-1], (math.cos(a * 2.1 + k) * 0.03, math.sin(a * 1.7 + k) * 0.03, -0.09)))
		t = ckit.tube("Tendril", pts, [0.03, 0.026, 0.02, 0.015, 0.01, 0.004], 8)
		ckit.give(t, mats["hide"])
		parts.append(ckit.rigid(t, "Torso"))
	for s in (1.0, -1.0):
		e = ckit.sphere("Eye", add(mouth, (s * 0.15, -0.06, 0.16)), 0.035)
		ckit.give(e, mats["glow"])
		parts.append(ckit.rigid(e, "Head"))
	parts += ckit.toe_claws(j, mats["bone"], 1.3, 0.13, 0.07)
	return parts
