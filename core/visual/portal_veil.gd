extends Node3D
## The way through a portal, out in the world (`Look.portal_veil`): a sheet
## that shows the lane between worlds through a hole in the air
## (`portal_veil.gdshader`), placed each frame against whichever camera is
## drawing, so it plays the same in first and third person. View only.
##
## The way in (`IN`): the hole opens at the portal you stepped into and
## swoops toward the view until it fills it, flaring as it comes; the view
## between places (`Main`'s passage) takes over from it on the frame it is
## gone, showing the same picture. The way out (`OUT`): the view starts
## filled by the lane, with the world seen through a hole at `at` that grows
## until you are through it. `progress` runs 0 to 1 over `time`; `finished`
## is emitted once, at 1.

signal finished

enum { IN, OUT }

## How near the camera the sheet sits once it fills the view (m).
const NEAR := 0.12
## The half-angle (degrees) at which the hole is wider than any view.
const FULL_ANGLE := 84.0

var mode := IN
## The portal's middle in the world (IN), or where the way out opens (OUT).
var at := Vector3.ZERO
## The portal's radius at `at` (m): how wide the hole opens before it comes.
var size := 1.4
var time := 0.45
## The flare at the start and at the end (the view between places flares
## to `flare_to` as the way in hands over, and clears from it on the way out).
var flare_from := 0.0
var flare_to := 0.9
var progress := 0.0

var _sheet: MeshInstance3D
var _mat: ShaderMaterial
var _done := false


func setup(p_mode: int, p_at: Vector3, lane: Texture2D, tint: Color, p_time: float) -> void:
	mode = p_mode
	at = p_at
	time = maxf(p_time, 0.01)
	if mode == OUT:
		flare_from = 1.0
		flare_to = 0.0
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/shaders/portal_veil.gdshader")
	_mat.set_shader_parameter("lane", lane)
	_mat.set_shader_parameter("tint", tint)
	_mat.set_shader_parameter("mode", mode)
	_mat.render_priority = Material.RENDER_PRIORITY_MAX
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_sheet = MeshInstance3D.new()
	_sheet.name = "Sheet"
	_sheet.mesh = quad
	_sheet.material_override = _mat
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.extra_cull_margin = 16384.0
	add_child(_sheet)
	top_level = true


func _ready() -> void:
	_place()


func _process(delta: float) -> void:
	# A long frame must not skip the passage: it plays out over drawn frames.
	progress = minf(progress + minf(delta, 1.0 / 30.0) / time, 1.0)
	_place()
	if progress >= 1.0 and not _done:
		_done = true
		finished.emit()


## Puts the sheet where it shows this moment of the passage to the camera
## drawing now: square on to it, so the hole is round on the screen.
func _place() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or _sheet == null:
		return
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var t := progress
	var spot: Vector3
	var angle: float
	if mode == IN:
		# It opens where the portal is (a quarter of the time), then comes.
		var open := clampf(t / 0.25, 0.0, 1.0)
		var come := clampf((t - 0.2) / 0.8, 0.0, 1.0)
		come = come * come * (3.0 - 2.0 * come)
		var near_spot := eye + ahead * NEAR
		spot = at.lerp(near_spot, come)
		var far := maxf(eye.distance_to(at), NEAR)
		var portal_angle := rad_to_deg(atan(size / far)) * (0.2 + 0.8 * open)
		angle = lerpf(portal_angle, FULL_ANGLE, come * come)
	else:
		# The lane all round, the world through a hole at `at` that widens
		# as you come through it.
		var to := at - eye
		var along := to.normalized() if to.length() > 0.01 else ahead
		spot = eye + along * NEAR
		var grow := t * t * (3.0 - 2.0 * t)
		angle = lerpf(0.0, FULL_ANGLE, grow)
	var distance := maxf(eye.distance_to(spot), NEAR * 0.5)
	# The sheet: twice the view's widest reach at that distance, so it fills
	# the view whatever the camera's field; the hole is `radius` of it.
	var reach := distance * tan(deg_to_rad(FULL_ANGLE + 3.0)) * 2.2
	var hole := distance * tan(deg_to_rad(clampf(angle, 0.0, FULL_ANGLE)))
	_sheet.global_transform = Transform3D(Basis.looking_at(spot - eye, camera.global_basis.y).scaled(Vector3(reach, reach, 1.0)), spot)
	_mat.set_shader_parameter("radius", hole / reach)
	_mat.set_shader_parameter("flare", lerpf(flare_from, flare_to, t * t if mode == IN else 1.0 - pow(1.0 - t, 2.0)))


## Whether the passage has played out.
func is_done() -> bool:
	return _done
