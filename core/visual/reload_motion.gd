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
## When each thing happens is in `ReloadCues`, which the reload's sounds and
## the gun's moving parts (`GunAction`) read too. A pump shotgun is fed
## instead: its shells come from the pouch two at a time and go into the
## tube one after the other. A revolver's cylinder swings out, its cases
## fall, and a ring of fresh rounds goes in from behind.

const Cues := preload("res://core/combat/reload_cues.gd")
const TACTICAL := Cues.TACTICAL
const EMPTY := Cues.EMPTY
const DROP_AT := Cues.DROP_AT
const TAKE_AT := Cues.TAKE_AT
const SEAT_AT := Cues.SEAT_AT
## Where the pouch is, from the eyes in the body's frame (metres right, up,
## back): on the chest rig, left of the middle.
var pouch_from_eyes := Vector3(-0.1, -0.5, -0.16)
## Where a magazine drawn to be checked is held up, from the eyes along the
## aim (metres right, up, back): beside the gun, clear of the gun hand's arm.
var look_from_eyes := Vector3(-0.13, -0.2, -0.36)
## A magazine modelled shorter than this gets a body this long when drawn.
var stick_under := 0.07
var stick_long := 0.1
## How far a magazine is drawn out of the well.
var pull_out := 0.13
var under_by := 0.07
## The shotgun's loading port ("MagWell") from the fist, before and after a
## shell is pushed in (metres right, up, back of the port), and where the
## shells sit in that fist.
var gate := Vector3(-0.01, -0.09, 0.05)
var gated := Vector3(-0.005, -0.05, 0.0)
var shells_in_fist := Vector3(0.0, 0.035, -0.02)
## The way a revolver's rounds go in, and how far behind the open cylinder
## the fist is with them seated.
var loader_way := Vector3(0.55, 0.1, -0.83)
var loader_behind := 0.05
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
var _kind := "rifle"
var _keys: Array = TACTICAL
var _trips: Array = []
## Rounds carried in the fist (a shotgun's shells, a revolver's ring).
var _carried: Array[Node3D] = []
## The node the magazine's parts hang under (the gun's model), whose
## space the base, the well and the markers are kept in.
var _frame: Node3D = null
var _base := Vector3.ZERO
## How far through the check of a gun looked over the hand is
## (`ActionPose.inspect_check`, 0 to 1), or -1. It works the same magazine
## and handle by `ReloadCues.CHECK`, takes nothing out for good and loads
## nothing.
var check := -1.0
var _up := Vector3.UP


func _init(owner: Object) -> void:
	arm = owner


## How far into the reload `gun` is (0 to 1), or -1 outside one.
static func progress(gun: Gun) -> float:
	if gun == null or not gun.is_reloading() or gun.reload_time <= 0.0:
		return -1.0
	return 1.0 - clampf(gun.reload_left() / gun.reload_time, 0.0, 1.0)


## Where in its timetable the hand is: a reload's share, or a check's.
func _time(gun: Gun) -> float:
	return check if check >= 0.0 else progress(gun)


## Called each frame with the gun in hand (or null): keeps the reload's
## weight, picks up a new reload, puts the magazine back after one, and
## moves any dropped magazines.
func step(gun: Gun, delta: float) -> void:
	_step_drops(delta)
	var t := _time(gun) if gun != null and gun.visual != null and gun.visual.visible else -1.0
	if gun != _gun or t < 0.0 or t < _was:
		_restore()
	if t >= 0.0 and (_gun == null or t < _was or _was < 0.0):
		_begin(gun)
	if check >= 0.0 and t >= 0.0:
		for heard: Array in Cues.check_steps(_kind):
			if _was < float(heard[0]) and t >= float(heard[0]):
				gun.handling_sound(heard[1])
	_was = t
	weight = 0.0 if t < 0.0 else smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.94, 1.0, t))


## How closed the off hand's fingers stay during a reload (0..1): firm on the
## magazine and charging handle, relaxed while reaching empty toward the pouch.
func grip_curl() -> float:
	if _gun == null or weight <= 0.0:
		return 0.0
	var t := _time(_gun)
	if t < 0.0:
		return 0.0
	if check >= 0.0:
		return 0.85
	if _kind == "shotgun":
		return 0.85 if t < 0.02 or t > float(Cues.FED_BY[Cues.mood(_empty)]) or _shells_held(t) > 0 else 0.35
	var kind := Cues.mood(_empty)
	var drop := float(DROP_AT[kind])
	var take := float(TAKE_AT[kind])
	if t >= drop and t < take:
		var u := (t - drop) / maxf(take - drop, 0.01)
		return lerpf(0.25, 0.75, smoothstep(0.65, 1.0, u))
	return 0.85


## Where the off hand's fist goes now (world), or null outside a reload.
## `fore` is where it holds the gun otherwise.
func hand_point(fore: Vector3, body: Basis, eyes: Vector3) -> Variant:
	var t := _time(_gun)
	if t < 0.0 or _gun.visual == null:
		return null
	var keys := _keys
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
	_place_carried(t, at, body)
	return at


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
		"look":
			var tilt: float = arm.actor.cmd.pitch if arm != null else 0.0
			return eyes + body * Basis(Vector3.RIGHT, tilt) * look_from_eyes
		"pouch":
			return eyes + body * pouch_from_eyes
		"charge", "racked":
			var charge: Variant = _marker("Charge")
			if charge == null:
				return frame * base
			# The marker is where the handle rests: the hand goes to where it
			# stands, held open or drawn back.
			var action: Object = arm.gun_action if arm != null else null
			var back: float = action.reach() if name == "racked" and action != null else (action.back if action != null else 0.0)
			return _gun.visual.global_transform.basis.orthonormalized() * Vector3(0, 0, back) + frame * (charge as Vector3)
		"gate", "gated":
			var well: Variant = _marker("MagWell")
			var at: Vector3 = frame * ((well as Vector3) if well != null else base)
			return at + _gun.visual.global_basis.orthonormalized() * (gate if name == "gate" else gated)
	return fore


## The magazine's parts: seated until the hand takes it, then in the hand
## (base at the fist) until let go, gone while the hand is at the pouch,
## in the hand again with a fresh one, and seated once it goes home.
func _place_magazine(t: float, hand: Vector3) -> void:
	if check >= 0.0:
		var drawn := t >= float(Cues.CHECK_MAG[0]) and t < float(Cues.CHECK_MAG[1]) and _kind != "shotgun"
		var by := hand - _frame_xform() * _base if drawn else Vector3.ZERO
		_move_parts(by, true)
		for stick in _carried:
			if is_instance_valid(stick):
				stick.transform = stick.get_meta("rest")
				stick.visible = drawn
				stick.global_position += by
		return
	var kind := Cues.mood(_empty)
	if _kind == "revolver" and t >= float(DROP_AT[kind]) and not _dropped:
		_dropped = true
		_spill_cases()
	if _parts.is_empty():
		return
	var take: float = (EMPTY if _empty else TACTICAL)[1][0]
	var in_hand := (t >= take and t < float(DROP_AT[kind])) or (t >= float(TAKE_AT[kind]) and t < float(SEAT_AT[kind]))
	if t >= float(DROP_AT[kind]) and not _dropped:
		_dropped = true
		_drop()
	var shown := t < float(DROP_AT[kind]) or t >= float(TAKE_AT[kind])
	# Carried with its base on the fist, turned as it sits in the gun.
	_move_parts(hand - _frame_xform() * _base if in_hand else Vector3.ZERO, shown)


## A magazine that sits up inside a grip is modelled only where it shows: a
## check draws it out whole, so the rest of it is made here.
func _make_stick() -> void:
	var part := _parts[0] as MeshInstance3D
	if part == null or part.mesh == null:
		return
	var up := _up.normalized()
	var box := (_frame_xform().affine_inverse() * part.global_transform) * part.mesh.get_aabb()
	if absf(box.size.y) >= stick_under:
		return
	var stick := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(box.size.x * 0.72, stick_long, minf(box.size.z * 0.62, 0.032))
	stick.mesh = shape
	# Plain dark steel: the gun's own surface is painted by its model's
	# vertex colours, which a box has none of (it came out white).
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.07, 0.075, 0.085)
	steel.metallic = 0.6
	steel.roughness = 0.45
	stick.material_override = steel
	stick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stick.set_meta("readout", true)
	stick.visible = false
	_frame.add_child(stick)
	var side := up.cross(Vector3.BACK).normalized()
	stick.transform = Transform3D(Basis(side, up, side.cross(up).normalized()), box.get_center() + up * stick_long * 0.5)
	stick.set_meta("rest", stick.transform)
	_carried.append(stick)


## The magazine's parts moved `shift` (world) from where they sit in the gun.
func _move_parts(shift: Vector3, shown: bool) -> void:
	for i in _parts.size():
		var part := _parts[i]
		if not is_instance_valid(part):
			continue
		part.transform = _rest[i]
		part.visible = shown and part.get_meta("reload_was_visible", true)
		if shift != Vector3.ZERO:
			part.global_position += shift


func _begin(gun: Gun) -> void:
	_gun = gun
	_empty = gun.reloads_from_empty()
	_kind = Cues.kind_of(gun.fx)
	var rounds := gun.reload_rounds()
	_keys = Cues.keys(_kind, _empty, rounds)
	_trips = Cues.trips(rounds, _empty) if _kind == "shotgun" else []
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
	if _kind == "revolver":
		_up = loader_way.normalized()
		var well: Variant = _marker("MagWell")
		var out: Vector3 = arm.gun_action.cylinder_out if arm != null else Vector3.ZERO
		if well != null:
			_base = (well as Vector3) + out - _up * loader_behind
	if check >= 0.0:
		_keys = Cues.CHECK if _kind == "revolver" or not _parts.is_empty() else Cues.CHECK_HELD
		_trips = []
		if _kind != "revolver" and not _parts.is_empty():
			_make_stick()
		return
	_make_carried(rounds)


func _restore() -> void:
	for i in _parts.size():
		if is_instance_valid(_parts[i]):
			_parts[i].transform = _rest[i]
			_parts[i].visible = _parts[i].get_meta("reload_was_visible", true)
	_parts.clear()
	_rest.clear()
	for node: Variant in _carried:
		if is_instance_valid(node):
			(node as Node3D).queue_free()
	_carried.clear()
	_gun = null
	_was = -1.0


## Shells in the fist at `t`: a handful from the pouch, one fewer as each
## goes into the tube.
func _shells_held(t: float) -> int:
	for trip: Array in _trips:
		var from: float = trip[0]
		var each: float = float(trip[1]) - from
		if t >= from + each * 0.42 and t < float(trip[1]):
			var held := int(trip[2])
			return held - 1 if held > 1 and t >= from + each * 0.8 else held
	return 0


## The rounds the fist brings, hung on the gun and shown while it has them.
func _make_carried(rounds: int) -> void:
	var piece := ""
	var count := 0
	if _kind == "shotgun":
		piece = "casing_shell"
		count = mini(rounds, Cues.HANDFUL)
	elif _kind == "revolver":
		piece = "casing_pistol"
		count = mini(rounds, 6)
	var mesh := ShotFx.model(piece) if count > 0 else null
	if mesh == null:
		return
	for i in count:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Not a part of the gun when it is measured (`ActionPose.model_box`).
		node.set_meta("readout", true)
		node.visible = false
		_gun.visual.add_child(node)
		_carried.append(node)


func _place_carried(t: float, hand: Vector3, body: Basis) -> void:
	if _carried.is_empty() or check >= 0.0:
		return
	var kind := Cues.mood(_empty)
	var held := _shells_held(t)
	if _kind == "revolver":
		held = _carried.size() if t >= float(TAKE_AT[kind]) and t < float(SEAT_AT[kind]) else 0
	var turn := _gun.visual.global_basis.orthonormalized()
	for i in _carried.size():
		var node := _carried[i]
		if not is_instance_valid(node):
			continue
		node.visible = i < held
		if i >= held:
			continue
		if _kind == "revolver":
			var round_it := TAU * i / 6.0
			node.global_transform = Transform3D(turn, hand + turn * (loader_way.normalized() * loader_behind * 0.8
					+ Vector3(cos(round_it), sin(round_it), 0.0) * 0.012))
		else:
			node.global_transform = Transform3D(turn, hand + turn * (shells_in_fist + Vector3(0.0, -0.02 * i, 0.012 * i)))


## A revolver's spent cases fall out of the open cylinder.
func _spill_cases() -> void:
	var actor := _gun.actor
	if actor == null or not actor.is_inside_tree():
		return
	var at := _gun.visual.global_transform * (_base + _up * loader_behind)
	for i in _carried.size():
		var round_it := TAU * i / 6.0
		var from := at + _gun.visual.global_basis * Vector3(cos(round_it), sin(round_it), 0.0) * 0.02
		ShotFx.casing(actor.get_parent(), _gun.fx, from, -_gun.visual.global_basis.z.normalized(), actor.global_position.y + 0.02, true)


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
	if top == null:
		# A cell's cage takes no fitted magazine, so names only its well.
		top = _marker("MagWell")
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
