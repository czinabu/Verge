class_name FlightRibbon
extends MeshInstance3D
## A short ribbon of light the watch throws along the way your momentum
## takes you while you fly (DESIGN.md "Flight ribbon"): two rails that close
## in as a rig's timing window nears, the stretch where the press counts lit
## amber with chevrons running along it, and a white pulse down it when you
## hit it. When that stretch reaches you, press. As a window nears, a small
## ring stands ahead of you with a wider one closing on it: they meet as it
## opens. A ring on the ground marks where a fall comes down. With it all
## goes a tone that climbs as the window nears.
##
## In the world, not on the screen: the same ribbon in first and third
## person, at the body's place, hidden by whatever stands before it. Your own
## only: nobody else sees or hears it. View only: it reads `FlightPath` and
## changes nothing. `Hud.Wrist` mounts it; the phone's "Flight path ribbon"
## toggle (`GameSettings.flight_ribbon`) puts the light out, not the tone. One mesh
## and one draw a frame.

const GameSettings := preload("res://core/settings/game_settings.gd")

## The ribbon runs this far over the body's feet (m), under the eyes and
## along the belly of a prone body; lower on a skate, over the ground.
var lift := 0.35
var skate_lift := -0.8
## It starts this far along the way (m), clear of the body, and is whole
## `fade_in` m on.
var clear := 1.8
var fade_in := 3.0
## Half its width (m), wide with no window near and with one open.
var wide := 0.55
var tight := 0.2
## How much of it shows at rest, and with a window near.
var rest_alpha := 0.32
var near_alpha := 0.95
## Under this speed (m/s) it has nothing to say.
var least_speed := 7.0
## The ring where you would come down (m).
var ring_radius := 0.8
## The timing rings: how far ahead of the eyes they stand (m), the small
## one's radius, how far out the closing one starts, and how far off the look
## they may stand (radians): on the way ahead, unless that way (a steep
## dive's) is further out of sight. Nearness from which they show.
var tell_ahead := 6.0
var tell_radius := 0.42
var tell_out := 1.3
var tell_off := 0.21
var tell_from := 0.3
var fade_time := 0.2
var flash_time := 0.5
## The tone: its loudness far from a window and at it (dB), its pitch the
## same, and how near a window must be to be heard.
var tone_far_db := -34.0
var tone_near_db := -15.0
var tone_low := 0.55
var tone_high := 1.5
var tone_from := 0.35
var hit_db := -9.0

var path := FlightPath.new()
## How far in the light is, 0 to 1, and the flash of a hit, 1 falling to 0.
var shown := 0.0
var flash := 0.0

var _strip := ImmediateMesh.new()
var _mat: ShaderMaterial
var _rig: FlightRig
var _tone: AudioStreamPlayer
## Eased, so the rails close in rather than jump.
var _near := 0.0


func _init() -> void:
	top_level = true
	mesh = _strip
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 4.0


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/shaders/flight_ribbon.gdshader")
	material_override = _mat
	global_transform = Transform3D.IDENTITY
	var stream := Sfx.get_stream("flight_tone")
	if stream != null:
		_tone = AudioStreamPlayer.new()
		_tone.stream = stream
		_tone.volume_db = -80.0
		add_child(_tone)


## Whether `p`'s flight is read at all: flying, with nothing else in front of
## the eyes (the phone, the watch's card, the sights).
static func wanted(p: Actor, controller: PlayerController, card_up: bool) -> bool:
	if controller == null or controller.phone_out or card_up or controller.sighted:
		return false
	return FlightHolo.flying(p)


## Reads the way ahead and draws it, from the watch at `watch`. Called each
## frame by the watch.
func update(p: Actor, on: bool, watch: Vector3, delta: float) -> void:
	_listen(p.flight if p != null else null)
	flash = maxf(0.0, flash - delta / maxf(flash_time, 0.01))
	if on:
		path.read(p)
	else:
		path.forget()
	var near := path.nearness()
	_near = lerpf(_near, near, 1.0 - exp(-14.0 * delta))
	_sound(near)
	var lit := on and GameSettings.flight_ribbon and p.velocity.length() >= least_speed
	shown = move_toward(shown, 1.0 if lit else 0.0, delta / maxf(fade_time, 0.01))
	visible = lit and shown > 0.0 and path.points.size() > 1
	_strip.clear_surfaces()
	if not visible:
		return
	_mat.set_shader_parameter("flash", flash)
	_draw(p, watch)


## Follows the worn rig's own word that a technique was hit.
func _listen(rig: FlightRig) -> void:
	if rig == _rig and is_instance_valid(_rig):
		return
	for was: Signal in _hits(_rig):
		if was.is_connected(_on_hit):
			was.disconnect(_on_hit)
	_rig = rig
	for hit: Signal in _hits(rig):
		hit.connect(_on_hit)


static func _hits(rig: Variant) -> Array[Signal]:
	if not is_instance_valid(rig):
		return []
	var f := rig as FlightRig
	return [f.late_burn_fired, f.slope_kick_fired, f.wall_chain_fired, f.flip_fired, f.clean_pull_fired, f.wingover_fired]


func _on_hit() -> void:
	flash = 1.0
	Sfx.play("flight_hit", null, hit_db)


func _sound(near: float) -> void:
	if _tone == null:
		return
	var share := clampf((near - tone_from) / (1.0 - tone_from), 0.0, 1.0)
	if share <= 0.0:
		if _tone.playing:
			_tone.stop()
		return
	_tone.volume_db = lerpf(tone_far_db, tone_near_db, sqrt(share))
	_tone.pitch_scale = lerpf(tone_low, tone_high, share)
	if not _tone.playing:
		_tone.play()


func _draw(p: Actor, watch: Vector3) -> void:
	var up := Vector3.UP * (skate_lift if p.flight.is_skating else lift)
	var level := Vector3(p.velocity.x, 0.0, p.velocity.z)
	# Straight up or down there is no way across but the body's own.
	var across := level.normalized().cross(Vector3.UP) if level.length() > 1.5 else p.global_basis.x
	var alpha := shown * maxf(lerpf(rest_alpha, near_alpha, _near), flash)
	var half := lerpf(wide, tight, _near)
	var gone := 0.0
	var first := Vector3.INF
	var last := path.points.size() - 1
	_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var a_was := Vector3.ZERO
	var b_was := Vector3.ZERO
	var look_was := Vector4.ZERO
	var started := false
	for i in last + 1:
		var at := path.points[i] + up
		if i > 0:
			gone += path.points[i].distance_to(path.points[i - 1])
		if gone < clear:
			continue
		if i > 0 and i < last:
			var going := path.points[i + 1] - path.points[i - 1]
			going.y = 0.0
			if going.length() > 0.2:
				across = going.normalized().cross(Vector3.UP)
		var t := i * FlightPath.step()
		var lit := _lit_at(t)
		var show := alpha * clampf((gone - clear) / fade_in + 0.15, 0.0, 1.0)
		# It fades out at its far end unless it ends on the ground.
		if path.landing == Vector3.INF:
			show *= clampf((last - i) / 4.0, 0.0, 1.0)
		if first == Vector3.INF:
			first = at
		var a := at - across * half
		var b := at + across * half
		var look := Vector4(gone, half, lit, show)
		if started:
			_quad(a_was, b_was, a, b, look_was, look)
		started = true
		a_was = a
		b_was = b
		look_was = look
	if first != Vector3.INF and watch.distance_to(first) < 6.0:
		# The faint beam it is thrown on.
		var side := (first - watch).cross(Vector3.UP).normalized() * 0.005
		var faint := Vector4(0.0, 0.005, 0.0, alpha * 0.2)
		_quad(watch - side, watch + side, first - side, first + side, faint, faint)
	if path.landing != Vector3.INF and -p.velocity.y > 3.0:
		_ring(path.landing + path.landing_normal * 0.06, path.landing_normal, ring_radius, 0.07, 1.0 if path.is_open() else 0.0, alpha)
	_draw_tell(p)
	# Never an empty surface: a way too short to draw still ends it.
	if first == Vector3.INF:
		_quad(global_position, global_position, global_position, global_position, Vector4.ZERO, Vector4.ZERO)
	_strip.surface_end()


## The timing rings, in the world ahead of the body's own eyes (never the
## camera's), so both views see the same ones: closing while a window nears,
## one thick amber ring while it is open, bursting outward on a hit.
func _draw_tell(p: Actor) -> void:
	var near := path.nearness()
	if near < tell_from and flash <= 0.0:
		return
	var look := Basis.from_euler(Vector3(p.cmd.pitch, p.cmd.yaw, 0.0)) * Vector3.FORWARD
	var way := p.velocity.normalized()
	var off := look.angle_to(way)
	if off > tell_off:
		var axis := look.cross(way)
		way = look.rotated(axis.normalized() if axis.length() > 0.001 else p.global_basis.x, tell_off)
	var middle := p.get_eye_position() + way * tell_ahead
	if flash > 0.0:
		_ring(middle, way, tell_radius + (1.0 - flash) * 1.4, 0.03 + 0.05 * flash, 2.0, shown * minf(flash * 1.5, 1.0))
		return
	if path.is_open():
		_ring(middle, way, tell_radius, 0.085, 1.0, shown)
		return
	var alpha := shown * clampf((near - tell_from) / 0.2, 0.0, 1.0)
	_ring(middle, way, tell_radius, 0.035, 0.0, alpha)
	_ring(middle, way, tell_radius + tell_out * (1.0 - near), 0.04, 1.0, alpha)


## How lit the ribbon is `t` seconds along: the stretch where the press counts.
func _lit_at(t: float) -> float:
	if path.kind == "":
		return 0.0
	var half := FlightPath.step() * 0.5
	return 1.0 if t >= path.opens - half and t <= path.closes + half else 0.0


## A ring round `middle`, facing along `n`.
func _ring(middle: Vector3, n: Vector3, radius: float, half: float, lit: float, alpha: float) -> void:
	var x := n.cross(Vector3.FORWARD if absf(n.z) < 0.9 else Vector3.RIGHT).normalized()
	var y := n.cross(x)
	var steps := 28
	for i in steps:
		var a := x * cos(TAU * i / steps) + y * sin(TAU * i / steps)
		var b := x * cos(TAU * (i + 1) / steps) + y * sin(TAU * (i + 1) / steps)
		var look := Vector4(0.0, half, lit, alpha)
		_quad(middle + a * (radius - half), middle + a * (radius + half),
				middle + b * (radius - half), middle + b * (radius + half), look, look)


## One piece of a strip, from `a`-`b` to `c`-`d`; each look is the metres
## along, the half width, how lit and how much shows.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, from: Vector4, to: Vector4) -> void:
	_corner(a, -1.0, from)
	_corner(b, 1.0, from)
	_corner(d, 1.0, to)
	_corner(a, -1.0, from)
	_corner(d, 1.0, to)
	_corner(c, -1.0, to)


func _corner(at: Vector3, side: float, look: Vector4) -> void:
	_strip.surface_set_color(Color(1.0, 1.0, 1.0, look.w))
	_strip.surface_set_uv(Vector2(side, look.x))
	_strip.surface_set_uv2(Vector2(look.y, look.z))
	_strip.surface_add_vertex(at)
