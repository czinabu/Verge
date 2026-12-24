extends RefCounted
## Blades with weight (weapon review, rank 7): each kind of melee weapon has
## a swing of its own to hear, begun as the blade begins to move and silent
## for a feint; the trail is laid along the edge as the arm shows it and is
## gone soon after; and no arm turns over in one frame: a hammer's off elbow
## through its windup and recovery, its wrist at the hit, a sword's wrist
## through its heavy (`WeaponArm._carry_off_elbow`, `swing_roll_rate`,
## `clip_thrust`). The bones are read as they are shown.

const BladeTrail := preload("res://core/visual/blade_trail.gd")
## The most a bone may turn in one frame (degrees). The hammer's elbow went
## 174 and its wrist 121, the sword's wrist 31 to and fro.
const ELBOW_MOST := 75.0
const WRIST_MOST := 80.0
const THRUST_ROLL_MOST := 20.0


static func run(t: Node) -> void:
	print("Blade weight: swing voices, a trail on the edge, arms that never flip")
	_voices(t)
	Look.enabled = true
	_edges(t)
	await _swing(t, "hammer_breaker", false)
	await _swing(t, "blade_scrap", true)
	Look.enabled = false


static func _voices(t: Node) -> void:
	var heard := {}
	for id: String in ItemDB.all_ids():
		if not ItemDB.has_tag(id, "melee"):
			continue
		var voice: String = ItemDB.item_stats(id).get("swing_voice", "swing_blade")
		heard[voice] = true
		t.check(Sfx.WORLD_VOICES.has(voice), "%s swings with a voice there is (%s)" % [id, voice])
		if voice != "swing":
			t.check(ResourceLoader.exists("res://assets/sounds/world/%s_1.ogg" % voice), "%s has its takes" % voice)
	t.check(heard.size() >= 6, "knife, blade, katana, axe, spear and hammer each swing with their own (%d)" % heard.size())


static func _edges(t: Node) -> void:
	for id: String in ["blade_scrap", "blade_arc", "knife_gutter", "axe_splitter", "hammer_breaker", "spear_lancer", "blade_hook"]:
		var weapon := MeleeWeapon.new()
		weapon.item_id = id
		var model := Look.weapon_model(weapon)
		var line: Array = model.get_meta("edge_line", []) if model != null else []
		t.check(line.size() == 2 and (line[1] as Vector3).y > (line[0] as Vector3).y, "%s knows where its edge runs, hand to tip" % id)
		if model != null:
			model.free()
		weapon.free()


## One light (or a held heavy) with `id`, measured frame by frame.
static func _swing(t: Node, id: String, heavy: bool) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [id, "frame_trooper"])
	await t.frames(5)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	p.weapons_locked = false
	p._draw_weapon(0)
	var camera := Camera3D.new()
	raid.add_child(camera)
	camera.global_position = p.global_position + Vector3(0, 1.5, 4)
	camera.make_current()
	await t.frames(60)
	var blade := p.get_active_weapon() as MeleeWeapon
	var skeleton: Skeleton3D = p.get_node("Skin")._skeleton
	var names := ["UpperArm.L", "Wrist.R"]
	var most := {"UpperArm.L": 0.0, "Wrist.R": 0.0, "roll": 0.0}
	var last := {}
	var seen := {"shown": 0, "off": 0.0, "poses": 0}
	blade.swing_shown.connect(func() -> void: seen.shown += 1)
	# (Headless, the skin makes none of its own.)
	var trail := BladeTrail.new()
	p.get_node("Skin").add_child(trail)
	trail.setup(p, skeleton)
	blade.swing_shown.connect(func() -> void: trail.swing(blade))
	var measure := func() -> void:
		var body := p.global_basis.orthonormalized().inverse() * skeleton.global_basis.orthonormalized()
		for name: String in names:
			var now := (body * skeleton.get_bone_global_pose(skeleton.find_bone(name)).basis.orthonormalized()).get_rotation_quaternion()
			if last.has(name):
				var turn: Quaternion = now * (last[name] as Quaternion).inverse()
				turn = -turn if turn.w < 0.0 else turn
				most[name] = maxf(most[name], rad_to_deg(turn.get_angle()))
				if name == "Wrist.R":
					var along := (now * Vector3.UP).normalized()
					most.roll = maxf(most.roll, absf(rad_to_deg((turn.get_axis() * turn.get_angle()).dot(along))) if turn.get_angle() > 0.001 else 0.0)
			last[name] = now
		if trail.visible and not trail._poses.is_empty() and blade.swing_arc() >= 0.0:
			seen.poses = maxi(seen.poses, trail._poses.size())
			var line: Array = blade.visual.get_node("Model").get_meta("edge_line_thrust" if blade.style_now() == "thrust" else "edge_line")
			var tip: Vector3 = blade.visual.get_node("Model").global_transform * (line[1] as Vector3) - p.global_position
			seen.off = maxf(seen.off, tip.distance_to(trail._poses[-1][1]))
	skeleton.skeleton_updated.connect(measure)
	if heavy:
		p.cmd.tertiary_pressed = true
	else:
		p.cmd.primary_pressed = true
	for i in 80:
		await t.frames(1)
		p.cmd.clear_one_shots()
	skeleton.skeleton_updated.disconnect(measure)
	t.check(seen.shown == 1, "%s: one swing begins once (%d)" % [id, seen.shown])
	t.check(seen.poses >= 2 and seen.off < 0.02, "%s: the trail lies on the edge as shown (%d poses, %.1f cm off)" % [id, seen.poses, seen.off * 100.0])
	t.check(not trail.visible, "%s: the trail is gone once the swing is" % id)
	if heavy:
		t.check(most.roll < THRUST_ROLL_MOST, "%s: a heavy thrust never rolls the wrist to and fro (%.0f degrees in a frame)" % [id, most.roll])
	else:
		t.check(most["UpperArm.L"] < ELBOW_MOST, "%s: the off arm never flips over (%.0f degrees in a frame)" % [id, most["UpperArm.L"]])
		t.check(most["Wrist.R"] < WRIST_MOST, "%s: nor the wrist at the hit (%.0f)" % [id, most["Wrist.R"]])
	raid.queue_free()
	await t.frames(3)
