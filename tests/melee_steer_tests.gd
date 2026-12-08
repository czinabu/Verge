extends RefCounted
## Step 1 of the combat plan: the move keys steer through a strike's windup
## (the strike's own step rides on top of the walk), a dodge cuts a
## recovery short the way a tapped light does, a two-hander's recovery is
## never cut, and a landed blow holds only the pose for 0.06 s. On the Test
## Range (`-- --groups melee_steer` runs just these).

const Arsenal := preload("res://tests/melee_arsenal_tests.gd")


static func run(t: Node) -> void:
	_data(t)
	var raid := await _range(t)
	await _steering(t, raid)
	await _dodge_cancel(t, raid)
	raid.queue_free()
	await t.frames(2)


static func _data(t: Node) -> void:
	print("Melee steer: the numbers")
	var sword := Arsenal._make("blade_scrap")
	var hammer := Arsenal._make("hammer_breaker")
	t.check(is_equal_approx(sword.hitstop, 0.06), "a landed blow holds its pose 0.06 s")
	t.check(not sword.is_two_handed() and hammer.is_two_handed(), "the scrap blade is one-handed, the hammer two")
	sword.free()
	hammer.free()


static func _range(t: Node) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	var kit: Array[String] = ["blade_scrap"]
	raid.start(Worlds.get_world("range"), 74, kit)
	for bot in raid.bots:
		var brain := bot.get_node_or_null("Brain")
		if brain != null:
			brain.set_physics_process(false)
	await t.frames(20)
	var p := raid.player
	p.global_position = raid.map.call("stage") + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.protected_left = 0.0
	p.cmd.yaw = 0.0
	p.cmd.aim_dir = Vector3.FORWARD
	await t.frames(10)
	return raid


static func _blade(t: Node, p: Actor, id: String) -> MeleeWeapon:
	var blade := await Arsenal._arm(t, p, id)
	blade.light_tell = 0.0
	blade.light_windup = 0.3
	blade.heavy_stamina = 0.0
	p.stamina = p.max_stamina
	p.cmd.move = Vector2.ZERO
	p.velocity = Vector3.ZERO
	await t.frames(20)
	return blade


static func _tap(t: Node, p: Actor) -> void:
	p.cmd.primary_pressed = true
	p.cmd.primary = true
	await t.frames(1)
	p.cmd.primary_pressed = false
	p.cmd.primary = false
	await t.frames(1)


static func _steering(t: Node, raid: Raid) -> void:
	print("Melee steer: steering through a windup")
	var p := raid.player
	var blade := await _blade(t, p, "blade_scrap")
	# From standing, the keys pressed with the swing: the walk builds under
	# the step rather than being frozen at the windup's start.
	p.cmd.move = Vector2(1.0, 0.0)
	await _tap(t, p)
	await t.frames(8)
	t.check(blade.is_winding_up() and blade.is_lunging(), "the light is still winding up with its step")
	t.check(p.velocity.x > 4.0, "the move keys steer the body through the windup (%.2f m/s sideways)" % p.velocity.x)
	t.check(p.velocity.z < -0.2, "the strike's own step still carries it forward (%.2f m/s)" % -p.velocity.z)
	# Turned the other way mid-windup, the body follows.
	var before := p.velocity.x
	p.cmd.move = Vector2(-1.0, 0.0)
	await t.frames(6)
	t.check(blade.is_winding_up() and p.velocity.x < before - 4.0,
			"turning the keys mid-windup turns the body (%.2f to %.2f m/s)" % [before, p.velocity.x])
	p.cmd.move = Vector2.ZERO
	await t.frames(40)


static func _roll_now(t: Node, p: Actor) -> void:
	p.stamina = p.max_stamina
	p._dash_cd = 0.0
	p.cmd.dash = true
	await t.frames(1)
	p.cmd.dash = false


static func _dodge_cancel(t: Node, raid: Raid) -> void:
	print("Melee steer: a dodge cancels a recovery")
	var p := raid.player
	var blade := await _blade(t, p, "blade_scrap")
	blade.light_recover = 1.5
	await _tap(t, p)
	# A dodge in the windup does not take the swing back.
	await t.frames(3)
	await _roll_now(t, p)
	t.check(blade.is_winding_up(), "a dodge does not cancel a windup: the swing is thrown")
	await t.frames(60)
	t.check(not blade.is_winding_up() and blade.is_busy() and blade.recover_progress() >= 0.0,
			"the strike landed and its long recovery is under way")
	await _roll_now(t, p)
	t.check(not blade.is_busy(), "a dodge past the impact hold cuts a one-handed recovery short")
	await t.frames(60)

	# A heavy's recovery too.
	blade.heavy_recover = 1.5
	p.cmd.tertiary_pressed = true
	await t.frames(1)
	p.cmd.tertiary_pressed = false
	await t.frames(ceili(blade.heavy_windup * 60.0) + 6)
	t.check(blade.is_busy() and not blade.is_winding_up(), "the heavy struck and is recovering")
	await _roll_now(t, p)
	t.check(not blade.is_busy(), "a dodge cuts a heavy's recovery short as well")
	await t.frames(60)

	# A two-hander's recovery is its commitment.
	var hammer := await _blade(t, p, "hammer_breaker")
	hammer.light_recover = 1.5
	await _tap(t, p)
	await t.frames(ceili(hammer.light_windup * 60.0) + 6)
	t.check(hammer.is_busy() and not hammer.is_winding_up(), "the hammer struck and is recovering")
	await _roll_now(t, p)
	t.check(hammer.is_busy(), "a dodge leaves a two-hander's recovery to run out")
	t.check(not hammer._past_impact_hold(), "and a tapped light cannot cut it either")
	await t.frames(120)
