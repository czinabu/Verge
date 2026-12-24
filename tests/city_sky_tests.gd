extends RefCounted
## The sky over a lit city (`city_sky.gdshader`) and the Concourse under it:
## the pieces that must agree for it to read as one place. Check the look with
## `visual_check.tscn -- <dir> --concourse-sky-only`.

const SHADERS := "res://assets/shaders/"


static func run(t: Node) -> void:
	print("City sky")
	var source := FileAccess.get_file_as_string(SHADERS + "city_sky.gdshader")
	for key: String in ["tint", "energy", "saturation", "haze_color", "haze_height"]:
		t.check(_colour_line(source, key) != "", "a mood can still grade the city sky (%s)" % key)
	t.check(not _code(source).contains("TIME"), "it stands still, so the light map is not redrawn every frame")
	var tower := FileAccess.get_file_as_string(SHADERS + "skyscraper.gdshader")
	var city := FileAccess.get_file_as_string(SHADERS + "megacity.gdshader")
	for file: String in ["megacity", "holo_sign", "sky_traffic"]:
		var other := FileAccess.get_file_as_string(SHADERS + file + ".gdshader")
		t.check(_colour(other, "haze").is_equal_approx(_colour(tower, "haze")), "%s fades into the towers' haze" % file)
	t.check(_colour(city, "haze_low").is_equal_approx(_colour(tower, "haze_low")), "near and far towers stand in one low haze")
	await _test_map(t, _colour(city, "haze_low"))


static func _test_map(t: Node, low: Color) -> void:
	var was_on: bool = Look.enabled
	Look.enabled = true
	var map: Node3D = Worlds.social_world().create_map()
	t.add_child(map)
	await t.frames(3)
	var air := map.find_child("Atmosphere", true, false) as WorldEnvironment
	var sky := air.environment.sky.sky_material as ShaderMaterial
	t.check(sky.shader.resource_path.ends_with("city_sky.gdshader") and sky.get_shader_parameter("clouds") is Texture2D,
			"the Concourse wears the city sky, with its clouds")
	t.check((sky.get_shader_parameter("haze_color") as Color).is_equal_approx(low),
			"the sky ends in the haze the canyon floor does, so no edge shows")
	var moon: Vector3 = (sky.get_shader_parameter("moon_dir") as Vector3).normalized()
	var light := map.find_child("Sun", true, false) as DirectionalLight3D
	t.check(light.global_basis.z.dot(moon) > 0.99, "the light falls from where the moon hangs")
	map.queue_free()
	Look.enabled = was_on
	await t.frames(2)


## The shader without its comments.
static func _code(source: String) -> String:
	var out := ""
	for line in source.split("\n"):
		out += line.get_slice("//", 0) + "\n"
	return out


static func _colour_line(source: String, key: String) -> String:
	for line in source.split("\n"):
		if line.begins_with("uniform") and line.contains(" %s " % key):
			return line
	return ""


static func _colour(source: String, key: String) -> Color:
	var parts := _colour_line(source, key).get_slice("= vec4(", 1).split_floats(",")
	return Color(parts[0], parts[1], parts[2]) if parts.size() >= 3 else Color.BLACK
