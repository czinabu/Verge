"""The free starter outfits: Hoodie, Street, Rigger and Homesteader, cut from
the shells, boots and fits in `field.py`. Run through `make.py --outfit`."""
import numpy as np

import field
import make
from field import BELT, HEM, collar, fitted, hung_over, leg_shell, leaning_ring, looking_round, showing, slice_ring, top_shell, widest_ring
from make import (CLOTH, LEATHER, LEATHER2, LINING, METAL, RIB, SECOND, SHIRT, SOLE, TAPE, TRIM, UPPER, UPPER2, Piece, Vector, band, box,
		clear_of, edge_loop, even_ring, follow, kept, normals_of, patch, smoothstep, strip, stud, thinned, tree_of)

# How high each kind of shoe reaches up the shin, metres (`Human.BOOTS`).
TRAINER, WORK_LOW, WORK_HIGH = 0.125, 0.2, 0.22


# --- Shared pieces ----------------------------------------------------------

def front(x0, y0):
	"""A `patch` ray looking out of the chest."""
	return lambda u, h: (np.array([x0 + u, y0 + h, -0.03]), np.array([0.0, 0.0, 1.0]))


def back(x0, y0):
	return lambda u, h: (np.array([x0 + u, y0 + h, 0.0]), np.array([0.0, 0.0, -1.0]))


def landed(tree, ray):
	"""Where a ray meets the cloth."""
	origin, way = ray
	hit = tree.ray_cast(Vector(origin), Vector(way))[0]
	return None if hit is None else np.array(hit)


def hem_band(v, f, hem, high, kind):
	"""The band a top ends in, `high` tall, turned in under the cloth."""
	ring, lean = leaning_ring(v, f, hem + 0.02, 0.013, 52)
	ring += (np.array([0, 1, 0]) + lean) * -0.016
	return band(ring, [0, -1, 0], [(-high, -0.003), (-high + 0.003, 0.0045), (0.0, 0.0055), (0.006, 0.0035), (0.006, -0.002), (-high + 0.004, -0.004)],
			kind, lean=-lean)


def cuffs(v, f, cuff, high, kind):
	out = []
	for s in (1.0, -1.0):
		ring = widest_ring(v, f, (cuff - 0.018) * s, 0.014, 24, [0, 1, 0], axis=0)
		ring[:, 0] = cuff * s
		out.append(band(ring, [s, 0, 0], [(-high, -0.003), (-high + 0.003, 0.004), (0.004, 0.004), (0.009, 0.002), (0.008, -0.003), (-high + 0.012, -0.006)], kind))
	return out


def ankles(v, f, low, high, kind, thick=0.0055):
	"""A knitted cuff at the foot of each trouser leg."""
	out = []
	for s in (1.0, -1.0):
		one = f[(v[f][:, :, 0] * s > 0).all(1)]
		ring = widest_ring(v, one, low + 0.016, 0.01, 26, [0, 0, 1])
		# Down past the cloth it gathers.
		ring[:, 1] = low - 0.008
		out.append(band(ring, [0, -1, 0], [(-high, -0.003), (-high + 0.003, thick), (0.0, thick + 0.0005), (0.005, thick - 0.0015), (0.004, -0.003), (-high + 0.012, -0.005)], kind))
	return out


def waistband(v, f, body, kind):
	ring, lean = leaning_ring(v, f, body.hip + BELT, 0.016, 44)
	return band(ring, [0, 1, 0], [(-0.02, 0.0), (-0.019, 0.0072), (0.019, 0.0072), (0.02, 0.0)], kind, lean=lean)


def neck_of(v, f):
	return even_ring(v[edge_loop(v, f, lambda p: -p[1] * 2 + np.hypot(p[0], p[2]))], 1, 40, [0, 0, 1])


def zip_up(flat, low, high, pull=True):
	"""A zip up the middle of the chest and its pull."""
	heights = np.linspace(low, high, 22)
	pieces = [strip(flat, [front(0.0, y)(0.0, 0.0) for y in heights], 0.0105, 0.0016, SECOND, lift=0.003, stitch=True),
			strip(flat, [front(0.0, y)(0.0, 0.0) for y in heights], 0.0032, 0.0034, METAL, lift=0.005)]
	at = landed(flat, front(0.0, high - 0.035)(0.0, 0.0))
	if pull and at is not None:
		pieces.append(box(at + [0, 0, 0.0055], np.eye(3), (0.0042, 0.013, 0.0016), METAL))
	return pieces


def turned_strip(body, s, flat, low, high, face, half, kind):
	"""A stripe down a trouser leg, `face` degrees round from its outer side."""
	round_leg = looking_round(body, s)
	return strip(flat, [round_leg(y, face)(0.0, 0.0) for y in np.linspace(high, low, 26)], half, 0.0018, kind, lift=0.003)


def welts(body, flat, hem, kind):
	"""Slanted hand pockets at the waist."""
	wide = 0.5 + 0.5 * body.shoulder / 0.212
	return [patch(flat, front(0.108 * wide * s, hem + 0.098), (0.008, 0.046), 0.003, 0.004, kind, grid=(3, 7),
			outline=lambda px, py, s=s: (px + py * 0.38 * s, py)) for s in (1.0, -1.0)]


def side_pockets(body, s, flat, kind):
	"""The slanted mouth of a trouser pocket at the hip."""
	round_leg = looking_round(body, s)
	return patch(flat, round_leg(body.hip - 0.045, 38), (0.005, 0.05), 0.003, 0.003, kind, grid=(2, 7), outline=lambda px, py: (px + py * 0.25, py))


def tape(tree, centre, axis, count=36):
	"""A band of reflective tape right round a limb or the trunk, on the
	cloth `tree`, looking out from `centre`. `axis`: 0 an arm, 1 the rest."""
	turns = np.linspace(0.0, 2.0 * np.pi, count + 1)
	ways = [np.array([0.0, np.sin(t), np.cos(t)]) if axis == 0 else np.array([np.sin(t), 0.0, np.cos(t)]) for t in turns]
	return strip(tree, [(np.asarray(centre, float), way) for way in ways], 0.0135, 0.0044, TAPE, lift=0.003)


def trainers(body, stripes):
	"""Low trainers: a knitted upper, a pale sole and `stripes` on the outside."""
	pieces = field.boots(body, reach=TRAINER, rows=4, strap=False, upper=(UPPER, UPPER2, SOLE), tongue=0.28, tread=False)
	foot = body.parts["PartFeet"]["v"]
	for s in (1.0, -1.0):
		mine = foot[foot[:, 0] * s > 0]
		shell = [p for p in pieces if p.kind in (UPPER, UPPER2) and p.v[:, 0].mean() * s > 0]
		tree = tree_of(*make.joined([(p.v, p.f) for p in shell]))
		toe, heel = mine[:, 2].max(), mine[:, 2].min()
		for k in range(stripes):
			# Slanted up toward the laces.
			start = heel + (toe - heel) * (0.36 + 0.10 * k)
			rays = [(np.array([mine[:, 0].mean(), 0.034 + 0.034 * t, start + 0.030 * t]), np.array([s, 0.0, 0.0])) for t in np.linspace(0, 1, 6)]
			pieces.append(strip(tree, rays, 0.0042, 0.0014, TRIM, lift=0.002))
	follow(pieces[-2 * stripes:], (body.v, body.f, body.w))
	return pieces


def soft_legs(body, low, straight):
	"""Joggers or track trousers down to the ankle."""
	def ease(y, crotch):
		full = 0.011 + 0.010 * (1.0 - smoothstep(body.knee, crotch, y)) + straight * (1.0 - smoothstep(0.2, body.knee, y))
		return 0.007 + straight * 0.5 + (full - 0.007 - straight * 0.5) * float(smoothstep(low + 0.02, low + 0.1, y))
	v, f, w = leg_shell(body, low, ease, stiff=3.5, gather=0.06)
	nv, nf, n = thinned(v, f, 3400)
	return (v, f, w), [Piece(nv, nf, CLOTH, n=n)]


def finished_legs(body, shell, pieces, low, sock):
	"""The trousers with what shows under them, and what a top hangs over."""
	pieces.append(kept(body, "PartLegs", lambda m: m[:, 1] < low + 0.04, sock))
	follow(pieces, shell)
	return pieces, hung_over(body, shell, pieces)


# --- Hoodie -----------------------------------------------------------------

def hoodie(body):
	low = 0.118
	shell, legs = soft_legs(body, low, 0.004)
	v, f, _ = shell
	flat = tree_of(v, f)
	legs.append(waistband(v, f, body, RIB))
	legs += ankles(v, f, low, 0.055, RIB)
	for s in (1.0, -1.0):
		legs.append(side_pockets(body, s, flat, SECOND))
	legs, under = finished_legs(body, shell, legs, low, SHIRT)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.015, blouse=0.019, sleeve_ease=0.015, stiff=4.0, wide_neck=0.006)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 4400)
	top = [Piece(nv, nf, CLOTH, n=n), hem_band(v, f, hem, 0.046, RIB)] + cuffs(v, f, cuff, 0.05, RIB)
	wide = 0.5 + 0.5 * body.shoulder / 0.212
	# The pouch across the belly, narrower at the top.
	high = 0.06
	top.append(patch(flat, front(0.0, hem + 0.115), (0.118 * wide, high), 0.012, 0.005, CLOTH, puff=0.008, grid=(12, 8),
			outline=lambda px, py: (px * (1.0 - 0.32 * float(smoothstep(-high * 0.3, high, py))), py)))
	ring = neck_of(v, f)
	top += hood(flat, ring)
	# Drawstrings from under the hood, with their tips.
	tree = tree_of(*make.joined([(v, f)] + [(p.v, p.f) for p in top[-2:]]))
	for s in (1.0, -1.0):
		heights = np.linspace(ring[0][1] - 0.004, ring[0][1] - 0.15 - 0.012 * s, 14)
		rays = [(np.array([(0.030 + 0.006 * np.sin(k * 0.5)) * s, y, 0.3]), np.array([0.0, 0.0, -1.0])) for k, y in enumerate(heights)]
		top.append(strip(tree, rays, 0.0032, 0.0044, TRIM, lift=0.005))
		end = landed(tree, rays[-1])
		if end is not None:
			top.append(box(end + [0, -0.008, 0.003], np.eye(3), (0.0036, 0.011, 0.0032), METAL))
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, trainers(body, 1), TRAINER)


def hood(flat, ring):
	"""A hood let down: a soft roll round the neck that falls into a bag
	behind, and its lining where it stands open."""
	n = len(ring)
	c = ring.mean(0)
	out = ring - c
	out[:, 1] = 0
	out /= np.linalg.norm(out, axis=1, keepdims=True)
	turn = np.arctan2(ring[:, 0] - c[0], ring[:, 2] - c[2])
	behind = (0.5 - 0.5 * np.cos(turn)) ** 1.3
	lining = [((-0.004, -0.014), (0.0, 0.0)), ((0.001, 0.006), (0.003, 0.0)), ((0.006, 0.020), (0.016, 0.014))]
	outside = [((0.006, 0.020), (0.016, 0.014)), ((0.012, 0.024), (0.028, 0.017)), ((0.021, 0.018), (0.042, 0.010)), ((0.027, 0.004), (0.052, -0.004)),
			((0.028, -0.012), (0.055, -0.026)), ((0.022, -0.024), (0.050, -0.052)), ((0.012, -0.031), (0.038, -0.072)), ((0.002, -0.034), (0.022, -0.082))]

	def sheet(rows, kind, lift, tuck):
		v = np.zeros((n, len(rows), 3))
		for k, ((o, up), (o2, up2)) in enumerate(rows):
			# Folds: it creases where it turns down.
			crease = 0.0035 * behind * np.sin(turn * 7.0 + k * 0.5) * min(k, 3) / 3.0
			v[:, k] = ring + out * (o + o2 * behind + crease)[:, None]
			# The two sides meet low at the throat.
			v[:, k, 1] += up + up2 * behind - 0.016 * (1.0 - smoothstep(0.0, 0.8, np.abs(turn)))
		m = len(rows)
		flat_v = v.reshape(-1, 3)
		if tuck:
			flat_v = clear_of(flat, flat_v, 0.004)
			for i in range(m - 1, n * m, m):
				at, normal, _, _ = flat.find_nearest(Vector(flat_v[i]))
				flat_v[i] = np.array(at) - np.array(normal) * 0.003
		f = []
		for i in range(n):
			for k in range(m - 1):
				a, b = i * m + k, i * m + k + 1
				d, e = (i + 1) % n * m + k, (i + 1) % n * m + k + 1
				f += [(a, b, e), (a, e, d)]
		f = np.array(f)
		normal = normals_of(flat_v, f)
		wanted = np.repeat(out, m, 0) * (1.0 if tuck else -1.0)
		if (normal * wanted).sum() < 0:
			f, normal = f[:, ::-1], -normal
		return Piece(flat_v, f, kind, n=normal, lift=lift)
	return [sheet(lining, LINING, 0.002, False), sheet(outside, CLOTH, 0.006, True)]


# --- Street -----------------------------------------------------------------

def street(body):
	"""A track suit: a zipped jacket with pale shoulders, and stripes."""
	low = 0.108
	shell, legs = soft_legs(body, low, 0.009)
	v, f, _ = shell
	flat = tree_of(v, f)
	# In the cloth itself, or it would double the jacket's pale hem.
	legs.append(waistband(v, f, body, CLOTH))
	for s in (1.0, -1.0):
		for face in (-9.0, 9.0):
			legs.append(turned_strip(body, s, flat, low + 0.045, body.hip + 0.02, face, 0.0055, TRIM))
		legs.append(side_pockets(body, s, flat, SECOND))
	legs += ankles(v, f, low, 0.034, SECOND, 0.0085)
	legs, under = finished_legs(body, shell, legs, low, SHIRT)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, blouse=0.017, stiff=4.5)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 4000)
	top = [Piece(nv, nf, CLOTH, n=n), hem_band(v, f, hem, 0.034, SECOND)] + cuffs(v, f, cuff, 0.036, SECOND)
	top.append(field.over(nv, nf, n, yoke(body), 0.0022, SECOND))
	ring = neck_of(v, f)
	top += collar(ring, shut=True)
	top += zip_up(flat, hem - 0.004, ring[0][1] + 0.004)
	top += welts(body, flat, hem, SECOND)
	for s in (1.0, -1.0):
		for z in (-0.0095, 0.0095):
			rays = [(np.array([x * s, body.arm_y + 0.2, body.arm_z + z]), np.array([0.0, -1.0, 0.0])) for x in np.linspace(body.shoulder + 0.035, cuff - 0.03, 26)]
			top.append(strip(flat, rays, 0.0055, 0.0018, TRIM, lift=0.003))
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, trainers(body, 3), TRAINER)


def yoke(body):
	"""Over the shoulders, down to a shallow V on the chest and back, out to
	the armholes' seams."""
	def inside(p):
		x = np.abs(p[:, 0])
		armhole = body.shoulder + 0.018 - (p[:, 1] - body.arm_y) * 0.22 - x
		return np.minimum(p[:, 1] - (body.chest + 0.085 + x * 0.25), armhole)
	return inside


# --- Work trousers and boots ------------------------------------------------

def work_legs(body, reach, pads):
	"""Work trousers tucked into boots `reach` high, `pads` at the knees."""
	def ease(y, crotch):
		full = 0.011 + 0.011 * (1.0 - smoothstep(body.knee, crotch, y)) + 0.003 * (1.0 - smoothstep(0.3, body.knee, y))
		return 0.006 + (full - 0.006) * float(smoothstep(reach - 0.005, reach + 0.06, y))
	shell = leg_shell(body, reach - 0.03, ease, stiff=6.0)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3200)
	legs = [Piece(nv, nf, CLOTH, n=n)]
	for s in (1.0, -1.0):
		round_leg = looking_round(body, s)
		legs.append(patch(flat, round_leg(body.knee - 0.015, 86), (0.058, 0.085), 0.016 if pads else 0.006, 0.0055 if pads else 0.003, SECOND,
				puff=0.008 if pads else 0.001, grid=(7, 8)))
		legs.append(side_pockets(body, s, flat, SECOND))
	return shell, flat, legs


def belt(v, f, body):
	ring, lean = leaning_ring(v, f, body.hip + BELT, 0.016, 44)
	return [band(ring, [0, 1, 0], [(-0.018, 0.0), (-0.017, 0.0055), (0.017, 0.0055), (0.018, 0.0)], LEATHER, lean=lean),
			box(ring[0] + [0, 0, 0.0075], np.eye(3), (0.021, 0.016, 0.0035), METAL),
			box(ring[0] + [0, 0, 0.0095], np.eye(3), (0.013, 0.008, 0.003), LEATHER2)]


# --- Rigger -----------------------------------------------------------------

def rigger(body):
	"""Hi-vis work clothes: a zipped jacket, taped, and padded trousers."""
	shell, flat, legs = work_legs(body, WORK_HIGH, True)
	v, f, _ = shell
	legs += belt(v, f, body)
	for y in (body.knee - 0.145, body.knee - 0.2):
		for s in (1.0, -1.0):
			legs.append(tape(flat, (body.leg_x * s, y, body.leg_z), 1, 26))
	# A tool pocket on the outside of the right thigh.
	round_leg = looking_round(body, -1.0)
	legs.append(patch(flat, round_leg(body.knee + 0.16, -4), (0.055, 0.075), 0.008, 0.007, SECOND, puff=0.008, grid=(7, 7)))
	legs, under = finished_legs(body, shell, legs, WORK_HIGH - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 4000)
	top = [Piece(nv, nf, CLOTH, n=n), hem_band(v, f, hem, 0.034, SECOND)] + cuffs(v, f, cuff, 0.034, SECOND)
	top.append(field.over(nv, nf, n, yoke(body), 0.0022, SECOND))
	for y in (hem + 0.09, body.chest - 0.035):
		top.append(tape(flat, (0.0, y, body.arm_z + 0.03), 1, 48))
	for x in (body.shoulder + 0.1, body.elbow + 0.09):
		for s in (1.0, -1.0):
			top.append(tape(flat, (x * s, body.arm_y, body.arm_z), 0, 24))
	ring = neck_of(v, f)
	top += collar(ring)
	top += zip_up(tree_of(*make.joined([(v, f)] + [(p.v, p.f) for p in top if p.kind == TAPE])), hem - 0.004, ring[0][1] - 0.006)
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, field.boots(body, reach=WORK_HIGH, rows=6, strap=False), WORK_HIGH)


# --- Homesteader ------------------------------------------------------------

def homesteader(body):
	"""A work shirt under a bib with crossed straps, and patched trousers."""
	shell, _, legs = work_legs(body, WORK_LOW, False)
	v, f, _ = shell
	legs += belt(v, f, body)
	legs, under = finished_legs(body, shell, legs, WORK_LOW - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, blouse=0.012, sleeve_ease=0.014, stiff=4.0)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 4400)
	top = [Piece(nv, nf, CLOTH, n=n), hem_band(v, f, hem, 0.036, SECOND)] + cuffs(v, f, cuff, 0.04, CLOTH)
	ring = neck_of(v, f)
	top.append(turned_collar(flat, ring))
	wide = 0.5 + 0.5 * body.shoulder / 0.212
	# The shirt's placket, down to the bib, and its buttons.
	bib_top = body.chest + 0.06
	top.append(strip(flat, [front(0.0, y)(0.0, 0.0) for y in np.linspace(bib_top - 0.02, ring[0][1] - 0.004, 9)], 0.0125, 0.002, CLOTH, lift=0.002, stitch=True))
	for y in (bib_top + 0.03, bib_top + 0.085):
		at = landed(flat, front(0.0, y)(0.0, 0.0))
		if at is not None:
			top.append(stud(at + [0, 0, 0.002], [0, 0, 1], 0.005, 0.0016, METAL))
	# The bib, its pocket, the panel behind, and the straps that cross.
	high = (bib_top - hem - 0.012) * 0.5
	mid = hem + 0.012 + high
	top.append(patch(flat, front(0.0, mid), (0.118 * wide, high), 0.01, 0.0065, SECOND, puff=0.001, grid=(10, 12), taut=20,
			outline=lambda px, py: (px * (1.0 - 0.16 * float(smoothstep(-high, high, py))), py)))
	over_bib = tree_of(top[-1].v, top[-1].f)
	top.append(patch(over_bib, front(0.0, body.chest - 0.02), (0.055, 0.05), 0.008, 0.0035, SECOND, puff=0.003, grid=(6, 6)))
	top.append(patch(flat, back(0.0, hem + 0.06), (0.085 * wide, 0.055), 0.01, 0.0045, SECOND, grid=(8, 6), taut=20,
			outline=lambda px, py: (px * (1.0 - 0.4 * float(smoothstep(-0.03, 0.055, py))), py)))
	solid = tree_of(*make.joined([(v, f)] + [(p.v, p.f) for p in top[-3:]]))
	for s in (1.0, -1.0):
		rays = []
		for t in np.linspace(0.0, 1.0, 40):
			turn = np.radians(9 + 235 * t)
			# Out over the shoulder, then in across the back to the other side.
			x = 0.08 * wide + 0.036 * np.sin(np.pi * min(t / 0.8, 1.0)) - 0.12 * wide * float(smoothstep(0.55, 0.95, t))
			rays.append((np.array([x * s, body.chest + 0.02, body.arm_z + 0.01]), np.array([0.0, np.sin(turn), np.cos(turn)])))
		top.append(strip(solid, rays, 0.0165, 0.0032 + (0.0012 if s > 0 else 0.0), SECOND, lift=0.005, stitch=True))
		at = landed(solid, front(0.081 * wide * s, bib_top - 0.016)(0.0, 0.0))
		if at is not None:
			top.append(box(at + [0, 0, 0.0085], np.eye(3), (0.0125, 0.0085, 0.0022), METAL))
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, field.boots(body, reach=WORK_LOW, rows=6, strap=False), WORK_LOW)


def turned_collar(flat, ring, kind=CLOTH, gap=0.0, reach=4.0):
	"""A shirt's collar: up round the neck and folded down over itself, to a
	point each side of the throat, or a jacket's, open `gap` radians each side.
	It goes `reach` radians round from the front."""
	n = len(ring)
	c = ring.mean(0)
	out = ring - c
	out[:, 1] = 0
	out /= np.linalg.norm(out, axis=1, keepdims=True)
	turn = np.arctan2(ring[:, 0] - c[0], ring[:, 2] - c[2])
	# Longer toward the points.
	tip = 1.0 - smoothstep(0.2, 1.1, np.abs(turn) - gap)
	rows = [(-0.003, -0.012, 0.0), (-0.002, 0.012, 0.0), (0.001, 0.024, 0.0), (0.006, 0.026, 0.0), (0.013, 0.014, 0.0), (0.021, -0.004, 0.4), (0.026, -0.014, 1.0)]
	run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.roll(ring, -1, 0) - ring, axis=1))])
	v, uv = [], []
	order = [i for i in range(1, n) if gap <= abs(turn[i]) <= reach]
	order.sort(key=lambda i: turn[i] % (2.0 * np.pi) if reach > np.pi else turn[i])
	for i in order:
		for o, up, far in rows:
			v.append(ring[i] + out[i] * (o + 0.012 * tip[i] * far) + np.array([0.0, up - 0.024 * tip[i] * far - 0.006 * tip[i], 0.0]))
			uv.append((run[i], {1.0: 0.0, 0.4: 0.014}.get(far, make.FAR)))
	m = len(rows)
	v = clear_of(flat, np.array(v), 0.003)
	f = []
	for i in range(len(order) - 1):
		for k in range(m - 1):
			a, b, d, e = i * m + k, i * m + k + 1, (i + 1) * m + k, (i + 1) * m + k + 1
			f += [(a, b, e), (a, e, d)]
	f = np.array(f)
	normal = normals_of(v, f)
	if (normal[4::m] * out[order]).sum() < 0:
		f, normal = f[:, ::-1], -normal
	return Piece(v, f, kind, uv, n=normal, lift=0.004)


# Outfit (`Human.OUTFITS`) -> what makes it.
OUTFITS = {"Casual_Hoodie": hoodie, "Casual_2": street, "Casual": street, "Worker": rigger, "Farmer": homesteader}
