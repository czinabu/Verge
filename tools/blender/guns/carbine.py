"""The Ashfront Carbine (item tag "rifle"): a select-fire bullpup carbine,
the everyday primary. Built round the game's body: the length of pull, grip
rake, sight height and fore end come from `tools/gun_fit`, measured on the
body the game poses. Its arms are short for its height, so the off hand
reaches only some 15 cm ahead of the grip: laid out as a bullpup (Caleb's
call), the magazine and action sit behind the grip in the stock and the
whole fore end ahead of the trigger is free for the off hand or a fitted
grip. Every x is a station from the trigger, so the fit numbers move the
whole gun."""

import math

import gunkit as k

NAME = "Verge_Carbine"

## Fit numbers (metres, degrees).
LOP = 0.39           # butt pad to the trigger's face
RAKE = 18.0          # the pistol grip's lean back from square to the bore
SIGHT = 0.09         # the sights' line over the bore
RAIL = SIGHT - 0.025 # the top rail's top (an optic's dot sits about this far over it)
DROP = 0.075         # the butt pad's middle under the bore (into the shoulder pocket)
FORE = 0.155         # the off hand's palm ahead of the grip
TRIGGER_Z = -0.052   # the finger pad's height on the trigger
GRIP_LEN = 0.105

T = LOP              # the trigger's face
GRIP_X = T - 0.046   # the grip's axis at the trigger's height
RR = T - 0.165       # the receiver's back
FX = GRIP_X + FORE   # the off hand's palm
MZ = T + 0.34        # the muzzle
MAG_X = T - 0.19     # the magazine's middle, behind the grip with a hand's heel of room

## Stencilled on it (`gunskin.dress`).
MARKINGS = [("CARBINE", 0.262, -0.0145, 0.0095, -1), ("NO. 0417", 0.262, -0.0275, 0.0055, -1),
		("CARBINE", 0.262, -0.0145, 0.0095, 1), ("NO. 0417", 0.262, -0.0275, 0.0055, 1),
		("SAFE", 0.325, -0.0235, 0.0045, 1), ("FIRE", 0.363, -0.0235, 0.0045, 1)]
HG_END = None        # where the fore end stops (default: just short of the muzzle)
MAG_LEN = 0.12       # how far the magazine hangs
BARREL_R = 0.0105


def _grip_points() -> list:
	"""The pistol grip's side outline: a raked bar with a palm swell behind,
	a soft finger ridge in front and a flared base."""
	r = math.radians(RAKE)
	d = (-math.sin(r), -math.cos(r))   # down the grip
	f = (math.cos(r), -math.sin(r))    # forward, square to it
	gz = -0.036
	gx = GRIP_X + math.sin(r) * (gz - TRIGGER_Z) / math.cos(r)
	front, back = [], []
	steps = 10
	for i in range(steps + 1):
		t = GRIP_LEN * i / steps
		u = i / steps
		swell = 0.0035 * math.sin(math.pi * min(u / 0.8, 1.0))
		ridge = 0.0022 * math.sin(math.pi * u * 3.0) if 0.15 < u < 0.85 else 0.0
		fo = 0.0235 + ridge * 0.5
		bo = 0.0255 + swell
		if u > 0.9:
			fo += 0.003
			bo += 0.004
		cx, cz = gx + d[0] * t, gz + d[1] * t
		front.append((cx + f[0] * fo, cz + f[1] * fo))
		back.append((cx - f[0] * bo, cz - f[1] * bo))
	# The beavertail: the web of the hand rides up under it.
	top_back = (back[0][0] - 0.012, gz + 0.006)
	return [top_back, (front[0][0], gz + 0.006)] + front + list(reversed(back))


def build():
	root = k.begin(NAME)
	# The butt pad, dropped so it meets the shoulder pocket while the eye is
	# on the sights.
	top, low = -DROP + 0.07, -DROP - 0.066
	k.side("Butt", [(0.0, low), (0.016, low), (0.016, top), (0.0, top - 0.002)], 0.045, "Rubber", bevel=0.004, segments=2)
	# The stock is the receiver: one armoured housing from the pad to past the
	# trigger, the magazine well under the cheek, a sculpted cheek piece on
	# top, and a lower frame of gunmetal.
	front = T + 0.035
	mag0, mag1 = MAG_X - 0.034, MAG_X + 0.034
	k.side("Housing", [(0.016, low + 0.004), (0.016, top + 0.03), (0.06, 0.04), (front, 0.04), (front + 0.012, 0.026),
			(front + 0.012, -0.012), (front - 0.01, -0.03), (GRIP_X + 0.03, -0.036), (mag1 + 0.012, -0.04), (mag1, -0.052),
			(mag0, -0.052), (mag0 - 0.02, -0.06), (0.09, low + 0.03), (0.05, low + 0.006)], 0.048, "Shell", bevel=0.0025,
			segments=2)
	k.side("CheekPiece", [(0.03, top + 0.03), (0.06, 0.044), (0.2, 0.044), (0.215, 0.036), (0.2, 0.03), (0.03, top + 0.02)],
			0.052, "Polymer", bevel=0.004, segments=2)
	k.side("Frame", [(0.04, low + 0.012), (mag0 - 0.022, -0.058), (mag0 - 0.022, -0.045), (0.06, low + 0.03)], 0.05,
			"Metal", bevel=0.002)
	k.side("FrameTop", [(0.06, 0.02), (front + 0.012, 0.02), (front + 0.012, 0.0), (0.06, 0.0)], 0.0505, "Metal",
			bevel=0.0015)
	# Ejection out of the right side well ahead of the cheek, a lit round
	# counter on the left over the magazine, and a hazard mag release behind
	# the well.
	k.box("Port", (T - 0.07, -0.0258, 0.004), (T - 0.015, -0.0248, 0.018), "Steel", bevel=0.0)
	k.box("Counter", (MAG_X - 0.02, 0.0252, 0.004), (MAG_X + 0.02, 0.0262, 0.016), "Glow", bevel=0.0)
	k.box("MagRelease", (mag0 - 0.018, -0.012, -0.066), (mag0 - 0.006, 0.012, -0.056), "Accent", bevel=0.001)
	for s in (-1.0, 1.0):
		k.side("Panel" + ("R" if s < 0 else "L"), [(0.07, low + 0.045), (0.07, 0.01), (mag0 - 0.01, 0.01), (mag0 - 0.01, -0.045)],
				0.003, "Polymer", y=s * 0.0245, bevel=0.0008)
	# The magazine, curving forward a touch like every box magazine (an
	# extended one carries the same curve on), with a lit window.
	pts_f, pts_b = [], []
	for i in range(9):
		u = i / 8
		t = MAG_LEN * u
		cx = MAG_X + math.sin(math.radians(2 + 5 * u)) * t
		cz = -0.05 - math.cos(math.radians(2 + 5 * u)) * t
		pts_f.append((cx + 0.03, cz))
		pts_b.append((cx - 0.03, cz))
	k.side("Magazine", pts_b[:1] + pts_f + list(reversed(pts_b)), 0.027, "Polymer", bevel=0.002)
	k.side("MagazineWindow", [(pts_f[2][0] - 0.004, pts_f[2][1]), (pts_f[6][0] - 0.004, pts_f[6][1]),
			(pts_f[6][0] - 0.011, pts_f[6][1]), (pts_f[2][0] - 0.011, pts_f[2][1])], 0.0285, "Glow", bevel=0.0)
	k.side("MagazineBase", [(pts_b[8][0] - 0.004, pts_b[8][1] + 0.006), (pts_f[8][0] + 0.004, pts_f[8][1] + 0.006),
			(pts_f[8][0] + 0.002, pts_f[8][1] - 0.006), (pts_b[8][0] - 0.002, pts_b[8][1] - 0.006)], 0.03, "Metal")
	# Grip, a long guard running forward to the fore end, and the trigger.
	k.side("GripBody", _grip_points(), 0.031, "Rubber", bevel=0.009, segments=4, angle=30.0)
	g0 = GRIP_X - 0.005
	k.side("Guard", [(g0, -0.034), (T + 0.04, -0.03), (T + 0.04, -0.04), (T + 0.022, -0.07), (g0 + 0.005, -0.07)],
			0.012, "Metal", bevel=0.0015,
			holes=[[(GRIP_X + 0.025, -0.04), (T + 0.016, -0.04), (T + 0.016, -0.047), (T + 0.008, -0.064),
				(GRIP_X + 0.025, -0.064)]])
	k.side("TriggerBlade", [(T - 0.0075, -0.038), (T - 0.0025, -0.038), (T, -0.05), (T - 0.0015, -0.06), (T - 0.0055, -0.06),
			(T - 0.0045, -0.05)], 0.006, "Steel", bevel=0.0008)
	k.box("Selector", (GRIP_X - 0.012, 0.0245, -0.026), (GRIP_X + 0.006, 0.0275, -0.018), "Accent", bevel=0.001)
	# Fore end: a deep faceted shell from the guard to the muzzle shroud, the
	# palm's place on a short underside rail with a hand stop ahead of it,
	# vents and lit strips forward of the hand.
	h0, h1 = front, (HG_END if HG_END else MZ - 0.04)
	hg = k.section("Handguard", [(-0.026, -0.016), (-0.017, -0.032), (0.017, -0.032), (0.026, -0.016), (0.026, 0.028),
			(0.019, 0.0405), (-0.019, 0.0405), (-0.026, 0.028)], h0, h1, "Shell", bevel=0.0015, taper=0.96)
	x = FX + 0.065
	while x < h1 - 0.025:
		for s in (-1.0, 1.0):
			k.cut_box(hg, (x, s * 0.023 - 0.01, -0.004), (x + 0.016, s * 0.023 + 0.01, 0.016))
		x += 0.026
	for s in (-1.0, 1.0):
		k.box("Strip" + ("R" if s < 0 else "L"), (h0 + 0.01, s * 0.0262 - 0.0006, 0.021), (h1 - 0.012, s * 0.0262 + 0.0006,
				0.024), "Glow", bevel=0.0)
	k.rail("UnderRail", FX - 0.035, FX + 0.07, -0.032, down=True)
	k.side("HandStop", [(FX + 0.073, -0.032), (FX + 0.086, -0.032), (FX + 0.086, -0.038), (FX + 0.078, -0.046)], 0.026,
			"Metal", bevel=0.0015)
	k.tube("Shroud", 0.019, h1, min(h1 + 0.03, MZ - 0.022), "Metal", sides=8)
	k.tube("Barrel", BARREL_R, h1, MZ - 0.008, "Metal", sides=20)
	k.tube("Crown", 0.0135, MZ - 0.022, MZ, "Steel", sides=6, inner=0.0055)
	# A raised spine along the top carries the rail up to the sight line.
	rail0, rail1 = 0.07, h1 - 0.005
	k.section("Spine", [(-0.012, 0.039), (0.012, 0.039), (0.012, RAIL - 0.0095), (-0.012, RAIL - 0.0095)], rail0, rail1,
			"Metal", bevel=0.001)
	k.rail("Rail", rail0, rail1, RAIL)
	# Flip-up iron sights on the rail: a thin hex ghost ring at the back, a
	# post between guard ears at the front with a lit tip.
	rs = 0.245
	k.tube("IronRear", 0.0085, rs - 0.003, rs + 0.003, "Metal", sides=6, z=SIGHT, inner=0.0055)
	k.side("IronRearPost", [(rs - 0.008, RAIL), (rs + 0.008, RAIL), (rs + 0.003, SIGHT - 0.0075), (rs - 0.003, SIGHT - 0.0075)],
			0.01, "Metal", bevel=0.0008)
	fs = rail1 - 0.012
	k.side("IronFront", [(fs - 0.007, RAIL), (fs + 0.009, RAIL), (fs + 0.007, RAIL + 0.008), (fs + 0.005, RAIL + 0.008),
			(fs + 0.0035, SIGHT - 0.0015), (fs - 0.0015, SIGHT - 0.0015), (fs - 0.003, RAIL + 0.008), (fs - 0.005, RAIL + 0.008)],
			0.004, "Metal", bevel=0.0004)
	for s in (-1.0, 1.0):
		k.side("IronEar" + ("R" if s < 0 else "L"), [(fs - 0.007, RAIL), (fs + 0.009, RAIL), (fs + 0.007, SIGHT + 0.007),
				(fs - 0.005, SIGHT + 0.007)], 0.003, "Metal", y=s * 0.0085, bevel=0.0005)
	k.box("IronDot", (fs - 0.001, -0.0012, SIGHT - 0.0028), (fs + 0.0015, 0.0012, SIGHT - 0.0005), "Glow", bevel=0.0)
	# Charging handle forward on the left (+Y), where the off hand is, in
	# hazard orange.
	ch = FX + 0.02
	k.side("ChargeHandle", [(ch - 0.012, 0.016), (ch + 0.013, 0.016), (ch + 0.013, 0.03), (ch - 0.005, 0.03)], 0.012,
			"Accent", y=0.031, bevel=0.0015)

	# Markers.
	r = math.radians(RAKE)
	k.marker("Grip", (GRIP_X, 0.0, TRIGGER_Z), up=k.gun_dir(math.sin(r), math.cos(r)))
	k.marker("Trigger", (T, 0.0, TRIGGER_Z))
	k.marker("TriggerRest", (T + 0.02, -0.025, -0.03))
	k.marker("ForeGrip", (FX, 0.0, -0.032))
	k.marker("Stock", (0.0, 0.0, -DROP))
	k.marker("Sight", (rs, 0.0, SIGHT))
	k.marker("MagWell", (MAG_X, 0.0, -0.052), up=k.gun_dir(-math.sin(math.radians(2)), math.cos(math.radians(2))))
	k.marker("Mag", (MAG_X, 0.0, -0.052))
	k.marker("Charge", (ch + 0.004, 0.037, 0.023))
	k.marker("Optic", (0.3, 0.0, RAIL))
	k.marker("Muzzle", (MZ, 0.0, 0.0))
	k.marker("Underbarrel", (FX + 0.012, 0.0, -0.0415))
	return root
