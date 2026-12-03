"""The Rail Lance (item tag "railgun"): a power weapon that throws a slug
down two long rails, fired over the shoulder like the Helion (too long
and heavy for a cheek weld, so no stock: a short rear cap). An armoured
receiver, a capacitor
bank on top with three lit cells, a raked pistol grip and a lower
handguard for the off hand, a sight out on the left where the eye is,
then the rails: two bars capped in ceramic,
ringed by six charge coils, with a lit spine between them and lit tips.
Stations follow the old box model's hand places (`power_parts`)."""

import gunkit as k
import power_parts as p

NAME = "Verge_RailLance"

GRIP_X = -0.08
TRIGGER_X = -0.03
TRIGGER_Z = -0.092
BOTTOM = -0.075   # the receiver's underside
TOP = 0.035       # the receiver's top
MZ = 0.99         # the rails' tips
FX = 0.2          # the off hand's palm under the handguard
# Where the eye sits with it on the shoulder: 0.17 m left of the middle
# (`ActionPose.shoulder_fired`, as the Helion), a little ahead of the grip,
# the receiver riding the shoulder.
EYE_X = -0.03
EYE_Y = 0.17
EYE_Z = 0.175
REAR = -0.15      # the receiver's back, a hand's width behind the grip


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
	# Receiver: a chamfered graphite body with ceramic side armour.
	rec = k.section("Receiver", [(-0.045, BOTTOM), (0.045, BOTTOM), (0.045, TOP - 0.012), (0.033, TOP), (-0.033, TOP),
			(-0.045, TOP - 0.012)], REAR, 0.26, "Metal", bevel=0.002)
	k.cut_box(rec, (-0.06, -0.05, -0.02), (0.08, -0.04, 0.01))
	for s in (-1.0, 1.0):
		k.side("Armour" + ("L" if s > 0 else "R"), [(REAR + 0.01, BOTTOM + 0.012), (0.12, BOTTOM + 0.012), (0.2, -0.04),
				(0.2, 0.02), (REAR + 0.03, 0.028), (REAR + 0.01, 0.0)], 0.005, "Shell", y=s * 0.047, bevel=0.0015)
		# A lit charge strip down each side.
		k.box("Strip" + ("L" if s > 0 else "R"), (-0.12, s * 0.049 - 0.0012, -0.012), (0.16, s * 0.049 + 0.0012, -0.006),
				"Glow", bevel=0.0)
	# The capacitor bank on top: a ceramic housing with three lit cells.
	k.section("Capacitor", [(-0.04, TOP), (0.04, TOP), (0.04, TOP + 0.03), (0.028, TOP + 0.042), (-0.028, TOP + 0.042),
			(-0.04, TOP + 0.03)], REAR + 0.02, 0.16, "Shell", bevel=0.003)
	for i in range(3):
		x = -0.1 + i * 0.075
		k.box("Cell%d" % i, (x, -0.022, TOP + 0.04), (x + 0.05, 0.022, TOP + 0.048), "Glow", bevel=0.0)
		k.box("CellRim%d" % i, (x - 0.004, -0.026, TOP + 0.038), (x + 0.054, 0.026, TOP + 0.044), "Metal", bevel=0.001)
	# The sight out on the left, level with the eye on the shoulder: an
	# open frame on an arm off the capacitor, with a lit dot.
	k.side("SightArm", [(0.0, TOP + 0.042), (0.06, TOP + 0.042), (0.06, EYE_Z - 0.03), (0.025, EYE_Z - 0.03)], 0.012,
			"Metal", y=0.034, bevel=0.0015)
	k.box("SightReach", (0.025, 0.028, EYE_Z - 0.036), (0.06, EYE_Y - 0.026, EYE_Z - 0.024), "Metal", bevel=0.0015)
	for s in (-1.0, 1.0):
		k.box("SightCheek" + ("L" if s > 0 else "R"), (0.02, EYE_Y + s * 0.024 - 0.003, EYE_Z - 0.03),
				(0.065, EYE_Y + s * 0.024 + 0.003, EYE_Z + 0.026), "Shell", bevel=0.0015)
	k.box("SightBase", (0.02, EYE_Y - 0.027, EYE_Z - 0.036), (0.065, EYE_Y + 0.027, EYE_Z - 0.024), "Metal",
			bevel=0.0015)
	k.box("SightHood", (0.02, EYE_Y - 0.027, EYE_Z + 0.024), (0.065, EYE_Y + 0.027, EYE_Z + 0.032), "Metal",
			bevel=0.0015)
	k.box("SightDot", (0.06, EYE_Y - 0.0015, EYE_Z - 0.0275), (0.064, EYE_Y + 0.0015, EYE_Z - 0.0235), "Glow", bevel=0.0)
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
	# The rails: two bars from the receiver to the tips, capped in ceramic.
	for s in (-1.0, 1.0):
		n = "L" if s > 0 else "R"
		k.box("Rail" + n, (0.22, s * 0.045 - 0.012, -0.012), (MZ, s * 0.045 + 0.012, 0.05), "Steel", bevel=0.002)
		k.side("RailCap" + n, [(0.24, 0.05), (MZ - 0.04, 0.05), (MZ - 0.02, 0.062), (0.26, 0.068)], 0.03, "Shell",
				y=s * 0.045, bevel=0.003)
		k.box("Tip" + n, (MZ - 0.03, s * 0.045 - 0.014, -0.014), (MZ + 0.01, s * 0.045 + 0.014, 0.052), "Glow", bevel=0.001)
		k.box("Inner" + n, (0.25, s * 0.032 - 0.001, 0.0), (MZ - 0.04, s * 0.032 + 0.001, 0.04), "Glow", bevel=0.0)
	# Six charge coils round both rails, and the lit spine between them.
	for i in range(6):
		p.frame("Coil%d" % i, 0.3 + i * 0.12, 0.068, -0.03, 0.074, 0.012, 0.024, "Metal")
		k.box("CoilLight%d" % i, (0.3 + i * 0.12 - 0.004, -0.06, 0.07), (0.3 + i * 0.12 + 0.004, 0.06, 0.076), "Glow",
				bevel=0.0)
	k.tube("Spine", 0.008, 0.24, MZ - 0.03, "Glow", sides=10, z=0.02, bevel=0.0)
	k.marker("ForeGrip", (FX, 0.0, -0.098))
	k.marker("Muzzle", (MZ + 0.01, 0.0, 0.02))
	return root

