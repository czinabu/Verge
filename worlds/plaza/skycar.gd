extends RefCounted
## The flying cars of the Concourse's air traffic (`megacity.gd`), built in
## code like the towers they pass (`skyscraper.gd`): a lofted body with
## sculpted sides, a glazed canopy, a ducted thruster at each corner, lift
## panels under the floor, lamps at both ends. `skycar.gdshader` flies it and
## draws what is on and behind its surfaces (shut lines, the people inside).
## View only. Local space: +Z the nose, +X its left, y 0 under the floor.

## Kinds of surface, as the shader reads them (UV2.x).
const PAINT := 0
const GLASS := 1
const TRIM := 2
const METAL := 3
const HEAD := 4
const TAIL := 5
const JET := 6
const LIFT := 7
const FAN := 8
const NAV := 9
const SHELL := 10
const BOARD := 11
const CARGO := 12

## The body from tail to nose: [z, half width at the sill, at its widest, at
## the shoulder, sill height, height of the widest, of the shoulder, of the
## middle of the deck].
const BODY := [
	[-2.52, 0.60, 0.74, 0.70, 0.36, 0.56, 0.74, 0.78],
	[-2.30, 0.70, 0.86, 0.80, 0.24, 0.54, 0.80, 0.85],
	[-1.60, 0.78, 0.92, 0.84, 0.15, 0.50, 0.80, 0.87],
	[-0.70, 0.76, 0.86, 0.80, 0.12, 0.46, 0.75, 0.82],
	[0.30, 0.76, 0.86, 0.80, 0.12, 0.44, 0.70, 0.76],
	[1.20, 0.76, 0.90, 0.80, 0.15, 0.42, 0.64, 0.70],
	[1.95, 0.68, 0.84, 0.72, 0.20, 0.38, 0.54, 0.60],
	[2.40, 0.52, 0.68, 0.58, 0.25, 0.35, 0.45, 0.49],
	[2.58, 0.40, 0.54, 0.46, 0.29, 0.34, 0.40, 0.42],
]
## The canopy from back to front: [z, half width, height over the deck line].
const CANOPY := [
	[-2.02, 0.34, 0.02],
	[-1.60, 0.52, 0.18],
	[-1.00, 0.66, 0.39],
	[-0.35, 0.72, 0.51],
	[0.20, 0.72, 0.51],
	[0.75, 0.68, 0.36],
	[1.20, 0.58, 0.16],
	[1.52, 0.40, 0.01],
]
## Where the canopy springs from, under the deck's middle (m).
const SPRING := 0.10
## The thrusters on one side: [where its middle is, radius, length].
const PODS := [
	[Vector3(0.98, 0.36, 1.52), 0.25, 1.05],
	[Vector3(1.00, 0.46, -1.62), 0.32, 1.45],
]
## A thruster's outline from its nozzle to its lip: [share of its length from
## the middle, share of its radius].
const POD_LINE := [[-0.5, 0.62], [-0.44, 0.74], [-0.22, 0.94], [0.08, 1.0], [0.32, 0.98], [0.44, 0.92], [0.5, 0.80]]

var _st := SurfaceTool.new()
var _light := false


## The car as one surface's arrays, worked out on any thread. `light`: the
## version for far off.
func build(light := false) -> Array:
	_light = light
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 6 if light else 22
	_hull(along)
	_canopy(5 if light else 18, 3 if light else 9)
	for pod: Array in PODS:
		for side: float in [1.0, -1.0]:
			_pod(pod[0] * Vector3(side, 1, 1), pod[1], pod[2], side)
	_ends()
	_belly()
	if not light:
		_trimmings()
	return _st.commit_to_arrays()


## The glow round its lamps, for `skycar_glow.gdshader`: a disc a lamp.
func glow() -> Array:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		_halo(Vector3(side * 0.50, 0.375, 2.60), Vector3(0, 0, 1), 0.95, 0)
		_halo(Vector3(side * 0.50, 0.63, -2.56), Vector3(0, 0, -1), 0.75, 1)
		var pod: Array = PODS[1]
		_halo((pod[0] - Vector3(0, 0, pod[2] * 0.5)) * Vector3(side, 1, 1), Vector3(0, 0, -1), 0.80, 2)
	return _st.commit_to_arrays()


func _halo(at: Vector3, way: Vector3, radius: float, which: int) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_st.set_normal(way)
		_st.set_uv(corner)
		_st.set_uv2(Vector2(radius, which))
		_st.add_vertex(at)


## The body's two sides, deck and sills.
func _hull(along: int) -> void:
	var floor_edge: Array[PackedVector3Array] = []
	var flank: Array[PackedVector3Array] = []
	var deck: Array[PackedVector3Array] = []
	var round_steps := 2 if _light else 4
	for i in along + 1:
		var b := _at(BODY, float(i) / along)
		var z: float = b[0]
		floor_edge.append(PackedVector3Array([Vector3(b[1] - 0.12, b[4] - 0.09, z), Vector3(b[1], b[4], z)]))
		# From the sill out to the widest, in to the shoulder: a curve pulled
		# out at the middle, creased where it meets the deck.
		var side := PackedVector3Array()
		for k in round_steps + 1:
			var t := float(k) / round_steps
			var from := Vector3(b[1], b[4], z)
			var out := Vector3(b[2] * 2.0 - (b[1] + b[3]) * 0.5, b[5], z)
			var to := Vector3(b[3], b[6], z)
			side.append(from.lerp(out, t).lerp(out.lerp(to, t), t))
		flank.append(side)
		var top := PackedVector3Array()
		for k in round_steps + 1:
			var t := float(k) / round_steps
			top.append(Vector3(b[3] * (1.0 - t), lerpf(b[6], b[7], 1.0 - pow(1.0 - t, 2.2)), z))
		deck.append(top)
	for side: float in [1.0, -1.0]:
		_grid(floor_edge, TRIM, side)
		_grid(flank, PAINT, side)
		_grid(deck, PAINT, side)


func _canopy(along: int, around: int) -> void:
	var rows: Array[PackedVector3Array] = []
	for i in along + 1:
		var c := _at(CANOPY, float(i) / along)
		var base := _deck_height(c[0]) - SPRING
		var arch := PackedVector3Array()
		for k in around + 1:
			var a := PI * 0.5 * k / around
			# Fuller than a half circle, leaning in toward the roof.
			arch.append(Vector3(c[1] * pow(cos(a), 0.72) if k < around else 0.0, base + (c[2] + SPRING) * pow(sin(a), 0.86), c[0]))
		rows.append(arch)
	for side: float in [1.0, -1.0]:
		_grid(rows, GLASS, side)


## A ducted thruster: its shell, the fan down its throat, its nozzle.
func _pod(at: Vector3, radius: float, length: float, side: float) -> void:
	var sides := 4 if _light else 14
	var line: Array = [POD_LINE[0], POD_LINE[3], POD_LINE[6]] if _light else POD_LINE
	_lathe(at, line, radius, length, sides, SHELL)
	if _light:
		_disc(at + Vector3(0, 0, length * 0.5), radius * 0.8, sides, 1.0, FAN)
		_disc(at - Vector3(0, 0, length * 0.5), radius * 0.62, sides, -1.0, JET)
		return
	# The lip turns in to a throat with a fan at its end; the nozzle has a
	# metal ring and burns inside.
	_lathe(at, [[0.5, 0.80], [0.49, 0.72], [0.38, 0.70]], radius, length, sides, METAL)
	_disc(at + Vector3(0, 0, length * 0.38), radius * 0.70, sides, 1.0, FAN)
	_lathe(at, [[-0.42, 0.46], [-0.52, 0.50], [-0.52, 0.60], [-0.49, 0.64]], radius, length, sides, METAL)
	_disc(at - Vector3(0, 0, length * 0.42), radius * 0.47, sides, -1.0, JET)
	# The slot under it that holds it up, and the arm to the body.
	_box(at + Vector3(0, -radius * 0.97, 0.0), Vector3(radius * 0.62, 0.05, length * 0.46), TRIM)
	_box(at + Vector3(0, -radius * 0.97 - 0.028, 0.0), Vector3(radius * 0.40, 0.02, length * 0.40), LIFT)
	_box(at - Vector3(side * radius * 0.9, 0.0, 0), Vector3(radius * 0.8, radius * 0.55, length * 0.42), TRIM)


## The nose and the tail, with their lamps.
func _ends() -> void:
	for tail: bool in [true, false]:
		var b: Array = BODY[0] if tail else BODY[-1]
		var way := -1.0 if tail else 1.0
		var z: float = b[0]
		var ring := PackedVector3Array([Vector3(b[1] - 0.12, b[4] - 0.09, z), Vector3(b[1], b[4], z), Vector3(b[2], b[5], z),
				Vector3(b[3], b[6], z), Vector3(0, b[7], z)])
		var middle := Vector3(0, b[4] - 0.09, z)
		for side: float in [1.0, -1.0]:
			for k in ring.size() - 1:
				_facing(middle, ring[k] * Vector3(side, 1, 1), ring[k + 1] * Vector3(side, 1, 1), Vector3(0, 0, way), TRIM)
	if _light:
		# Bigger lamps: far off they are all there is to see.
		_box(Vector3(0, 0.62, -2.53), Vector3(1.36, 0.13, 0.05), TAIL)
		_box(Vector3(0, 0.375, 2.58), Vector3(1.0, 0.09, 0.05), HEAD)
		return
	# One bar of light across the tail, wrapping its corners.
	_box(Vector3(0, 0.64, -2.525), Vector3(1.30, 0.055, 0.05), TAIL)
	for side: float in [1.0, -1.0]:
		_box(Vector3(side * 0.60, 0.60, -2.52), Vector3(0.16, 0.14, 0.06), TAIL)
		# Lamp units let into the nose's corners.
		_wedge(Vector3(side * 0.50, 0.375, 2.47), Vector3(0.26, 0.055, 0.24), side * 0.55, HEAD)
	_box(Vector3(0, 0.375, 2.585), Vector3(0.70, 0.018, 0.03), HEAD)


## Under the floor: a dark belly with a keel and two lift panels.
func _belly() -> void:
	var rows := 3 if _light else 12
	for i in rows:
		var a := _at(BODY, float(i) / rows)
		var b := _at(BODY, float(i + 1) / rows)
		var p := [Vector3(a[1] - 0.12, a[4] - 0.09, a[0]), Vector3(b[1] - 0.12, b[4] - 0.09, b[0])]
		var q := [p[0] * Vector3(-1, 1, 1), p[1] * Vector3(-1, 1, 1)]
		_facing(p[0], p[1], q[1], Vector3.DOWN, TRIM)
		_facing(p[0], q[1], q[0], Vector3.DOWN, TRIM)
	for side: float in [1.0, -1.0]:
		_box(Vector3(side * 0.36, 0.035, -0.2), Vector3(0.26, 0.05, 2.1), LIFT)
	if not _light:
		_box(Vector3(0, 0.03, -0.2), Vector3(0.16, 0.10, 2.9), METAL)
		for z: float in [-1.35, 0.95]:
			_box(Vector3(0, 0.04, z), Vector3(1.24, 0.07, 0.12), METAL)


## Fins, camera stalks, side lamps, the grille, a roof aerial.
func _trimmings() -> void:
	for side: float in [1.0, -1.0]:
		var foot := Vector3(side * 0.74, 0.78, -2.02)
		_blade(foot, foot + Vector3(side * 0.13, 0.36, -0.40), 0.62, 0.30, 0.045, PAINT)
		_box(foot + Vector3(side * 0.13, 0.37, -0.40), Vector3(0.035, 0.03, 0.26), NAV)
		_wedge(Vector3(side * 0.90, 0.80, 0.88), Vector3(0.20, 0.035, 0.08), side * 0.25, TRIM)
		_wedge(Vector3(side * 1.00, 0.815, 0.86), Vector3(0.07, 0.085, 0.15), side * 0.12, PAINT)
		_box(Vector3(side * 0.80, 0.13, -0.1), Vector3(0.05, 0.05, 1.9), METAL)
		_box(Vector3(side * 0.34, 0.45, -2.53), Vector3(0.30, 0.10, 0.03), METAL)
	_box(Vector3(0, 0.285, 2.50), Vector3(0.76, 0.05, 0.16), METAL)
	_blade(Vector3(0, 1.30, -0.62), Vector3(0, 1.42, -0.76), 0.24, 0.10, 0.03, TRIM)


## The deck's middle height at `z`.
func _deck_height(z: float) -> float:
	for i in BODY.size() - 1:
		if z <= BODY[i + 1][0]:
			return lerpf(BODY[i][7], BODY[i + 1][7], (z - BODY[i][0]) / (BODY[i + 1][0] - BODY[i][0]))
	return BODY[-1][7]


## A row of `table` at `t` (0 its first, 1 its last), on a smooth curve.
static func _at(table: Array, t: float) -> PackedFloat32Array:
	var x := clampf(t, 0.0, 1.0) * (table.size() - 1)
	var i := mini(int(x), table.size() - 2)
	var f := x - i
	var out := PackedFloat32Array()
	for k in (table[0] as Array).size():
		var a: float = table[i][k]
		var b: float = table[i + 1][k]
		var before: float = table[i - 1][k] if i > 0 else a * 2.0 - b
		var after: float = table[i + 2][k] if i + 2 < table.size() else b * 2.0 - a
		out.append(cubic_interpolate(a, b, before, after, f))
	return out


## A smooth skin over `rows` (each along the car, tail first), mirrored by `side`.
func _grid(rows: Array[PackedVector3Array], kind: int, side: float) -> void:
	var normals: Array[PackedVector3Array] = []
	var last := rows.size() - 1
	var wide := rows[0].size() - 1
	for i in rows.size():
		var line := PackedVector3Array()
		for k in wide + 1:
			var along := rows[mini(i + 1, last)][k] - rows[maxi(i - 1, 0)][k]
			var up := rows[i][mini(k + 1, wide)] - rows[i][maxi(k - 1, 0)]
			var n := up.cross(along).normalized()
			# The two halves meet without a crease.
			if absf(rows[i][k].x) < 0.0001:
				n = Vector3(0, n.y, n.z).normalized()
			line.append(n)
		normals.append(line)
	var flip := Vector3(side, 1, 1)
	for i in last:
		for k in wide:
			var p := [rows[i][k] * flip, rows[i + 1][k] * flip, rows[i + 1][k + 1] * flip, rows[i][k + 1] * flip]
			var n := [normals[i][k] * flip, normals[i + 1][k] * flip, normals[i + 1][k + 1] * flip, normals[i][k + 1] * flip]
			_tri(p[0], p[1], p[2], n[0], n[1], n[2], kind)
			_tri(p[0], p[2], p[3], n[0], n[2], n[3], kind)


## A shell turned round Z at `at` from `line` ([share of `length`, share of `radius`]).
func _lathe(at: Vector3, line: Array, radius: float, length: float, sides: int, kind: int) -> void:
	for i in line.size() - 1:
		var za: float = line[i][0] * length
		var zb: float = line[i + 1][0] * length
		var ra: float = line[i][1] * radius
		var rb: float = line[i + 1][1] * radius
		# The way out from the line, on the left as it is followed forward.
		var lean := Vector2(zb - za, ra - rb).normalized()
		for s in sides:
			var a := TAU * s / sides
			var b := TAU * (s + 1) / sides
			var da := Vector3(cos(a), sin(a), 0)
			var db := Vector3(cos(b), sin(b), 0)
			var na := da * lean.x + Vector3(0, 0, lean.y)
			var nb := db * lean.x + Vector3(0, 0, lean.y)
			var p := [at + da * ra + Vector3(0, 0, za), at + db * ra + Vector3(0, 0, za), at + db * rb + Vector3(0, 0, zb), at + da * rb + Vector3(0, 0, zb)]
			var ua := Vector2(line[i][0], 0)
			var ub := Vector2(line[i + 1][0], 0)
			_tri(p[0], p[1], p[2], na, nb, nb, kind, [ua, ua, ub])
			_tri(p[0], p[2], p[3], na, nb, na, kind, [ua, ub, ub])


func _disc(at: Vector3, radius: float, sides: int, way: float, kind: int) -> void:
	var n := Vector3(0, 0, way)
	for s in sides:
		var a := TAU * s / sides
		var b := TAU * (s + 1) / sides
		_tri(at, at + Vector3(cos(a), sin(a), 0) * radius, at + Vector3(cos(b), sin(b), 0) * radius, n, n, n, kind,
				[Vector2.ZERO, Vector2(cos(a), sin(a)), Vector2(cos(b), sin(b))])


func _box(at: Vector3, size: Vector3, kind: int) -> void:
	_block(Transform3D(Basis.IDENTITY, at), size, kind)


## A box turned `yaw` outward.
func _wedge(at: Vector3, size: Vector3, yaw: float, kind: int) -> void:
	_block(Transform3D(Basis(Vector3.UP, yaw), at), size, kind)


## A thin fin from `foot` to `tip`, `chord` long at its foot, `end` at its tip.
func _blade(foot: Vector3, tip: Vector3, chord: float, end: float, thick: float, kind: int) -> void:
	var p: Array[Vector3] = []
	for spec: Array in [[foot, chord, thick], [tip, end, thick * 0.5]]:
		var at: Vector3 = spec[0]
		p.append_array([at + Vector3(0, 0, spec[1] * 0.5), at + Vector3(spec[2] * 0.5, 0, 0), at - Vector3(0, 0, spec[1] * 0.5), at - Vector3(spec[2] * 0.5, 0, 0)])
	var middle := (foot + tip) * 0.5
	for k in 4:
		var j := (k + 1) % 4
		var out := (p[k] + p[j] + p[k + 4] + p[j + 4]) * 0.25 - middle
		_facing(p[k], p[j], p[j + 4], out, kind)
		_facing(p[k], p[j + 4], p[k + 4], out, kind)
	_facing(p[4], p[5], p[6], tip - foot, kind)
	_facing(p[4], p[6], p[7], tip - foot, kind)


func _block(place: Transform3D, size: Vector3, kind: int) -> void:
	var h := size * 0.5
	for axis in 3:
		for way: float in [1.0, -1.0]:
			var n := Vector3.ZERO
			n[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var w := Vector3.ZERO
			w[(axis + 2) % 3] = h[(axis + 2) % 3]
			var c := n * h
			var p := [place * (c - u - w), place * (c + u - w), place * (c + u + w), place * (c - u + w)]
			var out := place.basis * n
			_facing(p[0], p[1], p[2], out, kind)
			_facing(p[0], p[2], p[3], out, kind)


## A flat triangle seen from the side `out` points to.
func _facing(a: Vector3, b: Vector3, c: Vector3, out: Vector3, kind: int) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot(out) < 0.0:
		n = -n
	_tri(a, b, c, n, n, n, kind)


## A triangle, wound so that it is seen from the side its normals point to.
func _tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, kind: int, uv: Array = []) -> void:
	var face := (c - a).cross(b - a)
	if face.length_squared() < 0.0000000001:
		return
	var points := [a, b, c]
	var normals := [na, nb, nc]
	var order := [0, 1, 2] if face.dot(na + nb + nc) > 0.0 else [0, 2, 1]
	for k: int in order:
		_st.set_normal(normals[k])
		_st.set_uv(uv[k] if not uv.is_empty() else Vector2.ZERO)
		_st.set_uv2(Vector2(kind, 0))
		_st.add_vertex(points[k])
