extends RefCounted
## Walking into a squad portal (`Main.walk_through_portal`): the way in plays
## through the ring you stepped into, as at the base's door and the gates,
## never a cut to the lane or a trip across the base to its door. A trip that
## cannot go plays no way in. The test runner finds this file by itself.


static func run(t: Node) -> void:
	print("Squad portal: the way in")
	Profile.reset()
	Profile.welcome_granted = true
	Profile.onboarding = preload("res://core/progression/onboarding.gd").finished()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.warm_server = false
	t.add_child(main)
	await t.frames(20)
	var base: HomeBase = main.base
	var world: WorldDef = Worlds.raid_worlds()[0]
	var spot: Transform3D = base.war_portal_spot()
	var was: bool = Look.enabled

	# To the plaza: through the ring, not the door across the base.
	base.open_shared_portal(Portal.PLAZA, spot)
	var ring: Portal = base.portal
	var sheet := ring.surface.mesh as QuadMesh
	t.check(not ring.surface.visible and is_equal_approx(sheet.size.x, ring.ring_radius * 2.0),
			"a squad portal carries the sheet its way in starts from, never drawn itself")
	base.player.global_position = ring.global_position + Vector3(0, 0.05, 0)
	t.check(main._ring_to(Portal.PLAZA) == ring and main._ring_to(world.id) == null, "the ring you stand in is found by where it leads")
	Look.enabled = true
	main.walk_through_portal(Portal.PLAZA)
	t.check(main._veil != null and main._veil.mode == Look.PortalVeil.THROUGH
			and main._veil.at.distance_to(ring.surface.global_position) < 0.01
			and main._veil.at.distance_to(base.door.global_position) > 3.0,
			"into a portal to the plaza, you go through its ring, not the base's door")
	t.check(bool(main._veil._mat.get_shader_parameter("over")), "fading in over the ring's own look")
	t.check(main.base == base and not main._travelling, "still in your base while it plays")
	t.check(main.base_hud.passing, "with no prompt over it")
	main._veil.queue_free()
	main._veil = null
	main.base_hud.passing = false

	# To a world: the same, and the trip goes only once you are through.
	base.open_shared_portal(world.id, spot)
	main._portal_choice = world.id
	main.walk_through_portal(world.id)
	t.check(main._veil != null and main._veil.mode == Look.PortalVeil.THROUGH and not main._travelling and main._portal_choice != "",
			"into a portal to %s, the way in plays before the trip begins" % world.id)
	var waited := 0
	while not main._travelling and waited < 240:
		await t.frames(1)
		waited += 1
	t.check(main._travelling and main._travel_to == world and main.base == null,
			"then the lane to %s takes over as you reach the surface (%d frames)" % [world.id, waited])
	await t._wait_until(func() -> bool: return main.raid != null, 240)
	t.check(main.raid != null and main.raid.world == world, "and you are off to it")
	Look.enabled = was

	# A sign-out that ends through its ring plays the way in; any other does not.
	var gone := [0]
	var go := func() -> void: gone[0] += 1
	t.check(not main._through_sign_out_ring({"outcome": "left", "door": Portal.HOME}, go)
			and not main._through_sign_out_ring({"outcome": "died", "door": Portal.PLAZA}, go)
			and not main._through_sign_out_ring({"outcome": "left", "door": Portal.PLAZA}, go) and gone[0] == 0,
			"a sign-out home, a death, or a ring already gone keeps its beat")
	var out := Portal.new()
	out.destination = Portal.PLAZA
	out.signs_out = true
	main.raid.add_child(out)
	main.raid.portals.append(out)
	out.global_position = main.raid.player.global_position
	t.check(main._through_sign_out_ring({"outcome": "left", "door": Portal.PLAZA}, go) and gone[0] == 1,
			"walking into the ring a sign-out kept open goes on through it")
	# Online the server takes your body as the sign-out ends.
	var eye := Camera3D.new()
	main.raid.add_child(eye)
	eye.global_position = out.global_position + Vector3(0, 1.6, 0)
	eye.make_current()
	main.raid.player.free()
	t.check(main._ring_to(Portal.PLAZA) == out, "the ring is still found once your body has been taken")
	main.queue_free()
	await t.frames(2)
	Profile.reset()
