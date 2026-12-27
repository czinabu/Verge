"""Verge's Outrider: the sidecar motorbike modelled in Blender (DESIGN.md
section 8, "New machines"; the look is row B of its concept sheet).

Built round the item's own seats, grips and pegs ("bike_outrider" in
`core/items/item_db.gd`) and to the node contract of `VehicleModel._outrider()`:
  - Blender +X = right, +Y = forward (-Z in Godot), +Z = up (+Y in Godot)
  - The bike stands on the left (`BIKE_X`), the tub on the right (`TUB_X`),
    so the machine's middle is between them
  - `Fork...` and `Wheel_Front` turn on the `Steer` pivot; `Wheel_Front`,
    `Wheel_Back` and `Wheel_Side` spin
  - `Mount` (the carriage and its shield) runs round the rail about the
    gunner's own axis (`GUNNER`), and `Gun` tips on it at `TRUNNION`. Both are
    built pointing straight ahead
  - Flat plates with cut corners, sand and olive over gunmetal, orange for what
    a hand looks for, thin white light lines

Usage:
  tools/blender/run.sh tools/blender/vehicles/outrider.py -- --out <dir>
  tools/blender/run.sh tools/blender/vehicles/outrider.py -- --export assets/vehicles/verge
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bikekit
from bikekit import PI, TAU, PartBuilder, Plates, _beam, _flat, _paint, _solid_mat, _strip

BIKE_X = -0.50
TUB_X = 0.36
WHEEL_R = 0.36
FRONT_AXLE = Vector((BIKE_X, 0.86, WHEEL_R))
REAR_AXLE = Vector((BIKE_X, -0.66, WHEEL_R))
SIDE_AXLE = Vector((0.80, -0.52, WHEEL_R))
HEAD = Vector((BIKE_X, 0.50, 0.98))
GRIP = Vector((0.32, 0.36, 1.12))  # x from the bike's middle.
PEG = Vector((0.25, 0.0, 0.38))
GUNNER = Vector((TUB_X, -0.55, 0.0))
RAIL_R = 0.47
RAIL_Z = 0.880
TRUNNION = Vector((TUB_X, -0.06, 1.05))
SIDE = (0, PI * 0.5, 0)  # Lays a cylinder along x.


def get_materials() -> dict[str, bpy.types.Material]:
	if "OutriderSand" in bikekit._MAT_CACHE:
		return PALETTE
	PALETTE.update({
		"sand": _paint("OutriderSand", (0.70, 0.61, 0.47), "polymer", 1.6, 0.0),
		"olive": _paint("OutriderOlive", (0.36, 0.39, 0.27), "polymer", 1.6, 0.0),
		"gunmetal": _paint("OutriderGunmetal", (0.29, 0.30, 0.31), "gunmetal", 2.4),
		"rubber": _paint("OutriderRubber", (0.13, 0.13, 0.135), "rubber", 3.0),
		"steel": _solid_mat("OutriderSteel", (0.42, 0.43, 0.45), 0.9, 0.34),
		"orange": _solid_mat("OutriderOrange", (0.80, 0.16, 0.025), 0.0, 0.48),
		"light": _solid_mat("OutriderLight", (0.95, 0.96, 1.0), 0.0, 0.2,
				emit=(0.95, 0.97, 1.0), emit_strength=3.0),
		"tail": _solid_mat("OutriderTail", (0.9, 0.08, 0.05), 0.1, 0.2,
				emit=(1.0, 0.12, 0.06), emit_strength=3.0),
	})
	return PALETTE


PALETTE: dict[str, bpy.types.Material] = {}


# ----------------------------------------------------------------- helpers

def _moved(pb: Plates, matrix: Matrix, make) -> None:
	"""Runs `make`, then moves only what it built by `matrix`."""
	before = set(pb.bm.verts)
	make()
	to_part = Matrix.Translation(-pb.origin)
	turn = to_part @ matrix @ to_part.inverted()
	for v in pb.bm.verts:
		if v not in before:
			v.co = turn @ v.co


def _fold(pb: Plates, pts: list, key: str, out, back: str = "gunmetal", thick: float = 0.022,
		gap: float = 0.006, lift: float = 0.008) -> None:
	"""A wall of `back` with a plate of `key` on its outer face. Four corners
	off one plane fold along the shorter way across, so nothing twists."""
	pts = [Vector(p) for p in pts]
	faces = [pts]
	if len(pts) == 4 and abs((pts[3] - pts[0]).dot(Plates.normal(pts[:3]))) > 0.004:
		a, b, c, d = pts
		faces = [[a, b, c], [a, c, d]] if (a - c).length < (b - d).length else [[a, b, d], [b, c, d]]
	for face in faces:
		pb.slab(face, thick, back, out)
		if key:
			pb.clad(_flat(face), key, out, gap=gap, lift=lift)


def _bolts(pb: Plates, at: list, out, size: float = 0.008) -> None:
	way = Vector(out).normalized()
	for p in at:
		p = Vector(p)
		pb.add_strut(p, p + way * 0.007, size, size * 0.8, "steel", segs=6)


def _tyre(pb: Plates, c: Vector, wide: float, rim: float) -> None:
	"""A fat all-terrain tyre: a square-shouldered case with blocks round it."""
	hw = wide * 0.5
	case = WHEEL_R - 0.016
	pb.lathe([(-hw * 0.70, rim), (-hw, rim + 0.030), (-hw, case - 0.040), (-hw * 0.72, case),
			(hw * 0.72, case), (hw, case - 0.040), (hw, rim + 0.030), (hw * 0.70, rim)], c, "rubber", segs=32)
	count = 18
	for i in range(count):
		for k, (x, w, turn) in enumerate(((-hw * 0.50, 0.62, 0.0), (hw * 0.50, 0.62, 0.5))):
			a = TAU * (i + turn) / count
			r = case + 0.004
			at = c + Vector((x, math.cos(a) * r, math.sin(a) * r))
			pb.add_box((hw * w * 1.5, 0.058, 0.0235), at, "rubber", rot=(a - PI * 0.5, 0, 0))
	# The shoulders: blocks lapped over the edge.
	for i in range(count):
		for s in (-1.0, 1.0):
			a = TAU * (i + (0.0 if s < 0 else 0.5)) / count
			at = c + Vector((s * (hw - 0.002), math.cos(a) * (case - 0.030), math.sin(a) * (case - 0.030)))
			pb.add_box((0.014, 0.046, 0.044), at, "rubber", rot=(a - PI * 0.5, 0, 0))


def _disc_wheel(name: str, c: Vector, wide: float) -> bpy.types.Object:
	"""A pressed steel wheel: a dished plate with six round holes and a hub."""
	pb = Plates(name, c)
	_disc(pb, c, wide)
	return pb.finish()


def _disc(pb: Plates, c: Vector, wide: float) -> None:
	_tyre(pb, c, wide, 0.225)
	hw = wide * 0.5
	pb.lathe([(-hw * 0.76, 0.232), (hw * 0.76, 0.232), (hw * 0.80, 0.208), (hw * 0.50, 0.198), (hw * 0.36, 0.110),
			(hw * 0.62, 0.086), (hw * 0.62, 0.0), (-hw * 0.62, 0.0), (-hw * 0.62, 0.086), (-hw * 0.36, 0.110),
			(-hw * 0.50, 0.198), (-hw * 0.80, 0.208)], c, "gunmetal", segs=32)
	for s in (-1.0, 1.0):
		pb.add_cyl(0.040, 0.034, 0.024, c + Vector((s * hw * 0.70, 0, 0)), "steel", rot=SIDE, segs=12)
		for i in range(6):
			a = TAU * i / 6.0
			pb.add_cyl(0.024, 0.024, 0.012, c + Vector((s * (hw * 0.43), math.cos(a) * 0.155, math.sin(a) * 0.155)),
					"rubber", rot=SIDE, segs=12)
			b = a + TAU / 12.0
			pb.add_cyl(0.008, 0.008, 0.014, c + Vector((s * hw * 0.64, math.cos(b) * 0.064, math.sin(b) * 0.064)),
					"steel", rot=SIDE, segs=6)


# ----------------------------------------------------------------- the front

def build_front_wheel() -> bpy.types.Object:
	pb = Plates("Wheel_Front", FRONT_AXLE)
	c = FRONT_AXLE
	_tyre(pb, c, 0.130, 0.235)
	pb.lathe([(-0.048, 0.242), (0.048, 0.242), (0.048, 0.216), (0.024, 0.206), (-0.024, 0.206), (-0.048, 0.216)], c, "gunmetal", segs=32)
	for i in range(6):
		a = TAU * i / 6.0
		along = Vector((0.0, math.cos(a), math.sin(a)))
		pb.add_strut(c + along * 0.040, c + along * 0.212, 0.022, 0.016, "gunmetal", segs=6)
	pb.add_cyl(0.050, 0.050, 0.104, c, "gunmetal", rot=SIDE, segs=16)
	pb.add_cyl(0.024, 0.024, 0.130, c, "steel", rot=SIDE, segs=10)
	pb.lathe([(-0.056, 0.160), (-0.050, 0.160), (-0.050, 0.095), (-0.056, 0.095)], c, "steel", segs=32)
	for i in range(10):
		a = TAU * i / 10.0
		pb.add_cyl(0.008, 0.008, 0.009, c + Vector((-0.053, math.cos(a) * 0.130, math.sin(a) * 0.130)), "rubber", rot=SIDE, segs=6)
	return pb.finish()


def build_fork() -> bpy.types.Object:
	"""All that turns with the bars: the fork, its springs, the mudguard, the
	lamp cowl and the bars."""
	pb = Plates("ForkFront")
	way = (FRONT_AXLE - HEAD).normalized()
	for s in (1.0, -1.0):
		off = Vector((s * 0.098, 0, 0))
		top = HEAD + off - way * 0.07
		low = FRONT_AXLE + off
		pb.add_strut(top, low, 0.024, 0.024, "gunmetal", segs=12)
		pb.add_strut(HEAD + off + way * 0.10, HEAD + off + way * 0.36, 0.030, 0.030, "rubber", segs=12)
		for k in range(7):
			p = HEAD + off + way * (0.105 + k * 0.040)
			pb.add_strut(p, p + way * 0.017, 0.037, 0.037, "steel", segs=12)
		pb.add_strut(low - way * 0.20, low + way * 0.03, 0.031, 0.035, "gunmetal", segs=12)
		pb.add_cyl(0.030, 0.030, 0.026, low + Vector((s * 0.026, 0, 0)), "steel", rot=SIDE, segs=8)
	# The two yokes.
	for t in (-0.045, 0.055):
		p = HEAD + way * t
		pb.add_box((0.262, 0.070, 0.026), p, "gunmetal", rot=(math.atan2(way.y, -way.z), 0, 0), bevel=0.005)
	pb.add_strut(HEAD - way * 0.075, HEAD + way * 0.085, 0.030, 0.030, "gunmetal", segs=14)
	# The brake.
	pb.add_box((0.040, 0.066, 0.052), FRONT_AXLE + Vector((-0.066, -0.115, 0.060)), "orange", rot=(0.5, 0, 0), bevel=0.006)
	# The mudguard: five flat plates over the wheel, wider than the tyre.
	arc = [math.radians(d) for d in (18.0, 48.0, 78.0, 108.0, 138.0, 160.0)]
	for i, (a, b) in enumerate(zip(arc, arc[1:])):
		ra = WHEEL_R + (0.075 if i else 0.060)
		rb = WHEEL_R + 0.075
		pts = []
		for ang, r, hw in ((a, ra, 0.055 if i == 0 else 0.082), (b, rb, 0.082)):
			y, z = math.cos(ang) * r, math.sin(ang) * r
			pts.append((FRONT_AXLE + Vector((-hw, y, z)), FRONT_AXLE + Vector((hw, y, z))))
		out = Vector((0, math.cos((a + b) * 0.5), math.sin((a + b) * 0.5)))
		_fold(pb, [pts[0][0], pts[0][1], pts[1][1], pts[1][0]], "sand", out, thick=0.010, gap=0.003, lift=0.006)
		for s, k in ((-1.0, 0), (1.0, 1)):
			p, q = pts[0][k], pts[1][k]
			pb.slab([p, q, q - out * 0.040 + Vector((s * 0.014, 0, 0)), p - out * 0.040 + Vector((s * 0.014, 0, 0))], 0.008, "sand", (s, 0, 0))
	for s in (1.0, -1.0):
		pb.add_strut(FRONT_AXLE + Vector((s * 0.084, -0.10, 0.425)), FRONT_AXLE + Vector((s * 0.108, -0.085, 0.20)), 0.009, 0.009, "gunmetal", segs=6)
	# The lamp cowl: a cut-cornered box with two square lamps.
	y0, y1 = 0.575, 0.690
	def ring(y, w, lo, hi, cut):
		x = BIKE_X
		return [Vector((x - w, y, lo + cut)), Vector((x - w + cut, y, lo)), Vector((x + w - cut, y, lo)), Vector((x + w, y, lo + cut)),
				Vector((x + w * 0.90, y, hi - cut)), Vector((x + w * 0.90 - cut, y, hi)), Vector((x - w * 0.90 + cut, y, hi)), Vector((x - w * 0.90, y, hi - cut))]
	back, front = ring(y0, 0.140, 0.900, 1.150, 0.040), ring(y1, 0.116, 0.925, 1.105, 0.030)
	mid = Vector((BIKE_X, 0.63, 1.02))
	for i in range(8):
		j = (i + 1) % 8
		pts = [back[i], back[j], front[j], front[i]]
		pb.solid([pts], "gunmetal")
		pb.clad(_flat(pts), "sand", sum(pts, Vector()) / 4.0 - mid, gap=0.003, lift=0.007)
	pb.solid([list(reversed(back)), front], "gunmetal")
	for s in (1.0, -1.0):
		at = Vector((BIKE_X + s * 0.050, y1 + 0.004, 1.012))
		pb.add_box((0.084, 0.018, 0.088), at, "gunmetal", bevel=0.010)
		pb.add_box((0.062, 0.010, 0.066), at + Vector((0, 0.008, 0)), "light", bevel=0.006)
	pb.add_box((0.150, 0.008, 0.010), Vector((BIKE_X, y1 + 0.006, 1.080)), "light")
	# A small upright plate over the lamps, and the dials behind it.
	pb.slab([(BIKE_X - 0.108, 0.606, 1.150), (BIKE_X + 0.108, 0.606, 1.150), (BIKE_X + 0.078, 0.556, 1.245), (BIKE_X - 0.078, 0.556, 1.245)],
			0.010, "sand", (0, 1, 0.5))
	pb.add_box((0.150, 0.070, 0.020), Vector((BIKE_X, 0.505, 1.150)), "gunmetal", rot=(0.55, 0, 0), bevel=0.004)
	pb.add_box((0.080, 0.005, 0.004), Vector((BIKE_X, 0.496, 1.161)), "light", rot=(0.55, 0, 0))
	# The bars: up off the top yoke and wide.
	clamp = HEAD + Vector((0, -0.045, 0.080))
	pb.add_strut(HEAD + Vector((0, -0.01, 0.03)), clamp, 0.034, 0.028, "gunmetal", segs=10)
	for s in (1.0, -1.0):
		tip = Vector((BIKE_X + s * (GRIP.x + 0.062), GRIP.y - 0.014, GRIP.z - 0.004))
		inner = Vector((BIKE_X + s * (GRIP.x - 0.085), GRIP.y + 0.020, GRIP.z + 0.003))
		pb.add_tube_path([clamp, clamp + Vector((s * 0.070, 0, 0.004)), Vector((BIKE_X + s * 0.150, 0.415, 1.100)), inner], 0.0135, "gunmetal", segs=8)
		pb.add_strut(inner, tip, 0.019, 0.019, "rubber", segs=12)
		pb.add_strut(tip, tip + (tip - inner).normalized() * 0.018, 0.022, 0.018, "gunmetal", segs=12)
		pb.add_box((0.040, 0.038, 0.036), inner + Vector((-s * 0.020, 0, 0.002)), "gunmetal", bevel=0.004)
		pb.add_tube_path([inner + Vector((-s * 0.010, 0.028, 0)), inner + Vector((s * 0.050, 0.044, -0.004)),
				inner + Vector((s * 0.118, 0.022, -0.012))], [0.007, 0.006, 0.006], "orange" if s > 0 else "steel", segs=6)
	return pb.finish()


# ----------------------------------------------------------------- the bike

def _bike(pb: Plates) -> None:
	X = Vector((BIKE_X, 0, 0))

	def at(x, y, z) -> Vector:
		return X + Vector((x, y, z))

	# The tank: faceted, wide at the shoulders, pinched where the knees go.
	secs = [  # (y, half width, top, shoulder, bottom, share the top keeps)
		(0.430, 0.105, 1.010, 0.950, 0.840, 0.62),
		(0.300, 0.172, 1.055, 0.955, 0.800, 0.52),
		(0.080, 0.172, 1.030, 0.930, 0.780, 0.50),
		(-0.090, 0.112, 0.925, 0.865, 0.770, 0.58),
	]
	rings = [[at(hw * k, y, t), at(hw, y, e), at(hw * 0.80, y, b), at(-hw * 0.80, y, b), at(-hw, y, e), at(-hw * k, y, t)]
			for y, hw, t, e, b, k in secs]
	outs = [(1, 0, 0.7), (1, 0, -0.2), (0, 0, -1), (-1, 0, -0.2), (-1, 0, 0.7), (0, 0, 1)]
	for n, (a, b) in enumerate(zip(rings, rings[1:])):
		for i in range(6):
			j = (i + 1) % 6
			pts = [a[i], a[j], b[j], b[i]]
			pb.solid([pts], "gunmetal")
			if i != 2:
				pb.clad(_flat(pts), "olive" if i in (1, 3) and n == 1 else "sand", outs[i], gap=0.004, lift=0.008)
	pb.solid([rings[0], list(reversed(rings[-1]))], "gunmetal")
	pb.add_cyl(0.042, 0.046, 0.018, at(0, 0.215, 1.050), "gunmetal", rot=(0.10, 0, 0), segs=14)
	pb.add_box((0.052, 0.013, 0.010), at(0, 0.215, 1.062), "orange", rot=(0.10, 0, 0))
	# The saddle, broad and flat, and the tail behind it.
	pad = [(-0.030, 0.085, 0.905, 0.830), (-0.140, 0.135, 0.872, 0.800), (-0.360, 0.142, 0.868, 0.800), (-0.480, 0.125, 0.915, 0.810)]
	pb.add_loft([[at(hw * 0.78, y, t), at(hw, y, t - 0.024), at(hw * 0.90, y, b), at(-hw * 0.90, y, b), at(-hw, y, t - 0.024), at(-hw * 0.78, y, t)]
			for y, hw, t, b in pad], "rubber", closed_u=True, cap_ends=True)
	tail = [(-0.470, 0.128, 0.890, 0.790), (-0.700, 0.122, 0.905, 0.790), (-0.930, 0.098, 0.860, 0.770)]
	hull = [[at(hw * 0.7, y, t), at(hw, y, (t + b) * 0.5 + 0.02), at(hw * 0.8, y, b), at(-hw * 0.8, y, b), at(-hw, y, (t + b) * 0.5 + 0.02), at(-hw * 0.7, y, t)]
			for y, hw, t, b in tail]
	for a, b in zip(hull, hull[1:]):
		for i in range(6):
			j = (i + 1) % 6
			pts = [a[i], a[j], b[j], b[i]]
			pb.solid([pts], "gunmetal")
			if i != 2:
				pb.clad(_flat(pts), "sand", outs[i], gap=0.004, lift=0.007)
	pb.solid([hull[0], list(reversed(hull[-1]))], "gunmetal")
	pb.add_box((0.110, 0.012, 0.022), at(0, -0.938, 0.822), "tail")
	pb.add_tube_path([at(0.092, -0.58, 0.905), at(0.094, -0.68, 0.965), at(0.080, -0.86, 0.950), at(-0.080, -0.86, 0.950),
			at(-0.094, -0.68, 0.965), at(-0.092, -0.58, 0.905)], 0.012, "orange", segs=8)
	# The frame: spine, down tubes, cradle.
	pb.add_strut(HEAD + Vector((0, -0.03, -0.05)), at(0, -0.10, 0.800), 0.034, 0.030, "gunmetal", segs=10)
	for s in (1.0, -1.0):
		pb.add_tube_path([at(s * 0.030, 0.470, 0.880), at(s * 0.095, 0.330, 0.520), at(s * 0.105, 0.230, 0.270), at(s * 0.105, -0.180, 0.250),
				at(s * 0.100, -0.300, 0.420), at(s * 0.090, -0.200, 0.800)], 0.018, "gunmetal", segs=8)
		pb.add_strut(at(s * 0.095, -0.270, 0.500), at(s * 0.090, -0.720, 0.800), 0.015, 0.013, "gunmetal", segs=8)
		# The rear springs.
		a, b = at(s * 0.128, -0.500, 0.800), at(s * 0.128, -0.600, 0.430)
		pb.add_strut(a, b, 0.013, 0.013, "steel", segs=8)
		for k in range(8):
			p = a.lerp(b, 0.12 + k * 0.085)
			pb.add_strut(p, p + (b - a) * 0.045, 0.031, 0.031, "gunmetal", segs=12)
		# The rear arm.
		_beam(pb, at(s * 0.112, -0.200, 0.400), at(s * 0.112, -0.700, WHEEL_R), 0.080, 0.064, 0.030, "gunmetal")
		pb.add_cyl(0.026, 0.026, 0.020, at(s * 0.134, REAR_AXLE.y, WHEEL_R), "steel", rot=SIDE, segs=6)
		# Side covers under the saddle, bolted on.
		pts = [at(s * 0.122, -0.110, 0.770), at(s * 0.128, -0.420, 0.780), at(s * 0.124, -0.360, 0.570), at(s * 0.120, -0.200, 0.540)]
		pb.slab(pts, 0.018, "sand", (s, 0, 0))
		_bolts(pb, [pts[0] + Vector((0, -0.03, -0.03)), pts[1] + Vector((0, 0.035, -0.03)), pts[2] + Vector((0, 0.0, 0.035))], (s, 0, 0))
		pb.slab([p + (q - p) * 0.0 for p, q in zip([at(s * 0.126, -0.170, 0.700), at(s * 0.129, -0.360, 0.706), at(s * 0.128, -0.330, 0.660), at(s * 0.126, -0.190, 0.654)], pts)],
				0.006, "olive", (s, 0, 0))
		# Pegs.
		peg = at(s * PEG.x, PEG.y, PEG.z)
		pb.add_strut(at(s * 0.105, PEG.y, PEG.z - 0.03), peg + Vector((-s * 0.06, 0, -0.014)), 0.015, 0.013, "gunmetal", segs=8)
		pb.add_box((0.120, 0.050, 0.018), peg + Vector((0, 0, -0.012)), "steel", bevel=0.004)
	# The motor: a block with cooling fins and a round case each side.
	pb.add_box((0.200, 0.330, 0.230), at(0, 0.030, 0.390), "gunmetal", bevel=0.018)
	pb.add_box((0.170, 0.220, 0.250), at(0, 0.080, 0.620), "gunmetal", rot=(-0.12, 0, 0), bevel=0.012)
	for k in range(6):
		pb.add_box((0.230, 0.260, 0.012), at(0, 0.080 + k * 0.004, 0.535 + k * 0.034), "steel", rot=(-0.12, 0, 0))
	for s in (1.0, -1.0):
		c = at(s * 0.118, -0.060, 0.400)
		pb.add_cyl(0.105, 0.105, 0.050, c, "gunmetal", rot=SIDE, segs=24)
		pb.add_cyl(0.078, 0.070, 0.016, c + Vector((s * 0.030, 0, 0)), "steel", rot=SIDE, segs=24)
		c = at(s * 0.112, 0.140, 0.380)
		pb.add_cyl(0.070, 0.070, 0.040, c, "gunmetal", rot=SIDE, segs=18)
	# The pipe runs low along the left, away from the tub.
	pb.add_tube_path([at(-0.060, 0.200, 0.560), at(-0.120, 0.300, 0.440), at(-0.145, 0.220, 0.270), at(-0.150, -0.150, 0.255),
			at(-0.172, -0.420, 0.330)], [0.022, 0.022, 0.022, 0.024, 0.026], "steel", segs=8)
	pb.add_strut(at(-0.172, -0.400, 0.325), at(-0.185, -0.860, 0.420), 0.040, 0.044, "gunmetal", segs=12)
	pb.add_strut(at(-0.185, -0.855, 0.419), at(-0.186, -0.880, 0.424), 0.030, 0.028, "rubber", segs=12)
	# A skid plate under the motor.
	pb.slab([at(0.110, 0.300, 0.300), at(-0.110, 0.300, 0.300), at(-0.110, 0.200, 0.222), at(0.110, 0.200, 0.222)], 0.012, "olive", (0, 1, -0.6))
	pb.slab([at(0.110, 0.200, 0.222), at(-0.110, 0.200, 0.222), at(-0.110, -0.180, 0.215), at(0.110, -0.180, 0.215)], 0.012, "olive", (0, 0, -1))
	# The rear mudguard.
	arc = [math.radians(d) for d in (62.0, 95.0, 128.0, 158.0)]
	for a, b in zip(arc, arc[1:]):
		r = WHEEL_R + 0.050
		p = [REAR_AXLE + Vector((x, math.cos(g) * r, math.sin(g) * r)) for x, g in ((-0.086, a), (0.086, a), (0.086, b), (-0.086, b))]
		pb.slab(p, 0.010, "gunmetal", Vector((0, math.cos((a + b) * 0.5), math.sin((a + b) * 0.5))))


# ----------------------------------------------------------------- the tub

def _tub(pb: Plates) -> None:
	X = Vector((TUB_X, 0, 0))

	def at(s, p) -> Vector:
		return X + Vector((s * p[0], p[1], p[2]))

	# One flank's corners, (x from the tub's middle, y, z).
	nose_t = (0.120, 0.930, 0.560)
	nose_m = (0.160, 0.900, 0.440)
	nose_b = (0.120, 0.820, 0.300)
	brow = (0.180, 0.420, 0.770)
	cheek = (0.285, 0.420, 0.600)
	jaw = (0.255, 0.400, 0.230)
	cowl = (0.215, 0.000, 0.835)
	shoulder = (0.300, 0.000, 0.735)
	sill = (0.275, 0.000, 0.200)
	step_f = (0.300, -0.130, 0.590)
	step_b = (0.300, -0.520, 0.590)
	rim = (0.300, -0.700, 0.800)
	heel = (0.275, -0.800, 0.200)
	back_t = (0.290, -0.860, 0.830)
	back_b = (0.250, -0.950, 0.330)
	tail_t = (0.255, -1.120, 0.790)
	tail_b = (0.220, -1.120, 0.470)
	for s in (1.0, -1.0):
		o = (s, 0, 0)
		def fold(pts, key, out=o):
			_fold(pb, [at(s, p) for p in pts], key, out)
		# The prow, folding out from a narrow nose.
		fold([nose_t, nose_m, cheek, brow], "sand", (s, 0.4, 0.5))
		fold([nose_m, nose_b, jaw, cheek], "sand")
		fold([brow, cheek, shoulder, cowl], "sand", (s, 0, 0.6))
		fold([cheek, jaw, sill, shoulder], "sand")
		# The side, cut down where you climb in.
		fold([shoulder, sill, (0.281, -0.130, 0.200), step_f], "olive" if s > 0 else "sand")
		fold([step_f, (0.281, -0.130, 0.200), (0.281, -0.520, 0.200), step_b], "sand")
		fold([step_b, (0.281, -0.520, 0.200), heel, rim], "sand")
		fold([rim, heel, back_b, back_t], "sand")
		fold([back_t, back_b, tail_b, tail_t], "sand")
		# A padded roll along the rim.
		pb.add_tube_path([at(s, p) + Vector((-s * 0.010, 0, 0.006)) for p in (shoulder, step_f, step_b, rim, back_t)], 0.015, "rubber", segs=8)
		_bolts(pb, [at(s, p) for p in ((0.262, 0.360, 0.330), (0.284, 0.050, 0.300), (0.290, -0.180, 0.530), (0.290, -0.470, 0.530),
				(0.286, -0.180, 0.260), (0.286, -0.470, 0.260), (0.283, -0.780, 0.700))], o, 0.010)
	both = lambda p, q: [at(1, p), at(-1, p), at(-1, q), at(1, q)]
	_fold(pb, both(nose_t, brow), "sand", (0, 0.4, 1))
	_fold(pb, both(brow, cowl), "sand", (0, 0.2, 1))
	_fold(pb, both(nose_t, nose_m), "olive", (0, 1, 0.3))
	_fold(pb, both(nose_m, nose_b), "olive", (0, 1, -0.4))
	pb.slab(both(nose_b, jaw), 0.02, "gunmetal", (0, 0.2, -1))
	pb.slab(both(jaw, heel), 0.02, "gunmetal", (0, 0, -1))
	pb.slab(both(heel, back_b), 0.02, "gunmetal", (0, -0.4, -1))
	pb.slab(both(back_b, tail_b), 0.02, "gunmetal", (0, -0.4, -1))
	_fold(pb, both(tail_t, tail_b), "olive", (0, -1, 0))
	_fold(pb, both(back_t, tail_t), "sand", (0, 0, 1))
	# Inside: the bulkhead behind the seat, the seat and the footboard.
	pb.slab([at(1, (0.270, -0.830, 0.820)), at(-1, (0.270, -0.830, 0.820)), at(-1, (0.255, -0.770, 0.230)), at(1, (0.255, -0.770, 0.230))],
			0.020, "gunmetal", (0, 1, 0))
	pb.add_box((0.420, 0.360, 0.130), X + Vector((0, -0.560, 0.400)), "rubber", bevel=0.024)
	pb.add_box((0.400, 0.080, 0.330), X + Vector((0, -0.765, 0.625)), "rubber", rot=(0.10, 0, 0), bevel=0.024)
	pb.add_box((0.420, 0.300, 0.150), X + Vector((0, -0.560, 0.290)), "gunmetal", bevel=0.008)
	pb.slab([X + Vector(p) for p in ((0.240, 0.060, 0.250), (-0.240, 0.060, 0.250), (-0.240, 0.220, 0.420), (0.240, 0.220, 0.420))],
			0.014, "gunmetal", (0, -0.7, 0.6))
	# The light line round the prow, and a dark slot in its deck.
	for s in (1.0, -1.0):
		a, b = at(s, (0.166, 0.872, 0.486)), at(s, (0.284, 0.480, 0.606))
		out = Vector((s * 0.93, 0.30, 0.18))
		pb.slab(_strip(a, b, 0.012, out, 0.020), 0.012, "light", out)
	pb.add_box((0.200, 0.012, 0.012), X + Vector((0, 0.931, 0.500)), "light")
	for k in range(3):
		pb.add_box((0.150, 0.016, 0.006), X + Vector((0, 0.300 - k * 0.045, 0.806 + k * 0.007)), "rubber", rot=(-0.155, 0, 0))
	# The orange handles: one to climb in by, one each side of the deck.
	for s in (1.0, -1.0):
		pb.add_tube_path([at(s, (0.268, -0.900, 0.838)), at(s, (0.268, -0.925, 0.895)), at(s, (0.246, -1.060, 0.875)), at(s, (0.246, -1.085, 0.812))],
				0.011, "orange", segs=8)
	pb.add_tube_path([at(1, (0.310, -0.560, 0.650)), at(1, (0.345, -0.580, 0.680)), at(1, (0.345, -0.660, 0.765)), at(1, (0.312, -0.675, 0.775))],
			0.011, "orange", segs=8)
	# The spare wheel, strapped at a tilt on the deck behind the gunner.
	spare = Vector((TUB_X, -1.060, 0.985))
	flat = Matrix.Translation(spare) @ Matrix.Rotation(math.radians(20.0), 4, "X") @ Matrix.Rotation(PI * 0.5, 4, "Y") @ Matrix.Scale(0.86, 4)
	_moved(pb, flat, lambda: _disc(pb, Vector((0, 0, 0)), 0.150))
	pb.add_strut(spare + Vector((0, 0.02, -0.18)), spare + Vector((0, -0.03, 0.07)), 0.022, 0.022, "steel", segs=8)
	for s in (1.0, -1.0):
		pb.add_strut(X + Vector((s * 0.120, -1.080, 0.800)), X + Vector((s * 0.120, -1.160, 0.880)), 0.014, 0.014, "gunmetal", segs=6)
	# A tail lamp.
	pb.add_box((0.120, 0.010, 0.024), X + Vector((0.130, -1.134, 0.700)), "tail")


def _side_wheel_guard(pb: Plates) -> None:
	"""The arched guard over the third wheel, its lamp, and the axle."""
	c = SIDE_AXLE
	arc = [math.radians(d) for d in (12.0, 48.0, 90.0, 132.0, 168.0)]
	r = WHEEL_R + 0.060
	x0, x1 = 0.655, 0.905
	for a, b in zip(arc, arc[1:]):
		def p(x, g):
			return Vector((x, c.y + math.cos(g) * r, c.z + math.sin(g) * r))
		out = Vector((0, math.cos((a + b) * 0.5), math.sin((a + b) * 0.5)))
		_fold(pb, [p(x0, a), p(x1 - 0.030, a), p(x1 - 0.030, b), p(x0, b)], "sand", out, thick=0.012, gap=0.004, lift=0.007)
		# The cheek plate, turned down over the tyre.
		drop = 0.075
		pts = [p(x1 - 0.030, a), p(x1 - 0.030, b), p(x1, b) - out * drop, p(x1, a) - out * drop]
		pb.slab(pts, 0.012, "sand", (1, 0, 0.2))
	# The lamp on the guard's front edge.
	pb.add_box((0.100, 0.050, 0.070), Vector((0.790, -0.085, 0.560)), "gunmetal", rot=(0.15, 0, 0), bevel=0.010)
	pb.add_box((0.066, 0.012, 0.042), Vector((0.790, -0.060, 0.562)), "light", rot=(0.15, 0, 0), bevel=0.005)
	pb.add_box((0.090, 0.010, 0.016), Vector((0.800, -0.935, 0.460)), "tail")
	# The axle's trailing arm from the tub.
	pb.add_strut(Vector((0.560, c.y, c.z)), Vector((c.x - 0.040, c.y, c.z)), 0.030, 0.026, "gunmetal", segs=10)
	pb.add_box((0.050, 0.200, 0.080), Vector((0.655, c.y + 0.060, c.z)), "gunmetal", bevel=0.010)


def _links(pb: Plates) -> None:
	"""What ties the tub to the bike: two low beams, a brace and a step."""
	for y, z in ((0.240, 0.265), (-0.330, 0.275)):
		pb.add_strut((BIKE_X + 0.08, y, z), (TUB_X - 0.20, y, z), 0.026, 0.026, "gunmetal", segs=10)
		pb.add_cyl(0.036, 0.036, 0.030, Vector((BIKE_X + 0.125, y, z)), "steel", rot=SIDE, segs=10)
	pb.add_strut((BIKE_X + 0.08, 0.230, 0.660), (TUB_X - 0.27, 0.260, 0.470), 0.019, 0.019, "gunmetal", segs=8)
	pb.add_strut((BIKE_X + 0.09, -0.440, 0.740), (TUB_X - 0.28, -0.560, 0.500), 0.019, 0.019, "gunmetal", segs=8)
	# The running board under the climb-in side.
	pb.add_box((0.110, 0.300, 0.018), Vector((0.690, 0.030, 0.215)), "gunmetal", bevel=0.005)
	for k in range(4):
		pb.add_box((0.090, 0.012, 0.006), Vector((0.692, -0.070 + k * 0.066, 0.227)), "steel")


def _rail(pb: Plates) -> None:
	"""The rail the gun runs on: an arc about the gunner, from a little left of
	straight ahead round to square right, on posts off the tub and guard."""
	pts = []
	for i in range(19):
		a = math.radians(-30.0 + i * 132.0 / 18.0)
		pts.append(GUNNER + Vector((math.sin(a) * RAIL_R, math.cos(a) * RAIL_R, RAIL_Z)))
	pb.add_tube_path(pts, 0.017, "gunmetal", segs=8)
	for p in (pts[0], pts[-1]):
		pb.add_box((0.044, 0.044, 0.050), p, "steel", bevel=0.006)
	for i, foot in ((1, (0.165, 0.010, 0.820)), (6, (0.560, -0.010, 0.790)), (17, (0.800, -0.560, 0.790))):
		pb.add_strut(pts[i], foot, 0.014, 0.020, "gunmetal", segs=8)
	# The bracket that carries it out over the side.
	pb.add_strut(pts[11], (0.655, -0.120, 0.600), 0.014, 0.018, "gunmetal", segs=8)


def build_hull() -> bpy.types.Object:
	pb = Plates("BodyHull")
	_bike(pb)
	_tub(pb)
	_side_wheel_guard(pb)
	_links(pb)
	_rail(pb)
	return pb.finish()


# ----------------------------------------------------------------- the gun

def build_mount() -> bpy.types.Object:
	"""The carriage on the rail, its post, and the shield's two plates."""
	pb = Plates("Mount", GUNNER)
	on = GUNNER + Vector((0, RAIL_R, RAIL_Z))
	pb.add_box((0.110, 0.066, 0.054), on, "gunmetal", bevel=0.008)
	for s in (1.0, -1.0):
		pb.add_cyl(0.020, 0.020, 0.014, on + Vector((s * 0.040, 0.036, 0)), "steel", rot=(PI * 0.5, 0, 0), segs=10)
		# The fork the gun tips in.
		pb.slab([on + Vector((s * 0.052, -0.030, 0.020)), on + Vector((s * 0.052, 0.034, 0.020)), on + Vector((s * 0.052, 0.045, 0.195)),
				on + Vector((s * 0.052, -0.005, 0.195))], 0.012, "gunmetal", (s, 0, 0))
		pb.add_cyl(0.018, 0.018, 0.012, Vector((TUB_X + s * 0.058, TRUNNION.y, TRUNNION.z)), "steel", rot=SIDE, segs=10)
		# The shield: a tall inner plate and a wing folded back, cut corners.
		inner, fold, tip = 0.070, 0.215, 0.300
		def p(x, y, z):
			return Vector((TUB_X + s * x, y, z))
		plate = [p(inner, 0.010, 0.900), p(fold, 0.000, 0.900), p(fold, -0.040, 1.205), p(fold - 0.045, -0.046, 1.250),
				p(inner + 0.030, -0.046, 1.250), p(inner, -0.038, 1.190)]
		pb.slab(_flat(plate), 0.012, "gunmetal", (0, 1, 0))
		pb.clad(_flat(plate), "sand", (0, 1, 0), gap=0.006, lift=0.008)
		wing = [p(fold, 0.000, 0.900), p(tip - 0.030, -0.070, 0.925), p(tip, -0.100, 1.000), p(tip - 0.010, -0.115, 1.130), p(fold, -0.040, 1.205)]
		pb.slab(_flat(wing), 0.012, "gunmetal", (s, 1, 0))
		pb.clad(_flat(wing), "sand", (s, 1, 0), gap=0.006, lift=0.008)
		_bolts(pb, [p(inner + 0.030, 0.012, 0.950), p(fold - 0.030, 0.004, 0.950), p(inner + 0.030, -0.018, 1.170), p(fold - 0.030, -0.022, 1.170)], (0, 1, 0.1), 0.009)
		# Its stays, back to the carriage.
		pb.add_strut(p(0.050, -0.105, 0.905), p(fold - 0.040, -0.030, 1.080), 0.010, 0.010, "gunmetal", segs=6)
		pb.add_strut(p(0.050, -0.105, 0.905), p(0.045, -0.080, 0.890), 0.012, 0.012, "gunmetal", segs=6)
	return pb.finish()


def build_gun() -> bpy.types.Object:
	"""The gun, tipping at its trunnion, its two bars back at the gunner."""
	pb = Plates("Gun", TRUNNION)
	c = TRUNNION
	pb.add_box((0.074, 0.275, 0.094), c + Vector((0, -0.032, 0.004)), "gunmetal", bevel=0.008)
	pb.add_box((0.060, 0.200, 0.022), c + Vector((0, -0.050, 0.060)), "gunmetal", bevel=0.005)
	pb.add_box((0.046, 0.120, 0.010), c + Vector((0, -0.050, 0.073)), "olive")
	# The shroud, slotted, and the barrel with its brake.
	pb.add_cyl(0.031, 0.031, 0.420, c + Vector((0, 0.310, 0)), "gunmetal", rot=(PI * 0.5, 0, 0), segs=8)
	for k in range(5):
		for a in range(3):
			g = PI * 0.5 * a
			pb.add_box((0.010, 0.036, 0.010), c + Vector((math.cos(g) * 0.029, 0.160 + k * 0.068, math.sin(g) * 0.029)), "rubber", rot=(0, -g, 0))
	pb.add_cyl(0.015, 0.015, 0.300, c + Vector((0, 0.620, 0)), "steel", rot=(PI * 0.5, 0, 0), segs=10)
	pb.add_cyl(0.026, 0.023, 0.090, c + Vector((0, 0.735, 0)), "gunmetal", rot=(PI * 0.5, 0, 0), segs=8)
	pb.add_cyl(0.013, 0.013, 0.004, c + Vector((0, 0.781, 0)), "rubber", rot=(PI * 0.5, 0, 0), segs=8)
	# The belt box on the left and the belt up out of it.
	pb.add_box((0.086, 0.140, 0.120), c + Vector((-0.112, -0.095, -0.046)), "olive", bevel=0.007)
	pb.add_box((0.060, 0.050, 0.010), c + Vector((-0.112, -0.095, 0.018)), "orange", bevel=0.003)
	for k in range(4):
		t = k / 3.0
		pb.add_cyl(0.008, 0.006, 0.062, c + Vector((-0.080 + 0.040 * t, -0.080, 0.014 + 0.018 * math.sin(PI * (0.3 + 0.5 * t)))), "steel", rot=(PI * 0.5, 0, 0), segs=6)
	# Sights: a ring and a post.
	pb.add_box((0.006, 0.010, 0.050), c + Vector((0, 0.480, 0.052)), "steel")
	pb.add_tube_path([c + Vector((math.cos(TAU * i / 10.0) * 0.020, -0.150, 0.098 + math.sin(TAU * i / 10.0) * 0.020)) for i in range(11)], 0.0035, "steel", segs=5, cap=False)
	pb.add_box((0.012, 0.014, 0.020), c + Vector((0, -0.150, 0.072)), "gunmetal")
	# The bars the gunner holds, hung under the back end: at chest height, an
	# arm's bend ahead of them.
	pb.add_box((0.064, 0.030, 0.078), c + Vector((0, -0.180, 0)), "gunmetal", bevel=0.006)
	pb.slab([c + Vector((0, -0.120, -0.040)), c + Vector((0, -0.190, -0.036)), c + Vector((0, -0.214, -0.128)), c + Vector((0, -0.186, -0.128))], 0.044, "gunmetal", (1, 0, 0))
	for s in (1.0, -1.0):
		pb.add_strut(c + Vector((s * 0.016, -0.200, -0.115)), c + Vector((s * 0.070, -0.200, -0.115)), 0.012, 0.012, "gunmetal", segs=8)
		pb.add_strut(c + Vector((s * 0.066, -0.200, -0.115)), c + Vector((s * 0.186, -0.200, -0.115)), 0.018, 0.018, "rubber", segs=12)
		pb.add_strut(c + Vector((s * 0.186, -0.200, -0.115)), c + Vector((s * 0.198, -0.200, -0.115)), 0.021, 0.018, "gunmetal", segs=12)
	pb.add_box((0.050, 0.010, 0.016), c + Vector((0, -0.198, 0.012)), "orange", bevel=0.003)
	return pb.finish()


def build_outrider() -> list[bpy.types.Object]:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bikekit._MAT_CACHE.clear()
	PartBuilder.materials = get_materials
	objs = [build_front_wheel(), _disc_wheel("Wheel_Back", REAR_AXLE, 0.150), _disc_wheel("Wheel_Side", SIDE_AXLE, 0.140),
			build_fork(), build_hull(), build_mount(), build_gun()]
	bikekit.report("Verge_Outrider", objs)
	return objs


def main() -> None:
	a = bikekit.parse_args()
	objs = build_outrider()
	if a.get("export"):
		bikekit.export_glb("Verge_Outrider", objs, a["export"])
	if a.get("out"):
		bikekit.render_turnaround("outrider", a["out"], samples=int(a.get("samples", 32)))


main()
