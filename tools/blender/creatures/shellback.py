"""The shellback's body: a broad, low grazer under a plated dome, its head
low before it with a hooked beak and tusks, heavy legs under the skirt of
the shell, and its soft rear (the weak spot) a pale, glowing hide between
the back plates. Moss and fungal caps grow on an old shell.
"""

import math
import random

import ckit
from ckit import add, lerp


def build(j: dict, kind: str, mats: dict) -> list:
	parts = []
	mid = j["Body"][0].z * 0.82
	top = mid + 0.16
	# The body under the shell: a barrel of muscle, a thick neck.
	b = ckit.Body()
	ckit.legs(b, j, 1.45, toe=0.12, splay=0.07, hip_in=0.1)
	b.ell((0, 0.0, mid), (0.5, 0.75, 0.3), "Torso", 0.1)
	b.ell((0, -0.7, mid - 0.04), (0.3, 0.3, 0.24), "Chest", 0.1)
	neck = [(0, -0.75, mid - 0.02), (0, -0.92, mid - 0.04)]
	b.chain(neck, [0.24, 0.2], "Neck", 0.08)
	at = (0, -1.05, mid - 0.04)
	b.ell(at, (0.27, 0.24, 0.19), "Head", 0.06)
	b.ell(add(at, (0, 0.02, 0.1)), (0.3, 0.18, 0.08), "Head", 0.05)  # the brow
	b.mirror(lambda s: b.ell(add(at, (s * 0.16, -0.08, 0.04)), (0.06, 0.06, 0.05), "Head", 0.02, cut=True))
	b.ell(add(at, (0, -0.1, -0.09)), (0.2, 0.17, 0.09), "Head", 0.05)  # the chin
	# Shoulders under the front of the shell.
	b.mirror(lambda s: b.ell((s * 0.38, -0.55, mid - 0.05), (0.16, 0.2, 0.2), "Chest", 0.08))
	# The soft rear, swelling out under the back of the shell.
	b.ell((0, 0.72, mid + 0.02), (0.36, 0.22, 0.26), "Body", 0.08)
	skin = ckit.flesh(b, kind, mats["hide"])
	parts.append(skin)
	# The shell: a dome of plates over a flared skirt, one hard mesh.
	sh = ckit.Body()
	sh.ell((0, 0.0, top), (0.75, 0.95, 0.47), "Torso", 0.05)
	sh.ell((0, 0.0, mid + 0.02), (0.8, 1.0, 0.14), "Torso", 0.12)
	# A keel down the middle.
	sh.ell((0, -0.1, top + 0.42), (0.12, 0.7, 0.08), "Torso", 0.15)
	# Cut the soft rear's window out of the back of the shell.
	sh.ell((0, 0.92, mid + 0.04), (0.33, 0.25, 0.24), "Torso", 0.04, cut=True)
	sh.ell((0, 0.0, mid - 0.12), (0.7, 0.92, 0.18), "Torso", 0.05, cut=True)
	shell = ckit.flesh(sh, kind + "_shell", mats["plate"], lumps=0.004)
	ckit.scutes(shell, 3.2, 0.12, 0.02, 4.0)
	ckit.smooth(shell, 1, 0.5)
	parts.append(shell)
	soft = ckit.sphere("SoftRear", (0, 0.86, mid + 0.02), 0.25, 24, (1.2, 0.55, 0.9))
	ckit.give(soft, mats["soft"])
	parts.append(ckit.rigid(soft, "Body"))
	# Beak, tusks and eyes.
	beak = ckit.hook("Beak", add(at, (0, -0.2, 0.02)), (0, -0.6, -0.8), 0.2, 0.08, 1.4, segs=10, bend_axis=(1, 0, 0))
	ckit.give(beak, mats["bone"])
	parts.append(ckit.rigid(beak, "Head"))
	for s in (1.0, -1.0):
		t = ckit.hook("Tusk", add(at, (s * 0.16, -0.15, -0.06)), (s * 0.3, -1, 0.1), 0.26, 0.035, 0.9,
				bend_axis=(0, 0, s))
		ckit.give(t, mats["bone"])
		parts.append(ckit.rigid(t, "Head"))
		e = ckit.sphere("Eye", add(at, (s * 0.16, -0.08, 0.04)), 0.035)
		ckit.give(e, mats["glow"])
		parts.append(ckit.rigid(e, "Head"))
	parts += ckit.toe_claws(j, mats["bone"], 1.45, 0.12, 0.07)
	if kind == "elder":
		# Grown huge and old: a ram of horn over the brow and great horns
		# sweeping back.
		ram = ckit.sphere("Ram", add(at, (0, -0.12, 0.12)), 0.22, 20, (1.25, 0.9, 0.5), (0.3, 0, 0))
		ckit.give(ram, mats["bone"])
		parts.append(ckit.rigid(ram, "Head"))
		for s in (1.0, -1.0):
			h = ckit.hook("Horn", add(at, (s * 0.2, 0.02, 0.1)), (s * 0.8, 0.9, 0.25), 0.6, 0.08, 1.5, segs=10,
					bend_axis=(0, -s * 0.3, -s))
			ckit.give(h, mats["bone"])
			parts.append(ckit.rigid(h, "Head"))
	# What grows on an old shell: moss in the seams and fungal caps.
	rng = random.Random(17)
	for i in range(30 if kind == "elder" else 16):
		px = rng.uniform(-0.6, 0.6)
		pz = rng.uniform(-0.75, 0.7)
		up = 0.47 * math.sqrt(max(0.0, 1.0 - (px / 0.75) ** 2 - (pz / 0.95) ** 2))
		spot = (px, pz, top + up)
		if i < (14 if kind == "elder" else 10):
			for k in range(6):
				at2 = add(spot, (rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), -0.01))
				m = ckit.sphere("Moss", at2, rng.uniform(0.03, 0.05), 10, (1.0, 1.0, 0.6))
				ckit.give(m, mats["moss"])
				parts.append(ckit.rigid(m, "Torso"))
			continue
		tall = rng.uniform(0.1, 0.2)
		stem = ckit.tube("CapStem", [spot, add(spot, (0, 0, tall))], [0.02, 0.016], 8)
		ckit.give(stem, mats["bone"])
		cap = ckit.sphere("Cap", add(spot, (0, 0, tall)), 0.075, 16, (1.0, 1.0, 0.4))
		ckit.give(cap, mats["cap"])
		parts += [ckit.rigid(stem, "Torso"), ckit.rigid(cap, "Torso")]
	return parts
