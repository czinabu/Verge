extends RefCounted
## Checks for Meridian's street race night: the Salt Flat's light cycle
## (`PlanetType.cycle`, `Planet.cycle_at`, `Planet.SkyCycle`), the lights
## that come on with it (`Look.set_night`), and Coilrun's road lamps and lit
## signs (`lamp_spots`, `sign_spots`): placed the same on every machine,
## solid, and clear of the road.


static func run(t: Node) -> void:
	print("Meridian night: light cycle, night lights, road lamps and signs")
	_check_cycle(t)
	_check_night_lights(t)
	await _check_street(t)


static func _check_cycle(t: Node) -> void:
	var type := PlanetTypes.get_type("saltflat")
	var cycle := type.cycle
	var phases: Array = cycle.get("phases", [])
	t.check(phases.size() == 4, "the Salt Flat turns through four phases")
	var period := float(cycle.period)
	var legs := (phases.size() - 1) * 2
	var leg := period / legs
	t.check(Planet.cycle_at(cycle, 0.0) == Vector3(0, 1, 0), "the cycle starts resting on the type's own light")
	t.check(Planet.cycle_at(cycle, leg * 0.2) == Vector3(0, 1, 0), "it rests for its hold before it moves")
	var mid := Planet.cycle_at(cycle, leg * 0.75)
	t.check(mid.x == 0 and mid.y == 1 and mid.z > 0.0 and mid.z < 1.0, "then blends toward the next phase")
	t.check(Planet.cycle_at(cycle, leg * 3.0 + 1.0) == Vector3(3, 2, 0), "at the far end it turns back")
	var late := Planet.cycle_at(cycle, period - 0.5)
	t.check(late.x == 1 and late.y == 0 and late.z > 0.99, "and comes home to the first phase")
	t.check(Planet.cycle_at(cycle, period + leg * 0.75) == mid, "the cycle repeats every period")
	t.check(is_zero_approx(Planet.cycle_night(cycle, 0.0)) and is_equal_approx(Planet.cycle_night(cycle, leg * 3.0 + 1.0), 1.0),
			"day has the lamps off and the far phase has them full on")
	var rising := true
	var last := -1.0
	for k in 31:
		var night := Planet.cycle_night(cycle, leg * 3.0 * k / 30.0)
		rising = rising and night >= last - 0.0001
		last = night
	t.check(rising, "the night only deepens on the way out")
	# Every key a phase sets is one the sky or the mood knows.
	var uniforms := {}
	for u: Dictionary in Planet.SKY_SHADER.get_shader_uniform_list():
		uniforms[u.name] = true
	var mood_keys := Look.mood_values({})
	var known := true
	for phase: Dictionary in phases:
		for key: String in phase.get("sky", {}):
			known = known and uniforms.has(key)
		for key: String in phase.get("calm", {}):
			known = known and (mood_keys.has(key) or key == "sun_angles")
	t.check(known, "every phase sets only sky uniforms and mood keys")


static func _check_night_lights(t: Node) -> void:
	var was_on: bool = Look.enabled
	var was_night: float = Look.night
	Look.enabled = true
	var lamp := OmniLight3D.new()
	lamp.set_meta(Look.NIGHT_ENERGY, 4.0)
	lamp.add_to_group(Look.NIGHT_GROUP)
	t.add_child(lamp)
	var glow := Look.night_glow(Color(1, 0.2, 0.6), 5.0, 0.2)
	Look.set_night(0.5)
	t.check(is_equal_approx(lamp.light_energy, 2.0) and lamp.visible, "a night light shines as dark as it is")
	t.check(is_equal_approx(glow.emission_energy_multiplier, 5.0 * 0.6), "a night glow brightens with the dark")
	Look.set_night(0.0)
	t.check(not lamp.visible and is_equal_approx(glow.emission_energy_multiplier, 1.0),
			"by day the light is off and the glow keeps its day share")
	# A headlight shines by day too, and brighter and further at night.
	var beam := SpotLight3D.new()
	beam.set_meta(Look.NIGHT_DAY, 6.0)
	beam.set_meta(Look.NIGHT_ENERGY, 18.0)
	beam.set_meta(Look.NIGHT_RANGE, Vector2(26.0, 55.0))
	beam.add_to_group(Look.NIGHT_GROUP)
	t.add_child(beam)
	Look.set_night(0.0)
	var by_day := beam.visible and is_equal_approx(beam.light_energy, 6.0) and is_equal_approx(beam.spot_range, 26.0)
	Look.set_night(1.0)
	t.check(by_day and is_equal_approx(beam.light_energy, 18.0) and is_equal_approx(beam.spot_range, 55.0),
			"a headlight shines by day and brighter and further at night")
	beam.free()
	lamp.free()
	Look.enabled = was_on
	Look.set_night(was_night)
	var sign := Look.neon_sign("TEST", Color.CYAN, 6.0)
	t.check(was_on or sign == null, "a sign is view only: none on a headless machine")
	if sign != null:
		sign.free()


static func _check_street(t: Node) -> void:
	var world: WorldDef = Worlds.get_world("meridian")
	var map: Node3D = world.create_map()
	t.add_child(map)
	var again: Node3D = world.create_map()
	t.add_child(again)
	var lamps: Array = map.call("lamp_spots")
	var signs: Array = map.call("sign_spots")
	t.check(lamps.size() >= 35, "Coilrun is lined with road lamps (%d)" % lamps.size())
	t.check(signs.size() >= 16, "and lit signs and boards stand back from it (%d)" % signs.size())
	t.check(lamps == again.call("lamp_spots") and str(signs) == str(again.call("sign_spots")),
			"every machine stands them in the same places")
	var track: RaceTrack = map.call("race_track")
	var clear := true
	for spot: Transform3D in lamps:
		clear = clear and track.offset(spot.origin, track.locate(spot.origin)) > track.width * 0.5 + 1.0
	for sign: Dictionary in signs:
		var basis := Basis(Vector3.UP, float(sign.yaw))
		for x: float in sign.posts:
			var foot: Vector3 = (sign.at as Vector3) + basis * Vector3(x, 0, 0.3)
			clear = clear and track.offset(foot, track.locate(foot)) > track.width * 0.5 + 3.0
	t.check(clear, "no lamp or sign post stands on the road")
	# Each lamp and post is solid, on the server too.
	await t.frames(3)
	var space := map.get_world_3d().direct_space_state
	var solid := true
	for spot: Transform3D in lamps:
		var query := PhysicsPointQueryParameters3D.new()
		query.position = spot.origin + spot.basis * Vector3(0, 2.0, -0.087 * 10.0)
		query.collision_mask = Actor.LAYER_WORLD
		solid = solid and not space.intersect_point(query, 1).is_empty()
	t.check(solid, "every road lamp's pole is solid")
	t.check(map.get_node_or_null("SkyCycle") == null or Look.enabled, "the light cycle is view only")
	map.queue_free()
	again.queue_free()
