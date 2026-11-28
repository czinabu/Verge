extends RefCounted
## The `gate_passage` checks: between places the view is the start screen's
## lane between worlds (`TitleBackdrop`, `GateLook.transit`,
## `Main._fade_travel`), never a dark or flat screen. It is turned toward
## where you are going, says what a slow trip waits for in one small line,
## and jumps and clears onto the place as it stands.
## The test runner finds this file by itself.

const GateLook := preload("res://core/visual/gate_look.gd")


static func run(t: Node) -> void:
	print("Gate passage")
	# The flare over the lane takes the destination's gate colour.
	var mat := GateLook.transit(null)
	t.check(mat.get_shader_parameter("tint") == GateLook.DEFAULT_COLOR, "with no world it flares the plain gate colour")
	for world in Worlds.raid_worlds():
		GateLook.aim_transit(mat, world.planet_type())
		t.check(mat.get_shader_parameter("tint") == GateLook.world_color(world.planet_type()),
				"the flare to %s is its gate's colour" % world.id)

	# The lane is the start screen's, turned toward one world.
	var lane := TitleBackdrop.new()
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
	t.check(shader.get_shader_parameter("tint") == color and main._lane.accent == color,
			"it is the colour of %s's gate" % target.id)
	t.check(float(shader.get_shader_parameter("flare")) > 0.3, "the step in flares")
	t.check(not main._travel_text.visible, "a quick trip says nothing")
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
			"its flare at full, it clears onto the place")
	await t.frames(60)
	t.check(cover.color.a < 0.01 and main.passage_open() >= 0.99 and not cover.visible
			and main._lane.process_mode == Node.PROCESS_MODE_DISABLED
			and main._lane_view.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"then it is gone, neither drawn nor run, and you stand in the place")

	# The next trip home is plain: no world's colours carried over.
	main._show_travel("Going home...")
	await t.frames(2)
	t.check(shader.get_shader_parameter("tint") == GateLook.DEFAULT_COLOR and not main._lane._jumping,
			"a trip to no world is the plain lane, cruising again")
	main.go_home()
	await t.frames(40)
	main.queue_free()
	await t.frames(2)
