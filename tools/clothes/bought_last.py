"""The last of the wardrobe: Drifter, Void suit, Warlord and Mystic, cut like
the outfits in `bought.py` and `bought_more.py`. Run through `make.py --outfit`."""
import numpy as np

import field
import make
from bought import TALL, opening, sink, sleeve_ray, wide_of
from bought_more import arm_strap, armhole, fixed, slung, tucked
from field import BELT, collar, fitted, leaning_ring, leg_shell, looking_round, showing, top_shell, widest_ring
from make import (CLOTH, LACE, LEATHER, LEATHER2, LINING, METAL, RUBBER, SECOND, SHIRT, SOLE, TRIM, UPPER, UPPER2, Piece, band, box, clip,
		follow, kept, patch, smoothstep, strip, stud, thinned, tree_of, tube)
from starter import ankles, back, belt, cuffs, finished_legs, front, hem_band, hood, landed, neck_of, side_pockets, turned_strip, yoke

# How high the shoes and boots reach up the shin, metres.
DECK, PRESSURE, WAR = 0.12, 0.26, 0.36


# --- Shared pieces ----------------------------------------------------------

def solid_of(shell, pieces):
	"""The cloth and what is sewn on it, to lay something over both."""
	return tree_of(*make.joined([shell[:2]] + [(p.v, p.f) for p in pieces]))


def evened(v, f, where, passes=30):
	"""The cloth drawn smooth where `where(v)` is 1: under a band or a bellows
	its folds would come through."""
	return make.smooth_values(v, f, passes, hold=1.0 - where(v))


def near(at, reach):
	"""1 within `reach` of `at`, none a little further off."""
	return lambda q: 1.0 - smoothstep(reach, reach + 0.025, np.abs(q - at))


def hoop(piece):
	"""A `strip` run right round something, its two ends made one."""
	m = 5
	piece.v[:m] = piece.v[-m:] = (piece.v[:m] + piece.v[-m:]) * 0.5
	piece.n = make.normals_of(piece.v, piece.f)
	both = piece.n[:m] + piece.n[-m:]
	piece.n[:m] = piece.n[-m:] = both / np.maximum(np.linalg.norm(both, axis=1, keepdims=True), 1e-9)
	return piece


def leg_ring(flat, body, s, y, half, thick, kind, count=18):
	"""A plain ring round one leg."""
	turns = np.linspace(0.0, 2.0 * np.pi, count + 1)
	return hoop(strip(flat, [(np.array([body.leg_x * s, y, body.leg_z]), np.array([np.sin(t), 0.0, np.cos(t)])) for t in turns], half, thick, kind, lift=0.003))


def laid(tree, points, lift=0.004):
	"""A line on the chest through (x, y) `points`, `lift` off what is there."""
	at = [landed(tree, front(x, y)(0.0, 0.0)) for x, y in points]
	return [p + [0.0, 0.0, lift] for p in at if p is not None]


def glyphs(tree, ray, rows, high):
	"""Lit marks in a row over the cloth, as `marks` lays them out: `ray(t, h)`
	looks out at the place `t` (0 to 1) along the row, `h` up from its middle.
	`high`: half the height of the tallest mark."""
	out = []
	for t, tall, off in rows:
		out.append(strip(tree, [ray(t, high * (off + tall * q)) for q in (-1.0, 1.0)], 0.0026, 0.0016, TRIM, lift=0.004))
	return out


def marks(count):
	"""How each of a row of `count` glyphs is drawn: (where along, how tall, how far up)."""
	tall = [1.0, 0.45, 1.0, 0.7, 0.35, 1.0, 0.55]
	off = [0.0, 0.5, 0.0, -0.3, -0.6, 0.0, 0.4]
	return [((k + 0.5) / count, tall[k % 7], off[k % 7]) for k in range(count) if k % 9 != 8]


# --- Drifter ----------------------------------------------------------------

def drifter(body):
	"""Whatever was left on the quay: a striped jersey with its sleeves
	pushed up under a weathered open vest, a charm on a cord, trousers rolled
	at the shin and held by a rope, a rag through it, and deck shoes."""
	low = 0.2

	def ease(y, crotch):
		return 0.012 + 0.008 * float(1.0 - smoothstep(body.knee, crotch, y)) + 0.005 * float(1.0 - smoothstep(low, body.knee, y))
	shell = leg_shell(body, low, ease, stiff=4.0, gather=0.04)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 2900)
	# The rope round the waist: two strands, its knot and its ends.
	ring, _ = leaning_ring(v, f, body.hip + BELT, 0.016, 48)
	legs = [Piece(nv, nf, CLOTH, n=n)]
	out = ring - ring.mean(0)
	out[:, 1] = 0
	out /= np.linalg.norm(out, axis=1, keepdims=True)
	closed = np.append(np.arange(48), 0)
	for strand in (0.0, np.pi):
		turn = np.arange(49) * 2.0 * np.pi * 12 / 48 + strand
		path = ring[closed] + out[closed] * (0.0085 + 0.0045 * np.cos(turn))[:, None] + np.outer(0.0075 * np.sin(turn), [0, 1, 0])
		legs.append(tube(path, 0.0072, LACE, sides=4))
	knot = ring[4] + out[4] * 0.014
	legs.append(stud(knot - out[4] * 0.008, out[4], 0.0165, 0.016, LACE, sides=7))
	for dx, long in ((-0.012, 0.115), (0.012, 0.085)):
		line = []
		for q in np.linspace(0.0, 1.0, 7):
			x, y = knot[0] + dx * (0.4 + q), knot[1] - 0.008 - long * q
			at = landed(flat, (np.array([x, y, body.leg_z]), np.array([0.0, 0.0, 1.0])))
			line.append((at if at is not None else knot) + [0.0, 0.0, 0.0075])
		legs.append(tube(line, 0.0052, LACE, sides=5))
		legs.append(stud(line[-1] + [0, 0.003, 0], [0, -1, 0], 0.0078, 0.014, LACE, sides=6))
	for s in (1.0, -1.0):
		legs.append(side_pockets(body, s, flat, SECOND))
	# Rolled at the shin, twice over.
	legs += ankles(v, f, low, 0.050, CLOTH, 0.0065)
	legs += ankles(v, f, low + 0.012, 0.026, CLOTH, 0.0115)
	# Mended at one knee, and a rag in the trim colour tucked in the rope.
	round_leg = looking_round(body, 1.0)
	legs.append(patch(flat, round_leg(body.knee + 0.012, 82), (0.047, 0.055), 0.006, 0.0028, LEATHER, puff=0.001, grid=(6, 7), outline=lambda px, py: (px + py * 0.12, py)))
	round_leg = looking_round(body, -1.0)
	for face, high, thick, lean in ((60, 0.066, 0.0055, 0.16), (46, 0.088, 0.0085, -0.10)):
		legs.append(patch(flat, round_leg(body.hip + 0.040 - high, face), (0.021, high), 0.004, thick, TRIM, puff=0.005, grid=(5, 7), taut=14,
				# Narrow where it is tucked in, widest near its slanted end.
				outline=lambda px, py, high=high, lean=lean: (px * (0.6 + 0.6 * float(smoothstep(high, -high * 0.8, py))) + (py - high) * lean,
						py + px * 0.9 * float(smoothstep(-high * 0.3, -high, py)))))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, low, SHIRT)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.013, blouse=0.012, sleeve_ease=0.015, stiff=4.0, wide_neck=0.012)
	v, f, _ = shell
	flat = tree_of(v, f)
	wide = wide_of(body)
	pushed = body.elbow + 0.07
	nv, nf, n = thinned(v, f, 3700)
	nv, nf, n, _ = clip(nv, nf, n, pushed - np.abs(nv[:, 0]))
	loose = nv
	nv = tucked(nv, n, hem + 0.012 - nv[:, 1], np.abs(nv[:, 0]) - pushed + 0.03)
	ring = neck_of(v, f)
	throat = ring[0][1]

	def gap(y):
		return (0.060 + 0.022 * smoothstep(body.chest - 0.06, throat, y) + 0.012 * smoothstep(hem + 0.08, hem, y)) * wide

	def vest(p):
		opened = np.maximum(np.abs(p[:, 0]) - gap(p[:, 1]), neck_z + 0.03 - p[:, 2])
		neck = np.hypot(p[:, 0], p[:, 2] - neck_z) - neck_r - 0.012 + 0.016 * smoothstep(neck_z, neck_z - 0.04, p[:, 2])
		return np.min([armhole(body, -0.006)(p), opened, np.where(p[:, 1] > body.chest, neck, 1.0), p[:, 1] - hem - 0.020], 0)
	cv, cf, cn, _ = clip(nv, nf, n, 0.014 - vest(loose))
	top = [Piece(cv, cf, CLOTH, n=cn), field.over(loose, nf, n, vest, 0.0062, LEATHER)]
	over = solid_of(shell, top[1:])
	top.append(hem_band(v, f, hem, 0.024, CLOTH))
	for s in (1.0, -1.0):
		ends = widest_ring(v, f, (pushed - 0.012) * s, 0.014, 24, [0, 1, 0], axis=0)
		ends[:, 0] = pushed * s
		top.append(band(ends, [s, 0, 0], [(-0.036, -0.002), (-0.034, 0.005), (-0.016, 0.0075), (0.002, 0.006), (0.007, 0.002), (0.005, -0.006), (-0.01, -0.011)], CLOTH))
		# The vest: a pocket low down with its flap, and a mended place.
		x = 0.108 * wide * s
		top.append(patch(over, front(x, hem + 0.066), (0.030 * wide, 0.034), 0.006, 0.0045, LEATHER, puff=0.005, grid=(5, 5)))
		top.append(patch(over, front(x, hem + 0.093), (0.033 * wide, 0.013), 0.004, 0.0105, LEATHER2, grid=(5, 3), sink=0.0))
		fixed(top, tree_of(top[-1].v, top[-1].f), front(x, hem + 0.087)(0.0, 0.0), lambda at: stud(at, [0, 0, 1], 0.0055, 0.0026, METAL))
	x = 0.112 * wide
	top.append(patch(over, front(x, body.chest + 0.028), (0.026 * wide, 0.024), 0.004, 0.0026, LEATHER2, grid=(4, 4), outline=lambda px, py: (px + py * 0.2, py - px * 0.15)))
	# The neck: a flat band, drawn level round the back, and the cord with its charm.
	for _ in range(8):
		ring[:, 1] = (np.roll(ring[:, 1], 1) + 2 * ring[:, 1] + np.roll(ring[:, 1], -1)) / 4
	top.append(band(ring, [0, 1, 0], [(-0.012, 0.0005), (-0.010, 0.0042), (0.006, 0.0045), (0.010, 0.0015), (0.007, -0.003), (-0.008, -0.004)], SECOND))
	all_ = solid_of(shell, top[1:])
	foot = body.chest + 0.012
	line = laid(all_, [((0.074 * (1 - q) ** 0.8) * s * wide, foot + (throat + 0.030 - foot) * (1.0 - q)) for s, qs in ((1.0, np.linspace(0, 1, 9)), (-1.0, np.linspace(1, 0, 9)[1:]))
			for q in qs], 0.0032)
	top.append(tube(line, 0.0021, LACE, sides=4))
	fixed(top, all_, front(0.0, foot - 0.012)(0.0, 0.0), lambda at: stud(at, [0, 0.05, 1], 0.0135, 0.004, METAL, sides=12))
	fixed(top, tree_of(top[-1].v, top[-1].f), front(0.0, foot - 0.012)(0.0, 0.0), lambda at: stud(at, [0, 0.05, 1], 0.0088, 0.0046, TRIM, sides=8))
	top[-1].stiff = True
	sink(top, 2)
	# The dark layer under it, down the forearm.
	top.append(kept(body, "PartBody", lambda m: (np.abs(m[:, 0]) > pushed - 0.03) & (np.abs(m[:, 0]) <= cuff - 0.005), SHIRT))
	arms = body.f[(np.abs(body.v[body.f][:, :, 0]) > body.elbow).all(1)]
	top += cuffs(body.v, arms, cuff + 0.024, 0.070, SHIRT)
	for piece in top[-3:]:
		piece.sunk = True
	top += showing(body, cuff + 0.025, neck_z, neck_r)
	follow(top, shell)
	shoes = field.boots(body, reach=DECK, rows=3, strap=False, upper=(LEATHER, LEATHER2, SOLE), tongue=0.28, tread=False, blunt=True)
	return fitted(body, top, legs, shoes, low - 0.03)


# --- Void suit --------------------------------------------------------------

def void_suit(body):
	"""A soft pressure suit: bellows at the elbows and knees, a helmet's
	ring at the neck, a chest unit with its hoses, locking rings at the wrists,
	lit piping, and heavy pressure boots."""
	def ease(y, crotch):
		full = 0.013 + 0.007 * (1.0 - smoothstep(body.knee, crotch, y))
		return 0.007 + (full - 0.007) * float(smoothstep(PRESSURE - 0.005, PRESSURE + 0.07, y))
	shell = leg_shell(body, PRESSURE - 0.03, ease, stiff=9.0, gather=0.02)
	v, f, w = shell
	at = body.knee + 0.15
	v = evened(v, f, lambda p: np.maximum(near(body.knee, 0.06)(p[:, 1]), near(at, 0.02)(p[:, 1]) * (p[:, 0] > 0)), 60)
	shell = v, f, w
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 2000)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body)
	# The bellows: dark between pale ribs.
	legs.append(field.over(nv, nf, n, lambda p: 0.060 - np.abs(p[:, 1] - body.knee), 0.0016, LINING))
	for s in (1.0, -1.0):
		round_leg = looking_round(body, s)
		for y in np.linspace(-0.045, 0.045, 5):
			legs.append(leg_ring(flat, body, s, body.knee + y, 0.0078, 0.0095, CLOTH, 16))
		for first, last in ((PRESSURE + 0.012, body.knee - 0.068), (body.knee + 0.068, body.hip + 0.01)):
			rays = [round_leg(y, 0.0)(0.0, 0.0) for y in np.linspace(last, first, 9)]
			legs.append(strip(flat, rays, 0.0085, 0.0018, LINING, lift=0.002))
			legs.append(strip(flat, rays, 0.0034, 0.0032, TRIM, lift=0.003))
	# A tool case on one thigh, and its strap.
	round_leg = looking_round(body, 1.0)
	# (Found on this leg's cloth alone: the legs meet not far above it.)
	legs.append(leg_ring(tree_of(v, f[(v[f][:, :, 0] > 0.004).all(1)]), body, 1.0, at, 0.0105, 0.0062, LEATHER, 30))
	legs.append(patch(flat, round_leg(at, 50), (0.040, 0.052), 0.008, 0.017, LEATHER, grid=(4, 5), taut=16))
	legs.append(patch(tree_of(legs[-1].v, legs[-1].f), round_leg(at + 0.004, 50), (0.030, 0.034), 0.004, 0.0035, SECOND, grid=(4, 4), taut=16))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, PRESSURE - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.013, blouse=0.004, sleeve_ease=0.013, stiff=9.0)
	v, f, w = shell
	v = evened(v, f, lambda p: near(body.elbow, 0.055)(np.abs(p[:, 0])), 120)
	shell = v, f, w
	flat = tree_of(v, f)
	wide = wide_of(body)
	nv, nf, n = thinned(v, f, 1750)
	nv = tucked(nv, n, hem + 0.012 - nv[:, 1], np.abs(nv[:, 0]) - cuff + 0.03)
	ring = neck_of(v, f)
	throat = ring[0][1]
	# Darker down the sides, the shoulders capped, bellows at the elbows. The
	# cloth is left out under all of it.
	layers = [(lambda p: np.min([np.abs(p[:, 0]) - 0.112 * wide, armhole(body, 0.0)(p), body.chest + 0.035 - p[:, 1]], 0), 0.0018, LINING),
			(yoke(body), 0.0036, SECOND), (lambda p: 0.056 - np.abs(np.abs(p[:, 0]) - body.elbow), 0.0016, LINING)]
	cv, cf, cn, _ = clip(nv, nf, n, 0.008 - np.max([layer[0](nv) for layer in layers], 0))
	top = [Piece(cv, cf, CLOTH, n=cn)] + [field.over(nv, nf, n, *layer) for layer in layers]
	top.append(hem_band(v, f, hem, 0.034, LEATHER))
	for s in (1.0, -1.0):
		for x in np.linspace(-0.042, 0.042, 5):
			top.append(hoop(arm_strap(flat, body, (body.elbow + x) * s, 0.0074, 0.0092, CLOTH, 12)))
		for first, last in ((body.shoulder + 0.045, body.elbow - 0.066), (body.elbow + 0.066, cuff - 0.05)):
			rays = [(np.array([x * s, body.arm_y, body.arm_z]), np.array([0.0, 1.0, 0.0])) for x in np.linspace(first, last, 7)]
			top.append(strip(flat, rays, 0.0085, 0.0018, LINING, lift=0.002))
			top.append(strip(flat, rays, 0.0034, 0.0032, TRIM, lift=0.003))
		# The glove's lock.
		top.append(hoop(arm_strap(flat, body, (cuff - 0.040) * s, 0.0045, 0.0105, METAL, 16)))
		top[-1].stiff = False
	top += cuffs(v, f, cuff, 0.034, LEATHER)
	# The helmet's ring: a soft neck inside, a metal seat and a lit line.
	coarse = ring[::2]
	inner = band(coarse, [0, 1, 0], [(-0.012, 0.002), (0.006, 0.001), (0.024, -0.006), (0.032, -0.010), (0.030, -0.015), (0.004, -0.012)], LINING, stitch=False)
	seat = band(coarse, [0, 1, 0], [(-0.016, -0.002), (-0.014, 0.011), (-0.002, 0.0165), (0.012, 0.0155), (0.018, 0.010), (0.018, 0.000), (0.008, -0.004)], METAL, stitch=False)
	seat.stiff = False
	lamp = band(coarse, [0, 1, 0], [(0.003, 0.0150), (0.0035, 0.0174), (0.0075, 0.0170), (0.008, 0.0145)], TRIM, stitch=False)
	top += [inner, seat, lamp]
	for turn in np.linspace(0.0, 2.0 * np.pi, 6, endpoint=False) + np.pi / 6:
		i = int(round(turn / (2.0 * np.pi) * len(ring))) % len(ring)
		way = ring[i] - ring.mean(0)
		way[1] = 0
		way /= np.linalg.norm(way)
		top.append(box(ring[i] + way * 0.0165 + [0, -0.006, 0], [np.cross([0, 1, 0], way), [0, 1, 0], way], (0.009, 0.006, 0.0038), LEATHER2))
	top += chest_unit(body, solid_of(shell, top[1:3]), ring, wide)
	# A flat plate behind, where a pack or a rig locks on.
	top.append(patch(flat, back(0.0, body.chest + 0.005), (0.085 * wide, 0.085), 0.016, 0.0075, LEATHER, grid=(7, 7), taut=20))
	on = tree_of(top[-1].v, top[-1].f)
	for y in (-0.04, 0.0, 0.04):
		top.append(strip(on, [back(x, body.chest + 0.005 + y)(0.0, 0.0) for x in np.linspace(-0.05, 0.05, 6) * wide], 0.0075, 0.002, RUBBER, lift=0.003))
	# The mission's patch on one arm.
	ray = sleeve_ray(body, -1.0, 0.085)
	top.append(patch(flat, lambda u, h: ray(u, h + 0.032), (0.021, 0.019), 0.007, 0.0022, SECOND, grid=(4, 4)))
	top.append(patch(tree_of(top[-1].v, top[-1].f), lambda u, h: ray(u, h + 0.032), (0.012, 0.010), 0.004, 0.0014, LEATHER, grid=(3, 3), sink=0.001))
	sink(top, 4)
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, pressure_boots(body), PRESSURE)


def chest_unit(body, solid, ring, wide):
	"""The box on the chest with its lamps and dial, and a hose from each side
	of it up to the helmet's ring."""
	y = body.chest - 0.012
	half = (0.066 * wide, 0.042)
	out = [patch(solid, front(0.0, y), half, 0.009, 0.020, LEATHER, grid=(6, 5), taut=24)]
	face = tree_of(out[0].v, out[0].f)
	out.append(patch(face, front(0.0, y + 0.012), (half[0] - 0.010, 0.019), 0.004, 0.0034, SECOND, grid=(5, 3), taut=16, sink=0.001))
	panel = tree_of(out[-1].v, out[-1].f)
	for k in range(3):
		fixed(out, panel, front((-0.030 + 0.017 * k) * wide, y + 0.012)(0.0, 0.0), lambda at: box(at, np.eye(3), (0.0056 * wide, 0.0085, 0.0018), TRIM))
		out[-1].stiff = True
	fixed(out, panel, front(0.030 * wide, y + 0.012)(0.0, 0.0), lambda at: stud(at, [0, 0, 1], 0.0125, 0.0055, METAL, sides=12))
	fixed(out, face, front(0.0, y - 0.024)(0.0, 0.0), lambda at: box(at, np.eye(3), (0.030 * wide, 0.0042, 0.0018), RUBBER))
	for s in (1.0, -1.0):
		# Out of the box's top corner, round over the chest and in under the ring.
		i = int(np.argmin(np.abs(np.arctan2(ring[:, 0], ring[:, 2] - ring[:, 2].mean()) - 0.72 * s)))
		end = ring[i]
		first = np.array([(half[0] - 0.012) * s, y + half[1] - 0.004])
		points = []
		for q in np.linspace(0.0, 1.0, 11):
			bow = 0.034 * wide * np.sin(np.pi * q) * s
			points.append((first[0] * (1 - q) + end[0] * q + bow, first[1] * (1 - q) + (end[1] - 0.012) * q))
		line = laid(solid, points, 0.0095)
		out.append(tube(line, 0.0080, RUBBER, sides=6))
		out[-1].stiff = False
		for at, way in ((line[0], line[1] - line[0]), (line[-1], line[-2] - line[-1])):
			way = way / np.linalg.norm(way)
			out.append(stud(at - way * 0.002, way, 0.0115, 0.013, METAL, sides=8))
		for q in range(2, len(line) - 2, 2):
			way = line[q + 1] - line[q - 1]
			way = way / np.linalg.norm(way)
			out.append(stud(line[q] - way * 0.002, way, 0.0098, 0.0045, LEATHER2, sides=6))
	return out


def pressure_boots(body):
	"""Heavy boots with a bellows at the ankle and a lit line round the shaft."""
	pieces = field.boots(body, reach=PRESSURE, rows=0, strap=False, upper=(UPPER, UPPER2, LACE), blunt=True)
	first = len(pieces)
	for s in (1.0, -1.0):
		shaft = next(p for p in pieces if p.kind == UPPER and p.v[:, 0].mean() * s > 0)
		tree = tree_of(shaft.v, shaft.f)
		leg = body.cloud[(body.cloud[:, 0] * s > 0) & (body.cloud[:, 1] < 0.5)]

		def around(y, half, thick, kind, count=22):
			cx, cz = field.leg_middle(leg, y)
			turns = np.linspace(0.0, 2.0 * np.pi, count + 1)
			return hoop(strip(tree, [(np.array([cx, y, cz]), np.array([np.sin(t), 0.0, np.cos(t)])) for t in turns], half, thick, kind, lift=0.003))
		for y in (0.132, 0.147, 0.162):
			pieces.append(around(y, 0.0056, 0.0062, UPPER2))
		pieces.append(around(0.200, 0.0125, 0.0045, LEATHER))
		pieces.append(around(0.226, 0.0030, 0.0036, TRIM))
		way = np.array([0.85 * s, 0.0, 0.53])
		cx, cz = field.leg_middle(leg, 0.2)
		fixed(pieces, tree_of(pieces[-2].v, pieces[-2].f), (np.array([cx, 0.2, cz]), way / np.linalg.norm(way)),
				lambda at: box(at, [np.cross([0, 1, 0], way), [0, 1, 0], way], (0.013, 0.015, 0.0036), METAL))
	follow(pieces[first:], (body.v, body.f, body.w))
	return pieces


# --- Warlord ----------------------------------------------------------------

def warlord(body):
	"""A quilted war coat, corded across the chest, edged in braid, a satin sash over
	it held by a boss, plates on both shoulders, and tall boots with greaves."""
	def ease(y, crotch):
		full = 0.011 + 0.012 * (1.0 - smoothstep(body.knee, crotch, y)) * float(smoothstep(body.knee - 0.02, body.knee + 0.06, y))
		return 0.006 + (full - 0.006) * float(smoothstep(WAR - 0.005, WAR + 0.08, y))
	shell = leg_shell(body, WAR - 0.03, ease, stiff=6.0, gather=0.03)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 2800)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body)
	# The belt's plate, over its plain buckle.
	at = legs[2].v.mean(0) + [0, 0, 0.004]
	legs.append(box(at, np.eye(3), (0.034, 0.0235, 0.0040), TRIM))
	legs[-1].stiff = True
	legs.append(stud(at + [0, 0, 0.0035], [0, 0, 1], 0.0145, 0.0060, METAL, sides=10))
	for s in (1.0, -1.0):
		round_leg = looking_round(body, s)
		legs.append(turned_strip(body, s, flat, WAR + 0.004, body.hip + 0.02, 0.0, 0.0095, TRIM))
		# A guard hung from the belt over the thigh, riveted.
		guard = round_leg(body.hip - 0.062, 22)
		legs.append(patch(flat, guard, (0.070, 0.092), 0.022, 0.0085, LEATHER, puff=0.003, grid=(8, 9), taut=18))
		on = tree_of(legs[-1].v, legs[-1].f)
		legs.append(patch(on, guard, (0.052, 0.070), 0.016, 0.0036, LEATHER2, grid=(6, 7), taut=14))
		for u in (-0.060, 0.060):
			for h in (-0.055, 0.0, 0.055):
				o, way = guard(u, h)
				fixed(legs, on, (o, way), lambda at: stud(at, way, 0.0052, 0.0030, METAL, sides=6))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, WAR - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.012, blouse=0.004, sleeve_ease=0.012, stiff=9.0)
	v, f, w = shell
	wide = wide_of(body)
	# The sash's line, from the left shoulder to the right hip, and the
	# coat drawn smooth under it.
	high, foot = np.array([0.120 * wide, body.neck - 0.035]), np.array([-0.125 * wide, hem + 0.075])
	along = (high - foot) / np.linalg.norm(high - foot)
	side = np.array([along[1], -along[0]])
	v = evened(v, f, lambda p: near(0.0, 0.040)((p[:, :2] - foot) @ side) * (np.abs(p[:, 0]) < body.shoulder - 0.01) * (p[:, 1] > hem + 0.02))
	shell = v, f, w
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 2400)
	ring = neck_of(v, f)
	throat = ring[0][1]
	nv = tucked(nv, n, hem + 0.012 - nv[:, 1], np.abs(nv[:, 0]) - cuff + 0.066)
	top = [Piece(nv, nf, CLOTH, n=n), hem_band(v, f, hem, 0.032, TRIM)]
	# Closed down the front under braid, with corded loops across to buttons.
	top.append(patch(flat, front(0.0, (hem + 0.016 + throat) * 0.5), (0.019, (throat - hem - 0.016) * 0.5), 0.002, 0.0030, SECOND, grid=(3, 14), sink=0.002))
	placket = solid_of(shell, top[-1:])
	for s in (1.0, -1.0):
		top.append(strip(placket, [front(0.0185 * s, y)(0.0, 0.0) for y in np.linspace(hem + 0.024, throat - 0.004, 16)], 0.0036, 0.0036, TRIM, lift=0.004))
	for y in np.linspace(hem + 0.060, throat - 0.045, 5):
		if abs((np.array([0.0, y]) - foot) @ side) > 0.050:
			fixed(top, placket, front(0.0, y)(0.0, 0.0), lambda at: stud(at, [0, 0, 1], 0.0090, 0.0060, TRIM, sides=8))
			top[-1].stiff = True
		for s in (1.0, -1.0):
			reach = (0.072 + 0.018 * float(smoothstep(hem, throat - 0.05, y))) * wide
			line = [((0.012 + (reach - 0.012) * q) * s, y + 0.0065 * h) for q, h in
					((0.0, 0.5), (0.35, 0.8), (0.75, 0.9), (0.95, 1.4), (1.04, 0.0), (0.95, -1.4), (0.75, -0.9), (0.35, -0.8), (0.0, -0.5))]
			# None whose end would come out from under the sash.
			if abs((np.array(line[4]) - foot) @ side) > 0.050 and (np.array(line[4]) - foot) @ side * s > 0:
				top.append(tube(laid(placket, line, 0.0022), 0.0030, TRIM, sides=3))
	# The collar, high, corded along its top.
	top += collar(ring, shut=True, kind=SECOND)
	way = ring - ring.mean(0)
	way[:, 1] = 0
	way /= np.linalg.norm(way, axis=1, keepdims=True)
	top.append(tube(ring[1:] + [0, 0.0405, 0] + way[1:] * 0.0002, 0.0036, TRIM, sides=5))
	# Deep cuffs between two braids.
	top += cuffs(v, f, cuff, 0.070, SECOND)
	for s in (1.0, -1.0):
		top.append(hoop(arm_strap(flat, body, (cuff - 0.070) * s, 0.0050, 0.0072, TRIM, 16)))
		top.append(hoop(arm_strap(flat, body, (cuff - 0.012) * s, 0.0040, 0.0085, TRIM, 16)))
	# The sash, edged, and its boss.
	solid = solid_of(shell, top[1:])
	sash = hoop(slung(solid, high, foot, body, 0.034, 0.0036, SECOND, 38))
	sash.uv[:, 1] = make.FAR
	top.append(sash)
	over = tree_of(sash.v, sash.f)
	for s in (1.0, -1.0):
		top.append(hoop(slung(over, high + side * 0.029 * s, foot + side * 0.029 * s, body, 0.0030, 0.0022, TRIM, 38)))
	x, y = foot + (high - foot) * 0.47
	fixed(top, over, front(x, y)(0.0, 0.0), lambda at: stud(at, [0, 0.05, 1], 0.0270, 0.0070, METAL, sides=14))
	fixed(top, tree_of(top[-1].v, top[-1].f), front(x, y)(0.0, 0.0), lambda at: stud(at, [0, 0.05, 1], 0.0165, 0.0055, TRIM, sides=10))
	top[-1].stiff = True
	for s in (1.0, -1.0):
		top += pauldron(body, flat, s)
	sink(top, 1)
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, greaves(body), WAR)


def pauldron(body, flat, s):
	"""Three plates of metal down one shoulder, each edged in the trim colour."""
	out = []
	for at, thick, round_ in ((0.094, 0.008, 0.100), (0.054, 0.0125, 0.112), (0.010, 0.0170, 0.112)):
		def ray(u, h, at=at):
			turn = h / 0.075
			return np.array([(body.shoulder + at + u) * s, body.arm_y - 0.01, body.arm_z]), np.array([0.0, np.cos(turn), np.sin(turn)])

		def narrowed(px, py):
			return px * (1.0 - 0.32 * (py / 0.12) ** 2), py
		out.append(patch(flat, ray, (0.030, round_), 0.020, thick, METAL, puff=0.005, grid=(4, 8), taut=18, turn_in=0.004, outline=narrowed))
		on = tree_of(out[-1].v, out[-1].f)
		out.append(strip(on, [ray(narrowed(0.0235, h)[0], h) for h in np.linspace(-round_ + 0.014, round_ - 0.014, 11)], 0.0036, 0.0022, TRIM, lift=0.004))
	for piece in out:
		piece.stiff = False
	return out


def greaves(body):
	"""Tall boots, a plate up each shin, corded round the top."""
	pieces = field.boots(body, reach=WAR, rows=0, strap=False, blunt=True)
	first = len(pieces)
	for s in (1.0, -1.0):
		shaft = next(p for p in pieces if p.kind == LEATHER and p.v[:, 0].mean() * s > 0)
		tree = tree_of(shaft.v, shaft.f)
		leg = body.cloud[(body.cloud[:, 0] * s > 0) & (body.cloud[:, 1] < 0.5)]
		cx, cz = field.leg_middle(leg, 0.25)

		def ray(u, h):
			turn = u / 0.055
			return np.array([cx, 0.238 + h, cz]), np.array([np.sin(turn), 0.0, np.cos(turn)])

		def shaped(px, py):
			return px * (1.0 + 0.22 * py / 0.09), py + 0.016 * (1.0 - (px / 0.045) ** 2) * float(smoothstep(0.03, 0.09, py))
		for y in (0.175, 0.292):
			turns = np.linspace(0.0, 2.0 * np.pi, 23)
			pieces.append(hoop(strip(tree, [(np.array([cx, y, cz]), np.array([np.sin(t), 0.0, np.cos(t)])) for t in turns], 0.0085, 0.0036, LEATHER2, lift=0.003, stitch=True)))
		pieces.append(patch(tree, ray, (0.045, 0.090), 0.014, 0.0085, METAL, puff=0.004, grid=(6, 9), taut=18, turn_in=0.004, outline=shaped))
		on = tree_of(pieces[-1].v, pieces[-1].f)
		pieces.append(strip(on, [ray(0.0, h) for h in np.linspace(-0.074, 0.088, 10)], 0.0036, 0.0026, TRIM, lift=0.004))
		turns = np.linspace(0.0, 2.0 * np.pi, 25)
		pieces.append(hoop(strip(tree, [(np.array([cx, WAR - 0.034, cz]), np.array([np.sin(t), 0.0, np.cos(t)])) for t in turns], 0.0040, 0.0060, TRIM, lift=0.003)))
	for piece in pieces[first:]:
		piece.sunk = True
		piece.stiff = False
	follow(pieces[first:], (body.v, body.f, body.w))
	return pieces


# --- Mystic -----------------------------------------------------------------

def mystic(body):
	"""A hooded wrap in satin, crossed over the chest under a wide sash, lit
	marks round the sash and cuffs, a stone at the throat, drapes at the hips over full
	trousers, and tall soft boots."""
	def ease(y, crotch):
		full = 0.013 + 0.012 * (1.0 - smoothstep(body.knee, crotch, y))
		return 0.007 + (full - 0.007) * float(smoothstep(TALL - 0.005, TALL + 0.06, y))
	shell = leg_shell(body, TALL - 0.03, ease, stiff=3.5, gather=0.07)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3100)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body)
	for s in (1.0, -1.0):
		round_leg = looking_round(body, s)
		high = 0.125
		drape = round_leg(body.hip + 0.034 - high, 12)

		def cutout(px, py, high=high):
			# Wide at the belt, to a point down the outside of the thigh.
			t = float(smoothstep(high * 0.2, -high, py))
			return px * (1.0 - 0.30 * t), py - 0.075 * (1.0 - abs(px) / 0.082) * t
		legs.append(patch(flat, drape, (0.082, high), 0.004, 0.0062, SECOND, puff=0.003, grid=(8, 10), taut=18, outline=cutout))
		on = tree_of(legs[-1].v, legs[-1].f)
		edge = [cutout(-0.076, h) for h in np.linspace(high - 0.03, -high + 0.005, 8)] + [cutout(x, -high + 0.005) for x in np.linspace(-0.076, 0.076, 11)[1:]] \
				+ [cutout(0.076, h) for h in np.linspace(-high + 0.005, high - 0.03, 8)[1:]]
		legs.append(strip(on, [drape(*p) for p in edge], 0.0026, 0.0024, TRIM, lift=0.003))
		for k in range(3):
			h = -0.105 + 0.040 * k
			reach = 0.024 + 0.008 * k
			legs.append(strip(on, [drape(x, h + 0.55 * abs(x)) for x in np.linspace(-reach, reach, 7)], 0.0032, 0.0024, TRIM, lift=0.003))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, TALL - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.012, blouse=0.004, sleeve_ease=0.019, stiff=4.0, wide_neck=0.006)
	v, f, w = shell
	v = evened(v, f, lambda p: near(hem + 0.05, 0.05)(p[:, 1]) * (np.abs(p[:, 0]) < body.shoulder))
	shell = v, f, w
	flat = tree_of(v, f)
	wide = wide_of(body)
	nv, nf, n = thinned(v, f, 3300)
	nv = tucked(nv, n, hem + 0.012 - nv[:, 1], np.abs(nv[:, 0]) - cuff + 0.06)
	ring = neck_of(v, f)
	throat = ring[0][1]
	foot = body.chest + 0.012
	sash_y = hem + 0.052

	def edge(y):
		return 0.058 * wide * (y - foot) / (throat - foot)
	levels = [lambda p: p[:, 2] - body.arm_z, lambda p: throat + 0.028 - p[:, 1], lambda p: edge(p[:, 1]) - p[:, 0], lambda p: p[:, 0] + edge(p[:, 1])]
	top = opening(nv, nf, n, levels, SHIRT)
	top.append(hem_band(v, f, hem, 0.030, SECOND))
	# The wrap's borders: the right over the left, down into the sash.
	for s, last, thick in ((-1.0, foot + 0.012, 0.0030), (1.0, sash_y + 0.02, 0.0050)):
		ys = np.linspace(throat - 0.002, last, 20)

		def across(y, off, s=s):
			return edge(y) * s + off * s
		top.append(strip(flat, [front(across(y, 0.012), y)(0.0, 0.0) for y in ys], 0.0165, thick, SECOND, lift=0.004, stitch=True))
		on = solid_of(shell, top[-1:])
		top.append(strip(on, [front(across(y, 0.026), y)(0.0, 0.0) for y in ys], 0.0024, 0.0022, TRIM, lift=0.004))
	# The sash, a cord above and below it, marks between.
	solid = solid_of(shell, top[3:])
	middle = np.array([0.0, sash_y, body.arm_z + 0.03])

	def round_waist(t, h):
		turn = 2.0 * np.pi * t
		return middle + [0.0, h, 0.0], np.array([np.sin(turn), 0.0, np.cos(turn)])
	top.append(hoop(strip(solid, [round_waist(t, 0.0) for t in np.linspace(0, 1, 45)], 0.031, 0.0052, SECOND, lift=0.005)))
	on = tree_of(top[-1].v, top[-1].f)
	for h in (-0.025, 0.025):
		top.append(hoop(strip(on, [round_waist(t, h) for t in np.linspace(0, 1, 45)], 0.0026, 0.0026, TRIM, lift=0.005)))
	top += glyphs(on, round_waist, marks(45), 0.012)
	top += hood(flat, ring)
	# Full cuffs, turned back wider than the sleeve, marked round.
	for s in (1.0, -1.0):
		ends = widest_ring(v, f, (cuff - 0.018) * s, 0.014, 24, [0, 1, 0], axis=0)
		ends[:, 0] = cuff * s
		top.append(band(ends, [s, 0, 0], [(-0.072, -0.002), (-0.070, 0.0060), (-0.035, 0.0075), (0.002, 0.0100), (0.006, 0.0080), (0.004, 0.0010), (-0.02, -0.006)], SECOND))
		on = tree_of(top[-1].v, top[-1].f)

		def round_arm(t, h, s=s):
			turn = 2.0 * np.pi * t
			return np.array([(cuff - 0.036 + h) * s, body.arm_y, body.arm_z]), np.array([0.0, np.sin(turn), np.cos(turn)])
		top += glyphs(on, round_arm, marks(15), 0.011)
	# The stone, in its setting, on a cord from under the hood.
	all_ = solid_of(shell, [top[1]] + top[3:7])
	hang = foot + 0.030
	line = laid(all_, [(0.052 * wide * s * (1.0 - q), throat + 0.002 - (throat - hang) * q) for s, qs in ((1.0, np.linspace(0, 1, 7)), (-1.0, np.linspace(1, 0, 7)[1:])) for q in qs], 0.0030)
	top.append(tube(line, 0.0022, METAL, sides=4))
	top[-1].stiff = False
	fixed(top, all_, front(0.0, hang - 0.014)(0.0, 0.0), lambda at: stud(at, [0, 0.1, 1], 0.0175, 0.0050, METAL, sides=8))
	fixed(top, tree_of(top[-1].v, top[-1].f), front(0.0, hang - 0.014)(0.0, 0.0), lambda at: stud(at, [0, 0.1, 1], 0.0120, 0.0065, TRIM, sides=6))
	top[-1].stiff = True
	sink(top, 2)
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, soft_boots(body), TALL)


def soft_boots(body):
	"""Tall soft boots, bound at the ankle and shin."""
	pieces = field.boots(body, reach=TALL, rows=0, strap=False, tread=False, under=RUBBER, blunt=True)
	first = len(pieces)
	for s in (1.0, -1.0):
		shaft = next(p for p in pieces if p.kind == LEATHER and p.v[:, 0].mean() * s > 0)
		tree = tree_of(shaft.v, shaft.f)
		leg = body.cloud[(body.cloud[:, 0] * s > 0) & (body.cloud[:, 1] < 0.5)]
		for y, lean, kind in ((0.150, 0.010, LEATHER2), (0.176, -0.010, LEATHER2), (0.202, 0.010, LEATHER2), (0.240, 0.0, TRIM)):
			cx, cz = field.leg_middle(leg, y)
			turns = np.linspace(0.0, 2.0 * np.pi, 23)
			pieces.append(hoop(strip(tree, [(np.array([cx, y + lean * np.sin(t), cz]), np.array([np.sin(t), 0.0, np.cos(t)])) for t in turns],
					0.0100 if kind != TRIM else 0.0030, 0.0036, kind, lift=0.003, stitch=kind != TRIM)))
	follow(pieces[first:], (body.v, body.f, body.w))
	return pieces


# Outfit (`Human.OUTFITS`) -> what makes it.
OUTFITS = {"Beach": drifter, "Spacesuit": void_suit, "SciFi": void_suit, "King": warlord, "Witch": mystic}
