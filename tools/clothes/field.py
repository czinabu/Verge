"""The field kit (jacket, cargo trousers, combat boots) for one body, as
lists of `make.Piece`, and the shells, boots and fits every outfit is cut
from (`starter.py`). Run through `make.py`."""
import numpy as np

import make
from make import bpy
from make import (CLOTH, LACE, LEATHER, LEATHER2, METAL, PACK, RUBBER, SECOND, SHIRT, TRIM, Piece, band, box, clip, cut,
		edge_loop, even_ring, follow, hang, kept, largest_island, loft, mesh_arrays, normals_of, patch, smooth_values, smoothstep,
		stud, thinned, tree_of, tube, union)

# How high the boots reach up the shin, metres (`Human.BOOTS` "Field").
BOOT_TOP = 0.285
# Above the hip joint: the jacket's lower edge, at the waist, and the middle
# of the trousers' belt, which shows under it.
HEM = 0.078
BELT = 0.052
VOXEL = 0.0105


def make_all(body):
	"""Every part, for `make.write`."""
	legs, under = trousers(body)
	top = jacket(body, under)
	return fitted(body, top, legs, boots(body), BOOT_TOP)


def fitted(body, top, legs, feet, boot_top):
	"""The three parts with their light worked out and their closer fits
	(`Clothes.FITS`). `boot_top`: how high the outfit's boots reach."""
	make.shade(body, legs + top + feet)

	def snug(points):
		# Under an armor frame everything lies as close as the drawn suit, so
		# the plates fit: the body under it is not drawn, so the cloth may lie
		# a hair inside it, further where a holster's strap goes between the legs.
		between = (1.0 - smoothstep(0.035, 0.06, np.abs(points[:, 0]))) * (1.0 - smoothstep(body.hip - 0.06, body.hip, points[:, 1]))
		# And a trouser leg stays inside its boot.
		tucked = 1.0 - smoothstep(boot_top - 0.012, boot_top + 0.004, points[:, 1])
		return -0.0015 - 0.005 * np.maximum(between, tucked)

	def snug_legs(points):
		# And what the jacket covers stays under it.
		return snug(points) - 0.005 * smoothstep(body.hip + HEM, body.hip + HEM + 0.015, points[:, 1])

	def strapped(points):
		# Under a pack or a rig the back and shoulders lie flat, no more.
		back = 1.0 - smoothstep(body.arm_z + 0.02, body.arm_z + 0.08, points[:, 2])
		wide = 1.0 - smoothstep(body.shoulder - 0.03, body.shoulder + 0.01, np.abs(points[:, 0]))
		# Not down where the trousers' waist is under it.
		top_ = body.hip + HEM + 0.055
		above = smoothstep(top_ + 0.005, top_ + 0.08, points[:, 1])
		return 0.003 + 0.1 * (1.0 - back * wide * above)

	def boot(points):
		# The sole and foot stay as they are; the shaft goes under the shin plate.
		return -0.002 + 0.1 * (1.0 - smoothstep(0.095, 0.115, points[:, 1]))
	return {
		"PartBody": (body, top, {"framed": snug, "strapped": strapped}),
		"PartLegs": (body, legs, {"framed": snug_legs}),
		"PartFeet": (body, feet, {"framed": boot}),
	}


# --- Trousers ---------------------------------------------------------------

def leg_shell(body, low, ease, stiff=5.0, gather=0.05):
	"""Trousers hung on the body, from over the waist down to `low`: vertices,
	faces, weights. `ease(y, crotch)` is how far they stand off the leg, and
	`gather` how much longer than it they are cut below the knee."""
	arm = body.group(["UpperArm", "LowerArm", "Wrist"])
	middle = body.v[np.abs(body.v[:, 0]) < 0.012]
	crotch = middle[(middle[:, 1] > 0.5)][:, 1].min()
	top = body.hip + HEM + 0.055
	solids = []
	inflate = body.v + body.n * 0.0085
	inflate[arm[:len(inflate)] > 0.01] = [0, body.chest, 0]
	solids.append((inflate, body.f))
	for s in (1.0, -1.0):
		own = body.cloud[(body.cloud[:, 0] * s > 0.0) & (body.cloud[:, 1] < body.hip) & (arm < 0.2)]
		v, f, = loft(own, 1, np.arange(low - 0.03, crotch + 0.05, 0.02), lambda y: ease(y, crotch))
		inner = v[:, 1] < crotch - 0.01
		v[inner, 0] = s * np.maximum(v[inner, 0] * s, 0.0085)
		solids.append((v, f))
	ob = union(solids, VOXEL, 5)
	cut(ob, (0, top, 0), (0, 1, 0))
	cut(ob, (0, low, 0), (0, -1, 0))
	largest_island(ob)
	v, f = mesh_arrays(ob.data)
	w = smooth_values(body.weights_at(v), f, 10)
	y = v[:, 1]
	pins = np.maximum(smoothstep(body.hip + BELT - 0.03, body.hip + BELT, y), 1.0 - smoothstep(low + 0.02, low + 0.035, y))
	grow = 0.024 + gather * (1.0 - smoothstep(body.knee + 0.05, body.knee + 0.2, y))
	v = hang(body, v, f, w, pins, grow, stiff=stiff)
	return smooth_values(v, f, 2), f, w


def looking_round(body, s):
	"""`round_leg(y, face)`: a `patch` ray looking out from the middle of the
	leg, `face` degrees round from the outer side toward the front."""
	cx, cz = body.leg_x * s, body.leg_z

	def round_leg(y0, face):
		def ray(u, h):
			turn = np.radians(face) + u / 0.1
			return np.array([cx, y0 + h, cz]), np.array([np.cos(turn) * s, 0.0, np.sin(turn)])
		return ray
	return round_leg


def hung_over(body, shell, pieces):
	"""What a top hangs over: the trousers and what is sewn round their waist."""
	v, f, w = shell
	over_ = [p for p in pieces[1:] if p.v[:, 1].min() > body.hip - 0.005]
	uv, uf = make.joined([(v, f)] + [(p.v, p.f) for p in over_])
	return uv, uf, np.vstack([w] + [p.w for p in over_])


def trousers(body):
	def ease(y, crotch):
		# Fuller down the leg, gathered in where the boot starts.
		full = 0.010 + 0.011 * (1.0 - smoothstep(body.knee, crotch, y)) + 0.003 * (1.0 - smoothstep(0.36, body.knee, y))
		return 0.006 + (full - 0.006) * float(smoothstep(BOOT_TOP - 0.005, BOOT_TOP + 0.06, y))
	v, f, w = leg_shell(body, BOOT_TOP - 0.03, ease)
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3400)
	pieces = [Piece(nv, nf, CLOTH, n=n)]
	for s in (1.0, -1.0):
		round_leg = looking_round(body, s)
		# A big pocket on the outside of the thigh, its flap and its snaps.
		at = body.knee + 0.17
		pieces.append(patch(flat, round_leg(at, -4), (0.068, 0.088), 0.012, 0.008, CLOTH, puff=0.013, grid=(8, 8)))
		pieces.append(patch(flat, round_leg(at + 0.073, -4), (0.073, 0.027), 0.008, 0.0205, SECOND, puff=0.002, grid=(8, 3), sink=0.0))
		for u in (-0.045, 0.045):
			o, way = round_leg(at + 0.061, -4)(u, 0.0)
			hit = tree_of(pieces[-1].v, pieces[-1].f).ray_cast(make.Vector(o), make.Vector(way))[0]
			if hit is not None:
				pieces.append(stud(np.array(hit), way, 0.0065, 0.003, METAL))
		# A knee panel, stitched all round.
		pieces.append(patch(flat, round_leg(body.knee - 0.02, 86), (0.062, 0.095), 0.022, 0.0035, SECOND, puff=0.003, grid=(7, 9)))
	# A belt, its loops and its buckle.
	ring, lean = leaning_ring(v, f, body.hip + BELT, 0.016, 44)
	pieces.append(band(ring, [0, 1, 0], [(-0.019, 0.0), (-0.018, 0.0055), (0.018, 0.0055), (0.019, 0.0)], LEATHER, lean=lean))
	front = ring[0]
	pieces.append(box(front + [0, 0, 0.0075], np.eye(3), (0.024, 0.017, 0.0035), METAL))
	pieces.append(box(front + [0, 0, 0.0095], np.eye(3), (0.015, 0.009, 0.003), LEATHER2))
	for i in (5, 13, 22, 31, 39):
		out = ring[i] - ring.mean(0)
		out[1] = 0
		out /= np.linalg.norm(out)
		pieces.append(box(ring[i] + out * 0.0065, upright(out, lean[i]), (0.006, 0.026, 0.0025), SECOND))
	# The shin inside the boot, for a boot that is only painted on.
	pieces.append(kept(body, "PartLegs", lambda m: m[:, 1] < BOOT_TOP + 0.012, LEATHER))
	follow(pieces, (v, f, w))
	return pieces, hung_over(body, (v, f, w), pieces)


def widest_ring(v, f, at, reach, count, start, axis=1):
	"""A ring round the mesh at the level `at` along `axis`, clear of it `reach`
	either way."""
	across = [i for i in range(3) if i != axis]
	rings = [even_ring(slice_ring(v, f, at + d, axis), axis, count, start, 1) for d in np.linspace(-reach, reach, 5)]
	c = np.mean([r.mean(0) for r in rings], 0)
	scale = np.max([np.linalg.norm((r - c)[:, across], axis=1) for r in rings], 0)
	out = rings[2].copy()
	scale /= np.linalg.norm((out - c)[:, across], axis=1)
	out[:, across] = c[across] + (out - c)[:, across] * scale[:, None]
	return out


def leaning_ring(v, f, at, reach, count):
	"""A level ring clear of the mesh `reach` either way, and how it leans: how
	far each point moves out per metre up."""
	low, high = (widest_ring(v, f, at + d, 0.003, count, [0, 0, 1]) for d in (-reach, reach))
	low[:, 1], high[:, 1] = at, at
	return (low + high) * 0.5, (high - low) / (2 * reach)


def upright(out, lean):
	"""Axes for a piece standing on a leaning band: across, up and out."""
	up = np.array([0.0, 1.0, 0.0]) + lean
	up /= np.linalg.norm(up)
	out = out - up * (out @ up)
	out /= np.linalg.norm(out)
	return [np.cross(up, out), up, out]


def slice_ring(v, f, y, axis=1, choose=None):
	"""Where the mesh crosses a level, as points."""
	out = []
	for a, b in ((0, 1), (1, 2), (2, 0)):
		p, q = v[f[:, a]], v[f[:, b]]
		over = (p[:, axis] - y) * (q[:, axis] - y) < 0
		p, q = p[over], q[over]
		t = (y - p[:, axis]) / (q[:, axis] - p[:, axis])
		out.append(p + (q - p) * t[:, None])
	out = np.vstack(out)
	return out if choose is None else out[choose(out)]


# --- Jacket -----------------------------------------------------------------

def top_shell(body, under, trunk_ease=0.013, blouse=0.016, sleeve_ease=0.012, stiff=6.0, wide_neck=0.0):
	"""A top hung on the body over `under` (`hung_over`), its hem at the waist
	and its sleeves to the wrist: (vertices, faces, weights), the hem's height,
	the cuffs' reach, and the neck opening's middle and radius."""
	arm = body.group(["UpperArm", "LowerArm", "Wrist"])
	hem = body.hip + HEM
	cuff = body.wrist - 0.03
	trunk = body.cloud[(arm < 0.3) & (np.abs(body.cloud[:, 0]) < body.shoulder + 0.02)]
	solids = [loft(trunk, 1, np.arange(hem - 0.04, body.chest + 0.03, 0.02),
			lambda y: trunk_ease + 0.015 * (1.0 - smoothstep(body.hip, body.chest, y)) * smoothstep(hem + 0.035, hem + 0.07, y)
			# Bloused over the hem, so it hangs from the back, not into the waist.
			+ blouse * np.exp(-((y - hem - 0.08) / 0.04) ** 2))]
	solids.append((body.v + body.n * 0.0115, body.f))
	# Clear of what is worn under it.
	solids.append((under[0] + normals_of(under[0], under[1]) * 0.0085, under[1]))
	for s in (1.0, -1.0):
		own = body.cloud[(arm > 0.6) & (body.cloud[:, 0] * s > 0)]
		solids.append(loft(own, 0, np.arange(body.shoulder + 0.01, body.wrist + 0.03, 0.02) * s,
				lambda x: 0.009 + sleeve_ease * smoothstep(body.shoulder, body.elbow, abs(x)) * (1.0 - smoothstep(body.elbow + 0.1, cuff - 0.01, abs(x)))))
	ob = union(solids, VOXEL, 6)
	cut(ob, (0, hem, 0), (0, -1, 0))
	cut(ob, (cuff, 0, 0), (1, 0, 0))
	cut(ob, (-cuff, 0, 0), (-1, 0, 0))
	# Open round the neck: a ring a little wider than it.
	near = body.cloud[(np.abs(body.cloud[:, 1] - body.neck - 0.055) < 0.012) & (np.abs(body.cloud[:, 0]) < 0.1)]
	neck_z = (near[:, 2].min() + near[:, 2].max()) * 0.5
	neck_r = np.abs(near[:, 0]).max() + 0.009 + wide_neck
	v, f = mesh_arrays(ob.data)
	v, f, _, _ = clip(v, f, normals_of(v, f), np.maximum(np.hypot(v[:, 0], v[:, 2] - neck_z) - neck_r, body.neck - 0.08 - v[:, 1]).clip(max=body.neck + 0.06 - v[:, 1]))
	bpy.data.objects.remove(ob)
	ob = make.new_object("jacket", v, f)
	largest_island(ob)
	v, f = mesh_arrays(ob.data)
	w = smooth_values(body.weights_at(v), f, 12)
	x, y = np.abs(v[:, 0]), v[:, 1]
	from_neck = np.hypot(v[:, 0], v[:, 2] - neck_z)
	pins = np.maximum(smoothstep(cuff - 0.035, cuff - 0.015, x), (1.0 - smoothstep(neck_r + 0.012, neck_r + 0.04, from_neck)) * (y > body.neck - 0.08))
	pins = np.maximum(pins, 1.0 - smoothstep(hem + 0.032, hem + 0.05, y))
	sleeve = smoothstep(body.shoulder - 0.02, body.shoulder + 0.05, x)
	grow = 0.024 + 0.045 * sleeve
	v = hang(body, v, f, w, pins, grow, under=under, stiff=stiff, clear=0.004)
	v = smooth_values(v, f, 2)
	return (v, f, w), hem, cuff, neck_z, neck_r


def jacket(body, under):
	(v, f, w), hem, cuff, neck_z, neck_r = top_shell(body, under)
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 4400)
	pieces = [Piece(nv, nf, CLOTH, n=n)]
	# The hem, cuffs and collar.
	hem_ring, lean = leaning_ring(v, f, hem + 0.02, 0.013, 52)
	hem_ring += (np.array([0, 1, 0]) + lean) * -0.016
	pieces.append(band(hem_ring, [0, -1, 0], [(-0.034, -0.003), (-0.032, 0.0045), (0.0, 0.0055), (0.006, 0.0035), (0.006, -0.002),
			(-0.03, -0.004)], SECOND, lean=-lean))
	for s in (1.0, -1.0):
		ring = widest_ring(v, f, (cuff - 0.018) * s, 0.014, 24, [0, 1, 0], axis=0)
		ring[:, 0] = cuff * s
		pieces.append(band(ring, [s, 0, 0], [(-0.032, -0.003), (-0.03, 0.004), (0.004, 0.004), (0.009, 0.002), (0.008, -0.003),
				(-0.02, -0.006)], SECOND))
		# The cuff's tab, in the trim colour.
		out = ring[12] - ring.mean(0)
		out[0] = 0
		out /= np.linalg.norm(out)
		pieces.append(box(ring[12] + out * 0.0055 + [-0.013 * s, 0, 0], [np.cross([s, 0, 0], out), [s, 0, 0], out], (0.017, 0.0085, 0.0022), TRIM))
	neck_ring = even_ring(v[edge_loop(v, f, lambda p: -p[1] * 2 + np.hypot(p[0], p[2]))], 1, 40, [0, 0, 1])
	pieces += collar(neck_ring)
	# The storm flap over the zip, off to one side, and its snaps.
	high = neck_ring[0][1] - 0.004
	mid = (hem + high) * 0.5

	def front(x0, y0):
		return lambda u, h: (np.array([x0 + u, y0 + h, -0.03]), np.array([0.0, 0.0, 1.0]))
	pieces.append(patch(flat, front(0.012, mid), (0.03, (high - hem) * 0.5 + 0.004), 0.004, 0.0065, CLOTH, grid=(4, 22), sink=0.003))
	flap = tree_of(pieces[-1].v, pieces[-1].f)
	for k in range(5):
		hit = flap.ray_cast(make.Vector((0.03, hem + 0.035 + (high - hem - 0.07) * k / 4, 0)), make.Vector((0, 0, 1)))[0]
		if hit is not None:
			pieces.append(stud(np.array(hit), [0, 0.0, 1], 0.0062, 0.0028, METAL))
	# Chest pockets with flaps, a zip pull in the trim colour on one; hand
	# pockets slanted at the waist; a yoke across the back.
	wide = 0.5 + 0.5 * body.shoulder / 0.212
	for s in (1.0, -1.0):
		cx = 0.092 * wide * s + (0.006 if s > 0 else 0.0)
		cy = body.chest + 0.005
		pieces.append(patch(flat, front(cx, cy), (0.043 * wide, 0.052), 0.009, 0.0055, CLOTH, puff=0.006, grid=(6, 7)))
		pieces.append(patch(flat, front(cx, cy + 0.043), (0.047 * wide, 0.019), 0.006, 0.0115, SECOND, grid=(6, 3), sink=0.0))
		hit = tree_of(pieces[-1].v, pieces[-1].f).ray_cast(make.Vector((cx, cy + 0.033, 0)), make.Vector((0, 0, 1)))[0]
		if hit is not None:
			pieces.append(stud(np.array(hit), [0, 0, 1], 0.0062, 0.0028, METAL))

		def slanted(px, py, s=s):
			return px + py * 0.38 * s, py
		pieces.append(patch(flat, front(0.108 * wide * s, body.hip + HEM + 0.098), (0.011, 0.046), 0.004, 0.0045, SECOND, grid=(3, 7), outline=slanted))
		# Elbows, reinforced: from the arm's middle, out behind it.
		def elbow(u, h, s=s):
			turn_ = np.radians(195) + h / 0.055
			return np.array([(body.elbow + 0.012 + u) * s, body.arm_y, body.arm_z]), np.array([0.0, np.cos(turn_ + np.pi / 2), np.sin(turn_ + np.pi / 2)])
		pieces.append(patch(flat, elbow, (0.075, 0.046), 0.02, 0.0035, SECOND, puff=0.002, grid=(8, 6)))
	# A small pocket on the left sleeve, with a pull in the trim colour.
	def sleeve_ray(u, h):
		turn_ = h / 0.07
		return np.array([body.shoulder + 0.125 + u, body.arm_y, body.arm_z]), np.array([0.0, np.cos(turn_), np.sin(turn_)])
	pieces.append(patch(flat, sleeve_ray, (0.045, 0.038), 0.007, 0.005, CLOTH, puff=0.004, grid=(6, 5)))
	pieces.append(patch(flat, lambda u, h: sleeve_ray(u - 0.036, h), (0.004, 0.032), 0.002, 0.0085, TRIM, grid=(2, 5), sink=0.0))
	pieces += showing(body, cuff, neck_z, neck_r)
	follow(pieces, (v, f, w))
	return pieces


def showing(body, cuff, neck_z, neck_r, worn=SHIRT):
	"""What shows of the body: the hands, and a shirt at the neck, made of `worn`."""
	hands = kept(body, "PartBody", lambda m: np.abs(m[:, 0]) > cuff - 0.03, PACK)
	shirt = kept(body, "PartBody", lambda m: (np.hypot(m[:, 0], m[:, 2] - neck_z) < neck_r + 0.05) & (m[:, 1] > body.neck - 0.1), worn)
	# Sunk away under the jacket, so it never comes through where a pack
	# presses the cloth flat or a shoulder rolls.
	under_it = smoothstep(neck_r - 0.012, neck_r + 0.012, np.hypot(shirt.v[:, 0], shirt.v[:, 2] - neck_z))
	shirt.v = shirt.v - shirt.n * (0.014 * under_it)[:, None]
	return [hands, shirt]


def collar(ring, shut=False, kind=SECOND):
	"""A stand-up collar, open a little at the front unless `shut`."""
	n = len(ring)
	c = ring.mean(0)
	out = ring - c
	out[:, 1] = 0
	out /= np.linalg.norm(out, axis=1, keepdims=True)
	turn_ = np.arctan2(ring[:, 0] - c[0], ring[:, 2] - c[2])
	opening = np.ones(n) if shut else smoothstep(0.1, 0.55, np.abs(turn_))
	v, uv, f = [], [], []
	rows = [(-0.016, 0.001), (-0.012, 0.0055), (0.012, 0.0065), (0.036, 0.009), (0.041, 0.007), (0.040, 0.002), (0.012, -0.001), (-0.016, -0.004)]
	run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.roll(ring, -1, 0) - ring, axis=1))])
	order = list(range(1, n))
	for i in order:
		for k, (up, off) in enumerate(rows):
			h = up * (0.72 + 0.28 * opening[i]) if up > 0 else up
			v.append(ring[i] + np.array([0, h, 0]) + out[i] * (off + max(up, 0) * (0.10 * (1.0 - opening[i]) - 0.22)))
			uv.append((run[i], min(abs(up + 0.012), abs(0.041 - up)) if k < 4 else make.FAR))
	m = len(rows)
	for i in range(len(order) - 1):
		for k in range(m - 1):
			a, b, d, e = i * m + k, i * m + k + 1, (i + 1) * m + k, (i + 1) * m + k + 1
			f += [(a, e, b), (a, d, e)]
	for end, flip in ((0, False), (len(order) - 1, True)):
		for k in range(1, m // 2):
			a, b, d, e = end * m + k - 1, end * m + k, end * m + m - k, end * m + m - 1 - k
			for t in ((a, b, d), (b, e, d)):
				f.append(t[::-1] if flip else t)
	v, f = np.array(v), np.array(f)
	n_ = normals_of(v, f)
	mid = [i * m + 2 for i in range(len(order))]
	if (n_[mid] * out[order]).sum() < 0:
		f = f[:, ::-1]
		n_ = -n_
	return [Piece(v, f, kind, uv, n=n_, lift=0.004)]


# --- Boots ------------------------------------------------------------------

def boots(body, **how):
	pieces = []
	for s in (1.0, -1.0):
		pieces += boot(body, s, **how)
	return pieces


def boot(body, s, reach=BOOT_TOP, rows=7, strap=True, count=1000, upper=(LEATHER, LEATHER2, LACE), tongue=0.42, tread=True, under=None, blunt=False):
	"""One boot, `reach` up the shin, laced through `rows` pairs of eyelets
	from the top to `tongue` (radians) over the instep. `upper`: what it, its
	caps and its laces are made of; without `tread` it has a trainer's sole, or a
	smooth one of `under`, close to the foot. No `rows`, no laces.
	`blunt`: the toe is rounded off inside the sole, not left to come over it to a point."""
	main, second, lace = upper
	foot = body.parts["PartFeet"]
	mine = foot["v"][:, 0] * s > 0
	fv = foot["v"][mine]
	index = -np.ones(len(mine), int)
	index[mine] = np.arange(mine.sum())
	ff = index[foot["index"][:, ::-1]]
	ff = ff[(ff >= 0).all(1)]
	leg = body.cloud[(body.cloud[:, 0] * s > 0) & (body.cloud[:, 1] < 0.5) & (body.cloud[:, 1] > 0.06)]
	ground = fv[:, 1].min()
	# The upper: the foot's last and a shaft up the shin, in one.
	shaft_v, shaft_f = loft(leg, 1, np.arange(0.085, reach + 0.03, 0.015), lambda y: 0.008 + 0.0035 * smoothstep(0.12, reach, y), span=0.012)
	last_v = fv + foot["n"][mine] * 0.0045
	toe, heel = fv[:, 2].max(), fv[:, 2].min()
	# A rounder, taller toe, and the ankle filled out.
	last_v[:, 1] += 0.012 * smoothstep(toe - 0.1, toe - 0.03, fv[:, 2]) * smoothstep(ground + 0.01, ground + 0.05, fv[:, 1])
	round_ankle = shaft_v[(shaft_v[:, 1] > 0.11) & (shaft_v[:, 1] < 0.17)]
	instep = last_v[(fv[:, 2] < heel + (toe - heel) * 0.6) & (fv[:, 1] < 0.09)]
	middle = instep.mean(0)
	ankle = make.hull3(np.vstack([round_ankle, middle + (instep - middle) * 0.97]))
	ob = union([(shaft_v, shaft_f), closed(last_v, ff), ankle], 0.006, 9)
	cut(ob, (0, reach, 0), (0, 1, 0.12))
	cut(ob, (0, ground + 0.012, 0), (0, -1, 0))
	largest_island(ob)
	v, f = mesh_arrays(ob.data)
	if blunt:
		c, angles, reach_ = outline(fv)
		off = v[:, [0, 2]] - c
		far = np.linalg.norm(off, axis=1)
		most = np.interp(np.arctan2(off[:, 1], off[:, 0]), angles, reach_, period=2 * np.pi) + 0.001 + 0.03 * smoothstep(ground + 0.04, ground + 0.11, v[:, 1])
		v[:, [0, 2]] = c + off * np.minimum(1.0, most / np.maximum(far, 1e-6))[:, None]
		v = smooth_values(v, f, 3, hold=smoothstep(ground + 0.05, ground + 0.08, v[:, 1]))
	flat = tree_of(v, f)
	cx, cz = leg_middle(leg, 0.2)
	pieces = []
	# The toe cap and the heel in the second leather, cut along clean lines.
	cap = toe - 0.058
	nv, nf, n = thinned(v, f, count)
	pieces.append(Piece(nv, nf, main, n=n))
	middle = (fv[fv[:, 1] < 0.04][:, 0].min() + fv[fv[:, 1] < 0.04][:, 0].max()) * 0.5
	pieces.append(over(nv, nf, n, lambda p: p[:, 2] - cap - 0.25 * (p[:, 0] - middle) ** 2 / 0.05, 0.0022, second))
	pieces.append(over(nv, nf, n, lambda p: 0.078 - np.hypot((p[:, 2] - heel) * 1.25, p[:, 1] - ground), 0.0022, second))
	# The sole: a midsole, then a tread cut into blocks, a heel behind the arch.
	pieces += sole(fv, ground, tread, under)
	# Up the front: a facing each side of the tongue, eyelets and laces.
	bend = min(0.128, reach - 0.03)

	def path(t):
		"""Where to look from and which way, `t` metres down the front from the top."""
		run = reach - 0.022 - t
		if run > bend:
			return np.array([cx, run, cz]), np.array([0.0, 0.0, 1.0])
		drop = (bend - run) / 0.105
		return np.array([cx, bend, cz]), np.array([0.0, -np.sin(drop), np.cos(drop)])
	length = reach - 0.022 - bend + 0.105 * tongue

	def beside(u, t):
		o, way = path(t)
		return o + np.array([u, 0, 0]) * 0.55, way + np.array([u * 4.5, 0, 0])
	for side in (1.0, -1.0) if rows else ():
		pieces.append(patch(flat, lambda u, h: beside(side * 0.021 + u, length * 0.5 - h), (0.0085, length * 0.5), 0.003, 0.0032, second, grid=(2, 11),
				turn_in=0.0018, taut=0))
	eyes = []
	for k in range(rows):
		t = 0.008 + (length - 0.018) * k / (rows - 1)
		pair = []
		for side in (1.0, -1.0):
			o, way = beside(side * 0.020, t)
			hit = flat.ray_cast(make.Vector(o), make.Vector(way / np.linalg.norm(way)))[0]
			pair.append((np.array(hit), way / np.linalg.norm(way)))
			pieces.append(stud(np.array(hit) + pair[-1][1] * 0.0032, way, 0.0036, 0.0012, METAL, sides=5))
		eyes.append(pair)
	for k in range(rows):
		for side in (0, 1):
			a, way_a = eyes[k][side]
			b, way_b = eyes[max(k - 1, 0)][1 - side] if k > 0 else eyes[0][1 - side]
			if k == 0 and side == 1:
				continue
			# Bowed over the tongue, one side over the other.
			line = []
			for q in np.linspace(0, 1, 4):
				way = way_a * (1 - q) + way_b * q
				line.append(a * (1 - q) + b * q + way * (0.0045 + (0.0075 + 0.002 * side) * np.sin(q * np.pi)))
			pieces.append(tube(line, 0.0021, lace, sides=3))
	if strap:
		# A strap round the ankle, its buckle on the outside.
		at = 0.158
		ring = widest_ring(v, f, at, 0.01, 24, [s, 0, 0.35])
		pieces.append(band(ring, [0, 1, 0], [(-0.0115, 0.0), (-0.0105, 0.0085), (0.0105, 0.0085), (0.0115, 0.0)], second))
		out = ring[0] - ring.mean(0)
		out[1] = 0
		out /= np.linalg.norm(out)
		turned = [np.cross([0, 1, 0], out), [0, 1, 0], out]
		pieces.append(box(ring[0] + out * 0.0105, turned, (0.012, 0.0145, 0.0028), METAL))
		pieces.append(box(ring[0] + out * 0.0125, turned, (0.007, 0.0085, 0.0024), second))
	# A padded top, turned in.
	top = even_ring(v[edge_loop(v, f, lambda p: -p[1])], 1, 26, [0, 0, 1])
	pieces.append(band(top, [0, 1, 0], [(-0.026, 0.0), (-0.022, 0.0045), (-0.008, 0.006), (0.004, 0.0045), (0.006, 0.0), (0.001, -0.0035), (-0.02, -0.004)], second))
	# A loop at the back to pull it on by, in the trim colour.
	back = top[13]
	pieces.append(box(back + [0, -0.010, -0.0065], np.eye(3), (0.007, 0.018, 0.0022), TRIM))
	follow(pieces, (v, f, smooth_values(body.weights_at(v), f, 6)))
	return pieces


def leg_middle(points, y):
	near = points[np.abs(points[:, 1] - y) < 0.02]
	return (near[:, 0].min() + near[:, 0].max()) * 0.5, (near[:, 2].min() + near[:, 2].max()) * 0.5


def closed(v, f):
	"""The last with its open top drawn in."""
	loop = edge_loop(*welded(v, f), lambda p: -p[1])
	wv, wf = welded(v, f)
	wv = np.vstack([wv, wv[loop].mean(0)])
	cap = [(loop[i], loop[(i + 1) % len(loop)], len(wv) - 1) for i in range(len(loop))]
	return wv, np.vstack([wf, cap])


def welded(v, f):
	key = np.round(v * 4000).astype(int)
	_, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
	f = back.reshape(-1)[f]
	good = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
	return v[first], f[good]


def over(v, f, n, inside, thick, kind):
	"""A second layer over the part of a mesh where `inside(points)` is above 0,
	cut along that line."""
	pv, faces, pn, pl = clip(v, f, n, inside(v))
	# Its edge, turned down into the leather.
	rim = [i for i in range(len(pl)) if pl[i] <= 0.0]
	down = {i: len(pv) + k for k, i in enumerate(rim)}
	up = pv + pn * thick
	low = pv[rim] - pn[rim] * 0.001
	skirt = []
	for t in faces:
		for a, b in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
			if a in down and b in down:
				skirt += [(a, down[a], down[b]), (a, down[b], b)]
	v2 = np.vstack([up, low])
	uv = np.stack([v2[:, 0] + v2[:, 1], np.concatenate([pl, np.zeros(len(rim))])], 1)
	return Piece(v2, np.vstack([faces, np.array(skirt).reshape(-1, 3)]), kind, uv, n=np.vstack([pn, pn[rim]]), lift=thick)


def outline(fv):
	"""The foot's outline on the ground, evened: its middle, and how far it
	reaches at each of a round of angles."""
	low = fv[fv[:, 1] < 0.045]
	hull = make.hull2(low[:, [0, 2]])
	c = np.array([(hull[:, 0].min() + hull[:, 0].max()) / 2, (hull[:, 1].min() + hull[:, 1].max()) / 2])
	even = np.linspace(0, 2 * np.pi, 48, endpoint=False)
	evened = make.ray_hull(hull, c, even)
	for _ in range(2):
		evened = (np.roll(evened, 1) + 2 * evened + np.roll(evened, -1)) / 4
	return c, even, evened


def sole(fv, ground, tread=True, under=None):
	c, even, evened = outline(fv)
	# Four corners to a tread block: its two, and the gap's two.
	blocks = 15
	count = blocks * 4
	corners = np.array([0.0, 0.56, 0.64, 0.92]) if tread else np.arange(4) / 4.0
	turn_ = (np.arange(blocks)[:, None] + corners).reshape(-1) * 2 * np.pi / blocks
	reach = np.interp(turn_, even, evened, period=2 * np.pi)
	# A trainer's stands out past the upper, which would show through it.
	reach += 0.0045 if tread else (0.0115 if under is None else 0.0065)
	way = np.stack([np.cos(turn_), np.sin(turn_)], 1)
	ring = c + way * reach[:, None]
	back, front = ring[:, 1].min(), ring[:, 1].max()
	along = (ring[:, 1] - back) / (front - back)
	# The arch: pinched in, and lifted off the ground in front of the heel.
	arch = smoothstep(0.27, 0.32, along) * (1.0 - smoothstep(0.42, 0.56, along)) * float(tread)
	ring[:, 0] = c[0] + (ring[:, 0] - c[0]) * (1.0 - 0.10 * arch)
	spring = 0.007 * smoothstep(0.8, 1.0, along)
	block = np.array([0.0, 0.0, 1.0, 1.0] * blocks) * float(tread)
	thin = 1.0 if under is None else 0.66
	rows = [(0.032, 0.9, 0), (0.0315, 1.02, 0), (0.0185, 1.045, 0), (0.0165, 1.02, 0), (0.0, 1.03, 1), (0.0, 0.84, 1), (0.002, 0.5, 2)]
	v = []
	for h, wide, cutin in rows:
		for i in range(count):
			w = wide - (0.06 * block[i] if cutin == 1 else 0.0)
			y = ground + h * thin + spring[i]
			if cutin:
				y += 0.0085 * arch[i] + (0.0085 * block[i] if cutin == 1 else 0.0)
			p = c + (ring[i] - c) * w
			v.append([p[0], y, p[1]])
	v.append([c[0], ground + 0.006, c[1]])
	f = []
	for r in range(len(rows) - 1):
		for i in range(count):
			a, b = r * count + i, r * count + (i + 1) % count
			f += [(a, b, b + count), (a, b + count, a + count)]
	for i in range(count):
		f.append(((len(rows) - 1) * count + i, (len(rows) - 1) * count + (i + 1) % count, len(v) - 1))
	v, f = np.array(v), np.array(f)
	n = normals_of(v, f)
	if ((v[:count * 3] - [c[0], ground, c[1]]) * n[:count * 3]).sum() < 0:
		f = f[:, ::-1]
	# Hard edges: every row its own corners.
	flat_v = v[f].reshape(-1, 3)
	flat_f = np.arange(len(flat_v)).reshape(-1, 3)
	face = np.cross(flat_v[1::3] - flat_v[0::3], flat_v[2::3] - flat_v[0::3])
	face /= np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-12)
	smooth = normals_of(v, f)[f].reshape(-1, 3)
	hard = np.repeat(face, 3, 0)
	n = np.where(((smooth * hard).sum(1) > 0.9)[:, None], smooth, hard)
	piece = Piece(flat_v, flat_f, under or (RUBBER if tread else make.SOLE), n=n, lift=0.003)
	piece.stiff = True
	return [piece]
