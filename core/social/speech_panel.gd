class_name SpeechPanel
extends Node3D
## A line said over someone's head: a dark card with a lit edge in the
## speaker's colour, their name small on top and the line under it in clean
## text, turned to the viewer and faded in and out. Lives in the world.
## Shared by the plaza's locals (`PlazaLocals`) and the quick-chat lines
## players say (`QuickChat.View`).

## The card's width, and the text's size on it.
const WIDTH := 2.8
const PAD := 0.13
const PIXEL := 0.0028
const BODY_SIZE := 48
const NAME_SIZE := 40
var _back: MeshInstance3D
var _edge: MeshInstance3D
var _name: Label3D
var _body: Label3D
var _back_mat: StandardMaterial3D
var _edge_mat: StandardMaterial3D
## Kept out of sight while shown (your own card, with the camera in your
## head).
var hidden_for_viewer := false
var _alpha := 0.0
var _target := 0.0

func _ready() -> void:
	_back_mat = _flat(Color(0.03, 0.05, 0.08, 0.94), false)
	_edge_mat = _flat(Color(1, 1, 1), true)
	_back = _quad(_back_mat)
	_edge = _quad(_edge_mat)
	_name = _label(NAME_SIZE)
	_body = _label(BODY_SIZE)
	visible = false

func say(who: String, color: Color, text: String) -> void:
	_name.text = who.to_upper()
	_name.modulate = color
	_body.text = text
	_edge_mat.albedo_color = color
	var font: Font = _body.font if _body.font != null else ThemeDB.fallback_font
	var inner := WIDTH - PAD * 2.0
	var body_px := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, inner / PIXEL, BODY_SIZE)
	var name_h := font.get_height(NAME_SIZE) * PIXEL
	var body_h := body_px.y * PIXEL
	var height := PAD * 2.0 + name_h + 0.04 + body_h
	(_back.mesh as QuadMesh).size = Vector2(WIDTH, height)
	_back.position = Vector3(0, height * 0.5, 0)
	(_edge.mesh as QuadMesh).size = Vector2(WIDTH, 0.025)
	_edge.position = Vector3(0, height, 0.002)
	_name.position = Vector3(0, height - PAD, 0.004)
	_body.position = Vector3(0, height - PAD - name_h - 0.04, 0.004)
	_body.width = inner / PIXEL
	_target = 1.0
	visible = true

func close() -> void:
	_target = 0.0

func _process(delta: float) -> void:
	_alpha = move_toward(_alpha, _target, delta * 5.0)
	visible = _alpha > 0.0 and not hidden_for_viewer
	if not visible:
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var to := camera.global_position - global_position
		rotation.y = atan2(to.x, to.z)
	_back_mat.albedo_color.a = 0.94 * _alpha
	_edge_mat.albedo_color.a = _alpha
	_name.modulate.a = _alpha
	_body.modulate.a = _alpha

func _flat(color: Color, glow: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		mat.emission_enabled = true
		mat.emission = color
	return mat

func _quad(mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.material = mat
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	return mesh

func _label(size: int) -> Label3D:
	var label := Label3D.new()
	label.set_meta("holo", false)  # its own look, not floating world text (HoloText)
	label.font_size = size
	label.pixel_size = PIXEL
	label.outline_size = 0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.render_priority = 2
	add_child(label)
	return label
