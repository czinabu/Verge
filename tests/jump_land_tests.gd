extends RefCounted
## The jump, the running leap, the long fall and the landings keyed in Blender
## (`tools/blender/clips/jump.py`), driven by real commands on the Test Range:
## the legs push off, draw up and reach for the ground, a leap goes off
## whichever foot is down and lands in the stride, and the knees take the
## landing, all without a snap.

const Hook := preload("res://core/visual/weapon_arm.gd").Hook
const BONES: Array[String] = ["Hips", "Head", "UpperLeg.L", "UpperLeg.R", "LowerLeg.L", "LowerLeg.R", "Foot.L", "Foot.R", "Toe.L", "Toe.R",
	"Wrist.L", "Wrist.R"]


## What each frame showed, in the actor's space (y up from its feet).
class Watch:
	var body: Actor
	var skeleton: Skeleton3D
	var loco: Variant
	var bones := {}
	var rows: Array[Dictionary] = []

	func read() -> void:
		var to_actor := body.global_transform.affine_inverse() * skeleton.global_transform
		var row := {"at": body.global_position, "air": body.airborne_time, "vy": body.velocity.y, "go": loco._air_at,
				"clip": loco.current_anim}
		for bone: String in bones:
			row[bone] = (to_actor * skeleton.get_bone_global_pose(bones[bone])).origin
		rows.append(row)


static func run(t: Node) -> void:
	print("Jumps and landings")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, ["rifle_carbine"])
	await t.frames(20)
	for bot: Variant in raid.bots:
		(bot as Actor).get_node("Brain").set_physics_process(false)
		(bot as Actor).global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p.max_stamina = 100000.0
	p.stamina = p.max_stamina
	p.flight.enabled = false
	var home := _floor(raid, p.global_position + Vector3(0, 300, 0))
	var skin: Node = p.get_node_or_null("Skin")
	var loco: Variant = skin.locomotion if skin != null else null
	t.check(loco != null and loco.knows_jump(), "a person knows the jump, the leaps, the fall and the landings")
	if loco == null or not loco.knows_jump():
		Look.enabled = false
		raid.queue_free()
		return
	var watch := Watch.new()
	watch.body = p
	watch.loco = loco
	watch.skeleton = loco.skeleton
	for bone in BONES:
		watch.bones[bone] = watch.skeleton.find_bone(bone)
	var probe: SkeletonModifier3D = Hook.new()
	probe.run = watch.read
	watch.skeleton.add_child(probe)
	for kit: String in ["empty hands", "a rifle"]:
		p._draw_weapon(-1 if kit == "empty hands" else 0)
		await _on_the_spot(t, p, watch, home, kit)
		await _leaps(t, p, watch, home, kit)
		await _drops(t, p, watch, home, kit)
	probe.queue_free()
	Look.enabled = false
	raid.queue_free()


static func _on_the_spot(t: Node, p: Actor, watch: Watch, home: Vector3, kit: String) -> void:
	await _home(t, p, home)
	var stood: float = (watch.rows.back()["Hips"] as Vector3).y
	watch.rows.clear()
	await _jump(t, p)
	await t.frames(80)
	var air := _air(watch.rows)
	t.check(air.size() > 36, "with %s: a jump on the spot (%d frames up)" % [kit, air.size()])
	if air.size() < 30:
		return
	var early: Dictionary = air[5]
	t.check(_knee(early, "L") < 30.0 and _knee(early, "R") < 30.0 and (early["Foot.L"] as Vector3).y - (early["Toe.L"] as Vector3).y > 0.1,
			"it pushes off: the knees straight (%.0f and %.0f deg), the toes last" % [_knee(early, "L"), _knee(early, "R")])
	var top: Dictionary = air[air.size() / 2]
	t.check(_knee(top, "L") > 70.0 and _knee(top, "R") > 60.0, "the knees draw up to the top (%.0f and %.0f deg)" % [_knee(top, "L"), _knee(top, "R")])
	var last: Dictionary = air.back()
	t.check(_knee(last, "L") < 50.0 and _low(last) > -0.05 and _low(last) < 0.10,
			"and the legs reach for the ground (knee %.0f deg, foot %.2f m over it)" % [_knee(last, "L"), _low(last)])
	var down := _ground(watch.rows)
	var lowest := INF
	for row in down:
		lowest = minf(lowest, (row["Hips"] as Vector3).y)
	t.check(stood - lowest > 0.1 and stood - lowest < 0.28, "the knees take the landing (hips down %.2f m)" % (stood - lowest))
	t.check(absf((down.back()["Hips"] as Vector3).y - stood) < 0.02, "and it stands up again")
	var slid := 0.0
	for bone: String in ["Toe.L", "Toe.R"]:
		slid = maxf(slid, _flat(down[4][bone] + down[4]["at"]).distance_to(_flat(down[20][bone] + down[20]["at"])))
	t.check(slid < 0.04, "over feet that stay where they came down (%.3f m)" % slid)
	_no_snap(t, watch.rows)


## A leap from either half of the stride: off the foot that is down, onto the
## other, which is where the stride goes on from.
static func _leaps(t: Node, p: Actor, watch: Watch, home: Vector3, kit: String) -> void:
	var skin: Node = p.get_node("Skin")
	var player: AnimationPlayer = skin._player
	for from: float in [0.15, 0.65]:
		await _home(t, p, home)
		p.cmd.move = Vector2(0, 1)
		await t.frames(60)
		for i in 60:
			var phase := player.current_animation_position / maxf(player.current_animation_length, 0.01)
			if absf(phase - from) < 0.04:
				break
			await t.frames(1)
		watch.rows.clear()
		await _jump(t, p)
		await t.frames(70)
		var lead := "R" if from < 0.5 else "L"
		var trail := "L" if from < 0.5 else "R"
		var tag := "with %s, leaping off the %s foot: " % [kit, "left" if trail == "L" else "right"]
		var air := _air(watch.rows)
		if air.size() < 30:
			t.check(false, tag + "it leaves the ground")
			continue
		var top: Dictionary = air[air.size() / 2]
		var split: float = (top["Foot." + trail] as Vector3).z - (top["Foot." + lead] as Vector3).z
		t.check(split > 0.7, tag + "the other leads, the stride open (%.2f m)" % split)
		var down := _ground(watch.rows)
		var first: Dictionary = down[1]
		t.check((first["Foot." + lead] as Vector3).z < (first["Hips"] as Vector3).z - 0.1
				and (first["Toe." + lead] as Vector3).y < 0.06 and (first["Toe." + trail] as Vector3).y > 0.2,
				tag + "and is the one that lands, out in front")
		var slid := _flat(down[2]["Toe." + lead] + down[2]["at"]).distance_to(_flat(down[7]["Toe." + lead] + down[7]["at"]))
		t.check(slid < 0.12, tag + "and holds the ground as the body runs on over it (%.2f m)" % slid)
		_no_snap(t, watch.rows)


static func _drops(t: Node, p: Actor, watch: Watch, home: Vector3, kit: String) -> void:
	await _home(t, p, home)
	var stood: float = (watch.rows.back()["Hips"] as Vector3).y
	p.global_position = home + Vector3(0, 4.0, 0)
	p.velocity = Vector3.ZERO
	watch.rows.clear()
	await t.frames(110)
	var air := _air(watch.rows)
	var down := _ground(watch.rows)
	var bent := 0.0
	for row in air:
		bent = maxf(bent, maxf(_knee(row, "L"), _knee(row, "R")))
	t.check(bent < 85.0, "with %s, a 4 m drop: the legs hang under the body (knee at most %.0f deg)" % [kit, bent])
	var lowest := INF
	for row in down:
		lowest = minf(lowest, (row["Hips"] as Vector3).y)
	t.check(stood - lowest > 0.28 and stood - lowest < 0.5, "it goes right down on the landing (hips down %.2f m)" % (stood - lowest))
	t.check(absf((down.back()["Hips"] as Vector3).y - stood) < 0.02, "and is up again within a second")
	var loco = p.get_node("Skin").locomotion
	p.get_node("Skin")._on_landed(1.3)
	await t.frames(3)
	t.check(loco.landing >= 0.0 and loco._land_weight() < 0.01, "a few centimeters down is no landing, only a give in the knees")
	await t.frames(40)
	_no_snap(t, watch.rows)


static func _no_snap(t: Node, rows: Array[Dictionary]) -> void:
	var most := 0.0
	var at := ""
	for i in range(1, rows.size()):
		for bone in BONES:
			var by: float = (rows[i][bone] as Vector3).distance_to(rows[i - 1][bone])
			if by > most:
				most = by
				at = "%s, frame %d, %.2f s in the air" % [bone, i, rows[i]["air"]]
	t.check(most < 0.2, "without a snap (%.2f m in a frame at most: %s)" % [most, at])


## How far a knee is bent (degrees, 0 straight).
static func _knee(row: Dictionary, side: String) -> float:
	var knee: Vector3 = row["LowerLeg." + side]
	return 180.0 - rad_to_deg(((row["UpperLeg." + side] as Vector3) - knee).angle_to((row["Foot." + side] as Vector3) - knee))


static func _low(row: Dictionary) -> float:
	return minf((row["Toe.L"] as Vector3).y, (row["Toe.R"] as Vector3).y)


static func _flat(at: Vector3) -> Vector3:
	return Vector3(at.x, 0.0, at.z)


static func _air(rows: Array[Dictionary]) -> Array[Dictionary]:
	return rows.filter(func(row: Dictionary) -> bool: return row["air"] > 0.0)


## The frames after the body came down.
static func _ground(rows: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var been := false
	for row in rows:
		been = been or row["air"] > 0.0
		if been and row["air"] <= 0.0:
			out.append(row)
	return out


static func _jump(t: Node, p: Actor) -> void:
	p.cmd.jump = true
	p.cmd.jump_pressed = true
	for i in 6:
		await t.frames(1)
		if p.airborne_time > 0.0:
			break
	p.cmd.jump_pressed = false


static func _home(t: Node, p: Actor, home: Vector3) -> void:
	p.cmd.move = Vector2.ZERO
	p.cmd.sprint = false
	p.cmd.jump = false
	p.global_position = home
	p.velocity = Vector3.ZERO
	p.cmd.yaw = 0.0
	await t.frames(70)


## A bare floor of its own high over the range.
static func _floor(raid: Raid, at: Vector3) -> Vector3:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	shape.shape = box
	body.add_child(shape)
	raid.add_child(body)
	body.global_position = at
	return at + Vector3(0, 0.52, 0)
