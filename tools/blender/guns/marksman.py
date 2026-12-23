"""The Longshot DMR (item tag "marksman"): the carbine's bullpup receiver on
a long free-floated barrel, a short straight magazine of heavy rounds and a
fluted, heavier barrel. The same fit numbers as the carbine (the same body
holds both), so the hands, cheek and shoulder land in the same places and
only the reach of the barrel changes."""

import carbine as c
import gunkit as k

NAME = "Verge_Marksman"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("LONGSHOT", 0.262, -0.0145, 0.009, -1), ("LONGSHOT", 0.262, -0.0145, 0.009, 1),
		("NO. 0288", 0.262, -0.0275, 0.0055, -1), ("NO. 0288", 0.262, -0.0275, 0.0055, 1)]


def build():
	c.NAME = NAME
	c.MZ = c.T + 0.52
	c.HG_END = c.T + 0.3
	c.MAG_LEN = 0.085
	c.BARREL_R = 0.0125
	root = c.build()
	# Flutes down the barrel and a stabiliser collar where it leaves the
	# fore end.
	h1 = c.HG_END
	k.tube("Collar", 0.0165, h1 + 0.03, h1 + 0.05, "Steel", sides=12)
	x = h1 + 0.07
	while x < c.MZ - 0.05:
		k.tube("Flute", 0.0133, x, x + 0.03, "Metal", sides=8)
		x += 0.045
	# A lit range band on the fore end, in the marksman's violet-free cyan.
	k.box("RangeBand", (h1 - 0.06, -0.0005, 0.0405), (h1 - 0.02, 0.0005, 0.042), "Glow", bevel=0.0)
	return root
