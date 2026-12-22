extends "res://core/visual/rig_model.gd"
## SCRATCH: two angular looks for the rigs, blocked out for Caleb's pick.

var style := "a"
var dark_paint := false


func back(id: String) -> Node3D:
	match kind_for(id):
		"jetpack":
			return _jet_a(id) if style == "a" else _jet_b(id)
		"wings":
			return _wings(id)
		"boots":
			return _kick(id)
	return null


# --- shape helpers ---

static func _v2(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, points.size(), 2):
		out.append(Vector2(points[i], points[i + 1]))
	return out


## Half an outline (x >= 0, top to bottom) mirrored into a whole one.
static func _mirrored(points: Array) -> PackedVector2Array:
	var half := _v2(points)
	var out := half.duplicate()
	for i in range(half.size() - 1, -1, -1):
		if half[i].x > 0.0001:
			out.append(Vector2(-half[i].x, half[i].y))
	return out


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return
	n = n.normalized()
	if n.dot(out) < 0.0:
		n = -n
		var s := b
		b = c
		c = s
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(c)
	st.set_normal(n)
	st.add_vertex(b)


static func _inset(o: PackedVector2Array, by: float) -> PackedVector2Array:
	var cw := Geometry2D.is_polygon_clockwise(o)
	var out := PackedVector2Array()
	var n := o.size()
	for i in n:
		var e0 := (o[i] - o[(i + n - 1) % n]).normalized()
		var e1 := (o[(i + 1) % n] - o[i]).normalized()
		var n0 := Vector2(-e0.y, e0.x) * (-1.0 if cw else 1.0)
		var n1 := Vector2(-e1.y, e1.x) * (-1.0 if cw else 1.0)
		var m := (n0 + n1).normalized()
		out.append(o[i] + m * by / maxf(m.dot(n0), 0.45))
	return out


## A plate cut to `o` (XY), its back at z 0 and its face at `depth`, the
## edge cut back in a hard chamfer `bevel` wide.
func _plate(o: PackedVector2Array, depth: float, bevel: float, mat: Material, both := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := _inset(o, bevel)
	var cut := minf(bevel, depth * (0.45 if both else 0.7))
	var rings := [[o, 0.0 + (cut if both else 0.0)], [o, depth - cut], [face, depth]]
	if both:
		rings.push_front([face, 0.0])
	var n := o.size()
	var cw := Geometry2D.is_polygon_clockwise(o)
	for r in rings.size() - 1:
		var p: PackedVector2Array = rings[r][0]
		var q: PackedVector2Array = rings[r + 1][0]
		for i in n:
			var j := (i + 1) % n
			var e := o[j] - o[i]
			var side2 := Vector2(e.y, -e.x) * (-1.0 if cw else 1.0)
			var out := Vector3(side2.x, side2.y, 0).normalized()
			out.z = 0.3 if r == rings.size() - 2 else (-0.3 if both and r == 0 else 0.0)
			var a := Vector3(p[i].x, p[i].y, rings[r][1])
			var b := Vector3(p[j].x, p[j].y, rings[r][1])
			var c := Vector3(q[j].x, q[j].y, rings[r + 1][1])
			var d := Vector3(q[i].x, q[i].y, rings[r + 1][1])
			_tri(st, a, b, c, out)
			_tri(st, a, c, d, out)
	for cap: Array in [[rings[-1], 1.0], [rings[0], -1.0]]:
		var pts: PackedVector2Array = cap[0][0]
		var tris := Geometry2D.triangulate_polygon(pts)
		for i in range(0, tris.size(), 3):
			var v := []
			for k in 3:
				v.append(Vector3(pts[tris[i + k]].x, pts[tris[i + k]].y, cap[0][1]))
			_tri(st, v[0], v[1], v[2], Vector3(0, 0, cap[1]))
	return _part(st, mat)


func _part(st: SurfaceTool, mat: Material) -> MeshInstance3D:
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	return part


## A hard-edged body through chamfered-rectangle sections down Y: each is
## [y, half width, half depth, chamfer, x shift, z shift].
func _hull(sections: Array, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	var mids := []
	for s: Array in sections:
		var w: float = s[1]
		var d: float = s[2]
		var c: float = minf(s[3], minf(w, d) * 0.98)
		var mid := Vector3(s[4], s[0], s[5])
		var ring := []
		for p: Vector2 in [Vector2(w - c, d), Vector2(-w + c, d), Vector2(-w, d - c), Vector2(-w, -d + c),
				Vector2(-w + c, -d), Vector2(w - c, -d), Vector2(w, -d + c), Vector2(w, d - c)]:
			ring.append(mid + Vector3(p.x, 0, p.y))
		rings.append(ring)
		mids.append(mid)
	for r in rings.size() - 1:
		for i in 8:
			var j := (i + 1) % 8
			var out: Vector3 = (rings[r][i] + rings[r][j] + rings[r + 1][i] + rings[r + 1][j]) * 0.25 - (mids[r] + mids[r + 1]) * 0.5
			_tri(st, rings[r][i], rings[r][j], rings[r + 1][j], out)
			_tri(st, rings[r][i], rings[r + 1][j], rings[r + 1][i], out)
	for e: Array in [[0, signf(mids[0].y - mids[1].y)], [rings.size() - 1, signf(mids[-1].y - mids[-2].y)]]:
		var ring: Array = rings[e[0]]
		for i in range(1, 7):
			_tri(st, ring[0], ring[i], ring[i + 1], Vector3(0, e[1], 0))
	return _part(st, mat)


func _put(root: Node3D, part: Node3D, at := Vector3.ZERO, basis := Basis.IDENTITY) -> Node3D:
	part.transform = Transform3D(basis, at)
	root.add_child(part)
	return part


## Turns a plate in XY to stand in the YZ plane, its X running back (+Z),
## its face out along `side`.
static func _side_on(side: float) -> Basis:
	return Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(side, 0, 0))


## A flat, two-paddle vectoring nozzle, or a hex one, at the root's origin
## pointing down.
func _jet_nozzle(root: Node3D, name_: String, w: float, d: float, body: Material, dark: Material, lit: Material, flame: Vector2, hex := false) -> void:
	if hex:
		_put(root, _cylinder(w * 0.8, w, 0.03, Vector3.ZERO, dark, Vector3.ZERO, 6), Vector3(0, -0.012, 0))
		_put(root, _cylinder(w * 0.75, w * 1.12, 0.05, Vector3.ZERO, body, Vector3.ZERO, 6), Vector3(0, -0.048, 0))
		_put(root, _cylinder(w * 0.9, w * 0.9, 0.004, Vector3.ZERO, lit, Vector3.ZERO, 6), Vector3(0, -0.0735, 0))
	else:
		_put(root, _hull([[0.01, w * 0.85, d * 0.85, 0.01, 0, 0], [-0.03, w * 0.9, d * 0.8, 0.01, 0, 0]], dark))
		_put(root, _hull([[-0.024, w, d, 0.012, 0, 0], [-0.06, w * 1.02, d * 0.78, 0.008, 0, 0]], body))
		_put(root, _box(Vector3(w * 1.6, 0.004, d * 1.1), Vector3(0, -0.0615, 0), lit))
		# The paddles, front and back, that steer the flame.
		for s: float in [-1.0, 1.0]:
			_put(root, _plate(_mirrored([w * 0.98, 0.0, w * 0.7, -0.042, w * 0.25, -0.032]), 0.007, 0.002, dark, true),
					Vector3(0, -0.05, s * d * 0.82 - 0.0035), Basis(Vector3.RIGHT, s * 0.22))
	var nozzle := Marker3D.new()
	nozzle.name = name_
	nozzle.position = Vector3(0, -0.075, 0)
	nozzle.set_meta("flame", flame)
	root.add_child(nozzle)


func _colors(id: String) -> Dictionary:
	var look := tier_look(id)
	if style == "a" or dark_paint:
		return {"main": _mat(Color(0.25, 0.27, 0.25)), "second": _mat(Color(0.36, 0.36, 0.31)), "dark": _mat(Color(0.075, 0.08, 0.085)),
				"steel": _mat(STEEL), "lit": _mat(look["glow"], 2.0), "mark": _mat(HAZARD), "seam": _mat(SEAM)}
	return {"main": _mat(Color(0.62, 0.63, 0.62)), "second": _mat(Color(0.2, 0.22, 0.25)), "dark": _mat(Color(0.075, 0.08, 0.09)),
			"steel": _mat(STEEL), "lit": _mat(look["glow"], 2.4), "mark": _mat(look["glow"], 1.2), "seam": _mat(SEAM)}


func _screen(root: Node3D, at: Vector3, c: Dictionary, size := Vector2(0.13, 0.13)) -> void:
	var w := size.x * 0.5 + 0.012
	var h := size.y * 0.5 + 0.012
	_put(root, _plate(_mirrored([w - 0.02, h, w, h - 0.02, w, -h + 0.02, w - 0.02, -h]), 0.006, 0.003, c.dark), at)
	var display := Marker3D.new()
	display.name = "HeatDisplay"
	display.position = at + Vector3(0, 0, 0.007)
	display.set_meta("size", size)
	root.add_child(display)


func _yoke(root: Node3D) -> void:
	_harness(root, 0.26, 0.4)


# --- A: strike pack, a stealth jet's facets ---

func _jet_a(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Jetpack"
	var c := _colors(id)
	_yoke(root)
	# The core: a coffin-cut slab, a faceted armor plate over it.
	_put(root, _plate(_mirrored([0.07, 0.205, 0.125, 0.14, 0.135, -0.05, 0.085, -0.245]), 0.075, 0.018, c.dark), Vector3(0, 0, 0.03))
	_put(root, _plate(_mirrored([0.055, 0.19, 0.105, 0.125, 0.112, -0.045, 0.066, -0.22]), 0.042, 0.02, c.main), Vector3(0, 0, 0.095))
	_screen(root, Vector3(0, 0.0, 0.135), c)
	# Intake slats over the screen, cut in a V.
	for i in 3:
		for s: float in [-1.0, 1.0]:
			_put(root, _box(Vector3(0.042, 0.006, 0.006), Vector3.ZERO, c.seam), Vector3(s * 0.021, 0.12 + i * 0.015, 0.137), Basis(Vector3.BACK, s * 0.35))
	# The tail under the screen: a keel wedge with a hazard mark.
	_put(root, _plate(_mirrored([0.045, -0.105, 0.03, -0.2, 0.012, -0.215]), 0.012, 0.005, c.second), Vector3(0, 0, 0.134))
	for i in 3:
		_put(root, _box(Vector3(0.05 - i * 0.008, 0.007, 0.003), Vector3.ZERO, c.mark), Vector3(0, -0.13 - i * 0.017, 0.146), Basis(Vector3.BACK, 0.5))
	for s: float in [-1.0, 1.0]:
		var x := s * 0.165
		# The nacelle: raked intake, broad shoulder, drawn in to a flat nozzle.
		_put(root, _hull([[0.17, 0.034, 0.03, 0.01, x - s * 0.008, 0.055], [0.09, 0.056, 0.056, 0.02, x, 0.078],
				[-0.1, 0.058, 0.058, 0.022, x, 0.078], [-0.2, 0.046, 0.044, 0.014, x, 0.07]], c.main))
		_put(root, _hull([[0.176, 0.026, 0.022, 0.007, x - s * 0.008, 0.055], [0.168, 0.026, 0.022, 0.007, x - s * 0.008, 0.055]], c.seam))
		# Armor cheek on its back, lit slot down it.
		_put(root, _plate(_v2([-0.036, 0.085, 0.036, 0.06, 0.036, -0.075, 0.012, -0.11, -0.036, -0.09]) if s > 0.0
				else _v2([0.036, 0.085, -0.036, 0.06, -0.036, -0.075, -0.012, -0.11, 0.036, -0.09]), 0.01, 0.005, c.second), Vector3(x, 0, 0.131))
		_put(root, _box(Vector3(0.005, 0.07, 0.004), Vector3.ZERO, c.lit), Vector3(x + s * 0.052, -0.02, 0.123), Basis(Vector3.UP, s * 0.78))
		_put(root, _box(Vector3(0.06, 0.03, 0.05), Vector3.ZERO, c.dark), Vector3(s * 0.115, 0.05, 0.08))
		_put(root, _box(Vector3(0.06, 0.03, 0.05), Vector3.ZERO, c.dark), Vector3(s * 0.115, -0.12, 0.08))
		# A swept tail fin out and back.
		_put(root, _plate(_v2([0.0, 0.02, 0.0, -0.1, 0.075, -0.17, 0.085, -0.115]), 0.01, 0.004, c.main, true),
				Vector3(x + s * 0.05, -0.05, 0.085), Basis(Vector3.UP, s * 0.7) * _side_on(s))
		_weapon_rail(root, s, Vector3(s * 0.15, -0.02, 0.085), 0.058, tier_look(id)["glow"])
		var n := Node3D.new()
		_put(root, n, Vector3(x, -0.2, 0.066), Basis(Vector3.FORWARD, s * nozzle_cant) * Basis(Vector3.RIGHT, -nozzle_back_cant))
		_jet_nozzle(n, "Nozzle" + ("L" if s < 0 else "R"), 0.046, 0.038, c.steel, c.dark, c.lit, Vector2(0.046, 0.7))
	return root


# --- B: exo pack, layered suit plates ---

func _jet_b(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Jetpack"
	var c := _colors(id)
	_yoke(root)
	_put(root, _plate(_mirrored([0.09, 0.2, 0.15, 0.13, 0.12, -0.06, 0.05, -0.26]), 0.05, 0.015, c.dark), Vector3(0, 0, 0.03))
	# The yoke: two shoulder-blade plates meeting in a V.
	for s: float in [-1.0, 1.0]:
		var o := _v2([0.008, 0.115, 0.05, 0.215, 0.125, 0.195, 0.168, 0.12, 0.12, 0.075, 0.075, 0.09]) if s > 0.0 \
				else _v2([-0.008, 0.115, -0.05, 0.215, -0.125, 0.195, -0.168, 0.12, -0.12, 0.075, -0.075, 0.09])
		_put(root, _plate(o, 0.045, 0.014, c.main), Vector3(0, 0, 0.075))
	# Under it, plates lapping down the spine, lit in the gaps.
	_put(root, _plate(_mirrored([0.085, 0.09, 0.1, 0.06, 0.092, -0.075, 0.05, -0.095]), 0.052, 0.014, c.second), Vector3(0, 0, 0.075))
	_screen(root, Vector3(0, 0.0, 0.126), c)
	for i in 3:
		var w := 0.082 - i * 0.016
		var y := -0.105 - i * 0.044
		_put(root, _plate(_mirrored([0.0, y - 0.012, w, y + 0.022, w * 0.92, y - 0.016, 0.0, y - 0.05]), 0.04 - i * 0.006, 0.008, c.main), Vector3(0, 0, 0.078))
		for s: float in [-1.0, 1.0]:
			_put(root, _box(Vector3(w * 0.95, 0.004, 0.004), Vector3.ZERO, c.lit), Vector3(s * w * 0.5, y + 0.012, 0.108 - i * 0.006), Basis(Vector3.BACK, s * 0.38))
	for s: float in [-1.0, 1.0]:
		var x := s * 0.152
		# The thruster housing: a slim blade of a pod under the shoulder
		# plate, a shell plate lapped over it.
		_put(root, _hull([[0.12, 0.03, 0.03, 0.012, x - s * 0.01, 0.07], [0.04, 0.046, 0.046, 0.018, x, 0.08],
				[-0.12, 0.05, 0.05, 0.02, x, 0.08], [-0.2, 0.038, 0.038, 0.014, x, 0.072]], c.second))
		for k in 2:
			var top := 0.075 - k * 0.105
			var o := [-0.04, top, 0.032, top - 0.02, 0.046, top - 0.075, 0.0, top - 0.115, -0.036, top - 0.09]
			if s < 0.0:
				for i in range(0, o.size(), 2):
					o[i] = -o[i]
			_put(root, _plate(_v2(o), 0.014, 0.006, c.main), Vector3(x, 0, 0.128 - k * 0.004), Basis(Vector3.RIGHT, 0.04))
		_put(root, _box(Vector3(0.06, 0.004, 0.004), Vector3.ZERO, c.lit), Vector3(x, -0.032, 0.133), Basis(Vector3.BACK, -s * 0.6))
		_weapon_rail(root, s, Vector3(s * 0.15, -0.02, 0.09), 0.056, tier_look(id)["glow"])
		# A main hex jet and a small one beside the spine.
		var n := Node3D.new()
		_put(root, n, Vector3(x, -0.195, 0.07), Basis(Vector3.FORWARD, s * nozzle_cant) * Basis(Vector3.RIGHT, -nozzle_back_cant))
		_jet_nozzle(n, "Nozzle" + ("L" if s < 0 else "R"), 0.042, 0.042, c.steel, c.dark, c.lit, Vector2(0.046, 0.7), true)
		_put(root, _cylinder(0.014, 0.022, 0.03, Vector3.ZERO, c.steel, Vector3.ZERO, 6), Vector3(s * 0.075, -0.2, 0.075), Basis(Vector3.RIGHT, -0.4))
	return root


# --- Boots' stabilizers ---

func _kick(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Stabilizers"
	var c := _colors(id)
	var straps := Node3D.new()
	straps.name = "Straps"
	root.add_child(straps)
	straps.add_child(_box(Vector3(0.01, 0.01, 0.01), Vector3(0, 0, 0.02), c.dark))
	_put(root, _plate(_mirrored([0.035, 0.085, 0.062, 0.04, 0.05, -0.07, 0.02, -0.115]), 0.05, 0.012, c.dark), Vector3(0, 0, 0.012))
	_put(root, _plate(_mirrored([0.022, 0.065, 0.042, 0.03, 0.032, -0.055, 0.012, -0.085]), 0.014, 0.006, c.main), Vector3(0, 0, 0.06))
	_put(root, _box(Vector3(0.005, 0.07, 0.004), Vector3(0, -0.01, 0.075), c.lit))
	for s: float in [-1.0, 1.0]:
		var n := Node3D.new()
		_put(root, n, Vector3(s * 0.072, -0.05, 0.05), Basis(Vector3.FORWARD, s * 0.22) * Basis(Vector3.RIGHT, -nozzle_back_cant))
		_put(n, _hull([[0.09, 0.012, 0.012, 0.004, 0, 0], [0.045, 0.023, 0.023, 0.008, 0, 0], [-0.01, 0.02, 0.02, 0.007, 0, 0]], c.main if style == "a" else c.second))
		_put(n, _box(Vector3(0.004, 0.035, 0.004), Vector3(s * 0.01, 0.022, 0.0225), c.lit))
		var m := Node3D.new()
		_put(n, m, Vector3(0, 0.0, 0))
		m.scale = Vector3.ONE * 0.6
		_jet_nozzle(m, "Nozzle" + ("L" if s < 0 else "R"), 0.034, 0.026, c.steel, c.dark, c.lit, Vector2(0.013, 0.2), style == "b")
		_weapon_rail(root, s, Vector3(s * 0.075, -0.02, 0.05), 0.022, tier_look(id)["glow"])
	return root


# --- Wings ---

func _wings(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "WingPack"
	var c := _colors(id)
	_yoke(root)
	if style == "a":
		_put(root, _plate(_mirrored([0.075, 0.2, 0.135, 0.13, 0.135, -0.2, 0.08, -0.28]), 0.08, 0.018, c.dark), Vector3(0, 0, 0.03))
		_put(root, _plate(_mirrored([0.06, 0.185, 0.108, 0.115, 0.1, -0.16, 0.055, -0.25]), 0.022, 0.012, c.main), Vector3(0, 0, 0.1))
		for s: float in [-1.0, 1.0]:
			_put(root, _plate(_v2([s * 0.03, -0.07, s * 0.092, -0.07, s * 0.088, -0.15, s * 0.045, -0.225]), 0.01, 0.005, c.second), Vector3(0, 0, 0.119))
			for k in 3:
				_put(root, _box(Vector3(0.036, 0.006, 0.004), Vector3.ZERO, c.seam), Vector3(s * 0.064, -0.1 - k * 0.018, 0.13), Basis(Vector3.BACK, s * 0.3))
			# The shoulder block the wing root swings from.
			_put(root, _hull([[0.13, 0.02, 0.022, 0.008, s * 0.125, 0.07], [0.08, 0.026, 0.034, 0.01, s * 0.13, 0.075], [-0.2, 0.02, 0.03, 0.01, s * 0.128, 0.075]], c.second))
		_put(root, _box(Vector3(0.007, 0.13, 0.006), Vector3(0, -0.16, 0.123), c.lit))
	else:
		_put(root, _plate(_mirrored([0.08, 0.19, 0.135, 0.13, 0.125, -0.12, 0.05, -0.28]), 0.07, 0.018, c.dark), Vector3(0, 0, 0.03))
		for s: float in [-1.0, 1.0]:
			_put(root, _plate(_v2([s * 0.008, 0.115, s * 0.05, 0.205, s * 0.11, 0.19, s * 0.142, 0.125, s * 0.12, 0.07, s * 0.075, 0.09]), 0.04, 0.012, c.main), Vector3(0, 0, 0.085))
			for k in 3:
				var y := 0.05 - k * 0.075
				_put(root, _plate(_v2([s * 0.09, y + 0.02, s * 0.132, y, s * 0.122, y - 0.07, s * 0.088, y - 0.045]), 0.024 - k * 0.003, 0.006, c.main), Vector3(0, 0, 0.09))
		_put(root, _plate(_mirrored([0.08, 0.09, 0.09, 0.06, 0.085, -0.055, 0.05, -0.08]), 0.036, 0.012, c.second), Vector3(0, 0, 0.085))
		for i in 3:
			var w := 0.075 - i * 0.015
			var y := -0.095 - i * 0.045
			_put(root, _plate(_mirrored([0.0, y - 0.012, w, y + 0.022, w * 0.92, y - 0.016, 0.0, y - 0.05]), 0.034 - i * 0.005, 0.008, c.main), Vector3(0, 0, 0.085))
			for s: float in [-1.0, 1.0]:
				_put(root, _box(Vector3(w * 0.95, 0.004, 0.004), Vector3.ZERO, c.lit), Vector3(s * w * 0.5, y + 0.012, 0.11 - i * 0.005), Basis(Vector3.BACK, s * 0.38))
	_screen(root, Vector3(0, 0.02, 0.12), c)
	var n := Node3D.new()
	_put(root, n, Vector3(0, -0.262, 0.07), Basis(Vector3.RIGHT, -nozzle_back_cant * 0.7))
	_jet_nozzle(n, "Nozzle", 0.046, 0.034, c.steel, c.dark, c.lit, Vector2(0.045, 0.5), style == "b")
	for s: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "WingL" if s < 0.0 else "WingR"
		hinge.position = Vector3(s * 0.03, -0.06, 0.075)
		var stowed := Quaternion(Vector3(1, 0, 0), PI / 2.0)
		hinge.set_meta("spread", Quaternion(Vector3(0, 1, 0), -s * 0.12) * stowed)
		hinge.set_meta("stowed", stowed)
		hinge.set_meta("stowed_span", wing_stowed_span)
		var wing := Node3D.new()
		wing.name = "Panel"
		hinge.add_child(wing)
		if style == "a":
			_wing_a(wing, s, c)
		else:
			_wing_b(wing, s, c)
		root.add_child(hinge)
		_weapon_rail(root, s, Vector3(s * 0.135, -0.08, 0.075), 0.03, tier_look(id)["glow"], wing_rail_standoff)
	set_wing_spread(root, 0.0)
	return root


## A flat plate on a wing: `o` as (out along the span, back along the
## chord), `y` its middle's height.
func _wing_plate(wing: Node3D, s: float, o: Array, thick: float, mat: Material, y := 0.0) -> void:
	var part := _plate(_v2(o), thick, thick * 0.42, mat, true)
	part.transform = Transform3D(Basis(Vector3(s, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)), Vector3(0, y - thick * 0.5, 0))
	wing.add_child(part)


func _tip_light(wing: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var tip := _box(size, at, mat)
	tip.name = "TipLight"
	wing.add_child(tip)


func _line(wing: Node3D, s: float, from: Vector2, to: Vector2, wide: float, tall: float, mat: Material) -> void:
	var a := Vector3(s * from.x, 0, from.y)
	var b := Vector3(s * to.x, 0, to.y)
	var part := _box(Vector3(a.distance_to(b), tall, wide), (a + b) * 0.5, mat)
	part.rotation.y = -atan2(b.z - a.z, b.x - a.x)
	wing.add_child(part)


## A strike wing: cranked leading edge, saw-tooth flaps, a canted tip.
func _wing_a(wing: Node3D, s: float, c: Dictionary) -> void:
	_wing_plate(wing, s, [0.0, -0.17, 0.3, -0.135, 0.46, -0.07, 1.0, 0.035, 1.05, 0.1, 0.96, 0.095, 0.0, 0.07], 0.024, c.main)
	# Flaps, each its own plate, cut in a saw-tooth.
	_wing_plate(wing, s, [0.04, 0.078, 0.34, 0.085, 0.31, 0.16, 0.2, 0.135, 0.06, 0.17], 0.014, c.second)
	_wing_plate(wing, s, [0.355, 0.087, 0.66, 0.094, 0.62, 0.17, 0.5, 0.14, 0.34, 0.165], 0.014, c.second)
	_wing_plate(wing, s, [0.675, 0.095, 0.96, 0.102, 0.9, 0.165, 0.79, 0.14, 0.65, 0.17], 0.014, c.second)
	# The spar's armored cover and a hazard mark at the crank.
	_wing_plate(wing, s, [0.0, -0.15, 0.29, -0.115, 0.42, -0.06, 0.4, -0.02, 0.0, -0.045], 0.036, c.dark)
	_wing_plate(wing, s, [0.52, -0.035, 0.6, -0.02, 0.57, 0.06, 0.49, 0.055], 0.0265, c.mark)
	_line(wing, s, Vector2(0.45, 0.0), Vector2(0.98, 0.07), 0.003, 0.0255, c.seam)
	_line(wing, s, Vector2(0.75, 0.0), Vector2(0.73, 0.09), 0.003, 0.0255, c.seam)
	_line(wing, s, Vector2(0.48, -0.066), Vector2(0.98, 0.031), 0.005, 0.01, c.lit)
	_tip_light(wing, Vector3(s * 1.02, 0, 0.07), Vector3(0.012, 0.028, 0.05), c.lit)
	var let := _plate(_v2([0.0, 0.0, 0.1, 0.0, 0.13, 0.075, 0.085, 0.075]), 0.008, 0.003, c.main, true)
	_put(wing, let, Vector3(s * 1.0, 0.0, 0.03), Basis(Vector3.BACK, -s * 0.35) * _side_on(s))


## An exo wing: a jointed arm with hard blades fanned off it.
func _wing_b(wing: Node3D, s: float, c: Dictionary) -> void:
	_wing_plate(wing, s, [0.0, -0.17, 0.42, -0.115, 0.44, -0.075, 0.4, -0.05, 0.0, -0.06], 0.034, c.main)
	_wing_plate(wing, s, [0.4, -0.108, 0.86, -0.01, 0.84, 0.02, 0.4, -0.05], 0.028, c.second)
	_put(wing, _cylinder(0.034, 0.034, 0.04, Vector3.ZERO, c.dark, Vector3.ZERO, 6), Vector3(s * 0.42, 0, -0.08))
	# Five blades, the outer ones longer and swept out further.
	var blades := 6
	for i in blades:
		var t := float(i) / (blades - 1)
		var from := Vector2(0.05, -0.08).lerp(Vector2(0.78, -0.005), t)
		var reach := lerpf(0.26, 0.32, t)
		var way := Vector2(lerpf(0.22, 0.86, t), 1.0 - t * 0.45).normalized()
		var across := Vector2(way.y, -way.x)
		var to := from + way * reach
		var wide := lerpf(0.085, 0.04, t)
		var o := []
		for p: Vector2 in [from - across * wide * 0.4, from + across * wide * 0.7, to - way * 0.05 + across * wide * 0.75, to + across * wide * 0.25, to - way * 0.09 - across * wide * 0.5]:
			o.append(p.x)
			o.append(p.y)
		_wing_plate(wing, s, o, 0.012, c.main if i % 2 == 0 else c.second, 0.004 * (i % 2) - 0.002)
		_line(wing, s, from + way * 0.05, to - way * 0.09, 0.004, 0.017, c.lit if i == 0 or i == blades - 1 else c.seam)
	_line(wing, s, Vector2(0.03, -0.168), Vector2(0.41, -0.118), 0.004, 0.012, c.lit)
	_tip_light(wing, Vector3(s * 1.0, 0, 0.13), Vector3(0.03, 0.016, 0.02), c.lit)


# --- Boot ---

func boot(id: String, s: float) -> Node3D:
	var root := Node3D.new()
	root.name = "BootL" if s < 0.0 else "BootR"
	var c := _colors(id)
	var cuff := _cuff(CUFF_RADIUS, CUFF_INNER, 0.02, CUFF_TOP - 0.005, c.main.duplicate())
	cuff.name = "Cuff"
	root.add_child(cuff)
	var strap := _cuff(CUFF_RADIUS + 0.004, CUFF_RADIUS - 0.004, 0.047, 0.063, c.dark.duplicate())
	strap.name = "CuffStrap"
	root.add_child(strap)
	var outside := Node3D.new()
	outside.name = "Side"
	root.add_child(outside)
	var turn := _side_on(s)
	var heel := Node3D.new()
	heel.name = "Heel"
	root.add_child(heel)
	var z := HEEL_Z
	if style == "a":
		_put(outside, _plate(_v2([-0.045, 0.135, 0.02, 0.15, 0.045, 0.1, 0.035, 0.02, -0.02, 0.0, -0.045, 0.05]), 0.012, 0.005, c.second), Vector3(s * 0.058, 0, 0), turn)
		_put(outside, _plate(_v2([-0.025, 0.11, 0.01, 0.12, 0.022, 0.09, 0.012, 0.05, -0.025, 0.06]), 0.006, 0.003, c.dark), Vector3(s * 0.069, 0, 0), turn)
		_put(outside, _box(Vector3(0.004, 0.006, 0.03), Vector3(s * 0.076, 0.085, -0.002), c.lit))
		_put(heel, _hull([[0.15, 0.018, 0.016, 0.006, 0, z - 0.008], [0.105, 0.034, 0.034, 0.012, 0, z + 0.004], [0.02, 0.036, 0.036, 0.013, 0, z + 0.004], [-0.012, 0.03, 0.028, 0.01, 0, z]], c.dark))
		_put(heel, _plate(_mirrored([0.012, 0.115, 0.024, 0.09, 0.022, 0.025, 0.008, 0.01]), 0.01, 0.005, c.main), Vector3(0, 0, z + 0.036))
		_put(heel, _box(Vector3(0.004, 0.05, 0.004), Vector3(0, 0.06, z + 0.047), c.lit))
		for k: float in [-1.0, 1.0]:
			_put(heel, _plate(_v2([0.0, 0.07, 0.0, 0.005, 0.055, -0.035, 0.06, 0.0]), 0.007, 0.0025, c.main, true), Vector3(k * 0.03, 0.02, z + 0.02), Basis(Vector3.UP, k * 0.5) * _side_on(k))
	else:
		for k in 3:
			_put(outside, _plate(_v2([-0.05 + k * 0.008, 0.15 - k * 0.042, 0.03, 0.158 - k * 0.042, 0.045, 0.125 - k * 0.042, 0.01, 0.098 - k * 0.042, -0.045 + k * 0.008, 0.112 - k * 0.042]),
					0.014 - k * 0.002, 0.005, c.main), Vector3(s * (0.058 + 0.0), 0, 0), turn)
		_put(outside, _box(Vector3(0.004, 0.004, 0.055), Vector3(s * 0.0705, 0.108, -0.004), c.lit))
		_put(heel, _hull([[0.15, 0.014, 0.014, 0.006, 0, z - 0.008], [0.09, 0.034, 0.03, 0.013, 0, z], [0.015, 0.036, 0.034, 0.014, 0, z + 0.002], [-0.01, 0.028, 0.028, 0.011, 0, z]], c.second))
		for k in 2:
			_put(heel, _plate(_mirrored([0.0, 0.125 - k * 0.05, 0.026, 0.105 - k * 0.05, 0.022, 0.07 - k * 0.05, 0.0, 0.05 - k * 0.05]), 0.011, 0.005, c.main), Vector3(0, 0, z + 0.031), Basis(Vector3.RIGHT, 0.06))
		_put(heel, _box(Vector3(0.036, 0.004, 0.004), Vector3(0, 0.063, z + 0.038), c.lit))
	var n := Node3D.new()
	_put(heel, n, Vector3(0, -0.005, z))
	n.scale = Vector3.ONE * 0.75
	_jet_nozzle(n, "Nozzle", 0.042, 0.036, c.steel, c.dark, c.lit, Vector2(0.036, 0.36), style == "b")
	return root
