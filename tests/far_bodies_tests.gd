extends RefCounted
## Real bots far off drawn as baked copies (`FarBodies`, `PoseBaker`): past
## `far_range` a bot's skin is put out of sight and stops posing, and it is
## drawn as one instance of its look's baked pose where it stands; zoomed
## in on, or near again, it is a real body, posed at once. A player is
## never one. Headless the poses are the parts' rest poses (no skeleton on
## the renderer), which is all the drawing needs. `-- --groups far_bodies`.


static func run(t: Node) -> void:
	print("Far bodies: bots far off drawn as baked copies")
	var was_on := Look.enabled
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	var pens := {}
	for marker in raid._map_nodes("spawn_bot"):
		pens[str(marker.get_meta("faction", ""))] = marker
	var bot := raid._add_bot(pens["gunners"])
	bot.get_node("Brain").set_physics_process(false)
	var camera := Camera3D.new()
	camera.fov = 75.0
	raid.add_child(camera)
	camera.current = true
	# The bot stands still on the range; the camera backs off from it.
	var spot: Vector3 = raid._stand(Vector3(0, 0, -20))
	var stand := func(at: float) -> void:
		bot.global_position = spot
		bot.velocity = Vector3.ZERO
		camera.look_at_from_position(spot + Vector3(0, 1.7, at), spot + Vector3.UP)
	stand.call(20.0)
	await t.frames(30)
	var skin: Node = bot.get_node("Skin")
	var bodies := FarBodies.of(raid)
	t.check(bodies != null and bodies._bodies.any(func(e: Dictionary) -> bool: return e.skin == skin),
			"a bot's skin is handed to its raid's far bodies")
	t.check(not bodies._bodies.any(func(e: Dictionary) -> bool: return e.skin == raid.player.get_node_or_null("Skin")),
			"a player's is not")
	t.check(not skin.far and skin.visible, "20 m off it is a real body")
	stand.call(110.0)
	var waited := 0
	while not skin.far and waited < 2400:
		await t.frames(10)
		waited += 10
	var key: String = skin.far_key()
	var result: Dictionary = PoseBaker.baked.get(key, {})
	t.check(result.has("meshes") and (result.meshes as Array).size() == PoseBaker.POSES
			and (result.meshes as Array).all(func(m: Variant) -> bool: return m is Mesh),
			"its look is baked into every pose (%d frames)" % waited)
	await t.frames(2)
	var room: SubViewport = PoseBaker._rooms.back() if not PoseBaker._rooms.is_empty() else null
	t.check(room != null and not room.is_inside_tree() and not room.own_world_3d and room.find_children("*", "Actor", true, false).is_empty(),
			"the world its stand-in was posed in is kept for the next, empty (making one waits for the drawing)")
	# Bodies alike but for their clothes and skin share a bake: the vertices
	# say which are suit and which bare skin, and each copy carries its own.
	var colours: PackedColorArray = (result.meshes[0] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var marked := {}
	for c in colours:
		marked[snappedf(c.a, 0.01)] = true
	t.check(marked.has(snappedf(PoseBaker.SKIN_MARK, 0.01)) and marked.has(snappedf(PoseBaker.SUIT_MARK, 0.01)),
			"its copy marks bare skin and the undersuit (%s)" % [marked.keys()])
	var own: Color = skin.far_colours()
	var packed := int(own.b - 1.0)
	var tone := Color8(packed >> 16, (packed >> 8) & 255, packed & 255)
	var skin_mat: Array = (skin._materials as Array).filter(func(m: ShaderMaterial) -> bool:
			return m.get_shader_parameter("surface_kind") == 1)
	var real_tone: Color = skin_mat[0].get_shader_parameter("recolor") if not skin_mat.is_empty() else Color.BLACK
	t.check(own.r >= 1.0 and own.b >= 1.0 and own.a == 1.0 and tone.is_equal_approx(Color8(real_tone.r8, real_tone.g8, real_tone.b8)),
			"and it is drawn in its own suit and skin tone (%s against %s)" % [tone, real_tone])
	t.check(skin.far and not skin.visible and not skin.is_processing() and not bot.hand.visible,
			"110 m off it is out of sight and not posed")
	await t.frames(2)
	var drawn := _drawn(bodies)
	t.check(drawn.size() == bodies.far_count() and drawn.any(func(at: Vector3) -> bool: return at.distance_to(bot.global_position) < 0.01),
			"and drawn as a baked copy where it stands, each far body once (%d)" % drawn.size())
	var posed: int = skin._poses_done
	await t.frames(10)
	t.check(skin._poses_done == posed, "a far body is not posed at all")
	# Its pose follows what it does.
	var look: Dictionary = bodies._looks[key]
	bot.velocity = Vector3(0, 0, 5.0)
	bodies._place(bodies._bodies.filter(func(e: Dictionary) -> bool: return e.skin == skin)[0], skin, bot, 0.1)
	var running := false
	for p in PoseBaker.RUN_FRAMES:
		running = running or int(look.counts[p]) > 0
	t.check(running, "moving, it is drawn in its run")
	bot.velocity = Vector3.ZERO
	# Zoomed in on (a scope), it is a real body again, posed at once.
	camera.fov = 8.0
	await t.frames(2)
	t.check(not skin.far and skin.visible and skin.is_processing(), "zoomed in on, it is a real body again")
	await t.frames(2)
	t.check(skin._poses_done > posed and _drawn(bodies).is_empty(), "posed at once, and no copy drawn")
	camera.fov = 75.0
	waited = 0
	while not skin.far and waited < 60:
		await t.frames(5)
		waited += 5
	t.check(skin.far, "zoomed out, a copy again (its look already baked)")
	stand.call(25.0)
	await t.frames(3)
	t.check(not skin.far and skin.visible and bot.hand.visible, "walked near, a real body with its gun in hand")
	camera.queue_free()
	await t._end_raid(raid)
	Look.enabled = was_on


## Where each far body is drawn this frame, read back from the buffers
## handed to the draws (a headless renderer keeps no instances).
static func _drawn(bodies: FarBodies) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for look: Dictionary in bodies._looks.values():
		for p in PoseBaker.POSES:
			var multimesh: MultiMesh = look.multimeshes[p]
			if multimesh == null:
				continue
			var buffer: PackedFloat32Array = look.buffers[p]
			for i in multimesh.visible_instance_count:
				out.append(Vector3(buffer[i * 16 + 3], buffer[i * 16 + 7], buffer[i * 16 + 11]))
	return out
