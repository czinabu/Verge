"""Turns a motion-capture run (a BVH from the CMU Graphics Lab Motion Capture
Database, free for commercial use with no credit required, see
assets/LICENSES.md) into one even, looping run cycle for
`tools/blender/clips/gait.py`, written as a small JSON table of where the
body's parts go, not as bone turns, so `keyer.py` lays it on any of the
game's bodies with its own IK.

  python3 tools/blender/mocap/gait_cycle.py <run.bvh>... --out tools/blender/clips/mocap/<name>.json [--min-speed 3.8]

(strides slower than `--min-speed` m/s, 1.5 unless given, are left out).

Every full stride in every file (left foot down to left foot down) is cut
out, resampled to `SAMPLES` points and averaged. Then the two sides are made
one: the left half of the body at any moment is averaged with the right half
half a cycle later, mirrored, so the left and right swing exactly alike.
Last, only the first `HARMONICS` of each curve are kept, so it loops without
a seam and the capture's jitter is gone.

Everything is in the actor frame `keyer.py` uses (x right, y up, z back,
metres), for a body whose hip-to-ankle leg is `LEG` long; the keyer scales
it to each body. The ankles and hip centre are where they go; the arms are
directions (the upper arm and the forearm) against the trunk, its lean
taken out, which the keyer hangs off each body's own shoulders.
"""
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import bvh  # noqa: E402

SAMPLES = 64
HARMONICS = 7
## The game's man's leg, hip joint to ankle, standing (m).
LEG = 0.875
## The game's man's ankle height standing (m) and his hip centre over the
## middle of his hip joints.
ANKLE = 0.125
HIP_FROM_JOINTS = (0.0, -0.02, 0.02)


def _norm(v):
	return v / np.linalg.norm(v, axis=-1, keepdims=True)


def _cycles(path: str, min_speed: float) -> list:
	"""Each stride of `path`: a dict of arrays [SAMPLES, ...] in the actor
	frame, plus its length in seconds."""
	joints, data, dt = bvh.load(path)
	pos, _rot = bvh.fk(joints, data)
	ix = bvh.index(joints)
	pos = pos[1:]  # the conversion's T-pose
	t_pose = bvh.fk(joints, data[:1])[0][0]
	leg = np.linalg.norm(t_pose[ix["LeftLeg"]] - t_pose[ix["LeftUpLeg"]]) + np.linalg.norm(t_pose[ix["LeftFoot"]] - t_pose[ix["LeftLeg"]])
	scale = LEG / leg
	p = pos * scale
	floor = min(p[:, ix["LeftToeBase"], 1].min(), p[:, ix["RightToeBase"], 1].min())
	p[:, :, 1] -= floor
	# Left foot down: the ankle comes down through a third of its range.
	h = p[:, ix["LeftFoot"], 1]
	cut = h.min() + 0.3 * (h.max() - h.min())
	strikes = [f for f in range(1, len(h)) if h[f - 1] > cut >= h[f]]
	out = []
	for a, b in zip(strikes, strikes[1:]):
		n = b - a
		if n < 30 or n > 200:
			continue
		seg = p[a:b + 1]
		root = (seg[:, ix["LeftUpLeg"]] + seg[:, ix["RightUpLeg"]]) * 0.5
		# The run's line: the hips' average path, straight at an even pace.
		times = np.arange(n + 1)
		fit_x = np.polyfit(times, root[:, 0], 1)
		fit_z = np.polyfit(times, root[:, 2], 1)
		fwd = np.array([fit_x[0], fit_z[0]])
		speed = np.linalg.norm(fwd) / dt
		if speed < min_speed:
			continue
		fwd /= np.linalg.norm(fwd)
		right = np.array([-fwd[1], fwd[0]])
		line = np.stack([np.polyval(fit_x, times), np.polyval(fit_z, times)], axis=1)

		def actor(q):
			d = q[..., [0, 2]] - line.reshape((n + 1,) + (1,) * (q.ndim - 2) + (2,))
			return np.stack([d @ right, q[..., 1], -(d @ fwd)], axis=-1)

		local = actor(seg)
		ankle_floor = np.median(np.sort(local[:, ix["LeftFoot"], 1])[: max(3, n // 5)])
		lift = ANKLE - ankle_floor
		local[:, :, 1] += lift

		def at(name):
			return local[:, ix[name]]

		cyc = {"seconds": n * dt, "speed": speed}
		hips = (at("LeftUpLeg") + at("RightUpLeg")) * 0.5 + np.array(HIP_FROM_JOINTS)
		cyc["hips"] = hips
		cyc["ankle_L"], cyc["ankle_R"] = at("LeftFoot"), at("RightFoot")
		# The arms are kept against the trunk, its lean taken out (the game
		# leans the trunk its own way, and the arms go with it).
		trunk = at("Neck") - (at("LeftUpLeg") + at("RightUpLeg")) * 0.5
		lean = np.arctan2(-trunk[:, 2], trunk[:, 1])
		cyc["trunk_lean"] = lean

		def upright(v):
			c, s_ = np.cos(-lean), np.sin(-lean)
			return np.stack([v[:, 0], v[:, 1] * c + v[:, 2] * s_, -v[:, 1] * s_ + v[:, 2] * c], axis=1)

		for side, name in (("L", "Left"), ("R", "Right")):
			foot = at(name + "ToeBase") - at(name + "Foot")
			cyc["foot_pitch_" + side] = np.arctan2(-foot[:, 1], np.hypot(foot[:, 0], foot[:, 2]))
			cyc["upper_" + side] = upright(_norm(at(name + "ForeArm") - at(name + "Arm")))
			cyc["fore_" + side] = upright(_norm(at(name + "Hand") - at(name + "ForeArm")))
		pelvis = at("RightUpLeg") - at("LeftUpLeg")
		cyc["pelvis_yaw"] = np.arctan2(-pelvis[:, 2], pelvis[:, 0])
		cyc["pelvis_roll"] = np.arctan2(pelvis[:, 1], np.hypot(pelvis[:, 0], pelvis[:, 2]))
		chest = at("RightArm") - at("LeftArm")
		cyc["chest_yaw"] = np.arctan2(-chest[:, 2], chest[:, 0])
		# Resample to SAMPLES points round the stride.
		src = np.linspace(0.0, 1.0, n + 1)
		dst = np.arange(SAMPLES) / SAMPLES
		for k, v in list(cyc.items()):
			if isinstance(v, np.ndarray):
				flat = v.reshape(n + 1, -1)
				cyc[k] = np.stack([np.interp(dst, src, flat[:, c]) for c in range(flat.shape[1])], axis=1).reshape((SAMPLES,) + v.shape[1:])
		out.append(cyc)
	return out


def _mirror(v):
	m = v.copy()
	m[..., 0] = -m[..., 0]
	return m


def _smooth(v):
	"""Keeps the first HARMONICS of a looping curve [SAMPLES, ...]."""
	f = np.fft.rfft(v, axis=0)
	f[HARMONICS + 1:] = 0
	return np.fft.irfft(f, n=SAMPLES, axis=0)


def _even(c: dict) -> dict:
	"""Left and right made one: each side the average of itself and the
	other side half a cycle on, mirrored."""
	half = SAMPLES // 2
	on = lambda v: np.roll(v, -half, axis=0)  # noqa: E731
	e = {}
	ankle = 0.5 * (c["ankle_L"] + _mirror(on(c["ankle_R"])))
	e["ankle_L"], e["ankle_R"] = ankle, _mirror(on(ankle))
	pitch = 0.5 * (c["foot_pitch_L"] + on(c["foot_pitch_R"]))
	e["foot_pitch_L"], e["foot_pitch_R"] = pitch, on(pitch)
	for part in ("upper", "fore"):
		v = 0.5 * (c[part + "_L"] + _mirror(on(c[part + "_R"])))
		e[part + "_L"], e[part + "_R"] = v, _mirror(on(v))
	hips = 0.5 * (c["hips"] + _mirror(on(c["hips"])))
	e["hips"] = hips
	for k in ("pelvis_yaw", "pelvis_roll", "chest_yaw"):
		e[k] = 0.5 * (c[k] - on(c[k]))
	e["trunk_lean"] = 0.5 * (c["trunk_lean"] + on(c["trunk_lean"]))
	return e


def main() -> None:
	args = sys.argv[1:]
	out_path = args[args.index("--out") + 1]
	files = [a for a in args if a.endswith(".bvh")]
	min_speed = float(args[args.index("--min-speed") + 1]) if "--min-speed" in args else 1.5
	cycles = []
	for f in files:
		got = _cycles(f, min_speed)
		print(f, "strides", len(got), " ".join("%.2fs %.1fm/s" % (c["seconds"], c["speed"]) for c in got))
		cycles += got
	mean = {k: np.mean([c[k] for c in cycles], axis=0) for k in cycles[0]}
	even = {k: _smooth(v) for k, v in _even(mean).items()}
	for part in ("upper", "fore"):
		for s in "LR":
			even[part + "_" + s] = _norm(even[part + "_" + s])
	# Heel up off the foot's lie when flat on the ground.
	for s in "LR":
		even["foot_pitch_" + s] = even["foot_pitch_" + s] - np.median(np.sort(even["foot_pitch_" + s])[:SAMPLES // 4])
	table = {"source": [os.path.basename(f) for f in files], "strides": len(cycles),
			"seconds": float(mean["seconds"]), "speed": float(mean["speed"]), "samples": SAMPLES}
	for k, v in even.items():
		table[k] = np.round(v, 4).tolist()
	os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
	with open(out_path, "w") as fh:
		json.dump(table, fh, separators=(",", ":"))
	print("wrote", out_path, "%d strides, %.2f s, %.1f m/s" % (len(cycles), table["seconds"], table["speed"]))


if __name__ == "__main__":
	main()
