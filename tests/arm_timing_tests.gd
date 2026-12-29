extends RefCounted
## The parts of a running body keep their own time (bodies-and-animation.md
## "The run's key poses"):
## - a free arm on the jog and the sprint is no stiff paddle: as in the
##   captured runners (`tools/blender/clips/mocap/cmu_run.json`), its elbow is
##   straightest as the hand passes the hip going back, bends again behind the
##   body, and the hand trails the forearm a little on a loose wrist;
## - the head stays steady over every gait, empty-handed and with a rifle;
## - every gait clip joins its own start with no jump and no jolt.

const ArmScript := preload("res://core/visual/weapon_arm.gd")
const Human := preload("res://core/visual/human.gd")

## How far before the arm is furthest back (share of a stride) the elbow is
## straightest; the captured runners' is about 0.25.
const OPENS := [0.08, 0.32]
## How much more the elbow is bent (degrees) at the back than passing the hip.
const BENDS_AGAIN := 3.0
## How far the hand swings on the wrist over a stride (degrees): loose, never floppy.
const WRIST := [8.0, 30.0]
## The most the head turns or nods (degrees), tips to the side (degrees), and
## rides up and down (m) over a stride.
const HEAD_TURN := 2.5
const HEAD_TIP := 5.0
const HEAD_RIDE := 0.07
## The most a bone is off between a clip's end and its start (degrees).
const GAP := 0.5
## How each gait goes (m/s, x right, z back); the jog and the sprint are the player's own.
const GAITS := {"walk": Vector3(0, 0, -1.5), "slow": Vector3(0, 0, -3.3), "jog": Vector3.ZERO, "sprint": Vector3.ZERO,
	"back": Vector3(0, 0, 6), "strafe": Vector3(6, 0, 0)}


static func run(t: Node) -> void:
	print("Arms, head and loops keep their time on the run")
	Look.enabled = true
	_loops(t)
	for kit: String in ["empty hands", "rifle"]:
		await _gaits(t, kit)
	Look.enabled = false


static func _gaits(t: Node, kit: String) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"] if kit == "rifle" else [])
	await t.frames(20)
	var p := raid.player
	var skin: Node = p.get_node_or_null("Skin")
	if skin == null or skin._skeleton == null:
		t.check(false, "the player wears a skinned model")
		raid.queue_free()
		return
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(0 if kit == "rifle" else -1)
	p.set_physics_process(false)
	await t.frames(60)
	for gait: String in GAITS:
		var way: Vector3 = GAITS[gait]
		if way == Vector3.ZERO:
			way = Vector3(0, 0, -(p.sprint_speed if gait == "sprint" else p.walk_speed))
		p.velocity = p.global_basis * way
		await t.frames(80)
		var seen := Seen.new(p, skin._skeleton)
		await t.frames(125)
		seen.probe.queue_free()
		var name := "%s, %s" % [gait, kit]
		t.check(seen.spread("yaw") <= HEAD_TURN and seen.spread("nod") <= HEAD_TURN, "%s: the head stays on its aim (turns %.1f, nods %.1f deg)"
				% [name, seen.spread("yaw"), seen.spread("nod")])
		t.check(seen.spread("tip") <= HEAD_TIP, "%s: and hardly tips to the side (%.1f deg)" % [name, seen.spread("tip")])
		t.check(seen.spread("ride") <= HEAD_RIDE, "%s: and rides no more than %.0f cm (%.1f)" % [name, HEAD_RIDE * 100.0, seen.spread("ride") * 100.0])
		if kit != "rifle" and gait in ["jog", "sprint"]:
			for side: String in ["L", "R"]:
				_arm(t, "%s %s" % [name, side], seen.rows["arm." + side], seen.rows["elbow." + side], seen.spread("wrist." + side))
	raid.queue_free()
	await t.frames(2)


## Where in the arm's swing its elbow opens and bends.
static func _arm(t: Node, name: String, arm: Array, elbow: Array, wrist: float) -> void:
	# Each time the arm is furthest back, and the stride between them.
	var backs: Array[int] = []
	var middle: float = (arm.min() + arm.max()) * 0.5
	for i in range(1, arm.size() - 1):
		if arm[i] < middle and arm[i] < arm[i - 1] and arm[i] <= arm[i + 1]:
			backs.append(i)
	if backs.size() < 3:
		t.check(false, "%s: the arm swings (%d times)" % [name, backs.size()])
		return
	var stride := float(backs[-1] - backs[0]) / (backs.size() - 1)
	var opens := 0.0
	var again := 0.0
	for at: int in backs.slice(1):
		# The straightest it is in the stride round this one.
		var best := at
		for i in range(at - int(stride * 0.6), mini(at + int(stride * 0.4), elbow.size())):
			if elbow[i] < elbow[best]:
				best = i
		opens += (at - best) / stride
		again += elbow[at] - elbow[best]
	opens /= backs.size() - 1
	again /= backs.size() - 1
	t.check(opens >= OPENS[0] and opens <= OPENS[1], "%s: the elbow is straightest as the hand passes the hip going back (%.2f of a stride before the arm is furthest back)"
			% [name, opens])
	t.check(again >= BENDS_AGAIN, "%s: and bends again behind the body (%.1f deg)" % [name, again])
	t.check(wrist >= WRIST[0] and wrist <= WRIST[1], "%s: the hand trails on a loose wrist (%.1f deg, %.0f to %.0f)" % [name, wrist, WRIST[0], WRIST[1]])


static func _loops(t: Node) -> void:
	var appearance: Dictionary = Human.for_name("Runner")
	appearance["build"] = "m"
	var rig: Node3D = Human.build(Look, appearance)
	var player := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip: String in Look.GAIT_CLIPS:
		var anim := player.get_animation(clip)
		var steps := int(round(anim.length * 60.0))
		var gap := 0.0
		var jolt := 0.0
		var inside := 0.0
		for track in anim.get_track_count():
			if anim.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var turns: Array[Quaternion] = []
			for i in steps + 1:
				turns.append(anim.rotation_track_interpolate(track, minf(anim.length * i / steps, anim.length - 0.00001)))
			gap = maxf(gap, rad_to_deg(turns[0].angle_to(turns[steps])))
			var speed: Array[Vector3] = []
			for i in steps:
				var by := turns[i + 1] * turns[i].inverse()
				speed.append(Vector3(by.x, by.y, by.z) * signf(by.w))
			for i in steps:
				var change := (speed[i] - speed[i - 1]).length()
				if i == 0:
					jolt = maxf(jolt, change)
				else:
					inside = maxf(inside, change)
		t.check(gap <= GAP, "%s ends where it starts (%.2f deg off)" % [clip, gap])
		t.check(jolt <= inside * 1.1, "%s: no limb jolts where it comes round (%.0f%% of its hardest change elsewhere)" % [clip, jolt / maxf(inside, 0.0001) * 100.0])
	rig.free()


## The body as shown, a tick at a time.
class Seen:
	var rows := {}
	var probe: SkeletonModifier3D
	var _actor: Actor
	var _bones: Skeleton3D

	func _init(actor: Actor, bones: Skeleton3D) -> void:
		_actor = actor
		_bones = bones
		probe = ArmScript.Hook.new()
		probe.run = note
		bones.add_child(probe)

	func spread(what: String) -> float:
		return rows[what].max() - rows[what].min()

	func _add(what: String, value: float) -> void:
		if not rows.has(what):
			rows[what] = []
		rows[what].append(value)

	func note() -> void:
		var into := _actor.global_transform.affine_inverse() * _bones.global_transform
		var at := func(bone: String) -> Vector3: return (into * _bones.get_bone_global_pose(_bones.find_bone(bone))).origin
		var head := _bones.find_bone("Head")
		var turn := (into.basis * _bones.get_bone_global_pose(head).basis).orthonormalized() \
				* (into.basis * _bones.get_bone_global_rest(head).basis).orthonormalized().inverse()
		var ahead := turn * Vector3.FORWARD
		_add("yaw", rad_to_deg(atan2(-ahead.x, -ahead.z)))
		_add("nod", rad_to_deg(asin(clampf(ahead.y, -1.0, 1.0))))
		_add("tip", rad_to_deg(asin(clampf((turn * Vector3.RIGHT).y, -1.0, 1.0))))
		_add("ride", (at.call("Head") as Vector3).y)
		for side: String in ["L", "R"]:
			var upper: Vector3 = at.call("LowerArm." + side) - at.call("UpperArm." + side)
			var fore: Vector3 = at.call("Wrist." + side) - at.call("LowerArm." + side)
			_add("arm." + side, rad_to_deg(atan2(-upper.z, -upper.y)))
			_add("elbow." + side, rad_to_deg(upper.angle_to(fore)))
			# The hand against the forearm, about the elbow's own hinge.
			var hand := _bones.get_bone_global_pose(_bones.find_bone("Wrist." + side)).basis.orthonormalized()
			var arm := _bones.get_bone_global_pose(_bones.find_bone("LowerArm." + side)).basis.orthonormalized()
			var hinge := into.basis.orthonormalized().inverse() * upper.cross(fore).normalized()
			var way := (arm * Vector3.UP).normalized()
			var points := (hand * Vector3.UP).normalized()
			_add("wrist." + side, rad_to_deg(way.signed_angle_to((points - hinge * points.dot(hinge)).normalized(), hinge)))
