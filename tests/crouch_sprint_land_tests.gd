extends RefCounted
## The pack's sprint, crouched walk and landing on a person's body
## (`Locomotion.choose`'s sprint, `Locomotion._crouch_legs_clip`,
## `Locomotion._land_legs`).

const Locomotion := preload("res://core/visual/locomotion.gd")


static func run(t: Node) -> void:
	print("Sprint, crouch and landing clips")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine", "blade_scrap", "frame_trooper"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	raid.zone_rules = false
	var p := raid.player
	p._draw_weapon(p.weapon_for_key(1))
	await t.frames(30)
	p.set_physics_process(false)
	p.velocity = Vector3.ZERO
	var skin: Node = p.get_node_or_null("Skin")
	var loco: Locomotion = skin.locomotion if skin != null else null
	t.check(loco != null and loco.gaits.has("sprint") and loco.crouch_gaits.size() == 4 and loco._crouch_clips.has("crouch_idle"),
			"a person's body knows the pack's sprint, its crouched walk each way and its crouched stand")
	if loco == null or not loco.gaits.has("sprint") or loco.crouch_gaits.size() != 4:
		Look.enabled = false
		raid.queue_free()
		return
	await _sprint(t, p, skin, loco)
	await _crouch(t, p, skin, loco)
	await _landing(t, p, skin, loco)
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)


static func _sprint(t: Node, p: Actor, skin: Node, loco: Locomotion) -> void:
	var ahead := Vector3(0, 0, -p.sprint_speed)
	var sprint: Dictionary = loco.choose(ahead, false, "", 1.0, true)
	t.check(sprint.get("key") == "sprint" and absf(sprint["speed"] * sprint["stride"] * loco.gaits["sprint"].length() - p.sprint_speed) < 0.01,
			"a sprint plays the pack's sprint, the feet planted at the speed it goes (%s, clip %.2f m/s)" % [sprint, loco.gaits["sprint"].length()])
	t.check(loco.choose(ahead, true, "", 1.0, true).get("key") == "move_gun", "with a gun up it runs with the gun raised")
	t.check(loco.choose(Vector3(-p.sprint_speed, 0, 0), false, "", 1.0, true).get("key") != "sprint",
			"a fast strafe never plays the sprint")
	t.check(loco.choose(ahead, false).get("key") == "run", "and without the sprint asked for, a fast run is the run")
	# End to end, from velocity alone, as a remote player's arrives.
	p.velocity = p.global_basis * ahead
	for i in 20:
		skin._process(1.0 / 30.0)
	t.check(skin._current == "sprint", "a body running flat out sprints (%s)" % skin._current)
	p.velocity = p.global_basis * Vector3(0, 0, -p.walk_speed * 0.8)
	for i in 20:
		skin._process(1.0 / 30.0)
	t.check(skin._current == "run", "and slowing to a jog runs again (%s)" % skin._current)
	p.velocity = Vector3.ZERO
	for i in 10:
		skin._process(1.0 / 30.0)


static func _crouch(t: Node, p: Actor, skin: Node, loco: Locomotion) -> void:
	var travel: Dictionary = loco.crouch_gaits
	t.check(travel["crouch_fwd"].z < 0.0 and travel["crouch_back"].z > 0.0 and travel["crouch_left"].x < 0.0
			and travel["crouch_right"].x > 0.0, "each crouched walk clip is measured going its own way")
	var sk: Skeleton3D = loco.skeleton
	var head := sk.find_bone("Head")
	var seen := {}
	var watch := func() -> void:
		var to_actor := p.global_transform.affine_inverse() * sk.global_transform
		seen["head"] = (to_actor * sk.get_bone_global_pose(head).origin).y
		seen["feet"] = minf((to_actor * sk.get_bone_global_pose(loco._lead[2]).origin).y,
				(to_actor * sk.get_bone_global_pose(loco._trail[2]).origin).y)
		var hip := to_actor * sk.get_bone_global_pose(loco._lead[0]).origin
		var knee := to_actor * sk.get_bone_global_pose(loco._lead[1]).origin
		var ankle := to_actor * sk.get_bone_global_pose(loco._lead[2]).origin
		seen["reach"] = (to_actor * (sk.get_bone_global_pose(loco._lead[1]) * loco._foot_on_shin[loco._lead[2]]).origin).distance_to(ankle)
		seen["bend"] = (hip - knee).angle_to(ankle - knee)
	sk.skeleton_updated.connect(watch)
	await t.frames(20)
	var stood: float = seen.get("head", 0.0)
	var stood_feet: float = seen.get("feet", 0.0)
	p.cmd.crouch = true
	p.crouched = true
	p.crouch = 1.0
	await t.frames(30)
	t.check(loco.crouch_legs and loco.crouch_layer() > 0.99 and loco._crouch_key == "crouch_idle",
			"crouched and still, the legs take the pack's crouched stand")
	t.check(absf(stood - float(seen["head"]) - p.crouch_eye_drop) < 0.12,
			"the head comes down about as far as the eyes (%.2f m, the eyes %.2f)" % [stood - float(seen["head"]), p.crouch_eye_drop])
	t.check(absf(float(seen["feet"]) - stood_feet) < 0.06, "with the feet still on the ground (%.2f m)" % (float(seen["feet"]) - stood_feet))
	t.check(float(seen["reach"]) < 0.01 and float(seen["bend"]) < 2.9, "the legs reach the clip's feet, knees bent")
	t.check(skin._in_hand == p.get_active_weapon() and ActionPose.of(p).carry_wanted, "the gun stays in hand, carried")
	var going := {"crouch_fwd": Vector3(0, 0, -1), "crouch_left": Vector3(-1, 0, 0), "crouch_back": Vector3(0, 0, 1),
			"crouch_right": Vector3(1, 0, 0)}
	for key: String in going:
		p.velocity = p.global_basis * (going[key] * p.crouch_speed)
		await t.frames(30)
		t.check(loco._crouch_key == key and absf(loco.crouch_twist) < 0.2 and absf(loco.twist_target - loco.crouch_twist) < 0.001,
				"crouched walking that way plays %s" % key)
		t.check(absf(float(seen["feet"]) - stood_feet) < 0.12 and float(seen["reach"]) < 0.01,
				"a crouched step keeps a foot on the ground (%.2f m)" % (float(seen["feet"]) - stood_feet))
	p.velocity = p.global_basis * Vector3(-p.crouch_speed, 0, -p.crouch_speed)
	await t.frames(30)
	t.check(absf(absf(loco.twist_target) - PI / 4.0) < 0.15, "crouched walking at a slant turns the legs the rest of the way")
	p.velocity = Vector3.ZERO
	p.cmd.crouch = false
	p.crouched = false
	p.crouch = 0.0
	await t.frames(30)
	t.check(not loco.crouch_legs and loco.crouch_layer() == 0.0 and absf(float(seen["head"]) - stood) < 0.03,
			"standing up lets the crouch go")
	sk.skeleton_updated.disconnect(watch)


static func _landing(t: Node, p: Actor, skin: Node, loco: Locomotion) -> void:
	if loco._land_clip.is_empty():
		t.check(false, "a person's body knows the pack's landing")
		return
	var sk: Skeleton3D = loco.skeleton
	var hips := sk.find_bone(loco._hip_name)
	var seen := {}
	var watch := func() -> void:
		var to_actor := p.global_transform.affine_inverse() * sk.global_transform
		seen["hips"] = (to_actor * sk.get_bone_global_pose(hips).origin).y
		seen["reach"] = (to_actor * (sk.get_bone_global_pose(loco._trail[1]) * loco._foot_on_shin[loco._trail[2]]).origin) \
				.distance_to(to_actor * sk.get_bone_global_pose(loco._trail[2]).origin)
	sk.skeleton_updated.connect(watch)
	await t.frames(20)
	var stood: float = seen["hips"]
	skin._on_landed(10.0)
	var lowest := stood
	var laid := 0.0
	for i in 15:
		await t.frames(1)
		lowest = minf(lowest, float(seen["hips"]))
		laid = maxf(laid, loco.landing)
	t.check(laid > 0.0, "a landing plays the pack's landing")
	t.check(stood - lowest > loco.squat_drop * 0.5 * 0.5 and float(seen["reach"]) < 0.01,
			"the knees take it, the hips going down (%.2f m)" % (stood - lowest))
	await t.frames(30)
	t.check(loco.landing < 0.0 and absf(float(seen["hips"]) - stood) < 0.02, "and it is over")
	sk.skeleton_updated.disconnect(watch)
