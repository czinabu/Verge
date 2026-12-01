extends RefCounted
## Checks the flight rigs' specials (DESIGN.md "Hero flight", Caleb's call:
## movement that fights, never a weapon). The boots' afterburner lunge:
## its own key, a crouch before it, about 10 m in 0.35 s, a 12 s wait, and
## whoever it runs into is shoved and staggered for no damage, unless they
## dodge it or parry it.
## Run from the main test runner. Nothing here starts a server.

const RigStyle := preload("res://tests/rig_style_tests.gd")


static func run(t: Node) -> void:
	print("Rig specials")
	_test_stats(t)
	_test_wire(t)
	await _test_lunge_moves(t)
	await _test_lunge_shoves(t)
	await _test_lunge_dodged(t)


static func _rig(id: String) -> FlightRig:
	var rig := FlightRig.new()
	for key: String in ItemDB.item_stats(id):
		if key in rig:
			rig.set(key, ItemDB.item_stats(id)[key])
	rig.enabled = true
	return rig


## The Mk1 numbers, and a higher tier waits less (never hits harder).
static func _test_stats(t: Node) -> void:
	var mk1 := _rig("boots_thruster")
	t.check(mk1.special == "lunge" and is_equal_approx(mk1.special_cooldown, 12.0),
			"the boots' special is the lunge, every 12 s")
	var mk3 := _rig("boots_thruster_mk3")
	t.check(mk3.special_cooldown < mk1.special_cooldown and is_equal_approx(mk3.special_shove, mk1.special_shove)
			and is_equal_approx(mk3.special_distance, mk1.special_distance),
			"a higher tier lunges sooner, never further or harder (%.1f s)" % mk3.special_cooldown)
	t.check(mk1.try_special() and not mk1.try_special(), "once spent it waits its cooldown")
	mk1.refill(12.1, false)
	t.check(mk1.special_ready(), "and is ready again after it, in the air too")
	mk1.free()
	mk3.free()
	var none := _rig("jetpack_mk1")
	t.check(not none.special_ready() and not none.try_special(), "a rig whose special is not built yet has none")
	none.free()


## The key travels as a one-shot press of its own.
static func _test_wire(t: Node) -> void:
	var cmd := ActorCommand.new()
	cmd.rig_special_pressed = true
	var copy := ActorCommand.new()
	copy.apply_array(cmd.to_array())
	t.check(copy.rig_special_pressed, "the rig special's press survives the wire")
	t.check(ActorCommand.ONE_SHOT_MASK & ActorCommand.FLAG_RIG_SPECIAL_PRESSED != 0
			and ActorCommand.HELD_MASK & ActorCommand.FLAG_RIG_SPECIAL_PRESSED == 0,
			"as a press, not a held key")
	var others := ActorCommand.STATE_HOVERING | ActorCommand.STATE_SHELTERED | ActorCommand.STATE_SIGN_OUT_BEACON \
			| ActorCommand.STATE_CHILLED | ActorCommand.STATE_KNOCKED_DOWN | ActorCommand.STATE_HEALING \
			| ActorCommand.HELD_MASK | (ActorCommand.ONE_SHOT_MASK & ~ActorCommand.FLAG_RIG_SPECIAL_PRESSED)
	t.check(others & ActorCommand.FLAG_RIG_SPECIAL_PRESSED == 0, "its bit is its own")
	cmd.clear_one_shots()
	t.check(not cmd.rig_special_pressed, "and lasts one tick")
	t.check(InputMap.has_action("rig_special"), "it has a key of its own")


static func _press(p: Actor) -> void:
	p.cmd.rig_special_pressed = true
	await p.get_tree().physics_frame
	await p.get_tree().physics_frame
	p.cmd.rig_special_pressed = false


## Crouches first, then flies about 10 m the way the keys point in about
## 0.35 s (plus the windup), and lets go of the speed after.
static func _test_lunge_moves(t: Node) -> void:
	var arena := RigStyle._arena(t, Vector3(-2500, 0, 14000))
	var p := RigStyle._actor(arena, ["boots_thruster"])
	await t.frames(10)
	var from := p.global_position
	p.cmd.move = Vector2(0, 1)
	await _press(p)
	p.cmd.move = Vector2.ZERO
	t.check(p.special_windup_left > 0.0 and p.special_left <= 0.0, "a press crouches first: the tell")
	var low := 0.0
	var ticks := 0
	while ticks < 120 and (p.special_windup_left > 0.0 or p.special_left > 0.0):
		low = maxf(low, p.crouch)
		await p.get_tree().physics_frame
		ticks += 1
	t.check(low > 0.4, "the windup is a visible crouch (%.2f)" % low)
	var went := Vector2(p.global_position.x - from.x, p.global_position.z - from.z)
	t.check(went.length() > 8.5 and went.length() < 12.5 and went.y < 0.0,
			"the lunge goes about 10 m the way the keys point (%.1f m)" % went.length())
	var secs := ticks / float(Engine.physics_ticks_per_second)
	t.check(secs < 0.65, "in a blink: windup and lunge in %.2f s" % secs)
	await t.frames(10)
	t.check(RigStyle._flat_speed(p) < 8.0, "then it lets the speed go (%.1f m/s)" % RigStyle._flat_speed(p))
	t.check(p.flight.special_wait > 10.0, "and waits its cooldown (%.1f s)" % p.flight.special_wait)
	p.cmd.move = Vector2(0, 1)
	await _press(p)
	p.cmd.move = Vector2.ZERO
	t.check(p.special_windup_left <= 0.0 and p.special_left <= 0.0, "a press during the cooldown does nothing")
	arena.queue_free()


## Run into someone: they are shoved on and staggered, for no damage, and
## the lunge stops on them.
static func _test_lunge_shoves(t: Node) -> void:
	var arena := RigStyle._arena(t, Vector3(-2900, 0, 14000))
	var p := RigStyle._actor(arena, ["boots_thruster"])
	var foe := RigStyle._actor(arena, [])
	foe.position = Vector3(0, 0.05, -5)
	await t.frames(10)
	var hp := foe.health.health
	var armor := foe.health.armor
	var foe_from := foe.global_position
	p.cmd.move = Vector2(0, 1)
	await _press(p)
	p.cmd.move = Vector2.ZERO
	await t.frames(40)
	t.check(foe.stagger_left > 0.0 or foe.global_position.distance_to(foe_from) > 1.0,
			"whoever the lunge runs into is shoved on (%.1f m) and staggered" % foe.global_position.distance_to(foe_from))
	t.check(is_equal_approx(foe.health.health, hp) and is_equal_approx(foe.health.armor, armor),
			"for no damage: the lunge never kills")
	t.check(p.global_position.distance_to(foe_from) < 3.0 and RigStyle._flat_speed(p) < 3.0,
			"the lunge stops on them, not through or glancing off them (%.1f m from where they stood, %.1f m/s)"
			% [p.global_position.distance_to(foe_from), RigStyle._flat_speed(p)])
	arena.queue_free()


## A dodge lets it pass: no shove.
static func _test_lunge_dodged(t: Node) -> void:
	var arena := RigStyle._arena(t, Vector3(-3300, 0, 14000))
	var p := RigStyle._actor(arena, ["boots_thruster"])
	var foe := RigStyle._actor(arena, [])
	foe.position = Vector3(0, 0.05, -5)
	await t.frames(10)
	p.cmd.move = Vector2(0, 1)
	await _press(p)
	p.cmd.move = Vector2.ZERO
	var dodged := false
	for i in 40:
		foe.evade_left = 0.3
		await p.get_tree().physics_frame
		dodged = dodged or foe.stagger_left > 0.0
	t.check(not dodged, "a dodge lets the lunge pass, unshoved")
	arena.queue_free()
