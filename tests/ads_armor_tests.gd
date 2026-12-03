extends RefCounted
## Bulky armor stays out of the aimed first-person view: in the sights the
## eyes come forward over the plates on the stock as far as its upper
## front stands proud of light kit (`WeaponArm.ads_forward`), and the gun's
## sight still sits on the line of the eyes. The same eye point places the
## sights in both views, so third person matches.


static func run(t: Node) -> void:
	print("Armor out of the sights")
	var light: Dictionary = await _aimed(t, "frame_trooper")
	var bulky: Dictionary = await _aimed(t, "frame_bulwark")
	if light.is_empty() or bulky.is_empty():
		return
	t.check(light["forward"] == 0.0,
			"the trooper frame's plates stay out of the view as they are: the eyes keep their place (%.3f m)" % light["forward"])
	var forward: float = light["cheek"].z - bulky["cheek"].z
	# Since the plates were laid close on the body (and the gorget gave way
	# to a yoke on the skin) the Bulwark may need no push at all.
	t.check(forward >= 0.0 and absf(forward - bulky["forward"]) < 0.01,
			"aimed in the Bulwark the eyes come forward only as far as its plates ask (%.3f m, want %.3f)" % [forward, bulky["forward"]])
	for kit: Dictionary in [light, bulky]:
		t.check(kit["off_line"] < 0.03,
				"%s: the sight stays on the line of the eyes (%.3f m off)" % [kit["frame"], kit["off_line"]])


static func _aimed(t: Node, frame_id: String) -> Dictionary:
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine", frame_id])
	await t.frames(10)
	var p := raid.player
	var skin := p.get_node_or_null("Skin")
	t.check(skin != null and skin.arm != null, "%s: the player wears a model with a weapon arm" % frame_id)
	if skin == null or skin.arm == null:
		Look.enabled = false
		raid.queue_free()
		return {}
	p.set_physics_process(false)
	p.weapons_locked = false
	var gun: Gun = null
	for i in p.weapons.size():
		if p.weapons[i] is Gun:
			gun = p.weapons[i]
			p.active_weapon_index = i
			break
	await t.frames(60)
	var pose := ActionPose.of(p)
	p.cmd.secondary = true
	gun._aiming = true
	var waited := 0.0
	while waited < 0.66:
		await t.get_tree().process_frame
		waited += t.get_process_delta_time()
	t.check(pose.ads > 0.99, "%s: the gun is up (%.2f)" % [frame_id, pose.ads])
	var aimed := p.global_basis.orthonormalized() * Basis(Vector3.RIGHT, p.cmd.pitch)
	var ahead := -aimed.z
	var arm = skin.arm
	var skel: Skeleton3D = arm.skeleton
	var seen := {}
	var catch := func() -> void:
		seen["eye"] = skin.eye_point(aimed)
	skel.skeleton_updated.connect(catch)
	await t.frames(3)
	skel.skeleton_updated.disconnect(catch)
	var eye: Vector3 = seen.get("eye", Vector3.ZERO)
	var sight := ActionPose.sight_shown(gun)
	var off_line := ((sight - eye) - ahead * (sight - eye).dot(ahead)).length()
	var out := {
		"frame": frame_id,
		"forward": arm.ads_forward(),
		"cheek": arm.cheek_eye,
		"off_line": off_line,
	}
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
	return out
