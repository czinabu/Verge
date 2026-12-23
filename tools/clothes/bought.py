"""The first outfits players buy: Trooper, Suit and Punk, cut from the shells,
boots and fits in `field.py` and the pieces in `starter.py`. Run through
`make.py --outfit`."""
import numpy as np

import field
import make
from field import BELT, BOOT_TOP, collar, fitted, leaning_ring, leg_shell, looking_round, showing, slice_ring, top_shell, widest_ring
from make import (CLOTH, LEATHER, LEATHER2, METAL, RUBBER, SECOND, SHIRT, SOLE, TRIM, Piece, Vector, band, box, clip, follow, patch,
		even_ring, smoothstep, strip, stud, thinned, tree_of, tube)
from starter import (ankles, back, belt, cuffs, finished_legs, front, hem_band, landed, neck_of, side_pockets, tape, turned_collar,
		yoke, zip_up)

# How high the shoes reach up the shin, metres.
DRESS, TALL = 0.112, 0.3


# --- Shared pieces ----------------------------------------------------------

def opening(v, f, n, levels, kind, deep=0.004):
	"""A top cut open where every one of `levels` (each linear, so its cut is
	straight on any triangle) is above 0: the cloth round it, and what is worn
	under it there, `deep` further in."""
	rest = []
	for level in levels:
		ov, of, on, _ = clip(v, f, n, -level(v))
		rest.append((ov, of, on))
		v, f, n, _ = clip(v, f, n, level(v))
	cloth = Piece(*make.joined([r[:2] for r in rest]), CLOTH, n=np.vstack([r[2] for r in rest]))
	far = np.min([level(v) for level in levels], 0)
	return [cloth, Piece(v - n * (deep * smoothstep(0.0, 0.004, far))[:, None], f, kind, n=n)]


def lapel(flat, s, edge, low, high, wide, thick, kind, peak=0.018):
	"""A lapel folded back beside an opening, from `low` up to `high`. `edge(y)`
	is where the opening's edge is; it is `wide` near its top, narrow at its foot."""
	half = (high - low) * 0.5

	def outline(px, py):
		t = (py + half) / (2 * half)
		across = (px / 0.02 + 1.0) * 0.5
		reach = 0.006 + (wide - 0.006) * float(smoothstep(0.0, 0.85, t))
		return edge(low + t * (high - low)) + s * (across * reach - 0.003), py + peak * across * float(smoothstep(0.6, 1.0, t))
	return patch(flat, front(0.0, (low + high) * 0.5), (0.02, half), 0.002, thick, kind, puff=0.002, grid=(4, 16), outline=outline, taut=4)


def sink(pieces, kept):
	"""Everything sewn on goes out of sight under an armor frame: all of
	`pieces` but the first `kept`, the cloth itself."""
	for piece in pieces[kept:]:
		piece.sunk = True


def wide_of(body):
	"""How wide the chest is against the broadest build's."""
	return 0.5 + 0.5 * body.shoulder / 0.212


def limb_strap(flat, body, s, y, half, thick, kind):
	"""A strap right round one leg."""
	turns = np.linspace(0.0, 2.0 * np.pi, 27)
	return strip(flat, [(np.array([body.leg_x * s, y, body.leg_z]), np.array([np.sin(t), 0.0, np.cos(t)])) for t in turns], half, thick, kind, lift=0.003, stitch=True)


def shoulder_strap(solid, body, s, x_front, x_back, first, last, half, thick, kind, count=30):
	"""A strap up the chest from `first` degrees, over the shoulder and down the back to `last`."""
	rays = []
	for t in np.linspace(0.0, 1.0, count):
		turn = np.radians(first + (last - first) * t)
		x = x_front + 0.022 * np.sin(np.pi * t) + (x_back - x_front) * float(smoothstep(0.55, 1.0, t))
		rays.append((np.array([x * s, body.chest + 0.02, body.arm_z + 0.01]), np.array([0.0, np.sin(turn), np.cos(turn)])))
	return strip(solid, rays, half, thick, kind, lift=0.005, stitch=True)


def sleeve_ray(body, s, at):
	"""A `patch` ray out of the arm's outer side, `at` metres past the shoulder."""
	def ray(u, h):
		turn = h / 0.07
		return np.array([(body.shoulder + at + u) * s, body.arm_y, body.arm_z]), np.array([0.0, np.cos(turn), np.sin(turn)])
	return ray


# --- Trooper ----------------------------------------------------------------

def trooper(body):
	"""Fatigues and webbing: a combat shirt under a chest rig, cargo trousers
	with hard knee pads, and combat boots."""
	def ease(y, crotch):
		full = 0.010 + 0.009 * (1.0 - smoothstep(body.knee, crotch, y)) + 0.003 * (1.0 - smoothstep(0.36, body.knee, y))
		return 0.006 + (full - 0.006) * float(smoothstep(BOOT_TOP - 0.005, BOOT_TOP + 0.06, y))
	shell = leg_shell(body, BOOT_TOP - 0.03, ease, stiff=5.5)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3000)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body)
	for s in (1.0, -1.0):
		round_leg = looking_round(body, s)
		at = body.knee + 0.18
		legs.append(patch(flat, round_leg(at, -4), (0.06, 0.075), 0.01, 0.008, CLOTH, puff=0.01, grid=(6, 7)))
		legs.append(patch(flat, round_leg(at + 0.06, -4), (0.064, 0.024), 0.007, 0.018, SECOND, puff=0.002, grid=(6, 3), sink=0.0))
		# The knee pad: its straps, a soft backing and a hard shell.
		for y in (body.knee + 0.024, body.knee - 0.058):
			legs.append(limb_strap(flat, body, s, y, 0.0095, 0.0032, SECOND))
		legs.append(patch(flat, round_leg(body.knee - 0.016, 86), (0.06, 0.078), 0.024, 0.006, SECOND, puff=0.004, grid=(6, 7), taut=14))
		pad = tree_of(legs[-1].v, legs[-1].f)
		legs.append(patch(pad, round_leg(body.knee - 0.014, 86), (0.047, 0.06), 0.02, 0.0065, RUBBER, puff=0.006, grid=(6, 7), taut=14))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, BOOT_TOP - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.010, blouse=0.012, sleeve_ease=0.010, stiff=5.0)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 2800)
	top = [Piece(nv, nf, CLOTH, n=n), hem_band(v, f, hem, 0.034, SECOND)] + cuffs(v, f, cuff, 0.034, SECOND)
	top.append(field.over(nv, nf, n, yoke(body), 0.0022, SECOND))
	ring = neck_of(v, f)
	top += collar(ring, shut=True, kind=CLOTH)
	top += zip_up(flat, body.chest + 0.03, ring[0][1] + 0.004)
	for s in (1.0, -1.0):
		# A pocket on each sleeve with a patch in the trim colour, and elbow pads.
		top.append(patch(flat, sleeve_ray(body, s, 0.115), (0.045, 0.036), 0.007, 0.005, CLOTH, puff=0.004, grid=(5, 4)))
		on = tree_of(top[-1].v, top[-1].f)
		top.append(patch(on, sleeve_ray(body, s, 0.115), (0.021, 0.014), 0.003, 0.0016, TRIM, grid=(3, 2)))

		def elbow(u, h, s=s):
			turn = np.radians(285) + h / 0.055
			return np.array([(body.elbow + 0.012 + u) * s, body.arm_y, body.arm_z]), np.array([0.0, np.cos(turn), np.sin(turn)])
		top.append(patch(flat, elbow, (0.065, 0.042), 0.02, 0.004, SECOND, puff=0.003, grid=(6, 5)))
	top += webbing(body, flat, (v, f), hem)
	sink(top, 1)
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, field.boots(body), BOOT_TOP)


def webbing(body, flat, shell, hem):
	"""A chest rig: a strap round the ribs, a panel with three magazine
	pouches and a radio, and two straps over the shoulders."""
	wide = wide_of(body)
	level = hem + 0.125
	out = [tape(flat, (0.0, level + 0.014, body.arm_z + 0.03), 1, 44)]
	out[0].kind = SECOND
	out.append(patch(flat, front(0.0, level), (0.128 * wide, 0.052), 0.01, 0.007, SECOND, grid=(12, 5), taut=20))
	panel = tree_of(out[-1].v, out[-1].f)
	for k in (-1, 0, 1):
		x = 0.079 * wide * k
		out.append(patch(panel, front(x, level - 0.004), (0.035 * wide, 0.05), 0.006, 0.015, CLOTH, puff=0.004, grid=(4, 5), taut=14))
		out.append(patch(panel, front(x, level + 0.03), (0.037 * wide, 0.021), 0.005, 0.0215, SECOND, puff=0.001, grid=(4, 3), taut=14, sink=0.0))
		at = landed(tree_of(out[-1].v, out[-1].f), front(x, level + 0.02)(0.0, 0.0))
		if at is not None:
			out.append(stud(at, [0, 0, 1], 0.006, 0.0026, METAL))
	solid = tree_of(*make.joined([shell] + [(p.v, p.f) for p in out[:2]]))
	drop = np.degrees(np.arctan2(body.chest + 0.02 - level - 0.045, 0.13))
	straps = [shoulder_strap(solid, body, s, 0.088 * wide, 0.06 * wide, -drop, 196 + drop, 0.0165, 0.004, SECOND, 36) for s in (1.0, -1.0)]
	over = tree_of(*make.joined([(p.v, p.f) for p in straps]))
	out += straps
	# The adjusters, and a radio high on the left strap with a lit tab.
	for s in (1.0, -1.0):
		at = landed(over, front(0.090 * wide * s, body.chest - 0.03)(0.0, 0.0))
		if at is not None:
			out.append(box(at + [0, 0, 0.002], np.eye(3), (0.0195, 0.0075, 0.0028), METAL))
	x = 0.098 * wide
	out.append(patch(over, front(x, body.chest + 0.05), (0.022, 0.036), 0.004, 0.015, RUBBER, grid=(3, 4), taut=14))
	at = landed(tree_of(out[-1].v, out[-1].f), front(x, body.chest + 0.066)(0.0, 0.0))
	if at is not None:
		out.append(box(at + [0, 0, 0.0004], np.eye(3), (0.012, 0.004, 0.0016), TRIM))
	return out


# --- Suit -------------------------------------------------------------------

def suit(body):
	"""A short tailored jacket over a pale shirt and a tie in the trim
	colour, creased trousers with turn-ups, and capped shoes."""
	low = 0.1

	def ease(y, crotch):
		# Straight down from the calf.
		return 0.010 + 0.006 * float(1.0 - smoothstep(body.knee, crotch, y)) + 0.014 * float(1.0 - smoothstep(0.12, 0.3, y))
	shell = leg_shell(body, low, ease, stiff=9.0, gather=0.015)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3400)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body) + ankles(v, f, low, 0.03, CLOTH, 0.0025)
	for s in (1.0, -1.0):
		for face in (90.0, 270.0):
			round_leg = looking_round(body, s)
			rays = [round_leg(y, face)(0.0, 0.0) for y in np.linspace(body.hip - 0.07, low + 0.03, 24)]
			legs.append(strip(flat, rays, 0.0042, 0.0012, CLOTH, lift=0.001, sink=0.0004))
		legs.append(side_pockets(body, s, flat, SECOND))
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, low, SHIRT)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.009, blouse=0.0, sleeve_ease=0.007, stiff=9.0)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3700)
	ring = neck_of(v, f)
	throat = ring[0][1]
	button = hem + 0.105
	wide = wide_of(body)

	def edge(y):
		return 0.064 * wide * (y - button) / (throat - button)

	levels = [lambda p: p[:, 2] - body.arm_z, lambda p: throat + 0.028 - p[:, 1], lambda p: edge(p[:, 1]) - p[:, 0], lambda p: p[:, 0] + edge(p[:, 1])]
	top = opening(nv, nf, n, levels, SOLE)
	low_ring, lean = leaning_ring(v, f, hem + 0.012, 0.008, 52)
	low_ring += (np.array([0, 1, 0]) + lean) * -0.01
	top.append(band(low_ring, [0, -1, 0], [(-0.016, -0.002), (-0.015, 0.0012), (0.0, 0.002), (0.003, 0.0008), (0.002, -0.003), (-0.012, -0.004)], CLOTH, lean=-lean))
	# The shirt's collar, close round the neck; the tie's knot sits in it.
	tilt = 0.45
	leaned = body.v + np.outer(body.v[:, 2] - neck_z, [0.0, tilt, 0.0])
	neck = even_ring(slice_ring(leaned, body.f, throat + 0.03 + tilt * 0.05, choose=lambda p: np.abs(p[:, 0]) < 0.12), 1, 40, [0, 0, 1])
	neck[:, 1] -= tilt * (neck[:, 2] - neck_z)
	skin = tree_of(body.v, body.f[body.v[:, 1][body.f].min(1) > throat - 0.004])
	top.append(turned_collar(skin, neck, SOLE, reach=1.15))
	shirt = tree_of(*make.joined([(top[1].v, top[1].f), (body.v + body.n * 0.001, body.f[body.v[:, 1][body.f].min(1) > throat - 0.004])]))
	# The tie: its knot and its length, down into the jacket.
	knot = neck[0][1] - 0.022
	half = (knot - button) * 0.5
	top.append(patch(shirt, front(0.0, button + half), (0.021, half), 0.002, 0.0035, TRIM, puff=0.002, grid=(4, 12), taut=14,
			# Never wider than the opening, down where it closes.
			outline=lambda px, py: (px * min(1.0 - 0.5 * float(smoothstep(-half, half, py)), max(0.05, (float(edge(button + half + py)) - 0.003) / 0.021)), py)))
	top.append(patch(shirt, front(0.0, knot), (0.019, 0.016), 0.005, 0.0105, TRIM, puff=0.004, grid=(4, 4), taut=14,
			outline=lambda px, py: (px * (1.0 + 0.25 * py / 0.016), py)))
	# The jacket's collar and its lapels.
	top.append(turned_collar(flat, ring, SECOND, 0.5))
	for s in (1.0, -1.0):
		top.append(lapel(flat, s, lambda y, s=s: edge(y) * s, button - 0.004, throat - 0.012, 0.052 * wide, 0.0055, SECOND))
	# The closed front below, lapped over, with its button; a second one under it.
	top.append(patch(flat, front(0.004, (hem + button) * 0.5 - 0.004), (0.016, (button - hem) * 0.5 + 0.002), 0.003, 0.003, CLOTH, grid=(3, 7), sink=0.002))
	for y in (button - 0.014, button - 0.062):
		at = landed(tree_of(top[-1].v, top[-1].f), front(0.004, y)(0.0, 0.0))
		if at is not None:
			top.insert(-1, stud(at, [0, 0, 1], 0.0068, 0.0026, METAL))
	# A breast pocket with a folded square in it, and flapped side pockets.
	x, y = 0.098 * wide, body.chest + 0.022
	top.append(patch(flat, front(x, y + 0.011), (0.019, 0.011), 0.002, 0.0028, TRIM, grid=(4, 3),
			outline=lambda px, py: (px, py + (0.006 - abs(px) * 0.55) * float(py > 0.0))))
	top.append(patch(flat, front(x, y), (0.026, 0.0075), 0.002, 0.0048, SECOND, grid=(4, 2), outline=lambda px, py: (px, py + px * 0.14)))
	for s in (1.0, -1.0):
		top.append(patch(flat, front(0.098 * wide * s, hem + 0.062), (0.036 * wide, 0.014), 0.004, 0.0045, SECOND, grid=(5, 3)))
	# The sleeves' ends, the shirt's cuffs in them, and three buttons.
	for s in (1.0, -1.0):
		ends = widest_ring(v, f, (cuff - 0.018) * s, 0.014, 24, [0, 1, 0], axis=0)
		ends[:, 0] = (cuff - 0.012) * s
		top.append(band(ends, [s, 0, 0], [(-0.016, -0.002), (-0.015, 0.002), (0.0, 0.0025), (0.004, 0.0015), (0.003, -0.003)], CLOTH))
		top.append(band(ends, [s, 0, 0], [(-0.002, -0.004), (0.0, -0.0015), (0.019, -0.0015), (0.021, -0.003), (0.018, -0.006)], SOLE, stitch=False))
		out = ends[12] - ends.mean(0)
		out[0] = 0
		out /= np.linalg.norm(out)
		for k in range(3):
			at = landed(flat, (ends.mean(0) + [(-0.022 - 0.014 * k) * s, 0, 0], out))
			if at is not None:
				top.append(stud(at, out, 0.0045, 0.0022, METAL, sides=6))
	sink(top, 2)
	top += showing(body, cuff, neck_z, neck_r, SOLE)
	follow(top, shell)
	shoes = field.boots(body, reach=DRESS, rows=0, strap=False, tread=False, under=RUBBER)
	return fitted(body, top, legs, shoes, low - 0.03)


# --- Punk -------------------------------------------------------------------

def punk(body):
	"""A studded biker jacket zipped off to one side, torn trousers with a
	chain, and tall laced boots."""
	def ease(y, crotch):
		full = 0.008 + 0.005 * (1.0 - smoothstep(body.knee, crotch, y))
		return 0.005 + (full - 0.005) * float(smoothstep(TALL - 0.005, TALL + 0.05, y))
	shell = leg_shell(body, TALL - 0.03, ease, stiff=5.0, gather=0.04)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 2700)
	legs = [Piece(nv, nf, CLOTH, n=n)] + belt(v, f, body)
	ring, lean = leaning_ring(v, f, body.hip + BELT, 0.016, 44)
	for i in range(3, 42, 2):
		out = ring[i] - ring.mean(0)
		out[1] = 0
		legs.append(stud(ring[i] + out / np.linalg.norm(out) * 0.0055, out, 0.0062, 0.0045, METAL, sides=4))
	for s in (1.0, -1.0):
		legs.append(side_pockets(body, s, flat, SECOND))
	# Torn at one knee and the other thigh, threads across the holes.
	for s, y, half in ((1.0, body.knee - 0.005, (0.044, 0.021)), (1.0, body.knee + 0.12, (0.03, 0.011)), (-1.0, body.knee + 0.075, (0.042, 0.017))):
		legs += rip(body, flat, s, y, half)
	# Two straps round the other leg.
	for y in (body.knee + 0.17, body.knee + 0.21):
		legs.append(limb_strap(flat, body, 1.0, y, 0.0085, 0.0034, SECOND))
		at = landed(tree_of(legs[-1].v, legs[-1].f), looking_round(body, 1.0)(y, 40)(0.0, 0.0))
		if at is not None:
			way = np.array([np.cos(np.radians(40)), 0.0, np.sin(np.radians(40))])
			legs.append(box(at, [np.cross([0, 1, 0], way), [0, 1, 0], way], (0.008, 0.012, 0.0024), METAL))
	# A chain from the belt's front to its back, hanging over the right hip.
	a, b = ring[38], ring[27]
	line = []
	for t in np.linspace(0.0, 1.0, 26):
		p = a * (1 - t) + b * t + np.array([0.0, -0.012 - 0.095 * np.sin(np.pi * t) ** 0.8, 0.0])
		hit = flat.ray_cast(Vector((body.leg_x * -1.0, p[1], p[2])), Vector((-1, 0, 0)))[0]
		line.append([(hit[0] if hit is not None else p[0]) - 0.0055 - 0.0012 * (len(line) % 2), p[1], p[2]])
	legs.append(tube(line, 0.0034, METAL, sides=4))
	legs[-1].stiff = False
	sink(legs, 1)
	legs, under = finished_legs(body, shell, legs, TALL - 0.028, LEATHER)

	shell, hem, cuff, neck_z, neck_r = top_shell(body, under, trunk_ease=0.010, blouse=0.007, sleeve_ease=0.008, stiff=9.0, wide_neck=0.004)
	v, f, _ = shell
	flat = tree_of(v, f)
	nv, nf, n = thinned(v, f, 3700)
	ring = neck_of(v, f)
	throat = ring[0][1]
	foot = hem + 0.13
	wide = wide_of(body)

	def share(y):
		return (y - foot) / (throat - foot)

	def side(y, s):
		# The opening leans over to the right as it goes down.
		return -0.05 * wide * (1.0 - share(y)) + 0.064 * wide * share(y) * s

	levels = [lambda p: p[:, 2] - body.arm_z, lambda p: throat + 0.028 - p[:, 1], lambda p: side(p[:, 1], 1.0) - p[:, 0], lambda p: p[:, 0] - side(p[:, 1], -1.0)]
	top = opening(nv, nf, n, levels, TRIM)
	top.append(hem_band(v, f, hem, 0.036, SECOND))
	# The jacket's own belt, its buckle beside the zip.
	at = landed(tree_of(top[-1].v, top[-1].f), front(0.045 * wide, hem + 0.004)(0.0, 0.0))
	if at is not None:
		top.append(box(at + [0, 0, 0.001], np.eye(3), (0.017, 0.0165, 0.0032), METAL))
		top.append(box(at + [0, 0, 0.003], np.eye(3), (0.010, 0.0095, 0.0026), LEATHER2))
	top += cuffs(v, f, cuff, 0.022, CLOTH)
	for s in (1.0, -1.0):
		top.append(lapel(flat, s, lambda y, s=s: side(y, s), foot - 0.004, throat - 0.01, 0.07 * wide, 0.0065, SECOND, peak=0.012))
		on = tree_of(top[-1].v, top[-1].f)
		for dx, dy in ((0.052, -0.03), (0.034, -0.03), (0.046, -0.05)):
			y = throat + dy
			at = landed(on, front(side(y, s) + dx * wide * s, y)(0.0, 0.0))
			if at is not None:
				top.append(stud(at, [0, 0, 1], 0.0052, 0.005, METAL, sides=4))
	top += collar(ring, kind=CLOTH)
	# The zip: up the opening's left edge, and down from it to the hem.
	for low, high, s in ((hem + 0.022, foot, 0.0), (foot, throat - 0.03, 1.0), (foot, throat - 0.03, -1.0)):
		rays = [front(side(y, s) - 0.002 * s, y)(0.0, 0.0) for y in np.linspace(low, high, 14)]
		top.append(strip(flat, rays, 0.0036, 0.0075 if s else 0.0034, METAL, lift=0.005))
	# Zipped pockets, slanted.
	for x0, y0, lean_ in ((0.105 * wide, hem + 0.085, 0.5), (-0.118 * wide, hem + 0.085, -0.5), (0.105 * wide, body.chest - 0.012, 0.9)):
		along = np.array([lean_, 1.0]) / np.hypot(lean_, 1.0)
		rays = [front(x0 + along[0] * t, y0 + along[1] * t)(0.0, 0.0) for t in np.linspace(-0.04, 0.04, 9)]
		top.append(strip(flat, rays, 0.0085, 0.0018, SECOND, lift=0.003, stitch=True))
		top.append(strip(flat, rays, 0.0028, 0.0036, METAL, lift=0.005))
	# Studs over the shoulders, and a zip up each forearm.
	for s in (1.0, -1.0):
		for i in range(5):
			for k in range(3):
				at, normal, _, _ = flat.ray_cast(Vector(((body.shoulder - 0.045 + 0.021 * i) * s, body.arm_y + 0.3, body.arm_z + 0.022 * (k - 1))), Vector((0, -1, 0)))
				if at is not None:
					top.append(stud(np.array(at), np.array(normal), 0.0062, 0.0085, METAL, sides=4))
		rays = [(np.array([x * s, body.arm_y, body.arm_z]), np.array([0.0, -0.35, -1.0])) for x in np.linspace(cuff - 0.13, cuff - 0.024, 10)]
		top.append(strip(flat, rays, 0.0032, 0.003, METAL, lift=0.005))
	# A big V painted across the back.
	for s in (1.0, -1.0):
		rays = [back(0.092 * wide * s * t, body.chest - 0.115 + 0.18 * t)(0.0, 0.0) for t in np.linspace(0.02, 1.0, 14)]
		top.append(strip(flat, rays, 0.0125, 0.0014 + 0.0004 * (s > 0), TRIM, lift=0.002))
	sink(top, 2)
	top += showing(body, cuff, neck_z, neck_r)
	follow(top, shell)
	return fitted(body, top, legs, field.boots(body, reach=TALL, rows=8), TALL)


def rip(body, flat, s, y, half):
	"""A hole torn in a trouser leg, ragged, dark under it, pale threads across."""
	round_leg = looking_round(body, s)

	def ragged(px, py):
		return px, py * (1.0 + 0.16 * np.sin(px * 420.0 + y * 90.0) + 0.10 * np.sin(px * 910.0)) * (1.0 - 0.5 * (px / half[0]) ** 6)
	hole = patch(flat, round_leg(y, 84), half, 0.004, 0.0009, SHIRT, grid=(12, 3), outline=ragged, taut=0, turn_in=0.001)
	out = [hole]
	for k in range(5):
		h = half[1] * (-0.7 + 0.35 * k)
		reach = half[0] * (0.97 - 0.12 * (k % 2))
		rays = [round_leg(y, 84)(u, h + 0.0006 * np.sin(u * 90.0 + k * 2.0)) for u in np.linspace(-reach, reach, 7)]
		out.append(strip(flat, rays, 0.0011, 0.0022, SOLE, lift=0.002, sink=0.0))
	return out


# Outfit (`Human.OUTFITS`) -> what makes it.
OUTFITS = {"Swat": trooper, "Soldier": trooper, "Suit": suit, "Punk": punk}
