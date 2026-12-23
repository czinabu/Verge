extends RefCounted
## What a round does to the ground (docs/systems/guns-and-feel.md "Ground
## hits"): what was struck is told from the body itself, the look and the
## sound agree on it, each kind breaks up its own way and keeps a hole, no
## hit makes a node, and the holes go by themselves.


static func run(t: Node) -> void:
	print("Ground hits")
	_check_kinds(t)
	_check_struck(t)
	var was := ShotFx.enabled
	ShotFx.enabled = true
	await _check_hits(t)
	ShotFx.enabled = was


static func _check_kinds(t: Node) -> void:
	var gaps: Array[String] = []
	for kind: String in StruckGround.KINDS:
		if not ShotFx.HITS.has(kind) or not StruckGround.DUST.has(kind) or not Sfx.IMPACT_BY_GROUND.has(kind) \
				or not str(ShotFx.HITS[kind].mark) in ShotFx.MARKS or not ShotFx.CAPS.has(ShotFx.HITS[kind].bit):
			gaps.append(kind)
	for name: String in Look.SURFACES:
		if not StruckGround.SURFACES.has(name) or not StruckGround.SURFACES[name][0] in StruckGround.KINDS:
			gaps.append("surface " + name)
	t.check(gaps.is_empty(), "every kind of ground and every surface has its hit, dust, sound and hole %s" % str(gaps))


static func _body(t: Node, parts: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	for part: Array in parts:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[1]
		box.material = part[0]
		mesh.mesh = box
		mesh.position = part[2]
		body.add_child(mesh)
	t.add_child(body)
	return body


static func _check_struck(t: Node) -> void:
	var kind := func(body: Object, at: Vector3) -> String: return StruckGround.of(body, null, at)[0]
	# A wooden wall with a steel trim, moved and turned.
	var wall := _body(t, [[Look.surface("wood"), Vector3(4, 3, 0.3), Vector3(0, 1.5, 0)],
			[Look.surface("metal"), Vector3(4, 0.4, 0.4), Vector3(0, 2.8, 0)]])
	wall.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(20, 0, -9))
	t.check(kind.call(wall, wall.transform * Vector3(1, 1, 0.15)) == "wood", "a round into a wooden wall strikes wood")
	t.check(kind.call(wall, wall.transform * Vector3(1, 2.8, 0.2)) == "metal", "and its steel trim strikes metal")
	t.check(Sfx.impact_voice(wall, false, wall.transform * Vector3(1, 1, 0.15)) == "impact_wood", "and sounds like it")
	wall.set_meta("struck", "ice")
	t.check(kind.call(wall, Vector3.ZERO) == "ice", "a body that says what it is wins")
	wall.free()
	var gone: Variant = null
	t.check(kind.call(gone, Vector3.ZERO) == "hard", "anything unknown is plain stone")
	var crate := StaticBody3D.new()
	crate.set_meta(SolidProp.META, "AC.glb")
	t.check(kind.call(crate, Vector3.ZERO) == "metal", "a machine on a map is metal")
	crate.free()
	var ground := Terrain.new()
	for id: String in {"frostline": "snow", "ashfront": "dirt", "dunes": "soft"}:
		var world := Worlds.get_world(id)
		var found := StruckGround.of(ground, world, Vector3(60, 0, -60))
		t.check(found[0] == {"frostline": "snow", "ashfront": "dirt", "dunes": "soft"}[id] and found[1] == world.ground_dust(),
				"%s's open ground is %s, in its own dust" % [id, found[0]])
	ground.free()


static func _check_hits(t: Node) -> void:
	var stage := Node3D.new()
	t.add_child(stage)
	var host := ShotFx.of(stage)
	host.set_process(false)
	host._has_cam = false
	var dust: ShotFx.Layer = host._layers["dust"]
	var streaks: ShotFx.Layer = host._layers["streak"]
	var floor_body := StaticBody3D.new()
	stage.add_child(floor_body)
	var strike := func(kind: String, fx := "rifle") -> void:
		floor_body.set_meta("struck", kind)
		ShotFx.impact(stage, fx, Vector3.ZERO, Vector3.UP, false, Color.WHITE, "", Vector3(0, -1, -1).normalized(), floor_body)
	strike.call("snow")
	var chips: Variant = host._layers.get("body_chip")
	t.check(dust.count >= 3 and streaks.count == 0, "snow bursts up in powder, with no sparks (%d puffs)" % dust.count)
	t.check(dust.col[0].b >= dust.col[0].r and dust.col[0].r > 0.7, "white")
	t.check(chips != null and (chips as ShotFx.Layer).count > 0, "and throws clumps")
	t.check(dust.vel[0].y > 0.0 and dust.vel[0].z < 0.0, "up and on, the way the round would glance")
	var before := dust.count
	strike.call("metal")
	t.check(streaks.count >= 5 and dust.count == before + 1, "metal throws sparks and hardly any dust")
	strike.call("wood")
	t.check((host._layers["body_splinter"] as ShotFx.Layer).count > 0, "wood splinters")
	t.check(host._holes.count == 3, "each leaves its hole")
	var nodes := host.get_child_count()
	for i in 400:
		strike.call(StruckGround.KINDS[i % StruckGround.KINDS.size()], ["rifle", "shotgun", "pulse", "rail"][i % 4])
	t.check(host.get_child_count() == nodes, "400 more make no nodes")
	t.check(host._holes.count == ShotFx.MOST_MARKS and dust.count <= dust.cap, "and keep to their caps")
	var held := host._holes.count
	floor_body.add_to_group("vehicles")
	host._holes.count = 0
	strike.call("metal")
	t.check(host._holes.count == 0, "a vehicle's hull keeps no hole hanging where it was")
	host._holes.count = held
	host._holes.step(ShotFx.MARK_LIFE - 0.1)
	t.check(host._holes.node.visible, "the holes lie there a while")
	host._holes.step(0.2)
	t.check(not host._holes.node.visible and host._holes.count == 0, "then they are all gone")
	stage.queue_free()
	await t.frames(2)
