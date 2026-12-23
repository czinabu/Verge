extends RefCounted
## Checks for "hits keep your turn, clear warnings" (Caleb's pick from the
## melee duel review): with any weapon, whoever lands a clean blow lands the
## next one too when both press on, while the one struck can still guard and
## roll; and a light, a heavy and a blow no guard stops each tell themselves
## apart on the attacker (`-- --groups melee_turn` runs just these).

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")
const StrikeTell := preload("res://core/visual/strike_tell.gd")
const ARMS := ["blade_scrap", "blade_arc", "knife_gutter", "axe_splitter", "hammer_breaker", "spear_lancer",
		"blade_hook", "fists"]


static func run(t: Node) -> void:
	print("Melee turns: a clean blow keeps the turn")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 5, ["blade_scrap"])
	await t.frames(20)
	var p := raid.player
	var home := p.global_position + Vector3(12, 0.2, 14)
	var foe := raid.spawn_bot("Foe", home + Vector3(0, 0, -2), 3, false, "blades", 1)
	await t.frames(5)
	_mindless(foe)
	await t.frames(2)
	for id: String in ARMS:
		await _both_press(t, p, foe, home, id, false)
		await _both_press(t, p, foe, home, id, true)
	await _what_stays_free(t, p, foe, home)
	await _crowds_and_giants(t, p, foe, home)
	await _online(t, p, foe, home)
	await _tells(t, p, foe, home)
	raid.queue_free()
	await t.frames(2)
	await _shown(t)


## `p` lands one blow on a foe standing ready, then both press as fast as
## they can: the next blow to land is `p`'s again, and nobody clashes.
static func _both_press(t: Node, p: Actor, foe: Actor, home: Vector3, id: String, heavy: bool) -> void:
	var mine := await _arm(t, p, id)
	var theirs := await _arm(t, foe, id)
	await _ready_up(t, p, foe, home, minf(1.6, mine.reach * 0.7))
	var said: Array[String] = []
	var hear := func(line: String) -> void: said.append(line)
	p.notice.connect(hear)
	var landed := -1
	var next := ""
	var left := [p.health.health, foe.health.health]
	for i in 200:
		_face(p, foe)
		if landed < 0:
			p.cmd.primary_pressed = i == 0
			p.cmd.primary = i < 20 if heavy else i < 1
		else:
			for who: Actor in [p, foe]:
				who.cmd.primary = (i - landed) % 4 == 1
				who.cmd.primary_pressed = who.cmd.primary
		await t.frames(1)
		if foe.health.health < left[1]:
			if landed >= 0:
				next = "attacker"
			else:
				landed = i
		elif p.health.health < left[0]:
			next = "struck"
		left = [p.health.health, foe.health.health]
		if next != "":
			break
	p.notice.disconnect(hear)
	_still(p)
	_still(foe)
	t.check(landed >= 0 and next == "attacker" and "Clash" not in said and "Interrupted" not in said,
			"%s: a landed %s keeps the turn when both press on (next blow: %s %s)"
			% [ItemDB.item_name(id), "heavy" if heavy else "light", next, said])
	t.check(theirs.turn_lead > theirs.clash_window, "%s: by more than a clash" % ItemDB.item_name(id))


static func _what_stays_free(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	print("Melee turns: the one struck can still guard and roll")
	var mine := await _arm(t, p, "hammer_breaker")
	var theirs := await _arm(t, foe, "blade_scrap")
	await _ready_up(t, p, foe, home, 1.8)
	mine._recover_total = mine.light_recover
	mine._cooldown = mine.light_recover
	mine._strike(mine.light_damage, "light")
	t.check(foe.struck_left > mine.light_recover, "a hammer's light keeps the turn past its own long recovery")
	foe.stagger_left = 0.0
	foe.cmd.secondary = true
	await t.frames(2)
	t.check(theirs.is_blocking() and foe.struck_left > 0.0, "a guard comes up at once after being struck")
	foe.cmd.secondary = false
	await t.frames(2)
	foe.cmd.dash = true
	foe.cmd.move = Vector2(0, -1)
	await t.frames(2)
	t.check(foe.dodging() and foe.struck_left > 0.0, "and so does a roll")
	foe.cmd.dash = false
	foe.cmd.move = Vector2.ZERO
	await t.frames(60)

	# A press made in the lost turn is kept, and plays when it is over.
	foe.struck_left = 0.2
	foe.cmd.primary_pressed = true
	await t.frames(1)
	foe.cmd.primary_pressed = false
	await t.frames(8)
	t.check(not theirs.is_winding_up(), "a swing waits for the turn to come back")
	await t.frames(6)
	t.check(theirs.is_winding_up(), "and the press made meanwhile plays then")
	await t.frames(60)
	foe.struck_left = 0.2
	foe.cmd.kick_pressed = true
	await t.frames(1)
	foe.cmd.kick_pressed = false
	t.check(not theirs.is_kicking(), "a kick waits too")
	await t.frames(20)

	# A guarded blow takes no turn.
	await _ready_up(t, p, foe, home, 1.8)
	foe.cmd.secondary = true
	await t.frames(40)
	mine._strike(mine.light_damage, "light")
	t.check(foe.struck_left <= 0.0, "a blow met by a guard takes no turn")
	foe.cmd.secondary = false
	await t.frames(5)


static func _crowds_and_giants(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	await _ready_up(t, p, foe, home, 1.8)
	var other := Actor.new()
	foe.lose_turn(0.2, p)
	foe.lose_turn(0.8, other)
	t.check(foe.struck_left <= 0.2, "a second attacker's blow adds nothing to a lost turn")
	await t.frames(16)
	foe.lose_turn(0.8, other)
	t.check(foe.struck_left <= 0.0, "nor right after it: a crowd cannot keep anyone from swinging")
	foe.lose_turn(0.2, p)
	t.check(foe.struck_left > 0.0, "but the same attacker can press on")
	await t.frames(60)
	foe.lose_turn(0.2, other)
	t.check(foe.struck_left > 0.0, "and later anyone can take a turn")
	other.free()
	await t.frames(30)
	var tall := foe.stand_height
	foe.stand_height = Actor.BODY_HEIGHT * 2.0
	(p.get_active_weapon() as MeleeWeapon)._keep_turn(foe)
	t.check(foe.struck_left <= 0.0, "a body far bigger than a person shrugs it off")
	foe.stand_height = tall


## The lost turn reaches a client in the state, and a swing it had already
## begun in the meantime is taken back and kept, as the server kept it.
static func _online(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	var theirs := await _arm(t, foe, "blade_scrap")
	theirs.light_stamina = 10.0
	await _ready_up(t, p, foe, home, 1.8)
	var net := NetSession.new()
	net.raid = p.get_parent() as Raid
	net._actors[7] = foe
	foe.struck_left = 0.3
	var entry := net._state_entry(7, 0)
	foe.struck_left = 0.0
	foe.cmd.primary_pressed = true
	await t.frames(1)
	foe.cmd.primary_pressed = false
	await t.frames(2)
	var stamina := foe.stamina
	t.check(theirs.is_winding_up(), "a client's swing starts before it hears it was struck")
	net._apply_state(foe, entry, false)
	t.check(absf(foe.struck_left - 0.3) < 0.01, "the state carries the lost turn")
	t.check(not theirs.is_winding_up() and foe.stamina > stamina, "the swing is taken back, and its stamina with it")
	await t.frames(22)
	t.check(theirs.is_winding_up(), "and plays once the turn comes back")
	await t.frames(40)
	net.free()


## What each blow says of itself.
static func _tells(t: Node, p: Actor, foe: Actor, home: Vector3) -> void:
	print("Melee tells: a light, a heavy and a blow no guard stops")
	var axe := await _arm(t, foe, "axe_splitter")
	await _arm(t, p, "blade_scrap")
	await _ready_up(t, p, foe, home, 1.6)
	var told: Array[String] = []
	foe.telegraphed.connect(func(_s: float, kind: String) -> void: told.append(kind))
	for move: String in ["light", "heavy", "kick", "hook"]:
		told.clear()
		for i in 60:
			foe.cmd.primary_pressed = i == 0 and move == "light"
			foe.cmd.tertiary_pressed = i == 0 and move == "heavy"
			foe.cmd.kick_pressed = i == 0 and move == "kick"
			foe.cmd.weapon_ability_pressed = i == 0 and move == "hook"
			await t.frames(1)
		var want := Actor.TELL_UNBLOCKABLE if move in ["kick", "hook"] else move
		t.check(told.size() == 1 and told[0] == want, "a %s tells once, as %s (%s)" % [move, want, told])
		foe.stamina = foe.max_stamina
		axe.combo_step = 0
	var voices := {}
	for kind: String in Actor.TELL_VOICES:
		voices[Actor.TELL_VOICES[kind][0]] = true
	t.check(voices.size() == 3, "each has a voice of its own")


## With the bodies dressed: the tell rides the weapon or the foot, and is
## gone when the blow is let go or lands.
static func _shown(t: Node) -> void:
	print("Melee tells: on the attacker's weapon and foot")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 5, ["blade_scrap"])
	var p := raid.player
	var camera := Camera3D.new()
	raid.add_child(camera)
	camera.global_position = p.global_position + Vector3(0, 1.6, 0)
	camera.make_current()
	await t.frames(20)
	var foe := raid.spawn_bot("Foe", p.global_position + Vector3(0, 0, -2), 3, false, "blades", 1)
	await t.frames(5)
	_mindless(foe)
	foe.protected_left = 0.0
	Loadout.refit(foe, ["blade_scrap"])
	foe.active_weapon_index = 0
	await t.frames(30)
	var skin: Node = foe.get_node_or_null("Skin")
	var blade := foe.get_active_weapon() as MeleeWeapon
	t.check(skin != null and blade != null, "the foe is dressed and armed")
	if skin == null or blade == null:
		Look.enabled = false
		raid.queue_free()
		return
	blade._begin_windup("heavy", 0.0, 0.5)
	await t.frames(3)
	var tell: StrikeTell = skin.strike_tell
	t.check(tell != null and tell.showing() == Actor.TELL_HEAVY, "a heavy lights the weapon")
	var held := blade.visual.global_transform
	var first := tell.ends()
	t.check(first[0].distance_to(first[1]) > 0.4 and held.origin.distance_to(first[1]) < 2.0,
			"along the blade (%.2f m of it)" % first[0].distance_to(first[1]))
	await t.frames(12)
	var on: Vector3 = blade.visual.global_transform.affine_inverse() * tell.ends()[1]
	t.check(tell.ends()[1].distance_to(first[1]) > 0.02 and Vector2(on.x, on.z).length() < 0.05,
			"and follows it as it moves (%.2f m off it)" % Vector2(on.x, on.z).length())
	blade._windup_left = 0.0
	await t.frames(2)
	t.check(tell.showing() == "", "a heavy let go goes dark at once")
	await t.frames(20)
	blade._cooldown = 0.0
	foe.stamina = foe.max_stamina
	blade.kick()
	await t.frames(14)
	t.check(tell.showing() == Actor.TELL_UNBLOCKABLE and tell.ends()[0].y - foe.global_position.y > 0.5
			and tell.ends()[0].distance_to(tell.ends()[1]) < 0.01, "a kick flares at the raised knee (%s)"
			% [tell.ends()[0] - foe.global_position])
	await t.frames(40)
	t.check(tell.showing() == "", "and is gone once it lands")
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


## Nobody but the test drives it.
static func _mindless(foe: Actor) -> void:
	var brain := foe.get_node_or_null("Brain")
	if brain != null:
		brain.free()


static func _arm(t: Node, who: Actor, id: String) -> MeleeWeapon:
	if id == "fists":
		who.active_weapon_index = Actor.FISTS
		await t.frames(2)
		return who.fists
	return await Arsenal._arm(t, who, id)


static func _still(who: Actor) -> void:
	who.cmd.primary = false
	who.cmd.primary_pressed = false
	who.cmd.secondary = false


## Both fresh, face to face `apart` metres.
static func _ready_up(t: Node, p: Actor, foe: Actor, home: Vector3, apart: float) -> void:
	_still(p)
	_still(foe)
	await t.frames(50)
	for who: Actor in [p, foe]:
		who.thin(1)
		who.health.max_health = 100000.0
		who.health.health = 100000.0
		who.health.armor = 0.0
		who.stamina = who.max_stamina
		who.protected_left = 0.0
		who.stagger_left = 0.0
		who.struck_left = 0.0
		who._struck_rest_left = 0.0
		who.riposte_left = 0.0
		who._shove_left = 0.0
		who.velocity = Vector3.ZERO
		var blade := who.get_active_weapon() as MeleeWeapon
		blade.combo_step = 0
		blade._cooldown = 0.0
		blade._queued = false
		blade._since_guard = 9.0
	p.global_position = home
	foe.global_position = home + Vector3(0, 0, -apart)
	_face(p, foe)
	await t.frames(3)


static func _face(p: Actor, foe: Actor) -> void:
	for pair: Array in [[p, foe], [foe, p]]:
		var to: Vector3 = pair[1].global_position - pair[0].global_position
		to.y = 0.0
		if to.length() > 0.05:
			pair[0].cmd.yaw = atan2(-to.x, -to.z)
			pair[0].cmd.aim_dir = to.normalized()
