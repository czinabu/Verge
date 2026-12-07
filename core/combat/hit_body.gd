class_name HitBody
extends RefCounted
## Where a body can be hit: the shapes of what you see, not its capsule.
##
## Each body is a handful of capsules ("zones") measured from its own model
## by `tools/hit_bake` and kept in `hit_shapes_data.gd`: a person's head,
## chest, hips and each limb segment; a beast's skull, trunk, tail and
## legs; a walker's hull, cannon, legs and the heat vent in its back. Each
## is tagged "head", "body", "limb" or "weak" (what the zone is: "head"
## takes the gun's `Gun.headshot_mult`, "weak" the body's
## `Actor.rear_damage_mult`).
##
## The model's skeleton is not run here: a server cannot afford to animate
## every bot, and a hit must come out the same on every machine. The bake
## measured each body in the poses the simulation itself knows (standing,
## crouched or lying low, aiming up and down), and `zones` blends between
## them from the actor's own state (`crouch`, `slide_low`, `roll_low`, `cmd.pitch`),
## turned with the body and set where its feet are. So the head is where
## the drawn head is in all of those; a walk's swing or a swing's lunge
## moves the drawn limbs a little round the zones.
##
## Headless and the same everywhere: plain data and arithmetic, nothing of
## `Look`. A body that was not baked (a player, or a new enemy before the
## bake is run again) is a person scaled to its height, and anything with
## no baked shape at all (an airship's weak spot) its own capsule.
##
## Shots find a body through `HitArea`, a ball round all of its zones on
## `Actor.LAYER_HITS`, then test the zones (`ray`). See `Combat.trace`.

const Data := preload("res://core/combat/hit_shapes_data.gd")
## The bake's poses, blended in `zones`.
const STAND := "stand"
const CROUCH := "crouch"
const UP := "up"
const DOWN := "down"
## The pitch (radians) the "up" and "down" poses were measured at.
const PITCH := Data.PITCH
## The entry a body that was not baked is measured from, scaled to its height.
const PERSON := "person"
const PERSON_HEIGHT := 1.8
## Which zone a point counts for where zones overlap, first first.
const PRIORITY := ["head", "weak", "body", "limb"]


## The key a body's shapes are kept under: its look and standing height,
## since a look grown taller (a boss) is measured on its own.
static func key_of(actor: Actor) -> String:
	return key_for(str(actor.get_meta("look", "")), actor.stand_height)


static func key_for(look: String, stand_height: float) -> String:
	return "%s@%.2f" % [look, stand_height]


## True when the body has a weak zone, so a shot is paid on it rather than
## by the direction it came from (`Actor.modify_incoming`).
static func has_weak(actor: Actor) -> bool:
	var entry: Dictionary = entry_of(actor)[0]
	return "weak" in (entry.get("tags", []) as Array)


## True when this body's own shapes were baked.
static func baked(actor: Actor) -> bool:
	return Data.SHAPES.has(key_of(actor))


## The baked entry for `actor` and the scale it is used at: its own, else
## the person's scaled to its height, else {} (its capsule).
static func entry_of(actor: Actor) -> Array:
	var own: Variant = Data.SHAPES.get(key_of(actor))
	if own != null:
		return [own, 1.0]
	var look := str(actor.get_meta("look", ""))
	if look in Data.CAPSULE_LOOKS:
		return [{}, 1.0]
	return [Data.SHAPES.get(PERSON, {}), actor.stand_height / PERSON_HEIGHT]


## The body's zones where it stands now (or with its feet at `feet`, where a
## shooter saw it: `Combat.positions_seen_by`), in world space, as
## [[tag, a, b, radius], ...].
static func zones(actor: Actor, feet: Variant = null) -> Array:
	var at: Vector3 = actor.global_position if feet == null else feet
	var turn := Basis(Vector3.UP, actor.global_rotation.y)
	var out: Array = []
	if actor.vehicle != null:
		# Seated: the measured poses stand, so a rider keeps its capsule.
		return _capsule(actor, at, turn)
	var found := entry_of(actor)
	var entry: Dictionary = found[0]
	if entry.is_empty():
		return _capsule(actor, at, turn)
	var scale: float = found[1]
	var low := clampf(maxf(maxf(actor.crouch, actor.slide_low), actor.roll_low()), 0.0, 1.0)
	var pitch := clampf(actor.cmd.pitch / PITCH, -1.0, 1.0)
	var stand: Array = entry[STAND]
	var crouch: Array = entry.get(CROUCH, stand)
	var lean_key := UP if pitch > 0.0 else DOWN
	var leans := entry.has(lean_key) and pitch != 0.0
	var lean: Array = entry.get(lean_key, stand)
	var tags: Array = entry["tags"]
	for i in tags.size():
		var j := i * 3
		var a: Vector3 = stand[j].lerp(crouch[j], low)
		var b: Vector3 = (stand[j + 1] as Vector3).lerp(crouch[j + 1], low)
		var r: float = lerpf(stand[j + 2], crouch[j + 2], low)
		if leans:
			var w := absf(pitch) * (1.0 - low)
			a += ((lean[j] as Vector3) - (stand[j] as Vector3)) * w
			b += ((lean[j + 1] as Vector3) - (stand[j + 1] as Vector3)) * w
		out.append([tags[i], at + turn * (a * scale), at + turn * (b * scale), r * scale])
	return out


## The upright capsule the body moves with, its top `Actor.HEAD_SIZE` the
## head for a person (and nothing for a machine part).
static func _capsule(actor: Actor, at: Vector3, _turn: Basis) -> Array:
	var height := actor.body_height()
	var r := actor.body_radius
	var look := str(actor.get_meta("look", ""))
	if look in Data.CAPSULE_LOOKS or height < Actor.HEAD_SIZE * 3.0:
		return [["body", at + Vector3.UP * r, at + Vector3.UP * maxf(height - r, r), r]]
	var neck := height - Actor.HEAD_SIZE
	var head_r := Actor.HEAD_SIZE * 0.5
	return [["body", at + Vector3.UP * r, at + Vector3.UP * maxf(neck - r * 0.5, r), r],
			["head", at + Vector3.UP * (neck + head_r), at + Vector3.UP * (height - head_r), head_r]]


## Where the segment `from`-`to` first meets one of the body's zones, as
## {"position", "zone", "distance"} (distance from `from`), or {} for a miss.
static func ray(actor: Actor, from: Vector3, to: Vector3, feet: Variant = null) -> Dictionary:
	var span := to - from
	var length := span.length()
	if length < 0.0001:
		return {}
	var dir := span / length
	var best := INF
	var tag := ""
	var all := zones(actor, feet)
	for zone: Array in all:
		var t := capsule_hit(from, dir, zone[1], zone[2], zone[3])
		if t >= 0.0 and t <= length and t < best:
			best = t
			tag = zone[0]
	if tag == "":
		return {}
	# Where zones overlap (a helmet's brim on the collar, a vent set into the
	# hull) the point counts for the one that matters most.
	var at := from + dir * best
	for zone: Array in all:
		if PRIORITY.find(zone[0]) < PRIORITY.find(tag) \
				and Geometry3D.get_closest_point_to_segment(at, zone[1], zone[2]).distance_to(at) <= float(zone[3]) + 0.01:
			tag = zone[0]
	return {"position": at, "zone": tag, "distance": best}


## How far along the ray (`dir` of length 1) from `from` it enters the
## capsule `a`-`b` of radius `r`; 0 if it starts inside, -1 for a miss.
static func capsule_hit(from: Vector3, dir: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a
	var oa := from - a
	var baba := ba.dot(ba)
	if baba < 0.000001:
		return _sphere_hit(from, dir, a, r)
	# Starting inside counts as a hit where it starts.
	var along := clampf(oa.dot(ba) / baba, 0.0, 1.0)
	if (a + ba * along).distance_squared_to(from) <= r * r:
		return 0.0
	var bard := ba.dot(dir)
	var baoa := ba.dot(oa)
	var rdoa := dir.dot(oa)
	var oaoa := oa.dot(oa)
	var qa := baba - bard * bard
	var qb := baba * rdoa - baoa * bard
	var qc := baba * oaoa - baoa * baoa - r * r * baba
	if qa > 0.000001:
		var h := qb * qb - qa * qc
		if h < 0.0:
			return -1.0
		var t := (-qb - sqrt(h)) / qa
		var y := baoa + t * bard
		if y > 0.0 and y < baba:
			return t if t >= 0.0 else -1.0
	# Past an end of the side: the ball on that end.
	var ta := _sphere_hit(from, dir, a, r)
	var tb := _sphere_hit(from, dir, b, r)
	if ta < 0.0:
		return tb
	if tb < 0.0:
		return ta
	return minf(ta, tb)


static func _sphere_hit(from: Vector3, dir: Vector3, centre: Vector3, r: float) -> float:
	var oc := from - centre
	var b := oc.dot(dir)
	var c := oc.dot(oc) - r * r
	if c <= 0.0:
		return 0.0
	var h := b * b - c
	if h < 0.0:
		return -1.0
	var t := -b - sqrt(h)
	return t if t >= 0.0 else -1.0


## The ball round every zone in every pose, in the body's own space (feet at
## 0, facing -Z): [centre, radius]. What `HitArea` is.
static func bounds(actor: Actor) -> Array:
	var found := entry_of(actor)
	var entry: Dictionary = found[0]
	var height := actor.stand_height
	var capsule := [Vector3.UP * height * 0.5, maxf(height * 0.5, actor.body_radius) + 0.05]
	if entry.is_empty():
		return capsule
	var scale: float = found[1]
	var bound: Array = entry["bound"]
	var centre: Vector3 = bound[0] * scale
	var radius: float = bound[1] * scale
	# Wide enough for the capsule too, which a rider is tested as.
	radius = maxf(radius, centre.distance_to(capsule[0]) + capsule[1])
	return [centre, radius]


## How far the body's hull/trunk zones reach out from where it stands toward
## `toward`, flat (for a blade's reach on a big beast): the gap from `toward`
## to the nearest non-limb zone, level. Skipping "limb" keeps a person's
## outstretched rifle forearm from extending melee reach past `HIT_ALLOWANCE`
## (`docs/systems/hit-zones.md`).
static func flat_gap(actor: Actor, toward: Vector3, feet: Variant = null) -> float:
	var at: Vector3 = actor.global_position if feet == null else feet
	var flat := Vector3(toward.x, 0.0, toward.z)
	var gap := INF
	var any_gap := INF
	for zone: Array in zones(actor, at):
		var a: Vector3 = zone[1]
		var b: Vector3 = zone[2]
		var near := Geometry3D.get_closest_point_to_segment(flat, Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z))
		var d := flat.distance_to(near) - float(zone[3])
		any_gap = minf(any_gap, d)
		if zone[0] != "limb":
			gap = minf(gap, d)
	return gap if gap < INF else any_gap


## The ball `Combat.trace` finds a body by: an `Area3D` on `Actor.LAYER_HITS`
## that neither watches nor is watched (it costs nothing but its place in
## the physics engine), sized by `bounds` and kept up by the actor
## (`Actor.fit_hit_area`).
class HitArea:
	extends Area3D

	var actor: Actor
	var _shape := SphereShape3D.new()
	var _key := ""

	func _init(p_actor: Actor) -> void:
		actor = p_actor
		name = "HitArea"
		monitoring = false
		monitorable = false
		collision_layer = Actor.LAYER_HITS
		collision_mask = 0
		var col := CollisionShape3D.new()
		col.shape = _shape
		add_child(col)

	## Sizes the ball for the body as it is now (its look and height).
	func fit() -> void:
		var key := HitBody.key_of(actor)
		if key == _key:
			return
		_key = key
		var bound := HitBody.bounds(actor)
		position = bound[0]
		_shape.radius = bound[1]
