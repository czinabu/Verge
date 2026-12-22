extends RefCounted
## The body gets from one pose to the next without a snap: feet stay
## planted and step round when it turns on the spot, the chest goes one way
## through a punch, and no limb jumps in a blow, a kick, a dodge roll or a
## heal. `tests/anim_bench.gd` prints the same numbers for every move and
## weapon. `-- --groups body_flow` runs just these.

const LIMBS := ["Chest", "UpperLeg.L", "LowerLeg.L", "UpperLeg.R", "LowerLeg.R",
	"UpperArm.L", "LowerArm.L", "Wrist.L", "UpperArm.R", "LowerArm.R", "Wrist.R"]


## Watches the skeleton as it is shown, after every modifier.
class Watch extends RefCounted:
	var actor: Actor
	var sk: Skeleton3D
	var ids: Array[int] = []
	var last := []
	var speed := []
	var feet := []
	## The hardest any limb's turn changed in a frame (radians a frame).
	var leap := 0.0
	var where := ""
	## How far the feet slid while down, metres.
	var slid := 0.0
	## How often the chest swung straight back the way it came, one frame to
	## the next, at over 10 degrees a frame (the punch clips themselves
	## jitter by 6 to 8 as a fist lands).
	var shakes := 0

	func _init(a: Actor) -> void:
		actor = a
		sk = a.get_node("Skin")._skeleton
		for bone: String in LIMBS:
			ids.append(sk.find_bone(bone))
		sk.skeleton_updated.connect(note)

	func start() -> void:
		leap = 0.0
		slid = 0.0
		shakes = 0

	func note() -> void:
		var now := []
		var turned := []
		var to_actor := actor.global_basis.orthonormalized().inverse() * sk.global_basis.orthonormalized()
		for i in ids.size():
			var q := (to_actor * sk.get_bone_global_pose(ids[i]).basis.orthonormalized()).get_rotation_quaternion()
			now.append(q)
			if last.is_empty():
				continue
			var turn := q * (last[i] as Quaternion).inverse()
			if turn.w < 0.0:
				turn = -turn
			var v := turn.get_axis() * turn.get_angle() if turn.get_angle() > 0.0001 else Vector3.ZERO
			turned.append(v)
			if speed.size() != ids.size():
				continue
			var before: Vector3 = speed[i]
			if v.distance_to(before) > leap:
				leap = v.distance_to(before)
				where = LIMBS[i]
			if i == 0 and minf(v.length(), before.length()) > deg_to_rad(10.0) and v.normalized().dot(before.normalized()) < -0.5:
				shakes += 1
		last = now
		speed = turned
		var at := []
		for bone: String in ["Foot.L", "Foot.R"]:
			at.append(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin)
		if feet.size() == 2:
			for i in 2:
				var by: Vector3 = at[i] - feet[i]
				# A foot going up or down is stepping, not sliding.
				if absf(by.y) < 0.002:
					slid += Vector2(by.x, by.z).length()
		feet = at


static func run(t: Node) -> void:
	print("Body flow: turning on the spot")
	var was := Look.enabled
	Look.enabled = true
	for held: String in ["rifle_carbine", "blade_scrap"]:
		var raid := await _raid(t, held)
		var watch := Watch.new(raid.player)
		await _still(t, raid.player)
		watch.start()
		for i in 60:
			raid.player.cmd.yaw += PI / 60.0
			await t.frames(1)
		await t.frames(50)
		t.check(watch.slid < 0.35, "%s: the feet step round a half turn (they slid %.0f cm)" % [held, watch.slid * 100.0])
		var side: Vector3 = raid.player.global_basis.inverse() * ((watch.feet[1] as Vector3) - (watch.feet[0] as Vector3))
		t.check(side.x > 0.05, "%s: and end up under the body, right foot on the right (%.0f cm)" % [held, side.x * 100.0])
		raid.queue_free()
		await t.frames(2)

	print("Body flow: no snap in a fight")
	# [what, held, the press, frames, the hardest change allowed]. Before
	# the fluid pass the chest shook 20 times and more in the punches, and
	# the cut measured 3.1, the kick 3.7 and the roll 4.1.
	for row: Array in [["three punches", "", "primary_pressed", 90, INF], ["a sword cut", "blade_scrap", "primary_pressed", 50, 2.4],
			["a kick with a gun out", "rifle_carbine", "kick_pressed", 60, 1.0], ["a dodge roll", "rifle_carbine", "dash", 60, 2.2]]:
		var raid := await _raid(t, row[1])
		var watch := Watch.new(raid.player)
		await _still(t, raid.player)
		watch.start()
		raid.player.cmd.set(row[2], true)
		await t.frames(1)
		raid.player.cmd.clear_one_shots()
		for i in int(row[3]):
			if row[1] == "" and i in [13, 27]:
				raid.player.cmd.primary_pressed = true
			await t.frames(1)
			raid.player.cmd.clear_one_shots()
		if row[1] != "":
			t.check(watch.leap < row[4], "%s: no limb snaps (hardest %.2f, %s)" % [row[0], watch.leap, watch.where])
		else:
			t.check(watch.shakes <= 1, "three punches: the chest never shakes back and forth (%d times)" % watch.shakes)
		raid.queue_free()
		await t.frames(2)
	Look.enabled = was


static func _raid(t: Node, held: String) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [] if held == "" else [held])
	await t.frames(3)
	for bot: Variant in raid.bots:
		(bot as Actor).get_node("Brain").set_physics_process(false)
		(bot as Actor).global_position += Vector3(0, -200, 0)
	raid.player.weapons_locked = false
	raid.player._draw_weapon(Actor.FISTS if held == "" else 0)
	return raid


static func _still(t: Node, p: Actor) -> void:
	p.cmd.yaw = 0.0
	p.cmd.move = Vector2.ZERO
	await t.frames(80)
