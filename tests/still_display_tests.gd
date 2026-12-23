extends RefCounted
## Goods on show that never move (a shop's guns on their racks, a showroom's
## machines) are baked: every mesh under them, however deep, one mesh per
## material, no shadow unless asked, drawn only so far (`Look.bake_still`,
## the display meta "still"). The Concourse's Market Row was about a
## thousand separate meshes, nearly all casting shadows, before.
## `-- --groups still_display`.


static func run(t: Node) -> void:
	print("Still displays: goods on show are baked to a few draws")
	var was_on := Look.enabled
	Look.enabled = true
	await _bakes_a_tree(t)
	await _bakes_a_gun_on_show(t)
	Look.enabled = was_on
	await t.frames(2)


static func _box(parent: Node3D, mat: Material, at: Vector3, size := Vector3.ONE * 0.2) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = mat
	piece.position = at
	parent.add_child(piece)
	return piece


static func _bakes_a_tree(t: Node) -> void:
	var root := Node3D.new()
	t.add_child(root)
	var steel := StandardMaterial3D.new()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color.RED
	# A copy set the same as `paint` bakes with it.
	var paint_copy := paint.duplicate() as StandardMaterial3D
	_box(root, steel, Vector3(0, 0, 0))
	var body := _box(root, steel, Vector3(1, 0, 0))
	var holder := Node3D.new()
	holder.position = Vector3(0, 2, 0)
	holder.rotation = Vector3(0, 0.7, 0)
	body.add_child(holder)
	_box(holder, paint, Vector3(0, 0, 1))
	_box(holder, paint_copy, Vector3(0, 0, -1))
	var hidden := _box(root, steel, Vector3(0, 5, 0))
	hidden.visible = false
	var lamp := OmniLight3D.new()
	root.add_child(lamp)
	var bounds := _bounds(root)
	Look.bake_still(root, 30.0)
	var drawn: Array = root.find_children("*", "MeshInstance3D", true, false).filter(
			func(m: MeshInstance3D) -> bool: return m.mesh != null and m.is_visible_in_tree())
	t.check(drawn.size() == 2, "bake: four pieces in two materials draw as two meshes (%d)" % drawn.size())
	t.check(drawn.all(func(m: MeshInstance3D) -> bool: return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
			"bake: they cast no shadow")
	t.check(drawn.all(func(m: MeshInstance3D) -> bool: return is_equal_approx(m.visibility_range_end, 30.0)),
			"bake: and are drawn only out to the reach asked")
	t.check(_bounds(root).is_equal_approx(bounds), "bake: the baked meshes fill the same space the pieces did")
	t.check(is_instance_valid(body) and body.mesh == null and is_instance_valid(holder),
			"bake: a piece holding others stays as their holder, drawing nothing")
	t.check(is_instance_valid(hidden) and hidden.mesh != null, "bake: a hidden piece is left as it is")
	t.check(is_instance_valid(lamp), "bake: lights are left alone")
	root.queue_free()
	# With shadows asked for (a machine on show), the baked meshes cast them.
	var machine := Node3D.new()
	t.add_child(machine)
	_box(machine, steel, Vector3.ZERO, Vector3(2, 1, 1))
	_box(machine, steel, Vector3(0, 1, 0), Vector3(1, 1, 1))
	Look.bake_still(machine, 0.0, true)
	var baked: Array = machine.find_children("*", "MeshInstance3D", true, false)
	t.check(baked.size() == 1 and (baked[0] as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			and (baked[0] as MeshInstance3D).visibility_range_end == 0.0,
			"bake: a machine on show is one mesh that casts its shadow, drawn as far as the map")
	machine.queue_free()
	await t.frames(1)


## Every drawn mesh's box under `root`, in its space.
static func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var box := root.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out


## A gun on a shop's rack the way the Concourse's map puts it out
## (`map.gd _display`): dressed with its real model, then baked.
static func _bakes_a_gun_on_show(t: Node) -> void:
	var loose := _on_show(t, "rifle_carbine", false)
	var still := _on_show(t, "rifle_carbine", true)
	await t.frames(6)
	var loose_count := _drawn(loose)
	var still_count := _drawn(still)
	# Our own guns come with their still parts joined ("Body"), the moving
	# ones apart.
	t.check(loose.find_child("Body", true, false) is MeshInstance3D and loose_count >= 4,
			"gun on show: dressed with its real model (%d meshes)" % loose_count)
	t.check(still_count > 0 and still_count <= 2 and still_count < loose_count,
			"gun on show: baked it is a few meshes (%d against %d)" % [still_count, loose_count])
	t.check(still.find_children("*", "MeshInstance3D", true, false).all(
			func(m: MeshInstance3D) -> bool: return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
			"gun on show: and casts no shadow")
	loose.queue_free()
	still.queue_free()
	await t.frames(1)


static func _on_show(t: Node, id: String, still: bool) -> Node3D:
	var display := Node3D.new()
	display.set_meta("display_item", id)
	if still:
		display.set_meta("still", 45.0)
	var model := Node3D.new()
	model.name = "Model"
	model.add_child(Node3D.new())
	display.add_child(model)
	t.add_child(display)
	return display


static func _drawn(display: Node3D) -> int:
	return display.find_children("*", "MeshInstance3D", true, false).filter(
			func(m: MeshInstance3D) -> bool: return m.mesh != null and m.is_visible_in_tree()).size()
