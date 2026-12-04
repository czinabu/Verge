extends RefCounted
## Hit zones (`HitBody`): every enemy is hit on the shapes of its own model,
## measured by `tools/hit_bake`, not on its capsule. Every enemy of the
## launch worlds is baked; a head shot lands on the drawn head and a shot
## beside it misses; a big beast or machine is hit on its visible flanks;
## the zones crouch, lie low and turn with the body; a shot on a weak spot
## deals the body's weak-spot damage and a shot beside it does not; the ball shots find a
## body by holds every zone; and a lag-compensated shot lands on the same
## zone as one with no lag.

const Roster := preload("res://tests/hit_roster.gd")
const Data := preload("res://core/combat/hit_shapes_data.gd")


static func run(t: Node) -> void:
	print("Hit zones")
	_check_every_enemy_baked(t)
	_check_capsule_hit(t)
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 5)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.set_physics_process(false)
		bot.global_position += Vector3(0, -500, 0)
	raid.player.set_physics_process(false)
	raid.player.global_position += Vector3(0, -520, 0)
	await t.frames(3)
	var origin := raid.player.global_position + Vector3(0, 900, 0)
	await _check_person_head(t, raid, origin)
	await _check_big_bodies(t, raid, origin + Vector3(40, 0, 0))
	await _check_bounds(t, raid, origin + Vector3(80, 0, 0))
	await _check_rewound(t, raid, origin + Vector3(120, 0, 0))
	await _check_weak_spots(t, raid, origin + Vector3(160, 0, 0))
	raid.queue_free()
	await t.frames(2)


## Every enemy of the launch worlds has its own baked shapes (or, drawn as
## nothing, is a look kept on its capsule), and every body with a head has
## a head zone.
static func _check_every_enemy_baked(t: Node) -> void:
	var missing: Array[String] = []
	var headless: Array[String] = []
	for row: Array in Roster.ROWS:
		var bot := Roster.build(row)
		if bot == null:
			missing.append("%s (no seed builds it)" % row[0])
			continue
		if row[3] in Data.CAPSULE_LOOKS:
			bot.free()
			continue
		var key := HitBody.key_of(bot)
		if not Data.SHAPES.has(key):
			missing.append("%s (%s)" % [row[0], key])
		elif not "head" in (Data.SHAPES[key]["tags"] as Array) and not row[3] in ["bloater"]:
			headless.append(row[0])
		bot.free()
	t.check(missing.is_empty(), "every launch enemy has baked hit zones (run tools/hit_bake): missing %s" % str(missing))
	t.check(headless.is_empty(), "every enemy with a head has a head zone: none on %s" % str(headless))
	var person: Dictionary = Data.SHAPES.get(HitBody.PERSON, {})
	t.check("head" in (person.get("tags", []) as Array) and "limb" in (person.get("tags", []) as Array),
			"a body that was not baked is a person, with a head and limbs")


static func _check_capsule_hit(t: Node) -> void:
	var a := Vector3(0, 1, 0)
	var b := Vector3(0, 2, 0)
	t.check(is_equal_approx(HitBody.capsule_hit(Vector3(0, 1.5, -5), Vector3.BACK, a, b, 0.5), 4.5),
			"a ray meets a capsule's side where it is")
	t.check(is_equal_approx(HitBody.capsule_hit(Vector3(0, 5, 0), Vector3.DOWN, a, b, 0.5), 2.5),
			"and its round end")
	t.check(HitBody.capsule_hit(Vector3(0.6, 1.5, -5), Vector3.BACK, a, b, 0.5) < 0.0, "and misses beside it")
	t.check(HitBody.capsule_hit(Vector3(0, 1.5, 0), Vector3.BACK, a, b, 0.5) == 0.0, "a ray from inside hits at once")


static func _place(raid: Raid, row_look: String, at: Vector3) -> Actor:
	for row: Array in Roster.ROWS:
		if row[3] == row_look:
			var bot := Roster.build(row)
			bot.set_physics_process(false)
			raid.add_child(bot)
			bot.global_position = at
			bot.rotation = Vector3.ZERO
			return bot
	return null


static func _zone_centre(bot: Actor, tag: String) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for zone: Array in HitBody.zones(bot):
		if zone[0] == tag:
			sum += (zone[1] as Vector3) + (zone[2] as Vector3)
			n += 2
	return sum / maxi(n, 1)


static func _shooter(raid: Raid, at: Vector3) -> Actor:
	var shooter := Actor.new()
	shooter.set_physics_process(false)
	raid.add_child(shooter)
	shooter.global_position = at
	return shooter


## A head shot lands on a person's drawn head, a shot just beside it misses
## (the old capsule counted it as a head), the chest is the body, and the
## head goes down with a crouch.
static func _check_person_head(t: Node, raid: Raid, at: Vector3) -> void:
	var bot := _place(raid, "legionary", at)
	var shooter := _shooter(raid, at + Vector3(0, 0, -12))
	await t.frames(2)
	var head := _zone_centre(bot, "head")
	t.check(head.y > at.y + 1.45 and head.y < at.y + 1.8, "a Legionnaire's head zone is at its head (%.2f m up)" % (head.y - at.y))
	var from := Vector3(head.x, head.y, at.z - 12.0)
	var hit := Combat.trace(shooter, from, from + Vector3(0, 0, 24))
	t.check(hit.get("collider") == bot and Combat.is_headshot(hit), "a shot at the head is a headshot")
	var beside := from + Vector3(0.28, 0, 0)
	hit = Combat.trace(shooter, beside, beside + Vector3(0, 0, 24))
	t.check(hit.get("collider") != bot, "a shot a hand's width beside the head misses")
	var chest := Vector3(at.x, at.y + 1.25, at.z - 12.0)
	hit = Combat.trace(shooter, chest, chest + Vector3(0, 0, 24))
	t.check(hit.get("collider") == bot and hit.get("zone") == "body", "a shot at the chest is a body shot")
	var knee := Vector3(at.x + 0.12, at.y + 0.5, at.z - 12.0)
	hit = Combat.trace(shooter, knee, knee + Vector3(0, 0, 24))
	t.check(hit.get("collider") == bot and hit.get("zone") == "limb", "a shot at a leg is a limb shot")
	bot.crouch = 1.0
	var low := _zone_centre(bot, "head")
	t.check(low.y < head.y - 0.25, "crouched, the head zone goes down with the head (%.2f m)" % (head.y - low.y))
	hit = Combat.trace(shooter, from, from + Vector3(0, 0, 24))
	t.check(hit.get("collider") != bot or not Combat.is_headshot(hit), "a shot at the standing head passes over the crouched one")
	bot.crouch = 0.0
	bot.cmd.pitch = 1.2
	var up := _zone_centre(bot, "head")
	t.check(up.distance_to(head) > 0.005, "aiming up moves the head zone with the head")
	bot.cmd.pitch = 0.0
	bot.queue_free()
	shooter.queue_free()
	await t.frames(1)


## Big bodies are hit on what you see: a walker's flank far off its middle,
## a shellback's head out in front of it (and turned with it), a lurker
## sunk when it lies low, and a blade reaches a big beast's flank.
static func _check_big_bodies(t: Node, raid: Raid, at: Vector3) -> void:
	var walker := _place(raid, "walker", at)
	var shooter := _shooter(raid, at + Vector3(-15, 0, 0))
	await t.frames(2)
	# The hull's end furthest off its middle, front or back.
	var far := at
	for zone: Array in HitBody.zones(walker):
		if zone[0] != "body":
			continue
		for end: Vector3 in [zone[1], zone[2]]:
			if absf(end.z - at.z) > absf(far.z - at.z):
				far = end
	var reach := absf(far.z - at.z)
	t.check(reach > 0.9, "a walker's hull reaches well past its capsule (%.2f m)" % reach)
	var flank := Vector3(at.x - 15.0, far.y, far.z)
	var hit := Combat.trace(shooter, flank, flank + Vector3(30, 0, 0))
	t.check(hit.get("collider") == walker, "a shot at a walker's flank, %.1f m off its middle, hits it" % reach)
	walker.queue_free()

	var shell := _place(raid, "shellback", at + Vector3(0, 0, 10))
	await t.frames(1)
	var head := _zone_centre(shell, "head") - shell.global_position
	t.check(head.z < -0.6, "a shellback's head is out in front (%.2f m)" % -head.z)
	shell.rotation.y = PI * 0.5
	var turned := _zone_centre(shell, "head") - shell.global_position
	t.check(turned.x < -0.6 and absf(turned.z) < 0.3, "and turns with it")
	var top := shell.global_position + Vector3(0, 3, 0)
	hit = Combat.trace(shooter, top, top + Vector3(0, -6, 0))
	t.check(hit.get("collider") == shell and not Combat.is_headshot(hit), "the top of a shellback's shell is not its head")
	var blade_from := shell.global_position + Vector3(0, 0, 2.2)
	var centre_gap := Vector2(2.2, 0).length()
	t.check(HitBody.flat_gap(shell, blade_from) < centre_gap - 0.4, "a blade reaches a big beast's side, not its middle")
	shell.queue_free()

	var lurker := _place(raid, "lurker", at + Vector3(0, 0, 20))
	await t.frames(1)
	var up := _zone_centre(lurker, "body").y
	lurker.crouch = 1.0
	var down := _zone_centre(lurker, "body").y
	t.check(down < up - 0.3, "a lurker lying low is hit where it lies, sunk (%.2f m)" % (up - down))
	lurker.queue_free()
	shooter.queue_free()
	await t.frames(1)


## The ball a body is found by holds every zone in every pose, for every
## enemy (else a shot could pass a zone without finding the body).
static func _check_bounds(t: Node, raid: Raid, at: Vector3) -> void:
	var outside: Array[String] = []
	for row: Array in Roster.ROWS:
		var bot := Roster.build(row)
		if bot == null:
			continue
		bot.set_physics_process(false)
		raid.add_child(bot)
		bot.global_position = at
		bot.rotation.y = 0.7
		await t.frames(1)
		var area := bot.hit_area()
		var shape := (area.get_child(0) as CollisionShape3D).shape as SphereShape3D
		for pose: Array in [[0.0, 0.0], [1.0, 0.0], [0.0, 1.5], [0.0, -1.5]]:
			bot.crouch = pose[0]
			bot.cmd.pitch = pose[1]
			for zone: Array in HitBody.zones(bot):
				for end: Vector3 in [zone[1], zone[2]]:
					if end.distance_to(area.global_position) + float(zone[3]) > shape.radius + 0.01:
						if not row[0] in outside:
							outside.append(row[0])
		bot.queue_free()
	t.check(outside.is_empty(), "every body's hit ball holds all its zones: not %s" % str(outside))


## A lag-compensated shot (bodies tested where the shooter saw them) lands
## on the same body, zone and point as the same shot with no lag.
static func _check_rewound(t: Node, raid: Raid, at: Vector3) -> void:
	var bot := _place(raid, "shellback", at)
	var shooter := _shooter(raid, at + Vector3(0, 1.2, -14))
	await t.frames(2)
	var head := _zone_centre(bot, "head")
	var from := shooter.global_position
	var to := from + (head - from) * 2.0
	var plain := Combat.trace(shooter, from, to)
	raid.rewind = func(_who: Actor) -> Dictionary: return {bot: bot.global_position}
	var rewound := Combat.trace(shooter, from, to)
	raid.rewind = Callable()
	t.check(plain.get("collider") == bot and rewound.get("collider") == bot
			and plain.get("zone") == rewound.get("zone")
			and (plain.get("position", Vector3.ZERO) as Vector3).distance_to(rewound.get("position", Vector3.INF)) < 0.01,
			"a shot tested where the shooter saw the body hits the same zone as the live one (%s / %s)" % [
			plain.get("zone", "-"), rewound.get("zone", "-")])
	bot.queue_free()
	shooter.queue_free()
	await t.frames(1)


## Every body with a weak zone can be shot on it from outside, and the shot
## deals its weak-spot damage; a shot from behind that strikes the armour
## beside it does not, while a blade from behind still does. A body whose
## weak spot is not drawn as a zone keeps the rule by direction.
static func _check_weak_spots(t: Node, raid: Raid, at: Vector3) -> void:
	var unreached: Array[String] = []
	var unpaid: Array[String] = []
	var seen := 0
	for row: Array in Roster.ROWS:
		var bot := Roster.build(row)
		if bot == null or not HitBody.has_weak(bot):
			if bot != null:
				bot.free()
			continue
		seen += 1
		bot.set_physics_process(false)
		raid.add_child(bot)
		bot.global_position = at
		bot.rotation = Vector3.ZERO
		await t.frames(1)
		# A weak spot of many pieces (eggs over a hump) is reached when one
		# of them is, from the side it faces.
		var shooter: Actor = null
		var hit := {}
		var middle := _zone_centre(bot, "body")
		for zone: Array in HitBody.zones(bot):
			if zone[0] != "weak":
				continue
			var weak: Vector3 = ((zone[1] as Vector3) + (zone[2] as Vector3)) * 0.5
			var out := Vector3(weak.x - at.x, 0, weak.z - at.z)
			out = out.normalized() if out.length() > 0.05 else Vector3.BACK
			if (weak - middle).y > (weak - middle).length() * 0.7:
				out = (out + Vector3.UP * 2.0).normalized()
			var from := weak + out * 14.0 + Vector3.UP * 0.5
			if shooter != null:
				shooter.queue_free()
			shooter = _shooter(raid, from - Vector3.UP * 1.6)
			hit = Combat.trace(shooter, from, from + (weak - from) * 2.0)
			if hit.get("collider") == bot and hit.get("zone") == "weak":
				break
		if hit.get("collider") != bot or hit.get("zone") != "weak":
			unreached.append("%s (%s)" % [row[0], hit.get("zone", "miss")])
		else:
			var info := DamageInfo.make(100.0, shooter, "bullet", hit.position)
			info.zone = "weak"
			bot.modify_incoming(info)
			var mult := bot.rear_damage_mult if bot.rear_damage_mult != 1.0 else Actor.WEAK_SPOT_MULT
			if absf(info.amount * bot.toughness - 100.0 * mult) > 0.5 or not info.headshot:
				unpaid.append("%s (%.0f)" % [row[0], info.amount])
		if row[3] == "shellback":
			# From straight behind, onto the shell above the soft rear.
			var shell := HitBody.zones(bot).filter(func(z: Array) -> bool: return z[0] == "body")
			var top: Vector3 = (shell[0][1] as Vector3).lerp(shell[0][2], 0.5) + Vector3.UP * float(shell[0][3]) * 0.5
			var behind := _shooter(raid, at + Vector3(0, 6, 8))
			var on_shell := DamageInfo.make(100.0, behind, "bullet", top)
			on_shell.zone = "body"
			bot.modify_incoming(on_shell)
			t.check(is_equal_approx(on_shell.amount, 100.0 / bot.toughness),
					"a shot from behind on a shellback's shell, not its soft rear, deals plain damage (%.0f)" % on_shell.amount)
			var blade := DamageInfo.make(100.0, behind, "melee", at + Vector3(0, 0.8, 1.0))
			bot.modify_incoming(blade)
			t.check(blade.amount > 100.0 / bot.toughness + 1.0, "a blade from behind still finds the soft rear (%.0f)" % blade.amount)
			behind.queue_free()
		shooter.queue_free()
		bot.queue_free()
		await t.frames(1)
	t.check(seen >= 4, "the weak spots are baked as zones (%d bodies)" % seen)
	t.check(unreached.is_empty(), "every weak spot can be shot from outside: not %s" % str(unreached))
	t.check(unpaid.is_empty(), "a shot on a weak spot deals the body's weak-spot damage, as a critical hit: not %s" % str(unpaid))
	# A body whose weak spot is not a zone (the Engine Sentinel's back) is
	# still paid by direction.
	for row: Array in Roster.ROWS:
		if row[3] != "colossus":
			continue
		var boss := Roster.build(row)
		boss.set_physics_process(false)
		raid.add_child(boss)
		boss.global_position = at
		boss.rotation = Vector3.ZERO
		await t.frames(1)
		var back := _shooter(raid, at + Vector3(0, 0, 12))
		var info := DamageInfo.make(100.0, back, "bullet", at + Vector3(0, 1.5, 1.0))
		info.zone = "body"
		boss.modify_incoming(info)
		t.check(not HitBody.has_weak(boss) and boss.rear_damage_mult > 1.0 and info.amount * boss.toughness > 100.0 + 1.0,
				"a body with no weak zone still takes its rear damage from behind (%.0f)" % info.amount)
		back.queue_free()
		boss.queue_free()
		await t.frames(1)
