extends RefCounted
## The `gate_passage` checks: between places the view is the lane between
## worlds (`TitleBackdrop`, `GateLook.transit`, `Main._fade_travel`), never a
## dark or flat screen, and it becomes the lane to where you are going: that
## world's colours, sky, weather and light, with the light at its end
## drawing near. It says what a slow trip waits for in one small line, and
## jumps into the light as the place stands. Trips built in the game itself
## (solo, home) ride it too.
## The test runner finds this file by itself.

const GateLook := preload("res://core/visual/gate_look.gd")


static func run(t: Node) -> void:
	print("Gate passage")
	# The flare over the lane is the destination's own light.
	var mat := GateLook.transit(null)
	t.check(mat.get_shader_parameter("tint") == GateLook.world_light(null), "with no world it flares a warm white")
	var lights := []
	for world in Worlds.raid_worlds():
		GateLook.aim_transit(mat, world.planet_type())
		var light := GateLook.world_light(world.planet_type())
		t.check(mat.get_shader_parameter("tint") == light and maxf(light.r, maxf(light.g, light.b)) > 0.99,
				"the flare to %s is its light, at full brightness" % world.id)
		lights.append(light)

	# Each world's lane is its own: its weather, sky and light.
	var lane := TitleBackdrop.new()
	lane.amber_every = 2
	t.add_child(lane)
	await t.frames(1)
	var kinds := {}
	for world in Worlds.raid_worlds():
		var type := world.planet_type()
		lane.aim(world, GateLook.world_color(type))
		var params := GateLook.window_params(type)
		var expected := int(params["air"]) if int(params["air"]) != 0 else int(params["storm"])
		t.check(lane.weather_kind == expected and (expected == 0 or lane.get_node_or_null("Weather") != null)
				and (expected == 0) == lane._motes.visible,
				"the lane to %s carries its weather (kind %d) in place of the start screen's dust" % [world.id, expected])
		var zenith: Color = params["zenith"]
		t.check(lane._env.background_color.is_equal_approx(Color(zenith.r, zenith.g, zenith.b) * 0.16)
				and lane.end_light == GateLook.world_light(type),
				"its dark is %s's sky and its light %s's" % [world.id, world.id])
		var end := lane.get_node_or_null("EndLight")
		t.check(end != null and end.get_node_or_null("Glimpse") != null and end.get_node_or_null("Light") != null,
				"at its end, a light with a window onto %s in it" % world.id)
		kinds[expected] = true
	t.check(kinds.size() >= 4, "the worlds' lanes differ in their weather: %s" % str(kinds.keys()))
	var end_now: Node3D = lane.get_node("EndLight")
	var far := end_now.position.z
	await t.frames(60)
	t.check(end_now.position.z > far + 20.0, "the light draws nearer as the trip runs")
	lane.jump_time = 0.1
	await lane.jump()
	await t.frames(1)
	t.check(end_now.position.z > -2.0, "and the jump throws you into it")
	t.check(lane.bed_count() == 0 or DisplayServer.get_name() != "headless", "headless, the lane makes no sound")
	lane.hush()
	t.check(lane.bed_count() == 0, "hushed, it is silent")
	lane.cruise()
	lane.aim(null, TitleBackdrop.AMBER)
	t.check(lane.get_node_or_null("EndLight") == null and lane.weather_kind == 0 and lane._motes.visible
			and lane._env.background_color == TitleBackdrop.VOID, "aimed at no world, it is the start screen's lane again")
	lane.queue_free()

	t.check(lane.get_node_or_null("Tunnel") == null, "the start screen's lane stays open")

	# The lane is the start screen's, turned toward one world.
	lane = TitleBackdrop.new()
	lane.amber_every = 2
	t.add_child(lane)
	await t.frames(1)
	var target: WorldDef = Worlds.raid_worlds()[0]
	var color := GateLook.world_color(target.planet_type())
	lane.aim(target, color)
	var gates := lane.get_children().filter(func(n: Node) -> bool: return n.has_node("Sign"))
	var signs := gates.map(func(g: Node) -> String: return (g.get_node("Sign") as Label3D).text) \
			.filter(func(text: String) -> bool: return text != "")
	t.check(not signs.is_empty() and signs.all(func(text: String) -> bool: return text == target.display_name.to_upper()),
			"heading to %s, its name is the only one on the lane's signs" % target.id)
	t.check(lane._accent_mats.size() == lane.gate_count / 2
			and lane._accent_mats.all(func(m: StandardMaterial3D) -> bool:
				return m.albedo_color.is_equal_approx(Color(color.r * 1.9, color.g * 1.9, color.b * 1.9, 1.0))),
			"every other gate glows in %s's colour" % target.id)
	lane.jump_time = 0.05
	await lane.jump()
	lane.cruise()
	t.check(lane.speed == lane.cruise_speed and lane.jump_amount == 0.0, "after a jump the lane cruises again for the next trip")
	lane.queue_free()

	# In the game: the passage covers the trip from the first frame.
	Profile.reset()
	Profile.welcome_granted = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	t.add_child(main)
	await t.frames(20)
	main.travel_quiet = 0.3
	main._show_travel("Travelling to %s..." % target.display_name, target)
	await t.frames(2)
	var cover: ColorRect = main._cover
	var shader := cover.material as ShaderMaterial
	t.check(cover.color.a >= 0.99 and cover.visible and shader != null, "stepping in, the lane fills the view at once")
	t.check(main._lane.process_mode != Node.PROCESS_MODE_DISABLED
			and main._lane_view.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "and runs, drawn for the view")
	t.check(shader.get_shader_parameter("tint") == GateLook.world_light(target.planet_type()) and main._lane.accent == color
			and main._lane.get_node_or_null("EndLight") != null,
			"it is the lane to %s, its light at the end" % target.id)
	t.check(float(shader.get_shader_parameter("flare")) > 0.3, "the step in flares")
	t.check(not main._travel_text.visible, "a quick trip says nothing")
	t.check(main._lane.enclosed and main._lane.get_node_or_null("Tunnel") != null
			and main._lane.get_node_or_null("EndLight/Rim") != null,
			"it is a closed tunnel, with a lit rim round the way out at its end")
	var tunnel_mat := (main._lane.get_node("Tunnel") as MeshInstance3D).material_override as ShaderMaterial
	t.check(Color(tunnel_mat.get_shader_parameter("tint")).is_equal_approx(Color(color.r, color.g, color.b)),
			"its walls carry %s's light" % target.id)
	await t.frames(30)
	t.check(float(shader.get_shader_parameter("flare")) < 0.1 and cover.color.a >= 0.99,
			"then the lane runs on, never fading to a flat screen while waiting")
	t.check(main._travel_text.visible and main._travel_text.text == ("Travelling to %s..." % target.display_name).to_upper(),
			"a slow trip says what it waits for in a line: %s" % main._travel_text.text)

	# The place stands: the lane jumps, flares and clears onto the world.
	main.go_home()
	await t.frames(3)
	t.check(main._lane._jumping and cover.color.a >= 0.99 and not main._travel_text.visible,
			"arriving, the lane jumps as Start does, and the line goes")
	await t.frames(int((main.arrival_hold + 0.15) * 60.0))
	t.check(main.passage_open() > 0.0 and main.passage_open() < 1.0 and float(shader.get_shader_parameter("flare")) > 0.9,
			"the light swallows the view, and clears onto the place")
	await t.frames(60)
	t.check(cover.color.a < 0.01 and main.passage_open() >= 0.99 and not cover.visible
			and main._lane.process_mode == Node.PROCESS_MODE_DISABLED
			and main._lane_view.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"then it is gone, neither drawn nor run, and you stand in the place")

	# The next trip home is plain: no world's colours carried over.
	main._show_travel("Going home...")
	await t.frames(2)
	t.check(shader.get_shader_parameter("tint") == GateLook.world_light(null) and not main._lane._jumping
			and main._lane.weather_kind == 0, "a trip to no world is the plain lane, cruising again")
	main.go_home()
	await t.frames(70)

	# Trips built here ride the lane too: a portal out of the base solo,
	# and home again from the world.
	var world: WorldDef = Worlds.raid_worlds()[0]
	main.go_through_portal(world.id)
	await t.frames(2)
	t.check(main._travelling and main.raid == null and main._travel_to == world,
			"through a portal solo, the lane to %s runs before the world is built" % world.id)
	# It goes up over as many frames as it needs, partly on other cores
	# (`Raid.raise`), so what is waited for is the world itself.
	var give_up := Time.get_ticks_msec() + 60000
	while (main.raid == null or main._travelling) and Time.get_ticks_msec() < give_up:
		await t.frames(1)
	t.check(main.raid != null and not main._travelling, "then the world is built under it and the lane clears onto it")
	await t.frames(80)
	main._show_hub({})
	await t.frames(2)
	t.check(main._travelling and main.raid == null and main.base == null and main._travel_to == null,
			"going home, the lane runs before the base is built")
	await t.frames(int(main.quick_trip * 60.0) + 10)
	t.check(main.base != null and not main._travelling, "then you are home")
	await t.frames(70)
	main.queue_free()
	await t.frames(2)
