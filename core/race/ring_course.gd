class_name RingCourse
extends RefCounted
## One course of rings to fly or ride against the clock (DESIGN.md "Ring
## races and time trials"): where its rings stand and what flies it. Plain
## data out of the map's `ring_courses()` (see the map contract in
## `WorldDef`), with the rule the judge (`RingRaces`) and the tests share:
## whether a step went through a ring.
##
## Ring 0 is the start and the finish: a lap closes on it, and the next one
## begins there.

## What can fly a course, in the order the boards hang: a rig's kind, or a
## bike.
const KINDS: Array[String] = ["wings", "jetpack", "boots", "bike"]
## The body is judged by its middle, this far over its feet (or over the
## ground a bike stands on).
const MIDDLE := 0.9

var id := ""
var title := ""
var kind := ""
var color := Color.WHITE
## Each ring's middle, the way through it (its axis) and its radius.
var centres := PackedVector3Array()
var ways := PackedVector3Array()
var radii := PackedFloat32Array()


## A course from the map's plain data: {id, title, kind, color, rings:
## [[middle, radius] or [middle, radius, way], ...]}, in the map's own space
## (`frame` puts it in the world's). A ring with no way of its own faces
## along the line from the ring before it to the ring after.
static func from_data(data: Dictionary, frame := Transform3D.IDENTITY) -> RingCourse:
	var course := RingCourse.new()
	course.id = str(data["id"])
	course.title = str(data["title"])
	course.kind = str(data["kind"])
	course.color = data["color"]
	var rings: Array = data["rings"]
	for ring: Array in rings:
		course.centres.append(frame * (ring[0] as Vector3))
		course.radii.append(float(ring[1]))
	for k in rings.size():
		var ring: Array = rings[k]
		var way: Vector3 = frame.basis * (ring[2] as Vector3) if ring.size() > 2 \
				else course.centres[(k + 1) % rings.size()] - course.centres[(k - 1 + rings.size()) % rings.size()]
		course.ways.append(way.normalized())
	return course


func size() -> int:
	return centres.size()


## The lap's length in metres, ring to ring.
func length() -> float:
	var total := 0.0
	for k in size():
		total += centres[k].distance_to(centres[(k + 1) % size()])
	return total


## The share of a step from `from` to `to` at which it goes through ring
## `k`, or -1 if it does not. Either way through counts: a missed ring can
## be taken coming back, and whoever leaves the start the wrong way finds
## the first ring behind them and starts afresh as they turn round. `slack`
## widens the ring by that many metres.
func crossed(k: int, from: Vector3, to: Vector3, slack := 0.0) -> float:
	var before := (from - centres[k]).dot(ways[k])
	var after := (to - centres[k]).dot(ways[k])
	if (before < 0.0) == (after < 0.0):
		return -1.0
	var share := before / (before - after)
	return share if from.lerp(to, share).distance_to(centres[k]) <= radii[k] + slack else -1.0


## What `actor` could race on right now: the kind of the rig they wear, or
## "bike" while they drive one. "" for nothing.
static func kind_of(actor: Actor) -> String:
	if actor == null or not is_instance_valid(actor):
		return ""
	if actor.vehicle != null:
		return "bike" if _drives_bike(actor) else ""
	var rig := actor.flight
	if rig == null or not rig.enabled:
		return ""
	if rig.is_boots():
		return "boots"
	if rig.is_jetpack():
		return "jetpack"
	return "wings" if rig.glide_fall_speed > 0.0 else ""


static func _drives_bike(actor: Actor) -> bool:
	return actor.vehicle.get("rider") == actor and bool(actor.vehicle.call("throws_off"))


## The item `actor` races on: the bike they drive, or the rig they wear.
static func item_of(actor: Actor) -> String:
	return str(actor.vehicle.get("item_id")) if actor.vehicle != null else actor.flight.item_id


## The point of `actor` that has to go through a ring.
static func middle(actor: Actor) -> Vector3:
	var body: Node3D = actor.vehicle if actor.vehicle != null else actor
	return body.global_position + Vector3(0.0, MIDDLE, 0.0)
