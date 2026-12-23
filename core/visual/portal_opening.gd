extends Node3D
## A watch portal's look (`Look.portal_opening`): a clean cut in the air, an
## upright oval with one thin bright edge and the place it leads to right
## behind it (Caleb's pick, "Open Window"). One sheet
## (`portal_opening.gdshader`), one light with no shadow that lays the
## place's colour on the ground, and a few flakes or embers of its weather
## that drift out and die. `Portal` owns the timing and calls `show_open`;
## nothing here changes the game.
##
## The place is a picture of it, never a second camera: `view_path` is loaded
## off the main thread, and until it is there the opening shows only light.

## The oval, in metres, standing on the ground, and the sheet round it.
const SIZE := Vector2(1.8, 2.5)
const MARGIN := 0.24
const MIDDLE := SIZE.y * 0.5

## What drifts through each kind of weather: how fast (m/s), how much of it
## in the opening, and whether it glows.
const DRIFTS := {
	"embers": [Vector2(0.25, 0.7), 1.0, 2.4],
	"ash": [Vector2(0.5, -0.3), 0.6, 0.7],
	"snow": [Vector2(0.2, -0.8), 0.9, 1.0],
	"rain": [Vector2(0.1, -5.0), 0.5, 0.7],
	"sand": [Vector2(2.4, -0.1), 0.6, 0.8],
	"spores": [Vector2(0.1, 0.2), 0.8, 1.4],
}

## The light on the ground (a deep colour's and a near white's, which would
## burn out on snow) and how far it falls.
var light_deep := 2.8
var light_pale := 0.9
var light_range := 5.0

var _energy := 0.0
var _mat: ShaderMaterial
var _light: OmniLight3D
var _flakes: GPUParticles3D
var _view_path := ""
var _view_shown := 0.0


## `usable` false: another squad's portal, its place dimmed.
func setup(view_path: String, reach: float, tint: Color, weather: String, speck: Color, usable: bool) -> void:
	name = "Opening"
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://assets/shaders/portal_opening.gdshader")
	_mat.set_shader_parameter("tint", tint)
	_mat.set_shader_parameter("middle", MIDDLE)
	_mat.set_shader_parameter("reach", reach)
	_mat.set_shader_parameter("gain", 1.0 if usable else 0.3)
	_mat.set_shader_parameter("view_shown", 0.0)
	var quad := QuadMesh.new()
	quad.size = SIZE + Vector2.ONE * MARGIN * 2.0
	var sheet := MeshInstance3D.new()
	sheet.name = "Sheet"
	sheet.mesh = quad
	sheet.material_override = _mat
	sheet.position.y = MIDDLE
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheet)
	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.light_energy = 0.0
	_light.light_specular = 0.25
	_energy = lerpf(light_deep, light_pale, clampf(inverse_lerp(0.55, 0.95, tint.get_luminance()), 0.0, 1.0))
	_light.omni_range = light_range
	_light.position = Vector3(0.0, 0.7, 0.35)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 40.0
	_light.distance_fade_length = 10.0
	add_child(_light)
	if DRIFTS.has(weather):
		var drift: Array = DRIFTS[weather]
		var glow: Color = speck * float(drift[2])
		_mat.set_shader_parameter("drift", drift[0])
		_mat.set_shader_parameter("specks", drift[1])
		_mat.set_shader_parameter("speck", glow)
		if usable:
			_build_flakes(drift[0], glow)
	if view_path != "" and ResourceLoader.exists(view_path):
		_view_path = view_path
		ResourceLoader.load_threaded_request(view_path)


## A few specks of the place's weather, out through the opening and gone
## within a metre.
func _build_flakes(drift: Vector2, color: Color) -> void:
	var how := ParticleProcessMaterial.new()
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	how.emission_box_extents = Vector3(SIZE.x * 0.32, SIZE.y * 0.32, 0.02)
	how.direction = Vector3(0, 0, 1)
	how.spread = 25.0
	how.initial_velocity_min = 0.35
	how.initial_velocity_max = 0.8
	how.gravity = Vector3(0.0, clampf(drift.y, -1.0, 1.0) * 0.5, 0.0)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.4))
	shrink.add_point(Vector2(0.3, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	var shrinks := CurveTexture.new()
	shrinks.curve = shrink
	how.scale_curve = shrinks
	how.scale_min = 0.5
	how.scale_max = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = color
	var fleck := QuadMesh.new()
	fleck.size = Vector2.ONE * 0.022
	fleck.material = mat
	_flakes = GPUParticles3D.new()
	_flakes.name = "Flakes"
	_flakes.amount = 14
	_flakes.lifetime = 1.4
	_flakes.process_material = how
	_flakes.draw_pass_1 = fleck
	_flakes.position.y = MIDDLE
	_flakes.visibility_aabb = AABB(Vector3(-1.5, -1.5, -0.5), Vector3(3.0, 3.5, 2.5))
	_flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flakes.emitting = false
	add_child(_flakes)


## Shows it `open` (0 to 1): a slit that runs up from the ground, then parts.
func show_open(open: float, age: float) -> void:
	var tall := ease(clampf(open / 0.45, 0.0, 1.0), 0.45)
	var wide := smoothstep(0.3, 1.0, open)
	visible = open > 0.001
	_mat.set_shader_parameter("half_size", Vector2(maxf(SIZE.x * 0.5 * wide, 0.012), maxf(SIZE.y * 0.5 * tall, 0.02)))
	_light.light_energy = _energy * (0.25 * tall + 0.75 * wide) * (0.96 + 0.04 * sin(age * 3.0))
	if _flakes != null:
		_flakes.emitting = open >= 1.0
	var world := get_world_3d() if is_inside_tree() else null
	if world != null and world.environment != null:
		# A war's sky changes these while it stands.
		var env := world.environment
		_mat.set_shader_parameter("grade", Vector3(env.tonemap_exposure,
				env.adjustment_contrast if env.adjustment_enabled else 1.0,
				env.adjustment_saturation if env.adjustment_enabled else 1.0))


func _process(delta: float) -> void:
	if _view_path != "":
		var state := ResourceLoader.load_threaded_get_status(_view_path)
		if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if state == ResourceLoader.THREAD_LOAD_LOADED:
			_mat.set_shader_parameter("view", ResourceLoader.load_threaded_get(_view_path))
			_view_path = ""
			return
		_view_path = ""
		set_process(false)
		return
	_view_shown = minf(_view_shown + delta / 0.25, 1.0)
	_mat.set_shader_parameter("view_shown", _view_shown)
	if _view_shown >= 1.0:
		set_process(false)
