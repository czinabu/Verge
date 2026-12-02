"""Attachments in the same kit as the guns. Each is built with its origin at
the mount it sits on (an optic's base on the rail's top, a muzzle device's
back on the muzzle, a fore grip's top on the underside rail) and pointing
along +X like the guns. Their heights match the guns' sight line: an
optic's dot or reticle sits `OPTIC_LINE` over the rail, where every gun's
own iron sights are, so irons and optics share one line."""

import math

import gunkit as k

OPTIC_LINE = 0.025   # an optic's line of sight over the rail's top


def reflex():
	"""A holographic sight: a low armoured body, a hex hood round a tinted
	pane, and a lit ring-and-dot reticle."""
	root = k.begin("Att_Reflex")
	k.side("Base", [(0.0, 0.0), (0.07, 0.0), (0.066, 0.009), (0.004, 0.009)], 0.026, "Metal", bevel=0.001)
	k.side("Body", [(0.0, 0.008), (0.03, 0.008), (0.036, 0.016), (0.03, 0.02), (0.006, 0.02)], 0.03, "Shell", bevel=0.0015)
	k.box("Lever", (0.03, -0.0175, 0.001), (0.046, -0.0135, 0.006), "Accent", bevel=0.0006)
	k.box("Battery", (0.008, 0.015, 0.01), (0.026, 0.021, 0.018), "Metal", bevel=0.001)
	# The hood: a hex ring round the line, open front and back.
	k.tube("Hood", 0.019, 0.034, 0.07, "Metal", sides=6, z=OPTIC_LINE, inner=0.0155)
	k.tube("Glass", 0.0158, 0.05, 0.052, "Glass", sides=6, z=OPTIC_LINE)
	k.tube("ReticleRing", 0.004, 0.049, 0.0495, "Glow", sides=16, z=OPTIC_LINE, inner=0.0034)
	k.box("ReticleDot", (0.049, -0.0005, OPTIC_LINE - 0.0005), (0.0495, 0.0005, OPTIC_LINE + 0.0005), "Glow", bevel=0.0)
	k.box("Status", (0.012, 0.0151, 0.018), (0.02, 0.0153, 0.02), "Glow", bevel=0.0)
	k.marker("Sight", (-0.1, 0.0, OPTIC_LINE))
	return root


def scope():
	"""A 4x scope on low rings: a faceted tube with an objective bell, a
	rangefinder pod on top and a lens you look into."""
	root = k.begin("Att_Scope")
	axis = OPTIC_LINE + 0.006
	for x in (0.03, 0.11):
		k.side("Ring", [(x - 0.01, 0.0), (x + 0.01, 0.0), (x + 0.008, axis), (x - 0.008, axis)], 0.024, "Metal", bevel=0.001)
		k.box("RingLever", (x - 0.004, -0.0165, 0.001), (x + 0.006, -0.0125, 0.006), "Accent", bevel=0.0005)
	k.tube("Tube", 0.0135, -0.01, 0.15, "Metal", sides=8, z=axis)
	k.tube("Bell", 0.0205, 0.15, 0.19, "Shell", sides=8, z=axis, inner=0.017)
	k.tube("BellTaper", 0.017, 0.135, 0.152, "Metal", sides=8, z=axis)
	k.tube("Eyepiece", 0.0175, -0.045, -0.008, "Shell", sides=8, z=axis, inner=0.0145)
	k.tube("EyeCup", 0.0185, -0.05, -0.044, "Rubber", sides=8, z=axis, inner=0.015)
	k.tube("Objective", 0.017, 0.175, 0.177, "Glass", sides=16, z=axis)
	k.tube("GlowRing", 0.0207, 0.186, 0.188, "Glow", sides=8, z=axis)
	k.box("Turret", (0.055, -0.009, axis + 0.011), (0.075, 0.009, axis + 0.02), "Metal", bevel=0.0015)
	k.box("Pod", (0.04, -0.006, axis + 0.019), (0.1, 0.006, axis + 0.029), "Shell", bevel=0.0015)
	k.box("PodLens", (0.1, -0.003, axis + 0.021), (0.101, 0.003, axis + 0.027), "Glow", bevel=0.0)
	k.box("TurretSide", (0.058, 0.013, axis - 0.004), (0.072, 0.02, axis + 0.004), "Metal", bevel=0.0012)
	k.tube("Lens", 0.0142, -0.046, -0.044, "Glass", sides=16, z=axis)
	k.marker("Sight", (-0.13, 0.0, axis))
	return root


def vertical_grip():
	"""A fore grip with a slight forward cant, finger ridges and a hazard
	release, its top on the underside rail."""
	root = k.begin("Att_VerticalGrip")
	k.side("Clamp", [(-0.025, 0.0), (0.025, 0.0), (0.02, -0.012), (-0.02, -0.012)], 0.026, "Metal", bevel=0.001)
	cant = math.radians(8)
	pts = []
	for i in range(9):
		u = i / 8
		t = 0.095 * u
		cx = -math.sin(cant) * t
		cz = -0.01 - math.cos(cant) * t
		ridge = 0.0018 * math.sin(math.pi * u * 4) if 0.1 < u < 0.85 else 0.0
		pts.append((cx + 0.016 + ridge, cz))
	back = [(-math.sin(cant) * 0.095 * (i / 8) - 0.017, -0.01 - math.cos(cant) * 0.095 * (i / 8)) for i in range(9)]
	k.side("Body", pts + list(reversed(back)), 0.03, "Polymer", bevel=0.007, segments=3, angle=30.0)
	k.side("Cap", [(back[8][0] - 0.002, back[8][1] + 0.002), (pts[8][0] + 0.002, pts[8][1] + 0.002),
			(pts[8][0] + 0.001, pts[8][1] - 0.008), (back[8][0] - 0.001, back[8][1] - 0.008)], 0.032, "Metal", bevel=0.002)
	k.box("Release", (-0.012, -0.017, -0.009), (0.008, -0.013, -0.003), "Accent", bevel=0.0006)
	k.marker("ForeGrip", (0.0, 0.0, -0.05))
	return root


def suppressor():
	"""A hex-section can with cooling rings and a lit band at the back."""
	root = k.begin("Att_Suppressor")
	k.tube("Mount", 0.016, 0.0, 0.025, "Metal", sides=12)
	k.tube("Can", 0.021, 0.02, 0.175, "Shell", sides=6, inner=0.006)
	for x in (0.05, 0.08, 0.11, 0.14):
		k.tube("Rib", 0.0222, x, x + 0.006, "Metal", sides=6)
	k.tube("Band", 0.0218, 0.028, 0.032, "Glow", sides=6)
	k.tube("Cap", 0.019, 0.172, 0.18, "Metal", sides=12, inner=0.006)
	return root


def compensator():
	"""A short brake: a squared block with side ports and a lit slot."""
	root = k.begin("Att_Compensator")
	comp = k.section("Body", [(-0.014, -0.012), (0.014, -0.012), (0.017, 0.0), (0.014, 0.014), (-0.014, 0.014),
			(-0.017, 0.0)], 0.0, 0.06, "Metal", bevel=0.0015)
	for x in (0.018, 0.032, 0.046):
		k.cut_box(comp, (x, -0.03, -0.006), (x + 0.007, 0.03, 0.008))
	k.box("Slot", (0.004, -0.0172, -0.002), (0.012, -0.0168, 0.004), "Glow", bevel=0.0)
	return root


ALL = {"reflex": (reflex, "Optic"), "scope": (scope, "Optic"), "vertical_grip": (vertical_grip, "Underbarrel"),
		"suppressor": (suppressor, "Muzzle"), "compensator": (compensator, "Muzzle")}
