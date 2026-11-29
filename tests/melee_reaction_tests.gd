extends RefCounted
## Checks for the reactive melee pass (Caleb's call): a clean hit shoves the
## foe along the cut, a clean light rocks a bot back a moment (never a
## person), a one-hander's heavy staggers, the blow is heard by what it
## struck, and a melee bot circles between swings and answers a cut.
## Called from the test runner (`-- --groups melee_reaction` runs just these).

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")


static func run(t: Node) -> void:
	print("Melee reactions: shoves, hit stun, heavies, sounds and bot answers")
	var raid: Raid = await t._new_raid(57, false)
	var setup: Array = await t._duel(raid)
	var p: Actor = setup[0]
	var foe: Actor = setup[1]
	foe.health.max_health = 900.0
	p.protected_left = 0.0
	foe.protected_left = 0.0
	var blade := await Arsenal._arm(t, p, "blade_scrap")

	# A clean light shoves the foe back along the cut and rocks a bot back.
	Arsenal._reset(foe)
	Arsenal._place(p, foe, 2.0)
	await t.frames(1)
	var gap := _gap(p, foe)
	blade._strike(blade.light_damage, "light")
	t.check(foe.stagger_left > 0.0 and foe.stagger_left <= blade.hit_stun,
			"a clean light rocks a bot back for a moment (%.2f s)" % foe.stagger_left)
	t.check(is_equal_approx(blade.contact_weight, 0.0), "a light lands with no extra weight")
	await t.frames(20)
	var pushed := _gap(p, foe) - gap
	t.check(pushed > 0.15 and pushed < 1.0, "a clean light shoves the foe back a little (%.2f m)" % pushed)
	t.check(foe.stagger_left <= 0.0, "the hit stun is over before a light could swing again")

	# A heavy shoves further and staggers, even from a one-hander.
	Arsenal._reset(foe)
	Arsenal._place(p, foe, 2.0)
	await t.frames(1)
	gap = _gap(p, foe)
	blade._strike(blade.heavy_damage, "heavy")
	t.check(foe.stagger_left >= blade.one_hand_stagger - 0.01, "a one-hander's clean heavy staggers")
	t.check(blade.contact_weight > 0.0, "a heavy lands with weight for the views")
	await t.frames(25)
	var heavy_push := _gap(p, foe) - gap
	t.check(heavy_push > pushed + 0.2, "a heavy shoves further than a light (%.2f m)" % heavy_push)

	# A guard takes the blow: no shove and no stun.
	Arsenal._reset(foe)
	Arsenal._place(p, foe, 2.0)
	var foe_blade := foe.get_active_weapon() as MeleeWeapon
	foe.cmd.secondary = true
	await t.frames(30)
	gap = _gap(p, foe)
	t.check(foe_blade.is_blocking(), "the foe holds its guard up")
	blade._strike(blade.light_damage, "light")
	t.check(foe.stagger_left <= 0.0, "a guarded light does not stun")
	await t.frames(20)
	t.check(absf(_gap(p, foe) - gap) < 0.1, "a guarded light does not shove")
	foe.cmd.secondary = false
	await t.frames(10)

	# A person is never stunned by a light, only shoved.
	t.check(not MeleeWeapon.is_stunned_by_lights(p), "a person is never stunned by a light")
	var brain := foe.get_node("Brain") as BotBrain
	brain.uses_kit = true
	t.check(not MeleeWeapon.is_stunned_by_lights(foe), "nor a bot that plays like a person")
	brain.uses_kit = false
	t.check(MeleeWeapon.is_stunned_by_lights(foe), "an enemy bot is")

	# A gunner cut flinches its own way (`BotBrain.melee_flinch`), not stunned.
	var gun := Gun.new()
	foe.equip_weapon(gun)
	foe.active_weapon_index = foe.weapons.find(gun)
	await t.frames(2)
	t.check(not MeleeWeapon.is_stunned_by_lights(foe), "a bot with a gun in hand is not stunned by a light")
	foe.active_weapon_index = foe.weapons.find(foe_blade)
	await t.frames(2)

	# A body far bigger than a person (a walker) is neither stunned nor
	# rocked far, and shrugs off a one-hander's heavy.
	var height := foe.stand_height
	foe.set_stand_height(3.0, 0.25)
	t.check(not MeleeWeapon.is_stunned_by_lights(foe), "a giant is not stunned by a light")
	t.check(is_equal_approx(blade.heavy_stagger_on(foe), blade.heavy_stagger), "a one-hander's heavy does not stagger a giant")
	Arsenal._reset(foe)
	Arsenal._place(p, foe, 2.2)
	await t.frames(1)
	gap = _gap(p, foe)
	blade._strike(blade.heavy_damage, "heavy")
	await t.frames(25)
	t.check(_gap(p, foe) - gap < heavy_push * 0.4, "a heavy barely rocks a giant (%.2f m)" % (_gap(p, foe) - gap))
	foe.set_stand_height(height)
	await t.frames(2)

	# The blow sounds like what it struck.
	foe.health.armor = 0.0
	t.check(MeleeWeapon.impact_voice(foe, false) == "melee_hit", "a light on flesh is a cut")
	foe.health.armor = 10.0
	t.check(MeleeWeapon.impact_voice(foe, false) == "melee_armor", "a light on plates clanks")
	t.check(MeleeWeapon.impact_voice(foe, true) == "melee_heavy", "a heavy is a crunch")
	foe.health.armor = 0.0
	for voice: String in ["melee_hit", "melee_heavy", "melee_armor"]:
		t.check(voice in Sfx.WORLD_VOICES, "%s is one of the world's voices" % voice)

	# Between swings a melee bot keeps its measure, just outside the longer
	# reach, circling: out when crowded, in when it means to strike.
	brain.target = p
	var keep := brain.measure(foe_blade)
	t.check(keep > foe_blade.reach and keep > blade.reach, "its measure is just outside the longer reach (%.2f m)" % keep)
	var cmd := ActorCommand.new()
	brain._footwork(cmd, foe_blade, keep, 0.1)
	t.check(absf(cmd.move.x) > 0.3, "a melee bot circles its foe between swings")
	var turns := cmd.move.x
	brain._circle_left = 0.0
	cmd = ActorCommand.new()
	brain._footwork(cmd, foe_blade, keep, 0.1)
	t.check(signf(cmd.move.x) != signf(turns), "and turns back the other way now and then")
	cmd = ActorCommand.new()
	brain._footwork(cmd, foe_blade, foe_blade.reach * 0.4, 0.1)
	t.check(cmd.move.y < -0.5 and not cmd.sprint, "a foe inside its reach makes it step back out to its measure")
	cmd = ActorCommand.new()
	brain._footwork(cmd, foe_blade, keep, 0.1, true)
	t.check(cmd.move.y > 0.5 and not cmd.sprint, "it walks in to strike when its swing is due")
	# The shorter blade presses in under the longer one's measure.
	var own_reach := foe_blade.reach
	foe_blade.reach = blade.reach - 0.6
	cmd = ActorCommand.new()
	brain._footwork(cmd, foe_blade, brain.measure(foe_blade), 0.1)
	t.check(cmd.move.y > 0.5, "a shorter blade presses in under the longer one's measure")
	foe_blade.reach = own_reach
	# Still coming in from past the measure, it may open with a dash-strike.
	brain.dash_chance = 1.0
	brain._dash_wait = 0.0
	brain._melee_wait = 0.0
	brain._seen_time = 10.0
	brain.reaction_time = 0.0
	foe.stamina = foe.max_stamina
	Arsenal._place(p, foe, keep + 1.5)
	await t.frames(3)
	cmd = ActorCommand.new()
	brain._attack_melee(cmd, foe_blade, 0.016)
	t.check(cmd.tertiary_pressed, "coming in from past its measure, it can open with a dash-strike")
	brain._dash_wait = 99.0
	brain._melee_wait = 1.0
	Arsenal._place(p, foe, 2.0)
	await t.frames(3)

	# Cut by a blade, a melee bot answers once its stun is over.
	foe.stagger_left = 0.0
	brain._struck = ""
	var info := DamageInfo.make(10.0, p, "melee", foe.global_position)
	brain._on_damaged(info)
	t.check(brain._struck in ["guard", "dodge", "swing"], "a cut is answered (%s)" % brain._struck)
	brain._struck = "guard"
	foe.stagger_left = 0.1
	cmd = ActorCommand.new()
	t.check(not brain._answer_struck(cmd, foe_blade, 0.016), "not while still rocked back")
	foe.stagger_left = 0.0
	cmd = ActorCommand.new()
	t.check(brain._answer_struck(cmd, foe_blade, 0.016) and cmd.secondary, "then a guard goes up")
	brain._struck_guard_left = 0.0
	brain._struck = "swing"
	brain._melee_wait = 1.0
	cmd = ActorCommand.new()
	brain._answer_struck(cmd, foe_blade, 0.016)
	t.check(brain._melee_wait <= 0.0, "or it swings straight back")
	brain.target = null
	await t._end_raid(raid)


static func _gap(p: Actor, foe: Actor) -> float:
	return Vector2(foe.global_position.x - p.global_position.x, foe.global_position.z - p.global_position.z).length()
