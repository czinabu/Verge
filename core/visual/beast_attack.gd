extends Node
## Shows a beast's blows on its body (docs/systems/melee.md): the clips keyed
## in Blender for its kind (`tools/blender/creatures/attacks.py`), laid over
## whatever the walking skeleton is playing. Owned by the skin, which builds
## one for a skin with an "attack_set" and steps it with each pose.
##
## A clip is never just played through: each pose the melee's own state picks
## a clip (the side the blow comes from, or the heavy's) and a frame of it,
## the windup drawn over the melee's windup, the blow over its swing, so what
## a player reads is what is about to land. The recovery goes on from the
## frame the blow had got to and plays out even when the melee is free again
## first, a new blow blends in from the pose shown, and a windup let go of (a
## feint, a stagger) eases back.
##
## It is a layer of its own and not the animation player's: that one is held
## at a clip's frame by playing it at no speed, where its blend in from the
## stand never moves on, and a beast on its feet showed nothing at all. On
## the move the gait keeps the legs and the clip has the trunk alone.
## View only; a headless server never builds a skin.

const CreatureModel := preload("res://core/visual/creature_model.gd")
const MeleeClips := preload("res://core/visual/melee_clips.gd")
const WeaponArm := preload("res://core/visual/weapon_arm.gd")

## How quickly a blow takes the body and gives it back (a second's share).
var take_rate := 12.0
var give_rate := 5.0
## How long a new blow blends from the pose shown (seconds).
var blend_time := 0.1
## The most clip frames a second a recovery plays: a short one plays on
## after the melee is ready rather than being rushed through.
var recover_rate := 54.0
## Below this speed (m/s) the clip has the legs; above it the gait has them,
## and how long each takes to give them to the other.
var still_speed := 0.6
var legs_time := 0.12

var actor: Actor
var skeleton: Skeleton3D
## How far the clips have the body now (0..1), and its legs.
var weight := 0.0
var legs := 0.0
## The clip and frame shown, "" for none.
var clip := ""
var frame := 0.0

var _set := ""
var _fps := 30.0
## Clip name -> its animation, its marks, and [[bone, track, type, legs?]].
var _anims := {}
var _marks := {}
var _tracks := {}
## Clip name -> [[bone, its turn on each frame]] for the forelimbs.
var _arms := {}
## The pose last laid, bone -> [position, rotation], and the one a change of
## clip blends from, with how far it has blended.
var _shown := {}
var _from := {}
var _blend := 1.0
var _recovering := false
var _recover_from := 0.0
var _recover_at := 0.0


## Learns `attack_set`'s three clips; false when they are not there.
func setup(attack_set: String) -> bool:
	for side: String in ["R", "L", "Over"]:
		var name := attack_set + "_" + side
		var found := CreatureModel.attack(name)
		if found.is_empty():
			return false
		_anims[name] = found["anim"]
		_marks[name] = found["marks"]
		_fps = found["fps"]
		_learn(name)
	_set = attack_set
	var hook := WeaponArm.Hook.new()
	hook.name = "BeastAttack"
	hook.run = _lay
	skeleton.add_child(hook)
	return true


func _learn(name: String) -> void:
	var anim: Animation = _anims[name]
	var tracks := []
	for track in anim.get_track_count():
		var type := anim.track_get_type(track)
		var bone_name := String(anim.track_get_path(track)).get_slice(":", 1)
		var bone := skeleton.find_bone(bone_name)
		if bone < 0 or type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]:
			continue
		# The body's own place and turn carry the legs, so they go with them.
		tracks.append([bone, track, type, bone_name not in ["Torso", "Chest", "Neck", "Head"]])
	_tracks[name] = tracks
	var arms := []
	var turns: Dictionary = (_marks[name] as Dictionary).get("arms", {})
	for bone_name: String in turns:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var frames: Array[Quaternion] = []
		for turn: Array in turns[bone_name]:
			# From the frame they are keyed in (+Z up, -Y ahead) to the model's.
			frames.append(rest * (Quaternion(Vector3.UP, deg_to_rad(turn[1])) * Quaternion(Vector3.BACK, -deg_to_rad(turn[2]))
					* Quaternion(Vector3.RIGHT, deg_to_rad(turn[0]))))
		arms.append([bone, frames])
	_arms[name] = arms


## The clip that shows a blow of `melee`'s from the side it comes from.
func clip_for(melee: MeleeWeapon) -> String:
	if melee.attack_dir == MeleeWeapon.Dir.RIGHT:
		return _set + "_R"
	return _set + ("_L" if melee.attack_dir == MeleeWeapon.Dir.LEFT else "_Over")


## Picks the clip and frame for this pose and eases the weights, `delta`
## after the last pose.
func step(delta: float) -> void:
	var melee := actor.get_active_weapon() as MeleeWeapon if actor != null else null
	var want := wanted(melee, delta)
	if want.is_empty():
		weight = move_toward(weight, 0.0, delta * give_rate)
		if weight <= 0.0:
			clip = ""
			_shown.clear()
	else:
		if weight > 0.01 and clip != "" and (want[0] != clip or want[1] < frame - 1.0):
			# From whatever was shown, so a string of blows flows on.
			_from = _shown.duplicate(true)
			_blend = 0.0
		clip = want[0]
		frame = want[1]
		weight = move_toward(weight, 1.0, delta * take_rate)
	_blend = minf(_blend + delta / maxf(blend_time, 0.001), 1.0)
	var pace := Vector2(actor.velocity.x, actor.velocity.z).length()
	var still := not actor.is_dead and (pace < still_speed or (melee != null and melee.is_lunging() and melee.lunge_walk < still_speed))
	legs = move_toward(legs, 1.0 if still else 0.0, delta / maxf(legs_time, 0.001)) if weight > 0.0 else (1.0 if still else 0.0)


## The clip and frame `melee`'s state asks for now, [name, frame], or [] when
## the beast is not attacking.
func wanted(melee: MeleeWeapon, delta := 0.0) -> Array:
	if melee == null or actor.is_dead or actor.knocked_left > 0.0 or actor.stagger_left > 0.0:
		_recovering = false
		return []
	var key := clip_for(melee)
	var m: Dictionary = _marks[key]
	var arc := melee.swing_arc()
	if arc >= 0.0:
		_recovering = false
		return [key, MeleeClips.swing_frame(m, arc)]
	if melee.is_winding_up():
		_recovering = false
		return [key, float(m["lead"]) * melee.windup_coil()]
	# On from the frame the blow got to: the melee's recovery starts as the
	# blow lands, so by the end of the swing it is already half way through.
	var back := melee.recover_progress()
	if clip == "" or (not _recovering and frame < float(_marks[clip]["hit"])):
		return []
	m = _marks[clip]
	var ready := float(m["ready"])
	if not _recovering:
		_recovering = true
		_recover_from = frame
		_recover_at = maxf(back, 0.0)
	if frame >= ready - 0.01:
		return []
	var done := clampf((back - _recover_at) / maxf(1.0 - _recover_at, 0.01), 0.0, 1.0) if back >= 0.0 else 1.0
	return [clip, minf(lerpf(_recover_from, ready, done), frame + recover_rate * delta)]


## Lays the clip over the pose the skeleton has.
func _lay() -> void:
	if weight <= 0.0 or clip == "":
		return
	var w := smoothstep(0.0, 1.0, weight)
	var leg_w := w * smoothstep(0.0, 1.0, legs)
	var blend := smoothstep(0.0, 1.0, _blend)
	var anim: Animation = _anims[clip]
	var time := clampf(frame / _fps, 0.0, anim.length)
	for entry: Array in _tracks[clip]:
		var bone: int = entry[0]
		var amount: float = leg_w if entry[3] else w
		if entry[2] == Animation.TYPE_ROTATION_3D:
			_turn(bone, anim.rotation_track_interpolate(entry[1], time), amount, blend)
			continue
		var p := anim.position_track_interpolate(entry[1], time)
		if blend < 1.0 and _from.has(bone):
			p = (_from[bone][0] as Vector3).lerp(p, blend)
		_keep(bone, 0, p)
		if amount > 0.0:
			skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone).lerp(p, amount))
	for limb: Array in _arms[clip]:
		var frames: Array[Quaternion] = limb[1]
		var at := clampf(frame, 0.0, float(frames.size() - 1))
		var to := mini(int(at) + 1, frames.size() - 1)
		_turn(limb[0], frames[int(at)].slerp(frames[to], at - floorf(at)), w, blend)
	# A limb the last blow moved and this one does not goes back to rest.
	if blend < 1.0:
		for bone: int in _from:
			if not _laid(bone):
				var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
				skeleton.set_bone_pose_rotation(bone, rest.slerp((_from[bone][1] as Quaternion).slerp(rest, blend), w))


func _laid(bone: int) -> bool:
	for limb: Array in _arms[clip]:
		if limb[0] == bone:
			return true
	for entry: Array in _tracks[clip]:
		if entry[0] == bone:
			return true
	return false


func _turn(bone: int, to: Quaternion, amount: float, blend: float) -> void:
	if blend < 1.0 and _from.has(bone):
		to = (_from[bone][1] as Quaternion).slerp(to, blend)
	_keep(bone, 1, to)
	if amount > 0.0:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(to, amount))


func _keep(bone: int, part: int, value: Variant) -> void:
	if not _shown.has(bone):
		_shown[bone] = [Vector3.ZERO, Quaternion.IDENTITY]
	_shown[bone][part] = value
