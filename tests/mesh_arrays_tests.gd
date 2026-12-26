extends RefCounted
## What `MeshArrays` hands out without asking the renderer: the built-in
## shapes it works out itself, held against the engine's own, and the arrays
## of meshes built in code, kept through a new material but not through new
## surfaces; and shapes put together as one surface, held against the
## engine's own way of doing it.


static func run(t: Node) -> void:
	_check_shapes(t)
	_check_kept(t)
	_check_corners(t)
	await _check_together(t)


static func _shape(shape: PrimitiveMesh, settings: Dictionary) -> PrimitiveMesh:
	for property: String in settings:
		shape.set(property, settings[property])
	return shape


static func _shapes() -> Array[PrimitiveMesh]:
	return [
		_shape(BoxMesh.new(), {}),
		_shape(BoxMesh.new(), {"size": Vector3(0.3, 2.0, 5.5), "subdivide_width": 2, "subdivide_height": 1, "subdivide_depth": 3}),
		_shape(CylinderMesh.new(), {}),
		_shape(CylinderMesh.new(), {"top_radius": 0.0, "bottom_radius": 0.4, "height": 1.0, "radial_segments": 8, "rings": 1}),
		_shape(CylinderMesh.new(), {"top_radius": 0.7, "bottom_radius": 0.2, "height": 0.05, "radial_segments": 12, "rings": 0, "cap_bottom": false}),
		_shape(SphereMesh.new(), {}),
		_shape(SphereMesh.new(), {"radius": 0.3, "height": 2.0, "radial_segments": 12, "rings": 6}),
		_shape(SphereMesh.new(), {"radius": 0.6, "height": 0.4, "radial_segments": 16, "rings": 5, "is_hemisphere": true}),
		_shape(TorusMesh.new(), {}),
		_shape(TorusMesh.new(), {"inner_radius": 0.05, "outer_radius": 0.06, "rings": 24, "ring_segments": 8}),
		_shape(PrismMesh.new(), {}),
		_shape(PrismMesh.new(), {"size": Vector3(2.0, 4.0, 6.0), "left_to_right": 0.0}),
		_shape(PrismMesh.new(), {"size": Vector3(1.5, 0.4, 0.2), "left_to_right": 0.8}),
		_shape(QuadMesh.new(), {}),
		_shape(QuadMesh.new(), {"size": Vector2(0.3, 2.0), "center_offset": Vector3(0.1, -0.4, 0.7)}),
		_shape(PlaneMesh.new(), {"size": Vector2(5.0, 0.6), "subdivide_width": 3, "subdivide_depth": 1}),
		_shape(PlaneMesh.new(), {"size": Vector2(1.5, 0.4), "subdivide_depth": 2, "orientation": PlaneMesh.FACE_X}),
	]


static func _check_shapes(t: Node) -> void:
	for shape in _shapes():
		var reads := MeshArrays.reads
		var ours := MeshArrays.of(shape, 0)
		var engine := shape.surface_get_arrays(0)
		var same: bool = ours[Mesh.ARRAY_INDEX] == engine[Mesh.ARRAY_INDEX]
		for a in Mesh.ARRAY_MAX:
			same = same and (ours[a] == null) == (engine[a] == null)
		var off := [_apart(ours[Mesh.ARRAY_VERTEX], engine[Mesh.ARRAY_VERTEX]), _apart(ours[Mesh.ARRAY_NORMAL], engine[Mesh.ARRAY_NORMAL]),
				_apart(ours[Mesh.ARRAY_TEX_UV], engine[Mesh.ARRAY_TEX_UV]), _apart(ours[Mesh.ARRAY_TANGENT], engine[Mesh.ARRAY_TANGENT])]
		t.check(same and off.max() < 0.001 and MeshArrays.reads == reads,
				"a %s is worked out as the engine makes it, never read back (at most %.5f off)" % [shape.get_class(), off.max()])


## The furthest any two of a pair of packed arrays are apart, or a lot when
## one is longer.
static func _apart(a: Variant, b: Variant) -> float:
	if a.size() != b.size():
		return 1000.0
	var most := 0.0
	for i in a.size():
		most = maxf(most, absf(a[i] - b[i]) if a[i] is float else a[i].distance_to(b[i]))
	return most


static func _check_kept(t: Node) -> void:
	var arrays := MeshArrays.copy_of(BoxMesh.new(), 0)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	MeshArrays.keep(mesh, 0, arrays)
	var reads := MeshArrays.reads
	t.check(is_same(MeshArrays.of(mesh, 0), arrays) and MeshArrays.reads == reads, "a mesh built in code hands its arrays over, and is not read back")
	mesh.surface_set_material(0, StandardMaterial3D.new())
	mesh.surface_set_material(0, StandardMaterial3D.new())
	t.check(MeshArrays.has(mesh, 0) and is_same(MeshArrays.of(mesh, 0), arrays), "another material leaves them be")
	mesh.clear_surfaces()
	var bigger := MeshArrays.copy_of(_shape(BoxMesh.new(), {"size": Vector3.ONE * 3.0}), 0)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bigger)
	mesh.surface_set_material(0, StandardMaterial3D.new())
	t.check(not MeshArrays.has(mesh, 0) and MeshArrays.reads == reads
			and is_equal_approx((MeshArrays.of(mesh, 0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0].abs().x, 1.5) and MeshArrays.reads == reads + 1,
			"built again it is read afresh, even with as many corners")
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	t.check(not MeshArrays.has(mesh, 0), "and a surface added drops what was kept")
	var changed := MeshArrays.copy_of(mesh, 1)
	(changed[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0] = Vector3.INF
	t.check((MeshArrays.of(mesh, 1)[Mesh.ARRAY_VERTEX] as PackedVector3Array)[0].is_finite(), "a copy is the caller's own to change")
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for at: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.UP]:
		tool.set_normal(Vector3.BACK)
		tool.add_vertex(at)
	reads = MeshArrays.reads
	var made := MeshArrays.commit(tool)
	t.check(MeshArrays.of(made, 0)[Mesh.ARRAY_VERTEX] == made.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] and MeshArrays.reads == reads,
			"a mesh made with a SurfaceTool is kept as it is made (`commit`)")


static func _check_corners(t: Node) -> void:
	var box := _shape(BoxMesh.new(), {"size": Vector3(1.0, 2.0, 3.0)})
	t.check(MeshArrays.corners(box) == box.get_faces(), "the corners of a mesh's triangles come as the engine gives them")


## `joined` and `blocks` against `SurfaceTool.append_from`, which reads each
## shape back; `blocks` on another thread too.
static func _check_together(t: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var parts := []
	var pieces := []
	var by_engine := SurfaceTool.new()
	by_engine.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 40:
		var size := Vector3(rng.randf_range(0.05, 60.0), rng.randf_range(0.05, 400.0), rng.randf_range(0.05, 60.0))
		var place := Transform3D(Basis.from_euler(Vector3(rng.randf() - 0.5, rng.randf() * TAU, 0.0)) if i % 3 else Basis.IDENTITY,
				Vector3(rng.randf(), rng.randf(), rng.randf()) * 500.0)
		var shape: PrimitiveMesh
		if i % 5 == 4:
			size.z = size.x
			shape = _shape(CylinderMesh.new(), {"top_radius": size.x * 0.5, "bottom_radius": size.x * 0.5, "height": size.y,
					"radial_segments": 6 + i % 2 * 18, "rings": 1})
			parts.append([size, place, 6 + i % 2 * 18])
		else:
			shape = _shape(BoxMesh.new(), {"size": size})
			parts.append([size, place])
		pieces.append([MeshArrays.of(shape, 0), place])
		by_engine.append_from(shape, 0, place)
	var engine := by_engine.commit_to_arrays()
	var reads := MeshArrays.reads
	var made := {"joined": MeshArrays.joined(pieces), "blocks": MeshArrays.blocks(parts)}
	var task := WorkerThreadPool.add_task(func() -> void: made["blocks, on another thread"] = MeshArrays.blocks(parts))
	while not WorkerThreadPool.is_task_completed(task):
		await t.get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	for way: String in made:
		var ours: Array = made[way]
		var off := [_apart(ours[Mesh.ARRAY_VERTEX], engine[Mesh.ARRAY_VERTEX]), _apart(ours[Mesh.ARRAY_NORMAL], engine[Mesh.ARRAY_NORMAL]),
				_apart(ours[Mesh.ARRAY_TEX_UV], engine[Mesh.ARRAY_TEX_UV]), _apart(ours[Mesh.ARRAY_TANGENT], engine[Mesh.ARRAY_TANGENT])]
		t.check(ours[Mesh.ARRAY_INDEX] == engine[Mesh.ARRAY_INDEX] and off.max() < 0.001 and MeshArrays.reads == reads,
				"many shapes make one surface as the engine makes it, none read back (`%s`, at most %.5f off)" % [way, off.max()])
	var block := MeshArrays.mesh_of(made["blocks"], StandardMaterial3D.new())
	t.check(block.get_surface_count() == 1 and block.surface_get_material(0) is StandardMaterial3D
			and block.surface_get_array_len(0) == (engine[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "and that makes one mesh, in its material")
