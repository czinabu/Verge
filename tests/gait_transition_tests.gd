extends RefCounted
## Smooth gait transitions (`Locomotion.choose`, `ActorSkin._play`, `RunLean`):
## running with real actor acceleration (`stand -> jog -> sprint -> jog -> stand`)
## skips transient `walk` flashes, keeps every frame smooth across bone
## rotations without transition snaps, and settles back to upright at rest.

const BONES: Array[String] = [
	"Hips", "Spine", "Chest",
	"UpperLeg.L", "LowerLeg.L", "UpperLeg.R", "LowerLeg.R",
	"UpperArm.L", "LowerArm.L", "UpperArm.R", "LowerArm.R",
]


static func run(t: Node) -> void:
	print("Smooth gait transitions")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	await t.frames(20)
	for bot: Variant in raid.bots:
		if is_instance_valid(bot):
			(bot as Node3D).global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	var skin: Node = p.get_node_or_null("Skin")
	var sk: Skeleton3D = skin._skeleton if skin != null else null
	t.check(skin != null and sk != null, "the player wears a skinned model")
	if skin == null or sk == null:
		Look.enabled = false
		raid.queue_free()
		return
	var bone_ids: Array[int] = []
	for bone_name in BONES:
		bone_ids.append(sk.find_bone(bone_name))
	var hips := sk.find_bone("Hips")
	var neck := sk.find_bone("Neck")
	var last_rots := {}
	var state := {"phase": "stand_in", "sample": false, "max_limb": 0.0, "max_spine": 0.0}
	var seen_keys := {}
	var leans := {"stand_in": [], "jog": [], "sprint": [], "jog_back": [], "stand_out": []}
	var catch := func() -> void:
		for i in bone_ids.size():
			var b: int = bone_ids[i]
			if b < 0:
				continue
			var q := sk.get_bone_global_pose(b).basis.orthonormalized().get_rotation_quaternion()
			if last_rots.has(b):
				var jump: float = (last_rots[b] as Quaternion).angle_to(q)
				if BONES[i] in ["Spine", "Chest"]:
					state["max_spine"] = maxf(state["max_spine"], jump)
				else:
					state["max_limb"] = maxf(state["max_limb"], jump)
			last_rots[b] = q
		if state["sample"] and hips >= 0 and neck >= 0:
			var a := sk.global_transform * sk.get_bone_global_pose(hips).origin
			var b := sk.global_transform * sk.get_bone_global_pose(neck).origin
			var line := (b - a).normalized()
			(leans[state["phase"]] as Array).append(atan2(line.dot(-p.global_basis.z), line.dot(Vector3.UP)))
	sk.skeleton_updated.connect(catch)

	# 1. Stand (30 frames)
	state["phase"] = "stand_in"
	seen_keys["stand_in"] = {}
	p.cmd.move = Vector2.ZERO
	p.cmd.sprint = false
	for i in 30:
		state["sample"] = i >= 15
		await t.frames(1)
		seen_keys["stand_in"][skin._current] = true
	state["sample"] = false

	# 2. Stand -> Jog (70 frames)
	state["phase"] = "jog"
	seen_keys["jog"] = {}
	p.cmd.move = Vector2(0, 1)
	p.cmd.sprint = false
	for i in 70:
		state["sample"] = i >= 45
		await t.frames(1)
		seen_keys["jog"][skin._current] = true
	state["sample"] = false

	# 3. Jog -> Sprint (70 frames)
	state["phase"] = "sprint"
	seen_keys["sprint"] = {}
	p.cmd.move = Vector2(0, 1)
	p.cmd.sprint = true
	for i in 70:
		state["sample"] = i >= 45
		await t.frames(1)
		seen_keys["sprint"][skin._current] = true
	state["sample"] = false

	# 4. Sprint -> Jog (70 frames)
	state["phase"] = "jog_back"
	seen_keys["jog_back"] = {}
	p.cmd.move = Vector2(0, 1)
	p.cmd.sprint = false
	for i in 70:
		state["sample"] = i >= 45
		await t.frames(1)
		seen_keys["jog_back"][skin._current] = true
	state["sample"] = false

	# 5. Jog -> Stand (60 frames)
	state["phase"] = "stand_out"
	seen_keys["stand_out"] = {}
	p.cmd.move = Vector2.ZERO
	p.cmd.sprint = false
	for i in 60:
		state["sample"] = i >= 40
		await t.frames(1)
		seen_keys["stand_out"][skin._current] = true
	state["sample"] = false

	sk.skeleton_updated.disconnect(catch)
	var stand_in_lean := _mean(leans["stand_in"])
	var jog_lean := _mean(leans["jog"])
	var sprint_lean := _mean(leans["sprint"])
	var stand_out_lean := _mean(leans["stand_out"])
	var max_spine: float = state["max_spine"]
	var max_limb: float = state["max_limb"]
	print("  seen keys: jog=%s sprint=%s jog_back=%s stand_out=%s" % [
			seen_keys["jog"].keys(), seen_keys["sprint"].keys(), seen_keys["jog_back"].keys(), seen_keys["stand_out"].keys()])
	print("  max bone delta: spine %.3f rad (<= 0.18), limb %.3f rad (<= 0.45)" % [max_spine, max_limb])
	print("  leans: stand_in %.3f, jog %.3f, sprint %.3f, stand_out %.3f rad" % [stand_in_lean, jog_lean, sprint_lean, stand_out_lean])

	t.check(not seen_keys["jog"].has("walk"), "stand -> jog never flashes walk (%s)" % [seen_keys["jog"].keys()])
	t.check(not seen_keys["stand_out"].has("walk"), "jog -> stand never flashes walk (%s)" % [seen_keys["stand_out"].keys()])
	t.check(seen_keys["jog"].has("run"), "stand -> jog reaches run")
	t.check(seen_keys["sprint"].has("sprint"), "jog -> sprint reaches sprint")
	t.check(seen_keys["jog_back"].has("run"), "sprint -> jog returns to run")
	t.check(max_spine <= 0.18, "spine/chest transition delta stays smooth (%.3f <= 0.18 rad)" % max_spine)
	t.check(max_limb <= 0.45, "limb transition delta stays smooth (%.3f <= 0.45 rad)" % max_limb)
	t.check(absf(stand_in_lean) < 0.10, "initial stand is upright (%.3f rad)" % stand_in_lean)
	t.check(jog_lean >= 0.22, "jog leans forward cleanly (%.3f rad >= 0.22)" % jog_lean)
	t.check(sprint_lean > jog_lean, "sprint leans further than jog (%.3f > %.3f)" % [sprint_lean, jog_lean])
	t.check(absf(stand_out_lean) < 0.10, "returning to stand settles upright (%.3f rad)" % stand_out_lean)

	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


static func _mean(arr: Array) -> float:
	if arr.is_empty():
		return 0.0
	var s := 0.0
	for v: float in arr:
		s += v
	return s / arr.size()
