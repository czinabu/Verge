"""Attachments in the same kit as the guns. Each is built with its origin at
the mount it sits on (an optic's base on the rail's top, a muzzle device's
back on the muzzle, a fore grip's top on the underside rail) and pointing
along +X like the guns. Their heights match the guns' sight line: an
optic's dot or reticle sits `OPTIC_LINE` over the rail, where every gun's
own iron sights are, so irons and optics share one line."""

import math

import gunkit as k

OPTIC_LINE = 0.025   # an optic's line of sight over the rail's top


def _window(half: float, low: float, high: float, chamfer: float) -> list:
	"""A cut-cornered window's outline, (y, z) points."""
	c = chamfer
	return [(half, low + c), (half, high - c), (half - c, high), (-half + c, high), (-half, high - c), (-half, low + c),
			(-half + c, low), (half - c, low)]


def reflex():
	"""A holographic sight: a wide clear window in a thin frame on a low
	armoured body, with a lit ring-and-dot reticle. Nothing behind the window
	stands higher than the line from the eye to its bottom edge, so all of
	it is seen through."""
	root = k.begin("Att_Reflex")
	k.side("Base", [(0.0, 0.0), (0.07, 0.0), (0.068, 0.006), (0.002, 0.006)], 0.026, "Metal", bevel=0.001)
	k.side("Body", [(0.003, 0.004), (0.036, 0.004), (0.036, 0.0066), (0.024, 0.0078), (0.007, 0.0098), (0.003, 0.0085)],
			0.03, "Shell", bevel=0.0008)
	k.box("Lever", (0.03, -0.0175, 0.001), (0.046, -0.0135, 0.006), "Accent", bevel=0.0006)
	k.box("Battery", (0.008, 0.015, 0.0005), (0.026, 0.021, 0.0075), "Metal", bevel=0.001)
	# The window's frame, open front and back, and its pane.
	k.frame("Hood", _window(0.0255, 0.003, 0.0475, 0.009), _window(0.0225, 0.0062, 0.0445, 0.0075), 0.038, 0.056, "Metal")
	k.section("Glass", _window(0.0228, 0.0059, 0.0448, 0.0076), 0.048, 0.049, "ClearGlass", 0.0)
	k.tube("ReticleRing", 0.004, 0.047, 0.0475, "Reticle", sides=24, z=OPTIC_LINE, inner=0.0035, bevel=0.0)
	k.box("ReticleDot", (0.047, -0.0005, OPTIC_LINE - 0.0005), (0.0475, 0.0005, OPTIC_LINE + 0.0005), "Reticle", bevel=0.0)
	k.box("Status", (0.012, 0.0209, 0.003), (0.02, 0.0212, 0.005), "Glow", bevel=0.0)
	k.marker("Sight", (-0.1, 0.0, OPTIC_LINE))
	return root


def scope(long: bool = False):
	"""A 4x scope on low rings: a faceted tube with an objective bell, a
	rangefinder pod on top and a lens you look into. `long` makes the 8x:
	a longer tube, a bigger bell and a red ranging light. Its "Eyepiece"
	marker is where the game draws the magnified picture. The eye end is the
	widest part and its "Sight" sits close behind it, so the picture fills
	about 60% of the view's height (Caleb found a third too narrow)."""
	root = k.begin("Att_Longscope" if long else "Att_Scope")
	axis = OPTIC_LINE + (0.009 if long else 0.006)
	if long:
		return _longscope(axis)
	for x in (0.03, 0.11):
		k.side("Ring", [(x - 0.01, 0.0), (x + 0.01, 0.0), (x + 0.008, axis), (x - 0.008, axis)], 0.024, "Metal", bevel=0.001)
		k.box("RingLever", (x - 0.004, -0.0165, 0.001), (x + 0.006, -0.0125, 0.006), "Accent", bevel=0.0005)
	k.tube("Tube", 0.0135, -0.01, 0.15, "Metal", sides=8, z=axis)
	k.tube("Bell", 0.0205, 0.15, 0.19, "Shell", sides=8, z=axis, inner=0.017)
	k.tube("BellTaper", 0.017, 0.135, 0.152, "Metal", sides=8, z=axis)
	k.tube("EyeTaper", 0.0178, -0.014, -0.003, "Metal", sides=8, z=axis)
	k.tube("EyeTube", 0.022, -0.045, -0.012, "Shell", sides=8, z=axis, inner=0.018)
	k.tube("EyeCup", 0.0223, -0.05, -0.044, "Rubber", sides=40, z=axis, inner=0.0199, bevel=0.0006)
	k.tube("Objective", 0.017, 0.175, 0.177, "Glass", sides=16, z=axis)
	k.tube("GlowRing", 0.0207, 0.186, 0.188, "Glow", sides=8, z=axis, inner=0.0178)
	k.box("Turret", (0.055, -0.009, axis + 0.011), (0.075, 0.009, axis + 0.02), "Metal", bevel=0.0015)
	k.box("Pod", (0.04, -0.006, axis + 0.019), (0.1, 0.006, axis + 0.029), "Shell", bevel=0.0015)
	k.box("PodLens", (0.1, -0.003, axis + 0.021), (0.101, 0.003, axis + 0.027), "Glow", bevel=0.0)
	k.box("TurretSide", (0.058, 0.013, axis - 0.004), (0.072, 0.02, axis + 0.004), "Metal", bevel=0.0012)
	k.tube("Eyeglass", 0.0195, -0.046, -0.044, "Glass", sides=16, z=axis)
	k.marker("Eyepiece", (-0.0515, 0.0, axis))   # just behind the eye cup, nearest the eye
	k.marker("Sight", (-0.112, 0.0, axis))
	return k._root


def _longscope(axis: float):
	for x in (0.02, 0.15):
		k.side("Ring", [(x - 0.011, 0.0), (x + 0.011, 0.0), (x + 0.009, axis), (x - 0.009, axis)], 0.026, "Metal", bevel=0.001)
		k.box("RingLever", (x - 0.004, -0.0175, 0.001), (x + 0.006, -0.0135, 0.006), "Accent", bevel=0.0005)
	k.tube("Tube", 0.0145, -0.02, 0.21, "Metal", sides=8, z=axis)
	k.tube("Bell", 0.026, 0.215, 0.27, "Shell", sides=8, z=axis, inner=0.022)
	k.tube("BellTaper", 0.021, 0.19, 0.217, "Metal", sides=8, z=axis)
	k.tube("EyeTaper", 0.0188, -0.026, -0.012, "Metal", sides=8, z=axis)
	k.tube("EyeTube", 0.0233, -0.06, -0.024, "Shell", sides=8, z=axis, inner=0.019)
	k.tube("EyeCup", 0.0236, -0.067, -0.059, "Rubber", sides=40, z=axis, inner=0.0211, bevel=0.0006)
	k.tube("Objective", 0.022, 0.255, 0.257, "Glass", sides=16, z=axis)
	k.tube("GlowRing", 0.0263, 0.266, 0.268, "Glow", sides=8, z=axis, inner=0.0228)
	k.box("Turret", (0.07, -0.01, axis + 0.012), (0.095, 0.01, axis + 0.023), "Metal", bevel=0.0015)
	k.box("TurretSide", (0.073, 0.014, axis - 0.005), (0.092, 0.022, axis + 0.005), "Metal", bevel=0.0012)
	k.box("Pod", (0.04, -0.0065, axis + 0.021), (0.14, 0.0065, axis + 0.032), "Shell", bevel=0.0015)
	k.box("PodLens", (0.14, -0.003, axis + 0.023), (0.141, 0.003, axis + 0.03), "Glow", bevel=0.0)
	k.box("RangeLight", (0.13, -0.0066, axis + 0.024), (0.136, -0.0064, axis + 0.029), "Warn", bevel=0.0)
	k.tube("Eyeglass", 0.0207, -0.063, -0.061, "Glass", sides=16, z=axis)
	k.marker("Eyepiece", (-0.0685, 0.0, axis))
	k.marker("Sight", (-0.133, 0.0, axis))
	return k._root


def longscope():
	return scope(long=True)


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


def angled_grip():
	"""A low angled fore grip: a wedge the palm pushes against, its ramp
	facing back, with a lit strip down the ramp."""
	root = k.begin("Att_AngledGrip")
	k.side("Clamp", [(-0.045, 0.0), (0.045, 0.0), (0.042, -0.01), (-0.042, -0.01)], 0.026, "Metal", bevel=0.001)
	k.side("Body", [(-0.05, -0.008), (0.05, -0.008), (0.046, -0.02), (0.02, -0.034), (-0.004, -0.036), (-0.045, -0.014)],
			0.03, "Polymer", bevel=0.004, segments=2, angle=30.0)
	k.box("Strip", (-0.035, -0.0152, -0.022), (-0.005, -0.0148, -0.018), "Glow", bevel=0.0)
	k.marker("ForeGrip", (0.0, 0.0, -0.028))
	return root


def _magazine(name: str, length: float, curve: float, width: float = 0.06):
	"""A box magazine hanging from the well, curving forward by `curve`
	degrees over its length, with a lit round counter and a ribbed base."""
	front, back = [], []
	for i in range(9):
		u = i / 8
		t = length * u
		a = math.radians(curve * u)
		cx, cz = math.sin(a) * t, -math.cos(a) * t
		front.append((cx + width / 2, cz))
		back.append((cx - width / 2, cz))
	k.side(name, back[:1] + front + list(reversed(back)), 0.027, "Polymer", bevel=0.002)
	k.side("Window", [(front[2][0] - 0.004, front[2][1]), (front[6][0] - 0.004, front[6][1]),
			(front[6][0] - 0.011, front[6][1]), (front[2][0] - 0.011, front[2][1])], 0.0285, "Glow", bevel=0.0)
	k.side("Base", [(back[8][0] - 0.004, back[8][1] + 0.006), (front[8][0] + 0.004, front[8][1] + 0.006),
			(front[8][0] + 0.003, front[8][1] - 0.006), (back[8][0] - 0.003, back[8][1] - 0.006)], 0.031, "Metal", bevel=0.002)
	return back, front


def extended_mag():
	"""A long, curved forty-round box with a metal base."""
	root = k.begin("Att_ExtendedMag")
	_magazine("Body", 0.2, 14.0)
	return root


def quick_mag():
	"""A short box with a coupler collar and a hazard pull tab under it: it
	comes out in one tug."""
	root = k.begin("Att_QuickMag")
	back, front = _magazine("Body", 0.12, 6.0)
	k.box("Collar", (-0.034, -0.016, -0.03), (0.034, 0.016, -0.005), "Metal", bevel=0.0015)
	bx = (back[8][0] + front[8][0]) / 2
	bz = back[8][1] - 0.006
	k.side("PullTab", [(bx - 0.008, bz), (bx + 0.008, bz), (bx + 0.006, bz - 0.022), (bx - 0.006, bz - 0.022)], 0.006,
			"Accent", bevel=0.001, holes=[[(bx - 0.004, bz - 0.008), (bx + 0.004, bz - 0.008), (bx + 0.003, bz - 0.017),
			(bx - 0.003, bz - 0.017)]])
	return root


def drum():
	"""A hex drum side-on below a short feed throat, its core lit."""
	root = k.begin("Att_Drum")
	k.box("Throat", (-0.028, -0.0135, -0.05), (0.028, 0.0135, 0.0), "Polymer", bevel=0.0015)
	r = 0.06
	pts = [(math.cos(math.radians(30 + 60 * i)) * r, -0.05 - r * 0.85 + math.sin(math.radians(30 + 60 * i)) * r)
			for i in range(6)]
	k.side("Drum", pts, 0.05, "Shell", bevel=0.003)
	core = [(x * 0.55, -0.05 - r * 0.85 + (z + 0.05 + r * 0.85) * 0.55) for x, z in pts]
	for y in (-0.0255, 0.0255):
		k.side("Core", core, 0.002, "Glow", y=y, bevel=0.0)
	k.box("Winder", (-0.008, -0.03, -0.05 - r * 0.85 - 0.008), (0.008, -0.026, -0.05 - r * 0.85 + 0.008), "Accent",
			bevel=0.0008)
	return root


def booster():
	"""A short booster: a slim can with three hazard-amber rings and a
	flared cap."""
	root = k.begin("Att_Booster")
	k.tube("Mount", 0.015, 0.0, 0.02, "Metal", sides=12)
	k.tube("Can", 0.016, 0.015, 0.065, "Shell", sides=6, inner=0.005)
	for x in (0.025, 0.038, 0.051):
		k.tube("Ring", 0.0172, x, x + 0.004, "Accent", sides=6)
	k.tube("Cap", 0.021, 0.062, 0.075, "Metal", sides=6, inner=0.006)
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


## Keyed by the attachment's `model` stat in `ItemDB`: the game loads
## `Verge_Att_<key>.glb` for it (`Look._dress_attachment`).
ALL = {"reflex": (reflex, "Optic"), "scope": (scope, "Optic"), "longscope": (longscope, "Optic"),
		"vertical_grip": (vertical_grip, "Underbarrel"), "angled_grip": (angled_grip, "Underbarrel"),
		"suppressor": (suppressor, "Muzzle"), "compensator": (compensator, "Muzzle"), "booster": (booster, "Muzzle"),
		"extended_mag": (extended_mag, "Mag"), "quick_mag": (quick_mag, "Mag"), "drum": (drum, "Mag")}
