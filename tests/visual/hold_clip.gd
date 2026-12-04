extends RefCounted
## `--hold-clip-only`, a mode `visual_check.gd` finds by itself: measures
## where the arms pass through the armor (and through the body) while each
## weapon is held, moving each way (Caleb: "100% sure there is no clipping
## on any weapon holding"), on the real skinned meshes, as
## `--swing-clip-only` does for the swings (its `_measure`).
##
##   godot --path . res://tests/visual_check.tscn -- <dir> --hold-clip-only \
##       [weapons=a,b] [frames=plate_light,frame_trooper] [moves=stand,jog] [shots] [noclear]
##
## Writes `hold_clip.json` and prints a table; `shots` saves the worst
## frame of each clipping hold close up. `tests/hold_steady_tests.gd` checks
## the same holds against the arm's own outline of the trunk, every run.

const SwingClip := preload("res://tests/visual/swing_clip.gd")
## [name, local velocity as a share of walk speed (x right, z back), crouch, aim]
const MOVES := [
	["stand", Vector3.ZERO, false, false],
	["walk", Vector3(0, 0, -0.4), false, false],
	["jog", Vector3(0, 0, -1), false, false],
	["sprint", Vector3(0, 0, -1.6), false, false],
	["strafe", Vector3(-1, 0, 0), false, false],
	["crouch", Vector3(0, 0, -0.5), true, false],
	["aim", Vector3.ZERO, false, true],
	["aim_strafe", Vector3(0.5, 0, 0), false, true],
]
const ARMORS := ["plate_light", "frame_trooper", "frame_bulwark"]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var weapons: Array = []
	for id: String in ItemDB.all_ids():
		if ItemDB.has_tag(id, "weapon") and not id.contains("_mk"):
			weapons.append(id)
	var armors: Array = ARMORS.duplicate()
	var moves: Array = []
	for arg in args:
		if arg.begins_with("weapons="):
			weapons = Array(arg.substr(8).split(","))
		elif arg.begins_with("frames="):
			armors = Array(arg.substr(7).split(","))
		elif arg.begins_with("moves="):
			moves = Array(arg.substr(6).split(","))
	var shots := args.has("shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	RenderingServer.render_loop_enabled = false
	var report := {}
	var cam := Camera3D.new()
	for armor: String in armors:
		for id: String in weapons:
			var raid := Raid.new()
			v.add_child(raid)
			var power := ItemDB.has_tag(id, "power")
			raid.start(Worlds.get_world("range"), 42, ["rifle_carbine" if power else id, armor])
			for bot in raid.bots:
				bot.get_node("Brain").set_physics_process(false)
				bot.global_position += Vector3(0, -500, 0)
			var p := raid.player
			p.protected_left = 0.0
			p.weapons_locked = false
			if power:
				Loadout.set_power(p, id)
			for i in p.weapons.size():
				if p.weapons[i].item_id == id:
					p._draw_weapon(i)
			if OS.get_environment("HOLD_BARE") != "":
				p._draw_weapon(-1)
			p.set_physics_process(false)
			await v._settle(40)
			raid.add_child(cam)
			cam.current = true
			cam.fov = 35.0
			var skin := p.get_node_or_null("Skin")
			var weapon: Weapon = p.get_active_weapon()
			if skin == null or (weapon == null and OS.get_environment("HOLD_BARE") == ""):
				print("hold clip: no skin or weapon for ", id)
				raid.remove_child(cam)
				raid.queue_free()
				await v._settle(2)
				continue
			for pair: String in OS.get_environment("HOLD_SET").split(",", false):
				skin.arm.set(pair.get_slice("=", 0), float(pair.get_slice("=", 1)))
			if args.has("noclear") and skin.arm:
				skin.arm.keep_clear = false
			var sk: Skeleton3D = skin._skeleton
			var posed := {}
			sk.set_meta("posed", posed)
			sk.skeleton_updated.connect(func() -> void:
				for bi in sk.get_bone_count():
					posed[bi] = sk.global_transform * sk.get_bone_global_pose(bi))
			for move: Array in MOVES:
				if not moves.is_empty() and not moves.has(move[0]):
					continue
				var hold := func() -> void:
					p.velocity = p.global_basis * ((move[1] as Vector3) * p.walk_speed)
					p.cmd.crouch = move[2]
					p.crouched = move[2]
					p.crouch = 1.0 if move[2] else 0.0
					p.cmd.secondary = move[3]
					if weapon is Gun:
						(weapon as Gun)._aiming = move[3]
				for i in 40:
					hold.call()
					await v.get_tree().process_frame
				var worst := {"hits": 0}
				var clipped := 0
				var measured := 0
				var folds := 0
				for i in 20:
					var chest := p.global_position + Vector3.UP * 1.2
					cam.look_at_from_position(chest - p.global_basis.z * 3.0, chest)
					for k in 3:
						hold.call()
						await v.get_tree().process_frame
					var found: Dictionary = _measure(skin, p)
					folds = maxi(folds, found["fold"])
					measured += 1
					if found["hits"] > 0:
						clipped += 1
					if found["hits"] > 0 and OS.get_environment("HOLD_WHERE") != "" and i % 5 == 0:
						_where(skin, sk)
					if found["hits"] > worst["hits"]:
						worst = found
						worst["frame"] = i
						if shots:
							worst["image"] = await SwingClip._shot(v, cam, p, found["at"])
				var key := "%s|%s|%s" % [armor, id, move[0]]
				report[key] = {"clipped_frames": clipped, "of": measured, "worst_hits": worst["hits"],
						"worst_pairs": worst.get("pairs", {}), "worst_fold": folds}
				print("hold clip  %-14s %-20s %-11s %2d/%d frames  worst %3d (fold %3d)  %s" % [armor, id, move[0], clipped, measured,
						worst["hits"], folds, SwingClip._top(worst.get("pairs", {}))])
				if shots and worst.has("image"):
					(worst["image"] as Image).save_png(out_dir.path_join("hold_clip_%s_%s_%s.png" % [armor, id, move[0]]))
			p.velocity = Vector3.ZERO
			raid.remove_child(cam)
			raid.queue_free()
			await v._settle(3)
	var f := FileAccess.open(out_dir.path_join("hold_clip.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "\t"))
	f.close()
	var total := 0
	for key: String in report:
		total += int(report[key]["clipped_frames"])
	print("hold clip: ", total, " clipping frames over ", report.size(), " holds")



## This frame's crossings, as `SwingClip._measure` finds them, less the
## fold under the arm: the skin the upper arm carries in from its joint
## (the armpit and the front of the shoulder) that an arm brought across
## the chest folds into the plate under itself, out of sight. Those are
## counted apart ("fold"). {"hits", "fold", "pairs", "at"}.
static func _measure(skin: Node, p: Actor) -> Dictionary:
	var sk: Skeleton3D = skin._skeleton
	var arms := [PackedVector3Array(), PackedStringArray()]
	var trunk := [PackedVector3Array(), PackedStringArray()]
	SwingClip._skin_tris(skin, sk, arms, trunk)
	for part: Variant in skin._frame_parts:
		if not is_instance_valid(part):
			continue
		var node := part as Node3D
		var bone := String((node as BoneAttachment3D).bone_name) if node is BoneAttachment3D else ""
		var on_arm := false
		for b: String in SwingClip.ARM_BONES:
			on_arm = on_arm or bone.begins_with(b)
		SwingClip._mesh_tris(node, arms if on_arm else trunk, "armor:" + (bone if bone != "" else String(node.name)))
	var joints := {}
	for side: String in ["R", "L"]:
		var sh: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("UpperArm." + side)).origin
		var el: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LowerArm." + side)).origin
		joints[side] = [sh, el]
	var pairs := {}
	var hits := 0
	var fold := 0
	var at := Vector3.ZERO
	var found_all: Array = []
	for found: Array in SwingClip._cross(arms[0], trunk[0], SwingClip._grid(trunk[0])):
		found_all.append([found[0], found[1], found[2]])
	for found: Array in SwingClip._cross(trunk[0], arms[0], SwingClip._grid(arms[0])):
		found_all.append([found[0], found[2], found[1]])
	for found: Array in found_all:
		var arm_part: String = arms[1][found[1]]
		var k := SwingClip._pair(arm_part, trunk[1][found[2]])
		if k == "":
			continue
		if arm_part.begins_with("skin:UpperArm."):
			var j: Array = joints[arm_part.right(1)]
			var along: Vector3 = j[1] - j[0]
			if (found[0] - (j[0] as Vector3)).dot(along) < 0.0:
				fold += 1
				continue
		pairs[k] = pairs.get(k, 0) + 1
		hits += 1
		at += found[0]
	return {"hits": hits, "fold": fold, "pairs": pairs, "at": at / hits if hits > 0 else p.global_position + Vector3.UP * 1.2}


## Where this frame's crossings are, along each arm (debug, `HOLD_WHERE`):
## a count per arm part and tenth of the way down it.
static func _where(skin: Node, sk: Skeleton3D) -> void:
	var arms := [PackedVector3Array(), PackedStringArray()]
	var trunk := [PackedVector3Array(), PackedStringArray()]
	SwingClip._skin_tris(skin, sk, arms, trunk)
	for part: Variant in skin._frame_parts:
		if is_instance_valid(part):
			SwingClip._mesh_tris(part as Node3D, trunk, "armor:" + String((part as Node3D).name))
	var bins := {}
	for found: Array in SwingClip._cross(arms[0], trunk[0], SwingClip._grid(trunk[0])):
		var name: String = arms[1][found[1]]
		var side := name.right(1)
		var sh: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("UpperArm." + side)).origin
		var el: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LowerArm." + side)).origin
		var wr: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Wrist." + side)).origin
		var at: Vector3 = found[0]
		var t1 := clampf((at - sh).dot(el - sh) / (el - sh).length_squared(), -0.5, 1.5)
		var t2 := clampf((at - el).dot(wr - el) / (wr - el).length_squared(), -0.5, 1.5)
		var k := "%s %s up%.1f fore%.1f" % [name, trunk[1][found[2]], snappedf(t1, 0.1), snappedf(t2, 0.1)]
		bins[k] = bins.get(k, 0) + 1
	var arm: Variant = skin.arm
	if arm != null:
		var chest: Transform3D = sk.get_bone_global_pose(arm._chest).affine_inverse()
		var d := []
		for side: String in ["R", "L"]:
			var s0 := sk.get_bone_global_pose(sk.find_bone("UpperArm." + side)).origin
			var e0 := sk.get_bone_global_pose(sk.find_bone("LowerArm." + side)).origin
			var w0 := sk.get_bone_global_pose(sk.find_bone("Wrist." + side)).origin
			var ds := []
			for t: float in [0.3, 0.5, 0.75, 1.0]:
				ds.append(snappedf(arm._depth(s0.lerp(e0, t), (arm.upper_radius + arm._arm_extra.x) * arm._unit(), chest) * 1000.0, 1))
			d.append("%s up depth mm %s" % [side, ds])
		print("        arm sees ", d, " want ", arm._clear_want, " now ", arm._clear_now, " ads ", arm._ads, " bulk ", arm._bulk)
	print("        ", bins)
