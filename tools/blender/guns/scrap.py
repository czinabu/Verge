"""The Scrap Rifle (item tag "starter"): the free rifle every player owns,
hammered together from salvage on our conventional rifle's frame. Its
grip, trigger, sights, magazine well and markers are the rifle's, so the
hands, poses and attachments fit it as they fit the rest; only the dress
changes: a folded sheet-steel stock, a drilled pipe for a fore end held
on with hose clamps, a patch plate riveted over the receiver, tape on the
grip, butt and magazine, and a power cell taped to its side for the one
lit part. Seven materials, like the others, so it costs no more draws."""

import math

import bpy

import conventional as c
import gunkit as k

NAME = "Verge_Scrap"
## Its atlas (texels a side), and what is stencilled on it (`gunskin.dress`).
ATLAS = 1024
MARKINGS = [("04", 0.315, -0.002, 0.022, -1), ("04", 0.315, -0.002, 0.022, 1)]

## Old material -> salvage material.
REMAP = {"Polymer": "Scrap", "Shell": "Scrap", "Rubber": "Tape"}
## The rifle's parts the salvage replaces.
DROP = ("Butt", "StockBody", "CheekRiser", "StockLatch", "Handguard", "StripR", "StripL", "ShellR", "ShellL",
		"Counter", "MagazineWindow")


def build():
	c.NAME = NAME
	c.KIND = "rifle"
	c.MZ = c.T + 0.44
	root = c.build()
	for name in DROP:
		obj = bpy.data.objects.get(name)
		if obj is not None:
			bpy.data.objects.remove(obj)
	for obj in root.children:
		if obj.type == "MESH":
			for i, mat in enumerate(obj.data.materials):
				if mat is not None and mat.name in REMAP:
					obj.data.materials[i] = k.material(REMAP[mat.name])
	_stock()
	_fore_end()
	_receiver()
	_grip_tape()
	_magazine_tape()
	return root


def _stock() -> None:
	"""A strip of sheet steel folded into a U, the butt end wrapped thick in
	tape for a pad, bolted to the receiver's back."""
	top, low = -c.DROP + 0.066, -c.DROP - 0.062
	sx = c.RR + 0.012
	for s in (-1.0, 1.0):
		k.side("StockPlate" + ("R" if s < 0 else "L"), [(0.018, low + 0.004), (0.018, top - 0.004), (sx, 0.026),
				(sx, -0.028)], 0.004, "Scrap", y=s * 0.0145, bevel=0.0012,
				holes=[[(0.05, top - 0.02), (sx - 0.05, 0.008), (sx - 0.05, -0.012), (0.05, low + 0.024)]])
	# The fold along the bottom, closing the U.
	k.side("StockFold", [(0.018, low + 0.004), (sx, -0.028), (sx, -0.022), (0.018, low + 0.012)], 0.033, "Scrap",
			bevel=0.001)
	k.side("ButtWrap", [(0.0, low + 0.004), (0.024, low), (0.024, top), (0.0, top - 0.004)], 0.042, "Tape",
			bevel=0.005, segments=2)
	for z in (0.012, -0.016):
		k.box("StockBolt" + ("A" if z > 0 else "B"), (sx - 0.014, -0.0185, z - 0.004), (sx - 0.006, 0.0185, z + 0.004),
				"Steel", bevel=0.001)


def _fore_end() -> None:
	"""A length of rusted pipe over the barrel, drilled to let the heat out,
	held to the receiver with two hose clamps, a flat bar under it for the
	palm and the under rail, and a salvaged power cell taped to its left."""
	h0, h1 = c.T + 0.125, c.MZ - 0.085
	pipe = k.tube("Pipe", 0.025, h0, h1, "Rust", sides=10, z=0.006, inner=0.0205)
	x = c.FX + 0.05
	while x < h1 - 0.03:
		k.cut_box(pipe, (x, -0.03, 0.012), (x + 0.012, 0.03, 0.022))
		x += 0.028
	for i, at in enumerate((h0 + 0.02, h1 - 0.022)):
		k.tube("Clamp%d" % i, 0.0268, at, at + 0.009, "Steel", sides=10, z=0.006, inner=0.024)
		k.box("ClampScrew%d" % i, (at, -0.033, 0.0), (at + 0.009, -0.026, 0.012), "Steel", bevel=0.0008)
	u = c.under_z()
	k.box("PalmBar", (c.FX - 0.05, -0.012, u), (c.FX + 0.08, 0.012, -0.017), "Scrap", bevel=0.0015)
	cx0, cx1 = h0 + 0.05, h0 + 0.115
	k.box("Cell", (cx0, 0.024, -0.004), (cx1, 0.036, 0.014), "Glow", bevel=0.0)
	for i, at in enumerate((cx0 + 0.008, cx1 - 0.016)):
		k.box("CellTape%d" % i, (at, 0.022, -0.007), (at + 0.009, 0.038, 0.017), "Tape", bevel=0.0008)
	# A wire from the cell back into the receiver.
	k.box("CellWire", (c.T + 0.08, 0.0255, 0.004), (cx0, 0.028, 0.007), "Accent", bevel=0.0)


def _receiver() -> None:
	"""A patch plate riveted over the left of the receiver, a rusted one on
	the right."""
	rr = c.RR
	t = c.T
	for s, mat in ((1.0, "Scrap"), (-1.0, "Rust")):
		k.side("Patch" + ("L" if s > 0 else "R"), [(rr + 0.02, -0.026), (t - 0.02, -0.03), (t + 0.0, -0.014),
				(t - 0.006, 0.026), (rr + 0.028, 0.024)], 0.003, mat, y=s * 0.0245, bevel=0.0008)
		for x, z in ((rr + 0.03, -0.018), (rr + 0.034, 0.016), (t - 0.024, -0.022), (t - 0.016, 0.018)):
			k.box("Rivet", (x - 0.0025, s * 0.026 - 0.0012, z - 0.0025), (x + 0.0025, s * 0.026 + 0.0012, z + 0.0025),
					"Steel", bevel=0.0)


def _grip_tape() -> None:
	"""Two bands of tape round the grip, square to its rake."""
	r = math.radians(c.RAKE)
	d = (-math.sin(r), -math.cos(r))
	f = (math.cos(r), -math.sin(r))
	gz = -0.036
	gx = c.GRIP_X + math.sin(r) * (gz - c.TRIGGER_Z) / math.cos(r)
	for i, at in enumerate((0.03, 0.07)):
		cx, cz = gx + d[0] * at, gz + d[1] * at
		pts = []
		for fo, do in ((0.027, -0.006), (0.027, 0.006), (-0.029, 0.006), (-0.029, -0.006)):
			pts.append((cx + f[0] * fo + d[0] * do, cz + f[1] * fo + d[1] * do))
		k.side("GripTape%d" % i, pts, 0.034, "Tape", bevel=0.002)


def _magazine_tape() -> None:
	"""A band of tape round the magazine's middle (a spare taped on once)."""
	mw = c.T + 0.058
	u = 0.5
	a = math.radians(5 + 9 * u)
	t = 0.13 * u
	cx = mw + math.sin(math.radians(5 + 4 * u)) * t
	cz = -0.05 - math.cos(math.radians(5 + 4 * u)) * t
	along = (math.sin(a), -math.cos(a))
	across = (math.cos(a), math.sin(a))
	pts = []
	for ao, wo in ((-0.008, -0.033), (-0.008, 0.033), (0.008, 0.033), (0.008, -0.033)):
		pts.append((cx + across[0] * wo + along[0] * ao, cz + across[1] * wo + along[1] * ao))
	k.side("MagazineTape", pts, 0.03, "Tape", bevel=0.0015)
