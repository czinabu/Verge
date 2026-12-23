"""The Breacher Shotgun (item tag "shotgun"): a pump gun with a tube under a
heavy barrel. The pump sits where the off hand reaches (some 15 cm ahead of
the grip on this body), so working it never stretches the arm."""

import conventional as c

NAME = "Verge_Shotgun"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("BREACHER", 0.31, -0.007, 0.0085, -1), ("BREACHER", 0.31, -0.007, 0.0085, 1),
		("NO. 0733", 0.31, -0.02, 0.0052, -1), ("NO. 0733", 0.31, -0.02, 0.0052, 1)]


def build():
	c.NAME = NAME
	c.KIND = "shotgun"
	c.MZ = c.T + 0.4
	return c.build()
