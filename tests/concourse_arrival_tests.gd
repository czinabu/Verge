extends RefCounted
## The `concourse_arrival` checks: whoever comes into the Concourse comes in
## at its heart (Caleb: "come through the middle of the world"), on a ring
## of arrival points round the spire's foot, and the view drops each
## newcomer in down a beam of light (`PlazaView._tick_arrivals`,
## `Look.arrival_beam`, view only). The test runner finds this file by
## itself.

const PlazaView := preload("res://core/social/plaza_view.gd")


static func run(t: Node) -> void:
	print("Concourse arrival")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start_server(Worlds.social_world(), 5)
	var map := raid.map
	t.check(map.has_meta("arrival"), "the Concourse says where its arrival well is")
	var well: Array = map.get_meta("arrival", [Vector3.ZERO, 0.0])
	var centre: Vector3 = map.to_global(well[0])
	var reach: float = well[1]
	var spawns := raid.get_tree().get_nodes_in_group("spawn_player").filter(func(n: Node) -> bool:
		return map.is_ancestor_of(n))
	var in_well := spawns.all(func(n: Node3D) -> bool:
		var gap := n.global_position - centre
		gap.y = 0.0
		return gap.length() <= reach)
	t.check(spawns.size() >= 8 and in_well, "every arrival point is in the well (%d)" % spawns.size())
	t.check(Vector2(centre.x, centre.z).length() < 1.0, "and the well is the middle of the world")
	var clear := spawns.all(func(n: Node3D) -> bool: return PlazaView.portal_at(raid, n.global_position) == null)
	t.check(clear, "nobody arrives in reach of a portal or a counter")
	var spaced := true
	for i in spawns.size():
		for j in range(i + 1, spawns.size()):
			spaced = spaced and (spawns[i] as Node3D).global_position.distance_to((spawns[j] as Node3D).global_position) > 2.0
	t.check(spaced, "and the points stand apart, so a crowd does not stack")
	# Nothing solid stands on a point: a body put there stays there.
	var guest := raid.add_player([Loadout.BARE], {}, "Guest", "acct-guest", 0)
	await t.frames(20)
	var gap := guest.global_position - centre
	gap.y = 0.0
	t.check(gap.length() <= reach and absf(guest.global_position.y - centre.y) < 1.0,
			"a player joining lands on the well's floor (%.1f m out)" % gap.length())
	raid.queue_free()
	await t.frames(2)

	# The beam: drawn only where Look is on, and it clears itself away.
	var holder := Node3D.new()
	t.add_child(holder)
	if Look.enabled:
		var beam := Look.arrival_beam(holder, Vector3.ZERO, Color.CYAN, 40.0, 0.3)
		t.check(beam != null, "a beam drops in")
		await t.frames(40)
		t.check(not is_instance_valid(beam), "and clears itself away")
	else:
		t.check(Look.arrival_beam(holder, Vector3.ZERO, Color.CYAN) == null and holder.get_child_count() == 0,
				"with nothing drawn, no beam is made")
	holder.queue_free()
	await t.frames(2)
