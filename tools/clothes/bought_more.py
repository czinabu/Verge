"""More outfits players buy: Scout, Sellsword and Envoy, cut like the first
three in `bought.py`. Run through `make.py --outfit`."""
import numpy as np

import field
import make
from bought import TALL, limb_strap, sink, wide_of
from field import collar, fitted, leg_shell, looking_round, showing, top_shell, widest_ring
from make import (CLOTH, LEATHER, LEATHER2, METAL, RIB, SECOND, SHIRT, SOLE, TRIM, Piece, band, box, clip, follow, kept, normals_of, patch,
		smoothstep, strip, stud, thinned, tree_of, tube)
from starter import ankles, belt, cuffs, finished_legs, front, hem_band, landed, neck_of, side_pockets, turned_strip

# How high the walking boots reach up the shin, metres.
WALKING = 0.17


# --- Shared pieces ----------------------------------------------------------

def slung(tree, high, low, body, half, thick, kind, count=44):
	"""A strap right round the trunk on a slant, from `high` on one shoulder
	to `low` at the other side of the waist, each (x, y)."""
	high, low = np.array([*high, body.arm_z]), np.array([*low, body.arm_z])
	up = (high - low) / np.linalg.norm(high - low)
	middle = (high + low) * 0.5
	turns = np.linspace(0.0, 2.0 * np.pi, count + 1)
	return strip(tree, [(middle, np.array([0.0, 0.0, 1.0]) * np.cos(t) + up * np.sin(t)) for t in turns], half, thick, kind, lift=0.005, stitch=True)


def arm_strap(tree, body, x, half, thick, kind, count=16):
	"""A strap round an arm, `x` out from the middle."""
	turns = np.linspace(0.0, 2.0 * np.pi, count + 1)
	return strip(tree, [(np.array([x, body.arm_y, body.arm_z]), np.array([0.0, np.sin(t), np.cos(t)])) for t in turns], half, thick, kind, lift=0.003)


def fixed(out, tree, ray, make_piece):
	"""Adds `make_piece(where)` where `ray` meets `tree`, if it does."""
	at = landed(tree, ray)
	if at is not None:
		out.append(make_piece(at))


def armhole(body, wide=0.018):
	"""Above 0 on the trunk's side of the armholes' seams, for `clip` and `over`."""
	return lambda p: body.shoulder + wide - (p[:, 1] - body.arm_y) * 0.22 - np.abs(p[:, 0])


def tucked(v, n, *levels, deep=0.0055):
	"""The cloth drawn in where a band goes round it (where one of `levels`, in
	metres, is above 0), `deep` metres, so no fold comes through the band."""
	far = np.max([smoothstep(0.0, 0.008, level) for level in levels], 0)
	return v - n * (deep * far)[:, None]


# --- Scout ------------------------------------------------------------------

def scout(body):
	"""Hard-wearing field clothes: a shirt with its sleeves rolled over a
	knitted layer, a neckerchief, a satchel strap with its pouch and compass,
	trousers with doubled fronts, and walking boots over thick socks."""
	low = WALKING + 0.016

	def ease(y, crotch):
		full = 0.010 + 0.010 * (1.0 - smoothstep(body.knee, crotch, y)) + 0.004 * (1.0 - smoothstep(0.3, body.knee, y))
		return 0.007 + (full - 0.007) * float(smoothstep(low + 0.03, low + 0.1, y))
	shell = leg_shell(body, low, ease, stiff=5.0)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3000)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body) + ankles(v, f, low, 0.045, RIB, 0.0075)
	for s in (1.0, -1.0):
		round_leg = looking_round(body, s)
		# The front doubled from the thigh to the shin, and a zipped pocket.
		legs.append(patch(flat, round_leg(body.knee + 0.035, 86), (0.058, 0.155), 0.02, 0.003, SECOND, puff=0.001, grid=(7, 13),
				outline=lambda px, py: (px * (1.0 + 0.12 * py / 0.155), py)))
		legs.append(side_pockets(body, s, flat, SECOND))
		at = body.knee + 0.165
		legs.append(patch(flat, round_leg(at, -6), (0.05, 0.066), 0.012, 0.006, CLOTH, puff=0.007, grid=(6, 6)))
		on = tree_of(legs[-1].v, legs[-1].f)
		rays = [round_leg(at + 0.04 + 0.35 * u, -6)(u, 0.0) for u in np.linspace(-0.036, 0.036, 8)]
		legs.append(strip(on, rays, 0.008, 0.0014, SECOND, lift=0.003, stitch=True))
		legs.append(strip(on, rays, 0.0026, 0.003, METAL, lift=0.004))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, low, SHIRT)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.012, blouse=0.015, sleeve_ease=0.016, stiff=4.5)
	v, f, _ = shell
	flat = tree_of(v, f)
	# The sleeves, rolled to under the elbow.
	rolled = body.elbow + 0.075
	nv, nf, n = thinned(v, f, 3700)
	nv, nf, n, _ = clip(nv, nf, n, rolled - np.abs(nv[:, 0]))
	nv = tucked(nv, n, hem + 0.016 - nv[:, 1], np.abs(nv[:, 0]) - rolled + 0.034)
	top = [Piece(nv, nf, CLOTH, n=n), hem_band(v, f, hem, 0.034, SECOND)]
	for s in (1.0, -1.0):
		ring = widest_ring(v, f, (rolled - 0.012) * s, 0.014, 24, [0, 1, 0], axis=0)
		ring[:, 0] = rolled * s
		top.append(band(ring, [s, 0, 0], [(-0.040, -0.002), (-0.038, 0.0055), (-0.018, 0.0075), (0.004, 0.0065), (0.009, 0.003), (0.007, -0.006), (-0.01, -0.012)], CLOTH))
	wide = wide_of(body)
	ring = neck_of(v, f)
	throat = ring[0][1]
	# The buttoned front, and two pockets with pointed flaps.
	top.append(patch(flat, front(0.0, (hem + throat) * 0.5), (0.0165, (throat - hem) * 0.5), 0.002, 0.003, CLOTH, grid=(3, 18), sink=0.002))
	on = tree_of(top[-1].v, top[-1].f)
	for y in np.linspace(hem + 0.04, throat - 0.09, 5):
		fixed(top, on, front(0.0, y)(0.0, 0.0), lambda at: stud(at, [0, 0, 1], 0.0062, 0.0024, METAL))
	for s in (1.0, -1.0):
		x, y = 0.09 * wide * s, body.chest - 0.004
		top.append(patch(flat, front(x, y), (0.041 * wide, 0.05), 0.008, 0.006, CLOTH, puff=0.007, grid=(6, 6)))
		top.append(patch(flat, front(x, y + 0.038), (0.045 * wide, 0.022), 0.004, 0.0125, SECOND, grid=(6, 3), sink=0.0,
				outline=lambda px, py: (px, py - 0.012 * (1.0 - abs(px) / (0.045 * wide)) * float(py < 0.0))))
		fixed(top, tree_of(top[-1].v, top[-1].f), front(x, y + 0.022)(0.0, 0.0), lambda at: stud(at, [0, 0, 1], 0.0058, 0.0026, METAL))
	# The satchel's strap over the left shoulder, its pouch on it at the ribs,
	# and a compass on it at the chest.
	solid = tree_of(*make.joined([(v, f)] + [(p.v, p.f) for p in top[1:]]))
	high, foot = (0.088 * wide, body.neck - 0.02), (-0.135 * wide, hem + 0.07)
	top.append(slung(solid, high, foot, body, 0.0165, 0.0038, LEATHER))
	strap = tree_of(top[-1].v, top[-1].f)
	x, y = -0.082 * wide, hem + 0.095
	top.append(patch(solid, front(x, y), (0.05 * wide, 0.045), 0.009, 0.017, LEATHER, puff=0.004, grid=(6, 5), taut=16))
	top.append(patch(solid, front(x, y + 0.017), (0.053 * wide, 0.031), 0.012, 0.0235, LEATHER2, puff=0.002, grid=(6, 4), taut=16, sink=0.0))
	fixed(top, tree_of(top[-1].v, top[-1].f), front(x, y - 0.004)(0.0, 0.0), lambda at: box(at, np.eye(3), (0.009, 0.0075, 0.0026), METAL))
	t = 0.5
	at = landed(strap, front(foot[0] + (high[0] - foot[0]) * t, foot[1] + (high[1] - foot[1]) * t)(0.0, 0.0))
	if at is not None:
		top.append(stud(at, [0, 0.1, 1], 0.0165, 0.007, METAL, sides=14))
		top.append(stud(at + [0, 0.0007, 0.0072], [0, 0.1, 1], 0.0125, 0.0006, make.RUBBER, sides=12))
		top[-1].stiff = True
	first = len(top)
	top += neckerchief(tree_of(*make.joined([(v, f), (top[-3].v, top[-3].f)] + [(p.v, p.f) for p in top if p.kind == LEATHER])), ring)
	# What it hangs over stays under it.
	over = tree_of(top[first].v, top[first].f)
	for piece in top[1:first]:
		for i, p in enumerate(piece.v):
			if p[2] > body.arm_z and p[1] > body.chest - 0.03:
				at = landed(over, front(p[0], p[1])(0.0, 0.0))
				if at is not None and p[2] > at[2] - 0.004:
					piece.v[i, 2] = at[2] - 0.004
	sink(top, 1)
	# The knitted layer down the forearm, and its cuff.
	top.append(kept(body, "PartBody", lambda m: (np.abs(m[:, 0]) > rolled - 0.03) & (np.abs(m[:, 0]) <= cuff - 0.03), SHIRT))
	arms = body.f[(np.abs(body.v[body.f][:, :, 0]) > body.elbow).all(1)]
	top += cuffs(body.v, arms, cuff + 0.013, 0.055, RIB)
	for piece in top[-2:]:
		piece.sunk = True
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, field.boots(body, reach=WALKING, rows=6, strap=False, blunt=True), WALKING)


def neckerchief(flat, ring):
	"""A kerchief in the trim colour: a soft roll round the neck, a point
	hanging at the front, and the knot behind."""
	n = len(ring)
	c = ring.mean(0)
	out = ring - c
	out[:, 1] = 0
	out /= np.linalg.norm(out, axis=1, keepdims=True)
	turn = np.arctan2(ring[:, 0] - c[0], ring[:, 2] - c[2])
	ahead = 1.0 - smoothstep(0.0, 1.5, np.abs(turn))
	rows = [(-0.008, -0.014), (-0.006, 0.006), (-0.001, 0.021), (0.009, 0.026), (0.019, 0.019), (0.025, 0.006), (0.026, -0.006)]
	hang = [0.18, 0.4, 0.65, 0.88, 1.0]
	m = len(rows) + len(hang) + 1
	v, uv = np.zeros((n, m, 3)), np.zeros((n, m, 2))
	run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(ring, axis=0), axis=1))])
	for i in range(n):
		fall = 0.012 + 0.098 * ahead[i]
		for k, (o, up) in enumerate(rows):
			crease = 0.0028 * np.sin(turn[i] * 6.0 + k * 1.1) * min(k, 4) / 4.0
			v[i, k] = ring[i] + out[i] * (o + crease) + [0.0, up * (1.0 - 0.25 * ahead[i]) - 0.004 * ahead[i], 0.0]
		start = v[i, len(rows) - 1]
		for k, t in enumerate(hang):
			# Drawn in toward the point as it falls, and laid on the shirt.
			p = start + np.array([-start[0] * 0.35 * t * ahead[i], -fall * t, 0.012 * t * ahead[i]])
			at, normal, _, _ = flat.find_nearest(make.Vector(p))
			fold = 0.0022 * np.sin(turn[i] * 7.0 + 0.6)
			laid = np.array(at) + np.array(normal) * (0.007 + fold)
			share = float(smoothstep(0.0, 0.5, t))
			v[i, len(rows) + k] = p * (1.0 - share) + laid * share
			uv[i, len(rows) + k] = run[i], fall * (1.0 - t)
		at, normal, _, _ = flat.find_nearest(make.Vector(v[i, m - 2]))
		v[i, m - 1] = np.array(at) - np.array(normal) * 0.002
		uv[i, :len(rows)] = run[i], make.FAR
	v = v.reshape(-1, 3)
	upper = np.arange(n * m) % m >= 4
	v[upper & (np.arange(n * m) % m < m - 1)] = make.clear_of(flat, v[upper & (np.arange(n * m) % m < m - 1)], 0.004)
	f = []
	for i in range(n):
		for k in range(m - 1):
			a, b = i * m + k, i * m + k + 1
			d, e = (i + 1) % n * m + k, (i + 1) % n * m + k + 1
			f += [(a, b, e), (a, e, d)]
	f = np.array(f)
	normal = normals_of(v, f)
	if (normal[4::m] * out).sum() < 0:
		f, normal = f[:, ::-1], -normal
	pieces = [Piece(v, f, TRIM, uv.reshape(-1, 2), n=normal, lift=0.005)]
	# The knot at the nape and its two ends.
	nape = v[int(np.argmin(ring[:, 2])) * m + 5]
	pieces.append(stud(nape + [0, -0.004, 0.004], [0, 0, -1], 0.014, 0.016, TRIM, sides=8))
	pieces[-1].stiff = True
	for s in (1.0, -1.0):
		pieces.append(patch(flat, lambda u, h, s=s: (np.array([nape[0] + (0.016 - h * 0.35) * s + u, nape[1] - 0.045 + h, 0.0]), np.array([0.0, 0.0, -1.0])), (0.011, 0.04), 0.003, 0.005, TRIM,
				puff=0.002, grid=(3, 5)))
	return pieces


# --- Sellsword --------------------------------------------------------------

def sellsword(body):
	"""Old-world leathers: a laced jerkin over a quilted coat, plates of
	leather down one shoulder, bracers, wrapped shins and strapped boots."""
	def ease(y, crotch):
		full = 0.009 + 0.011 * (1.0 - smoothstep(body.knee, crotch, y)) * float(smoothstep(body.knee - 0.02, body.knee + 0.05, y))
		return 0.006 + (full - 0.006) * float(smoothstep(TALL + 0.09, TALL + 0.16, y))
	v, f, w = leg_shell(body, TALL - 0.03, ease, stiff=5.0, gather=0.03)
	# The seat drawn smooth, where the cloth bunches between the legs.
	seat = (1.0 - smoothstep(0.045, 0.085, np.abs(v[:, 0]))) * smoothstep(body.hip - 0.24, body.hip - 0.18, v[:, 1]) * (1.0 - smoothstep(body.hip - 0.05, body.hip, v[:, 1]))
	v = make.smooth_values(v, f, 30, hold=1.0 - seat)
	shell = v, f, w
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 2400)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body)
	for s in (1.0, -1.0):
		# Cloth wound up the shin to the knee, each turn over the last.
		for k, y in enumerate(np.arange(TALL + 0.022, body.knee - 0.035, 0.029)):
			legs.append(wound(flat, body, s, y, 0.0185, 0.0034 + 0.0006 * (k % 2)))
		legs.append(limb_strap(flat, body, s, body.knee - 0.036, 0.0085, 0.0062, LEATHER))
	# A purse on the belt, and a strap round the other thigh.
	round_leg = looking_round(body, -1.0)
	legs.append(patch(flat, round_leg(body.hip - 0.02, 48), (0.036, 0.046), 0.016, 0.017, LEATHER, puff=0.008, grid=(5, 5), taut=14))
	legs.append(patch(flat, round_leg(body.hip + 0.004, 48), (0.039, 0.026), 0.012, 0.026, LEATHER2, puff=0.002, grid=(5, 3), taut=14, sink=0.0))
	fixed(legs, tree_of(legs[-1].v, legs[-1].f), round_leg(body.hip - 0.013, 48)(0.0, 0.0),
			lambda at: stud(at, round_leg(0.0, 48)(0.0, 0.0)[1], 0.0065, 0.003, METAL))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, TALL - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.011, blouse=0.008, sleeve_ease=0.013, stiff=7.0)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 2600)
	wide = wide_of(body)
	ring = neck_of(v, f)
	throat = ring[0][1]
	nv = tucked(tucked(nv, n, hem + 0.012 - nv[:, 1], deep=0.012), n, np.abs(nv[:, 0]) - cuff + 0.014)

	def gap(y):
		return (0.017 + 0.030 * smoothstep(body.chest - 0.02, throat, y)) * wide

	def jerkin(p):
		# Open down the front, cut away under the arms and round the neck.
		opened = np.where(p[:, 2] > body.arm_z, np.abs(p[:, 0]) - gap(p[:, 1]), 1.0)
		neck = np.hypot(p[:, 0], p[:, 2] - neck_z) - neck_r - 0.010
		return np.min([armhole(body, -0.012)(p), opened, np.where(p[:, 1] > body.chest, neck, 1.0)], 0)
	# The coat, but for what the jerkin hides.
	cv, cf, cn, _ = clip(nv, nf, n, 0.014 - jerkin(nv))
	top = [Piece(cv, cf, CLOTH, n=cn), field.over(nv, nf, n, jerkin, 0.0055, LEATHER)]
	leather = tree_of(*make.joined([(v, f), (top[-1].v, top[-1].f)]))
	top.append(hem_band(v, f, hem, 0.03, LEATHER2))
	top += cuffs(v, f, cuff, 0.018, SECOND)
	top += collar(ring, kind=CLOTH)
	# Laced across in the trim colour.
	heights = np.linspace(hem + 0.055, throat - 0.05, 7)
	eyes = []
	for y in heights:
		pair = []
		for s in (1.0, -1.0):
			at = landed(leather, front((float(gap(y)) + 0.009) * s, y)(0.0, 0.0))
			pair.append(at)
			top.append(stud(at, [0, 0, 1], 0.0045, 0.0016, METAL, sides=6))
		eyes.append(pair)
	for k in range(len(eyes)):
		for side in (0, 1) if k else (0,):
			a, b = eyes[k][side], eyes[max(k - 1, 0)][1 - side]
			line = [a * (1 - q) + b * q + [0, 0, 0.003 + (0.003 + 0.002 * side) * np.sin(q * np.pi)] for q in np.linspace(0, 1, 5)]
			top.append(tube(line, 0.0026, TRIM, sides=3))
	# The sword's belt over the left shoulder, with its buckle.
	high, foot = (0.10 * wide, body.neck - 0.03), (-0.13 * wide, hem + 0.055)
	solid = tree_of(*make.joined([(v, f)] + [(p.v, p.f) for p in top[1:3]]))
	top.append(slung(solid, high, foot, body, 0.019, 0.0062, LEATHER2, 38))
	x, y = foot[0] * 0.72 + high[0] * 0.28, foot[1] * 0.72 + high[1] * 0.28
	lean = np.array([high[0] - foot[0], high[1] - foot[1], 0.0])
	lean /= np.linalg.norm(lean)
	turned = [np.cross(lean, [0, 0, 1]), lean, np.array([0.0, 0.0, 1.0])]
	fixed(top, tree_of(top[-1].v, top[-1].f), front(x, y)(0.0, 0.0), lambda at: box(at + [0, 0, 0.002], turned, (0.024, 0.017, 0.0034), METAL))
	fixed(top, tree_of(top[-1].v, top[-1].f), front(x, y)(0.0, 0.0), lambda at: box(at + [0, 0, 0.0065], turned, (0.0155, 0.0095, 0.0022), LEATHER2))
	top += shoulder_plates(body, flat)
	# Bracers, a strap at each end.
	first, last = body.elbow + 0.055, cuff - 0.022
	for s in (1.0, -1.0):
		top.append(field.over(nv, nf, n, lambda p, s=s: np.minimum(p[:, 0] * s - first, last - p[:, 0] * s), 0.0048, LEATHER))
		on = tree_of(top[-1].v, top[-1].f)
		for x in (first + 0.024, last - 0.024):
			top.append(arm_strap(on, body, x * s, 0.0075, 0.0028, LEATHER2))
			way = np.array([0.0, 0.5, 0.86])
			fixed(top, tree_of(top[-1].v, top[-1].f), (np.array([x * s, body.arm_y, body.arm_z]), way),
					lambda at: box(at, [np.array([1.0, 0.0, 0.0]), np.cross(way, [1.0, 0.0, 0.0]), way], (0.0105, 0.008, 0.002), METAL))
	sink(top, 2)
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, strapped_boots(body), TALL)


def wound(flat, body, s, y, half, thick):
	"""One slanting turn of a leg wrap."""
	turns = np.linspace(0.0, 2.0 * np.pi, 18)
	rays = [(np.array([body.leg_x * s, y + 0.007 * np.sin(t) * s, body.leg_z]), np.array([np.sin(t), 0.0, np.cos(t)])) for t in turns]
	return strip(flat, rays, half, thick, SECOND, lift=0.003)


def shoulder_plates(body, flat):
	"""Four lames of leather over the left shoulder, the upper over the lower,
	riveted along their edges."""
	out = []
	for k, (at, thick, round_) in enumerate(((0.125, 0.008, 0.115), (0.082, 0.012, 0.125), (0.038, 0.016, 0.13), (-0.012, 0.020, 0.115))):
		def ray(u, h, at=at):
			turn = h / 0.075
			return np.array([body.shoulder + at + u, body.arm_y - 0.01, body.arm_z]), np.array([0.0, np.cos(turn), np.sin(turn)])
		out.append(patch(flat, ray, (0.033, round_), 0.022, thick, LEATHER if k % 2 else LEATHER2, puff=0.004, grid=(4, 9), taut=16, turn_in=0.004,
				outline=lambda px, py: (px * (1.0 - 0.3 * (py / 0.13) ** 2), py)))
		on = tree_of(out[-1].v, out[-1].f)
		for h in (-0.085, 0.085):
			origin, way = ray(0.014, h)
			fixed(out, on, (origin, way), lambda p: stud(p, way, 0.0055, 0.003, METAL, sides=6))
	return out


def strapped_boots(body):
	"""Tall boots held by three straps, each with its buckle."""
	pieces = field.boots(body, reach=TALL, rows=0, strap=False, blunt=True)
	first = len(pieces)
	for s in (1.0, -1.0):
		shaft = next(p for p in pieces if p.kind == LEATHER and p.v[:, 0].mean() * s > 0)
		tree = tree_of(shaft.v, shaft.f)
		leg = body.cloud[(body.cloud[:, 0] * s > 0) & (body.cloud[:, 1] < 0.5)]
		for y in (0.15, 0.2, 0.25):
			cx, cz = field.leg_middle(leg, y)
			turns = np.linspace(0.0, 2.0 * np.pi, 23)
			pieces.append(strip(tree, [(np.array([cx, y, cz]), np.array([np.sin(t), 0.0, np.cos(t)])) for t in turns], 0.0095, 0.0042, LEATHER2, lift=0.003, stitch=True))
			way = np.array([0.8 * s, 0.0, 0.6])
			fixed(pieces, tree_of(pieces[-1].v, pieces[-1].f), (np.array([cx, y, cz]), way),
					lambda at: box(at, [np.cross([0, 1, 0], way), [0, 1, 0], way], (0.0095, 0.0125, 0.0025), METAL))
	follow(pieces[first:], (body.v, body.f, body.w))
	return pieces


# --- Envoy ------------------------------------------------------------------

def envoy(body):
	"""Formal wear: a high-collared tunic closed to one side and piped in the
	trim colour, shoulder boards with a cord looped to the front, a star of
	office, striped breeches and tall smooth boots."""
	def ease(y, crotch):
		full = 0.008 + 0.009 * (1.0 - smoothstep(body.knee, crotch, y))
		return 0.005 + (full - 0.005) * float(smoothstep(TALL - 0.005, TALL + 0.08, y))
	shell = leg_shell(body, TALL - 0.03, ease, stiff=9.0, gather=0.015)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3000)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body)
	for s in (1.0, -1.0):
		round_leg = looking_round(body, s)
		legs.append(turned_strip(body, s, flat, TALL + 0.004, body.hip + 0.02, 0.0, 0.0085, TRIM))
		rays = [round_leg(y, 90)(0.0, 0.0) for y in np.linspace(body.hip - 0.07, TALL + 0.004, 18)]
		legs.append(strip(flat, rays, 0.0042, 0.0012, CLOTH, lift=0.001, sink=0.0004))
		legs.append(side_pockets(body, s, flat, SECOND))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, TALL - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.009, blouse=0.0, sleeve_ease=0.007, stiff=10.0)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3400)
	wide = wide_of(body)
	ring = neck_of(v, f)
	throat = ring[0][1]
	side = 0.066 * wide

	nv = tucked(nv, n, hem + 0.012 - nv[:, 1], np.abs(nv[:, 0]) - cuff + 0.058,
			np.where(nv[:, 1] > body.chest + 0.05, neck_r + 0.010 - np.hypot(nv[:, 0], nv[:, 2] - neck_z), -1.0))

	def closing(y):
		"""How far the front panel reaches each side: nothing at the throat."""
		return side * (1.0 - smoothstep(body.chest + 0.03, throat + 0.004, y))
	top = [Piece(nv, nf, CLOTH, n=n)]
	top.append(field.over(nv, nf, n, lambda p: np.minimum(p[:, 2] - body.arm_z, closing(p[:, 1]) + 0.004 - np.abs(p[:, 0])), 0.0032, CLOTH))
	solid = tree_of(*make.joined([(v, f), (top[-1].v, top[-1].f)]))
	top.append(hem_band(v, f, hem, 0.03, SECOND))
	heights = np.linspace(hem + 0.028, throat - 0.004, 26)
	top.append(strip(solid, [front(float(closing(y)) - 0.0015, y)(0.0, 0.0) for y in heights], 0.0036, 0.0034, TRIM, lift=0.004))
	buttons = []
	for y in np.linspace(hem + 0.045, body.chest + 0.02, 6):
		at = landed(solid, front(float(closing(y)) - 0.018, y)(0.0, 0.0))
		buttons.append(at)
		top.append(stud(at, [0, 0, 1], 0.0074, 0.0036, TRIM, sides=10))
		top[-1].stiff = True
		fixed(top, solid, front(0.018 - float(closing(y)), y)(0.0, 0.0), lambda at: stud(at, [0, 0, 1], 0.0074, 0.0036, TRIM, sides=10))
		top[-1].stiff = True
	# The collar, and its piping.
	top += collar(ring, shut=True, kind=SECOND)
	# The cuffs, deep and piped.
	top += cuffs(v, f, cuff, 0.062, SECOND)
	for s in (1.0, -1.0):
		top.append(arm_strap(flat, body, (cuff - 0.066) * s, 0.0034, 0.0058, TRIM, 24))
	# Shoulder boards, edged in the trim colour, a button by the collar.
	for s in (1.0, -1.0):
		def board(u, h, s=s):
			return np.array([(body.shoulder - 0.042 + u) * s, body.arm_y, body.arm_z + h]), np.array([0.0, 1.0, 0.0])
		top.append(patch(flat, board, (0.062 * wide, 0.036), 0.012, 0.0075, TRIM, grid=(6, 4), taut=16))
		top.append(patch(flat, board, (0.056 * wide, 0.030), 0.010, 0.0115, SECOND, grid=(6, 4), taut=16, sink=0.0))
		fixed(top, tree_of(top[-1].v, top[-1].f), board(-0.038 * wide, 0.0), lambda at: stud(at, [0, 1, 0], 0.0062, 0.003, METAL))
	# Two cords from under the left board to the closing, hanging in loops.
	eye = np.array([0.0, body.chest + 0.03, body.arm_z])
	for button, sag in ((buttons[-1], 13.0), (buttons[-2], 20.0)):
		last = np.degrees(np.arctan2(button[1] - eye[1], button[2] - eye[2]))
		line = []
		for q in np.linspace(0.0, 1.0, 22):
			turn = np.radians(64.0 * (1.0 - q) + last * q - sag * np.sin(np.pi * q))
			x = (body.shoulder - 0.03) * (1.0 - q) + (button[0] + 0.007) * q
			at = landed(solid, (np.array([x, eye[1], eye[2]]), np.array([0.0, np.sin(turn), np.cos(turn)])))
			if at is not None:
				line.append(at + np.array([0.0, np.sin(turn), np.cos(turn)]) * 0.0045)
		top.append(tube(line, 0.0037, TRIM, sides=5))
	# The star of office on the other side, on its ribbon.
	x, y = -0.108 * wide, body.chest + 0.045
	top.append(patch(flat, front(x, y + 0.02), (0.0105, 0.02), 0.001, 0.0026, SECOND, grid=(3, 3)))
	at = landed(flat, front(x, y - 0.010)(0.0, 0.0))
	if at is not None:
		way = np.array([-0.25, 0.0, 0.97])
		across = np.cross([0.0, 1.0, 0.0], way)
		for turn in (0.0, np.pi / 4):
			c, s = np.cos(turn), np.sin(turn)
			top.append(box(at + way * (0.003 + 0.0008 * (turn > 0)), [across * c + np.array([0, s, 0]), -across * s + np.array([0, c, 0]), way], (0.0125, 0.0125, 0.0022), TRIM))
			top[-1].stiff = True
		top.append(stud(at + way * 0.005, way, 0.0068, 0.003, METAL, sides=10))
	sink(top, 1)
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, field.boots(body, reach=TALL, rows=0, strap=False, tread=False, under=make.RUBBER, blunt=True), TALL)


# Outfit (`Human.OUTFITS`) -> what makes it.
OUTFITS = {"Adventurer": scout, "Medieval": sellsword, "Formal": envoy}
