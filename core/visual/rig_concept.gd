extends "res://core/visual/rig_model.gd"
## SCRATCH: two angular looks for the rigs, blocked out for Caleb's pick.

var style := "b"
var dark_paint := false


func back(id: String) -> Node3D:
	match kind_for(id):
		"jetpack":
			return _jet_b(id)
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


## A flat slot thruster at the root's origin pointing down, `w` and `d` its
## half width and depth: a wedge shroud that flares sideways, a lit slit
## with vanes across it, and a longer armor lip behind. Nothing round.
func _slot_jet(root: Node3D, name_: String, w: float, d: float, c: Dictionary, flame: Vector2) -> void:
	_put(root, _hull([[0.012, w * 0.84, d * 0.9, 0.006, 0, 0], [-0.034, w, d * 0.74, 0.005, 0, 0]], c.dark))
	_put(root, _box(Vector3(w * 1.8, 0.004, d * 0.86), Vector3(0, -0.0345, 0), c.lit))
	for i in 5:
		_put(root, _box(Vector3(0.0035, 0.016, d * 1.2), Vector3((i - 2) * w * 0.36, -0.034, 0), c.dark))
	for k: float in [-1.0, 1.0]:
		var drop := 0.05 if k > 0.0 else 0.038
		_put(root, _plate(_mirrored([w * 0.8, 0.006, w * 1.06, -0.026, w * 0.8, -drop, w * 0.3, -drop + 0.009]), 0.008, 0.003, c.steel, true),
				Vector3(0, 0, k * d * 0.86 - 0.004), Basis(Vector3.RIGHT, k * 0.12))
	var nozzle := Marker3D.new()
	nozzle.name = name_
	nozzle.position = Vector3(0, -0.04, 0)
	nozzle.scale = Vector3(1.5, 1.0, 0.6)
	nozzle.set_meta("flame", flame)
	root.add_child(nozzle)


## A flush lock strip for a holstered weapon on the pack's own back face.
func _lock(root: Node3D, s: float, at: Vector3, c: Dictionary) -> void:
	var basis := Basis(Vector3.BACK, -s * mount_lean)
	_put(root, _plate(_mirrored([0.007, 0.14, 0.012, 0.128, 0.012, -0.128, 0.007, -0.14]), 0.008, 0.003, c.dark), at, basis)
	for t: float in [-0.115, 0.115]:
		_put(root, _box(Vector3(0.009, 0.014, 0.003), Vector3.ZERO, c.lit), at + basis * Vector3(0, t, 0.0085), basis)
	var mount := Marker3D.new()
	mount.name = "Mount" + ("L" if s < 0.0 else "R")
	mount.basis = basis * Basis(Vector3.UP, -s * mount_turn)
	mount.position = at + Vector3(0, 0, 0.008)
	root.add_child(mount)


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
		# The thruster block: a flat wedge that splays out from under the
		# shoulder plate to a wide slot, its back cut in facets.
		var turn := Basis(Vector3.FORWARD, s * nozzle_cant)
		var block := Node3D.new()
		_put(root, block, Vector3(s * 0.142, 0.0, 0.03), turn)
		var o := [-0.026, 0.13, 0.014, 0.13, 0.034, 0.08, 0.062, -0.12, 0.05, -0.18, -0.05, -0.18, -0.052, -0.06]
		_put(block, _plate(_v2(_sided(o, s)), 0.09, 0.016, c.second))
		for k in 3:
			var top := 0.1 - k * 0.085
			var wide := 0.03 + k * 0.011
			_put(block, _plate(_v2(_sided([-0.026 - k * 0.007, top - 0.012, wide - 0.014, top, wide, top - 0.026, wide + 0.002, top - 0.074, -0.03 - k * 0.007, top - 0.1], s)),
					0.013, 0.006, c.main), Vector3(0, 0, 0.088), Basis(Vector3.RIGHT, 0.05))
		for k in 2:
			_put(block, _box(Vector3(0.05 + k * 0.012, 0.004, 0.004), Vector3(s * 0.004, 0.0 - k * 0.085, 0.092), c.lit), Vector3(s * 0.002, 0.006 - k * 0.085, 0.092), Basis(Vector3.BACK, s * 0.27))
		_lock(root, s, Vector3(s * 0.142, -0.02, 0.129), c)
		var n := Node3D.new()
		n.name = "Vector" + ("L" if s < 0 else "R")
		_put(block, n, Vector3(0, -0.186, 0.045), Basis(Vector3.RIGHT, -nozzle_back_cant))
		_slot_jet(n, "Nozzle" + ("L" if s < 0 else "R"), 0.052, 0.036, c, Vector2(0.046, 0.7))
	return root


static func _sided(o: Array, s: float) -> Array:
	var out := o.duplicate()
	for i in range(0, out.size(), 2):
		out[i] = out[i] * s
	return out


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
		_put(root, n, Vector3(s * 0.068, -0.02, 0.03), Basis(Vector3.FORWARD, s * 0.22))
		_put(n, _plate(_v2(_sided([-0.012, 0.07, 0.006, 0.07, 0.026, -0.03, 0.02, -0.05, -0.022, -0.05], s)), 0.034, 0.008, c.second))
		_put(n, _plate(_v2(_sided([-0.01, 0.05, 0.006, 0.055, 0.018, -0.012, -0.014, -0.03], s)), 0.008, 0.004, c.main), Vector3(0, 0, 0.032))
		var m := Node3D.new()
		_put(n, m, Vector3(0, -0.052, 0.016), Basis(Vector3.RIGHT, -nozzle_back_cant) * Basis.from_scale(Vector3.ONE * 0.5))
		_slot_jet(m, "Nozzle" + ("L" if s < 0 else "R"), 0.046, 0.034, c, Vector2(0.026, 0.4))
		_lock(root, s, Vector3(s * 0.075, -0.02, 0.066), c)
	return root


# --- Wings ---

func _wings(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "WingPack"
	var c := _colors(id)
	_yoke(root)
	# Two shells with an open slot between them down each side: the folded
	# wings lie in it and swing out through it, touching nothing.
	var outline := _mirrored([0.085, 0.2, 0.138, 0.14, 0.138, -0.2, 0.092, -0.285])
	_put(root, _plate(outline, 0.009, 0.003, c.dark), Vector3(0, 0, 0.026))
	_put(root, _plate(outline, 0.016, 0.01, c.dark), Vector3(0, 0, 0.096))
	_put(root, _box(Vector3(0.012, 0.47, 0.064), Vector3(0, -0.04, 0.0655), c.dark))
	_put(root, _box(Vector3(0.17, 0.018, 0.064), Vector3(0, -0.274, 0.0655), c.dark))
	for s: float in [-1.0, 1.0]:
		_put(root, _plate(_v2([s * 0.008, 0.115, s * 0.05, 0.205, s * 0.11, 0.19, s * 0.142, 0.125, s * 0.12, 0.07, s * 0.075, 0.09]), 0.03, 0.012, c.main), Vector3(0, 0, 0.106)).name = "Door" + ("L" if s < 0.0 else "R")
		for k in 3:
			var y := 0.05 - k * 0.085
			_put(root, _plate(_v2([s * 0.09, y + 0.02, s * 0.136, y, s * 0.13, y - 0.08, s * 0.088, y - 0.055]), 0.016 - k * 0.002, 0.006, c.main), Vector3(0, 0, 0.106))
	_put(root, _plate(_mirrored([0.08, 0.09, 0.09, 0.06, 0.085, -0.055, 0.05, -0.08]), 0.02, 0.01, c.second), Vector3(0, 0, 0.106))
	for i in 3:
		var w := 0.082 - i * 0.012
		var y := -0.1 - i * 0.047
		_put(root, _plate(_mirrored([0.0, y - 0.012, w, y + 0.022, w * 0.92, y - 0.016, 0.0, y - 0.05]), 0.02 - i * 0.004, 0.007, c.main), Vector3(0, 0, 0.106))
		for s: float in [-1.0, 1.0]:
			_put(root, _box(Vector3(w * 0.95, 0.004, 0.004), Vector3.ZERO, c.lit), Vector3(s * w * 0.5, y + 0.012, 0.118 - i * 0.004), Basis(Vector3.BACK, s * 0.38))
	_screen(root, Vector3(0, 0.02, 0.123), c)
	var n := Node3D.new()
	_put(root, n, Vector3(0, -0.296, 0.066), Basis(Vector3.RIGHT, -nozzle_back_cant * 0.7))
	_slot_jet(n, "Nozzle", 0.056, 0.032, c, Vector2(0.045, 0.5))
	for s: float in [-1.0, 1.0]:
		root.add_child(_jointed(s, c))
		_lock(root, s, Vector3(s * 0.112, -0.07, 0.12), c)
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


## A folding wing built to stow in the pack: a shoulder joint, an upper
## arm, an elbow, a fore arm with a tip that slides into it, and hard
## blades that lie inside the arms, each on a layer of its own. Local X runs
## out along the span, Z back toward the feet, Y out of the back.
func _jointed(s: float, c: Dictionary) -> Node3D:
	var hinge := Node3D.new()
	hinge.name = "WingL" if s < 0.0 else "WingR"
	hinge.position = Vector3(s * 0.071, 0.13, 0.078)
	var flat := Quaternion(Vector3(1, 0, 0), PI / 2.0)
	hinge.set_meta("flat", flat)
	hinge.set_meta("spread", Quaternion(Vector3(0, 1, 0), -s * 0.03) * flat)
	var arm := Node3D.new()
	arm.name = "Panel"
	hinge.add_child(arm)
	_wing_plate(arm, s, [-0.035, -0.032, 0.0, -0.05, 0.12, -0.05, 0.33, -0.04, 0.375, -0.012, 0.365, 0.034, 0.33, 0.046, 0.0, 0.05, -0.035, 0.03], 0.026, c.main)
	_wing_plate(arm, s, [0.04, -0.022, 0.2, -0.022, 0.28, 0.0, 0.2, 0.026, 0.04, 0.026], 0.030, c.dark)
	_wing_plate(arm, s, [0.305, 0.0, 0.32, -0.03, 0.35, -0.03, 0.368, 0.0, 0.35, 0.03, 0.32, 0.03], 0.031, c.dark)
	_line(arm, s, Vector2(0.0, -0.049), Vector2(0.33, -0.039), 0.004, 0.009, c.lit)
	var fore := Node3D.new()
	fore.name = "Fore"
	fore.position = Vector3(s * 0.335, 0, 0)
	arm.add_child(fore)
	_wing_plate(fore, s, [-0.03, -0.016, -0.01, -0.034, 0.26, -0.03, 0.315, -0.012, 0.315, 0.026, 0.0, 0.034, -0.03, 0.02], 0.022, c.second)
	_line(fore, s, Vector2(0.02, -0.033), Vector2(0.25, -0.029), 0.004, 0.009, c.lit)
	var tip := Node3D.new()
	tip.name = "Tip"
	fore.add_child(tip)
	tip.set_meta("in", Vector3(s * 0.02, 0, 0))
	tip.set_meta("home", Vector3(s * 0.285, 0, 0))
	_wing_plate(tip, s, [0.0, -0.018, 0.2, -0.014, 0.27, 0.004, 0.25, 0.018, 0.0, 0.02], 0.014, c.main)
	_tip_light(tip, Vector3(s * 0.262, 0, 0.006), Vector3(0.012, 0.0142, 0.01), c.lit)
	# [holder, stowed at, open at, length, width, stowed angle, open angle, layer]
	var plan := [
		[arm, 0.075, 0.115, 0.275, 0.062, 0.0, 1.34, -0.0075],
		[arm, 0.07, 0.215, 0.285, 0.06, 0.0, 1.24, 0.0],
		[arm, 0.31, 0.318, 0.295, 0.058, PI, 1.12, 0.0075],
		[fore, 0.03, 0.09, 0.27, 0.048, 0.0, 1.0, -0.0065],
		[fore, 0.29, 0.22, 0.275, 0.046, PI, 0.88, 0.0065],
		[tip, 0.0, 0.06, 0.265, 0.03, 0.0, 0.74, -0.0035],
		[tip, 0.0, 0.175, 0.265, 0.03, 0.0, 0.5, 0.0035]]
	for i in plan.size():
		var b: Array = plan[i]
		var reach: float = b[3]
		var wide: float = b[4]
		var blade := Node3D.new()
		blade.name = "Blade%d" % i
		(b[0] as Node3D).add_child(blade)
		_wing_plate(blade, s, [-0.014, -wide * 0.3, 0.02, -wide * 0.5, reach - 0.055, -wide * 0.5, reach, wide * 0.1, reach - 0.03, wide * 0.5, 0.02, wide * 0.5, -0.014, wide * 0.25],
				0.0058, c.main if i % 2 == 0 else c.second)
		_line(blade, s, Vector2(0.05, 0.0), Vector2(reach - 0.07, 0.0), 0.005, 0.0064, c.lit if i in [2, 6] else c.seam)
		blade.set_meta("in", Vector3(s * float(b[1]), b[7], 0))
		blade.set_meta("home", Vector3(s * float(b[2]), b[7], 0))
		blade.set_meta("shut", b[5])
		blade.set_meta("open", b[6])
		blade.set_meta("order", i)
	return hinge


## A joint driven home: quick, a hair past, and back.
static func _drive(t: float, from: float, to: float, over := 1.1) -> float:
	var x := clampf((t - from) / (to - from), 0.0, 1.0) - 1.0
	return 1.0 + (over + 1.0) * x * x * x + over * x * x


## Opens the wings joint by joint: the shoulder plates lift, the folded arm
## swings up out of the pack, the elbow snaps straight, and the blades fan
## out one after another. In the air the same joints answer: a tuck folds
## the elbow and shuts the fan.
static func pose_wings(back: Node3D, amount: float, roll := 0.0, trim := 0.0, sweep := 0.0, flex := 0.0, flutter := 0.0) -> void:
	var t := clampf(amount, 0.0, 1.0)
	var tuck := clampf(sweep, 0.0, 1.0)
	var lift := _drive(t, 0.0, 0.16) - 0.55 * smoothstep(0.42, 0.6, t)
	for s: float in [-1.0, 1.0]:
		var end := "L" if s < 0.0 else "R"
		var door := back.get_node_or_null("Door" + end) as Node3D
		if door != null:
			door.position = Vector3(s * 0.022 * lift, 0.012 * lift, 0.106 + 0.02 * lift)
			door.basis = Basis(Vector3.BACK, -s * 0.16 * lift) * Basis(Vector3.UP, s * 0.2 * lift)
		var hinge := back.get_node_or_null("Wing" + end) as Node3D
		if hinge == null:
			continue
		var live := smoothstep(0.88, 1.0, t)
		var swing := _drive(t, 0.1, 0.42, 0.7)
		var elbow := _drive(t, 0.36, 0.66, 0.9)
		# The arm hangs down inside the pack and swings out through its slot.
		var down := (1.0 - swing) * PI * 0.5 + (tuck * 0.55 + maxf(trim, -0.4) * 0.2) * live
		var twist := (s * roll * 0.35 - trim * 0.22 + flutter * s) * live
		var bend := s * clampf(flex, 0.0, 1.0) * 0.28 * live
		hinge.basis = Basis((hinge.get_meta("flat") as Quaternion).slerp(hinge.get_meta("spread"), clampf(swing, 0.0, 1.0))) \
				* Basis(Vector3.UP, -s * down) * Basis(Vector3.BACK, bend) * Basis(Vector3.RIGHT, twist)
		var arm := hinge.get_node("Panel") as Node3D
		var fore := arm.get_node("Fore") as Node3D
		var tip := fore.get_node("Tip") as Node3D
		# The fore arm lies flat against the upper arm on a layer of its own,
		# and only comes up level with it once it has swung clear.
		fore.basis = Basis(Vector3.UP, -s * ((1.0 - elbow) * PI + (0.26 + tuck * 0.5) * live + 0.26 * elbow * (1.0 - live)))
		fore.position.y = -0.0275 * (1.0 - smoothstep(0.72, 1.0, elbow))
		# Then the tip runs out, and the blades fan from the arms.
		tip.position = (tip.get_meta("in") as Vector3).lerp(tip.get_meta("home"), _drive(t, 0.56, 0.76, 0.6))
		for holder: Node3D in [arm, fore, tip]:
			for blade: Node3D in holder.get_children():
				if not blade.has_meta("open"):
					continue
				var order: int = blade.get_meta("order")
				var out := _drive(t, 0.62 + order * 0.028, 0.8 + order * 0.03, 1.4) * (1.0 - tuck * live * 0.72)
				blade.position = (blade.get_meta("in") as Vector3).lerp(blade.get_meta("home"), clampf(out, 0.0, 1.0))
				blade.basis = Basis(Vector3.UP, -s * lerpf(blade.get_meta("shut"), blade.get_meta("open"), out))
	back.set_meta("spread", t)


# --- Boot ---

func boot(id: String, s: float) -> Node3D:
	var root := Node3D.new()
	root.name = "BootL" if s < 0.0 else "BootR"
	var c := _colors(id)
	# The shell is laid on the leg by `fit_shell`, facet by facet.
	for part: Array in [["Cuff", c.second], ["CuffStrap", c.dark], ["CuffPlate", c.main], ["CuffLit", c.lit]]:
		var shell := MeshInstance3D.new()
		shell.name = part[0]
		shell.material_override = part[1].duplicate()
		root.add_child(shell)
	var outside := Node3D.new()
	outside.name = "Side"
	root.add_child(outside)
	# The heel thruster: a flat wedge lying along the back of the calf, wide
	# at its slot.
	var heel := Node3D.new()
	heel.name = "Heel"
	root.add_child(heel)
	_put(heel, _plate(_mirrored([0.014, 0.135, 0.024, 0.115, 0.036, 0.03, 0.034, 0.008]), 0.034, 0.009, c.second))
	for k in 2:
		_put(heel, _plate(_mirrored([0.0, 0.128 - k * 0.05, 0.017 + k * 0.007, 0.112 - k * 0.05, 0.021 + k * 0.007, 0.074 - k * 0.05, 0.0, 0.056 - k * 0.05]), 0.009, 0.004, c.main), Vector3(0, 0, 0.033 - k * 0.001))
	for k: float in [-1.0, 1.0]:
		_put(heel, _box(Vector3(0.024, 0.0035, 0.0035), Vector3.ZERO, c.lit), Vector3(k * 0.012, 0.073, 0.036), Basis(Vector3.BACK, k * 0.62))
	var n := Node3D.new()
	n.name = "Vector"
	_put(heel, n, Vector3(0, 0.004, 0.018), Basis(Vector3.RIGHT, -0.2) * Basis.from_scale(Vector3.ONE * 0.72))
	_slot_jet(n, "Nozzle", 0.046, 0.026, c, Vector2(0.036, 0.4))
	return root


## The heights up the leg the shell is fitted at, and its facets.
const SHELL_UP := [0.028, 0.05, 0.078, 0.104, 0.128]
const FACETS := 12


## Lays a boot's shell on the leg: `rings` has, for each height in
## `SHELL_UP`, how far the leg reaches out toward each facet, measured from
## the boot's origin in its own frame. `limit` is how far the inside may go.
func fit_shell(root: Node3D, s: float, rings: Array, limit: float) -> void:
	var every := range(FACETS)
	_shell(root, "Cuff", rings, limit, s, 0.002, 0.006, [0.0, 1.0], every)
	_shell(root, "CuffStrap", rings, limit, s, 0.005, 0.0085, [0.2, 0.31], every)
	# Lapped plates over the outside and shin, short of the inside.
	var over := []
	for i in FACETS:
		var a := TAU * i / FACETS
		if sin(a) * s > -0.3 and cos(a) > -0.75:
			over.append(i)
	_shell(root, "CuffPlate", rings, limit, s, 0.005, 0.0125, [0.37, 0.66, 0.70, 1.03], over)
	_shell(root, "CuffLit", rings, limit, s, 0.005, 0.0085, [0.665, 0.695], over)
	var heel := root.get_node("Heel") as Node3D
	var low := _reach(rings, 0.0, FACETS / 2)
	var high := _reach(rings, 1.0, FACETS / 2)
	var rise: float = SHELL_UP[-1] - SHELL_UP[0]
	heel.basis = Basis(Vector3.RIGHT, clampf(atan2(high - low, rise), -0.12, 0.25))
	heel.position = Vector3(0, 0, maxf(low - 0.01, high - 0.05) + 0.005)


static func _reach(rings: Array, t: float, facet: int) -> float:
	var at := clampf(t, 0.0, 1.0) * (rings.size() - 1)
	var i := mini(int(at), rings.size() - 2)
	return lerpf(rings[i][facet], rings[i + 1][facet], at - i)


## Facet 0 faces ahead (-Z), then round by the right.
static func _facet_dir(i: int) -> Vector2:
	var a := TAU * i / FACETS
	return Vector2(sin(a), -cos(a))


func _corner(rings: Array, t: float, i: int, out: float, s: float, limit: float) -> Vector3:
	var j := (i + 1) % FACETS
	var p := _facet_dir(i)
	var q := _facet_dir(j)
	var hp := _reach(rings, t, i) + out
	var hq := _reach(rings, t, j) + out
	var det := p.x * q.y - p.y * q.x
	var x := (hp * q.y - hq * p.y) / det
	var z := (p.x * hq - q.x * hp) / det
	if x * -s > limit:
		x = -s * limit
	return Vector3(x, lerpf(SHELL_UP[0], SHELL_UP[-1], t), z)


## A band of flat facets: `spans` are pairs of heights (0 to 1 up the
## shell), `facets` which sides it covers.
func _shell(root: Node3D, name_: String, rings: Array, limit: float, s: float, inside: float, outside: float, spans: Array, facets: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(0, spans.size(), 2):
		var from: float = spans[k]
		var to: float = spans[k + 1]
		var steps := 4 if to - from > 0.5 else (2 if to - from > 0.2 else 1)
		var lip := minf(0.045, (to - from) * 0.25)
		for i: int in facets:
			var h := (i + FACETS - 1) % FACETS
			var way := _facet_dir(i)
			var out := Vector3(way.x, 0, way.y)
			for step in steps:
				var a := lerpf(from + lip, to - lip, float(step) / steps)
				var b := lerpf(from + lip, to - lip, float(step + 1) / steps)
				_quad(st, _corner(rings, a, h, outside, s, limit), _corner(rings, a, i, outside, s, limit),
						_corner(rings, b, i, outside, s, limit), _corner(rings, b, h, outside, s, limit), out)
			for edge: Array in [[from, from + lip, -1.0], [to, to - lip, 1.0]]:
				_quad(st, _corner(rings, edge[0], h, inside, s, limit), _corner(rings, edge[0], i, inside, s, limit),
						_corner(rings, edge[1], i, outside, s, limit), _corner(rings, edge[1], h, outside, s, limit), out * 0.3 + Vector3(0, edge[2], 0))
			for end: Array in [[h, -1], [i, 1]]:
				if not facets.has((i + end[1] + FACETS) % FACETS):
					var other := _facet_dir((i + end[1] + FACETS) % FACETS)
					_quad(st, _corner(rings, from, end[0], inside, s, limit), _corner(rings, to, end[0], inside, s, limit),
							_corner(rings, to - lip, end[0], outside, s, limit), _corner(rings, from + lip, end[0], outside, s, limit),
							Vector3(other.x, 0, other.y) - out * 0.5)
	(root.get_node(name_) as MeshInstance3D).mesh = st.commit()


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	_tri(st, a, b, c, out)
	_tri(st, a, c, d, out)
