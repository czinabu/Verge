extends RefCounted
## The cliffside hub (`BasePlan.SHAPES["cliff"]`, `HomeBase._build_cliff_front`
## and `_build_cliff_view`): a design unlock priced highest, a glazed front
## you can walk up to but not through, and rooms along its back and ends.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")


static func run(t: Node) -> void:
	var unlock := BasePlan.unlock_for("shape", "cliff")
	t.check(unlock == "hub_cliff" and BaseUpgrades.is_design(unlock) and BaseUpgrades.price(unlock) == 40000,
			"the cliffside is a design unlock for 40,000 scrip, the dearest layout")
	for shape: String in BasePlan.SHAPES:
		if shape != "cliff":
			t.check(BaseUpgrades.price(str(BasePlan.SHAPES[shape]["unlock"])) < 40000 or str(BasePlan.SHAPES[shape]["unlock"]) == "",
					"the cliffside costs more than the %s" % shape)
	var base := HomeBase.new()
	var plan := BasePlan.clean(null)
	plan["shape"] = "cliff"
	base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, BaseUpgrades.full(), plan)
	t.add_child(base)
	await t.frames(10)
	var front := base.room_size.z * 0.5
	# Four rooms open off the back wall, one off each end, the seventh off
	# the corridor.
	var back := 0
	for socket: String in BasePlan.SOCKETS:
		var xf := base.socket_transform(socket)
		if absf(xf.origin.z + front + 0.5) < 0.01:
			back += 1
	t.check(back == 4 and HomeBase.corridor_socket("cliff") and base.in_corridor(base.socket_transform("F1") * Vector3(0, 0.1, 1.2)),
			"cliffside: four rooms along the back, one off each end and the seventh off the corridor")
	# The glass holds: walk at it from inside, left of the door.
	var walker := base.player
	for at_x: float in [-15.0, 17.0]:
		walker.global_position = base.to_global(Vector3(at_x, 0.1, front - 3.0))
		walker.velocity = Vector3.ZERO
		await t.frames(2)
		walker.cmd.yaw = PI
		walker.cmd.move = Vector2(0, 1)
		await t.frames(90)
		walker.cmd.move = Vector2.ZERO
		var at := base.to_local(walker.global_position)
		t.check(at.z < front and at.z > front - 1.0 and base.in_hub(at),
				"cliffside: you walk up to the glass at x %.0f and it stops you (at %s)" % [at_x, at])
	# Walk into the far-left back room and the end room.
	for socket: String in ["W2", "W1"]:
		var xf := base.socket_transform(socket)
		walker.global_position = base.to_global(xf * Vector3(0, 0.1, 2.5))
		walker.velocity = Vector3.ZERO
		await t.frames(2)
		var into := -xf.basis.z
		walker.cmd.yaw = atan2(-into.x, -into.z)
		walker.cmd.move = Vector2(0, 1)
		await t.frames(90)
		walker.cmd.move = Vector2.ZERO
		t.check(base.room_at(base.to_local(walker.global_position)) == str(plan[socket]),
				"cliffside: you can walk into the room at %s" % socket)
	base.queue_free()
	await t.frames(2)
