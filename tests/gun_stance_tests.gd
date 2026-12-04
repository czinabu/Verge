extends RefCounted
## A right-handed shooter stands with the left foot forward and the right
## back behind any gun, standing still (`Locomotion.gun_stance`), a pistol
## and a rifle alike.


static func run(t: Node) -> void:
	print("Gun stance: left foot forward")
	Look.enabled = true
	for id: String in ["rifle_carbine", "pistol_service"]:
		await _check(t, id)
	Look.enabled = false


static func _check(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "plate_light"])
	await t.frames(5)
	var p := raid.player
	for i in p.weapons.size():
		if p.weapons[i] is Gun and p.weapons[i].item_id == id:
			p._draw_weapon(i)
	await t.frames(150)
	var loco = p.get_node("Skin").locomotion
	var skel: Skeleton3D = loco.skeleton
	var feet := {}
	var catch := func() -> void:
		var inv := p.global_transform.affine_inverse()
		feet["left"] = inv * (skel.global_transform * skel.get_bone_global_pose(loco._lead[2]).origin)
		feet["right"] = inv * (skel.global_transform * skel.get_bone_global_pose(loco._trail[2]).origin)
	skel.skeleton_updated.connect(catch)
	await t.frames(3)
	skel.skeleton_updated.disconnect(catch)
	if feet.has("left"):
		var lead: float = (feet["right"] as Vector3).z - (feet["left"] as Vector3).z
		t.check(lead > 0.1, "%s: the left foot is forward of the right (%.2f m)" % [id, lead])
		t.check((feet["left"] as Vector3).x < (feet["right"] as Vector3).x, "%s: each foot stays on its own side" % id)
	else:
		t.check(false, "%s: the feet were posed" % id)
	raid.queue_free()
	await t.frames(3)
