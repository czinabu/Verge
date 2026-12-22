class_name FlightHolo
extends Node3D
## A small hologram of yourself that the watch beams out ahead and to the
## left of the eyes while you fly in first person (Caleb's ask, after the ship
## silhouette in a cockpit), so you can see your attitude and pose from
## outside while looking out of your own eyes. It is your own body: the
## same meshes both views show, on the same skeleton as posed this frame,
## drawn once more small (never a second model or a second pose), with the
## rig and the helmet, seen from behind and a little above against a level
## ring, so it pitches, rolls and turns with you. Round it are the flight's
## readouts, without a number (the visor has those): the rig glows in its
## heat's colour, a plate under the feet is the ground and rises to meet
## you, and an arrow shows where the body is really going. A faint beam
## runs to it from the watch, so it is the watch's projection in the world,
## not a screen overlay.
##
## View only and first person only: `Hud.Wrist` mounts it (beside the
## emote wheel's hologram, `Hud.EmoteHolo`), it reads the skin and never
## the simulation, and the phone's "Flight hologram" toggle
## (`GameSettings.flight_hologram`) turns it off. Three draws a frame:
## the body, the rig with the helmet, and the strokes.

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


var _mesh := ImmediateMesh.new()
var _draw: MeshInstance3D
## The figure (`_dress`): the body, and the rig with the helmet, the pieces
## merged into it and where each is this frame.
var _body: MeshInstance3D
var _body_on: Skeleton3D
var _body_mat: ShaderMaterial
var _rig: MeshInstance3D
var _rig_mat: ShaderMaterial
var _pieces: Array = []
var _places: Array[Transform3D] = []
var _worn_key := 0
## The most pieces the rig and helmet may have (`places` in the shader), and
## where one that is hidden goes.
const MOST_PIECES := 96
const GONE := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
var _skeleton: Skeleton3D
var _probe: SkeletonModifier3D
## Where the hips are (world) as last posed, read by `_probe` after every
## other modifier, since the skeleton puts its poses back once drawn.
var _hips := Vector3.INF
## This frame's strokes: [a, b, ink, width, outlined, taper (0 comes to a point)].
var _strokes: Array = []


func _ready() -> void:
	top_level = true
	var solid := load("res://assets/shaders/flight_holo.gdshader") as Shader
	_body_mat = ShaderMaterial.new()
	_body_mat.shader = solid
	_body_mat.render_priority = 1
	_rig_mat = _body_mat.duplicate()
	_rig_mat.set_shader_parameter("pieced", true)
	_places.resize(MOST_PIECES)
	_places.fill(GONE)
	_body = _figure("Body", _body_mat)
	_rig = _figure("Rig", _rig_mat)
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


func _figure(part: String, mat: ShaderMaterial) -> MeshInstance3D:
	var shape := MeshInstance3D.new()
	shape.name = part
	shape.material_override = mat
	shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shape.top_level = true
	# Drawn far from where its bounds say (`to_holo`).
	shape.extra_cull_margin = 100.0
	add_child(shape)
	return shape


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
		_hips = Vector3.INF
		if skeleton != null:
			_probe = WeaponArm.Hook.new()
			_probe.name = "FlightHoloProbe"
			_probe.run = _read_pose
			skeleton.add_child(_probe)
	if _hips == Vector3.INF:
		return
	var hips: Vector3 = _hips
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
	_rig_mat.set_shader_parameter("rig_ink", hot if readouts else INK)
	_dress(skin, skeleton)
	# Every lit flame.
	if skin.has_method("rig_marks"):
		for mark: Array in skin.call("rig_marks"):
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


## How far under the feet the plate is drawn with the ground `height` m
## below (body scale, metres).
func plate_depth(height: float) -> float:
	return plate_drop * sqrt(clampf(height / plate_reach, 0.0, 1.0))


## The ground under you: a plate on a stem below the feet, sliding up to meet
## them as you come down, and red when a cut-out from here would hurt.
func _draw_plate(p: Actor, hips: Vector3, place: Callable, eye: Vector3, faint: Color) -> void:
	var height := p.height_above_ground(plate_reach)
	if height >= plate_reach:
		return
	var feet := Vector3(hips.x, p.global_position.y, hips.z)
	var at := feet + Vector3.DOWN * plate_depth(height)
	var warn := Hud.landing_warning(p)
	var ink := Color(1.0, 0.3, 0.15, 0.95 * shown) if warn > 0.0 else Color(faint, 0.8 * shown)
	for i in 20:
		var a := Vector3(cos(TAU * i / 20.0), 0.0, sin(TAU * i / 20.0)) * plate_radius
		var b := Vector3(cos(TAU * (i + 1) / 20.0), 0.0, sin(TAU * (i + 1) / 20.0)) * plate_radius
		_line(place.call(at + a), place.call(at + b), eye, ink, stroke)
	for arm: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		_line(place.call(at - arm * plate_radius * 0.3), place.call(at + arm * plate_radius * 0.3), eye, ink, stroke * 0.7)
	_line(place.call(hips), place.call(at), eye, ink, stroke * 0.7)


## Keeps the figure in step with what is worn: the body a second drawing of
## the skin's one-piece mesh on the same skeleton, the rig and helmet one
## merged mesh (`_merge`) whose every piece is put where its original is.
func _dress(skin: Node, skeleton: Skeleton3D) -> void:
	var worn: MeshInstance3D = skin.call("shadow_copy")
	_body.visible = worn != null
	if worn != null:
		if _body.mesh != worn.mesh or _body_on != skeleton:
			_body_on = skeleton
			_body.mesh = worn.mesh
			_body.skin = worn.skin
			_body.skeleton = _body.get_path_to(skeleton)
		_body.global_transform = worn.global_transform
	var key := 17
	var from: Array = skin.call("holo_pieces")
	for node: Node in from:
		key = (key * 1000003) ^ node.get_instance_id()
	if key != _worn_key:
		_worn_key = key
		_merge(from, skin.call("rig_holders"), skin.call("rig_flames"))
	for i in _pieces.size():
		var piece: Variant = _pieces[i]
		_places[i] = (piece as Node3D).global_transform if is_instance_valid(piece) and (piece as Node3D).is_visible_in_tree() else GONE
	_rig_mat.set_shader_parameter("places", _places)


## The still pieces under `from` as one mesh, so the whole rig and helmet
## cost one draw: each vertex carries its piece's number (UV.x) and whether
## it is the rig's (UV.y, tinted by heat). The rig's own flames are left
## out; they are drawn as strokes.
func _merge(from: Array, rig: Array, flames: Array) -> void:
	_pieces.clear()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var marks := PackedVector2Array()
	var indices := PackedInt32Array()
	for root: Node in from:
		var found := root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			found.append(root)
		for piece: MeshInstance3D in found:
			if _pieces.size() >= MOST_PIECES or piece.mesh == null or piece.skin != null \
					or flames.any(func(f: Node) -> bool: return f == piece or f.is_ancestor_of(piece)):
				continue
			var mark := Vector2(_pieces.size(), 1.0 if rig.has(root) else 0.0)
			for surface in piece.mesh.get_surface_count():
				if piece.mesh is ArrayMesh and (piece.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
					continue
				var arrays: Array = (piece.mesh as PrimitiveMesh).get_mesh_arrays() if piece.mesh is PrimitiveMesh \
						else MeshArrays.of(piece.mesh, surface)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				if points.is_empty() or arrays[Mesh.ARRAY_NORMAL] == null:
					continue
				var base := verts.size()
				verts.append_array(points)
				normals.append_array(arrays[Mesh.ARRAY_NORMAL])
				var own := PackedVector2Array()
				own.resize(points.size())
				own.fill(mark)
				marks.append_array(own)
				if arrays[Mesh.ARRAY_INDEX] == null:
					for v in points.size():
						indices.append(base + v)
				else:
					for v: int in arrays[Mesh.ARRAY_INDEX]:
						indices.append(base + v)
			_pieces.append(piece)
	_rig.mesh = null
	if verts.is_empty():
		return
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = marks
	out[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	_rig.mesh = mesh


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


## Run by `_probe` after the other modifiers: where the hips are.
func _read_pose() -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	var bone := _skeleton.find_bone("Hips")
	if bone >= 0:
		_hips = _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin


func _drop_probe() -> void:
	if _probe != null and is_instance_valid(_probe):
		_probe.queue_free()
	_probe = null
	_skeleton = null
	_hips = Vector3.INF
