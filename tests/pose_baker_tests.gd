extends RefCounted
## The far copies' bake (`PoseBaker`) poses and merges a body off the main
## thread: `snapshot` reads only the bones' transforms and each mesh's
## arrays once (`MeshArrays`), and `build` poses every skinned part the way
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
	# The skeleton draws its modifiers' work (the arm, the legs) and then
	# puts its bones back, so a pose is read as `PoseBaker._grab` reads it:
	# in `skeleton_updated`. What the renderer was handed in that update is
	# read once it is over (a deferred call, before the next update).
	var skeleton := bot.find_child("Skeleton3D", true, false) as Skeleton3D
	var parts: Array = []
	var ours := {}
	var expected: Array = []
	var theirs := {}
	var take := func() -> void:
		if not parts.is_empty():
			return
		parts.append_array(baker.snapshot(bot))
		for node in bot.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.skin != null and mi.get_skin_reference() != null and mi.get_skin_reference().get_skeleton().is_valid():
				ours[mi] = PoseBaker._bind_transforms(mi)
	var drawn := func() -> void:
		if parts.is_empty() or not expected.is_empty():
			return
		expected.append_array(_godot_merge(bot))
		for mi: MeshInstance3D in ours:
			var rid := mi.get_skin_reference().get_skeleton()
			var list: Array[Transform3D] = []
			for i in (ours[mi] as Array).size():
				list.append(RenderingServer.skeleton_bone_get_transform(rid, i))
			theirs[mi] = list
	if skeleton != null:
		skeleton.skeleton_updated.connect(take)
		skeleton.skeleton_updated.connect(drawn, CONNECT_DEFERRED)
		for i in 30:
			await t.frames(1)
			if not expected.is_empty():
				break
		skeleton.skeleton_updated.disconnect(take)
		skeleton.skeleton_updated.disconnect(drawn)
	if expected.is_empty():
		parts = baker.snapshot(bot)
		expected = _godot_merge(bot)
	var reads := MeshArrays.size()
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
	t.check(MeshArrays.size() == reads, "a second pose reads no mesh back from the renderer")
	# The bones as the renderer was handed them, worked out without asking
	# it (a question to the renderer waits on it).
	var worst_bone := 0.0
	var checked := 0
	for mi: MeshInstance3D in theirs:
		var list: Array = ours[mi]
		for i in list.size():
			worst_bone = maxf(worst_bone, ((list[i] as Transform3D).origin - (theirs[mi][i] as Transform3D).origin).length())
			checked += 1
	if checked > 0:
		t.check(worst_bone < 0.0001, "each bind's transform matches what the renderer holds (%d binds, %.6f m)" % [checked, worst_bone])
	print("Pose baker: mesh arrays read once, read again when a mesh changes")
	var mesh := ArrayMesh.new()
	var box := BoxMesh.new().get_mesh_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box)
	var first := MeshArrays.of(mesh, 0)
	t.check(MeshArrays.of(mesh, 0) == first, "a mesh's arrays are kept and handed out again")
	mesh.clear_surfaces()
	var sphere := SphereMesh.new().get_mesh_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sphere)
	t.check((MeshArrays.of(mesh, 0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == (sphere[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
			"and read afresh once its surfaces change")
	var simple := PoseBaker.simplified(merged, PoseBaker.FAR_TRIANGLES)
	t.check((simple[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 <= PoseBaker.FAR_TRIANGLES * 2,
			"and it simplifies to a far copy")
	_small_images(t)
	baker.free()
	raid.queue_free()
	Look.enabled = was_on
	await t.frames(2)


## Colours are read from a texture's small image, taken from its own file:
## the same picture `Texture2D.get_image` hands back, without waiting for the
## graphics card. One of each way a texture is stored.
static func _small_images(t: Node) -> void:
	var worst := 0.0
	var read := 0
	for path: String in ["res://assets/characters/humans/body_m_T_Superhero_Male_Dark.png",
			"res://assets/characters/humans/body_rf_T_Hair_2_BaseColor.png",
			"res://assets/vehicles/verge/Verge_Scrapper_Color.jpg"]:
		var texture := load(path) as Texture2D
		var small := PoseBaker._image_in_file(texture)
		if small == null:
			continue
		read += 1
		small.decompress()
		var full := texture.get_image().duplicate() as Image
		if full.is_compressed():
			full.decompress()
		full.resize(small.get_width(), small.get_height(), Image.INTERPOLATE_TRILINEAR)
		var off := 0.0
		for i in 400:
			var a := small.get_pixel((i * 37) % small.get_width(), (i * 61) % small.get_height())
			var b := full.get_pixel((i * 37) % small.get_width(), (i * 61) % small.get_height())
			off += (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0
		worst = maxf(worst, off / 400.0)
	t.check(read == 3 and worst < 0.02, "a texture's small image is read from its own file (%d of 3, %.4f off at worst)" % [read, worst])
	t.check(PoseBaker._image_in_file(GradientTexture2D.new()) == null, "and one with no file of its own is left to the renderer")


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
