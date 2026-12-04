class_name TitleBackdrop
extends Node3D
## What plays behind the start screen: the lane between worlds. The camera
## drifts down an endless dark corridor of gate frames, the same square arches
## that stand on the hub's gate terrace, with thin light streaks running past.
## Now and then a frame carries the name of a world you can deploy to
## (`Worlds.raid_worlds()`), so this never names one itself.
##
## On Start, `jump()` throws it into transit: the speed climbs, the streaks
## stretch, the view widens, and the lane flares to white.
##
## The camera stands still and the lane moves past it, wrapping round, so it
## runs forever with a fixed amount of geometry. Nothing here takes input,
## and it does nothing that a headless run cares about.
##
## The game runs the same lane between places (`Main._fade_travel`): `aim`
## turns it toward one world, and the lane becomes that world's. Its gates,
## rails and streaks take the world's gate colour, the dark and the haze its
## sky, its weather drifts through (embers, ash, snow, rain, sand or spores,
## from its planet), its name is the only one on the signs, and its wind,
## rain and war swell as you go (`_beds`). At the far end is a light in the
## world's own light with a window onto the world in it (`_end`), drawing
## nearer as the trip runs; the jump on arrival throws you into it. `cruise`
## takes the lane back from a jump for the next trip, and `hush` stops its
## sound. Nothing here names a world: it all comes from the `WorldDef` and
## its `PlanetType`.
##
## On a trip (`enclosed`, set before it enters the tree) the lane is a closed
## tunnel (`_tunnel`, `lane_tunnel.gdshader`): walls in the destination's
## sky with its light running along them toward you, so the view is held in
## and led to the light at the end, where a lit rim frames the window onto
## the world. The start screen keeps its open lane.

## Cruise speed down the lane (m/s) and the top speed of a jump.
var cruise_speed := 22.0
var jump_speed := 520.0
## Seconds a jump takes to reach full speed and flare.
var jump_time := 1.15
## Gate frames: how many are in the lane, how far apart, and their size.
var gate_count := 14
var gate_spacing := 34.0
var gate_size := Vector2(15, 9)
## One gate in this many is amber; the rest are cyan.
var amber_every := 5
## One gate in this many carries a world's name.
var name_every := 4
## Light streaks along the walls of the lane.
var streak_count := 160
var streak_length := 6.0
## Dust motes drifting through the lane, and how fast they pass compared with the gates.
var mote_count := 90
var mote_speed := 0.55
## The cut of a gate's corners (m): the gates are octagons, like the logo.
var gate_chamfer := 2.6
## Faint octagonal ribs between the gates, this many to a gap: they fill the lane in
## and make it feel like one continuous portal.
var ribs_per_gap := 6
## The glitch in them: how far a rib slips sideways (m), and the share of its bars that drop out.
var rib_slip := 0.35
var rib_dropout := 0.18
var fov := 52.0
var jump_fov := 100.0
## The slow sway of the view as it drifts, so it never feels on rails.
var sway_roll := 2.2
var sway_period := 11.0
## How far the camera drifts off the lane's middle (m) and how fast the glow
## breathes: a slow pulse so the screen is never still.
var drift := Vector2(0.9, 0.5)
var pulse_period := 7.0

const UiTheme := preload("res://core/visual/ui_theme.gd")
const CYAN := Color(0.3, 0.85, 1.0)
const AMBER := Color(1.0, 0.62, 0.22)
const VOID := Color(0.01, 0.014, 0.035)

var camera: Camera3D
var speed := 0.0
## 0 while cruising, rising to 1 through a jump.
var jump_amount := 0.0
var _gates: Array[Node3D] = []
var _streaks: MultiMeshInstance3D
var _streak_spots: PackedVector3Array = []
var _motes: MultiMeshInstance3D
var _ribs: MultiMeshInstance3D
var _rib_z: PackedFloat32Array = []
var _rib_bars: Array[Transform3D] = []
var _rib_slips: PackedVector2Array = []
var _mote_spots: PackedVector3Array = []
var _env: Environment
var _time := 0.0
var _jumping := false
var _names: Array[String] = []
var _next_name := 0
## The accent gates' lit material, the streaks' and the motes', which `aim`
## recolours.
var _accent_mats: Array[StandardMaterial3D] = []
var _streak_mat: StandardMaterial3D
var _mote_mat: StandardMaterial3D
## The colour the accent gates glow in now (amber on the start screen).
var accent := AMBER
var _jump_tween: Tween
## The light at the end of the lane on a trip: how far down the lane it
## starts (m), how near it draws, and how many seconds it takes to close most
## of the way.
var end_far := 380.0
var end_near := 70.0
var end_approach := 2.5
## Weather drifting through the lane on a trip (pieces).
var weather_count := 220
## The world's sound on a trip: how quiet it starts (dB) and how much it
## swells (dB) as the lane jumps.
var bed_start_db := -40.0
var bed_jump_db := 6.0

const GateLook := preload("res://core/visual/gate_look.gd")
const LIGHT_SHADER := preload("res://assets/shaders/lane_light.gdshader")
const TUNNEL_SHADER := preload("res://assets/shaders/lane_tunnel.gdshader")
## A closed tunnel round the lane (a trip's), set before it enters the tree.
var enclosed := false
## How far out from the gates the tunnel's walls stand (metres).
var tunnel_margin := Vector2(1.1, 0.9)
var _tunnel: MeshInstance3D
var _tunnel_mat: ShaderMaterial
var _scroll := 0.0
## How each kind of weather (`GateLook.WEATHER`) drifts through the lane: a
## piece's size, its drift (m/s, before the lane's own flow), how bright it
## is and how much it wanders.
const WEATHER_KINDS := {
	1: [Vector3(0.09, 0.09, 0.09), Vector3(0.0, 2.6, 0.0), 3.0, 0.7],
	2: [Vector3(0.16, 0.03, 0.16), Vector3(0.5, -1.0, 0.0), 0.8, 0.9],
	3: [Vector3(0.1, 0.1, 0.1), Vector3(1.2, -2.4, 0.0), 1.4, 0.6],
	4: [Vector3(0.025, 1.1, 0.025), Vector3(0.0, -18.0, 0.0), 1.0, 0.0],
	5: [Vector3(0.7, 0.035, 0.035), Vector3(15.0, -0.5, 0.0), 1.1, 0.25],
	6: [Vector3(0.17, 0.17, 0.17), Vector3(0.0, 0.4, 0.0), 2.2, 1.3],
}
## The plain gates' lit material and the rails' (with their start-screen
## colours), which `aim` recolours too.
var _lit_mats: Array[StandardMaterial3D] = []
var _rail_mats: Array[StandardMaterial3D] = []
var _rail_base: Array[Color] = []
var _end: Node3D
var _end_from := 0.0
var _aim_time := 0.0
var _weather: MultiMeshInstance3D
var _weather_spots: PackedVector3Array = []
var _weather_drift := Vector3.ZERO
var _weather_wander := 0.0
var _beds: Array[AudioStreamPlayer] = []
var _bed_db: Array[float] = []
## The kind of weather in the lane now (0 none) and the light at its end.
var weather_kind := 0
var end_light := Color(1, 1, 1)


func _ready() -> void:
	speed = cruise_speed
	for world in Worlds.raid_worlds():
		_names.append(world.display_name.to_upper())
	_build_environment()
	camera = Camera3D.new()
	camera.fov = fov
	camera.far = 900.0
	add_child(camera)
	camera.make_current()
	for i in gate_count:
		var gate := _build_gate(i)
		gate.position.z = -gate_spacing * (i + 1)
		add_child(gate)
		_gates.append(gate)
	_build_streaks()
	_build_ribs()
	_build_motes()
	# A trip's tunnel walls give the lane its depth; the open lane's guide
	# lines would only read as spokes over them.
	if enclosed:
		_build_tunnel()
	else:
		_build_rails()


func _process(delta: float) -> void:
	_time += delta
	_aim_time += delta
	advance(delta * speed)
	_drift_motes(delta)
	_drift_weather(delta)
	_draw_near(delta)
	_swell_beds()
	var sway := sin(_time * TAU / sway_period)
	camera.rotation = Vector3(deg_to_rad(0.6) * sin(_time * TAU / (sway_period * 1.7)), 0.0,
			deg_to_rad(sway_roll) * sway * (1.0 - jump_amount))
	camera.position = Vector3(sin(_time * TAU / 17.0) * drift.x, cos(_time * TAU / 13.0) * drift.y, 0.0) * (1.0 - jump_amount)
	camera.fov = lerpf(fov, jump_fov, ease(jump_amount, 2.4))
	if _env:
		_env.glow_intensity = lerpf(0.7 + 0.15 * sin(_time * TAU / pulse_period), 1.3, jump_amount)


## Moves the lane `distance` metres past the camera. Gates and streaks that
## pass behind it go round to the far end.
func advance(distance: float) -> void:
	var lane := gate_spacing * gate_count
	_scroll = fmod(_scroll + distance, 8.5 * 60.0 * 26.0)
	if _tunnel_mat != null:
		_tunnel_mat.set_shader_parameter("scroll", _scroll)
		_tunnel_mat.set_shader_parameter("rush", jump_amount)
	for i in _gates.size():
		var gate := _gates[i]
		gate.position.z += distance
		while gate.position.z > gate_spacing * 0.5:
			gate.position.z -= lane
			_relabel(gate)
	_advance_ribs(distance)
	if _streaks == null:
		return
	var stretch := 1.0 + jump_amount * 14.0
	var multimesh := _streaks.multimesh
	for i in _streak_spots.size():
		var spot := _streak_spots[i]
		spot.z += distance
		while spot.z > 10.0:
			spot.z -= lane
		_streak_spots[i] = spot
		multimesh.set_instance_transform(i,
				Transform3D(Basis.from_scale(Vector3(1, 1, stretch)), spot))


## Turns the lane toward `world` (null: toward every world, as on the start
## screen): its accent gates, streaks and far glow take `color`, and only
## its name hangs on the signs.
func aim(world: WorldDef, color: Color) -> void:
	accent = color
	for mat in _accent_mats:
		mat.albedo_color = color * 1.9
		mat.albedo_color.a = 1.0
	if _streak_mat != null:
		_streak_mat.albedo_color = Color(0.6, 0.85, 1.0).lerp(color, 0.55) * 1.9
		_streak_mat.albedo_color.a = 1.0
	if _mote_mat != null:
		_mote_mat.albedo_color = color * 1.3
		_mote_mat.albedo_color.a = 1.0
	var type: PlanetType = world.planet_type() if world != null else null
	var params: Dictionary = GateLook.window_params(type) if type != null else {}
	for mat in _lit_mats:
		mat.albedo_color = (CYAN if world == null else color.lerp(Color.WHITE, 0.15)) * 1.9
		mat.albedo_color.a = 1.0
	for i in _rail_mats.size():
		var base := _rail_base[i]
		_rail_mats[i].albedo_color = base if world == null else Color(color.r, color.g, color.b) * (base.b / CYAN.b)
	end_light = GateLook.world_light(type)
	if _tunnel_mat != null:
		var sky := VOID * 2.4
		if not params.is_empty():
			var top: Color = params["zenith"]
			sky = Color(top.r, top.g, top.b) * 0.22
		_tunnel_mat.set_shader_parameter("tint", Color(color.r, color.g, color.b) if world != null else end_light.lerp(CYAN, 0.35))
		_tunnel_mat.set_shader_parameter("base", sky)
	if _env != null:
		if params.is_empty():
			_env.background_color = VOID
			_env.fog_light_color = Color(0.015, 0.06, 0.1).lerp(color * 0.14, 0.6 if world != null else 0.0)
		else:
			# The world's sky, darkened, for the dark between the gates, and
			# its horizon's light for the haze down the lane.
			var zenith: Color = params["zenith"]
			var horizon: Color = params["horizon"]
			_env.background_color = Color(zenith.r, zenith.g, zenith.b) * 0.16
			_env.fog_light_color = (Color(horizon.r, horizon.g, horizon.b) * 0.3).lerp(color * 0.2, 0.3)
	_aim_time = 0.0
	_build_end(type, world != null)
	_build_weather(params)
	_start_beds(world, params)
	_names.clear()
	if world != null:
		_names.append(world.display_name.to_upper())
	else:
		for each in Worlds.raid_worlds():
			_names.append(each.display_name.to_upper())
	_next_name = 0
	for gate in _gates:
		var sign := gate.get_node_or_null("Sign") as Label3D
		if sign != null:
			if gate.has_meta("accent"):
				sign.modulate = Color(color.r * 0.9, color.g * 0.9, color.b * 0.9, 0.55)
			var index: int = gate.get_meta("index", 0) - gate_count
			sign.text = next_name() if index % name_every == 1 else ""


## The light at the end of the lane: a glow in the world's light, with a
## window onto the world (its planet's glimpse, as its gate shows it) in it.
## With no world in view only the light, on a trip that leads somewhere.
func _build_end(type: PlanetType, trip: bool) -> void:
	if _end != null:
		# Out of the tree at once, so the new one takes its name.
		remove_child(_end)
		_end.queue_free()
		_end = null
	if not trip and type == null:
		return
	_end = Node3D.new()
	_end.name = "EndLight"
	add_child(_end)
	if type != null:
		var window := Look.gate_window(type, gate_size * 0.86, end_light, 3.0)
		window.set_instance_shader_parameter("lit", 0.4)
		_end.add_child(window)
	if enclosed:
		# A lit rim round the way out, in the world's light.
		var rim := Node3D.new()
		rim.name = "Rim"
		_frame(rim, gate_size.x * 0.92, gate_size.y * 0.92, gate_chamfer * 0.9, 0.22, _glow(end_light, 1.4))
		rim.position.z = 0.2
		_end.add_child(rim)
	var glow := MeshInstance3D.new()
	glow.name = "Light"
	var quad := QuadMesh.new()
	quad.size = Vector2(110.0, 110.0) if enclosed else Vector2(70.0, 70.0)
	glow.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = LIGHT_SHADER
	mat.set_shader_parameter("light", end_light)
	mat.set_shader_parameter("energy", 1.6)
	glow.material_override = mat
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position.z = -0.5
	_end.add_child(glow)
	_end.position.z = -end_far


## The light draws nearer as the trip runs, and the jump throws you into it.
func _draw_near(_delta: float) -> void:
	if _tunnel_mat != null:
		_tunnel_mat.set_shader_parameter("end_at", -_end.position.z if _end != null else 100000.0)
		_tunnel_mat.set_shader_parameter("end_light", end_light)
	if _end == null:
		return
	if _jumping:
		_end.position.z = lerpf(_end_from, -1.2, minf(jump_amount * 1.6, 1.0))
	else:
		_end.position.z = -lerpf(end_far, end_near, 1.0 - exp(-_aim_time / maxf(end_approach, 0.01)))


## The world's weather through the lane, from its planet (`GateLook.WEATHER`
## by its air, else its storm), in place of the start screen's dust.
func _build_weather(params: Dictionary) -> void:
	if _weather != null:
		remove_child(_weather)
		_weather.queue_free()
		_weather = null
	_weather_spots.clear()
	weather_kind = 0
	if not params.is_empty():
		weather_kind = int(params.get("air", 0))
		var color: Color = params.get("air_color", Color.WHITE)
		if weather_kind == 0:
			weather_kind = int(params.get("storm", 0))
			color = params.get("storm_color", Color.WHITE)
		if WEATHER_KINDS.has(weather_kind):
			var kind: Array = WEATHER_KINDS[weather_kind]
			var mesh := BoxMesh.new()
			mesh.size = kind[0]
			mesh.material = _glow(Color(color.r, color.g, color.b) * float(kind[2]), 0.0)
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = mesh
			multimesh.instance_count = weather_count
			var rng := RandomNumberGenerator.new()
			rng.seed = 5113 + weather_kind
			for i in weather_count:
				_weather_spots.append(Vector3(rng.randf_range(-1.0, 1.0) * gate_size.x * 0.45,
						rng.randf_range(-1.0, 1.0) * gate_size.y * 0.45, rng.randf_range(-150.0, 6.0)))
			_weather_drift = kind[1]
			_weather_wander = kind[3]
			_weather = MultiMeshInstance3D.new()
			_weather.name = "Weather"
			_weather.multimesh = multimesh
			add_child(_weather)
			_drift_weather(0.0)
	if _motes != null:
		_motes.visible = weather_kind == 0 or not WEATHER_KINDS.has(weather_kind)


func _drift_weather(delta: float) -> void:
	if _weather == null:
		return
	var half := Vector2(gate_size.x * 0.45, gate_size.y * 0.45)
	var stretch := Basis.from_scale(Vector3(1, 1, 1.0 + jump_amount * 10.0))
	var multimesh := _weather.multimesh
	for i in _weather_spots.size():
		var spot := _weather_spots[i] + (_weather_drift + Vector3(0, 0, speed * 0.45)) * delta
		spot.x = wrapf(spot.x, -half.x, half.x)
		spot.y = wrapf(spot.y, -half.y, half.y)
		spot.z = wrapf(spot.z, -150.0, 6.0)
		_weather_spots[i] = spot
		var wander := Vector3(sin(_time * 1.3 + i), cos(_time * 1.1 + i * 1.7), 0.0) * _weather_wander * 0.3
		multimesh.set_instance_transform(i, Transform3D(stretch, spot + wander))


## The world's sound on the way: the rush of the lane, and the world's wind,
## rain or snow wind (from its planet's weather) and its war (a world where
## anyone may fight), all swelling as the trip runs. Silent headless.
func _start_beds(world: WorldDef, params: Dictionary) -> void:
	hush()
	if world == null and params.is_empty() and _end == null:
		return
	var wanted: Array = [["air_rush", -18.0]]
	if world != null:
		var weather := [int(params.get("air", 0)), int(params.get("storm", 0))]
		if 3 in weather:
			wanted.append(["wind_cold", -12.0])
		elif 4 in weather:
			wanted.append(["rain", -13.0])
			wanted.append(["wind", -22.0])
		else:
			wanted.append(["wind", -15.0 if 5 in weather else -22.0])
		if world.weapons_free and not world.safe_zone and not world.players_allied:
			wanted.append(["war_rumble", -14.0])
	for each: Array in wanted:
		var stream := Sfx.get_stream(str(each[0]))
		if stream == null and str(each[0]) == "wind_cold":
			stream = Sfx.get_stream("wind")
		if stream == null:
			continue
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.volume_db = bed_start_db
		add_child(player)
		player.play()
		_beds.append(player)
		_bed_db.append(float(each[1]))


## Stops the lane's sound (the trip is over).
func hush() -> void:
	for player in _beds:
		if is_instance_valid(player):
			player.queue_free()
	_beds.clear()
	_bed_db.clear()


func _swell_beds() -> void:
	var swell := 1.0 - exp(-_aim_time / maxf(end_approach, 0.01))
	for i in _beds.size():
		_beds[i].volume_db = lerpf(bed_start_db, _bed_db[i], swell) + jump_amount * bed_jump_db


## How many sounds the lane plays now.
func bed_count() -> int:
	return _beds.size()


## Back to cruising after a jump, for the next trip.
func cruise() -> void:
	if _jump_tween != null:
		_jump_tween.kill()
		_jump_tween = null
	_jumping = false
	speed = cruise_speed
	jump_amount = 0.0


## Throws the lane into transit. Returns once it has flared to white.
func jump() -> void:
	if _jumping:
		return
	_jumping = true
	if _end != null:
		_end_from = _end.position.z
	var tween := create_tween().set_parallel()
	_jump_tween = tween
	tween.tween_property(self, "speed", jump_speed, jump_time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "jump_amount", 1.0, jump_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished


## A world name to hang on a gate, taking turns through the raid worlds.
func next_name() -> String:
	if _names.is_empty():
		return ""
	var name := _names[_next_name % _names.size()]
	_next_name += 1
	return name


func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = VOID
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_intensity = 0.9
	_env.glow_bloom = 0.05
	_env.glow_hdr_threshold = 1.1
	_env.fog_enabled = true
	# The far end glows faintly, so the lane leads somewhere.
	_env.fog_light_color = Color(0.015, 0.06, 0.1)
	_env.fog_density = 1.0
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = gate_spacing * 3.0
	_env.fog_depth_end = gate_spacing * gate_count
	var holder := WorldEnvironment.new()
	holder.environment = _env
	add_child(holder)


## One gate frame: four thin lit bars round the lane with a dark collar, and a
## sign above it that some gates use.
func _build_gate(index: int) -> Node3D:
	var gate := Node3D.new()
	var accented := index % amber_every == amber_every - 1
	var color := accent if accented else CYAN
	var w := gate_size.x
	var h := gate_size.y
	var bar := 0.12
	var lit := _glow(color, 0.9)
	if accented:
		_accent_mats.append(lit)
		gate.set_meta("accent", true)
	else:
		_lit_mats.append(lit)
	var dark := _glow(Color(0.04, 0.05, 0.08), 0.0)
	var c := gate_chamfer
	_frame(gate, w, h, c, bar, lit)
	for side: float in [-1.0, 1.0]:
		# A dark collar behind each straight side.
		_bar(gate, Vector3(0.9, h - 2.0 * c + 1.0, 0.6), Vector3(side * (w * 0.5 + 0.55), 0, 0), dark)
		_bar(gate, Vector3(w - 2.0 * c + 1.0, 0.7, 0.6), Vector3(0, side * (h * 0.5 + 0.45), 0), dark)
	var sign := Label3D.new()
	sign.set_meta("holo", false)  # its own look, not floating world text (HoloText)
	sign.name = "Sign"
	var face := FontVariation.new()
	face.base_font = load(UiTheme.DISPLAY_FONT_PATH) as Font
	face.variation_opentype = {2003265652: 600}
	sign.font = face
	sign.font_size = 96
	# Small and dim: a name glimpsed as the lane passes, not a label to read.
	sign.pixel_size = 0.007
	sign.outline_size = 0
	sign.modulate = Color(color.r * 0.9, color.g * 0.9, color.b * 0.9, 0.55)
	sign.shaded = false
	sign.position = Vector3(-w * 0.5 + 0.4, h * 0.5 - 1.0, 0)
	sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	gate.add_child(sign)
	gate.set_meta("index", index)
	_relabel(gate)
	return gate


func _relabel(gate: Node3D) -> void:
	var sign := gate.get_node_or_null("Sign") as Label3D
	if sign == null:
		return
	var index: int = gate.get_meta("index", 0)
	gate.set_meta("index", index + gate_count)
	sign.text = next_name() if index % name_every == 1 else ""


## Dim guide lines down the corners of the lane, out to where the fog takes
## them: they give the lane its depth while nothing passes.
func _build_rails() -> void:
	var length := gate_spacing * gate_count
	var rail := _glow(CYAN * 0.12, 0.0)
	_rail_mats.append(rail)
	_rail_base.append(rail.albedo_color)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			_bar(self, Vector3(0.05, 0.05, length), Vector3(x * (gate_size.x * 0.5 - 0.6), y * (gate_size.y * 0.5 - 0.6),
					-length * 0.5), rail)
	# Panel lines down the middle of the walls, floor and ceiling, dimmer still.
	var panel := _glow(CYAN * 0.07, 0.0)
	_rail_mats.append(panel)
	_rail_base.append(panel.albedo_color)
	for x: float in [-1.0, 1.0]:
		_bar(self, Vector3(0.04, 0.04, length), Vector3(x * (gate_size.x * 0.5 - 0.6), 0, -length * 0.5), panel)
	for y: float in [-1.0, 1.0]:
		_bar(self, Vector3(0.04, 0.04, length), Vector3(0, y * (gate_size.y * 0.5 - 0.6), -length * 0.5), panel)
		for x: float in [-0.5, 0.5]:
			_bar(self, Vector3(0.04, 0.04, length), Vector3(x * (gate_size.x * 0.5 - 0.6), y * (gate_size.y * 0.5 - 0.6), -length * 0.5), panel)


## Thin streaks of light along the walls, floor and ceiling of the lane.
func _build_streaks() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.04, streak_length)
	_streak_mat = _glow(Color(0.6, 0.85, 1.0), 0.9)
	mesh.material = _streak_mat
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = streak_count
	var rng := RandomNumberGenerator.new()
	rng.seed = 4021
	var lane := gate_spacing * gate_count
	for i in streak_count:
		# Round the inside of the frames, kept off the middle of the view.
		var angle := rng.randf() * TAU
		var reach := Vector2(cos(angle) * gate_size.x * 0.46, sin(angle) * gate_size.y * 0.46)
		reach *= rng.randf_range(0.75, 1.0)
		_streak_spots.append(Vector3(reach.x, reach.y, -rng.randf() * lane))
	_streaks = MultiMeshInstance3D.new()
	_streaks.multimesh = multimesh
	add_child(_streaks)
	advance(0.0)



## Thin, see-through octagon frames spaced between the gates, all in one multimesh.
func _build_ribs() -> void:
	var w := gate_size.x
	var h := gate_size.y
	var c := gate_chamfer
	var bar := 0.05
	# The eight bars of one rib as unit-box transforms: four sides and four corner cuts.
	var bars: Array[Transform3D] = []
	bars.append(Transform3D(Basis.from_scale(Vector3(bar, h - 2.0 * c, bar)), Vector3(-w * 0.5, 0, 0)))
	bars.append(Transform3D(Basis.from_scale(Vector3(bar, h - 2.0 * c, bar)), Vector3(w * 0.5, 0, 0)))
	bars.append(Transform3D(Basis.from_scale(Vector3(w - 2.0 * c, bar, bar)), Vector3(0, -h * 0.5, 0)))
	bars.append(Transform3D(Basis.from_scale(Vector3(w - 2.0 * c, bar, bar)), Vector3(0, h * 0.5, 0)))
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var basis := Basis(Vector3.BACK, deg_to_rad(45.0) * -sx * sy) * Basis.from_scale(Vector3(c * 1.4142, bar, bar))
			bars.append(Transform3D(basis, Vector3(sx * (w * 0.5 - c * 0.5), sy * (h * 0.5 - c * 0.5), 0)))
	_rib_bars = bars
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = gate_count * ribs_per_gap * bars.size()
	# An echo of each gate trailing away from it: the ribs nearest a gate are the
	# strongest and they fade toward the next one. Each slips a little sideways and
	# loses a few bars, so the echo glitches.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5519
	for g in gate_count:
		for r in ribs_per_gap:
			var along := float(r + 1) / float(ribs_per_gap + 1)
			_rib_z.append(-gate_spacing * (g + 1.0 + along))
			_rib_slips.append(Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.4, 0.4)) * rib_slip)
			var strength := 0.34 * pow(1.0 - along, 1.6) + 0.04
			for j in bars.size():
				var alpha := 0.0 if rng.randf() < rib_dropout else strength * rng.randf_range(0.6, 1.0)
				multimesh.set_instance_color((g * ribs_per_gap + r) * bars.size() + j, Color(CYAN.r, CYAN.g, CYAN.b, alpha))
	_ribs = MultiMeshInstance3D.new()
	_ribs.multimesh = multimesh
	_ribs.custom_aabb = AABB(Vector3(-w, -h, -gate_spacing * gate_count - 10.0), Vector3(2.0 * w, 2.0 * h, gate_spacing * gate_count + 20.0))
	add_child(_ribs)
	_advance_ribs(0.0)


func _advance_ribs(distance: float) -> void:
	if _ribs == null:
		return
	var lane := gate_spacing * gate_count
	var multimesh := _ribs.multimesh
	for i in _rib_z.size():
		var z := _rib_z[i] + distance
		while z > gate_spacing * 0.5:
			z -= lane
		_rib_z[i] = z
		for j in _rib_bars.size():
			var t := _rib_bars[j]
			t.origin += Vector3(_rib_slips[i].x, _rib_slips[i].y, z)
			multimesh.set_instance_transform(i * _rib_bars.size() + j, t)


## Dust motes through the whole cross-section of the lane, amber and cyan, dim.
func _build_motes() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.07, 0.07, 0.07)
	_mote_mat = _glow(Color(1.0, 0.75, 0.4) * 0.8, 0.6)
	mesh.material = _mote_mat
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = mote_count
	var rng := RandomNumberGenerator.new()
	rng.seed = 7311
	var lane := gate_spacing * gate_count
	for i in mote_count:
		_mote_spots.append(Vector3(rng.randf_range(-1.0, 1.0) * gate_size.x * 0.42,
				rng.randf_range(-1.0, 1.0) * gate_size.y * 0.42, -rng.randf() * lane))
	_motes = MultiMeshInstance3D.new()
	_motes.multimesh = multimesh
	add_child(_motes)
	_drift_motes(0.0)


## The motes fall behind the camera slower than the gates do and wander a little.
func _drift_motes(delta: float) -> void:
	if _motes == null:
		return
	var lane := gate_spacing * gate_count
	var multimesh := _motes.multimesh
	for i in _mote_spots.size():
		var spot := _mote_spots[i]
		spot.z += delta * speed * mote_speed
		while spot.z > 10.0:
			spot.z -= lane
		_mote_spots[i] = spot
		var wander := Vector3(sin(_time * 0.4 + i) * 0.4, cos(_time * 0.33 + i * 1.7) * 0.3, 0.0)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, spot + wander))


## A gate's lit outline, `w` by `h` with its corners cut `c` at 45 degrees,
## in bars `bar` thick.
func _frame(parent: Node3D, w: float, h: float, c: float, bar: float, lit: Material) -> void:
	for side: float in [-1.0, 1.0]:
		_bar(parent, Vector3(bar, h - 2.0 * c, bar), Vector3(side * w * 0.5, 0, 0), lit)
		_bar(parent, Vector3(w - 2.0 * c, bar, bar), Vector3(0, side * h * 0.5, 0), lit)
		for end: float in [-1.0, 1.0]:
			var corner := Vector3(end * (w * 0.5 - c * 0.5), side * (h * 0.5 - c * 0.5), 0)
			var cut := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(c * 1.4142, bar, bar)
			cut.mesh = box
			cut.material_override = lit
			cut.position = corner
			cut.rotation.z = deg_to_rad(45.0) * end * side * -1.0
			parent.add_child(cut)


## The tunnel round a trip's lane: the gates' own outline, a little wider,
## run the length of the lane as one mesh facing in. `UV.x` goes round it,
## `UV.y` is metres down it.
func _build_tunnel() -> void:
	var hw := gate_size.x * 0.5 + tunnel_margin.x
	var hh := gate_size.y * 0.5 + tunnel_margin.y
	var c := gate_chamfer + (tunnel_margin.x + tunnel_margin.y) * 0.3
	var ring: Array[Vector2] = [Vector2(-hw + c, hh), Vector2(hw - c, hh), Vector2(hw, hh - c), Vector2(hw, -hh + c),
			Vector2(hw - c, -hh), Vector2(-hw + c, -hh), Vector2(-hw, -hh + c), Vector2(-hw, hh - c)]
	var round_len := 0.0
	var at: Array[float] = [0.0]
	for i in ring.size():
		round_len += ring[i].distance_to(ring[(i + 1) % ring.size()])
		at.append(round_len)
	var length := gate_spacing * gate_count
	var near := 12.0
	var steps := gate_count
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in steps:
		var z0 := near - (length + near) * float(k) / steps
		var z1 := near - (length + near) * float(k + 1) / steps
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var u0 := at[i] / round_len
			var u1 := at[i + 1] / round_len
			var quad := [[a, u0, z0], [b, u1, z0], [b, u1, z1], [a, u0, z0], [b, u1, z1], [a, u0, z1]]
			for corner: Array in quad:
				var p: Vector2 = corner[0]
				st.set_uv(Vector2(corner[1], -float(corner[2])))
				st.add_vertex(Vector3(p.x, p.y, corner[2]))
	_tunnel_mat = ShaderMaterial.new()
	_tunnel_mat.shader = TUNNEL_SHADER
	_tunnel_mat.set_shader_parameter("tint", accent)
	_tunnel_mat.set_shader_parameter("base", VOID * 2.4)
	_tunnel = MeshInstance3D.new()
	_tunnel.name = "Tunnel"
	_tunnel.mesh = st.commit()
	_tunnel.material_override = _tunnel_mat
	_tunnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tunnel.extra_cull_margin = 16.0
	add_child(_tunnel)


func _bar(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	parent.add_child(part)


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color * (1.0 + energy) if energy > 0.0 else color
	material.albedo_color.a = 1.0
	return material
