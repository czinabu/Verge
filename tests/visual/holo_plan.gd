extends RefCounted
## `--holo-plan-only`: the base's plan table and its hologram, from across
## the hub (as you walk in) and from a step behind the lectern, for a
## before-and-after of the hologram's room names (`--tag`). `--bare` draws
## the room names without a plate (the table is the projector).

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := ""
	var at := args.find("--tag")
	if at >= 0 and at + 1 < args.size():
		tag = "_" + args[at + 1]
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, BaseUpgrades.full(), BasePlan.clean(null))
	v.add_child(base)
	var camera := Camera3D.new()
	camera.fov = 70.0
	base.add_child(camera)
	camera.make_current()
	base.player.visible = false
	await v._settle(30)
	for node: Variant in base.plan_table.find_children("Name_*", "Label3D", true, false):
		var label := node as Label3D
		var plate := label.get_node_or_null(HoloText.PLATE_NAME) as Node3D
		if plate != null and args.has("--bare"):
			plate.visible = false
	var table := base.plan_table.global_transform
	for spot: Array in [["wide", Vector3(0, 1.7, 8.0)], ["near", Vector3(0, 1.7, 3.6)], ["lectern", Vector3(0, 1.75, 2.6)]]:
		camera.global_position = table * (spot[1] as Vector3)
		camera.look_at(table * Vector3(0, 1.4, 0))
		await v._settle(10)
		await v._shot(out_dir.path_join("plan_%s%s.png" % [spot[0], tag]))
	base.queue_free()
	await v._settle(2)
