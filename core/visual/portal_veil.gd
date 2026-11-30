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
## filled by the lane, with the world seen through a hole straight ahead
## that grows until you are through it. The way through a portal with a surface
## (`THROUGH`, `setup_through`): its surface turns from the portal's own
## light into the lane, and the camera is carried through it, square on,
## the hand-over coming the moment the camera reaches it (Caleb: "it doesnt
## feel like im actually walking through the portal"). `progress` runs 0 to
## 1 over `time`; `finished` is emitted once, at 1 (`THROUGH`: on reaching
## the surface).

signal finished

enum { IN, OUT, THROUGH }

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
## THROUGH: the surface's middle and turn, and its face on your side.
var _surface := Transform3D.IDENTITY
var _facing := Vector3.BACK
var _started := false
## THROUGH: your own body, faded out as the camera is carried through it (a
## third-person view walks in behind it), as a wall pressing the camera in
## fades it (`PlayerController.close_fade_from`, `close_fade_to`).
var fade_body: Node3D = null
var fade_from := 1.8
var fade_to := 0.8


## The way through the portal surface `surface` (a sheet `size_m` metres,
## its +Z its face): an overlay on it in `portal_surface.gdshader`, oval or
## filling the sheet, that turns into the lane, and the camera carried
## through it. Runs after the view is placed each frame
## (`process_priority`), so first and third person go through alike.
func setup_through(surface: Transform3D, size_m: Vector2, oval: bool, lane: Texture2D, tint: Color, p_time: float) -> void:
	mode = THROUGH
	time = maxf(p_time, 0.01)
	_surface = surface.orthonormalized()
	at = surface.origin
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/shaders/portal_surface.gdshader")
	_mat.set_shader_parameter("lane", lane)
	_mat.set_shader_parameter("tint", tint)
	_mat.set_shader_parameter("oval", oval)
	_mat.set_shader_parameter("lane_mix", 0.0)
	_mat.render_priority = Material.RENDER_PRIORITY_MAX
	var quad := QuadMesh.new()
	quad.size = size_m
	_sheet = MeshInstance3D.new()
	_sheet.name = "Sheet"
	_sheet.mesh = quad
	_sheet.material_override = _mat
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)
	top_level = true
	process_priority = 1000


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
	if mode == THROUGH:
		_go_through()
	else:
		_place()


func _process(delta: float) -> void:
	# A long frame must not skip the passage: it plays out over drawn frames.
	progress = minf(progress + minf(delta, 1.0 / 30.0) / time, 1.0)
	if mode == THROUGH:
		_go_through()
		return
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
		# The lane all round, the world through a hole straight ahead that
		# widens as you come through it. Always ahead of the view, wherever
		# it goes meanwhile (a first-person view dropping in through the
		# arrival beam would otherwise leave the hole behind it, and see only
		# the lane).
		spot = eye + ahead * NEAR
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


## THROUGH: the surface turns to the lane as the camera is carried square
## on through its middle; done the frame the camera reaches it, when the
## surface fills the view.
func _go_through() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or _sheet == null:
		return
	if not _started:
		_started = true
		# Its face toward where the camera stands.
		var side := signf(_surface.basis.z.dot(camera.global_position - _surface.origin))
		_facing = _surface.basis.z * (side if side != 0.0 else 1.0)
		_sheet.global_transform = Transform3D(_surface.basis, _surface.origin + _facing * 0.02)
	# The view as the game placed it this frame; the passage takes it over.
	var from := camera.global_transform
	var t := progress
	var carry := t * t * (3.0 - 2.0 * t)
	carry *= carry
	# Square on to the surface, looking through it, right up to its middle
	# (never past it: what is behind the portal is never seen).
	var into := Basis.looking_at(-_facing, Vector3.UP)
	var beyond := _surface.origin + _facing * camera.near * 2.0
	var spot := from.origin.lerp(beyond, carry)
	var turn := from.basis.orthonormalized().get_rotation_quaternion().slerp(into.get_rotation_quaternion(), minf(carry * 1.6, 1.0))
	camera.global_transform = Transform3D(Basis(turn), spot)
	_mat.set_shader_parameter("lane_mix", clampf(t / 0.45, 0.0, 1.0))
	_mat.set_shader_parameter("flare", 0.9 * clampf((t - 0.4) / 0.6, 0.0, 1.0))
	_fade_own_body(spot)
	var ahead := _facing.dot(spot - _surface.origin)
	if (ahead <= camera.near * 3.0 or progress >= 1.0) and not _done:
		_mat.set_shader_parameter("lane_mix", 1.0)
		_mat.set_shader_parameter("flare", 0.9)
		_done = true
		finished.emit()


## Fades `fade_body` by how near the camera at `eye` is to it (feet to
## head), leaving its shadow-only copy alone so the shadow stays.
func _fade_own_body(eye: Vector3) -> void:
	if fade_body == null or not is_instance_valid(fade_body):
		return
	var foot := fade_body.global_position + Vector3.UP * 0.3
	var head := fade_body.global_position + Vector3.UP * 1.6
	var near := Geometry3D.get_closest_point_to_segment(eye, foot, head)
	var alpha := smoothstep(fade_to, fade_from, eye.distance_to(near))
	if alpha <= 0.0:
		# Gone: all of it, whatever it holds or wears.
		fade_body.visible = false
		return
	for node in fade_body.find_children("*", "GeometryInstance3D", true, false):
		var piece := node as GeometryInstance3D
		if piece.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			piece.transparency = maxf(piece.transparency, 1.0 - alpha)
