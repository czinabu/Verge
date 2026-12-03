extends RefCounted
## The whole body in flight (Caleb's ask: dynamic, smooth flight that uses
## the whole skeleton and makes flying fun). A layer `ActorSkin` lays over
## its flight poses, view only and read from the simulated actor, so remote
## players match and both views show the same body:
##
## - The spine arches. Lying out in a glide, a boost or a cruise the back
##   arches like a skydiver's box (`arch_flat`): hips lead, chest and head
##   up. A dive cups it the other way (`arch_dive`), streamlined. Flying
##   forward on boots the chest lifts into the lean (`arch_hero`), and on
##   the jets the chest sits proud (`arch_hang`). Spread over the spine's
##   bones, so the back bends rather than hinging at one joint.
## - A hover floats. Hanging on the jets or the boots, the body is never
##   frozen: it breathes (`float_rate` cycles a second, the chest
##   `float_chest` radians), bobs `float_bob` metres, and the legs paddle
##   slowly against each other (`float_legs`) with the arms drifting
##   (`float_arms`), like a diver treading air.
## - The wind buffets. Past `buffet_from` m/s the limbs shake a little in
##   the airstream, more the faster, up to `buffet` at `buffet_full` m/s:
##   speed is felt in the body, not only seen in the ground running by.
## - The arms brake. Slowing hard on the jets or the boots with the hands
##   free, the arms swing out wide, palms to the wind (`brake_arm`, body
##   frame as `ActorSkin.glide_arm`), full at `brake_full` m/s² (the suit
##   flier's stop: arms thrown out, body flared back).
## - Powered flight banks. Flying forward on boots, the whole body rolls
##   into a turn as a glide does (`hero_bank` of the real bank for the turn).

## Radians the back arches over the spine's bones (positive lifts the chest
## toward the body's back).
var arch_flat := 0.32
var arch_dive := -0.1
var arch_hero := 0.22
var arch_hang := 0.06
var float_rate := 0.4
var float_chest := 0.035
var float_bob := 0.014
var float_legs := 0.09
var float_arms := 0.06
var buffet_from := 12.0
var buffet_full := 30.0
var buffet := 0.05
var brake_arm := Vector3(0.95, -0.4, -0.25)
var brake_full := 9.0
var hero_bank := 0.8

## The float's phase (radians round), how far into the float the body is
## (0..1, eased in as the hover settles), how hard the wind buffets now
## (0..1), how hard the flight is braking (0..1), and the buffet's clock.
var phase := 0.0
var floating := 0.0
var wind := 0.0
var brake := 0.0
var clock := 0.0
var _seed := 0.0
var _vel_was := Vector3.ZERO


func _init(seed_value := 0.0) -> void:
	# Each body floats on its own beat, so a squad's hover is not in step.
	_seed = seed_value
	phase = fmod(seed_value * 2.399, TAU)


## Moves the layer on by `delta`: how far into the float, the wind and the
## brake. `hanging` is how far the body hangs on the jets (0..1), `free` how
## free the arms are of a weapon (0..1), `velocity` the actor's, world.
func step(delta: float, hanging: float, velocity: Vector3, airborne: bool) -> void:
	if delta <= 0.0:
		return
	clock += delta
	var level := Vector2(velocity.x, velocity.z).length()
	# Floating is for a hover held still or drifting slowly.
	var calm := 1.0 - smoothstep(3.0, 8.0, level)
	floating = move_toward(floating, hanging * calm if airborne else 0.0, 1.5 * delta)
	phase = wrapf(phase + TAU * float_rate * delta, 0.0, TAU)
	var air := velocity.length()
	wind = move_toward(wind, smoothstep(buffet_from, buffet_full, air) if airborne else 0.0, 2.0 * delta)
	# Braking: the speed along the way it flies falling away.
	var slowing := 0.0
	if airborne and _vel_was.length() > 2.0:
		var along := _vel_was.normalized()
		slowing = maxf(0.0, (_vel_was.dot(along) - velocity.dot(along)) / delta)
	var want := clampf(slowing / maxf(brake_full, 0.1), 0.0, 1.0) * hanging
	# Out fast, back in slowly: the arms hold the flare a moment.
	brake = move_toward(brake, want, (6.0 if want > brake else 1.8) * delta)
	_vel_was = velocity


## The back's arch now (radians), from how the body flies: `flat` lying out
## (0..1), `dive` how far into a dive (0..1), `hero` how far into the boots'
## forward flight, `hang` on the jets, and `free` of a weapon (0..1).
func arch(flat: float, dive: float, hero: float, hang: float, free: float) -> float:
	var lying := lerpf(arch_flat, arch_dive, dive) * flat
	var upright := (arch_hero * hero + arch_hang * hang) * (1.0 - flat)
	var breath := float_chest * sin(phase) * floating
	# Aiming, the chest stays on the gun: only a little of it shows.
	return (lying + upright) * lerpf(0.3, 1.0, free) + breath * free


## How far the body bobs up and down in the float, metres.
func bob() -> float:
	return float_bob * sin(phase + 0.6) * floating


## The float's and the wind's swing for leg `i` (0 or 1), body frame
## (x out to its side, y up the body, z back), to add to its direction.
func leg_offset(i: int) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	var paddle := float_legs * sin(phase + PI * float(i)) * floating
	return Vector3(0.0, 0.0, paddle) + _shake(i * 2) * side


## The same for arm `i` (0 the off arm, 1 the gun arm), mirrored to its side.
func arm_offset(i: int) -> Vector3:
	var drift := float_arms * floating
	var swing := Vector3(sin(phase * 1.0 + 1.3 + float(i)) * 0.5, 0.0, sin(phase + float(i) * PI)) * drift
	return swing + _shake(5 + i * 3)


## A limb's shake in the airstream: two quick waves out of step, per limb.
func _shake(k: int) -> Vector3:
	if wind <= 0.001:
		return Vector3.ZERO
	var t := clock + _seed + float(k) * 0.37
	var a := sin(t * 41.0) * 0.6 + sin(t * 67.0 + 1.1) * 0.4
	var b := sin(t * 53.0 + 2.3) * 0.6 + sin(t * 29.0) * 0.4
	return Vector3(a * 0.5, 0.0, b) * buffet * wind
