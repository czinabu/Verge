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
## The furthest the body goes over a standing foot, metres, and over the one in
## front before the other closes up: any faster it stands for less time.
var over_most := 0.5
var close_most := 0.38
## A foot left this far behind the body, metres, comes up however long it was
## meant to stand (a blow threw the body on): any further its leg would drag it.
var trail_most := 0.48
## The furthest from the body a foot is set down, metres: a leg's reach, flat.
var land_most := 0.45
## The fastest a foot in the air goes past the body, m/s.
var swing_most := 11.0
## How much of the stance's own length along the travel is kept at `quick`
## (creeping, all of it), and how far short of the other the foot closing up
## comes down, metres, going ahead or back and going sideways: side by side
## they never cross.
var length_quick := 0.75
var short_ahead := 0.08
var short_aside := 0.24
## Going ahead at `quick` the feet come down this much further back under the
## body, metres, so it drives over them instead of sitting back.
var drive := 0.23
## How high a foot is lifted, metres, creeping and at `quick`.
var lift_slow := 0.03
var lift_quick := 0.075
var lift_rate := 1.6
## The body under way: how much lower it sits at `quick`, how far it rises
## and falls with each step, metres, and how far it leans into the travel,
## radians.
var sink := 0.08
var bob := 0.016
var lean := 0.13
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

## How the feet stand to each other, the left from the right, evened out over
## the turns of the blows (which would change the leading foot mid step).
var _between := Vector3.ZERO
var _through: Array[float] = [0.0, 0.0]
## Where in its own step each foot in the air left the ground.
var _off: Array[float] = [0.0, 0.0]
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
	_between = homes[0] - homes[1]
	leading = 0 if _between.dot(way) >= 0.0 else 1
	_close = _closes(velocity.length())
	var down := _down(velocity.length())
	_off = [down, down]
	phase = _nearest_phase(down)


## A step on by `delta`: `homes` is where the stance has each ball now,
## `body` where the body is, `velocity` how it goes over the ground, `carried`
## what the ground itself moved, `aside` how far that is sideways (0..1) and
## `forward` how far ahead (-1..1). `until` is how long until a blow lands
## (below 0 none) and `on` the foot it is thrown off.
func advance(delta: float, homes: Array[Vector3], body: Vector3, velocity: Vector3, carried: Vector3, aside: float, forward: float, until := -1.0, on := 0) -> void:
	var speed := velocity.length()
	var share := clampf(speed / quick, 0.0, 1.0)
	way = velocity / maxf(speed, 0.001)
	pace = move_toward(pace, share, delta * 6.0)
	var down := _down(speed)
	_close = _closes(speed)
	_between = _between.lerp(homes[0] - homes[1], 1.0 - exp(-4.0 * delta))
	var ahead := (homes[0] - homes[1]).dot(way)
	var leads := 0 if _between.dot(way) > 0.0 else 1
	if leads != leading and absf(_between.dot(way)) > 0.1:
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
	var on_by := delta / time
	phase = fposmod(phase + on_by, 1.0)
	var apart := ahead if leading == 0 else -ahead
	# The body goes on over the foot in front while the other closes up.
	var spread := maxf(absf(apart) * lerpf(1.0, length_quick, share), speed * _close * time + lerpf(short_ahead, short_aside, aside))
	for i in 2:
		var front := i == leading
		var here := fposmod(phase - (0.0 if front else _close), 1.0)
		at[i] += carried
		var behind := body - at[i]
		behind.y = 0.0
		if not up[i] and here > 0.8:
			# Set down a touch early: its next step is not begun yet.
			here = 0.0
		var strained := here > 0.04 and behind.dot(way) > 0.0 and behind.length() > trail_most
		if here < down and not (strained or (up[i] and _off[i] < here)):
			up[i] = false
			_through[i] = 0.0
			lift[i] = move_toward(lift[i], 0.0, lift_rate * delta)
			at[i].y = homes[i].y
			continue
		if not up[i] or here < _off[i]:
			up[i] = true
			_off[i] = minf(here, down)
		_through[i] = (here - _off[i]) / (1.0 - _off[i])
		var was := _gone((here - on_by - _off[i]) / (1.0 - _off[i]))
		var now := _gone(_through[i])
		# Where the body will have it as it comes down, half its time on the
		# ground ahead of its own place.
		var place := homes[i] + way * (spread - apart) * (0.5 if front else -0.5) + way * speed * down * time * 0.5
		place -= way * drive * share * maxf(forward, 0.0)
		var under := Vector3(body.x, place.y, body.z)
		place = under + (place - under).limit_length(land_most) + velocity * (1.0 - here) * time
		var step := (place - at[i]) * clampf((now - was) / maxf(1.0 - was, 0.001), 0.0, 1.0)
		at[i] += velocity * delta + (step - velocity * delta).limit_length(swing_most * delta)
		at[i].y = homes[i].y
		lift[i] = move_toward(lift[i], sin(_through[i] * PI) * lerpf(lift_slow, lift_quick, share), lift_rate * delta)


## How far the body is off its stance's height now, metres: lowest as the
## feet come together under it, highest as they are thrown apart.
func height() -> float:
	return pace * (-sink + bob * cos(TAU * (phase + 0.12)))


## How much of its way a foot has gone, `through` (0..1) its time in the air:
## off the ground at once, or it trailed the body further yet, and still going
## as it is set down, or it hung out in front of the body before that.
static func _gone(through: float) -> float:
	var t := clampf(through, 0.0, 1.0)
	return t * (1.25 + t * (0.05 - 0.3 * t))


func _down(speed: float) -> float:
	var share := clampf(speed / quick, 0.0, 1.0)
	return minf(lerpf(down_slow, down_quick, share), over_most / maxf(speed * lerpf(time_slow, time_quick, share), 0.001))


func _closes(speed: float) -> float:
	var share := clampf(speed / quick, 0.0, 1.0)
	return minf(lerpf(close_slow, close_quick, share), close_most / maxf(speed * lerpf(time_slow, time_quick, share), 0.001))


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
