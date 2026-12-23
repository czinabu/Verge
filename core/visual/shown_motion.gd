class_name ShownMotion
extends Node
## Shows a body between physics ticks (view only). Bodies move 60 times a
## second; a faster screen would show them, and a camera riding them, in
## steps. For each drawn frame this puts its parent (an `Actor` or a
## vehicle) where it is between its last two ticks, so everything posed or
## placed from it (the skin, held weapons, the camera) reads the same smooth
## place, and puts it back where the simulation left it just before the next
## tick (`SceneTree.physics_frame`), so nothing simulated ever sees it.
##
## `Look` adds one to every actor and vehicle it dresses, so a headless
## server has none. The player's own body also turns with the mouse every
## frame (`live_yaw`, set by `PlayerController`), not only every tick.

## A move further than this in one tick is a jump (a teleport, a respawn),
## shown at once.
const JUMP := 3.0

## The yaw (radians) to show the body at this frame, or NAN to take it from
## the ticks. Set each frame by the controller of the player's own body.
var live_yaw := NAN

## A step up or down (a curb, a stair, `Actor.step_height`) takes the body
## to its new height in one tick. It is shown rising to it instead, on
## a critically damped spring of `STEP_PULL` a second, so a run up a flight is
## one smooth climb. Less than `STEP_LEAST` m in a tick beyond the slope
## underfoot is no step.
const STEP_LEAST := 0.04
const STEP_MOST := 0.45
const STEP_PULL := 20.0
## A step down sets off at this share of the spring's own pace: from rest at
## every step, a run down a flight was shown ever further over it, the feet
## out of reach of the steps.
const STEP_DOWN_KICK := 1.3

var _body: Node3D
## How far over (or under) its place the body is shown for the steps it took.
var _step_left := 0.0
var _step_speed := 0.0
var _stood := false
var _tick := -1
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
## Where the simulation left the body, and where it is being shown, while
## the two differ.
var _true := Transform3D.IDENTITY
var _shown := Transform3D.IDENTITY
var _swapped := false
var _skin: Node


func _ready() -> void:
	_body = get_parent() as Node3D
	# Before the skin poses from the body and the camera follows it.
	process_priority = -100
	if _body != null:
		_to = _body.global_transform
		_from = _to
	get_tree().physics_frame.connect(restore)


func _exit_tree() -> void:
	restore()
	if get_tree().physics_frame.is_connected(restore):
		get_tree().physics_frame.disconnect(restore)


## The body back where the simulation left it, unless something else has
## moved it since it was shown.
func restore() -> void:
	if _swapped and is_instance_valid(_body) and _body.is_inside_tree() \
			and _body.global_transform.is_equal_approx(_shown):
		_body.global_transform = _true
	_swapped = false


func _process(delta: float) -> void:
	if _step_left != 0.0 or _step_speed != 0.0:
		# Stepped exactly, so a long frame is safe.
		var push := (_step_speed + _step_left * STEP_PULL) * delta
		var fade := exp(-STEP_PULL * delta)
		_step_left = (_step_left + push) * fade
		_step_speed = (_step_speed - push * STEP_PULL) * fade
		if absf(_step_left) < 0.0005 and absf(_step_speed) < 0.01:
			_step_left = 0.0
			_step_speed = 0.0
	show_at(Engine.get_physics_frames(), Engine.get_physics_interpolation_fraction())


## Shows the body `fraction` of the way from its tick before `ticks` to it.
func show_at(ticks: int, fraction: float) -> void:
	if _body == null or not is_instance_valid(_body) or not _body.is_inside_tree():
		return
	var at_shown := _swapped and _body.global_transform.is_equal_approx(_shown)
	var now := _true if at_shown else _body.global_transform
	_swapped = false
	if ticks != _tick:
		var steady := ticks == _tick + 1 and _to.origin.distance_to(now.origin) < JUMP + _pace()
		_from = _to if steady else now
		_to = now
		_tick = ticks
		_take_step(steady)
	# A thinned body steps several ticks at once, and one drawn as a far
	# copy (`ActorSkin.far`, past 60 m) shows nothing a tick's step would
	# move visibly: both are shown where they stand.
	var thinned: bool = _body is Actor and ((_body as Actor).tick_every > 1 or _drawn_far())
	var shown := now if thinned else _from.interpolate_with(_to, clampf(fraction, 0.0, 1.0))
	if thinned:
		_step_left = 0.0
		_step_speed = 0.0
	shown.origin.y += _step_left
	if not is_nan(live_yaw):
		shown.basis = Basis(Vector3.UP, live_yaw).scaled(now.basis.get_scale())
		live_yaw = NAN
	if shown.is_equal_approx(now):
		# Setting a body's place tells every node under it, its whole skin:
		# only when it is not already there.
		if at_shown:
			_body.global_transform = now
		return
	_true = now
	_shown = shown
	_body.global_transform = shown
	_shown = _body.global_transform
	_swapped = true


## How far the body's own velocity carries it in a tick (m): a ship at full
## speed covers more than `JUMP` and is still only flying.
func _pace() -> float:
	var body := _body as CharacterBody3D
	return body.velocity.length() / float(Engine.physics_ticks_per_second) if body != null else 0.0


## Notes a step the body took this tick (`STEP_LEAST`), so it is shown from
## the height it was at.
func _take_step(steady: bool) -> void:
	var actor := _body as Actor
	var stands := actor != null and actor.vehicle == null and actor.airborne_time <= 0.0 and actor.vault_left <= 0.0 \
			and actor.is_on_floor()
	var stood := _stood
	_stood = stands
	if not steady or not stands or not stood:
		if not steady:
			_step_left = 0.0
			_step_speed = 0.0
		return
	var went := _to.origin - _from.origin
	went.y -= actor.get_platform_velocity().y / float(Engine.physics_ticks_per_second)
	var under := actor.get_floor_normal()
	# The round foot on a step's edge reads as steep ground: no more of the
	# rise is the slope's than walkable ground gives at this pace.
	var most := Vector2(actor.velocity.x, actor.velocity.z).length() / float(Engine.physics_ticks_per_second)
	if under.angle_to(Vector3.UP) > actor.floor_max_angle:
		# Going down over a step's edge (`Actor._step_down`): no slope at all.
		most = 0.0
	var slope := clampf(-(under.x * went.x + under.z * went.z) / maxf(under.y, 0.5), -most, most)
	var rise := went.y - clampf(went.y, minf(slope, 0.0), maxf(slope, 0.0))
	if absf(rise) < STEP_LEAST or absf(rise) > STEP_MOST:
		return
	_from.origin.y += rise
	_step_left -= rise
	if rise < 0.0:
		_step_speed += rise * STEP_PULL * STEP_DOWN_KICK


## Whether the body's skin is drawn as a far copy (`FarBodies`) just now.
func _drawn_far() -> bool:
	if _skin == null or not is_instance_valid(_skin):
		_skin = _body.get_node_or_null("Skin")
		if _skin == null:
			return false
	return _skin.get("far") == true


## The shown motion of `body`, or null where nothing dresses it.
static func of(body: Node) -> ShownMotion:
	return body.get_node_or_null("ShownMotion") as ShownMotion if body != null else null
