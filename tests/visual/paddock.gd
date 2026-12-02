extends RefCounted
## `--paddock-only`, a mode `visual_check.gd` finds by itself.
##
## Meridian's paddock at night (`worlds/meridian/paddock.gd`): where you
## arrive in the car park (first and third person), the arch, the street
## with the league wall, where a returner lands, and the whole of it from
## above with race control beyond.

const Paddock := preload("res://worlds/meridian/paddock.gd")


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	Raid.forget_visits()
	var world := Worlds.get_world("meridian")
	var raid: Raid = world.new_raid()
	v.add_child(raid)
	raid.start(world, 42, [Loadout.BARE] as Array[String])
	var sky_cycle: Node = raid.map.get_node_or_null("SkyCycle")
	if sky_cycle != null:
		# Held at night, the paddock's busiest look.
		var cycle: Dictionary = PlanetTypes.get_type("saltflat").cycle
		sky_cycle.set("fixed_time", float(cycle.period) * 0.5)
		sky_cycle.call("show_at", sky_cycle.get("fixed_time"))
	var controller := PlayerController.new()
	controller.setup(raid.player)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	var me := raid.player
	controller.pitch = 0.05
	await v._settle(90)
	await v._shot(out_dir.path_join("paddock_arrival.png"))
	controller.view_mode = PlayerController.ViewMode.THIRD
	await v._settle(20)
	await v._shot(out_dir.path_join("paddock_arrival_third.png"))
	controller.view_mode = PlayerController.ViewMode.FIRST
	for stop: Array in [["paddock_arch", Vector3(Paddock.ARCH_X - 14.0, 0.3, -28.0), Paddock.FACING, 0.12],
			["paddock_street", Paddock.RETURN_AT, Paddock.FACING, 0.02],
			["paddock_wall", Vector3(Paddock.ARCH_X + 9.0, 0.3, -32.0), 0.0, 0.15],
			["paddock_trucks", Vector3(Paddock.ARCH_X + 9.0, 0.3, -24.0), PI, 0.05]]:
		me.global_position = stop[1]
		me.velocity = Vector3.ZERO
		controller.yaw = stop[2]
		controller.pitch = stop[3]
		await v._settle(30)
		await v._shot(out_dir.path_join("%s.png" % stop[0]))
	var camera := Camera3D.new()
	camera.fov = 60.0
	camera.far = 1800.0
	raid.add_child(camera)
	camera.make_current()
	hud.visible = false
	for view: Array in [["paddock_overview", Vector3(-275, 60, 25), Vector3(-200, 0, -30)],
			["paddock_from_above", Vector3(-235, 110, -28.5), Vector3(-205, 0, -28)]]:
		camera.look_at_from_position(view[1], view[2])
		await v._settle(10)
		await v._shot(out_dir.path_join("%s.png" % view[0]))
	camera.queue_free()
	raid.queue_free()
	Raid.forget_visits()
