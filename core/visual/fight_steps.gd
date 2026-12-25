extends RefCounted
## A fighter's footwork on the move (docs/systems/melee.md "Fighting
## footwork"): the guarded shuffle under the fists and blades whose clips
## have the legs (`MeleeClips._step_feet`). The foot on the side the body goes
## to reaches out first, the other pushes off and closes up behind it, and
## they never pass each other, so whichever way the body goes it stays in its
## stance, square to the foe, ready to throw from either hand.
##
## Circling quickly with no blow on, it takes passing steps instead
## (`passing`): one long step after the other, the hips turned into the travel
## and the chest left on the foe. Closed up every time at that pace the feet
## pattered seven times a second.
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

## Passing steps (`passing` 1): how long a whole step of both feet takes,
## seconds, the furthest the body goes over a standing foot, how high a foot is
## lifted and how far either side of the line it goes along the feet come down,
## metres, how much lower the body sits, and how far the hips turn into the
## travel, radians.
var time_pass := 0.5
var over_pass := 0.62
var lift_pass := 0.13
var track_pass := 0.07
var sink_pass := 0.05
var turn_pass := 0.85
## How far over on the other foot's side one goes, metres, with the hips square
## and turned that far, how much further one on the ground may be left before
## it comes up, and the furthest one in the air goes from the body.
var cross_square := 0.1
var cross_turned := 0.5
var cross_give := 0.06
var air_most := 0.52
## Slower than this, m/s, one foot of a passing step is always on the ground.
var plant_under := 3.0
## How quickly it goes over to them and back, how quickly the hips come round
## and the lean goes over as the body turns back the other way, a second.
var pass_rate := 4.0
var turn_rate := 9.0
var lean_rate := 9.0
## How quickly the body comes back to its stance as it stops, a second.
var settle_rate := 12.0
## How quickly it comes to the height of a step taken up part way through, a
## second: put there at once, the head dropped 2 cm in a frame.
var ease_rate := 10.0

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
## How far over to passing steps it is (0..1), how far the hips are turned into
## the travel (radians, to the left), and the way it leans, longer the further.
var passing := 0.0
var turned := 0.0
var leaning := Vector3.ZERO

## How the feet stand to each other, the left from the right, evened out over
## the turns of the blows (which would change the leading foot mid step).
var _between := Vector3.ZERO
var _through: Array[float] = [0.0, 0.0]
## Where in its own step each foot in the air left the ground.
var _off: Array[float] = [0.0, 0.0]
var _close := 0.36
## How far the body still is off the height of its step.
var _eased := 0.0


## How far foot `i` is through the air (0..1), below 0 standing.
func air(i: int) -> float:
	return _through[i] if up[i] else -1.0


func stop() -> void:
	running = false
	lift = [0.0, 0.0]


## The body coming back up out of the steps over its feet, once they have
## stopped: dropped at once, it popped up 5 cm as the keys were let go. False
## when it is there.
func settle(delta: float) -> bool:
	if running or (pace <= 0.0 and leaning == Vector3.ZERO and turned == 0.0):
		return false
	var left := exp(-settle_rate * delta)
	pace *= left
	turned *= left
	leaning *= left
	_eased *= left
	passing = move_toward(passing, 0.0, delta * pass_rate)
	if pace < 0.01 and absf(turned) < 0.01 and leaning.length() < 0.01:
		pace = 0.0
		passing = 0.0
		turned = 0.0
		leaning = Vector3.ZERO
		_eased = 0.0
	return true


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
	_go_to(_nearest_phase(down))


## A step on by `delta`: `homes` is where the stance has each ball now,
## `body` where the body is, `velocity` how it goes over the ground, `carried`
## what the ground itself moved, `aside` how far that is sideways (0..1) and
## `forward` how far ahead (-1..1). `until` is how long until a blow lands
## (below 0 none) and `on` the foot it is thrown off. `pass_by` is how far it
## should be over to passing steps, and `facing` the way the chest faces.
func advance(delta: float, homes: Array[Vector3], body: Vector3, velocity: Vector3, carried: Vector3, aside: float, forward: float, until := -1.0, on := 0,
		pass_by := 0.0, facing := Vector3.FORWARD) -> void:
	var speed := velocity.length()
	var share := clampf(speed / quick, 0.0, 1.0)
	if speed > 0.1:
		way = velocity / speed
	pace = move_toward(pace, share, delta * 6.0)
	passing = move_toward(passing, pass_by, delta * pass_rate)
	# (The way it goes from where it faces, never more than a quarter turn:
	# going back, the hips turn as they would going ahead along the same line.)
	var off := facing.signed_angle_to(way, Vector3.UP)
	if absf(off) > PI * 0.5:
		off -= signf(off) * PI
	turned = lerpf(turned, clampf(off, -turn_pass, turn_pass) * passing, 1.0 - exp(-turn_rate * delta))
	_eased *= exp(-ease_rate * delta)
	leaning = leaning.lerp(way * pace, 1.0 - exp(-lean_rate * delta))
	var down := _down(speed)
	_close = _closes(speed)
	_between = _between.lerp(homes[0] - homes[1], 1.0 - exp(-4.0 * delta))
	var ahead := (homes[0] - homes[1]).dot(way)
	var leads := 0 if _between.dot(way) > 0.0 else 1
	if leads != leading and absf(_between.dot(way)) > 0.1:
		leading = leads
		# (Passing, either foot may lead: each goes on with the step it is on.)
		_go_to(fposmod(phase + 0.5, 1.0) if passing > 0.5 else _nearest_phase(down))
	var time := _time(share)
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
	# Passing, each comes down on its own hip's side of the line gone along.
	var across := Vector3.UP.cross(way)
	var left_side := signf(across.dot(Vector3.UP.cross(facing.rotated(Vector3.UP, turned))) + 0.001)
	if passing > 0.3 and speed < plant_under and up[0] and up[1]:
		# Pulling up or turning back it is never off the ground: the foot
		# furthest the way it was going comes down and it pushes off that.
		var plants := 0 if (at[0] - at[1]).dot(way) > 0.0 else 1
		_go_to(0.0 if plants == leading else _close)
		up[plants] = false
		_through[plants] = 0.0
	# How far a foot may stand over on the other's side: hardly at all with the
	# hips square, a whole stride with them turned into it. Turning back the
	# other way it comes in under the body as they swing round.
	var right := facing.cross(Vector3.UP).normalized()
	# (Little of it until the hips are nearly round: the thigh has no room to
	# go across under square ones, and the foot was pushed into the ground.)
	var cross := lerpf(cross_square, cross_turned, pow(clampf(absf(turned) / turn_pass, 0.0, 1.0), 3.0))
	for i in 2:
		var front := i == leading
		var here := fposmod(phase - (0.0 if front else _close), 1.0)
		at[i] += carried
		var behind := body - at[i]
		behind.y = 0.0
		if not up[i] and here > 0.8:
			# Set down a touch early: its next step is not begun yet.
			here = 0.0
		var out := 1.0 if i == 1 else -1.0
		var strained := not up[i] and out * behind.dot(right) > cross + cross_give
		strained = strained or here > 0.04 and behind.dot(way) > 0.0 and behind.length() > trail_most
		if here < down and not (strained or (up[i] and _off[i] < here)):
			up[i] = false
			_through[i] = 0.0
			lift[i] = move_toward(lift[i], 0.0, lift_rate * (1.0 + passing) * delta)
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
		var in_stride := under + way * speed * down * time * 0.5 + across * track_pass * left_side * (1.0 if i == 0 else -1.0)
		place = place.lerp(in_stride, passing)
		place = under + (place - under).limit_length(land_most) + velocity * (1.0 - here) * time
		var step := (place - at[i]) * clampf((now - was) / maxf(1.0 - was, 0.001), 0.0, 1.0)
		at[i] += velocity * delta + (step - velocity * delta).limit_length(swing_most * delta)
		var off_body := Vector3(at[i].x - body.x, 0.0, at[i].z - body.z)
		off_body += right * out * maxf(-off_body.dot(right) * out - cross, 0.0)
		off_body = off_body.limit_length(air_most)
		at[i] = Vector3(body.x + off_body.x, homes[i].y, body.z + off_body.z)
		lift[i] = move_toward(lift[i], sin(_through[i] * PI) * lerpf(lerpf(lift_slow, lift_quick, share), lift_pass, passing), lift_rate * delta)


## How far the body is off its stance's height now, metres: lowest as the
## feet come together under it, highest as they are thrown apart.
func height() -> float:
	return _bob() + _eased


func _bob() -> float:
	# (Passing, it rises and falls with each foot in turn.)
	return pace * (-lerpf(sink, sink_pass, passing) + bob * lerpf(cos(TAU * (phase + 0.12)), cos(TAU * 2.0 * (phase + 0.06)), passing))


## How much of its way a foot has gone, `through` (0..1) its time in the air:
## off the ground at once, or it trailed the body further yet, and still going
## as it is set down, or it hung out in front of the body before that.
static func _gone(through: float) -> float:
	var t := clampf(through, 0.0, 1.0)
	return t * (1.25 + t * (0.05 - 0.3 * t))


## Goes on from another part of the step, the body no higher or lower for it.
func _go_to(to: float) -> void:
	_eased += _bob()
	phase = to
	_eased -= _bob()


func _time(share: float) -> float:
	return lerpf(lerpf(time_slow, time_quick, share), time_pass, passing)


func _down(speed: float) -> float:
	var share := clampf(speed / quick, 0.0, 1.0)
	return minf(lerpf(down_slow, down_quick, share), lerpf(over_most, over_pass, passing) / maxf(speed * _time(share), 0.001))


func _closes(speed: float) -> float:
	var share := clampf(speed / quick, 0.0, 1.0)
	return lerpf(minf(lerpf(close_slow, close_quick, share), close_most / maxf(speed * _time(share), 0.001)), 0.5, passing)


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
