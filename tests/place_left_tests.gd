extends RefCounted
## Leaving a place without a hitch: its crowd goes ahead of it a few at a
## time (`PlazaLocals.make_way`), or comes back if the trip came to nothing,
## and what is left of the place is freed a piece at a time under the lane
## (`Main._take_down`). `-- --groups place_left` runs just these.

const PlazaLocals := preload("res://core/social/plaza_locals.gd")


static func run(t: Node) -> void:
	print("Leaving a place")
	await _check_crowd(t)
	await _check_taken_down(t)


static func _check_crowd(t: Node) -> void:
	var plaza := Raid.new()
	t.add_child(plaza)
	plaza.start_server(Worlds.social_world(), 5)
	var crowd := PlazaLocals.new()
	crowd.clock_override = 1000.0
	crowd.setup(plaza)
	plaza.add_child(crowd)
	var full := crowd.locals.size()
	var talkers := crowd.talkers.size()
	t.check(crowd.is_in_group("crowd") and talkers > 0 and full > talkers, "a safe zone has its crowd (%d, %d of them to talk to)" % [full, talkers])
	t.check(crowd.make_way(0.0) and crowd.locals.size() == full, "with no time to go they are still there")
	var calls := 0
	while crowd.make_way(0.05) and calls < 1000:
		calls += 1
	t.check(calls > 1 and crowd.locals.size() == talkers, "given a little time a frame they go a few at a time (%d calls)" % calls)
	t.check(crowd.locals.all(func(e: Dictionary) -> bool: return e.talker != "" and (e.actor as Node).is_inside_tree()),
			"all but the people you talk to")
	await t.frames(3)
	crowd.come_back()
	t.check(crowd.locals.size() == full and crowd.locals.all(func(e: Dictionary) -> bool: return (e.actor as Node).is_inside_tree()),
			"and are all back if you never left")
	await t.frames(3)
	crowd.make_way(10000.0)
	var some: Array = crowd.gone()
	t.check(some.size() == full - talkers and crowd.gone().is_empty(), "whoever takes the place down is handed their bodies, once")
	for body: Node in some:
		body.free()
	# Gone with the place when nobody asks for them.
	var second := PlazaLocals.new()
	second.setup(plaza)
	plaza.add_child(second)
	second.make_way(10000.0)
	var away: Array = second._away.map(func(e: Dictionary) -> Actor: return e.actor)
	second.free()
	t.check(away.size() == full - talkers and not away.any(func(body: Variant) -> bool: return is_instance_valid(body)),
			"and none is left over when a crowd is simply freed")
	plaza.queue_free()
	await t.frames(2)


## A place of 3 halls of 40 rooms of 5 things each.
static func _check_taken_down(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.warm_server = false
	t.add_child(main)
	await t.frames(10)
	var place := Node.new()
	var parts: Array[Node] = []
	for h in 3:
		var hall := Node.new()
		place.add_child(hall)
		parts.append(hall)
		for r in 40:
			var room := Node.new()
			hall.add_child(room)
			parts.append(room)
			for i in 5:
				var thing := Node.new()
				room.add_child(thing)
				parts.append(thing)
	# Drawn in a kind of material nothing else has.
	var drawn := MeshInstance3D.new()
	var paint := StandardMaterial3D.new()
	paint.grow = true
	paint.clearcoat_enabled = true
	drawn.material_override = paint
	parts[1].add_child(drawn)
	parts.append(drawn)
	var kind: int = Look.MaterialKinds.of(paint).hash()
	paint = null
	Look.MaterialKinds._kept.erase(kind)
	main.add_child(place)
	# As little a frame as there is: a step each.
	var slices := [Look.dress_slice_ms, Look.dress_least_ms]
	Look.dress_slice_ms = 0.0
	Look.dress_least_ms = 0.0
	main.clear_ms = 0.01
	Look.spread_dressing = true
	# From the next frame on: this one's slice was set as it began.
	await t.get_tree().process_frame
	main._take_down(place, 3)
	t.check(is_instance_valid(place) and place.is_inside_tree(), "a place being left stands until what is running now is done")
	await t.get_tree().process_frame
	var left := parts.filter(func(part: Variant) -> bool: return is_instance_valid(part)).size()
	t.check(not is_instance_valid(place) and left > 100, "then it is gone whole, its pieces still to be freed (%d of %d)" % [left, parts.size()])
	t.check(not parts.any(func(part: Variant) -> bool: return is_instance_valid(part) and (part as Node).is_inside_tree()), "none of them in the world")
	var give_up := Time.get_ticks_msec() + 20000
	while main._clearing and Time.get_ticks_msec() < give_up:
		await t.get_tree().process_frame
	t.check(not main._clearing and not parts.any(func(part: Variant) -> bool: return is_instance_valid(part)), "and freed over the frames that follow")
	t.check(Look.MaterialKinds._kept.has(kind), "the shader it was drawn with is kept for the next that wants it")
	Look.MaterialKinds._kept.erase(kind)
	# Another one, left as the game closes.
	var other := Node.new()
	var room := Node.new()
	other.add_child(room)
	main.add_child(other)
	main._come_apart(other.get_instance_id(), 3)
	Look.spread_dressing = false
	Look.dress_slice_ms = slices[0]
	Look.dress_least_ms = slices[1]
	main.queue_free()
	await t.frames(3)
	t.check(not is_instance_valid(room), "nothing outlives the game's own closing")
	Look.enabled = was
