extends RefCounted
## The Storm Cannon as a rotary gun (Caleb's minigun pass): its model has a
## barrel cluster that spins on its own, a spade grip at the back for the
## gun hand, a carry handle on top for the off hand and a muzzle at the
## front of the barrels; on the body its barrels wind up with the gun's
## spin before it fires and run down after, coasting, the same body in both
## views; braced behind it the left foot stands forward.


static func run(t: Node) -> void:
	print("Storm Cannon: rotary barrels")
	Look.enabled = true
	_check_model(t)
	await _check_spin(t)
	Look.enabled = false


static func _check_model(t: Node) -> void:
	var gun := Gun.new()
	gun.item_id = "power_storm_cannon"
	gun.tracer_color = Color(1.0, 0.3, 0.85)
	var model := Look.weapon_model(gun)
	t.check(model != null, "the Storm Cannon has a model")
	if model == null:
		gun.free()
		return
	var barrels := model.get_node_or_null("Barrels") as Node3D
	var grip := model.get_node_or_null("Grip") as Node3D
	var fore := model.get_node_or_null("ForeGrip") as Node3D
	var muzzle := model.get_node_or_null("Muzzle") as Node3D
	t.check(barrels != null and barrels.get_child_count() > 0, "its barrels are a node of their own, to spin")
	if barrels != null:
		var box := AABB()
		var first := true
		for mesh in barrels.find_children("*", "MeshInstance3D", true, false):
			var part: AABB = (mesh as MeshInstance3D).transform * (mesh as MeshInstance3D).get_aabb()
			box = part if first else box.merge(part)
			first = false
		var centre := box.get_center()
		t.check(Vector2(centre.x, centre.y).length() < 0.01,
				"the cluster turns about its own middle (%.3f m off)" % Vector2(centre.x, centre.y).length())
		t.check(box.size.z > 0.5, "the barrels run long (%.2f m)" % box.size.z)
	t.check(grip != null and fore != null and muzzle != null, "it has a grip, a fore grip and a muzzle")
	if grip != null and fore != null and muzzle != null:
		t.check(grip.position.z > 0.25, "the gun hand holds a grip at the back (%.2f m)" % grip.position.z)
		t.check(fore.position.y > grip.position.y + 0.05 and fore.position.z < grip.position.z,
				"the off hand holds a handle on top, ahead of the grip")
		t.check((fore.get_meta("palm", Vector3.UP) as Vector3).y < 0.0, "held from above, palm down")
		t.check(muzzle.position.z < -0.7, "shots leave the front of the barrels (%.2f m)" % muzzle.position.z)
	model.free()
	gun.free()


static func _check_spin(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine", "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	await t.frames(5)
	var p := raid.player
	Loadout.set_power(p, "power_storm_cannon")
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun and p.weapons[i].item_id == "power_storm_cannon":
			gun = p.weapons[i]
			p._draw_weapon(i)
	# Drawn from the watch, it materializes in the hand first.
	await t.frames(150)
	var barrels := gun.visual.get_node_or_null("Model/Barrels") as Node3D if gun != null else null
	t.check(barrels != null, "the drawn Storm Cannon has its barrels")
	if barrels == null:
		raid.queue_free()
		await t.frames(3)
		return
	var turned := func(seconds: float, aim: bool) -> float:
		var total := 0.0
		var waited := 0.0
		var last := barrels.rotation.z
		while waited < seconds:
			p.cmd.secondary = aim
			p.cmd.primary = false
			await t.get_tree().process_frame
			waited += t.get_process_delta_time()
			total += absf(wrapf(barrels.rotation.z - last, -PI, PI))
			last = barrels.rotation.z
		return total
	var resting: float = await turned.call(0.3, false)
	t.check(resting < 0.001 and gun.spin_fraction() == 0.0, "at rest the barrels are still (%.3f rad)" % resting)
	var early: float = await turned.call(0.3, true)
	var later: float = await turned.call(0.9, true)
	t.check(early > 0.05, "spinning up, the barrels start to turn (%.2f rad)" % early)
	t.check(gun.spin_fraction() >= 1.0, "the gun is spun up (%.2f)" % gun.spin_fraction())
	t.check(later / 0.9 > early / 0.3 * 1.5, "they wind up rather than start at full speed (%.1f, then %.1f rad/s)" % [early / 0.3, later / 0.9])
	await turned.call(0.6, false)
	t.check(gun.spin_fraction() == 0.0, "let go, the gun's spin is gone")
	var coasting: float = await turned.call(0.2, false)
	t.check(coasting > 0.0, "the barrels still coast a moment after (%.2f rad)" % coasting)
	var stopped: float = await turned.call(1.5, false)
	var settled: float = await turned.call(0.3, false)
	t.check(stopped > 0.0 and settled < 0.001, "then come to rest (%.3f rad)" % settled)
	# Braced, the left foot stands forward and the right back.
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
		t.check(lead > 0.15, "braced, the left foot is forward of the right (%.2f m)" % lead)
		t.check((feet["left"] as Vector3).x < (feet["right"] as Vector3).x, "and each foot stays on its own side")
	else:
		t.check(false, "the feet were posed")
	p.cmd.secondary = false
	raid.queue_free()
	await t.frames(3)
