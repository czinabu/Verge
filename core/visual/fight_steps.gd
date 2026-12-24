extends RefCounted
## A fighter's footwork on the move (docs/systems/melee.md "Fighting
## footwork"): the guarded shuffle under the fists and blades whose clips
## have the legs (`MeleeClips._step_feet`). The foot on the side the body goes
## to reaches out first, the other pushes off and closes up behind it, and
## they never pass each other, so whichever way the body goes it stays in its
## stance, square to the foe, ready to throw from either hand.
##
## Worked out in the world, not keyed: a foot on the ground stays exactly
## where it stands while the body goes over it, and one in the air heads for
## where the body will be when it lands, so any pace, any way and any turn has
## its steps. Only says where the balls of the feet are; the legs are laid by
## `MeleeClips`. View only.

## How long one whole step (both feet) takes, seconds, creeping and at
## `quick` m/s and over, and the share of it each foot is on the ground.
var time_slow := 0.5
var time_quick := 0.29
var down_slow := 0.62
var down_quick := 0.30
var quick := 6.0
## How far into the step the foot closing up behind comes down, creeping and
## at `quick`.
var close_slow := 0.36
var close_quick := 0.22
## How much of the stance's own length along the travel is kept at `quick`
## (creeping, all of it), and how far short of the other the foot closing up
## comes down, metres, going ahead or back and going sideways: side by side
## they never cross.
var length_quick := 0.75
var short_ahead := 0.08
var short_aside := 0.2
## Going ahead at `quick` the feet come down this much further back under the
## body, metres, so it drives over them instead of sitting back.
var drive := 0.14
## How high a foot is lifted, metres, creeping and at `quick`.
var lift_slow := 0.03
var lift_quick := 0.075
## The body under way: how much lower it sits at `quick`, how far it rises
## and falls with each step, metres, and how far it leans into the travel,
## radians.
var sink := 0.08
var bob := 0.016
var lean := 0.10
## A blow lands as the foot it is thrown off is set down: the steps hurry or
## wait for it by no more than this.
var hurry := 1.5
var wait := 0.8

## Where each ball is now in the world, and whether it is in the air.
var at: Array[Vector3] = [Vector3.INF, Vector3.INF]
var up: Array[bool] = [false, false]
var lift: Array[float] = [0.0, 0.0]
## How far through the step the body is (0..1): the leading foot comes down
## at 0.
var phase := 0.0
## The foot (0 the left, 1 the right) that leads the way the body goes.
var leading := 0
## How far into its travelling pose the body is (0..1), and the way it goes.
var pace := 0.0
var way := Vector3.ZERO
var running := false

var _through: Array[float] = [0.0, 0.0]
var _close := 0.36


## How far foot `i` is through the air (0..1), below 0 standing.
func air(i: int) -> float:
	return _through[i] if up[i] else -1.0


func stop() -> void:
	running = false
	pace = 0.0
	lift = [0.0, 0.0]


## Takes over feet standing at `balls`, in the air (`through` 0..1) or down
## (below 0), going `velocity`.
func start(balls: Array[Vector3], through: Array[float], homes: Array[Vector3], velocity: Vector3) -> void:
	running = true
	at = balls.duplicate()
	for i in 2:
		up[i] = through[i] >= 0.0
		_through[i] = maxf(through[i], 0.0)
	way = velocity.normalized()
	leading = 0 if (homes[0] - homes[1]).dot(way) >= 0.0 else 1
	_close = lerpf(close_slow, close_quick, clampf(velocity.length() / quick, 0.0, 1.0))
	phase = _nearest_phase(_down(velocity.length()))


## A step on by `delta`: `homes` is where the stance has each ball now,
## `velocity` how the body goes over the ground, `carried` what the ground
## itself moved, `aside` how far that is sideways (0..1)
## and `forward` how far ahead (-1..1). `until` is how long until a blow lands (below 0 none) and
## `on` the foot it is thrown off.
func advance(delta: float, homes: Array[Vector3], velocity: Vector3, carried: Vector3, aside: float, forward: float, until := -1.0, on := 0) -> void:
	var speed := velocity.length()
	var share := clampf(speed / quick, 0.0, 1.0)
	way = velocity / maxf(speed, 0.001)
	pace = move_toward(pace, share, delta * 6.0)
	var down := _down(speed)
	_close = lerpf(close_slow, close_quick, share)
	var between := homes[0] - homes[1]
	var ahead := between.dot(way)
	var leads := 0 if ahead > 0.0 else 1
	if leads != leading and absf(ahead) > 0.06:
		leading = leads
		phase = _nearest_phase(down)
	var time := lerpf(time_slow, time_quick, share)
	var rate := 1.0
	if until > 0.0:
		var goal := 0.0 if on == leading else _close
		var left := fposmod(goal - phase, 1.0)
		var usual := until / time
		if absf(left + 1.0 - usual) < absf(left - usual):
			left += 1.0
		rate = clampf(left / usual, wait, hurry)
	time /= rate
	phase = fposmod(phase + delta / time, 1.0)
	var apart := absf(ahead)
	# The body goes on over the foot in front while the other closes up.
	var spread := maxf(apart * lerpf(1.0, length_quick, share), speed * _close * time + lerpf(short_ahead, short_aside, aside))
	for i in 2:
		var front := i == leading
		var here := fposmod(phase - (0.0 if front else _close), 1.0)
		at[i] += carried
		if here < down:
			up[i] = false
			_through[i] = 0.0
			lift[i] = 0.0
			at[i].y = homes[i].y
			continue
		var through := (here - down) / (1.0 - down)
		if not up[i] or through < _through[i] - 0.5:
			up[i] = true
			_through[i] = 0.0
		var was := smoothstep(0.0, 1.0, _through[i])
		var now := smoothstep(0.0, 1.0, maxf(through, _through[i]))
		# Where the body will have it as it comes down, half its time on the
		# ground ahead of its own place.
		var place := homes[i] + way * (spread - apart) * (0.5 if front else -0.5)
		place += velocity * (1.0 - through) * (1.0 - down) * time + way * speed * down * time * 0.5
		place -= way * drive * share * maxf(forward, 0.0)
		at[i] = at[i].lerp(place, clampf((now - was) / maxf(1.0 - was, 0.001), 0.0, 1.0))
		at[i].y = homes[i].y
		_through[i] = maxf(through, _through[i])
		lift[i] = sin(_through[i] * PI) * lerpf(lift_slow, lift_quick, share)


## How far the body is off its stance's height now, metres: lowest as the
## feet come together under it, highest as they are thrown apart.
func height() -> float:
	return pace * (-sink + bob * cos(TAU * (phase + 0.12)))


func _down(speed: float) -> float:
	return lerpf(down_slow, down_quick, clampf(speed / quick, 0.0, 1.0))


## The place in the step the feet are nearest to as they are: a foot in the
## air goes on through it, two standing ones start with the leading foot.
func _nearest_phase(down: float) -> float:
	var best := 0.0
	var least := INF
	for n in 40:
		var p := n / 40.0
		var cost := 0.0
		for i in 2:
			var here := fposmod(p - (0.0 if i == leading else _close), 1.0)
			if here < down:
				cost += 1.0 + _through[i] if up[i] else 0.0
			else:
				var through := (here - down) / (1.0 - down)
				cost += absf(through - _through[i]) if up[i] else 0.35 + through * 2.0
		if not up[0] and not up[1]:
			cost += 0.2 * fposmod(down - p, 1.0)
		# The feet the wrong way round for the way it goes (out of a run, or
		# turned back): the one to lead is brought round first.
		if (at[leading] - at[1 - leading]).dot(way) < 0.0 and fposmod(p, 1.0) < down:
			cost += 1.5
		if cost < least:
			least = cost
			best = p
	return best
