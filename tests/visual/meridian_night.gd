extends RefCounted
## `--meridian-night-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --meridian-night-only [phase ...]` shows Coilrun at each
## phase of the Salt Flat's light cycle (`PlanetType.cycle`), held there
## (`Planet.SkyCycle.fixed_time`): the Rail, the pits from above, a wide
## view, Tower Sweep with its road lamps and signs, and close by a lamp,
## `<phase>_<view>.png`.

## [name, camera at, look at]
const VIEWS := [
	["rail", Vector3(-70, 2.2, 3.5), Vector3(40, 1.5, 0)],
	["pits", Vector3(-150, 22, -90), Vector3(-60, 0, 10)],
	["wide", Vector3(-230, 55, -160), Vector3(40, 0, 180)],
	["tower", Vector3(64, 2.5, 296), Vector3(10, 2.5, 410)],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var cycle: Dictionary = PlanetTypes.get_type("saltflat").cycle
	var count: int = (cycle.phases as Array).size()
	var phases: Array[int] = []
	for a in args:
		if a.is_valid_int():
			phases.append(int(a))
	if phases.is_empty():
		phases.assign(range(count))
	var world := Worlds.get_world("meridian")
	var raid: Raid = world.new_raid()
	v.add_child(raid)
	raid.start(world, 42)
	if raid.player != null:
		raid.player.set_physics_process(false)
		raid.player.visible = false
	var sky_cycle: Node = raid.map.get_node("SkyCycle")
	var camera := Camera3D.new()
	camera.far = 1800.0
	camera.fov = 70.0
	raid.add_child(camera)
	camera.make_current()
	# A phase is held from the start of its outward leg: its leg's length
	# is the period over the legs.
	var leg := float(cycle.period) / float((count - 1) * 2)
	for phase: int in phases:
		sky_cycle.set("fixed_time", leg * phase + 1.0 if phase < count - 1 else leg * (count - 1) + 1.0)
		sky_cycle.call("show_at", sky_cycle.get("fixed_time"))
		await v._settle(30)
		# Close by a road lamp, looking along the road under it.
		var lamp: Transform3D = raid.map.call("lamp_spots")[6]
		var ahead := lamp.basis.x
		var views := VIEWS.duplicate()
		views.append(["lamp", lamp.origin + lamp.basis.z * 7.0 - ahead * 14.0 + Vector3(0, 2.0, 0),
				lamp.origin + lamp.basis.z * 7.0 + ahead * 10.0 + Vector3(0, 2.0, 0)])
		for view: Array in views:
			camera.global_position = view[1]
			camera.look_at(view[2])
			await v._settle(15)
			await v._shot(out_dir.path_join("%d_%s.png" % [phase, view[0]]))
	raid.queue_free()
