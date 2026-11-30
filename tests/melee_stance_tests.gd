extends RefCounted
## The fighting stance is never still (Caleb: the stances looked stiff):
## `ActionPose.stance_breath` sways the shoulders and lifts the chest at
## ready, less behind a guard, and not at all through a swing or windup; a
## light's follow-through flows back to the guard (`ONE_HAND_RECOVER_HOLD`).
## Called from the test runner (`-- --groups melee_stance` runs just these).


static func run(t: Node) -> void:
	print("Melee stance: the sway at ready, the guard, the swing and the recovery")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 31, ["blade_scrap"])
	var p := raid.player
	p.weapons_locked = false
	for i in p.weapons.size():
		if p.weapons[i] is MeleeWeapon:
			p._draw_weapon(i)
	await t.frames(30)
	var blade := p.get_active_weapon() as MeleeWeapon
	t.check(blade != null, "the player holds a blade")
	if blade == null:
		raid.queue_free()
		return
	var pose := ActionPose.of(p)
	var seen := Vector2.ZERO
	var low := Vector2(INF, INF)
	for i in 150:
		pose._heave_time += 1.0 / 60.0
		var b := pose.stance_breath(blade)
		seen = Vector2(maxf(seen.x, b.x), maxf(seen.y, b.y))
		low = Vector2(minf(low.x, b.x), minf(low.y, b.y))
	t.check(seen.x - low.x > pose.stance_sway.x and seen.y - low.y > pose.stance_sway.y,
			"at ready the shoulders sway and the chest breathes (%.3f, %.3f)" % [seen.x - low.x, seen.y - low.y])
	t.check(seen.x <= pose.stance_sway.x + 0.001, "the sway stays small")
	blade._windup_left = 0.2
	blade._windup_total = 0.3
	t.check(pose.stance_breath(blade) == Vector2.ZERO, "a windup holds still")
	blade._windup_left = 0.0
	blade._swing_left = MeleeWeapon.SWING_TIME * 0.5
	t.check(pose.stance_breath(blade) == Vector2.ZERO, "a swing holds still")
	blade._swing_left = 0.0
	pose._follow_left = 0.0
	# A light's follow-through is still held just after the strike.
	blade._recover_total = 1.0
	blade._cooldown = 1.0 - ActionPose.ONE_HAND_RECOVER_HOLD * 0.5
	t.check(is_equal_approx(ActionPose.recover_left(blade), 1.0),
			"a light holds its follow-through a moment before easing back")
	blade._cooldown = 0.0
	raid.queue_free()
	await t.frames(2)
