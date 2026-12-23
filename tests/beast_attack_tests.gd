extends RefCounted
## The blows of the enemies that fight up close, on their bodies: every
## beast on its feet visibly draws back before its blow and strikes with it
## (standing, they once showed nothing at all), the blow reaches its hit
## frame as the melee lands it, the body comes back without a jump, and on
## the move its legs stay with the gait (`BeastAttack`). A swordsman's heavy
## blow never spins the wrist round in a frame, nor does a knife turning
## over in the fist (`WeaponArm.turn_over_time`).

const MeleeFoes := preload("res://tests/melee_foes.gd")
const LEGS := ["UpperLeg.L", "MidLeg.L", "UpperLeg.R", "MidLeg.R"]
const TRUNK := ["Torso", "Chest", "Neck", "Head"]
## A blow watched (frames), and the most any bone's turn may change from one
## frame to the next through it (radians).
const FRAMES := 95
const JUMP := 0.5


static func run(t: Node) -> void:
	print("Enemy blows on the body")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42)
	raid.far_detail_step = 1
	await t.frames(3)
	for bot: Variant in raid.bots:
		(bot as Actor).get_node("Brain").set_physics_process(false)
		(bot as Actor).global_position += Vector3(0, -500, 0)
	raid.player.global_position += Vector3(0, -500, 0)
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(600, 1, 600)
	floor.add_child(shape)
	raid.add_child(floor)
	floor.global_position = Vector3(0, 300, 0)

	var bodies := {}
	for foe: String in MeleeFoes.BEASTS + (["vanguard", "tide_runner", "salvage_runner"] as Array[String]):
		var body := MeleeFoes.build(foe)
		t.check(body != null, "%s is built as its world builds it" % foe)
		if body == null:
			continue
		raid.add_child(body)
		body.protected_left = 0.0
		body.max_stamina = 100000.0
		body.stamina = 100000.0
		body.global_position = Vector3(bodies.size() * 12.0 - 72.0, 300.6, 0.0)
		bodies[foe] = body
	await t.frames(60)
	var watched: Array[Watch] = []
	for foe: String in bodies:
		watched.append(Watch.new(foe, bodies[foe]))
	await _blow(t, watched, "primary_pressed")
	for w in watched:
		if w.beast == null:
			t.check(w.jump < 1.2, "%s's blow never throws its wrist round in a frame (%.2f)" % [w.foe, w.jump])
			continue
		t.check(w.drawn > 0.12, "%s standing draws back before its blow (%.2f rad)" % [w.foe, w.drawn])
		t.check(w.struck > 0.2, "%s standing strikes with its body (%.2f rad)" % [w.foe, w.struck])
		t.check(w.off_hit >= 0.0 and w.off_hit < 2.5, "%s's body is at the hit as the blow lands (%.1f frames off)" % [w.foe, w.off_hit])
		t.check(w.jump < JUMP, "%s's blow runs on without a jump (%.2f at frame %d)" % [w.foe, w.jump, w.jump_at])
		t.check(w.beast.weight <= 0.0, "%s gives its body back after the blow" % w.foe)
	await _blow(t, watched, "tertiary_pressed")
	for w in watched:
		# A knife still snaps back harder than a sword does.
		var most := JUMP if w.beast != null else (1.3 if w.foe == "salvage_runner" else 1.0)
		t.check(w.jump < most, "%s's heavy blow runs on without a jump (%.2f at frame %d)" % [w.foe, w.jump, w.jump_at])

	# On the move the gait keeps the legs.
	for w in watched:
		w.body.cmd.move = Vector2(0, 1)
	await t.frames(40)
	for w in watched:
		w.body.cmd.primary_pressed = true
	for i in 20:
		await t.frames(1)
		for w in watched:
			w.body.cmd.clear_one_shots()
	for w in watched:
		if w.beast != null:
			t.check(w.beast.weight > 0.5 and (w.beast.legs < 0.1 or w.speed() < 0.7),
					"%s striking on the move leaves its legs to the gait" % w.foe)
		w.body.cmd.move = Vector2.ZERO
	raid.queue_free()
	await t.frames(3)
	Look.enabled = false


static func _blow(t: Node, watched: Array[Watch], press: String) -> void:
	for w in watched:
		w.start()
		w.body.cmd.set(press, true)
	for i in FRAMES:
		await t.frames(1)
		for w in watched:
			w.body.cmd.clear_one_shots()
	for w in watched:
		w.watching = false


## One body's blow, read off its skeleton as each pose is finished.
class Watch:
	var foe := ""
	var body: Actor
	var melee: MeleeWeapon
	var beast: Node
	var skeleton: Skeleton3D
	var watching := false
	var drawn := 0.0
	var struck := 0.0
	var jump := 0.0
	var jump_at := 0
	var off_hit := INF
	var _bones: Array[int] = []
	var _stood: Array[Quaternion] = []
	var _last: Array[Quaternion] = []
	var _speed: Array[Vector3] = []
	var _frame := 0

	func _init(name: String, actor: Actor) -> void:
		foe = name
		body = actor
		melee = actor.get_active_weapon() as MeleeWeapon
		var skin: Node = actor.get_node("Skin")
		beast = skin.beast_attack
		skeleton = skin._skeleton
		for bone: String in (TRUNK if beast != null else ["Chest", "Wrist.R"]):
			_bones.append(skeleton.find_bone(bone))
		skeleton.skeleton_updated.connect(_note)

	func start() -> void:
		watching = true
		drawn = 0.0
		struck = 0.0
		jump = 0.0
		off_hit = INF
		_stood.clear()
		_last.clear()
		_speed.clear()
		_frame = 0

	func speed() -> float:
		return Vector2(body.velocity.x, body.velocity.z).length()

	func _note() -> void:
		if not watching:
			return
		_frame += 1
		var now: Array[Quaternion] = []
		for bone in _bones:
			now.append((body.global_basis.orthonormalized().inverse() * skeleton.global_basis.orthonormalized()
					* skeleton.get_bone_global_pose(bone).basis.orthonormalized()).get_rotation_quaternion())
		if _stood.is_empty():
			_stood = now
		var arc := melee.swing_arc()
		for i in now.size():
			var off := now[i].angle_to(_stood[i])
			if melee.is_winding_up() and arc < 0.0:
				drawn = maxf(drawn, off)
			else:
				struck = maxf(struck, off)
			if _last.is_empty():
				continue
			var turn := now[i] * _last[i].inverse()
			if turn.w < 0.0:
				turn = -turn
			var v := turn.get_axis() * turn.get_angle() if turn.get_angle() > 0.0001 else Vector3.ZERO
			if _speed.size() > i:
				if (v - _speed[i]).length() > jump:
					jump = (v - _speed[i]).length()
					jump_at = _frame
				_speed[i] = v
			else:
				_speed.append(v)
		_last = now
		if beast != null and beast.clip != "" and arc >= 0.5 and off_hit == INF:
			off_hit = beast.frame - float(beast._marks[beast.clip]["hit"])
