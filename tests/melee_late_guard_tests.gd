extends RefCounted
## A guard a laggy player raised before the cut showed on their screen
## (`MeleeWeapon.parry_slack`, `Actor.view_behind`), without a network: the
## server holds a cut that reaches a player with their guard down for as long
## as their view trails it, and judges a guard that rises in that time by
## when it rose on their screen. Offline (`view_behind` 0) a cut lands at once.

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const Feel := preload("res://tests/melee_feel_tests.gd")


static func run(t: Node) -> void:
	print("Melee: a laggy player's guard is judged as they saw the cut")
	var raid: Raid = await t._new_raid(67, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	foe.health.max_health = 900.0
	p.protected_left = 0.0
	foe.protected_left = 0.0
	var blade := await Arsenal._arm(t, p, "")
	await Arsenal._arm(t, foe, "")
	var heard := {"outcome": ""}
	var note := func(_target: Actor, info: DamageInfo, _lethal: bool) -> void:
		if heard.outcome == "":
			heard.outcome = "parry" if info.parried else ("block" if info.blocked else "hit")
	p.hit_confirmed.connect(note)

	# [view_behind, seconds after the server's hit the guard comes up, outcome]
	for case: Array in [[0.0, 0.03, "hit"], [0.1, 0.04, "parry"], [0.1, 0.13, "hit"], [0.05, 0.08, "hit"]]:
		await t.frames(90)
		Arsenal._reset(foe)
		Arsenal._place(p, foe, 1.4)
		foe.cmd.secondary = false
		foe.view_behind = case[0]
		heard.outcome = ""
		await t.frames(30)
		await Feel._tap(t, p, 1)
		var waited := 0
		while blade.is_winding_up() and waited < 60:
			await t.frames(1)
			waited += 1
		# The server's hit happened this frame (or the cut is held).
		await t.frames(int(float(case[1]) * 60.0))
		foe.cmd.secondary = true
		await t.frames(20)
		foe.cmd.secondary = false
		t.check(heard.outcome == case[2], "%d ms behind, a guard %d ms after the server's hit: %s (want %s)"
				% [int(float(case[0]) * 1000.0), int(float(case[1]) * 1000.0), heard.outcome, case[2]])
	p.hit_confirmed.disconnect(note)
	raid.queue_free()
	await t.frames(2)
