"""The Warden Hand Cannon (item tag "hand_cannon"): a heavy six-shot
revolver on the service pistol's grip and trigger, so the same hand holds
it the same way. The bore sits on the top chamber with the cylinder below
it, as low over the hand as a revolver allows, a full-length underlug for
weight up front, a ported slab barrel and a lit band round the cylinder."""

import math

import pistol as p
import gunkit as k

NAME = "Verge_HandCannon"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("WARDEN", 0.205, -0.0005, 0.0085, -1), ("WARDEN", 0.205, -0.0005, 0.0085, 1),
		("NO. 0631", 0.04, -0.008, 0.0042, -1), ("NO. 0631", 0.04, -0.008, 0.0042, 1)]
L = 0.27           # the frame's back to the muzzle
CYL = (0.072, 0.13)
CYL_R = 0.0195
CYL_Z = -0.0075    # the cylinder's axis: its top chamber on the bore


def build():
	p.NAME = NAME
	p.L = L
	root = k.begin(NAME)
	x0, x1 = CYL
	# The frame: a steel back holding the hammer, a top strap over the
	# cylinder and a front post the barrel screws into.
	k.side("Frame", [(0.004, -0.022), (x0 + 0.002, -0.022), (x0 + 0.002, 0.012), (x1, 0.012), (x1, -0.026),
			(x1 + 0.02, -0.026), (x1 + 0.02, 0.019), (0.016, 0.019), (0.004, 0.012)], 0.026, "Metal", bevel=0.0015)
	k.box("BottomStrap", (x0, -0.0125, -0.029), (x1 + 0.002, 0.0125, -0.022), "Metal", bevel=0.001)
	# The cylinder: faceted, fluted between the chambers, lit round its waist.
	cyl = k.tube("Cylinder", CYL_R, x0 + 0.002, x1 - 0.002, "Steel", sides=12, z=CYL_Z)
	for i in range(6):
		a = math.radians(30 + i * 60)
		y, z = math.cos(a) * CYL_R, CYL_Z + math.sin(a) * CYL_R
		k.cut_box(cyl, (x0 + 0.012, y - 0.003, z - 0.003), (x1 - 0.012, y + 0.003, z + 0.003))
	k.tube("CylinderBand", CYL_R + 0.0004, (x0 + x1) / 2 - 0.002, (x0 + x1) / 2 + 0.002, "Glow", sides=12, z=CYL_Z)
	# The barrel: a slab shroud with a vent rib and three ports on top, and a
	# full underlug down to the muzzle.
	b0 = x1 + 0.02
	barrel = k.section("Barrel", [(-0.0115, -0.012), (0.0115, -0.012), (0.0115, 0.011), (0.007, 0.017), (-0.007, 0.017),
			(-0.0115, 0.011)], b0 - 0.002, L, "Metal", bevel=0.0012)
	for i in range(3):
		x = L - 0.012 - i * 0.012
		k.cut_box(barrel, (x, -0.0045, 0.006), (x + 0.005, 0.0045, 0.03))
	k.side("Underlug", [(x1, -0.012), (L - 0.004, -0.012), (L - 0.004, -0.026), (L - 0.016, -0.031), (x1 + 0.02, -0.031),
			(x1, -0.029)], 0.021, "Shell", bevel=0.0015)
	for s in (-1.0, 1.0):
		k.box("Line" + ("R" if s < 0 else "L"), (b0 + 0.01, s * 0.0106 - 0.0004, -0.024), (L - 0.02, s * 0.0106 + 0.0004, -0.021),
				"Glow", bevel=0.0)
	k.tube("Crown", 0.0068, L - 0.003, L + 0.001, "Steel", sides=16, inner=0.0048)
	# The hammer, its spur hazard orange, and the cylinder release on the left.
	k.side("Hammer", [(0.004, 0.006), (0.012, 0.012), (0.01, 0.02), (-0.006, 0.026), (-0.008, 0.022), (0.002, 0.014)],
			0.008, "Steel", bevel=0.0008)
	k.box("HammerSpur", (-0.009, -0.004, 0.022), (-0.003, 0.004, 0.027), "Accent", bevel=0.0006)
	k.box("Release", (x0 - 0.016, 0.0125, -0.006), (x0 - 0.004, 0.0155, 0.0), "Accent", bevel=0.0008)
	p.grip(magazine=False)
	p.guard()
	p.sights()
	p.markers(mag_well=False)
	# A revolver loads at the cylinder's back: a speed loader travels
	# forward along the bore into it.
	k.marker("MagWell", (x0 - 0.01, 0.0, CYL_Z), up=k.gun_dir(1.0, 0.0))
	return root
