extends RefCounted
## `--gun-fit-only`, a mode `visual_check.gd` finds by itself.
## `-- <output_dir> --gun-fit-only [guns=a,b] [holds=a,b] [build=f] [views=a,b] [tag=before] [cell=640,360]
## [worn=frame_bulwark,...] [pose.<var>=x,y,z] [arm.<var>=x] [noshots] [poseonly]` (run it with `--fixed-fps 60`) holds each
## gun on the Test Range with the actor driven by its own commands, and
## shows where the gun, the arms and the body meet: a sheet per gun,
## `gun_fit_<tag><build>_<gun>.png`, a row per hold and a column per view.
## Prints, read on the posed bones, how each hold stands and how near the
## gun's own mesh comes to the arms and body (`measure`). `pose.` and `arm.` set a
## tuning value of `ActionPose` or `WeaponArm`, to compare; `poseonly` leaves
## out the slow measuring against the gun's mesh.

const Clothes := preload("res://tests/visual/clothes.gd")
const GUNS := ["rifle_carbine", "smg_stinger", "shotgun_breacher", "pistol_service"]
## [forward, right, crouch, aim, shoot, pitch]
const HOLDS := {
	"stand": [0.0, 0.0, false, false, false, 0.0],
	"jog": [1.0, 0.0, false, false, false, 0.0],
	"crouch": [0.0, 0.0, true, false, false, 0.0],
	"crouch_walk": [1.0, 0.0, true, false, false, 0.0],
	"crouch_up": [0.0, 0.0, true, false, false, 0.6],
	"hip": [0.0, 0.0, false, false, true, 0.0],
	"crouch_hip": [0.0, 0.0, true, false, true, 0.0],
	"aim": [0.0, 0.0, false, true, false, 0.0],
	"aim_up": [0.0, 0.0, false, true, false, 0.6],
	"aim_down": [0.0, 0.0, false, true, false, -0.6],
	"aim_strafe": [0.0, 1.0, false, true, false, 0.0],
	"aim_strafe_left": [0.0, -1.0, false, true, false, 0.0],
	"crouch_aim": [0.0, 0.0, true, true, false, 0.0],
}
## Where each view looks from, in the body's own space; "eyes" is the player's own
## (put it first: the hold is then lived in first person, so the view has settled).
const VIEWS := {"gun_side": Vector3(0.9, 0.15, -0.6), "off_side": Vector3(-0.8, 0.2, -0.7), "front": Vector3(0.1, 0.1, -1),
		"side": Vector3(1, 0.1, 0), "behind": Vector3(0.35, 0.3, 1), "above": Vector3(0.05, 1, -0.15), "eyes": Vector3.ZERO}
static var _cell := Vector2i(360, 440)
## About how thick the bare arm is (m), along the upper arm, and the
## forearm from the elbow down to short of the wrist.
const ARM := [["UpperArm.%s", "LowerArm.%s", 0.25, 1.0, 0.045], ["LowerArm.%s", "Wrist.%s", 0.0, 0.7, 0.036]]


static func shoot(v: Node, out_dir: String, args: PackedStringArray) -> void:
	var picked := {"guns": GUNS, "holds": HOLDS.keys(), "views": ["eyes", "gun_side", "off_side", "front", "above", "behind"], "build": ["f"], "worn": [], "tag": [""], "cell": ["360", "440"]}
	var tuned := {}
	for arg in args:
		var parts := arg.split("=")
		if parts.size() == 2 and picked.has(parts[0]):
			picked[parts[0]] = Array(parts[1].split(","))
		elif parts.size() == 2 and (parts[0].begins_with("pose.") or parts[0].begins_with("arm.")):
			tuned[parts[0]] = parts[1].split_floats(",")
	_cell = Vector2i(int(picked["cell"][0]), int(picked["cell"][1]))
	var tag := "" if picked["tag"][0] == "" else "%s_" % picked["tag"][0]
	for id: String in picked["guns"]:
		var sheet := Image.create(_cell.x * maxi(picked["views"].size(), 1), _cell.y * picked["holds"].size(), false, Image.FORMAT_RGB8)
		await _hold(v, id, picked, tuned, sheet)
		if not args.has("noshots"):
			var path := out_dir.path_join("gun_fit_%s%s_%s.png" % [tag, picked["build"][0], id])
			sheet.save_png(path)
			print("saved ", path)


static func _hold(v: Node, id: String, picked: Dictionary, tuned: Dictionary, sheet: Image) -> void:
	var raid := Raid.new()
	v.add_child(raid)
	RenderingServer.render_loop_enabled = false
	var kit: Array[String] = [id]
	kit.append_array(picked["worn"])
	raid.start(Worlds.get_world("range"), 42, kit)
	v._armed(raid)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -300, 0)
	var p := raid.player
	Look.set_appearance(p, Clothes.look_in(picked["build"][0]))
	var controller := PlayerController.new()
	controller.setup(p)
	raid.add_child(controller)
	controller.set_physics_process(false)
	await v._settle(30)
	var arm = p.get_node("Skin").arm
	for key: String in tuned:
		var on: Object = arm._pose() if key.begins_with("pose.") else arm
		var f: PackedFloat64Array = tuned[key]
		on.set(key.get_slice(".", 1), f[0] if f.size() == 1 else (Vector2(f[0], f[1]) if f.size() == 2 else Vector3(f[0], f[1], f[2])))
	var cam := Camera3D.new()
	raid.add_child(cam)
	var row := 0
	# Turned to open ground, so a jog is a jog.
	p.cmd.yaw = p.rotation.y + PI
	for hold: String in picked["holds"]:
		var how: Array = HOLDS[hold]
		var gun := p.get_active_weapon() as Gun
		var told := [""]
		var read := func() -> void: told[0] = _told(measure(p, arm, gun))
		var drive := func(ticks: int) -> void:
			for tick in ticks:
				p.cmd.move = Vector2(how[1], -float(how[0]))
				p.cmd.crouch = how[2]
				p.cmd.secondary = how[3]
				p.cmd.primary = how[4] and tick % 40 < 2
				p.cmd.pitch = how[5]
				if gun != null:
					gun.ammo_in_mag = gun.mag_size
				controller.yaw = p.cmd.yaw
				controller.pitch = p.cmd.pitch
				p.cmd.aim_dir = -p.global_basis.z.rotated(p.global_basis.x, p.cmd.pitch)
				await v.get_tree().physics_frame
				await v.get_tree().process_frame
		controller.view_mode = PlayerController.ViewMode.FIRST if picked["views"][0] == "eyes" else PlayerController.ViewMode.THIRD
		await drive.call(75)
		arm.skeleton.skeleton_updated.connect(read, CONNECT_ONE_SHOT)
		await drive.call(1)
		print("%s %s: %s" % [id, hold, told[0]])
		if OS.get_cmdline_user_args().has("noshots"):
			continue
		p.set_physics_process(false)
		var inside: bool = picked["views"][0] == "eyes"
		for c in picked["views"].size():
			var from: Vector3 = VIEWS[picked["views"][c]]
			var eyes := from == Vector3.ZERO
			controller.view_mode = PlayerController.ViewMode.FIRST if eyes else PlayerController.ViewMode.THIRD
			if eyes:
				controller.camera.make_current()
			else:
				cam.make_current()
				var at := p.global_position + Vector3(0, 0.85 if how[2] else 1.25, 0) + p.global_basis * Vector3(0, 0, -0.15)
				cam.fov = 34.0
				cam.global_position = at + p.global_basis * from.normalized() * 2.4
				cam.look_at(at, -p.global_basis.z if absf(from.y) > 0.9 else Vector3.UP)
			# (Out of the eyes the hair and body fade back in first.)
			await v._settle(8 if eyes else (30 if inside or c == 0 else 1))
			inside = eyes
			RenderingServer.render_loop_enabled = true
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img: Image = v.get_viewport().get_texture().get_image()
			RenderingServer.render_loop_enabled = false
			var wide := mini(img.get_height() * _cell.x / _cell.y, img.get_width())
			var cut := img.get_region(Rect2i((img.get_width() - wide) / 2, 0, wide, img.get_height()))
			cut.convert(Image.FORMAT_RGB8)
			cut.resize(_cell.x, _cell.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(cut, Rect2i(Vector2i.ZERO, _cell), Vector2i(c, row) * _cell)
		p.set_physics_process(true)
		row += 1
	RenderingServer.render_loop_enabled = true
	controller.queue_free()
	raid.queue_free()
	await v._settle(3)


## How the hold stands (inside `skeleton_updated`): "hips", "chest" and "head",
## each its turn off the aim in degrees (x yaw to the actor's right, y tipped
## forward, z tipped to the gun side); how far clear of the gun's mesh each
## arm bone's flesh is, in centimetres (below 0 it is in the gun), by the
## bone's name; "shoulder.R" and ".L", how far each shoulder is brought
## forward round its collarbone (`shoulder_forth`); "elbow.L", the off elbow's angle (180 straight);
## "off_slide" and "pull", how far the off hand has slid back from the fore
## end and the gun been drawn in for it (cm); and "in_body", how deep the gun goes into the trunk's outline.
static func measure(p: Actor, arm: Node, gun: Gun) -> Dictionary:
	var sk: Skeleton3D = arm.skeleton
	var into := p.global_basis.orthonormalized().inverse() * sk.global_basis.orthonormalized()
	var says := {}
	for bone: String in ["Hips", "Chest", "Head"]:
		var b := sk.find_bone(bone)
		var turn: Basis = into * sk.get_bone_global_pose(b).basis.orthonormalized() \
				* sk.get_bone_global_rest(b).basis.orthonormalized().inverse() * into.inverse()
		var ahead := -turn.z
		var up := turn.y
		says[bone.to_lower()] = Vector3(rad_to_deg(atan2(ahead.x, -ahead.z)), rad_to_deg(atan2(-up.z, up.y)), rad_to_deg(atan2(up.x, up.y)))
	for side: String in ["R", "L"]:
		says["shoulder." + side] = shoulder_forth(p, sk, side)
	if gun == null or gun.visual == null:
		return says
	says["off_slide"] = arm._off_slide * 100.0
	says["pull"] = arm._reach_pull.length() * 100.0
	var off: Array = ["UpperArm.L", "LowerArm.L", "Wrist.L"].map(func(n: String) -> Vector3: return sk.get_bone_global_pose(sk.find_bone(n)).origin)
	says["elbow.L"] = rad_to_deg((off[0] - off[1]).angle_to(off[2] - off[1]))
	if OS.get_cmdline_user_args().has("poseonly"):
		return says
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in gun.visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.is_visible_in_tree():
			faces.append_array(mesh.global_transform * mesh.mesh.get_faces())
	for side: String in ["R", "L"]:
		for part: Array in ARM:
			var a: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(part[0] % side)).origin
			var b: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(part[1] % side)).origin
			says[part[0] % side] = (_gap(faces, a.lerp(b, part[2]), a.lerp(b, part[3])) - float(part[4])) * 100.0
	var chest := sk.get_bone_global_pose(arm._chest).affine_inverse() * sk.global_transform.affine_inverse()
	var deep := -INF
	for at: Vector3 in faces:
		deep = maxf(deep, arm._depth(chest * at, 0.0, Transform3D.IDENTITY, -INF))
	says["in_body"] = deep / arm._unit() * 100.0
	return says


## Degrees the shoulder on `side` ("L" or "R") stands forward on the chest of
## where the skeleton rests it, seen from above (below 0, drawn back).
static func shoulder_forth(p: Actor, sk: Skeleton3D, side: String) -> float:
	var chest := sk.find_bone("Chest")
	var collar := sk.get_bone_parent(sk.find_bone("UpperArm." + side))
	var upper := sk.find_bone("UpperArm." + side)
	var into := p.global_basis.orthonormalized().inverse() * sk.global_basis.orthonormalized()
	var rest := into * (sk.get_bone_global_rest(upper).origin - sk.get_bone_global_rest(collar).origin)
	var now := into * (sk.get_bone_global_rest(chest).basis.orthonormalized() * sk.get_bone_global_pose(chest).basis.orthonormalized().inverse() \
			* (sk.get_bone_global_pose(upper).origin - sk.get_bone_global_pose(collar).origin))
	return rad_to_deg(atan2(-now.z, absf(now.x)) - atan2(-rest.z, absf(rest.x)))


static func _told(says: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in says:
		if says[key] is Vector3:
			var turn: Vector3 = says[key]
			parts.append("%s yaw %d fwd %d side %d" % [key, roundi(turn.x), roundi(turn.y), roundi(turn.z)])
		else:
			parts.append("%s %.1f" % [key, says[key]])
	return ", ".join(parts)


## How near the line a to b comes to the triangles (m), 0 where it cuts one.
static func _gap(faces: PackedVector3Array, a: Vector3, b: Vector3) -> float:
	var near := INF
	for i in range(0, faces.size(), 3):
		var t: Array[Vector3] = [faces[i], faces[i + 1], faces[i + 2]]
		if Geometry3D.segment_intersects_triangle(a, b, t[0], t[1], t[2]) != null:
			return 0.0
		for k in 3:
			var pair := Geometry3D.get_closest_points_between_segments(a, b, t[k], t[(k + 1) % 3])
			near = minf(near, pair[0].distance_to(pair[1]))
	return near
