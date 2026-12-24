extends RefCounted
## Checks for the air rising over a world's hot spots (DESIGN.md "Rising
## air", `RisingAir`): the column's shape, that it carries a flier and earns
## back what swoops cost, that it leaves people on foot alone, and that each
## world's columns stand clear of what people walk on.
## Run from the main test runner. Nothing here starts a server.

const RigTests := preload("res://tests/rig_balance_tests.gd")
const WingTests := preload("res://tests/wings_technique_tests.gd")
## How far ordinary swoops are flown (m), and how far apart the columns are.
const FAR := 2400.0
const APART := 200.0


static func run(t: Node) -> void:
	print("Rising air")
	_test_shape(t)
	await _test_earns_back(t)
	for id: String in ["ashfront", "frostline", "dunes"]:
		await _test_world(t, id)


static func _column(t: Node, at: Vector3, lean := Vector2.ZERO, bend := Vector2.ZERO) -> RisingAir:
	var marker := Marker3D.new()
	t.add_child(marker)
	marker.global_position = at
	RisingAir.mark(marker, 10.0, 6.0, 40.0, lean, bend)
	var air := RisingAir.of([marker] as Array[Node3D])
	marker.free()
	return air


static func _test_shape(t: Node) -> void:
	var at := Vector3(50, 4, -20)
	var air := _column(t, at)
	t.check(is_equal_approx(air.at(at + Vector3(0, 15, 0)), 6.0) and is_equal_approx(air.at(at + Vector3(5, 15, 0)), 6.0),
			"a column rises at full strength in its middle")
	t.check(air.at(at + Vector3(8, 15, 0)) < 6.0 and air.at(at + Vector3(10.1, 15, 0)) == 0.0
			and air.at(at + Vector3(0, 35, 0)) < 4.0 and air.at(at + Vector3(0, 40.1, 0)) == 0.0,
			"and eases to nothing at its edge and its top")
	t.check(air.at(at + Vector3(0, 4.9, 0)) == 0.0 and air.at(at) == 0.0, "nothing rises at a jump's height")
	var leaning := _column(t, at, Vector2(0.4, 0.0), Vector2(0.016, 0.0))
	t.check(leaning.at(at + Vector3(14.4, 20, 0)) > 5.9 and leaning.at(at + Vector3(0, 20, 0)) == 0.0,
			"a leaning column follows its smoke downwind")
	t.check(RisingAir.new().at(at) == 0.0, "a map with none has none")


## Ordinary swoops come down in the end (`wings_technique_tests`); the same
## swoops past a column every `APART` metres stay up far longer: the air
## earns back the height they cost (Caleb's call).
static func _test_earns_back(t: Node) -> void:
	var still := await _swoops(t, false)
	var fed := await _swoops(t, true)
	t.check(still.far < FAR * 0.6 and fed.far > still.far * 1.5,
			"swoops alone land after %.0f m, over rising air after %.0f m" % [still.far, fed.far])
	t.check(fed.heat < 0.5, "on no glide stamina")


static func _swoops(t: Node, columns: bool) -> Dictionary:
	# A raid that runs nothing: only somewhere for the flier's tick to ask.
	var sky := Raid.new()
	t.add_child(sky)
	sky.set_physics_process(false)
	sky.set_process(false)
	sky.world = Worlds.get_world("range")
	var arena := RigTests._arena(sky, Vector3(2600, 0, 25000), Vector3(80, 1, FAR + 200.0))
	if columns:
		var markers: Array[Node3D] = []
		for i in int(FAR / APART):
			var marker := Marker3D.new()
			arena.add_child(marker)
			marker.position = Vector3(0, 0, -APART * (i + 0.5))
			RisingAir.mark(marker, 14.0, 6.5, 50.0)
			markers.append(marker)
		sky.rising = RisingAir.of(markers)
	var out := await WingTests._fly(t, arena, "rough", "wings_glide", FAR)
	sky.queue_free()
	await t.frames(2)
	return out


## A world's own columns: the raid finds them, a flier in one is carried up
## and told so, a jump on foot under one is an ordinary jump, and nothing
## people stand on reaches into one.
static func _test_world(t: Node, id: String) -> void:
	var world := Worlds.get_world(id)
	var raid := world.new_raid()
	t.add_child(raid)
	raid.start(world, 7)
	await t.frames(3)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
	var air := raid.rising
	t.check(air.count() >= 6, "%s: air rises in %d places" % [id, air.count()])
	var space := raid.map.get_world_3d().direct_space_state
	var clear := true
	var low := true
	for i in air.count():
		var foot := air.middle(i, 0.0)
		var ground: float = raid.map.call("ground_height", foot.x, foot.z)
		low = low and foot.y > ground - 1.0 and foot.y < ground + 16.0
		for up: float in [6.0, 12.0, 20.0, 30.0]:
			for k in 9:
				var spot := air.middle(i, up)
				if k > 0:
					var out := Vector2.from_angle(TAU * k / 8.0) * air.radius(i) * 0.8
					spot += Vector3(out.x, 0.0, out.y)
				var ray := PhysicsRayQueryParameters3D.create(spot, Vector3(spot.x, foot.y - 30.0, spot.z), Actor.LAYER_WORLD)
				var hit := space.intersect_ray(ray)
				# Standing there, a jump must not reach air that would carry it.
				if hit.is_empty() or air.at((hit["position"] as Vector3) + Vector3(0, 1.5, 0)) > 1.0:
					clear = false
					print("    column %d, %.0f m up: floor at %s, foot %s" % [i, up, hit.get("position"), foot])
	t.check(low, "%s: each stands on the ground, or on the wreck that burns there" % id)
	t.check(clear, "%s: and clear of every floor people stand on" % id)
	var me := raid.player
	me.protected_left = 999.0
	# On foot: a jump beside the vent goes no higher than anywhere.
	me.flight.enabled = false
	me.global_position = air.middle(0, 0.3) + Vector3(3.0, 0.3, 0.0)
	me.velocity = Vector3.ZERO
	await t.frames(40)
	var from := me.global_position.y
	var high := from
	me.cmd.jump_pressed = true
	me.cmd.jump = true
	for i in 50:
		await t.frames(1)
		me.cmd.jump_pressed = false
		high = maxf(high, me.global_position.y)
	me.cmd.jump = false
	t.check(high - from < 2.0, "%s: a jump under it is an ordinary jump (%.1f m)" % [id, high - from])
	# In the air over it, with no rig: the air takes hold, and the watch says why.
	me.global_position = air.middle(0, 20.0)
	me.velocity = Vector3.ZERO
	await t.frames(2)
	t.check(me.flight.in_updraft and raid.zone_label(me).ends_with("updraft"),
			"%s: in the air over it you ride it, and the watch says so (%s)" % [id, raid.zone_label(me)])
	raid.queue_free()
	await t.frames(3)
