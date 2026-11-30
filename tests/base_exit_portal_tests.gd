extends RefCounted
## The `base_exit_portal` checks: the way out of your base is a portal onto
## the Concourse you walk into, as you would a gate in the plaza (Caleb:
## "maybe the exit from our home base should be a straight portal to the
## concourse"). Walking in takes you through at once; with a count set,
## stepping back out first cancels it; once it has taken you it waits for
## you to step out. The test runner finds this file by itself.


static func run(t: Node) -> void:
	print("Base exit portal")
	var base := HomeBase.new()
	base.show_gear(["rifle_carbine"], {"primary": "rifle_carbine"}, [])
	t.add_child(base)
	await t.frames(5)
	var left := [0]
	base.leave_requested.connect(func() -> void: left[0] += 1)
	var door: Node3D = base.door
	var inward: Vector3 = door.global_transform.basis.z
	var foot := Vector3(door.global_position.x, base.global_position.y + 0.1, door.global_position.z)
	var outside := Worlds.social_world()
	t.check(outside == null or base.door_title == outside.display_name.to_upper(),
			"the way out is named for where it leads (%s)" % base.door_title)
	t.check(not base.door_contains(base.to_global(base.spawn_point)),
			"you do not start the visit standing in the way out")

	# Far away nothing counts.
	base.player.global_position = foot + inward * 3.0
	await t.frames(10)
	t.check(base.door_walk_in_progress() < 0.0 and left[0] == 0, "away from the way out nothing counts down")

	# Walk in and it takes you at once (Caleb: "instant like you walk into
	# them"), then waits for you to step out.
	t.check(base.door_walk_in_time == 0.0, "the way out takes no count by default")
	_stand(base.player, foot + inward * 0.6)
	await t.frames(3)
	t.check(left[0] == 1, "walking into the way out takes you through at once")
	_stand(base.player, foot + inward * 3.0)
	await t.frames(3)
	left[0] = 0

	# With a count set: step in, then back out before it is done, and
	# nothing happens.
	base.door_walk_in_time = 0.5
	_stand(base.player, foot + inward * 0.6)
	await t.frames(8)
	var count: Label3D = door.get_node("WalkIn")
	t.check(base.door_walk_in_progress() > 0.0 and count.visible,
			"standing in the way out counts down, and the count shows over it")
	_stand(base.player, foot + inward * 3.0)
	await t.frames(3)
	t.check(base.door_walk_in_progress() < 0.0 and not count.visible and left[0] == 0,
			"stepping back out cancels it")

	# Stay in: it takes you through, once.
	_stand(base.player, foot + inward * 0.6)
	var held := 0
	while left[0] == 0 and held < 120:
		_stand(base.player, foot + inward * 0.6)
		await t.frames(1)
		held += 1
	t.check(left[0] == 1, "staying in the way out takes you through (%d frames)" % held)
	for i in 60:
		_stand(base.player, foot + inward * 0.6)
		await t.frames(1)
	t.check(left[0] == 1, "and it does not take you again while you still stand in it")
	_stand(base.player, foot + inward * 3.0)
	await t.frames(3)
	_stand(base.player, foot + inward * 0.6)
	held = 0
	while left[0] == 1 and held < 120:
		_stand(base.player, foot + inward * 0.6)
		await t.frames(1)
		held += 1
	t.check(left[0] == 2, "step out and back in and it goes again")

	# A title set by whoever owns the base shows over it.
	base.door_title = "YOUR BASE"
	await t.frames(2)
	var shown := false
	for child in door.get_children():
		if child is Label3D and (child as Label3D).text == "YOUR BASE":
			shown = true
	t.check(shown, "the name over the way out follows where it leads")
	base.queue_free()
	await t.frames(2)


static func _stand(actor: Actor, at: Vector3) -> void:
	actor.global_position = at
	actor.velocity = Vector3.ZERO
