"""The Stinger SMG (item tag "smg"): a short, fast gun with the magazine in
its grip, so the off hand has the whole fore end ahead of the guard. The
carbine's fit numbers (the same body holds it)."""

import conventional as c

NAME = "Verge_SMG"


def build():
	c.NAME = NAME
	c.KIND = "smg"
	c.MZ = c.T + 0.27
	return c.build()
