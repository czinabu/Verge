"""The Storm Cannon (item tag "minigun"): a rotary gun held braced at the
hip. A motor housing under a ceramic fairing, a D-shaped spade grip at the
back for the gun hand (a raked post closed into a D by two arms, a lit
trigger on it), a carry handle across the top for the off hand, an ammo
drum on the right feeding the housing through a chute, and in front the
cluster of six barrels round a lit spindle, clamped by collars, which
spins on its own: every barrel piece hangs from the "Barrels" empty at
the origin, on the cluster's axis, so the game turns them about it
(`Look._own_power_model`, `ActorSkin._update_barrels`). Built at the size
it is drawn (the old box model was scaled up by 1.2); stations follow it."""

import math

import bpy

import gunkit as k
import power_parts as p

NAME = "Verge_StormCannon"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("STORM CANNON", -0.048, 0.074, 0.016, -1), ("STORM CANNON", -0.048, 0.074, 0.016, 1)]
S = 1.2   # the old model's draw scale, built in


def _s(v: float) -> float:
	return v * S


def build():
	root = k.begin(NAME)
	# The motor housing: a graphite drum under a ceramic fairing, a rear
	# cap, a lit ring and a trim ring where the barrels leave it.
	k.tube("Housing", _s(0.09), _s(-0.19), _s(0.11), "Metal", sides=28)
	k.section("Fairing", [(_s(-0.075), _s(0.045)), (_s(0.075), _s(0.045)), (_s(0.075), _s(0.08)), (_s(0.055), _s(0.1)),
			(_s(-0.055), _s(0.1)), (_s(-0.075), _s(0.08))], _s(-0.17), _s(0.09), "Shell", bevel=0.004)
	for i in range(4):
		k.box("Vent%d" % i, (_s(-0.13 + i * 0.05), _s(-0.05), _s(0.1)), (_s(-0.105 + i * 0.05), _s(0.05), _s(0.104)), "Metal",
				bevel=0.0008)
	k.tube("RearCap", _s(0.072), _s(-0.22), _s(-0.18), "Steel", sides=24)
	p.ring("Light", _s(0.075), _s(0.094), _s(0.022), "Glow", inner=_s(0.085))
	p.ring("Trim", _s(0.13), _s(0.1), _s(0.05), "Metal", inner=_s(0.03))
	# The spade grip: a raked post closed into a D by two arms off the back
	# of the housing, and a lit trigger on the post's front.
	rake = 0.25
	gx, gz = _s(-0.335), _s(0.08)
	post_len = _s(0.15)
	d = (math.sin(rake), -math.cos(rake))      # down the post
	f = (math.cos(rake), math.sin(rake))       # forward, square to it
	top = (_s(-0.34) - d[0] * post_len * 0.5, _s(0.05) - d[1] * post_len * 0.5)
	bot = (_s(-0.34) + d[0] * post_len * 0.5, _s(0.05) + d[1] * post_len * 0.5)
	w = _s(0.024)
	k.side("Post", [(top[0] + f[0] * w, top[1] + f[1] * w), (bot[0] + f[0] * w, bot[1] + f[1] * w),
			(bot[0] - f[0] * w, bot[1] - f[1] * w), (top[0] - f[0] * w, top[1] - f[1] * w)], _s(0.042), "Rubber", bevel=0.008,
			segments=3)
	k.side("ArmTop", [(top[0] - _s(0.01), _s(0.112)), (_s(-0.19), _s(0.07)), (_s(-0.19), _s(0.1)), (top[0], _s(0.14))],
			_s(0.036), "Metal", bevel=0.003)
	k.side("ArmLow", [(bot[0] - _s(0.01), _s(-0.035)), (_s(-0.19), _s(-0.04)), (_s(-0.19), _s(-0.012)),
			(bot[0], _s(-0.012))], _s(0.036), "Metal", bevel=0.003)
	k.box("TriggerLight", (gx + _s(0.024), _s(-0.008), gz - _s(0.012)), (gx + _s(0.04), _s(0.008), gz + _s(0.01)), "Glow",
			bevel=0.001)
	k.marker("Grip", (gx, 0.0, gz), up=k.gun_dir(math.sin(rake), math.cos(rake)))
	k.marker("Trigger", (_s(-0.305), 0.0, gz))
	# The carry handle across the top, over the front of the housing.
	for s in (-1.0, 1.0):
		k.side("HandlePost" + ("L" if s > 0 else "R"), [(_s(-0.2), _s(0.09)), (_s(-0.16), _s(0.09)), (_s(-0.165), _s(0.19)),
				(_s(-0.195), _s(0.19))], _s(0.022), "Metal", y=s * _s(0.068), bevel=0.003)
	_cross_bar("HandleBar", _s(-0.18), _s(0.19), _s(0.015), _s(0.08), "Steel")
	_cross_bar("HandleWrap", _s(-0.18), _s(0.19), _s(0.019), _s(0.05), "Rubber")
	k.marker("ForeGrip", (_s(-0.18), _s(0.04), _s(0.19)))
	# The drum on the right and the chute it feeds the housing through.
	_cross_drum("Drum", _s(-0.07), _s(-0.07), _s(-0.11), _s(-0.2), _s(0.1), "Metal")
	for y in (-0.105, -0.205):
		_cross_drum("Rim%d" % int(-y * 1000), _s(-0.07), _s(-0.07), _s(y + 0.006), _s(y - 0.006), _s(0.104), "Steel")
	_cross_drum("Cover", _s(-0.07), _s(-0.07), _s(-0.205), _s(-0.211), _s(0.08), "Shell")
	_cross_drum("Window", _s(-0.07), _s(-0.07), _s(-0.211), _s(-0.215), _s(0.035), "Glow")
	k.box("Chute", (_s(-0.05), _s(-0.12), _s(-0.03)), (_s(0.07), _s(-0.07), _s(0.03)), "Steel", bevel=0.003)
	# The barrels: six round a lit spindle, clamped by collars, each with a
	# lit bore, all under one empty so they spin together.
	spin = bpy.data.objects.new("Barrels", None)
	bpy.context.scene.collection.objects.link(spin)
	spin.parent = root
	parts = []
	for i in range(6):
		a = 2 * math.pi * i / 6
		cy, cz = math.cos(a) * _s(0.058), math.sin(a) * _s(0.058)
		parts.append(k.tube("Barrel%d" % i, _s(0.016), _s(0.15), _s(0.77), "Metal", sides=12, y=cy, z=cz, inner=_s(0.009)))
		parts.append(k.tube("BoreLight%d" % i, _s(0.0095), _s(0.762), _s(0.772), "Glow", sides=10, y=cy, z=cz, bevel=0.0))
	parts.append(k.tube("Spindle", _s(0.02), _s(0.15), _s(0.77), "Glow", sides=12, bevel=0.0))
	for x in (0.3, 0.56):
		parts.append(k.tube("Collar%d" % int(x * 100), _s(0.084), _s(x - 0.015), _s(x + 0.015), "Metal", sides=24, inner=_s(0.03)))
	parts.append(k.tube("MuzzleRing", _s(0.082), _s(0.727), _s(0.753), "Shell", sides=24, inner=_s(0.074)))
	parts.append(k.box("Notch", (_s(0.283), _s(-0.012), _s(0.08)), (_s(0.317), _s(0.012), _s(0.092)), "Glow", bevel=0.0))
	for obj in parts:
		obj.parent = spin
	k.marker("Muzzle", (_s(0.78), 0.0, 0.0))
	return root


def _cross_bar(name: str, x: float, z: float, r: float, length: float, mat: str):
	"""A round bar across the gun (along Y) at (x, z)."""
	pts = [(x + r * math.cos(2 * math.pi * i / 16), z + r * math.sin(2 * math.pi * i / 16)) for i in range(16)]
	return k.side(name, pts, length, mat, bevel=0.001)


def _cross_drum(name: str, x: float, z: float, y0: float, y1: float, r: float, mat: str):
	"""A disc or drum across the gun (axis along Y) from `y0` to `y1`."""
	pts = [(x + r * math.cos(2 * math.pi * i / 32), z + r * math.sin(2 * math.pi * i / 32)) for i in range(32)]
	return k.side(name, pts, abs(y1 - y0), mat, y=(y0 + y1) / 2, bevel=0.002)
