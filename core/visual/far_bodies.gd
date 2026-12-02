class_name FarBodies
extends Node3D
## Real bots far from the camera drawn as baked copies (view only): past
## `far_range` (seen metres, scaled by the camera's zoom as
## `ActorSkin.detail_step` is, so a scope brings the real body back) a bot's
## skin is put out of sight and stops posing (`ActorSkin.go_far`), and the
## bot is drawn as one instance of a baked pose of a body that looks like
## it (`PoseBaker`): a frame of the run cycle stepped by how far it moves,
## standing, aiming, kneeling or fallen. Every bot that looks alike shares
## its poses, and every one in the same pose is in the same draw, so a
## crowd of far bodies costs a few draws and no posing at all. Nearer than
## `far_range - near_margin`, or doing something the poses do not show
## (riding, flying, a dodge, knocked down, cloaked), it is a real body
## again, posed at once.
##
## What a bot looks like (`ActorSkin.far_key`) is baked once a run, from a
## stand-in made the way a client makes the same bot (`Raid.spawn_bot`: its
## world's `equip_bot` with its seed). Until its poses are baked a bot stays
## a real body. Players stay real bodies (`enlist`).
##
## One per raid, made by the first bot's skin. Nothing here exists headless
## without `Look`, and nothing here touches the simulation.

## Seen metres past which a bot is drawn as a baked copy (a person 60 m off
## is about 20 pixels tall on a 1080p screen): the second of the shared
## distance tiers (`ViewBudget.RANGES`).
var far_range := ViewBudget.RANGES[1]
## It turns back into a real body this much nearer, so one walking along
## the line does not flicker between the two.
var near_margin := 6.0
## A real body is checked every this many frames (spread out), a far one
## every frame.
var check_every := 8
## A far body asks whether its poses still show what it is doing (a
## vehicle, a dodge, a flight) every this many frames (spread out), and at
## once when it dies.
var far_check_every := 4
## A far body asks again what it looks like every this many frames, so a
## changed weapon or a lost helmet is drawn.
var rekey_every := 30
## Seconds off the ground before a far body is a real one again (a jump is
## drawn in its run; a flight is not).
var air_limit := 0.6
## Triangles each baked pose keeps: enough that a thin arm or leg is not
## simplified away 60 m off.
var triangles := 3000
## The field of view `far_range` is for (`ViewBudget.FOV`).
var detail_fov := ViewBudget.FOV

## One entry a body: {"skin", "far", "key", "phase", "air", "since", "dead",
## "suit", "rekey"}.
var _bodies: Array[Dictionary] = []
## Per look: {"meshes", "cycle", "multimeshes", "buffers", "counts"}.
var _looks := {}
var _material: ShaderMaterial


## Hands a bot's skin to its raid's far bodies; anything else (a player, a
## stand-in being baked, a body outside a raid) is left alone.
static func enlist(skin: Node) -> void:
	var actor: Actor = skin.get("actor")
	if actor == null or not is_instance_valid(actor) or actor.is_player:
		return
	var raid := Raid.of(actor)
	if raid == null or not raid.bot_seeds.has(actor):
		return
	var bodies := raid.get_node_or_null("FarBodies") as FarBodies
	if bodies == null:
		bodies = FarBodies.new()
		bodies.name = "FarBodies"
		raid.add_child(bodies)
	bodies.add(skin)


## The raid's far bodies, or null.
static func of(node: Node) -> FarBodies:
	var raid := Raid.of(node)
	return raid.get_node_or_null("FarBodies") as FarBodies if raid != null else null


func _ready() -> void:
	# After every body has been shown where it is this frame (`ShownMotion`)
	# and posed.
	process_priority = 100
	_material = ShaderMaterial.new()
	_material.shader = load("res://assets/shaders/far_body.gdshader") as Shader


func add(skin: Node) -> void:
	for entry in _bodies:
		if entry.skin == skin:
			return
	_bodies.append({"skin": skin, "far": false, "key": "", "phase": randf(), "air": 0.0, "since": 0.0,
			"dead": false, "suit": Color(0, 0, 0, 0), "rekey": randi() % maxi(rekey_every, 1)})


## How many bodies are drawn as baked copies now.
func far_count() -> int:
	var n := 0
	for entry in _bodies:
		if entry.far:
			n += 1
	return n


## Whether `skin`'s body is drawn as a baked copy now.
func is_far(skin: Node) -> bool:
	for entry in _bodies:
		if entry.skin == skin:
			return entry.far
	return false


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var usable := camera != null and camera.projection == Camera3D.PROJECTION_PERSPECTIVE
	var eye := camera.global_position if usable else Vector3.ZERO
	var zoom := tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(detail_fov) * 0.5) if usable else 1.0
	for look: Dictionary in _looks.values():
		(look.counts as Array).fill(0)
	var frame := Engine.get_process_frames()
	var i := _bodies.size()
	while i > 0:
		i -= 1
		var entry: Dictionary = _bodies[i]
		var skin: Variant = entry.skin
		if not is_instance_valid(skin) or not is_instance_valid(skin.actor) or not skin.is_inside_tree():
			_bodies.remove_at(i)
			continue
		var actor: Actor = skin.actor
		if not entry.far:
			if not usable or (frame + i) % check_every != 0:
				continue
			if eye.distance_to(actor.global_position) * zoom < far_range or not _can_go(entry, skin, actor, 0.0):
				continue
			var key: String = skin.far_key()
			if key == "" or not _baked(key, actor):
				continue
			entry.key = key
			entry.suit = skin.far_colours()
			entry.far = true
			entry.air = 0.0
			entry.since = 0.0
			entry.dead = actor.is_dead
			skin.go_far()
		else:
			var keep: bool = usable and eye.distance_to(actor.global_position) * zoom >= far_range - near_margin
			entry.since = float(entry.since) + delta
			if keep and ((frame + i) % far_check_every == 0 or actor.is_dead != bool(entry.dead)):
				keep = _can_go(entry, skin, actor, float(entry.since))
				entry.since = 0.0
				entry.dead = actor.is_dead
			if keep:
				entry.rekey = int(entry.rekey) - 1
				if entry.rekey <= 0:
					entry.rekey = rekey_every
					var key: String = skin.far_key()
					if key != entry.key:
						keep = key != "" and _baked(key, actor)
						entry.key = key
					entry.suit = skin.far_colours()
			if not keep:
				entry.far = false
				skin.come_near()
				continue
			_place(entry, skin, actor, delta)
	for look: Dictionary in _looks.values():
		_hand_over(look)



## Whether this body can be shown by the baked poses now: on its feet or
## fallen, out of a vehicle, nothing on it the poses do not show.
func _can_go(entry: Dictionary, skin: Node, actor: Actor, delta: float) -> bool:
	if not skin.can_go_far():
		return false
	if actor.is_dead or actor.is_on_floor():
		entry.air = 0.0
		return true
	entry.air = float(entry.air) + delta
	return float(entry.air) < air_limit


## Whether `key`'s poses are baked; asks for them (from `actor`) if not.
func _baked(key: String, actor: Actor) -> bool:
	if _looks.has(key):
		return true
	var done: Variant = PoseBaker.baked.get(key)
	if done == null:
		if not PoseBaker.asked(key):
			PoseBaker.request(self, key, _dress.bind(_spec(actor)), _on_baked.bind(key), triangles, true)
		return false
	if (done as Dictionary).is_empty():
		return false
	_on_baked(done, key)
	return true


func _on_baked(result: Dictionary, key: String) -> void:
	if result.is_empty() or _looks.has(key):
		return
	var counts := []
	counts.resize(PoseBaker.POSES)
	counts.fill(0)
	var multimeshes := []
	multimeshes.resize(PoseBaker.POSES)
	var buffers := []
	buffers.resize(PoseBaker.POSES)
	for p in PoseBaker.POSES:
		buffers[p] = PackedFloat32Array()
	_looks[key] = {"meshes": result.meshes, "cycle": maxf(float(result.get("cycle", 2.6)), 0.5),
			"scale": maxf(float(result.get("scale", 1.0)), 0.01),
			"multimeshes": multimeshes, "buffers": buffers, "counts": counts}


## What a stand-in needs to be made the way the bot was (`Raid.spawn_bot`):
## plain values, so a bake never holds the bot.
func _spec(actor: Actor) -> Dictionary:
	var raid := Raid.of(actor)
	return {"name": String(actor.name), "faction": actor.faction, "zone": actor.get_meta("zone", -1),
			"boss": actor.get_meta("boss", ""), "kit": actor.get_meta("raider_kit", []),
			"seed": int(raid.bot_seeds.get(actor, 0)), "warlord": raid.warlords.has(actor),
			"world": raid.world, "weapon": actor.active_weapon_index}


func _dress(actor: Actor, in_world: bool, spec: Dictionary) -> void:
	if not in_world:
		actor.name = spec.name
		if spec.faction != "":
			actor.faction = spec.faction
		if spec.boss != "":
			actor.set_meta("boss", spec.boss)
		actor.set_meta("zone", spec.zone)
		return
	var world: WorldDef = spec.world
	var kit: Array = spec.kit
	if kit.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = spec.seed
		world.equip_bot(actor, rng)
	else:
		actor.set_meta("raider_kit", kit.duplicate())
		Loadout.equip(actor, kit)
	if spec.warlord:
		world.make_warlord(actor)
	var weapon: int = spec.weapon
	if weapon != actor.active_weapon_index and weapon < actor.weapons.size():
		actor.call("_draw_weapon", weapon)
		actor.materialize_left = 0.0


## Picks the body's pose and puts it in that pose's draw.
func _place(entry: Dictionary, skin: Node, actor: Actor, delta: float) -> void:
	var look: Dictionary = _looks[entry.key]
	var pose := PoseBaker.STAND
	if actor.is_dead:
		pose = PoseBaker.DEAD
	elif actor.crouched:
		pose = PoseBaker.KNEEL
	else:
		var moving := Vector2(actor.velocity.x, actor.velocity.z).length()
		if moving > 0.8:
			entry.phase = fposmod(float(entry.phase) + moving * delta / (float(look.cycle) * float(skin.get("_body_scale")) / float(look.scale)), 1.0)
			pose = int(float(entry.phase) * PoseBaker.RUN_FRAMES) % PoseBaker.RUN_FRAMES
		elif actor.get_active_weapon() is Gun:
			pose = PoseBaker.AIM
	var counts: Array = look.counts
	var n: int = counts[pose]
	# Taken out while it is written, so the write is in place, not a copy.
	var buffer: PackedFloat32Array = look.buffers[pose]
	look.buffers[pose] = PackedFloat32Array()
	if buffer.size() < (n + 1) * 16:
		buffer.resize(maxi(16 * 8, buffer.size() * 2))
	var xf := actor.global_transform
	# Grown or shrunk from the baked body's height to this one's.
	var b := xf.basis * (float(skin.get("_body_scale")) / float(look.scale))
	var suit: Color = entry.suit
	var o := n * 16
	buffer[o] = b.x.x; buffer[o + 1] = b.y.x; buffer[o + 2] = b.z.x; buffer[o + 3] = xf.origin.x
	buffer[o + 4] = b.x.y; buffer[o + 5] = b.y.y; buffer[o + 6] = b.z.y; buffer[o + 7] = xf.origin.y
	buffer[o + 8] = b.x.z; buffer[o + 9] = b.y.z; buffer[o + 10] = b.z.z; buffer[o + 11] = xf.origin.z
	# Its own suit and skin colours, over the baked body's (`far_body.gdshader`).
	buffer[o + 12] = suit.r; buffer[o + 13] = suit.g; buffer[o + 14] = suit.b; buffer[o + 15] = suit.a
	look.buffers[pose] = buffer
	counts[pose] = n + 1


## Hands this frame's instances of a look to its draws, one a pose.
func _hand_over(look: Dictionary) -> void:
	var counts: Array = look.counts
	for p in PoseBaker.POSES:
		var n: int = counts[p]
		var multimesh: MultiMesh = look.multimeshes[p]
		if multimesh == null:
			if n == 0:
				continue
			multimesh = MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = true
			multimesh.mesh = look.meshes[p]
			var node := MultiMeshInstance3D.new()
			node.multimesh = multimesh
			node.material_override = _material
			# The far bodies' own shadow, as a real body's would be.
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(node)
			look.multimeshes[p] = multimesh
		var buffer: PackedFloat32Array = look.buffers[p]
		var room := buffer.size() / 16
		if multimesh.instance_count != room and n > 0:
			multimesh.instance_count = room
		if n > 0:
			multimesh.buffer = buffer
		multimesh.visible_instance_count = n
