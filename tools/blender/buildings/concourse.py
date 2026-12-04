"""The Concourse's kit: the parts its district buildings are made of, on top
of `bkit`. Calm, clean, sci-fi: never worn, never broken. Glass curtain
walls set into alloy frames, fins standing out of the glass, floor plates
that read as bands, lit seams up the corners and along the floors.

The kit names stay `bkit`'s (the game's `Look.building_material` reads
them); the Concourse dresses them its own way (`worlds/plaza/map.gd`
`_building_looks`):
  concrete       alloy panels
  concrete_dark  dark alloy: plinths, reveals, floor plates
  metal          brushed steel: mullions, fins, rails
  glass          a room behind dark glass
  glass_lit      a lit room behind the glass
  trim           the building's own accent colour, lit (its seams)
  glow           a warm soffit light
"""

from bkit import Builder, Face

## How thick a lit seam stands proud of a face.
SEAM_OUT = 0.05


def seam(b: Builder, f: Face, x0: float, z0: float, x1: float, z1: float, out: float = SEAM_OUT) -> None:
	"""A lit seam on face `f`: a thin strip of the accent colour, a hair
	proud."""
	f.slab(b, x0, z0, x1, z1, 0.0, out, "trim")


def curtain(b: Builder, f: Face, x0: float, z0: float, x1: float, z1: float, rng, storey: float,
		base: float = 0.0, pane: float = 1.6, depth: float = 0.3, lit: float = 0.4, fins: float = 0.0) -> tuple:
	"""A glazed curtain wall set `depth` into face `f`: its reveals, a pane
	of glass between each pair of mullions on each storey (storeys counted
	from `base`, the building's foot, so the rooms the game draws behind the
	glass line up), the mullions, and a transom at each floor. A run of
	panes on a storey is lit or dark together, like one room. With `fins`,
	every other mullion stands that far out of the face. Returns the hole,
	for `Face.wall`."""
	f.recess(b, x0, z0, x1, z1, depth, "metal", reveal="concrete_dark")
	n = max(1, round((x1 - x0) / pane))
	p = (x1 - x0) / n
	bar = 0.05
	# Floor lines within the hole.
	lines = [z0]
	z = base + storey * (int((z0 - base) / storey) + 1)
	while z < z1 - 0.3:
		if z > z0 + 0.3:
			lines.append(z)
		z += storey
	lines.append(z1)
	for k in range(len(lines) - 1):
		lit_run = rng.random() < lit
		for i in range(n):
			if i % 3 == 0:
				lit_run = rng.random() < lit
			f.quad(b, x0 + p * i + bar, lines[k] + bar, x0 + p * (i + 1) - bar, lines[k + 1] - bar, -depth + 0.01,
					"glass_lit" if lit_run else "glass")
	for i in range(1, n):
		x = x0 + p * i
		out = fins if (fins > 0.0 and i % 2 == 0) else -depth + 0.1
		f.slab(b, x - bar, z0, x + bar, z1, -depth, out, "metal")
	for z in lines[1:-1]:
		# The floor's edge behind the glass: a band, so each storey reads.
		f.slab(b, x0, z - 0.14, x1, z + 0.14, -depth, -depth + 0.12, "concrete_dark")
	return (x0, z0, x1, z1)


def plate(b: Builder, f: Face, z: float, x0: float = 0.0, x1: float = None, out: float = 0.14,
		thick: float = 0.24, lit: bool = False) -> None:
	"""A floor plate showing on face `f` at height `z`: a dark alloy band
	standing `out`, with a lit line along its nose when `lit`."""
	x1 = f.width if x1 is None else x1
	f.slab(b, x0, z - thick * 0.5, x1, z + thick * 0.5, 0.0, out, "concrete_dark")
	if lit:
		f.slab(b, x0, z - 0.03, x1, z + 0.03, out, out + 0.02, "trim")


def corners(b: Builder, faces: dict, h: float, z0: float = 0.0) -> None:
	"""A lit seam up every corner of a box, set on each face's left edge."""
	for f in faces.values():
		seam(b, f, 0.0, z0, 0.12, h)


def roof_rail(b: Builder, w: float, d: float, z: float, height: float = 1.0, inset: float = 0.25) -> None:
	"""A rail round a flat roof at `z`: steel posts and a top rail set just
	inside the walls, a lit line along the top. Low and thin: the roof is
	walked on and these are not solid."""
	hw, hd = w * 0.5 - inset, d * 0.5 - inset
	t = 0.05
	for (x0, y0, x1, y1) in ((-hw, -hd, hw, -hd), (-hw, hd, hw, hd), (-hw, -hd, -hw, hd), (hw, -hd, hw, hd)):
		b.box((min(x0, x1) - t, min(y0, y1) - t, z + height - 0.08), (max(x0, x1) + t, max(y0, y1) + t, z + height), "metal")
		b.box((min(x0, x1) - t * 0.6, min(y0, y1) - t * 0.6, z + height), (max(x0, x1) + t * 0.6, max(y0, y1) + t * 0.6,
				z + height + 0.03), "trim", skip=("-z",))
		length = max(abs(x1 - x0), abs(y1 - y0))
		posts = max(2, int(length / 2.0) + 1)
		for k in range(posts):
			s = k / (posts - 1)
			x = x0 + (x1 - x0) * s
			y = y0 + (y1 - y0) * s
			b.box((x - t, y - t, z), (x + t, y + t, z + height - 0.08), "metal", skip=("-z",))


def roof(b: Builder, w: float, d: float, h: float, rng, units: int = 2) -> None:
	"""The flat roof: dark alloy, a coping round its edge, a few low plant
	housings kept off the edge (knee-high, they are not solid)."""
	hw, hd = w * 0.5, d * 0.5
	b.face([(-hw, -hd, h), (hw, -hd, h), (hw, hd, h), (-hw, hd, h)], "concrete_dark", (0, 0, 1))
	for (lo, hi) in (((-hw, -hd), (hw, -hd + 0.35)), ((-hw, hd - 0.35), (hw, hd)),
			((-hw, -hd + 0.35), (-hw + 0.35, hd - 0.35)), ((hw - 0.35, -hd + 0.35), (hw, hd - 0.35))):
		b.box((lo[0], lo[1], h), (hi[0], hi[1], h + 0.25), "concrete", top="metal", skip=("-z",))
	placed = []
	for _i in range(units * 6):
		if units <= 0:
			break
		sx, sy = rng.uniform(1.2, 2.2), rng.uniform(0.9, 1.4)
		x = rng.uniform(-hw + 1.5 + sx * 0.5, hw - 1.5 - sx * 0.5) if hw > 2.0 + sx * 0.5 else 0.0
		y = rng.uniform(-hd + 1.5 + sy * 0.5, hd - 1.5 - sy * 0.5) if hd > 2.0 + sy * 0.5 else 0.0
		if any(abs(x - px) < 2.5 and abs(y - py) < 2.0 for (px, py) in placed):
			continue
		placed.append((x, y))
		units -= 1
		b.box((x - sx * 0.5, y - sy * 0.5, h), (x + sx * 0.5, y + sy * 0.5, h + 0.55), "metal", top="concrete_dark")
		b.box((x - sx * 0.5 - 0.01, y - sy * 0.5 - 0.01, h + 0.42), (x + sx * 0.5 + 0.01, y + sy * 0.5 + 0.01, h + 0.46),
				"trim", skip=("-z", "+z"))


def beam(b: Builder, a, c, side, w: float, t: float, mat: str) -> None:
	"""A square-ish bar from point `a` to point `c`, `w` wide along `side`
	(a direction roughly across it) and `t` thick the other way."""
	from mathutils import Vector
	a = Vector(a)
	c = Vector(c)
	z = (c - a)
	if z.length < 1e-6:
		return
	z.normalize()
	x = Vector(side)
	x = (x - z * x.dot(z)).normalized()
	y = z.cross(x)
	hx = x * (w * 0.5)
	hy = y * (t * 0.5)
	ends = []
	for p in (a, c):
		ends.append([p - hx - hy, p + hx - hy, p + hx + hy, p - hx + hy])
	mid = (a + c) * 0.5
	(p0, p1) = ends
	for i in range(4):
		j = (i + 1) % 4
		quad = [p0[i], p0[j], p1[j], p1[i]]
		centre = sum(quad, Vector()) / 4.0
		b.face(quad, mat, centre - (mid + z * (centre - mid).dot(z)))
	b.face(p0, mat, -z)
	b.face(p1, mat, z)
