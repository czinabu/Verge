extends RefCounted
## Ashfront's "buried front" dressing (Caleb's pick, 22 Dec: look A with look
## B's iron gate): an army dug in for years with the ash forever burying it.
## The gate outposts' iron gates, blast walls and sandbags, the ash drifted
## against whatever stands, the trail worn from each gate, and the Works'
## boarded windows and patched walls. View only: the map's plain boxes stay
## the collision, and nothing here stands out from the solid under it by
## more than `kit_dress.gd`'s SKIN, except loose ash and litter lower than a
## step. Everything is merged by material (`KitMesh`), so a whole outpost is
## a handful of draws. Called from the map's dressing, only where `Look` is on.

## How high ash lies against a wall, and how far out it runs (m).
const DRIFT_HIGH := 0.34
## The gate posts and beam, as `map.gd _build_outpost` stands them.
const POST_APART := 4.6
const BEAM := Vector3(10.2, 0.8, 1.0)
## The sign plate hung under the beam.
const SIGN := Vector3(5.8, 1.35, 0.14)
const SIGN_DROP := 1.35
## The chains hang between the sign and the posts, their hooks over head
## height, so nobody walks into one.
const CHAIN_AT := 3.5
const CHAIN_LINKS := 9
const LINK_PITCH := 0.25
## A blast wall's half thickness, foot up to top, over its 0.8 m box.
const WALL_SHAPE := [Vector2(0.66, -1.0), Vector2(0.66, 0.35), Vector2(0.42, 0.85), Vector2(0.34, 2.4)]
const WALL_SECTIONS := 3


# --- The gate ---------------------------------------------------------------------

## One riveted iron post, its foot on the ground at `foot`, turned by `turn`
## (z along the way through the gate), `top` metres tall.
static func gate_post(kit: KitMesh, foot: Vector3, turn: Basis, top: float) -> void:
	var at := Transform3D(turn, foot)
	kit.add_box("iron", Vector3(0.7, top + 0.8, 0.7), at * Transform3D(Basis(), Vector3(0, (top - 0.8) * 0.5, 0)))
	# Angle irons up the corners and batten plates across, with rivets.
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			kit.add_box("iron", Vector3(0.24, top + 0.6, 0.24), at * Transform3D(Basis(), Vector3(sx * 0.4, (top - 0.6) * 0.5, sz * 0.4)))
	var rows := int((top - 1.6) / 0.42)
	for k in rows:
		var y := 1.5 + k * 0.42
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				_rivet(kit, at * Vector3(sx * 0.4, y, sz * 0.53))
				_rivet(kit, at * Vector3(sx * 0.53, y, sz * 0.4))
		if k % 4 == 1:
			kit.add_box("iron", Vector3(0.98, 0.3, 0.98), at * Transform3D(Basis(), Vector3(0, y + 0.21, 0)))
	# The footing: a plinth, a shoe and gussets up each face.
	kit.add_box("iron", Vector3(1.56, 1.0, 1.56), at * Transform3D(Basis(), Vector3(0, -0.22, 0)))
	kit.add_box("iron", Vector3(1.2, 0.9, 1.2), at * Transform3D(Basis(), Vector3(0, 0.55, 0)))
	for k in 4:
		var side := at * Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3.ZERO)
		for sx: float in [-0.38, 0.38]:
			_gusset(kit, side * Transform3D(Basis(), Vector3(sx, 0.28, 0.48)), 0.28, 1.15, 0.08)
	# The cap, and a caged lamp on it.
	kit.add_box("iron", Vector3(1.24, 0.55, 1.24), at * Transform3D(Basis(), Vector3(0, top - 0.2, 0)))
	kit.add_box("iron", Vector3(0.7, 0.14, 0.7), at * Transform3D(Basis(), Vector3(0, top + 0.12, 0)))
	var lens := CylinderMesh.new()
	lens.top_radius = 0.2
	lens.bottom_radius = 0.24
	lens.height = 0.6
	lens.radial_segments = 10
	lens.rings = 1
	kit.add_mesh("glow", lens, 0, at * Transform3D(Basis(), Vector3(0, top + 0.5, 0)))
	for k in 6:
		var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 6.0) * 0.3
		kit.add_box("iron", Vector3(0.05, 0.72, 0.05), at * Transform3D(Basis(), out + Vector3(0, top + 0.52, 0)))
	for y: float in [0.36, 0.68]:
		_ring(kit, at * Transform3D(Basis(), Vector3(0, top + y, 0)), 0.28, 0.33)
	kit.add_box("iron", Vector3(0.5, 0.08, 0.5), at * Transform3D(Basis(), Vector3(0, top + 0.9, 0)))


## The riveted beam over the gate, the sign's plate hung under it and a chain
## with a ladle hook either side. `mid` is the beam box's middle.
static func gate_beam(kit: KitMesh, mid: Vector3, turn: Basis) -> void:
	var at := Transform3D(turn, mid)
	var half := BEAM * 0.5
	kit.add_box("iron", Vector3(BEAM.x, 0.12, BEAM.z), at * Transform3D(Basis(), Vector3(0, half.y - 0.06, 0)))
	kit.add_box("iron", Vector3(BEAM.x, 0.12, BEAM.z), at * Transform3D(Basis(), Vector3(0, -half.y + 0.06, 0)))
	kit.add_box("iron", Vector3(BEAM.x, BEAM.y - 0.2, 0.5), at)
	var ribs := 8
	for k in ribs + 1:
		var x := lerpf(-half.x + 1.1, half.x - 1.1, float(k) / ribs)
		kit.add_box("iron", Vector3(0.09, BEAM.y - 0.2, 0.92), at * Transform3D(Basis(), Vector3(x, 0, 0)))
	for k in 22:
		var x := lerpf(-half.x + 0.9, half.x - 0.9, k / 21.0)
		for sz: float in [-1.0, 1.0]:
			_rivet(kit, at * Vector3(x, half.y - 0.06, sz * (half.z + 0.01)))
			_rivet(kit, at * Vector3(x, -half.y + 0.06, sz * (half.z + 0.01)))
	# The sign: an iron plate in a lit green edge, on two hangers.
	var board := at * Transform3D(Basis(), Vector3(0, -SIGN_DROP, 0))
	kit.add_box("iron", SIGN, board)
	for y: float in [-1.0, 1.0]:
		kit.add_box("glow", Vector3(SIGN.x - 0.1, 0.045, SIGN.z + 0.05), board * Transform3D(Basis(), Vector3(0, y * (SIGN.y * 0.5 - 0.07), 0)))
	for x: float in [-1.0, 1.0]:
		kit.add_box("glow", Vector3(0.045, SIGN.y - 0.14, SIGN.z + 0.05), board * Transform3D(Basis(), Vector3(x * (SIGN.x * 0.5 - 0.07), 0, 0)))
		kit.add_box("iron", Vector3(0.22, 0.75, 0.2), at * Transform3D(Basis(), Vector3(x * 2.3, -half.y - 0.12, 0)))
		# A collar round the beam, the chain and its hook.
		var hang := x * CHAIN_AT
		kit.add_box("iron", Vector3(0.3, BEAM.y + 0.16, BEAM.z + 0.12), at * Transform3D(Basis(), Vector3(hang, 0, 0)))
		for link in CHAIN_LINKS:
			var y := -half.y - 0.2 - link * LINK_PITCH
			_link(kit, at * Transform3D(Basis(Vector3.UP, PI * 0.5 * (link % 2)), Vector3(hang, y, 0)))
		_hook(kit, at * Transform3D(Basis(Vector3.UP, 0.35 * x), Vector3(hang, -half.y - 0.2 - CHAIN_LINKS * LINK_PITCH, 0)))


## How far under the beam's middle the hooks reach (m).
static func hook_reach() -> float:
	return BEAM.y * 0.5 + 0.2 + CHAIN_LINKS * LINK_PITCH + 0.85


static func _rivet(kit: KitMesh, at: Vector3) -> void:
	if _rivet_mesh == null:
		_rivet_mesh = SphereMesh.new()
		_rivet_mesh.radius = 0.045
		_rivet_mesh.height = 0.09
		_rivet_mesh.radial_segments = 5
		_rivet_mesh.rings = 2
	kit.add_mesh("iron", _rivet_mesh, 0, Transform3D(Basis(), at))


static var _rivet_mesh: SphereMesh
static var _link_mesh: TorusMesh
static var _bag_mesh: ArrayMesh


static func _link(kit: KitMesh, at: Transform3D) -> void:
	if _link_mesh == null:
		_link_mesh = TorusMesh.new()
		_link_mesh.inner_radius = 0.07
		_link_mesh.outer_radius = 0.13
		_link_mesh.rings = 10
		_link_mesh.ring_segments = 5
	# Stood on edge and drawn out into a link.
	kit.add_mesh("iron", _link_mesh, 0, at * Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(1.0, 1.55, 1.0)), Vector3.ZERO))


## A foundry's ladle hook, its eye at `at`.
static func _hook(kit: KitMesh, at: Transform3D) -> void:
	kit.add_box("iron", Vector3(0.2, 0.26, 0.14), at * Transform3D(Basis(), Vector3(0, -0.08, 0)))
	var points := PackedVector3Array([Vector3(0, -0.15, 0), Vector3(0, -0.36, 0)])
	for k in 9:
		var a := deg_to_rad(80.0 - k * 32.0)
		points.append(Vector3(cos(a) * 0.23 - 0.02, -0.6 + sin(a) * 0.23, 0))
	tube(kit, "iron", points, 0.06, 5, at)


## A flat ring of plate, for a lamp's cage.
static func _ring(kit: KitMesh, at: Transform3D, inner: float, outer: float) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 12
	torus.ring_segments = 4
	kit.add_mesh("iron", torus, 0, at)


## A triangular stiffener standing out along z from `at`, `out` deep at its
## foot, `high` tall and `thick` across.
static func _gusset(kit: KitMesh, at: Transform3D, out: float, high: float, thick: float) -> void:
	var prism := PrismMesh.new()
	prism.size = Vector3(out, high, thick)
	prism.left_to_right = 0.0
	kit.add_mesh("iron", prism, 0, at * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, high * 0.5, out * 0.5)))


## A bent tube through `points` (in `at`'s space): cable, rebar, a hook.
static func tube(kit: KitMesh, key: String, points: PackedVector3Array, radius: float, sides: int, at := Transform3D.IDENTITY) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in points.size():
		var along := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(along)
		for s in sides:
			var a := TAU * s / sides
			var n := side * cos(a) + up * sin(a)
			verts.append(at * (points[i] + n * radius))
			normals.append((at.basis * n).normalized())
	for i in points.size() - 1:
		for s in sides:
			var a := i * sides + s
			var b := i * sides + (s + 1) % sides
			_quad(verts, normals, indices, a, b, b + sides, a + sides)
	kit.add_arrays(key, verts, normals, indices)


## Two triangles over four of `verts`, wound to face the way their normals do.
static func _quad(verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, c: int, d: int) -> void:
	for tri: Array in [[a, b, c], [a, c, d]]:
		var p: Vector3 = verts[tri[0]]
		if (verts[tri[1]] - p).cross(verts[tri[2]] - p).dot(normals[tri[0]] + normals[tri[1]] + normals[tri[2]]) > 0.0:
			indices.append_array([tri[0], tri[2], tri[1]])
		else:
			indices.append_array([tri[0], tri[1], tri[2]])


# --- Walls and sandbags -----------------------------------------------------------

## A yard wall as cast blast-wall sections over its box: `foot` its bottom
## middle on the ground, `turn` its frame (x along it), `length` metres.
## Sandbags lie along the top, and now and then a sheet patches a hole.
static func blast_wall(kit: KitMesh, foot: Vector3, turn: Basis, length: float, rng: RandomNumberGenerator) -> void:
	var wide := length / WALL_SECTIONS
	for k in WALL_SECTIONS:
		var x := -length * 0.5 + (k + 0.5) * wide
		var tip := Basis(Vector3.RIGHT, rng.randf_range(-0.015, 0.015))
		var at := Transform3D(turn, foot) * Transform3D(tip, Vector3(x, rng.randf_range(-0.06, 0.02), 0))
		_section(kit, at, wide - rng.randf_range(0.03, 0.08))
		# Lifting slots, and a corrugated patch bolted over some faces.
		for sz: float in [-1.0, 1.0]:
			if rng.randf() < 0.3:
				var sheet := Vector3(rng.randf_range(0.8, 1.3), rng.randf_range(0.8, 1.15), 0.05)
				var lean := Basis(Vector3.BACK, rng.randf_range(-0.05, 0.05))
				kit.add_box("sheet", sheet, at * Transform3D(lean, Vector3(rng.randf_range(-0.4, 0.4), 1.6, sz * 0.42)))
	sandbags(kit, Transform3D(turn, foot + Vector3(0, WALL_SHAPE[-1].y, 0)), length - 0.3, 1, rng, 0.75)


static func _section(kit: KitMesh, at: Transform3D, wide: float) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var add := func(points: Array, out: Vector3) -> void:
		var first := verts.size()
		for p: Vector3 in points:
			verts.append(at * p)
			normals.append((at.basis * out).normalized())
		_quad(verts, normals, indices, first, first + 1, first + 2, first + 3)
	var hx := wide * 0.5
	for k in WALL_SHAPE.size() - 1:
		var a: Vector2 = WALL_SHAPE[k]
		var b: Vector2 = WALL_SHAPE[k + 1]
		for sz: float in [-1.0, 1.0]:
			add.call([Vector3(-hx, a.y, sz * a.x), Vector3(hx, a.y, sz * a.x), Vector3(hx, b.y, sz * b.x), Vector3(-hx, b.y, sz * b.x)],
					Vector3(0, a.x - b.x, sz * (b.y - a.y)))
		for sx: float in [-1.0, 1.0]:
			add.call([Vector3(sx * hx, a.y, -a.x), Vector3(sx * hx, a.y, a.x), Vector3(sx * hx, b.y, b.x), Vector3(sx * hx, b.y, -b.x)],
					Vector3(sx, 0, 0))
	var top: Vector2 = WALL_SHAPE[-1]
	add.call([Vector3(-hx, top.y, -top.x), Vector3(hx, top.y, -top.x), Vector3(hx, top.y, top.x), Vector3(-hx, top.y, top.x)], Vector3.UP)
	kit.add_arrays("concrete", verts, normals, indices)


## A run of sandbags along x from `at` (its bottom middle), `courses` high,
## a `kept` share of the top course still there.
static func sandbags(kit: KitMesh, at: Transform3D, length: float, courses: int, rng: RandomNumberGenerator, kept := 1.0) -> void:
	var count := maxi(int(length / 0.62), 1)
	for course in courses:
		for k in count - (course % 2):
			if course == courses - 1 and rng.randf() > kept:
				continue
			var x := (k + 0.5 + 0.5 * (course % 2) - count * 0.5) * length / count
			bag(kit, at * Transform3D(Basis.from_euler(Vector3(0, rng.randf_range(-0.12, 0.12), rng.randf_range(-0.05, 0.05))),
					Vector3(x, 0.1 + course * 0.2, rng.randf_range(-0.04, 0.04))))


## One filled bag, lying along x.
static func bag(kit: KitMesh, at: Transform3D) -> void:
	if _bag_mesh == null:
		# A ball pushed out toward its box's corners: a filled sack.
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.radial_segments = 8
		ball.rings = 4
		var arrays := MeshArrays.copy_of(ball, 0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			var v := verts[i] * 2.0
			verts[i] = Vector3(signf(v.x) * pow(absf(v.x), 0.6), signf(v.y) * pow(absf(v.y), 0.75), signf(v.z) * pow(absf(v.z), 0.6)) * 0.5
		arrays[Mesh.ARRAY_VERTEX] = verts
		_bag_mesh = ArrayMesh.new()
		_bag_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		MeshArrays.keep(_bag_mesh, 0, arrays)
	kit.add_mesh("bag", _bag_mesh, 0, at * Transform3D(Basis.from_scale(Vector3(0.68, 0.24, 0.42)), Vector3.ZERO))


## Bags heaped round a gate post's footing, low enough to step over.
static func bag_ring(kit: KitMesh, foot: Vector3, turn: Basis, rng: RandomNumberGenerator) -> void:
	for course in 2:
		var count := 9 - course * 2
		for k in count:
			var a := TAU * (k + 0.5 * course) / count + rng.randf_range(-0.1, 0.1)
			var out := Vector3(cos(a), 0, sin(a)) * (0.98 - course * 0.12)
			bag(kit, Transform3D(turn, foot) * Transform3D(Basis(Vector3.UP, -a + PI * 0.5), out + Vector3(0, 0.08 + course * 0.19, 0)))


# --- Litter -----------------------------------------------------------------------

## A length of duckboard laid on the ground at `at`, along `dir`: planks over
## two runners, a few sprung or gone.
static func duckboard(kit: KitMesh, at: Vector2, dir: Vector2, length: float, ground: Callable, rng: RandomNumberGenerator) -> void:
	var side := dir.orthogonal()
	var planks := int(length / 0.27)
	for k in planks:
		if rng.randf() < 0.1:
			continue
		var spot := at + dir * ((k + 0.5) * 0.27 - length * 0.5)
		var a := spot + side * 0.6
		var b := spot - side * 0.6
		var pa := Vector3(a.x, ground.call(a.x, a.y), a.y)
		var pb := Vector3(b.x, ground.call(b.x, b.y), b.y)
		var x := (pa - pb).normalized()
		var z := x.cross(Vector3.UP).normalized()
		var basis := Basis(x, z.cross(x), z) * Basis.from_euler(Vector3(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.07, 0.07), 0))
		kit.add_box("wood", Vector3(rng.randf_range(1.12, 1.3), 0.045, 0.2), Transform3D(basis, (pa + pb) * 0.5 + Vector3(0, 0.1, 0)))


## A tangle of wire or bent rebar, under knee height.
static func wire(kit: KitMesh, at: Vector3, yaw: float, length: float, rng: RandomNumberGenerator) -> void:
	var points := PackedVector3Array()
	var turns := int(length / 0.42)
	for k in turns * 9:
		var a := TAU * k / 9.0
		var r := 0.24 + 0.04 * sin(k * 0.7)
		points.append(Vector3(-length * 0.5 + length * k / (turns * 9.0), 0.2 + sin(a) * r, cos(a) * r + rng.randf_range(-0.02, 0.02)))
	tube(kit, "iron", points, 0.012, 3, Transform3D(Basis(Vector3.UP, yaw), at))


## A loose cable lying across the ground.
static func cable(kit: KitMesh, at: Vector2, dir: Vector2, length: float, ground: Callable, rng: RandomNumberGenerator) -> void:
	var points := PackedVector3Array()
	var phase := rng.randf() * TAU
	var steps := int(length / 0.3)
	for k in steps + 1:
		var spot := at + dir * (k * 0.3 - length * 0.5) + dir.orthogonal() * sin(k * 0.42 + phase) * 0.45
		points.append(Vector3(spot.x, float(ground.call(spot.x, spot.y)) + 0.03, spot.y))
	tube(kit, "iron", points, 0.03, 4)


## Spent cases lying about `at`.
static func casings(kit: KitMesh, at: Vector2, count: int, ground: Callable, rng: RandomNumberGenerator) -> void:
	var case := CylinderMesh.new()
	case.top_radius = 0.032
	case.bottom_radius = 0.04
	case.height = 0.26
	case.radial_segments = 6
	case.rings = 1
	for k in count:
		var spot := at + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 1.6
		kit.add_mesh("brass", case, 0, Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5),
				Vector3(spot.x, float(ground.call(spot.x, spot.y)) + 0.04, spot.y)))


## The line where an outpost's bubble ends: a lit strip laid on the ground
## along `points`, `wide` across.
static func ground_line(kit: KitMesh, key: String, points: PackedVector2Array, wide: float, lift: float, ground: Callable) -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in points.size():
		var along := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		for s: float in [-1.0, 1.0]:
			var p := points[i] + along.orthogonal() * s * wide * 0.5
			verts.append(Vector3(p.x, float(ground.call(p.x, p.y)) + lift, p.y))
			normals.append(Vector3.UP)
	for i in points.size() - 1:
		_quad(verts, normals, indices, i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2)
	kit.add_arrays(key, verts, normals, indices)


# --- Drifted ash ------------------------------------------------------------------

## The mesh arrays of ash drifted against walls. Each of `feet` is a wall's
## foot: [from, to (Vector2, on the wall's face), out (the way it faces),
## high, wide]. Highest at the wall, feathered to nothing at its ends and
## its outer edge, never over `DRIFT_HIGH`. Plain data, so it may be worked
## out on another thread.
static func drift_arrays(feet: Array, ground: Callable, layout_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = layout_seed
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var rows := 3
	for foot: Array in feet:
		var a: Vector2 = foot[0]
		var b: Vector2 = foot[1]
		var out: Vector2 = foot[2]
		var columns := maxi(int(a.distance_to(b) / 1.1), 3)
		var first := verts.size()
		var phase := rng.randf() * TAU
		for k in columns + 1:
			var t := float(k) / columns
			var ends := smoothstep(0.0, 0.18, t) * smoothstep(1.0, 0.82, t)
			var swell := 0.62 + 0.38 * sin(phase + k * 0.55) * sin(phase * 1.7 + k * 0.23)
			var high := minf(float(foot[3]) * swell, DRIFT_HIGH) * ends
			var wide := float(foot[4]) * (0.55 + 0.45 * swell) * (0.35 + 0.65 * ends)
			for r in rows + 1:
				var s := float(r) / rows
				var p := a.lerp(b, t) + out * (s * wide - 0.12)
				# Under the ground at the rim, so no edge floats.
				verts.append(Vector3(p.x, float(ground.call(p.x, p.y)) + high * (1.0 - s) * (1.0 - s) - 0.05 * s, p.y))
				var slope := 2.0 * high * (1.0 - s) / wide
				var dx := float(ground.call(p.x + 1.0, p.y)) - float(ground.call(p.x - 1.0, p.y))
				var dz := float(ground.call(p.x, p.y + 1.0)) - float(ground.call(p.x, p.y - 1.0))
				normals.append(Vector3(out.x * slope - dx * 0.5, 1.0, out.y * slope - dz * 0.5).normalized())
		for k in columns:
			for r in rows:
				var at := first + k * (rows + 1) + r
				_quad(verts, normals, indices, at, at + 1, at + rows + 2, at + rows + 1)
	if indices.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The four feet of a box standing at `at` (flat), `size` across, turned
## `yaw`, as `drift_arrays` takes them, but a side `skip` says no to.
static func box_feet(at: Vector2, size: Vector2, yaw: float, high: float, wide: float) -> Array:
	var out := []
	for k in 4:
		var normal: Vector2 = [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP][k]
		var deep := size.x if k < 2 else size.y
		var along := normal.orthogonal() * (size.y if k < 2 else size.x) * 0.5
		# A yaw about up turns the flat (x, z) plane the other way round.
		out.append([at + (normal * deep * 0.5 - along).rotated(-yaw), at + (normal * deep * 0.5 + along).rotated(-yaw),
				normal.rotated(-yaw), high, wide])
	return out


# --- The Works --------------------------------------------------------------------

## A hall's field walls held and patched: boards nailed over some of its high
## windows, steel over the holes and sandbags along its foot. `base` is the
## hall's foot, `size` its box, `side` which side of the street it stands.
static func patch_hall(kit: KitMesh, base: Vector3, size: Vector3, side: float, rng: RandomNumberGenerator) -> void:
	for face: Array in [[Vector3(0, 0, 1), size.x, size.z], [Vector3(0, 0, -1), size.x, size.z], [Vector3(side, 0, 0), size.z, size.x]]:
		var out: Vector3 = face[0]
		var wide: float = face[1]
		var turn := Basis(Vector3.UP, atan2(out.x, out.z))
		var at := Transform3D(turn, base + out * float(face[2]) * 0.5)
		# The model's own bays (`tools/blender/buildings/hall.py`): a high
		# window may be in the middle of each.
		var bays := maxi(1, roundi(wide / 6.0))
		for k in bays:
			var x := (k + 0.5) * wide / bays - wide * 0.5
			if size.y > 7.0 and rng.randf() < 0.55:
				boards(kit, at * Transform3D(Basis(), Vector3(x, size.y - 3.05, 0)), Vector2(2.3, 1.25), rng)
			if rng.randf() < 0.6:
				var plate := Vector3(rng.randf_range(0.8, 1.4), rng.randf_range(0.8, 1.2), 0.06)
				kit.add_box("sheet" if rng.randf() < 0.4 else "iron", plate, at * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.35, 0.35)),
						Vector3(x + rng.randf_range(-2.0, 2.0), rng.randf_range(2.2, size.y - 4.6), 0.1)))
			if size.y > 11.0 and rng.randf() < 0.5:
				boards(kit, at * Transform3D(Basis(), Vector3(x, 7.45, 0)), Vector2(1.95, 1.45), rng)
			if rng.randf() < 0.8:
				# Against the wall, clear of the door that may be mid bay.
				var length := rng.randf_range(1.8, 2.6)
				var run := at * Transform3D(Basis(), Vector3(x + (1.0 if rng.randf() < 0.5 else -1.0) * (0.9 + length * 0.5), 0, 0.14))
				sandbags(kit, run, length, rng.randi_range(3, 4), rng, 0.7)


## Planks nailed across a dark opening on a wall's face, `size` metres.
static func boards(kit: KitMesh, at: Transform3D, size: Vector2, rng: RandomNumberGenerator) -> void:
	kit.add_box("dark", Vector3(size.x, size.y, 0.04), at * Transform3D(Basis(), Vector3(0, 0, 0.03)))
	var count := 4
	for k in count:
		var y := (k + 0.5) / count * size.y - size.y * 0.5
		var plank := Vector3(size.x + rng.randf_range(0.1, 0.5), 0.22, 0.05)
		kit.add_box("wood", plank, at * Transform3D(Basis(Vector3.BACK, rng.randf_range(-0.09, 0.09)), Vector3(rng.randf_range(-0.1, 0.1), y, 0.08)))
	kit.add_box("wood", Vector3(size.x * 1.12, 0.2, 0.05), at * Transform3D(Basis(Vector3.BACK, 0.45 if rng.randf() < 0.5 else -0.45), Vector3(0, 0, 0.13)))


# --- What it all wears ------------------------------------------------------------

## The materials for every key used here, `ash` the drifted ash's colour.
static func looks(ash: Color, glow: Material) -> Dictionary:
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.62, 0.45, 0.2)
	brass.metallic = 0.8
	brass.roughness = 0.45
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.02, 0.022)
	dark.roughness = 1.0
	return {
		"iron": Look.surface("steel_rust", {"tint": Color(0.56, 0.5, 0.47), "grime": 0.6, "metal": 0.35, "saturation": 0.9,
				"snow": 0.45, "snow_color": ash}),
		"concrete": Look.surface("concrete_weathered", {"tint": Color(0.74, 0.69, 0.62), "grime": 0.8, "scale": 0.4,
				"snow": 0.6, "snow_color": ash}),
		"bag": Look.surface("ash_ripple", {"tint": Color(0.72, 0.68, 0.62), "grime": 0.3, "scale": 1.3, "saturation": 0.45,
				"snow": 0.35, "snow_color": ash}),
		"wood": Look.surface("wood", {"tint": Color(0.62, 0.6, 0.58), "grime": 0.6, "saturation": 0.3, "scale": 0.8}),
		"sheet": Look.surface("cladding", {"tint": Color(0.7, 0.52, 0.42), "grime": 0.8, "scale": 1.0}),
		"brass": brass, "dark": dark, "glow": glow, "hazard": Look.trim("hazard"),
	}
