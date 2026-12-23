class_name FlightCue
extends MeshInstance3D
## A small mark a helmet shows just under where you look in the last moment
## before a rig's timing window opens (DESIGN.md "Flight cue"): a thin ring
## with a second closing on it, one amber ring while the press counts, and a
## blink of white when you hit it. Nothing shows at any other time: Caleb
## found a ribbon along the flight path, larger rings and a climbing tone far
## too distracting, so keep it this small and this brief. With no working
## helmet on there is no mark and no sound (his call too).
##
## In the world, not on the screen: placed from the body's own eyes, as drawn,
## and look, so first and third person show the same mark. Your own only. View only: it
## reads `FlightPath` and changes nothing. `Hud.Wrist` mounts it; the phone's
## "Flight timing mark" toggle (`GameSettings.flight_cue`) turns it off. One
## mesh and one draw, only while it shows.

const GameSettings := preload("res://core/settings/game_settings.gd")
const REST := Color(0.6, 0.95, 1.0)
const OPEN := Color(1.0, 0.72, 0.22)

## How far ahead of the eyes it stands (m; far enough that the camera over
## the shoulder sees it by the crosshair too) and how far under the look
## (radians), clear of the crosshair.
var ahead := 20.0
var under := 0.075
## Its radius, how far out the closing ring starts, and half a line's
## width (m).
var radius := 0.3
var out := 0.3
var line := 0.06
## It shows this long before a window opens (s), and this strongly.
var lead := 0.35
var alpha := 0.7
## Seconds a hit blinks for, and how loud its sound is (dB).
var hit_time := 0.18
var hit_db := -16.0

var path := FlightPath.new()
## A hit's blink, 1 falling to 0.
var flash := 0.0

var _rings := ImmediateMesh.new()
var _rig: FlightRig
var _on := false


func _init() -> void:
	top_level = true
	mesh = _rings
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/flight_cue.gdshader")
	material_override = mat
	global_transform = Transform3D.IDENTITY


## Whether `p`'s flight is read at all: flying with a working helmet on, and
## nothing else in front of the eyes (the phone, the watch's card, the sights).
static func wanted(p: Actor, controller: PlayerController, card_up: bool) -> bool:
	if not GameSettings.flight_cue or controller == null or controller.phone_out or card_up or controller.sighted:
		return false
	return FlightHolo.flying(p) and p.visor.working()


## Reads the way ahead and draws the mark. Called each frame by `Hud.Wrist`.
func update(p: Actor, on: bool, delta: float) -> void:
	_on = on
	_listen(p.flight if p != null else null)
	flash = maxf(0.0, flash - delta / maxf(hit_time, 0.01))
	if on:
		path.read(p)
	else:
		path.forget()
		flash = 0.0
	visible = on and (flash > 0.0 or path.opens < lead)
	_rings.clear_surfaces()
	if not visible:
		return
	var look := Basis.from_euler(Vector3(p.cmd.pitch - under, p.cmd.yaw, 0.0))
	var skin := p.get_node_or_null("Skin")
	var eyes: Variant = skin.call("eye_point", look) if skin != null and skin.has_method("eye_point") else null
	var middle: Vector3 = (eyes if eyes != null else p.get_eye_position()) - look.z * ahead
	_rings.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	if flash > 0.0:
		_ring(middle, look, radius, line * 1.3, Color(Color.WHITE, flash))
	elif path.is_open():
		_ring(middle, look, radius, line * 1.3, Color(OPEN, 1.0))
	else:
		var far := path.opens / lead
		_ring(middle, look, radius, line, Color(REST, alpha * (1.0 - far)))
		_ring(middle, look, radius + out * far, line, Color(REST, alpha * (1.0 - far)))
	_rings.surface_end()


## Follows the worn rig's own word that a technique was hit.
func _listen(rig: FlightRig) -> void:
	if is_instance_valid(_rig) and rig == _rig:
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
	if not _on:
		return
	flash = 1.0
	Sfx.play("flight_hit", null, hit_db)


## A ring round `middle`, facing back along `look`.
func _ring(middle: Vector3, look: Basis, wide: float, half: float, ink: Color) -> void:
	var steps := 20
	for i in steps:
		var a := look.x * cos(TAU * i / steps) + look.y * sin(TAU * i / steps)
		var b := look.x * cos(TAU * (i + 1) / steps) + look.y * sin(TAU * (i + 1) / steps)
		for corner: Array in [[a, -1.0], [a, 1.0], [b, 1.0], [a, -1.0], [b, 1.0], [b, -1.0]]:
			_rings.surface_set_color(ink)
			_rings.surface_set_uv(Vector2(corner[1], 0.0))
			_rings.surface_add_vertex(middle + (corner[0] as Vector3) * (wide + half * float(corner[1])))
