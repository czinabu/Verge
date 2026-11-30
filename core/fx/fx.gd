class_name Fx
extends RefCounted
## Throwaway greybox effects. Skipped entirely on a headless server.


## A shot, bright enough to bloom and drawn with no fog, so a muzzle line
## still shows who fired when the storm is up. Walls still hide it.
static func shot_material(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color.r * 1.6, color.g * 1.6, color.b * 1.6, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mat.disable_fog = true
	return mat


static func tracer(parent: Node, from: Vector3, to: Vector3, color := Color(1.0, 0.85, 0.4)) -> void:
	if parent == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.03, 0.03, length)
	mesh.material = shot_material(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	var dir := (to - from).normalized()
	var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
	node.look_at_from_position((from + to) * 0.5, to, up)
	parent.get_tree().create_timer(0.05).timeout.connect(node.queue_free)


## The most bullet marks left on walls at once; the oldest goes first.
const MAX_MARKS := 48
## How long a bullet mark stays on a wall, in seconds.
const MARK_LIFE := 8.0
## Impacts further from the camera than this are not drawn at all.
const IMPACT_RANGE := 70.0
## How near the eyes a flying spark or chunk may pass (`_past_eyes`), m.
const NEAR_EYES := 1.2

## The marks left on walls, oldest first. Untyped, since it holds freed ones
## until `_leave_mark` sweeps them out.
static var _marks: Array = []
static var _mark_mesh: QuadMesh
static var _puff_mesh: SphereMesh


## Where a round struck: a quick puff off the surface, dust off the world or
## a hot spark off a body, and on the world a dark mark that stays a few
## seconds. `normal` is the face it struck (zero when unknown).
static func impact(parent: Node, at: Vector3, normal: Vector3, on_body: bool) -> void:
	if _headless(parent):
		return
	# Too far to be seen: a big battle fires thousands of rounds nobody sees land.
	var camera := parent.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(at) > IMPACT_RANGE:
		return
	if _puff_mesh == null:
		_puff_mesh = SphereMesh.new()
		_puff_mesh.radius = 1.0
		_puff_mesh.height = 2.0
		_puff_mesh.radial_segments = 8
		_puff_mesh.rings = 4
	var color := Color(1.0, 0.55, 0.25, 0.9) if on_body else Color(0.72, 0.68, 0.6, 0.7)
	var mat := _glow_mat(color)
	var puff := MeshInstance3D.new()
	puff.mesh = _puff_mesh
	puff.material_override = mat
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.scale = Vector3.ONE * 0.04
	parent.add_child(puff)
	puff.global_position = at + normal * 0.05
	var tween := puff.create_tween()
	tween.tween_property(puff, "scale", Vector3.ONE * (0.12 if on_body else 0.2), 0.16).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tween.tween_callback(puff.queue_free)
	if on_body or normal.is_zero_approx():
		return
	_leave_mark(parent, at, normal)


static func _leave_mark(parent: Node, at: Vector3, normal: Vector3) -> void:
	if _mark_mesh == null:
		_mark_mesh = QuadMesh.new()
		_mark_mesh.size = Vector2(0.1, 0.1)
		var mat := StandardMaterial3D.new()
		# A round hole with a scorched rim fading out, not a square.
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.6, 1.0])
		ramp.colors = PackedColorArray([Color(0, 0, 0, 1), Color(0.05, 0.04, 0.03, 0.95),
				Color(0.12, 0.1, 0.08, 0.5), Color(0.2, 0.18, 0.15, 0.0)])
		var tex := GradientTexture2D.new()
		tex.gradient = ramp
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(0.5, 0.0)
		tex.width = 32
		tex.height = 32
		mat.albedo_texture = tex
		mat.albedo_color = Color(1, 1, 1, 0.9)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mark_mesh.material = mat
	# Marks fade and free themselves, and a scene change frees the rest, so
	# the list holds freed ones: test each as a plain value (a freed object
	# cannot be passed as a Node3D).
	_marks = _marks.filter(func(m: Variant) -> bool: return is_instance_valid(m))
	while _marks.size() >= MAX_MARKS:
		(_marks.pop_front() as Node3D).queue_free()
	var mark := MeshInstance3D.new()
	mark.mesh = _mark_mesh
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mark)
	var up := Vector3.RIGHT if absf(normal.y) > 0.99 else Vector3.UP
	# A quad faces its +Z: look from behind the face so +Z points out of it.
	mark.look_at_from_position(at + normal * 0.012, at - normal, up)
	_marks.append(mark)
	var tween := mark.create_tween()
	tween.tween_interval(MARK_LIFE - 2.0)
	tween.tween_property(mark, "transparency", 1.0, 2.0)
	tween.tween_callback(mark.queue_free)


static func _headless(parent: Node) -> bool:
	return parent == null or not parent.is_inside_tree() or DisplayServer.get_name() == "headless"


static func _glow_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	return mat


## A charged shot's beam: thick, bright and slow to fade, so everyone can
## see where it came from.
static func beam(parent: Node, from: Vector3, to: Vector3, color: Color, life := 0.6) -> void:
	if _headless(parent):
		return
	var length := from.distance_to(to)
	if length < 0.1:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.06
	mesh.bottom_radius = 0.06
	mesh.height = length
	mesh.radial_segments = 6
	mesh.rings = 1
	var mat := shot_material(color, 0.9)
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	var dir := (to - from).normalized()
	var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
	node.look_at_from_position((from + to) * 0.5, to, up)
	node.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	var tween := node.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, life)
	tween.parallel().tween_property(node, "scale", Vector3(0.2, 1.0, 0.2), life)
	tween.tween_callback(node.queue_free)


## A short glowing streak behind a round in flight.
static func trail(parent: Node, from: Vector3, to: Vector3, color: Color) -> void:
	if _headless(parent):
		return
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.08, 0.08, length)
	var mat := shot_material(color, 0.7)
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	var dir := (to - from).normalized()
	var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
	node.look_at_from_position((from + to) * 0.5, to, up)
	var tween := node.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.25)
	tween.tween_callback(node.queue_free)


## A soft puff of smoke, snow or spray that swells to `size` and fades as it
## rises a little: what a sliding tyre or a drifting hover throws up. Too far
## from the camera to be seen, it is skipped.
static func puff(parent: Node, at: Vector3, size: float, color: Color) -> void:
	if _headless(parent):
		return
	var camera := parent.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(at) > IMPACT_RANGE:
		return
	if _puff_mesh == null:
		_puff_mesh = SphereMesh.new()
		_puff_mesh.radius = 1.0
		_puff_mesh.height = 2.0
		_puff_mesh.radial_segments = 8
		_puff_mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	var node := MeshInstance3D.new()
	node.mesh = _puff_mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3.ONE * size * 0.3
	parent.add_child(node)
	node.global_position = at
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * size, 0.5).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(node, "global_position", at + Vector3.UP * size * 0.6, 0.5)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tween.tween_callback(node.queue_free)


## A cloud of dust kicked up by a crash: a handful of soft round billboards
## (a radial falloff, no hard edge) that billow out from `at` to about
## `size` m, drift up and thin away over a second or so. Unlike `puff`'s
## low ball it never shows an outline (playtest round 5: the crash's dust
## read as a flat pale wedge).
static func dust(parent: Node, at: Vector3, size: float, color: Color) -> void:
	if _headless(parent) or size <= 0.0:
		return
	var camera := parent.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(at) > IMPACT_RANGE:
		return
	if _dust_tex == null:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1, 1, 1, 1))
		ramp.set_color(1, Color(1, 1, 1, 0))
		ramp.add_point(0.45, Color(1, 1, 1, 0.55))
		_dust_tex = GradientTexture2D.new()
		_dust_tex.gradient = ramp
		_dust_tex.fill = GradientTexture2D.FILL_RADIAL
		_dust_tex.fill_from = Vector2(0.5, 0.5)
		_dust_tex.fill_to = Vector2(1.0, 0.5)
		_dust_tex.width = 64
		_dust_tex.height = 64
	for i in 6:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.albedo_texture = _dust_tex
		var tint := color.lerp(Color(color.r * 0.8, color.g * 0.8, color.b * 0.8, color.a), _rng.randf())
		mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.0)
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		var cloud := MeshInstance3D.new()
		cloud.mesh = quad
		cloud.material_override = mat
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var start := size * _rng.randf_range(0.25, 0.4)
		cloud.scale = Vector3.ONE * start
		parent.add_child(cloud)
		var spread := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.0, 0.4), _rng.randf_range(-1.0, 1.0)) * size * 0.3
		cloud.global_position = at + spread
		var life := _rng.randf_range(0.9, 1.5)
		var tween := cloud.create_tween()
		tween.tween_property(mat, "albedo_color:a", color.a * _rng.randf_range(0.6, 1.0), 0.12)
		tween.parallel().tween_property(cloud, "scale", Vector3.ONE * size * _rng.randf_range(0.8, 1.2), life) \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.parallel().tween_property(cloud, "global_position", at + spread * 2.0 + Vector3.UP * size * 0.35, life) \
				.set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(mat, "albedo_color:a", 0.0, life - 0.12).set_delay(0.12).set_ease(Tween.EASE_IN)
		tween.tween_callback(cloud.queue_free)


## A plasma or arc burst: a glowing ball that swells to `radius` and fades.
static func burst(parent: Node, at: Vector3, radius: float, color: Color) -> void:
	if _headless(parent) or radius <= 0.0:
		return
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var mat := _glow_mat(Color(color.r, color.g, color.b, 0.75))
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3.ONE * 0.2
	parent.add_child(node)
	node.global_position = at
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 6.0
	light.omni_range = radius * 2.5
	node.add_child(light)
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * radius, 0.18).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tween.parallel().tween_property(light, "light_energy", 0.0, 0.45)
	tween.tween_callback(node.queue_free)


## Sparks off metal striking something: `count` hot specks thrown from
## `at` around `away` (the way the struck body went) and up, falling and
## shrinking out within half a second. One shared mesh, no lights, so a
## pile-up costs a few dozen tiny draws for a moment.
static var _spark_mesh: BoxMesh

static func sparks(parent: Node, at: Vector3, away: Vector3, count: int) -> void:
	if _headless(parent) or count <= 0:
		return
	var camera := parent.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(at) > IMPACT_RANGE:
		return
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.025, 0.025, 0.16)
		_spark_mesh.material = _glow_mat(Color(1.0, 0.72, 0.3))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var out := Vector3(away.x, 0.0, away.z).normalized() if Vector2(away.x, away.z).length() > 0.01 else Vector3.UP
	for i in count:
		var spark := MeshInstance3D.new()
		spark.mesh = _spark_mesh
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(spark)
		spark.global_position = at
		var side := out.cross(Vector3.UP).normalized() if out != Vector3.UP else Vector3.RIGHT
		var dir := (-out * rng.randf_range(0.2, 1.0) + side * rng.randf_range(-1.0, 1.0)
				+ Vector3.UP * rng.randf_range(0.3, 1.2)).normalized()
		var fly := rng.randf_range(1.0, 3.0)
		var life := rng.randf_range(0.25, 0.5)
		var end := at + dir * fly + Vector3.DOWN * 0.6
		if _past_eyes(camera, at, end):
			spark.queue_free()
			continue
		if dir.cross(Vector3.UP).length() > 0.01:
			spark.look_at_from_position(at, at + dir, Vector3.UP)
		var tween := spark.create_tween()
		tween.tween_property(spark, "global_position", end, life).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(spark, "scale", Vector3.ONE * 0.1, life).set_ease(Tween.EASE_IN)
		tween.tween_callback(spark.queue_free)


## True when a piece flying from `from` to `to` would pass within
## `NEAR_EYES` of the camera: up against the eyes a spark or a chunk fills
## the view as a black and white shard (playtest, from the saddle), so it is
## left out there and still seen from anywhere else.
static func _past_eyes(camera: Camera3D, from: Vector3, to: Vector3) -> bool:
	if camera == null:
		return false
	var eye := camera.global_position
	return eye.distance_to(Geometry3D.get_closest_point_to_segment(eye, from, to)) < NEAR_EYES


## Bits of a machine broken off in a crash: `count` chunks in `color`
## thrown out the way the blow came from (`away` is the way it threw the
## machine), tumbling and falling, gone in about a second.
static func debris(parent: Node, at: Vector3, away: Vector3, count: int, color: Color) -> void:
	if _headless(parent) or count <= 0:
		return
	var camera := parent.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(at) > IMPACT_RANGE:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.3)
	mat.roughness = 0.7
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.12, 0.13)
	dark.roughness = 0.6
	var out := Vector3(away.x, 0.0, away.z).normalized() if Vector2(away.x, away.z).length() > 0.01 else Vector3.ZERO
	for i in count:
		var dir := (-out * _rng.randf_range(0.3, 1.0) + Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)) * 0.8
				+ Vector3.UP * _rng.randf_range(0.6, 1.4)).normalized()
		var fly := _rng.randf_range(1.5, 4.0)
		var life := _rng.randf_range(0.6, 1.1)
		var top := at + dir * fly * 0.6 + Vector3.UP * 0.5
		var end := at + dir * fly + Vector3.DOWN * 0.4
		end.y = minf(end.y, at.y - 0.4)
		if _past_eyes(camera, at, top) or _past_eyes(camera, top, end):
			continue
		var chunk := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(_rng.randf_range(0.05, 0.16), _rng.randf_range(0.02, 0.06), _rng.randf_range(0.05, 0.2))
		chunk.mesh = box
		chunk.material_override = mat if _rng.randf() < 0.6 else dark
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(chunk)
		chunk.global_position = at
		var tween := chunk.create_tween()
		tween.tween_property(chunk, "global_position", top, life * 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(chunk, "global_position", end, life * 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.parallel().tween_property(chunk, "rotation", Vector3(_rng.randf_range(-9.0, 9.0), _rng.randf_range(-9.0, 9.0), _rng.randf_range(-9.0, 9.0)), life)
		tween.tween_property(chunk, "scale", Vector3.ONE * 0.05, 0.25)
		tween.tween_callback(chunk.queue_free)


static var _dust_tex: GradientTexture2D

## Effects' own dice (decoration never moves the gameplay's).
static var _rng := RandomNumberGenerator.new()


## A blade landing on a body: a white-hot streak along the cut (`along`,
## the way the edge travels), a spray of sparks thrown on through the body
## (`away`, from the striker), and a flash of light, all gone in a fifth of a
## second. `weight` 0 is a light; a heavy (1, more for a two-hander) is
## longer, brighter and throws more. Too far from the camera, skipped.
static func slash(parent: Node, at: Vector3, along: Vector3, away: Vector3, color: Color, weight := 0.0) -> void:
	if _headless(parent):
		return
	var camera := parent.get_viewport().get_camera_3d()
	if camera and camera.global_position.distance_to(at) > IMPACT_RANGE:
		return
	along = along.normalized() if along.length() > 0.01 else Vector3.RIGHT
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	var size := 1.0 + weight * 0.5
	# The streak: thin and bright, snapping out along the cut, then thinning.
	var length := 0.7 * size
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.035, 0.035, 1.0)
	var mat := shot_material(Color(1.0, 0.95, 0.85), 1.0)
	mesh.material = mat
	var streak := MeshInstance3D.new()
	streak.mesh = mesh
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(streak)
	var up := Vector3.RIGHT if absf(along.y) > 0.99 else Vector3.UP
	streak.look_at_from_position(at - along * length * 0.15, at + along, up)
	streak.scale = Vector3(1.0, 1.0, length * 0.3)
	var tween := streak.create_tween()
	tween.tween_property(streak, "scale", Vector3(1.0, 1.0, length), 0.05).set_ease(Tween.EASE_OUT)
	tween.tween_property(streak, "scale", Vector3(0.15, 0.15, length * 1.15), 0.12)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.12)
	tween.tween_callback(streak.queue_free)
	# The sparks: short hot shards flung on through and out along the cut.
	for i in int(6 + weight * 4):
		var dir := (away * 0.9 + along * _rng.randf_range(-0.2, 0.9) + Vector3(
				_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.1, 0.7), _rng.randf_range(-0.5, 0.5))).normalized()
		var spark_mesh := BoxMesh.new()
		spark_mesh.size = Vector3(0.018, 0.018, 0.12 * size)
		var spark_mat := shot_material(color, 1.0)
		spark_mesh.material = spark_mat
		var spark := MeshInstance3D.new()
		spark.mesh = spark_mesh
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(spark)
		var to := at + dir * _rng.randf_range(0.35, 0.8) * size + Vector3.DOWN * 0.12
		spark.look_at_from_position(at, at + dir, Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP)
		var life := _rng.randf_range(0.14, 0.24)
		var fly := spark.create_tween()
		fly.tween_property(spark, "global_position", to, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		fly.parallel().tween_property(spark_mat, "albedo_color:a", 0.0, life)
		fly.tween_callback(spark.queue_free)
	# A short flash of light on the two of them.
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 3.0 + weight * 2.0
	light.omni_range = 2.0
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = at - away * 0.2
	var fade := light.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.14)
	fade.tween_callback(light.queue_free)


## A ring of light that sweeps out flat to `radius` and fades: a pulse that
## reaches everyone inside it (an artifact's Static Bloom).
static func ring(parent: Node, at: Vector3, radius: float, color: Color, life := 0.9, additive := true) -> void:
	if _headless(parent) or radius <= 0.0:
		return
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.94
	mesh.outer_radius = 1.0
	mesh.rings = 48
	mesh.ring_segments = 6
	var mat := _glow_mat(Color(color.r, color.g, color.b, 0.9))
	# Added light vanishes against bright snow; mixed, it shows on anything.
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.scale = Vector3(0.3, 4.0, 0.3)
	parent.add_child(node)
	node.global_position = at
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3(radius, 4.0, radius), life * 0.6).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, life)
	tween.tween_callback(node.queue_free)


## A ghostly trail through `points`, left for a few seconds: where someone
## was snapped back along (an artifact's Time Rewind), so the shooter knows.
static func rewind_trail(parent: Node, points: PackedVector3Array, color: Color, life := 3.0) -> void:
	if _headless(parent) or points.size() < 2:
		return
	var root := Node3D.new()
	root.name = "RewindTrail"
	parent.add_child(root)
	var mat := _glow_mat(Color(color.r, color.g, color.b, 0.35))
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var lift := Vector3(0, 1.0, 0)
	for i in points.size() - 1:
		var from := points[i] + lift
		var to := points[i + 1] + lift
		var length := from.distance_to(to)
		if length < 0.05:
			continue
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.12, 0.12, length)
		mesh.material = mat
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(node)
		var dir := (to - from).normalized()
		var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
		node.look_at_from_position((from + to) * 0.5, to, up)
	# A ghost of the body where the rewind lands.
	var ghost := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	capsule.material = mat
	ghost.mesh = capsule
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ghost)
	ghost.global_position = points[0] + Vector3(0, 0.9, 0)
	var tween := root.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, life)
	tween.tween_callback(root.queue_free)
