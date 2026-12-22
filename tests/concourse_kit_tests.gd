extends RefCounted
## The `concourse_kit` checks: the Concourse's lamps, trees, benches, plants
## and fountain (`worlds/plaza/plaza_kit.gd`) stay cheap (one mesh, one
## material, a light version for the distance) and out of people's way
## (leaves over head height, planters and trunks solid). The test runner
## finds this file by itself.

const KIT := preload("res://worlds/plaza/plaza_kit.gd")

## The most triangles a piece may have. Copies share the mesh, not the
## triangles: every tree in view pays for its own.
const TRIANGLES := {"lamp": 2500, "tree_a": 7000, "tree_b": 7000, "tree_a_far": 1500, "tree_b_far": 1500,
		"bench": 400, "bed": 2000, "fountain": 6000, "trough": 100, "vines": 700, "plants": 1400, "plants_far": 300}


static func run(t: Node) -> void:
	print("Concourse kit")
	var heavy: PackedStringArray = []
	for kind: String in TRIANGLES:
		var mesh := KIT.piece(kind)
		var count := mesh.get_faces().size() / 3
		if mesh.get_surface_count() != 1 or count > int(TRIANGLES[kind]) or count == 0:
			heavy.append("%s: %d triangles, %d surfaces" % [kind, count, mesh.get_surface_count()])
		if KIT.piece(kind) != mesh:
			heavy.append("%s is built again for every copy" % kind)
	t.check(heavy.is_empty(), "every piece is one shared mesh within its triangles %s" % [heavy])

	# Leaves are the vertices that sway (UV.x).
	var lowest := INF
	for kind: String in ["tree_a", "tree_b", "tree_a_far", "tree_b_far"]:
		var arrays := KIT.piece(kind).surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in verts.size():
			if uvs[i].x > 0.0:
				lowest = minf(lowest, verts[i].y)
	t.check(lowest > 2.2, "a tree's leaves keep over head height (lowest %.2f m)" % lowest)
	t.check(KIT.piece("vines").get_aabb().position.y > -3.5, "the skybridges' vines hang well over the deck")

	var was_on: bool = Look.enabled
	Look.enabled = true
	var map: Node3D = Worlds.social_world().create_map()
	t.add_child(map)
	await t.frames(3)
	var near := 0
	var gaps := 0
	var odd := 0
	for node: MeshInstance3D in map.find_children("*", "MeshInstance3D", true, false):
		if node.material_override != KIT.material():
			continue
		if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			odd += 1
		if node.mesh == KIT.piece("tree_a") or node.mesh == KIT.piece("tree_b"):
			near += 1
			gaps += int(not is_equal_approx(node.visibility_range_end, KIT.NEAR))
		elif node.mesh == KIT.piece("tree_a_far") or node.mesh == KIT.piece("tree_b_far"):
			near -= 1
			gaps += int(not is_equal_approx(node.visibility_range_begin, KIT.NEAR))
	t.check(near == 0 and gaps == 0, "every tree has its light version, taking over where the near one stops")
	t.check(odd == 0, "none of the kit casts a sun shadow")
	# A tree by the fountain: its planter and trunk stop you, its corners do not.
	var tree: Vector3 = map.FOUNTAIN + map._at(16.0, 45.0)
	var space := map.get_world_3d().direct_space_state
	t.check(_solid(space, tree + Vector3(0.7, 0.3, 0)) and _solid(space, tree + Vector3(0, 1.6, 0))
			and not _solid(space, tree + Vector3(0.72, 0.3, 0.72)), "a tree's round planter and its trunk are solid as drawn")
	map.queue_free()
	Look.enabled = was_on
	await t.frames(2)


static func _solid(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	var q := PhysicsPointQueryParameters3D.new()
	q.position = at
	q.collision_mask = Actor.LAYER_WORLD
	return not space.intersect_point(q, 1).is_empty()
