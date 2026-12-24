extends RefCounted
## `--sparring-only`, a mode `visual_check.gd` finds by itself: the base's
## sparring room (`SparRoom`), run with `--fixed-fps 60`: the way in from the
## range, the room, the picking wall, and the answers to three tries over the
## partner's head, by the player's own camera in both views.

const SparRoom := preload("res://core/base/spar_room.gd")
const Sparring := SparRoom.Sparring
const BaseUpgrades := preload("res://core/base/base_upgrades.gd")


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	RenderingServer.render_loop_enabled = false
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine", "blade_scrap"], {"primary": "rifle_carbine", "melee": "blade_scrap",
			"frame": "plate_light", "helmet": "visor_scav"}, BaseUpgrades.full())
	v.add_child(base)
	await _ticks(v, 10)
	var me := base.player
	var room := base.spar
	var mid := base.spar_middle()
	me.global_position = base.to_global(mid + Vector3(-2.4, 0.1, 0))
	await _ticks(v, 40)
	var cam := Camera3D.new()
	cam.fov = 75.0
	base.add_child(cam)
	cam.make_current()
	var door_z := -base.range_from() - base.spar_door.x
	for view: Array in [["door", Vector3(-1.5, 1.7, door_z), Vector3(8.0, 1.6, door_z - 0.6)],
			["room", mid + Vector3(-4.6, 2.6, -5.2), mid + Vector3(1.5, 1.0, 1.5)],
			["plates", mid + Vector3(-2.0, 1.65, 2.9), mid + Vector3(-2.0, 1.5, 5.7)]]:
		cam.look_at_from_position(view[1], view[2])
		await _keep(v, out_dir.path_join("sparring_%s.png" % view[0]))
		var with := _draws()
		# The same view without the room and the two people in it.
		base.set_physics_process(false)
		for node: Node3D in [room, room.partner, me]:
			node.visible = false
		RenderingServer.render_loop_enabled = true
		await v._settle(4)
		print("DRAWN %s: %d draws, %d without the room" % [view[0], with, _draws()])
		for node: Node3D in [room, room.partner, me]:
			node.visible = true
		base.set_physics_process(true)
		RenderingServer.render_loop_enabled = false
	cam.queue_free()

	var controller := PlayerController.new()
	controller.setup(me)
	base.add_child(controller)
	controller.set_physics_process(false)
	room.pick("light", "blade_scrap")
	room.start()
	var spar := room.sparring
	spar.gap = Vector2(0.6, 0.6)
	# A parry, then a guard too early, then one too late.
	for shot: Array in [["parry", 0.2], ["early", 0.0], ["late", 0.42]]:
		var was := spar.answers
		var since := -1.0
		while spar.answers == was:
			var to := spar.partner.global_position - me.global_position
			me.cmd.yaw = atan2(-to.x, -to.z)
			me.cmd.aim_dir = Vector3(to.x, 0, to.z).normalized()
			controller.yaw = me.cmd.yaw
			if since < 0.0 and spar._step != Sparring.Step.READY:
				since = 0.0
			me.cmd.secondary = since >= float(shot[1])
			await v.get_tree().physics_frame
			if since >= 0.0:
				since += 1.0 / 60.0
		me.cmd.secondary = false
		print("%s: %s %s" % [shot[0], spar.last, spar.last_note])
		for third: bool in [false, true]:
			controller.view_mode = PlayerController.ViewMode.THIRD if third else PlayerController.ViewMode.FIRST
			await _ticks(v, 6 if not third else 14)
			await _keep(v, out_dir.path_join("sparring_%s_%s.png" % [shot[0], "third" if third else "first"]))
		controller.view_mode = PlayerController.ViewMode.FIRST
	RenderingServer.render_loop_enabled = true
	base.queue_free()
	await _ticks(v, 2)


static func _draws() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)


static func _ticks(v: Node, count: int) -> void:
	for i in count:
		await v.get_tree().physics_frame


static func _keep(v: Node, path: String) -> void:
	RenderingServer.render_loop_enabled = true
	await v._settle(3)
	await v._shot(path)
	RenderingServer.render_loop_enabled = false
