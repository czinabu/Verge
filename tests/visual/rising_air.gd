extends RefCounted
## `--rising-air-only`, a mode `visual_check.gd` finds by itself:
## `-- <output_dir> --rising-air-only [--world <id>] [--at <column>]` shoots
## the sign of a world's rising air (`RisingAir`): one column from 140 m
## off, from 50 m at a flier's height, and from the ground beside it.


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var at := args.find("--world")
	var id := args[at + 1] if at >= 0 else "frostline"
	at = args.find("--at")
	var index := int(args[at + 1]) if at >= 0 else 1
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world(id), 42)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	raid.player.visible = false
	raid.player.set_physics_process(false)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 2500.0
	raid.add_child(camera)
	camera.make_current()
	var foot := raid.rising.middle(index, 0.0)
	for view: Array in [["far", 140.0, 14.0, 20.0], ["near", 50.0, 18.0, 16.0], ["foot", 16.0, 1.7, 6.0]]:
		# Down the valley or across the sand: south of it, looking north.
		var from := foot + Vector3(0.12, 0.0, 0.99) * float(view[1])
		from.y = raid.map.call("ground_height", from.x, from.z) + float(view[2])
		camera.look_at_from_position(from, foot + Vector3(0, float(view[3]), 0))
		await v._settle(10)
		await v._shot(out_dir.path_join("rising_%s_%s.png" % [id, view[0]]))
