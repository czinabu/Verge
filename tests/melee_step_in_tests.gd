extends RefCounted
## A light attack steps you in to the foe through its windup, so the cut is
## seen to meet the body (`MeleeWeapon.light_close`): `reach` is forgiving,
## well past where the blade's edge is drawn. A foe already close is not
## stepped at, and a long gap is closed only `light_close_step` of the way.

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const Feel := preload("res://tests/melee_feel_tests.gd")


static func run(t: Node) -> void:
	print("Melee step-in: lights close to where the blade lands")
	var raid: Raid = await t._new_raid(57, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	foe.health.max_health = 900.0
	p.protected_left = 0.0
	foe.protected_left = 0.0
	var blade := await Arsenal._arm(t, p, "")
	var close := blade.reach * blade.light_close
	var hits := [0]
	foe.health.damaged.connect(func(_i: DamageInfo) -> void: hits[0] += 1)

	for start: float in [2.2, close - 0.2, blade.reach + 0.2]:
		await t.frames(90)
		Arsenal._reset(foe)
		foe.process_mode = Node.PROCESS_MODE_DISABLED
		p.velocity = Vector3.ZERO
		Arsenal._place(p, foe, start)
		await t.frames(2)
		hits[0] = 0
		var from := p.global_position
		await Feel._tap(t, p, 1)
		await t.frames(int(maxf(blade.light_windup + blade.light_tell, blade.light_close_time) * 60.0) + 6)
		var moved := Vector2(p.global_position.x - from.x, p.global_position.z - from.z).length()
		var gap := Vector2(foe.global_position.x - p.global_position.x, foe.global_position.z - p.global_position.z).length()
		var want := clampf(start - close, 0.0, blade.light_close_step)
		t.check(hits[0] == 1, "a light from %.1f m lands" % start)
		if want == 0.0:
			t.check(moved < 0.15, "a foe already within the cut is not stepped at (%.2f m moved)" % moved)
		else:
			# Movement eases the step a little each tick: it carries most of
			# the way, never past the cut.
			t.check(moved > want * 0.6 and moved <= want + 0.05 and gap >= close - 0.1,
					"a light from %.1f m steps in %.2f m (at most %.2f), to %.2f m" % [start, moved, want, gap])
		foe.process_mode = Node.PROCESS_MODE_INHERIT
	raid.queue_free()
	await t.frames(2)
