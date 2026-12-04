"""The stalker family's body: a lean, low raptor on the walking skeleton's
bird legs, a long jaw carried forward, hooked foreclaws held up before the
chest, a spined back and a long tail. The marsh stalker, the broodling (a
hatchling, big-eyed, shell on its back) and Frostline's Feral Stalker (a
shaggy, frost-maned cousin) are this body.
"""

import math

from mathutils import Vector

import ckit
from ckit import add, aligned, lerp


def body(j: dict, kind: str = "stalker") -> ckit.Body:
	b = ckit.Body()
	feral = kind == "feral"
	# The legs first: they carry the body, and they are the skeleton's.
	ckit.legs(b, j)
	# The trunk: pelvis, ribcage and shoulders, carried level.
	b.ell((0, 0.06, 0.95), (0.21, 0.27, 0.2), "Body", 0.08)
	b.ell((0, -0.3, 0.97), (0.2, 0.33, 0.22), "Torso", 0.1)
	b.ell((0, -0.33, 0.88), (0.16, 0.26, 0.14), "Torso", 0.08)  # the belly
	b.ell((0, -0.58, 1.02), (0.18, 0.2, 0.2), "Chest", 0.08)
	# A ridge of muscle along the spine.
	b.chain([(0, 0.25, 1.06), (0, -0.2, 1.14), (0, -0.6, 1.17)], [0.07, 0.08, 0.07], "Torso", 0.06)
	# The neck, reaching forward and up.
	neck = [(0, -0.64, 1.05), (0, -0.78, 1.1), (0, -0.9, 1.14)]
	b.chain(neck, [0.14, 0.11, 0.095], ["Chest", "Neck"], 0.06)
	# The head: a long skull, a snout and a heavy lower jaw.
	skull = (0, -1.0, 1.17)
	b.ell(skull, (0.105, 0.15, 0.1), "Head", 0.05)
	b.cone((0, -1.04, 1.16), (0, -1.28, 1.12), 0.08, 0.042, "Head", 0.05)
	b.mirror(lambda s: b.ell((s * 0.06, -1.0, 1.225), (0.045, 0.09, 0.03), "Head", 0.03))  # brows
	b.mirror(lambda s: b.ell((s * 0.075, -0.97, 1.11), (0.05, 0.08, 0.06), "Head", 0.04))  # jaw muscles
	b.cone((0, -0.96, 1.08), (0, -1.24, 1.035), 0.06, 0.028, "Head", 0.03)  # lower jaw
	b.ell((0, -1.16, 1.083), (0.07, 0.16, 0.011), "Head", 0.012, cut=True)  # the mouth's slit
	b.mirror(lambda s: b.ell((s * 0.083, -1.06, 1.185), (0.03, 0.035, 0.025), "Head", 0.015, cut=True))  # sockets
	# Nostrils.
	b.mirror(lambda s: b.ell((s * 0.025, -1.27, 1.14), (0.012, 0.015, 0.01), "Head", 0.008, cut=True))
	# The tail, sweeping out and down behind.
	tail = [(0, 0.2, 0.97), (0, 0.5, 0.93), (0, 0.8, 0.86), (0, 1.1, 0.78), (0, 1.4, 0.7), (0, 1.7, 0.64), (0, 1.95, 0.6)]
	b.chain(tail, [0.16, 0.13, 0.095, 0.07, 0.05, 0.032, 0.012], "Body", 0.05)
	# The forelimbs, held up before the chest.
	def arm(s):
		shoulder = (s * 0.15, -0.62, 0.97)
		elbow = (s * 0.21, -0.66, 0.8)
		wrist = (s * 0.16, -0.84, 0.78)
		b.ell(lerp(shoulder, elbow, 0.45), (0.06, 0.06, 0.12), "Chest", 0.04, aligned(shoulder, elbow))
		b.cone(shoulder, elbow, 0.06, 0.042, "Chest", 0.04)
		b.cone(elbow, wrist, 0.042, 0.03, "Chest", 0.02)
		b.ell(add(wrist, (0, -0.03, -0.01)), (0.035, 0.05, 0.03), "Chest", 0.015)
	b.mirror(arm)
	if feral:
		# A ruff of heavy fur round the neck and shoulders, and fur hanging
		# under the belly.
		b.ell((0, -0.66, 1.06), (0.21, 0.17, 0.2), "Chest", 0.06)
		b.ell((0, -0.3, 0.82), (0.17, 0.3, 0.1), "Torso", 0.06)
	return b


def hard_parts(j: dict, kind: str, bone_mat, glow_mat, extra: dict) -> list:
	"""Teeth, claws, spines and eyes, each riding its bone whole."""
	parts = []
	feral = kind == "feral"
	big_eyes = kind == "broodling"
	for s in (1.0, -1.0):
		side = "L" if s > 0 else "R"
		# Eyes in their sockets.
		e = ckit.sphere("Eye", (s * 0.078, -1.065, 1.185), 0.034 if big_eyes else 0.024)
		parts.append(ckit.rigid(e, "Head"))
		ckit.give(e, glow_mat)
		# Teeth down each side of the jaws.
		for t in range(7):
			y = -1.08 - t * 0.026
			x = s * (0.05 - t * 0.0035)
			up = ckit.hook("Tooth", (x, y, 1.098), (0, -0.25, -1), 0.03 - t * 0.0015, 0.006, 0.4)
			lo = ckit.hook("Tooth", (x * 0.92, y + 0.01, 1.068), (0, -0.2, 1), 0.022 - t * 0.001, 0.005, -0.3)
			for o in (up, lo):
				ckit.give(o, bone_mat)
				parts.append(ckit.rigid(o, "Head"))
		# Hooked foreclaws.
		wrist = (s * 0.16, -0.87, 0.77)
		for c in (-1, 0, 1):
			root = (wrist[0] + c * 0.022, wrist[1] - 0.02, wrist[2])
			cl = ckit.hook("Claw", root, (c * 0.1, -0.6, -0.5), 0.13 if not feral else 0.2, 0.014, 1.3,
					bend_axis=(1, 0, 0))
			ckit.give(cl, extra.get("spur", bone_mat) if feral and c == 0 else bone_mat)
			parts.append(ckit.rigid(cl, "Chest"))
	parts += ckit.toe_claws(j, bone_mat)
	# Spines down the back, longest over the shoulders.
	spine_mat = extra.get("ice", bone_mat) if feral else bone_mat
	rows = 2 if feral else 1
	for i in range(11):
		y = -0.62 + i * 0.1
		tall = 0.11 - abs(i - 2) * 0.008 + (0.06 if feral else 0.0)
		for r in range(rows):
			x = (r - 0.5) * 0.06 if rows > 1 else 0.0
			z = 1.19 - max(0.0, y) * 0.12 - 0.02
			sp = ckit.hook("Spine", (x, y, z), (x * 2.0, 0.6, 1.0), max(tall, 0.04), 0.016, 0.5, bend_axis=(1, 0, 0))
			ckit.give(sp, spine_mat)
			parts.append(ckit.rigid(sp, "Torso" if y < 0.1 else "Body"))
	if feral:
		# Swept horns of ice-blue horn.
		for s in (1.0, -1.0):
			h = ckit.hook("Horn", (s * 0.07, -0.96, 1.24), (s * 0.4, 0.9, 0.5), 0.22, 0.022, 0.8, bend_axis=(1, 0, 0))
			ckit.give(h, extra["ice"])
			parts.append(ckit.rigid(h, "Head"))
	return parts


def build(j: dict, kind: str, mats: dict) -> list:
	sculpt = body(j, kind)
	skin = ckit.flesh(sculpt, kind, mats["hide"])
	parts = [skin] + hard_parts(j, kind, mats["bone"], mats["glow"], mats)
	if kind == "feral":
		# A shaggy coat over the back and flanks, longest at the ruff.
		parts += ckit.fur(skin, sculpt, mats["fur"], 1400, 0.085, 5, lambda c, n: n.z > -0.35 and c.y < 1.5 and c.z > 0.55)
	if kind == "broodling":
		# Fresh from the egg: shards of shell still stuck to its back.
		import random
		rng = random.Random(31)
		for i in range(6):
			at = (rng.uniform(-0.12, 0.12), rng.uniform(-0.55, 0.3), 1.2)
			shard = ckit.sphere("Shard", at, 0.12, 12, (1.0, 0.8, 0.18), (rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.random() * 6.3))
			ckit.give(shard, mats["shell_bits"])
			parts.append(ckit.rigid(shard, "Torso"))
	return parts
