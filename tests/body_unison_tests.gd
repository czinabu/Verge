extends RefCounted
## One body moving together (docs/systems/bodies-and-animation.md, "One body
## moving together"): on the Test Range a dressed body runs in place bare
## handed and with each kind of weapon, and the upper body is measured in
## the chest's frame against real running: how far each upper arm swings
## ahead and back and out to the side, how the elbows bend, how far the
## chest turns against the hips, that each arm swings against the leg on
## its side, and that the collarbones go with the arms. See it with
## `visual_check.tscn -- <dir> --body-motion-only`.

const KITS := {
	"bare": [],
	"rifle": ["rifle_carbine"],
	"pistol": ["pistol_service"],
	"blade": ["blade_scrap"],
}


static func run(t: Node) -> void:
	print("One body moving together")
	Look.enabled = true
	for kit_name: String in KITS:
		var raid := Raid.new()
		t.add_child(raid)
		raid.start(Worlds.get_world("range"), 42, KITS[kit_name])
		await t.frames(20)
		var p := raid.player
		var skin: Node = p.get_node_or_null("Skin")
		if skin == null or skin._skeleton == null:
			t.check(false, "the player wears a skinned model")
			raid.queue_free()
			continue
		for bot: Variant in raid.bots:
			if is_instance_valid(bot):
				(bot as Node3D).global_position += Vector3(0, -200, 0)
		p.protected_left = 0.0
		p.weapons_locked = false
		p._draw_weapon(-1 if kit_name == "bare" else 0)
		p.set_physics_process(false)
		await t.frames(30)
		var girdle: Variant = skin.arm.get("girdle") if skin.arm != null else null
		for move: Array in [["jog", Vector3(0, 0, -p.walk_speed)], ["sprint", Vector3(0, 0, -p.sprint_speed)],
				["strafe", Vector3(-p.walk_speed, 0, 0)], ["back", Vector3(0, 0, p.walk_speed)]]:
			p.cmd.sprint = move[0] == "sprint"
			# The clips' own shoulders first, to measure against.
			if girdle != null:
				girdle.enabled = false
			var clip := await measure(t, p, skin, move[1])
			if girdle != null:
				girdle.enabled = true
			var got := await measure(t, p, skin, move[1])
			var rest: Array = [clip["mid0"], clip["mid1"]]
			print("  %s %s (clip alone): swings %.0f/%.0f, out %.0f/%.0f, elbow %.0f/%.0f, shoulder %.1f/%.1f cm, against leg %.2f/%.2f" % [kit_name, move[0],
					clip["swing0"], clip["swing1"], clip["out0"], clip["out1"], clip["elbow0"], clip["elbow1"], clip["travel0"], clip["travel1"], clip["oppose0"], clip["oppose1"]])
			print("  %s %s: upper arm swings %.0f/%.0f deg, out %.0f/%.0f, elbow bends through %.0f/%.0f, shoulder travels %.1f/%.1f cm, arm against leg %.2f/%.2f, chest against hips %.0f deg" % [
					kit_name, move[0], got["swing0"], got["swing1"], got["out0"], got["out1"], got["elbow0"], got["elbow1"],
					got["travel0"], got["travel1"], got["oppose0"], got["oppose1"], got["twist"]])
			_check(t, kit_name, move[0], got, rest, [clip["oppose0"], clip["oppose1"]])
		raid.queue_free()
		await t.frames(5)
	Look.enabled = false


## Runs `p` in place at `velocity` (the actor's frame) for a few strides and
## measures, in degrees, each arm's swing in the chest's frame.
static func measure(t: Node, p: Actor, skin: Node, velocity: Vector3) -> Dictionary:
	var skeleton: Skeleton3D = skin._skeleton
	var hips := skeleton.find_bone("Hips")
	var chest := skeleton.find_bone("Chest")
	var arms := []
	for side in ["L", "R"]:
		arms.append([skeleton.find_bone("UpperArm." + side), skeleton.find_bone("LowerArm." + side),
				skeleton.find_bone("Wrist." + side), skeleton.find_bone("Shoulder." + side),
				skeleton.find_bone("UpperLeg." + side), skeleton.find_bone("LowerLeg." + side)])
	p.velocity = p.global_basis * velocity
	await t.frames(60)
	var swing := [[], []]
	var out := [[], []]
	var elbow := [[], []]
	var collar := [[], []]
	var thigh := [[], []]
	var twist := []
	var read := func() -> void:
		var c := skeleton.get_bone_global_pose(chest).basis.orthonormalized()
		# The chest's frame: up its bone, ahead the body's front.
		var up := c.y.normalized()
		var ahead := (skeleton.global_basis.inverse() * -p.global_basis.z).normalized()
		ahead = (ahead - up * ahead.dot(up)).normalized()
		var right := ahead.cross(up).normalized()
		# The chest against the hips: the line across the shoulders against
		# the line across the hip joints, seen from above.
		var across_hips := skeleton.get_bone_global_pose(arms[1][4]).origin - skeleton.get_bone_global_pose(arms[0][4]).origin
		var across_chest := skeleton.get_bone_global_pose(arms[1][0]).origin - skeleton.get_bone_global_pose(arms[0][0]).origin
		twist.append(rad_to_deg(Vector2(across_hips.x, across_hips.z).angle_to(Vector2(across_chest.x, across_chest.z))))
		for s in 2:
			var a: Array = arms[s]
			if a.has(-1):
				continue
			var sh := skeleton.get_bone_global_pose(a[0]).origin
			var el := skeleton.get_bone_global_pose(a[1]).origin
			var wr := skeleton.get_bone_global_pose(a[2]).origin
			var d := (el - sh).normalized()
			# Ahead (+) or back (-) of the trunk, in the plane of ahead and up.
			swing[s].append(rad_to_deg(atan2(d.dot(ahead), -d.dot(up))))
			# Out to its own side (+) or across (-).
			var side := -1.0 if s == 0 else 1.0
			out[s].append(rad_to_deg(asin(clampf(d.dot(right) * side, -1.0, 1.0))))
			elbow[s].append(180.0 - rad_to_deg((sh - el).angle_to(wr - el)))
			# How far the shoulder joint moves off its average spot on the
			# chest (cm), which only the collarbone can move.
			collar[s].append(c.inverse() * (sh - skeleton.get_bone_global_pose(chest).origin) * 100.0)
			var hip_at := skeleton.get_bone_global_pose(a[4]).origin
			var knee_at := skeleton.get_bone_global_pose(a[5]).origin
			var dl := (knee_at - hip_at).normalized()
			thigh[s].append(rad_to_deg(atan2(dl.dot(ahead), -dl.dot(up))))
	skeleton.skeleton_updated.connect(read)
	await t.frames(90)
	skeleton.skeleton_updated.disconnect(read)
	var forth := [0.0, 0.0]
	for s in 2:
		var mid := Vector3.ZERO
		for v: Vector3 in collar[s]:
			mid += v / maxf(collar[s].size(), 1)
		forth[s] = mid
		var spread := []
		for v: Vector3 in collar[s]:
			spread.append(v.distance_to(mid))
		collar[s] = spread
	var got := {}
	for s in 2:
		got["swing%d" % s] = _span(swing[s])
		got["out%d" % s] = _max(out[s])
		got["elbow%d" % s] = _span(elbow[s])
		got["travel%d" % s] = _max(collar[s])
		got["mid%d" % s] = forth[s]
		# Each arm against the leg on its own side: real gait swings them
		# in opposition, a correlation near -1.
		got["oppose%d" % s] = _corr(swing[s], thigh[s])
	got["twist"] = _span(twist)
	return got


## The free arms (both bare, a pistol's off arm in a sprint) running ahead,
## against real running: each upper arm still swings against the leg on its
## side as much as the clip has it,
## the elbow opens and closes with the swing (real runners about 30 to 50
## deg; the clips held it within 15), the shoulder goes with the arm (the
## pack's clips never move a collarbone: about 1 cm), the elbows stay in
## near the trunk (the sprint clip flared them 33 to 45 deg out), and the
## shoulders' average spot stays where they rest, so following the arms
## never hunches the body. A gun's hands and a melee stance are held by
## their own holds (`WeaponArm`), so only their free arms are measured.
static func _check(t: Node, kit: String, move: String, got: Dictionary, rest: Array, clip_oppose: Array) -> void:
	var arms: Array[int] = []
	if kit == "bare" and move in ["jog", "sprint"]:
		arms = [0, 1]
	elif kit == "pistol" and move == "sprint":
		arms = [0]
	for s in arms:
		var arm := "left arm" if s == 0 else "right arm"
		# How well the swing opposes the leg is the clip's timing (the
		# sprint keyed in #554 measures about -0.25, its arms well behind
		# the legs' phase; real running is near -1): following the arms
		# must keep it.
		t.check(got["oppose%d" % s] <= clip_oppose[s] + 0.05, "%s %s: the %s still swings against the leg on its side (%.2f, the clip %.2f)" % [kit, move, arm,
				got["oppose%d" % s], clip_oppose[s]])
		t.check(got["elbow%d" % s] >= 25.0, "%s %s: the %s's elbow bends through %.0f deg with the swing (at least 25)" % [kit, move, arm, got["elbow%d" % s]])
		t.check(got["travel%d" % s] >= 2.0, "%s %s: the %s's shoulder goes with it, %.1f cm (at least 2)" % [kit, move, arm, got["travel%d" % s]])
		t.check(got["out%d" % s] <= 32.0, "%s %s: the %s's elbow stays in, %.0f deg out at most (at most 32)" % [kit, move, arm, got["out%d" % s]])
		var drift: float = (got["mid%d" % s] as Vector3).distance_to(rest[s])
		t.check(drift <= 1.5, "%s %s: the %s's shoulder keeps its place on average, %.1f cm off (at most 1.5)" % [kit, move, arm, drift])


static func _span(v: Array) -> float:
	return _max(v) - _min(v) if not v.is_empty() else 0.0


static func _min(v: Array) -> float:
	var m := INF
	for x: float in v:
		m = minf(m, x)
	return m if not v.is_empty() else 0.0


static func _max(v: Array) -> float:
	var m := -INF
	for x: float in v:
		m = maxf(m, x)
	return m if not v.is_empty() else 0.0


static func _mean(v: Array) -> float:
	var s := 0.0
	for x: float in v:
		s += x
	return s / maxf(v.size(), 1)


static func _corr(a: Array, b: Array) -> float:
	if a.size() != b.size() or a.size() < 2:
		return 0.0
	var ma := _mean(a)
	var mb := _mean(b)
	var sab := 0.0
	var saa := 0.0
	var sbb := 0.0
	for i in a.size():
		sab += (a[i] - ma) * (b[i] - mb)
		saa += (a[i] - ma) * (a[i] - ma)
		sbb += (b[i] - mb) * (b[i] - mb)
	return sab / sqrt(maxf(saa * sbb, 1e-9))
