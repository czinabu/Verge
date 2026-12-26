extends MeshInstance3D
## The trail a swung weapon leaves: a thin sheet of cut air along the way
## its edge really went, read off the blade as it is shown each pose (never
## a path of its own), so it follows whatever the arm does and is the same
## from every camera. A thrust leaves a narrow one as wide as its head. One
## a body, made the first time it swings a blade (`ActorSkin`); view only.

const SHADER := preload("res://assets/shaders/blade_trail.gdshader")

## No trail is drawn for a body further off than this (m).
var range_m := 40.0
## Seconds the cut air stays, and a heavy's or a two-hander's.
var life := 0.09
var heavy_life := 0.13
## The tip's speed (m/s) at which the trail starts to show and is full, so
## the ends of a swing fade out rather than stop.
var speeds := Vector2(5.0, 14.0)
## A blade whose edge is shorter than this (metres; a knife) covers little
## ground, and at the pace of a sword's its air hardly showed: it shows from
## slower on and stays longer.
var short_edge := 0.4
var short_speeds := Vector2(2.5, 8.0)
var short_life := 0.15
## Pieces drawn between two poses: a quick cut turns a quarter circle in a
## frame or two, and drawn straight across it would be a fan of corners.
var steps := 8
## How high the shoulders a swing turns about are, as a share of the eyes'.
var shoulder_share := 0.86

var _actor: Actor
var _blade: MeleeWeapon
var _model: Node3D
## Which line of the model the air is laid along, and whether it is a short one.
var _line := "edge_line"
var _short := false
## The poses still showing, newest last: [inner, tip, age, strength], places
## measured from the body, so the trail keeps with it through a lunge.
var _poses: Array[Array] = []
var _stay := 0.09
var _shape := ImmediateMesh.new()
## One material a glow colour, shared by every body.
static var _materials := {}


func setup(actor: Actor, skeleton: Skeleton3D) -> void:
	_actor = actor
	name = "BladeTrail"
	top_level = true
	mesh = _shape
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -4.0, Vector3.ONE * 8.0)
	visible = false
	set_process(false)
	# Where the arm's reach has just put the blade, not last frame's.
	skeleton.skeleton_updated.connect(_note)


## A swing of `blade` starts to show.
func swing(blade: MeleeWeapon) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or camera.global_position.distance_to(_actor.global_position) > range_m:
		return
	var model := blade.visual.get_node_or_null("Model") as Node3D if blade.visual != null else null
	if model == null or not model.has_meta("edge_line"):
		return
	if model != _model:
		_poses.clear()
	_blade = blade
	_model = model
	_stay = heavy_life if blade.is_two_handed() or blade.contact_weight > 0.0 or blade.shows_heavy() else life
	var edge: Array = model.get_meta("edge_line")
	_short = (edge[0] as Vector3).distance_to(edge[1]) < short_edge
	if _short:
		_stay = short_life
	# (A thrust's air lies across the point, but a blade held reversed goes in
	# edge on, swung down or across.)
	_line = "edge_line_thrust" if blade.style_now() == "thrust" and not ActionPose.of(_actor).ready_reversed(blade) else "edge_line"
	material_override = material_for(Look.energy_color(blade.item_id))
	visible = true
	set_process(true)


static func material_for(color: Color) -> ShaderMaterial:
	var key := color.to_html()
	if not _materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("energy_color", color)
		_materials[key] = mat
	return _materials[key]


## The skeleton is posed: the edge is where it will be drawn.
func _note() -> void:
	if not visible or not is_instance_valid(_blade) or not is_instance_valid(_model) or not _model.is_inside_tree():
		return
	if _blade.swing_arc() < 0.0 or _blade != _actor.get_active_weapon():
		return
	var line: Array = _model.get_meta(_line)
	var from := _actor.global_position
	var inner := _model.global_transform * (line[0] as Vector3) - from
	var tip := _model.global_transform * (line[1] as Vector3) - from
	if not _poses.is_empty() and float(_poses[-1][2]) <= 0.0:
		# Posed twice in one frame: the last one is what is drawn.
		_poses[-1][0] = inner
		_poses[-1][1] = tip
	else:
		_poses.append([inner, tip, 0.0, 0.0])


func _process(delta: float) -> void:
	if not is_instance_valid(_blade) or not is_instance_valid(_actor):
		_stop()
		return
	# A blow that lands holds the blade, and the air behind it, a moment.
	var held := _blade.is_held_by_hit()
	_draw()
	for pose in _poses:
		pose[2] += delta * (0.25 if held else 1.0)
	while not _poses.is_empty() and _poses[0][2] >= _stay:
		# The one before it still ends the last piece drawn.
		if _poses.size() > 1 and _poses[1][2] < _stay:
			break
		_poses.pop_front()
	if _poses.is_empty() and _blade.swing_arc() < 0.0:
		_stop()


func _stop() -> void:
	_poses.clear()
	_shape.clear_surfaces()
	visible = false
	set_process(false)


func _draw() -> void:
	_shape.clear_surfaces()
	if _poses.size() < 2:
		return
	global_transform = Transform3D(Basis.IDENTITY, _actor.global_position)
	for i in range(1, _poses.size()):
		if _poses[i][3] == 0.0:
			var apart: float = maxf(_poses[i - 1][2] - _poses[i][2], 0.004)
			var speed: float = ((_poses[i][1] as Vector3) - (_poses[i - 1][1] as Vector3)).length() / apart
			var paces := short_speeds if _short else speeds
			_poses[i][3] = smoothstep(paces.x, paces.y, speed)
	_poses[0][3] = _poses[1][3]
	_shape.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var last := _poses.size() - 1
	for i in last:
		var a: Array = _poses[i]
		var b: Array = _poses[i + 1]
		for s in steps + (1 if i == last - 1 else 0):
			var u := float(s) / steps
			var fade := lerpf(a[3], b[3], u)
			var age := lerpf(a[2], b[2], u) / _stay
			for end in 2:
				_shape.surface_set_color(Color(1.0, 1.0, 1.0, fade))
				_shape.surface_set_uv(Vector2(age, float(end)))
				_shape.surface_add_vertex(round_shoulder(a[end], b[end], u))
	_shape.surface_end()


## `u` of the way from `a` to `b` on the arc an arm swings through, turning
## about the shoulders (a quick cut goes from overhead to its target in one
## frame, and a straight line between the two would cut through the air
## behind the blade).
func round_shoulder(a: Vector3, b: Vector3, u: float) -> Vector3:
	var middle := Vector3.UP * (_actor.eye_height * shoulder_share)
	var from := a - middle
	var to := b - middle
	if from.length() < 0.05 or to.length() < 0.05 or from.angle_to(to) > 3.0:
		return a.lerp(b, u)
	return middle + from.normalized().slerp(to.normalized(), u) * lerpf(from.length(), to.length(), u)
