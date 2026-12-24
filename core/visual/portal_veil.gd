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
## light into the lane, and your body flies on through it with the camera
## following as it was, the hand-over coming the moment the camera reaches
## it (Caleb: "it doesnt
## feel like im actually walking through the portal"). `progress` runs 0 to
## 1 over `time`; `finished` is emitted once, at 1 (`THROUGH`: on reaching
## the surface).

signal finished

enum { IN, OUT, THROUGH }

const GameSettings := preload("res://core/settings/game_settings.gd")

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
## THROUGH: your own body (an actor; its "Skin" is moved, never the
## actor), carried on through the surface ahead of the camera (Caleb: "if
## im in third person already i fly through the portal").
var carry_body: Node3D = null
## How far it leans into the dive (degrees) and rises on the way (m).
var dive_lean := 18.0
var dive_lift := 0.25
var _travel := Vector3.ZERO
var _skin: Node3D = null
var _skin_local := Transform3D.IDENTITY
## Where the game last placed the view, and where this passage put it.
var _from := Transform3D.IDENTITY
var _placed := Transform3D.IDENTITY


## The way through the portal surface `surface` (a sheet `size_m` metres,
## its +Z its face): an overlay on it in `portal_surface.gdshader`, oval or
## filling the sheet, that turns into the lane, and the camera carried
## through it. Runs after the view is placed each frame
## (`process_priority`), so first and third person go through alike.
## `over`: the portal has a look of its own, which it fades in over.
func setup_through(surface: Transform3D, size_m: Vector2, oval: bool, lane: Texture2D, tint: Color, p_time: float, over := false) -> void:
	mode = THROUGH
	time = maxf(p_time, 0.01)
	_surface = surface.orthonormalized()
	at = surface.origin
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/shaders/portal_surface.gdshader")
	_mat.set_shader_parameter("lane", lane)
	_mat.set_shader_parameter("tint", tint)
	_mat.set_shader_parameter("flash", GameSettings.portal_flash)
	_mat.set_shader_parameter("oval", oval)
	_mat.set_shader_parameter("over", over)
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
	_mat.set_shader_parameter("flash", GameSettings.portal_flash)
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
	if camera == null or _sheet == null or _done:
		return
	# The view as the game placed it this frame; the passage carries it on.
	# A frame nobody placed it again starts from where the game last did.
	var from := camera.global_transform
	if _started and from.is_equal_approx(_placed):
		from = _from
	_from = from
	if not _started:
		_started = true
		# Its face toward where the camera stands.
		var side := signf(_surface.basis.z.dot(from.origin - _surface.origin))
		_facing = _surface.basis.z * (side if side != 0.0 else 1.0)
		_sheet.global_transform = Transform3D(_surface.basis, _surface.origin + _facing * 0.02)
		# Straight on from where you are, never swung round to square on
		# (Caleb: "rather than just getting dragged aside"): level, toward
		# the surface's middle, far enough that the camera reaches it.
		var to_middle := _surface.origin - from.origin
		to_middle.y = 0.0
		var dir := to_middle.normalized() if to_middle.length() > 0.01 else -_facing
		var closing := maxf(-_facing.dot(dir), 0.2)
		var gap := maxf(_facing.dot(from.origin - _surface.origin), 0.0)
		_travel = dir * (gap / closing + 0.05)
	if _skin == null and carry_body != null and is_instance_valid(carry_body):
		# Its look as the game posed it, where the actor stands.
		_skin = carry_body.get_node_or_null("Skin") as Node3D
		if _skin != null:
			_skin_local = carry_body.global_transform.affine_inverse() * _skin.global_transform
	var t := progress
	var carry := t * t * (3.0 - 2.0 * t)
	# The body flies on through, the camera with it as it was (behind it in
	# third person, at its eyes in first): it goes in first, the camera
	# after.
	var moved := _travel * carry
	# Never past the surface: what is behind the portal is never seen.
	var past := camera.near * 2.0 - _facing.dot(from.origin + moved - _surface.origin)
	if past > 0.0 and _travel.length() > 0.01:
		moved -= _travel.normalized() * past / maxf(-_facing.dot(_travel.normalized()), 0.2)
	# The rise of the dive takes the view along, or your own collar would
	# come up into it in first person.
	moved += Vector3.UP * dive_lift * sin(carry * PI)
	var spot := from.origin + moved
	# Turned gently along the way it goes, no more.
	var along := Basis.looking_at(_travel.normalized() if _travel.length() > 0.01 else -_facing, Vector3.UP)
	var view := from.basis.orthonormalized().get_rotation_quaternion()
	var turn := view.slerp(Quaternion(along.orthonormalized()), carry * 0.35)
	camera.global_transform = Transform3D(Basis(turn), spot)
	_placed = camera.global_transform
	_carry_body(moved, carry)
	_mat.set_shader_parameter("lane_mix", clampf(t / 0.45, 0.0, 1.0))
	_mat.set_shader_parameter("flare", 0.9 * clampf((t - 0.4) / 0.6, 0.0, 1.0))
	var ahead := _facing.dot(spot - _surface.origin)
	if (ahead <= camera.near * 3.0 or progress >= 1.0) and not _done:
		_mat.set_shader_parameter("lane_mix", 1.0)
		_mat.set_shader_parameter("flare", 0.9)
		_done = true
		finished.emit()


## The body's look, carried `moved` on from where it stands, leaning into
## the dive as it goes (`carry` 0 to 1). View only: the actor stays put.
func _carry_body(moved: Vector3, carry: float) -> void:
	if _skin == null or not is_instance_valid(_skin) or carry_body == null or not is_instance_valid(carry_body):
		return
	var placed := carry_body.global_transform * _skin_local
	var lean_axis := Vector3.UP.cross(_travel.normalized()) if _travel.length() > 0.01 else Vector3.RIGHT
	var lean := Basis(lean_axis.normalized(), deg_to_rad(dive_lean) * minf(carry * 2.0, 1.0)) if lean_axis.length() > 0.01 else Basis.IDENTITY
	# About the eyes, where a first-person view sits: leant about the hips,
	# the neck would swing out in front of it.
	var eyes := (carry_body as Actor).get_eye_position() if carry_body is Actor else placed.origin + Vector3.UP * 1.6
	var origin := eyes + lean * (placed.origin - eyes) + moved
	_skin.global_transform = Transform3D(lean * placed.basis, origin)
