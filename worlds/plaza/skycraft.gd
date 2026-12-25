extends "res://worlds/plaza/skycar.gd"
## The bigger craft of the Concourse's air traffic, built with the car's own
## tools (`skycar.gd`) and drawn by its shader: a delivery van, a bus with
## its passengers, a cargo hauler with two containers, and the monorail's
## train cars. Each is a one-box body whose nose slopes up into its
## windscreen. View only. Local space as the car's: +Z the nose, y 0 the floor.

## Which craft, as the shader's `craft` knows them (0 is the car).
const VAN := 1
const BUS := 2
const HAULER := 3
const TRAIN := 4
const TRAIN_END := 5

## Each craft. "body": from tail to nose, [z, half width, floor, roof].
## "sill": where the glass starts (m). "screen": the windscreen is ahead of
## this z. "glass": side windows from, to. "pods" as the car's. "head" and
## "tail": the lamps on the left side, [place, size].
const CRAFT := {
	VAN: {"length": 6.2, "sill": 1.05,
		"body": [[-3.05, 0.92, 0.30, 2.06], [-2.90, 1.02, 0.14, 2.20], [-1.0, 1.05, 0.10, 2.26], [1.0, 1.05, 0.10, 2.22], [1.70, 1.03, 0.12, 2.02], [2.45, 0.96, 0.18, 1.46], [2.95, 0.84, 0.28, 1.12], [3.10, 0.74, 0.36, 1.06]],
		"screen": 1.35, "glass": Vector2(0.55, 1.35),
		"pods": [[Vector3(1.16, 0.42, 1.95), 0.32, 1.25], [Vector3(1.18, 0.52, -1.95), 0.40, 1.75]],
		"head": [Vector3(0.56, 0.74, 3.09), Vector3(0.30, 0.09, 0.08)], "tail": [Vector3(0.80, 1.20, -3.06), Vector3(0.10, 0.90, 0.05)]},
	BUS: {"length": 12.6, "sill": 1.20,
		"body": [[-6.25, 1.22, 0.42, 2.85], [-6.0, 1.36, 0.22, 3.05], [-4.0, 1.42, 0.12, 3.16], [3.6, 1.42, 0.12, 3.16], [4.9, 1.40, 0.16, 2.98], [5.75, 1.30, 0.26, 2.20], [6.20, 1.14, 0.40, 1.40], [6.32, 1.02, 0.50, 1.24]],
		"screen": 4.55, "glass": Vector2(-5.5, 4.55),
		"pods": [[Vector3(1.60, 0.50, 4.20), 0.40, 1.90], [Vector3(1.62, 0.50, 0.0), 0.40, 1.90], [Vector3(1.62, 0.62, -4.30), 0.50, 2.40]],
		"head": [Vector3(0.78, 0.80, 6.31), Vector3(0.40, 0.10, 0.08)], "tail": [Vector3(1.08, 1.20, -6.27), Vector3(0.12, 1.10, 0.05)]},
	HAULER: {"length": 16.4, "sill": 1.55,
		"body": [[4.60, 1.25, 0.30, 3.00], [4.75, 1.34, 0.16, 3.12], [5.70, 1.36, 0.14, 3.10], [6.60, 1.32, 0.18, 2.84], [7.45, 1.20, 0.28, 2.05], [8.00, 1.06, 0.42, 1.62], [8.15, 0.96, 0.52, 1.56]],
		"screen": 6.45, "glass": Vector2(5.55, 6.45),
		"pods": [[Vector3(1.72, 0.62, 6.10), 0.50, 2.30], [Vector3(1.72, 0.40, 0.75), 0.50, 2.50], [Vector3(1.72, 0.40, -6.0), 0.62, 3.00]],
		"head": [Vector3(0.70, 0.98, 8.14), Vector3(0.42, 0.13, 0.08)], "tail": [Vector3(1.02, 0.42, -8.16), Vector3(0.36, 0.20, 0.06)]},
	TRAIN: {"length": 15.4, "sill": 1.25,
		"body": [[-7.70, 1.34, 0.34, 3.10], [-7.55, 1.46, 0.30, 3.24], [7.55, 1.46, 0.30, 3.24], [7.70, 1.34, 0.34, 3.10]],
		"screen": 99.0, "glass": Vector2(-7.0, 7.0), "pods": []},
	TRAIN_END: {"length": 15.4, "sill": 1.25,
		"body": [[-7.70, 1.34, 0.34, 3.10], [-7.55, 1.46, 0.30, 3.24], [4.2, 1.46, 0.30, 3.24], [5.6, 1.42, 0.30, 3.02], [6.8, 1.28, 0.32, 2.18], [7.6, 1.04, 0.40, 1.42], [7.85, 0.86, 0.50, 1.28]],
		"screen": 4.8, "glass": Vector2(-7.0, 4.2), "pods": [],
		"head": [Vector3(0.60, 0.92, 7.84), Vector3(0.40, 0.10, 0.08)]},
}
## The hauler's containers: [middle, size].
const LOADS := [[Vector3(0, 1.92, 1.15), Vector3(2.60, 2.60, 6.1)], [Vector3(0, 1.92, -5.05), Vector3(2.60, 2.60, 6.1)]]

## Where the driver sits, from where the car's does (the shader's `cab`).
const CABS := {VAN: Vector3(0, 0.62, 0.95), HAULER: Vector3(0, 1.10, 6.0)}

var _craft: Dictionary
var _which := VAN


static func cab(which: int) -> Vector3:
	return CABS.get(which, Vector3.ZERO)


func _init(which := VAN) -> void:
	_which = which
	_craft = CRAFT[which]


func build(light := false) -> Array:
	_light = light
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell()
	for pod: Array in _craft.pods:
		for side: float in [1.0, -1.0]:
			_pod(pod[0] * Vector3(side, 1, 1), pod[1], pod[2], side)
	_lamps()
	match _which:
		VAN:
			_van()
		BUS:
			_bus()
		HAULER:
			_hauler()
		_:
			_train()
	return _st.commit_to_arrays()


func glow() -> Array:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		var flip := Vector3(side, 1, 1)
		if _craft.has("head"):
			_halo((_craft.head[0] + Vector3(0, 0, 0.05)) * flip, Vector3(0, 0, 1), 1.25, 0)
		if _craft.has("tail"):
			_halo((_craft.tail[0] - Vector3(0, 0, 0.05)) * flip, Vector3(0, 0, -1), 0.85, 1)
		if not (_craft.pods as Array).is_empty():
			var pod: Array = _craft.pods[-1]
			_halo((pod[0] - Vector3(0, 0, pod[2] * 0.5)) * flip, Vector3(0, 0, -1), pod[1] * 2.5, 2)
	return _st.commit_to_arrays()


## The one-box body: its sides under the glass, the band of side windows,
## the roof, the windscreen where the roof comes down to the nose, its ends.
func _shell() -> void:
	var body: Array = _craft.body
	var sill: float = _craft.sill
	var glass: Vector2 = _craft.glass
	# Cut where the glass starts and ends, so its edges are true.
	var cuts := PackedFloat32Array()
	for k in body.size():
		cuts.append(body[k][0])
		if not _light and k + 1 < body.size() and body[k + 1][0] - body[k][0] < 2.5:
			cuts.append((body[k][0] + body[k + 1][0]) * 0.5)
	for z: float in [glass.x, glass.y, _craft.screen]:
		if z > body[0][0] and z < body[-1][0]:
			cuts.append(z)
	cuts.sort()
	var low: Array[PackedVector3Array] = []
	var mid: Array[PackedVector3Array] = []
	var top: Array[PackedVector3Array] = []
	var at: Array[float] = []
	for z in cuts:
		if not at.is_empty() and z - at[-1] < 0.02:
			continue
		at.append(z)
		var b := _body_at(z)
		var w: float = b[0]
		var rise := maxf(b[2] - sill, 0.02)
		var under := minf(sill, b[2] - 0.02)
		low.append(PackedVector3Array([Vector3(w - 0.22, b[1], z), Vector3(w - 0.05, b[1] + 0.12, z), Vector3(w, lerpf(b[1], under, 0.45), z), Vector3(w, under, z)]))
		mid.append(PackedVector3Array([Vector3(w, under, z), Vector3(w * 0.985, under + rise * 0.40, z), Vector3(w * 0.945, under + rise * 0.76, z)]))
		top.append(PackedVector3Array([Vector3(w * 0.945, under + rise * 0.76, z), Vector3(w * 0.86, under + rise * 0.93, z), Vector3(w * 0.60, under + rise * 0.99, z), Vector3(0, under + rise, z)]))
	for side: float in [1.0, -1.0]:
		_grid(low, PAINT, side)
		for k in at.size() - 1:
			var middle := (at[k] + at[k + 1]) * 0.5
			var pair := func(rows: Array[PackedVector3Array]) -> Array[PackedVector3Array]: return rows.slice(k, k + 2)
			var ahead: bool = middle > _craft.screen
			_grid(pair.call(mid), GLASS if ahead or (middle > glass.x and middle < glass.y) else PAINT, side)
			_grid(pair.call(top), GLASS if ahead else PAINT, side)
	# The floor and the two ends.
	for k in low.size() - 1:
		var a := low[k][0]
		var b := low[k + 1][0]
		_facing(a, b, b * Vector3(-1, 1, 1), Vector3.DOWN, TRIM)
		_facing(a, b * Vector3(-1, 1, 1), a * Vector3(-1, 1, 1), Vector3.DOWN, TRIM)
	for back: bool in [true, false]:
		var i := 0 if back else low.size() - 1
		var line := low[i].duplicate()
		line.append_array(mid[i])
		line.append_array(top[i])
		var foot := Vector3(0, line[0].y, line[0].z)
		for side: float in [1.0, -1.0]:
			for k in line.size() - 1:
				_facing(foot, line[k] * Vector3(side, 1, 1), line[k + 1] * Vector3(side, 1, 1), Vector3(0, 0, -1 if back else 1), PAINT if back else TRIM)


## [half width, floor, roof] at `z`.
func _body_at(z: float) -> Vector3:
	var body: Array = _craft.body
	for i in body.size() - 1:
		if z <= body[i + 1][0]:
			var f: float = clampf((z - body[i][0]) / (body[i + 1][0] - body[i][0]), 0.0, 1.0)
			return Vector3(lerpf(body[i][1], body[i + 1][1], f), lerpf(body[i][2], body[i + 1][2], f), lerpf(body[i][3], body[i + 1][3], f))
	return Vector3(body[-1][1], body[-1][2], body[-1][3])


func _lamps() -> void:
	if not _craft.has("head"):
		return
	var bigger := 1.7 if _light else 1.0
	for side: float in [1.0, -1.0]:
		var flip := Vector3(side, 1, 1)
		_box(_craft.head[0] * flip, _craft.head[1] * Vector3(bigger, bigger, 1), HEAD)
		if _craft.has("tail"):
			_box(_craft.tail[0] * flip, _craft.tail[1] * Vector3(bigger, 1, 1), TAIL)


## Lift panels between z `from` and `to`, a keel between them.
func _lift(wide: float, from: float, to: float) -> void:
	for side: float in [1.0, -1.0]:
		_box(Vector3(side * wide * 0.5, 0.09, (from + to) * 0.5), Vector3(wide * 0.45, 0.08, to - from), LIFT)
	if not _light:
		_box(Vector3(0, 0.07, (from + to) * 0.5), Vector3(0.22, 0.16, to - from + 0.6), METAL)


func _mirrors(z: float, y: float) -> void:
	for side: float in [1.0, -1.0]:
		var w := _body_at(z).x
		_wedge(Vector3(side * (w + 0.10), y, z), Vector3(0.24, 0.04, 0.08), side * 0.2, TRIM)
		_wedge(Vector3(side * (w + 0.22), y + 0.02, z), Vector3(0.08, 0.26, 0.16), side * 0.12, TRIM)


func _van() -> void:
	_lift(0.72, -2.2, 1.8)
	if _light:
		return
	_mirrors(1.55, 1.16)
	_box(Vector3(0, 0.62, 3.10), Vector3(0.9, 0.05, 0.05), METAL)
	# Rails on the roof, a step under the back doors, nav lamps.
	for side: float in [1.0, -1.0]:
		_box(Vector3(side * 0.72, 2.30, -0.9), Vector3(0.05, 0.06, 3.0), METAL)
		_box(Vector3(side * 0.92, 2.12, -2.80), Vector3(0.05, 0.05, 0.16), NAV)
		_box(Vector3(side * 0.03, 1.24, -3.05), Vector3(0.02, 1.5, 0.03), TRIM)
	for z: float in [-2.0, -0.9, 0.2]:
		_box(Vector3(0, 2.31, z), Vector3(1.44, 0.04, 0.06), METAL)
	_box(Vector3(0, 0.32, -3.12), Vector3(1.5, 0.06, 0.22), METAL)


func _bus() -> void:
	_lift(0.95, -5.2, 4.6)
	# The lit board over the windscreen.
	_box(Vector3(0, 3.12, 4.42), Vector3(1.7, 0.26, 0.16), BOARD)
	if _light:
		return
	_mirrors(5.0, 1.55)
	for z: float in [-3.6, 0.4]:
		_box(Vector3(0, 3.24, z), Vector3(1.7, 0.20, 2.0), METAL)
		_box(Vector3(0, 3.35, z), Vector3(1.3, 0.04, 1.6), TRIM)
	_box(Vector3(0, 1.55, -6.27), Vector3(1.5, 0.7, 0.04), METAL)
	_box(Vector3(0, 0.62, 6.32), Vector3(1.4, 0.06, 0.05), METAL)
	for side: float in [1.0, -1.0]:
		_box(Vector3(side * 1.22, 2.98, -5.85), Vector3(0.06, 0.06, 0.22), NAV)


func _hauler() -> void:
	# A spine under the load, the frames that hold it, the lift under it.
	_box(Vector3(0, 0.38, -1.7), Vector3(1.5, 0.42, 12.8), METAL)
	_lift(0.62, -7.6, 4.2)
	for load: Array in LOADS:
		_box(load[0], load[1], CARGO)
		if _light:
			continue
		for end: float in [1.0, -1.0]:
			var z: float = load[0].z + end * load[1].z * 0.5
			for side: float in [1.0, -1.0]:
				_box(Vector3(side * 1.28, load[0].y, z), Vector3(0.16, 2.70, 0.16), TRIM)
			for y: float in [0.62, 3.22]:
				_box(Vector3(0, y, z), Vector3(2.6, 0.14, 0.16), TRIM)
	_box(Vector3(0, 0.42, -8.10), Vector3(2.5, 0.34, 0.12), TRIM)
	for z: float in [6.10, 0.75, -6.0]:
		_box(Vector3(0, 0.42, z), Vector3(3.0, 0.24, 0.5), TRIM)
	if _light:
		return
	_mirrors(6.55, 1.75)
	# A fairing over the cab, exhausts behind it, a row of marker lamps.
	_blade(Vector3(0, 3.08, 5.4), Vector3(0, 3.42, 5.0), 1.5, 0.5, 1.9, PAINT)
	for side: float in [1.0, -1.0]:
		_lathe(Vector3(side * 1.12, 0.9, 4.50), [[-0.5, 1.0], [0.5, 1.0]], 0.12, 0.3, 10, METAL)
		_box(Vector3(side * 1.12, 2.2, 4.48), Vector3(0.16, 2.6, 0.16), METAL)
		for z: float in [-7.4, -4.0, -0.8, 2.6]:
			_box(Vector3(side * 0.77, 0.38, z), Vector3(0.04, 0.08, 0.20), NAV)
	for x: float in [-0.7, -0.35, 0.0, 0.35, 0.7]:
		_box(Vector3(x, 3.13, 5.75), Vector3(0.10, 0.05, 0.05), BOARD)
	_box(Vector3(0, 0.76, 8.14), Vector3(1.2, 0.07, 0.06), METAL)


func _train() -> void:
	# Skirts and bogies down to the beam.
	for z: float in [-5.2, 5.0]:
		_box(Vector3(0, 0.17, z), Vector3(2.2, 0.34, 2.6), METAL)
	_box(Vector3(0, 0.24, 0), Vector3(0.7, 0.16, 7.0), TRIM)
	if _light:
		return
	for z: float in [-3.8, 0.0, 3.0]:
		_box(Vector3(0, 3.30, z), Vector3(1.6, 0.18, 1.8), METAL)
	if _which == TRAIN:
		_box(Vector3(0, 1.75, 7.72), Vector3(2.0, 2.5, 0.16), TRIM)
	_box(Vector3(0, 1.75, -7.72), Vector3(2.0, 2.5, 0.16), TRIM)
