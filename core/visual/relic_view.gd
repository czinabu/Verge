class_name RelicView
extends Node3D
## The artifact as it is seen (view only; DESIGN.md section 6): made by
## `ActorSkin` for a body with an artifact attuned, and never on a headless
## server. Everything here follows the `Artifact`'s signals and state, which
## run on every machine that simulates the actor, so everyone sees the same
## thing, in first and third person alike.
##
## - The relic (`assets/gear/relics`, built by `tools/blender/relics.py`)
##   rides on the left hip. Used, the left hand brings it up in front of the
##   eyes palm up (`ActionPose.relic`, `WeaponArm.relic_from_eyes`) and it
##   opens as it is raised (`Artifact.windup`): the watch's lid, the
##   crystal's slats, the cell's cap and fins, the seed's petals. Its lit
##   parts breathe in its colour while it is ready, sit dim while it rests,
##   brighten as it opens and flash as it goes off.
## - Time Rewind: your ghost runs back along the way you came, with echoes
##   left behind it, and the trail glows where it went (`Fx.rewind_trail`).
##   Your own view ripples (`PlayerController.rewind_ripple_fov`).
## - Phase Cloak: a shimmer as it goes on and off; the body is drawn as a
##   heat haze (`ActorSkin.cloak_material`) that flickers when it moves fast
##   or is hit.
## - Overclock Core: the rig glows white-blue and its flame burns blue while
##   it runs; burning out throws sparks and smoke and sputters.
## - Static Bloom: a dome of static swells out to its reach, arcs jump to
##   every rig it shut off, and those rigs spit sparks while they are dead.
## - Sounds: the relic opening, each one's own going off, the cloak ending,
##   the burnout (`make_relic_sounds.py`), and a soft bell when it is ready
##   again, for its wearer only.
##
## Cost: the relic is a handful of small meshes with no shadow, drawn only
## close by (`relic_range`); a light shows only while it is raised. Each
## effect is a few draws for under a second; the overclock's glow is one
## light and a trickle of sparks while it runs.

## Each relic's colour (its `Artifact.effect`).
const COLORS := {"rewind": Color(1.0, 0.72, 0.28), "cloak": Color(0.62, 0.86, 1.0),
		"overclock": Color(0.32, 0.62, 1.0), "bloom": Color(0.55, 1.0, 0.62)}
const MODEL_DIR := "res://assets/gear/relics/"

## Where the relic rides on the hip (actor frame, from the hips' rest), and
## where it sits in the raised hand (the hand bone's frame: out of the palm,
## along the fingers).
var belt_offset := Vector3(-0.15, -0.03, -0.08)
var palm_out := 0.05
var palm_along := 0.06
## The relic is drawn this much larger than life, so it reads in the hand.
var relic_scale := 1.2
## How far up the hand must be before the relic leaves the hip for it.
var hand_at := 0.3
## How far off (m) the relic is drawn at all.
var relic_range := 30.0
## Time Rewind: how long the ghost takes to run back, and its echoes.
var rewind_ghost_time := 0.45
var rewind_echoes := 3
## Static Bloom: how long the dome swells, how many arcs at most, and how
## often a dead rig spits sparks.
var dome_time := 0.4
var most_arcs := 6
var sputter_every := 0.3
## Overclock: sparks a second off the glowing rig while it runs.
var overclock_sparks := 14

var actor: Actor
## The body's `ActorSkin` (no class name: reached by its methods).
var skin: Node3D

static var _scenes := {}
static var _dome_shader: Shader
static var _blue_flame: StandardMaterial3D

var _relic_id := ""
var _belt: BoneAttachment3D
var _hand: BoneAttachment3D
var _holder: Node3D
var _model: Node3D
## Moving parts: [node, rest transform, kind, axis, amount].
var _parts: Array = []
var _glow: StandardMaterial3D
var _trim: StandardMaterial3D
var _light: OmniLight3D
var _open := 0.0
var _spin := 0.0
var _flare := 0.0
var _clock := 0.0
var _in_hand := false
## Overclock: the rig's blue light and sparks, and the flames turned blue.
var _overclock_glow: Node3D
var _blued: Array = []
## Bloom: bodies whose rigs are dead, and how long they stay so.
var _sputtering: Array = []
var _sputter_left := 0.0
var _sputter_next := 0.0


func setup(p_actor: Actor, p_skin: Node3D) -> void:
	actor = p_actor
	skin = p_skin
	var relic := actor.artifact
	relic.charging.connect(_on_charging)
	relic.called_off.connect(_on_called_off)
	relic.used.connect(_on_used)
	relic.rewound.connect(_on_rewound)
	relic.bloomed.connect(_on_bloomed)
	relic.ended.connect(_on_ended)
	relic.recharged.connect(_on_recharged)


static func color_of(effect: String) -> Color:
	return COLORS.get(effect, Color(0.8, 0.9, 1.0))


## The relic model for artifact `item_id` ("artifact_cloak" is "relic_cloak").
static func model_path(item_id: String) -> String:
	return MODEL_DIR + "relic_" + item_id.trim_prefix("artifact_") + ".glb"


## Per pose of the body (`ActorSkin._update`).
func step(delta: float) -> void:
	_clock = fmod(_clock + delta, 1000.0)
	var relic := actor.artifact
	if not relic.enabled:
		if _holder != null:
			_holder.visible = false
		_stop_overclock()
		return
	if relic.item_id != _relic_id:
		_build(relic.item_id)
	_step_sputter(delta)
	if _overclock_glow != null and not (relic.effect == "overclock" and relic.is_active()):
		_stop_overclock()
	if _holder == null:
		return
	var shown := not bool(skin.get("far")) and not actor.is_dead
	_holder.visible = shown
	if not shown:
		return
	var raised := ActionPose.of(actor).relic
	_carry(raised >= hand_at)
	# Open as it comes up while raised, kept open while it is up, shut as it goes down.
	var open_wanted := 0.0
	if relic.is_winding():
		open_wanted = smoothstep(0.15, 0.9, relic.charge())
	elif raised > 0.05 and _flare > 0.0 or raised > 0.6:
		open_wanted = 1.0
	_open = move_toward(_open, open_wanted, delta * (6.0 if open_wanted > _open else 3.0))
	_spin += delta * _open * (-9.0 if relic.effect == "rewind" else 3.0)
	_pose_parts()
	var color := color_of(relic.effect)
	_flare = maxf(0.0, _flare - delta * 2.5)
	var level: float
	if relic.is_winding():
		level = lerpf(1.5, 7.0, relic.charge())
	elif _flare > 0.0:
		level = 8.0 * _flare + 1.0
	elif relic.is_active():
		level = 2.4 + 0.8 * sin(_clock * 6.0)
	elif relic.is_ready():
		level = 1.1 + 0.5 * sin(_clock * 2.4)
	elif relic.is_spent():
		level = 0.04
	else:
		var back := 1.0 - relic.cooldown_left / maxf(relic.cooldown, 0.01)
		level = 0.1 + 0.5 * back * back
	_glow.emission = color
	_glow.emission_energy_multiplier = level
	_trim.emission = color
	_trim.emission_energy_multiplier = level * 0.5
	var lit := clampf((level - 1.5) * 0.08, 0.0, 0.6) if _in_hand else 0.0
	_light.light_color = color
	_light.light_energy = lit
	_light.visible = lit > 0.01
	if actor.body_mesh:
		for mi: MeshInstance3D in _meshes():
			mi.layers = actor.body_mesh.layers


## True while something here still needs the body drawn for real
## (`ActorSkin.can_go_far`).
func busy() -> bool:
	return actor.artifact.is_winding() or _in_hand or _flare > 0.0 or _overclock_glow != null


func _skeleton() -> Skeleton3D:
	return skin.find_child("*Skeleton*", true, false) as Skeleton3D


func _build(item_id: String) -> void:
	_relic_id = item_id
	if _model != null:
		_model.queue_free()
		_model = null
	_parts.clear()
	var skeleton := _skeleton()
	if skeleton == null or skeleton.find_bone("Hips") < 0 or skeleton.find_bone("Wrist.L") < 0:
		return
	var scene := _scene(model_path(item_id))
	if scene == null:
		return
	if _holder == null:
		_belt = BoneAttachment3D.new()
		_belt.name = "RelicBelt"
		_belt.bone_name = "Hips"
		skeleton.add_child(_belt)
		_hand = BoneAttachment3D.new()
		_hand.name = "RelicHand"
		_hand.bone_name = "Wrist.L"
		skeleton.add_child(_hand)
		_holder = Node3D.new()
		_holder.name = "Relic"
		_belt.add_child(_holder)
		_glow = _lit_material()
		_trim = _lit_material()
		_light = OmniLight3D.new()
		_light.omni_range = 0.9
		_light.shadow_enabled = false
		_light.position = Vector3(0, 0.05, 0)
		_light.visible = false
		_holder.add_child(_light)
		_in_hand = true
		_carry(false)
	_model = scene.instantiate() as Node3D
	_holder.add_child(_model)
	for node in _model.find_children("*", "", true, false):
		var bits := String(node.name).split("_")
		if bits.size() >= 2 and bits[0] in ["hinge", "slide", "spin"] and node is Node3D:
			var axis: Vector3 = {"x": Vector3.RIGHT, "y": Vector3.UP, "z": Vector3.BACK}.get(bits[1], Vector3.UP)
			var amount := 0.0
			if bits[0] != "spin" and bits.size() >= 3:
				amount = bits[2].replace("n", "-").to_float()
			_parts.append([node, (node as Node3D).transform, bits[0], axis, amount])
	for mi: MeshInstance3D in _meshes():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = relic_range
		_dress(mi)
	_open = 0.0
	_pose_parts()


func _meshes() -> Array:
	return _model.find_children("*", "MeshInstance3D", true, false) if _model != null else []


static func _scene(path: String) -> PackedScene:
	if _scenes.has(path):
		return _scenes[path]
	var scene: PackedScene = null
	if ResourceLoader.exists(path):
		scene = load(path) as PackedScene
	_scenes[path] = scene
	return scene


## The relic on the hip or in the raised hand, undoing the skeleton's scale.
func _carry(in_hand: bool) -> void:
	if in_hand == _in_hand or _holder == null:
		return
	_in_hand = in_hand
	var skeleton := _skeleton()
	if skeleton == null:
		return
	var s := skeleton.global_basis.get_scale()
	var unscale := Basis.from_scale(Vector3(1.0 / maxf(s.x, 0.001), 1.0 / maxf(s.y, 0.001), 1.0 / maxf(s.z, 0.001)))
	var target := _hand if in_hand else _belt
	if _holder.get_parent() != target:
		_holder.reparent(target, false)
	if in_hand:
		# The hand's frame: +X out of the back of the wrist (the watch's
		# face), so the palm is -X; +Y along the fingers. The flat watch
		# lies on the palm, its face out of it to the eyes and its crown
		# (+Z) toward the wrist; a standing relic stands along the fingers,
		# its front (+Z) out of the palm to the eyes.
		var basis := Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0)) if actor.artifact.effect == "rewind" \
				else Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
		_holder.transform = Transform3D(unscale * basis * relic_scale,
				unscale * (Vector3(-palm_out, palm_along, 0)))
	else:
		# Hung on the hip (the actor's -X is its left): a flat relic (the
		# watch) on its edge, its face out and its crown up; a standing one
		# upright.
		var hips := skeleton.find_bone("Hips")
		var to_actor := actor.global_transform.affine_inverse()
		var bone_at := to_actor * skeleton.global_transform * skeleton.get_bone_global_rest(hips)
		var hang := Basis(Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)) if actor.artifact.effect == "rewind" \
				else Basis.IDENTITY
		var want := Transform3D(hang * relic_scale * 0.85, bone_at.origin + belt_offset)
		_holder.transform = bone_at.affine_inverse() * want


## Opens the moving parts by `_open` and turns the spinning ones.
func _pose_parts() -> void:
	var share := ease(_open, -1.8)
	for part: Array in _parts:
		var node: Variant = part[0]
		if not is_instance_valid(node):
			continue
		var rest: Transform3D = part[1]
		var axis: Vector3 = part[3]
		match part[2]:
			"hinge":
				(node as Node3D).transform = Transform3D(rest.basis * Basis(axis, deg_to_rad(float(part[4])) * share), rest.origin)
			"slide":
				(node as Node3D).transform = Transform3D(rest.basis, rest.origin + rest.basis * axis * float(part[4]) / 1000.0 * share)
			"spin":
				(node as Node3D).transform = Transform3D(rest.basis * Basis(axis, _spin), rest.origin)


## The model's lit parts ("Glow", "Trim") take this body's materials, so
## they can be lit in the relic's colour.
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


## Where the relic is now in the world, or the chest when there is none.
func _relic_at() -> Vector3:
	if _holder != null and _holder.is_inside_tree():
		return _holder.global_position
	return actor.global_position + Vector3(0, 1.3, 0)


# --------------------------------------------------------------------------
# Raised, gone off, called off, ready again
# --------------------------------------------------------------------------

func _on_charging(effect: String) -> void:
	var pitch: float = {"rewind": 1.15, "cloak": 1.0, "overclock": 0.85, "bloom": 0.75}.get(effect, 1.0)
	Sfx.play("relic_open", _heard_at(), -5.0, 30.0, Sfx.UNIT_SIZE, pitch)


func _on_called_off() -> void:
	if is_inside_tree() and _world() != null:
		Fx.sparks(_world(), _relic_at(), Vector3.UP, 5)


func _on_recharged() -> void:
	if actor.is_player and not actor.is_dead:
		Sfx.play("relic_ready", null, -11.0)


func _on_used(effect: String) -> void:
	_flare = 1.0
	var world := _world()
	if world == null or not is_inside_tree():
		return
	var color := color_of(effect)
	match effect:
		"cloak":
			Sfx.play("relic_cloak_on", _heard_at(), -2.0, 35.0)
			_shimmer(world, color)
		"overclock":
			Sfx.play("relic_overclock", _heard_at(), 0.0, 50.0)
			Fx.burst(world, _relic_at(), 0.4, color)
			_start_overclock()
		"rewind":
			Sfx.play("relic_rewind", _heard_at(), 0.0, 50.0)
		"bloom":
			Sfx.play("relic_bloom", _heard_at(), 3.0, 70.0)


func _on_ended(effect: String) -> void:
	var world := _world()
	if world == null or not is_inside_tree() or actor.is_dead:
		_stop_overclock()
		return
	match effect:
		"cloak":
			Sfx.play("relic_cloak_off", _heard_at(), -3.0, 35.0)
			_shimmer(world, color_of("cloak"))
		"overclock":
			_burn_out(world)


## A shimmer of light round the body as a cloak goes on or off.
func _shimmer(world: Node, color: Color) -> void:
	var at := actor.global_position + Vector3(0, 1.0, 0)
	Fx.burst(world, at, 1.2, color)
	var motes := _motes(world, at, color, 40, 0.7)
	motes.emission_box_extents = Vector3(0.3, 0.9, 0.3)
	motes.gravity = Vector3(0, 1.2, 0)


## A short one-shot puff of lit specks.
func _motes(world: Node, at: Vector3, color: Color, count: int, life: float) -> CPUParticles3D:
	var motes := CPUParticles3D.new()
	motes.name = "RelicMotes"
	world.add_child(motes)
	motes.global_position = at
	motes.one_shot = true
	motes.amount = count
	motes.lifetime = life
	motes.explosiveness = 0.8
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(0.2, 0.2, 0.2)
	motes.direction = Vector3.UP
	motes.spread = 70.0
	motes.initial_velocity_min = 0.3
	motes.initial_velocity_max = 1.4
	motes.gravity = Vector3.ZERO
	motes.scale_amount_min = 0.6
	motes.scale_amount_max = 1.4
	var ramp := Curve.new()
	ramp.add_point(Vector2(0, 1))
	ramp.add_point(Vector2(1, 0))
	motes.scale_amount_curve = ramp
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.025
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color.lightened(0.3)
	mesh.material = mat
	motes.mesh = mesh
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.emitting = true
	motes.get_tree().create_timer(life + 0.4).timeout.connect(motes.queue_free)
	return motes


# --------------------------------------------------------------------------
# Time Rewind
# --------------------------------------------------------------------------

## The way back: the trail, a ghost of the body running back along it from
## where you were to where you are now, and echoes left on the way.
func _on_rewound(trail: PackedVector3Array) -> void:
	var world := _world()
	if world == null or not is_inside_tree() or trail.size() < 2:
		return
	var color := color_of("rewind")
	Fx.rewind_trail(world, trail, color)
	var now := actor.global_position
	var was := trail[trail.size() - 1]
	var ghost := ChipView.afterimage(skin, world, was - now, color, rewind_ghost_time + 0.25)
	if ghost != null:
		# Run back along the way, newest point to oldest.
		var tween := ghost.create_tween()
		var leg := rewind_ghost_time / float(trail.size() - 1)
		for i in range(trail.size() - 2, -1, -1):
			tween.tween_property(ghost, "position", trail[i] - was, leg)
	for i in rewind_echoes:
		var at := trail[int(float(trail.size() - 1) * float(i + 1) / float(rewind_echoes + 1))]
		ChipView.afterimage(skin, world, at - now, color.darkened(0.2), 0.35 + 0.15 * i)
	Fx.ring(world, was + Vector3(0, 0.05, 0), 1.0, color, 0.5)
	Fx.ring(world, now + Vector3(0, 0.05, 0), 1.4, color.lightened(0.3), 0.6)
	_motes(world, now + Vector3(0, 1.0, 0), color, 30, 0.6)


# --------------------------------------------------------------------------
# Overclock Core
# --------------------------------------------------------------------------

## The rig lit white-blue: a light on it, sparks trickling off it, and its
## flames burning blue (`ActorSkin.rig_flames`) while the overclock runs.
func _start_overclock() -> void:
	_stop_overclock()
	var color := color_of("overclock")
	var holders: Array = skin.call("rig_holders") if skin.has_method("rig_holders") else []
	var mount: Node3D = holders[0] if not holders.is_empty() and is_instance_valid(holders[0]) else self
	_overclock_glow = Node3D.new()
	_overclock_glow.name = "OverclockGlow"
	mount.add_child(_overclock_glow)
	var light := OmniLight3D.new()
	light.light_color = color.lightened(0.3)
	light.light_energy = 1.6
	light.omni_range = 1.6
	light.shadow_enabled = false
	_overclock_glow.add_child(light)
	var sparks := CPUParticles3D.new()
	sparks.amount = overclock_sparks
	sparks.lifetime = 0.5
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.12
	sparks.direction = Vector3.DOWN
	sparks.spread = 60.0
	sparks.initial_velocity_min = 0.5
	sparks.initial_velocity_max = 2.0
	sparks.gravity = Vector3(0, -4.0, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.012, 0.012, 0.05)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = color.lightened(0.5)
	mesh.material = mat
	sparks.mesh = mesh
	sparks.particle_flag_align_y = true
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overclock_glow.add_child(sparks)
	sparks.emitting = true
	if _blue_flame == null:
		_blue_flame = StandardMaterial3D.new()
		_blue_flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blue_flame.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_blue_flame.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blue_flame.cull_mode = BaseMaterial3D.CULL_DISABLED
		_blue_flame.albedo_color = Color(0.5, 1.1, 3.0, 0.75)
	var flames: Array = skin.call("rig_flames") if skin.has_method("rig_flames") else []
	for flame: Variant in flames:
		if not is_instance_valid(flame):
			continue
		for cone in (flame as Node).find_children("*", "MeshInstance3D", true, false):
			(cone as MeshInstance3D).material_override = _blue_flame
			_blued.append(cone)
		for glow in (flame as Node).find_children("*", "OmniLight3D", true, false):
			(glow as OmniLight3D).light_color = color


func _stop_overclock() -> void:
	if _overclock_glow != null and is_instance_valid(_overclock_glow):
		_overclock_glow.queue_free()
	_overclock_glow = null
	for cone: Variant in _blued:
		if is_instance_valid(cone):
			(cone as MeshInstance3D).material_override = null
	_blued.clear()
	var flames: Array = skin.call("rig_flames") if skin != null and skin.has_method("rig_flames") else []
	var light: Color = RigTrail.flame_colours(skin.call("rig_trail"))["light"] if skin != null and skin.has_method("rig_trail") else Color.WHITE
	for flame: Variant in flames:
		if is_instance_valid(flame):
			for glow in (flame as Node).find_children("*", "OmniLight3D", true, false):
				(glow as OmniLight3D).light_color = light


## The overclock ran out: the rig burns out in sparks and smoke, sputtering.
func _burn_out(world: Node) -> void:
	var at := actor.global_position + Vector3(0, 1.3, 0)
	if _overclock_glow != null and is_instance_valid(_overclock_glow) and _overclock_glow.is_inside_tree():
		at = _overclock_glow.global_position
	_stop_overclock()
	Sfx.play("relic_burnout", _heard_at(), 0.0, 45.0)
	Fx.sparks(world, at, Vector3.UP, 12)
	Fx.sparks(world, at, actor.global_basis.z, 8)
	for i in 3:
		Fx.puff(world, at + Vector3(randf_range(-0.1, 0.1), 0.1 * i, randf_range(-0.1, 0.1)), 0.35 + 0.1 * i,
				Color(0.2, 0.2, 0.22, 0.7))


# --------------------------------------------------------------------------
# Static Bloom
# --------------------------------------------------------------------------

## The dome swells out to the bloom's reach, arcs jump to every rig it
## shut off, and each of them spits sparks while it is dead.
func _on_bloomed(reached: Array) -> void:
	var world := _world()
	if world == null or not is_inside_tree():
		return
	var color := color_of("bloom")
	var at := actor.global_position
	var radius := actor.artifact.bloom_radius
	_dome(world, at + Vector3(0, 0.6, 0), radius, color)
	Fx.ring(world, at + Vector3(0, 0.06, 0), radius, color, 0.6, false)
	Fx.ring(world, at + Vector3(0, 0.08, 0), radius * 0.6, color.lightened(0.5), 0.45)
	Fx.burst(world, _relic_at(), 0.6, color)
	var from := _relic_at()
	var count := 0
	_sputtering = [actor]
	for body: Variant in reached:
		if count >= most_arcs or not is_instance_valid(body):
			continue
		count += 1
		var other := body as Actor
		var arc := ChipView.Arc.new()
		arc.from = from
		arc.to = other.global_position + Vector3(0, 1.2, 0)
		arc.life = 0.45
		arc.color = color
		world.add_child(arc)
		_sputtering.append(other)
	_sputter_left = actor.artifact.jam_time
	_sputter_next = 0.0


## The dome: a ball of static swelling from the relic to `radius`, bright
## at its edge, then fading.
func _dome(world: Node, at: Vector3, radius: float, color: Color) -> void:
	if _dome_shader == null:
		_dome_shader = Shader.new()
		_dome_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.55, 1.0, 0.62);
uniform float fade = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	vec2 cell = floor(UV * vec2(220.0, 110.0) + vec2(TIME * 13.0, 0.0));
	float crackle = step(0.975, hash(cell + floor(TIME * 20.0))) * edge * 2.0;
	float bands = 0.5 + 0.5 * sin(UV.y * 90.0 - TIME * 30.0);
	ALBEDO = tint * (edge * (0.9 + bands * 0.5) + crackle * 0.8) * fade;
	ALPHA = 1.0;
}
"""
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 32
	mesh.rings = 16
	var dome := MeshInstance3D.new()
	dome.name = "BloomDome"
	dome.mesh = mesh
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _dome_shader
	mat.set_shader_parameter("tint", color)
	dome.material_override = mat
	world.add_child(dome)
	dome.global_position = at
	dome.scale = Vector3.ONE * 0.4
	var tween := dome.create_tween()
	tween.tween_property(dome, "scale", Vector3.ONE * radius, dome_time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 1.0, 0.55, dome_time)
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("fade", v), 0.55, 0.0, 0.3)
	tween.tween_callback(dome.queue_free)


func _step_sputter(delta: float) -> void:
	if _sputter_left <= 0.0:
		return
	_sputter_left -= delta
	_sputter_next -= delta
	if _sputter_next > 0.0:
		return
	_sputter_next = sputter_every
	var world := _world()
	if world == null or not is_inside_tree():
		return
	for body: Variant in _sputtering:
		if not is_instance_valid(body):
			continue
		var other := body as Actor
		if other.is_dead or not other.flight.enabled:
			continue
		Fx.sparks(world, other.global_position + Vector3(0, 1.25, 0) + other.global_basis.z * 0.15, Vector3.UP, 4)
	if _sputter_left <= 0.0:
		_sputtering.clear()
