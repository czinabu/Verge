extends RefCounted
## `--layouts-only`, a mode `visual_check.gd` finds by itself.
## The base's rooms from straight above, as a floor plan: every spot
## filled, the ceiling cut away. `--form whole|small|starter` (whole),
## `--rooms armory,gear` for some of them, `--style <n>` for one of each
## room's three styles (0 the free one), `--shapes hall,ring` for hub
## shapes instead of rooms, `--tag <t>` for before and after.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var tag := _arg(args, "--tag")
	tag = "" if tag == "" else "_" + tag
	var form := _arg(args, "--form")
	var upgrades := BaseUpgrades.full()
	if form == "small":
		for room: String in BasePlan.ROOMS:
			upgrades.erase(str(BasePlan.ROOMS[room]["opens"]))
	elif form == "starter":
		upgrades.clear()
	else:
		form = "whole"
	var stash: Array[String] = []
	for id: String in ItemDB.all_ids():
		stash.append(id)
	var base := HomeBase.new()
	base.show_gear(stash, {}, upgrades, BasePlan.clean(null))
	v.add_child(base)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	base.add_child(camera)
	camera.make_current()
	var shapes := _arg(args, "--shapes")
	if shapes != "":
		for shape in shapes.split(","):
			var plan := BasePlan.clean(null)
			plan["shape"] = shape
			base.show_gear(stash, {}, upgrades, plan)
			await v._settle(12)
			_over(camera, base.global_transform, Vector3.ZERO, maxf(base.room_size.z, base.room_size.x * 9.0 / 16.0) + 3.0, 5.4)
			await v._shot(out_dir.path_join("shape_%s%s.png" % [shape, tag]))
		base.queue_free()
		await v._settle(2)
		return
	var rooms: Array = BasePlan.STYLES.keys() if _arg(args, "--rooms") == "" else Array(_arg(args, "--rooms").split(","))
	for n in 3:
		if _arg(args, "--style") not in ["", str(n)]:
			continue
		var plan := BasePlan.clean(null)
		for room: String in BasePlan.STYLES:
			plan["styles"][room] = BasePlan.STYLES[room].keys()[n]
		base.show_gear(stash, {}, upgrades, plan)
		await v._settle(12)
		for room: String in rooms:
			_over(camera, base.global_transform * base.room_transform(room), Vector3(0, 0, -base.room_depth(room) * 0.5),
					base.room_depth(room) + 0.8, 3.7)
			await v._settle(3)
			await v._shot(out_dir.path_join("plan_%s_%d_%s_%s%s.png" % [room, n, plan["styles"][room], form, tag]))
	base.queue_free()
	await v._settle(2)


## Looks straight down on `at` in `space`, `high` metres from top to bottom
## of the picture, cut away above `cut`.
static func _over(camera: Camera3D, space: Transform3D, at: Vector3, high: float, cut: float) -> void:
	camera.size = high
	camera.near = 0.05
	camera.far = cut + 0.5
	camera.global_transform = space * Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), at + Vector3(0, cut, 0))


static func _arg(args: PackedStringArray, name: String) -> String:
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""
