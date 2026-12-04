extends RefCounted

const ArmScript := preload("res://core/visual/weapon_arm.gd")
## The lean into a cut (`Locomotion._cut_lean_wanted`, Caleb: a subtle
## sideways lean when cutting at a sprint): on the Test Range a body
## sprinting straight and then curving right leans its chest a little to
## the right, curving left a little to the left, and at a jog hardly at all.


static func run(t: Node) -> void:
	print("Leaning into a cut at a sprint")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 7, ["rifle_carbine"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	raid.zone_rules = false
	var p := raid.player
	await t.frames(20)
	p.set_physics_process(false)
	var skin: Node = p.get_node_or_null("Skin")
	var loco = skin.locomotion if skin != null else null
	t.check(loco != null, "a person's body has its locomotion")
	if loco == null:
		Look.enabled = false
		raid.queue_free()
		return
	var sprint: float = p.sprint_speed
	var jog: float = p.walk_speed
	var straight := await _roll(t, p, skin, sprint, 0.0)
	var right := await _roll(t, p, skin, sprint, 1.0)
	var left := await _roll(t, p, skin, sprint, -1.0)
	var jogged := await _roll(t, p, skin, jog, 1.0)
	print("    chest roll: straight %.3f, cutting right %.3f, left %.3f, at a jog %.3f rad" % [straight, right, left, jogged])
	t.check(right - straight > 0.04 and right - straight < 0.12,
			"cutting right at a sprint the chest leans right a little (%.3f rad more)" % (right - straight))
	t.check(straight - left > 0.04 and straight - left < 0.12,
			"cutting left at a sprint the chest leans left a little (%.3f rad more)" % (straight - left))
	t.check(absf(jogged - straight) < 0.03, "at a jog a cut hardly leans it (%.3f rad)" % (jogged - straight))
	p.velocity = Vector3.ZERO
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


## The chest's average roll to the right (radians, in the actor's frame)
## over a second of running at `speed` with the heading turning `way`
## (right +, left -) at a sprinter's cutting pace, after a second straight.
static func _roll(t: Node, p: Actor, skin: Node, speed: float, way: float) -> float:
	var skeleton: Skeleton3D = skin._skeleton
	var chest := skeleton.find_bone("Chest")
	var heading := p.rotation.y
	var waited := 0.0
	var rolls: Array[float] = []
	# Read as the last thing done to the pose (a modifier's work is gone
	# again once the frame is over).
	var probe: SkeletonModifier3D = ArmScript.Hook.new()
	probe.name = "CutLeanProbe"
	probe.run = func() -> void:
		var to_actor := p.global_transform.affine_inverse() * skeleton.global_transform
		var up := (to_actor * skeleton.get_bone_global_pose(chest)).basis.y.normalized()
		rolls.append(atan2(up.x, up.y))
	var reading := false
	while waited < 2.0:
		if waited > 1.0:
			# About 8 m/s² across at a sprint: a hard cut, not a spin.
			heading -= way * (8.0 / maxf(speed, 1.0)) * t.get_process_delta_time()
		# The runner turns with the cut, as a player steering with the view.
		p.rotation.y = heading
		p.velocity = p.global_basis * Vector3(0, 0, -speed)
		await t.get_tree().process_frame
		waited += t.get_process_delta_time()
		if waited > 1.3 and not reading:
			reading = true
			skeleton.add_child(probe)
	probe.queue_free()
	var sum := 0.0
	for r in rolls:
		sum += r
	return sum / maxf(rolls.size(), 1)
