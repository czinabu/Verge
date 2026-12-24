class_name LoreView
extends RefCounted
## How something left to read looks (`LoreObject`, docs/systems/lore.md):
## the thing itself fixed to a leaning steel stake, and on top a small blue
## lamp that blinks until you have read it, so it can be picked out from
## across a street but never from across the map. Built once as the object
## enters the tree (`Look`), never on a headless server. Still pieces, merged
## to one mesh a material, with no shadow, no light and no script a frame.

## How far off (m) the stake is drawn, and its lamp while it is lit.
const SEEN := 45.0
const LAMP_SEEN := 80.0
const STEEL := Color(0.2, 0.2, 0.21)
const BRASS := Color(0.5, 0.35, 0.14)
const PAPER := Color(0.6, 0.55, 0.44)
const CASE := Color(0.19, 0.22, 0.15)
const LAMP := Color(0.3, 0.8, 1.0)
const LAMP_SHADER := "shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 tint : source_color;
void fragment() {
	float beat = fract(TIME * 0.55);
	float on = smoothstep(0.0, 0.08, beat) * (1.0 - smoothstep(0.3, 0.6, beat));
	ALBEDO = tint * mix(0.25, 3.0, on);
}"

static var _lamp_lit: ShaderMaterial
static var _lamp_out: StandardMaterial3D


static func dress(object: LoreObject) -> void:
	if object.has_node("Stake"):
		return
	var kind := str(object.note().get("kind", "plate"))
	var stake := Node3D.new()
	stake.name = "Stake"
	var steel := _metal(STEEL)
	# Driven well into the ground, so it stands on a slope too.
	_box(stake, Vector3(0.05, 1.7, 0.05), Vector3(0, 0.5, -0.05), steel)
	match kind:
		"plate":
			_board(stake, Vector2(0.5, 0.34), steel, _metal(STEEL.lightened(0.25)))
		"dispatch":
			_board(stake, Vector2(0.42, 0.3), steel, _metal(BRASS))
		"page":
			_board(stake, Vector2(0.36, 0.46), steel, _plain(PAPER))
			_box(stake, Vector3(0.14, 0.035, 0.03), _on_board(Vector2(0, 0.2), 0.02), steel, _tilt())
		"tags":
			# Two tags on a chain over a short arm.
			_box(stake, Vector3(0.24, 0.03, 0.03), Vector3(0, 1.22, 0.0), steel)
			var tag := _metal(STEEL.lightened(0.3))
			for side: float in [-1.0, 1.0]:
				var turn := Basis(Vector3.FORWARD, side * 0.12)
				_box(stake, Vector3(0.008, 0.2, 0.008), Vector3(side * 0.06, 1.12, 0.02), steel, turn)
				_box(stake, Vector3(0.09, 0.15, 0.01), Vector3(side * 0.07, 0.96, 0.02), tag, turn)
		"radio":
			var case := _metal(CASE)
			_box(stake, Vector3(0.36, 0.26, 0.16), Vector3(0, 0.98, 0.05), case)
			_box(stake, Vector3(0.15, 0.17, 0.015), Vector3(-0.08, 0.98, 0.135), steel)
			for y: float in [0.92, 0.99, 1.06]:
				_box(stake, Vector3(0.1, 0.035, 0.02), Vector3(0.1, y, 0.135), _plain(PAPER.darkened(0.3)))
			_box(stake, Vector3(0.012, 0.5, 0.012), Vector3(0.15, 1.35, 0.0), steel, Basis(Vector3.FORWARD, 0.15))
	Look.merge_pieces(stake)
	for mesh: MeshInstance3D in stake.find_children("*", "MeshInstance3D", true, false):
		_far(mesh, SEEN)
	object.add_child(stake)
	if kind in ["plate", "dispatch", "page"]:
		_letter(stake, str(object.note().get("title", "")), kind)
	var lamp := MeshInstance3D.new()
	lamp.name = "Lamp"
	var bulb := SphereMesh.new()
	bulb.radius = 0.035
	bulb.height = 0.08
	bulb.radial_segments = 10
	bulb.rings = 5
	lamp.mesh = bulb
	lamp.position = Vector3(0, 1.38, -0.05)
	_far(lamp, LAMP_SEEN)
	object.add_child(lamp)
	if _lamp_lit == null:
		_lamp_lit = ShaderMaterial.new()
		_lamp_lit.shader = Shader.new()
		_lamp_lit.shader.code = LAMP_SHADER
		_lamp_lit.set_shader_parameter("tint", LAMP)
		_lamp_out = _plain(LAMP.darkened(0.8))
	lamp.material_override = _lamp_out if object.id in Profile.lore_found else _lamp_lit


static func put_out(object: LoreObject) -> void:
	var lamp := object.get_node_or_null("Lamp") as MeshInstance3D
	if lamp != null:
		lamp.material_override = _lamp_out


## A backing plate tipped back to be read from standing, and its face.
static func _board(stake: Node3D, size: Vector2, back: Material, face: Material) -> void:
	_box(stake, Vector3(size.x, size.y, 0.02), _on_board(Vector2.ZERO, 0.0), back, _tilt())
	_box(stake, Vector3(size.x - 0.04, size.y - 0.04, 0.012), _on_board(Vector2.ZERO, 0.014), face, _tilt())


static func _tilt() -> Basis:
	return Basis(Vector3.RIGHT, -0.35)


## A point on the board: across and up it, and `out` from its middle plane.
static func _on_board(at: Vector2, out: float) -> Vector3:
	return Vector3(0, 1.08, 0.02) + _tilt() * Vector3(at.x, at.y, out)


## The note's title, stamped or written on the board's face.
static func _letter(stake: Node3D, title: String, kind: String) -> void:
	var words := Label3D.new()
	words.set_meta("holo", false)
	words.text = title
	words.font_size = 48
	words.pixel_size = 0.0009
	words.width = (0.28 if kind == "page" else 0.36) / words.pixel_size
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.modulate = Color(0.08, 0.08, 0.09)
	words.outline_size = 0
	words.shaded = true
	words.double_sided = false
	words.transform = Transform3D(_tilt(), _on_board(Vector2(0, 0.06 if kind == "page" else 0.0), 0.024))
	_far(words, 12.0)
	stake.add_child(words)


static func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material, turn := Basis.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.transform = Transform3D(turn, at)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)


static func _far(shown: GeometryInstance3D, reach: float) -> void:
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shown.visibility_range_end = reach
	shown.visibility_range_end_margin = reach * 0.1


## Worn metal, only a little of it mirror: a thin polished piece shows
## nothing but the dark ground, and its words with it.
static func _metal(tint: Color) -> StandardMaterial3D:
	return _plain(tint, 0.25, 0.55)


## One material a colour, shared by every object.
static var _plains := {}


static func _plain(color: Color, metallic := 0.0, roughness := 0.9) -> StandardMaterial3D:
	var key := [color, metallic]
	if not _plains.has(key):
		var made := StandardMaterial3D.new()
		made.albedo_color = color
		made.metallic = metallic
		made.roughness = roughness
		_plains[key] = made
	return _plains[key]
