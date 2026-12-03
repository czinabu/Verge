"""The Breacher Shotgun (item tag "shotgun"): a pump gun with a tube under a
heavy barrel. The pump sits where the off hand reaches (some 15 cm ahead of
the grip on this body), so working it never stretches the arm."""

import conventional as c

NAME = "Verge_Shotgun"


def build():
	c.NAME = NAME
	c.KIND = "shotgun"
	c.MZ = c.T + 0.4
	return c.build()
