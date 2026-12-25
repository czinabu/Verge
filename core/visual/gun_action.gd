extends RefCounted
## A gun's own moving parts, worked by its shots and its reload: a slide or
## a bolt snaps back and home inside the time between two rounds and stays
## back on an empty magazine, a pump is drawn and pushed home by the off
## hand, a revolver's hammer falls and is cocked again as the cylinder turns
## to the next round, and every trigger is pulled. What sits on a moving
## part (a slide's sights and lit lines, a pump's grip) goes with it.
##
## View only, and one gun for both views: it moves the parts on the model
## every view sees, read off the gun's clock (`Gun.since_fire`, its rounds,
## its reload), so it never changes how fast a gun fires. Owned by
## `WeaponArm` beside `ReloadMotion`, stepped with it on every body with
## arms. The parts are found by the names the Blender guns give them
## (`tools/blender/guns`); a gun without them stays still.

const Cues := preload("res://core/combat/reload_cues.gd")

## How long a slide or a bolt takes back and home (seconds), and the share
## of the time between two rounds it may take at most.
var cycle := 0.09
var cycle_share := 0.9
## How far each kind of action travels (metres).
var travel := {"slide": 0.034, "bolt": 0.046, "pump": 0.058}
## Where an action held open by an empty magazine stands (a share of that).
var held_open := 0.9
## A pump after a shot: drawn from, back at, pushed from, home at (seconds;
## the shotgun's own sound clacks at 0.30 and 0.42).
var pump_beats := [0.17, 0.3, 0.33, 0.43]
## The revolver between shots: the cylinder turns and the hammer is cocked
## over this span (seconds; its sound clicks at 0.32).
var cock_beats := [0.18, 0.32]
var hammer_back := deg_to_rad(38.0)
var hammer_fall := 0.03
var cylinder_step := TAU / 6.0
## Where an open cylinder stands from its seat (metres right, up, back).
var cylinder_out := Vector3(-0.034, -0.012, 0.0)
var trigger_pull := deg_to_rad(20.0)
var trigger_time := 0.1

## "slide", "bolt", "pump", "revolver" or "" (nothing moves).
var kind := ""
## How far the action is back now (metres).
var back := 0.0
var _gun: Gun = null
## [node, rest transform, its parent's frame in the gun's space]
var _movers: Array = []
var _crown: Array = []
var _triggers: Array = []
var _hammer: Array = []
var _cylinder: Array = []
var _hammer_pivot := Vector3.ZERO
var _cylinder_middle := Vector3.ZERO
var _trigger_pivot := Vector3.ZERO
var _crown_box := AABB()
var _cocked := 0.0
var _posed := []
var _cased := 0
## How far through a check of it a gun looked over is (`ReloadMotion.check`).
var check := -1.0


## Called each pose with the gun in hand (or null), before the hands go to
## it. `t` is how far into a reload it is (`ReloadMotion.progress`).
func step(gun: Gun, t: float, delta: float) -> void:
	if gun != null and (gun.visual == null or not gun.visual.visible or not gun.visual.is_inside_tree()):
		gun = null
	if gun != _gun:
		_restore()
		if gun != null:
			_begin(gun)
	if gun == null:
		return
	var since := gun.since_fire()
	var empty := gun.reloads_from_empty()
	var rack := maxf(Cues.rack(empty, t), Cues.check_rack(check) if check >= 0.0 else 0.0)
	back = 0.0
	var turn := 0.0
	var out := 0.0
	match kind:
		"slide", "bolt":
			var open := cycled(since, minf(cycle, gun.fire_interval * cycle_share))
			# Out of rounds it is held open, until a reload lets it home.
			if gun.ammo_in_mag <= 0 and not gun.battery and t < float(Cues.RACK[2]):
				open = maxf(open, held_open)
			back = maxf(open, rack) * float(travel[kind])
		"pump":
			var drawn := smoothstep(pump_beats[0], pump_beats[1], since) * (1.0 - smoothstep(pump_beats[2], pump_beats[3], since))
			back = maxf(drawn, rack) * float(travel[kind])
			_throw_case(gun, since)
		"revolver":
			var ready := gun.ammo_in_mag > 0 and since >= float(cock_beats[0]) and t < 0.0
			ready = ready or t >= float(Cues.RACK[1])
			if since < float(cock_beats[0]) and t < 0.0:
				_cocked = 1.0 - clampf(since / hammer_fall, 0.0, 1.0)
			else:
				var span := float(cock_beats[1]) - float(cock_beats[0])
				_cocked = move_toward(_cocked, 1.0 if ready else 0.0, delta / span)
			if gun.ammo_in_mag > 0 and t < 0.0:
				turn = smoothstep(cock_beats[0], cock_beats[1], since)
				turn = 0.0 if turn >= 1.0 else turn
			out = maxf(Cues.cylinder(empty, t), Cues.check_cylinder(check) if check >= 0.0 else 0.0)
	var pull := 1.0 - smoothstep(trigger_time * 0.6, trigger_time, since)
	var pose := [back, turn, out, _cocked, pull]
	# Nothing has moved since the last pose: nothing to write.
	if pose == _posed:
		return
	_posed = pose
	for part: Array in _movers:
		_shift(part, Vector3(0, 0, back))
	for part: Array in _crown:
		_stretch(part)
	for part: Array in _triggers:
		_turn(part, _trigger_pivot, Basis(Vector3.RIGHT, -trigger_pull * pull))
	for part: Array in _hammer:
		_turn(part, _hammer_pivot, Basis(Vector3.RIGHT, hammer_back * _cocked))
	for part: Array in _cylinder:
		_turn(part, _cylinder_middle, Basis(Vector3.BACK, cylinder_step * turn), cylinder_out * out)


## A slide's or a bolt's way back and home, `since` seconds after the shot
## (0 home, 1 back): thrown back in the first third, home over the rest.
static func cycled(since: float, whole: float) -> float:
	if since < 0.0 or since >= whole or whole <= 0.0:
		return 0.0
	var s := since / whole
	return minf(s / 0.28, 1.0) if s < 0.45 else 1.0 - smoothstep(0.45, 1.0, s)


## How far the action goes when it is worked by hand (metres).
func reach() -> float:
	return float(travel.get(kind, 0.0))


## A pump throws its spent case as it comes back, not as it fires.
func _throw_case(gun: Gun, since: float) -> void:
	if since < float(pump_beats[1]) - 0.04:
		_cased = -1
	elif _cased < 0:
		_cased = 1
		var actor := gun.actor
		if actor == null or not actor.is_inside_tree() or since > float(pump_beats[3]):
			return
		var aim := -gun.visual.global_basis.z.normalized()
		var from := gun.muzzle_point(gun.visual.global_position)
		ShotFx.casing(actor.get_parent(), gun.fx, gun.ejection_point(from, aim), aim, actor.global_position.y + 0.02)


func _begin(gun: Gun) -> void:
	_gun = gun
	_posed = []
	_cased = 0
	kind = ""
	back = 0.0
	var model := gun.visual.get_node_or_null("Model") as Node3D
	if model == null:
		return
	# Its bounds are kept from the first time they are asked for: ask while
	# every part is home.
	ActionPose.model_box(gun)
	var names := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		names[str(node.name)] = node
	if names.has("Pump"):
		kind = "pump"
	elif names.has("Cylinder"):
		kind = "revolver"
	elif names.has("Slide"):
		kind = "slide"
	elif names.has("Bolt") or names.has("ChargeHandle"):
		kind = "bolt"
	for name: String in names:
		var node: Node3D = names[name]
		if name.begins_with("TriggerBlade"):
			_triggers.append(_part(node, model))
			var box := _box(node, model)
			_trigger_pivot = Vector3(box.get_center().x, box.end.y, box.get_center().z)
		elif kind == "slide" and (name == "Slide" or name.begins_with("Iron") or name.begins_with("Line")):
			_movers.append(_part(node, model))
		elif kind == "slide" and name == "Crown":
			# The barrel stays where it is: its mouth is drawn out into the
			# length the slide uncovers.
			_crown.append(_part(node, model))
			_crown_box = _box(node, model)
		elif kind in ["bolt", "pump"] and (name == "Bolt" or name.begins_with("ChargeHandle")):
			_movers.append(_part(node, model))
		elif kind == "pump" and (name == "Pump" or name.begins_with("Strip") or name == "UnderRail"):
			_movers.append(_part(node, model))
		elif kind == "revolver" and name.begins_with("Hammer"):
			_hammer.append(_part(node, model))
			if name == "Hammer":
				var box := _box(node, model)
				_hammer_pivot = Vector3(0.0, box.position.y, box.position.z + box.size.z * 0.25)
		elif kind == "revolver" and name.begins_with("Cylinder"):
			_cylinder.append(_part(node, model))
			if name == "Cylinder":
				_cylinder_middle = _box(node, model).get_center()
	if kind == "pump":
		# The off hand, and a grip fitted under it, ride the pump.
		for path: String in ["ForeGrip", "Model/ForeGrip", "Attachments/grip"]:
			var node := gun.visual.get_node_or_null(path) as Node3D
			if node != null:
				_movers.append(_part(node, model))
	_cocked = 1.0 if gun.ammo_in_mag > 0 else 0.0


func _restore() -> void:
	for list: Array in [_movers, _crown, _triggers, _hammer, _cylinder]:
		for part: Array in list:
			if is_instance_valid(part[0]):
				(part[0] as Node3D).transform = part[1]
		list.clear()
	_gun = null
	kind = ""
	back = 0.0


## A part as it rests, with where its parent stands in the gun as it is
## held (the model is turned while it is on its way to or from a holster).
func _part(node: Node3D, model: Node3D) -> Array:
	return [node, node.transform, _held(node.get_parent() as Node3D, model)]


func _held(node: Node3D, model: Node3D) -> Transform3D:
	if node == model or model.is_ancestor_of(node):
		return (model.get_meta("held_at", model.transform) as Transform3D) * (model.global_transform.affine_inverse() * node.global_transform)
	return _gun.visual.global_transform.affine_inverse() * node.global_transform


func _box(node: Node3D, model: Node3D) -> AABB:
	return _held(node, model) * (node as MeshInstance3D).get_aabb()


func _place(part: Array, moved: Transform3D) -> void:
	if not is_instance_valid(part[0]):
		return
	var frame: Transform3D = part[2]
	(part[0] as Node3D).transform = frame.affine_inverse() * moved * frame * (part[1] as Transform3D)


func _shift(part: Array, by: Vector3) -> void:
	_place(part, Transform3D(Basis.IDENTITY, by))


func _turn(part: Array, pivot: Vector3, basis: Basis, by := Vector3.ZERO) -> void:
	_place(part, Transform3D(basis, pivot - basis * pivot + by))


## The barrel's mouth drawn back from its front end by as much as the slide
## has uncovered.
func _stretch(part: Array) -> void:
	var longer := (_crown_box.size.z + back) / maxf(_crown_box.size.z, 0.0001)
	var front := _crown_box.position.z
	_place(part, Transform3D(Basis.from_scale(Vector3(1, 1, longer)), Vector3(0, 0, front - front * longer)))
