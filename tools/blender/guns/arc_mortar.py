"""The Arc Mortar (item tag "grenade_launcher"): a short, fat revolver
launcher. A stub stock with a rubber pad, a rear frame carrying the raked
pistol grip, a six-shot drum of arc charges turning between the frames
(each chamber lit at its mouth, fluted between, half shrouded in
ceramic) under a carry handle for the off hand, a front frame, and a
short wide barrel ringed with three lit coils and a heavy muzzle collar.
Braced at the hip like the Storm Cannon, the off hand over the handle.
Stations follow the old box model's hand places (`power_parts`)."""

import math

import gunkit as k
import power_parts as p

NAME = "Verge_ArcMortar"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("ARC MORTAR", 0.115, 0.054, 0.0095, -1), ("ARC MORTAR", 0.115, 0.054, 0.0095, 1)]

GRIP_X = -0.08
TRIGGER_X = -0.03
TRIGGER_Z = -0.082
BORE_Z = 0.05      # the barrel's axis
DRUM_Z = -0.025    # the drum's axis
DRUM_R = 0.068
D0, D1 = 0.035, 0.195   # the drum's back and front faces
SIGHT_Z = 0.124   # the ladder's top
HX = 0.11         # the carry handle's bar, where the off hand holds it
HZ = 0.1


def build():
	root = k.begin(NAME)
	# The stub stock: a short bar with a rubber pad.
	k.side("Stock", [(-0.23, -0.05), (-0.23, 0.03), (-0.1, 0.045), (-0.07, 0.04), (-0.07, -0.05), (-0.12, -0.06)],
			0.05, "Metal", bevel=0.004, segments=2, holes=[[(-0.2, -0.03), (-0.2, 0.015), (-0.12, 0.025), (-0.12, -0.035)]])
	k.side("Pad", [(-0.245, -0.055), (-0.23, -0.055), (-0.23, 0.035), (-0.245, 0.03)], 0.054, "Rubber", bevel=0.004,
			segments=2)
	# The rear frame: graphite, a ceramic cover, the grip under it.
	k.side("RearFrame", [(-0.075, -0.06), (D0, -0.06), (D0, 0.07), (0.0, 0.085), (-0.075, 0.07)], 0.074, "Metal",
			bevel=0.003, segments=2)
	k.side("RearCover", [(-0.07, 0.07), (0.0, 0.083), (D0 - 0.004, 0.07), (D0 - 0.004, 0.02), (-0.07, 0.02)], 0.078,
			"Shell", bevel=0.003)
	p.grip("Pistol", GRIP_X, TRIGGER_X, -0.06, TRIGGER_Z)
	# The drum: six chambers round its axis, fluted between, lit at the
	# front, turning on a spindle between the frames.
	drum = k.tube("Drum", DRUM_R, D0 + 0.004, D1 - 0.004, "Metal", sides=36, z=DRUM_Z, bevel=0.003)
	for i in range(6):
		a = math.radians(30 + 60 * i)
		cy, cz = math.cos(a) * DRUM_R, DRUM_Z + math.sin(a) * DRUM_R
		k.cut_box(drum, (D0 + 0.03, cy - 0.008, cz - 0.008), (D1 - 0.03, cy + 0.008, cz + 0.008))
		ca = math.radians(60 * i)
		py, pz = math.cos(ca) * DRUM_R * 0.6, DRUM_Z + math.sin(ca) * DRUM_R * 0.6
		k.tube("Chamber%d" % i, 0.016, D1 - 0.006, D1 + 0.002, "Glow", sides=12, y=py, z=pz, bevel=0.0)
	k.tube("Spindle", 0.012, D0 - 0.01, D1 + 0.012, "Steel", sides=12, z=DRUM_Z)
	# The ceramic shroud over the drum's top, and the top strap tying the
	# frames together.
	# (In two, leaving room under the carry handle for the fingers.)
	for n, x0, x1 in (("StrapRear", D0 - 0.01, HX - 0.03), ("StrapFront", HX + 0.05, D1 + 0.01)):
		k.side(n, [(x0, 0.065), (x1, 0.065), (x1, 0.085), (x0, 0.085)], 0.05, "Metal", bevel=0.002)
	for s in (-1.0, 1.0):
		k.side("Shroud" + ("L" if s > 0 else "R"), [(D0 + 0.005, DRUM_Z + 0.01), (D1 - 0.005, DRUM_Z + 0.01),
				(D1 - 0.005, 0.066), (D0 + 0.005, 0.066)], 0.006, "Shell", y=s * (DRUM_R + 0.004), bevel=0.0015)
		k.box("ShroudLight" + ("L" if s > 0 else "R"), (D0 + 0.02, s * (DRUM_R + 0.0075) - 0.001, 0.035),
				(D1 - 0.02, s * (DRUM_R + 0.0075) + 0.001, 0.041), "Glow", bevel=0.0)
	# The front frame: holds the barrel, its underside the off hand's.
	k.side("FrontFrame", [(D1, -0.06), (0.375, -0.06), (0.385, -0.04), (0.385, 0.09), (D1, 0.09)], 0.074, "Metal",
			bevel=0.003, segments=2)
	k.side("Handguard", [(0.22, -0.058), (0.37, -0.058), (0.37, -0.07), (0.355, -0.078), (0.235, -0.078),
			(0.22, -0.07)], 0.064, "Shell", bevel=0.004, segments=2)
	for x in (0.25, 0.29, 0.33):
		k.box("Pad%d" % int(x * 100), (x, -0.03, -0.081), (x + 0.016, 0.03, -0.077), "Rubber", bevel=0.0008)
	k.side("Stop", [(0.37, -0.07), (0.388, -0.07), (0.388, -0.085), (0.378, -0.1), (0.366, -0.085)], 0.05, "Rubber",
			bevel=0.003)
	# The barrel: short and wide, three lit coils, a heavy muzzle collar.
	k.tube("Barrel", 0.05, 0.38, 0.625, "Steel", sides=28, z=BORE_Z, inner=0.036)
	for i in range(3):
		x = 0.42 + i * 0.065
		p.ring("Coil%d" % i, x, 0.058, 0.022, "Metal", z=BORE_Z, inner=0.049)
		p.ring("CoilLight%d" % i, x, 0.06, 0.006, "Glow", z=BORE_Z, inner=0.05)
	p.ring("Collar", 0.615, 0.064, 0.04, "Metal", z=BORE_Z, inner=0.04)
	p.ring("Bore", 0.6, 0.037, 0.01, "Glow", z=BORE_Z, inner=0.026)
	# A short top rail with a flip-up ladder sight for lobbing.
	k.rail("TopRail", 0.21, 0.34, 0.1)
	k.box("Ladder", (0.3, -0.018, 0.1), (0.306, 0.018, SIGHT_Z), "Metal", bevel=0.0008)
	k.box("LadderLight", (0.299, -0.003, SIGHT_Z - 0.006), (0.307, 0.003, SIGHT_Z), "Glow", bevel=0.0)
	# The carry handle across the top, over the drum, for the off hand from
	# above: braced at the hip like the Storm Cannon (`ActionPose.ads_hip_tags`).
	for s in (-1.0, 1.0):
		k.side("HandlePost" + ("L" if s > 0 else "R"), [(HX - 0.02, 0.03), (HX + 0.02, 0.03), (HX + 0.012, HZ),
				(HX - 0.012, HZ)], 0.012, "Metal", y=s * 0.045, bevel=0.002)
	_cross_bar("HandleBar", HX, HZ, 0.012, 0.11, "Steel")
	_cross_bar("HandleWrap", HX, HZ, 0.0155, 0.07, "Rubber")
	k.marker("ForeGrip", (HX, 0.04, HZ))
	k.marker("Muzzle", (0.635, 0.0, BORE_Z))
	return root


def _cross_bar(name: str, x: float, z: float, r: float, length: float, mat: str):
	"""A round bar across the gun (along Y) at (x, z)."""
	pts = [(x + r * math.cos(2 * math.pi * i / 16), z + r * math.sin(2 * math.pi * i / 16)) for i in range(16)]
	return k.side(name, pts, length, mat, bevel=0.001)
