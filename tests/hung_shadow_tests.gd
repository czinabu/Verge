extends RefCounted
## The still pieces a chassis hangs on its bones (an exo suit's frame, a
## walker's hull, an android's shell) cast one shadow between them, a
## shadow-only skinned copy on the same bones (`ActorSkin._fold_hung_shadows`,
## `Look.hung_shadow`), not one each. The copy is checked against the
## pieces themselves as the skeleton draws them (in `skeleton_updated`,
## with the arm's and legs' modifiers applied). `-- --groups hung_shadow`.


static func run(t: Node) -> void:
	print("Hung shadow: a chassis's still pieces cast one shadow")
	var was_on := Look.enabled
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	for kind: String in ["exo", "walker", "sentinel"]:
		await _check(t, raid, kind)
	raid.queue_free()
	Look.enabled = was_on
	await t.frames(2)


static func _check(t: Node, raid: Raid, kind: String) -> void:
	var bot := raid._add_bot(raid._map_nodes("spawn_bot")[0])
	bot.get_node("Brain").set_physics_process(false)
	# A fresh skin in the look asked for.
	var old := bot.get_node_or_null("Skin")
	if old != null:
		old.free()
	bot.set_meta("look", kind)
	Look.dress_actor_now(bot)
	await t.frames(20)
	var skin := bot.get_node_or_null("Skin")
	if skin == null:
		t.check(false, "%s: a skin is put on" % kind)
		bot.queue_free()
		return
	var shadow: MeshInstance3D = skin.hung_shadow()
	var pieces: Array[MeshInstance3D] = skin._hung_pieces
	t.check(shadow != null and pieces.size() >= 10, "%s: its hung pieces share one shadow (%d pieces)" % [kind, pieces.size()])
	if shadow == null:
		bot.queue_free()
		return
	t.check(shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
			"%s: the copy only casts a shadow" % kind)
	t.check(pieces.all(func(p: MeshInstance3D) -> bool: return p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
			"%s: and the pieces cast none of their own" % kind)
	var casting := 0
	var names := {}
	# Among the chassis's own attachments (those holding a folded piece),
	# only what moves on its own (the walker's cannon) casts its own.
	var moving: Node = skin._cannon
	for attach in skin._skeleton.get_children():
		if attach is BoneAttachment3D and pieces.any(func(p: Node) -> bool: return attach.is_ancestor_of(p)):
			for node in (attach as Node).find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				if moving != null and moving.is_ancestor_of(mi):
					continue
				if mi.visible and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and mi.layers == 1:
					casting += 1
					var at := "%s/%s" % [attach.name, mi.name]
					names[at] = names.get(at, 0) + 1
	t.check(casting == 0, "%s: every still piece of the chassis is in it (%s)" % [kind, names])
	# Where the copy puts each vertex against where its piece is drawn, in
	# a pose: the same skeleton update, the bones as drawn.
	bot.cmd.move = Vector2(0, 1)
	var skeleton: Skeleton3D = skin._skeleton
	var worst: Array[float] = [-1.0]
	var measure := func() -> void:
		if worst[0] >= 0.0:
			return
		worst[0] = _worst(shadow, pieces, skeleton)
	skeleton.skeleton_updated.connect(measure)
	# Walk a while first, so the pose is not the rest pose.
	await t.frames(15)
	worst[0] = -1.0
	for i in 30:
		await t.frames(1)
		if worst[0] >= 0.0:
			break
	skeleton.skeleton_updated.disconnect(measure)
	t.check(worst[0] >= 0.0 and worst[0] < 0.001, "%s: posed, the copy sits on its pieces (worst %.5f m)" % [kind, worst[0]])
	bot.queue_free()
	await t.frames(2)


## The farthest a vertex of `shadow` (skinned to one bone each) is from the
## same vertex of its piece, both in world space.
static func _worst(shadow: MeshInstance3D, pieces: Array[MeshInstance3D], skeleton: Skeleton3D) -> float:
	var arrays := shadow.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var skin := shadow.skin
	var at := 0
	var worst := 0.0
	for piece in pieces:
		# A BoneAttachment follows its bone in the same update.
		var to_world := piece.global_transform
		for s in piece.mesh.get_surface_count():
			var own: Array = (piece.mesh as PrimitiveMesh).get_mesh_arrays() if piece.mesh is PrimitiveMesh \
					else piece.mesh.surface_get_arrays(s)
			for p: Vector3 in own[Mesh.ARRAY_VERTEX]:
				if at >= verts.size():
					return INF
				var bone := skin.get_bind_bone(bones[at * 4])
				var ours := skeleton.global_transform * skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bones[at * 4]) * verts[at]
				worst = maxf(worst, ours.distance_to(to_world * p))
				at += 1
	return worst if at == verts.size() else INF
