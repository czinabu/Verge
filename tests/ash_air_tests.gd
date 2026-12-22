extends RefCounted
## Ashfront's air after Caleb's playtest shots: a haze that keeps the far
## walls and the city as shapes (not flat pale cutouts), a skyline whose
## foot is never clearer than the land in front of it, soft smoke cards,
## ash that keeps off the lens, and a rim of the haze's light on figures.
## Check the look itself with `visual_check.tscn -- <dir> --ash-air-only`.


static func run(t: Node) -> void:
	var ash := PlanetTypes.get_type("ashland")
	var calm := Look.mood_values(ash.calm)
	var fog: Color = calm.fog_color
	t.check(fog.get_luminance() < 0.34 and fog.r > fog.g and fog.g > fog.b,
			"the Ashland's haze is a lit smoke orange, not a pale tan (%s)" % fog)
	t.check(fog.s >= 0.5 and float(calm.saturation) >= 0.8 and Color(ash.smoke.colour).s >= 0.4,
			"and it carries colour, never a neutral grey: haze, smoke and the picture saturated")
	t.check(float(ash.calm.get("sun_scatter", 0.0)) <= 0.25,
			"and the low sun only warms it a little toward it")
	# The rim stands about 330 m out from the middle of the field.
	var at_rim := Look.fog_amount_at(330.0, 60.0, calm.fog_density, calm.fog_depth_begin, calm.fog_depth_end,
			calm.fog_depth_curve, true, 0.0, 0.0)
	var at_30 := Look.fog_amount_at(30.0, 2.0, calm.fog_density, calm.fog_depth_begin, calm.fog_depth_end,
			calm.fog_depth_curve, true, 0.0, 0.0)
	# Caleb picked the thickest smoke (2026-12-22): the rim is deep in it, but
	# the density cap still leaves it a shape and the ships and skyline dark.
	t.check(at_rim < 0.78 and at_rim > 0.6 and at_30 < 0.01,
			"the rim keeps its shape in the haze (%.2f fog) and a fight at 30 m is clear" % at_rim)
	var foot := Look.skyline_foot_haze(calm)
	t.check(foot >= at_rim and foot <= Look.skyline_foot_max,
			"the skyline's foot is as deep in the haze as the rim in front of it (%.2f)" % foot)
	var thick := Look.mood_values({"fog_density": 0.8, "fog_depth_begin": 30.0, "fog_depth_end": 180.0,
			"fog_depth_curve": 0.75})
	t.check(Look.skyline_foot_haze(thick) >= foot - 0.001, "and no clearer when war closes the horizon in")
	var at_50 := Look.fog_amount_at(50.0, 2.0, calm.fog_density, calm.fog_depth_begin, calm.fog_depth_end,
			calm.fog_depth_curve, true, 0.0, 0.0)
	t.check(at_50 < 0.3, "and a figure at 50 m still stands out of the smoke (%.2f fog)" % at_50)
	t.check(float(ash.smoke.get("sun", 1.0)) <= 1.5 and float(ash.smoke.get("scatter", 0.0)) <= 0.4,
			"the ground smoke is lit gently, so it is no pale band along the horizon")
	var shafts: GDScript = load("res://worlds/ashfront/sunshafts.gd")
	t.check(float(shafts.call("strength", 1.0, 0.0)) <= 0.15,
			"all-out war closes the sky: sun shafts all but gone, no pale streaks")
	# A rim of the haze's light round figures, only where a mood asks.
	t.check(float(calm.actor_rim) > 0.0 and is_zero_approx(float(Look.mood_values({}).actor_rim)),
			"Ashland figures take a rim of the haze's light; other moods none unless they ask")
	# Smoke cards: a fine, eased puff, never the small dot magnified.
	var puff := Look.smoke_puff()
	t.check(puff.width >= 128 and puff == Look.smoke_puff(), "smoke cards share one fine soft puff")
	var card := Look.smoke_card()
	t.check(card.vertex_color_is_srgb and card.albedo_texture == puff
			and card.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA,
			"a smoke card reads its ramp as the colours written (dark smoke, not pale) and clears the lens")
	# The air at the camera keeps off the lens, and the near flakes are ash,
	# not snow: small, grey and fewer.
	var was := Look.enabled
	Look.enabled = true
	var holder := Node3D.new()
	t.add_child(holder)
	for kind: String in ["flakes", "ash", "sparks"]:
		Look.weather(holder, kind, 14.0, 10.0)
		var near := holder.get_node_or_null("Weather") as GPUParticles3D
		var draw: StandardMaterial3D = null
		if near != null:
			draw = (near.draw_pass_1 as QuadMesh).material as StandardMaterial3D
		t.check(draw != null and draw.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
				and draw.distance_fade_min_distance >= 0.5
				and draw.distance_fade_max_distance > draw.distance_fade_min_distance,
				"%s fade out right in front of the camera" % kind)
		if kind == "flakes" and near != null:
			var size := (near.draw_pass_1 as QuadMesh).size.x
			var colour := (near.process_material as ParticleProcessMaterial).color
			t.check(size <= 0.1 and colour.get_luminance() < 0.4 and near.amount <= 1200
					and draw.distance_fade_min_distance >= 1.0,
					"the near flakes are small grey ash, fewer, and clear of the lens past arm's reach")
		if near != null:
			near.free()
	holder.free()
	Look.enabled = was
