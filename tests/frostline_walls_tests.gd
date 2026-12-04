extends RefCounted
## Frostline's walls (`docs/systems/frostline.md`, "Frostline's look"): the
## slabs along the walls' feet keep their boxes as the solid, clad in
## scanned cliff faces drawn a few at a time (`PlanetProps.field`), with
## icefalls on some. The cladding is view only: without `Look` the boxes are
## the walls, as before.
## The test runner finds this file by itself.

const MapScript := preload("res://worlds/frostline/map.gd")


static func run(t: Node) -> void:
	print("Frostline walls")
	_field(t)
	_icefalls(t)
	await _map(t)


## A placed field draws one batch a variant a cell, worn in the planet's
## ground, and nothing at all on a headless server.
static func _field(t: Node) -> void:
	var glacier := PlanetTypes.get_type("glacier")
	var holder := Node3D.new()
	t.add_child(holder)
	var was := Look.enabled
	Look.enabled = false
	t.check(PlanetProps.field(holder, glacier, "cliff", [[0, Transform3D.IDENTITY]]) == null,
			"a placed field is nothing where nothing is drawn")
	Look.enabled = true
	var placed: Array = []
	for i in 40:
		# Two cells, two variants each.
		placed.append([i % 2, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 8.0), Vector3(10.0 + (i % 4) * 2.0, 0, 30.0 + float(i / 20) * 150.0))])
	var field := PlanetProps.field(holder, glacier, "cliff", placed, 100.0)
	Look.enabled = was
	var batches := field.get_children().filter(func(n: Node) -> bool: return n is MultiMeshInstance3D)
	t.check(batches.size() == 4, "forty faces in two cells of two variants are four draws, not forty (%d)" % batches.size())
	var count := 0
	var worn := true
	for node: MultiMeshInstance3D in batches:
		count += node.multimesh.instance_count
		worn = worn and node.material_override != null
	t.check(count == 40 and worn, "every face is placed, worn in the planet's ground")
	holder.queue_free()


## The icefalls are the curtains modelled in Blender, each fitted inside its
## slab's box (so no ice stands where nothing is solid), worn in the ice.
static func _icefalls(t: Node) -> void:
	var map: Node3D = MapScript.new()
	var loaded := true
	for v in MapScript.ICE_VARIANTS:
		loaded = loaded and map.call("_ice_mesh", v) != null
	t.check(loaded, "every icefall curtain loads")
	var size := Vector3(7, 15, 3)
	var inside := true
	for side: float in [-1.0, 1.0]:
		var slab := Transform3D(Basis.from_euler(Vector3(0, PI / 2.0 + side * 0.06, side * 0.08)), Vector3(40, 8, 12))
		var fit: Transform3D = map.call("_icefall", slab, size, side, 4.0 if side > 0.0 else 0.0)
		var box := AABB(-size * 0.5, size).grow(0.05)
		for corner in [Vector3(-0.5, 0, 0), Vector3(0.5, 2, 0), Vector3(0, 1, -MapScript.ICE_DEPTH)]:
			var local: Vector3 = slab.affine_inverse() * (fit * corner)
			# The curtain runs past the box's sides as the cladding does, so it meets the next.
			inside = inside and absf(local.y) <= box.end.y and absf(local.z) <= box.end.z and absf(local.x) <= size.x * 0.65
	t.check(inside, "an icefall fills its slab's box and stands no further out")
	t.check(Look.SURFACES.has("ice"), "the glacial ice is a surface")
	map.free()


## The map's slabs stay solid, and their boxes still draw where `Look` is off.
static func _map(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 4242)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	await t.frames(2)
	var slabs: Array = raid.map.get("_slabs")
	var solid := true
	var shown := true
	for slab: Dictionary in slabs:
		var body: Node3D = slab["body"]
		solid = solid and body is StaticBody3D and body.get_children().any(func(n: Node) -> bool: return n is CollisionShape3D)
		for child in body.get_children():
			if child is MeshInstance3D:
				shown = shown and (child as MeshInstance3D).visible
	t.check(slabs.size() > 100, "the walls' feet are lined with slabs (%d)" % slabs.size())
	t.check(solid, "every slab is still a solid box")
	t.check(shown, "and without the cladding its box is what you see")
	raid.queue_free()
	await t.frames(2)
