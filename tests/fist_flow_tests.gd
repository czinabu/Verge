extends RefCounted
## How the bare hands' blows look on the body (`tools/blender/clips/fists.py`,
## `MeleeClips`): a punch goes out to a straight arm, standing and at a run,
## the other fist stays home in front of the chest, no arm whirls between
## blows, the feet step under a string instead of sliding, the stance
## between blows is never a held frame, and a guard is told from it.

const BONES := ["UpperArm.L", "LowerArm.L", "Wrist.L", "UpperArm.R", "LowerArm.R", "Wrist.R", "Head"]

static var _seen := {}


static func run(t: Node) -> void:
	print("Bare hands in motion")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	await t.frames(10)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p.max_stamina = 100000.0
	p.stamina = p.max_stamina
	p._draw_weapon(Actor.FISTS)
	await t.frames(40)
	var skin := p.get_node_or_null("Skin")
	var clips: Node = skin.get("clips") if skin != null else null
	t.check(clips != null and clips.clip == "Verge_Fists_Ready", "the bare hands stand in their stance")
	if clips == null:
		Look.enabled = false
		raid.queue_free()
		return
	var skeleton: Skeleton3D = clips.skeleton
	var toes: Array = clips.locomotion.get("_toes")
	# Read as posed: the skeleton puts its bones back after its modifiers.
	var look := func() -> void:
		var to_actor := p.global_transform.affine_inverse() * skeleton.global_transform
		for bone_name: String in BONES:
			var bone := skeleton.find_bone(bone_name)
			if bone >= 0:
				_seen[bone_name] = to_actor * skeleton.get_bone_global_pose(bone).origin
		for i in 2:
			_seen["toe%d" % i] = skeleton.global_transform * skeleton.get_bone_global_pose(toes[i]).origin
	skeleton.skeleton_updated.connect(look)
	await t.frames(5)

	var low := INF
	var high := -INF
	for i in 80:
		await t.frames(1)
		var y: float = _seen["Wrist.L"].y
		low = minf(low, y)
		high = maxf(high, y)
	t.check(high - low > 0.006 and high - low < 0.06, "the stance breathes and shifts, never a held frame (%.3f m)" % (high - low))
	t.check(_seen["Wrist.L"].y > 1.2 and _seen["Wrist.R"].y > 1.2, "with both fists up by the chin, not at the belly")
	var stood := _seen.duplicate()

	var still := await _string(t, p, Vector2.ZERO)
	t.check(still["left"] > 0.9 and still["right"] > 0.9,
			"the jab and the cross go out to a nearly straight arm (%.2f, %.2f of it)" % [still["left"], still["right"]])
	t.check(still["behind"] > 0.1, "neither fist ever goes back behind the body (%.2f m ahead at least)" % still["behind"])
	t.check(still["whirl"] < 1.2, "no arm whirls round between blows (%.2f rad in a frame at most)" % still["whirl"])
	t.check(still["slide"] < 0.03, "a foot on the ground stays where it stands (%.3f m in a frame at most)" % still["slide"])
	t.check(still["steps"] >= 2, "and both step after the body (%d steps)" % still["steps"])

	await t.frames(60)
	p.cmd.secondary = true
	await t.frames(30)
	t.check(clips.clip == "Verge_Fists_Guard" and stood["Head"].y - _seen["Head"].y > 0.04
			and _seen["Wrist.R"].y - _seen["Head"].y > stood["Wrist.R"].y - stood["Head"].y + 0.05,
			"a guard shows: the body sinks and the fists come up in front of the face")
	p.cmd.secondary = false
	await t.frames(40)

	p.cmd.move = Vector2(0, 1)
	await t.frames(50)
	var run := await _string(t, p, Vector2(0, 1))
	p.cmd.move = Vector2.ZERO
	t.check(run["left"] > 0.88 and run["right"] > 0.88,
			"thrown at a run they still go out all the way (%.2f, %.2f)" % [run["left"], run["right"]])
	t.check(run["whirl"] < 1.2, "without a whirl either (%.2f rad)" % run["whirl"])

	skeleton.skeleton_updated.disconnect(look)
	_seen.clear()
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


## Three taps 14 ticks apart, watched for 60: how straight each arm went (a
## share of its length), the least a fist was ahead of the body, the most an
## upper arm or forearm turned in a tick, the most a foot on the ground slid
## in one, and the steps taken.
static func _string(t: Node, p: Actor, move: Vector2) -> Dictionary:
	var out := {"left": 0.0, "right": 0.0, "behind": INF, "whirl": 0.0, "slide": 0.0, "steps": 0}
	var last := {}
	var up := [false, false]
	var ground := minf(_seen["toe0"].y, _seen["toe1"].y)
	for i in 60:
		p.cmd.move = move
		p.cmd.primary_pressed = i in [0, 14, 28]
		await t.frames(1)
		p.cmd.primary_pressed = false
		for side: String in ["L", "R"]:
			var s: Vector3 = _seen["UpperArm." + side]
			var e: Vector3 = _seen["LowerArm." + side]
			var w: Vector3 = _seen["Wrist." + side]
			var key := "left" if side == "L" else "right"
			out[key] = maxf(out[key], s.distance_to(w) / maxf(s.distance_to(e) + e.distance_to(w), 0.001))
			out["behind"] = minf(out["behind"], -w.z)
			for bone: Array in [["u" + side, e - s], ["f" + side, w - e]]:
				if last.has(bone[0]):
					out["whirl"] = maxf(out["whirl"], (last[bone[0]] as Vector3).angle_to(bone[1]))
				last[bone[0]] = bone[1]
		for foot in 2:
			var at: Vector3 = _seen["toe%d" % foot]
			var lifted := at.y > ground + 0.006
			if lifted and not up[foot]:
				out["steps"] += 1
			var before: Variant = last.get("toe%d" % foot)
			if before != null and not lifted and not up[foot]:
				out["slide"] = maxf(out["slide"], Vector2(at.x - before.x, at.z - before.z).length())
			up[foot] = lifted
			last["toe%d" % foot] = at
	return out
