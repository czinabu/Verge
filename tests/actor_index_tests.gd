extends RefCounted
## The actor grid (`ActorIndex`): a search near a point finds everyone a
## scan of the whole "actors" group would, in the group's order, and sees
## bodies that arrive, leave or move. `-- --groups actor_index` runs just
## these.


static func run(t: Node) -> void:
	print("Actor index: near searches match a full scan")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	await t.frames(3)
	var marker: Node3D = raid._map_nodes("spawn_bot")[0]
	var bots: Array[Actor] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 24:
		var bot := raid._add_bot(marker)
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
		bot.global_position = Vector3(rng.randf_range(-150.0, 150.0), 2.0, rng.randf_range(-150.0, 150.0))
		bots.append(bot)
	await t.frames(2)
	var all := t.get_tree().get_nodes_in_group("actors")
	var exact := true
	var ordered := true
	var smaller := false
	for i in 40:
		var at := Vector3(rng.randf_range(-160.0, 160.0), 2.0, rng.randf_range(-160.0, 160.0))
		var radius := rng.randf_range(5.0, 70.0)
		var found := ActorIndex.near(t.get_tree(), at, radius)
		smaller = smaller or found.size() < all.size()
		for node: Node in all:
			if (node as Node3D).global_position.distance_to(at) <= radius and not (node in found):
				exact = false
		var last := -1
		for node: Node in found:
			var index := all.find(node)
			ordered = ordered and index > last
			last = index
	t.check(exact, "every actor within a search's radius is found")
	t.check(ordered, "in the group's own order, so ties fall as a full scan's")
	t.check(smaller, "and a search looks at fewer than the whole group")

	print("Actor index: bodies that move, arrive and leave")
	var mover := bots[0]
	var far_spot := Vector3(400.0, 2.0, 400.0)
	t.check(not (mover in ActorIndex.near(t.get_tree(), far_spot, 10.0)), "nobody stands at a far spot")
	mover.global_position = far_spot
	await t.frames(1)
	t.check(mover in ActorIndex.near(t.get_tree(), far_spot, 10.0), "a body moved there is found there the next tick")
	var newcomer := raid._add_bot(marker)
	newcomer.get_node("Brain").set_physics_process(false)
	newcomer.set_physics_process(false)
	newcomer.global_position = far_spot + Vector3(3.0, 0.0, 0.0)
	t.check(newcomer in ActorIndex.near(t.get_tree(), newcomer.global_position, 5.0),
			"a body added in the same tick is found at once")
	raid.remove_child(mover)
	t.check(not (mover in ActorIndex.near(t.get_tree(), far_spot, 10.0)), "and one taken out of the tree is gone at once")
	mover.free()
	ActorIndex.enabled = false
	t.check(ActorIndex.near(t.get_tree(), far_spot, 1.0).size() == t.get_tree().get_nodes_in_group("actors").size(),
			"switched off, a search hands back the whole group")
	ActorIndex.enabled = true
	raid.queue_free()
	await t.frames(2)
