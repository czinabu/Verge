extends RefCounted
## A crowd's gear is drawn together (`Look.bake_worn`, `Look.share_alike`,
## `docs/systems/performance.md`): a weapon put away is a handful of merged
## meshes, and two bodies in the same kit draw the very same meshes and
## materials for their holstered weapons and their rig, so the renderer
## draws each pair once for the whole crowd.


static func run(t: Node) -> void:
	var was_on := Look.enabled
	Look.enabled = true
	var kit := Worlds.get_world("plaza").starter_loadout()
	var bodies: Array[Actor] = []
	for i in 2:
		var actor := Actor.new()
		t.add_child(actor)
		actor.set_physics_process(false)
		actor.position = Vector3(3.0 * i, 0.0, 0.0)
		Loadout.equip(actor, kit)
		Loadout.arrive_unarmed(actor)
		Look.dress_actor_now(actor)
		bodies.append(actor)
	await t.frames(5)
	var a: Node = bodies[0].get_node("Skin")
	var b: Node = bodies[1].get_node("Skin")
	var gun: Gun = null
	for weapon in bodies[0].weapons:
		if weapon is Gun and not a.is_sidearm(weapon):
			gun = weapon
	t.check(gun != null, "the starter kit carries a long gun")
	if gun != null:
		var worn: Node3D = a._stowed_models.get(gun)
		var built: Node3D = Look.weapon_model(gun)
		var pieces := _shown(built).size()
		var baked := _shown(worn).size() if worn else 0
		t.check(worn != null and baked < pieces and baked <= 3,
				"a slung gun is drawn as a few merged meshes (%d, built of %d)" % [baked, pieces])
		var box: AABB = Look.model_bounds(built)
		var worn_box: AABB = Look.model_bounds(worn) if worn else AABB()
		worn_box.position += built.position - (worn.position if worn else Vector3.ZERO)
		t.check(worn != null and worn_box.position.distance_to(box.position) < 0.01 and worn_box.size.distance_to(box.size) < 0.01,
				"baked, the slung gun keeps its shape (%s against %s)" % [worn_box, box])
		built.free()
	# The same kit on two bodies: the same meshes and materials.
	for k in bodies[0].weapons.size():
		var weapon: Weapon = bodies[0].weapons[k]
		var other: Weapon = bodies[1].weapons[k]
		var mine: Node3D = a._stowed_models.get(weapon)
		var theirs: Node3D = b._stowed_models.get(other)
		if mine == null or theirs == null:
			continue
		t.check(_same_draws(mine, theirs), "two bodies draw their worn %s with the same meshes and materials" % weapon.item_id)
	t.check(not a._rig_holders.is_empty() and a._rig_holders.size() == b._rig_holders.size(), "both wear the kit's rig")
	for k in mini(a._rig_holders.size(), b._rig_holders.size()):
		t.check(_same_draws(a._rig_holders[k], b._rig_holders[k]),
				"two bodies draw their %s with the same meshes and materials" % (a._rig_holders[k] as Node).name)
	# A change set on one body's node stays on that body.
	var pieces_a := _shown(a._rig_holders[0]) if not a._rig_holders.is_empty() else []
	var pieces_b := _shown(b._rig_holders[0]) if not b._rig_holders.is_empty() else []
	if not pieces_a.is_empty() and pieces_a.size() == pieces_b.size():
		var mark := StandardMaterial3D.new()
		(pieces_a[0] as MeshInstance3D).set_surface_override_material(0, mark)
		t.check((pieces_b[0] as MeshInstance3D).get_active_material(0) != mark, "a material set on one wearer's rig stays on that wearer")
	for actor in bodies:
		actor.queue_free()
	await t.frames(2)
	Look.enabled = was_on


static func _shown(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		var up: Node = piece
		var shown := true
		while up != null and up != root:
			if up is Node3D and not (up as Node3D).visible:
				shown = false
				break
			up = up.get_parent()
		if shown and piece.mesh != null:
			out.append(piece)
	return out


## True when both draw the same mesh and material pairs.
static func _same_draws(one: Node, two: Node) -> bool:
	var first := _draws(one)
	var second := _draws(two)
	first.sort()
	second.sort()
	return not first.is_empty() and first == second


static func _draws(root: Node) -> Array[String]:
	var out: Array[String] = []
	for piece in _shown(root):
		if piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		for i in piece.mesh.get_surface_count():
			out.append("%d/%d" % [piece.mesh.get_instance_id(), piece.get_active_material(i).get_instance_id() if piece.get_active_material(i) else 0])
	return out
