extends RefCounted
## Movement picks the side of a string's first light (Caleb's call): thrown
## while strafing left the swing goes to the left (so it starts on the right),
## strafing right to the right, and the rest alternate from it
## (`melee_linked_tests.gd`). Standing (or moving straight) the combo keeps its
## left, right, overhead order. The guard still turns to meet whatever comes (`_guard_toward`).

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const Feel := preload("res://tests/melee_feel_tests.gd")


static func run(t: Node) -> void:
	print("Melee: strafing picks the side of a light")
	var raid: Raid = await t._new_raid(61, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	foe.health.max_health = 900.0
	p.protected_left = 0.0
	foe.protected_left = 0.0
	var blade := await Arsenal._arm(t, p, "")
	var D := MeleeWeapon.Dir

	# Pure: the side asked for at each strafe.
	blade.combo_step = 0
	t.check(blade.next_stance(-1.0) == D.LEFT, "strafing left asks for a swing to the left")
	t.check(blade.next_stance(1.0) == D.RIGHT, "strafing right asks for a swing to the right")
	t.check(blade.next_stance(0.2) == D.LEFT and blade.next_stance(0.0) == D.LEFT,
			"a slight lean or none keeps the combo's own first side")

	# Played: the first light of each string swings the way moved.
	for move: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 0), Vector2(1, 0)]:
		await t.frames(60)
		blade.combo_step = 0
		Arsenal._reset(foe)
		Arsenal._place(p, foe, 1.6)
		p.cmd.move = move
		await t.frames(2)
		await Feel._tap(t, p, 1)
		var from := blade.attack_dir
		p.cmd.move = Vector2.ZERO
		var want: int = D.RIGHT if move.x < 0.0 else D.LEFT
		t.check(from == want, "a light thrown while moving %s comes from the %s (%s)"
				% ["left" if move.x < 0.0 else "right", MeleeWeapon.DIR_NAMES[want], MeleeWeapon.DIR_NAMES[from]])

	# Standing still, the combo runs its three sides in order.
	await t.frames(90)
	blade.combo_step = 0
	var seen: Array[int] = []
	for i in 3:
		Arsenal._reset(foe)
		Arsenal._place(p, foe, 1.6)
		await Feel._tap(t, p, 1)
		seen.append(blade.attack_dir)
		await t.frames(int((blade.light_windup + blade.light_tell + blade.light_recover) * 60.0) + 6)
	var order: Array[int] = [MeleeWeapon.swing_from(D.LEFT), MeleeWeapon.swing_from(D.RIGHT), D.OVERHEAD]
	t.check(seen == order, "standing, the combo keeps its order (%s)" % [seen])
	raid.queue_free()
	await t.frames(2)
