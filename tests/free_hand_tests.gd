extends RefCounted
## The empty hand beside a one-handed weapon (Caleb: it has to look natural
## and fluid for its weapon type). Out of a fight it hangs and swings with the
## walk, never a fist held at the chest; through a string it is swung from the
## shoulder as far as its style throws it, keeps moving while the body turns
## under it, and is never thrown so fast that it snaps (`blocking._free_arm`,
## `WeaponArm.free_hand`).

## [weapon, how far apart its hand's furthest two places are from the
## shoulder through a string (metres), at least]
const HELD := [["blade_scrap", 0.45], ["axe_splitter", 0.45], ["knife_gutter", 0.3]]
## A hand that goes less than this in a tick, under a chest that turns faster
## than `TURNS`, is stuck in the air (metres; radians a tick).
const STILL := 0.0015
const TURNS := 0.03
## The furthest it goes in a tick from its own shoulder (metres).
const SNAP := 0.2


static func run(t: Node) -> void:
	print("The empty hand beside a one-handed weapon")
	Look.enabled = true
	for row: Array in HELD:
		await _swung(t, row[0], row[1])
	Look.enabled = false


static func _swung(t: Node, item: String, far: float) -> void:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("range"), 42, [item])
	await t.frames(10)
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	var p := raid.player
	p.weapons_locked = false
	p._draw_weapon(0)
	p.cmd.yaw = 0.0
	p.cmd.move = Vector2(0, 1)
	await t.frames(60)
	var arm = p.get_node("Skin").arm
	var seen: Array[Dictionary] = []
	var watch := func() -> void:
		var sk: Skeleton3D = arm.skeleton
		var to_actor := p.global_transform.affine_inverse() * sk.global_transform
		var shoulder := to_actor * sk.get_bone_global_pose(arm._off_upper).origin
		var hand := to_actor * sk.get_bone_global_pose(arm._off_wrist).origin
		var other := to_actor * sk.get_bone_global_pose(arm._upper).origin
		var across := other - shoulder
		seen.append({"hand": hand, "from": hand - shoulder, "low": shoulder.y - hand.y, "turn": atan2(across.z, across.x)})
	arm.skeleton.skeleton_updated.connect(watch)
	await t.frames(40)
	var carried := 9.0
	var swings := 0.0
	for one in seen:
		carried = minf(carried, one["low"])
		for two in seen:
			swings = maxf(swings, (one["from"] as Vector3).distance_to(two["from"]))
	t.check(carried > 0.05 and swings > 0.08,
			"%s: carried on a jog, the empty hand hangs and swings (%.2f m under its shoulder at least, %.2f m to and fro)" % [item, carried, swings])
	p.cmd.move = Vector2.ZERO
	await t.frames(30)
	seen.clear()
	for tick in 80:
		p.cmd.primary_pressed = tick in [0, 14, 28]
		p.stamina = p.max_stamina
		await t.frames(1)
	arm.skeleton.skeleton_updated.disconnect(watch)
	var spread := 0.0
	var snap := 0.0
	var stuck := 0
	for i in seen.size():
		for j in i:
			spread = maxf(spread, (seen[i]["from"] as Vector3).distance_to(seen[j]["from"]))
		if i > 0:
			var went := (seen[i]["from"] as Vector3).distance_to(seen[i - 1]["from"])
			snap = maxf(snap, went)
			if went < STILL and absf(angle_difference(seen[i]["turn"], seen[i - 1]["turn"])) > TURNS:
				stuck += 1
	t.check(spread > far, "%s: a string swings the empty hand (%.2f m between its furthest places)" % [item, spread])
	t.check(stuck == 0, "%s: it never stands still in the air while the body turns (%d ticks)" % [item, stuck])
	t.check(snap < SNAP, "%s: and never snaps from one place to another (%.3f m in a tick at most)" % [item, snap])
	raid.queue_free()
	await t.frames(2)
