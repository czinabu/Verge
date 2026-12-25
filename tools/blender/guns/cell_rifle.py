"""The Cell Rifle (item tag "energy"): a carried energy rifle, Caleb's pick
"split barrel" from the project's concept pictures. Two dark rails with a
mint line of charge between them stand in for a barrel, and the energy cell
that feeds it stands upright in a cage just ahead of the off hand, where it
is pulled out from below and a fresh one pushed up in its place. It shares
the carbine's hold (length of pull, grip, trigger, sight line and the off
hand's palm), so the same pose holds both."""

import math

import carbine as c
import gunkit as k

NAME = "Verge_CellRifle"

T = c.T              # the trigger's face
GRIP_X = c.GRIP_X
FX = c.FX            # the off hand's palm
RAIL = c.RAIL
SIGHT = c.SIGHT
RR = 0.25            # the receiver's back, where the stock's collar meets it
FE0, FE1 = 0.432, 0.55   # the fore end, under the palm
CELL_X = 0.592       # the cell's middle: as near the palm as the fist allows
CAGE_R = 0.035       # the cage's rings
CELL_R = 0.0245      # the cell
CAGE_TOP, CAGE_LOW = 0.045, -0.05
MZ = 0.815           # the rails' ends

## Stencilled on it (`gunskin.dress`).
MARKINGS = [("CELL RIFLE", 0.325, 0.0165, 0.0085, -1), ("NO. 0186", 0.4, 0.0165, 0.005, -1),
		("CELL RIFLE", 0.325, 0.0165, 0.0085, 1), ("NO. 0186", 0.4, 0.0165, 0.005, 1)]


def _stock() -> None:
	"""An open triangle of polymer behind a dark collar, a cheek pad on top."""
	low = -c.DROP - 0.064
	k.side("Butt", [(0.0, low), (0.016, low), (0.016, 0.022), (0.0, 0.02)], 0.044, "Rubber", bevel=0.004, segments=2)
	for i in range(7):
		z = low + 0.016 + i * 0.02
		k.box("ButtRib%d" % i, (-0.002, -0.019, z), (0.004, 0.019, z + 0.009), "Rubber", bevel=0.0012)
	k.side("StockFrame", [(0.016, low + 0.004), (0.016, 0.022), (0.235, 0.022), (0.235, -0.03), (0.165, -0.044), (0.06, low + 0.014),
			(0.044, low + 0.004)], 0.03, "Polymer", bevel=0.003, segments=2,
			holes=[[(0.042, -0.008), (0.2, -0.008), (0.2, -0.018), (0.15, -0.031), (0.055, -0.103), (0.042, -0.103)]])
	k.side("StockBrace", [(0.042, -0.006), (0.215, -0.006), (0.215, -0.02), (0.14, -0.02), (0.11, -0.012), (0.042, -0.012)], 0.018, "Metal",
			bevel=0.0012)
	for s in (-1.0, 1.0):
		side = "R" if s < 0 else "L"
		k.side("StockPlate" + side, [(0.12, 0.013), (0.222, 0.013), (0.222, -0.02), (0.165, -0.026), (0.135, -0.004)], 0.003, "Metal",
				y=s * 0.0155, bevel=0.0008)
	for x, z in ((0.03, 0.007), (0.03, low + 0.02)):
		k.side("StockPin", [(x + 0.0055 * math.cos(a * math.pi / 4), z + 0.0055 * math.sin(a * math.pi / 4)) for a in range(8)], 0.034,
				"Steel", bevel=0.0008)
	k.side("CheekPiece", [(0.05, 0.018), (0.05, 0.036), (0.058, 0.044), (0.2, 0.044), (0.216, 0.03), (0.216, 0.018)], 0.04, "Shell",
			bevel=0.004, segments=2)
	k.section("Collar", [(-0.024, -0.024), (-0.016, -0.034), (0.016, -0.034), (0.024, -0.024), (0.024, 0.026), (0.015, 0.036),
			(-0.015, 0.036), (-0.024, 0.026)], 0.228, RR + 0.004, "Metal", bevel=0.002)


def _receiver() -> None:
	"""A dark upper that slopes up to the rail over a sand lower."""
	k.side("Upper", [(RR, -0.012), (RR, 0.034), (RR + 0.02, 0.054), (CELL_X - CAGE_R + 0.002, 0.054), (CELL_X - CAGE_R + 0.002, 0.02),
			(FE0, 0.016), (FE0 - 0.004, -0.012)], 0.042, "Metal", bevel=0.0035, segments=2)
	k.side("Lower", [(RR, -0.03), (RR, 0.002), (FE0 - 0.03, 0.002), (FE0 - 0.02, 0.008), (FE0 + 0.006, 0.008), (FE0 + 0.006, -0.038),
			(GRIP_X + 0.03, -0.04), (GRIP_X - 0.045, -0.038), (GRIP_X - 0.07, -0.03)], 0.048, "Shell", bevel=0.003, segments=2)
	for s in (-1.0, 1.0):
		side = "R" if s < 0 else "L"
		# A recessed-looking plate for the stencil and the release lever.
		k.side("NamePlate" + side, [(RR + 0.034, 0.008), (RR + 0.034, 0.026), (FE0 - 0.004, 0.026), (FE0 - 0.004, 0.012), (FE0 - 0.02, 0.008)],
				0.0022, "Metal", y=s * 0.0216, bevel=0.0006)
		k.side("Lever" + side, [(RR - 0.012, -0.017), (RR + 0.012, -0.017), (RR + 0.016, -0.012), (RR + 0.012, -0.007), (RR - 0.012, -0.007)],
				0.005, "Accent", y=s * 0.026, bevel=0.001)
	# The carbine's grip, guard and trigger, so the same fist fits.
	k.side("GripBody", c._grip_points(), 0.031, "Rubber", bevel=0.009, segments=4, angle=30.0)
	g0 = GRIP_X - 0.005
	k.side("Guard", [(g0, -0.034), (T + 0.044, -0.034), (T + 0.044, -0.046), (T + 0.024, -0.07), (g0 + 0.005, -0.07)], 0.012, "Metal",
			bevel=0.0015, holes=[[(GRIP_X + 0.025, -0.042), (T + 0.018, -0.042), (T + 0.018, -0.049), (T + 0.009, -0.064),
				(GRIP_X + 0.025, -0.064)]])
	k.side("TriggerBlade", [(T - 0.0075, -0.038), (T - 0.0025, -0.038), (T, -0.05), (T - 0.0015, -0.06), (T - 0.0055, -0.06),
			(T - 0.0045, -0.05)], 0.006, "Steel", bevel=0.0008)


def _fore_end() -> None:
	"""The palm's place: sand over a polymer cheek, a short rail under it."""
	k.section("Handguard", [(-0.025, -0.018), (-0.016, -0.032), (0.016, -0.032), (0.025, -0.018), (0.025, 0.018), (0.02, 0.026),
			(-0.02, 0.026), (-0.025, 0.018)], FE0, FE1, "Shell", bevel=0.002)
	for s in (-1.0, 1.0):
		k.side("ForePanel" + ("R" if s < 0 else "L"), [(FE0 + 0.006, -0.024), (FE0 + 0.018, 0.002), (FE1 - 0.001, 0.002), (FE1 - 0.001, -0.024)],
				0.004, "Polymer", y=s * 0.0255, bevel=0.001)
	k.rail("UnderRail", FX - 0.035, FX + 0.046, -0.032, down=True)


def _cage() -> None:
	"""The cell's cage: two rings held apart by posts, open below so the cell
	comes out downward, with a hazard latch over the cell on each side."""
	for name, z0, z1 in (("CageTop", CAGE_TOP - 0.013, CAGE_TOP), ("CageLow", CAGE_LOW, CAGE_LOW + 0.014)):
		k.post(name, CAGE_R, z0, z1, "Metal", CELL_X, sides=20, inner=CELL_R + 0.0025, bevel=0.0015)
	for i, deg in enumerate((0, 90, 180, 270)):
		a = math.radians(deg)
		x, y = CELL_X + 0.031 * math.cos(a), 0.031 * math.sin(a)
		wide = 0.005 if deg % 180 else 0.0035
		k.box("CagePost%d" % i, (x - wide, y - (0.0035 if deg % 180 else 0.012), CAGE_LOW + 0.01),
				(x + wide, y + (0.0035 if deg % 180 else 0.012), CAGE_TOP - 0.01), "Metal", bevel=0.001)
	for s in (-1.0, 1.0):
		k.box("Latch" + ("R" if s < 0 else "L"), (CELL_X - 0.0065, s * 0.036 - 0.0025, 0.016), (CELL_X + 0.0065, s * 0.036 + 0.0025, 0.031),
				"Accent", bevel=0.001)
	# The cell itself ("Magazine*": it leaves the gun in the hand).
	k.post("MagazineGlass", CELL_R - 0.0015, CAGE_LOW + 0.004, CAGE_TOP - 0.006, "GlowMint", CELL_X, sides=24, bevel=0.0)
	k.post("MagazineCap", CELL_R, CAGE_TOP - 0.008, CAGE_TOP + 0.006, "Steel", CELL_X, sides=24, bevel=0.0025)
	k.post("MagazineBase", CELL_R, CAGE_LOW - 0.008, CAGE_LOW + 0.007, "Metal", CELL_X, sides=24, bevel=0.0025)


def _rails() -> None:
	"""The split barrel: two channels facing each other over a line of charge."""
	x0 = CELL_X + CAGE_R - 0.004
	for name, up in (("RailUpper", 1.0), ("RailLower", -1.0)):
		prof = [(-0.018, 0.0075), (-0.018, 0.028), (-0.011, 0.036), (0.011, 0.036), (0.018, 0.028), (0.018, 0.0075), (0.0105, 0.0075),
				(0.0105, 0.018), (-0.0105, 0.018), (-0.0105, 0.0075)]
		k.section(name, [(y, z * up) for y, z in (prof if up > 0 else reversed(prof))], x0, MZ, "Metal", bevel=0.0012)
	k.tube("Charge line", 0.0028, x0, MZ - 0.012, "GlowMint", sides=8, bevel=0.0)
	# The block the line springs from, and a tie that keeps the rails apart.
	k.box("Emitter", (x0, -0.0125, -0.016), (x0 + 0.018, 0.0125, 0.016), "Steel", bevel=0.001)
	for s in (-1.0, 1.0):
		k.box("Tie" + ("R" if s < 0 else "L"), (x0 + 0.004, s * 0.0165 - 0.002, -0.012), (x0 + 0.03, s * 0.0165 + 0.002, 0.012), "Metal",
				bevel=0.0008)


def _sights() -> None:
	"""One long rail over receiver, cage and barrel, with the carbine's irons."""
	rail0, rail1 = RR + 0.012, 0.77
	k.rail("Rail", rail0, rail1, RAIL)
	k.section("Spine", [(-0.012, 0.046), (0.012, 0.046), (0.012, RAIL - 0.0095), (-0.012, RAIL - 0.0095)], rail0, rail1, "Metal",
			bevel=0.001)
	k.side("RailFoot", [(rail1 - 0.028, 0.034), (rail1 - 0.004, 0.034), (rail1, 0.05), (rail1 - 0.034, 0.05)], 0.02, "Metal", bevel=0.001)
	rs = 0.275
	k.tube("IronRear", 0.0085, rs - 0.003, rs + 0.003, "Metal", sides=6, z=SIGHT, inner=0.0055)
	k.side("IronRearPost", [(rs - 0.008, RAIL), (rs + 0.008, RAIL), (rs + 0.003, SIGHT - 0.0075), (rs - 0.003, SIGHT - 0.0075)], 0.01,
			"Metal", bevel=0.0008)
	fs = rail1 - 0.012
	k.side("IronFront", [(fs - 0.007, RAIL), (fs + 0.009, RAIL), (fs + 0.007, RAIL + 0.008), (fs + 0.005, RAIL + 0.008),
			(fs + 0.0035, SIGHT - 0.0015), (fs - 0.0015, SIGHT - 0.0015), (fs - 0.003, RAIL + 0.008), (fs - 0.005, RAIL + 0.008)], 0.004,
			"Metal", bevel=0.0004)
	for s in (-1.0, 1.0):
		k.side("IronEar" + ("R" if s < 0 else "L"), [(fs - 0.007, RAIL), (fs + 0.009, RAIL), (fs + 0.007, SIGHT + 0.007),
				(fs - 0.005, SIGHT + 0.007)], 0.003, "Metal", y=s * 0.0085, bevel=0.0005)
	k.box("IronDot", (fs - 0.001, -0.0012, SIGHT - 0.0028), (fs + 0.0015, 0.0012, SIGHT - 0.0005), "GlowMint", bevel=0.0)
	k.marker("Sight", (rs, 0.0, SIGHT))


def build():
	root = k.begin(NAME)
	_stock()
	_receiver()
	_fore_end()
	_cage()
	_rails()
	_sights()
	r = math.radians(c.RAKE)
	k.marker("Grip", (GRIP_X, 0.0, c.TRIGGER_Z), up=k.gun_dir(math.sin(r), math.cos(r)))
	k.marker("Trigger", (T, 0.0, c.TRIGGER_Z))
	k.marker("TriggerRest", (T + 0.02, -0.025, -0.03))
	k.marker("ForeGrip", (FX, 0.0, -0.032))
	k.marker("Stock", (0.0, 0.0, -c.DROP))
	# The cell goes up into the cage from below. No "Mag" marker: a fitted
	# box magazine counts but is not shown, as on the tube-fed shotgun.
	k.marker("MagWell", (CELL_X, 0.0, CAGE_LOW))
	k.marker("Charge", (CELL_X, 0.041, 0.023))
	k.marker("Optic", (0.33, 0.0, RAIL))
	k.marker("Muzzle", (MZ, 0.0, 0.0))
	k.marker("Underbarrel", (FX + 0.004, 0.0, -0.0415))
	return root
