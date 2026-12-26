extends RefCounted
## A place raised a little a frame under the lane between worlds
## (`Look.spread_dressing`), its numbers worked out on other cores, is the
## very place built at once: the same solid shapes, the same marks the game
## looks for, the same things drawn, each where it was, and no error logged on
## the way that the other does not log. The launch worlds and the base.
## `-- --groups place_spread` runs just these.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const GearShapes := preload("res://core/visual/gear_shapes.gd")
const ErrorSpam := preload("res://tests/error_spam_tests.gd")

## What keeps time by the wall clock (Ashfront's giants, its drifting
## shafts of sun): only counted, whatever it is doing.
const BY_THE_CLOCK: Array[String] = ["Giants/", "SunShafts/"]
## A studio out of sight that comes and goes as looks need baking.
const PASSING: Array[String] = ["PoseBaker"]


static func run(t: Node) -> void:
	print("Places raised under the lane")
	var was := Look.enabled
	Look.enabled = true
	for id: String in ["ashfront", "frostline", "plaza"]:
		var world := Worlds.get_world(id)
		await _compare(t, world.display_name, func(place: Node) -> Node:
			(place as Raid).start_client(world)
			return (place as Raid).map, func() -> Node: return Raid.new())
	await _compare(t, "Your base", func(place: Node) -> Node: return place, func() -> Node:
		var base := HomeBase.new()
		base.show_gear(["rifle_carbine", "smg_stinger", "pistol_scrap", "frame_trooper", "chip_blink", "bike_raider"] as Array[String],
				{"primary": "rifle_carbine", "sidearm": "pistol_scrap", "frame": "frame_trooper"}, BaseUpgrades.full())
		return base)
	Look.enabled = was


## Raises what `make` gives twice, at once and spread, `start` handing over
## the place to look at once it is in the tree.
static func _compare(t: Node, title: String, start: Callable, make: Callable) -> void:
	var built: Array[Dictionary] = []
	var logged: Array[ErrorSpam.ErrorCount] = []
	for spread: bool in [false, true]:
		logged.append(ErrorSpam.watch())
		var root: Node = make.call()
		# Held still, so what moves is where it was put.
		root.process_mode = Node.PROCESS_MODE_DISABLED
		Look.spread_dressing = spread
		t.add_child(root)
		var place: Node = start.call(root)
		t.check(Look.is_building(place) == spread, "%s is %s" % [title, "raised a little a frame under the lane" if spread else "built at once anywhere else"])
		# In real time: other cores take as long as they take. What enters
		# with the last step asks for its dressing a frame later, and gear
		# built at once is a sketch until a worker has its worn surface.
		var quiet := 0
		var give_up := Time.get_ticks_msec() + 90000
		while quiet < 5 and Time.get_ticks_msec() < give_up:
			await t.get_tree().process_frame
			quiet = 0 if Look.is_dressing() or not GearShapes.ready(place) else quiet + 1
		Look.spread_dressing = false
		built.append(_census(place))
		root.queue_free()
		await t.frames(3)
		OS.remove_logger(logged[-1])
	t.check(logged[1].count <= logged[0].count, "%s: nothing goes wrong on the way (%d errors at once, %d raised: %s)" % [
			title, logged[0].count, logged[1].count, logged[1].said()])
	for part: String in built[0]:
		var off := _apart(built[0][part], built[1][part])
		for line: String in off.slice(0, 6):
			print("    ", line)
		t.check(not (built[0][part] as Dictionary).is_empty() and off.is_empty(),
				"%s: what is %s is the same either way (%d kinds, %d differ)" % [title, part, built[0][part].size(), off.size()])


## Everything in `place`, each kind of thing at each spot -> how many.
static func _census(place: Node) -> Dictionary:
	var out := {"solid": {}, "marked": {}, "drawn": {}}
	for node: Node3D in place.find_children("*", "Node3D", true, false):
		var path := str(place.get_path_to(node))
		if PASSING.any(func(part: String) -> bool: return path.contains(part)):
			continue
		if BY_THE_CLOCK.any(func(part: String) -> bool: return path.begins_with(part)):
			_count(out["drawn"], "%s in %s" % [node.get_class(), path.get_slice("/", 0)])
			continue
		var at := _spot(node)
		for group in node.get_groups():
			if not str(group).begins_with("_"):
				_count(out["marked"], "%s %s" % [group, at])
		if node is CollisionShape3D and node.shape != null:
			_count(out["solid"], "%s %s" % [_shape(node.shape), at])
		elif node is MeshInstance3D and node.mesh != null:
			_count(out["drawn"], "%s %s" % [_mesh(node.mesh), at])
		elif node is MultiMeshInstance3D and node.multimesh != null:
			_count(out["drawn"], "%d of one mesh, %d %s" % [node.multimesh.instance_count, hash(node.multimesh.buffer), at])
		elif node is Label3D:
			_count(out["drawn"], "'%s' %d %s" % [node.text, node.font_size, at])
		elif node is Light3D or node is Decal or node is GPUParticles3D:
			_count(out["drawn"], "%s %s" % [node.get_class(), at])
	return out


static func _spot(node: Node3D) -> String:
	var at := node.global_transform
	return "%s %s %s" % [at.origin.snappedf(0.01), at.basis.x.snappedf(0.01), at.basis.z.snappedf(0.01)]


static func _shape(shape: Shape3D) -> String:
	if shape is ConcavePolygonShape3D:
		return "%d corners %d" % [shape.get_faces().size(), hash(shape.get_faces())]
	if shape is ConvexPolygonShape3D:
		return "%d points %d" % [shape.points.size(), hash(shape.points)]
	if shape is HeightMapShape3D:
		return "ground %d" % hash(shape.map_data)
	if shape is BoxShape3D:
		return "box %s" % shape.size.snappedf(0.001)
	return "%s %s %s" % [shape.get_class(), shape.get("radius"), shape.get("height")]


static func _mesh(mesh: Mesh) -> String:
	if mesh is PrimitiveMesh:
		return "%s %s" % [mesh.get_class(), mesh.get_aabb().size.snappedf(0.001)]
	var out := "%d surfaces" % mesh.get_surface_count()
	if mesh is ArrayMesh:
		for s in mesh.get_surface_count():
			out += " %d/%d" % [mesh.surface_get_array_len(s), mesh.surface_get_array_index_len(s)]
	return out


static func _count(kinds: Dictionary, what: String) -> void:
	kinds[what] = int(kinds.get(what, 0)) + 1


static func _apart(a: Dictionary, b: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for what: String in a:
		if int(b.get(what, 0)) != int(a[what]):
			out.append("%s: %d at once, %d spread" % [what, a[what], b.get(what, 0)])
	for what: String in b:
		if not a.has(what):
			out.append("%s: none at once, %d spread" % [what, b[what]])
	return out
