"""The Stinger SMG (item tag "smg"): a short, fast gun with the magazine in
its grip, so the off hand has the whole fore end ahead of the guard. The
carbine's fit numbers (the same body holds it)."""

import conventional as c

NAME = "Verge_SMG"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("STINGER", 0.31, -0.007, 0.0085, -1), ("STINGER", 0.31, -0.007, 0.0085, 1),
		("NO. 2150", 0.31, -0.02, 0.0052, -1), ("NO. 2150", 0.31, -0.02, 0.0052, 1)]


def build():
	c.NAME = NAME
	c.KIND = "smg"
	c.MZ = c.T + 0.27
	return c.build()
