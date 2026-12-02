extends RefCounted
## The run reads grounded (Caleb: it looked hoppy, and what is on the back
## swung about): on the Test Range a dressed body with a rifle slung and a
## jetpack on runs in place at the jog's pace and flat out, and its hips'
## rise and fall, how far both feet leave the ground at once, how far the
## chest turns about its average and how far the slung rifle and the pack
## travel are measured over a few strides (`Locomotion.run_settle`). See it
## with `visual_check.tscn -- <dir> --run-feel-only`.

const ArmScript := preload("res://core/visual/weapon_arm.gd")

## Upper bounds, in metres and degrees, and the least share of the time a
## foot is down, for the jog and the sprint, set from real running (Caleb:
## make it look like real running and jogging): the body rises and falls
## about 6 to 9 cm at a jog and about 6 cm faster, a jogger has a foot
## down about 70 to 80% of the time and a sprinter about half, and the
## chest turns about 15 to 25 deg end to end. Before the settle the jog
## measured 0.077 m, 0.30 m, 17 deg, 0.045 m and 27%, the sprint 0.122 m,
## 0.235 m, 32 deg, 0.067 m and 34%.
const LIMITS := {
	"jog": {"hips": 0.07, "flight": 0.08, "chest": 12.0, "back": 0.04, "ground": 0.65},
	"sprint": {"hips": 0.065, "flight": 0.12, "chest": 17.0, "back": 0.045, "ground": 0.5},
}


static func run(t: Node) -> void:
	print("The run reads grounded")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine", "jetpack_mk1"])
	await t.frames(20)
	var p := raid.player
	var skin: Node = p.get_node_or_null("Skin")
	if skin == null or skin._skeleton == null:
		t.check(false, "the player wears a skinned model")
		Look.enabled = false
		raid.queue_free()
		return
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	p.set_physics_process(false)
	await t.frames(30)
	for gait: String in ["jog", "sprint"]:
		var speed: float = p.walk_speed if gait == "jog" else p.sprint_speed
		var got := await measure(t, p, skin, speed)
		var limits: Dictionary = LIMITS[gait]
		print("  %s: hips %.3f m, flight %.3f m, chest %.1f deg, back %.3f m, a foot down %.0f%% (%s)" % [gait,
				got["hips"], got["flight"], got["chest"], got["back"], got["ground"] * 100.0, got["clip"]])
		t.check(got["hips"] <= limits["hips"], "%s: the hips rise and fall %.3f m (at most %.2f)" % [gait, got["hips"], limits["hips"]])
		t.check(got["flight"] <= limits["flight"], "%s: both feet leave the ground by %.3f m (at most %.2f)" % [gait, got["flight"], limits["flight"]])
		t.check(got["chest"] <= limits["chest"], "%s: the chest turns %.1f deg about its average (at most %.0f)" % [gait, got["chest"], limits["chest"]])
		t.check(got["ground"] >= limits["ground"], "%s: a foot is down %.0f%% of the time (at least %.0f%%)" % [gait,
				got["ground"] * 100.0, limits["ground"] * 100.0])
		t.check(got["back"] <= limits["back"], "%s: what is on the back travels %.3f m (at most %.2f)" % [gait, got["back"], limits["back"]])
	Look.enabled = false
	raid.queue_free()


## Runs `p` in place at `speed` for a few strides and measures how its body
## moves, in the actor's frame: {"hips", "flight", "chest", "back", "clip"}.
static func measure(t: Node, p: Actor, skin: Node, speed: float) -> Dictionary:
	var skeleton: Skeleton3D = skin._skeleton
	var hips := skeleton.find_bone("Hips")
	var chest := skeleton.find_bone("Chest")
	# A foot's lowest point is its heel or its toe.
	var feet := [skeleton.find_bone("Foot.L"), skeleton.find_bone("Foot.R")]
	for foot in feet.duplicate():
		feet.append_array(skeleton.get_bone_children(foot))
	p.velocity = -p.global_basis.z * speed
	await t.frames(60)
	var hip_y: Array[float] = []
	var low_y: Array[float] = []
	var chests: Array[Basis] = []
	var backs: Array[Vector3] = []
	# The pose is read as the last thing done to it: a modifier's work is
	# gone again by the time the frame is over.
	var probe: SkeletonModifier3D = ArmScript.Hook.new()
	probe.name = "RunFeelProbe"
	probe.run = func() -> void:
		var to_actor := p.global_transform.affine_inverse() * skeleton.global_transform
		hip_y.append((to_actor * skeleton.get_bone_global_pose(hips)).origin.y)
		var low := INF
		for foot: int in feet:
			low = minf(low, (to_actor * skeleton.get_bone_global_pose(foot)).origin.y)
		low_y.append(low)
		chests.append((to_actor * skeleton.get_bone_global_pose(chest)).basis.orthonormalized())
	skeleton.add_child(probe)
	for i in 90:
		await t.frames(1)
		var worn := Vector3.ZERO
		var count := 0
		for node: Variant in skin._stowed.values() + skin._rig_holders:
			if node is Node3D and is_instance_valid(node) and (node as Node3D).is_visible_in_tree():
				worn += p.to_local((node as Node3D).global_position)
				count += 1
		backs.append(worn / maxf(count, 1))
	probe.queue_free()
	# Against the average lie, not the first frame's.
	var mean := chests[0].get_rotation_quaternion()
	var sum := Vector4.ZERO
	for b in chests:
		var q := b.get_rotation_quaternion()
		if q.dot(mean) < 0.0:
			q = -q
		sum += Vector4(q.x, q.y, q.z, q.w)
	sum = sum.normalized()
	var avg := Quaternion(sum.x, sum.y, sum.z, sum.w)
	var turn := 0.0
	for b in chests:
		turn = maxf(turn, rad_to_deg(avg.angle_to(b.get_rotation_quaternion())))
	var centre := Vector3.ZERO
	for at in backs:
		centre += at
	centre /= backs.size()
	var travel := 0.0
	for at in backs:
		travel = maxf(travel, at.distance_to(centre))
	var clip: String = skin.locomotion.current_anim if skin.locomotion else ""
	p.velocity = Vector3.ZERO
	await t.frames(30)
	# A foot is down while the lowest point of either is within 4 cm of
	# the lowest it gets.
	var floor_y: float = low_y.min()
	var down := 0
	for y in low_y:
		if y <= floor_y + 0.04:
			down += 1
	return {"hips": hip_y.max() - hip_y.min(), "flight": low_y.max() - low_y.min(), "chest": turn, "back": travel,
			"ground": float(down) / maxf(low_y.size(), 1), "clip": clip}
