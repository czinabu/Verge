extends Node3D
## The planet fighting back over Ashfront (Caleb's "planet doom"): pieces of
## the shattered moon (the sky's `body1_cracks`) fall burning out of the
## smoke and come down past the rim with a flash, a boom that arrives late
## from that far off, and a jolt through the ground; and lightning runs in
## the ash clouds, now a sheet of light inside them, now a bolt down to the
## horizon, with its thunder after. More falls as the war heats up (the map's
## "war_intensity").
##
## View only and never in a server: the map adds it only where `Look` is on.
## Nothing here collides or touches the simulation; every fall and bolt comes
## down past the rim, where nobody can stand, and each screen picks its own
## (as the flares and the scenery army's fallen are its own).

const GameSettings := preload("res://core/settings/game_settings.gd")

## Seconds between falls, quiet and in all-out war.
var fall_every := Vector2(22.0, 9.0)
## Seconds between strokes of lightning.
var bolt_every := Vector2(5.0, 14.0)
## How far from the map's middle a fall or a bolt comes down (m).
var reach := Vector2(480.0, 950.0)
## How high a fall starts (m over the floor) and how long it takes (s).
var fall_height := 900.0
var fall_time := Vector2(3.2, 4.6)
## How high the ash clouds hang (m over the floor), where lightning lives.
var cloud_height := 240.0
## The view's jolt from a fall at the nearest it comes (degrees).
var jolt_deg := 0.5
## How fast sound crosses the field (m/s), so a boom comes after its flash.
var sound_speed := 340.0
## The floor's height past the rim; the map sets it.
var floor_y := 30.0
## The map's `Soundscape`, for booms and thunder.
var soundscape: Node

const FALLS := 2
const PUFFS := 14
const BOLT_SEGMENTS := 9

var _rng := RandomNumberGenerator.new()
var _fall_wait := 6.0
var _bolt_wait := 3.0
## One record a fall in flight: from, to, time, length, and its nodes.
var _falls: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _puffs: Array[Dictionary] = []
var _bolt: Array[MeshInstance3D] = []
var _bolt_left := 0.0
## Booms on their way: [seconds left, where, how hard the jolt].
var _booms: Array = []


func _ready() -> void:
	name = "Doom"
	_rng.randomize()
	for i in FALLS:
		var head := _quad("flash", 1.0)
		var core := _quad("flash", 1.0)
		var trail := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 1.0, 1.0)
		box.material = Look.trim("tracer")
		trail.mesh = box
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trail.visibility_range_end = 4000.0
		trail.visible = false
		add_child(trail)
		_falls.append({"head": head, "core": core, "trail": trail, "t": -1.0})
	for i in 4:
		_flashes.append({"node": _quad("flash", 1.0), "t": -1.0, "life": 1.0, "size": 1.0})
	for i in PUFFS * FALLS:
		_puffs.append({"node": _quad("flak_smoke", 1.0), "t": -1.0, "size": 1.0})
	for i in BOLT_SEGMENTS:
		var seg := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.0, 1.0, 1.0)
		box.material = Look.trim("lance")
		seg.mesh = box
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg.visibility_range_end = 4000.0
		seg.visible = false
		add_child(seg)
		_bolt.append(seg)


func _quad(trim: String, size: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = Look.trim(trim)
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 4000.0
	node.visible = false
	add_child(node)
	return node


## How hot the war is (0 to 1), from the map.
func _heat() -> float:
	var map := get_parent()
	return clampf(float(map.get_meta("war_intensity", 0.0)), 0.0, 1.0) if map != null else 0.0


func _process(delta: float) -> void:
	_fall_wait -= delta
	if _fall_wait <= 0.0:
		var every := lerpf(fall_every.x, fall_every.y, _heat())
		# Thinned with the rest of the far war ("Far battle scenery").
		_fall_wait = every / maxf(GameSettings.war_share(), 0.1) * _rng.randf_range(0.6, 1.4)
		_start_fall()
	_bolt_wait -= delta
	if _bolt_wait <= 0.0:
		_bolt_wait = _rng.randf_range(bolt_every.x, bolt_every.y)
		_strike()
	_step_falls(delta)
	_step_flashes(delta)
	_step_puffs(delta)
	_step_bolt(delta)
	_step_booms(delta)


## Where falls and bolts are sent for a while (a shot that wants one in
## view sets it): a heading over the ground, or zero for anywhere.
var toward := Vector3.ZERO


## A spot past the rim, `reach` from the middle, on the floor.
func _far_spot() -> Vector3:
	var angle := _rng.randf() * TAU
	if toward != Vector3.ZERO:
		angle = atan2(toward.z, toward.x) + _rng.randf_range(-0.15, 0.15)
	var r := _rng.randf_range(reach.x, reach.y)
	return Vector3(cos(angle) * r, floor_y, sin(angle) * r)


func _start_fall() -> void:
	for fall: Dictionary in _falls:
		if float(fall["t"]) >= 0.0:
			continue
		var to := _far_spot()
		# It comes in slanting, from further out and high over the smoke.
		var out := Vector3(to.x, 0.0, to.z).normalized().rotated(Vector3.UP, _rng.randf_range(-0.8, 0.8))
		fall["from"] = to + out * fall_height * _rng.randf_range(0.5, 0.9) + Vector3.UP * fall_height
		fall["to"] = to
		fall["t"] = 0.0
		fall["life"] = _rng.randf_range(fall_time.x, fall_time.y)
		fall["size"] = _rng.randf_range(0.7, 1.4)
		fall["puffed"] = 0
		for key: String in ["head", "core", "trail"]:
			(fall[key] as Node3D).visible = true
		return


func _step_falls(delta: float) -> void:
	for fall: Dictionary in _falls:
		if float(fall["t"]) < 0.0:
			continue
		fall["t"] = float(fall["t"]) + delta
		var k := clampf(float(fall["t"]) / float(fall["life"]), 0.0, 1.0)
		var from: Vector3 = fall["from"]
		var to: Vector3 = fall["to"]
		# Speeding up as it comes down.
		var at := from.lerp(to, k * k * 0.6 + k * 0.4)
		var size: float = fall["size"]
		var head: MeshInstance3D = fall["head"]
		head.global_position = at
		head.scale = Vector3.ONE * 70.0 * size
		var core: MeshInstance3D = fall["core"]
		core.global_position = at
		core.scale = Vector3.ONE * 22.0 * size
		# The burning streak behind it, from where it lit up.
		var tail := from.lerp(at, 0.55)
		var trail: MeshInstance3D = fall["trail"]
		var length := tail.distance_to(at)
		if length > 1.0:
			trail.global_transform = Transform3D(Basis.looking_at((at - tail).normalized(), Vector3.UP)
					.scaled(Vector3(6.0 * size, 6.0 * size, length)), (tail + at) * 0.5)
		# Smoke hangs where it passed.
		var puffs := int(k * PUFFS)
		while int(fall["puffed"]) < puffs:
			fall["puffed"] = int(fall["puffed"]) + 1
			_puff(from.lerp(to, (float(fall["puffed"]) / PUFFS) * 0.9), size)
		if k >= 1.0:
			fall["t"] = -1.0
			for key: String in ["head", "core", "trail"]:
				(fall[key] as Node3D).visible = false
			_flash(to + Vector3.UP * 40.0, 420.0 * size, 2.2)
			_boom(to, 1.0)


func _puff(at: Vector3, size: float) -> void:
	for puff: Dictionary in _puffs:
		if float(puff["t"]) >= 0.0:
			continue
		puff["t"] = 0.0
		puff["size"] = _rng.randf_range(40.0, 70.0) * size
		var node: MeshInstance3D = puff["node"]
		node.global_position = at
		node.visible = true
		return


func _step_puffs(delta: float) -> void:
	for puff: Dictionary in _puffs:
		if float(puff["t"]) < 0.0:
			continue
		puff["t"] = float(puff["t"]) + delta
		var k := float(puff["t"]) / 24.0
		var node: MeshInstance3D = puff["node"]
		if k >= 1.0:
			puff["t"] = -1.0
			node.visible = false
			continue
		node.scale = Vector3.ONE * float(puff["size"]) * (1.0 + k * 1.5)
		node.transparency = smoothstep(0.3, 1.0, k)
		node.global_position += Vector3(1.0, 0.25, 0.4) * delta * 3.0


func _flash(at: Vector3, size: float, life: float) -> void:
	for flash: Dictionary in _flashes:
		if float(flash["t"]) >= 0.0:
			continue
		flash["t"] = 0.0
		flash["life"] = life
		flash["size"] = size
		var node: MeshInstance3D = flash["node"]
		node.global_position = at
		node.visible = true
		return


func _step_flashes(delta: float) -> void:
	for flash: Dictionary in _flashes:
		if float(flash["t"]) < 0.0:
			continue
		flash["t"] = float(flash["t"]) + delta
		var k := float(flash["t"]) / float(flash["life"])
		var node: MeshInstance3D = flash["node"]
		if k >= 1.0:
			flash["t"] = -1.0
			node.visible = false
			continue
		node.scale = Vector3.ONE * float(flash["size"]) * (0.6 + 0.4 * sqrt(k))
		node.transparency = k * k


## Lightning: a sheet of light inside the cloud, and sometimes a bolt from
## it down to the far floor, flickering a few times.
func _strike() -> void:
	var foot := _far_spot()
	var top := foot + Vector3(_rng.randf_range(-60.0, 60.0), cloud_height, _rng.randf_range(-60.0, 60.0))
	_flash(top, _rng.randf_range(260.0, 420.0), 0.45)
	if _rng.randf() < 0.45:
		_bolt_left = 0.35
		var from := top
		for i in BOLT_SEGMENTS:
			var k := float(i + 1) / BOLT_SEGMENTS
			var to := top.lerp(foot, k) + Vector3(_rng.randf_range(-25.0, 25.0), 0.0, _rng.randf_range(-25.0, 25.0)) * (1.0 - k * 0.6)
			if i == BOLT_SEGMENTS - 1:
				to = foot
			var seg := _bolt[i]
			var length := from.distance_to(to)
			seg.global_transform = Transform3D(Basis.looking_at((to - from).normalized(), Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
					.scaled(Vector3(2.2, 2.2, length)), (from + to) * 0.5)
			seg.visible = true
			from = to
	_boom(foot, 0.0)


func _step_bolt(delta: float) -> void:
	if _bolt_left <= 0.0:
		return
	_bolt_left -= delta
	# Flickering, then gone.
	var on := _bolt_left > 0.0 and fmod(_bolt_left, 0.12) > 0.04
	for seg in _bolt:
		seg.visible = on


## A boom (and a jolt of `jolt`, 0 to 1 at the nearest) at `at`, heard once
## its sound has crossed the distance.
func _boom(at: Vector3, jolt: float) -> void:
	var ear := _ear()
	_booms.append([ear.distance_to(at) / sound_speed, at, jolt])


func _step_booms(delta: float) -> void:
	var i := _booms.size() - 1
	while i >= 0:
		var boom: Array = _booms[i]
		boom[0] = float(boom[0]) - delta
		if float(boom[0]) <= 0.0:
			_booms.remove_at(i)
			if soundscape != null and is_instance_valid(soundscape):
				soundscape.call("boom", boom[1])
			if float(boom[2]) > 0.0:
				var near := clampf(1.0 - _ear().distance_to(boom[1]) / (reach.y * 1.4), 0.15, 1.0)
				for controller: Node in get_tree().get_nodes_in_group("player_controllers"):
					if controller.has_method("kick_view"):
						controller.call("kick_view", Vector2(_rng.randf_range(-0.5, 0.5), -1.0)
								* deg_to_rad(jolt_deg) * float(boom[2]) * near)
		i -= 1


func _ear() -> Vector3:
	var camera := get_viewport().get_camera_3d() if get_viewport() != null else null
	return camera.global_position if camera != null else Vector3.ZERO
