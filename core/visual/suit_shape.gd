extends RefCounted
## The tactical suit's shape (Caleb's call: painted straight on the bare
## body it hugged every curve). The suit is drawn on the body's own torso
## and legs (`Human.SUITS`, `character.gdshader`), so this reshapes those
## two parts' meshes, at rest, into cloth hung over the body: each slice of
## the trunk and of each thigh is filled out to its convex hull (no cleavage
## or hollow of the back), cloth falls from the chest and the seat at a
## slant instead of following the curve back in (`drape_down`, `drape_up`),
## what still stands out at the front is eased back toward the cloth above
## and below it (`flatten`), and the whole layer sits `slack` out from the
## skin. Moves are smoothed over the mesh so no seam or step shows. Last,
## the seat is laid over as one piece of cloth (`_seat`): behind, each
## slice of the trunk and both thighs together is filled to one hull, so
## the cleft between the cheeks does not show, and below the cheeks the
## cloth hangs from them down the back of each thigh instead of tucking
## into the crease (smoothing alone would sink such narrow fills back in).
## The normals are made again from the new shape, over the torso and legs
## together so their seam shades as one, and the light shows cloth, not
## the body under it.
##
## View only, like everything a body is drawn with: the bones, the skin
## binding, each vertex's rest place for the suit's pattern (CUSTOM0) and
## every other part stay as they are. The result is made once per build and
## shared. It is worked out offline (`tools/suit_shape`, about a second a
## body) and kept in `suit_<build>_<part>.res` beside the bodies; a body
## with no baked file is shaped as it loads. Bake again whenever the bodies
## or this script change, then re-measure with `tools/body_fit` so armor
## fits over the suit.
##
## Load with `const SuitShape := preload("res://core/visual/suit_shape.gd")`.

## The parts reshaped (`Human.SLOT_NODES`).
const PARTS: Array[String] = ["PartBody", "PartLegs"]
## Bones whose skin is the trunk, and the thighs'.
const TRUNK_BONES: Array[String] = ["Hips", "Abdomen", "Torso", "Chest"]
const THIGH_BONES: Array[String] = ["UpperLeg.L", "UpperLeg.R"]
## Height of a slice, metres.
const STEP := 0.02
## Directions round a slice.
const ANGLES := 48
## How far the cloth stands off the skin, metres.
const SLACK := 0.012
## How much the cloth comes in per metre as it falls (front, then sides and
## back), and as it rises to the collarbones: lower hangs looser.
const DRAPE_DOWN_FRONT := 0.45
const DRAPE_DOWN_BACK := 0.5
const DRAPE_UP := 0.55
## How much the seat's cloth comes in per metre as it hangs from the cheeks
## down the back of a thigh, and how much lower than the crotch it reaches.
const DRAPE_SEAT := 0.25
const SEAT_DROP := 0.1
## Passes that ease the seat's normals over the faces round them.
const SEAT_NORMALS := 4
## How far what stands out at the front is eased back toward the cloth a
## hand's width above and below it (0 none, 1 all the way), and the most it
## is pulled in, metres.
const FLATTEN := 0.8
const FLATTEN_BACK := 0.8
const FLATTEN_MOST := 0.06
const FLATTEN_SPAN := 6
## The most the cloth stands out from the skin anywhere, metres.
const MOST_OUT := 0.035
## Passes of smoothing over the mesh.
const SMOOTH := 12
## How far apart, in degrees, two faces' normals may be and still be merged
## when the levels of detail are made (Godot's import default).
const LOD_MERGE_ANGLE := 25.0

## Build -> {part name: ArrayMesh}, made once.
static var _made := {}
## Off draws the bare body's shape (to compare, in dev tools).
static var enabled := true


## Puts the suit's shape on a body just instanced from `Human.rig_path`.
static func apply(rig: Node, build: String) -> void:
	if not enabled:
		return
	var skeleton := rig.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return
	if not _made.has(build):
		_made[build] = _baked(skeleton, build)
		if (_made[build] as Dictionary).is_empty():
			_made[build] = make(skeleton)
	var meshes: Dictionary = _made[build]
	for part: String in meshes:
		var node := skeleton.find_child(part, false, false) as MeshInstance3D
		if node != null:
			node.mesh = meshes[part]


## Where a build's baked part is kept.
static func baked_path(build: String, part: String) -> String:
	return "res://assets/characters/humans/suit_%s_%s.res" % [build, part]


## The baked parts, given the body's own materials back; {} if any is missing.
static func _baked(skeleton: Skeleton3D, build: String) -> Dictionary:
	var out := {}
	for part: String in PARTS:
		var path := baked_path(build, part)
		var node := skeleton.find_child(part, false, false) as MeshInstance3D
		if node == null or not ResourceLoader.exists(path):
			return {}
		var mesh := load(path) as ArrayMesh
		if mesh == null or mesh.get_surface_count() != 1:
			return {}
		mesh.surface_set_material(0, node.mesh.surface_get_material(0))
		out[part] = mesh
	return out


## Works the suit's shape out from a bare body: {part name: ArrayMesh}.
static func make(skeleton: Skeleton3D) -> Dictionary:
	# Every vertex of the parts, welded by place so a seam moves as one.
	var parts := []
	var weld := {}
	var points: Array[Vector3] = []
	var kinds: Array[int] = []  # 0 left alone, 1 trunk, 2 left thigh, 3 right thigh
	var owners: Array = []  # welded -> [[part, vertex], ...]
	for part: String in PARTS:
		var node := skeleton.find_child(part, false, false) as MeshInstance3D
		if node == null or node.mesh == null or node.mesh.get_surface_count() != 1 or node.skin == null:
			continue
		var arrays := node.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(verts.size(), 1)
		var map := PackedInt32Array()
		map.resize(verts.size())
		for v in verts.size():
			var key := Vector3i((verts[v] * 2000.0).round())
			var at: int = weld.get(key, -1)
			if at < 0:
				at = points.size()
				weld[key] = at
				points.append(verts[v])
				kinds.append(_kind(node.skin, bones, weights, v, per))
				owners.append([])
			map[v] = at
			owners[at].append([parts.size(), v])
		parts.append({"name": part, "node": node, "arrays": arrays, "map": map})
	if parts.is_empty():
		return {}
	var crotch := skeleton.get_bone_global_rest(skeleton.find_bone("LowerLeg.L")).origin.y
	crotch = lerpf(crotch, skeleton.get_bone_global_rest(skeleton.find_bone("UpperLeg.L")).origin.y, 0.8)
	var neck := skeleton.get_bone_global_rest(skeleton.find_bone("Neck")).origin.y
	var moved: Array[Vector3] = []
	moved.resize(points.size())
	for i in points.size():
		moved[i] = Vector3.ZERO
	_shape_zone(points, kinds, 1, moved, Vector2.ZERO, crotch - 0.12, neck - 0.04)
	for side in [2, 3]:
		var hip := skeleton.get_bone_global_rest(skeleton.find_bone(THIGH_BONES[side - 2])).origin
		# The seat on this side counts with the thigh, so the cloth falls
		# from it down the back of the leg instead of tucking under it.
		# Down to a hand above the knee: the knee pads hang below.
		var knee := skeleton.get_bone_global_rest(skeleton.find_bone("LowerLeg.L")).origin.y
		_shape_zone(points, kinds, side, moved, Vector2(hip.x, hip.z), knee + 0.1, INF, hip.y)
	# Smooth the moves over the mesh, so slices and zones meet without a step.
	var links := _links(parts, points.size())
	for pass_i in SMOOTH:
		var next: Array[Vector3] = moved.duplicate()
		for i in points.size():
			var around: PackedInt32Array = links[i]
			if around.is_empty():
				continue
			var sum := Vector3.ZERO
			for j in around:
				sum += moved[j]
			next[i] = moved[i].lerp(sum / float(around.size()), 0.6)
		moved = next
	var fill := _seat(skeleton, points, kinds, moved, links, crotch)
	# Face normals summed per welded place over every part, so the seam
	# where the torso meets the legs shades as one surface.
	var sums := {}
	for info: Dictionary in parts:
		var map: PackedInt32Array = info["map"]
		var index: PackedInt32Array = info["arrays"][Mesh.ARRAY_INDEX]
		for t in range(0, index.size() - 2, 3):
			var at := [map[index[t]], map[index[t + 1]], map[index[t + 2]]]
			var a: Vector3 = points[at[0]] + moved[at[0]]
			var b: Vector3 = points[at[1]] + moved[at[1]]
			var c: Vector3 = points[at[2]] + moved[at[2]]
			var face := (b - a).cross(c - a)
			for k in 3:
				sums[at[k]] = sums.get(at[k], Vector3.ZERO) + face
	# Where the seat was laid over, the walls of the cleft and the crease
	# are pressed flat into the cloth, edge on: their own faces would light
	# it as a groove still. Each takes the cloth's normal instead, faced the
	# way it was let out and eased over the faces round it.
	var cloth := {}
	for i in points.size():
		if fill[i] != Vector3.ZERO and sums.get(i, Vector3.ZERO) != Vector3.ZERO:
			var n: Vector3 = (sums[i] as Vector3).normalized()
			cloth[i] = -n if n.dot(fill[i]) < 0.0 else n
	for pass_i in SEAT_NORMALS:
		var next := {}
		for i: int in cloth:
			var n: Vector3 = cloth[i]
			var sum := n
			for j in links[i]:
				var o: Vector3 = cloth.get(j, sums.get(j, Vector3.ZERO))
				if o == Vector3.ZERO:
					continue
				o = o.normalized()
				sum += -o if o.dot(n) < 0.0 else o
			next[i] = sum.normalized()
		cloth = next
	var out := {}
	for info: Dictionary in parts:
		out[info["name"]] = _rebuild(info, points, moved, kinds, sums, cloth)
	return out


## Lays the seat over as one piece of cloth, on the shape already made: the
## trunk and both thighs behind, from the crotch to a hand above the hips,
## each slice filled to one hull (the cleft spanned), and each thigh from
## the seat down, the cloth hanging from the cheek (`DRAPE_SEAT`) over the
## crease under it. It only lets the cloth out, behind only, and is not
## smoothed (that would sink it back in): it lands on the hull, smooth
## already. Gives back what each vertex was let out by.
static func _seat(skeleton: Skeleton3D, points: Array[Vector3], kinds: Array[int], moved: Array[Vector3], links: Array,
		crotch: float) -> Array[Vector3]:
	var now: Array[Vector3] = []
	now.resize(points.size())
	for i in points.size():
		now[i] = points[i] + moved[i]
	var fill: Array[Vector3] = []
	fill.resize(points.size())
	for i in points.size():
		fill[i] = Vector3.ZERO
	var hips := skeleton.get_bone_global_rest(skeleton.find_bone("Hips")).origin.y
	var both: Array[int] = []
	for i in points.size():
		if kinds[i] != 0 and now[i].y >= crotch and now[i].y <= hips + 0.1:
			both.append(i)
	_fill_back(now, both, Vector2.ZERO, fill)
	for side in [2, 3]:
		var hip := skeleton.get_bone_global_rest(skeleton.find_bone(THIGH_BONES[side - 2])).origin
		var leg: Array[int] = []
		for i in points.size():
			var p := now[i]
			var on_side := p.x * hip.x > 0.0 and absf(p.x) > absf(hip.x) * 0.3
			if (kinds[i] == side or (kinds[i] == 1 and on_side)) and p.y >= crotch - SEAT_DROP and p.y <= hip.y:
				leg.append(i)
		_fill_back(now, leg, Vector2(hip.x, hip.z), fill)
	for i in points.size():
		moved[i] += fill[i]
	return fill


## For the vertices `take` (placed at `now`): each slice's hull round an
## upright axis through `axis`, the cloth draped down from the slice above
## behind (`DRAPE_SEAT`), and how far each must come out to it, behind
## only, kept in `fill` where it is more than what is there.
static func _fill_back(now: Array[Vector3], take: Array[int], axis: Vector2, fill: Array[Vector3]) -> void:
	if take.size() < 8:
		return
	var bottom := INF
	var top := -INF
	for i in take:
		bottom = minf(bottom, now[i].y)
		top = maxf(top, now[i].y)
	var count := int(ceil((top - bottom) / STEP)) + 1
	var slices := []
	for s in count:
		slices.append(PackedVector2Array())
	for i in take:
		var p := now[i]
		var s := clampi(int((p.y - bottom) / STEP), 0, count - 1)
		var row: PackedVector2Array = slices[s]
		row.append(Vector2(p.x - axis.x, p.z - axis.y))
		slices[s] = row
	var cloth := []
	for s in count:
		cloth.append(_hull_radii(slices[s]))
	for a in ANGLES:
		if cos(TAU * a / ANGLES) > -0.2:
			continue
		for s in range(count - 2, -1, -1):
			if cloth[s][a] > 0.0 and cloth[s + 1][a] > 0.0:
				var row: PackedFloat32Array = cloth[s]
				row[a] = maxf(row[a], cloth[s + 1][a] - DRAPE_SEAT * STEP)
				cloth[s] = row
	for i in take:
		var p := now[i]
		var flat := Vector2(p.x - axis.x, p.z - axis.y)
		var r := flat.length()
		if r < 0.001:
			continue
		# Behind only, eased in round the sides. On a thigh, not toward the
		# other leg: the legs stay two between them, and the armor's thigh
		# plates have room.
		var back := clampf((-flat.y / r - 0.2) / 0.4, 0.0, 1.0)
		if axis.x != 0.0:
			back *= clampf(1.0 - (-signf(axis.x) * flat.x / r - 0.2) / 0.3, 0.0, 1.0)
		if back <= 0.0:
			continue
		var ang := fposmod(atan2(flat.x, flat.y), TAU) / TAU * ANGLES
		var fy := clampf((p.y - bottom) / STEP - 0.5, 0.0, count - 1.0)
		var want := _sample(cloth, fy, ang, count)
		var out := minf(want - r, MOST_OUT) * back
		if out > 0.0005 and out > fill[i].length():
			fill[i] = Vector3(flat.x, 0.0, flat.y) / r * out


## 1 trunk, 2 or 3 a thigh, 0 anything else, by the bone that moves a vertex most.
static func _kind(skin: Skin, bones: PackedInt32Array, weights: PackedFloat32Array, v: int, per: int) -> int:
	var sums := [0.0, 0.0, 0.0, 0.0]
	var binds := skin.get_bind_count()
	for k in per:
		var w := weights[v * per + k]
		var bi := bones[v * per + k]
		if w <= 0.0 or bi < 0 or bi >= binds:
			continue
		var bone := String(skin.get_bind_name(bi))
		if bone in TRUNK_BONES:
			sums[1] += w
		elif bone == THIGH_BONES[0] or bone == "UpperLegTwist.L":
			sums[2] += w
		elif bone == THIGH_BONES[1] or bone == "UpperLegTwist.R":
			sums[3] += w
		else:
			sums[0] += w
	var best := 0
	for i in range(1, 4):
		if sums[i] > sums[best]:
			best = i
	return best


## Shapes one zone: slices round an upright axis through `axis` (x, z),
## each filled to its hull, draped and flattened; the move for each vertex
## goes in `moved`.
static func _shape_zone(points: Array[Vector3], kinds: Array[int], kind: int, moved: Array[Vector3], axis: Vector2,
		low: float, high: float, seat := -INF) -> void:
	var members: Array[int] = []
	var bottom := INF
	var top := -INF
	for i in points.size():
		var p := points[i]
		var with_seat := kinds[i] == 1 and p.y < seat and p.x * axis.x > 0.0 and absf(p.x) > absf(axis.x) * 0.3
		if (kinds[i] == kind or with_seat) and p.y >= low and p.y <= high:
			members.append(i)
			bottom = minf(bottom, points[i].y)
			top = maxf(top, points[i].y)
	if members.size() < 8:
		return
	var count := int(ceil((top - bottom) / STEP)) + 1
	var slices := []
	for s in count:
		slices.append(PackedVector2Array())
	for i in members:
		var p := points[i]
		var s := clampi(int((p.y - bottom) / STEP), 0, count - 1)
		# A packed array in a list is a copy: take it out, add, put it back.
		var row: PackedVector2Array = slices[s]
		row.append(Vector2(p.x - axis.x, p.z - axis.y))
		slices[s] = row
	# Each slice's hull, as a radius at each angle (0 where the slice is empty).
	var hull := []
	for s in count:
		hull.append(_hull_radii(slices[s]))
	# Cloth falls from what stands out above, and rises to what stands out below.
	var cloth := []
	for s in count:
		cloth.append((hull[s] as PackedFloat32Array).duplicate())
	for a in ANGLES:
		var front := cos(TAU * a / ANGLES) > 0.3
		var fall := (DRAPE_DOWN_FRONT if front else DRAPE_DOWN_BACK) * STEP
		for s in range(count - 2, -1, -1):
			if hull[s][a] > 0.0 and cloth[s + 1][a] > 0.0:
				var row: PackedFloat32Array = cloth[s]
				row[a] = maxf(row[a], cloth[s + 1][a] - fall)
				cloth[s] = row
		for s in range(1, count):
			if hull[s][a] > 0.0 and cloth[s - 1][a] > 0.0:
				var row: PackedFloat32Array = cloth[s]
				row[a] = maxf(row[a], cloth[s - 1][a] - DRAPE_UP * STEP)
				cloth[s] = row
	# What stands out at the front is eased back toward the cloth round it.
	var eased := []
	for s in count:
		var row := (cloth[s] as PackedFloat32Array).duplicate()
		for a in ANGLES:
			var c := cos(TAU * a / ANGLES)
			var front := maxf(c, 0.0) * FLATTEN + maxf(-c, 0.0) * FLATTEN_BACK
			if front <= 0.0 or row[a] <= 0.0:
				continue
			# The cloth a hand's width above and below, the higher of the
			# two: what stands out past both is eased back toward it.
			var mean := 0.0
			for k in [-FLATTEN_SPAN, FLATTEN_SPAN]:
				var t := clampi(s + k, 0, count - 1)
				mean = maxf(mean, cloth[t][a])
			if mean <= 0.0:
				continue
			if row[a] > mean:
				row[a] -= minf((row[a] - mean) * front, FLATTEN_MOST)
		eased.append(row)
	for i in members:
		var p := points[i]
		var flat := Vector2(p.x - axis.x, p.z - axis.y)
		var r := flat.length()
		if r < 0.001:
			continue
		# Angle 0 is the front (+Z for the pack's bodies), round toward +X.
		var ang := fposmod(atan2(flat.x, flat.y), TAU) / TAU * ANGLES
		var fy := clampf((p.y - bottom) / STEP - 0.5, 0.0, count - 1.0)
		var want := _sample(eased, fy, ang, count)
		if want <= 0.0:
			continue
		var target := want + SLACK
		var move := Vector3(flat.x, 0.0, flat.y) / r * clampf(target - r, -FLATTEN_MOST, MOST_OUT)
		# A vertex shaped by two zones (the seat) keeps the larger move out.
		if moved[i] == Vector3.ZERO or move.length() > moved[i].length():
			moved[i] = move


## The radius of a slice's convex hull at each angle, from the axis.
static func _hull_radii(points: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(ANGLES)
	if points.size() < 3:
		for p in points:
			var a := int(fposmod(atan2(p.x, p.y), TAU) / TAU * ANGLES) % ANGLES
			out[a] = maxf(out[a], p.length())
		return out
	var hull := Geometry2D.convex_hull(points)
	for a in ANGLES:
		var ang := TAU * a / ANGLES
		var dir := Vector2(sin(ang), cos(ang))
		var best := 0.0
		for k in hull.size() - 1:
			var hit: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, dir * 2.0, hull[k], hull[k + 1])
			if hit != null:
				best = maxf(best, (hit as Vector2).length())
		out[a] = best
	return out


## A radius between slices and angles.
static func _sample(rows: Array, fy: float, ang: float, count: int) -> float:
	var s0 := int(floor(fy))
	var s1 := mini(s0 + 1, count - 1)
	var ts: float = fy - s0
	var a0 := int(floor(ang)) % ANGLES
	var a1 := (a0 + 1) % ANGLES
	var ta: float = ang - floor(ang)
	var v00: float = rows[s0][a0]
	var v01: float = rows[s0][a1]
	var v10: float = rows[s1][a0]
	var v11: float = rows[s1][a1]
	if minf(minf(v00, v01), minf(v10, v11)) <= 0.0:
		return maxf(maxf(v00, v01), maxf(v10, v11)) if ts < 0.5 else maxf(v10, v11)
	return lerpf(lerpf(v00, v01, ta), lerpf(v10, v11, ta), ts)


## Each welded vertex's neighbours across every part's triangles.
static func _links(parts: Array, count: int) -> Array:
	var sets := []
	for i in count:
		sets.append({})
	for info: Dictionary in parts:
		var map: PackedInt32Array = info["map"]
		var index: PackedInt32Array = info["arrays"][Mesh.ARRAY_INDEX]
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


## The part's mesh with its vertices moved and its normals made again where
## they moved.
static func _rebuild(info: Dictionary, points: Array[Vector3], moved: Array[Vector3], kinds: Array[int],
		sums: Dictionary, cloth: Dictionary) -> ArrayMesh:
	var node: MeshInstance3D = info["node"]
	var arrays: Array = info["arrays"].duplicate()
	var map: PackedInt32Array = info["map"]
	var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for v in verts.size():
		verts[v] = points[map[v]] + moved[map[v]]
	var normals: PackedVector3Array = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	for v in normals.size():
		var shift := moved[map[v]].length()
		var made: Vector3 = sums.get(map[v], Vector3.ZERO)
		if shift > 0.0005 and made.length() > 0.0:
			made = made.normalized()
			# The pack winds its triangles the other way round: keep the
			# made normal on the side the old one faced.
			if made.dot(normals[v]) < 0.0:
				made = -made
			# The cloth's own normal, all of it in the zones: the body's
			# curves under the cloth must not show in the light.
			var share := 1.0 if kinds[map[v]] != 0 else clampf(shift / 0.006, 0.0, 1.0)
			normals[v] = normals[v].lerp(made, share).normalized()
		if cloth.has(map[v]):
			normals[v] = cloth[map[v]]
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var source := node.mesh
	# Through an ImporterMesh to make its levels of detail again, as the
	# body's import did (`meshes/generate_lods`): without them a far body
	# draws all of its triangles, the costliest part of a crowd on a
	# laptop's graphics.
	var made := ImporterMesh.new()
	made.add_surface(source.surface_get_primitive_type(0), arrays, [], {}, source.surface_get_material(0),
			source.surface_get_name(0), source.surface_get_format(0) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	made.generate_lods(LOD_MERGE_ANGLE, 0.0, [])
	return made.get_mesh()
