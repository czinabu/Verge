extends RefCounted
## The roads of the Concourse's air traffic (`megacity.gd`), view only: each
## a closed loop round the deck that bends past the towers in its way and
## rises or dips past the skyways, and the cars on it. Worked out once, as
## plain numbers; `skycar.gdshader` flies the cars along them.

## Points round a road, evenly spaced along it.
const POINTS := 512
## Bearings a road is worked out at.
const STEPS := 360
## The least room between the middle of a road and a tower or a skyway (m):
## the outermost cars fly `STREAMS` off the middle and wander a little.
const CLEAR := 17.0
const CLEAR_OVER := 11.0
## Room aimed for over that, which the smoothing may eat into.
const SPARE := 7.0
## No bend tighter than this if it can be helped (m).
const EASY := 60.0
## A tower counts from this far over its roof.
const HEADROOM := 14.0
## How far a road may swing from its radius (m), and the tracks weighed there.
const SWING := 120.0
const TRACK := 6.0
const TRACKS := 41
## The four streams of a road: [way round, right of the road's middle (m),
## over it (m), share of the road's speed]. Each keeps to its own right, the
## slower one outside and lower.
const STREAMS := [
	[1.0, 5.0, 1.4, 1.12],
	[1.0, 10.0, -1.6, 0.92],
	[-1.0, 5.0, 1.4, 1.12],
	[-1.0, 10.0, -1.6, 0.92],
]
## The least gap from nose to nose: so many metres and so many seconds.
const GAP := 11.0
const GAP_TIME := 0.18
## How much longer each craft is than a car (m): car, van, bus, hauler
## (numbered as in `skycraft.gd`).
const LONGER: Array[float] = [0.0, 1.0, 7.4, 11.2]
## The clock the shader runs on starts over after this long (s): a road is
## lapped a whole number of times in it, so nothing jumps.
const HOUR := 3600.0


## A road about `radius` out and `height` up, never nearer than `inside`.
## `solids`: [middle, how far out it reaches, top] of each tower. `spans`:
## [end, end] of each skyway.
static func route(radius: float, height: float, inside: float, solids: Array, spans: Array) -> PackedVector3Array:
	var towers: Array = []
	for solid: Array in solids:
		var at: Vector3 = solid[0]
		var out := Vector2(at.x, at.z).length()
		var room: float = solid[1] + CLEAR + SPARE
		if solid[2] + HEADROOM > height and absf(out - radius) < room + SWING and room < out:
			towers.append([atan2(at.x, -at.z), out, room, 1.0])
	var r := _way_through(radius, inside, towers)
	# Pass each tower on the side the way through goes, in wide curves.
	for tower: Array in towers:
		tower[3] = 1.0 if r[posmod(roundi(tower[0] / TAU * STEPS), STEPS)] >= tower[1] else -1.0
	var reach := maxi(1, int(18.0 / (TAU * radius / STEPS)))
	for turn in 24:
		r = _smooth(r, reach)
		for i in STEPS:
			r[i] = maxf(r[i], inside)
		for tower: Array in towers:
			_past(r, tower)
	r = _smooth(r, reach)
	reach = maxi(2, int(45.0 / (TAU * radius / STEPS)))
	var h := PackedFloat32Array()
	h.resize(STEPS)
	h.fill(height)
	var over: Array = []
	for span: Array in spans:
		for i in STEPS:
			var a := _on(r, i)
			var b := _on(r, i + 1)
			var from: Vector3 = span[0]
			var to: Vector3 = span[1]
			var hit: Variant = Geometry2D.segment_intersects_segment(Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(from.x, from.z), Vector2(to.x, to.z))
			if hit != null and absf(from.y - height) < CLEAR_OVER + SPARE:
				over.append([i, from.y, 1.0 if height >= from.y else -1.0])
	for turn in 30:
		h = _smooth(h, reach)
		for i in STEPS:
			h[i] = lerpf(h[i], height, 0.08)
		for hop: Array in over:
			var wide := maxi(2, int(16.0 / (TAU * radius / STEPS)))
			for k in range(-wide, wide + 1):
				var i := posmod(int(hop[0]) + k, STEPS)
				var edge: float = hop[1] + hop[2] * (CLEAR_OVER + SPARE * 0.6)
				h[i] = maxf(h[i], edge) if hop[2] > 0.0 else minf(h[i], edge)
	h = _smooth(h, maxi(1, reach / 4))
	var ring := PackedVector3Array()
	for i in STEPS:
		ring.append(_on(r, i) + Vector3(0, h[i], 0))
	return _even(ring)


## The least room (m) between a road and the walls of the towers it passes.
static func room(road: PackedVector3Array, solids: Array) -> float:
	var least := INF
	for solid: Array in solids:
		var at := Vector2(solid[0].x, solid[0].z)
		var out := at.length()
		for p in road:
			# Cheap first: most of a road is nowhere near a given tower.
			if absf(p.x - at.x) < solid[1] + least and solid[2] + 4.0 > p.y and out > 0.0:
				least = minf(least, Vector2(p.x, p.z).distance_to(at) - solid[1])
	return least


## The radius (m) of a road's tightest bend.
static func tightest(road: PackedVector3Array) -> float:
	var least := INF
	for i in road.size():
		var on := road[(i + 4) % road.size()] - road[i]
		var turn := (road[i] - road[posmod(i - 4, road.size())]).angle_to(on)
		if turn > 0.0001:
			least = minf(least, on.length() / turn)
	return least


## The best road near `radius`: where towers stand too close for one, a
## little further out or in may be a way with room and easy bends.
static func find(radius: float, height: float, inside: float, solids: Array, spans: Array) -> PackedVector3Array:
	var best := PackedVector3Array()
	var most := -INF
	for shift: float in [0.0, 18.0, -18.0, 36.0, 54.0, -36.0]:
		var road := route(radius + shift, height, inside, solids, spans)
		var worth := minf(room(road, solids) / CLEAR, tightest(road) / EASY)
		if worth > most:
			most = worth
			best = road
		if most >= 1.0:
			break
	return best


## Pushes the road out of one tower's way.
static func _past(r: PackedFloat32Array, bend: Array) -> void:
	var out: float = bend[1]
	var room: float = bend[2]
	var middle: float = bend[0] / TAU * STEPS
	var wide := int(ceil(asin(minf(room / out, 1.0)) / TAU * STEPS))
	for k in range(int(middle) - wide, int(middle) + wide + 2):
		var off := (k - middle) * TAU / STEPS
		var half := room * room - pow(out * sin(off), 2.0)
		if half <= 0.0:
			continue
		var i := posmod(k, STEPS)
		var edge: float = out * cos(off) + bend[3] * sqrt(half)
		r[i] = maxf(r[i], edge) if bend[3] > 0.0 else minf(r[i], edge)


## The easiest way round between the towers: at each bearing how far out to
## be, swinging as little as it can and keeping off the walls. Every way is
## weighed at once, bearing by bearing, twice round so its ends meet.
static func _way_through(radius: float, inside: float, towers: Array) -> PackedFloat32Array:
	var steps := clampi(int(TAU * radius / 14.0), 120, STEPS)
	var stride := TAU * radius / steps
	var cost := PackedFloat32Array()
	cost.resize(steps * TRACKS)
	for k in TRACKS:
		var off := (k - TRACKS / 2) * TRACK
		var dear := pow(off / SWING, 2.0) * 1.5 + (1000.0 if radius + off < inside else 0.0)
		for i in steps:
			cost[i * TRACKS + k] = dear
	for tower: Array in towers:
		var middle: float = tower[0] / TAU * steps
		var room: float = tower[2] + 10.0
		var wide := int(ceil(asin(minf(room / tower[1], 1.0)) / TAU * steps))
		for i in range(int(middle) - wide, int(middle) + wide + 2):
			var turn := (i - middle) * TAU / steps
			for k in TRACKS:
				var out := radius + (k - TRACKS / 2) * TRACK
				var gap := sqrt(maxf(out * out + tower[1] * tower[1] - 2.0 * out * tower[1] * cos(turn), 0.0))
				if gap < room:
					cost[posmod(i, steps) * TRACKS + k] += 2.0 * (room - gap) / 10.0 + (40.0 if gap < tower[2] - SPARE else 0.0)
	var most := clampi(int(stride * 0.5 / TRACK), 1, 4)
	var best := PackedFloat32Array()
	best.resize(TRACKS)
	var came := PackedInt32Array()
	came.resize(steps * 2 * TRACKS)
	for i in steps * 2:
		var next := PackedFloat32Array()
		next.resize(TRACKS)
		for k in TRACKS:
			var least := INF
			var from := k
			for j in range(maxi(k - most, 0), mini(k + most, TRACKS - 1) + 1):
				var here := best[j] + absf(j - k) * 0.35
				if here < least:
					least = here
					from = j
			next[k] = least + cost[(i % steps) * TRACKS + k]
			came[i * TRACKS + k] = from
		best = next
	var k := 0
	for j in TRACKS:
		if best[j] < best[k]:
			k = j
	var way := PackedFloat32Array()
	way.resize(steps)
	for i in range(steps * 2 - 1, -1, -1):
		# The second time round is kept, but for the end, where the first joins it.
		if i >= steps / 2 and i < steps + steps / 2:
			way[i % steps] = radius + (k - TRACKS / 2) * TRACK
		k = came[i * TRACKS + k]
	var out := PackedFloat32Array()
	for i in STEPS:
		var at := float(i) / STEPS * steps
		out.append(lerpf(way[int(at) % steps], way[(int(at) + 1) % steps], at - int(at)))
	return out


static func _on(r: PackedFloat32Array, i: int) -> Vector3:
	var a := TAU * posmod(i, STEPS) / STEPS
	return Vector3(sin(a), 0, -cos(a)) * r[posmod(i, STEPS)]


## Each value the mean of those within `reach` of it, twice over.
static func _smooth(values: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	var out := values
	for pass_ in 2:
		var from := out
		out = PackedFloat32Array()
		out.resize(STEPS)
		var sum := 0.0
		for k in range(-reach, reach + 1):
			sum += from[posmod(k, STEPS)]
		for i in STEPS:
			out[i] = sum / (reach * 2 + 1)
			sum += from[(i + reach + 1) % STEPS] - from[posmod(i - reach, STEPS)]
	return out


## The loop again in `POINTS` points, the same way apart along it.
static func _even(ring: PackedVector3Array) -> PackedVector3Array:
	var along := PackedFloat32Array([0.0])
	for i in ring.size():
		along.append(along[i] + ring[i].distance_to(ring[(i + 1) % ring.size()]))
	var out := PackedVector3Array()
	var at := 0
	for k in POINTS:
		var s := along[-1] * k / POINTS
		while along[at + 1] < s:
			at += 1
		var f := (s - along[at]) / maxf(along[at + 1] - along[at], 0.0001)
		out.append(ring[at].lerp(ring[(at + 1) % ring.size()], f))
	return out


static func length(road: PackedVector3Array) -> float:
	var sum := 0.0
	for i in road.size():
		sum += road[i].distance_to(road[(i + 1) % road.size()])
	return sum


## The roads as the shader reads them: one a row, its length in the alpha.
static func texture(roads: Array[PackedVector3Array]) -> ImageTexture:
	var image := Image.create_empty(POINTS, maxi(roads.size(), 1), false, Image.FORMAT_RGBAF)
	for row in roads.size():
		var loop := length(roads[row])
		for i in POINTS:
			var p := roads[row][i]
			image.set_pixel(i, row, Color(p.x, p.y, p.z, loop))
	return ImageTexture.create_from_image(image)


## The craft on road `row`: [origin, custom, craft] each, the first two as
## `skycar.gdshader` reads them. All of a stream go at one speed, so none
## runs through another; they bunch up and leave gaps, as traffic does. The
## long ones keep to the slow outer streams, with more room.
static func cars(row: int, loop: float, count: int, speed: float, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	for stream: Array in STREAMS:
		var pace := roundf(speed * float(stream[3]) * HOUR / loop) * loop / HOUR
		var many := int(count * 0.5 * rng.randf_range(0.8, 1.2))
		var kinds: Array[int] = []
		var rooms := PackedFloat32Array()
		var gaps := PackedFloat32Array()
		var sum := 0.0
		var taken := 0.0
		for i in many:
			var kind := _kind(rng, stream[1] > 7.0)
			# From the middle of the one before to its own.
			var room := GAP + pace * GAP_TIME + LONGER[kind] * 0.5
			room += LONGER[kinds[-1]] * 0.5 if i > 0 else LONGER.max() * 0.5
			if taken + room + many - i > loop:
				break
			kinds.append(kind)
			rooms.append(room)
			taken += room
			# Mostly close behind the one before, now and then a long gap.
			var gap := rng.randf() * 0.4 if rng.randf() < 0.72 else rng.randf_range(1.0, 5.0)
			gaps.append(gap)
			sum += gap
		var spare := loop - taken
		var at := rng.randf() * loop
		for i in kinds.size():
			at += rooms[i] + gaps[i] / maxf(sum, 0.001) * spare
			out.append([Vector3(stream[1], stream[2], pace), Color(row, fposmod(at, loop), rng.randf(), stream[0]), kinds[i]])
	return out


## What flies next: mostly cars, a van now and then, the long ones outside.
static func _kind(rng: RandomNumberGenerator, outer: bool) -> int:
	var roll := rng.randf()
	if outer:
		return 2 if roll < 0.09 else (3 if roll < 0.19 else (1 if roll < 0.36 else 0))
	return 1 if roll < 0.13 else 0


## Where a car of `cars` is at `clock` seconds, near enough to aim a camera
## at (the shader adds a little wander): -Z is ahead of it.
static func place(road: PackedVector3Array, car: Array, clock: float) -> Transform3D:
	var loop := length(road)
	var origin: Vector3 = car[0]
	var custom: Color = car[1]
	var at := fposmod(custom.g + clock * origin.z * custom.a, loop) / loop * POINTS
	var i := int(at)
	var from := road[i % POINTS]
	var to := road[(i + 1) % POINTS]
	var ahead := (to - from).normalized() * custom.a
	var turn := Basis.looking_at(ahead, Vector3.UP)
	return Transform3D(turn, from.lerp(to, at - i) + turn.x * origin.x + Vector3(0, origin.y, 0))
