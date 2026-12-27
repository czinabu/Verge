"""Verge's Javelin: the solo hoverbike, a long needle of a hull on two lift
pads, modelled in Blender (DESIGN.md section 8, "New machines"; the look is
row A of the hoverbikes' concept sheet, but its rider lies forward).

Built round the item's own seat, grips and pegs ("bike_javelin" in
`core/items/item_db.gd`) and to the node contract of
`VehicleModel._needle()`:
  - Blender +X = right, +Y = forward (-Z in Godot), +Z = up (+Y in Godot)
  - z = 0 is the ground it floats over: the pads' undersides are at `PAD_Z`,
    where the game hangs the glow (`PADS`), and nothing is lower
  - `ForkBars` turns on the `Steer` pivot at `HEAD`; the two vanes out in
    front (`Fin_L`, `Fin_R`) are its rudders and turn about their own posts
    (`FIN`)
  - The engine's bore is open at the back (`NOZZLE`), for the game's glow
  - Flat plates with cut corners, sand and olive over gunmetal, orange for a
    hand or an eye, thin white light lines

Usage:
  tools/blender/run.sh tools/blender/vehicles/javelin.py -- --out <dir>
  tools/blender/run.sh tools/blender/vehicles/javelin.py -- --export assets/vehicles/verge
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bikekit
from bikekit import PI, TAU, PartBuilder, Plates, _beam, _bolts, _flat, _paint, _panel, _shell, _solid_mat, _strip

HEAD = Vector((0.0, 0.34, 0.90))
GRIP = Vector((0.30, 0.34, 0.99))
PEG = Vector((0.25, -0.90, 0.58))
PADS = (0.80, -1.00)  # The middle of each lift pad, along the hull.
PAD_Z = 0.30
FIN = Vector((0.40, 1.43, 0.66))  # The right vane's post.
NOZZLE = Vector((0.0, -1.60, 0.85))
SIDE = (0, PI * 0.5, 0)  # Lays a cylinder along x.
ALONG = (PI * 0.5, 0, 0)  # Lays one along y.


# ----------------------------------------------------------------- materials

def get_materials() -> dict[str, bpy.types.Material]:
	if "JavelinSand" in bikekit._MAT_CACHE:
		return PALETTE
	PALETTE.update({
		"sand": _paint("JavelinSand", (0.70, 0.61, 0.47), "polymer", 1.6, 0.0),
		"olive": _paint("JavelinOlive", (0.36, 0.39, 0.27), "polymer", 1.6, 0.0),
		"gunmetal": _paint("JavelinGunmetal", (0.29, 0.30, 0.31), "gunmetal", 2.4),
		"rubber": _paint("JavelinRubber", (0.13, 0.13, 0.135), "rubber", 3.0),
		"steel": _solid_mat("JavelinSteel", (0.42, 0.43, 0.45), 0.9, 0.34),
		"orange": _solid_mat("JavelinOrange", (0.80, 0.16, 0.025), 0.0, 0.48),
		"light": _solid_mat("JavelinLight", (0.95, 0.96, 1.0), 0.0, 0.2,
				emit=(0.95, 0.97, 1.0), emit_strength=3.0),
		"tail": _solid_mat("JavelinTail", (0.9, 0.08, 0.05), 0.1, 0.2,
				emit=(1.0, 0.12, 0.06), emit_strength=3.0),
		"glass": _solid_mat("JavelinGlass", (0.30, 0.34, 0.36), 0.0, 0.06, alpha=0.22),
	})
	return PALETTE


PALETTE: dict[str, bpy.types.Material] = {}


# ----------------------------------------------------------------- the pads

def _pad(pb: Plates, y: float) -> None:
	"""A lift pad: a dark skirt, eight sloped sand plates and a deck."""
	def ring(share: float, z: float) -> list:
		x, l, cut = 0.27, 0.29, 0.10
		return [Vector((px * share, y + py * share, z)) for px, py in (
				(x, l - cut), (x - cut, l), (-x + cut, l), (-x, l - cut), (-x, -l + cut), (-x + cut, -l), (x - cut, -l), (x, -l + cut))]
	rings = [ring(0.72, PAD_Z + 0.012), ring(0.90, PAD_Z), ring(0.98, PAD_Z + 0.022), ring(1.0, PAD_Z + 0.055), ring(0.76, PAD_Z + 0.098)]
	for a, b, key in zip(rings, rings[1:], ("rubber", "rubber", "gunmetal", "gunmetal")):
		pb.solid([[a[i], a[(i + 1) % 8], b[(i + 1) % 8], b[i]] for i in range(8)], key)
	pb.solid([list(reversed(rings[0]))], "rubber")
	pb.solid([rings[4]], "gunmetal")
	for i in range(8):
		j = (i + 1) % 8
		out = (rings[3][i] + rings[3][j]) * 0.5 - Vector((0, y, PAD_Z - 0.10))
		pb.clad([rings[3][i], rings[3][j], rings[4][j], rings[4][i]], "sand", out, gap=0.004, lift=0.008)
	pb.clad([p for p in rings[4]], "gunmetal", (0, 0, 1), gap=0.030, lift=0.008)
	# The knuckle it tips on.
	top = PAD_Z + 0.150
	for s in (1.0, -1.0):
		pb.slab([(s * 0.066, y - 0.070, PAD_Z + 0.100), (s * 0.066, y + 0.070, PAD_Z + 0.100), (s * 0.066, y + 0.034, top + 0.036), (s * 0.066, y - 0.034, top + 0.036)],
				0.018, "gunmetal", (s, 0, 0))
	pb.add_cyl(0.034, 0.034, 0.090, Vector((0, y, top)), "steel", rot=SIDE, segs=14)
	pb.add_cyl(0.017, 0.017, 0.152, Vector((0, y, top)), "steel", rot=SIDE, segs=8)
	_bolts(pb, [(s * 0.140, y + t * 0.165, PAD_Z + 0.104) for s in (1, -1) for t in (1, -1)], (0, 0, 1))


def _legs(pb: Plates) -> None:
	"""What carries the pads: a leg and a damper to each, off the frame."""
	front, back = (Vector((0, y, PAD_Z + 0.150)) for y in PADS)
	pb.add_box((0.080, 0.110, 0.090), front + Vector((0, 0, 0.072)), "gunmetal", bevel=0.010)
	for s in (1.0, -1.0):
		x = Vector((s * 0.034, 0, 0))
		pb.add_strut(front + x, (s * 0.070, 0.420, 0.535), 0.017, 0.017, "gunmetal", segs=8)
		pb.add_strut(front.lerp(Vector((0, 0.420, 0.535)), 0.30) + x, front.lerp(Vector((0, 0.420, 0.535)), 0.70) + x * 1.6, 0.024, 0.024, "steel", segs=10)
		_beam(pb, back + x, Vector((s * 0.070, -0.520, 0.560)), 0.052, 0.066, 0.030, "gunmetal")
		pb.add_strut(back + x * 0.6 + Vector((0, 0.03, 0.02)), (s * 0.060, -0.830, 0.720), 0.011, 0.011, "steel", segs=8)
		pb.add_strut(back.lerp(Vector((0, -0.830, 0.720)), 0.45) + x, (s * 0.060, -0.830, 0.720), 0.021, 0.021, "gunmetal", segs=10)


# ----------------------------------------------------------------- the front

def _bars(pb: Plates) -> None:
	"""A yoke over the hull, a crank down each side of it to the grip."""
	pb.add_strut(HEAD + Vector((0, 0, -0.03)), HEAD + Vector((0, 0.0, 0.075)), 0.028, 0.024, "gunmetal", segs=12)
	clamp = HEAD + Vector((0, 0.012, 0.075))
	pb.add_box((0.120, 0.056, 0.030), clamp, "gunmetal", bevel=0.005)
	for s in (1.0, -1.0):
		inner = Vector((s * (GRIP.x - 0.080), GRIP.y + 0.012, GRIP.z))
		tip = Vector((s * (GRIP.x + 0.064), GRIP.y - 0.010, GRIP.z - 0.004))
		pb.add_tube_path([clamp, clamp + Vector((s * 0.090, 0.010, 0.004)), inner], 0.0135, "gunmetal", segs=8)
		pb.add_strut(inner, tip, 0.019, 0.019, "rubber", segs=12)
		pb.add_strut(tip, tip + (tip - inner).normalized() * 0.016, 0.022, 0.018, "orange", segs=12)
		pb.add_box((0.040, 0.040, 0.038), inner + Vector((-s * 0.018, 0, 0)), "gunmetal", bevel=0.004)
		pb.add_tube_path([inner + Vector((-s * 0.010, 0.028, 0)), inner + Vector((s * 0.050, 0.046, -0.004)),
				inner + Vector((s * 0.120, 0.026, -0.010))], [0.007, 0.006, 0.006], "orange", segs=6)


def build_fin(name: str, s: float) -> bpy.types.Object:
	"""One vane: a dark core with a sand plate on each face, leaning out at
	the top, and the hub it turns on."""
	post = Vector((s * FIN.x, FIN.y, FIN.z))
	pb = Plates(name, post)
	face = [(1.250, 0.930), (1.390, 0.950), (1.640, 0.720), (1.640, 0.610), (1.530, 0.415), (1.330, 0.415), (1.285, 0.620)]
	for side in (1.0, -1.0):
		pts = [Vector((s * (FIN.x + (z - FIN.z) * 0.24) + side * 0.010, y, z)) for y, z in face]
		pb.slab(pts, 0.010, "gunmetal", (side, 0, 0))
		# Two plates, parted by a line across under the hub.
		top = [pts[0], pts[1], pts[2], pts[3], pts[6]]
		low = [pts[6], pts[3], pts[4], pts[5]]
		pb.clad(_flat(top), "sand", (side, 0, 0), gap=0.006, lift=0.007)
		pb.clad(_flat(low), "olive" if side == s else "sand", (side, 0, 0), gap=0.006, lift=0.007)
	pb.add_box((0.060, 0.150, 0.062), post, "gunmetal", bevel=0.008)
	pb.add_strut(post + Vector((0, 0, -0.052)), post + Vector((0, 0, 0.052)), 0.014, 0.014, "steel", segs=10)
	pb.slab(_strip(post + Vector((s * 0.031, 0.060, 0)), post + Vector((s * 0.031, -0.060, 0)), 0.016, Vector((s, 0, 0)), 0.004), 0.006, "orange", (s, 0, 0))
	return pb.finish()


def _nose(pb: Plates) -> None:
	"""The long beam, the lamp in its tip, the truss and the olive box under
	it, and the spars the vanes ride on."""
	_shell(pb, [
		(1.290, 0.082, 0.845, 0.800, 0.610, 0.80, 0.90),
		(1.020, 0.098, 0.880, 0.825, 0.605, 0.76, 0.90),
		(0.930, 0.103, 0.890, 0.832, 0.700, 0.75, 0.90),
		(0.480, 0.128, 0.930, 0.860, 0.710, 0.70, 0.90),
	], lambda n, side: "sand", "")
	# The lamp: a tall slot in a dark frame.
	pb.add_box((0.128, 0.022, 0.196), Vector((0, 1.292, 0.722)), "gunmetal", bevel=0.010)
	pb.add_box((0.050, 0.014, 0.150), Vector((0, 1.300, 0.722)), "light", bevel=0.004)
	for s in (1.0, -1.0):
		x = s * 0.074
		low, high = 0.522, 0.700
		_beam(pb, Vector((x, 0.120, 0.500)), Vector((x, 1.040, 0.560)), 0.034, 0.030, 0.026, "gunmetal")
		_beam(pb, Vector((x, 0.120, high)), Vector((x, 1.000, high)), 0.030, 0.026, 0.024, "gunmetal")
		for k in range(3):
			y = 0.200 + k * 0.150
			z = low - 0.004 + k * 0.009
			pb.add_strut((x, y, z), (x, y + 0.075, high), 0.0095, 0.0095, "gunmetal", segs=6)
			pb.add_strut((x, y + 0.075, high), (x, y + 0.150, z + 0.009), 0.0095, 0.0095, "gunmetal", segs=6)
		# The olive box that holds the spars.
		out = Vector((s, 0, 0))
		box = [(s * 0.122, 0.660, 0.735), (s * 0.122, 1.010, 0.720), (s * 0.122, 1.010, 0.585), (s * 0.122, 0.960, 0.545), (s * 0.122, 0.660, 0.545)]
		_panel(pb, box, "olive", out)
		_bolts(pb, [(s * 0.133, 0.690, 0.710), (s * 0.133, 0.690, 0.572), (s * 0.133, 0.975, 0.698)], out)
		hub = Vector((s * FIN.x, FIN.y - 0.050, FIN.z))
		socket = Vector((s * 0.150, 0.880, 0.645))
		pb.add_box((0.052, 0.120, 0.092), socket, "gunmetal", rot=(0, 0, -s * 0.30), bevel=0.008)
		for z in (0.024, -0.024):
			pb.add_strut(socket + Vector((0, 0, z)), hub + Vector((0, 0, z * 0.7)), 0.0125, 0.0105, "steel", segs=8)
		# The light line along the beam's shoulder.
		a, b = Vector((s * 0.090, 1.215, 0.806)), Vector((s * 0.121, 0.560, 0.852))
		pb.slab(_strip(a, b, 0.010, Vector((s, 0, 0.35)), 0.014), 0.008, "light", (s, 0, 0.35))
	pb.add_box((0.236, 0.330, 0.170), Vector((0, 0.835, 0.632)), "gunmetal", bevel=0.010)


def _cowl(pb: Plates) -> None:
	"""The low tank the rider's chest lies along, its pad and the dials."""
	_shell(pb, [
		(0.480, 0.128, 0.930, 0.860, 0.710, 0.70, 0.90),
		(0.220, 0.162, 0.925, 0.850, 0.655, 0.62, 0.75),
		(-0.120, 0.172, 0.905, 0.825, 0.640, 0.62, 0.75),
		(-0.360, 0.120, 0.870, 0.800, 0.690, 0.70, 0.85),
	], lambda n, side: "sand", "")
	pad = [(0.160, 0.070, 0.945, 0.900), (0.080, 0.092, 0.948, 0.890), (-0.160, 0.096, 0.932, 0.870), (-0.330, 0.080, 0.905, 0.840)]
	_cushion(pb, pad)
	for s in (1.0, -1.0):
		vent = Vector((s, 0.0, -0.3))
		for k in range(3):
			p = Vector((s * 0.166, 0.120 - k * 0.012, 0.792 - k * 0.028))
			pb.slab(_strip(p, p + Vector((s * 0.003, -0.140, -0.003)), 0.012, vent, 0.014), 0.012, "rubber", vent)
		# The bracket down the flank, with its orange release.
		a, b = Vector((s * 0.168, 0.300, 0.770)), Vector((s * 0.150, 0.030, 0.520))
		pb.add_strut(a, b, 0.014, 0.012, "steel", segs=8)
		pb.add_cyl(0.026, 0.026, 0.030, a, "gunmetal", rot=SIDE, segs=12)
		pb.add_cyl(0.024, 0.024, 0.034, b, "orange", rot=SIDE, segs=12)
	# The dials, tipped up at the rider, under a scrap of a screen.
	pb.add_profile_x([(0.600, 0.915), (0.500, 0.985), (0.440, 0.925)], 0.120, 0.0, "gunmetal", bevel=0.005)
	face = Vector((0, 0.467, 0.9585))
	up = Vector((0, 0.707, 0.707))
	pb.add_box((0.086, 0.050, 0.004), face, "rubber", rot=(PI * 0.25, 0, 0))
	for wide, at in ((0.062, 0.013), (0.040, 0.0), (0.062, -0.013)):
		pb.add_box((wide, 0.004, 0.004), face + up * at + Vector((0, -0.0014, 0.0014)), "light", rot=(PI * 0.25, 0, 0))
	foot = [(0.088, 0.560, 0.926), (0.050, 0.650, 0.922), (-0.050, 0.650, 0.922), (-0.088, 0.560, 0.926)]
	head = [(0.070, 0.470, 1.045), (0.040, 0.510, 1.066), (-0.040, 0.510, 1.066), (-0.070, 0.470, 1.045)]
	for i in range(3):
		pb.slab(_flat([Vector(p) for p in (foot[i], foot[i + 1], head[i + 1], head[i])]), 0.004, "glass", (1.0 - i, 0.8, 0.4))
		pb.add_strut(foot[i], foot[i + 1], 0.006, 0.006, "gunmetal", segs=6)


def _cushion(pb: Plates, secs: list) -> None:
	"""A pad through `secs` (y, half width, top, bottom)."""
	pb.add_loft([[Vector((hw * 0.78, y, t)), Vector((hw, y, t - 0.024)), Vector((hw * 0.94, y, b)), Vector((-hw * 0.94, y, b)), Vector((-hw, y, t - 0.024)), Vector((-hw * 0.78, y, t))]
			for y, hw, t, b in secs], "rubber", closed_u=True, cap_ends=True)


# ----------------------------------------------------------------- the middle and the back

def _middle(pb: Plates) -> None:
	"""The motor in its cradle, the spine back to the engine, and the pegs."""
	pb.add_box((0.200, 0.460, 0.200), Vector((0, -0.170, 0.570)), "gunmetal", bevel=0.014)
	pb.add_profile_x([(-0.560, 0.545), (-0.440, 0.430), (0.080, 0.430), (0.200, 0.500), (0.200, 0.540), (-0.560, 0.585)], 0.210, 0.0, "gunmetal", bevel=0.010)
	for s in (1.0, -1.0):
		at = Vector((s * 0.110, -0.310, 0.560))
		pb.add_cyl(0.108, 0.108, 0.060, at, "gunmetal", rot=SIDE, segs=26)
		pb.add_cyl(0.086, 0.086, 0.010, at + Vector((s * 0.032, 0, 0)), "steel", rot=SIDE, segs=26)
		pb.add_cyl(0.070, 0.070, 0.012, at + Vector((s * 0.034, 0, 0)), "gunmetal", rot=SIDE, segs=26)
		_bolts(pb, [at + Vector((s * 0.030, math.cos(TAU * k / 6) * 0.097, math.sin(TAU * k / 6) * 0.097)) for k in range(6)], (s, 0, 0), 0.007)
		for y, z, l, h in ((-0.090, 0.600, 0.150, 0.070), (-0.060, 0.505, 0.100, 0.075), (0.050, 0.515, 0.070, 0.060)):
			pb.add_box((0.030, l, h), Vector((s * 0.108, y, z)), "gunmetal", bevel=0.008)
			pb.add_box((0.010, l * 0.72, h * 0.60), Vector((s * 0.124, y, z)), "rubber", bevel=0.003)
		# The cradle's tube, from the truss round under the motor.
		pb.add_tube_path([Vector((s * 0.105, 0.200, 0.505)), Vector((s * 0.118, 0.090, 0.425)), Vector((s * 0.118, -0.430, 0.425)), Vector((s * 0.105, -0.570, 0.560)), Vector((s * 0.090, -0.840, 0.700))],
				0.014, "steel", segs=8)
		pb.add_strut((s * 0.085, -0.300, 0.730), (s * 0.095, -0.880, 0.860), 0.018, 0.018, "gunmetal", segs=8)
		pb.add_strut((s * 0.060, -0.420, 0.620), (s * 0.075, -0.880, 0.790), 0.026, 0.026, "gunmetal", segs=10)
		pb.add_strut((s * 0.060, -0.560, 0.670), (s * 0.068, -0.720, 0.730), 0.032, 0.032, "steel", segs=10)
		# The peg, its stub off the frame, and the plate behind the heel.
		pb.add_strut((s * 0.080, -0.740, 0.640), (s * 0.190, PEG.y, PEG.z - 0.018), 0.016, 0.014, "gunmetal", segs=8)
		pb.add_box((0.125, 0.052, 0.022), Vector((s * 0.247, PEG.y, PEG.z - 0.012)), "steel", bevel=0.004)
		for k in range(4):
			pb.add_box((0.010, 0.050, 0.006), Vector((s * (0.205 + k * 0.028), PEG.y, PEG.z + 0.001)), "rubber")
	pb.add_tube_path([Vector((0.05, -0.430, 0.690)), Vector((0.065, -0.560, 0.780)), Vector((0.045, -0.700, 0.760)), Vector((0.05, -0.850, 0.830))], 0.007, "orange", segs=6)
	# The seat on its rail.
	_shell(pb, [
		(-0.330, 0.105, 0.850, 0.810, 0.745, 0.8, 0.8),
		(-0.620, 0.122, 0.850, 0.810, 0.750, 0.8, 0.8),
		(-0.860, 0.125, 0.900, 0.850, 0.770, 0.8, 0.8),
	], lambda n, side: "sand", "")
	_cushion(pb, [(-0.345, 0.092, 0.892, 0.840), (-0.500, 0.128, 0.888, 0.840), (-0.690, 0.136, 0.905, 0.840), (-0.800, 0.128, 0.965, 0.870), (-0.860, 0.112, 1.040, 0.920)])


def _round_y(pb: Plates, profile: list, c: Vector, key: str, segs: int) -> None:
	"""Turns a closed (y, radius) profile about the hull's length."""
	rings = []
	for i in range(segs + 1):
		a = TAU * (i + 0.5) / segs
		rings.append([Vector((c.x + math.cos(a) * r, y, c.z + math.sin(a) * r)) for y, r in profile])
	pb.add_loft(rings, key, closed_u=True, cap_ends=False)


def _engine(pb: Plates) -> None:
	"""The one big engine: a turbine face, a plated cowl, and the nozzle's
	petals."""
	c = Vector((0, 0, NOZZLE.z))
	_round_y(pb, [(-0.830, 0.090), (-0.850, 0.150), (-1.000, 0.158), (-1.000, 0.060)], c, "gunmetal", 28)
	pb.add_cyl(0.092, 0.092, 0.030, Vector((0, -0.840, c.z)), "steel", rot=ALONG, segs=24)
	for k in range(9):
		a = TAU * k / 9.0
		way = Vector((math.cos(a), 0, math.sin(a)))
		pb.add_box((0.018, 0.090, 0.018), c + way * 0.156 + Vector((0, -0.910, 0)), "steel", rot=(0, -a, 0))
	# The cowl, open under the seat, plated above and down both sides.
	_shell(pb, [
		(-0.900, 0.176, 1.050, 0.930, 0.640, 0.62, 0.66),
		(-1.060, 0.212, 1.085, 0.965, 0.600, 0.62, 0.66),
		(-1.400, 0.186, 1.050, 0.945, 0.660, 0.62, 0.66),
	], lambda n, side: "olive" if (n, side) == (0, "low") else "sand", "")
	# The hump that runs up to it behind the seat.
	_shell(pb, [
		(-0.830, 0.118, 1.050, 0.985, 0.900, 0.70, 0.9),
		(-0.960, 0.150, 1.120, 1.040, 0.940, 0.66, 0.9),
		(-1.230, 0.130, 1.110, 1.040, 0.960, 0.66, 0.9),
		(-1.390, 0.105, 1.060, 1.020, 0.960, 0.66, 0.9),
	], lambda n, side: "sand", "")
	for s in (1.0, -1.0):
		out = Vector((s, 0, -0.35))
		_bolts(pb, [(s * 0.206, -1.110, 0.880), (s * 0.196, -1.350, 0.875), (s * 0.170, -1.110, 0.690)], out)
		vent = Vector((s, 0, 0.75))
		pb.slab(_strip(Vector((s * 0.186, -1.130, 1.006)), Vector((s * 0.176, -1.290, 0.992)), 0.022, vent, 0.014), 0.012, "rubber", vent)
		pb.add_tube_path([Vector((s * 0.075, -0.990, 1.110)), Vector((s * 0.080, -1.030, 1.160)), Vector((s * 0.080, -1.170, 1.160)), Vector((s * 0.075, -1.210, 1.110))], 0.011, "orange", segs=8)
	# The nozzle: a ring, ten petals drawn in at the back, and the bore.
	_round_y(pb, [(-1.370, 0.120), (-1.370, 0.178), (-1.430, 0.178), (-1.430, 0.120)], c, "steel", 30)
	for k in range(10):
		rings = []
		for y, r, half in ((-1.415, 0.172, 0.052), (-1.500, 0.170, 0.050), (NOZZLE.y, 0.136, 0.038)):
			row = []
			for w, d in ((-half, 0.0), (half, 0.0), (half * 0.9, -0.020), (-half * 0.9, -0.020)):
				a = TAU * k / 10.0
				row.append(c + Vector((math.cos(a) * (r + d) - math.sin(a) * w, y, math.sin(a) * (r + d) + math.cos(a) * w)))
			rings.append(row)
		pb.add_loft(rings, "gunmetal", closed_u=True, cap_ends=True)
	_round_y(pb, [(-1.400, 0.0), (-1.400, 0.140), (-1.585, 0.112), (-1.580, 0.104), (-1.470, 0.112), (-1.470, 0.0)], c, "rubber", 30)
	pb.add_box((0.110, 0.016, 0.022), Vector((0, -1.392, 1.040)), "tail", bevel=0.004)


def build_part(name: str, *pieces) -> bpy.types.Object:
	"""One object of several pieces: what moves together is drawn together."""
	pb = Plates(name)
	for piece in pieces:
		piece(pb)
	return pb.finish()


def build_javelin() -> list[bpy.types.Object]:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bikekit._MAT_CACHE.clear()
	PartBuilder.materials = get_materials
	pads = [lambda pb, y=y: _pad(pb, y) for y in PADS]
	objs = [build_part("ForkBars", _bars), build_part("Body", _nose, _cowl, _middle, _engine, _legs, *pads),
			build_fin("Fin_L", -1.0), build_fin("Fin_R", 1.0)]
	bikekit.report("Verge_Javelin", objs)
	return objs


def main() -> None:
	a = bikekit.parse_args()
	objs = build_javelin()
	if a.get("export"):
		bikekit.export_glb("Verge_Javelin", objs, a["export"])
	if a.get("out"):
		bikekit.render_turnaround("javelin", a["out"], samples=int(a.get("samples", 32)))


main()
