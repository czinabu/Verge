extends Node3D
## What you are looking over (the inspect key), as a small hologram beside
## it: its name, what kind of thing it is and what is fitted to it. It hangs
## out in the world at arm's length, at the same spot in both
## views, and only the one holding the item has one
## (`PlayerController`). View only.

const MirrorScript := preload("res://core/visual/mirror.gd")
const ItemCard := preload("res://core/ui/item_card.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")

## Where its left edge hangs, in metres right, up and ahead of the eyes along
## the aim: clear of the item in both its poses.
var from_eyes := Vector3(0.21, 0.17, -0.62)
var from_shoulder := Vector3(0.05, 0.06, -0.15)
## How big a layout pixel is, in metres.
var pixel := 0.00078
var _name: Label3D
var _facts: Label3D
var _glass: MeshInstance3D


func _init() -> void:
	name = "InspectTag"
	top_level = true
	_facts = _label(38, Color.WHITE)
	_name = _label(60, Color.WHITE)
	_name.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_facts.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# Dark glass behind the words, so they read against anything.
	_glass = MeshInstance3D.new()
	_glass.mesh = QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	_glass.material_override = mat
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glass.layers = _facts.layers
	add_child(_glass)
	visible = false


func _label(size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.font_size = size
	label.modulate = color
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.no_depth_test = true
	label.render_priority = 4
	label.outline_render_priority = 3
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.layers = 1 << (MirrorScript.HELD_LAYER - 1)
	label.set_meta("holo_beam", false)
	label.set_meta("holo_plate", false)
	add_child(label)
	return label


## Shows `id` with `fitted` (item ids) on it, `shown` of the way up (0 to 1),
## beside eyes at `eyes` looking along `aim`, facing `camera`.
func show_item(id: String, fitted: Array, shown: float, eyes: Vector3, aim: Basis, camera: Camera3D) -> void:
	visible = shown > 0.01 and id != ""
	if not visible:
		return
	_name.text = ItemDB.item_name(id)
	_facts.text = facts(id, fitted)
	global_position = eyes + aim * from_eyes
	# From further off (third person) the words are bigger, to read the same,
	# and hang further out, clear of the item seen from the shoulder.
	var far := global_position.distance_to(camera.global_position) if camera != null else 0.0
	global_position += aim * from_shoulder * smoothstep(0.8, 1.1, far)
	var size := pixel * GameSettings.text_share() * clampf(far / 0.7, 1.0, 1.9)
	for label: Label3D in [_name, _facts]:
		label.pixel_size = size
		label.modulate.a = shown
		label.outline_modulate.a = shown
	var top := HoloText.words_size(_name)
	var under := HoloText.words_size(_facts)
	var edge := 16.0 * size
	var span := Vector2(maxf(top.x, under.x), top.y + under.y) + Vector2.ONE * edge * 2.0
	(_glass.mesh as QuadMesh).size = span
	_glass.position = Vector3(span.x * 0.5 - edge, (top.y - under.y) * 0.5, -0.004)
	(_glass.material_override as StandardMaterial3D).albedo_color = Color(0.0, 0.05, 0.08, 0.55 * shown)
	if camera != null:
		global_basis = camera.global_basis.orthonormalized()


## The lines under the name: the kind of thing, then what is fitted to it.
static func facts(id: String, fitted: Array) -> String:
	var kind := ItemCard.short_kind(id)
	var lines := [kind.left(1).to_upper() + kind.substr(1)]
	for part: String in fitted:
		lines.append(ItemDB.item_name(part))
	return "\n".join(lines)
