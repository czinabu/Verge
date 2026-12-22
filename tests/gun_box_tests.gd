extends RefCounted
## A gun's bounds (`ActionPose.model_box`) are kept once measured, and the
## carry holds the gun off the head by them. They must be the same whichever
## frame they are first asked for: measured on a gun half way out of its
## holster they came out askew, and the gun at rest jumped 9 cm for good.

const GUNS := ["rifle_carbine", "pistol_service"]


static func run(t: Node) -> void:
	print("A gun's bounds are the same all through its draw")
	Look.enabled = true
	for id: String in GUNS:
		await _check_gun(t, id)
	Look.enabled = false


static func _check_gun(t: Node, id: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "blade_scrap", "plate_light"])
	await t.frames(5)
	var p := raid.player
	p.weapons_locked = false
	var gun: Gun = null
	for weapon in p.weapons:
		if weapon.item_id == id:
			gun = weapon as Gun
	t.check(gun != null and gun.visual.has_node("Model"), "%s: carried, with its drawn model" % id)
	if gun != null and gun.visual.has_node("Model"):
		var model := gun.visual.get_node("Model") as Node3D
		p._draw_weapon(p.weapons.find(gun))
		var boxes: Array[AABB] = []
		var turned := 0.0
		for i in 60:
			await t.frames(1)
			gun.visual.remove_meta("model_box")
			boxes.append(ActionPose.model_box(gun))
			var held: Transform3D = model.get_meta("held_at", model.transform)
			turned = maxf(turned, held.basis.get_rotation_quaternion().angle_to(model.basis.get_rotation_quaternion()))
		var off := 0.0
		for box in boxes:
			off = maxf(off, maxf(box.position.distance_to(boxes[-1].position), box.end.distance_to(boxes[-1].end)))
		t.check(turned > 0.3, "%s: drawn out of its holster (turned %.1f rad on the way)" % [id, turned])
		t.check(off < 0.005, "%s: one size whenever it is measured (%.3f m off at most)" % [id, off])
	raid.queue_free()
	await t.frames(2)
