class_name FlightHolo
extends Node3D
## A small hologram of yourself that the watch beams out ahead and to the
## left of the eyes while you fly in first person (Caleb's ask, after the ship
## silhouette in a cockpit), so you can see your attitude and pose from
## outside while looking out of your own eyes. It is drawn from your own
## body's skeleton as it was posed this frame (the same bones both views
## show, so it is never a second model or a second pose), seen from behind
## and a little above against a level ring: it pitches, rolls and turns
## with you, the limbs move as yours do (the lead into a turn, a skater's
## strides), the rig shows as its wingtips and lit flames, and a line ahead
## shows where the body is really going. A faint beam runs to it from the
## watch, so it is the watch's projection in the world, not a screen overlay.
##
## View only and first person only: `Hud.Wrist` mounts it (beside the
## emote wheel's hologram, `Hud.EmoteHolo`), it reads the skin and never
## the simulation, and the phone's "Flight hologram" toggle
## (`GameSettings.flight_hologram`) turns it off. One draw a frame.

const GameSettings := preload("res://core/settings/game_settings.gd")
const WeaponArm := preload("res://core/visual/weapon_arm.gd")
const INK := Color(0.45, 0.95, 1.0)

## Where the figure stands (Caleb's call, since the wrist is out of view
## while flying): beamed from the watch to a spot in the world ahead and
## to the left of the eyes, `ahead` metres out, at a share of the way from
## the view's middle to its left and top edges (`corner`, so it keeps its
## place whatever the field of view; a little under the middle, clear of
## the visor's minimap in the top left corner and the vitals under it,
## Caleb's ask); and how big a 1.8 m body is drawn.
## The beam comes up from the watch on the wrist, in view or not.
var ahead := 0.6
var corner := Vector2(0.68, -0.12)
var size := 0.17
## The angle it is seen from: above (radians down onto it) and from the
## side (a three-quarter view, so a dive and a climb read).
var view_down := 0.38
var view_side := -0.4
## The level ring (metres round the hips, body scale), the speed line
## (metres a m/s, body scale) and the strokes' width (metres, display scale).
var ring_radius := 1.15
var speed_scale := 0.05
var stroke := 0.0028
## Seconds to fade in or out.
var fade_time := 0.25
## Draws the readouts round the figure as well: the ground plate, the arrow
## of where you are going, and the rig in its heat's colour.
var readouts := true
## The ground plate under the figure: how far under the feet it stands
## (body scale, metres) with the ground `plate_reach` metres below, where it
## fades out; nearer it rises by the square root, so the last metres read.
var plate_drop := 1.7
var plate_reach := 40.0
var plate_radius := 0.75
## Every stroke is laid over a wider dark one (`outline` times its width,
## at `outline_alpha` of its own), so the figure reads on bright sand and
## snow as well as on a dark sky (Caleb's ask, the Dune Sea).
var outline := 2.4
var outline_alpha := 0.6
const SHADE := Color(0.0, 0.04, 0.07)

## How far in it is, 0 to 1.
var shown := 0.0

## The bones drawn and the lines between them: each bone to its parent when
## both are drawn (the human rig's names; another rig's are simply absent).
const BONES := ["Hips", "Abdomen", "Torso", "Chest", "Neck", "Head",
		"Shoulder.L", "UpperArm.L", "LowerArm.L", "Wrist.L",
		"Shoulder.R", "UpperArm.R", "LowerArm.R", "Wrist.R",
		"UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]

var _mesh := ImmediateMesh.new()
var _draw: MeshInstance3D
## The figure: a copy of the body's one-piece mesh on the same skeleton, and
## a copy of each piece of the rig and helmet, [copy, original].
var _body: MeshInstance3D
var _pieces: Array = []
var _pieces_key := 0
var _body_mat: ShaderMaterial
var _rig_mat: ShaderMaterial
var _skeleton: Skeleton3D
var _probe: SkeletonModifier3D
## The bones' places (world) as last posed, read by `_probe` after every
## other modifier, since the skeleton puts its poses back once drawn.
var _posed := {}
var _ids: Array[int] = []
var _parents: Array[int] = []
## This frame's strokes: [a, b, ink, width, outlined].
var _strokes: Array = []


func _ready() -> void:
	top_level = true
	var solid := load("res://assets/shaders/flight_holo.gdshader") as Shader
	_body_mat = ShaderMaterial.new()
	_body_mat.shader = solid
	_body_mat.render_priority = 1
	_rig_mat = _body_mat.duplicate()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/flight_holo_lines.gdshader")
	mat.render_priority = 2
	_draw = MeshInstance3D.new()
	_draw.name = "Figure"
	_draw.mesh = _mesh
	_draw.material_override = mat
	_draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_draw.top_level = true
	add_child(_draw)


func _exit_tree() -> void:
	_drop_probe()


## Whether `p` flies in a way the hologram is for: in the air (or on a
## skate) with a working rig, alive and on foot.
static func flying(p: Actor) -> bool:
	if p == null or p.is_dead or p.vehicle != null or not p.flight.enabled or not p.flight.working():
		return false
	var f := p.flight
	return f.is_gliding or f.is_hovering or f.is_thrusting or f.is_boosting or f.is_skating or f.is_skimming \
			or (not p.is_on_floor() and p.airborne_time > 0.3)


## Whether the hologram is wanted for `p` now: flying, first person, the
## setting on, and nothing else in front of the eyes (the phone, the card).
static func wanted(p: Actor, controller: PlayerController, card_up: bool) -> bool:
	if controller == null or controller.camera == null or not GameSettings.flight_hologram:
		return false
	if controller.is_third_person() or controller.phone_out or card_up or controller.sighted:
		return false
	return flying(p)


## Eases the hologram toward `on` and draws `p`'s body into it, from the
## eyes of `camera`, with a beam back to the watch at `watch` when it is in
## view. Called each frame by the watch.
func update(p: Actor, camera: Camera3D, on: bool, watch: Vector3, delta: float) -> void:
	shown = move_toward(shown, 1.0 if on else 0.0, delta / maxf(fade_time, 0.01)) if delta > 0.0 else (1.0 if on else 0.0)
	visible = shown > 0.0 and watch != Vector3.INF
	_mesh.clear_surfaces()
	if not visible or camera == null or p == null or watch == Vector3.INF:
		_drop_probe()
		return
	var skin := p.get_node_or_null("Skin")
	var skeleton: Skeleton3D = skin.call("bones") if skin != null and skin.has_method("bones") else null
	if skeleton != _skeleton:
		_drop_probe()
		_skeleton = skeleton
		_ids.clear()
		_parents.clear()
		_posed.clear()
		if skeleton != null:
			_index_bones(skeleton)
			_probe = WeaponArm.Hook.new()
			_probe.name = "FlightHoloProbe"
			_probe.run = _read_pose
			skeleton.add_child(_probe)
	if _posed.is_empty():
		return
	var hips: Vector3 = _posed.get(_ids[0], p.global_position + Vector3.UP)
	var look := camera.global_basis.orthonormalized()
	var yaw := atan2(look.z.x, look.z.z)
	# From the world to the figure's own frame: level, facing the way the
	# view does, round the hips. Then into the corner of the view, seen from
	# behind, a little above and a little to the side.
	var to_body := Basis(Vector3.UP, yaw).inverse()
	var scale_by := size / 1.8
	var tall := tan(deg_to_rad(camera.fov) * 0.5)
	var screen := camera.get_viewport().get_visible_rect().size
	var wide := tall * (screen.x / maxf(screen.y, 1.0))
	var middle := camera.global_position + look * Vector3(-wide * corner.x * ahead, tall * corner.y * ahead, -ahead)
	global_position = middle
	# Faced from the eyes to where it stands, not along the view, so off in
	# the corner it is still seen from behind and its ring lies level.
	var facing := Basis.looking_at(middle - camera.global_position, look.y)
	var turn := facing * Basis(Vector3.RIGHT, view_down) * Basis(Vector3.UP, view_side)
	var place := func(at: Vector3) -> Vector3:
		return middle + turn * (to_body * (at - hips)) * scale_by
	var eye := camera.global_position
	var flicker := 0.9 + 0.1 * sin(Time.get_ticks_msec() * 0.031)
	var ink := Color(INK, 0.95 * shown * flicker)
	var faint := Color(INK, 0.45 * shown * flicker)
	_strokes.clear()
	# The level ring, flat whatever the body does, so its pitch and roll read.
	var ring := 24
	for i in ring:
		var a := TAU * i / ring
		var b := TAU * (i + 1) / ring
		var flat_a := hips + Basis(Vector3.UP, yaw) * Vector3(cos(a), 0.0, sin(a)) * ring_radius
		var flat_b := hips + Basis(Vector3.UP, yaw) * Vector3(cos(b), 0.0, sin(b)) * ring_radius
		_line(place.call(flat_a), place.call(flat_b), eye, faint, stroke * 0.7)
	# The nose of the ring: the way the view faces.
	_line(place.call(hips + Basis(Vector3.UP, yaw) * Vector3(0, 0, -ring_radius)),
			place.call(hips + Basis(Vector3.UP, yaw) * Vector3(0, 0, -ring_radius * 1.25)), eye, faint, stroke)
	# The body, the rig and the helmet: your own meshes, carried into place.
	var small := (turn * to_body).scaled(Vector3.ONE * scale_by)
	var to_holo := Transform3D(small, middle - small * hips)
	var hot := Hud.heat_color(p.flight.heat / maxf(p.flight.max_heat, 1.0), p.flight.overheated)
	for m: ShaderMaterial in [_body_mat, _rig_mat]:
		m.set_shader_parameter("to_holo", to_holo)
		m.set_shader_parameter("shown", shown * flicker)
	_rig_mat.set_shader_parameter("ink", hot if readouts else INK)
	_rig_mat.set_shader_parameter("core", Color(hot * 0.18, 1.0) if readouts else Color(0.02, 0.16, 0.22))
	_dress(skin, skeleton)
	# Every lit flame.
	if skin.has_method("rig_marks"):
		for mark: Array in skin.call("rig_marks"):
			if mark.size() > 2:
				var root: Vector3 = place.call(mark[0])
				_strokes.append([root, root + (place.call(mark[1]) - root) * 1.4, Color(1.0, 0.72, 0.3, 0.95 * shown), stroke * 3.0, false, 0.0])
	if readouts:
		_draw_plate(p, hips, place, eye, faint)
		# Where the body is really going: an arrow, longer with speed.
		var going := (p.velocity * speed_scale).limit_length(2.0)
		if going.length() > 0.12:
			var from: Vector3 = place.call(hips + going.normalized() * 0.5)
			var tip: Vector3 = place.call(hips + going.normalized() * 0.5 + going)
			var bright := Color(1.0, 1.0, 1.0, 0.95 * shown)
			_line(from, tip, eye, bright, stroke)
			_strokes.append([tip, tip + (tip - from).normalized() * size * 0.13, bright, stroke * 5.0, true, 0.0])
	# The faint beam it is thrown on, up from the watch face.
	_line(watch, middle + turn * Vector3.DOWN * size * 0.6, eye, Color(INK, 0.12 * shown), stroke * 2.0, false)
	# The dark edges first, under every bright stroke, then the strokes.
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: Array in _strokes:
		if s[4]:
			_ribbon(s[0], s[1], eye, Color(SHADE, minf(0.75, (s[2] as Color).a * outline_alpha + 0.15 * shown)), s[3] * outline if s[5] > 0.0 else s[3] * 1.4, s[5])
	for s: Array in _strokes:
		_ribbon(s[0], s[1], eye, s[2], s[3], s[5])
	_mesh.surface_end()


## The ground under you: a plate on a stem below the feet, sliding up to meet
## them as you come down, and red when a cut-out from here would hurt.
func _draw_plate(p: Actor, hips: Vector3, place: Callable, eye: Vector3, faint: Color) -> void:
	var height := p.height_above_ground(plate_reach)
	if height >= plate_reach:
		return
	var feet := Vector3(hips.x, p.global_position.y, hips.z)
	var at := feet + Vector3.DOWN * plate_drop * sqrt(clampf(height / plate_reach, 0.0, 1.0))
	var warn := Hud.landing_warning(p)
	var ink := Color(1.0, 0.3, 0.15, 0.95 * shown) if warn > 0.0 else Color(faint, 0.8 * shown)
	for i in 20:
		var a := Vector3(cos(TAU * i / 20.0), 0.0, sin(TAU * i / 20.0)) * plate_radius
		var b := Vector3(cos(TAU * (i + 1) / 20.0), 0.0, sin(TAU * (i + 1) / 20.0)) * plate_radius
		_line(place.call(at + a), place.call(at + b), eye, ink, stroke)
	for arm: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		_line(place.call(at - arm * plate_radius * 0.3), place.call(at + arm * plate_radius * 0.3), eye, ink, stroke * 0.7)
	_line(place.call(hips), place.call(at), eye, ink, stroke * 0.7)


## Keeps the figure's copies in step with what is worn, and each stiff piece
## where its original is.
func _dress(skin: Node, skeleton: Skeleton3D) -> void:
	var worn: MeshInstance3D = skin.call("shadow_copy")
	if worn != null and (_body == null or not is_instance_valid(_body) or _body.mesh != worn.mesh or _body.get_parent() != skeleton):
		_drop_body()
		_body = _copy_of(worn, _body_mat)
		_body.name = "FlightHoloBody"
		_body.skin = worn.skin
		_body.transform = worn.transform
		skeleton.add_child(_body)
		_body.skeleton = _body.get_path_to(skeleton)
	var from: Array = skin.call("holo_pieces")
	var key := hash(from.map(func(n: Node) -> int: return n.get_instance_id()))
	if key != _pieces_key:
		_pieces_key = key
		_drop_pieces()
		for i in from.size():
			for mi: MeshInstance3D in (from[i] as Node).find_children("*", "MeshInstance3D", true, false):
				if mi.mesh == null or mi.skin != null or mi.has_meta("flame"):
					continue
				var copy := _copy_of(mi, _rig_mat if skin.call("rig_holders").has(from[i]) else _body_mat)
				copy.top_level = true
				add_child(copy)
				_pieces.append([copy, mi])
	for pair: Array in _pieces:
		var original: Variant = pair[1]
		var copy: MeshInstance3D = pair[0]
		copy.visible = is_instance_valid(original) and original.is_visible_in_tree()
		if copy.visible:
			copy.global_transform = original.global_transform


func _copy_of(of: MeshInstance3D, mat: Material) -> MeshInstance3D:
	var copy := MeshInstance3D.new()
	copy.mesh = of.mesh
	copy.material_override = mat
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	copy.extra_cull_margin = 100.0
	return copy


func _drop_body() -> void:
	if _body != null and is_instance_valid(_body):
		_body.queue_free()
	_body = null


func _drop_pieces() -> void:
	for pair: Array in _pieces:
		if is_instance_valid(pair[0]):
			pair[0].queue_free()
	_pieces.clear()


## Queues a stroke from `a` to `b` (drawn once all are in, over its dark
## edge when `outlined`).
func _line(a: Vector3, b: Vector3, _eye: Vector3, ink: Color, width: float, outlined := true) -> void:
	_strokes.append([a, b, ink, width, outlined, 1.0])


## Draws a stroke from `a` to `b` as a thin ribbon facing `eye`.
func _ribbon(a: Vector3, b: Vector3, eye: Vector3, ink: Color, width: float, taper := 1.0) -> void:
	var along := b - a
	if along.length_squared() < 1e-10:
		return
	var side := along.cross(eye - a).normalized() * width * 0.5
	_mesh.surface_set_color(ink)
	_mesh.surface_add_vertex(a - side)
	_mesh.surface_add_vertex(a + side)
	_mesh.surface_add_vertex(b + side * taper)
	_mesh.surface_add_vertex(a - side)
	_mesh.surface_add_vertex(b + side * taper)
	_mesh.surface_add_vertex(b - side * taper)


static func _in_view(camera: Camera3D, at: Vector3) -> bool:
	return not camera.is_position_behind(at) \
			and Rect2(Vector2.ZERO, camera.get_viewport().get_visible_rect().size).has_point(camera.unproject_position(at))


func _index_bones(skeleton: Skeleton3D) -> void:
	var drawn := {}
	for bone_name: String in BONES:
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			drawn[bone] = true
			_ids.append(bone)
	for bone in _ids:
		var parent := skeleton.get_bone_parent(bone)
		while parent >= 0 and not drawn.has(parent):
			parent = skeleton.get_bone_parent(parent)
		_parents.append(parent)


## Run by `_probe` after the other modifiers: where every drawn bone is.
func _read_pose() -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	var frame := _skeleton.global_transform
	for bone in _ids:
		_posed[bone] = frame * _skeleton.get_bone_global_pose(bone).origin


func _drop_probe() -> void:
	_drop_body()
	_drop_pieces()
	_pieces_key = 0
	if _probe != null and is_instance_valid(_probe):
		_probe.queue_free()
	_probe = null
	_skeleton = null
	_posed.clear()
