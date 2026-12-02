extends Node3D
## Ashfront's scenery army (DESIGN.md "The battle around you", Caleb's call):
## squads of both armies fighting each other out in the mid distance, so the
## field looks like a war and not a few patrols. View only and never in a
## server: the map adds one only where `Look` is on. Nothing here is a bot,
## nothing collides and nothing goes through `Combat.deal`; the real fight
## near a player is still the real bots'.
##
## The extras are the armies' own riflemen, copied: once per run of the
## game a dressed soldier of each army is posed off in a world of its own
## (a run cycle, aiming, kneeling, fallen) and each pose is baked into one
## plain mesh, simplified to a far copy (`PoseBaker`, shared with the real
## bots far off, `FarBodies`). Each frame every extra
## is drawn as one instance of its pose's mesh (a MultiMesh per pose).
##
## Each fight is two squads facing across a line out on the battle shelves
## past the rim (Caleb's call: fake soldiers only where no one can go, so
## nothing ever vanishes in front of a player; on the field every soldier is
## a real bot). A shelf is set by the map (`shelves`, `flats`); the fight
## runs along it, placed toward the war's centre. `keep_off` still dissolves
## an extra a flier gets near, as a last guard. The hotter the war, the more
## fights.
## They run up in hops, kneel or stand to fire (tracers and muzzle flashes,
## heard as far gunfire once the sound arrives), fall, lie a while and
## fade, and fresh ones come up from behind. A round the player's own gun
## sends through one, or a shell landing by one, drops it, on that screen
## only and for nothing.

const GameSettings := preload("res://core/settings/game_settings.gd")

## How many fights, quiet and in all-out war, and soldiers a side in each,
## both thinned by the "Far battle scenery" setting (`GameSettings.war_share`).
var fights := Vector2i(2, 5)
var squad := Vector2i(10, 16)
## Nothing of the scenery army is drawn nearer a player or the camera than
## `keep_off`; it dissolves in over `fade_band` past it. A fight is placed
## at least `place_off` from everyone and ends once anyone comes within
## `end_near` of its line.
var keep_off := 48.0
var fade_band := 12.0
var place_off := 85.0
var end_near := 62.0
## How long a fight goes on before it moves toward where the war is now.
var fight_life := Vector2(70.0, 140.0)
## How far apart the two squads start, and how near the line they get.
var start_gap := Vector2(30.0, 44.0)
var front_gap := Vector2(5.0, 13.0)
## A soldier's run speed (m/s), the metres of one run cycle, and a hop.
var run_speed := 5.2
var stride := 2.6
var hop := Vector2(5.0, 11.0)
## Seconds a soldier holds a spot firing before the next hop.
var hold := Vector2(2.5, 7.0)
## Chance a second a soldier holding a spot falls, quiet and in all-out war.
var fall_rate := Vector2(0.025, 0.06)
## How long a fallen soldier lies, and how long it takes to fade.
var lie_time := 8.0
var fade_time := 1.5
## A shell drops every extra within this of where it lands.
var shell_reach := 11.0
## A round passing this close to an extra drops it.
var shot_reach := 0.7
## Tracers: speed (m/s), length, and their colours by army.
var tracer_speed := 260.0
var tracer_length := 12.0
const TRACER_COLOURS := {"legion": Color(1.0, 0.42, 0.08), "tide": Color(0.15, 0.7, 1.0)}

## The armies, west and east, and each one's poses (`PoseBaker`):
## `RUN_FRAMES` frames of the run cycle, then standing, aiming, kneeling and
## fallen.
const ARMIES := ["legion", "tide"]
const RUN_FRAMES := PoseBaker.RUN_FRAMES
const AIM := PoseBaker.AIM
const KNEEL := PoseBaker.KNEEL
const DEAD := PoseBaker.DEAD
const POSES := PoseBaker.POSES
## The most of one army drawn at once.
const CAP := 96

const RUN := 0
const HOLD := 1
const FALLEN := 2

## The poses, baked once per run of the game: army id to an Array of meshes.
static var baked := {}

## Set by the map: how far out the army can be (for culling), the battle
## shelves ({"out": Vector2 axis, "lateral": Vector2 range}, see the map's
## `SHELVES`), their flats ([from, to] along "out") and the ground out
## there (`ground_at(x, z)`; the parent's `ground_height` if unset).
var field := 620.0
var shelves: Array = []
var flats: Array = []
var ground_at := Callable()
## How far either side of a fight's line its soldiers spread, across the
## shelf.
var spread := 10.0

var _raid: Raid
var _rng := RandomNumberGenerator.new()
var _fights: Array[Dictionary] = []
var _soldiers: Array[Dictionary] = []
var _tracers: Array[Dictionary] = []
var _watchers: PackedVector3Array = PackedVector3Array()
var _watch_wait := 0.0
var _incoming: Array[Array] = []
var _sounds: Array[Array] = []
var _gun: Gun
## Drawing: one MultiMeshInstance3D per army and pose, and the tracers.
var _draws: Array = []
var _buffers: Array = []
var _counts: Array = []
var _tracer_mesh: MultiMesh
var _tracer_buffer := PackedFloat32Array()
var _material: ShaderMaterial
var _tracer_material: ShaderMaterial
var _veil := 0.0


func _ready() -> void:
	name = "Battle"
	_rng.seed = 2207
	_raid = Raid.of(self)
	if _raid != null:
		_raid.shells_called.connect(_on_shells)
	if Look.enabled:
		_material = ShaderMaterial.new()
		_material.shader = load("res://assets/shaders/extras.gdshader") as Shader
		_tracer_material = ShaderMaterial.new()
		_tracer_material.shader = load("res://assets/shaders/tracer_streak.gdshader") as Shader
		_build_tracers()
		for army: String in ARMIES:
			_bake(army)


# --- The fights ---------------------------------------------------------

func _war_heat() -> float:
	var map := get_parent()
	return clampf(float(map.get_meta("war_intensity", 0.0)), 0.0, 1.0) if map else 0.0


func _war_centre() -> Vector3:
	var map := get_parent()
	var centre: Variant = map.get_meta("war_centre", Vector3.ZERO) if map else Vector3.ZERO
	return centre if centre is Vector3 else Vector3.ZERO


## Everyone the scenery army must keep clear of: the camera and every
## person in this raid (bots fight among themselves and do not count).
func _gather_watchers() -> void:
	_watchers = PackedVector3Array()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera != null:
		_watchers.append(camera.global_position)
	if _raid == null:
		return
	var bots := {}
	for bot: Variant in _raid.bots:
		bots[bot] = true
	for node: Variant in get_tree().get_nodes_in_group("actors"):
		if not is_instance_valid(node) or bots.has(node):
			continue
		var actor := node as Actor
		if actor != null and Raid.together(actor, self):
			_watchers.append(actor.global_position)


## How far the nearest watcher is from `at` (flat).
func nearest_watcher(at: Vector3) -> float:
	var best := INF
	for w in _watchers:
		best = minf(best, Vector2(w.x - at.x, w.z - at.z).length())
	return best


## Whether a fight may stand at `at`: far from everyone and from the other
## fights. (Where it can stand at all, on a shelf's flat, is `_place_fight`'s.)
func spot_free(at: Vector3) -> bool:
	if nearest_watcher(at) < place_off:
		return false
	for fight in _fights:
		if not fight.ending and (fight.centre as Vector3).distance_to(at) < 70.0:
			return false
	return true


func _place_fight() -> bool:
	var centre := _war_centre()
	var best := Vector3.INF
	var best_score := -INF
	var best_axis := Vector3.RIGHT
	if shelves.is_empty() or flats.is_empty():
		return false
	for i in 28:
		var shelf: Dictionary = shelves[_rng.randi() % shelves.size()]
		var out: Vector2 = shelf["out"]
		var along := Vector2(-out.y, out.x)
		var lateral: Vector2 = shelf["lateral"]
		var flat: Vector2 = flats[_rng.randi() % flats.size()]
		# Room for the squads along the shelf, and the line across it.
		var room := start_gap.y + 6.0
		if lateral.y - lateral.x < room * 2.0:
			continue
		var l := _rng.randf_range(lateral.x + room, lateral.y - room)
		var d := (flat.x + flat.y) * 0.5
		var spot := out * d + along * l
		var at := Vector3(spot.x, 0.0, spot.y)
		if not spot_free(at):
			continue
		var score := -Vector2(at.x - centre.x, at.z - centre.z).length() + _rng.randf() * 160.0
		if score > best_score:
			best_score = score
			best = at
			best_axis = Vector3(along.x, 0.0, along.y)
	if not best.is_finite():
		return false
	var fight := {"centre": best, "axis": best_axis, "left": _rng.randf_range(fight_life.x, fight_life.y),
			"ending": false, "sound": _rng.randf_range(0.5, 2.0)}
	_fights.append(fight)
	var size := maxi(5, int(round(_rng.randi_range(squad.x, squad.y) * GameSettings.war_share())))
	for side in 2:
		for i in size:
			_soldiers.append(_new_soldier(fight, side, true))
	return true


func _new_soldier(fight: Dictionary, side: int, first: bool) -> Dictionary:
	var sign := -1.0 if side == 0 else 1.0
	var axis: Vector3 = fight.axis
	var across := Vector3(-axis.z, 0.0, axis.x)
	var back := _rng.randf_range(start_gap.x, start_gap.y) * (_rng.randf_range(0.4, 1.0) if first else 1.0)
	var at: Vector3 = fight.centre + axis * sign * back + across * _rng.randf_range(-spread, spread)
	var soldier := {"fight": fight, "side": side, "pos": _ground(at), "heading": 0.0, "state": RUN,
			"goal": at, "wait": 0.0, "phase": _rng.randf(), "fade": 0.0, "shown": 0.0, "dead_for": 0.0,
			"burst": 0, "next_shot": _rng.randf_range(0.5, 2.0), "scale": _rng.randf_range(0.95, 1.05),
			"kneel": _rng.randf() < 0.45}
	_next_goal(soldier)
	return soldier


## The soldier's next hop toward the line, never past its own side of it.
func _next_goal(soldier: Dictionary) -> void:
	var fight: Dictionary = soldier.fight
	var axis: Vector3 = fight.axis
	var sign := -1.0 if int(soldier.side) == 0 else 1.0
	var pos: Vector3 = soldier.pos
	var depth := (pos - (fight.centre as Vector3)).dot(axis) * sign
	var front := _rng.randf_range(front_gap.x, front_gap.y)
	var step := minf(_rng.randf_range(hop.x, hop.y), maxf(depth - front, 0.0))
	var across := Vector3(-axis.z, 0.0, axis.x)
	var off := (pos - (fight.centre as Vector3)).dot(across)
	# A little sideways each hop, kept on the shelf's flat.
	var drift := clampf(off + _rng.randf_range(-3.0, 3.0), -spread, spread) - off
	soldier.goal = pos - axis * sign * step + across * drift
	soldier.state = RUN if step > 1.0 else HOLD
	soldier.wait = _rng.randf_range(hold.x, hold.y)


func _ground(at: Vector3) -> Vector3:
	if ground_at.is_valid():
		return Vector3(at.x, float(ground_at.call(at.x, at.z)), at.z)
	var map := get_parent()
	if map != null and map.has_method("ground_height"):
		return Vector3(at.x, float(map.call("ground_height", at.x, at.z)), at.z)
	return at


## Drops a soldier where it is (a round, a shell, its luck).
func fell(soldier: Dictionary) -> void:
	if int(soldier.state) == FALLEN:
		return
	soldier.state = FALLEN
	soldier.dead_for = 0.0


func _tick(delta: float) -> void:
	var heat := _war_heat()
	var wanted := maxi(1, int(round(lerpf(fights.x, fights.y, heat) * GameSettings.war_share())))
	var live := 0
	for fight in _fights:
		if not fight.ending:
			live += 1
	if live < wanted:
		_place_fight()
	for fight in _fights.duplicate():
		fight.left = float(fight.left) - delta
		if not fight.ending and (float(fight.left) <= 0.0 or nearest_watcher(fight.centre) < end_near):
			fight.ending = true
		if fight.ending and not _has_soldiers(fight):
			_fights.erase(fight)
		fight.sound = float(fight.sound) - delta
		if fight.sound <= 0.0 and not fight.ending:
			fight.sound = _rng.randf_range(1.5, 4.0) * lerpf(1.6, 0.8, heat)
			_far_fire(fight.centre)
	var rate := lerpf(fall_rate.x, fall_rate.y, heat)
	for soldier in _soldiers.duplicate():
		_tick_soldier(soldier, delta, rate)
	_tick_tracers(delta)
	_tick_incoming(delta)


func _has_soldiers(fight: Dictionary) -> bool:
	for soldier in _soldiers:
		if soldier.fight == fight:
			return true
	return false


func _tick_soldier(soldier: Dictionary, delta: float, rate: float) -> void:
	var fight: Dictionary = soldier.fight
	var pos: Vector3 = soldier.pos
	# How much of it is shown: fading in when it comes up, out once fallen
	# or when its fight ends, and never near anyone.
	var near := clampf((nearest_watcher(pos) - keep_off) / fade_band, 0.0, 1.0)
	var target := 1.0
	match int(soldier.state):
		RUN:
			var to: Vector3 = (soldier.goal as Vector3) - pos
			to.y = 0.0
			var step := run_speed * delta
			if to.length() <= step:
				soldier.pos = _ground(soldier.goal)
				soldier.state = HOLD
			else:
				soldier.pos = _ground(pos + to.normalized() * step)
				soldier.heading = atan2(to.x, to.z)
				soldier.phase = fmod(float(soldier.phase) + step / stride, 1.0)
		HOLD:
			var sign := 1.0 if int(soldier.side) == 0 else -1.0
			var face: Vector3 = fight.axis * sign
			soldier.heading = atan2(face.x, face.z)
			soldier.wait = float(soldier.wait) - delta
			if float(soldier.wait) <= 0.0:
				_next_goal(soldier)
			_shoot(soldier, delta)
			if _rng.randf() < rate * delta:
				fell(soldier)
		FALLEN:
			soldier.dead_for = float(soldier.dead_for) + delta
			if float(soldier.dead_for) > lie_time:
				target = 0.0
	if fight.ending:
		target = 0.0
	var shown := float(soldier.shown)
	shown = move_toward(shown, target, delta / fade_time)
	soldier.shown = shown
	soldier.fade = shown * near
	if shown <= 0.0 and target == 0.0:
		_soldiers.erase(soldier)
		if not fight.ending:
			_soldiers.append(_new_soldier(fight, int(soldier.side), false))


## A holding soldier fires in bursts at the other side's line.
func _shoot(soldier: Dictionary, delta: float) -> void:
	soldier.next_shot = float(soldier.next_shot) - delta
	if float(soldier.next_shot) > 0.0:
		return
	if int(soldier.burst) <= 0:
		soldier.burst = _rng.randi_range(2, 5)
	soldier.burst = int(soldier.burst) - 1
	soldier.next_shot = 0.11 if int(soldier.burst) > 0 else _rng.randf_range(0.8, 2.6)
	if float(soldier.fade) < 0.5:
		return
	var fight: Dictionary = soldier.fight
	var sign := 1.0 if int(soldier.side) == 0 else -1.0
	var axis: Vector3 = fight.axis
	var from: Vector3 = (soldier.pos as Vector3) + Vector3(0.0, 1.0 if soldier.kneel else 1.45, 0.0) + axis * sign * 0.8
	var aim: Vector3 = (fight.centre as Vector3) + axis * sign * _rng.randf_range(8.0, 30.0) \
			+ Vector3(-axis.z, 0.0, axis.x) * _rng.randf_range(-20.0, 20.0)
	aim = _ground(aim) + Vector3(0.0, _rng.randf_range(0.2, 2.5), 0.0)
	var colour: Color = TRACER_COLOURS[ARMIES[int(soldier.side)]]
	_tracers.append({"from": from, "dir": (aim - from).normalized(), "travel": 0.0, "reach": from.distance_to(aim) + 30.0,
			"colour": colour})
	# The muzzle's flash: a short fat burst, gone in a few frames.
	_tracers.append({"from": from, "dir": (aim - from).normalized(), "travel": 0.0, "reach": 12.0, "flash": true,
			"colour": Color(1.0, 0.75, 0.4)})


func _far_fire(at: Vector3) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	var delay := Soundscape.boom_delay(camera.global_position.distance_to(at))
	_sounds.append([delay, at])


func _tick_tracers(delta: float) -> void:
	for i in range(_tracers.size() - 1, -1, -1):
		var tracer: Dictionary = _tracers[i]
		tracer.travel = float(tracer.travel) + tracer_speed * delta
		if float(tracer.travel) > float(tracer.reach):
			_tracers.remove_at(i)
	for i in range(_sounds.size() - 1, -1, -1):
		_sounds[i][0] -= delta
		if _sounds[i][0] <= 0.0:
			Sfx.play("far_fire", _sounds[i][1] + Vector3(0, 2, 0), _rng.randf_range(-10.0, -4.0), 320.0, 22.0)
			_sounds.remove_at(i)


# --- What drops an extra ------------------------------------------------

func _on_shells(points: PackedVector3Array, lands_in: PackedFloat32Array) -> void:
	for i in mini(points.size(), lands_in.size()):
		_incoming.append([lands_in[i], points[i]])


func _tick_incoming(delta: float) -> void:
	for i in range(_incoming.size() - 1, -1, -1):
		_incoming[i][0] -= delta
		if _incoming[i][0] <= 0.0:
			shell_landed(_incoming[i][1])
			_incoming.remove_at(i)


func shell_landed(at: Vector3) -> void:
	for soldier in _soldiers:
		if (soldier.pos as Vector3).distance_to(at) < shell_reach:
			fell(soldier)


## A round the player's gun sent from `from` to `to`: the first extra
## shown on that line drops.
func shot(from: Vector3, to: Vector3) -> void:
	var line := to - from
	var length := line.length()
	if length < 1.0:
		return
	var way := line / length
	var best: Dictionary = {}
	var best_along := INF
	for soldier in _soldiers:
		if int(soldier.state) == FALLEN or float(soldier.fade) < 0.5:
			continue
		var centre: Vector3 = (soldier.pos as Vector3) + Vector3(0.0, 0.7 if soldier.kneel and int(soldier.state) == HOLD else 1.0, 0.0)
		var along := (centre - from).dot(way)
		if along < 0.0 or along > length + 1.0 or along > best_along:
			continue
		var off := (from + way * along).distance_to(centre)
		if off < shot_reach + 0.3:
			best = soldier
			best_along = along
	if not best.is_empty():
		fell(best)


## Follows whatever gun the local player holds.
func _follow_gun() -> void:
	var controller := get_tree().get_first_node_in_group("player_controllers") as PlayerController
	var gun: Gun = null
	if controller != null and is_instance_valid(controller.actor) and Raid.together(controller.actor, self):
		gun = controller.actor.get_active_weapon() as Gun
	if gun == _gun:
		return
	if is_instance_valid(_gun) and _gun.fired.is_connected(shot):
		_gun.fired.disconnect(shot)
	_gun = gun
	if _gun != null:
		_gun.fired.connect(shot)


func soldiers() -> Array[Dictionary]:
	return _soldiers


func fight_list() -> Array[Dictionary]:
	return _fights


func _process(delta: float) -> void:
	_watch_wait -= delta
	if _watch_wait <= 0.0:
		_watch_wait = 0.4
		_gather_watchers()
		if Look.enabled:
			_follow_gun()
	_tick(minf(delta, 0.1))
	if Look.enabled:
		_draw()


# --- Drawing ------------------------------------------------------------

func _build_draws() -> void:
	for a in ARMIES.size():
		var meshes: Array = baked[ARMIES[a]]
		var row: Array = []
		var buffers: Array = []
		for p in POSES:
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = true
			multimesh.mesh = meshes[p]
			multimesh.instance_count = CAP
			multimesh.visible_instance_count = 0
			var node := MultiMeshInstance3D.new()
			node.multimesh = multimesh
			node.material_override = _material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.custom_aabb = AABB(Vector3(-field - 60.0, -40.0, -field - 60.0), Vector3(field * 2.0 + 120.0, 220.0, field * 2.0 + 120.0))
			add_child(node)
			row.append(multimesh)
			var buffer := PackedFloat32Array()
			buffer.resize(CAP * 16)
			buffers.append(buffer)
		_draws.append(row)
		_buffers.append(buffers)


func _build_tracers() -> void:
	_tracer_mesh = MultiMesh.new()
	_tracer_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_tracer_mesh.use_custom_data = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_tracer_mesh.mesh = box
	_tracer_mesh.instance_count = 256
	_tracer_mesh.visible_instance_count = 0
	_tracer_buffer.resize(256 * 16)
	var node := MultiMeshInstance3D.new()
	node.multimesh = _tracer_mesh
	node.material_override = _tracer_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-field - 60.0, -40.0, -field - 60.0), Vector3(field * 2.0 + 120.0, 220.0, field * 2.0 + 120.0))
	add_child(node)


func _draw() -> void:
	# An ash storm hides the far fights (the fog is off for them, see
	# extras.gdshader).
	var veil := snappedf(Look.weather_cover, 0.01)
	if veil != _veil:
		_veil = veil
		if _material != null:
			_material.set_shader_parameter("veil", veil)
		if _tracer_material != null:
			_tracer_material.set_shader_parameter("veil", veil)
	if _draws.is_empty():
		if baked.has(ARMIES[0]) and baked.has(ARMIES[1]):
			_build_draws()
		else:
			return
	var counts := [[], []]
	for a in 2:
		counts[a].resize(POSES)
		counts[a].fill(0)
	for soldier in _soldiers:
		var fade := float(soldier.fade)
		if fade <= 0.01:
			continue
		var a := int(soldier.side)
		var pose := DEAD
		match int(soldier.state):
			RUN:
				pose = int(float(soldier.phase) * RUN_FRAMES) % RUN_FRAMES
			HOLD:
				pose = KNEEL if soldier.kneel else AIM
		var n: int = counts[a][pose]
		if n >= CAP:
			continue
		counts[a][pose] = n + 1
		var buffer: PackedFloat32Array = _buffers[a][pose]
		var h := float(soldier.heading)
		var s := float(soldier.scale)
		var c := cos(h) * s
		var si := sin(h) * s
		var at: Vector3 = soldier.pos
		var o := n * 16
		buffer[o] = c; buffer[o + 1] = 0.0; buffer[o + 2] = si; buffer[o + 3] = at.x
		buffer[o + 4] = 0.0; buffer[o + 5] = s; buffer[o + 6] = 0.0; buffer[o + 7] = at.y
		buffer[o + 8] = -si; buffer[o + 9] = 0.0; buffer[o + 10] = c; buffer[o + 11] = at.z
		buffer[o + 12] = fade; buffer[o + 13] = float(a); buffer[o + 14] = 0.0; buffer[o + 15] = 0.0
		_buffers[a][pose] = buffer
	for a in 2:
		for p in POSES:
			var multimesh: MultiMesh = _draws[a][p]
			var n: int = counts[a][p]
			if n > 0:
				multimesh.buffer = _buffers[a][p]
			multimesh.visible_instance_count = n
	_draw_tracers()


func _draw_tracers() -> void:
	var n := 0
	for tracer in _tracers:
		if n >= 256:
			break
		var dir: Vector3 = tracer.dir
		var travel := float(tracer.travel)
		var tail := maxf(0.0, travel - tracer_length)
		var mid: Vector3 = (tracer.from as Vector3) + dir * (tail + travel) * 0.5
		if nearest_watcher(mid) < keep_off * 0.6:
			continue
		var length := travel - tail
		var thick := 0.28
		if tracer.get("flash", false):
			mid = tracer.from
			length = 1.2
			thick = 0.9
		var basis := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		basis = basis.scaled_local(Vector3(thick, thick, length))
		var colour: Color = tracer.colour
		var o := n * 16
		_tracer_buffer[o] = basis.x.x; _tracer_buffer[o + 1] = basis.y.x; _tracer_buffer[o + 2] = basis.z.x; _tracer_buffer[o + 3] = mid.x
		_tracer_buffer[o + 4] = basis.x.y; _tracer_buffer[o + 5] = basis.y.y; _tracer_buffer[o + 6] = basis.z.y; _tracer_buffer[o + 7] = mid.y
		_tracer_buffer[o + 8] = basis.x.z; _tracer_buffer[o + 9] = basis.y.z; _tracer_buffer[o + 10] = basis.z.z; _tracer_buffer[o + 11] = mid.z
		_tracer_buffer[o + 12] = colour.r; _tracer_buffer[o + 13] = colour.g; _tracer_buffer[o + 14] = colour.b
		# A fresh round is the muzzle's flash: brighter for its first metres.
		_tracer_buffer[o + 15] = 3.0 if travel < 8.0 else 1.6
		n += 1
	if n > 0:
		_tracer_mesh.buffer = _tracer_buffer
	_tracer_mesh.visible_instance_count = n


# --- Baking the far copies ----------------------------------------------

## The army's poses, baked by the shared `PoseBaker` from a soldier dressed
## as the map dresses its extras (`dress_extra`).
func _bake(army: String) -> void:
	if baked.has(army):
		return
	PoseBaker.request(self, "battle:" + army, _dress_extra.bind(army), _on_baked.bind(army))


func _dress_extra(actor: Actor, in_world: bool, army: String) -> void:
	var world: Variant = Worlds.of(self)
	if in_world and world != null and world.has_method("dress_extra"):
		world.dress_extra(actor, army)


func _on_baked(result: Dictionary, army: String) -> void:
	if not result.is_empty():
		baked[army] = result.meshes
