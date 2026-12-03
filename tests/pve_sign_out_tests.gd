extends RefCounted
## Checks for the quick sign-out in PvE worlds (`WorldDef.sign_out_combat_time`):
## near-instant out of a fight, a short count in one that every hit starts
## over, and the PvP rule (no sign-out in a fight) everywhere else.


static func run(t: Node) -> void:
	print("PvE sign-out")
	var marsh := Worlds.get_world("marsh")
	t.check(marsh.sign_out_time <= 5.0 and marsh.sign_out_combat_time >= 0.0,
			"the marsh signs out fast, in a fight too")
	t.check(Worlds.get_world("ashfront").sign_out_combat_time < 0.0
			and Worlds.get_world("ashfront").sign_out_time >= 10.0,
			"a PvP world keeps its long timer and refuses a sign-out in a fight")
	# The Test Range with the PvE rule switched on.
	var world := Worlds.get_world("range")
	var kept := [world.sign_out_time, world.sign_out_air_time, world.sign_out_combat_time]
	world.sign_out_time = 3.0
	world.sign_out_air_time = 6.0
	world.sign_out_combat_time = 8.0
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(world, 42, [])
	await t.frames(5)
	var me := raid.player
	var state := raid.state_for(me)
	state.last_combat = -1000.0
	t.check(raid.begin_sign_out(me) and is_equal_approx(state.sign_out_left, 3.0),
			"out of a fight it takes the short time")
	raid.cancel_sign_out(me)
	raid._mark_combat(state)
	t.check(raid.begin_sign_out(me) and is_equal_approx(state.sign_out_left, 8.0),
			"in a fight it starts, with the combat time")
	state.sign_out_left = 2.0
	raid._mark_combat(state)
	t.check(state.sign_out_left >= 0.0 and is_equal_approx(state.sign_out_left, 8.0),
			"a hit starts the count over instead of cancelling it")
	# PvP rule intact when the combat time is off.
	raid.cancel_sign_out(me)
	world.sign_out_combat_time = -1.0
	raid._mark_combat(state)
	t.check(not raid.begin_sign_out(me), "without the combat time a fight refuses a sign-out")
	world.sign_out_time = kept[0]
	world.sign_out_air_time = kept[1]
	world.sign_out_combat_time = kept[2]
	raid.queue_free()
	await t.frames(2)
