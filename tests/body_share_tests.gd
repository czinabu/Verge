extends RefCounted
## What bodies and blades work out once and share: the plain capsule every
## actor starts as, the small clip library a skin plays from, the joint
## limits of a rig, and a melee model's handle read off its shape.
## `-- --groups body_share` runs just these.

const Human := preload("res://core/visual/human.gd")
const SkinScript := preload("res://core/visual/actor_skin.gd")
const BUILD := "m"


static func run(t: Node) -> void:
	print("What bodies share")
	await _check_plain(t)
	await _check_dressed(t)
	_check_handle(t)


## Two undressed actors: one shape between them, a colour each.
static func _check_plain(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = false
	var red := Actor.new()
	red.body_color = Color.RED
	var blue := Actor.new()
	blue.body_color = Color.BLUE
	t.add_child(red)
	t.add_child(blue)
	t.check(red.body_mesh.mesh is CapsuleMesh and red.body_mesh.mesh == blue.body_mesh.mesh,
			"undressed actors are drawn from one capsule")
	t.check((red.body_mesh.material_override as StandardMaterial3D).albedo_color == Color.RED
			and (blue.body_mesh.material_override as StandardMaterial3D).albedo_color == Color.BLUE, "each in its own colour")
	red.queue_free()
	blue.queue_free()
	Look.enabled = was
	await t.frames(1)


static func _check_dressed(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var first := _dressed(t)
	await t.frames(2)
	var skin := _skin(first)
	var player: AnimationPlayer = skin._player
	var library := player.get_animation_library("")
	# Setting anything on a shared clip has every body go through all its
	# clips again, which is what one more body used to cost a crowd.
	var touched := [0]
	var note := func() -> void: touched[0] += 1
	for clip in library.get_animation_list():
		library.get_animation(clip).changed.connect(note)
	var second := _dressed(t)
	await t.frames(2)
	var other := _skin(second)
	t.check(touched[0] == 0, "standing up one more body changes no clip the others play (%d changes)" % touched[0])
	for clip in library.get_animation_list():
		library.get_animation(clip).changed.disconnect(note)
	t.check((other._player as AnimationPlayer).get_animation_library("") == library, "two bodies in a skin play from one library")
	t.check(ResourceLoader.has_cached(Human.rig_path(BUILD)), "and a body keeps its file in memory for the next")
	var missing := []
	for pose: String in skin._anims:
		if not player.has_animation(skin._anims[pose]):
			missing.append(pose)
	t.check(missing.is_empty() and skin._anims.size() > 40, "it holds all %d clips the skin names (missing %s)" % [skin._anims.size(), missing])
	t.check(SkinScript.MIXED_IN.all(func(clip: String) -> bool: return library.has_animation(clip)),
			"and the dives a roll is mixed from")
	t.check(library.get_animation_list().size() < 100, "and little else (%d clips)" % library.get_animation_list().size())
	var mine: JointLimits = skin.joint_limits
	var theirs: JointLimits = other.joint_limits
	t.check(mine != null and theirs != null and is_same(mine._limbs, theirs._limbs) and is_same(mine._helpers, theirs._helpers),
			"a rig's joint limits are worked out once")
	t.check(not is_same(mine._passed, theirs._passed) and not is_same(mine._rolls, theirs._rolls),
			"while each body keeps its own arms' turns")
	t.check(JointLimits.rig_key(mine.get_skeleton()) == JointLimits.rig_key(theirs.get_skeleton()), "told apart by their bones")
	var bent := Skeleton3D.new()
	for bone in mine.get_skeleton().get_bone_count():
		bent.add_bone(mine.get_skeleton().get_bone_name(bone))
		bent.set_bone_rest(bone, mine.get_skeleton().get_bone_rest(bone))
	t.check(JointLimits.rig_key(bent) != JointLimits.rig_key(mine.get_skeleton()), "and the same bones joined another way are another rig")
	bent.free()
	first.queue_free()
	second.queue_free()
	Look.enabled = was
	await t.frames(1)


static func _dressed(t: Node) -> Actor:
	var actor := Actor.new()
	actor.set_meta("appearance", Human.sanitize({"build": BUILD, "drawn": true}))
	t.add_child(actor)
	Look.dress_actor_now(actor)
	return actor


static func _skin(actor: Actor) -> SkinScript:
	return actor.get_node("Skin") as SkinScript


## A sword of three plain boxes: a 22 cm handle a little off the middle, a
## guard 12 cm wide on it and a blade above.
static func _check_handle(t: Node) -> void:
	var holder := Node3D.new()
	for part: Array in [[Vector3(0.03, 0.22, 0.03), Vector3(0.01, 0.11, 0.0)], [Vector3(0.12, 0.03, 0.04), Vector3(0.01, 0.235, 0.0)],
			[Vector3(0.05, 0.8, 0.01), Vector3(0.01, 0.65, 0.0)]]:
		var piece := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		piece.mesh = box
		piece.position = part[1]
		holder.add_child(piece)
	var handle: Dictionary = Look._measure_handle(holder)
	holder.free()
	t.check(not handle.is_empty() and absf(float(handle["bottom"])) < 0.001 and absf(float(handle["top"]) - 0.22) < 0.01,
			"a sword's handle runs from its end to its guard (%s)" % [handle])
	t.check(not handle.is_empty() and (handle["centre"] as Vector2).distance_to(Vector2(0.01, 0.0)) < 0.001, "and its middle line is found")
	var bar := Node3D.new()
	var rod := MeshInstance3D.new()
	var plain := BoxMesh.new()
	plain.size = Vector3(0.03, 0.4, 0.03)
	rod.mesh = plain
	bar.add_child(rod)
	t.check(Look._measure_handle(bar).is_empty(), "a bar all one width has no handle to find")
	bar.free()
