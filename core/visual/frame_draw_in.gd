extends RefCounted
## An armor frame going on, as everyone near sees and hears it: its pieces
## digitize onto the body one after another (chest, belt, arms, legs) under
## the same light a summoned weapon does (`ActorSkin.materialize_shader`), each
## latching home in the sound ("armor_on_<weight>"). One taken off with none
## in its place is only heard ("armor_off"). View only: it watches
## `Actor.frame_id`, which every machine has, so nothing is sent for it. One
## for each `ActorSkin`, so both views see the same.
##
## Load with `const FrameDrawIn := preload("res://core/visual/frame_draw_in.gd")`.

## When (s) each group of pieces starts to come in, and how long one takes.
## The latches in the sound are timed to these (`LATCHES` in
## `assets/sounds/world/make_wear_sounds.py`): change both.
const STARTS: Array[float] = [0.0, 0.12, 0.24, 0.38]
enum { CHEST, BELT, ARMS, LEGS }
var piece_time := 0.3
## A body is dressed in this long (s) after it comes into the game (a deploy,
## a player coming into view): only a frame changed later was put on.
var dressed_after := 1.0
## Volume (dB) and reach (m) of it.
var volume_db := -5.0
var reach := 30.0

var _actor: Actor
var _frame := ""
var _age := 0.0
## Seconds into the drawing in; below 0 when there is none.
var _at := -1.0
## The light on each group, at its own point in the fade.
var _lights: Array[ShaderMaterial] = []


func _init(actor: Actor) -> void:
	_actor = actor
	_frame = actor.frame_id


func running() -> bool:
	return _at >= 0.0


## How far in (0 to 1) the group `group` is now.
func done(group: int) -> float:
	return clampf((_at - STARTS[group]) / piece_time, 0.0, 1.0) if running() else 1.0


## Each time the body is posed, after its frame is built: `parts` and `laid`
## are its pieces (`ActorSkin._frame_parts`, `_frame_laid`), `shown` false
## while a cloak draws the body its own way.
func step(delta: float, parts: Array, laid: Array, wear: RefCounted, shown: bool) -> void:
	_age += delta
	if _actor.frame_id != _frame:
		_frame = _actor.frame_id
		if _age >= dressed_after and not _actor.is_dead:
			_changed(shown)
	elif running():
		_at += delta
	if not running():
		return
	var over := _at >= STARTS[LEGS] + piece_time or not shown or _actor.is_dead or _frame == ""
	_draw(parts, laid, over)
	if over:
		_at = -1.0
		_lights.clear()
		wear.redraw()


func _changed(shown: bool) -> void:
	if _frame != "" and shown:
		_at = 0.0
	var camera := _actor.get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_to(_actor.global_position) > reach:
		return
	Sfx.play(sound_for(_frame), _actor.global_position + Vector3.UP * 1.1, volume_db, reach, 4.0)


## What putting on `id` sounds like; "" is taking armor off.
static func sound_for(id: String) -> String:
	if id == "":
		return "armor_off"
	for weight: String in ["heavy", "medium"]:
		if ItemDB.has_tag(id, "frame_" + weight):
			return "armor_on_" + weight
	return "armor_on_light"


## Which group a piece hung on `bone` comes in with.
static func group_of(bone: String) -> int:
	if bone.contains("Arm"):
		return ARMS
	if bone.contains("Leg"):
		return LEGS
	return BELT if bone == "Hips" else CHEST


func _draw(parts: Array, laid: Array, over: bool) -> void:
	var groups := {}
	for part: Variant in parts:
		if not is_instance_valid(part):
			continue
		var group := group_of((part as BoneAttachment3D).bone_name if part is BoneAttachment3D else "")
		for node in (part as Node).find_children("*", "GeometryInstance3D", true, false):
			groups[node.get_instance_id()] = group
			_light(node as GeometryInstance3D, group, over)
	for each: Variant in laid:
		# A piece drawn on the body's skin goes with the hung one it stands
		# in for; the yoke, which has none, with the chest.
		if is_instance_valid(each):
			_light(each as GeometryInstance3D, groups.get((each as Node).get_meta("of", 0), CHEST), over)


func _light(piece: GeometryInstance3D, group: int, over: bool) -> void:
	var share := 1.0 if over else done(group)
	piece.transparency = 1.0 - share
	if share >= 1.0:
		piece.material_overlay = null
		return
	if _lights.is_empty():
		for k in STARTS.size():
			var light := ShaderMaterial.new()
			light.shader = _actor.get_node("Skin").materialize_shader()
			_lights.append(light)
	_lights[group].set_shader_parameter("done", share)
	piece.material_overlay = _lights[group]
