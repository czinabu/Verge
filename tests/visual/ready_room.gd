extends RefCounted
## `--ready-room-only`, a mode `visual_check.gd` finds by itself.
## The Ready Room's ready pads before the briefing room's war table, one
## stood on, seen from the way in and from behind the table, in each of the
## room's styles.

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
	for style: String in BasePlan.styles("briefing"):
		var plan := BasePlan.clean(null)
		plan["styles"]["briefing"] = style
		base.show_gear(gear, worn, BaseUpgrades.full(), plan)
		await v._settle(10)
		var spots := base.ready_pad_spots()
		base.player.global_position = base.to_global(spots[1] + Vector3(0, 0.1, 0))
		base.player.velocity = Vector3.ZERO
		await v._settle(12)
		var room := base.room_transform("briefing")
		var table := base.war_transform()
		camera.look_at_from_position(base.to_global(room * Vector3(2.0, 2.4, 0.5)), base.to_global(table * Vector3(0, 0.8, 1.0)))
		await v._settle(4)
		await v._shot(out_dir.path_join("ready_%s_from_door.png" % style))
		camera.look_at_from_position(base.to_global(table * Vector3(-1.5, 2.6, -1.4)), base.to_global(table * Vector3(0.5, 0.6, 2.4)))
		await v._settle(4)
		await v._shot(out_dir.path_join("ready_%s_from_table.png" % style))
	base.queue_free()
	await v._settle(2)
