extends RefCounted
## The fists' combo feel (Caleb's Sifu-style spec): blows chain pose
## to pose through a short cancel window, each light steps the body 20 cm,
## landed hits pause (hitstop), the fists' clips carry a reach track so a
## punch lands on the move, combo hits climb in pitch, and an enemy's
## windup tells its coming (`-- --groups melee_combo_feel` runs just these).

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const WeaponArm := preload("res://core/visual/weapon_arm.gd")
const Locomotion := preload("res://core/visual/locomotion.gd")


static func run(t: Node) -> void:
	_data(t)
	await _in_raid(t)


static func _data(t: Node) -> void:
	print("Melee combo feel: the numbers")
	var fists := Arsenal._make("fists")
	t.check(is_equal_approx(fists.light_cancel, 0.06), "a blow cancels into the next 0.06 s after it strikes")
	t.check(is_equal_approx(fists.strike_step, 0.2) and is_equal_approx(fists.strike_homing_deg, 15.0),
			"each light steps 20 cm, turned toward a foe within 15 degrees")
	t.check(is_equal_approx(fists.hitstop, 0.06) and is_equal_approx(fists.hitstop * MeleeWeapon.HEAVY_HITSTOP, 0.096),
			"a landed light pauses 0.06 s, a heavy about 0.1 s")
	t.check(fists.combo_pitch_step > 0.0 and fists.combo_pitch_step <= 0.05,
			"each combo blow sounds about 4% higher than the last")
	fists.free()
	var arm := WeaponArm.new()
	t.check(arm.elbow_clear > 0.3 and arm.fist_ahead > 0.15 and arm.shoulders_back,
			"the fists' arms keep off the eyes in every view (no first-person offset)")
	arm.free()
	var legs := Locomotion.new()
	t.check(legs.fight_feet_apart >= 0.15, "the fighting stance keeps the feet apart on the move")
	legs.free()

	var marks: Variant = JSON.parse_string(FileAccess.get_file_as_string(
			"res://assets/characters/humans/clips/verge_fists_m.glb.marks.json"))
	var ok: bool = marks is Dictionary and marks.has("reach")
	if ok:
		for clip: String in marks["clips"]:
			var track: Array = marks["reach"].get(clip, [])
			ok = ok and track.size() > 1 and track[0].size() == 21
	t.check(ok, "every fists clip carries its reach track (wrists, forearms, hips and shoulders a frame)")


static func _in_raid(t: Node) -> void:
	print("Melee combo feel: in a fight")
	var raid: Raid = await t._new_raid(73, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	var blade: MeleeWeapon = setup[2]
	p.protected_left = 0.0
	foe.protected_left = 0.0

	# An enemy's heavy tells its coming; the player's own never does.
	var told := [0]
	foe.telegraphed.connect(func(_s: float, _kind: String) -> void: told[0] += 1)
	blade._begin_windup("heavy", blade.heavy_damage, blade.heavy_windup)
	t.check(told[0] == 1, "an enemy's heavy windup plays its tell")
	var mine := [0]
	p.telegraphed.connect(func(_s: float, _kind: String) -> void: mine[0] += 1)
	var own := await Arsenal._arm(t, p, "")
	own._begin_windup("heavy", own.heavy_damage, own.heavy_windup)
	t.check(mine[0] == 0, "the player's own windup tells nothing")

	# A light far from anyone steps the body forward about 20 cm.
	foe.global_position += Vector3(0, 0, -30.0)
	await t.frames(20)
	own._cooldown = 0.0
	var start := p.global_position
	p.cmd.primary_pressed = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	await t.frames(30)
	var moved := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
	t.check(moved > 0.1 and moved < 0.4, "a light's own step carries the body about 20 cm (%.2f m)" % moved)
	raid.queue_free()
	await t.frames(2)
