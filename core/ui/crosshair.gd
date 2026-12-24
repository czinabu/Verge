extends Control
## The aiming mark in the middle of the screen, the same in first and third
## person (Caleb's call), in the game's systems palette (cyan for systems,
## amber for key marks, red for hostile) and its angular shapes: a small
## diamond in the middle and, with a gun in hand, four tapered blades whose
## tips sit at the gun's real spread right now (`Gun.current_spread_deg`
## turned into pixels at the camera's field of view), so walking, jumping,
## spraying and aiming open and close it by exactly what they do to the
## shots. Each shot kicks the blades out and flares them (`kick`).
##
## It says a few more things by colour and shape, never by text:
##   - "hostile": someone on the other side is under it, in range: red, and
##     corner brackets close in round it.
##   - "far": what is under it is past the gun's reach (`Gun.max_range`, or
##     past `Gun.falloff_end` where the damage has fallen off): dim, and each
##     blade broken in two.
##   - "blocked": the barrel is against a wall the eyes see past
##     (`Gun.barrel_stop`, eyes over cover the gun is still behind): amber,
##     each blade broken. A shot now strikes the wall.
##   - "empty": the magazine is out or the gun is jammed: dim red, the
##     diamond hollow (the reload prompt under it says what to press).
##   - "reload": the blades give way to a ring of eight segments that light
##     one by one as the reload goes on; a charging or spinning power weapon
##     fills the same ring in amber.
##   - "friendly": someone on your side is under it: the blades dim and a
##     cyan bar runs through the middle. Hold fire.
##   - the last rounds of a magazine (`low_ammo_share`) pulse the blades
##     amber.
## Each kind of weapon draws its own shape (`style_of`): blades for a rifle,
## a pellet ring for a shotgun, fine blades with nothing over the target for
## a marksman, brackets for a launcher (and an amber lock on whom a heat
## seeker would chase), and for a melee weapon two chevrons that turn red
## when an enemy is within reach ("melee_reach"). Empty hands: the diamond
## alone. A blow on its way is never marked here: the attacker shows it
## (`StrikeTell`).
## Looking down the sights in first person the mark fades out, since the
## sight sits in the middle of the view; in third person aiming only closes
## the blades, by the aimed spread. Hit and kill marks are `Hud.HitMarker`.
##
## View only: one ray along the aim every `probe_interval` for what is under
## it, nothing in the simulation. Load with
## `preload("res://core/ui/crosshair.gd")`.

## Whose weapon it reads and whose view it sits in. The HUD sets both.
var actor: Actor
var controller: PlayerController

var tick_length := 8.0
var tick_width := 2.2
var dot_radius := 1.6
## The smallest gap between the middle and the ticks, so a still, aimed gun
## still shows four ticks round the dot and not a blob.
var min_gap := 4.0
var max_gap := 90.0
## How far one shot kicks the ticks out, in pixels, before they settle.
var kick := 4.0
var kick_settle := 12.0
## How fast the gap follows the spread (per second, as a rate).
var follow := 22.0
var reload_radius := 11.0
var probe_interval := 0.08
## The last this share of a magazine (at least one round) pulses the
## blades amber, so a reload never comes as a surprise.
var low_ammo_share := 0.25

## The palette Caleb picked for the game's systems: cyan for the systems,
## amber for key marks only (a charge), red for hostile.
const GameSettings := preload("res://core/settings/game_settings.gd")
const SYSTEMS := Color("4DD9FF")
const KEY := Color("FF9E38")
const HOSTILE := Color("FF4A3A")
const OUTLINE := Color(0.0, 0.02, 0.04, 0.6)
## The colours each `crosshair_colors` setting draws with: systems, key and
## hostile. The second keeps hostile and key far apart for red-green colour
## blindness: white, yellow and magenta.
const PALETTES := [
	[SYSTEMS, KEY, HOSTILE],
	[Color(0.95, 0.97, 1.0), Color("FFE14D"), Color("FF3DD8")],
]
## How each helmet's display weights the blades: [width, length]. A
## tactical (threat) visor draws them heavy, binoculars (zoom) fine and long.
const HELMET_WEIGHT := {"threat": [1.35, 1.0], "zoom": [0.8, 1.2], "scan": [1.0, 1.0], "thermal": [1.1, 0.9]}

## What the mark is showing now (see the class notes), for tests.
var state := "none"
## The ticks' distance from the middle right now, in pixels.
var gap := 0.0
## How far what is under the mark is, -1 for nothing, and whether it is an
## enemy.
var probe_distance := -1.0
var probe_hostile := false
## Someone on your own side is under the mark: hold fire.
var probe_friendly := false
## The barrel is against a wall between it and what is under the mark.
var probe_blocked := false
## Which shape the weapon in hand draws (`style_of`).
var style := "rifle"
## Whom a heat-seeking launcher would lock onto if fired now (a `Node3D`,
## an `Actor` in play), or null.
var lock_target: Variant = null
## True while the magazine is down to its last rounds (`low_ammo_share`).
var low_ammo := false
## The worn helmet's display (`VisorHud`), set by the HUD: with a helmet on
## the mark is drawn by it, sweeping in as it boots, flickering when you are
## hit, and weighted by its kind (`HELMET_WEIGHT`). Without one it is plain.
var glass: Control
## The colours drawn now (`PALETTES`, by the `crosshair_colors` setting).
var systems := SYSTEMS
var key := KEY
var hostile := HOSTILE
## The `crosshair_size` setting: shapes, never the gap, which is the spread.
var scale_now := 1.0
var dot_only := false
## How hard the last hit shook the helmet's display, 0 to 1.
var glitch_left := 0.0
var _boot := 1.0
var _width_mult := 1.0
var _length_mult := 1.0

var _kicked := 0.0
var _shots := -1
var _gun: Gun
var _probe_wait := 0.0
var _fade := 1.0
var _ring := 0.0
## How far the hostile brackets have closed in, 0 to 1.
var _lock := 0.0
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## The gap, in pixels, at which a cone of `spread_deg` reaches the edge of a
## view `fov_deg` tall drawn `height` pixels high.
static func spread_px(spread_deg: float, fov_deg: float, height: float) -> float:
	var half := tan(deg_to_rad(clampf(fov_deg, 1.0, 179.0)) * 0.5)
	return tan(deg_to_rad(clampf(spread_deg, 0.0, 89.0))) / half * height * 0.5


## Which shape a weapon draws: "melee" (the diamond and two reach marks),
## "shotgun" (a ring the size of the pellet spread), "launcher" (brackets
## either side, and a lock on whom a heat seeker would chase), "marksman"
## (fine blades left, right and below, nothing over the target), or
## "rifle" (four blades). "none" for empty hands.
static func style_of(weapon: Weapon) -> String:
	if weapon is MeleeWeapon:
		return "melee"
	var gun := weapon as Gun
	if gun == null:
		return "none"
	if gun.projectile != "":
		return "launcher"
	if gun.pellets > 1 or ItemDB.has_tag(gun.item_id, "shotgun"):
		return "shotgun"
	if gun.scope_lens or ItemDB.has_tag(gun.item_id, "marksman"):
		return "marksman"
	return "rifle"


## The colours (systems, key, hostile) for a `crosshair_colors` setting.
static func palette(pick: int) -> Array:
	return PALETTES[clampi(pick, 0, PALETTES.size() - 1)]


## The palette drawn now: the crosshair's own setting, or the one kept apart
## for red-green colour blindness when that is picked for everything
## (`GameSettings.color_vision`).
static func colors_now() -> Array:
	return palette(maxi(GameSettings.crosshair_colors, 1 if GameSettings.color_vision == 1 else 0))


## The helmet's display was shaken by a hit of `amount` damage.
func glitch(amount: float) -> void:
	glitch_left = clampf(glitch_left + 0.25 + amount * 0.02, 0.0, 1.0)


## True when `gun` is down to its last rounds: at most `share` of a
## magazine of four or more, and at least one round.
static func is_low(gun: Gun, share: float) -> bool:
	if gun == null or gun.mag_size < 4 or gun.ammo_in_mag <= 0 or gun.is_reloading():
		return false
	return gun.ammo_in_mag <= maxi(1, ceili(gun.mag_size * share))


## What a mark over `gun` shows, given how far what is under it is (-1 for
## nothing) and whether that is an enemy or a friend. `gun` null means no
## gun in hand.
static func state_for(gun: Gun, distance: float, hostile: bool, friendly := false, blocked := false) -> String:
	if gun == null:
		return "dot"
	if gun.is_reloading():
		return "reload"
	if gun.charge_fraction() > 0.0 or gun.spin_fraction() > 0.0 and gun.spin_fraction() < 1.0:
		return "charge"
	if gun.jammed or gun.ammo_in_mag <= 0:
		return "empty"
	if blocked:
		return "blocked"
	if distance >= 0.0 and (distance > gun.max_range or gun.falloff_end > 0.0 and distance > gun.falloff_end):
		return "far"
	if friendly:
		return "friendly"
	return "hostile" if hostile else "ready"


func _process(delta: float) -> void:
	if actor == null or not is_instance_valid(actor) or actor.is_dead:
		state = "none"
		queue_redraw()
		return
	_time += delta
	_read_settings()
	_read_helmet(delta)
	var weapon := actor.get_active_weapon()
	var gun := weapon as Gun
	if gun != _gun:
		_gun = gun
		_shots = gun.shots_fired if gun != null else -1
		_kicked = 0.0
	style = style_of(weapon)
	_probe(delta)
	state = state_for(gun, probe_distance, probe_hostile, probe_friendly, probe_blocked)
	if style == "melee":
		var blade := weapon as MeleeWeapon
		state = "melee_reach" if probe_hostile and probe_distance >= 0.0 \
				and probe_distance <= blade.reach else "melee"
	low_ammo = is_low(gun, low_ammo_share)
	if gun != null:
		if gun.shots_fired != _shots:
			_kicked = minf(_kicked + kick, kick * 3.0)
			_shots = gun.shots_fired
		_kicked *= exp(-kick_settle * delta)
		var camera := controller.camera if controller != null and is_instance_valid(controller) else null
		var fov := camera.fov if camera != null else 75.0
		var want := clampf(spread_px(gun.current_spread_deg(), fov, get_viewport_rect().size.y) + _kicked,
				min_gap, max_gap)
		gap = want if gap <= 0.0 else lerpf(gap, want, 1.0 - exp(-follow * delta))
		if state == "reload":
			_ring = 1.0 - gun.reload_left() / maxf(gun.reload_time, 0.01)
		elif state == "charge":
			_ring = maxf(gun.charge_fraction(), gun.spin_fraction())
	_lock = move_toward(_lock, 1.0 if state == "hostile" else 0.0, delta * 8.0)
	var sighted := controller != null and is_instance_valid(controller) and controller.sighted
	_fade = move_toward(_fade, 0.0 if sighted else 1.0, delta * 10.0)
	modulate.a = _fade * _boot * _flicker() * GameSettings.crosshair_opacity
	queue_redraw()


func _read_settings() -> void:
	GameSettings.ensure_loaded()
	var colors := colors_now()
	systems = colors[0]
	key = colors[1]
	hostile = colors[2]
	scale_now = GameSettings.crosshair_size
	dot_only = GameSettings.crosshair_dot_only


## A worn, working helmet draws the mark: its boot sweeps the mark in, and
## its kind weights the blades.
func _read_helmet(delta: float) -> void:
	glitch_left = maxf(0.0, glitch_left - delta * 2.5)
	var worn := actor.visor != null and actor.visor.working()
	var display := glass if glass != null and is_instance_valid(glass) else null
	_boot = ease(float(display.get("boot")), 0.4) if worn and display != null else 1.0
	var weight: Array = HELMET_WEIGHT.get(actor.visor.mode if worn else "", [1.0, 1.0])
	_width_mult = weight[0]
	_length_mult = weight[1]


## How lit the mark is this frame: a hit shakes the display, and a plain,
## worn-out visor drops out for a moment every few seconds.
func _flicker() -> float:
	if actor.visor == null or not actor.visor.working():
		return 1.0
	var out := 1.0
	if glitch_left > 0.0:
		out = 1.0 - glitch_left * 0.7 * (0.5 + 0.5 * sin(_time * 90.0))
	if actor.visor.mode == "" and fposmod(_time, 5.3) < 0.07:
		out *= 0.25
	return out


## One ray along the aim, every `probe_interval`: how far what is under the
## mark is, and whether it is someone on the other side.
func _probe(delta: float) -> void:
	_probe_wait -= delta
	if _probe_wait > 0.0:
		return
	_probe_wait = probe_interval
	probe_distance = -1.0
	probe_hostile = false
	probe_friendly = false
	probe_blocked = false
	lock_target = null
	var blade := actor.get_active_weapon() as MeleeWeapon if actor.is_inside_tree() else null
	if not actor.is_inside_tree() or _gun == null and blade == null:
		return
	var from := actor.get_eye_position()
	var reach := blade.reach * 3.0 if blade != null else minf(maxf(_gun.max_range, _gun.falloff_end) * 1.5, 400.0)
	if _gun != null and _gun.heat_seek_cone > 0.0 and not Visor.peaceful(actor):
		lock_target = Gun.heat_target(actor, actor.get_aim_dir(), _gun.heat_seek_cone, _gun.heat_seek_range)
	# What a shot would strike: bodies on their hit zones (`HitBody`).
	var hit := Combat.sweep(actor, from, from + actor.get_aim_dir() * reach, actor)
	if _gun != null and _gun.projectile == "":
		var aim_at: Vector3 = hit.position if not hit.is_empty() else from + actor.get_aim_dir() * reach
		probe_blocked = not Gun.barrel_stop(actor, from, actor.get_aim_dir(), aim_at, _gun.is_aiming()).is_empty()
	if hit.is_empty():
		return
	probe_distance = from.distance_to(hit.position)
	var other := hit.get("collider") as Actor
	var alive := other != null and not other.is_dead
	probe_hostile = alive and not Visor.allied(actor, other) and not Visor.peaceful(actor)
	probe_friendly = alive and Visor.allied(actor, other) and not Visor.peaceful(actor)


func _draw() -> void:
	if state == "none":
		return
	var c := size * 0.5
	# The size setting and a booting helmet grow the shapes round the
	# middle; the g is divided back so the blades' tips stay on the spread.
	var grow := scale_now * lerpf(2.2, 1.0, _boot)
	draw_set_transform(c * (1.0 - grow), 0.0, Vector2(grow, grow))
	var g := gap * lerpf(2.2, 1.0, _boot) / grow
	var ink := systems
	match state:
		"hostile", "melee_reach":
			ink = hostile
		"far":
			ink = Color(systems, 0.35)
		"blocked":
			ink = Color(key, 0.7)
		"empty":
			ink = Color(hostile, 0.55)
		"friendly":
			ink = Color(systems, 0.3)
	# The centre: a small diamond, hollow while the gun cannot fire.
	var dot := dot_radius + (0.4 if style == "marksman" else 1.0)
	_diamond(c, dot, systems if state == "friendly" else ink, state == "empty" or state == "reload")
	if state == "dot" or dot_only:
		_draw_heat_lock(c)
		return
	if style == "melee":
		_draw_reach(c, ink)
		return
	if state == "reload" or state == "charge":
		_segments(c, reload_radius, _ring, systems if state == "reload" else key)
		return
	# Each shot flares the marks for a moment; the last rounds pulse amber.
	var flare := clampf(_kicked / kick, 0.0, 1.0)
	var blade := ink.lerp(Color.WHITE, 0.45 * flare)
	if low_ammo and state != "friendly":
		blade = blade.lerp(Color(key, blade.a), 0.6 + 0.4 * sin(_time * 12.0))
	# Out of range, each mark is broken in two: the shot will not carry.
	var far := state == "far" or state == "blocked"
	match style:
		"shotgun":
			_draw_pellet_ring(c, maxf(g, 9.0), blade, far)
		"launcher":
			_draw_launcher(c, g, blade, far)
		"marksman":
			for dir: Vector2 in [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				var tip := c + dir * g
				_blade(tip, tip + dir * tick_length * _length_mult * 0.8, 0.6, tick_width * _width_mult, blade, far)
		_:
			for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				var tip := c + dir * g
				_blade(tip, tip + dir * tick_length * _length_mult, 0.8, tick_width * _width_mult + 0.6, blade, far)
	# A friend under the mark: a bar through the middle says hold fire.
	if state == "friendly":
		_line(c - Vector2(g + tick_length * _length_mult, 0.0), c - Vector2(dot + 3.0, 0.0), systems, 1.5)
		_line(c + Vector2(dot + 3.0, 0.0), c + Vector2(g + tick_length * _length_mult, 0.0), systems, 1.5)
	# Someone to shoot: corner brackets close in round the mark.
	if state == "hostile":
		var at := g + tick_length * _length_mult * 0.5 + 6.0 * (1.0 - _lock)
		for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var k := c + corner * at
			var arm := 5.0
			_line(k - Vector2(corner.x * arm, 0.0), k, hostile, 1.5)
			_line(k, k - Vector2(0.0, corner.y * arm), hostile, 1.5)
	_draw_heat_lock(c)


## A shotgun's pellets land inside a ring: an octagon cut at every corner,
## its size the spread.
func _draw_pellet_ring(c: Vector2, radius: float, color: Color, far: bool) -> void:
	for i in 8:
		var a := c + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * radius
		var b := c + Vector2.from_angle(TAU * (i + 1.5) / 8.0) * radius
		if far and i % 2 == 1:
			continue
		_line(a.lerp(b, 0.18), a.lerp(b, 0.82), color, 1.6)


## A launcher's round is big and slow: brackets either side at the spread.
func _draw_launcher(c: Vector2, g: float, color: Color, far: bool) -> void:
	var out := g + 4.0
	var tall := 7.0
	for side: float in [-1.0, 1.0]:
		var x := c.x + side * out
		_line(Vector2(x, c.y - tall), Vector2(x, c.y + tall), color, 1.8)
		if not far:
			_line(Vector2(x, c.y - tall), Vector2(x - side * 4.0, c.y - tall), color, 1.8)
			_line(Vector2(x, c.y + tall), Vector2(x - side * 4.0, c.y + tall), color, 1.8)


## A heat seeker's lock: an amber diamond on whom the rocket would chase.
func _draw_heat_lock(c: Vector2) -> void:
	if lock_target == null or not is_instance_valid(lock_target):
		return
	var camera := controller.camera if controller != null and is_instance_valid(controller) else null
	var target := lock_target as Node3D
	if camera == null or target == null:
		return
	var actor_target := target as Actor
	var chest := target.global_position + Vector3(0.0, actor_target.body_height() * 0.6 if actor_target else 0.0, 0.0)
	if camera.is_position_behind(chest):
		return
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var at := camera.unproject_position(chest) - global_position
	var r := 12.0 + 2.0 * sin(_time * 9.0)
	var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0),
			at + Vector2(0, -r)])
	draw_polyline(pts, Color(OUTLINE, 0.5), 4.0, true)
	draw_polyline(pts, key, 2.0, true)
	_line(c.lerp(at, 0.15), c.lerp(at, 0.85), Color(key, 0.35), 1.0)


## A melee weapon: two marks either side that light red when an enemy is
## close enough to hit.
func _draw_reach(c: Vector2, color: Color) -> void:
	var near := state == "melee_reach"
	var out := 9.0 if near else 13.0
	var col := color if near else Color(systems, 0.55)
	for side: float in [-1.0, 1.0]:
		var tip := c + Vector2(side * out, 0.0)
		_line(tip + Vector2(side * 5.0, -5.0), tip, col, 1.8)
		_line(tip, tip + Vector2(side * 5.0, 5.0), col, 1.8)


## A blade from `tip` (thin) to `back` (wide), cut square at the back. `split`
## leaves a break in the middle.
func _blade(tip: Vector2, back: Vector2, w_tip: float, w_back: float, color: Color, split := false) -> void:
	var along := back - tip
	var side := Vector2(-along.y, along.x).normalized()
	var parts := [[0.0, 1.0]] if not split else [[0.0, 0.35], [0.6, 1.0]]
	for part: Array in parts:
		var a := tip + along * float(part[0])
		var b := tip + along * float(part[1])
		var wa := lerpf(w_tip, w_back, float(part[0])) * 0.5
		var wb := lerpf(w_tip, w_back, float(part[1])) * 0.5
		var shape := PackedVector2Array([a + side * wa, b + side * wb, b - side * wb, a - side * wa])
		var halo := PackedVector2Array([a + side * (wa + 1.0) - along.normalized(), b + side * (wb + 1.0)
				+ along.normalized(), b - side * (wb + 1.0) + along.normalized(), a - side * (wa + 1.0)
				- along.normalized()])
		draw_colored_polygon(halo, Color(OUTLINE, OUTLINE.a * color.a))
		draw_colored_polygon(shape, color)


func _diamond(c: Vector2, r: float, color: Color, hollow := false) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	var halo := PackedVector2Array([c + Vector2(0, -r - 1.2), c + Vector2(r + 1.2, 0), c + Vector2(0, r + 1.2),
			c + Vector2(-r - 1.2, 0)])
	draw_colored_polygon(halo, Color(OUTLINE, OUTLINE.a * color.a))
	if hollow:
		pts.append(pts[0])
		draw_polyline(pts, color, 1.0, true)
	else:
		draw_colored_polygon(pts, color)


## A ring of short segments that light one by one as `value` goes 0 to 1,
## the one filling now brightest.
func _segments(c: Vector2, radius: float, value: float, color: Color) -> void:
	var count := 8
	var gap_angle := 0.16
	var lit := clampf(value, 0.0, 1.0) * count
	for i in count:
		var from := -PI / 2.0 + TAU * i / count + gap_angle * 0.5
		var to := from + TAU / count - gap_angle
		var on := clampf(lit - i, 0.0, 1.0)
		var faint := Color(color, 0.18)
		draw_arc(c, radius, from, to, 6, Color(OUTLINE, 0.35), 3.5, true)
		draw_arc(c, radius, from, to, 6, faint.lerp(color, on), 2.0, true)


func _line(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var dir := (b - a).normalized()
	draw_line(a - dir, b + dir, Color(OUTLINE, OUTLINE.a * color.a), width + 2.0)
	draw_line(a, b, color, width)
