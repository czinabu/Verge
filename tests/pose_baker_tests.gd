extends RefCounted
## The far copies' bake (`PoseBaker`) poses and merges a body off the main
## thread: `snapshot` reads only the bones' transforms and each mesh's
## arrays once (`_arrays`), and `build` poses every skinned part the way
## `MeshInstance3D.bake_mesh_from_current_skeleton_pose` does. With a
## renderer, a dressed bot's merge is checked against Godot's own bake of
## every part; headless (no skeleton on the renderer) the parts are in
## their rest poses, and the merge against their own arrays.
## `-- --groups pose_baker` runs just these.


static func run(t: Node) -> void:
	print("Pose baker: a body merged off the main thread")
	var was_on := Look.enabled
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	var bot := raid._add_bot(raid._map_nodes("spawn_bot")[0])
	bot.get_node("Brain").set_physics_process(false)
	bot.cmd.move = Vector2(0, 1)
	await t.frames(40)
	var baker := PoseBaker.new()
	var expected := _godot_merge(bot)
	var parts := baker.snapshot(bot)
	var reads := PoseBaker._arrays.size()
	var merged := PoseBaker.build(parts)
	var got: PackedVector3Array = merged[Mesh.ARRAY_VERTEX]
	var want: PackedVector3Array = expected[0]
	t.check(got.size() > 1000 and got.size() == want.size(), "every part's vertices are merged (%d, Godot's bake %d)" % [got.size(), want.size()])
	var worst := 0.0
	for i in mini(got.size(), want.size()):
		worst = maxf(worst, got[i].distance_to(want[i]))
	t.check(worst < 0.001, "%s, within a millimetre of Godot's own (%.5f m)" % [
			"posed by the skeleton" if expected[1] > 0 else "in the rest pose (headless)", worst])
	t.check((merged[Mesh.ARRAY_INDEX] as PackedInt32Array).size() == (expected[2] as PackedInt32Array).size(),
			"with the same triangles")
	baker.snapshot(bot)
	t.check(PoseBaker._arrays.size() == reads, "a second pose reads no mesh back from the renderer")
	var simple := PoseBaker.simplified(merged, PoseBaker.FAR_TRIANGLES)
	t.check((simple[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 <= PoseBaker.FAR_TRIANGLES * 2,
			"and it simplifies to a far copy")
	baker.free()
	raid.queue_free()
	Look.enabled = was_on
	await t.frames(2)


## The merge as it was made before: Godot's bake of each skinned part (where
## the renderer has its skeleton), read back, moved into the body's frame.
## [vertices, parts posed by the skeleton, indices].
static func _godot_merge(body: Node3D) -> Array:
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var posed := 0
	var inv := body.global_transform.affine_inverse()
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() \
				or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		var mesh: Mesh = mi.mesh
		if mi.skin != null:
			var ref := mi.get_skin_reference()
			if ref != null and ref.get_skeleton().is_valid():
				mesh = mi.bake_mesh_from_current_skeleton_pose()
				posed += 1
		if mesh == null:
			continue
		var xf := inv * mi.global_transform
		for s in mesh.get_surface_count():
			if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arrays := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if v.is_empty():
				continue
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			indices.append_array(idx if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty() \
					else PackedInt32Array(range(v.size())))
			verts.append_array(xf * v)
	return [verts, posed, indices]
