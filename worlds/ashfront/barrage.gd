extends Node3D
## The big guns past the rim (Caleb's pick, "Big lit explosions"): heavy
## shells landing out where nobody can go, each a white flash that lights
## the haze round it from inside, a fireball, and a dark column of smoke
## rising and hanging long after, with its boom coming late from that far
## off. More of them the hotter the war (the map's "war_intensity"), thinned
## by `GameSettings.war_share` like the rest of the far war and hidden by a
## storm's ash (`Look.weather_cover`).
##
## View only and never in a server: the map adds it only where `Look` is on.
## Nothing here collides or touches the simulation. A shell lands on a battle
## shelf (where the scenery army fights, and drops any extra it lands on) or
## in the far land past the rim, never on the field, and each screen picks
## its own, leaning toward what its camera faces so they are seen.

const GameSettings := preload("res://core/settings/game_settings.gd")

## Shells a second, quiet and in all-out war.
var rate := Vector2(0.05, 0.45)
## How far out a shell lands off the shelves (m, along the nearer of the
## map's axes, so past its square everywhere).
var reach := Vector2(345.0, 560.0)
## The share of shells that land on a battle shelf.
var on_shelves := 0.7
## A blast's size against a shell on the field, and how long its column
## hangs (s).
var size := 4.0
var smoke_life := 34.0
## The flash's light: its strength, how far it reaches, and how much it
## lights the haze (the volumetric fog) round it.
var light_energy := 22.0
var light_range := 170.0
var light_fog := 9.0
## The glow seen from afar (m across at its widest), how high over the
## blast it hangs, and how long it lasts; and the wide dim glow it throws
## into the haze round it (m across), which dies twice as slowly.
var flash_size := 110.0
var flash_lift := 30.0
var flash_time := 0.9
var halo_size := 320.0
var halo_strength := 0.55

## The battle shelves and their flats (the map's `SHELVES`, `shelf_flats`),
## the far land's height, the map's `Soundscape` and the scenery army.
var shelves: Array = []
var flats: Array[Vector2] = []
var ground_at: Callable
var soundscape: Node
var battle: Node

## The most blasts lit at once, and columns hanging at once (the oldest
## goes first).
const LIGHTS := 3
const CLOUDS := 10
## Candidates looked at for each shell: the one most in front of the camera
## is taken.
const PICKS := 3

var _rng := RandomNumberGenerator.new()
var _wait := 2.0
var _smoke_shader: Shader
## One a lit blast: {light, flash, t}.
var _lit: Array[Dictionary] = []
## One a column: {node, mat, age}.
var _clouds: Array[Dictionary] = []


func _ready() -> void:
	name = "Barrage"
	_rng.randomize()
	_smoke_shader = load("res://assets/shaders/shell_smoke.gdshader") as Shader
	for i in LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.32)
		light.omni_range = light_range
		light.omni_attenuation = 1.2
		light.light_volumetric_fog_energy = light_fog
		light.shadow_enabled = false
		light.visible = false
		add_child(light)
		var flash := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.material = Look.trim("flash")
		flash.mesh = quad
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flash.visibility_range_end = 4000.0
		flash.visible = false
		add_child(flash)
		var halo := MeshInstance3D.new()
		var wide := QuadMesh.new()
		wide.size = Vector2.ONE
		wide.material = _halo_material()
		halo.mesh = wide
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.visibility_range_end = 4000.0
		halo.visible = false
		add_child(halo)
		_lit.append({"light": light, "flash": flash, "halo": halo, "t": -1.0})


## The haze lit round a blast: a wide soft glow, added to what is behind.
static func _halo_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = Look._soft_dot()
	mat.albedo_color = Color(1.0, 0.42, 0.16)
	mat.disable_fog = true
	return mat


## How hot the war is (0 to 1), from the map.
func _heat() -> float:
	var map := get_parent()
	return clampf(float(map.get_meta("war_intensity", 0.0)), 0.0, 1.0) if map != null else 0.0


## Shells a second now.
func shells_per_second() -> float:
	return lerpf(rate.x, rate.y, _heat()) * GameSettings.war_share() * (1.0 - Look.weather_cover)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		var per := shells_per_second()
		_wait = _rng.randf_range(0.4, 1.6) / maxf(per, 0.01)
		if per > 0.0:
			land(_pick_spot())
	_step(delta)


## Where the next shell lands: of a few spots, the one most in front of the
## camera (anywhere, with no camera).
func _pick_spot() -> Vector3:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var best := Vector3.ZERO
	var best_score := -INF
	for i in PICKS:
		var at := _spot()
		var score := 0.0
		if camera != null:
			score = -camera.global_basis.z.dot((at - camera.global_position).normalized())
		if score > best_score:
			best = at
			best_score = score
	return best


## A spot out where nobody can go: on a battle shelf's flat, or in the far
## land past the rim.
func _spot() -> Vector3:
	var flat := Vector2.ZERO
	if not shelves.is_empty() and not flats.is_empty() and _rng.randf() < on_shelves:
		var shelf: Dictionary = shelves[_rng.randi() % shelves.size()]
		var out: Vector2 = shelf["out"]
		var lateral: Vector2 = shelf["lateral"]
		var band: Vector2 = flats[_rng.randi() % flats.size()]
		flat = out * _rng.randf_range(band.x, band.y) + Vector2(-out.y, out.x) * _rng.randf_range(lateral.x, lateral.y)
	else:
		# Out past the map's square on every side, its corners too.
		var way := Vector2.from_angle(_rng.randf() * TAU)
		flat = way / maxf(absf(way.x), absf(way.y)) * _rng.randf_range(reach.x, reach.y)
	var y := float(ground_at.call(flat.x, flat.y)) if ground_at.is_valid() else 0.0
	return Vector3(flat.x, y, flat.y)


## A shell lands at `at`: flash, light, fireball, column and a late boom.
func land(at: Vector3) -> void:
	var slot: Dictionary = _lit[0]
	for entry: Dictionary in _lit:
		if float(entry["t"]) < 0.0:
			slot = entry
			break
		if float(entry["t"]) > float(slot["t"]):
			slot = entry
	slot["t"] = 0.0
	var light: OmniLight3D = slot["light"]
	light.global_position = at + Vector3(0.0, 8.0 * size, 0.0)
	light.visible = true
	var flash: MeshInstance3D = slot["flash"]
	flash.global_position = at + Vector3(0.0, flash_lift, 0.0)
	flash.visible = true
	var halo: MeshInstance3D = slot["halo"]
	halo.global_position = at + Vector3(0.0, flash_lift * 1.5, 0.0)
	halo.scale = Vector3.ONE * halo_size
	halo.visible = true
	while _clouds.size() >= CLOUDS:
		var old: Dictionary = _clouds.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Node).queue_free()
	if _smoke_shader != null:
		var node := ShellView.blast_cloud(self, at, _rng, _smoke_shader, size, smoke_life)
		_clouds.append({"node": node, "mat": node.get_meta("mat"), "age": 0.0})
	if soundscape != null:
		soundscape.call("boom", at)
	if battle != null and battle.has_method("shell_landed"):
		battle.call("shell_landed", at)


## Fades the flashes and lights and plays the columns on.
func _step(delta: float) -> void:
	for entry: Dictionary in _lit:
		var t := float(entry["t"])
		if t < 0.0:
			continue
		t += delta
		entry["t"] = t
		var light: OmniLight3D = entry["light"]
		var flash: MeshInstance3D = entry["flash"]
		var halo: MeshInstance3D = entry["halo"]
		var k := clampf(t / flash_time, 0.0, 1.0)
		var slow := clampf(t / (flash_time * 2.0), 0.0, 1.0)
		if slow >= 1.0:
			entry["t"] = -1.0
			light.visible = false
			flash.visible = false
			halo.visible = false
			continue
		halo.transparency = 1.0 - halo_strength * exp(-slow * 3.0) * (1.0 - slow)
		# A hard white-hot start, then the fire's glow dying away.
		var glow := exp(-k * 4.0)
		light.light_energy = light_energy * glow
		flash.scale = Vector3.ONE * flash_size * (0.45 + 0.55 * sqrt(k))
		flash.transparency = 1.0 - glow
	for i in range(_clouds.size() - 1, -1, -1):
		var cloud: Dictionary = _clouds[i]
		cloud["age"] = float(cloud["age"]) + delta
		var node: Node = cloud["node"]
		if float(cloud["age"]) >= smoke_life or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_clouds.remove_at(i)
			continue
		(cloud["mat"] as ShaderMaterial).set_shader_parameter("age", cloud["age"])


## Columns hanging now (for tests and benches).
func clouds() -> int:
	return _clouds.size()


## Blasts lit now.
func lit() -> int:
	var count := 0
	for entry: Dictionary in _lit:
		if float(entry["t"]) >= 0.0:
			count += 1
	return count
