extends RefCounted
## Canonical Y-up player skeleton (`Root == IDENTITY`), 6 limb twist bones
## (`UpperArmTwist`, `LowerArmTwist`, `UpperLegTwist`), runtime twist driver
## (`JointLimits.apply_twist_bones`), distributed spine turns, and rigid-cluster
## armor plate conforming (`ArmorModel.conform`).
## `-- --groups skeleton_twist` runs just these.

const ActorScript := preload("res://core/actor/actor.gd")
const ActorSkin := preload("res://core/visual/actor_skin.gd")
const ArmorModel := preload("res://core/visual/armor_model.gd")
const Human := preload("res://core/visual/human.gd")
const JointLimits := preload("res://core/visual/joint_limits.gd")

const TWIST_BONES := [
	["UpperArmTwist.L", "UpperArm.L"],
	["UpperArmTwist.R", "UpperArm.R"],
	["LowerArmTwist.L", "LowerArm.L"],
	["LowerArmTwist.R", "LowerArm.R"],
	["UpperLegTwist.L", "UpperLeg.L"],
	["UpperLegTwist.R", "UpperLeg.R"],
]


static func run(t: Node) -> void:
	print("Skeleton: canonical root, twist bones, rigid armor")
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
		var has_all := true
		for pair: Array in TWIST_BONES:
			var ti := skel.find_bone(String(pair[0]))
			var pi := skel.find_bone(String(pair[1]))
			has_all = has_all and ti >= 0 and pi >= 0 and skel.get_bone_parent(ti) == pi \
					and skel.get_bone_rest(ti).is_equal_approx(Transform3D.IDENTITY)
		t.check(has_all, "%s carries all 6 leaf twist bones parented cleanly" % build)

		var part_body := skel.get_node_or_null("PartBody") as MeshInstance3D
		var part_legs := skel.get_node_or_null("PartLegs") as MeshInstance3D
		var has_custom0 := part_body != null and part_legs != null \
				and (part_body.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0] != null \
				and (part_legs.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0] != null
		t.check(has_custom0, "%s preserves ARRAY_CUSTOM0 on PartBody and PartLegs" % build)

		var twist_weighted := _has_twist_weights(part_body) and _has_twist_weights(part_legs)
		t.check(twist_weighted, "%s distributes smooth vertex weights onto twist bones" % build)
		if build == "m":
			_check_twist_driver(t, skel)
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


static func _check_twist_driver(t: Node, skel: Skeleton3D) -> void:
	var jl := JointLimits.new()
	skel.add_child(jl)
	t.check(jl.setup(skel), "JointLimits sets up on upgraded human rig")
	jl.limit_enabled = false
	var wrist_r := skel.find_bone("Wrist.R")
	var low_twist_r := skel.find_bone("LowerArmTwist.R")
	var ua_r := skel.find_bone("UpperArm.R")
	var ua_twist_r := skel.find_bone("UpperArmTwist.R")
	skel.set_bone_pose_rotation(wrist_r, skel.get_bone_rest(wrist_r).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, PI * 0.5))
	skel.set_bone_pose_rotation(ua_r, skel.get_bone_rest(ua_r).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, PI / 3.0))
	jl.apply_twist_bones(skel)
	var low_q := skel.get_bone_pose_rotation(low_twist_r)
	var ua_q := skel.get_bone_pose_rotation(ua_twist_r)
	t.check(absf(JointLimits._twist_y(low_q) - 0.60 * PI * 0.5) < 0.05,
			"LowerArmTwist follows wrist pronation even when limit_enabled is false (%.2f)" % JointLimits._twist_y(low_q))
	t.check(absf(JointLimits._twist_y(ua_q) + 0.50 * PI / 3.0) < 0.05,
			"UpperArmTwist counter-twists proximal deltoid (%.2f)" % JointLimits._twist_y(ua_q))
	skel.remove_child(jl)
	jl.free()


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
		if ArmorModel._is_rigid_surface(conformed.surface_get_material(s)):
			var arr := conformed.surface_get_arrays(s)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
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
	var bracer := skel.find_child("LowerArmTwist_L", true, false) if skel != null else null
	var on_twist := false
	if skel != null:
		for child in skel.get_children():
			if child is BoneAttachment3D and (child as BoneAttachment3D).bone_name == "LowerArmTwist.L":
				on_twist = true
				break
	t.check(on_twist, "worn forearm bracer attaches to LowerArmTwist when present (%s)" % str(bracer))
	actor.queue_free()
	await t.frames(1)
	Look.enabled = was
