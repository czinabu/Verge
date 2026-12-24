extends RefCounted
## Buildings modelled in Blender (`tools/blender/build_buildings.py`,
## `Look.building_model`): every building Ashfront and the Concourse want a
## model for has one, built at its size, so the model stands where its
## solid box does.
## When this fails after a layout change, run `game_buildings.gd` and
## `build_buildings.py` again (`tools/blender/README.md`, "Buildings").
## `-- --groups building_model` runs just these.

const AshfrontMap := preload("res://worlds/ashfront/map.gd")
const PlazaMap := preload("res://worlds/plaza/map.gd")
## How far a model's trims (ledges, coping, columns, sills, wall units)
## may stand proud of its solid box, and how high over its roof its
## parapet, roof clutter or a sawtooth's teeth may go.
const PROUD := 0.75
const OVER_ROOF := 2.9


static func run(t: Node) -> void:
	print("Building models: Ashfront's buildings")
	await _check_ashfront(t)
	print("Building models: the Concourse's district buildings")
	await _check_plaza(t)


static func _check_ashfront(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	await t.frames(3)
	var models: Array[Dictionary] = raid.map.call("building_models")
	t.check(models.size() >= 15, "Ashfront asks for its blocks, halls and stacks to be modelled (%d)" % models.size())
	_check_fits(t, models, AshfrontMap.BUILDINGS)
	_check_notches(t, raid.map)
	raid.queue_free()
	await t.frames(2)


## The Concourse's clan hall, quarters, apartment blocks, arena gatehouse,
## transit hall, Market Row's shopfronts and the near towers: each modelled at its box's size, the box still solid
## where the model stands (`map.gd` `_building`).
static func _check_plaza(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.social_world(), 5)
	# The map shows its vehicles a frame each, then finishes (its "view_far").
	for _i in 600:
		if raid.map.has_meta("view_far"):
			break
		await t.frames(1)
	await t.frames(3)
	var models: Array[Dictionary] = raid.map.call("building_models")
	t.check(models.size() >= 7, "the Concourse asks for its district buildings to be modelled (%d)" % models.size())
	_check_fits(t, models, PlazaMap.BUILDINGS, true)
	# Modelled or not, each building's box stays solid: reach into its
	# middle from just in front of it and you meet its face.
	var space := raid.map.get_world_3d().direct_space_state
	var stopped := 0
	var buildings: Array = raid.map.get("_buildings")
	for b: Dictionary in buildings:
		var entry: Dictionary = b["model"]
		var turn := Basis(Vector3.UP, float(b["yaw"]))
		var foot: Vector3 = b["foot"]
		# A box that starts over its foot (a shopfront's block on the shop's
		# roof, the shop open below it) is reached a metre over its start.
		var up := float(entry.get("from", 0.0)) + 1.0
		var face := foot + turn * Vector3(0, up, float(entry["d"]) * 0.5)
		var from := face + turn * Vector3(0, 0, 0.25)
		var query := PhysicsRayQueryParameters3D.create(from, foot + Vector3(0, up, 0))
		query.collision_mask = Actor.LAYER_WORLD
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and (hit["position"] as Vector3).distance_to(face) < 0.3:
			stopped += 1
	t.check(buildings.size() >= 8 and stopped == buildings.size(),
			"every district building is solid at its front face (%d of %d)" % [stopped, buildings.size()])
	raid.queue_free()
	await t.frames(2)


## Every entry in `models` has its model in `dir`, filling its solid box
## and standing proud of it only by its trims.
## With `styled`, a building may reach past its box where its style makes
## more of it solid (the Concourse's `_style_solids`: a stadium's drum, a
## maglev line, banner towers): the model is held to the bounds of all of
## its solids instead.
static func _check_fits(t: Node, models: Array[Dictionary], dir: String, styled := false) -> void:
	var missing: Array[String] = []
	var off: Array[String] = []
	for entry: Dictionary in models:
		var path: String = dir + str(entry["file"]) + ".glb"
		if not ResourceLoader.exists(path):
			missing.append(entry["file"])
			continue
		var size := _size(entry)
		var box := _bounds(path)
		var solid := AABB(Vector3(-size.x * 0.5, 0, -size.z * 0.5), size)
		if styled:
			solid = _solid_bounds(solid, entry)
		var grown := solid.grow(PROUD)
		var fits := box.position.x >= grown.position.x and box.end.x <= grown.end.x \
				and box.position.z >= grown.position.z and box.end.z <= grown.end.z \
				and box.end.y <= solid.end.y + OVER_ROOF and box.end.y >= size.y - 0.1 and box.position.y <= 0.0
		# Each wall reaches its box's side, so nothing shoots through thin air.
		var fills := box.size.x >= size.x - 0.05 and box.size.z >= size.z - 0.05
		if str(entry["kind"]) == "steel":
			# Its reach is evened up about its middle, so it fills one side,
			# short of it by the end of a slanted stair's solid slab.
			fills = maxf(-box.position.x, box.end.x) >= size.x * 0.5 - 0.35 and maxf(-box.position.z, box.end.z) >= size.z * 0.5 - 0.35
		if not (fits and fills):
			off.append("%s (%s against %s)" % [entry["file"], box, size])
	t.check(missing.is_empty(), "every building has its model (missing: %s)" % ", ".join(missing))
	t.check(off.is_empty(), "each model fills its solid box and stays within its trims (off: %s)" % ", ".join(off))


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


## `box` grown by every solid piece the entry's style adds.
static func _solid_bounds(box: AABB, entry: Dictionary) -> AABB:
	var parts: Array = PlazaMap._style_solids(entry)
	for part: Variant in parts:
		if part is Array:
			box = box.merge(AABB((part[1] as Vector3) - (part[0] as Vector3) * 0.5, part[0]))
		elif part is Dictionary:
			var r: float = part["radius"]
			var at: Vector3 = part["at"]
			box = box.merge(AABB(at - Vector3(r, float(part["height"]) * 0.5, r), Vector3(r * 2.0, part["height"], r * 2.0)))
		else:
			for p: Vector3 in part:
				box = box.expand(p)
	return box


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
