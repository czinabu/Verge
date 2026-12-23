"""The Machine Pistol (item tag "machine_pistol"): the service pistol's grip
and trigger (the same hand, the same fit) under a longer slide with a
ported compensator built on, a long twenty-round magazine out of the grip
and a fire selector. Full auto climbs, so the comp's ports vent up and the
magazine gives the support hand something to clamp."""

import pistol as p
import gunkit as k

NAME = "Verge_MachinePistol"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("HORNET", 0.1, -0.0058, 0.0046, -1), ("HORNET", 0.1, -0.0058, 0.0046, 1),
		("NO. 0925", 0.055, -0.0168, 0.0042, -1), ("NO. 0925", 0.055, -0.0168, 0.0042, 1)]
COMP = 0.034   # the compensator past the slide


def build():
	p.NAME = NAME
	p.L = 0.215
	root = k.begin(NAME)
	p.slide()
	p.frame()
	p.grip(magazine=False)
	p.guard()
	p.sights()
	L = p.L
	# The compensator: a squared block with three top ports and a lit slot.
	comp = k.section("Comp", [(-0.013, -0.011), (0.013, -0.011), (0.013, 0.011), (0.009, 0.017), (-0.009, 0.017),
			(-0.013, 0.011)], L, L + COMP, "Steel", bevel=0.0012)
	for i in range(3):
		x = L + 0.006 + i * 0.009
		k.cut_box(comp, (x, -0.006, 0.006), (x + 0.004, 0.006, 0.03))
	k.box("CompSlot", (L + 0.004, -0.0132, -0.003), (L + 0.028, -0.0128, 0.0), "Glow", bevel=0.0)
	k.tube("CompCrown", 0.0055, L + COMP - 0.002, L + COMP + 0.001, "Steel", sides=16, inner=0.0042)
	# The long magazine: a plain body below the grip with a ribbed base and a
	# lit round counter on the left.
	t0, t1 = p.GRIP_LEN - 0.004, p.GRIP_LEN + 0.07
	k.side("Magazine", [p.along(t0, -0.022), p.along(t0, 0.019), p.along(t1, 0.019), p.along(t1, -0.022)], 0.024,
			"Metal", bevel=0.0015)
	for i in range(3):
		t = t1 - 0.012 - i * 0.012
		k.side("MagazineRib", [p.along(t, -0.0225), p.along(t, 0.0195), p.along(t + 0.004, 0.0195),
				p.along(t + 0.004, -0.0225)], 0.0255, "Shell", bevel=0.0006)
	k.side("MagazineBase", [p.along(t1, -0.025), p.along(t1, 0.022), p.along(t1 + 0.01, 0.022),
			p.along(t1 + 0.01, -0.025)], 0.029, "Shell", bevel=0.002)
	a, b = p.along(t0 + 0.01, -0.012), p.along(t0 + 0.05, -0.004)
	k.box("MagazineWindow", (min(a[0], b[0]), 0.0121, min(a[1], b[1])), (max(a[0], b[0]), 0.0124, max(a[1], b[1])),
			"Glow", bevel=0.0)
	# The fire selector over the grip, hazard orange, both sides.
	k.box("Selector", (0.022, -0.0155, -0.016), (0.034, 0.0155, -0.011), "Accent", bevel=0.0008)
	p.markers(muzzle=COMP)
	return root
