class_name ScripCoins
extends Node3D
## The scrip a pile holds, shown as glowing chits (DESIGN.md "Scrip piles",
## Caleb's ask: picking up scrip should feel great). View only: `Look`
## makes one for each pile it dresses (`Look._dress_pile`), beside the pile
## rather than in it, so the chits outlive it while they fly. It reads the
## pile and the bodies near it and never changes either.
##
## A pile's life, as the chits play it:
##   - Burst: a fresh pile (one that drops while the world is running,
##     never one already lying there when you arrive) throws its chits up
##     out of the fallen body; they arc out, bounce once and float back up.
##   - Hover: they circle the pile at waist height, bobbing and turning so
##     they glint, under the pile's column of light. A player walking up
##     draws them: inside `magnet_range` the swarm leans towards them and
##     spins faster, so a grab is felt coming before it lands.
##   - Stream: once the pile's scrip is taken (on the authority by
##     `Raid._tick_piles`, on a client when `NetSession` says so), the
##     chits pour into whoever took it, the nearest player in reach, one
##     after another in a swirl that tightens round them. Each few that land
##     chime a step higher (`Sfx` "scrip_chime"), and the last lands with a
##     flash and a chord. Piles taken one after another inside `streak_time`
##     keep climbing the scale, so a run of kills sounds like one.
##   - Fade: a pile that times out, or is taken with nobody near to be
##     seen taking it, sinks away instead.
## All the chits are one draw and their glows one more (`MultiMesh`), and a
## hovering swarm further than `still_range` from the camera stops moving.
## The same in first and third person: it is in the world, not the view.

const COLOR := Color(1.0, 0.72, 0.2)
const BOUNTY_COLOR := Color(1.0, 0.35, 0.15)
## Notes up the scale (semitones) the chimes climb, a major pentatonic so
## any run of them sounds sweet.
const SCALE := [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26, 28, 31]

enum Phase { BURST, HOVER, STREAM, FADE }

## How many chits a pile shows: `base_count` plus `per_root` for each
## square root of its scrip, at most `max_count` (a bounty's half again).
var base_count := 8
var per_root := 0.9
var max_count := 36
## The burst: thrown from `burst_height` up out of the body, outwards at
## `burst_out` m/s and up at `burst_up` m/s (each a range), falling at
## `gravity`, bouncing with `bounce` of their speed, and back up to their
## places from `burst_settle` seconds on, over `rise_time`.
var burst_height := 1.0
var burst_out := Vector2(1.6, 4.2)
var burst_up := Vector2(3.0, 5.5)
var gravity := 11.0
var bounce := 0.35
var burst_settle := Vector2(0.7, 1.05)
var rise_time := 0.55
## The hover: a ring `hover_radius` across and `hover_height` up (ranges),
## turning at `orbit_speed` rad/s, each chit spinning at `spin_speed` and
## bobbing `bob` metres.
var hover_radius := Vector2(0.12, 0.5)
var hover_height := Vector2(0.4, 1.0)
var orbit_speed := 0.55
var spin_speed := 2.6
var bob := 0.05
## The pull of a player walking up: from `magnet_range` metres the swarm
## leans up to `magnet_lean` towards them and turns `magnet_spin` times as
## fast.
var magnet_range := 4.0
var magnet_lean := 0.45
var magnet_spin := 3.5
## Who took it: the nearest living player within the pile's reach and
## `grab_slack` metres more (a client sees bodies a little late).
var grab_slack := 2.5
## The stream: each chit leaves `stagger` seconds after the last, flies for
## `stream_time` (a range), swirling `swirl_turns` times round the taker as
## it closes on their chest, arcing up to `swirl_lift` on the way.
var stagger := 0.015
var stream_time := Vector2(0.32, 0.45)
var swirl_turns := 0.9
var swirl_lift := 0.5
## A chime every `chime_every` chits landing, and how loud.
var chime_every := 3
var chime_db := -6.0
## Piles taken inside this many seconds of the last climb on up the scale.
var streak_time := 4.0
## How big the flash is when the last chit lands (metres).
var flash_size := 0.22
## Seconds to sink away when nobody took it.
var fade_time := 0.6
## A hovering swarm further than this from the camera holds still.
var still_range := 45.0

## The pile shown (it may be gone), and where it lay.
var pile: LootContainer
var at := Vector3.ZERO
var bounty := false
var phase := Phase.HOVER
## Seconds in this phase.
var age := 0.0
## The player the chits are flying into (STREAM).
var taker: Actor
## How many chits have landed, and chimes rung, this stream.
var landed := 0
var chimes := 0
## Where on the scale this stream started (`SCALE` index).
var first_note := 0

var _pile_id := 0
var _reach := 1.4
var _count := 0
var _coins: MultiMeshInstance3D
var _glows: MultiMeshInstance3D
var _column: Node3D
## Per chit: its position (world), velocity, tumble, hover slot (angle,
## radius, height, phase), when it settles and, streaming, where it started
## and how long it flies.
var _pos: PackedVector3Array
var _vel: PackedVector3Array
var _tumble: PackedVector3Array
var _slot: Array[Vector4] = []
var _settle: PackedFloat32Array
var _from: PackedVector3Array
var _fly: PackedFloat32Array
var _spin: PackedFloat32Array
var _orbit := 0.0
var _lean := Vector3.ZERO
var _still_check := 0.0
var _still := false
var _dice := RandomNumberGenerator.new()

## Each taker's run of piles: {instance id: [next note, msec it lapses]}.
static var _streaks := {}


## Shows `p_pile` beside it, under `parent`. `fresh` bursts it out of the
## body; otherwise it is already hovering. `column` is the pile's own column
## of light, hidden once the scrip is gone.
static func make(p_pile: LootContainer, parent: Node, fresh: bool, column: Node3D = null) -> ScripCoins:
	var coins := ScripCoins.new()
	coins.name = "ScripCoins"
	coins.pile = p_pile
	coins._column = column
	parent.add_child(coins)
	coins.start(fresh)
	return coins


## How many chits a pile of `scrip` shows.
func count_for(scrip: int, hot: bool) -> int:
	var n := mini(base_count + int(sqrt(float(maxi(scrip, 0))) * per_root), max_count)
	return int(n * 1.5) if hot else n


func start(fresh: bool) -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_pile_id = pile.get_instance_id()
	at = pile.global_position
	bounty = pile.bounty > 0
	var raid := Raid.of(pile)
	if raid != null and raid.world != null:
		_reach = raid.world.pile_reach
	_dice.seed = hash(pile.label) ^ hash(at)
	_count = count_for(pile.scrip, bounty)
	_build()
	_pos.resize(_count)
	_vel.resize(_count)
	_tumble.resize(_count)
	_settle.resize(_count)
	_from.resize(_count)
	_fly.resize(_count)
	_spin.resize(_count)
	for i in _count:
		var turn := _dice.randf() * TAU
		_slot.append(Vector4(turn, _dice.randf_range(hover_radius.x, hover_radius.y),
				_dice.randf_range(hover_height.x, hover_height.y), _dice.randf() * TAU))
		_spin[i] = _dice.randf() * TAU
		_settle[i] = _dice.randf_range(burst_settle.x, burst_settle.y)
		_tumble[i] = Vector3(_dice.randf_range(-12.0, 12.0), _dice.randf_range(-6.0, 6.0), _dice.randf_range(-12.0, 12.0))
		if fresh:
			var out := Vector2.from_angle(_dice.randf() * TAU) * _dice.randf_range(burst_out.x, burst_out.y)
			_pos[i] = at + Vector3(0.0, burst_height, 0.0) + Vector3(out.x, 0.0, out.y) * 0.05
			_vel[i] = Vector3(out.x, _dice.randf_range(burst_up.x, burst_up.y), out.y)
		else:
			_pos[i] = slot_position(i)
	phase = Phase.BURST if fresh else Phase.HOVER
	age = 0.0
	if fresh:
		Sfx.play("scrip_spill", at + Vector3.UP, -4.0)
	_draw()


func _build() -> void:
	var color := BOUNTY_COLOR if bounty else COLOR
	var chit := CylinderMesh.new()
	# Six-sided chits, not round coins: scrip is the war's own money.
	chit.radial_segments = 6
	chit.rings = 1
	chit.top_radius = 0.09
	chit.bottom_radius = 0.09
	chit.height = 0.018
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = 0.85
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.2 if bounty else 1.6
	chit.material = mat
	_coins = _multi(chit, false)
	_coins.name = "Chits"
	var glow := QuadMesh.new()
	glow.size = Vector2(0.42, 0.42)
	var halo := StandardMaterial3D.new()
	halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	halo.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo.vertex_color_use_as_albedo = true
	halo.albedo_texture = _halo_texture()
	halo.albedo_color = Color(color.r, color.g, color.b, 0.55)
	glow.material = halo
	_glows = _multi(glow, true)
	_glows.name = "Glows"


func _multi(mesh: Mesh, colors: bool) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = colors
	multi.mesh = mesh
	multi.instance_count = _count
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The bounds move with the swarm (`_draw`), so it is never culled while
	# chits are in view.
	add_child(node)
	return node


static var _halo: GradientTexture2D

static func _halo_texture() -> GradientTexture2D:
	if _halo == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.25, Color(1, 1, 1, 0.45))
		_halo = GradientTexture2D.new()
		_halo.gradient = gradient
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(1.0, 0.5)
		_halo.width = 64
		_halo.height = 64
	return _halo


## Where chit `i` hovers now (world).
func slot_position(i: int) -> Vector3:
	var s := _slot[i]
	var a := s.x + _orbit
	return at + _lean + Vector3(cos(a) * s.y, s.z + sin(age * 2.0 + s.w) * bob, sin(a) * s.y)


func _process(delta: float) -> void:
	step(delta)


## Moves the chits on by `delta` seconds. Called every frame; a test can
## call it by hand.
func step(delta: float) -> void:
	age += delta
	match phase:
		Phase.BURST:
			_step_burst(delta)
			_watch_pile()
		Phase.HOVER:
			if not _watch_pile():
				_step_hover(delta)
		Phase.STREAM:
			_step_stream(delta)
		Phase.FADE:
			_step_fade()
	if is_queued_for_deletion():
		return
	_draw()


## Starts the stream or the fade once the pile's scrip is gone. True if it
## did.
func _watch_pile() -> bool:
	var there := is_instance_valid(pile) and not pile.is_queued_for_deletion() and pile.is_inside_tree()
	if there and pile.scrip > 0:
		return false
	if there and _column != null and is_instance_valid(_column):
		_column.visible = false
	var who := taker_near(at, _reach + grab_slack)
	if who != null:
		begin_stream(who)
	else:
		_set_phase(Phase.FADE)
	return true


## The living player nearest `spot` within `reach` metres across the
## ground, or null.
func taker_near(spot: Vector3, reach: float) -> Actor:
	if not is_inside_tree():
		return null
	var best: Actor = null
	var best_d := reach
	for node: Variant in get_tree().get_nodes_in_group("actors"):
		if not is_instance_valid(node) or not (node is Actor):
			continue
		var actor := node as Actor
		if not actor.is_player or actor.is_dead:
			continue
		var d := Vector2(actor.global_position.x - spot.x, actor.global_position.z - spot.z).length()
		if d <= best_d and absf(actor.global_position.y - spot.y) < 3.0:
			best = actor
			best_d = d
	return best


## Sends the chits into `who`, from wherever they are now.
func begin_stream(who: Actor) -> void:
	taker = who
	_set_phase(Phase.STREAM)
	landed = 0
	chimes = 0
	var key := who.get_instance_id()
	var run: Array = _streaks.get(key, [])
	first_note = int(run[0]) if not run.is_empty() and Time.get_ticks_msec() < int(run[1]) else 0
	# Nearest first, so the swirl peels off the side facing them.
	var order: Array = range(_count)
	var target := who.global_position
	order.sort_custom(func(a: int, b: int) -> bool:
		return _pos[a].distance_squared_to(target) < _pos[b].distance_squared_to(target))
	for k in order.size():
		var i: int = order[k]
		_from[i] = _pos[i]
		_settle[i] = k * stagger
		_fly[i] = _dice.randf_range(stream_time.x, stream_time.y)


func _set_phase(p: Phase) -> void:
	phase = p
	age = 0.0


func _step_burst(delta: float) -> void:
	var floor_y := at.y + 0.04
	var all_up := true
	for i in _count:
		if age < _settle[i]:
			all_up = false
			var v := _vel[i]
			v.y -= gravity * delta
			var p := _pos[i] + v * delta
			if p.y < floor_y:
				p.y = floor_y
				if v.y < 0.0:
					v = Vector3(v.x * 0.55, -v.y * bounce, v.z * 0.55)
			_vel[i] = v
			_pos[i] = p
			_from[i] = p
			_spin[i] += delta * 9.0
		else:
			# Back up into its place in the ring.
			var t := clampf((age - _settle[i]) / rise_time, 0.0, 1.0)
			if t < 1.0:
				all_up = false
			_pos[i] = _from[i].lerp(slot_position(i), smoothstep(0.0, 1.0, t))
			_spin[i] += delta * spin_speed
	_orbit += delta * orbit_speed
	if all_up:
		_set_phase(Phase.HOVER)


func _step_hover(delta: float) -> void:
	_still_check -= delta
	if _still_check <= 0.0:
		_still_check = 0.5
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		_still = cam != null and cam.global_position.distance_to(at) > still_range
	if _still:
		return
	# A player walking up draws the swarm.
	var pull := 0.0
	var lean := Vector3.ZERO
	var raid := Raid.of(pile) if is_instance_valid(pile) else null
	var me: Actor = raid.player if raid != null else null
	if me != null and is_instance_valid(me) and not me.is_dead:
		var to := me.global_position - at
		to.y = 0.0
		var d := to.length()
		if d < magnet_range and d > 0.01:
			pull = 1.0 - d / magnet_range
			lean = to / d * magnet_lean * pull
	_lean = _lean.lerp(lean, clampf(delta * 6.0, 0.0, 1.0))
	_orbit += delta * orbit_speed * (1.0 + pull * magnet_spin)
	for i in _count:
		_spin[i] += delta * spin_speed * (1.0 + pull * magnet_spin)
		_pos[i] = slot_position(i)


## Where a streaming chit is aiming: the taker's chest.
func _chest() -> Vector3:
	if is_instance_valid(taker):
		return taker.global_position + Vector3(0.0, 1.15, 0.0)
	return at + Vector3(0.0, 1.0, 0.0)


func _step_stream(delta: float) -> void:
	var chest := _chest()
	var flying := 0
	for i in _count:
		if _fly[i] < 0.0:
			continue
		var t := (age - _settle[i]) / _fly[i]
		if t >= 1.0:
			_fly[i] = -1.0
			_land()
			continue
		flying += 1
		if t <= 0.0:
			# Waiting its turn: still hovering, spinning faster.
			_spin[i] += delta * spin_speed * 3.0
			continue
		var rel := _from[i] - chest
		var flat := Vector2(rel.x, rel.z)
		var radius := flat.length()
		var turn := atan2(flat.y, flat.x)
		var close := t * t * (3.0 - 2.0 * t)
		# The swirl tightens round them as it closes, lifting on the way.
		var a := turn + (1.0 if i % 2 == 0 else -1.0) * swirl_turns * TAU * close
		var r := maxf(radius, 0.6) * (1.0 - close)
		var y := rel.y * (1.0 - close) + sin(PI * t) * swirl_lift
		_pos[i] = chest + Vector3(cos(a) * r, y, sin(a) * r)
		_spin[i] += delta * 14.0
	if flying == 0:
		_finish_stream()


func _land() -> void:
	landed += 1
	if landed % chime_every == 1 or chime_every <= 1:
		var note: int = SCALE[mini(first_note + chimes, SCALE.size() - 1)]
		chimes += 1
		_chime("scrip_chime", note, chime_db)


func _finish_stream() -> void:
	var note: int = SCALE[mini(first_note + chimes, SCALE.size() - 1)]
	_chime("scrip_cash", note, chime_db + 2.0)
	var chest := _chest()
	var parent := get_parent()
	if parent != null:
		Fx.burst(parent, chest, flash_size, BOUNTY_COLOR if bounty else COLOR)
	if is_instance_valid(taker):
		_streaks[taker.get_instance_id()] = [mini(first_note + 2, SCALE.size() - 1),
				Time.get_ticks_msec() + int(streak_time * 1000.0)]
	queue_free()


## A chime at `note` semitones up: flat for your own pickups, from the
## taker for anyone else's.
func _chime(sound: String, note: int, db: float) -> void:
	var pitch := pow(2.0, note / 12.0)
	var mine := is_instance_valid(taker) and is_inside_tree() and Raid.of(self) != null and Raid.of(self).player == taker
	if mine:
		Sfx.play(sound, null, db, 90.0, Sfx.UNIT_SIZE, pitch)
	else:
		Sfx.play(sound, _chest(), db, 40.0, Sfx.UNIT_SIZE, pitch)


func _step_fade() -> void:
	if age >= fade_time:
		queue_free()


## Writes the chits and their glows into the two multimeshes.
func _draw() -> void:
	if _coins == null:
		return
	var coins := _coins.multimesh
	var glows := _glows.multimesh
	var shrink := 1.0
	var sink := 0.0
	if phase == Phase.FADE:
		var t := clampf(age / fade_time, 0.0, 1.0)
		shrink = 1.0 - t
		sink = t * 0.4
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for i in _count:
		var size := shrink
		if phase == Phase.STREAM and _fly[i] < 0.0:
			size = 0.0
		elif phase == Phase.STREAM:
			var t := clampf((age - _settle[i]) / _fly[i], 0.0, 1.0)
			size = 1.0 - 0.6 * t * t
		var p := _pos[i] - Vector3(0.0, sink, 0.0)
		var basis: Basis
		if phase == Phase.BURST and age < _settle[i]:
			basis = Basis.from_euler(_tumble[i] * age)
		else:
			# Stood on edge and turning, so each one flashes as it faces you.
			basis = Basis(Vector3.UP, _spin[i]) * Basis(Vector3.RIGHT, PI * 0.5)
		coins.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE * maxf(size, 0.001)), p))
		glows.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(size, 0.001)), p))
		var flick := 0.75 + 0.25 * absf(cos(_spin[i]))
		glows.set_instance_color(i, Color(flick, flick, flick, size))
		lo = lo.min(p)
		hi = hi.max(p)
	if _count > 0:
		var box := AABB(lo - Vector3.ONE * 0.3, hi - lo + Vector3.ONE * 0.6)
		_coins.custom_aabb = box
		_glows.custom_aabb = box
		# Positions are kept in the world; the node itself stays at the origin.


## Every chit's position (world), for tests.
func positions() -> PackedVector3Array:
	return _pos


func chit_count() -> int:
	return _count
