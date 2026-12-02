extends Node
## How each gun fits the body that holds it, measured on the posed bones of
## the game's own body on the Test Range, the same in both views: the
## elbows' bend, each wrist's bend away from its forearm (up/down and toward
## the thumb or little finger), where the butt meets the shoulder, and the
## gun's own measures (length of pull, grip rake, sight over bore, grip to
## fore end). Prints a table, and with `--json <file>` writes it.
##   godot --headless --path . res://tools/gun_fit/gun_fit.tscn -- [--guns id,id] [--json out.json]

const GUNS := ["rifle_scrap", "rifle_carbine", "smg_stinger", "dmr_longshot", "shotgun_breacher",
		"pistol_service", "pistol_machine", "pistol_hand_cannon"]
const POSES := ["hip", "aim"]

var rows: Array = []
## With `--dump <dir>`, each posed gun is written there for
## `tools/blender/render_held.py` to render in Blender: every bone's pose,
## where the gun's model and the first-person camera are.
var dump_dir := ""
## How far a wrist reads bent on the rest pose, where it is straight.
var rest_bend := 0.0


func _ready() -> void:
	Look.enabled = true
	var args := _args()
	var guns: Array = (args["guns"] as String).split(",") if args.has("guns") else GUNS
	dump_dir = str(args.get("dump", ""))
	if dump_dir != "":
		DirAccess.make_dir_recursive_absolute(dump_dir)
	for id: String in guns:
		await _measure(id)
	_print()
	if args.has("json"):
		var f := FileAccess.open(args["json"], FileAccess.WRITE)
		f.store_string(JSON.stringify(rows, "\t"))
	get_tree().quit(0)


func _args() -> Dictionary:
	var out := {}
	var argv := OS.get_cmdline_user_args()
	var i := 0
	while i < argv.size():
		var key := argv[i].trim_prefix("--")
		if i + 1 < argv.size() and not argv[i + 1].begins_with("--"):
			out[key] = argv[i + 1]
			i += 2
		else:
			out[key] = true
			i += 1
	return out


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _measure(id: String) -> void:
	var raid := Raid.new()
	add_child(raid)
	var side := "pistol_service" if ItemDB.has_tag(id, "sidearm") else ""
	var kit := [id, "blade_scrap"]
	raid.start(Worlds.get_world("range"), 42, kit)
	await _frames(5)
	var p := raid.player
	for i in p.weapons.size():
		if p.weapons[i] is Gun and p.weapons[i].item_id == id:
			p._draw_weapon(i)
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	await _frames(60)
	p.set_physics_process(false)
	controller.set_physics_process(false)
	controller.view_mode = PlayerController.ViewMode.FIRST
	controller.pitch = 0.0
	p.cmd.pitch = 0.0
	p.cmd.yaw = controller.yaw
	var gun := p.get_active_weapon() as Gun
	var skel: Skeleton3D = p.get_node("Skin").arm.skeleton
	var bone := func(n: String) -> Vector3:
		var b := skel.find_bone(n)
		return (skel.global_transform * skel.get_bone_global_pose(b)).origin
	var row := {"id": id}
	if rows.is_empty():
		# The same measures on the body's rest pose (arms out, hands flat),
		# where every wrist is straight: what a straight wrist reads.
		var rest := func(n: String) -> Vector3:
			return skel.get_bone_global_rest(skel.find_bone(n)).origin
		for s: String in ["R", "L"]:
			var f: Vector3 = (rest.call("Wrist." + s) - rest.call("LowerArm." + s)).normalized()
			var h: Vector3 = (rest.call("Middle1." + s) - rest.call("Wrist." + s)).normalized()
			rest_bend = rad_to_deg(f.angle_to(h))
	row.merge(_gun_measures(gun))
	for pose: String in POSES:
		var aim := pose == "aim"
		var seen := {}
		var catch := func() -> void:
			if dump_dir != "":
				var bones := {}
				for b in skel.get_bone_count():
					bones[skel.get_bone_name(b)] = {"pose": _xf(skel.get_bone_global_pose(b)), "rest": _xf(skel.get_bone_global_rest(b))}
				seen["bones"] = bones
			for s: String in ["R", "L"]:
				var up: Vector3 = bone.call("UpperArm." + s)
				var lo: Vector3 = bone.call("LowerArm." + s)
				var wr: Vector3 = bone.call("Wrist." + s)
				var mid: Vector3 = bone.call("Middle1." + s)
				var idx: Vector3 = bone.call("Index1." + s)
				var pin: Vector3 = bone.call("Pinky1." + s)
				seen["elbow_" + s] = 180.0 - rad_to_deg((lo - up).angle_to(wr - lo))
				var f := (wr - lo).normalized()
				var h := (mid - wr).normalized()
				var across := (idx - pin)
				across = (across - f * across.dot(f)).normalized()
				var n := f.cross(across).normalized()
				# Toward the thumb (radial, +) or the little finger (ulnar, -),
				# and the palm's way (flexed, +) or the back's (extended, -).
				# The whole bend, past the rest pose's own few degrees.
				seen["wrist_bend_" + s] = rad_to_deg(f.angle_to(h)) - rest_bend
				seen["wrist_dev_" + s] = rad_to_deg(atan2(h.dot(across), h.dot(f)))
				seen["wrist_flex_" + s] = rad_to_deg(atan2(-h.dot(n), h.dot(f))) * (1.0 if s == "R" else -1.0)
			# How far out each arm reaches, as a share of its length
			# (shoulder to wrist; 1 is locked straight).
			for s: String in ["R", "L"]:
				var up: Vector3 = bone.call("UpperArm." + s)
				var lo: Vector3 = bone.call("LowerArm." + s)
				var wr: Vector3 = bone.call("Wrist." + s)
				seen["reach_" + s] = up.distance_to(wr) / (up.distance_to(lo) + lo.distance_to(wr))
			# The off hand's knuckles from where the fore end wants the palm.
			var fore_mark := gun.visual.get_node_or_null("ForeGrip") as Node3D
			if fore_mark != null:
				var palm: Vector3 = ((bone.call("Wrist.L") as Vector3) + (bone.call("Middle1.L") as Vector3)) * 0.5
				seen["off_hand_from_fore"] = p.global_basis.inverse() * (palm - fore_mark.global_position)
			var box := ActionPose.model_box(gun)
			var vis := gun.visual.global_transform
			var butt := vis * Vector3(box.get_center().x, box.get_center().y, box.end.z)
			var sh: Vector3 = bone.call("UpperArm.R")
			var body := p.global_basis.inverse()
			seen["butt_from_shoulder"] = body * (butt - sh)
			var sight := vis * ActionPose.sight_local(gun)
			var eyes: Variant = p.get_node("Skin").eye_point(p.global_basis * Basis(Vector3.RIGHT, p.cmd.pitch))
			if eyes != null:
				seen["sight_from_eye"] = body * (sight - (eyes as Vector3))
				seen["eye_at"] = eyes
		var hold := func() -> void:
			p.velocity = Vector3.ZERO
			p.cmd.primary = not aim
			p.cmd.secondary = aim
			gun._aiming = aim
		var waited := 0.0
		while waited < 1.2:
			hold.call()
			await get_tree().process_frame
			waited += get_process_delta_time()
		skel.skeleton_updated.connect(catch)
		for i in 3:
			hold.call()
			await get_tree().process_frame
		skel.skeleton_updated.disconnect(catch)
		if dump_dir != "":
			_dump(id, pose, p, skel, gun, controller, seen.get("bones", {}), seen.get("eye_at", Vector3.ZERO))
		for k: String in seen:
			if k == "bones" or k == "eye_at":
				continue
			var v: Variant = seen[k]
			row[pose + "_" + k] = [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)] if v is Vector3 else snappedf(v, 0.1)
	rows.append(row)
	controller.queue_free()
	raid.queue_free()
	await _frames(3)


## The gun's own measures in metres and degrees, from its markers.
func _gun_measures(gun: Gun) -> Dictionary:
	var out := {}
	var box := ActionPose.model_box(gun)
	var scale := gun.visual.global_basis.get_scale().x
	out["length"] = snappedf(box.size.z * scale, 0.001)
	var hold: Variant = ActionPose.hold_local(gun)
	var trig := gun.visual.get_node_or_null("Trigger") as Node3D
	var muzzle := gun.visual.get_node_or_null("Muzzle") as Node3D
	var fore := gun.visual.get_node_or_null("ForeGrip") as Node3D
	var sight := ActionPose.sight_local(gun)
	if trig != null:
		out["length_of_pull"] = snappedf((box.end.z - trig.position.z) * scale, 0.001)
	if hold != null:
		var up: Vector3 = (hold as Transform3D).basis.y
		# Degrees the grip leans back from square to the bore.
		out["grip_rake"] = snappedf(rad_to_deg(atan2(up.z, up.y)), 0.1)
		if fore != null:
			out["grip_to_fore"] = snappedf(((hold as Transform3D).origin.z - fore.position.z) * scale, 0.001)
		out["grip_below_bore"] = snappedf(((muzzle.position.y if muzzle else 0.0) - (hold as Transform3D).origin.y) * scale, 0.001)
	if muzzle != null:
		out["sight_over_bore"] = snappedf((sight.y - muzzle.position.y) * scale, 0.001)
	return out


func _print() -> void:
	for row: Dictionary in rows:
		print("\n== %s" % row["id"])
		var keys := row.keys()
		keys.sort()
		for k in keys:
			if k != "id" and k != "name":
				print("  %-28s %s" % [k, str(row[k])])


static func _xf(t: Transform3D) -> Array:
	var b := t.basis
	return [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, t.origin.x, t.origin.y, t.origin.z]


## `bones` is taken inside the skeleton's update, where its modifiers (the
## arms reaching the gun) have posed it; read after, they would be gone.
func _dump(id: String, pose: String, p: Actor, skel: Skeleton3D, gun: Gun, controller: PlayerController,
		bones: Dictionary, eye: Vector3) -> void:
	var model := gun.visual.get_node_or_null("Model") as Node3D
	var file := str(model.get_meta("gun_file", "")) if model != null else ""
	var glb := model.get_child(0) as Node3D if model != null and model.get_child_count() > 0 else null
	var src := ""
	for root in [Look.OWN_GUNS, Look.HERO, Look.WEAPONS]:
		if ResourceLoader.exists(root + file):
			src = ProjectSettings.globalize_path(root + file)
			break
	var hidden := []
	if glb != null:
		for node in glb.find_children("*", "MeshInstance3D", true, false):
			if not (node as Node3D).is_visible_in_tree():
				hidden.append(node.name)
	var out := {
		"gun": id, "pose": pose, "skeleton": _xf(skel.global_transform),
		"scene": skel.owner.scene_file_path if skel.owner != null else "",
		"bones": bones, "gun_file": src, "gun_xf": _xf(glb.global_transform) if glb != null else [],
		"hidden": hidden, "fov": controller.camera.fov,
		# The first-person camera: at the eyes, looking along the aim.
		"camera": _xf(Transform3D(p.global_basis * Basis(Vector3.RIGHT, p.cmd.pitch), eye)),
		"actor": _xf(p.global_transform),
	}
	var f := FileAccess.open(dump_dir.path_join("%s_%s.json" % [id, pose]), FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
