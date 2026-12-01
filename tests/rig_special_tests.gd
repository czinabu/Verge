extends RefCounted
## Checks the flight rigs' specials (DESIGN.md "Hero flight", Caleb's call:
## movement that fights, never a weapon). The boots' afterburner lunge:
## its own key, a crouch before it, about 10 m in 0.35 s, a 12 s wait, and
## whoever it runs into is shoved and staggered for no damage, unless they
## dodge it or parry it. The wings' power dive: in the air only, folded
## after a shriek, down the aim's line to 34 m/s; striking the ground knocks
## down whoever is close, for no damage, and Space pulls out into a swoop.
## The jetpack's hard burn: about 12 m up (or the way the keys point) in
## 0.6 s, knocking back whoever is right under it.
## Run from the main test runner. Nothing here starts a server.

const RigStyle := preload("res://tests/rig_style_tests.gd")


static func run(t: Node) -> void:
	print("Rig specials")
	_test_stats(t)
	_test_wire(t)
	await _test_lunge_moves(t)
	await _test_lunge_shoves(t)
	await _test_lunge_dodged(t)
	await _test_dive_lands(t)
	await _test_dive_pulls_out(t)
	await _test_burn(t)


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
	var wings := _rig("wings_glide")
	t.check(wings.special == "dive" and is_equal_approx(wings.special_cooldown, 20.0)
			and is_equal_approx(wings.special_speed, 34.0), "the wings' special is the power dive, to 34 m/s, every 20 s")
	var wings3 := _rig("wings_glide_mk3")
	t.check(wings3.special_cooldown < wings.special_cooldown, "a higher tier dives sooner")
	wings.free()
	wings3.free()
	var jet := _rig("jetpack_mk1")
	t.check(jet.special == "burn" and is_equal_approx(jet.special_cooldown, 20.0) and jet.special_heat >= 25.0,
			"the jetpack's special is the hard burn, every 20 s, on a big slice of heat")
	jet.heat = jet.max_heat - 10.0
	t.check(not jet.try_special(), "with too little heat left it will not light")
	jet.free()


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


## Off a height, looking down: a press folds the wings, the dive runs up
## to 34 m/s, and striking the ground knocks down whoever is near, for no
## damage. On the ground the key does nothing.
static func _test_dive_lands(t: Node) -> void:
	var arena := RigStyle._arena(t, Vector3(-4500, 0, 14000))
	var p := RigStyle._actor(arena, ["wings_glide"])
	var foe := RigStyle._actor(arena, [])
	foe.position = Vector3(2.0, 0.05, -1.0)
	var far := RigStyle._actor(arena, [])
	far.position = Vector3(0.0, 0.05, -12.0)
	await t.frames(10)
	await _press(p)
	t.check(p.special_windup_left <= 0.0 and p.special_left <= 0.0 and p.flight.special_wait <= 0.0,
			"on the ground the dive key does nothing")
	p.global_position.y = 40.0
	p.velocity = Vector3(0, 0, -8)
	p.cmd.aim_dir = Vector3(0, -1, -0.05).normalized()
	await t.frames(2)
	await _press(p)
	t.check(p.special_kind == "dive" and p.special_windup_left > 0.0, "in the air a press folds the wings first: the tell")
	var top := 0.0
	var landed := false
	for i in 300:
		await p.get_tree().physics_frame
		if p.special_left > 0.0:
			top = maxf(top, p.velocity.length())
		if p.is_on_floor():
			landed = true
			break
	t.check(landed and top > 30.0 and top <= 34.5, "the dive drops at up to 34 m/s (%.1f)" % top)
	await t.frames(2)
	t.check(foe.knocked_left > 0.0, "striking the ground knocks down whoever is close")
	t.check(far.knocked_left <= 0.0, "but not those further off")
	t.check(is_equal_approx(foe.health.health, foe.health.max_health), "for no damage")
	p.cmd.aim_dir = Vector3.ZERO
	arena.queue_free()


## Space held once under way pulls out: the wings open on the speed.
static func _test_dive_pulls_out(t: Node) -> void:
	var arena := RigStyle._arena(t, Vector3(-4900, 0, 14000))
	var p := RigStyle._actor(arena, ["wings_glide"])
	await t.frames(10)
	p.global_position.y = 60.0
	p.velocity = Vector3(0, 0, -8)
	p.cmd.aim_dir = Vector3(0, -0.6, -0.8).normalized()
	await t.frames(2)
	await _press(p)
	await t.frames(50)
	t.check(p.special_left > 0.0, "the dive runs on while Space is off")
	p.cmd.jump = true
	await t.frames(3)
	var speed := p.velocity.length()
	t.check(p.special_left <= 0.0 and p.flight.is_gliding and speed > 24.0,
			"Space pulls out into a glide, keeping the dive's speed (%.1f m/s)" % speed)
	p.cmd.jump = false
	p.cmd.aim_dir = Vector3.ZERO
	arena.queue_free()


## Straight up with no key held, about 12 m in 0.6 s; whoever stands right
## under is knocked out from under it, for no damage, and one off to the
## side is not.
static func _test_burn(t: Node) -> void:
	var arena := RigStyle._arena(t, Vector3(-5300, 0, 14000))
	var p := RigStyle._actor(arena, ["jetpack_mk1"])
	await t.frames(10)
	# Up into a hover over a foe.
	p.cmd.jump_pressed = true
	p.cmd.jump = true
	p.cmd.secondary = true
	await t.frames(1)
	p.cmd.jump_pressed = false
	await t.frames(12)
	p.cmd.jump = false
	await t.frames(30)
	var foe := RigStyle._actor(arena, [])
	foe.position = Vector3(p.position.x + 0.5, 0.05, p.position.z)
	var aside := RigStyle._actor(arena, [])
	aside.position = Vector3(p.position.x + 8.0, 0.05, p.position.z)
	await t.frames(5)
	var from := p.global_position
	var heat := p.flight.heat
	await _press(p)
	var ticks := 0
	while ticks < 120 and (p.special_windup_left > 0.0 or p.special_left > 0.0):
		await p.get_tree().physics_frame
		ticks += 1
	var rose := p.global_position.y - from.y
	t.check(rose > 10.0 and rose < 14.5 and absf(p.global_position.x - from.x) < 1.0,
			"with no key held the hard burn goes straight up about 12 m (%.1f m in %.2f s)"
			% [rose, ticks / float(Engine.physics_ticks_per_second)])
	t.check(p.flight.heat > heat + 20.0, "it spends a big slice of heat (%.0f to %.0f)" % [heat, p.flight.heat])
	t.check(foe.stagger_left > 0.0 or foe.global_position.distance_to(Vector3(from.x, foe.global_position.y, from.z)) > 1.5,
			"whoever is right under it is knocked out from under it")
	t.check(is_equal_approx(foe.health.health, foe.health.max_health), "for no damage")
	t.check(aside.stagger_left <= 0.0, "one off to the side is not")
	await t.frames(20)
	t.check(p.velocity.y < 6.0, "and it lets the climb go after (%.1f m/s)" % p.velocity.y)
	p.cmd = ActorCommand.new()
	arena.queue_free()
