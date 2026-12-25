"""The Rail Lance (item tag "railgun"): a power weapon that throws a slug
down two long rails, fired over the shoulder like the Helion (too long
and heavy for a cheek weld, so no stock: a short rear cap). An armoured
receiver with vented side plates, a power cell lying in a cradle on top
with lit bands and twin conduits feeding the rails, a raked pistol grip
and a lower handguard for the off hand, a sight out on the left where the
eye is, then the lance: two bladed rails that close in toward the tip,
lit along their inner faces, ringed by five faceted charge coils that
narrow with them, a keel underneath, and pronged emitters round a lit
spine at the mouth. Stations follow the old box model's hand places
(`power_parts`)."""

import gunkit as k
import power_parts as p

NAME = "Verge_RailLance"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("RAIL LANCE", 0.02, -0.038, 0.015, -1), ("RAIL LANCE", 0.02, -0.038, 0.015, 1),
		("HIGH VOLTAGE", 0.02, 0.018, 0.006, -1), ("HIGH VOLTAGE", 0.02, 0.018, 0.006, 1)]

GRIP_X = -0.08
TRIGGER_X = -0.03
TRIGGER_Z = -0.092
BOTTOM = -0.075   # the receiver's underside
TOP = 0.035       # the receiver's top
MZ = 0.99         # the rails' tips
R0 = 0.26         # where the rails leave the receiver
NARROW = 0.84     # how far the rails close in by the tip (`k.section` taper)
FX = 0.2          # the off hand's palm under the handguard
CELL_Z = TOP + 0.03   # the power cell's axis
CELL_R = 0.028
# Where the eye sits with it on the shoulder: 0.17 m left of the middle
# (`ActionPose.shoulder_fired`, as the Helion), a little ahead of the grip,
# the receiver riding the shoulder.
EYE_X = -0.03
EYE_Y = 0.17
EYE_Z = 0.175
REAR = -0.15      # the receiver's back, a hand's width behind the grip


def _along(x: float) -> float:
	"""How far the rails have closed in at `x` (1 at the receiver)."""
	return 1.0 + (NARROW - 1.0) * (x - R0) / (MZ - R0)


def build():
	root = k.begin(NAME)
	# No shoulder stock: it rides on the shoulder (`ActionPose.shoulder_fired_tags`),
	# so the back ends a hand's width behind the grip (`REAR`) in a short
	# armoured cap with a rubber pad and a lit charge ring.
	k.section("RearCap", [(-0.04, BOTTOM + 0.008), (0.04, BOTTOM + 0.008), (0.04, TOP - 0.016), (0.03, TOP - 0.004),
			(-0.03, TOP - 0.004), (-0.04, TOP - 0.016)], REAR - 0.04, REAR, "Shell", bevel=0.004)
	k.section("RearPad", [(-0.034, BOTTOM + 0.016), (0.034, BOTTOM + 0.016), (0.034, TOP - 0.02), (-0.034, TOP - 0.02)],
			REAR - 0.052, REAR - 0.04, "Rubber", bevel=0.003)
	k.box("RearLight", (REAR - 0.024, -0.0415, -0.03), (REAR - 0.018, 0.0415, 0.0), "Glow", bevel=0.0)
	# Receiver: a chamfered graphite body, its nose stepping down into the
	# rails, with angled ceramic side plates cut with three vents each over
	# a lit charge strip.
	rec = k.section("Receiver", [(-0.045, BOTTOM), (0.045, BOTTOM), (0.045, TOP - 0.012), (0.033, TOP), (-0.033, TOP),
			(-0.045, TOP - 0.012)], REAR, R0, "Metal", bevel=0.002)
	k.cut_box(rec, (-0.06, -0.05, -0.02), (0.08, -0.04, 0.01))
	k.section("Nose", [(-0.05, -0.03), (0.05, -0.03), (0.05, 0.046), (0.04, 0.056), (-0.04, 0.056), (-0.05, 0.046)],
			R0 - 0.02, R0 + 0.03, "Shell", bevel=0.003)
	for s in (-1.0, 1.0):
		n = "L" if s > 0 else "R"
		plate = k.side("Armour" + n, [(REAR + 0.01, BOTTOM + 0.012), (0.12, BOTTOM + 0.012), (0.22, -0.04),
				(0.24, 0.0), (0.22, 0.026), (REAR + 0.05, 0.03), (REAR + 0.01, 0.004)], 0.006, "Shell", y=s * 0.048,
				bevel=0.0015)
		for i in range(3):
			vx = 0.02 + i * 0.045
			k.cut_box(plate, (vx, s * 0.048 - 0.01, 0.006), (vx + 0.028, s * 0.048 + 0.01, 0.014))
			k.box("Vent%s%d" % (n, i), (vx, s * 0.046 - 0.001, 0.006), (vx + 0.028, s * 0.046 + 0.001, 0.014), "Glow",
					bevel=0.0)
		k.box("Strip" + n, (-0.12, s * 0.051 - 0.0012, -0.014), (0.18, s * 0.051 + 0.0012, -0.008), "Glow", bevel=0.0)
	# The power cell: a cylinder lying in a ceramic cradle on top, capped in
	# graphite, three lit bands showing its charge, and twin conduits from
	# its front to the rails.
	k.section("Cradle", [(-0.04, TOP - 0.004), (0.04, TOP - 0.004), (0.04, CELL_Z - 0.004), (0.033, CELL_Z + 0.004),
			(0.026, CELL_Z - 0.008), (-0.026, CELL_Z - 0.008), (-0.033, CELL_Z + 0.004), (-0.04, CELL_Z - 0.004)],
			REAR + 0.02, 0.17, "Shell", bevel=0.003)
	k.tube("Cell", CELL_R, REAR + 0.03, 0.15, "Metal", sides=20, z=CELL_Z, bevel=0.002)
	for i, (x0, x1) in enumerate(((REAR + 0.022, REAR + 0.038), (0.14, 0.158))):
		k.tube("CellCap%d" % i, CELL_R + 0.004, x0, x1, "Steel", sides=20, z=CELL_Z, bevel=0.0015)
	for i in range(3):
		p.ring("CellBand%d" % i, -0.07 + i * 0.065, CELL_R + 0.0015, 0.012, "Glow", z=CELL_Z, inner=CELL_R - 0.004,
				sides=20)
	for s in (-1.0, 1.0):
		k.tube("Conduit" + ("L" if s > 0 else "R"), 0.0055, 0.15, R0 + 0.06, "Steel", sides=10, y=s * 0.02,
				z=CELL_Z + 0.006, bevel=0.0008)
	# The sight out on the left, level with the eye on the shoulder: an
	# open frame on an arm off the cradle, with a lit dot.
	k.side("SightArm", [(0.0, CELL_Z - 0.006), (0.06, CELL_Z - 0.006), (0.06, EYE_Z - 0.03), (0.025, EYE_Z - 0.03)],
			0.012, "Metal", y=0.046, bevel=0.0015)
	k.box("SightReach", (0.025, 0.04, EYE_Z - 0.036), (0.06, EYE_Y - 0.026, EYE_Z - 0.024), "Metal", bevel=0.0015)
	for s in (-1.0, 1.0):
		k.box("SightCheek" + ("L" if s > 0 else "R"), (0.02, EYE_Y + s * 0.024 - 0.003, EYE_Z - 0.03),
				(0.065, EYE_Y + s * 0.024 + 0.003, EYE_Z + 0.026), "Shell", bevel=0.0015)
	k.box("SightBase", (0.02, EYE_Y - 0.027, EYE_Z - 0.036), (0.065, EYE_Y + 0.027, EYE_Z - 0.024), "Metal",
			bevel=0.0015)
	k.box("SightHood", (0.02, EYE_Y - 0.027, EYE_Z + 0.024), (0.065, EYE_Y + 0.027, EYE_Z + 0.032), "Metal",
			bevel=0.0015)
	k.box("SightDot", (0.06, EYE_Y - 0.0015, EYE_Z - 0.0275), (0.064, EYE_Y + 0.0015, EYE_Z - 0.0235), "Glow", bevel=0.0)
	# What you aim with, on a pane in the middle of the window, dead on the
	# eye's line: there is no crosshair with the sight up.
	k.box("SightPane", (0.054, EYE_Y - 0.0225, EYE_Z - 0.0245), (0.055, EYE_Y + 0.0225, EYE_Z + 0.0245), "ClearGlass", bevel=0.0)
	k.tube("SightRing", 0.0055, 0.0525, 0.053, "Reticle", sides=24, z=EYE_Z, y=EYE_Y, inner=0.0048, bevel=0.0)
	k.box("SightPoint", (0.0525, EYE_Y - 0.0007, EYE_Z - 0.0007), (0.053, EYE_Y + 0.0007, EYE_Z + 0.0007), "Reticle", bevel=0.0)
	# Read back as where the eye looks from (`ActionPose.sight_local`): the
	# eye ends up level with the frame, 0.1 m behind this mark.
	k.marker("Sight", (EYE_X - 0.1, EYE_Y - 0.17, EYE_Z - 0.02))
	# Grip, guard and trigger.
	p.grip("Pistol", GRIP_X, TRIGGER_X, BOTTOM, TRIGGER_Z)
	# The lower handguard: a deep ceramic bar under the receiver's front,
	# its underside the off hand's palm, and a hand stop ahead of it.
	k.side("Handguard", [(0.08, BOTTOM + 0.004), (0.33, BOTTOM + 0.004), (0.33, -0.088), (0.31, -0.098),
			(0.1, -0.098), (0.08, -0.088)], 0.05, "Shell", bevel=0.004, segments=2)
	k.side("HandStop", [(0.33, -0.088), (0.345, -0.088), (0.345, -0.1), (0.335, -0.115), (0.325, -0.1)], 0.04,
			"Rubber", bevel=0.003)
	for x in (0.13, 0.17, 0.21, 0.25, 0.29):
		k.box("Rib%d" % int(x * 100), (x, -0.026, -0.1), (x + 0.012, 0.026, -0.097), "Rubber", bevel=0.0008)
	# The rails: two bladed bars that close in toward the tip (the section's
	# taper draws them together), capped in ceramic, lit along the faces
	# that look at each other.
	for s in (-1.0, 1.0):
		n = "L" if s > 0 else "R"
		k.section("Rail" + n, [(s * 0.033, -0.014), (s * 0.052, -0.014), (s * 0.06, -0.004), (s * 0.06, 0.042),
				(s * 0.052, 0.052), (s * 0.033, 0.052)], R0, MZ, "Steel", bevel=0.0015, taper=NARROW)
		k.section("RailCap" + n, [(s * 0.034, 0.052), (s * 0.053, 0.052), (s * 0.05, 0.062), (s * 0.037, 0.062)],
				R0 + 0.02, MZ - 0.05, "Shell", bevel=0.002, taper=NARROW)
		k.section("Inner" + n, [(s * 0.0315, -0.006), (s * 0.033, -0.006), (s * 0.033, 0.046), (s * 0.0315, 0.046)],
				R0 + 0.03, MZ - 0.03, "Glow", bevel=0.0, taper=NARROW)
		# The emitter prongs: each rail's end swept into a point ahead of
		# the tip, lit at its inner face.
		t = NARROW
		k.section("Prong" + n, [(s * 0.033 * t, -0.014 * t), (s * 0.06 * t, -0.004 * t), (s * 0.06 * t, 0.042 * t),
				(s * 0.033 * t, 0.052 * t)], MZ, MZ + 0.05, "Metal", bevel=0.0015, taper=0.82)
		k.box("Tip" + n, (MZ + 0.02, s * 0.03 - 0.002, 0.004), (MZ + 0.045, s * 0.03 + 0.002, 0.032), "Glow",
				bevel=0.0)
	# Five faceted charge coils round both rails, narrowing with them, each
	# lit round its front face.
	for i in range(5):
		x = 0.34 + i * 0.13
		a = _along(x)
		p.ring("Coil%d" % i, x, 0.084 * a, 0.03, "Metal", z=0.02 * a, inner=0.07 * a, sides=8)
		p.ring("CoilLight%d" % i, x + 0.0165, 0.08 * a, 0.004, "Glow", z=0.02 * a, inner=0.074 * a, sides=8)
	# A keel under the rails for the lance's line, and the lit spine down
	# the middle with an emitter collar at the mouth.
	k.side("Keel", [(R0 + 0.02, -0.03), (0.86, -0.012), (0.92, -0.008), (0.9, -0.022), (R0 + 0.06, -0.062),
			(R0 + 0.02, -0.06)], 0.012, "Metal", bevel=0.002)
	k.tube("Spine", 0.008, R0 - 0.01, MZ - 0.02, "Glow", sides=10, z=0.02, bevel=0.0)
	k.tube("Emitter", 0.016, MZ - 0.03, MZ + 0.005, "Steel", sides=16, z=0.017, inner=0.009)
	k.marker("ForeGrip", (FX, 0.0, -0.098))
	k.marker("Muzzle", (MZ + 0.05, 0.0, 0.017))
	return root
