extends RefCounted
## The crouched walk and the slide keyed in Blender
## (`tools/blender/clips/crouch.py`), driven by real commands on the Test
## Range: crouched feet hold the ground under level hips, a slide sits the
## body down under its own eyes, and it comes up out of it without a bob or
## a snap, into a run, a stand or a crouch.

const Hook := preload("res://core/visual/weapon_arm.gd").Hook


## What a watched frame read, in the actor's space (y up from the floor).
class Watch:
	var body: Actor
	var skeleton: Skeleton3D
	var bones := {}
	var rows: Array[Dictionary] = []

	func read() -> void:
		var to_actor := body.global_transform.affine_inverse() * skeleton.global_transform
		var row := {"at": body.global_position, "eyes": body.get_eye_position().y - body.global_position.y}
		for bone: String in bones:
			row[bone] = (to_actor * skeleton.get_bone_global_pose(bones[bone])).origin
		rows.append(row)


static func run(t: Node) -> void:
	print("Crouched walk and slide")
	Look.enabled = true
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [])
	await t.frames(20)
	for bot: Variant in raid.bots:
		(bot as Actor).get_node("Brain").set_physics_process(false)
		(bot as Actor).global_position += Vector3(0, -500, 0)
	var p := raid.player
	p.protected_left = 0.0
	p.weapons_locked = false
	p._draw_weapon(-1)
	p.max_stamina = 100000.0
	p.stamina = p.max_stamina
	var home := _floor(raid, p.global_position + Vector3(0, 300, 0))
	var skin: Node = p.get_node_or_null("Skin")
	var loco: Variant = skin.locomotion if skin != null else null
	t.check(loco != null and loco.crouch_gaits.size() == 4 and loco._slide_anim != null, "a person knows the crouched walks and the slide")
	if loco == null or loco._slide_anim == null:
		Look.enabled = false
		raid.queue_free()
		return
	for key: String in loco.crouch_gaits:
		t.check(is_equal_approx((loco.crouch_gaits[key] as Vector3).length(), p.crouch_speed), "%s is keyed at the pace a crouched body goes" % key)
	var watch := Watch.new()
	watch.body = p
	watch.skeleton = loco.skeleton
	for bone: String in ["Hips", "Head", "Foot.L", "Foot.R", "Toe.L", "Toe.R"]:
		watch.bones[bone] = watch.skeleton.find_bone(bone)
	var probe: SkeletonModifier3D = Hook.new()
	probe.run = watch.read
	watch.skeleton.add_child(probe)
	await _walks(t, p, watch, home)
	for ending: String in ["a run", "a stand", "a crouch"]:
		await _slide(t, p, watch, loco, home, ending)
	probe.queue_free()
	Look.enabled = false
	raid.queue_free()


static func _walks(t: Node, p: Actor, watch: Watch, home: Vector3) -> void:
	var ways := {"ahead": Vector2(0, 1), "back": Vector2(0, -1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}
	for way: String in ways:
		await _home(t, p, home)
		p.cmd.crouch = true
		p.cmd.move = ways[way]
		await t.frames(60)
		watch.rows.clear()
		await t.frames(88)
		var hips := _heights(watch.rows, "Hips")
		t.check(hips.y - hips.x < 0.06, "crouched %s the hips stay level (%.3f m up and down)" % [way, hips.y - hips.x])
		var slid := _slid(watch.rows)
		t.check(slid < 0.35, "and the foot that is down holds the ground (slides %.2f m/s)" % slid)
		var low := minf(_heights(watch.rows, "Toe.L").x, _heights(watch.rows, "Toe.R").x)
		t.check(low > -0.03, "and no foot goes through the floor (%.3f m)" % low)


static func _slide(t: Node, p: Actor, watch: Watch, loco: Variant, home: Vector3, ending: String) -> void:
	await _home(t, p, home)
	p.cmd.move = Vector2(0, 1)
	p.cmd.sprint = true
	await t.frames(60)
	watch.rows.clear()
	p.cmd.slide = true
	for i in 10:
		await t.frames(1)
		if p.is_sliding():
			break
	p.cmd.slide = false
	t.check(p.is_sliding(), "into %s: it slides" % ending)
	if ending != "a run":
		p.cmd.move = Vector2.ZERO
		p.cmd.sprint = false
	p.cmd.crouch = ending == "a crouch"
	await t.frames(30)
	var down: Dictionary = watch.rows.back()
	t.check(loco._slide_phase == loco.SLIDE_HOLD, "it is down within half a second")
	var hips: Vector3 = down["Hips"]
	t.check(hips.y > 0.1 and hips.y < 0.3, "sitting on the ground (hips at %.2f m)" % hips.y)
	var gap: float = (down["Head"] as Vector3).y - float(down["eyes"])
	t.check(absf(gap) < 0.22, "its head where its eyes are (%.2f m off)" % gap)
	t.check((down["Foot.L"] as Vector3).z < hips.z - 0.6 and absf((down["Foot.R"] as Vector3).z - hips.z) < 0.6,
			"the left leg out ahead, the right folded under")
	for i in 60:
		if not p.is_sliding():
			break
		await t.frames(1)
	watch.rows.clear()
	await t.frames(40)
	# Up in one go, and never faster than a body can.
	var fell := 0.0
	var top := -INF
	var jump := 0.0
	for i in watch.rows.size():
		var y: float = (watch.rows[i]["Hips"] as Vector3).y
		if i > 0:
			for bone: String in ["Hips", "Head", "Foot.L", "Foot.R"]:
				jump = maxf(jump, (watch.rows[i][bone] as Vector3).distance_to(watch.rows[i - 1][bone]))
		top = maxf(top, y)
		fell = maxf(fell, top - y)
	t.check(fell < 0.09, "up into %s in one go (the hips drop back %.2f m)" % [ending, fell])
	t.check(jump < 0.32, "without a snap (%.2f m in a frame at most)" % jump)
	var last: float = (watch.rows.back()["Hips"] as Vector3).y
	t.check(last < 0.75 if ending == "a crouch" else last > 0.75, "and there it is (hips at %.2f m)" % last)


static func _home(t: Node, p: Actor, home: Vector3) -> void:
	p.cmd.move = Vector2.ZERO
	p.cmd.sprint = false
	p.cmd.crouch = false
	p.cmd.slide = false
	p.global_position = home
	p.velocity = Vector3.ZERO
	p.cmd.yaw = 0.0
	await t.frames(50)


static func _heights(rows: Array[Dictionary], bone: String) -> Vector2:
	var out := Vector2(INF, -INF)
	for row in rows:
		var y: float = (row[bone] as Vector3).y
		out = Vector2(minf(out.x, y), maxf(out.y, y))
	return out


## The middle speed over the floor (m/s) of the ball of whichever foot is
## lower: the one the body stands on.
static func _slid(rows: Array[Dictionary]) -> float:
	var speeds: Array[float] = []
	for i in range(1, rows.size()):
		var bone := "Toe.L" if (rows[i]["Toe.L"] as Vector3).y < (rows[i]["Toe.R"] as Vector3).y else "Toe.R"
		var gone: Vector3 = rows[i][bone] + rows[i]["at"] - rows[i - 1][bone] - rows[i - 1]["at"]
		gone.y = 0.0
		speeds.append(gone.length() * 60.0)
	speeds.sort()
	return speeds[speeds.size() / 2] if not speeds.is_empty() else INF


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
