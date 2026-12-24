class_name FlightGhost
extends Node3D
## The flier you chase, and the eye on your own body while your flight is
## taped: what the base's flight drills (`FlightDrills`) and the ring races
## (`RingView`) share. The ghost is a copy of the body you wear on a
## skeleton of its own, held the way a `FlightTape` says: one mesh, one
## draw, light only. View only.
##
## Caleb found the first flight cues far too distracting, so there is never
## more than one, and it keeps faint.

const INK := Color(0.6, 0.95, 1.0)
const FLASH := Color(1.0, 0.72, 0.22)

## How bright it is, and how long (s) and how brightly it flares when its
## technique is hit.
static var strength := 0.5
var flare_time := 0.35
var flare_strength := 1.4
## The flight it is flying, or null.
var tape: FlightTape
var body: Skeleton3D
## How the watched body is held now, for `FlightTape.record`.
var held := []

var _flier: Actor
var _skeleton: Skeleton3D
var _size := Vector3.ONE
var _mat: ShaderMaterial


## Reads how `flier` is held from now on. Read in the skeleton's own
## `skeleton_updated`, or the arms' work is not in it.
func watch(flier: Actor) -> void:
	unwatch()
	_flier = flier
	var skin := flier.get_node_or_null("Skin")
	_skeleton = skin.find_child("Skeleton3D", true, false) as Skeleton3D if skin != null else null
	if _skeleton != null:
		_skeleton.skeleton_updated.connect(_note_pose)
		_note_pose()


func _note_pose() -> void:
	if is_instance_valid(_flier) and is_instance_valid(_skeleton):
		held = FlightTape.pose_of(_skeleton, _flier.global_position, _flier.cmd.yaw)


func unwatch() -> void:
	if is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_note_pose):
		_skeleton.skeleton_updated.disconnect(_note_pose)
	_skeleton = null
	_flier = null
	held = []


## Puts the body the watched flier wears on `p_tape`'s flight, in the space
## of this node's parent.
func fly(p_tape: FlightTape) -> void:
	clear()
	tape = p_tape
	if tape == null or not Look.enabled or _skeleton == null:
		return
	var source := _flier.get_node("Skin").call("shadow_copy") as MeshInstance3D
	if source == null:
		return
	body = Skeleton3D.new()
	body.name = "Ghost"
	for i in _skeleton.get_bone_count():
		body.add_bone(_skeleton.get_bone_name(i))
	for i in _skeleton.get_bone_count():
		body.set_bone_parent(i, _skeleton.get_bone_parent(i))
		body.set_bone_rest(i, _skeleton.get_bone_rest(i))
	body.reset_bone_poses()
	_size = _skeleton.global_basis.get_scale()
	var shape := MeshInstance3D.new()
	shape.mesh = source.mesh
	shape.skin = source.skin
	shape.transform = source.transform
	shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = light()
	shape.material_override = _mat
	body.add_child(shape)
	add_child(body)
	shape.skeleton = shape.get_path_to(body)
	tape.pose(body, 0.0, _size)


## The light a ghost is drawn in.
static func light() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/flight_ghost.gdshader")
	mat.set_shader_parameter("tint", INK)
	mat.set_shader_parameter("strength", strength)
	return mat


func clear() -> void:
	if is_instance_valid(body):
		body.queue_free()
	body = null
	_mat = null
	tape = null


## Shows it `time` seconds into its flight, gone once that is over.
func show_at(time: float) -> void:
	if not is_instance_valid(body):
		return
	body.visible = time <= tape.seconds()
	tape.pose(body, time, _size)
	var since := time - tape.hit_at
	var flare := 1.0 - since / flare_time if tape.hit_at >= 0.0 and since >= 0.0 and since < flare_time else 0.0
	_mat.set_shader_parameter("tint", INK.lerp(FLASH, flare))
	_mat.set_shader_parameter("strength", lerpf(strength, flare_strength, flare))
