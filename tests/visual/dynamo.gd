extends RefCounted
## `--dynamo-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --dynamo-only [phase ...]` shows Dynamo, the cars'
## circuit, at phases of the Salt Flat's light cycle (by default the first,
## day, and the last, night): from high over the infield, down the straight
## from the grid, the pits and their cars from above, the Spark esses, the
## Brush Hairpin, and close by a road lamp, `dynamo_<phase>_<view>.png`.

const DynamoScript := preload("res://worlds/meridian/dynamo.gd")
## [name, camera at, look at], from Dynamo's `AT`.
const VIEWS := [
	["aerial", Vector3(-60, 150, 260), Vector3(10, 0, -10)],
	["straight", Vector3(-70, 2.0, 127), Vector3(60, 2.0, 132)],
	["pits", Vector3(-10, 22, 195), Vector3(40, 0, 150)],
	["esses", Vector3(70, 14, -30), Vector3(15, 0, -20)],
	["hairpin", Vector3(-90, 16, 40), Vector3(-130, 0, -10)],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var cycle: Dictionary = PlanetTypes.get_type("saltflat").cycle
	var count: int = (cycle.phases as Array).size()
	var phases: Array[int] = []
	for a in args:
		if a.is_valid_int():
			phases.append(int(a))
	if phases.is_empty():
		phases.assign([0, count - 1])
	Race.ambient_races = false
	var world := Worlds.get_world("meridian")
	var raid: Raid = world.new_raid()
	v.add_child(raid)
	raid.start(world, 42)
	if raid.player != null:
		raid.player.set_physics_process(false)
		raid.player.visible = false
	var sky_cycle: Node = raid.map.get_node_or_null("SkyCycle")
	var camera := Camera3D.new()
	camera.far = 1800.0
	camera.fov = 70.0
	raid.add_child(camera)
	camera.make_current()
	var leg := float(cycle.period) / float((count - 1) * 2)
	var at := DynamoScript.AT
	for phase: int in phases:
		if sky_cycle != null:
			sky_cycle.set("fixed_time", leg * phase + 1.0 if phase < count - 1 else leg * (count - 1) + 1.0)
			sky_cycle.call("show_at", sky_cycle.get("fixed_time"))
		await v._settle(30)
		var views := VIEWS.duplicate()
		var lamps: Array = raid.map.get("_dynamo").call("lamp_spots")
		if lamps.size() > 4:
			var lamp: Transform3D = lamps[4]
			var ahead := lamp.basis.x
			views.append(["lamp", lamp.origin + lamp.basis.z * 9.0 - ahead * 16.0 + Vector3(0, 2.0, 0) - at,
					lamp.origin + lamp.basis.z * 9.0 + ahead * 12.0 + Vector3(0, 2.0, 0) - at])
		for view: Array in views:
			camera.global_position = at + (view[1] as Vector3)
			camera.look_at(at + (view[2] as Vector3))
			await v._settle(15)
			await v._shot(out_dir.path_join("dynamo_%d_%s.png" % [phase, view[0]]))
	raid.queue_free()
