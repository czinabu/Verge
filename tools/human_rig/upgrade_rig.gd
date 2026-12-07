extends SceneTree
## Canonicalizes the 4 human base skeletons (`body_{m,f,rm,rf}.glb`) and their
## Blender clip libraries (`assets/characters/humans/clips/verge_*_<build>.glb`):
##   1. Bakes out Root's legacy -90 deg X rest rotation so Root rest is
##      Transform3D.IDENTITY in Godot Y-up space, updating Hips rest and all
##      Hips/Root animation tracks to match identically.
##   2. Adds 6 leaf deform twist bones (`UpperArmTwist.L/R`, `LowerArmTwist.L/R`,
##      `UpperLegTwist.L/R`) parented at parent origin with Transform3D.IDENTITY
##      rest and transfers smooth vertex weights along each limb segment while
##      preserving `ARRAY_CUSTOM0`, normals, tangents, hair meshes, and clips.
##
## Run:
##   godot --headless --path . -s res://tools/human_rig/upgrade_rig.gd
##   godot --headless --path . -s res://tools/human_rig/upgrade_rig.gd -- --test-m <out_path>

const BUILDS := ["m", "f", "rm", "rf"]
const CLIP_SETS := ["gait", "sword", "fists", "grips"]
const TWIST_SPECS := [
	# [twist_bone, parent_bone, child_bone, mode, max_share]
	["UpperArmTwist.L", "UpperArm.L", "LowerArm.L", "proximal", 0.55],
	["UpperArmTwist.R", "UpperArm.R", "LowerArm.R", "proximal", 0.55],
	["LowerArmTwist.L", "LowerArm.L", "Wrist.L", "distal", 1.00],
	["LowerArmTwist.R", "LowerArm.R", "Wrist.R", "distal", 1.00],
	["UpperLegTwist.L", "UpperLeg.L", "LowerLeg.L", "proximal", 0.50],
	["UpperLegTwist.R", "UpperLeg.R", "LowerLeg.R", "proximal", 0.50],
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var clips_only := "--clips-only" in args
	var test_idx := args.find("--test-m")
	if test_idx >= 0 and test_idx + 1 < args.size():
		var src := "res://assets/characters/humans/body_m.glb"
		var dst := args[test_idx + 1]
		var r_m := _upgrade_body(src, dst)
		if r_m.is_empty():
			quit(1)
			return
		var err := _verify_glb(dst)
		quit(err)
		return

	var root_rot_by_build := {}
	if not clips_only:
		for build: String in BUILDS:
			var path := "res://assets/characters/humans/body_%s.glb" % build
			var r_root := _upgrade_body(path, path)
			if r_root.is_empty():
				printerr("FAILED upgrading ", path)
				quit(1)
				return
			root_rot_by_build[build] = r_root["r_root"]
			if _verify_glb(path) != OK:
				quit(1)
				return

	for build: String in BUILDS:
		var r_fallback: Quaternion = root_rot_by_build.get(build, Quaternion.IDENTITY)
		for set_name: String in CLIP_SETS:
			var clip_path := "res://assets/characters/humans/clips/verge_%s_%s.glb" % [set_name, build]
			if FileAccess.file_exists(clip_path):
				if _upgrade_clips(clip_path, r_fallback) != OK:
					printerr("FAILED upgrading clip GLB ", clip_path)
					quit(1)
					return

	print("All ", "clip GLBs" if clips_only else "4 bodies and custom clip GLBs", " upgraded cleanly.")
	quit(0)


static func _load_gltf_raw(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var abs_path := ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	if doc.append_from_file(abs_path, state) != OK:
		return null
	return doc.generate_scene(state)


static func _save_gltf_raw(scene: Node, path: String, skel: Skeleton3D = null) -> int:
	_own(scene, scene)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(scene, state)
	if err != OK:
		return err
	var bytes := _restore_dots(doc.generate_buffer(state))
	bytes = _ensure_gltf_skin(bytes, skel)
	var abs_path := ProjectSettings.globalize_path(path) if path.begins_with("res://") else path
	var file := FileAccess.open(abs_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.close()
	return OK


static func _ensure_gltf_skin(glb: PackedByteArray, skel: Skeleton3D) -> PackedByteArray:
	if skel == null:
		return glb
	var json_length := glb.decode_u32(12)
	var source := glb.slice(20, 20 + json_length).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(source)
	if not (parsed is Dictionary):
		return glb
	var data := parsed as Dictionary
	if data.has("skins") and data["skins"] is Array and not (data["skins"] as Array).is_empty():
		return glb
	var nodes: Array = data.get("nodes", [])
	var node_by_name := {}
	for i in nodes.size():
		if nodes[i] is Dictionary:
			var nd := nodes[i] as Dictionary
			if nd.has("name"):
				node_by_name[String(nd["name"])] = i
	var joints: Array[String] = []
	for b in skel.get_bone_count():
		var bname := skel.get_bone_name(b)
		if node_by_name.has(bname):
			joints.append(str(int(node_by_name[bname])))
	if joints.is_empty():
		return glb
	var skel_parent := skel.get_parent()
	var skin_name := String(skel_parent.name) if skel_parent != null else "CharacterArmature"
	var close := source.rfind("}")
	if close < 0:
		return glb
	var skin_json := ',"skins":[{"name":"%s","joints":[%s]}]' % [skin_name, ",".join(joints)]
	var patched := source.substr(0, close) + skin_json + source.substr(close).strip_edges()
	var text := patched.to_utf8_buffer()
	while text.size() % 4 != 0:
		text.append(0x20)
	var rest := glb.slice(20 + json_length)
	var out := PackedByteArray()
	out.resize(20)
	out.encode_u32(0, 0x46546C67)
	out.encode_u32(4, 2)
	out.encode_u32(8, 20 + text.size() + rest.size())
	out.encode_u32(12, text.size())
	out.encode_u32(16, 0x4E4F534A)
	out.append_array(text)
	out.append_array(rest)
	return out


static func _own(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		_own(child, owner_node)


## glTF export turns "Wrist.L" into "Wrist_L"; restore ".L"/".R" on bone/track names.
static func _restore_dots(glb: PackedByteArray) -> PackedByteArray:
	var json_length := glb.decode_u32(12)
	var source := glb.slice(20, 20 + json_length).get_string_from_utf8()
	var dots := RegEx.create_from_string('"name":"([A-Za-z]+[0-9]?)_([LR])"')
	source = dots.sub(source, '"name":"$1.$2"', true)
	var text := source.to_utf8_buffer()
	while text.size() % 4 != 0:
		text.append(0x20)
	var rest := glb.slice(20 + json_length)
	var out := PackedByteArray()
	out.resize(20)
	out.encode_u32(0, 0x46546C67)
	out.encode_u32(4, 2)
	out.encode_u32(8, 20 + text.size() + rest.size())
	out.encode_u32(12, text.size())
	out.encode_u32(16, 0x4E4F534A)
	out.append_array(text)
	out.append_array(rest)
	return out


func _upgrade_body(src_path: String, dst_path: String) -> Dictionary:
	var scene := _load_gltf_raw(src_path)
	if scene == null:
		printerr("cannot read ", src_path)
		return {}
	var skel := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skel == null:
		printerr("no Skeleton3D in ", src_path)
		scene.free()
		return {}

	var r_root := _canonicalize_root(skel, player)
	_update_root_binds(skel)
	_add_twist_bones_and_weights(skel)
	skel.reset_bone_poses()

	var err := _save_gltf_raw(scene, dst_path, skel)
	var anim_count := 0
	if player != null:
		for lib_name in player.get_animation_library_list():
			anim_count += player.get_animation_library(lib_name).get_animation_list().size()
	print("upgraded ", dst_path, " bones=", skel.get_bone_count(), " anims=", anim_count, " err=", err)
	scene.free()
	if err != OK:
		return {}
	return {"r_root": r_root}


func _upgrade_clips(path: String, fallback_r_root: Quaternion) -> int:
	var scene := _load_gltf_raw(path)
	if scene == null:
		return ERR_CANT_OPEN
	var skel := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if skel != null:
		var root_idx := skel.find_bone("Root")
		var r_here := skel.get_bone_rest(root_idx).basis.get_rotation_quaternion() if root_idx >= 0 else Quaternion.IDENTITY
		if r_here.is_equal_approx(Quaternion.IDENTITY) and not fallback_r_root.is_equal_approx(Quaternion.IDENTITY):
			# Clip GLB already had IDENTITY Root or still encoded old Hips coords?
			# Check Root rest directly; Blender exports via vb.load_body keep body's Root rest.
			pass
		_canonicalize_root(skel, player)
		_update_root_binds(skel)
		skel.reset_bone_poses()
	var err := _save_gltf_raw(scene, path, skel)
	print("upgraded clips ", path, " err=", err)
	scene.free()
	if err != OK:
		return err
	var check := _load_gltf_raw(path)
	if check == null:
		printerr("verify clip failed: cannot reload ", path)
		return 1
	var c_skel := check.find_child("Skeleton3D", true, false) as Skeleton3D
	var c_player := check.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var c_root := c_skel.find_bone("Root") if c_skel != null else -1
	var ok := c_skel != null and c_root >= 0 and c_skel.get_bone_rest(c_root).is_equal_approx(Transform3D.IDENTITY)
	if ok and c_player != null:
		for lib_name in c_player.get_animation_library_list():
			var lib := c_player.get_animation_library(lib_name)
			for anim_name in lib.get_animation_list():
				var anim := lib.get_animation(anim_name)
				if anim.get_track_count() > 0 and not String(anim.track_get_path(0)).contains(":"):
					ok = false
					break
			if not ok:
				break
	check.free()
	return OK if ok else 1


static func _canonicalize_root(skel: Skeleton3D, player: AnimationPlayer) -> Quaternion:
	var root_idx := skel.find_bone("Root")
	var hips_idx := skel.find_bone("Hips")
	if root_idx < 0 or hips_idx < 0:
		return Quaternion.IDENTITY
	var r_root := skel.get_bone_rest(root_idx).basis.get_rotation_quaternion().normalized()
	if r_root.is_equal_approx(Quaternion.IDENTITY):
		return Quaternion.IDENTITY

	skel.set_bone_rest(root_idx, Transform3D.IDENTITY)
	var hips_rest := skel.get_bone_rest(hips_idx)
	var new_hips_basis := Basis(r_root) * hips_rest.basis
	var new_hips_origin := r_root * hips_rest.origin
	skel.set_bone_rest(hips_idx, Transform3D(new_hips_basis, new_hips_origin))

	if player != null:
		var r_inv := r_root.inverse()
		for lib_name in player.get_animation_library_list():
			var lib := player.get_animation_library(lib_name)
			for anim_name in lib.get_animation_list():
				var anim := lib.get_animation(anim_name)
				for t in anim.get_track_count():
					var bone := String(anim.track_get_path(t).get_concatenated_subnames())
					var ttype := anim.track_get_type(t)
					if bone == "Root" and ttype == Animation.TYPE_ROTATION_3D:
						for k in anim.track_get_key_count(t):
							var q := anim.track_get_key_value(t, k) as Quaternion
							anim.track_set_key_value(t, k, (q * r_inv).normalized())
					elif bone == "Hips" and ttype == Animation.TYPE_POSITION_3D:
						for k in anim.track_get_key_count(t):
							var p := anim.track_get_key_value(t, k) as Vector3
							anim.track_set_key_value(t, k, r_root * p)
					elif bone == "Hips" and ttype == Animation.TYPE_ROTATION_3D:
						for k in anim.track_get_key_count(t):
							var q := anim.track_get_key_value(t, k) as Quaternion
							anim.track_set_key_value(t, k, (r_root * q).normalized())
	return r_root


static func _update_root_binds(skel: Skeleton3D) -> void:
	var root_idx := skel.find_bone("Root")
	if root_idx < 0:
		return
	for node in skel.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null:
			continue
		var skin := mi.skin.duplicate() as Skin
		for i in skin.get_bind_count():
			var bname := String(skin.get_bind_name(i))
			var bidx := skin.get_bind_bone(i)
			if bname == "Root" or (bname == "" and bidx == root_idx):
				skin.set_bind_pose(i, Transform3D.IDENTITY)
		mi.skin = skin


static func _add_twist_bones_and_weights(skel: Skeleton3D) -> void:
	var added := false
	for spec: Array in TWIST_SPECS:
		var twist_name: String = spec[0]
		var parent_name: String = spec[1]
		if skel.find_bone(twist_name) < 0:
			var parent_idx := skel.find_bone(parent_name)
			if parent_idx < 0:
				continue
			var new_idx := skel.add_bone(twist_name)
			skel.set_bone_parent(new_idx, parent_idx)
			skel.set_bone_rest(new_idx, Transform3D.IDENTITY)
			skel.set_bone_pose(new_idx, Transform3D.IDENTITY)
			added = true
	if not added:
		return

	# Transfer limb vertex weights smoothly onto the 6 twist bones on PartBody & PartLegs.
	for part_name: String in ["PartBody", "PartLegs"]:
		var mi := skel.get_node_or_null(part_name) as MeshInstance3D
		if mi == null or mi.mesh == null or mi.skin == null:
			continue
		var skin := mi.skin.duplicate() as Skin
		var uses_names := false
		for i in skin.get_bind_count():
			if skin.get_bind_name(i) != "":
				uses_names = true
				break
		var bind_by_bone := {}
		for i in skin.get_bind_count():
			var bname := String(skin.get_bind_name(i))
			if bname == "" and skin.get_bind_bone(i) >= 0 and skin.get_bind_bone(i) < skel.get_bone_count():
				bname = skel.get_bone_name(skin.get_bind_bone(i))
			if bname != "":
				bind_by_bone[bname] = i
		for spec: Array in TWIST_SPECS:
			var twist_name: String = spec[0]
			var twist_idx := skel.find_bone(twist_name)
			if twist_idx >= 0 and not bind_by_bone.has(twist_name):
				var inv := skel.get_bone_global_rest(twist_idx).inverse()
				var new_bind := skin.get_bind_count()
				if uses_names:
					skin.add_named_bind(twist_name, inv)
				else:
					skin.add_bind(twist_idx, inv)
				bind_by_bone[twist_name] = new_bind
		mi.skin = skin

		var src := mi.mesh as ArrayMesh
		var dst := ArrayMesh.new()
		for s in src.get_surface_count():
			var arr := src.surface_get_arrays(s)
			var mat := src.surface_get_material(s)
			var fmt := src.surface_get_format(s)
			_reweight_surface(arr, skel, bind_by_bone)
			var flags: int = fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			if arr[Mesh.ARRAY_CUSTOM0] != null:
				flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
			dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
			if mat != null:
				dst.surface_set_material(s, mat)
		mi.mesh = dst


static func _reweight_surface(arr: Array, skel: Skeleton3D, bind_by_bone: Dictionary) -> void:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	if verts.is_empty() or bones.is_empty() or weights.is_empty():
		return
	var per := bones.size() / verts.size()
	var transfers := []
	for spec: Array in TWIST_SPECS:
		var twist_name: String = spec[0]
		var parent_name: String = spec[1]
		var child_name: String = spec[2]
		if not bind_by_bone.has(parent_name) or not bind_by_bone.has(twist_name):
			continue
		var p_idx := skel.find_bone(parent_name)
		var c_idx := skel.find_bone(child_name)
		if p_idx < 0 or c_idx < 0:
			continue
		var a := skel.get_bone_global_rest(p_idx).origin
		var b := skel.get_bone_global_rest(c_idx).origin
		var axis := b - a
		var len_sq := axis.length_squared()
		if len_sq < 1e-6:
			continue
		transfers.append({
			"parent_bind": int(bind_by_bone[parent_name]),
			"twist_bind": int(bind_by_bone[twist_name]),
			"a": a,
			"axis": axis,
			"len_sq": len_sq,
			"mode": String(spec[3]),
			"max_share": float(spec[4]),
		})

	for v in verts.size():
		var p := verts[v]
		var slot_map := {}
		var base := v * per
		for k in per:
			var w := weights[base + k]
			if w > 0.0:
				var bi := bones[base + k]
				slot_map[bi] = slot_map.get(bi, 0.0) + w
		for tr: Dictionary in transfers:
			var pb: int = tr["parent_bind"]
			if not slot_map.has(pb):
				continue
			var t := clampf((p - (tr["a"] as Vector3)).dot(tr["axis"] as Vector3) / float(tr["len_sq"]), 0.0, 1.0)
			var share := 0.0
			if tr["mode"] == "distal":
				share = smoothstep(0.15, 0.95, t) * float(tr["max_share"])
			else:
				share = (1.0 - smoothstep(0.0, 0.65, t)) * float(tr["max_share"])
			if share <= 0.001:
				continue
			var move := float(slot_map[pb]) * share
			slot_map[pb] = float(slot_map[pb]) - move
			var tb: int = tr["twist_bind"]
			slot_map[tb] = slot_map.get(tb, 0.0) + move

		# Pack top `per` weights, renormalized to sum 1.0.
		var pairs := []
		for bi in slot_map:
			var w: float = slot_map[bi]
			if w > 1e-5:
				pairs.append([w, bi])
		pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
		var sum := 0.0
		for k in mini(per, pairs.size()):
			sum += float(pairs[k][0])
		for k in per:
			if k < pairs.size() and sum > 1e-6:
				bones[base + k] = int(pairs[k][1])
				weights[base + k] = float(pairs[k][0]) / sum
			else:
				bones[base + k] = 0
				weights[base + k] = 0.0
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights


func _verify_glb(path: String) -> int:
	var scene := _load_gltf_raw(path)
	if scene == null:
		printerr("verify failed: cannot load ", path)
		return 1
	var skel := scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var root_idx := skel.find_bone("Root")
	var root_rest := skel.get_bone_rest(root_idx)
	var body := skel.get_node_or_null("PartBody") as MeshInstance3D
	var legs := skel.get_node_or_null("PartLegs") as MeshInstance3D
	var hairs := scene.find_children("Hair_*", "MeshInstance3D", true, false).size()
	var body_arr := (body.mesh as ArrayMesh).surface_get_arrays(0)
	var legs_arr := (legs.mesh as ArrayMesh).surface_get_arrays(0)
	var has_custom0 := body_arr[Mesh.ARRAY_CUSTOM0] != null and legs_arr[Mesh.ARRAY_CUSTOM0] != null
	var anims := 0
	if player != null:
		for l in player.get_animation_library_list():
			anims += player.get_animation_library(l).get_animation_list().size()
	print("VERIFY ", path, ": bones=", skel.get_bone_count(),
			" root_id=", root_rest.is_equal_approx(Transform3D.IDENTITY),
			" custom0=", has_custom0, " hairs=", hairs, " anims=", anims)
	var ok := skel.get_bone_count() >= 71 and root_rest.is_equal_approx(Transform3D.IDENTITY) and has_custom0 and hairs >= 6 and anims >= 250
	scene.free()
	return OK if ok else 1
