extends Node3D
## The space sandbox's map: a lit dock at the origin with a ship on its pad,
## rocks scattered round it (solid), and drones that drift about on loops to
## chase and line up on. View only: the stars, a planet beyond the edge, and
## dust that streams past, so speed shows with nothing near.
## Whoever steps off the dock is put back on it: there is nothing below.

const DECK := Vector3(26.0, 1.0, 26.0)
## Clear of the origin, where bodies pass their first tick.
const PAD := Vector3(0.0, 0.0, -5.0)
const ROCKS := 110
## A ship's top speed, for how the dust shows it (m/s).
const FAST := 190.0
const ROCK_NEAR := 260.0
const ROCK_FAR := 2150.0
const DRONES := 8
## How far below the deck a person has fallen off it.
const FALLEN := -25.0
const PLANET_AT := Vector3(-2600.0, -1300.0, -5200.0)
const PLANET_RADIUS := 1700.0

var drones: Array[AnimatableBody3D] = []
## Each drone's loop: its middle, how far it swings each way, and how fast
## it goes round (rad/s).
var _loops: Array[Dictionary] = []
var _clock := 0.0
var _dust: ShaderMaterial
## The camera's place last frame, and its eased velocity: what the dust shows.
var _seen_from := Vector3.INF
var _seen_pace := Vector3.ZERO


func _ready() -> void:
	set_meta("view_far", 9000.0)
	_light()
	_build_dock()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_build_rocks(rng)
	_build_drones(rng)
	if Look.enabled:
		_build_planet()
		_build_dust(rng)


func _physics_process(delta: float) -> void:
	_clock += delta
	for i in drones.size():
		var at := drone_at(i, _clock)
		var ahead := drone_at(i, _clock + 0.1) - at
		# What a ship behind it keeps pace with (`Vehicle._look_around`).
		drones[i].set_meta("velocity", ahead / 0.1)
		drones[i].global_transform = Transform3D(Basis.looking_at(ahead, Vector3.UP), at)
	for node in get_tree().get_nodes_in_group("actors"):
		var actor := node as Actor
		if actor != null and actor.vehicle == null and actor.global_position.y < FALLEN and get_parent().is_ancestor_of(actor):
			actor.global_position = Vector3(5.0, 0.05, 3.0)
			actor.velocity = Vector3.ZERO


## The dust brightens with speed, and past half of `FAST` draws out into streaks.
func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if _dust == null or camera == null or delta <= 0.0:
		return
	var moved := camera.global_position - _seen_from
	_seen_from = camera.global_position
	# A cut to another view is no speed.
	if not moved.is_finite() or moved.length() > FAST * 3.0 * delta:
		return
	_seen_pace = _seen_pace.lerp(moved / delta, 1.0 - exp(-10.0 * delta))
	var share := _seen_pace.length() / FAST
	_dust.set_shader_parameter("way", _seen_pace.normalized() if share > 0.01 else Vector3.FORWARD)
	_dust.set_shader_parameter("speed", minf(share, 1.0))
	_dust.set_shader_parameter("streak", clampf((share - 0.5) * 1.1, 0.0, 1.0))


## Where drone `i` is `t` seconds in.
func drone_at(i: int, t: float) -> Vector3:
	var loop := _loops[i]
	var a: float = float(loop["phase"]) + t * float(loop["rate"])
	var swing: Vector3 = loop["swing"]
	return (loop["at"] as Vector3) + Vector3(sin(a) * swing.x, sin(a * 2.0) * swing.y, cos(a) * swing.z)


func _light() -> void:
	Look.atmosphere(self, {"sun_angles": Vector3(-28, 130, 0), "sun_color": Color(1.0, 0.95, 0.86), "sun_energy": 2.2,
			"fog_density": 0.0})
	var air := get_node_or_null("Atmosphere") as WorldEnvironment
	if air == null:
		return
	var stars := ShaderMaterial.new()
	stars.shader = load("res://worlds/space_range/stars.gdshader")
	air.environment.sky.sky_material = stars
	air.environment.fog_enabled = false
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color(0.32, 0.38, 0.52)
	air.environment.ambient_light_energy = 0.7


func _build_dock() -> void:
	var metal := Look.surface("metal", {"tint": Color(0.45, 0.46, 0.48), "grime": 0.3, "scale": 0.3})
	var deck := _box(DECK, Vector3(0.0, -DECK.y * 0.5, 0.0), metal)
	deck.add_to_group("dock")
	# Lamps round the edge, so the dock is found again from far off.
	var lit := _glow(Color(0.35, 0.85, 1.0), 3.0)
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var long := Vector3(0.25, 0.25, DECK.z) if side.x != 0.0 else Vector3(DECK.x, 0.25, 0.25)
		var strip := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = long
		strip.mesh = mesh
		strip.material_override = lit
		strip.position = side * (DECK.x * 0.5) + Vector3(0.0, -0.3, 0.0)
		add_child(strip)
	for i in 4:
		_marker("spawn_player", Vector3(4.0 + i * 1.4, 0.05, 3.0))
	_marker("spawn_vehicle", PAD).set_meta("loot_source", "vehicle:ship_prototype")


## Rocks: a few lumpy shapes, each drawn many times over in one go, with a
## ball for collision.
func _build_rocks(rng: RandomNumberGenerator) -> void:
	var places: Array[Array] = [[], [], []]
	for i in ROCKS:
		var way := Vector3(rng.randfn(), rng.randfn() * 0.6, rng.randfn()).normalized()
		var radius := rng.randf_range(7.0, 22.0) if i % 6 != 0 else rng.randf_range(35.0, 65.0)
		var at := way * rng.randf_range(ROCK_NEAR, ROCK_FAR)
		var turned := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0.0))
		places[i % places.size()].append(Transform3D(turned.scaled(Vector3.ONE * radius), at))
		var body := StaticBody3D.new()
		body.collision_layer = Actor.LAYER_WORLD
		body.collision_mask = 0
		body.position = at
		var ball := SphereShape3D.new()
		ball.radius = radius * 0.95
		var col := CollisionShape3D.new()
		col.shape = ball
		body.add_child(col)
		body.add_to_group("space_rock")
		add_child(body)
	if not Look.enabled:
		return
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.34, 0.31, 0.29)
	stone.roughness = 0.95
	for i in places.size():
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _rock_mesh(i)
		many.instance_count = places[i].size()
		for n in places[i].size():
			many.set_instance_transform(n, places[i][n])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = stone
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## A ball a metre in radius, pushed in and out into a rock.
func _rock_mesh(shape: int) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 28
	ball.rings = 16
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = 40 + shape
	noise.frequency = 0.9
	for i in points.size():
		points[i] *= 1.0 + noise.get_noise_3dv(points[i]) * 0.55
	arrays[Mesh.ARRAY_VERTEX] = points
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	return tool.commit()


func _build_drones(rng: RandomNumberGenerator) -> void:
	var shell := Look.surface("metal", {"tint": Color(0.7, 0.32, 0.18), "grime": 0.2, "scale": 0.4})
	var lit := _glow(Color(1.0, 0.45, 0.15), 4.0)
	for i in DRONES:
		var around := TAU * i / DRONES
		var swing := Vector3(rng.randf_range(90.0, 220.0), rng.randf_range(15.0, 60.0), rng.randf_range(90.0, 220.0))
		_loops.append({"at": Vector3(sin(around), 0.0, -cos(around)) * rng.randf_range(350.0, 900.0)
				+ Vector3.UP * rng.randf_range(-120.0, 160.0),
				"swing": swing, "phase": rng.randf() * TAU,
				# 35 to 85 m/s along the wide part of the loop.
				"rate": rng.randf_range(35.0, 85.0) / maxf(swing.x, swing.z)})
		var drone := AnimatableBody3D.new()
		drone.name = "Drone%d" % i
		drone.collision_layer = Actor.LAYER_WORLD
		drone.collision_mask = 0
		drone.sync_to_physics = false
		drone.add_to_group("ship_target")
		drone.set_meta("practice", true)
		var ball := SphereShape3D.new()
		ball.radius = 3.0
		var col := CollisionShape3D.new()
		col.shape = ball
		drone.add_child(col)
		var hull := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2.4, 1.4, 5.0)
		box.material = shell
		hull.mesh = box
		drone.add_child(hull)
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 2.7
		torus.outer_radius = 3.1
		ring.mesh = torus
		ring.material_override = lit
		ring.rotation.x = PI / 2.0
		drone.add_child(ring)
		drones.append(drone)
		# Placed before it enters: a tick at the origin would knock the ship
		# off its pad.
		drone.position = drone_at(i, 0.0)
		drone.set_meta("velocity", (drone_at(i, 0.1) - drone.position) / 0.1)
		add_child(drone)


func _build_planet() -> void:
	var ball := SphereMesh.new()
	ball.radius = PLANET_RADIUS
	ball.height = PLANET_RADIUS * 2.0
	ball.radial_segments = 96
	ball.rings = 48
	var mat := ShaderMaterial.new()
	mat.shader = load("res://worlds/space_range/planet.gdshader")
	var planet_node := MeshInstance3D.new()
	planet_node.name = "Planet"
	planet_node.mesh = ball
	planet_node.material_override = mat
	planet_node.position = PLANET_AT
	planet_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(planet_node)


## Specks that wrap round the camera (`dust.gdshader`): one draw.
func _build_dust(rng: RandomNumberGenerator) -> void:
	var speck := QuadMesh.new()
	speck.size = Vector2.ONE * 0.16
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = speck
	many.instance_count = 500
	for i in many.instance_count:
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf()) * 240.0))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://worlds/space_range/dust.gdshader")
	var dust := MultiMeshInstance3D.new()
	dust.name = "Dust"
	dust.multimesh = many
	dust.material_override = mat
	_dust = mat
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	add_child(dust)


func _glow(color: Color, strength: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = strength
	return mat


func _marker(group: String, at: Vector3) -> Marker3D:
	var marker := Marker3D.new()
	marker.add_to_group(group)
	marker.position = at
	add_child(marker)
	return marker


func _box(size: Vector3, at: Vector3, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Actor.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	body.add_child(node)
	add_child(body)
	return body
