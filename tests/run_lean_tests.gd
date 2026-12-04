extends RefCounted
## The body leans into the jog and the run, more into the sprint (Caleb:
## "our new jog and run animation doesnt lean forward at all"): the line
## from the hips to the neck, averaged over the stride, tips forward of
## upright by at least `JOG_LEAN`, `SPRINT_LEAN` radians, the same with a
## gun, a sidearm or a blade in hand, and stands near upright at a stand.

## Measured with the lean off, the jog leaned 0.14 and the sprint 0.05:
## the clip's own lean was undone by its tucked hips.
const STAND_LEAN := 0.1
const JOG_LEAN := 0.22
const SPRINT_LEAN := 0.29
const MOVES := [
	["stand", 0.0],
	["walk", 0.4],
	["jog", 1.0],
	["sprint", 1.6],
]


static func run(t: Node) -> void:
	Look.enabled = true
	for id: String in ["rifle_carbine", "pistol_service", "blade_scrap"]:
		var raid := Raid.new()
		t.add_child(raid)
		raid.start(Worlds.get_world("range"), 42, [id, "plate_light"])
		await t.frames(5)
		for bot in raid.bots:
			bot.get_node("Brain").set_physics_process(false)
			bot.global_position += Vector3(0, -500, 0)
		var p := raid.player
		p.protected_left = 0.0
		p.weapons_locked = false
		for i in p.weapons.size():
			if p.weapons[i].item_id == id:
				p._draw_weapon(i)
		p.set_physics_process(false)
		await t.frames(60)
		var skin = p.get_node_or_null("Skin")
		var sk: Skeleton3D = skin._skeleton if skin != null else null
		var hips := sk.find_bone("Hips") if sk != null else -1
		var neck := sk.find_bone("Neck") if sk != null else -1
		# Read as posed, every hook done (`Skeleton3D.skeleton_updated`).
		var leans: Array[float] = []
		var on := [false]
		var catch := func() -> void:
			if not on[0] or hips < 0 or neck < 0:
				return
			var a: Vector3 = sk.global_transform * sk.get_bone_global_pose(hips).origin
			var b: Vector3 = sk.global_transform * sk.get_bone_global_pose(neck).origin
			var line := (b - a).normalized()
			leans.append(atan2(line.dot(-p.global_basis.z), line.dot(Vector3.UP)))
		sk.skeleton_updated.connect(catch)
		var by := {}
		for move: Array in MOVES:
			leans.clear()
			on[0] = false
			for i in 100:
				p.velocity = p.global_basis * (Vector3(0, 0, -float(move[1])) * p.walk_speed)
				on[0] = i >= 40
				await t.frames(1)
			on[0] = false
			var mean := 0.0
			for l in leans:
				mean += l
			mean /= maxf(1.0, leans.size())
			print("    %s, %s: leans %.3f rad forward on average" % [id, move[0], mean])
			by[move[0]] = mean
		sk.skeleton_updated.disconnect(catch)
		t.check(absf(by.get("stand", 1.0)) <= STAND_LEAN, "%s: stands near upright (%.3f rad)" % [id, by.get("stand", 1.0)])
		t.check(by.get("jog", 0.0) >= JOG_LEAN, "%s: leans into the jog (%.3f rad, at least %.2f)" % [id, by.get("jog", 0.0), JOG_LEAN])
		t.check(by.get("sprint", 0.0) >= SPRINT_LEAN and by.get("sprint", 0.0) > by.get("jog", 0.0),
				"%s: leans further into the sprint (%.3f rad, at least %.2f and more than the jog)" % [id, by.get("sprint", 0.0), SPRINT_LEAN])
		p.velocity = Vector3.ZERO
		raid.queue_free()
		await t.frames(2)
	Look.enabled = false
