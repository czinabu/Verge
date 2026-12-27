"""Verge's Husky: the snow bike, a ski in front and a track behind, modelled
in Blender (DESIGN.md section 8, "New machines"; the look is row C of its
concept sheet).

Built round the item's own seat, grips and pegs ("bike_husky" in
`core/items/item_db.gd`) and to the node contract of `VehicleModel._sled()`:
  - Blender +X = right, +Y = forward (-Z in Godot), +Z = up (+Y in Godot)
  - `ForkFront` (the ski, its post and the bars) turns on the `Steer` pivot,
    about the line from the bars' stem (`HEAD`) through the ski's own bolt
    (`SKI`), so the ski turns in place; the arms and springs that carry it
    stay on the body
  - The track runs over three rollers (`ROLLERS`), of which `Wheel_Back`
    spins. The band itself lies still: what moves is its lugs, `Belt_0` to
    `Belt_3`, the same lugs a quarter of their spacing further on each time,
    of which the game shows one (`Vehicle._turn_parts`)
  - Flat plates with cut corners, sand and olive over gunmetal, orange for a
    hand or an eye, a warm glow from the heater under the seat

Usage:
  tools/blender/run.sh tools/blender/vehicles/husky.py -- --out <dir>
  tools/blender/run.sh tools/blender/vehicles/husky.py -- --export assets/vehicles/verge
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bikekit
from bikekit import PI, TAU, PartBuilder, Plates, _beam, _bolts, _flat, _fold, _paint, _solid_mat, _strip

HEAD = Vector((0.0, 0.50, 0.98))
SKI = Vector((0.0, 0.98, 0.10))
GRIP = Vector((0.34, 0.36, 1.14))
PEG = Vector((0.27, 0.02, 0.385))
SIDE = (0, PI * 0.5, 0)  # Lays a cylinder along x.

LUG = 0.028  # How far the lugs stand out of the band.
BAND = 0.34  # The track's width.
## The rollers the band runs over, (y, z, the band's outer radius), in the
## order it runs going forward: back along the ground, up round the idler,
## forward over the top and down round the drive.
ROLLERS = [(-0.28, 0.075 + LUG, 0.075), (-1.14, 0.145 + LUG, 0.145), (0.05, 0.360, 0.110)]
LUG_SPACING = 0.11  # About; `TRACK` fits a whole number of them.
PHASES = 4


# ----------------------------------------------------------------- materials

def get_materials() -> dict[str, bpy.types.Material]:
	if "HuskySand" in bikekit._MAT_CACHE:
		return PALETTE
	PALETTE.update({
		"sand": _paint("HuskySand", (0.70, 0.61, 0.47), "polymer", 1.6, 0.0),
		"olive": _paint("HuskyOlive", (0.36, 0.39, 0.27), "polymer", 1.6, 0.0),
		"gunmetal": _paint("HuskyGunmetal", (0.29, 0.30, 0.31), "gunmetal", 2.4),
		"rubber": _paint("HuskyRubber", (0.13, 0.13, 0.135), "rubber", 3.0),
		"steel": _solid_mat("HuskySteel", (0.42, 0.43, 0.45), 0.9, 0.34),
		"orange": _solid_mat("HuskyOrange", (0.80, 0.16, 0.025), 0.0, 0.48),
		"light": _solid_mat("HuskyLight", (0.95, 0.96, 1.0), 0.0, 0.2,
				emit=(0.95, 0.97, 1.0), emit_strength=3.0),
		"heat": _solid_mat("HuskyHeat", (0.9, 0.30, 0.08), 0.0, 0.4,
				emit=(1.0, 0.32, 0.07), emit_strength=3.0),
		"tail": _solid_mat("HuskyTail", (0.9, 0.08, 0.05), 0.1, 0.2,
				emit=(1.0, 0.12, 0.06), emit_strength=3.0),
		"glass": _solid_mat("HuskyGlass", (0.30, 0.34, 0.36), 0.0, 0.06, alpha=0.22),
	})
	return PALETTE


PALETTE: dict[str, bpy.types.Material] = {}


# ----------------------------------------------------------------- the track

class Track:
	"""The band's path round its rollers, by distance along it."""

	def __init__(self, rollers: list):
		self.legs = []  # (length, at(distance) -> (y, z), outward (y, z))
		k = len(rollers)
		outs = []
		for i in range(k):
			(ay, az, ar), (by, bz, br) = rollers[i], rollers[(i + 1) % k]
			dy, dz = by - ay, bz - az
			d = math.hypot(dy, dz)
			uy, uz = dy / d, dz / d
			c = (ar - br) / d
			s = math.sqrt(1.0 - c * c)
			outs.append((uy * c - uz * s, uz * c + uy * s))
		for i in range(k):
			y, z, r = rollers[i]
			ny, nz = rollers[(i + 1) % k][:2]
			nr = rollers[(i + 1) % k][2]
			a0 = math.atan2(outs[i - 1][1], outs[i - 1][0])
			turn = (a0 - math.atan2(outs[i][1], outs[i][0])) % TAU
			self.legs.append((turn * r, "arc", (y, z, r, a0)))
			o = outs[i]
			p = (y + o[0] * r, z + o[1] * r)
			q = (ny + o[0] * nr, nz + o[1] * nr)
			self.legs.append((math.hypot(q[0] - p[0], q[1] - p[1]), "run", (p, q, o)))
		self.length = sum(leg[0] for leg in self.legs)
		self.count = round(self.length / LUG_SPACING)
		self.spacing = self.length / self.count

	def at(self, s: float) -> tuple[Vector, Vector]:
		"""The point on the band's outer face `s` metres along, and outward."""
		s %= self.length
		for length, kind, data in self.legs:
			if s <= length:
				break
			s -= length
		if kind == "arc":
			y, z, r, a0 = data
			a = a0 - s / r
			out = Vector((0, math.cos(a), math.sin(a)))
			return Vector((0, y, z)) + out * r, out
		p, q, o = data
		t = s / length
		return Vector((0, p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)), Vector((0, o[0], o[1]))


TRACK = Track(ROLLERS)


def build_belt(phase: int) -> bpy.types.Object:
	"""The lugs, `phase` quarters of their spacing on: a bar across the band
	with a taller paddle at each side."""
	pb = Plates("Belt_%d" % phase)
	for i in range(TRACK.count):
		p, out = TRACK.at((i + phase / PHASES) * TRACK.spacing)
		turn = (math.atan2(out.z, out.y) - PI * 0.5, 0, 0)
		pb.add_box((BAND * 0.96, 0.024, LUG * 0.7 + 0.004), p + out * (LUG * 0.35 - 0.002), "rubber", rot=turn)
		for s in (1.0, -1.0) if i % 2 else (0.0,):
			pb.add_box((BAND * 0.30, 0.030, LUG + 0.004), p + out * (LUG * 0.5 - 0.002) + Vector((s * BAND * 0.32, 0, 0)), "rubber", rot=turn)
	return pb.finish()


def _roller(pb: Plates, roller: tuple) -> None:
	"""A pair of spoked wheels on one axle."""
	y, z, r = roller
	c = Vector((0, y, z))
	rim = r - 0.016
	for s in (1.0, -1.0):
		at = c + Vector((s * 0.115, 0, 0))
		pb.lathe([(-0.020, rim), (0.020, rim), (0.020, rim - 0.022), (-0.020, rim - 0.022)], at, "gunmetal", segs=24)
		for i in range(5):
			a = TAU * i / 5.0
			way = Vector((0, math.cos(a), math.sin(a)))
			pb.add_strut(at + way * 0.022, at + way * (rim - 0.016), 0.012, 0.010, "steel", segs=6)
		pb.add_cyl(0.030, 0.030, 0.052, at, "steel", rot=SIDE, segs=12)
	pb.add_cyl(0.017, 0.017, 0.30, c, "gunmetal", rot=SIDE, segs=10)


def _running_gear(pb: Plates) -> None:
	"""What the band runs on and is held by, all of it still: the band, the
	rails, the little road wheels, the arms and the spring."""
	n = 72
	rings = []
	hw = BAND * 0.5
	for i in range(n + 1):
		p, out = TRACK.at(TRACK.length * i / n)
		x = Vector((hw, 0, 0))
		rings.append([p + x, p - x, p - x - out * 0.013, p + x - out * 0.013])
	pb.add_loft(rings, "rubber", closed_u=True, cap_ends=False)
	_roller(pb, ROLLERS[2])
	(fy, _fz, _fr), (by, bz, _br), (dy, dz, _dr) = ROLLERS
	for s in (1.0, -1.0):
		x = s * 0.070
		# The rail the band slides along, turned up in front to the drive.
		_beam(pb, Vector((x, by, bz)), Vector((x, by + 0.16, 0.118)), 0.050, 0.044, 0.022, "gunmetal")
		_beam(pb, Vector((x, by + 0.16, 0.118)), Vector((x, fy + 0.05, 0.112)), 0.044, 0.044, 0.022, "gunmetal")
		# Road wheels, outside the rails where they show.
		for y in (fy, fy - 0.24, fy - 0.48):
			c = Vector((s * 0.118, y, 0.062 + LUG + 0.013))
			pb.add_cyl(0.062, 0.062, 0.030, c, "rubber", rot=SIDE, segs=18)
			pb.add_cyl(0.044, 0.044, 0.034, c, "gunmetal", rot=SIDE, segs=18)
			pb.add_cyl(0.015, 0.015, 0.044, c, "steel", rot=SIDE, segs=6)
		# Two arms up to the tunnel, and the spring between them.
		pb.add_strut((x, fy - 0.10, 0.120), (s * 0.130, fy + 0.10, 0.430), 0.014, 0.014, "steel", segs=8)
		pb.add_strut((x, fy - 0.60, 0.120), (s * 0.130, fy - 0.34, 0.470), 0.014, 0.014, "steel", segs=8)
		a, b = Vector((s * 0.045, fy - 0.52, 0.135)), Vector((s * 0.045, fy - 0.20, 0.300))
		pb.add_strut(a, b, 0.010, 0.010, "steel", segs=8)
		for k in range(8):
			p = a.lerp(b, 0.10 + k * 0.105)
			pb.add_strut(p, p + (b - a) * 0.055, 0.026, 0.026, "orange", segs=10)
		# The drive's side plate, hung off the tunnel.
		pb.slab([(s * 0.190, dy + 0.085, dz + 0.120), (s * 0.190, dy + 0.060, dz - 0.050), (s * 0.190, dy - 0.060, dz - 0.050), (s * 0.190, dy - 0.130, dz + 0.120)],
				0.012, "gunmetal", (s, 0, 0))
		pb.add_cyl(0.034, 0.034, 0.012, Vector((s * 0.194, dy, dz)), "steel", rot=SIDE, segs=8)


# ----------------------------------------------------------------- the front

def _ski(pb: Plates) -> None:
	"""All that turns at the ground: the ski, its saddle and the post."""
	# The blade: flat under the bolt, turned up at the tip and a little at
	# the heel. (y, z underneath, half width)
	line = [(0.440, 0.040, 0.070), (0.540, 0.013, 0.092), (1.200, 0.013, 0.095), (1.330, 0.030, 0.092), (1.440, 0.080, 0.080), (1.530, 0.152, 0.056)]
	blade, rims = [], ([], [])
	for y, z, hw in line:
		blade.append([Vector((hw, y, z)), Vector((hw, y, z + 0.014)), Vector((-hw, y, z + 0.014)), Vector((-hw, y, z))])
		for k, s in enumerate((1.0, -1.0)):
			rims[k].append(Vector((s * (hw - 0.007), y, z + 0.020)))
	pb.add_loft(blade, "gunmetal", closed_u=True, cap_ends=True)
	for rim in rims:
		pb.add_tube_path(rim, 0.011, "gunmetal", segs=6)
	# A stiffening rib along the top and the runner that bites underneath.
	pb.add_profile_x([(0.560, 0.026), (0.700, 0.058), (1.200, 0.058), (1.360, 0.048), (1.300, 0.030), (1.200, 0.026)], 0.030, 0.0, "steel")
	pb.add_profile_x([(0.560, 0.014), (0.620, 0.0), (1.180, 0.0), (1.250, 0.016)], 0.014, 0.0, "steel")
	# The hoop at the tip, for a hand to haul it round by.
	tip = Vector((0, 1.530, 0.166))
	pb.add_tube_path([tip + Vector((0.046, -0.050, -0.034)), tip + Vector((0.044, 0.020, 0.034)), tip + Vector((0.024, 0.046, 0.052)),
			tip + Vector((-0.024, 0.046, 0.052)), tip + Vector((-0.044, 0.020, 0.034)), tip + Vector((-0.046, -0.050, -0.034))], 0.010, "orange", segs=8)
	# The saddle over the bolt, the bolt, and the post up the steering line.
	way = (HEAD - SKI).normalized()
	for s in (1.0, -1.0):
		pb.slab([(s * 0.052, 0.850, 0.030), (s * 0.052, 1.110, 0.030), (s * 0.052, 1.020, 0.142), (s * 0.052, 0.930, 0.142)], 0.012, "gunmetal", (s, 0, 0))
	pb.add_cyl(0.017, 0.017, 0.128, SKI + Vector((0, 0, 0.006)), "steel", rot=SIDE, segs=8)
	pb.add_strut(SKI, SKI + way * 0.400, 0.030, 0.027, "gunmetal", segs=12)
	for t in (0.150, 0.330):
		pb.add_strut(SKI + way * (t - 0.020), SKI + way * (t + 0.020), 0.039, 0.039, "steel", segs=12)


def _bars(pb: Plates) -> None:
	clamp = Vector((0, 0.410, 1.095))
	pb.add_strut(HEAD + Vector((0, 0, -0.04)), clamp, 0.030, 0.026, "gunmetal", segs=10)
	pb.add_box((0.130, 0.056, 0.030), clamp, "gunmetal", rot=(0.4, 0, 0), bevel=0.005)
	for s in (1.0, -1.0):
		tip = Vector((s * (GRIP.x + 0.062), GRIP.y - 0.014, GRIP.z - 0.004))
		inner = Vector((s * (GRIP.x - 0.085), GRIP.y + 0.020, GRIP.z + 0.003))
		pb.add_tube_path([clamp, clamp + Vector((s * 0.080, 0, 0.006)), Vector((s * 0.165, 0.394, 1.128)), inner], 0.0135, "gunmetal", segs=8)
		pb.add_strut(inner, tip, 0.019, 0.019, "rubber", segs=12)
		pb.add_strut(tip, tip + (tip - inner).normalized() * 0.018, 0.022, 0.018, "gunmetal", segs=12)
		pb.add_box((0.040, 0.038, 0.036), inner + Vector((-s * 0.020, 0, 0.002)), "gunmetal", bevel=0.004)
		pb.add_tube_path([inner + Vector((-s * 0.010, 0.028, 0)), inner + Vector((s * 0.050, 0.044, -0.004)),
				inner + Vector((s * 0.118, 0.022, -0.012))], [0.007, 0.006, 0.006], "steel", segs=6)
		# A guard over each hand, against the cold.
		g = [(s * 0.225, 0.452, 1.172), (s * 0.225, 0.462, 1.100), (s * 0.395, 0.412, 1.092), (s * 0.425, 0.384, 1.130), (s * 0.395, 0.402, 1.176)]
		pb.slab(_flat([Vector(p) for p in g]), 0.010, "sand", (0, 1, 0))
		pb.add_strut(inner + Vector((s * 0.0, 0.0, 0.0)), (s * 0.245, 0.450, 1.136), 0.009, 0.009, "gunmetal", segs=6)


def _front_arms(pb: Plates) -> None:
	"""What carries the ski and never turns: two arms a side out to the post's
	collars, and the pair of springs."""
	way = (HEAD - SKI).normalized()
	low, high = SKI + way * 0.150, SKI + way * 0.330
	for s in (1.0, -1.0):
		x = Vector((s * 0.042, 0, 0))
		_beam(pb, Vector((s * 0.120, 0.440, 0.300)), low + x, 0.052, 0.036, 0.026, "gunmetal")
		_beam(pb, Vector((s * 0.120, 0.460, 0.470)), high + x, 0.046, 0.034, 0.024, "gunmetal")
		a, b = Vector((s * 0.098, 0.640, 0.760)), low + Vector((s * 0.070, -0.045, 0.030))
		pb.add_strut(a, b, 0.013, 0.013, "steel", segs=8)
		pb.add_strut(a, a.lerp(b, 0.30), 0.026, 0.026, "gunmetal", segs=12)
		for k in range(7):
			p = a.lerp(b, 0.32 + k * 0.082)
			pb.add_strut(p, p + (b - a) * 0.042, 0.032, 0.032, "gunmetal", segs=12)
		pb.add_cyl(0.020, 0.020, 0.030, b, "steel", rot=SIDE, segs=8)
	pb.add_cyl(0.014, 0.014, 0.150, low + Vector((0, -0.045, 0.030)), "steel", rot=SIDE, segs=8)


# ----------------------------------------------------------------- the body

OUTS = [(1, 0, 0.7), (1, 0, -0.3), (0, 0, -1), (-1, 0, -0.3), (-1, 0, 0.7), (0, 0, 1)]


def _panel(pb: Plates, pts: list, key: str, out) -> None:
	"""One flat plate over a dark face that may bend a little under it."""
	pts = [Vector(p) for p in pts]
	if len(pts) == 4:
		a, b, c, d = pts
		pb.solid([[a, b, c], [a, c, d]] if (a - c).length < (b - d).length else [[a, b, d], [b, c, d]], "gunmetal")
	else:
		pb.solid([pts], "gunmetal")
	if key:
		pb.clad(_flat(pts), key, out, gap=0.005, lift=0.011)


def _shell(pb: Plates, secs: list, keys, under: str = "") -> None:
	"""A six-sided hull through `secs` (y, half width, top, shoulder, bottom,
	the share of the width its top keeps, and its bottom), front to back,
	plated by `keys(section, side)`; "" leaves it dark."""
	rings = [[Vector((hw * kt, y, t)), Vector((hw, y, e)), Vector((hw * kb, y, b)), Vector((-hw * kb, y, b)), Vector((-hw, y, e)), Vector((-hw * kt, y, t))]
			for y, hw, t, e, b, kt, kb in secs]
	for n, (a, b) in enumerate(zip(rings, rings[1:])):
		for i in range(6):
			j = (i + 1) % 6
			key = under if i == 2 else keys(n, {0: "top", 4: "top", 1: "low", 3: "low", 5: "deck"}[i])
			_panel(pb, [a[i], a[j], b[j], b[i]], key, OUTS[i])
	pb.solid([rings[0], list(reversed(rings[-1]))], "gunmetal")


def _cowl(pb: Plates) -> None:
	"""The beak over the ski, the tank behind it, the flanks and the lamp."""
	_shell(pb, [
		(1.120, 0.050, 0.742, 0.728, 0.712, 0.6, 0.6),
		(0.800, 0.170, 0.848, 0.790, 0.722, 0.55, 0.7),
		(0.500, 0.205, 0.975, 0.880, 0.720, 0.55, 0.8),
		(0.260, 0.198, 1.020, 0.905, 0.735, 0.52, 0.8),
		(0.030, 0.120, 0.925, 0.860, 0.760, 0.60, 0.9),
	], lambda n, side: "olive" if (n, side) == (3, "low") else "sand")
	# The lamp's pod, standing out of the beak under the screen.
	_shell(pb, [
		(0.905, 0.082, 0.905, 0.870, 0.815, 0.8, 0.9),
		(0.760, 0.128, 0.965, 0.900, 0.800, 0.7, 1.0),
		(0.560, 0.150, 0.985, 0.930, 0.830, 0.7, 1.0),
	], lambda n, side: "")
	pb.add_box((0.142, 0.014, 0.070), Vector((0, 0.910, 0.858)), "gunmetal", bevel=0.006)
	pb.add_box((0.120, 0.014, 0.050), Vector((0, 0.916, 0.858)), "light", bevel=0.005)
	# A thin white line down each edge of the beak.
	for s in (1.0, -1.0):
		out = Vector((s * 0.9, 0.35, -0.25))
		pb.slab(_strip(Vector((s * 0.076, 1.055, 0.741)), Vector((s * 0.140, 0.880, 0.771)), 0.012, out, 0.016), 0.010, "light", out)
		# The flank: a tall sand plate over an olive one, folded out in front
		# of the shin and in again at the knee.
		a, b, c = (s * 0.190, 0.500, 0.735), (s * 0.172, 0.080, 0.745), (s * 0.196, 0.170, 0.560)
		d, e, f = (s * 0.200, 0.440, 0.545), (s * 0.150, 0.300, 0.330), (s * 0.150, 0.470, 0.360)
		out = Vector((s, 0, 0))
		_panel(pb, [a, d, c, b], "sand", out)
		_panel(pb, [d, f, e, c], "olive", out)
		_panel(pb, [b, c, (s * 0.165, 0.040, 0.560)], "sand", out)
		_panel(pb, [a, (s * 0.140, 0.560, 0.640), f, d], "sand", out + Vector((0, 0.5, 0)))
		vent = Vector((s * 0.97, 0.0, 0.1))
		for k in range(3):
			p = Vector((s * 0.197, 0.390 - k * 0.012, 0.690 - k * 0.032))
			pb.slab(_strip(p, p + Vector((-s * 0.002, -0.150, 0.002)), 0.014, vent, 0.013), 0.012, "rubber", vent)
		_bolts(pb, [(s * 0.208, 0.415, 0.575), (s * 0.206, 0.205, 0.585)], out)
	# The dials, tipped up at the rider, and the filler cap.
	pb.add_box((0.180, 0.085, 0.022), Vector((0, 0.545, 1.000)), "gunmetal", rot=(0.55, 0, 0), bevel=0.004)
	pb.add_box((0.096, 0.040, 0.004), Vector((0, 0.539, 1.0115)), "light", rot=(0.55, 0, 0))
	pb.add_cyl(0.042, 0.046, 0.016, Vector((0, 0.190, 1.003)), "gunmetal", rot=(0.38, 0, 0), segs=14)
	pb.add_box((0.052, 0.013, 0.010), Vector((0, 0.187, 1.013)), "orange", rot=(0.38, 0, 0))


def _screen(pb: Plates) -> None:
	"""The tall screen: three flat panes, a frame up each side."""
	foot = [(0.148, 0.640, 0.958), (0.080, 0.755, 0.955), (-0.080, 0.755, 0.955), (-0.148, 0.640, 0.958)]
	head = [(0.112, 0.480, 1.320), (0.062, 0.540, 1.390), (-0.062, 0.540, 1.390), (-0.112, 0.480, 1.320)]
	for i in range(3):
		pb.slab(_flat([Vector(p) for p in (foot[i], foot[i + 1], head[i + 1], head[i])]), 0.004, "glass", (1.0 - i, 0.8, 0.4))
		pb.add_strut(foot[i], foot[i + 1], 0.007, 0.007, "gunmetal", segs=6)
	for i in (0, 3):
		pb.add_strut(foot[i], Vector(foot[i]).lerp(Vector(head[i]), 0.55), 0.007, 0.004, "gunmetal", segs=6)


def _frame(pb: Plates) -> None:
	"""The motor, the bulkhead the arms bolt to, the boards and the tunnel."""
	pb.add_box((0.250, 0.420, 0.330), Vector((0, 0.270, 0.520)), "gunmetal", bevel=0.014)
	pb.add_box((0.230, 0.110, 0.400), Vector((0, 0.480, 0.440)), "gunmetal", bevel=0.012)
	_fold(pb, [(-0.120, 0.540, 0.270), (0.120, 0.540, 0.270), (0.120, 0.180, 0.245), (-0.120, 0.180, 0.245)], "olive", (0, 0, -1))
	_fold(pb, [(-0.115, 0.540, 0.270), (0.115, 0.540, 0.270), (0.100, 0.580, 0.400), (-0.100, 0.580, 0.400)], "olive", (0, 1, -0.2))
	for s in (1.0, -1.0):
		# From the stem down to the bulkhead and back to the seat.
		pb.add_strut((s * 0.050, 0.520, 0.930), (s * 0.105, 0.560, 0.560), 0.018, 0.018, "gunmetal", segs=8)
		pb.add_strut((s * 0.150, 0.180, 0.420), (s * 0.170, -0.330, 0.590), 0.018, 0.018, "gunmetal", segs=8)
		# The motor's round cover.
		at = Vector((s * 0.140, 0.180, 0.450))
		pb.add_cyl(0.092, 0.092, 0.060, at, "gunmetal", rot=SIDE, segs=22)
		pb.add_cyl(0.066, 0.066, 0.010, at + Vector((s * 0.034, 0, 0)), "steel", rot=SIDE, segs=22)
		# The board a boot stands on, its teeth and the toe hoop.
		pb.slab([(s * 0.195, 0.240, 0.372), (s * 0.325, 0.170, 0.372), (s * 0.325, -0.220, 0.372), (s * 0.195, -0.330, 0.372)], 0.018, "gunmetal", (0, 0, 1))
		for k in range(8):
			pb.add_box((0.100, 0.008, 0.008), Vector((s * 0.262, 0.130 - k * 0.045, 0.375)), "steel")
		pb.add_tube_path([Vector((s * 0.205, 0.215, 0.372)), Vector((s * 0.215, 0.230, 0.450)), Vector((s * 0.300, 0.205, 0.455)), Vector((s * 0.328, 0.150, 0.380))],
				0.010, "steel", segs=8)
	# The tunnel over the track: a deck, a folded edge and a side with slots.
	front, back = 0.100, -1.300
	for s in (1.0, -1.0):
		pb.slab([(s * 0.150, front, 0.600), (s * 0.205, front, 0.560), (s * 0.205, back, 0.590), (s * 0.150, back, 0.630)], 0.012, "gunmetal", (s, 0, 1))
		pb.slab([(s * 0.205, front, 0.560), (s * 0.205, front, 0.470), (s * 0.205, back + 0.100, 0.490), (s * 0.205, back, 0.590)], 0.012, "gunmetal", (s, 0, 0))
		for k in range(3):
			y = -0.560 - k * 0.215
			pb.clad([(s * 0.205, y, 0.565), (s * 0.205, y - 0.180, 0.568), (s * 0.205, y - 0.150, 0.512), (s * 0.205, y - 0.030, 0.510)], "olive", (s, 0, 0), gap=0.004, lift=0.006)
		_bolts(pb, [(s * 0.212, -0.470 - k * 0.215, 0.530) for k in range(4)], (s, 0, 0))
		# The rail along the deck, for a load.
		pb.add_tube_path([Vector((s * 0.150, -0.640, 0.612)), Vector((s * 0.152, -0.690, 0.680)), Vector((s * 0.152, -1.240, 0.694)), Vector((s * 0.150, -1.290, 0.630))],
				0.010, "steel", segs=8)
	pb.slab([(-0.150, front, 0.600), (0.150, front, 0.600), (0.150, back, 0.630), (-0.150, back, 0.630)], 0.012, "gunmetal", (0, 0, 1))
	for k in range(5):
		pb.add_box((0.240, 0.014, 0.010), Vector((0, -0.720 - k * 0.115, 0.620 + k * 0.0025)), "steel")
	pb.add_strut((-0.152, -1.240, 0.694), (0.152, -1.240, 0.694), 0.010, 0.010, "steel", segs=8)
	# The flap that keeps the snow off whoever is behind, and the tail light.
	pb.slab([(-0.200, back, 0.605), (0.200, back, 0.605), (0.185, back - 0.090, 0.400), (-0.185, back - 0.090, 0.400)], 0.012, "rubber", (0, -1, 0))
	pb.add_box((0.200, 0.016, 0.026), Vector((0, back - 0.006, 0.622)), "tail", bevel=0.004)


def _seat(pb: Plates) -> None:
	"""The long pad on its box, the tail blade, the orange handle and the
	heater glowing out of each side."""
	# The box between the seat and the tunnel.
	_shell(pb, [
		(0.080, 0.120, 0.800, 0.720, 0.600, 0.9, 1.0),
		(-0.380, 0.135, 0.810, 0.730, 0.605, 0.9, 1.0),
		(-0.600, 0.100, 0.800, 0.740, 0.640, 0.9, 1.0),
	], lambda n, side: "")
	pad = [(0.040, 0.085, 0.925, 0.810), (-0.080, 0.125, 0.905, 0.800), (-0.330, 0.140, 0.900, 0.800), (-0.560, 0.120, 0.935, 0.820)]
	pb.add_loft([[Vector((hw * 0.78, y, t)), Vector((hw, y, t - 0.026)), Vector((hw * 0.92, y, b)), Vector((-hw * 0.92, y, b)), Vector((-hw, y, t - 0.026)), Vector((-hw * 0.78, y, t))]
			for y, hw, t, b in pad], "rubber", closed_u=True, cap_ends=True)
	# The blade under and behind it.
	_shell(pb, [
		(-0.300, 0.152, 0.835, 0.815, 0.770, 0.8, 0.8),
		(-0.580, 0.138, 0.925, 0.880, 0.815, 0.7, 0.7),
		(-0.800, 0.080, 0.960, 0.942, 0.915, 0.7, 0.7),
	], lambda n, side: "sand", "sand")
	pb.add_tube_path([
		Vector((0.092, -0.560, 0.935)), Vector((0.098, -0.690, 1.015)), Vector((0.082, -0.850, 1.025)),
		Vector((-0.082, -0.850, 1.025)), Vector((-0.098, -0.690, 1.015)), Vector((-0.092, -0.560, 0.935)),
	], 0.012, "orange", segs=8)
	pb.add_strut((0.050, -0.780, 0.950), (0.070, -0.850, 1.020), 0.009, 0.009, "orange", segs=6)
	pb.add_strut((-0.050, -0.780, 0.950), (-0.070, -0.850, 1.020), 0.009, 0.009, "orange", segs=6)
	for s in (1.0, -1.0):
		# The heater: a dark case, a lit slot and bars across it.
		c = Vector((s * 0.165, -0.330, 0.700))
		pb.add_box((0.070, 0.290, 0.125), c, "gunmetal", bevel=0.012)
		pb.add_box((0.012, 0.230, 0.078), c + Vector((s * 0.032, 0, 0)), "heat")
		for k in range(8):
			pb.add_box((0.014, 0.010, 0.088), c + Vector((s * 0.038, -0.098 + k * 0.028, 0)), "gunmetal")
		for z in (-0.046, 0.046):
			pb.add_box((0.016, 0.250, 0.014), c + Vector((s * 0.037, 0, z)), "gunmetal")
		pb.add_strut(c + Vector((0, -0.140, 0.005)), c + Vector((0, -0.215, 0.012)), 0.034, 0.030, "steel", segs=14)
		pb.add_strut(c + Vector((0, -0.214, 0.012)), c + Vector((0, -0.217, 0.012)), 0.022, 0.022, "rubber", segs=14)


def build_part(name: str, *pieces) -> bpy.types.Object:
	"""One object of several pieces: what moves together is drawn together."""
	pb = Plates(name)
	for piece in pieces:
		piece(pb)
	return pb.finish()


def build_back_wheel() -> bpy.types.Object:
	pb = Plates("Wheel_Back", (0, ROLLERS[1][0], ROLLERS[1][1]))
	_roller(pb, ROLLERS[1])
	return pb.finish()


def build_husky() -> list[bpy.types.Object]:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bikekit._MAT_CACHE.clear()
	PartBuilder.materials = get_materials
	objs = [build_part("ForkFront", _ski, _bars), build_part("Body", _front_arms, _cowl, _screen, _frame, _seat, _running_gear),
			build_back_wheel()]
	objs += [build_belt(k) for k in range(PHASES)]
	bikekit.report("Verge_Husky", objs)
	print("  track: %d lugs, %.4f m apart" % (TRACK.count, TRACK.spacing))
	return objs


def main() -> None:
	a = bikekit.parse_args()
	objs = build_husky()
	if a.get("export"):
		bikekit.export_glb("Verge_Husky", objs, a["export"])
	if a.get("out"):
		for obj in objs[-PHASES + 1:]:
			obj.hide_render = True
		bikekit.render_turnaround("husky", a["out"], samples=int(a.get("samples", 32)))


main()
