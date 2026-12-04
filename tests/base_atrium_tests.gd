extends RefCounted
## The atrium hub (`BasePlan.SHAPES["atrium"]`, `HomeBase._build_atrium`):
## a design unlock priced high, two floors of sockets, and stairs and a
## balcony you can walk.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")


static func run(t: Node) -> void:
	_rules(t)
	await _floors(t)


## Bought once at the plan table, for a lot.
static func _rules(t: Node) -> void:
	var unlock := BasePlan.unlock_for("shape", "atrium")
	t.check(unlock == "hub_atrium" and BaseUpgrades.is_design(unlock) and BaseUpgrades.price(unlock) == 25000,
			"the atrium is a design unlock for 25,000 scrip")
	var dearest := 0
	for shape: String in BasePlan.SHAPES:
		if shape != "atrium" and str(BasePlan.SHAPES[shape]["unlock"]) != "":
			dearest = maxi(dearest, BaseUpgrades.price(str(BasePlan.SHAPES[shape]["unlock"])))
	t.check(BaseUpgrades.price(unlock) > dearest * 3, "the atrium costs far more than the older layouts")


static func _floors(t: Node) -> void:
	var base := HomeBase.new()
	var plan := BasePlan.clean(null)
	plan["shape"] = "atrium"
	base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, BaseUpgrades.full(), plan)
	t.add_child(base)
	await t.frames(10)
	var up := HomeBase.ATRIUM_UP
	var upper_ok := true
	for socket: String in BasePlan.SOCKETS:
		var xf := base.socket_transform(socket)
		var high := socket in HomeBase.ATRIUM_UPPER
		upper_ok = upper_ok and is_equal_approx(xf.origin.y, up if high else 0.0)
		if high:
			# The room is upstairs: under it is no room of its own.
			var inside := xf * Vector3(0, 0.1, -1.0)
			upper_ok = upper_ok and base.room_at(inside) == str(plan[socket]) \
					and base.room_at(inside - Vector3(0, up, 0)) != str(plan[socket])
	t.check(upper_ok, "atrium: three sockets stand upstairs on the balcony, four on the ground floor")
	# Up the left stair: from its foot, walk toward the back.
	var walker := base.player
	var foot := Vector3(-(HomeBase.ATRIUM_STAIR_X + HomeBase.ATRIUM_STAIR_WIDE * 0.5), 0.1, HomeBase.ATRIUM_STAIR_FROM + 1.0)
	walker.global_position = base.to_global(foot)
	walker.velocity = Vector3.ZERO
	await t.frames(2)
	walker.cmd.yaw = 0.0
	walker.cmd.move = Vector2(0, 1)
	await t.frames(240)
	walker.cmd.move = Vector2.ZERO
	await t.frames(10)
	var top := base.to_local(walker.global_position)
	t.check(top.y > up - 0.3 and top.z < -base.room_size.z * 0.5 + HomeBase.ATRIUM_BALCONY + 0.5,
			"atrium: you can walk up the stair onto the balcony (at %s)" % top)
	# Along the balcony and into the upstairs room on the left.
	var room_xf := base.socket_transform("W2")
	walker.global_position = base.to_global(room_xf * Vector3(0, 0.1, 2.0))
	walker.velocity = Vector3.ZERO
	await t.frames(2)
	var into := -room_xf.basis.z
	walker.cmd.yaw = atan2(-into.x, -into.z)
	walker.cmd.move = Vector2(0, 1)
	await t.frames(90)
	walker.cmd.move = Vector2.ZERO
	var at := base.to_local(walker.global_position)
	t.check(base.room_at(at) == str(plan["W2"]) and at.y > up - 0.3,
			"atrium: you can walk from the balcony into an upstairs room")
	# The rail holds you on the balcony: walk at it from the left run.
	walker.global_position = base.to_global(Vector3(-base.room_size.x * 0.5 + 1.5, up + 0.1, 8.0))
	walker.velocity = Vector3.ZERO
	await t.frames(2)
	walker.cmd.yaw = -PI / 2.0
	walker.cmd.move = Vector2(0, 1)
	await t.frames(90)
	walker.cmd.move = Vector2.ZERO
	at = base.to_local(walker.global_position)
	t.check(at.y > up - 0.3 and at.x < -base.room_size.x * 0.5 + HomeBase.ATRIUM_BALCONY,
			"atrium: the balcony's rail keeps you from walking off it (at %s)" % at)
	base.queue_free()
	await t.frames(2)
