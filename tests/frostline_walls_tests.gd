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
