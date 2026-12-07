extends RefCounted
## A reload worked by hand: the off hand strips the magazine, drops it,
## takes a fresh one from the chest pouch, seats it and (from empty) racks
## the charging handle, while the gun hand brings the gun in and tips it
## (`ActionPose.reload_point`, `reload_tilt`). The gun's own "Magazine*"
## parts (or a fitted magazine) leave the gun and ride in the hand; the old
## one falls to the ground and lies there a few seconds.
##
## View only, and one body for both views: it moves the off hand's target
## and the magazine's parts on the body every view sees, keyed off the
## gun's reload clock (`Gun.reload_left` / `reload_time`), so it never
## changes how long a reload takes. Owned by `WeaponArm`, so every body
## with arms, player or bot, reloads the same way.
##
## The keys (`TACTICAL`, `EMPTY`) are [share of the reload, spot, ease]:
## "fore" the fore end, "mag" the magazine's base seated, "out" that pulled
## out, "pouch" the chest pouch, "under" the new magazine lined up below the
## well, "charge" the charging handle and "racked" that pulled back. A
## reload with rounds still in keeps its time for the hand to come back; one
## from empty spends it racking the handle.

## [share, spot]
const TACTICAL := [[0.0, "fore"], [0.13, "mag"], [0.24, "out"], [0.42, "pouch"], [0.48, "pouch"],
		[0.62, "under"], [0.72, "mag"], [0.76, "mag"], [0.92, "fore"], [1.0, "fore"]]
const EMPTY := [[0.0, "fore"], [0.1, "mag"], [0.19, "out"], [0.34, "pouch"], [0.39, "pouch"],
		[0.51, "under"], [0.6, "mag"], [0.63, "mag"], [0.72, "charge"], [0.78, "racked"],
		[0.8, "racked"], [0.92, "fore"], [1.0, "fore"]]
## When the old magazine is let go of, and when the new one is in the hand
## and seated (shares of the reload).
const DROP_AT := {"tactical": 0.26, "empty": 0.2}
const TAKE_AT := {"tactical": 0.42, "empty": 0.34}
const SEAT_AT := {"tactical": 0.72, "empty": 0.6}
## Where the pouch is, from the eyes in the body's frame (metres right, up,
## back): on the chest rig, left of the middle.
var pouch_from_eyes := Vector3(-0.1, -0.5, -0.16)
## How far a magazine is drawn out of the well, and the handle racked back.
var pull_out := 0.13
var under_by := 0.07
var rack_by := 0.07
## How far the hand bows out (metres, away from the body) between the gun
## and the pouch, so it travels in an arc, not a straight line.
var arc_out := 0.06
## How long a dropped magazine lies on the ground, and how many at once.
var drop_life := 5.0
const MOST_DROPPED := 6

var arm: Object
## How much the off hand follows the reload (0 to 1).
var weight := 0.0
var _gun: Gun = null
var _empty := false
var _parts: Array[Node3D] = []
var _rest: Array[Transform3D] = []
var _dropped := false
var _drops: Array = []
var _was := -1.0
var _handles: Array[Node3D] = []
var _handle_rest: Array[Transform3D] = []
## The node the magazine's parts hang under (the gun's model), whose
## space the base, the well and the markers are kept in.
var _frame: Node3D = null
var _base := Vector3.ZERO
var _up := Vector3.UP


func _init(owner: Object) -> void:
	arm = owner


## How far into the reload `gun` is (0 to 1), or -1 outside one.
static func progress(gun: Gun) -> float:
	if gun == null or not gun.is_reloading() or gun.reload_time <= 0.0:
		return -1.0
	return 1.0 - clampf(gun.reload_left() / gun.reload_time, 0.0, 1.0)


## Called each frame with the gun in hand (or null): keeps the reload's
## weight, picks up a new reload, puts the magazine back after one, and
## moves any dropped magazines.
func step(gun: Gun, delta: float) -> void:
	_step_drops(delta)
	var t := progress(gun) if gun != null and gun.visual != null and gun.visual.visible else -1.0
	if gun != _gun or t < 0.0 or t < _was:
		_restore()
	if t >= 0.0 and (_gun == null or t < _was or _was < 0.0):
		_begin(gun)
	_was = t
	weight = 0.0 if t < 0.0 else smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.94, 1.0, t))


## How closed the off hand's fingers stay during a reload (0..1): firm on the
## magazine and charging handle, relaxed while reaching empty toward the pouch.
func grip_curl() -> float:
	if _gun == null or weight <= 0.0:
		return 0.0
	var t := progress(_gun)
	if t < 0.0:
		return 0.0
	var kind := "empty" if _empty else "tactical"
	var drop := float(DROP_AT[kind])
	var take := float(TAKE_AT[kind])
	if t >= drop and t < take:
		var u := (t - drop) / maxf(take - drop, 0.01)
		return lerpf(0.25, 0.75, smoothstep(0.65, 1.0, u))
	return 0.85


## Where the off hand's fist goes now (world), or null outside a reload.
## `fore` is where it holds the gun otherwise.
func hand_point(fore: Vector3, body: Basis, eyes: Vector3) -> Variant:
	var t := progress(_gun)
	if t < 0.0 or _gun.visual == null:
		return null
	var keys: Array = EMPTY if _empty else TACTICAL
	var i := 0
	while i < keys.size() - 2 and t >= float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var s := smoothstep(float(a[0]), float(b[0]), t)
	var from := _spot(a[1], fore, body, eyes)
	var to := _spot(b[1], fore, body, eyes)
	var at := from.lerp(to, s)
	if (a[1] == "pouch") != (b[1] == "pouch"):
		# Out and round to the pouch, not through the gun.
		at += body * Vector3(-1.0, 0.0, -0.3).normalized() * arc_out * sin(s * PI)
	_place_magazine(t, at)
	var rack := 0.0
	if a[1] == "charge" and b[1] == "racked":
		rack = s
	elif a[1] == "racked" and b[1] == "racked":
		rack = 1.0
	elif a[1] == "racked":
		# Let go, it snaps home.
		rack = 1.0 - smoothstep(0.0, 0.2, s)
	_rack_handle(rack)
	return at


## The charging handle drawn back `share` of `rack_by` with the hand.
func _rack_handle(share: float) -> void:
	for i in _handles.size():
		var part: Node3D = _handles[i]
		if not is_instance_valid(part):
			continue
		var back := _frame_xform().basis * Vector3(0, 0, rack_by * share)
		part.transform = _handle_rest[i]
		part.global_position += back


func _spot(name: String, fore: Vector3, body: Basis, eyes: Vector3) -> Vector3:
	var frame := _frame_xform()
	var up := _up
	var base := _base
	match name:
		"mag":
			return frame * base
		"out":
			return frame * (base - up * pull_out)
		"under":
			return frame * (base - up * under_by)
		"pouch":
			return eyes + body * pouch_from_eyes
		"charge", "racked":
			var charge: Variant = _marker("Charge")
			if charge == null:
				return frame * base
			var back := Vector3(0, 0, rack_by) if name == "racked" else Vector3.ZERO
			return frame * ((charge as Vector3) + back)
	return fore


## The magazine's parts: seated until the hand takes it, then in the hand
## (base at the fist) until let go, gone while the hand is at the pouch,
## in the hand again with a fresh one, and seated once it goes home.
func _place_magazine(t: float, hand: Vector3) -> void:
	if _parts.is_empty():
		return
	var kind := "empty" if _empty else "tactical"
	var take: float = (EMPTY if _empty else TACTICAL)[1][0]
	var in_hand := (t >= take and t < float(DROP_AT[kind])) or (t >= float(TAKE_AT[kind]) and t < float(SEAT_AT[kind]))
	if t >= float(DROP_AT[kind]) and not _dropped:
		_dropped = true
		_drop()
	var shown := t < float(DROP_AT[kind]) or t >= float(TAKE_AT[kind])
	# Carried with its base on the fist, turned as it sits in the gun.
	var shift := hand - _frame_xform() * _base if in_hand else Vector3.ZERO
	for i in _parts.size():
		var part := _parts[i]
		if not is_instance_valid(part):
			continue
		part.transform = _rest[i]
		part.visible = shown and part.get_meta("reload_was_visible", true)
		if in_hand:
			part.global_position += shift


func _begin(gun: Gun) -> void:
	_gun = gun
	_empty = gun.ammo_in_mag <= 0
	_dropped = false
	_parts.clear()
	_rest.clear()
	if gun.visual == null:
		return
	for node in gun.visual.find_children("Magazine*", "MeshInstance3D", true, false):
		_parts.append(node as Node3D)
	var fitted := gun.visual.find_child("magazine", true, false) as Node3D
	if fitted != null:
		_parts.append(fitted)
	for part in _parts:
		_rest.append(part.transform)
		part.set_meta("reload_was_visible", part.visible)
	_frame = _parts[0].get_parent() as Node3D if not _parts.is_empty() else gun.visual
	_up = _well_up()
	_base = _mag_base()
	_handles.clear()
	_handle_rest.clear()
	for node in gun.visual.find_children("ChargeHandle*", "MeshInstance3D", true, false):
		_handles.append(node as Node3D)
		_handle_rest.append((node as Node3D).transform)


func _restore() -> void:
	for i in _parts.size():
		if is_instance_valid(_parts[i]):
			_parts[i].transform = _rest[i]
			_parts[i].visible = _parts[i].get_meta("reload_was_visible", true)
	_parts.clear()
	_rest.clear()
	for i in _handles.size():
		if is_instance_valid(_handles[i]):
			_handles[i].transform = _handle_rest[i]
	_handles.clear()
	_handle_rest.clear()
	_gun = null
	_was = -1.0


## The old magazine leaves the hand: a copy of what was shown falls under
## gravity with a little tumble, comes to rest on the ground and goes after
## `drop_life`.
func _drop() -> void:
	if _gun == null or _gun.visual == null or not _gun.visual.is_inside_tree():
		return
	var world := _gun.visual.get_tree().current_scene
	if world == null:
		return
	var holder := Node3D.new()
	holder.name = "DroppedMagazine"
	world.add_child(holder)
	var middle := Vector3.ZERO
	var count := 0
	for part in _parts:
		if is_instance_valid(part) and part.visible and part is MeshInstance3D:
			middle += part.global_position
			count += 1
	if count == 0:
		holder.queue_free()
		return
	holder.global_position = middle / count
	for part in _parts:
		if is_instance_valid(part) and part.visible and part is MeshInstance3D:
			var copy := MeshInstance3D.new()
			copy.mesh = (part as MeshInstance3D).mesh
			for s in (part as MeshInstance3D).get_surface_override_material_count():
				copy.set_surface_override_material(s, (part as MeshInstance3D).get_surface_override_material(s))
			copy.material_override = (part as MeshInstance3D).material_override
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(copy)
			copy.global_transform = part.global_transform
	var floor_y := holder.global_position.y - 1.5
	var space := holder.get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(holder.global_position, holder.global_position + Vector3.DOWN * 3.0)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			floor_y = (hit.position as Vector3).y + 0.02
	var spin := Vector3(randf_range(-6, 6), randf_range(-3, 3), randf_range(-6, 6))
	_drops.append({"node": holder, "v": Vector3(0.0, -0.6, 0.0) + _gun.actor.global_basis * Vector3(-0.4, 0.0, -0.2), "spin": spin,
			"floor": floor_y, "life": drop_life})
	while _drops.size() > MOST_DROPPED:
		var old: Dictionary = _drops.pop_front()
		if is_instance_valid(old.node):
			(old.node as Node).queue_free()


func _step_drops(delta: float) -> void:
	for i in range(_drops.size() - 1, -1, -1):
		var d: Dictionary = _drops[i]
		var node: Variant = d.node
		if not is_instance_valid(node):
			_drops.remove_at(i)
			continue
		var n := node as Node3D
		d.life = float(d.life) - delta
		if d.life <= 0.0:
			n.queue_free()
			_drops.remove_at(i)
			continue
		if n.global_position.y > float(d.floor):
			d.v = (d.v as Vector3) + Vector3.DOWN * 9.8 * delta
			n.global_position += (d.v as Vector3) * delta
			var spin: Vector3 = d.spin
			n.rotate_object_local(Vector3.RIGHT, spin.x * delta)
			n.rotate_object_local(Vector3.FORWARD, spin.z * delta)
			if n.global_position.y <= float(d.floor):
				n.global_position.y = float(d.floor)
				# Lies flat on its side.
				n.global_basis = Basis(Vector3.UP, n.global_basis.get_euler().y) * Basis(Vector3.FORWARD, PI * 0.5)
				Sfx.play("impact_hard", n, -14.0)


func _frame_xform() -> Transform3D:
	return _frame.global_transform if is_instance_valid(_frame) else _gun.visual.global_transform


func _marker(name: String) -> Variant:
	var node := _gun.visual.find_child(name, true, false) as Node3D
	if node == null:
		return null
	return _frame_xform().affine_inverse() * node.global_position


## The way a magazine goes in (the "MagWell" marker's +Y), in the gun's
## visual space.
func _well_up() -> Vector3:
	var well := _gun.visual.find_child("MagWell", true, false) as Node3D
	if well == null:
		return Vector3.UP
	return (_frame_xform().basis.inverse() * well.global_basis.y).normalized()


## The magazine's base seated (the lowest point of its parts along the
## well), in the gun's visual space.
func _mag_base() -> Vector3:
	var up := _well_up()
	var top: Variant = _marker("Mag")
	var deepest := 0.0
	var to_visual := _frame_xform().affine_inverse()
	for i in _parts.size():
		var part := _parts[i]
		if not (part is MeshInstance3D) or (part as MeshInstance3D).mesh == null:
			continue
		var box := (part as MeshInstance3D).mesh.get_aabb()
		var rest := (part.get_parent() as Node3D).global_transform * _rest[i]
		for c in 8:
			var corner := to_visual * (rest * box.get_endpoint(c))
			if top != null:
				deepest = maxf(deepest, -((corner - (top as Vector3)).dot(up)))
	if deepest <= 0.0:
		deepest = 0.12
	if top == null:
		return Vector3(0, -deepest, 0)
	return (top as Vector3) - up * deepest
