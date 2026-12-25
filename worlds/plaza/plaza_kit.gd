extends RefCounted
## The Concourse's pieces, built in code and view only: the bronze lamp, the
## lit trees, the timber benches, the climbing plants and the fountain. Every
## mesh wears one shared material (`material`, `concourse_prop.gdshader`)
## whose vertices say what each face is made of, so a piece is one mesh and
## one draw, and every copy of it is drawn with the first. Trees and plant
## panels have a light version for the distance (`place`). What stands where
## and what is solid is the map's business (`map.gd`).

const PROP_SHADER := preload("res://assets/shaders/concourse_prop.gdshader")

const STONE := Color(0.70, 0.625, 0.525, 0.0)
const BRONZE := Color(0.50, 0.40, 0.235, 1.0)
const TIMBER := Color(0.55, 0.34, 0.20, 0.0)
const BARK := Color(0.27, 0.21, 0.17, 0.0)
const SOIL := Color(0.13, 0.10, 0.08, 0.0)
const FROST := Color(1.0, 0.92, 0.78, 0.0)
const LEAF := Color(0.33, 0.50, 0.24, 0.0)
const WATER := Color(0.45, 0.72, 0.85, 0.3)

## Where a tree or a plant panel hands over to its light version, metres.
const NEAR := 42.0

const KINDS: Array[String] = ["lamp", "tree_a", "tree_a_far", "tree_b", "tree_b_far", "bench", "bed", "fountain", "trough", "vines",
		"plants", "plants_far"]

## Built once and shared by every copy, and by the next visit.
static var _meshes := {}
static var _shapes := {}
static var _shapes_lock := Mutex.new()
static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = PROP_SHADER
	return _mat


## Collects faces: position, normal, colour, and [sway, glow].
class Shape:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()

	func vertex(at: Vector3, normal: Vector3, color: Color, uv := Vector2.ZERO) -> int:
		verts.append(at)
		norms.append(normal)
		colors.append(color)
		uvs.append(uv)
		return verts.size() - 1

	func quad(a: int, b: int, c: int, d: int) -> void:
		index.append_array([a, b, c, a, c, d])

	func box(size: Vector3, at: Vector3, color: Color, glow := 0.0, turn := Basis.IDENTITY) -> void:
		var h := size * 0.5
		for axis in 3:
			for s: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = s
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = s
				var v := Vector3.ZERO
				v[(axis + 2) % 3] = 1.0
				var ids: Array[int] = []
				for c: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
					ids.append(vertex(at + turn * ((n + u * c.x + v * c.y) * h), turn * n, color, Vector2(0, glow)))
				quad(ids[0], ids[1], ids[2], ids[3])

	## A turned shape: `profile` is [radius, height] from the bottom up.
	## `flutes` grooves run up it.
	func lathe(profile: Array, segments: int, color: Color, glow := 0.0, at := Vector3.ZERO, flutes := 0) -> void:
		for k in profile.size() - 1:
			var p0: Array = profile[k]
			var p1: Array = profile[k + 1]
			var slope := Vector2(float(p1[1]) - float(p0[1]), float(p0[0]) - float(p1[0])).normalized()
			var start := verts.size()
			for i in segments + 1:
				var a := TAU * i / segments
				var out := Vector3(sin(a), 0, cos(a))
				var groove := 1.0
				if flutes > 0:
					groove = 0.86 + 0.14 * absf(cos(a * flutes * 0.5))
				var n := (out * slope.x + Vector3.UP * slope.y).normalized()
				vertex(at + out * float(p0[0]) * groove + Vector3.UP * float(p0[1]), n, color, Vector2(0, glow))
				vertex(at + out * float(p1[0]) * groove + Vector3.UP * float(p1[1]), n, color, Vector2(0, glow))
			for i in segments:
				var o := start + i * 2
				quad(o, o + 1, o + 3, o + 2)

	## A tapering limb from `a` to `b`.
	func limb(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, color: Color) -> void:
		var along := (b - a).normalized()
		var x := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.FORWARD).normalized()
		var y := along.cross(x)
		var start := verts.size()
		for i in sides + 1:
			var t := TAU * i / sides
			var out := x * cos(t) + y * sin(t)
			vertex(a + out * r0, out, color)
			vertex(b + out * r1, out, color)
		for i in sides:
			var o := start + i * 2
			quad(o, o + 1, o + 3, o + 2)

	## One leaf: a folded diamond lying along `dir`, lit as if it faced `normal`.
	func leaf(at: Vector3, dir: Vector3, side: Vector3, normal: Vector3, length: float, wide: float,
			color: Color, sway: float, glow := 0.0) -> void:
		var uv := Vector2(maxf(sway, 0.001), glow)
		quad(vertex(at, normal, color.darkened(0.25), uv),
				vertex(at + dir * length * 0.45 + side * wide * 0.5, normal, color, uv),
				vertex(at + dir * length, normal, color.lightened(0.06), uv),
				vertex(at + dir * length * 0.45 - side * wide * 0.5, normal, color, uv))

	## A small lit bulb.
	func bulb(at: Vector3, radius: float) -> void:
		var tips: Array[int] = []
		for n: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD]:
			tips.append(vertex(at + n * radius, n, FROST, Vector2(0, 0.6)))
		for i in 4:
			index.append_array([tips[0], tips[2 + i], tips[2 + (i + 1) % 4], tips[1], tips[2 + (i + 1) % 4], tips[2 + i]])

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = index
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		MeshArrays.keep(out, 0, arrays)
		return out


## The piece called `kind`, built the first time it is asked for.
static func piece(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		_meshes[kind] = _shape(kind).mesh()
	return _meshes[kind]


## Works every piece out ahead of the first visit (`WorldDef.prepare_map`), on
## any thread: some 80 ms of leaves and turned stone.
static func prepare() -> void:
	for kind in KINDS:
		_shape(kind)


static func _shape(kind: String) -> Shape:
	_shapes_lock.lock()
	if not _shapes.has(kind):
		var made: Shape
		match kind:
			"lamp": made = _lamp()
			"tree_a": made = _tree(3, true)
			"tree_a_far": made = _tree(3, false)
			"tree_b": made = _tree(11, true)
			"tree_b_far": made = _tree(11, false)
			"bench": made = _bench()
			"bed": made = _bed()
			"fountain": made = _fountain()
			"trough": made = _trough()
			"vines": made = _vines()
			"plants": made = _plants(true)
			"plants_far": made = _plants(false)
		_shapes[kind] = made
	var shape: Shape = _shapes[kind]
	_shapes_lock.unlock()
	return shape


## Stands copies of `kind` under `art`. A kind with a light version
## ("<kind>_far") swaps to it past `NEAR`, and is drawn to `reach` metres
## (0: as far as its size allows, `Look._limit_draw_distance`).
static func place(art: Node3D, kind: String, places: Array[Transform3D], far := false, reach := 0.0) -> void:
	for at in places:
		var near := _node(piece(kind), at)
		art.add_child(near)
		if not far:
			continue
		var light := _node(piece(kind + "_far"), at)
		art.add_child(light)
		# Its own distances: the detail setting must never leave a gap.
		near.set_meta(Look.OWN_LODS, true)
		light.set_meta(Look.OWN_LODS, true)
		near.visibility_range_end = NEAR
		light.visibility_range_begin = NEAR
		light.visibility_range_end = reach


static func _node(mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.transform = at
	return node


## A slim fluted bronze post carrying three stacked discs of frosted glass.
static func _lamp() -> Shape:
	var s := Shape.new()
	s.lathe([[0.0, 0.0], [0.21, 0.0], [0.21, 0.1], [0.17, 0.14], [0.15, 0.42], [0.11, 0.5]], 16, BRONZE)
	s.lathe([[0.095, 0.5], [0.07, 4.0]], 32, BRONZE, 0.0, Vector3.ZERO, 8)
	s.lathe([[0.07, 4.0], [0.13, 4.08], [0.13, 4.14], [0.05, 4.16], [0.05, 4.78], [0.12, 4.8], [0.0, 4.9]], 12, BRONZE)
	for disc: Array in [[4.2, 0.27], [4.38, 0.52], [4.56, 0.36]]:
		var y: float = disc[0]
		var r: float = disc[1]
		s.lathe([[0.05, y], [r * 0.9, y + 0.02], [r, y + 0.06], [r * 0.9, y + 0.1], [0.05, y + 0.13]], 24, FROST, 0.75)
		s.lathe([[r - 0.01, y + 0.045], [r + 0.015, y + 0.06], [r - 0.01, y + 0.075]], 24, BRONZE)
	return s


## A round stone planter and a tree out of it: a leaning trunk, limbs, and
## wide flat layers of leaves with small warm lights hung among them, all
## of the leaf over head height.
static func _tree(shape_seed: int, near: bool) -> Shape:
	var rng := RandomNumberGenerator.new()
	rng.seed = shape_seed
	var s := Shape.new()
	var sides := 20 if near else 10
	s.lathe([[0.66, 0.0], [0.72, 0.06], [0.8, 0.46], [0.8, 0.55], [0.68, 0.55], [0.66, 0.46]], sides, STONE)
	s.lathe([[0.735, 0.07], [0.76, 0.1], [0.755, 0.13]], sides, BRONZE)
	s.lathe([[0.67, 0.47], [0.0, 0.52]], sides, SOIL)
	var fork := Vector3(rng.randf_range(-0.15, 0.15), 2.5, rng.randf_range(-0.15, 0.15))
	var knee := Vector3(-fork.x, 1.4, -fork.z)
	var round_limb := 7 if near else 4
	s.limb(Vector3(0, 0.45, 0), knee, 0.16, 0.12, round_limb, BARK)
	s.limb(knee, fork, 0.12, 0.1, round_limb, BARK)
	# The layers: a crown and six wide ones round it, stepping down.
	var pads: Array = [[Vector3(fork.x * 0.5, 4.95, fork.z * 0.5), 1.7, 0.95]]
	var turn := rng.randf() * TAU
	for k in 6:
		var a := turn + TAU * k / 6.0 + rng.randf_range(-0.25, 0.25)
		var out := rng.randf_range(1.25, 1.75)
		pads.append([Vector3(sin(a) * out, rng.randf_range(3.75, 4.4), cos(a) * out), rng.randf_range(1.15, 1.45), 0.7])
	for pad: Array in pads:
		var c: Vector3 = pad[0]
		var r: float = pad[1]
		var tall: float = pad[2]
		s.limb(fork, c - Vector3(0, tall * 0.3, 0), 0.075, 0.03, round_limb - 1 if near else 3, BARK)
		# A dark heart, so the sky never shows through as confetti.
		var heart := LEAF.darkened(0.3)
		var from := s.verts.size()
		s.lathe([[0.0, -tall * 0.5], [r * 0.45, -tall * 0.36], [r * 0.66, 0.0], [r * 0.48, tall * 0.45], [0.0, tall * 0.65]],
				9 if near else 7, heart, 0.0, c)
		for i in range(from, s.verts.size()):
			s.uvs[i] = Vector2(0.008, 0.0)
		var count := int((300 if near else 44) * r / 1.25)
		var size := 1.0 if near else 2.1
		for i in count:
			# Spread evenly over the layer's round, more on top than under.
			var up := 1.0 - 1.85 * (i + 0.5) / count
			var a := i * 2.39996
			var flat := sqrt(maxf(1.0 - up * up, 0.0))
			var n := Vector3(sin(a) * flat, up, cos(a) * flat)
			var at := c + Vector3(n.x * r, n.y * tall, n.z * r) * rng.randf_range(0.78, 1.04)
			var dir := (Vector3(n.x, 0.25 * up - 0.2, n.z) + Vector3(rng.randf_range(-0.7, 0.7),
					rng.randf_range(-0.25, 0.25), rng.randf_range(-0.7, 0.7))).normalized()
			var side := dir.cross((n + Vector3(0.01, 0.6, 0.0)).normalized()).normalized()
			var tone := LEAF.lightened(rng.randf_range(0.0, 0.14)) if up > 0.0 else LEAF.darkened(rng.randf_range(0.1, 0.35))
			# The lights in the branches warm the leaves over them.
			var warm := 0.03 * maxf(0.0, 0.6 - up) if near else 0.02 * maxf(0.0, 0.5 - up)
			s.leaf(at, dir, side, (n + Vector3.UP * 0.35).normalized(), rng.randf_range(0.2, 0.32) * size,
					rng.randf_range(0.12, 0.18) * size, tone, 0.018, warm)
		for i in 14 if near else 4:
			var a := rng.randf() * TAU
			var up := rng.randf_range(-0.95, 0.25)
			var out := r * sqrt(1.0 - up * up) * 1.07
			s.bulb(c + Vector3(sin(a) * out, up * tall * 1.07, cos(a) * out), 0.038 if near else 0.08)
	return s


## A bench: two stone ends, a timber seat and back (`map.gd _bench` makes
## the same shape solid).
static func _bench() -> Shape:
	var s := Shape.new()
	for x: float in [-1.2, 1.2]:
		s.box(Vector3(0.2, 0.42, 0.78), Vector3(x, 0.21, -0.05), STONE)
		s.box(Vector3(0.22, 0.04, 0.8), Vector3(x, 0.06, -0.05), BRONZE)
		s.box(Vector3(0.08, 0.62, 0.08), Vector3(x, 0.72, -0.4), BRONZE)
	for k in 6:
		s.box(Vector3(3.0, 0.06, 0.115), Vector3(0, 0.465, -0.34 + 0.135 * k), TIMBER.darkened(0.08 * (k % 3)))
	for k in 3:
		s.box(Vector3(3.0, 0.11, 0.05), Vector3(0, 0.66 + 0.15 * k, -0.44), TIMBER.darkened(0.08 * ((k + 1) % 3)))
	s.box(Vector3(2.2, 0.02, 0.03), Vector3(0, 0.425, 0.3), FROST, 0.5)
	return s


## Loose grasses and ferns filling a round-ended bed 3.8 m by 0.85, its soil
## at half a metre: a planter bench's (`plaza_dress.gd seats`), and the
## trough's by the fountain.
static func _bed() -> Shape:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var s := Shape.new()
	s.box(Vector3(3.5, 0.02, 0.8), Vector3(0, 0.505, 0), SOIL)
	for k in 7:
		# A fern: fronds arching out, leaflets down both sides of each.
		var foot := Vector3(-1.6 + 3.2 * (k + 0.5) / 7.0 + rng.randf_range(-0.1, 0.1), 0.5, rng.randf_range(-0.15, 0.15))
		var fronds := 8
		var tone := LEAF.lightened(rng.randf_range(0.0, 0.1))
		for f in fronds:
			var a := TAU * f / fronds + rng.randf_range(-0.3, 0.3)
			var out := Vector3(sin(a), 0, cos(a))
			var side := out.cross(Vector3.UP)
			var long := rng.randf_range(0.42, 0.66) * (1.0 - 0.3 * absf(out.z))
			for i in 8:
				var t := (i + 0.6) / 8.0
				var at := foot + out * long * t + Vector3.UP * (0.5 * sin(t * 2.3) * long)
				for left: float in [-1.0, 1.0]:
					s.leaf(at, (side * left + out * 0.55 + Vector3.UP * (0.2 - 0.6 * t)).normalized(), out,
							(Vector3.UP + out * 0.4).normalized(), 0.17 * (1.15 - t), 0.075, tone.darkened(0.25 * (1.0 - t)),
							0.006 * t)
	for k in 90:
		# Grass between them, taller and paler.
		var foot := Vector3(rng.randf_range(-1.75, 1.75), 0.5, rng.randf_range(-0.32, 0.32))
		var lean := Vector3(rng.randf_range(-0.5, 0.5), 1.0, rng.randf_range(-0.5, 0.5)).normalized()
		var a := rng.randf() * TAU
		s.leaf(foot, lean, Vector3(cos(a), 0, sin(a)), Vector3(lean.x, 0.8, lean.z).normalized(),
				rng.randf_range(0.35, 0.75), 0.035, LEAF.lerp(Color(0.62, 0.56, 0.32, 0.0), rng.randf_range(0.1, 0.8)), 0.02)
	return s


## The fountain: a stone basin with a bronze lip, and two bowls on a fluted
## stem over it (`map.gd _build_fountain` makes the same shape solid).
static func _fountain() -> Shape:
	var s := Shape.new()
	s.lathe([[4.98, 0.0], [4.98, 0.1], [4.8, 0.16], [4.76, 0.42], [4.88, 0.47]], 64, STONE)
	s.lathe([[4.88, 0.47], [4.9, 0.5], [4.9, 0.55], [4.3, 0.55], [4.3, 0.5]], 64, BRONZE)
	s.lathe([[4.3, 0.5], [4.34, 0.3]], 64, STONE)
	s.lathe([[4.99, 0.1], [5.0, 0.125], [4.96, 0.15]], 64, BRONZE)
	s.lathe([[0.95, 0.3], [0.95, 0.62], [0.72, 0.7], [0.5, 0.78]], 24, STONE)
	s.lathe([[0.46, 0.78], [0.38, 1.2], [0.46, 1.28]], 40, STONE, 0.0, Vector3.ZERO, 10)
	s.lathe([[0.46, 1.28], [1.0, 1.36], [1.42, 1.56]], 40, STONE)
	s.lathe([[1.42, 1.56], [1.47, 1.58], [1.45, 1.63], [1.36, 1.6]], 40, BRONZE)
	s.lathe([[1.38, 1.585], [0.0, 1.6]], 40, WATER, 0.12)
	s.lathe([[0.2, 1.58], [0.14, 2.5], [0.2, 2.6]], 32, STONE, 0.0, Vector3.ZERO, 8)
	s.lathe([[0.2, 2.6], [0.45, 2.66], [0.66, 2.8]], 28, STONE)
	s.lathe([[0.66, 2.8], [0.7, 2.82], [0.68, 2.86], [0.62, 2.84]], 28, BRONZE)
	s.lathe([[0.63, 2.83], [0.0, 2.84]], 28, WATER, 0.12)
	s.lathe([[0.09, 2.8], [0.07, 3.2], [0.12, 3.26], [0.0, 3.4]], 12, BRONZE)
	return s


## The long stone planter east of the fountain: 1.6 m by 9.
static func _trough() -> Shape:
	var s := Shape.new()
	s.box(Vector3(1.6, 0.66, 9.0), Vector3(0, 0.33, 0), STONE)
	s.box(Vector3(1.64, 0.04, 9.04), Vector3(0, 0.08, 0), BRONZE)
	s.box(Vector3(1.66, 0.06, 9.06), Vector3(0, 0.68, 0), BRONZE)
	s.box(Vector3(1.4, 0.02, 8.8), Vector3(0, 0.71, 0), SOIL)
	return s


## Four metres of vines hanging from an edge at y = 0, out along +Z.
static func _vines() -> Shape:
	var rng := RandomNumberGenerator.new()
	rng.seed = 29
	var s := Shape.new()
	for k in 30:
		var x := -2.0 + 4.0 * (k + rng.randf()) / 30.0
		var long := 0.35 + 1.9 * pow(rng.randf(), 1.8)
		var count := int(long / 0.2) + 2
		for i in count:
			var t := float(i) / count
			var at := Vector3(x + sin(t * 4.0 + k) * 0.06, 0.12 - t * long, 0.05 + 0.08 * sin(k * 2.1 + t * 3.0))
			var left := 1.0 if i % 2 == 0 else -1.0
			var dir := Vector3(left * rng.randf_range(0.3, 0.9), -0.8, rng.randf_range(0.1, 0.5)).normalized()
			s.leaf(at, dir, dir.cross(Vector3.BACK).normalized(), Vector3(left * 0.3, 0.35, 0.9).normalized(),
					rng.randf_range(0.24, 0.36) * (1.15 - 0.5 * t), rng.randf_range(0.15, 0.22),
					LEAF.lightened(rng.randf_range(0.0, 0.12)).darkened(0.2 * t), 0.004 + 0.02 * t)
	return s


## A panel of climbing plants a metre wide and 12.8 m tall, standing on
## y = 0 and facing +Z, lit from its foot like the stone beside it.
static func _plants(near: bool) -> Shape:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var s := Shape.new()
	s.box(Vector3(1.0, 12.8, 0.06), Vector3(0, 6.4, 0.0), LEAF.darkened(0.72 if near else 0.5))
	var count := 620 if near else 130
	var size := 1.0 if near else 2.0
	for i in count:
		var x := fposmod(i * 0.61803, 1.0) - 0.5
		var y := 12.7 * (i + 0.5) / count
		var tilt := Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.2, 0.5), 1.0).normalized()
		var dir := Vector3(rng.randf_range(-0.8, 0.8), -1.0, rng.randf_range(0.1, 0.5)).normalized()
		var tone := LEAF.darkened(0.3) if rng.randf() < 0.35 else LEAF.lightened(rng.randf_range(0.0, 0.12))
		s.leaf(Vector3(x * 0.94, y + 0.1, rng.randf_range(0.04, 0.13)), dir, dir.cross(tilt).normalized(), tilt,
				rng.randf_range(0.24, 0.38) * size, rng.randf_range(0.17, 0.25) * size, tone, 0.004,
				0.09 * exp(-y / 1.7))
	return s
