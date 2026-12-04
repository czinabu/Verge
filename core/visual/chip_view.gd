class_name ChipView
extends Node3D
## The ability chip as it is seen (view only; DESIGN.md section 4, "Gadgets"):
## made by `ActorSkin` for a body wearing a chip, and never on a headless
## server. Everything here follows the `Ability`'s signals, which fire on
## every machine that simulates the actor, so everyone sees the same thing,
## in first and third person alike.
##
## - The port: a sleeve on the outside of the left forearm, behind the
##   watch, with the chip seated in it (`assets/gear/chips`, built by
##   `tools/blender/chips.py`). The chip's symbol breathes in its colour
##   while it is ready, sits dim while it rests, flares as a press charges
##   it (`Ability.windup`) and flashes as it fires.
## - Phase Step: the body left behind as a see-through afterimage that
##   breaks up into specks, streaks of light along the way and a ripple
##   where it lands.
## - Kinetic Barrier: a shell of hex cells round the body that rings where
##   it is struck, cracks as it wears and breaks apart at its end.
## - Shock Pulse: rings out over the ground, a flash, dust, and arcs that
##   jump to every body it reached.
## - Sounds: the charge, each chip's own firing, the shell's hits and break
##   (`make_chip_sounds.py`), and a soft chime when the chip is ready again,
##   for its wearer only.
##
## Cost: the port is two small meshes on the arm with no shadow, drawn only
## close by (`port_range`); a light shows only while a chip charges or
## fires. Each effect is a handful of draws for under a second; the shell
## is one mesh while the barrier holds.

## Each chip's colour (its `Ability.effect`).
const COLORS := {"blink": Color(0.62, 0.32, 1.0), "barrier": Color(1.0, 0.62, 0.12), "pulse": Color(0.2, 0.85, 1.0)}
const MODEL_DIR := "res://assets/gear/chips/"
## Where a seated chip's middle sits in the port (`tools/blender/chips.py` `SEAT`).
const SEAT := Vector3(0.0, 0.0105, 0.004)

## Where the port sits: this share of the way down the forearm toward the
## wrist, this far out from the bone, turned this far round it (radians).
var port_along := 0.62
var port_out := 0.062
var port_roll := 0.0
## The port and chip are drawn this much larger than life, so they read
## on the arm.
var port_scale := 1.4
## How far off (m) the port is drawn at all.
var port_range := 30.0
## Barrier: the shell's radius (m) and where its middle sits over the feet.
var shell_radius := 1.05
var shell_height := 1.0
## Phase Step: seconds the afterimage takes to break up.
var ghost_life := 0.7
## Shock Pulse: how many arcs at most, and how long they crackle.
var most_arcs := 6
var arc_life := 0.32

var actor: Actor
## The body's `ActorSkin` (no class name: reached by its methods).
var skin: Node3D

static var _meshes := {}
static var _shell_shader: Shader
static var _ghost_shader: Shader
## Bodies with a shell up, for rounds struck on clients (`struck`).
static var _shelled: Array = []

var _attach: BoneAttachment3D
var _port: MeshInstance3D
var _chip: MeshInstance3D
var _chip_id := ""
var _glow: StandardMaterial3D
var _trim: StandardMaterial3D
var _light: OmniLight3D
var _flare := 0.0
var _clock := 0.0
var _shell: MeshInstance3D
var _shell_mat: ShaderMaterial
var _hits: Array[Vector4] = []
var _last_hit := Vector4(0, 0, 0, -100.0)
var _breaking := -1.0


func setup(p_actor: Actor, p_skin: Node3D) -> void:
	actor = p_actor
	skin = p_skin
	var ability := actor.ability
	ability.charging.connect(_on_charging)
	ability.activated.connect(_on_fired)
	ability.called_off.connect(_on_called_off)
	ability.blinked.connect(_on_blinked)
	ability.pulsed.connect(_on_pulsed)
	ability.shielded.connect(_on_shielded)
	ability.recharged.connect(_on_recharged)


func _exit_tree() -> void:
	_shelled.erase(self)


static func color_of(effect: String) -> Color:
	return COLORS.get(effect, Color(0.35, 0.95, 1.0))


## A round struck a body at `at` (`ShotFx`, which every machine draws): if
## it is inside a shell, the shell rings there. On a client this is how
## the shell learns it was hit; where hits are dealt `Ability.shielded`
## says so too, and the two are told apart by `_ring`.
static func struck(at: Vector3) -> void:
	for view: Variant in _shelled:
		if not is_instance_valid(view):
			continue
		var chip := view as ChipView
		if chip._shell != null and chip._shell.global_position.distance_to(at) < chip.shell_radius * 1.3:
			chip._ring(at)


## Per pose of the body (`ActorSkin._update`).
func step(delta: float) -> void:
	_clock = fmod(_clock + delta, 1000.0)
	var ability := actor.ability
	if not ability.enabled:
		if _attach != null:
			_attach.visible = false
		_end_shell(false)
		return
	if ability.item_id != _chip_id:
		_build(ability.item_id)
	if _attach == null:
		return
	var shown := not bool(skin.get("far")) and not actor.is_dead
	_attach.visible = shown
	var color := color_of(ability.effect)
	_flare = maxf(0.0, _flare - delta * 3.0)
	var level: float
	if ability.is_winding():
		level = lerpf(2.0, 9.0, ability.charge())
	elif _flare > 0.0:
		level = 9.0 * _flare + 1.0
	elif ability.is_ready():
		level = 1.6 + 0.7 * sin(_clock * 3.2)
	else:
		# Resting: dim, warming back up as it nears ready.
		var back := 1.0 - ability.cooldown_left / maxf(ability.cooldown, 0.01)
		level = 0.12 + 0.6 * back * back
	_glow.emission = color
	_glow.emission_energy_multiplier = level
	_trim.emission = color
	_trim.emission_energy_multiplier = level * 0.6
	var lit := clampf((level - 2.0) * 0.05, 0.0, 0.35)
	_light.light_color = color
	_light.light_energy = lit
	_light.visible = shown and lit > 0.01
	if actor.body_mesh:
		for mi: MeshInstance3D in [_port, _chip]:
			mi.layers = actor.body_mesh.layers
	_step_shell(delta)


## True while something here still needs the body drawn for real
## (`ActorSkin.can_go_far`).
func busy() -> bool:
	return actor.ability.is_winding() or _shell != null or _flare > 0.0


func _build(item_id: String) -> void:
	_chip_id = item_id
	var skeleton := _skeleton()
	if skeleton == null or skeleton.find_bone("LowerArm.L") < 0:
		return
	if _attach == null:
		_attach = BoneAttachment3D.new()
		_attach.name = "ChipPort"
		_attach.bone_name = "LowerArm.L"
		skeleton.add_child(_attach)
		_glow = _lit_material()
		_trim = _lit_material()
		var holder := Node3D.new()
		holder.name = "Holder"
		_attach.add_child(holder)
		_port = _mesh_instance("chip_port")
		holder.add_child(_port)
		_chip = _mesh_instance(item_id)
		_chip.position = SEAT
		holder.add_child(_chip)
		_light = OmniLight3D.new()
		_light.omni_range = 0.6
		_light.shadow_enabled = false
		_light.position = Vector3(0, 0.04, 0.02)
		holder.add_child(_light)
		_place(skeleton, holder)
	else:
		_chip.mesh = _mesh(item_id)
	_dress(_port)
	_dress(_chip)


## Puts the port on the outside of the forearm (model +Y out of the arm,
## its mouth toward the elbow), undoing the skeleton's import scale.
func _place(skeleton: Skeleton3D, holder: Node3D) -> void:
	var s := skeleton.global_basis.get_scale()
	var unscale := Basis.from_scale(Vector3(1.0 / maxf(s.x, 0.001), 1.0 / maxf(s.y, 0.001), 1.0 / maxf(s.z, 0.001)))
	var wrist := skeleton.find_bone("Wrist.L")
	var length := skeleton.get_bone_rest(wrist).origin.length() if wrist >= 0 else 0.25 / maxf(s.x, 0.001)
	var turn := Basis(Vector3.UP, port_roll)
	var out := turn * Vector3.RIGHT
	# Model axes in the bone's frame: X along -Z, Y out (+X), Z toward the elbow (-Y).
	var basis := turn * Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0))
	holder.transform = Transform3D(unscale * basis * port_scale, Vector3(0, length * port_along, 0) + out * port_out / maxf(s.x, 0.001))
	for mi: MeshInstance3D in [_port, _chip]:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = port_range


func _skeleton() -> Skeleton3D:
	return skin.find_child("*Skeleton*", true, false) as Skeleton3D


static func _mesh(piece: String) -> Mesh:
	if _meshes.has(piece):
		return _meshes[piece]
	var mesh: Mesh = null
	var path := MODEL_DIR + piece + ".glb"
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			var root := scene.instantiate()
			var found := root.find_children("*", "MeshInstance3D", true, false)
			if not found.is_empty():
				mesh = (found[0] as MeshInstance3D).mesh
			root.free()
	_meshes[piece] = mesh
	return mesh


func _mesh_instance(piece: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = piece
	mi.mesh = _mesh(piece)
	return mi


## The model's lit parts ("Glow", "Trim") take this body's materials, so
## they can be lit in the chip's colour.
func _dress(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for i in mi.mesh.get_surface_count():
		var named := mi.mesh.surface_get_material(i)
		var called := named.resource_name if named != null else ""
		if called.begins_with("Glow"):
			mi.set_surface_override_material(i, _glow)
		elif called.begins_with("Trim"):
			mi.set_surface_override_material(i, _trim)


static func _lit_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.05, 0.05)
	mat.emission_enabled = true
	return mat


func _world() -> Node:
	return actor.get_parent()


func _heard_at() -> Variant:
	return null if actor.is_player else actor.global_position


# --------------------------------------------------------------------------
# The press: charge, fire, called off, ready again
# --------------------------------------------------------------------------

func _on_charging(effect: String) -> void:
	var pitch: float = {"blink": 1.25, "barrier": 0.9, "pulse": 0.75}.get(effect, 1.0)
	Sfx.play("chip_charge", _heard_at(), -6.0, 30.0, Sfx.UNIT_SIZE, pitch)


func _on_fired(effect: String) -> void:
	_flare = 1.0
	match effect:
		"blink":
			Sfx.play("chip_blink", _heard_at(), 0.0, 50.0)
		"barrier":
			Sfx.play("chip_barrier", _heard_at(), -2.0, 40.0)
			_start_shell()
		"pulse":
			Sfx.play("chip_pulse", _heard_at(), 2.0, 70.0)


func _on_called_off() -> void:
	if _attach != null and _attach.is_inside_tree():
		Fx.sparks(_world(), _port.global_position, Vector3.UP, 5)


func _on_recharged() -> void:
	if actor.is_player and not actor.is_dead:
		Sfx.play("chip_ready", null, -10.0)


# --------------------------------------------------------------------------
# Phase Step
# --------------------------------------------------------------------------

func _on_blinked(from: Vector3, to: Vector3) -> void:
	var world := _world()
	if world == null or not is_inside_tree():
		return
	var color := color_of("blink")
	_afterimage(world, from - to, color)
	_streaks(world, from, to, color)
	_motes(world, from, (from - to).normalized(), color)
	Fx.ring(world, to + Vector3(0, 0.05, 0), 0.8, color, 0.45)
	Fx.ring(world, to + Vector3(0, 0.05, 0), 1.3, color, 0.6)


## The body as it stood where it left, see-through, breaking up: the
## body's one-piece shadow copy (`ActorSkin.shadow_copy`) on a frozen copy
## of its skeleton, `offset` back from where the body is now. Also Time
## Rewind's ghost (`RelicView`), which moves the returned root along the
## way back; it frees itself after `life` seconds.
static func afterimage(p_skin: Node3D, world: Node, offset: Vector3, color: Color, life: float) -> Node3D:
	var source := p_skin.call("shadow_copy") as MeshInstance3D
	var skeleton := p_skin.find_child("*Skeleton*", true, false) as Skeleton3D
	if source == null or skeleton == null or source.mesh == null:
		return null
	if _ghost_shader == null:
		_ghost_shader = load("res://assets/shaders/chip_ghost.gdshader") as Shader
	var root := Node3D.new()
	root.name = "PhaseGhost"
	world.add_child(root)
	var frozen := Skeleton3D.new()
	for i in skeleton.get_bone_count():
		frozen.add_bone(skeleton.get_bone_name(i))
	for i in skeleton.get_bone_count():
		frozen.set_bone_parent(i, skeleton.get_bone_parent(i))
		frozen.set_bone_rest(i, skeleton.get_bone_rest(i))
		frozen.set_bone_pose(i, skeleton.get_bone_pose(i))
	root.add_child(frozen)
	frozen.global_transform = Transform3D(skeleton.global_basis, skeleton.global_position + offset)
	var ghost := MeshInstance3D.new()
	ghost.mesh = source.mesh
	ghost.skin = source.skin
	frozen.add_child(ghost)
	ghost.skeleton = ghost.get_path_to(frozen)
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.layers = source.layers
	var mat := ShaderMaterial.new()
	mat.shader = _ghost_shader
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("height", 1.8 / maxf(skeleton.global_basis.get_scale().y, 0.001))
	ghost.material_override = mat
	var tween := root.create_tween()
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.0, life)
	tween.tween_callback(root.queue_free)
	return root


func _afterimage(world: Node, offset: Vector3, color: Color) -> void:
	afterimage(skin, world, offset, color, ghost_life)


## Thin streaks of light from where the body left to where it landed.
func _streaks(world: Node, from: Vector3, to: Vector3, color: Color) -> void:
	var length := from.distance_to(to)
	if length < 0.3:
		return
	var root := Node3D.new()
	root.name = "PhaseStreaks"
	world.add_child(root)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.lightened(0.4), 0.9)
	var dir := (to - from) / length
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	for h: float in [0.35, 0.75, 1.05, 1.3, 1.55]:
		var lean := side * randf_range(-0.18, 0.18)
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.018, 0.018, length * randf_range(0.75, 1.0))
		var bar := MeshInstance3D.new()
		bar.mesh = mesh
		bar.material_override = mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bar)
		var a := from + Vector3(0, h, 0) + lean
		var b := to + Vector3(0, h, 0) + lean * 0.4
		bar.look_at_from_position((a + b) * 0.5, b, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var tween := root.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.tween_callback(root.queue_free)


## Specks blown off the afterimage, drifting back the way the body came.
func _motes(world: Node, at: Vector3, back: Vector3, color: Color) -> void:
	var motes := CPUParticles3D.new()
	motes.name = "PhaseMotes"
	world.add_child(motes)
	motes.global_position = at + Vector3(0, 0.95, 0)
	motes.one_shot = true
	motes.amount = 36
	motes.lifetime = 0.8
	motes.explosiveness = 0.85
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(0.22, 0.85, 0.22)
	motes.direction = back if back.length() > 0.01 else Vector3.UP
	motes.spread = 45.0
	motes.initial_velocity_min = 0.4
	motes.initial_velocity_max = 1.6
	motes.gravity = Vector3(0, 0.5, 0)
	motes.scale_amount_min = 0.6
	motes.scale_amount_max = 1.4
	var ramp := Curve.new()
	ramp.add_point(Vector2(0, 1))
	ramp.add_point(Vector2(1, 0))
	motes.scale_amount_curve = ramp
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.03
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color.lightened(0.3)
	mesh.material = mat
	motes.mesh = mesh
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.emitting = true
	motes.get_tree().create_timer(1.2).timeout.connect(motes.queue_free)


# --------------------------------------------------------------------------
# Kinetic Barrier
# --------------------------------------------------------------------------

func _start_shell() -> void:
	_end_shell(false)
	var mesh := _mesh("chip_shell")
	if mesh == null:
		return
	if _shell_shader == null:
		_shell_shader = load("res://assets/shaders/chip_shell.gdshader") as Shader
	_shell_mat = ShaderMaterial.new()
	_shell_mat.shader = _shell_shader
	_shell_mat.set_shader_parameter("tint", color_of("barrier"))
	_shell_mat.set_shader_parameter("strength", 0.0)
	_hits = [Vector4(0, 1, 0, -1), Vector4(0, 1, 0, -1), Vector4(0, 1, 0, -1), Vector4(0, 1, 0, -1)]
	_shell_mat.set_shader_parameter("hits", PackedVector4Array(_hits))
	_shell = MeshInstance3D.new()
	_shell.name = "BarrierShell"
	_shell.mesh = mesh
	_shell.material_override = _shell_mat
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Not hidden by a cloak: the shell is what others must see.
	_shell.set_meta("uncloaked", true)
	add_child(_shell)
	_shell.top_level = true
	_breaking = -1.0
	_shell_scale(0.7)
	_follow()
	var tween := _shell.create_tween()
	tween.tween_method(_shell_scale, 0.7, 1.0, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.parallel().tween_method(func(v: float) -> void: _shell_mat.set_shader_parameter("strength", v), 0.0, 1.0, 0.12)
	if self not in _shelled:
		_shelled.append(self)


func _shell_scale(share: float) -> void:
	if _shell != null:
		_shell.scale = Vector3.ONE * shell_radius * share


func _follow() -> void:
	_shell.global_position = actor.global_position + Vector3(0, shell_height, 0)


func _step_shell(delta: float) -> void:
	if _shell == null:
		return
	_follow()
	var ability := actor.ability
	for i in _hits.size():
		if _hits[i].w >= 0.0:
			_hits[i].w += delta
	_shell_mat.set_shader_parameter("hits", PackedVector4Array(_hits))
	if _breaking >= 0.0:
		_breaking += delta
		_shell_mat.set_shader_parameter("shatter", clampf(_breaking / 0.35, 0.0, 1.0))
		_shell_mat.set_shader_parameter("strength", clampf(1.4 - _breaking / 0.35, 0.0, 1.4))
		if _breaking > 0.4:
			_end_shell(false)
		return
	if ability.effect == "barrier" and ability.is_active():
		_shell_mat.set_shader_parameter("cracks", 1.0 - ability.active_left / maxf(ability.duration, 0.01))
		return
	_end_shell(true)


## Takes the shell down: breaking apart (its end) or at once.
func _end_shell(breaking: bool) -> void:
	if _shell == null:
		return
	if breaking and _breaking < 0.0 and not actor.is_dead and is_inside_tree():
		_breaking = 0.0
		Sfx.play("chip_barrier_break", _heard_at(), -3.0, 40.0)
		Fx.debris(_world(), _shell.global_position, Vector3.UP, 14, color_of("barrier"))
		return
	_shell.queue_free()
	_shell = null
	_shell_mat = null
	_breaking = -1.0
	_shelled.erase(self)


func _on_shielded(at: Vector3) -> void:
	_ring(at)


## The shell rings where a hit at `at` struck it (once, however many
## machines' worth of word of it arrive).
func _ring(at: Vector3) -> void:
	if _shell == null or _breaking >= 0.0:
		return
	if Vector3(_last_hit.x, _last_hit.y, _last_hit.z).distance_to(at) < 0.3 and _clock - _last_hit.w < 0.08 \
			and _clock >= _last_hit.w:
		return
	_last_hit = Vector4(at.x, at.y, at.z, _clock)
	var dir := at - _shell.global_position
	if dir.length() < 0.01:
		dir = Vector3.UP
	dir = dir.normalized()
	# The oldest of the four takes the new hit.
	var oldest := 0
	for i in _hits.size():
		if _hits[i].w < 0.0:
			oldest = i
			break
		if _hits[i].w > _hits[oldest].w:
			oldest = i
	_hits[oldest] = Vector4(dir.x, dir.y, dir.z, 0.0)
	Sfx.play("chip_barrier_hit", at, -4.0, 30.0)


# --------------------------------------------------------------------------
# Shock Pulse
# --------------------------------------------------------------------------

func _on_pulsed(reached: PackedVector3Array) -> void:
	var world := _world()
	if world == null or not is_inside_tree():
		return
	var color := color_of("pulse")
	var at := actor.global_position
	var radius := actor.ability.pulse_radius
	# Mixed, not added, so the wave shows on snow and sand as well as night.
	Fx.ring(world, at + Vector3(0, 0.06, 0), radius, color, 0.6, false)
	Fx.ring(world, at + Vector3(0, 0.08, 0), radius * 0.92, color.lightened(0.5), 0.5)
	Fx.ring(world, at + Vector3(0, 0.04, 0), radius * 0.5, color.lightened(0.6), 0.4, false)
	Fx.burst(world, at + Vector3(0, 0.4, 0), 0.7, color)
	for i in 8:
		var a := TAU * (float(i) + randf() * 0.5) / 8.0
		Fx.dust(world, at + Vector3(cos(a), 0.1, sin(a)) * radius * 0.7, 0.9, Color(0.55, 0.55, 0.58, 0.5))
	var count := 0
	for target in reached:
		if count >= most_arcs:
			break
		count += 1
		var arc := Arc.new()
		arc.from = at + Vector3(0, 1.1, 0)
		arc.to = target + Vector3(0, 1.0, 0)
		arc.life = arc_life
		arc.color = color
		world.add_child(arc)


## One crackling arc from the pulse to a body it reached: a jagged ribbon
## of light, drawn again in a new shape every few hundredths of a second,
## gone in a third of a second.
class Arc:
	extends MeshInstance3D

	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var life := 0.3
	var color := Color.WHITE
	var _age := 0.0
	var _next := 0.0
	var _mat: StandardMaterial3D
	var _mesh := ImmediateMesh.new()

	func _ready() -> void:
		name = "PulseArc"
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh = _mesh
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.albedo_color = color.lightened(0.5)
		material_override = _mat
		top_level = true
		global_transform = Transform3D.IDENTITY
		_draw()

	func _process(delta: float) -> void:
		_age += delta
		if _age >= life:
			queue_free()
			return
		_mat.albedo_color.a = 1.0 - _age / life
		_next -= delta
		if _next <= 0.0:
			_draw()

	func _draw() -> void:
		_next = 0.06
		_mesh.clear_surfaces()
		var length := from.distance_to(to)
		if length < 0.05:
			return
		var steps := clampi(int(length / 0.45), 4, 14)
		var dir := (to - from) / length
		var side := dir.cross(Vector3.UP)
		if side.length() < 0.01:
			side = Vector3.RIGHT
		side = side.normalized()
		var up := side.cross(dir).normalized()
		var points: Array[Vector3] = []
		for i in steps + 1:
			var t := float(i) / float(steps)
			var jag := sin(t * PI) * 0.22
			points.append(from.lerp(to, t) + side * randf_range(-jag, jag) + up * randf_range(-jag, jag))
		# Two crossed ribbons, so it reads from any side.
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for across: Vector3 in [side, up]:
			var w := across * 0.04
			for i in steps:
				var a := points[i]
				var b := points[i + 1]
				_mesh.surface_add_vertex(a - w)
				_mesh.surface_add_vertex(a + w)
				_mesh.surface_add_vertex(b + w)
				_mesh.surface_add_vertex(a - w)
				_mesh.surface_add_vertex(b + w)
				_mesh.surface_add_vertex(b - w)
		_mesh.surface_end()
