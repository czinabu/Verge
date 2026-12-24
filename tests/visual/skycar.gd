extends RefCounted
## `--skycar-only`: a flying car of the Concourse alone, up close, in a few
## seconds: from ahead, the side, behind, over and under it, and its light
## version. It flies a wide ring, so `skycar.gdshader` draws it as it does in
## the traffic. `--craft 2` shoots another of them (the numbers in
## `skycraft.gd`), from further off. For the cars on their roads see `--traffic-only`.

const SKYCAR := preload("res://worlds/plaza/skycar.gd")
const SKYCRAFT := preload("res://worlds/plaza/skycraft.gd")
const SHADER := preload("res://assets/shaders/skycar.gdshader")
const GLOW := preload("res://assets/shaders/skycar_glow.gdshader")
## Name, eye and aim in the car's own space (+Z its nose), field of view.
const VIEWS := [
	["1_front", Vector3(3.6, 1.7, 5.4), Vector3(0, 0.45, 0.2), 38.0],
	["2_side", Vector3(7.5, 1.0, 0.0), Vector3(0, 0.55, 0), 42.0],
	["3_rear", Vector3(-3.4, 2.2, -5.6), Vector3(0, 0.5, -0.2), 38.0],
	["4_over", Vector3(4.0, 6.5, 2.0), Vector3(0, 0.5, 0), 40.0],
	["5_under", Vector3(3.0, -4.5, 3.6), Vector3(0, 0.4, 0), 44.0],
	["6_light", Vector3(3.6, 1.7, 5.4), Vector3(0, 0.45, 0.2), 38.0],
]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var which := int(args[args.find("--craft") + 1]) if "--craft" in args else 0
	var maker := func() -> RefCounted: return SKYCRAFT.new(which) if which > 0 else SKYCAR.new()
	# How much bigger than the car it is.
	var far := 1.0
	if which > 0:
		far = SKYCRAFT.CRAFT[which].length / 5.4 * 0.9
	var world := Node3D.new()
	v.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.36, 0.26, 0.46)
	environment.environment.glow_enabled = true
	world.add_child(environment)
	var ring := Image.create_empty(256, 1, false, Image.FORMAT_RGBAF)
	for i in 256:
		var a := TAU * i / 256.0
		ring.set_pixel(i, 0, Color(sin(a) * 2000.0, 0, 2000.0 - cos(a) * 2000.0, TAU * 2000.0))
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	var car := MultiMeshInstance3D.new()
	car.multimesh = MultiMesh.new()
	car.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	car.multimesh.use_colors = true
	car.multimesh.use_custom_data = true
	car.multimesh.mesh = maker.call().build()
	car.multimesh.instance_count = 1
	car.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	car.multimesh.set_instance_color(0, Color(0.42, 0.08, 0.09))
	car.multimesh.set_instance_custom_data(0, Color(0, 0, 0, 1))
	car.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100))
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHADER.code.replace("TIME", "0.0")
	mat.set_shader_parameter("routes", ImageTexture.create_from_image(ring))
	mat.set_shader_parameter("swap", 1000.0)
	mat.set_shader_parameter("craft", which)
	mat.set_shader_parameter("cab", SKYCRAFT.cab(which))
	mat.set_shader_parameter("railed", which >= SKYCRAFT.TRAIN)
	car.material_override = mat
	world.add_child(car)
	var glow := car.duplicate() as MultiMeshInstance3D
	glow.multimesh = car.multimesh.duplicate()
	glow.multimesh.mesh = maker.call().glow()
	glow.material_override = mat.duplicate()
	glow.material_override.shader = Shader.new()
	glow.material_override.shader.code = GLOW.code.replace("TIME", "0.0")
	world.add_child(glow)
	# Its nose is along +X, its left -Z.
	var place := Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0))
	for view: Array in VIEWS:
		if view[0] == "6_light":
			car.multimesh.mesh = maker.call().build(true)
		camera.fov = view[3]
		camera.look_at_from_position(place * (view[1] * far) + Vector3(0, far * 0.5 - 1.0, 0), place * (view[2] * far) + Vector3(0, far * 0.5 - 1.0, 0))
		await v._settle(3)
		await v._shot(out_dir.path_join("skycar_%s%s.png" % ["craft%d_" % which if which > 0 else "", view[0]]))
	world.queue_free()
	await v._settle(2)
