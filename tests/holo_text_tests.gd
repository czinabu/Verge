extends RefCounted
## Floating world text is one hologram look (`HoloText`), put on by `Look`
## as each `Label3D` enters the tree: bright steady words with a dark
## outline, and a projected plate behind words that float.


static func run(t: Node) -> void:
	print("Hologram text")
	_colours(t)
	await _dressed_by_look(t)


## Plain words take the systems cyan; coloured words keep their hue.
static func _colours(t: Node) -> void:
	var white := HoloText.holo_color(Color(0.92, 0.97, 1.0, 0.92))
	t.check(white.b > white.r and white.g > white.r, "white words turn the systems cyan")
	t.check(is_equal_approx(white.a, 0.92), "and keep their own alpha")
	var amber := HoloText.holo_color(Color(1.0, 0.7, 0.25))
	t.check(absf(amber.h - Color(1.0, 0.7, 0.25).h) < 0.01, "coloured words keep their hue")
	t.check(amber.r > 1.0, "and are bright enough for the glow to catch")


static func _dressed_by_look(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var root := Node3D.new()
	t.add_child(root)
	var sign := _label(root, "THE PIT", BaseMaterial3D.BILLBOARD_ENABLED)
	var wall := _label(root, "On a wall", BaseMaterial3D.BILLBOARD_DISABLED)
	var asked := _label(root, "CHECKPOINT 1 / 4", BaseMaterial3D.BILLBOARD_DISABLED)
	asked.set_meta("holo_plate", true)
	var watch := _label(root, "AMMO", BaseMaterial3D.BILLBOARD_ENABLED)
	watch.set_meta("holo", false)
	var pinned := _label(root, "PING", BaseMaterial3D.BILLBOARD_ENABLED)
	pinned.fixed_size = true
	await t.frames(3)
	t.check(sign.has_node(HoloText.PLATE_NAME), "floating words get a projected plate")
	t.check(sign.outline_size > 0 and sign.outline_modulate.v < 0.2, "and a dark outline to read against the sky")
	t.check(not wall.has_node(HoloText.PLATE_NAME) and wall.has_meta("holo_dressed"),
			"words on a wall get the hologram words, no plate")
	t.check(asked.has_node(HoloText.PLATE_NAME), "a fixed sign that floats can ask for the plate")
	t.check(not watch.has_meta("holo_dressed") and watch.modulate == Color.WHITE, "opted-out text keeps its own look")
	t.check(pinned.has_meta("holo_dressed") and not pinned.has_node(HoloText.PLATE_NAME),
			"screen-sized markers get the words but no plate")
	var plate := sign.get_node(HoloText.PLATE_NAME) as MeshInstance3D
	var before := (plate.mesh as QuadMesh).size
	t.check(before.x > HoloText.words_size(sign).x, "the plate is wider than its words")
	t.check(plate.material_override == (_label_plate(sign, root)), "plates alike share one material")
	# A plate that turns to face you keeps its node's scale, as its words do:
	# under a shrunk miniature (the base's plan table) it must shrink too.
	for mode: int in [BaseMaterial3D.BILLBOARD_ENABLED, BaseMaterial3D.BILLBOARD_FIXED_Y]:
		var code := (HoloText._material(mode, false, false).shader as Shader).code
		t.check(code.contains("length(MODEL_MATRIX[0].xyz)"), "a billboard plate keeps its scale (mode %d)" % mode)
	sign.text = "THE PIT  ·  BOUT 12 STARTS IN 0:30"
	await t.frames(Look.holo_refits_per_frame + 8)
	t.check((plate.mesh as QuadMesh).size.x > before.x + 0.5, "the plate follows its words when they change")
	root.queue_free()
	await t.frames(2)
	Look.enabled = was


## The plate of another billboard label like `like`, made under `root`.
static func _label_plate(like: Label3D, root: Node3D) -> Material:
	var other := Label3D.new()
	other.billboard = like.billboard
	other.text = "x"
	root.add_child(other)
	HoloText.dress(other, true)
	return (other.get_node(HoloText.PLATE_NAME) as MeshInstance3D).material_override


static func _label(root: Node3D, text: String, billboard: int) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = billboard
	label.font_size = 64
	label.pixel_size = 0.01
	root.add_child(label)
	return label
