#!/usr/bin/env python3
"""Gives the sculpted beasts with forelimbs bones to swing them by.

The walking skeleton every beast wears (`Leela.glb`) has legs and a trunk
but no arms, so a stalker's claws and a keeper's hooks were stuck to the
chest. This adds a shoulder ("Fore.L", "Fore.R") and an elbow ("Claw.L",
"Claw.R") to each model's own skeleton and moves the skin of its forelimbs
onto them, in the exported file, touching nothing else: the mesh, its
textures and the rest of its weights stay as they were. In the game
`CreatureModel.wear` copies the bones a model has and the walking skeleton
lacks, and `core/visual/beast_attack.gd` turns them.

Run it after `build.py` has written a model (needs numpy); a model that has
the bones already is left alone:
  python3 tools/blender/creatures/forelimbs.py
"""

import json
import os
import struct

import numpy as np

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
MODELS = os.path.join(REPO, "assets", "characters", "creatures")

## file -> (height it is sculpted at, shoulder, elbow, wrist, how thick the
## limb is with its fur or muscle): the left limb, in metres in the sculpt's
## frame (`stalker.py`, `matriarch.py`, `keeper.py`: -Y ahead, +X its left, +Z up).
STALKER = (1.6, (0.15, -0.62, 0.97), (0.21, -0.66, 0.8), (0.16, -0.84, 0.78), 0.075)
KEEPER = (2.4, (0.48, -0.72, 1.72), (0.66, -1.0, 1.2), (0.56, -1.22, 0.62), 0.17)
MATRIARCH = (1.6, (0.2, -0.62, 0.97), (0.27, -0.65, 0.81), (0.22, -0.86, 0.735), 0.1)
FORELIMBS = {
	"marsh_stalker": STALKER, "feral": STALKER, "broodling": STALKER,
	"grey_matriarch": MATRIARCH, "brood_keeper": KEEPER, "brood_mother": KEEPER,
}
## How far past the wrist the claws or hooks reach, in limb thicknesses.
CLAWS = 2.6
BONES = ["Fore.L", "Claw.L", "Fore.R", "Claw.R"]


def smoothstep(a, b, x):
	t = np.clip((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


class Glb:
	def __init__(self, path):
		data = open(path, "rb").read()
		size = struct.unpack("<I", data[12:16])[0]
		self.json = json.loads(data[20:20 + size])
		self.bin = bytearray(data[28 + size:])

	def view(self, index):
		"""An accessor as an array that writes through to the buffer."""
		acc = self.json["accessors"][index]
		buf = self.json["bufferViews"][acc["bufferView"]]
		kind = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[acc["componentType"]]
		wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[acc["type"]]
		start = buf.get("byteOffset", 0) + acc.get("byteOffset", 0)
		stride = buf.get("byteStride", wide * np.dtype(kind).itemsize)
		return np.ndarray((acc["count"], wide), kind, self.bin, start, (stride, np.dtype(kind).itemsize))

	def append(self, array, kind):
		"""A new accessor of 32-bit floats at the end of the buffer."""
		while len(self.bin) % 4:
			self.bin.append(0)
		raw = np.asarray(array, "<f4").tobytes()
		self.json["bufferViews"].append({"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(raw)})
		self.bin += raw
		self.json["accessors"].append({"bufferView": len(self.json["bufferViews"]) - 1, "componentType": 5126,
				"count": len(array), "type": kind})
		return len(self.json["accessors"]) - 1

	def save(self, path):
		while len(self.bin) % 4:
			self.bin.append(0)
		self.json["buffers"][0]["byteLength"] = len(self.bin)
		text = json.dumps(self.json, separators=(",", ":")).encode()
		text += b" " * (-len(text) % 4)
		with open(path, "wb") as f:
			f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(self.bin)))
			f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
			f.write(struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin))


def quaternion(m):
	"""A rotation matrix as glTF's (x, y, z, w)."""
	w = np.sqrt(max(0.0, 1.0 + m[0, 0] + m[1, 1] + m[2, 2])) / 2.0
	if w > 1e-3:
		q = [(m[2, 1] - m[1, 2]) / (4 * w), (m[0, 2] - m[2, 0]) / (4 * w), (m[1, 0] - m[0, 1]) / (4 * w), w]
	else:
		vals, vecs = np.linalg.eigh((m + m.T) / 2.0)
		q = list(vecs[:, int(np.argmax(vals))]) + [0.0]
	q = np.array(q)
	return [float(v) for v in q / np.linalg.norm(q)]


def give_bones(glb, name):
	skin = glb.json["skins"][0]
	nodes = glb.json["nodes"]
	names = [nodes[i]["name"] for i in skin["joints"]]
	binds = glb.view(skin["inverseBindMatrices"]).reshape(-1, 4, 4).copy()
	rest = {n: np.linalg.inv(binds[i].T) for i, n in enumerate(names)}
	# From the sculpt's metres to the skeleton's own units: the sizing
	# `ckit.skeleton` (and `Look.stand_model`) gives a body, taken back.
	height, *joints, _thick = FORELIMBS[name]
	high = [m[1, 3] for m in rest.values()]
	scale = height / ((max(high) - min(high)) * 1.22)
	ground = -min(high) * scale + height * 0.06

	def place(p, side):
		return np.array([side * p[0], p[2] - ground, -p[1]]) / scale

	added = []
	for tag, side in (("L", 1.0), ("R", -1.0)):
		parent, parent_rest = names.index("Chest"), rest["Chest"]
		for bone, at in (("Fore." + tag, joints[0]), ("Claw." + tag, joints[1])):
			# Square to the beast at rest, so a turn is about its own axes.
			mine = np.eye(4)
			mine[:3, 3] = place(at, side)
			local = np.linalg.inv(parent_rest) @ mine
			size = np.linalg.norm(local[:3, 0])
			nodes.append({"name": bone, "translation": [float(v) for v in local[:3, 3]],
					"rotation": quaternion(local[:3, :3] / size), "scale": [float(size)] * 3})
			nodes[skin["joints"][parent]].setdefault("children", []).append(len(nodes) - 1)
			skin["joints"].append(len(nodes) - 1)
			names.append(bone)
			added.append(np.linalg.inv(mine).T)
			parent, parent_rest = len(names) - 1, mine
	skin["inverseBindMatrices"] = glb.append(np.concatenate([binds, added]).reshape(-1, 16), "MAT4")
	return names


def weigh(glb, name, names):
	"""Moves the skin of the forelimbs onto their bones; returns how many
	vertices they carry."""
	height, shoulder, elbow, wrist, thick = FORELIMBS[name]
	skin = glb.json["skins"][0]
	binds = glb.view(skin["inverseBindMatrices"]).reshape(-1, 4, 4)
	at = {b: np.linalg.inv(binds[names.index(b)].T)[:3, 3] for b in BONES}
	scale = np.linalg.norm(np.subtract(shoulder, elbow)) / np.linalg.norm(at["Fore.L"] - at["Claw.L"])
	index = {b: names.index(b) for b in BONES}
	moved = 0
	seen = set()
	for prim in glb.json["meshes"][0]["primitives"]:
		attrs = prim["attributes"]
		if attrs["WEIGHTS_0"] in seen:
			continue
		seen.add(attrs["WEIGHTS_0"])
		points = glb.view(attrs["POSITION"]) * scale
		joints, weights = glb.view(attrs["JOINTS_0"]), glb.view(attrs["WEIGHTS_0"])
		full = np.zeros((len(points), len(names)))
		for c in range(4):
			np.add.at(full, (np.arange(len(points)), joints[:, c]), weights[:, c])
		for tag, side in (("L", 1.0), ("R", -1.0)):
			a, b = at["Fore." + tag] * scale, at["Claw." + tag] * scale
			hand = np.array([side * (wrist[0] - elbow[0]), wrist[2] - elbow[2], -(wrist[1] - elbow[1])])
			c = b + hand * (1.0 + CLAWS * thick / np.linalg.norm(hand))
			upper, lower = b - a, c - b
			ta = ((points - a) @ upper) / (upper @ upper)
			tb = ((points - b) @ lower) / (lower @ lower)
			off_a = np.linalg.norm(points - a - np.clip(ta, 0, 1)[:, None] * upper, axis=1)
			off_b = np.linalg.norm(points - b - np.clip(tb, 0, 1)[:, None] * lower, axis=1)
			near = 1.0 - smoothstep(thick, thick * 1.35, np.minimum(off_a, off_b * np.where(tb > 0.5, 0.7, 1.0)))
			# Growing out of the chest over the first half of the upper arm.
			out = np.where(off_b < off_a, 1.0, smoothstep(0.08, 0.6, ta))
			own = near * out
			# Only skin the trunk's front had: never a leg or the jaw beside it.
			own *= full[:, [names.index(n) for n in ("Chest", "Torso")]].sum(axis=1) > 0.5
			fore = 1.0 - smoothstep(-0.18, 0.18, ((points - b) @ (lower / np.linalg.norm(lower) - upper / np.linalg.norm(upper)))
					/ np.linalg.norm(upper))
			full *= (1.0 - own)[:, None]
			full[:, index["Fore." + tag]] += own * fore
			full[:, index["Claw." + tag]] += own * (1.0 - fore)
			moved += int((own > 0.5).sum())
		best = np.argsort(-full, axis=1)[:, :4]
		kept = np.take_along_axis(full, best, axis=1)
		kept /= kept.sum(axis=1, keepdims=True)
		joints[:] = np.where(kept > 0.0, best, 0)
		weights[:] = kept
	return moved


def main():
	for name in FORELIMBS:
		path = os.path.join(MODELS, name + ".glb")
		glb = Glb(path)
		if any(n.get("name") == BONES[0] for n in glb.json["nodes"]):
			print("%s: has them already" % name)
			continue
		names = give_bones(glb, name)
		print("%s: %d vertices on its forelimbs" % (name, weigh(glb, name, names)))
		glb.save(path)


if __name__ == "__main__":
	main()
