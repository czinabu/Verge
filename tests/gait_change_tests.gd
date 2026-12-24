extends RefCounted
## Setting off, pulling up and turning (`Locomotion` "ChangePace",
## `ActorSkin._play`): on the Test Range a body leans into its start, sits
## back over a foot set ahead when it pulls up, leans toward a new heading,
## turns straight round without a flash of another gait, turns on the spot
## without a snap at the knee, and is upright again afterwards.

const LEGS: Array[String] = ["UpperLeg.L", "LowerLeg.L", "UpperLeg.R", "LowerLeg.R"]


static func run(t: Node) -> void:
	print("Starts, stops and turns")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	await t.frames(20)
	for bot: Variant in raid.bots:
		if is_instance_valid(bot):
			(bot as Node3D).global_position += Vector3(0, -500, 0)
	raid.zone_rules = false
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	var skin: Node = p.get_node_or_null("Skin")
	var sk: Skeleton3D = skin._skeleton if skin != null else null
	t.check(sk != null, "the player wears a skinned model")
	if sk == null:
		Look.enabled = false
		raid.queue_free()
		return
	var probe := Probe.new()
	probe.body = p
	probe.skeleton = sk
	sk.skeleton_updated.connect(probe.read)

	# Standing.
	var stood: Dictionary = await _drive(t, p, skin, probe, Vector2.ZERO, 40)
	var upright: float = stood["last_lean"]

	# The same moves without the layer, to see what it adds: the clips blend
	# underneath either way.
	var loco = skin.locomotion
	var full: float = loco.change_most
	loco.change_most = 0.0
	var plain: Array[Dictionary] = await _moves(t, p, skin, probe)
	loco.change_most = full
	var posed: Array[Dictionary] = await _moves(t, p, skin, probe)
	for i in 4:
		print("    %s: lean %.2f with, %.2f without" % [["setting off", "running", "pulling up", "turning back"][i], posed[i]["mean_lean"], plain[i]["mean_lean"]])
	t.check(posed[0]["mean_lean"] > plain[0]["mean_lean"] + 0.05, "it drives forward setting off")
	t.check(absf(posed[1]["mean_lean"] - plain[1]["mean_lean"]) < 0.02, "a steady run is left alone")
	t.check(posed[2]["mean_lean"] < plain[2]["mean_lean"] - 0.025, "it sits back pulling up")
	t.check(posed[2]["most_reach"] > 0.2, "with a foot set ahead of the hips (%.2f m)" % posed[2]["most_reach"])
	t.check(posed[2]["low_hips"] < stood["low_hips"] - 0.02,
			"and the hips lower (%.2f m, %.2f standing)" % [posed[2]["low_hips"], stood["low_hips"]])
	t.check(posed[3]["mean_lean"] < plain[3]["mean_lean"] - 0.05, "turning straight back it leans the way it goes now")
	print("    ahead to back plays ", posed[3]["clips"])
	t.check((posed[3]["clips"] as Array).size() <= 2, "and plays no gait in between")
	var rest: Dictionary = await _drive(t, p, skin, probe, Vector2.ZERO, 60)
	t.check(absf(rest["last_lean"] - upright) < 0.03 and absf(rest["last_hips"] - stood["last_hips"]) < 0.02,
			"then it stands as it stood before (%.2f rad)" % rest["last_lean"])

	# Round on the spot.
	var spun: Dictionary = await _drive(t, p, skin, probe, Vector2.ZERO, 40, PI)
	t.check(spun["snap"] < 0.35, "turning on the spot no leg bone snaps (%.2f rad in a frame)" % spun["snap"])

	# The clips meet with the same foot down.
	t.check(is_equal_approx(loco.matched_phase("run", "run", 0.37), 0.37), "a clip goes on from itself where it was")
	t.check(loco.matched_phase("", "run", 0.37) == 0.37, "and a clip with no stride changes nothing")

	sk.skeleton_updated.disconnect(probe.read)
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


## Setting off, a steady run, pulling up, and a run turned straight back.
static func _moves(t: Node, p: Actor, skin: Node, probe: Probe) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	await _drive(t, p, skin, probe, Vector2.ZERO, 60)
	seen.append(await _drive(t, p, skin, probe, Vector2(0, 1), 14))
	await _drive(t, p, skin, probe, Vector2(0, 1), 60)
	seen.append(await _drive(t, p, skin, probe, Vector2(0, 1), 60))
	seen.append(await _drive(t, p, skin, probe, Vector2.ZERO, 18))
	await _drive(t, p, skin, probe, Vector2.ZERO, 60)
	await _drive(t, p, skin, probe, Vector2(0, 1), 70)
	seen.append(await _drive(t, p, skin, probe, Vector2(0, -1), 14))
	return seen


## Moves the body for `ticks` with `move` held, turning `turn` radians in
## all, and says what `probe` saw.
static func _drive(t: Node, p: Actor, skin: Node, probe: Probe, move: Vector2, ticks: int, turn := 0.0) -> Dictionary:
	probe.reset()
	var clips: Array[String] = []
	p.cmd.move = move
	p.cmd.sprint = false
	for i in ticks:
		if turn != 0.0:
			p.cmd.yaw += turn / ticks
		await t.frames(1)
		var clip := str(skin._current)
		if clips.is_empty() or clips.back() != clip:
			clips.append(clip)
	var seen := probe.seen.duplicate()
	seen["clips"] = clips
	return seen


## Reads the finished pose each frame, in the body's own directions.
class Probe extends RefCounted:
	var body: Actor
	var skeleton: Skeleton3D
	var seen := {}
	var _last := {}

	func reset() -> void:
		seen = {"mean_lean": 0.0, "reads": 0, "last_lean": 0.0, "most_reach": -INF,
				"low_hips": INF, "last_hips": 0.0, "snap": 0.0}

	func read() -> void:
		if seen.is_empty():
			return
		var ahead := -body.global_basis.z
		var hips := _at("Hips")
		var line := (_at("Neck") - hips).normalized()
		var lean := atan2(line.dot(ahead), line.y)
		seen["reads"] += 1
		seen["mean_lean"] += (lean - seen["mean_lean"]) / seen["reads"]
		seen["last_lean"] = lean
		for foot in ["Foot.L", "Foot.R"]:
			seen["most_reach"] = maxf(seen["most_reach"], (_at(foot) - hips).dot(ahead))
		var height := hips.y - body.global_position.y
		seen["low_hips"] = minf(seen["low_hips"], height)
		seen["last_hips"] = height
		for limb in LEGS:
			var turned := skeleton.get_bone_global_pose(skeleton.find_bone(limb)).basis.get_rotation_quaternion()
			if _last.has(limb):
				seen["snap"] = maxf(seen["snap"], (_last[limb] as Quaternion).angle_to(turned))
			_last[limb] = turned

	func _at(bone: String) -> Vector3:
		return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
