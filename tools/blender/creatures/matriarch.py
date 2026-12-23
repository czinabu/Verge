"""Grey Matriarch, sculpted in the stalker's rest frame."""

from math import cos, sin, tau

from mathutils import Vector
from mathutils.bvhtree import BVHTree

import ckit
from ckit import add, aligned, lerp

SCULPT_AT = 1.6
THICK = 1.32
SHOULDER = (0.2, -0.62, 0.97)
ELBOW = (0.27, -0.65, 0.81)
WRIST = (0.22, -0.86, 0.735)


def finger(s, i):
	return (s * (0.21 + i * 0.044), -0.934 + abs(i) * 0.017, 0.694 + i * 0.007)


def body(j: dict, kind: str = "matriarch") -> ckit.Body:
	b = ckit.Body()
	ckit.legs(b, j, THICK)
	b.ell((0, 0.07, 0.95), (0.25, 0.32, 0.24), "Body", 0.08)
	b.ell((0, -0.28, 0.99), (0.255, 0.37, 0.275), "Torso", 0.08)
	b.ell((0, -0.3, 0.845), (0.177, 0.28, 0.135), "Torso", 0.06)
	b.ell((0, -0.55, 1.025), (0.218, 0.226, 0.269), "Chest", 0.065)
	b.chain([(0, 0.18, 1.09), (0, -0.35, 1.2), (0, -0.63, 1.22)],
			[0.09, 0.103, 0.103], "Torso", 0.047)
	b.chain([(0, 0.18, 0.958), (0, 0.55, 0.938), (0, 0.96, 0.907),
			(0, 1.4, 0.93), (0, 1.75, 0.912), (0, 2, 0.845), (0, 2.18, 0.74)],
			[0.208, 0.145, 0.093, 0.06, 0.039, 0.023, 0.005], "Body", 0.027)
	b.chain([(0, -0.62, 1.105), (0, -0.788, 1.16), (0, -0.97, 1.19)],
			[0.196, 0.16, 0.132], ["Chest", "Neck"], 0.048)

	# Raised bed for the relic, on the left only.
	b.ell((0.154, -0.806, 1.195), (0.075, 0.099, 0.093), "Neck", 0.038)
	# Flattened skull roof, nasal bridge and a broad, upturned chin.
	h = "Head"
	b.ell((0, -1.044, 1.206), (0.148, 0.207, 0.129), h, 0.04)
	b.ell((0, -1.245, 1.186), (0.113, 0.223, 0.076), h, 0.03, ckit.rot_xyz(x=0.14))
	b.ell((0, -1.393, 1.158), (0.1, 0.093, 0.065), h, 0.022)
	b.ell((0, -1.237, 1.034), (0.092, 0.229, 0.045), h, 0.025, ckit.rot_xyz(x=0.21))
	b.ell((0, -1.393, 1.007), (0.079, 0.07, 0.036), h, 0.018)

	for s in (1, -1):
		b.ell((s*0.091, -1.032, 1.124), (0.076, 0.133, 0.093), h, 0.032)
		b.ell((s*0.112, -1.114, 1.279), (0.048, 0.116, 0.027), h, 0.018,
				ckit.rot_xyz(x=0.18, z=-s*0.22))
		b.cone((s*0.081, -1.19, 1.198), (s*0.068, -1.4, 1.144), 0.054, 0.036, h, 0.019)
		b.ell((s*0.14, -1.14, 1.235), (0.049, 0.064, 0.038), h, 0.009, cut=True)
		b.ell((s*0.065, -1.447, 1.19), (0.019, 0.032, 0.018), h, 0.007, cut=True)
		# Neck folds and scapula.
		for i in range(3):
			b.ell((s*0.124, -0.888+i*0.083, 1.18-i*0.008), (0.048+i*0.012, 0.054, 0.128),
					"Neck" if i < 2 else "Chest", 0.016, ckit.rot_xyz(x=0.4))
		b.ell((s*0.173, -0.506, 1.082), (0.095, 0.177, 0.128), "Chest", 0.036,
				ckit.rot_xyz(x=0.46))

		# Deltoid, triceps, elbow point and tapered wrist flexors.
		a, e, w = [(s*x, y, z) for x, y, z in (SHOULDER, ELBOW, WRIST)]
		c = "Chest"
		b.ell(a, (0.108, 0.105, 0.119), c, 0.035, aligned(a, e))
		b.cone(a, e, 0.079, 0.061, c, 0.023)
		b.ell(add(lerp(a, e, 0.52), (s*0.015, 0.028, 0)), (0.072, 0.062, 0.117), c, 0.017, aligned(a, e))
		b.cone(e, w, 0.067, 0.041, c, 0.017)
		b.ell(add(lerp(e, w, 0.37), (s*0.016, 0, 0.01)), (0.063, 0.071, 0.113), c, 0.016, aligned(e, w))
		b.ell(add(w, (0, -0.024, -0.016)), (0.064, 0.057, 0.041), c, 0.018)
		for i in (-1, 0, 1):
			b.cone(add(w, (s*i*0.032, -0.02, -0.013)), finger(s, i), 0.024, 0.021, c, 0.009)

	# Split the lips right back to the hinge. Old crossing rake marks.
	b.ell((0, -1.296, 1.085), (0.19, 0.202, 0.037), h, 0.009, ckit.rot_xyz(x=0.15), cut=True)
	for bone, start, end in [
			(h, (0.02, -1.34, 1.243), (0.078, -1.31, 1.218)),
			(h, (0.078, -1.31, 1.218), (0.101, -1.3, 1.194)),
			(h, (0.101, -1.3, 1.194), (0.115, -1.292, 1.161)),
			("Chest", (0.302, -0.661, 0.947), (0.248, -0.566, 1.103)),
			("Torso", (0.247, -0.349, 0.917), (0.229, -0.191, 1.107)),
			("Torso", (0.238, -0.34, 1.1), (0.25, -0.22, 0.944)),
			("Torso", (-0.236, -0.36, 1.099), (-0.247, -0.2, 0.921))]:
		b.cone(start, end, 0.014, 0.009, bone, 0.006, cut=True)
	return b


def build(j: dict, kind: str, mats: dict) -> list:
	skin = ckit.flesh(body(j, kind), kind, mats["hide"])
	# Keep the jaw, throat and crystal seat rigid under their ornaments.
	# Leave a strip of flexible hide between each pair of attachment sites.
	for vert in skin.data.vertices:
		x, y, z = vert.co
		# Carry the moss with the dorsal ridge through the death roll.
		if -0.68 < y < -0.33 and z > 1.13:
			ridge = min(1, (y+0.68)/0.08, (-0.33-y)/0.08, (z-1.13)/0.097)
			for group in vert.groups:
				group.weight *= 1-ridge
			skin.vertex_groups["Torso"].add([vert.index], ridge, "ADD")
		if y > -0.62 or z < 0.95:
			continue
		head = min(1, max(0, (-y-0.926)/0.043))
		chest = min(1, max(0, (y+0.766)/0.096))
		mix = min(1, (-y-0.62)/0.094, (z-0.95)/0.05)
		for group in vert.groups:
			group.weight *= 1-mix
		for bone, weight in (("Head", head), ("Neck", 1-head-chest), ("Chest", chest)):
			if weight > 0:
				skin.vertex_groups[bone].add([vert.index], mix*weight, "ADD")
	parts = [skin] + ckit.toe_claws(j, mats["bone"], THICK)
	# Anchor ornaments on the finished hide, including its surface noise.
	mesh = skin.data
	tree = BVHTree.FromPolygons([v.co for v in mesh.vertices],
			[p.vertices[:] for p in mesh.polygons], all_triangles=True)

	def hit(origin, direction):
		return tree.ray_cast(origin, direction)[0]

	def put(obj, bone, mat="bone"):
		ckit.give(obj, mats[mat])
		parts.append(ckit.rigid(obj, bone))

	for s in (1, -1):
		put(ckit.sphere("Eye", (s*0.109, -1.14, 1.234), 0.027, 16,
				(0.92, 1.12, 0.69), (0.19, 0, 0)), "Head", "glow")
		for i in (-1, 0, 1):
			put(ckit.hook("Rake", finger(s, i), (s*(i*0.24-0.11), -1, -0.37),
					0.23 if i == 0 else 0.175, 0.02, 1.32, bend_axis=(1, 0, 0)), "Chest")
		# Stagger the two arcades. Cast from the open mouth into each gum.
		for up, lengths in [(1, [35, 48, 37, 58, 42, 33, 52, 39, 31]), (-1, [28, 38, 26, 43, 32, 39, 31])]:
			for i, length in enumerate(lengths):
				y = -1.181 - i*0.032 - (0.016 if up < 0 else 0)
				x = (0.071 if up > 0 else 0.051) - max(0, i-6)*0.022
				p = hit((s*x, y, 1.085 + (y+1.296)*0.15), (0, 0, up))
				root = p + Vector((0, 0, up*0.008))
				put(ckit.tube("Fang", [root, p+Vector((0, 0.001, -up*0.012)),
						p+Vector((0, 0.009, -up*length/1000))], [0.016, 0.011, 0.0006], 6), "Head")
		for y, z, r in [(-1.118, 1.1, 10), (-1.087, 1.128, 12), (-1.066, 1.087, 14),
				(-1.032, 1.119, 18), (-1.002, 1.157, 10), (-0.99, 1.091, 11),
				(-1.046, 1.158, 11), (-0.903, 1.125, 15), (-0.891, 1.087, 9),
				(-0.824, 1.117, 12), (-0.798, 1.077, 8)]:
			p = hit((s*0.4, y, z), (-s, 0, 0))
			put(ckit.sphere("Pore", p, r/1000, 12, (0.52, 1, 0.91)),
					"Head" if y < -0.94 else "Neck", "glow_soft")

	# Faceted stone, with six separate bone lips rooted around it.
	n = Vector((0.81, -0.56, 0.18)).normalized()
	center = hit(Vector((0.21, -0.809, 1.198)) + n*0.3, -n)
	u = n.cross(Vector((0, 0, 1))).normalized()
	v = u.cross(n)
	gem = ckit.tube("Relic", [center+n*t for t in (-0.045, 0.022, 0.043, 0.052)],
			[0.044, 0.064, 0.044, 0.015], 10 if ckit.LOW else 6)
	for face in gem.data.polygons:
		face.use_smooth = False
	put(gem, "Neck", "ice")
	for i in range(6):
		a = (i+0.5)*tau/6
		d = u*cos(a) + v*sin(a)
		p = center+d*0.067
		put(ckit.tube("Setting", [center+d*0.036-n*0.058, p+n*0.014, p+n*0.039-d*0.009], [0.024, 0.025, 0.008], 6), "Neck")

	for i, length in enumerate([65, 84, 46, 92, 109, 73, 146, 112, 61, 95, 78, 51, 74, 54, 41]):
		y = {3: -0.69, 4: -0.585}.get(i, -1.03 + i*0.098)
		p = hit((0, y, 1.7), (0, 0, -1))
		bone = "Head" if i == 0 else "Neck" if i < 3 else "Chest" if i < 4 else "Torso" if i < 13 else "Body"
		t = length/1000
		put(ckit.tube("Crest", [p-Vector((0, 0.005, 0.039)), p+Vector((0, t*0.17, t*0.4)),
				p+Vector((0, t*0.61, t*0.83))], [0.036, 0.026, 0.017 if i in (2, 8, 11) else 0.001], 8), bone)

	for s in (1, -1):
		for i, y in enumerate([-0.58, -0.51, -0.45, -0.36, -0.3, -0.14, -0.08, 0.01, 0.19, 0.26, 0.47]):
			x = s*(0.046 + (i*7+s)%5*0.022 if i else 0.052)
			p, normal, _, _ = tree.ray_cast((x, y, 1.7), (0, 0, -1))
			# Flatten the tuft along the surface normal.
			r = 0.045 + (i%3)*0.012
			along = normal.cross(Vector((1, 0, 0))).normalized()
			tuft = ckit.tube("Lichen", [p-along*r, p, p+along*r*1.36], [r*0.64, r, r*0.48], 7)
			for vert in tuft.data.vertices:
				vert.co -= normal * (0.64 * (vert.co-p).dot(normal))
			tuft.data.update()
			put(tuft, "Torso" if i < 8 else "Body", "moss")
		for y, z, width in [(-0.26, 1.18, 0.28), (0.53+s*0.06, 1.024, 0.175), (0.72, 0.981, 0.143)]:
			p = hit((s*0.45, y, z), (-s, 0, 0))
			put(ckit.tube("Drape", [p, (s*width, y+0.028, z-0.103),
					(s*width, y+0.05, z-0.258), (s*(width-0.025), y+0.07, z-0.34-s*0.04)],
					[0.014, 0.009, 0.005, 0.001], 5), "Torso" if y < 0 else "Body", "moss")
	return parts
