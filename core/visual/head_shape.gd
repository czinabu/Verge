extends RefCounted
## People's heads: more hairstyles and facial hair than the pack's meshes
## (`Human.STYLES`, `Human.FACIAL`), and face shapes (`Human.FACES`).
##
## A style names its meshes as "Hair_Long" (worn as made) or "Hair_Long:bob"
## (a cut of it, `_cut`). A cut only takes away, folds or moves what is
## there: whole strands and buns are dropped or moved as one piece, so a
## cut never opens a hole in a strand. A face shape moves the head's skin
## and everything on it (brows, hair, beard) by one smooth field set
## around the eyes, so a beard follows the jaw it sits on; the eyes move
## whole and the neck's edge stays where it is, so the head still meets
## the body.
##
## View only, like everything a body is drawn with: the bones and skin
## binding stay as they are. Each cut and shape is made once per build and
## shared.
##
## Load with `const HeadShape := preload("res://core/visual/head_shape.gd")`.

## The pack's hair is all made on the first build's head: the middle of
## that head, where a cut lifts hair from.
const HAIR_CENTRE := Vector3(0.0, 1.7, -0.01)
## The parts of a face a shape moves, in metres and scales: "jaw" (width
## below the cheeks), "cheeks" (width under the eyes), "length" (of the
## face below the eyes), "chin" (forward), "chin_down", "brow" (forward).
const FACE_PARTS: Array[String] = ["jaw", "cheeks", "length", "chin", "chin_down", "brow"]
## How far from the neck's edge the skin starts to move, metres.
const SEAM_FREE := 0.035
## How far apart, in degrees, two faces' normals may be and still be merged
## when the levels of detail are made (Godot's import default).
const LOD_MERGE_ANGLE := 25.0

## "build/part/cut/face" -> ArrayMesh, made once.
static var _made := {}
## The same keys -> the `Job` a worker still has (`prepare`).
static var _jobs := {}
## Build -> {node name: `Source`} of its head and the pack's hair, noted from
## the first body built (`learn`).
static var _sources := {}
## Build -> {"eyes": Vector3, "seam": PackedVector3Array}, head space.
static var _frames := {}


## A mesh cuts and shapes are made from: the pack's, and the skin it is bound by.
class Source extends RefCounted:
	var name := ""
	var mesh: Mesh
	var skin: Skin


## One head or hair to be cut and shaped (`_work`), written down on the main
## thread and made into a mesh there (`_finish`): the work between is all
## plain arrays, so a worker may do it.
class Job extends RefCounted:
	var cut := ""
	var face := {}
	var frame := {}
	## The head bone's bind (`_head_bind`), null when the mesh has none.
	var bind: Variant = null
	## For each surface: {"arrays", "lods", "eye", "kind", "flags", "material", "name"}.
	var surfaces := []
	var task := -1


## Puts a look's hair and face on a body just instanced from
## `Human.rig_path`: a copy of each hair mesh `specs` names, cut and shaped,
## and the head shaped by `face` ({} keeps it). Returns the names of the
## hair nodes made; the pack's own hair nodes are left for the caller to
## take away.
static func dress(skeleton: Skeleton3D, build: String, specs: Array, face_id: String, face: Dictionary) -> Array[String]:
	var made: Array[String] = []
	learn(skeleton, build)
	var head := skeleton.find_child("PartHead", false, false) as MeshInstance3D
	for spec: String in specs:
		var bits := spec.split(":")
		var base := skeleton.find_child(bits[0], false, false) as MeshInstance3D
		if base == null or base.mesh == null:
			continue
		var node := base.duplicate() as MeshInstance3D
		node.name = "Worn_" + spec.replace(":", "_")
		node.mesh = _mesh(build, base, bits[1] if bits.size() > 1 else "", face_id, face)
		skeleton.add_child(node)
		made.append(String(node.name))
	if head != null:
		head.mesh = _mesh(build, head, "", face_id, face)
	return made


## Notes a build's head and hair from a body just instanced from
## `Human.rig_path`, for `prepare` to work from before anyone is dressed.
static func learn(skeleton: Skeleton3D, build: String) -> void:
	var head := skeleton.find_child("PartHead", false, false) as MeshInstance3D
	var known: Source = (_sources.get(build, {}) as Dictionary).get("PartHead")
	if _sources.has(build) and (head == null or (known != null and known.mesh == head.mesh)):
		return
	var found := {}
	for child in skeleton.get_children():
		var node := child as MeshInstance3D
		if node != null and node.mesh != null and (node.name == "PartHead" or String(node.name).begins_with("Hair_")):
			found[String(node.name)] = _source(node)
	_sources[build] = found


static func _source(node: MeshInstance3D) -> Source:
	var source := Source.new()
	source.name = String(node.name)
	source.mesh = node.mesh
	source.skin = node.skin
	return source


## Whether a build's head and hair are noted (`learn`).
static func knows(build: String) -> bool:
	return _sources.has(build)


## Puts workers on what a look needs that is not made yet, so whoever is
## dressed in it later (`dress`) does not wait: a crowd's heads are worked out
## side by side while others are being dressed. True when there is nothing
## left to wait for. Only for a build that is known (`learn`).
static func prepare(build: String, specs: Array, face_id: String, face: Dictionary) -> bool:
	var sources: Dictionary = _sources.get(build, {})
	var ready := true
	for spec: String in specs + ["PartHead"]:
		var bits := spec.split(":")
		var source: Source = sources.get(bits[0])
		var cut := bits[1] if bits.size() > 1 else ""
		if source == null or (cut == "" and face.is_empty()):
			continue
		var key := _key(build, source, cut, face_id)
		if _made.has(key):
			continue
		var job: Job = _jobs.get(key)
		if job == null:
			job = _ask(build, source, cut, face)
			job.task = WorkerThreadPool.add_task(_work.bind(job), false, "A head shaped")
			_jobs[key] = job
		if not WorkerThreadPool.is_task_completed(job.task):
			ready = false
	return ready


## Waits for the workers still on a head (`Look` calls it as it leaves).
static func release() -> void:
	for job: Job in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(job.task)
	_jobs.clear()


static func _key(build: String, source: Source, cut: String, face_id: String) -> String:
	return "%s/%s/%s/%s" % [build, source.mesh.resource_name if source.mesh.resource_name != "" else source.name, cut, face_id]


## A part's mesh with a cut and a face shape, made once.
static func _mesh(build: String, node: MeshInstance3D, cut: String, face_id: String, face: Dictionary) -> Mesh:
	if cut == "" and face.is_empty():
		return node.mesh
	var source := _source(node)
	var key := _key(build, source, cut, face_id)
	if not _made.has(key):
		var job: Job = _jobs.get(key)
		if job != null:
			WorkerThreadPool.wait_for_task_completion(job.task)
			_jobs.erase(key)
		else:
			job = _ask(build, source, cut, face)
			_work(job)
		_made[key] = _finish(job)
	return _made[key]


## Writes down what `_work` needs to make `source` into another head or hair.
static func _ask(build: String, source: Source, cut: String, face: Dictionary) -> Job:
	var job := Job.new()
	job.cut = cut
	job.frame = _frame(build)
	job.face = face if not job.frame.is_empty() else {}
	job.bind = _head_bind(source.skin)
	for s in source.mesh.get_surface_count():
		var material := source.mesh.surface_get_material(s)
		job.surfaces.append({
			"arrays": MeshArrays.of(source.mesh, s),
			"lods": {},
			"eye": material != null and String(material.resource_name).contains("Eye"),
			"kind": source.mesh.surface_get_primitive_type(s),
			"flags": source.mesh.surface_get_format(s) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES,
			"material": material,
			"name": source.mesh.surface_get_name(s),
		})
	return job


## Cuts and shapes a job's surfaces and makes their levels of detail again,
## as the pack's import did: without them a far head draws all its triangles.
## Touches nothing but the job, so it may run on a worker.
static func _work(job: Job) -> void:
	for surface: Dictionary in job.surfaces:
		var arrays: Array = (surface["arrays"] as Array).duplicate()
		if job.cut != "":
			arrays = _cut(arrays, job.cut)
		if not job.face.is_empty() and job.bind != null:
			arrays[Mesh.ARRAY_VERTEX] = _shape(arrays[Mesh.ARRAY_VERTEX], job.bind, job.face, job.frame, surface["eye"])
		surface["arrays"] = arrays
		var leveled := ImporterMesh.new()
		leveled.add_surface(surface["kind"], arrays, [], {}, null, "", surface["flags"])
		leveled.generate_lods(LOD_MERGE_ANGLE, 0.0, [])
		for lod in leveled.get_surface_lod_count(0):
			surface["lods"][leveled.get_surface_lod_size(0, lod)] = leveled.get_surface_lod_indices(0, lod)


## The mesh of a job that is done.
static func _finish(job: Job) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for surface: Dictionary in job.surfaces:
		var s := mesh.get_surface_count()
		mesh.add_surface_from_arrays(surface["kind"], surface["arrays"], [], surface["lods"], surface["flags"])
		mesh.surface_set_material(s, surface["material"])
		mesh.surface_set_name(s, surface["name"])
	for s in job.surfaces.size():
		MeshArrays.keep(mesh, s, job.surfaces[s]["arrays"])
	return mesh


## Where a mesh's points are in the head bone's own space: its skin's bind
## for the head (the hair is bound from the first build's head, so this
## puts every mesh on the same footing). Null when it has none.
static func _head_bind(skin: Skin) -> Variant:
	if skin == null:
		return null
	for i in skin.get_bind_count():
		if skin.get_bind_name(i) == "Head":
			return skin.get_bind_pose(i)
	return null


## A build's head in head space: the middle of the eyes and the points of
## the neck's edge (the skin's open edge, which the body meets).
static func _frame(build: String) -> Dictionary:
	if _frames.has(build):
		return _frames[build]
	var out := {}
	var head: Source = (_sources.get(build, {}) as Dictionary).get("PartHead")
	var bind: Variant = _head_bind(head.skin) if head != null else null
	if bind != null:
		var eyes := Vector3.ZERO
		var seam := PackedVector3Array()
		for s in head.mesh.get_surface_count():
			var material := head.mesh.surface_get_material(s)
			var named := String(material.resource_name) if material else ""
			var arrays := MeshArrays.of(head.mesh, s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if named.contains("Eye"):
				for v in verts:
					eyes += bind * v
				eyes /= maxf(verts.size(), 1.0)
				eyes.x = 0.0
			elif not named.contains("Hair"):
				for v in _open_edge(verts, arrays[Mesh.ARRAY_INDEX]):
					seam.append(bind * v)
		if eyes != Vector3.ZERO and not seam.is_empty():
			out = {"eyes": eyes, "seam": seam}
	_frames[build] = out
	return out


## The points on a surface's open edge: welded edges only one triangle uses.
static func _open_edge(verts: PackedVector3Array, index: PackedInt32Array) -> PackedVector3Array:
	var weld := {}
	var ids := PackedInt32Array()
	ids.resize(verts.size())
	for v in verts.size():
		var key := Vector3i((verts[v] * 5000.0).round())
		if not weld.has(key):
			weld[key] = v
		ids[v] = weld[key]
	var edges := {}
	for t in range(0, index.size() - 2, 3):
		for e in 3:
			var a := ids[index[t + e]]
			var b := ids[index[t + (e + 1) % 3]]
			var key := Vector2i(mini(a, b), maxi(a, b))
			edges[key] = edges.get(key, 0) + 1
	var seen := {}
	var out := PackedVector3Array()
	for key: Vector2i in edges:
		if edges[key] != 1:
			continue
		for v in [key.x, key.y]:
			if not seen.has(v):
				seen[v] = true
				out.append(verts[v])
	return out


## Moves points by a face shape. Eyes move whole, each by the field at its
## own middle.
static func _shape(verts: PackedVector3Array, bind: Transform3D, face: Dictionary, frame: Dictionary,
		eyes: bool) -> PackedVector3Array:
	var out := verts.duplicate()
	var back := bind.affine_inverse()
	var field := Field.new(face, frame)
	if eyes:
		var sides := [Vector3.ZERO, Vector3.ZERO]
		var counts := [0, 0]
		for v in verts:
			var side := 0 if v.x < 0.0 else 1
			sides[side] += bind * v
			counts[side] += 1
		var moves := []
		for side in 2:
			moves.append(field.at(sides[side] / maxf(counts[side], 1.0)) if counts[side] > 0 else Vector3.ZERO)
		for v in out.size():
			out[v] = back * (bind * out[v] + moves[0 if out[v].x < 0.0 else 1])
		return out
	for v in out.size():
		var p := bind * out[v]
		out[v] = back * (p + field.at(p))
	return out


## How far a point in head space moves for a face shape.
static func _field(p: Vector3, face: Dictionary, frame: Dictionary) -> Vector3:
	return Field.new(face, frame).at(p)


## A face shape's moves (`at`), its numbers read once: it is asked for every
## corner of a head and of the hair on it.
class Field extends RefCounted:
	var eyes: Vector3
	var jaw := 0.0
	var cheeks := 0.0
	var length := 0.0
	var chin := 0.0
	var chin_down := 0.0
	var brow := 0.0
	var seam: PackedVector3Array
	## Round the neck's edge: what lies outside is `SEAM_FREE` clear of it.
	var held := AABB()

	func _init(face: Dictionary, frame: Dictionary) -> void:
		eyes = frame["eyes"]
		seam = frame["seam"]
		jaw = float(face.get("jaw", 1.0)) - 1.0
		cheeks = float(face.get("cheeks", 1.0)) - 1.0
		length = float(face.get("length", 1.0)) - 1.0
		chin = float(face.get("chin", 0.0))
		chin_down = float(face.get("chin_down", 0.0))
		brow = float(face.get("brow", 0.0))
		for i in seam.size():
			held = held.expand(seam[i]) if i > 0 else AABB(seam[i], Vector3.ZERO)
		held = held.grow(SEAM_FREE)

	func at(p: Vector3) -> Vector3:
		var q := p - eyes
		var ax := absf(q.x)
		# The face, not the back of the head.
		var front := smoothstep(-0.13, -0.05, q.z)
		var move := Vector3.ZERO
		if front > 0.0:
			# The jaw: wider or narrower from the cheeks down.
			move.x += q.x * jaw * smoothstep(-0.03, -0.085, q.y) * front
			# The cheekbones, under the eyes and out to the side.
			move.x += q.x * cheeks * exp(-pow((q.y + 0.03) / 0.028, 2.0)) * smoothstep(0.015, 0.05, ax) * front
			# The length of the face below the eyes.
			move.y += minf(q.y, 0.0) * length * front
		# The chin, forward and down.
		if chin != 0.0 or chin_down != 0.0:
			var chin_at := Vector2(q.y + 0.105, q.z + 0.005)
			var share := exp(-chin_at.length_squared() / (0.035 * 0.035)) * smoothstep(0.05, 0.0, ax)
			move.z += chin * share
			move.y -= chin_down * share
		# The brow ridge, above the eyes.
		if brow != 0.0:
			move.z += brow * exp(-pow((q.y - 0.02) / 0.014, 2.0)) * smoothstep(-0.06, -0.01, q.z) * smoothstep(0.075, 0.05, ax)
		if move == Vector3.ZERO or not held.has_point(p):
			return move
		# The neck's edge stays where the body meets it.
		var near := INF
		for s in seam:
			near = minf(near, s.distance_squared_to(p))
		return move * smoothstep(0.0, SEAM_FREE, sqrt(near))


## A hair mesh cut into another style (arrays of one surface, in the
## pack's own space: the first build's head).
static func _cut(arrays: Array, cut: String) -> Array:
	arrays = arrays.duplicate()
	var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var keep := func(_a: Vector3, _b: Vector3, _c: Vector3) -> bool: return true
	match cut:
		"mohawk":
			# A strip down the middle of the buzz cut, raised to a crest:
			# what lay beyond the strip is folded in under its edge, so the
			# edge runs straight and the crest has sides.
			var half := 0.026
			keep = func(a: Vector3, b: Vector3, c: Vector3) -> bool:
				return minf(minf(absf(a.x), absf(b.x)), absf(c.x)) < half and minf(minf(a.y, b.y), c.y) > 1.655
			for v in verts.size():
				var p := verts[v]
				var out := Vector3(0.0, p.y - HAIR_CENTRE.y, p.z - HAIR_CENTRE.z).normalized()
				if absf(p.x) >= half:
					verts[v] = Vector3(signf(p.x) * half, p.y, p.z) - out * 0.012
				else:
					var crest := 1.0 - absf(p.x) / half
					verts[v] = p + out * 0.012 * sqrt(crest) * smoothstep(1.65, 1.7, p.y)
		"bob":
			# The long hair folded up to the jaw.
			for v in verts.size():
				var p := verts[v]
				if p.y < 1.64:
					verts[v].y = 1.64 + (p.y - 1.64) * 0.35
		"swept":
			# The long hair with the strands at the front left out: worn
			# back off the face.
			index = _drop_pieces(verts, index, func(middle: Vector3, _count: int) -> bool: return middle.z > 0.04)
		"knot":
			# The buns' cap with one bun on top; the fringe and the locks
			# at the sides left out.
			var pieces := _pieces(verts, index)
			for piece: Dictionary in pieces:
				var middle: Vector3 = piece["middle"]
				if middle.x > 0.05:
					var turn := Basis(Vector3.BACK, PI * 0.5)
					for v: int in piece["verts"]:
						verts[v] = Vector3(0.0, 1.775, -0.085) + turn * (verts[v] - middle)
			index = _drop_pieces(verts, index, func(middle: Vector3, _count: int) -> bool:
				return middle.x < -0.05 or middle.z > 0.0)
		"fringe":
			# Only the buns' fringe, worn over a buzz cut.
			index = _drop_pieces(verts, index, func(middle: Vector3, count: int) -> bool:
				return middle.z < 0.05 or count > 300)
		"short":
			# The beard trimmed: the point at the chin taken up.
			for v in verts.size():
				if verts[v].y < 1.59:
					verts[v].y = 1.59 + (verts[v].y - 1.59) * 0.3
		"goatee":
			keep = func(a: Vector3, b: Vector3, c: Vector3) -> bool:
				var m := (a + b + c) / 3.0
				return absf(m.x) < 0.03 and m.y < 1.66
		"moustache":
			keep = func(a: Vector3, b: Vector3, c: Vector3) -> bool:
				var m := (a + b + c) / 3.0
				return absf(m.x) < 0.035 and m.y > 1.628 and m.y < 1.66
		"chinstrap":
			# A line of beard along the jaw: the sides and under the chin,
			# its point taken up.
			for v in verts.size():
				if verts[v].y < 1.59:
					verts[v].y = 1.59 + (verts[v].y - 1.59) * 0.25
			keep = func(a: Vector3, b: Vector3, c: Vector3) -> bool:
				var m := (a + b + c) / 3.0
				return m.y < 1.597 or absf(m.x) > 0.05
	var kept := PackedInt32Array()
	for t in range(0, index.size() - 2, 3):
		if keep.call(verts[index[t]], verts[index[t + 1]], verts[index[t + 2]]):
			kept.append_array([index[t], index[t + 1], index[t + 2]])
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = kept
	return arrays


## The separate pieces of a mesh (strands, buns): [{"verts", "middle"}].
static func _pieces(verts: PackedVector3Array, index: PackedInt32Array) -> Array:
	var parent := PackedInt32Array()
	parent.resize(verts.size())
	for v in verts.size():
		parent[v] = v
	var weld := {}
	for v in verts.size():
		var key := Vector3i((verts[v] * 5000.0).round())
		if weld.has(key):
			_join(parent, v, weld[key])
		else:
			weld[key] = v
	for t in range(0, index.size() - 2, 3):
		_join(parent, index[t], index[t + 1])
		_join(parent, index[t + 1], index[t + 2])
	var groups := {}
	for v in verts.size():
		var root := _root(parent, v)
		if not groups.has(root):
			groups[root] = {"verts": PackedInt32Array(), "middle": Vector3.ZERO}
		var group: Dictionary = groups[root]
		var members: PackedInt32Array = group["verts"]
		members.append(v)
		group["verts"] = members
		group["middle"] += verts[v]
	for group: Dictionary in groups.values():
		group["middle"] /= float((group["verts"] as PackedInt32Array).size())
	return groups.values()


static func _root(parent: PackedInt32Array, v: int) -> int:
	while parent[v] != v:
		parent[v] = parent[parent[v]]
		v = parent[v]
	return v


static func _join(parent: PackedInt32Array, a: int, b: int) -> void:
	var ra := _root(parent, a)
	var rb := _root(parent, b)
	if ra != rb:
		parent[ra] = rb


## The triangles left once the pieces `drop` picks (by their middle and
## their count of points) are taken out.
static func _drop_pieces(verts: PackedVector3Array, index: PackedInt32Array, drop: Callable) -> PackedInt32Array:
	var gone := {}
	for piece: Dictionary in _pieces(verts, index):
		var members: PackedInt32Array = piece["verts"]
		if drop.call(piece["middle"], members.size()):
			for v in members:
				gone[v] = true
	var kept := PackedInt32Array()
	for t in range(0, index.size() - 2, 3):
		if not gone.has(index[t]):
			kept.append_array([index[t], index[t + 1], index[t + 2]])
	return kept
