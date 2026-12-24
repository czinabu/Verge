extends RefCounted
## Canonical Y-up player skeleton (`Root == IDENTITY`), the helper bones the
## limbs' skin follows (`JointLimits.HELPERS`, placed by
## `apply_helper_bones`), limbs that keep their thickness however far they
## bend and turn, a limb that comes to rest after a leap, distributed spine turns, and rigid-cluster
## armor plate conforming (`ArmorModel.conform`).
## `-- --groups skeleton_twist` runs just these.

const ActorScript := preload("res://core/actor/actor.gd")
const ActorSkin := preload("res://core/visual/actor_skin.gd")
const ArmorModel := preload("res://core/visual/armor_model.gd")
const Human := preload("res://core/visual/human.gd")
const JointLimits := preload("res://core/visual/joint_limits.gd")

## Hard bends a person's joints make: [bone, flex, side, twist (degrees, as
## `JointLimits._read` has them; the right side's, the twist the way the
## bone turns furthest), the bones the limb runs along, what to call it].
const BENDS := [
	["UpperArm.R", 80.0, 0.0, 80.0, ["Shoulder.R", "UpperArm.R", "LowerArm.R"], "shoulder"],
	["LowerArm.R", 140.0, 0.0, 0.0, ["UpperArm.R", "LowerArm.R", "Wrist.R"], "elbow"],
	["LowerArm.R", 90.0, 0.0, 150.0, ["UpperArm.R", "LowerArm.R", "Wrist.R"], "forearm"],
	["UpperLeg.R", 100.0, 0.0, 45.0, ["Hips", "UpperLeg.R", "LowerLeg.R"], "hip"],
	["LowerLeg.R", 140.0, 0.0, 0.0, ["UpperLeg.R", "LowerLeg.R", "Foot.R"], "knee"],
]
## The least a limb round a bent joint may keep of its thickness at rest.
const KEPT := 0.88


static func run(t: Node) -> void:
	print("Skeleton: canonical root, helper bones, limbs that keep their shape, rigid armor")
	for build: String in Human.BUILDS:
		var rig: Node3D = (load(Human.rig_path(build)) as PackedScene).instantiate()
		var skel := rig.find_child("Skeleton3D", true, false) as Skeleton3D
		t.check(skel != null, "%s has a Skeleton3D" % build)
		if skel == null:
			rig.free()
			continue
		var root_idx := skel.find_bone("Root")
		t.check(root_idx >= 0 and skel.get_bone_rest(root_idx).is_equal_approx(Transform3D.IDENTITY),
				"%s Root rest is canonical Y-up IDENTITY" % build)
		var lacks := []
		for side: String in [".L", ".R"]:
			for spec: Array in JointLimits.HELPERS:
				var bone := skel.find_bone(spec[0] + side)
				var half := skel.find_bone(spec[1] + side)
				if half < 0 or skel.get_bone_parent(half) != skel.get_bone_parent(bone) \
						or not skel.get_bone_rest(half).is_equal_approx(skel.get_bone_rest(bone)):
					lacks.append(spec[1] + side)
				for twist: String in spec[2]:
					var at := skel.find_bone(twist + side)
					if at < 0 or skel.get_bone_parent(at) != bone or not skel.get_bone_rest(at).is_equal_approx(Transform3D.IDENTITY):
						lacks.append(twist + side)
		t.check(lacks.is_empty(), "%s carries every helper bone where its limb is (%s)" % [build, lacks])

		var part_body := skel.get_node_or_null("PartBody") as MeshInstance3D
		var part_legs := skel.get_node_or_null("PartLegs") as MeshInstance3D
		var has_custom0 := part_body != null and part_legs != null \
				and (part_body.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0] != null \
				and (part_legs.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0] != null
		t.check(has_custom0, "%s preserves ARRAY_CUSTOM0 on PartBody and PartLegs" % build)

		var twist_weighted := _has_twist_weights(part_body) and _has_twist_weights(part_legs)
		t.check(twist_weighted, "%s distributes smooth vertex weights onto twist bones" % build)
		_check_thickness(t, skel, build)
		if build == "m":
			_check_helpers(t, skel)
			_check_leaps(t, skel)
			_check_rigid_armor(t, skel, part_body)
		rig.free()

	await _check_bracer_attachment(t)


static func _has_twist_weights(mi: MeshInstance3D) -> bool:
	if mi == null or mi.mesh == null or mi.skin == null:
		return false
	var twist_binds := {}
	for i in mi.skin.get_bind_count():
		if "Twist." in String(mi.skin.get_bind_name(i)):
			twist_binds[i] = true
	if twist_binds.is_empty():
		return false
	var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	for k in bones.size():
		if twist_binds.has(bones[k]) and weights[k] > 0.05:
			return true
	return false


static func _check_helpers(t: Node, skel: Skeleton3D) -> void:
	var limits := JointLimits.new()
	skel.add_child(limits)
	t.check(limits.setup(skel), "JointLimits sets up on the human rig")
	var turned := func(bone: String) -> float:
		return rad_to_deg(JointLimits._twist_y(skel.get_bone_pose_rotation(skel.find_bone(bone))))
	for bone: Array in [["Wrist.R", 90.0], ["UpperArm.R", 60.0], ["LowerArm.R", 60.0]]:
		var at := skel.find_bone(bone[0])
		skel.set_bone_pose_rotation(at, skel.get_bone_rest(at).basis.get_rotation_quaternion()
				* Quaternion(Vector3.UP, deg_to_rad(bone[1])))
	limits.apply_helper_bones(skel)
	t.check(absf(turned.call("UpperArmTwist.R") + 60.0) < 1.0 and absf(turned.call("UpperArmTwistMid.R") + 30.0) < 1.0,
			"a turned upper arm leaves the shoulder's skin where it was")
	t.check(absf(turned.call("LowerArmTwistA.R") + 60.0) < 1.0 and absf(turned.call("LowerArmTwist.R") - 72.0) < 1.0,
			"a turned forearm leaves the elbow's skin where it was, and its end follows the hand")
	skel.reset_bone_poses()
	skel.remove_child(limits)
	limits.free()


## Each hard bend, its skin worked out as the renderer does.
static func _check_thickness(t: Node, skel: Skeleton3D, build: String) -> void:
	var limits := JointLimits.new()
	skel.add_child(limits)
	limits.setup(skel)
	for bend: Array in BENDS:
		var joint: JointLimits.Joint = null
		for limb in limits._limbs:
			for each: JointLimits.Joint in [limb.upper, limb.hinge]:
				if each.name == bend[0]:
					joint = each
		var line := func() -> Array:
			var out := []
			for bone: String in bend[4]:
				out.append(_place(skel, skel.find_bone(bone)).origin)
			return out
		skel.reset_bone_poses()
		var rest_line: Array = line.call()
		var far := joint.twist.y if joint.twist.y > -joint.twist.x + 0.01 or absf(joint.twist.x + joint.twist.y) < 0.01 else joint.twist.x
		skel.set_bone_pose_rotation(joint.bone, joint.rest
				* JointLimits._swing_of(joint, deg_to_rad(bend[1]), deg_to_rad(bend[2]))
				* Quaternion(Vector3.UP, deg_to_rad(bend[3]) * signf(far)))
		limits.apply_helper_bones(skel)
		var bent_line: Array = line.call()
		var shares: Array[float] = []
		for part: String in ["PartBody", "PartLegs"]:
			var mi := skel.get_node(part) as MeshInstance3D
			var arrays := mi.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var moves: Array[Transform3D] = []
			for i in mi.skin.get_bind_count():
				var bind_name := mi.skin.get_bind_name(i)
				var bone := skel.find_bone(bind_name) if bind_name != &"" else mi.skin.get_bind_bone(i)
				moves.append(_place(skel, bone) * mi.skin.get_bind_pose(i))
			for v in points.size():
				# The skin within a hand's width of the joint, on this limb.
				if points[v].distance_to(rest_line[1]) > 0.14 or points[v].x * (rest_line[1] as Vector3).x < 0.0:
					continue
				var was := _off_line(points[v], rest_line)
				if was < 0.015:
					continue
				var at := Vector3.ZERO
				for k in 4:
					if weights[v * 4 + k] > 0.0:
						at += moves[bones[v * 4 + k]] * points[v] * weights[v * 4 + k]
				shares.append(_off_line(at, bent_line) / was)
		shares.sort()
		var kept := shares[shares.size() / 2] if not shares.is_empty() else 0.0
		t.check(kept >= KEPT, "%s: a bent and turned %s keeps its thickness (%.2f of it)" % [build, bend[5], kept])
	skel.reset_bone_poses()
	skel.remove_child(limits)
	limits.free()


## A bone's pose in the skeleton's space, worked out here: out of the tree
## the skeleton does not bring its own up to date.
static func _place(skel: Skeleton3D, bone: int) -> Transform3D:
	var at := skel.get_bone_pose(bone)
	var parent := skel.get_bone_parent(bone)
	return at if parent < 0 else _place(skel, parent) * at


static func _off_line(p: Vector3, line: Array) -> float:
	return minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, line[0], line[1])),
			p.distance_to(Geometry3D.get_closest_point_to_segment(p, line[1], line[2])))


## A pose that leaps (a thigh turned most of the way round between two
## frames) and then holds still: the limb comes round to it and stays. It
## used to go on spinning for as long as the pose held.
static func _check_leaps(t: Node, skel: Skeleton3D) -> void:
	var limits := JointLimits.new()
	skel.add_child(limits)
	limits.setup(skel)
	limits.step = 1.0 / 60.0
	for leap: float in [60.0, 120.0, 175.0, -175.0]:
		limits._rolls[0] = JointLimits.Roll.new()
		# Turning a little, so there is a speed to carry on.
		for i in 10:
			limits._steady_roll(0, Quaternion(Vector3.UP, i * 0.03))
		var to := Quaternion(Vector3.UP, 0.27 + deg_to_rad(leap))
		var most := 0.0
		var was := limits._rolls[0].shown
		for i in 40:
			limits._steady_roll(0, to)
			most = maxf(most, was.angle_to(limits._rolls[0].shown))
			was = limits._rolls[0].shown
		var off := rad_to_deg(limits._rolls[0].shown.angle_to(to))
		t.check(off < 2.0, "a limb whose turn leaps %.0f degrees settles where the pose has it (%.1f off after 0.7 s)" % [leap, off])
		t.check(most < limits.turn_leap * limits.step, "and gets there without a snap (%.2f rad a frame)" % most)
	skel.remove_child(limits)
	limits.free()


static func _check_rigid_armor(t: Node, skel: Skeleton3D, part_body: MeshInstance3D) -> void:
	var frame := ArmorModel.torso("medium", ActorSkin.frame_style("trooper", ""), "m")
	var chest_bone := skel.find_bone("Chest")
	var to_body := skel.get_bone_global_rest(chest_bone)
	var mi := frame.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var keep := PackedInt32Array()
	for i in part_body.skin.get_bind_count():
		if String(part_body.skin.get_bind_name(i)) in ["Abdomen", "Torso", "Chest", "Neck"]:
			keep.append(i)
	var conformed := ArmorModel.conform(mi.mesh, to_body, part_body.mesh, keep)
	var plate_uniform := false
	for s in conformed.get_surface_count():
		var rigid := ArmorModel.rigid_groups(mi.mesh.get_meta("groups", []))
		if not rigid.is_empty():
			var arr := conformed.surface_get_arrays(s)
			var idx: PackedInt32Array = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array)
			idx = idx.slice(idx.find(rigid[0][0]))
			var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			if idx.size() >= 3:
				var i0 := idx[0]
				var i1 := idx[1]
				plate_uniform = absf(w[i0 * 4] - w[i1 * 4]) < 0.0001 and b[i0 * 4] == b[i1 * 4]
				break
	t.check(plate_uniform, "rigid armor plate islands share uniform bone weights (no rubber-bending)")
	frame.free()


static func _check_bracer_attachment(t: Node) -> void:
	var was := Look.enabled
	Look.enabled = true
	var actor := ActorScript.new()
	t.add_child(actor)
	Loadout.equip(actor, ["frame_trooper"])
	await t.frames(3)
	var skin := actor.get_node_or_null("Skin")
	var skel := skin.find_child("Skeleton3D", true, false) as Skeleton3D if skin != null else null
	var on_twist := false
	if skel != null:
		for child in skel.get_children():
			if child is BoneAttachment3D and (child as BoneAttachment3D).bone_name == "LowerArmTwistC.L":
				on_twist = true
				break
	t.check(on_twist, "worn forearm bracer turns with the middle of the forearm when present")
	actor.queue_free()
	await t.frames(1)
	Look.enabled = was
