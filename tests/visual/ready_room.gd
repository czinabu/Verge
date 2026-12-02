extends RefCounted
## `--ready-room-only`, a mode `visual_check.gd` finds by itself.
## The Ready Room's deploy line: the ready pads by the door, one stood on,
## seen from the plan table and from behind the pads, in the hall and the
## spine (the narrowest hub).

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")


static func shoot(v: Node, out_dir: String, _args: PackedStringArray) -> void:
	var gear := ["rifle_carbine", "dmr_longshot", "pistol_machine", "frame_trooper", "helm_warden", "jetpack_mk2"]
	var worn := {"primary": "rifle_carbine", "sidearm": "pistol_machine", "frame": "frame_trooper", "helmet": "helm_warden"}
	var base := HomeBase.new()
	base.show_gear(gear, worn, BaseUpgrades.full())
	v.add_child(base)
	var camera := Camera3D.new()
	camera.fov = 70.0
	base.add_child(camera)
	camera.make_current()
	await v._settle(20)
	for shape: String in ["hall", "spine"]:
		var plan := BasePlan.clean(null)
		plan["shape"] = shape
		base.show_gear(gear, worn, BaseUpgrades.full(), plan)
		await v._settle(10)
		var spots := base.ready_pad_spots()
		base.player.global_position = base.to_global(spots[1] + Vector3(0, 0.1, 0))
		base.player.velocity = Vector3.ZERO
		await v._settle(12)
		var front := base.room_size.z * 0.5
		camera.look_at_from_position(Vector3(2.5, 2.4, spots[0].z - 6.0), Vector3(-0.5, 1.2, front - 0.5))
		await v._settle(4)
		await v._shot(out_dir.path_join("ready_%s_from_table.png" % shape))
		camera.look_at_from_position(Vector3(-2.0, 2.6, front - 1.2), Vector3(0.5, 1.0, spots[0].z - 5.0))
		await v._settle(4)
		await v._shot(out_dir.path_join("ready_%s_from_door.png" % shape))
	base.queue_free()
	await v._settle(2)
