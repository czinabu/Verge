extends RefCounted
## Explosions (`ShotFx.blast`, `ShellView.blast_cloud`): the filmed fireball,
## its smoke and the ground it tears up, at a cost that does not grow with
## how many go off (docs/systems/guns-and-feel.md "Explosions").


static func run(t: Node) -> void:
	var stage := Node3D.new()
	t.add_child(stage)
	ShotFx.blast(stage, Vector3.ZERO, 5.0, Color.ORANGE)
	t.check(stage.get_child_count() == 0, "a headless server draws no blast")
	stage.free()
	_check_sheets(t)
	var was := ShotFx.enabled
	ShotFx.enabled = true
	await _check_blasts(t)
	ShotFx.enabled = was
	_check_cloud(t)


static func _check_sheets(t: Node) -> void:
	for entry: Array in [["burst", 64], ["shell", 64], ["dirt", 32], ["puff", 16]]:
		var sheet := ShotFx.book(entry[0])
		t.check(sheet != null and sheet.get_layers() == int(entry[1]),
				"the %s pictures are %d frames" % [entry[0], entry[1]])
	t.check(ShotFx.book("no_such") == null, "a sheet that is not there is null, not an error")


static func _check_blasts(t: Node) -> void:
	var stage := Node3D.new()
	t.add_child(stage)
	var floor_body := StaticBody3D.new()
	floor_body.set_meta(StruckGround.META, "dirt")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	stage.add_child(floor_body)
	await t.get_tree().physics_frame
	await t.get_tree().physics_frame
	var host := ShotFx.of(stage)
	host.set_process(false)
	var fire: ShotFx.Layer = host._layers["blast"]
	var earth: ShotFx.Layer = host._layers["earth"]
	var smoke: ShotFx.Layer = host._layers["billow"]
	var skirt: ShotFx.Layer = host._layers["skirt"]
	ShotFx.blast(stage, Vector3(0, 0.2, 0), 5.0, Color.ORANGE)
	t.check(fire.count == 1 and smoke.count == host.billows, "a blast is one filmed fireball and its smoke")
	t.check(earth.count == 1 and skirt.count > 4, "on dirt it throws up earth and dust")
	t.check(host._holes.count == 1, "and leaves a scorch")
	fire.write()
	t.check(is_zero_approx(fire.buffer[16]), "the film starts at its first frame")
	fire.step(fire.life[0] * 0.5)
	fire.write()
	t.check(absf(fire.buffer[16] - 0.5) < 0.01, "and is half through at half its life")
	ShotFx.blast(stage, Vector3(0, 12, 0), 5.0, Color.ORANGE)
	t.check(fire.count == 2 and earth.count == 1, "one high in the air tears up no ground")
	var before := smoke.count
	host._has_cam = true
	host._cam = Vector3(0, 1, ShotFx.IMPACT_RANGE + 40.0)
	ShotFx.blast(stage, Vector3(0, 0.2, 0), 5.0, Color.ORANGE)
	t.check(fire.count == 3 and smoke.count == before and earth.count == 1, "far off it is only its fireball")
	host._cam = Vector3(0, 1, ShotFx.GLOW_RANGE + 40.0)
	ShotFx.blast(stage, Vector3(0, 0.2, 0), 5.0, Color.ORANGE)
	t.check(fire.count == 3, "and past where anyone could see it, nothing")
	host._cam = Vector3(0, 1, 10)
	var nodes := host.get_child_count()
	for i in 60:
		ShotFx.blast(stage, Vector3(i % 9, 0.2, 0), 5.0, Color.ORANGE)
	t.check(host.get_child_count() == nodes, "60 blasts make no nodes")
	for key: String in ["blast", "earth", "billow", "skirt"]:
		var layer: ShotFx.Layer = host._layers[key]
		t.check(layer.count <= layer.cap, "the %s layer keeps to its cap" % key)
	host.set_process(true)
	for i in 8:
		for key: String in ["blast", "earth", "billow", "skirt"]:
			var layer: ShotFx.Layer = host._layers[key]
			layer.write()
			layer.step(1.0)
	t.check(fire.count + earth.count + smoke.count + skirt.count == 0, "and eight seconds on they are all gone")
	stage.queue_free()


static func _check_cloud(t: Node) -> void:
	var stage := Node3D.new()
	t.add_child(stage)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var shader := load("res://assets/shaders/shell_smoke.gdshader") as Shader
	var at := Vector3(4, 0, -9)
	var node := ShellView.blast_cloud(stage, at, rng, shader, 1.0, 16.0)
	var cards := node.multimesh.instance_count
	# It was 50 soft puffs, each working out its own noise at every pixel.
	t.check(cards <= 25, "a shell's cloud is one draw of a few cards (%d)" % cards)
	t.check(node.get_meta("mat") is ShaderMaterial, "played by its material's age")
	var big := ShellView.blast_cloud(stage, at, rng, shader, 4.0, 34.0)
	t.check(big.custom_aabb.size.x > node.custom_aabb.size.x * 3.9, "one four times the size is kept in view as widely")
	stage.queue_free()
