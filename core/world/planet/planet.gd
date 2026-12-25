class_name Planet
extends RefCounted
## Puts a `PlanetType` on a map (DESIGN.md "Planet kit"): its sky and light
## (through `Look.atmosphere`, so war and storm moods work as they do now),
## its ground material, the far horizon ring, the air's drift and the props
## scattered on the ground. All of it is view only: on a headless server
## only the plain sun `Look.atmosphere` always adds exists, and the ground's
## collision is the map's own `Terrain`, built from `PlanetTerrain`.

const SKY_SHADER := preload("res://assets/shaders/planet_sky.gdshader")
const GROUND_SHADER := preload("res://assets/shaders/planet_ground.gdshader")
const GameSettings := preload("res://core/settings/game_settings.gd")

## The ground's layers, in the order of the shader's `textured` and `tile`.
const LAYERS: Array[String] = ["base", "rock", "cap", "patch"]

static var _grounds := {}


## Where a scanned surface's map lives (`PlanetType.surfaces`).
static func surface_path(folder: String, map: String) -> String:
	return "res://assets/textures/%s/%s.jpg" % [folder, map]


## The sky, light and air of `type` on `parent`. `war` is a world's own war
## mood, if it has one (it keeps the planet's sky and only changes the light).
static func atmosphere(parent: Node3D, type: PlanetType, war := {}) -> void:
	Look.atmosphere(parent, type.calm, war, type.storm, type.close)
	# The far land ring (`horizon`) and its peaks are drawn whole: the
	# player's view reaches past it (`PlayerController._view_far`).
	parent.set_meta("horizon_far", horizon_far(type))
	if not Look.enabled:
		return
	var env_node := parent.get_node_or_null("Atmosphere") as WorldEnvironment
	if env_node == null:
		return
	var sky_mat := sky_material(type)
	env_node.environment.sky.sky_material = sky_mat
	env_node.environment.sky.radiance_size = Sky.RADIANCE_SIZE_64
	var mood := parent.get_node_or_null("WarMood")
	if mood != null:
		mood.sky_mat = sky_mat
	var sun := parent.get_node_or_null("Sun") as DirectionalLight3D
	Look.apply_mood(Look.mood_values(type.calm), env_node.environment, sky_mat, sun)
	if not type.smoke.is_empty():
		parent.add_child(GroundSmoke.make(type.smoke, env_node.environment))
		if sun != null:
			sun.light_volumetric_fog_energy = float(type.smoke.get("sun", 1.0))
	if not type.cycle.is_empty():
		parent.add_child(SkyCycle.make(type, env_node.environment, sky_mat, sun, mood))
	# Far ground is part of the planet now, so the sun's shadows reach further
	# out, in fewer, cheaper splits beyond the fight.
	if sun != null:
		sun.directional_shadow_fade_start = 0.85
		Look.GameSettings.fit_sun(sun, 200.0)


## How far a view must reach to see a planet type's far land ring whole.
static func horizon_far(type: PlanetType) -> float:
	return float(type.horizon.get("reach", 2600.0)) * 1.05 + float(type.horizon.get("peaks", 120.0))


static func sky_material(type: PlanetType) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	mat.set_shader_parameter("cloud_noise", Look._noise_texture())
	for key: String in type.sky:
		mat.set_shader_parameter(key, type.sky[key])
	return mat


## One material per planet type, shared by the ground, the horizon and the
## rocks, so they always match and batch together.
static func ground_material(type: PlanetType) -> Material:
	if _grounds.has(type.id):
		return _grounds[type.id]
	var mat: Material
	if not Look.enabled:
		var plain := StandardMaterial3D.new()
		plain.albedo_color = type.ground.get("base_a", Color.GRAY)
		mat = plain
	else:
		var sm := ShaderMaterial.new()
		sm.shader = GROUND_SHADER
		sm.set_shader_parameter("noise_tex", Look._noise_texture())
		var textured := Vector4.ZERO
		for i in LAYERS.size():
			var folder := String(type.surfaces.get(LAYERS[i], ""))
			if folder == "":
				continue
			sm.set_shader_parameter(LAYERS[i] + "_albedo", load(surface_path(folder, "Color")))
			sm.set_shader_parameter(LAYERS[i] + "_normal", load(surface_path(folder, "NormalGL")))
			sm.set_shader_parameter(LAYERS[i] + "_rough_map", load(surface_path(folder, "Roughness")))
			textured[i] = 1.0
		sm.set_shader_parameter("textured", textured)
		sm.set_shader_parameter("fine_ground", 1.0 if GameSettings.surface_detail else 0.0)
		for key: String in type.ground:
			sm.set_shader_parameter(key, type.ground[key])
		mat = sm
	_grounds[type.id] = mat
	return mat


## Every ground made so far, with or without its finest reading of its scans
## (`fine_ground` in the shader), as the player's settings say.
static func fit_detail(on: bool) -> void:
	for mat: Material in _grounds.values():
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("fine_ground", 1.0 if on else 0.0)


## The ground's material for one scanned rock (`PlanetProps.SCANS`): the
## same layers and settings, over the rock's own scan or shared CC0 rock
## maps (`assets/textures/Rock051` or `Rock060`). Cached per type and rock.
static func scan_material(type: PlanetType, rock: String) -> Material:
	var key := type.id + ":" + rock
	if _grounds.has(key):
		return _grounds[key]
	var ground := ground_material(type)
	var mat := ground
	if ground is ShaderMaterial:
		var sm: ShaderMaterial = ground.duplicate()
		sm.set_shader_parameter("scan_on", 1.0)
		var albedo := PlanetProps.ROCKS + rock + "_Color.jpg"
		var normal := PlanetProps.ROCKS + rock + "_NormalGL.jpg"
		if not ResourceLoader.exists(albedo):
			var folder := "Rock060" if rock == "cliff_coast" else "Rock051"
			albedo = surface_path(folder, "Color")
			normal = surface_path(folder, "NormalGL")
		sm.set_shader_parameter("scan_albedo", load(albedo))
		sm.set_shader_parameter("scan_normal", load(normal))
		mat = sm
	_grounds[key] = mat
	return mat


## The land past a map's edge, out to the type's `horizon.reach`: one mesh,
## no collision, no shadow, rings spaced wider with distance so the vertex
## count stays flat (about 21,000) whatever the reach. Its height is the
## planet's own ground, raised into mountains toward the far edge.
## `inner` is where the map's own ground ends (half its width). `smooth`
## (0 to 1) averages each height over that share of the gap between rings,
## for a ground whose sharp, short features (dune slip faces, terraces)
## would otherwise fold into jagged sheets between samples tens of metres
## apart. `peaks_kept(x, z)`, when given, is the share (0 to 1) of the far
## mountains raised at (x, z), so a map can keep ground it builds on out
## there (Ashfront's battle shelves) at its own height. Awaited: given
## `art` (the map's `Dressing`, `Look.dressing`), it is worked out on another
## thread while decoration is spread over frames (`Look.off_thread`), and is
## null if `art` went meanwhile. `made` is its `horizon_arrays` from before.
static func horizon(type: PlanetType, ground: PlanetTerrain, inner: float, smooth := 0.0,
		peaks_kept := Callable(), art: Node = null, made: Array = []) -> MeshInstance3D:
	if made.is_empty():
		var job := horizon_arrays.bind(type.horizon, ground, inner, smooth, peaks_kept)
		var out: Variant = null
		if art == null:
			out = job.call()
		else:
			out = await Look.off_thread(art, job)
		if out == null:
			return null
		made = out
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made)
	mesh.surface_set_material(0, ground_material(type))
	var node := MeshInstance3D.new()
	node.name = "Horizon"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.extra_cull_margin = float(type.horizon.get("peaks", 120.0))
	return node


## `horizon`'s mesh arrays, for a type whose `horizon` is `shape`: half a
## second of work and numbers only, so a map may have them ready before the
## visit (`WorldDef.prepare_map`). `ground` and `peaks_kept` must then ask
## nothing of the map's nodes (`Terrain.height_reader`).
static func horizon_arrays(shape: Dictionary, ground: PlanetTerrain, inner: float, smooth := 0.0,
		peaks_kept := Callable()) -> Array:
	var reach := float(shape.get("reach", 2600.0))
	var peaks := float(shape.get("peaks", 120.0))
	var rings := 64
	var spokes := 320
	var ridge := FastNoiseLite.new()
	ridge.seed = 91
	ridge.frequency = 0.0016
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 5
	# Start inside the map's corners so there is never a gap at a diagonal,
	# a little under the ground so the seam hides.
	var start := inner * 0.92
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in rings + 1:
		var t := float(ri) / rings
		var r := start * pow(reach / start, t)
		# Half the gap to the next ring (about the gap between spokes too).
		var blur := r * (pow(reach / start, 1.0 / rings) - 1.0) * 0.5 * smooth
		for si in spokes:
			var a := TAU * si / spokes
			var x := cos(a) * r
			var z := sin(a) * r
			var h := ground.height_at(x, z)
			if blur > 0.0:
				h = (h * 2.0 + ground.height_at(x + blur, z) + ground.height_at(x - blur, z)
						+ ground.height_at(x, z + blur) + ground.height_at(x, z - blur)) / 6.0
			var far := smoothstep(start * 1.2, reach * 0.55, r)
			var k := (ridge.get_noise_2d(x, z) + 1.0) * 0.5
			if peaks_kept.is_valid():
				far *= float(peaks_kept.call(x, z))
			h += k * k * peaks * far
			# Inside the square map, sink the ring under its ground.
			if maxf(absf(x), absf(z)) < inner:
				h -= 12.0
			st.add_vertex(Vector3(x, h, z))
	for ri in rings:
		for si in spokes:
			var a := ri * spokes + si
			var b := ri * spokes + (si + 1) % spokes
			var c := a + spokes
			var d := b + spokes
			for corner in [a, c, b, b, c, d]:
				st.add_index(corner)
	st.generate_normals()
	return st.commit_to_arrays()


## What drifts in the air round the viewer: "embers", "ash", "snow" (the
## kinds `Look.weather` has) and "rain", "sand", "spores". `thick` scales
## the amount, for a storm. View only.
static func weather(parent: Node3D, kind: String, extent := 40.0, height := 24.0, thick := 1.0) -> GPUParticles3D:
	if not Look.enabled or kind == "":
		return null
	if kind in ["embers", "ash", "snow"]:
		Look.weather(parent, kind, extent, height)
		var made := parent.get_node_or_null("Weather") as GPUParticles3D
		if made != null:
			made.amount = int(made.amount * thick)
		return made
	var particles := GPUParticles3D.new()
	particles.name = "Weather"
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(extent, height * 0.5, extent)
	var quad := QuadMesh.new()
	var draw := StandardMaterial3D.new()
	draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	draw.vertex_color_use_as_albedo = true
	draw.albedo_texture = Look._soft_dot()
	match kind:
		"rain":
			particles.amount = int(9000 * thick)
			particles.lifetime = 1.4
			mat.gravity = Vector3(1.5, -26.0, 0.6)
			mat.initial_velocity_min = 8.0
			mat.initial_velocity_max = 12.0
			mat.direction = Vector3(0.05, -1, 0.02)
			mat.spread = 3.0
			mat.color = Color(0.8, 0.9, 0.9, 0.16)
			quad.size = Vector2(0.008, 0.45)
			draw.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
			draw.albedo_texture = null
		"sand":
			particles.amount = int(4000 * thick)
			particles.lifetime = 2.5
			mat.gravity = Vector3(16.0, -0.6, 5.0)
			mat.initial_velocity_min = 6.0
			mat.initial_velocity_max = 14.0
			mat.direction = Vector3(1, 0.05, 0.3)
			mat.spread = 12.0
			mat.turbulence_enabled = true
			mat.turbulence_noise_scale = 4.0
			mat.turbulence_influence_min = 0.05
			mat.turbulence_influence_max = 0.15
			mat.color = Color(0.85, 0.62, 0.4, 0.45)
			mat.scale_min = 0.6
			mat.scale_max = 1.6
			quad.size = Vector2(0.06, 0.06)
			draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		"spores":
			particles.amount = int(700 * thick)
			particles.lifetime = 14.0
			mat.gravity = Vector3(0.1, 0.12, 0.05)
			mat.initial_velocity_max = 0.3
			mat.turbulence_enabled = true
			mat.turbulence_noise_scale = 5.0
			mat.turbulence_influence_min = 0.05
			mat.turbulence_influence_max = 0.15
			mat.color = Color(0.6, 2.4, 1.6, 0.9)
			mat.scale_min = 0.4
			mat.scale_max = 1.3
			quad.size = Vector2(0.06, 0.06)
			draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			draw.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = draw
	particles.process_material = mat
	particles.draw_pass_1 = quad
	particles.preprocess = particles.lifetime
	particles.position.y = height * 0.5
	particles.visibility_aabb = AABB(Vector3(-extent, -height, -extent), Vector3(extent, height, extent) * 2.0)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
	return particles


## Battle smoke lying low over the ground (`PlanetType.smoke`): one
## volumetric fog box that follows the camera and stands on the ground under
## it, thicker as the war heats up and in a storm (the map's "war_intensity"
## and "weather_here" metas, as `Look.WarMood` reads them). View only, and
## off with `GameSettings.ground_smoke`.
## Where a cycle (`PlanetType.cycle`) stands `seconds` into its turn: the
## phase it leaves, the one it heads for and how far between them
## (eased), as (from, to, t). Rests at each phase for the cycle's "hold"
## share of each leg; out through the phases and back again.
static func cycle_at(cycle: Dictionary, seconds: float) -> Vector3:
	var count: int = (cycle.get("phases", []) as Array).size()
	if count < 2:
		return Vector3.ZERO
	var legs := (count - 1) * 2
	var period := maxf(float(cycle.get("period", 600.0)), 1.0)
	var at := fposmod(seconds, period) / period * legs
	var leg := mini(int(at), legs - 1)
	var hold := clampf(float(cycle.get("hold", 0.0)), 0.0, 0.95)
	var t := clampf((at - leg - hold) / (1.0 - hold), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var from := leg if leg < count - 1 else legs - leg
	var to := from + 1 if leg < count - 1 else from - 1
	return Vector3(from, to, t)


## How dark a cycle is at `seconds` (`Look.night`): its phases' "night",
## blended as the light is.
static func cycle_night(cycle: Dictionary, seconds: float) -> float:
	var phases: Array = cycle.get("phases", [])
	if phases.is_empty():
		return 0.0
	var at := cycle_at(cycle, seconds)
	var a := float((phases[int(at.x)] as Dictionary).get("night", 0.0))
	var b := float((phases[int(at.y)] as Dictionary).get("night", 0.0))
	return lerpf(a, b, at.z)


## The clock a cycle keeps: the wall clock, so every machine shows the same
## sky with nothing sent.
static func cycle_clock() -> float:
	return fmod(Time.get_unix_time_from_system(), 1000000.0)


## Turns a planet's light through its cycle (`PlanetType.cycle`): the sky's
## uniforms, the calm mood (handed to the `WarMood` when there is one, so a
## storm still lays over it) and the sun's angle, written only when the
## blend has moved a visible step (every write redraws the sky's light
## map), and `Look.night` for the lamps. View only: made where `Look` is on.
class SkyCycle:
	extends Node

	## Seconds between looks at the clock: the light turns over minutes.
	const STEP_TIME := 1.0
	## The smallest move in the blend worth writing.
	const BLEND_STEP := 0.004

	var cycle := {}
	## Each phase's sky uniforms and calm mood, whole.
	var skies: Array[Dictionary] = []
	var moods: Array[Dictionary] = []
	var suns: Array[Quaternion] = []
	var env: Environment
	var sky_mat: ShaderMaterial
	var sun: DirectionalLight3D
	var war_mood: Node
	## Set to hold the cycle at a time of its own (shots, tests); NAN
	## follows the wall clock.
	var fixed_time := NAN
	var _wait := 0.0
	var _applied := Vector3(-1.0, -1.0, -1.0)

	static func make(type: PlanetType, p_env: Environment, p_sky: ShaderMaterial, p_sun: DirectionalLight3D,
			p_mood: Node) -> SkyCycle:
		var node := SkyCycle.new()
		node.name = "SkyCycle"
		node.cycle = type.cycle
		node.env = p_env
		node.sky_mat = p_sky
		node.sun = p_sun
		node.war_mood = p_mood
		for phase: Dictionary in type.cycle.get("phases", []):
			var sky := type.sky.duplicate()
			sky.merge(phase.get("sky", {}), true)
			node.skies.append(sky)
			var calm := type.calm.duplicate()
			calm.merge(phase.get("calm", {}), true)
			node.moods.append(Look.mood_values(calm))
			var angles: Vector3 = calm.get("sun_angles", Vector3(-45, 30, 0))
			node.suns.append(Basis.from_euler(angles * (PI / 180.0)).get_rotation_quaternion())
		return node

	func _ready() -> void:
		show_at(_now())

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait > 0.0:
			return
		_wait = STEP_TIME
		show_at(_now())

	func _now() -> float:
		return fixed_time if not is_nan(fixed_time) else Planet.cycle_clock()

	## Shows the light `seconds` into the cycle.
	func show_at(seconds: float) -> void:
		Look.set_night(Planet.cycle_night(cycle, seconds))
		var at := Planet.cycle_at(cycle, seconds)
		if at.x == _applied.x and at.y == _applied.y and absf(at.z - _applied.z) < BLEND_STEP \
				and not (at.z != _applied.z and (at.z == 0.0 or at.z == 1.0)):
			return
		_applied = at
		var a := int(at.x)
		var b := int(at.y)
		for key: String in skies[a]:
			var from: Variant = skies[a][key]
			var to: Variant = skies[b].get(key, from)
			sky_mat.set_shader_parameter(key, lerp(from, to, at.z) if typeof(from) == typeof(to) \
					and typeof(from) in [TYPE_FLOAT, TYPE_COLOR, TYPE_VECTOR3, TYPE_VECTOR2] else to)
		var mood := Look.blend_moods(moods[a], moods[b], at.z)
		if sun != null:
			sun.quaternion = suns[a].slerp(suns[b], at.z)
		if war_mood != null and is_instance_valid(war_mood):
			# The calm is what a storm lays over; a world with no war mood of
			# its own uses its calm for that too.
			if war_mood.war == war_mood.calm:
				war_mood.war = mood
			war_mood.calm = mood
			war_mood.show_intensity(war_mood.shown, get_parent().get_meta("war_centre", Vector3.ZERO))
		elif sun != null:
			Look.apply_mood(mood, env, sky_mat, sun)


class GroundSmoke:
	extends Node3D

	## How far round the camera the smoke reaches.
	var reach := 500.0
	var depth := 18.0
	var density := 0.08
	var war_mult := 0.5
	var storm_mult := 1.0
	var env: Environment
	var volume: FogVolume
	var material: FogMaterial
	## Drifting banks (`PlanetType.smoke`'s "banks"): one ellipsoid per cell
	## of a fixed grid, at a spot hashed from the cell, carried along the
	## wind and wrapped round within it, so the same banks come back to the
	## same air whichever way the camera goes.
	var banks := {}
	var bank_volumes: Array[FogVolume] = []
	var bank_material: FogMaterial
	var bank_cells := 0
	var bank_size := Vector3(24.0, 6.0, 16.0)

	static func make(p: Dictionary, p_env: Environment) -> GroundSmoke:
		var smoke := GroundSmoke.new()
		smoke.name = "GroundSmoke"
		smoke.env = p_env
		smoke.depth = float(p.get("depth", 18.0))
		smoke.density = float(p.get("density", 0.08))
		smoke.war_mult = float(p.get("war", 0.5))
		smoke.storm_mult = float(p.get("storm", 1.0))
		smoke.material = FogMaterial.new()
		smoke.material.albedo = p.get("colour", Color(0.45, 0.44, 0.44))
		smoke.material.height_falloff = 0.15
		smoke.material.emission = p.get("glow", Color.BLACK)
		smoke.material.edge_fade = 0.2
		var noise := FastNoiseLite.new()
		noise.frequency = 0.025
		var tex := NoiseTexture3D.new()
		tex.noise = noise
		tex.width = 64
		tex.height = 32
		tex.depth = 64
		tex.seamless = true
		smoke.material.density_texture = tex
		smoke.volume = FogVolume.new()
		smoke.volume.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		smoke.volume.size = Vector3(smoke.reach * 2.0, smoke.depth, smoke.reach * 2.0)
		smoke.volume.material = smoke.material
		smoke.add_child(smoke.volume)
		smoke.banks = p.get("banks", {})
		if not smoke.banks.is_empty():
			smoke._make_banks(tex)
		smoke.add_to_group("ground_smoke")
		p_env.volumetric_fog_density = 0.0
		p_env.volumetric_fog_albedo = smoke.material.albedo
		p_env.volumetric_fog_anisotropy = float(p.get("scatter", 0.3))
		p_env.volumetric_fog_length = 200.0
		p_env.volumetric_fog_detail_spread = 2.0
		p_env.volumetric_fog_gi_inject = 1.0
		p_env.volumetric_fog_ambient_inject = 0.8
		smoke.show_smoke(GameSettings.ground_smoke)
		return smoke

	func show_smoke(on: bool) -> void:
		visible = on
		set_process(on)
		if env != null:
			env.volumetric_fog_enabled = on

	func _make_banks(tex: Texture3D) -> void:
		bank_material = FogMaterial.new()
		bank_material.albedo = material.albedo
		bank_material.density = float(banks.get("density", 0.3))
		bank_material.edge_fade = 1.2
		bank_material.height_falloff = 0.05
		bank_material.density_texture = tex
		bank_cells = int(banks.get("count", 5))
		bank_size = banks.get("size", bank_size)
		for i in bank_cells * bank_cells:
			var bank := FogVolume.new()
			bank.name = "Bank%d" % i
			bank.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
			bank.size = bank_size
			bank.material = bank_material
			add_child(bank)
			bank_volumes.append(bank)

	## Where the bank of grid cell (`cx`, `cz`) stands at `time`: a spot
	## hashed from the cell, carried down the wind and wrapped in the cell.
	static func bank_spot(cx: int, cz: int, cell: float, wind: Vector2, time: float) -> Vector2:
		var h := absi(hash(Vector2i(cx, cz)))
		var base := Vector2(float(h % 1000) / 1000.0, float((h / 1000) % 1000) / 1000.0)
		var at := base * cell + wind * time
		at = Vector2(fposmod(at.x, cell), fposmod(at.y, cell))
		return Vector2(cx * cell, cz * cell) + at

	func _place_banks(map: Node, at: Vector3) -> void:
		var cell := float(banks.get("cell", 60.0))
		var heading := float(banks.get("wind", 0.6))
		var wind := Vector2(cos(heading), sin(heading)) * float(banks.get("drift", 1.0))
		var time := Time.get_ticks_msec() / 1000.0
		var half := bank_cells / 2
		var ox := floori(at.x / cell) - half
		var oz := floori(at.z / cell) - half
		var lift := bank_size.y * 0.25
		for i in bank_volumes.size():
			var cx := ox + i % bank_cells
			var cz := oz + i / bank_cells
			var spot := bank_spot(cx, cz, cell, wind, time)
			# A bank wrapped round its cell would jump: wrapped against the
			# wind, it thins out through its last stretch and in again.
			var into := Vector2(fposmod(spot.x - cx * cell, cell), fposmod(spot.y - cz * cell, cell)) / cell
			var fade := minf(minf(into.x, 1.0 - into.x), minf(into.y, 1.0 - into.y))
			var ground := at.y - 2.0
			if map.has_method("ground_height"):
				ground = float(map.call("ground_height", spot.x, spot.y))
			if map.has_meta("mist_floor"):
				ground = maxf(ground, float(map.get_meta("mist_floor")))
			var bank := bank_volumes[i]
			bank.global_position = Vector3(spot.x, ground + lift, spot.y)
			bank.visible = fade > 0.02
			bank.size = bank_size * clampf(fade * 6.0, 0.2, 1.0)

	## How thick it is for a war intensity and a share of storm, 0 to 1.
	func density_for(war: float, storm: float) -> float:
		return density * (1.0 + war_mult * clampf(war, 0.0, 1.0) + storm_mult * clampf(storm, 0.0, 1.0))

	func _process(_delta: float) -> void:
		var map := get_parent()
		material.density = density_for(float(map.get_meta("war_intensity", 0.0)), float(map.get_meta("weather_here", 0.0)))
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			return
		var at := camera.global_position
		var ground := at.y - 2.0
		if map.has_method("ground_height"):
			ground = float(map.call("ground_height", at.x, at.z))
		# Stood on the ground under the camera: thickest at the foot, thinning
		# upward through `depth`.
		volume.global_position = Vector3(at.x, ground + depth * 0.5 - 2.0, at.z)
		if not bank_volumes.is_empty():
			_place_banks(map, at)
