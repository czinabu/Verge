"""The Helion Plasma Launcher (item tag "launcher"): a shoulder-fired
plasma tube. A ceramic tube banded in graphite with lit seams, a flared
emitter at the mouth and a finned exhaust venturi at the back, a shoulder
pad under the rear, a raked pistol grip and a padded rest under the
front for the off hand, a sight box with a lit lens on the left and a
battery pack with a charge strip on the right. Stations follow the old
box model's hand places (`power_parts`)."""

import math

import gunkit as k
import power_parts as p

NAME = "Verge_Helion"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("HELION", 0.5, 0.02, 0.026, -1), ("HELION", 0.5, 0.02, 0.026, 1),
		("STAND CLEAR OF THE REAR", -0.01, 0.02, 0.0085, -1), ("STAND CLEAR OF THE REAR", -0.01, 0.02, 0.0085, 1)]

AXIS_Z = 0.02     # the tube's axis
R = 0.085         # the tube's radius
X0, X1 = -0.175, 0.675
GRIP_X = 0.05
TRIGGER_X = 0.1
TRIGGER_Z = -0.087
FX = 0.38
# Where the eye sits on the shoulder: as high and as far along as the old
# model's sight put it, 0.17 m left of the tube's middle.
EYE_Y = 0.17
EYE_Z = 0.185
SIGHT_X = 0.0


def build():
	root = k.begin(NAME)
	bottom = AXIS_Z - R
	# The tube: ceramic, bored, with three graphite bands and lit seams.
	k.tube("Tube", R, X0, X1, "Shell", sides=28, z=AXIS_Z, inner=R - 0.012)
	for x in (-0.1, 0.25, 0.6):
		p.ring("Band%d" % int(x * 100 + 50), x, R + 0.007, 0.05, "Metal", z=AXIS_Z, inner=R - 0.004)
		for s in (-1.0, 1.0):
			p.ring("Seam%d%s" % (int(x * 100 + 50), "a" if s > 0 else "b"), x + s * 0.027, R + 0.004, 0.004, "Glow",
					z=AXIS_Z, inner=R - 0.004)
	# The emitter: a flared lip at the mouth, lit inside.
	k.tube("Emitter", R + 0.016, X1 - 0.01, X1 + 0.05, "Metal", sides=28, z=AXIS_Z, inner=R - 0.008)
	p.ring("Mouth", X1 + 0.02, R - 0.01, 0.03, "Glow", z=AXIS_Z, inner=R - 0.03)
	# The exhaust: a venturi with fins, and a lit throat.
	k.tube("Venturi", R + 0.01, X0 - 0.07, X0 + 0.01, "Metal", sides=28, z=AXIS_Z, inner=R - 0.006)
	p.ring("Throat", X0 - 0.01, R - 0.015, 0.02, "Glow", z=AXIS_Z, inner=R - 0.04)
	for i in range(4):
		a = math.radians(45 + 90 * i)
		cy, cz = math.cos(a) * (R + 0.012), AXIS_Z + math.sin(a) * (R + 0.012)
		k.box("Fin%d" % i, (X0 - 0.06, cy - 0.004, cz - 0.004), (X0 + 0.02, cy + 0.004, cz + 0.004), "Metal", bevel=0.001)
	# The shoulder pad under the rear of the tube.
	k.side("Shoulder", [(-0.17, bottom + 0.01), (-0.03, bottom + 0.01), (-0.04, bottom - 0.02), (-0.15, bottom - 0.03),
			(-0.17, bottom - 0.015)], 0.06, "Rubber", bevel=0.006, segments=2)
	# The lower: a graphite spine under the tube that carries the grip.
	k.side("Lower", [(-0.03, bottom + 0.012), (0.48, bottom + 0.012), (0.48, bottom - 0.006), (0.46, bottom - 0.012),
			(-0.01, bottom - 0.012)], 0.044, "Metal", bevel=0.002)
	p.grip("Pistol", GRIP_X, TRIGGER_X, bottom - 0.004, TRIGGER_Z)
	# The off hand's rest: a padded ceramic block under the front, a stop
	# ahead of it.
	k.side("Rest", [(0.3, bottom - 0.004), (0.46, bottom - 0.004), (0.46, bottom - 0.02), (0.44, bottom - 0.03),
			(0.32, bottom - 0.03), (0.3, bottom - 0.02)], 0.05, "Shell", bevel=0.004, segments=2)
	for x in (0.33, 0.37, 0.41):
		k.box("Pad%d" % int(x * 100), (x, -0.026, bottom - 0.033), (x + 0.014, 0.026, bottom - 0.029), "Rubber",
				bevel=0.0008)
	k.side("Stop", [(0.46, bottom - 0.02), (0.476, bottom - 0.02), (0.476, bottom - 0.035), (0.466, bottom - 0.05),
			(0.456, bottom - 0.035)], 0.042, "Rubber", bevel=0.003)
	# The sight on the left, out on an arm where the eye is when the tube is
	# on the shoulder (`ActionPose.shoulder_fired`, 0.17 m beside it): an
	# open frame with a lit dot, looked through, never a box in the way.
	k.box("SightMount", (0.12, 0.03, AXIS_Z + R - 0.012), (0.2, 0.08, AXIS_Z + R + 0.012), "Metal", bevel=0.002)
	k.side("SightArm", [(0.13, AXIS_Z + R), (0.19, AXIS_Z + R), (0.2, EYE_Z - 0.03), (0.165, EYE_Z - 0.03)], 0.012,
			"Metal", y=0.085, bevel=0.0015)
	k.box("SightReach", (0.165, 0.08, EYE_Z - 0.036), (0.2, EYE_Y - 0.026, EYE_Z - 0.024), "Metal", bevel=0.0015)
	for s in (-1.0, 1.0):
		k.box("SightCheek" + ("L" if s > 0 else "R"), (0.16, EYE_Y + s * 0.024 - 0.003, EYE_Z - 0.03),
				(0.205, EYE_Y + s * 0.024 + 0.003, EYE_Z + 0.026), "Shell", bevel=0.0015)
	k.box("SightBase", (0.16, EYE_Y - 0.027, EYE_Z - 0.036), (0.205, EYE_Y + 0.027, EYE_Z - 0.024), "Metal",
			bevel=0.0015)
	k.box("SightHood", (0.16, EYE_Y - 0.027, EYE_Z + 0.024), (0.205, EYE_Y + 0.027, EYE_Z + 0.032), "Metal",
			bevel=0.0015)
	k.box("SightDot", (0.2, EYE_Y - 0.0015, EYE_Z - 0.0275), (0.204, EYE_Y + 0.0015, EYE_Z - 0.0235), "Glow", bevel=0.0)
	# What you aim with, on a pane in the middle of the window, dead on the
	# eye's line: there is no crosshair with the sight up.
	k.box("SightPane", (0.194, EYE_Y - 0.0225, EYE_Z - 0.0245), (0.195, EYE_Y + 0.0225, EYE_Z + 0.0245), "ClearGlass", bevel=0.0)
	k.tube("SightRing", 0.0055, 0.1925, 0.193, "Reticle", sides=24, z=EYE_Z, y=EYE_Y, inner=0.0048, bevel=0.0)
	k.box("SightPoint", (0.1925, EYE_Y - 0.0007, EYE_Z - 0.0007), (0.193, EYE_Y + 0.0007, EYE_Z + 0.0007), "Reticle", bevel=0.0)
	# Where the sight sits from the eye, read back (`ActionPose.sight_local`):
	# the eye ends up level with the frame, 0.1 m behind its mark.
	k.marker("Sight", (SIGHT_X, EYE_Y - 0.17, EYE_Z - 0.02))
	# The battery on the right: a graphite pack with a lit charge strip.
	k.box("Battery", (0.06, -R - 0.04, AXIS_Z - 0.035), (0.44, -R + 0.008, AXIS_Z + 0.03), "Metal", bevel=0.004)
	k.box("Charge", (0.08, -R - 0.042, AXIS_Z - 0.006), (0.42, -R - 0.039, AXIS_Z + 0.004), "Glow", bevel=0.0)
	for x in (0.1, 0.4):
		k.box("Strap%d" % int(x * 100), (x, -R - 0.044, AXIS_Z - 0.04), (x + 0.018, -R + 0.01, AXIS_Z + 0.035), "Shell",
				bevel=0.001)
	k.marker("ForeGrip", (FX, 0.0, bottom - 0.03))
	k.marker("Muzzle", (X1 + 0.05, 0.0, AXIS_Z))
	return root
