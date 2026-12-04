class_name Ability
extends Node
## An active ability on a cooldown, set up from an item's stats like any other
## gear. The `effect` stat picks what it does:
##   "blink"   - step instantly in the aim direction, stopping short of walls.
##   "barrier" - for a few seconds, bullets and melee hits do less damage.
##   "pulse"   - a shockwave that hurts and staggers everyone close by.
## Abilities are triggered by `ActorCommand.ability_pressed`, so bots and remote
## players can use them the same way the local player does.
##
## A press first charges the chip for `windup` seconds (the wrist flicks and
## the port flares, `ChipView`), so others can see it coming; then it fires.
## A stagger or death while it charges calls it off, and the chip rests for
## `called_off_rest`. The signals below are what the view shows; they fire
## on every machine that simulates the actor, the same as the effect.

signal activated(effect: String)
## The press was taken: the chip charges for `windup` seconds, then fires.
signal charging(effect: String)
## A charge was called off (a stagger or death) before it fired.
signal called_off
## Phase Step carried the actor from `from` to `to` (feet).
signal blinked(from: Vector3, to: Vector3)
## Shock Pulse went off; `reached` holds where each body it reached stood.
signal pulsed(reached: PackedVector3Array)
## The barrier (or a blink's shield) took the sting out of a hit at `at`.
signal shielded(at: Vector3)
## The cooldown ran out: the chip is ready again.
signal recharged

var actor: Actor
var item_id := ""
var display_name := "No ability"
## False until an ability item is equipped.
var enabled := false

var effect := ""
var cooldown := 10.0
## Blink: how far the step carries.
var blink_range := 9.0
## Blink: seconds of barrier-strength protection on arrival (a mastery variant).
var blink_shield := 0.0
## Barrier: how long it lasts and the share of damage it removes.
var duration := 4.0
var damage_reduction := 0.6
## Pulse: reach, damage and how long targets are staggered.
var pulse_radius := 6.5
var pulse_damage := 18.0
var pulse_stagger := 1.3

## Seconds a press charges before the chip fires (data, per chip).
var windup := 0.0
## The rest a chip takes when its charge is called off.
var called_off_rest := 3.0

var cooldown_left := 0.0
var active_left := 0.0
## Seconds left charging, or 0 when not.
var windup_left := 0.0


func tick(delta: float) -> void:
	var was_cooling := cooldown_left > 0.0
	cooldown_left = maxf(0.0, cooldown_left - delta)
	active_left = maxf(0.0, active_left - delta)
	if windup_left > 0.0:
		if actor == null or actor.is_dead or actor.stagger_left > 0.0 or not enabled:
			windup_left = 0.0
			cooldown_left = minf(cooldown_left, called_off_rest)
			called_off.emit()
		else:
			windup_left = maxf(0.0, windup_left - delta)
			if windup_left <= 0.0:
				_fire()
	elif was_cooling and cooldown_left <= 0.0 and enabled:
		recharged.emit()


func is_ready() -> bool:
	return enabled and cooldown_left <= 0.0 and windup_left <= 0.0


func is_winding() -> bool:
	return windup_left > 0.0


## How far through its charge the chip is (0..1), or 0 when not charging.
func charge() -> float:
	return 1.0 - windup_left / windup if windup_left > 0.0 and windup > 0.0 else 0.0


func is_active() -> bool:
	return active_left > 0.0


## Uses the ability if it is off cooldown: charges it for `windup`, or
## fires it at once with none. Returns true if the press was taken.
func activate() -> bool:
	if not is_ready() or actor == null or actor.is_dead:
		return false
	if effect not in ["blink", "barrier", "pulse"]:
		push_warning("Ability: unknown effect '%s'" % effect)
		return false
	# The chip rests from the press, so a second press while it charges does nothing.
	cooldown_left = cooldown
	if windup > 0.0:
		windup_left = windup
		charging.emit(effect)
		return true
	_fire()
	return true


func _fire() -> void:
	match effect:
		"blink":
			_blink()
			active_left = blink_shield
		"barrier":
			active_left = duration
		"pulse":
			_pulse()
	actor.notice.emit(display_name)
	activated.emit(effect)


## Called for every hit on the actor, after the weapon's guard.
func modify_incoming(info: DamageInfo) -> void:
	if effect in ["barrier", "blink"] and is_active() and info.kind in ["bullet", "melee", "slam", "pulse"]:
		info.amount *= 1.0 - damage_reduction
		shielded.emit(info.position)


func status_text() -> String:
	if not enabled:
		return ""
	if is_winding():
		return "%s  charging" % display_name
	if is_active():
		return "%s  active %.1f" % [display_name, active_left]
	if cooldown_left > 0.0:
		return "%s  %.1f" % [display_name, cooldown_left]
	return "%s  ready" % display_name


func _blink() -> void:
	var dir := actor.get_aim_dir()
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	var from := actor.get_eye_position()
	var distance := blink_range
	if actor.is_inside_tree():
		var query := PhysicsRayQueryParameters3D.create(from, from + dir * blink_range, Actor.LAYER_WORLD)
		var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			distance = maxf(0.0, from.distance_to(hit.position) - 0.8)
	var from_feet := actor.global_position
	var to := actor.global_position + dir * distance
	if actor.is_inside_tree():
		# The step is measured from the eyes, so on a slope or aiming down the
		# feet can end up under the ground. Stand them back on it.
		var head := to + Vector3(0, from.y - actor.global_position.y, 0)
		var down := PhysicsRayQueryParameters3D.create(head, to, Actor.LAYER_WORLD)
		var floor_hit := actor.get_world_3d().direct_space_state.intersect_ray(down)
		if not floor_hit.is_empty():
			to.y = floor_hit.position.y + 0.05
	actor.global_position = to
	# Arrive without the fall speed you left with.
	actor.velocity.y = maxf(actor.velocity.y, 0.0)
	blinked.emit(from_feet, to)


func _pulse() -> void:
	if not actor.is_inside_tree():
		return
	var seen := Combat.positions_seen_by(actor)
	var reached := PackedVector3Array()
	for node in actor.get_tree().get_nodes_in_group("actors"):
		var other := node as Actor
		if other == null or other == actor or other.is_dead or not Raid.together(actor, other):
			continue
		var at: Vector3 = seen.get(other, other.global_position)
		if at.distance_to(actor.global_position) > pulse_radius:
			continue
		reached.append(other.global_position)
		var info := DamageInfo.make(pulse_damage, actor, "pulse", at)
		if Combat.deal(other, info) and not other.is_dead:
			other.stagger(pulse_stagger)
	pulsed.emit(reached)
