extends RefCounted
## What stands in a Market Row shop, drawn up in the shop's own space (+Z is
## the street, the door's foot at the origin): the room's lining, its
## furniture, its front, what is solid and where its goods hang. A shop's
## fit-out is one mesh in one material (`shop_room.gdshader`, whose vertices
## say what each face is made of) and one of glass, so a full room costs two
## draws whatever is in it; its strip lights are worked out in the shader.
## `fit` returns a `Fit`; the map (`map.gd _place_fit`) makes its solids
## everywhere and draws it only where `Look` is on. Every piece goes in
## through `block`, which draws it and makes it solid from the same numbers.
## The Armory's is here; every other shop's is a file of its own,
## `worlds/plaza/shops/<id>.gd`, with a `static func build(f, accent)`. A shop
## without one (the Exchange, shut at launch) keeps the map's plain room.

const ROOM_SHADER := preload("res://assets/shaders/shop_room.gdshader")

const SHOPS := "res://worlds/plaza/shops/%s.gd"
const FITTED: Array[String] = ["armory", "outfitter", "garage", "furnisher", "tailor"]

## What a face is made of (`shop_room.gdshader`).
enum { PAINT, TIMBER, SLATS, STONE, PANEL, CLOTH, BRUSHED, PARQUET, RIBBED, DRAPE }

const CHARCOAL := Color(0.17, 0.18, 0.19, 0.2)
const GRAPHITE := Color(0.27, 0.28, 0.30, 0.5)
const STEEL := Color(0.60, 0.61, 0.63, 0.8)
const BRONZE := Color(0.58, 0.475, 0.33, 0.8)
const WALNUT := Color(0.46, 0.345, 0.265, 0.0)
const OAK := Color(0.63, 0.51, 0.39, 0.0)
const FLOOR := Color(0.44, 0.41, 0.385, 0.0)
const WALL := Color(0.46, 0.45, 0.42, 0.0)
const FELT := Color(0.13, 0.20, 0.18, 0.0)
const RUBBER := Color(0.25, 0.245, 0.24, 0.0)
const OLIVE := Color(0.33, 0.35, 0.22, 0.1)
## The lit grille over the windows.
const GRILLE := Color(0.34, 0.30, 0.26, 0.5)
const CARD := Color(0.86, 0.83, 0.76, 0.0)
const LIGHT := Color(1.0, 0.86, 0.68, 0.0)

## The room inside its shell (`map.gd` `SHOP_WIDTH`, `_DEPTH`, `_HEIGHT`):
## half its width, its back wall, its ceiling.
const HALF := 7.74
const BACK := -10.76
const TOP := 5.94
## The front: the plane it stands in, the door's half width and the head of
## its door and windows, where the lit grille starts.
const DOOR := 1.8
const HEAD := 3.9

## The most strip lights the shader takes (its `MAX_LAMPS`).
const MAX_STRIPS := 16

## Built once and kept for the next visit.
static var _fits := {}
static var _fits_lock := Mutex.new()
static var _materials := {}
static var _glass: StandardMaterial3D


## One shop's fit-out.
class Fit:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var index := PackedInt32Array()
	var panes := PackedVector3Array()
	var pane_norms := PackedVector3Array()
	## [size, middle] of each solid box.
	var solids: Array[Array] = []
	## Item id -> where each copy of it is on show.
	var goods := {}
	## Strip lights: [from, to, reach, energy].
	var strips: Array[Array] = []
	## The scene's own lights, for people and goods: [at, energy, reach].
	var lamps: Array[Array] = []
	## The colour of all its light.
	var light := Color(1.0, 0.85, 0.68)
	## Dressed dummies: [`ShowForm`'s spec, where].
	var forms: Array[Array] = []
	## Models of the base's kit (`Look.base_kit`): file -> where each stands.
	var pieces := {}
	var leafy := {}
	## Machines on show: [item id, where, yaw]; solid as they stand.
	var rides: Array[Array] = []

	func quad(a: Vector3, u: Vector3, v: Vector3, n: Vector3, kind: int, color: Color, glow: float,
			uv: Vector2, u_grain: bool) -> void:
		var o := verts.size()
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			verts.append(a + u * c.x + v * c.y)
			norms.append(n)
			colors.append(color)
			uvs.append(Vector2(kind, glow))
			var flat := uv + Vector2(u.length() * c.x, v.length() * c.y)
			uv2s.append(flat if u_grain else Vector2(flat.y, flat.x))
		# Godot's front faces wind clockwise.
		if u.cross(v).dot(n) > 0.0:
			index.append_array([o, o + 2, o + 1, o, o + 3, o + 2])
		else:
			index.append_array([o, o + 1, o + 2, o, o + 2, o + 3])

	## A box: `size` round `at`, turned by `turn`. Its grain runs along its
	## longest side, or `grain` (0 x, 1 y, 2 z). Solid unless told not to be.
	func block(size: Vector3, at: Vector3, kind: int, color: Color, solid := true, glow := 0.0, grain := -1,
			turn := Basis.IDENTITY) -> void:
		if solid:
			solids.append([size, at, turn])
		var h := size * 0.5
		var along := grain if grain >= 0 else size.max_axis_index()
		for axis in 3:
			var i := (axis + 1) % 3
			var j := (axis + 2) % 3
			for s: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = s
				var u := Vector3.ZERO
				u[i] = size[i]
				var v := Vector3.ZERO
				v[j] = size[j]
				var corner := -h
				corner[axis] = h[axis] * s
				quad(at + turn * corner, turn * u, turn * v, turn * n, kind, color, glow,
						Vector2(at[i] - h[i], at[j] - h[j]), i == along or (j != along and i < j))

	## Only drawn: trim, and small things on a shelf.
	func trim(size: Vector3, at: Vector3, color: Color, glow := 0.0, turn := Basis.IDENTITY, kind := PAINT) -> void:
		block(size, at, kind, color, false, glow, -1, turn)

	## Solid and not drawn, round pieces drawn as trim.
	func bulk(size: Vector3, at: Vector3) -> void:
		solids.append([size, at, Basis.IDENTITY])

	## A round bar from `a` to `b`; `back` false leaves out `a`'s end, against
	## a wall.
	func bar(a: Vector3, b: Vector3, radius: float, color: Color, sides := 10, glow := 0.0, back := true) -> void:
		var along := (b - a).normalized()
		var x := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.FORWARD).normalized()
		var y := along.cross(x)
		for i in sides:
			var t0 := TAU * i / sides
			var t1 := TAU * (i + 1) / sides
			var p0 := (x * cos(t0) + y * sin(t0)) * radius
			var p1 := (x * cos(t1) + y * sin(t1)) * radius
			quad(a + p0, p1 - p0, b - a, (p0 + p1).normalized(), BRUSHED, color, glow, Vector2(i * 0.05, 0), false)
		for end: Array in [[a, -along], [b, along]] if back else [[b, along]]:
			if radius < 0.03:
				quad((end[0] as Vector3) - (x + y) * radius * 0.7, x * radius * 1.4, y * radius * 1.4, end[1], BRUSHED, color,
						glow, Vector2.ZERO, true)
				continue
			# One wide enough to see gets a round face.
			var o := verts.size()
			var ring: Array[int] = []
			for i in sides:
				var t := TAU * i / sides
				verts.append((end[0] as Vector3) + (x * cos(t) + y * sin(t)) * radius)
				norms.append(end[1])
				colors.append(color)
				uvs.append(Vector2(BRUSHED, glow))
				uv2s.append(Vector2(cos(t), sin(t)) * radius)
				ring.append(o + i)
			_face(ring)

	## A box with its edges rounded off by `soft`, shaded smooth: a cushion,
	## a folded shirt.
	func pad(size: Vector3, at: Vector3, soft: float, kind: int, color: Color, solid := false, turn := Basis.IDENTITY) -> void:
		if solid:
			solids.append([size, at, turn])
		var h := size * 0.5
		soft = minf(soft, minf(h.x, minf(h.y, h.z)) * 0.98)
		var o := verts.size()
		# Each corner is three points, one on each face that meets there.
		for c in 8:
			var s := Vector3(1.0 if c & 1 else -1.0, 1.0 if c & 2 else -1.0, 1.0 if c & 4 else -1.0)
			for axis in 3:
				var p := h - Vector3.ONE * soft
				p[axis] = h[axis]
				p *= s
				var lean := Vector3.ONE * 0.38
				lean[axis] = 1.0
				verts.append(at + turn * p)
				norms.append(turn * (lean * s).normalized())
				colors.append(color)
				uvs.append(Vector2(kind, 0.0))
				uv2s.append(Vector2(p[(axis + 1) % 3], p[(axis + 2) % 3]) + Vector2(at.x + at.z, at.y))
		for axis in 3:
			var b := 1 << ((axis + 1) % 3)
			var d := 1 << ((axis + 2) % 3)
			for side in 2:
				var c := (1 << axis) * side
				_face([o + c * 3 + axis, o + (c | b) * 3 + axis, o + (c | b | d) * 3 + axis, o + (c | d) * 3 + axis])
				# The four edges along this axis.
			for corner: int in [0, b, d, b | d]:
				var e := corner | (1 << axis)
				var one := (axis + 1) % 3
				var two := (axis + 2) % 3
				_face([o + corner * 3 + one, o + e * 3 + one, o + e * 3 + two, o + corner * 3 + two])
		for c in 8:
			_face([o + c * 3, o + c * 3 + 1, o + c * 3 + 2])

	## Points already in the mesh as a flat face, wound to face the way
	## their normals do.
	func _face(points: Array) -> void:
		var n := norms[points[0]] + norms[points[1]] + norms[points[2]]
		var out := (verts[points[1]] - verts[points[0]]).cross(verts[points[2]] - verts[points[0]]).dot(n) > 0.0
		for k in range(1, points.size() - 1):
			index.append_array([points[0], points[k + 1], points[k]] if out else [points[0], points[k], points[k + 1]])

	## A round thing standing at `at`: `profile` its outline from the foot
	## up, (radius, height) at each step.
	func turned(profile: Array[Vector2], at: Vector3, kind: int, color: Color, sides := 14, glow_by := 0.0) -> void:
		for k in profile.size() - 1:
			var a := profile[k]
			var b := profile[k + 1]
			var o := verts.size()
			var out := Vector2(b.y - a.y, a.x - b.x).normalized()
			for i in sides + 1:
				var t := TAU * i / sides
				var dir := Vector3(cos(t), 0, sin(t))
				for p: Vector2 in [a, b]:
					verts.append(at + dir * p.x + Vector3(0, p.y, 0))
					norms.append((dir * out.x + Vector3(0, out.y, 0)).normalized())
					colors.append(color)
					uvs.append(Vector2(kind, glow_by))
					uv2s.append(Vector2(p.y + absf(out.y) * p.x, t * maxf(a.x, b.x)))
			for i in sides:
				var q := o + i * 2
				if a.x > 0.0001:
					_face([q, q + 2, q + 1])
				if b.x > 0.0001:
					_face([q + 1, q + 2, q + 3])

	## A lit strip and the light it gives.
	func strip(from: Vector3, to: Vector3, reach: float, energy: float, thick := 0.05, drop := Vector3.ZERO) -> void:
		trim((to - from).abs() + Vector3.ONE * thick, (from + to) * 0.5, Color(light, 0.0), 2.2)
		strips.append([from + drop, to + drop, reach, energy])

	## A pane of glass, seen from both sides; solid if asked.
	func pane(size: Vector3, at: Vector3, solid := false) -> void:
		if solid:
			solids.append([size, at, Basis.IDENTITY])
		var axis := size.min_axis_index()
		var n := Vector3.ZERO
		n[axis] = 1.0
		var u := Vector3.ZERO
		u[(axis + 1) % 3] = size[(axis + 1) % 3]
		var v := Vector3.ZERO
		v[(axis + 2) % 3] = size[(axis + 2) % 3]
		var a := at - (u + v) * 0.5
		for c: Vector3 in [a, a + u + v, a + u, a, a + v, a + u + v]:
			panes.append(c)
			pane_norms.append(n)

	func show(id: String, at: Vector3, turn := Basis.IDENTITY) -> void:
		if not goods.has(id):
			goods[id] = [] as Array[Transform3D]
		(goods[id] as Array[Transform3D]).append(Transform3D(turn, at))

	## A dressed dummy, facing `turn`'s +Z, as solid as a person.
	func form(spec: Dictionary, at: Vector3, yaw := 0.0) -> void:
		forms.append([spec, Transform3D(Basis(Vector3.UP, yaw), at)])
		bulk(Vector3(0.6, 1.8, 0.6), at + Vector3(0, 0.9, 0))

	## A model of the base's kit; `solid` its box, standing on `at`. `leaves`
	## for a plant: only its box is solid, its leaves give way.
	func piece(file: String, at: Vector3, yaw := 0.0, solid := Vector3.ZERO, leaves := false) -> void:
		if leaves:
			leafy[file] = true
		if not pieces.has(file):
			pieces[file] = [] as Array[Transform3D]
		(pieces[file] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, yaw), at))
		if solid != Vector3.ZERO:
			solids.append([solid, at + Vector3(0, solid.y * 0.5, 0), Basis(Vector3.UP, yaw)])

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_INDEX] = index
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		MeshArrays.keep(out, 0, arrays)
		return out

	## Its glass, or null where the front has none.
	func glass_mesh() -> ArrayMesh:
		if panes.is_empty():
			return null
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = panes
		arrays[Mesh.ARRAY_NORMAL] = pane_norms
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		MeshArrays.keep(out, 0, arrays)
		return out


static func has(id: String) -> bool:
	return id in FITTED


## A shop's fit-out, worked out the first time it is asked for: up to 100 ms
## each, so ahead of the visit and on another thread where it can be
## (`map.gd` `prepare_shared`, `_build_market_row`). Any thread may ask.
static func fit(id: String, accent: Color) -> Fit:
	_fits_lock.lock()
	if not _fits.has(id):
		var f := Fit.new()
		if id == "armory":
			_armory(f, accent)
		else:
			(load(SHOPS % id) as GDScript).build(f, accent)
		_fits[id] = f
	var found: Fit = _fits[id]
	_fits_lock.unlock()
	return found


## Whether `fit` would answer at once: not while another thread is at it.
static func ready(id: String) -> bool:
	if not _fits_lock.try_lock():
		return false
	var found := _fits.has(id)
	_fits_lock.unlock()
	return found


## The room's one material, its lights set for this shop.
static func material(id: String, f: Fit) -> ShaderMaterial:
	if _materials.has(id):
		return _materials[id]
	var mat := ShaderMaterial.new()
	mat.shader = ROOM_SHADER
	var from := PackedVector4Array()
	var to := PackedVector4Array()
	for s: Array in f.strips.slice(0, MAX_STRIPS):
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		from.append(Vector4(a.x, a.y, a.z, s[2]))
		to.append(Vector4(b.x, b.y, b.z, s[3]))
	mat.set_shader_parameter("lamp_color", f.light)
	mat.set_shader_parameter("lamps", from.size())
	mat.set_shader_parameter("lamp_from", from)
	mat.set_shader_parameter("lamp_to", to)
	_materials[id] = mat
	return mat


## Shop glass: clear, with a sheen, so what is behind it is the view.
static func glass() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.75, 0.85, 0.9, 0.05)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.06
		_glass.metallic_specular = 0.35
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glass


## What the base kit's models are made of in a shop.
static func piece_surfaces() -> Dictionary:
	return {"seal": Color(0.45, 0.45, 0.44), "beam": Color(0.2, 0.21, 0.22), "rib": Color(0.36, 0.37, 0.38),
			"kick": Color(0.1, 0.105, 0.11), "warm": Color(1.0, 0.72, 0.4), "glow": Color(0.3, 0.32, 0.34),
			"accent": Color(1.0, 0.7, 0.3), "hazard": Color(0.85, 0.62, 0.12), "rubber": Color(0.05, 0.055, 0.06),
			"red": Color(0.58, 0.2, 0.15), "wood": Color(0.4, 0.27, 0.17), "leaf": Color(0.16, 0.34, 0.15),
			"leather": Color(0.35, 0.2, 0.12), "glass": Color(0.06, 0.08, 0.1)}


## The board the map hangs a shop's name on, out over the street, framed in
## `edge`.
static func board(f: Fit, accent: Color, face := CHARCOAL, edge := BRONZE) -> void:
	f.trim(Vector3(0.06, 1.2, 1.8), Vector3(7.4, 6.2, 1.5), face)
	for y: float in [5.58, 6.82]:
		f.trim(Vector3(0.09, 0.05, 1.9), Vector3(7.4, y, 1.5), edge, 0.0, Basis.IDENTITY, BRUSHED)
	for z: float in [0.57, 2.43]:
		f.trim(Vector3(0.09, 1.2, 0.05), Vector3(7.4, 6.2, z), edge, 0.0, Basis.IDENTITY, BRUSHED)
	for y: float in [5.7, 6.7]:
		f.trim(Vector3(0.075, 0.03, 1.6), Vector3(7.4, y, 1.5), accent, 1.6)


## The plain shell of a room: its floor, walls and ceiling, each [kind,
## colour].
static func shell(f: Fit, floor_as: Array, wall_as: Array, top_as: Array) -> void:
	var deep := -BACK
	f.block(Vector3(HALF * 2.0, 0.05, deep - 0.15), Vector3(0, 0.02, BACK * 0.5 - 0.075), floor_as[0], floor_as[1], false, 0.0, 0)
	for s: float in [-1.0, 1.0]:
		f.block(Vector3(0.04, TOP, deep), Vector3(s * HALF, TOP * 0.5, BACK * 0.5), wall_as[0], wall_as[1], false, 0.0,
				1 if wall_as[0] in [SLATS, RIBBED, DRAPE] else 2)
	f.block(Vector3(HALF * 2.0, TOP, 0.04), Vector3(0, TOP * 0.5, BACK), wall_as[0], wall_as[1], false, 0.0,
			1 if wall_as[0] in [SLATS, RIBBED, DRAPE] else 0)
	f.block(Vector3(HALF * 2.0, 0.04, deep), Vector3(0, TOP, BACK * 0.5), top_as[0], top_as[1], false)


## The counter (the map keeps the till and the keeper).
static func counter(f: Fit, accent: Color, body: Array, top_as: Array, at := Vector3(0, 0, -6.4), wide := 6.0) -> void:
	f.block(Vector3(wide, 0.94, 0.74), at + Vector3(0, 0.55, 0), body[0], body[1], true, 0.0,
			1 if body[0] in [SLATS, RIBBED, DRAPE] else 0)
	f.block(Vector3(wide + 0.1, 0.12, 0.66), at + Vector3(0, 0.08, 0), PAINT, CHARCOAL)
	f.block(Vector3(wide + 0.2, 0.06, 0.92), at + Vector3(0, 1.03, 0), top_as[0], top_as[1], true, 0.0, 0)
	f.trim(Vector3(wide + 0.2, 0.02, 0.01), at + Vector3(0, 0.985, 0.455), accent, 1.5)


# --- The Armory -----------------------------------------------------------------

## A gunsmith's showroom: guns on a lit wall of battens over a long bench,
## blades down the left wall, ammunition down the right, two glass cases on
## the floor and a staged window either side of the door.
static func _armory(f: Fit, accent: Color) -> void:
	_lining(f)
	_front(f, accent)
	_gun_wall(f, accent)
	_counter(f, accent)
	_blade_wall(f)
	_ammo_wall(f, accent)
	for side: float in [-1.0, 1.0]:
		_case(f, side)
		_window_stage(f, side, accent)
	# Over the aisle, and over the counter: for people and the goods.
	f.lamps.append([Vector3(0, 3.9, -3.4), 7.0, 9.0])
	f.lamps.append([Vector3(0, 3.5, -8.7), 8.0, 9.0])


## Floor, walls, the lowered soffit round them and the dark ceiling over a
## steel grid.
static func _lining(f: Fit) -> void:
	var deep := -BACK
	f.block(Vector3(HALF * 2.0, 0.05, deep - 0.15), Vector3(0, 0.02, BACK * 0.5 - 0.075), STONE, FLOOR, false, 0.0, 0)
	# A bronze line let into the floor round the aisle, a mat in the door.
	for x: float in [-2.35, 2.35]:
		f.trim(Vector3(0.03, 0.02, 4.6), Vector3(x, 0.047, -3.1), BRONZE)
	for z: float in [-0.8, -5.4]:
		f.trim(Vector3(4.73, 0.02, 0.03), Vector3(0, 0.047, z), BRONZE)
	f.trim(Vector3(3.0, 0.012, 1.3), Vector3(0, 0.05, -1.55), RUBBER, 0.0, Basis.IDENTITY, CLOTH)
	for s: float in [-1.0, 1.0]:
		f.block(Vector3(0.04, TOP, deep), Vector3(s * HALF, TOP * 0.5, BACK * 0.5), PANEL, WALL, false, 0.0, 2)
		# The soffit down each side.
		f.block(Vector3(0.95, 1.0, deep - 0.3), Vector3(s * (HALF - 0.475), 4.2, BACK * 0.5 - 0.15), PANEL, CHARCOAL, true, 0.0, 2)
		f.trim(Vector3(0.02, 0.05, deep - 0.3), Vector3(s * (HALF - 0.96), 3.73, BACK * 0.5 - 0.15), BRONZE)
	f.block(Vector3(HALF * 2.0, TOP, 0.04), Vector3(0, TOP * 0.5, BACK), PANEL, WALL, false, 0.0, 0)
	f.block(Vector3(HALF * 2.0 - 1.9, 1.0, 1.3), Vector3(0, 4.2, BACK + 0.65), PANEL, CHARCOAL, true, 0.0, 0)
	f.trim(Vector3(HALF * 2.0 - 1.9, 0.05, 0.02), Vector3(0, 3.73, BACK + 1.31), BRONZE)
	f.block(Vector3(HALF * 2.0, 0.04, deep), Vector3(0, TOP, BACK * 0.5), PAINT, CHARCOAL.darkened(0.45), false)
	# The grid the lights hang from, and the ducts over it.
	for k in 4:
		f.block(Vector3(HALF * 2.0 - 1.9, 0.12, 0.08), Vector3(0, 4.62, -1.6 - k * 2.2), PAINT, GRAPHITE)
	for x: float in [-3.6, 0.0, 3.6]:
		f.block(Vector3(0.08, 0.12, 9.2), Vector3(x, 4.62, -4.9), PAINT, GRAPHITE)
	f.bar(Vector3(-HALF + 1.0, 5.3, -4.4), Vector3(HALF - 1.0, 5.3, -4.4), 0.26, GRAPHITE, 14)
	f.bulk(Vector3(HALF * 2.0 - 2.0, 0.5, 0.5), Vector3(0, 5.3, -4.4))
	# Long lights over the aisle and the cases.
	for x: float in [-3.4, 0.0, 3.4]:
		var z0 := -4.7 if x != 0.0 else -5.6
		f.trim(Vector3(0.12, 0.08, -1.7 - z0), Vector3(x, 4.3, (z0 - 1.7) * 0.5), CHARCOAL)
		f.strip(Vector3(x, 4.25, z0 + 0.05), Vector3(x, 4.25, -1.75), 8.0, 5.5)
		for z: float in [z0 + 0.3, -2.0]:
			f.bar(Vector3(x, 4.34, z), Vector3(x, 4.6, z), 0.01, STEEL, 5)


## The front: a stone foot and bronze-framed windows with a lit grille over
## them, a timber portal round the door with a steel canopy.
static func _front(f: Fit, accent: Color) -> void:
	var span := 8.0 - DOOR
	for s: float in [-1.0, 1.0]:
		var mid := s * (DOOR + span * 0.5)
		f.block(Vector3(span, 0.42, 0.34), Vector3(mid, 0.21, 0), STONE, Color(0.56, 0.51, 0.45, 0.0))
		f.block(Vector3(span, 0.06, 0.42), Vector3(mid, 0.45, 0), BRUSHED, BRONZE)
		# One pane solid for all three.
		f.bulk(Vector3(span, HEAD - 0.4, 0.06), Vector3(mid, (HEAD + 0.48) * 0.5, 0))
		var inner := DOOR + 0.24
		var third := (8.0 - 0.42 - inner) / 3.0
		for k in 4:
			var x := s * (inner + third * k)
			f.trim(Vector3(0.07, HEAD - 0.48, 0.14), Vector3(x, (HEAD + 0.48) * 0.5, 0), BRONZE, 0.0, Basis.IDENTITY, BRUSHED)
			if k < 3:
				f.pane(Vector3(third - 0.07, HEAD - 0.5, 0.0), Vector3(s * (inner + third * (k + 0.5)), (HEAD + 0.48) * 0.5, 0))
		# Over them, battens with the shop's light behind.
		f.block(Vector3(span, 6.0 - HEAD, 0.2), Vector3(mid, (6.0 + HEAD) * 0.5, -0.02), SLATS, GRILLE, true, 0.0, 1)
		f.trim(Vector3(span, 0.1, 0.3), Vector3(mid, HEAD, 0), BRONZE, 0.0, Basis.IDENTITY, BRUSHED)
		f.strip(Vector3(s * (DOOR + 0.3), HEAD + 0.09, 0.16), Vector3(s * 7.5, HEAD + 0.09, 0.16), 2.6, 1.5, 0.03, Vector3(0, 0, 0.15))
		# The portal's posts, a lantern on each.
		f.block(Vector3(0.36, 6.0, 0.62), Vector3(s * (DOOR + 0.06), 3.0, 0.02), TIMBER, WALNUT, true, 0.0, 1)
		f.trim(Vector3(0.4, 0.3, 0.66), Vector3(s * (DOOR + 0.06), 0.15, 0.02), GRAPHITE)
		f.trim(Vector3(0.12, 0.06, 0.12), Vector3(s * (DOOR + 0.06), 2.86, 0.41), BRONZE)
		f.trim(Vector3(0.09, 0.42, 0.09), Vector3(s * (DOOR + 0.06), 2.62, 0.41), LIGHT, 1.6)
		f.trim(Vector3(0.12, 0.06, 0.12), Vector3(s * (DOOR + 0.06), 2.38, 0.41), BRONZE)
		f.strips.append([Vector3(s * (DOOR + 0.06), 2.45, 0.6), Vector3(s * (DOOR + 0.06), 2.8, 0.6), 2.2, 0.9])
	# Over the door.
	f.block(Vector3(DOOR * 2.0, 6.0 - HEAD, 0.3), Vector3(0, (6.0 + HEAD) * 0.5, -0.02), SLATS, GRILLE, true, 0.0, 1)
	f.block(Vector3(4.6, 0.14, 1.3), Vector3(0, HEAD + 0.05, 0.66), PAINT, GRAPHITE)
	f.trim(Vector3(4.64, 0.05, 1.32), Vector3(0, HEAD + 0.13, 0.66), BRONZE, 0.0, Basis.IDENTITY, BRUSHED)
	f.trim(Vector3(4.6, 0.03, 0.02), Vector3(0, HEAD + 0.02, 1.32), accent, 1.5)
	f.strip(Vector3(-1.6, HEAD - 0.04, 0.7), Vector3(1.6, HEAD - 0.04, 0.7), 5.0, 2.4, 0.04)
	board(f, accent)
	for s: float in [-1.0, 1.0]:
		f.bar(Vector3(s * 2.0, HEAD + 0.1, 1.2), Vector3(s * 2.0, HEAD + 1.2, 0.2), 0.018, BRONZE, 6)


## The back wall: guns on pegs over battens in four framed bays, a lit
## ledge over them, the gunsmith's bench under them.
static func _gun_wall(f: Fit, accent: Color) -> void:
	var z := BACK + 0.1
	f.block(Vector3(10.6, 2.6, 0.12), Vector3(0, 2.4, z), SLATS, WALNUT, false, 0.0, 1)
	for k in 5:
		f.block(Vector3(0.09, 2.62, 0.2), Vector3(-5.3 + k * 2.65, 2.4, z + 0.05), BRUSHED, GRAPHITE, false)
	f.strip(Vector3(-5.2, 3.68, BACK + 0.62), Vector3(5.2, 3.68, BACK + 0.62), 4.8, 7.0)
	f.trim(Vector3(10.6, 0.03, 0.03), Vector3(0, 1.13, z + 0.12), accent, 1.6)
	# Long guns high, two to a bay; the short ones below. A touch over their
	# real size, so they read from the street.
	var rows := [["dmr_longshot", "rifle_carbine", "shotgun_breacher", "dmr_longshot"],
			["rifle_carbine", "shotgun_breacher", "rifle_scrap", "rifle_carbine"],
			["smg_stinger", "pistol_machine", "pistol_machine", "smg_stinger"]]
	var side := Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * 1.4)
	for row in rows.size():
		var y := 3.2 - row * 0.72
		for bay in 4:
			var id: String = rows[row][bay]
			for half: float in [-1.0, 1.0]:
				var x := -3.975 + bay * 2.65 + half * 0.62
				f.show(id, Vector3(x, y, z + 0.18), side)
				for peg: float in [-0.2, 0.2]:
					f.trim(Vector3(0.02, 0.02, 0.16), Vector3(x + peg, y - 0.06, z + 0.13), STEEL)
				# Its tag, on the batten under it.
				f.trim(Vector3(0.16, 0.07, 0.01), Vector3(x + 0.4, y - 0.27, z + 0.07), CARD, 0.1)
	# Either side of it, tall cabinets of drawers.
	for s: float in [-1.0, 1.0]:
		f.block(Vector3(1.3, 3.6, 0.6), Vector3(s * 6.05, 1.85, BACK + 0.32), PAINT, CHARCOAL)
		for k in 9:
			f.trim(Vector3(1.2, 0.35, 0.02), Vector3(s * 6.05, 0.32 + k * 0.38, BACK + 0.63), GRAPHITE)
			f.trim(Vector3(0.3, 0.03, 0.03), Vector3(s * 6.05, 0.42 + k * 0.38, BACK + 0.66), BRONZE)
	# The bench: drawers under an oak top.
	f.block(Vector3(10.6, 0.86, 0.66), Vector3(0, 0.47, BACK + 0.36), PAINT, CHARCOAL)
	f.block(Vector3(10.6, 0.07, 0.78), Vector3(0, 0.935, BACK + 0.41), TIMBER, OAK)
	for k in 8:
		var x := -4.64 + k * 1.325
		for j in 3:
			f.trim(Vector3(1.25, 0.24, 0.02), Vector3(x, 0.22 + j * 0.27, BACK + 0.7), GRAPHITE)
			f.trim(Vector3(0.34, 0.025, 0.03), Vector3(x, 0.29 + j * 0.27, BACK + 0.72), BRONZE)
	# On it: a vice, a cleaning mat with its rods, tins, boxes and a lamp.
	var top := 0.97
	f.trim(Vector3(0.16, 0.12, 0.22), Vector3(-1.9, top + 0.06, -10.1), GRAPHITE)
	f.trim(Vector3(0.26, 0.09, 0.07), Vector3(-1.9, top + 0.16, -10.04), STEEL)
	f.trim(Vector3(0.26, 0.09, 0.07), Vector3(-1.9, top + 0.16, -10.18), STEEL)
	f.bar(Vector3(-1.9, top + 0.12, -10.0), Vector3(-1.9, top + 0.12, -9.88), 0.016, STEEL, 6)
	f.trim(Vector3(1.3, 0.012, 0.5), Vector3(1.6, top + 0.006, -10.25), FELT, 0.0, Basis.IDENTITY, CLOTH)
	for k in 3:
		f.bar(Vector3(1.1, top + 0.02, -10.1 - k * 0.05), Vector3(1.75, top + 0.02, -10.12 - k * 0.05), 0.006, BRONZE, 5)
	for k in 5:
		f.bar(Vector3(2.7 + k * 0.13, top, -10.4), Vector3(2.7 + k * 0.13, top + 0.16 + 0.03 * (k % 2), -10.4), 0.045,
				[OLIVE, BRONZE, STEEL][k % 3], 10)
	for k in 4:
		f.trim(Vector3(0.34, 0.2, 0.2), Vector3(-4.6 + 0.42 * (k % 3), top + 0.1 + 0.2 * (k / 3), -10.35), OLIVE)
	f.bar(Vector3(0.5, top, -10.4), Vector3(0.55, top + 0.42, -10.35), 0.012, BRONZE, 6)
	f.trim(Vector3(0.34, 0.05, 0.1), Vector3(0.68, top + 0.43, -10.28), BRONZE)
	f.trim(Vector3(0.3, 0.015, 0.07), Vector3(0.68, top + 0.4, -10.28), LIGHT, 1.8)


## The counter (`map.gd` keeps the till and the keeper): battens on its
## front, a steel top with a mat to lay a gun on, a glass run beside it.
static func _counter(f: Fit, accent: Color) -> void:
	f.block(Vector3(6.0, 0.94, 0.74), Vector3(0, 0.55, -6.4), SLATS, OAK, true, 0.0, 1)
	f.block(Vector3(6.1, 0.12, 0.66), Vector3(0, 0.08, -6.4), PAINT, CHARCOAL)
	f.block(Vector3(6.2, 0.06, 0.92), Vector3(0, 1.03, -6.4), BRUSHED, GRAPHITE, true, 0.0, 0)
	f.trim(Vector3(6.2, 0.02, 0.01), Vector3(0, 0.985, -5.945), accent, 1.5)
	f.trim(Vector3(1.5, 0.012, 0.56), Vector3(-1.9, 1.066, -6.38), FELT, 0.0, Basis.IDENTITY, CLOTH)
	f.show("pistol_machine", Vector3(-1.95, 1.1, -6.3), _laid(PI / 2.0))
	for k in 6:
		f.trim(Vector3(0.14, 0.07, 0.09), Vector3(2.1 + 0.16 * (k % 3), 1.095 + 0.07 * (k / 3), -6.5),
				accent.lerp(CARD, 0.25) if k % 2 == 0 else CARD)
	_vitrine(f, Vector3(4.55, 0, -6.4), Vector3(2.7, 0, 0.74))
	f.show("smg_stinger", Vector3(4.1, 0.86, -6.4), _laid(PI / 2.0))
	f.show("knife_gutter", Vector3(4.6, 0.85, -6.15), _laid(PI / 2.0))
	for k in 3:
		_scope(f, Vector3(4.95 + k * 0.28, 0.86, -6.4), 0.9 + 0.1 * k)


## Lying on its side, its length turned by `yaw` from the street's axis.
static func _laid(yaw: float) -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI / 2.0)


## A gun sight on its side, lying along the street's axis.
static func _scope(f: Fit, at: Vector3, size: float) -> void:
	f.bar(at + Vector3(0, 0, -0.13 * size), at + Vector3(0, 0, 0.13 * size), 0.018, GRAPHITE, 10)
	f.bar(at + Vector3(0, 0, 0.08 * size), at + Vector3(0, 0, 0.17 * size), 0.028, CHARCOAL, 10)
	f.bar(at + Vector3(0, 0, -0.16 * size), at + Vector3(0, 0, -0.1 * size), 0.024, CHARCOAL, 10)
	f.bar(at, at + Vector3(0.04, 0, 0), 0.012, STEEL, 8)


## A glass-topped case on a timber base: `size` across its floor.
static func _vitrine(f: Fit, at: Vector3, size: Vector3) -> void:
	f.block(Vector3(size.x, 0.7, size.z), at + Vector3(0, 0.45, 0), TIMBER, WALNUT, false, 0.0, 0 if size.x > size.z else 2)
	f.trim(Vector3(size.x - 0.12, 0.1, size.z - 0.12), at + Vector3(0, 0.06, 0), CHARCOAL)
	f.trim(Vector3(size.x - 0.06, 0.02, size.z - 0.06), at + Vector3(0, 0.81, 0), FELT, 0.0, Basis.IDENTITY, CLOTH)
	f.bulk(Vector3(size.x, 1.08, size.z), at + Vector3(0, 0.54, 0))
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			f.trim(Vector3(0.025, 0.28, 0.025), at + Vector3(x * (hx - 0.013), 0.94, z * (hz - 0.013)), BRONZE)
		for y: float in [0.8, 1.07]:
			f.trim(Vector3(0.025, 0.025, size.z), at + Vector3(x * (hx - 0.013), y, 0), BRONZE)
		f.pane(Vector3(0.0, 0.25, size.z - 0.05), at + Vector3(x * (hx - 0.013), 0.94, 0))
	for z: float in [-1.0, 1.0]:
		for y: float in [0.8, 1.07]:
			f.trim(Vector3(size.x, 0.025, 0.025), at + Vector3(0, y, z * (hz - 0.013)), BRONZE)
		f.pane(Vector3(size.x - 0.05, 0.25, 0.0), at + Vector3(0, 0.94, z * (hz - 0.013)))
	f.pane(Vector3(size.x - 0.05, 0.0, size.z - 0.05), at + Vector3(0, 1.075, 0))


## A case standing on the floor either side of the aisle.
static func _case(f: Fit, side: float) -> void:
	var at := Vector3(side * 3.9, 0, -3.65)
	_vitrine(f, at, Vector3(1.0, 0, 2.5))
	if side < 0.0:
		f.show("dmr_longshot", at + Vector3(0.12, 0.86, 0.1), _laid(0.0))
		f.show("axe_splitter", at + Vector3(-0.28, 0.85, 0.35), Basis(Vector3.RIGHT, -PI / 2.0) * Basis(Vector3.UP, PI / 2.0))
		for k in 3:
			_scope(f, at + Vector3(0.36, 0.86, -0.8 + k * 0.42), 1.0)
	else:
		f.show("shotgun_breacher", at + Vector3(-0.12, 0.86, 0.1), _laid(0.0))
		f.show("pistol_machine", at + Vector3(0.28, 0.86, -0.5), _laid(0.0))
		f.show("pistol_machine", at + Vector3(0.28, 0.86, 0.4), _laid(0.0))


## The left wall: blades upright on a board over low cabinets.
static func _blade_wall(f: Fit) -> void:
	var x := -HALF
	f.block(Vector3(0.5, 0.8, 7.0), Vector3(x + 0.27, 0.44, -5.4), PAINT, CHARCOAL)
	f.block(Vector3(0.56, 0.06, 7.0), Vector3(x + 0.3, 0.87, -5.4), TIMBER, OAK)
	for k in 7:
		for j in 2:
			f.trim(Vector3(0.02, 0.33, 0.94), Vector3(x + 0.53, 0.24 + j * 0.37, -8.4 + k), GRAPHITE)
			f.trim(Vector3(0.03, 0.025, 0.3), Vector3(x + 0.55, 0.33 + j * 0.37, -8.4 + k), BRONZE)
	f.block(Vector3(0.1, 2.65, 7.0), Vector3(x + 0.07, 2.3, -5.4), TIMBER, WALNUT, false, 0.0, 2)
	for z: float in [-8.9, -5.4, -1.9]:
		f.trim(Vector3(0.16, 2.65, 0.08), Vector3(x + 0.08, 2.3, z), GRAPHITE)
	f.strip(Vector3(x + 0.5, 3.68, -8.8), Vector3(x + 0.5, 3.68, -2.0), 4.2, 5.0)
	f.trim(Vector3(0.05, 0.04, 6.8), Vector3(x + 0.16, 2.5, -5.4), BRONZE)
	var kinds := ["axe_splitter", "hammer_breaker", "spear_lancer", "knife_gutter"]
	for k in 8:
		f.show(kinds[k % 4], Vector3(x + 0.24, 1.8 if k % 4 != 3 else 2.2, -8.25 + k * 0.82),
				Basis.from_scale(Vector3.ONE * 1.3))
	# Sheaths and stones on the cabinets.
	for k in 5:
		f.trim(Vector3(0.3, 0.09, 0.22), Vector3(x + 0.28, 0.945, -8.2 + k * 1.4), [OLIVE, CARD, WALNUT][k % 3])


## The right wall: ammunition by the box and the tin, on lit shelves.
static func _ammo_wall(f: Fit, accent: Color) -> void:
	var x := HALF
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	f.bulk(Vector3(0.52, 3.6, 7.0), Vector3(x - 0.26, 1.84, -5.4))
	f.block(Vector3(0.04, 3.6, 7.0), Vector3(x - 0.04, 1.84, -5.4), TIMBER, WALNUT, false, 0.0, 2)
	for k in 5:
		f.block(Vector3(0.5, 3.6, 0.05), Vector3(x - 0.27, 1.84, -8.88 + k * 1.74), BRUSHED, GRAPHITE, false)
	f.strip(Vector3(x - 0.62, 3.68, -8.8), Vector3(x - 0.62, 3.68, -2.0), 4.2, 5.0)
	var heights := [0.12, 0.82, 1.42, 1.98, 2.54, 3.1]
	var paints: Array[Color] = [accent.lerp(CARD, 0.15).darkened(0.2), CARD.darkened(0.15), Color(0.32, 0.42, 0.40, 0.0), OAK]
	for row in heights.size():
		var y: float = heights[row]
		f.trim(Vector3(0.48, 0.04, 6.96), Vector3(x - 0.27, y, -5.4), GRAPHITE)
		if row > 0:
			f.trim(Vector3(0.02, 0.05, 6.96), Vector3(x - 0.515, y, -5.4), BRONZE)
		for bay in 4:
			var z0 := -8.8 + bay * 1.74
			if row == 0:
				# Tins of loose rounds on the floor shelf.
				for k in 3:
					var tin := Vector3(x - 0.29, y + 0.21, z0 + 0.32 + k * 0.52)
					f.trim(Vector3(0.36, 0.38, 0.44), tin, OLIVE.darkened(rng.randf() * 0.2))
					f.trim(Vector3(0.38, 0.05, 0.46), tin + Vector3(0, 0.17, 0), OLIVE.darkened(0.35))
					f.trim(Vector3(0.01, 0.1, 0.24), tin + Vector3(-0.185, -0.04, 0), CARD)
				continue
			# A run of one maker's boxes, some sold, with a stripe on each.
			var paint := paints[rng.randi() % paints.size()]
			var tall := rng.randf_range(0.1, 0.14)
			var wide := rng.randf_range(0.17, 0.24)
			var many := int(1.6 / (wide + 0.015))
			for k in many:
				var high := rng.randi_range(1, 3) if rng.randf() > 0.1 else 0
				for j in high:
					var box := Vector3(x - 0.3 + rng.randf_range(-0.015, 0.015), y + 0.02 + tall * (j + 0.5), z0 + 0.03 + (wide + 0.015) * (k + 0.5))
					f.trim(Vector3(0.28, tall - 0.006, wide), box, paint.darkened(rng.randf() * 0.12))
					f.trim(Vector3(0.004, tall * 0.4, wide * 0.7), box + Vector3(-0.142, 0, 0), CARD if paint != paints[1] else accent)


## What the street sees through a window: a low oak stage, a batten screen
## with guns on it and crates at its foot.
static func _window_stage(f: Fit, side: float, accent: Color) -> void:
	var x := side * 4.75
	f.block(Vector3(5.0, 0.34, 1.35), Vector3(x, 0.21, -0.95), TIMBER, OAK)
	f.trim(Vector3(5.02, 0.03, 0.02), Vector3(x, 0.36, -0.27), accent, 1.3)
	f.block(Vector3(3.4, 1.95, 0.1), Vector3(x, 1.36, -1.5), SLATS, WALNUT, true, 0.0, 1)
	for s: float in [-1.0, 1.0]:
		f.trim(Vector3(0.07, 2.05, 0.14), Vector3(x + s * 1.72, 1.4, -1.5), BRONZE, 0.0, Basis.IDENTITY, BRUSHED)
	f.trim(Vector3(3.5, 0.07, 0.3), Vector3(x, 2.42, -1.42), BRONZE, 0.0, Basis.IDENTITY, BRUSHED)
	f.strip(Vector3(x - 1.65, 2.37, -1.3), Vector3(x + 1.65, 2.37, -1.3), 3.4, 5.0, 0.03)
	var turn := Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * 1.35)
	var stock := ["dmr_longshot", "rifle_carbine", "smg_stinger"] if side < 0.0 else ["shotgun_breacher", "rifle_scrap", "rifle_carbine"]
	for k in stock.size():
		for half: float in [-1.0, 1.0]:
			var y := 2.02 - k * 0.45
			f.show(stock[k], Vector3(x + half * 0.8, y, -1.36), turn)
			for peg: float in [-0.17, 0.17]:
				f.trim(Vector3(0.018, 0.018, 0.12), Vector3(x + half * 0.8 + peg, y - 0.045, -1.39), STEEL)
	# At its foot: field crates, one open on a bed of rounds.
	var foot := x + side * 1.75
	f.block(Vector3(0.95, 0.42, 0.55), Vector3(foot, 0.59, -0.8), PAINT, OLIVE)
	f.block(Vector3(0.8, 0.34, 0.5), Vector3(foot - side * 0.02, 0.97, -0.8), PAINT, OLIVE.darkened(0.2))
	for y: float in [0.59, 0.97]:
		for k: float in [-0.25, 0.25]:
			f.trim(Vector3(0.05, 0.1, 0.02), Vector3(foot + k, y + 0.08, -0.52), STEEL)
	f.block(Vector3(0.7, 0.3, 0.45), Vector3(x - side * 0.4, 0.53, -0.7), TIMBER, WALNUT)
	for k in 14:
		f.bar(Vector3(x - side * 0.4 - 0.28 + 0.043 * k, 0.68, -0.72), Vector3(x - side * 0.4 - 0.28 + 0.043 * k, 0.77, -0.72), 0.014, BRONZE, 6)
