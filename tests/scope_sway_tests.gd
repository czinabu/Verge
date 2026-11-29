extends RefCounted
## Checks for scoped aim sway and the held breath (`Gun.sway_now`,
## `PlayerController._update_sway`), and the kill streak's rising sound.


static func run(t: Node) -> void:
	_gun(t)
	await _breath(t)


static func _gun(t: Node) -> void:
	print("Scope sway: the gun")
	var plain := Gun.new()
	plain.fit(["optic_reflex"])
	t.check(is_zero_approx(plain.sway_deg), "a reflex sight holds still")
	plain.free()
	var scoped := Gun.new()
	scoped.fit(["optic_scope"])
	var long := Gun.new()
	long.fit(["optic_longscope"])
	t.check(scoped.sway_deg > 0.0 and long.sway_deg > scoped.sway_deg,
			"a scope sways, the longscope more (%.2f, %.2f)" % [scoped.sway_deg, long.sway_deg])
	t.check(is_zero_approx(scoped.sway_now()), "from the hip a scope does not sway")
	scoped._aiming = true
	scoped._aim_in = 1.0
	t.check(is_equal_approx(scoped.sway_now(), scoped.sway_deg), "aimed, it sways its full amount")
	scoped._aim_in = 0.5
	t.check(scoped.sway_now() < scoped.sway_deg, "it grows as the gun comes up")
	scoped.free()
	long.free()
	var most := 0.0
	var moved := false
	for i in 400:
		var at := PlayerController.sway_shape(i * 0.01)
		most = maxf(most, maxf(absf(at.x), absf(at.y)))
		moved = moved or not at.is_equal_approx(PlayerController.sway_shape(0.0))
	t.check(moved and most <= 1.06, "the drift moves and stays within its amount (%.2f)" % most)
	t.check(is_equal_approx(PlayerController.streak_pitch(1), 1.0)
			and PlayerController.streak_pitch(2) > 1.0
			and is_equal_approx(PlayerController.streak_pitch(9), PlayerController.streak_pitch(4)),
			"each kill of a streak sounds higher, up to the fourth")


static func _breath(t: Node) -> void:
	print("Scope sway: holding the breath")
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 71, ["rifle_carbine"])
	await t.frames(3)
	var p := raid.player
	# Left out of the tree, so only the steps below move it.
	var controller := PlayerController.new()
	controller.setup(p)
	var gun := Gun.new()
	gun.sway_deg = 0.3
	gun._aiming = true
	gun._aim_in = 1.0
	var step := 1.0 / 60.0
	var widest := 0.0
	var yaw_was := controller.yaw
	for i in 240:
		controller._update_sway(step, gun, false)
		widest = maxf(widest, controller.sway_offset().length())
	t.check(widest > deg_to_rad(0.3) * 0.5 and widest < deg_to_rad(0.3) * 1.3,
			"aimed through the scope the view drifts about its sway (%.3f deg)" % rad_to_deg(widest))
	t.check(is_equal_approx(controller.yaw - yaw_was, controller.sway_offset().x),
			"the drift moves the aim itself, so the server is sent it")
	for i in 60:
		controller._update_sway(step, gun, true)
	var held := 0.0
	for i in 60:
		controller._update_sway(step, gun, true)
		held = maxf(held, controller.sway_offset().length())
	t.check(controller.holding_breath and held < widest * 0.4,
			"holding the breath steadies it (%.3f deg)" % rad_to_deg(held))
	t.check(controller.breath < 1.0, "a held breath runs down (%.2f)" % controller.breath)
	var frames_held := 120
	while controller.holding_breath and frames_held < 600:
		controller._update_sway(step, gun, true)
		frames_held += 1
	t.check(absf(frames_held / 60.0 - controller.breath_hold) < 0.1,
			"a breath holds about %.0f s (%.2f s)" % [controller.breath_hold, frames_held / 60.0])
	t.check(not controller.holding_breath and controller.winded_left > 0.0,
			"held too long the breath goes and the shooter is winded")
	controller._update_sway(step, gun, true)
	t.check(not controller.holding_breath, "winded, the breath cannot be held again yet")
	var winded := 0.0
	for i in 60:
		controller._update_sway(step, gun, false)
		winded = maxf(winded, controller.sway_offset().length())
	t.check(winded > held, "winded, it sways wider (%.3f deg)" % rad_to_deg(winded))
	for i in int((controller.breath_recover + controller.winded_time) * 60.0) + 10:
		controller._update_sway(step, gun, false)
	t.check(is_equal_approx(controller.breath, 1.0), "the breath comes back")
	gun._aim_in = 0.0
	for i in 120:
		controller._update_sway(step, gun, false)
	t.check(controller.sway_offset().length() < deg_to_rad(0.01), "lowered, the view settles back")
	controller._update_sway(step, gun, true)
	t.check(not controller.holding_breath, "the key holds no breath with the scope down")
	gun.free()
	controller.free()

	var hud := Hud.new()
	var view := PlayerController.new()
	view.setup(p)
	raid.add_child(view)
	hud.setup(raid, view)
	raid.add_child(hud)
	await t.frames(3)
	t.check(hud.breath_gauge != null and hud.breath_gauge._alpha == 0.0,
			"the breath gauge waits unseen with no scope up")
	await t._end_raid(raid)
