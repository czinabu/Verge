extends RefCounted
## The hands at work: a heal bandaged (`Locomotion.healing`, the state's
## `STATE_HEALING`) and a reach into a container (`Actor.reach_mark`,
## `Locomotion` playing the pack's pickups).

const Locomotion := preload("res://core/visual/locomotion.gd")


static func run(t: Node) -> void:
	await _marks(t)
	await _poses(t)


static func _quiet_raid(t: Node) -> Raid:
	var raid := Raid.new()
	t.add_child(raid)
	raid.start(Worlds.get_world("ashfront"), 42, ["rifle_carbine", "blade_scrap", "frame_trooper"])
	for bot in raid.bots:
		bot.get_node("Brain").set_physics_process(false)
		bot.global_position += Vector3(0, -200, 0)
	raid.zone_rules = false
	return raid


## Puts a container `ahead` m in front of `p`, its base `up` m above the
## feet, and has `p` look at it and press use.
static func _loot(t: Node, raid: Raid, p: Actor, is_bag: bool, up := 0.0, ahead := 0.9,
		pile := false) -> LootContainer:
	var box := raid.spawn_container(["field_dressing"], is_bag, "Cache",
			p.global_position + p.global_basis * Vector3(0, up, -ahead), 0 if pile else -1)
	await t.frames(2)
	p.cmd.aim_dir = ((box.global_position + Vector3(0, 0.25, 0)) - p.get_eye_position()).normalized()
	p.cmd.interact_pressed = true
	await t.frames(1)
	p.cmd.interact_pressed = false
	p.cmd.aim_dir = -p.global_basis.z
	return box


static func _marks(t: Node) -> void:
	print("Hands at work: the marks")
	var raid := _quiet_raid(t)
	var p := raid.player
	await t.frames(10)
	var before := p.reach_mark
	var box := await _loot(t, raid, p, true)
	t.check(p.reach_mark != before and p.reach_mark & 3 == Actor.REACH_BAG, "looting a bag on the ground marks a bag")
	if is_instance_valid(box):
		box.queue_free()
	before = p.reach_mark
	box = await _loot(t, raid, p, false)
	t.check(p.reach_mark != before and p.reach_mark & 3 == Actor.REACH_CRATE, "a crate on the ground marks a crate")
	box.queue_free()
	box = await _loot(t, raid, p, true, 0.8)
	t.check(p.reach_mark & 3 == Actor.REACH_UP, "one up at hand height marks a reach up")
	if is_instance_valid(box):
		box.queue_free()
	before = p.reach_mark
	box = await _loot(t, raid, p, false)
	t.check(p.reach_mark != before and p.reach_mark & 3 == Actor.REACH_CRATE,
			"the same kind again still changes the mark, so the hand goes out again")
	box.queue_free()
	await t.frames(2)
	# The state carries the reach and a heal to every view.
	var net := NetSession.new()
	net.raid = raid
	net._actors[7] = p
	p.inventory.add_item("field_dressing")
	p.health.health = p.health.max_health * 0.5
	p.cmd.heal_pressed = true
	await t.frames(2)
	p.cmd.heal_pressed = false
	t.check(p.heal_time_left > 0.0, "a heal is under way")
	var entry := net._state_entry(7, 0)
	t.check(int(entry[3][ActorCommand.FLAGS_INDEX]) & ActorCommand.STATE_HEALING != 0,
			"the state a client is sent says they are healing")
	var mark := p.reach_mark
	var left := p.heal_time_left
	p.reach_mark = 0
	p.heal_time_left = 0.0
	net._apply_state(p, entry, false)
	t.check(p.reach_mark == mark, "and carries the last reach")
	t.check(p.heal_time_left > 0.0, "someone else's heal starts on a client from the state")
	p.heal_time_left = left
	net._apply_state(p, entry, true)
	t.check(is_equal_approx(p.heal_time_left, left), "your own heal runs from your own press, not the state")
	await t.frames(int(p.heal_duration * 60.0) + 5)
	t.check(p.heal_time_left <= 0.0, "the heal ends")
	entry = net._state_entry(7, 0)
	t.check(int(entry[3][ActorCommand.FLAGS_INDEX]) & ActorCommand.STATE_HEALING == 0, "and the state says so")
	p.heal_time_left = 1.0
	net._apply_state(p, entry, false)
	t.check(p.heal_time_left == 0.0, "so a client stops showing it")
	net.free()
	raid.queue_free()
	await t.frames(2)


static func _poses(t: Node) -> void:
	print("Hands at work: the body")
	Look.enabled = true
	var raid := _quiet_raid(t)
	var p := raid.player
	p._draw_weapon(p.weapon_for_key(1))
	await t.frames(40)
	var skin: Node = p.get_node_or_null("Skin")
	var loco: Locomotion = skin.locomotion if skin != null else null
	t.check(loco != null and loco.skeleton.has_node("HealAndReach"), "a person's body has the heal and reach hook")
	if loco == null:
		Look.enabled = false
		raid.queue_free()
		return
	var sk: Skeleton3D = loco.skeleton
	var wrists := [sk.find_bone("Wrist.L"), sk.find_bone("Wrist.R")]
	var seen := [Vector3.ZERO, Vector3.ZERO]
	# Each wrist in the chest's frame, so a bend of the back is not counted.
	var chest := sk.find_bone("Chest")
	var watch := func() -> void:
		var frame := sk.get_bone_global_pose(chest).affine_inverse()
		for i in 2:
			seen[i] = frame * sk.get_bone_global_pose(wrists[i]).origin
	sk.skeleton_updated.connect(watch)

	# A heal: the weapon is worn and both hands bandage.
	p.inventory.add_item("field_dressing")
	p.health.health = p.health.max_health * 0.5
	p.cmd.heal_pressed = true
	await t.frames(2)
	p.cmd.heal_pressed = false
	await t.frames(30)
	t.check(skin.healing() and loco.heal_weight == 1.0, "healing, both hands bandage")
	t.check(skin._in_hand == null, "with the weapon put away")
	await t.frames(int(p.heal_duration * 60.0))
	await t.frames(20)
	t.check(not skin.healing() and loco.heal_weight == 0.0, "and it ends with the heal")
	await t.frames(60)
	t.check(skin._in_hand == p.get_active_weapon(), "the weapon back in hand")

	# A crate: the off hand reaches in, the weapon hand keeps its hold.
	# Measured from the weapon hand once it has settled back from the heal
	# (on a slow real-time runner it could still be drawing the weapon, and
	# that drift counted as the reach's, 8 cm on CI), up to two seconds.
	# Still means within 2 mm of where the run of still frames began, not
	# 2 mm a frame: the tail of a slow ease moves less than that a frame
	# and still drifted 6 cm on CI after being taken as settled.
	var still := 0
	var anchor: Vector3 = seen[1]
	for i in 120:
		await t.frames(1)
		if ((seen[1] as Vector3) - anchor).length() < 0.002:
			still += 1
		else:
			still = 0
			anchor = seen[1]
		if still >= 10:
			break
	var rest: Array = seen.duplicate()
	var box := await _loot(t, raid, p, false)
	var moved := [0.0, 0.0]
	for i in 50:
		await t.frames(1)
		for k in 2:
			moved[k] = maxf(moved[k], ((seen[k] as Vector3) - (rest[k] as Vector3)).length())
	t.check(moved[0] > 0.15, "into a crate the off hand reaches (%.0f cm)" % (moved[0] * 100.0))
	t.check(moved[1] < 0.05, "and the weapon hand keeps its hold (%.0f cm)" % (moved[1] * 100.0))
	# Back on the weapon once the reach has blended out; given up to a
	# second, since the CI runner's real-time frames do not all pose alike.
	var back := 1.0
	for i in 60:
		await t.frames(1)
		back = ((seen[0] as Vector3) - (rest[0] as Vector3)).length()
		if i >= 19 and loco.reach_weight() == 0.0 and back < 0.03:
			break
	t.check(loco.reach_weight() == 0.0 and back < 0.03,
			"then it goes back to the weapon (reach %.2f, %.1f cm off)" % [loco.reach_weight(), back * 100.0])
	box.queue_free()

	# A bag from a stand: down on a knee.
	await t.frames(20)
	box = await _loot(t, raid, p, true)
	await t.frames(3)
	t.check(loco.kneeling() and skin._current == "pickup_low", "a bag on the ground from a stand kneels")
	await t.frames(90)
	t.check(not loco.kneeling() and skin._current != "pickup_low", "and stands again")
	if is_instance_valid(box):
		box.queue_free()

	# On the move, the legs keep the gait.
	p.cmd.move = Vector2(0, 1)
	await t.frames(30)
	box = await _loot(t, raid, p, true, 0.0, 2.0)
	await t.frames(3)
	t.check(not loco.kneeling() and loco.reach_weight() > 0.0, "on the move a bag is reached for without kneeling")
	p.cmd.move = Vector2.ZERO
	if is_instance_valid(box):
		box.queue_free()
	sk.skeleton_updated.disconnect(watch)
	Look.enabled = false
	raid.queue_free()
	await t.frames(2)
