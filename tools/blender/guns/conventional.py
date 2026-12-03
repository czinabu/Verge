"""A conventional long gun (the magazine ahead of the grip, or in it, or a
tube under the barrel), the base the SMG and shotgun are built on; it began
as the first, conventional carbine concept. Built round the game's body: the length of pull, grip
rake, sight height and fore end come from `tools/gun_fit`, measured on the
body the game poses (its arms are short for its height, so the off hand's
place sits close to the magazine and the stock is long enough to reach the
shoulder pocket). Every x is a station from the trigger, so the fit numbers
move the whole gun."""

import math

import gunkit as k

NAME = "Verge_Conventional"
## "rifle" (a box magazine ahead of the guard), "smg" (the magazine in the
## grip) or "shotgun" (a tube under the barrel, a pump for the off hand).
KIND = "rifle"

## Fit numbers (metres, degrees).
LOP = 0.39           # butt pad to the trigger's face
RAKE = 18.0          # the pistol grip's lean back from square to the bore
SIGHT = 0.09         # the sights' line over the bore
RAIL = SIGHT - 0.025 # the top rail's top (an optic's dot sits about this far over it)
DROP = 0.075         # the butt pad's middle under the bore (into the shoulder pocket)
FORE = 0.15          # the off hand's palm ahead of the grip
TRIGGER_Z = -0.052   # the finger pad's height on the trigger
GRIP_LEN = 0.105

T = LOP              # the trigger's face
GRIP_X = T - 0.046   # the grip's axis at the trigger's height
RR = T - 0.165       # the receiver's back
FX = GRIP_X + FORE   # the off hand's palm
MZ = T + 0.47        # the muzzle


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


def _box_mag(mw: float) -> None:
	# Magazine well and magazine: a curved polymer box, raked forward a
	# little, with a lit window down its side.
	k.side("Well", [(mw - 0.042, -0.037), (mw + 0.039, -0.037), (mw + 0.042, -0.052), (mw - 0.044, -0.052)], 0.038,
			"Metal", bevel=0.002)
	front, back = [], []
	for i in range(9):
		u = i / 8
		a = math.radians(5 + 9 * u)
		t = 0.13 * u
		cx = mw + math.sin(math.radians(5 + 4 * u)) * t
		cz = -0.05 - math.cos(math.radians(5 + 4 * u)) * t
		front.append((cx + 0.031 * math.cos(a), cz + 0.031 * math.sin(a)))
		back.append((cx - 0.031 * math.cos(a), cz - 0.031 * math.sin(a)))
	k.side("Magazine", back[:1] + front + list(reversed(back)), 0.027, "Polymer", bevel=0.002)
	k.side("MagazineWindow", [(back[2][0] + 0.03, back[2][1] + 0.004), (back[6][0] + 0.032, back[6][1] + 0.003),
			(back[6][0] + 0.036, back[6][1] - 0.004), (back[2][0] + 0.034, back[2][1] - 0.004)], 0.0285, "Glow", bevel=0.0)
	k.side("MagazineBase", [(back[8][0] - 0.004, back[8][1] + 0.006), (front[8][0] + 0.004, front[8][1] + 0.006),
			(front[8][0] + 0.002, front[8][1] - 0.006), (back[8][0] - 0.002, back[8][1] - 0.006)], 0.03, "Metal")


def build():
	root = k.begin(NAME)
	# Stock: a skeleton stock with a cheek riser and a rubber pad, dropped so
	# the pad meets the shoulder pocket while the eye is on the sights.
	top, low = -DROP + 0.07, -DROP - 0.066
	k.side("Butt", [(0.0, low), (0.016, low), (0.016, top), (0.0, top - 0.002)], 0.043, "Rubber", bevel=0.004, segments=2)
	sx = RR + 0.012
	under = lambda x: low + 0.002 + (x - 0.016) / (sx - 0.016) * (-0.03 - low - 0.002)
	comb = lambda x: top - 0.008 + (x - 0.016) / (sx - 0.066) * (0.02 - top + 0.008)
	k.side("StockBody", [(0.016, low + 0.002), (0.016, top - 0.008), (sx - 0.05, 0.02), (sx, 0.032), (sx, -0.03)],
			0.036, "Polymer", bevel=0.003, segments=2,
			holes=[[(0.04, comb(0.04) - 0.016), (sx - 0.08, comb(sx - 0.08) - 0.016), (sx - 0.03, under(sx - 0.03) + 0.022),
				(sx - 0.055, under(sx - 0.055) + 0.014), (0.04, under(0.04) + 0.016)]])
	k.side("CheekRiser", [(0.035, top - 0.012), (sx - 0.06, 0.016), (sx - 0.045, 0.026), (sx - 0.06, 0.036),
			(0.035, 0.036)], 0.043, "Shell", bevel=0.003, segments=2)
	k.box("StockLatch", (sx - 0.026, -0.0195, -0.012), (sx - 0.006, 0.0195, -0.002), "Accent")
	# Receiver: a metal lower, a chamfered upper and an armoured side shell.
	lf = T + (0.045 if KIND == "shotgun" else 0.13)
	k.side("Lower", [(RR, -0.028), (RR + 0.015, -0.038), (lf, -0.038), (lf + 0.015, -0.022), (lf + 0.015, 0.009),
			(RR, 0.009)], 0.044, "Metal", bevel=0.002)
	upper = k.section("Upper", [(-0.023, 0.008), (0.023, 0.008), (0.023, 0.03), (0.016, 0.0405), (-0.016, 0.0405),
			(-0.023, 0.03)], RR, lf + 0.025, "Metal", bevel=0.0015)
	# The ejection port on the right (-Y) and the bolt behind it.
	k.cut_box(upper, (T + 0.03, -0.03, 0.013), (T + 0.09, -0.017, 0.03))
	k.box("Bolt", (T + 0.032, -0.019, 0.014), (T + 0.088, -0.012, 0.029), "Steel")
	for s in (-1.0, 1.0):
		k.side("Shell" + ("R" if s < 0 else "L"), [(RR + 0.015, -0.03), (T - 0.01, -0.03), (T + 0.005, -0.012),
				(T + 0.005, 0.028), (RR + 0.03, 0.028), (RR + 0.015, 0.014)], 0.004, "Shell", y=s * 0.0245, bevel=0.0012)
	# The round counter on the left of the receiver, toward the eye.
	k.box("Counter", (RR + 0.035, 0.0262, 0.012), (RR + 0.07, 0.0272, 0.024), "Glow", bevel=0.0)
	# Grip, guard and trigger.
	k.side("GripBody", _grip_points(), 0.031, "Rubber", bevel=0.009, segments=4, angle=30.0)
	g0 = GRIP_X - 0.005
	k.side("Guard", [(g0, -0.037), (T + 0.022, -0.037), (T + 0.022, -0.05), (T + 0.012, -0.069), (g0 + 0.005, -0.069)],
			0.011, "Metal", bevel=0.0015,
			holes=[[(GRIP_X + 0.025, -0.041), (T + 0.012, -0.041), (T + 0.012, -0.049), (T + 0.005, -0.063),
				(GRIP_X + 0.025, -0.063)]])
	k.side("TriggerBlade", [(T - 0.0075, -0.039), (T - 0.0025, -0.039), (T, -0.05), (T - 0.0015, -0.06), (T - 0.0055, -0.06),
			(T - 0.0045, -0.05)], 0.006, "Steel", bevel=0.0008)
	k.box("Selector", (GRIP_X - 0.012, 0.022, -0.026), (GRIP_X + 0.006, 0.0262, -0.018), "Accent", bevel=0.001)
	mw = T + 0.058
	mag_up = k.gun_dir(-math.sin(math.radians(5)), math.cos(math.radians(5)))
	if KIND == "rifle":
		_box_mag(mw)
	elif KIND == "smg":
		# The magazine rides in the grip: its base plate shows under it.
		r = math.radians(RAKE)
		gz = -0.036
		gx = GRIP_X + math.sin(r) * (gz - TRIGGER_Z) / math.cos(r)
		bx, bz = gx - math.sin(r) * (GRIP_LEN + 0.004), gz - math.cos(r) * (GRIP_LEN + 0.004)
		k.side("MagazineBase", [(bx - 0.028, bz + 0.006), (bx + 0.026, bz + 0.006 - 0.017), (bx + 0.02, bz - 0.03),
				(bx - 0.03, bz - 0.014)], 0.029, "Metal", bevel=0.002)
		k.box("MagazineWindow", (bx - 0.012, -0.0148, bz - 0.012), (bx + 0.008, 0.0148, bz - 0.009), "Glow", bevel=0.0)
		mw, mag_z = bx, bz
		mag_up = k.gun_dir(math.sin(r), math.cos(r))
	# Fore end: a faceted shell, deep enough under the bore for the palm,
	# with vents and lit strips ahead of the hand, a rail on top and one
	# underneath where the palm (or a fitted grip) goes.
	h0, h1 = lf - 0.005, MZ - 0.085
	if KIND == "shotgun":
		_shotgun_front(lf)
	else:
		_handguard(h0, h1)
	end = lf + 0.03 if KIND == "shotgun" else h1
	# A raised spine along the top carries the rail up to the sight line.
	k.section("Spine", [(-0.012, 0.04), (0.012, 0.04), (0.012, RAIL - 0.0095), (-0.012, RAIL - 0.0095)], RR + 0.015, end,
			"Metal", bevel=0.001)
	k.rail("Rail", RR + 0.015, end, RAIL)
	_sights(RR + 0.03, (MZ - 0.03) if KIND == "shotgun" else end - 0.012)
	_rest(lf, h1, mw)
	return k._root


def under_z() -> float:
	"""The underside where the off hand's palm goes."""
	return {"smg": -0.038, "shotgun": -0.05}.get(KIND, -0.031)


def _handguard(h0: float, h1: float) -> None:
	hg = k.section("Handguard", [(-0.027, -0.018), (-0.018, -0.031), (0.018, -0.031), (0.027, -0.018), (0.027, 0.03),
			(0.02, 0.0405), (-0.02, 0.0405), (-0.027, 0.03)], h0, h1, "Shell", bevel=0.0015)
	x = FX + 0.06
	while x < h1 - 0.03:
		for s in (-1.0, 1.0):
			k.cut_box(hg, (x, s * 0.0235 - 0.01, -0.006), (x + 0.02, s * 0.0235 + 0.01, 0.017))
		x += 0.032
	for s in (-1.0, 1.0):
		k.box("Strip" + ("R" if s < 0 else "L"), (FX + 0.05, s * 0.027 - 0.0006, 0.023), (h1 - 0.012, s * 0.027 + 0.0006,
				0.0262), "Glow", bevel=0.0)
	u = under_z()
	k.rail("UnderRail", FX - 0.03, FX + 0.075, u, down=True)
	k.side("HandStop", [(FX + 0.078, u), (FX + 0.09, u), (FX + 0.09, u - 0.006), (FX + 0.082, u - 0.013)], 0.026, "Metal",
			bevel=0.0015)
	# Barrel, a gas block and a thread protector at the crown.
	k.tube("Barrel", 0.0105, h1, MZ - 0.01, "Metal", sides=20)
	k.tube("GasBlock", 0.016, h1, h1 + 0.02, "Metal", sides=8)
	k.tube("Crown", 0.0135, MZ - 0.025, MZ, "Steel", sides=6, inner=0.0055)


def _shotgun_front(lf: float) -> None:
	"""A heavy barrel over a magazine tube, and a ribbed pump the off hand
	works, its middle where the palm goes."""
	k.tube("Barrel", 0.0145, lf - 0.01, MZ - 0.012, "Metal", sides=20)
	k.tube("Crown", 0.0175, MZ - 0.03, MZ, "Steel", sides=8, inner=0.012)
	k.tube("Tube", 0.0125, lf - 0.01, MZ - 0.06, "Metal", sides=16, z=-0.03)
	k.tube("TubeCap", 0.0145, MZ - 0.06, MZ - 0.045, "Accent", sides=8, z=-0.03)
	k.side("BarrelClamp", [(MZ - 0.07, 0.012), (MZ - 0.05, 0.012), (MZ - 0.05, -0.04), (MZ - 0.07, -0.04)], 0.03, "Metal",
			bevel=0.0015)
	pump = k.section("Pump", [(-0.026, -0.022), (-0.02, -0.05), (0.02, -0.05), (0.026, -0.022), (0.022, 0.006),
			(-0.022, 0.006)], FX - 0.06, FX + 0.07, "Polymer", bevel=0.002)
	x = FX - 0.05
	while x < FX + 0.06:
		k.cut_box(pump, (x, -0.04, -0.047), (x + 0.006, 0.04, -0.043))
		x += 0.013
	for s in (-1.0, 1.0):
		k.box("Strip" + ("R" if s < 0 else "L"), (FX - 0.04, s * 0.0262 - 0.0006, -0.02), (FX + 0.05, s * 0.0262 + 0.0006,
				-0.017), "Glow", bevel=0.0)
	k.rail("UnderRail", FX - 0.02, FX + 0.05, under_z(), down=True)


def _sights(rs: float, fs: float) -> None:
	"""Flip-up iron sights on the rail: a thin hex ghost ring at the back, a
	post between guard ears at the front with a lit tip."""
	k.tube("IronRear", 0.0085, rs - 0.003, rs + 0.003, "Metal", sides=6, z=SIGHT, inner=0.0055)
	k.side("IronRearPost", [(rs - 0.008, RAIL), (rs + 0.008, RAIL), (rs + 0.003, SIGHT - 0.0075), (rs - 0.003, SIGHT - 0.0075)],
			0.01, "Metal", bevel=0.0008)
	base = RAIL if fs < MZ - 0.04 else 0.012
	k.side("IronFront", [(fs - 0.007, base), (fs + 0.009, base), (fs + 0.007, base + 0.008), (fs + 0.005, base + 0.008),
			(fs + 0.0035, SIGHT - 0.0015), (fs - 0.0015, SIGHT - 0.0015), (fs - 0.003, base + 0.008), (fs - 0.005, base + 0.008)],
			0.004, "Metal", bevel=0.0004)
	for s in (-1.0, 1.0):
		k.side("IronEar" + ("R" if s < 0 else "L"), [(fs - 0.007, base), (fs + 0.009, base), (fs + 0.007, SIGHT + 0.007),
				(fs - 0.005, SIGHT + 0.007)], 0.003, "Metal", y=s * 0.0085, bevel=0.0005)
	k.box("IronDot", (fs - 0.001, -0.0012, SIGHT - 0.0028), (fs + 0.0015, 0.0012, SIGHT - 0.0005), "Glow", bevel=0.0)


def _rest(lf: float, h1: float, mw: float) -> None:
	"""The charging handle and the markers."""
	rs = RR + 0.03
	# Charging handle on the left (+Y), hazard orange.
	ch = T + 0.11
	k.side("ChargeHandle", [(ch - 0.012, 0.017), (ch + 0.013, 0.017), (ch + 0.013, 0.032), (ch - 0.005, 0.032)], 0.012,
			"Accent", y=0.029, bevel=0.0015)

	# Markers.
	r = math.radians(RAKE)
	k.marker("Grip", (GRIP_X, 0.0, TRIGGER_Z), up=k.gun_dir(math.sin(r), math.cos(r)))
	k.marker("Trigger", (T, 0.0, TRIGGER_Z))
	k.marker("TriggerRest", (T + 0.012, -0.0225, -0.033))
	k.marker("ForeGrip", (FX, 0.0, under_z()))
	k.marker("Stock", (0.0, 0.0, -DROP))
	k.marker("Sight", (rs, 0.0, SIGHT))
	if KIND == "smg":
		r = math.radians(RAKE)
		gz = -0.036
		gx = GRIP_X + math.sin(r) * (gz - TRIGGER_Z) / math.cos(r)
		bx, bz = gx - math.sin(r) * GRIP_LEN, gz - math.cos(r) * GRIP_LEN
		k.marker("MagWell", (bx, 0.0, bz), up=k.gun_dir(math.sin(r), math.cos(r)))
		k.marker("Mag", (bx, 0.0, bz))
	elif KIND == "shotgun":
		k.marker("MagWell", (lf - 0.04, 0.0, -0.04), up=(0, 1, 0))
	else:
		k.marker("MagWell", (mw, 0.0, -0.052), up=k.gun_dir(-math.sin(math.radians(5)), math.cos(math.radians(5))))
		k.marker("Mag", (mw, 0.0, -0.052))
	k.marker("Charge", (ch + 0.004, 0.035, 0.025))
	k.marker("Optic", (T + 0.03, 0.0, RAIL))
	k.marker("Muzzle", (MZ, 0.0, 0.0))
	k.marker("Underbarrel", (FX + 0.012, 0.0, under_z() - 0.0095))
