"""The Skyguard Flak Launcher (item tag "flak"): a boxy bullpup launcher that
throws one 40 mm shell at a time, each bursting by itself beside someone in
the air. Look B of the two Caleb was shown (cream armour, sage furniture, a
faceted shroud round a wide dark bore, and the sensor eye under it that tells
the shell when to burst). The hands, cheek and shoulder land where the
carbine's do: its fit numbers are used as they are, so only the shapes round
them are this gun's own. Every x is a station from the butt."""

import math

import carbine as c
import gunkit as k

NAME = "Verge_Flak"

T, GRIP_X, FX = c.T, c.GRIP_X, c.FX
SIGHT, RAIL = c.SIGHT, c.RAIL
MZ = T + 0.305       # the muzzle, level with the shroud's face
SHROUD = T + 0.082   # where the shroud starts
SHROUD_LOW = -0.035  # its underside, where the off hand's palm lies
BACK = 0.226         # the receiver's back
BORE = 0.0215        # a 40 mm shell and a little air
MAG_X = c.MAG_X      # the magazine's middle, behind the grip
MAG_RAKE = 7.0       # it leans forward going down
MAG_LEN = 0.125
MAG_HALF = 0.036     # half its depth: a shell is as deep as it is wide
EYE_X = MZ - 0.036   # the sensor eye's middle
EYE_Z = SHROUD_LOW - 0.027

## Stencilled on it (`gunskin.dress`).
MARKINGS = [("SKYGUARD", 0.3, 0.004, 0.0105, -1), ("40 MM AIRBURST", 0.3, -0.0095, 0.0055, -1),
		("SKYGUARD", 0.3, 0.004, 0.0105, 1), ("40 MM AIRBURST", 0.3, -0.0095, 0.0055, 1)]


def _octagon(half: float, low: float, high: float, cut: float) -> list:
	"""A box section with its corners cut off, as (y, z) points."""
	return [(-half, low + cut), (-half + cut, low), (half - cut, low), (half, low + cut), (half, high - cut),
			(half - cut, high), (-half + cut, high), (-half, high - cut)]


def _stock() -> None:
	# The butt pad stands where the carbine's does.
	top, low = -c.DROP + 0.07, -c.DROP - 0.066
	k.side("Butt", [(0.0, low - 0.003), (0.014, low - 0.003), (0.014, top - 0.008), (0.0, top - 0.01)], 0.044, "Rubber",
			bevel=0.004, segments=2)
	mag_b = MAG_X - MAG_HALF
	k.side("Housing", [(0.014, low + 0.002), (0.014, 0.014), (0.032, 0.024), (BACK + 0.01, 0.024), (BACK + 0.01, -0.044),
			(MAG_X + MAG_HALF + 0.004, -0.05), (mag_b - 0.004, -0.054), (0.062, low + 0.008), (0.05, low + 0.002)], 0.05,
			"Cream", bevel=0.003, segments=2)
	# The cheek rests on a sage riser along the comb.
	k.side("CheekPiece", [(0.032, 0.02), (0.052, 0.0385), (0.198, 0.0385), (0.214, 0.031), (0.214, 0.024), (0.17, 0.018)],
			0.043, "Sage", bevel=0.005, segments=3)
	# The dark spine that ties the stock to the receiver, a sage panel under
	# it, and a strut's shadow line running down to the heel.
	k.side("Spar", [(0.062, 0.014), (BACK + 0.02, 0.014), (BACK + 0.02, -0.004), (0.062, -0.004)], 0.0535, "Metal",
			bevel=0.0015)
	for s in (-1.0, 1.0):
		n = "R" if s < 0 else "L"
		k.side("StockPanel" + n, [(0.07, -0.006), (0.155, -0.006), (0.155, -0.05), (0.07, -0.098)], 0.004, "Sage",
				y=s * 0.0252, bevel=0.0012)
		k.side("Strut" + n, [(0.05, -0.127), (0.054, -0.121), (0.15, -0.0555), (0.15, -0.063), (0.09, -0.104)], 0.004,
				"Metal", y=s * 0.0246, bevel=0.0008)
		k.box("MagRelease" + n, (BACK - 0.014, s * 0.026 - 0.003, -0.018), (BACK + 0.001, s * 0.026 + 0.003, -0.01),
				"Accent", bevel=0.001)


def _magazine() -> None:
	"""Four fat shells in a raked box, the top one showing through the cut in
	its front corner."""
	r = math.radians(MAG_RAKE)
	d, f = (math.sin(r), -math.cos(r)), (math.cos(r), math.sin(r))

	def at(down: float, fore: float) -> tuple:
		return (MAG_X + d[0] * down + f[0] * fore, -0.046 + d[1] * down + f[1] * fore)

	h = MAG_HALF
	k.side("Magazine", [at(0, -h), at(0, h - 0.022), at(0.018, h - 0.022), at(0.024, h), at(MAG_LEN, h),
			at(MAG_LEN, -h)], 0.046, "Sage", bevel=0.003, segments=2)
	k.tube("MagazineRound", 0.0145, MAG_X + 0.008, MAG_X + h - 0.003, "Brass", sides=20, z=-0.062)
	for s in (-1.0, 1.0):
		n = "R" if s < 0 else "L"
		k.side("MagazineRib" + n, [at(0.012, -h + 0.013), at(0.012, -h + 0.016), at(MAG_LEN - 0.022, -h + 0.016),
				at(MAG_LEN - 0.022, -h + 0.013)], 0.0022, "Metal", y=s * 0.0229, bevel=0.0)
		k.side("MagazineWindow" + n, [at(0.044, h - 0.018), at(0.044, h - 0.0125), at(MAG_LEN - 0.022, h - 0.0125),
				at(MAG_LEN - 0.022, h - 0.018)], 0.002, "Glow", y=s * 0.0229, bevel=0.0)
	k.side("MagazineBase", [at(MAG_LEN - 0.004, -h - 0.003), at(MAG_LEN - 0.004, h + 0.003), at(MAG_LEN + 0.012, h + 0.003),
			at(MAG_LEN + 0.012, -h - 0.003)], 0.05, "Metal", bevel=0.002)


def _receiver() -> None:
	front = SHROUD + 0.002
	body = k.section("Receiver", _octagon(0.0285, -0.038, 0.0395, 0.007), BACK, front, "Metal", bevel=0.0015)
	# The slot the charging handle runs in, on the left where the off hand is.
	k.cut_box(body, (T + 0.03, 0.026, 0.0125), (front - 0.004, 0.032, 0.0235))
	k.box("BoltFace", (T + 0.03, 0.0245, 0.0125), (front - 0.004, 0.0262, 0.0235), "Steel", bevel=0.0)
	# The cases go out of the right side, ahead of the cheek.
	k.cut_box(body, (T + 0.012, -0.032, -0.004), (T + 0.064, -0.0265, 0.024))
	k.box("Port", (T + 0.012, -0.027, -0.004), (T + 0.064, -0.0258, 0.024), "Steel", bevel=0.0)
	for s in (-1.0, 1.0):
		k.side("SidePanel" + ("R" if s < 0 else "L"), [(BACK + 0.014, -0.022), (BACK + 0.026, -0.0325), (T - 0.012, -0.0325),
				(T + 0.002, -0.019), (T + 0.002, 0.009), (T - 0.011, 0.022), (BACK + 0.026, 0.022), (BACK + 0.014, 0.0115)],
				0.0045, "Cream", y=s * 0.0297, bevel=0.0014, segments=2)
	k.side("GripBody", c._grip_points(), 0.031, "Rubber", bevel=0.009, segments=4, angle=30.0)
	g0 = GRIP_X - 0.005
	k.side("Guard", [(g0, -0.034), (T + 0.05, -0.034), (T + 0.05, -0.044), (T + 0.026, -0.07), (g0 + 0.005, -0.07)], 0.013,
			"Metal", bevel=0.0015, holes=[[(GRIP_X + 0.025, -0.04), (T + 0.018, -0.04), (T + 0.018, -0.047),
				(T + 0.009, -0.064), (GRIP_X + 0.025, -0.064)]])
	k.side("TriggerBlade", [(T - 0.0075, -0.038), (T - 0.0025, -0.038), (T, -0.05), (T - 0.0015, -0.06), (T - 0.0055, -0.06),
			(T - 0.0045, -0.05)], 0.006, "Steel", bevel=0.0008)


def _shroud() -> None:
	"""The big faceted shell over the barrel, with the wide bore in its face."""
	outer = _octagon(0.036, SHROUD_LOW, 0.0425, 0.0125)
	k.tube("Barrel", BORE + 0.006, SHROUD, MZ + 0.001, "Metal", sides=32, inner=BORE)
	shell = k.section("Shroud", outer, SHROUD, MZ, "Cream", bevel=0.0022)
	k.cut_box(shell, (MZ - 0.02, -0.0285, -0.0285), (MZ + 0.01, 0.0285, 0.0285))
	k.cut_box(shell, (SHROUD - 0.01, -0.02, -0.02), (MZ, 0.02, 0.02))
	# The face: a dark ring as wide as the shroud lets it be, round the bore.
	k.tube("MuzzleRing", 0.0325, MZ - 0.012, MZ + 0.0025, "Metal", sides=32, inner=BORE, bevel=0.002)
	k.tube("Crown", BORE + 0.0025, MZ - 0.006, MZ + 0.004, "Steel", sides=32, inner=BORE)
	k.box("BoreEnd", (SHROUD + 0.004, -0.022, -0.022), (SHROUD + 0.008, 0.022, 0.022), "Rubber", bevel=0.0)
	# Short catches along the seams, two a side, above and below.
	for s in (-1.0, 1.0):
		for z in (0.0245, -0.0195):
			for x in (SHROUD + 0.026, MZ - 0.034):
				k.box("Catch", (x - 0.009, s * 0.0362 - 0.0008, z - 0.0015), (x + 0.009, s * 0.0362 + 0.0008, z + 0.0015),
						"Sage", bevel=0.0004)


def _eye() -> None:
	"""The sensor eye: a short drum on a saddle, glass at its front, its
	lamp lit behind the lens."""
	k.side("EyeSaddle", [(EYE_X - 0.015, SHROUD_LOW + 0.002), (EYE_X + 0.015, SHROUD_LOW + 0.002), (EYE_X + 0.011, EYE_Z),
			(EYE_X - 0.011, EYE_Z)], 0.022, "Metal", bevel=0.002)
	k.tube("EyeDrum", 0.0195, EYE_X - 0.024, EYE_X + 0.03, "Metal", sides=28, z=EYE_Z, inner=0.0145)
	k.tube("EyeBand", 0.0212, EYE_X - 0.011, EYE_X + 0.011, "Metal", sides=28, z=EYE_Z)
	k.tube("EyeCap", 0.016, EYE_X - 0.031, EYE_X - 0.02, "Rubber", sides=28, z=EYE_Z, bevel=0.002)
	k.tube("EyeLamp", 0.0055, EYE_X + 0.012, EYE_X + 0.016, "Glow", sides=16, z=EYE_Z, bevel=0.0)
	k.tube("EyeLens", 0.0146, EYE_X + 0.022, EYE_X + 0.0245, "Glass", sides=28, z=EYE_Z, bevel=0.0008)


def _irons(rail1: float) -> None:
	rs = 0.256
	k.tube("IronRear", 0.0085, rs - 0.003, rs + 0.003, "Metal", sides=6, z=SIGHT, inner=0.0055)
	k.side("IronRearPost", [(rs - 0.009, RAIL), (rs + 0.009, RAIL), (rs + 0.0035, SIGHT - 0.0075),
			(rs - 0.0035, SIGHT - 0.0075)], 0.011, "Metal", bevel=0.0008)
	fs = rail1 - 0.012
	k.side("IronFront", [(fs - 0.007, RAIL), (fs + 0.007, RAIL), (fs + 0.0035, SIGHT - 0.0015), (fs - 0.0015, SIGHT - 0.0015)],
			0.004, "Metal", bevel=0.0004)
	for s in (-1.0, 1.0):
		k.side("IronEar" + ("R" if s < 0 else "L"), [(fs - 0.009, RAIL), (fs + 0.009, RAIL), (fs + 0.006, SIGHT + 0.008),
				(fs - 0.005, SIGHT + 0.008)], 0.0035, "Metal", y=s * 0.0095, bevel=0.0005)
	k.box("IronDot", (fs - 0.0025, -0.0012, SIGHT - 0.0028), (fs + 0.0015, 0.0012, SIGHT - 0.0005), "Glow", bevel=0.0)
	k.marker("Sight", (rs, 0.0, SIGHT))


def build():
	root = k.begin(NAME)
	_stock()
	_magazine()
	_receiver()
	_shroud()
	_eye()
	# The rail runs the whole top, on a spine up to the sight line.
	rail0, rail1 = BACK + 0.016, MZ - 0.004
	k.section("Spine", [(-0.0125, 0.038), (0.0125, 0.038), (0.0125, RAIL - 0.0095), (-0.0125, RAIL - 0.0095)], rail0, rail1,
			"Metal", bevel=0.001)
	k.rail("Rail", rail0, rail1, RAIL)
	_irons(rail1)
	# The charging handle, forward against the shroud, in hazard orange.
	ch = SHROUD - 0.009
	k.side("ChargeHandle", [(ch - 0.007, 0.0115), (ch + 0.007, 0.0115), (ch + 0.007, 0.0245), (ch - 0.007, 0.0245)], 0.013,
			"Accent", y=0.0335, bevel=0.0015)

	r, m = math.radians(c.RAKE), math.radians(MAG_RAKE)
	k.marker("Grip", (GRIP_X, 0.0, c.TRIGGER_Z), up=k.gun_dir(math.sin(r), math.cos(r)))
	k.marker("Trigger", (T, 0.0, c.TRIGGER_Z))
	k.marker("TriggerRest", (T + 0.02, -0.029, -0.03))
	k.marker("ForeGrip", (FX, 0.0, SHROUD_LOW))
	k.marker("Stock", (0.0, 0.0, -c.DROP))
	k.marker("MagWell", (MAG_X, 0.0, -0.05), up=k.gun_dir(-math.sin(m), math.cos(m)))
	k.marker("Mag", (MAG_X, 0.0, -0.05))
	k.marker("Charge", (ch, 0.04, 0.018))
	k.marker("Optic", (0.31, 0.0, RAIL))
	k.marker("Muzzle", (MZ, 0.0, 0.0))
	k.marker("Underbarrel", (FX + 0.012, 0.0, SHROUD_LOW))
	return root
