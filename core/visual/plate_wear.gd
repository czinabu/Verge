extends RefCounted
## What being shot does to the armor a body wears, as everyone near sees it:
## marks where the last rounds landed, paint gone from the edges as the
## armor drains, and at none left plates that crack, char and go dark, with
## the burst and the crack of it (`ShotFx.armor_break`). View only: it works
## from what every machine already knows of a body (its armor left and
## `Actor.hit_mark`), so nothing is sent for it. One for each `ActorSkin`.
##
## Load with `const PlateWear := preload("res://core/visual/plate_wear.gd")`.

const GearShapes := preload("res://core/visual/gear_shapes.gd")

## Marks a body carries at most (the shader has as many); a new one takes
## the oldest's place.
const MARKS := 4
## A mark's radius (m) by how hard the hit was (`Actor.hit_strength`).
var mark_sizes: Array[float] = [0.022, 0.028, 0.036, 0.046]
## How far (m) before and past a hit's place its round is tried against the
## plates: hit zones are simpler shapes than the armor drawn over them.
var reach := Vector2(0.3, 0.25)
## How long (ms) a round seen to land waits for the word that it hurt.
var seen_for := 700
## Armor gone since the damage was last drawn before it is drawn anew.
var hurt_step := 0.03
## The lights on broken armor: how long (s) they stutter before they die.
var lights_out := 0.7

var _actor: Actor
## The frame's own pieces (`ActorSkin._frame_parts`): [mesh, laid], `laid`
## the copy drawn in its place, skinned to the body, or null.
var _pieces: Array = []
## The frame's yoke, skinned on the body with no hung piece of its own.
var _yoke: MeshInstance3D
var _frame := ""
var _armor := -1.0
var _mark := 0
var _hurt := 0.0
var _hurt_drawn := -1.0
## Each mark: [the piece's mesh, its place in that mesh's space, radius].
var _marks: Array = []
var _next := 0
## The last round seen to land on a piece: [mesh, place, when (ms)].
var _seen: Array = []
var _on := false
var _dying := 0.0
var _dark := false
var _ready := 0


func _init(actor: Actor) -> void:
	_actor = actor
	_mark = actor.hit_mark


## Takes in the frame's pieces after they are hung or laid.
func learn(parts: Array, laid: Array) -> void:
	_pieces.clear()
	_ready = 0
	_yoke = null
	for each: Variant in laid:
		if is_instance_valid(each) and not (each as Node).has_meta("of"):
			_yoke = each
	for part: Variant in parts:
		if not is_instance_valid(part):
			continue
		for node in (part as Node).find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			var drawn: MeshInstance3D = null
			for each: Variant in laid:
				if is_instance_valid(each) and (each as Node).get_meta("of", 0) == mesh.get_instance_id():
					drawn = each
			_pieces.append([mesh, drawn])
	_on = false
	_dark = false
	_hurt_drawn = -1.0
	_warm(not laid.is_empty())


## Whether the worn finishes have been drawn yet, on hung pieces and on laid
## ones.
static var _warmed := {}


## The first armor of a session is drawn in its worn finish for one pose,
## which with no damage looks just the same (`step` puts it back), so the
## renderer has its shaders ready before the first hit, not at it.
func _warm(laid: bool) -> void:
	if _pieces.is_empty() or _warmed.has(laid):
		return
	_warmed[laid] = true
	GearShapes.soot()
	GearShapes.dead_glow()
	_draw()


## A round came to `at` along `dir`: "plate" or "cloth" by what of the frame
## it met there, "" for none of it. It is kept for the mark it leaves if it
## turns out to have hurt (`step`).
func struck(at: Vector3, dir: Vector3) -> String:
	if _pieces.is_empty() or dir.is_zero_approx():
		return ""
	var way := dir.normalized()
	var from := at - way * reach.x
	var to := at + way * reach.y
	var kind := ""
	var best := INF
	for piece: Array in _pieces:
		if not is_instance_valid(piece[0]):
			continue
		var mesh := piece[0] as MeshInstance3D
		if mesh.mesh == null:
			continue
		var into := mesh.global_transform.affine_inverse()
		var a := into * from
		var b := into * to
		if not mesh.mesh.get_aabb().grow(0.01).intersects_segment(a, b):
			continue
		var solids := GearShapes.solids(mesh.mesh)
		for stuff: String in solids:
			var shape: TriangleMesh = solids[stuff]
			var hit := shape.intersect_segment(a, b)
			if hit.is_empty():
				continue
			var far := from.distance_squared_to(mesh.global_transform * (hit["position"] as Vector3))
			if far < best:
				best = far
				kind = stuff
				_seen = [mesh, hit["position"], Time.get_ticks_msec()]
	return kind


## Something else drew over the pieces (`FrameDrawIn`): the damage is drawn
## anew at the next pose.
func redraw() -> void:
	_hurt_drawn = -1.0


## Each time the body is posed: what has happened to its armor since.
func step(delta: float) -> void:
	var health := _actor.health
	var armor := health.armor
	var hit := _actor.hit_mark >> 10 != _mark >> 10
	_mark = _actor.hit_mark
	if _actor.frame_id != _frame or _armor < 0.0:
		# Another frame, or the first look at this body: nothing was hit.
		_frame = _actor.frame_id
		_armor = armor
		_marks.clear()
		_next = 0
		_dying = 0.0
	elif armor < _armor:
		if hit:
			_add_mark()
			if armor <= 0.0:
				_break()
	elif armor > _armor and armor >= health.max_armor:
		_marks.clear()
		_next = 0
	_armor = armor
	_hurt = clampf(1.0 - armor / health.max_armor, 0.0, 1.0) if health.max_armor > 0.0 else 0.0
	if _dying > 0.0:
		_dying -= delta
	if _pieces.is_empty():
		return
	# One piece a pose is made ready to be shot at (`GearShapes.solids`).
	if _ready < _pieces.size():
		if is_instance_valid(_pieces[_ready][0]) and (_pieces[_ready][0] as MeshInstance3D).mesh != null:
			GearShapes.solids((_pieces[_ready][0] as MeshInstance3D).mesh)
		_ready += 1
	if _hurt <= 0.0 and _marks.is_empty():
		if _on:
			rest()
		return
	if not _on or absf(_hurt - _hurt_drawn) >= hurt_step or (_hurt >= 1.0) != (_hurt_drawn >= 1.0):
		_draw()
	_lights(_hurt >= 1.0 and (_dying <= 0.0 or fmod(_dying, 0.23) < 0.12))


## Back in the finishes it was built in (whole again, or cloaked, which has
## its own look for every piece).
func rest() -> void:
	_on = false
	_dark = false
	_hurt_drawn = -1.0
	if is_instance_valid(_yoke):
		_yoke.material_overlay = null
	for mesh in _drawn():
		for s in mesh.mesh.get_surface_count():
			if mesh.has_meta("worn"):
				mesh.set_surface_override_material(s, null)
		mesh.remove_meta("worn")


## The meshes the armor is drawn with.
func _drawn() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for piece: Array in _pieces:
		var mesh: Variant = piece[1] if is_instance_valid(piece[1]) else piece[0]
		if is_instance_valid(mesh) and (mesh as MeshInstance3D).mesh != null:
			out.append(mesh)
	return out


func _add_mark() -> void:
	var hard := Actor.hit_strength(_mark)
	var place := _seen if not _seen.is_empty() and Time.get_ticks_msec() - int(_seen[2]) <= seen_for else []
	if place.is_empty():
		# Not a round this machine saw land (a blade, a blast, a shooter out
		# of sight): put where the mark says it came in.
		var way := Vector3(sin(Actor.hit_way(_mark)), 0.0, -cos(Actor.hit_way(_mark)))
		var spot := Vector3(0.0, _actor.eye_height * 0.8, 0.0)
		match Actor.hit_zone(_mark):
			Actor.HIT_STOMACH:
				spot.y = _actor.eye_height * 0.62
			Actor.HIT_LEFT:
				spot.x = -0.2
			Actor.HIT_RIGHT:
				spot.x = 0.2
			Actor.HIT_HEAD, Actor.HIT_NONE:
				return
		# Not all in one hole: strewn by the hit's own count.
		var count := float(_mark >> 10)
		spot += way.cross(Vector3.UP) * sin(count * 2.4) * 0.09 + Vector3.UP * cos(count * 1.7) * 0.07
		var body := _actor.global_transform
		if struck(body * (spot + way * 0.2), body.basis * -way) == "":
			return
		place = _seen
	_seen = []
	var mark := [place[0], place[1], mark_sizes[clampi(hard, 0, mark_sizes.size() - 1)]]
	if _marks.size() < MARKS:
		_marks.append(mark)
	else:
		_marks[_next] = mark
		_next = (_next + 1) % MARKS
	_hurt_drawn = -1.0


## Draws the damage: each piece in its worn finish, told how much armor is
## gone and which marks are its own.
func _draw() -> void:
	for piece: Array in _pieces:
		if not is_instance_valid(piece[0]):
			continue
		var laid := is_instance_valid(piece[1])
		var mesh: MeshInstance3D = piece[1] if laid else piece[0]
		if mesh.mesh == null:
			continue
		if not mesh.has_meta("worn"):
			mesh.set_meta("worn", true)
			for s in mesh.mesh.get_surface_count():
				var worn := GearShapes.worn_mat(mesh.mesh.surface_get_material(s), laid)
				if worn != null:
					mesh.set_surface_override_material(s, worn)
		mesh.set_instance_shader_parameter("hurt", _hurt)
		var k := 0
		for mark: Array in _marks:
			if is_instance_valid(mark[0]) and mark[0] == piece[0]:
				var at: Vector3 = mark[1]
				if laid:
					at = (mesh.get_meta("to_body") as Transform3D) * at
				mesh.set_instance_shader_parameter("mark%d" % k, Vector4(at.x, at.y, at.z, mark[2]))
				k += 1
		for left in range(k, MARKS):
			mesh.set_instance_shader_parameter("mark%d" % left, Vector4.ZERO)
	if is_instance_valid(_yoke):
		_yoke.material_overlay = GearShapes.soot() if _hurt >= 1.0 else null
	_on = true
	_hurt_drawn = _hurt


## The frame's lit parts, out or burning.
func _lights(out: bool) -> void:
	if out == _dark:
		return
	_dark = out
	for mesh in _drawn():
		for s in mesh.mesh.get_surface_count():
			var plain := mesh.mesh.surface_get_material(s) as StandardMaterial3D
			if plain != null and plain.emission_enabled:
				mesh.set_surface_override_material(s, GearShapes.dead_glow() if out else null)


## The armor gives way: a burst of pieces and the crack of it, for everyone
## near and in the wearer's own ears (`Actor.armor_broke`, which their visor
## stutters at).
func _break() -> void:
	_dying = lights_out
	var way := Actor.hit_way(_mark)
	var out := _actor.global_basis * Vector3(sin(way), 0.0, -cos(way))
	var at := _actor.global_position + Vector3.UP * _actor.eye_height * 0.75 + out * 0.22
	if not _seen.is_empty() and is_instance_valid(_seen[0]):
		at = (_seen[0] as Node3D).global_transform * (_seen[1] as Vector3)
	elif not _marks.is_empty() and is_instance_valid(_marks[-1][0]):
		at = (_marks[-1][0] as Node3D).global_transform * (_marks[-1][1] as Vector3)
	ShotFx.armor_break(_actor.get_parent(), at, out, _paint(), _actor.global_position.y)
	if _actor.is_player:
		Sfx.play("armor_lost")
	elif Time.get_ticks_msec() - int(_actor.get_meta("break_heard", -100000)) > 1000:
		Sfx.play("plate_break", at, 0.0, 70.0, 7.0)
	_actor.armor_broke.emit()


## The colour its pieces fly in: the first plate's own paint.
func _paint() -> Color:
	for mesh in _drawn():
		for s in mesh.mesh.get_surface_count():
			var m := mesh.mesh.surface_get_material(s)
			if m != null and m.has_meta("finish") and str((m.get_meta("finish") as Array)[0]) == "plate":
				return (m.get_meta("finish") as Array)[1]
	return Color(0.3, 0.31, 0.33)
