extends RefCounted
## Buildings modelled in Blender (`tools/blender/build_buildings.py`,
## `Look.building_model`): every building Ashfront wants a model for has
## one, built at its size, so the model stands where its solid box does.
## When this fails after a layout change, run `game_buildings.gd` and
## `build_buildings.py` again (`tools/blender/README.md`, "Buildings").
## `-- --groups building_model` runs just these.

const AshfrontMap := preload("res://worlds/ashfront/map.gd")
## How far a model's trims (ledges, coping, columns, sills, wall units)
## may stand proud of its solid box, and how high over its roof its
## parapet, roof clutter or a sawtooth's teeth may go.
const PROUD := 0.75
const OVER_ROOF := 2.9


static func run(t: Node) -> void:
	print("Building models: Ashfront's buildings")
	await _check_ashfront(t)


static func _check_ashfront(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	await t.frames(3)
	var models: Array[Dictionary] = raid.map.call("building_models")
	t.check(models.size() >= 15, "Ashfront asks for its blocks, halls and stacks to be modelled (%d)" % models.size())
	var missing: Array[String] = []
	var off: Array[String] = []
	for entry: Dictionary in models:
		var path: String = AshfrontMap.BUILDINGS + str(entry["file"]) + ".glb"
		if not ResourceLoader.exists(path):
			missing.append(entry["file"])
			continue
		var size := _size(entry)
		var box := _bounds(path)
		# A wreck's parts are modelled round their box's middle, not its foot.
		if str(entry["kind"]) in ["hull", "fin", "wing"]:
			box.position.y += size.y * 0.5
		var half := Vector2(size.x, size.z) * 0.5 + Vector2(PROUD, PROUD)
		var fits := box.position.x >= -half.x and box.end.x <= half.x and box.position.z >= -half.y \
				and box.end.z <= half.y and box.end.y <= size.y + OVER_ROOF and box.end.y >= size.y - 0.1 \
				and box.position.y <= 0.0
		# Each wall reaches its box's side, so nothing shoots through thin air.
		var fills := box.size.x >= size.x - 0.05 and box.size.z >= size.z - 0.05
		if not (fits and fills):
			off.append("%s (%s against %s)" % [entry["file"], box, size])
	t.check(missing.is_empty(), "every building has its model (missing: %s)" % ", ".join(missing))
	t.check(off.is_empty(), "each model fills its solid box and stays within its trims (off: %s)" % ", ".join(off))
	raid.queue_free()
	await t.frames(2)


## The solid box's size an entry was modelled for.
static func _size(entry: Dictionary) -> Vector3:
	match str(entry["kind"]):
		"hall", "shed":
			return Vector3(entry["depth"], entry["height"], entry["length"])
		"stack":
			return Vector3(entry["width"], entry["height"], entry["width"])
		"hull", "fin", "wing":
			return Vector3(entry["w"], entry["h"], entry["d"])
	return Vector3(entry["w"], entry["h"], entry["d"])


static func _bounds(path: String) -> AABB:
	var model := (load(path) as PackedScene).instantiate() as Node3D
	var box := AABB()
	var first := true
	for found in model.find_children("*", "MeshInstance3D", true, false):
		var shape := found as MeshInstance3D
		var place := Transform3D.IDENTITY
		var node: Node = shape
		while node != model:
			place = (node as Node3D).transform * place
			node = node.get_parent()
		var part := place * shape.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	model.free()
	return box
