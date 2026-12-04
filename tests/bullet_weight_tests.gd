extends RefCounted
## Bullet weight (DESIGN.md "Bullet weight", Caleb's call): a placed hit
## that leaves no armor slows for a moment, on every machine from the hit
## mark (`Actor.take_hit_mark`); a round in a limb does `Gun.LIMB_MULT` of
## its damage; a heavy round (`Gun.stagger_time`) staggers a body with no
## plates left, a shotgun only up close.


static func run(t: Node) -> void:
	print("Bullet weight: hit slow, limbs, heavy-round stagger")
	_check_slow(t)
	await _check_stagger(t)


static func _check_slow(t: Node) -> void:
	var body := Actor.new()
	body.health.armor = 0.0
	var mark := (1 << 10) | (Actor.HIT_CHEST << 5)
	body.take_hit_mark(mark)
	t.check(body.hit_slow_left > 0.0, "a hit with no armor left slows")
	body.hit_slow_left = 0.0
	body.take_hit_mark(mark)
	t.check(body.hit_slow_left == 0.0, "the same mark again (a state repeating it) does not slow again")
	body.health.armor = 30.0
	body.take_hit_mark((2 << 10) | (Actor.HIT_CHEST << 5))
	t.check(body.hit_slow_left == 0.0, "plates still holding take the slow")
	body.health.armor = 0.0
	body.take_hit_mark((3 << 10) | (Actor.HIT_NONE << 5))
	t.check(body.hit_slow_left == 0.0, "a hit with no place (the cold, a storm) does not slow")
	t.check(body.hit_slow_mult < 1.0 and body.hit_slow_time <= 0.2, "the slow is brief and partial")
	t.check(Gun.LIMB_MULT < 1.0, "a limb takes less than the body")
	body.free()


static func _check_stagger(t: Node) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["shotgun_breacher"])
	await t.frames(5)
	var p := raid.player
	var stage: Vector3 = raid.map.call("stage")
	var dummy: Actor = null
	for node in t.get_tree().get_nodes_in_group("actors"):
		var a := node as Actor
		if a != null and a != p and not a.is_dead and (dummy == null
				or a.global_position.distance_to(stage + Vector3(0, 0, -10)) < dummy.global_position.distance_to(stage + Vector3(0, 0, -10))):
			dummy = a
	t.check(dummy != null, "the range has a dummy to shoot")
	if dummy == null:
		raid.queue_free()
		return
	var gun: Gun = null
	for w in p.weapons:
		if w is Gun:
			gun = w
	t.check(gun != null and gun.stagger_time > 0.0, "the Breacher's rounds are heavy (stagger_time %.2f)" % (gun.stagger_time if gun else 0.0))
	if gun == null:
		raid.queue_free()
		return
	for case: Array in [[4.0, 0.0, true, "up close with no plates"], [15.0, 0.0, false, "past its falloff"],
			[4.0, 80.0, false, "up close with plates holding"]]:
		dummy.health.health = dummy.health.max_health
		dummy.health.max_armor = maxf(dummy.health.max_armor, float(case[1]))
		dummy.health.armor = float(case[1])
		dummy.stagger_left = 0.0
		var chest := dummy.global_position + Vector3(0, dummy.eye_height * 0.75, 0)
		p.global_position = dummy.global_position + Vector3(0, 0, float(case[0]))
		await t.frames(2)
		var eyes := p.get_eye_position()
		gun._trace_shot(eyes, (chest - eyes).normalized())
		t.check((dummy.stagger_left > 0.0) == bool(case[2]),
				"a Breacher round %s %s" % [case[3], "staggers" if case[2] else "does not stagger"])
	raid.queue_free()
	await t.frames(2)
