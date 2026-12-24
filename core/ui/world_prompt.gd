class_name WorldPrompt
extends Node3D
## The prompt for what you look at, standing on the thing itself
## (docs/systems/world-text.md "Prompts"): the key to press as a key cap and
## what it does beside it. View only; one per HUD, moved to whatever is
## looked at.

## DRAFT: "tag" stands over the thing, "light" lies on its face.
static var style := "tag"

const MirrorScript := preload("res://core/visual/mirror.gd")
const GameSettings := preload("res://core/settings/game_settings.gd")
## Everything is laid out in these pixels, `pixel` metres each at 1 m away.
const FONT := 64
const CAP := 84.0
const GAP := 22.0
const PAD := Vector2(26.0, 16.0)
## The smaller line under the first, as a share of its size, and its height.
const MORE := 0.72
const MORE_LINE := 56.0
## What a marker you stand at is taken to be: about a person's size.
const MARKER_BOX := AABB(Vector3(-0.4, 0.0, -0.4), Vector3(0.8, 1.6, 0.8))
## A marker's "Screen" child, a terminal's face (`WorldDef`).
const SCREEN_BOX := AABB(Vector3(-0.8, -0.45, -0.02), Vector3(1.6, 0.9, 0.04))
## Metres a layout pixel at 1 m from the eye.
var pixel := 0.00058
## The most it stands off the middle of the view, at 1 m.
var reach_up := 0.45
var reach_side := 0.35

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
## How far it has come down to the middle of the view (0 to 1) because its
## thing is taller than the view, or -1 before it has first been placed.
var _low := -1.0
var _more: Label3D
var _key: Label3D
var _words: Label3D
var _cap: MeshInstance3D
var _plate: MeshInstance3D
var _stem: MeshInstance3D
var _size := Vector2.ZERO
static var _shader: Shader


func _init() -> void:
	name = "WorldPrompt"
	top_level = true
	# After the camera has moved this frame, or it would trail behind it.
	process_priority = 1000
	visible = false
	_plate = _quad(10)
	_stem = _quad(10)
	_cap = _quad(11)
	_key = _label(12)
	_words = _label(12)
	_more = _label(12)


## What is offered now: `line` ("[F] Ride", or words alone when there is
## nothing to press) on `target`, with a smaller line `below`. An
## `Interactable` says how big it is (`prompt_box`). A marker you stand at says
## where its thing is: the top of it in the meta "prompt_at" (in the marker's
## frame), else its "Screen", else `MARKER_BOX` about itself; and its prompt stays in view whichever way you face. Called
## every frame; null or "" puts it away.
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
		_low = -1.0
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
		_stand(camera, (_place as Node3D).global_transform, delta)


func _stand(camera: Camera3D, frame: Transform3D, delta: float) -> void:
	if style == "light":
		_lie_on(camera, frame, _box)
	else:
		_stand_over(camera, frame, _box, delta)


func _letter(line: String, below := "") -> void:
	text = line if below == "" else line + "\n" + below
	var key := ""
	var words := line
	if line.begins_with("[") and line.contains("]"):
		key = line.substr(1, line.find("]") - 1)
		words = line.substr(line.find("]") + 1).strip_edges()
	var light := style == "light"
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
	_plate.visible = not light
	_stem.visible = not light
	_paint(_plate, Color(0.015, 0.03, 0.04, GameSettings.glass(0.72)), Color(0.75, 0.93, 1.0, 0.28), 14.0, 2.5)
	if light:
		_paint(_cap, Color(0.0, 0.05, 0.08, 0.35), Color(0.62, 0.95, 1.0, 1.0), 16.0, 6.0)
		_key.modulate = Color(0.8, 1.15, 1.25)
	else:
		_paint(_cap, Color(0.9, 0.96, 0.98, 1.0), Color(1, 1, 1, 1), 14.0, 2.0)
		_key.modulate = Color(0.02, 0.05, 0.07)
		_key.outline_size = 0
	_words.modulate = Color(0.8, 1.15, 1.25) if light else Color(0.95, 1.0, 1.0)
	_more.modulate = Color(0.78, 0.86, 0.9)
	_more.outline_size = _words.outline_size
	_words.outline_modulate = Color(0.0, 0.05, 0.08, 0.9)
	_words.outline_size = 8 if light else 3
	_more.outline_modulate = _words.outline_modulate
	_key.outline_modulate = _words.outline_modulate
	_key.outline_size = 8 if light else 0


## Over the thing, facing you, on a thin stem down to it.
func _stand_over(camera: Camera3D, frame: Transform3D, box: AABB, delta: float) -> void:
	var seen := seen_box(camera, frame, box)
	var k := pixel * GameSettings.text_share()
	var half := _size * k * 0.5
	var top := seen.end.y
	var at := Vector2(seen.get_center().x, top + 0.05 + half.y)
	var middle := camera.global_transform.affine_inverse() * (frame * box.get_center())
	if _keep_in_view and middle.z > -0.3:
		# Beside or behind you: at the edge of the view it is past.
		at = Vector2(reach_side * (1.0 if middle.x >= 0.0 else -1.0), 0.0)
	at.x = clampf(at.x, -reach_side, reach_side)
	# Something taller than the view has it just over the middle instead,
	# clear of the words on its own screen.
	var want := 1.0 if at.y > reach_up + (0.0 if _low < 0.5 else -0.05) else 0.0
	_low = want if _low < 0.0 else move_toward(_low, want, delta * 7.0)
	at.y = lerpf(clampf(at.y, 0.06 + half.y, reach_up), 0.07 + half.y, smoothstep(0.0, 1.0, _low))
	var away := clampf(-middle.z, 0.5, 6.0)
	global_transform = Transform3D(camera.global_basis.orthonormalized().scaled(Vector3.ONE * k * away),
			camera.global_transform * (Vector3(at.x, at.y, -1.0) * away))
	var down := maxf(at.y - half.y - top, 0.0) / k
	_stem.visible = down > 4.0
	_set_quad(_stem, Vector2(3.0, down), Vector2(0, -_size.y * 0.5 - down * 0.5))
	_paint(_stem, Color(0.75, 0.93, 1.0, 0.55), Color(0, 0, 0, 0), 0.0, 0.0)


## Flat on the face turned to you, like light thrown on it.
func _lie_on(camera: Camera3D, frame: Transform3D, box: AABB) -> void:
	var middle := frame * box.get_center()
	var eye := camera.global_position
	var to_eye := (eye - middle).normalized()
	var best := Vector3.BACK
	var best_dot := -INF
	for n: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT, Vector3.UP]:
		var d := (frame.basis * n).normalized().dot(to_eye)
		if d > best_dot:
			best_dot = d
			best = n
	var normal := (frame.basis * best).normalized()
	var up := (frame.basis * Vector3.UP).normalized() if best != Vector3.UP else \
			(-camera.global_basis.z).slide(normal).normalized()
	var side := up.cross(normal).normalized()
	var half := box.size * 0.5
	var out := absf(best.dot(half)) + 0.02
	var at := middle + normal * out
	# As near the middle of the view as the face lets it, a little under it.
	var look: Variant = Plane(normal, at).intersects_ray(eye, -camera.global_basis.z)
	var away := eye.distance_to(at)
	var k := pixel * GameSettings.text_share() * pow(away, 0.6) * 1.35
	if look != null:
		var off: Vector3 = (look as Vector3) - at
		var tall := half.z if best == Vector3.UP else half.y
		var wide := half.x if absf(best.x) < 0.5 else half.z
		var most := tall - _size.y * k * 0.5
		var y := off.dot(up) + 0.11 * away
		# A thing too low to carry it over the middle has it under instead.
		if y > most:
			y = most if most > off.dot(up) + 0.06 * away else off.dot(up) - 0.11 * away
		at += side * clampf(off.dot(side), -wide * 0.5, wide * 0.5) + up * y
	global_transform = Transform3D(Basis(side, up, normal).scaled(Vector3.ONE * k), at)


## `box` as `camera` sees it, at 1 m from the eye (x right, y up).
static func seen_box(camera: Camera3D, frame: Transform3D, box: AABB) -> Rect2:
	var to_eye := camera.global_transform.affine_inverse() * frame
	var out := Rect2()
	for i in 8:
		var corner := to_eye * box.get_endpoint(i)
		corner.z = minf(corner.z, -0.1)
		var seen := Vector2(corner.x, corner.y) / -corner.z
		out = Rect2(seen, Vector2.ZERO) if i == 0 else out.expand(seen)
	return out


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
