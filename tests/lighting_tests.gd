extends RefCounted
## Checks for the lighting pass: the Bounce light setting (only High has
## it, so a laptop's Low keeps its frame) reaching a world's atmosphere,
## and the sky fill carried in every mood.

const GameSettings := preload("res://core/settings/game_settings.gd")


static func run(t: Node) -> void:
	GameSettings.persist = false
	GameSettings.reset()
	var col := GameSettings.GRAPHICS_KEYS.find("bounce_light") + 1
	t.check(col > 0, "Bounce light is one of the rows a graphics pick sets")
	t.check(bool(GameSettings.GRAPHICS[GameSettings.GRAPHICS_HIGH][col]), "High has bounce light")
	for pick: int in [GameSettings.GRAPHICS_MEDIUM, GameSettings.GRAPHICS_LOW, GameSettings.GRAPHICS_LOWEST]:
		t.check(not bool(GameSettings.GRAPHICS[pick][col]),
				"%s has no bounce light" % GameSettings.GRAPHICS[pick][0])

	var holder := WorldEnvironment.new()
	holder.environment = Environment.new()
	GameSettings.set_value("graphics", GameSettings.GRAPHICS_HIGH)
	GameSettings.fit_atmosphere(holder)
	t.check(holder.environment.ssil_enabled, "on High a world's atmosphere bounces light")
	GameSettings.set_value("graphics", GameSettings.GRAPHICS_LOW)
	GameSettings.fit_atmosphere(holder)
	t.check(not holder.environment.ssil_enabled, "on Low it does not")
	holder.free()
	GameSettings.reset()

	var calm := Look.mood_values({})
	t.check(is_equal_approx(float(calm["sky_fill"]), Look.sky_fill), "a mood fills the shade from the sky by default")
	var own := Look.mood_values({"sky_fill": 0.2})
	t.check(is_equal_approx(float(own["sky_fill"]), 0.2), "a world's mood can set its own sky fill")
	var half := Look.blend_moods(calm, own, 0.5)
	t.check(float(half["sky_fill"]) < float(calm["sky_fill"]), "the sky fill blends between moods")
