class_name WorldPrompt
extends Node3D
## The prompt for what you look at, lying on the thing itself like light
## thrown on it (docs/systems/world-text.md "Prompts"; Caleb's pick): the key
## to press as a key cap and what it does beside it. View only; one per HUD,
## moved to whatever is looked at.

const MirrorScript := preload("res://core/visual/mirror.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
## Everything is laid out in these pixels, `pixel` metres each at 1 m away.
const FONT := 64
const CAP := 84.0
const GAP := 22.0
const PAD := Vector2(26.0, 16.0)
## The smaller line under the first, as a share of its size, and its height.
const MORE := 0.8
const MORE_LINE := 56.0
## What a marker you stand at is taken to be: about a person's size.
const MARKER_BOX := AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.6, 0.8))
## A marker's "Screen" child, a terminal's face (`WorldDef`).
const SCREEN_BOX := AABB(Vector3(-0.8, -0.45, -0.02), Vector3(1.6, 0.9, 0.04))
## Metres a layout pixel at 1 m from the eye.
var pixel := 0.00058
## How far off the middle of the view it may lie, at 1 m: this near over the
## crosshair and this far, the same under it, and to either side.
var keep_off := 0.075
var reach := 0.17
var reach_side := 0.25
## The most it is turned away from you, in degrees: on a face seen more
## edge-on than this it stands up off it, to stay readable.
var most_turned := 30.0

## What it says now, "" when nothing is offered.
var text := ""
## Off while the middle of the view must stay clear (`Hud.show_aim`).
var shown := true
## Untyped: what is looked at can be freed at any time.
var _target: Variant = null
## What it stands on: the target, or the target's screen, and its box there.
var _place: Variant = null
var _box := AABB()
var _keep_in_view := false
var _lettered := []
## The face it lies on (a side of the box), and where on it: across and up
## from the face's middle, in metres. Eased, so it never jumps.
var _face := Vector3.ZERO
var _spot := Vector2.ZERO
var _under := false
var _words_above := false
var _more: Label3D
var _key: Label3D
var _words: Label3D
var _cap: MeshInstance3D
var _plate: MeshInstance3D
var _size := Vector2.ZERO
static var _shader: Shader


func _init() -> void:
	name = "WorldPrompt"
	top_level = true
	# After the camera has moved this frame, or it would trail behind it.
	process_priority = 1000
	visible = false
	_plate = _quad(10)
	_cap = _quad(11)
	_key = _label(12)
	_words = _label(12)
	_more = _label(12)


## What is offered now: `line` ("[F] Ride", or words alone when there is
## nothing to press) on `target`, with a smaller line `below`. An
## `Interactable` says how big it is (`prompt_box`). A marker you stand at says
## where the prompt lies on its thing in the meta "prompt_at" (in the marker's
## frame), else it is on its "Screen", else on `MARKER_BOX` about itself; and it
## stays in view whichever way you face. Called every frame; null or "" puts
## it away.
func offer(target: Node3D, line: String, below := "") -> void:
	if target == null or line == "":
		clear()
		return
	if target != _target:
		var thing := target as Interactable
		_place = target
		if thing != null:
			_box = thing.prompt_box()
		elif target.has_meta("prompt_at"):
			_box = AABB((target.get_meta("prompt_at") as Vector3) - Vector3.ONE * 0.05, Vector3.ONE * 0.1)
		elif target.has_node("Screen"):
			_place = target.get_node("Screen")
			_box = SCREEN_BOX
		else:
			_box = MARKER_BOX
		_keep_in_view = thing == null
		_words_above = thing != null and thing.words_above()
		_face = Vector3.ZERO
	_target = target
	line = Hud.with_keys(line)
	var want := [line, below, GameSettings.high_contrast, GameSettings.holo_opacity]
	if want != _lettered:
		_lettered = want
		_letter(line, below)


func clear() -> void:
	_target = null
	text = ""
	_lettered = []
	visible = false


func _process(delta: float) -> void:
	var layer := get_parent() as CanvasLayer
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(_target) or not is_instance_valid(_place):
		_target = null
	visible = _target != null and shown and camera != null and (layer == null or layer.visible) \
			and (_place as Node3D).is_inside_tree()
	if visible:
		_lie_on(camera, (_place as Node3D).global_transform, delta)


func _letter(line: String, below := "") -> void:
	text = line if below == "" else line + "\n" + below
	var key := ""
	var words := line
	if line.begins_with("[") and line.contains("]"):
		key = line.substr(1, line.find("]") - 1)
		words = line.substr(line.find("]") + 1).strip_edges()
	_key.text = key
	_words.text = words
	var font := ThemeDB.fallback_font
	var words_w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x
	var cap_w := maxf(CAP, font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x + 40.0) if key != "" else 0.0
	var inner := words_w + (cap_w + GAP if key != "" else 0.0)
	var more_w := font.get_string_size(below, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x * MORE
	var row := MORE_LINE * 0.5 if below != "" else 0.0
	inner = maxf(inner, more_w)
	_size = Vector2(inner, CAP + row * 2.0) + PAD * 2.0
	var left := -inner * 0.5
	_cap.visible = key != ""
	_key.visible = key != ""
	_set_quad(_cap, Vector2(cap_w, CAP), Vector2(left + cap_w * 0.5, row))
	_key.position = Vector3(left + cap_w * 0.5, row, 0.0)
	_words.position = Vector3(left + (cap_w + GAP if key != "" else 0.0), row, 0.0)
	_more.text = below
	_more.scale = Vector3.ONE * MORE
	_more.position = Vector3(left, -CAP * 0.5, 0.0)
	_set_quad(_plate, _size, Vector2.ZERO)
	# Bare light, but for high contrast's dark plate behind the words.
	_plate.visible = GameSettings.high_contrast
	_paint(_plate, Color(0.0, 0.03, 0.05, GameSettings.glass(0.72)), Color(0, 0, 0, 0), 14.0, 0.0)
	_paint(_cap, Color(0.0, 0.05, 0.08, GameSettings.glass(0.45)), Color(0.62, 0.95, 1.0, 1.0), 16.0, 6.0)
	for label: Label3D in [_key, _words, _more]:
		label.modulate = Color(0.95, 1.2, 1.25) if GameSettings.high_contrast else Color(0.8, 1.15, 1.25)
		label.outline_modulate = Color(0.0, 0.05, 0.08, 0.95)
		label.outline_size = 10 if label != _more else 7


## Flat on the face turned to you, like light thrown on it.
func _lie_on(camera: Camera3D, frame: Transform3D, delta: float) -> void:
	var eye := camera.global_position
	var middle := frame * _box.get_center()
	var fresh := _face == Vector3.ZERO
	_turn_face(frame, (eye - middle).normalized())
	var normal := (frame.basis * _face).normalized()
	# Upright on a side; on a top, the way you face.
	var top := normal.y > 0.8
	var up := (-camera.global_basis.z if top else Vector3.UP).slide(normal).normalized()
	if up == Vector3.ZERO:
		up = camera.global_basis.y.slide(normal).normalized()
	var side := up.cross(normal).normalized()
	var face := middle + normal * (absf(_face.dot(_box.size * 0.5)) + 0.02)
	var away := maxf(eye.distance_to(face), 0.4)
	var k := pixel * GameSettings.text_share() * away
	var at := face
	var look: Variant = Plane(normal, face).intersects_ray(eye, -camera.global_basis.z)
	if look != null and not _keep_in_view:
		var off := (look as Vector3) - face
		var want := _spot_for(Vector2(off.dot(side), off.dot(up)), away, _size.y * k * 0.5, top)
		_spot = want if fresh else _spot.lerp(want, 1.0 - exp(-14.0 * delta))
		at += side * _spot.x + up * _spot.y
	# Seen too edge-on to read: stood up off the face until it can be.
	var to_eye := (eye - at).normalized()
	var turned := normal.angle_to(to_eye)
	if turned > deg_to_rad(most_turned) and turned < PI - 0.01:
		normal = normal.slerp(to_eye, 1.0 - deg_to_rad(most_turned) / turned).normalized()
		up = up.slide(normal).normalized()
		side = up.cross(normal).normalized()
	if _keep_in_view:
		# The marker's thing can be off to a side or behind you: then at the
		# edge of the view it is past, facing you.
		var seen := camera.global_transform.affine_inverse() * at
		var flat := Vector2(seen.x, seen.y) / maxf(-seen.z, 0.01)
		if seen.z > -0.3 or absf(flat.x) > 0.6 or absf(flat.y) > 0.5:
			flat = Vector2(0.45 * signf(seen.x + 0.001), 0.0) if seen.z > -0.3 \
					else Vector2(clampf(flat.x, -0.6, 0.6), clampf(flat.y, -0.5, 0.5))
			away = clampf(away, 1.0, 4.0)
			k = pixel * GameSettings.text_share() * away
			at = camera.global_transform * (Vector3(flat.x, flat.y, -1.0) * away)
			side = camera.global_basis.x.normalized()
			up = camera.global_basis.y.normalized()
			normal = camera.global_basis.z.normalized()
	global_transform = Transform3D(Basis(side, up, normal).scaled(Vector3.ONE * k), at)


## The side of the box turned most to the eye, kept until another is
## clearly more so.
func _turn_face(frame: Transform3D, to_eye: Vector3) -> void:
	var best := _face
	var best_dot := (frame.basis * _face).normalized().dot(to_eye) + 0.12 if _face != Vector3.ZERO else -INF
	for n: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT, Vector3.UP]:
		var d := (frame.basis * n).normalized().dot(to_eye)
		if d > best_dot:
			best_dot = d
			best = n
	_face = best


## Where on the face it lies, `look` being where you look on it: along the
## face's top edge, brought near enough to the crosshair to be read and never
## over it. Under the crosshair it would lie across the gun in your hands, so
## it goes there only for a thing with words of its own above
## (`Interactable.words_above`).
func _spot_for(look: Vector2, away: float, half_high: float, top: bool) -> Vector2:
	var half := _box.size * 0.5
	var wide := half.x if absf(_face.x) < 0.5 else half.z
	var most := (half.z if top else half.y) - half_high
	var near := keep_off * away + half_high
	_under = _words_above and look.y + near - most > (0.12 if _under else 0.16) * away
	var y := clampf(most, look.y - reach * 1.6 * away, look.y - near) if _under \
			else clampf(most, look.y + near, look.y + near + reach * away)
	var x := clampf(0.0, look.x - reach_side * away, look.x + reach_side * away)
	return Vector2(clampf(x, -wide, wide), y)


func _label(priority: int) -> Label3D:
	var label := Label3D.new()
	label.set_meta("holo", false)
	# Yours to read, not a thing in the room: a mirror leaves it out.
	label.layers = 1 << (MirrorScript.HELD_LAYER - 1)
	# Lettered near the size it is drawn at, so it is never shrunk ragged.
	label.font_size = FONT / 2
	label.pixel_size = 2.0
	label.shaded = false
	label.no_depth_test = true
	label.double_sided = true
	label.render_priority = priority + 1
	label.outline_render_priority = priority
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if _key != null:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(label)
	return label


func _quad(priority: int) -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var part := MeshInstance3D.new()
	part.mesh = QuadMesh.new()
	part.layers = 1 << (MirrorScript.HELD_LAYER - 1)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.render_priority = priority
	part.material_override = mat
	add_child(part)
	return part


func _set_quad(part: MeshInstance3D, size: Vector2, at: Vector2) -> void:
	(part.mesh as QuadMesh).size = size
	part.position = Vector3(at.x, at.y, 0)
	(part.material_override as ShaderMaterial).set_shader_parameter("size", size)


func _paint(part: MeshInstance3D, fill: Color, rim: Color, corner: float, rim_width: float) -> void:
	var mat := part.material_override as ShaderMaterial
	mat.set_shader_parameter("fill", fill)
	mat.set_shader_parameter("rim", rim)
	mat.set_shader_parameter("corner", corner)
	mat.set_shader_parameter("rim_width", rim_width)


const SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled, cull_disabled;
uniform vec2 size = vec2(100.0);
uniform vec4 fill : source_color = vec4(0.0);
uniform vec4 rim : source_color = vec4(1.0);
uniform float corner = 12.0;
uniform float rim_width = 2.0;
void fragment() {
	vec2 p = abs((UV - 0.5) * size) - size * 0.5 + corner;
	float d = length(max(p, 0.0)) + min(max(p.x, p.y), 0.0) - corner;
	float soft = max(fwidth(d), 0.001);
	float inside = 1.0 - smoothstep(-soft, 0.0, d);
	float edge = rim_width > 0.0 ? smoothstep(-rim_width - soft, -rim_width, d) : 0.0;
	vec4 c = mix(fill, vec4(rim.rgb, max(rim.a, fill.a)), edge * rim.a);
	ALBEDO = c.rgb;
	ALPHA = c.a * inside;
}
"""
