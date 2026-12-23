extends MeshInstance3D
## What an attacker shows of a blow on its way (`Actor.telegraph`): a glint
## along the edge for a light, a glow filling the weapon for a heavy, a
## cross-shaped flare at the raised knee or the hook for a blow no guard stops. It rides
## the moving weapon, hand or foot each frame and goes out when the blow
## lands or is let go. In the world only, the same from every camera; view
## only (`ActorSkin` hangs one the first time its body tells anything).

const SHADER := preload("res://assets/shaders/strike_tell.gdshader")
const KINDS := {Actor.TELL_LIGHT: 0, Actor.TELL_HEAVY: 1, Actor.TELL_UNBLOCKABLE: 2}
const KNEES := ["LowerLeg.L", "LowerLeg.R"]
const FISTS := ["Wrist.L", "Wrist.R"]

## No tell is drawn for a body further off than this (m): its sound does not
## carry there either.
var range_m := 30.0
## A light's glint runs the weapon's length in this long (s), or in the
## windup when that is shorter.
var glint_time := 0.24
## The top of a long weapon lit, at most (m): a spear's head, not its shaft.
var lit_length := 0.95
## The lit length round a bare hand (m).
var hand_length := 0.3
## Per kind: half the card's width (m), its colour and how bright.
var widths := [0.2, 0.24, 0.34]
var tints := [Color(0.85, 0.95, 1.0), Color(1.0, 0.52, 0.12), Color(1.0, 0.07, 0.04)]
var strengths := [3.0, 1.9, 1.8]

var _actor: Actor
var _skeleton: Skeleton3D
var _blade: MeleeWeapon
var _kind := 0
var _age := 0.0
var _time := 1.0
var _mat: ShaderMaterial
static var _card: QuadMesh


func setup(actor: Actor, skeleton: Skeleton3D) -> void:
	_actor = actor
	_skeleton = skeleton
	name = "StrikeTell"
	top_level = true
	if _card == null:
		_card = QuadMesh.new()
	mesh = _card
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The card is placed in the shader, round this node.
	custom_aabb = AABB(Vector3.ONE * -1.5, Vector3.ONE * 3.0)
	# On the pose just made, not last frame's: a swinging blade moves far in
	# one frame.
	if skeleton != null:
		skeleton.skeleton_updated.connect(func() -> void:
			if visible and is_instance_valid(_blade):
				_place())
	_stop()


## A blow of `kind` lands in `seconds`.
func tell(seconds: float, kind: String) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or camera.global_position.distance_to(_actor.global_position) > range_m:
		return
	_blade = _striking()
	if _blade == null:
		return
	_kind = KINDS.get(kind, 1)
	_age = 0.0
	_time = maxf(minf(seconds, glint_time) if _kind == 0 else seconds, 0.05)
	_mat.set_shader_parameter("kind", _kind)
	_mat.set_shader_parameter("half_width", widths[_kind])
	_mat.set_shader_parameter("tint", tints[_kind])
	_mat.set_shader_parameter("strength", strengths[_kind])
	visible = true
	set_process(true)
	_place()


## The kind shown now ("" for none), and its two ends in the world.
func showing() -> String:
	return KINDS.find_key(_kind) if visible else ""


func ends() -> Array[Vector3]:
	return [_mat.get_shader_parameter("from_at"), _mat.get_shader_parameter("to_at")]


func _process(delta: float) -> void:
	_age += delta
	# The blow landed, was feinted, cut off or let go: nothing left to tell.
	if _age >= _time or not is_instance_valid(_blade) or not _blade.is_winding_up() or _actor.is_dead:
		_stop()
		return
	_place()


func _stop() -> void:
	visible = false
	set_process(false)
	_blade = null


## The weapon the blow comes from: the one in hand, or the body's own fists
## for a kick with a gun out.
func _striking() -> MeleeWeapon:
	var blade := _actor.get_active_weapon() as MeleeWeapon
	return blade if blade != null and blade.is_winding_up() else _actor.kicking_weapon()


func _place() -> void:
	var at := _lit()
	global_position = (at[0] + at[1]) * 0.5
	_mat.set_shader_parameter("from_at", at[0])
	_mat.set_shader_parameter("to_at", at[1])
	_mat.set_shader_parameter("progress", clampf(_age / _time, 0.0, 1.0))
	_mat.set_shader_parameter("age", _age)


## The two ends of what is lit, in the world.
func _lit() -> Array[Vector3]:
	if _blade.is_kicking():
		var knee := _kicking_knee()
		return [knee, knee]
	var held := _blade.visual
	if held != null and held.is_inside_tree() and held.is_visible_in_tree():
		var top := _top_of(held)
		if top > 0.0:
			var tip := held.global_transform * Vector3(0.0, top, 0.0)
			if _kind == 2:
				return [tip, tip]
			return [held.global_transform * Vector3(0.0, maxf(top - lit_length, top * 0.2), 0.0), tip]
	# A bare hand, or a beast's: along the forearm's last stretch.
	var hand := _striking_hand()
	var along := _actor.get_aim_dir() * hand_length * 0.5
	return [hand - along, hand + along]


## How far up the held weapon its shown model reaches (m), 0 for none.
func _top_of(held: Node3D) -> float:
	if held.has_meta("tell_top"):
		return held.get_meta("tell_top")
	var top := 0.0
	for child in held.get_children():
		var part := child as Node3D
		if part != null and part.visible:
			top = maxf(top, Look.model_bounds(part).end.y)
	held.set_meta("tell_top", top)
	return top


## The fist that throws this blow: the lead (left) one for a combo's first
## and third, the rear one for its second and the heavy.
func _striking_hand() -> Vector3:
	var left := _blade.is_blunt() and _kind == 0 and _blade.combo_step != 2
	var at: Variant = _bone(FISTS[0 if left else 1])
	return at if at != null else _actor.hand.global_position


## The knee of the leg that kicks: whichever is out further ahead and up.
## The knee rather than the foot, which is under the view of someone looking
## the kicker in the eye.
func _kicking_knee() -> Vector3:
	var ahead := _actor.get_aim_dir()
	ahead.y = 0.0
	var best := _actor.global_position + ahead * 0.4 + Vector3.UP * 0.7
	var most := -INF
	for knee: String in KNEES:
		var at: Variant = _bone(knee)
		if at == null:
			continue
		var out: float = (at - _actor.global_position).dot(ahead) + (at as Vector3).y - _actor.global_position.y
		if out > most:
			most = out
			best = at
	return best


func _bone(bone_name: String) -> Variant:
	var bone := _skeleton.find_bone(bone_name) if _skeleton != null and is_instance_valid(_skeleton) else -1
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin if bone >= 0 else null
