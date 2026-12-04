extends RefCounted
## The two-floor hubs (`HomeBase.LOFTS`: the atrium and the hangar,
## `HomeBase._build_loft`): design unlocks priced high, two floors of
## sockets, and stairs and a deck you can walk.

const BaseUpgrades := preload("res://core/base/base_upgrades.gd")
const BasePlan := preload("res://core/base/base_plan.gd")

const PRICES := {"atrium": 25000, "hangar": 30000}
## The grand layouts (Caleb's call): far dearer than the four before them.
const GRAND := ["atrium", "hangar", "cliff"]


static func run(t: Node) -> void:
	_rules(t)
	for shape: String in HomeBase.LOFTS:
		await _floors(t, shape)


## Each is bought once at the plan table, for a lot.
static func _rules(t: Node) -> void:
	var dearest := 0
	for shape: String in BasePlan.SHAPES:
		if not shape in GRAND and str(BasePlan.SHAPES[shape]["unlock"]) != "":
			dearest = maxi(dearest, BaseUpgrades.price(str(BasePlan.SHAPES[shape]["unlock"])))
	for shape: String in HomeBase.LOFTS:
		var unlock := BasePlan.unlock_for("shape", shape)
		t.check(unlock == "hub_%s" % shape and BaseUpgrades.is_design(unlock) and BaseUpgrades.price(unlock) == PRICES.get(shape, -1),
				"the %s is a design unlock for %d scrip" % [shape, PRICES.get(shape, -1)])
		t.check(BaseUpgrades.price(unlock) > dearest * 3, "the %s costs far more than the older layouts" % shape)


static func _floors(t: Node, shape: String) -> void:
	var base := HomeBase.new()
	var plan := BasePlan.clean(null)
	plan["shape"] = shape
	base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, BaseUpgrades.full(), plan)
	t.add_child(base)
	await t.frames(10)
	var loft: Dictionary = HomeBase.LOFTS[shape]
	var up: float = loft["up"]
	var deck: float = loft["deck"]
	var upper_ok := true
	for socket: String in BasePlan.SOCKETS:
		var xf := base.socket_transform(socket)
		var high := socket in HomeBase.LOFT_UPPER
		upper_ok = upper_ok and is_equal_approx(xf.origin.y, up if high else 0.0)
		if high:
			# The room is upstairs: under it is no room of its own.
			var inside := xf * Vector3(0, 0.1, -1.0)
			upper_ok = upper_ok and base.room_at(inside) == str(plan[socket]) \
					and base.room_at(inside - Vector3(0, up, 0)) != str(plan[socket])
	t.check(upper_ok, "%s: three sockets stand upstairs on the deck, four on the ground floor" % shape)
	# Up the left stair: from its foot, walk toward the back.
	var walker := base.player
	var foot := Vector3(-(float(loft["stair_x"]) + float(loft["stair_wide"]) * 0.5), 0.1, float(loft["stair_from"]) + 1.0)
	walker.global_position = base.to_global(foot)
	walker.velocity = Vector3.ZERO
	await t.frames(2)
	walker.cmd.yaw = 0.0
	walker.cmd.move = Vector2(0, 1)
	await t.frames(300)
	walker.cmd.move = Vector2.ZERO
	await t.frames(10)
	var top := base.to_local(walker.global_position)
	t.check(top.y > up - 0.3 and top.z < -base.room_size.z * 0.5 + deck + 0.5,
			"%s: you can walk up the stair onto the deck (at %s)" % [shape, top])
	# Along the deck and into the upstairs room on the left.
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
			"%s: you can walk from the deck into an upstairs room" % shape)
	# The rail holds you on the deck: walk at it from the left run.
	walker.global_position = base.to_global(Vector3(-base.room_size.x * 0.5 + 1.5, up + 0.1, base.room_size.z * 0.5 - 5.0))
	walker.velocity = Vector3.ZERO
	await t.frames(2)
	walker.cmd.yaw = -PI / 2.0
	walker.cmd.move = Vector2(0, 1)
	await t.frames(90)
	walker.cmd.move = Vector2.ZERO
	at = base.to_local(walker.global_position)
	t.check(at.y > up - 0.3 and at.x < -base.room_size.x * 0.5 + deck,
			"%s: the deck's rail keeps you from walking off it (at %s)" % [shape, at])
	if shape == "hangar":
		# The gunship is solid: walking at it from the front stops short.
		var ship := HomeBase.HANGAR_SHIP_AT
		walker.global_position = base.to_global(ship + Vector3(0, 0.1, 7.0))
		walker.velocity = Vector3.ZERO
		await t.frames(2)
		walker.cmd.yaw = 0.0
		walker.cmd.move = Vector2(0, 1)
		await t.frames(90)
		walker.cmd.move = Vector2.ZERO
		at = base.to_local(walker.global_position)
		t.check(at.z > ship.z + 3.5, "hangar: the parked gunship is solid (stopped at %s)" % at)
	base.queue_free()
	await t.frames(2)
