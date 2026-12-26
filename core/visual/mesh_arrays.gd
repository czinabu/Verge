class_name MeshArrays
extends RefCounted
## A mesh's surface arrays, read from the renderer once and kept (view
## only). `Mesh.surface_get_arrays` copies the surface back from the
## graphics card and waits for it, which stalls the frame, and with a
## separate render thread stalls it every time; the same body parts, worn
## pieces and kit models are read again on every spawn and every baked
## pose. Read through here instead, and treat what comes back as read-only:
## it is shared with every other caller, down to the packed arrays in it
## (`copy_of` gives one to change).
##
## The built-in shapes (boxes, cylinders, spheres, rings, wedges, flat cards) are never read:
## the engine keeps no copy of those either, so they are worked out here
## (`Shapes`), and a mesh built in code hands its arrays over (`keep`).
## `SurfaceTool.append_from` and `create_from` read back whatever they are
## given, one of those shapes too: put shapes together with `joined` or
## `blocks` instead.
##
## A mesh whose surfaces change (`Resource.changed`, which `ArrayMesh`
## sends when a surface is added) is dropped and read afresh. It sends the
## same when a surface is only given another material, which changes no
## array: that keeps what is here (`_on_changed`).
## Entries for meshes that are gone are swept out as the cache grows, so an
## endless session that keeps building bodies does not keep every one.

## "instance id:surface" -> [WeakRef to the mesh, arrays].
static var _cache := {}
## Meshes already watched for changes, by instance id, each with how its
## surfaces looked last (`_surfaces_of`).
static var _watched := {}
## The size at which the cache is next swept of meshes that are gone.
static var _sweep_at := 256
## Surfaces read back from the renderer so far on the game's own thread, and
## how many of each file's ("" for a mesh built in code): for checks, and for
## the trip bench, which lists what to read ahead (`Look.load_ahead`).
static var reads := 0
static var reads_of := {}


## Surface `s` of `mesh`'s arrays (`Mesh.surface_get_arrays`), shared.
static func of(mesh: Mesh, s: int) -> Array:
	if mesh is PrimitiveMesh:
		var shape := Shapes.of(mesh as PrimitiveMesh)
		if not shape.is_empty():
			return shape
	var id := mesh.get_instance_id()
	var key := "%d:%d" % [id, s]
	var entry: Variant = _cache.get(key)
	if entry != null and (entry[0] as WeakRef).get_ref() == mesh:
		return entry[1]
	# What is kept is the finished surface, not the one drawn till a worker
	# has it (`GearShapes.Unfinished`), which leaves its arrays here.
	if mesh.has_meta("unfinished"):
		load("res://core/visual/gear_shapes.gd").settle(mesh)
		return of(mesh, s)
	var arrays := mesh.surface_get_arrays(s)
	reads += 1
	var file := mesh.resource_path.get_slice("::", 0)
	reads_of[file] = int(reads_of.get(file, 0)) + 1
	_keep(mesh, s, arrays)
	return arrays


## The same, a copy of the caller's own to change.
static func copy_of(mesh: Mesh, s: int) -> Array:
	return of(mesh, s).duplicate(true)


## Hands `of` the arrays a surface was just made from, so a mesh built in
## code is never read back. Call it once every surface is in: adding one
## drops what was kept. `arrays` is shared from then on: never change it.
static func keep(mesh: Mesh, s: int, arrays: Array) -> void:
	_keep(mesh, s, arrays)


## The mesh `tool` was building, its arrays kept: `SurfaceTool.commit` alone
## leaves them to be read back.
static func commit(tool: SurfaceTool) -> ArrayMesh:
	var mesh := tool.commit()
	keep(mesh, 0, tool.commit_to_arrays())
	return mesh


## A surface being made into another: written down from its mesh on the
## game's own thread, given new arrays and levels of detail on any, and made
## a mesh of back on the game's own (`built`).
class Draft extends RefCounted:
	var arrays: Array
	var lods := {}
	var kind := Mesh.PRIMITIVE_TRIANGLES
	var flags := 0
	var material: Material
	var name := ""

	func _init(mesh: ArrayMesh, s: int) -> void:
		arrays = MeshArrays.of(mesh, s)
		kind = mesh.surface_get_primitive_type(s)
		flags = mesh.surface_get_format(s) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
		material = mesh.surface_get_material(s)
		name = mesh.surface_get_name(s)

	## Makes its levels of detail again, as the import did: without them it
	## draws all its triangles however far it is.
	func level(merge_angle: float) -> void:
		var leveled := ImporterMesh.new()
		leveled.add_surface(kind, arrays, [], {}, null, "", flags)
		leveled.generate_lods(merge_angle, 0.0, [])
		lods.clear()
		for lod in leveled.get_surface_lod_count(0):
			lods[leveled.get_surface_lod_size(0, lod)] = leveled.get_surface_lod_indices(0, lod)


## The mesh of `drafts`, its arrays kept.
static func built(drafts: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for s in drafts.size():
		var draft: Draft = drafts[s]
		mesh.add_surface_from_arrays(draft.kind, draft.arrays, [], draft.lods, draft.flags)
		mesh.surface_set_material(s, draft.material)
		mesh.surface_set_name(s, draft.name)
	for s in drafts.size():
		keep(mesh, s, drafts[s].arrays)
	return mesh


## Copies of `mesh` drawn together, standing where `buffer` says (`places`).
static func many(mesh: Mesh, buffer: PackedFloat32Array) -> MultiMesh:
	var copies := MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.mesh = mesh
	copies.instance_count = buffer.size() / 12
	if not buffer.is_empty():
		copies.buffer = buffer
	return copies


## Where copies stand (each a Transform3D), as a MultiMesh holds it: handed
## to the renderer in one go instead of a call a copy (`many`). Numbers only,
## so any thread may work it out.
static func places(placed: Array) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	buffer.resize(placed.size() * 12)
	var k := 0
	for at: Transform3D in placed:
		for row in 3:
			buffer[k] = at.basis.x[row]
			buffer[k + 1] = at.basis.y[row]
			buffer[k + 2] = at.basis.z[row]
			buffer[k + 3] = at.origin[row]
			k += 4
	return buffer


## One surface's arrays from `parts`, each [a surface's arrays, where it
## sits]: corners moved, normals by the inverse transpose (so a stretched
## cylinder stays lit as it was) and tangents turned with the piece. Every
## part must carry the same arrays. Runs on any thread.
static func joined(parts: Array) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var first: Array = parts[0][0]
	var has_normal: bool = first[Mesh.ARRAY_NORMAL] != null
	var has_tangent: bool = first[Mesh.ARRAY_TANGENT] != null
	var has_uv: bool = first[Mesh.ARRAY_TEX_UV] != null
	var has_uv2: bool = first[Mesh.ARRAY_TEX_UV2] != null
	var has_color: bool = first[Mesh.ARRAY_COLOR] != null
	# Worn gear's own channels (`GearShapes.surface`) go along as they are.
	var worn: bool = first[Mesh.ARRAY_CUSTOM0] != null
	var rests := PackedFloat32Array()
	var abouts := PackedByteArray()
	var creases := PackedFloat32Array()
	for part: Array in parts:
		var arrays: Array = part[0]
		if worn:
			rests.append_array(arrays[Mesh.ARRAY_CUSTOM0])
			abouts.append_array(arrays[Mesh.ARRAY_CUSTOM1])
			creases.append_array(arrays[Mesh.ARRAY_CUSTOM2])
		var xform: Transform3D = part[1]
		var turn := xform.basis.inverse().transposed()
		var base := verts.size()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		verts.append_array(xform * points)
		if has_normal:
			var turned := Transform3D(turn, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			# Only a stretched piece's come out longer or shorter.
			if not turn.is_equal_approx(turn.orthonormalized()):
				for i in turned.size():
					turned[i] = turned[i].normalized()
			normals.append_array(turned)
		if has_tangent:
			tangents.append_array(_turned(arrays[Mesh.ARRAY_TANGENT], xform.basis))
		if has_uv:
			uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
		if has_uv2:
			uv2s.append_array(arrays[Mesh.ARRAY_TEX_UV2])
		if has_color:
			colors.append_array(arrays[Mesh.ARRAY_COLOR])
		var own: Variant = arrays[Mesh.ARRAY_INDEX]
		if own == null:
			for i in points.size():
				indices.append(base + i)
		elif base == 0:
			indices.append_array(own)
		else:
			for i: int in own:
				indices.append(base + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_INDEX] = indices
	if has_normal:
		out[Mesh.ARRAY_NORMAL] = normals
	if has_tangent:
		out[Mesh.ARRAY_TANGENT] = tangents
	if has_uv:
		out[Mesh.ARRAY_TEX_UV] = uvs
	if has_uv2:
		out[Mesh.ARRAY_TEX_UV2] = uv2s
	if has_color:
		out[Mesh.ARRAY_COLOR] = colors
	if worn:
		out[Mesh.ARRAY_CUSTOM0] = rests
		out[Mesh.ARRAY_CUSTOM1] = abouts
		out[Mesh.ARRAY_CUSTOM2] = creases
	return out


## Many plain blocks as one surface's arrays, each [its size, where it sits]
## and, for a round one, how many sides it has: what a map draws of its
## boxes as one mesh. `SurfaceTool.append_from` sends each box to the
## graphics card and waits to read it back, thousands of them on the way
## into the Concourse. Runs on any thread.
static func blocks(parts: Array) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	# Sides -> that shape, a metre across and tall (0 a box).
	var shapes := {}
	# The last block's normals and tangents, for the next that stands as it does.
	var turn := Basis.IDENTITY
	var turned := []
	for part: Array in parts:
		var sides: int = part[2] if part.size() > 2 else 0
		if not shapes.has(sides):
			var made := Shapes.Shape.new()
			if sides > 0:
				made.cylinder(0.5, 0.5, 1.0, sides, 1)
			else:
				made.box(Vector3.ONE, Vector3i.ONE)
			shapes[sides] = made
		var shape: Shapes.Shape = shapes[sides]
		var place: Transform3D = part[1]
		if turned.is_empty() or turned[2] != sides or turn != place.basis:
			turn = place.basis
			turned = [Transform3D(turn, Vector3.ZERO) * shape.normals, _turned(shape.tangents, turn), sides]
		var base := verts.size()
		verts.append_array(place.scaled_local(part[0]) * shape.verts)
		normals.append_array(turned[0])
		tangents.append_array(turned[1])
		uvs.append_array(shape.uvs)
		for i in shape.index:
			index.append(base + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TANGENT] = tangents
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_INDEX] = index
	return out


static func _turned(tangents: PackedFloat32Array, turn: Basis) -> PackedFloat32Array:
	if turn.is_equal_approx(Basis.IDENTITY):
		return tangents
	var out := tangents.duplicate()
	for i in range(0, out.size(), 4):
		var along := (turn * Vector3(out[i], out[i + 1], out[i + 2])).normalized()
		out[i] = along.x
		out[i + 1] = along.y
		out[i + 2] = along.z
	return out


## The mesh of one surface's `arrays` in `material`.
static func mesh_of(arrays: Array, material: Material = null, flags := 0) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	mesh.surface_set_material(0, material)
	return mesh


## Whether `of` has the arrays of surface `s` of `mesh` without reading them.
static func has(mesh: Mesh, s: int) -> bool:
	if mesh is PrimitiveMesh:
		return true
	var entry: Variant = _cache.get("%d:%d" % [mesh.get_instance_id(), s])
	return entry != null and (entry[0] as WeakRef).get_ref() == mesh


## The corners of every triangle of `mesh`, three after three, as
## `Mesh.get_faces` gives them but never read back.
static func corners(mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for arrays: Array in triangles(mesh):
		out.append_array(corners_of(arrays))
	return out


## The arrays of each of `mesh`'s surfaces that is made of triangles, for
## `corners_of` on another thread.
static func triangles(mesh: Mesh) -> Array:
	var out := []
	for s in mesh.get_surface_count():
		if not mesh is ArrayMesh or (mesh as ArrayMesh).surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES:
			out.append(of(mesh, s))
	return out


## `corners` of one surface, from its arrays. Any thread.
static func corners_of(arrays: Array) -> PackedVector3Array:
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	if index == null or (index as PackedInt32Array).is_empty():
		return arrays[Mesh.ARRAY_VERTEX]
	var only := []
	only.resize(Mesh.ARRAY_MAX)
	only[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
	only[Mesh.ARRAY_INDEX] = index
	var tool := SurfaceTool.new()
	tool.create_from_arrays(only)
	tool.deindex()
	return tool.commit_to_arrays()[Mesh.ARRAY_VERTEX]


## The points of a surface that `which` names, in that order, with everything
## said of each (no triangles). Any thread.
static func picked(arrays: Array, which: PackedInt32Array) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for kind in Mesh.ARRAY_INDEX:
		var values: Variant = arrays[kind]
		if values == null or values.is_empty():
			continue
		# So many values a point: four bytes of paint, one place.
		var each: int = values.size() / count
		var kept: Variant = values.slice(0, 0)
		kept.resize(which.size() * each)
		for i in which.size():
			for k in each:
				kept[i * each + k] = values[which[i] * each + k]
		out[kind] = kept
	return out


## The same for two surfaces that hold the same numbers, whichever meshes
## they are of: a key to keep what was worked out from them by. Any thread.
static func alike(arrays: Array) -> Array:
	return [(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), hash(arrays[Mesh.ARRAY_VERTEX]),
			hash(arrays[Mesh.ARRAY_INDEX]), hash(arrays)]


static func _keep(mesh: Mesh, s: int, arrays: Array) -> void:
	var id := mesh.get_instance_id()
	_cache["%d:%d" % [id, s]] = [weakref(mesh), arrays]
	if not _watched.has(id):
		_watched[id] = _surfaces_of(mesh)
		mesh.changed.connect(_on_changed.bind(id))
	if _cache.size() >= _sweep_at:
		_sweep()


## What tells one set of surfaces from another without reading them: for
## each its format, how many vertices and indices it has, and its material.
static func _surfaces_of(mesh: Mesh) -> Array:
	var out := []
	for s in mesh.get_surface_count():
		var shape := []
		if mesh is ArrayMesh:
			shape = [(mesh as ArrayMesh).surface_get_format(s), (mesh as ArrayMesh).surface_get_array_len(s),
					(mesh as ArrayMesh).surface_get_array_index_len(s)]
		var material := mesh.surface_get_material(s)
		out.append([shape, material.get_instance_id() if material != null else 0])
	return out


## A new material on surfaces otherwise as they were leaves the arrays be.
## One taken off does not: a surface built again starts without one.
static func _on_changed(id: int) -> void:
	var mesh := instance_from_id(id) as Mesh
	var was: Array = _watched.get(id, [])
	var now := _surfaces_of(mesh) if mesh != null else []
	var dressed := now.size() == was.size() and now != was and range(now.size()).all(func(s: int) -> bool:
			return now[s][0] == was[s][0] and (now[s][1] != 0 or was[s][1] == 0))
	if dressed:
		_watched[id] = now
	else:
		_forget(id)


## How many surfaces are kept (for checks).
static func size() -> int:
	return _cache.size()


static func _forget(id: int) -> void:
	_watched.erase(id)
	var mesh := instance_from_id(id) as Mesh
	if mesh != null and mesh.changed.is_connected(_on_changed):
		mesh.changed.disconnect(_on_changed)
	var prefix := "%d:" % id
	for key: String in _cache.keys():
		if key.begins_with(prefix):
			_cache.erase(key)


static func _sweep() -> void:
	for key: String in _cache.keys():
		if (_cache[key][0] as WeakRef).get_ref() == null:
			_cache.erase(key)
			_watched.erase(int(key.get_slice(":", 0)))
	_sweep_at = maxi(256, _cache.size() * 2)


## Things worked out the first time any thread asks and kept for good: a
## map's shapes, which `WorldDef.prepare_map` works out ahead of the visit.
## What is there is handed over at once, whatever another thread is busy
## with; only whoever asks for one still being worked out waits for it.
class Kept:
	var _things := {}
	var _lock := Mutex.new()
	## Held by whoever is working one out, so that no two do the same work.
	var _busy := Mutex.new()

	func has(key: Variant) -> bool:
		return known(key) != null

	## What `make` gives for `key`, worked out if this is the first ask.
	func of(key: Variant, make: Callable) -> Variant:
		var thing: Variant = known(key)
		if thing != null:
			return thing
		_busy.lock()
		thing = known(key)
		if thing == null:
			thing = make.call()
			keep(key, thing)
		_busy.unlock()
		return thing

	## What is kept for `key`, or null. With `keep`, for work that several
	## threads do side by side, each on its own thing: `of` would have them
	## wait for each other.
	func known(key: Variant) -> Variant:
		_lock.lock()
		var thing: Variant = _things.get(key)
		_lock.unlock()
		return thing

	func keep(key: Variant, thing: Variant) -> void:
		_lock.lock()
		_things[key] = thing
		_lock.unlock()


## The built-in shapes' arrays, as the engine makes them (`PrimitiveMesh`):
## its own `get_mesh_arrays` reads them back from the graphics card like any
## other mesh's. `tests/mesh_arrays_tests.gd` holds each against the
## engine's own.
class Shapes:
	## Shapes made so far, by kind and measurements.
	static var _made := {}
	## Let go all at once past this many.
	const MOST := 1024

	## `mesh`'s arrays, shared; empty for one this does not know (the rarer
	## shapes, a second set of UVs, faces turned inside out).
	static func of(mesh: PrimitiveMesh) -> Array:
		if mesh.add_uv2 or mesh.flip_faces:
			return []
		var key := []
		if mesh is BoxMesh:
			key = [0, mesh.size, mesh.subdivide_width, mesh.subdivide_height, mesh.subdivide_depth]
		elif mesh is CylinderMesh:
			key = [1, mesh.top_radius, mesh.bottom_radius, mesh.height, mesh.radial_segments, mesh.rings, mesh.cap_top, mesh.cap_bottom]
		elif mesh is SphereMesh:
			key = [2, mesh.radius, mesh.height, mesh.radial_segments, mesh.rings, mesh.is_hemisphere]
		elif mesh is TorusMesh:
			key = [3, mesh.inner_radius, mesh.outer_radius, mesh.rings, mesh.ring_segments]
		elif mesh is PrismMesh and mesh.subdivide_width + mesh.subdivide_height + mesh.subdivide_depth == 0:
			key = [4, mesh.size, mesh.left_to_right]
		elif mesh is PlaneMesh:
			key = [5, mesh.size, mesh.subdivide_width, mesh.subdivide_depth, mesh.orientation, mesh.center_offset]
		else:
			return []
		var arrays: Variant = _made.get(key)
		if arrays == null:
			if _made.size() >= MOST:
				_made.clear()
			var shape := Shape.new()
			match key[0]:
				0:
					shape.box(mesh.size, Vector3i(key[2], key[3], key[4]) + Vector3i.ONE)
				1:
					shape.cylinder(mesh.top_radius, mesh.bottom_radius, mesh.height, mesh.radial_segments, mesh.rings, mesh.cap_top, mesh.cap_bottom)
				2:
					shape.sphere(mesh)
				3:
					shape.torus(mesh)
				4:
					shape.prism(mesh.size, mesh.left_to_right)
				5:
					shape.plane(mesh)
			arrays = shape.arrays()
			_made[key] = arrays
		return arrays


	class Shape:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()
		var uvs := PackedVector2Array()
		var index := PackedInt32Array()

		func arrays() -> Array:
			var out := []
			out.resize(Mesh.ARRAY_MAX)
			out[Mesh.ARRAY_VERTEX] = verts
			out[Mesh.ARRAY_NORMAL] = normals
			out[Mesh.ARRAY_TANGENT] = tangents
			out[Mesh.ARRAY_TEX_UV] = uvs
			out[Mesh.ARRAY_INDEX] = index
			return out

		func point(at: Vector3, normal: Vector3, tangent: Vector3, uv: Vector2) -> void:
			verts.append(at)
			normals.append(normal)
			tangents.append(tangent.x)
			tangents.append(tangent.y)
			tangents.append(tangent.z)
			tangents.append(1.0)
			uvs.append(uv)

		## Two triangles between points `a` and `b` of the row before and `c`
		## and `d` of this one.
		func square(a: int, b: int, c: int, d: int) -> void:
			index.append_array(PackedInt32Array([a, b, c, b, d, c]))

		## Two sides at a time, a point of one then a point of the other.
		func box(size: Vector3, cuts: Vector3i) -> void:
			var half := size * 0.5
			for pair in 3:
				var across := cuts.z if pair == 1 else cuts.x
				var down := cuts.z if pair == 2 else cuts.y
				var row := verts.size()
				for j in down + 1:
					var v := j / (2.0 * down)
					var t := float(j) / down * 2.0 - 1.0
					for i in across + 1:
						var u := i / (3.0 * across)
						var s := float(i) / across * 2.0 - 1.0
						match pair:
							0:
								point(Vector3(s, -t, 1.0) * half, Vector3.BACK, Vector3.RIGHT, Vector2(u, v))
								point(Vector3(-s, -t, -1.0) * half, Vector3.FORWARD, Vector3.LEFT, Vector2(2.0 / 3.0 + u, v))
							1:
								point(Vector3(1.0, -t, -s) * half, Vector3.RIGHT, Vector3.FORWARD, Vector2(1.0 / 3.0 + u, v))
								point(Vector3(-1.0, -t, s) * half, Vector3.LEFT, Vector3.BACK, Vector2(u, 0.5 + v))
							2:
								point(Vector3(-s, 1.0, -t) * half, Vector3.UP, Vector3.LEFT, Vector2(1.0 / 3.0 + u, 0.5 + v))
								point(Vector3(s, -1.0, -t) * half, Vector3.DOWN, Vector3.RIGHT, Vector2(2.0 / 3.0 + u, 0.5 + v))
						if i > 0 and j > 0:
							var above := row + ((j - 1) * (across + 1) + i) * 2
							var here := row + (j * (across + 1) + i) * 2
							for side in 2:
								square(above - 2 + side, above + side, here - 2 + side, here + side)

		## A wedge, its top edge `lean` of the way from the left side to the right.
		func prism(size: Vector3, lean: float) -> void:
			var half := size * 0.5
			var top := size.x * (lean - 0.5)
			for twice in 2:
				point(Vector3(top, half.y, half.z), Vector3.BACK, Vector3.RIGHT, Vector2(lean / 3.0, 0.0))
				point(Vector3(top, half.y, -half.z), Vector3.FORWARD, Vector3.LEFT, Vector2(1.0 - lean / 3.0, 0.0))
			for i in 2:
				var x := half.x * (i * 2 - 1)
				point(Vector3(x, -half.y, half.z), Vector3.BACK, Vector3.RIGHT, Vector2(i / 3.0, 0.5))
				point(Vector3(-x, -half.y, -half.z), Vector3.FORWARD, Vector3.LEFT, Vector2((2 + i) / 3.0, 0.5))
			index.append_array(PackedInt32Array([2, 6, 4, 3, 7, 5]))
			var right := Vector3(size.y, half.x - top, 0.0).normalized()
			var left := Vector3(-size.y, half.x + top, 0.0).normalized()
			for j in 2:
				for i in 2:
					var z := half.z * (1 - i * 2)
					point(Vector3(top if j == 0 else half.x, half.y - size.y * j, z), right, Vector3.FORWARD, Vector2((1 + i) / 3.0, j * 0.5))
					point(Vector3(top if j == 0 else -half.x, half.y - size.y * j, -z), left, Vector3.BACK, Vector2(i / 3.0, 0.5 + j * 0.5))
			square(8, 10, 12, 14)
			square(9, 11, 13, 15)
			for j in 2:
				for i in 2:
					point(Vector3(half.x * (i * 2 - 1), -half.y, half.z * (1 - j * 2)), Vector3.DOWN, Vector3.RIGHT,
							Vector2((2 + i) / 3.0, 0.5 + j * 0.5))
			square(16, 17, 18, 19)

		## A flat card, a `QuadMesh` too, facing whichever way it is set to.
		func plane(mesh: PlaneMesh) -> void:
			var across := mesh.subdivide_width + 1
			var down := mesh.subdivide_depth + 1
			var row := across + 1
			var facing := mesh.orientation
			for j in down + 1:
				var v := float(j) / down
				for i in row:
					var u := float(i) / across
					var x := (u - 0.5) * mesh.size.x
					var y := (v - 0.5) * mesh.size.y
					match facing:
						PlaneMesh.FACE_X:
							point(Vector3(0.0, y, x) + mesh.center_offset, Vector3.RIGHT, Vector3.FORWARD, Vector2(1.0 - u, 1.0 - v))
						PlaneMesh.FACE_Y:
							point(Vector3(-x, 0.0, -y) + mesh.center_offset, Vector3.UP, Vector3.RIGHT, Vector2(1.0 - u, 1.0 - v))
						PlaneMesh.FACE_Z:
							point(Vector3(-x, y, 0.0) + mesh.center_offset, Vector3.BACK, Vector3.RIGHT, Vector2(1.0 - u, 1.0 - v))
					if i > 0 and j > 0:
						var here := j * row + i
						square(here - row - 1, here - row, here - 1, here)

		func cylinder(top: float, bottom: float, height: float, sides: int, rings: int, cap_top := true, cap_bottom := true) -> void:
			var ways := around(sides)
			var lean := (bottom - top) / height
			var row := sides + 1
			for j in rings + 2:
				var v := float(j) / (rings + 1)
				var radius := top + (bottom - top) * v
				for i in row:
					var way := ways[i]
					point(Vector3(way.x * radius, height * (0.5 - v), way.y * radius), Vector3(way.x, lean, way.y).normalized(),
							Vector3(way.y, 0.0, -way.x), Vector2(float(i) / sides, v * 0.5))
					if i > 0 and j > 0:
						var here := j * row + i
						square(here - row - 1, here - row, here - 1, here)
			if cap_top and top > 0.0:
				_cap(ways, top, height * 0.5, Vector3.UP)
			if cap_bottom and bottom > 0.0:
				_cap(ways, bottom, height * -0.5, Vector3.DOWN)

		func _cap(ways: PackedVector2Array, radius: float, y: float, normal: Vector3) -> void:
			var top := normal.y > 0.0
			var middle := verts.size()
			point(Vector3(0.0, y, 0.0), normal, Vector3.RIGHT, Vector2(0.25 if top else 0.75, 0.75))
			for i in ways.size():
				var way := ways[i]
				var uv := (way + Vector2.ONE) * 0.25
				point(Vector3(way.x * radius, y, way.y * radius), normal, Vector3.RIGHT,
						Vector2(uv.x, 0.5 + uv.y) if top else Vector2(0.5 + uv.x, 1.0 - uv.y))
				if i > 0:
					var last := middle + 1 + i
					index.append_array(PackedInt32Array([middle, last, last - 1] if top else [middle, last - 1, last]))

		func sphere(mesh: SphereMesh) -> void:
			var ways := around(mesh.radial_segments)
			var tall := mesh.height / mesh.radius * (1.0 if mesh.is_hemisphere else 0.5)
			var row := mesh.radial_segments + 1
			for j in mesh.rings + 2:
				var v := float(j) / (mesh.rings + 1)
				var w := 0.0 if j == mesh.rings + 1 else sin(PI * v)
				var y := -1.0 if j == mesh.rings + 1 else cos(PI * v)
				for i in row:
					var way := ways[i]
					var tangent := Vector3(way.y, 0.0, -way.x)
					var uv := Vector2(float(i) / mesh.radial_segments, v)
					if mesh.is_hemisphere and y < 0.0:
						point(Vector3(way.x * w, 0.0, way.y * w) * mesh.radius, Vector3.DOWN, tangent, uv)
					else:
						point(Vector3(way.x * w, y * tall, way.y * w) * mesh.radius,
								Vector3(way.x * w * tall, y, way.y * w * tall).normalized(), tangent, uv)
					if i > 0 and j > 0:
						var here := j * row + i
						square(here - row - 1, here - row, here - 1, here)

		func torus(mesh: TorusMesh) -> void:
			var near := minf(mesh.inner_radius, mesh.outer_radius)
			var thick := absf(mesh.outer_radius - mesh.inner_radius) * 0.5
			var row := mesh.ring_segments + 1
			for i in mesh.rings + 1:
				var turn := float(i) / mesh.rings
				var out := Vector2(0.0, -1.0) if i == mesh.rings else Vector2(-sin(turn * TAU), -cos(turn * TAU))
				for j in row:
					var round_it := float(j) / mesh.ring_segments
					var side := Vector2(-1.0, 0.0) if j == mesh.ring_segments else Vector2(-cos(round_it * TAU), sin(round_it * TAU))
					var at := side * thick + Vector2(near + thick, 0.0)
					point(Vector3(out.x * at.x, at.y, out.y * at.x), Vector3(out.x * side.x, side.y, out.y * side.x),
							Vector3(out.y, 0.0, -out.x), Vector2(turn, round_it))
					if i > 0 and j > 0:
						var here := i * row + j
						index.append_array(PackedInt32Array([here - 1, here - row, here - row - 1, here - 1, here, here - row]))

		## The way out at each point round a circle of `segments`, the last on
		## the first.
		static func around(segments: int) -> PackedVector2Array:
			var out := PackedVector2Array()
			for i in segments + 1:
				var turn := float(i) / segments * TAU
				out.append(Vector2(0.0, 1.0) if i == segments else Vector2(sin(turn), cos(turn)))
			return out
