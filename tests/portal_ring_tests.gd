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
	# The quickest of the launch worlds to raise.
	var world: WorldDef = Worlds.get_world("frostline")
	var spot: Transform3D = base.war_portal_spot()
	var was: bool = Look.enabled

	# To the plaza: through the ring, not the door across the base.
	base.open_shared_portal(Portal.PLAZA, spot)
	var ring: Portal = base.portal
	var sheet := ring.surface.mesh as QuadMesh
	t.check(not ring.surface.visible and sheet.size.is_equal_approx(ring.opening),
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
	# The world goes up under it over as many frames as it needs (`Raid.raise`).
	var give_up := Time.get_ticks_msec() + 60000
	while main.raid == null and Time.get_ticks_msec() < give_up:
		await t.frames(1)
	t.check(main.raid != null and main.raid.world == world, "and you are off to it")
	# Art goes off only once you stand there: a world half built would go on
	# without the props it asks for.
	await t._wait_until(func() -> bool:
		return not Look.is_dressing() and not main._cover.visible and main._veil == null, 3600)
	t.check(not main._cover.visible, "where the lane lets you out once it is dressed")
	Look.enabled = was

	# A sign-out that ends through its ring plays the way in; any other does not.
	var gone := [0]
	var go := func() -> void: gone[0] += 1
	t.check(not main._through_sign_out_ring({"outcome": "left", "door": Portal.HOME}, go)
			and not main._through_sign_out_ring({"outcome": "died", "door": Portal.PLAZA}, go)
			and not main._through_sign_out_ring({"outcome": "left", "door": Portal.PLAZA}, go) and gone[0] == 0,
			"a death, or a sign-out whose ring is gone, has no ring to go through")
	var out := Portal.new()
	out.destination = Portal.PLAZA
	out.signs_out = true
	main.raid.add_child(out)
	main.raid.portals.append(out)
	out.global_position = main.raid.player.global_position
	t.check(main._through_sign_out_ring({"outcome": "left", "door": Portal.PLAZA}, go) and gone[0] == 1,
			"walking into the ring a sign-out kept open goes on through it")
	await _signed_out(t, main)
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


## A sign-out that ends on its countdown goes through a portal too: the ring
## home if you stand before it, else one that opens in front of you.
static func _signed_out(t: Node, main: Node) -> void:
	var raid: Raid = main.raid
	var gone := [0]
	var go := func() -> void: gone[0] += 1
	var left := {"outcome": "left"}
	var kept := raid.portals.duplicate()
	var opened := func() -> Array:
		return raid.portals.filter(func(p: Portal) -> bool: return not p in kept)
	main.sign_out_beat = 0.2
	t.check(main._sign_out_leads(left) == Portal.HOME and main._sign_out_leads({"outcome": "left", "door": Portal.PLAZA}) == Portal.PLAZA,
			"solo a sign-out leads home, or where its door did")

	main._leave_by_portal(left, go)
	t.check(opened.call().is_empty(), "without art no portal opens")
	await t._wait_until(func() -> bool: return gone[0] == 1, 120)
	t.check(gone[0] == 1, "and it goes home after its beat")

	var was: bool = Look.enabled
	Look.enabled = true
	main._leave_by_portal({"outcome": "died", "abandoned": true}, go)
	t.check(opened.call().is_empty(), "an abandoned life gets no portal")
	await t._wait_until(func() -> bool: return gone[0] == 2, 120)

	main._leave_by_portal(left, go)
	var rings: Array = opened.call()
	t.check(rings.size() == 1 and rings[0].destination == Portal.HOME, "signed out, a portal home opens")
	var ring: Portal = rings[0]
	var camera: Camera3D = main.get_viewport().get_camera_3d()
	t.check(main._in_view(ring) and ring.global_position.distance_to(raid.player.global_position) < 4.0, "in front of you")
	t.check(main.controller.input_blocked and gone[0] == 2 and main._veil == null, "and you wait for it")
	await t._wait_until(func() -> bool: return main._veil != null, 240)
	t.check(main._veil != null and main._veil.mode == Look.PortalVeil.THROUGH
			and main._veil.at.distance_to(ring.surface.global_position) < 0.01, "then it takes you through")
	await t._wait_until(func() -> bool: return gone[0] == 3, 240)
	t.check(gone[0] == 3 and main._cover.visible, "and the trip home starts as the lane has the view")

	# The ring home a portal sign-out unfolded: through that one, at once.
	var home := {"outcome": "left", "door": Portal.HOME}
	camera = main.get_viewport().get_camera_3d()
	t.check(main._through_sign_out_ring(home, go) and main._veil != null
			and main._veil.at.distance_to(ring.surface.global_position) < 0.01, "a ring home you stand before is the one you leave by")
	main._veil.free()
	main._veil = null
	ring.usable = false
	t.check(not main._through_sign_out_ring(home, go), "never one that is not your squad's")
	ring.usable = true
	ring.global_position = camera.global_position + camera.global_basis.z * 2.0
	t.check(not main._through_sign_out_ring(home, go), "nor one behind you")
	raid.close_portal(ring)
	Look.enabled = was
