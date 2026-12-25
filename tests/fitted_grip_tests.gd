extends RefCounted
## A person's weapon hand closes round each melee model's own handle with a
## grip fitted to it in Blender (`tools/blender/make_grips.py`), so the
## fingers wrap the handle instead of sinking into it or floating off it
## (Caleb saw fingers through every handle). `Look.grip_clip` loads one
## finger pose a model per body build; `WeaponArm.use_grip` closes the hand
## with it and runs the handle through the middle of the fitted fingers. The
## same arm poses the body in both views. Check by eye with
## `visual_check.tscn -- <dir> --grips-only`.

const Human := preload("res://core/visual/human.gd")
const BLADES := ["blade_scrap", "blade_arc", "knife_gutter", "axe_splitter", "hammer_breaker"]


static func run(t: Node) -> void:
	print("Fingers fitted to each melee handle")
	_check_clips(t)
	await _check_hand(t)


## Every build has a fitted grip for every melee model that comes from a file.
static func _check_clips(t: Node) -> void:
	var rows: Array = Look.MELEE_MODELS.duplicate()
	rows.append(Look.DEFAULT_MELEE)
	for build: String in Human.BUILDS:
		var missing: Array[String] = []
		for pick: Array in rows:
			if pick[1] == "":
				continue
			var clip: Animation = Look.grip_clip(build, Look.grip_name(pick[1], pick[2]))
			if clip == null or clip.get_track_count() < 15:
				missing.append(Look.grip_name(pick[1], pick[2]))
		t.check(missing.is_empty(), "build %s has a fitted grip for every melee model %s" % [build, missing])
	t.check(Look.grip_clip("m", "Grip_Nothing_10") == null, "a model with no fitted grip has none")
	t.check(Look.grip_clip("beast", Look.grip_name("Verge_Sword.glb", 1.15)) == null, "a body that is not a person's has none")


static func _check_hand(t: Node) -> void:
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 47, ["blade_scrap", "rifle_carbine", "plate_light"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -300, 0)
	await t.frames(10)
	var p := raid.player
	var skin := p.get_node_or_null("Skin")
	t.check(skin != null and skin.arm != null and skin.arm.build in Human.BUILDS,
			"the player's arm knows its body's build")
	if skin == null or skin.arm == null or skin.arm.build == "":
		Look.enabled = false
		raid.queue_free()
		return
	p.set_physics_process(false)
	var arm = skin.arm
	var skel: Skeleton3D = arm.skeleton
	var own_fist: Dictionary = arm._own_grip[0]
	for id: String in BLADES:
		Loadout.equip(p, [id, "rifle_carbine", "plate_light"])
		var blade: MeleeWeapon = null
		for i in p.weapons.size():
			if p.weapons[i] is MeleeWeapon:
				blade = p.weapons[i]
				p.active_weapon_index = i
		await t.frames(70)
		var model := blade.visual.get_node_or_null("Model") if blade != null else null
		t.check(model != null and model.has_meta("grip_clip"), "%s: its model names its fitted grip" % id)
		if model == null:
			continue
		t.check(arm.grip_in_use() == str(model.get_meta("grip_clip")), "%s: the hand closes with it (%s)" % [id, arm.grip_in_use()])
		t.check(arm._fist != own_fist, "%s: the fingers take the fitted pose, not the one fist" % id)
		# Posed: the handle's line runs through the middle of the fingers'
		# ring, and the fingers lie round it, not across it.
		var seen := {}
		var catch := func() -> void:
			var wrist: Transform3D = skel.get_bone_global_pose(arm._wrist)
			seen["ring"] = skel.global_transform * (wrist * (arm.handle_middle() as Vector3))
			seen["axis"] = (skel.global_basis * (wrist.basis * arm.handle_axis())).normalized()
			seen["joints"] = []
			for finger: String in ["Index", "Middle", "Ring"]:
				var bone := skel.find_bone(finger + "3.R")
				if bone >= 0:
					seen["joints"].append(skel.global_transform * skel.get_bone_global_pose(bone).origin)
			seen["handle"] = blade.visual.global_position
			seen["up"] = blade.visual.global_basis.y.normalized()
		skel.skeleton_updated.connect(catch)
		await t.frames(3)
		skel.skeleton_updated.disconnect(catch)
		if not seen.has("ring"):
			t.check(false, "%s: posed" % id)
			continue
		var up: Vector3 = seen["up"]
		var handle: Vector3 = seen["handle"]
		var across := func(q: Vector3) -> float:
			var d := q - handle
			return (d - up * d.dot(up)).length()
		var off: float = across.call(seen["ring"])
		t.check(off < 0.015, "%s: the handle runs through the middle of the fitted fingers (%.3f m off)" % [id, off])
		var lean := rad_to_deg(acos(clampf(absf(up.dot(seen["axis"])), 0.0, 1.0)))
		t.check(lean < 15.0, "%s: and lies along the fitted fingers (%.1f deg off)" % [id, lean])
		var far := 0.0
		for q: Vector3 in seen["joints"]:
			far = maxf(far, across.call(q))
		t.check(far < 0.085, "%s: the fingers wrap the handle (furthest joint %.3f m off its line)" % [id, far])
	# A gun takes the one fist back.
	for i in p.weapons.size():
		if p.weapons[i] is Gun:
			p.active_weapon_index = i
	await t.frames(70)
	t.check(arm.grip_in_use() == "" and arm._fist == own_fist, "a gun in hand takes the one fist back")
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
