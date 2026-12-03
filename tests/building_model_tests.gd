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
	_check_notches(t, raid.map)
	raid.queue_free()
	await t.frames(2)


## A tall block with a corner shot off (`map.gd` `_notch_for`): solid up
## to its broken floor in the hole, and to its roof everywhere else, so
## what is solid matches what the model shows.
static func _check_notches(t: Node, map: Node3D) -> void:
	var space := map.get_world_3d().direct_space_state
	var notched := 0
	var right := 0
	for b: Dictionary in map.get("_buildings"):
		if not b.has("notch"):
			continue
		notched += 1
		var notch: Vector4 = b["notch"]
		var size: Vector3 = b["size"]
		var centre: Vector3 = b["center"]
		var corner := Vector3(notch.x * (size.x * 0.5 - 0.5), 0, notch.y * (size.z * 0.5 - 0.5))
		var floor_y := _drop(space, centre + corner + Vector3(0, size.y + 5.0, 0))
		var roof_y := _drop(space, centre - corner + Vector3(0, size.y + 5.0, 0))
		if absf(floor_y - (centre.y + size.y - notch.w)) < 0.05 and absf(roof_y - (centre.y + size.y)) < 0.05:
			right += 1
	t.check(notched >= 2 and right == notched,
			"the tall blocks have a top corner shot off, solid to the broken floor in the hole and to the roof beside it (%d of %d)" % [right, notched])


static func _drop(space: PhysicsDirectSpaceState3D, from: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 40, 0)))
	return (hit["position"] as Vector3).y if not hit.is_empty() else -INF


## The solid box's size an entry was modelled for.
static func _size(entry: Dictionary) -> Vector3:
	match str(entry["kind"]):
		"hall", "shed":
			return Vector3(entry["depth"], entry["height"], entry["length"])
		"stack":
			return Vector3(entry["width"], entry["height"], entry["width"])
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
