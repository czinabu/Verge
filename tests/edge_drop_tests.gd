extends RefCounted
## Quiet drops at the map's edge for a lone player (docs/solo-and-community.md
## 1.3, `Raid.EDGE_DROP`, `WorldDef.edge_drops`): Ashfront's markers, who is
## offered one, where it lands, that a squad still takes the outpost, and the
## watch's portal choice that asks for it. The test runner finds this file by
## itself and calls `run(t)`.

const KIT: Array[String] = ["rifle_scrap", "blade_scrap"]


static func run(t: Node) -> void:
	_watch(t)
	await _landing(t)


static func _watch(t: Node) -> void:
	print("Edge drops: the watch's portal")
	var base := Portal.with_landings(Portal.from_base())
	var edge := "ashfront" + Portal.EDGE_MARK
	t.check(edge in base and base.find(edge) == base.find("ashfront") + 1,
			"from your base the portal lists Ashfront's edge drop right after Ashfront: %s" % [base])
	var plain := 0
	for id in base:
		if id.ends_with(Portal.EDGE_MARK):
			var world := Worlds.get_world(Portal.place_of(id))
			plain += 1 if world == null or not world.edge_drops else 0
	t.check(plain == 0, "only a world that has edge drops lists one")
	t.check(Portal.place_of(edge) == "ashfront" and Portal.landing_of(edge) == Raid.EDGE_DROP
			and Portal.landing_of("ashfront") == Raid.PORTAL_DROP,
			"picking it opens the same portal and asks to land at the edge")
	var icon := Hud.portal_slot(base, base.find(edge))
	t.check(icon.detail == "Portal to Ashfront · edge drop, alone", "the watch says so: %s" % icon.detail)
	t.check(Hud.portal_slot(base, base.find("ashfront")).detail == "Portal to Ashfront",
			"the plain choice still lands at the outpost")
	t.check(Portal.with_landings(Portal.from_world("ashfront")).filter(
			func(id: String) -> bool: return id.begins_with("ashfront")).is_empty(),
			"no edge drop into the world you are already in")


static func _landing(t: Node) -> void:
	print("Edge drops: landing in Ashfront")
	var raid := Raid.new()
	t.add_child(raid)
	raid.apply_to_profile = false
	raid.start_server(Worlds.get_world("ashfront"), 11)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
	var edges := raid._map_nodes("drop_edge")
	t.check(edges.size() >= 4 and raid.offers_edge_drop(), "Ashfront has quiet drops on its rim (%d)" % edges.size())
	var clear := true
	for marker in edges:
		clear = clear and raid.outpost_at(marker.global_position) == null \
				and Vector2(marker.global_position.x, marker.global_position.z).length() > 200.0
	t.check(clear, "every one is out at the rim, and none in a gate outpost")
	var ids := func(owner: String) -> Array:
		return raid.drop_choices(owner).map(func(c: Dictionary) -> String: return c.id)
	t.check(Raid.EDGE_DROP in ids.call("lone"), "a lone player is offered the edge drop when down")

	var lone := raid.add_player(KIT, {}, "Lone", "lone", 0, Raid.EDGE_DROP)
	lone.set_physics_process(false)
	var at_edge := _nearest(edges, lone.global_position)
	t.check(at_edge < 4.0 and raid.outpost_at(lone.global_position) == null and lone.protected_left > 0.0,
			"asking for it lands you at an edge marker, outside the outposts, protected (%.1f m)" % at_edge)
	var inward := Vector3(-lone.global_position.x, 0.0, -lone.global_position.z).normalized()
	var facing := Basis(Vector3.UP, lone.cmd.yaw) * Vector3.FORWARD
	t.check(facing.dot(inward) > 0.9, "facing in toward the war")

	var second := raid.add_player(KIT, {}, "Second", "second", 0, Raid.EDGE_DROP)
	second.set_physics_process(false)
	t.check(second.global_position.distance_to(lone.global_position) > 150.0,
			"the next lone player lands far from the first (%.0f m)" % second.global_position.distance_to(lone.global_position))

	# A squad (a phone party) always takes the outpost, whatever it asks for.
	raid.set_squad("sq-a", "party:crew")
	raid.set_squad("sq-b", "party:crew")
	t.check(Raid.EDGE_DROP not in ids.call("sq-a"), "a player in a squad is not offered the edge drop")
	var a := raid.add_player(KIT, {}, "SqA", "sq-a", 0, Raid.EDGE_DROP)
	var b := raid.add_player(KIT, {}, "SqB", "sq-b", 0, Raid.PORTAL_DROP)
	a.set_physics_process(false)
	b.set_physics_process(false)
	var gate := raid.outpost_at(a.global_position)
	t.check(gate != null and gate == raid.outpost_at(b.global_position),
			"one in a squad who asks for the edge lands at the gate outpost, beside the squad")

	# A clan is not a squad here, as for lone-wolf jobs.
	raid.set_squad("clanner", "clan-7")
	t.check(Raid.EDGE_DROP in ids.call("clanner"), "a clan alone does not count as a squad")

	# A world with no edge drops offers none, and asking lands you as before.
	var frost := Raid.new()
	t.add_child(frost)
	frost.apply_to_profile = false
	frost.start_server(Worlds.get_world("frostline"), 3)
	t.check(not frost.offers_edge_drop() and Raid.EDGE_DROP not in frost.drop_choices("x").map(
			func(c: Dictionary) -> String: return c.id), "a world without edge drops offers none")
	var x := frost.add_player(KIT, {}, "X", "x", 0, Raid.EDGE_DROP)
	t.check(is_instance_valid(x) and not x.is_dead, "and asking for one there still lands you")
	frost.queue_free()
	raid.queue_free()
	await t.frames(2)


static func _nearest(markers: Array[Node3D], at: Vector3) -> float:
	var best := INF
	for marker in markers:
		var flat := marker.global_position - at
		flat.y = 0.0
		best = minf(best, flat.length())
	return best
