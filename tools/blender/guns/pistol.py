"""The Service Pistol (item tag "sidearm"): the sidearm every life starts
with. A high grip under a low bore so the hand sits close behind the recoil,
a grip raked to keep the wrist straight with the arm out, a long, sharp
trigger reach for the game's long fingers, and lit three-dot sights."""

import math

import gunkit as k

NAME = "Verge_Pistol"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("SERVICE", 0.095, -0.0058, 0.0046, -1), ("SERVICE", 0.095, -0.0058, 0.0046, 1),
		("NO. 1186", 0.045, -0.0168, 0.0042, -1), ("NO. 1186", 0.045, -0.0168, 0.0042, 1)]

RAKE = 20.0          # the grip's lean back from square to the bore
GRIP_TOP = -0.021    # the grip meets the frame
TRIGGER_Z = -0.034   # the finger pad's height on the trigger
GRIP_LEN = 0.098
REACH = 0.068        # the back of the grip to the trigger's face, at the pad's height
SIGHT = 0.027        # the sights' line over the bore
L = 0.2              # the slide's length

GRIP_AT = 0.048      # the grip's axis at the trigger's height
T = GRIP_AT - 0.025 + REACH


def _grip_points() -> list:
	r = math.radians(RAKE)
	d = (-math.sin(r), -math.cos(r))
	f = (math.cos(r), -math.sin(r))
	gx = GRIP_AT + math.sin(r) * (GRIP_TOP - TRIGGER_Z) / math.cos(r)
	front, back = [], []
	steps = 10
	for i in range(steps + 1):
		u = i / steps
		t = GRIP_LEN * u
		swell = 0.003 * math.sin(math.pi * min(u / 0.85, 1.0))
		fo = 0.021 + (0.0015 * math.sin(math.pi * u * 3.0) if 0.2 < u < 0.9 else 0.0)
		bo = 0.024 + swell
		cx, cz = gx + d[0] * t, GRIP_TOP + d[1] * t
		front.append((cx + f[0] * fo, cz + f[1] * fo))
		back.append((cx - f[0] * bo, cz - f[1] * bo))
	# A high beavertail behind the slide: the web of the hand rides up close
	# under the bore.
	return [(back[0][0] - 0.016, GRIP_TOP + 0.009), (back[0][0] - 0.004, GRIP_TOP + 0.011),
			(front[0][0] + 0.01, GRIP_TOP + 0.009)] + front + list(reversed(back))


def along(t: float, o: float) -> tuple:
	"""A point `t` down the grip's axis from where it meets the frame and `o`
	across it (forward positive)."""
	r = math.radians(RAKE)
	gx = GRIP_AT + math.sin(r) * (GRIP_TOP - TRIGGER_Z) / math.cos(r)
	return (gx - math.sin(r) * t + math.cos(r) * o, GRIP_TOP - math.cos(r) * t - math.sin(r) * o)


def build():
	root = k.begin(NAME)
	slide()
	frame()
	grip(magazine=True)
	guard()
	sights()
	markers()
	return root


def slide() -> None:
	# The slide: chamfered on top, a lightening cut forward, serrations at
	# both ends and a lit line down each side.
	slide = k.section("Slide", [(-0.013, -0.011), (0.013, -0.011), (0.013, 0.011), (0.009, 0.019), (-0.009, 0.019),
			(-0.013, 0.011)], 0.0, L, "Metal", bevel=0.0012)
	for i in range(6):
		x = 0.012 + i * 0.0045
		k.cut_box(slide, (x, -0.02, -0.004), (x + 0.0018, 0.02, 0.016))
		x = L - 0.038 + i * 0.0045
		k.cut_box(slide, (x, -0.02, -0.004), (x + 0.0018, 0.02, 0.016))
	k.cut_box(slide, (L - 0.075, -0.0055, 0.012), (L - 0.045, 0.0055, 0.03))
	k.cut_box(slide, (0.07, -0.02, 0.006), (0.12, -0.011, 0.015))   # the ejection port, right side
	k.box("Barrel", (0.072, -0.0055, 0.004), (0.118, 0.0055, 0.014), "Steel", bevel=0.0008)
	k.tube("Crown", 0.0062, L - 0.004, L + 0.001, "Steel", sides=16, inner=0.0042)
	for s in (-1.0, 1.0):
		k.box("Line" + ("R" if s < 0 else "L"), (0.045, s * 0.0131 - 0.0004, 0.0), (L - 0.045, s * 0.0131 + 0.0004, 0.0022),
				"Glow", bevel=0.0)


def frame() -> None:
	# The frame: a polymer lower with a dust cover forward and a rail under it.
	k.side("Frame", [(0.012, -0.011), (L - 0.012, -0.011), (L - 0.012, -0.022), (L - 0.03, -0.026), (T + 0.03, -0.026),
			(0.012, -0.022)], 0.027, "Polymer", bevel=0.0015)
	k.rail("DustRail", T + 0.045, L - 0.016, -0.026, width=0.018, down=True)
	k.box("SlideStop", (T + 0.0, 0.0135, -0.014), (T + 0.028, 0.0165, -0.009), "Accent", bevel=0.0008)


def grip(magazine: bool = True) -> None:
	k.side("GripBody", _grip_points(), 0.03, "Polymer", bevel=0.008, segments=4, angle=30.0)
	# Grip panels of rubber on each side, a palm swell's worth proud.
	panel = [along(0.016, -0.019), along(0.016, 0.015), along(0.086, 0.015), along(0.086, -0.02)]
	k.side("GripPanels", panel, 0.0315, "Rubber", bevel=0.002)
	if not magazine:
		k.side("GripCap", [along(GRIP_LEN - 0.004, -0.026), along(GRIP_LEN - 0.004, 0.023), along(GRIP_LEN + 0.004, 0.022),
				along(GRIP_LEN + 0.004, -0.025)], 0.031, "Metal", bevel=0.002)
		return
	k.side("MagazineBase", [along(GRIP_LEN - 0.002, -0.027), along(GRIP_LEN - 0.002, 0.024), along(GRIP_LEN + 0.008, 0.025),
			along(GRIP_LEN + 0.008, -0.028)], 0.031, "Metal", bevel=0.002)


def guard() -> None:
	# The guard and trigger.
	k.side("Guard", [(T - 0.02, -0.022), (T + 0.03, -0.022), (T + 0.03, -0.032), (T + 0.02, -0.051), (T - 0.02, -0.051)],
			0.011, "Polymer", bevel=0.0015,
			holes=[[(T - 0.014, -0.026), (T + 0.02, -0.026), (T + 0.02, -0.032), (T + 0.013, -0.046), (T - 0.014, -0.046)]])
	k.side("TriggerBlade", [(T - 0.007, -0.024), (T - 0.002, -0.024), (T, -0.034), (T - 0.002, -0.043), (T - 0.006, -0.043),
			(T - 0.0045, -0.034)], 0.0065, "Steel", bevel=0.0008)


def sights() -> None:
	# Three-dot sights: a notched rear and a post, lit.
	rear = k.side("IronRear", [(0.006, 0.018), (0.022, 0.018), (0.022, SIGHT + 0.003), (0.008, SIGHT + 0.004)], 0.02,
			"Metal", bevel=0.0008)
	k.cut_box(rear, (0.0, -0.002, SIGHT - 0.0035), (0.03, 0.002, SIGHT + 0.01))
	for s in (-1.0, 1.0):
		k.box("IronDot" + ("R" if s < 0 else "L"), (0.0055, s * 0.006 - 0.0012, SIGHT - 0.0025), (0.0065, s * 0.006 + 0.0012,
				SIGHT - 0.0005), "Glow", bevel=0.0)
	k.side("IronFront", [(L - 0.02, 0.018), (L - 0.008, 0.018), (L - 0.009, SIGHT), (L - 0.017, SIGHT)], 0.004, "Metal",
			bevel=0.0005)
	k.box("IronFrontDot", (L - 0.0205, -0.0012, SIGHT - 0.0028), (L - 0.0195, 0.0012, SIGHT - 0.0006), "Glow", bevel=0.0)


def markers(muzzle: float = 0.0, mag_well: bool = True) -> None:
	"""`muzzle`: how far a fitted device carries the muzzle past the slide."""
	r = math.radians(RAKE)
	k.marker("Grip", (GRIP_AT, 0.0, TRIGGER_Z), up=k.gun_dir(math.sin(r), math.cos(r)))
	k.marker("Trigger", (T, 0.0, TRIGGER_Z))
	k.marker("TriggerRest", (T + 0.025, -0.0145, -0.016))
	k.marker("ThumbRest", (T + 0.026, 0.0145, -0.018))
	k.marker("Sight", (0.014, 0.0, SIGHT))
	if mag_well:
		k.marker("MagWell", along(GRIP_LEN, 0.0)[:1] + (0.0,) + along(GRIP_LEN, 0.0)[1:], up=k.gun_dir(math.sin(r), math.cos(r)))
	k.marker("Charge", (0.02, 0.0, 0.019))
	k.marker("Muzzle", (L + 0.001 + muzzle, 0.0, 0.0))
