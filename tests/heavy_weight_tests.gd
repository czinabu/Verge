extends RefCounted
## Heavy weapons look heavy (Caleb's call): against a rifle, a heavy weapon
## in hand sinks the hips and leans the body back against its weight, lags
## further behind a quick turn, and heaves with the breath held still. All
## view only, on the one body both views share.


static func run(t: Node) -> void:
	print("Heavy weapons: carried like they weigh something")
	Look.enabled = true
	var rifle: Dictionary = await _measure(t, "rifle_carbine")
	for id: String in ["power_rail_lance", "power_storm_cannon"]:
		var heavy: Dictionary = await _measure(t, id)
		if rifle.is_empty() or heavy.is_empty():
			t.check(false, "%s: measured" % id)
			continue
		t.check(heavy["weight"] > 0.99 and rifle["weight"] < 0.01, "%s: the pose knows it is heavy" % id)
		t.check(heavy["hips"] < rifle["hips"] - 0.015,
				"%s: the hips sink under it (%.3f m against %.3f)" % [id, heavy["hips"], rifle["hips"]])
		t.check(heavy["lean"] > rifle["lean"] + 0.02,
				"%s: the body leans back against it (%.3f against %.3f rad)" % [id, heavy["lean"], rifle["lean"]])
		t.check(heavy["lag"] > rifle["lag"] * 1.5,
				"%s: it lags further behind a quick turn (%.3f m against %.3f)" % [id, heavy["lag"], rifle["lag"]])
		t.check(heavy["heave"] > 0.005 and rifle["heave"] < 0.001,
				"%s: held still it heaves with the breath (%.3f m against %.3f)" % [id, heavy["heave"], rifle["heave"]])
	Look.enabled = false


## The hips' height and the body's lean back (from the hips to the head,
## radians), standing; the most the gun's sway lags a quick turn; and how far
## it rises and falls standing still.
static func _measure(t: Node, id: String) -> Dictionary:
	var raid := Raid.new()
	t.add_child(raid)
	var power := ItemDB.has_tag(id, "power")
	raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine" if power else id, "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	await t.frames(5)
	var p := raid.player
	if power:
		Loadout.set_power(p, id)
	for i in p.weapons.size():
		if p.weapons[i] is Gun and p.weapons[i].item_id == id:
			p._draw_weapon(i)
	await t.frames(150)
	p.set_physics_process(false)
	var pose := ActionPose.of(p)
	var loco = p.get_node("Skin").locomotion
	var skel: Skeleton3D = loco.skeleton
	var hips := skel.find_bone("mixamorig_Hips")
	var head := skel.find_bone("mixamorig_Head")
	var out := {}
	if hips < 0 or head < 0:
		for i in skel.get_bone_count():
			var bone := skel.get_bone_name(i).to_lower()
			if hips < 0 and bone.contains("hips"):
				hips = i
			if head < 0 and bone.ends_with("head"):
				head = i
	if hips < 0 or head < 0:
		raid.queue_free()
		await t.frames(3)
		return out
	var seen := {}
	var catch := func() -> void:
		var inv := p.global_transform.affine_inverse()
		seen["hips"] = inv * (skel.global_transform * skel.get_bone_global_pose(hips).origin)
		seen["head"] = inv * (skel.global_transform * skel.get_bone_global_pose(head).origin)
	skel.skeleton_updated.connect(catch)
	await t.frames(3)
	skel.skeleton_updated.disconnect(catch)
	var up: Vector3 = (seen["head"] as Vector3) - (seen["hips"] as Vector3)
	out["hips"] = (seen["hips"] as Vector3).y
	# Back is +z in the body's frame.
	out["lean"] = atan2(up.z, up.y)
	out["weight"] = pose.heavy
	# Held still: how far the sway and bob move the gun over two breaths.
	var low := INF
	var high := -INF
	var waited := 0.0
	while waited < 2.0 / pose.heavy_heave_hz * 0.5:
		await t.get_tree().process_frame
		waited += t.get_process_delta_time()
		var y := pose.carry_bob().y + pose.sway.y
		low = minf(low, y)
		high = maxf(high, y)
	out["heave"] = high - low
	# A quick turn: a third of a turn in a fifth of a second.
	var lag := 0.0
	for i in 40:
		if i < 12:
			p.rotation.y += 0.09
		await t.get_tree().process_frame
		lag = maxf(lag, absf(pose.sway.x))
	out["lag"] = lag
	raid.queue_free()
	await t.frames(3)
	return out
