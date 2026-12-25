extends RefCounted
## Boots instead of bare feet (Caleb's call: the suit's "boots" were the
## pack's bare foot, toes and all, painted dark). Reshapes the feet part
## (`Human.SLOT_NODES` "feet") at rest into a boot's last: each slice across
## the foot, heel to toe, becomes a rounded box as wide and tall as the foot
## there (with a toe box over the toes, rounded at the tip), so the toes,
## the arch and the dips between the tendons all go under one smooth shell
## standing `SLACK` off the skin. The top of the part,
## where it meets the legs, is left where it is, so the two still meet.
## Moves are smoothed over the mesh and the normals made again.
##
## View only, like `SuitShape`: the bones and the skin binding stay. Each
## vertex's rest place (CUSTOM0, which the shader draws the boot from) moves
## with it: left on the bare toes, the line round the sole ran up and down
## over each of them.
## Worked out once a build, by a worker ahead of the first body where it can
## be (`Look.learn_build`), and shared by all of them. What the boot looks
## like (its height up the shin, sole, laces, toe cap) is drawn by
## `character.gdshader` from the feet outfit's style (`Human.BOOTS`).
##
## Load with `const BootShape := preload("res://core/visual/boot_shape.gd")`.

const PART := "PartFeet"
## How far the boot stands off the skin, metres.
const SLACK := 0.006
## Length of a slice across the foot, metres.
const STEP := 0.01
## The least height of the toe box, metres, and how far back from the tip
## the boot starts to close round.
const TOE_BOX := 0.06
const TIP := 0.045
## Up to this height the foot is all boot; by `FREE_TOP` it is left alone.
const FREE_LOW := 0.06
const FREE_TOP := 0.1
## Passes of smoothing over the mesh, and more over the toe, where the
## toes' many vertices fold under the shell.
const SMOOTH := 6
const SMOOTH_TOE := 14
## How far apart, in degrees, two faces' normals may be and still be merged
## when the levels of detail are made (Godot's import default).
const LOD_MERGE_ANGLE := 25.0

## Build -> ArrayMesh, made once.
static var _made := {}
## Off draws the bare feet (to compare, in dev tools).
static var enabled := true


## Puts the boots' shape on a body just instanced from `Human.rig_path`.
static func apply(rig: Node, build: String) -> void:
	if not enabled:
		return
	var node := _part(rig)
	if node == null:
		return
	if not _made.has(build):
		_made[build] = make(node)
	if _made[build] != null:
		node.mesh = _made[build]


static func _part(rig: Node) -> MeshInstance3D:
	var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	return skeleton.find_child(PART, false, false) as MeshInstance3D if skeleton != null else null


## The boots' shape worked out from a bare foot part, or null.
static func make(node: MeshInstance3D) -> ArrayMesh:
	var draft := _ask(node)
	if draft == null:
		return null
	shape(draft)
	return MeshArrays.built([draft])


## The boots a build has not got yet, for a worker to `shape` and `take` to
## bring back, or null: made already, or no foot to make them from.
static func ask(rig: Node, build: String) -> MeshArrays.Draft:
	var node := _part(rig)
	return _ask(node) if enabled and node != null and not _made.has(build) else null


static func take(build: String, draft: MeshArrays.Draft) -> void:
	_made[build] = MeshArrays.built([draft])


static func _ask(node: MeshInstance3D) -> MeshArrays.Draft:
	if node.mesh == null or node.mesh.get_surface_count() != 1:
		return null
	var draft := MeshArrays.Draft.new(node.mesh, 0)
	return draft if not (draft.arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty() else null


## Shapes a bare foot into a boot. Touches nothing but `draft`: any thread.
static func shape(draft: MeshArrays.Draft) -> void:
	var arrays := draft.arrays.duplicate()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# Welded by place, so a seam moves as one.
	var weld := {}
	var points: Array[Vector3] = []
	var map := PackedInt32Array()
	map.resize(verts.size())
	for v in verts.size():
		var key := Vector3i((verts[v] * 2000.0).round())
		var at: int = weld.get(key, -1)
		if at < 0:
			at = points.size()
			weld[key] = at
			points.append(verts[v])
		map[v] = at
	var moved: Array[Vector3] = []
	moved.resize(points.size())
	for i in points.size():
		moved[i] = Vector3.ZERO
	var toe := PackedFloat32Array()
	toe.resize(points.size())
	for side in [-1.0, 1.0]:
		_shape_foot(points, moved, toe, side)
	var links := _links(arrays[Mesh.ARRAY_INDEX], map, points.size())
	for pass_i in SMOOTH + SMOOTH_TOE:
		var next: Array[Vector3] = moved.duplicate()
		for i in points.size():
			var around: PackedInt32Array = links[i]
			var weight := 0.5 if pass_i < SMOOTH else 0.5 * toe[i]
			if around.is_empty() or weight <= 0.0:
				continue
			# The toe is smoothed as places, not as moves, so its folds
			# flatten out.
			var places := pass_i >= SMOOTH
			var sum := Vector3.ZERO
			for j in around:
				sum += moved[j] + (points[j] - points[i] if places else Vector3.ZERO)
			next[i] = moved[i].lerp(sum / float(around.size()), weight)
		moved = next
	# The top stays where the legs meet it, after smoothing too.
	for i in points.size():
		moved[i] *= _free(points[i].y)
	_rebuild(arrays, map, points, moved)
	draft.arrays = arrays
	draft.level(LOD_MERGE_ANGLE)


## How much of the move a point at height `y` takes: all of it low on the
## foot, none at the top where the legs meet it.
static func _free(y: float) -> float:
	return 1.0 - smoothstep(FREE_LOW, FREE_TOP, y)


## One foot (`side` -1 or 1, its x): a boot's last laid over it. Each
## slice across the foot, heel to toe, is a rounded box (a superellipse)
## as wide as the foot is there and as tall, but never lower than a toe box
## over the toes, closing round at the tip; every vertex of the slice is
## put on it, so toes, arch and tendons all go under one smooth shell.
static func _shape_foot(points: Array[Vector3], moved: Array[Vector3], toe: PackedFloat32Array, side: float) -> void:
	var members: Array[int] = []
	var back := INF
	var front := -INF
	var mid_x := 0.0
	for i in points.size():
		var p := points[i]
		if p.x * side > 0.0 and p.y < FREE_TOP + 0.02:
			members.append(i)
			back = minf(back, p.z)
			front = maxf(front, p.z)
			mid_x += p.x
	if members.is_empty():
		return
	mid_x /= float(members.size())
	var count := int(ceil((front - back) / STEP)) + 1
	var inner: Array[float] = []
	var outer: Array[float] = []
	var top: Array[float] = []
	var low: Array[float] = []
	for s in count:
		inner.append(0.0)
		outer.append(0.0)
		top.append(0.0)
		low.append(0.0)
	for i in members:
		var p := points[i]
		var s := clampi(int((p.z - back) / STEP), 0, count - 1)
		var dx := (p.x - mid_x) * side
		outer[s] = maxf(outer[s], dx)
		inner[s] = maxf(inner[s], -dx)
		top[s] = maxf(top[s], p.y)
		low[s] = minf(low[s], p.y)
	# The widest and tallest of the neighbours, so the toes' gaps and the
	# arch fill in; then the toe box, closing round at the tip.
	var wide_in := _widest(inner, 3)
	var wide_out := _widest(outer, 3)
	var tall := _widest(top, 3)
	var length := front - back
	for s in count:
		var z := back + (s + 0.5) * STEP
		var from_tip := front - z
		var t := clampf(from_tip / TIP, 0.0, 1.0)
		var round_off := sqrt(1.0 - (1.0 - t) * (1.0 - t))
		if from_tip < length * 0.45:
			tall[s] = maxf(tall[s], TOE_BOX)
		tall[s] = low[s] + (tall[s] - low[s]) * lerpf(0.72, 1.0, round_off)
		wide_in[s] *= lerpf(0.45, 1.0, round_off)
		wide_out[s] *= lerpf(0.45, 1.0, round_off)
	for i in members:
		var p := points[i]
		var s := clampi(int((p.z - back) / STEP), 0, count - 1)
		var half_w: float = (wide_in[s] + wide_out[s]) * 0.5
		var cx: float = mid_x + side * (wide_out[s] - wide_in[s]) * 0.5
		var half_h: float = (tall[s] - low[s]) * 0.5
		var cy: float = low[s] + half_h
		var d := Vector2(p.x - cx, p.y - cy)
		var r := d.length()
		if r < 1e-5 or half_w < 1e-4 or half_h < 1e-4:
			continue
		var dir := d / r
		var want := _superellipse(dir, half_w, half_h) + SLACK
		var to := Vector3(cx + dir.x * want, cy + dir.y * want, p.z)
		# The toes' tips go under one rounded toe: nothing reaches past a
		# curve across the front, furthest out in the middle.
		var ball := maxf((wide_in[count / 2] + wide_out[count / 2]) * 0.5, 0.02)
		var across := clampf((to.x - cx) / ball, -1.2, 1.2)
		to.z = minf(to.z, front + SLACK - TIP * 0.6 * across * across)
		# The sole stays on the ground.
		to.y = maxf(to.y, low[s])
		moved[i] = to - p
		toe[i] = 1.0 - smoothstep(TIP * 0.8, TIP * 1.8, front - p.z)


## How far out a rounded box `a` wide and `b` tall (half sizes) reaches
## toward `dir`.
static func _superellipse(dir: Vector2, a: float, b: float) -> float:
	var n := 3.0
	return 1.0 / pow(pow(absf(dir.x) / a, n) + pow(absf(dir.y) / b, n), 1.0 / n)


## Each entry the largest within `span` either side.
static func _widest(values: Array[float], span: int) -> Array[float]:
	var out: Array[float] = []
	for k in values.size():
		var best := -INF
		for d in range(-span, span + 1):
			var j := k + d
			if j >= 0 and j < values.size():
				best = maxf(best, values[j])
		out.append(best)
	return out


static func _links(index: PackedInt32Array, map: PackedInt32Array, count: int) -> Array:
	var sets := []
	for i in count:
		sets.append({})
	for t in range(0, index.size() - 2, 3):
		var a := map[index[t]]
		var b := map[index[t + 1]]
		var c := map[index[t + 2]]
		sets[a][b] = true
		sets[a][c] = true
		sets[b][a] = true
		sets[b][c] = true
		sets[c][a] = true
		sets[c][b] = true
	var out := []
	for i in count:
		out.append(PackedInt32Array(sets[i].keys()))
	return out


## Moves the part's vertices and makes its normals again.
static func _rebuild(arrays: Array, map: PackedInt32Array, points: Array[Vector3], moved: Array[Vector3]) -> void:
	var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for v in verts.size():
		verts[v] = points[map[v]] + moved[map[v]]
	var sums := {}
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for t in range(0, index.size() - 2, 3):
		var a := verts[index[t]]
		var b := verts[index[t + 1]]
		var c := verts[index[t + 2]]
		var face := (b - a).cross(c - a)
		for k in 3:
			var at := map[index[t + k]]
			sums[at] = sums.get(at, Vector3.ZERO) + face
	var normals: PackedVector3Array = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	for v in normals.size():
		var made: Vector3 = sums.get(map[v], Vector3.ZERO)
		if made.length() > 0.0 and moved[map[v]].length() > 0.0005:
			made = made.normalized()
			if made.dot(normals[v]) < 0.0:
				made = -made
			normals[v] = normals[v].lerp(made, _free(points[map[v]].y)).normalized()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	if arrays[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array:
		var rest: PackedFloat32Array = (arrays[Mesh.ARRAY_CUSTOM0] as PackedFloat32Array).duplicate()
		var per := rest.size() / verts.size()
		for v in verts.size():
			for axis in 3:
				rest[v * per + axis] += moved[map[v]][axis]
		arrays[Mesh.ARRAY_CUSTOM0] = rest
