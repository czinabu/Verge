class_name RisingAir
extends RefCounted
## The air rising over a map's hot spots (DESIGN.md "Rising air"): a burning
## wreck, a warm vent, dark sand in the sun. Each is a Marker3D in group
## "rising_air" (`mark`), a column over the marker that carries up anyone in
## the air in it, on top of whatever their rig does (`Actor._ride_updraft`,
## through `Raid.rise_at`). Read once when the map is built, on every
## machine alike, so a client predicts it. Plain numbers after that: it
## costs a few distance checks for a body in the air and none for one on
## the ground.

## Under `FOOT` metres over the marker nothing rises, and it is at its full
## strength from `FULL` up: a jump beside a fire, or off a rock or a dune
## beside it, is an ordinary jump, and only a flier meets it.
const FOOT := 5.0
const FULL := 9.0
## The middle share of a column's width that rises at full strength.
const CORE := 0.6
## It eases off over this many metres under its top.
const EASE := 10.0

var _foot := PackedVector3Array()
var _radius := PackedFloat32Array()
var _rise := PackedFloat32Array()
var _top := PackedFloat32Array()
var _lean := PackedVector2Array()
var _bend := PackedVector2Array()


## Makes `marker` the foot of a column `radius` metres wide and `top` tall,
## rising at `rise` m/s. Air that drifts downwind as it climbs is `lean`
## metres aside for each metre up, and `bend` for each metre up squared
## (x and z), so it can follow a smoke plume.
static func mark(marker: Node3D, radius: float, rise: float, top: float, lean := Vector2.ZERO, bend := Vector2.ZERO) -> void:
	marker.add_to_group("rising_air")
	marker.set_meta("air_radius", radius)
	marker.set_meta("air_rise", rise)
	marker.set_meta("air_top", top)
	marker.set_meta("air_lean", lean)
	marker.set_meta("air_bend", bend)


static func of(markers: Array[Node3D]) -> RisingAir:
	var out := RisingAir.new()
	for marker in markers:
		out._foot.append(marker.global_position)
		out._radius.append(marker.get_meta("air_radius", 10.0))
		out._rise.append(marker.get_meta("air_rise", 5.0))
		out._top.append(marker.get_meta("air_top", 35.0))
		out._lean.append(marker.get_meta("air_lean", Vector2.ZERO))
		out._bend.append(marker.get_meta("air_bend", Vector2.ZERO))
	return out


func count() -> int:
	return _foot.size()


## How fast the air rises at `pos` (m/s), or 0.
func at(pos: Vector3) -> float:
	var best := 0.0
	for i in _foot.size():
		var up := pos.y - _foot[i].y
		if up <= FOOT or up >= _top[i]:
			continue
		var aside := Vector2(pos.x - _foot[i].x, pos.z - _foot[i].z) - _lean[i] * up - _bend[i] * up * up
		var reach := _radius[i]
		var off := aside.length_squared()
		if off >= reach * reach:
			continue
		var across := 1.0 - smoothstep(reach * CORE, reach, sqrt(off))
		best = maxf(best, _rise[i] * across * smoothstep(FOOT, FULL, up) * clampf((_top[i] - up) / EASE, 0.0, 1.0))
	return best


## Where the middle of column `index` is, `up` metres over its foot.
func middle(index: int, up: float) -> Vector3:
	var aside := _lean[index] * up + _bend[index] * up * up
	return _foot[index] + Vector3(aside.x, up, aside.y)


func top(index: int) -> float:
	return _top[index]


func radius(index: int) -> float:
	return _radius[index]
