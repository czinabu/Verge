extends RefCounted
## Under a separate render thread every question put to the renderer waits
## for it. `Look.copy_shader_material` copies a material as `duplicate()`
## does without reading its property list (which asks the renderer for the
## shader's uniforms and their defaults). `-- --groups render_sync` runs
## just these.


static func run(t: Node) -> void:
	print("Render sync: a shader material copied without asking the renderer")
	var shader := Shader.new()
	shader.code = """shader_type spatial;
uniform float extend = 1.0;
uniform vec3 storm_rim : source_color = vec3(1.0);
uniform highp float storm_pop;
	uniform sampler2D grain : filter_linear, repeat_enable;
uniform int steps = 3;
instance uniform float glow = 0.0;
// uniform float commented_out;
void fragment() { ALBEDO = storm_rim * extend; }
"""
	var names: PackedStringArray = Look._uniform_names(shader)
	t.check(Array(names) == ["extend", "storm_rim", "storm_pop", "grain", "steps"],
			"its uniforms are read from the code, instance uniforms left out (%s)" % [names])
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = 2
	mat.set_shader_parameter("extend", 0.4)
	mat.set_shader_parameter("storm_rim", Vector3(0.1, 0.2, 0.3))
	var noise := NoiseTexture2D.new()
	mat.set_shader_parameter("grain", noise)
	mat.set_meta("tech_full", mat)
	var copy: ShaderMaterial = Look.copy_shader_material(mat)
	t.check(copy != mat and copy.shader == shader and copy.render_priority == 2,
			"a new material on the same shader and priority")
	t.check(copy.get_shader_parameter("extend") == 0.4 \
			and copy.get_shader_parameter("storm_rim") == Vector3(0.1, 0.2, 0.3) \
			and copy.get_shader_parameter("grain") == noise,
			"with every parameter set on the original")
	t.check(copy.get_shader_parameter("storm_pop") == null and copy.get_shader_parameter("steps") == null,
			"and the ones never set left to the shader's defaults")
	t.check(copy.get_meta("tech_full") == mat, "and its metadata")
	copy.set_shader_parameter("extend", 0.0)
	t.check(mat.get_shader_parameter("extend") == 0.4, "changing the copy leaves the original")
	shader.code = shader.code.replace("uniform int steps = 3;", "uniform int steps = 3;\nuniform float more = 1.0;")
	t.check(Array(Look._uniform_names(shader)).has("more"), "a shader's changed code is read again")
	# Every shader of the game's: what it includes may declare some too.
	var missed := []
	for file in DirAccess.get_files_at("res://assets/shaders"):
		if not file.ends_with(".gdshader"):
			continue
		var made := load("res://assets/shaders/" + file) as Shader
		var read := Look._uniform_names(made)
		for uniform: Dictionary in made.get_shader_uniform_list():
			if str(uniform["name"]) not in read:
				missed.append("%s of %s" % [uniform["name"], file])
	t.check(missed.is_empty() and Look._uniform_names(load("res://assets/shaders/armor_surface.gdshader")).has("grime"),
			"read so, no shader misses one the renderer knows, those of included files too (%s)" % [missed])
