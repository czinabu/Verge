extends RefCounted
## `--sparring-only`, a mode `visual_check.gd` finds by itself: the base's
## sparring room (`SparRoom`), run with `--fixed-fps 60`: the way in from the
## range, the ring, the picking walls and a friend waiting in a corner; then by
## the player's own camera in both views a bout with the partner, and the
## answers to three tries at one move over its head.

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
	room._bring_partner()
	await _ticks(v, 40)
	var cam := Camera3D.new()
	cam.fov = 75.0
	base.add_child(cam)
	cam.make_current()
	var door_z := -base.range_from() - base.spar_door.x
	var half := base.spar_size * 0.5
	for view: Array in [["door", Vector3(-1.5, 1.7, door_z), Vector3(8.0, 1.6, door_z - 0.6)],
			["ring", mid + Vector3(-half.x + 0.7, 3.4, -half.z + 0.9), mid + Vector3(1.0, 0.6, 1.0)],
			["board", mid + Vector3(-half.x + 1.0, 1.7, 4.0), mid + Vector3(half.x, 2.4, -1.0)],
			["plates", mid + Vector3(-half.x + 4.0, 1.6, half.z - 3.0), mid + Vector3(-half.x + 4.0, 1.5, half.z)],
			["drills", mid + Vector3(-half.x + 9.2, 1.6, half.z - 2.6), mid + Vector3(-half.x + 9.2, 1.6, half.z)]]:
		cam.look_at_from_position(view[1], view[2])
		await _keep(v, out_dir.path_join("sparring_%s.png" % view[0]))
		var with := _draws()
		# The same view without the room and the two people in it.
		base.set_physics_process(false)
		for node: Node3D in [room, me]:
			node.visible = false
		RenderingServer.render_loop_enabled = true
		await v._settle(4)
		print("DRAWN %s: %d draws, %d without the room" % [view[0], with, _draws()])
		for node: Node3D in [room, me]:
			node.visible = true
		base.set_physics_process(true)
		RenderingServer.render_loop_enabled = false

	# A friend holds the red corner and waits for you to take the blue one.
	room.send_away()
	base.my_id = "me"
	base.spar_online = true
	base.add_guest("friend", "Mara", ["blade_scrap", "plate_light", "visor_scav"] as Array[String])
	var waiting := ActorCommand.new()
	waiting.yaw = PI * 0.75
	base.guest_moved("friend", room.corner_at(1) + Vector3(-1.3, 0.1, 0.5), Vector3.ZERO, waiting.to_array())
	var card := SparRoom.SparBout.new()
	card.take("friend", "Mara", 1)
	base.take_spar_card(card.view())
	await _ticks(v, 60)
	cam.look_at_from_position(room.corner_at(1) + Vector3(-4.2, 1.7, 2.6), room.corner_at(1) + Vector3(0, 1.1, 0))
	await _keep(v, out_dir.path_join("sparring_corner.png"))
	base.take_spar_card(SparRoom.SparBout.new().view())
	base.remove_guest("friend")
	base.spar_online = false
	cam.queue_free()

	var controller := PlayerController.new()
	controller.setup(me)
	base.add_child(controller)
	controller.set_physics_process(false)
	await _bout(v, out_dir, base, controller)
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


## A bout with the partner: the count, then the fight from both views, each
## taken as the partner's blow comes in.
static func _bout(v: Node, out_dir: String, base: HomeBase, controller: PlayerController) -> void:
	var me := base.player
	var room := base.spar
	me.global_position = base.to_global(room.corner_at(0) + Vector3(2.0, 0.1, -2.0))
	room.pick_level("rookie")
	room.start_bout()
	for shot: Array in [["count", false], ["first", false], ["third", true]]:
		for i in 900:
			var to := room.partner.global_position - me.global_position
			controller.yaw = atan2(-to.x, -to.z)
			me.cmd.yaw = controller.yaw
			me.cmd.aim_dir = Vector3(to.x, 0, to.z).normalized()
			me.cmd.secondary = room.fight.live
			await v.get_tree().physics_frame
			var blade := Sparring.blade_of(room.partner)
			if shot[0] == "count":
				if room.fight.wait > 0.0 and room.fight.wait < 2.5:
					break
			elif room.fight.live and blade != null and blade.is_winding_up() and to.length() < 3.0:
				break
		controller.view_mode = PlayerController.ViewMode.THIRD if shot[1] else PlayerController.ViewMode.FIRST
		await _ticks(v, 10 if shot[1] else 4)
		await _keep(v, out_dir.path_join("sparring_bout_%s.png" % shot[0]))
		print("bout %s: %s" % [shot[0], room.board.text.replace("\n", " / ")])
	me.cmd.secondary = false
	room.end_bout()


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
