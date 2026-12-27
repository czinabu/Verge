extends RefCounted
## The pilot's side of a ship in space (docs/systems/ships.md): turns the
## mouse and keys into the ship's `ActorCommand`, puts the camera in the
## cockpit or behind the hull, and lights the sight and the dash screen.
## `PlayerController` asks it last thing each tick (`steer`) and each frame
## (`show`); on foot, or in anything but a ship in space, it does nothing.
##
## The mouse moves a stick that stays where it is put, as in Neon Trench: the
## ring shows where, and the nose keeps turning toward it until it is back in
## the middle. The view turns with the hull, so there is no up out there.

const GameSettings := preload("res://core/settings/game_settings.gd")

## How far the mouse turns the view on foot (radians) for a full stick.
var stick_travel := 1.23
## The pilot's eyes, over the seat, and the chase camera, in the hull's frame.
var eye := Vector3(0.0, 0.72, -0.12)
var chase := Vector3(0.0, 4.2, 13.0)
## How fast the chase camera swings round after the hull (per second).
var chase_ease := 7.0
## Degrees added to the view at a stop and at top speed, on boost on top of
## that, and how fast it eases there (per second).
var still_fov := -4.0
var speed_fov := 8.0
var boost_fov := 7.0
var fov_ease := 8.0
## How far ahead the sight is projected, in metres.
var sight_at := 250.0
## The path mark: degrees off the nose where it starts to show and is fully
## there, how strong, and the least speed for it (m/s).
var path_from := 3.0
var path_full := 6.0
var path_alpha := 0.8
var path_min := 18.0

var stick := Vector2.ZERO
var _ship: Node3D
var _ref := Vector2.ZERO
var _swing := Basis.IDENTITY
var _wide := 0.0
var _ring: MeshInstance3D
var _nose: MeshInstance3D
var _path: MeshInstance3D
var _dash: Label3D
var _dash_wait := 0.0
var _was_assisted := true
var _was_cruise := false


## The ship in space `controller`'s player is at the stick of, or null.
static func ship_of(controller: PlayerController) -> Node3D:
	var actor := controller.actor
	if actor == null or not is_instance_valid(actor) or actor.is_dead or actor.vehicle == null \
			or not is_instance_valid(actor.vehicle):
		return null
	var on := actor.vehicle
	return on if on.has_method("in_space") and on.call("in_space") and on.get("rider") == actor else null


## Fills in the ship's part of this tick's command.
func steer(controller: PlayerController) -> void:
	var ship := ship_of(controller)
	if ship != _ship:
		_change(controller, ship)
	if ship == null:
		return
	var flight: ShipFlight = ship.get("space_flight")
	stick = _stick_now(controller)
	_centre(controller, flight)
	var cmd := controller.actor.cmd
	cmd.yaw = controller.yaw
	cmd.pitch = controller.pitch
	cmd.aim_dir = flight.aim_for(flight.basis, stick)
	# Held keys the command only has presses for: pressed again every tick.
	cmd.weapon_ability_pressed = Input.is_action_pressed("weapon_ability")
	cmd.rig_special_pressed = Input.is_action_pressed("rig_special")
	cmd.dash = Input.is_action_pressed("dash")
	# Ships have no guns yet, and the pilot's own stays down in the cockpit.
	cmd.primary = false
	cmd.primary_pressed = false
	cmd.secondary = false
	cmd.secondary_pressed = false
	cmd.visor_level = 0
	controller.set("_visor_level", 0)


## Places the camera and what the cockpit shows. After the controller's own
## view, which it replaces.
func show(controller: PlayerController, delta: float) -> void:
	var ship := ship_of(controller)
	if ship == null or ship != _ship:
		return
	var flight: ShipFlight = ship.get("space_flight")
	var hull := ship.global_transform
	var camera := controller.camera
	_swing = _swing.slerp(hull.basis.orthonormalized(), 1.0 - exp(-chase_ease * delta)).orthonormalized()
	if controller.active_view() == PlayerController.ViewMode.FIRST:
		var model := ship.get_node_or_null("Model") as Node3D
		var cabin := model.global_transform if model != null else hull
		# The cabin leans into a turn, and the eyes with it as far as the
		# player likes.
		var lean := clampf(GameSettings.flight_camera_motion, 0.0, 1.0)
		var look := hull.basis.orthonormalized().slerp(cabin.basis.orthonormalized(), lean)
		camera.global_transform = Transform3D(look, cabin * ((ship.get("seat_point") as Vector3) + eye))
	else:
		camera.global_transform = Transform3D(_swing, hull.origin + _swing * chase)
	# The head's own sway is not the view's here (`_on_head_posed`).
	controller.set("_eyes_weight", 0.0)
	var wide := lerpf(still_fov, speed_fov, minf(1.0, flight.velocity.length() / flight.top_speed)) + (boost_fov if flight.boosting else 0.0)
	_wide = lerpf(_wide, wide, 1.0 - exp(-fov_ease * delta))
	# Set outright: the controller eases from the last frame's angle, so
	# anything added on top of it would pile up.
	var fov := controller.wanted_base_fov() + _wide
	camera.fov = minf(fov, controller.phone_fit_fov()) if controller.phone_zoomed() else fov
	_show_sight(hull, flight, _stick_now(controller))
	_show_path(camera, hull, flight)
	_dash_wait -= delta
	if _dash_wait <= 0.0:
		_dash_wait = 0.1
		_dash.text = dash_text(flight)
	if flight.assisted != _was_assisted:
		_was_assisted = flight.assisted
		controller.actor.notice.emit("Assisted flight" if flight.assisted else "Newtonian flight: the ship drifts")
	if flight.cruise != _was_cruise:
		_was_cruise = flight.cruise
		controller.actor.notice.emit("Cruise control on" if flight.cruise else "Cruise control off")


## What the dash screen reads.
static func dash_text(flight: ShipFlight) -> String:
	var mode := " HOLD" if flight.braked and flight.assisted else " MATCH" if flight.matching else ""
	return "%d m/s%s%s\nBOOST %d%s" % [roundi(flight.velocity.length()), mode if flight.assisted else " FREE",
			" CRUISE" if flight.cruise else "", roundi(flight.boost), " LOCK" if flight.boost_locked else ""]


## The stick with the mouse's turn since the last tick on it.
func _stick_now(controller: PlayerController) -> Vector2:
	var turned := Vector2(_ref.x - controller.yaw, controller.pitch - _ref.y) / stick_travel
	return (stick + turned).clamp(-Vector2.ONE, Vector2.ONE)


## The controller's look follows the nose, so the mouse never runs into the
## end of its pitch and the pilot sits facing ahead.
func _centre(controller: PlayerController, flight: ShipFlight) -> void:
	var facing := flight.basis.get_euler()
	controller.yaw = facing.y
	controller.pitch = clampf(facing.x, -1.4, 1.4)
	_ref = Vector2(controller.yaw, controller.pitch)


func _change(controller: PlayerController, ship: Node3D) -> void:
	for node: Variant in [_ring, _nose, _path, _dash]:
		if is_instance_valid(node):
			(node as Node).queue_free()
	_ship = ship
	stick = Vector2.ZERO
	if ship == null:
		controller.pitch = 0.0
		return
	var flight: ShipFlight = ship.get("space_flight")
	_centre(controller, flight)
	_swing = flight.basis
	_wide = still_fov
	_was_assisted = flight.assisted
	_was_cruise = flight.cruise
	var ring := TorusMesh.new()
	ring.inner_radius = 6.6
	ring.outer_radius = 7.6
	_ring = _mark(controller, ring, Color(0.3, 0.85, 1.0, 0.9))
	var dot := SphereMesh.new()
	dot.radius = 1.6
	dot.height = 3.2
	_nose = _mark(controller, dot, Color(1.0, 0.75, 0.35, 0.9))
	_dash = Label3D.new()
	_dash.name = "DashScreen"
	_dash.set_meta("holo", false)
	_dash.font_size = 64
	_dash.pixel_size = 0.0006
	_dash.line_spacing = -14.0
	_dash.modulate = Color(0.02, 0.09, 0.12)
	_dash.outline_size = 0
	_dash.position = Vector3(0.0, 1.288, -1.744)
	_dash.rotation.x = -0.4
	var model := ship.get_node_or_null("Model")
	(model if model != null else ship).add_child(_dash)
	controller.actor.notice.emit("W flies out. Ctrl brakes and holds, Alt drifts, Q and E roll, T cruise, V Newtonian")


	# Four sides: a diamond, not to be taken for the stick's ring.
	var diamond := TorusMesh.new()
	diamond.inner_radius = 6.5
	diamond.outer_radius = 8.0
	diamond.rings = 4
	diamond.ring_segments = 4
	_path = _mark(controller, diamond, Color(0.65, 1.0, 0.7, path_alpha))


## A lit mark the cockpit projects out ahead: seen through anything.
func _mark(controller: PlayerController, mesh: Mesh, color: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.disable_fog = true
	mat.albedo_color = color
	var mark := MeshInstance3D.new()
	mark.mesh = mesh
	mark.material_override = mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.top_level = true
	controller.add_child(mark)
	return mark


## The path mark: where the ship is really going, while that is off the nose.
## It waits at the edge of the view when the path runs out of it.
func _show_path(camera: Camera3D, hull: Transform3D, flight: ShipFlight) -> void:
	var pace := flight.velocity.length()
	var off := rad_to_deg(flight.velocity.angle_to(-hull.basis.z)) if pace > path_min else 0.0
	var way := camera.global_basis.inverse() * flight.velocity.normalized()
	_path.visible = off > path_from and way.z < -0.05
	if not _path.visible:
		return
	var size := camera.get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(camera.fov) * 0.5) * 0.88
	var wide := tan(deg_to_rad(camera.fov) * 0.5) * size.x / maxf(size.y, 1.0) * 0.94
	var flat := Vector2(way.x, way.y) / -way.z
	flat /= maxf(1.0, maxf(absf(flat.x) / wide, absf(flat.y) / tall))
	_path.global_transform = Transform3D(camera.global_basis.orthonormalized() * Basis(Vector3.RIGHT, PI / 2.0),
			camera.global_position + camera.global_basis * Vector3(flat.x, flat.y, -1.0) * sight_at)
	var mat := _path.material_override as StandardMaterial3D
	mat.albedo_color.a = path_alpha * clampf((off - path_from) / (path_full - path_from), 0.0, 1.0)


func _show_sight(hull: Transform3D, flight: ShipFlight, at: Vector2) -> void:
	var frame := hull.basis.orthonormalized()
	# A torus lies flat: stood up to face the pilot.
	_ring.global_transform = Transform3D(frame * Basis(Vector3.RIGHT, PI / 2.0),
			hull.origin + flight.aim_for(frame, at) * sight_at)
	_nose.global_position = hull.origin - frame.z * sight_at
