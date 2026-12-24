extends RefCounted
## `--beacon-run-only`, a mode `visual_check.gd` finds by itself: a beacon's
## offer to push on (`BeaconRun`), in Frostline.
##
##   visual_check.tscn -- <dir> --beacon-run-only
##
## saves to `<dir>/beacon_run/`: the offer at the Mouth Beacon in each view
## (`offer_first.png`, `offer_third.png`), the leg under way (`leg.png`) and
## the parcel by the next beacon (`parcel.png`).


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	Profile.persist = false
	var dir := out_dir.path_join("beacon_run")
	DirAccess.make_dir_recursive_absolute(dir)
	var raid := Raid.new()
	v.add_child(raid)
	raid.start(Worlds.get_world("frostline"), 42)
	for bot in raid.bots:
		bot.process_mode = Node.PROCESS_MODE_DISABLED
		bot.visible = false
	var me := raid.player
	var controller := PlayerController.new()
	controller.setup(me)
	raid.add_child(controller)
	var hud := Hud.new()
	hud.setup(raid, controller)
	raid.add_child(hud)
	await _wait(v, 40)
	controller.set_physics_process(false)
	_stand(raid, controller, raid.beacons[0], 2.3)
	controller.view_mode = PlayerController.ViewMode.FIRST
	await _wait(v, 40)
	await v._shot(dir.path_join("offer_first.png"))
	controller.view_mode = PlayerController.ViewMode.THIRD
	await _wait(v, 40)
	await v._shot(dir.path_join("offer_third.png"))
	controller.view_mode = PlayerController.ViewMode.FIRST
	raid.beacon_run.use(raid.beacons[0], me)
	await _wait(v, 20)
	await v._shot(dir.path_join("leg.png"))
	raid._count(raid.state_for(me), "kills", 2)
	_stand(raid, controller, raid.beacons[1], 5.4)
	controller.pitch = -0.15
	me.cmd.pitch = controller.pitch
	await _wait(v, 60)
	await v._shot(dir.path_join("parcel.png"))
	raid.queue_free()
	await _wait(v, 3)


## Stands the player `out` metres from the beacon, on the valley's side, looking at its mast.
static func _stand(raid: Raid, controller: PlayerController, beacon: Node3D, out: float) -> void:
	var me := raid.player
	var way := Vector3(-signf(beacon.global_position.x), 0, 0.35).normalized()
	var at := beacon.global_position + way * out
	at.y = float(raid.map.call("ground_height", at.x, at.z))
	me.global_position = raid._stand(at)
	me.velocity = Vector3.ZERO
	controller.yaw = atan2(way.x, way.z)
	controller.pitch = -0.05
	me.cmd.yaw = controller.yaw
	me.cmd.pitch = controller.pitch
	me.rotation.y = controller.yaw


## Waits `count` frames and draws only the last few.
static func _wait(v: Node, count: int) -> void:
	RenderingServer.render_loop_enabled = false
	await v._settle(maxi(count - 3, 0))
	RenderingServer.render_loop_enabled = true
	await v._settle(mini(count, 3))
