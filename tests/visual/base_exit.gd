extends RefCounted
## `-- <output_dir> --base-exit-only`, a mode `visual_check.gd` finds by
## itself. The way out of your base, a portal onto the Concourse
## (`HomeBase._build_door`): from across the room, close up, and with you
## standing in it. The door takes you at once (`door_walk_in_time` 0), so no
## count shows; nothing listens for the trip here, so you stay in view.
## `--walk-in-count` sets a count of 30 s to show the count over the door.


static func shoot(vc: Node, out_dir: String, args: PackedStringArray) -> void:
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, [])
	vc.add_child(base)
	var camera := Camera3D.new()
	camera.fov = 70.0
	base.add_child(camera)
	camera.make_current()
	await vc._settle(40)
	var door: Node3D = base.door
	var face := door.global_position
	var inward: Vector3 = door.global_transform.basis.z
	var side := inward.cross(Vector3.UP)
	camera.look_at_from_position(face + inward * 7.0 + side * 2.0 + Vector3(0, 0.6, 0), face)
	await vc._settle(6)
	await vc._shot(out_dir.path_join("base_exit_room.png"))
	camera.look_at_from_position(face + inward * 3.4 + Vector3(0, 0.2, 0), face)
	await vc._settle(6)
	await vc._shot(out_dir.path_join("base_exit_close.png"))
	if "--walk-in-count" in args:
		base.door_walk_in_time = 30.0
	base.player.global_position = Vector3(face.x, 0.1, face.z) + inward * 0.6
	base.player.cmd.yaw = atan2(inward.x, inward.z)
	camera.look_at_from_position(face + inward * 4.2 + side * 1.2 + Vector3(0, 0.5, 0), face)
	for i in 50:
		base.player.global_position = Vector3(face.x, 0.1, face.z) + inward * 0.6
		await vc.get_tree().physics_frame
	await vc._shot(out_dir.path_join("base_exit_walk_in.png"))
	base.queue_free()
	await vc._settle(2)
